//! The Modern IAF 6-DoF's aerodynamics (NASA TP-1538's tables) against the trim points published for them
//! (modern-iaf/docs/flight-model.md §9.4): the report's own statements about its pitching moment (text p. 19,
//! figure 10) and the Stevens & Lewis F-16 model's wings-level trim, which uses a reduced set of the same
//! wind-tunnel data. `cargo test -p iaf-flight --test sixdof -- --nocapture` prints the results.

use iaf_flight::Vec3;
use iaf_flight::atmosphere::air;
use iaf_flight::sixdof::aero::{Flow, Surfaces, coefficients, force_moment, lef_schedule};
use iaf_flight::sixdof::failures::Failure;
use iaf_flight::sixdof::{Airframe, Body, FT, Quat};

const AF: Airframe = Airframe::TP1538;

/// Static pressure, Pa.
fn ps(alt_m: f64) -> f64 {
    air(alt_m as f32).pressure as f64
}

fn rho(alt_m: f64) -> f64 {
    air(alt_m as f32).rho as f64
}

/// The total coefficients in steady, straight flight (no rates, no sideslip).
fn coeffs(alpha: f64, dh: f64, dlef: f64, af: &Airframe) -> iaf_flight::sixdof::Coeffs {
    let flow = Flow { alpha, v: 150.0, ..Flow::default() };
    coefficients(&flow, &Surfaces { dh, dlef, ..Surfaces::default() }, af)
}

fn cl_cd(alpha: f64, dh: f64, dlef: f64) -> (f64, f64) {
    let c = coeffs(alpha, dh, dlef, &AF);
    let (s, co) = alpha.to_radians().sin_cos();
    (c.cx * s - c.cz * co, -c.cx * co - c.cz * s)
}

/// The α (deg) in `lo..hi` where Cm(α, δh) at δlef = 25° crosses zero, and its slope there (per deg).
fn cm_zero(dh: f64, lo: f64, hi: f64) -> Option<(f64, f64)> {
    let cm = |a: f64| coeffs(a, dh, 25.0, &AF).cm;
    let mut a = lo;
    while a < hi {
        let (c0, c1) = (cm(a), cm(a + 0.1));
        if c0 * c1 <= 0.0 && c0 != c1 {
            let z = a + 0.1 * c0 / (c0 - c1);
            return Some((z, (c1 - c0) / 0.1));
        }
        a += 0.1;
    }
    None
}

/// A wings-level trim: α (deg), δh (deg) and thrust (N) at true speed `v` (m/s) and altitude `alt` (m), the
/// leading-edge flap on appendix A's schedule. Newton on the body z force and the pitching moment; the thrust
/// (along the body x axis) balances the x force.
fn trim(v: f64, alt: f64, af: &Airframe) -> (f64, f64, f64) {
    let qbar = 0.5 * rho(alt) * v * v;
    let resid = |a: f64, dh: f64| {
        let c = coeffs_at(a, dh, v, qbar, alt, af);
        let w = qbar * af.s * c.cz / af.mass + iaf_flight::sixdof::G * a.to_radians().cos();
        (w, c.cm)
    };
    let (mut a, mut dh) = (3.0, 0.0);
    for _ in 0..50 {
        let (f0, g0) = resid(a, dh);
        let h = 1e-4;
        let (fa, ga) = resid(a + h, dh);
        let (fd, gd) = resid(a, dh + h);
        let (j11, j12, j21, j22) = ((fa - f0) / h, (fd - f0) / h, (ga - g0) / h, (gd - g0) / h);
        let det = j11 * j22 - j12 * j21;
        a -= (f0 * j22 - g0 * j12) / det;
        dh -= (g0 * j11 - f0 * j21) / det;
        if f0.abs() < 1e-10 && g0.abs() < 1e-12 {
            break;
        }
    }
    let c = coeffs_at(a, dh, v, qbar, alt, af);
    let thrust = af.mass * iaf_flight::sixdof::G * a.to_radians().sin() - qbar * af.s * c.cx;
    (a, dh, thrust)
}

fn coeffs_at(a: f64, dh: f64, v: f64, qbar: f64, alt: f64, af: &Airframe) -> iaf_flight::sixdof::Coeffs {
    let s = Surfaces { dh, dlef: lef_schedule(a, qbar, ps(alt)), ..Surfaces::default() };
    coefficients(&Flow { alpha: a, v, ..Flow::default() }, &s, af)
}

/// The trimmed jet as a rigid body flying north, level.
fn trimmed_body(v: f64, alt: f64, a: f64) -> Body {
    let ar = a.to_radians();
    Body::new(Vec3::new(0.0, 0.0, -alt), Vec3::new(v * ar.cos(), 0.0, v * ar.sin()), Quat::from_euler(0.0, ar, 0.0))
}

/// Aero + thrust at a state, the controls fixed.
fn forces(b: &Body, dh: f64, thrust: f64, af: &Airframe) -> (Vec3, Vec3) {
    let v = b.speed();
    let alt = -b.pos.z;
    let qbar = 0.5 * rho(alt) * v * v;
    let flow = Flow::from_body(b);
    let s = Surfaces { dh, dlef: lef_schedule(flow.alpha, qbar, ps(alt)), ..Surfaces::default() };
    let (f, m) = force_moment(&coefficients(&flow, &s, af), qbar, af);
    (f + Vec3::new(thrust, 0.0, 0.0), m)
}

#[test]
fn static_margin_low_alpha() {
    // Text p. 19: "Static margin at low angles of attack is approximately -4 percent" (c.g. 0.35 c̄). Measured as
    // −dCm/dCL with the configuration fixed (static stability: controls and flap held), over α 0…10°, δh = 0,
    // the flap up.
    let at = |a: f64| (cl_cd(a, 0.0, 0.0).0, coeffs(a, 0.0, 0.0, &AF).cm);
    let ((cl0, cm0), (cl1, cm1)) = (at(0.0), at(10.0));
    let margin = -(cm1 - cm0) / (cl1 - cl0);
    println!("static margin, α 0…10°: {:+.1} % c̄ (TP-1538: about −4 %)", margin * 100.0);
    assert!((-0.06..=-0.02).contains(&margin), "{margin}");
}

#[test]
fn trim_points_of_figure_10() {
    // Text p. 19 (figure 10, c.g. 0.35 c̄, the flap down at high α): "the airplane will trim at α = 66° with full
    // nose-up stabilator deflection (δh = −25°)", and "even with the stabilators deflected for full nose-down
    // control, the airplane exhibits a weak but stable trim point at α = 60°".
    let (up, up_slope) = cm_zero(-25.0, 50.0, 80.0).expect("a δh = −25° trim");
    let (down, down_slope) = cm_zero(25.0, 50.0, 80.0).expect("a δh = +25° trim");
    println!("δh −25°: trim at α {up:.1}° (TP-1538 66°), dCm/dα {up_slope:+.4}/deg");
    println!("δh +25°: trim at α {down:.1}° (TP-1538 60°), dCm/dα {down_slope:+.4}/deg");
    assert!((up - 66.0).abs() <= 3.0, "{up}");
    assert!((down - 60.0).abs() <= 3.0, "{down}");
    assert!(down_slope < 0.0, "the deep-stall trim is stable");
}

#[test]
fn cl_max_near_35() {
    // Text p. 19: "Maximum CL was obtained near α = 35°" (figure 9). δh = 0, the flap fully down.
    let (amax, clmax) = (0..=90)
        .map(|a| (a as f64, cl_cd(a as f64, 0.0, 25.0).0))
        .fold((0.0, f64::MIN), |m, x| if x.1 > m.1 { x } else { m });
    println!("CL max {clmax:.3} at α {amax}° (TP-1538: near 35°)");
    assert!((amax - 35.0).abs() <= 5.0, "{amax}");
}

#[test]
fn stevens_lewis_trim() {
    // Stevens & Lewis, Aircraft Control and Simulation, 2nd ed. (2003), the F-16 model's wings-level trim at
    // 502 ft/s, sea level, c.g. 0.35 c̄: α = 2.1148°, elevator −0.7588°, throttle 0.1385 (as reproduced by
    // SirPicklee/f16-flight-dynamics; the book itself was not read). Their model uses a reduced set of the same
    // NASA data (no leading-edge flap): a cross-check, with tolerances set before the run.
    let v = 502.0 * FT;
    let (a, dh, t) = trim(v, 0.0, &AF);
    println!("trim 502 ft/s SL: α {a:.3}° (S&L 2.115°), δh {dh:.3}° (S&L −0.759°), thrust {:.0} lbf", t / 4.448_222);
    assert!((a - 2.1148).abs() <= 0.5, "{a}");
    assert!((dh + 0.7588).abs() <= 1.5, "{dh}");
    // The trim is an equilibrium of the full rigid body: zero accelerations.
    let b = trimmed_body(v, 0.0, a);
    let (f, m) = forces(&b, dh, t, &AF);
    let d = b.derivative(&AF, f, m);
    assert!(d.vel.length() < 1e-6 && d.omega.length() < 1e-8, "{:?} {:?}", d.vel, d.omega);
}

#[test]
fn trim_holds() {
    // Flown open loop with the controls fixed, the trimmed jet stays put: the integrator keeps the equilibrium.
    let v = 502.0 * FT;
    let (a, dh, t) = trim(v, 0.0, &AF);
    let mut b = trimmed_body(v, 0.0, a);
    for _ in 0..120 {
        b.step(&AF, 1.0 / 60.0, |s| forces(s, dh, t, &AF));
    }
    let alpha = Flow::from_body(&b).alpha;
    println!("after 2 s: α {alpha:.4}°, altitude {:+.3} m", -b.pos.z);
    assert!((alpha - a).abs() < 0.01 && b.pos.z.abs() < 0.05);
}

// --- Stage (b): engines and gear ---------------------------------------------------------------------------------

use iaf_flight::sixdof::LBF;
use iaf_flight::sixdof::engine::{Engine, EngineSpec};
use iaf_flight::sixdof::gear::{Anchors, Wheels};
use iaf_flight::sixdof::jets::{self, Controls, Jet};

const KT: f64 = 1852.0 / 3600.0;

/// Seconds from idle to `stop` percent power at `throttle`.
fn spool(spec: &EngineSpec, throttle: f64, stop: f64) -> f64 {
    let (mut e, mut t) = (Engine::default(), 0.0);
    while e.power < stop {
        e.step(spec, throttle, 1e-3);
        t += 1e-3;
    }
    t
}

/// How a public spool time is stated.
enum Bound {
    /// "about" this many seconds (±0.05 s).
    About(f64),
    /// "less than" this many seconds.
    Under(f64),
}

#[test]
fn engine_ratings_and_spool() {
    // Sea-level static thrust per engine against the public ratings (lbf), and the spool times against theirs
    // (modern-iaf/docs/flight-model.md §9.7).
    let rows = [
        ("F110-GE-100", jets::f110_100(), 0.59 * 29_000.0, 29_000.0, Some(3.0), None),
        // F-15E: idle to maximum afterburner "in less than four seconds" (USAF).
        ("F100-PW-229", jets::f100_229(), 17_800.0, 29_160.0, Some(3.0), Some(Bound::Under(4.0))),
        // F135: flight idle to maximum "in about six seconds" (Pratt & Whitney).
        ("F135-PW-100", jets::f135(), 28_000.0, 43_000.0, None, Some(Bound::About(6.0))),
    ];
    for (name, spec, mil, max, idle_mil, idle_max) in rows {
        let at = |p: f64| Engine { power: p }.thrust(&spec, 0.0, 0.0) / LBF;
        let (t_mil, t_max) = (spool(&spec, 0.77, 47.5), spool(&spec, 1.0, 95.0));
        println!(
            "{name}: {:.0} / {:.0} lbf (public {mil:.0} / {max:.0}); idle→military {t_mil:.2} s, idle→max {t_max:.2} s",
            at(50.0),
            at(100.0)
        );
        assert!((at(50.0) / mil - 1.0).abs() < 1e-3 && (at(100.0) / max - 1.0).abs() < 1e-3);
        if let Some(s) = idle_mil {
            assert!((t_mil - s).abs() < 0.05, "{t_mil}");
        }
        match idle_max {
            Some(Bound::About(s)) => assert!((t_max - s).abs() < 0.05, "{t_max}"),
            Some(Bound::Under(s)) => assert!(t_max < s, "{t_max}"),
            None => {}
        }
    }
    let tp = EngineSpec::tp1538();
    println!(
        "TP-1538 engine: idle→military {:.2} s, idle→max {:.2} s (figure 66)",
        spool(&tp, 0.77, 47.5),
        spool(&tp, 1.0, 95.0)
    );
}

/// One flight on a runway (NED ground at 0): the jet's definition, and the flight's own state: the body, the
/// engines, the braked tyres' anchors.
struct Rig {
    jet: Jet,
    body: Body,
    engine: Engine,
    anchors: Anchors,
}

impl Rig {
    /// Heading north, wheels touching with the struts extended, moving at `speed`.
    fn on_runway(jet: Jet, speed: f64) -> Rig {
        let h = jet.gear.struts[0].pos.z;
        let body = Body::new(Vec3::new(0.0, 0.0, -h), Vec3::new(speed, 0.0, 0.0), Quat::IDENTITY);
        Rig { jet, body, engine: Engine::default(), anchors: Anchors::default() }
    }

    /// One 1/60 s frame; `ctl` gives the controls (the flap on its schedule). Returns the gear loads after it.
    fn frame(&mut self, mut c: Controls) -> [f64; 3] {
        let dt = 1.0 / 60.0;
        let b = self.body;
        let f = Flow::from_body(&b);
        let qbar = 0.5 * rho(-b.pos.z) * f.v * f.v;
        c.surfaces.dlef = lef_schedule(f.alpha, qbar, ps(-b.pos.z));
        self.engine.step(&self.jet.engine, c.throttle, dt);
        let (jet, engine, anchors) = (&self.jet, self.engine, self.anchors);
        self.body.step(&jet.airframe(&engine), dt, |s| {
            let (f, m, _) = jet.forces(s, &c, &engine, 0.0, &anchors);
            (f, m)
        });
        self.jet.update_gear(&self.body, &c, 0.0, &mut self.anchors);
        self.jet.gear_loads(&self.body, 0.0)
    }

    fn run(&mut self, secs: f64, c: Controls) -> [f64; 3] {
        let mut loads = [0.0; 3];
        for _ in 0..(secs * 60.0).round() as usize {
            loads = self.frame(c);
        }
        loads
    }
}

const BRAKES: Controls = Controls {
    surfaces: Surfaces { dh: 0.0, da: 0.0, dr: 0.0, dlef: 0.0, dsb: 0.0, dtef: 0.0 },
    throttle: 0.0,
    wheels: Wheels { brake: 1.0, steer: 0.0, castor: true },
    gear_down: true,
    stores_cd: 0.0,
    engine_on: true,
    thrust_k: 1.0,
    thrust_add: 0.0,
    stores_roll: 0.0,
    stores_cd_asym: 0.0,
    wind: Vec3::ZERO,
    wake_roll: 0.0,
    cat3_alpha: None,
    high_alpha: None,
};

#[test]
fn standing_jets_settle_on_their_gear() {
    // Dropped onto extended struts, brakes on, idle: each jet comes to rest within 3 s and sinks its strut sag
    // (`jets::STRUT_SAG`, inferred). The nose wheel carries its design share (12 %, inferred) plus the idle thrust's
    // nose-down moment against the braked mains: T·h / (W·wheelbase).
    for j in jets::all().into_iter().chain([jets::tp1538()]) {
        let mut r = Rig::on_runway(j, 0.0);
        let loads = r.run(3.0, BRAKES);
        let x3 = r.body.pos.x;
        r.run(10.0, BRAKES);
        let creep = r.body.pos.x - x3;
        let b = r.body;
        let total: f64 = loads.iter().sum();
        let sag = b.pos.z + j.gear.struts[0].pos.z;
        let (_, pitch, _) = b.att.euler();
        println!(
            "{}: sag {sag:.3} m, nose {:.1} %, pitch {:+.2}°, speed {:.4} m/s, then {:.1} mm in 10 s",
            j.name,
            100.0 * loads[0] / total,
            pitch.to_degrees(),
            b.speed(),
            creep * 1000.0
        );
        assert!(b.speed() < 0.01 && b.omega.length() < 0.01, "{}: {:?} {:?}", j.name, b.vel, b.omega);
        assert!(creep.abs() < 0.005, "{}: creeps {creep} m", j.name);
        let thrust = r.engine.thrust(&j.engine, 0.0, 0.0) * j.engines as f64;
        let n = j.gear.struts[0].pos;
        let share = 0.12 + thrust * (n.z - sag) / (total * (n.x - j.gear.struts[1].pos.x));
        assert!((sag - jets::STRUT_SAG).abs() < 0.01 && (loads[0] / total - share).abs() < 0.01, "{} {share}", j.name);
        assert!((total / (j.airframe.mass * iaf_flight::sixdof::G) - 1.0).abs() < 0.02);
    }
}

/// TP-1538's own F-16A and engine (the F100-PW-200 of the SAC's jet) at 29,253 lb, flown through its control system
/// (`SixDof`): `throttle` (1 maximum, 0.74 military) from a standing start, brakes released; at 170 kt (the
/// rotation with an air-to-air load, Falcon BMS forum, modern-iaf/docs/flight-model.md §9.10) the pilot pulls to
/// 12° of pitch (the take-off attitude 8–12°, T.O. 1F-16A-1 p. 2-20) and holds it until every wheel is off the
/// runway. Returns the ground roll (ft) and the lift-off speed (kt).
fn take_off(throttle: f32) -> (f64, f64) {
    take_off_jet(jets::tp1538().at_weight(29_253.0), throttle)
}

/// [`take_off`] for any jet `j`.
fn take_off_jet(j: Jet, throttle: f32) -> (f64, f64) {
    take_off_at(j, throttle, 170.0)
}

/// [`take_off_jet`] with the pull at `rotate_kt`.
fn take_off_at(j: Jet, throttle: f32, rotate_kt: f64) -> (f64, f64) {
    let mut f = flight(j, 0.0, 0.0, false);
    let x0 = f.state().position.y;
    let mut rotate = false;
    for _ in 0..60 * 60 {
        let s = f.state();
        rotate |= s.speed as f64 >= rotate_kt * KT;
        let pull = if rotate { (0.15 * (12.0 - s.pitch.to_degrees())).clamp(-1.0, 1.0) } else { 0.0 };
        let c = iaf_flight::Controls { throttle, stick_y: pull, gear_down: true, ..f.controls() };
        f.set_controls(iaf_flight::Controls { brakes: false, ..c });
        f.step(1.0 / 60.0);
        if !f.state().on_ground && rotate {
            break;
        }
    }
    let s = f.state();
    ((s.position.y - x0) / iaf_flight::sixdof::FT, s.speed as f64 / KT)
}

#[test]
fn take_off_roll_against_the_sac() {
    // USAF Standard Aircraft Characteristics, F-16A Block 1–15 (1984): ground roll 2,380 ft at maximum power and
    // 3,725 ft at intermediate (military), 29,253 lb with two AIM-9J and two 370 US gal tanks (as quoted by
    // migflug.com); the stores' drag left out. Tolerance ±10 %.
    for (throttle, sac) in [(1.0, 2_380.0), (0.74, 3_725.0)] {
        let (ft, kt) = take_off(throttle);
        println!(
            "TP-1538 F-16A, 29,253 lb, throttle {throttle}: lift-off at {kt:.0} kt after {ft:.0} ft (SAC {sac} ft)"
        );
        assert!((ft / sac - 1.0).abs() <= 0.1, "{throttle}: {ft}");
    }
}

#[test]
fn sim_jets_take_off_rolls_between_the_sacs() {
    // The four sim jets at full internal fuel, maximum power, the same technique as `take_off`. Their thrust to
    // weight (0.90–1.15) lies between the two USAF SAC rolls quoted by migflug.com: the F-16A's 2,380 ft at 0.69
    // (`take_off_roll_against_the_sac`) and the F-15C's 1,250 ft ground run at 45,713 lb with four AIM-7F (two
    // F100-PW-220, about 1.04). So does each roll (modern-iaf/docs/flight-model.md §9.10).
    for j in jets::all() {
        let (ft, kt) = take_off_jet(j, 1.0);
        println!("{}: lift-off at {kt:.0} kt after {ft:.0} ft ({:.0} m)", j.name, ft * FT);
        assert!((1_250.0..=2_380.0).contains(&ft), "{}: {ft} ft", j.name);
    }
}

#[test]
fn takeoff_reference_is_the_model_s_lift_off() {
    // The training course's reference take-off speed by weight (each sim jet's airframe.json `course.takeoff_kt`,
    // modern-iaf/docs/training.md §2) is the model's lift-off at military power with the pull from 110 kt to 12°: the
    // earliest it lifts (an earlier pull does not lift it sooner), so a pilot who rotates 10 kt before it lifts off
    // near it (lesson 2.1's `liftoff_speed_error`, ±15 kt). Within 5 kt at each of the table's weights.
    let planes = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../shared/extra/planes");
    let [barak, sufa, adir, raam] = jets::all();
    for (j, id) in [(barak, "f16"), (sufa, "f16i"), (adir, "f35i"), (raam, "f15i"), (jets::baz(), "f15c")] {
        let def: serde_json::Value =
            serde_json::from_str(&std::fs::read_to_string(planes.join(id).join("airframe.json")).unwrap()).unwrap();
        for p in def["course"]["takeoff_kt"].as_array().unwrap() {
            let (kg, kt) = (p[0].as_f64().unwrap(), p[1].as_f64().unwrap());
            let (_, lift) = take_off_at(j.at_weight(kg / 0.453_592_37), 0.74, 110.0);
            println!("{} at {kg} kg: lift-off {lift:.0} kt, the reference {kt} kt", j.name);
            assert!((lift - kt).abs() <= 5.0, "{} at {kg} kg: {lift} kt against {kt}", j.name);
        }
    }
}

#[test]
fn braking_to_a_stop() {
    // The Barak at 100 kt on the runway, idle, full brakes, stabilator neutral: it stops in a straight line. The
    // distance against the friction and the static idle thrust, v² / (2 (g (0.88 × braking + 0.02) − T/m)), the mains
    // braked: the aerodynamic drag shortens it, the wing's lift lengthens it. Tolerance ±25 %.
    let j = jets::all()[0];
    let v0 = 100.0 * KT;
    let mut r = Rig::on_runway(j, v0);
    r.body.pos.z += jets::STRUT_SAG; // on its static sag
    let mut t = 0.0;
    while r.body.vel.x > 0.05 && t < 60.0 {
        r.frame(BRAKES);
        t += 1.0 / 60.0;
    }
    let b = r.body;
    let idle = r.engine.thrust(&j.engine, 0.0, 0.0) / j.airframe.mass;
    let ideal =
        v0 * v0 / (2.0 * (iaf_flight::sixdof::G * (0.88 * iaf_flight::sixdof::gear::TYRES.braking + 0.02) - idle));
    println!(
        "Barak, 100 kt, full brakes: stopped in {:.0} m, {t:.1} s (friction and idle thrust {ideal:.0} m); drift {:.2} m",
        b.pos.x, b.pos.y
    );
    assert!((b.pos.x / ideal - 1.0).abs() <= 0.25 && b.pos.y.abs() < 0.5, "{}", b.pos.x);
}

// --- Stage (c): the control system, the whole flight -------------------------------------------------------------

use iaf_flight::sixdof::flight::{SixDof, approach_speed, level_trim, stall_speed};
use iaf_flight::{Envelope, Params, Start};

/// A 6-DoF flight of `jet` without flight data files (the envelope empty: no autopilot speeds).
fn flight(jet: Jet, alt_m: f64, speed: f64, airborne: bool) -> SixDof {
    let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
    let params = Params::from_section(ini.section("X").unwrap());
    let st = Start {
        position: Vec3::new(0.0, 0.0, alt_m),
        pitch: 0.0,
        roll: 0.0,
        heading: 0.0,
        velocity: Vec3::new(0.0, speed, 0.0),
        airborne,
        engine_on: true,
    };
    let mut f = SixDof::start(params, Envelope::parse(b""), jet, st);
    if !airborne {
        f.set_ground_height(alt_m as f32);
    }
    f
}

fn fly_for(f: &mut SixDof, secs: f64, mut ctl: impl FnMut(&SixDof) -> iaf_flight::Controls) {
    for _ in 0..(secs * 60.0).round() as usize {
        let c = ctl(f);
        f.set_controls(c);
        f.step(1.0 / 60.0);
    }
}

#[test]
fn the_raam_keeps_its_radar_altitude_when_the_steering_drops() {
    let mut f = flight(jets::all()[3], 3048.0, 180.0, true);
    assert!(f.f15_ap(3, 0.0), "radar altitude hold");
    assert!(f.f15_ap(2, 0.0), "coupled on top of it");
    assert!(f.f15_ap(1, 0.0) && f.f15_ap_ralt(), "the coupling dropped: the altitude stays");
    // The gear handle down drops the autopilot; handle up, a new engagement is taken.
    fly_for(&mut f, 0.1, |_| iaf_flight::Controls { gear_down: true, ..Default::default() });
    assert!(!f.f15_ap_on(), "dropped");
    fly_for(&mut f, 0.1, |_| Default::default());
    assert!(f.f15_ap(1, 0.0), "engaged again");
}

#[test]
fn control_system_holds_one_g_and_its_limits() {
    // Neutral stick: the g command holds 1 g, so the jet holds its height (the Barak, 350 kt, 10,000 ft, 60 s).
    // Full aft stick: the g command stops at 8 g incremental (figure 62(a)'s limit). At 200 kt the α limiter holds α
    // near 25° (figure 63, T.O. 1F-16A-1 figure 1-44: 1 g left at 25°). (First written as "reaches 9 ± 0.5 g at
    // 450 kt": there a 9 g pull needs α ≈ 21°, the limiter takes 2 g away, 7.6 g, figure 63's design; 2026-11-03.
    // TP-1538's integrator then reached 8.4 g in 6 s at 550 kt; the g command region's integrator since F3.)
    let barak = jets::all()[0];
    let mut f = flight(barak, 3048.0, 350.0 * KT, true);
    let c0 = f.controls();
    fly_for(&mut f, 60.0, |_| c0);
    let s = f.state();
    println!(
        "Barak, neutral stick 60 s: height {:+.1} m, g {:.2}, {:.0} kt",
        s.position.z - 3048.0,
        s.g,
        s.speed as f64 / KT
    );
    assert!((s.position.z - 3048.0).abs() < 60.0, "{}", s.position.z);

    // Below 15° α the F-16 is a g command system and pulls 9 g (T.O. 1F-16A-1 figure 1-44, "Commanded pitch
    // responses are in g increments per stick force for AOA below 15 degrees"); a modern fly-by-wire fighter reaches
    // "a bit over nine Gs in about one and a half seconds" (van Patten 1991): 9 g within 1.5 s + 50 %; on the limiter it stays
    // under the 9.5 g the manual counts as an over-g. Each of the three F-16-limited jets, 550 kt, 10,000 ft.
    for (i, jet) in jets::all().iter().take(3).enumerate() {
        let mut f = flight(*jet, 3048.0, 550.0 * KT, true);
        let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
        let (mut peak, mut t9, mut t) = (0.0f32, f64::NAN, 0.0);
        fly_for(&mut f, 6.0, |s| {
            let g = s.state().g;
            peak = peak.max(g);
            if g >= 9.0 && t9.is_nan() {
                t9 = t;
            }
            t += 1.0 / 60.0;
            full
        });
        println!("jet {i}, full pull at 550 kt: 9 g after {t9:.2} s, peak {peak:.2} g");
        assert!(t9 <= 2.25 && peak < 9.5, "jet {i}: {t9} s, {peak} g");
    }
    // The corner: 9 g at 440 KIAS, 10,000 ft (the F-16A's "330 KIAS to 440 KIAS", Plaehn); 440 KCAS there is
    // 512 KTAS (σ 0.738).
    let mut f = flight(barak, 3048.0, 512.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let mut peak: f32 = 0.0;
    fly_for(&mut f, 4.0, |s| {
        peak = peak.max(s.state().g);
        full
    });
    println!("Barak, full pull at 440 KCAS, 10,000 ft: peak {peak:.2} g");
    assert!(peak >= 9.0, "{peak}");

    let mut f = flight(barak, 3048.0, 200.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let mut amax: f32 = 0.0;
    fly_for(&mut f, 6.0, |s| {
        amax = amax.max(s.state().alpha.to_degrees());
        full
    });
    println!("Barak, full pull at 200 kt: α peaks at {amax:.1}°");
    assert!((amax - 25.0).abs() < 3.0, "{amax}");
}

/// Seconds to bank `deg` from wings level under full right stick, from the flight as it is.
fn roll_time(f: &mut SixDof, deg: f32, hold: iaf_flight::Controls) -> f32 {
    let c = iaf_flight::Controls { stick_x: 1.0, ..hold };
    let (mut t, mut turned, mut last) = (0.0f32, 0.0f32, f.state().roll);
    while turned < deg.to_radians() && t < 15.0 {
        f.set_controls(c);
        f.step(1.0 / 60.0);
        let r = f.state().roll;
        turned += (r - last + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
        last = r;
        t += 1.0 / 60.0;
    }
    t
}

#[test]
fn table_v_roll_times() {
    // TP-1538 Table V (printed p. 92), control system A: full lateral stick from 1 g flight at α = 25°, 30,000 ft
    // (Table II, p. 44): bank 90° in 2.6 s, 180° in 3.8 s. TP-1538's own jet at full power; the stick that holds
    // α 25° for 3 s, then held while the stick goes fully right. Tolerance ±30 %, set before the run (the roll command's
    // shaping, the notch filter and the differential tail are left out, §9.11).
    let jet = jets::tp1538();
    // The speed of a 1 g trim at α 25° (flap down, stabilator for Cm = 0), and the stick that holds it: at a
    // steady α the g command equals the limiter's two branches, 0.322 (25 − 15) + (25 − 20.4) = 7.82 g, which
    // figure 62(e)'s gradient gives at 140.5 N of pull (0.78 of the 180 N stick).
    let cm = |dh: f64| coeffs(25.0, dh, 25.0, &jet.airframe).cm;
    let (mut lo, mut hi) = (-25.0, 25.0);
    for _ in 0..50 {
        let mid = 0.5 * (lo + hi);
        if cm(mid) > 0.0 { lo = mid } else { hi = mid }
    }
    let c = coeffs(25.0, lo, 25.0, &jet.airframe);
    let cl = c.cx * 25f64.to_radians().sin() - c.cz * 25f64.to_radians().cos();
    let v = (2.0 * jet.airframe.mass * iaf_flight::sixdof::G / (rho(9144.0) * jet.airframe.s * cl)).sqrt();
    let stick = (35.0 + (7.82 - 0.4) / ((10.6 - 0.4) / 145.0)) / 180.0;
    let start = |v: f64| {
        let mut f = flight(jet, 9144.0, v, true);
        let c = iaf_flight::Controls { stick_y: stick as f32, throttle: 1.0, ..f.controls() };
        fly_for(&mut f, 3.0, |_| c);
        (f, c)
    };
    let (mut f, c) = start(v);
    let a = f.state().alpha.to_degrees();
    let t90 = roll_time(&mut f, 90.0, c);
    let (mut f, c) = start(v);
    let t180 = roll_time(&mut f, 180.0, c);
    println!(
        "TP-1538 F-16, α {a:.1}° at {:.0} kt TAS, 30,000 ft: 90° in {t90:.2} s (2.6), 180° in {t180:.2} s (3.8)",
        v / KT
    );
    assert!((t90 / 2.6 - 1.0).abs() <= 0.3 && (t180 / 3.8 - 1.0).abs() <= 0.3, "{t90} {t180}");
}

#[test]
fn bad_frames_and_fuel() {
    // A NaN or negative frame changes nothing; the fuel burns at the engine's TSFC (the Sufa at military, sea level,
    // from a standstill on the brakes (military thrust overcomes them; it rolls): 0.76 lb/lbf/h × 17,800 lbf ≈
    // 13,500 lb/h, the F-16I REAL row's).
    let mut f = flight(jets::all()[1], 0.0, 0.0, false);
    let s0 = f.state();
    f.step(f64::NAN);
    f.step(-1.0);
    assert_eq!(f.state().time, s0.time);
    let hold = iaf_flight::Controls { throttle: 0.74, brakes: true, gear_down: true, ..f.controls() };
    fly_for(&mut f, 10.0, |_| hold);
    let a = f.state().fuel_kg;
    fly_for(&mut f, 10.0, |_| hold);
    let pph = (a - f.state().fuel_kg) as f64 / 10.0 * 3600.0 / iaf_flight::sixdof::LB;
    println!("Sufa, military on the brakes: {pph:.0} lb/h, moved {:.2} m", f.state().position.y);
    assert!((pph / 13_500.0 - 1.0).abs() < 0.03, "{pph}");
}

#[test]
#[ignore = "plot data, not a check: cargo test -p iaf-flight --test sixdof plot_data -- --ignored --nocapture"]
fn plot_data() {
    // CSV for the pictures (modern-iaf/docs/flight-model.md §9.14): Cm(α) at δh −25 / 0 / +25° with the flap down
    // (TP-1538 figure 10's trims), and the Table V roll's bank angle against time.
    for a in (0..=90).map(|a| a as f64) {
        let cm = |dh: f64| coeffs(a, dh, 25.0, &AF).cm;
        println!("CM,{a},{:.5},{:.5},{:.5}", cm(-25.0), cm(0.0), cm(25.0));
    }
    let jet = jets::tp1538();
    let cm = |dh: f64| coeffs(25.0, dh, 25.0, &jet.airframe).cm;
    let (mut lo, mut hi) = (-25.0, 25.0);
    for _ in 0..50 {
        let mid = 0.5 * (lo + hi);
        if cm(mid) > 0.0 { lo = mid } else { hi = mid }
    }
    let c = coeffs(25.0, lo, 25.0, &jet.airframe);
    let cl = c.cx * 25f64.to_radians().sin() - c.cz * 25f64.to_radians().cos();
    let v = (2.0 * jet.airframe.mass * iaf_flight::sixdof::G / (rho(9144.0) * jet.airframe.s * cl)).sqrt();
    let mut f = flight(jet, 9144.0, v, true);
    let hold = iaf_flight::Controls { stick_y: 0.78, throttle: 1.0, ..f.controls() };
    fly_for(&mut f, 3.0, |_| hold);
    let roll = iaf_flight::Controls { stick_x: 1.0, ..hold };
    let (mut turned, mut last) = (0.0f32, f.state().roll);
    for i in 0..=360 {
        if i % 6 == 0 {
            println!("ROLL,{:.3},{:.2}", i as f32 / 60.0, turned.to_degrees());
        }
        f.set_controls(roll);
        f.step(1.0 / 60.0);
        let r = f.state().roll;
        turned += (r - last + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
        last = r;
    }
}

#[test]
fn fuel_tanks_and_a_dead_engine() {
    // Drop tanks fill at the start (as the original's FUN_005a8980 and the start's fill); the jettison sets the fuel
    // and drops the external tanks (the internal ones keep their size: the 6-DoF's tanks, sixdof/fuel.rs). A dead engine gives no thrust at any Mach: gliding with neutral stick, the control system
    // holds 1 g of specific force (no thrust in it).
    let mut f = flight(jets::all()[1], 0.0, 0.0, false);
    let internal = f.internal_fuel_kg();
    f.set_fuel_capacity(1000.0, 0.0);
    assert!(
        (f.state().fuel_kg - (internal + 1000.0)).abs() < 1e-3
            && (f.fuel_capacity_kg() - (internal + 1000.0)).abs() < 1e-3
    );
    f.set_fuel(500.0);
    assert!((f.state().fuel_kg - 500.0).abs() < 1e-3 && (f.fuel_capacity_kg() - internal).abs() < 1e-2);

    let mut f = flight(jets::all()[0], 3048.0, 300.0 * KT, true);
    f.engine_off();
    let c = f.controls();
    fly_for(&mut f, 30.0, |_| c);
    let s = f.state();
    println!(
        "dead engine, 30 s glide: {:.2} g, {:.0} kt, thrust {:.0} N, sink {:.1} m/s",
        s.g,
        s.speed as f64 / KT,
        s.thrust_n,
        -s.velocity[2]
    );
    assert!((s.g - 1.0).abs() < 0.05 && s.thrust_n == 0.0, "{} {}", s.g, s.thrust_n);
}

#[test]
fn the_ejection_stops_the_engine_by_its_phase() {
    // The ejection (`set_engine_on(false)`, `engine_off`) stops a running engine: it winds down and its phase no
    // longer reads "running", so the 3D cockpit's ENGINE and HYD/OIL cautions light (statemachines audit #12).
    for stop in [SixDof::engine_off as fn(&mut SixDof), |f: &mut SixDof| f.set_engine_on(false)] {
        let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
        assert_eq!(f.start_phase(), "running");
        stop(&mut f);
        let c = f.controls();
        fly_for(&mut f, 2.0, |_| c);
        assert!(!f.engine_on && f.start_phase() == "rundown", "{}", f.start_phase());
    }
}

#[test]
fn an_empty_tank_flames_the_engine_out() {
    // The last fuel burnt in flight: the engine flames out and winds down (no idle RPM), its generators leave the
    // buses (the displays' power 2 falls to the battery's 1), and it stays stopped.
    let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
    f.set_fuel(2.0);
    let c = iaf_flight::Controls { throttle: 0.74, ..f.controls() };
    assert_eq!((f.start_phase(), f.power()), ("running", 2));
    fly_for(&mut f, 60.0, |_| c);
    let s = f.state();
    println!("empty tank, 60 s: {} RPM {:.1}, power {}, thrust {:.0} N", f.start_phase(), s.rpm, f.power(), s.thrust_n);
    assert!(s.fuel_kg == 0.0 && s.thrust_n == 0.0);
    f.set_engine_on(true); // the 1998 game's throttle keys: nothing to light
    assert!(f.start_phase() != "running");
    assert!(
        f.start_phase() != "running" && s.rpm < 20.0 && f.power() == 1,
        "{} {} {}",
        f.start_phase(),
        s.rpm,
        f.power()
    );
}

#[test]
fn top_speeds_meet_the_published_figures() {
    // The wave-drag fit's pin (§9.15): each jet's level top speed at its reference weight within 5 % of the figure it
    // was fit to. Sea level: the F-16s' Mach 1.2, the MiG-29A's 1,500 km/h (1.225). 40,000 ft: the F-16s' 2.0, the
    // Adir's 1.6, the MiG-29A's 2.3. The Ra'am's are the TO's envelope on its -220s (`raam_flies_the_f15e_figures`):
    // printed here.
    let mach = |j: &Jet, alt: f64| iaf_flight::sixdof::flight::top_speed(j, alt, 0.0) / air(alt as f32).sound as f64;
    let hi = 40_000.0 * iaf_flight::sixdof::FT;
    let [barak, sufa, adir, raam] = jets::all();
    let mig = jets::mig29a();
    println!("{}: Mach {:.2} at sea level, {:.2} at 40,000 ft", raam.name, mach(&raam, 0.0), mach(&raam, hi));
    for (j, sl, high) in [(barak, Some(1.2), 2.0), (sufa, Some(1.2), 2.0), (adir, None, 1.6), (mig, Some(1.225), 2.3)] {
        let (m0, m40) = (mach(&j, 0.0), mach(&j, hi));
        println!("{}: Mach {m0:.2} at sea level, {m40:.2} at 40,000 ft", j.name);
        assert!((m40 / high - 1.0).abs() <= 0.05, "{} {m40}", j.name);
        if let Some(m) = sl {
            assert!((m0 / m - 1.0).abs() <= 0.05, "{} {m0}", j.name);
        }
    }
}

#[test]
#[ignore = "the wave-drag fit, run once: cargo test --release -p iaf-flight --test sixdof fit_wave -- --ignored --nocapture"]
fn fit_wave_drag() {
    // Each jet's (w, k) so that its level top speed at its reference weight meets the published figures (§9.15):
    // w from the sea-level figure (only w acts below Mach 1.2), then k from the 40,000 ft one. The Ra'am has no
    // sea-level figure, and the Adir's 700 kt is the F-35A's placard (its 40,000 ft Mach 1.6 is the
    // thrust-limited figure, inferred): both take the Barak's k, w from 40,000 ft.
    let mach = |j: &Jet, alt: f64| iaf_flight::sixdof::flight::top_speed(j, alt, 0.0) / sound(alt);
    let bisect = |lo: f64, hi: f64, f: &dyn Fn(f64) -> f64| {
        // f decreasing in x; the root of f(x) = 0.
        let (mut lo, mut hi) = (lo, hi);
        for _ in 0..40 {
            let mid = 0.5 * (lo + hi);
            if f(mid) > 0.0 { lo = mid } else { hi = mid }
        }
        0.5 * (lo + hi)
    };
    let hi_alt = 40_000.0 * iaf_flight::sixdof::FT;
    let mut barak_k = 0.0;
    let [barak, sufa, adir, _] = jets::all();
    for (i, (mut j, sl, high)) in
        [(barak, Some(1.2), 2.0), (sufa, Some(1.2), 2.0), (adir, None, 1.6), (jets::mig29a(), Some(1.225), 2.3)]
            .into_iter()
            .enumerate()
    {
        let k = if sl.is_none() { barak_k } else { 0.0 };
        let w = match sl {
            Some(m) => bisect(0.0, 0.2, &|w| mach(&Jet { wave_drag: (w, k), ..j }, 0.0) - m),
            None => bisect(0.0, 0.3, &|w| mach(&Jet { wave_drag: (w, k), ..j }, hi_alt) - high),
        };
        let k =
            if sl.is_some() { bisect(-3.0, 6.0, &|k| mach(&Jet { wave_drag: (w, k), ..j }, hi_alt) - high) } else { k };
        if i == 0 {
            barak_k = k;
        }
        j.wave_drag = (w, k);
        println!(
            "{}: w {w:.4} k {k:.3}: Mach {:.3} at SL, {:.3} at 40,000 ft",
            j.name,
            mach(&j, 0.0),
            mach(&j, hi_alt)
        );
    }
}

#[test]
fn a_cold_jet_starts_by_its_start_command() {
    // Stopped on the ground (its systems still up): no RPM; the start command runs the sequence from the beginning
    // (modern-iaf/docs/training.md §7): the Sufa idles after 35 s with its displays up, braked in place.
    // set_engine_on keeps the original's meaning: on / off at once, the power unchanged.
    let mut f = flight(jets::all()[1], 0.0, 0.0, false);
    f.engine_off();
    let c = f.controls();
    fly_for(&mut f, 120.0, |_| c);
    assert!(!f.engine_on && f.state().rpm == 0.0 && f.start_phase() == "off");
    f.start_engine();
    fly_for(&mut f, 20.0, |_| c);
    let s = f.state();
    assert!(!f.engine_on && (20.0..30.0).contains(&s.rpm) && f.power() == 1, "{} {}", s.rpm, f.power());
    fly_for(&mut f, 16.0, |_| c);
    let s = f.state();
    assert!(f.engine_on && s.rpm == 60.0 && f.power() == 2 && f.avionics(), "{} {}", s.rpm, f.power());
    assert!(s.speed < 0.5, "braked: {} m/s", s.speed);
    f.set_engine_on(false);
    fly_for(&mut f, 1.0, |_| c);
    assert!(!f.engine_on && f.start_phase() == "rundown" && f.state().rpm > 0.0);
    f.set_engine_on(true);
    assert!(f.engine_on && f.power() == 2 && f.avionics());
}

// --- The trailing-edge flaps (flight-model.md §9.16) -------------------------------------------------------------

/// A steady 3° approach at α `alpha` (deg), gear down and the speed brakes at `dsb` (43°: T.O. GR1F-16CJ-1's landing
/// pattern), the trailing-edge flaps at `dtef`: (calibrated speed kt, stabilator deg, CL). Sea level; the thrust along
/// the body x axis balances the drag; the leading-edge flap on its schedule.
fn approach(jet: &Jet, alpha: f64, dtef: f64, dsb: f64) -> (f64, f64, f64) {
    let (v, dh, cl) = iaf_flight::sixdof::flight::approach_speed(jet, 0.0, alpha, 3.0, dtef, dsb);
    (v / KT, dh, cl)
}

#[test]
fn flaps_with_the_gear_handle() {
    // The schedule (T.O. GR1F-16CJ-1 p. 1-120): 20° below 240 kt, retracted by 370 kt, up with the handle up.
    assert_eq!(jets::tef_schedule(true, 200.0, 20.0), 20.0);
    assert_eq!(jets::tef_schedule(true, 305.0, 20.0), 10.0);
    assert_eq!(jets::tef_schedule(true, 400.0, 20.0), 0.0);
    assert_eq!(jets::tef_schedule(false, 150.0, 20.0), 0.0);
    // The approach at 13° α: the flaps add their lift (TEF_CL, less the stabilator's share of trimming their
    // nose-down moment) and slow the approach by the square root of the lift ratio.
    let barak = jets::all()[0].at_weight(19_100.0 + 500.0);
    let (v0, dh0, cl0) = approach(&barak, 13.0, 0.0, 43.0);
    let (v1, dh1, cl1) = approach(&barak, 13.0, 20.0, 43.0);
    println!(
        "Barak 19,600 lb, 13° α, gear down, speed brakes 43°: flaps up {v0:.1} kt (δh {dh0:.2}°, CL {cl0:.3}), flaps 20° \
         {v1:.1} kt (δh {dh1:.2}°, CL {cl1:.3})"
    );
    assert!(cl1 - cl0 > 0.09 && cl1 - cl0 < 0.122, "trimmed lift increment {}", cl1 - cl0);
    assert!(dh1 < dh0 - 1.0, "nose-down moment: δh {dh0} → {dh1}");
    assert!(v0 - v1 > 4.0 && v0 - v1 < 10.0, "{v0} → {v1}");
    // In flight: the flaps follow the handle at the gear's pace and stay up with it.
    let mut f = flight(barak, 1000.0, 150.0 * KT, true);
    assert_eq!(f.surfaces().dtef, 0.0);
    let down = iaf_flight::Controls { throttle: 0.6, gear_down: true, ..Default::default() };
    fly_for(&mut f, 1.0, |_| down);
    let d = f.surfaces().dtef;
    assert!(d > 4.0 && d < 9.0, "after 1 s: {d}");
    fly_for(&mut f, 3.0, |_| down);
    assert_eq!(f.surfaces().dtef, 20.0);
    let up = iaf_flight::Controls { gear_down: false, ..down };
    fly_for(&mut f, 4.0, |_| up);
    assert_eq!(f.surfaces().dtef, 0.0);
    // ALT FLAPS at EXTEND lowers them with the handle up, at NORM they come up again.
    fly_for(&mut f, 4.0, |_| iaf_flight::Controls { flaps: 1.0, ..up });
    assert_eq!(f.surfaces().dtef, 20.0);
    fly_for(&mut f, 4.0, |_| up);
    assert_eq!(f.surfaces().dtef, 0.0);
}

#[test]
fn approach_speed_against_the_manual() {
    // T.O. GR1F-16CJ-1, figure 2-3 (p. 2-25): final approach at 13° α, GE129 engine, C 136 kt and D 138 kt at the
    // basic operating weight plus full ammunition, + 4 kt per 1,000 lb of fuel / stores, + 8 kt at 11° α, ±5 kt by
    // c.g. The weights (p. 1-7): with pilot, oil, full ammunition and two tip AIM-120 (2 × 346 lb: 157 kg each,
    // docs/real-weapons.md; the basic operating weight taken without them: inferred), no fuel: C 21,000 lb, D PX II 21,600 lb, D PX III 21,900 lb. Gear down, speed brakes 43°.
    let missiles = 2.0 * 157.0 / 0.453_592_37 / 1000.0 * 4.0;
    for (weight, manual) in [(21_000.0, 136.0), (21_600.0, 138.0), (21_900.0, 138.0)] {
        let jet = jets::all()[0].at_weight(weight);
        let (v13, v11) = (approach(&jet, 13.0, 20.0, 43.0).0, approach(&jet, 11.0, 20.0, 43.0).0);
        let m = manual + missiles;
        println!("{weight} lb: 13° α {v13:.1} kt, 11° α {v11:.1} kt (T.O. GR1F-16CJ-1: {m:.1}, {:.1})", m + 8.0);
        assert!((v13 - m).abs() <= 5.0, "{weight} lb, 13°: {v13} against {m}");
        assert!((v11 - m - 8.0).abs() <= 5.0, "{weight} lb, 11°: {v11} against {}", m + 8.0);
    }
}

#[test]
fn stores_drag_follows_the_drag_index() {
    // Two 370 gal tanks (modern-iaf/data/db/weapons/tank-370.json's drag index, §9.18) cost each jet the same drag
    // force at the same speed: q̄ × the F-16's 300 ft² × the index × 10⁻⁴ × the store curve's factor at that Mach,
    // whatever its own wing. The Sufa's top speed and its cruise fuel flow follow.
    use iaf_flight::sixdof::flight::top_speed;
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/db/weapons/tank-370.json");
    let tank: serde_json::Value = serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap();
    let di = tank["drag"].as_f64().unwrap();
    assert!(di > 10.0, "a 370 gal tank's index: {di}");
    let cd = 2.0 * di * 1e-4;
    let (alt, v) = (10_000.0 * FT, 400.0 * KT);
    let qbar = 0.5 * rho(alt) * v * v;
    let mach = v / air(alt as f32).sound as f64;
    let [barak, sufa, adir, raam] = jets::all();
    for j in [barak, sufa, adir, raam] {
        let want = qbar * jets::DI_AREA * cd * jets::at_mach(j.stores_mach.unwrap(), mach);
        let clean = level_trim(&j, &j.airframe, alt, v, 0.0);
        let tanks = level_trim(&j, &j.airframe, alt, v, cd);
        let d = tanks.thrust_needed - clean.thrust_needed;
        println!("{}: +{d:.0} N (want {want:.0}) at 400 kt, 10,000 ft", j.name);
        assert!((d / want - 1.0).abs() < 0.03, "{}: {d} against {want}", j.name);
    }
    let sound = air(0.0).sound as f64;
    let (m0, m1) = (top_speed(&sufa, 0.0, 0.0) / sound, top_speed(&sufa, 0.0, cd) / sound);
    println!("Sufa at sea level: Mach {m0:.3} clean, {m1:.3} with two 370 gal tanks");
    assert!(m1 < m0 - 0.01, "{m0} {m1}");
    let ff = |t: f64| Engine { power: 0.0 }.fuel_flow(&sufa.engine, t, v / air(alt as f32).sound as f64, alt);
    let (f0, f1) = (
        ff(level_trim(&sufa, &sufa.airframe, alt, v, 0.0).thrust_needed),
        ff(level_trim(&sufa, &sufa.airframe, alt, v, cd).thrust_needed),
    );
    println!("Sufa cruise fuel flow: {f0:.3} → {f1:.3} kg/s");
    assert!(f1 > f0 * 1.05, "{f0} {f1}");
}

#[test]
fn ground_effect_and_gusts_from_the_shared_functions() {
    // Ground effect (iaf_flight::near_ground, reborn's Better physics functions): the Barak at 8° α, its wing 1.7 m
    // above the runway, has the Helmbold factor × the lift it has far from the ground (×1.06 at A 3.0) and a
    // better lift / drag; five spans up nothing changes.
    let barak = jets::all()[0];
    let c = Controls { engine_on: false, gear_down: false, ..BRAKES };
    let lift_drag = |h: f64| {
        let b = trimmed_body(70.0, 10.0, 8.0);
        let (f, _, _) = barak.forces(&b, &c, &Engine::default(), -10.0 + h, &Anchors::default());
        let (sa, ca) = 8f64.to_radians().sin_cos();
        (-f.z * ca + f.x * sa, -f.x * ca - f.z * sa)
    };
    let ((l0, d0), (l1, d1)) = (lift_drag(1.0e4), lift_drag(1.7));
    let k = iaf_flight::near_ground::lift_factor(1.7, barak.airframe.b as f32, barak.airframe.s as f32) as f64;
    println!("ground effect at 1.7 m: lift ×{:.3} (Helmbold ×{k:.3}), drag ×{:.3}", l1 / l0, d1 / d0);
    assert!((l1 / l0 - k).abs() < 1e-6 && k > 1.04, "{} {k}", l1 / l0);
    assert!(d1 / l1 < 0.99 * d0 / l0, "{d0} {d1}");
    assert_eq!(lift_drag(5.0 * barak.airframe.b), lift_drag(1.0e4));
    // Gusts: hands-off at 300 m, the g wanders with a 20 kt wind and holds still in calm air.
    let spread = |kt: f32| {
        let mut f = flight(barak, 300.0, 180.0, true);
        f.set_wind(kt, 270.0);
        let g: Vec<f64> = (0..1200)
            .map(|_| {
                f.set_controls(iaf_flight::Controls { throttle: 0.74, ..f.controls() });
                f.step(1.0 / 60.0);
                f.state().g as f64
            })
            .skip(300)
            .collect();
        let m = g.iter().sum::<f64>() / g.len() as f64;
        (g.iter().map(|x| (x - m).powi(2)).sum::<f64>() / g.len() as f64).sqrt()
    };
    let (calm, windy) = (spread(0.0), spread(20.0));
    println!("g spread hands-off at 300 m: calm {calm:.4}, 20 kt {windy:.4}");
    assert!(calm < 0.01 && windy > 3.0 * calm.max(0.003), "{calm} {windy}");
}

#[test]
fn one_heavy_wing_rolls_and_the_trim_holds_it() {
    // One Mk 84 (925 kg) 2.9 m out on the right wing (inferred arm), the game's `roll_moment`: hands-off the Sufa rolls
    // right; a roll trim within its authority (reborn's rocker and ±66.8 deg/s, aircraft::step_roll_trim) holds the
    // wings level.
    let sufa = jets::all()[1];
    let run = |trim_s: f32| {
        let mut f = flight(sufa, 3000.0, 350.0 * KT, true);
        f.set_stores(925.0, 0.0, 0.0);
        f.set_stores_moment(925.0 * 2.9, 0.0);
        f.trim_roll(-1.0, trim_s);
        let mil = |f: &SixDof| iaf_flight::Controls { throttle: 0.74, stick_x: 0.0, ..f.controls() };
        fly_for(&mut f, 4.0, mil);
        let r1 = f.state().roll.to_degrees();
        fly_for(&mut f, 1.0, mil);
        (f.state().roll.to_degrees(), f.state().roll.to_degrees() - r1)
    };
    // The authority is the F-16's for every 6-DoF jet (its control law): a long rocker stops at 66.8 / 308.
    for jet in jets::all() {
        let mut f = flight(jet, 3000.0, 350.0 * KT, true);
        f.trim_roll(1.0, 100.0);
        assert!((f.roll_trim() - 66.8 / 308.0).abs() < 1e-6, "{}", f.roll_trim());
    }
    let (rolled, _) = run(0.0);
    // The trim that holds the wings level after 5 s, by bisection on the rocker's hold (full authority in 2.17 s).
    let (mut lo, mut hi) = (0.0f32, 66.8 / 308.0 / 0.1);
    for _ in 0..20 {
        let mid = 0.5 * (lo + hi);
        if run(mid).0 > 0.0 { lo = mid } else { hi = mid }
    }
    let held = run(hi).0;
    println!("hands-off, 5 s: rolled {rolled:+.1}°; trimmed ({:.3} stick of ±0.217) {held:+.1}°", -0.1 * hi);
    assert!(rolled > 3.0 && held.abs() < 1.5 && hi < 0.99 * 66.8 / 308.0 / 0.1, "{rolled} {held} {hi}");
}

#[test]
fn a_tank_rolls_while_it_holds_fuel_and_its_drag_yaws() {
    // One 370 gal tank on the right wing (its full-fuel moment, `stores.rs` `tank_moment`, 2.9 m out, inferred arm):
    // full, it rolls the Sufa hands-off; with the external fuel gone (`aircraft::tank_share` 0) it does not.
    let sufa = jets::all()[1];
    let tank_kg = 1120.0; // tank-370.json
    let run = |fuel_left: bool, di_right: f32| {
        let mut f = flight(sufa, 3000.0, 350.0 * KT, true);
        f.set_fuel_capacity(tank_kg, 0.0);
        if !fuel_left {
            f.set_fuel(f.internal_fuel_kg());
        }
        f.set_stores(0.0, 0.0, di_right);
        f.set_stores_moment(0.0, tank_kg * 2.9);
        let mil = |f: &SixDof| iaf_flight::Controls { throttle: 0.8, stick_x: 0.0, ..f.controls() };
        fly_for(&mut f, 3.0, mil);
        (f.state().roll.to_degrees(), f.state().beta.to_degrees())
    };
    let ((full, _), (empty, _)) = (run(true, 0.0), run(false, 0.0));
    // The tank's drag (tank-370.json: DI 19.1) on the right yaws the nose right: the air meets it from the left, β < 0.
    let (_, beta) = run(false, 19.1e-4);
    println!("one right tank, 3 s hands-off: full {full:+.1}°, empty {empty:+.1}°; its drag: β {beta:+.2}°");
    assert!(full > 3.0 && empty.abs() < 0.3 && beta < -0.05, "{full} {empty} {beta}");
}

#[test]
fn systems_damage_as_the_original_reads_it() {
    // The original's flags (docs/damage.md §5.2) through aircraft::damage_bits / stick_authority on the Sufa at
    // 350 kt, 3,000 m: engine (2) no thrust, afterburner (8) the throttle at military, the fuel leak (10) a quarter of
    // FuelFlowAtMaxThrust on top, hydraulics (18) a quarter of the stick's roll, flight controls (24) none.
    let sufa = jets::all()[1];
    // 4 s: the engine past its afterburner's light-off. The roll command's gradient is not linear in the stick
    // (`ROLL_GRADIENT`), so a quarter stick rolls less than a quarter as far.
    let fly = |flag: Option<u32>, throttle: f32, stick_x: f32, twin: bool| {
        let mut f = flight(sufa, 3000.0, 350.0 * KT, true);
        f.set_damage(flag.map_or(0, |n| 1 << n), twin);
        let fuel0 = f.state().fuel_kg;
        let secs = if stick_x == 0.0 { 4.0 } else { 1.0 };
        fly_for(&mut f, secs, |f| iaf_flight::Controls { throttle, stick_x, ..f.controls() });
        let p = f.state().roll.to_degrees();
        (f.state().thrust_n, fuel0 - f.state().fuel_kg, p, f.params.fuel_flow_max)
    };
    let (max, burn, _, ff_max) = fly(None, 1.0, 0.0, false);
    let (dead, _, _, _) = fly(Some(2), 1.0, 0.0, false);
    let (no_ab, _, _, _) = fly(Some(8), 1.0, 0.0, false);
    let (mil, _, _, _) = fly(None, 0.74, 0.0, false);
    let (_, leak, _, _) = fly(Some(10), 1.0, 0.0, false);
    let ((_, _, roll, _), (_, _, hyd, _), (_, _, fc, _)) =
        (fly(None, 0.74, 0.5, false), fly(Some(18), 0.74, 0.5, false), fly(Some(24), 0.74, 0.5, false));
    println!(
        "thrust {max:.0} / dead {dead:.0} / no AB {no_ab:.0} (mil {mil:.0}); leak {:.2} kg in 4 s; roll 1 s {roll:.1}° / hyd {hyd:.1}° / FC {fc:.1}°",
        leak - burn
    );
    assert!(dead < 1.0 && (no_ab - mil).abs() < 0.02 * mil && no_ab < 0.8 * max, "{dead} {no_ab} {mil} {max}");
    // A twin's left engine dead (flag 2, twin): half the thrust.
    let (half, _, _, _) = fly(Some(2), 1.0, 0.0, true);
    assert!((half - 0.5 * max).abs() < 0.02 * max, "{half} {max}");
    assert!((leak - burn - 4.0 * 0.25 * ff_max).abs() < 0.1 * ff_max, "{leak} {burn} {ff_max}");
    assert!(roll > 10.0 && hyd > 0.5 && hyd < roll / 3.0 && fc.abs() < 1.0, "{roll} {hyd} {fc}");
}

#[test]
fn f16s_roll_at_the_shared_figure() {
    // Finish list F2: the Barak and the Sufa command the production F-16's roll (`data_set::F16_ROLL`, the figure
    // reborn's Real F-16 rows read): 240 deg/s clean at 688 deg/s² onset, the flaperons at 62 deg/s within 20° down /
    // 23° up. Full right stick from wings level at 10,000 ft, military, 2 s: the steady rate (1.5–2 s) and the peak
    // within 5 % of the figure; the time to 90° (2026-11-16, the command ramped at 688 deg/s² as reborn's roll channel:
    // 0.80 / 0.85 s at 350 kt, 0.65 / 0.68 s at 480 kt; the flaperons' 62 deg/s and TP-1538's roll power hold the
    // jet's onset to 420–800 deg/s², so it lags the command's 0.55 s). The real jet's reference is MIL-STD-1797's Level 1,
    // 90° in at most 1.0 s (NASA/TP-2004-212046 figure 10; modern-iaf/docs/flight-model.md §9.13): every bound below
    // is inside it.
    let fig = iaf_flight::data_set::F16_ROLL;
    // The Adir (2) flies the same figure (`data_set::F35I.roll`, inferred: finish list F23); its 90° times are bounds
    // for its larger inertia (inferred, not a source).
    for (jet, kt, t90_max) in
        [(0, 350.0, 0.82), (0, 480.0, 0.67), (1, 350.0, 0.87), (1, 480.0, 0.70), (2, 350.0, 0.95), (2, 480.0, 0.75)]
    {
        let j = jets::all()[jet];
        let mut f = flight(j, 3048.0, kt * KT, true);
        let (mut t90, mut peak, mut onset, mut last, mut p0, mut at_1_5) = (f64::NAN, 0.0f64, 0.0f64, 0.0, 0.0, 0.0);
        for i in 1..=120 {
            fly_for(&mut f, 1.0 / 60.0, |f| iaf_flight::Controls { throttle: 0.74, stick_x: 1.0, ..f.controls() });
            let roll = f.state().roll.to_degrees() as f64;
            let p = (roll - last).rem_euclid(360.0) * 60.0;
            peak = peak.max(p);
            if i <= 30 {
                onset = onset.max((p - p0) * 60.0);
            }
            if i == 90 {
                at_1_5 = roll;
            }
            (last, p0) = (roll, p);
            if t90.is_nan() && roll >= 90.0 {
                t90 = i as f64 / 60.0;
            }
        }
        let steady = (last - at_1_5).rem_euclid(360.0) * 2.0;
        println!(
            "{} {kt} kt: steady {steady:.0} deg/s, peak {peak:.0} deg/s, onset {onset:.0} deg/s², 90° in {t90:.2} s",
            j.name
        );
        assert!((steady - fig.rate).abs() < 0.05 * fig.rate, "{} {kt} kt: {steady}", j.name);
        assert!((peak - fig.rate).abs() < 0.05 * fig.rate, "{} {kt} kt: {peak}", j.name);
        assert!(t90 <= t90_max, "{} {kt} kt: {t90}", j.name);
    }
}

/// A Barak flight at `kt` and 10,000 ft with `extra_kg` of stores (no drag), its STORES CONFIG switch set.
fn barak_at(kt: f64, extra_kg: f32, cat3: bool) -> SixDof {
    let mut f = flight(jets::all()[0], 3048.0, kt * KT, true);
    f.set_stores(extra_kg, 0.0, 0.0);
    f.cat3 = cat3;
    f
}

#[test]
fn cat_iii_limits_alpha_and_roll() {
    // T.O. 1F-16A-1 figures 1-43 / 1-44: in CAT III "maximum AOA varies from approximately 16-18 degrees as a function
    // of GW and g"; at 30,000 lb the line runs from 15.65° at 1 g to 17.05° at 8.35 g. Full aft stick at 300 kt: α
    // stays within 0.6° of the line at the g the jet pulls, and never past 18°. The roll command: "reduced by
    // approximately 40 percent of CAT I authority". (From 4 s on: the first second's overshoot reaches 1.3°.)
    let w_kg = 30_000.0 * 0.45359237;
    let mut f = barak_at(300.0, 0.0, true);
    let extra = (w_kg - f.mass()) as f32;
    f.set_stores(extra, 0.0, 0.0);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let (mut amax, mut worst) = (0.0f64, 0.0f64);
    fly_for(&mut f, 6.0, |s| {
        let st = s.state();
        let a = st.alpha.to_degrees() as f64;
        amax = amax.max(a);
        if st.time > 4.0 {
            let lim = iaf_flight::sixdof::fcs::cat3_alpha_limit(w_kg / 0.45359237, st.g as f64);
            worst = worst.max(a - lim);
        }
        full
    });
    println!("CAT III, 30,000 lb, full pull at 300 kt: α peaks at {amax:.1}°, at most {worst:+.2}° over the line");
    assert!(amax < 18.0 && worst < 0.6, "{amax} {worst}");
    // CAT I at the same weight goes on to the 25° limiter.
    let mut f = barak_at(300.0, extra, false);
    let mut amax1 = 0.0f64;
    fly_for(&mut f, 6.0, |s| {
        amax1 = amax1.max(s.state().alpha.to_degrees() as f64);
        full
    });
    assert!(amax1 > 22.0, "{amax1}");

    let peak = |cat3: bool| {
        let mut f = barak_at(350.0, 0.0, cat3);
        let c = iaf_flight::Controls { stick_x: 1.0, ..f.controls() };
        let mut p = 0.0f64;
        fly_for(&mut f, 1.5, |s| {
            p = p.max(s.body().omega.x.to_degrees());
            c
        });
        p
    };
    let (p1, p3) = (peak(false), peak(true));
    println!("roll rate at 350 kt: CAT I {p1:.0} deg/s, CAT III {p3:.0} deg/s ({:.2})", p3 / p1);
    assert!((p3 / p1 - 0.6).abs() < 0.06, "{p1} {p3}");
}

#[test]
fn deep_stall_recovered_with_mpo_rocking() {
    // The Barak put in an upright deep stall at 20,000 ft (α 60°, the nose on the horizon, 60 m/s: in a zoom the
    // control system keeps it out of one, α never past 26.4°) settles in TP-1538's stable deep stall (α 58.6° at full
    // nose-down stabilator, §9.4) and stays there with the stick centred (`stalled` set). T.O. 1F-16A-1: with the
    // MPO switch held the stick moves the stabilator, "if the nose is pitching up, pull back on the stick ... then
    // push full forward"; "only one or two correctly applied cycles are required", "Altitude loss is approximately
    // 1000-1500 feet per pitch rock cycle". The rule is reborn's (aircraft.rs `fbw_deep_stall_behaviour_and_recovery`):
    // the stick in phase with the pitch rate.
    let mut f = flight(jets::all()[0], 6096.0, 150.0 * KT, true);
    let a = 60f64.to_radians();
    let b = f.body();
    f.set_body(Body::new(b.pos, Vec3::new(60.0 * a.cos(), 0.0, 60.0 * a.sin()), Quat::from_euler(0.0, 0.0, 0.0)));
    f.set_controls(iaf_flight::Controls { throttle: 0.0, ..f.controls() });
    f.mpo = false;
    fly_for(&mut f, 15.0, |s| iaf_flight::Controls { stick_y: 0.0, ..s.controls() });
    let s = f.state();
    println!("deep stall: α {:.1}°, {:.0} m/s down", s.alpha.to_degrees(), -s.velocity[2]);
    assert!(s.alpha.to_degrees() > 45.0 && s.stalled, "{}", s.alpha.to_degrees());
    // The MPO alone with the stick centred streamlines the tail: no recovery.
    f.mpo = true;
    fly_for(&mut f, 10.0, |s| iaf_flight::Controls { stick_y: 0.0, ..s.controls() });
    assert!(f.state().stalled, "centred stick with MPO does not recover");
    // Rocking in phase.
    let z0 = f.state().position.z;
    let mut last = f.state().pitch;
    let mut t = 0.0;
    while f.state().stalled && t < 30.0 {
        let s = f.state();
        let rate = (s.pitch - last) * 60.0;
        last = s.pitch;
        f.set_controls(iaf_flight::Controls { stick_y: rate.signum(), ..f.controls() });
        f.step(1.0 / 60.0);
        t += 1.0 / 60.0;
    }
    let rock_ft = (z0 - f.state().position.z) / 0.3048;
    // Then as the manual says: the MPO held and the stick neutral until 200 kt; the nose may pitch through ("a
    // tendency for the aircraft to continue pitching through"), and the jet flies again within 20 s.
    for _ in 0..(20 * 60) {
        f.mpo = f.state().speed < 103.0;
        f.set_controls(iaf_flight::Controls { stick_y: 0.0, ..f.controls() });
        f.step(1.0 / 60.0);
    }
    f.mpo = false;
    let s = f.state();
    let a = s.alpha.to_degrees();
    println!(
        "MPO rocking: out after {t:.1} s, {rock_ft:.0} ft lost rocking; 20 s on α {a:.1}°, {:.0} kt",
        s.speed as f64 / KT
    );
    assert!(t < 30.0 && rock_ft < 4500.0, "{t} s, {rock_ft} ft");
    assert!(!s.stalled && (-5.0..25.0).contains(&a) && s.speed > 103.0, "{a} {}", s.speed);
}

#[test]
fn adir_flies_the_f35_figures() {
    // Finish list F23: the Adir on TP-1538's tables with the F-35I set (`data_set::F35I`, docs/f35i.md §2.1,
    // modern-iaf/docs/flight-model.md §9.19).
    let fig = iaf_flight::data_set::F35I;
    let adir = jets::all()[2];
    // The approach (USAF accident report, 2020): 13° α "desired", about 152 KCAS; the same jet held 202 KCAS at α 5.2°.
    // At the inferred landing weight, gear down, the flaps on their schedule (20°), no speed brake; ±5 %.
    let jet = adir.at_weight(fig.approach_lb);
    let v13 = approach(&jet, fig.approach_alpha, 20.0, 0.0).0;
    let (fast_kcas, fast_alpha) = fig.fast_approach;
    let v5 = approach(&jet, fast_alpha, 20.0, 0.0).0;
    println!(
        "Adir {:.0} lb: {:.0}° α {v13:.1} kt (report ~{:.0}), {fast_alpha}° α {v5:.1} kt (report {fast_kcas:.0})",
        fig.approach_lb, fig.approach_alpha, fig.approach_kcas
    );
    assert!((v13 / fig.approach_kcas - 1.0).abs() <= 0.05, "13°: {v13}");
    assert!((v5 / fast_kcas - 1.0).abs() <= 0.05, "5.2°: {v5}");

    // The α limit (Lockheed Martin: 50°): a full pull at 150–400 kt, 10,000 ft holds α within 3° of it with the
    // sideslip small (no departure); then a full push brings the jet below 15° within 6 s (controllable there: the
    // nose-down moment, inferred). A centred stick is a 1 g command: at ~100 kt it rightly stays near the limit.
    for kt in [150.0, 200.0, 300.0, 400.0] {
        let mut f = flight(adir, 3048.0, kt * KT, true);
        let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
        let (mut amax, mut bmax) = (0.0f64, 0.0f64);
        fly_for(&mut f, 8.0, |s| {
            let st = s.state();
            amax = amax.max(st.alpha.to_degrees() as f64);
            bmax = bmax.max((st.beta.to_degrees() as f64).abs());
            full
        });
        let a_end = f.state().alpha.to_degrees() as f64;
        let push = iaf_flight::Controls { stick_y: -1.0, ..full };
        let mut t15 = f64::NAN;
        for i in 1..=(6 * 60) {
            fly_for(&mut f, 1.0 / 60.0, |_| push);
            if f.state().alpha.to_degrees() < 15.0 {
                t15 = i as f64 / 60.0;
                break;
            }
        }
        println!(
            "Adir, full pull at {kt} kt: α peak {amax:.1}°, after 8 s {a_end:.1}°, |β| ≤ {bmax:.1}°; full push: below \
             15° in {t15:.1} s"
        );
        assert!((amax - fig.alpha_max).abs() < 3.0 && (a_end - fig.alpha_max).abs() < 3.0, "{kt}: {amax} {a_end}");
        assert!(bmax < 5.0, "{kt}: {bmax}");
        assert!(t15 <= 6.0, "{kt}: {t15}");
    }

    // The g limit (+9, Lockheed Martin): a full pull at 550 kt stays at most 0.5 g over it.
    let mut f = flight(adir, 3048.0, 550.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let mut peak: f32 = 0.0;
    fly_for(&mut f, 6.0, |s| {
        peak = peak.max(s.state().g);
        full
    });
    println!("Adir, full pull at 550 kt: peak {peak:.2} g");
    assert!(peak > 8.0 && (peak as f64) < fig.g.0 + 0.5, "{peak}");

    // The 1 g stall within the α limit, sea level, the reference weight: within 10 % of the inferred figure.
    let stall = iaf_flight::sixdof::flight::stall_speed(&adir) / KT;
    println!("Adir: 1 g stall {stall:.0} kt (inferred {:.0})", fig.stall_kt);
    assert!((stall / fig.stall_kt - 1.0).abs() <= 0.10, "{stall}");
}

#[test]
fn mig29_flies_its_figures() {
    // K2: the MiG-29A on TP-1538's tables with its own wing, masses, RD-33s and limits (modern-iaf/docs/flight-model.md
    // §9.21). Its top speeds are pinned by `top_speeds_meet_the_published_figures`.
    let mig = jets::mig29a();
    // The α limit (24–28°, the jet's 26°): a full pull at 200–400 kt, 10,000 ft, holds α near it, sideslip small.
    for kt in [200.0, 300.0, 400.0] {
        let mut f = flight(mig, 3048.0, kt * KT, true);
        let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
        let (mut amax, mut bmax) = (0.0f64, 0.0f64);
        fly_for(&mut f, 6.0, |s| {
            let st = s.state();
            amax = amax.max(st.alpha.to_degrees() as f64);
            bmax = bmax.max((st.beta.to_degrees() as f64).abs());
            full
        });
        let a_end = f.state().alpha.to_degrees() as f64;
        println!("MiG-29A, full pull at {kt} kt: α peak {amax:.1}°, after 6 s {a_end:.1}°, |β| ≤ {bmax:.1}°");
        assert!(amax < jets::MIG29_ALPHA_MAX + 4.0 && a_end > jets::MIG29_ALPHA_MAX - 4.0, "{kt}: {amax} {a_end}");
        assert!(bmax < 5.0, "{kt}: {bmax}");
    }
    // +9 g (Wikipedia): a full pull at 550 kt peaks between 8 and 9.5 g.
    let mut f = flight(mig, 3048.0, 550.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let mut peak: f32 = 0.0;
    fly_for(&mut f, 6.0, |s| {
        peak = peak.max(s.state().g);
        full
    });
    println!("MiG-29A, full pull at 550 kt: peak {peak:.2} g");
    assert!(peak > 8.0 && peak < 9.5, "{peak}");
    // The climb (330 m/s, Wikipedia): the specific excess power at 500 ft, 350 kt, full afterburner, at 1 g.
    let mut f = flight(mig, 152.0, 350.0 * KT, true);
    let ab = iaf_flight::Controls { throttle: 1.0, ..f.controls() };
    fly_for(&mut f, 5.0, |_| ab);
    let a = f.state();
    fly_for(&mut f, 1.0, |_| ab);
    let b = f.state();
    let ps = (b.speed * b.speed - a.speed * a.speed) / (2.0 * 9.806) + (b.position[2] - a.position[2]) as f32;
    // The service ceiling (18,000 m): the highest altitude, in 500 m steps, where full afterburner still gives 100
    // ft/min (0.5 m/s) of specific excess power at 1 g at some Mach from 0.8 to 2.3 (over 6 s, once it settled 4 s).
    let ps_at = |alt: f64, mach: f64| {
        let mut f = flight(mig, alt, mach * air(alt as f32).sound as f64, true);
        let ab = iaf_flight::Controls { throttle: 1.0, ..f.controls() };
        fly_for(&mut f, 4.0, |_| ab);
        let a = f.state();
        fly_for(&mut f, 6.0, |_| ab);
        let b = f.state();
        ((b.speed * b.speed - a.speed * a.speed) / (2.0 * 9.806) + (b.position[2] - a.position[2]) as f32) / 6.0
    };
    let holds = |alt: f64| (8..=23).any(|m10| ps_at(alt, m10 as f64 / 10.0) > 0.5);
    // Up to 20 km, where the atmosphere stops (atmosphere.rs). The same measure gives the Sufa about 19,000 m against
    // its published 15,240 m: the 6-DoF's thrust and drag at altitude run high for every jet (open, §9.21).
    let ceiling = (20..=40).map(|k| k as f64 * 500.0).take_while(|&h| holds(h)).last().unwrap_or(0.0);
    println!("MiG-29A: Ps {ps:.0} m/s at 350 kt, 500 ft (published climb 330); ceiling about {ceiling:.0} m (18,000)");
    assert!(ps > 200.0, "{ps}");
    assert!(ceiling >= 18_000.0, "{ceiling}");
}

#[test]
fn yak130_flies_its_figures() {
    // The Yak-130 on TP-1538's tables with its own wing, masses, AI-222-25s and limits (modern-iaf/docs/flight-model.md
    // §9.23), at its reference weight and full power (it has no afterburner).
    let yak = jets::yak130();
    // Its top speed: Mach 0.93 at 20,000 ft (572 kt true, Wikipedia), the wave-drag fit's pin, within 5 %.
    let alt20 = 20_000.0 * FT;
    let top = iaf_flight::sixdof::flight::top_speed(&yak, alt20, 0.0) / air(alt20 as f32).sound as f64;
    // The α limit (35°): a full pull at 200–350 kt, 10,000 ft, holds α near it, sideslip small.
    for kt in [200.0, 280.0, 350.0] {
        let mut f = flight(yak, 3048.0, kt * KT, true);
        let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
        let (mut amax, mut bmax) = (0.0f64, 0.0f64);
        fly_for(&mut f, 6.0, |s| {
            let st = s.state();
            amax = amax.max(st.alpha.to_degrees() as f64);
            bmax = bmax.max((st.beta.to_degrees() as f64).abs());
            full
        });
        let a_end = f.state().alpha.to_degrees() as f64;
        println!("Yak-130, full pull at {kt} kt: α peak {amax:.1}°, after 6 s {a_end:.1}°, |β| ≤ {bmax:.1}°");
        assert!(amax < jets::YAK130_ALPHA_MAX + 4.0 && a_end > jets::YAK130_ALPHA_MAX - 6.0, "{kt}: {amax} {a_end}");
        assert!(bmax < 5.0, "{kt}: {bmax}");
    }
    // +8 g (Wikipedia): a full pull at 450 kt peaks between 7 and 8.5 g.
    let mut f = flight(yak, 3048.0, 450.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    let mut peak: f32 = 0.0;
    fly_for(&mut f, 6.0, |s| {
        peak = peak.max(s.state().g);
        full
    });
    // Its specific excess power at 500 ft, 300 kt, full power, 1 g (its published climb 65 m/s), and its service
    // ceiling (12,500 m) by the MiG-29A's measure: the highest altitude, in 500 m steps, with 0.5 m/s at some Mach
    // from 0.5 to 0.9.
    let ps_at = |alt: f64, mach: f64, settle: f64| {
        let mut f = flight(yak, alt, mach * air(alt as f32).sound as f64, true);
        let c = iaf_flight::Controls { throttle: 1.0, ..f.controls() };
        fly_for(&mut f, settle, |_| c);
        let a = f.state();
        fly_for(&mut f, 6.0, |_| c);
        let b = f.state();
        ((b.speed * b.speed - a.speed * a.speed) / (2.0 * 9.806) + (b.position[2] - a.position[2]) as f32) / 6.0
    };
    let ps = ps_at(152.0, 300.0 * KT / air(152.0).sound as f64, 5.0);
    let holds = |alt: f64| (5..=9).any(|m10| ps_at(alt, m10 as f64 / 10.0, 4.0) > 0.5);
    let ceiling = (16..=40).map(|k| k as f64 * 500.0).take_while(|&h| holds(h)).last().unwrap_or(0.0);
    println!(
        "Yak-130: Mach {top:.3} at 20,000 ft (0.93); peak {peak:.2} g at 450 kt; Ps {ps:.0} m/s at 300 kt, 500 ft \
         (published climb 65); ceiling about {ceiling:.0} m (12,500)"
    );
    assert!((top / 0.93 - 1.0).abs() <= 0.05, "{top}");
    assert!(peak > 7.0 && peak < 8.5, "{peak}");
    assert!((ps / 65.0 - 1.0).abs() <= 0.2, "{ps}");
    assert!(ceiling >= 12_500.0, "{ceiling}");
}

#[test]
#[ignore = "the Yak-130's fit, run once: cargo test --release -p iaf-flight --test sixdof fit_yak130 -- --ignored --nocapture"]
fn fit_yak130() {
    // For each share of its rated thrust (`jets::YAK130_THRUST_FIT`): the wave drag ΔCD at Mach 1.2 that makes its level
    // top speed Mach 0.93 at 20,000 ft (the ramp from Mach 0.9; it never reaches 1.2, so no k), then its sea-level
    // climb at 300 kt (published 65 m/s) and its ceiling (published 12,500 m), at full power, its reference weight.
    let alt = 20_000.0 * FT;
    for fit in [1.0, 0.9, 0.8, 0.7, 0.6] {
        let lbf = 24_520.0 / LBF * fit; // (`jets::ai222` at `fit`)
        let engine = EngineSpec::rated("AI-222-25", lbf, lbf, 3.0, (0.66, 0.66));
        let jet = |w: f64| Jet { engine, wave_drag: (w, 0.0), ..jets::yak130() };
        let mach = |w: f64| iaf_flight::sixdof::flight::top_speed(&jet(w), alt, 0.0) / air(alt as f32).sound as f64;
        let (mut lo, mut hi) = (0.0, 2.0);
        for _ in 0..40 {
            let mid = 0.5 * (lo + hi);
            if mach(mid) > 0.93 { lo = mid } else { hi = mid }
        }
        let w = 0.5 * (lo + hi);
        let j = jet(w);
        let ps_at = |alt: f64, mach: f64, settle: f64| {
            let mut f = flight(j, alt, mach * air(alt as f32).sound as f64, true);
            let c = iaf_flight::Controls { throttle: 1.0, ..f.controls() };
            fly_for(&mut f, settle, |_| c);
            let a = f.state();
            fly_for(&mut f, 6.0, |_| c);
            let b = f.state();
            ((b.speed * b.speed - a.speed * a.speed) / (2.0 * 9.806) + (b.position[2] - a.position[2]) as f32) / 6.0
        };
        let ps = ps_at(152.0, 300.0 * KT / air(152.0).sound as f64, 5.0);
        let holds = |alt: f64| (5..=9).any(|m10| ps_at(alt, m10 as f64 / 10.0, 4.0) > 0.5);
        let ceiling = (16..=40).map(|k| k as f64 * 500.0).take_while(|&h| holds(h)).last().unwrap_or(0.0);
        println!(
            "Yak-130 at {fit:.1} of its thrust: w {w:.4} (Mach {:.3} at 20,000 ft, {:.3} with none); Ps {ps:.0} m/s at 300 kt \
             SL; ceiling {ceiling:.0} m",
            mach(w),
            mach(0.0)
        );
    }
}

#[test]
fn the_g550_meets_its_published_figures() {
    // The Eitam's G550 (modern-iaf/docs/flight-model.md §9.22) at a mission weight (its operating 54,500 lb and
    // 12,000 kg of fuel, as iaf_ai::eitam places it), at military power (the BR710 has no afterburner): it cruises at
    // Mach 0.80 and 0.85 at 41,000 ft with power to spare (Wikipedia, "Gulfstream G550"), and its ceiling is near its
    // published 51,000 ft, the BR710's fit (`jets::br710`).
    let g550 = jets::g550().at_weight(jets::G550_OPERATING_LB + 12_000.0 / 0.453_592_37);
    let mil = |f: &SixDof| iaf_flight::Controls { throttle: 0.77, ..f.controls() };
    let ps_at = |alt: f64, mach: f64| {
        let mut f = flight(g550, alt, mach * air(alt as f32).sound as f64, true);
        fly_for(&mut f, 4.0, mil);
        let a = f.state();
        fly_for(&mut f, 6.0, mil);
        let b = f.state();
        ((b.speed * b.speed - a.speed * a.speed) / (2.0 * 9.806) + (b.position[2] - a.position[2]) as f32) / 6.0
    };
    let cruise = 41_000.0 * FT;
    let (p80, p85) = (ps_at(cruise, 0.80), ps_at(cruise, 0.85));
    let holds = |alt: f64| (12..=17).any(|m| ps_at(alt, m as f64 * 0.05) > 0.5);
    let ceiling = (40..=64).map(|k| k as f64 * 1000.0 * FT).take_while(|&h| holds(h)).last().unwrap_or(0.0) / FT;
    println!("G550: Ps {p80:.1} m/s at Mach 0.80, {p85:.1} at 0.85, 41,000 ft; ceiling about {ceiling:.0} ft (51,000)");
    assert!(p80 > 1.0 && p85 > 0.5, "{p80} {p85}");
    assert!((49_000.0..=53_000.0).contains(&ceiling), "{ceiling}");
}

#[test]
fn the_parking_brake_holds_the_jet() {
    // Set: the wheels stay braked with no brake key held, above idle on the ground; released: the jet rolls.
    let mut f = flight(jets::tp1538().at_weight(29_253.0), 0.0, 0.0, false);
    assert!(f.set_switch("parking_brake", 1) && f.switch("parking_brake") == 1);
    let x0 = f.state().position.y;
    let power = |f: &SixDof| iaf_flight::Controls { throttle: 0.3, brakes: false, gear_down: true, ..f.controls() };
    fly_for(&mut f, 10.0, power);
    let held = (f.state().position.y - x0).abs();
    f.set_switch("parking_brake", -1); // the next position round: released
    assert_eq!(f.switch("parking_brake"), 0);
    fly_for(&mut f, 10.0, power);
    let rolled = (f.state().position.y - x0).abs();
    println!("parking brake: {held:.2} m held, {rolled:.1} m released");
    assert!(held < 1.0 && rolled > 50.0, "{held} {rolled}");
}

#[test]
fn master_fuel_off_flames_the_engine_out() {
    // MASTER FUEL OFF cuts the fuel: the engine flames out and winds down as on an empty tank, the fuel stays in the
    // tanks; back on, the throttle's idle step is refused until the fuel feeds again.
    let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
    let c = iaf_flight::Controls { throttle: 0.74, ..f.controls() };
    assert!(f.set_switch("master_fuel", 0) && !f.fuel_feeds());
    fly_for(&mut f, 10.0, |_| c);
    assert_eq!(f.power(), 1, "the generators off line");
    f.set_epu(true); // the EPU at NORM starts with the generators off line (cockpit3d.gd `_epu`)
    fly_for(&mut f, 50.0, |_| c);
    let s = f.state();
    println!("master fuel off, 60 s: {} RPM {:.1}, thrust {:.0} N", f.start_phase(), s.rpm, s.thrust_n);
    // In the air the core windmills (`start::WINDMILL_RPM_PER_KT`) and the EPU holds the displays.
    assert!(s.fuel_kg > 0.0 && s.thrust_n == 0.0 && s.rpm < 30.0 && f.start_phase() == "rundown");
    assert!(s.rpm > iaf_flight::sixdof::start::AIRSTART_RPM as f32 && f.power() == 2, "{} {}", s.rpm, f.power());
    assert_eq!(f.start_step("engine"), Err("no_fuel"));
    f.set_switch("master_fuel", 1);
    assert!(f.fuel_feeds());
    // The throttle up from OFF relights the windmilling engine: the airstart, no starter.
    assert_eq!(f.start_step("engine"), Ok(()));
    fly_for(&mut f, 30.0, |_| c);
    println!("airstart, 30 s: {} RPM {:.1}, thrust {:.0} N", f.start_phase(), f.state().rpm, f.state().thrust_n);
    assert!(f.start_phase() == "running" && f.state().thrust_n > 0.0);
    // ENG FEED OFF stops the electric pumps only: the fuel flow proportioner still feeds the engine (figure 1-23).
    f.set_switch("eng_feed", -1);
    f.set_switch("eng_feed", -1);
    f.set_switch("eng_feed", -1);
    assert_eq!(f.switch("eng_feed"), 0);
    assert!(f.fuel_feeds());
    f.start_engine(); // the start engine command sets the fuel switches on
    assert!(f.fuel_feeds() && f.switch("eng_feed") == 1);
}

#[test]
fn eng_feed_and_the_fuel_quantity_selector_work_over_the_tanks() {
    // The Barak with two 370 gal tanks (4,840 lb): at FUEL QTY SEL NORM the fuselage pointers, at EXT WING the tanks.
    use iaf_flight::sixdof::LB;
    let near = |a: [f64; 3], b: [f64; 3]| a.iter().zip(b).all(|(x, y)| (x - y).abs() < 0.1);
    let mut f = flight(jets::all()[0], 3048.0, 300.0 * KT, true);
    f.set_fuel_capacity((4_840.0 * LB) as f32, 0.0);
    assert!(near(f.fuel_gauge(), [1_890.0, 2_810.0, 10_640.0]), "{:?}", f.fuel_gauge());
    f.set_switch("fuel_qty_sel", 4);
    assert!(near(f.fuel_gauge(), [2_420.0, 2_420.0, 10_640.0]), "{:?}", f.fuel_gauge());
    f.set_switch("fuel_qty_sel", 0);
    assert_eq!(f.fuel_gauge(), [2_000.0, 2_000.0, 6_000.0]);
    assert_eq!(f.fuel_low(), [true, true]);
    // Two minutes at NORM: the external tanks feed, the fuselage stays full.
    f.set_switch("fuel_qty_sel", 1);
    let c = iaf_flight::Controls { throttle: 0.9, ..f.controls() };
    fly_for(&mut f, 120.0, |_| c);
    let t = *f.tanks();
    println!("after 120 s: {:?}", t.lb);
    let ext = iaf_flight::sixdof::fuel::EXT;
    assert!(
        t.lb[ext][0] < 2_400.0 && (t.lb[ext][0] - t.lb[ext][1]).abs() < 0.1 && (t.fuselage(0) - 2_810.0).abs() < 0.1
    );
    // The tanks gone, ENG FEED at FWD: the forward system feeds the engine and the aft tanks.
    f.set_fuel((3_000.0 * LB) as f32);
    f.set_switch("eng_feed", 3);
    let (aft, fwd) = (f.tanks().fuselage(0), f.tanks().fuselage(1));
    fly_for(&mut f, 60.0, |_| c);
    println!("FWD 60 s: aft {aft:.0} -> {:.0}, fwd {fwd:.0} -> {:.0}", f.tanks().fuselage(0), f.tanks().fuselage(1));
    assert!(f.tanks().fuselage(0) > aft && f.tanks().fuselage(1) < fwd - 40.0);
}

// --- The F-16's own autopilot (modern-iaf/docs/research/f16-autopilot.md) ------------------------------------------

use iaf_flight::sixdof::autopilot::{ALT_HOLD, ATT_HOLD, HDG_SEL, STRG_SEL};

#[test]
fn baz_holds_attitude_and_altitude() {
    let baz = jets::by_type("F-15C").unwrap();
    let mut f = flight(baz, 3048.0, 350.0 * KT, true);
    let c = f.controls();
    assert!(f.set_switch("att_hold", 1) && f.switch("att_hold") == 1);
    assert!(f.set_switch("alt_hold", 1) && f.switch("alt_hold") == 1);
    let mut dz: f64 = 0.0;
    fly_for(&mut f, 60.0, |f| {
        dz = dz.max((f.state().position.z - 3048.0).abs());
        c
    });
    assert!(dz < 30.5 && f.switch("alt_hold") == 1, "altitude held: {dz} m");
    // ATT HOLD: stick steering to a new attitude, which then holds.
    f.set_switch("alt_hold", 0);
    let steer = iaf_flight::Controls { stick_x: 0.2, stick_y: 0.2, ..c };
    fly_for(&mut f, 1.5, |_| steer);
    fly_for(&mut f, 6.0, |_| c);
    let s0 = f.state();
    fly_for(&mut f, 15.0, |_| c);
    let s1 = f.state();
    assert!((s1.pitch - s0.pitch).abs().to_degrees() < 2.0 && (s1.roll - s0.roll).abs().to_degrees() < 3.0);
    assert!(s0.roll.to_degrees() > 3.0 && f.switch("att_hold") == 1, "held where the stick left it");
    // Rolled past 60°: the switch stays ON and nothing rolls it back.
    fly_for(&mut f, 10.0, |f| {
        let past = f.state().roll.to_degrees() > 70.0;
        iaf_flight::Controls { stick_x: if past { 0.0 } else { 0.6 }, ..c }
    });
    assert!(f.state().roll.to_degrees() > 60.0 && f.switch("att_hold") == 1, "{}", f.state().roll.to_degrees());
}

#[test]
fn the_ra_ams_holding_brake_lets_go_by_itself() {
    let raam = jets::by_type("F-15I").unwrap();
    let mut f = flight(raam, 0.0, 0.0, false);
    let c = iaf_flight::Controls { throttle: 0.0, brakes: false, gear_down: true, ..f.controls() };
    f.set_switch("parking_brake", 1);
    fly_for(&mut f, 1.0, |_| c);
    assert_eq!(f.switch("parking_brake"), 1, "held at IDLE");
    fly_for(&mut f, 0.1, |_| iaf_flight::Controls { throttle: 0.1, ..c });
    assert_eq!(f.switch("parking_brake"), 0, "a throttle above IDLE");
    let mut f = flight(raam, 3048.0, 300.0 * KT, true);
    f.set_switch("parking_brake", 1);
    fly_for(&mut f, 0.1, |f| f.controls());
    assert_eq!(f.switch("parking_brake"), 0, "the weight off the wheels");
}

#[test]
fn the_ra_ams_holding_brake_holds_a_cold_jet_through_its_start() {
    let mut f = flight(jets::by_type("F-15I").unwrap(), 0.0, 0.0, false);
    f.start_step("cutoff").ok(); // it answers "shutdown"
    fly_for(&mut f, 60.0, |f| iaf_flight::Controls { throttle: 0.0, brakes: false, ..f.controls() });
    f.set_switch("gen_l", 0);
    f.set_switch("gen_r", 0);
    fly_for(&mut f, 1.0, |f| f.controls());
    assert_eq!(f.power(), 0, "a cold jet");
    f.set_switch("parking_brake", 1);
    let at = f.body().pos;
    f.start_engine();
    fly_for(&mut f, 120.0, |f| iaf_flight::Controls { throttle: 0.0, brakes: false, ..f.controls() });
    let moved = f.body().pos - at;
    assert!(f.engines().iter().all(|e| e.running), "both engines run");
    assert!(moved.x.hypot(moved.y) < 0.5, "{moved:?}");
    assert_eq!(f.switch("parking_brake"), 1);
}

#[test]
fn a_fire_at_the_start_burns_until_the_fuel_is_cut() {
    for jet in ["F-16", "F-16I", "F-35I", "F-15I", "F-15C"] {
        let idle = |f: &SixDof| iaf_flight::Controls { throttle: 0.0, brakes: true, ..f.controls() };
        let mut f = flight(jets::by_type(jet).unwrap(), 0.0, 0.0, false);
        fly_for(&mut f, 1.0, idle);
        f.failures.start(Failure::EngineFire);
        fly_for(&mut f, 60.0, idle);
        assert!(f.failures.fire(), "{jet}: IDLE does not end it");
        let mut f = flight(jets::by_type(jet).unwrap(), 0.0, 0.0, false);
        fly_for(&mut f, 1.0, idle);
        f.failures.start(Failure::EngineFire);
        fly_for(&mut f, 3.0, idle);
        f.start_step("cutoff").ok();
        fly_for(&mut f, 16.0, idle);
        assert!(!f.failures.fire(), "{jet}: the throttle at OFF does");
    }
}

#[test]
fn f15_gear_warning_tone() {
    for jet in ["F-15I", "F-15C"] {
        let jet = jets::by_type(jet).unwrap();
        gear_warning_tone(jet);
        // Low, slow, sinking with the handle up; the same with it down is an approach.
        let mut f = flight(jet, 1500.0, 170.0 * KT, true);
        let sink =
            |f: &SixDof, gear_down| iaf_flight::Controls { throttle: 0.0, gear_down, stick_y: 0.0, ..f.controls() };
        fly_for(&mut f, 6.0, |f| sink(f, false));
        assert!(f.gear_warning() && f.gear_tone());
        fly_for(&mut f, 1.0, |f| sink(f, true));
        assert!(!f.gear_warning());
    }
    // Both generators lost, the Baz's handle up: the warning, level and fast.
    let baz = jets::by_type("F-15C").unwrap();
    for failure in [Failure::GenBoth, Failure::GenEpu] {
        let mut f = flight(baz, 3048.0, 350.0 * KT, true);
        let c = f.controls();
        fly_for(&mut f, 1.0, |_| c);
        assert!(!f.gear_warning());
        f.failures.start(failure);
        fly_for(&mut f, 1.0, |_| c);
        assert!(f.gear_warning() && f.gear_tone(), "{failure:?}");
    }
}

fn gear_warning_tone(jet: jets::Jet) {
    let fast = || flight(jet, 3048.0, 350.0 * KT, true);
    // The handle down: a gear that locks gives no tone, a stuck one gives it after 10 s, until silenced.
    let mut f = fast();
    let down = iaf_flight::Controls { gear_down: true, ..f.controls() };
    fly_for(&mut f, 11.0, |_| down);
    assert!(!f.gear_tone(), "a normal extension");
    let mut f = fast();
    f.failures.start(Failure::GearFault);
    fly_for(&mut f, 9.0, |_| down);
    assert!(!f.gear_tone());
    fly_for(&mut f, 2.0, |_| down);
    assert!(f.gear_tone());
    assert!(f.set_switch("tone_sil", 1) && !f.gear_tone(), "silenced");
}

#[test]
fn f16_autopilot_flies_each_mode_through_the_control_laws() {
    // ALT HOLD with HDG SEL, the heading marker 90° right, both F-16s at 350 kt, 10,000 ft: the turn at ≤ 30° of bank
    // to within 3° of 090°, the altitude within 100 ft (T.O. GR1F-16CJ-1 p. 1-136: "Control accuracy of ±100 feet").
    for jet in jets::all().iter().take(2) {
        let mut f = flight(*jet, 3048.0, 350.0 * KT, true);
        let c = f.controls();
        f.ap_panel.hdg_bug = Some(90.0);
        f.ap_switch(1, HDG_SEL).unwrap();
        f.ap_switch(0, ALT_HOLD).unwrap();
        let (mut bank, mut dz): (f32, f64) = (0.0, 0.0);
        fly_for(&mut f, 90.0, |f| {
            let s = f.state();
            bank = bank.max(s.roll.to_degrees().abs());
            dz = dz.max((s.position.z - 3048.0).abs());
            c
        });
        let hdg = f.state().heading.to_degrees();
        println!("{}: ALT HOLD + HDG SEL 090: heading {hdg:.1}, bank ≤ {bank:.1}°, altitude ±{dz:.1} m", jet.name);
        assert!((hdg - 90.0).abs() < 3.0 && bank < 31.0 && dz < 30.5, "{} {hdg} {bank} {dz}", jet.name);
        assert_eq!(f.autopilot.pitch_sw, ALT_HOLD);
        // The gear handle down drops the PITCH switch to A/P OFF.
        let down = iaf_flight::Controls { gear_down: true, ..c };
        fly_for(&mut f, 0.1, |_| down);
        assert_eq!(f.autopilot.pitch_sw, 0, "{}: gear down", jet.name);
    }

    // ATT HOLD in both axes: the stick steers (out past the threshold, the reference dropped), let go at its new
    // attitude, which then holds for 20 s.
    let barak = jets::all()[0];
    let mut f = flight(barak, 3048.0, 350.0 * KT, true);
    let c = f.controls();
    f.ap_switch(1, 0).unwrap();
    f.ap_switch(0, ATT_HOLD).unwrap();
    let steer = iaf_flight::Controls { stick_x: 0.2, stick_y: 0.3, ..c };
    fly_for(&mut f, 1.5, |_| steer);
    fly_for(&mut f, 0.5, |_| c);
    let r = f.state();
    // The references were taken as the stick came back; the jet settles on them within a few seconds.
    fly_for(&mut f, 5.0, |_| c);
    let s0 = f.state();
    fly_for(&mut f, 20.0, |_| c);
    let s1 = f.state();
    let (p0, p1, r0, r1) = (s0.pitch.to_degrees(), s1.pitch.to_degrees(), s0.roll.to_degrees(), s1.roll.to_degrees());
    println!("ATT HOLD after stick steering: pitch {p0:.1} -> {p1:.1}, bank {r0:.1} -> {r1:.1}");
    let (pr, rr) = (r.pitch.to_degrees(), r.roll.to_degrees());
    assert!(rr > 5.0 && rr < 50.0 && pr > 2.0, "the stick steered: {pr} {rr}");
    assert!((p0 - pr).abs() < 3.0 && (r0 - rr).abs() < 3.0, "settled near where the stick let go: {pr} {p0} {rr} {r0}");
    assert!((p1 - p0).abs() < 1.5 && (r1 - r0).abs() < 2.0, "{p0} {p1} {r0} {r1}");

    // STRG SEL toward a steerpoint to the west: a left turn onto 270°.
    let mut f = flight(barak, 3048.0, 350.0 * KT, true);
    let c = f.controls();
    f.ap_panel.steer = Some(270.0);
    f.ap_switch(1, STRG_SEL).unwrap();
    f.ap_switch(0, ALT_HOLD).unwrap();
    fly_for(&mut f, 90.0, |_| c);
    let hdg = f.state().heading.to_degrees();
    println!("STRG SEL to 270: heading {hdg:.1}");
    assert!((hdg - 270.0).abs() < 3.0, "{hdg}");

    // A full pull at 250 kt with ALT HOLD (the autopilot's command adds to the stick's): past 15° of α, FLCS A/P FAIL,
    // the switch to A/P OFF, and no engagement until an FLCS RESET in 1 g flight.
    let mut f = flight(barak, 3048.0, 250.0 * KT, true);
    let c = f.controls();
    f.ap_switch(0, ALT_HOLD).unwrap();
    let pull = iaf_flight::Controls { stick_y: 1.0, ..c };
    fly_for(&mut f, 3.0, |_| pull);
    assert!(f.autopilot.fail && f.autopilot.pitch_sw == 0, "α {:.1}°", f.state().alpha.to_degrees());
    // Back to 1 g with full power, the speed recovering: α under 15°.
    let full = iaf_flight::Controls { throttle: 1.0, ..c };
    fly_for(&mut f, 15.0, |_| full);
    assert_eq!(f.ap_switch(0, ALT_HOLD), Err("FLCS A/P FAIL"));
    f.flcs_reset();
    let s = f.state();
    println!("after the pull: α {:.1}°, {:.0} kt", s.alpha.to_degrees(), s.speed as f64 / KT);
    assert_eq!(f.ap_switch(0, ALT_HOLD), Ok(()), "α {:.1}°", s.alpha.to_degrees());
}

// --- The jets' limits (sixdof::limits, modern-iaf/docs/flight-model.md §9.20) -------------------------------------

/// `f` one frame on with its body's velocity turned to α `deg` at its speed (the attitude kept).
fn jolt(f: &mut SixDof, deg: f64) {
    let mut b = *f.body();
    let v = b.vel.length();
    b.vel = Vec3::new(v * deg.to_radians().cos(), 0.0, v * deg.to_radians().sin());
    f.set_body(b);
    f.step(1.0 / 60.0);
}

#[test]
fn over_g_damages_then_breaks_the_airframe() {
    // The Barak at 600 kt at sea level, its flight path turned to α 4…20° in one frame: the load passes the
    // limit (9 g), the damage load (1.15 × 9) and the ultimate (1.5 × 9) in turn.
    let barak = jets::all()[0];
    let (mut damaged, mut broke) = (None, None);
    for i in 0..33 {
        let a = 4.0 + 0.5 * i as f64;
        let mut f = flight(barak, 300.0, 600.0 * KT, true);
        jolt(&mut f, a);
        let (s, l) = (f.state(), f.limits());
        if l.structure == 2 && s.crashed.is_none() && damaged.is_none() {
            damaged = Some((a, s.g));
            assert!(l.over_g == 1);
        }
        if s.crashed == Some(iaf_flight::Crash::Structure) && broke.is_none() {
            broke = Some((a, s.g));
        }
    }
    println!("Barak, 600 kt: damaged at {damaged:?} (α, g), broke at {broke:?}");
    let (d, b) = (damaged.expect("never damaged"), broke.expect("never broke"));
    assert!(d.1 >= 10.35 && d.1 < 13.5 && b.0 > d.0, "{d:?} {b:?}");
    // The control system's full pull (peak 9.3 g) leaves the structure sound.
    let mut f = flight(barak, 3048.0, 550.0 * KT, true);
    let full = iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() };
    fly_for(&mut f, 6.0, |_| full);
    assert_eq!(f.limits().structure, 0, "{:?}", f.limits());
}

#[test]
fn a_full_push_holds_the_negative_limit() {
    // The control system's full push at full throttle holds the −3 g limit: the Barak, the Sufa and the Adir never
    // reach the damage load (1.15 × −3 g). Past −3.2 g on the limiter the manual asks for an over-g report (T.O.
    // GR1F-16CJ-1 p. 5-3); the slow pushes here touch −3.3 g. Before 2026-11-19 the Barak pushed to −3.9 g at 430 kt
    // and its structure failed.
    for (i, jet) in jets::all()[..3].iter().enumerate() {
        for (alt, kt) in [(3048.0, 200.0), (3048.0, 300.0), (3048.0, 430.0), (3048.0, 550.0), (6096.0, 400.0)] {
            let mut f = flight(*jet, alt, kt * KT, true);
            let push = iaf_flight::Controls { stick_y: -1.0, throttle: 1.0, ..f.controls() };
            let mut low: f64 = 0.0;
            fly_for(&mut f, 8.0, |s| {
                low = low.min(s.state().g as f64);
                push
            });
            println!("jet {i}, {kt} kt at {alt} m: full push {low:.2} g");
            assert!(f.limits().structure < 2 && low > -3.45, "jet {i}, {kt} kt: {low:.2} g, {:?}", f.limits());
        }
    }
}

#[test]
fn the_pitch_loop_is_stable_low_down_at_high_speed() {
    // 400 m/s at 500 m (Mach 1.2, past figure 62(d)'s last q̄): the stick centred holds 1 g steadily, a full pull stays
    // under the 9.5 g over-g report and a full push near −3 g (T.O. GR1F-16CJ-1 p. 5-3). Before 2026-11-19 the loop
    // gain was held past 43.4 kN/m² and the Barak's g swung −0.1 to 2.1 g with the stick centred.
    for (i, jet) in jets::all().iter().enumerate() {
        let (max_g, min_g) = jet.g_limits;
        for y in [0.0, 1.0, -1.0] {
            let mut f = flight(*jet, 500.0, 400.0, true);
            f.set_ground_height(-5000.0);
            let c = iaf_flight::Controls { stick_y: y, throttle: 1.0, ..f.controls() };
            // The pull and the push from the start (their onset's peak); the centred stick after 2 s to settle.
            let (mut lo, mut hi, mut t) = (f64::MAX, f64::MIN, 0.0);
            fly_for(&mut f, 6.0, |s| {
                t += 1.0 / 60.0;
                if y != 0.0 || t > 2.0 {
                    (lo, hi) = (lo.min(s.state().g as f64), hi.max(s.state().g as f64));
                }
                c
            });
            println!("jet {i}, stick {y}: g {lo:.2} to {hi:.2}");
            match y {
                0.0 => assert!(lo > 0.9 && hi < 1.1, "jet {i}, centred: {lo:.2} to {hi:.2}"),
                1.0 => assert!(hi < max_g * 9.5 / 9.0, "jet {i}, pull: {hi:.2}"),
                _ => assert!(lo > min_g * 3.2 / 3.0, "jet {i}, push: {lo:.2}"),
            }
        }
    }
}

#[test]
fn overspeed_and_flutter() {
    // The Barak level at sea level: 820 KCAS is past the 800 KCAS limit (counted), 950 KCAS past the flutter margin
    // (1.15 × 800 = 920): the airframe fails. The Adir's limit is 700 KCAS.
    let barak = jets::all()[0];
    let mut f = flight(barak, 300.0, 830.0 * KT, true);
    f.step(1.0 / 60.0);
    let l = f.limits();
    assert!(l.over_speed == 1 && l.structure == 1 && f.state().crashed.is_none(), "{l:?}");
    let mut f = flight(barak, 300.0, 960.0 * KT, true);
    f.step(1.0 / 60.0);
    assert_eq!(f.state().crashed, Some(iaf_flight::Crash::Structure));
    let mut f = flight(jets::all()[2], 300.0, 730.0 * KT, true);
    f.step(1.0 / 60.0);
    assert_eq!(f.limits().over_speed, 1);
}

#[test]
fn gear_tyres_and_brakes() {
    // The gear lowered at 350 kt (past 300 KCAS) is damaged; at 250 kt it is not.
    let barak = jets::all()[0];
    for (kt, over) in [(350.0, true), (250.0, false)] {
        let mut f = flight(barak, 300.0, kt * KT, true);
        fly_for(&mut f, 1.0, |f| iaf_flight::Controls { gear_down: true, ..f.controls() });
        assert_eq!(f.limits().gear_overspeed, over, "{kt} kt");
    }
    // The main tyres on the runway past 225 kt of ground speed burst; at 200 kt they hold.
    for (kt, burst) in [(235.0, true), (200.0, false)] {
        let mut f = flight(barak, 0.0, 0.0, false);
        f.step(1.0 / 60.0);
        let mut b = *f.body();
        b.vel = Vec3::new(kt * KT, 0.0, 0.0);
        f.set_body(b);
        f.step(1.0 / 60.0);
        assert_eq!(f.limits().tyres_burst > 0, burst, "{kt} kt: {:?}", f.limits());
    }
    // Three full-brake stops from 140 kt one after the other: the first leaves the brakes whole, the third fades
    // them. A damaged structure, burst tyres and hot brakes do nothing when invulnerable.
    let mut f = flight(barak, 0.0, 0.0, false);
    f.step(1.0 / 60.0);
    let mut left = [0.0; 3];
    for l in &mut left {
        let mut b = *f.body();
        b.vel = Vec3::new(140.0 * KT, 0.0, 0.0);
        f.set_body(b);
        fly_for(&mut f, 40.0, |f| iaf_flight::Controls { brakes: true, throttle: 0.0, ..f.controls() });
        *l = f.limits().brakes_left;
    }
    println!("Barak, three stops from 140 kt: braking left {left:?}");
    assert!(left[0] == 1.0 && left[2] < 1.0, "{left:?}");
    // Every jet, on the brakes from the 100 kt its aerodynamic braking ends at: cool at a landing's weight. A take-off
    // aborted at 180 kt, heavy: a wheel burns.
    for jet in jets::all().into_iter().chain([jets::baz()]) {
        let run = |k: f64, kt: f64, ap: bool| {
            let mut f = flight(jet.at_weight(k * jet.airframe.mass / iaf_flight::units::LB), 0.0, 0.0, false);
            f.set_ap_flying(ap);
            f.step(1.0 / 60.0);
            let mut b = *f.body();
            b.vel = Vec3::new(kt * KT, 0.0, 0.0);
            f.set_body(b);
            fly_for(&mut f, 60.0, |f| iaf_flight::Controls { brakes: true, throttle: 0.0, ..f.controls() });
            f.limits()
        };
        let (landing, abort) = (run(1.0, 100.0, false), run(1.5, 180.0, false));
        println!("{}: {:?} / {:?} million ft-lb", jet.name, landing.brake_energy, abort.brake_energy);
        assert!(landing.brake_hot == [false; 2], "{}: {landing:?}", jet.name);
        assert!(abort.wheel_fire.contains(&true), "{}: {abort:?}", jet.name);
        let ap = run(1.5, 180.0, true);
        assert!(ap.brake_hot == [false; 2] && ap.brakes_left == 1.0, "{}: an autopilot loop's {ap:?}", jet.name);
    }
    let mut f = flight(barak, 300.0, 960.0 * KT, true);
    f.invulnerable = true;
    f.step(1.0 / 60.0);
    assert!(f.state().crashed.is_none() && f.limits().structure == 0);
}

#[test]
fn the_cg_and_a_category_iii_load() {
    // 3,000 lb in the fuselage tanks, ENG FEED at FWD: the forward system feeds the engine and the aft tanks, the
    // c.g. moves aft.
    let barak = jets::all()[0];
    let mut f = flight(barak, 6000.0, 400.0 * KT, true);
    f.set_fuel(3_000.0 * iaf_flight::units::LB as f32);
    let x0 = f.xcg();
    f.set_switch("eng_feed", 3);
    let c = f.controls();
    fly_for(&mut f, 300.0, |_| c);
    println!("Barak, 5 min at FWD: c.g. {x0:.3} -> {:.3} c", f.xcg());
    assert!(f.xcg() > x0 + 0.01, "{}", f.xcg());
    // A category III load flown at CAT I on the α limiter (25°) with a little pedal and roll: the jet yaws off; with a
    // category I load, or with the switch at CAT III (near the CAT III line), it does not.
    let beta = |cat3_load: bool, cat3: bool| {
        let mut f = flight(barak, 4500.0, 250.0 * KT, true);
        (f.cat3_load, f.cat3) = (cat3_load, cat3);
        let mut peak: f64 = 0.0;
        fly_for(&mut f, 10.0, |f| {
            peak = peak.max(f.body().beta().to_degrees().abs());
            iaf_flight::Controls { stick_y: 1.0, stick_x: 0.2, rudder: 0.2, ..f.controls() }
        });
        peak
    };
    let (cat1, cat3_at_cat1, cat3_at_cat3) = (beta(false, false), beta(true, false), beta(true, true));
    println!(
        "peak |β|: CAT I load {cat1:.1}°, CAT III load at CAT I {cat3_at_cat1:.1}°, at CAT III {cat3_at_cat3:.1}°"
    );
    assert!(
        cat3_at_cat1 > 10.0 && cat3_at_cat1 > 3.0 * cat1 && cat3_at_cat3 < 5.0,
        "{cat1} {cat3_at_cat1} {cat3_at_cat3}"
    );
    // The switch at CAT III, heavy (35,000 lb), a full pull at 450 kt: the CAT III line rises with g and the jet stays
    // pointed.
    let mut f = flight(barak.at_weight(35_000.0), 4500.0, 450.0 * KT, true);
    (f.cat3_load, f.cat3) = (true, true);
    let mut peak: f64 = 0.0;
    fly_for(&mut f, 8.0, |f| {
        peak = peak.max(f.body().beta().to_degrees().abs());
        iaf_flight::Controls { stick_y: 1.0, throttle: 1.0, ..f.controls() }
    });
    println!("CAT III load and switch, 35,000 lb, full pull at 450 kt: peak |β| {peak:.1}°");
    assert!(peak < 5.0, "{peak}");
}

/// The lesson failures (sixdof/failures.rs, modern-iaf/docs/training.md §15) on the flight, each with its recovery.
mod failures {
    use super::*;
    use iaf_flight::sixdof::failures::{FIRE_OUT_S, FIRE_SPREAD_S, Failure, When};

    fn level(f: &SixDof, throttle: f32) -> iaf_flight::Controls {
        iaf_flight::Controls { throttle, gear_down: false, brakes: false, ..f.controls() }
    }

    #[test]
    fn an_engine_fire_goes_out_at_minimum_thrust_or_takes_the_engine() {
        let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::EngineFire);
        fly_for(&mut f, 5.0, |f| level(f, 0.74));
        assert!(f.failures.fire() && f.state().thrust_n > 0.0, "a fire leaves the thrust");
        fly_for(&mut f, FIRE_OUT_S + 1.0, |f| level(f, 0.2)); // the throttle to minimum practical
        assert!(!f.failures.fire() && f.start_phase() == "running");

        let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::EngineFire);
        fly_for(&mut f, 2.0 * FIRE_SPREAD_S + 1.0, |f| level(f, 0.74));
        assert!(f.failures.seized() && !f.failures.hyd_ok()[0]);
        assert_eq!(f.state().thrust_n, 0.0, "the engine failed");
        f.start_step("cutoff").ok();
        fly_for(&mut f, 1.0, |f| level(f, 0.74));
        assert!(f.start_phase() != "running" && f.state().thrust_n == 0.0, "no relight");
    }

    #[test]
    fn a_fire_on_the_take_off_roll_and_the_abort() {
        let mut f = flight(jets::all()[0], 0.0, 0.0, false);
        f.failures.plan(Failure::EngineFire, When::Roll(100.0));
        let mut fired_at = None;
        for i in 0..60 * 60 {
            let fire = f.failures.fire();
            if fire && fired_at.is_none() {
                fired_at = Some(f.state().speed as f64 / KT);
            }
            // Abort: the throttle to idle and full brakes, then the throttle to OFF once stopped.
            let c = if fire {
                iaf_flight::Controls { throttle: 0.0, brakes: true, ..f.controls() }
            } else {
                iaf_flight::Controls { throttle: 1.0, brakes: false, gear_down: true, ..f.controls() }
            };
            f.set_controls(c);
            if fire && f.state().speed < 0.5 && f.start_phase() == "running" {
                f.start_step("cutoff").unwrap();
            }
            f.step(1.0 / 60.0);
            if let Some(kt) = fired_at.filter(|_| !f.failures.fire()) {
                println!("fire on the roll at {kt:.0} kt, out after {:.1} s", i as f64 / 60.0);
                break;
            }
        }
        assert!(fired_at.is_some_and(|kt| (100.0..110.0).contains(&kt)), "{fired_at:?}");
        assert!(!f.failures.fire() && f.state().on_ground);
    }

    #[test]
    fn a_flameout_and_the_air_start() {
        let mut f = flight(jets::all()[1], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::Flameout);
        fly_for(&mut f, 20.0, |f| level(f, 0.5));
        let s = f.state();
        assert!(f.start_phase() != "running" && s.thrust_n == 0.0 && s.rpm < 52.0, "{} {}", f.start_phase(), s.rpm);
        // The air start: throttle to OFF, then up (windmilling above 12 %).
        f.start_step("cutoff").ok();
        f.set_controls(level(&f, 0.0));
        f.set_engine_on(true);
        fly_for(&mut f, 30.0, |f| level(f, 0.3));
        assert_eq!(f.start_phase(), "running", "relit");
    }

    #[test]
    fn hydraulic_failures() {
        // System A: the speed brakes stay shut; the flight controls fly on B.
        let mut f = flight(jets::all()[0], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::HydA);
        fly_for(&mut f, 3.0, |f| iaf_flight::Controls { brakes: true, ..level(f, 0.74) });
        assert!(f.surfaces().dsb < 0.1, "speed brakes {}", f.surfaces().dsb);
        // System B: the lever does not lower the gear; ALT GEAR does.
        let mut f = flight(jets::all()[0], 1000.0, 200.0 * KT, true);
        f.failures.start(Failure::HydB);
        let up = f.state().gear;
        fly_for(&mut f, 10.0, |f| iaf_flight::Controls { gear_down: true, ..level(f, 0.6) });
        assert_eq!(f.state().gear, up, "the lever alone leaves the gear up");
        f.alt_gear = true;
        fly_for(&mut f, 10.0, |f| iaf_flight::Controls { gear_down: true, ..level(f, 0.6) });
        assert!(f.state().gear < 0.01, "ALT GEAR: the gear down ({} from {up})", f.state().gear);
        // Parked with system B lost: the parking brake holds and leaves the accumulators full; the pedals use them.
        let mut f = flight(jets::all()[0], 0.0, 0.0, false);
        f.failures.start(Failure::HydB);
        f.set_switch("parking_brake", 1);
        fly_for(&mut f, 100.0, |f| iaf_flight::Controls { brakes: false, throttle: 0.0, ..f.controls() });
        assert_eq!(f.failures.accumulator_s(), iaf_flight::sixdof::failures::ACCUMULATOR_S);
        f.set_switch("parking_brake", 0);
        fly_for(&mut f, 10.0, |f| iaf_flight::Controls { brakes: true, throttle: 0.0, ..f.controls() });
        assert!(f.failures.accumulator_s() < 70.0, "the pedals: {}", f.failures.accumulator_s());
        // Spent by the pedals, the parking brake no longer holds either.
        fly_for(&mut f, 80.0, |f| iaf_flight::Controls { brakes: true, throttle: 0.0, ..f.controls() });
        f.set_switch("parking_brake", 1);
        assert_eq!(f.failures.accumulator_s(), 0.0);
        assert_eq!(f.failures.brakes(1.0, 0.1), 0.0, "no braking left");
    }

    #[test]
    fn the_gear_fault_holds_the_gear_down() {
        // The F-35I's gear fault (the Eielson crash, research/training.md §3.4): lowered, it stays down.
        let mut f = flight(jets::all()[2], 1000.0, 200.0 * KT, true);
        fly_for(&mut f, 10.0, |f| iaf_flight::Controls { gear_down: true, ..level(f, 0.6) });
        assert!(f.state().gear < 0.01);
        f.failures.start(Failure::GearFault);
        fly_for(&mut f, 10.0, |f| level(f, 0.6));
        assert!(f.state().gear < 0.01, "the handle up leaves it down: {}", f.state().gear);
    }

    #[test]
    fn generators_and_the_epu() {
        let mut f = flight(jets::all()[0], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::GenMain);
        fly_for(&mut f, 5.0, |f| level(f, 0.74));
        assert_eq!(f.power(), 2, "the standby generator carries the jet");
        f.failures.start(Failure::GenBoth);
        fly_for(&mut f, 5.0, |f| level(f, 0.74));
        assert_eq!(f.power(), 1, "both off line, no EPU yet");
        f.set_epu(true); // the cockpit's EPU runs (its automatic start, or the switch at ON)
        fly_for(&mut f, 5.0, |f| level(f, 0.74));
        assert_eq!(f.power(), 2, "the EPU holds the emergency buses");
        // The F-35I's IPP is its emergency power.
        let mut f = flight(jets::all()[2], 3048.0, 300.0 * KT, true);
        f.failures.start(Failure::GenMain); // its one starter/generator
        fly_for(&mut f, 5.0, |f| level(f, 0.74));
        assert_eq!(f.power(), 2);
    }

    #[test]
    fn standby_gains_fly_with_fixed_gains() {
        let mut f = flight(jets::all()[0], 3048.0, 350.0 * KT, true);
        f.failures.start(Failure::StandbyGains);
        fly_for(&mut f, 20.0, |f| level(f, 0.74));
        let s = f.state();
        println!("standby gains, 20 s: alt {:.0} m, g {:.2}, LEF {:.1}", s.position.z, s.g, f.surfaces().dlef);
        assert!((s.position.z - 3048.0).abs() < 150.0, "flies level: {}", s.position.z);
        assert!(f.surfaces().dlef.abs() < 0.5, "the leading-edge flaps at 0° with the gear handle up");
    }
}

/// One of the Ra'am's figures against TO 1F-15E-1: the model's value, the TO's and the tolerance (in the figure's
/// unit).
struct ToCheck {
    name: &'static str,
    model: f64,
    to: f64,
    tol: f64,
}

/// The CFTs' drag index (TO 1F-15E-1 fig. A1-1, "Two -4 CFTs": 20.1). The TO's indexes start from the F-15E without
/// them; the model's Ra'am always carries its CFTs, so a TO index is flown as its excess over this.
const CFT_DI: f64 = 20.1;

/// The -4 CFTs with four AIM-7 and four AIM-9 (the acceleration and envelope samples' load): fig. A1-1's 20.1, 2.3
/// per AIM-7 on a CFT station and 2.1 per AIM-9 on a wing station.
const DI_8_MISSILES: f64 = CFT_DI + 4.0 * 2.3 + 4.0 * 2.1;

/// One TO drag index as ΔCD on the F-15's wing at Mach 0.8 (`fit_raam`).
const RAAM_DI_UNIT: f64 = 2.0387e-4;

/// A jet flown on a flight manual's charts: one drag index is `di_unit` of ΔCD on the F-15's wing, counted from the
/// index `di0` the model's own drag holds. Each figure is quasi-steady on the level trim, a standard day.
struct ToJet<'a> {
    jet: &'a Jet,
    di_unit: f64,
    di0: f64,
}

fn sound(alt: f64) -> f64 {
    air(alt as f32).sound as f64
}

impl ToJet<'_> {
    fn stores(&self, di: f64) -> f64 {
        (di - self.di0) * self.di_unit * self.jet.airframe.s / jets::DI_AREA
    }

    /// Both engines' thrust (N) and fuel flow (kg/s) at `p` percent power.
    fn both(&self, p: f64, v: f64, alt: f64) -> (f64, f64) {
        let e = Engine { power: p };
        let t = e.thrust(&self.jet.engine, v / sound(alt), alt);
        (2.0 * t, 2.0 * e.fuel_flow(&self.jet.engine, t, v / sound(alt), alt))
    }

    /// The excess thrust over the weight (g) at `p` percent power.
    fn excess(&self, w_lb: f64, di: f64, p: f64, alt: f64, mach: f64) -> f64 {
        let j = self.jet.at_weight(w_lb);
        let v = mach * sound(alt);
        let d = level_trim(&j, &j.airframe, alt, v, self.stores(di)).thrust_needed;
        (self.both(p, v, alt).0 - d) / (j.airframe.mass * 9.806_65)
    }

    /// The altitude (ft) where the best subsonic Ps is 500 ft/min (the combat ceiling charts, fig. A4-7).
    fn ceiling(&self, w_lb: f64, di: f64, p: f64) -> f64 {
        let ps = |h: f64| {
            (25..=49)
                .map(|m| m as f64 * 0.02)
                .map(|m| self.excess(w_lb, di, p, h * FT, m) * m * sound(h * FT))
                .fold(f64::MIN, f64::max)
        };
        let (mut lo, mut hi) = (20_000.0, 70_000.0);
        for _ in 0..30 {
            let mid = 0.5 * (lo + hi);
            if ps(mid) > 2.54 { lo = mid } else { hi = mid }
        }
        lo
    }

    /// The level top speed (Mach) at `p` percent power, from Mach `from` down: the first Mach with an excess, in 0.01
    /// steps, then to 1e-5 by bisection. With no excess at any Mach (no level flight at that power), the Mach of the
    /// least deficit less 5 × that deficit (g), so a fit sees the figure move smoothly.
    fn vmax(&self, w_lb: f64, di: f64, p: f64, alt: f64, from: f64) -> f64 {
        let mut m = from;
        let mut least = (f64::MIN, m);
        while m > 0.3 {
            let e = self.excess(w_lb, di, p, alt, m);
            if e >= 0.0 {
                let (mut lo, mut hi) = (m, m + 0.01);
                while hi - lo > 1e-5 {
                    let mid = 0.5 * (lo + hi);
                    if self.excess(w_lb, di, p, alt, mid) >= 0.0 { lo = mid } else { hi = mid }
                }
                return lo;
            }
            if e > least.0 {
                least = (e, m);
            }
            m -= 0.01;
        }
        least.1 + 5.0 * least.0
    }

    /// Seconds of level acceleration from Mach `from` to `to` at `p` percent power, in steps of `dt` s.
    fn accel(&self, w_lb: f64, di: f64, p: f64, alt: f64, (from, to): (f64, f64), dt: f64) -> f64 {
        let (mut m, mut t) = (from, 0.0);
        while t < 600.0 {
            let dm = self.excess(w_lb, di, p, alt, m) * 9.806_65 * dt / sound(alt);
            if m + dm >= to {
                // The last step's share to `to`.
                return t + dt * (to - m) / dm;
            }
            m += dm;
            t += dt;
        }
        t
    }

    /// Minutes of military climb from sea level to `top_ft` at `kcas` / `mach`, by energy height in 100 ft steps, the
    /// weight held (fig. A4-1).
    fn climb(&self, w_lb: f64, di: f64, kcas: f64, mach: f64, top_ft: f64) -> f64 {
        let j = self.jet.at_weight(w_lb);
        let tas = |h: f64| {
            let a = air(h as f32);
            (kcas * KT * (1.225 / a.rho as f64).sqrt()).min(mach * a.sound as f64)
        };
        let mut time = 0.0;
        for i in 0..(top_ft / 100.0) as usize {
            let (h0, h1) = (i as f64 * 100.0 * FT, (i + 1) as f64 * 100.0 * FT);
            let (v0, v1) = (tas(h0), tas(h1));
            let (hm, vm) = (0.5 * (h0 + h1), 0.5 * (v0 + v1));
            let d = level_trim(&j, &j.airframe, hm, vm, self.stores(di)).thrust_needed;
            let ps = (self.both(50.0, vm, hm).0 - d) * vm / (j.airframe.mass * 9.806_65);
            time += ((h1 - h0) + (v1 * v1 - v0 * v0) / (2.0 * 9.806_65)) / ps;
        }
        time / 60.0
    }

    /// Both engines' fuel flow (lb/h) in level flight at `w_lb`, `alt_ft`, true airspeed `ktas`.
    fn cruise(&self, w_lb: f64, di: f64, alt_ft: f64, ktas: f64) -> f64 {
        let j = self.jet.at_weight(w_lb);
        let (alt, v) = (alt_ft * FT, ktas * KT);
        let t = level_trim(&j, &j.airframe, alt, v, self.stores(di)).thrust_needed;
        2.0 * Engine { power: 50.0 }.fuel_flow(&self.jet.engine, t / 2.0, v / sound(alt), alt) / 0.453_592_37 * 3600.0
    }

    /// The load factor `p` percent power sustains at `mach`, up to `max`: the level trim at n × the weight.
    fn turn(&self, w_lb: f64, p: f64, alt: f64, mach: f64, max: f64) -> f64 {
        let v = mach * sound(alt);
        let t = self.both(p, v, alt).0;
        let (mut lo, mut hi) = (0.5, max);
        for _ in 0..24 {
            let n = 0.5 * (lo + hi);
            let j = self.jet.at_weight(w_lb * n);
            if level_trim(&j, &j.airframe, alt, v, self.stores(self.di0)).thrust_needed < t { lo = n } else { hi = n }
        }
        lo
    }
}

/// The Ra'am's figures against TO 1F-15E-1's appendix A (two F100-PW-220s, a standard day; modern-iaf/docs/
/// flight-model.md §9.24), each quasi-steady on the level trim. `jet` flies the TO's engines; one TO drag index is
/// `di_unit` of ΔCD on the F-15's wing. "sample": the TO's own sample answer; "read": read off the chart's scan, the
/// tolerance the reading's.
fn raam_to_checks(jet: &Jet, di_unit: f64) -> Vec<ToCheck> {
    let to = ToJet { jet, di_unit, di0: CFT_DI };
    let excess = |w_lb: f64, di: f64, p: f64, alt: f64, mach: f64| to.excess(w_lb, di, p, alt, mach);
    let ceiling = |w_lb: f64, di: f64, p: f64| to.ceiling(w_lb, di, p);
    // Fig. A9-40: 58,100 lb, eight missiles, maximum thrust, 10,000 ft, from 250 KCAS (Mach 0.44): seconds to `to`.
    let accel = |m: f64| to.accel(58_100.0, DI_8_MISSILES, 100.0, 10_000.0 * FT, (0.44, m), 0.02);
    // Fig. A4-1: military thrust, 60,000 lb, drag index 120, sea level to 20,000 ft at 310 KCAS / Mach 0.74 (the
    // schedule for indexes over 100).
    let climb = || to.climb(60_000.0, 120.0, 310.0, 0.74, 20_000.0);
    let cruise = |w_lb: f64, di: f64, alt_ft: f64, ktas: f64| to.cruise(w_lb, di, alt_ft, ktas);
    let j50 = jet.at_weight(50_000.0);
    let pct = |name, model, to, p: f64| ToCheck { name, model, to, tol: to * p };
    let abs = |name, model, to, tol| ToCheck { name, model, to, tol };
    // The level top speed (m/s) at `p` percent power, from Mach `from` down.
    let vmax_v = |w_lb: f64, di: f64, p: f64, alt: f64, from: f64| to.vmax(w_lb, di, p, alt, from) * sound(alt);
    let mut checks = vec![
        pct("1 g stall, 59,665 lb, power off, KCAS (fig. A1-6)", stall_speed(jet) / KT, 155.0, 0.03),
        pct(
            "approach, 50,000 lb, flaps down, kt (fig. B8-1, sample)",
            approach_speed(&j50, 0.0, jet.final_alpha, 3.0, jet.tef_deg, 0.0).0 / KT,
            174.1,
            0.03,
        ),
        pct(
            "cruise, 55,000 lb, 30,000 ft, Mach 0.85, DI 18.6, lb/h (fig. B5-13, sample)",
            cruise(55_000.0, 18.6, 30_000.0, 0.85 * 589.4),
            6_600.0,
            0.03,
        ),
        pct(
            "combat ceiling, max, 55,000 lb, DI 18.6, ft (fig. A4-7, sample)",
            ceiling(55_000.0, 18.6, 100.0),
            49_700.0,
            0.03,
        ),
        pct("combat ceiling, max, 40,000 lb, DI 0, ft (read)", ceiling(40_000.0, 0.0, 100.0), 55_760.0, 0.03),
        pct("combat ceiling, max, 40,000 lb, DI 160, ft (read)", ceiling(40_000.0, 160.0, 100.0), 50_990.0, 0.03),
        pct("combat ceiling, max, 65,000 lb, DI 0, ft (read)", ceiling(65_000.0, 0.0, 100.0), 46_660.0, 0.03),
        pct("combat ceiling, max, 65,000 lb, DI 160, ft (read)", ceiling(65_000.0, 160.0, 100.0), 42_230.0, 0.03),
        pct("combat ceiling, mil, 40,000 lb, DI 0, ft (read)", ceiling(40_000.0, 0.0, 50.0), 48_260.0, 0.03),
        pct("combat ceiling, mil, 40,000 lb, DI 160, ft (read)", ceiling(40_000.0, 160.0, 50.0), 36_300.0, 0.03),
        pct("combat ceiling, mil, 55,000 lb, DI 0, ft (read)", ceiling(55_000.0, 0.0, 50.0), 41_620.0, 0.03),
        pct("combat ceiling, mil, 55,000 lb, DI 160, ft (read)", ceiling(55_000.0, 160.0, 50.0), 30_000.0, 0.03),
        abs("climb SL to 20,000 ft, mil, 60,000 lb, DI 120, min (fig. A4-1, read)", climb(), 5.2, 0.4),
        abs(
            "250 KCAS to Mach 0.8, max, 10,000 ft, 58,100 lb, eight missiles, s (fig. A9-40, read)",
            accel(0.8),
            22.3,
            1.0,
        ),
        abs("250 KCAS to Mach 0.9, s (read)", accel(0.9), 29.0, 1.0),
        abs("250 KCAS to Mach 1.0, s (read)", accel(1.0), 41.8, 1.5),
        abs(
            "excess at Mach 1.07, max, 10,000 ft, 58,100 lb, g (fig. A9-40, read)",
            excess(58_100.0, DI_8_MISSILES, 100.0, 3048.0, 1.07),
            0.03,
            0.01,
        ),
        abs(
            "excess at Mach 0.88, mil, 10,000 ft, 58,100 lb, g (read)",
            excess(58_100.0, DI_8_MISSILES, 50.0, 3048.0, 0.88),
            0.03,
            0.01,
        ),
        abs(
            "excess at Mach 1.28, max, 40,000 ft, 58,100 lb, g (read)",
            excess(58_100.0, DI_8_MISSILES, 100.0, 40_000.0 * FT, 1.28),
            0.03,
            0.01,
        ),
        abs(
            "excess at Mach 1.44, max, 35,000 ft, 52,500 lb, g (figs. A9-1 to A9-14, sample)",
            excess(52_500.0, DI_8_MISSILES, 100.0, 35_000.0 * FT, 1.44),
            0.03,
            0.01,
        ),
        abs(
            "excess at Mach 1.52, max, 35,000 ft, 52,500 lb, g (sample)",
            excess(52_500.0, DI_8_MISSILES, 100.0, 35_000.0 * FT, 1.52),
            0.0,
            0.01,
        ),
    ];
    // Fig. A5-28, all of it: each speed's fuel flow at index 0 and at its highest index, and military power's fuel
    // flow and top speed at each index. The two slowest rows at 40,000 ft burn more than military power's flow (the
    // afterburner's range), so they stay out.
    for (alt_ft, rows, mil, vmax) in A5_28 {
        for (r, row) in rows.iter().enumerate() {
            let kt = 360.0 + 40.0 * r as f64;
            if row[0] == 0.0 || row[0] > mil[0] {
                continue;
            }
            let last = (0..9).rev().find(|&c| row[c] > 0.0).unwrap();
            for c in if last > 0 { vec![0, last] } else { vec![0] } {
                let di = 20.0 * c as f64;
                let name = format!("A5-28 cruise, {alt_ft} ft, {kt} KTAS, DI {di}, lb/h");
                checks.push(pct(leak(name), cruise(55_000.0, di, alt_ft, kt), row[c], 0.03));
            }
        }
        for c in (0..9).filter(|&c| vmax[c] > 0.0) {
            let di = 20.0 * c as f64;
            let alt = alt_ft * FT;
            let top = vmax_v(55_000.0, di, 50.0, alt, 1.3);
            let name = format!("A5-28 military top speed, {alt_ft} ft, DI {di}, Mach");
            checks.push(pct(leak(name), top / sound(alt), vmax[c] * KT / sound(alt), 0.02));
            let name = format!("A5-28 military fuel flow at the TO's top speed, {alt_ft} ft, DI {di}, lb/h");
            let v = vmax[c] * KT;
            let t = to.both(50.0, v, alt);
            checks.push(pct(leak(name), t.1 / 0.453_592_37 * 3600.0, mil[c], 0.03));
        }
    }
    checks
}

fn leak(s: String) -> &'static str {
    Box::leak(s.into_boxed_str())
}

/// The Ra'am on the TO's engines, the F100-PW-220 (14,370 / 23,450 lbf, the SAC F-15C's), installed as its own -229s
/// and with their fuel consumption.
fn raam_on_220(raam: &Jet) -> Jet {
    let e = EngineSpec::rated("F100-PW-220", 14_370.0, 23_450.0, 3.0, raam.engine.tsfc);
    let engine =
        EngineSpec { name: e.name, mil_scale: e.mil_scale, max_scale: e.max_scale, h_mil: e.h_mil, ..raam.engine };
    Jet { engine, ..*raam }
}

impl ToCheck {
    /// A figure of the earlier fits (the samples, the charts' points read, fig. A5-28's four cruise points and its five
    /// military top speeds) or one of fig. A5-28's military fuel flows (the engines' thrust); false: the rest of fig.
    /// A5-28, printed for the record (modern-iaf/docs/flight-model.md §9.24).
    fn primary(&self) -> bool {
        const EARLIER: [&str; 9] = [
            "A5-28 cruise, 30000 ft, 440 KTAS, DI 0,",
            "A5-28 cruise, 30000 ft, 440 KTAS, DI 160,",
            "A5-28 cruise, 20000 ft, 360 KTAS, DI 0,",
            "A5-28 cruise, 35000 ft, 480 KTAS, DI 0,",
            "A5-28 military top speed, 20000 ft, DI 0,",
            "A5-28 military top speed, 20000 ft, DI 160,",
            "A5-28 military top speed, 30000 ft, DI 0,",
            "A5-28 military top speed, 30000 ft, DI 160,",
            "A5-28 military top speed, 40000 ft, DI 0,",
        ];
        !self.name.starts_with("A5-28")
            || self.name.starts_with("A5-28 military fuel flow")
            || EARLIER.iter().any(|f| self.name.starts_with(f))
    }
}

fn print_checks(checks: &[ToCheck]) {
    for c in checks {
        let e = (c.model - c.to) / c.tol;
        println!("  {:<86} {:>9.3}  TO {:>9.3} ± {:<8.3} {:+5.2}", c.name, c.model, c.to, c.tol, e);
    }
}

#[test]
fn raam_flies_the_f15e_figures() {
    // The F-15I's lift, drag and installed engines against TO 1F-15E-1's appendix A, flown on the TO's -220s
    // (`raam_to_checks`, modern-iaf/docs/flight-model.md §9.24), the tolerances set before the fit: the figures of the
    // earlier fits (`ToCheck::primary`) within 1 × their tolerance; the rest of fig. A5-28, which no smooth drag table
    // meets together (§9.24), within 2.75 ×.
    let raam = jets::all()[3];
    println!("Ra'am on -220s against TO 1F-15E-1:");
    let checks = raam_to_checks(&raam_on_220(&raam), RAAM_DI_UNIT);
    print_checks(&checks);
    for c in &checks {
        let e = ((c.model - c.to) / c.tol).abs();
        let bound = if c.primary() { 1.0 } else { 2.75 };
        assert!(e <= bound, "{}: {:.3} against {:.3} ± {:.3}", c.name, c.model, c.to, c.tol);
    }
    // The level top speeds, printed: on the TO's -220s at the envelope sample's 35,000 ft (Mach 1.52), and on the jet's
    // own -229s (no published chart): what the player flies.
    let on_220 = raam_on_220(&raam).at_weight(52_500.0);
    let di = (DI_8_MISSILES - CFT_DI) * RAAM_DI_UNIT * raam.airframe.s / jets::DI_AREA;
    let v = iaf_flight::sixdof::flight::top_speed(&on_220, 35_000.0 * FT, di);
    println!(
        "Ra'am on -220s: top speed at 35,000 ft, 52,500 lb, eight missiles: Mach {:.3} (TO 1.52)",
        v / sound(35_000.0 * FT)
    );
    for (alt_ft, di) in [(0.0, 0.0), (35_000.0, DI_8_MISSILES - CFT_DI), (40_000.0, 0.0)] {
        let alt = alt_ft * FT;
        let v = iaf_flight::sixdof::flight::top_speed(
            &raam.at_weight(52_500.0),
            alt,
            di * RAAM_DI_UNIT * raam.airframe.s / jets::DI_AREA,
        );
        println!(
            "Ra'am on -229s: top speed at {alt_ft} ft, 52,500 lb, index {:.1} over the CFTs: Mach {:.2}",
            di,
            v / sound(alt)
        );
    }
    println!("Ra'am on its -229s (the TO's figures are the -220's; no -229 chart is published):");
    print_checks(&raam_to_checks(&raam, RAAM_DI_UNIT));
    // The flaps on their switch (30° at the F-16's flap rate: 6 s of travel): down below 240 KCAS, the gear handle does
    // nothing to them; blown up past 250 KCAS, they stay up until below 240.
    // Flies `secs` with the flap switch at `flaps`, the calibrated airspeed held at `kt` (incompressible, near enough).
    let at = |f: &mut SixDof, kt: f64, flaps: f32, secs: f64| {
        let c = iaf_flight::Controls { throttle: 0.5, flaps, ..Default::default() };
        for _ in 0..(secs * 60.0) as usize {
            let mut b = *f.body();
            b.vel = b.vel * (kt * KT * (1.225 / rho(1000.0)).sqrt() / b.vel.length());
            f.set_body(b);
            f.set_controls(c);
            f.step(1.0 / 60.0);
        }
        f.surfaces().dtef
    };
    let mut f = flight(raam, 1000.0, 200.0 * KT, true);
    assert_eq!(at(&mut f, 200.0, 1.0, 6.0), raam.tef_deg, "down below 240 kt");
    let gear = iaf_flight::Controls { throttle: 0.5, flaps: 0.0, gear_down: true, ..Default::default() };
    fly_for(&mut f, 6.0, |_| gear);
    assert_eq!(f.surfaces().dtef, 0.0, "the gear handle does not lower them");
    assert_eq!(at(&mut f, 200.0, 1.0, 6.0), raam.tef_deg);
    at(&mut f, 260.0, 1.0, 0.5);
    assert_eq!(at(&mut f, 245.0, 1.0, 8.0), 0.0, "blown up past 250 kt, they stay up above 240 kt");
    assert_eq!(at(&mut f, 230.0, 1.0, 6.0), raam.tef_deg, "back down below 240 kt");
    let mut f = flight(raam, 1000.0, 245.0 * KT, true);
    assert_eq!(at(&mut f, 245.0, 1.0, 6.0), raam.tef_deg, "lowered between 240 and 250 kt");
    // Full-stick rolls at 10,000 ft, printed: TP-1538's control system on the Ra'am's span and inertia (the F-15's
    // full-stick rate is open, §9.24).
    for kt in [250.0, 350.0, 450.0] {
        let mut f = flight(raam, 3048.0, kt * KT, true);
        let hold = iaf_flight::Controls { throttle: 0.74, ..f.controls() };
        let t = roll_time(&mut f, 360.0, hold);
        let mut f = flight(raam, 3048.0, kt * KT, true);
        let t90 = roll_time(&mut f, 90.0, hold);
        println!("Ra'am: full-stick roll at {kt} kt TAS, 10,000 ft: 90° in {t90:.2} s, 360° in {t:.2} s");
    }
}

#[test]
#[ignore = "the Ra'am's single-engine, glide, take-off and go-around figures, run once: cargo test --release -p iaf-flight --test sixdof raam_manual -- --ignored --nocapture"]
fn raam_manual_figures() {
    // The Ra'am's single-engine, glide, take-off and go-around figures (modern-iaf/docs/flight-model.md §9.24), on the
    // 6-DoF with the game's own engine loss: the original's damage flags through `set_damage` (flag 2 the left engine,
    // 3 the right: one gone halves the thrust, both leave none). The Ra'am on its -229s with its CFTs, a standard day.
    // Each point: `ps` holds the speed and height for 10 s (the engine spooled, the gear and flaps where the controls
    // put them), then flies 3 s free with the stick neutral (the control system's 1 g): the energy height's rate, the
    // climb the jet has at that speed.
    let raam = jets::all()[3];
    let tas = |kcas: f64, alt: f64| kcas * KT * (1.225 / rho(alt)).sqrt();
    let ps = |w_lb: f64, alt: f64, v: f64, throttle: f32, flags: u32, gear: bool, flaps: f32| {
        let mut f = flight(raam.at_weight(w_lb), alt, v, true);
        f.set_damage(flags, true);
        let c = iaf_flight::Controls { throttle, gear_down: gear, flaps, ..f.controls() };
        for _ in 0..600 {
            let mut b = *f.body();
            b.vel = b.vel * (v / b.vel.length());
            b.pos.z = -alt;
            f.set_body(b);
            f.set_controls(c);
            f.step(1.0 / 60.0);
        }
        let e = |f: &SixDof| f.state().position.z + f.body().vel.length().powi(2) / (2.0 * 9.806_65);
        let e0 = e(&f);
        fly_for(&mut f, 3.0, |_| c);
        (e(&f) - e0) / 3.0
    };
    let fpm = 60.0 / FT;
    // The engine loss as the sim flies it: one engine's flag halves the thrust.
    let thrust = |flags: u32| {
        let mut f = flight(raam, 3048.0, 350.0 * KT, true);
        f.set_damage(flags, true);
        fly_for(&mut f, 6.0, |f| iaf_flight::Controls { throttle: 1.0, ..f.controls() });
        f.state().thrust_n
    };
    let (two, one) = (thrust(0), thrust(1 << 2));
    println!("Ra'am, max thrust at 10,000 ft, 350 kt: two engines {two:.0} N, one {one:.0} N");
    assert!((one / two - 0.5).abs() < 0.02, "one engine gone halves the thrust");
    const ONE: u32 = 1 << 2;
    const NONE: u32 = (1 << 2) | (1 << 3);

    // 1. The single-engine ceiling: the height where the best climb at any speed falls to 100 ft/min, 50,000 lb.
    let best = |w: f64, alt: f64, thr: f32| {
        (30..=45)
            .map(|m| m as f64 * 0.02)
            .map(|m| (ps(w, alt, m * sound(alt), thr, ONE, false, 0.0), m))
            .fold((f64::MIN, 0.0), |a, b| if b.0 > a.0 { b } else { a })
    };
    for (thr, name) in [(1.0, "max"), (0.74, "military")] {
        let (mut lo, mut hi) = (0.0, 50_000.0);
        for _ in 0..12 {
            let mid = 0.5 * (lo + hi);
            if best(50_000.0, mid * FT, thr).0 * fpm > 100.0 { lo = mid } else { hi = mid }
        }
        println!(
            "1. single-engine ceiling, 50,000 lb, {name}: {lo:.0} ft (best at Mach {:.2})",
            best(50_000.0, lo * FT, thr).1
        );
    }
    // 2. The single-engine level top speed, 50,000 lb: from Mach 1.3 down, the first speed the jet holds (1,000 ft for
    // low level: the test's ground is at 0).
    for (alt_ft, thr, name) in
        [(1_000.0, 1.0, "max"), (1_000.0, 0.74, "military"), (20_000.0, 1.0, "max"), (20_000.0, 0.74, "military")]
    {
        let alt = alt_ft * FT;
        let mut m = 1.3;
        while m > 0.3 && ps(50_000.0, alt, m * sound(alt), thr, ONE, false, 0.0) < 0.0 {
            m -= 0.01;
        }
        println!(
            "2. single-engine top speed, 50,000 lb, {alt_ft} ft, {name}: Mach {m:.2} ({:.0} KTAS)",
            m * sound(alt) / KT
        );
    }
    // 3. The glide with both engines gone, 45,000 lb, gear and flaps up, 10,000 ft: the speed of the best ratio.
    let (mut ratio, mut at) = (0.0, 0.0);
    for kcas in (180..=360).step_by(10) {
        let v = tas(kcas as f64, 3048.0);
        let sink = -ps(45_000.0, 3048.0, v, 0.0, NONE, false, 0.0);
        if v / sink > ratio {
            (ratio, at) = (v / sink, kcas as f64);
        }
    }
    let sink = -ps(45_000.0, 3048.0, tas(at, 3048.0), 0.0, NONE, false, 0.0) * fpm;
    println!(
        "3. glide, 45,000 lb, 10,000 ft, both engines gone: best {at:.0} KCAS, ratio {ratio:.1}, sink {sink:.0} ft/min ({:.1} NM per 1,000 ft)",
        ratio * 1000.0 * FT / 1852.0
    );
    // 4. The take-off climb on one engine, max thrust, 500 ft over the test's ground at 0, flaps down: gear down and up.
    for w in [50_000.0, 60_000.0, 68_000.0] {
        for (gear, name) in [(true, "gear down"), (false, "gear up")] {
            let r: Vec<String> = [180.0, 200.0, 230.0]
                .iter()
                .map(|kcas| format!("{kcas:.0} kt {:+.0}", ps(w, 152.4, tas(*kcas, 152.4), 1.0, ONE, gear, 1.0) * fpm))
                .collect();
            println!("4. take-off climb, one engine max, {w:.0} lb, flaps down, {name}: ft/min {}", r.join(", "));
        }
    }
    // 5. The go-around on one engine, max thrust, 1,000 ft, gear and flaps down, at the approach's speeds.
    for w in [40_000.0, 45_000.0, 50_000.0] {
        let r: Vec<String> = [150.0, 170.0, 190.0]
            .iter()
            .map(|kcas| format!("{kcas:.0} kt {:+.0}", ps(w, 304.8, tas(*kcas, 304.8), 1.0, ONE, true, 1.0) * fpm))
            .collect();
        let two = ps(w, 304.8, tas(170.0, 304.8), 1.0, 0, true, 1.0) * fpm;
        println!(
            "5. go-around, one engine max, {w:.0} lb, gear and flaps down: ft/min {} (two engines at 170 kt {two:+.0})",
            r.join(", ")
        );
    }
}

/// The smoothness and the pulls of a fit's table at `p[o..]` (rows `xr` by columns `xc`): its second derivatives over σ
/// `sr` along the rows and `sc` along the columns, and each cell's distance from its start `p0` over σ `pull`.
fn smooth_grid(
    r: &mut Vec<f64>,
    (p, p0): (&[f64], &[f64]),
    o: usize,
    (xr, xc): (&[f64], &[f64]),
    (sr, sc): (f64, f64),
    pull: f64,
) {
    // The second derivative through three points (x, y).
    let d2 = |x: [f64; 3], y: [f64; 3]| {
        2.0 * ((y[2] - y[1]) / (x[2] - x[1]) - (y[1] - y[0]) / (x[1] - x[0])) / (x[2] - x[0])
    };
    let k = |i: usize, j: usize| p[o + i * xc.len() + j];
    for i in 0..xr.len() {
        for j in 0..xc.len() {
            if i > 0 && i + 1 < xr.len() {
                r.push(d2([xr[i - 1], xr[i], xr[i + 1]], [k(i - 1, j), k(i, j), k(i + 1, j)]) / sr);
            }
            if j > 0 && j + 1 < xc.len() {
                r.push(d2([xc[j - 1], xc[j], xc[j + 1]], [k(i, j - 1), k(i, j), k(i, j + 1)]) / sc);
            }
            r.push((k(i, j) - p0[o + i * xc.len() + j]) / pull);
        }
    }
}

/// Least squares of `resid` over the parameters `free`, by Levenberg–Marquardt from `p`: `scale` each parameter's step,
/// `tie` applied after every move, `rounds` rounds on `threads` threads; `errors` the figures' errors in tolerances,
/// printed each round.
fn least_squares(
    mut p: Vec<f64>,
    scale: &[f64],
    free: &[usize],
    tie: &(impl Fn(&mut Vec<f64>) + Sync),
    resid: &(impl Fn(&[f64]) -> Vec<f64> + Sync),
    (rounds, threads): (usize, usize),
    errors: impl Fn(&[f64]) -> Vec<f64>,
) -> Vec<f64> {
    let ss = |r: &[f64]| r.iter().map(|e| e * e).sum::<f64>();
    let mut r = resid(&p);
    let mut lambda = 1e-2;
    for round in 0..rounds {
        // The Jacobian by forward differences of one scale step, its columns over the threads.
        let cols: Vec<Vec<f64>> = std::thread::scope(|s| {
            let hs: Vec<_> = (0..threads)
                .map(|t| {
                    let (p, r) = (&p, &r);
                    s.spawn(move || {
                        (t..free.len())
                            .step_by(threads)
                            .map(|f| {
                                let i = free[f];
                                let mut q = p.clone();
                                q[i] += scale[i];
                                tie(&mut q);
                                let rq = resid(&q);
                                (f, rq.iter().zip(r).map(|(a, b)| a - b).collect::<Vec<f64>>())
                            })
                            .collect::<Vec<_>>()
                    })
                })
                .collect();
            let mut cols = vec![vec![]; free.len()];
            for h in hs {
                for (i, c) in h.join().unwrap() {
                    cols[i] = c;
                }
            }
            cols
        });
        let n = free.len();
        let a: Vec<Vec<f64>> =
            (0..n).map(|i| (0..n).map(|j| cols[i].iter().zip(&cols[j]).map(|(x, y)| x * y).sum()).collect()).collect();
        let g: Vec<f64> = (0..n).map(|i| cols[i].iter().zip(&r).map(|(x, y)| x * y).sum()).collect();
        let s0 = ss(&r);
        loop {
            // (A + λ diag A) δ = −g, by Gaussian elimination with partial pivoting.
            let mut m: Vec<Vec<f64>> = (0..n)
                .map(|i| {
                    let mut row = a[i].clone();
                    row[i] += lambda * a[i][i] + 1e-9;
                    row.push(-g[i]);
                    row
                })
                .collect();
            for c in 0..n {
                let piv = (c..n).max_by(|&x, &y| m[x][c].abs().total_cmp(&m[y][c].abs())).unwrap();
                m.swap(c, piv);
                for rr in c + 1..n {
                    let f = m[rr][c] / m[c][c];
                    for k in c..=n {
                        m[rr][k] -= f * m[c][k];
                    }
                }
            }
            let mut d = vec![0.0; n];
            for c in (0..n).rev() {
                d[c] = (m[c][n] - (c + 1..n).map(|k| m[c][k] * d[k]).sum::<f64>()) / m[c][c];
            }
            let mut q = p.clone();
            for (f, &i) in free.iter().enumerate() {
                q[i] += d[f] * scale[i];
            }
            tie(&mut q);
            let rq = resid(&q);
            if ss(&rq) < s0 {
                (p, r) = (q, rq);
                lambda = (lambda / 3.0).max(1e-6);
                break;
            }
            lambda *= 4.0;
            if lambda > 1e6 {
                break;
            }
        }
        let e = errors(&p);
        let (figs, worst) = (ss(&e), e.iter().fold(0.0f64, |a, e| a.max(e.abs())));
        println!(
            "round {round}: sum {:.2} (was {s0:.2}), figures {figs:.2}, worst {worst:.2} tol, λ {lambda:.1e}",
            ss(&r)
        );
        if lambda > 1e6 {
            break;
        }
    }
    p
}

#[test]
#[ignore = "the Ra'am's fit, run once: cargo test --release -p iaf-flight --test sixdof fit_raam -- --ignored --nocapture"]
fn fit_raam() {
    // The Ra'am's drag table by Mach and lift coefficient (RAAM_DRAG), its stores' drag by Mach (RAAM_STORES), the TO's
    // index unit (RAAM_DI_UNIT) and its engines' thrust table (RAAM_THRUST) that fly all of TO 1F-15E-1's appendix A
    // figures on -220s (`raam_to_checks`; modern-iaf/docs/flight-model.md §9.24), fit together by least squares: each
    // figure's error in its tolerance, Levenberg–Marquardt from the current values. Held: the drag's lowest row (one
    // value at every lift: the take-off and the landing fly it, and no figure reaches its high lift), the stores' factor
    // at Mach 0.8 (1: the index's own ΔCD), the maximum thrust's sea-level column and the military's at Mach 0.2 (the
    // engines' ratings; the military's Mach 0 static is held to its rating) and the military installed share (the
    // figures leave it free: it trades with the TSFC by height). The drag rises with the lift and, to Mach 1.2, with
    // Mach. Smoothness terms (second derivatives: σ RAAM_FIT_SMOOTH × 5 on the drag along Mach, × 1 along the
    // lift; × 1 on a thrust factor along Mach, × 0.05 per (10,000 ft)² along the height) keep the cells no figure
    // reaches on their neighbours' trend, and weak pulls (σ 0.02 on the drag, 0.25 on a thrust factor) keep them near
    // the starting values. The stall and the approach are the lift's (RAAM_LIFT_K, RAAM_FINAL_ALPHA), so they stay out.
    // The figures of the earlier fits weigh RAAM_FIT_PRIMARY (default 3). RAAM_FIT_ROUNDS: rounds (default 12);
    // RAAM_FIT_THREADS: threads (default 4); RAAM_FIT_SMOOTH (default 1).
    let base = jets::all()[3];
    let thrust0 = *base.engine.thrust_k.unwrap();
    let drag0 = jets::RAAM_DRAG;
    let ncl = drag0.cl.len();
    // The drag's rows up to Mach 1.6 move; above it, the 1.6 row × (M / 1.6)^−0.78.
    let nm = drag0.mach.iter().filter(|&&m| m <= 1.6).count();
    let nd = nm * ncl;
    let ns = jets::RAAM_STORES.len();
    let (o_s, o_u, o_i, o_k) = (nd, nd + ns, nd + ns + 1, nd + ns + 2);
    // Then the TSFC by height (its sea-level value held).
    let o_t = o_k + 60;
    let n = o_t + 6;
    let mut p0 = vec![0.0; n];
    let mut scale = vec![0.0; n];
    for i in 0..nd {
        (p0[i], scale[i]) = (drag0.cd[i], 2e-4);
    }
    for i in 0..ns {
        (p0[o_s + i], scale[o_s + i]) = (jets::RAAM_STORES[i].1, 0.02);
    }
    (p0[o_u], scale[o_u]) = (RAAM_DI_UNIT, 2e-6);
    (p0[o_i], scale[o_i]) = (base.engine.install.0, 0.005);
    for j in 0..6 {
        (p0[o_t + j], scale[o_t + j]) = (base.engine.tsfc_alt.unwrap()[j], 0.005);
    }
    for c in 0..30 {
        (p0[o_k + c], scale[o_k + c]) = (thrust0.mil[c / 6][c % 6], 0.01);
        (p0[o_k + 30 + c], scale[o_k + 30 + c]) = (thrust0.max[c / 6][c % 6], 0.01);
    }
    let tables = |p: &[f64]| {
        let mut cd = p[..nd].to_vec();
        for &m in &drag0.mach[nm..] {
            let k = (m / drag0.mach[nm - 1]).powf(-0.78);
            cd.extend((0..ncl).map(|j| p[(nm - 1) * ncl + j] * k));
        }
        let stores: Vec<(f64, f64)> = jets::RAAM_STORES.iter().enumerate().map(|(i, s)| (s.0, p[o_s + i])).collect();
        let mut k = thrust0;
        for c in 0..30 {
            k.mil[c / 6][c % 6] = p[o_k + c];
            k.max[c / 6][c % 6] = p[o_k + 30 + c];
        }
        (cd, stores, k)
    };
    let jet = |p: &[f64]| {
        let (cd, stores, k) = tables(p);
        let mut j = base;
        let cd: &'static [f64] = Box::leak(cd.into_boxed_slice());
        j.drag = Some(Box::leak(Box::new(jets::DragTable { cd, ..drag0 })));
        j.stores_mach = Some(Box::leak(stores.into_boxed_slice()));
        j.engine.thrust_k = Some(Box::leak(Box::new(k)));
        j.engine.install.0 = p[o_i];
        let t: [f64; 6] = std::array::from_fn(|i| p[o_t + i]);
        j.engine.tsfc_alt = Some(Box::leak(Box::new(t)));
        j
    };
    let threads: usize = std::env::var("RAAM_FIT_THREADS").ok().and_then(|r| r.parse().ok()).unwrap_or(4);
    let rounds: usize = std::env::var("RAAM_FIT_ROUNDS").ok().and_then(|r| r.parse().ok()).unwrap_or(12);
    let wp: f64 = std::env::var("RAAM_FIT_PRIMARY").ok().and_then(|r| r.parse().ok()).unwrap_or(3.0);
    let smooth: f64 = std::env::var("RAAM_FIT_SMOOTH").ok().and_then(|r| r.parse().ok()).unwrap_or(1.0);
    let checks = |p: &[f64]| raam_to_checks(&raam_on_220(&jet(p)), p[o_u]);
    // The figures' errors in tolerances, then the smoothness and the pulls.
    let resid = |p: &[f64]| {
        // RAAM_FIT_PRIMARY: the weight of the figures of the earlier fits (`ToCheck::primary`), 3 by default.
        let r: Vec<f64> =
            checks(p)[2..].iter().map(|c| (c.model - c.to) / c.tol * if c.primary() { wp } else { 1.0 }).collect();
        let mut r = r;
        let grid = |r: &mut Vec<f64>, o: usize, x: (&[f64], &[f64]), s: (f64, f64), pull: f64| {
            smooth_grid(r, (p, &p0), o, x, (s.0 * smooth, s.1 * smooth), pull);
        };
        // The drag rises with the lift at every Mach, and with Mach to 1.2 at every lift (σ 0.0005 on a fall).
        for i in 0..nm {
            for j in 0..ncl {
                let k = |i: usize, j: usize| p[i * ncl + j];
                if j + 1 < ncl {
                    r.push((k(i, j) - k(i, j + 1)).max(0.0) / 0.0005);
                }
                if i + 1 < nm && drag0.mach[i + 1] <= 1.2 {
                    r.push((k(i, j) - k(i + 1, j)).max(0.0) / 0.0005);
                }
            }
        }
        // The military sea-level static thrust stays the rating: Table VI's Mach 0 is 2 × its Mach 0.2 less its 0.4.
        let t = |k0: f64, k1: f64| 2.0 * 12_680.0 * k0 - 12_610.0 * k1;
        r.push((t(p[o_k], p[o_k + 6]) - t(1.0, 1.0)) / (0.005 * t(1.0, 1.0)));
        let (mach, height) = ([0.2, 0.4, 0.6, 0.8, 1.0], [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]);
        grid(&mut r, 0, (&drag0.mach[..nm], drag0.cl), (5.0, 1.0), 0.02);
        grid(&mut r, o_k, (&mach, &height), (1.0, 0.05), 0.25);
        grid(&mut r, o_k + 30, (&mach, &height), (1.0, 0.05), 0.25);
        grid(&mut r, o_t, (&[0.0], &height), (1.0, 0.05), 0.25);
        r
    };
    // The parameters that move: all but the held ones; the drag's lowest row moves as one.
    let free: Vec<usize> = (0..n)
        .filter(|&i| {
            !(1..ncl).contains(&i)
                && i != o_s + 2
                && !(i >= o_k + 30 && (i - o_k) % 6 == 0)
                && i != o_k
                && i != o_t
                && i != o_i
        })
        .collect();
    let tie = |p: &mut Vec<f64>| {
        for j in 1..ncl {
            p[j] = p[0];
        }
    };
    let p = least_squares(p0.clone(), &scale, &free, &tie, &resid, (rounds, threads), |p| {
        checks(p)[2..].iter().map(|c| (c.model - c.to) / c.tol).collect()
    });
    let (cd, stores, k) = tables(&p);
    println!("RAAM_DRAG cd:");
    for (i, m) in drag0.mach.iter().enumerate() {
        println!(
            "        {} // Mach {m}",
            cd[i * ncl..(i + 1) * ncl].iter().map(|v| format!("{v:.5},")).collect::<Vec<_>>().join(" ")
        );
    }
    println!("RAAM_STORES: {}", stores.iter().map(|(m, v)| format!("({m:?}, {v:.3})")).collect::<Vec<_>>().join(", "));
    println!("RAAM_DI_UNIT: {:.4e}", p[o_u]);
    println!("RAAM_TSFC_ALT: [{}]", (0..6).map(|j| format!("{:.3}", p[o_t + j])).collect::<Vec<_>>().join(", "));
    for (name, t) in [("mil", k.mil), ("max", k.max)] {
        println!("{name}:");
        for row in t {
            println!("        [{}],", row.iter().map(|v| format!("{v:.3}")).collect::<Vec<_>>().join(", "));
        }
    }
    // The figures over their tolerance (all of them: RAAM_FIT_ALL).
    let all = std::env::var("RAAM_FIT_ALL").is_ok();
    print_checks(&checks(&p).into_iter().filter(|c| all || ((c.model - c.to) / c.tol).abs() > 1.0).collect::<Vec<_>>());
}

/// One TO 1F-15A-1 drag index as ΔCD on the F-15's wing at Mach 0.8 (`fit_baz`): that TO's index is a larger unit than
/// TO 1F-15E-1's (an AIM-7 is 1.8 against 2.3 with the same drag rows below them).
const BAZ_DI_UNIT: f64 = 2.0071e-4;

/// The TSFC of TO 1F-15A-1's F100-PW-100s × these at 0, 10,000 … 50,000 ft, for its fuel flow charts only (`fit_baz`):
/// the jet's own F100-PW-220s burn as the Ra'am's fit to TO 1F-15E-1's PW-220 charts (`RAAM_TSFC_ALT`).
const BAZ_100_TSFC: [f64; 6] = [1.000, 1.002, 0.958, 0.923, 0.882, 0.884];

/// The Baz on the TO's engines: its own thrust (the PW-100s trimmed to 97.7 % give the PW-220's ratings to 0.3 %), the
/// PW-100's fuel consumption `tsfc`.
fn baz_on_100(clean_jet: &Jet, tsfc: &'static [f64; 6]) -> Jet {
    Jet { engine: EngineSpec { tsfc_alt: Some(tsfc), ..clean_jet.engine }, ..*clean_jet }
}

/// The conformal tanks' own index with their missile launchers (TO 1F-15A-1 fig. A1-1).
const BAZ_CFT_DI: f64 = 4.0;

/// TO 1F-15A-1 fig. A5-24 (A5-33, A5-34), level flight at 40,000 lb, and fig. A5-26 at 50,000 lb: (lb, ft, KTAS, drag
/// index, lb/h of both engines).
#[rustfmt::skip]
const BAZ_CRUISE: &[(f64, f64, f64, f64, f64)] = &[
    (40e3, 0.0, 440.0, 0.0, 9799.0), (40e3, 0.0, 480.0, 0.0, 11446.0), (40e3, 0.0, 520.0, 0.0, 13253.0),
    (40e3, 0.0, 560.0, 0.0, 15644.0), (40e3, 0.0, 600.0, 0.0, 18935.0),
    (40e3, 0.0, 440.0, 40.0, 12002.0), (40e3, 0.0, 480.0, 40.0, 14313.0), (40e3, 0.0, 520.0, 40.0, 17148.0),
    (40e3, 0.0, 560.0, 40.0, 21051.0), (40e3, 0.0, 600.0, 40.0, 26300.0),
    (40e3, 4e3, 360.0, 0.0, 6377.0), (40e3, 4e3, 440.0, 0.0, 8684.0), (40e3, 4e3, 520.0, 0.0, 11713.0),
    (40e3, 4e3, 600.0, 0.0, 16544.0),
    (40e3, 8e3, 360.0, 0.0, 5715.0), (40e3, 8e3, 440.0, 0.0, 7686.0), (40e3, 8e3, 520.0, 0.0, 10374.0),
    (40e3, 8e3, 600.0, 0.0, 14827.0),
    (40e3, 12e3, 360.0, 0.0, 5148.0), (40e3, 12e3, 440.0, 0.0, 6809.0), (40e3, 12e3, 480.0, 0.0, 7896.0),
    (40e3, 12e3, 520.0, 0.0, 9176.0), (40e3, 12e3, 560.0, 0.0, 10970.0), (40e3, 12e3, 600.0, 0.0, 13520.0),
    (40e3, 20e3, 360.0, 0.0, 4243.0), (40e3, 20e3, 400.0, 0.0, 4756.0), (40e3, 20e3, 440.0, 0.0, 5406.0),
    (40e3, 20e3, 480.0, 0.0, 6156.0), (40e3, 20e3, 520.0, 0.0, 7162.0), (40e3, 20e3, 560.0, 0.0, 8484.0),
    (40e3, 20e3, 600.0, 0.0, 12086.0),
    (40e3, 20e3, 360.0, 120.0, 6316.0), (40e3, 20e3, 400.0, 120.0, 7521.0), (40e3, 20e3, 440.0, 120.0, 9082.0),
    (40e3, 20e3, 480.0, 120.0, 11234.0), (40e3, 20e3, 520.0, 120.0, 14315.0), (40e3, 20e3, 560.0, 80.0, 15252.0),
    (40e3, 20e3, 600.0, 20.0, 14796.0),
    (40e3, 25e3, 360.0, 0.0, 3879.0), (40e3, 25e3, 400.0, 0.0, 4238.0), (40e3, 25e3, 440.0, 0.0, 4714.0),
    (40e3, 25e3, 480.0, 0.0, 5319.0), (40e3, 25e3, 520.0, 0.0, 6181.0), (40e3, 25e3, 560.0, 0.0, 7312.0),
    (40e3, 25e3, 600.0, 0.0, 11867.0),
    (40e3, 25e3, 360.0, 120.0, 5634.0), (40e3, 25e3, 400.0, 120.0, 6570.0), (40e3, 25e3, 440.0, 120.0, 7882.0),
    (40e3, 25e3, 480.0, 120.0, 9665.0), (40e3, 25e3, 520.0, 120.0, 12415.0), (40e3, 25e3, 560.0, 80.0, 13376.0),
    (40e3, 30e3, 360.0, 0.0, 3639.0), (40e3, 30e3, 400.0, 0.0, 3855.0), (40e3, 30e3, 440.0, 0.0, 4194.0),
    (40e3, 30e3, 480.0, 0.0, 4649.0), (40e3, 30e3, 520.0, 0.0, 5382.0), (40e3, 30e3, 560.0, 0.0, 6689.0),
    (40e3, 30e3, 600.0, 0.0, 11814.0),
    (40e3, 30e3, 360.0, 120.0, 5156.0), (40e3, 30e3, 400.0, 120.0, 5864.0), (40e3, 30e3, 440.0, 120.0, 6895.0),
    (40e3, 30e3, 480.0, 120.0, 8388.0), (40e3, 30e3, 520.0, 100.0, 9824.0), (40e3, 30e3, 560.0, 60.0, 10838.0),
    (40e3, 35e3, 360.0, 0.0, 3614.0), (40e3, 35e3, 400.0, 0.0, 3616.0), (40e3, 35e3, 440.0, 0.0, 3799.0),
    (40e3, 35e3, 480.0, 0.0, 4146.0), (40e3, 35e3, 520.0, 0.0, 4900.0), (40e3, 35e3, 560.0, 0.0, 6335.0),
    (40e3, 35e3, 360.0, 120.0, 4991.0), (40e3, 35e3, 400.0, 120.0, 5423.0), (40e3, 35e3, 440.0, 120.0, 6184.0),
    (40e3, 35e3, 480.0, 120.0, 7418.0), (40e3, 35e3, 520.0, 80.0, 7983.0), (40e3, 35e3, 560.0, 40.0, 8899.0),
    (40e3, 40e3, 400.0, 0.0, 3740.0), (40e3, 40e3, 440.0, 0.0, 3677.0), (40e3, 40e3, 480.0, 0.0, 3844.0),
    (40e3, 40e3, 520.0, 0.0, 4444.0), (40e3, 40e3, 560.0, 0.0, 5769.0),
    (40e3, 40e3, 440.0, 100.0, 5414.0), (40e3, 40e3, 480.0, 100.0, 6137.0), (40e3, 40e3, 520.0, 60.0, 6349.0),
    (40e3, 40e3, 560.0, 20.0, 6804.0),
    (40e3, 45e3, 480.0, 0.0, 3861.0), (40e3, 45e3, 520.0, 0.0, 4362.0), (40e3, 45e3, 560.0, 0.0, 5711.0),
    (40e3, 45e3, 480.0, 40.0, 4654.0), (40e3, 45e3, 520.0, 20.0, 4905.0),
    (50e3, 20e3, 480.0, 0.0, 6419.0), (50e3, 20e3, 520.0, 0.0, 7361.0), (50e3, 20e3, 560.0, 0.0, 8646.0),
    (50e3, 20e3, 600.0, 0.0, 12248.0),
    (50e3, 25e3, 360.0, 0.0, 4551.0), (50e3, 25e3, 440.0, 0.0, 5152.0), (50e3, 25e3, 520.0, 0.0, 6429.0),
    (50e3, 25e3, 560.0, 0.0, 7648.0),
    (50e3, 30e3, 360.0, 0.0, 4605.0), (50e3, 30e3, 400.0, 0.0, 4534.0), (50e3, 30e3, 440.0, 0.0, 4729.0),
    (50e3, 30e3, 480.0, 0.0, 5094.0), (50e3, 30e3, 520.0, 0.0, 5809.0), (50e3, 30e3, 560.0, 0.0, 7095.0),
    (50e3, 35e3, 440.0, 0.0, 4540.0), (50e3, 35e3, 480.0, 0.0, 4760.0), (50e3, 35e3, 520.0, 0.0, 5506.0),
    (50e3, 35e3, 560.0, 0.0, 6944.0),
    (50e3, 40e3, 480.0, 0.0, 4712.0), (50e3, 40e3, 520.0, 0.0, 5341.0), (50e3, 40e3, 560.0, 0.0, 6994.0),
];

/// The same charts' military top speed (KTAS) and its fuel flow (lb/h): (lb, ft, drag index, lb/h, KTAS).
#[rustfmt::skip]
const BAZ_MIL: &[(f64, f64, f64, f64, f64)] = &[
    (40e3, 0.0, 0.0, 26877.0, 633.4), (40e3, 0.0, 120.0, 24669.0, 512.0), (40e3, 4e3, 0.0, 24644.0, 629.9),
    (40e3, 8e3, 0.0, 22403.0, 626.9), (40e3, 12e3, 0.0, 20355.0, 625.4), (40e3, 12e3, 120.0, 19087.0, 530.2),
    (40e3, 20e3, 0.0, 16667.0, 622.4), (40e3, 20e3, 60.0, 15943.0, 576.1), (40e3, 20e3, 120.0, 15319.0, 532.2),
    (40e3, 25e3, 0.0, 14562.0, 616.6), (40e3, 25e3, 120.0, 13078.0, 528.6),
    (40e3, 30e3, 0.0, 12356.0, 605.2), (40e3, 30e3, 60.0, 11702.0, 564.5), (40e3, 30e3, 120.0, 10840.0, 523.0),
    (40e3, 35e3, 0.0, 9994.0, 590.4), (40e3, 35e3, 60.0, 9124.0, 546.6), (40e3, 35e3, 120.0, 8237.0, 498.6),
    (40e3, 40e3, 0.0, 7747.0, 579.9), (40e3, 40e3, 60.0, 6947.0, 531.1),
    (40e3, 45e3, 0.0, 5866.0, 561.8), (50e3, 20e3, 0.0, 16657.0, 621.9), (50e3, 30e3, 0.0, 12288.0, 600.8),
    (50e3, 40e3, 0.0, 7488.0, 565.1),
];

/// A turn chart's readings: conformal tanks, ft, [(Mach, g)].
type Turn = (bool, f64, &'static [(f64, f64)]);

/// The load factor maximum thrust sustains, read off TO 1F-15A-1's turn charts: 35,000 lb without the tanks, 42,000 lb
/// with them (fig. A9-36).
const BAZ_TURN: &[Turn] = &[
    (false, 0.0, &[(0.4, 4.35), (0.5, 5.7), (0.6, 7.1), (0.7, 8.7)]),
    (false, 10e3, &[(0.6, 5.35), (0.8, 7.55), (1.0, 7.6), (1.2, 5.2)]),
    (false, 20e3, &[(0.6, 3.7), (0.8, 5.3), (0.93, 6.3), (1.0, 5.85), (1.1, 5.1), (1.2, 4.8), (1.4, 4.3)]),
    (false, 30e3, &[(0.6, 2.4), (0.8, 3.65), (0.93, 4.4), (1.0, 4.2), (1.2, 3.95), (1.4, 4.1), (1.6, 4.0), (1.8, 3.1)]),
    (
        false,
        40e3,
        &[(0.8, 2.25), (1.0, 2.7), (1.2, 2.55), (1.4, 2.72), (1.6, 2.9), (1.8, 3.0), (2.0, 2.87), (2.2, 2.3)],
    ),
    (true, 0.0, &[(0.4, 3.7), (0.5, 4.75), (0.6, 5.9), (0.7, 7.1), (1.05, 5.6)]),
    (true, 10e3, &[(0.4, 2.65), (0.6, 4.35), (0.8, 6.2), (0.93, 7.15), (1.0, 6.1), (1.1, 4.2)]),
    (true, 20e3, &[(0.6, 3.05), (0.8, 4.4), (0.93, 5.2), (1.0, 4.75), (1.1, 3.85), (1.2, 3.25)]),
    (true, 30e3, &[(0.6, 2.0), (0.8, 3.0), (0.95, 3.6), (1.0, 3.5), (1.2, 3.0), (1.4, 2.75), (1.5, 2.4)]),
    (true, 40e3, &[(0.8, 1.8), (1.0, 2.2), (1.2, 1.97), (1.4, 1.97), (1.6, 1.9), (1.8, 1.65)]),
];

/// The F-15C's figures against TO 1F-15A-1's appendix A (F100-PW-100s trimmed to 97.7 %, whose thrust is the PW-220's
/// to 0.3 %; modern-iaf/docs/flight-model.md §9.27), the tolerances set before the fit. The first four are the lift's.
fn baz_to_checks(clean_jet: &Jet, di_unit: f64) -> Vec<ToCheck> {
    let cft_jet = clean_jet.with_cft();
    let clean = ToJet { jet: clean_jet, di_unit, di0: 0.0 };
    let cft = ToJet { jet: &cft_jet, di_unit, di0: BAZ_CFT_DI };
    let pct = |name: String, model, to: f64, p: f64| ToCheck { name: leak(name), model, to, tol: to * p };
    let abs = |name: String, model, to, tol| ToCheck { name: leak(name), model, to, tol };
    let approach = |lb: f64| {
        let j = clean_jet.at_weight(lb);
        approach_speed(&j, 0.0, clean_jet.final_alpha, 3.0, clean_jet.tef_deg, 0.0).0 / KT
    };
    let mut c = vec![pct(
        "1 g stall, 45,000 lb, power off, flaps up, KCAS (fig. A1-4)".into(),
        stall_speed(&clean_jet.at_weight(45_000.0)) / KT,
        136.0,
        0.03,
    )];
    for (lb, kt) in [(35_000.0, 142.5), (45_000.0, 164.0), (55_000.0, 183.5)] {
        c.push(pct(format!("approach, {lb} lb, flaps down, KCAS (fig. A8-1)"), approach(lb), kt, 0.03));
    }
    for (lb, di, p, ft) in [
        (40e3, 0.0, 100.0, 56_200.0),
        (40e3, 40.0, 100.0, 54_800.0),
        (40e3, 120.0, 100.0, 50_900.0),
        (60e3, 0.0, 100.0, 49_000.0),
        (60e3, 120.0, 100.0, 44_000.0),
        (40e3, 0.0, 50.0, 47_500.0),
        (40e3, 40.0, 50.0, 43_800.0),
        (40e3, 80.0, 50.0, 38_300.0),
        (55e3, 0.0, 50.0, 41_700.0),
    ] {
        let name = format!("ceiling, {lb} lb, DI {di}, power {p}, ft (fig. A4-7)");
        c.push(pct(name, clean.ceiling(lb, di, p), ft, 0.03));
    }
    for (lb, min, tol) in [(40e3, 2.9, 0.3), (60e3, 5.7, 0.4)] {
        let name = format!("climb to 30,000 ft, military, {lb} lb, min (fig. A4-1)");
        c.push(abs(name, clean.climb(lb, 0.0, 350.0, 0.9, 30_000.0), min, tol));
    }
    // Level acceleration (figs. A9-17, A9-22): (tanks, lb, power, ft, from Mach, [(Mach, s)]).
    type Accel = (bool, f64, f64, f64, f64, &'static [(f64, f64)]);
    const ACCEL: &[Accel] = &[
        (false, 38e3, 100.0, 10e3, 0.45, &[(0.8, 13.6), (0.9, 18.0), (1.0, 23.0), (1.1, 31.5), (1.2, 48.0)]),
        (false, 38e3, 50.0, 10e3, 0.45, &[(0.8, 33.5), (0.9, 49.5)]),
        (
            false,
            38e3,
            100.0,
            40e3,
            0.82,
            &[(1.0, 21.5), (1.2, 50.0), (1.4, 85.0), (1.6, 127.0), (1.8, 176.0), (2.0, 236.0)],
        ),
        (true, 48e3, 100.0, 10e3, 0.45, &[(0.6, 8.5), (0.8, 18.7), (0.9, 23.8), (1.0, 30.5), (1.1, 43.0)]),
        (true, 48e3, 50.0, 10e3, 0.45, &[(0.6, 18.5), (0.8, 46.5), (0.9, 69.5)]),
        (true, 48e3, 100.0, 40e3, 0.82, &[(1.0, 30.0), (1.2, 83.0), (1.4, 155.0), (1.6, 275.0)]),
    ];
    let of = |tanks: bool| if tanks { &cft } else { &clean };
    for &(tanks, lb, p, ft, from, points) in ACCEL {
        for &(m, s) in points {
            let name =
                format!("Mach {from} to {m}, {ft} ft, power {p}, {lb} lb, tanks {tanks}, s (figs. A9-17, A9-22)");
            let j = of(tanks);
            c.push(abs(name, j.accel(lb, j.di0, p, ft * FT, (from, m), 0.1), s, f64::max(1.5, 0.05 * s)));
        }
    }
    for (tanks, lb, p, ft, m) in [
        (false, 38e3, 100.0, 10e3, 1.255),
        (false, 38e3, 50.0, 10e3, 0.977),
        (false, 38e3, 100.0, 40e3, 2.18),
        (true, 48e3, 100.0, 10e3, 1.165),
        (true, 48e3, 50.0, 10e3, 0.96),
        (true, 48e3, 100.0, 40e3, 1.68),
    ] {
        let j = of(tanks);
        let name = format!("excess at Mach {m}, {ft} ft, power {p}, {lb} lb, tanks {tanks}, g (figs. A9-17, A9-22)");
        c.push(abs(name, j.excess(lb, j.di0, p, ft * FT, m), 0.03, 0.015));
    }
    for &(tanks, ft, points) in BAZ_TURN {
        let (j, lb) = (of(tanks), if tanks { 42e3 } else { 35e3 });
        for &(m, g) in points {
            let name = format!("sustained g at Mach {m}, {ft} ft, {lb} lb, tanks {tanks}");
            c.push(abs(name, j.turn(lb, 100.0, ft * FT, m, 12.0), g, f64::max(0.15, 0.05 * g)));
        }
    }
    // The turn charts' 1 g ends and the envelopes (figs. A9-1, A9-1E): the level top speed.
    for (tanks, p, ft, m, from) in [
        (false, 100.0, 0.0, 1.155, 1.6),
        (false, 100.0, 10e3, 1.265, 1.7),
        (false, 100.0, 20e3, 1.47, 2.0),
        (false, 100.0, 30e3, 1.87, 2.4),
        (false, 100.0, 36e3, 2.23, 2.6),
        (false, 50.0, 0.0, 0.975, 1.2),
        (false, 50.0, 30e3, 1.04, 1.3),
        (true, 100.0, 0.0, 1.105, 1.6),
        (true, 100.0, 10e3, 1.185, 1.7),
        (true, 100.0, 20e3, 1.33, 2.0),
        (true, 100.0, 30e3, 1.60, 2.4),
        (true, 100.0, 36e3, 1.90, 2.6),
        (true, 50.0, 0.0, 0.94, 1.2),
        (true, 50.0, 30e3, 1.0, 1.3),
    ] {
        let (j, lb) = (of(tanks), if tanks { 42e3 } else { 35e3 });
        let name = format!("level top speed, {ft} ft, power {p}, {lb} lb, tanks {tanks}, Mach (figs. A9-1, A9-1E)");
        c.push(pct(name, j.vmax(lb, j.di0, p, ft * FT, from), m, 0.02));
    }
    for &(lb, ft, kt, di, ff) in BAZ_CRUISE {
        let name = format!("chart cruise, {lb} lb, {ft} ft, {kt} KTAS, DI {di}, lb/h");
        c.push(pct(name, clean.cruise(lb, di, ft, kt), ff, 0.03));
    }
    for &(lb, ft, di, ff, kt) in BAZ_MIL {
        let (alt, v) = (ft * FT, kt * KT);
        let name = format!("chart military top speed, {lb} lb, {ft} ft, DI {di}, Mach");
        c.push(pct(name, clean.vmax(lb, di, 50.0, alt, 1.3), v / sound(alt), 0.02));
        let name = format!("chart military fuel flow, {lb} lb, {ft} ft, DI {di}, lb/h");
        c.push(pct(name, clean.both(50.0, v, alt).1 / 0.453_592_37 * 3600.0, ff, 0.03));
    }
    c
}

#[test]
fn baz_flies_the_f15c_figures() {
    // The F-15C's drag, with and without its conformal tanks, against TO 1F-15A-1's appendix A (`baz_to_checks`,
    // modern-iaf/docs/flight-model.md §9.27): the performance figures within 1.1 × their tolerance, the cruise charts'
    // points ("chart …") and the clean top speed at 30,000 ft (+3.9 %, the known miss) within 2.75 ×.
    let bound = |name: &str| {
        let known = name.starts_with("chart") || name.starts_with("level top speed, 30000 ft, power 100, 35000 lb");
        if known { 2.75 } else { 1.1 }
    };
    let checks = baz_to_checks(&baz_on_100(&jets::baz(), &BAZ_100_TSFC), BAZ_DI_UNIT);
    print_checks(&checks);
    let bad: Vec<_> =
        checks.iter().filter(|c| ((c.model - c.to) / c.tol).abs() > bound(c.name)).map(|c| c.name).collect();
    assert!(bad.is_empty(), "{} of {} figures outside: {bad:#?}", bad.len(), checks.len());
}

#[test]
fn baz_with_conformal_tanks() {
    // The tanks are an option of the load: off, the jet is TO 1F-15A-1's 42,000 lb with 13,450 lb of fuel; on, they add
    // 2,349 lb and 9,631 lb of fuel, drag, and the lower limits, in the flight too.
    let clean = jets::baz();
    let on = clean.with_cft();
    let lb = |kg: f64| kg / 0.453_592_37;
    assert!((lb(clean.airframe.mass) - 42_000.0).abs() < 0.1 && clean.fuel_lb == 13_450.0 && !clean.cft_on);
    assert!((lb(on.airframe.mass) - 53_980.0).abs() < 0.1 && on.fuel_lb == 23_081.0);
    assert_eq!(on.with_cft(), on, "fitted once");
    assert_eq!((on.g_limits, on.limits.kcas, on.limits.mach), ((8.0, -3.0), 700.0, 2.0));
    assert_eq!(jets::all()[3].with_cft(), jets::all()[3], "the Ra'am's tanks are its own");
    let (a, b) = (flight(clean, 3048.0, 180.0, true), flight(on, 3048.0, 180.0, true));
    assert!((lb(b.mass() - a.mass()) - 11_980.0).abs() < 1.0, "{} {}", a.mass(), b.mass());
    let drag = |j: &Jet| level_trim(&j.at_weight(45_000.0), &j.at_weight(45_000.0).airframe, 3048.0, 250.0, 0.0);
    assert!(drag(&on).thrust_needed > 1.02 * drag(&clean).thrust_needed);
    // The F-15C's autopilot holds attitude and altitude; the F-15E's radar altitude hold and coupled steering are not
    // there.
    let mut f = flight(clean, 3048.0, 180.0, true);
    assert!(f.f15_ap(1, 0.0) && !f.f15_ap(2, 0.0) && !f.f15_ap(3, 0.0));
    // Nor its thrust departure prevention: one afterburner lost at high dynamic pressure leaves the other's
    // afterburner alone; on the Ra'am it goes to the secondary mode.
    let prevented = |j: Jet| {
        let mut f = flight(j, 300.0, 340.0, true);
        f.set_controls(iaf_flight::Controls { throttle: 1.0, ..f.controls() });
        (0..120).for_each(|_| f.step(1.0 / 60.0));
        f.set_damage(1 << 8, true); // the left afterburner out
        f.step(1.0 / 60.0);
        f.twin_sys.atdps
    };
    assert!(prevented(jets::all()[3]) && !prevented(clean));
}

#[test]
fn baz_take_off() {
    // TO 1F-15A-1 figs. A3-6 (lift-off KCAS, normal, pull at the nose-wheel speed) and A3-4 (the ground run, sea level,
    // 15 °C, maximum thrust, the shorter maximum-performance pull): (tanks, lb, throttle, nose wheel kt, lift-off kt).
    let baz = jets::baz();
    for (tanks, lb, throttle, nose, lift) in [
        (false, 40e3, 1.0, 136.0, 153.0),
        (false, 45e3, 1.0, 137.0, 155.0),
        (false, 45e3, 0.74, 130.0, 148.0),
        (true, 50e3, 1.0, 134.0, 154.0),
        (true, 55e3, 1.0, 134.0, 160.0),
        (true, 55e3, 0.74, 128.0, 164.0),
    ] {
        let j = if tanks { baz.with_cft() } else { baz }.at_weight(lb);
        let (roll, kt) = take_off_at(j, throttle, nose);
        println!(
            "take-off, tanks {tanks}, {lb} lb, throttle {throttle}: lift-off {kt:.0} kt (TO {lift}), run {roll:.0} ft"
        );
        assert!((kt - lift).abs() <= 12.0, "{kt} against {lift}");
    }
    for (lb, ft) in [(45e3, 1_350.0), (55e3, 2_140.0)] {
        let (roll, kt) = take_off_at(baz.with_cft().at_weight(lb), 1.0, 110.0);
        println!("take-off run, tanks on, {lb} lb, maximum thrust: {roll:.0} ft at {kt:.0} kt (TO {ft} ± 200)");
        // The model's run is the shorter, by the known −20 % at 55,000 lb (§9.27).
        assert!((-0.22..=0.05).contains(&(roll / ft - 1.0)), "{roll} against {ft}");
    }
}

#[test]
fn baz_idle_descent() {
    // TO 1F-15A-1 fig. A7-1: idle at 220 KCAS from 30,000 ft to sea level, 66 NM and 14.2 min without the tanks, 62 NM
    // and 13.5 min with them (the chart gives no weight: flown at 40,000 lb and 45,000 lb, inferred). The TO has no
    // glide chart.
    let baz = jets::baz();
    for (tanks, lb, nm, min) in [(false, 40e3, 66.0, 14.2), (true, 45e3, 62.0, 13.5)] {
        let j = if tanks { baz.with_cft() } else { baz }.at_weight(lb);
        let tas = |h: f64| 220.0 * KT * (1.225 / rho(h)).sqrt();
        let (mut t, mut x) = (0.0, 0.0);
        for i in 0..300 {
            let (h0, h1) = (i as f64 * 100.0 * FT, (i + 1) as f64 * 100.0 * FT);
            let (h, v) = (0.5 * (h0 + h1), tas(0.5 * (h0 + h1)));
            let d = level_trim(&j, &j.airframe, h, v, 0.0).thrust_needed;
            let idle = 2.0 * Engine { power: 0.0 }.thrust(&j.engine, v / sound(h), h);
            let e = (h1 - h0) + (tas(h1).powi(2) - tas(h0).powi(2)) / (2.0 * 9.806_65);
            let dt = e * j.airframe.mass * 9.806_65 / ((d - idle) * v);
            (t, x) = (t + dt, x + v * dt);
        }
        println!("idle descent, tanks {tanks}: {:.1} NM, {:.1} min (TO {nm}, {min})", x / 1852.0, t / 60.0);
        assert!((x / 1852.0 / nm - 1.0).abs() < 0.08 && (t / 60.0 / min - 1.0).abs() < 0.08);
    }
}

#[test]
#[ignore = "the Baz's fit, run once: cargo test --release -p iaf-flight --test sixdof fit_baz -- --ignored --nocapture"]
fn fit_baz() {
    // The Baz's drag table (BAZ_DRAG), its conformal tanks' drag by Mach (BAZ_CFT), its stores' drag by Mach
    // (BAZ_STORES) TO 1F-15A-1's index unit (BAZ_DI_UNIT), its thrust table (BAZ_THRUST) and the PW-100's TSFC by
    // height (BAZ_100_TSFC) against `baz_to_checks`, by `least_squares` as `fit_raam`, with its smoothness and pulls.
    // Held: the thrust at Mach 0.2 at sea level (the ratings) and the TSFC at sea level. The stores' factor is 1 at
    // Mach 0.8. The performance figures weigh 3. BAZ_FIT_ROUNDS (12), BAZ_FIT_THREADS (4), BAZ_FIT_SMOOTH (1).
    let env = |k: &str, d: f64| std::env::var(k).ok().and_then(|r| r.parse().ok()).unwrap_or(d);
    let smooth = env("BAZ_FIT_SMOOTH", 1.0);
    let (base, drag0) = (jets::baz(), jets::BAZ_DRAG);
    let (nm, ncl, ns, nc) = (drag0.mach.len(), drag0.cl.len(), jets::BAZ_STORES.len(), jets::BAZ_CFT.drag.len());
    let (o_s, o_c, o_u) = (nm * ncl, nm * ncl + ns, nm * ncl + ns + nc);
    let (mut p0, mut scale) = (drag0.cd.to_vec(), vec![2e-4; nm * ncl]);
    p0.extend(jets::BAZ_STORES.iter().map(|s| s.1));
    p0.extend(jets::BAZ_CFT.drag.iter().map(|s| s.1));
    p0.push(BAZ_DI_UNIT);
    let (o_k, o_t) = (o_u + 1, o_u + 61);
    let k0 = *base.engine.thrust_k.unwrap();
    p0.extend(k0.mil.iter().chain(&k0.max).flatten());
    p0.extend(BAZ_100_TSFC);
    scale.extend([vec![0.02; ns], vec![1e-4; nc], vec![2e-6], vec![0.01; 60], vec![0.005; 6]].concat());
    let table = |t: jets::MachTable, p: &[f64]| -> jets::MachTable {
        Box::leak(t.iter().zip(p).map(|(t, &v)| (t.0, v)).collect::<Vec<_>>().into_boxed_slice())
    };
    let thrust = |p: &[f64]| {
        let t = |o: usize| std::array::from_fn(|i| std::array::from_fn(|j| p[o + 6 * i + j]));
        iaf_flight::sixdof::engine::ThrustK { mil: t(o_k), max: t(o_k + 30) }
    };
    let jet = |p: &[f64]| {
        let cd: &'static [f64] = Box::leak(p[..o_s].to_vec().into_boxed_slice());
        Jet {
            drag: Some(Box::leak(Box::new(jets::DragTable { cd, ..drag0 }))),
            stores_mach: Some(table(jets::BAZ_STORES, &p[o_s..o_c])),
            cft: Some(Box::leak(Box::new(jets::Cft {
                drag: table(jets::BAZ_CFT.drag, &p[o_c..o_u]),
                ..jets::BAZ_CFT
            }))),
            engine: EngineSpec {
                thrust_k: Some(Box::leak(Box::new(thrust(p)))),
                tsfc_alt: Some(Box::leak(Box::new(std::array::from_fn(|i| p[o_t + i])))),
                ..base.engine
            },
            ..base
        }
    };
    // The lift's four figures stay out.
    let errors = |p: &[f64]| -> Vec<(bool, f64)> {
        let c = baz_to_checks(&jet(p), p[o_u]);
        c[4..].iter().map(|c| (c.name.starts_with("chart"), (c.model - c.to) / c.tol)).collect()
    };
    let start = p0.clone();
    let resid = |p: &[f64]| {
        let mut r: Vec<f64> = errors(p).iter().map(|&(chart, e)| if chart { e } else { 3.0 * e }).collect();
        smooth_grid(&mut r, (p, &start), 0, (drag0.mach, drag0.cl), (5.0 * smooth, smooth), 0.02);
        r.extend((o_c..o_u).map(|i| p[i].min(0.0) / 1e-5));
        r.extend((o_c + 1..o_u - 1).map(|i| (p[i - 1] - 2.0 * p[i] + p[i + 1]) / (0.003 * smooth)));
        let (mach, height) = ([0.2, 0.4, 0.6, 0.8, 1.0], [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]);
        for o in [o_k, o_k + 30] {
            smooth_grid(&mut r, (p, &start), o, (&mach, &height), (smooth, 0.1 * smooth), 0.25);
        }
        smooth_grid(&mut r, (p, &start), o_t, (&[0.0], &height), (1.0, 0.05 * smooth), 0.25);
        r
    };
    let free: Vec<usize> = (0..p0.len()).filter(|i| ![o_s + 2, o_k, o_k + 30, o_t].contains(i)).collect();
    let runs = (env("BAZ_FIT_ROUNDS", 12.0) as usize, env("BAZ_FIT_THREADS", 4.0) as usize);
    let p = least_squares(p0, &scale, &free, &|_| (), &resid, runs, |p| errors(p).iter().map(|e| e.1).collect());
    println!("BAZ_DRAG cd:");
    for row in p[..o_s].chunks(ncl) {
        println!("        {}", row.iter().map(|v| format!("{v:.5},")).collect::<Vec<_>>().join(" "));
    }
    let list = |t: jets::MachTable, p: &[f64]| {
        t.iter().zip(p).map(|(t, v)| format!("({:?}, {v:.5})", t.0)).collect::<Vec<_>>().join(", ")
    };
    println!("BAZ_STORES: {}", list(jets::BAZ_STORES, &p[o_s..o_c]));
    println!("BAZ_CFT drag: {}", list(jets::BAZ_CFT.drag, &p[o_c..o_u]));
    println!("BAZ_DI_UNIT: {:.4e}", p[o_u]);
    println!("BAZ_THRUST: {:.3?}", thrust(&p));
    println!("BAZ_100_TSFC: {:.3?}", &p[o_t..]);
    print_checks(&baz_to_checks(&jet(&p), p[o_u]));
}

/// One altitude of [`A5_28`].
type A5Height = (f64, [[f64; 9]; 7], [f64; 9], [f64; 9]);

/// TO 1F-15E-1 fig. A5-28 (high-altitude cruise, 55,000 lb, two F100-PW-220, a standard day), read off the scan:
/// per altitude (ft), the total fuel flow (lb/h) at 360 to 600 KTAS by 40 kt (rows) and drag index 0 to 160 by 20
/// (columns; 0: no figure), then military power's fuel flow and its level top speed (KTAS) per index.
const A5_28: [A5Height; 4] = [
    (
        20_000.0,
        [
            [5234., 5524., 5829., 6135., 6441., 6754., 7088., 7417., 7749.],
            [5334., 5709., 6106., 6503., 6902., 7327., 7752., 8183., 8658.],
            [5679., 6168., 6669., 7175., 7707., 8239., 8818., 9407., 10028.],
            [6178., 6821., 7475., 8154., 8861., 9606., 10411., 11255., 12121.],
            [6903., 7761., 8660., 9607., 10611., 11677., 12815., 0., 0.],
            [8390., 9715., 11119., 12647., 0., 0., 0., 0., 0.],
            [12243., 14100., 0., 0., 0., 0., 0., 0., 0.],
        ],
        [14650., 14502., 14288., 14030., 13782., 13556., 13308., 13067., 12790.],
        [613.9, 601.5, 587.1, 569.9, 555.7, 542.8, 525.7, 508.2, 489.7],
    ),
    (
        30_000.0,
        [
            [5488., 5735., 6004., 6274., 6576., 6879., 7183., 7493., 7818.],
            [5175., 5507., 5859., 6210., 6576., 6970., 7385., 7778., 8206.],
            [5271., 5697., 6141., 6585., 7080., 7577., 8111., 8657., 9217.],
            [5610., 6156., 6710., 7318., 7938., 8613., 9310., 10040., 0.],
            [6155., 6904., 7688., 8508., 9390., 10377., 0., 0., 0.],
            [7561., 8758., 10088., 0., 0., 0., 0., 0., 0.],
            [12082., 0., 0., 0., 0., 0., 0., 0., 0.],
        ],
        [12672., 12575., 12379., 12035., 11867., 11507., 11096., 10595., 10023.],
        [604.5, 591.8, 577.3, 558.2, 549.2, 534.2, 516.2, 491.4, 461.9],
    ),
    (
        35_000.0,
        [
            [7106., 7370., 7635., 7899., 8185., 8430., 0., 0., 0.],
            [5398., 5723., 6058., 6412., 6769., 7137., 0., 0., 0.],
            [5096., 5502., 5921., 6371., 6834., 7311., 0., 0., 0.],
            [5175., 5681., 6206., 6775., 7324., 8002., 0., 0., 0.],
            [5638., 6298., 6989., 7790., 8628., 0., 0., 0., 0.],
            [7743., 8902., 0., 0., 0., 0., 0., 0., 0.],
            [0.; 9],
        ],
        [10208., 9924., 9616., 9338., 8984., 8450., 0., 0., 0.],
        [583.4, 569.2, 555.3, 542.4, 524.0, 494.6, 0., 0., 0.],
    ),
    (
        40_000.0,
        [
            [10646., 10853., 11059., 0., 0., 0., 0., 0., 0.],
            [7799., 8088., 8377., 0., 0., 0., 0., 0., 0.],
            [5954., 6350., 6750., 0., 0., 0., 0., 0., 0.],
            [5303., 5796., 6324., 0., 0., 0., 0., 0., 0.],
            [5515., 6188., 6903., 0., 0., 0., 0., 0., 0.],
            [0.; 9],
            [0.; 9],
        ],
        [7648., 7454., 7045., 0., 0., 0., 0., 0., 0.],
        [557.7, 547.2, 523.1, 0., 0., 0., 0., 0., 0.],
    ),
];

#[test]
fn the_f15i_canopy_jettison_works_only_closed_and_locked() {
    // TO 1F-15E-1 section I, "Internal canopy jettison handle". No such rule is known for the F-16's T-handle.
    let pulled = |jet: &str, open: bool| {
        let mut f = flight(jets::by_type(jet).unwrap(), 0.0, 0.0, false);
        if open {
            f.start_switch("canopy", -1).unwrap();
        }
        f.set_switch("canopy_jett", 1);
        f.switch("canopy_jett")
    };
    assert_eq!(pulled("F-15I", false), 1);
    assert_eq!(pulled("F-15I", true), 0, "open: the handle does not work");
    assert_eq!(pulled("F-16", true), 1);
}

#[test]
fn the_f15s_load_sets_their_speed_and_gear_limits() {
    let by = |n: &str| jets::by_type(n).unwrap();
    // The gear at 280 kt: sound with missiles alone, damaged with a tank or a bomb aboard; an AI jet (no load told) keeps
    // its own 300.
    for n in ["F-15I", "F-15C"] {
        let cases: [(Option<&[i32]>, bool); 4] =
            [(None, false), (Some(&[570, 600]), false), (Some(&[660]), true), (Some(&[500]), true)];
        for (load, over) in cases {
            let mut f = flight(by(n), 300.0, 280.0 * KT, true);
            if let Some(l) = load {
                f.set_load(l);
            }
            fly_for(&mut f, 1.0, |f| iaf_flight::Controls { gear_down: true, ..f.controls() });
            assert_eq!(f.limits().gear_overspeed, over, "{n} {load:?}");
        }
        // 680 kt at sea level: past the 660 KCAS of a bomb beside a tank, under the clean jet's 700 or more.
        for (load, over) in [(&[600][..], 0), (&[500, 660][..], 1)] {
            let mut f = flight(by(n), 300.0, 680.0 * KT, true);
            f.set_load(load);
            f.step(1.0 / 60.0);
            assert_eq!(f.limits().structure, over, "{n} {load:?}: {:?}", f.limits());
            // The shake warns before the damage.
            assert_eq!(f.buffet_level() >= 1.0, over == 1, "{n} {load:?}: {}", f.buffet_level());
        }
    }
    // A clean Ra'am's own thrust at full afterburner: how fast it gets.
    for alt in [300.0, 6_000.0, 12_000.0] {
        let mut f = flight(by("F-15I"), alt, 550.0 * KT, true);
        f.set_load(&[570, 600]);
        fly_for(&mut f, 240.0, |f| iaf_flight::Controls { throttle: 1.0, ..f.controls() });
        println!("F-15I clean, {alt} m: {:?} {:?}", f.state().mach, f.limits());
    }
    // An F-16 has no such limits.
    let mut f = flight(by("F-16I"), 300.0, 280.0 * KT, true);
    f.set_load(&[660, 500]);
    fly_for(&mut f, 1.0, |f| iaf_flight::Controls { gear_down: true, ..f.controls() });
    assert!(!f.limits().gear_overspeed);
}

#[test]
fn an_f16_in_sec_idles_at_twice_the_thrust_with_the_gear_down() {
    for jet in &jets::all()[..2] {
        let n = jet.name;
        let idle = |sec: bool, gear: bool, kt: f64| {
            let mut f = flight(*jet, 300.0, kt * KT, true);
            assert!(f.set_switch("eng_cont", i8::from(sec)), "{n}");
            fly_for(&mut f, 8.0, |f| iaf_flight::Controls { throttle: 0.0, gear_down: gear, ..f.controls() });
            f.state().thrust_n
        };
        let (pri, sec) = (idle(false, true, 160.0), idle(true, true, 160.0));
        println!("{n}: idle at the approach {pri:.0} N, in SEC {sec:.0} N");
        assert!((1.8..2.2).contains(&(sec / pri)), "{n}: {pri} {sec}");
        let up = idle(true, false, 300.0);
        assert!((up - idle(false, false, 300.0)).abs() < 700.0, "{n}: gear up as before");
    }
}

#[test]
fn an_f15s_engine_in_sec_idles_at_twice_the_thrust_with_the_gear_down() {
    for n in ["F-15I", "F-15C"] {
        let idle = |sec: [bool; 2], gear: bool, kt: f64| {
            let mut f = flight(jets::by_type(n).unwrap(), 300.0, kt * KT, true);
            assert!(f.set_switch("eng_contr_r", i8::from(!sec[0])) && f.set_switch("eng_contr_l", i8::from(!sec[1])));
            fly_for(&mut f, 8.0, |f| iaf_flight::Controls { throttle: 0.0, gear_down: gear, ..f.controls() });
            f.state().thrust_n
        };
        let pri = idle([false; 2], true, 160.0);
        let (one, both) = (idle([true, false], true, 160.0), idle([true; 2], true, 160.0));
        println!("{n}: idle at the approach {pri:.0} N, one engine in SEC {one:.0} N, both {both:.0} N");
        assert!((1.6..2.2).contains(&(both / pri)), "{n}: {pri} {both}");
        assert!(((one - pri) / (both - pri) - 0.5).abs() < 0.1, "{n}: each engine on its own: {pri} {one} {both}");
        let up = idle([true; 2], false, 300.0);
        assert!((up - idle([false; 2], false, 300.0)).abs() < 700.0, "{n}: gear up as before");
    }
}

#[test]
fn a_heavy_right_side_rolls_the_f15() {
    // The dump empties the right wing faster (390 against 260 lb/min): hands-off the jet rolls left, slowly; with the
    // sides level it does not. The autopilot's attitude hold carries it.
    for n in ["F-15I", "F-15C"] {
        let roll = |dumped_s: f64, ap: bool, s: f64| {
            let mut f = flight(jets::by_type(n).unwrap(), 3000.0, 350.0 * KT, true);
            assert!(f.set_switch("fuel_dump", i8::from(dumped_s > 0.0)), "{n}");
            let b = *f.body();
            for _ in 0..(dumped_s * 60.0) as usize {
                f.step(1.0 / 60.0);
                f.set_body(b);
            }
            f.set_switch("fuel_dump", 0);
            if ap {
                assert!(f.f15_ap(1, 0.0));
            }
            fly_for(&mut f, s, |f| iaf_flight::Controls { throttle: 0.74, ..f.controls() });
            f.state().roll.to_degrees()
        };
        let (level, heavy, held) = (roll(0.0, false, 5.0), roll(240.0, false, 5.0), roll(240.0, true, 60.0));
        println!(
            "{n}: 5 s hands-off {level:+.2}°, after a 4 min dump {heavy:+.2}°, a minute on the autopilot {held:+.2}°"
        );
        assert!(level.abs() < 0.2 && heavy < level - 0.5 && held.abs() < 1.5, "{n}: {level} {heavy} {held}");
    }
}

#[test]
fn a_rolling_pull_or_push_on_the_f15s_limits() {
    // The stick alone, held to its corners for 6 s: the load's rolling limit is counted and breaks nothing that the
    // jet's own symmetric limits would not.
    for (n, load) in [("F-15C", &[600][..]), ("F-15C", &[500]), ("F-15I", &[600]), ("F-15I", &[500])] {
        let mut counted = 0;
        for kt in [350.0, 450.0, 550.0] {
            for y in [1.0, -1.0] {
                let run = |load: Option<&[i32]>| {
                    let mut f = flight(jets::by_type(n).unwrap(), 3048.0, kt * KT, true);
                    if let Some(l) = load {
                        f.set_load(l);
                    }
                    let c = iaf_flight::Controls { stick_x: 1.0, stick_y: y, throttle: 1.0, ..f.controls() };
                    let mut most = 0.0f64;
                    fly_for(&mut f, 6.0, |s| {
                        most = most.max((s.state().g as f64).abs());
                        c
                    });
                    (f.limits(), f.state().crashed, most)
                };
                let ((own, crashed_own, _), (l, crashed, most)) = (run(None), run(Some(load)));
                println!("{n} {load:?} {kt} kt, stick {y:+}: {most:.2} g, own {} load {}", own.structure, l.structure);
                assert!(l.structure <= own.structure.max(1) && crashed == crashed_own, "{n} {load:?} {kt} kt {y}");
                counted += l.over_g;
            }
        }
        assert!(counted > 0, "{n} {load:?}: the rolling limit counted");
    }
}
