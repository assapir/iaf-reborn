//! The jets' physical limits and what passing them does (modern-iaf/docs/flight-model.md §9.20): the airframe's g and
//! speed, the gear's speed, the tyres' ground speed, the brakes' energy, the centre of gravity and a category III
//! load's lower departure resistance. The flight ([`super::flight::SixDof`]) applies them; the original model never
//! reaches this module.
//!
//! A limit is the placard; the structure gives way past its design margins, not at it:
//! * the manual's over-g report (an inspection) at 9.5 / −3.2 g of the F-16's +9 / −3 (T.O. GR1F-16CJ-1 p. 5-3),
//!   the same fractions on every jet (inferred);
//! * permanent damage from [`DAMAGE`] × the limit load: a structure carries its limit load "without detrimental
//!   permanent deformation" (14 CFR 25.305), the 15 % margin to damage is inferred;
//! * failure at [`ULTIMATE`] × the limit load, the factor of safety of 14 CFR 25.303 (1.5) taken for the military
//!   jets (inferred: the US military's own airframe specifications use the same 1.5);
//! * flutter, the airframe's failure from speed, at [`FLUTTER`] × the limit speed (inferred: the 15 % flutter margin
//!   of the US military's airframe flutter specification, quoted from memory); damage from [`SPEED_DAMAGE`] ×
//!   (inferred: panels and doors before the flutter).

use super::fuel::{AFT, FUSELAGE, FWD, RSVR, Tanks};
use crate::units::LB;
use serde::{Deserialize, Serialize};

/// The over-g report's loads as fractions of the F-16's +9 / −3 g (9.5 / 9 and 3.2 / 3).
pub const INSPECT: (f64, f64) = (9.5 / 9.0, 3.2 / 3.0);
/// Permanent structural damage, × the limit load (inferred).
pub const DAMAGE: f64 = 1.15;
/// Structural failure, × the limit load (14 CFR 25.303).
pub const ULTIMATE: f64 = 1.5;
/// A damaged structure's failure, × the limit load (inferred: between the damage and the ultimate load).
pub const WEAK_ULTIMATE: f64 = 1.3;
/// Damage from speed, × the limit speed (inferred).
pub const SPEED_DAMAGE: f64 = 1.1;
/// Flutter: failure from speed, × the limit speed (inferred).
pub const FLUTTER: f64 = 1.15;
/// A rolling manoeuvre: the roll rate past 20 deg/s (T.O. GR1F-16CJ-1 p. 5-4, the note).
pub const ROLLING_DEG_S: f64 = 20.0;
/// A category III load's structural g limit while rolling, × the symmetric limit (inferred: the rolling pull-out at
/// 80 % of the symmetric limit of the US military's airframe strength specification; the real figures are in the
/// stores supplement, not public). Category I loads keep the symmetric limit while rolling (inferred).
pub const CAT3_ROLLING: f64 = 0.8;

/// The limits a jet's load adds to its own, its aircraft definition's `carriage` (the F-15s': TO 1F-15E-1 figures 5-3,
/// 5-4, 5-7 and 5-9, TO 1F-15A-1 figures 5-3A to 5-6); each speed: calibrated airspeed, kt, and Mach.
#[derive(Clone, Copy, Debug, PartialEq, serde::Deserialize, serde::Serialize)]
#[serde(deny_unknown_fields)]
pub struct Carriage {
    /// The conformal tanks and pods a jet always carries (the Ra'am's); None: on the jet's own limits when it has them on.
    pub cft: Option<[f64; 2]>,
    /// The AIM-7 on the conformal tanks; None: no limit of its own.
    pub aim7: Option<[f64; 2]>,
    /// An external fuel tank (a pod too, inferred), a bomb.
    pub tank: [f64; 2],
    pub bomb: [f64; 2],
    /// The gear moving or down with either aboard, kt calibrated.
    pub gear_kcas: f64,
    /// The rolling g limit × the symmetric one: with missiles or nothing, with bombs.
    pub rolling: [f64; 2],
}

/// The limits the load aboard adds now ([`Carriage::of`]).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Load {
    pub kcas: f64,
    pub mach: f64,
    pub gear_kcas: f64,
    pub rolling: f64,
}

/// The weapon types of a load (`iaf_tools::sim` `KINDS`): a tank or pod, the bombs, the AIM-7.
const TANK: i32 = 660;
const BOMBS: [i32; 3] = [500, 510, 650];
const AIM7: i32 = 610;

impl Carriage {
    /// The limits with a store of each weapon type in `types` aboard (0: an empty station): the lowest of each.
    pub fn of(&self, types: &[i32]) -> Load {
        let (tank, bomb) = (types.contains(&TANK), types.iter().any(|t| BOMBS.contains(t)));
        let speeds = [
            self.cft,
            self.aim7.filter(|_| types.contains(&AIM7)),
            tank.then_some(self.tank),
            bomb.then_some(self.bomb),
        ];
        let low = |k: usize| speeds.iter().flatten().map(|v| v[k]).fold(f64::INFINITY, f64::min);
        Load {
            kcas: low(0),
            mach: low(1),
            gear_kcas: if tank || bomb { self.gear_kcas } else { f64::INFINITY },
            rolling: self.rolling[usize::from(bomb)],
        }
    }
}

/// One jet's limits.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Limits {
    /// The airframe's limit speed: calibrated airspeed, kt, and Mach.
    pub kcas: f64,
    pub mach: f64,
    /// The gear down or moving: calibrated airspeed, kt, and Mach (the lower holds).
    pub gear: (f64, f64),
    /// The main tyres' ground speed, kt.
    pub tyre_kt: f64,
    /// The brakes' energy, as a full stop from this ground speed (kt) at the jet's reference weight: past it they
    /// fade ([`Brakes`]).
    pub brake_kt: f64,
    /// The load categories apply (the F-16's STORES CONFIG): a category III load departs more easily and has the
    /// rolling g limit ([`CAT3_ROLLING`], [`cat3_cn`]).
    pub categories: bool,
}

/// The F-16 (T.O. GR1F-16CJ-1): 800 KCAS to 30,000 ft, Mach 2.05 above (p. 5-2); the gear 300 KCAS / Mach 0.65 (figure
/// 5-6); the main tyres 225 kt of ground speed (p. 5-2). The brakes: a stop from 150 kt (inferred), used where the
/// definition has no [`BrakeHeat`].
pub const F16: Limits =
    Limits { kcas: 800.0, mach: 2.05, gear: (300.0, 0.65), tyre_kt: 225.0, brake_kt: 150.0, categories: true };
/// The F-35A's 700 KCAS placard (inferred: `jets.rs`) and Mach 1.6 (Lockheed Martin's top speed); the gear, the
/// tyres and the brakes the F-16's (inferred: no public figure); no load categories.
pub const F35: Limits = Limits { kcas: 700.0, mach: 1.6, categories: false, ..F16 };
/// The F-15E's 800 KCAS and Mach 2.5 (inferred); the tyres the F-16's (inferred); no load categories. The brakes: a
/// stop from 161 kt at 1.4 × the reference weight, 48 million ft-lb on each of the two: TO 1F-15E-1's warning for
/// "brake energies in excess of 48 million foot pounds" (its hot brakes from 23 million; the fade past 48 inferred). A jet's aircraft definition `gear_limit` is the gear's one
/// source: the flight sets it over the `gear` here ([`crate::sixdof::flight::SixDof::set_gear_limit`]).
pub const F15: Limits = Limits { kcas: 800.0, mach: 2.5, brake_kt: 161.0, categories: false, ..F16 };
/// The F-15C (TO 1F-15A-1 fig. 5-3A): 800 KCAS, and Mach 2.5 for a minute (about 2.3 without the limit). The brakes:
/// the F-15E's energy at the F-15C's reference weight (inferred: TO 1F-15A-1 gives no energy figure).
pub const F15C: Limits = Limits { brake_kt: 192.0, ..F15 };
/// The MiG-29A: its published top speeds as its limits, 1,500 km/h (810 kt) low down and Mach 2.3 (Wikipedia; as
/// placards inferred); the gear, the tyres and the brakes the F-16's (inferred); no load categories.
pub const MIG29: Limits = Limits { kcas: 810.0, mach: 2.3, categories: false, ..F16 };
/// The G550: Mmo 0.885 (Wikipedia, "Gulfstream G550") and 340 KCAS (inferred: no public Vmo found, a business jet's);
/// the gear, the tyres and the brakes the F-16's (inferred: it flies in the air only); no load categories.
pub const G550: Limits = Limits { kcas: 340.0, mach: 0.885, categories: false, ..F16 };

/// The Yak-130: its published 1,060 km/h (572 kt, as calibrated low down) and Mach 0.93 (Wikipedia, "Yakovlev
/// Yak-130"; as placards inferred); the gear, the tyres and the brakes the F-16's (inferred); no load categories.
pub const YAK130: Limits = Limits { kcas: 572.0, mach: 0.93, categories: false, ..F16 };

impl Limits {
    /// These limits with `load` aboard: the lower of each.
    pub fn with(self, load: Option<Load>) -> Limits {
        let Some(l) = load else { return self };
        Limits {
            kcas: self.kcas.min(l.kcas),
            mach: self.mach.min(l.mach),
            gear: (self.gear.0.min(l.gear_kcas), self.gear.1),
            ..self
        }
    }
}

/// How hard a load or a speed has used the structure.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Stress {
    #[default]
    None,
    /// Past the limit: reported for an inspection, nothing breaks.
    Over,
    /// Permanent damage.
    Damage,
    /// The airframe fails.
    Failure,
}

/// The stress of load factor `n` (g) on a jet limited to `(max, min)` g, × `k` (a category III load rolling:
/// [`CAT3_ROLLING`]). A `weakened` structure (damaged already) fails at [`WEAK_ULTIMATE`].
pub fn g_stress(n: f64, (max, min): (f64, f64), k: f64, weakened: bool) -> Stress {
    let (r, inspect) = if n >= 0.0 { (n / (max * k), INSPECT.0) } else { (n / (min * k), INSPECT.1) };
    if r >= if weakened { WEAK_ULTIMATE } else { ULTIMATE } {
        Stress::Failure
    } else if r >= DAMAGE {
        Stress::Damage
    } else if r >= inspect {
        Stress::Over
    } else {
        Stress::None
    }
}

/// The speed as a share of the limit it is nearest to.
fn speed_share(cas_kt: f64, mach: f64, l: &Limits) -> f64 {
    (cas_kt / l.kcas).max(mach / l.mach)
}

/// The airframe's shake past the speed limit, as a share of the full buffet: none to the limit, 1 there, 2.5 where
/// damage begins (inferred: the TOs' warnings, OWS and voice list hold no speed warning).
pub fn overspeed_shake(cas_kt: f64, mach: f64, l: &Limits) -> f64 {
    let r = speed_share(cas_kt, mach, l);
    if r > 1.0 { 1.0 + 1.5 * ((r - 1.0) / (SPEED_DAMAGE - 1.0)).min(1.0) } else { 0.0 }
}

/// The stress of calibrated airspeed `cas_kt` at `mach` on a jet of limits `l`.
pub fn speed_stress(cas_kt: f64, mach: f64, l: &Limits) -> Stress {
    let r = speed_share(cas_kt, mach, l);
    if r >= FLUTTER {
        Stress::Failure
    } else if r >= SPEED_DAMAGE {
        Stress::Damage
    } else if r > 1.0 {
        Stress::Over
    } else {
        Stress::None
    }
}

/// The gear down or moving past its speed limit.
pub fn gear_over(cas_kt: f64, mach: f64, l: &Limits) -> bool {
    cas_kt > l.gear.0 || mach > l.gear.1
}

/// A definition's `brake_heat`, energies in million ft-lb on one brake: hot from `hot`, a wheel fire from `fire`, the
/// braking fades past `max` ([`Brakes::left`]); a hot wheel's fuse plug lets its tyre down after `plug_s` ([at `fire`,
/// at `hot`]), s.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct BrakeHeat {
    pub hot: f64,
    pub fire: f64,
    pub max: f64,
    pub plug_s: [f64; 2],
}

/// A million ft-lb, J.
const MFLB: f64 = 1.355_817_9e6;

/// The brakes' heat: the energy each main wheel's has taken up [left, right], cooling over [`Brakes::COOL_S`], and what
/// a hot one does to its wheel.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Brakes {
    pub joules: [f64; 2],
    wheels: [HotWheel; 2],
    /// The jet has stood with a hot brake this long, s: the fire crew comes.
    stood_s: f64,
}

/// A hot brake's wheel: the most its brake took, million ft-lb, its fuse plug's melting 0…1, the time over the fire's
/// energy, burning, the fire put out (it does not come back until the brake has cooled).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct HotWheel {
    peak: f64,
    plug: f64,
    soak_s: f64,
    fire: bool,
    out: bool,
}

/// What the wheels do in a frame ([`Brakes::heat`]).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Wheels {
    pub on_ground: bool,
    /// The jet stands; the parking (holding) brake set.
    pub still: bool,
    pub parked: bool,
}

impl Brakes {
    /// The brakes' cooling time constant, s (inferred).
    pub const COOL_S: f64 = 900.0;
    /// Past the limit the braking falls to nothing at this × the limit (inferred).
    pub const GONE: f64 = 1.25;
    /// The heat reaches the grease and the dirt on the wheel, which burn, after this long, s (inferred).
    pub const SOAK_S: f64 = 15.0;
    /// The fire crew reaches a jet that stands and has the fire out after this long, s (inferred).
    pub const CREW_S: f64 = 90.0;
    /// A brake cooled to this × `hot` is cold again: its plug held (inferred; the heat goes on into the wheel long
    /// after the stop, T.O. GR1F-16CJ-1 p. 3-28: up to 15 minutes).
    pub const COLD: f64 = 0.25;
    /// The parking brake set presses the heat into the wheel: the plug melts this × as fast (inferred; T.O.
    /// GR1F-16CJ-1 p. 3-28: release the brakes "to minimize heat transfer between the brake surfaces and the wheel").
    pub const PARKED: f64 = 3.0;

    /// One step of `dt` s with each brake taking up `watts`.
    pub fn step(&mut self, watts: [f64; 2], dt: f64) {
        for (j, w) in self.joules.iter_mut().zip(watts) {
            *j = *j * (-dt / Self::COOL_S).exp() + w.max(0.0) * dt;
        }
    }

    /// The hot brakes' wheels over a frame of `dt` s; true for a tyre whose fuse plug lets it down now.
    pub fn heat(&mut self, h: &BrakeHeat, i: &Wheels, dt: f64) -> [bool; 2] {
        let e = self.energy();
        let hot = self.hot(h);
        self.stood_s = if i.on_ground && i.still && hot.contains(&true) { self.stood_s + dt } else { 0.0 };
        let crew = self.stood_s >= Self::CREW_S;
        let mut down = [false; 2];
        for n in 0..2 {
            let w = &mut self.wheels[n];
            w.peak = if hot[n] { w.peak.max(e[n]) } else { w.peak };
            if w.peak == 0.0 || e[n] < h.hot * Self::COLD {
                *w = HotWheel::default();
                continue;
            }
            // The plug: from its longest time at `hot` to its shortest at `fire`.
            let k = ((w.peak - h.hot) / (h.fire - h.hot)).clamp(0.0, 1.0);
            let s = h.plug_s[1] + (h.plug_s[0] - h.plug_s[1]) * k;
            let was = w.plug;
            w.plug += dt / s * if i.parked { Self::PARKED } else { 1.0 };
            down[n] = was < 1.0 && w.plug >= 1.0;
            w.soak_s = if e[n] >= h.fire { w.soak_s + dt } else { 0.0 };
            // The airstream blows it out (inferred), the crew puts it out.
            w.out |= w.fire && (crew || !i.on_ground);
            w.fire = (w.fire || w.soak_s >= Self::SOAK_S) && !w.out && i.on_ground;
        }
        down
    }

    /// Each brake's energy, million ft-lb.
    pub fn energy(&self) -> [f64; 2] {
        self.joules.map(|j| j / MFLB)
    }

    /// The hot brakes, and the wheels on fire, [left, right].
    pub fn hot(&self, h: &BrakeHeat) -> [bool; 2] {
        self.energy().map(|e| e >= h.hot)
    }
    pub fn fire(&self) -> [bool; 2] {
        self.wheels.map(|w| w.fire)
    }

    /// The braking left, 1…0: full to `limit_j` on both together, none at [`Brakes::GONE`] × it.
    pub fn left(&self, limit_j: f64) -> f64 {
        (1.0 - ((self.joules[0] + self.joules[1]) / limit_j - 1.0) / (Self::GONE - 1.0)).clamp(0.0, 1.0)
    }
}

/// The two brakes' energy limit of a jet with a [`BrakeHeat`], J.
pub fn heat_limit(h: &BrakeHeat) -> f64 {
    2.0 * h.max * MFLB
}

/// The brakes' energy limit, J: a stop from `l.brake_kt` at `ref_kg`.
pub fn brake_limit(l: &Limits, ref_kg: f64) -> f64 {
    let v = l.brake_kt * 0.514444;
    0.5 * ref_kg * v * v
}

/// The fuselage tanks' arms from the reference c.g., m, aft positive: the aft system's (A-1 and its reservoir) and the
/// forward system's (F-1, F-2 and theirs). Inferred: the F-16's tank arms are not public; these balance the full
/// tanks (2,810 lb aft, 1,890 lb forward, `fuel::FUSELAGE_LB`) at the reference c.g., so a jet with its fuel as the
/// feed keeps it stays near the reference, and the c.g. moves aft as the forward system empties ahead of the aft.
/// The wing and external tanks and the stores sit at the reference c.g. (inferred: their arms are not public).
pub const ARM_AFT: f64 = 2.0;
pub const ARM_FWD: f64 = -2.0 * 2_810.0 / 1_890.0;

/// The c.g., fraction of the chord: `xcg_ref` moved by the fuselage fuel's moment over the jet's `mass_kg`.
pub fn xcg(t: &Tanks, mass_kg: f64, cbar: f64, xcg_ref: f64) -> f64 {
    let fus = |s: usize| (t.lb[RSVR][s] + t.lb[FUSELAGE][s]) * LB;
    let full = |s: usize| (t.cap[RSVR][s] + t.cap[FUSELAGE][s]) * LB;
    // The fuel's moment against the full tanks' (a jet's full internal fuel at its reference c.g.).
    let m = (fus(AFT) - full(AFT)) * ARM_AFT + (fus(FWD) - full(FWD)) * ARM_FWD;
    xcg_ref + m / mass_kg.max(1.0) / cbar
}

/// The F-16's aft c.g. limit, fraction of the chord (inferred: the limits are in a supplement that is not public;
/// TP-1538 flies 0.35 as nominal and the F-16 is unstable in pitch behind about 0.35, so 0.38 is taken).
pub const XCG_AFT: f64 = 0.38;

/// A category III load's loss of directional stability, ΔCn: −[`CAT3_CNB`] per degree of α past `alpha_lim` (the
/// CAT III limiter's α at 1 g), per radian of sideslip β (inferred: heavy wing stores lower the F-16's directional
/// stability at high α, T.O. GR1F-16CJ-1 section VI; sized so that at about 25° α the jet's own Cnβ is gone and it
/// yaws off: the departure the CAT III limiter keeps it from).
pub fn cat3_cn(alpha_deg: f64, beta: f64, alpha_lim: f64) -> f64 {
    -CAT3_CNB * (alpha_deg - alpha_lim).max(0.0) * beta
}

/// The CAT III load's ΔCnβ per degree of α, per radian.
pub const CAT3_CNB: f64 = 0.1;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn g_margins() {
        let f16 = (9.0, -3.0);
        assert_eq!(g_stress(9.3, f16, 1.0, false), Stress::None);
        assert_eq!(g_stress(9.5, f16, 1.0, false), Stress::Over);
        assert_eq!(g_stress(-3.2, f16, 1.0, false), Stress::Over);
        assert_eq!(g_stress(10.4, f16, 1.0, false), Stress::Damage);
        assert_eq!(g_stress(13.5, f16, 1.0, false), Stress::Failure);
        assert_eq!(g_stress(-4.5, f16, 1.0, false), Stress::Failure);
        // Damaged: 1.3 × the limit breaks it.
        assert_eq!(g_stress(10.4, f16, 1.0, true), Stress::Damage);
        assert_eq!(g_stress(11.8, f16, 1.0, true), Stress::Failure);
        // A category III load rolling: 9 g damages.
        assert_eq!(g_stress(9.0, f16, CAT3_ROLLING, false), Stress::Damage);
    }

    #[test]
    fn speed_margins() {
        assert_eq!(speed_stress(790.0, 1.2, &F16), Stress::None);
        assert_eq!(speed_stress(810.0, 1.2, &F16), Stress::Over);
        assert_eq!(speed_stress(890.0, 1.2, &F16), Stress::Damage);
        assert_eq!(speed_stress(500.0, 2.4, &F16), Stress::Failure);
        assert_eq!(speed_stress(720.0, 1.2, &F35), Stress::Over);
    }

    #[test]
    fn gear_speed() {
        assert!(!gear_over(290.0, 0.5, &F16));
        assert!(gear_over(310.0, 0.5, &F16));
        assert!(gear_over(280.0, 0.7, &F16));
        assert!(gear_over(310.0, 0.5, &F15));
    }

    #[test]
    fn the_f15s_load_lowers_their_limits() {
        let of = |id: &str, types: &[i32]| crate::airframe::get(id).unwrap().carriage.as_ref().unwrap().of(types);
        // The Ra'am with its CFTs; AIM-9s; AIM-7s; tanks; bombs (the lowest of each).
        let clean = F15.with(Some(of("f15i", &[0, 570, 0])));
        assert_eq!((clean.kcas, clean.mach, clean.gear.0), (700.0, 1.8, 300.0));
        let l = F15.with(Some(of("f15i", &[610])));
        assert_eq!((l.kcas, l.mach, l.gear.0), (650.0, 1.4, 300.0));
        let l = F15.with(Some(of("f15i", &[660, 600])));
        assert_eq!((l.kcas, l.mach, l.gear.0), (660.0, 1.5, 250.0));
        assert_eq!(of("f15i", &[660, 500, 600]).mach, 1.4);
        assert!(of("f15i", &[500]).rolling < of("f15i", &[600]).rolling);
        // The Baz clean keeps its own; with a tank the TO's.
        assert_eq!(F15C.with(Some(of("f15c", &[570, 600]))), F15C);
        let l = F15C.with(Some(of("f15c", &[660])));
        assert_eq!((l.kcas, l.mach, l.gear.0), (660.0, 1.5, 250.0));
        // A bomb alone, and beside a tank.
        assert_eq!((of("f15c", &[500]).kcas, of("f15c", &[500]).mach), (700.0, 1.4));
        assert_eq!((of("f15c", &[500, 660]).kcas, of("f15c", &[500, 660]).mach), (660.0, 1.4));
        assert_eq!(F15.with(None), F15);
    }

    #[test]
    fn brakes_fade_and_cool() {
        let lim = brake_limit(&F16, 13_000.0);
        let mut b = Brakes::default();
        b.step([lim / 2.0; 2], 1.0);
        assert!((b.left(lim) - 1.0).abs() < 1e-9);
        b.step([0.2 * lim, 0.0], 1.0);
        assert!(b.left(lim) < 0.3, "{}", b.left(lim));
        b.step([0.0; 2], 3_600.0);
        assert_eq!(b.left(lim), 1.0);
    }

    /// Hot brakes let the tyre down in the TO's time, burn past the fire's energy, and the crew puts it out.
    #[test]
    fn hot_brakes_melt_the_plugs_and_burn() {
        for id in ["f16", "f16i", "f35i", "f15i", "f15c"] {
            let h = crate::airframe::get(id).unwrap().brake_heat.as_ref().unwrap();
            let roll = Wheels { on_ground: true, ..Wheels::default() };
            // The time to the left tyre's release and to its fire, from `e` million ft-lb.
            let run = |e: f64, w: Wheels| {
                let mut b = Brakes { joules: [e * MFLB, 0.0], ..Brakes::default() };
                let (mut plug, mut fire, mut out) = (None, None, None);
                for s in 0..3_600 {
                    let down = b.heat(h, &w, 1.0);
                    assert!(!down[1] && !b.fire()[1], "{id}: the cold brake");
                    plug = plug.or(down[0].then_some(s));
                    fire = fire.or(b.fire()[0].then_some(s));
                    out = out.or((fire.is_some() && !b.fire()[0]).then_some(s));
                    b.step([0.0; 2], 1.0);
                }
                (plug, fire, out)
            };
            assert_eq!(run(h.hot * 0.95, roll), (None, None, None), "{id}: a normal stop");
            let (plug, fire, _) = run(h.fire * 0.97, roll);
            assert!(
                (h.plug_s[0] as i32..=h.plug_s[1] as i32).contains(&plug.unwrap()) && fire.is_none(),
                "{id}: {plug:?}"
            );
            assert!(run(h.fire * 0.97, Wheels { parked: true, ..roll }).0 < plug, "{id}: the parking brake");
            let (_, fire, out) = run(h.fire * 1.1, Wheels { still: true, ..roll });
            assert_eq!((fire, out.map(|s| s > 60 && s < 120)), (Some(14), Some(true)), "{id}: {out:?}");
        }
    }

    #[test]
    fn the_cg_moves_aft_as_the_forward_tanks_empty() {
        let mut t = Tanks::new(5_800.0);
        let m = 11_000.0;
        assert!((xcg(&t, m, 3.45, 0.35) - 0.35).abs() < 1e-9);
        // The forward system's fuselage tanks empty, the aft full.
        t.lb[RSVR][FWD] = 0.0;
        t.lb[FUSELAGE][FWD] = 0.0;
        let x = xcg(&t, m, 3.45, 0.35);
        assert!(x > XCG_AFT, "{x}");
        // The aft emptied instead: forward.
        let mut u = Tanks::new(5_800.0);
        u.lb[RSVR][AFT] = 0.0;
        u.lb[FUSELAGE][AFT] = 0.0;
        assert!(xcg(&u, m, 3.45, 0.35) < 0.35);
    }

    #[test]
    fn cat3_destabilises_past_its_alpha() {
        assert_eq!(cat3_cn(15.0, 0.1, 16.0), 0.0);
        assert!(cat3_cn(25.0, 0.1, 16.0) < 0.0);
        assert!(cat3_cn(25.0, -0.1, 16.0) > 0.0);
    }
}
