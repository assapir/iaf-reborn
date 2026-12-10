//! The AI autopilot (docs/ai.md §7–§8) flying the original data: route following (mode 7), close
//! formation (mode 1), the take-off sequence (mode 9) at Ramat David and the Dogchase (mode 0x11). Needs
//! `assets/install`.

use std::path::{Path, PathBuf};

use iaf_flight::airbase::Airbase;
use iaf_flight::autopilot::{self, Autopilot, Config, Leader, Waypoint};
use iaf_flight::{Aircraft, DataSet, Start, Vec3};

fn install() -> Option<PathBuf> {
    let p = std::env::var_os("IAF_INSTALL")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/install"));
    p.join("resource/md").is_dir().then_some(p)
}

fn jet(install: &Path, name: &str, pos: Vec3, heading_deg: f32, airborne: bool) -> Aircraft {
    jet_with(install, name, DataSet::Original, pos, heading_deg, airborne)
}

fn jet_with(install: &Path, name: &str, set: DataSet, pos: Vec3, heading_deg: f32, airborne: bool) -> Aircraft {
    let (p, e) = iaf_flight::load_with(install, name, set).unwrap();
    let h = heading_deg.to_radians();
    let v = if airborne { 282.84 } else { 0.0 };
    let st = Start {
        position: pos,
        pitch: 0.0,
        roll: 0.0,
        heading: h,
        velocity: Vec3::new((v * h.sin()) as f64, (v * h.cos()) as f64, 0.0),
        airborne,
        engine_on: true,
    };
    let mut a = Aircraft::start(p, e, st);
    a.ground_height = 0.0;
    a
}

const DT: f64 = 1.0 / 60.0;

fn fly(ac: &mut Aircraft, ap: &mut Autopilot, seconds: f64, ground: f32) {
    let g = |_: f64, _: f64| ground;
    for _ in 0..(seconds / DT) as usize {
        ac.ground_height = ground;
        ap.step(ac, &g);
        ac.step(DT);
    }
}

#[test]
fn follows_its_route() {
    let Some(inst) = install() else { return };
    let mut ac = jet(&inst, "MIG29", Vec3::new(0.0, 0.0, 3000.0), 0.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    // North 30 km, then east 30 km, climbing to 4000 m.
    ap.route = vec![
        Waypoint { x: 0.0, y: 30000.0, z: 3000.0, t: 0.0, action: 3 },
        Waypoint { x: 30000.0, y: 30000.0, z: 4000.0, t: 0.0, action: 3 },
        Waypoint { x: 30000.0, y: 60000.0, z: 4000.0, t: 0.0, action: 3 },
    ];
    ap.set_mode(&mut ac, 7);
    assert_eq!(ac.ai_mode, 7);
    let mut closest = [f64::MAX; 3];
    for t in 0..600 {
        fly(&mut ac, &mut ap, 1.0, 0.0);
        let p = ac.state().position;
        if t % 15 == 0 {
            let st = ac.state();
            println!(
                "{t}: {} pos {:.0} {:.0} {:.0} v {:.0} hdg {:.0} pitch {:.1} roll {:.0}",
                ap.stage(),
                p[0],
                p[1],
                p[2],
                st.speed,
                st.heading.to_degrees(),
                st.pitch.to_degrees(),
                st.roll.to_degrees()
            );
        }
        for (i, w) in ap.route.iter().enumerate() {
            closest[i] = closest[i].min((p[0] - w.x).hypot(p[1] - w.y));
        }
        assert!(ac.state().crashed.is_none(), "crashed at {:?}", p);
    }
    let s = ac.state();
    println!("closest {closest:?}, index {}, alt {:.0}, speed {:.0}", ap.wp_index, s.position[2], s.speed);
    for c in closest {
        assert!(c < 2500.0, "passed every waypoint within the capture radius: {closest:?}");
    }
    assert_eq!(ap.wp_index, 2);
    assert!((s.speed - 275.0).abs() < 40.0, "cruise 275 m/s without ETAs ({})", s.speed);
}

/// Better physics `wind` on an AI jet: a 40 kt wind from the west. The autopilot steers the ground track, so the jet
/// crabs into the wind (nose left of north) and its track holds the line to the waypoint 40 km north.
#[test]
fn crabs_to_its_waypoint_in_a_crosswind() {
    let Some(inst) = install() else { return };
    let mut ac = jet(&inst, "MIG29", Vec3::new(0.0, 0.0, 3000.0), 0.0, true);
    ac.set_better_option("wind", true);
    ac.set_wind(40.0, 270.0);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.route = vec![
        Waypoint { x: 0.0, y: 40000.0, z: 3000.0, t: 0.0, action: 3 },
        Waypoint { x: 0.0, y: 80000.0, z: 3000.0, t: 0.0, action: 3 },
    ];
    ap.set_mode(&mut ac, 7);
    let (mut closest, mut off_track, mut crab) = (f64::MAX, 0.0f64, 0.0f32);
    for t in 0..140 {
        fly(&mut ac, &mut ap, 1.0, 0.0);
        let s = ac.state();
        closest = closest.min(s.position[0].hypot(s.position[1] - 40000.0));
        if t > 30 && s.position[1] < 35000.0 {
            off_track = off_track.max(s.position[0].abs());
            crab = (s.heading.to_degrees() + 180.0).rem_euclid(360.0) - 180.0;
        }
    }
    // The crab angle: asin(20.6 / ~280) ≈ 4°.
    println!("closest {closest:.0} m, off track {off_track:.0} m, crab {crab:.1}°");
    assert!(closest < 1000.0, "reached the waypoint ({closest:.0} m)");
    assert!(off_track < 300.0, "the track holds the line ({off_track:.0} m off)");
    assert!((-6.0..-2.5).contains(&crab), "crabbed into the wind: {crab:.1}°");
}

#[test]
fn keeps_close_formation() {
    let Some(inst) = install() else { return };
    let mut lead = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 3000.0), 90.0, true);
    let mut wing = jet(&inst, "F-16", Vec3::new(-1500.0, -1200.0, 2500.0), 90.0, true);
    let cfg = Config::load(&inst);
    let mut lap = Autopilot::new(cfg);
    lap.route = vec![Waypoint { x: 200000.0, y: 0.0, z: 3000.0, t: 0.0, action: 3 }];
    lap.set_mode(&mut lead, 7);
    let mut wap = Autopilot::new(cfg);
    wap.set_mode(&mut wing, 1);
    let g = |_: f64, _: f64| 0.0;
    let mut err = 0.0;
    for i in 0..(240.0 / DT) as usize {
        let ls = lead.state();
        wap.leader = Some(Leader {
            pos: ls.position,
            vel: Vec3::new(ls.velocity[0] as f64, ls.velocity[1] as f64, ls.velocity[2] as f64),
            att: [ls.pitch, ls.roll, ls.heading],
            active: true,
        });
        lap.step(&mut lead, &g);
        wap.step(&mut wing, &g);
        lead.step(DT);
        wing.step(DT);
        if i % 1200 == 0 {
            let (l, w) = (lead.state(), wing.state());
            println!(
                "t {:.0}: offset {:.0} {:.0} {:.0}  v {:.0}/{:.0}",
                i as f64 * DT,
                w.position[0] - l.position[0],
                w.position[1] - l.position[1],
                w.position[2] - l.position[2],
                w.speed,
                l.speed
            );
        }
        if i as f64 * DT > 180.0 {
            // The slot: 20 m behind, 100 m right of the leader (UNCERTAIN side, docs/ai.md §8.5).
            let (l, w) = (lead.state(), wing.state());
            let d = [w.position[0] - l.position[0], w.position[1] - l.position[1]];
            err = f64::max(err, (d[0] + 20.0).hypot(d[1] + 100.0));
        }
    }
    let (l, w) = (lead.state(), wing.state());
    println!(
        "wingman offset {:.0} {:.0} {:.0}, max error {err:.0}",
        w.position[0] - l.position[0],
        w.position[1] - l.position[1],
        w.position[2] - l.position[2]
    );
    assert!(err < 450.0, "the wingman holds its slot ({err:.0} m)");
}

/// Ramon / Ryak / Aman write their counts and RunwayNumber as floats ("230.0"); the exe truncates them (`54eda0`).
#[test]
fn float_valued_bases_load() {
    let Some(inst) = install() else { return };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let get = |n: &str| bases.iter().find(|b| b.name == n).unwrap();
    assert_eq!(get("Ramon").runway_deg, 230.0);
    assert!(!get("Ramon").hangars.is_empty() && !get("Ramon").from_taxi.is_empty());
    assert_eq!((get("Ryak").runway_deg, get("Aman").runway_deg), (90.0, 260.0));
}

#[test]
fn takes_off_from_ramat_david() {
    take_off_at_ramat_david(0.0);
}

/// World scale Real 1:1 (docs/world-scale.md step 3): the F-16 at true size stands on its wheels 1.69 m above the
/// ground (the `height` helper unscaled; Original ×2: 3.38 m).
#[test]
fn takes_off_from_ramat_david_real_size() {
    take_off_at_ramat_david(F16_CLEARANCE_REAL);
}

/// The F-16 model's `height` helper (f16_h.xfr: y −1.691): its gear clearance at true size.
const F16_CLEARANCE_REAL: f32 = 1.691;

fn take_off_at_ramat_david(clearance: f32) {
    let Some(inst) = install() else { return };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "David").unwrap().clone();
    // A jet parked at its hangar (the first departure turn point's hangar).
    let h = rd.hangars[0];
    let z = rd.lineup[2] as f64;
    let mut ac = jet(&inst, "F-16", Vec3::new(h.x as f64, h.y as f64, z + clearance as f64), h.hdg.to_degrees(), false);
    ac.ground_height = z as f32;
    ac.gear_clearance = clearance;
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases;
    ap.route = vec![Waypoint { x: 340000.0, y: 602383.0, z: 1500.0, t: 20.0, action: 2 }];
    ap.set_mode(&mut ac, 9);
    let mut reached_lineup = false;
    let mut airborne_at = None;
    for s in 0..400 {
        fly(&mut ac, &mut ap, 1.0, z as f32);
        let st = ac.state();
        assert!(st.crashed.is_none(), "no crash ({:?})", st.crashed);
        if (st.position[0] - rd.lineup[0] as f64).hypot(st.position[1] - rd.lineup[1] as f64) < 150.0 {
            reached_lineup = true;
        }
        if airborne_at.is_none() && st.position[2] > z + clearance as f64 + 100.0 {
            airborne_at = Some(s);
        }
    }
    let st = ac.state();
    println!(
        "airborne after {airborne_at:?} s; now {:.0} {:.0} alt {:.0} gear {:.2}",
        st.position[0], st.position[1], st.position[2], st.gear
    );
    assert!(reached_lineup, "taxied to the runway");
    assert!(airborne_at.is_some(), "took off");
    assert!(st.gear > 1.0, "gear up");
}

#[test]
fn lands_at_ramat_david() {
    land_at_ramat_david(0.0, false, 0.0);
}

/// World scale Real 1:1: the autopilot landing with the true-size F-16's 1.69 m gear clearance.
#[test]
fn lands_at_ramat_david_real_size() {
    land_at_ramat_david(F16_CLEARANCE_REAL, false, 0.0);
}

/// Better physics' ground effect: the autopilot still lands on the runway (centreline, stopped, parked:
/// `land_at_ramat_david`'s checks) at the Present scale's clearance (×2) and at true size; the wing's height uses the
/// true-size clearance in both. How far ground effect moves the touchdown is not a property of the physics here: the
/// original's final-approach law (`5d4c50`) switches its glide-path gain tenfold where the jet crosses the path
/// (0.3 above, 0.03 below), so the jet bobs across it, and a last-bit difference between the platforms' libm (sin,
/// atan2…) flips one of those crossings (first at 412.9 s of this flight, 0.11 g for one second). The paths then
/// differ by a metre and the original's 1 Hz lift update decides whether one ground-effect sample falls before the
/// wheels: at 3.38 m the two land 2.8 m apart with ground effect off, and float +17 m (Linux) and +85 m (macOS arm64)
/// with it on (14 Nov). The float itself is asserted
/// on a descent without the autopilot (aircraft.rs `ground_effect_floats_a_gliding_jet`), the same on every platform.
#[test]
fn lands_at_ramat_david_in_ground_effect() {
    for clearance in [2.0 * F16_CLEARANCE_REAL, F16_CLEARANCE_REAL] {
        if let Some([x, off]) = land_at_ramat_david(clearance, true, 0.0) {
            println!("clearance {clearance} m: touchdown x {x:.2}, {off:.2} m off the centreline");
        }
    }
}

/// Better physics "Asymmetric stores": one MK-82 left on the right wing (680 kg·m, about a sixth of the stick at landing
/// speed). The autopilot holds the heavy wing up and lands on the centreline as with balanced stores.
#[test]
fn lands_at_ramat_david_with_unbalanced_stores() {
    if let Some([_, off]) = land_at_ramat_david(0.0, false, 680.0) {
        assert!(off.abs() < 5.0, "on the centreline ({off:.1} m off)");
    }
}

/// The touchdown's x (the landing runs west) and its offset from the centreline, None without the install.
/// `stores_moment` (kg·m, + right wing heavier) turns Better physics "Asymmetric stores" on.
fn land_at_ramat_david(clearance: f32, ground_effect: bool, stores_moment: f32) -> Option<[f64; 2]> {
    let inst = install()?;
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "David").unwrap().clone();
    let z = rd.lineup[2] as f64;
    // Home = a last waypoint 15 km west of the base at 1500 m; the jet starts 40 km further west.
    let home = Waypoint { x: rd.lineup[0] as f64 - 15000.0, y: rd.lineup[1] as f64, z: 1500.0, t: 0.0, action: 7 };
    let mut ac = jet(&inst, "F-16", Vec3::new(home.x - 40000.0, home.y + 5000.0, 2000.0), 90.0, true);
    ac.gear_clearance = clearance;
    ac.true_clearance = Some(F16_CLEARANCE_REAL);
    ac.better.ground_effect = ground_effect;
    ac.better.asymmetric_stores = stores_moment != 0.0;
    ac.set_stores_moment(stores_moment, 0.0);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases;
    ap.route = vec![home];
    ap.set_mode(&mut ac, 8);
    let mut touchdown = None;
    let mut t = 0;
    while t < 1500 && !ap.landed {
        // Step by step: the touchdown's x at the step it happens, not at the next whole second (73 m later).
        for _ in 0..(1.0 / DT) as usize {
            fly(&mut ac, &mut ap, DT, z as f32);
            let st = ac.state();
            if touchdown.is_none() && st.on_ground {
                touchdown = Some((st.position, t));
            }
        }
        let st = ac.state();
        assert!(st.crashed.is_none(), "crashed ({:?}) at {:?}", st.crashed, st.position);
        if t % 60 == 0 {
            println!(
                "{t}: {} pos {:.0} {:.0} {:.0} v {:.0}",
                ap.stage(),
                st.position[0],
                st.position[1],
                st.position[2],
                st.speed
            );
        }
        t += 1;
    }
    let st = ac.state();
    println!(
        "touchdown {touchdown:?}; landed {} after {t} s at {:.0} {:.0}, speed {:.1}",
        ap.landed, st.position[0], st.position[1], st.speed
    );
    let (p, _) = touchdown.expect("touched down");
    // On the runway: within 30 m of the 270° centreline through the lineup point, between its ends.
    assert!(
        (p[1] - rd.lineup[1] as f64).abs() < 30.0,
        "on the runway centreline ({:.0} m off)",
        p[1] - rd.lineup[1] as f64
    );
    assert!(p[0] > RD_RUNWAY_X[0] && p[0] < RD_RUNWAY_X[1], "touchdown on the runway (x {:.0})", p[0]);
    assert!(ap.landed, "stopped on the runway");
    // Then taxis to a hangar and parks with the engine off.
    fly(&mut ac, &mut ap, 600.0, z as f32);
    let st = ac.state();
    let parked = rd.hangars.iter().any(|h| (st.position[0] - h.x as f64).hypot(st.position[1] - h.y as f64) < 100.0);
    println!("after taxi: {:.0} {:.0} speed {:.1} engine {}", st.position[0], st.position[1], st.speed, ac.engine_on);
    assert!(parked && !ac.engine_on, "parked at a hangar, engine off");
    Some([p[0], p[1] - rd.lineup[1] as f64])
}

/// Ramat David's main runway as the setup measures it (airbases.json's first runway): its two ends.
const RD_ENDS: [[f32; 2]; 2] = [[357155.0, 602373.0], [352891.0, 602401.0]];

/// Better physics "Wind and turbulence" (docs/autopilot.md §2.4): a 10 kt easterly turns Ramat David to runway 09.
/// An AI jet taxis from its hangar, backtracks down the runway to the 09 lineup and takes off to the east; another
/// flies home, lands on 09 and taxis back to a hangar.
#[test]
fn ramat_david_into_the_wind() {
    use iaf_flight::airbase::wind_reverses;
    let Some(inst) = install() else { return };
    assert!(wind_reverses(270.0, 10.0, 90.0) && wind_reverses(270.0, 5.0, 179.0));
    assert!(
        !wind_reverses(270.0, 10.0, 180.0)
            && !wind_reverses(270.0, 10.0, 0.0)
            && !wind_reverses(270.0, 4.9, 90.0)
            && !wind_reverses(270.0, 20.0, 300.0)
    );
    let mut bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let i = bases.iter().position(|b| b.name == "David").unwrap();
    let orig = bases[i].clone();
    let rd = orig.reversed(Some(RD_ENDS));
    // The 09 lineup: as far from the east threshold as the 27 lineup is from the west one, on the centreline.
    assert_eq!(rd.runway_deg, 90.0);
    assert!((rd.lineup[0] - (352891.0 + 357155.0 - 356483.0)).abs() < 30.0 && (rd.lineup[1] - 602383.0).abs() < 1.0);
    // A jet lined up on 27 (and a wingman 60 m behind it) moves to 09's lineup, the wingman 60 m behind it there.
    let lead = orig.to_reversed_lineup(&rd, orig.lineup, 270.0).unwrap();
    assert!((lead.0[0] - rd.lineup[0]).abs() < 1.0 && lead.1 == 90.0);
    let wing = orig.to_reversed_lineup(&rd, [orig.lineup[0] + 60.0, orig.lineup[1], orig.lineup[2]], 270.0).unwrap();
    assert!((wing.0[0] - (rd.lineup[0] - 60.0)).abs() < 1.0);
    assert!(orig.to_reversed_lineup(&rd, [orig.lineup[0], orig.lineup[1], orig.lineup[2]], 0.0).is_none());
    bases[i] = rd.clone();
    let z = rd.lineup[2] as f64;

    // Take-off from the first hangar.
    let h = rd.hangars[0];
    let mut ac = jet(&inst, "F-16", Vec3::new(h.x as f64, h.y as f64, z), h.hdg.to_degrees(), false);
    ac.ground_height = z as f32;
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases.clone();
    ap.route = vec![Waypoint { x: 375000.0, y: 602383.0, z: 1500.0, t: 20.0, action: 2 }];
    ap.set_mode(&mut ac, 9);
    let (mut reached, mut lift_off) = (false, None);
    for _ in 0..900 {
        fly(&mut ac, &mut ap, 1.0, z as f32);
        let st = ac.state();
        assert!(st.crashed.is_none(), "no crash ({:?})", st.crashed);
        reached |= (st.position[0] - rd.lineup[0] as f64).hypot(st.position[1] - rd.lineup[1] as f64) < 150.0;
        if lift_off.is_none() && !st.on_ground {
            lift_off = Some((st.position, st.velocity));
        }
    }
    let (p, v) = lift_off.expect("took off");
    println!("lift-off at {:.0} {:.0}, velocity {:.0} {:.0}", p[0], p[1], v[0], v[1]);
    assert!(reached, "taxied to the 09 lineup");
    assert!(v[0] > 50.0 && v[1].abs() < 10.0 && p[0] > rd.lineup[0] as f64, "took off to the east on 09");

    // Home 15 km west at 1500 m; the circuit lands on 09 (eastbound).
    let home = Waypoint { x: orig.lineup[0] as f64 - 15000.0, y: orig.lineup[1] as f64, z: 1500.0, t: 0.0, action: 7 };
    let mut ac = jet(&inst, "F-16", Vec3::new(home.x - 40000.0, home.y + 5000.0, 2000.0), 90.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases;
    ap.route = vec![home];
    ap.set_mode(&mut ac, 8);
    let mut touchdown = None;
    for _ in 0..1800 {
        if ap.landed {
            break;
        }
        fly(&mut ac, &mut ap, 1.0, z as f32);
        let st = ac.state();
        assert!(st.crashed.is_none(), "crashed ({:?}) at {:?}", st.crashed, st.position);
        if touchdown.is_none() && st.on_ground {
            touchdown = Some((st.position, st.velocity));
        }
    }
    let (p, v) = touchdown.expect("touched down");
    println!("touchdown at {:.0} {:.0}, velocity {:.0} {:.0}", p[0], p[1], v[0], v[1]);
    assert!((p[1] - rd.lineup[1] as f64).abs() < 30.0, "on the centreline");
    assert!(p[0] > RD_RUNWAY_X[0] && p[0] < RD_RUNWAY_X[1] && v[0] > 30.0, "landed eastbound on the runway");
    assert!(ap.landed, "stopped on the runway");
    fly(&mut ac, &mut ap, 900.0, z as f32);
    let st = ac.state();
    let parked = rd.hangars.iter().any(|h| (st.position[0] - h.x as f64).hypot(st.position[1] - h.y as f64) < 100.0);
    println!("after taxi: {:.0} {:.0} speed {:.1} engine {}", st.position[0], st.position[1], st.speed, ac.engine_on);
    assert!(parked && !ac.engine_on, "parked at a hangar, engine off");
}

/// The player's autopilot (docs/autopilot.md) runs in FM mode 0 and returns the commands it posted.
fn fly_player(ac: &mut Aircraft, ap: &mut Autopilot, seconds: f64, ground: f32) -> Vec<iaf_flight::autopilot::Out> {
    let g = |_: f64, _: f64| ground;
    let mut outs = Vec::new();
    for _ in 0..(seconds / DT) as usize {
        ac.ground_height = ground;
        outs.push(ap.step(ac, &g));
        ac.step(DT);
    }
    outs
}

#[test]
fn player_level_mode_holds_heading_and_altitude() {
    let Some(inst) = install() else { return };
    // Engaged in a 20° bank, nose 5° up: LevelWingsPitch0, then KeepOrientation.
    let (p, e) = iaf_flight::load_with(&inst, "F-16", DataSet::Original).unwrap();
    let mut ac = Aircraft::start(
        p,
        e,
        Start {
            position: Vec3::new(0.0, 0.0, 3000.0),
            pitch: 5f32.to_radians(),
            roll: 20f32.to_radians(),
            heading: 0.0,
            velocity: Vec3::new(0.0, 250.0, 0.0),
            airborne: true,
            engine_on: true,
        },
    );
    ac.ground_height = 0.0;
    let mut c = ac.controls();
    c.throttle = 0.74;
    ac.set_controls(c);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.player_mode(&mut ac, 1, 0);
    assert!(ap.player_active());
    assert_eq!(ac.ai_mode, 0, "the FM keeps the player's rules");
    fly_player(&mut ac, &mut ap, 30.0, 0.0);
    let s0 = ac.state();
    println!(
        "after 30 s: {} roll {:.1} pitch {:.1} hdg {:.1} alt {:.0}",
        ap.stage(),
        s0.roll.to_degrees(),
        s0.pitch.to_degrees(),
        s0.heading.to_degrees(),
        s0.position[2]
    );
    assert!(ap.stage().contains("keep orientation"), "levelled, then keeps orientation ({})", ap.stage());
    let outs = fly_player(&mut ac, &mut ap, 60.0, 0.0);
    let s1 = ac.state();
    println!(
        "after 90 s: roll {:.1} hdg {:.1} alt {:.0} speed {:.0}",
        s1.roll.to_degrees(),
        s1.heading.to_degrees(),
        s1.position[2],
        s1.speed
    );
    assert!(s1.roll.to_degrees().abs() < 3.0, "wings level");
    assert!(wrap_deg(s1.heading.to_degrees() - s0.heading.to_degrees()).abs() < 2.0, "heading held");
    assert!((s1.position[2] - s0.position[2]).abs() < 150.0, "altitude held");
    assert!(outs.iter().all(|o| o.thr.is_none()), "no autothrottle in level mode");
    ap.player_mode(&mut ac, 0, 0);
    assert!(!ap.player_active());
}

fn wrap_deg(a: f32) -> f32 {
    (a + 540.0).rem_euclid(360.0) - 180.0
}

#[test]
fn player_nav_flies_to_the_selected_waypoint() {
    let Some(inst) = install() else { return };
    let mut ac = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 3000.0), 90.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.route = vec![
        Waypoint { x: 0.0, y: 40000.0, z: 4000.0, t: 0.0, action: 3 },
        Waypoint { x: 40000.0, y: 40000.0, z: 4000.0, t: 0.0, action: 3 },
    ];
    ap.player_mode(&mut ac, 2, 0);
    let mut closest = f64::MAX;
    let mut thr = false;
    for _ in 0..300 {
        thr |= fly_player(&mut ac, &mut ap, 1.0, 0.0).iter().any(|o| o.thr.is_some());
        let p = ac.state().position;
        closest = closest.min(p[0].hypot(p[1] - 40000.0));
    }
    println!("closest {closest:.0} m, {}", ap.stage());
    assert!(closest < 1852.0, "reached waypoint 0 ({closest:.0} m)");
    assert!(thr, "NAV holds the throttle");
    assert_eq!(ap.stage(), "nav (passed)");
}

/// Ramat David's runway 09/27: the painted "09" / "27" of the terrain imagery (docs/formats/ptt.md, terrain
/// (418606, 355638) / (421704, 355638), world = terrain × 1.2411389 − 166850) bound the runway's length.
const RD_RUNWAY_X: [f64; 2] = [352697.0, 356543.0];

#[test]
fn player_approach_mission_312() {
    // Landing 312 "Eagle Baby": the player starts at 2000 m heading 270° east of Ramat David; the route's
    // only waypoint "Approach" (action 7) makes the NAV autopilot GoHomeCL: over the runway to the waypoint,
    // then the left-hand circuit (the mission's markers sit on its corners), the final approach and the
    // roll-out, after which StopPlane posts the A key (autopilot off).
    let Some(inst) = install() else { return };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "David").unwrap().clone();
    let z = rd.lineup[2] as f64;
    let mut ac = jet(&inst, "F-16", Vec3::new(366755.0, 602361.0, 2000.0), 270.0, true);
    let mut c = ac.controls();
    c.throttle = 0.74;
    ac.set_controls(c);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases;
    ap.route = vec![Waypoint { x: 351083.0, y: 602383.0, z: 1500.0, t: 60.0, action: 7 }];
    ap.player_mode(&mut ac, 2, 0);
    // The markers of landing.mis: crosswind end ("Point 2"), downwind end ("Point 3"), base end ("Point 4").
    let markers = [(351083.0, 596983.0), (363683.0, 596983.0), (363683.0, 602382.0)];
    let mut closest = [f64::MAX; 3];
    let (mut gear, mut final_at, mut touchdown, mut ap_key) = (false, None, None, false);
    for t in 0..700 {
        for o in fly_player(&mut ac, &mut ap, 1.0, z as f32) {
            gear |= o.gear == Some(true);
            ap_key |= o.ap_key;
        }
        let st = ac.state();
        for (i, m) in markers.iter().enumerate() {
            closest[i] = closest[i].min((st.position[0] - m.0).hypot(st.position[1] - m.1));
        }
        if t % 30 == 0 {
            println!(
                "{t}: {} pos {:.0} {:.0} {:.0} v {:.0}",
                ap.stage(),
                st.position[0],
                st.position[1],
                st.position[2],
                st.speed
            );
        }
        if ap.stage() == "landing step 13" && final_at.is_none() {
            final_at = Some(st.position);
        }
        if touchdown.is_none() && st.on_ground {
            touchdown = Some(st.position);
        }
        assert!(st.crashed.is_none(), "crashed ({:?}) at {:?} in {}", st.crashed, st.position, ap.stage());
        if ap_key {
            break;
        }
    }
    println!("closest to the markers {closest:?}; final approach from {final_at:?}; touchdown {touchdown:?}");
    assert!(closest.iter().all(|d| *d < 2500.0), "flew the circuit over the markers ({closest:?})");
    assert!(gear, "gear lowered on the downwind");
    let p = final_at.expect("reached the final approach");
    // The turn onto final ends on the centreline, well out: the final approach starts beyond P4 (3708 m).
    assert!(
        (p[1] - rd.lineup[1] as f64).abs() < 30.0 && p[0] > rd.lineup[0] as f64 + 3708.0,
        "final from the extended centreline ({p:?})"
    );
    let p = touchdown.expect("touched down");
    assert!(
        (p[1] - rd.lineup[1] as f64).abs() < 30.0,
        "touchdown on the centreline ({:.0} m off)",
        p[1] - rd.lineup[1] as f64
    );
    assert!(p[0] > RD_RUNWAY_X[0] && p[0] < RD_RUNWAY_X[1], "touchdown on the runway (x {:.0})", p[0]);
    assert!(ap_key, "stopped: StopPlane posts the A key");
    assert!(!ap.landed, "no AI landed handler for the player");
}

/// Real data (the F-35I always flies it): the NAV landing lowers the gear below the lever's 300 kt limit, also from
/// a fast entry (550 kt; the Original F-16 reaches step 7 at ~320 kt from here, docs/autopilot.md §2.3).
#[test]
fn player_landing_real_data_gear_below_300_kt() {
    let Some(inst) = install() else { return };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let z = bases.iter().find(|b| b.name == "David").unwrap().lineup[2];
    let mut ac = jet(&inst, "F-35I", Vec3::new(366755.0, 602361.0, 2000.0), 270.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.bases = bases;
    ap.route = vec![Waypoint { x: 351083.0, y: 602383.0, z: 1500.0, t: 60.0, action: 7 }];
    ap.player_mode(&mut ac, 2, 0);
    let mut gear_kt = None;
    for _ in 0..700 {
        let outs = fly_player(&mut ac, &mut ap, 1.0, z);
        let st = ac.state();
        assert!(st.crashed.is_none(), "crashed ({:?}) in {}", st.crashed, ap.stage());
        if gear_kt.is_none() && outs.iter().any(|o| o.gear == Some(true)) {
            gear_kt = Some(st.speed * 1.943844);
        }
        if outs.iter().any(|o| o.ap_key) {
            break;
        }
    }
    let kt = gear_kt.expect("gear commanded");
    assert!(kt < 300.0, "gear commanded at {kt:.0} kt");
}

/// One leg of the 312 circuit as flown: the landing step, where it began (x, y, heading °) and the bank range
/// during it (°).
#[derive(Debug, Clone, Copy)]
struct Leg {
    step: usize,
    start: [f64; 2],
    hdg: f32,
    roll: [f32; 2],
}

/// The NAV autopilot on 312's landing waypoint from `pos` / `hdg`: the circuit's legs in order, the gear-down
/// point and the touchdown (None when it crashed or never stopped).
fn circuit_312(inst: &Path, pos: Vec3, hdg: f32) -> (Vec<Leg>, Option<[f64; 2]>, Option<[f64; 2]>) {
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let z = bases.iter().find(|b| b.name == "David").unwrap().lineup[2];
    let mut ac = jet(inst, "F-16", pos, hdg, true);
    let mut c = ac.controls();
    c.throttle = 0.74;
    ac.set_controls(c);
    let mut ap = Autopilot::new(Config::load(inst));
    ap.bases = bases;
    ap.route = vec![Waypoint { x: 351083.0, y: 602383.0, z: 1500.0, t: 60.0, action: 7 }];
    ap.player_mode(&mut ac, 2, 0);
    let (mut legs, mut gear, mut touch) = (Vec::<Leg>::new(), None, None);
    for _ in 0..(900.0 / DT) as usize {
        ac.ground_height = z;
        let o = ap.step(&mut ac, &|_: f64, _: f64| z);
        ac.step(DT);
        let st = ac.state();
        if st.crashed.is_some() {
            return (legs, gear, None);
        }
        if o.gear == Some(true) {
            gear = Some([st.position[0], st.position[1]]);
        }
        if touch.is_none() && st.on_ground {
            touch = Some([st.position[0], st.position[1]]);
        }
        if o.ap_key {
            return (legs, gear, touch);
        }
        let step = ap.stage().strip_prefix("landing step ").and_then(|s| s.parse::<usize>().ok());
        if let Some(step) = step {
            if legs.last().is_none_or(|l| l.step != step) {
                let hdg = st.heading.to_degrees().rem_euclid(360.0);
                legs.push(Leg { step, start: [st.position[0], st.position[1]], hdg, roll: [0.0; 2] });
            }
            let l = legs.last_mut().unwrap();
            let r = st.roll.to_degrees();
            l.roll = [l.roll[0].min(r), l.roll[1].max(r)];
        }
    }
    (legs, gear, None)
}

#[test]
fn player_circuit_312_from_engage_points() {
    // The GoHomeCL / LandingCL circuit (docs/autopilot.md §3) from the mission start and from engage points
    // around Ramat David (5 / 15 km, flying toward or away, low and high): every step in order, the left-hand
    // pattern south of runway 27 (crosswind to P1, downwind east, base north at P2's x, the turn onto final
    // ending on the centreline beyond P4), the gear on the downwind, the touchdown on the centreline.
    let Some(inst) = install() else { return };
    let (lx, ly) = (356483.0, 602383.0);
    let (p1, p2) = ([351083.0, 596821.0], [363899.0, 596821.0]);
    let starts = [
        ("312 start", [366755.0, 602361.0, 2000.0], 270.0),
        ("15 km west, flying away, low", [lx - 15000.0, ly, 563.0], 270.0),
        ("15 km east, toward, high", [lx + 15000.0, ly, 3063.0], 270.0),
        ("5 km north, flying away, low", [lx, ly + 5000.0, 563.0], 0.0),
        ("15 km south, toward, high", [lx, ly - 15000.0, 3063.0], 0.0),
        ("5 km south, flying away, high", [lx, ly - 5000.0, 3063.0], 180.0),
    ];
    for (name, pos, hdg) in starts {
        let (legs, gear, touch) = circuit_312(&inst, pos.into(), hdg);
        let at = |s: usize| {
            *legs.iter().find(|l| l.step == s).unwrap_or_else(|| panic!("{name}: step {s} missing ({legs:?})"))
        };
        println!("{name}:");
        for l in &legs {
            println!(
                "  step {:2} from ({:6.0}, {:6.0}) hdg {:3.0} bank {:4.0}..{:3.0}",
                l.step,
                l.start[0] - lx,
                l.start[1] - ly,
                l.hdg,
                l.roll[0],
                l.roll[1]
            );
        }
        let steps: Vec<usize> = legs.iter().map(|l| l.step).collect();
        assert_eq!(steps, (0..=14).collect::<Vec<_>>(), "{name}: every step in order");
        // CH1 ends on the bearing to P1 (no line: the shortest turn, ≤ 80°; done while still banked, so the roll-out
        // carries on a few degrees).
        let s1 = at(1);
        let brg = ((p1[0] - s1.start[0]).atan2(p1[1] - s1.start[1]) as f32).to_degrees();
        assert!(wrap_deg(brg - s1.hdg).abs() < 12.0, "{name}: crosswind to P1 ({brg:.0} vs {:.0})", s1.hdg);
        assert!(at(0).roll[0].abs().max(at(0).roll[1]) < 82.0, "{name}: CH1 within 80°");
        // CH2: a left turn onto the downwind, east, south of the runway.
        let (ch2, s5) = (at(4), at(5));
        assert!(ch2.roll[0] < -20.0 && ch2.roll[0] > -82.0, "{name}: CH2 turns left ({:?})", ch2.roll);
        assert!(
            wrap_deg(s5.hdg - 90.0).abs() < 10.0 && s5.start[1] < ly - 4500.0,
            "{name}: downwind east, south side ({s5:?})"
        );
        let g = gear.expect("gear down");
        assert!(g[1] < ly - 4500.0 && g[0] < p2[0], "{name}: gear and flaps on the downwind ({g:?})");
        assert!((at(8).start[0] - p2[0]).hypot(at(8).start[1] - p2[1]) < 1500.0, "{name}: KA2 ends at P2");
        // CH3: left onto the base, north, at P2's x; CH4: left onto final, on the centreline beyond P4.
        let (ch3, s9) = (at(8), at(9));
        assert!(
            ch3.roll[0] < -20.0 && ch3.roll[0] > -62.0 && ch3.roll[1] < 5.0,
            "{name}: CH3 turns left ≤ 60° ({:?})",
            ch3.roll
        );
        assert!(wrap_deg(s9.hdg).abs() < 10.0 && (s9.start[0] - p2[0]).abs() < 300.0, "{name}: base north ({s9:?})");
        let (ch4, s12) = (at(11), at(12));
        assert!(
            ch4.roll[0] < -20.0 && ch4.roll[0] > -62.0 && ch4.roll[1] < 5.0,
            "{name}: CH4 turns left ≤ 60° ({:?})",
            ch4.roll
        );
        assert!(
            wrap_deg(s12.hdg - 270.0).abs() < 3.0 && (s12.start[1] - ly).abs() < 30.0 && s12.start[0] > lx + 3708.0,
            "{name}: final from the centreline beyond P4 ({s12:?})"
        );
        assert!(at(12).roll[0] > -22.0, "{name}: CH5 within 20°");
        let t = touch.unwrap_or_else(|| panic!("{name}: no touchdown / stop"));
        assert!(
            (t[1] - ly).abs() < 30.0 && t[0] > RD_RUNWAY_X[0] && t[0] < RD_RUNWAY_X[1],
            "{name}: touchdown on the centreline ({t:?})"
        );
    }
}

#[test]
fn player_landing_312_flares_every_jet() {
    // 312's demonstration in each flyable jet, Easy landing off (the original's strictest limits: nose-down 5°).
    // Off the original (`player_flare`), StopPlane's flare (docs/autopilot.md §2.3) puts the wheels on the runway at a
    // small sink, nose up, and the jet stops on the runway. The original's level float stalled the jets onto it
    // instead (F-4: nose 13–25° down, the "landing" crash; F-15 and Lavi 5–6° down); all Original keeps that float.
    let Some(inst) = install() else { return };
    for name in ["F-16", "F-15", "F-4", "KFIR", "LAVI", "MIRAGE", "F-16I", "F-15I", "F-35I"] {
        let (vz, pitch, x, stop) = landing_312(&inst, jet_312(&inst, name, DataSet::Original), name, true);
        println!("{name}: touchdown sink {:.1} m/s, nose {pitch:.1}°, at x {x:.0}; stop {stop:?}", -vz);
        assert!(vz > -4.0 && pitch > 0.0, "{name}: a flared touchdown (sink {:.1} m/s, nose {pitch:.1}°)", -vz);
        assert!(x > RD_RUNWAY_X[0] && x < RD_RUNWAY_X[1], "{name}: touchdown on the runway (x {x:.0})");
        let stop = stop.unwrap_or_else(|| panic!("{name}: no stop"));
        assert!(stop > RD_RUNWAY_X[0], "{name}: stops on the runway (x {stop:.0})");
    }
    // All Original: the original's float, the jet stalling onto the runway well down it.
    let (vz, pitch, x, _) = landing_312(&inst, jet_312(&inst, "F-16", DataSet::Original), "F-16", false);
    println!("F-16, the original's float: touchdown sink {:.1} m/s, nose {pitch:.1}°, at x {x:.0}", -vz);
    assert!(vz < -8.0 && x < 356483.0 - 1000.0, "the original's float and stall ({:.1} m/s at x {x:.0})", -vz);
}

#[test]
fn player_landing_312_f4_real_better_physics_ends_every_leg() {
    // The F-4 on Real data with every Better physics switch, at 60 Hz: CH2 rolled out holding 0.4° of right bank
    // with |e| within its 0.5°, so the original's signed 0.2° roll test kept the leg on to P2; CH3 then began 8 km
    // late, crept up the base and passed P3, where |e| never came within tol again (before: still in landing step 8
    // after 900 s, no touchdown). Off the original the legs end rolled out within 1° or past their point, and LW2's
    // wait for 292 kt has the speed brake out (without it the jet reached the flare at 202 kt and bounced in: 8.2 m/s,
    // nose 4.5° down).
    let Some(inst) = install() else { return };
    let mut ac = jet_312(&inst, "F-4", DataSet::Real);
    ac.better = iaf_flight::aircraft::BetterPhysics::all();
    let (vz, pitch, x, stop) = landing_312(&inst, ac, "F-4", true);
    println!("F-4 Real, Better physics: touchdown sink {:.1} m/s, nose {pitch:.1}°, at x {x:.0}; stop {stop:?}", -vz);
    assert!(vz > -4.0 && pitch > 0.0, "a flared touchdown (sink {:.1} m/s, nose {pitch:.1}°)", -vz);
    assert!(x > RD_RUNWAY_X[0] && x < RD_RUNWAY_X[1], "touchdown on the runway (x {x:.0})");
    assert!(stop.is_some_and(|s| s > RD_RUNWAY_X[0]), "stops on the runway ({stop:?})");
}

#[test]
fn player_landing_312_heavy_jets_hold_the_glide_path() {
    // A heavy jet on final: FinalApproach's throttle cap (0.5, `5d4c50`) leaves it at its AoA limit below the 6° path,
    // and the original lands it short. In the game with everything Original: the Kurnass 2000 with 312's load
    // (31.4 t) in the water-flagged strip 0.85–1.9 km before the threshold (the "water" crash), the Mirage with its
    // load (17.5 t) at 90 kt on the rough ground before it. Off the original the player's jet below the path keeps
    // the speed law's full throttle and lands on the runway. (On this flat ground the F-4 needs 33 t to land short.)
    let Some(inst) = install() else { return };
    for (name, kg) in [("F-4", 33000.0), ("MIRAGE", 17499.0)] {
        let heavy = || {
            let mut ac = jet_312(&inst, name, DataSet::Original);
            let m = ac.state().mass_kg;
            ac.set_stores(kg - m, 0.0, 0.0);
            ac
        };
        let (vz, pitch, x, stop) = landing_312(&inst, heavy(), name, true);
        println!("{name} {kg} kg: touchdown sink {:.1} m/s, nose {pitch:.1}°, at x {x:.0}; stop {stop:?}", -vz);
        assert!(vz > -4.0 && pitch > 0.0, "{name}: a flared touchdown (sink {:.1} m/s, nose {pitch:.1}°)", -vz);
        assert!(x > RD_RUNWAY_X[0] && x < RD_RUNWAY_X[1], "{name}: touchdown on the runway (x {x:.0})");
        assert!(stop.is_some_and(|s| s > RD_RUNWAY_X[0]), "{name}: stops on the runway ({stop:?})");
        // All Original: the cap and the short landing stay.
        let (_, _, x, _) = landing_312(&inst, heavy(), name, false);
        println!("{name} {kg} kg, the original: touchdown at x {x:.0}");
        assert!(x > RD_RUNWAY_X[1] + 300.0, "{name}: the original lands short (x {x:.0})");
    }
}

#[test]
fn player_landing_312_heavy_kurnass_stays_down() {
    // The Kurnass 2000 on Real data with 312's load (31.4 t) and every Better physics switch, World scale Real (its
    // true-size gear clearance, 2.74 m, and the aligned final): it flies final at 195–200 kt, sinking 11 m/s on the 6°
    // path. FinalApproach ended about 12 m up, 2° below the flare's profile; the flare pulled late and hard, its sum
    // wound 1.7° up, and the jet touched still pulling: 4–16 m bounces off the first touch, down again at up to 10 m/s.
    // Now the flare starts at the profile's height for the sink, sums down only, keeps its sum on the wheels and flies
    // the ground law there (docs/autopilot.md §2.3); `landing_312` fails a bounce over 1 m.
    let Some(inst) = install() else { return };
    for dt in [1.0 / 20.0, DT, 1.0 / 120.0] {
        let mut ac = jet_312(&inst, "F-4", DataSet::Real);
        ac.better = iaf_flight::aircraft::BetterPhysics::all();
        let m = ac.state().mass_kg;
        ac.set_stores(31400.0 - m, 0.0, 0.0);
        let (vz, pitch, x, stop) = landing_312_at(&inst, ac, "F-4", true, true, dt);
        println!("{:.0} Hz: touchdown sink {:.1} m/s, nose {pitch:.1}°, at x {x:.0}; stop {stop:?}", 1.0 / dt, -vz);
        assert!(vz > -3.0 && pitch > 0.0, "a flared touchdown (sink {:.1} m/s, nose {pitch:.1}°)", -vz);
        assert!(x > RD_RUNWAY_X[0] && x < RD_RUNWAY_X[1], "touchdown on the runway (x {x:.0})");
        assert!(stop.is_some_and(|s| s > RD_RUNWAY_X[0]), "stops on the runway ({stop:?})");
    }
}

/// The player's jet at 312's start (2000 m, heading 270°, east of Ramat David), with its model's gear clearance at
/// true size (World scale Real's), as the game sets it.
fn jet_312(inst: &Path, name: &str, set: DataSet) -> Aircraft {
    let mut ac = jet_with(inst, name, set, Vec3::new(366755.0, 602361.0, 2000.0), 270.0, true);
    let c = true_clearance(inst, name);
    ac.gear_clearance = c;
    ac.true_clearance = Some(c);
    ac
}

/// The jet model's `height` helper (m below the origin) at true size: the converted 1998 models, the F-35I's own.
/// The Sufa's f16i.glb keeps the F-16's helper (1.69 m), the Ra'am's f15i.glb the F-15's.
fn true_clearance(inst: &Path, name: &str) -> f32 {
    let model = iaf_flight::data_set::find_type(name).expect("a flown type").model;
    let model = match model {
        "f16i" => "f16",
        "f15i" => "f15",
        m => m,
    };
    let dirs =
        [inst.join("../converted/planes"), PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../shared/extra/planes")];
    let path = dirs.iter().map(|d| d.join(model).join("aircraft.json")).find(|p| p.is_file()).expect("aircraft.json");
    let desc: serde_json::Value = serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap();
    -desc["height"].as_f64().expect("a height helper") as f32
}

/// 312's circuit for the player's jet `ac` (Easy landing off): the touchdown's vz, pitch (°) and x, and where the
/// autopilot key came (the stop). Panics on a crash, and with the flare on, on a float or a bounce: the wheels rising
/// more than 0.3 m in StopPlane, before or after the first touch.
fn landing_312(inst: &Path, ac: Aircraft, name: &str, flare: bool) -> (f32, f32, f64, Option<f64>) {
    landing_312_at(inst, ac, name, flare, false, DT)
}

/// [`landing_312`] with World scale Real's final (`align`) at the step `dt` (s).
fn landing_312_at(
    inst: &Path,
    mut ac: Aircraft,
    name: &str,
    flare: bool,
    align: bool,
    dt: f64,
) -> (f32, f32, f64, Option<f64>) {
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let z = bases.iter().find(|b| b.name == "David").unwrap().lineup[2];
    ac.easy_landing = false;
    let mut c = ac.controls();
    c.throttle = 0.74;
    ac.set_controls(c);
    let mut ap = Autopilot::new(Config::load(inst));
    ap.bases = bases;
    ap.player_flare = flare;
    ap.align_final = align;
    ap.route = vec![Waypoint { x: 351083.0, y: 602383.0, z: 1500.0, t: 60.0, action: 7 }];
    ap.player_mode(&mut ac, 2, 0);
    let mut touch = None;
    let mut low = f64::MAX;
    for _ in 0..(900.0 / dt) as usize {
        ac.ground_height = z;
        ac.ap_landing = ap.stage().starts_with("landing");
        let o = ap.step(&mut ac, &|_: f64, _: f64| z);
        let before = ac.state();
        ac.step(dt);
        let s = ac.state();
        assert!(s.crashed.is_none(), "{name}: crashed ({:?}) in {}", s.crashed, ap.stage());
        if touch.is_none() && s.on_ground {
            touch = Some((before.velocity[2], before.pitch.to_degrees(), s.position[0]));
        }
        if flare && ap.stage() == "landing step 14" {
            let h = s.position[2] - (z + ac.gear_clearance) as f64;
            low = low.min(h);
            assert!(
                h - low < 0.3,
                "{name}: the wheels rose {:.2} m in the flare (touched: {})",
                h - low,
                touch.is_some()
            );
        }
        if o.ap_key {
            let (vz, pitch, x) = touch.expect("touchdown");
            return (vz, pitch, x, Some(s.position[0]));
        }
    }
    let (vz, pitch, x) = touch.unwrap_or_else(|| panic!("{name}: no touchdown"));
    (vz, pitch, x, None)
}

fn leader_of(ac: &Aircraft) -> Leader {
    let s = ac.state();
    Leader {
        pos: s.position,
        vel: Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64),
        att: [s.pitch, s.roll, s.heading],
        active: true,
    }
}

#[test]
fn dogchase_gets_on_the_targets_tail() {
    let Some(inst) = install() else { return };
    // The target flies a route east, then turns north; the chaser starts 6 km south-west, heading north.
    let mut tgt = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 3000.0), 90.0, true);
    let mut ch = jet(&inst, "F-16", Vec3::new(-4000.0, -4500.0, 2500.0), 0.0, true);
    let cfg = Config::load(&inst);
    let mut tap = Autopilot::new(cfg);
    tap.route = vec![
        Waypoint { x: 20000.0, y: 0.0, z: 3000.0, t: 0.0, action: 3 },
        Waypoint { x: 20000.0, y: 60000.0, z: 3000.0, t: 0.0, action: 3 },
    ];
    tap.set_mode(&mut tgt, 7);
    let mut cap = Autopilot::new(cfg);
    cap.set_mode(&mut ch, 0x11);
    let g = |_: f64, _: f64| 0.0;
    let (mut min_d, mut nose_on) = (f64::MAX, 0.0);
    for i in 0..(180.0 / DT) as usize {
        cap.target = Some(leader_of(&tgt));
        tap.step(&mut tgt, &g);
        cap.step(&mut ch, &g);
        tgt.step(DT);
        ch.step(DT);
        let (t, c) = (tgt.state(), ch.state());
        let d = ((t.position[0] - c.position[0]).powi(2)
            + (t.position[1] - c.position[1]).powi(2)
            + (t.position[2] - c.position[2]).powi(2))
        .sqrt();
        if i as f64 * DT > 60.0 {
            min_d = min_d.min(d);
            if cap.nose_on {
                nose_on += DT;
            }
        }
        if i % 1200 == 0 {
            println!("t {:.0}: dist {d:.0} chaser {} v {:.0}", i as f64 * DT, cap.stage(), c.speed);
        }
        assert!(c.position[2] > 100.0, "the chaser stays airborne");
    }
    println!("closest {min_d:.0} m after 60 s, nose on {nose_on:.0} s");
    assert!(min_d < 1500.0, "the chaser closes on the target ({min_d:.0} m)");
    assert!(nose_on > 10.0, "the nose on the target for a while ({nose_on:.0} s)");
}

/// A ground target (a point that does not move).
fn ground_target(pos: Vec3) -> Leader {
    Leader { pos, vel: Vec3::ZERO, att: [0.0; 3], active: true }
}

/// Flies a bombing manoeuvre at a fixed ground target until the release; returns (release time, the vacuum impact's
/// miss at the release, the lowest height above the ground).
fn bomb_run(mode: u8, start: [f64; 3], seconds: f64) -> Option<(f64, f64, f64)> {
    let inst = install()?;
    let mut ac = jet(&inst, "F-16", start.into(), 0.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    let tgt = [0.0, 20000.0, 0.0];
    ap.target = Some(ground_target(tgt.into()));
    ap.set_mode(&mut ac, mode);
    let g = |_: f64, _: f64| 0.0;
    let mut low = f64::MAX;
    for i in 0..(seconds / DT) as usize {
        ac.ground_height = 0.0;
        let o = ap.step(&mut ac, &g);
        ac.step(DT);
        let s = ac.state();
        low = low.min(s.position[2]);
        assert!(s.position[2] > 30.0, "{mode:#x}: the jet stays clear of the ground ({:.0} m)", s.position[2]);
        if o.release {
            let (p, v) = (s.position, s.velocity);
            let t = (v[2] as f64 + ((v[2] as f64).powi(2) + 2.0 * 9.80665 * p[2]).sqrt()) / 9.80665;
            let miss = (p[0] + v[0] as f64 * t - tgt[0]).hypot(p[1] + v[1] as f64 * t - tgt[1]);
            println!("{mode:#x}: release at {:.1} s, {}, miss {miss:.0} m, alt {:.0}", i as f64 * DT, ap.stage(), p[2]);
            return Some((i as f64 * DT, miss, low));
        }
    }
    println!("{mode:#x}: no release, {}", ap.stage());
    None
}

#[test]
fn level_bomb_releases_over_the_target() {
    let Some(_) = install() else { return };
    let (_, miss, _) = bomb_run(0x16, [0.0, 0.0, 1500.0], 200.0).expect("a release");
    // The original releases once the vacuum impact is within 2·(z − T.z) of the target (generous by design).
    assert!(miss < 2.0 * 1510.0, "the release within 2·height of the target ({miss:.0} m)");
}

#[test]
fn dive_bomb_dives_and_releases() {
    let Some(_) = install() else { return };
    let (_, miss, _) = bomb_run(0x17, [0.0, 0.0, 3000.0], 300.0).expect("a release");
    assert!(miss < 600.0, "the release with the vacuum impact near the target ({miss:.0} m)");
}

/// An air manoeuvre against a target holding position (HoldPositionCL, 180 m/s: the manoeuvres fly at 231.75 m/s and
/// would not catch a cruising jet): the jet stays airborne and gets within `close` m.
fn air_fight(mode: u8, close: f64) {
    let Some(inst) = install() else { return };
    let mut tgt = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 3000.0), 90.0, true);
    let mut ch = jet(&inst, "F-16", Vec3::new(-6000.0, -9000.0, 2500.0), 0.0, true);
    let cfg = Config::load(&inst);
    let mut tap = Autopilot::new(cfg);
    tap.set_mode(&mut tgt, 10);
    let mut cap = Autopilot::new(cfg);
    cap.set_mode(&mut ch, mode);
    let g = |_: f64, _: f64| 0.0;
    let mut min_d = f64::MAX;
    for i in 0..(240.0 / DT) as usize {
        cap.target = Some(leader_of(&tgt));
        tap.step(&mut tgt, &g);
        cap.step(&mut ch, &g);
        tgt.step(DT);
        ch.step(DT);
        let (t, c) = (tgt.state(), ch.state());
        let d = ((t.position[0] - c.position[0]).powi(2)
            + (t.position[1] - c.position[1]).powi(2)
            + (t.position[2] - c.position[2]).powi(2))
        .sqrt();
        min_d = min_d.min(d);
        if i % 1800 == 0 {
            println!(
                "{mode:#x} t {:.0}: dist {d:.0} alt {:.0} v {:.0} {}",
                i as f64 * DT,
                c.position[2],
                c.speed,
                cap.stage()
            );
        }
        assert!(c.position[2] > 50.0 && c.position[2].is_finite(), "{mode:#x}: airborne ({:.0} m)", c.position[2]);
    }
    println!("{mode:#x}: closest {min_d:.0} m");
    assert!(min_d < close, "{mode:#x} closes on the target ({min_d:.0} m)");
}

#[test]
fn shandel_split_s_horizontal_himmelman_tail_clear_fly() {
    air_fight(0xd, 3000.0);
    air_fight(0xf, 3000.0);
    air_fight(0x10, 3000.0);
    air_fight(0xe, 3000.0);
    air_fight(0x14, 3000.0);
}

#[test]
fn popup_release_pops_up_and_releases() {
    let Some(_) = install() else { return };
    // Low and 25 km out: the run to Q 300 m above the terrain, the 7 g pull to 45°, the climb, the dive on U.
    let r = bomb_run(0x18, [0.0, -5000.0, 300.0], 300.0);
    assert!(r.is_some(), "a release");
}

#[test]
fn break90_breaks_climbs_and_turns_back() {
    let Some(inst) = install() else { return };
    let mut tgt = jet(&inst, "F-16", Vec3::new(0.0, 6000.0, 600.0), 180.0, true);
    let mut me = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 600.0), 0.0, true);
    let cfg = Config::load(&inst);
    let mut tap = Autopilot::new(cfg);
    tap.set_mode(&mut tgt, 10);
    let mut ap = Autopilot::new(cfg);
    ap.set_mode(&mut me, 0x13);
    let g = |_: f64, _: f64| 0.0;
    let mut stages = Vec::new();
    for _ in 0..(200.0 / DT) as usize {
        ap.target = Some(leader_of(&tgt));
        tap.step(&mut tgt, &g);
        ap.step(&mut me, &g);
        tgt.step(DT);
        me.step(DT);
        let st = ap.stage();
        if stages.last() != Some(&st) {
            println!("{st} alt {:.0}", me.state().position[2]);
            stages.push(st);
        }
        assert!(me.state().position[2] > 50.0, "airborne");
    }
    assert!(stages.iter().any(|s| s.ends_with("0x15")), "Break90 reaches its end state: {stages:?}");
}

#[test]
fn run_away_opens_the_distance() {
    let Some(inst) = install() else { return };
    let mut tgt = jet(&inst, "F-16", Vec3::new(0.0, 20000.0, 3000.0), 180.0, true);
    let mut me = jet(&inst, "F-16", Vec3::new(0.0, 0.0, 3000.0), 0.0, true);
    let cfg = Config::load(&inst);
    let mut tap = Autopilot::new(cfg);
    tap.set_mode(&mut tgt, 10);
    let mut ap = Autopilot::new(cfg);
    ap.set_mode(&mut me, 0x12);
    let g = |_: f64, _: f64| 0.0;
    let d0 = (tgt.state().position - me.state().position).length();
    for _ in 0..(90.0 / DT) as usize {
        ap.target = Some(leader_of(&tgt));
        tap.step(&mut tgt, &g);
        ap.step(&mut me, &g);
        tgt.step(DT);
        me.step(DT);
        assert!(me.state().position[2] > 50.0, "airborne");
    }
    let d1 = (tgt.state().position - me.state().position).length();
    println!("run away: {d0:.0} m -> {d1:.0} m ({})", ap.stage());
    assert!(d1 > d0, "the distance grows ({d0:.0} -> {d1:.0})");
}

#[test]
fn the_same_mode_with_a_new_argument_starts_again() {
    // 5c8a70: setMode is ignored only when the mode, the argument and the pose are all unchanged; a new target or
    // leader in the same mode starts the loop again (the statemachines audit, #30). The take-off loop in the air:
    // stage 2 flies to wp0, stage 3 once within its 500 m.
    let Some(inst) = install() else { return };
    let mut ac = jet(&inst, "MIG29", Vec3::new(0.0, 0.0, 3000.0), 0.0, true);
    let mut ap = Autopilot::new(Config::load(&inst));
    ap.route = vec![Waypoint { x: 0.0, y: 200.0, z: 3000.0, t: 0.0, action: 3 }];
    ap.set_mode(&mut ac, 9);
    fly(&mut ac, &mut ap, 1.0, 0.0);
    assert!(ap.stage().starts_with("take-off stage 3"), "{}", ap.stage());
    ap.set_mode(&mut ac, 9);
    assert!(ap.stage().starts_with("take-off stage 3"), "the same command: kept ({})", ap.stage());
    ap.start_mode(&mut ac, 9);
    assert!(ap.stage().starts_with("take-off stage 2"), "a new argument: started again ({})", ap.stage());
    // The host's setMode with its argument (ai_flights.gd `Pilot.set_mode`): the same unit kept, another restarts.
    fly(&mut ac, &mut ap, 1.0, 0.0);
    assert!(ap.stage().starts_with("take-off stage 3"), "{}", ap.stage());
    assert!(ap.set_mode_arg(&mut ac, 9, 5), "a new argument is taken");
    assert!(ap.stage().starts_with("take-off stage 2"), "a new argument: started again ({})", ap.stage());
    fly(&mut ac, &mut ap, 1.0, 0.0);
    let before = ap.stage();
    assert!(!ap.set_mode_arg(&mut ac, 9, 5), "the same argument is ignored");
    assert_eq!(ap.stage(), before, "the same argument: kept");
    assert!(ap.set_mode_arg(&mut ac, 7, 5) && ap.mode() == 7, "another mode starts its loop");
}

/// The hangars' table is the process's: the tests that take hangars take turns.
static HANGARS: std::sync::Mutex<()> = std::sync::Mutex::new(());

/// Modern IAF's own data (`iaf-sim fm`, `airbases`): the build machine has it without the original game's.
fn own() -> Option<PathBuf> {
    let p = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    p.join("iaf.ibx").is_file().then_some(p)
}

/// The floating origin's re-base (docs/rendering.md §11): a jet and its autopilot moved to a new origin `d` (m east,
/// north) at times `at` fly on exactly as their twin left where it was (Modern IAF's data at Ramon): along its route
/// (mode 7) or from the approach to the touchdown (mode 8); every kept point (the route, the bases, the landing's
/// pattern) moves with the jet.
fn twin_rebased(mode: u8, start: Vec3, heading: f32, airborne: bool, at: &[u32], seconds: u32) {
    let Some(inst) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "Ramon").unwrap().clone();
    let z = rd.lineup[2] as f64;
    let home = Waypoint { x: rd.lineup[0] as f64 - 15000.0, y: rd.lineup[1] as f64, z: 1500.0, t: 20.0, action: 7 };
    // One twin after the other: the bases' hangars are taken in a table of the process (reset_hangars).
    let run = |at: &[u32]| {
        autopilot::reset_hangars();
        let mut ac = jet(&inst, "F-16I", start, heading, airborne);
        let mut ap = Autopilot::new(Config::load(&inst));
        ap.bases = bases.clone();
        ap.route = vec![home];
        ap.set_mode(&mut ac, mode);
        // Multiples of the scene's step, toward the base: the f32 points shrink, so they move exactly.
        let d = [4096.0 * 85.0, 4096.0 * 147.0];
        let mut moved = [0.0; 2];
        for s in 0..seconds {
            if at.contains(&s) {
                ac.rebase_origin(d);
                ap.rebase_origin(d);
                moved = [moved[0] + d[0], moved[1] + d[1]];
            }
            fly(&mut ac, &mut ap, 1.0, z as f32);
        }
        let p = ac.state().position;
        (Vec3::new(p[0] + moved[0], p[1] + moved[1], p[2]), ap.stage(), ap.origin == moved)
    };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    let ((pa, sa, _), (pb, sb, origin)) = (run(&[]), run(at));
    let off = (pb - pa).length();
    println!("{sa} / {sb}: {:.0} {:.0} {:.0}, off {off:.4} m", pa[0], pa[1], pa[2]);
    assert_eq!(sa, sb, "the same stage");
    assert!(origin, "the origin moved by the shifts");
    // The twins fly the same: the kept points move exactly (multiples of the step), the landing's pattern is rounded
    // in world coordinates and ChangeHeading2PtAcu truncates its feet there. Only the f64 sums with the origin round
    // (~1e-10 m); a truncation in the scene frame parted them by a metre, a point left behind by kilometres (`d`).
    assert!(off < 1e-3, "the same place, {off:.4} m off");
}

#[test]
fn rebased_route_flies_on() {
    let Some(inst) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let p = Vec3::new(rd.lineup[0] as f64 - 60000.0, rd.lineup[1] as f64 - 30000.0, 3000.0);
    // Along the route home (mode 7), each leg.
    twin_rebased(7, p, 0.0, true, &[30, 120, 240], 360);
}

#[test]
fn rebased_landing_flies_on() {
    let Some(inst) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(inst.join("iaf.ibx")).unwrap());
    let rd = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let p = Vec3::new(rd.lineup[0] as f64 - 55000.0, rd.lineup[1] as f64 + 5000.0, 2000.0);
    // On the way and in the pattern, to the touchdown (the original model's ground roll and taxi steer by 32-bit
    // points: there the twins part by the rounding, centimetres a minute; the four-ship's test covers the ground).
    twin_rebased(8, p, 90.0, true, &[60, 200, 300], 400);
}
