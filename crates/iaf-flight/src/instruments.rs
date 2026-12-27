//! The cockpit state the panel, HUD and MFD pages read (`S`, the global 0x684760; docs/cockpit.md "Round gauges"
//! and "Attitude indicators"), from the flight model's state as the player controller fills it (`FUN_00448b20`:
//! `FUN_004458b0`, `FUN_004459a0`; the engine and fuel values @45ac00). The host only draws them.

use crate::aircraft::{G, State};
use crate::vec3::Vec3;

/// m/s → kt (`0x600a70`, `0x611cac`).
const KT: f32 = 1.942_795_5;
/// m/s → ft/min (`0x600a74`).
const FPM: f32 = 196.848;
/// m → ft (`0x600a68`, `0x611cb0`).
const FT: f32 = 3.281;
/// kg → lb (`0x6010b0`).
const LB: f32 = 2.204_63;

/// One engine's damage flags (docs/damage.md §5, left 2 / 16 / 22, right 3 / 17 / 23).
#[derive(Debug, Clone, Copy, Default)]
pub struct EngineDamage {
    pub cut_out: bool,
    pub fire: bool,
    pub permanent: bool,
    /// Afterburner damage (8 / 9): the AB flag reads 0. Only the Better cockpit's throttle needle reads it.
    pub afterburner: bool,
}

#[derive(Debug, Clone, Copy, Default)]
pub struct Instruments {
    /// S+0x330: the airspeed (FM query 5), kt — SPEEDCLOCK, the HUD's "T".
    pub tas_kt: f32,
    /// S+0x334: the horizontal ground speed (query 6), kt — the HUD's "G".
    pub ground_kt: f32,
    /// S+0x33c: the indicated airspeed (query 0x10, [`ias`]) · KT — the HUD's plain number, the MFD ADI page.
    pub ias_kt: f32,
    /// S+0x54: vertical speed (query 7), ft/min — VARIOCLOCK, PANELVARIO.
    pub vs_fpm: f32,
    /// S+0x3c: the wheels' height above the ground, ft; 0 below 1 ft.
    pub agl_ft: f32,
    /// S+0x1058: total fuel / internal capacity, at most 1 — FUELCLOCK.
    pub fuel_fill: f32,
    /// S+0x1040.. / +0x1060..: [THROTTLE, RPM, TEMP] needles per engine (left, right), [`engine_needles`].
    pub engines: [[f32; 3]; 2],
    /// Better cockpit (ours): total fuel / the fuel capacity with the tanks loaded now (FuelWeight + tanks).
    pub fuel_fill_total: f32,
}

/// FM query 0x10 (@5a9894): with V the airspeed in kt and h the height in ft,
/// `r = ((−1.305e-5 + 3.1825e-9·V)·h + 1.0017)·V − 3.122`; it returns r in m/s (·0.5147222) when
/// 50 ≤ r ≤ 999, else V itself — in kt, which the caller converts to kt once more (below 50 kt indicated,
/// e.g. taxiing, the cockpit shows 1.94 × the speed: the original's unit slip). `fix` (Real data,
/// `Params::ias_low_speed_fix`): the airspeed in m/s instead.
pub fn ias(speed: f32, height_m: f32, fix: bool) -> f32 {
    let v = speed * KT;
    let r = ((-1.305e-5 + 3.1825e-9 * v) * (height_m * FT) + 1.0017) * v - 3.122;
    if (50.0..=999.0).contains(&r) {
        r * 0.514_722_2
    } else if fix {
        speed
    } else {
        v
    }
}

/// The engine needles (@45ac00) from the RPM fraction: THROTTLE = rpm, RPM = clamp(rpm, 0.6, 0.97),
/// TEMP = clamp(rpm, 0.5, 0.8); fire → TEMP 0.9, cut out → RPM 0, permanent damage → THROTTLE and RPM 0.
pub fn engine_needles(rpm: f32, d: EngineDamage) -> [f32; 3] {
    let mut n = [rpm, rpm.clamp(0.6, 0.97), rpm.clamp(0.5, 0.8)];
    if d.fire {
        n[2] = 0.9;
    }
    if d.cut_out {
        n[1] = 0.0;
    }
    if d.permanent {
        n[0] = 0.0;
        n[1] = 0.0;
    }
    n
}

/// Better cockpit (ours, docs/cockpit.md "Better cockpit"): the engine needles from the FM's own values.
/// THROTTLE = rpm, then 1.1 / 1.2 in AB 1 / 2 (no AB with the afterburner or the engine damaged); RPM = the RPM
/// ramp itself (0 engine off, 0.6 idle, 1.0 military, spool-up at 15 %/s); TEMP = `temp_c` / 1000 ([`EngineTemps`]).
/// Cut out → RPM 0, permanent damage → THROTTLE and RPM 0, as the original.
pub fn better_engine_needles(rpm: f32, ab_stage: u8, temp_c: f32, d: EngineDamage) -> [f32; 3] {
    let stage = if d.afterburner || d.permanent || d.cut_out { 0 } else { ab_stage.min(2) };
    let mut n = [rpm + 0.1 * stage as f32, rpm, temp_c / 1000.0];
    if d.cut_out {
        n[1] = 0.0;
    }
    if d.permanent {
        n[0] = 0.0;
        n[1] = 0.0;
    }
    n
}

/// Better cockpit `dials_by_label` (ours, docs/cockpit.md "Gauges on their labelled dials"): the F-16's exhaust
/// nozzle position (%, 0 closed .. 100 open) and engine oil pressure (psi) from the needle RPM `rpm` (0 engine off,
/// 0.6 idle, 1.0 military; the Better RPM after damage) and the AB stage. T.O. GR1F-16CJ-1 gives the shape: ground
/// idle (gear handle down) opens the nozzle past 80 %, flight idle 0–20 %, military at most 20 %, the AB opens it;
/// oil rises about 15 psi from idle to military, at least 15 psi at idle. The numbers are inferred: ground idle 85 %,
/// flight idle 20 %, military 5 %, AB 1 / 2 at 50 / 100 %; oil 30 psi at idle, 45 psi at military; both fall to 0
/// with the RPM below idle.
pub fn nozzle_and_oil(rpm: f32, ab_stage: u8, gear_down: bool, d: EngineDamage) -> [f32; 2] {
    let stage = if d.afterburner || d.permanent || d.cut_out { 0 } else { ab_stage.min(2) };
    let idle_noz = if gear_down { 85.0 } else { 20.0 };
    let (noz, oil) = if rpm < 0.6 {
        let k = (rpm / 0.6).max(0.0);
        (idle_noz * k, 30.0 * k)
    } else {
        let k = ((rpm - 0.6) / 0.4).min(1.0);
        (idle_noz * (1.0 - k) + 5.0 * k, 30.0 + 15.0 * k)
    };
    [if stage > 0 { 50.0 * stage as f32 } else { noz }, oil]
}

/// The Better cockpit's engine temperature (exhaust gas / turbine temperature, °C), one per engine: a first-order
/// lag toward a target from the RPM and the AB stage. All constants are inferred (docs/cockpit.md "Engine
/// temperature"): ambient 15 °C, idle (60 % RPM) 450 °C, military 650 °C, +15 °C per AB stage, an engine fire
/// 900 °C; it heats with a 2 s time constant and cools with 8 s.
#[derive(Debug, Clone, Copy, Default)]
pub struct EngineTemps {
    c: [f32; 2],
    /// The temperature an emergency drives each engine to (`sixdof::emergencies`); None: its own.
    pub forced: [Option<f32>; 2],
    /// The FM time of the last update; None before the first (the temperature then starts at its target).
    t: Option<f64>,
}

impl EngineTemps {
    pub const AMBIENT: f32 = 15.0;
    pub const IDLE: f32 = 450.0;
    pub const MIL: f32 = 650.0;
    pub const PER_AB_STAGE: f32 = 15.0;
    pub const FIRE: f32 = 900.0;
    pub const TAU_HEAT: f32 = 2.0;
    pub const TAU_COOL: f32 = 8.0;

    /// The temperature an engine settles at.
    pub fn target(rpm: f32, ab_stage: u8, d: EngineDamage) -> f32 {
        if d.fire {
            return Self::FIRE;
        }
        if d.cut_out || d.permanent || rpm <= 0.0 {
            return Self::AMBIENT;
        }
        let dry = if rpm < 0.6 {
            Self::AMBIENT + (Self::IDLE - Self::AMBIENT) * rpm / 0.6
        } else {
            Self::IDLE + (Self::MIL - Self::IDLE) * ((rpm - 0.6) / 0.4).min(1.0)
        };
        let stage = if d.afterburner { 0 } else { ab_stage.min(2) };
        dry + Self::PER_AB_STAGE * stage as f32
    }

    /// Steps both engines to the FM time `time` (s) and returns their temperatures (°C). A time going back (a
    /// restarted flight) starts again at the target.
    pub fn update(&mut self, time: f64, rpm: f32, ab_stage: u8, d: [EngineDamage; 2]) -> [f32; 2] {
        self.update_each(time, [rpm; 2], [ab_stage; 2], d)
    }

    /// [`EngineTemps::update`] with each engine at its own RPM and afterburner stage (a twin whose engines run
    /// apart, modern-iaf/docs/flight-model.md §9.25).
    pub fn update_each(&mut self, time: f64, rpm: [f32; 2], ab_stage: [u8; 2], d: [EngineDamage; 2]) -> [f32; 2] {
        let dt = match self.t {
            Some(t0) if time >= t0 => (time - t0) as f32,
            _ => f32::INFINITY,
        };
        self.t = Some(time);
        let forced = self.forced;
        for (((c, d), (rpm, ab_stage)), forced) in
            self.c.iter_mut().zip(d).zip(rpm.into_iter().zip(ab_stage)).zip(forced)
        {
            let target = forced.unwrap_or_else(|| Self::target(rpm, ab_stage, d));
            let tau = if target > *c { Self::TAU_HEAT } else { Self::TAU_COOL };
            *c += (target - *c) * (1.0 - (-dt / tau).exp());
        }
        self.c
    }
}

/// The F-16's exhaust nozzle position as its NOZ POS gauge shows it (%), one per engine: a first-order lag toward
/// [`nozzle_and_oil`]'s position, as the nozzle's actuators move it (inferred: `TAU` 0.8 s, a step to an afterburner
/// stage taking about 2 s). Until 2026-11-16 the gauge took the position as it was, so each AB stage jumped it 50 %
/// in one frame (the user: "the second move by the throttle, but jump").
#[derive(Debug, Clone, Copy, Default)]
pub struct NozzleLag {
    pos: [f32; 2],
    /// The FM time of the last update; None before the first (the position then starts at its target).
    t: Option<f64>,
}

impl NozzleLag {
    pub const TAU: f32 = 0.8;

    /// Steps both nozzles toward `target` (%) to the FM time `time` (s) and returns their positions. A time going
    /// back (a restarted flight) starts again at the target.
    pub fn update(&mut self, time: f64, target: [f32; 2]) -> [f32; 2] {
        let dt = match self.t {
            Some(t0) if time >= t0 => (time - t0) as f32,
            _ => f32::INFINITY,
        };
        self.t = Some(time);
        let k = 1.0 - (-dt / Self::TAU).exp();
        for (p, g) in self.pos.iter_mut().zip(target) {
            *p += (g - *p) * k;
        }
        self.pos
    }
}

/// Ours (the F-16 3D cockpit's ADI, docs/cockpit.md "3D cockpit"): the turn needle's yaw rate and the slip ball's
/// specific force, from the FM state's change between two updates (the FM keeps no body rates or accelerations),
/// each lagged by `TAU` (FlightGear's slip ball: a low pass of dt·2, inferred for the needle too).
#[derive(Debug, Clone, Copy)]
pub struct TurnSlip {
    /// The last update: FM time, velocity (m/s, ENU), the nose's direction.
    last: Option<(f64, Vec3, Vec3)>,
    /// The body yaw rate, °/s, nose right positive.
    pub yaw_rate_dps: f32,
    /// The specific force (what an accelerometer reads) along the right wing, g: right positive.
    pub lateral_g: f32,
    /// The specific force along the body's up axis, g (1 in level flight).
    pub normal_g: f32,
}

impl Default for TurnSlip {
    fn default() -> Self {
        TurnSlip { last: None, yaw_rate_dps: 0.0, lateral_g: 0.0, normal_g: 1.0 }
    }
}

impl TurnSlip {
    pub const TAU: f32 = 0.5;
    /// A gap longer than this (s), or a time going back, starts the measure again (a new flight, a jump).
    pub const MAX_DT: f64 = 0.5;

    /// Steps to the FM time `time` with the jet's velocity (m/s, ENU) and body axes (ENU unit vectors). The same
    /// time again (paused) keeps the values.
    pub fn update(&mut self, time: f64, velocity: Vec3, forward: Vec3, right: Vec3, up: Vec3) {
        let last = self.last.replace((time, velocity, forward));
        let Some((t0, v0, f0)) = last else { return };
        let dt = time - t0;
        if dt == 0.0 {
            return;
        }
        if !(0.0..=Self::MAX_DT).contains(&dt) {
            *self = TurnSlip { last: self.last, ..Default::default() };
            return;
        }
        // The rotation of the nose (ω ⟂ nose = f0 × f1 / dt) about the body's up axis: + turns it left.
        let yaw = -(f0.cross(forward).dot(up) / dt).to_degrees() as f32;
        let g = G as f64;
        let f = (velocity - v0) / dt + Vec3::new(0.0, 0.0, g);
        let k = 1.0 - (-(dt as f32) / Self::TAU).exp();
        self.yaw_rate_dps += (yaw - self.yaw_rate_dps) * k;
        self.lateral_g += ((f.dot(right) / g) as f32 - self.lateral_g) * k;
        self.normal_g += ((f.dot(up) / g) as f32 - self.normal_g) * k;
    }
}

/// The F-16's cabin pressure schedule (cabin altitude, ft, from the pressure altitude, ft): unpressurised to
/// 8,000 ft, 8,000 ft held to about 23,000 ft, then a 5 psi differential, by the ISA (FlightGear's F-16 table
/// `pressure-ft-pressurized`; the 5 psi above 23,000 ft of earlier fighters, docs/cockpit.md "3D cockpit").
pub fn cabin_altitude_ft(alt_ft: f32) -> f32 {
    const SL_PSI: f32 = 14.696;
    const LAPSE: f32 = 6.8756e-6; // 1/ft
    const EXP: f32 = 5.2559;
    const TROPOPAUSE_FT: f32 = 36_089.0;
    if alt_ft <= 8000.0 {
        return alt_ft;
    }
    let p = if alt_ft <= TROPOPAUSE_FT {
        SL_PSI * (1.0 - LAPSE * alt_ft).powf(EXP)
    } else {
        3.2825 * (-(alt_ft - TROPOPAUSE_FT) / 20_806.0).exp()
    };
    // The cabin's pressure (≥ 5 psi) always lies in the troposphere's band.
    let h = (1.0 - ((p + 5.0) / SL_PSI).powf(1.0 / EXP)) / LAPSE;
    h.clamp(8000.0, alt_ft)
}

/// The cockpit state from the FM state. `ground_height` / `gear_clearance` in m, `internal_fuel_kg` the
/// capacity (FuelWeight), `fuel_capacity_kg` the fuel maximum with the tanks (FuelWeight + tanks), `ias_fix` = `Params::ias_low_speed_fix`. Both engines read the one RPM (the original
/// has one engine state too).
pub fn instruments(
    s: &State,
    ground_height: f32,
    gear_clearance: f32,
    internal_fuel_kg: f32,
    fuel_capacity_kg: f32,
    ias_fix: bool,
    damage: [EngineDamage; 2],
) -> Instruments {
    let v = s.velocity;
    let height = s.position[2] as f32;
    // FUN_004458b0: (z − ground)·FT − clearance·FT, 0 below 1.
    let agl = (height - ground_height) * FT - gear_clearance * FT;
    // @45acb9: fuel / capacity, capped at 1; with no capacity the fuel itself.
    let (fuel, cap) = (s.fuel_kg * LB, internal_fuel_kg * LB);
    let rpm = s.rpm * 0.01;
    Instruments {
        tas_kt: s.speed * KT,
        ground_kt: (v[0] * v[0] + v[1] * v[1]).sqrt() * KT,
        ias_kt: ias(s.speed, height, ias_fix) * KT,
        vs_fpm: v[2] * FPM,
        agl_ft: if agl < 1.0 { 0.0 } else { agl },
        fuel_fill: if cap > 0.0 { (fuel / cap).min(1.0) } else { fuel },
        engines: [engine_needles(rpm, damage[0]), engine_needles(rpm, damage[1])],
        fuel_fill_total: if fuel_capacity_kg > 0.0 { (s.fuel_kg / fuel_capacity_kg).min(1.0) } else { 0.0 },
    }
}

/// Ours, "Better cockpit" (docs/cockpit.md "Better cockpit"): the AoA indexer's lit symbol (`aoa_indexer`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Indexer {
    /// No indexer on the jet.
    #[default]
    Off = 0,
    /// The upper chevron: AoA high, speed low.
    Slow = 1,
    /// The donut: on-speed AoA.
    OnSpeed = 2,
    /// The lower chevron: AoA low, speed high.
    Fast = 3,
}

/// The indexer for type `type_code` at `aoa_deg`. Only the F-16 (100) has one in the panel art. Its T.O.
/// GR1F-16CJ-1 fig. 1-52 shows the upper chevron at 15°, the donut at 13° (the optimum landing AoA), the lower
/// chevron at 11°, and the indexer works with the gear up or down; the band edges 12° / 14° (half-way) are
/// inferred.
pub fn aoa_indexer(type_code: u32, aoa_deg: f32) -> Indexer {
    match type_code {
        100 if aoa_deg > 14.0 => Indexer::Slow,
        100 if aoa_deg >= 12.0 => Indexer::OnSpeed,
        100 => Indexer::Fast,
        _ => Indexer::Off,
    }
}

/// Ours, "Better cockpit" warning lamps the original leaves unlit (`warning_lamps`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Warnings {
    /// F-16 FLCS: a flight-control failure, damage 18 (hydraulics) or 24 (total flight control).
    pub flcs: bool,
    /// F-16 TO/LDG CONFIG: in flight below 10,000 ft and 190 kt, descending faster than 250 ft/min, with the gear
    /// not down and locked (T.O. GR1F-16CJ-1, "TO/LDG CONFIG Warning Light"; its TEF condition is left out: the
    /// game's flaps are a key of their own).
    pub to_ldg_config: bool,
    /// F-16 AR/NWS (the AR status indicator's middle lamp, green): nose-wheel steering engaged. The real jet
    /// engages it with the NWS button on the ground (T.O. GR1F-16CJ-1, "NWS Light"); the game steers the nose wheel
    /// with the pedals whenever it is on the ground (v1.1), so: on the ground (inferred).
    pub ar_nws: bool,
}

/// The warning lamps from the flight state ([`Instruments`] units; `gear` the FM's gear ramp, 0 = down and locked)
/// and the damage flags 0..24 (docs/damage.md §5; a shorter slice reads as unset).
pub fn warnings(on_ground: bool, alt_ft: f32, ias_kt: f32, vs_fpm: f32, gear: f32, flags: &[bool]) -> Warnings {
    let flag = |i: usize| flags.get(i).copied().unwrap_or(false);
    Warnings {
        flcs: flag(18) || flag(24),
        to_ldg_config: !on_ground && alt_ft < 10_000.0 && ias_kt < 190.0 && vs_fpm < -250.0 && gear > 0.0,
        ar_nws: on_ground,
    }
}

/// Ours, "Better cockpit" MiG gauges (docs/mig-cockpits.md §4): jet fuel's density, kg per litre (inferred: a
/// kerosene's, 0.775–0.84 kg/l).
pub const FUEL_DENSITY: f32 = 0.78;
/// The MiG-29's radar altimeter face ends at 1500 m (the art); above it the set's flag shows (inferred).
pub const RADAR_ALT_MAX_M: f32 = 1500.0;
/// The bank beyond which the radar altimeter's beam leaves the ground below and the flag shows (inferred).
pub const RADAR_ALT_MAX_BANK: f32 = 60.0;

/// The MiG-23's litre fuel gauge (`dials_by_label`): the fuel in litres. `with_tanks` (`fuel_total`) reads all
/// the fuel; else the fuel capped at the internal capacity, as the original's fill.
pub fn fuel_litres(fuel_kg: f32, internal_fuel_kg: f32, with_tanks: bool) -> f32 {
    (if with_tanks { fuel_kg } else { fuel_kg.min(internal_fuel_kg) }) / FUEL_DENSITY
}

/// The MiG-29's radar altimeter (`radar_alt`): the wheels' height in m (`agl_ft` from [`Instruments`]) and
/// whether it is valid (the red flag hidden): on the face and within the bank limit.
pub fn radar_altimeter(agl_ft: f32, roll_deg: f32) -> (f32, bool) {
    let m = agl_ft / FT;
    (m, m <= RADAR_ALT_MAX_M && roll_deg.abs() <= RADAR_ALT_MAX_BANK)
}

/// The MiG-29 radar altimeter's danger height, m (`radar_alt`): the reading of the yellow index the art paints
/// (77.5° on the face, between the 60 m and 80 m ticks; inferred: the real index is set by the pilot).
pub const RADAR_ALT_DANGER_M: f32 = 70.0;

/// Below the danger height with a valid reading: the warning lamp lights (and the voice warning plays).
pub fn radar_alt_danger(m: f32, valid: bool) -> bool {
    valid && m < RADAR_ALT_DANGER_M
}

/// The MiG-23's hydraulic pressure gauge (`hyd_gauge`): the normal pressure, kgf/cm² (inferred: above the
/// 160–175 kgf/cm² low-pressure warning the MiG-23 manual pages quote, docs/mig-cockpits.md §4.6).
pub const HYD_NORMAL: f32 = 210.0;
/// The engine RPM (fraction) from which the engine-driven pumps give the full pressure (inferred).
pub const HYD_FULL_RPM: f32 = 0.5;

/// The pressure of both hydraulic systems, kgf/cm²: the normal pressure from the engine-driven pumps, 0 with the
/// hydraulics damage (flag 18).
pub fn hydraulic_pressure(rpm: f32, damaged: bool) -> f32 {
    if damaged { 0.0 } else { HYD_NORMAL * (rpm / HYD_FULL_RPM).clamp(0.0, 1.0) }
}

/// Ours, the F-16 3D cockpit's HYD PRESS A / B gauge: each system's pressure / its normal pressure, from the
/// engine-driven pumps as `hydraulic_pressure`. The hydraulics damage (flag 18) empties system A and leaves B: the
/// stick still moves the surfaces at a quarter (docs/damage.md §5.3; inferred).
pub fn hydraulic_systems(rpm: f32, damaged: bool) -> [f32; 2] {
    let b = (rpm / HYD_FULL_RPM).clamp(0.0, 1.0);
    [if damaged { 0.0 } else { b }, b]
}

/// The ILS deviation at the full deflection of the MiG-23 ПНП's bars, degrees (`pnp_bars`; inferred: the usual
/// ILS full scale, localizer ±2.5°, glideslope ±0.7°).
pub const PNP_LOC_FULL_DEG: f32 = 2.5;
pub const PNP_GS_FULL_DEG: f32 = 0.7;

/// The ПНП's К (course) and Г (glide) bars from the HUD's ILS deviations (degrees): each −1..1 of the full
/// deflection, the same sense as the HUD's lines (the bar shows where the beam is).
pub fn pnp_bars(loc_deg: f32, gs_deg: f32) -> [f32; 2] {
    [(loc_deg / PNP_LOC_FULL_DEG).clamp(-1.0, 1.0), (gs_deg / PNP_GS_FULL_DEG).clamp(-1.0, 1.0)]
}

/// The MiG-29 AoA / g meter's max-g memory needle (`uua`, inferred): the highest g since the flight start; on the
/// ground it resets to the current g (the real meter's reset button has no key in the game).
pub fn g_memory(held: f32, g: f32, on_ground: bool) -> f32 {
    if on_ground { g } else { held.max(g) }
}

/// The earth's rate, deg/h: a free directional gyro drifts apparently by this × sin(latitude).
const EARTH_DEG_H: f64 = 15.041;
/// The AHRS's slaving rate to the magnetic azimuth detector, and its own gyro's drift beyond the earth's, deg/min
/// (inferred: the TO gives neither).
const SLAVE_DEG_MIN: f64 = 2.0;
const GYRO_DEG_H: f64 = 1.0;

/// The F-15E's attitude heading reference set and its compass control panel (TO 1F-15E-1 pp. 1-127 to 1-129): the
/// mode selector COMP / DG / SLAVED, PUSH TO SYNC, the hemisphere switch and the latitude knob. Its heading goes to
/// the HSI with AHRS selected (a later slice draws it).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ahrs {
    /// The mode: 0 COMP, 1 DG, 2 SLAVED.
    pub mode: u8,
    /// The hemisphere switch at S, the latitude knob's setting, deg (0…90).
    pub south: bool,
    pub lat_set: f64,
    /// PUSH TO SYNC held.
    pub sync: bool,
    /// The directional gyro's heading, deg.
    pub gyro: f64,
    started: bool,
}

impl Default for Ahrs {
    fn default() -> Ahrs {
        Ahrs { mode: 2, south: false, lat_set: 45.0, sync: false, gyro: 0.0, started: false }
    }
}

/// `a − b` in −180…180, deg.
fn wrap180(d: f64) -> f64 {
    (d + 180.0).rem_euclid(360.0) - 180.0
}

impl Ahrs {
    /// A switch set: "compass_slave" 0 COMP, 1 DG, 2 SLAVED; "compass_ns" 0 N, 1 S; "compass_lat" 0…90, deg;
    /// "compass_sync" 1 held. False for another name.
    pub fn set(&mut self, name: &str, pos: i8) -> bool {
        let next = |now: i8, n: i8| crate::sixdof::fuel::next_pos(now, pos, n);
        match name {
            "compass_slave" => self.mode = next(self.mode as i8, 3) as u8,
            "compass_ns" => self.south = next(i8::from(self.south), 2) == 1,
            "compass_lat" => self.lat_set = pos.clamp(0, 90) as f64,
            "compass_sync" => self.sync = next(i8::from(self.sync), 2) == 1,
            _ => return false,
        }
        true
    }

    /// A switch's position ([`Ahrs::set`]'s values); None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        Some(match name {
            "compass_slave" => self.mode as i8,
            "compass_ns" => i8::from(self.south),
            "compass_lat" => self.lat_set.round() as i8,
            "compass_sync" => i8::from(self.sync),
            _ => return None,
        })
    }

    /// A step of `dt` s with the magnetic heading `mag` (deg) at latitude `lat` (deg, north positive): the gyro drifts
    /// by the earth's rate less the compensation the hemisphere switch and the latitude knob set, plus its own; SLAVED
    /// pulls it to the magnetic heading, PUSH TO SYNC at once (SLAVED: the fast synchronisation; DG: the heading set
    /// in, inferred for the knob's slew).
    pub fn step(&mut self, dt: f64, mag: f64, lat: f64) {
        if !self.started {
            (self.gyro, self.started) = (mag, true);
        }
        let set = if self.south { -self.lat_set } else { self.lat_set };
        let drift = EARTH_DEG_H * (lat.to_radians().sin() - set.to_radians().sin()) + GYRO_DEG_H;
        self.gyro = (self.gyro + drift * dt / 3_600.0).rem_euclid(360.0);
        let err = wrap180(mag - self.gyro);
        if self.sync && self.mode != 0 {
            self.gyro = mag.rem_euclid(360.0);
        } else if self.mode == 2 {
            self.gyro =
                (self.gyro + err.clamp(-SLAVE_DEG_MIN * dt / 60.0, SLAVE_DEG_MIN * dt / 60.0)).rem_euclid(360.0);
        }
    }

    /// The AHRS's heading, deg: the magnetic azimuth detector's in COMP, the gyro's otherwise.
    pub fn heading(&self, mag: f64) -> f64 {
        if self.mode == 0 { mag.rem_euclid(360.0) } else { self.gyro }
    }

    /// The sync indicator meter: the gyro less the magnetic heading in SLAVED, deg (−180…180), 0 otherwise.
    pub fn sync_error(&self, mag: f64) -> f64 {
        if self.mode == 2 { wrap180(self.gyro - mag) } else { 0.0 }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mig_fuel_litres_and_radar_altimeter() {
        assert!((fuel_litres(780.0, 5000.0, false) - 1000.0).abs() < 0.01);
        assert!((fuel_litres(7800.0, 3900.0, false) - 5000.0).abs() < 0.01, "capped at the internal fuel");
        assert!((fuel_litres(7800.0, 3900.0, true) - 10_000.0).abs() < 0.1, "with the tanks");
        let (m, ok) = radar_altimeter(328.1, 10.0);
        assert!((m - 100.0).abs() < 0.01 && ok);
        assert!(!radar_altimeter(328.1, -70.0).1, "steep bank");
        assert!(!radar_altimeter(1600.0 * FT, 0.0).1, "off the face");
        assert!(radar_alt_danger(50.0, true) && !radar_alt_danger(50.0, false) && !radar_alt_danger(90.0, true));
    }

    #[test]
    fn mig_hydraulics_pnp_bars_and_g_memory() {
        assert_eq!(hydraulic_pressure(0.9, false), HYD_NORMAL);
        assert_eq!(hydraulic_pressure(0.25, false), HYD_NORMAL * 0.5, "spooling pumps");
        assert_eq!(hydraulic_pressure(0.9, true), 0.0, "hydraulics damage");
        assert_eq!(pnp_bars(1.25, -0.35), [0.5, -0.5]);
        assert_eq!(pnp_bars(-9.0, 3.0), [-1.0, 1.0], "pinned at full deflection");
        let held = [1.0, 6.5, 3.0].iter().fold(0.0, |h, &g| g_memory(h, g, false));
        assert_eq!(held, 6.5);
        assert_eq!(g_memory(held, 1.0, true), 1.0, "reset on the ground");
    }

    #[test]
    fn ias_reads_low_at_altitude_and_slips_below_50_unless_fixed() {
        // Sea level: about the airspeed (1.0017·V − 3.1).
        let sl = ias(150.0, 0.0, false) * KT;
        assert!((sl - (1.0017 * 150.0 * KT - 3.122)).abs() < 0.1, "{sl}");
        // 30,000 ft at 250 m/s (486 kt): well below the true speed.
        let hi = ias(250.0, 9144.0, false) * KT;
        assert!(hi < 0.75 * 250.0 * KT && hi > 50.0, "{hi}");
        // 10 m/s (19 kt) taxiing: r < 50, so V in kt comes back and reads ×1.94 again.
        assert!((ias(10.0, 0.0, false) * KT - 10.0 * KT * KT).abs() < 0.01);
        // Real data: the airspeed itself.
        assert!((ias(10.0, 0.0, true) * KT - 10.0 * KT).abs() < 0.001);
        assert_eq!(ias(150.0, 0.0, true), ias(150.0, 0.0, false));
    }

    #[test]
    fn engine_needles_follow_rpm_and_damage() {
        let none = EngineDamage::default();
        assert_eq!(engine_needles(0.3, none), [0.3, 0.6, 0.5]);
        let fire = EngineDamage { fire: true, ..none };
        assert_eq!(engine_needles(1.0, fire), [1.0, 0.97, 0.9]);
        let dead = EngineDamage { permanent: true, ..none };
        assert_eq!(engine_needles(1.0, dead), [0.0, 0.0, 0.8]);
        let cut = EngineDamage { cut_out: true, ..none };
        assert_eq!(engine_needles(0.7, cut), [0.7, 0.0, 0.7]);
    }

    #[test]
    fn f16_aoa_indexer_bands() {
        assert_eq!(aoa_indexer(100, 16.0), Indexer::Slow);
        assert_eq!(aoa_indexer(100, 13.0), Indexer::OnSpeed);
        assert_eq!(aoa_indexer(100, 12.0), Indexer::OnSpeed);
        assert_eq!(aoa_indexer(100, 11.0), Indexer::Fast);
        assert_eq!(aoa_indexer(100, 0.0), Indexer::Fast);
        assert_eq!(aoa_indexer(110, 13.0), Indexer::Off);
    }

    #[test]
    fn warnings_follow_damage_and_the_approach() {
        let w = warnings(false, 2000.0, 160.0, -1000.0, 1.569, &[]);
        assert!(w.to_ldg_config && !w.flcs);
        assert!(!warnings(false, 2000.0, 160.0, -1000.0, 0.0, &[]).to_ldg_config, "gear down and locked");
        assert!(!warnings(false, 2000.0, 200.0, -1000.0, 0.5, &[]).to_ldg_config, "fast");
        assert!(!warnings(false, 2000.0, 160.0, 0.0, 0.5, &[]).to_ldg_config, "level");
        assert!(!warnings(false, 12000.0, 160.0, -1000.0, 0.5, &[]).to_ldg_config, "high");
        assert!(!warnings(true, 0.0, 100.0, -1000.0, 0.5, &[]).to_ldg_config, "on the ground");
        assert!(warnings(true, 0.0, 0.0, 0.0, 0.0, &[]).ar_nws && !w.ar_nws, "AR/NWS on the ground only");
        let mut f = vec![false; 25];
        f[18] = true;
        assert!(warnings(false, 0.0, 0.0, 0.0, 0.0, &f).flcs);
        f[18] = false;
        f[24] = true;
        assert!(warnings(false, 0.0, 0.0, 0.0, 0.0, &f).flcs);
    }

    #[test]
    fn nozzle_opens_at_ground_idle_and_in_ab_and_oil_rises_with_rpm() {
        let ok = EngineDamage::default();
        let near = |a: [f32; 2], b: [f32; 2]| (a[0] - b[0]).abs() < 1e-4 && (a[1] - b[1]).abs() < 1e-4;
        assert!(near(nozzle_and_oil(0.6, 0, true, ok), [85.0, 30.0]));
        assert!(near(nozzle_and_oil(0.6, 0, false, ok), [20.0, 30.0]));
        assert!(near(nozzle_and_oil(1.0, 0, false, ok), [5.0, 45.0]));
        assert!(near(nozzle_and_oil(1.0, 1, false, ok), [50.0, 45.0]));
        assert!(near(nozzle_and_oil(1.0, 2, false, ok), [100.0, 45.0]));
        assert!(near(nozzle_and_oil(0.0, 0, true, ok), [0.0, 0.0]));
        // No AB with the afterburner damaged.
        assert!(near(nozzle_and_oil(1.0, 2, false, EngineDamage { afterburner: true, ..ok }), [5.0, 45.0]));
    }

    #[test]
    fn better_needles_show_real_rpm_and_ab_stages() {
        let none = EngineDamage::default();
        // Engine off, spool-up, idle, military: the RPM ramp itself (the original reads 0.6 / 0.6 / 0.6 / 0.97).
        for rpm in [0.0, 0.3, 0.6, 1.0] {
            assert_eq!(better_engine_needles(rpm, 0, 0.0, none)[1], rpm);
        }
        // AB 1 / 2 above military on the throttle needle.
        assert!((better_engine_needles(1.0, 1, 0.0, none)[0] - 1.1).abs() < 1e-6);
        assert!((better_engine_needles(1.0, 2, 0.0, none)[0] - 1.2).abs() < 1e-6);
        let ab = EngineDamage { afterburner: true, ..none };
        assert_eq!(better_engine_needles(1.0, 2, 0.0, ab)[0], 1.0);
        let dead = EngineDamage { permanent: true, ..none };
        assert_eq!(better_engine_needles(1.0, 2, 650.0, dead), [0.0, 0.0, 0.65]);
    }

    #[test]
    fn the_nozzle_follows_its_target_with_a_lag() {
        let mut n = NozzleLag::default();
        assert_eq!(n.update(0.0, [5.0, 5.0]), [5.0, 5.0]);
        let p = n.update(NozzleLag::TAU as f64, [55.0, 5.0]);
        assert!((p[0] - (5.0 + 50.0 * (1.0 - (-1.0f32).exp()))).abs() < 0.01 && p[1] == 5.0, "{p:?}");
        assert!(n.update(NozzleLag::TAU as f64 + 1.0 / 60.0, [55.0, 5.0])[0] < 55.0);
        assert!((n.update(20.0, [55.0, 5.0])[0] - 55.0).abs() < 0.01);
        assert_eq!(n.update(0.0, [20.0, 20.0]), [20.0, 20.0]);
    }

    #[test]
    fn engine_temperature_heats_with_power_and_cools_with_time() {
        let none = [EngineDamage::default(); 2];
        let mut t = EngineTemps::default();
        // The first update starts at the target: idle.
        assert_eq!(t.update(0.0, 0.6, 0, none), [EngineTemps::IDLE; 2]);
        // Military: one heating time constant covers 63 % of the step.
        let c = t.update(EngineTemps::TAU_HEAT as f64, 1.0, 0, none)[0];
        let want = EngineTemps::IDLE + (EngineTemps::MIL - EngineTemps::IDLE) * (1.0 - (-1.0f32).exp());
        assert!((c - want).abs() < 0.5, "{c} {want}");
        // Settled, then AB 2 is hotter still.
        let mil = t.update(60.0, 1.0, 0, none)[0];
        assert!((mil - EngineTemps::MIL).abs() < 0.1);
        assert!(t.update(80.0, 1.0, 2, none)[0] > mil + 25.0);
        // Back to idle: cooling is slower than heating.
        let one = t.update(80.0 + EngineTemps::TAU_HEAT as f64, 0.6, 0, none)[0];
        assert!(one > EngineTemps::IDLE + 0.6 * (EngineTemps::MIL + 30.0 - EngineTemps::IDLE), "{one}");
        // A fire on the right engine only.
        let fire = [EngineDamage::default(), EngineDamage { fire: true, ..Default::default() }];
        let c = t.update(200.0, 0.6, 0, fire);
        assert!((c[0] - EngineTemps::IDLE).abs() < 0.1 && (c[1] - EngineTemps::FIRE).abs() < 0.1);
        // A restarted flight (time back to 0) starts at the target again: engine off, ambient.
        assert_eq!(t.update(0.0, 0.0, 0, none), [EngineTemps::AMBIENT; 2]);
    }

    #[test]
    fn turn_slip_from_the_state_change() {
        // A coordinated level turn to the right at 3°/s, 200 m/s: the lift tilted with the bank, so the specific
        // force lies along the body's up axis and the ball stays centred.
        let (v, rate) = (200.0_f64, 3.0_f64.to_radians());
        let bank = (v * rate / G as f64).atan();
        let at = |t: f64, bank: f64| {
            let h = rate * t; // heading clockwise from north
            let fwd = Vec3::new(h.sin(), h.cos(), 0.0);
            let level_right = Vec3::new(h.cos(), -h.sin(), 0.0);
            let right = level_right * bank.cos() - Vec3::UP * bank.sin();
            let up = right.cross(fwd);
            (fwd * v, fwd, right, up)
        };
        let mut ts = TurnSlip::default();
        for i in 0..200 {
            let t = i as f64 * 0.02;
            let (vel, f, r, u) = at(t, bank);
            ts.update(t, vel, f, r, u);
        }
        assert!((ts.yaw_rate_dps - 3.0 * bank.cos() as f32).abs() < 0.05, "yaw {}", ts.yaw_rate_dps);
        assert!(ts.lateral_g.abs() < 0.01, "lateral {}", ts.lateral_g);
        assert!((ts.normal_g - 1.0 / bank.cos() as f32).abs() < 0.01, "normal {}", ts.normal_g);
        // The same turn wings level (a flat skid): the push to the right reads on the right wing's axis.
        let mut ts = TurnSlip::default();
        for i in 0..200 {
            let t = i as f64 * 0.02;
            let (vel, f, r, u) = at(t, 0.0);
            ts.update(t, vel, f, r, u);
        }
        let push = (v * rate / G as f64) as f32;
        assert!((ts.lateral_g - push).abs() < 0.01 && (ts.yaw_rate_dps - 3.0).abs() < 0.05, "{ts:?}");
        // A time going back (a new flight) starts again.
        let (vel, f, r, u) = at(0.0, 0.0);
        ts.update(0.0, vel, f, r, u);
        assert_eq!((ts.yaw_rate_dps, ts.lateral_g, ts.normal_g), (0.0, 0.0, 1.0));
    }

    #[test]
    fn cabin_altitude_and_hydraulics() {
        assert_eq!(cabin_altitude_ft(5000.0), 5000.0);
        assert_eq!(cabin_altitude_ft(15_000.0), 8000.0);
        assert_eq!(cabin_altitude_ft(23_000.0), 8000.0);
        // 5 psi over the outside (30,000 ft: 4.36 psi outside, 9.36 in, the ISA's 11,950 ft); FlightGear's F-16 table
        // reads 17,000 ft at 40,000 (13,000 at 30,000: its straight line from 23,000 ft).
        assert!((cabin_altitude_ft(30_000.0) - 11_950.0).abs() < 100.0, "{}", cabin_altitude_ft(30_000.0));
        assert!((cabin_altitude_ft(40_000.0) - 17_000.0).abs() < 800.0, "{}", cabin_altitude_ft(40_000.0));
        assert_eq!(hydraulic_systems(0.9, false), [1.0, 1.0]);
        assert_eq!(hydraulic_systems(0.9, true), [0.0, 1.0]);
        assert_eq!(hydraulic_systems(0.0, false), [0.0, 0.0]);
    }

    #[test]
    fn the_ahrs_drifts_in_dg_and_slaves() {
        let mut a = Ahrs { mode: 1, lat_set: 0.0, ..Ahrs::default() };
        // DG at 31.5° N with the knob at 0: the earth's rate drifts it about 7.9 + 1 deg/h.
        for _ in 0..3_600 {
            a.step(1.0, 90.0, 31.5);
        }
        assert!((a.heading(90.0) - 90.0 - 15.041 * 31.5_f64.to_radians().sin() - 1.0).abs() < 0.01, "{}", a.gyro);
        // Set the latitude: only the gyro's own 1 deg/h; PUSH TO SYNC sets it back.
        a.set("compass_sync", 1);
        a.step(0.1, 90.0, 31.5);
        assert_eq!(a.gyro, 90.0);
        a.set("compass_sync", 0);
        a.set("compass_lat", 32);
        assert_eq!(a.get("compass_lat"), Some(32));
        // SLAVED pulls a 10° error out at 2 deg/min; COMP shows the detector.
        a.set("compass_slave", 2);
        a.gyro = 100.0;
        a.step(60.0, 90.0, 32.0);
        assert!((a.sync_error(90.0) - 8.0).abs() < 0.05, "{}", a.sync_error(90.0));
        a.set("compass_slave", 0);
        assert_eq!(a.heading(91.0), 91.0);
    }
}
