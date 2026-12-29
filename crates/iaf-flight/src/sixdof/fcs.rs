//! TP-1538's flight control system A (appendix A, figures 62–65, printed pp. 34–35 and 210–217): a pitch g command
//! with the α limiter, a roll-rate command, the yaw damper and aileron-rudder interconnect, the surfaces' actuators
//! and the leading-edge flap's schedule with its filters. Read off the block diagrams; what was simplified or
//! inferred: modern-iaf/docs/flight-model.md §9.11.
//!
//! Signs here are physical: a positive g command pulls the nose up (stabilator trailing edge up, δh < 0), a positive
//! roll command rolls right (δa < 0 in the tables' convention, `aero::Surfaces`), a positive pedal yaws right
//! (δr < 0).

use super::aero::{Surfaces, lef_schedule};
use super::high_alpha::HighAlpha;
use crate::aircraft::{F16_CL_DA, F16_CLP};
use crate::channels::Angle;
use crate::data_set::{F16_CAT3_ROLL, Roll};

/// The pilot's controls, −1…1: stick right, stick pulled (nose up), right pedal.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Pilot {
    pub stick_x: f64,
    pub stick_y: f64,
    pub pedal: f64,
    /// The speed brake's commanded opening, deg (0 closed; the flight sets the jet's limit, [`super::jets::SpeedBrake`]).
    pub speed_brake: f64,
    /// A load factor commanded directly (g, the autopilot's), instead of the stick's pitch.
    pub g_command: Option<f64>,
    /// A roll rate commanded directly (deg/s, the autopilot's), instead of the stick's roll.
    pub roll_rate_command: Option<f64>,
    /// The F-16 autopilot's commands, added to the stick's (`sixdof::autopilot`): a g increment and a roll rate, deg/s.
    pub ap_g: f64,
    pub ap_p: f64,
    /// The roll trim, stick units (full stick 1): figure 64(a) adds it to the roll-rate error as a roll rate, at most
    /// ±40 × 1.67 = ±66.8 deg/s (`aircraft::step_roll_trim`).
    pub roll_trim: f64,
    /// The MANUAL PITCH override switch held at OVRD: the negative g limit off; above α 29° the stick moves the
    /// stabilator directly and the pedals the rudder.
    pub mpo: bool,
    /// The STORES CONFIG switch at CAT III: figure 1-44's CAT III α limit, the roll command × 0.6 and no pedal
    /// rudder from α 15°.
    pub cat3: bool,
    /// The F-15E's CAS and ratios ([`Cas`]; the default changes nothing).
    pub cas: Cas,
}

/// What the control system senses.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Sensors {
    /// Angle of attack, deg.
    pub alpha: f64,
    /// Body rates, deg/s.
    pub p: f64,
    pub q: f64,
    pub r: f64,
    /// Normal and lateral acceleration, g (specific force: 1 in level flight; lateral positive right).
    pub an: f64,
    pub ay: f64,
    /// Dynamic and static pressure, Pa.
    pub qbar: f64,
    pub ps: f64,
    /// Weight on the wheels.
    pub on_ground: bool,
    /// The jet's weight, lb (CAT III's α limit depends on it).
    pub weight_lb: f64,
    /// True airspeed, m/s.
    pub tas: f64,
    /// The FLCS on its standby gains after a dual air data failure ([`super::failures::Failure::StandbyGains`]),
    /// with the gear handle down (`true`) or up: Some.
    pub standby_gains: Option<bool>,
}

/// The standby gains' fixed air data: "a fixed set of control gains which are optimized for sea level and 600 knots
/// (LG handle in UP) and sea level and 230 knots (LG handle in DN)", the leading-edge flaps "at zero degrees with the
/// LG handle up" and "15 degrees down with the LG handle down" (T.O. GR1F-16CJ-1 p. 3-108).
pub const STANDBY_KT: (f64, f64) = (600.0, 230.0);
pub const STANDBY_LEF_DEG: (f64, f64) = (0.0, 15.0);

impl Sensors {
    /// The air data the gains read: on standby gains sea level at the fixed speed ([`STANDBY_KT`]).
    fn gains_view(&self) -> Sensors {
        let Some(down) = self.standby_gains else { return *self };
        let v = if down { STANDBY_KT.1 } else { STANDBY_KT.0 } * 0.514444;
        Sensors { qbar: 0.5 * 1.225 * v * v, ps: 101_325.0, ..*self }
    }
}

/// A first-order lag a/(s + a), stepped by its exact solution.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Lag {
    y: f64,
}

impl Lag {
    fn step(&mut self, a: f64, u: f64, dt: f64) -> f64 {
        self.y += (u - self.y) * (1.0 - (-a * dt).exp());
        self.y
    }
}

/// A surface actuator: a lag a/(s + a) with a rate limit (deg/s) and deflection limits (deg).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Actuator {
    y: f64,
}

impl Actuator {
    fn step(&mut self, a: f64, rate: f64, (lo, hi): (f64, f64), cmd: f64, dt: f64) -> f64 {
        let d = (cmd.clamp(lo, hi) - self.y) * (1.0 - (-a * dt).exp());
        self.y = (self.y + d.clamp(-rate * dt, rate * dt)).clamp(lo, hi);
        self.y
    }
}

/// Linear interpolation over the breakpoints `pts` (x ascending), held outside.
fn table(pts: &[(f64, f64)], x: f64) -> f64 {
    let n = pts.len();
    if x <= pts[0].0 {
        return pts[0].1;
    }
    if x >= pts[n - 1].0 {
        return pts[n - 1].1;
    }
    let i = pts.windows(2).position(|w| x <= w[1].0).unwrap_or(n - 2);
    let ((x0, y0), (x1, y1)) = (pts[i], pts[i + 1]);
    y0 + (y1 - y0) * (x - x0) / (x1 - x0)
}

/// Figure 62(e): stick force (N, pull positive) → incremental g command.
const PITCH_GRADIENT: [(f64, f64); 6] =
    [(-80.0, -4.0), (-30.0, -0.8), (-4.0, 0.0), (10.0, 0.0), (35.0, 0.4), (180.0, 10.6)];
/// Figure 64(b): stick force (N, right positive) → roll-rate command, deg/s.
const ROLL_GRADIENT: [(f64, f64); 8] = [
    (-75.0, -308.0),
    (-48.0, -80.0),
    (-26.0, -20.0),
    (-5.0, 0.0),
    (5.0, 0.0),
    (26.0, 20.0),
    (48.0, 80.0),
    (75.0, 308.0),
];
/// Figure 65(b): pedal force (N, right positive) → rudder command, deg of yaw to the right.
const RUDDER_GRADIENT: [(f64, f64); 4] = [(-480.0, -30.0), (-70.0, 0.0), (70.0, 0.0), (480.0, 30.0)];
/// Figure 62(b): negative g limit by q̄ (kN/m²).
const NEG_G: [(f64, f64); 2] = [(1.6, -1.0), (8.9, -4.0)];
/// Figure 62(c): pitch-rate gain by q̄ (kN/m²).
const Q_GAIN: [(f64, f64); 2] = [(4.4, 1.0), (15.5, 0.37)];
/// Figure 62(d): pitch-loop gain by q̄ (kN/m²).
const LOOP_GAIN: [(f64, f64); 2] = [(12.3, 1.0), (43.4, 0.5)];

/// Figure 62(d)'s pitch-loop gain at `qbar_k` (kN/m²), continued past its last point as 1/q̄. TP-1538's schedule
/// ends at 43.4 kN/m²; held there, the gain times the stabilator's moment (which grows with q̄) made the pitch loop
/// unstable low down at high speed (the Barak's g swung −0.1 to 2.1 g with the stick centred at 400 m/s, 500 m). The
/// F-16's gains give "relatively constant aircraft response for a given stick input, regardless of altitude or
/// airspeed" (T.O. GR1F-16CJ-1 p. 1-121); the 1/q̄ that keeps the loop's stabilator moment constant is inferred
/// (modern-iaf/docs/flight-model.md §9.11).
fn loop_gain(qbar_k: f64) -> f64 {
    let (q_end, k_end) = LOOP_GAIN[LOOP_GAIN.len() - 1];
    if qbar_k > q_end { k_end * q_end / qbar_k } else { table(&LOOP_GAIN, qbar_k) }
}

/// T.O. 1F-16A-1 figure 1-44, CAT III: per gross weight (lb), the α limit at 1 g and the point (α, g) where the CAT III
/// line meets the CAT I limit (read off the chart, ±0.1°).
const CAT3_LIMIT: [(f64, f64, f64, f64); 3] =
    [(25_000.0, 15.5, 16.25, 8.6), (30_000.0, 15.65, 17.05, 8.35), (35_000.0, 15.8, 18.0, 8.0)];
/// The CAT III limiter's gain, g per degree of α over the line (inferred: high enough to hold the steep line within
/// about half a degree with the stick full aft).
const CAT3_GAIN: f64 = 20.0;
/// The integrator's gain in the g command region (below the α limiter), per s (inferred: TP-1538's 5 on the g error
/// alone overshoots to 10 g; 2.5 meets the onset source, modern-iaf/docs/flight-model.md §9.11).
const G_INTEGRATOR: f64 = 2.5;
/// The negative g limiter's relief, deg/s of the integrator per g past the negative limit (inferred: swept 2026-11-19
/// so a full push below Mach 1, 100–350 m/s at 500–10,000 m, stays short of the damage load on the Barak, the Sufa
/// and the Adir; 30 left −3.5 g).
const G_RELIEF: f64 = 120.0;

/// CAT III's α limit (deg) at load factor `n` (g) for a jet of `weight_lb`: figure 1-44's line for that weight,
/// interpolated between the chart's weights and held outside them.
pub fn cat3_alpha_limit(weight_lb: f64, n: f64) -> f64 {
    let w = weight_lb.clamp(CAT3_LIMIT[0].0, CAT3_LIMIT[2].0);
    let i = if w <= CAT3_LIMIT[1].0 { 0 } else { 1 };
    let (a, b) = (CAT3_LIMIT[i], CAT3_LIMIT[i + 1]);
    let k = (w - a.0) / (b.0 - a.0);
    let lerp = |x: f64, y: f64| x + (y - x) * k;
    let (a1, a2, g2) = (lerp(a.1, b.1), lerp(a.2, b.2), lerp(a.3, b.3));
    a1 + (n - 1.0) / (g2 - 1.0) * (a2 - a1)
}

/// The speed brake's rate, deg/s (inferred: two seconds to open).
pub const SB_RATE: f64 = 30.0;

/// The α the F-16's limiter holds at 1 g, deg (T.O. 1F-16A-1 figure 1-44, TP-1538's limiter). A jet with another
/// limit ([`Fcs::with_alpha_max`]) has the limiter, the α filter's range, the departure prevention and the pedals'
/// fade moved by the difference (inferred: the F-35I's 50°, modern-iaf/docs/flight-model.md §9.19).
pub const F16_ALPHA_MAX: f64 = 25.2;
/// The α-rate lead (s) of a shifted limiter's second branch (inferred: from a sweep of 0–1 s on 2026-11-16, 0.6 s holds
/// a full pull at 150–400 kt within 2.2° of the F-35I's 50°).
const ALPHA_RATE_LEAD: f64 = 0.6;

/// The integrator's nose-down end on the F-15s flown by hand, deg.
const HIGH_ALPHA_FLOOR: f64 = -6.0;
/// The ailerons' travel, deg (TP-1538's).
pub const DA_MAX: f64 = 21.5;

/// The full stick's and pedals' forces, N: the ends of the gradients above (inferred: the game's stick and pedals
/// cover each gradient's whole range; a push reaches −80 N, a pull 180 N).
const PULL_N: f64 = 180.0;
const PUSH_N: f64 = 80.0;
const LAT_N: f64 = 75.0;
const PEDAL_N: f64 = 480.0;

/// The F-15E's control augmentation (CAS) and its hydromechanical controls as the control laws see them (TO 1F-15E-1
/// pp. 1-24 to 1-31). The default, every axis engaged and both ratios at AUTO with no rudder limiter, leaves the
/// control laws as they are (every other jet's).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Cas {
    /// An axis disengaged: pitch, roll, yaw.
    pub off: [bool; 3],
    /// The pitch and roll ratios locked mid-range (the ratio switch at EMERG or the hydraulic pressure lost).
    pub pitch_emerg: bool,
    pub roll_emerg: bool,
    /// The pitch and roll ratios failed ([`RATIO_FAILED`]).
    pub ratio_failed: [bool; 2],
    /// The mechanical aileron-rudder interconnect disengaged (a ratio at EMERG, the anti-skid OFF or PULSER with
    /// the gear handle down, on the ground).
    pub ari_off: bool,
    /// The jet has the rudder travel limiter (above Mach 1.5).
    pub rudder_limiter: bool,
}

impl Cas {
    /// The pitch ratio at `qbar` Pa: EMERG locks it, also a failed one.
    pub fn pitch_ratio(&self, qbar: f64) -> f64 {
        match (self.pitch_emerg, self.ratio_failed[0]) {
            (true, _) => RATIO_EMERG,
            (_, true) => RATIO_FAILED,
            _ => pitch_ratio(qbar * PSF),
        }
    }

    /// The roll ratio with the gear up.
    fn roll_ratio(&self, mach: f64, stick_y: f64) -> f64 {
        match (self.roll_emerg, self.ratio_failed[1]) {
            (true, _) => RATIO_EMERG,
            (_, true) => RATIO_FAILED,
            _ => roll_ratio(mach, stick_y, false),
        }
    }
}

/// Pa to lb/ft².
const PSF: f64 = 0.020885;
/// The pitch and roll ratios locked mid-range: "The indicator will show 0.3 to 0.5 if the pitch ratio switch is
/// placed in EMERG or hydraulic pressure is lost" (p. 1-27); the roll ratio's "mid-range" taken alike.
pub const RATIO_EMERG: f64 = 0.4;
/// A failed ratio (inferred: the TO's step for a pitch ratio "below 0.4" and its "stick forces considerably higher than
/// normal" put it low; it gives no figure).
pub const RATIO_FAILED: f64 = 0.2;
/// The pitch-axis loop gain, pitch-rate damping and roll-rate loop left with an axis' CAS off: the hydromechanical
/// system alone, "reduced response" (inferred size: half).
const CAS_OFF_K: f64 = 0.5;
/// The rudder travel limiter's Mach and the pedals' travel it leaves (inferred: the TO gives no figure).
pub const RUDDER_LIMIT_MACH: f64 = 1.5;
const RUDDER_LIMIT_K: f64 = 0.5;

/// The automatic pitch ratio at `qbar_psf`: 1.0 at slow speeds, near zero at Mach 0.9 near sea level (p. 1-27;
/// inferred: linear in dynamic pressure from 150 to 1,200 psf, 0.05 at least).
pub fn pitch_ratio(qbar_psf: f64) -> f64 {
    (1.0 - (qbar_psf - 150.0) / 1_050.0).clamp(0.05, 1.0)
}

/// The automatic roll ratio: high subsonic, 2/3 above Mach 1.0 (the ROLL RATIO caution's limit), reduced as the
/// stick moves forward or aft (inferred: by half at full travel), full with the gear down (p. 1-27).
pub fn roll_ratio(mach: f64, stick_y: f64, gear_down: bool) -> f64 {
    if gear_down {
        return 1.0;
    }
    (if mach > 1.0 { 2.0 / 3.0 } else { 1.0 }) * (1.0 - 0.5 * stick_y.abs().min(1.0))
}

/// The CAS control panel and the ratio switches (TO 1F-15E-1 pp. 1-24 to 1-31): the three CAS switches, PITCH RATIO
/// and ROLL RATIO, the T/O TRIM button and the BIT button.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CasPanel {
    /// The CAS switches ON (pitch, roll, yaw) and the axes engaged: pitch or yaw disengaging takes roll with it, and
    /// roll engages only with yaw engaged (its switch moved again: the RESET).
    pub sw: [bool; 3],
    pub engaged: [bool; 3],
    /// PITCH RATIO and ROLL RATIO at EMERG.
    pub pitch_emerg: bool,
    pub roll_emerg: bool,
    /// The pitch and roll ratios failed ([`super::failures::Failure::Ratio`]).
    pub ratio_failed: [bool; 2],
    /// The T/O TRIM and BIT buttons held.
    pub to_trim: bool,
    pub bit_held: bool,
    /// The AFCS BIT: 0 not run, 1 in test, 2 passed, 3 failed, 4 interrupted (INCOMPLETE); the test's time, s.
    pub bit: u8,
    /// The rudder trim knob: 0 full left, 10 centred, 20 full right.
    pub rudder_trim: u8,
    bit_t: f64,
}

/// The rudder trim's authority, of the full pedal (inferred: the TO gives none).
const RUDDER_TRIM_PEDAL: f64 = 0.25;
/// The AFCS BIT's run, s (inferred: the TO gives no time).
const BIT_S: f64 = 20.0;

impl Default for CasPanel {
    fn default() -> CasPanel {
        CasPanel {
            sw: [true; 3],
            engaged: [true; 3],
            pitch_emerg: false,
            roll_emerg: false,
            ratio_failed: [false; 2],
            to_trim: false,
            bit_held: false,
            bit: 0,
            bit_t: 0.0,
            rudder_trim: 10,
        }
    }
}

impl CasPanel {
    /// A switch set: "cas_pitch", "cas_roll", "cas_yaw" 0 OFF, 1 ON (ON engages the axis: the RESET); "pitch_ratio"
    /// 0 EMERG, 1 AUTO; "roll_ratio" 0 AUTO, 1 EMERG (as the cockpit's switches stand); "to_trim", "cas_bit" 1 held;
    /// "rud_trim" 0 … 20, 10 centred.
    /// False for another name.
    pub fn set(&mut self, name: &str, pos: i8) -> bool {
        let b = |now: bool| super::fuel::next_pos(i8::from(now), pos, 2) == 1;
        match name {
            "cas_pitch" | "cas_roll" | "cas_yaw" => {
                let i = ["cas_pitch", "cas_roll", "cas_yaw"].iter().position(|n| *n == name).unwrap_or(0);
                self.sw[i] = b(self.sw[i]);
                self.engaged[i] = self.sw[i] && (i != 1 || self.engaged[2]);
                self.drop_axes([false; 3]);
            }
            "pitch_ratio" => self.pitch_emerg = !b(!self.pitch_emerg),
            "roll_ratio" => self.roll_emerg = b(self.roll_emerg),
            "to_trim" => self.to_trim = b(self.to_trim),
            "rud_trim" => self.rudder_trim = pos.clamp(0, 20) as u8,
            "cas_bit" => {
                let held = b(self.bit_held);
                if held && !self.bit_held && self.bit != 1 {
                    self.bit = 0;
                }
                self.bit_held = held;
            }
            _ => return false,
        }
        true
    }

    /// The axes with a fault (pitch, roll, yaw) drop off line, pitch or yaw with roll.
    pub fn drop_axes(&mut self, fault: [bool; 3]) {
        for (e, f) in self.engaged.iter_mut().zip(fault) {
            *e &= !f;
        }
        self.engaged[1] &= self.engaged[0] && self.engaged[2];
    }

    /// A switch's position ([`CasPanel::set`]'s values); None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        if name == "rud_trim" {
            return Some(self.rudder_trim as i8);
        }
        Some(i8::from(match name {
            "cas_pitch" => self.sw[0],
            "cas_roll" => self.sw[1],
            "cas_yaw" => self.sw[2],
            "pitch_ratio" => !self.pitch_emerg,
            "roll_ratio" => self.roll_emerg,
            "to_trim" => self.to_trim,
            "cas_bit" => self.bit_held,
            _ => return None,
        }))
    }

    /// A step of `dt` s: T/O TRIM held drives the roll and pitch trims (stick units) to the take-off position, 0, at
    /// `trim_rate` per s; the BIT runs while its button is held on the ground with the holding brake on (the MPD's AFCS
    /// push left out: the displays are a later slice) and passes with every axis engaged.
    pub fn step(&mut self, dt: f64, on_ground: bool, holding_brake: bool, trims: [&mut f64; 2], trim_rate: f64) {
        if self.to_trim {
            for t in trims {
                *t -= t.clamp(-trim_rate * dt, trim_rate * dt);
            }
            self.rudder_trim = 10;
        }
        if !on_ground {
            if self.bit == 1 {
                self.bit = 0;
            }
        } else if self.bit_held && holding_brake && self.bit == 0 {
            (self.bit, self.bit_t) = (1, 0.0);
        } else if self.bit == 1 {
            self.bit_t += dt;
            if self.bit_t >= BIT_S {
                self.bit = if self.engaged == [true; 3] { 2 } else { 3 };
            }
        }
    }

    /// The pedal the rudder trim holds, −1…1.
    pub fn trim_pedal(&self) -> f64 {
        (f64::from(self.rudder_trim) - 10.0) / 10.0 * RUDDER_TRIM_PEDAL
    }

    /// The paddle switch: a BIT in test ends INCOMPLETE (TO p. 1-124).
    pub fn interrupt_bit(&mut self) {
        if self.bit == 1 {
            self.bit = 4;
        }
    }

    /// The T/O TRIM light: the button held with the trims at the take-off position (p. 1-25).
    pub fn to_trim_light(&self, trims: [f64; 2]) -> bool {
        self.to_trim && trims.iter().all(|t| t.abs() < 1e-3)
    }

    /// The control laws' view ([`Cas`]); `hyd_ok` the ratios' hydraulic pressure, `ari_off` the anti-skid's or the
    /// ground's.
    pub fn cas(&self, hyd_ok: bool, ari_off: bool) -> Cas {
        let (pitch_emerg, roll_emerg) = (self.pitch_emerg || !hyd_ok, self.roll_emerg || !hyd_ok);
        Cas {
            off: self.engaged.map(|e| !e),
            pitch_emerg,
            roll_emerg,
            ratio_failed: self.ratio_failed,
            ari_off: ari_off || pitch_emerg || roll_emerg,
            rudder_limiter: true,
        }
    }
}

/// The control system's state.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Fcs {
    /// The jet's load-factor limits, g (figure 62(a)'s +8 incremental is the F-16's 9 g).
    max_g: f64,
    min_g: f64,
    /// The jet's α limit less the F-16's, deg (0 on the F-16s).
    alpha_shift: f64,
    /// The filtered α of the last step, deg (for the shifted limiter's α-rate lead).
    alpha_prev: f64,
    // Pitch.
    f_long: Lag,
    n_cmd: Lag,
    alpha_f: Lag,
    q_wash: Lag,
    an_f: Lag,
    lead_x: f64,
    integ: f64,
    dh: Actuator,
    // Roll.
    f_lat: Lag,
    p_cmd: Lag,
    /// The production F-16's roll command: reborn's roll channel (`channels::Angle`, its rate ramped at `accel`).
    p_ramp: Angle,
    /// The flight's time, s (the channel's clock).
    t: f64,
    p_f: Lag,
    /// The production F-16's roll (`data_set::F16_ROLL`) and the jet's span, m; None: TP-1538's figure 64.
    roll: Option<(Roll, f64)>,
    da: Actuator,
    // Yaw.
    f_ped: Lag,
    r_f: Lag,
    yaw_lead_x: f64,
    yaw_wash: Lag,
    dr: Actuator,
    // Leading-edge flap.
    lef_alpha_x: f64,
    lef: Actuator,
    // Speed brake.
    sb: Actuator,
    /// The jet's own handling at high angle of attack ([`super::high_alpha`]), flown by hand: no limiter.
    high: Option<&'static HighAlpha>,
    /// Its spin recovery mode, and the time the yaw rate has been past its first figure, s.
    recovery: (bool, f64),
}

impl Fcs {
    /// The control system of a jet limited to `max_g` / `min_g` (g): the g command stops at `max_g` − 1 incremental
    /// and at figure 62(b)'s negative limit or `min_g` − 1, whichever is less negative. `roll`: the production F-16's
    /// roll and the jet's span (m), or None for TP-1538's control system A.
    pub fn new((max_g, min_g): (f64, f64), roll: Option<(Roll, f64)>) -> Fcs {
        let p_ramp =
            roll.map_or_else(Angle::default, |(r, _)| Angle::new(0.0, r.accel as f32, r.accel as f32, r.rate as f32));
        Fcs { max_g, min_g, roll, p_ramp, ..Fcs::default() }
    }

    /// The control system with the limiter holding `deg` of α at 1 g ([`F16_ALPHA_MAX`]: no change).
    pub fn with_alpha_max(self, deg: f64) -> Fcs {
        Fcs { alpha_shift: deg - F16_ALPHA_MAX, ..self }
    }

    /// The control system of a jet with its own handling at high angle of attack (None: no change).
    pub fn with_high_alpha(self, high: Option<&'static HighAlpha>) -> Fcs {
        Fcs { high, ..self }
    }

    /// The flight controls' spin recovery mode is on ([`super::high_alpha::Recovery`]).
    pub fn spin_recovery(&self) -> bool {
        self.recovery.0
    }

    /// The F-15s' ailerons at high angle of attack (`h`): `da_c` (the roll rate's) gives way to the stick alone, whose
    /// travel the mechanical system cuts with the stick fore or aft ([`roll_ratio`]) but not in the spin recovery mode.
    fn high_alpha_aileron(&mut self, h: &HighAlpha, da_c: f64, pilot: &Pilot, s: &Sensors, mach: f64, dt: f64) -> f64 {
        let (on, t) = self.recovery;
        let t = if s.r.abs() > h.recovery.above { t + dt } else { 0.0 };
        self.recovery = ((on && s.r.abs() > h.recovery.below) || (t > 0.0 && t >= h.recovery.after_s), t);
        let ratio = if self.recovery.0 { 1.0 } else { pilot.cas.roll_ratio(mach, pilot.stick_y) };
        let k = h.direct(s.alpha);
        da_c * (1.0 - k) + pilot.stick_x.clamp(-1.0, 1.0) * DA_MAX * ratio * k
    }

    /// One step of `dt` s (the rigid body's integrator step, at most 1/120 s): the surfaces' positions.
    pub fn step(&mut self, pilot: &Pilot, s: &Sensors, dt: f64) -> Surfaces {
        let s = &s.gains_view();
        let qbar_k = s.qbar / 1000.0;
        // α filter (figure 62: limited −5…30°, 10/(s + 10)), shared by the three axes.
        // By hand the F-15s' limiter yields to the stick.
        let high = self.high.filter(|_| pilot.g_command.is_none());
        let sh = self.alpha_shift + high.map_or(0.0, |h| h.limit_shift(pilot.stick_y));
        let alpha_f = self.alpha_f.step(10.0, s.alpha.clamp(-5.0, 30.0 + sh), dt);

        // --- Pitch (figure 62(a)) ---
        let force = if pilot.stick_y >= 0.0 { pilot.stick_y * PULL_N } else { pilot.stick_y * PUSH_N };
        let f = self.f_long.step(60.0, force, dt);
        let cas = &pilot.cas;
        // Pitch CAS off: the hydromechanical system alone, its pitch ratio scheduled for a constant g per stick
        // travel; at EMERG the ratio stays mid-range, so the stick's g is the schedule's times RATIO_EMERG over it
        // (inferred).
        let ratio_k = if cas.off[0] { cas.pitch_ratio(s.qbar) / pitch_ratio(s.qbar * PSF) } else { 1.0 };
        let n = pilot.g_command.map_or_else(|| table(&PITCH_GRADIENT, f) * ratio_k, |g| g - 1.0) + pilot.ap_g;
        // The MPO overrides the negative g limiter (T.O. 1F-16A-1, "MANUAL PITCH Override"): the jet's own limit
        // stays (inferred).
        let neg = if pilot.mpo { self.min_g - 1.0 } else { table(&NEG_G, qbar_k).max(self.min_g - 1.0) };
        let cmd = n.clamp(neg, self.max_g - 1.0);
        let n_f = self.n_cmd.step(8.3, cmd, dt);
        // Pitch rate washed out, s/(s + 1).
        let q_wo = s.q - self.q_wash.step(1.0, s.q, dt);
        // The α limiter: 0.322 g/deg above 15° (with pitch-rate lead), 1 g/deg more above 20.4°.
        let l1 = (0.322 * (alpha_f + 0.7 * table(&Q_GAIN, qbar_k) * q_wo - 15.0 - sh)).max(0.0);
        // A jet with a higher limit (the F-35I) also leads the second branch by α's rate × `ALPHA_RATE_LEAD`: TP-1538's
        // pitch-rate lead is washed out (s/(s + 1)) before the jet has climbed the 35° from 15° to 50°, so without it
        // a full pull overshot to 68° (inferred, modern-iaf/docs/flight-model.md §9.19). None on the F-16s.
        let a_dot = (alpha_f - self.alpha_prev) / dt.max(1e-6);
        self.alpha_prev = alpha_f;
        let lead = if sh > 0.0 { ALPHA_RATE_LEAD * a_dot } else { 0.0 };
        let l2 = (alpha_f + lead - 20.4 - sh).max(0.0);
        // Feedback: (3s + 12)/(s + 12) of the limiter's first branch, pitch rate and filtered (an − 1).
        let an = self.an_f.step(50.0, s.an - 1.0, dt);
        // CAT III (figure 1-44): the α limit of the jet's weight at its load factor, with the same pitch-rate lead.
        let l3 = if pilot.cat3 {
            let lim = cat3_alpha_limit(s.weight_lb, an + 1.0);
            CAT3_GAIN * (alpha_f + 0.7 * table(&Q_GAIN, qbar_k) * q_wo - lim).max(0.0)
        } else {
            0.0
        };
        let damp = if cas.off[0] { CAS_OFF_K } else { 1.0 };
        let fb_in = l1 + l3 + 0.334 * damp * q_wo + an;
        // (3s + 12)/(s + 12) = 3 − 24/(s + 12): x' = u − 12 x, y = 3u − 24x.
        self.lead_x += (fb_in / 12.0 - self.lead_x) * (1.0 - (-12.0 * dt).exp());
        let fb = 3.0 * fb_in - 24.0 * self.lead_x;
        let u = 1.5 * damp * loop_gain(qbar_k) * (n_f - fb - l2);
        // The integrator (±25°), held at zero with weight on the wheels (inferred: the F-16's weight-on-wheels
        // switch; TP-1538 flies no ground phase), and the proportional path (5, ±25°). Below the α limiter the
        // production F-16 is a g command system ("Commanded pitch responses are in g increments per stick force for
        // AOA below 15 degrees", T.O. 1F-16A-1): there the integrator takes the g error alone (`G_INTEGRATOR`), so
        // the jet holds the commanded g while its speed and pitch rate change; TP-1538's integrator (5/s on the whole
        // shaped error, its washed-out pitch rate included) stopped 0.5 g short and reached it slowly. On the
        // limiter, TP-1538's; and on a push at negative α that commands more than half the negative increment the
        // limit allows (below −1 g at −3 g), where the g error alone wound the integrator up and overshot the −3 g
        // limit to −3.9 g (modern-iaf/docs/flight-model.md §9.11).
        let push = n_f < 0.5 * neg && alpha_f < 0.0;
        // Pitch CAS off: no integrator (the hydromechanical system does not hold the g).
        let ui = if cas.off[0] {
            0.0
        } else if l1 + l2 + l3 > 0.0 || push {
            5.0 * u
        } else {
            G_INTEGRATOR * 1.5 * loop_gain(qbar_k) * (n_f - an)
        };
        // The negative g limiter (the "AOA/g limiter"'s negative g, T.O. GR1F-16CJ-1 p. 1-121): past the negative
        // limit the integrator is driven back (`G_RELIEF`), so a speed that grows in the dive does not carry the jet
        // past it. The pull keeps its tuning (§9.11: 9.3 g at most, 9.51 g low down at high speed).
        let over = (an - neg).min(0.0);
        // MPO above α 29° (T.O. 1F-16A-1: "enable manual control of the horizontal tails"): full stick is full
        // stabilator, centred stick streamlines it; the integrator follows (the proportional path returns at once
        // when the MPO lets go; the actuator's 60 deg/s limits the step).
        let manual = pilot.mpo && s.alpha > 29.0 + sh;
        // The α feedforward stays on the F-16's range (to 30°; the F-35I's limit beyond it, inferred).
        let dh_cmd = if manual {
            let dh = -25.0 * pilot.stick_y.clamp(-1.0, 1.0);
            self.integ = (0.5 * alpha_f.min(30.0) - dh).clamp(-25.0, 25.0);
            dh
        } else {
            // The F-15s' limiter falls by many degrees as the stick comes forward out of a stall: the integrator stops
            // short of the nose-down stop, or it holds the jet at negative g for seconds after (inferred).
            let floor = if high.is_some() { HIGH_ALPHA_FLOOR } else { -25.0 };
            self.integ = if s.on_ground { 0.0 } else { (self.integ + (ui - G_RELIEF * over) * dt).clamp(floor, 25.0) };
            -(self.integ + (5.0 * u).clamp(-25.0, 25.0)) + 0.5 * alpha_f.min(30.0)
        };
        let dh = self.dh.step(20.2, 60.0, (-25.0, 25.0), dh_cmd, dt);

        // --- Roll (figure 64(a); the notch filter and the command shaping left out, inferred) ---
        let f = self.f_lat.step(60.0, pilot.stick_x * LAT_N, dt);
        let full = ROLL_GRADIENT[ROLL_GRADIENT.len() - 1].1;
        // The production F-16 (`data_set::F16_ROLL`): figure 64(b)'s stick shape scaled to its full-stick rate and
        // reached at its onset as reborn's Real roll is: its roll channel (`channels::Angle`, the original's
        // `FUN_005adc70`) ramps the commanded rate at `accel` (the full-stick command alone reaches 90° in 0.55 s; the
        // jet lags it by its flaperons' rate and reaches 90° within MIL-STD-1797 Level 1's 1.0 s, the real jet's
        // reference, modern-iaf/docs/flight-model.md §9.13). Then the flaperons' rate and travel
        // (the aileron is half their difference: (20° down + 23° up) / 2 = 21.5°, as TP-1538's). The stick's command
        // also goes forward as the aileron that rolls the jet steadily at that rate (the roll damping met by the roll
        // control: δa = Clp·(p·b/2V) / Cl_δa, TP-1538's derivatives,
        // `aircraft::F16_CLP`; inferred: figure 64(a)'s proportional loop alone stops short of its command); the loop
        // corrects the rest, so a steady moment (unbalanced stores) still rolls the jet. TP-1538's control system A
        // otherwise, and for the autopilot's rate command: 308 deg/s, 10/(s + 10), 80 deg/s, ±21.5°, no feedforward.
        // CAT III: the stick's roll command × `F16_CAT3_ROLL` (T.O. 1F-16A-1 figure 1-43).
        let stick = table(&ROLL_GRADIENT, f) * if pilot.cat3 { F16_CAT3_ROLL } else { 1.0 };
        let (da_rate, da_max) =
            self.roll.map_or((80.0, DA_MAX), |(r, _)| (r.flaperon_rate, (r.flaperon.0 + r.flaperon.1) / 2.0));
        let (p_cmd, ff_span) = match (self.roll, pilot.roll_rate_command) {
            (Some((r, span)), None) => {
                self.p_ramp.set(self.t, 0.0, (stick * r.rate / full) as f32);
                // The autopilot's command, when it takes over, starts from the stick's.
                self.p_cmd.y = self.p_ramp.sample(self.t + dt).1 as f64;
                (self.p_cmd.y, span)
            }
            (_, c) => {
                // The stick's ramp starts again from rest when the autopilot lets go.
                let a = self.p_ramp;
                self.p_ramp = Angle::new(0.0, a.start_accel, a.stop_accel, a.max_rate);
                (self.p_cmd.step(10.0, c.unwrap_or(stick), dt), 0.0)
            }
        };
        let p_cmd = p_cmd + pilot.ap_p;
        self.t += dt;
        let p_f = self.p_f.step(50.0, s.p, dt);
        let r_f = self.r_f.step(50.0, s.r, dt);
        // Above α 29° (the F-16's; moved with the jet's limit) the departure / spin prevention drives the ailerons
        // against the yaw rate instead.
        let trim = pilot.roll_trim * full;
        let (roll_cmd, ff) = if high.is_none() && alpha_f >= 29.0 + sh {
            (-8.34 * r_f, 0.0)
        } else {
            (p_cmd + trim - p_f, F16_CLP * p_cmd.to_radians() * ff_span / (2.0 * s.tas.max(30.0)) / F16_CL_DA)
        };
        // Roll CAS off: the ailerons by the stick alone through the roll ratio (mid-range at EMERG), no rate
        // feedback (the CAS moves the stabilators only, p. 1-29: inferred as the rate loop's share).
        let mach = (2.0 * s.qbar / (1.4 * s.ps.max(1.0))).sqrt();
        let da_c = if pilot.cas.off[1] && (high.is_some() || alpha_f < 29.0 + sh) {
            let ratio = pilot.cas.roll_ratio(mach, pilot.stick_y);
            (pilot.stick_x + pilot.roll_trim).clamp(-1.0, 1.0) * da_max * ratio
        } else {
            (ff + 0.12 * roll_cmd).clamp(-da_max, da_max)
        };
        let da_c = match high {
            Some(h) => self.high_alpha_aileron(h, da_c, pilot, s, mach, dt),
            None => da_c,
        };
        let da = -self.da.step(20.2, da_rate, (-da_max, da_max), da_c, dt);

        // --- Yaw (figure 65(a)) ---
        let f = self.f_ped.step(60.0, pilot.pedal * PEDAL_N, dt);
        // The pedals fade out to none at α 30° (TP-1538); CAT III: none from α 15° (T.O. 1F-16A-1 figure 1-43: "Zero
        // rudder authority available at 15° AOA", faded from 5°, inferred); MPO above α 29°: full (figure 1-43 note 2).
        let fade = if pilot.mpo && s.alpha > 29.0 + sh {
            1.0
        } else if let Some(h) = high {
            h.pedal(s.alpha)
        } else if pilot.cat3 {
            ((15.0 - alpha_f) / 10.0).clamp(0.0, 1.0)
        } else {
            ((30.0 + sh - alpha_f) / 10.0).clamp(0.0, 1.0)
        };
        let limited = pilot.cas.rudder_limiter && mach >= RUDDER_LIMIT_MACH;
        let pedal = table(&RUDDER_GRADIENT, f) * fade * if limited { RUDDER_LIMIT_K } else { 1.0 };
        // Stability-axis yaw rate r − p·α, (3s + 15)/(s + 15), washed out 1.5 s/(s + 1).
        let r_stab = r_f - p_f * alpha_f / 57.3;
        self.yaw_lead_x += (r_stab / 15.0 - self.yaw_lead_x) * (1.0 - (-15.0 * dt).exp());
        let lead = 3.0 * r_stab - 30.0 * self.yaw_lead_x;
        let damper = 1.5 * (lead - self.yaw_wash.step(1.0, lead, dt));
        // The aileron-rudder interconnect: 0.075 α minus a term that fades in with q̄/ps (figure 65(a)).
        let tri = (1.0 - alpha_f.abs() / 10.0).max(0.0);
        let ramp = ((s.qbar / s.ps.max(1.0) - 0.187) / (1.129 - 0.187)).clamp(0.0, 1.0);
        // The F-15E's mechanical ARI: off at EMERG, with the anti-skid's rule, supersonic and on the ground (p. 1-27).
        let ari_off = pilot.cas.ari_off || (pilot.cas.rudder_limiter && (mach > 1.0 || s.on_ground));
        let ari = if ari_off { 0.0 } else { (0.075 * alpha_f - tri * ramp) * da_c };
        // Yaw CAS off: no yaw damper or sideslip feedback.
        let aug = if pilot.cas.off[2] { 0.0 } else { 0.5 * (damper + 19.32 * s.ay) };
        let yaw_right = if high.is_none() && alpha_f >= 29.0 + sh && !pilot.cas.off[2] {
            pedal - 0.75 * r_f
        } else {
            pedal + ari - aug
        };
        let dr = -self.dr.step(20.2, 120.0, (-30.0, 30.0), yaw_right, dt);

        // --- Leading-edge flap (appendix A): 1.38 (2s + 7.25)/(s + 7.25) α − 9.05 q̄/ps + 1.45, its actuator a
        // 0.136 s lag, 25 deg/s, 0…25° ---
        // (2s + 7.25)/(s + 7.25) = 2 − 7.25/(s + 7.25).
        self.lef_alpha_x += (s.alpha - self.lef_alpha_x) * (1.0 - (-7.25 * dt).exp());
        let alpha_lead = 2.0 * s.alpha - self.lef_alpha_x;
        let lef_cmd = match s.standby_gains {
            Some(true) => STANDBY_LEF_DEG.1,
            Some(false) => STANDBY_LEF_DEG.0,
            None => lef_schedule(alpha_lead, s.qbar, s.ps.max(1.0)),
        };
        let dlef = self.lef.step(1.0 / 0.136, 25.0, (0.0, 25.0), lef_cmd, dt);

        // Speed brake: to its command (0…60°) at 30 deg/s (inferred: two seconds to open).
        let dsb = self.sb.step(100.0, SB_RATE, (0.0, 60.0), pilot.speed_brake, dt);

        Surfaces { dh, da, dr, dlef, dsb, dtef: 0.0 }
    }

    /// Starts the control system settled at `alpha` (deg) with the stabilator at `dh` (deg): the filters at their
    /// steady values, the integrator holding the stabilator.
    pub fn settle(&mut self, alpha: f64, dh: f64, qbar: f64, ps: f64) {
        let a = alpha.clamp(-5.0, 30.0 + self.alpha_shift);
        self.alpha_f.y = a;
        self.alpha_prev = a;
        self.lef_alpha_x = alpha;
        self.lef.y = lef_schedule(alpha, qbar, ps.max(1.0));
        self.dh.y = dh;
        self.integ = (0.5 * a.min(30.0) - dh).clamp(-25.0, 25.0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gradients() {
        assert_eq!(table(&PITCH_GRADIENT, 0.0), 0.0);
        assert!((table(&PITCH_GRADIENT, 180.0) - 10.6).abs() < 1e-12);
        assert_eq!(table(&ROLL_GRADIENT, 75.0), 308.0);
        assert_eq!(table(&RUDDER_GRADIENT, -480.0), -30.0);
        assert_eq!(table(&NEG_G, 0.0), -1.0);
    }

    #[test]
    fn g_limits_per_jet() {
        // The Ra'am's +8.1 g: a full pull commands 7.1 g incremental, not 8; its −2 g: −3 incremental at most.
        let mut f = Fcs::new((8.1, -2.0), None);
        let s = Sensors { an: 1.0, qbar: 30_000.0, ps: 100_000.0, ..Sensors::default() };
        for _ in 0..200 {
            f.step(&Pilot { stick_y: 1.0, ..Pilot::default() }, &s, 0.01);
        }
        assert!((f.n_cmd.y - 7.1).abs() < 1e-6, "{}", f.n_cmd.y);
        for _ in 0..400 {
            f.step(&Pilot { stick_y: -1.0, ..Pilot::default() }, &s, 0.01);
        }
        assert!((f.n_cmd.y + 3.0).abs() < 1e-6, "{}", f.n_cmd.y);
    }

    #[test]
    fn actuator_limits() {
        // The stabilator moves at most 60 deg/s and stops at 25°.
        let mut a = Actuator::default();
        let y = a.step(20.2, 60.0, (-25.0, 25.0), 25.0, 0.1);
        assert!((y - 6.0).abs() < 1e-9);
        for _ in 0..100 {
            a.step(20.2, 60.0, (-25.0, 25.0), 90.0, 0.1);
        }
        assert_eq!(a.y, 25.0);
    }

    #[test]
    fn the_cas_panel_interlocks_trim_and_bit() {
        let mut c = CasPanel::default();
        c.set("cas_yaw", 0);
        assert_eq!(c.engaged, [true, false, false], "yaw off takes roll with it");
        c.set("cas_roll", -1);
        c.set("cas_roll", -1);
        assert!(!c.engaged[1], "roll needs yaw");
        c.set("cas_yaw", 1);
        c.set("cas_roll", 0);
        c.set("cas_roll", 1);
        assert_eq!(c.engaged, [true; 3]);
        c.set("pitch_ratio", 0);
        assert!(c.cas(true, false).pitch_emerg && c.cas(true, false).ari_off && c.get("pitch_ratio") == Some(0));
        assert!(CasPanel::default().cas(false, false).roll_emerg, "no hydraulics: mid-range");
        // T/O TRIM drives the roll trim to 0 and lights; the BIT on the ground with the holding brake.
        let (mut trim, mut pitch) = (0.1, -0.3);
        c.set("to_trim", 1);
        c.step(1.0, true, false, [&mut trim, &mut pitch], 0.2);
        assert!((pitch + 0.1).abs() < 1e-12 && trim == 0.0 && !c.to_trim_light([trim, pitch]), "the pitch still off");
        c.step(1.0, true, false, [&mut trim, &mut pitch], 0.2);
        assert!(c.to_trim_light([trim, pitch]));
        c.set("rud_trim", 20);
        assert_eq!((c.get("rud_trim"), c.trim_pedal()), (Some(20), RUDDER_TRIM_PEDAL));
        c.set("to_trim", 1);
        c.step(0.1, true, false, [&mut trim, &mut pitch], 0.2);
        assert_eq!(c.trim_pedal(), 0.0, "T/O TRIM centres it");
        c.set("cas_bit", 1);
        c.step(0.1, true, false, [&mut trim, &mut pitch], 0.2);
        assert_eq!(c.bit, 0, "holding brake off");
        c.step(0.1, true, true, [&mut trim, &mut pitch], 0.2);
        for _ in 0..300 {
            c.step(0.1, true, true, [&mut trim, &mut pitch], 0.2);
        }
        assert_eq!(c.bit, 2);
    }

    #[test]
    fn cas_off_flies_on_the_hydromechanical_system() {
        // Roll CAS off: the ailerons follow the stick through the roll ratio; EMERG locks it mid-range.
        let s = Sensors { an: 1.0, qbar: 20_000.0, ps: 100_000.0, tas: 180.0, ..Sensors::default() };
        let roll = |cas: Cas| {
            let mut f = Fcs::new((8.1, -2.0), None);
            for _ in 0..100 {
                f.step(&Pilot { stick_x: 0.5, cas, ..Pilot::default() }, &s, 0.01);
            }
            f.da.y
        };
        let off = Cas { off: [false, true, false], ..Cas::default() };
        assert!((roll(off).abs() - 0.5 * 21.5).abs() < 0.1, "{}", roll(off));
        assert!((roll(Cas { roll_emerg: true, ..off }).abs() - 0.5 * 21.5 * RATIO_EMERG).abs() < 0.1);
        // Pitch CAS off: the same pull commands the same g, flown with half the loop's gain and no integrator.
        let pull = |cas: Cas| {
            let mut f = Fcs::new((8.1, -2.0), None);
            for _ in 0..100 {
                f.step(&Pilot { stick_y: 0.3, cas, ..Pilot::default() }, &s, 0.01);
            }
            (f.n_cmd.y, f.integ)
        };
        let (n_on, _) = pull(Cas::default());
        let (n_off, i_off) = pull(Cas { off: [true, true, false], ..Cas::default() });
        assert!((n_on - n_off).abs() < 1e-9 && i_off == 0.0);
        assert_eq!(pitch_ratio(100.0), 1.0);
        assert!(pitch_ratio(1_200.0) < 0.1 && roll_ratio(1.2, 0.0, false) < 0.7 && roll_ratio(1.2, 1.0, true) == 1.0);
    }
}
