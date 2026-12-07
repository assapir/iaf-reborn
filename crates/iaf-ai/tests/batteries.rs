//! Israel's batteries against the prologue's threats (docs/ai.md §27; modern-iaf/docs/campaign-plan.md §16.4): each
//! layer's sites track a threat aimed into their defended area, launch vertically and fly the physical missile at it;
//! the closest pass inside the interceptor's blast reach kills it. The miss distances at these closing speeds (the
//! plan's open item on the 0.1 s step and the Mach 4 drag table) are printed and held.

use iaf_ai::ballistic::{self, Body, Phase as BodyPhase};
use iaf_ai::drone::{Phase as DronePhase, SHAHED_136, Salvo};
use iaf_ai::site::{Kind, Site, Target};
use iaf_avionics::missile::{Aim, Chase, ChaseMotion, Kinematics, Launcher, Missile, PERIOD, Tuning};
use iaf_flight::Vec3;
use iaf_flight::airframe::Rcs;

/// Nevatim, as the aim point; the batteries' places relative to it are ours (inferred: campaign-plan.md §15.1).
const NEVATIM: Vec3 = Vec3::new(0.0, 0.0, 400.0);

fn motion(site: &Site) -> ChaseMotion {
    let p = site.spec().missile.expect("a missile site").phys;
    ChaseMotion {
        accel: 0.0,
        beta: 0.0,
        spiral: 0.0,
        t_co: 0.5,
        burn: p.burn,
        chase: Chase::Proportional,
        high_angle_turn: false,
        release_time: 0.0,
        release_accel: 0.0,
        real: true,
        off_boresight: false,
        phys: Some(p),
    }
}

/// A threat (its state every `PERIOD` from `next`, None once it has landed) flown against `sites` until it lands or
/// is killed: the killing layer (its site's index) and the kill's height; each interceptor's miss is printed and its
/// site's index pushed on `launched`.
fn engage(
    sites: &mut [Site],
    next: &mut dyn FnMut() -> Option<(Vec3, Vec3)>,
    aim: Vec3,
    sigma: f64,
    launched: &mut Vec<usize>,
) -> Option<(usize, f64)> {
    let mut flying: Vec<(usize, Missile, f64)> = Vec::new();
    let (mut t, mut tick) = (0.0, 0.0);
    let alive = [true; 4];
    let rcs = Rcs { front_m2: sigma, side_m2: sigma, rear_m2: sigma, bays_open_m2: 0.0, store_m2: 0.0 };
    loop {
        let (pos, vel) = next()?;
        let here = Kinematics { pos, vel };
        if t >= tick {
            tick = t + 0.5;
            for (i, s) in sites.iter_mut().enumerate() {
                let m = s.spec().missile.unwrap();
                let target = Target {
                    id: "x".into(),
                    pos,
                    vel,
                    nose: vel.try_normalize().unwrap_or(Vec3::NORTH),
                    rcs,
                    bays_open: false,
                    stores: 0,
                    cued: false,
                    dlz: m.range,
                    in_air: flying.len() as u32,
                    jam: 0.0,
                    ab: false,
                    aim: Some(aim),
                };
                let out = s.tick(t, &alive[..s.spec().parts.len()], &[target], &|_| None);
                for (part, _) in out.launches {
                    let at = s.part_pos(part, &|_| None).raised(5.0);
                    let up = Launcher { pos: at, vel: Vec3::ZERO, fwd: Vec3::UP, up: Vec3::NORTH };
                    let mi = Missile::launch(motion(s), Tuning::default(), t, at, &up, Aim::Unit("x".into()), 1.0);
                    println!("  {:?} launches at {t:.1} s, the threat {:.1} km up", s.kind, pos.z / 1e3);
                    flying.push((i, mi, f64::MAX));
                    launched.push(i);
                }
            }
        }
        let mut killed = None;
        flying.retain_mut(|(i, mi, miss)| {
            if t + 1e-9 < mi.next_update() {
                return true;
            }
            let ended = mi.update(t, here, t, &|_| None);
            // The closest pass over the step to the next update (the threat carried on at its velocity).
            let next = mi.next_update();
            for k in 0..=20 {
                let tt = t + (next - t) * f64::from(k) / 20.0;
                *miss = miss.min(mi.position(tt).distance(pos + vel * (tt - t)));
            }
            if ended {
                let reach = sites[*i].spec().missile.unwrap().blast();
                println!(
                    "  {:?}: miss {:.1} m (reach {:.1} m), threat at {:.1} km",
                    sites[*i].kind,
                    miss,
                    reach,
                    pos.z / 1e3
                );
                if *miss <= reach && killed.is_none() {
                    killed = Some((*i, pos.z));
                }
            }
            !ended
        });
        if killed.is_some() {
            return killed;
        }
        t += PERIOD;
    }
}

fn layers() -> Vec<Site> {
    // Arrow 2 and 3 near the coast 110 km north-west, David's Sling 30 km north, Iron Dome at the base (inferred).
    let mut sites = vec![
        Site::new(Kind::Arrow3, Vec3::new(-60_000.0, 90_000.0, 50.0), 90.0, &[]),
        Site::new(Kind::Arrow2, Vec3::new(-58_000.0, 92_000.0, 50.0), 90.0, &[]),
        Site::new(Kind::DavidsSling, Vec3::new(0.0, 30_000.0, 500.0), 90.0, &[]),
        Site::new(Kind::IronDome, Vec3::new(3_000.0, 3_000.0, 400.0), 90.0, &[]),
    ];
    for s in &mut sites {
        s.defended = vec![(NEVATIM, 30_000.0)];
    }
    sites
}

#[test]
fn every_ballistic_missile_is_intercepted_by_a_layer() {
    for spec in [&ballistic::EMAD, &ballistic::KHEIBAR_SHEKAN] {
        let mut body = Body::aimed(spec, NEVATIM, 80.0);
        println!("arc top {:.0} km, {:.0} s to land", body.pos.z / 1e3, body.flight);
        let mut sites = layers();
        let mut next = || {
            body.step(PERIOD, &|_| None);
            (body.phase == BodyPhase::Flight).then_some((body.pos, body.vel))
        };
        let kill = engage(&mut sites, &mut next, NEVATIM, 0.1, &mut vec![]);
        println!("{} m/s: {kill:?}", spec.entry_speed);
        let (layer, z) = kill.expect("intercepted before it lands");
        assert!(layer <= 2, "an Arrow or David's Sling takes it");
        assert!(z > 5_000.0, "high above the ground: {z:.0} m");
    }
}

#[test]
fn a_ballistic_missile_aimed_outside_the_defended_areas_is_let_fall() {
    let mut body = Body::aimed(&ballistic::EMAD, Vec3::new(80_000.0, -60_000.0, 300.0), 80.0);
    let aim = body.aim;
    let mut sites = layers();
    let mut next = || {
        body.step(PERIOD, &|_| None);
        (body.phase == BodyPhase::Flight).then_some((body.pos, body.vel))
    };
    assert_eq!(engage(&mut sites, &mut next, aim, 0.1, &mut vec![]), None);
}

#[test]
fn iron_dome_takes_a_drone_over_its_base() {
    // A Shahed-136 from 40 km east at 500 m above the ground, diving on Nevatim.
    let route = [Vec3::new(40_000.0, 2_000.0, 400.0), NEVATIM];
    let mut salvo = Salvo::new(&SHAHED_136, &route, 1, 500.0, 0.0).unwrap();
    let mut sites = layers();
    let mut next = || {
        salvo.step(PERIOD, &|_| Some(400.0));
        let d = salvo.drones[0];
        matches!(d.phase, DronePhase::Cruise | DronePhase::Dive).then_some((d.pos, d.vel))
    };
    let (layer, _) = engage(&mut sites, &mut next, NEVATIM, 0.01, &mut vec![]).expect("intercepted");
    assert!(layer >= 2, "David's Sling or Iron Dome takes a drone: {layer}");
}

/// Wave 3d's `show_s` (great_drone_night.json).
const SHOW_3D: f64 = 75.0;

/// The prologue's batteries (modern-iaf/data/missions/great_drone_night.json; campaign-plan.md §13.3): their places
/// and areas in metres from Nevatim (lat / lon to x east, y north), in `layers()`'s order.
fn prologue_sites() -> Vec<Site> {
    let place = |kind, x, y, r| {
        let mut s = Site::new(kind, Vec3::new(x, y, 50.0), 90.0, &[]);
        s.defended = vec![(NEVATIM, r)];
        s
    };
    vec![
        place(Kind::Arrow3, -29_700.0, 79_000.0, 15_000.0),
        place(Kind::Arrow2, -27_800.0, 74_600.0, 8_000.0),
        place(Kind::DavidsSling, 1_700.0, 10_200.0, 15_000.0),
        place(Kind::IronDome, 1_700.0, 2_400.0, 10_000.0),
    ]
}

/// A ballistic missile aimed at `aim` from the east (the waves' `from_deg` 80), shown its last `show_s` (raid.gd:
/// placed `flight - show_s` along its arc).
fn shown(spec: &'static ballistic::Spec, aim: Vec3, show_s: f64) -> Body {
    let mut body = Body::aimed(spec, aim, 80.0);
    let mut t = 0.0;
    while t < body.flight - show_s {
        body.step(PERIOD, &|_| None);
        t += PERIOD;
    }
    body
}

#[test]
fn davids_sling_takes_the_kheibar_shekan_arrow_3_tracked_late() {
    // The prologue's wave 3d: the Kheibar Shekan is aimed 11 km east of the base: inside Arrow 3's and David's Sling's
    // areas, outside Arrow 2's and Iron Dome's. It shows only its last `show_s` (Arrow 3 tracks it late, near its
    // 100 km floor): both Arrow 3s miss, then David's Sling brings it down.
    let aim = Vec3::new(11_000.0, 0.0, 450.0);
    let mut ok = vec![];
    for show_s in (66..=96).step_by(3).map(f64::from) {
        let mut sites = prologue_sites();
        let mut body = shown(&ballistic::KHEIBAR_SHEKAN, aim, show_s);
        println!("show_s {show_s}: shown at {:.0} km", body.pos.z / 1e3);
        let mut next = || {
            body.step(PERIOD, &|_| None);
            (body.phase == BodyPhase::Flight).then_some((body.pos, body.vel))
        };
        let mut launched = vec![];
        let kill = engage(&mut sites, &mut next, aim, 0.1, &mut launched);
        println!("  {kill:?}, launched {launched:?}");
        let arrow3 = launched.iter().filter(|&&i| i == 0).count();
        if arrow3 == 2 && !launched.contains(&1) && kill.is_some_and(|(layer, z)| layer == 2 && z > 3_000.0) {
            ok.push(show_s);
        }
    }
    println!("the beat holds for show_s {ok:?}");
    // Two Arrow 3s fired and missed, Arrow 2 left it, David's Sling brought it down above the last layer's height:
    // for the mission's show_s and the steps either side (frame timing in the game).
    for s in [SHOW_3D - 3.0, SHOW_3D, SHOW_3D + 3.0] {
        assert!(ok.contains(&s), "the beat at show_s {s}: {ok:?}");
    }
}

#[test]
fn an_arrow_takes_the_ghadr() {
    // The prologue's wave 3b (show_s 240): each Ghadr, aimed at Nevatim and the three points about it, is brought down
    // by an Arrow (campaign-plan.md §13.2: Arrow handles the ballistic missiles), not by David's Sling, whose launch
    // gate reaches 55 km high. The wave's `layer` (arrow2) is only its last layer.
    for aim in [(0.0, 0.0), (-580.0, 410.0), (650.0, -480.0), (750.0, 750.0)] {
        let aim = Vec3::new(aim.0, aim.1, 450.0);
        let mut sites = prologue_sites();
        let mut body = shown(&ballistic::GHADR, aim, 240.0);
        let mut next = || {
            body.step(PERIOD, &|_| None);
            (body.phase == BodyPhase::Flight).then_some((body.pos, body.vel))
        };
        let mut launched = vec![];
        let kill = engage(&mut sites, &mut next, aim, 0.1, &mut launched);
        println!("aim {aim:?}: {kill:?}, launched {launched:?}");
        assert!(kill.is_some_and(|(layer, _)| layer <= 1), "an Arrow takes it: {kill:?}, launched {launched:?}");
        assert!(!launched.contains(&2), "David's Sling is not fired: {launched:?}");
    }
}
