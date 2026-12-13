//! The GDScript weapons' world frame (X east, Y north, Z up) ↔ `iaf_avionics` — the same axes.

use godot::prelude::*;
use iaf_avionics::Vec3;

pub fn vec3(v: Vector3) -> Vec3 {
    Vec3::new(v.x.into(), v.y.into(), v.z.into())
}

pub fn vector3(v: Vec3) -> Vector3 {
    Vector3::new(v.x as f32, v.y as f32, v.z as f32)
}

/// A 2-D point (`[x, y]` or `(x, y)`) as a Godot Vector2.
pub fn v2(p: impl Into<[f64; 2]>) -> Vector2 {
    let [x, y] = p.into();
    Vector2::new(x as f32, y as f32)
}

/// A ground route (`iaf_ai::convoy::Route`, a convoy's or a site's march) as {points (PackedVector2Array, world), road
/// (per segment), length (m)}.
pub fn route_dict(r: &iaf_ai::convoy::Route) -> VarDictionary {
    let pts: PackedVector2Array = r.points.iter().map(|&p| v2(p)).collect();
    let road: VarArray = r.road.iter().map(|b| b.to_variant()).collect();
    vdict! {"points" => &pts, "road" => &road, "length" => r.length()}
}

/// JSON as Godot text (compact).
pub fn text(v: &serde_json::Value) -> GString {
    GString::from(v.to_string().as_str())
}

/// A JSON file's value, `None` when it is missing or not JSON.
pub fn json_file(path: &std::path::Path) -> Option<serde_json::Value> {
    serde_json::from_str(&std::fs::read_to_string(path).ok()?).ok()
}

/// Dictionary keys made once per call: each lookup then neither allocates its key nor hashes twice.
pub struct Keys<const N: usize>(pub [Variant; N]);

impl<const N: usize> Keys<N> {
    pub fn new(names: [&str; N]) -> Self {
        Self(names.map(|s| GString::from(s).to_variant()))
    }

    /// Key `i`'s value in `d`, nil when absent.
    pub fn get(&self, d: &VarDictionary, i: usize) -> Variant {
        d.get_or_nil(&self.0[i])
    }

    /// Key `i`'s number in `d` (int or float).
    pub fn num(&self, d: &VarDictionary, i: usize) -> Option<f64> {
        let v = self.get(d, i);
        v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64))
    }
}

/// A dictionary value of type `T`, if present and convertible.
pub fn get<T: FromGodot>(d: &VarDictionary, key: &str) -> Option<T> {
    d.get(key).and_then(|v| v.try_to().ok())
}

/// A number in a dictionary, int or float.
pub fn num(d: &VarDictionary, key: &str) -> Option<f64> {
    let v = d.get(key)?;
    v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64))
}

/// A radar cross-section dictionary (an airframe's `rcs`: front_m2, side_m2, rear_m2, bays_open_m2, store_m2); None
/// when absent or short of a field.
pub fn rcs(d: &VarDictionary, key: &str) -> Option<iaf_flight::airframe::Rcs> {
    let r: VarDictionary = get(d, key)?;
    Some(iaf_flight::airframe::Rcs {
        front_m2: num(&r, "front_m2")?,
        side_m2: num(&r, "side_m2")?,
        rear_m2: num(&r, "rear_m2")?,
        bays_open_m2: num(&r, "bays_open_m2").unwrap_or(0.0),
        store_m2: num(&r, "store_m2")?,
    })
}

/// `body` run with `terrain(f)`, the height field and the scenery read once for all of it: for a step that samples the
/// terrain many times (a site's lines of sight) and calls no GDScript meanwhile (the field's writers wait for it).
pub fn with_terrain<R>(f: Option<Callable>, body: impl FnOnce(&dyn Fn(Vec3) -> Option<f64>) -> R) -> R {
    let f = f.filter(Callable::is_valid);
    if !f.as_ref().and_then(Callable::method_name).is_some_and(|m| m == "mission_ground") {
        return body(&terrain(f));
    }
    let field = crate::heights::FIELD.read().unwrap();
    let s = crate::scenery::SCENERY.read().unwrap();
    body(&|p| field_ground(&field, &s, p))
}

/// The mission's ground at `p` from the height field and the scenery's roofs and trees, both already read.
pub fn field_ground(
    field: &iaf_avionics::heights::HeightField,
    s: &iaf_avionics::scenery::Scenery,
    p: Vec3,
) -> Option<f64> {
    let h = field.height(p)?;
    Some(if s.is_empty() { h } else { h + s.top(p.x, p.y, &|q| field.height(q)) })
}

/// The terrain height at a world point through `f` (Callable(Vector3) -> float or null); no terrain when invalid.
/// `mission_ground` (terrain_view.gd) is answered from the Rust height field it would read (`IafHeights`, the same
/// nodes and interpolation, plus `IafScenery.top`) without a call into GDScript per sample.
pub fn terrain(f: Option<Callable>) -> impl Fn(Vec3) -> Option<f64> {
    let f = f.filter(Callable::is_valid);
    // ponytail: matched by method name; a second callable named mission_ground would read the field too.
    let field = f.as_ref().and_then(Callable::method_name).is_some_and(|m| m == "mission_ground");
    move |p| {
        if field {
            // The scenery's roofs and trees on top (0 where none, or with Scenery off: no cell loaded).
            let h = crate::heights::FIELD.read().unwrap().height(p)?;
            let s = crate::scenery::SCENERY.read().unwrap();
            return Some(if s.is_empty() {
                h
            } else {
                h + s.top(p.x, p.y, &|q| crate::heights::FIELD.read().unwrap().height(q))
            });
        }
        f.as_ref()?.call(&[vector3(p).to_variant()]).try_to().ok()
    }
}
