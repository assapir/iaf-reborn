//! `IafFx`: the air-defence fight's effects (`iaf_avionics::fx`, modern-iaf/docs/campaign-plan.md §16.3) for
//! `shared/mission/damage_effects.gd`, `missile_fx.gd` and `shared/ai/ballistic.gd`, which only draw them.

use godot::prelude::*;
use iaf_avionics::fx;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafFx {}

#[godot_api]
impl IafFx {
    /// The intercept of threat `name` (its warhead, `fx::warhead_kg`): {flash_m, flash_s, fireball_m, fire_s, light_m,
    /// light_energy, light_s, kg, and the burning pieces in one batch: vel (PackedVector3Array, the scene frame: X
    /// east, Y up, Z south), life, size (PackedFloat32Array)}.
    #[func]
    fn burst(name: GString, seed: i64) -> VarDictionary {
        let kg = fx::warhead_kg(&name.to_string());
        let b = fx::burst(kg, seed as u64);
        let vel: PackedVector3Array =
            b.pieces.iter().map(|p| Vector3::new(p.vel.x as f32, p.vel.z as f32, -p.vel.y as f32)).collect();
        let life: PackedFloat32Array = b.pieces.iter().map(|p| p.life as f32).collect();
        let size: PackedFloat32Array = b.pieces.iter().map(|p| p.size as f32).collect();
        vdict! {
            "kg" => kg, "flash_m" => b.flash_m, "flash_s" => b.flash_s, "fireball_m" => b.fireball_m, "fire_s" => b.fire_s,
            "light_m" => b.light_m, "light_energy" => b.light_energy, "light_s" => b.light_s,
            "vel" => &vel, "life" => &life, "size" => &size,
        }
    }

    /// The light pulse's share of its peak `t` s after the flash (`fx::pulse`).
    #[func]
    fn pulse(t: f64, light_s: f64) -> f64 {
        fx::pulse(t, light_s)
    }

    /// A far boom `dist` m from threat `name`'s burst: (delay s, volume dB, low-pass Hz).
    #[func]
    fn boom(dist: f64, name: GString) -> Vector3 {
        let [d, db, cut] = fx::boom(dist, fx::warhead_kg(&name.to_string()));
        Vector3::new(d as f32, db as f32, cut as f32)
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
