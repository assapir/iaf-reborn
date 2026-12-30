//! The F-15s' emergencies of the engines, their gearboxes, the bleed air, the fuel pumps, the gear and the flaps, as
//! section III of TO 1F-15E-1 and TO 1F-15A-1 describe them (modern-iaf/docs/flight-model.md §9.29): what each one does
//! to the jet, what its lights show, and the pilot's steps that end it. The figures are the jet's definition's
//! (`shared/extra/planes/f15/airframe.json` `emergencies`, each with its page in `notes`). A lesson starts them
//! ([`super::failures::Failure`]), a spin its engine's stall ([`Stall`], every jet's); [`super::flight::SixDof`] gives
//! the inputs and applies the effects.
//!
//! Engines count as in [`super::twin`]: [`RIGHT`] 0, [`LEFT`] 1.

use super::failures::Failure;
use super::start_faults::{self, StartFaults};
use super::twin::LEFT;
use serde::{Deserialize, Serialize};

/// `emergencies`: the figures. Times s, temperatures °C, RPM %, pressures psi, speeds kt (calibrated), heights ft.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Spec {
    pub fire: Fire,
    /// The afterburner burn-through; None: a jet without its warning lights.
    pub burn_through: Option<BurnThrough>,
    pub oil: Oil,
    pub overtemp: Overtemp,
    /// A bleed air leak left alone spreads to the other side after this long.
    pub bleed_spread_s: f64,
    pub cooling: Cooling,
    pub pumps: Pumps,
    pub leg: Leg,
    pub brakes: Accumulator,
    /// A split flap's rolling moment coefficient, one flap down and the other up.
    pub split_flap_cl: f64,
    pub start: start_faults::Spec,
    /// A CC RESET works this long after the central computer failed.
    pub cc_fault_s: f64,
    pub inlet: Inlet,
}

/// An inlet off its schedule: above `mach` its engine loses `loss` of its thrust per Mach and stalls after `stall_s`
/// with its throttle under military; above `g_mach` the jet's load factor is limited to `g` (max, min).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Inlet {
    pub mach: f64,
    pub loss: f64,
    pub stall_s: f64,
    pub g_mach: f64,
    pub g: [f64; 2],
}

/// The AMAD fire: the extinguisher's time to put it out; a fire the generator feeds comes back this long after; left
/// alone it takes the left gearbox, then the left engine.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Fire {
    pub out_s: f64,
    pub back_s: f64,
    pub gearbox_s: f64,
    pub engine_s: f64,
}

/// Out of afterburner the light goes out in `idle_s` at IDLE, `mil_s` above it; afterburner for `engine_s` destroys the
/// engine.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct BurnThrough {
    pub idle_s: f64,
    pub mil_s: f64,
    pub engine_s: f64,
}

/// The pressure falls at `psi_s` to `psi`; the dry engine lasts `engine_s` above `rpm`, four times that below it.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Oil {
    pub psi_s: f64,
    pub psi: f64,
    pub rpm: f64,
    pub engine_s: f64,
}

/// Above `rpm` the turbine runs at `ftit_c`, and `engine_s` of it destroys the engine (the voice's threshold:
/// [`crate::ows::OVERTEMP_C`]).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Overtemp {
    pub ftit_c: f64,
    pub rpm: f64,
    pub engine_s: f64,
}

/// A definition's `engine_stall`, every jet's: a stall clears `clear_s` after the throttle is chopped, or stagnates
/// after `stagnates_s`; a stagnated engine falls to `rpm` in `falls_s`, its turbine at `ftit_c` ([stalled, stagnated]),
/// and is destroyed after `engine_s`. Units as [`Spec`]'s.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Stall {
    pub clear_s: f64,
    pub stagnates_s: f64,
    pub rpm: f64,
    pub falls_s: f64,
    pub ftit_c: [f64; 2],
    pub engine_s: f64,
    pub departed: Departed,
}

/// What disturbs the inlet's flow out of control, and the throttle that stalls the engine in it: the angle of attack
/// out of `aoa_deg`, the sideslip past `beta_deg` or the yaw rate past `yaw_dps` and the roll rate (a spin yaws faster
/// than it rolls, a roll under control does not); then, for `after_s`, a throttle over
/// `lever` (0 idle … 1) in a departure that began above `above_ft`, or one moved forward by `advance` at any height
/// (None: the engine stands it).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Departed {
    pub aoa_deg: [f64; 2],
    pub beta_deg: f64,
    pub yaw_dps: f64,
    pub above_ft: f64,
    pub lever: f64,
    pub advance: Option<f64>,
    pub after_s: f64,
}

impl Departed {
    /// The flow at `aoa`, `beta` (deg) and the roll and yaw rates (deg/s) disturbs the inlet.
    pub fn disturbs(&self, aoa: f64, beta: f64, (roll, yaw): (f64, f64)) -> bool {
        !(self.aoa_deg[0]..=self.aoa_deg[1]).contains(&aoa)
            || beta.abs() > self.beta_deg
            || yaw.abs() > self.yaw_dps.max(roll.abs())
    }
}

/// What an engine's compressor meets each frame ([`Emergencies::surge_step`]).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Flow {
    pub lever: f64,
    pub running: bool,
    pub fuel_on: bool,
    /// The jet out of control ([`Departed::disturbs`]), and its height, ft.
    pub disturbed: bool,
    pub alt_ft: f64,
}

/// Ram air cools the avionics between these speeds; uncooled for `hot_s`, the radar fails.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Cooling {
    pub ram_kt: [f64; 2],
    pub hot_s: f64,
}

/// Without any boost pump an engine flames out above `start_ft` in the first `start_s`, or with its throttle under
/// `lever` in the first `hold_s`; with two pumps failed, above `two_ft`: after `flameout_s` of it (right, left).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Pumps {
    pub start_ft: f64,
    pub start_s: f64,
    pub lever: f64,
    pub hold_s: f64,
    pub two_ft: f64,
    pub flameout_s: [f64; 2],
}

/// A jammed leg comes down with the emergency handle pulled for `hold_s` under `kt`, or on the `cycles`th move of the
/// handle to DOWN at `g`.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Leg {
    pub kt: f64,
    pub hold_s: f64,
    pub cycles: u32,
    pub g: f64,
}

/// The JFS accumulators' brake applications without the utility system to charge them: each press takes one, and a held
/// one another every `held_s`; JFS LOW shows with `low` left.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Accumulator {
    pub applications: f64,
    pub held_s: f64,
    pub low: f64,
}

/// What the emergencies read each frame.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Inputs {
    pub on_ground: bool,
    pub cas_kt: f64,
    pub mach: f64,
    /// The INLET RAMP switches at EMERG.
    pub ramp_emerg: [bool; 2],
    pub alt_ft: f64,
    pub g: f64,
    /// Each engine's own throttle (0 idle … 1), its throttle off OFF, running, its RPM (the model's own, %).
    pub lever: [f64; 2],
    pub fuel_on: [bool; 2],
    pub running: [bool; 2],
    pub rpm: [f64; 2],
    /// The GEN L switch ON (the AMAD fire's generator).
    pub gen_l: bool,
    /// AMAD FIRE PUSH pressed in; the FIRE EXT switch at DISCHARGE; a fire push-light of an engine pressed in.
    pub amad_push: bool,
    pub discharge: bool,
    pub eng_push: [bool; 2],
    /// The air source draws from the engine; ram air selected (the air source or the cockpit temperature switch at
    /// OFF, the emergency vent handle pulled).
    pub bleed_from: [bool; 2],
    pub ram_air: bool,
    /// The landing gear handle DOWN, the gear up, the emergency handle pulled.
    pub gear_down: bool,
    pub gear_up: bool,
    pub alt_gear: bool,
}

/// One engine at this RPM, %, gives the avionics enough cooling air on the ground (TO 1F-15E-1 p. 3-4).
const AIR_RPM: f64 = 73.0;

/// The ground crew restores the avionics' cooling in this long, once the pilot's steps are done, s (ours: the TO ends with
/// the shutdown; its "within two minutes" is the avionics' return).
const CREW_S: f64 = 120.0;
/// The lever over which the afterburner is asked for.
const MIL: f64 = crate::aircraft::MILITARY as f64;
/// A throttle at or under this is at IDLE.
const IDLE: f64 = 0.05;

/// A compressor's disturbed flow.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
enum Surge {
    #[default]
    None,
    /// Stalled this long; the throttle that clears it, and how long it has been there.
    Stalled { s: f64, lever: f64, chopped_s: f64 },
    /// Stagnated this long.
    Stagnated(f64),
}

impl Surge {
    const STALL: Surge = Surge::Stalled { s: 0.0, lever: f64::NAN, chopped_s: 0.0 };
}

/// An engine in a jet out of control: the departure began high, the lowest throttle since, how long the throttle has
/// stalled it and how long the flow has been calm again.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Adrift {
    high: bool,
    low: f64,
    s: f64,
    calm_s: f64,
}

/// Back under control once the flow has been calm this long, s (inferred: a spin's angles swing).
const CALM_S: f64 = 2.0;

/// One engine's state.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Engine {
    dead: bool,
    running: bool,
    /// The burn-through: lit, the time out of afterburner (as a share), the time in it.
    burn: bool,
    burn_out: f64,
    burn_s: f64,
    /// The oil leaking for this long; the bearings' wear, s.
    oil_s: Option<f64>,
    wear: f64,
    /// The turbine hot, the time so.
    hot: bool,
    hot_s: f64,
    surge: Surge,
    adrift: Option<Adrift>,
    /// The bleed air leak, and the time its duct has been fed.
    leak: bool,
    leak_s: f64,
    leaking: bool,
    /// Short of fuel for this long; flamed out by it.
    dry_s: f64,
    flamed: bool,
    /// The inlet's controller failed; its caution (the ramp switch at AUTO); off its schedule; the time its throttle has
    /// been under military above the limit Mach.
    inlet: bool,
    inlet_light: bool,
    off_schedule: bool,
    low_s: f64,
}

/// The emergencies now.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Emergencies {
    e: [Engine; 2],
    /// Which failures have come, by kind: the AMAD fire (fed by the generator), the burn-through and the overtemperature
    /// per engine, the avionics' cooling, the boost pumps (right, left, emergency), tank 1's pump, the anti-skid.
    amad: Option<bool>,
    burn: [bool; 2],
    overtemp: [bool; 2],
    cooling: bool,
    pumps: [bool; 3],
    pumps_s: f64,
    pub tank1: bool,
    pub anti_skid: bool,
    amad_fire: bool,
    amad_s: f64,
    /// The extinguisher works on a fire for this much longer; the fire comes back in this.
    agent_s: Option<f64>,
    back_s: Option<f64>,
    bottle_used: bool,
    /// The avionics' heat, 0 … 1 (the radar failed for good), and their cooling lost now.
    heat: f64,
    radar_hot: bool,
    uncooled: bool,
    /// The cooling failed with both engines running, and the ground crew's time at it, s.
    both_ran: bool,
    crew_s: f64,
    /// The avionics shut down by themselves for want of cooling air, on the ground.
    pub avionics_off: bool,
    /// The leg that jams (0 nose, 1 left, 2 right), jammed up now, the handle's moves DOWN and the emergency handle's
    /// time.
    leg: Option<u8>,
    /// The leg whose indication says unsafe (1 left, 2 right).
    pub unsafe_leg: Option<u8>,
    jammed: bool,
    downs: u32,
    was_down: bool,
    pull_s: f64,
    /// The compressor's bangs so far.
    bangs: u32,
    /// The start's faults.
    pub start: StartFaults,
    /// The central computer failed this long ago; it works again after its RESET.
    cc_s: Option<f64>,
    /// The INS's attitude and velocities failed; the air data computer; the pitot-static probes blocked.
    pub ins: bool,
    pub adc: bool,
    pub pitot: bool,
    /// The Mach number now.
    mach: f64,
    /// The smoke's source (0 oil in the bleed air, 1 electrical), and the cockpit's smoke now ([`super::ecs::Ecs`]).
    pub smoke: Option<u8>,
    pub smoky: bool,
}

impl Emergencies {
    /// `f` starts now.
    pub fn start(&mut self, f: Failure) {
        let side = |i: u8| usize::from(i.min(1));
        match f {
            Failure::AmadFire(fed) => {
                (self.amad, self.amad_fire, self.amad_s) = (Some(fed == 1), true, 0.0);
            }
            Failure::BurnThrough(i) => {
                self.burn[side(i)] = true;
                self.e[side(i)].burn = true;
            }
            Failure::Oil(i) => self.e[side(i)].oil_s = Some(0.0),
            Failure::Overtemp(i) => self.overtemp[side(i)] = true,
            Failure::Stall(i) => {
                self.e[side(i)].surge = Surge::STALL;
                self.bangs += 1;
            }
            Failure::Stagnation(i) => {
                self.e[side(i)].surge = Surge::Stagnated(0.0);
                self.bangs += 1;
            }
            Failure::BleedLeak(i) => self.e[side(i)].leak = true,
            Failure::Cooling => self.cooling = true,
            Failure::BoostPump(2) => self.pumps = [true; 3],
            Failure::BoostPump(i) => self.pumps[side(i)] = true,
            Failure::Tank1Pump => self.tank1 = true,
            Failure::GearLeg(n) => self.leg = Some(n.min(2)),
            Failure::GearUnsafe(n) => self.unsafe_leg = Some(n),
            Failure::AntiSkid => self.anti_skid = true,
            Failure::Start(n) => self.start.arm(n),
            Failure::CentralComputer => self.cc_s = Some(0.0),
            Failure::Attitude => self.ins = true,
            Failure::AirData(0) => self.adc = true,
            Failure::AirData(_) => self.pitot = true,
            Failure::Inlet(i) => self.e[side(i)].inlet = true,
            Failure::Smoke(n) => (self.smoke, self.smoky) = (Some(n.min(1)), true),
            _ => {}
        }
    }

    /// A frame of `dt` s.
    pub fn step(&mut self, p: &Spec, i: &Inputs, dt: f64) {
        self.mach = i.mach;
        self.amad_step(p, i, dt);
        for k in 0..2 {
            self.engine_step(p, i, k, dt);
        }
        self.pump_step(p, i, dt);
        self.cc_s = self.cc_s.map(|s| s + dt);
        // A bleed air leak left alone spreads to the other side's duct.
        for k in 0..2 {
            if self.e[k].leak_s >= p.bleed_spread_s {
                self.e[1 - k].leak = true;
            }
        }
        // On the ground with one engine left the avionics without their cooling shut down by themselves, until that
        // engine gives enough air (TO 1F-15E-1 p. 3-4).
        let one = (0..2).filter(|k| i.running[*k]).map(|k| i.rpm[k]).collect::<Vec<_>>();
        self.avionics_off = self.cooling && i.on_ground && one.len() == 1 && one[0] < AIR_RPM;
        // The avionics' cooling: their own air, or ram air at the right speed.
        let ram = (p.cooling.ram_kt[0]..=p.cooling.ram_kt[1]).contains(&i.cas_kt);
        // One engine on the ground cools them, or they are off.
        let one_cools = i.on_ground && one.len() == 1;
        self.uncooled = i.running.contains(&true) && if i.ram_air { !ram } else { self.cooling && !one_cools };
        // The steps, one engine shut down or the only one at that RPM, let the ground crew at the fault.
        self.both_ran = self.cooling && (self.both_ran || one.len() == 2);
        let done = i.on_ground && one.len() < 2 && (self.both_ran || (one.len() == 1 && !self.avionics_off));
        self.crew_s = if self.cooling && done { self.crew_s + dt } else { 0.0 };
        self.cooling &= self.crew_s < CREW_S;
        let k = if self.uncooled { 1.0 } else { -1.0 };
        self.heat = (self.heat + k * dt / p.cooling.hot_s).clamp(0.0, 1.0);
        self.radar_hot |= self.heat >= 1.0;
        // The g that shakes a leg loose brings the unsafe leg's indication too.
        if i.gear_down && !i.on_ground && i.g >= p.leg.g {
            self.unsafe_leg = None;
        }
        // A leg jams as it comes up.
        self.jammed |= self.leg.is_some() && i.gear_up && !i.gear_down;
        if i.gear_down && !self.was_down {
            self.downs += u32::from(self.jammed);
        }
        self.was_down = i.gear_down;
        self.pull_s = if i.alt_gear && i.cas_kt < p.leg.kt { self.pull_s + dt } else { 0.0 };
        let shaken = i.gear_down && self.downs >= p.leg.cycles && i.g >= p.leg.g;
        if self.jammed && (self.pull_s >= p.leg.hold_s || shaken) {
            (self.jammed, self.leg) = (false, None);
        }
    }

    /// The extinguisher's one bottle is still full.
    pub fn bottle(&self) -> bool {
        !self.bottle_used
    }

    /// The gearbox's fire. The extinguisher has one bottle: discharged with no push-light in, it stays full.
    fn amad_step(&mut self, p: &Spec, i: &Inputs, dt: f64) {
        if i.discharge && !self.bottle_used && (i.amad_push || i.eng_push.contains(&true)) {
            self.bottle_used = true;
            self.agent_s = i.amad_push.then_some(p.fire.out_s);
        }
        let Some(fed) = self.amad else { return };
        let fed = fed && i.gen_l;
        if self.amad_fire {
            self.amad_s += dt;
            if let Some(s) = self.agent_s.as_mut() {
                *s -= dt;
            }
            let agent = self.agent_s.is_some_and(|s| s <= 0.0);
            // The generator's fire ends with the generator; the other's with the extinguisher alone.
            if agent || (self.amad == Some(true) && !i.gen_l) {
                (self.amad_fire, self.agent_s) = (false, None);
                self.back_s = Some(p.fire.back_s);
            }
        } else if fed && let Some(s) = self.back_s.as_mut() {
            *s -= dt;
            self.amad_fire = *s <= 0.0;
        }
        self.e[LEFT].dead |= self.amad_s >= p.fire.engine_s;
    }

    fn engine_step(&mut self, p: &Spec, i: &Inputs, k: usize, dt: f64) {
        let (lever, running) = (i.lever[k], i.running[k]);
        let e = &mut self.e[k];
        let ab = running && lever > MIL;
        e.running = running;
        // The switch at EMERG locks the ramps up: the light goes out (TO 1F-15A-1 p. 1-6A).
        e.inlet_light = e.inlet && !i.ramp_emerg[k];
        e.off_schedule = e.inlet || i.ramp_emerg[k];
        let low = e.off_schedule && running && i.mach > p.inlet.mach && lever < MIL - 0.01;
        e.low_s = if low { e.low_s + dt } else { 0.0 };
        if e.low_s >= p.inlet.stall_s && e.surge == Surge::None {
            e.surge = Surge::STALL;
            e.low_s = 0.0;
            self.bangs += 1;
        }
        if let Some(b) = p.burn_through.filter(|_| self.burn[k]) {
            if ab {
                (e.burn, e.burn_out) = (true, 0.0);
                e.burn_s += dt;
            } else {
                e.burn_out += dt / if lever <= IDLE || !running { b.idle_s } else { b.mil_s };
                e.burn &= e.burn_out < 1.0;
            }
            e.dead |= e.burn_s >= b.engine_s;
        }
        if let Some(s) = e.oil_s.as_mut() {
            *s += dt;
            if running && *s * p.oil.psi_s > 45.0 - 8.0 {
                e.wear += if i.rpm[k] > p.oil.rpm { dt } else { dt / 4.0 };
            }
            e.dead |= e.wear >= p.oil.engine_s;
        }
        e.hot = self.overtemp[k] && running && i.rpm[k] > p.overtemp.rpm;
        e.hot_s += if e.hot { dt } else { 0.0 };
        e.dead |= e.hot_s >= p.overtemp.engine_s;
        e.leaking = e.leak && i.bleed_from[k] && running && !i.eng_push[k];
        e.leak_s += if e.leaking { dt } else { 0.0 };
    }

    /// Engine `k`'s compressor over a frame: a stall out of control ([`Departed`]), and the disturbed flow's own
    /// course.
    pub fn surge_step(&mut self, p: &Stall, i: &Flow, k: usize, dt: f64) {
        let e = &mut self.e[k];
        if i.disturbed {
            let d = e.adrift.get_or_insert(Adrift {
                high: i.alt_ft >= p.departed.above_ft,
                low: i.lever,
                ..Adrift::default()
            });
            (d.low, d.calm_s) = (d.low.min(i.lever), 0.0);
            let over = d.high && i.lever > p.departed.lever + 0.01;
            let pushed = p.departed.advance.is_some_and(|a| i.lever > d.low + a);
            d.s = if over || pushed { d.s + dt } else { 0.0 };
            if i.running && d.s >= p.departed.after_s && e.surge == Surge::None {
                d.s = 0.0;
                e.surge = Surge::STALL;
                self.bangs += 1;
            }
        } else if let Some(d) = e.adrift.as_mut() {
            d.calm_s += dt;
            if d.calm_s >= CALM_S {
                e.adrift = None;
            }
        }
        e.surge = match e.surge {
            // The throttle to OFF, the fuel cut or the engine out ends either.
            _ if !i.running || !i.fuel_on => Surge::None,
            Surge::None => Surge::None,
            Surge::Stalled { s, lever: at, chopped_s } => {
                // "CHOP TO IDLE (MIL if in AB)": from where the throttle stood.
                let at = if at.is_nan() { if i.lever > MIL { MIL } else { IDLE } } else { at };
                let chopped_s = if i.lever <= at { chopped_s + dt } else { 0.0 };
                if chopped_s >= p.clear_s {
                    Surge::None
                } else if s + dt >= p.stagnates_s {
                    self.bangs += 1;
                    Surge::Stagnated(0.0)
                } else {
                    Surge::Stalled { s: s + dt, lever: at, chopped_s }
                }
            }
            Surge::Stagnated(s) => {
                e.dead |= s >= p.engine_s;
                Surge::Stagnated(s + dt)
            }
        };
    }

    /// The fuel an engine gets without its pumps.
    fn pump_step(&mut self, p: &Spec, i: &Inputs, dt: f64) {
        let failed = self.pumps.iter().filter(|x| **x).count();
        if failed == 0 {
            return;
        }
        self.pumps_s += dt;
        for k in 0..2 {
            let dry = !i.on_ground
                && i.running[k]
                && match failed {
                    3 => {
                        i.alt_ft > p.pumps.start_ft && self.pumps_s < p.pumps.start_s
                            || i.lever[k] < p.pumps.lever && self.pumps_s < p.pumps.hold_s
                            || i.alt_ft > p.pumps.two_ft
                    }
                    2 => i.alt_ft > p.pumps.two_ft,
                    _ => false,
                };
            let e = &mut self.e[k];
            e.dry_s = if dry { e.dry_s + dt } else { 0.0 };
            if e.dry_s >= p.pumps.flameout_s[k] {
                (e.flamed, e.dry_s) = (true, 0.0);
            }
        }
    }

    /// `f`'s sign shows, or the engine it destroyed: its steps are still to do. A failure with nothing here: None.
    pub fn now(&self, f: Failure) -> Option<bool> {
        let e = |i: u8| &self.e[usize::from(i.min(1))];
        Some(match f {
            Failure::AmadFire(_) => self.amad_fire || self.e[LEFT].dead,
            Failure::BurnThrough(i) => e(i).burn || e(i).dead,
            Failure::Oil(i) => e(i).dead || e(i).oil_s.is_some() && e(i).running,
            Failure::Overtemp(i) => e(i).hot || e(i).dead,
            Failure::Stall(i) | Failure::Stagnation(i) => e(i).surge != Surge::None || e(i).dead,
            Failure::BleedLeak(_) => self.e.iter().any(|e| e.leaking),
            Failure::Cooling => self.uncooled || self.avionics_off || self.radar_hot,
            Failure::GearLeg(_) => self.leg.is_some(),
            Failure::GearUnsafe(_) => self.unsafe_leg.is_some(),
            Failure::Start(n) => self.start.now(n),
            Failure::CentralComputer => self.cc_s.is_some(),
            Failure::Inlet(i) => e(i).inlet_light || e(i).inlet && self.mach > 1.0,
            Failure::Smoke(_) => self.smoky,
            _ => return None,
        })
    }

    /// The AMAD FIRE light; the L / R BURN THRU lights (index right, left).
    pub fn amad_fire(&self) -> bool {
        self.amad_fire
    }
    pub fn burn_through(&self) -> [bool; 2] {
        self.e.map(|e| e.burn)
    }

    /// The left gearbox burnt: its generator and its hydraulic pumps lost.
    pub fn gearbox_burnt(&self, p: &Spec) -> bool {
        self.amad_s >= p.fire.gearbox_s
    }

    /// Engine `k` failed for good.
    pub fn dead(&self, k: usize) -> bool {
        self.e[k].dead || self.start.dead(k)
    }

    /// The L / R INLET cautions (index right, left).
    pub fn inlet_lights(&self) -> [bool; 2] {
        self.e.map(|e| e.inlet_light)
    }

    /// The share of its thrust each engine loses with its inlet off its schedule.
    pub fn inlet_loss(&self, p: &Spec) -> [f64; 2] {
        self.e.map(|e| if e.off_schedule { (p.inlet.loss * (self.mach - p.inlet.mach)).clamp(0.0, 1.0) } else { 0.0 })
    }

    /// The jet's g limits (max, min) with an inlet off its schedule at the Mach that has them.
    pub fn inlet_g(&self, p: &Spec, (max, min): (f64, f64)) -> (f64, f64) {
        if self.mach > p.inlet.g_mach && self.e.iter().any(|e| e.off_schedule) {
            (max.min(p.inlet.g[0]), min.max(p.inlet.g[1]))
        } else {
            (max, min)
        }
    }

    /// The central computer failed.
    pub fn cc_failed(&self) -> bool {
        self.cc_s.is_some()
    }

    /// The CC RESET button: the computer works again once its fault is over ([`Spec::cc_fault_s`]).
    pub fn cc_reset(&mut self, p: &Spec) {
        self.cc_s = self.cc_s.filter(|s| *s < p.cc_fault_s);
    }

    /// Engine `k` flamed out for want of fuel since the last call.
    pub fn take_flamed(&mut self, k: usize) -> bool {
        std::mem::take(&mut self.e[k].flamed)
    }

    /// Engine `k` gives no thrust: its compressor stalled or stagnated.
    pub fn no_thrust(&self, k: usize) -> bool {
        self.e[k].surge != Surge::None
    }

    /// A stagnated engine's RPM, from the `rpm` it would turn at.
    pub fn rpm(&self, p: &Stall, k: usize, rpm: f64) -> f64 {
        match self.e[k].surge {
            Surge::Stagnated(s) => rpm.min(rpm + (p.rpm - rpm) * (s / p.falls_s).min(1.0)),
            _ => rpm,
        }
    }

    /// The turbine's temperature the emergency drives engine `k` to, °C; None: its own.
    pub fn ftit_c(&self, stall: &Stall, p: Option<&Spec>, k: usize) -> Option<f64> {
        match self.e[k].surge {
            Surge::Stalled { .. } => Some(stall.ftit_c[0]),
            Surge::Stagnated(_) => Some(stall.ftit_c[1]),
            Surge::None => p.filter(|_| self.e[k].hot).map(|p| p.overtemp.ftit_c).or(self.start.ftit_c(k)),
        }
    }

    /// Engine `k`'s oil pressure from the `psi` its RPM gives.
    pub fn oil_psi(&self, p: &Spec, k: usize, psi: f64) -> f64 {
        self.e[k].oil_s.map_or(psi, |s| psi.min((psi - p.oil.psi_s * s).max(p.oil.psi)))
    }

    /// No afterburner: a boost pump failed.
    pub fn no_afterburner(&self) -> bool {
        self.pumps.contains(&true)
    }

    /// The boost pumps failed: right, left, emergency.
    pub fn pumps(&self) -> [bool; 3] {
        self.pumps
    }

    /// The L / R BLEED AIR cautions (index right, left).
    pub fn bleed_air(&self) -> [bool; 2] {
        self.e.map(|e| e.leaking)
    }

    /// The ECS caution; the radar failed by its heat.
    pub fn uncooled(&self) -> bool {
        self.uncooled
    }
    pub fn radar_hot(&self) -> bool {
        self.radar_hot
    }

    /// The leg jammed up: 0 nose, 1 left, 2 right.
    pub fn leg_up(&self) -> Option<usize> {
        self.leg.filter(|_| self.jammed).map(usize::from)
    }

    /// The compressor's bangs so far (the cockpit sounds each new one).
    pub fn bangs(&self) -> u32 {
        self.bangs
    }
}
