//! `IafFx`: the air-defence fight's effects (`iaf_avionics::fx`, modern-iaf/docs/campaign-plan.md §16.3) for
//! `shared/mission/damage_effects.gd`, `missile_fx.gd` and `shared/ai/ballistic.gd`, which only draw them.

use godot::classes::mesh::ArrayType;
use godot::obj::EngineEnum;
use godot::prelude::*;
use iaf_avionics::fx;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafFx {}

#[godot_api]
impl IafFx {
    /// The intercept of threat `name` (its warhead, `fx::warhead_kg`) `height` m up: {flash_m, flash_s, fireball_m,
    /// fire_s, light_m, light_energy, light_s, sphere, sphere_m, sphere_s, kg, and the burning pieces in one batch:
    /// vel (PackedVector3Array, the scene frame: X east, Y up, Z south), life, size (PackedFloat32Array)}.
    #[func]
    fn burst(name: GString, height: f64, seed: i64) -> VarDictionary {
        let kg = fx::warhead_kg(&name.to_string());
        let b = fx::burst(kg, height);
        let pieces = fx::pieces(kg, seed as u64);
        let vel: PackedVector3Array =
            pieces.iter().map(|p| Vector3::new(p.vel.x as f32, p.vel.z as f32, -p.vel.y as f32)).collect();
        let life: PackedFloat32Array = pieces.iter().map(|p| p.life as f32).collect();
        let size: PackedFloat32Array = pieces.iter().map(|p| p.size as f32).collect();
        vdict! {
            "kg" => kg, "height" => height, "flash_m" => b.flash_m, "flash_s" => b.flash_s,
            "fireball_m" => b.fireball_m, "fire_s" => b.fire_s, "light_m" => b.light_m,
            "light_energy" => b.light_energy, "light_s" => b.light_s, "sphere" => b.sphere, "sphere_m" => b.sphere_m,
            "sphere_s" => b.sphere_s, "vel" => &vel, "life" => &life, "size" => &size,
        }
    }

    /// A surface (`a`: its arrays, triangles) cut into pieces of `per` triangles for a model's break-up
    /// (damage_effects.gd `_shatter_model`): {v (from their piece's centre), n, uv: a triangle's corners in turn, placed
    /// by `xf`; centre, area: a piece's}.
    #[func]
    fn cut(a: VarArray, xf: Transform3D, per: i64) -> VarDictionary {
        let get = |k: ArrayType| a.get(k.ord() as usize).unwrap_or_default();
        let vs: PackedVector3Array = get(ArrayType::VERTEX).try_to().unwrap_or_default();
        let ns: PackedVector3Array = get(ArrayType::NORMAL).try_to().unwrap_or_default();
        let uvs: PackedVector2Array = get(ArrayType::TEX_UV).try_to().unwrap_or_default();
        let ix: Vec<usize> = match get(ArrayType::INDEX).try_to::<PackedInt32Array>() {
            Ok(ix) if !ix.is_empty() => ix.as_slice().iter().map(|&i| i as usize).collect(),
            _ => (0..vs.len()).collect(),
        };
        let (vs, ns, uvs) = (vs.as_slice(), ns.as_slice(), uvs.as_slice());
        let corners = &ix[..ix.len() / 3 * 3];
        let (mut v, mut centre, mut area) = (Vec::with_capacity(corners.len()), Vec::new(), Vec::new());
        for piece in corners.chunks(3 * per.max(1) as usize) {
            let at: Vec<Vector3> = piece.iter().map(|&i| xf * vs[i]).collect();
            let c = at.iter().fold(Vector3::ZERO, |s, &p| s + p) / at.len() as f32;
            area.push(at.chunks(3).map(|t| (t[1] - t[0]).cross(t[2] - t[0]).length() * 0.5).sum::<f32>());
            v.extend(at.iter().map(|&p| p - c));
            centre.push(c);
        }
        let n = |i: usize| ns.get(i).map_or(Vector3::UP, |&n| (xf.basis * n).try_normalized().unwrap_or(Vector3::UP));
        vdict! {
            "v" => &PackedVector3Array::from(v),
            "n" => &corners.iter().map(|&i| n(i)).collect::<PackedVector3Array>(),
            "uv" => &corners.iter().map(|&i| uvs.get(i).copied().unwrap_or_default()).collect::<PackedVector2Array>(),
            "centre" => &PackedVector3Array::from(centre), "area" => &PackedFloat32Array::from(area),
        }
    }

    /// The custom data of `cut`'s `vertices`: each piece's four numbers of `rows` for each of its corners.
    #[func]
    fn cut_rows(rows: PackedFloat32Array, vertices: i64, per: i64) -> PackedFloat32Array {
        let each = 3 * per.max(1) as usize;
        (0..vertices.max(0) as usize).flat_map(|k| (0..4).map(move |j| (k / each) * 4 + j)).map(|i| rows[i]).collect()
    }

    /// A chaff cloud's `n` strips as a MultiMesh's buffer (`fx::chaff_cloud`: transform, colour, custom data).
    #[func]
    fn chaff_cloud(n: i64, seed: i64) -> PackedFloat32Array {
        fx::chaff_cloud(n.max(0) as usize, seed as u64).into()
    }

    /// Threat `name`'s burst `height` m up, `t` s after its flash (`fx::Burst::at`): [flash, fireball diameter share,
    /// fireball brightness, light, sphere diameter share, sphere brightness, done (1 once every look has died)].
    #[func]
    fn burst_at(name: GString, height: f64, t: f64) -> PackedFloat32Array {
        let b = fx::burst(fx::warhead_kg(&name.to_string()), height);
        let g = b.at(t);
        [g.flash, g.fire_d, g.fire, g.light, g.sphere_d, g.sphere_b, f64::from(u8::from(b.done(t)))]
            .iter()
            .map(|v| *v as f32)
            .collect()
    }

    /// A far boom `dist` m from threat `name`'s burst: (delay s, volume dB, low-pass Hz).
    #[func]
    fn boom(dist: f64, name: GString) -> Vector3 {
        let [d, db, cut] = fx::boom(dist, fx::warhead_kg(&name.to_string()));
        Vector3::new(d as f32, db as f32, cut as f32)
    }

    /// A sound `dist` m away, at full level to `near` m: (delay s, volume dB, low-pass Hz), as `boom`.
    #[func]
    fn heard(dist: f64, near: f64) -> Vector3 {
        let [d, db, cut] = fx::heard(dist, near);
        Vector3::new(d as f32, db as f32, cut as f32)
    }

    /// The afterburner flame's triangles (iaf_flight::flame::afterburner, FUN_004121e0): [vertices, UVs]; empty
    /// when unlit. `u0` holds each cone's texture offset.
    #[func]
    fn afterburner(nozzle: Vector3, radius: f64, scale: f64, level: i64, j: f64, u0: PackedFloat64Array) -> VarArray {
        let u = [u0.get(0).unwrap_or_default(), u0.get(1).unwrap_or_default()];
        let (v, uv) = iaf_flight::flame::afterburner([nozzle.x, nozzle.y, nozzle.z], radius, scale, level, j, u);
        let v: PackedVector3Array = v.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect();
        let uv: PackedVector2Array = uv.iter().map(|p| Vector2::new(p[0], p[1])).collect();
        varray![&v, &uv]
    }

    /// A motor's flame by its diameter (m): (plume length, plume width, glow diameter) m.
    #[func]
    fn flame(diameter: f64) -> Vector3 {
        let [l, w, g] = fx::flame(diameter);
        Vector3::new(l as f32, w as f32, g as f32)
    }

    /// Whether threat `name` shows a hot jet nozzle.
    #[func]
    fn jet_nozzle(name: GString) -> bool {
        fx::jet_nozzle(&name.to_string())
    }
}
