//! The 3D cockpit's rules each frame (`shared/cockpit/cockpit3d.gd`, docs/cockpit.md "3D cockpit"): FlightGear's
//! property names resolved once to our cockpit state, the animated parts' transforms, the textures' scrolls, the lamps
//! lit, the caution panel's acknowledgements and the pilot fault list. GDScript gathers the frame's inputs once
//! (`INPUTS`, the switches named by `switch_names`, the fault list's flags) and applies the results to the nodes and
//! materials.

use std::collections::HashMap;

use iaf_flight::ows::Law;

/// The frame's inputs, in this order (cockpit3d.gd `_inputs`): the cockpit state's values the needles and lamps read.
pub const INPUTS: [&str; 119] = [
    "ias_kt",
    "alt_ft", // the altimeter's (gauges.gd altitude)
    "mach",
    "vs_fpm",
    "rpm", // 0..1
    "ftit_c",
    "nozzle", // %
    "oil_psi",
    "roll",
    "pitch",
    "heading",
    "throttle",
    "afterburner",
    "tod", // s
    "stick_y",
    "stick_x",
    "hud_sym", // Settings.hud_brightness
    "mfd_brt", // Settings.mfd_brightness
    "hud_brt_switch",
    "yaw_rate_dps",
    "lateral_g",
    "normal_g",
    "ils_live",
    "pnp_x",
    "pnp_y",
    "hyd_a", // 0..1 of HYD_PSI
    "hyd_b",
    "hyd_utl",      // the F-15I's UTL (IafFlight hyd_ab[2]; hyd_a on a jet without one)
    "cabin_alt_ft", // the pressure schedule's
    "jet_alt_ft",   // the jet's own (state alt_ft)
    "hydrazine_min",
    "lox_l",
    "gear_down", // the handle
    "aoa",
    "fuel_fwd", // the FUEL QTY needles and total (cockpit3d.gd _fuel_qty)
    "fuel_aft",
    "fuel_total",
    "fuel_flow_pph",
    "power",       // cockpit.power: 0 off, 1 battery, 2 main
    "ind_caution", // cockpit.indicators[0], [1], [2], [6]
    "ind_fire1",
    "ind_fire2",
    "ind_ecm",
    "flcs", // the state's `better` lamps
    "to_ldg_config",
    "ar_nws",
    "hyd_bar", // better.hyd (bar)
    "aoa_index",
    "ar_contact",
    "ar_disc",
    "phase",    // PHASE_*
    "leg_nose", // gear_legs: 2 down and locked
    "leg_left",
    "leg_right",
    "tf_fail",
    "nav_active",
    "canopy_open",
    "bit_fail", // an MFD's FLCS BIT ended in FAIL
    "ufc_up",
    "twd_open",
    "twd_unknowns",
    "twd_sep",
    "twd_testing",
    "fuel_low_aft", // IafFlight.fuel_low [0], [1]
    "fuel_low_fwd",
    "stores_mismatch",
    "ticks_ms",
    "tas_kt",
    "rwr_launch",
    "epu_commanded",
    "epu_hydrazine",
    "epu_run",
    "systems", // Modern IAF's per-system power (cockpit.systems not empty)
    "lamp_test",
    "law_ft",   // the F-15I's LAW height, -1 with LAW off (the UFC's alow_ft)
    "agl_ft",   // the radar altimeter's height, -1 with none (off, OVERRIDE, out of track)
    "airborne", // the weight off the wheels
    "emis_lmt", // the F-15I's UFC EMIS LMT selected
    "chaff_n",  // the chaff left, -1 with no dispenser (stores.displayed(10))
    "flare_n",
    "chaff_bingo", // the CMDS's BINGO quantities
    "flare_bingo",
    "chaff_ago_s", // seconds since the last chaff release (player_weapons.gd dispensed_at)
    "flare_ago_s",
    "ecs_air",     // conditioned air reaches the cockpit (IafFlight.cabin ecs_air), -1 on a jet without an ECS
    "av_bit_fail", // a BIT ended in NO GO (the F-15I's CAS BIT, IafFlight.f15_systems bit 3)
    "ind_ai",      // the RWR's AI / SAM lamps (cockpit.indicators[3], [4]; rwr.gd lamps)
    "ind_sam",
    "cm_running",  // the CMDS runs a program (IafEws cmds_state running)
    "ar_ready",    // the air refuelling door open on its hydraulics (cockpit3d.gd ar_ready, the tanker's rule)
    "master_mode", // the F-15I's master mode (IafMpd: 0 NAV, 1 A/A, 2 A/G, 3 INST), -1 on another jet
    "radar_lock",
    "shoot",         // the HUD's shoot cue
    "hud_on",        // the HUD powered
    "hud_failed",    // the HUD's damage flag
    "flaps",         // the F-15I's flaps' travel, 0 up … 1 down (IafFlight.f15_systems flaps), 0 on another jet
    "tf_clear_ft",   // the set clearance the terrain following radar holds, -1 with it not operating
    "to_trim_light", // the F-15I's T/O TRIM light (IafFlight.f15_systems to_trim_light)
    "vtrs_rec",      // the F-15I's VTRS recording (IafMpd vtrs)
    "vtrs_eot",      // its tape at the end
    "oxy_psi",       // the oxygen regulator's supply pressure, psi (IafFlight.cabin)
    "pitch_ratio",   // the F-15's pitch ratio, 0.05 to 1 (IafFlight.f15_systems)
    "gear_warning",  // the F-15C's: the gear handle's red light
    "jfs_run",       // the F-15's JFS runs (its READY light), -1 on another jet: its JFS switch and engine tell
    // Each engine's own (IafFlight.instruments), left and right; `ftit_c`, `nozzle` and `oil_psi` are the left's.
    "rpm_l", // 0..1
    "rpm_r",
    "ftit_r_c",
    "nozzle_r", // %
    "oil_r_psi",
    "fuel_flow_l_pph",
    "fuel_flow_r_pph",
    "engine_sec", // the F-16's engine in its secondary mode (IafFlight.instruments)
    // The F-15C's main airspeed indicator and altimeter (IafFlight.instruments), wrong with the air data failed.
    "main_ias_kt",
    "main_alt_ft",
    "m4_reply", // the F-15s' IFF REPLY light (IafUfc.f15_step)
    "obstacle", // the terrain following's fly-up is for an obstacle ahead (nav_pod::FlyUp::Obstacle)
    // The F-15s' standby attitude indicator (sixdof::standby): roll and pitch, deg, and its OFF flag.
    "sby_roll",
    "sby_pitch",
    "sby_off",
];

fn slot(name: &str) -> usize {
    INPUTS.iter().position(|n| *n == name).unwrap_or_else(|| panic!("no input {name}"))
}

/// The engine start's phase (start.rs Phase::name): "off", "starter", "running", any other.
pub const PHASE_OFF: f64 = 0.0;
pub const PHASE_STARTER: f64 = 1.0;
pub const PHASE_RUNNING: f64 = 2.0;
pub const PHASE_OTHER: f64 = 3.0;

/// The F-16's normal hydraulic pressure, psi.
pub const HYD_PSI: f64 = 3000.0;
/// HYD / OIL PRESS's threshold: 1000 psi in the game's pressure (bar).
pub const HYD_LOW: f64 = 1000.0 / 14.504;
/// FlightGear's slip ball: our specific forces in g to ft/s².
const FT_S2_PER_G: f64 = 32.174;
/// OXY LOW below this, L.
const LOX_LOW_L: f64 = 0.5;
/// The generators on line from this rpm (start.rs JFS generator_rpm).
const EPU_GEN_RPM: f64 = 0.52;
/// The RWR's launch lamp's blink half-period, ms.
const BLINK_MS: f64 = 300.0;
/// The F-15I's CHAFF / FLARE lights flash this long after a release ("dispensing", TO 1F-15E-1 p. 3-45; inferred).
const DISPENSING_S: f64 = 1.0;

/// The LOW ALT light's share of the terrain following's set clearance (TO 1F-15E-1 pp. 1-89, 3-44).
const TF_LOW: f64 = 0.75;
/// The flaps this near an end of their travel (0…1) are at it (inferred).
const FLAP_END: f64 = 0.01;

const CLOCK_OFFSET: &str = "instrumentation/clock/offset-sec";
const AIR_SOURCE: &str = "controls/ventilation/airconditioning-source";
const LE_FLAPS: &str = "f16/fcs/le-flaps-switch";
const JFS: &str = "f16/engine/jfs-start-switch";
const PROBE_HEAT: &str = "f16/avionics/probe-heat-switch";
const FIRE_TEST: &str = "controls/test/test-panel/fire-ovht-test";
/// The F-15I's FIRE TEST / EXTINGUISHER switch: -1 TEST, 0 OFF, 1 DISCHARGE (TO 1F-15E-1 p. 1-9).
const FIRE_EXT: &str = "f15i/fire/ext";
const ADV_MODE: &str = "f16/fcs/adv-mode-sel";
const SPIDER: &str = "f16/canopy/spider";
const DBU: &str = "f16/fcs/digital-backup";
const FLCS_PWR_TEST: &str = "fdm/jsbsim/elec/switches/flcs-pwr-test";
const EPU_TEST: &str = "controls/test/test-panel/epu-test";
const BIT: &str = "f16/fcs/bit";
const AVTR: &str = "controls/test/avtr-test";
const HOOK: &str = "f16/cockpit/tailhook-handle";

/// The pilot fault list's lines by the damage flags (docs/damage.md §5.2), warnings first: the flags that raise it (the
/// damage flags 0..24, the autopilot's 32 A/P FAIL, 33 A/P DEGR, a lesson's failures from 34: cockpit.gd pfl_flags),
/// its class (0 FLCS warning, 1 FLCS, 2 ENG, 3 AV), its text. The texts are FlightGear's fault list's (failures.nas,
/// from GR1F-F16CJ-34-1 p. 1-475); the AB, gun and ECM lines are ours (inferred). ISA ALL FAIL for a hydraulic system
/// lost (T.O. GR1F-16CJ-1 p. 3-123), FLCS ADC FAIL and STBY GAIN for the dual air data failure (p. 3-108).
pub const FAULTS: [(&[usize], u8, &str); 23] = [
    (&[16, 17, 34], 0, ">FIRE          <"),
    (&[39], 0, ">STBY GAIN     <"),
    (&[24], 0, ">FLCS BIT  FAIL<"),
    (&[36], 1, " ISA  ALL  FAIL "),
    (&[39], 1, " FLCS ADC  FAIL "),
    (&[18], 1, " HYD  A    FAIL "),
    (&[4], 1, " ISA  FLAP FAIL "),
    (&[5], 1, " SPD  BRAK FAIL "),
    (&[7, 40], 1, " GEAR      FAIL "),
    (&[6, 32], 1, " FLCS A/P  FAIL "),
    (&[33], 1, " FLCS A/P  DEGR "),
    (&[2, 3, 22, 23, 35], 2, " ENG       FAIL "),
    (&[8, 9], 2, " ENG  AB   FAIL "),
    (&[10], 2, " TANK LEAK      "),
    (&[19, 21, 37], 3, " GEN  MAIN FAIL "),
    (&[21, 38], 3, " GEN  STBY FAIL "),
    (&[15], 3, " FCR       FAIL "),
    (&[14], 3, " RWR  DEGR      "),
    (&[12], 3, " HUD       FAIL "),
    (&[11], 3, " AIR  DATA FAIL "),
    (&[20], 3, " FCC       FAIL "),
    (&[13], 3, " GUN       FAIL "),
    (&[1], 3, " ECM       FAIL "),
];

/// The FAULTS rows active in the fault list's `flags`.
pub fn pfl_faults(flags: &[bool]) -> Vec<usize> {
    let on = |i: usize| flags.get(i).copied().unwrap_or(false);
    (0..FAULTS.len()).filter(|&r| FAULTS[r].0.iter().any(|&i| on(i))).collect()
}

/// Where a property's value comes from.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Src {
    In(usize),
    /// An input × a factor, or ÷ a divisor (as the GDScript wrote each).
    Mul(usize, f64),
    Div(usize, f64),
    Aug,
    Clock,
    Elevator,
    TurnRate,
    Slip,
    GsNeedle,
    LocNeedle,
    HydPsi(usize),
    CabinAlt,
    Const(f64),
    GearDown,
    Switch(usize),
    /// The fuel totaliser's drum of that digit's weight.
    FuelDrum(f64),
    /// The fuel flow's digit of that weight.
    FuelFlow(f64),
}

/// How a record maps its value: FlightGear's table, else factor · value + offset, clamped.
#[derive(Clone, Debug)]
pub enum Map {
    Table(Vec<(f64, f64)>),
    Linear { factor: f64, offset: f64, min: f64, max: f64 },
}

impl Map {
    /// The angle (deg; a translate's distance, m) for `x`.
    pub fn eval(&self, x: f64) -> f64 {
        match self {
            Map::Table(t) => {
                if x <= t[0].0 {
                    return t[0].1;
                }
                for i in 1..t.len() {
                    if x <= t[i].0 {
                        let (a, b) = (t[i - 1], t[i]);
                        let w = (x - a.0) / (b.0 - a.0);
                        return a.1 + (b.1 - a.1) * w;
                    }
                }
                t[t.len() - 1].1
            }
            Map::Linear { factor, offset, min, max } => (x * factor + offset).max(*min).min(*max),
        }
    }
}

/// One animation record: a rotation about `axis` through `centre` (the part's rest origin + centre), or a slide
/// along `axis`.
#[derive(Clone, Debug)]
pub struct Rec {
    pub prop: String,
    pub translate: bool,
    pub axis: [f32; 3],
    pub centre: [f32; 3],
    pub map: Map,
}

/// A texture scroll's record: moved by factor · value + offset along `axis` (u, v).
#[derive(Clone, Debug)]
pub struct Scroll {
    pub prop: String,
    pub axis: [f64; 2],
    pub factor: f64,
    pub offset: f64,
}

/// A transform as Godot's Transform3D: the basis's rows, then the origin.
pub type Xf = [f32; 12];

/// Godot's `Basis(axis, angle)` (Basis::set_axis_angle, in single precision as Godot's real_t).
fn axis_angle(a: [f32; 3], angle: f32) -> [f32; 9] {
    let sq = [a[0] * a[0], a[1] * a[1], a[2] * a[2]];
    let c = angle.cos();
    let s = angle.sin();
    let t = 1.0 - c;
    let mut r = [0.0f32; 9];
    r[0] = sq[0] + c * (1.0 - sq[0]);
    r[4] = sq[1] + c * (1.0 - sq[1]);
    r[8] = sq[2] + c * (1.0 - sq[2]);
    let (xyzt, zyxs) = (a[0] * a[1] * t, a[2] * s);
    r[1] = xyzt - zyxs;
    r[3] = xyzt + zyxs;
    let (xyzt, zyxs) = (a[0] * a[2] * t, a[1] * s);
    r[2] = xyzt + zyxs;
    r[6] = xyzt - zyxs;
    let (xyzt, zyxs) = (a[1] * a[2] * t, a[0] * s);
    r[5] = xyzt - zyxs;
    r[7] = xyzt + zyxs;
    r
}

fn dot(a: [f32; 3], b: [f32; 3]) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn row(b: &[f32], i: usize) -> [f32; 3] {
    [b[3 * i], b[3 * i + 1], b[3 * i + 2]]
}

fn col(b: &[f32], j: usize) -> [f32; 3] {
    [b[j], b[3 + j], b[6 + j]]
}

/// Basis × vector (Godot's Basis::xform).
fn xform(b: &[f32], v: [f32; 3]) -> [f32; 3] {
    [dot(row(b, 0), v), dot(row(b, 1), v), dot(row(b, 2), v)]
}

/// Godot's `Transform3D(b, o) * x`.
fn compose(b: &[f32; 9], o: [f32; 3], x: &Xf) -> Xf {
    let mut r = [0.0f32; 12];
    for i in 0..3 {
        for j in 0..3 {
            r[3 * i + j] = dot(row(b, i), col(&x[..9], j));
        }
    }
    let p = xform(b, [x[9], x[10], x[11]]);
    r[9] = p[0] + o[0];
    r[10] = p[1] + o[1];
    r[11] = p[2] + o[2];
    r
}

const IDENTITY: [f32; 9] = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0];

/// The lamps the rules know (cockpit3d.gd's lamp keys); any other key stays dark.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
enum Lamp {
    MasterCaution,
    EngFire,
    Flcs,
    ToLdgConfig,
    ArNws,
    ArDisc,
    Engine,
    HydOilPress,
    AoaSlow,
    AoaOnSpeed,
    AoaFast,
    GearNose,
    GearLeft,
    GearRight,
    GearTransit,
    TfFail,
    Obst,
    AdvStby,
    AdvActive,
    Canopy,
    DbuOn,
    MainGen,
    StbyGen,
    FlcsPmg,
    FlcsRly,
    ToFlcs,
    FlcsPwr,
    JfsRun,
    FlcsBitFail,
    FlcsBitRun,
    Avtr,
    EcmEnbl,
    TwdPri,
    TwdUnk,
    TwdSep,
    TwdTest,
    ElecSys,
    EngineFault,
    Avionics,
    FltContSys,
    Adc,
    LeFlaps,
    Hook,
    CabinPress,
    Sec,
    FwdFuelLow,
    AftFuelLow,
    StoresConfig,
    Overheat,
    ProbeHeat,
    Ecm,
    EquipHot,
    RwrLaunch,
    EpuRun,
    EpuAir,
    EpuHydrazine,
    EpuGen,
    OxyLow,
    AntiSkid,
    StbyGains,
    ArRdy,
    LockShoot,
    /// A master mode button's light (the HUD control panel's NAV, A/A, A/G, INST by `master_mode`).
    MasterMode(u8),
    HudBit,
    EngFireL,
    EngFireR,
    LowAlt,
    FlapTransit,
    FlapDown,
    EmisLmt,
    BurnThruL,
    BurnThruR,
    AmadFire,
    RwrAi,
    RwrSam,
    CmProgram,
    CmChaff,
    CmFlare,
    CmMinimum,
    DisplFloLo,
    AvBit,
    /// The F-15I's caution lights panel light lit by its MPD / MPCD cautions ([`JET_LAMPS`]' index).
    Jet(u8),
    /// The F-15I's CAS panel's T/O TRIM light, the IFF panel's MODE 4 REPLY light, the VTRS panel's RCD and EOT.
    ToTrimLight,
    M4Reply,
    VtrsRec,
    VtrsEot,
}

/// The F-15s' caution lights panel lights the sim's cautions light (TO 1F-15E-1 p. 3-45: the yellow caution lights;
/// pp. 1-37 to 1-38: ENGINE, FLT CONTR and HYD the major category lights; from XFER PUMP on, the F-15C panel's own
/// lights, TO 1F-15A-1 FO-1): (lamp key, legend in iaf-flight `SixDof::cautions15`); a key of two rows lights on either.
pub const JET_LAMPS: [(&str, &str); 32] = [
    ("jet_engine", "ENGINE"),
    ("jet_flt_contr", "FLT CONTR"),
    ("jet_hyd", "HYD"),
    ("jet_emer_bst_on", "EMER BST ON"),
    ("jet_bst_sys_mal", "BST SYS MAL"),
    ("jet_fuel_low", "FUEL LOW"),
    ("jet_l_gen", "L GEN"),
    ("jet_r_gen", "R GEN"),
    ("jet_xfer_pump", "XFER PUMP"),
    ("jet_bingo", "BINGO FUEL"),
    ("jet_cas_pitch", "CAS PITCH"),
    ("jet_cas_roll", "CAS ROLL"),
    ("jet_cas_yaw", "CAS YAW"),
    ("jet_pitch_ratio", "PITCH RATIO"),
    ("jet_roll_ratio", "ROLL RATIO"),
    ("jet_anti_skid", "ANTI-SKID"),
    ("jet_hook", "HOOK"),
    ("jet_oxygen", "OXY LOW"),
    ("jet_l_eng_contr", "L ENG CONTR"),
    ("jet_r_eng_contr", "R ENG CONTR"),
    ("jet_oil_press", "L OIL PRESS"),
    ("jet_oil_press", "R OIL PRESS"),
    ("jet_mode4", "IFF MODE 4"),
    ("jet_auto_plt", "AUTO PLT"),
    ("jet_l_bst_pump", "L BST PUMP"),
    ("jet_r_bst_pump", "R BST PUMP"),
    ("jet_l_bleed_air", "L BLEED AIR"),
    ("jet_r_bleed_air", "R BLEED AIR"),
    ("jet_ecs", "ECS"),
    ("jet_jfs_low", "JFS LOW"),
    ("jet_l_inlet", "L INLET"),
    ("jet_r_inlet", "R INLET"),
];

fn lamp_of(key: &str) -> Option<Lamp> {
    use Lamp::*;
    Some(match key {
        "master_caution" => MasterCaution,
        "eng_fire" => EngFire,
        "eng_fire_l" => EngFireL,
        "eng_fire_r" => EngFireR,
        "flcs" => Flcs,
        "to_ldg_config" => ToLdgConfig,
        "ar_nws" => ArNws,
        "ar_disc" => ArDisc,
        "engine" => Engine,
        "hyd_oil_press" => HydOilPress,
        "aoa_slow" => AoaSlow,
        "aoa_on_speed" => AoaOnSpeed,
        "aoa_fast" => AoaFast,
        "gear_nose" => GearNose,
        "gear_left" => GearLeft,
        "gear_right" => GearRight,
        "gear_transit" => GearTransit,
        "tf_fail" => TfFail,
        "obst" => Obst,
        "adv_stby" => AdvStby,
        "adv_active" => AdvActive,
        "canopy" => Canopy,
        "dbu_on" => DbuOn,
        "main_gen" => MainGen,
        "stby_gen" => StbyGen,
        "flcs_pmg" => FlcsPmg,
        "flcs_rly" => FlcsRly,
        "to_flcs" => ToFlcs,
        "flcs_pwr" => FlcsPwr,
        "jfs_run" => JfsRun,
        "flcs_bit_fail" => FlcsBitFail,
        "flcs_bit_run" => FlcsBitRun,
        "avtr" => Avtr,
        "ecm_enbl" => EcmEnbl,
        "twd_pri" => TwdPri,
        "twd_unk" => TwdUnk,
        "twd_sep" => TwdSep,
        "twd_test" => TwdTest,
        "caution_elec_sys" => ElecSys,
        "caution_engine_fault" => EngineFault,
        "caution_avionics" => Avionics,
        "caution_flt_cont_sys" => FltContSys,
        "caution_adc" | "caution_c_adc" => Adc,
        "caution_le_flaps" => LeFlaps,
        "caution_hook" => Hook,
        "caution_cabin_press" => CabinPress,
        "caution_sec" => Sec,
        "caution_fwd_fuel_low" => FwdFuelLow,
        "caution_aft_fuel_low" => AftFuelLow,
        "caution_stores_config" => StoresConfig,
        "caution_overheat" => Overheat,
        "caution_probe_heat" => ProbeHeat,
        "caution_ecm" => Ecm,
        "caution_equip_hot" => EquipHot,
        "rwr_launch" => RwrLaunch,
        "epu_run" => EpuRun,
        "epu_air" => EpuAir,
        "epu_hydrazine" => EpuHydrazine,
        "epu_gen" | "epu_pmg" => EpuGen,
        "caution_oxy_low" => OxyLow,
        "caution_anti_skid" => AntiSkid,
        "stby_gains" => StbyGains,
        "ar_rdy" => ArRdy,
        "lock_shoot" => LockShoot,
        "mode_nav" => MasterMode(0),
        "mode_aa" => MasterMode(1),
        "mode_ag" => MasterMode(2),
        "mode_inst" => MasterMode(3),
        "hud_bit" => HudBit,
        "low_alt" => LowAlt,
        "flap_transit" => FlapTransit,
        "flap_down" => FlapDown,
        "emis_lmt" => EmisLmt,
        "amad_fire" => AmadFire,
        "burn_thru_l" => BurnThruL,
        "burn_thru_r" => BurnThruR,
        "rwr_ai" => RwrAi,
        "rwr_sam" => RwrSam,
        "cm_program" => CmProgram,
        "cm_chaff" => CmChaff,
        "cm_flare" => CmFlare,
        "cm_minimum" => CmMinimum,
        "displ_flo_lo" => DisplFloLo,
        "av_bit" => AvBit,
        "to_trim_light" => ToTrimLight,
        "m4_reply" => M4Reply,
        "vtrs_rec" => VtrsRec,
        "vtrs_eot" => VtrsEot,
        k => return JET_LAMPS.iter().position(|j| j.0 == k).map(|i| Jet(i as u8)),
    })
}

/// The switches the lamp rules read, with the position each has unset (the model's rest).
const LAMP_SWITCHES: [(&str, f64); 15] = [
    (FIRE_TEST, 0.0),
    (FIRE_EXT, 0.0),
    (ADV_MODE, 0.0),
    (SPIDER, 0.0),
    (DBU, 0.0),
    (FLCS_PWR_TEST, 0.0),
    (EPU_TEST, 0.0),
    (JFS, 0.0),
    (BIT, 0.0),
    (AVTR, 0.0),
    (LE_FLAPS, 1.0),
    (HOOK, 0.0),
    (PROBE_HEAT, 0.0),
    (AIR_SOURCE, 1.0),
    (CLOCK_OFFSET, 0.0),
];

/// One frame's inputs.
pub struct Frame<'a> {
    pub inputs: &'a [f64],
    /// The switches' values in `switch_names`' order, NaN unset.
    pub switches: &'a [f64],
    /// The fault list's flags (cockpit.gd pfl_flags).
    pub flags: &'a [bool],
}

struct Anim {
    rest: Xf,
    recs: Vec<(Src, Rec)>,
    last: Option<Xf>,
}

/// The 3D cockpit's rules, set up once per cockpit model.
pub struct Cockpit3d {
    names: Vec<String>,
    index: HashMap<String, usize>,
    /// The properties that are the cockpit's switches (cockpit3d.gd SWITCH_PROPS and the model's controls).
    switch_props: std::collections::HashSet<String>,
    anims: Vec<Anim>,
    scrolls: Vec<Vec<(Src, Scroll)>>,
    /// The panel's lamp keys (with "_unlit" ones), then the legend lamps' keys.
    keys: Vec<(Option<Lamp>, bool)>,
    /// The caution lamps lit and whether acknowledged (MASTER CAUTION pushed since it lit), by key.
    cautions: Vec<(String, Lamp, bool)>,
    caution_keys: Vec<(String, Lamp)>,
    /// The fault rows F-ACK acknowledged: their caution lamps out, also after a recall.
    faults_acked: Vec<usize>,
    /// The jet's own cautions on now (the F-15I's MPD / MPCD cautions, `set_jet_cautions`), each with whether
    /// MASTER CAUTION was pushed since it came on.
    jet: Vec<(String, bool)>,
    /// MASTER CAUTION puts the HYD light out as well (airframe.json `hyd_light_resets`: the F-15C's).
    pub hyd_light_resets: bool,
    /// AV BIT put out by MASTER CAUTION (until the failure is over).
    av_bit_acked: bool,
    hud_bit: bool, // the HUD's BIT indicator's last setting
    /// The LOW ALT light's memory of the LAW height.
    law: Law,
    warn: WarnLights,
}

/// The night range's brightest light (inferred: the F-16's LAMP_DIM, cockpit3d.gd).
pub const WARN_DIM: f64 = 0.5;

/// The F-15I's warning, caution and advisory lights' day and night modes (TO 1F-15E-1 p. 1-151, "Warning/Caution Lights
/// Control Knob").
#[derive(Default)]
struct WarnLights {
    night: bool,
    knob: f64,
}

impl WarnLights {
    /// WARNING CAUTION at `knob` (0 OFF to 1, its momentary RESET), INST PNL at `inst` and STORM FLOOD at `flood` (0 OFF
    /// to 1 BRT), main `power` on: the light of [the lights, MASTER CAUTION, LOCK / SHOOT], 1 the bright day mode's.
    /// RESET takes the night mode, where the knob varies the lights but MASTER CAUTION, and LOCK / SHOOT are disabled;
    /// INST PNL at OFF, STORM FLOOD at BRT or no power brings the day mode back, where it varies LOCK / SHOOT alone.
    fn step(&mut self, knob: f64, inst: f64, flood: f64, power: bool) -> [f64; 3] {
        let reset = knob >= 1.0 && self.knob < 1.0;
        self.knob = knob;
        self.night = (self.night || reset) && inst > 0.0 && flood < 1.0 && power;
        if self.night { [WARN_DIM * knob, WARN_DIM, 0.0] } else { [1.0, 1.0, 2.0 * knob] }
    }
}

impl Cockpit3d {
    pub fn new(switch_props: impl IntoIterator<Item = String>) -> Self {
        let mut c = Cockpit3d {
            names: vec![],
            index: HashMap::new(),
            switch_props: switch_props.into_iter().collect(),
            anims: vec![],
            scrolls: vec![],
            keys: vec![],
            cautions: vec![],
            caution_keys: vec![],
            faults_acked: vec![],
            av_bit_acked: false,
            hud_bit: false,
            law: Law::default(),
            warn: WarnLights::default(),
            jet: vec![],
            hyd_light_resets: false,
        };
        for (n, _) in LAMP_SWITCHES {
            c.switch(n);
        }
        c
    }

    /// The switches to read each frame, in the order `Frame::switches` holds them.
    pub fn switch_names(&self) -> &[String] {
        &self.names
    }

    fn switch(&mut self, name: &str) -> usize {
        if let Some(&i) = self.index.get(name) {
            return i;
        }
        self.names.push(name.to_string());
        self.index.insert(name.to_string(), self.names.len() - 1);
        self.names.len() - 1
    }

    /// FlightGear's property `p` resolved to our state (cockpit3d.gd's `_prop` before 7 Dec 2026).
    fn src(&mut self, p: &str) -> Src {
        let s = |n: &str| Src::In(slot(n));
        match p {
            "instrumentation/airspeed-indicator/indicated-speed-kt" => return s("ias_kt"),
            "f15c/main-ias-kt" => return s("main_ias_kt"),
            "f15c/main-alt-ft" => return s("main_alt_ft"),
            "instrumentation/altimeter/indicated-altitude-ft" => return s("alt_ft"),
            "velocities/mach" => return s("mach"),
            "f15c/accel-g" => return s("normal_g"), // the F-15C's accelerometer
            "f15c/pitch-ratio" => return s("pitch_ratio"),
            "f16/avionics/vvi-indicated-speed-fps" => return Src::Div(slot("vs_fpm"), 60.0),
            "engines/engine[0]/n2" => return Src::Mul(slot("rpm_l"), 100.0),
            "engines/engine[0]/ftit-degc" => return s("ftit_c"),
            "engines/engine[0]/nozzle-pos-norm-lag" => return Src::Div(slot("nozzle"), 100.0),
            "engines/engine[0]/oil-pressure-psi" => return s("oil_psi"),
            "engines/engine[0]/fuel-flow-pph" => return s("fuel_flow_l_pph"),
            "engines/engine[1]/n2" => return Src::Mul(slot("rpm_r"), 100.0),
            "engines/engine[1]/ftit-degc" => return s("ftit_r_c"),
            "engines/engine[1]/nozzle-pos-norm-lag" => return Src::Div(slot("nozzle_r"), 100.0),
            "engines/engine[1]/oil-pressure-psi" => return s("oil_r_psi"),
            "engines/engine[1]/fuel-flow-pph" => return s("fuel_flow_r_pph"),
            "orientation/roll-deg" | "instrumentation/attitude-indicator[2]/indicated-roll-deg" => return s("roll"),
            "orientation/pitch-deg" | "instrumentation/attitude-indicator[2]/indicated-pitch-deg" => return s("pitch"),
            "f15/standby/roll-deg" => return s("sby_roll"),
            "f15/standby/pitch-deg" => return s("sby_pitch"),
            "f15/standby/flag" => return s("sby_off"),
            "instrumentation/magnetic-compass/indicated-heading-deg" => return s("heading"),
            "controls/engines/engine/throttle-movement" => return s("throttle"),
            "controls/engines/engine/augmentation" => return Src::Aug,
            "instrumentation/clock/indicated-sec" => return Src::Clock,
            "controls/flight/elevator" => return Src::Elevator,
            "controls/flight/aileron" => return s("stick_x"),
            "f16/avionics/hud-sym" => return s("hud_sym"),
            "instrumentation/mfd/brightness-norm" => return s("mfd_brt"),
            "f16/avionics/hud-brt-switch" => return s("hud_brt_switch"),
            _ => {}
        }
        if self.switch_props.contains(p) {
            return Src::Switch(self.switch(p));
        }
        if let Some(k) = p.strip_prefix("consumables/fuel/total-fuel-lbs-") {
            return Src::FuelDrum(k.parse().unwrap_or(0.0));
        }
        match p {
            "instrumentation/turn-indicator/indicated-turn-rate" => Src::TurnRate,
            "instrumentation/slip-skid-ball/indicated-slip-skid" => Src::Slip,
            "instrumentation/nav[0]/gs-needle-deflection" => Src::GsNeedle,
            "instrumentation/nav/heading-needle-deflection" => Src::LocNeedle,
            "fdm/jsbsim/systems/hydraulics/sysa-psi" => Src::HydPsi(slot("hyd_a")),
            "fdm/jsbsim/systems/hydraulics/sysb-psi" => Src::HydPsi(slot("hyd_b")),
            "f15i/hydraulics/utl-psi" => Src::HydPsi(slot("hyd_utl")),
            "f16/cockpit/pressure-ft" => Src::CabinAlt,
            "f16/cockpit/hydrazine-minutes" => s("hydrazine_min"),
            "f16/cockpit/oxygen-liters-output" => s("lox_l"),
            "f16/avionics/oxy-psi" => s("oxy_psi"),
            "controls/gear/gear-down" => Src::GearDown,
            "fdm/jsbsim/fcs/fly-by-wire/pitch/alpha-indicated" => s("aoa"),
            "f16/fuel/hand-fwd-lag" => s("fuel_fwd"),
            "f16/fuel/hand-aft-lag" => s("fuel_aft"),
            _ => match p.strip_prefix("f16/cockpit/fuel-flow-digit-") {
                // Digit n of the fuel flow (lb/h): 3 the hundreds, 4 the thousands, 5 the ten thousands.
                Some(n) => Src::FuelFlow(10f64.powf(n.parse::<f64>().unwrap_or(1.0) - 1.0)),
                None => Src::Const(0.0),
            },
        }
    }

    fn value(&self, src: Src, f: &Frame) -> f64 {
        let i = |n: &str| f.inputs[slot(n)];
        let sw = |k: usize| f.switches[k];
        match src {
            Src::In(k) => f.inputs[k],
            Src::Mul(k, m) => f.inputs[k] * m,
            Src::Div(k, d) => f.inputs[k] / d,
            Src::Aug => {
                if i("afterburner") > 0.0 {
                    1.0
                } else {
                    0.0
                }
            }
            Src::Clock => {
                let off = sw(self.index[CLOCK_OFFSET]);
                (i("tod") + if off.is_nan() { 0.0 } else { off }).rem_euclid(43200.0)
            }
            Src::Elevator => -i("stick_y"), // FlightGear's elevator: + pushes (stick_y: + pulls)
            Src::TurnRate => i("yaw_rate_dps") / 3.0, // standard-rate turns (3°/s)
            Src::Slip => {
                // + rolls the ball left: the ball runs against the specific force.
                let nz = (i("normal_g") * FT_S2_PER_G).max(60.0);
                10.0 * i("lateral_g") * FT_S2_PER_G / nz
            }
            // The HUD's ILS deviations as −1..1 of the full scale: the glide slope + with the jet below it.
            Src::GsNeedle => {
                if i("ils_live") > 0.5 {
                    -i("pnp_y")
                } else {
                    0.0
                }
            }
            Src::LocNeedle => {
                if i("ils_live") > 0.5 {
                    i("pnp_x")
                } else {
                    0.0
                }
            }
            Src::HydPsi(k) => HYD_PSI * f.inputs[k],
            Src::CabinAlt => self.cabin_alt(f),
            Src::Const(v) => v,
            Src::GearDown => {
                if i("gear_down") > 0.5 {
                    1.0
                } else {
                    0.0
                }
            }
            Src::Switch(k) => sw(k),
            Src::FuelDrum(k) => {
                // The drum of that digit: the units' turning, the others stepping.
                let lbs = i("fuel_total") % (k * 10.0);
                if k == 1.0 { lbs } else { (lbs / k).floor() * k }
            }
            Src::FuelFlow(k) => (i("fuel_flow_pph") / k).floor() % 10.0,
        }
    }

    /// The cabin's altitude, ft: the flight model's on a jet with an ECS; without one (the original game's F-16) the
    /// pressure schedule's with AIR SOURCE at NORM and the jet's own at OFF, DUMP and RAM.
    fn cabin_alt(&self, f: &Frame) -> f64 {
        let norm = f.inputs[slot("ecs_air")] >= 0.0 || self.sw_or(f, AIR_SOURCE, 1.0).round() == 1.0;
        f.inputs[slot(if norm { "cabin_alt_ft" } else { "jet_alt_ft" })]
    }

    fn sw_or(&self, f: &Frame, name: &str, unset: f64) -> f64 {
        let v = f.switches[self.index[name]];
        if v.is_nan() { unset } else { v }
    }

    fn on(&self, f: &Frame, name: &str) -> bool {
        self.sw_or(f, name, 0.0) > 0.5
    }

    /// FlightGear's property `p`'s value this frame (tests; the frame's own go through `animate`).
    pub fn prop(&mut self, p: &str, inputs: &[f64], switch_values: &dyn Fn(&str) -> f64) -> f64 {
        let src = self.src(p);
        let sw: Vec<f64> = self.names.iter().map(|n| switch_values(n)).collect();
        self.value(src, &Frame { inputs, switches: &sw, flags: &[] })
    }

    /// Record `r`'s angle (deg; a translate's distance, m) this frame: 0 with its switch unset (as modelled).
    pub fn angle(&mut self, r: &Rec, inputs: &[f64], switch_values: &dyn Fn(&str) -> f64) -> f64 {
        let x = self.prop(&r.prop, inputs, switch_values);
        if x.is_nan() { 0.0 } else { r.map.eval(x) }
    }

    /// Adds an animated part: its rest transform and records (outermost first). Returns its index.
    pub fn add_anim(&mut self, rest: Xf, recs: Vec<Rec>) -> usize {
        let recs = recs.into_iter().map(|r| (self.src(&r.prop), r)).collect();
        self.anims.push(Anim { rest, recs, last: None });
        self.anims.len() - 1
    }

    /// Replaces part `i`'s records (cockpit3d.gd _still_controls).
    pub fn set_anim(&mut self, i: usize, recs: Vec<Rec>) {
        let recs = recs.into_iter().map(|r| (self.src(&r.prop), r)).collect();
        self.anims[i].recs = recs;
        self.anims[i].last = None;
    }

    pub fn add_scroll(&mut self, recs: Vec<Scroll>) {
        let recs = recs.into_iter().map(|r| (self.src(&r.prop), r)).collect();
        self.scrolls.push(recs);
    }

    /// The parts' transforms this frame: (index, transform) of each that moved since the last call (all the first time).
    pub fn animate(&mut self, f: &Frame) -> Vec<(usize, Xf)> {
        let mut out = vec![];
        for i in 0..self.anims.len() {
            let a = &self.anims[i];
            let mut xf = a.rest;
            for (src, r) in a.recs.iter().rev() {
                // the innermost first
                let x = self.value(*src, f);
                let v = if x.is_nan() { 0.0 } else { r.map.eval(x) }; // a switch not set: as modelled
                if r.translate {
                    let v = v as f32;
                    xf = compose(&IDENTITY, [r.axis[0] * v, r.axis[1] * v, r.axis[2] * v], &xf);
                    continue;
                }
                let c = [a.rest[9] + r.centre[0], a.rest[10] + r.centre[1], a.rest[11] + r.centre[2]];
                let b = axis_angle(r.axis, v.to_radians() as f32);
                let bc = xform(&b, c);
                xf = compose(&b, [c[0] - bc[0], c[1] - bc[1], c[2] - bc[2]], &xf);
            }
            if a.last != Some(xf) {
                self.anims[i].last = Some(xf);
                out.push((i, xf));
            }
        }
        out
    }

    /// The textures' UV offsets this frame (FlightGear's textranslate; the glTF's v runs down, FlightGear's up).
    pub fn scrolls(&self, f: &Frame) -> Vec<[f32; 2]> {
        self.scrolls
            .iter()
            .map(|recs| {
                let mut off = [0.0f32; 2];
                for (src, r) in recs {
                    let d = self.value(*src, f) * r.factor + r.offset;
                    off[0] += (r.axis[0] * d) as f32;
                    off[1] += (-r.axis[1] * d) as f32;
                }
                off
            })
            .collect()
    }

    /// The lamps' keys: the panel's (their "_unlit" legends too), then the legend lamps'. `lamps` returns their states
    /// in this order.
    pub fn set_lamps(&mut self, keys: &[String]) {
        self.keys = keys
            .iter()
            .map(|k| {
                let base = k.strip_suffix("_unlit").unwrap_or(k);
                (lamp_of(base), base.len() != k.len())
            })
            .collect();
        self.caution_keys = keys
            .iter()
            .filter(|k| k.starts_with("caution_") && !k.ends_with("_unlit"))
            .filter_map(|k| lamp_of(k).map(|l| (k.clone(), l)))
            .collect();
    }

    /// Each lamp key's light this frame (an "_unlit" key: its lamp's), with the caution panel's acknowledgements
    /// updated: a newly lit caution lights MASTER CAUTION until pushed (FlightGear's failures.nas); the lamp test lights
    /// none of them anew.
    pub fn lamps(&mut self, f: &Frame, forget: bool) -> Vec<bool> {
        if forget {
            // The acknowledged faults off the list once no longer reported.
            let active = pfl_faults(f.flags);
            self.faults_acked.retain(|r| active.contains(r));
        }
        let powered = f.inputs[slot("power")] >= 1.0;
        let some = |n: &str| Some(f.inputs[slot(n)]).filter(|v| *v >= 0.0);
        self.law.step(some("law_ft"), some("agl_ft"), f.inputs[slot("airborne")] > 0.5);
        self.av_bit_acked &= f.inputs[slot("av_bit_fail")] > 0.5;
        for (key, l) in self.caution_keys.clone() {
            let lit = powered && self.raw(l, f);
            let at = self.cautions.iter().position(|c| c.0 == key);
            match (lit, at) {
                (true, None) => self.cautions.push((key, l, false)),
                (false, Some(i)) => {
                    self.cautions.remove(i);
                }
                _ => {}
            }
        }
        let test = f.inputs[slot("lamp_test")] > 0.5;
        // The HUD's BIT indicator is no light: LT TEST leaves it, and it holds its last setting without the HUD's power
        // (TO 1F-15E-1 p. 1-68).
        if f.inputs[slot("hud_on")] > 0.5 {
            self.hud_bit = self.raw(Lamp::HudBit, f);
        }
        self.keys
            .iter()
            .map(|(l, _)| match l {
                Some(Lamp::HudBit) => self.hud_bit,
                // The JFS generator alone lights these two (TO 1F-15A-1 p. 1-20).
                Some(l @ (Lamp::JfsRun | Lamp::AmadFire)) if !powered && f.inputs[slot("jfs_run")] > 0.5 => {
                    self.raw(*l, f)
                }
                _ => powered && (test || l.is_some_and(|l| self.raw(l, f))),
            })
            .collect()
    }

    /// The F-15I's WARNING CAUTION knob ([`WarnLights::step`]).
    pub fn warn_lights(&mut self, knob: f64, inst: f64, flood: f64, power: bool) -> [f64; 3] {
        self.warn.step(knob, inst, flood, power)
    }

    /// The jet's own cautions on this frame (the F-15I's: iaf-flight `SixDof::cautions15`): a new one lights MASTER
    /// CAUTION until MASTER CAUTION is pushed; each stays on until its cause is gone (TO 1F-15E-1 p. 1-38).
    pub fn set_jet_cautions(&mut self, names: &[String]) {
        self.jet.retain(|c| names.contains(&c.0));
        for n in names {
            if !self.jet.iter().any(|c| &c.0 == n) {
                self.jet.push((n.clone(), false));
                // Another hydraulic caution while HYD is on lights it anew.
                if ["PC1", "PC2", "UTL", "L PUMP", "R PUMP"].iter().any(|h| n.starts_with(h)) {
                    self.jet.iter_mut().filter(|c| c.0 == "HYD").for_each(|c| c.1 = false);
                }
            }
        }
    }

    /// The caution lamps lit, each with whether it is acknowledged.
    pub fn cautions(&self) -> impl Iterator<Item = (&str, bool)> {
        self.cautions.iter().map(|c| (c.0.as_str(), c.2))
    }

    /// MASTER CAUTION (or, `elec`, the ELEC panel's CAUTION RESET) pushed: the cautions lit acknowledged.
    pub fn acknowledge(&mut self, elec: bool) {
        for c in &mut self.cautions {
            if (c.1 == Lamp::ElecSys) == elec {
                c.2 = true;
            }
        }
        if !elec {
            self.jet.iter_mut().for_each(|c| c.1 = true);
            self.av_bit_acked = true;
        }
    }

    /// F-ACK: the fault rows `rows` acknowledged (their FAULT lamps out) and the three FAULT cautions acknowledged.
    pub fn ack_faults(&mut self, rows: &[usize]) {
        for &r in rows {
            if !self.faults_acked.contains(&r) {
                self.faults_acked.push(r);
            }
        }
        for c in &mut self.cautions {
            if matches!(c.1, Lamp::FltContSys | Lamp::EngineFault | Lamp::Avionics) {
                c.2 = true;
            }
        }
    }

    /// A fault of the list's class `c` (1 FLCS, 2 ENG, 3 AV) not acknowledged by F-ACK.
    fn fault_class(&self, c: u8, f: &Frame) -> bool {
        pfl_faults(f.flags).iter().any(|&r| FAULTS[r].1 == c && !self.faults_acked.contains(&r))
    }

    /// Lamp `l` lit by the cockpit state, the power aside (cockpit3d.gd's `_lamp_on` before 7 Dec 2026; the rules'
    /// sources are in docs/cockpit.md "3D cockpit" and modern-iaf/docs/cockpit.md §5.12).
    fn raw(&self, l: Lamp, f: &Frame) -> bool {
        use Lamp::*;
        let i = |n: &str| f.inputs[slot(n)];
        let b = |n: &str| f.inputs[slot(n)] > 0.5;
        let flag = |k: usize| k < 32 && f.flags.get(k).copied().unwrap_or(false);
        // A lesson's failures (cockpit.gd failure_flags): fire, engine, hydraulics, MAIN / STBY GEN, standby gains.
        let fail = |k: usize| f.flags.get(34 + k).copied().unwrap_or(false);
        let phase = i("phase");
        let running = phase == PHASE_RUNNING;
        let gens_low = b("systems") && i("rpm") < EPU_GEN_RPM;
        let battery = i("power") == 1.0;
        match l {
            MasterCaution => b("ind_caution") || self.cautions.iter().any(|c| !c.2) || self.jet.iter().any(|c| !c.1),
            // The F-16's FIRE & OHEAT DETECT test, the F-15I's FIRE EXT at TEST (TO 1F-15E-1 p. 1-9: the fire lights).
            EngFire => {
                b("ind_fire1")
                    || b("ind_fire2")
                    || fail(0)
                    || self.on(f, FIRE_TEST)
                    || self.sw_or(f, FIRE_EXT, 0.0) < -0.5
            }
            // The F-15I's L / R ENG FIRE lights: the left engine's fire (damage flag 16), the right's (17, and the
            // lesson's fire, the right engine's), both with FIRE EXT at TEST (TO 1F-15E-1 p. 1-8B).
            EngFireL => flag(16) || self.sw_or(f, FIRE_EXT, 0.0) < -0.5,
            EngFireR => flag(17) || fail(0) || self.sw_or(f, FIRE_EXT, 0.0) < -0.5,
            Flcs => b("flcs") || fail(5),
            ToLdgConfig => b("to_ldg_config"),
            ArNws => b("ar_nws") || b("ar_contact"),
            ArDisc => b("ar_disc"),
            Engine => flag(2) || flag(22) || fail(1) || !running,
            HydOilPress => flag(18) || fail(2) || (!running && i("hyd_bar") < HYD_LOW),
            AoaSlow => i("aoa_index") == 1.0,
            AoaOnSpeed => i("aoa_index") == 2.0,
            AoaFast => i("aoa_index") == 3.0,
            GearNose => i("leg_nose") == 2.0,
            GearLeft => i("leg_left") == 2.0,
            GearRight => i("leg_right") == 2.0,
            GearTransit => {
                if b("gear_warning") {
                    return true;
                }
                let down = if b("gear_down") { 2.0 } else { 0.0 };
                ["leg_nose", "leg_left", "leg_right"].iter().any(|n| i(n) != down)
            }
            TfFail => b("tf_fail"),
            // The F-15I's OBST: with the voice's OBSTACLE AHEAD (inferred: the TO names the caution, not its light).
            Obst => b("obstacle"),
            AdvStby => self.on(f, ADV_MODE) && !b("nav_active"),
            AdvActive => self.on(f, ADV_MODE) && b("nav_active"),
            Canopy => i("canopy_open") > 0.01 || self.on(f, SPIDER),
            DbuOn => self.on(f, DBU),
            MainGen => battery || flag(19) || flag(21) || fail(3) || gens_low,
            StbyGen => battery || flag(21) || fail(4) || gens_low,
            FlcsPmg | FlcsRly => phase == PHASE_OFF,
            ToFlcs => phase != PHASE_OFF && !running && i("rpm") < 0.44,
            FlcsPwr => self.on(f, FLCS_PWR_TEST) || self.on(f, EPU_TEST),
            JfsRun if i("jfs_run") >= 0.0 => b("jfs_run"),
            JfsRun => self.sw_or(f, JFS, 0.0).abs() > 0.5 && phase != PHASE_OFF && phase != PHASE_STARTER,
            FlcsBitFail => b("bit_fail"),
            FlcsBitRun => self.on(f, BIT),
            Avtr => self.on(f, AVTR),
            EcmEnbl => b("ind_ecm"),
            TwdPri => b("ufc_up") && !b("twd_open"),
            TwdUnk => b("ufc_up") && b("twd_unknowns"),
            TwdSep => b("ufc_up") && b("twd_sep"),
            TwdTest => b("ufc_up") && b("twd_testing"),
            ElecSys => [MainGen, StbyGen, FlcsPmg, ToFlcs, FlcsRly].iter().any(|&l| self.raw(l, f)),
            EngineFault => self.fault_class(2, f),
            Avionics => self.fault_class(3, f),
            FltContSys => self.fault_class(1, f) || flag(24),
            Adc => flag(11),
            LeFlaps => self.sw_or(f, LE_FLAPS, 1.0) < 0.5,
            Hook => self.on(f, HOOK),
            CabinPress => self.cabin_alt(f) > 27000.0,
            Sec => b("engine_sec"),
            FwdFuelLow => b("fuel_low_fwd"),
            AftFuelLow => b("fuel_low_aft"),
            StoresConfig => b("stores_mismatch"),
            Overheat => flag(16) || flag(17) || fail(0) || self.on(f, FIRE_TEST),
            // The PROBE HEAT switch at TEST: the caution flashes (FlightGear's, 0.15 s).
            ProbeHeat => self.sw_or(f, PROBE_HEAT, 0.0) < -0.5 && (i("ticks_ms") / 150.0).floor() as i64 % 2 == 0,
            Ecm => flag(1),
            EquipHot => {
                let air = self.sw_or(f, AIR_SOURCE, 1.0).round();
                b("ufc_up") && (air == 0.0 || (air == 3.0 && i("tas_kt") < 70.0))
            }
            RwrLaunch => b("rwr_launch") && (i("ticks_ms") / BLINK_MS).floor() as i64 % 2 == 0,
            EpuRun => b("epu_run"),
            EpuAir => b("epu_commanded"),
            EpuHydrazine => b("epu_hydrazine"),
            EpuGen => b("epu_commanded") && !b("epu_run"),
            OxyLow => i("lox_l") < LOX_LOW_L,
            AntiSkid => flag(5),
            StbyGains => flag(11) || fail(5),
            // The door open on its hydraulics (the F-15I's READY: TO 1F-15E-1 pp. 1-16, 3-49); out while the boom is
            // latched and while DISC is lit.
            ArRdy => b("ar_ready") && !b("ar_contact") && !b("ar_disc"),
            // The F-15I's LOCK / SHOOT lights (TO 1F-15E-1 p. 3-46): steady with the radar locked on, flashing with the
            // shoot cue; in the A/A master mode (the DCS F-15E manual, second-hand).
            LockShoot => {
                i("master_mode") == 1.0
                    && if b("shoot") { (i("ticks_ms") / BLINK_MS).floor() as i64 % 2 == 0 } else { b("radar_lock") }
            }
            // The button's light shows the mode selected (p. 1-69).
            MasterMode(m) => i("master_mode") == f64::from(m),
            // The HUD's BIT indicator, a magnetic ball (`lamps` keeps its last setting without the HUD's power).
            HudBit => b("hud_failed"),
            // The F-15I's LOW ALT light (TO 1F-15E-1 pp. 1-88, 1-89, 3-44): from the descent through the LAW height until
            // above it (the voice call's own rule); with LAW enabled and no radar height (the radar altimeter OFF or at
            // OVERRIDE); and below 75 % of the terrain following's set clearance, with the gear up as its fly-ups (no
            // radar height there is TF FAIL's).
            LowAlt => {
                let agl = i("agl_ft");
                let lost = i("law_ft") >= 0.0 && agl < 0.0;
                let clearance = !b("gear_down") && agl >= 0.0 && agl < TF_LOW * i("tf_clear_ft");
                b("airborne") && (self.law.low() || lost || clearance)
            }
            // The two FLAP lights (section I, "Flap position lights"; p. 3-49): yellow in transit, green down.
            FlapTransit => i("flaps") > FLAP_END && i("flaps") < 1.0 - FLAP_END,
            FlapDown => i("flaps") >= 1.0 - FLAP_END,
            // EMIS LMT (TO 1F-15E-1, the UFC's EMIS LMT key): on while it is selected.
            EmisLmt => b("emis_lmt"),
            // AMAD FIRE PUSH and the L / R BURN THRU lights (p. 1-8B): the lesson's fires, all with FIRE EXT at TEST.
            AmadFire => fail(7) || self.sw_or(f, FIRE_EXT, 0.0) < -0.5,
            BurnThruL => fail(8) || self.sw_or(f, FIRE_EXT, 0.0) < -0.5,
            BurnThruR => fail(9) || self.sw_or(f, FIRE_EXT, 0.0) < -0.5,
            // AI and SAM (p. 3-44): the RWR's air intercept and SAM threat lights.
            RwrAi => b("ind_ai"),
            RwrSam => b("ind_sam"),
            // PROGRAM: the CMDS runs a program (the DCS F-15E manual's legend, second-hand; its cause inferred).
            CmProgram => b("cm_running"),
            ToTrimLight => b("to_trim_light"),
            M4Reply => b("m4_reply"),
            VtrsRec => b("vtrs_rec"),
            VtrsEot => b("vtrs_eot"),
            Jet(k) => {
                let key = JET_LAMPS[k as usize].0;
                let out = |c: &(String, bool)| c.1 && self.hyd_light_resets && c.0 == "HYD";
                JET_LAMPS.iter().any(|(n, legend)| *n == key && self.jet.iter().any(|c| c.0 == *legend && !out(c)))
            }
            // CHAFF / FLARE (p. 3-45): flashing while dispensing, steady with the dispenser empty.
            CmChaff | CmFlare => {
                let (n, ago) = if l == CmChaff { ("chaff_n", "chaff_ago_s") } else { ("flare_n", "flare_ago_s") };
                let blink = (i("ticks_ms") / BLINK_MS).floor() as i64 % 2 == 0;
                i(n) >= 0.0 && if (0.0..DISPENSING_S).contains(&i(ago)) { blink } else { i(n) == 0.0 }
            }
            // AV BIT (p. 1-39): a BIT failed, until MASTER CAUTION is pressed; it does not light MASTER CAUTION.
            AvBit => b("av_bit_fail") && !self.av_bit_acked,
            // DSPL FLO LO (p. 1-142): low cooling air to the displays; the sim's cause no bleed air reaching the ECS
            // (AIR SOURCE OFF or its engines stopped; inferred).
            DisplFloLo => i("ecs_air") == 0.0,
            // MINIMUM (p. 3-45): the dispensable stores at the set level (the CMDS's BINGO quantities).
            CmMinimum => [("chaff_n", "chaff_bingo"), ("flare_n", "flare_bingo")]
                .iter()
                .any(|(n, b)| i(n) >= 0.0 && i(n) <= i(b)),
        }
    }

    /// Lamp `key` lit by this frame's state, the power aside (tests).
    pub fn lamp_on(&self, key: &str, f: &Frame) -> bool {
        lamp_of(key).is_some_and(|l| self.raw(l, f))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frame_inputs() -> Vec<f64> {
        let mut v = vec![0.0; INPUTS.len()];
        v[slot("power")] = 2.0;
        v[slot("phase")] = PHASE_RUNNING;
        v[slot("twd_open")] = 1.0;
        v[slot("hyd_bar")] = HYD_LOW;
        v[slot("lox_l")] = 5.0;
        v[slot("ecs_air")] = -1.0;
        v[slot("jfs_run")] = -1.0;
        v
    }

    fn cockpit(keys: &[&str]) -> Cockpit3d {
        let mut c = Cockpit3d::new(["f16/fcs/bit".to_string(), "sw/a".to_string()]);
        c.set_lamps(&keys.iter().map(|k| k.to_string()).collect::<Vec<_>>());
        c
    }

    fn sw(c: &Cockpit3d, set: &[(&str, f64)]) -> Vec<f64> {
        c.switch_names().iter().map(|n| set.iter().find(|s| s.0 == n).map_or(f64::NAN, |s| s.1)).collect()
    }

    #[test]
    fn tables_and_lines() {
        let t = Map::Table(vec![(0.0, 10.0), (1.0, 20.0), (3.0, 0.0)]);
        assert_eq!(t.eval(-1.0), 10.0);
        assert_eq!(t.eval(0.5), 15.0);
        assert_eq!(t.eval(2.0), 10.0);
        assert_eq!(t.eval(9.0), 0.0);
        let l = Map::Linear { factor: 2.0, offset: 1.0, min: -3.0, max: 5.0 };
        assert_eq!(l.eval(1.0), 3.0);
        assert_eq!(l.eval(10.0), 5.0);
        assert_eq!(l.eval(-10.0), -3.0);
    }

    #[test]
    fn props() {
        let mut c = cockpit(&[]);
        let mut v = frame_inputs();
        v[slot("fuel_flow_pph")] = 12345.6;
        v[slot("fuel_total")] = 7654.5;
        v[slot("vs_fpm")] = 600.0;
        v[slot("hyd_a")] = 1.0;
        let none = |_: &str| f64::NAN;
        assert_eq!(c.prop("f16/cockpit/fuel-flow-digit-3", &v, &none), 3.0);
        assert_eq!(c.prop("f16/cockpit/fuel-flow-digit-5", &v, &none), 1.0);
        assert_eq!(c.prop("consumables/fuel/total-fuel-lbs-1000", &v, &none), 7000.0);
        assert_eq!(c.prop("consumables/fuel/total-fuel-lbs-1", &v, &none), 4.5);
        assert_eq!(c.prop("f16/avionics/vvi-indicated-speed-fps", &v, &none), 10.0);
        assert_eq!(c.prop("fdm/jsbsim/systems/hydraulics/sysa-psi", &v, &none), 3000.0);
        // Each engine's dials read their own engine: the left at idle, the right off.
        let own = [("rpm_l", 0.7), ("ftit_c", 500.0), ("nozzle", 80.0), ("oil_psi", 40.0), ("fuel_flow_l_pph", 900.0)];
        own.iter().for_each(|(n, x)| v[slot(n)] = *x);
        for (p, l) in [
            ("n2", 70.0),
            ("ftit-degc", 500.0),
            ("nozzle-pos-norm-lag", 0.8),
            ("oil-pressure-psi", 40.0),
            ("fuel-flow-pph", 900.0),
        ] {
            let read = [0, 1].map(|e| c.prop(&format!("engines/engine[{e}]/{p}"), &v, &none));
            assert!((read[0] - l).abs() < 1e-9 && read[1] == 0.0, "{p}: {read:?}");
        }
        v[slot("hyd_utl")] = 0.5;
        assert_eq!(c.prop("f15i/hydraulics/utl-psi", &v, &none), 1500.0);
        assert!(c.prop("sw/a", &v, &none).is_nan());
        assert_eq!(c.prop("sw/a", &v, &|n| if n == "sw/a" { 1.0 } else { f64::NAN }), 1.0);
        assert_eq!(c.prop("no/such/prop", &v, &none), 0.0);
        // The ILS needles only while the ILS shows.
        v[slot("pnp_y")] = 0.5;
        assert_eq!(c.prop("instrumentation/nav[0]/gs-needle-deflection", &v, &none), 0.0);
        v[slot("ils_live")] = 1.0;
        assert_eq!(c.prop("instrumentation/nav[0]/gs-needle-deflection", &v, &none), -0.5);
    }

    #[test]
    fn animate_rotates_about_centre_and_reports_changes() {
        let mut c = cockpit(&[]);
        let rest = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0];
        let map = Map::Linear { factor: 90.0, offset: 0.0, min: f64::NEG_INFINITY, max: f64::INFINITY };
        let rec = Rec { prop: "sw/a".into(), translate: false, axis: [0.0, 0.0, 1.0], centre: [1.0, 0.0, 0.0], map };
        c.add_anim(rest, vec![rec]);
        let v = frame_inputs();
        let s = sw(&c, &[("sw/a", 1.0)]);
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        let out = c.animate(&f);
        assert_eq!(out.len(), 1);
        let xf = out[0].1;
        // 90° about z through (2, 0, 0): the origin (1, 0, 0) goes to (2, -1, 0).
        assert!((xf[9] - 2.0).abs() < 1e-6 && (xf[10] + 1.0).abs() < 1e-6, "{xf:?}");
        assert!(c.animate(&f).is_empty(), "unchanged: nothing to write");
        // Unset: as modelled.
        let s = sw(&c, &[]);
        let out = c.animate(&Frame { inputs: &v, switches: &s, flags: &[] });
        assert_eq!(out[0].1, rest);
    }

    #[test]
    fn fire_tests_light_the_fire_lights() {
        let c = cockpit(&["eng_fire"]);
        let v = frame_inputs();
        let lit =
            |set: &[(&str, f64)]| c.lamp_on("eng_fire", &Frame { inputs: &v, switches: &sw(&c, set), flags: &[] });
        assert!(!lit(&[]));
        assert!(lit(&[(FIRE_TEST, 1.0)]), "the F-16's FIRE & OHEAT DETECT");
        assert!(lit(&[(FIRE_EXT, -1.0)]), "the F-15I's FIRE EXT at TEST");
        assert!(!lit(&[(FIRE_EXT, 1.0)]), "DISCHARGE is no test");
    }

    #[test]
    fn caution_lights_master_caution_until_acknowledged() {
        let mut c = cockpit(&["master_caution", "caution_hook", "caution_hook_unlit", "flcs_bit_run"]);
        let v = frame_inputs();
        let s = sw(&c, &[]);
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![false, false, false, false]);
        let s = sw(&c, &[(HOOK, 1.0), (BIT, 1.0)]);
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![true, true, true, true]);
        c.acknowledge(false);
        assert_eq!(c.lamps(&f, true), vec![false, true, true, true]);
        // Off power: dark, and forgotten.
        let mut off = v.clone();
        off[slot("power")] = 0.0;
        assert_eq!(c.lamps(&Frame { inputs: &off, switches: &s, flags: &[] }, true), vec![false; 4]);
        assert!(c.lamps(&f, true)[0], "lit anew");
    }

    #[test]
    fn the_secondary_engine_mode_lights_sec_and_master_caution() {
        let mut c = cockpit(&["master_caution", "caution_sec"]);
        let mut v = frame_inputs();
        let s = sw(&c, &[]);
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![false; 2]);
        v[slot("engine_sec")] = 1.0;
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![true; 2]);
    }

    #[test]
    fn the_jets_cautions_light_master_caution_until_pushed_and_fire_lights_by_engine() {
        let mut c = cockpit(&["master_caution", "eng_fire_l", "eng_fire_r"]);
        let v = frame_inputs();
        let s = sw(&c, &[]);
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        let names = |n: &[&str]| n.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        c.set_jet_cautions(&names(&["L GEN", "ENGINE"]));
        assert_eq!(c.lamps(&f, true), vec![true, false, false]);
        c.acknowledge(true);
        assert!(c.lamps(&f, true)[0], "CAUTION RESET is the F-16's ELEC panel's");
        c.acknowledge(false);
        assert!(!c.lamps(&f, true)[0]);
        c.set_jet_cautions(&names(&["L GEN", "ENGINE", "HOOK"]));
        assert!(c.lamps(&f, true)[0], "a new caution lights it again");
        c.acknowledge(false);
        c.set_jet_cautions(&[]);
        c.set_jet_cautions(&names(&["L GEN"]));
        assert!(c.lamps(&f, true)[0], "gone and back: new");
        let mut flags = vec![false; 41];
        flags[16] = true;
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &flags }, true)[1..], [true, false]);
        flags[16] = false;
        flags[34] = true;
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &flags }, true)[1..], [false, true]);
        let s = sw(&c, &[(FIRE_EXT, -1.0)]);
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)[1..], [true, true]);
    }

    #[test]
    fn the_f15c_panel_lights_its_own_cautions_and_reads_g() {
        let mut c = cockpit(&["jet_cas_yaw", "jet_hook", "jet_oxygen"]);
        let mut v = frame_inputs();
        v[slot("normal_g")] = 3.5;
        let s = sw(&c, &[]);
        c.set_jet_cautions(&["CAS YAW".to_string(), "OXY LOW".to_string()]);
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![true, false, true]);
        assert_eq!(c.prop("f15c/accel-g", &v, &|_| f64::NAN), 3.5);
        v[slot("pitch_ratio")] = 0.4;
        assert_eq!(c.prop("f15c/pitch-ratio", &v, &|_| f64::NAN), 0.4);
        let mut c = cockpit(&["jet_oil_press", "jet_mode4"]);
        for engine in ["L OIL PRESS", "R OIL PRESS"] {
            c.set_jet_cautions(&[engine.to_string()]);
            assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![true, false], "{engine}");
        }
    }

    #[test]
    fn master_caution_puts_the_f15c_hyd_light_out_until_the_next_hydraulic_caution() {
        for (resets, after) in [(true, vec![false, false]), (false, vec![false, true])] {
            let mut c = cockpit(&["master_caution", "jet_hyd"]);
            c.hyd_light_resets = resets;
            let v = frame_inputs();
            let s = sw(&c, &[]);
            let f = Frame { inputs: &v, switches: &s, flags: &[] };
            let names = |n: &[&str]| n.iter().map(|x| x.to_string()).collect::<Vec<_>>();
            c.set_jet_cautions(&names(&["PC1 A", "HYD"]));
            assert_eq!(c.lamps(&f, true), vec![true, true]);
            c.acknowledge(false);
            assert_eq!(c.lamps(&f, true), after);
            c.set_jet_cautions(&names(&["PC1 A", "HOOK", "HYD"]));
            assert_eq!(c.lamps(&f, true), vec![true, !resets], "another system's");
            c.set_jet_cautions(&names(&["PC1 A", "UTL A", "HOOK", "HYD"]));
            assert_eq!(c.lamps(&f, true), vec![true, true], "another circuit");
        }
    }

    #[test]
    fn the_jfs_generator_lights_ready_and_the_amad_test_alone() {
        let mut c = cockpit(&["jfs_run", "amad_fire", "eng_fire_l"]);
        let mut v = frame_inputs();
        (v[slot("power")], v[slot("jfs_run")]) = (0.0, 1.0);
        let s = sw(&c, &[(FIRE_EXT, -1.0)]);
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![true, true, false]);
        v[slot("jfs_run")] = 0.0;
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), vec![false; 3]);
    }

    #[test]
    fn a_burn_through_and_an_amad_fire_light_their_own_lamps() {
        let mut c = cockpit(&["amad_fire", "burn_thru_l", "burn_thru_r", "eng_fire_r"]);
        let v = frame_inputs();
        let s = sw(&c, &[]);
        for k in 0..3 {
            let mut flags = vec![false; 44];
            flags[34 + 7 + k] = true;
            let lit = c.lamps(&Frame { inputs: &v, switches: &s, flags: &flags }, true);
            assert_eq!(lit, (0..4).map(|n| n == k).collect::<Vec<_>>());
        }
    }

    #[test]
    fn the_f15i_panel_lights_low_alt_emis_and_amad() {
        let mut c = cockpit(&["jet_engine", "jet_l_gen", "jet_hyd", "low_alt", "emis_lmt", "amad_fire"]);
        let mut v = frame_inputs();
        v[slot("law_ft")] = -1.0;
        v[slot("agl_ft")] = 300.0;
        let s = sw(&c, &[]);
        c.set_jet_cautions(&["L GEN".to_string(), "ENGINE".to_string()]);
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![true, true, false, false, false, false]);
        c.acknowledge(false);
        assert!(c.lamps(&f, true)[0], "the panel's light stays on until its cause is gone");
        v[slot("law_ft")] = 500.0;
        v[slot("emis_lmt")] = 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true)[3..], [false, true, false], "LOW ALT only airborne");
        v[slot("airborne")] = 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(!c.lamps(&f, true)[3], "the climb after take-off: not above the LAW height yet");
        v[slot("agl_ft")] = 800.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(!c.lamps(&f, true)[3], "above it");
        v[slot("agl_ft")] = 300.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(c.lamps(&f, true)[3] && c.lamps(&f, true)[3], "down through the LAW height, until above it");
        v[slot("agl_ft")] = 800.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(!c.lamps(&f, true)[3], "above it again");
        v[slot("agl_ft")] = -1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(c.lamps(&f, true)[3], "no radar height with LAW enabled");
        let s = sw(&c, &[(FIRE_EXT, -1.0)]);
        assert!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)[5], "FIRE EXT at TEST");
        let mut c = cockpit(&["burn_thru_l", "burn_thru_r", "rwr_ai", "rwr_sam", "cm_program", "nuclear"]);
        let mut v = frame_inputs();
        let s = sw(&c, &[(FIRE_EXT, -1.0)]);
        v[slot("ind_sam")] = 1.0;
        v[slot("cm_running")] = 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![true, true, false, true, true, false], "TEST, SAM, a CMDS program");
        v[slot("lamp_test")] = 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(c.lamps(&f, true)[5], "a light with no cause in the sim lights on the lamp test");
    }

    #[test]
    fn the_f15i_obst_light_follows_the_obstacle_fly_up() {
        let mut c = cockpit(&["obst", "obst_unlit", "tf_fail"]);
        let s = sw(&c, &[]);
        let mut v = frame_inputs();
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), [false; 3]);
        v[slot("obstacle")] = 1.0;
        assert_eq!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true), [true, true, false]);
    }

    #[test]
    fn the_f15i_low_alt_flap_and_canopy_lights() {
        let mut c = cockpit(&["low_alt", "flap_transit", "flap_down", "canopy", "canopy_unlit"]);
        let s = sw(&c, &[]);
        let mut v = frame_inputs();
        v[slot("law_ft")] = -1.0;
        v[slot("tf_clear_ft")] = -1.0;
        v[slot("airborne")] = 1.0;
        let mut lit = |set: &[(&str, f64)]| {
            for (k, x) in set {
                v[slot(k)] = *x;
            }
            c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)
        };
        assert!(!lit(&[("agl_ft", 900.0)])[0] && !lit(&[("agl_ft", 700.0)])[0], "no LAW, no terrain following");
        assert!(lit(&[("law_ft", 500.0), ("agl_ft", -1.0)])[0], "LAW on, never a radar height");
        assert!(!lit(&[("law_ft", -1.0)])[0], "LAW off");
        assert!(!lit(&[("tf_clear_ft", 1000.0), ("agl_ft", 900.0)])[0]);
        assert!(!lit(&[("agl_ft", 760.0)])[0] && lit(&[("agl_ft", 740.0)])[0], "75 % of the set clearance");
        assert!(!lit(&[("agl_ft", -1.0)])[0], "no radar height: TF FAIL's");
        assert!(!lit(&[("agl_ft", 900.0)])[0] && !lit(&[("agl_ft", 500.0), ("gear_down", 1.0)])[0], "the approach");
        assert_eq!(lit(&[])[1..3], [false, false], "the flaps up");
        assert_eq!(lit(&[("flaps", 0.4)])[1..3], [true, false], "in transit");
        assert_eq!(lit(&[("flaps", 1.0)])[1..3], [false, true], "down");
        assert!(!lit(&[])[3], "the canopy closed and locked");
        assert!(lit(&[("canopy_open", 0.5)])[3]);
        assert_eq!(lit(&[("canopy_open", 0.0), ("lamp_test", 1.0)]), vec![true; 5], "LT TEST");
        assert_eq!(lit(&[("power", 0.0)]), vec![false; 5], "no power");
    }

    #[test]
    fn the_f15i_warning_caution_knob() {
        let mut w = WarnLights::default();
        assert_eq!(w.step(0.5, 0.5, 0.5, true), [1.0, 1.0, 1.0], "day: all bright");
        assert_eq!(w.step(0.1, 0.5, 0.5, true), [1.0, 1.0, 0.2], "day: the knob varies LOCK / SHOOT alone");
        assert_eq!(w.step(0.5, 0.0, 0.5, true)[0], 1.0);
        assert_eq!(w.step(1.0, 0.0, 0.5, true)[0], 1.0, "INST PNL at OFF: RESET does nothing");
        assert_eq!(w.step(1.0, 0.5, 0.5, true)[0], 1.0, "RESET is momentary: not taken later");
        w.step(0.9, 0.5, 0.5, true);
        assert_eq!(w.step(1.0, 0.5, 0.5, true), [WARN_DIM, WARN_DIM, 0.0], "RESET: night, LOCK / SHOOT disabled");
        assert_eq!(w.step(0.5, 0.5, 0.5, true), [WARN_DIM / 2.0, WARN_DIM, 0.0], "MASTER CAUTION's does not vary");
        for (inst, flood, power) in [(0.0, 0.5, true), (0.5, 1.0, true), (0.5, 0.5, false)] {
            assert_eq!(w.step(0.5, inst, flood, power)[0], 1.0, "back to day");
            w.step(1.0, 0.5, 0.5, true);
            assert_eq!(w.step(0.5, 0.5, 0.5, true)[0], WARN_DIM / 2.0);
        }
    }

    #[test]
    fn the_f15i_canopy_bow_and_master_mode_lights() {
        let mut c = cockpit(&["ar_rdy", "lock_shoot", "mode_nav", "mode_aa", "mode_ag", "mode_inst", "hud_bit"]);
        let s = sw(&c, &[]);
        let mut v = frame_inputs();
        v[slot("master_mode")] = -1.0;
        let mut lit = |set: &[(&str, f64)]| {
            for (k, x) in set {
                v[slot(k)] = *x;
            }
            c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)
        };
        assert_eq!(lit(&[]), vec![false; 7]);
        assert!(lit(&[("ar_ready", 1.0)])[0], "READY: the door open on its hydraulics");
        assert!(!lit(&[("ar_contact", 1.0)])[0], "out while the boom is latched");
        assert_eq!(lit(&[("master_mode", 0.0), ("radar_lock", 1.0)])[1..6], [false, true, false, false, false]);
        assert_eq!(lit(&[("master_mode", 1.0)])[1..6], [true, false, true, false, false], "steady on a lock in A/A");
        assert!(lit(&[("ticks_ms", BLINK_MS + 1.0)])[1]);
        assert!(!lit(&[("shoot", 1.0)])[1], "the shoot cue flashes it: the dark half");
        assert!(lit(&[("ticks_ms", 0.0)])[1], "and the lit half");
        assert!(lit(&[("master_mode", 2.0)])[4] && lit(&[("master_mode", 3.0)])[5]);
        assert!(!lit(&[("lamp_test", 1.0)])[6], "LT TEST leaves the BIT ball black");
        assert!(!lit(&[("hud_failed", 1.0)])[6], "no HUD power: the ball holds");
        assert!(lit(&[("hud_on", 1.0)])[6], "white with the HUD failed");
        assert!(lit(&[("hud_on", 0.0), ("hud_failed", 0.0), ("power", 0.0)])[6], "held without power");
        assert!(!lit(&[("hud_on", 1.0)])[6]);
    }

    #[test]
    fn the_f15i_chaff_flare_and_minimum_lights() {
        let mut c = cockpit(&["cm_chaff", "cm_flare", "cm_minimum"]);
        let mut v = frame_inputs();
        let s = sw(&c, &[]);
        for (k, x) in [("chaff_n", 30.0), ("flare_n", 0.0), ("chaff_bingo", 10.0), ("flare_bingo", 0.0)] {
            v[slot(k)] = x;
        }
        v[slot("chaff_ago_s")] = 99.0;
        v[slot("flare_ago_s")] = 99.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![false, true, true], "the flares out: FLARE steady, MINIMUM");
        v[slot("chaff_ago_s")] = 0.2;
        v[slot("ticks_ms")] = 0.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(c.lamps(&f, true)[0], "dispensing: the flash's lit half");
        v[slot("ticks_ms")] = BLINK_MS + 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert!(!c.lamps(&f, true)[0], "and its dark half");
        v[slot("flare_n")] = -1.0;
        v[slot("chaff_ago_s")] = 99.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![false, false, false], "no flare dispenser, the chaff above its bingo");
        let mut c = cockpit(&["displ_flo_lo"]);
        let s = sw(&c, &[]);
        v[slot("ecs_air")] = 0.0;
        assert!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)[0], "no bleed air");
        v[slot("ecs_air")] = 1.0;
        assert!(!c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)[0]);
        let mut c = cockpit(&["av_bit", "master_caution"]);
        let s = sw(&c, &[]);
        v[slot("av_bit_fail")] = 1.0;
        let f = Frame { inputs: &v, switches: &s, flags: &[] };
        assert_eq!(c.lamps(&f, true), vec![true, false], "AV BIT without MASTER CAUTION");
        c.acknowledge(false);
        assert!(!c.lamps(&f, true)[0], "MASTER CAUTION pressed puts it out");
        v[slot("av_bit_fail")] = 0.0;
        c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true);
        v[slot("av_bit_fail")] = 1.0;
        assert!(c.lamps(&Frame { inputs: &v, switches: &s, flags: &[] }, true)[0], "a new failure lights it again");
    }

    #[test]
    fn fault_cautions_and_f_ack() {
        let mut c = cockpit(&["caution_engine_fault", "caution_avionics", "master_caution"]);
        let v = frame_inputs();
        let s = sw(&c, &[]);
        let mut flags = vec![false; 41];
        flags[2] = true; // ENG FAIL
        let f = Frame { inputs: &v, switches: &s, flags: &flags };
        assert_eq!(c.lamps(&f, true), vec![true, false, true]);
        let rows = pfl_faults(&flags);
        assert_eq!(rows.iter().map(|&r| FAULTS[r].2).collect::<Vec<_>>(), vec![" ENG       FAIL "]);
        c.ack_faults(&rows);
        assert_eq!(c.lamps(&f, true), vec![false, false, false]);
        // Forgotten once no longer reported: lit again when it comes back.
        let clear = vec![false; 41];
        c.lamps(&Frame { inputs: &v, switches: &s, flags: &clear }, true);
        assert_eq!(c.lamps(&f, true), vec![true, false, true]);
    }

    #[test]
    fn rules() {
        let c = cockpit(&[]);
        let mut v = frame_inputs();
        let s = sw(&c, &[]);
        let lit =
            |c: &Cockpit3d, v: &[f64], s: &[f64], k: &str| c.lamp_on(k, &Frame { inputs: v, switches: s, flags: &[] });
        assert!(!lit(&c, &v, &s, "engine"));
        v[slot("phase")] = PHASE_OFF;
        assert!(lit(&c, &v, &s, "engine") && lit(&c, &v, &s, "flcs_pmg") && lit(&c, &v, &s, "caution_elec_sys"));
        assert!(!lit(&c, &v, &s, "hyd_oil_press"), "the pressure at the threshold");
        v[slot("hyd_bar")] = 10.0;
        assert!(lit(&c, &v, &s, "hyd_oil_press"));
        v[slot("aoa_index")] = 2.0;
        assert!(lit(&c, &v, &s, "aoa_on_speed") && !lit(&c, &v, &s, "aoa_slow"));
        v[slot("gear_down")] = 1.0;
        v[slot("leg_nose")] = 2.0;
        assert!(lit(&c, &v, &s, "gear_transit") && lit(&c, &v, &s, "gear_nose"));
        v[slot("leg_nose")] = 0.0;
        v[slot("gear_down")] = 0.0;
        assert!(!lit(&c, &v, &s, "gear_transit"));
        v[slot("gear_warning")] = 1.0;
        assert!(lit(&c, &v, &s, "gear_transit"), "the handle's lamp lit by the gear warning");
        assert!(!lit(&c, &v, &s, "caution_le_flaps"), "LE FLAPS at AUTO unset");
        assert!(lit(&c, &v, &sw(&c, &[(LE_FLAPS, 0.0)]), "caution_le_flaps"));
        v[slot("ufc_up")] = 1.0;
        assert!(lit(&c, &v, &sw(&c, &[(AIR_SOURCE, 0.0)]), "caution_equip_hot"));
        assert!(lit(&c, &v, &sw(&c, &[(AIR_SOURCE, 3.0)]), "caution_equip_hot"), "RAM below 70 kt");
        assert!(!lit(&c, &v, &s, "unknown_lamp"));
    }
}
