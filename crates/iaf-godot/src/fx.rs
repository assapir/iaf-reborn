//! `IafFx`: the air-defence fight's effects (`iaf_avionics::fx`, modern-iaf/docs/campaign-plan.md §16.3) for
//! `shared/mission/damage_effects.gd`, `missile_fx.gd` and `shared/ai/ballistic.gd`, which only draw them.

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
