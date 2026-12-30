//! The failures a lesson starts (modern-iaf/docs/training.md §15): a mission, a check ride's pick or a dev hook names
//! a failure and when it comes (a time, the take-off roll, after lift-off). Each failure is a real emergency of the
//! jet with its real indications; the pilot recovers by the real checklist's steps (T.O. GR1F-16CJ-1 section III for
//! the F-16s, TO 1F-15E-1 section III for the F-15I: its hydraulic and generator failures are `twin.rs`'s). The 6-DoF ([`super::flight::SixDof`]) applies the effects; the cockpit reads [`Failures`] for its
//! lamps, the fault list and the ICAWS.
//!
//! These are not the game's systems damage (docs/damage.md §5.2, a hit's random pick): that stays as it is, and both
//! act at once when both are set.

use super::emergencies::Emergencies;
use super::jets::Systems;

/// One failure.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Failure {
    /// A fire in the engine bay: ENG FIRE. Thrust to the least practical puts it out; kept burning it takes
    /// hydraulic system A, then the engine.
    EngineFire,
    /// The engine flames out (fuel starvation or a mechanical failure): the air start relights it.
    Flameout,
    /// Hydraulic system A lost: HYD/OIL PRESS, its gauge at zero, the speed brakes stay where they are. The F-15I: PC1
    /// lost, its gauge at zero; the flight controls fly on PC2 and the utility system, no crew action (TO 1F-15E-1
    /// p. 3-32).
    HydA,
    /// Hydraulic system B lost: HYD/OIL PRESS, its gauge at zero; the normal gear extension, the nose wheel steering
    /// and the normal brakes lost (ALT GEAR lowers the gear; the brakes run on the accumulators). The F-15I: the
    /// utility system's circuit A shut by its reservoir level sensing (UTL A), the one single hydraulic failure with
    /// crew action: the gear by its emergency extension, the brakes and steering by the emergency brake/steering
    /// handle on the JFS accumulator (TO 1F-15E-1 p. 3-32).
    HydB,
    /// The main generator (the F-35I's starter/generator): MAIN GEN, ELEC SYS; the standby generator carries the jet.
    /// The F-15I: its left generator (L GEN OUT); the other carries the jet, the emergency generator comes on in AUTO
    /// (TO 1F-15E-1 p. 3-23, "Generator failure"; which side fails is inferred).
    GenMain,
    /// The main and standby generators: the EPU starts by itself and holds the emergency buses (the F-16s). The
    /// F-15I: both generators; the emergency generator holds the essential buses (TO 1F-15E-1 p. 3-23, "Double
    /// generator failure").
    GenBoth,
    /// The main and standby generators, and the EPU does not get its automatic start: EPU switch to ON (the F-16s).
    /// The F-15I: both generators, and the emergency generator does not come on in AUTO: EMER GEN through ISOLATE to
    /// MAN brings it (TO 1F-15E-1 p. 3-23, step 1).
    GenEpu,
    /// A dual air data failure: the FLCS on its standby gains (STBY GAINS, the FLCS warning light). The F-15s have
    /// [`Failure::Cas`] and [`Failure::Ratio`] instead.
    StandbyGains,
    /// The landing gear stays where it is (GEAR FAIL): in the F-35A crash at Eielson on 28 January 2025 the gear did
    /// not retract after take-off (modern-iaf/docs/research/training.md §3.4).
    GearFault,
    /// The roll trim runs away to its stop (a trim runaway, TO 1F-15E-1 section III; inferred for the other jets'
    /// roll trim): the trim switch no longer moves it; the pilot holds the stick against it.
    TrimRunaway,
    /// An internal fuel transfer pump fails (XFER PUMP; TO 1F-15E-1 section III): the left wing tank's (inferred).
    /// The F-15I only.
    XferPump,
    /// The F-15E's hydraulic leak in a circuit of its reservoir level sensing ([`super::twin::Hydraulics::rls_off`]:
    /// PC1 A, PC1 B, PC2 A, PC2 B, UTL B; UTL A's is [`Failure::HydB`]).
    Leak(u8),
    /// The F-15s: a CAS axis (pitch, roll, yaw) fails a second time and drops off line: CAS PITCH / ROLL / YAW; pitch
    /// or yaw takes roll with it (TO 1F-15E-1 pp. 1-28A, 3-24; TO 1F-15A-1 p. 3-25, two channels). Its RESET holds
    /// once the fault is over ([`CAS_FAULT_S`]).
    Cas(u8),
    /// The F-15s: the pitch (0) or the roll ratio (1) fails: PITCH RATIO or ROLL RATIO; its switch at EMERG locks it
    /// mid-range (TO 1F-15E-1 pp. 3-9, 3-24).
    Ratio(u8),
    /// The afterburner blows out (a twin's right engine's) while it burns: 0 the control's second recycle lights it, 1
    /// none of the three does and the throttle has to come to MIL (TO 1F-15E-1 section III, "Afterburner failure"; TO
    /// 1F-15A-1 the same; the other jets' inferred). Every jet.
    AbBlowout(u8),
    /// The first bomb released hangs on its station: 0 a jettison frees it, 1 nothing does and it is landed with
    /// (inferred: the public flight manuals name the HUNG status, TO 1F-15E-1 p. 1-146, and leave its steps to the
    /// delivery manuals). Every jet; the stores hold it (iaf-avionics `Stores::hold`).
    HungStore(u8),
    /// The F-15s' own emergencies ([`super::emergencies`]; engines and sides 0 right, 1 left). A fire in the gearbox
    /// bay (AMAD FIRE; TO 1F-15E-1 p. 3-19): 0 the extinguisher puts it out, 1 the left generator feeds it.
    AmadFire(u8),
    /// The afterburner burns through its liner (L / R BURN THRU; p. 3-19). The F-15I only.
    BurnThrough(u8),
    /// The oil pressure falls (L / R OIL PRESS; p. 3-20B).
    Oil(u8),
    /// The turbine overheats at high RPM (the OVERTEMP voice; pp. 1-9, 3-11).
    Overtemp(u8),
    /// The compressor stalls, or stagnates at once (pp. 3-11, 3-12).
    Stall(u8),
    Stagnation(u8),
    /// A bleed air leak (L / R BLEED AIR; p. 3-20A).
    BleedLeak(u8),
    /// The avionics' cooling air lost (ECS; p. 3-20A).
    Cooling,
    /// A fuel boost pump fails (R / L BST PUMP; p. 3-20C); 2: all three.
    BoostPump(u8),
    /// Tank 1's transfer pump fails: its fuel comes by gravity (p. 3-20C).
    Tank1Pump,
    /// A landing gear leg jams up (0 nose, 1 left, 2 right; pp. 3-32 to 3-36).
    GearLeg(u8),
    /// The anti-skid fails (ANTI-SKID with the gear down; pp. 3-31, 3-32).
    AntiSkid,
    /// Both circuits of the utility system lost: the brakes on what the JFS accumulators hold (pp. 1-22, 3-32).
    Utility,
    /// Utility circuit A and PC1 circuit B lost, which splits the flaps (p. 3-31).
    SplitFlap,
    /// A start fault ([`super::start_faults`]), on the next start on the ground: the JFS does not start (0), its READY
    /// light stays out (1), it does not engage (2); no light-off (3), a hung start (4), a hot start (5).
    Start(u8),
    /// The central computer fails: the backup displays and HUD (TO 1F-15E-1 pp. 1-42, 1-81, 3-28); CC RESET.
    CentralComputer,
    /// The INS fails: ATTITUDE; the attitude and heading from the AHRS (TO 1F-15E-1 p. 3-27, TO 1F-15A-1 p. 3-27).
    Attitude,
    /// The air data computer fails (0), the pitot-static probes blocked (1): the standby instruments, or the angle of
    /// attack and the ground speed (TO 1F-15E-1 pp. 3-25 to 3-27).
    AirData(u8),
    /// An air inlet's controller fails (0 right, 1 left): R / L INLET; its ramp switch to EMERG, below Mach 1.0
    /// (TO 1F-15E-1 p. 3-17, TO 1F-15A-1 p. 3-14).
    Inlet(u8),
    /// A main gear leg (1 left, 2 right) down and locked whose indication says unsafe: its light out, the handle's lit
    /// (TO 1F-15E-1 p. 3-32, "Landing gear unsafe"); ends by g loading.
    GearUnsafe(u8),
    /// Smoke in the cockpit: 0 oil in the conditioned air, 1 electrical; the emergency vent handle clears it (TO
    /// 1F-15E-1 p. 3-19, TO 1F-15A-1 p. 3-18).
    Smoke(u8),
}

impl Failure {
    pub const ALL: [Failure; 66] = [
        Failure::EngineFire,
        Failure::Flameout,
        Failure::HydA,
        Failure::HydB,
        Failure::GenMain,
        Failure::GenBoth,
        Failure::GenEpu,
        Failure::StandbyGains,
        Failure::GearFault,
        Failure::TrimRunaway,
        Failure::XferPump,
        Failure::Leak(0),
        Failure::Leak(1),
        Failure::Leak(2),
        Failure::Leak(3),
        Failure::Leak(5),
        Failure::Cas(0),
        Failure::Cas(1),
        Failure::Cas(2),
        Failure::Ratio(0),
        Failure::Ratio(1),
        Failure::AbBlowout(0),
        Failure::AbBlowout(1),
        Failure::HungStore(0),
        Failure::HungStore(1),
        Failure::AmadFire(0),
        Failure::AmadFire(1),
        Failure::BurnThrough(0),
        Failure::BurnThrough(1),
        Failure::Oil(0),
        Failure::Oil(1),
        Failure::Overtemp(0),
        Failure::Overtemp(1),
        Failure::Stall(0),
        Failure::Stall(1),
        Failure::Stagnation(0),
        Failure::Stagnation(1),
        Failure::BleedLeak(0),
        Failure::BleedLeak(1),
        Failure::Cooling,
        Failure::BoostPump(0),
        Failure::BoostPump(1),
        Failure::BoostPump(2),
        Failure::Tank1Pump,
        Failure::GearLeg(0),
        Failure::GearLeg(1),
        Failure::GearLeg(2),
        Failure::GearUnsafe(1),
        Failure::GearUnsafe(2),
        Failure::AntiSkid,
        Failure::Utility,
        Failure::SplitFlap,
        Failure::Start(0),
        Failure::Start(1),
        Failure::Start(2),
        Failure::Start(3),
        Failure::Start(4),
        Failure::Start(5),
        Failure::CentralComputer,
        Failure::Attitude,
        Failure::AirData(0),
        Failure::AirData(1),
        Failure::Inlet(0),
        Failure::Inlet(1),
        Failure::Smoke(0),
        Failure::Smoke(1),
    ];

    /// The failure's name in a mission and in the recording.
    pub fn id(self) -> &'static str {
        match self {
            Failure::EngineFire => "engine_fire",
            Failure::Flameout => "flameout",
            Failure::HydA => "hyd_a",
            Failure::HydB => "hyd_b",
            Failure::GenMain => "gen_main",
            Failure::GenBoth => "gen_both",
            Failure::GenEpu => "gen_epu",
            Failure::StandbyGains => "standby_gains",
            Failure::GearFault => "gear_fault",
            Failure::TrimRunaway => "trim_runaway",
            Failure::XferPump => "xfer_pump",
            Failure::Leak(0) => "leak_pc1_a",
            Failure::Leak(1) => "leak_pc1_b",
            Failure::Leak(2) => "leak_pc2_a",
            Failure::Leak(3) => "leak_pc2_b",
            Failure::Leak(_) => "leak_utl_b",
            Failure::Cas(0) => "cas_pitch",
            Failure::Cas(1) => "cas_roll",
            Failure::Cas(_) => "cas_yaw",
            Failure::Ratio(0) => "pitch_ratio",
            Failure::Ratio(_) => "roll_ratio",
            Failure::AbBlowout(0) => "ab_blowout",
            Failure::AbBlowout(_) => "ab_no_relight",
            Failure::HungStore(0) => "hung_store",
            Failure::HungStore(_) => "hung_store_stuck",
            Failure::AmadFire(0) => "amad_fire",
            Failure::AmadFire(_) => "amad_fire_gen",
            Failure::BurnThrough(0) => "burn_through_r",
            Failure::BurnThrough(_) => "burn_through_l",
            Failure::Oil(0) => "oil_r",
            Failure::Oil(_) => "oil_l",
            Failure::Overtemp(0) => "overtemp_r",
            Failure::Overtemp(_) => "overtemp_l",
            Failure::Stall(0) => "stall_r",
            Failure::Stall(_) => "stall_l",
            Failure::Stagnation(0) => "stagnation_r",
            Failure::Stagnation(_) => "stagnation_l",
            Failure::BleedLeak(0) => "bleed_air_r",
            Failure::BleedLeak(_) => "bleed_air_l",
            Failure::Cooling => "cooling",
            Failure::BoostPump(0) => "boost_pump_r",
            Failure::BoostPump(1) => "boost_pump_l",
            Failure::BoostPump(_) => "boost_pumps",
            Failure::Tank1Pump => "tank1_pump",
            Failure::GearLeg(0) => "leg_nose",
            Failure::GearLeg(1) => "leg_left",
            Failure::GearLeg(_) => "leg_right",
            Failure::GearUnsafe(1) => "gear_unsafe_l",
            Failure::GearUnsafe(_) => "gear_unsafe_r",
            Failure::AntiSkid => "anti_skid",
            Failure::Utility => "utility",
            Failure::SplitFlap => "split_flap",
            Failure::Start(0) => "jfs_no_start",
            Failure::Start(1) => "jfs_ready",
            Failure::Start(2) => "jfs_engage",
            Failure::Start(3) => "no_light",
            Failure::Start(4) => "hung_start",
            Failure::Start(_) => "hot_start",
            Failure::CentralComputer => "central_computer",
            Failure::Attitude => "attitude",
            Failure::AirData(0) => "air_data",
            Failure::AirData(_) => "pitot",
            Failure::Inlet(0) => "inlet_r",
            Failure::Inlet(_) => "inlet_l",
            Failure::Smoke(0) => "smoke_oil",
            Failure::Smoke(_) => "smoke_electrical",
        }
    }

    pub fn from_id(id: &str) -> Option<Failure> {
        Failure::ALL.into_iter().find(|f| f.id() == id)
    }

    pub fn bit(self) -> u128 {
        Failure::ALL.iter().position(|f| *f == self).map_or(0, |k| 1 << k)
    }

    /// One of the F-15s' own emergencies ([`super::emergencies`]).
    pub fn emergency(self) -> bool {
        self.bit() >= Failure::AmadFire(0).bit()
    }

    /// The pilot's steps can end it in the air ([`Emergencies::now`]).
    pub fn has_end(self) -> bool {
        Emergencies::default().now(self).is_some()
    }

    /// Has no caution of its own when it comes: its light, gauge, display or leg shows it.
    pub fn quiet(self) -> bool {
        matches!(
            self,
            Failure::Oil(_)
                | Failure::AbBlowout(_)
                | Failure::HungStore(_)
                | Failure::GearUnsafe(_)
                | Failure::Tank1Pump
                | Failure::GearLeg(_)
                | Failure::AntiSkid
                | Failure::Start(_)
                | Failure::CentralComputer
                | Failure::AirData(_)
                | Failure::Smoke(_)
        )
    }

    /// Lights a warning light (the voice says "Warning"); else a caution ("Caution"). The F-15's hydraulic failures
    /// are cautions (PC1, UTL A; TO 1F-15E-1 p. 3-32).
    pub fn warning(self, systems: Systems) -> bool {
        match self {
            Failure::HydA | Failure::HydB => systems != Systems::F15,
            Failure::Leak(_) | Failure::Cas(_) | Failure::Ratio(_) | Failure::AbBlowout(_) | Failure::HungStore(_) => {
                false
            }
            Failure::AmadFire(_) | Failure::BurnThrough(_) | Failure::Overtemp(_) => true,
            _ if self.emergency() => false,
            _ => !matches!(
                self,
                Failure::GenMain
                    | Failure::GenBoth
                    | Failure::GenEpu
                    | Failure::GearFault
                    | Failure::TrimRunaway
                    | Failure::XferPump
            ),
        }
    }

    /// The one rule every screen, mission and the flight take: whether the jet has this failure. The F-16s (the EPU,
    /// hydraulic systems A and B) and the F-15I (the emergency generator, PC1, PC2 and the utility system) have them
    /// but the CAS and its ratios (the F-15s alone) and the standby gains (the others); the F-35I (IPP, its surfaces on
    /// their own electric actuators) has the fire, the flameout, its generator and its control system's degraded mode.
    /// Smoke in the cockpit is every jet's. The burn-through's warning lights are the F-15I's alone (`burn_through`:
    /// the jet's [`super::emergencies::Spec::burn_through`]; TO 1F-15A-1 has none). Err: why not.
    pub fn allowed(self, systems: Systems, burn_through: bool) -> Result<(), &'static str> {
        match self {
            Failure::HydA | Failure::HydB if systems == Systems::None => Err("no_hydraulic_systems"),
            Failure::GenBoth | Failure::GenEpu if systems == Systems::None => Err("no_epu"),
            Failure::XferPump if systems != Systems::F15 => Err("no_transfer_pump_caution"),
            Failure::Leak(_) if systems != Systems::F15 => Err("no_hydraulic_systems"),
            Failure::Cas(_) | Failure::Ratio(_) if systems != Systems::F15 => Err("no_cas"),
            Failure::StandbyGains if systems == Systems::F15 => Err("no_standby_gains"),
            Failure::BurnThrough(_) if !burn_through => Err("no_burn_through_light"),
            Failure::Smoke(_) => Ok(()),
            _ if self.emergency() && systems != Systems::F15 => Err("no_f15_emergencies"),
            _ => Ok(()),
        }
    }
}

/// When a planned failure comes.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum When {
    /// At this flight time, s.
    At(f64),
    /// On the take-off roll, at this ground speed, kt.
    Roll(f64),
    /// On the take-off roll, this long after it began (ground speed past [`ROLL_START_KT`]), s.
    RollAfter(f64),
    /// On the ground, this long after the first engine reached its idle, s.
    EngineStart(f64),
    /// This long after lift-off, s.
    Airborne(f64),
}

impl When {
    /// From a mission's `on` ("time", "takeoff_roll", "engine_start", "airborne") and its value (s, kt, s).
    pub fn parse(on: &str, value: f64) -> Option<When> {
        let v = value.max(0.0);
        match on {
            "time" | "" => Some(When::At(v)),
            "takeoff_roll" => Some(When::Roll(v)),
            "takeoff_roll_s" => Some(When::RollAfter(v)),
            "engine_start" => Some(When::EngineStart(v)),
            "airborne" => Some(When::Airborne(v)),
            _ => None,
        }
    }
}

/// The take-off roll begins at this ground speed, kt (inferred: past any taxi speed).
pub const ROLL_START_KT: f64 = 40.0;

/// A course's emergency (`modern-iaf/data/training/course.json` `emergencies`, the check ride's pick
/// `course::Course::check_ride_emergency`: its id, its moment `at` "start", "engine_start", "roll" or "airborne", the time after it s) as the
/// failure the flight starts. `seed` picks between the failures one emergency stands for (hydraulic system A or B; the
/// EPU or the F-15's emergency generator starting by itself or not; the F-15's leaking circuit, its CAS axis or ratio). None: an unknown
/// emergency.
pub fn from_course(id: &str, at: &str, after_s: f64, seed: u64) -> Option<(Failure, When)> {
    let either = |a, b| if seed.is_multiple_of(2) { a } else { b };
    let f = match id {
        "engine_fire_start" | "engine_fire_roll" | "engine_fire" => Failure::EngineFire,
        "flameout" => Failure::Flameout,
        "hydraulic" => either(Failure::HydA, Failure::HydB),
        "epu" | "emer_gen" => either(Failure::GenBoth, Failure::GenEpu),
        "electrical" => Failure::GenMain,
        "flight_controls" => Failure::StandbyGains,
        "cas" => [Failure::Cas(0), Failure::Cas(1), Failure::Cas(2), Failure::Ratio(0), Failure::Ratio(1)]
            [(seed % 5) as usize],
        "gear_fault" => Failure::GearFault,
        "trim_runaway" => Failure::TrimRunaway,
        "xfer_pump" => Failure::XferPump,
        // Utility A's loss is "hydraulic"'s: the other five circuits.
        "ab_blowout" => either(Failure::AbBlowout(0), Failure::AbBlowout(1)),
        "hung_store" => either(Failure::HungStore(0), Failure::HungStore(1)),
        "amad_fire" | "amad_fire_start" => either(Failure::AmadFire(0), Failure::AmadFire(1)),
        "burn_through" => either(Failure::BurnThrough(0), Failure::BurnThrough(1)),
        "oil" => either(Failure::Oil(0), Failure::Oil(1)),
        "overtemp" => either(Failure::Overtemp(0), Failure::Overtemp(1)),
        "compressor" => {
            [Failure::Stall(0), Failure::Stall(1), Failure::Stagnation(0), Failure::Stagnation(1)][(seed % 4) as usize]
        }
        "bleed_air" => either(Failure::BleedLeak(0), Failure::BleedLeak(1)),
        "cooling" | "cooling_start" => Failure::Cooling,
        "boost_pump" => Failure::BoostPump((seed % 3) as u8),
        "tank1_pump" => Failure::Tank1Pump,
        "gear_leg" => Failure::GearLeg((seed % 3) as u8),
        "gear_unsafe" => either(Failure::GearUnsafe(1), Failure::GearUnsafe(2)),
        "anti_skid" => Failure::AntiSkid,
        "utility" => Failure::Utility,
        "split_flap" => Failure::SplitFlap,
        "start_fault" => Failure::Start((seed % 6) as u8),
        "central_computer" => Failure::CentralComputer,
        "attitude" => Failure::Attitude,
        "air_data" => Failure::AirData((seed % 2) as u8),
        "inlet" => either(Failure::Inlet(0), Failure::Inlet(1)),
        "smoke" => either(Failure::Smoke(0), Failure::Smoke(1)),
        "hydraulic_leak" => Failure::Leak([0, 1, 2, 3, 5][(seed % 5) as usize]),
        _ => return None,
    };
    let when = match at {
        "start" => When::At(after_s),
        "engine_start" => When::EngineStart(after_s),
        "roll" => When::RollAfter(after_s),
        "airborne" => When::Airborne(after_s),
        _ => return None,
    };
    Some((f, when))
}

/// The lever at or below which the engine runs at "the minimum practical" thrust (a quarter of its travel, below
/// military's 0.74; inferred: the procedure gives no figure).
pub const FIRE_MIN_LEVER: f64 = 0.25;
/// At minimum thrust, or with the fuel cut, a fire goes out in this long, s (inferred: the manual's nozzle fire goes
/// out "within approximately 30-45 seconds" of leaving the afterburner; a bay fire with its fuel starved is taken as
/// shorter).
pub const FIRE_OUT_S: f64 = 15.0;
/// A fire kept above minimum thrust this long burns through hydraulic system A (s, inferred: the manual names "the
/// loss of either hydraulic system" among the signs of a fire that persists), and at twice it the engine fails.
pub const FIRE_SPREAD_S: f64 = 60.0;
/// The brake/JFS accumulators hold "at least 75 seconds of continuous brake application" (p. 3-123).
pub const ACCUMULATOR_S: f64 = 75.0;

/// A circuit B leak's time from circuit A shut to A restored and B shut, s (inferred: the TO gives none).
pub const RLS_B_S: f64 = 5.0;

/// A failed F-15 generator's fault lasts this long, s (inferred): its switch cycled later brings it back, sooner it does
/// not (TO 1F-15A-1 p. 3-23, "Generator failure": "CYCLE", then OFF if it is still failed; p. 1-19: the fault gone, the
/// switch resets the generator; TO 1F-15E-1 p. 3-23 the same).
pub const GEN_FAULT_S: f64 = 30.0;

/// A failed CAS axis' fault lasts this long, s (inferred, as [`GEN_FAULT_S`]): a RESET sooner drops off again ("it may
/// not be possible to reengage", TO 1F-15E-1 p. 3-24).
pub const CAS_FAULT_S: f64 = 30.0;

/// The control recycles a blown-out afterburner every this many s: "a maximum of three times in approximately 12
/// seconds" (TO 1F-15E-1 section III, "Afterburner failure").
pub const AB_RECYCLE_S: f64 = 4.0;

/// A blown-out afterburner ([`Failure::AbBlowout`]).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
enum Burner {
    #[default]
    Good,
    /// It blows out once it burns; whether a recycle lights it.
    Due(bool),
    /// Out for this long, the throttle above MIL.
    Out(f64, bool),
}

/// What the failures read from the flight each frame.
#[derive(Clone, Copy, Debug, Default)]
pub struct Inputs {
    pub on_ground: bool,
    /// Ground speed, kt.
    pub ground_kt: f64,
    /// The throttle lever (0 idle .. 1 full afterburner).
    pub lever: f64,
    /// The engine gets no fuel (the throttle at OFF, the engine stopped).
    pub fuel_cut: bool,
    /// An engine runs.
    pub running: bool,
}

/// The planned and the active failures.
#[derive(Clone, Debug, Default)]
pub struct Failures {
    plan: Vec<(Failure, When)>,
    active: u128,
    /// Started since [`Failures::take_started`] (the 6-DoF's one-shot effects).
    started: u128,
    t: f64,
    airborne_at: Option<f64>,
    /// When this take-off roll began (s of flight time).
    roll_at: Option<f64>,
    /// The fire: burning, time at minimum thrust, time above it.
    fire: bool,
    /// The jet stands or taxies now; the fire began so: on the ground only the fuel cut or the extinguisher ends it.
    standing: bool,
    fire_standing: bool,
    fire_low_s: f64,
    fire_high_s: f64,
    /// The fire burnt through: hydraulic system A, the engine.
    burnt_hyd: bool,
    seized: bool,
    /// The brake accumulators' application left, s.
    accumulator_s: f64,
    /// When each level-sensing circuit's leak began ([`Failures::rls_off`]'s order).
    leak_at: [Option<f64>; 6],
    /// When the main and the standby generator (the F-15's left and right) failed; None: up.
    gen_fault: [Option<f64>; 2],
    /// When the CAS's pitch, roll and yaw axes failed.
    cas_at: [Option<f64>; 3],
    burner: Burner,
    /// A store hangs now (the stores say so: [`Failures::set_hung`]).
    hung: bool,
    /// When the first engine reached its idle on the ground (s of flight time).
    started_at: Option<f64>,
    /// The F-15s' own emergencies.
    pub em: Emergencies,
}

impl Failures {
    /// Plans `f` to come `when`.
    pub fn plan(&mut self, f: Failure, when: When) {
        self.plan.push((f, when));
    }

    /// Starts `f` now (a dev hook, or a plan's time come).
    pub fn start(&mut self, f: Failure) {
        // A failure comes once; a fire put out may break out again (a lesson's second fire, training.md §15).
        if self.active & f.bit() != 0 && (f != Failure::EngineFire || self.fire) {
            return;
        }
        self.active |= f.bit();
        self.started |= f.bit();
        match f {
            Failure::EngineFire => {
                (self.fire, self.fire_low_s, self.fire_high_s) = (true, 0.0, 0.0);
                self.fire_standing = self.standing;
            }
            Failure::HydB => self.accumulator_s = ACCUMULATOR_S,
            Failure::GenMain => self.gen_fault[0] = self.gen_fault[0].or(Some(self.t)),
            Failure::GenBoth | Failure::GenEpu => self.gen_fault = self.gen_fault.map(|g| g.or(Some(self.t))),
            Failure::Leak(c) => self.leak_at[usize::from(c)] = Some(self.t),
            Failure::Cas(k) => self.cas_at[usize::from(k)] = Some(self.t),
            Failure::Utility => self.leak_at[5] = Some(self.t),
            Failure::SplitFlap => self.leak_at[1] = Some(self.t),
            Failure::AbBlowout(n) => self.burner = Burner::Due(n == 0),
            Failure::HungStore(_) => {}
            _ => self.em.start(f),
        }
    }

    /// One frame of `dt` s.
    pub fn step(&mut self, i: &Inputs, dt: f64) {
        if dt.is_nan() || dt <= 0.0 {
            return;
        }
        if i.on_ground {
            self.airborne_at = None;
            if i.ground_kt < ROLL_START_KT {
                self.roll_at = None;
            } else if self.roll_at.is_none() {
                self.roll_at = Some(self.t);
            }
        } else if self.airborne_at.is_none() {
            self.airborne_at = Some(self.t); // the lift-off came in this frame
            // A take-off roll's failure not come by the lift-off does not come on a later (landing) roll.
            // Nor does a start's.
            self.plan.retain(|(_, w)| !matches!(w, When::Roll(_) | When::RollAfter(_) | When::EngineStart(_)));
            self.roll_at = None;
        }
        self.t += dt;
        self.standing = i.on_ground && self.roll_at.is_none();
        if i.on_ground && i.running {
            self.started_at = self.started_at.or(Some(self.t));
        }
        let (t, airborne_at, roll_at, started_at) = (self.t, self.airborne_at, self.roll_at, self.started_at);
        let is_due = |w: &When| match *w {
            When::At(s) => t >= s,
            When::Roll(kt) => i.on_ground && i.ground_kt >= kt,
            When::RollAfter(s) => roll_at.is_some_and(|r| t - r >= s),
            When::EngineStart(s) => i.on_ground && started_at.is_some_and(|a| t - a >= s),
            When::Airborne(s) => airborne_at.is_some_and(|a| t - a >= s),
        };
        // Each plan comes once, on its own: a second plan of the same failure waits for its own moment.
        let due: Vec<Failure> = self.plan.iter().filter(|(_, w)| is_due(w)).map(|(f, _)| *f).collect();
        self.plan.retain(|(_, w)| !is_due(w));
        for f in due {
            self.start(f);
        }
        // The throttle at MIL or below resets the afterburner's control.
        let above = i.lever > crate::aircraft::MILITARY as f64 && !i.fuel_cut;
        self.burner = match self.burner {
            Burner::Due(lights) if above => Burner::Out(0.0, lights),
            Burner::Out(..) if !above => Burner::Good,
            Burner::Out(s, true) if s >= 2.0 * AB_RECYCLE_S => Burner::Good,
            Burner::Out(s, lights) => Burner::Out(s + dt, lights),
            b => b,
        };
        if self.fire {
            let low = i.lever <= FIRE_MIN_LEVER && !(self.fire_standing && i.on_ground);
            if i.fuel_cut || low {
                self.fire_low_s += dt;
                if self.fire_low_s >= FIRE_OUT_S {
                    self.fire = false;
                }
            } else {
                self.fire_low_s = 0.0;
                self.fire_high_s += dt;
                self.burnt_hyd |= self.fire_high_s >= FIRE_SPREAD_S;
                self.seized |= self.fire_high_s >= 2.0 * FIRE_SPREAD_S;
            }
        }
    }

    /// The failures started since the last call (bits of [`Failure::bit`]).
    pub fn take_started(&mut self) -> u128 {
        std::mem::take(&mut self.started)
    }

    /// `f` has started (it may be over: a fire out, an engine relit).
    pub fn on(&self, f: Failure) -> bool {
        self.active & f.bit() != 0
    }

    /// `f`'s sign shows now, so its steps are still to do; one that has no end in the air stays on.
    pub fn now(&self, f: Failure) -> bool {
        let here = match f {
            Failure::EngineFire => self.fire,
            Failure::AbBlowout(_) => self.ab_out(),
            Failure::HungStore(_) => self.hung,
            _ => true,
        };
        self.on(f) && self.em.now(f).unwrap_or(here)
    }

    /// The afterburner has blown out.
    pub fn ab_out(&self) -> bool {
        matches!(self.burner, Burner::Out(..))
    }

    /// The release failure on: 0 none, 1 a jettison frees the store it holds, 2 nothing does.
    pub fn hang_store(&self) -> u8 {
        match [1, 0].map(|n| self.on(Failure::HungStore(n))) {
            [true, _] => 2,
            [_, true] => 1,
            _ => 0,
        }
    }

    /// Whether a store hangs now.
    pub fn set_hung(&mut self, hung: bool) {
        self.hung = hung;
    }

    /// The fire put out by the extinguisher.
    pub fn put_out(&mut self) {
        self.fire = false;
    }

    /// The fire burns (ENG FIRE lit).
    pub fn fire(&self) -> bool {
        self.fire
    }

    /// The engine failed for good (a fire kept burning): it no longer runs or relights.
    pub fn seized(&self) -> bool {
        self.seized
    }

    /// Hydraulic systems A and B up (their pumps' own state; the engine's RPM is the gauge's).
    pub fn hyd_ok(&self) -> [bool; 2] {
        // System B is the utility system's circuit A: a leak that shuts it takes what the lesson's failure takes.
        [!self.on(Failure::HydA) && !self.burnt_hyd, !self.rls_off()[4]]
    }

    /// System B, the F-15's utility circuit A, lost.
    fn utl_a_lost(&self) -> bool {
        self.on(Failure::HydB) || self.on(Failure::Utility) || self.on(Failure::SplitFlap)
    }

    /// The circuits the reservoir level sensing has shut (PC1 A, PC1 B, PC2 A, PC2 B, UTL A, UTL B; TO 1F-15E-1
    /// p. 1-20): a leak in circuit A shuts it; one in circuit B shuts A first, then, the level still dropping,
    /// restores it and shuts B.
    pub fn rls_off(&self) -> [bool; 6] {
        let mut off = [false; 6];
        off[4] = self.utl_a_lost();
        for (c, at) in self.leak_at.iter().enumerate() {
            if let Some(at) = at {
                off[if c % 2 == 1 && self.t - at < RLS_B_S { c - 1 } else { c }] = true;
            }
        }
        off
    }

    /// The main and the standby generator up.
    pub fn gens_ok(&self) -> [bool; 2] {
        self.gen_fault.map(|g| g.is_none())
    }

    /// The F-15's GEN switch of [`Failures::gens_ok`]'s generator `i` cycled, OFF then ON: back once its fault is over
    /// ([`GEN_FAULT_S`]).
    pub fn cycle_gen(&mut self, i: usize) {
        self.gen_fault[i] = self.gen_fault[i].filter(|at| self.t - at < GEN_FAULT_S);
    }

    /// The EPU gets its automatic start with the generators off line ([`Failure::GenEpu`] takes it away).
    pub fn epu_auto(&self) -> bool {
        !self.on(Failure::GenEpu)
    }

    /// The gear held where it is by a failure: hydraulic system B lost (unless `alt_gear` lowers it), or the gear
    /// fault (nothing moves it).
    pub fn gear_held(&self, alt_gear: bool) -> bool {
        self.on(Failure::GearFault) || (self.utl_a_lost() && !alt_gear)
    }

    /// The F-15s' CAS axes (pitch, roll, yaw) with their fault now.
    pub fn cas_faults(&self) -> [bool; 3] {
        self.cas_at.map(|at| at.is_some_and(|at| self.t - at < CAS_FAULT_S))
    }

    /// The F-15s' pitch and roll ratios failed.
    pub fn ratios_failed(&self) -> [bool; 2] {
        [self.on(Failure::Ratio(0)), self.on(Failure::Ratio(1))]
    }

    /// The FLCS on its standby gains.
    pub fn standby_gains(&self) -> bool {
        self.on(Failure::StandbyGains)
    }

    /// The braking a pedal gives with system B lost: the accumulators' share, used up by the application
    /// (`applied` 0..1 for `dt` s). 1 with system B up.
    pub fn brakes(&mut self, applied: f64, dt: f64) -> f64 {
        if !self.on(Failure::HydB) {
            return 1.0;
        }
        let left = if self.accumulator_s > 0.0 { 1.0 } else { 0.0 };
        self.accumulator_s = (self.accumulator_s - applied.max(0.0) * dt).max(0.0);
        left
    }

    /// The brake accumulators' application left, s (system B lost).
    pub fn accumulator_s(&self) -> f64 {
        self.accumulator_s
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn air(lever: f64) -> Inputs {
        Inputs { on_ground: false, ground_kt: 300.0, lever, fuel_cut: false, ..Inputs::default() }
    }

    #[test]
    fn ids_round_trip_and_the_f35i_has_its_own() {
        for f in Failure::ALL {
            assert_eq!(Failure::from_id(f.id()), Some(f));
            let f16 = match f {
                Failure::Leak(_) => Err("no_hydraulic_systems"),
                Failure::XferPump => Err("no_transfer_pump_caution"),
                Failure::Cas(_) | Failure::Ratio(_) => Err("no_cas"),
                Failure::BurnThrough(_) => Err("no_burn_through_light"),
                Failure::Smoke(_) => Ok(()),
                _ if f.emergency() => Err("no_f15_emergencies"),
                _ => Ok(()),
            };
            let own = f.emergency() && !matches!(f, Failure::Smoke(_));
            assert!(!own || f.allowed(Systems::None, false).is_err(), "the F-35I, {f:?}");
            let f15 = if f == Failure::StandbyGains { Err("no_standby_gains") } else { Ok(()) };
            assert_eq!(f.allowed(Systems::F16, false), f16, "the Ra'am's own, {f:?}");
            assert_eq!(f.allowed(Systems::F15, true), f15, "the Ra'am's in its own terms, {f:?}");
        }
        assert_eq!(Failure::HydB.allowed(Systems::None, false), Err("no_hydraulic_systems"));
        assert_eq!(Failure::GenEpu.allowed(Systems::None, false), Err("no_epu"));
        for f in [Failure::EngineFire, Failure::Flameout, Failure::GenMain, Failure::StandbyGains] {
            assert_eq!(f.allowed(Systems::None, false), Ok(()), "{f:?}");
        }
        assert!(Failure::BurnThrough(0).allowed(Systems::F15, false).is_err(), "the Baz has no such light");
        assert!(Failure::AmadFire(0).warning(Systems::F15) && !Failure::Oil(0).warning(Systems::F15));
        assert!(Failure::HydB.warning(Systems::F16) && !Failure::HydB.warning(Systems::F15));
        assert_eq!(from_course("emer_gen", "airborne", 300.0, 1), Some((Failure::GenEpu, When::Airborne(300.0))));
        assert_eq!(When::parse("takeoff_roll", 100.0), Some(When::Roll(100.0)));
        assert_eq!(When::parse("later", 1.0), None);
        assert_eq!(from_course("hydraulic", "airborne", 300.0, 1), Some((Failure::HydB, When::Airborne(300.0))));
        assert_eq!(from_course("engine_fire_roll", "roll", 5.0, 0), Some((Failure::EngineFire, When::RollAfter(5.0))));
        assert_eq!(from_course("gear_fault", "roll", 8.0, 0), Some((Failure::GearFault, When::RollAfter(8.0))));
        let mut f = Failures::default();
        assert_eq!(
            from_course("trim_runaway", "airborne", 60.0, 0),
            Some((Failure::TrimRunaway, When::Airborne(60.0)))
        );
        assert_eq!(Failure::XferPump.allowed(Systems::F15, true), Ok(()));
        assert!(Failure::XferPump.allowed(Systems::F16, false).is_err());
        f.start(Failure::GearFault);
        assert!(f.gear_held(true) && !Failure::GearFault.warning(Systems::F16));
    }

    #[test]
    fn a_hung_store_shows_while_it_hangs() {
        for (seed, f, hang) in [(0, Failure::HungStore(0), 1), (1, Failure::HungStore(1), 2)] {
            assert_eq!(from_course("hung_store", "airborne", 60.0, seed), Some((f, When::Airborne(60.0))));
            let mut s = Failures::default();
            assert_eq!(s.hang_store(), 0);
            s.start(f);
            assert!(s.hang_store() == hang && s.on(f) && !s.now(f), "nothing released yet");
            s.set_hung(true);
            assert!(s.now(f));
            s.set_hung(false);
            assert!(!s.now(f), "jettisoned");
        }
    }

    #[test]
    fn a_cas_axis_resets_once_its_fault_is_over() {
        for (seed, f) in [(0, Failure::Cas(0)), (2, Failure::Cas(2)), (3, Failure::Ratio(0)), (9, Failure::Ratio(1))] {
            assert_eq!(from_course("cas", "airborne", 1.0, seed), Some((f, When::Airborne(1.0))));
            assert!(!f.warning(Systems::F15), "a caution");
        }
        let mut f = Failures::default();
        f.start(Failure::Cas(2));
        assert_eq!(f.cas_faults(), [false, false, true]);
        f.step(&air(0.5), CAS_FAULT_S + 0.1);
        assert_eq!(f.cas_faults(), [false; 3]);
    }

    #[test]
    fn plans_come_at_their_time_roll_speed_or_after_lift_off() {
        let mut f = Failures::default();
        f.plan(Failure::GenMain, When::At(10.0));
        f.plan(Failure::EngineFire, When::Roll(100.0));
        f.plan(Failure::HydA, When::Airborne(5.0));
        let roll = |kt| Inputs { on_ground: true, ground_kt: kt, lever: 1.0, fuel_cut: false, ..Inputs::default() };
        f.step(&roll(90.0), 9.0);
        assert_eq!(f.active, 0);
        f.step(&roll(110.0), 2.0);
        assert!(f.on(Failure::GenMain) && f.on(Failure::EngineFire) && !f.on(Failure::HydA));
        assert_eq!(f.take_started(), Failure::GenMain.bit() | Failure::EngineFire.bit());
        assert_eq!(f.take_started(), 0);
        f.step(&air(0.2), 4.0);
        assert!(!f.on(Failure::HydA));
        f.step(&air(0.2), 1.5);
        assert!(f.on(Failure::HydA) && f.hyd_ok() == [false, true]);
    }

    #[test]
    fn a_roll_failure_comes_seconds_into_the_roll_and_never_on_the_landing() {
        let mut f = Failures::default();
        f.plan(Failure::EngineFire, When::RollAfter(5.0));
        let ground = |kt| Inputs { on_ground: true, ground_kt: kt, lever: 1.0, fuel_cut: false, ..Inputs::default() };
        f.step(&ground(10.0), 30.0); // taxi: no roll yet
        f.step(&ground(60.0), 4.0);
        assert!(!f.fire());
        f.step(&ground(90.0), 1.5);
        assert!(f.fire(), "5 s into the roll");
        let mut f = Failures::default();
        f.plan(Failure::EngineFire, When::Roll(200.0)); // never reached on the roll
        f.step(&ground(150.0), 10.0);
        f.step(&air(0.9), 1.0);
        f.step(&ground(250.0), 1.0); // a landing roll
        assert!(!f.on(Failure::EngineFire));
    }

    #[test]
    fn a_lesson_has_a_fire_on_the_roll_then_one_in_flight() {
        let mut f = Failures::default();
        f.plan(Failure::EngineFire, When::Roll(100.0));
        f.plan(Failure::EngineFire, When::Airborne(60.0));
        let ground = |kt, lever| Inputs { on_ground: true, ground_kt: kt, lever, fuel_cut: false, ..Inputs::default() };
        f.step(&ground(110.0, 1.0), 1.0);
        assert!(f.fire(), "the roll's fire");
        f.take_started();
        f.step(&ground(0.0, 0.0), FIRE_OUT_S + 1.0); // the abort: stopped, the throttle back
        assert!(!f.fire(), "out");
        f.step(&ground(150.0, 1.0), 10.0); // the second take-off roll
        f.step(&air(0.9), 30.0);
        assert!(!f.fire());
        f.step(&air(0.9), 31.0);
        assert!(f.fire() && f.take_started() == Failure::EngineFire.bit(), "the flight's fire, 60 s after lift-off");
    }

    #[test]
    fn a_fire_goes_out_at_minimum_thrust_and_burns_through_above_it() {
        let mut f = Failures::default();
        f.start(Failure::EngineFire);
        f.step(&air(0.9), 30.0);
        f.step(&air(0.2), FIRE_OUT_S - 1.0);
        assert!(f.fire(), "not yet out");
        f.step(&air(0.9), 1.0); // back up: the count starts again
        f.step(&air(0.2), FIRE_OUT_S - 1.0);
        assert!(f.fire());
        f.step(&air(0.2), 1.0);
        assert!(!f.fire() && f.hyd_ok() == [true, true] && !f.seized());

        let mut f = Failures::default();
        f.start(Failure::EngineFire);
        f.step(&air(1.0), FIRE_SPREAD_S);
        assert!(f.fire() && !f.hyd_ok()[0] && !f.seized());
        f.step(&air(1.0), FIRE_SPREAD_S);
        assert!(f.seized());

        // On the ground the throttle to OFF (the fuel cut) puts it out.
        let mut f = Failures::default();
        f.start(Failure::EngineFire);
        f.step(
            &Inputs { on_ground: true, ground_kt: 0.0, lever: 0.0, fuel_cut: true, ..Inputs::default() },
            FIRE_OUT_S,
        );
        assert!(!f.fire());
    }

    #[test]
    fn generators_epu_and_the_brake_accumulators() {
        let mut f = Failures::default();
        f.start(Failure::GenMain);
        assert_eq!(f.gens_ok(), [false, true]);
        assert!(f.epu_auto());
        let mut f = Failures::default();
        f.start(Failure::GenEpu);
        assert_eq!(f.gens_ok(), [false, false]);
        assert!(!f.epu_auto());

        let mut f = Failures::default();
        assert_eq!(f.brakes(1.0, 1.0), 1.0);
        f.start(Failure::HydB);
        assert_eq!(f.brakes(1.0, ACCUMULATOR_S - 1.0), 1.0);
        assert_eq!(f.brakes(0.0, 100.0), 1.0, "unused, the accumulators keep their charge");
        assert_eq!(f.brakes(1.0, 1.0), 1.0);
        assert_eq!(f.brakes(1.0, 1.0), 0.0, "spent");
    }

    #[test]
    fn a_circuit_b_leak_shuts_a_first_then_b() {
        let mut f = Failures::default();
        let i = Inputs::default();
        f.start(Failure::Leak(1));
        assert_eq!(f.rls_off(), [true, false, false, false, false, false]);
        f.step(&i, RLS_B_S + 0.1);
        assert_eq!(f.rls_off(), [false, true, false, false, false, false]);
        f.start(Failure::Leak(2));
        f.start(Failure::HydB);
        assert_eq!(f.rls_off(), [false, true, true, false, true, false]);
        assert!(!f.hyd_ok()[1]);
        let mut utl = Failures::default();
        utl.start(Failure::Leak(5));
        assert_eq!(utl.hyd_ok(), [true, false], "a utility leak shuts A first, and its users with it");
        utl.step(&i, RLS_B_S + 0.1);
        assert_eq!(utl.hyd_ok(), [true, true], "a circuit B leak gives A back");
        assert_eq!(Failure::from_id("leak_utl_b"), Some(Failure::Leak(5)));
        assert!(Failure::Leak(0).allowed(Systems::F16, false).is_err() && !Failure::Leak(0).warning(Systems::F15));
    }
}
