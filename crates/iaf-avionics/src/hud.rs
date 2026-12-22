//! The HUD's weapon values (the cockpit snapshot `FUN_00456520` → `FUN_00445bb0`): the MRM shoot cue and the HARM's
//! "In Range" (`FUN_00460ee0` / `FUN_00460ac0`), the lock bearing (state+0x4c, `FUN_00429390` ← `FUN_0044e770`), the
//! missile counts of the SRM / MRM windows and the CCIP time-to-go cap (`FUN_00445db0`).

use crate::missile::Dlz;
use crate::stores::Stores;
use crate::vec3::{Vec3, wrap_pi};

/// The mode-5 object's time-to-go is capped at 1000 s in the cockpit state (+0x638).
const TTG_MAX: f64 = 1000.0;
/// Metres per NM of the radar range (R+0x2748).
const NM: f64 = 1853.0;

/// The HUD range scale's rows (`FUN_005397a0`, HUD modes 1 / 2 / 7 with a radar lock), down from the scale's top.
#[derive(Debug, PartialEq)]
pub struct RangeScale {
    /// The DLZ bracket at the min (S+0x350) and max (S+0x348) range, held on the scale.
    pub min: i32,
    pub max: i32,
    /// The lock's range caret (S+0x388), not held.
    pub caret: i32,
}

/// The range scale `h` px high over the radar range (NM); without a DLZ its ranges read 0 (the bracket at the bottom).
pub fn range_scale(h: i32, range_nm: f64, dlz: Option<Dlz>, dist: f64) -> RangeScale {
    let k = f64::from(h) / (range_nm * NM);
    let row = |m: f64| h - (m * k) as i32;
    let z = dlz.unwrap_or(Dlz { max: 0.0, min: 0.0 });
    RangeScale { min: row(z.min).clamp(0, h), max: row(z.max).clamp(0, h), caret: row(dist) }
}

/// The MRM shoot cue (state+0x1010): the predicted point inside the circle, rounds left, the radar in A-A and the target
/// between the DLZ's min and max.
pub fn shoot_cue(inside: bool, rounds_left: bool, radar_aa: bool, dlz: Option<Dlz>, dist: f64) -> bool {
    inside && rounds_left && radar_aa && dlz.is_some_and(|z| dist >= z.min && dist <= z.max)
}

/// The SRM shoot cue (`FUN_00461290` → state+0x1010, HUD mode 1): the seeker's lock (0x82f6ec, already off without
/// rounds on the station), rounds on the selected station (`FUN_00456cd0`) and min ≤ dist ≤ max of the DLZ and
/// distance the mode-1 circle (`FUN_00462c10`) last wrote into its statics (0x82f6a8 max / 0x82f6b0 min, 0x82f6f0):
/// written only with a radar lock and a seeker target, kept otherwise, 0 at start (the cue then follows the lock).
/// No in-circle and no radar A-A test, unlike the MRM's.
pub fn srm_shoot_cue(lock: bool, rounds_left: bool, max: f64, min: f64, dist: f64) -> bool {
    lock && rounds_left && dist >= min && dist <= max
}

/// The HARM's "In Range" (+0xdf0): rounds left and the selected emitter nearer than the DLZ max.
pub fn harm_in_range(rounds_left: bool, dlz: Option<Dlz>, dist: f64) -> bool {
    rounds_left && dlz.is_some_and(|z| dist < z.max)
}

/// The locked target's bearing from the own heading (rad, wrapped ±π; the caret on the missile circle).
pub fn lock_bearing(own: Vec3, yaw: f64, target: Vec3) -> f64 {
    let d = target - own;
    wrap_pi(d.x.atan2(d.y) - yaw)
}

/// The SRM (570 / 580) and MRM (600 / 610) rounds over every station.
pub fn missile_counts(stores: &Stores) -> (i64, i64) {
    stores.stations().fold((0, 0), |(srm, mrm), (_, s)| match s.weapon.type_code {
        570 | 580 => (srm + s.displayed(), mrm),
        600 | 610 => (srm, mrm + s.displayed()),
        _ => (srm, mrm),
    })
}

/// The cockpit's "has a target" flag S+0x3a4 (`FUN_00456520` → `FUN_00445da0`, every frame): the radar's TWS
/// selection (radar mode 5, `FUN_004adab0`) or lock (`FUN_004ada80`), the HARM sensor's target (ctl+0x44c vfunc +0x1c
/// `FUN_0045c1f0`), or in HUD mode 1 the IR seeker's target (the mode's sight vfunc +0x28). The text block writes
/// "AUD" from it in HUD mode 1 without a radar lock (`FUN_0052ef20` @52f437).
pub fn has_target(radar_target: bool, harm_target: bool, hud_mode: i64, seeker_target: bool) -> bool {
    radar_target || harm_target || (hud_mode == 1 && seeker_target)
}

/// The CCIP time-to-go as the cockpit gets it.
pub fn ttg_shown(ttg: f64) -> f64 {
    ttg.min(TTG_MAX)
}

/// The F-15E's laser fire button (TO 1F-15E-1 p. 1-69): with the HUD in command in NAV (`hud_mode` 0) and no laser
/// firing it cages / uncages the velocity vector (the new state); None: it works the laser.
pub fn cage_key(caged: bool, hud_mode: i64, in_cmd: bool, lasing: bool) -> Option<bool> {
    (hud_mode == 0 && in_cmd && !lasing).then_some(!caged)
}

/// The velocity vector stays caged in NAV only: NAV selected anew finds it at its true place (p. 1-102).
pub fn cage_kept(caged: bool, hud_mode: i64) -> bool {
    caged && hud_mode == 0
}

/// Where the HUD's target comes from.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TargetFrom {
    None,
    /// The radar's lock.
    Lock,
    /// The radar's designated ground point.
    Radar,
    /// The targeting pod's aim point.
    Pod,
}

/// The HUD's target, and whether its range is a radar or laser range (the F-15E reticle's range bar). On the F-15E
/// (`f15e`) the laser's range comes first, then the radar's: the pod's point is taken over the radar's lock or
/// designated point only while lasing (p. 1-71). Elsewhere the lock, then the pod, then the designated point.
pub fn target_from(lock: bool, radar_ground: bool, pod: bool, lasing: bool, f15e: bool) -> (TargetFrom, bool) {
    let pod = pod && !(f15e && radar_ground && !lasing);
    let from = if lock && !(f15e && lasing && pod) {
        TargetFrom::Lock
    } else if pod {
        TargetFrom::Pod
    } else if radar_ground {
        TargetFrom::Radar
    } else {
        TargetFrom::None
    };
    (from, lock || !pod || lasing)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::f64::consts::PI;

    #[test]
    fn has_target_flag() {
        assert!(has_target(false, false, 1, true));
        assert!(!has_target(false, false, 2, true), "the seeker counts only in HUD mode 1");
        assert!(has_target(true, false, 2, false) && has_target(false, true, 8, false));
        assert!(!has_target(false, false, 1, false));
    }

    #[test]
    fn cues() {
        let z = Some(Dlz { max: 10000.0, min: 2000.0 });
        assert!(shoot_cue(true, true, true, z, 5000.0));
        assert!(!shoot_cue(true, true, true, z, 1000.0) && !shoot_cue(true, true, false, z, 5000.0));
        assert!(srm_shoot_cue(true, true, 0.0, 0.0, 0.0), "the statics at start: the cue follows the lock");
        assert!(
            srm_shoot_cue(true, true, 10000.0, 2000.0, 5000.0) && !srm_shoot_cue(true, true, 10000.0, 2000.0, 1000.0)
        );
        assert!(!srm_shoot_cue(false, true, 10000.0, 2000.0, 5000.0) && !srm_shoot_cue(true, false, 0.0, 0.0, 0.0));
        assert!(harm_in_range(true, z, 9000.0) && !harm_in_range(true, None, 9000.0));
        assert!((lock_bearing(Vec3::ZERO, 0.1, Vec3::new(0.0, -1.0, 0.0)) - (PI - 0.1)).abs() < 1e-12);
    }

    #[test]
    fn the_laser_key_cages_in_nav_in_command_only() {
        assert_eq!(cage_key(false, 0, true, false), Some(true));
        assert_eq!(cage_key(true, 0, true, false), Some(false));
        for (mode, cmd, lasing) in [(5, true, false), (0, false, false), (0, true, true)] {
            assert_eq!(cage_key(false, mode, cmd, lasing), None, "{mode} {cmd} {lasing}");
        }
        assert!(cage_kept(true, 0) && !cage_kept(true, 5));
    }

    #[test]
    fn the_hud_target_laser_then_radar_on_the_f15e() {
        use TargetFrom::*;
        // lock, radar ground, pod, lasing
        assert_eq!(target_from(false, true, true, false, true), (Radar, true));
        assert_eq!(target_from(false, true, true, true, true), (Pod, true));
        assert_eq!(target_from(true, false, true, true, true), (Pod, true));
        assert_eq!(target_from(true, false, true, false, true), (Lock, true));
        assert_eq!(target_from(false, false, true, false, true), (Pod, false), "the pod alone: no range bar");
        assert_eq!(target_from(false, false, false, false, true), (None, true));
        // The other jets: the lock first, the pod over the designated point.
        assert_eq!(target_from(true, true, true, true, false), (Lock, true));
        assert_eq!(target_from(false, true, true, false, false), (Pod, false));
    }

    #[test]
    fn range_scale_rows() {
        // 10 NM over 66 px: 5 NM half way, the DLZ max beyond the scale held at the top, the caret not held.
        let z = Some(Dlz { max: 30000.0, min: 1853.0 });
        assert_eq!(range_scale(66, 10.0, z, 9265.0), RangeScale { min: 60, max: 0, caret: 33 });
        assert_eq!(range_scale(66, 10.0, z, 37060.0).caret, -66);
        assert_eq!(range_scale(66, 10.0, None, 0.0), RangeScale { min: 66, max: 66, caret: 66 });
    }
}
