//! The 1998 game's damage model (docs/damage.md): the blast formula (FUN_004642f0), the damage levels (FUN_004a8da0),
//! the AI-skill scaling, the player's systems-damage pick (FUN_0045cd80 / FUN_0045cf20), the destruction motion
//! (FUN_004971ae / FUN_00497b7c), the strength and size a unit takes from its bdb object, and the colliders
//! (FUN_0043b1c0). `shared/mission/damage_model.gd` wraps them; the state machine that uses them stays in
//! `mission_runtime.gd`. Vectors are Godot's single-precision world vectors (X east, Y north, Z up), computed in single
//! precision where the scripts did.

use std::f64::consts::{PI, TAU};

/// MStatus+0x10 thresholds (FUN_004a8da0): >= 1.0 level 5, >= 0.8 level 3.
pub const DESTROY_AT: f64 = 1.0;
pub const HIT_AT: f64 = 0.8;
/// A hit counts only when it adds at least 0.01 (0x603108) or destroys (FUN_004a97b0).
pub const MIN_STEP: f64 = 0.01;
/// The AI skill's scale for units not on the player's side (FUN_004642f0): Rookie, Normal, Expert.
pub const SKILL_SCALE: [f64; 3] = [0.8, 0.9, 1.0];
/// Damage smoke of a hit controlled aircraft: starts at 0.25, kept after 20 s from 0.5.
pub const SMOKE_AT: f64 = 0.25;
pub const SMOKE_KEEP_AT: f64 = 0.5;
/// Unit states (MStatus+0xc).
pub const ALIVE: i64 = 1;
pub const HIT: i64 = 3;
pub const DESTROYED: i64 = 4;
pub const EXPLODED: i64 = 5;
/// The classes that answer the player's hit on its own side (FUN_005515d0).
pub const FRIENDLY_VOICE_CLASSES: [i64; 11] = [1, 2, 3, 5, 6, 8, 9, 10, 0xf, 0x10, 0x1c];
/// After one friendly-hit call, no other for 10 s.
pub const FRIENDLY_VOICE_WINDOW: f64 = 10.0;
/// Gravity, and the fixed-wing fall's 4 g (0x63d0e4).
pub const G: f64 = 9.806;
pub const FIXED_WING_G: f64 = 39.224;
/// FlightModel/pitchEpsilon (5°, 0x8320f8).
pub const PITCH_EPS: f64 = 5.0;

/// FUN_004642f0: damage of a blast at `point` of `power` within `radius` on a target at `pos` of `size`. Per axis the
/// distance less the size (at least 0, stored back in single precision); outside the radius on any axis nothing, else
/// |(dx - R)(dy - R)(dz - R)| · power / R³.
pub fn blast(pos: [f32; 3], size: f64, point: [f32; 3], power: f64, radius: f64) -> f64 {
    if radius <= 0.0 {
        return 0.0;
    }
    let mut d = [0f32; 3];
    for ((d, p), q) in d.iter_mut().zip(pos).zip(point) {
        *d = ((f64::from((p - q).abs()) - size).max(0.0)) as f32;
        if f64::from(*d) > radius {
            return 0.0;
        }
    }
    let [x, y, z] = d.map(f64::from);
    ((x - radius) * (y - radius) * (z - radius)).abs() * power / (radius * radius * radius)
}

/// Ours (Modern IAF, modern-iaf/docs/campaign-plan.md §9.4 item 5): a burst inside a hardened target that a
/// penetrator went through takes this many times the blast's share (inferred: a confined burst; no public figure).
pub const CONFINED: f64 = 2.0;
/// Ours: the share of a blast a hardened target takes from a burst outside it (on its roof, beside it, or from a
/// weapon that does not go through it; inferred).
pub const SHELL: f64 = 0.25;

/// Ours (campaign-plan.md §9.4 item 5): the one hardened unit a weapon bursting at `point` that goes through
/// `penetration_m` of reinforced concrete bursts inside, of `units` (position, blast size, `hardness_m`): of those it
/// lands on (within the record's radius, 2 × size, on both ground axes: a shelter's width) whose hardness it reaches,
/// the nearest on the ground (a row's neighbours' boxes overlap). None for a burst outside every one.
pub fn through_hit(units: &[([f32; 3], f64, f64)], point: [f32; 3], penetration_m: f64) -> Option<usize> {
    let ground = |p: [f32; 3]| f64::from(p[0] - point[0]).hypot(f64::from(p[1] - point[1]));
    units
        .iter()
        .enumerate()
        .filter(|(_, (p, size, hard))| {
            *hard > 0.0 && penetration_m >= *hard && (0..2).all(|k| f64::from((p[k] - point[k]).abs()) <= 2.0 * size)
        })
        .min_by(|a, b| ground(a.1.0).total_cmp(&ground(b.1.0)))
        .map(|(i, _)| i)
}

/// Ours: the factor on `blast`'s damage for a unit with `hardness_m` of reinforced concrete. A soft unit (0, every
/// unit of the 1998 game) takes the blast as it is (1); the unit a penetrator bursts inside (`inside`, `through_hit`)
/// CONFINED; any other burst on a hardened unit is outside: SHELL.
pub fn hard_share(hardness_m: f64, inside: bool) -> f64 {
    if hardness_m <= 0.0 {
        1.0
    } else if inside {
        CONFINED
    } else {
        SHELL
    }
}

/// The rest of FUN_004642f0: `dmg` scaled by the AI skill (`ai_level` 0..2) for a unit not on the player's side
/// (unless `no_skill_scale`), added to `damage` as a share of `strength`. Returns (new damage, destroyed).
pub fn add_damage(
    damage: f64,
    dmg: f64,
    strength: f64,
    enemy: bool,
    ai_level: i64,
    no_skill_scale: bool,
) -> (f64, bool) {
    let mut dmg = dmg;
    if enemy && (0..2).contains(&ai_level) && !no_skill_scale {
        dmg *= SKILL_SCALE[ai_level as usize];
    }
    if strength <= dmg {
        return (1.0, true);
    }
    let mut damage = damage;
    if strength != 0.0 {
        damage += dmg / strength;
    }
    if damage >= DESTROY_AT { (1.0, true) } else { (damage, false) }
}

/// FUN_004a97b0's count: a hit with `dmg` on a unit at `old` damage. Returns (new damage, destroyed, counted): a hit
/// counts when it destroys or adds at least `MIN_STEP`.
pub fn hit(old: f64, dmg: f64, strength: f64, enemy: bool, ai_level: i64, no_skill_scale: bool) -> (f64, bool, bool) {
    let (new, kill) = add_damage(old, dmg, strength, enemy, ai_level, no_skill_scale);
    (new, kill, kill || new - old >= MIN_STEP)
}

/// FUN_005515d0: who says the friendly-hit call.
pub fn friendly_voice(target_flying: bool, partner_flying: bool) -> &'static str {
    if target_flying {
        "VOC_TARGET_SAY_FRIENDLY_HIT"
    } else if partner_flying {
        "VOC_WINGMAN_SAY_FRIENDLY_HIT"
    } else {
        "VOC_TOWER_SAY_FRIENDLY_HIT"
    }
}

/// FUN_005515d0's gate: the player's hit (`by_player`) on another unit (`on_player` false) of its own side, of a class
/// that answers, outside the window that started at `t0`.
pub fn friendly_call_due(by_player: bool, on_player: bool, same_side: bool, klass: i64, now: f64, t0: f64) -> bool {
    by_player
        && !on_player
        && same_side
        && FRIENDLY_VOICE_CLASSES.contains(&klass)
        && !(now >= t0 && now <= t0 + FRIENDLY_VOICE_WINDOW)
}

/// FUN_004a8da0: the level a damage fraction asks for (-1 none).
pub fn level_for(damage: f64) -> i64 {
    if damage >= DESTROY_AT {
        EXPLODED
    } else if damage >= HIT_AT {
        HIT
    } else {
        -1
    }
}

/// What a damage-level change does (FUN_004a8ae0 / FUN_004a8da0).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Transition {
    /// The requested level kept (MStatus+0x28).
    pub requested: i64,
    /// The new state.
    pub state: i64,
    /// The damage is stored (it is within 0..1).
    pub store: bool,
    /// The state entered now (HIT, DESTROYED, EXPLODED), 0 none.
    pub entered: i64,
}

/// FUN_004a8ae0 on a unit in `state` (not EXPLODED) with `requested`: damage `damage`, level `level` (1..5 sets it,
/// else the damage's level when it has one).
pub fn transition(state: i64, requested: i64, damage: f64, level: i64) -> Transition {
    let requested = if (1..=5).contains(&level) {
        level
    } else {
        let l = level_for(damage);
        if l > 0 { l } else { requested }
    };
    let entered = match requested {
        HIT if state == ALIVE => HIT,
        DESTROYED | EXPLODED if state == ALIVE || state == HIT => requested,
        _ => 0,
    };
    Transition {
        requested,
        state: if entered != 0 { entered } else { state },
        store: (0.0..=1.0).contains(&damage),
        entered,
    }
}

/// FUN_004a9c60 for a unit left alive at `damage`: (the controller's hit reaction runs: a controlled aircraft with
/// damage, the damage smoke starts: from `SMOKE_AT` without a running check, not destroyed).
pub fn alive_reaction(klass: i64, damage: f64, smoke_timer: bool, state: i64) -> (bool, bool) {
    if klass != 0x1c || damage <= 0.0 {
        return (false, false);
    }
    (true, damage >= SMOKE_AT && !smoke_timer && state != EXPLODED && state != DESTROYED)
}

/// The damage codes' gates (FUN_0045cf20): may system `n` be damaged. `flags` the damage flags 0..24.
pub fn system_allowed(n: i64, flags: &[bool], twin: bool, player: bool, ecm: bool, cut_out: bool) -> bool {
    let flag = |i: usize| flags.get(i).copied().unwrap_or(false);
    if !twin && [9, 3, 0x17, 0x11].contains(&n) {
        return false;
    }
    if !player && [3, 2, 7, 5].contains(&n) {
        return false;
    }
    if (n == 1 && !ecm) || (cut_out && n == 2) || n == 3 {
        return false;
    }
    if n != 2 {
        return true;
    }
    !(flag(9) || flag(0x17) || flag(0x11))
}

/// FUN_0045cd80: the system a hit that left the jet at `damage` breaks (0 none), and the cut-out flag after it. `rand`
/// draws the CRT rand() (0..32767), as many times and in the order the exe does.
pub fn pick_system(
    damage: f64,
    flags: &[bool],
    twin: bool,
    player: bool,
    ecm: bool,
    cut_out: bool,
    rand: &mut dyn FnMut() -> i64,
) -> (i64, bool) {
    if damage <= 0.0 {
        return (0, cut_out);
    }
    let mut cut_out = cut_out;
    let flag = |i: i64| usize::try_from(i).ok().and_then(|i| flags.get(i).copied()).unwrap_or(false);
    let mut n = 0;
    let mut tries = 0;
    while tries <= 9 {
        n = if tries + 1 < 9 {
            if damage < 0.33 {
                rand() % 6
            } else if damage < 0.66 {
                rand() % 9 + 5
            } else {
                rand() % 12 + 13
            }
        } else {
            rand() % 24
        };
        if n == 2 || n == 3 {
            cut_out = true;
        }
        let allowed = |n: i64, cut_out: bool| system_allowed(n, flags, twin, player, ecm, cut_out);
        if n > 0 && n < 25 && (flag(n) || !allowed(n, cut_out)) {
            let step = if rand() % 2 == 1 { 1 } else { -1 };
            if n < 0x17 && n != 1 && n >= 1 {
                n += step;
            }
            while n > 0 && n < 0x17 && n != 1 && (!allowed(n, cut_out) || flag(n)) {
                n += step;
            }
        }
        if (0..25).contains(&n) && flag(n) {
            n = 0;
        }
        tries += 1;
        if n != 0 {
            break;
        }
    }
    if !(0..=24).contains(&n) || !system_allowed(n, flags, twin, player, ecm, cut_out) {
        n = 0;
    }
    (n, cut_out)
}

/// The mover kind (mover +0x58, FUN_00465f83) of a unit class.
pub fn mover_kind(klass: i64) -> i64 {
    match klass {
        5 | 6 | 8..=11 => 1,
        3 | 0x1c => 2,
        1 | 2 => 3,
        0xf | 0x10 => 4,
        0x16..=0x1a => 5,
        7 => 6,
        _ => 7,
    }
}

/// A destruction motion (motion 0x14, FUN_004971ae): the mover kind, the start position and attitude (pitch, roll,
/// heading, degrees), the velocity, its time `t_end` (s), the roll sense `s`, whether the 0.5 s end check runs, the
/// helicopter's turns `n` and yaw rate, a falling jet's pull downwards `g` (m/s²; the exe's four g, Modern IAF's one
/// where a crew ejects).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fall {
    pub kind: i64,
    pub p0: [f32; 3],
    pub a0: [f32; 3],
    pub v0: [f32; 3],
    pub t_end: f64,
    pub s: f64,
    pub timer: bool,
    pub n: i64,
    pub yaw_rate: f64,
    pub g: f64,
}

/// FUN_004971ae: the fall of a unit of `klass` at `pos` with attitude `angles`, velocity `vel` over terrain `ground`.
/// `rand` draws the CRT rand() (0..32767) in the exe's order.
pub fn fall_start(
    klass: i64,
    pos: [f32; 3],
    angles: [f32; 3],
    vel: [f32; 3],
    ground: f64,
    rand: &mut dyn FnMut() -> i64,
) -> Fall {
    let kind = mover_kind(klass);
    let mut u = || rand() as f64 / 32767.0;
    let mut m = Fall {
        kind,
        p0: pos,
        a0: angles,
        v0: [0.0; 3],
        t_end: 0.1,
        s: (u() - 0.5) * 2.0,
        timer: false,
        n: 0,
        yaw_rate: 0.0,
        g: FIXED_WING_G,
    };
    match kind {
        1 | 4 | 6 => m.t_end = 0.5 + 0.5 * u(),
        2 | 3 => {
            let mut v = vel;
            if kind == 3 {
                v[2] = f64::from(v[2]).clamp(-10.0, 10.0) as f32;
            }
            m.v0 = v;
            let h = f64::from(pos[2]) + 10.0;
            let over_water = ground < 0.1 && kind == 3;
            if h > 0.0 || over_water {
                let vz = f64::from(v[2]);
                m.t_end = if kind == 2 { 1e8 } else { (vz + (vz * vz + 19.612 * h).max(0.0).sqrt()) / G };
            }
            if m.t_end <= 0.0 {
                m.t_end = 0.1;
            }
            m.timer = true;
            m.n = (3.0 * u()) as i64;
            m.yaw_rate = u() * PI;
        }
        _ => m.v0 = vel,
    }
    let pitch = f64::from(angles[0]);
    if kind == 2 && pitch > -85.0 && pitch < 90.0 {
        m.s = -1.0;
    }
    m
}

/// Godot's `move_toward`.
fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta { to } else { from + (to - from).signum() * delta }
}

/// FUN_00497b7c: position and attitude `tau` s into the fall (the terrain clamp is the caller's). `keep_heading`: a
/// falling jet keeps its heading (ours; the exe's reads 0).
pub fn fall_at(m: &Fall, tau: f64, keep_heading: bool) -> ([f32; 3], [f32; 3]) {
    let az = if m.kind == 2 {
        -m.g
    } else if m.kind == 4 {
        0.0
    } else {
        -G
    };
    let t = tau as f32;
    let dz = (0.5 * az * tau * tau) as f32;
    let p = [m.p0[0] + m.v0[0] * t, m.p0[1] + m.v0[1] * t, m.p0[2] + m.v0[2] * t + dz];
    let [ax, ay, az0] = m.a0.map(f64::from);
    let deg = 180.0 / PI;
    let a = match m.kind {
        2 => {
            let roll = ay + m.s * PI * tau * deg;
            let mut pitch = move_toward(ax, -(90.0 - PITCH_EPS), 18.0 * tau);
            if !(ax > -85.0 && ax < 90.0) && m.s > 0.0 {
                pitch = -95.0;
            }
            [pitch, roll, if keep_heading { az0 } else { 0.0 }]
        }
        3 if tau < m.t_end => {
            let th = ax * (PI / 180.0);
            let w = (m.n as f64 * TAU - m.s * th) / m.t_end;
            [(th + m.s * w * tau) * deg, ay * (1.0 - tau / m.t_end), az0 + m.s * m.yaw_rate * tau * deg]
        }
        3 => [ax, ay, 0.0],
        _ => [ax, ay, az0],
    };
    (p, a.map(|v| v as f32))
}

/// The damage object's strength (bdb Objects 0x56e), 10 when 0.
pub fn strength_of(v: f64) -> f64 {
    if v != 0.0 { v } else { 10.0 }
}

/// The blast size: half the spawn radius (bdb Objects 0x564), 5 m when <= 0 or for a fire sensor (class 0x12).
pub fn size_of(radius: f64, klass: i64) -> f64 {
    0.5 * if klass == 0x12 || radius <= 0.0 { 5.0 } else { radius }
}

/// FUN_0043b1c0: a unit's collision [group, mask]; none for runways and their lights (type 450), trees, sensors …
pub fn collider(klass: i64, type_code: i64) -> Option<[i64; 2]> {
    match klass {
        1 | 2 | 3 | 0x1c => Some([2, 0x1b]),
        5 | 6 => Some([8, 0]),
        8..=0xb => Some([1, 0]),
        0xc | 0xd if type_code != 450 => Some([1, 0]),
        0xf | 0x10 => Some([0x10, 0]),
        0x16..=0x1a => Some([4, 0x19]),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn blast_falls_off_per_axis() {
        assert_eq!(blast([0.0; 3], 0.0, [0.0; 3], 100.0, 50.0), 100.0);
        assert_eq!(blast([25.0, 0.0, 0.0], 0.0, [0.0; 3], 100.0, 50.0), 50.0);
        assert_eq!(blast([30.0, 0.0, 0.0], 10.0, [0.0; 3], 100.0, 40.0), 50.0);
        assert_eq!(blast([0.0, 60.0, 0.0], 0.0, [0.0; 3], 100.0, 50.0), 0.0);
    }

    /// Our damage scale (modern-iaf/docs/data-formats.md §6): 50 a kilogram of fill; the Mk 84's 429 kg, the
    /// BLU-109's 250 kg, the GBU-28's BLU-113 286 kg (docs/real-weapons.md §1.6), their penetration in reinforced
    /// concrete (modern_weapons.gd RECORDS) and the shelter's record (data/db/units/target_shelter.json).
    const MK84: (f64, f64) = (21_450.0, 0.0);
    const BLU109: (f64, f64) = (12_500.0, 1.22);
    const GBU28: (f64, f64) = (14_300.0, 6.7);
    const SHELTER: (f64, f64, f64) = (24_000.0, 4.875, 1.0);

    /// A direct hit's damage (the share of the shelter's strength) of weapon `w` on the shelter at `ai_level`.
    fn on_shelter(w: (f64, f64), ai_level: i64) -> f64 {
        let (strength, size, hard) = SHELTER;
        let at = [3.0, -4.0, 0.0];
        let inside = through_hit(&[([0.0; 3], size, hard)], at, w.1) == Some(0);
        let dmg = blast([0.0; 3], size, at, w.0, 100.0) * hard_share(hard, inside);
        add_damage(0.0, dmg, strength, true, ai_level, false).0
    }

    #[test]
    fn soft_targets_take_the_blast_as_it_is() {
        // Every 1998 unit (no hardness): the factor is 1, a penetrator or not, so the original's damage stands.
        for inside in [false, true] {
            assert_eq!(hard_share(0.0, inside), 1.0);
        }
        assert_eq!(through_hit(&[([0.0; 3], 5.0, 0.0)], [0.0; 3], 6.7), None, "no soft unit is burst inside");
        // Against a soft target the Mk 84 (more fill) beats the penetrators.
        let soft = |w: (f64, f64)| blast([0.0; 3], 5.0, [0.0; 3], w.0, 100.0) * hard_share(0.0, false);
        assert!(soft(MK84) > soft(GBU28) && soft(GBU28) > soft(BLU109));
    }

    #[test]
    fn penetrators_beat_the_mk84_on_a_shelter() {
        for lvl in 0..3 {
            let (mk84, blu, gbu28) = (on_shelter(MK84, lvl), on_shelter(BLU109, lvl), on_shelter(GBU28, lvl));
            assert!(blu > mk84 && gbu28 > mk84, "level {lvl}: {mk84} {blu} {gbu28}");
            // One penetrator on the shelter puts it out at every skill; a Mk 84 only damages it.
            assert!(blu >= HIT_AT && gbu28 >= HIT_AT, "level {lvl}: {blu} {gbu28}");
            assert!(mk84 < 0.25, "level {lvl}: {mk84}");
            // Four Mk 84 hits are needed at the least (Expert), five at Rookie.
            assert!(3.0 * mk84 < HIT_AT && (if lvl == 0 { 5.0 } else { 4.0 }) * mk84 >= HIT_AT, "level {lvl}: {mk84}");
        }
        // At Expert one penetrator destroys it.
        assert_eq!(on_shelter(BLU109, 2), 1.0);
        assert_eq!(on_shelter(GBU28, 2), 1.0);
        let one = |at: [f32; 3], pen: f64| through_hit(&[([0.0; 3], 4.875, 1.0)], at, pen);
        // Anywhere on its 19.5 m width a penetrator bursts inside; beside it (21.3 m off) outside.
        assert_eq!(one([9.0, -9.0, 0.0], 1.22), Some(0));
        assert_eq!(one([17.9, -11.6, 0.0], 6.7), None);
        // A penetrator that does not go through (the BLU-109 under 1.5 m) bursts on the roof.
        assert_eq!(through_hit(&[([0.0; 3], 4.875, 1.5)], [0.0; 3], 1.22), None);
        assert_eq!(one([0.0; 3], 0.0), None, "a Mk 84 bursts on the roof");
    }

    #[test]
    fn a_penetrator_in_a_rows_overlap_bursts_in_the_nearest_shelter_only() {
        // Isfahan's row: 21.3 m apart along 123° (east 17.9, north -11.6); the boxes (19.5 m) overlap where
        // 8.15 <= east <= 9.75 and -9.75 <= north <= -1.85.
        let row = [([0.0; 3], 4.875, 1.0), ([17.9, -11.6, 0.0], 4.875, 1.0)];
        assert_eq!(through_hit(&row, [8.5, -2.5, 0.0], 1.22), Some(0), "nearer the first");
        assert_eq!(through_hit(&row, [9.7, -9.5, 0.0], 1.22), Some(1), "nearer the second");
        // The other takes the ordinary burst.
        assert_eq!((hard_share(1.0, true), hard_share(1.0, false)), (CONFINED, SHELL));
    }

    #[test]
    fn levels_and_damage() {
        assert_eq!((level_for(0.79), level_for(0.8), level_for(1.0)), (-1, HIT, EXPLODED));
        assert_eq!(add_damage(0.0, 50.0, 100.0, true, 0, false), (0.4, false));
        assert_eq!(add_damage(0.0, 50.0, 100.0, true, 0, true), (0.5, false));
        assert_eq!(add_damage(0.5, 60.0, 100.0, false, 0, false), (1.0, true));
        assert!(!hit(0.0, 0.5, 100.0, false, 2, false).2, "below the step");
        let t = transition(ALIVE, -1, 0.85, -1);
        assert_eq!(t, Transition { requested: HIT, state: HIT, store: true, entered: HIT });
        assert_eq!(transition(HIT, HIT, 0.0, EXPLODED).entered, EXPLODED);
        assert_eq!(transition(HIT, HIT, 0.9, -1).entered, 0, "already going down");
    }

    #[test]
    fn engine_cut_out_never_picked() {
        let flags = [false; 25];
        let mut seed = 12345u32;
        for _ in 0..2000 {
            let mut rand = || {
                seed = seed.wrapping_mul(214013).wrapping_add(2531011);
                i64::from((seed >> 16) & 0x7fff)
            };
            let (n, _) = pick_system(0.5, &flags, false, true, false, false, &mut rand);
            assert!(n != 2 && n != 3 && (0..=24).contains(&n));
        }
    }

    #[test]
    fn falls() {
        let mut r = || 16383;
        let f = fall_start(0x1c, [0.0, 0.0, 1000.0], [0.0; 3], [100.0, 0.0, 0.0], 0.0, &mut r);
        assert!(f.timer && f.t_end == 1e8 && f.s == -1.0 && f.kind == 2);
        let (p, a) = fall_at(&f, 1.0, false);
        assert_eq!((p[0], a[0], a[2]), (100.0, -18.0, 0.0));
        assert_eq!(collider(0xc, 450), None);
        assert_eq!(size_of(0.0, 3), 2.5);
    }
}
