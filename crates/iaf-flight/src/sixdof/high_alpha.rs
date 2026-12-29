//! The F-15s' own handling at high angle of attack: buffet, wing rock, the lateral stick's lost effect, departure, spin
//! and recovery as section VI of TO 1F-15E-1 (pp. 6-1 to 6-9) and TO 1F-15A-1 (pp. 6-1 to 6-8) describe them, from the
//! table in the jet's definition (`shared/extra/planes/f15/airframe.json` `high_alpha`, the Baz's differences in its
//! own). No public F-15 table covers the rotary derivatives of a spin, so the table holds what the TOs state, turn
//! rates, angles and times, and the moments that give them follow from the jet's inertia (inferred:
//! modern-iaf/docs/flight-model.md §9.28).
//!
//! The F-15 has no angle of attack limiter. By hand the limiter of [`super::fcs`] moves with the stick
//! ([`HighAlpha::limit_shift`]) to the angle the TO gives for full aft stick; an autopilot loop, the AI's too, keeps
//! it where it is and never gets here.

use super::aero::Flow;
use super::body::Airframe;
use super::fcs::F16_ALPHA_MAX;
use crate::Vec3;
use crate::ows::{degrees, units};
use serde::{Deserialize, Serialize};

/// `high_alpha`: a jet's handling at high angle of attack. Angles of attack are the cockpit gauge's units
/// ([`crate::ows::units`]) unless they say otherwise; yaw rates deg/s, yaw accelerations deg/s².
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct HighAlpha {
    /// Where the full aft stick holds the jet.
    pub full_aft: f64,
    /// A nose-down pitching moment the F-16's tables lack, growing between two angles of attack: "recovery is immediate"
    /// from a full stall, no deep stall (its size inferred).
    pub nose_down: NoseDown,
    pub buffet: Buffet,
    pub rock: Rock,
    /// The lateral stick's rolling effect fades between the first two to the third (a fraction); the pedals' likewise.
    pub lateral: [f64; 3],
    pub pedal: [f64; 3],
    /// The lateral stick yaws the jet the other way from the first, in full from the second.
    pub adverse: [f64; 2],
    pub stable: Stable,
    pub reversal: Reversal,
    pub unstable: Unstable,
    pub heavy_wing: HeavyWing,
    /// A centreline tank's factor on the instability and on the stick that drives a spin.
    pub tank: f64,
    pub spin: Spin,
    pub recovery: Recovery,
}

/// ΔCm 0 at the first, `cm` at the second and above.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct NoseDown {
    pub units: [f64; 2],
    pub cm: f64,
}

/// The buffet's onset and its full strength, clean and with the gear or the flaps down; what external stores add: units
/// earlier, times stronger.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Buffet {
    pub clean: [f64; 2],
    pub gear: [f64; 2],
    pub stores: [f64; 2],
}

/// The wing rock: from, full at; the bank and the yaw either side, deg; its period, s.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Rock {
    pub units: [f64; 2],
    pub bank_deg: f64,
    pub yaw_deg: f64,
    pub period_s: f64,
}

/// The jet's stability from the wing rock's angles up, which the F-16's tables lose there: the yaw acceleration back
/// into a degree of sideslip, and the roll and yaw rates' damping, 1/s.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Stable {
    pub yaw_per_deg: f64,
    pub damping: f64,
}

/// The pedals at negative g: from the first load factor, in full from the second, a full pedal rolls the jet the other
/// way, by this roll acceleration, and swings the nose by this pitch acceleration over a period, s.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Reversal {
    pub g: [f64; 2],
    pub roll: f64,
    pub pitch: f64,
    pub period_s: f64,
}

/// Where the jet is directionally unstable: a sideslip grows, by this yaw acceleration a degree of it.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Unstable {
    pub units: [f64; 2],
    pub mach: [f64; 2],
    pub yaw_per_deg: f64,
}

/// A lateral asymmetry yaws and rolls the jet away from its heavy wing: the acceleration by the asymmetry (lb·ft),
/// growing between two angles of attack; below the first height (ft) only the third figure's share, in full above the
/// second.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct HeavyWing {
    pub accel: Vec<[f64; 2]>,
    pub units: [f64; 2],
    pub height_ft: [f64; 3],
}

/// A spin.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Spin {
    /// Controls neutral: the yaw acceleration (positive: faster) by the yaw rate.
    pub yaw: Vec<[f64; 2]>,
    /// The angle of attack the spin settles at, by the yaw rate.
    pub units: Vec<[f64; 2]>,
    /// Full lateral stick with the yaw: the slowing; against it: the acceleration. The rudder's either way.
    pub with: f64,
    pub against: f64,
    pub rudder: f64,
    /// Below this yaw rate the spin is oscillatory: the nose swings this many units either side, over a period, s.
    pub flat_from: f64,
    pub swing: [f64; 2],
    /// The inverted spin, held with the stick full forward and full lateral stick or pedal: its yaw rate and its angle
    /// of attack, deg (negative).
    pub inverted: [f64; 2],
}

/// The flight controls' spin recovery mode: the full aileron at any fore and aft stick this long after the yaw rate
/// passes the first, until it falls below the third.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Recovery {
    pub above: f64,
    pub after_s: f64,
    pub below: f64,
}

/// What the flight adds to the airframe's state for [`HighAlpha::moment`].
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Inputs {
    /// The flight's time, s (the rock's and the swing's clock).
    pub t: f64,
    /// The stick (right, aft) and the right pedal, −1…1.
    pub stick: (f64, f64),
    pub pedal: f64,
    /// The load factor.
    pub g: f64,
    /// The stores' lateral asymmetry, lb·ft, positive with the right wing heavy.
    pub asym_ftlb: f64,
    pub tank: bool,
    /// The gear or the flaps down.
    pub low: bool,
    /// The jet's inertia at its weight.
    pub airframe: Option<Airframe>,
}

/// 0 at `a`, 1 at `b`, linear between.
fn ramp(x: f64, [a, b]: [f64; 2]) -> f64 {
    ((x - a) / (b - a)).clamp(0.0, 1.0)
}

/// The table's value at `x`, linear between its points and held outside.
fn table(t: &[[f64; 2]], x: f64) -> f64 {
    let Some(k) = t.iter().position(|p| p[0] >= x) else { return t.last().map_or(0.0, |p| p[1]) };
    if k == 0 {
        return t[0][1];
    }
    t[k - 1][1] + (t[k][1] - t[k - 1][1]) * ramp(x, [t[k - 1][0], t[k][0]])
}

/// The spin's roll and pitch follow its yaw with these gains, 1/s, 1/s² and 1/s (inferred: settled within a second).
const ROLL_K: f64 = 3.0;
const SLIP_K: f64 = 1.0;
const PITCH_K: f64 = 1.5;
const PITCH_D: f64 = 1.6;
/// The spin's moments take over between these units of angle of attack, or, once the jet yaws this fast (deg/s), from
/// the lower ones (inferred: the TO's departures begin above 30 units and its spins sit at 60 and over).
const SPIN_UNITS: [f64; 2] = [46.0, 56.0];
const SPIN_YAW: [f64; 2] = [28.0, 40.0];
const DEPARTED_UNITS: [f64; 2] = [36.0, 41.0];
/// The stick held this far aft keeps the jet out of a spin ("extremely spin resistant with any combination of
/// lateral-directional control inputs when aft stick is maintained", TO 1F-15A-1 p. 6-6), less with a heavy wing between
/// these asymmetries, lb·ft (p. 6-6; the ramps inferred).
const AFT_HELD: [f64; 2] = [0.3, 0.6];
const AFT_ASYM: [f64; 2] = [5_000.0, 10_000.0];
/// The asymmetry that makes the slip itself, lb·ft: "departures are inevitable with greater than 5,000" in the band
/// (p. 6-5), extremely susceptible above 7,000.
const SLIP_ASYM: [f64; 2] = [5_000.0, 7_000.0];
/// With the stick aft a nose slice stops growing between these yaw rates, deg/s (inferred: past the tone's 30).
const SLICE_YAW: [f64; 2] = [30.0, 46.0];
/// The share of the stability that the unstable band leaves a jet flown without the pedals or a heavy wing ("slightly
/// reduced", p. 6-5; the size inferred): a roll with the lateral stick alone departs at no angle of attack (p. 6-2).
const BAND_STABLE: f64 = 0.5;
/// A heavy wing's yaw fades out between these yaw rates, deg/s (inferred: a departed jet still recovers with the controls
/// neutral, or the ailerons with the yaw).
const HEAVY_YAW: [f64; 2] = [20.0, 60.0];
/// The inverted spin's, deg of negative angle of attack.
const INVERTED_DEG: [f64; 2] = [8.0, 14.0];

impl HighAlpha {
    /// How far the limiter moves up with the stick `aft` (−1…1), deg: to [`HighAlpha::full_aft`] at full travel, nothing
    /// with the stick centred ("recovery is immediate" once it goes forward).
    pub fn limit_shift(&self, aft: f64) -> f64 {
        (degrees(self.full_aft) - F16_ALPHA_MAX) * aft.clamp(0.0, 1.0)
    }

    /// The pitching moment coefficient added at `alpha` deg.
    pub fn cm(&self, alpha: f64) -> f64 {
        self.nose_down.cm * ramp(units(alpha), self.nose_down.units)
    }

    /// The buffet, 0…1 (the stores' over it), at `alpha` deg: `low` the gear or the flaps down, `stores` external
    /// stores aboard.
    pub fn buffet(&self, alpha: f64, low: bool, stores: bool) -> f64 {
        let b = &self.buffet;
        let (earlier, k) = if stores { (b.stores[0], b.stores[1]) } else { (0.0, 1.0) };
        // Light at the onset (inferred: the square of the way to its full strength).
        ramp(units(alpha) + earlier, if low { b.gear } else { b.clean }).powi(2) * k
    }

    /// The lateral stick's and the pedals' share left at `alpha` deg.
    pub fn lateral(&self, alpha: f64) -> f64 {
        fade(units(alpha), self.lateral)
    }

    pub fn pedal(&self, alpha: f64) -> f64 {
        fade(units(alpha), self.pedal)
    }

    /// The share of the ailerons that follows the stick alone at `alpha` deg, not the roll rate: the CAS's rate loop
    /// would hold the wing rock and the stick's adverse yaw with ailerons that no longer roll the jet (inferred).
    pub fn direct(&self, alpha: f64) -> f64 {
        ramp(units(alpha), [self.lateral[0], self.lateral[1]])
    }

    /// The aerodynamic moment `m` (N·m, body axes) of the tables made this jet's at high angle of attack: in the flow
    /// `f`, at `mach`, `alt_ft` high, the ailerons at `aileron` of their travel (positive rolls right).
    pub fn moment(&self, m: Vec3, f: &Flow, mach: f64, alt_ft: f64, aileron: f64, i: &Inputs) -> Vec3 {
        let Some(af) = &i.airframe else { return m };
        let u = units(f.alpha);
        let r = f.r.to_degrees();
        let tank = if i.tank { self.tank } else { 1.0 };
        // Held aft it does not spin, but in the landing configuration ("a spin may rapidly develop", p. 6-3).
        let aft = if i.low { 0.0 } else { ramp(i.stick.1, AFT_HELD) * (1.0 - ramp(i.asym_ftlb.abs(), AFT_ASYM)) };
        // A departed jet's moments: the share of the spin's own.
        let w = ramp(u, SPIN_UNITS).max(ramp(r.abs(), SPIN_YAW) * ramp(u, DEPARTED_UNITS)) * (1.0 - aft);
        let (mut roll, mut yaw) = (0.0, 0.0);
        // Directionally unstable: a sideslip the pedals or a heavy wing make grows (a unit's and 0.03 Mach's edge on the band, inferred).
        let [u0, u1] = self.unstable.units;
        let [m0, m1] = self.unstable.mach;
        let band = ramp(u, [u0 - 1.0, u0]) * ramp(u, [u1 + 1.0, u1]);
        let band = band * ramp(mach, [m0 - 0.03, m0]) * ramp(mach, [m1 + 0.03, m1]);
        let firm = ramp(u, self.rock.units) * (1.0 - w);
        let slip = i.pedal.abs().max(ramp(i.asym_ftlb.abs(), SLIP_ASYM)).min(1.0);
        let left = 1.0 - band * (1.0 - BAND_STABLE * (1.0 - slip));
        let slice = 1.0 - aft * ramp(r.abs(), SLICE_YAW);
        yaw += firm * (left * self.stable.yaw_per_deg * f.beta.clamp(-15.0, 15.0) - self.stable.damping * r);
        roll -= firm * self.stable.damping * f.p.to_degrees();
        yaw -= band * slip * slice * self.unstable.yaw_per_deg * tank * f.beta.clamp(-15.0, 15.0);
        // Away from the heavy wing.
        let h = &self.heavy_wing;
        let away = -i.asym_ftlb.signum() * table(&h.accel, i.asym_ftlb.abs()) * ramp(u, h.units);
        let away = away * (h.height_ft[2] + (1.0 - h.height_ft[2]) * ramp(alt_ft, [h.height_ft[0], h.height_ft[1]]));
        // It starts the turn and leaves the spin to the controls: gone once the jet turns that way at the spin's pace.
        let away = away * (1.0 - ramp(r * away.signum(), HEAVY_YAW));
        yaw += away;
        roll += away * (1.0 - w);
        // The lateral stick yaws the jet the other way: against the yaw it drives the spin, with it, it stops it.
        // Held aft it drives none.
        let k = if aileron * r > 0.0 { self.spin.with } else { self.spin.against * tank * (1.0 - aft) };
        yaw -= aileron * k * ramp(u, self.adverse);
        // The wing rock, faded out as the spin takes over.
        let om = std::f64::consts::TAU / self.rock.period_s;
        let (s, c) = (om * i.t).sin_cos();
        roll += firm * self.rock.bank_deg * om * om * s;
        yaw += firm * self.rock.yaw_deg * om * om * c;
        // The pedals at negative g; centred, nothing of it is left.
        let back = i.pedal * ramp(i.g, self.reversal.g) * (1.0 - w);
        roll -= back * self.reversal.roll;
        let nose = back * self.reversal.pitch * (std::f64::consts::TAU / self.reversal.period_s * i.t).sin();
        let own = Vec3::new(af.ix * roll.to_radians(), af.iy * nose.to_radians(), af.iz * yaw.to_radians());
        let mut out = m * (1.0 - w) + own;
        if w > 0.0 {
            let turn = table(&self.spin.yaw, r.abs()) * r.signum() + i.pedal * self.spin.rudder;
            let flat = ramp(r.abs(), [self.spin.flat_from, self.spin.flat_from + 10.0]);
            let sw = std::f64::consts::TAU / self.spin.swing[1];
            let swing = (1.0 - flat) * self.spin.swing[0] * (sw * i.t).sin();
            let settle = degrees(table(&self.spin.units, r.abs()) + swing);
            out += self.follow(f, settle, turn, af) * w;
        }
        let v = self.inverted(f, r, i);
        if v > 0.0 {
            out * (1.0 - v) + self.follow(f, self.spin.inverted[1], self.inverted_turn(r, i), af) * v
        } else {
            out
        }
    }

    /// The share of the inverted spin's moments: the stick full forward with full lateral stick or pedal, or the spin
    /// already turning.
    fn inverted(&self, f: &Flow, r: f64, i: &Inputs) -> f64 {
        let held = i.stick.1 < -0.9 && self.side(i) != 0.0;
        if held || r.abs() > SPIN_YAW[0] { ramp(-f.alpha, INVERTED_DEG) } else { 0.0 }
    }

    /// The side the controls turn an inverted spin to: the full pedal's, else the full lateral stick's.
    fn side(&self, i: &Inputs) -> f64 {
        [i.pedal, i.stick.0].into_iter().find(|x| x.abs() > 0.9).map_or(0.0, f64::signum)
    }

    /// The inverted spin's yaw acceleration, deg/s²: to its rate while the stick is held full forward with the side
    /// controls, else out of it (a time constant of 1.5 s: "1 1/2 turns" to recover).
    fn inverted_turn(&self, r: f64, i: &Inputs) -> f64 {
        let to = if i.stick.1 < -0.9 { self.side(i) * self.spin.inverted[0] } else { 0.0 };
        (to - r) / 1.5
    }

    /// The moment that turns the jet about its flight path with the yaw acceleration `yaw` (deg/s²) at the angle of
    /// attack `settle` (deg): the roll that keeps the sideslip out, the pitch on the angle, against the jet's own
    /// inertia coupling.
    fn follow(&self, f: &Flow, settle: f64, yaw: f64, af: &Airframe) -> Vec3 {
        let (sa, ca) = f.alpha.to_radians().sin_cos();
        let sa = if sa.abs() < 0.3 { 0.3_f64.copysign(sa) } else { sa };
        let p = f.r * ca / sa - SLIP_K * f.beta.to_radians() / sa;
        let roll = ROLL_K * (p.clamp(-1.5, 1.5) - f.p);
        let pitch = PITCH_K * (settle - f.alpha).to_radians().clamp(-0.6, 0.6) - PITCH_D * f.q;
        let om = Vec3::new(f.p, f.q, f.r);
        let coupling = om.cross(af.angular_momentum(om) + Vec3::new(af.h_engine, 0.0, 0.0));
        af.angular_momentum(Vec3::new(roll, pitch, yaw.to_radians())) + coupling
    }
}

fn fade(u: f64, [from, to, left]: [f64; 3]) -> f64 {
    1.0 - (1.0 - left) * ramp(u, [from, to])
}
