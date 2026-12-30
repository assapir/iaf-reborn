//! Low level (docs/ai.md §20; modern-iaf/docs/ai-plan.md K17) on the 6-DoF over hilly terrain: the terrain following
//! at a set height, every AI jet's ground collision avoidance (here in the BFM loop's dive at the ground) and the
//! attack's low run-in with the pop-up. The jets' orders go through `iaf_ai::apply`, which sets the floor. Skips with
//! a message when `assets/converted/own` is not built.

use std::path::{Path, PathBuf};

use iaf_ai::flight::{FLOOR_M, Order, Threat};
use iaf_ai::{Bandit, Bogey, Call, Flight, Skill, apply};
use iaf_avionics::bombs::Bomb;
use iaf_flight::autopilot::{Autopilot, Config, MODE_BFM, MODE_STEER, Steer};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;
/// 200 ft (m).
const AGL_200FT: f32 = 61.0;
/// combat.gd's AI stores: the steered fall's along-track clamp (m/s²); the MK-82's blast radius (m).
const CLAMP: f64 = 15.0;
const BLAST_M: f64 = 50.0;
/// The BFM loop's steepest dive (its 60° line) with the overshoot allowed, deg.
const BFM_STEEP_MAX_DEG: f64 = 68.0;

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    (dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file()).then_some(dir)
}

/// Rolling hills 20 to 380 m high, slopes up to about 6° (the Negev's hills between Be'er Sheva and Dimona, inferred).
fn hills(x: f64, y: f64) -> f64 {
    200.0 + 120.0 * (y / 2500.0).sin() * (x / 3000.0).cos() + 60.0 * (y / 1200.0 + x / 1800.0).sin()
}

fn start(dir: &Path, ty: &str, pos: Vec3, speed: f64) -> (Fm, Autopilot) {
    let (prm, env) = iaf_flight::load_with(dir, ty, DataSet::Original).unwrap();
    let st = Start {
        position: pos,
        pitch: 0.0,
        roll: 0.0,
        heading: 0.0,
        velocity: Vec3::NORTH * speed,
        airborne: true,
        engine_on: true,
    };
    (Fm::start(ty, prm, env, st), Autopilot::new(Config::load(dir)))
}

/// One frame of a jet over the hills: its autopilot, its flight model on the ground under it; its height above it.
fn step(fm: &mut Fm, ap: &mut Autopilot) -> f64 {
    step_on(fm, ap, &hills)
}

/// [`step`] over the terrain `h`.
fn step_on(fm: &mut Fm, ap: &mut Autopilot, h: &dyn Fn(f64, f64) -> f64) -> f64 {
    let p = fm.state().position;
    if let Fm::SixDof(s) = fm {
        s.set_ground_height(h(p[0], p[1]) as f32);
    }
    ap.step(fm, &|x, y| h(x, y) as f32);
    fm.step(DT);
    let s = fm.state();
    assert!(s.crashed.is_none(), "crashed at {:?}: {:?}", s.position, s.crashed);
    s.position[2] - h(s.position[0], s.position[1])
}

/// Flat ground at 400 m with a knoll every 5 km: 50 m high, 300 m across (the Negev's test run, test_low_level.gd).
fn knolls(_x: f64, y: f64) -> f64 {
    let d = (y.rem_euclid(5000.0) - 2500.0).abs();
    400.0 + (50.0 * (1.0 - d / 150.0)).max(0.0)
}

#[test]
fn follows_over_a_knoll_without_a_balloon() {
    // A Sufa at 200 ft over flat ground with sharp 50 m knolls: it climbs over each in time, so the fly-up stays out,
    // and comes back down; never 120 m above the ground or under the floor.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let (mut fm, mut ap) = start(&dir, "F-16I", Vec3::new(0.0, 0.0, 461.0), 230.0);
    let order = Order {
        mode: Some(MODE_STEER),
        steer: Some(Steer { to: Vec3::new(0.0, 60_000.0, 461.0), g: 3.0, speed: 230.0, thr_max: 1.0, fighter: false }),
        follow: Some(AGL_200FT),
        low: true,
        ..Order::default()
    };
    let (mut t, mut lo, mut hi) = (0.0, f64::MAX, 0.0f64);
    while fm.state().position[1] < 30_000.0 {
        apply(&order, &mut ap, &mut fm);
        let agl = step_on(&mut fm, &mut ap, &knolls);
        t += DT;
        assert!(t < 300.0, "too slow");
        if fm.state().position[1] > 1_000.0 {
            (lo, hi) = (lo.min(agl), hi.max(agl));
        }
    }
    println!("over the knolls: {lo:.0}..{hi:.0} m");
    assert!(lo > FLOOR_M as f64 && hi < 120.0, "{lo:.0}..{hi:.0} m");
}

#[test]
fn follows_200_ft_over_the_hills() {
    // A Sufa and a MiG-29A at 1,000 m ordered north at 200 ft above the terrain for 40 km: down to the height, then on
    // it over the hills, never under the floor.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    for ty in ["F-16I", "MiG-29A"] {
        let (mut fm, mut ap) = start(&dir, ty, Vec3::new(0.0, 0.0, 1000.0), 250.0);
        let to = Vec3::new(0.0, 60_000.0, 1000.0);
        let order = Order {
            mode: Some(MODE_STEER),
            steer: Some(Steer { to, g: 3.0, speed: 250.0, thr_max: 1.0, fighter: ty == "MiG-29A" }),
            follow: Some(AGL_200FT),
            low: true,
            ..Order::default()
        };
        let (mut t, mut low, mut on, mut sum, mut n) = (0.0, f64::MAX, None, 0.0, 0);
        while fm.state().position[1] < 40_000.0 {
            apply(&order, &mut ap, &mut fm);
            let agl = step(&mut fm, &mut ap);
            t += DT;
            assert!(t < 300.0, "{ty}: too slow");
            if on.is_none() && agl < 1.5 * AGL_200FT as f64 {
                on = Some(fm.state().position[1]);
            }
            if on.is_some() {
                (low, sum, n) = (low.min(agl), sum + agl, n + 1);
            }
        }
        let mean = sum / n as f64;
        println!("{ty}: on the height after {:.0} m; least {low:.0} m, mean {mean:.0} m", on.unwrap_or(f64::NAN));
        assert!(on.is_some_and(|y| y < 15_000.0), "{ty}: down to the height");
        assert!(low > FLOOR_M as f64, "{ty}: {low:.0} m, under the floor");
        assert!((45.0..120.0).contains(&mean), "{ty}: mean {mean:.0} m");
    }
}

#[test]
fn bfm_dive_at_the_ground_pulls_out() {
    // A MiG-29A in the BFM loop at 1,200 m chasing a point deep under the hills (a bogey's dive to the deck): it dives
    // steeply and pulls out over the floor. One started on its back in a 45° dive at 1,500 m does too. Each with the
    // watch-ground and the fly-up over it, and flying low (the fly-up alone).
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    for (inverted, flying_low) in [(false, false), (true, false), (false, true), (true, true)] {
        let (prm, env) = iaf_flight::load_with(&dir, "MiG-29A", DataSet::Original).unwrap();
        let (pitch, roll, z) = if inverted { (-45f64, 180f64, 1500.0) } else { (0.0, 0.0, 1200.0) };
        let p = pitch.to_radians();
        let st = Start {
            position: Vec3::new(0.0, 0.0, z),
            pitch: p as f32,
            roll: roll.to_radians() as f32,
            heading: 0.0,
            velocity: Vec3::new(0.0, p.cos(), p.sin()) * 260.0,
            airborne: true,
            engine_on: true,
        };
        let mut fm = Fm::start("MiG-29A", prm, env, st);
        let mut ap = Autopilot::new(Config::load(&dir));
        let order = Order {
            mode: Some(MODE_BFM),
            steer: Some(Steer {
                to: Vec3::new(0.0, 3_000.0, -3_000.0),
                g: 7.0,
                speed: 260.0,
                thr_max: 1.0,
                fighter: true,
            }),
            low: flying_low,
            ..Order::default()
        };
        let (mut low, mut dive, mut t) = (f64::MAX, 0.0f64, 0.0);
        while t < 40.0 {
            apply(&order, &mut ap, &mut fm);
            low = low.min(step(&mut fm, &mut ap));
            dive = dive.min(fm.state().velocity[2] as f64);
            t += DT;
        }
        let s = fm.state();
        println!(
            "inverted {inverted}, low {flying_low}: dived at {dive:.0} m/s, least {low:.0} m over the hills, now {:.0} m",
            s.position[2]
        );
        assert!(dive < -100.0, "it dived");
        assert!(low > 0.5 * FLOOR_M as f64, "{low:.0} m");
    }
}

#[test]
fn bfm_after_a_low_drone_pulls_out() {
    // A Sufa flying low (the fly-up alone), slow and on its back at 2,000 m over the hills after a loop, in the BFM loop
    // at full power on a drone 60 m over the ground ahead (the fight's point held 500 m over the ground): it rolls and
    // pulls down into a steep dive, gains speed in it and pulls out over the floor. The fly-up's
    // prediction takes the roll still going on away from wings level, the load factor building after the roll and the
    // speed gained in the pull-out (docs/ai.md §20). The BFM loop keeps its path within 60° of the horizon going down
    // (a few degrees over, the jet's pull building), not over the top through the vertical (§18.2).
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let (prm, env) = iaf_flight::load_with(&dir, "F-16I", DataSet::Original).unwrap();
    let p = 30f64.to_radians();
    let st = Start {
        position: Vec3::new(0.0, 0.0, hills(0.0, 0.0) + 2_000.0),
        pitch: p as f32,
        roll: 150f32.to_radians(),
        heading: 0.0,
        velocity: Vec3::new(0.0, p.cos(), p.sin()) * 120.0,
        airborne: true,
        engine_on: true,
    };
    let mut fm = Fm::start("F-16I", prm, env, st);
    let mut ap = Autopilot::new(Config::load(&dir));
    let (mut low, mut fast, mut steep, mut t) = (f64::MAX, 0.0f32, 0.0f64, 0.0);
    while t < 40.0 {
        let drone = Vec3::new(0.0, 1_200.0 + 50.0 * t, 0.0);
        let drone = Vec3::new(drone[0], drone[1], hills(drone[0], drone[1]) + 60.0);
        let me = fm.state().position;
        let to = Vec3::new(drone[0], drone[1], drone[2].max(hills(me[0], me[1]) + 500.0));
        let order = Order {
            mode: Some(MODE_BFM),
            steer: Some(Steer { to, g: 9.0, speed: 600.0, thr_max: 1.0, fighter: true }),
            low: true,
            ..Order::default()
        };
        apply(&order, &mut ap, &mut fm);
        low = low.min(step(&mut fm, &mut ap));
        let s = fm.state();
        fast = fast.max(s.speed);
        steep = steep.max((-s.velocity[2] as f64 / s.speed.max(1.0) as f64).clamp(-1.0, 1.0).asin().to_degrees());
        t += DT;
    }
    println!("after the drone: least {low:.0} m over the hills, {fast:.0} m/s at most, dived at {steep:.0}° at most");
    assert!(fast > 250.0, "it dived ({fast:.0} m/s)");
    assert!(steep < BFM_STEEP_MAX_DEG, "its path dived at {steep:.0}°");
    assert!(low > 0.5 * FLOOR_M as f64, "{low:.0} m");
}

/// A ridge across the way north: from 5 km on the ground climbs at `deg` to `high` m, then falls as steeply (the
/// Hermon's flanks: 25° to 40° over 1,000 m and more).
fn ridge(y: f64, deg: f64, high: f64) -> f64 {
    let up = deg.to_radians().tan();
    (high - (y - 5_000.0 - high / up).abs() * up).max(0.0)
}

/// A dogfight up to and over a [`ridge`]: `ty` at `speed` m/s and `alt` m over the valley, the fight's own tree on a
/// bogey 1.5 km ahead that clears the ridge by 150 m. Its least height above the ground (m), NaN once it hit it.
fn fight_over(dir: &Path, ty: &str, (deg, high): (f64, f64), speed: f64, alt: f64) -> f64 {
    let (mut fm, mut ap) = start(dir, ty, Vec3::new(0.0, 0.0, alt), speed);
    let ground = |_: f64, y: f64| ridge(y, deg, high);
    let mut flight = Flight::default();
    flight.add(1, true, &fm, &mut ap);
    flight.enemy(Skill::HIGH, Vec3::new(0.0, 0.0, alt));
    let (mut t, mut low, mut bogey) = (0.0, f64::MAX, Vec3::new(300.0, 1_500.0, alt));
    let mut fought = false;
    while t < 60.0 {
        // The bogey flies the ridge's line, seen 1.5 km ahead of it.
        let h = ridge(bogey[1] + 1_500.0, deg, high).max(ridge(bogey[1], deg, high)) + 150.0;
        let to = Vec3::new(bogey[0], bogey[1] + 200.0 * DT, bogey[2] + (h - bogey[2]).clamp(-150.0 * DT, 150.0 * DT));
        let b = Bogey { pos: to, vel: (to - bogey) / DT };
        bogey = to;
        flight.sense(1, true, &fm, &ap);
        flight.bandits(vec![Bandit::new(1, b, 0.0)]);
        flight.weapons(1, (0.0, 0.0), true, false);
        flight.step(t);
        fought |= ap.mode() == MODE_BFM;
        apply(&flight.members[0].order, &mut ap, &mut fm);
        let p = fm.state().position;
        fm.set_ground_height(ground(p[0], p[1]) as f32);
        ap.step(&mut fm, &|x, y| ground(x, y) as f32);
        fm.step(DT);
        let s = fm.state();
        low = low.min(s.position[2] - ground(s.position[0], s.position[1]));
        if s.crashed.is_some() || low < 0.0 {
            println!("{ty} {deg}° {high} m, {speed} m/s, {alt} m: hit at {t:.1} s, y {:.0}, {:.0} m/s", p[1], s.speed);
            return f64::NAN;
        }
        t += DT;
    }
    assert!(fought, "{ty}: it fought");
    println!("{ty} {deg}° {high} m, {speed} m/s, {alt} m: least {low:.0} m");
    low
}

#[test]
fn a_fight_clears_a_steep_ridge() {
    // The wingman lost near the Hermon (30 December 2026): a fight that runs up to rising ground steeper than the
    // fly-up's climb, fast and slow, low and at the fight's floor.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut hits = Vec::new();
    for ty in ["F-16I", "MiG-29A"] {
        for shape in [(15.0, 800.0), (25.0, 1_000.0), (35.0, 1_500.0), (45.0, 1_500.0)] {
            for speed in [130.0, 180.0, 240.0, 300.0] {
                for alt in [300.0, 600.0] {
                    let low = fight_over(&dir, ty, shape, speed, alt);
                    if low.is_nan() || low < 0.5 * FLOOR_M as f64 {
                        hits.push((ty, shape, speed, alt, low));
                    }
                }
            }
        }
    }
    assert!(hits.is_empty(), "{} into the ridge: {hits:?}", hits.len());
}

/// A fighter (High) from `z` m over flat ground and `speed` m/s, first dived by the BFM loop to a path of `gamma` deg
/// (0: none) at a point `side` m to its right, with a missile (`ir` or radar) flying at it from 8 km off its nose by
/// `off` deg for 12 s, then clear: its heights (m) and paths (deg) over 25 s, up to where it broke up or hit the ground
/// (true).
fn defends(
    dir: &Path,
    ty: &str,
    (z, gamma, side, speed): (f64, f64, f64, f64),
    off: f64,
    ir: bool,
) -> (Vec<(f64, f64)>, bool) {
    // (The 6-DoF starts level whatever the start's pitch and bank.)
    let (mut fm, mut ap) = start(dir, ty, Vec3::new(0.0, 0.0, z), speed);
    fm.set_ground_height(0.0);
    let gam = |fm: &Fm| {
        let s = fm.state();
        ((s.velocity[2] / s.speed.max(1.0)).clamp(-1.0, 1.0).asin().to_degrees()) as f64
    };
    let mut dived = 0.0;
    while gam(&fm) > gamma && dived < 20.0 {
        let p = fm.state().position;
        let to = p + Vec3::new(side, 1_000.0, -4_000.0);
        let steer = Some(Steer { to, g: 7.0, speed: 250.0, thr_max: 1.0, fighter: true });
        apply(&Order { mode: Some(MODE_BFM), steer, ..Order::default() }, &mut ap, &mut fm);
        ap.step(&mut fm, &|_, _| 0.0);
        fm.step(DT);
        dived += DT;
    }
    assert!(gam(&fm) <= gamma, "{ty}: in the dive");
    let from = fm.state();
    let h = from.heading as f64 + off.to_radians();
    let mut flight = Flight::default();
    flight.add(1, true, &fm, &mut ap);
    flight.enemy(Skill::HIGH, Vec3::new(0.0, 0.0, z));
    let mut missile = from.position + Vec3::new(h.sin(), h.cos(), 0.0) * 8_000.0;
    let (mut t, mut path) = (0.0, Vec::new());
    while t < 25.0 {
        let vel = (fm.state().position - missile).try_normalize().unwrap() * 600.0;
        missile += vel * DT;
        flight.sense(1, true, &fm, &ap);
        flight.threat(1, (t < 12.0).then_some(Threat { pos: missile, vel, launch: true, ir, ground: !ir }));
        flight.step(t);
        apply(&flight.members[0].order, &mut ap, &mut fm);
        ap.step(&mut fm, &|_, _| 0.0);
        fm.step(DT);
        let s = fm.state();
        path.push((s.position[2], gam(&fm)));
        if s.crashed.is_some() || s.position[2] < 0.0 {
            return (path, true);
        }
        t += DT;
    }
    (path, false)
}

#[test]
fn a_defence_in_a_dive_pulls_out() {
    // A missile's warning in a dogfight's steep dive, slow and high: the defence's turn comes after the pull-out, so
    // the path never goes on to the vertical, and the jet keeps clear of the ground.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut bad = Vec::new();
    for ty in ["F-16I", "F-16", "MiG-29A"] {
        for (speed, side) in [(150.0, 0.0), (150.0, 2_000.0), (200.0, 2_000.0), (250.0, -2_000.0)] {
            for off in [-150.0, -60.0, 30.0, 90.0, 180.0] {
                for ir in [true, false] {
                    let (path, lost) = defends(&dir, ty, (9_000.0, -55.0, side, speed), off, ir);
                    let low = path.iter().map(|p| p.0).fold(f64::MAX, f64::min);
                    let steep = path.iter().map(|p| p.1).fold(f64::MAX, f64::min);
                    if lost || steep < -BFM_STEEP_MAX_DEG || low < 2_000.0 {
                        bad.push(format!(
                            "{ty} {speed} m/s, side {side} m, {off}°, ir {ir}: lost {lost}, {steep:.0}°, {low:.0} m"
                        ));
                    }
                }
            }
        }
    }
    assert!(bad.is_empty(), "{}: {bad:#?}", bad.len());
}

#[test]
fn a_low_defence_stays_low() {
    // At 250 m the defence against a ground launcher's missile is a turn at its height, no climb into the radar's view.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    for ty in ["F-16I", "MiG-29A"] {
        for off in [-120.0, 0.0, 45.0, 180.0] {
            let (path, lost) = defends(&dir, ty, (250.0, 0.0, 0.0, 250.0), off, false);
            let (low, high) = path.iter().fold((f64::MAX, 0.0f64), |(a, b), p| (a.min(p.0), b.max(p.0)));
            println!("{ty} {off}°: {low:.0}..{high:.0} m");
            assert!(!lost && low > FLOOR_M as f64 && high < 400.0, "{ty} {off}°: {low:.0}..{high:.0} m, lost {lost}");
        }
    }
}

/// The longest time (s) `ty`'s α stays over 40° in the 40 s after a dogfight's zoom to a climb of `climb` deg from
/// `speed` m/s at 4,000 m: the steer loop's turn (a break) to a point `side` deg off its track, or the BFM loop on up.
fn stalls(dir: &Path, ty: &str, (speed, climb): (f64, f64), side: Option<f64>) -> f64 {
    let (mut fm, mut ap) = start(dir, ty, Vec3::new(0.0, 0.0, 4_000.0), speed);
    fm.set_ground_height(0.0);
    let (mut up, mut t, mut held, mut worst) = (None, 0.0, 0.0, 0.0f64);
    while up.is_none_or(|u| t < u + 40.0) && t < 80.0 {
        let s = fm.state();
        if up.is_none() && s.velocity[2] as f64 > s.speed as f64 * climb.to_radians().sin() {
            up = Some(t);
        }
        let (mode, to) = match (up, side) {
            (Some(_), Some(a)) => {
                let h = s.heading as f64 + a.to_radians();
                (MODE_STEER, s.position + Vec3::new(h.sin(), h.cos(), 0.0) * 20_000.0)
            }
            _ => (MODE_BFM, s.position + Vec3::new(0.0, 500.0, 4_000.0)),
        };
        let thr_max = if mode == MODE_STEER { 0.74 } else { 1.0 };
        let steer = Some(Steer { to, g: 7.0, speed: 300.0, thr_max, fighter: true });
        apply(&Order { mode: Some(mode), steer, ..Order::default() }, &mut ap, &mut fm);
        ap.step(&mut fm, &|_, _| 0.0);
        fm.step(DT);
        held = if fm.state().alpha.abs().to_degrees() > 40.0 { held + DT } else { 0.0 };
        worst = worst.max(held);
        t += DT;
    }
    worst
}

#[test]
fn a_zoom_out_of_speed_noses_over() {
    // The jets lost with no killer (30 December 2026): a dogfight's climb ran out of speed, the jet hung on its nose
    // and fell in a deep stall to the ground.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut bad = Vec::new();
    for ty in ["F-16I", "F-16", "MiG-29A"] {
        for from in [(130.0, 40.0), (160.0, 50.0), (200.0, 55.0)] {
            for side in [None, Some(-150.0), Some(60.0), Some(180.0)] {
                let worst = stalls(&dir, ty, from, side);
                println!("{ty} {from:?} {side:?}: {worst:.1} s");
                if worst > 2.0 {
                    bad.push((ty, from, side, worst));
                }
            }
        }
    }
    assert!(bad.is_empty(), "{} stalled: {bad:?}", bad.len());
}

/// Where the store released at `p` with velocity `v`, aimed at `aim`, meets the target's height.
fn impact(p: Vec3, v: Vec3, aim: Vec3) -> Vec3 {
    let b = Bomb::launch(0.0, p, v, aim, CLAMP, Vec3::ZERO);
    let mut t = 0.0;
    while b.position(t)[2] > aim[2] && t < 120.0 {
        t += 0.01;
    }
    b.position(t)
}

#[test]
fn low_run_in_pops_up_into_the_dive() {
    // The four-ship at 1,500 m over the hills, the flight low at 200 ft; "attack my target" for #2 with bombs on a
    // target 30 km ahead: #2 comes down to 200 ft, runs in on the terrain following, pops up 4 nm out at 30°, dives
    // and releases on the target, egresses low again; never under the floor.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut flight = Flight::default();
    let mut jets = Vec::new();
    for i in 0..4 {
        let s = if i == 0 { [0.0; 3] } else { iaf_ai::SHAPES[0].1[i - 1] };
        let (mut fm, mut ap) = start(&dir, "F-16I", Vec3::new(s[1] as f64, s[0] as f64, 1500.0), 230.0);
        flight.add(i as u8 + 1, i > 0, &fm, &mut ap);
        if i == 0 {
            let to = Vec3::new(0.0, 15_000.0, 1500.0);
            ap.steer = Some(Steer { to, g: 2.0, speed: 230.0, thr_max: 1.0, fighter: false });
            ap.set_mode(&mut fm, MODE_STEER);
        }
        jets.push((fm, ap));
    }
    flight.ground_weapon(2, Some(false));
    flight.low(Some(AGL_200FT));
    let at = Vec3::new(0.0, 30_000.0, hills(0.0, 30_000.0));
    let (mut t, mut calls, mut release) = (0.0, Vec::<(f64, Call)>::new(), None);
    let mut track: Vec<(f64, f64, f64)> = Vec::new(); // #2's (time, distance to the target, height above the hills)
    let mut low_all = f64::MAX;
    let said = |calls: &[(f64, Call)], id: &str| calls.iter().find(|(_, c)| c.from == 2 && c.id == id).map(|c| c.0);
    while t < 600.0 && said(&calls, "done").is_none() {
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        flight.ground_target(Some(Bogey { pos: at, vel: Vec3::ZERO }));
        if t == 0.0 {
            assert_eq!(flight.attack(t, 2, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
        }
        calls.extend(flight.step(t).into_iter().map(|c| (t, c)));
        for (i, (fm, ap)) in jets.iter_mut().enumerate().skip(1) {
            let order = flight.members[i].order;
            if i == 1 && order.release && release.is_none() {
                let s = fm.state();
                let v = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
                release = Some(((impact(s.position, v, at) - at).length(), s.position[2] - at[2]));
                flight.released(t, 2);
                flight.ground_weapon(2, None);
            }
            apply(&order, ap, fm);
        }
        for (i, (fm, ap)) in jets.iter_mut().enumerate() {
            let agl = step(fm, ap);
            if i == 1 {
                let p = fm.state().position;
                track.push((t, (p[0] - at[0]).hypot(p[1] - at[1]), agl));
                low_all = low_all.min(agl);
            }
        }
        t += DT;
    }
    let phase = |from: f64, to: f64| track.iter().filter(move |(_, d, _)| *d < from && *d > to).map(|x| x.2);
    // The run-in from 20 to 9 km out: on the terrain following.
    let (lo, hi) = phase(20_000.0, 9_000.0).fold((f64::MAX, 0.0f64), |(a, b), h| (a.min(h), b.max(h)));
    let apex = phase(7_408.0, 0.0).fold(0.0f64, f64::max);
    println!(
        "#2: in {:?} release {:?} done {:?}; run-in {lo:.0}..{hi:.0} m, apex {apex:.0} m, release {release:?}, least {low_all:.0} m",
        said(&calls, "in"),
        said(&calls, "release"),
        said(&calls, "done")
    );
    assert!(said(&calls, "done").is_some(), "#2 done: {calls:?}");
    assert!(lo > FLOOR_M as f64 && hi < 150.0, "low run-in: {lo:.0}..{hi:.0} m");
    assert!(apex > 1_400.0, "the pop-up: {apex:.0} m");
    let (miss, _) = release.expect("released");
    assert!(miss < BLAST_M, "the store {miss:.0} m off");
    assert!(low_all > FLOOR_M as f64, "#2 at {low_all:.0} m");
    // The egress low again: the last 2 km before "done" under 150 m.
    let tail = track.iter().rev().take_while(|x| x.1 > 6_000.0).map(|x| x.2).fold(0.0f64, f64::max);
    assert!(tail < 150.0, "egress low: {tail:.0} m");
}

#[test]
fn the_leads_low_level_order() {
    // The lead's radio order to the flight: "low" sets the low level (each wingman acks, its order flies low), "high"
    // ends it; to one wingman it is unable.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut flight = Flight::default();
    let mut jets = Vec::new();
    for i in 0..4 {
        let s = if i == 0 { [0.0; 3] } else { iaf_ai::SHAPES[0].1[i - 1] };
        let (fm, mut ap) = start(&dir, "F-16I", Vec3::new(s[1] as f64, s[0] as f64, 1500.0), 230.0);
        flight.add(i as u8 + 1, i > 0, &fm, &mut ap);
        jets.push((fm, ap));
    }
    let run = |flight: &mut Flight, t: f64| {
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        let mut calls = Vec::new();
        for k in 0..120 {
            calls.extend(flight.step(t + k as f64 * DT));
        }
        calls
    };
    run(&mut flight, 0.0);
    let ids = |calls: &[Call], id: &str| calls.iter().filter(|c| c.id == id).count();
    assert!(!flight.command(2.0, 2, "low"));
    assert_eq!(ids(&run(&mut flight, 2.0), "unable"), 1);
    assert!(!flight.members[1].order.low);
    assert!(flight.command(4.0, 0, "low"));
    assert_eq!(ids(&run(&mut flight, 4.0), "ack"), 3);
    assert!((1..4).all(|i| flight.members[i].order.low));
    assert!(flight.command(6.0, 0, "high"));
    assert_eq!(ids(&run(&mut flight, 6.0), "ack"), 3);
    assert!((1..4).all(|i| !flight.members[i].order.low));
}
