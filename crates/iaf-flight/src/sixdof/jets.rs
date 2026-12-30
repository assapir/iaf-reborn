//! The sim's four jets (and TP-1538's own F-16) for the 6-DoF: mass, inertia, geometry, engines, gear. The
//! aerodynamics are TP-1538's F-16 tables for every jet, on each jet's own wing area, span and chord (as FM-0 does,
//! labelled). Sources and the inferred figures: modern-iaf/docs/flight-model.md §9.9.

use super::aero::{
    Aero, Coeffs, Flow, Surfaces, add_drag, aspect_drag, coefficients, compressibility, force_moment, ground_effect,
    lift_coeff,
};
use super::body::{Airframe, Body};
use super::engine::{
    Engine, EngineSpec, FIG66_IDLE_MAX, FIG66_IDLE_MIL, TSFC_F100, TSFC_LAPSE_MIXED_TURBOFAN, ThrustK,
};
use super::fcs::F16_ALPHA_MAX;
use super::gear::{Anchors, Gear, TYRES, Wheels};
use super::high_alpha::HighAlpha;
use super::limits::{self, Limits};
use super::start::{BAZ_JFS, IPP, JFS, RAAM_JFS, StartSpec};
use crate::Vec3;
use crate::airframe::{EcsSpec, TailStrike};
use crate::atmosphere::air;
use crate::units::{FT, G, LB, LBF};

/// The wave drag's ramp, Mach: from Mach 0.9 to 1.2, the 1998 Real rows' shape (`aero::compressibility`).
pub const WAVE_MACH: (f64, f64) = (0.9, 1.2);

/// The area a drag index is referenced to, m²: the F-16's 300 ft² wing ("a store drag index is also referenced to
/// wing area", F-16.net, modern-iaf/docs/flight-model.md §9.18). On a jet with another wing the same store's ΔCD is
/// the index × 10⁻⁴ × this / its own area.
pub const DI_AREA: f64 = 300.0 * FT * FT;

/// A value by Mach: (Mach, value) in rising Mach, linear between the points and held beyond them (a jet's stores'
/// drag factor, [`Jet::stores_mach`]).
pub type MachTable = &'static [(f64, f64)];

/// [`MachTable`] `p` at `mach`.
pub fn at_mach(p: MachTable, mach: f64) -> f64 {
    let m = mach.clamp(p[0].0, p[p.len() - 1].0);
    let i = p.windows(2).position(|w| m <= w[1].0).unwrap_or(p.len() - 2);
    let (a, b) = (p[i], p[i + 1]);
    a.1 + (b.1 - a.1) * (m - a.0) / (b.0 - a.0)
}

/// A drag added along the flow by Mach and lift coefficient, ΔCD (a jet's own, [`Jet::drag`]): `cd[i × cl.len() + j]`
/// at `mach[i]`, `cl[j]`, both rising; bilinear between the points and held beyond them.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct DragTable {
    pub mach: &'static [f64],
    pub cl: &'static [f64],
    pub cd: &'static [f64],
}

impl DragTable {
    /// ΔCD at `mach` and lift coefficient `cl`.
    pub fn at(&self, mach: f64, cl: f64) -> f64 {
        let ((i, f), (j, g), n) = (segment(self.mach, mach), segment(self.cl, cl), self.cl.len());
        let row = |i: usize| self.cd[i * n + j] * (1.0 - g) + self.cd[i * n + j + 1] * g;
        row(i) * (1.0 - f) + row(i + 1) * f
    }
}

/// The segment of rising `x` that holds `v` (held within them) and the share along it.
fn segment(x: &[f64], v: f64) -> (usize, f64) {
    let v = v.clamp(x[0], x[x.len() - 1]);
    let i = x.windows(2).position(|w| v <= w[1]).unwrap_or(x.len() - 2);
    (i, (v - x[i]) / (x[i + 1] - x[i]))
}

/// A jet's emergency power and hydraulic systems, as the lesson failures (`failures.rs`) read them.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Systems {
    /// Neither below (the F-35I: its IPP, its surfaces on their own electric actuators; the AI-only jets).
    None,
    /// The F-16's EPU and its hydraulic systems A and B.
    F16,
    /// The F-15's emergency generator on the utility hydraulic system, and its PC1, PC2 and utility systems
    /// (`twin.rs`).
    F15,
}

/// One jet.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Jet {
    pub name: &'static str,
    /// At its reference weight (empty + full internal fuel; TP-1538's 20,500 lb for its F-16).
    pub airframe: Airframe,
    pub engine: EngineSpec,
    /// Engines (all alike, turning the same way: inferred).
    pub engines: u32,
    /// Its emergency power and hydraulic systems, for the lesson failures that need them
    /// (`failures::Failure::allowed`).
    pub systems: Systems,
    pub gear: Gear,
    /// Nose-wheel steering limit, deg.
    pub nws_deg: f64,
    /// Internal fuel at the reference weight, lb.
    pub fuel_lb: f64,
    /// The jet's tanks and their feed rules ([`super::fuel::TankSet`]).
    pub tank_set: super::fuel::TankSet,
    /// Conformal fuel tanks as an option of its load ([`Jet::with_cft`]); None: none, or always on it (the Ra'am's, in
    /// its own weight, fuel and drag).
    pub cft: Option<&'static Cft>,
    /// The optional conformal tanks are on.
    pub cft_on: bool,
    /// The F-15E's systems the F-15C lacks (TO 1F-15A-1): the asymmetric thrust departure prevention system
    /// (`twin.rs`), and the autopilot's coupled steering and radar altitude modes ([`super::SixDof::f15_ap`]).
    pub f15e_systems: bool,
    /// An engine in the secondary mode (a twin's: `twin.rs`; the F-16s': `SixDof::engine_sec`): its thrust, a share of
    /// the primary mode's military; 1: no secondary mode.
    pub sec_thrust: f64,
    /// The secondary mode's more idle thrust with the gear handle down or on the wheels, × the normal idle: its nozzle
    /// stays closed where the primary mode opens it ([`Engine::sec_idle`]; "about twice the normal" for the F-16s,
    /// T.O. GR1F-16CJ-1 p. 1-42; a twin's each engine on its own, [`Split::idle_add`]).
    pub sec_idle: f64,
    /// The wave drag (w, k) of `aero::compressibility`: ΔCD `w` at Mach 1.2, × (M / 1.2)^k above. Fit to public
    /// performance, not a sourced table (2026-11-03, `fit_wave_drag` in tests/sixdof.rs): each jet's level top speed
    /// at its reference weight meets its published figures (modern-iaf/docs/flight-model.md §9.15).
    pub wave_drag: (f64, f64),
    /// The drag added to TP-1538's along the flow by Mach and lift coefficient ([`DragTable`]), in place of the wave
    /// drag (0 there): a jet's own drag rise and drag due to lift fit to its flight manual's charts. None: the
    /// wave drag (every jet but the F-15s; modern-iaf/docs/flight-model.md §9.24, §9.27).
    pub drag: Option<&'static DragTable>,
    /// A store's drag by Mach: the factor on its drag index's ΔCD ([`MachTable`], 1 at Mach 0.8, where a drag index
    /// is its ΔCD); None: the index's ΔCD at every Mach (§9.18).
    pub stores_mach: Option<MachTable>,
    /// Maximum and minimum load factor, g (the REAL rows: the F-16's +9 / −3, the F-15E's +8.1 / −2).
    pub g_limits: (f64, f64),
    /// The roll the control system commands: the production F-16's (`data_set::F16_ROLL`, reborn's Real F-16 rows
    /// read it too); None: TP-1538's control system A (figure 64).
    pub roll: Option<crate::data_set::Roll>,
    /// The trailing-edge flaps' droop with the gear handle down, deg ([`tef_schedule`]): the F-16's 20° (T.O.
    /// GR1F-16CJ-1); the F-35I's the same (inferred); the Ra'am's 30°, on its flap switch ([`Jet::flap_switch`]).
    pub tef_deg: f64,
    /// The flaps follow the pilot's flap switch, not the gear handle: down while the switch is down and the calibrated
    /// airspeed is under the first figure, kt; once blown up they come back below the second (the F-15E's 250 / 240
    /// kt, TO 1F-15E-1). None: [`tef_schedule`] with the gear handle, the switch the F-16s' ALT FLAPS.
    pub flap_switch: Option<(f64, f64)>,
    /// The autopilot's flare pulls to at most this pitch, deg; None: the shared ceiling under the 15° tail strike
    /// (`autopilot::FLARE_PITCH_MAX`). The Ra'am's 13°: the F-15E's attitude for aerodynamic braking after the touch
    /// ("nose to approximately 13° pitch attitude"; "Raising the nose too high in the flare will cause ballooning, and
    /// possibly a hard landing", TO 1F-15E-1, landing). Its on-speed final flies at about 8° of pitch, and the pull to
    /// 14.5° from there ballooned it at full fuel and dropped it onto the runway at 3.6 m/s (inferred from the TO
    /// as the flare's ceiling; modern-iaf/docs/flight-model.md §9.24).
    pub flare_pitch: Option<f64>,
    /// The overhead where the shared one does not settle the jet on its final: the least downwind spacing, m (else
    /// `autopilot::OVERHEAD`'s 1 NM), and the height above the glide path, m, past which the final dives no steeper.
    pub overhead: Option<(f32, f32)>,
    /// The ground start's sequence ([`super::start`]).
    pub start: StartSpec,
    /// The speed brake's openings ([`SpeedBrake`]).
    pub speed_brake: SpeedBrake,
    /// The angle of attack the control system's limiter holds at 1 g, deg: the F-16's 25.2° (T.O. 1F-16A-1 figure
    /// 1-44, TP-1538's limiter, [`super::fcs::F16_ALPHA_MAX`]); the F-35I's 50° (`data_set::F35I`).
    pub alpha_max: f64,
    /// The final approach's α, deg, the autopilot's landing flies (`autopilot::REAL_FINAL`'s 13°: the F-16 manual's,
    /// the F-35's too; the MiG-29's 10°, [`MIG29_FINAL_ALPHA`]).
    pub final_alpha: f64,
    /// A pitching moment added at high α (`data_set::F35I`'s, the F-35I only).
    pub nose_down: Option<crate::data_set::HighAlphaCm>,
    /// The airframe's, the gear's, the tyres' and the brakes' limits ([`super::limits`]).
    pub limits: Limits,
    /// The tables' induced drag re-referenced to this jet's aspect ratio ([`aspect_drag`]): the G550's long wing;
    /// false: the tables' own F-16 wing (the fighters, aspect ratio 2.7 to 3.4: inferred near enough).
    pub high_aspect: bool,
    /// Where the tail meets the runway (the airframe definition's `tail_strike`, `SixDof::check_ground`); None: the
    /// touchdown's pitch limit only (the AI-only jets and the Ra'am: no figure).
    pub tail_strike: Option<TailStrike>,
    /// The cabin's air and the oxygen (the airframe definition's `ecs`, [`super::ecs`]); None: none (the AI-only jets).
    pub ecs: Option<&'static EcsSpec>,
    /// The handling at high angle of attack (the airframe definition's `high_alpha`, [`super::high_alpha`]); None: the
    /// control system's limiter and departure prevention.
    pub high_alpha: Option<&'static HighAlpha>,
    /// The F-15s' own emergencies (the airframe definition's `emergencies`, [`super::emergencies`]); None: none.
    pub emergencies: Option<&'static super::emergencies::Spec>,
    /// Its engines' compressor stalls (`engine_stall`) and its brakes' heat (`brake_heat`); None: none (the AI-only
    /// jets).
    pub engine_stall: Option<&'static super::emergencies::Stall>,
    pub brake_heat: Option<&'static limits::BrakeHeat>,
    /// The limits its load adds ([`limits::Carriage`]).
    pub carriage: Option<&'static limits::Carriage>,
    /// A twin's engines' thrust lines this far either side of the centreline, m: their thrust difference yaws the jet
    /// ([`Jet::forces_split`]). The Ra'am's 0.71 m: its drawn model's nozzles (FlightGear's F-15 fitted to the true
    /// 19.43 m length, EngineL / EngineR at −0.68 / +0.74 m; inferred, the TO's drawings carry no figure). 0: a
    /// single engine, and the AI twins, whose engines never run apart.
    pub engine_y: f64,
}

/// A jet's optional pair of conformal fuel tanks: what they change on it.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cft {
    /// Both, empty, with their missile launchers, lb.
    pub empty_lb: f64,
    /// The fuel in both, lb.
    pub fuel_lb: f64,
    /// Their ΔCD on the jet's wing by Mach.
    pub drag: MachTable,
    /// The jet's load factors and limits with them on.
    pub g_limits: (f64, f64),
    pub limits: Limits,
}

/// The airframe definition `id`'s tail strike (`shared/extra/planes/<id>/airframe.json`).
fn tail_strike(id: &str) -> Option<TailStrike> {
    crate::airframe::get(id)?.tail_strike
}

/// The airframe definition `id`'s cabin air and oxygen.
fn ecs(id: &str) -> Option<&'static EcsSpec> {
    crate::airframe::get(id)?.ecs.as_ref()
}

/// The airframe definition `id`'s emergencies.
fn emergencies(id: &str) -> Option<&'static super::emergencies::Spec> {
    crate::airframe::get(id)?.emergencies.as_ref()
}

/// The airframe definition `id`'s engine stalls.
fn engine_stall(id: &str) -> Option<&'static super::emergencies::Stall> {
    crate::airframe::get(id)?.engine_stall.as_ref()
}

/// The airframe definition `id`'s brake heat.
fn brake_heat(id: &str) -> Option<&'static limits::BrakeHeat> {
    crate::airframe::get(id)?.brake_heat.as_ref()
}

/// The airframe definition `id`'s limits by its load.
fn carriage(id: &str) -> Option<&'static limits::Carriage> {
    crate::airframe::get(id)?.carriage.as_ref()
}

/// The airframe definition `id`'s handling at high angle of attack.
fn high_alpha(id: &str) -> Option<&'static HighAlpha> {
    crate::airframe::get(id)?.high_alpha.as_ref()
}

/// A jet's speed brake: its opening in flight and with the main gear down and locked, deg of the F-16's split
/// panels (the drag is `aero::SB_CD` × opening / 60°).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SpeedBrake {
    pub max_deg: f64,
    pub gear_down_deg: f64,
}

/// The F-16's: 60°, limited to 43° with the right main gear down and locked "to prevent the lower surfaces from
/// striking the runway during landing" (T.O. 1F-16A-1 p. 1-118; the override switch and the full opening after the
/// nose strut compresses are not modelled: the brake key is the wheel brakes on the ground).
pub const F16_SPEED_BRAKE: SpeedBrake = SpeedBrake { max_deg: 60.0, gear_down_deg: 43.0 };

/// The F-35's: no dedicated surface, "an all-around deflection of various control surfaces" (Air & Space Forces,
/// 2007); its drag is the F-16's at 60° and nothing reaches the runway, so no gear-down limit (both inferred).
pub const F35_SPEED_BRAKE: SpeedBrake = SpeedBrake { max_deg: 60.0, gear_down_deg: 60.0 };

impl SpeedBrake {
    /// The commanded opening, deg: closed unless `out`; with the main gear down and locked, the gear-down limit.
    pub fn command(&self, out: bool, gear_locked_down: bool) -> f64 {
        if !out {
            0.0
        } else if gear_locked_down {
            self.gear_down_deg
        } else {
            self.max_deg
        }
    }
}

/// TP-1538's F-16 (Table I) scaled to `weight_lb`, span `span_ft`, area `area_ft2`: the inertia × the mass ratio
/// × (span / 30 ft)², the chord = 1.132 × area / span (the F-16's ratio of chord to mean geometric chord). All
/// inferred for any jet but TP-1538's.
fn scaled(weight_lb: f64, span_ft: f64, area_ft2: f64) -> Airframe {
    let t = Airframe::TP1538;
    let k = weight_lb * LB / t.mass * (span_ft / 30.0).powi(2);
    Airframe {
        mass: weight_lb * LB,
        ix: t.ix * k,
        iy: t.iy * k,
        iz: t.iz * k,
        ixz: t.ixz * k,
        s: area_ft2 * FT * FT,
        b: span_ft * FT,
        cbar: 11.32 / 10.0 * area_ft2 / span_ft * FT,
        ..t
    }
}

/// The struts' linear sag (m) at the reference weight: the stiffness of an oleo-pneumatic strut at its static point.
/// The strut is an air spring; serviced to the common rule of thumb, its gas compresses 4:1 from fully extended to
/// static[^avweb], so its gas column at static is a third of its 0.15 m static compression (inferred, no public F-16
/// strut data), and its stiffness there n·F / column with the polytropic n = 1.1 (inferred): the same load sags
/// 0.15 / 3.3 = 0.045 m on a linear spring. (Until 2026-11-16 a linear 0.15 m: the struts let a full-pedal ground
/// turn at 40–140 kt roll the F-16 over on its outer main wheel, the body leaning out ~7° before it went.)
/// [^avweb]: M. Busch, "The Savvy Aviator #31: Know Your Oleo", AVweb: "a widely-used rule-of-thumb is that the
/// compression ratio of a main-gear oleo strut should be about 4:1 between the fully-extended and static (taxi)
/// position, and about 3:1 between the static and fully-compressed position".
pub const STRUT_SAG: f64 = 0.15 / (3.0 * 1.1);

/// Gear from the public wheelbase and track (ft) and the inferred c.g. height (m); 12 % of the weight on the nose
/// wheel and [`STRUT_SAG`] at `weight_lb` (inferred).
fn gear(wheelbase_ft: f64, track_ft: f64, height_m: f64, weight_lb: f64) -> Gear {
    Gear::tricycle(wheelbase_ft * FT, track_ft * FT, height_m, 0.12, weight_lb * LB * G, STRUT_SAG)
}

/// The F100-PW-229 (F-16I Sufa, F-15I Ra'am): 17,800 / 29,160 lbf (Pratt & Whitney); idle → military 3.0 s, the
/// -220's (NASA TM-4320; inferred for the -229, as `shared/extra/planes/f15i/airframe.json`).
pub fn f100_229() -> EngineSpec {
    EngineSpec::rated("F100-PW-229", 17_800.0, 29_160.0, 3.0, TSFC_F100)
}

/// The F110-GE-100 (F-16D Barak): 29,000 lbf with afterburner, military 0.59 of it (docs/real-aircraft.md §2, as
/// FM-0); idle → military 3.0 s (the F100's; `spool::ENGINES` type 100, inferred); TSFC 0.64 / 2.05: the F-16 REAL
/// row's fuel flows over these ratings.
pub fn f110_100() -> EngineSpec {
    EngineSpec::rated("F110-GE-100", 0.59 * 29_000.0, 29_000.0, 3.0, (0.64, 2.05))
}

/// The F135-PW-100 (F-35I Adir): 28,000 / 43,000 lbf (`data_set.rs` F-35I row, docs/f35i.md §2); flight idle →
/// maximum about 6 s (Pratt & Whitney, docs/flight-model.md §10.2), figure 66's shape stretched to it; TSFC 0.79 /
/// 2.0: the F-35I REAL row's fuel flows over these ratings.
pub fn f135() -> EngineSpec {
    EngineSpec::rated("F135-PW-100", 28_000.0, 43_000.0, 6.0 * FIG66_IDLE_MIL / FIG66_IDLE_MAX, (0.79, 2.0))
}

/// The Klimov RD-33 (MiG-29 9.12, two): 49.4 kN dry, 81.3 kN with afterburner each (Wikipedia, "Mikoyan MiG-29";
/// its RD-33 page gives 50.0 / 81.6); specific fuel consumption 75 kg/(kN·h) dry, 188.1 with afterburner (Wikipedia,
/// "Klimov RD-33"); idle → military 3.0 s, the F100's (inferred, open); the lapse with Mach and altitude is TP-1538's
/// F100 table's shape (inferred, modern-iaf/docs/research/enemies.md §4.2).
pub fn rd33() -> EngineSpec {
    // kg/(kN·h) → lb/(lbf·h): × LBF / 1000 / LB.
    let tsfc = |kg_kn_h: f64| kg_kn_h * LBF / 1000.0 / LB;
    EngineSpec::rated("RD-33", 49_400.0 / LBF, 81_300.0 / LBF, 3.0, (tsfc(75.0), tsfc(188.1)))
}

/// The MiG-29 9.12's α limit, deg: inside the 24–28° the limiter is set to by variant (second-hand: forum posts
/// quoting MiG-29 manuals; modern-iaf/docs/research/enemies.md §4.2), 26° where the same posts give its lift
/// coefficient of 1.5 (inferred; open until a manual gives the figure).
pub const MIG29_ALPHA_MAX: f64 = 26.0;

/// The MiG-29's final approach α, deg: the flare "begins at α 10 and ends at α 12", 280 → 260 km/h (second-hand: a
/// DCS forum post quoting the MiG-29's manuals, as a web search quoted it; modern-iaf/docs/flight-model.md §9.21). At the F-16's 13° the flare
/// carried it past the 15° tail strike (`aircraft::landing_limits`).
pub const MIG29_FINAL_ALPHA: f64 = 10.0;

/// The MiG-29A (9.12), the first enemy fighter (modern-iaf/docs/ai-plan.md K2, flight-model.md §9.21): TP-1538's
/// tables on its wing, 38 m² and 11.36 m; empty 11,000 kg + 3,500 kg internal fuel (Wikipedia); two RD-33s; +9 g
/// (Wikipedia), −3 g the F-16's (inferred); the α limit [`MIG29_ALPHA_MAX`]; TP-1538's roll (control system A: no
/// public MiG-29 roll rate, open); the gear from the model's hinges (`shared/extra/models/mig29/mig29.glb`, FlightGear's
/// `MiG-29.xml`: wheelbase 4.25 m, track 2.65 m, the wheels 1.61 m below its origin; inferred, no public figure); the
/// F-16's speed brake, nose-wheel steering and start sequence (inferred). The wave drag is fit to Mach 2.3 at
/// 40,000 ft and 1,500 km/h at sea level (Wikipedia; `fit_wave_drag`).
pub fn mig29a() -> Jet {
    let (empty_lb, fuel_lb) = (11_000.0 / LB, 3_500.0 / LB);
    let weight_lb = empty_lb + fuel_lb;
    let (area_ft2, span_ft) = (38.0 / (FT * FT), 11.36 / FT);
    Jet {
        name: "MiG-29A",
        airframe: scaled(weight_lb, span_ft, area_ft2),
        engine: rd33(),
        engines: 2,
        gear: gear(4.25 / FT, 2.65 / FT, 1.61, weight_lb),
        nws_deg: 32.0,
        fuel_lb,
        tank_set: super::fuel::TankSet::F16,
        cft: None,
        cft_on: false,
        f15e_systems: false,
        sec_thrust: 1.0,
        sec_idle: 0.0,
        // Fit: Mach 1.225 (1,500 km/h) at sea level, 2.3 at 40,000 ft (`fit_wave_drag`, 2026-11-22).
        wave_drag: (0.0434, -0.427),
        drag: None,
        stores_mach: None,
        g_limits: (9.0, -3.0),
        roll: None,
        tef_deg: 20.0,
        flap_switch: None,
        flare_pitch: None,
        overhead: None,
        start: JFS,
        systems: Systems::None,
        speed_brake: F16_SPEED_BRAKE,
        alpha_max: MIG29_ALPHA_MAX,
        final_alpha: MIG29_FINAL_ALPHA,
        nose_down: None,
        limits: limits::MIG29,
        high_aspect: false,
        tail_strike: None,
        ecs: None,
        high_alpha: None,
        emergencies: None,
        engine_stall: None,
        brake_heat: None,
        carriage: None,
        engine_y: 0.0,
    }
}

/// The Ivchenko-Progress AI-222-25 (the Yak-130, two): 24.52 kN at take-off, no afterburner (Wikipedia, "Yakovlev
/// Yak-130"; its own page gives 24.7 kN), so its maximum is its military; specific fuel consumption 0.66 kg/(kgf·h),
/// the same in lb/(lbf·h) (Wikipedia, "Ivchenko-Progress AI-222"); idle → military 3.0 s, the F100's (inferred,
/// open); the lapse with Mach and altitude TP-1538's F100 table's shape (inferred: no public AI-222 table), × the fit
/// [`YAK130_THRUST_FIT`]. modern-iaf/docs/flight-model.md §9.23.
pub fn ai222() -> EngineSpec {
    let lbf = 24_520.0 / LBF * YAK130_THRUST_FIT;
    EngineSpec::rated("AI-222-25", lbf, lbf, 3.0, (0.66, 0.66))
}

/// The AI-222-25's fit: on the F100's lapse and the F-16's drag the Yak-130 at its full rating climbed at 117 m/s at
/// sea level and 300 kt against its published 65 m/s; × 0.7 gives 71 m/s (0.6: 57, 0.8: 86; `fit_yak130`,
/// 2026-12-10), as the G550's [`BR710_FIT`]. Its static thrust is then 70 % of its rating (inferred: the lapse and the
/// trainer's drag are not public).
pub const YAK130_THRUST_FIT: f64 = 0.7;

/// The Yak-130's α limit, deg: 35°, where a prototype flew in stabilised flight (it reached 41°; Flight International,
/// 10 February 1999); as the control system's limit inferred (modern-iaf/docs/flight-model.md §9.23).
pub const YAK130_ALPHA_MAX: f64 = 35.0;

/// The Yak-130 (Iran's, an enemy jet: modern-iaf/docs/campaign-plan.md §3; flight-model.md §9.23): TP-1538's tables
/// on its wing, 23.52 m² and 9.84 m (aspect ratio 4.1, so their induced drag re-referenced: [`Jet::high_aspect`]);
/// empty 4,600 kg + 1,700 kg internal fuel; two AI-222-25s ([`ai222`]); +8 / −3 g (all Wikipedia); the α limit
/// [`YAK130_ALPHA_MAX`]; TP-1538's roll (control system A: no public roll rate, open). Drawn with the MiG-29's model
/// until its own (the sim's own plane `yak130`), so the gear is that model's, as [`mig29a`]'s, and its final approach
/// α the MiG-29's 10° (inferred: no public figure; the gear's tail clearance is the drawn model's). The F-16's speed
/// brake, nose-wheel steering and start sequence (inferred). The wave drag is fit to its Mach 0.93 at 20,000 ft
/// (Wikipedia's 572 kt true, the Mach 0.93 at about that height: inferred; `fit_yak130`).
pub fn yak130() -> Jet {
    let (empty_lb, fuel_lb) = (4_600.0 / LB, 1_700.0 / LB);
    let weight_lb = empty_lb + fuel_lb;
    let (area_ft2, span_ft) = (23.52 / (FT * FT), 9.84 / FT);
    Jet {
        name: "Yak-130",
        airframe: scaled(weight_lb, span_ft, area_ft2),
        engine: ai222(),
        engines: 2,
        gear: gear(4.25 / FT, 2.65 / FT, 1.61, weight_lb),
        nws_deg: 32.0,
        fuel_lb,
        tank_set: super::fuel::TankSet::F16,
        cft: None,
        cft_on: false,
        f15e_systems: false,
        sec_thrust: 1.0,
        sec_idle: 0.0,
        // Fit: Mach 0.93 at 20,000 ft on its fitted thrust (`fit_yak130`, 2026-12-10); it never reaches Mach 1.2: no k.
        wave_drag: (YAK130_WAVE_DRAG, 0.0),
        drag: None,
        stores_mach: None,
        g_limits: (8.0, -3.0),
        roll: None,
        tef_deg: 20.0,
        flap_switch: None,
        flare_pitch: None,
        overhead: None,
        start: JFS,
        systems: Systems::None,
        speed_brake: F16_SPEED_BRAKE,
        alpha_max: YAK130_ALPHA_MAX,
        final_alpha: MIG29_FINAL_ALPHA,
        nose_down: None,
        limits: limits::YAK130,
        high_aspect: true,
        tail_strike: None,
        ecs: None,
        high_alpha: None,
        emergencies: None,
        engine_stall: None,
        brake_heat: None,
        carriage: None,
        engine_y: 0.0,
    }
}

/// The Yak-130's wave drag ΔCD at Mach 1.2 (`fit_yak130` in tests/sixdof.rs, 2026-12-10): 0.013 at its Mach 0.93.
/// Without it the F-16's drag took it level to Mach 1.2 at 20,000 ft, so the ramp from Mach 0.9 stands in for the
/// trainer's drag rise (inferred).
pub const YAK130_WAVE_DRAG: f64 = 0.1349;

/// The Rolls-Royce BR710 C4-11 (the G550, two): 15,385 lbf at take-off (Wikipedia, "Gulfstream G550"), on TP-1538's
/// F100 table's lapse with Mach and altitude (no public BR710 table), × [`BR710_FIT`]; no afterburner, so its maximum
/// is its military; TSFC 0.6414 lb/(lbf·h) (second-hand: the G550 model of lissys.uk's Piano-X; no published BR710
/// figure was found); idle → military 5 s (inferred: a high-bypass fan spools slower than the F100).
/// modern-iaf/docs/flight-model.md §9.22.
pub fn br710() -> EngineSpec {
    let lbf = 15_385.0 * BR710_FIT;
    EngineSpec::rated("BR710 C4-11", lbf, lbf, 5.0, (0.6414, 0.6414))
}

/// The BR710's fit: the F100's lapse keeps a low-bypass engine's thrust high up, a high-bypass fan's falls faster
/// (inferred); at the full rating the G550 climbed at 12 m/s at 41,000 ft and topped out above 64,000 ft. × 0.65 meets
/// its published 51,000 ft ceiling at a mission weight (`the_g550_meets_its_published_figures` in tests/sixdof.rs,
/// 2026-11-25; 0.60 gave 48,000 ft, 0.70 55,000 ft). Its sea-level thrust is then low, which no flight of it uses:
/// it is placed in the air.
pub const BR710_FIT: f64 = 0.65;

/// The G550's operating weight, lb: Wikipedia's "gross weight" 54,500 (the empty 48,300 with crew and the operating
/// items); the CAEW's mission system is open (no public figure): taken inside it (inferred).
pub const G550_OPERATING_LB: f64 = 54_500.0;
/// Its fuel at the reference weight, lb: the 91,000 lb maximum take-off less [`G550_OPERATING_LB`] (36,500 of the
/// 41,300 lb capacity; Wikipedia).
pub const G550_FUEL_LB: f64 = 91_000.0 - G550_OPERATING_LB;

/// The Gulfstream G550 (the IAF's Eitam, an AI aircraft: docs/ai.md §24.3; modern-iaf/docs/flight-model.md §9.22):
/// TP-1538's tables on its wing, 1,137 ft² (second-hand: lissys.uk's G550 geometry) and 93.5 ft (aspect ratio 7.69)
/// (Wikipedia), their induced drag re-referenced to that wing ([`Jet::high_aspect`]); 91,000 lb at its reference
/// weight; two BR710s ([`br710`]); +2.5 / −1 g, a transport category jet's limit load factors (14 CFR 25.337 for its
/// weight); Mmo 0.885 (Wikipedia) and 340 KCAS ([`limits::G550`]); an α limit of 14° (inferred, a swept transport
/// wing's stall). The gear (wheelbase 45 ft, track 14 ft, the c.g. 2.4 m up: inferred; it is placed in the air only),
/// the start sequence, the speed brake (its spoilers) and nose-wheel steering the F-16's (inferred). The wave drag
/// is fit to its cruise Mach at 41,000 ft (`fit_g550_cruise` in tests/sixdof.rs).
pub fn g550() -> Jet {
    let weight_lb = G550_OPERATING_LB + G550_FUEL_LB;
    Jet {
        name: "G550",
        airframe: scaled(weight_lb, 93.5, 1137.0),
        engine: br710(),
        engines: 2,
        gear: gear(45.0, 14.0, 2.4, weight_lb),
        nws_deg: 32.0,
        fuel_lb: G550_FUEL_LB,
        tank_set: super::fuel::TankSet::F16,
        cft: None,
        cft_on: false,
        f15e_systems: false,
        sec_thrust: 1.0,
        sec_idle: 0.0,
        wave_drag: (0.05, 0.0),
        drag: None,
        stores_mach: None,
        g_limits: (2.5, -1.0),
        roll: None,
        tef_deg: 20.0,
        flap_switch: None,
        flare_pitch: None,
        overhead: None,
        start: JFS,
        systems: Systems::None,
        speed_brake: F16_SPEED_BRAKE,
        alpha_max: 14.0,
        final_alpha: 8.0,
        nose_down: None,
        limits: limits::G550,
        high_aspect: true,
        tail_strike: None,
        ecs: None,
        high_alpha: None,
        emergencies: None,
        engine_stall: None,
        brake_heat: None,
        carriage: None,
        engine_y: 0.0,
    }
}

/// TP-1538's F-16A as simulated: Table I, its own engine (Table VI, figure 66).
pub fn tp1538() -> Jet {
    Jet {
        name: "F-16 (TP-1538)",
        airframe: Airframe::TP1538,
        engine: EngineSpec::tp1538(),
        engines: 1,
        gear: gear(13.2, 7.75, 1.75, 20_500.0),
        nws_deg: 32.0,
        fuel_lb: 5_800.0,
        tank_set: super::fuel::TankSet::F16,
        cft: None,
        cft_on: false,
        f15e_systems: false,
        sec_thrust: 1.0,
        sec_idle: 0.0,
        // The Barak's fit (inferred: the same airframe).
        wave_drag: (0.0509, 0.195),
        drag: None,
        stores_mach: None,
        g_limits: (9.0, -3.0),
        roll: None,
        tef_deg: 20.0,
        flap_switch: None,
        flare_pitch: None,
        overhead: None,
        start: JFS,
        systems: Systems::F16,
        speed_brake: F16_SPEED_BRAKE,
        alpha_max: F16_ALPHA_MAX,
        final_alpha: crate::autopilot::REAL_FINAL.0 as f64,
        nose_down: None,
        limits: limits::F16,
        high_aspect: false,
        tail_strike: tail_strike("f16"),
        ecs: ecs("f16"),
        high_alpha: None,
        emergencies: None,
        engine_stall: engine_stall("f16"),
        brake_heat: brake_heat("f16"),
        carriage: None,
        engine_y: 0.0,
    }
}

/// The F-15's mean aerodynamic chord, in: 191.33 (second-hand: the F-15 A–D's %MAC formula, (x − 408.1) × 100 /
/// 191.33, as the FlightGear F-15's JSBSim model quotes it from its USAF sources; modern-iaf/docs/flight-model.md §9.24).
pub const F15_MAC_IN: f64 = 191.33;
const IN: f64 = FT / 12.0;

/// The Ra'am's lift factor on TP-1538's normal force ([`Aero::Tp1538`]): fit so the 1 g stall speed at 59,665 lb,
/// power off, flaps up, is the F-15E's 155 KCAS (TO 1F-15E-1 fig. A1-6; `raam_flies_the_f15e_figures`).
pub const RAAM_LIFT_K: f64 = 0.765;

/// The Ra'am's installed share of its engines' ratings (military and idle, maximum): the 2026-12-15 fit's military
/// share and the maximum's of the fit before the tables, held by `fit_raam` (the TO's figures leave them free: they
/// trade with [`RAAM_TSFC_ALT`] and [`RAAM_THRUST`]). They started from TP-1538's own share, Table VI's installed
/// thrust carried to Mach 0 (12,750 / 20,140 lbf) over the F100-PW-200's ratings (14,690 / 23,930 lbf): 0.868 / 0.842
/// (modern-iaf/docs/flight-model.md §9.24). The fuel flow follows the uninstalled thrust, so the military share also sets the cruise
/// fuel flow at a given drag. The other jets fly their ratings as Table VI's sea-level values.
pub const RAAM_INSTALL: (f64, f64) = (0.913, 0.893);

/// The Ra'am's drag added to TP-1538's along the flow, ΔCD by Mach (rows) and lift coefficient (columns) ([`DragTable`]):
/// its CFTs, its bigger airframe, its own drag rise and its drag due to lift, fit with [`RAAM_THRUST`] to TO 1F-15E-1's
/// appendix A (`fit_raam`; modern-iaf/docs/flight-model.md §9.24). Above Mach 1.6, where no chart reaches, the 1.6
/// row × (M / 1.6)^−0.78 (inferred: the supersonic fall of the earlier fit's wave drag).
pub const RAAM_DRAG: DragTable = DragTable {
    mach: &[0.45, 0.55, 0.65, 0.75, 0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.2, 1.3, 1.45, 1.6, 2.0, 2.5],
    cl: &[0.0, 0.15, 0.3, 0.45, 0.55, 0.65, 0.75],
    #[rustfmt::skip]
    cd: &[
        0.00747, 0.00747, 0.00747, 0.00747, 0.00747, 0.00747, 0.00747,
        0.00746, 0.00750, 0.00837, 0.00821, 0.00804, 0.02049, 0.03067,
        0.00845, 0.00839, 0.00832, 0.00804, 0.00791, 0.02189, 0.03083,
        0.00841, 0.00836, 0.00825, 0.00796, 0.01203, 0.02182, 0.03077,
        0.00835, 0.00828, 0.00879, 0.00858, 0.01533, 0.02371, 0.03348,
        0.00891, 0.00975, 0.01200, 0.01151, 0.01744, 0.02857, 0.04137,
        0.01117, 0.01116, 0.01398, 0.01695, 0.02503, 0.03927, 0.05538,
        0.01490, 0.01482, 0.02121, 0.02885, 0.03839, 0.05404, 0.07269,
        0.02625, 0.02618, 0.03802, 0.04484, 0.05276, 0.06681, 0.08687,
        0.02642, 0.03677, 0.04397, 0.05039, 0.05901, 0.07165, 0.08685,
        0.02637, 0.03676, 0.04405, 0.05077, 0.05966, 0.07190, 0.08679,
        0.03614, 0.04055, 0.04418, 0.05091, 0.05980, 0.07200, 0.08674,
        0.04254, 0.04657, 0.04791, 0.04916, 0.05201, 0.05614, 0.06092,
        0.03627, 0.03626, 0.03946, 0.03952, 0.03952, 0.03958, 0.03975,
        0.03694, 0.03693, 0.04136, 0.04135, 0.04133, 0.04131, 0.04126,
        0.03104, 0.03103, 0.03475, 0.03474, 0.03473, 0.03471, 0.03467,
        0.02608, 0.02608, 0.02920, 0.02919, 0.02918, 0.02917, 0.02913,
    ],
};

/// The Ra'am's engines' own thrust: factors on Table VI's military and maximum cells, Mach 0.2…1.0 by 0…50,000 ft
/// ([`EngineSpec::thrust_k`]), fit with [`RAAM_DRAG`] to TO 1F-15E-1's appendix A (`fit_raam`; modern-iaf/docs/
/// flight-model.md §9.24).
pub const RAAM_THRUST: ThrustK = ThrustK {
    mil: [
        [1.000, 0.952, 0.890, 0.818, 0.747, 0.675],
        [0.998, 0.944, 0.913, 0.888, 0.848, 0.806],
        [0.943, 0.923, 0.932, 0.965, 0.951, 0.939],
        [0.870, 0.900, 0.943, 1.037, 1.060, 1.078],
        [0.793, 0.883, 0.977, 1.066, 1.170, 1.227],
    ],
    max: [
        [1.000, 1.048, 1.075, 1.078, 1.066, 1.049],
        [1.000, 1.039, 1.049, 1.045, 1.038, 1.031],
        [1.000, 1.019, 1.013, 1.009, 1.011, 1.014],
        [1.000, 0.968, 0.960, 0.970, 0.987, 0.998],
        [1.000, 0.897, 0.897, 0.935, 0.964, 0.981],
    ],
};

/// The Ra'am's stores' drag with Mach ([`Jet::stores_mach`]): the drag per index of TO 1F-15E-1 fig. A5-28's drag
/// index columns, over its value at Mach 0.8, fit with [`RAAM_DRAG`] (`fit_raam`; modern-iaf/docs/flight-model.md
/// §9.24).
pub const RAAM_STORES: MachTable = &[(0.55, 0.650), (0.7, 0.815), (0.8, 1.000), (0.9, 1.128), (1.0, 1.784)];

/// The Ra'am's TSFC × these at 0, 10,000 … 50,000 ft ([`EngineSpec::tsfc_alt`]): fit with [`RAAM_DRAG`] to TO 1F-15E-1's
/// appendix A (`fit_raam`; modern-iaf/docs/flight-model.md §9.24).
pub const RAAM_TSFC_ALT: [f64; 6] = [1.000, 0.912, 0.877, 0.950, 0.898, 0.849];

/// The Ra'am's final approach α, deg: the α at which the model flies fig. B8-1's sample, 174.1 kt at 50,000 lb with
/// the flaps 30° down (TO 1F-15E-1; `raam_flies_the_f15e_figures`), so its on-speed AOA (20 to 22 units) gives the TO's approach
/// speed. The TO gives the AOA only in units, with no conversion to degrees (open; modern-iaf/docs/flight-model.md
/// §9.24).
pub const RAAM_FINAL_ALPHA: f64 = 10.83;

/// The Baz's drag added to TP-1538's, as [`RAAM_DRAG`], without conformal tanks: fit to TO 1F-15A-1's appendix A
/// (`fit_baz`; modern-iaf/docs/flight-model.md §9.27).
pub const BAZ_DRAG: DragTable = DragTable {
    mach: &[0.45, 0.55, 0.65, 0.75, 0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.2, 1.3, 1.45, 1.6, 1.8, 2.0, 2.2, 2.5],
    cl: &[0.0, 0.15, 0.3, 0.45, 0.6, 0.8, 1.1],
    #[rustfmt::skip]
    cd: &[
        0.00142, 0.00355, 0.00254, 0.00287, 0.01058, 0.04894, 0.07515,
        0.00119, 0.00556, 0.00497, 0.00178, 0.00618, 0.04007, 0.06490,
        -0.00016, 0.00535, 0.00525, 0.00283, 0.00596, 0.03738, 0.05778,
        -0.00160, 0.00527, 0.00671, 0.00575, 0.01028, 0.03555, 0.05295,
        -0.00171, 0.00518, 0.00863, 0.00747, 0.01599, 0.03605, 0.04774,
        -0.00131, 0.00572, 0.00938, 0.00876, 0.01824, 0.03522, 0.04553,
        -0.00089, 0.00631, 0.01355, 0.01254, 0.01943, 0.03827, 0.05073,
        0.00204, 0.00740, 0.01960, 0.02065, 0.02461, 0.04757, 0.06190,
        0.01133, 0.01959, 0.02981, 0.03644, 0.04189, 0.06076, 0.07247,
        0.02401, 0.03085, 0.03497, 0.04502, 0.05630, 0.07305, 0.08285,
        0.02834, 0.03232, 0.04356, 0.05051, 0.06470, 0.08180, 0.09128,
        0.03241, 0.03376, 0.04429, 0.05470, 0.06795, 0.08269, 0.09094,
        0.03241, 0.03222, 0.05805, 0.06685, 0.06755, 0.06719, 0.06767,
        0.03184, 0.03309, 0.03708, 0.03862, 0.03895, 0.03930, 0.03958,
        0.02450, 0.03248, 0.04123, 0.04130, 0.04058, 0.04007, 0.03981,
        0.01740, 0.03262, 0.03682, 0.03684, 0.03653, 0.03645, 0.03648,
        0.02271, 0.03038, 0.03167, 0.03151, 0.03150, 0.03165, 0.03174,
        0.01346, 0.02714, 0.03062, 0.03056, 0.03034, 0.03027, 0.03026,
        0.01417, 0.02069, 0.02523, 0.02585, 0.02569, 0.02563, 0.02563,
    ],
};

/// The Baz's own thrust over Table VI's ([`ThrustK`]), fit with [`BAZ_DRAG`] to TO 1F-15A-1's appendix A (`fit_baz`;
/// modern-iaf/docs/flight-model.md §9.27).
pub const BAZ_THRUST: ThrustK = ThrustK {
    mil: [
        [1.000, 0.947, 0.876, 0.792, 0.696, 0.594],
        [0.979, 0.961, 0.914, 0.856, 0.789, 0.726],
        [0.959, 0.966, 0.948, 0.923, 0.883, 0.862],
        [0.951, 0.953, 0.978, 0.995, 0.993, 1.012],
        [0.974, 0.956, 1.008, 1.052, 1.136, 1.168],
    ],
    max: [
        [1.000, 0.890, 0.855, 0.877, 0.931, 1.006],
        [0.889, 0.892, 0.876, 0.890, 0.941, 0.997],
        [0.892, 0.918, 0.904, 0.910, 0.958, 0.981],
        [0.913, 0.952, 0.952, 0.965, 0.975, 0.949],
        [0.950, 0.964, 0.950, 0.937, 0.945, 0.907],
    ],
};

/// The Baz's stores' drag with Mach, as [`RAAM_STORES`], fit with [`BAZ_DRAG`].
pub const BAZ_STORES: MachTable = &[(0.55, 0.68057), (0.7, 0.83029), (0.8, 1.0), (0.9, 1.27112), (1.0, 1.89129)];

/// The Baz's conformal tanks (TO 1F-15A-1 fig. A1-1): the pair 2,349 lb empty with their missile launchers and 11,980
/// lb full; their drag by Mach fit with [`BAZ_DRAG`] to the charts flown with them. The g limit is the acceleration
/// and turn charts' 8 g (figs. A9-22, A9-36), the speeds fig. 5-3A's 700 KCAS and Mach 2.0; the brakes' energy is the
/// clean jet's ([`limits::F15C`]) at the heavier reference weight.
pub const BAZ_CFT: Cft = Cft {
    empty_lb: 2_349.0,
    fuel_lb: 9_631.0,
    drag: &[
        (0.6, 0.00278),
        (0.8, 0.00203),
        (0.9, 0.00287),
        (1.0, 0.00366),
        (1.1, 0.00519),
        (1.2, 0.00683),
        (1.4, 0.00672),
        (1.6, 0.00686),
        (1.9, 0.00435),
    ],
    g_limits: (8.0, -3.0),
    limits: Limits { kcas: 700.0, mach: 2.0, brake_kt: 169.0, ..limits::F15C },
};

/// The F-15C Baz's weight with full internal fuel and its internal fuel, lb (TO 1F-15A-1 fig. A1-1, fig. 1-4).
pub const BAZ_LB: (f64, f64) = (42_000.0, 13_450.0);

/// The heavy jet's final α, deg ([`Jet::final_alpha_at`]).
pub const HEAVY_FINAL_ALPHA: f64 = 12.0;

/// The F-16s' thrust in the secondary engine control mode, a share of military: "70 to 80 %" (T.O. GR1F-16CJ-1
/// pp. 1-37, 1-51); its middle (inferred).
pub const F16_SEC_THRUST: f64 = 0.75;

/// The four sim jets.
pub fn all() -> [Jet; 4] {
    [
        // F-16D Block 40 Barak: 19,100 lb empty + 5,800 lb fuel (FM-0, the F-16 REAL row).
        Jet {
            name: "F-16D Barak",
            airframe: scaled(24_900.0, 30.0, 300.0),
            engine: f110_100(),
            engines: 1,
            gear: gear(13.2, 7.75, 1.75, 24_900.0),
            nws_deg: 32.0,
            fuel_lb: 5_800.0,
            tank_set: super::fuel::TankSet::F16,
            cft: None,
            cft_on: false,
            f15e_systems: false,
            sec_thrust: F16_SEC_THRUST,
            sec_idle: 1.0,
            // Fit: Mach 1.2 at sea level, 2.0 at 40,000 ft (the F-16's public figures, tests/validation.rs REFS).
            wave_drag: (0.0509, 0.195),
            drag: None,
            // The F-15E TO's, the Ra'am's (inferred: no F-16 table with a drag index by Mach found, §9.18).
            stores_mach: Some(RAAM_STORES),
            g_limits: (9.0, -3.0),
            roll: Some(crate::data_set::F16_ROLL),
            tef_deg: 20.0,
            flap_switch: None,
            flare_pitch: None,
            overhead: None,
            start: JFS,
            systems: Systems::F16,
            speed_brake: F16_SPEED_BRAKE,
            alpha_max: F16_ALPHA_MAX,
            final_alpha: crate::autopilot::REAL_FINAL.0 as f64,
            nose_down: None,
            limits: limits::F16,
            high_aspect: false,
            tail_strike: tail_strike("f16"),
            ecs: ecs("f16"),
            high_alpha: None,
            emergencies: None,
            engine_stall: engine_stall("f16"),
            brake_heat: brake_heat("f16"),
            carriage: None,
            engine_y: 0.0,
        },
        // F-16I Sufa: 20,500 lb + 8,850 lb (the F-16I REAL row).
        Jet {
            name: "F-16I Sufa",
            airframe: scaled(29_350.0, 30.0, 300.0),
            engine: f100_229(),
            engines: 1,
            gear: gear(13.2, 7.75, 1.75, 29_350.0),
            nws_deg: 32.0,
            fuel_lb: 8_850.0,
            tank_set: super::fuel::TankSet::F16,
            cft: None,
            cft_on: false,
            f15e_systems: false,
            sec_thrust: F16_SEC_THRUST,
            sec_idle: 1.0,
            // Fit: Mach 1.2 at sea level, 2.0 at 40,000 ft (the F-16's; Block 50/52 1.89 sustained to 2.05).
            wave_drag: (0.0513, 0.212),
            drag: None,
            // The F-15E TO's, the Ra'am's (inferred: no F-16 table with a drag index by Mach found, §9.18).
            stores_mach: Some(RAAM_STORES),
            g_limits: (9.0, -3.0),
            // The Barak's (inferred: the same FLCS; no Block 52 figure, docs/f16i.md §10).
            roll: Some(crate::data_set::F16_ROLL),
            tef_deg: 20.0,
            flap_switch: None,
            flare_pitch: None,
            overhead: None,
            start: JFS,
            systems: Systems::F16,
            speed_brake: F16_SPEED_BRAKE,
            alpha_max: F16_ALPHA_MAX,
            final_alpha: crate::autopilot::REAL_FINAL.0 as f64,
            nose_down: None,
            limits: limits::F16,
            high_aspect: false,
            tail_strike: tail_strike("f16i"),
            ecs: ecs("f16i"),
            high_alpha: None,
            emergencies: None,
            engine_stall: engine_stall("f16i"),
            brake_heat: brake_heat("f16i"),
            carriage: None,
            engine_y: 0.0,
        },
        // F-35I Adir: 29,300 lb + 18,250 lb, wing 460 ft² (the F-35I REAL row), span 35 ft (Lockheed Martin);
        // wheelbase 19.75 ft, track 14.24 ft (Mason, Virginia Tech, F-35A data).
        Jet {
            name: "F-35I Adir",
            airframe: scaled(47_550.0, 35.0, 460.0),
            engine: f135(),
            engines: 1,
            gear: gear(19.75, 14.24, 2.0, 47_550.0),
            nws_deg: 32.0,
            fuel_lb: 18_250.0,
            tank_set: super::fuel::TankSet::F16,
            cft: None,
            cft_on: false,
            f15e_systems: false,
            sec_thrust: 1.0,
            sec_idle: 0.0,
            // Fit: Mach 1.6 at 40,000 ft (Lockheed Martin), with the Barak's k; the 700 kt at sea level is the F-35A's
            // placard (inferred), not fitted: Mach 1.14 there.
            wave_drag: (0.0682, 0.195),
            drag: None,
            // The F-15E TO's, the Ra'am's (inferred: no F-35 table found, §9.18).
            stores_mach: Some(RAAM_STORES),
            // The F-35I set (`data_set::F35I`, finish list F23): its g limits, α limit, roll (the F-16's, inferred)
            // and high-α nose-down moment on TP-1538's tables.
            g_limits: crate::data_set::F35I.g,
            roll: Some(crate::data_set::F35I.roll),
            tef_deg: 20.0,
            flap_switch: None,
            flare_pitch: None,
            overhead: None,
            start: IPP,
            systems: Systems::None,
            speed_brake: F35_SPEED_BRAKE,
            alpha_max: crate::data_set::F35I.alpha_max,
            final_alpha: crate::autopilot::REAL_FINAL.0 as f64,
            nose_down: Some(crate::data_set::F35I.nose_down),
            limits: limits::F35,
            high_aspect: false,
            tail_strike: tail_strike("f35i"),
            ecs: ecs("f35i"),
            high_alpha: None,
            emergencies: None,
            engine_stall: engine_stall("f35i"),
            brake_heat: brake_heat("f35i"),
            carriage: None,
            engine_y: 0.0,
        },
        // F-15I Ra'am: 37,000 lb + 22,665 lb, wing 608 ft², span 42.8 ft (the F-15I REAL row, TO 1F-15E-1, USAF);
        // wheelbase 17.78 ft (the F-15 row, SAC), track 9 ft (TO 1F-15E-1, docs/f15i.md).
        Jet {
            name: "F-15I Ra'am",
            airframe: Airframe {
                aero: Aero::Tp1538 { lift_k: RAAM_LIFT_K },
                cbar: F15_MAC_IN * IN,
                ..scaled(59_665.0, 42.8, 608.0)
            },
            engine: EngineSpec {
                install: RAAM_INSTALL,
                tsfc_lapse: Some(TSFC_LAPSE_MIXED_TURBOFAN),
                thrust_k: Some(&RAAM_THRUST),
                tsfc_alt: Some(&RAAM_TSFC_ALT),
                ..f100_229()
            },
            engines: 2,
            gear: gear(17.78, 9.0, 2.1, 59_665.0),
            nws_deg: 45.0,
            fuel_lb: 22_665.0,
            tank_set: super::fuel::TankSet::F15e,
            cft: None,
            cft_on: false,
            f15e_systems: true,
            // The -229: "approximately 70 %" (TO 1F-15E-1 section I, "Engine").
            sec_thrust: 0.70,
            // "Gear down idle thrust will be greater than normal" (TO 1F-15E-1 section III, "Engine control
            // malfunction", both engines; the Baz's TO 1F-15A-1 section I, "higher idle thrust and taxi speeds"); no
            // figure: the F-16s' twice (inferred).
            sec_idle: 1.0,
            // Its drag a table by Mach (RAAM_DRAG), not the wave drag.
            wave_drag: (0.0, 0.0),
            drag: Some(&RAAM_DRAG),
            stores_mach: Some(RAAM_STORES),
            g_limits: (8.1, -2.0),
            roll: None,
            // The F-15's flaps, 30° down (NASA TM-4604), on their switch (TO 1F-15E-1); their lift the F-16's flaps'
            // increments carried linearly to 30° (inferred: the F-15's increments are open).
            tef_deg: 30.0,
            flap_switch: Some((250.0, 240.0)),
            flare_pitch: Some(13.0),
            overhead: None,
            start: RAAM_JFS,
            systems: Systems::F15,
            // The F-15's dorsal speed brake: no gear-down limit (inferred: nothing near the runway).
            speed_brake: SpeedBrake { max_deg: 60.0, gear_down_deg: 60.0 },
            // The control system's limiter at the F-16's 25.2° (inferred): the F-15E has none, and "departures should
            // not be encountered below 30 units AOA" (TO 1F-15E-1); units to degrees are open.
            alpha_max: F16_ALPHA_MAX,
            final_alpha: RAAM_FINAL_ALPHA,
            nose_down: None,
            limits: limits::F15,
            high_aspect: false,
            tail_strike: tail_strike("f15i"),
            ecs: ecs("f15i"),
            high_alpha: high_alpha("f15i"),
            emergencies: emergencies("f15i"),
            engine_stall: engine_stall("f15i"),
            brake_heat: brake_heat("f15i"),
            carriage: carriage("f15i"),
            engine_y: 0.71,
        },
    ]
}

/// The F-15C Baz: the Ra'am's entry with the F-15C's data (TO 1F-15A-1; modern-iaf/docs/flight-model.md §9.27). Its
/// engines are F100-PW-220s, 14,370 / 23,450 lbf (the SAC F-15C's), the engines the Ra'am's installation and fuel
/// tables were fit on, with its own thrust table ([`BAZ_THRUST`]); its lift is the Ra'am's
/// (`baz_flies_the_f15c_figures`: the stall and the approach speeds).
pub fn baz() -> Jet {
    let [.., raam] = all();
    let (weight_lb, fuel_lb) = BAZ_LB;
    let r = EngineSpec::rated("F100-PW-220", 14_370.0, 23_450.0, 3.0, raam.engine.tsfc);
    Jet {
        name: "F-15C Baz",
        airframe: Airframe { aero: raam.airframe.aero, cbar: raam.airframe.cbar, ..scaled(weight_lb, 42.8, 608.0) },
        engine: EngineSpec {
            name: r.name,
            mil_scale: r.mil_scale,
            max_scale: r.max_scale,
            h_mil: r.h_mil,
            thrust_k: Some(&BAZ_THRUST),
            idle_lbf: 400.0,
            ..raam.engine
        },
        gear: gear(17.78, 9.0, 2.1, weight_lb),
        fuel_lb,
        tank_set: super::fuel::TankSet::F15c,
        cft: Some(&BAZ_CFT),
        f15e_systems: false,
        // "Only about 80% of normal MIL thrust is available" (TO 1F-15A-1 p. 3-16).
        sec_thrust: 0.80,
        // Inferred, swept 2026-12-24 (test `overhead_pattern_on_the_sixdof`): off the shared 1 NM downwind the light Baz
        // met its 1 NM final high, dived onto the path at 8 m/s, flared from 43 m and dropped onto the runway at
        // 3.6 m/s, past the gear's 3.05 (4.1 in the game). From 2,800 m, at most 1.2° steeper than the path, it touches
        // at 1.7-1.9 m/s, 180-270 m past the lineup, at 0.3 to 0.9 of its fuel. The spacing alone left it 2-2.9 m/s
        // and up to 145 m short.
        overhead: Some((2800.0, 12.0)),
        drag: Some(&BAZ_DRAG),
        stores_mach: Some(BAZ_STORES),
        // The structural limit of the turn charts, 9 g at 35,000 lb (TO 1F-15A-1 fig. A9-31). The control system holds
        // it here; the F-15's has no limiter, and its limit without the overload warning system is 7.33 g (fig. 5-5).
        g_limits: (9.0, -3.0),
        start: BAZ_JFS,
        limits: limits::F15C,
        tail_strike: tail_strike("f15c"),
        ecs: ecs("f15c"),
        high_alpha: high_alpha("f15c"),
        emergencies: emergencies("f15c"),
        engine_stall: engine_stall("f15c"),
        brake_heat: brake_heat("f15c"),
        carriage: carriage("f15c"),
        ..raam
    }
}

/// The 6-DoF jet flying as the flight-model type `name` (`data_set::TYPES`): the F-16 as the Barak, the F-16I as the
/// Sufa, the F-35I as the Adir, the F-15C as the Baz, the F-15I (and an F-15 on the own data) as the Ra'am, the MiG-29A
/// (an AI jet) as [`mig29a`], the Yak-130 as [`yak130`].
pub fn by_type(name: &str) -> Option<Jet> {
    let [barak, sufa, adir, raam] = all();
    // (A type's model folder names it too, as the AI's pilots do: "f16" is the F-16; on that name alone the Barak's AI
    // flew the original model beside a player on the 6-DoF, 2026-11-29.)
    let name = crate::data_set::find_type(name).map_or(name, |t| t.name);
    match name.to_ascii_uppercase().as_str() {
        "F-16" => Some(barak),
        "F-16I" => Some(sufa),
        "F-35I" => Some(adir),
        "F-15I" | "F-15" => Some(raam),
        "F-15C" => Some(baz()),
        "MIG-29A" => Some(mig29a()),
        "G550" => Some(g550()),
        "YAK-130" => Some(yak130()),
        _ => None,
    }
}

/// The trailing-edge flaps' command, deg (T.O. GR1F-16CJ-1 p. 1-120): `down`, the gear handle at DN or ALT FLAPS at
/// EXTEND, `max` (20°) at all calibrated airspeeds below 240 kt, less above, "nearly/fully retracted at 370 knots" (linear between:
/// inferred); with neither, 0 (the manual's up-and-away schedule by Mach is not public: inferred streamlined).
pub fn tef_schedule(down: bool, cas_kt: f64, max: f64) -> f64 {
    if down { max * ((370.0 - cas_kt) / 130.0).clamp(0.0, 1.0) } else { 0.0 }
}

impl Jet {
    /// The secondary mode's share of `engine`'s thrust at `mach` and `alt_m`: 1 until it passes [`Jet::sec_thrust`] of
    /// military.
    pub fn sec_k(&self, engine: Engine, mach: f64, alt_m: f64) -> f64 {
        let t = engine.thrust(&self.engine, mach, alt_m);
        let cap = self.sec_thrust * Engine { power: 50.0 }.thrust(&self.engine, mach, alt_m);
        if t > cap { cap / t } else { 1.0 }
    }
}

/// A twin's engines apart ([`Jet::forces_split`]): each one (index `twin::RIGHT`, `twin::LEFT`) running, and in the
/// secondary mode, its thrust capped at [`Jet::sec_thrust`] of its military.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Split {
    pub on: [bool; 2],
    pub sec: [bool; 2],
    /// The share of its thrust each engine loses with its inlet off its schedule ([`super::emergencies::Inlet`]).
    pub inlet_loss: [f64; 2],
    /// Each engine's thrust on top, N: the secondary mode's idle ([`Jet::sec_idle`]).
    pub idle_add: [f64; 2],
}

impl Split {
    /// Each engine's thrust, N, at `mach` and `alt_m`.
    pub fn thrust(&self, jet: &Jet, engines: &[Engine; 2], mach: f64, alt_m: f64) -> [f64; 2] {
        [0, 1].map(|i| {
            if !self.on[i] {
                return 0.0;
            }
            (engines[i].thrust(&jet.engine, mach, alt_m)
                * if self.sec[i] { jet.sec_k(engines[i], mach, alt_m) } else { 1.0 }
                + self.idle_add[i])
                * (1.0 - self.inlet_loss[i])
        })
    }
}

/// The pilot's and the systems' inputs.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Controls {
    pub surfaces: Surfaces,
    /// 0…1, military at 0.77 (TP-1538 figure 66(b)).
    pub throttle: f64,
    pub wheels: Wheels,
    /// The gear is down (retracted: no struts).
    pub gear_down: bool,
    /// The external stores' drag index × 10⁻⁴ (the game's, as the original adds it): ΔCD on the F-16's wing
    /// ([`DI_AREA`]).
    pub stores_cd: f64,
    /// The engines give thrust (off: none, at any Mach).
    pub engine_on: bool,
    /// The share of the engines' thrust (one engine of a twin dead: 0.5).
    pub thrust_k: f64,
    /// Thrust on top, N (the secondary mode's idle, [`Jet::sec_idle`]).
    pub thrust_add: f64,
    /// The stores' rolling moment, N·m (+ right wing down): their lateral moment × the load factor.
    pub stores_roll: f64,
    /// The stores' right less left drag index ×10⁻⁴: the drag difference yaws the nose to the draggier side.
    pub stores_cd_asym: f64,
    /// The air mass's velocity, world NED, m/s (the mission's wind).
    pub wind: Vec3,
    /// The roll rate another aircraft's wake adds to the flow over the wing, rad/s ([`super::wake::Air`]).
    pub wake_roll: f64,
    /// A category III load aboard: the CAT III limiter's α at 1 g, deg ([`limits::cat3_cn`]); None: category I.
    pub cat3_alpha: Option<f64>,
    /// The flight's inputs to the jet's own handling at high angle of attack ([`Jet::high_alpha`]); None: the tables'.
    pub high_alpha: Option<super::high_alpha::Inputs>,
}

impl Jet {
    /// The jet at another weight: the mass and the inertia × the weight ratio (stores and fuel at the c.g.:
    /// inferred); the gear unchanged.
    pub fn at_weight(mut self, weight_lb: f64) -> Jet {
        let k = weight_lb * LB / self.airframe.mass;
        let a = &mut self.airframe;
        (a.mass, a.ix, a.iy, a.iz, a.ixz) = (a.mass * k, a.ix * k, a.iy * k, a.iz * k, a.ixz * k);
        self
    }

    /// The jet with its optional conformal tanks on, full: their weight, fuel, drag and limits (the inertia × the
    /// weight, [`Jet::at_weight`]). A jet without the option is unchanged.
    pub fn with_cft(self) -> Jet {
        let Some(c) = self.cft.filter(|_| !self.cft_on) else { return self };
        Jet {
            fuel_lb: self.fuel_lb + c.fuel_lb,
            cft_on: true,
            g_limits: c.g_limits,
            limits: Limits { gear: self.limits.gear, ..c.limits },
            ..self.at_weight(self.airframe.mass / LB + c.empty_lb + c.fuel_lb)
        }
    }

    /// The final's α at `mass_kg`, deg: [`Jet::final_alpha`] at a landing weight (30 % of the internal fuel), down to
    /// [`HEAVY_FINAL_ALPHA`] at full internal fuel and above (the F-16 manual's two αs, "arrive on final at 11 or 13
    /// degrees AOA", T.O. GR1F-16CJ-1 p. 2-23; the heavier jet at the lower one, inferred: its flare needs the pitch
    /// left under the 15° tail strike). A final already flatter keeps its α.
    pub fn final_alpha_at(&self, mass_kg: f64) -> f64 {
        let full = self.airframe.mass;
        let landing = full - 0.7 * self.fuel_lb * LB;
        let k = ((mass_kg - landing) / (full - landing)).clamp(0.0, 1.0);
        self.final_alpha - k * (self.final_alpha - HEAVY_FINAL_ALPHA).max(0.0)
    }

    /// The stores' ΔCD on this jet's wing from their drag index × 10⁻⁴ ([`DI_AREA`]) at `mach` ([`Jet::stores_mach`]).
    pub fn stores_dcd(&self, di_cd: f64, mach: f64) -> f64 {
        let dcd = di_cd * DI_AREA / self.airframe.s;
        match self.stores_mach {
            Some(p) => dcd * at_mach(p, mach),
            None => dcd,
        }
    }

    /// Adds this jet's own drag ([`Jet::drag`]) at `mach` to the coefficients at α `alpha` (deg), at their lift
    /// coefficient.
    pub fn own_drag(&self, c: &mut Coeffs, mach: f64, alpha: f64) {
        if let Some(t) = self.drag {
            add_drag(c, t.at(mach, lift_coeff(c, alpha)), alpha);
        }
        if let Some(t) = self.cft.filter(|_| self.cft_on) {
            add_drag(c, at_mach(t.drag, mach), alpha);
        }
    }

    /// TP-1538's coefficients made this jet's at `mach`: compressibility ([`compressibility`]), the drag due to lift of
    /// a longer wing ([`aspect_drag`]) and its own drag ([`Jet::own_drag`]). `alpha` in deg.
    pub fn at_speed(&self, c: &mut Coeffs, mach: f64, alpha: f64) {
        compressibility(c, mach, alpha, self.aspect_ratio(), self.wave_drag, WAVE_MACH);
        if self.high_aspect {
            aspect_drag(c, alpha, self.aspect_ratio());
        }
        self.own_drag(c, mach, alpha);
    }

    pub fn aspect_ratio(&self) -> f64 {
        self.airframe.b * self.airframe.b / self.airframe.s
    }

    /// The wheels as commanded, the steering within the jet's limit.
    pub fn wheels(&self, c: &Controls) -> Wheels {
        Wheels { steer: c.wheels.steer.clamp(-self.nws_deg, self.nws_deg), ..c.wheels }
    }

    /// After a frame: the braked tyres stick or slide ([`Gear::update`]).
    pub fn update_gear(&self, b: &Body, c: &Controls, ground_z: f64, anchors: &mut Anchors) {
        self.gear.update(b, ground_z, &self.wheels(c), &TYRES, anchors);
    }

    /// The airframe for a flight whose engines are at `engine`: the rotors' momentum is the flight's, the jet's
    /// definition stays as it is.
    pub fn airframe(&self, engine: &Engine) -> Airframe {
        Airframe { h_engine: engine.angular_momentum(&self.engine) * self.engines as f64, ..self.airframe }
    }

    /// The airframe for a twin whose engines are at `engines` (each its own spool): their rotors' momenta summed.
    pub fn airframe_split(&self, engines: &[Engine; 2]) -> Airframe {
        let h = engines[0].angular_momentum(&self.engine) + engines[1].angular_momentum(&self.engine);
        Airframe { h_engine: h, ..self.airframe }
    }

    /// The jet has the afterburner burn-through's warning lights ([`super::failures::Failure::allowed`]).
    pub fn burn_through(&self) -> bool {
        self.emergencies.is_some_and(|e| e.burn_through.is_some())
    }

    /// The gear's strut loads (N) at `b` on a runway at `ground_z`.
    pub fn gear_loads(&self, b: &Body, ground_z: f64) -> [f64; 3] {
        self.gear.loads(b, ground_z)
    }

    /// Body-axis force (without gravity) and moment: aerodynamics, thrust along the body x axis (inferred: no
    /// offset or cant) and the gear on a runway at `ground_z` (NED), with the gear's loads.
    pub fn forces(
        &self,
        b: &Body,
        c: &Controls,
        engine: &Engine,
        ground_z: f64,
        anchors: &Anchors,
    ) -> (Vec3, Vec3, [f64; 3]) {
        let alt = -b.pos.z;
        let a = air(alt as f32);
        // The aerodynamics see the velocity through the air.
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(c.wind), ..*b });
        let mach = flow.v / a.sound as f64;
        let thrust = if c.engine_on {
            engine.thrust(&self.engine, mach, alt) * self.engines as f64 * c.thrust_k + c.thrust_add
        } else {
            0.0
        };
        self.forces_with(b, c, (thrust, 0.0), ground_z, anchors)
    }

    /// [`Jet::forces`] for a twin whose engines run apart (`engines`, `split`: each one's state, its thrust's cap):
    /// their thrusts summed along the body x axis, their difference × [`Jet::engine_y`] a yawing moment (the nose
    /// toward the weaker engine). Both alike give [`Jet::forces`]'s exactly.
    pub fn forces_split(
        &self,
        b: &Body,
        c: &Controls,
        engines: &[Engine; 2],
        split: &Split,
        ground_z: f64,
        anchors: &Anchors,
    ) -> (Vec3, Vec3, [f64; 3]) {
        let alt = -b.pos.z;
        let a = air(alt as f32);
        let flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(c.wind), ..*b });
        let t = split.thrust(self, engines, flow.v / a.sound as f64, alt);
        // Right (index 0) at +y, left at −y: N = y_L·(−T_L)… = (T_L − T_R)·y.
        self.forces_with(b, c, (t[0] + t[1], (t[1] - t[0]) * self.engine_y), ground_z, anchors)
    }

    /// The forces with the engines' thrust and yawing moment given.
    fn forces_with(
        &self,
        b: &Body,
        c: &Controls,
        (thrust, thrust_yaw): (f64, f64),
        ground_z: f64,
        anchors: &Anchors,
    ) -> (Vec3, Vec3, [f64; 3]) {
        let alt = -b.pos.z;
        let a = air(alt as f32);
        let mut flow = Flow::from_body(&Body { vel: b.vel - b.att.rotate_inv(c.wind), ..*b });
        flow.p += c.wake_roll;
        let qbar = 0.5 * a.rho as f64 * flow.v * flow.v;
        let mach = flow.v / a.sound as f64;
        let high = self.high_alpha.zip(c.high_alpha.as_ref());
        // The ailerons roll the jet by the share its own handling leaves them.
        let da = c.surfaces.da * high.map_or(1.0, |(h, _)| h.lateral(flow.alpha));
        let mut coeffs = coefficients(&flow, &Surfaces { da, ..c.surfaces }, &self.airframe);
        self.at_speed(&mut coeffs, mach, flow.alpha);
        if let Some(n) = self.nose_down {
            coeffs.cm += n.at(flow.alpha);
        }
        if let Some((h, _)) = high {
            coeffs.cm += h.cm(flow.alpha);
        }
        if let Some(a) = c.cat3_alpha {
            coeffs.cn += limits::cat3_cn(flow.alpha, flow.beta.to_radians(), a);
        }
        // The gear's drag, ΔCD 0.02 (FM-0's LandingGearDragIndex, inferred), and the stores'.
        let gear = if c.gear_down { 0.02 } else { 0.0 };
        add_drag(&mut coeffs, gear + self.stores_dcd(c.stores_cd, mach), flow.alpha);
        // Ground effect at the wing's height, taken as the c.g.'s above the terrain (inferred: the wing sits near the
        // c.g.; reborn's uses the wheels' height plus the gear clearance, about the same).
        ground_effect(&mut coeffs, flow.alpha, ground_z - b.pos.z, self.airframe.b, self.aspect_ratio());
        let (fa, ma) = force_moment(&coeffs, qbar, &self.airframe);
        let ma = high
            .map_or(ma, |(h, i)| h.moment(ma, &flow, mach, alt / super::FT, -c.surfaces.da / super::fcs::DA_MAX, i));
        let (fg, mg, loads) = if c.gear_down {
            self.gear.forces(b, ground_z, &self.wheels(c), &TYRES, anchors)
        } else {
            (Vec3::ZERO, Vec3::ZERO, [0.0; 3])
        };
        // The left / right stores' drag difference at a quarter span out (inferred: the F-16's wing stations 3 / 7)
        // yaws the jet, where the original biases β by it (`Aircraft::stores_asym`).
        let stores_yaw = qbar * self.airframe.s * self.stores_dcd(c.stores_cd_asym, mach) * 0.25 * self.airframe.b;
        (fa + fg + Vec3::new(thrust, 0.0, 0.0), ma + mg + Vec3::new(c.stores_roll, 0.0, stores_yaw + thrust_yaw), loads)
    }
}
