//! One flight on the 6-DoF: a jet with its control system, engines, gear and fuel, stepped by the game's frames
//! and read back as the original model's [`State`] and [`ApView`] in the game's ENU frame (modern-iaf/docs/
//! flight-model.md §9.12). The original game never builds one ([`crate::fm::Fm`]).

use super::aero::{Flow, Surfaces, add_drag, coefficients, lef_schedule};
use super::autopilot::{self, F16Autopilot, Panel as ApPanel, Sensed};
use super::body::{Body, MAX_FRAME, MAX_STEP, Quat};
use super::ecs::{Ecs, EcsInputs, F15Systems};
use super::engine::Engine;
use super::failures::{Failure, Failures, Inputs as FailureInputs};
use super::fcs::{Fcs, Pilot, Sensors};
use super::fuel::{F15Feed, TankSet, Tanks};
use super::gear::{Anchors, Arrest, HOOK_ARM_M};
use super::jets::{self, Jet, Split};
use super::limits::{self, Brakes, Stress};
use super::start::{Canopy, Phase, Start as Sequence};
use super::start_faults::{self, Pull};
use super::twin::{self, LEFT, RIGHT, TwinSystems};
use crate::aircraft::{ApView, Controls, Crash, Euler, Start, State};
use crate::atmosphere::air;
use crate::units::{FT, G, LB};
use crate::{Envelope, Params, Vec3};

/// The game's military throttle (the original's `MILITARY`).
const MILITARY: f32 = 0.74;
/// The F-15E's L / R OIL PRESS caution: the oil at or under 8 psi (TO 1F-15E-1 p. 1-8).
const OIL_PRESS_PSI: f32 = 8.0;
/// The F-15E's speed brake does not extend, and retracts, above this angle of attack, units (TO 1F-15E-1 p. 1-23).
const SB_MAX_UNITS: f64 = 25.0;
/// A twin's throttle held at mid-range for an airstart (TO 1F-15E-1 p. 3-14, the -229's restart): halfway from IDLE to
/// MIL on the lever (inferred: the TO gives no figure).
const MID_RANGE: f32 = MILITARY / 2.0;

/// The gear lever's ramp, as the original's: 0 down … 1.569 up at 0.5/s.
const GEAR_UP: f32 = 1.569;
const GEAR_RATE: f32 = 0.5;
/// The trailing-edge flaps' rate, deg/s: 20° in the gear's 3.1 s (inferred from the manual's "LG and TEF retraction
/// occurs simultaneously", T.O. GR1F-16CJ-1 p. 2-21).
const TEF_RATE: f64 = 20.0 / (GEAR_UP / GEAR_RATE) as f64;
/// The AoA probe's lowest valid calibrated airspeed, kt: below it the AoA gauge and indexer rest at 0° (inferred:
/// T.O. 1F-16-1 as quoted on the DCS forum: "When NLG WOW occurs, all AOA indications are based on zero degrees", the
/// transmitters being unreliable at slow speeds, https://forum.dcs.world/topic/245600-already-reportedaoa-indicator-reading-during-nlg-wow;
/// the 60 kt figure is ours).
const PROBE_MIN_KT: f64 = 60.0;
/// The indicated AoA's lag, s (inferred: enough to steady the needle at taxi and take-off speeds).
const PROBE_TAU: f64 = 0.25;
/// The autopilot's taxi turn radius, m: the original's pivot arc (`Aircraft::set_pivot`).
const PIVOT_RADIUS: f64 = 30.0;
/// ... and the F-15's, on its button's wide range (inferred: half the arc, inside a taxiway's corner; its last pivot
/// starts on the runway's edge at Hatzerim and Tel Nof, and 30 m swung it 17 m off the pavement).
const PIVOT_RADIUS_F15: f64 = 15.0;
/// The pivot brakes straight only past this many times [`PIVOT_RADIUS`]'s grip speed squared (inferred: 11 m/s); slower
/// it steers on the wider radius the grip allows. With the bound at the radius itself (9 m/s) the jet's idle thrust
/// held it there in every pivot, the wheel on and off, and its turns swung 47 m wide, 23 to 93 m off Ramat David's
/// and Nevatim's taxiways (2026-11-29).
const PIVOT_FAST: f64 = 1.5;
/// The pedals' deflection (of 1) below which the nose-wheel steering is off and the nose wheel castors. The F-16's
/// steering has no speed schedule (±32°), but the pilot engages it with a button when it is needed: "Use NWS until
/// rudder is effective (approximately 70 knots)", "NWS should not be engaged above taxi speed unless required"
/// (T.O. 1F-16A-1 pp. 2-20, 2-25). The game has no NWS button: the pedals engage it (inferred). With the steering
/// held straight under full antiskid braking (the main tyres keep 0.15 of side grip) the jet yawed away into a ground
/// loop (2026-11-16); a castoring nose wheel leaves it running straight on its mains.
pub(crate) const NWS_ON_PEDAL: f32 = 0.02;
/// Below this ground speed, kt, the nose-wheel steering stays engaged with the pedals centred: the nose wheel follows
/// the pedals back to straight, as when taxiing with NWS on. Castoring there let a ground turn run on after the pedals
/// were centred (the user, 2026-11-17: the jet "keeps moving after I release", turning; the Sufa at 10 kt still
/// turned at 13 deg/s 2 s later). Held straight under full braking the jet stays straight from 30 kt and below
/// and ground-loops from 40 kt (inferred: the taxi speed).
const NWS_TAXI_KT: f64 = 30.0;
/// The toe brakes go from off to full (and back) over this time, s: the brake key is a switch, and a step from no
/// braking to full pitched the nose down 40 % past its braked attitude (inferred: a pilot's press on the pedals).
const BRAKE_RAMP_S: f64 = 0.5;
/// On the ground a press of the speed-brake key let go within this time, s, works the speed brakes; a longer one only
/// brakes the wheels (inferred: a tap).
const SB_TAP_S: f64 = 0.25;
/// The systems damage flag of the brakes (docs/damage.md): the speed brakes stay where they are.
const BRAKES_DAMAGED: u32 = 1 << 5;
/// A throttle past this is above IDLE (an axis at rest is not quite 0).
const ABOVE_IDLE: f32 = 0.02;
/// The F-15s' steering on the emergency handle without the paddle switch, circuit A of the utility system gone: "sluggish"
/// (TO 1F-15E-1 p. 1-22; the share inferred).
const SLUGGISH_STEER: f64 = 0.5;
/// The F-15s' surfaces at the least flow that still holds them move this fast, deg/s (inferred: a stabilator's own rate),
/// slower as the flow goes ([`SixDof::powered`]).
const SURFACE_RATE: f64 = 30.0;
/// A PC system at or under this pressure, psi, has "dropped to 0"; the controls' kick then: this long and this much
/// stabilator, deg (inferred: the TO gives no size).
const PC_DRY_PSI: f32 = 450.0;
const PC_KICK_S: f64 = 0.8;
const PC_KICK_DEG: f64 = 3.0;

/// NED → the game's ENU.
fn enu(v: Vec3) -> Vec3 {
    Vec3::new(v.y, v.x, -v.z)
}

/// ENU → NED.
fn ned(v: Vec3) -> Vec3 {
    Vec3::new(v.y, v.x, -v.z)
}

/// The game's throttle (0…1, military 0.74, maximum 1) → figure 66(b)'s throttle travel (military at 0.77).
pub fn lever_to_travel(throttle: f32) -> f64 {
    let t = throttle.clamp(0.0, 1.0) as f64;
    let mil = MILITARY as f64;
    if t <= mil { t / mil * 0.77 } else { 0.77 + (t - mil) / (1.0 - mil) * 0.23 }
}

/// The speed-brake key while it is held: for how long, s, and whether it went down on the ground.
#[derive(Clone, Copy, Debug)]
struct SpeedBrakeKey {
    held_s: f64,
    on_ground: bool,
}

pub struct SixDof {
    /// The flight data the game loaded for the type (the own section with its REAL row): the envelope for the
    /// autopilot's Vmin and the instruments' figures.
    pub params: Params,
    pub envelope: Envelope,
    pub jet: Jet,
    body: Body,
    engine: Engine,
    anchors: Anchors,
    fcs: Fcs,
    surfaces: Surfaces,
    t: f64,
    controls: Controls,
    /// The fuel tanks ([`Tanks`], lb); the stores, kg.
    tanks: Tanks,
    stores_kg: f64,
    stores_cd: f64,
    /// The stores' lateral moment, kg·m (+ right wing heavier: `stores.rs` `roll_moment`), and the fuel tanks' at
    /// full fuel (`tank_moment`, scaled by `aircraft::tank_share`).
    stores_moment: f64,
    tank_moment: f64,
    /// The stores' right less left drag index ×10⁻⁴ (the original's `stores_asym`).
    stores_cd_asym: f64,
    /// The roll trim, stick units (`aircraft::step_roll_trim`).
    roll_trim: f64,
    /// The pitch trim, stick units (nose up positive).
    pitch_trim: f64,
    /// The first PC system ran dry with both engines out: the kick in the controls still has this long to go, s.
    pc_kick_s: Option<f64>,
    /// The MANUAL PITCH override held (`fcs::Pilot`).
    pub mpo: bool,
    /// The STORES CONFIG switch at CAT III (`fcs::Pilot`).
    pub cat3: bool,
    /// The pilot's SPD BRK switch, the F-16's on the throttle (T.O. 1F-16A-1 p. 1-118: aft is sprung and opens the
    /// speed brakes while held, so they stop where it is let go; forward is a detent and closes them): +1 held aft,
    /// 0 centred, −1 forward. None: a jet flown without the switch (the AI, the tests), whose brake control opens
    /// the speed brake in the air.
    pub sb_switch: Option<i8>,
    /// The opening the SPD BRK switch or the speed-brake key has asked for, deg.
    sb_cmd: f64,
    /// The speed-brake key asked for the speed brakes fully open: they open to the jet's limit.
    sb_full: bool,
    /// The speed-brake key while it is held ([`SixDof::set_speed_brake_key`]).
    sb_key: Option<SpeedBrakeKey>,
    /// The pilot's systems damage flags (bit n = flag n) and whether the jet has two engines, as the original's
    /// (`aircraft::damage_bits`, `aircraft::stick_authority`).
    damage: u32,
    /// The failures a lesson starts ([`Failures`], modern-iaf/docs/training.md §15).
    pub failures: Failures,
    /// The ALT GEAR handle pulled: the gear comes down on its stored air with hydraulic system B lost.
    pub alt_gear: bool,
    twin: bool,
    /// The empty jet, kg (the reference weight less its fuel).
    empty_kg: f64,
    /// Terrain height under the jet (ENU z, m); the gear's height above its contact (for the instruments).
    pub ground_height: f32,
    pub gear_clearance: f32,
    /// The drawn model's tyres below the c.g., m (`set_wheel_height`); None: the jet's own gear figures.
    wheel_height: Option<f64>,
    pub engine_on: bool,
    /// The F-16s' ENG CONT switch at SEC ([`SixDof::engine_sec`]).
    eng_sec: bool,
    /// The ground start ([`SixDof::start_engine`]); a running engine's is [`Sequence::running`].
    start_seq: Sequence,
    /// A twin's second engine (`Jet::engines` 2; modern-iaf/docs/flight-model.md §9.25): `engine`, `engine_on` and
    /// `start_seq` are its first, the right ([`twin::RIGHT`], started first), these its left: its spool, running, its
    /// start (the jet-wide switches its first's, [`Sequence::follow`]). The start engine command starts the left once
    /// the right runs (`auto_left`).
    engine2: Engine,
    pub engine2_on: bool,
    left_seq: Sequence,
    auto_left: bool,
    /// The left after the right on the pilot's throttle step: 1 the JFS goes to the left once the right runs, 2 its
    /// throttle to IDLE at the light-off RPM (inferred: the TO's second start flown for the pilot).
    left_follow: u8,
    /// What the instruments show with the air data failed.
    air_shown: Option<AirShown>,
    /// A twin's throttles apart from the throttle control (right, left): 0 with it (both levers moved together), 1 held
    /// at IDLE, 2 held at mid-range ([`MID_RANGE`]). A held lever rejoins once the control comes to it (the hand
    /// takes both levers again); `last_lever` is the control's last frame.
    lever_stop: [u8; 2],
    last_lever: f32,
    /// The twin's switches and power systems ([`TwinSystems`]), the last step's engines apart and each one's fuel
    /// flow, kg/s.
    pub twin_sys: TwinSystems,
    split: Split,
    ff_split: [f64; 2],
    gear: f32,
    /// Specific force along the body axes, g (from the last step).
    accel_g: Vec3,
    /// World acceleration (ENU), m/s² (from the last step).
    acc: Vec3,
    on_ground: bool,
    crashed: Option<Crash>,
    landings: u32,
    /// Touchdowns that passed the landing limits but sank past the gear's design limit ([`crate::aircraft::hard_landing`]).
    hard_landings: u32,
    thrust_n: f64,
    pub fuel_flow: f32,
    pub unlimited_fuel: bool,
    /// A ground start waits for the terrain height to set the jet on its gear.
    place_on_gear: bool,
    /// The air mass's velocity, world NED (the mission's wind; its gusts added each substep).
    wind: Vec3,
    /// The terrain under the jet is scenery (a roof, a tree top): meeting it is a crash.
    pub ground_obstacle: bool,
    /// The terrain's slope (the normal's vertical share) and terraintype.dat flags (water, runway, rough).
    ground_normal_z: f32,
    ground_flags: Option<u32>,
    /// The Preferences' "no crashes" / "invulnerable": the ground checks pass everything.
    pub no_crashes: bool,
    /// The Preferences' "Easy landing": the landing limits ×2 (the original's rule, [`crate::aircraft::landing_limits`]).
    pub easy_landing: bool,
    /// The player's autopilot flies the landing: the original's limits, as on the original model.
    pub ap_landing: bool,
    /// An autopilot loop flies: its stick is a linear g command ([`SixDof::ap_view`]).
    ap_flying: bool,
    /// The F-16's own autopilot (PITCH / ROLL switches, [`super::autopilot`]), its panel inputs and its last commands
    /// (g increment, roll rate deg/s), added to the stick's in the control laws.
    pub autopilot: F16Autopilot,
    pub ap_panel: ApPanel,
    ap_cmd: (f64, f64),
    /// The gear warning's tone silenced (the F-15C's button).
    tone_silenced: bool,
    /// The gear handle down and the gear not yet locked, s.
    handle_down_s: f64,
    /// While it flies, taken twice a second at the jet's weight and height (m/s): the level speeds of the two αs of
    /// `autopilot::REAL_CIRCUIT` with the flaps and the speed brake as they are ([`ApView::circuit`]), and the real
    /// final's speed ([`ApView::final_speed`]), and the level speed at its α limit ([`SixDof::corner_speed`]).
    ap_speeds: Option<(f32, f32, f32, f32)>,
    /// The AoA the probe gives the gauge, the indexer and the HUD, deg ([`probe_aoa`]).
    aoa_ind: f64,
    /// The trailing-edge flaps, deg down ([`jets::tef_schedule`]): their mean, and how much further down the right one is
    /// (a split flap, deg).
    tef: f64,
    tef_split: f64,
    /// The flaps were blown up past the flap switch's first speed and stay up until the second ([`Jet::flap_switch`]).
    flaps_blown: bool,
    /// The autopilot's taxi pivot: its target heading, rad ([`SixDof::set_pivot`]).
    pivot: Option<f64>,
    /// The toe brakes' travel, 0…1, following the brake switch over [`BRAKE_RAMP_S`].
    brake: f64,
    /// The cockpit's fuel and brake switches ([`SixDof::set_switch`]): the parking brake set, MASTER FUEL at MASTER,
    /// the ENG FEED knob (`ENG_FEED`'s index), the FUEL QTY SEL knob ([`Tanks::gauge`]'s `sel`).
    parking_brake: bool,
    /// Electrical power in the last frame ([`SixDof::holding_brake_step`]).
    powered: bool,
    master_fuel: bool,
    eng_feed: u8,
    fuel_qty_sel: u8,
    /// The load is of category III (`stores.gd` `loading_category`): on a jet with load categories
    /// (`Limits::categories`) its lower departure resistance and its rolling g limit ([`limits`]).
    pub cat3_load: bool,
    /// The limits of the load aboard ([`SixDof::set_load`]).
    load: Option<limits::Load>,
    /// The Preferences' "invulnerable": no limit has any consequence (the crashes are `no_crashes`').
    pub invulnerable: bool,
    /// The structure's worst stress so far ([`Stress::Damage`]: damaged, weaker from then on) and the last step's
    /// load and speed stresses (the counts below take their rise past the limit).
    structure: Stress,
    g_stress: Stress,
    v_stress: Stress,
    /// An F-15's shake past its speed limit ([`limits::overspeed_shake`]).
    shake: f64,
    over_g: u32,
    over_speed: u32,
    /// The gear was down or moving past its speed limit.
    gear_overspeed: bool,
    /// The brakes' heat.
    brakes: Brakes,
    /// The other aircraft's wakes (the player's jet alone is fed them), and their air here at the last step.
    wakes: super::wake::Wakes,
    wake: super::wake::Air,
    /// The F-15's own systems (a jet with an F-15's tank set).
    f15: Option<F15Systems>,
    /// The cabin's air and the oxygen (a jet whose definition has them: [`Jet::ecs`]).
    ecs: Option<Ecs>,
    /// The runways' arresting cables and the hook's catch (the F-15E's hook; `gear.rs` [`Arrest`]).
    pub arrest: Arrest,
}

/// The F-15s' instruments with their air data failed ([`SixDof::air_shown`]).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct AirShown {
    /// The probes' calibrated airspeed and its Mach number (the standby airspeed indicator's too).
    pub cas_kt: f32,
    pub mach: f32,
    /// The air data computer's: the main airspeed, altitude and vertical speed.
    pub main_cas_kt: f32,
    pub main_alt_ft: f32,
    pub vs_fpm: f32,
    /// The computer failed: its values stand still, the displays and the HUD drop theirs.
    pub adc: bool,
    /// The blocked probes' total pressure, Pa; 0 clear.
    probe_pa: f64,
}

/// One engine of a twin as the cockpit reads it ([`SixDof::engines`]).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct EngineView {
    pub rpm: f64,
    pub fuel_flow_pph: f64,
    pub power: f64,
    pub running: bool,
    pub sec: bool,
    pub phase: &'static str,
}

/// What the limits have done so far ([`SixDof::limits`], modern-iaf/docs/flight-model.md §9.20).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct LimitsState {
    /// The structure: 0 sound, 1 past its limit (an inspection), 2 damaged, 3 failed.
    pub structure: u8,
    /// Times past the g limit and past the speed limit (the manual's over-g report and overspeed).
    pub over_g: u32,
    pub over_speed: u32,
    /// The gear was down or moving past its speed limit.
    pub gear_overspeed: bool,
    /// Burst tyres.
    pub tyres_burst: u32,
    /// The braking the brakes' heat leaves, 1…0; each main wheel's brake [left, right]: its energy, million ft-lb, hot,
    /// on fire ([`limits::BrakeHeat`]).
    pub brakes_left: f64,
    pub brake_energy: [f64; 2],
    pub brake_hot: [bool; 2],
    pub wheel_fire: [bool; 2],
    /// The c.g., fraction of the chord, and the aft limit passed.
    pub xcg: f64,
    pub cg_aft: bool,
}

/// A damaged structure's added drag, ΔCD as a drag index × 10⁻⁴ (100: inferred, panels and skin out of shape).
const DAMAGED_DI: f64 = 0.01;

/// The F-16's ENG FEED knob's positions (flight manual figure 1-23; [`Tanks::feed`]): OFF, NORM, AFT, FWD.
pub const ENG_FEED: [&str; 4] = ["OFF", "NORM", "AFT", "FWD"];
/// The F-16's FUEL QTY SEL knob's positions (flight manual figure 1-24; [`Tanks::gauge`]).
pub const FUEL_QTY_SEL: [&str; 6] = ["TEST", "NORM", "RSVR", "INT WING", "EXT WING", "EXT CTR"];

/// The indicated AoA one frame `dt` on from `shown` (deg): toward the flow's `alpha_deg` at `cas_kt` from
/// [`PROBE_MIN_KT`] up, toward 0° below it, through a [`PROBE_TAU`] lag (modern-iaf/docs/cockpit.md §5.4).
pub fn probe_aoa(shown: f64, alpha_deg: f64, cas_kt: f64, dt: f64) -> f64 {
    let target = if cas_kt < PROBE_MIN_KT { 0.0 } else { alpha_deg };
    shown + (target - shown) * (1.0 - (-dt / PROBE_TAU).exp())
}

/// Standard atmosphere at `alt_m`: (ρ, static pressure, speed of sound).
fn atmosphere(alt_m: f64) -> (f64, f64, f64) {
    let a = air(alt_m as f32);
    (a.rho as f64, a.pressure as f64, a.sound as f64)
}

impl SixDof {
    /// The scene frame's origin moved by `d` (east, north, m; rendering.md §11): the body's and the gear's ground
    /// spot and the braked tyres' anchors (NED: north, east) less `d`.
    pub fn rebase_origin(&mut self, d: [f64; 2]) {
        for p in std::iter::once(&mut self.body.pos).chain(self.anchors.0.iter_mut().flatten()) {
            p[0] -= d[1];
            p[1] -= d[0];
        }
        self.jet.gear.ground_at[0] -= d[1];
        self.jet.gear.ground_at[1] -= d[0];
        self.arrest.rebase_origin(d);
        self.wakes.rebase(Vec3::new(d[1], d[0], 0.0));
    }

    /// Another aircraft leaves its wake for this jet to cross ([`super::wake`]), once a frame: `pos`, `vel`, `right` in
    /// the game's frame (ENU).
    pub fn wake_of(&mut self, id: i64, s: super::wake::Source) {
        let s = super::wake::Source { pos: ned(s.pos), vel: ned(s.vel), right: ned(s.right), ..s };
        self.wakes.feed(id, &s, atmosphere(-s.pos.z).0, self.t);
    }

    /// This jet as another's wake's source.
    pub fn wake_source(&self) -> super::wake::Source {
        let b = &self.body;
        super::wake::Source {
            pos: enu(b.pos),
            vel: enu(b.att.rotate(b.vel)),
            right: enu(b.att.rotate(Vec3::new(0.0, 1.0, 0.0))),
            mass_kg: self.mass(),
            g: if self.on_ground { 0.0 } else { -self.accel_g.z },
            span: self.jet.airframe.b,
        }
    }

    /// The wakes' air here ([`super::wake::Air`]).
    pub fn wake(&self) -> super::wake::Air {
        self.wake
    }

    /// Starts `jet` as the original's `Aircraft::start` does (`st`): on the ground with the gear down, brakes on,
    /// throttle 0; in the air at the start's speed, trimmed for level flight.
    pub fn start(params: Params, envelope: Envelope, jet: Jet, st: Start) -> SixDof {
        let fuel_kg = jet.fuel_lb * LB;
        let empty_kg = jet.airframe.mass - fuel_kg;
        let h = (st.velocity.x.hypot(st.velocity.y)).max(0.0);
        let heading = st.heading as f64;
        let pos = ned(st.position);
        let mut s = SixDof {
            params,
            envelope,
            jet,
            body: Body::new(pos, Vec3::ZERO, Quat::from_euler(0.0, 0.0, heading)),
            engine: Engine::default(),
            anchors: Anchors::default(),
            fcs: Fcs::default(),
            surfaces: Surfaces::default(),
            t: 0.0,
            controls: Controls { throttle: 0.0, ..Controls::default() },
            tanks: match jet.tank_set {
                TankSet::F16 => Tanks::new(jet.fuel_lb),
                TankSet::F15e => Tanks::f15e(jet.fuel_lb),
                TankSet::F15c => Tanks::f15c(jet.fuel_lb, jet.cft.filter(|_| jet.cft_on).map_or(0.0, |c| c.fuel_lb)),
            },
            f15: (jet.tank_set != TankSet::F16).then(F15Systems::default),
            ecs: jet.ecs.map(Ecs::new),
            arrest: Arrest::default(),
            stores_kg: 0.0,
            stores_cd: 0.0,
            stores_moment: 0.0,
            tank_moment: 0.0,
            stores_cd_asym: 0.0,
            roll_trim: 0.0,
            pitch_trim: 0.0,
            pc_kick_s: None,
            mpo: false,
            cat3: false,
            sb_switch: None,
            sb_cmd: 0.0,
            sb_full: false,
            sb_key: None,
            damage: 0,
            failures: Failures::default(),
            alt_gear: false,
            twin: false,
            empty_kg,
            ground_height: 0.0,
            gear_clearance: jet.gear.struts[0].pos.z as f32,
            wheel_height: None,
            engine_on: st.engine_on || st.airborne,
            eng_sec: false,
            start_seq: if st.engine_on || st.airborne { Sequence::running() } else { Sequence::default() },
            engine2: Engine::default(),
            engine2_on: st.engine_on || st.airborne,
            left_seq: if st.engine_on || st.airborne { Sequence::running() } else { Sequence::default() },
            auto_left: false,
            left_follow: 0,
            air_shown: None,
            lever_stop: [0; 2],
            last_lever: 0.0,
            twin_sys: TwinSystems::default(),
            split: Split::default(),
            ff_split: [0.0; 2],
            gear: 0.0,
            accel_g: Vec3::new(0.0, 0.0, -1.0),
            acc: Vec3::ZERO,
            on_ground: !st.airborne,
            crashed: None,
            landings: 0,
            hard_landings: 0,
            thrust_n: 0.0,
            fuel_flow: 0.0,
            unlimited_fuel: false,
            place_on_gear: !st.airborne,
            wind: Vec3::ZERO,
            ground_obstacle: false,
            ground_normal_z: 1.0,
            ground_flags: None,
            no_crashes: false,
            easy_landing: false,
            ap_landing: false,
            ap_flying: false,
            autopilot: F16Autopilot::default(),
            ap_panel: ApPanel::default(),
            ap_cmd: (0.0, 0.0),
            tone_silenced: false,
            handle_down_s: 0.0,
            ap_speeds: None,
            aoa_ind: 0.0,
            tef: if st.airborne { 0.0 } else { jet.tef_deg },
            tef_split: 0.0,
            flaps_blown: false,
            pivot: None,
            brake: if st.airborne { 0.0 } else { 1.0 },
            parking_brake: false,
            powered: false,
            master_fuel: true,
            eng_feed: 1,
            fuel_qty_sel: 1,
            cat3_load: false,
            load: None,
            invulnerable: false,
            structure: Stress::None,
            g_stress: Stress::None,
            v_stress: Stress::None,
            shake: 0.0,
            over_g: 0,
            over_speed: 0,
            gear_overspeed: false,
            brakes: Brakes::default(),
            wakes: Default::default(),
            wake: Default::default(),
        };
        s.autopilot.f15c = jet.tank_set != TankSet::F16 && !jet.f15e_systems;
        s.fcs = Fcs::new(jet.g_limits, jet.roll.map(|r| (r, jet.airframe.b)))
            .with_alpha_max(jet.alpha_max)
            .with_high_alpha(jet.high_alpha);
        if st.airborne {
            s.controls = Controls { throttle: MILITARY, gear_down: false, ..Controls::default() };
            s.gear = GEAR_UP;
            s.trim_level(h.max(60.0), st.roll as f64, heading);
            s.aoa_ind = s.body.alpha().to_degrees();
        } else {
            // The Ra'am's flap switch down; the F-16's ALT FLAPS at NORM, its flaps on the gear handle.
            let flaps = if s.jet.flap_switch.is_some() { 1.0 } else { 0.0 };
            s.controls = Controls { throttle: 0.0, gear_down: true, brakes: true, flaps, ..Controls::default() };
            // A cold jet: the shelter's ground power unit plugged in, its power off the line until EXT PWR at RESET (the
            // TO's "AS REQUIRED", p. 2-6); the interior check sets the GEN and JFS switches ON.
            if s.twin_split() && !st.engine_on {
                s.start_seq.set_buses(false);
                s.twin_sys.ext_connected = true;
                s.twin_sys.gens = [false; 2];
                s.twin_sys.jfs_switch = false;
                if let Some(r) = s.f15.as_mut() {
                    r.seat_armed = false;
                }
            }
        }
        s
    }

    /// The airframe at the flight's mass: the jet's, scaled by mass (fuel and stores at the c.g., inferred), with the
    /// rotors' momentum.
    fn airframe(&self) -> super::body::Airframe {
        let mut a = if self.twin_split() {
            self.jet.airframe_split(&[self.engine, self.engine2])
        } else {
            self.jet.airframe(&self.engine)
        };
        let k = self.mass() / a.mass;
        (a.mass, a.ix, a.iy, a.iz, a.ixz) = (a.mass * k, a.ix * k, a.iy * k, a.iz * k, a.ixz * k);
        a
    }

    pub fn mass(&self) -> f64 {
        self.empty_kg + self.fuel_kg() + self.stores_kg
    }

    /// Level flight at `v` (m/s) here, wings banked `roll` (rad, the start's), heading `heading`: α and the
    /// stabilator from the 1 g force and moment balance, the engine's power from the x force (a few Newton steps;
    /// the control system then holds it).
    fn trim_level(&mut self, v: f64, roll: f64, heading: f64) {
        let alt = -self.body.pos.z;
        let (_, ps, sound) = atmosphere(alt);
        let af = self.airframe();
        let t = level_trim(&self.jet, &af, alt, v, self.stores_cd);
        let ar = t.alpha.to_radians();
        self.body.att = Quat::from_euler(roll, ar, heading);
        self.body.vel = Vec3::new(v * ar.cos(), 0.0, v * ar.sin());
        // The engine's power whose thrust balances the drag.
        let (mut lo, mut hi) = (0.0, 100.0);
        for _ in 0..40 {
            let mid = 0.5 * (lo + hi);
            let thrust = Engine { power: mid }.thrust(&self.jet.engine, v / sound, alt) * self.jet.engines as f64;
            if thrust < t.thrust_needed { lo = mid } else { hi = mid }
        }
        self.engine.power = 0.5 * (lo + hi);
        self.engine2 = self.engine;
        self.controls.throttle = travel_to_lever(super::engine::travel_for(self.engine.power));
        self.fcs.settle(t.alpha, t.dh, t.qbar, ps);
    }

    pub fn controls(&self) -> Controls {
        self.controls
    }

    pub fn set_controls(&mut self, c: Controls) {
        self.controls = c;
    }

    /// The keyboard's speed-brake key pressed or let go (ours; docs: modern-iaf/docs/flight-model.md "The SPD BRK
    /// switch"). In the air each press opens the speed brakes fully or closes them, at the press. On the ground it
    /// brakes the wheels while it is held and leaves the speed brakes alone; let go within [`SB_TAP_S`] it works them.
    pub fn set_speed_brake_key(&mut self, down: bool) {
        match (self.sb_key, down) {
            (None, true) => {
                self.sb_key = Some(SpeedBrakeKey { held_s: 0.0, on_ground: self.on_ground });
                if !self.on_ground {
                    self.toggle_speed_brake();
                }
            }
            (Some(key), false) => {
                self.sb_key = None;
                if key.on_ground && key.held_s <= SB_TAP_S {
                    self.toggle_speed_brake();
                }
            }
            _ => {}
        }
    }

    /// Closes the speed brakes if they are open or opening, else opens them fully; the switch leaves its forward detent.
    fn toggle_speed_brake(&mut self) {
        self.sb_switch = Some(0);
        if self.damage & BRAKES_DAMAGED == 0 {
            self.sb_full = !self.sb_full && self.sb_cmd <= 0.0;
            if !self.sb_full {
                self.sb_cmd = 0.0;
            }
        }
    }

    /// The stick as the flight model holds it.
    pub fn stick(&self) -> (f32, f32) {
        (self.controls.stick_x, self.controls.stick_y)
    }

    /// The drawn model's wheels: their tyres' bottoms `metres` below the c.g. (the model's `height` helper). The gear
    /// stands there at the flight's weight on level ground (`gear.rs` `Gear::set_static_height`), so the tyres drawn
    /// touch the ground as the struts carry the jet.
    /// Set again each frame at the flight's weight (fuel burnt, stores gone), so the tyres stay on the ground.
    pub fn set_wheel_height(&mut self, metres: f32) {
        if metres > 0.0 {
            self.wheel_height = Some(metres as f64);
            self.jet.gear.set_static_height(metres as f64, self.mass() * G);
            self.gear_clearance = metres;
        }
    }

    /// The ground's slope under the jet (ENU): its height's rise per metre east and per metre north. Each wheel then
    /// meets the ground under itself (`gear.rs` `Gear::ground_slope`).
    pub fn set_ground_slope(&mut self, east: f32, north: f32) {
        self.jet.gear.ground_slope = [-north as f64, -east as f64];
    }

    /// The terrain height under the jet where it is now (ENU z; `gear.rs` `Gear::ground_at`). The first one after a
    /// ground start sets the jet on its gear, the struts at their static sag.
    pub fn set_ground_height(&mut self, h: f32) {
        self.ground_height = h;
        self.jet.gear.ground_at = [self.body.pos.x, self.body.pos.y];
        if self.place_on_gear && h > -1.0e8 {
            self.place_on_gear = false;
            // At the drawn wheels' height once the game gave it, else the struts' extended length less the sag.
            let up = self.wheel_height.unwrap_or(self.jet.gear.struts[0].pos.z - 0.15);
            self.body.pos.z = -(h as f64 + up);
        }
    }

    /// The engine on or off at once (the original's meaning: any throttle command starts it, the ejection stops it),
    /// the electrical power unchanged. Modern IAF's start goes through [`SixDof::start_engine`] instead.
    pub fn set_engine_on(&mut self, on: bool) {
        // An empty tank starts nothing (the throttle keys would light it again every press).
        if on && self.fuel_feeds() {
            self.failures.em.start.clear();
            self.arm_seat();
            self.engine_on = true;
            self.start_seq = Sequence::running_from(&self.start_seq);
            self.engine2_on = true;
            self.left_seq = Sequence::running();
            (self.twin_sys.gens, self.twin_sys.jfs_switch) = ([true; 2], true);
        } else {
            self.engine_off();
        }
    }

    /// The seat's safety lever to ARMED, as the commands that skip the checklist leave it.
    fn arm_seat(&mut self) {
        if let Some(r) = self.f15.as_mut() {
            r.seat_armed = true;
        }
    }

    /// The "start engine" command: a cold engine runs its jet's start sequence ([`super::start`]); it runs (gives
    /// thrust) once the sequence reaches idle.
    pub fn start_engine(&mut self) {
        // The command flies the whole checklist: the fuel to the engine first.
        self.master_fuel = true;
        self.eng_feed = self.eng_feed.max(1);
        self.arm_seat();
        self.failures.em.start.clear(); // it starts healthy engines
        if self.twin_split() {
            self.twin_sys.master = [true; 2];
            self.twin_sys.gens = [true; 2];
            self.twin_sys.jfs_switch = true;
            self.auto_left = !self.engine2_on;
        }
        if !self.engine_on {
            if self.start_seq.phase == Phase::Running {
                self.start_seq.shutdown(); // stopped since its last start: from the beginning
            }
            self.start_seq.begin(&self.jet.start);
            self.ipp_cut(false);
        }
    }

    /// The jet is a twin whose engines run apart ([`twin`]): two engines with their thrust lines apart
    /// ([`Jet::engine_y`], the Ra'am's). The AI twins (MiG-29A, Yak-130, G550) keep one engine model.
    pub fn twin_split(&self) -> bool {
        self.jet.engines == 2 && self.jet.engine_y > 0.0
    }

    /// One twin engine's step: "cutoff" (its throttle to OFF), "starter" (the JFS coupled to it: its master ON, the
    /// JFS not on the other engine), "engine" (its throttle to IDLE). `i`: [`RIGHT`], [`LEFT`].
    fn engine_step(&mut self, i: usize, step: &str) -> Result<(), &'static str> {
        let rpm = self.engine_rpm(i);
        // A start gone wrong: the throttle to OFF, the JFS goes on turning the engine ([`super::start_faults`]).
        if step == "cutoff" && self.failures.em.start.motors(i) && self.twin_sys.jfs_run {
            let seq = if i == RIGHT { &mut self.start_seq } else { &mut self.left_seq };
            if matches!(seq.phase, Phase::LightOff | Phase::Accel) {
                seq.motor(rpm);
                return Ok(());
            }
        }
        if step == "starter" {
            return self.jfs_handle(i);
        }
        let spec = self.jet.start;
        if i == LEFT {
            self.left_seq.follow(&self.start_seq);
        }
        let seq = if i == RIGHT { &mut self.start_seq } else { &mut self.left_seq };
        match step {
            "cutoff" => {
                if i == RIGHT {
                    self.engine_on = false
                } else {
                    self.engine2_on = false
                }
                seq.cut_off(rpm)
            }
            _ => seq.press(&spec, step),
        }
    }

    /// The JFS handle for engine `i`: the JFS starts on one of its accumulators unless it runs, and turns the engine
    /// ([`super::start_faults`]: or it does not).
    fn jfs_handle(&mut self, i: usize) -> Result<(), &'static str> {
        let (spec, running) = (self.jet.start, self.twin_sys.jfs_run);
        let (seq, other) =
            if i == RIGHT { (&mut self.start_seq, &self.left_seq) } else { (&mut self.left_seq, &self.start_seq) };
        if !self.twin_sys.master[i] {
            return Err("eng_master");
        } else if self.twin_sys.fire_push[i] {
            return Err("fire_push");
        } else if !self.twin_sys.jfs_switch {
            return Err("jfs_switch");
        } else if other.cranking() {
            return Err("jfs_busy");
        }
        let was = *seq;
        seq.press(&spec, "starter")?;
        let Some(p) = self.jet.emergencies else { return Ok(()) };
        if !running && self.f15.as_mut().is_some_and(|r| !r.brakes.jfs_start(&p.brakes)) {
            *seq = was;
            return Err("jfs_accumulator");
        }
        let pull = self.failures.em.start.pull(&p.start, i, running, self.on_ground);
        if pull != Pull::Turns {
            *seq = was;
        }
        self.twin_sys.jfs_run = pull != Pull::NoStart;
        Ok(())
    }

    /// A twin's frame before the sequences step: the masters and the fire push-lights cut the fuel of their engines (and decouple the JFS), the
    /// power and hydraulic systems ([`TwinSystems::step`]), the first engine's displays kept by the other generator or
    /// external power.
    fn twin_step(&mut self) {
        for i in [RIGHT, LEFT] {
            if !self.twin_sys.master[i] || self.twin_sys.fire_push[i] {
                let rpm = self.engine_rpm(i);
                let (seq, on) = if i == RIGHT {
                    (&mut self.start_seq, &mut self.engine_on)
                } else {
                    (&mut self.left_seq, &mut self.engine2_on)
                };
                if seq.cranking() {
                    seq.release("starter");
                }
                if seq.flame_out(rpm) {
                    *on = false;
                }
            }
        }
        let b = self.body;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..b });
        let (rho, _, _) = atmosphere(-b.pos.z);
        // An engine in afterburner with the other's thrust lost (stopped, or its afterburner out: damaged or in SEC).
        let bits = crate::aircraft::damage_bits(self.damage, true);
        let lost = |i: usize| {
            let on = if i == RIGHT { self.engine_on } else { self.engine2_on };
            let ab = if i == RIGHT { 0x100 } else { 0x80 };
            !on || bits & ab != 0
                || self.twin_sys.sec(i)
                || self.failures.em.no_thrust(i)
                || i == RIGHT && self.failures.ab_out()
        };
        let thrust_loss = self.jet.f15e_systems
            && ((self.engine.power > 50.0 && lost(LEFT)) || (self.engine2.power > 50.0 && lost(RIGHT)));
        let jfs = self.start_seq.cranking() || self.left_seq.cranking();
        self.twin_sys.step(&twin::Inputs {
            t: self.t,
            on_ground: self.on_ground,
            rpm: [self.rpm() as f64, self.rpm2() as f64],
            generator_rpm: self.jet.start.generator_rpm,
            // The F-16's main generator is the twin's left, its standby the right (`Failure::GenMain` the left alone).
            gens_failed: {
                let g = self.failures.gens_ok();
                [!g[1], !g[0] || self.gearbox_burnt()]
            },
            emer_auto_failed: !self.failures.epu_auto(),
            pump_failed: self.failures.em.pumps()[..2].contains(&true),
            emer_pump_failed: self.failures.em.pumps()[2],
            jfs,
            qbar: 0.5 * rho * flow.v * flow.v,
            thrust_loss,
            hyd_damaged: self.damage & (1 << 18) != 0,
            hyd_ok: {
                let h = self.failures.hyd_ok();
                [h[0] && !self.gearbox_burnt(), h[1]]
            },
            rls_off: self.failures.rls_off(),
        });
        let p = self.twin_sys.power;
        self.start_seq.set_buses(p.essential);
        self.start_seq.centreline = self.tanks.ctr_cap > 0.0;
        // The first engine's generator: its switch; the other's or external power keeps the displays, and in the air
        // the emergency generator (TO p. 3-23: the front MPCD; here the sim's one display power, as the F-16's EPU).
        // On the ground it powers only the engine monitor display (TO p. 3-2A).
        self.start_seq.gens_failed |= !self.twin_sys.gens[RIGHT];
        self.start_seq.other_power = p.gen_on[LEFT] || p.ext_displays || (p.emer_gen && !self.on_ground);
    }

    /// The left gearbox burnt by its fire: its generator and PC1's pump lost ([`super::emergencies::Fire`]).
    fn gearbox_burnt(&self) -> bool {
        self.jet.emergencies.is_some_and(|p| self.failures.em.gearbox_burnt(p))
    }

    /// The engines' compressors over a frame of `dt` s, and the engine a stall destroyed stopped: each by its own
    /// throttle, the jet's own flight disturbing them only by hand (an autopilot loop's limiter keeps out of it).
    fn stall_step(&mut self, dt: f64) {
        let Some(p) = self.jet.engine_stall else { return };
        let b = &self.body;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..*b });
        let free = !self.on_ground && !self.ap_flying && !self.invulnerable;
        let disturbed = free && p.departed.disturbs(flow.alpha, flow.beta, (flow.p.to_degrees(), flow.r.to_degrees()));
        let alt_ft = -b.pos.z / super::FT;
        let twin = self.twin_split();
        for k in if twin { vec![RIGHT, LEFT] } else { vec![RIGHT] } {
            let (seq, running) =
                if k == RIGHT { (&self.start_seq, self.engine_on) } else { (&self.left_seq, self.engine2_on) };
            let lever = (if twin { self.lever(k) } else { self.controls.throttle }) as f64;
            let i = super::emergencies::Flow { lever, running, fuel_on: seq.fuel_on(), disturbed, alt_ft };
            self.failures.em.surge_step(p, &i, k, dt);
            // A twin's dead engines are stopped with its other emergencies' ([`SixDof::emergency_step`]).
            if !twin && self.failures.em.dead(k) && self.start_seq.flame_out(self.rpm() as f64) {
                self.engine_on = false;
            }
        }
    }

    /// The F-15s' emergencies over a frame of `dt` s ([`super::emergencies`]): each engine by its own throttle.
    fn emergency_step(&mut self, dt: f64, cas_kt: f64) {
        let Some(p) = self.jet.emergencies else { return };
        let t = &self.twin_sys;
        let bleed = self.ecs.map_or([false; 2], |e| e.source()); // left, right
        let i = super::emergencies::Inputs {
            on_ground: self.on_ground,
            cas_kt,
            mach: self.mach_now(),
            ramp_emerg: t.ramp_emerg,
            alt_ft: -self.body.pos.z / super::FT,
            g: -self.accel_g.z,
            lever: [0, 1].map(|k| self.lever(k) as f64),
            fuel_on: [self.start_seq.fuel_on(), self.left_seq.fuel_on()],
            running: [self.engine_on, self.engine2_on],
            rpm: [RIGHT, LEFT].map(|k| self.engine_rpm(k)),
            gen_l: t.gens[LEFT],
            amad_push: t.amad_push,
            discharge: t.discharge,
            eng_push: t.fire_push,
            bleed_from: [bleed[1], bleed[0]],
            ram_air: self.ecs.is_some_and(|e| e.ram_air()),
            gear_down: self.controls.gear_down || self.alt_gear,
            gear_up: self.gear >= GEAR_UP,
            alt_gear: self.alt_gear,
        };
        // The lesson's engine fire is the right engine's: its push-light in and the extinguisher discharged, its one
        // bottle still full.
        if t.discharge && t.fire_push[RIGHT] && self.failures.em.bottle() {
            self.failures.put_out();
        }
        // The AMAD's extinguisher shuts the JFS down (TO 1F-15E-1 p. 3-2A).
        let jfs_off = t.discharge && t.amad_push && t.jfs_run && self.failures.em.bottle();
        self.failures.em.step(p, &i, dt);
        let e = [&self.start_seq, &self.left_seq].map(|s| (s.phase, s.fuel_on()));
        let e = [RIGHT, LEFT].map(|k| start_faults::Engine { phase: e[k].0, fuel_on: e[k].1, master: t.master[k] });
        let start = &mut self.failures.em.start;
        start.step(&p.start, e, t.jfs_run, self.on_ground, dt);
        for (k, seq) in [(RIGHT, &mut self.start_seq), (LEFT, &mut self.left_seq)] {
            (seq.no_light, seq.hang_rpm) = (start.no_light(k), start.hang_rpm(&p.start, k));
        }
        for k in [RIGHT, LEFT] {
            if self.failures.em.take_flamed(k) || self.failures.em.dead(k) {
                let rpm = self.engine_rpm(k);
                let (seq, on) = if k == RIGHT {
                    (&mut self.start_seq, &mut self.engine_on)
                } else {
                    (&mut self.left_seq, &mut self.engine2_on)
                };
                if seq.flame_out(rpm) {
                    *on = false;
                }
            }
        }
        self.jet.gear.up = self.failures.em.leg_up();
        if let Some(r) = self.f15.as_mut() {
            r.brakes.failed = self.failures.em.anti_skid;
            r.fuel.tank1_failed = self.failures.em.tank1;
        }
        if jfs_off {
            self.set_jfs_switch(false);
        }
    }

    /// A twin's throttle `i` as it stands: with the control, or held apart ([`SixDof::lever_stop`]).
    fn lever(&self, i: usize) -> f32 {
        match self.lever_stop[i] {
            0 => self.controls.throttle,
            1 => 0.0,
            _ => MID_RANGE,
        }
    }

    /// The central computer is out: failed, or the ground power panel's CC switch at OFF.
    pub fn cc_failed(&self) -> bool {
        self.failures.em.cc_failed() || self.twin_sys.get("gnd_pwr_cc") == Some(2)
    }

    /// What the F-15s' instruments show with their air data failed ([`Failure::AirData`]); None: the true values.
    pub fn air_shown(&self) -> Option<AirShown> {
        self.air_shown
    }

    /// The failed air data over a frame: the air data computer's instruments stop where they stood; blocked probes keep
    /// the pressure they had, so the airspeed grows with the height at a constant speed (inferred: no page gives it).
    fn air_data_step(&mut self) {
        let em = &self.failures.em;
        if !em.adc && !em.pitot {
            return;
        }
        let b = &self.body;
        let v = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..*b }).v as f32;
        let alt_m = -b.pos.z as f32;
        let static_pa = crate::atmosphere::air(alt_m).pressure as f64;
        let was = self.air_shown.unwrap_or_default();
        let (mut now, mut qc) = (was, crate::atmosphere::impact_pressure(v, alt_m));
        if em.pitot {
            now.probe_pa = if was.probe_pa > 0.0 { was.probe_pa } else { static_pa + qc };
            qc = (now.probe_pa - static_pa).max(0.0);
        }
        now.cas_kt = crate::atmosphere::cas_of(qc) * 1.943844;
        now.mach = (5.0 * ((qc / static_pa + 1.0).powf(2.0 / 7.0) - 1.0)).sqrt() as f32;
        if !em.adc || !was.adc {
            now.main_cas_kt = now.cas_kt;
            now.main_alt_ft = (alt_m as f64 / super::FT) as f32;
            now.vs_fpm = (-b.att.rotate(b.vel).z * 196.850_393_7) as f32;
        }
        now.adc = em.adc;
        self.air_shown = Some(now);
    }

    /// The single engine in its secondary mode (the F-16s' ENG CONT at SEC, T.O. GR1F-16CJ-1 pp. 1-37, 1-42, 1-51): no
    /// afterburner, [`Jet::sec_thrust`] of military, the nozzle closed, the SEC caution light on. A twin's engines have
    /// [`TwinSystems::sec`].
    pub fn engine_sec(&self) -> bool {
        self.eng_sec
    }

    /// The jet has the ENG CONT switch: one engine with a secondary mode.
    fn has_eng_cont(&self) -> bool {
        self.jet.engines == 1 && self.jet.sec_thrust < 1.0
    }

    /// Engine `i`'s oil pressure, psi, from the one its RPM gives (`nozzle_and_oil`).
    pub fn oil_psi(&self, i: usize, psi: f32) -> f32 {
        self.jet.emergencies.map_or(psi, |p| self.failures.em.oil_psi(p, i, psi as f64) as f32)
    }

    /// The turbine temperature an emergency drives engine `i` to, °C; None: its own.
    pub fn forced_ftit_c(&self, i: usize) -> Option<f32> {
        self.failures.em.ftit_c(self.jet.engine_stall?, self.jet.emergencies, i).map(|c| c as f32)
    }

    /// A running engine's RPM from the one its power gives: a stagnated compressor's falls.
    fn surged_rpm(&self, i: usize, rpm: f64) -> f32 {
        self.jet.engine_stall.map_or(rpm, |p| self.failures.em.rpm(p, i, rpm)) as f32
    }

    /// The left engine's RPM, %, as [`SixDof::rpm`]'s (a twin's).
    fn rpm2(&self) -> f32 {
        if self.engine2_on {
            self.surged_rpm(LEFT, 60.0 + 40.0 * (self.engine2.power / 50.0).min(1.0))
        } else if self.left_seq.phase == Phase::Running {
            0.0
        } else {
            self.left_seq.rpm as f32
        }
    }

    /// A twin's engines, left then right (modern-iaf/docs/flight-model.md §9.25): RPM %, fuel flow lb/h, the power
    /// (0 idle, 50 military, 100 maximum), running, in SEC, the start's phase. Empty for a single-engine jet.
    pub fn engines(&self) -> Vec<EngineView> {
        if !self.twin_split() {
            return Vec::new();
        }
        [LEFT, RIGHT]
            .map(|i| {
                let (e, on, seq) = if i == RIGHT {
                    (self.engine, self.engine_on, &self.start_seq)
                } else {
                    (self.engine2, self.engine2_on, &self.left_seq)
                };
                EngineView {
                    rpm: self.engine_rpm(i),
                    fuel_flow_pph: self.ff_split[i] * 3600.0 / LB,
                    power: if on { e.power } else { 0.0 },
                    running: on,
                    sec: self.twin_sys.sec(i),
                    phase: seq.phase.name(),
                }
            })
            .to_vec()
    }

    /// Engine `i`'s RPM, % ([`RIGHT`] the first engine's).
    fn engine_rpm(&self, i: usize) -> f64 {
        if i == RIGHT { self.rpm() as f64 } else { self.rpm2() as f64 }
    }

    /// One start-up checklist step by its key ([`Sequence::press`]). "cutoff": the
    /// throttle to OFF, the fuel cut ([`Sequence::cut_off`]): the engine stops giving thrust and winds down.
    pub fn start_step(&mut self, step: &str) -> Result<(), &'static str> {
        if self.twin_split() {
            // The jet has no main power switch: the step is its GEN switches, both ON.
            if step == "main_power" {
                if self.twin_sys.gens == [false; 2] {
                    self.set_gens([true; 2]);
                }
                return Ok(());
            }
            // The throttle keys move both throttles; "_r" / "_l" one (the starter's: that engine's finger lift).
            let (base, one) = match step.rsplit_once('_') {
                Some((b, "r")) if b != "main_power" => (b, Some(RIGHT)),
                Some((b, "l")) => (b, Some(LEFT)),
                _ => (step, None),
            };
            if base == "engine" && !self.fuel_feeds() {
                return Err("no_fuel");
            }
            match (base, one) {
                (_, Some(i)) => return self.engine_step(i, base),
                ("cutoff", None) => {
                    let l = self.engine_step(LEFT, "cutoff");
                    return self.engine_step(RIGHT, "cutoff").and(l);
                }
                // The throttles to IDLE light the engine the JFS turns (the left once the right runs), else a
                // windmilling one; the other stays at OFF.
                ("engine", None) => {
                    let i = if self.left_seq.cranking()
                        || (!self.start_seq.cranking() && self.start_seq.phase == Phase::Running)
                    {
                        LEFT
                    } else {
                        RIGHT
                    };
                    let on_jfs = self.start_seq.cranking();
                    let r = self.engine_step(i, "engine");
                    // The right lit on the JFS: the left follows by itself once the right runs, the TO's second start
                    // flown for the pilot (as the Start engine command's; inferred: the sim's one throttle step).
                    if i == RIGHT
                        && r.is_ok()
                        && on_jfs
                        && !self.engine2_on
                        && self.twin_sys.master[LEFT]
                        && !self.twin_sys.fire_push[LEFT]
                    {
                        self.left_follow = 1;
                    }
                    return r;
                }
                // The JFS handle: the right engine, once it runs the left (the TO's order, p. 2-7).
                ("starter", None) => {
                    let i = if self.engine_on && !self.start_seq.cranking() { LEFT } else { RIGHT };
                    return self.engine_step(i, "starter");
                }
                _ => {}
            }
        }
        if step == "cutoff" {
            let rpm = self.rpm() as f64;
            self.engine_on = false;
            return self.start_seq.cut_off(rpm);
        }
        if step == "engine" && !self.fuel_feeds() {
            return Err("no_fuel"); // MASTER FUEL or ENG FEED off, or an empty tank: nothing to light
        }
        let r = self.start_seq.press(&self.jet.start, step);
        if step == "starter" && r != Err("no_power") {
            self.ipp_cut(false);
        }
        r
    }

    /// The GEN switches set; one going from OFF to ON resets its generator ([`failures::Failures::cycle_gen`]).
    fn set_gens(&mut self, gens: [bool; 2]) {
        for (i, on) in gens.into_iter().enumerate() {
            if on && !self.twin_sys.gens[i] {
                self.failures.cycle_gen(1 - i); // its order: the left first
            }
        }
        self.twin_sys.gens = gens;
    }

    /// The JFS switch: OFF shuts the JFS down, an engine it was turning winds down.
    fn set_jfs_switch(&mut self, on: bool) {
        self.twin_sys.jfs_switch = on;
        if !on {
            self.failures.em.start.jfs_off();
            self.auto_left = false;
            for seq in [&mut self.start_seq, &mut self.left_seq] {
                if seq.cranking() {
                    seq.release("starter");
                }
            }
        }
    }

    /// The F-35I's IPP, whose air the cockpit breathes, switched off (its switch or EMER OFF) or on again.
    fn ipp_cut(&mut self, cut: bool) {
        if let Some(e) = self.ecs.as_mut().filter(|_| self.jet.start.starter_emergency) {
            e.ipp_cut = cut;
        }
    }

    /// A checklist switch set: `want` 1 on ([`SixDof::start_step`]), -1 off, 0 the other way from its position
    /// ([`Sequence::on`]); the INS knob turns a position ([`Sequence::turn_ins`]). Off is [`Sequence::release`]; the
    /// engine's ("engine": the F-16's throttle, the F-35I's ENG switch) is the fuel cut, "cutoff".
    pub fn start_switch(&mut self, step: &str, want: i8) -> Result<(), &'static str> {
        if step == "ins" {
            return self.start_seq.turn_ins(&self.jet.start, want); // the knob's six positions
        }
        if step == "canopy" {
            self.start_seq.canopy_set(want); // the lever, the key's whole sequence (`want` 0)
            return Ok(());
        }
        // The F-15's JFS and generators: `want` 1 the handle (the switch as it is), 0 the key (the switch ON and the
        // handle; the switch OFF while the JFS turns an engine or both run), -1 the switch OFF.
        if self.twin_split() {
            let turning = self.start_seq.cranking() || self.left_seq.cranking();
            match (step, want) {
                // The JFS did not start: its switch to OFF first.
                ("starter", 0) if self.twin_sys.jfs_switch && self.failures.em.start.no_start() => {
                    self.set_jfs_switch(false);
                    return Ok(());
                }
                ("starter", 0) if !turning && !(self.engine_on && self.engine2_on && self.twin_sys.jfs_run) => {
                    self.set_jfs_switch(true);
                    return self.start_step(step);
                }
                ("starter", ..=0) => {
                    self.set_jfs_switch(false);
                    return Ok(());
                }
                ("main_power", w) if w < 0 || (w == 0 && self.start_on(step)) => {
                    self.set_gens([false; 2]);
                    return Ok(());
                }
                _ => {}
            }
        }
        if want > 0 || (want == 0 && !self.start_on(step)) {
            return self.start_step(step);
        }
        if step == "engine" {
            return self.start_step("cutoff");
        }
        if step == "starter" {
            self.ipp_cut(true);
        }
        self.start_seq.release(step);
        Ok(())
    }

    /// The position of checklist step `step`'s switch ([`Sequence::on`]; an IPP switched off is off with the engine lit).
    pub fn start_on(&self, step: &str) -> bool {
        if self.twin_split() && step == "main_power" {
            return self.twin_sys.gens != [false; 2]; // the F-15's: a GEN switch ON
        }
        if self.twin_split() && step == "starter" && self.twin_sys.jfs_run {
            return true;
        }
        self.start_seq.on(step) && !(step == "starter" && self.ecs.is_some_and(|e| e.ipp_cut))
    }

    /// The position of a switch of three positions ([`Sequence::position`]: MAIN PWR, the JFS, RDR ALT).
    pub fn start_position(&self, step: &str) -> i8 {
        match step {
            "main_power" if self.twin_split() => return 2 * i8::from(self.start_on(step)),
            "starter" if self.twin_split() => return i8::from(self.twin_sys.jfs_switch),
            _ => {}
        }
        self.start_seq.position(step)
    }

    /// The INS knob's position ([`Sequence::ins_knob`]: 0 OFF .. 5 ATT, `start::INS_KNOB`).
    pub fn ins_knob(&self) -> u8 {
        self.start_seq.ins_knob()
    }

    /// The INS alignment: seconds run, its length, done ([`Sequence::ins_status`]).
    pub fn ins_status(&self) -> (f64, f64, bool) {
        self.start_seq.ins_status(&self.jet.start)
    }

    /// The F-15E's INS: (on HOLD, a GC alignment, navigating degraded) ([`Sequence::ins_mode`]).
    pub fn ins_mode(&self) -> (bool, bool, bool) {
        self.start_seq.ins_mode(&self.jet.start)
    }

    /// A new present position entered on the UFC: the F-15E's INS starts a GC alignment again in an alignment mode on
    /// the ground ([`Sequence::ins_new_pp`]); true when it did.
    pub fn ins_new_pp(&mut self) -> bool {
        self.start_seq.ins_new_pp(&self.jet.start)
    }

    /// The RPM the throttle goes to idle at in the start, % (its [`StartSpec::lightoff_rpm`]).
    pub fn lightoff_rpm(&self) -> f64 {
        self.jet.start.lightoff_rpm
    }

    /// The F-16's EPU runs (its cockpit's EPU switch and hydrazine, each frame): in the air it holds the displays'
    /// power with the generators off line ([`Sequence::epu`]).
    pub fn set_epu(&mut self, run: bool) {
        self.start_seq.epu = run;
    }

    /// The electrical power: 0 none, 1 the battery, 2 the displays up ([`Sequence::power`]).
    pub fn power(&self) -> u8 {
        let p = self.start_seq.power(&self.jet.start);
        if self.failures.em.avionics_off { p.min(1) } else { p }
    }

    /// System `name` up (the F-16's per-system power switches, [`Sequence::system`]).
    pub fn system(&self, name: &str) -> bool {
        self.start_seq.system(&self.jet.start, name)
    }

    /// The avionics up ([`Sequence::avionics`]).
    pub fn avionics(&self) -> bool {
        self.start_seq.avionics(&self.jet.start)
    }

    /// The start sequence and its switches ([`Sequence`]: the canopy's controls and travel).
    pub fn sequence(&self) -> &Sequence {
        &self.start_seq
    }

    pub fn sequence_mut(&mut self) -> &mut Sequence {
        &mut self.start_seq
    }

    /// The start sequence's step ("off", "starter", "crank", "light-off", "accel", "running").
    pub fn start_phase(&self) -> &'static str {
        self.start_seq.phase.name()
    }

    /// Motion 0x18, as `Aircraft::set_fuel`: the fuel and its maximum := `kg` (the tank jettison). External capacity
    /// left above the internal tanks stays the centreline tank's first, up to its own.
    pub fn set_fuel(&mut self, kg: f32) {
        if kg >= 0.0 {
            let lb = kg as f64 / LB;
            let ext = lb - self.tanks.internal();
            self.tanks.set(ext, self.tanks.ctr_cap, lb);
        }
    }

    /// Ours: external tanks leave with their fuel (`Tanks::jettison`), `ext_kg` of capacity staying.
    pub fn jettison_tanks(&mut self, ext_kg: f32, centre_kg: f32) {
        self.tanks.jettison(ext_kg.max(0.0) as f64 / LB, centre_kg.max(0.0) as f64 / LB);
    }

    /// Ours (Modern IAF's air refuelling): `kg` more fuel, the tanks filled from the engine out up to their capacity
    /// (the capacity kept, unlike [`Self::set_fuel`]).
    pub fn add_fuel(&mut self, kg: f32) {
        if let Some(r) = &self.f15 {
            self.tanks.refuel_f15(kg.max(0.0) as f64 / LB, &r.fuel);
            return;
        }
        self.tanks.fill(self.tanks.total() + kg.max(0.0) as f64 / LB);
    }

    /// Ours: `kg` aboard in the tanks as they are (the capacity kept, unlike [`Self::set_fuel`]).
    pub fn set_fuel_aboard(&mut self, kg: f32) {
        self.tanks.fill(kg as f64 / LB);
    }

    /// External tanks at the start, as `Aircraft::set_fuel_capacity` (FUN_005a8980 then the start's fill): the
    /// maximum = the internal fuel + `extra_kg`, filled; `centre_kg` of it in the centreline tank (ours, the EXT CTR
    /// gauge's), the rest in the wing tanks.
    pub fn set_fuel_capacity(&mut self, extra_kg: f32, centre_kg: f32) {
        let ext = extra_kg.max(0.0) as f64 / LB;
        self.tanks.set(ext, centre_kg.max(0.0) as f64 / LB, self.tanks.internal() + ext);
    }

    /// The mission's wind: `knots` from `from_deg` (true), as the original's (`aircraft::wind`).
    pub fn set_wind(&mut self, knots: f32, from_deg: f32) {
        self.wind = ned(crate::aircraft::wind(knots, from_deg));
    }

    /// The terrain under the jet: the normal's vertical share and the terraintype.dat flags.
    pub fn set_ground_surface(&mut self, normal_z: f32, flags: u32) {
        self.ground_normal_z = normal_z;
        self.ground_flags = Some(flags);
    }

    /// The external stores: their mass (kg) and the left / right drag index (×1e-4 applied: ΔCD), as the game
    /// gives the original.
    pub fn set_stores(&mut self, mass_kg: f32, di_left: f32, di_right: f32) {
        self.stores_kg = mass_kg.max(0.0) as f64;
        self.stores_cd = (di_left + di_right).max(0.0) as f64;
        self.stores_cd_asym = (di_right - di_left) as f64;
    }

    /// The stores' lateral moment (kg·m, + right wing heavier), as the game gives the original (`stores.rs`
    /// `roll_moment`): in flight it rolls the jet with its weight × the load factor, and the control system meets it.
    pub fn set_stores_moment(&mut self, kg_m: f32, tanks_kg_m: f32) {
        (self.stores_moment, self.tank_moment) = (kg_m as f64, tanks_kg_m as f64);
    }

    /// The roll trim moved by a rocker −1..1 held `dt` s, as the original's (`aircraft::step_roll_trim`). Every 6-DoF
    /// jet flies TP-1538's F-16 control law, so the F-16's authority (type 100: ±66.8 of 308 deg/s, fig. 64) for all.
    pub fn trim_roll(&mut self, rocker: f32, dt: f32) {
        if self.failures.on(Failure::TrimRunaway) {
            return;
        }
        self.roll_trim = crate::aircraft::step_roll_trim(self.roll_trim as f32, rocker, dt, 100) as f64;
    }

    /// The pitch trim moved by the stick's trim switch, −1 nose down..1 nose up, held `dt` s: at the roll trim's rate and
    /// within its authority (inferred).
    pub fn trim_pitch(&mut self, rocker: f32, dt: f32) {
        self.pitch_trim = crate::aircraft::step_roll_trim(self.pitch_trim as f32, rocker, dt, 100) as f64;
    }

    /// The pitch trim (nose up positive).
    pub fn pitch_trim(&self) -> f32 {
        self.pitch_trim as f32
    }

    /// The surfaces after the F-15s' hydraulics have moved them toward `want`: with both engines out the windmilling
    /// pumps lose their flow with the airspeed, the surfaces slow down and stop, and the controls kick as the first PC
    /// system falls to nothing (TO 1F-15E-1 p. 3-12, TO 1F-15A-1 p. 3-12).
    fn powered(&mut self, want: Surfaces, dt: f64) -> Surfaces {
        if !self.twin_split() || self.on_ground {
            return want;
        }
        let h = &self.twin_sys.hyd;
        if h.pc1.min(h.pc2) >= PC_DRY_PSI || h.flow >= 1.0 {
            self.pc_kick_s = None;
        } else if self.pc_kick_s.is_none() {
            self.pc_kick_s = Some(PC_KICK_S);
        }
        let mut want = want;
        if let Some(s) = self.pc_kick_s.as_mut().filter(|s| **s > 0.0) {
            want.dh += PC_KICK_DEG * (std::f64::consts::TAU * *s / PC_KICK_S).sin();
            *s -= dt;
        }
        if h.flow >= 1.0 {
            return want;
        }
        let step = SURFACE_RATE * h.flow as f64 * dt;
        let to = |now: f64, want: f64| now + (want - now).clamp(-step, step);
        let s = self.surfaces;
        Surfaces { dh: to(s.dh, want.dh), da: to(s.da, want.da), dr: to(s.dr, want.dr), ..want }
    }

    /// The F-15E's hydraulic pressure for the flight controls (PC1 or PC2) and the utility system, each above a pump's
    /// low pressure ([`super::twin::PUMP_LOW_PSI`]; the ratios' and the hook's supply inferred); a jet without the
    /// twin's systems, the failures' systems A and B.
    fn f15_hyd(&self) -> (bool, bool) {
        if self.twin_split() {
            let h = &self.twin_sys.hyd;
            let low = super::twin::PUMP_LOW_PSI;
            (h.pc1.max(h.pc2) >= low, h.utl >= low)
        } else {
            let h = self.failures.hyd_ok();
            (h[0], h[1])
        }
    }

    /// The cabin's air and the oxygen over a frame of `dt` s.
    fn ecs_step(&mut self, dt: f64) {
        let running = self.engine_on && self.start_seq.phase == Phase::Running;
        // The F-35I's air comes from its IPP, which runs on with the engine out.
        let air = running || (self.jet.start.starter_emergency && self.power() == 2);
        let (twin, push) = (self.twin_split(), self.twin_sys.fire_push);
        // An electrical source burns while its buses have power: a twin's main ones (TO 1F-15E-1 p. 3-19: "generators -
        // OFF" for the last), a single engine's nonessential equipment's switches (HAF T.O. GR1F-16CJ-1 p. 3-131; which
        // ones, inferred: the SNSR PWR panel's four).
        let electrical = if twin {
            self.twin_sys.power.main
        } else {
            let sensors = &super::start::SYSTEMS[super::start::AVIONICS..];
            sensors.iter().any(|n| self.start_seq.system(&self.jet.start, n))
        };
        let Some(e) = self.ecs.as_mut() else { return };
        // A twin's engines give their own bleed air, each until its fire push-light shuts it off.
        let own = if twin { [self.engine2_on && !push[LEFT], self.engine_on && !push[RIGHT]] } else { [air; 2] };
        let b = &self.body;
        let (_, _, sound) = atmosphere(-b.pos.z);
        let i = EcsInputs {
            alt_ft: -b.pos.z / super::FT,
            engines: own,
            oat_c: sound * sound / (1.4 * 287.05) - 273.15,
            g: -self.accel_g.z,
            // Oil comes with the engines' bleed air.
            smoke_oil: self.failures.em.smoke == Some(0),
            smoke_electrical: self.failures.em.smoke == Some(1) && electrical,
        };
        e.step(dt, &i);
        let vented = e.venting() || e.canopy_off;
        // The F-35I has no switches for its equipment: an electrical source has burnt out once its smoke is vented
        // (inferred).
        if i.smoke_electrical && self.jet.start.fadec && vented && e.smoke == 0.0 {
            self.failures.em.smoke = None;
        }
        self.failures.em.smoky = e.smoke > 0.05 || !vented && (i.smoke_electrical || i.smoke_oil && e.air_on);
    }

    /// The cabin's air and the oxygen, None on a jet without them.
    pub fn ecs(&self) -> Option<&Ecs> {
        self.ecs.as_ref()
    }

    /// The F-15E's systems over a frame of `dt` s: the hook and the steering range, the T/O TRIM and the BIT, the AHRS.
    fn f15_step(&mut self, dt: f64) {
        self.air_data_step();
        let (_, utl) = self.f15_hyd();
        let powered = self.power() >= 1;
        // The ground crew's hand pump on the JFS accumulators while the jet stands (TO 1F-15E-1 p. 1-9).
        let still = self.on_ground && self.body.vel.length() < 0.5 && !self.twin_sys.jfs_run;
        let Some(r) = self.f15.as_mut() else { return };
        if let Some(p) = self.jet.emergencies.filter(|_| still) {
            r.brakes.hand_pump(&p.brakes, p.start.pump_s, dt);
        }
        // The hook retracts on utility pressure.
        r.brakes.step(dt, self.on_ground, utl);
        // The hook down on the runway catches a cable it rolls over.
        let b = &self.body;
        let hook = b.pos + b.att.rotate(Vec3::new(-HOOK_ARM_M, 0.0, 0.0));
        let v = b.att.rotate(b.vel);
        self.arrest.step([hook.x, hook.y], r.brakes.hook >= 1.0 && self.on_ground, v.x.hypot(v.y));
        let rate = crate::aircraft::ROLL_TRIM_RATE as f64;
        r.cas.drop_axes(self.failures.cas_faults());
        r.cas.ratio_failed = self.failures.ratios_failed();
        r.cas.step(dt, self.on_ground, self.parking_brake, [&mut self.roll_trim, &mut self.pitch_trim], rate);
        if self.ap_panel.paddle {
            r.cas.interrupt_bit();
        }
        r.fuel.pump_failed |= self.failures.on(Failure::XferPump);
        let b = &self.body;
        let (roll, pitch, _) = b.att.euler();
        r.standby.step(dt, roll.to_degrees(), pitch.to_degrees(), powered);
        // The magnetic heading: the true one (the game's world has no magnetic variation).
        r.ahrs.step(dt, b.att.euler().2.to_degrees(), r.lat_deg);
    }

    /// The true heading, deg.
    pub fn heading_deg(&self) -> f64 {
        self.body.att.euler().2.to_degrees()
    }

    /// The F-15E's systems, None on another jet.
    pub fn f15(&self) -> Option<&F15Systems> {
        self.f15.as_ref()
    }

    /// The F-15E's fuel quantity indicator at its selector ([`Tanks::gauge_f15`]): [pointer, TOTAL, LEFT, RIGHT], lb.
    pub fn fuel_gauge15(&self) -> Option<[f64; 4]> {
        self.f15.map(|r| self.tanks.gauge_f15(r.fuel.qty_sel))
    }

    /// The F-15E's fuel cautions: [BINGO, TRANSFER PUMP].
    pub fn fuel_cautions15(&self) -> [bool; 2] {
        self.f15.map_or([false; 2], |r| [self.tanks.f15_bingo(&r.fuel), r.fuel.pump_failed || r.fuel.tank1_failed])
    }

    /// The pitch ratio indicator (0…1, [`super::fcs::pitch_ratio`]), the PITCH RATIO and ROLL RATIO cautions, the
    /// rudder travel limiter engaged, the T/O TRIM light; None on another jet.
    pub fn ratios15(&self) -> Option<(f64, bool, bool, bool, bool)> {
        let r = self.f15?;
        let cas = r.cas.cas(self.f15_hyd().0, false);
        let b = &self.body;
        let (rho, _, sound) = atmosphere(-b.pos.z);
        let v = b.vel.length();
        let ratio = cas.pitch_ratio(0.5 * rho * v * v);
        let limited = v / sound >= super::fcs::RUDDER_LIMIT_MACH;
        let [pitch, roll] = cas.ratio_failed;
        Some((
            ratio,
            cas.pitch_emerg || pitch,
            cas.roll_emerg || roll,
            limited,
            r.cas.to_trim_light([self.roll_trim, self.pitch_trim]),
        ))
    }

    /// The flaps' travel, 0 up … 1 down (the flap position lights: the surfaces, not the switch).
    pub fn flap_travel(&self) -> f64 {
        if self.jet.tef_deg > 0.0 { self.tef / self.jet.tef_deg } else { 0.0 }
    }

    /// The F-15E's cautions on now, each by its MPD / MPCD legend (TO 1F-15E-1 pp. 1-37 to 1-38, fig. 1-11, and each
    /// system's own page), then the caution lights panel's major category lights ENGINE, FLT CONTR and HYD that they
    /// light. Empty on another jet. The sim's systems give these: the generators and the boost system (p. 1-18A), the
    /// engine controls in SEC (L / R ENG CONTR, ATDP), the oil at or under 8 psi (L / R OIL PRESS, p. 1-8), the
    /// utility pumps (L / R PUMP) and a PC pump low (HYD alone, "an indication", p. 1-21), FUEL LOW, BINGO FUEL, XFER
    /// PUMP, the CAS axes off, LAT STK LMT, the ratios failed or at EMERG, ANTI-SKID, HOOK, OXY LOW (p. 3-48).
    pub fn cautions15(&self) -> Vec<&'static str> {
        let (Some(r), Some(rat)) = (self.f15.as_ref(), self.ratios15()) else { return Vec::new() };
        if self.twin_split() && !self.twin_sys.power.essential {
            return Vec::new(); // no light without power
        }
        let mut c = Vec::new();
        let mut add = |on: bool, legend: &'static str| {
            if on {
                c.push(legend)
            }
        };
        let (mut engine, mut flt) = (false, false);
        let hyd = if self.twin_split() {
            let t = &self.twin_sys;
            let p = &t.power;
            add(p.gen_caution[LEFT], "L GEN");
            add(p.gen_caution[RIGHT], "R GEN");
            add(p.emer_bst_on, "EMER BST ON");
            add(p.bst_sys_mal, "BST SYS MAL");
            let gear = self.controls().gear_down;
            let damage = crate::instruments::EngineDamage::default();
            for (i, contr, oil, pump) in
                [(LEFT, "L ENG CONTR", "L OIL PRESS", "L PUMP"), (RIGHT, "R ENG CONTR", "R OIL PRESS", "R PUMP")]
            {
                let sec = !t.contr[i] || t.sec_locked[i];
                let oil_psi =
                    crate::instruments::nozzle_and_oil((self.engine_rpm(i) / 100.0) as f32, 0, gear, damage)[1];
                let low = self.oil_psi(i, oil_psi) <= OIL_PRESS_PSI;
                add(sec, contr);
                add(low, oil);
                add(t.hyd.pump_low[i], pump);
                engine |= sec || low;
            }
            add(t.atdps, "ATDP");
            let inlet = self.failures.em.inlet_lights();
            add(inlet[LEFT], "L INLET");
            add(inlet[RIGHT], "R INLET");
            engine |= t.atdps || inlet.contains(&true);
            let em = &self.failures.em;
            let (pumps, bleed) = (em.pumps(), em.bleed_air());
            add(pumps[LEFT], "L BST PUMP");
            add(pumps[RIGHT], "R BST PUMP");
            add(bleed[LEFT], "L BLEED AIR");
            add(bleed[RIGHT], "R BLEED AIR");
            engine |= pumps[..2].contains(&true) || bleed.contains(&true);
            add(em.uncooled(), "ECS");
            for (k, legend) in ["PC1 A", "PC1 B", "PC2 A", "PC2 B", "UTL A", "UTL B"].into_iter().enumerate() {
                add(t.hyd.rls_off[k], legend);
            }
            t.hyd.pump_low.contains(&true) || t.hyd.pc_low.contains(&true) || t.hyd.rls_off.contains(&true)
        } else {
            !self.f15_hyd().0
        };
        let [bingo, xfer] = self.fuel_cautions15();
        add(self.fuel_low().contains(&true), "FUEL LOW");
        add(bingo, "BINGO FUEL");
        add(xfer, "XFER PUMP");
        for (k, legend) in ["CAS PITCH", "CAS ROLL", "CAS YAW"].into_iter().enumerate() {
            add(!r.cas.engaged[k], legend);
            flt |= !r.cas.engaged[k];
        }
        // A rudder servo's fault or bad pitot pressure is its cause (TO 1F-15E-1 pp. 3-25, 3-26); the Baz has no such light.
        add(self.failures.cas_faults()[2] || self.failures.em.pitot, "LAT STK LMT");
        add(self.failures.em.ins, "ATTITUDE");
        add(rat.1, "PITCH RATIO");
        add(rat.2, "ROLL RATIO");
        flt |= rat.1 || rat.2;
        add(r.brakes.caution(self.controls().gear_down), "ANTI-SKID");
        add(self.jet.emergencies.is_some_and(|p| p.brakes.applications - r.brakes.used <= p.brakes.low), "JFS LOW");
        add(r.brakes.hook_caution(), "HOOK");
        add(self.ecs.is_some_and(|e| e.oxy_low()), "OXY LOW");
        add(engine, "ENGINE");
        add(flt, "FLT CONTR");
        add(hyd, "HYD");
        c
    }

    /// The pilot's systems damage (docs/damage.md §5.2), read as the original reads it (`Aircraft::set_damage`): the
    /// engines and afterburners (`damage_bits`), the fuel leak, the hydraulics and the flight controls (the stick).
    pub fn set_damage(&mut self, flags: u32, twin: bool) {
        (self.damage, self.twin) = (flags, twin);
    }

    /// The roll trim, stick units.
    pub fn roll_trim(&self) -> f32 {
        self.roll_trim as f32
    }

    pub fn internal_fuel_kg(&self) -> f32 {
        (self.jet.fuel_lb * LB) as f32
    }

    pub fn fuel_capacity_kg(&self) -> f32 {
        (self.tanks.capacity() * LB) as f32
    }

    fn fuel_kg(&self) -> f64 {
        self.tanks.total() * LB
    }

    /// The tanks (lb).
    pub fn tanks(&self) -> &Tanks {
        &self.tanks
    }

    /// The fuel quantity indicator at the FUEL QTY SEL knob: [the FR pointer, the AL pointer, the totalizer], lb.
    pub fn fuel_gauge(&self) -> [f64; 3] {
        self.tanks.gauge(self.fuel_qty_sel)
    }

    /// The [AFT, FWD] FUEL LOW caution lights ([`Tanks::low`]).
    pub fn fuel_low(&self) -> [bool; 2] {
        if self.f15.is_some() {
            return self.tanks.f15_low();
        }
        self.tanks.low(self.fuel_qty_sel)
    }

    /// Fuel reaches the engine: fuel aboard (or unlimited) and MASTER FUEL at MASTER (flight manual page 1-72). ENG
    /// FEED at OFF stops the electric pumps only: the fuel flow proportioner still feeds the engine (figure 1-23).
    pub fn fuel_feeds(&self) -> bool {
        (self.tanks.total() > 0.0 || self.unlimited_fuel) && self.master_fuel
    }

    /// A fuel or brake switch set (modern-iaf/docs/cockpit.md §5.7): "parking_brake" 0 off (ANTI-SKID), 1 set;
    /// "master_fuel" 0 OFF, 1 MASTER; "eng_feed" `ENG_FEED`'s index; "fuel_qty_sel" `FUEL_QTY_SEL`'s. `pos` -1: the next position, the last going
    /// round to the first; out of range: clamped. False for another name. Fuel cut off flames the engine out at the
    /// next step ([`SixDof::step`]).
    pub fn set_switch(&mut self, name: &str, pos: i8) -> bool {
        if let Some(r) = self.f15.as_mut()
            && r.set(name, pos, self.on_ground)
        {
            return true;
        }
        if self.f15.is_some() && name == "tone_sil" {
            self.tone_silenced |= pos != 0 && self.gear_alarm();
            return true;
        }
        if self.autopilot.f15c && matches!(name, "att_hold" | "alt_hold") {
            let on = if pos < 0 { self.switch(name) == 0 } else { pos > 0 };
            self.f15c_hold(name == "alt_hold", on);
            return true;
        }
        // A definition's `jett_locked`: the handle does nothing with the canopy open.
        if name == "canopy_jett"
            && self.ecs.is_some_and(|e| e.spec.jett_locked)
            && self.start_seq.canopy() != Canopy::Locked
        {
            return false; // nothing set: no screen note
        }
        if self.ecs.as_mut().is_some_and(|e| e.set(name, pos)) {
            return true;
        }
        let n = match name {
            "eng_feed" => ENG_FEED.len(),
            "fuel_qty_sel" => FUEL_QTY_SEL.len(),
            _ => 2,
        } as i8;
        let to = |now: i8| if pos < 0 { (now + 1) % n } else { pos.min(n - 1) };
        match name {
            "parking_brake" => self.parking_brake = to(i8::from(self.parking_brake)) == 1,
            "master_fuel" => self.master_fuel = to(i8::from(self.master_fuel)) == 1,
            "eng_feed" => self.eng_feed = to(self.eng_feed as i8) as u8,
            "eng_cont" if self.has_eng_cont() => self.eng_sec = to(i8::from(self.eng_sec)) == 1, // 0 PRI, 1 SEC
            "fuel_qty_sel" => self.fuel_qty_sel = to(self.fuel_qty_sel as i8) as u8,
            // A twin's throttle alone: 0 OFF (its fuel cut), 1 IDLE (lit if it turns), 2 mid-range (TO p. 3-14's
            // airstart); `pos` -1 OFF to IDLE, else to OFF. "throttle_mid_*": `pos` -1 mid-range, from there IDLE.
            "throttle_r" | "throttle_l" | "throttle_mid_r" | "throttle_mid_l" if self.twin_split() => {
                let side = if name.ends_with('r') { "r" } else { "l" };
                let now = self.switch(&format!("throttle_{side}"));
                let to = match pos {
                    0.. => pos.min(2),
                    _ if name.starts_with("throttle_mid") => {
                        if now == 2 {
                            1
                        } else {
                            2
                        }
                    }
                    _ => i8::from(now == 0),
                };
                let i = if side == "r" { RIGHT } else { LEFT };
                if to == 0 {
                    self.lever_stop[i] = 0;
                    let _ = self.start_step(&format!("cutoff_{side}"));
                } else if now != 0 || self.start_step(&format!("engine_{side}")).is_ok() {
                    self.lever_stop[i] = to as u8;
                }
            }
            // The F-15's emergency landing gear handle: pulled, or turned and pushed back in (RESET).
            "alt_gear" if self.f15.is_some() => self.alt_gear = to(i8::from(self.alt_gear)) == 1,
            "cc_reset" if self.f15.is_some() => {
                if let Some(p) = self.jet.emergencies {
                    self.failures.em.cc_reset(p);
                }
            }
            _ if self.twin_split() => {
                let mut t = self.twin_sys;
                let ok = t.set(name, pos).is_some();
                let (gens, jfs) = (t.gens, t.jfs_switch);
                t.gens = self.twin_sys.gens;
                self.twin_sys = t;
                self.set_gens(gens);
                self.set_jfs_switch(jfs);
                return ok;
            }
            _ => return false,
        }
        true
    }

    /// A fuel or brake switch's position ([`SixDof::set_switch`]'s values), -1 for another name.
    pub fn switch(&self, name: &str) -> i8 {
        if let Some(v) = self.f15.as_ref().and_then(|r| r.get(name)) {
            return v;
        }
        if self.f15.is_some() && name == "tone_sil" {
            return 0;
        }
        if self.autopilot.f15c && name == "att_hold" {
            return i8::from(self.autopilot.pitch_sw != 0);
        }
        if self.autopilot.f15c && name == "alt_hold" {
            return i8::from(self.autopilot.pitch_sw == autopilot::ALT_HOLD);
        }
        if let Some(v) = self.ecs.as_ref().and_then(|e| e.get(name)) {
            return v;
        }
        match name {
            "parking_brake" => i8::from(self.parking_brake),
            "master_fuel" => i8::from(self.master_fuel),
            "eng_feed" => self.eng_feed as i8,
            "fuel_qty_sel" => self.fuel_qty_sel as i8,
            "eng_cont" if self.has_eng_cont() => i8::from(self.eng_sec),
            "throttle_r" | "throttle_mid_r" if self.twin_split() => {
                if self.start_seq.fuel_on() {
                    1 + i8::from(self.lever_stop[RIGHT] == 2)
                } else {
                    0
                }
            }
            "throttle_l" | "throttle_mid_l" if self.twin_split() => {
                if self.left_seq.fuel_on() {
                    1 + i8::from(self.lever_stop[LEFT] == 2)
                } else {
                    0
                }
            }
            "alt_gear" if self.f15.is_some() => i8::from(self.alt_gear),
            "cc_reset" if self.f15.is_some() => 0, // a push button
            _ if self.twin_split() => self.twin_sys.get(name).unwrap_or(-1),
            _ => -1,
        }
    }

    /// The engine stopped (the ejection): a lit or running engine winds down as after a flame-out, so its phase
    /// leaves "running" and the cockpit's ENGINE and HYD/OIL cautions light.
    pub fn engine_off(&mut self) {
        let rpm = self.rpm() as f64;
        self.engine_on = false;
        self.start_seq.flame_out(rpm);
        if self.twin_split() {
            let rpm = self.rpm2() as f64;
            self.engine2_on = false;
            self.left_seq.flame_out(rpm);
        }
    }

    /// Re-placed at rest on the ground at (x, y) ENU facing `heading` (the autopilot's taxi re-placement).
    pub fn replace_on_ground(&mut self, x: f64, y: f64, heading: f32) {
        let z = self.body.pos.z;
        self.body = Body::new(Vec3::new(y, x, z), Vec3::ZERO, Quat::from_euler(0.0, 0.0, heading as f64));
        // The ground height in hand is taken as the new spot's until the next reading.
        self.jet.gear.ground_at = [y, x];
        self.anchors = Anchors::default();
        self.controls.throttle = 0.0;
    }

    /// Advances `dt` s: frames cut to 0.25 s and stepped at most 1/120 s, as the rigid body; a frame time that is
    /// not a positive number changes nothing. Nothing moves after a crash.
    pub fn step(&mut self, dt: f64) {
        if dt.is_nan() || dt <= 0.0 || self.crashed.is_some() {
            return;
        }
        let dt = dt.min(MAX_FRAME);
        let n = (dt / MAX_STEP).ceil().max(1.0);
        // The mass, the c.g. and the rotors' momentum change slowly: once per frame; the drawn wheels' height at that
        // weight.
        self.jet.airframe.xcg = self.xcg();
        let af = self.airframe();
        if let Some(h) = self.wheel_height {
            self.jet.gear.set_static_height(h, self.mass() * G);
        }
        // No fuel to the engine (an empty tank, MASTER FUEL or ENG FEED off): the engine flames out, lit or running,
        // and winds down with its generators (a stopped one, `engine_off`, has nothing to lose).
        let lit = self.engine_on || self.start_seq.phase != Phase::Running;
        // The lesson's failures: a flame-out once, a seized engine (a fire kept burning) for good, the generators.
        let fi = FailureInputs {
            on_ground: self.on_ground,
            ground_kt: self.body.speed() * 1.943844,
            // The F-15s' fire is the right engine's: its own throttle.
            lever: (if self.twin_split() { self.lever(RIGHT) } else { self.controls.throttle }) as f64,
            fuel_cut: !self.engine_on || !self.fuel_feeds(),
            running: self.engine_on || self.engine2_on,
        };
        self.wakes.prune(self.t);
        self.failures.step(&fi, dt);
        let flameout = self.failures.take_started() & Failure::Flameout.bit() != 0;
        // The F-35I has one starter/generator (its main one); the F-16s a main and a standby generator.
        let gens = self.failures.gens_ok();
        self.start_seq.gens_failed = if self.jet.start.starter_emergency { !gens[0] } else { gens == [false, false] };
        if (!self.fuel_feeds() || flameout || self.failures.seized())
            && lit
            && self.start_seq.flame_out(self.rpm() as f64)
        {
            self.engine_on = false;
        }
        // A twin's left engine stops with the fuel too; the lesson's flame-out and seized engine are the right's alone.
        let lit2 = self.engine2_on || self.left_seq.phase != Phase::Running;
        if self.twin_split() && !self.fuel_feeds() && lit2 && self.left_seq.flame_out(self.rpm2() as f64) {
            self.engine2_on = false;
        }
        // In the air the engine windmills and the emergency power can run (`start::WINDMILL_RPM_PER_KT`).
        self.start_seq.air = (!self.on_ground).then(|| {
            let b = self.body;
            let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..b });
            let alt = -b.pos.z;
            (crate::atmosphere::cas(flow.v as f32, alt as f32) as f64 * 1.943844, alt / super::FT)
        });
        self.stall_step(dt);
        if self.twin_split() {
            self.emergency_step(dt, self.start_seq.air.map_or(fi.ground_kt, |a| a.0));
            self.twin_step();
        }
        // The F-15E's INS holds its alignment while the jet rolls (faster than 1 kt, inferred) until it stands with the
        // holding brake on (`start::StartSpec::ins_f15e`).
        self.start_seq.moving = self.on_ground && fi.ground_kt > 1.0;
        self.holding_brake_step();
        self.start_seq.holding_brake = self.parking_brake;
        if self.start_seq.step(&self.jet.start, dt) {
            self.engine_on = true; // the sequence reached idle
        }
        if self.twin_split() {
            // The left after the right: the start engine command's second start; its own sequence.
            if self.auto_left && self.start_seq.phase == Phase::Running && !self.start_seq.cranking() {
                self.left_seq.follow(&self.start_seq);
                if self.left_seq.phase == Phase::Running {
                    self.left_seq.shutdown();
                }
                self.left_seq.begin(&self.jet.start);
                self.auto_left = false;
            }
            match self.left_follow {
                1 if self.start_seq.phase == Phase::Running && !self.start_seq.cranking() => {
                    self.left_follow = if self.engine_step(LEFT, "starter").is_ok() { 2 } else { 0 };
                }
                2 if self.left_seq.cranking() && self.left_seq.rpm >= self.jet.start.lightoff_rpm => {
                    self.left_follow = 0;
                    let _ = self.engine_step(LEFT, "engine");
                }
                2 if !self.left_seq.cranking() => self.left_follow = 0,
                _ => {}
            }
            self.left_seq.follow(&self.start_seq);
            if self.left_seq.step(&self.jet.start, dt) {
                self.engine2_on = true;
            }
        }
        self.f15_step(dt);
        self.ecs_step(dt);
        // A trim runaway: the roll trim runs to its stop at the trim's rate.
        if self.failures.on(Failure::TrimRunaway) {
            self.roll_trim = crate::aircraft::step_roll_trim(self.roll_trim as f32, 1.0, dt as f32, 100) as f64;
        }
        let sensed = self.ap_sensed();
        self.ap_cmd = self.autopilot.step(&sensed, &self.ap_panel, dt);
        for _ in 0..n as usize {
            self.substep(dt / n, &af);
            if self.crashed.is_some() {
                break;
            }
        }
        let b = self.body;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..b });
        let (rho, _, _) = atmosphere(-b.pos.z);
        let cas_kt = flow.v * (rho / 1.225).sqrt() * 1.943844;
        self.aoa_ind = probe_aoa(self.aoa_ind, flow.alpha, cas_kt, dt);
        let unlocked = self.controls.gear_down
            && (self.gear > 0.0 || self.jet.gear.up.is_some() || self.failures.em.unsafe_leg.is_some());
        self.handle_down_s = if unlocked { self.handle_down_s + dt } else { 0.0 };
        self.tone_silenced &= self.gear_alarm();
        if !self.ap_flying {
            self.ap_speeds = None;
        } else if self.ap_speeds.is_none() || (2.0 * self.t).floor() != (2.0 * (self.t - dt)).floor() {
            let jet = self.jet.at_weight(self.mass() / LB);
            let level = |alpha: f32| approach_speed(&jet, -b.pos.z, alpha as f64, 0.0, self.tef, self.surfaces.dsb).0;
            let (limiter, turn) = crate::autopilot::REAL_CIRCUIT;
            let glide = crate::autopilot::REAL_FINAL.1 as f64;
            let dsb = self.jet.speed_brake.gear_down_deg;
            let fa = self.jet.final_alpha_at(self.mass());
            let fin = approach_speed(&jet, -b.pos.z, fa, glide, self.jet.tef_deg, dsb).0;
            let top = level(self.jet.alpha_max as f32);
            self.ap_speeds = Some((level(limiter) as f32, level(turn) as f32, fin as f32, top as f32));
        }
    }

    /// What the F-16's autopilot senses ([`Sensed`]): the attitude, the air data, the stick and the switches that
    /// hold it off; its data good with power, the INS aligned and no autopilot damage (flag 6).
    pub fn ap_sensed(&self) -> Sensed {
        let b = self.body;
        let (roll, pitch, heading) = b.att.euler();
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..b });
        let (rho, _, _) = atmosphere(-b.pos.z);
        let c = &self.controls;
        Sensed {
            pitch: pitch.to_degrees(),
            roll: roll.to_degrees(),
            heading: heading.to_degrees().rem_euclid(360.0),
            alt: -b.pos.z,
            vs: -b.att.rotate(b.vel).z,
            speed: flow.v,
            cas_kt: flow.v * (rho / 1.225).sqrt() * 1.943844,
            alpha: flow.alpha,
            stick: (c.stick_x as f64, c.stick_y as f64),
            gear_handle_down: c.gear_down,
            alt_flaps: c.flaps > 0.0,
            ralt: -b.pos.z - self.ground_height as f64,
            mpo: self.mpo,
            // "ADC or INS failure, ATT HOLD disengages" (TO 1F-15A-1 p. 1-30).
            data_ok: self.power() >= 1
                && self.ins_status().2
                && self.damage & (1 << 6) == 0
                && !self.failures.em.ins
                && !self.failures.em.adc,
            g: -self.accel_g.z,
            cas_off: self.f15.as_ref().is_some_and(|r| r.cas.engaged.contains(&false)),
            other_ap: self.ap_flying,
        }
    }

    /// The F-16 autopilot's PITCH (`axis` 0) or ROLL (1) switch moved to `pos` ([`F16Autopilot::set_pitch`]): Err with
    /// the reason when the PITCH switch will not stay out of A/P OFF.
    pub fn ap_switch(&mut self, axis: u8, pos: i8) -> Result<(), &'static str> {
        let s = self.ap_sensed();
        if axis == 0 {
            self.autopilot.set_pitch(pos, &s, &self.ap_panel)
        } else {
            self.autopilot.set_roll(pos, &s);
            Ok(())
        }
    }

    /// The F-15C's attitude hold (`alt` false) or altitude hold switch moved to `on` (TO 1F-15A-1 p. 1-31): altitude
    /// hold only with attitude hold on; a switch that will not stay, stays off.
    fn f15c_hold(&mut self, alt: bool, on: bool) {
        let s = self.ap_sensed();
        match (alt, on) {
            (false, true) if self.autopilot.pitch_sw == 0 => {
                self.autopilot.set_roll(0, &s);
                let _ = self.autopilot.set_pitch(autopilot::ATT_HOLD, &s, &self.ap_panel);
            }
            (false, false) => (self.autopilot.pitch_sw, self.autopilot.roll_sw) = (0, 0),
            (true, true) if self.autopilot.pitch_sw != 0 => {
                let _ = self.autopilot.set_pitch(autopilot::ALT_HOLD, &s, &self.ap_panel);
            }
            (true, false) if self.autopilot.pitch_sw == autopilot::ALT_HOLD => {
                let _ = self.autopilot.set_pitch(autopilot::ATT_HOLD, &s, &self.ap_panel);
            }
            _ => {}
        }
    }

    /// The F-15E's holding brake switch, held ON by electricity: off by itself with a throttle above IDLE, the weight off
    /// the wheels or the electrical power lost (TO 1F-15E-1 p. 1-23). A cold jet is held as the ground crew left it (ours).
    fn holding_brake_step(&mut self) {
        let powered = self.power() > 0;
        let lost = std::mem::replace(&mut self.powered, powered) && !powered;
        let above_idle = [RIGHT, LEFT].iter().any(|&i| self.lever(i) > ABOVE_IDLE);
        if self.jet.f15e_systems && (above_idle || !self.on_ground || lost) {
            self.parking_brake = false;
        }
    }

    /// The F-15s' landing gear warning, the handle's red light and a tone (TO 1F-15E-1 p. 1-21; TO 1F-15A-1, gear warning
    /// system): with the handle up, below 10,000 ft, under 200 kt and descending faster than 250 ft/min, or with the air
    /// data computer lost, which the F-15C loses with both generators off line too (inferred).
    pub fn gear_warning(&self) -> bool {
        let b = self.body;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..b });
        let cas_kt = flow.v * (atmosphere(-b.pos.z).0 / 1.225).sqrt() * 1.943844;
        let descent_fpm = b.att.rotate(b.vel).z * 196.850_393_700_787_4;
        // An air data computer failure: the handle's light and, in the air, the tone (TO 1F-15E-1 and 1F-15A-1 p. 3-26).
        if self.failures.em.adc && !self.on_ground {
            return true;
        }
        self.f15.is_some()
            && !self.controls.gear_down
            && ((self.autopilot.f15c && self.twin_sys.power.gen_on == [false; 2])
                || (-b.pos.z < 10_000.0 * 0.3048 && cas_kt < 200.0 && descent_fpm > 250.0))
    }

    /// What sounds the gear warning's tone: the warning, or the handle down for 10 s without all gear down and locked
    /// (TO 1F-15E-1 p. 1-21, TO 1F-15A-791).
    fn gear_alarm(&self) -> bool {
        self.gear_warning() || (self.f15.is_some() && self.handle_down_s > 10.0)
    }

    /// The gear warning's tone: on with the warning until the warning tone silence button, then off until the next.
    pub fn gear_tone(&self) -> bool {
        self.gear_alarm() && !self.tone_silenced
    }

    /// A hold switch moved itself since the last call (AUTO PLT).
    pub fn take_ap_drop(&mut self) -> bool {
        std::mem::take(&mut self.autopilot.dropped)
    }

    /// The F-15E's autopilot modes beyond the 1998 loops' level and NAV (TO 1F-15E-1 pp. 1-30 to 1-33), flown by the
    /// same controller as the F-16's: 0 off; 1 the basic engagement in a bank (attitude hold, heading hold within 7°);
    /// 2 coupled steering ([`SixDof::f15_ap_steer`]); 3 radar altitude hold (400–50,000 ft, not beyond 55° of bank);
    /// 4 radar altitude select of `ft` (1,000–50,000; flown from below 950 ft it is radar altitude hold). The F-15C has
    /// neither steering nor radar altitude (TO 1F-15A-1 section I): false.
    pub fn f15_ap(&mut self, mode: u8, ft: f64) -> bool {
        if mode > 1 && !self.jet.f15e_systems {
            return false;
        }
        let s = self.ap_sensed();
        if mode == 0 {
            (self.autopilot.pitch_sw, self.autopilot.roll_sw) = (0, 0);
            (self.autopilot.radar, self.autopilot.bank_then_hdg, self.ap_panel.steer) = (None, false, None);
            return true;
        }
        // The F-15E has no FLCS RESET switch: a new engagement clears a failure whose cause has passed (inferred).
        self.autopilot.reset(&s);
        let engaged = self.autopilot.pitch_sw != 0;
        let now_ft = s.ralt / crate::units::FT;
        match mode {
            // On a radar altitude only the roll axis changes: the altitude stays.
            1 if engaged && self.autopilot.radar.is_some() => {
                self.autopilot.set_roll(0, &s);
                (self.autopilot.bank_then_hdg, self.ap_panel.steer) = (true, None);
            }
            1 => {
                self.autopilot.set_roll(0, &s);
                let _ = self.autopilot.set_pitch(autopilot::ATT_HOLD, &s, &self.ap_panel);
                self.autopilot.bank_then_hdg = true;
            }
            2 => {
                self.autopilot.set_roll(autopilot::STRG_SEL, &s);
                if !engaged {
                    let _ = self.autopilot.set_pitch(autopilot::ATT_HOLD, &s, &self.ap_panel);
                }
            }
            _ => {
                let select = mode == 4 && (1_000.0..=50_000.0).contains(&ft) && now_ft >= 950.0;
                let ok = select || ((400.0..=50_000.0).contains(&now_ft) && s.roll.abs() <= 55.0);
                if ok && self.autopilot.set_pitch(autopilot::ALT_HOLD, &s, &self.ap_panel).is_ok() {
                    let target = if select { ft * crate::units::FT } else { s.ralt };
                    self.autopilot.radar = Some((target, select));
                    // The basic engagement's roll: the bank held, then heading hold (TO p. 1-30).
                    self.autopilot.set_roll(0, &s);
                    (self.autopilot.bank_then_hdg, self.ap_panel.steer) = (true, None);
                    return true;
                }
                return false;
            }
        }
        self.autopilot.pitch_sw != 0
    }

    /// An F-15E radar altitude mode flies.
    pub fn f15_ap_ralt(&self) -> bool {
        self.f15_ap_on() && self.autopilot.radar.is_some()
    }

    /// The F-15E's autopilot flies its own modes ([`SixDof::f15_ap`]).
    pub fn f15_ap_on(&self) -> bool {
        self.f15.is_some() && self.autopilot.pitch_sw != 0
    }

    /// The coupled steering's heading this frame: `course` (deg, the flight's grid) as a ground track (GT), or with a
    /// TACAN station at `bearing` (TCN) its intercept.
    pub fn f15_ap_steer(&mut self, course: f64, bearing: Option<f64>) {
        let v = self.body.att.rotate(self.body.vel);
        let heading = self.ap_sensed().heading;
        let track = if v.x.hypot(v.y) > 1.0 { v.y.atan2(v.x).to_degrees() } else { heading };
        let want = bearing.map_or(course, |b| autopilot::tcn_track(course, b));
        self.ap_panel.steer = Some(autopilot::gt_heading(want, heading, track));
    }

    /// The FLCS RESET switch ([`F16Autopilot::reset`]).
    pub fn flcs_reset(&mut self) {
        let s = self.ap_sensed();
        self.autopilot.reset(&s);
    }

    /// The indicated AoA, deg ([`probe_aoa`]).
    pub fn indicated_aoa(&self) -> f64 {
        self.aoa_ind
    }

    /// The F-15's gear down whatever its lever's position: the emergency handle pulled (RESET with the pressure back
    /// gives it back to the lever, TO 1F-15A-1 pp. 1-23, 3-32; TO 1F-15E-1 the same), or weight on the gear, which
    /// "cannot be retracted" then (TO 1F-15A-1 p. 1-22). With the lever UP it goes up as the jet leaves the ground.
    pub fn gear_kept_down(&self) -> bool {
        self.f15.is_some() && (self.alt_gear || self.on_ground)
    }

    fn substep(&mut self, dt: f64, af: &super::body::Airframe) {
        let mut c = self.controls;
        self.t += dt;
        // The speed-brake key brakes the wheels too, once they are on the ground.
        if let Some(key) = &mut self.sb_key {
            key.held_s += dt;
            c.brakes |= self.on_ground && self.damage & BRAKES_DAMAGED == 0;
        }
        // The parking brake holds them on as the pedals do (flight manual pages 1-116, 1-117).
        let target = if (c.brakes || self.parking_brake) && self.on_ground { 1.0 } else { 0.0 };
        self.brake += (target - self.brake).clamp(-dt / BRAKE_RAMP_S, dt / BRAKE_RAMP_S);
        // Gear lever ramp; gear damage (7) holds the gear where it is, as the game's legs (docs/damage.md §5.2).
        // With hydraulic system B lost only the ALT GEAR handle lowers the gear, and nothing raises it (p. 3-123).
        let hyd = self.failures.hyd_ok();
        if self.damage & (1 << 7) == 0 {
            let target = match (hyd[1], c.gear_down) {
                _ if self.failures.on(Failure::GearFault) => self.gear,
                _ if self.alt_gear && self.f15.is_some() => 0.0,
                (false, _) if self.alt_gear => 0.0,
                (false, _) => self.gear,
                (true, down) if down || self.gear_kept_down() => 0.0,
                (true, _) => GEAR_UP,
            };
            self.gear += (target - self.gear).clamp(-GEAR_RATE * dt as f32, GEAR_RATE * dt as f32);
        }
        let gear_down = self.gear < GEAR_UP;
        let ground_z = -self.ground_height as f64;
        let b = self.body;
        let alt = -b.pos.z;
        let (rho, ps, sound) = atmosphere(alt);
        // The mission's wind with its gusts in the air (crate::near_ground, reborn's Better physics `wind`).
        let air = if self.on_ground {
            self.wind
        } else {
            self.wind + ned(crate::near_ground::gust(enu(self.wind), self.t, (ground_z - b.pos.z) as f32))
        };
        // The other aircraft's wakes, in the air. The autopilot loops, the AI's too, fly in clean air.
        self.wake = if self.on_ground || self.ap_flying {
            Default::default()
        } else {
            self.wakes.at(b.pos, &b.att, self.jet.airframe.b, self.t, ground_z, self.wind)
        };
        let air = air + self.wake.wind;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(air), ..b });
        let qbar = 0.5 * rho * flow.v * flow.v;
        let (max_g, min_g) = self.jet.g_limits;
        // The systems damage as the original reads it: the stick's share (hydraulics, flight controls; the rudder
        // keeps its authority), the engines and afterburners, the fuel leak.
        let stick_k = crate::aircraft::stick_authority(self.damage) as f64;
        let bits = crate::aircraft::damage_bits(self.damage, self.twin);
        let (stick_x, stick_y) = (c.stick_x as f64 * stick_k, c.stick_y as f64 * stick_k);
        // The speed brake: the jet's limit with the main gear down and locked (the ramp at 0). With the SPD BRK
        // switch the opening grows at the surface's own rate while the switch is held aft and stays where it is let
        // go; the key's opening runs on to the limit until the switch is moved or the brakes are damaged. An autopilot
        // loop keeps the brake control's speed brake in the air.
        let sb = self.jet.speed_brake;
        let gear_locked = self.gear <= 0.0;
        let speed_brake = match self.sb_switch {
            Some(sw) if !(self.ap_flying && c.brakes && !self.on_ground) => {
                self.sb_full &= sw == 0 && self.damage & BRAKES_DAMAGED == 0;
                self.sb_cmd = match sw {
                    _ if self.sb_full => self.sb_cmd + super::fcs::SB_RATE * dt,
                    1.. => self.sb_cmd + super::fcs::SB_RATE * dt,
                    0 => self.sb_cmd,
                    _ => 0.0,
                }
                .min(sb.command(true, gear_locked));
                self.sb_cmd
            }
            _ => sb.command(c.brakes && !self.on_ground, gear_locked),
        };
        // Hydraulic system A lost: the speed brakes are inoperative (p. 3-123) and stay where they are. The F-15's
        // speed brake is on the utility system, not PC1 (TO 1F-15E-1 p. 3-32's flow diagram), electrically controlled
        // (p. 1-23): on "either a hydraulic or electric failure" it "will be closed by air pressure" (p. 3-26). Its
        // electric failure here: no generator of any kind on line (the bus is not given; inferred).
        // On its wheels the jet has no angle of attack to speak of: standing, the flow's is noise.
        let past_units = !self.on_ground && crate::ows::units(flow.alpha) > SB_MAX_UNITS;
        let speed_brake = match self.jet.systems {
            // Above 25 units of angle of attack it does not extend, and retracts when extended (p. 1-23).
            jets::Systems::F15 if !hyd[1] || self.power() < 2 || past_units => {
                self.sb_cmd = 0.0;
                self.sb_full = false;
                0.0
            }
            jets::Systems::F15 => speed_brake,
            _ if hyd[0] => speed_brake,
            _ => self.surfaces.dsb,
        };
        // An unconscious crew lets go of the stick and pedals (`ecs.rs`).
        let out = self.ecs.is_some_and(|e| e.unconscious());
        // The autopilot's commands stand in the stick's place, so only a hand-flown stick goes slack.
        let (stick_x, stick_y) = if out && !self.ap_flying { (0.0, 0.0) } else { (stick_x, stick_y) };
        let pilot = Pilot {
            stick_x,
            // The pitch trim moves the stick's neutral point; it is left out while an autopilot loop flies.
            stick_y: if self.ap_flying { stick_y } else { (stick_y + self.pitch_trim * stick_k).clamp(-1.0, 1.0) },
            pedal: if out {
                0.0
            } else {
                (c.rudder as f64 + self.f15.as_ref().map_or(0.0, |r| r.cas.trim_pedal())).clamp(-1.0, 1.0)
            },
            speed_brake,
            // The autopilot's stick is linear in g (its ApView: centre 1 g, full stick MaxG / MinG) and in roll rate
            // (full stick the flight data's MaxRollRate, the original's roll channel `p_cmd`).
            // The trim left out while an autopilot loop flies, as the original's (`Aircraft::roll_stick`).
            roll_trim: if self.ap_flying { 0.0 } else { self.roll_trim * stick_k },
            mpo: self.mpo,
            cat3: self.cat3,
            // The F-15E's CAS and ratios: the ratios on the PC systems' pressure ([`SixDof::f15_hyd`]), the mechanical
            // ARI off with the anti-skid out of NORM and the gear handle down.
            cas: self
                .f15
                .map_or_else(Default::default, |r| r.cas.cas(self.f15_hyd().0, c.gear_down && r.brakes.anti_skid != 2)),
            ap_g: self.ap_cmd.0,
            ap_p: self.ap_cmd.1,
            g_command: self.ap_flying.then_some(if stick_y >= 0.0 {
                1.0 + stick_y * (max_g - 1.0)
            } else {
                1.0 - stick_y * (min_g - 1.0)
            }),
            // None on the wheels, as the original's roll channel (`p_cmd` 0 on the ground).
            roll_rate_command: (self.ap_flying && !self.on_ground)
                .then_some(stick_x * (self.params.max_roll_rate as f64).to_degrees()),
        };
        let sensors = Sensors {
            alpha: flow.alpha,
            p: flow.p.to_degrees(),
            q: flow.q.to_degrees(),
            r: flow.r.to_degrees(),
            an: -self.accel_g.z,
            ay: self.accel_g.y,
            qbar,
            ps,
            on_ground: self.on_ground,
            tas: flow.v,
            weight_lb: self.mass() / LB,
            standby_gains: self.failures.standby_gains().then_some(c.gear_down),
        };
        // Total flight-control damage (24): the control system no longer moves the surfaces; they stay where they were
        // (inferred; the original forces a spin, which a 6-DoF has to fly into).
        if self.damage & (1 << 24) == 0 {
            let want = self.fcs.step(&pilot, &sensors, dt);
            self.surfaces = self.powered(want, dt);
        }
        let cas_kt = (2.0 * qbar / 1.225).sqrt() * 1.943844;
        let tef_cmd = match self.jet.flap_switch {
            // Blown up past the first speed, back down below the second (TO 1F-15E-1).
            Some((up, down)) => {
                if cas_kt > up {
                    self.flaps_blown = true;
                } else if cas_kt < down {
                    self.flaps_blown = false;
                }
                if c.flaps > 0.0 && !self.flaps_blown { self.jet.tef_deg } else { 0.0 }
            }
            // ALT FLAPS at EXTEND (`flaps`) lowers them as the gear handle does (T.O. GR1F-16CJ-1 p. 1-120).
            None => jets::tef_schedule(c.gear_down || c.flaps > 0.0, cas_kt, self.jet.tef_deg),
        };
        // A split flap: the side whose two circuits are lost stays where it is (TO 1F-15E-1 p. 3-31: UTL A with PC1 B,
        // the left's, UTL B with PC2 B, the right's; which side is whose is inferred).
        let off = if self.f15.is_some() { self.failures.rls_off() } else { [false; 6] };
        let held = [off[5] && off[3], off[4] && off[1]];
        let to = |now: f64, held: bool| {
            if held { now } else { now + (tef_cmd - now).clamp(-TEF_RATE * dt, TEF_RATE * dt) }
        };
        if held == [false; 2] && self.tef_split == 0.0 {
            self.tef = to(self.tef, false);
        } else {
            let r = to(self.tef + self.tef_split / 2.0, held[RIGHT]);
            let l = to(self.tef - self.tef_split / 2.0, held[LEFT]);
            (self.tef, self.tef_split) = ((r + l) / 2.0, r - l);
        }
        self.surfaces.dtef = self.tef;
        // Both engines dead (a single-engine jet: its one) stop it like an empty tank; both afterburners dead stop the
        // throttle at military (as `Aircraft::thrust_at`).
        let fuel_left = self.fuel_feeds() && bits & 0xc != 0xc;
        let throttle = if bits & 0x180 == 0x180 || self.eng_sec || self.failures.ab_out() {
            c.throttle.min(MILITARY)
        } else {
            c.throttle
        };
        // A stalled single engine turns and burns its idle's fuel, without thrust (a twin's: `Split`).
        let burning = self.engine_on && fuel_left;
        let lit = burning && !self.failures.em.no_thrust(RIGHT);
        let travel = if lit { lever_to_travel(throttle) } else { 0.0 };
        // A twin's engines apart: each on its own lever (OFF its fuel cut, `start_step`), its damage (left 4, right 8;
        // the afterburners 0x80, 0x100), its control mode (SEC: no afterburner); none of it with both alike.
        if self.twin_split() {
            let tbits = crate::aircraft::damage_bits(self.damage, true);
            let on = [
                self.engine_on && self.fuel_feeds() && tbits & 8 == 0 && !self.failures.em.no_thrust(RIGHT),
                self.engine2_on && self.fuel_feeds() && tbits & 4 == 0 && !self.failures.em.no_thrust(LEFT),
            ];
            let sec = [self.twin_sys.sec(RIGHT), self.twin_sys.sec(LEFT)];
            let dry = self.failures.em.no_afterburner();
            let no_ab =
                [tbits & 0x100 != 0 || sec[0] || dry || self.failures.ab_out(), tbits & 0x80 != 0 || sec[1] || dry];
            for stop in self.lever_stop.iter_mut() {
                let held = if *stop == 2 { MID_RANGE } else { 0.0 };
                if *stop > 0 && (self.last_lever - held) * (c.throttle - held) <= 0.0 {
                    *stop = 0;
                }
            }
            self.last_lever = c.throttle;
            let levers = [self.lever(RIGHT), self.lever(LEFT)];
            for (i, e) in [&mut self.engine, &mut self.engine2].into_iter().enumerate() {
                let lever = levers[i];
                let lever = if no_ab[i] { lever.min(MILITARY) } else { lever };
                e.step(&self.jet.engine, if on[i] { lever_to_travel(lever) } else { 0.0 }, dt);
            }
            let inlet_loss = self.jet.emergencies.map_or([0.0; 2], |p| self.failures.em.inlet_loss(p));
            let wheels = c.gear_down || self.on_ground;
            let idle_add = [(self.engine, sec[0]), (self.engine2, sec[1])].map(|(e, sec)| {
                if sec && wheels { e.sec_idle(&self.jet.engine, self.jet.sec_idle, flow.v / sound, alt) } else { 0.0 }
            });
            self.split = Split { on, sec, inlet_loss, idle_add };
        } else if lit {
            self.engine.step(&self.jet.engine, travel, dt);
        } else {
            // A stopped engine winds down to idle power and then gives no thrust (inferred).
            self.engine.step(&self.jet.engine, 0.0, dt);
        }
        let jc = jets::Controls {
            surfaces: self.surfaces,
            throttle: travel,
            wheels: self.failed_wheels(&c, hyd[1], dt),
            gear_down,
            stores_cd: self.stores_cd + if self.structure >= Stress::Damage { DAMAGED_DI } else { 0.0 },
            stores_roll: self.asymmetry() * G * -self.accel_g.z
                - self.jet.emergencies.filter(|_| self.tef_split != 0.0).map_or(0.0, |p| {
                    let a = &self.jet.airframe;
                    qbar * a.s * a.b * p.split_flap_cl * self.tef_split / self.jet.tef_deg
                }),
            stores_cd_asym: self.stores_cd_asym,
            engine_on: if self.twin_split() { self.split.on[0] || self.split.on[1] } else { lit },
            // One engine of a twin dead: half the thrust (a twin's split: each engine's own, `Split`); the secondary mode.
            thrust_k: if self.eng_sec { self.jet.sec_k(self.engine, flow.v / sound, alt) } else { 1.0 }
                * if bits & 0xc != 0 && !self.twin_split() { 0.5 } else { 1.0 },
            thrust_add: if self.eng_sec && (c.gear_down || self.on_ground) {
                self.engine.sec_idle(&self.jet.engine, self.jet.sec_idle, flow.v / sound, alt)
            } else {
                0.0
            },
            high_alpha: self.high_alpha_inputs(af, &pilot),
            wind: air,
            wake_roll: self.wake.roll,
            // From the CAT III line at the jet's load factor (it rises with g, figure 1-44).
            cat3_alpha: (self.cat3_load && self.jet.limits.categories)
                .then(|| super::fcs::cat3_alpha_limit(self.mass() / LB, (-self.accel_g.z).max(1.0))),
        };
        let running = jc.engine_on;
        let twin = self.twin_split();
        let (jet, engine, anchors, split) = (&self.jet, self.engine, self.anchors, self.split);
        let engines = [self.engine, self.engine2];
        let (arrest, mass) = (&self.arrest, af.mass);
        let forces_at = |s: &Body, anchors: &Anchors| {
            let (f, m, l) = if twin {
                jet.forces_split(s, &jc, &engines, &split, ground_z, anchors)
            } else {
                jet.forces(s, &jc, &engine, ground_z, anchors)
            };
            // An engaged cable's pull (ponytail: at the c.g., no moment from the hook's arm).
            (f + s.att.rotate_inv(arrest.force(mass, s.att.rotate(s.vel))), m, l)
        };
        let forces = |s: &Body| {
            let (f, m, _) = forces_at(s, &anchors);
            (f, m)
        };
        let v0 = self.body.att.rotate(self.body.vel);
        self.body.rk4(af, dt, &mut { forces });
        let (f, _, _) = forces_at(&self.body, &self.anchors);
        self.accel_g = f * (1.0 / (af.mass * G));
        self.acc = enu((self.body.att.rotate(self.body.vel) - v0) * (1.0 / dt));
        if gear_down {
            self.jet.update_gear(&self.body, &jc, ground_z, &mut self.anchors);
        }
        let was_on_ground = self.on_ground;
        // Weight on wheels from the struts' compression, not their load: the damper takes the load off an extending
        // strut before its wheel leaves the runway.
        self.on_ground = gear_down && self.jet.gear.on_ground(&self.body, ground_z);
        // Fuel.
        let thrust = if running { engine.thrust(&self.jet.engine, flow.v / sound, alt) } else { 0.0 };
        self.thrust_n = thrust * self.jet.engines as f64 * jc.thrust_k + if running { jc.thrust_add } else { 0.0 };
        let ff = if running || burning && !twin {
            engine.fuel_flow(&self.jet.engine, thrust, flow.v / sound, alt) * self.jet.engines as f64
        } else {
            0.0
        };
        // A twin: each engine's thrust and fuel flow on its own, summed (both alike: the line above's exactly).
        let ff = if twin {
            let t = split.thrust(&self.jet, &engines, flow.v / sound, alt);
            let surged = [self.engine_on, self.engine2_on].map(|on| on && self.fuel_feeds());
            let surged = [0, 1].map(|i| surged[i] && self.failures.em.no_thrust(i));
            self.ff_split = [0, 1].map(|i| {
                // A stalled engine still burns its idle's fuel. (The secondary mode's idle is the closed nozzle's, not
                // more fuel's.)
                let burns = split.on[i] || surged[i];
                let burnt = t[i] - split.idle_add[i];
                if burns { engines[i].fuel_flow(&self.jet.engine, burnt, flow.v / sound, alt) } else { 0.0 }
            });
            self.thrust_n = t[0] + t[1];
            self.ff_split[0] + self.ff_split[1]
        } else {
            ff
        };
        // The fuel leak (damage 10): a quarter of the full-throttle flow on top, engine running or not (the
        // original's rule on the type's FuelFlowAtMaxThrust).
        let ff = ff * jc.thrust_k + if bits & 0x40 != 0 { 0.25 * self.params.fuel_flow_max as f64 } else { 0.0 };
        self.fuel_flow = ff as f32;
        if !self.unlimited_fuel {
            self.tanks.ext_hold = self.ap_panel.air_refuel;
            // The F-15E's: the main buses' power, else the emergency generator's (TO p. 1-18); a jet without the
            // twin's buses, the failures' generators.
            let (main_power, emer_power) = if self.twin_split() {
                let p = &self.twin_sys.power;
                (p.main, p.emer_gen && !p.main)
            } else {
                let (power, gens) = (self.power() >= 1, self.failures.gens_ok() != [false, false]);
                (power && gens, power && !gens)
            };
            if let Some(r) = self.f15.as_mut() {
                let i = F15Feed {
                    main_power,
                    emer_power,
                    gear_up: !c.gear_down,
                    slipway_open: self.ap_panel.air_refuel || r.fuel.emer_ar,
                    on_ground: self.on_ground,
                };
                self.tanks.feed_f15(ff * dt / LB, dt / 3600.0, &mut r.fuel, &i);
            } else {
                self.tanks.feed(ff * dt / LB, dt / 3600.0, self.eng_feed, self.fuel_qty_sel == 1);
            }
        }
        self.check_ground(was_on_ground, gear_down, ground_z);
        let cas_kt = crate::atmosphere::cas(flow.v as f32, alt as f32) as f64 * 1.943844;
        self.check_limits(was_on_ground, cas_kt, flow.v / sound, ground_z, dt);
    }

    /// The lateral moment of the stores, their tanks' fuel left and an F-15's fuel difference between its sides
    /// ([`Tanks::f15_moment`]), kg·m, positive with the right wing heavy.
    fn asymmetry(&self) -> f64 {
        self.stores_moment
            + if self.f15.is_some() { self.tanks.f15_moment() * LB } else { 0.0 }
            + self.tank_moment
                * crate::aircraft::tank_share(
                    self.fuel_kg() as f32,
                    (self.tanks.internal() * LB) as f32,
                    (self.tanks.capacity() * LB) as f32,
                ) as f64
    }

    /// What the jet's own handling at high angle of attack needs ([`super::high_alpha`]): None on a jet without it, on
    /// the wheels, and while an autopilot loop flies (its limiter keeps the jet out of it).
    fn high_alpha_inputs(&self, af: &super::body::Airframe, pilot: &Pilot) -> Option<super::high_alpha::Inputs> {
        (self.jet.high_alpha.is_some() && !self.ap_flying && !self.on_ground).then(|| super::high_alpha::Inputs {
            t: self.t,
            stick: (pilot.stick_x, pilot.stick_y),
            pedal: pilot.pedal,
            g: -self.accel_g.z,
            asym_ftlb: self.asymmetry() / (LB * FT),
            tank: self.tanks.ctr_cap > 0.0,
            low: self.low_speed_setting(),
            airframe: Some(*af),
        })
    }

    /// The buffet of a jet with its own handling at high angle of attack, 0…1 (its stores' above 1), or its shake past
    /// the speed limit, the stronger; 0 on every other jet and on the ground.
    pub fn buffet_level(&self) -> f64 {
        let Some(h) = self.jet.high_alpha.filter(|_| !self.on_ground) else { return 0.0 };
        h.buffet(self.body.alpha().to_degrees(), self.low_speed_setting(), self.stores_cd > 0.0).max(self.shake)
    }

    /// The gear or the flaps down.
    fn low_speed_setting(&self) -> bool {
        self.gear < GEAR_UP || self.tef > 1.0
    }

    /// The c.g., fraction of the chord ([`limits::xcg`]).
    pub fn xcg(&self) -> f64 {
        let a = &self.jet.airframe;
        // The F-15E's transfer keeps its c.g. ("CFT transfer is sequenced to automatically maintain the aircraft
        // center of gravity within limits", TO 1F-15E-1 p. 1-11): its reference (inferred for the rest).
        if self.f15.is_some() {
            return a.xcg_ref;
        }
        limits::xcg(&self.tanks, self.mass(), a.cbar, a.xcg_ref)
    }

    /// After a step at `cas_kt` and `mach`: the airframe's g and speed, the gear's speed, the tyres' ground speed and
    /// the brakes' heat against the jet's limits ([`limits`]). The airframe is checked in the air only: a touchdown's
    /// loads are the landing limits' ([`SixDof::check_ground`]).
    fn check_limits(&mut self, was_on_ground: bool, cas_kt: f64, mach: f64, ground_z: f64, dt: f64) {
        let l = self.jet.limits.with(self.load);
        self.shake = if self.load.is_some() { limits::overspeed_shake(cas_kt, mach, &l) } else { 0.0 };
        if self.invulnerable {
            return;
        }
        if !self.on_ground && !was_on_ground {
            let rolling = self.body.omega.x.to_degrees().abs() > limits::ROLLING_DEG_S;
            let k = if self.cat3_load && l.categories && rolling { limits::CAT3_ROLLING } else { 1.0 };
            let weak = self.structure >= Stress::Damage;
            let (n, lim) = (-self.accel_g.z, self.jet.g_limits);
            let mut g = limits::g_stress(n, lim, k, weak);
            // An F-15's rolling limit is counted and breaks nothing, for the control system's full pull passes it (the
            // real jet's crew holds it by the tones); an inlet off its schedule damages at most (inferred).
            if let Some(load) = self.load.filter(|_| rolling) {
                g = g.max(limits::g_stress(n, lim, load.rolling, false).min(Stress::Over));
            }
            if let Some(p) = self.jet.emergencies {
                g = g.max(limits::g_stress(n, self.failures.em.inlet_g(p, lim), 1.0, false).min(Stress::Damage));
            }
            let v = limits::speed_stress(cas_kt, mach, &l);
            self.over_g += u32::from(g >= Stress::Over && self.g_stress < Stress::Over);
            self.over_speed += u32::from(v >= Stress::Over && self.v_stress < Stress::Over);
            (self.g_stress, self.v_stress) = (g, v);
            let worst = if g > v { g } else { v };
            if worst > self.structure {
                self.structure = worst;
            }
            if worst == Stress::Failure && !self.no_crashes {
                self.crashed = Some(Crash::Structure);
            }
        }
        // The gear down or moving (its doors open) past its speed.
        self.gear_overspeed |= self.gear < GEAR_UP && limits::gear_over(cas_kt, mach, &l);
        // The main tyres on the runway past their ground speed burst; the brakes take up their braking's power.
        let b = &self.body;
        let gs = b.att.rotate(b.vel);
        let gs = gs.x.hypot(gs.y);
        let loads = if self.gear < GEAR_UP { self.jet.gear_loads(b, ground_z) } else { [0.0; 3] };
        let mut watts = [0.0; 2];
        let brake = self.wheels(&self.controls).brake;
        // An autopilot loop's braking keeps its brakes cool: the AI's jets and a guided landing have no hot brakes.
        let kept_cool = self.jet.brake_heat.filter(|_| self.ap_flying).map_or(f64::INFINITY, |h| 0.95 * h.hot);
        let taken = self.brakes.energy();
        for (n, &load) in loads.iter().enumerate().skip(1) {
            if load > 0.0 && gs * 1.943844 > l.tyre_kt && self.jet.gear.up != Some(n) {
                self.jet.gear.burst[n] = true;
            }
            if !self.jet.gear.burst[n] && taken[n - 1] < kept_cool {
                watts[n - 1] = super::gear::TYRES.braking * brake * load * gs;
            }
        }
        self.brakes.step(watts, dt);
        // What the hot brakes do to their wheels, in the player's hands (an autopilot loop's jet stays whole).
        if let Some(h) = self.jet.brake_heat.filter(|_| !self.ap_flying) {
            let i = limits::Wheels { on_ground: self.on_ground, still: gs < 0.5, parked: self.parking_brake };
            for (n, down) in self.brakes.heat(h, &i, dt).into_iter().enumerate() {
                self.jet.gear.burst[n + 1] |= down;
            }
        }
    }

    /// The player's load aboard, each station's store's weapon type (0 empty): the limits it adds on a jet with them
    /// ([`limits::Carriage`]). An AI jet keeps its own limits (never set).
    pub fn set_load(&mut self, types: &[i32]) {
        self.load = self.jet.carriage.map(|c| c.of(types));
    }

    /// The limits with the load aboard.
    pub fn limits_now(&self) -> limits::Limits {
        self.jet.limits.with(self.load)
    }

    /// The jet's gear speed limit from its aircraft definition's `gear_limit`: calibrated airspeed kt and Mach.
    pub fn set_gear_limit(&mut self, kcas: f64, mach: f64) {
        self.jet.limits.gear = (kcas, mach);
    }

    /// What the limits have done so far.
    pub fn limits(&self) -> LimitsState {
        let x = self.xcg();
        LimitsState {
            structure: self.structure as u8,
            over_g: self.over_g,
            over_speed: self.over_speed,
            gear_overspeed: self.gear_overspeed,
            tyres_burst: self.jet.gear.burst.iter().filter(|&&b| b).count() as u32,
            brakes_left: self.brakes.left(self.brake_limit()),
            brake_energy: self.brakes.energy(),
            brake_hot: self.jet.brake_heat.map_or([false; 2], |h| self.brakes.hot(h)),
            wheel_fire: self.brakes.fire(),
            xcg: x,
            cg_aft: x > limits::XCG_AFT,
        }
    }

    /// The main wheels' places, left and right, ENU.
    pub fn main_wheels(&self) -> [Vec3; 2] {
        let b = &self.body;
        [1, 2].map(|n| enu(b.pos + b.att.rotate(self.jet.gear.struts[n].pos)))
    }

    /// The brakes' energy limit, J: the definition's ([`limits::BrakeHeat`]), else at 1.4 × the jet's reference weight
    /// (inferred: a heavy landing weight with stores aboard; [`limits::brake_limit`]).
    fn brake_limit(&self) -> f64 {
        self.jet.brake_heat.map_or_else(
            || limits::brake_limit(&self.jet.limits, 1.4 * (self.empty_kg + self.jet.fuel_lb * LB)),
            limits::heat_limit,
        )
    }

    /// Touchdowns and crashes: a gear-down touchdown inside the landing limits counts as a landing; outside them,
    /// with the gear up, the c.g. reaching the runway, or the tail meeting it at any time ([`SixDof::tail_on_ground`]:
    /// an over-rotation on the take-off roll too), it is a crash. The limits are the original model's real set
    /// ([`crate::aircraft::landing_limits`], Better physics `landing_limits`: sink 4 m/s, tail strike 15°, nose-down 5°,
    /// roll 10°, slope 10°; modern-iaf/docs/flight-model.md §9.12).
    fn check_ground(&mut self, was_on_ground: bool, gear_down: bool, ground_z: f64) {
        let b = &self.body;
        let height = ground_z - b.pos.z;
        let (roll, pitch, _) = b.att.euler();
        let v = b.att.rotate(b.vel);
        let sink = v.z;
        let flags = self.ground_flags.unwrap_or(0);
        let touched = self.on_ground || height < self.jet.gear.struts[0].pos.z;
        let crash = if height < 0.5 || (!gear_down && height < self.jet.gear.struts[0].pos.z - 0.3) {
            Some(Crash::Landing)
        } else if self.tail_on_ground(ground_z) {
            Some(Crash::TailStrike)
        } else if self.ground_obstacle && touched {
            // Scenery under the jet (a roof, a tree top) met at any speed (as the original's).
            Some(Crash::Scenery)
        } else if self.on_ground && flags & crate::aircraft::SURFACE_WATER != 0 {
            Some(Crash::Water)
        } else if self.on_ground && flags & crate::aircraft::SURFACE_ROUGH != 0 && v.x.hypot(v.y) > 25.736 {
            // Rough ground above 25.7 m/s (the original's limit).
            Some(Crash::RoughGround)
        } else if self.on_ground && !was_on_ground {
            let gear_moving = self.gear.abs() >= 1e-5;
            let real = !self.ap_landing;
            let crash = crate::aircraft::landing_limits(
                pitch as f32,
                roll as f32,
                -sink as f32,
                self.ground_normal_z,
                gear_moving,
                self.easy_landing,
                real,
            );
            if crash.is_none() && self.t > 1.0 {
                self.landings += 1;
                if crate::aircraft::hard_landing(-sink as f32, self.easy_landing, real) {
                    self.hard_landings += 1;
                }
            }
            crash
        } else {
            None
        };
        if !self.no_crashes {
            self.crashed = crash;
        }
    }

    /// The tail meets the runway at `ground_z`, at any time, on the wheels or not (the jet's `tail_strike`: its point
    /// on the line `deg` up from the main wheels' bottoms with the jet standing on its struts at its weight, as a
    /// pitch on the ground is measured; × 2 with Easy landing, as the touchdown's tail-strike limit). A firmer
    /// press than the standing one strikes at a lower pitch. A jet without one: false.
    fn tail_on_ground(&self, ground_z: f64) -> bool {
        let Some(t) = self.jet.tail_strike else { return false };
        let deg = if self.easy_landing { 2.0 * t.deg } else { t.deg };
        let gear = &self.jet.gear;
        let sag = gear.static_sag(self.mass() * G).map_or(0.0, |s| s[1]);
        let main = gear.struts[1].pos;
        let p = Vec3::new(main.x - t.aft_m, 0.0, main.z - sag - t.aft_m * deg.to_radians().tan());
        self.jet.gear.depth(self.body.pos + self.body.att.rotate(p), ground_z) > 0.0
    }

    /// The state in the game's frame.
    pub fn state(&self) -> State {
        let b = &self.body;
        let (roll, pitch, heading) = b.att.euler();
        let v = enu(b.att.rotate(b.vel));
        let alt = -b.pos.z;
        let (_, _, sound) = atmosphere(alt);
        let alpha = b.alpha();
        let power = self.engine.power;
        let g = -self.accel_g.z;
        let (max_g, _) = self.jet.g_limits;
        // The jet's α limit less the F-16's (the F-35I's 50°: the warning and the deep-stall flag move with it).
        let sh = self.jet.alpha_max - super::fcs::F16_ALPHA_MAX;
        let stalled = !self.on_ground && !(-5.0..=29.0 + sh).contains(&alpha.to_degrees());
        State {
            time: self.t,
            position: enu(b.pos),
            velocity: [v.x as f32, v.y as f32, v.z as f32],
            speed: b.speed() as f32,
            mach: (b.speed() / sound) as f32,
            forward: enu(b.att.rotate(Vec3::new(1.0, 0.0, 0.0))),
            right: enu(b.att.rotate(Vec3::new(0.0, 1.0, 0.0))),
            up: enu(b.att.rotate(Vec3::new(0.0, 0.0, -1.0))),
            pitch: pitch as f32,
            roll: roll as f32,
            heading: heading.rem_euclid(std::f64::consts::TAU) as f32,
            alpha: alpha as f32,
            beta: b.beta() as f32,
            g: g as f32,
            rpm: self.rpm(),
            throttle: self.controls.throttle,
            afterburner: if power > 75.0 {
                2
            } else if power > 50.0 {
                1
            } else {
                0
            },
            thrust_n: self.thrust_n as f32,
            fuel_kg: self.fuel_kg() as f32,
            mass_kg: self.mass() as f32,
            // Out of the control system's range (T.O. 1F-16A-1: recovery is "AOA within −5 to +25 degrees"; above
            // 29° its limiters give way to the yaw-rate limiter): stalled above 29° or below −5° in the air.
            stalled,
            buffet: alpha.to_degrees() > 15.0 && !self.on_ground,
            // The AoA warning measure: 0 below the 25° limiter, rising to the original's 1.2 at 30° (inferred).
            drag_x: ((alpha.to_degrees() - 25.0 - sh) / 5.0 * 1.2).clamp(0.0, 1.2) as f32,
            over_g: g > max_g,
            on_ground: self.on_ground,
            // A spin: stalled and turning about the vertical faster than 35 deg/s (inferred: half the 70–100 deg/s the
            // manual gives an upright F-16 spin).
            spinning: stalled && b.att.rotate(b.omega).z.abs().to_degrees() > 35.0,
            deep_stall: alpha.to_degrees() > 45.0 + sh && !self.on_ground,
            tornado: false,
            end_worlds: 0,
            gear: self.gear,
            crashed: self.crashed,
            landings: self.landings,
            hard_landings: self.hard_landings,
        }
    }

    /// The engine's RPM, %: running, from its power; a start or a run-down in progress, the sequence's; a stopped
    /// engine (its sequence long done) none.
    fn rpm(&self) -> f32 {
        if self.engine_on {
            self.surged_rpm(RIGHT, 60.0 + 40.0 * (self.engine.power / 50.0).min(1.0))
        } else if self.start_seq.phase == Phase::Running {
            0.0
        } else {
            self.start_seq.rpm as f32
        }
    }

    /// The autopilot's view (as `Aircraft::ap_view`): position, velocity, acceleration, the flight-path attitude
    /// (velocity direction and bank), its rates.
    pub fn ap_view(&self) -> ApView {
        let s = self.state();
        let v = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
        let a = self.acc;
        let h2 = v.x * v.x + v.y * v.y;
        let turn = if h2 > 1e-6 { (a.x * v.y - a.y * v.x) / h2 } else { 0.0 };
        let s2 = h2 + v.z * v.z;
        let path = if h2 > 1e-6 && s2 > 1e-6 { (a.z * s2 - v.z * v.dot(a)) / (s2 * h2.sqrt()) } else { 0.0 };
        let heading = if h2 > 0.25 { v.x.atan2(v.y) as f32 } else { s.heading };
        let gamma = if s2 > 0.25 { (v.z / s2.sqrt()).asin() as f32 } else { s.pitch };
        let p = &self.params;
        ApView {
            t: self.t,
            pos: s.position,
            vel: v,
            acc: a,
            speed: s.speed,
            att: Euler { pitch: gamma, roll: s.roll, heading },
            rates: [path as f32, self.body.omega.x as f32, turn as f32],
            max_roll_rate: p.max_roll_rate,
            max_g: self.jet.g_limits.0 as f32,
            min_g: self.jet.g_limits.1 as f32,
            on_ground: s.on_ground,
            gear_down: self.controls.gear_down,
            flaps: self.controls.flaps > 0.0,
            brakes: self.controls.brakes,
            type_code: p.type_code,
            gear_clearance: self.gear_clearance,
            ground_height: self.ground_height,
            gear_speed_wait: p.gear_speed_wait,
            gear_wait: self.gear_wait(),
            stick_centre: [0.0, 0.0, 1.0],
            lift_factor: 1.0,
            // (Or the legs down with the handle up: a gear fault. By the handle alone the final had no speed to hold,
            // and an F-15I sank into the ground on idle.)
            final_speed: self
                .ap_speeds
                .filter(|_| (self.controls.gear_down || self.gear <= 0.0) && !s.on_ground)
                .map(|v| v.2),
            nose_pitch: Some(s.pitch),
            flare_pitch: self.jet.flare_pitch.map(|d| d.to_radians() as f32),
            overhead: self.jet.overhead,
            circuit: self.ap_speeds.filter(|_| !s.on_ground).map(|v| ((s.speed / v.0).powi(2), v.1)),
            sixdof: true,
            engines: self.jet.engines,
            nws_button: self.f15.is_some(),
        }
    }

    /// The true airspeed the landing waits for before the gear, m/s: 292 kt, or 8 kt under the load's own gear limit
    /// ([`limits::Load`]) at this height.
    fn gear_wait(&self) -> f32 {
        let kcas = self.limits_now().gear.0 - 8.0;
        let tas = kcas / 1.943844 * (1.225 / atmosphere(-self.body.pos.z).0).sqrt();
        tas.min(crate::aircraft::GEAR_WAIT as f64) as f32
    }

    /// The Mach number through the air.
    fn mach_now(&self) -> f64 {
        let b = &self.body;
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(self.wind), ..*b });
        flow.v / atmosphere(-b.pos.z).2
    }

    /// While an autopilot loop flies it: the corner speed at its weight and height (m/s), where the wing's lift at the
    /// jet's α limit reaches its g limit; below it the wing gives (V / corner)² of the g limit (the BFM's turn,
    /// docs/ai.md §18.2).
    pub fn corner_speed(&self) -> Option<f32> {
        self.ap_speeds.map(|v| v.3 * (self.jet.g_limits.0 as f32).sqrt())
    }

    /// An autopilot loop starts or stops flying the jet (the autopilot's `stores_trim` hook): while it flies, the
    /// stick is a linear g and roll-rate command, as the autopilot reads [`SixDof::ap_view`].
    pub fn set_ap_flying(&mut self, on: bool) {
        self.ap_flying = on;
        if on {
            self.parking_brake = false; // the autopilot taxies: the pilot's hand releases it (inferred)
        }
    }

    /// The autopilot's taxi pivot turn (motion 0x16) to the heading `target` (rad), None to end it: the 6-DoF turns
    /// on its wheels ([`SixDof::wheels`]) where the original model flies a scripted 30 m arc
    /// (`Aircraft::set_pivot`).
    pub fn set_pivot(&mut self, target: Option<f32>) {
        self.pivot = target.map(|h| h as f64);
    }

    /// The wheels this frame: the pilot's brakes and nose-wheel steering (the rudder), or during a taxi pivot the
    /// autopilot's turn: the nose wheel steered toward the target heading on the original's 30 m turn radius, wider
    /// where the side grip cannot hold that radius at the speed (half of it used), and braked down to the speed
    /// that radius allows, straight: a braked main tyre keeps little side grip (the friction circle), and turning
    /// under full brakes ground-looped the jet backwards onto its tail (2026-11-16; all inferred).
    /// [`SixDof::wheels`] with hydraulic system B lost: the pedals' brakes on the accumulators ([`Failures::brakes`];
    /// the parking brake holds without using them, "use of the parking brake is preferred since brake/JFS accumulator
    /// fluid is not depleted" and it is "available until the brake/JFS accumulators deplete", T.O. GR1F-16CJ-1
    /// section I), the nose wheel castering (no steering; inferred: the strut is free
    /// without its actuator's pressure).
    /// The F-15's circuit A of the utility system lost: no brakes (the holding brake's too, inferred) and the nose
    /// wheel castering until the emergency brake/steering handle is pulled, then both on the JFS accumulator, kept
    /// charged by circuit B (TO 1F-15E-1 section I, "Emergency brake system"; p. 3-32).
    fn failed_wheels(&mut self, c: &Controls, hyd_b: bool, dt: f64) -> super::gear::Wheels {
        if self.jet.systems == jets::Systems::F15 {
            let mut w = self.wheels(c);
            if !hyd_b && !self.f15.is_some_and(|r| r.brakes.emer) {
                w.brake = 0.0;
                if self.pivot.is_none() {
                    (w.steer, w.castor) = (0.0, true);
                }
            }
            // The paddle switch held takes the utility pressure off the nose gear steering: none, or with the emergency
            // handle pulled all of the accumulators'; the handle alone, circuit A gone, steers sluggishly.
            if self.pivot.is_none() {
                match (self.f15.is_some_and(|r| r.brakes.emer), self.ap_panel.paddle) {
                    (false, true) => (w.steer, w.castor) = (0.0, true),
                    (true, false) if !hyd_b => w.steer *= SLUGGISH_STEER,
                    _ => {}
                }
            }
            // The JFS accumulators, charged by the utility system's circuit B.
            let charged = !self.failures.rls_off()[5] && self.f15_hyd().1;
            let pedal = if self.on_ground { self.brake } else { 0.0 };
            if let (Some(p), Some(r)) = (self.jet.emergencies, self.f15.as_mut()) {
                r.brakes.accumulator(&p.brakes, pedal, charged, dt);
            }
            return w;
        }
        let pedals = if c.brakes && self.on_ground { self.brake } else { 0.0 };
        let k = if self.parking_brake && self.failures.accumulator_s() > 0.0 {
            1.0
        } else {
            self.failures.brakes(pedals, dt)
        };
        let mut w = self.wheels(c);
        w.brake *= k;
        // The F-15E's emergency brake / steering handle: the steering kept on the JFS accumulator (TO 1F-15E-1).
        let emer = self.f15.is_some_and(|r| r.brakes.emer);
        if !hyd_b && !emer && self.pivot.is_none() {
            (w.steer, w.castor) = (0.0, true);
        }
        w
    }

    fn wheels(&self, c: &Controls) -> super::gear::Wheels {
        // The brakes' heat takes their braking away ([`limits::Brakes`]).
        let brake = self.brake * self.brakes.left(self.brake_limit());
        // The F-15E's anti-skid / pulser / emergency brakes and its two steering ranges. A loop that flies the jet holds
        // the button: its pedal is figured on the wheel's travel there ([`crate::autopilot::FOLLOW_NWS_DEG`]).
        let (brake, nws) = match &self.f15 {
            Some(r) if self.ap_flying => {
                (r.brakes.braking(brake), crate::autopilot::FOLLOW_NWS_DEG.min(self.jet.nws_deg))
            }
            Some(r) => (r.brakes.braking(brake), r.brakes.nws_deg(self.jet.nws_deg)),
            None => (brake, self.jet.nws_deg),
        };
        let steer = c.rudder as f64 * nws;
        let Some(target) = self.pivot.filter(|_| self.on_ground) else {
            let castor = c.rudder.abs() < NWS_ON_PEDAL && self.body.speed() >= NWS_TAXI_KT * 0.514444;
            return super::gear::Wheels { brake, steer, castor };
        };
        let s = &self.jet.gear.struts;
        let wheelbase = s[0].pos.x - s[1].pos.x;
        let v = self.body.speed();
        let grip = 0.5 * super::gear::TYRES.side * G;
        let tight = if self.f15.is_some() { PIVOT_RADIUS_F15 } else { PIVOT_RADIUS };
        let radius = tight.max(v * v / grip);
        let err = (target - self.body.att.euler().2 + std::f64::consts::PI).rem_euclid(std::f64::consts::TAU)
            - std::f64::consts::PI;
        let max = (wheelbase / radius).atan().to_degrees();
        let too_fast = v * v > grip * PIVOT_RADIUS * PIVOT_FAST;
        super::gear::Wheels {
            brake: if too_fast { 1.0 } else { brake },
            steer: if too_fast { 0.0 } else { (err.to_degrees() * 20.0).clamp(-max, max) },
            castor: false,
        }
    }

    /// Vmin(alt, g) of the loaded envelope (the autopilot's speeds).
    pub fn vmin(&self, alt: f32, g: f32) -> f32 {
        self.envelope.vmin(alt, g)
    }

    /// The control surfaces' positions (deg), for the part animation and the tests.
    pub fn surfaces(&self) -> Surfaces {
        self.surfaces
    }

    /// Puts the rigid body in state `b` (the tests' departures: in a zoom the control system keeps the jet out of a
    /// deep stall).
    pub fn set_body(&mut self, b: Body) {
        self.body = b;
    }

    pub fn body(&self) -> &Body {
        &self.body
    }
}

/// A level, wings-level trim: α and stabilator (deg), and the thrust it needs (N).
pub struct LevelTrim {
    pub alpha: f64,
    pub dh: f64,
    pub thrust_needed: f64,
    pub qbar: f64,
}

/// `jet` (as `af`) in level flight at `alt_m`, true speed `v`, with stores of drag index × 10⁻⁴ `stores_cd`: α and
/// the stabilator from the 1 g force and moment balance (Newton steps), the thrust from the x force; the flap on its
/// schedule.
pub fn level_trim(jet: &Jet, af: &super::body::Airframe, alt_m: f64, v: f64, stores_cd: f64) -> LevelTrim {
    let (rho, ps, sound) = atmosphere(alt_m);
    let qbar = 0.5 * rho * v * v;
    let w = af.mass * G;
    let mach = v / sound;
    let coeffs = |a: f64, dh: f64| {
        let s = Surfaces { dh, dlef: lef_schedule(a, qbar, ps), ..Surfaces::default() };
        let mut c = coefficients(&Flow { alpha: a, v, ..Flow::default() }, &s, af);
        jet.at_speed(&mut c, mach, a);
        add_drag(&mut c, jet.stores_dcd(stores_cd, mach), a);
        c
    };
    let (mut a, mut dh) = (2.0, 0.0);
    for _ in 0..30 {
        let r = |a: f64, dh: f64| {
            let c = coeffs(a, dh);
            (qbar * af.s * c.cz + w * a.to_radians().cos(), c.cm)
        };
        let (f0, g0) = r(a, dh);
        let (fa, ga) = r(a + 1e-4, dh);
        let (fd, gd) = r(a, dh + 1e-4);
        let (j11, j12, j21, j22) = ((fa - f0) / 1e-4, (fd - f0) / 1e-4, (ga - g0) / 1e-4, (gd - g0) / 1e-4);
        let det = j11 * j22 - j12 * j21;
        if det.abs() < 1e-12 {
            break;
        }
        let (a1, dh1) = (
            (a - (f0 * j22 - g0 * j12) / det).clamp(-5.0, 25.0),
            (dh - (g0 * j11 - f0 * j21) / det).clamp(-25.0, 25.0),
        );
        let done = (a1 - a).abs() < 1e-9 && (dh1 - dh).abs() < 1e-9;
        (a, dh) = (a1, dh1);
        if done {
            break;
        }
    }
    let thrust_needed = w * a.to_radians().sin() - qbar * af.s * coeffs(a, dh).cx;
    LevelTrim { alpha: a, dh, thrust_needed, qbar }
}

/// The top level speed (m/s) of `jet` at its reference weight at `alt_m` with stores of drag index × 10⁻⁴
/// `stores_cd`, full afterburner: from 150 m/s up, past the slow speeds where the jet cannot hold its height (the
/// back of the drag curve high up), the first speed where the maximum thrust no longer meets the level drag (1 m/s
/// steps).
pub fn top_speed(jet: &Jet, alt_m: f64, stores_cd: f64) -> f64 {
    let sound = atmosphere(alt_m).2;
    let max = |v: f64| Engine { power: 100.0 }.thrust(&jet.engine, v / sound, alt_m) * jet.engines as f64;
    let meets = |v: f64| max(v) >= level_trim(jet, &jet.airframe, alt_m, v, stores_cd).thrust_needed;
    let mut v = 150.0;
    while v < 900.0 && !meets(v) {
        v += 1.0;
    }
    if v >= 900.0 {
        return 150.0;
    }
    while v < 900.0 && meets(v) {
        v += 1.0;
    }
    v
}

/// The 1 g stall speed (m/s, true = calibrated at sea level) of `jet` at its reference weight, clean, power off: the
/// slowest level flight its lift holds at any α up to the control system's limit (`Jet::alpha_max`) with the
/// stabilator trimming the pitching moment within its ±25° (α in 0.25° steps; the flap on its schedule).
pub fn stall_speed(jet: &Jet) -> f64 {
    let (rho, ps, sound) = atmosphere(0.0);
    let af = &jet.airframe;
    let w = af.mass * G;
    let mut best = f64::INFINITY;
    for i in 0..=(jet.alpha_max * 4.0) as usize {
        let a = i as f64 * 0.25;
        let (mut v, mut dh, mut ok) = (100.0, 0.0, false);
        for _ in 0..30 {
            let qbar = 0.5 * rho * v * v;
            let c = |dh: f64| {
                let s = Surfaces { dh, dlef: lef_schedule(a, qbar, ps), ..Surfaces::default() };
                let mut c = coefficients(&Flow { alpha: a, v, ..Flow::default() }, &s, af);
                jet.own_drag(&mut c, v / sound, a);
                if let Some(n) = jet.nose_down {
                    c.cm += n.at(a);
                }
                c
            };
            let (c0, c1) = (c(dh), c(dh + 1e-3));
            dh -= c0.cm * 1e-3 / (c1.cm - c0.cm);
            let k = c(dh);
            let cl = k.cx * a.to_radians().sin() - k.cz * a.to_radians().cos();
            ok = cl > 0.0 && dh.abs() <= 25.0;
            if !ok {
                break;
            }
            v = (2.0 * w / (rho * af.s * cl)).sqrt();
        }
        if ok {
            best = best.min(v);
        }
    }
    best
}

/// The steady final of `jet` (at its weight) at `alt_m`: the true airspeed (m/s), the stabilator (deg) and the CL
/// that fly `alpha_deg` down a `glide_deg` path with the gear down (its drag 0.02, as figure 2-3's test), the flaps at
/// `dtef` and the speed brake at `dsb`, deg. The lift and the thrust's share balance the weight's: qS (CL + CD tan α)
/// = W (cos γ + sin γ tan α), the thrust being the drag less W sin γ.
pub fn approach_speed(jet: &Jet, alt_m: f64, alpha_deg: f64, glide_deg: f64, dtef: f64, dsb: f64) -> (f64, f64, f64) {
    let (rho, ps, sound) = atmosphere(alt_m);
    let af = &jet.airframe;
    let w = af.mass * G;
    let (sg, cg) = glide_deg.to_radians().sin_cos();
    let (sa, ca) = alpha_deg.to_radians().sin_cos();
    let (mut v, mut dh, mut cl) = (70.0, 0.0, 0.0);
    for _ in 0..40 {
        let qbar = 0.5 * rho * v * v;
        let c = |dh: f64| {
            let s = Surfaces { dh, dlef: lef_schedule(alpha_deg, qbar, ps), dsb, dtef, ..Surfaces::default() };
            let mut c = coefficients(&Flow { alpha: alpha_deg, v, ..Flow::default() }, &s, af);
            add_drag(&mut c, 0.02, alpha_deg);
            jet.own_drag(&mut c, v / sound, alpha_deg);
            c
        };
        let (c0, c1) = (c(dh), c(dh + 1e-3));
        dh -= c0.cm * 1e-3 / (c1.cm - c0.cm);
        let k = c(dh);
        cl = k.cx * sa - k.cz * ca;
        let cd = -k.cx * ca - k.cz * sa;
        v = (2.0 * w * (cg + sg * sa / ca) / (rho * af.s * (cl + cd * sa / ca))).sqrt();
    }
    (v, dh, cl)
}

/// Figure 66(b)'s travel → the game's throttle lever (the inverse of [`lever_to_travel`]).
fn travel_to_lever(travel: f64) -> f32 {
    let mil = MILITARY as f64;
    (if travel <= 0.77 { travel / 0.77 * mil } else { mil + (travel - 0.77) / 0.23 * (1.0 - mil) }) as f32
}

#[cfg(test)]
mod tests {
    use super::{EcsInputs, SB_MAX_UNITS, SixDof, probe_aoa};
    use crate::aircraft::Crash;
    use crate::sixdof::Flow;
    use crate::sixdof::{Quat, jets};
    use crate::{Envelope, Params, Start, Vec3};

    /// A touchdown on the 6-DoF meets the original model's real landing limits (`aircraft::landing_limits`): just
    /// inside and just outside each one, Easy landing ×2, the autopilot's landing the original's 40 m/s.
    #[test]
    fn touchdowns_meet_the_shared_landing_limits() {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let params = Params::from_section(ini.section("X").unwrap());
        let st = Start {
            position: Vec3::new(0.0, 0.0, 100.0),
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::new(0.0, 80.0, 0.0),
            airborne: true,
            engine_on: true,
        };
        let touch = |pitch: f64, roll: f64, sink: f64, tweak: &dyn Fn(&mut SixDof)| {
            let mut f = SixDof::start(params.clone(), Envelope::parse(b""), jets::all()[0], st);
            f.gear = 0.0;
            f.on_ground = true;
            f.body.att = Quat::from_euler(roll.to_radians(), pitch.to_radians(), 0.0);
            // The lower main wheel just on the runway (2 cm in), as at the touchdown's instant.
            let low = f.jet.gear.struts[1..].iter().map(|s| f.body.att.rotate(s.pos).z).fold(0.0, f64::max);
            f.body.pos = Vec3::new(0.0, 0.0, 0.02 - low);
            // Body velocity straight down the body z axis: at zero attitude that is the sink rate.
            f.body.vel = Vec3::new(0.0, 0.0, sink);
            tweak(&mut f);
            f.check_ground(false, true, 0.0);
            f.crashed
        };
        let none = &|_: &mut SixDof| {};
        assert_eq!(touch(5.0, 0.0, 3.9, none), None);
        assert_eq!(touch(0.0, 0.0, 4.1, none), Some(Crash::SinkRate));
        assert_eq!(touch(14.9, 0.0, 0.0, none), None);
        assert_eq!(touch(15.1, 0.0, 0.0, none), Some(Crash::TailStrike));
        assert_eq!(touch(-4.9, 0.0, 0.0, none), None);
        assert_eq!(touch(-5.1, 0.0, 0.0, none), Some(Crash::Landing));
        assert_eq!(touch(0.0, 9.9, 0.0, none), None);
        assert_eq!(touch(0.0, -10.1, 0.0, none), Some(Crash::Landing));
        assert_eq!(touch(0.0, 0.0, 0.0, &|f| f.ground_normal_z = 11f32.to_radians().cos()), Some(Crash::Landing));
        let easy = &|f: &mut SixDof| f.easy_landing = true;
        assert_eq!(touch(0.0, 19.9, 7.9, easy), None);
        assert_eq!(touch(0.0, 0.0, 8.1, easy), Some(Crash::SinkRate));
        assert_eq!(touch(0.0, 0.0, 10.0, &|f| f.ap_landing = true), None, "the autopilot: the original's limits");
        assert_eq!(touch(0.0, 0.0, 30.0, &|f| f.no_crashes = true), None);
    }

    /// On the take-off roll (no touchdown), the main wheels on the runway: a normal rotation, 13° with the struts
    /// pressed 5 cm past their standing sag, keeps the tail off it; past the jet's `tail_strike` angle the tail meets
    /// it, a crash. The Barak, the Sufa and the Adir, from their airframe definitions.
    #[test]
    fn the_tail_meeting_the_runway_is_a_crash() {
        let rolling = |jet: jets::Jet, pitch: f64, press: f64| {
            let mut f = airborne(jet);
            (f.gear, f.on_ground) = (0.0, true);
            f.body.att = Quat::from_euler(0.0, pitch.to_radians(), 0.0);
            let sag = f.jet.gear.static_sag(f.mass() * crate::units::G).unwrap()[1];
            let main = f.jet.gear.struts[1].pos - Vec3::new(0.0, 0.0, sag + press);
            f.body.pos = Vec3::new(0.0, 0.0, -f.body.att.rotate(main).z);
            f.check_ground(true, true, 0.0);
            f.crashed
        };
        let [barak, sufa, adir, _] = jets::all();
        for jet in [barak, sufa, adir] {
            let deg = jet.tail_strike.expect(jet.name).deg;
            assert_eq!(rolling(jet, 13.0, 0.05), None, "{}: a normal rotation", jet.name);
            assert_eq!(rolling(jet, deg - 0.2, 0.0), None, "{}", jet.name);
            assert_eq!(rolling(jet, deg + 0.2, 0.0), Some(Crash::TailStrike), "{}: tail down", jet.name);
        }
        assert_eq!(barak.tail_strike.unwrap().deg, 15.0, "the F-16 manual's 15°");
    }

    /// The Ra'am (`jets::all()[3]`).
    fn raam() -> jets::Jet {
        jets::all().into_iter().find(|j| j.engines == 2).unwrap()
    }

    #[test]
    fn a_twin_at_equal_throttles_is_the_single_formula_exactly() {
        // Both engines alike: the thrust and the fuel flow are the one-engine formula × 2, bit for bit, and no yaw.
        use crate::sixdof::jets::Split;
        let jet = raam();
        let mut f = airborne(jet);
        for _ in 0..240 {
            f.step(1.0 / 60.0);
        }
        let e = f.engine;
        assert_eq!(e, f.engine2);
        let b = f.body;
        let alt = -b.pos.z;
        let mach = b.speed() / crate::atmosphere::air(alt as f32).sound as f64;
        let t = e.thrust(&jet.engine, mach, alt);
        let split = Split { on: [true; 2], ..Default::default() };
        let ts = split.thrust(&jet, &[e, e], mach, alt);
        assert_eq!(ts[0] + ts[1], t * jet.engines as f64);
        assert_eq!(e.fuel_flow(&jet.engine, ts[0], mach, alt), e.fuel_flow(&jet.engine, ts[1], mach, alt));
        let c = crate::sixdof::jets::Controls { engine_on: true, thrust_k: 1.0, ..Default::default() };
        let (fa, ma, _) = jet.forces(&b, &c, &e, 1.0e6, &Default::default());
        let (fb, mb, _) = jet.forces_split(&b, &c, &[e, e], &split, 1.0e6, &Default::default());
        assert_eq!((fa, ma), (fb, mb));
        assert_eq!(jet.airframe(&e), jet.airframe_split(&[e, e]));
    }

    #[test]
    fn the_raams_cautions_and_its_fire_push_light() {
        // Airborne with every system up: no caution. The L ENG FIRE push-light cuts the left engine's fuel: it winds
        // down and its oil pressure, its generator and its utility pump light their cautions and ENGINE and HYD.
        let mut f = airborne(raam());
        for _ in 0..120 {
            f.step(1.0 / 60.0);
        }
        assert_eq!(f.cautions15(), Vec::<&str>::new());
        assert!(f.set_switch("fire_push_l", 1));
        assert_eq!(f.switch("fire_push_l"), 1);
        for _ in 0..60 * 60 {
            f.step(1.0 / 60.0);
        }
        assert!(!f.engine2_on && f.engine_on);
        let c = f.cautions15();
        for l in ["L OIL PRESS", "L GEN", "ENGINE"] {
            assert!(c.contains(&l), "{l} in {c:?}");
        }
        assert!(!c.contains(&"R OIL PRESS") && !c.contains(&"R GEN"), "{c:?}");
        // The push-light pressed refuses the JFS's crank of its engine, as ENG MASTER OFF does.
        assert_eq!(f.start_step("starter_l"), Err("fire_push"));
    }

    #[test]
    fn one_engine_out_yaws_toward_it_and_halves_the_thrust() {
        let jet = raam();
        let mut f = airborne(jet);
        f.step(1.0 / 60.0);
        let both = f.thrust_n;
        // The left's throttle to OFF: its fuel cut, it winds down; the thrust is the right's alone and the nose
        // swings left.
        assert!(f.set_switch("throttle_l", 0));
        assert_eq!(f.switch("throttle_l"), 0);
        for _ in 0..60 {
            f.step(1.0 / 60.0);
        }
        assert!(!f.engine2_on && f.engine_on);
        assert!(f.thrust_n < 0.6 * both, "{} of {both}", f.thrust_n);
        let r = f.body.att.rotate(f.body.omega).z;
        assert!(r < 0.0, "yaw rate {r}: toward the dead left engine");
        let v = f.engines();
        assert!(!v[0].running && v[1].running && v[0].fuel_flow_pph == 0.0 && v[1].fuel_flow_pph > 0.0);
    }

    #[test]
    fn a_raam_throttle_held_apart_for_the_airstart() {
        // TO 1F-15E-1 p. 3-14: the restart with the throttle at mid-range; then held at IDLE while the other flies.
        // Hands off on one engine the jet dives into the ground in about 20 s (and a crashed jet no longer steps), so
        // the flight is held where it started: only the engines move.
        let mut f = airborne(raam());
        f.controls.throttle = 0.9;
        let held = f.body;
        let run = |f: &mut SixDof, s: f64| {
            (0..(s * 60.0) as usize).for_each(|_| {
                f.step(1.0 / 60.0);
                f.body = held;
            });
            assert!(f.crashed.is_none());
        };
        assert!(f.set_switch("throttle_r", 0));
        run(&mut f, 3.0);
        assert_eq!(f.switch("throttle_r"), 0);
        assert!(f.set_switch("throttle_mid_r", -1));
        assert_eq!(f.switch("throttle_r"), 2, "OFF straight to mid-range");
        run(&mut f, 20.0);
        assert_eq!(f.start_seq.phase, crate::sixdof::start::Phase::Running, "relit");
        let mid = f.engine.power;
        assert!(f.engine2.power > mid + 10.0, "{mid} {}", f.engine2.power);
        assert!(f.set_switch("throttle_mid_r", -1));
        assert_eq!(f.switch("throttle_r"), 1);
        run(&mut f, 10.0);
        assert!(f.engine.power < 0.5 * mid, "held at IDLE: {} mid {mid}", f.engine.power);
        // The throttle control back to idle takes both levers again.
        f.controls.throttle = 0.0;
        run(&mut f, 0.1);
        f.controls.throttle = 0.5;
        run(&mut f, 10.0);
        assert_eq!(f.lever_stop, [0, 0]);
        assert!((f.engine.power - f.engine2.power).abs() < 1.0);
    }

    #[test]
    fn the_f15s_cas_and_ratio_failures() {
        use super::Failure;
        use crate::sixdof::fcs::{RATIO_EMERG, RATIO_FAILED};
        let run = |f: &mut SixDof, s: f64| (0..(s * 60.0) as usize).for_each(|_| f.step(1.0 / 60.0));
        for jet in [raam(), crate::sixdof::jets::baz()] {
            // The pitch axis drops and takes roll (TO 1F-15E-1 p. 1-29); a RESET holds once the fault is over.
            let mut f = airborne(jet);
            f.failures.start(Failure::Cas(0));
            run(&mut f, 0.5);
            assert_eq!(f.f15().unwrap().cas.engaged, [false, false, true]);
            let c = f.cautions15();
            assert!(["CAS PITCH", "CAS ROLL", "FLT CONTR"].iter().all(|l| c.contains(l)) && !c.contains(&"CAS YAW"));
            for (after, held) in [(1.0, false), (31.0, true)] {
                run(&mut f, after);
                for name in ["cas_pitch", "cas_roll"] {
                    f.set_switch(name, 0);
                    f.set_switch(name, 1);
                }
                run(&mut f, 0.1);
                assert_eq!(f.f15().unwrap().cas.engaged, [held, held, true], "{} after {after} s", jet.name);
            }
            // The yaw axis: roll goes too, LAT STK LMT with it (p. 3-25).
            let mut f = airborne(jet);
            f.failures.start(Failure::Cas(2));
            run(&mut f, 0.5);
            let c = f.cautions15();
            assert!(["CAS YAW", "CAS ROLL", "LAT STK LMT"].iter().all(|l| c.contains(l)), "{c:?}");
            // A failed pitch ratio reads low; EMERG brings it to 0.3 to 0.5, its caution on.
            let mut f = airborne(jet);
            f.failures.start(Failure::Ratio(0));
            run(&mut f, 0.5);
            assert_eq!(f.ratios15().unwrap().0, RATIO_FAILED);
            assert!(f.cautions15().contains(&"PITCH RATIO"));
            f.set_switch("pitch_ratio", 0);
            assert_eq!(f.ratios15().unwrap().0, RATIO_EMERG);
            assert!(f.cautions15().contains(&"PITCH RATIO"));
            let mut f = airborne(jet);
            f.failures.start(Failure::Ratio(1));
            run(&mut f, 0.5);
            assert!(f.cautions15().contains(&"ROLL RATIO"));
        }
    }

    #[test]
    fn the_raams_lesson_failures_in_its_own_terms() {
        use super::Failure;
        // TO 1F-15E-1 p. 3-23: one generator, the other carries the jet; both, the emergency generator holds the
        // displays in the air; with its AUTO failed they go dark until EMER GEN at MAN.
        let run = |f: &mut SixDof, s: f64| (0..(s * 60.0) as usize).for_each(|_| f.step(1.0 / 60.0));
        let mut f = airborne(raam());
        f.failures.start(Failure::GenMain);
        run(&mut f, 2.0);
        assert_eq!(f.twin_sys.power.gen_on, [true, false]);
        assert!(f.twin_sys.power.emer_gen && f.power() == 2);
        let mut f = airborne(raam());
        f.failures.start(Failure::GenBoth);
        run(&mut f, 2.0);
        assert!(f.twin_sys.power.emer_gen && !f.twin_sys.power.main && f.power() == 2);
        let mut f = airborne(raam());
        f.failures.start(Failure::GenEpu);
        run(&mut f, 2.0);
        assert!(!f.twin_sys.power.emer_gen && f.power() == 0, "AUTO does not bring it: no power at all");
        assert!(f.cautions15().is_empty(), "no light without power");
        assert!(f.set_switch("emer_gen", 1));
        run(&mut f, 5.0);
        assert!(f.twin_sys.power.emer_gen && f.power() == 2, "MAN brings it and the displays");
        // PC1 lost: the speed brake still opens (it is on the utility system); UTL A lost: air closes it (p. 3-26).
        let mut f = airborne(raam());
        f.failures.start(Failure::HydA);
        f.sb_switch = Some(1);
        run(&mut f, 2.0);
        assert_eq!(f.twin_sys.hyd.pc1, 0.0);
        assert!(f.surfaces.dsb > 20.0, "{}", f.surfaces.dsb);
        f.failures.start(Failure::HydB);
        run(&mut f, 3.0);
        assert!(f.surfaces.dsb < 1.0, "{}", f.surfaces.dsb);
        // UTL A (p. 3-32): no brakes and a castering nose wheel until the emergency brake/steering handle.
        let mut f = on_runway(raam());
        f.failures.start(Failure::HydB);
        run(&mut f, 0.5);
        f.brake = 1.0;
        let c = crate::aircraft::Controls { brakes: true, ..f.controls };
        let w = f.failed_wheels(&c, f.failures.hyd_ok()[1], 0.1);
        assert!(w.brake == 0.0 && w.castor, "{w:?}");
        assert!(f.set_switch("emer_brake", 1));
        let w = f.failed_wheels(&c, f.failures.hyd_ok()[1], 0.1);
        assert!(w.brake > 0.0 && !w.castor, "{w:?}");
    }

    #[test]
    fn a_failed_f15_generator_comes_back_once_its_switch_is_cycled_after_the_fault() {
        let run = |f: &mut SixDof, s: f64| (0..(s * 60.0) as usize).for_each(|_| f.step(1.0 / 60.0));
        let cycle = |f: &mut SixDof| f.set_switch("gen_l", 0) && f.set_switch("gen_l", 1);
        for jet in jets::all().into_iter().filter(|j| j.engine_y > 0.0) {
            let mut f = airborne(jet);
            f.failures.start(super::Failure::GenMain);
            run(&mut f, 5.0);
            assert!(cycle(&mut f));
            run(&mut f, 0.1);
            assert_eq!(f.twin_sys.power.gen_on, [true, false], "{}: the fault is still there", jet.name);
            run(&mut f, super::super::failures::GEN_FAULT_S);
            assert_eq!(f.twin_sys.power.gen_on, [true, false], "{}: not by itself", jet.name);
            assert!(cycle(&mut f));
            run(&mut f, 0.1);
            assert_eq!(f.twin_sys.power.gen_on, [true, true], "{}", jet.name);
        }
    }

    #[test]
    fn the_f15s_emergency_gear_handle_lowers_the_gear_and_reset_gives_it_back() {
        let run = |f: &mut SixDof, s: f64| (0..(s * 60.0) as usize).for_each(|_| f.step(1.0 / 60.0));
        let mut f = airborne(raam());
        assert!(f.set_switch("alt_gear", 1));
        run(&mut f, 10.0);
        assert!(f.gear < 0.01 && f.switch("alt_gear") == 1, "the lever up, the handle pulled: {}", f.gear);
        assert!(f.set_switch("alt_gear", 0));
        run(&mut f, 10.0);
        assert!(f.gear > 0.9 * super::GEAR_UP && f.switch("alt_gear") == 0, "RESET: back to the lever: {}", f.gear);
        // With UTL A lost RESET leaves it where it is.
        f.failures.start(super::Failure::HydB);
        f.set_switch("alt_gear", 1);
        run(&mut f, 10.0);
        f.set_switch("alt_gear", 0);
        run(&mut f, 5.0);
        assert!(f.gear < 0.01, "{}", f.gear);
    }

    /// RESET on the ground with the lever UP: the gear stays down, and goes up as the jet leaves the ground.
    #[test]
    fn the_f15s_gear_never_goes_up_with_weight_on_it() {
        for jet in [raam(), jets::baz()] {
            let mut f = on_runway(jet);
            f.set_switch("alt_gear", 1);
            f.set_controls(crate::aircraft::Controls { gear_down: false, ..f.controls() });
            for _ in 0..60 {
                f.step(1.0 / 60.0);
            }
            f.set_switch("alt_gear", 0);
            for _ in 0..(5 * 60) {
                f.step(1.0 / 60.0);
            }
            assert!(f.on_ground && f.gear == 0.0 && f.crashed.is_none(), "{}: RESET, parked: {}", jet.name, f.gear);
            let c = crate::aircraft::Controls { throttle: 1.0, gear_down: false, brakes: false, ..f.controls() };
            f.parking_brake = false;
            for _ in 0..(40 * 60) {
                let s = f.state();
                let stick_y =
                    if s.speed > 80.0 { (0.15 * (12.0 - s.pitch.to_degrees())).clamp(-1.0, 1.0) } else { 0.0 };
                f.set_controls(crate::aircraft::Controls { stick_y, ..c });
                f.step(1.0 / 60.0);
                assert!(f.gear == 0.0 || !f.on_ground, "{}: the gear moves on the ground", jet.name);
            }
            assert!(f.crashed.is_none(), "{}: the take-off", jet.name);
            assert!(!f.on_ground && f.gear > 0.9 * super::GEAR_UP, "{}: up once airborne: {}", jet.name, f.gear);
        }
    }

    #[test]
    fn eng_contr_off_is_sec_and_the_master_cuts_the_fuel() {
        let jet = raam();
        let mut f = airborne(jet);
        f.controls.throttle = 1.0;
        for _ in 0..240 {
            f.step(1.0 / 60.0);
        }
        assert!(f.engine.power > 90.0 && f.engine2.power > 90.0);
        assert!(f.set_switch("eng_contr_r", 0));
        for _ in 0..240 {
            f.step(1.0 / 60.0);
        }
        assert!(f.engine.power <= 50.0 && f.engines()[1].sec, "SEC: no afterburner");
        assert!(f.set_switch("eng_master_l", 0));
        f.step(1.0 / 60.0);
        assert!(!f.engine2_on && f.engines()[0].phase == "rundown");
    }

    /// The F-16's ENG CONT at SEC (T.O. GR1F-16CJ-1 p. 1-37): no afterburner, 70 to 80 % of military thrust; PRI brings
    /// both back. The F-35I and the F-15s have no such switch.
    #[test]
    fn eng_cont_sec_takes_the_afterburner_and_a_quarter_of_mil() {
        let settle = |f: &mut SixDof, throttle: f32| {
            f.controls.throttle = throttle;
            for _ in 0..240 {
                f.step(1.0 / 60.0);
            }
            f.thrust_n
        };
        let mut seen = 0;
        for jet in jets::all() {
            let mut f = airborne(jet);
            if !matches!(jet.name, "F-16D Barak" | "F-16I Sufa") {
                assert_eq!(f.switch("eng_cont"), -1, "{}", jet.name);
                assert!(!f.set_switch("eng_cont", 1) && !f.engine_sec(), "{}", jet.name);
                continue;
            }
            seen += 1;
            let mil = settle(&mut f, super::MILITARY);
            settle(&mut f, 1.0);
            assert!(f.engine.power > 90.0, "{}: the afterburner in PRI", jet.name);
            assert!(f.set_switch("eng_cont", 1) && f.engine_sec() && f.switch("eng_cont") == 1);
            let sec = settle(&mut f, 1.0);
            assert!(f.engine.power <= 50.0, "{}: no afterburner in SEC: {}", jet.name, f.engine.power);
            assert!((0.65..0.85).contains(&(sec / mil)), "{}: SEC gives {:.2} of military", jet.name, sec / mil);
            assert!(f.set_switch("eng_cont", 0) && !f.engine_sec());
            settle(&mut f, 1.0);
            assert!(f.engine.power > 90.0, "{}: PRI gives it back", jet.name);
        }
        assert_eq!(seen, 2);
    }

    #[test]
    fn the_jfs_turns_the_right_then_the_left() {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let st = Start { velocity: Vec3::ZERO, airborne: false, engine_on: false, ..start_at_rest() };
        let mut f = SixDof::start(Params::from_section(ini.section("X").unwrap()), Envelope::parse(b""), raam(), st);
        f.set_ground_height(0.0);
        assert_eq!(f.start_step("main_power"), Ok(()));
        assert_eq!(f.start_step("starter"), Err("jfs_switch"), "the handle with the switch OFF");
        assert!(f.set_switch("jfs_switch", 1));
        assert_eq!(f.start_step("starter"), Ok(()));
        assert!(!f.left_seq.cranking());
        assert!(f.twin_sys.ext_connected, "a cold jet on the ground power unit");
        f.step(1.0 / 30.0);
        assert_eq!(f.power(), 0, "the GEN switches ON power nothing");
        let mut held = 0;
        for _ in 0..(90 * 30) {
            if f.switch("throttle_r") == 0 && f.rpm() as f64 >= f.lightoff_rpm() - 0.001 {
                held += 1; // a second at 18 %, then the right throttle alone to IDLE: the left does not follow
                if held > 30 {
                    assert_eq!(f.start_step("engine_r"), Ok(()));
                }
            }
            f.step(1.0 / 30.0);
        }
        assert!(f.engine_on && !f.engine2_on, "the right runs");
        assert!(f.twin_sys.jfs_run && !f.start_seq.cranking(), "the JFS runs free");
        assert_eq!(f.start_switch("starter", 0), Ok(()), "the key: the handle again, the left");
        assert!(f.twin_sys.jfs_switch);
        for _ in 0..(5 * 30) {
            f.step(1.0 / 30.0);
        }
        assert!(f.left_seq.cranking() && f.rpm2() > 5.0, "the JFS turns the left: {}", f.rpm2());
        assert_eq!(f.start_switch("starter", 0), Ok(()), "the key with the JFS turning an engine: the switch OFF");
        assert!(!f.twin_sys.jfs_switch && !f.left_seq.cranking(), "the switch OFF drops the engine it turned");
        assert_eq!(f.start_step("starter_l"), Err("jfs_switch"));
    }

    #[test]
    fn the_throttles_on_the_jfs_start_the_right_then_the_left() {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let st = Start { velocity: Vec3::ZERO, airborne: false, engine_on: false, ..start_at_rest() };
        let mut f = SixDof::start(Params::from_section(ini.section("X").unwrap()), Envelope::parse(b""), raam(), st);
        f.set_ground_height(0.0);
        assert_eq!(f.start_step("main_power"), Ok(()));
        assert_eq!(f.start_switch("starter", 0), Ok(()), "the key: the switch ON and the handle");
        let (mut lit, mut held) = (false, 0);
        for _ in 0..(180 * 30) {
            if !lit && f.rpm() as f64 >= f.lightoff_rpm() - 0.001 {
                held += 1; // the JFS holds at 18 %: a second there, then the throttles to IDLE
                if held > 30 {
                    lit = f.start_step("engine").is_ok();
                }
            }
            f.step(1.0 / 30.0);
        }
        assert!(lit && f.engine_on && f.engine2_on, "both run: {} {}", f.engine_on, f.engine2_on);
        assert_eq!((f.start_position("starter"), f.twin_sys.jfs_run), (1, false), "the switch stays ON, the JFS off");
    }

    #[test]
    fn the_start_command_starts_the_right_then_the_left() {
        let jet = raam();
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let st = Start { velocity: Vec3::ZERO, airborne: false, engine_on: false, ..start_at_rest() };
        let mut f = SixDof::start(Params::from_section(ini.section("X").unwrap()), Envelope::parse(b""), jet, st);
        f.set_ground_height(0.0);
        assert!(f.set_switch("gen_l", 0) && f.set_switch("gen_r", 0));
        assert_eq!(f.start_step("main_power"), Ok(()));
        assert_eq!(f.twin_sys.gens, [true; 2], "the main power key with both GEN OFF puts both ON");
        f.start_engine();
        let mut right_first = None;
        for i in 0..(180 * 30) {
            f.step(1.0 / 30.0);
            if right_first.is_none() && f.engine_on {
                right_first = Some((i, f.engine2_on));
            }
        }
        assert_eq!(right_first.map(|r| r.1), Some(false), "the right runs before the left starts");
        assert!(f.engine_on && f.engine2_on);
        assert_eq!(f.power(), 2);
        let p = f.twin_sys.power;
        assert!(p.gen_on == [true, true] && !p.emer_gen && !p.emer_bst_on);
        assert_eq!(f.twin_sys.hyd.utl, crate::sixdof::twin::UTL_L_PSI);
        // The JFS starts one engine at a time; a master OFF refuses the crank.
        assert!(f.start_step("cutoff_l").is_err());
        assert!(f.set_switch("eng_master_l", 0));
        f.step(1.0);
        assert_eq!(f.start_step("starter_l"), Err("eng_master"));
    }

    /// After the start command each throttle stands at idle: its first OFF cuts its engine, and only it.
    #[test]
    fn the_first_throttle_off_after_the_start_command_cuts_the_engine() {
        for jet in [raam(), jets::baz()] {
            for (sw, left) in [("throttle_l", true), ("throttle_r", false)] {
                let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
                let p = Params::from_section(ini.section("X").unwrap());
                let mut f = SixDof::start(p, Envelope::parse(b""), jet, start_at_rest());
                f.set_ground_height(0.0);
                f.start_engine();
                (0..180 * 30).for_each(|_| f.step(1.0 / 30.0));
                assert!(f.engine_on && f.engine2_on, "{}", jet.name);
                assert_eq!((f.switch("throttle_l"), f.switch("throttle_r")), (1, 1), "{}", jet.name);
                f.set_switch(sw, -1);
                f.step(1.0 / 30.0);
                assert_eq!((f.engine2_on, f.engine_on), (!left, left), "{} {sw}", jet.name);
            }
        }
    }

    fn start_at_rest() -> Start {
        Start {
            position: Vec3::ZERO,
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::ZERO,
            airborne: false,
            engine_on: false,
        }
    }

    fn airborne(jet: jets::Jet) -> SixDof {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let st = Start {
            position: Vec3::new(0.0, 0.0, 1000.0),
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::new(0.0, 120.0, 0.0),
            airborne: true,
            engine_on: true,
        };
        SixDof::start(Params::from_section(ini.section("X").unwrap()), Envelope::parse(b""), jet, st)
    }

    /// A touchdown inside the landing limits that sinks past the gear's design limit, 10 ft/s (3.05 m/s), counts as
    /// a hard landing (the game damages the gear, flag 7); just under it, a plain landing. Easy landing doubles it.
    #[test]
    fn a_hard_landing_past_10_ft_per_s_counts_for_the_gear() {
        let hard = |sink: f64, easy: bool| {
            let mut f = airborne(jets::all()[0]);
            f.t = 2.0;
            f.gear = 0.0;
            f.on_ground = true;
            f.easy_landing = easy;
            f.body.pos = Vec3::new(0.0, 0.0, -(f.jet.gear.struts[0].pos.z - 0.1).max(0.6));
            f.body.att = Quat::IDENTITY;
            f.body.vel = Vec3::new(0.0, 0.0, sink);
            f.check_ground(false, true, 0.0);
            assert_eq!((f.crashed, f.landings), (None, 1), "{sink}");
            f.state().hard_landings
        };
        assert_eq!(hard(3.0, false), 0);
        assert_eq!(hard(3.1, false), 1);
        assert_eq!(hard(3.9, false), 1);
        assert_eq!((hard(6.0, true), hard(6.2, true)), (0, 1));
        assert!(!crate::aircraft::hard_landing(-3.9, false, false), "the original's limits: no hard landing");
    }

    /// Gear damage (7) holds the gear where it is: the lever no longer moves it.
    #[test]
    fn damaged_gear_ignores_the_lever() {
        let mut f = airborne(jets::all()[0]);
        f.gear = 0.0;
        f.set_damage(1 << 7, false);
        f.set_controls(crate::aircraft::Controls { gear_down: false, ..f.controls() });
        for _ in 0..240 {
            f.step(1.0 / 60.0);
        }
        assert_eq!(f.state().gear, 0.0);
        f.set_damage(0, false);
        for _ in 0..60 {
            f.step(1.0 / 60.0);
        }
        assert!(f.state().gear > 0.4, "{}", f.state().gear);
    }

    /// The SPD BRK switch (the player's): held aft the speed brake opens at 30 deg/s and stays where the switch is
    /// let go; forward closes it; with the switch the brake control opens nothing in the air, and the gear-down
    /// limit holds.
    #[test]
    fn speed_brake_switch_opens_while_held_and_closes() {
        let [barak, ..] = jets::all();
        let mut f = airborne(barak);
        f.sb_switch = Some(0);
        f.set_controls(crate::aircraft::Controls { brakes: true, ..f.controls() });
        let run = |f: &mut SixDof, sw: i8, s: f64| {
            f.sb_switch = Some(sw);
            for _ in 0..(s * 60.0) as usize {
                f.step(1.0 / 60.0);
            }
            f.surfaces().dsb
        };
        assert!(run(&mut f, 0, 1.0) < 0.1, "the brake control alone");
        let half = run(&mut f, 1, 1.0);
        assert!((half - 30.0).abs() < 2.0, "{half}");
        assert!((run(&mut f, 0, 1.0) - 30.0).abs() < 2.0, "let go: it stays");
        assert!((run(&mut f, 1, 3.0) - 60.0).abs() < 0.1, "held: fully open");
        assert!(run(&mut f, -1, 3.0) < 0.1, "forward: closed");
        f.gear = 0.0;
        f.set_controls(crate::aircraft::Controls { gear_down: true, ..f.controls() });
        assert!((run(&mut f, 1, 3.0) - 43.0).abs() < 0.1, "the gear-down limit");
    }

    /// Steps `f` for `s` seconds; the speed brake's opening then, deg.
    fn opening_after(f: &mut SixDof, s: f64) -> f64 {
        for _ in 0..(s * 60.0).round() as usize {
            f.step(1.0 / 60.0);
        }
        f.surfaces().dsb
    }

    /// The speed-brake key in the air: each press opens fully or closes, from any opening and at the press; the wheels
    /// are not braked; the gear-down limit, the switch and the damage hold.
    #[test]
    fn the_speed_brake_key_toggles_at_the_press_in_the_air() {
        for jet in jets::all().into_iter().chain([jets::baz()]) {
            let mut f = airborne(jet);
            f.sb_switch = Some(0);
            f.set_speed_brake_key(true);
            assert!(opening_after(&mut f, 0.1) > 1.0, "{}: at the press", jet.name);
            assert_eq!(f.brake, 0.0, "{}: no wheel brakes in the air", jet.name);
            f.set_speed_brake_key(false);
            assert!((opening_after(&mut f, 3.0) - 60.0).abs() < 0.1, "{}: let go, it opens on", jet.name);
            f.set_speed_brake_key(true);
            assert!(opening_after(&mut f, 3.0) < 0.1, "{}: the next press closes, however long", jet.name);
            f.set_speed_brake_key(false);
            assert!(opening_after(&mut f, 0.5) < 0.1, "{}: letting go does nothing", jet.name);
        }
        let mut f = airborne(jets::all()[0]);
        let press = |f: &mut SixDof| {
            f.set_speed_brake_key(true);
            f.set_speed_brake_key(false);
        };
        press(&mut f);
        opening_after(&mut f, 0.5);
        press(&mut f);
        assert!(opening_after(&mut f, 2.0) < 0.1, "pressed while it opens: closed");
        // Left partly open by a joystick's switch: a press closes it; the switch forward closes the key's opening.
        f.sb_switch = Some(1);
        opening_after(&mut f, 1.0);
        f.sb_switch = Some(0);
        press(&mut f);
        assert!(opening_after(&mut f, 2.0) < 0.1, "partly open: closed");
        press(&mut f);
        opening_after(&mut f, 1.0);
        f.sb_switch = Some(-1);
        opening_after(&mut f, 0.1);
        f.sb_switch = Some(0);
        assert!(opening_after(&mut f, 2.0) < 0.1, "the switch forward: closed for good");
        f.sb_switch = Some(-1);
        press(&mut f);
        assert!(opening_after(&mut f, 3.0) > 59.0, "the switch left forward: the key still opens");
        press(&mut f);
        opening_after(&mut f, 3.0);
        // Damaged on the way: it stays where it is, and the key does nothing.
        press(&mut f);
        opening_after(&mut f, 1.0);
        f.set_damage(1 << 5, false);
        let stays = opening_after(&mut f, 1.0);
        press(&mut f);
        assert!(stays > 20.0 && stays < 40.0 && (opening_after(&mut f, 1.0) - stays).abs() < 0.1, "{stays}");
        f.set_damage(0, false);
        press(&mut f);
        opening_after(&mut f, 3.0);
        f.gear = 0.0;
        f.set_controls(crate::aircraft::Controls { gear_down: true, ..f.controls() });
        press(&mut f);
        assert!((opening_after(&mut f, 3.0) - 43.0).abs() < 0.1, "the gear-down limit");
    }

    /// The speed-brake key on the ground, on every jet: held it brakes the wheels as the brake control does and leaves
    /// the speed brake as it is; a short press works the speed brake.
    #[test]
    fn the_speed_brake_key_brakes_the_wheels_on_the_ground() {
        for jet in jets::all().into_iter().chain([jets::baz()]) {
            let rolls = |key: bool, brakes: bool| {
                let mut f = on_runway(jet);
                f.sb_switch = Some(0);
                f.body.vel.x = 20.0;
                f.set_controls(crate::aircraft::Controls { brakes, throttle: 0.0, ..f.controls() });
                f.set_speed_brake_key(key);
                let open = opening_after(&mut f, 2.0);
                let speed = f.body.speed();
                f.set_speed_brake_key(false);
                assert!(open < 0.1 && opening_after(&mut f, 0.5) < 0.1, "{}: held, the speed brake moved", jet.name);
                speed
            };
            let (key, pedals, free) = (rolls(true, false), rolls(false, true), rolls(false, false));
            assert!(free - key > 2.0, "{}: {key} m/s braked, {free} free", jet.name);
            assert!((key - pedals).abs() < 0.05, "{}: {key} m/s by the key, {pedals} by the pedals", jet.name);
            let mut f = on_runway(jet);
            let mut press = |s: f64| {
                f.set_speed_brake_key(true);
                opening_after(&mut f, s);
                f.set_speed_brake_key(false);
                opening_after(&mut f, 3.0)
            };
            assert!(press(0.1) > 40.0, "{}: a short press opens", jet.name);
            assert!(press(1.0) > 40.0, "{}: held, it stays open", jet.name);
            assert!(press(0.1) < 0.1, "{}: a short press closes", jet.name);
        }
    }

    /// The key pressed in the air and held through the touchdown brakes the wheels once they are down, and letting go
    /// then leaves the speed brake open.
    #[test]
    fn the_speed_brake_key_held_through_the_touchdown() {
        let mut f = on_runway(jets::all()[0]);
        f.set_controls(crate::aircraft::Controls { brakes: false, throttle: 0.0, ..f.controls() });
        f.body.pos.z -= 0.6;
        f.body.vel = super::Vec3::new(60.0, 0.0, 0.0);
        f.step(1.0 / 60.0);
        f.step(1.0 / 60.0);
        assert!(!f.on_ground);
        opening_after(&mut f, 0.05);
        let before = f.brake;
        f.set_speed_brake_key(true);
        f.step(1.0 / 60.0);
        assert!(!f.on_ground && f.brake <= before, "in the air: no brakes");
        let open = opening_after(&mut f, 3.0);
        assert!(f.on_ground && f.brake > 0.9, "down: the wheels brake ({})", f.brake);
        f.set_speed_brake_key(false);
        assert!(open > 40.0 && (opening_after(&mut f, 1.0) - open).abs() < 0.1, "the speed brake stays open");
        assert_eq!(f.brake, 0.0);
    }

    /// The F-16's speed brake opens to 60°, to 43° with the main gear down and locked (T.O. 1F-16A-1 p. 1-118); the
    /// F-35I's surfaces have no gear-down limit (inferred).
    #[test]
    fn speed_brake_43_degrees_with_the_gear_down() {
        let open = |jet: jets::Jet, gear: f32| {
            let mut f = airborne(jet);
            f.gear = gear;
            let c = crate::aircraft::Controls { brakes: true, gear_down: gear == 0.0, ..f.controls() };
            f.set_controls(c);
            for _ in 0..240 {
                f.step(1.0 / 60.0);
            }
            f.surfaces().dsb
        };
        let [barak, sufa, adir, _] = jets::all();
        assert!((open(barak, 0.0) - 43.0).abs() < 0.1 && (open(sufa, 0.0) - 43.0).abs() < 0.1);
        assert!((open(barak, super::GEAR_UP) - 60.0).abs() < 0.1);
        assert!((open(adir, 0.0) - 60.0).abs() < 0.1);
    }

    /// `jet` standing on a runway heading north (ENU x = 0 the centreline), engine running, brakes on.
    fn on_runway(jet: jets::Jet) -> SixDof {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let st = Start {
            position: Vec3::ZERO,
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::ZERO,
            airborne: false,
            engine_on: true,
        };
        let mut f = SixDof::start(Params::from_section(ini.section("X").unwrap()), Envelope::parse(b""), jet, st);
        f.set_ground_height(0.0);
        for _ in 0..120 {
            f.step(1.0 / 60.0);
        }
        f
    }

    /// [`on_runway`] with `stores_kg` hung, settled on its struts.
    fn settled(jet: jets::Jet, stores_kg: f32) -> SixDof {
        let mut f = on_runway(jet);
        f.set_stores(stores_kg, 0.0, 0.0);
        for _ in 0..120 {
            f.step(1.0 / 60.0);
        }
        f
    }

    /// A pilot keeping the jet on the centreline with the pedals (rudder and nose-wheel steering) and the wings
    /// level with the stick: the controls for one frame (heading north, x = 0).
    fn centreline(f: &SixDof, throttle: f32, brakes: bool, pull: f32) -> crate::aircraft::Controls {
        let s = f.state();
        let hdg = (s.heading as f64 + std::f64::consts::PI).rem_euclid(std::f64::consts::TAU) - std::f64::consts::PI;
        let pedal = -(0.08 * s.position.x + 3.0 * hdg + f.body.omega.z);
        crate::aircraft::Controls {
            throttle,
            brakes,
            stick_y: pull,
            stick_x: (-2.0 * s.roll).clamp(-1.0, 1.0),
            rudder: pedal.clamp(-1.0, 1.0) as f32,
            gear_down: true,
            ..f.controls()
        }
    }

    /// The F-16's crosswind limit, 25 kt (secondary: modern-iaf/docs/flight-model.md §9.8): a maximum-power take-off
    /// and a landing roll from 140 kt to a stop in a 25 kt wind straight across the runway stay within 5 m of the
    /// centreline (a quarter of the runway's half width).
    #[test]
    fn crosswind_take_off_and_landing_track_the_centreline() {
        let [barak, sufa, ..] = jets::all();
        for jet in [barak, sufa] {
            let mut f = on_runway(jet);
            f.set_wind(25.0, 90.0);
            let (mut worst, mut kt) = (0.0f32, 0.0);
            for _ in 0..60 * 60 {
                let s = f.state();
                let pull = if s.speed as f64 > 150.0 * 0.514444 {
                    (0.15 * (12.0 - s.pitch.to_degrees())).clamp(-1.0, 1.0)
                } else {
                    0.0
                };
                f.set_controls(centreline(&f, 1.0, false, pull));
                f.step(1.0 / 60.0);
                let s = f.state();
                if !s.on_ground {
                    kt = s.speed as f64 / 0.514444;
                    break;
                }
                worst = worst.max(s.position.x.abs() as f32);
            }
            println!("{}: crosswind take-off, off the centreline at most {worst:.2} m, lift-off {kt:.0} kt", jet.name);
            assert!(kt > 100.0 && worst < 5.0, "{}: {worst} m", jet.name);

            let mut f = on_runway(jet);
            f.set_wind(25.0, 90.0);
            f.body.vel = Vec3::new(140.0 * 0.514444, 0.0, 0.0);
            let mut worst = 0.0f32;
            for i in 0..60 * 60 {
                f.set_controls(centreline(&f, 0.0, i > 120, 0.0));
                f.step(1.0 / 60.0);
                worst = worst.max(f.state().position.x.abs() as f32);
                if f.body.speed() < 1.0 {
                    break;
                }
            }
            println!("{}: crosswind landing roll, off the centreline at most {worst:.2} m", jet.name);
            assert!(f.body.speed() < 1.0 && f.crashed.is_none() && worst < 5.0, "{}: {worst} m", jet.name);
        }
    }

    /// Full right pedal on the runway, idle, no brakes, for 4 s from `kt`: the largest ground sideslip at the c.g. (deg,
    /// the path against the nose) and the mean yaw rate over the last second (deg/s).
    fn full_pedal(jet: jets::Jet, kt: f64) -> (f64, f64, f64) {
        let mut f = on_runway(jet);
        f.body.vel = Vec3::new(kt * 0.514444, 0.0, 0.0);
        let (mut slip, mut yaw, mut roll) = (0.0f64, 0.0, 0.0f64);
        for i in 0..240 {
            f.set_controls(crate::aircraft::Controls { throttle: 0.0, brakes: false, rudder: 1.0, ..f.controls() });
            f.step(1.0 / 60.0);
            let v = f.body.vel;
            if v.x > 0.5 {
                slip = slip.max(v.y.atan2(v.x).to_degrees().abs());
            }
            if i >= 180 {
                yaw += f.body.omega.z.to_degrees() / 60.0;
            }
            roll = roll.max(f.body.att.euler().0.to_degrees().abs());
        }
        (slip, yaw, roll)
    }

    /// Ground steering (the user's report, 2026-11-15: full pedal skidded the jet from about 60 kt, −6° of sideslip at
    /// 66 kt and −14° at 104 kt). At 6 kt full pedal turns the jet on the nose wheel's 32° (the kinematic yaw rate
    /// v · tan 32° / wheelbase within 25 %); at 30–140 kt it yaws hard (sideslip up to ~16°, the side grip 0.55) and
    /// the jet never tips: it leans under 10° (the struts' air-spring stiffness, `jets::STRUT_SAG`).
    #[test]
    fn full_pedal_steers_at_taxi_speed_and_never_tips() {
        for jet in jets::all().into_iter().take(3) {
            let (slip, yaw, _) = full_pedal(jet, 6.0);
            let wheelbase = jet.gear.struts[0].pos.x - jet.gear.struts[1].pos.x;
            let kinematic = (6.0 * 0.514444 * jet.nws_deg.to_radians().tan() / wheelbase).to_degrees();
            println!(
                "{}: full pedal at 6 kt: yaw {yaw:.1} deg/s (kinematic {kinematic:.1}), slip {slip:.1}°",
                jet.name
            );
            assert!((yaw / kinematic - 1.0).abs() < 0.25, "{}: {yaw} vs {kinematic}", jet.name);
            for kt in [30.0, 50.0, 66.0, 80.0, 100.0, 120.0, 140.0] {
                let (slip, yaw, roll) = full_pedal(jet, kt);
                println!("{}: full pedal at {kt} kt: slip {slip:.2}°, yaw {yaw:.2} deg/s, roll {roll:.1}°", jet.name);
                assert!(roll < 10.0, "{} at {kt} kt: rolled {roll}°", jet.name);
            }
        }
    }

    /// The autopilot's taxi pivot turns the 6-DoF on its wheels: from 10 m/s a 90° turn right ends within 10 s, the
    /// heading and the position moving smoothly (no jump), on about the original's 30 m radius.
    #[test]
    fn taxi_pivot_turns_on_the_wheels() {
        let mut f = on_runway(jets::all()[0]);
        f.body.vel = Vec3::new(10.0, 0.0, 0.0);
        f.set_controls(crate::aircraft::Controls { brakes: false, throttle: 0.0, ..f.controls() });
        f.set_pivot(Some(std::f32::consts::FRAC_PI_2));
        let (mut t, mut last) = (0.0, f.state());
        while (f.state().heading - std::f32::consts::FRAC_PI_2).abs() > 0.5f32.to_radians() && t < 10.0 {
            f.step(1.0 / 60.0);
            t += 1.0 / 60.0;
            let s = f.state();
            let turn = (s.heading - last.heading + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU)
                - std::f32::consts::PI;
            assert!(turn.abs() < 2f32.to_radians(), "a heading jump at {t:.2} s");
            assert!((s.position - last.position).length() < 0.5, "a position jump at {t:.2} s");
            last = s;
        }
        f.set_pivot(None);
        let s = f.state();
        println!(
            "taxi pivot: 90° in {t:.1} s, now {:.1} m east, {:.1} m north, heading {:.2}°, {:.1} m/s",
            s.position.x,
            s.position.y,
            s.heading.to_degrees(),
            s.speed
        );
        assert!(t < 10.0 && f.crashed.is_none(), "{t} s");
        assert!(s.position.x > 15.0 && s.position.x < 60.0, "{}", s.position.x);
    }

    /// A maximum-power take-off as the game's take-off lesson flies it: half back stick from the rotation speed on
    /// the wheels, then a 10° pitch hold. The runway rises `slope` m per metre north, and the game's frame gives the
    /// ground under the jet once per `dt`, as `terrain_view.gd` does. Returns the frames in which the
    /// weight-on-wheels state changed (s, kt, the new state) and the landings counted.
    fn rotation(jet: jets::Jet, stores_kg: f32, rotate_kt: f64, slope: f64, dt: f64) -> (Vec<(f64, f64, bool)>, u32) {
        let mut f = settled(jet, stores_kg);
        let (mut changes, mut was, mut t, mut off_at) = (Vec::new(), true, 0.0, None);
        while t < 90.0 && off_at.is_none_or(|o| t < o + 10.0) {
            let s = f.state();
            let kt = s.speed as f64 / 0.514444;
            let pull = if s.on_ground {
                if kt > rotate_kt { 0.5 } else { 0.0 }
            } else {
                (0.1 * (10.0 - s.pitch.to_degrees())).clamp(-0.3, 0.5)
            };
            f.set_controls(centreline(&f, 1.0, false, pull));
            f.set_ground_height((slope * f.body.pos.x) as f32);
            f.set_ground_slope(0.0, slope as f32);
            f.step(dt);
            t += dt;
            let on = f.state().on_ground;
            if on != was {
                changes.push((t, f.state().speed as f64 / 0.514444, on));
                off_at = off_at.or(Some(t));
            }
            was = on;
        }
        assert!(f.crashed.is_none(), "{}: crashed", jet.name);
        (changes, f.landings)
    }

    /// Weight on wheels changes once at lift-off (the Mac's `test_mvp`, 2026-11-18: the Adir's on-ground state
    /// dropped and came back during the roll and the rotation on Nevatim's runway, which falls 1.3 m in 100 m).
    /// Every jet, at its reference weight and with a mission's stores (the Sufa's 16.5 t: + 24 %), on a runway that
    /// is level, falls and rises 1.3 %, at 24 (the headless probe's) and 60 frames a second: one change, to
    /// airborne, past the rotation speed, and no landing counted.
    #[test]
    fn weight_on_wheels_changes_once_at_lift_off() {
        let mut bad = Vec::new();
        for (jet, rotate_kt) in jets::all().into_iter().zip([140.0, 155.0, 160.0, 150.0]) {
            for (heavy, slope, hz) in [false, true]
                .into_iter()
                .flat_map(|h| [0.0, -0.013, 0.013].map(|s| (h, s)))
                .flat_map(|(h, s)| [24.0, 60.0].map(|hz| (h, s, hz)))
            {
                let stores = if heavy { 0.24 * jet.airframe.mass } else { 0.0 };
                let (changes, landings) = rotation(jet, stores as f32, rotate_kt, slope, 1.0 / hz);
                let once = matches!(changes[..], [(_, kt, false)] if kt >= rotate_kt);
                println!(
                    "{} +{stores:.0} kg, slope {slope}, {hz} Hz: {} changes, first {:.1?}, landings {landings}",
                    jet.name,
                    changes.len(),
                    changes.first()
                );
                if !once || landings != 0 {
                    bad.push((jet.name, stores, slope, hz, changes.len(), landings));
                }
            }
        }
        assert!(bad.is_empty(), "{bad:.1?}");
    }

    #[test]
    fn probe_rests_at_taxi_speed_and_follows_in_flight() {
        let mut a = 0.0;
        for _ in 0..60 {
            a = probe_aoa(a, 45.0, 10.0, 1.0 / 30.0); // a near-zero flow vector at 10 kt
        }
        assert_eq!(a, 0.0);
        for _ in 0..60 {
            a = probe_aoa(a, 8.0, 150.0, 1.0 / 30.0);
        }
        assert!((a - 8.0).abs() < 0.01, "{a}");
        let step = probe_aoa(0.0, 8.0, 150.0, 1.0 / 30.0);
        assert!(step > 0.0 && step < 1.2, "lagged: {step}");
    }

    /// Ground steering released (the user, 2026-11-17: after a turn on the pedals the jet "keeps moving after I
    /// release", turning). Taxiing at 10 and 20 kt, full pedal for 2 s, then the pedals centred: the nose wheel is
    /// straight at once (not castoring), and the yaw rate falls as fast as the tyres' side grip turns the jet's yaw
    /// momentum: under 20 % of its value 2 s later at 10 kt, under 35 % at 20 kt, and under 0.5 deg/s 5 s later; the
    /// same with a mission's stores (+ 24 % weight: it stops a little sooner).
    /// Before, a castoring nose wheel let the Sufa still turn at 13 deg/s 2 s after release at 10 kt (2.6 deg/s 6 s
    /// after).
    #[test]
    fn centred_pedals_stop_the_ground_turn() {
        let dt = 1.0 / 60.0;
        for jet in jets::all() {
            for (kt, share, stores) in [(10.0, 0.2, 0.0), (20.0, 0.35, 0.0), (10.0, 0.2, 0.24), (20.0, 0.35, 0.24)] {
                let mut f = settled(jet, (stores * jet.airframe.mass) as f32);
                // The F-15E taxies its turns in the manoeuvring range (the nose gear steering button).
                f.set_switch("nws_high", 1);
                f.body.vel = Vec3::new(kt * 0.514444, 0.0, 0.0);
                let mut at = [0.0f64; 4];
                for i in 0..7 * 60 {
                    let rudder = if i < 120 { 1.0 } else { 0.0 };
                    f.set_controls(crate::aircraft::Controls { throttle: 0.0, brakes: false, rudder, ..f.controls() });
                    if i == 120 {
                        let w = f.wheels(&f.controls());
                        assert!(w.steer == 0.0 && !w.castor, "{}: the nose wheel at release {w:?}", jet.name);
                    }
                    f.step(dt);
                    if let Some(k) = [119, 179, 239, 419].iter().position(|&n| n == i) {
                        at[k] = f.body.omega.z.to_degrees();
                    }
                }
                println!("{} + {stores} at {kt} kt: yaw at release, +1, +2, +5 s: {at:.2?} deg/s", jet.name);
                assert!(at[2].abs() < share * at[0].abs() && at[3].abs() < 0.5, "{} at {kt} kt: {at:?}", jet.name);
            }
        }
    }

    /// Braking pitch (the user, 2026-11-17: the jet leans "to much forward and backward on the ground when pressing
    /// the breaks"). From 10, 20 and 40 kt at idle, the brake switch on to a full stop: every jet's nose dips at most
    /// 1.1° (the static braked attitude 0.9° for the F-16s), comes back up no more than 0.1° past the standing
    /// attitude when the stop takes the braking force away, is within 0.1° of it 1 s after the stop, and the jet runs
    /// straight. With a mission's stores (+ 24 % weight, the Sufa's 16.5 t) the same struts dip in proportion: at
    /// most 1.1° × 1.24 (the F-16s 1.3°; the Mac's window run of 2026-11-18 measured 1.24–1.31°).
    /// Before (a brake that stepped to full, struts damped alike both ways): 1.24° down, 0.4° back up, three rocks.
    #[test]
    fn braking_dips_the_nose_and_settles_without_rocking() {
        let dt = 1.0 / 60.0;
        for jet in jets::all() {
            for (kt, stores) in [10.0, 20.0, 40.0].into_iter().flat_map(|kt| [(kt, 0.0), (kt, 0.24)]) {
                let mut f = settled(jet, (stores * jet.airframe.mass) as f32);
                let p0 = f.body.att.euler().1.to_degrees();
                f.set_controls(crate::aircraft::Controls { throttle: 0.0, brakes: false, ..f.controls() });
                f.body.vel = Vec3::new(kt * 0.514444, 0.0, 0.0);
                f.body.omega.z = 0.5f64.to_radians(); // a small yaw to show any ground loop
                for _ in 0..30 {
                    f.step(dt);
                }
                f.set_controls(crate::aircraft::Controls { brakes: true, ..f.controls() });
                let (mut down, mut up, mut stop, mut late, mut hdg) = (0.0f64, 0.0f64, None, 0.0f64, 0.0f64);
                for i in 0..15 * 60 {
                    f.step(dt);
                    let p = f.body.att.euler().1.to_degrees() - p0;
                    hdg = hdg.max(f.body.att.euler().2.to_degrees().abs());
                    down = down.min(p);
                    if stop.is_none() && f.body.speed() < 0.05 {
                        stop = Some(i);
                    }
                    if let Some(s) = stop {
                        up = up.max(p);
                        if i > s + 60 {
                            late = late.max(p.abs());
                        }
                    }
                }
                println!(
                    "{} + {stores} braking from {kt} kt: nose down {down:.2}°, back up {up:.2}°, after the stop's \
                     first second within {late:.2}°, heading {hdg:.1}°, stopped at {:.1} s",
                    jet.name,
                    stop.unwrap_or(0) as f64 * dt
                );
                assert!(
                    stop.is_some() && down > -1.1 * (1.0 + stores) && up < 0.1 && late < 0.1 && hdg < 2.0,
                    "{} + {stores} from {kt} kt",
                    jet.name
                );
            }
        }
    }

    /// An AI's jet leaves its cabin's switches alone: its engine out at any height, its crew keep flying it.
    #[test]
    fn an_ai_jets_crew_stay_awake() {
        for jet in jets::all() {
            let mut f = airborne(jet);
            f.set_ap_flying(true);
            f.engine_off();
            for _ in 0..600 {
                f.ecs_step(1.0);
            }
            let mut e = f.ecs.unwrap();
            for _ in 0..600 {
                e.step(1.0, &EcsInputs { alt_ft: 40_000.0, oat_c: -56.0, g: 1.0, ..EcsInputs::default() });
            }
            assert!(f.ecs.unwrap().hypoxia == 0.0 && e.hypoxia == 0.0 && e.cabin_ft > 39_000.0, "{}", f.jet.name);
        }
    }

    /// The IPP switched off with the engine lit stays off (EMER OFF springs back) until its switch turns it on; the
    /// F-16's JFS has no part in the cabin.
    #[test]
    fn the_f35is_ipp_switched_off_takes_its_cabin_air() {
        for jet in jets::all() {
            let mut f = airborne(jet);
            let ipp = jet.start.starter_emergency;
            f.start_switch("starter", -1).unwrap();
            f.ecs_step(1.0);
            assert_eq!((f.start_on("starter"), f.ecs.unwrap().air_on), (!ipp, !ipp), "{}", jet.name);
            f.start_switch("starter", 0).unwrap();
            f.ecs_step(1.0);
            assert!(f.start_on("starter") && f.ecs.unwrap().air_on, "{}", jet.name);
            // The start engine command flies the whole checklist, the IPP's switch too.
            f.start_switch("starter", -1).unwrap();
            f.engine_off();
            f.start_engine();
            assert!(!f.ecs.unwrap().ipp_cut, "{}", jet.name);
        }
    }

    /// The checklist's speed brake cycle on the parking spot, whatever the still air's angle of attack.
    #[test]
    fn the_f15s_speed_brake_cycles_standing_still() {
        for jet in [raam(), jets::baz()] {
            let mut f = on_runway(jet);
            for w in [-0.01, 0.0, 0.01] {
                f.body.vel.z = w;
                f.sb_switch = Some(1);
                for _ in 0..90 {
                    f.step(1.0 / 60.0);
                }
                assert!(f.surfaces().dsb > 10.0, "{}: {}", jet.name, f.surfaces().dsb);
                f.sb_switch = Some(-1);
                for _ in 0..180 {
                    f.step(1.0 / 60.0);
                }
                assert!(f.surfaces().dsb < 0.1, "{}: {}", jet.name, f.surfaces().dsb);
            }
        }
    }

    #[test]
    fn the_f15s_speed_brake_retracts_past_25_units_and_an_unconscious_crew_lets_go() {
        let mut f = airborne(raam());
        let run = |f: &mut SixDof, sw: i8, pull: f32| {
            f.sb_switch = Some(sw);
            f.set_controls(crate::aircraft::Controls { stick_y: pull, ..f.controls() });
            f.step(1.0 / 60.0);
            (crate::ows::units(Flow::from_body(&f.body).alpha), f.surfaces().dsb)
        };
        for _ in 0..120 {
            run(&mut f, 1, 0.0);
        }
        assert!(f.surfaces().dsb > 10.0);
        let mut most: f64 = 0.0;
        for _ in 0..240 {
            let (units, _) = run(&mut f, 1, 1.0);
            most = most.max(units);
            if units > SB_MAX_UNITS + 2.0 {
                assert!(f.sb_cmd == 0.0);
            }
        }
        assert!(most > SB_MAX_UNITS + 2.0, "{most}");
        // Out of oxygen (held: the test flies too low to stay so) the stick does nothing.
        let mut last = most;
        for _ in 0..240 {
            if let Some(e) = f.ecs.as_mut() {
                e.hypoxia = 1.0;
            }
            last = run(&mut f, 0, 1.0).0;
        }
        assert!(f.ecs.unwrap().unconscious());
        assert!(last < SB_MAX_UNITS, "the full pull still flies the jet: {last}");
        // The autopilot's commands still fly it.
        f.set_ap_flying(true);
        let mut most = last;
        for _ in 0..120 {
            if let Some(e) = f.ecs.as_mut() {
                e.hypoxia = 1.0;
            }
            most = most.max(run(&mut f, 0, 1.0).0);
        }
        assert!(most > last + 3.0, "the autopilot's pull does nothing: {last} {most}");
    }
}
