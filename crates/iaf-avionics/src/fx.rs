//! The air-defence fight's effects (Modern IAF, modern-iaf/docs/campaign-plan.md §16.3): what an intercept throws out,
//! how a motor's flame and a re-entering warhead glow, and when a far boom is heard. Pure figures; the Godot side
//! (`shared/mission/damage_effects.gd`, `gpu_fx.gd`, `missile_fx.gd`, `shared/ai/ballistic.gd`) only draws them.
//!
//! The looks follow the night footage and reports of 2024–2026 (§16.3's sources): the motors' flames yellow to red
//! and seen across a city, the re-entering warheads "streaked comet-like", the intercepts "bright orange flashes" that
//! "illuminated the sky", "balls of fire" and burning pieces falling, the booms heard after the flashes. The sizes and
//! times below are inferred from those words and from the explosives' cube-root scaling.

use crate::Vec3;

/// The speed of sound near the ground (m/s): a boom `d` m away is heard d / 343 s after its flash.
pub const SOUND_SPEED: f64 = 343.0;
/// The air's density scale height (m), as the missiles' thin air (`missile.rs`).
const SCALE_HEIGHT: f64 = 7000.0;

/// A threat's warhead (kg) by its placed name (`shared/util/gltf.gd` UNITS): the Emad's 750 kg and the Ghadr's 750–800
/// kg payload, the Shahed-136's 20–50 kg (CSIS Missile Threat); the Kheibar Shekan's, the Shahed-238's and the Paveh's
/// are open (inferred: 500 kg, as the Shahed-136's 50 kg, 200 kg). An unknown name: 50 kg.
pub fn warhead_kg(name: &str) -> f64 {
    match name {
        "EMAD" => 750.0,
        "GHADR-1" => 775.0,
        "KHEIBAR SHEKAN" => 500.0,
        "PAVEH" | "QUDS" => 200.0,
        _ => 50.0,
    }
}

/// Whether a threat's engine shows a hot nozzle (a jet's; the Shahed-136's piston engine shows none: no glow of it is
/// reported). The Shahed-238's jet exhaust adds to its heat from behind (The War Zone, second-hand); the Paveh's is
/// open (inferred: a small turbojet as the 238's).
pub fn jet_nozzle(name: &str) -> bool {
    matches!(name, "SHAHED-238" | "PAVEH" | "QUDS")
}

/// A motor's flame by the missile's diameter (m): [plume length, plume width, glow diameter] (m). Inferred: a solid
/// motor's plume some 25 diameters long and 2.5 wide; the glow round it 15 diameters, at least 3 m (a Tamir's 0.16 m:
/// a 4 m plume; Arrow 2's 0.8 m booster: a 20 m plume, a 12 m glow).
pub fn flame(diameter: f64) -> [f64; 3] {
    let d = diameter.max(0.1);
    [25.0 * d, 2.5 * d, (15.0 * d).max(3.0)]
}

/// A re-entering body's glow at `speed` (m/s) and `height` (m): [brightness 0..1, the bright tail's length (m)]. The
/// heating goes as the density times the speed cubed; brightness is taken as the cube root of the density's share
/// times (speed / 2 km/s)³, so it lights some 60 km up, is strongest in the last 30 km and dies as the air slows the
/// body below about 1 km/s (inferred). The tail is the way flown in 0.15 s at that brightness.
pub fn reentry(speed: f64, height: f64) -> [f64; 2] {
    let rho = (-height.max(0.0) / SCALE_HEIGHT).exp();
    let b = (rho.cbrt() * (speed / 2000.0).powi(3)).clamp(0.0, 1.0);
    let b = if b < 0.03 { 0.0 } else { b };
    [b, b * speed * 0.15]
}

/// One burning piece an intercept throws: its velocity (m/s, the burst's own), how long it burns (s), its size (m).
#[derive(Clone, Copy, Debug)]
pub struct Piece {
    pub vel: Vec3,
    pub life: f64,
    pub size: f64,
}

/// An intercept: the flash, the fireball, the light it throws on the clouds and the ground, and the burning pieces.
#[derive(Clone, Debug)]
pub struct Burst {
    /// The flash's diameter (m) and its time (s).
    pub flash_m: f64,
    pub flash_s: f64,
    /// The fireball's diameter (m) and how long it glows (s).
    pub fireball_m: f64,
    pub fire_s: f64,
    /// The light pulse: its reach (m), peak energy and time to die away (s).
    pub light_m: f64,
    pub light_energy: f64,
    pub light_s: f64,
    pub pieces: Vec<Piece>,
}

/// The burst of a `kg` warhead (with the interceptor's) at an intercept; `seed` varies the pieces. Sizes go with the
/// cube root of the charge, k = (kg / 89)^(1/3), as the bomb hits' (`gpu_fx.gd bomb_hit`, k = 1 for a Mk 82): the
/// fireball 20 m · k (a Shahed's 50 kg: 16 m; an Emad's 750 kg: 41 m) glowing 1.5 s · k, the flash twice that dying
/// over 0.25 s · k, the light
/// reaching 2 km · k and dying in 0.5 s · k; 16 + 12 k burning pieces flung at 30–110 m/s · √k, burning 2–6 s
/// (inferred: the footage's "balls of fire" and falling remnants).
pub fn burst(kg: f64, seed: u64) -> Burst {
    let k = (kg.max(1.0) / 89.0).cbrt();
    let mut rng = Rng(seed ^ 0x9e37_79b9_7f4a_7c15);
    let n = (16.0 + 12.0 * k).round() as usize;
    let pieces = (0..n)
        .map(|_| {
            // A direction on the sphere, a little upward (the burst's own speed lifts the pieces before they fall).
            let z = rng.range(-1.0, 1.0);
            let a = rng.range(0.0, std::f64::consts::TAU);
            let r = (1.0 - z * z).sqrt();
            let dir = Vec3::new(r * a.cos(), r * a.sin(), z + 0.3);
            let len = dir.length().max(1e-6);
            Piece {
                vel: dir * (rng.range(30.0, 110.0) * k.sqrt() / len),
                life: rng.range(2.0, 6.0),
                size: rng.range(0.6, 1.6) * k,
            }
        })
        .collect();
    Burst {
        flash_m: 40.0 * k,
        flash_s: 0.25 * k,
        fireball_m: 20.0 * k,
        fire_s: 1.5 * k,
        light_m: 2000.0 * k,
        light_energy: 40.0 * k,
        light_s: 0.5 * k,
        pieces,
    }
}

/// The light pulse's share of its peak `t` s after the flash: up at once, dying away over `light_s` (exp, 0 after).
pub fn pulse(t: f64, light_s: f64) -> f64 {
    if !(0.0..light_s).contains(&t) { 0.0 } else { (-4.0 * t / light_s).exp() }
}

/// A far boom `dist` m away from a `kg` warhead: [delay (s), volume (dB), low-pass cut-off (Hz)]. Heard to 3 km · k at
/// full level (the explosions' 3 km, `sound.md`), then 6 dB fainter per doubling; the air takes the highs with the
/// distance (inferred: 8 kHz at 1 km, 400 Hz at 20 km).
pub fn boom(dist: f64, kg: f64) -> [f64; 3] {
    let k = (kg.max(1.0) / 89.0).cbrt();
    let near = 3000.0 * k;
    let db = if dist <= near { 0.0 } else { -20.0 * (dist / near).log10() };
    let cut = (8000.0 * (1000.0 / dist.max(1000.0))).max(400.0);
    [dist.max(0.0) / SOUND_SPEED, db, cut]
}

/// A small fixed generator (splitmix64): the pieces repeat for a seed.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }

    fn range(&mut self, a: f64, b: f64) -> f64 {
        a + (b - a) * self.next()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bursts_scale_with_the_charge() {
        let shahed = burst(warhead_kg("SHAHED-136"), 1);
        let emad = burst(warhead_kg("EMAD"), 1);
        assert!(emad.fireball_m > 2.0 * shahed.fireball_m - 1.0 && emad.fireball_m > 35.0, "{}", emad.fireball_m);
        assert!(emad.pieces.len() > shahed.pieces.len());
        assert_eq!(burst(50.0, 7).pieces[3].vel, burst(50.0, 7).pieces[3].vel, "a seed repeats");
        assert!(shahed.pieces.iter().all(|p| (2.0..=6.0).contains(&p.life) && p.vel.length() > 1.0));
    }

    #[test]
    fn reentry_glows_low_and_fast_only() {
        assert_eq!(reentry(2800.0, 150_000.0)[0], 0.0, "no air up there");
        assert!(reentry(2500.0, 20_000.0)[0] > 0.5, "bright in the last tens of km");
        assert_eq!(reentry(300.0, 1000.0)[0], 0.0, "slowed: out");
    }

    #[test]
    fn booms_come_late_and_faint() {
        let [delay, db, cut] = boom(17_150.0, 750.0);
        assert!((delay - 50.0).abs() < 1e-9);
        assert!(db < -5.0 && cut < 1000.0);
        assert_eq!(boom(500.0, 50.0)[1], 0.0);
        assert!(pulse(0.0, 0.5) == 1.0 && pulse(0.6, 0.5) == 0.0);
    }
}
