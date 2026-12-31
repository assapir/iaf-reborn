//! The AI jets' air-to-ground attack (docs/ai.md §8.10; modern-iaf/docs/ai-plan.md F15, K15) on the 6-DoF: the player's
//! four-ship of Sufas (#1 scripted, flying straight) on the lead's "attack my target", and a MiG-29A pair on its AI
//! lead's own order. Each jet's run by its weapon (a 30° dive for bombs, a level run for a guided bomb), the release (the host's AI ripple: here the steered fall of `iaf_avionics::bombs::Bomb`, as combat.gd's AI
//! stores fall, aimed at the target), the egress, the calls (in, release, alpha, done) and the rejoin. Skips with a
//! message when `assets/converted/own` is not built.

use std::path::{Path, PathBuf};

use iaf_ai::strike::{DIVE_IN_AGL, STAGGER_S};
use iaf_ai::{Bogey, Call, Flight, Skill, Threat, apply};
use iaf_avionics::bombs::Bomb;
use iaf_avionics::gps::Kit;
use iaf_flight::autopilot::{Autopilot, Config, MODE_BFM, MODE_STEER, Steer, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;
/// combat.gd's AI stores: the steered fall's along-track clamp (m/s², player_weapons.gd BOMB_CLAMP_PARAM).
const CLAMP: f64 = 15.0;
/// The MK-82's blast radius (its record's blast_m, m).
const BLAST_M: f64 = 50.0;

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    (dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file()).then_some(dir)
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
    let mut fm = Fm::start(ty, prm, env, st);
    if let Fm::SixDof(s) = &mut fm {
        s.set_ground_height(0.0);
    }
    (fm, Autopilot::new(Config::load(dir)))
}

/// Where the store released at `p` with velocity `v`, aimed at `aim`, meets the ground (z 0).
fn impact(p: Vec3, v: Vec3, aim: Vec3) -> Vec3 {
    let b = Bomb::launch(0.0, p, v, aim, CLAMP, Vec3::ZERO);
    let mut t = 0.0;
    while b.position(t)[2] > 0.0 && t < 120.0 {
        t += 0.01;
    }
    b.position(t)
}

/// A flight of AI jets (#1 scripted when `player`) attacking a ground target at the origin's north.
struct Strike {
    jets: Vec<(Fm, Autopilot)>,
    flight: Flight,
    player: bool,
    target: Option<Vec3>,
    /// Each jet's release: (time, miss m, height m), the least height in its egress, its stages in order.
    releases: Vec<Option<(f64, f64, f64)>>,
    low: Vec<f64>,
    modes: Vec<Vec<u8>>,
    calls: Vec<(f64, Call)>,
    t: f64,
    sep: f64,
}

impl Strike {
    fn new(dir: &Path, ty: &str, n: usize, player: bool, alt: f64) -> Strike {
        let mut flight = Flight::default();
        let mut jets = Vec::new();
        for i in 0..n {
            let s = if i == 0 { [0.0; 3] } else { iaf_ai::SHAPES[0].1[i - 1] };
            let (mut fm, mut ap) = start(dir, ty, Vec3::new(s[1] as f64, s[0] as f64, alt), 230.0);
            flight.add(i as u8 + 1, !(player && i == 0), &fm, &mut ap);
            if player && i == 0 {
                let p = fm.state().position;
                // The lead orbits a point 15 km on (the steer loop's turns round its point).
                let to = p + Vec3::NORTH * 15_000.0;
                ap.steer = Some(Steer { to, g: 2.0, speed: 230.0, thr_max: 1.0, fighter: false });
                ap.set_mode(&mut fm, MODE_STEER);
            }
            jets.push((fm, ap));
        }
        Strike {
            jets,
            flight,
            player,
            target: None,
            releases: vec![None; n],
            low: vec![f64::MAX; n],
            modes: vec![Vec::new(); n],
            calls: Vec::new(),
            t: 0.0,
            sep: f64::MAX,
        }
    }

    fn frame(&mut self) {
        for (i, (fm, ap)) in self.jets.iter().enumerate() {
            self.flight.sense(i as u8 + 1, true, fm, ap);
        }
        self.flight.ground_target(self.target.map(|pos| Bogey { pos, vel: Vec3::ZERO }));
        for c in self.flight.step(self.t) {
            self.calls.push((self.t, c));
        }
        let first = usize::from(self.player);
        for i in first..self.jets.len() {
            let order = self.flight.members[i].order;
            let (fm, ap) = &mut self.jets[i];
            if order.release && self.releases[i].is_none() {
                // The host's AI ripple: the store aimed at the target, its weapons spent.
                let s = fm.state();
                let v = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
                let aim = self.target.unwrap_or(Vec3::ZERO);
                let hit = impact(s.position, v, aim);
                self.releases[i] = Some((self.t, (hit - aim).length(), s.position[2]));
                self.flight.released(self.t, i as u8 + 1);
                self.flight.ground_weapon(i as u8 + 1, None);
                self.flight.ground_kit(i as u8 + 1, None);
            }
            apply(&order, ap, fm);
        }
        for i in 0..self.jets.len() {
            let (fm, ap) = &mut self.jets[i];
            ap.step(fm, &|_, _| 0.0);
            fm.step(DT);
            let s = fm.state();
            assert!(s.crashed.is_none(), "#{} crashed at {:.1} s: {:?}", i + 1, self.t, s.crashed);
            self.low[i] = self.low[i].min(s.position[2]);
            if self.modes[i].last() != Some(&ap.mode()) {
                self.modes[i].push(ap.mode());
            }
        }
        for i in 0..self.jets.len() {
            for j in i + 1..self.jets.len() {
                let d = self.jets[i].0.state().position.distance(self.jets[j].0.state().position);
                self.sep = self.sep.min(d);
            }
        }
        self.t += DT;
    }

    fn until(&mut self, limit: f64, done: &dyn Fn(&Strike) -> bool) -> Option<f64> {
        let t0 = self.t;
        while self.t - t0 < limit {
            self.frame();
            if done(self) {
                return Some(self.t - t0);
            }
        }
        None
    }

    fn said(&self, from: u8, id: &str) -> Option<f64> {
        self.calls.iter().find(|(_, c)| c.from == from && c.id == id).map(|(t, _)| *t)
    }
}

#[test]
fn four_ship_attacks_my_target() {
    // "Attack my target" to the flight on a ground target 30 km ahead: #2 and #3 with bombs dive, #4 with a guided bomb
    // runs level, one after the other 20 s apart, each calling "in", "release" at its release and
    // "done" once 8 km clear; the steered store lands within the blast radius; all rejoin ("in position").
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "F-16I", 4, true, 4000.0);
    for (n, guided) in [(2, Some(false)), (3, Some(false)), (4, Some(true))] {
        w.flight.ground_weapon(n, guided);
    }
    w.until(2.0, &|_| false);
    let at = Vec3::new(0.0, 30_000.0, 0.0);
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 0, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    let done = w.until(900.0, &|w| [2, 3, 4].iter().all(|&n| w.said(n, "done").is_some()));
    for n in 2..=4u8 {
        let i = n as usize - 1;
        println!(
            "#{n}: in {:?} release call {:?} done {:?} release {:?} low {:.0} m modes {:x?}",
            w.said(n, "in"),
            w.said(n, "release"),
            w.said(n, "done"),
            w.releases[i],
            w.low[i],
            w.modes[i]
        );
    }
    println!("calls {:?}", w.calls.iter().map(|(t, c)| format!("{t:.0} {} {}", c.from, c.id)).collect::<Vec<_>>());
    assert!(done.is_some(), "every jet done");
    assert!([2, 3, 4].iter().all(|&n| w.said(n, "ack").is_some()));
    let ins: Vec<f64> = (2..=4).map(|n| w.said(n, "in").unwrap()).collect();
    assert!(ins[1] - ins[0] >= STAGGER_S - 0.6 && ins[2] - ins[1] >= STAGGER_S - 0.6, "a trail of runs: {ins:?}");
    for n in 2..=4u8 {
        let i = n as usize - 1;
        let (tr, miss, _) = w.releases[i].expect("released");
        let rel = w.said(n, "release").unwrap();
        assert!(rel >= tr && rel > w.said(n, "in").unwrap() && w.said(n, "done").unwrap() > rel);
        assert!(miss < BLAST_M, "#{n}'s store {miss:.0} m off");
        assert!(w.low[i] > 300.0, "#{n} at {:.0} m", w.low[i]);
        // The dives on the BFM loop, released below the run-in's 2,500 m; the level run on the steer loop at its height.
        let (_, _, h) = w.releases[i].unwrap();
        assert!(n == 4 || w.modes[i].contains(&MODE_BFM), "#{n}: {:x?}", w.modes[i]);
        assert!(if n == 4 { h > 3900.0 } else { h < DIVE_IN_AGL }, "#{n} released at {h:.0} m");
        assert_eq!(w.flight.member(n).unwrap().strike.phase, iaf_ai::strike::Phase::None);
    }
    // While #2 ran, #3 and #4 kept their slots on the lead (the player: no Hold).
    assert!(!w.modes[2].contains(&10) && !w.modes[3].contains(&10), "{:x?} {:x?}", w.modes[2], w.modes[3]);
    let t0 = w.t;
    let back = w.until(600.0, &|w| {
        [2, 3, 4].iter().all(|&n| w.calls.iter().any(|(t, c)| c.from == n && c.id == "in_position" && *t >= t0 - 60.0))
    });
    println!("rejoined after {back:?} s; least separation {:.0} m", w.sep);
    assert!(back.is_some(), "all back in position");
    assert!(w.sep > 30.0, "our jets kept apart: {:.1} m", w.sep);
}

#[test]
fn mig29_pair_strikes_on_its_leads_order() {
    // An enemy pair on station with bombs: its lead's own order on a ground target 25 km ahead; the lead runs first, the
    // wingman holds where it is (mode 10) while the lead runs, then its own run; both release on the target and go back
    // to the station's CAP.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "MiG-29A", 2, false, 5000.0);
    w.flight.enemy(Skill::MEDIUM, Vec3::new(0.0, 0.0, 5000.0));
    for n in [1, 2] {
        w.flight.ground_weapon(n, Some(false));
    }
    w.until(2.0, &|_| false);
    let at = Vec3::new(0.0, 25_000.0, 0.0);
    w.target = Some(at);
    assert!(w.flight.strike(w.t, Bogey { pos: at, vel: Vec3::ZERO }));
    assert!(w.until(900.0, &|w| w.said(1, "done").is_some() && w.said(2, "done").is_some()).is_some(), "{:?}", w.calls);
    for i in 0..2 {
        println!("#{}: release {:?} low {:.0} m modes {:x?}", i + 1, w.releases[i], w.low[i], w.modes[i]);
        let (_, miss, _) = w.releases[i].expect("released");
        assert!(miss < BLAST_M && w.low[i] > 300.0);
        assert!(w.modes[i].contains(&MODE_BFM));
    }
    assert!(w.said(2, "in").unwrap() - w.said(1, "in").unwrap() >= STAGGER_S - 0.6);
    assert!(w.modes[1].contains(&10), "the wingman held while the lead ran: {:x?}", w.modes[1]);
    w.until(5.0, &|_| false);
    assert_eq!(w.flight.member(1).unwrap().enemy.phase.name(), "cap", "back on station");
}

#[test]
fn unable_target_gone_and_rejoin() {
    // #2 with no air-to-ground weapon answers "unable"; #3 and #4 take it. The target destroyed before #4's turn: #4
    // ends its attack without a call and keeps its slot. A new attack, then "rejoin": the attack ends.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "F-16I", 4, true, 4000.0);
    for (n, guided) in [(3, Some(false)), (4, Some(false))] {
        w.flight.ground_weapon(n, guided);
    }
    w.until(1.0, &|_| false);
    let at = Vec3::new(0.0, 30_000.0, 0.0);
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 0, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    assert_eq!(w.flight.attack(w.t, 2, None), Some(false), "no target: unable");
    w.until(3.0, &|_| false);
    assert!(w.said(2, "unable").is_some() && w.said(3, "ack").is_some() && w.said(4, "ack").is_some());
    assert_eq!(w.flight.member(4).unwrap().strike.phase.name(), "wait");
    w.flight.ground_hit(w.t);
    w.target = None;
    w.until(2.0, &|_| false);
    assert_eq!(w.flight.member(4).unwrap().strike.phase.name(), "");
    assert!(w.said(4, "done").is_none() && w.said(4, "in").is_none());
    assert!(w.calls.iter().all(|(_, c)| c.id != "alpha"), "no release, no hit");
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 4, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    w.until(2.0, &|_| false);
    assert!(w.flight.command(w.t, 4, "rejoin"));
    w.until(1.0, &|_| false);
    assert_eq!(w.flight.member(4).unwrap().strike.phase.name(), "");
}

#[test]
fn alpha_on_the_hit() {
    // #2 dives and calls "release"; the target destroyed (the host's ground_hit, then gone): #2, the last to release,
    // calls "alpha" (the hit) and "done"; #3, not yet released, says neither.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "F-16I", 3, true, 4000.0);
    for n in [2, 3] {
        w.flight.ground_weapon(n, Some(false));
    }
    w.until(1.0, &|_| false);
    let at = Vec3::new(0.0, 30_000.0, 0.0);
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 0, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    assert!(w.until(400.0, &|w| w.said(2, "release").is_some()).is_some(), "#2 released");
    w.flight.ground_hit(w.t);
    w.target = None;
    w.until(2.0, &|_| false);
    let alpha = w.said(2, "alpha").expect("#2 alpha");
    assert!(alpha >= w.said(2, "release").unwrap() && w.said(2, "done").is_some());
    assert!(w.said(3, "alpha").is_none() && w.said(3, "release").is_none());
}

#[test]
fn alpha_after_done() {
    // #2 releases, egresses and calls "done" with the target still standing; its bomb's hit comes later: "alpha" then
    // (the user, 25 Nov 2026: "Alpha is for exact hit"), once, however often the host reports the hit.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "F-16I", 2, true, 4000.0);
    w.flight.ground_weapon(2, Some(false));
    w.until(1.0, &|_| false);
    let at = Vec3::new(0.0, 30_000.0, 0.0);
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 2, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    assert!(w.until(600.0, &|w| w.said(2, "done").is_some()).is_some(), "#2 done: {:?}", w.calls);
    w.flight.ground_hit(w.t);
    w.flight.ground_hit(w.t);
    w.target = None;
    w.until(2.0, &|_| false);
    let alpha = w.said(2, "alpha").expect("#2 alpha after its done");
    assert!(alpha >= w.said(2, "done").unwrap());
    assert_eq!(w.calls.iter().filter(|(_, c)| c.id == "alpha").count(), 1, "one alpha: {:?}", w.calls);
}

#[test]
fn a_new_order_ends_the_run() {
    // The lead's new order wins (docs/ai.md §8.10): #2 in its dive, "attack my target" again: "ack", the run broken off
    // and flown again; in that dive "cover me": "ack", the attack over, back in its slot. Safe all through: the
    // autopilot's ground watch pulls each broken-off dive out.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let mut w = Strike::new(&dir, "F-16I", 4, true, 4000.0);
    for n in [2, 3] {
        w.flight.ground_weapon(n, Some(false));
    }
    w.until(1.0, &|_| false);
    let at = Vec3::new(0.0, 30_000.0, 0.0);
    let t = Some(Bogey { pos: at, vel: Vec3::ZERO });
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 0, t), Some(true));
    let diving = |w: &Strike| {
        let s = &w.flight.member(2).unwrap().strike;
        s.diving && !s.released && w.jets[1].0.state().position[2] < DIVE_IN_AGL + 300.0
    };
    assert!(w.until(300.0, &diving).is_some(), "#2 dives: {:?}", w.calls);
    let t1 = w.t;
    assert_eq!(w.flight.attack(w.t, 2, t), Some(true));
    assert_eq!(w.flight.member(2).unwrap().strike.phase.name(), "wait", "its run broken off");
    let again = w.until(300.0, &|w| w.calls.iter().any(|(t, c)| c.from == 2 && c.id == "in" && *t >= t1));
    assert!(again.is_some(), "#2 runs in again: {:?}", w.calls);
    assert!(w.calls.iter().any(|(t, c)| c.from == 2 && c.id == "ack" && *t >= t1));
    assert!(!w.calls.iter().any(|(_, c)| c.from == 2 && c.id == "unable"));
    assert!(w.until(300.0, &diving).is_some(), "#2 dives again: {:?}", w.calls);
    let t2 = w.t;
    assert!(w.flight.command(w.t, 2, "cover"));
    assert_eq!(w.flight.member(2).unwrap().strike.phase.name(), "", "the attack over");
    let back = w.until(300.0, &|w| w.calls.iter().any(|(t, c)| c.from == 2 && c.id == "in_position" && *t >= t2));
    println!("#2 low {:.0} m, back after {back:?} s; releases {:?}", w.low[1], w.releases[1]);
    assert!(back.is_some(), "#2 back in its slot: {:?}", w.calls);
    assert!(w.releases[1].is_none() && w.low[1] > 300.0, "no release, safe: {:.0} m", w.low[1]);
    assert!(w.calls.iter().any(|(t, c)| c.from == 2 && c.id == "ack" && *t >= t2));
}

/// GPS bombs with the range leave from the formation at once, together, at the bomb's own range: no trail of runs, no
/// run in to the free fall's point; each jet is done and back to its slot.
#[test]
fn gps_bombs_leave_from_the_formation_at_their_range() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let kit = Kit { glide: 7.6, min_speed: 150.0, max_speed: 300.0, max_g: 3.0 };
    let mut w = Strike::new(&dir, "F-16I", 4, true, 10_500.0);
    for n in 2..=4u8 {
        w.flight.ground_weapon(n, Some(true));
        w.flight.ground_kit(n, Some(kit));
    }
    w.until(2.0, &|_| false);
    let at = Vec3::new(0.0, 70_000.0, 0.0);
    w.target = Some(at);
    assert_eq!(w.flight.attack(w.t, 0, Some(Bogey { pos: at, vel: Vec3::ZERO })), Some(true));
    assert!(w.until(60.0, &|w| [2, 3, 4].iter().all(|&n| w.said(n, "done").is_some())).is_some(), "{:?}", w.calls);
    for n in 2..=4u8 {
        let (t, _, h) = w.releases[n as usize - 1].expect("released");
        assert!(t < 10.0 && h > 10_000.0, "#{n} released at {t:.0} s, {h:.0} m");
    }
}

/// An AI-led four-ship's stand-off run: all release, the lead then goes on to the waypoint past the target (the way
/// home), and no jet comes inside the site's ring of the turn (68 km).
#[test]
fn an_ai_lead_turns_home_after_its_stand_off_release() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let kit = Kit { glide: 7.6, min_speed: 150.0, max_speed: 300.0, max_g: 3.0 };
    let mut w = Strike::new(&dir, "F-16I", 4, false, 10_500.0);
    let at = Vec3::new(0.0, 120_000.0, 0.0);
    let wp = |y: f64, t: f64, action| Waypoint { x: 0.0, y, z: 10_500.0, t, action };
    w.jets[0].1.route = vec![wp(at[1], at[1] / 250.0, 5), wp(-100_000.0, 1_500.0, 0)];
    for n in 1..=4u8 {
        w.flight.ground_weapon(n, Some(true));
        w.flight.ground_kit(n, Some(kit));
    }
    w.until(2.0, &|_| false);
    w.target = Some(at);
    assert!(w.flight.strike(w.t, Bogey { pos: at, vel: Vec3::ZERO }));
    let mut near = f64::MAX;
    for _ in 0..(400.0 / DT) as usize {
        w.frame();
        for (fm, _) in &w.jets {
            let p = fm.state().position;
            near = near.min((p[0] - at[0]).hypot(p[1] - at[1]));
        }
    }
    assert!(w.releases.iter().all(Option::is_some), "{:?} {:?}", w.releases, w.calls);
    assert_eq!(w.jets[0].1.wp_index, 1, "the lead on its way home");
    assert!(near >= 68_000.0, "nearest {near:.0} m");
    let v = w.jets[0].0.state().velocity;
    assert!(v[1] < 0.0, "flying away");
}

/// #2 fired at for 60 s by a long-range site ahead, its lead flying on inside the ring on a route whose last waypoint has
/// `action`; and #2's height (m) as the missile is gone.
fn fired_at(dir: &Path, action: i32) -> (Strike, f32) {
    let mut w = Strike::new(dir, "F-16I", 4, false, 9_000.0);
    for (_, ap) in &mut w.jets {
        ap.route = vec![Waypoint { x: 0.0, y: 600_000.0, z: 9_000.0, t: 2_400.0, action }];
    }
    w.until(2.0, &|_| false);
    let site = Vec3::new(0.0, 100_000.0, 0.0);
    w.flight.rings(vec![(site, 200_000.0)]);
    let launch = Threat { pos: site, vel: Vec3::ZERO, launch: true, ir: false, ground: false };
    for _ in 0..(60.0 / DT) as usize {
        w.flight.threat(2, Some(launch));
        w.frame();
    }
    w.flight.threat(2, None);
    let height = w.jets[1].0.state().position[2];
    (w, height as f32)
}

/// A strike's wingman a long-range site fires at dives low and stays low while its lead is inside the ring; the site
/// out, it climbs back to its lead.
#[test]
fn a_strikes_wingman_fired_at_leaves_low_and_waits_for_its_lead() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let (mut w, _) = fired_at(&dir, 5);
    w.until(150.0, &|_| false);
    let alt = |w: &Strike, i: usize| w.jets[i].0.state().position[2];
    assert!(alt(&w, 1) < 1_000.0 && alt(&w, 0) > 8_000.0 && alt(&w, 2) > 8_000.0, "#2 at {:.0} m", alt(&w, 1));
    w.flight.rings(Vec::new());
    assert!(w.until(400.0, &|w| alt(w, 1) > 8_000.0).is_some(), "#2 back up: {:.0} m", alt(&w, 1));
}

/// A flight with no target (a CAP, a Scramble) is there to fight: its wingman dives under the missile too, and with the
/// missile gone it climbs back to its lead, still inside the ring.
#[test]
fn a_fighting_flights_wingman_fired_at_dives_and_comes_back_to_its_lead() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let (mut w, height) = fired_at(&dir, 0);
    assert!(height < 7_000.0, "#2 dives: at {height:.0} m");
    let back = w.until(400.0, &|w| {
        let p = |i: usize| w.jets[i].0.state().position;
        p(1)[2] > 8_000.0 && (p(0)[0] - p(1)[0]).hypot(p(0)[1] - p(1)[1]) < 10_000.0
    });
    assert!(back.is_some(), "#2 back with its lead: at {:.0} m", w.jets[1].0.state().position[2]);
}
