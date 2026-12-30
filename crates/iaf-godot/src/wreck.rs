//! `IafWreck`: what destroyed ground targets leave (`iaf_avionics::wreck`, modern-iaf/docs/weapons.md §2.1) for
//! `shared/mission/wrecks.gd`, which only draws it: the burnt-out mesh of a model (`build`), the wrecks' fires, heat and
//! caps, and the craters laid on the terrain (`heights::FIELD`).

use godot::classes::mesh::ArrayType;
use godot::prelude::*;
use iaf_avionics::Vec3;
use iaf_avionics::wreck::{self, Field, Ground, Kind, Mark, Marks, P3, Surface};

/// The error (m) of a wreck's coarser triangle sets, by which Godot picks one: about 250 m and 900 m away on a 1080-row
/// screen.
const LOD_ERROR: [f32; 2] = [0.2, 0.7];

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafWreck {
    field: Field,
    marks: Marks,
}

fn p3(v: Vector3) -> P3 {
    [v.x, v.y, v.z]
}

fn points(v: &[P3]) -> PackedVector3Array {
    v.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect()
}

fn indices(v: &[u32]) -> PackedInt32Array {
    v.iter().map(|i| *i as i32).collect()
}

fn mesh_arrays(v: &[P3], idx: &[u32]) -> VarArray {
    let mut out = VarArray::new();
    out.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
    out.set(ArrayType::VERTEX.ord() as usize, &points(v).to_variant());
    out.set(ArrayType::INDEX.ord() as usize, &indices(idx).to_variant());
    out
}

/// A surface's index arrays, the finest first.
fn sets(d: &VarDictionary) -> Vec<PackedInt32Array> {
    let list = d.get("lods").and_then(|l| l.try_to::<VarArray>().ok()).unwrap_or_default();
    list.iter_shared().filter_map(|l| l.try_to().ok()).collect()
}

/// A surface with only its triangle sets `ranks`.
fn surface(d: &VarDictionary, ranks: &[usize]) -> Option<Surface> {
    let get = |k: &str| d.get(k);
    let xf = get("xf")?.try_to::<Transform3D>().ok()?;
    let v = get("v")?.try_to::<PackedVector3Array>().ok()?;
    let n = get("n").and_then(|n| n.try_to::<PackedVector3Array>().ok()).unwrap_or_default();
    let c = get("colour").and_then(|c| c.try_to::<Color>().ok()).unwrap_or(Color::from_rgb(0.3, 0.3, 0.25));
    let sets = sets(d);
    let lods = ranks
        .iter()
        .filter_map(|k| sets.get(*k).or(sets.last()))
        .map(|l| l.as_slice().iter().map(|i| *i as u32).collect())
        .collect();
    Some(Surface {
        v: v.as_slice().iter().map(|p| p3(xf * *p)).collect(),
        n: n.as_slice().iter().map(|p| p3(xf.basis * *p)).collect(),
        colour: [c.r, c.g, c.b],
        net: get("net").is_some(),
        lods,
    })
}

#[godot_api]
impl IafWreck {
    /// The wreck of the model `surfaces` ({v, n, xf (to the unit's frame), colour, net (only a
    /// see-through texture's), lods: its index arrays, the finest
    /// first}), which breaks as `kind` (`Kind::named`; a vehicle when unknown): {arrays, lods (ArrayMesh.add_surface_from_arrays's two),
    /// fires (its burning points), radius, building}; {} without a triangle.
    #[func]
    fn build(surfaces: VarArray, kind: GString, seed: i64) -> VarDictionary {
        let given: Vec<VarDictionary> = surfaces.iter_shared().filter_map(|d| d.try_to().ok()).collect();
        let sizes: Vec<Vec<usize>> = given.iter().map(|d| sets(d).iter().map(|l| l.len() / 3).collect()).collect();
        let ranks = wreck::ranks(&sizes);
        let list: Vec<Surface> = given.iter().filter_map(|d| surface(d, &ranks)).collect();
        let kind = Kind::named(&kind.to_string()).unwrap_or(Kind::Vehicle);
        let w = wreck::break_up(&list, kind, seed as u64);
        let Some(near) = w.lods.first().filter(|l| !l.is_empty()) else { return VarDictionary::new() };
        let mut arrays = mesh_arrays(&w.v, near);
        arrays.set(ArrayType::NORMAL.ord() as usize, &points(&w.n).to_variant());
        let colour: PackedColorArray = w.colour.iter().map(|c| Color::from_rgba(c[0], c[1], c[2], c[3])).collect();
        arrays.set(ArrayType::COLOR.ord() as usize, &colour.to_variant());
        let mut lods = VarDictionary::new();
        for (l, e) in w.lods[1..].iter().zip(LOD_ERROR).filter(|(l, _)| !l.is_empty() && l.len() < near.len()) {
            lods.set(e, &indices(l));
        }
        vdict! {
            "arrays" => &arrays, "lods" => &lods, "fires" => &points(&w.fires), "radius" => w.radius,
            "building" => kind == Kind::Building,
        }
    }

    /// A new wreck `id`, `size` m its half length, burning at `fires` (its own frame); the ids gone by the cap.
    #[func]
    fn add(&mut self, id: i64, now: f64, ship: bool, size: f64, fires: PackedVector3Array) -> PackedInt64Array {
        self.field.add(id, now, ship, size, fires.as_slice().iter().map(|p| p3(*p)).collect()).into()
    }

    #[func]
    fn remove(&mut self, id: i64) {
        self.field.remove(id);
    }

    /// [wrecks, those burning, ground marks] (tests).
    #[func]
    fn counts(&self, now: f64) -> Vector3i {
        Vector3i::new(self.field.len() as i32, self.field.burning(now) as i32, self.marks.list.len() as i32)
    }

    /// The step to `now`: {ids, looks (6 a wreck: flames, smoke, heat, glow, sunk, list), of (each puff's wreck), at,
    /// vel, shape (6 a puff: life, the widths at birth and death, grey, alpha, 1 for flame)}.
    #[func]
    fn step(&mut self, now: f64) -> VarDictionary {
        let (looks, puffs) = self.field.step(now);
        let ids: PackedInt64Array = looks.iter().map(|(id, _)| *id).collect();
        let flat: PackedFloat32Array = looks
            .iter()
            .flat_map(|(_, l)| [l.flames, l.smoke, l.heat, l.glow, l.sunk, l.list])
            .map(|x| x as f32)
            .collect();
        let of: PackedInt64Array = puffs.iter().map(|p| p.id).collect();
        let at: Vec<P3> = puffs.iter().map(|p| p.at).collect();
        let vel: Vec<P3> = puffs.iter().map(|p| p.vel).collect();
        let shape: PackedFloat32Array = puffs
            .iter()
            .flat_map(|p| [p.life, p.width[0], p.width[1], p.grey, p.alpha, f64::from(u8::from(p.fire))])
            .map(|x| x as f32)
            .collect();
        vdict! {
            "ids" => &ids, "looks" => &flat, "of" => &of, "at" => &points(&at), "vel" => &points(&vel),
            "shape" => &shape,
        }
    }

    /// Lays a mark at the scene point `p` (the terrain's world `origin`): the crater of `kg` of explosive on `ground`
    /// (0 soil, 1 a runway, 2 a roof), or with `scorch` > 0 only earth burnt that far (m), on ground 3 only covered by a
    /// wreck that did not burn.
    #[func]
    fn mark(&mut self, p: Vector3, origin: Vector2, kg: f64, scorch: f64, ground: i64, now: f64) {
        let g = match ground {
            1 => Ground::Runway,
            2 => Ground::Roof,
            3 => Ground::Bare,
            _ => Ground::Soil,
        };
        let at = world(p, origin);
        let shape = if scorch > 0.0 { [0.0, 0.0, scorch] } else { wreck::crater(kg, g) };
        let seed = (at[0] * 0.37 + at[1] * 0.71).rem_euclid(1.0);
        let field = crate::heights::FIELD.read().unwrap();
        self.marks.add(Mark::new(at, shape, g, now, seed), |x, y| field.height(Vec3::new(x, y, at[2])));
    }

    /// All marks as one mesh about the scene point `p`: Mesh.ARRAY_MAX arrays with UV (m from a mark's middle),
    /// CUSTOM0 (RGBA float: rim, depth, reach, ground) and CUSTOM1 (RG float: seed, birth).
    #[func]
    fn marks_mesh(&self, p: Vector3, origin: Vector2) -> VarArray {
        let m = self.marks.mesh(world(p, origin));
        let mut out = mesh_arrays(&m.v, &m.idx);
        let up: PackedVector3Array = m.v.iter().map(|_| Vector3::UP).collect();
        out.set(ArrayType::NORMAL.ord() as usize, &up.to_variant());
        let uv: PackedVector2Array = m.uv.iter().map(|u| Vector2::new(u[0], u[1])).collect();
        out.set(ArrayType::TEX_UV.ord() as usize, &uv.to_variant());
        out.set(ArrayType::CUSTOM0.ord() as usize, &PackedFloat32Array::from(m.shape.as_slice()).to_variant());
        let age: PackedFloat32Array = m.age.iter().flatten().copied().collect();
        out.set(ArrayType::CUSTOM1.ord() as usize, &age.to_variant());
        out
    }
}

/// The scene point `p` in the world (X east, Y north, height) in full precision.
fn world(p: Vector3, origin: Vector2) -> [f64; 3] {
    [f64::from(origin.x) + f64::from(p.x), f64::from(origin.y) - f64::from(p.z), f64::from(p.y)]
}
