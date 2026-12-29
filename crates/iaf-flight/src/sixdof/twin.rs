//! A twin's own systems (the F-15I Ra'am, modern-iaf/docs/flight-model.md §9.25): each engine's master switch and
//! engine control mode, the asymmetric thrust departure prevention system (ATDPS), the electrical power (the two
//! generators, the emergency generator, the JFS generator, external power and the ground power switches) and the
//! three hydraulic systems (PC1, PC2, utility) on the engines' pumps. Sources: TO 1F-15E-1 section I, "Engine",
//! "Electrical power supply system", "Hydraulic power supply system", "Secondary power system"; section II, "Starting
//! engines". The engines' own spool and start are `engine.rs` and `start.rs`; this module holds the switches and
//! what they power, as data the flight and the cockpit read.

/// Engine `RIGHT` is the flight's first engine (`SixDof`'s `engine` and start sequence), the one the TO starts first
/// ("The right engine is normally started first to permit checking utility hydraulic pressure with only the right
/// pump operating", TO p. 2-7); `LEFT` its second.
pub const RIGHT: usize = 0;
pub const LEFT: usize = 1;

/// The engine control's secondary mode (ENG CONTR OFF, a fault, the ATDPS): afterburner inhibited, thrust limited to
/// [`Jet::sec_thrust`](super::jets::Jet::sec_thrust) of the primary mode's military, the nozzle closed to its minimum,
/// under 5 % (the -220 engine's DEEC, TO 1F-15E-1 section I, "Engine"; inferred the same for the -229).
pub const SEC_NOZZLE: f32 = 3.0;
/// Below this RPM in the air the engine control may lock in SEC, and cycling ENG CONTR will not bring primary back
/// (TO section III, "Airstart"): taken as it does (inferred).
pub const SEC_LOCK_RPM: f64 = 12.0;

/// The ATDPS's "critical flight region" of "high dynamic pressures" (TO section I, "Engine", and section III): no
/// figure is given; 1,000 lb/ft² here, Pa (inferred: about Mach 0.8 at sea level).
pub const ATDPS_QBAR: f64 = 1_000.0 * 47.880_26;

/// A generator comes on line at about 56 % RPM (TO p. 1-18); the start's `StartSpec::generator_rpm`, 57 %, is the
/// same figure.
/// The emergency generator runs on the utility hydraulic system: "A single engine at about 18% or both engines at 12%
/// will provide enough hydraulic power for flight control and emergency generator operation" (TO section III, "Double
/// engine stall/stagnation/failure"). Its pumps' summed output, each pump's share of full pressure, at least
/// [`EMER_GEN_UTL`] (one pump at 18 % RPM).
pub const EMER_GEN_UTL: f32 = 0.18 / PUMP_FULL_RPM;
/// The flight controls start to go where the emergency generator does ("Imminent loss of control is indicated by loss
/// of the emergency generator", TO 1F-15E-1 p. 3-12) and are gone at this share of its flow (inferred).
const CONTROLS_LOST: f32 = 0.6;
/// On the ground in AUTO without external power the emergency generator shuts off this long after the first main
/// generator comes on line, s (TO p. 1-18A).
pub const EMER_GEN_GROUND_S: f64 = 30.0;

/// A pump gives its full pressure from this RPM (share of 100 %) and proportionally less below: the sim's pump line
/// (`instruments::HYD_FULL_RPM`, inferred).
pub const PUMP_FULL_RPM: f32 = crate::instruments::HYD_FULL_RPM;
/// The pumps' pressures, psi: PC1 and PC2 3,000; the utility system's left pump 3,000, right pump 2,775 (TO p. 1-21).
pub const PC_PSI: f32 = 3_000.0;
pub const UTL_L_PSI: f32 = 3_000.0;
pub const UTL_R_PSI: f32 = 2_775.0;
/// A pump's output pressure low (the L PUMP / R PUMP caution and the PC systems' low pressure), psi (inferred: the
/// F-16's HYD/OIL PRESS threshold, 1,000 psi).
pub const PUMP_LOW_PSI: f32 = 1_000.0;

/// The EMER GEN switch: AUTO, MAN, ISOLATE (TO p. 1-18A).
pub const EMER_GEN: [&str; 3] = ["AUTO", "MAN", "ISOLATE"];
/// The EXT PWR switch: OFF, NORM, RESET (springing back to NORM) (TO p. 1-19).
pub const EXT_PWR: [&str; 3] = ["OFF", "NORM", "RESET"];
/// The ground power panel's seven switches (TO p. 1-19, figure 1-7): 1, 2, 3, 4, CC, PACS, MPDP/AIU 1. Positions 0
/// AUTO (generator power only), 1 ON (also on external power); the three-position ones (1, CC, PACS, MPDP/AIU 1) 2 for
/// their third position, de-energized regardless of the source.
pub const GND_PWR: [&str; 7] =
    ["gnd_pwr_1", "gnd_pwr_2", "gnd_pwr_3", "gnd_pwr_4", "gnd_pwr_cc", "gnd_pwr_pacs", "gnd_pwr_mpdp"];
const GND_PWR_THREE: [bool; 7] = [true, false, false, false, true, true, true];
/// MPDP/AIU 1's index: the displays' processor, so the displays on external power.
const MPDP: usize = 6;

/// The utility system's circuit A in [`Hydraulics::rls_off`].
pub const UTL_A: usize = 4;

/// The switches of a twin (one per engine: [`RIGHT`], [`LEFT`]) and its power systems' state.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct TwinSystems {
    /// The guarded ENG MASTER switches: ON opens the engine's fuel shutoff valve; an engine is coupled to the JFS
    /// only with its master ON, and OFF cuts the fuel and decouples it (TO section I, "Engine").
    pub master: [bool; 2],
    /// The L / R ENG FIRE PUSH lights pressed (armed, the striped edge showing): the engine's bleed air and fuel shut
    /// off and the extinguisher armed for its bay; pressed again they restore it (TO section I, "Fire Warning /
    /// Extinguishing System").
    pub fire_push: [bool; 2],
    /// The AMAD FIRE PUSH light pressed (armed: the extinguisher for the gearbox bay), and the FIRE EXT switch held at
    /// DISCHARGE (TO pp. 1-8B, 1-9).
    pub amad_push: bool,
    pub discharge: bool,
    /// The INLET RAMP switches at EMERG: the ramps up and the bypass door closed whatever the air inlet controller says
    /// (TO section I, "Engine Air Induction System").
    pub ramp_emerg: [bool; 2],
    /// The ENG CONTR switches: ON the primary mode (the IDEEC), OFF the secondary mode (TO section I, "Engine").
    pub contr: [bool; 2],
    /// GEN L / GEN R (index [`RIGHT`], [`LEFT`]): ON brings the generator on line once its engine is at speed.
    pub gens: [bool; 2],
    /// The EMER GEN switch's index in [`EMER_GEN`].
    pub emer_gen: u8,
    /// The EXT PWR switch's index in [`EXT_PWR`] (RESET is held only while pressed: stored as NORM).
    pub ext_pwr: u8,
    /// The ground crew's power unit plugged in (the shelter's ground power unit), and its power established on the
    /// line: RESET does it (TO 1F-15A-1 pp. 1-20, 2-21: "External power switch - RESET"), OFF or the left generator
    /// coming on line ends it (inferred: it takes RESET again).
    pub ext_connected: bool,
    pub ext_line: bool,
    /// The JFS switch (TO 1F-15A-1 p. 1-9): ON arms the JFS and stays ON; the handle starts it ([`TwinSystems::jfs_run`]).
    /// OFF shuts it down.
    pub jfs_switch: bool,
    /// The JFS runs: from its first start until both engines sustain themselves (it shuts down by itself) or the switch
    /// goes OFF.
    pub jfs_run: bool,
    /// The ground power panel's switches ([`GND_PWR`]).
    pub gnd_pwr: [u8; 7],
    /// The engine control in SEC for good until a ground restart: fell below [`SEC_LOCK_RPM`] in the air.
    pub sec_locked: [bool; 2],
    /// The ATDPS has both engines in SEC.
    pub atdps: bool,
    /// ATDP TEST selected on the ENG format (TO p. 1-8A), and the secondary mode it holds: with the test selected, one
    /// ENG CONTR at OFF puts both engines in SEC; primary returns with both switches ON and the test deselected.
    pub atdp_test: bool,
    pub test_sec: bool,
    /// The first main generator came on line on the ground at this time (s of the flight), for the emergency
    /// generator's ground shut-off.
    first_gen_at: Option<f64>,
    /// The last step's power ([`Power`]) and hydraulics ([`Hydraulics`]).
    pub power: Power,
    pub hyd: Hydraulics,
}

impl Default for TwinSystems {
    /// A jet as the crew finds it: the engine control panel set (the TO's interior check: the generators ON, EMER
    /// GEN AUTO, ENG CONTR ON, the masters ON, TO p. 2-6), no external power, the ground power switches at AUTO.
    fn default() -> TwinSystems {
        TwinSystems {
            master: [true; 2],
            fire_push: [false; 2],
            amad_push: false,
            discharge: false,
            ramp_emerg: [false; 2],
            contr: [true; 2],
            gens: [true; 2],
            emer_gen: 0,
            ext_pwr: 1,
            ext_connected: false,
            ext_line: false,
            jfs_switch: true,
            jfs_run: false,
            gnd_pwr: [0; 7],
            sec_locked: [false; 2],
            atdps: false,
            atdp_test: false,
            test_sec: false,
            first_gen_at: None,
            power: Power::default(),
            hyd: Hydraulics::default(),
        }
    }
}

/// What powers what, after a step (TO pp. 1-17 to 1-19).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Power {
    /// Each generator on line ([`RIGHT`], [`LEFT`]); either powers every main bus when the other is off.
    pub gen_on: [bool; 2],
    /// External power on the buses.
    pub ext_on: bool,
    /// The emergency generator runs; isolated: ISOLATE restricts it.
    pub emer_gen: bool,
    /// The JFS generator runs (the JFS turning): intercom, the front utility light and the AMAD fire warning.
    pub jfs_gen: bool,
    /// The buses: the main AC/DC (a generator or external power), the essential AC/DC, the emergency/essential (the
    /// emergency boost pump, the hook, the air refuelling door, AFCS/CAS), the ground power switch 1 28 V DC (the
    /// engine monitor display), the rear cockpit's (removed at ISOLATE).
    pub main: bool,
    pub essential: bool,
    pub emer_ess: bool,
    pub gps1: bool,
    pub rear: bool,
    /// The displays have power on external power alone (MPDP/AIU 1 ON).
    pub ext_displays: bool,
    /// The cautions: L GEN, R GEN (index [`RIGHT`], [`LEFT`]; a generator off line, with the essential bus up), EMER
    /// BST ON, BST SYS MAL (TO p. 1-18A's table).
    pub gen_caution: [bool; 2],
    pub emer_bst_on: bool,
    pub bst_sys_mal: bool,
}

/// The hydraulic systems after a step, psi (TO p. 1-20): PC1 on the left engine's accessory drive, PC2 on the right's
/// (each AMAD drives one PC pump and one utility pump, TO p. 1-15; which PC system is whose is the hydraulic flow
/// diagram's, a picture: the left PC1 is inferred); the utility system on both its pumps.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Hydraulics {
    pub pc1: f32,
    pub pc2: f32,
    pub utl: f32,
    /// The L PUMP / R PUMP cautions (index [`RIGHT`], [`LEFT`]): that utility pump's output low.
    pub pump_low: [bool; 2],
    /// All the pumps' flow over what the flight controls (and the emergency generator, which goes first) need, 0…1
    /// ([`EMER_GEN_UTL`]).
    pub flow: f32,
    /// PC1 or PC2's pump low.
    pub pc_low: [bool; 2],
    /// The reservoir level sensing's circuits shut off (PC1 A, PC1 B, PC2 A, PC2 B, UTL A, UTL B): a leak in a circuit
    /// shuts it (`failures::Failures::rls_off`; the lesson's UTL A failure is `Failure::HydB`, [`UTL_A`]).
    pub rls_off: [bool; 6],
}

/// One step's inputs from the flight.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Inputs {
    pub t: f64,
    pub on_ground: bool,
    /// Each engine's RPM, % ([`RIGHT`], [`LEFT`]).
    pub rpm: [f64; 2],
    /// The generator's own RPM to come on line, %.
    pub generator_rpm: f64,
    /// The lesson's generator failures (`failures.rs`), [`RIGHT`], [`LEFT`]: that generator off line at any RPM.
    pub gens_failed: [bool; 2],
    /// The lesson's failure of the emergency generator's automatic start: AUTO does not bring it on line, MAN and
    /// ISOLATE do (TO 1F-15E-1 p. 3-23, "Double generator failure", step 1).
    pub emer_auto_failed: bool,
    /// A main fuel boost pump failed: AUTO brings the emergency generator and its boost pump on (TO 1F-15A-1 p. 1-12),
    /// and that pump failed (BST SYS MAL in place of EMER BST ON, p. 3-20).
    pub pump_failed: bool,
    pub emer_pump_failed: bool,
    /// The JFS turns an engine.
    pub jfs: bool,
    /// The flight's dynamic pressure, Pa, and whether an engine runs in afterburner while the other has lost its
    /// thrust (stopped, or its afterburner inhibited).
    pub qbar: f64,
    pub thrust_loss: bool,
    /// The hydraulics damage (flag 18): PC1 empty.
    pub hyd_damaged: bool,
    /// The lessons' hydraulic failures (`Failures::hyd_ok`): system A's up (PC1), system B's (the utility system's
    /// circuit A).
    pub hyd_ok: [bool; 2],
    /// The level sensing's shut circuits (`Failures::rls_off`).
    pub rls_off: [bool; 6],
}

impl TwinSystems {
    /// Engine `i` in the secondary mode: its ENG CONTR at OFF, locked there, or the ATDPS.
    pub fn sec(&self, i: usize) -> bool {
        !self.contr[i] || self.sec_locked[i] || self.atdps || self.test_sec
    }

    /// A switch by name: "eng_master_r" / "_l", "fire_push_r" / "_l", "amad_push" (0 out, 1 pressed),
    /// "discharge" (1 held), "eng_contr_r" / "_l", "gen_r" /
    /// "_l" (0 OFF, 1 ON), "emer_gen" ([`EMER_GEN`]), "ext_pwr" ([`EXT_PWR`]: RESET establishes the power and springs to
    /// NORM; `pos` -1 RESET, or OFF with the power on the line), "jfs_switch" (0 OFF, 1 ON), "ext_connected" (the ground
    /// power unit plugged in), the ground power panel's [`GND_PWR`]. `pos` -1: the next position, round to the first.
    /// None: no such switch.
    pub fn set(&mut self, name: &str, pos: i8) -> Option<()> {
        let side = |s: &str| match s {
            "r" => Some(RIGHT),
            "l" => Some(LEFT),
            _ => None,
        };
        let next = |now: u8, n: u8| if pos < 0 { (now + 1) % n } else { (pos as u8).min(n - 1) };
        let flip = |now: bool| next(u8::from(now), 2) == 1;
        if let Some(s) = name.strip_prefix("eng_master_") {
            let i = side(s)?;
            self.master[i] = flip(self.master[i]);
        } else if let Some(s) = name.strip_prefix("fire_push_") {
            let i = side(s)?;
            self.fire_push[i] = flip(self.fire_push[i]);
        } else if name == "amad_push" {
            self.amad_push = flip(self.amad_push);
        } else if name == "discharge" {
            self.discharge = flip(self.discharge);
        } else if let Some(s) = name.strip_prefix("ramp_") {
            let i = side(s)?;
            self.ramp_emerg[i] = flip(self.ramp_emerg[i]);
        } else if let Some(s) = name.strip_prefix("eng_contr_") {
            let i = side(s)?;
            self.contr[i] = flip(self.contr[i]);
        } else if let Some(s) = name.strip_prefix("gen_") {
            let i = side(s)?;
            self.gens[i] = flip(self.gens[i]);
        } else if name == "emer_gen" {
            self.emer_gen = next(self.emer_gen, EMER_GEN.len() as u8);
        } else if name == "ext_pwr" {
            let to = match pos {
                0.. => pos.min(2),
                _ if self.ext_line => 0,
                _ => 2,
            };
            self.ext_pwr = u8::from(to > 0); // RESET springs back to NORM
            self.ext_line = to == 2 && self.ext_connected || to == 1 && self.ext_line;
        } else if name == "jfs_switch" {
            self.jfs_switch = flip(self.jfs_switch);
        } else if name == "ext_connected" {
            self.ext_connected = flip(self.ext_connected);
        } else if name == "atdp_test" {
            self.atdp_test = flip(self.atdp_test);
        } else {
            let i = GND_PWR.iter().position(|n| *n == name)?;
            self.gnd_pwr[i] = next(self.gnd_pwr[i], if GND_PWR_THREE[i] { 3 } else { 2 });
        }
        Some(())
    }

    /// A switch's position ([`TwinSystems::set`]'s values); None: no such switch.
    pub fn get(&self, name: &str) -> Option<i8> {
        let side = |s: &str| match s {
            "r" => Some(RIGHT),
            "l" => Some(LEFT),
            _ => None,
        };
        Some(if let Some(s) = name.strip_prefix("eng_master_") {
            i8::from(self.master[side(s)?])
        } else if let Some(s) = name.strip_prefix("fire_push_") {
            i8::from(self.fire_push[side(s)?])
        } else if name == "amad_push" {
            i8::from(self.amad_push)
        } else if name == "discharge" {
            i8::from(self.discharge)
        } else if let Some(s) = name.strip_prefix("ramp_") {
            i8::from(self.ramp_emerg[side(s)?])
        } else if let Some(s) = name.strip_prefix("eng_contr_") {
            i8::from(self.contr[side(s)?])
        } else if let Some(s) = name.strip_prefix("gen_") {
            i8::from(self.gens[side(s)?])
        } else if name == "emer_gen" {
            self.emer_gen as i8
        } else if name == "ext_pwr" {
            self.ext_pwr as i8
        } else if name == "jfs_switch" {
            i8::from(self.jfs_switch)
        } else if name == "ext_connected" {
            i8::from(self.ext_connected)
        } else if name == "atdp_test" {
            i8::from(self.atdp_test)
        } else {
            self.gnd_pwr[GND_PWR.iter().position(|n| *n == name)?] as i8
        })
    }

    /// One step: the generators, the emergency generator, external power and the buses; the pumps' pressures; the
    /// ATDPS; the SEC lock.
    pub fn step(&mut self, i: &Inputs) {
        // The hydraulics: each pump's share of its full pressure from its engine's RPM.
        let k = |rpm: f64| (rpm as f32 / 100.0 / PUMP_FULL_RPM).clamp(0.0, 1.0);
        let (kr, kl) = (k(i.rpm[RIGHT]), k(i.rpm[LEFT]));
        let pc1 = if i.hyd_damaged || !i.hyd_ok[0] { 0.0 } else { PC_PSI * kl };
        let (utl_l, utl_r) = (UTL_L_PSI * kl, UTL_R_PSI * kr);
        self.hyd = Hydraulics {
            pc1,
            pc2: PC_PSI * kr,
            // Both pumps feed one system: the higher pressure reads (inferred).
            utl: utl_l.max(utl_r),
            flow: (((kr + kl) / EMER_GEN_UTL - CONTROLS_LOST) / (1.0 - CONTROLS_LOST)).clamp(0.0, 1.0),
            pump_low: [utl_r < PUMP_LOW_PSI, utl_l < PUMP_LOW_PSI],
            pc_low: [pc1 < PUMP_LOW_PSI, PC_PSI * kr < PUMP_LOW_PSI],
            rls_off: i.rls_off,
        };
        // The generators: on line with the switch ON and the engine at speed, unless failed.
        let gen_on = [0, 1].map(|e| self.gens[e] && !i.gens_failed[e] && i.rpm[e] >= i.generator_rpm);
        let gens = gen_on.iter().filter(|g| **g).count();
        if gens == 0 || !i.on_ground {
            self.first_gen_at = None;
        } else if self.first_gen_at.is_none() {
            self.first_gen_at = Some(i.t);
        }
        // External power: established by RESET, on the buses with the switch at NORM; once the left
        // generator is on line the whole system goes over to it, the right alone takes only its own buses (TO
        // p. 1-19).
        self.ext_line &= i.on_ground && self.ext_connected && self.ext_pwr == 1 && !gen_on[LEFT];
        let ext_on = self.ext_line;
        // The emergency generator: on the utility system's pumps; AUTO with a main generator off line (not with
        // external power; on the ground 30 s after the first generator came on line it shuts off), MAN and ISOLATE
        // whenever the pumps turn it (TO p. 1-18A).
        let turns = kr + kl >= EMER_GEN_UTL;
        let ground_off = self.first_gen_at.is_some_and(|at| i.t - at >= EMER_GEN_GROUND_S);
        let isolate = self.emer_gen == 2;
        let emer_gen = turns
            && match self.emer_gen {
                0 => !i.emer_auto_failed && (gens < 2 || i.pump_failed) && !(ext_on || i.on_ground && ground_off),
                _ => true,
            };
        // The JFS shuts down by itself after both engines have started (TO 1F-15A-1 p. 1-9).
        let started = !i.jfs && i.rpm.iter().all(|r| *r >= i.generator_rpm);
        self.jfs_run = (self.jfs_run || i.jfs) && self.jfs_switch && !started;
        let main = gens > 0 || ext_on;
        let essential = main || (emer_gen && !isolate);
        let emer_ess = main || emer_gen;
        // On the ground with one generator on line after the emergency generator shut off, the emergency boost pump
        // runs on a main bus: both cautions (TO p. 2-7, "EMER BST ON caution", and p. 1-18's table).
        let abnormal = i.on_ground && gens == 1 && !emer_gen && self.emer_gen == 0 && !ext_on;
        self.power = Power {
            gen_on,
            ext_on,
            emer_gen,
            jfs_gen: self.jfs_run,
            main,
            essential,
            emer_ess,
            gps1: essential || emer_gen,
            rear: essential && !isolate,
            ext_displays: ext_on && self.gnd_pwr[MPDP] == 1,
            gen_caution: [0, 1].map(|e| !gen_on[e] && essential),
            emer_bst_on: (emer_gen || abnormal) && !i.emer_pump_failed,
            bst_sys_mal: abnormal || i.emer_pump_failed,
        };
        // The SEC lock: in the air below 12 %.
        for e in 0..2 {
            if i.on_ground && i.rpm[e] <= 0.0 {
                self.sec_locked[e] = false;
            } else if !i.on_ground && i.rpm[e] > 0.0 && i.rpm[e] < SEC_LOCK_RPM {
                self.sec_locked[e] = true;
            }
        }
        // ATDP TEST: a low-speed ground test (TO p. 1-8A), dropped airborne.
        self.atdp_test &= i.on_ground;
        if self.atdp_test && self.contr.contains(&false) {
            self.test_sec = true;
        } else if !i.on_ground || (!self.atdp_test && self.contr == [true; 2]) {
            self.test_sec = false;
        }
        // The ATDPS: a large thrust loss on one engine in the critical region puts both in SEC; out of the region it
        // gives primary back (TO section I, "Engine").
        if i.qbar < ATDPS_QBAR {
            self.atdps = false;
        } else if i.thrust_loss {
            self.atdps = true;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn inputs(t: f64, rpm: [f64; 2]) -> Inputs {
        Inputs { t, on_ground: true, rpm, generator_rpm: 57.0, hyd_ok: [true; 2], ..Inputs::default() }
    }

    #[test]
    fn atdp_test_takes_both_engines_to_secondary() {
        let mut s = TwinSystems::default();
        let i = inputs(0.0, [65.0, 65.0]);
        s.set("eng_contr_l", 0);
        s.step(&i);
        assert!(s.sec(LEFT) && !s.sec(RIGHT), "no test: the one engine");
        s.set("atdp_test", 1);
        s.step(&i);
        assert!(s.sec(LEFT) && s.sec(RIGHT), "both under test");
        s.set("eng_contr_l", 1);
        s.step(&i);
        assert!(s.sec(RIGHT), "held while the test is selected");
        s.set("atdp_test", 0);
        s.step(&i);
        assert!(!s.sec(LEFT) && !s.sec(RIGHT));
    }

    #[test]
    fn the_right_engine_first_reads_the_right_utility_pump() {
        let mut s = TwinSystems::default();
        s.step(&inputs(0.0, [65.0, 0.0]));
        assert_eq!(s.hyd.utl, UTL_R_PSI);
        assert_eq!((s.hyd.pc1, s.hyd.pc2), (0.0, PC_PSI));
        assert_eq!(s.hyd.pump_low, [false, true]);
        s.step(&inputs(1.0, [65.0, 65.0]));
        assert_eq!(s.hyd.utl, UTL_L_PSI);
    }

    #[test]
    fn the_emergency_generator_on_the_ground() {
        // The first generator on line: the emergency generator runs (EMER BST ON), 30 s later it shuts off and both
        // cautions light; the second generator puts both out.
        let mut s = TwinSystems::default();
        s.step(&inputs(0.0, [60.0, 0.0]));
        assert!(s.power.emer_gen && s.power.emer_bst_on && !s.power.bst_sys_mal);
        assert_eq!(s.power.gen_caution, [false, true]);
        s.step(&inputs(31.0, [60.0, 0.0]));
        assert!(!s.power.emer_gen && s.power.emer_bst_on && s.power.bst_sys_mal);
        s.step(&inputs(40.0, [60.0, 60.0]));
        assert!(!s.power.emer_bst_on && !s.power.bst_sys_mal && s.power.gen_caution == [false, false]);
    }

    #[test]
    fn in_the_air_both_generators_lost() {
        // Windmilling at 12 % each: the emergency generator holds the essential buses; ISOLATE keeps only its own
        // and the engine monitor's.
        let mut s = TwinSystems::default();
        let air = Inputs { on_ground: false, ..inputs(0.0, [12.0, 12.0]) };
        s.step(&air);
        assert!(s.power.emer_gen && s.power.essential && !s.power.main && s.power.rear);
        s.set("emer_gen", 2);
        s.step(&air);
        assert!(s.power.emer_gen && !s.power.essential && s.power.emer_ess && s.power.gps1 && !s.power.rear);
        // One engine at 10 %: too little hydraulic power to turn it.
        s.step(&Inputs { on_ground: false, ..inputs(1.0, [10.0, 0.0]) });
        assert!(!s.power.emer_gen && !s.power.gps1);
    }

    #[test]
    fn the_lessons_generator_and_hydraulic_failures() {
        // One generator (TO p. 3-23, "Generator failure"): L GEN OUT, the right carries the jet and the emergency
        // generator comes on in AUTO (EMER BST ON).
        let mut s = TwinSystems::default();
        let air = Inputs { on_ground: false, gens_failed: [false, true], ..inputs(0.0, [90.0, 90.0]) };
        s.step(&air);
        assert_eq!(s.power.gen_on, [true, false]);
        assert!(s.power.main && s.power.emer_gen && s.power.emer_bst_on && s.power.gen_caution == [false, true]);
        // Both, and AUTO fails to bring the emergency generator: the buses dark until MAN (p. 3-23, step 1).
        let both = Inputs { gens_failed: [true, true], emer_auto_failed: true, ..air };
        s.step(&both);
        assert!(!s.power.main && !s.power.emer_gen && !s.power.essential && !s.power.emer_bst_on);
        s.set("emer_gen", 1);
        s.step(&both);
        assert!(s.power.emer_gen && s.power.essential && s.power.emer_bst_on && !s.power.main);
        // UTL A (`Failure::HydB`): its circuit shut, PC2 and the utility pumps' pressure kept; PC1 (`HydA`) at zero.
        let mut rls_off = [false; 6];
        rls_off[UTL_A] = true;
        s.step(&Inputs { hyd_ok: [false, false], rls_off, ..air });
        assert!(s.hyd.rls_off[UTL_A] && s.hyd.rls_off.iter().filter(|c| **c).count() == 1);
        assert_eq!((s.hyd.pc1, s.hyd.pc2, s.hyd.utl), (0.0, PC_PSI, UTL_L_PSI));
        assert_eq!(s.hyd.pc_low, [true, false]);
    }

    #[test]
    fn external_power_until_the_left_generator() {
        let mut s = TwinSystems::default();
        s.set("ext_connected", 1);
        s.set("gnd_pwr_mpdp", 1);
        s.step(&inputs(0.0, [0.0, 0.0]));
        assert!(!s.power.main && !s.power.essential, "GEN switches ON, the unit plugged in: no power by themselves");
        s.set("ext_pwr", 2);
        s.step(&inputs(0.0, [0.0, 0.0]));
        assert!(s.power.ext_on && s.power.main && s.power.ext_displays && !s.power.emer_gen);
        s.step(&inputs(1.0, [60.0, 0.0]));
        assert!(s.power.ext_on, "the right generator takes only its own buses");
        s.step(&inputs(2.0, [60.0, 60.0]));
        assert!(!s.power.ext_on && s.power.main);
        assert_eq!(s.get("gnd_pwr_mpdp"), Some(1));
        s.set("gnd_pwr_mpdp", -1);
        assert_eq!(s.get("gnd_pwr_mpdp"), Some(2));
        s.set("ext_pwr", 2);
        assert_eq!(s.get("ext_pwr"), Some(1), "RESET springs back to NORM");
    }

    #[test]
    fn the_jfs_runs_until_both_engines_do_or_its_switch_goes_off() {
        let mut s = TwinSystems::default();
        let mut run = |jfs: bool, rpm: [f64; 2]| {
            s.step(&Inputs { jfs, ..inputs(0.0, rpm) });
            (s.power.jfs_gen, s.jfs_switch)
        };
        assert_eq!(run(true, [10.0, 0.0]), (true, true));
        assert_eq!(run(false, [65.0, 0.0]), (true, true), "between the engines it runs on");
        assert_eq!(run(true, [65.0, 30.0]), (true, true));
        assert_eq!(run(false, [65.0, 65.0]), (false, true), "both started: it shuts down, the switch stays ON");
        run(true, [10.0, 0.0]);
        s.set("jfs_switch", 0);
        s.step(&inputs(1.0, [10.0, 0.0]));
        assert!(!s.power.jfs_gen, "the switch OFF");
    }

    #[test]
    fn atdps_and_the_sec_lock() {
        let mut s = TwinSystems::default();
        let mut i = Inputs { on_ground: false, qbar: ATDPS_QBAR * 1.2, thrust_loss: true, ..inputs(0.0, [90.0, 90.0]) };
        s.step(&i);
        assert!(s.atdps && s.sec(RIGHT) && s.sec(LEFT));
        i.thrust_loss = false;
        s.step(&i);
        assert!(s.atdps, "held while in the region");
        i.qbar = ATDPS_QBAR * 0.5;
        s.step(&i);
        assert!(!s.sec(RIGHT));
        i.rpm = [90.0, 8.0];
        s.step(&i);
        assert!(s.sec(LEFT) && !s.sec(RIGHT));
        s.set("eng_contr_l", 0);
        s.set("eng_contr_l", 1);
        assert!(s.sec(LEFT), "cycling the switch does not restore it");
    }
}
