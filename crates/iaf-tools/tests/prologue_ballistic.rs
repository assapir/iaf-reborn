//! The prologue's ballistic waves together against its batteries (modern-iaf/data/missions/great_drone_night.json;
//! modern-iaf/docs/campaign-plan.md §13.2): every missile drawn live is brought down by an interceptor of a battery,
//! none by the scripted last layer, and wave 3d keeps its beat (both Arrow 3s miss, David's Sling brings it down).
//! The batteries share the rounds, channels and launch spacing over the whole phase, as in the game (air_defence.gd).

use iaf_ai::ballistic::{self, Body, Phase};
use iaf_ai::site::{Kind, Site, Target};
use iaf_avionics::missile::{Aim, Chase, ChaseMotion, Kinematics, Launcher, Missile, PERIOD, Tuning};
use iaf_flight::Vec3;
use iaf_flight::airframe::Rcs;
use serde_json::Value;

/// air_defence.gd's TICK.
const TICK: f64 = 0.5;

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

struct Threat {
    id: String,
    wave: String,
    body: Body,
    launch: f64,
    started: bool,
    /// (site index, height above its aim) of the kill, or "last" by the last layer.
    end: Option<(Option<usize>, f64)>,
}

#[test]
fn every_ballistic_missile_drawn_meets_an_interceptor() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/missions/great_drone_night.json");
    let m: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    let c = iaf_tools::raid::compile(&m["raid"], "great_drone_night").unwrap();
    let plan = iaf_tools::raid::plan(&c);
    let home = plan.home;
    // The ground: Nevatim's height near the base, the coast's elsewhere (no terrain in a test).
    let ground = |x: f64, y: f64| {
        if Vec3::new(x, y, 0.0).distance(Vec3::new(home.x, home.y, 0.0)) < 40_000.0 { 450.0 } else { 50.0 }
    };
    let mut sites: Vec<Site> = c["batteries"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| {
            let (x, y) = (b["at"][0].as_f64().unwrap(), b["at"][1].as_f64().unwrap());
            let kind = Kind::from_name(b["kind"].as_str().unwrap()).unwrap();
            let mut s = Site::new(kind, Vec3::new(x, y, ground(x, y)), b["heading"].as_f64().unwrap(), &[]);
            s.defended = b["areas"]
                .as_array()
                .unwrap()
                .iter()
                .map(|a| {
                    let (ax, ay) = (a[0].as_f64().unwrap(), a[1].as_f64().unwrap());
                    (Vec3::new(ax, ay, ground(ax, ay)), a[2].as_f64().unwrap())
                })
                .collect();
            s
        })
        .collect();
    let mut threats = vec![];
    for w in plan.waves.iter().filter(|w| !w.allies) {
        let Some(spec) = ballistic::Spec::named(&w.unit) else { continue };
        for (i, a) in w.aims.iter().enumerate() {
            let aim = Vec3::new(a.x, a.y, ground(a.x, a.y));
            let mut body = Body::aimed(spec, aim, w.from_deg);
            let ahead = (body.flight - w.show_s).max(0.0);
            let mut t = 0.0;
            while t < ahead {
                body.step(PERIOD, &|_| None);
                t += PERIOD;
            }
            let launch = w.at_s + w.interval_s * i as f64;
            threats.push(Threat {
                id: format!("{}-{i}", w.id),
                wave: w.id.clone(),
                body,
                launch,
                started: false,
                end: None,
            });
        }
    }
    assert!(!threats.is_empty(), "the mission holds ballistic waves");
    let rcs = Rcs { front_m2: 0.1, side_m2: 0.1, rear_m2: 0.1, bays_open_m2: 0.0, store_m2: 0.0 };
    // (site, target index, missile, closest pass)
    let mut flying: Vec<(usize, usize, Missile, f64)> = vec![];
    let mut launched: Vec<(usize, String)> = vec![];
    let t0 = threats.iter().map(|t| t.launch).fold(f64::MAX, f64::min);
    let (mut t, mut tick) = (t0, t0);
    // The most in the sky at once: (ballistic missiles + interceptors, of which interceptors, when).
    let mut peak = (0, 0, 0.0);
    while threats.iter().any(|th| th.end.is_none()) && t < t0 + 3600.0 {
        for th in threats.iter_mut().filter(|th| th.end.is_none()) {
            if t >= th.launch {
                if th.started {
                    th.body.step(PERIOD, &|_| None);
                }
                th.started = true;
                let above = th.body.pos.z - th.body.aim.z;
                if th.body.phase != Phase::Flight || above < plan.last_layer_alt_m {
                    th.end = Some((None, above));
                }
            }
        }
        if t >= tick {
            tick = t + TICK;
            for (si, s) in sites.iter_mut().enumerate() {
                let m = s.spec().missile.unwrap();
                let targets: Vec<Target> = threats
                    .iter()
                    .enumerate()
                    .filter(|(_, th)| th.started && th.end.is_none())
                    .map(|(k, th)| Target {
                        id: th.id.clone(),
                        pos: th.body.pos,
                        vel: th.body.vel,
                        nose: th.body.vel.try_normalize().unwrap_or(Vec3::NORTH),
                        rcs,
                        bays_open: false,
                        stores: 0,
                        cued: false,
                        dlz: m.range,
                        in_air: flying.iter().filter(|f| f.1 == k).count() as u32,
                        jam: 0.0,
                        ab: false,
                        aim: Some(th.body.aim),
                    })
                    .collect();
                let alive = vec![true; s.spec().parts.len()];
                let out = s.tick(t, &alive, &targets, &|_| None);
                for (part, id) in out.launches {
                    let k = threats.iter().position(|th| th.id == id).unwrap();
                    let at = s.part_pos(part, &|_| None).raised(5.0);
                    let up = Launcher { pos: at, vel: Vec3::ZERO, fwd: Vec3::UP, up: Vec3::NORTH };
                    let mi = Missile::launch(motion(s), Tuning::default(), t, at, &up, Aim::Unit(id.clone()), 1.0);
                    println!("  launch {:?} at {t:.0} s on {id}, {:.1} km up", s.kind, threats[k].body.pos.z / 1e3);
                    flying.push((si, k, mi, f64::MAX));
                    launched.push((si, id));
                }
            }
        }
        flying.retain_mut(|(si, k, mi, miss)| {
            let th = &mut threats[*k];
            if th.end.is_some() {
                return false;
            }
            if t + 1e-9 < mi.next_update() {
                return true;
            }
            let (pos, vel) = (th.body.pos, th.body.vel);
            let ended = mi.update(t, Kinematics { pos, vel }, t, &|_| None);
            let next = mi.next_update();
            for s in 0..=20 {
                let tt = t + (next - t) * f64::from(s) / 20.0;
                *miss = miss.min(mi.position(tt).distance(pos + vel * (tt - t)));
            }
            if ended {
                let (mp, mv) = (mi.position(t), mi.velocity(t));
                println!(
                    "  miss {:?} on {} at {t:.0} s: {miss:.0} m, the threat {:.1} km up; it at {:.1} km up, {:.0} m/s, {:.0} km off",
                    sites[*si].kind,
                    th.id,
                    pos.z / 1e3,
                    mp.z / 1e3,
                    mv.length(),
                    mp.distance(pos) / 1e3
                );
            }
            if ended && *miss <= sites[*si].spec().missile.unwrap().blast() {
                th.end = Some((Some(*si), pos.z - th.body.aim.z));
            }
            !ended
        });
        let up = threats.iter().filter(|th| th.started && th.end.is_none()).count() + flying.len();
        if up > peak.0 {
            peak = (up, flying.len(), t);
        }
        t += PERIOD;
    }
    // The tally by wave and layer.
    let names: Vec<String> = sites.iter().map(|s| format!("{:?}", s.kind)).collect();
    let mut last = vec![];
    for w in plan.waves.iter().filter(|w| !w.aims.is_empty() && !w.allies) {
        let of: Vec<&Threat> = threats.iter().filter(|th| th.wave == w.id).collect();
        let mut by: Vec<(String, usize)> = vec![];
        for th in &of {
            let who = match th.end {
                Some((Some(s), _)) => names[s].clone(),
                _ => "last layer".to_string(),
            };
            match by.iter_mut().find(|b| b.0 == who) {
                Some(b) => b.1 += 1,
                None => by.push((who, 1)),
            }
        }
        println!("wave {}: {} drawn, down by {by:?}", w.id, of.len());
        last.extend(of.iter().filter(|th| !matches!(th.end, Some((Some(_), _)))).map(|th| th.id.clone()));
    }
    for (si, s) in sites.iter().enumerate() {
        let n = launched.iter().filter(|l| l.0 == si).count();
        println!("{} {si}: {n} launched, rounds left {:?}", names[si], s.rounds);
    }
    let lowest = threats.iter().filter_map(|th| th.end.and_then(|e| e.0.map(|_| e.1))).fold(f64::MAX, f64::min);
    println!("most in the sky at once: {} ({} interceptors) at {:.0} s", peak.0, peak.1, peak.2);
    println!("the lowest kill {lowest:.0} m above its aim");
    // Wave 3d: two Arrow 3s, then David's Sling (crates/iaf-ai/tests/batteries.rs holds it alone).
    let on = |id: &str| launched.iter().filter(|l| l.1 == id).map(|l| sites[l.0].kind).collect::<Vec<_>>();
    let d = threats.iter().find(|th| th.wave == "3d").expect("wave 3d");
    let at = on(&d.id);
    println!("3d: launched {at:?}, end {:?}", d.end);
    let sling: Vec<&String> = launched.iter().filter(|l| sites[l.0].kind == Kind::DavidsSling).map(|l| &l.1).collect();
    println!("David's Sling at {sling:?}");
    assert!(last.is_empty(), "brought down by the last layer, with no interceptor: {last:?}");
    assert_eq!(at.iter().filter(|k| **k == Kind::Arrow3).count(), 2, "two Arrow 3s at 3d: {at:?}");
    assert!(!at.contains(&Kind::Arrow2), "{at:?}");
    assert!(matches!(d.end, Some((Some(s), _)) if sites[s].kind == Kind::DavidsSling), "{:?}", d.end);
}
