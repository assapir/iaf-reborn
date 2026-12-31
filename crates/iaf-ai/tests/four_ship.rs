//! The four-ship (modern-iaf/docs/ai-plan.md §6) on the 6-DoF Sufa and the sim's own data: #1 is a scripted lead flown
//! by the existing autopilot, #2–#4 the AI. Skips with a message when `assets/converted/own` is not built.

use std::path::{Path, PathBuf};

use iaf_ai::{Bandit, Bogey, CLOSE_STEPS, Call, Decoy, Flight, SHAPES, Tactic, Threat, apply};
use iaf_flight::airbase::Airbase;
use iaf_flight::autopilot::{self, Autopilot, Config, Host, MODE_STEER, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::sixdof::autopilot::{ALT_HOLD, HDG_SEL};
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;
/// The hangars' occupancy is one for the process (`autopilot::reset_hangars`): the tests that park take turns.
static HANGARS: std::sync::Mutex<()> = std::sync::Mutex::new(());

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    (dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file()).then_some(dir)
}

/// The four jets, their flight and the frame loop.
struct World {
    jets: Vec<(Fm, Autopilot)>,
    alive: [bool; 4],
    flight: Flight,
    t: f64,
    ground: f32,
    /// The least distance between two live jets so far, in the air and on the ground (both on the ground), m.
    sep_air: f64,
    sep_ground: f64,
    /// Where the least air separation was: the time and the pair.
    sep_at: (f64, usize, usize),
    sep_ground_at: (f64, usize, usize),
    calls: Vec<(f64, Call)>,
    /// Frames and the wall time they took (FM + autopilot + AI).
    frames: u64,
    busy: std::time::Duration,
    /// The frame's time, s: [`DT`], or the game's under time compression.
    dt: f64,
    /// The lead's speed held by its throttle, m/s (else its autopilot's).
    lead_speed: Option<f64>,
    /// The lead's stick (roll, pitch) held over its autopilot's (a player's break).
    lead_stick: Option<(f32, f32)>,
    /// Each jet's last 20 s, every 0.5 s, for a failure's message.
    trace: [std::collections::VecDeque<String>; 4],
    /// The game's frame order and uneven frames ([`World::frame`]).
    /// The player's (the lead's) steps a frame; its wingmen take one (the game steps every jet `time_factor` times:
    /// here the cadences differ on purpose, one instant either way).
    lead_steps: usize,
    jitter: f64,
}

impl World {
    /// Four Sufas (F-16I) at `starts` (position, heading deg); #1 the scripted lead.
    fn new(dir: &Path, starts: [(Vec3, f32); 4], speed: f64, airborne: bool, ground: f32) -> World {
        World::of_type(dir, "F-16I", starts, speed, airborne, ground)
    }

    /// [`World::new`] with four jets of flight-model type `ty` (`data_set::TYPES`).
    fn of_type(dir: &Path, ty: &str, starts: [(Vec3, f32); 4], speed: f64, airborne: bool, ground: f32) -> World {
        let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
        World::at_bases(dir, ty, starts, (speed, airborne, ground), bases)
    }

    /// [`World::of_type`] over `bases` (`state`: the speed, airborne, the ground height).
    fn at_bases(dir: &Path, ty: &str, starts: [(Vec3, f32); 4], state: (f64, bool, f32), bases: Vec<Airbase>) -> World {
        let (speed, airborne, ground) = state;
        let (p, e) = iaf_flight::load_with(dir, ty, DataSet::Original).unwrap();
        let mut flight = Flight::default();
        let mut jets = Vec::new();
        for (pos, hdg) in starts {
            let h = (hdg as f64).to_radians();
            let st = Start {
                position: pos,
                pitch: 0.0,
                roll: 0.0,
                heading: h as f32,
                velocity: Vec3::new(h.sin() * speed, h.cos() * speed, 0.0),
                airborne,
                engine_on: airborne,
            };
            let fm = Fm::start(ty, p.clone(), e.clone(), st);
            assert!(matches!(fm, Fm::SixDof(_)), "{ty} flies the 6-DoF");
            let mut ap = Autopilot::new(Config::load(dir));
            ap.bases = bases.clone();
            jets.push((fm, ap));
        }
        for (i, (fm, ap)) in jets.iter_mut().enumerate() {
            if let Fm::SixDof(s) = fm {
                s.set_ground_height(ground);
            }
            flight.add(i as u8 + 1, i > 0, fm, ap);
        }
        World {
            jets,
            alive: [true; 4],
            flight,
            t: 0.0,
            ground,
            sep_air: f64::MAX,
            sep_ground: f64::MAX,
            sep_at: (0.0, 0, 0),
            sep_ground_at: (0.0, 0, 0),
            calls: Vec::new(),
            frames: 0,
            busy: Default::default(),
            dt: DT,
            lead_speed: None,
            lead_stick: None,
            trace: Default::default(),
            lead_steps: 1,
            jitter: 0.0,
        }
    }

    fn frame(&mut self) {
        let clock = std::time::Instant::now();
        // The game's uneven frames: up to `jitter` × the frame's time longer or shorter.
        let dt = self.dt * (1.0 + self.jitter * (((self.frames as f64 * 12.9898).sin() * 43758.5453).fract()));
        for (i, (fm, ap)) in self.jets.iter().enumerate() {
            self.flight.sense(i as u8 + 1, self.alive[i], fm, ap);
        }
        for c in self.flight.step(self.t) {
            self.calls.push((self.t, c));
        }
        // Every jet stepped, then sensed (the game: the player's steps, then the AI's jets', then IafAi).
        for _ in 0..self.lead_steps {
            self.step_jet(0, dt / self.lead_steps as f64);
        }
        for i in 1..4 {
            self.step_jet(i, dt);
        }
        self.busy += clock.elapsed();
        self.frames += 1;
        self.t += dt;
        for i in 0..4 {
            let si = self.jets[i].0.state();
            if self.frames.is_multiple_of(30) {
                let (fm, ap) = &self.jets[i];
                let (p, c) = (si.position, fm.controls());
                self.trace[i].push_back(format!(
                    "t {:.1} {} pos ({:.0}, {:.0}, {:.1}) hdg {:.0} pitch {:.1} roll {:.1} v {:.1} g {:.2} stick ({:.2}, {:.2}) \
                     thr {:.2} brakes {} ground {}",
                    self.t, ap.stage(), p.x, p.y, p.z - self.ground as f64, si.heading, si.pitch.to_degrees(),
                    si.roll.to_degrees(), si.speed, si.g, c.stick_x, c.stick_y, c.throttle, c.brakes, si.on_ground
                ));
                if self.trace[i].len() > 40 {
                    self.trace[i].pop_front();
                }
            }
            if si.crashed.is_some() {
                let tr: Vec<_> = self.trace[i].iter().cloned().collect();
                panic!("#{} crashed ({:?}) in {}:\n{}", i + 1, si.crashed, self.jets[i].1.stage(), tr.join("\n"));
            }
            for j in i + 1..4 {
                if !(self.alive[i] && self.alive[j]) {
                    continue;
                }
                let sj = self.jets[j].0.state();
                let d = si.position.distance(sj.position);
                if si.on_ground && sj.on_ground {
                    if d < self.sep_ground {
                        self.sep_ground = d;
                        self.sep_ground_at = (self.t, i + 1, j + 1);
                    }
                } else if d < self.sep_air {
                    self.sep_air = d;
                    self.sep_at = (self.t, i + 1, j + 1);
                }
            }
        }
    }

    fn step_jet(&mut self, i: usize, dt: f64) {
        if !self.alive[i] {
            return;
        }
        let g = self.ground;
        let (fm, ap) = &mut self.jets[i];
        if i > 0 {
            apply(&self.flight.members[i].order, ap, fm);
        }
        if let Fm::SixDof(s) = fm {
            s.set_ground_height(g);
        }
        ap.step(fm, &|_, _| g);
        if let Some(v) = self.lead_speed.filter(|_| i == 0) {
            // The player's throttle: its speed held (the autopilot steers).
            let mut c = fm.controls();
            c.throttle = (0.3 + 0.05 * (v - fm.state().speed as f64)).clamp(0.0, 0.9) as f32;
            fm.set_controls(c);
        }
        if let Some((x, y)) = self.lead_stick.filter(|_| i == 0) {
            let mut c = fm.controls();
            (c.stick_x, c.stick_y) = (x, y);
            fm.set_controls(c);
        }
        fm.step(dt);
    }

    fn run(&mut self, seconds: f64) {
        for _ in 0..(seconds / self.dt) as usize {
            self.frame();
        }
    }

    /// Runs until `done` or `limit` s; the time it took.
    fn until(&mut self, limit: f64, done: &dyn Fn(&World) -> bool) -> Option<f64> {
        let t0 = self.t;
        while self.t - t0 < limit {
            self.frame();
            if done(self) {
                return Some(self.t - t0);
            }
        }
        None
    }

    /// The worst slot error of the live wingmen over `seconds`, m; with `only` the frames it holds.
    fn worst(&mut self, seconds: f64, only: &dyn Fn(&World) -> bool) -> f32 {
        let mut worst: f32 = 0.0;
        for _ in 0..(seconds / self.dt) as usize {
            self.frame();
            if only(self) {
                for m in self.flight.members.iter().filter(|m| m.alive && m.number != self.flight.lead()) {
                    worst = worst.max(m.slot_error);
                }
            }
        }
        worst
    }

    /// The time of `from`'s last call `id`.
    fn said(&self, from: u8, id: &str) -> Option<f64> {
        self.calls.iter().rev().find(|(_, c)| c.from == from && c.id == id).map(|(t, _)| *t)
    }

    /// The scripted lead: KeepAttitude2PtAtSpeed (mode 9 in the air: 400 kt, bank ≤ 45°) toward `p`.
    fn lead_to(&mut self, p: Vec3) {
        let (fm, ap) = &mut self.jets[0];
        ap.route = vec![Waypoint { x: p[0], y: p[1], z: p[2], t: 0.0, action: 3 }];
        ap.set_mode(fm, 0);
        ap.set_mode(fm, 9);
    }

    fn us_per_jet_frame(&self) -> f64 {
        self.busy.as_secs_f64() * 1e6 / (self.frames as f64 * 4.0)
    }
}

/// The flight at 3,000 m heading north at 400 kt, in fingertip (or `behind` m further back), #1 at the origin.
fn airborne(dir: &Path, behind: f64) -> World {
    airborne_of(dir, "F-16I", behind)
}

/// [`airborne`] with four jets of flight-model type `ty`.
fn airborne_of(dir: &Path, ty: &str, behind: f64) -> World {
    let z = 3000.0;
    let start = |n: usize| {
        let s = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        let back = if n == 0 { 0.0 } else { behind };
        (Vec3::new(s[1] as f64, s[0] as f64 - back, z), 0.0)
    };
    let mut w = World::of_type(dir, ty, [start(0), start(1), start(2), start(3)], 205.889, true, 0.0);
    w.lead_to(Vec3::new(0.0, 400_000.0, z));
    w
}

#[test]
fn one_time_base_for_every_jet() {
    // The player's flight model restarted 40 s after its wingmen's (test_four_ship's `tv.flight.start`, a late
    // spawn) and stepped 4 times a frame while they step once: the flight reads every jet at one instant, its leader
    // fed where it flies (its clock against theirs put it 50 m ahead).
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    for _ in 0..(40.0 / w.dt) as usize {
        for i in 1..4 {
            w.step_jet(i, w.dt);
        }
    }
    w.lead_steps = 4;
    for _ in 0..30 {
        let lead = w.jets[0].0.state().position;
        w.frame();
        let fed = w.flight.member(2).and_then(|m| m.order.leader).expect("#2 is fed its leader");
        assert!(fed.pos.distance(lead) < 1e-6, "#2's leader {:.1} m off the lead", fed.pos.distance(lead));
    }
}

/// No two slots of a shape nearer than 84 m: 60 m is the step-down and the pull-away distance (flight.rs `SHAPES`).
#[test]
fn shapes_keep_the_jets_apart() {
    for (id, s) in SHAPES {
        let p = [[0.0; 3], s[0], s[1], s[2]];
        for (i, a) in p.iter().enumerate() {
            for (j, b) in p.iter().enumerate().skip(i + 1) {
                let d = a.iter().zip(b).map(|(x, y)| (x - y).powi(2)).sum::<f32>().sqrt();
                assert!(d >= 84.0, "{id}: #{} and #{} {d:.0} m apart", i + 1, j + 1);
            }
        }
    }
}

#[test]
fn airborne_four_ship_holds_slots_changes_shape_rejoins_and_promotes() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    let level = w.worst(60.0, &|_| true);
    println!("level, fingertip: worst slot error {level:.1} m");
    // Each shape, then back to fingertip.
    let mut shapes = Vec::new();
    for (id, _) in SHAPES.iter().skip(1).chain(&SHAPES[..1]) {
        let t0 = w.t;
        assert!(w.flight.command(w.t, 0, id));
        let took = w.until(300.0, &|w| (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)));
        // Settled: the wingmen climb back from their transit step first.
        w.run(20.0);
        let held = w.worst(30.0, &|_| true);
        println!("{id} (from t {t0:.0} s): in position after {took:?} s, then worst slot error {held:.1} m");
        assert!(took.is_some(), "{id}: not in position");
        shapes.push((*id, held));
    }
    // A 45° bank turn: the lead turns back toward the south-west.
    let p = w.jets[0].0.ap_view().pos;
    w.lead_to(Vec3::new(p[0] - 60_000.0, p[1] - 30_000.0, 3000.0));
    let turn = w.worst(80.0, &|w| w.jets[0].0.ap_view().att.roll.abs() > 40f32.to_radians());
    println!("45° bank turn: worst slot error {turn:.1} m (bank > 40°)");
    println!("separation, all phases: {:.1} m (t {:.0} s, #{} and #{})", w.sep_air, w.sep_at.0, w.sep_at.1, w.sep_at.2);
    println!("cost: {:.2} µs per jet per 1/60 s frame (FM + autopilot + AI, {})", w.us_per_jet_frame(), build());
    assert!(level <= 30.0, "level {level}");
    for (id, held) in shapes {
        assert!(held <= 30.0, "{id} {held}");
    }
    assert!(turn <= 60.0, "turn {turn}");
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);

    // Rejoin from 5 km behind, then the lead is lost on its way to waypoint 1: #3 leads on from there (the route,
    // mode 7), #2 and #4 on it.
    let mut w = airborne(&dir, 5000.0);
    let wp = |y: f64| Waypoint { x: 0.0, y, z: 3000.0, t: 1e9, action: 3 };
    for (_, ap) in &mut w.jets[1..] {
        ap.route = vec![wp(-400_000.0), wp(400_000.0)];
    }
    w.flight.command(0.0, 0, "rejoin");
    let rejoin = w.until(400.0, &|w| (2..=4).all(|n| w.said(n, "in_position").is_some()));
    println!("rejoin from 5 km: in position after {rejoin:?} s; separation {:.1} m", w.sep_air);
    assert!(rejoin.is_some(), "rejoin");
    w.jets[0].1.wp_index = 1;
    w.alive[0] = false;
    w.run(60.0);
    let promoted = w.worst(60.0, &|_| true);
    println!(
        "#1 lost: lead #{}, {:?}; worst slot error on #3 {promoted:.1} m",
        w.flight.lead(),
        w.said(3, "lead_change")
    );
    assert_eq!(w.flight.lead(), 3);
    assert!(w.said(3, "lead_change").is_some());
    assert_eq!(w.jets[2].1.mode(), 7, "the new lead flies the route");
    assert_eq!(w.jets[2].1.wp_index, 1, "on from the lost lead's waypoint");
    assert!(promoted <= 30.0, "after the promotion {promoted}");
    // The lost lead is told by the new one's call. Then #4 is lost: its own pilot calls it, once.
    let downs = |w: &World| w.calls.iter().filter(|(_, c)| c.id.starts_with("down_")).count();
    assert_eq!(downs(&w), 0);
    w.alive[3] = false;
    w.run(30.0);
    assert!(w.said(4, "down_4").is_some());
    assert_eq!(downs(&w), 1);
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
}

fn build() -> &'static str {
    if cfg!(debug_assertions) { "debug build" } else { "release build" }
}

/// Short of fuel over the base, #4 goes before the others when below its reserve, and flies in at the landing
/// waypoint's speed, with no dash.
#[test]
fn a_jet_below_its_reserve_goes_straight_in_economically() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    let home = Waypoint { x: r[0] + 13_700.0, y: r[1] + 6_100.0, z: r[2] + 1500.0, t: 0.0, action: 7 };
    let z = r[2] + 1500.0;
    let start = |n: usize| {
        let s = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        (Vec3::new(r[0] + s[1] as f64, r[1] + s[0] as f64, z), 0.0)
    };
    let mut w = World::new(&dir, [start(0), start(1), start(2), start(3)], 180.0, true, r[2] as f32);
    w.flight = Flight::default();
    for (i, (fm, ap)) in w.jets.iter_mut().enumerate() {
        ap.route = vec![home];
        fm.set_fuel(if i == 3 { 780.0 } else { 3000.0 });
        w.flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    w.lead_to(Vec3::new(r[0], r[1] + 400_000.0, z));
    assert!(w.flight.command(w.t, 0, "rtb"));
    w.run(5.0);
    let away: Vec<u8> = w.flight.members.iter().filter(|m| m.released).map(|m| m.number).collect();
    assert_eq!(away, [4], "#4, below its reserve, first");
    let (mut top, kg) = (0.0f32, w.jets[3].0.state().fuel_kg);
    for _ in 0..60 {
        w.run(1.0);
        top = top.max(w.jets[3].0.ap_view().speed);
    }
    let burnt = kg - w.jets[3].0.state().fuel_kg;
    println!("#4 sent home at 780 kg: {burnt:.0} kg in the first minute, at most {top:.0} m/s");
    assert!(top < 200.0 && burnt < 80.0, "{burnt:.0} kg, {top:.0} m/s");
}

#[test]
fn fuel_calls_and_rtb() {
    // 50 km east of Ramon: bingo 800 + 2 × 50 km = 900 kg, joker 1,900 kg (flight.rs).
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    let home = Waypoint { x: r[0] + 13_700.0, y: r[1] + 6_100.0, z: r[2] + 1500.0, t: 0.0, action: 7 };
    let z = r[2] + 3000.0;
    let start = |n: usize| {
        let s = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        (Vec3::new(r[0] + 50_000.0 + s[1] as f64, r[1] + s[0] as f64, z), 0.0)
    };
    let mut w = World::new(&dir, [start(0), start(1), start(2), start(3)], 205.889, true, r[2] as f32);
    for (_, ap) in &mut w.jets {
        ap.route = vec![home];
    }
    // (The flight's home was named from the routes: re-add after setting them.)
    w.flight = Flight::default();
    for (i, (fm, ap)) in w.jets.iter_mut().enumerate() {
        w.flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    w.lead_to(Vec3::new(r[0] + 50_000.0, r[1] + 400_000.0, z));
    w.run(20.0);
    assert!(w.flight.command(w.t, 0, "check"));
    assert!(w.flight.command(w.t, 0, "ops_check"));
    w.run(5.0);
    for n in 2..=4 {
        assert!(w.said(n, "ack").is_some() && w.said(n, "fuel_state").is_some(), "#{n} answers");
    }
    let bingo = w.flight.member(2).unwrap().bingo_kg;
    println!("#2 bingo {bingo:.0} kg");
    w.jets[1].0.set_fuel(bingo + 1020.0);
    let joker = w.until(120.0, &|w| w.said(2, "joker").is_some());
    // Refuelled after the joker call, not going home: the call is armed again (the statemachines audit, #27).
    let t1 = w.t;
    assert!(w.flight.command(w.t, 2, "refuel"));
    w.jets[1].0.set_fuel(bingo + 3000.0);
    w.run(1.0);
    w.flight.set_refuel(2, None);
    w.jets[1].0.set_fuel(bingo + 1020.0);
    let again = w.until(120.0, &|w| w.said(2, "joker").is_some_and(|t| t > t1));
    println!("#2: joker again after the refuel after {again:?} s");
    assert!(again.is_some(), "joker called again after a refuel");
    w.jets[1].0.set_fuel(bingo + 5.0);
    let bingo_call = w.until(60.0, &|w| w.said(2, "bingo").is_some());
    w.jets[1].0.set_fuel(805.0);
    let rtb = w.until(60.0, &|w| w.said(2, "rtb").is_some() && w.jets[1].1.mode() == 8);
    println!("#2: joker after {joker:?} s, bingo after {bingo_call:?} s, home after {rtb:?} s");
    assert!(joker.is_some() && bingo_call.is_some() && rtb.is_some());
    assert!(w.said(2, "joker") < w.said(2, "bingo"), "joker before bingo");
    // On its way home below the reserve it still takes "refuel" (a tanker near), and rejoins with its fuel.
    assert!(w.flight.member(2).unwrap().released);
    let t1 = w.t;
    assert!(w.flight.command(w.t, 2, "refuel"));
    w.run(3.0);
    assert!(w.said(2, "ack").is_some_and(|t| t > t1), "#2 takes the refuel on its way home");
    w.jets[1].0.set_fuel(3000.0);
    w.run(1.0);
    w.flight.set_refuel(2, None);
    w.run(1.0);
    let m = w.flight.member(2).unwrap();
    assert!(!m.rtb && !m.released && !m.refuelling, "refuelled: back in the flight");
    // The flight is sent home: #3, then #4 20 s later (#2 already went).
    w.jets[1].0.set_fuel(3000.0);
    assert!(w.flight.command(w.t, 0, "rtb"));
    let t0 = w.t;
    let home3 = w.until(60.0, &|w| w.jets[2].1.mode() == 8).map(|_| w.t - t0);
    let home4 = w.until(60.0, &|w| w.jets[3].1.mode() == 8).map(|_| w.t - t0);
    println!("RTB to the flight: #3 home after {home3:?} s, #4 after {home4:?} s");
    assert!(home3.is_some() && home4.is_some() && home4.unwrap() - home3.unwrap() >= 19.0);
    // Rejoin cancels the RTB: back to the slot, and in it.
    let t0 = w.t;
    assert!(w.flight.command(w.t, 0, "rejoin"));
    // (Beyond 6 km the far rejoin: the steer loop at the slot.)
    let to_slot = |m: u8| m == iaf_flight::autopilot::MODE_SLOT || m == MODE_STEER;
    let back = w.until(10.0, &|w| w.jets[1..].iter().all(|(_, ap)| to_slot(ap.mode())));
    let there = w.until(1500.0, &|w| (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)));
    println!("rejoin after the RTB: back in the slot after {back:?} s, in position after {there:?} s more");
    assert!(back.is_some() && there.is_some(), "rejoin after the RTB");
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
}

#[test]
fn rtb_from_a_turn_round_ramon() {
    // Sent home at points round the circle: the lead's heading at the RTB (test_four_ship's case: 243°); at 60 frames
    // a second and at the game's 0.1 s frames under its time compression (×6).
    for dt in [DT, 0.1] {
        for at in [243.0, 200.0, 290.0, 340.0, 30.0, 120.0] {
            rtb_turn(at, dt);
        }
    }
}

fn rtb_turn(at: f64, dt: f64) {
    // The four-ship test's case: the lead circles right round Ramon at 30° of bank (HDG SEL, 201 m/s: 7.1 km), the
    // flight in echelon right, then RTB to the flight: each goes home to a landing waypoint outside the circle, across
    // the others' paths, and keeps clear of them.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    let home = Waypoint { x: r[0] + 10_000.0, y: r[1] + 4000.0, z: r[2] + 500.0, t: 0.0, action: 7 };
    let z = r[2] + 1500.0;
    // Heading east 6 km north of Ramon: forward is east, right is south.
    let start = |n: usize| {
        let s = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        (Vec3::new(r[0] + s[0] as f64, r[1] + 6000.0 - s[1] as f64, z), 90.0)
    };
    let mut w = World::new(&dir, [start(0), start(1), start(2), start(3)], 205.889, true, r[2] as f32);
    (w.dt, w.lead_speed) = (dt, Some(201.0));
    for (_, ap) in &mut w.jets {
        ap.route = vec![home];
    }
    w.flight = Flight::default();
    for (i, (fm, ap)) in w.jets.iter_mut().enumerate() {
        w.flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    // The lead keeps turning right round a circle of 30° of bank at the game's 201 m/s: its point 2 km on along the
    // circle, each second.
    let radius = 201f64.powi(2) / (9.81 * 30f64.to_radians().tan());
    let centre = Vec3::new(r[0], r[1] + 6000.0 - radius, z);
    let circle = |w: &mut World, seconds: f64| {
        for _ in 0..seconds as usize {
            let d = w.jets[0].0.ap_view().pos - centre;
            let b = d[0].atan2(d[1]) + 2000.0 / radius;
            w.lead_to(centre + Vec3::new(radius * b.sin(), radius * b.cos(), 0.0));
            w.run(1.0);
        }
    };
    let heading = |w: &World| (w.jets[0].0.state().heading as f64).to_degrees();
    assert!(w.flight.command(w.t, 0, "echelon_right"));
    circle(&mut w, 60.0);
    while (heading(&w) - at).rem_euclid(360.0) > 2.0 {
        circle(&mut w, 1.0);
    }
    assert!(w.flight.command(w.t, 0, "rtb"));
    let sep0 = w.sep_air;
    w.sep_air = f64::MAX;
    circle(&mut w, 120.0);
    let away = w.jets[1..].iter().filter(|(_, ap)| ap.mode() == 8).count();
    println!(
        "RTB from a turn round Ramon at {at}° ({:.0} s, frame {dt:.3} s): {away} gone home; separation before {sep0:.1} m, after {:.1} m (t {:.0} s, #{} and #{})",
        w.t - 120.0,
        w.sep_air,
        w.sep_at.0,
        w.sep_at.1,
        w.sep_at.2
    );
    assert_eq!(away, 3, "all three sent home");
    // The game's limit is 30 m; its uneven frames under time compression cost 10-20 m more than this run (a
    // prediction in straight lines gave 34-36 m here, 13-29 m in the game).
    assert!(w.sep_air > 45.0, "separation {}", w.sep_air);
}

#[test]
fn join_up_in_a_turn_round_ramon() {
    // test_four_ship's case: the lead circles right round Ramon at 30° of bank (201 m/s: 7.1 km, 1500 m up) while the
    // wingmen start in their shelters, take off in a stream and join it in fingertip; and rejoins from 4 km and from
    // 17 km behind (the far rejoin: test_four_ship's wingmen 17 km off after a SAM defence), all three arriving
    // together.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    for behind in [None, Some(4000.0), Some(17_000.0)] {
        let (ok, line) = join_turn(&dir, "F-16I", behind, 30.0);
        println!("{line}");
        assert!(ok, "{line}");
    }
}

/// Rejoins from 1.5 to 20 km behind the lead in its 30° bank turn ([`join_turn`]): in position, every wingman stays in
/// its slot. By default starts whose wingmen leave their slots again with the break away in place of the push (54 of
/// the 300 from start 100 on); `JOIN_STARTS` sweeps that many from `JOIN_FROM`, `JOIN_TYPE` and `JOIN_BUG` (-30: a left
/// turn) as set.
#[test]
fn rejoins_settle_in_a_turn() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    let env = |k: &str| std::env::var(k).ok();
    let starts: Vec<u64> = match env("JOIN_STARTS").and_then(|n| n.parse::<u64>().ok()) {
        Some(n) => {
            let from = env("JOIN_FROM").and_then(|n| n.parse().ok()).unwrap_or(100);
            (from..from + n).collect()
        }
        None => vec![187, 146, 311, 130, 119, 121, 126, 280],
    };
    let ty = env("JOIN_TYPE").unwrap_or("F-16I".into());
    let bug = env("JOIN_BUG").and_then(|b| b.parse().ok()).unwrap_or(30.0);
    let (next, bad) = (std::sync::atomic::AtomicUsize::new(0), std::sync::Mutex::new(Vec::new()));
    std::thread::scope(|s| {
        for _ in 0..3 {
            s.spawn(|| {
                while let Some(&k) = starts.get(next.fetch_add(1, std::sync::atomic::Ordering::Relaxed)) {
                    let (ok, line) = join_turn(&dir, &ty, Some(join_start(k)), bug);
                    println!("{} {k} {}", if ok { "ok" } else { "BAD" }, line.lines().next().unwrap_or(""));
                    if !ok {
                        bad.lock().unwrap().push(line);
                    }
                }
            });
        }
    });
    let bad = bad.into_inner().unwrap();
    println!("{} of {} rejoins bad", bad.len(), starts.len());
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

/// Start `k`'s distance behind the lead, m (SplitMix64's first number, spread over 1.5 to 20 km).
fn join_start(k: u64) -> f64 {
    let z = (k * 6007 + 11).wrapping_add(0x9e37_79b9_7f4a_7c15);
    let z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    let z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    1500.0 + 18_500.0 * (((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64)
}

/// The game's 0.1 s frames under its time compression until all three are in position, then every slot held within
/// 60 m for 30 s at 60 frames a second; the lead in 4 steps a frame, its wingmen in one (on purpose: the game steps
/// every jet `time_factor` times, and the flight reads them at one instant either way). Whether every slot held, and how;
/// four jets of type `ty`, the heading bug `bug`° right of the lead's heading.
fn join_turn(dir: &Path, ty: &str, behind: Option<f64>, bug: f64) -> (bool, String) {
    autopilot::reset_hangars();
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let rb = bases.iter().find(|b| b.name == "Ramon").unwrap().clone();
    let r = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, rb.lineup[2] as f64);
    let z = r[2] + 1500.0;
    // Heading east 6 km north of Ramon: forward is east, right is south.
    let air = |n: usize, back: f64| {
        let s = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        (Vec3::new(r[0] + s[0] as f64 - back, r[1] + 6000.0 - s[1] as f64, z), 90.0)
    };
    let shelter = |h: usize| {
        let p = rb.hangars[h];
        (Vec3::new(p.x as f64, p.y as f64, r[2]), p.hdg.to_degrees())
    };
    let mut w = match behind {
        Some(b) => World::of_type(dir, ty, [air(0, 0.0), air(1, b), air(2, b), air(3, b)], 201.0, true, r[2] as f32),
        None => {
            let mut w =
                World::of_type(dir, ty, [shelter(0), shelter(1), shelter(2), shelter(3)], 0.0, false, r[2] as f32);
            let (p, e) = iaf_flight::load_with(dir, ty, DataSet::Original).unwrap();
            let (pos, _) = air(0, 0.0);
            let velocity = Vec3::new(201.0, 0.0, 0.0);
            let st = Start {
                position: pos,
                pitch: 0.0,
                roll: 0.0,
                heading: 90f32.to_radians(),
                velocity,
                airborne: true,
                engine_on: true,
            };
            w.jets[0].0 = Fm::start(ty, p, e, st);
            w
        }
    };
    let home = Waypoint { x: r[0] + 10_000.0, y: r[1] + 4000.0, z: r[2] + 500.0, t: 0.0, action: 7 };
    for (_, ap) in &mut w.jets {
        ap.route = vec![home];
    }
    w.flight = Flight::default();
    for (i, (fm, ap)) in w.jets.iter_mut().enumerate() {
        w.flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    match behind {
        Some(_) => assert!(w.flight.command(0.0, 0, "rejoin")),
        None => w.flight.start_up(0.0),
    }
    (w.dt, w.lead_speed, w.lead_steps, w.jitter) = (0.1, Some(201.0), 4, 0.5);
    // The player's F-16 autopilot: ALT HOLD and HDG SEL, the heading bug 30° off the heading (a 30° bank).
    let turn = |w: &mut World| {
        let Fm::SixDof(s) = &mut w.jets[0].0 else { unreachable!() };
        s.ap_panel.hdg_bug = Some((s.state().heading.to_degrees() as f64 + bug).rem_euclid(360.0));
    };
    turn(&mut w);
    if let Fm::SixDof(s) = &mut w.jets[0].0 {
        s.ap_switch(1, HDG_SEL).unwrap();
        s.ap_switch(0, ALT_HOLD).unwrap();
    }
    let mut trace: Vec<String> = Vec::new();
    // Each second: the wingmen's slot errors (A: pulling away, T: in transit) into the trace; the worst error while
    // `measure`.
    let second = |w: &mut World, trace: &mut Vec<String>, measure: bool| {
        let mut worst: f32 = 0.0;
        for _ in 0..(1.0 / w.dt).round() as usize {
            turn(w);
            worst = worst.max(w.worst(w.dt, &|_| measure));
        }
        let line: Vec<_> = (w.flight.members[1..].iter())
            .map(|m| {
                let a = if m.order.avoid.is_some() || m.order.push != Vec3::ZERO { "A" } else { "" };
                let t = if m.order.slot[2] < m.slot[2] { "T" } else { "" };
                format!("#{} {:.0} m{a}{t}", m.number, m.slot_error)
            })
            .collect();
        trace.push(format!("t {:.0}: {}", w.t, line.join(", ")));
        worst
    };
    let joined = |w: &World| (2..=4).all(|n| w.said(n, "in_position").is_some());
    while w.t < 900.0 && !joined(&w) {
        second(&mut w, &mut trace, false);
    }
    if !joined(&w) {
        return (false, format!("not in position by {:.0} s:\n{}", w.t, trace.join("\n")));
    }
    w.dt = DT;
    let h0 = w.jets[0].0.state().heading;
    let held = (0..30).map(|_| second(&mut w, &mut trace, true)).fold(0f32, f32::max);
    let turned = ((w.jets[0].0.state().heading - h0).to_degrees() as f64 * bug.signum()).rem_euclid(360.0);
    assert!((40.0..180.0).contains(&turned), "the lead turned {turned:.0}° in the 30 s");
    let said: Vec<_> = (2..=4).map(|n| w.said(n, "in_position").unwrap_or(0.0).round()).collect();
    let line = format!(
        "join-up in a {bug}° turn ({behind:.0?} m behind, else from the shelters): in position at {said:?} s, then worst \
         slot error {held:.1} m; separation {:.1} m (t {:.0} s, #{} and #{})\n{}",
        w.sep_air,
        w.sep_at.0,
        w.sep_at.1,
        w.sep_at.2,
        trace[trace.len().saturating_sub(60)..].join("\n")
    );
    (held < 60.0 && w.sep_air > 30.0, line)
}

#[test]
fn ground_run_at_ramon() {
    // Start-up in the four Sufa shelters (Ramon's hangars 0–3, each with its own taxi path), taxi in order behind the
    // lead, stream take-off, join-up, a route, the landing in order and each to its own shelter, engine off. Each
    // carries 2 t of stores (the lesson's jets carry the player's load): with the original's take-off law every one
    // burst its main tyres past 225 kt on the runway.
    ground_run("F-16I");
}

#[test]
fn mig29_ground_run_at_ramon() {
    // K2 (modern-iaf/docs/ai-plan.md): the MiG-29A, an AI type of its own aircraft definition, flies the same ground
    // run on its 6-DoF set: start-up, taxi, take-off, the autopilot's route and join-up, landing and parking. Ramon
    // stands in for an enemy base (the sim has none yet); its CPU per jet (X5) is printed.
    ground_run("MiG-29A");
}

#[test]
fn mig29_ground_run_at_nevatim() {
    // The same at Nevatim: #2, sent home abeam of the landing waypoint and near it, circled it at KeepAttitude's
    // 45° bank until its fuel ran out, before GoHome's pass on the 6-DoF counted within 1.5 turns' radius.
    ground_run_at("MiG-29A", "Nevatim");
}

#[test]
fn taxi_in_behind_a_stopped_lead() {
    // The lead (the player) stops on its way in for minutes: the wingmen taxiing in behind it hold (docs/ai.md §8.7).
    ground_run_with("F-16I", "Ramon", true, false);
}

#[test]
fn ground_run_at_ramon_into_the_wind() {
    // The tower turned Ramon into the wind (docs/autopilot.md §2.4: a wind from behind 25R, so 07L; the game's
    // IafBases.set_wind, which the autopilot reads through bases::map_airbases): the flight taxis to 25R's lineup,
    // backtracks to the other end, takes off on 07L's heading and lands on it, each to its own shelter.
    ground_run_with("F-16I", "Ramon", false, true);
}

fn ground_run(ty: &str) {
    ground_run_at(ty, "Ramon");
}

fn ground_run_at(ty: &str, base: &str) {
    ground_run_with(ty, base, false, false);
}

/// `into_wind`: the base turned to its runway's other end (`Airbase::reversed`, 3000 m ahead without the measured
/// ends; the game's own ends are test_own_sources.gd's).
fn ground_run_with(ty: &str, base: &str, lead_stops: bool, into_wind: bool) {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    autopilot::reset_hangars();
    let mut bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let i = bases.iter().position(|b| b.name == base).unwrap();
    if into_wind {
        bases[i] = bases[i].reversed(None);
    }
    let rb = bases[i].clone();
    let z = rb.lineup[2];
    let l = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, z as f64);
    let (s, c) = (rb.runway_deg as f64).to_radians().sin_cos();
    let at = |along: f64, right: f64, up: f64| {
        Vec3::new(l[0] + along * s + right * c, l[1] + along * c - right * s, l[2] + up)
    };
    let shelter = |h: usize| {
        let p = rb.hangars[h];
        (Vec3::new(p.x as f64, p.y as f64, z as f64), p.hdg.to_degrees())
    };
    let mut w = World::at_bases(&dir, ty, [shelter(0), shelter(1), shelter(2), shelter(3)], (0.0, false, z), bases);
    // Take-off point, a turn to the north-east, the landing waypoint 15 km out on the approach.
    let wp = |p: Vec3, action: i32| Waypoint { x: p[0], y: p[1], z: p[2], t: 0.0, action };
    let route = vec![
        wp(at(15_000.0, 0.0, 1500.0), 2),
        wp(at(30_000.0, -30_000.0, 2500.0), 3),
        wp(at(-35_000.0, -10_000.0, 2500.0), 3),
        wp(at(-15_000.0, 0.0, 1500.0), 7),
    ];
    for (_, ap) in &mut w.jets {
        ap.route = route.clone();
    }
    for (fm, _) in &mut w.jets {
        fm.set_stores(2000.0, 0.0, 0.0);
    }
    let homes: Vec<_> = w.jets.iter().map(|(_, ap)| ap.home_hangar).collect();
    println!("home hangars {homes:?}");
    w.flight.start_up(0.0);
    w.jets[0].0.start_engine();
    let mut airborne = [None; 4];
    let mut landed = [None; 4];
    // The join-up: each wingman's least slot error while the lead flies the route.
    let mut least = [f32::MAX; 3];
    // The take-off's highest pitch on the wheels, deg (a tail strike past 15°).
    let mut rotation = [0f32; 4];
    // The pitch (deg; a tail strike past 15°: aircraft::landing_limits) and the speed (kt) at the touchdown.
    let mut touchdown = [None; 4];
    let parked = |w: &World| w.jets.iter().all(|(fm, ap)| ap.landed && !fm.engine_on() && fm.state().speed < 0.5);
    // How long the wingmen held for a jet ahead taxiing in, s; the lead's stop's end.
    let mut held = 0.0;
    let mut stop_until = None;
    while w.t < 4000.0 && !parked(&w) {
        // The scripted lead: mode 9 once its engine runs, the route from the take-off point, home at the landing
        // waypoint (the 1998 brain's rules).
        let (fm, ap) = &mut w.jets[0];
        if ap.mode() == 0 && fm.engine_on() && !ap.landed {
            ap.set_mode(fm, 9);
        } else if ap.mode() == 9 && ap.stage().starts_with("take-off stage 3") {
            ap.wp_index = 1;
            ap.set_mode(fm, 7);
        } else if ap.mode() == 7 && ap.wp_index == 3 {
            ap.set_mode(fm, 8);
        }
        if lead_stops && ap.stage().starts_with("landing step 15 taxi point 3") && stop_until.is_none() {
            stop_until = Some(w.t + 240.0);
        }
        ap.hold = stop_until.is_some_and(|t| w.t < t);
        w.frame();
        if w.flight.members.iter().any(|m| m.order.hold) {
            held += w.dt;
        }
        for i in 0..4 {
            let (fm, ap) = &w.jets[i];
            let st = fm.state();
            if !ap.airborne && st.on_ground {
                rotation[i] = rotation[i].max(st.pitch.to_degrees());
            }
            if ap.airborne && st.on_ground && touchdown[i].is_none() {
                touchdown[i] = Some((st.pitch.to_degrees(), st.speed * 1.943844));
            }
            if ap.airborne && airborne[i].is_none() {
                airborne[i] = Some(w.t);
                // Off the runway the tower named: on its heading.
                let off = (st.heading.to_degrees() - rb.runway_deg + 540.0).rem_euclid(360.0) - 180.0;
                assert!(off.abs() < 10.0, "#{} lifted off {off:.1}° off runway {:.0}°", i + 1, rb.runway_deg);
            }
            if ap.landed && landed[i].is_none() {
                landed[i] = Some(w.t);
            }
            if i > 0 && ap.airborne && w.jets[0].1.mode() == 7 {
                least[i - 1] = least[i - 1].min(w.flight.member(i as u8 + 1).unwrap().slot_error);
            }
        }
        if ((w.t * 60.0).round() as u64).is_multiple_of(60 * 60) {
            let st: Vec<_> =
                w.jets.iter().map(|(fm, ap)| format!("{} {:.0} m/s", ap.stage(), fm.state().speed)).collect();
            println!("t {:.0}: {st:?}", w.t);
        }
    }
    println!("{ty}: airborne {airborne:?}\nlanded {landed:?}\nhighest pitch on the wheels at take-off {rotation:?}");
    println!("{ty}: pitch and speed at the touchdown {touchdown:?}");
    assert!(touchdown.iter().all(|t| t.is_some_and(|(p, _)| p < 15.0)), "touchdown {touchdown:?}");
    println!("{ty}: {:.2} µs per jet per frame (FM + autopilot + AI)", w.us_per_jet_frame());
    assert!(rotation.iter().all(|&p| p < 13.0), "take-off pitch on the wheels {rotation:?}");
    // The join-up calls "in position" (#4, airborne 110 s after the lead, is still about 10 km behind when this short
    // route turns home).
    for n in 2..=4u8 {
        let said = w.calls.iter().find(|(_, c)| c.from == n && c.id == "in_position").map(|(t, _)| *t);
        println!("#{n}: join-up least slot error {:.1} m, in position at {said:?}", least[n as usize - 2]);
        // (Into the wind each jet backtracks 3 km after the one ahead is airborne: only #2 joins up on this route.)
        let late = n == 4 || into_wind && n == 3;
        assert!(late || said.is_some_and(|t| t > airborne[n as usize - 1].unwrap()), "#{n} joined up, in position");
    }
    println!(
        "separation: ground {:.1} m (t {:.0} s, #{} and #{}), air {:.1} m (t {:.0} s, #{} and #{})",
        w.sep_ground,
        w.sep_ground_at.0,
        w.sep_ground_at.1,
        w.sep_ground_at.2,
        w.sep_air,
        w.sep_at.0,
        w.sep_at.1,
        w.sep_at.2
    );
    for (i, (fm, ap)) in w.jets.iter().enumerate() {
        let p = fm.state().position;
        let h = rb.hangars[i];
        let off = (p.x - h.x as f64).hypot(p.y - h.y as f64);
        let burst = fm.limits().map_or(0, |l| l.tyres_burst);
        println!(
            "#{}: {}, engine {}, {off:.0} m from its shelter, {burst} tyres burst",
            i + 1,
            ap.stage(),
            fm.engine_on()
        );
        assert!(ap.landed && !fm.engine_on() && off < 40.0, "#{} parked at its shelter", i + 1);
        assert_eq!(burst, 0, "#{}: tyres burst", i + 1);
    }
    let order = |t: [Option<f64>; 4]| t.windows(2).all(|p| p[0].unwrap() < p[1].unwrap());
    assert!(order(airborne), "take-off in order");
    assert!(order(landed), "landing in order");
    // The wingmen land some 15-75 s apart (SPACING's 30 s at the least on the way in; inferred), not a circuit apart.
    // (The taxi's corners at 12 kt, since 2026-11-29 the path followed on the pavement, put the take-offs up to 48 s
    // apart and #2 and #3 64 s apart on the way home at Ramon.)
    let gaps: Vec<f64> = landed[1..].windows(2).map(|p| p[1].unwrap() - p[0].unwrap()).collect();
    // (Into the wind the jets left 3 km of backtrack apart, so they come home farther apart: up to 65 s at Ramon.)
    let most = if into_wind { 90.0 } else { 75.0 };
    assert!(gaps.iter().all(|g| (15.0..most).contains(g)), "the wingmen's landings {gaps:?} s apart");
    // Nevatim's four shelters share one taxi-in path, where #4, swinging 40 m wide into its turn, came within 1 m of
    // #2 parked before the taxi slowed for its pivots (docs/ai.md §18.4).
    println!("held for a jet ahead taxiing in: {held:.0} s");
    assert!(w.sep_ground > 30.0, "ground separation {}", w.sep_ground);
    assert!(w.sep_air > 30.0, "air separation {}", w.sep_air);
    assert!(!lead_stops || held > 60.0, "the wingmen held behind the stopped lead");
    // The tower's landing calls to each AI jet, in order: cleared to land on the turn to final, taxi to parking after
    // the roll; none to the lead (the player, who asks the tower himself).
    let said = |n: u8, id: &str| w.calls.iter().find(|(_, c)| c.from == n && c.id == id).map(|(t, _)| *t);
    for n in 1..=4u8 {
        let (land, park) = (said(n, "tower_land"), said(n, "tower_park"));
        println!("#{n}: tower: cleared to land at {land:?}, taxi to parking at {park:?}");
        if n == 1 {
            assert!(land.is_none() && park.is_none(), "no tower call to the player");
        } else {
            let landed = landed[n as usize - 1].unwrap();
            // (The turn to final is 7.4 km out at 87.5 m/s, about 85 s, then the roll: 105-120 s.)
            assert!(land.is_some_and(|t| t < landed && t > landed - 150.0), "#{n} cleared to land on its final");
            assert!(park.is_some_and(|t| t >= landed && t < landed + 2.0), "#{n} taxi to parking after its roll");
        }
    }
}

#[test]
fn pairs_take_off_at_ramon() {
    pairs_take_off_at("Ramon");
}

#[test]
fn pairs_take_off_at_nevatim() {
    pairs_take_off_at("Nevatim");
}

/// Scramble's runway start (`free_combat::runway_start`): the flight lined up in pairs with the engines running. The lead
/// (the player) rolls at full power and stays on the runway; #2 rolls once it has moved 150 m, not once it is airborne.
#[test]
fn a_runway_starts_wingman_rolls_behind_the_lead() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    for base in bases.iter().filter(|b| ["Ramon", "Nevatim", "Hatzerim", "TelNof"].contains(&b.name.as_str())) {
        let l = Vec3::new(base.lineup[0] as f64, base.lineup[1] as f64, base.lineup[2] as f64);
        let at = iaf_ai::free_combat::runway_start(l, base.runway_deg as f64, 4);
        let starts = [0, 1, 2, 3].map(|i| (Vec3::new(at[i][0], at[i][1], l[2]), at[i][2] as f32));
        let mut w = World::new(&dir, starts, 0.0, false, base.lineup[2]);
        for (fm, ap) in &mut w.jets {
            fm.set_engine_on(true);
            ap.route = vec![Waypoint { x: l[0], y: l[1] + 30_000.0, z: l[2] + 3000.0, t: 0.0, action: 3 }];
        }
        w.flight.pairs(true);
        w.run(3.0);
        assert!(w.jets[1].0.state().speed < 1.0, "{}: #2 waits for the lead", base.name);
        let mut c = w.jets[0].0.controls();
        (c.throttle, c.brakes) = (1.0, false);
        w.jets[0].0.set_controls(c);
        w.jets[0].0.set_switch("parking_brake", 0);
        let rolls = w.until(20.0, &|w| w.jets[1].0.state().speed > 20.0);
        let lead = w.jets[0].0.state();
        println!("{}: #2 rolls {rolls:?} s after the lead ({:.0} m/s)", base.name, lead.speed);
        assert!(rolls.is_some() && lead.on_ground, "{}: #2 rolls while the lead is on the runway", base.name);
    }
}

/// The four Sufas take off in pairs ([`Flight::pairs`]): #2 lines up beside #1 (the scripted lead, as the player,
/// waits for it), #4 beside #3 (the AI element lead waits for it), each wingman rolls with its lead; then the join-up.
fn pairs_take_off_at(base: &str) {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    autopilot::reset_hangars();
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let rb = bases.iter().find(|b| b.name == base).unwrap().clone();
    let z = rb.lineup[2];
    let l = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, z as f64);
    let (s, c) = (rb.runway_deg as f64).to_radians().sin_cos();
    let at = |along: f64, up: f64| Vec3::new(l[0] + along * s, l[1] + along * c, l[2] + up);
    let shelter = |h: usize| {
        let p = rb.hangars[h];
        (Vec3::new(p.x as f64, p.y as f64, z as f64), p.hdg.to_degrees())
    };
    let mut w = World::new(&dir, [shelter(0), shelter(1), shelter(2), shelter(3)], 0.0, false, z);
    let wp = |p: Vec3, action: i32| Waypoint { x: p[0], y: p[1], z: p[2], t: 0.0, action };
    let route = vec![wp(at(15_000.0, 1500.0), 2), wp(at(60_000.0, 2500.0), 3), wp(at(120_000.0, 2500.0), 3)];
    for (fm, ap) in &mut w.jets {
        ap.route = route.clone();
        fm.set_stores(2000.0, 0.0, 0.0);
    }
    w.flight.pairs(true);
    w.flight.start_up(0.0);
    w.jets[0].0.start_engine();
    let mut airborne = [None; 4];
    let mut rolled = [None; 4];
    // The least distance between the mates of each pair from the roll to 30 s after both are up, and the least
    // between any jets of the two pairs, m.
    let (mut mates, mut others) = ([f64::MAX; 2], f64::MAX);
    let mut lined_up = [None; 4];
    let mut abreast = [None; 2];
    while w.t < 1000.0 && w.flight.members.iter().skip(1).any(|m| !m.airborne || m.slot_error > 50.0) {
        let lead_waits = w.jets[1].1.phase().is_none_or(|p| p < 1);
        let (fm, ap) = &mut w.jets[0];
        if ap.mode() == 0 && fm.engine_on() {
            ap.set_mode(fm, 9);
        } else if ap.mode() == 9 && ap.stage().starts_with("take-off stage 3") {
            ap.wp_index = 1;
            ap.set_mode(fm, 7);
        }
        // The player waits on the runway for #2 beside him, then rolls at military power.
        ap.hold = ap.mode() == 9 && ap.phase() == Some(1) && lead_waits;
        ap.pair_lead = true;
        w.frame();
        for i in 0..4 {
            let (fm, ap) = &w.jets[i];
            let st = fm.state();
            if ap.mode() == 9 && ap.phase() == Some(1) && lined_up[i].is_none() {
                lined_up[i] = Some(w.t);
            }
            if ap.mode() == 9 && ap.phase() == Some(1) && st.speed > 20.0 && rolled[i].is_none() {
                rolled[i] = Some(w.t);
            }
            if rolled[i].is_some() && !st.on_ground && airborne[i].is_none() {
                airborne[i] = Some(w.t);
                // Each wingman where its lead is at the lead's lift-off.
                if i % 2 == 0 {
                    abreast[i / 2] = Some(w.jets[i + 1].0.state().position - st.position);
                }
            }
            assert_eq!(fm.limits().map_or(0, |l| l.tyres_burst), 0, "#{}: tyres burst", i + 1);
        }
        if ((w.t * 60.0).round() as u64).is_multiple_of(60 * 20) {
            let st: Vec<_> = (w.jets.iter().zip(&w.flight.members))
                .map(|((fm, ap), m)| format!("{} {:.0} m/s slot {:.0} m", ap.stage(), fm.state().speed, m.slot_error))
                .collect();
            println!("t {:.0}: {st:?}", w.t);
        }
        for (k, p) in [(0, 1), (2, 3)].into_iter().enumerate() {
            let up = airborne[p.0].zip(airborne[p.1]).map(|(a, b)| a.max(b));
            if rolled[p.0].is_some() && up.is_none_or(|t| w.t < t + 30.0) {
                let d = w.jets[p.0].0.state().position.distance(w.jets[p.1].0.state().position);
                mates[k] = mates[k].min(d);
            }
        }
        for i in 0..2 {
            for j in 2..4 {
                others = others.min(w.jets[i].0.state().position.distance(w.jets[j].0.state().position));
            }
        }
    }
    let beside = |i: usize, _: usize| {
        let d: Vec3 = abreast[i / 2].unwrap();
        (d[0] * c - d[1] * s, d[0] * s + d[1] * c)
    };
    println!("pairs at {base}: lined up {lined_up:?}\nrolled {rolled:?}\nairborne {airborne:?}");
    println!(
        "at the lead's lift-off #2 {:?} (right, ahead m) of #1, #4 {:?} of #3; least between mates {mates:?} m, between the pairs \
         {others:.0} m; air separation {:.1} m (t {:.0} s, #{} and #{})",
        beside(0, 1),
        beside(2, 3),
        w.sep_air,
        w.sep_at.0,
        w.sep_at.1,
        w.sep_at.2
    );
    for n in 2..=4u8 {
        let m = w.flight.member(n).unwrap();
        println!("#{n}: {} slot error {:.0} m", w.jets[n as usize - 1].1.stage(), m.slot_error);
        assert!(m.airborne && m.slot_error < 50.0, "#{n} joined up");
    }
    for (k, (a, b)) in [(0, 1), (2, 3)].into_iter().enumerate() {
        let (right, ahead) = beside(a, b);
        assert!(
            right.abs() > 10.0 && right.abs() < 25.0 && ahead.abs() < 60.0,
            "#{} beside #{} at the lift-off",
            b + 1,
            a + 1
        );
        let (ra, rb) = (rolled[a].unwrap(), rolled[b].unwrap());
        assert!((rb - ra).abs() < 3.0, "#{} rolled with #{} ({ra:.1}, {rb:.1} s)", b + 1, a + 1);
        let (ua, ub) = (airborne[a].unwrap(), airborne[b].unwrap());
        assert!((ub - ua).abs() < 6.0, "#{} up with #{} ({ua:.1}, {ub:.1} s)", b + 1, a + 1);
        // (The F-16's span is 9.45 m: their tips a metre apart at the least, as in a formation take-off.)
        assert!(mates[k] > 10.5, "pair {k}: mates {:.1} m apart", mates[k]);
    }
    // The second pair rolls after the first has left the runway's end (inferred: 20 s at least).
    assert!(rolled[2].unwrap() > rolled[0].unwrap() + 20.0, "the second pair after the first");
    assert!(others > 30.0, "the pairs {others:.0} m apart");
}

#[test]
fn a_lead_landing_away_from_home() {
    // The flight's home is Nevatim, but the lead lands at Ramon, its gear down late: the sequence starts with the lead
    // low on final; the wingmen not yet sent home hold where they are until their turn, and all land at Ramon.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    autopilot::reset_hangars();
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let base = |name: &str| bases.iter().find(|b| b.name == name).unwrap().clone();
    let (rb, nb) = (base("Ramon"), base("Nevatim"));
    let z = rb.lineup[2];
    let l = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, z as f64);
    let (s, c) = (rb.runway_deg as f64).to_radians().sin_cos();
    let at = |along: f64, up: f64| Vec3::new(l[0] + along * s, l[1] + along * c, l[2] + up);
    let start = |n: usize| {
        let o = if n == 0 { [0.0; 3] } else { SHAPES[0].1[n - 1] };
        let p = at(-40_000.0 + o[0] as f64, 2500.0);
        (Vec3::new(p[0] + o[1] as f64 * c, p[1] - o[1] as f64 * s, p[2]), rb.runway_deg.to_degrees())
    };
    let mut w = World::new(&dir, [start(0), start(1), start(2), start(3)], 205.889, true, z);
    let wp = |p: Vec3| Waypoint { x: p[0], y: p[1], z: p[2], t: 0.0, action: 7 };
    w.jets[0].1.route = vec![wp(Vec3::new(nb.lineup[0] as f64, nb.lineup[1] as f64, nb.lineup[2] as f64 + 1500.0))];
    w.flight = Flight::default();
    for (i, (fm, ap)) in w.jets.iter_mut().enumerate() {
        w.flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    for (_, ap) in &mut w.jets {
        ap.route = vec![wp(at(-15_000.0, 1500.0))];
    }
    let (fm, ap) = &mut w.jets[0];
    ap.set_mode(fm, 8);
    let mut landed = [None; 4];
    let mut held = [false; 4];
    while w.t < 3000.0 && !w.jets.iter().all(|(fm, ap)| ap.landed && !fm.engine_on()) {
        w.frame();
        for i in 0..4 {
            let ap = &w.jets[i].1;
            held[i] |= ap.mode() == 10;
            if ap.landed && landed[i].is_none() {
                landed[i] = Some(w.t);
            }
        }
    }
    println!(
        "landed {landed:?}, held {held:?}; air separation {:.1} m (t {:.0} s, #{} and #{})",
        w.sep_air, w.sep_at.0, w.sep_at.1, w.sep_at.2
    );
    for (i, (fm, ap)) in w.jets.iter().enumerate() {
        let p = fm.state().position;
        let d = (p.x - l[0]).hypot(p.y - l[1]);
        println!("#{}: {}, engine {}, {d:.0} m from Ramon's lineup", i + 1, ap.stage(), fm.engine_on());
        assert!(ap.landed && !fm.engine_on() && d < 5000.0, "#{} landed at Ramon", i + 1);
    }
    assert!(landed.windows(2).all(|p| p[0].unwrap() < p[1].unwrap()), "landing in order");
    assert!(held[3], "#4 held until its turn");
    assert!(w.sep_air > 30.0, "air separation {}", w.sep_air);
}

/// The worst slot error of wingman `n` over `seconds`, m.
fn worst_of(w: &mut World, n: u8, seconds: f64) -> f32 {
    let mut worst: f32 = 0.0;
    for _ in 0..(seconds / w.dt) as usize {
        w.frame();
        worst = worst.max(w.flight.member(n).map_or(0.0, |m| m.slot_error));
    }
    worst
}

#[test]
fn elements_split_and_regroup() {
    // Two elements: #2 on #1, #4 on #3 (#4's slot relative to #3); the lead splits element 2 to its own target in the
    // same area, element 2 circles it with #4 on #3 while #2 stays on #1, then regroups (ai-plan F12).
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    assert_eq!([2, 3, 4].map(|n| w.flight.leader(n)), [1, 1, 1], "in the shape each on the lead (#4 on #3's slot)");
    // Too far for one area: unable, no task.
    let p = w.jets[0].0.ap_view().pos;
    let t0 = w.t;
    assert!(w.flight.split(w.t, p + Vec3::new(80_000.0, 0.0, 0.0)));
    w.run(2.0);
    assert!(w.said(3, "unable").is_some_and(|t| t >= t0) && w.flight.member(3).unwrap().task.is_none());
    // No SPI (the host's point at infinity): unable too.
    let t0 = w.t;
    assert!(w.flight.split(w.t, Vec3::new(f64::INFINITY, f64::INFINITY, f64::INFINITY)));
    w.run(2.0);
    assert!(w.said(3, "unable").is_some_and(|t| t >= t0) && w.flight.member(3).unwrap().task.is_none());
    // Target B 12 km ahead and 6 km right of the lead.
    let b = p + Vec3::new(6_000.0, 12_000.0, -2000.0);
    let t0 = w.t;
    assert!(w.flight.split(w.t, b));
    let near = |w: &World| {
        let q = w.jets[2].0.ap_view().pos;
        (q[0] - b[0]).hypot(q[1] - b[1]) < 4000.0
    };
    let there = w.until(200.0, &near);
    assert_eq!([2, 4].map(|n| w.flight.leader(n)), [1, 3], "#4 on #3 on its task");
    let (two, four) = (worst_of(&mut w, 2, 60.0), worst_of(&mut w, 4, 60.0));
    let q = w.jets[2].0.ap_view().pos;
    println!(
        "split: #3 at B after {there:?} s, {:.0} m from it a minute on, at {:.0} m; #2 on #1 worst {two:.1} m, #4 on #3 \
         worst {four:.1} m; #1 {:.0} m from B",
        (q[0] - b[0]).hypot(q[1] - b[1]),
        q[2],
        w.jets[0].0.ap_view().pos.distance(b)
    );
    assert!(w.said(3, "ack").is_some_and(|t| t >= t0) && w.said(4, "ack").is_some_and(|t| t >= t0));
    assert!(there.is_some(), "#3 at its target");
    assert!((q[0] - b[0]).hypot(q[1] - b[1]) < 10_000.0, "#3 circles its target");
    assert!((q[2] - 3000.0).abs() < 300.0, "at its height ({:.0} m)", q[2]);
    assert!(two <= 30.0, "#2 on #1 {two}");
    assert!(four <= 120.0, "#4 on #3 in its turns {four}");
    // Regroup.
    let t0 = w.t;
    assert!(w.flight.command(w.t, 0, "regroup"));
    // (Element 2 catches up 20–30 km at the slot loop's 60 m/s overtake.)
    let back = w.until(900.0, &|w| [3, 4].iter().all(|&n| w.said(n, "in_position").is_some_and(|t| t > t0)));
    println!("regroup: in position after {back:?} s; separation {:.1} m", w.sep_air);
    assert!(back.is_some(), "regrouped");
    assert!(w.flight.member(3).unwrap().task.is_none());
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
    // #3 lost: #4 flies on #1.
    w.alive[2] = false;
    w.run(2.0);
    assert_eq!(w.flight.leader(4), 1);
}

#[test]
fn reactions_to_locks_launches_and_awacs() {
    // A lock from the ground on #2, an infrared missile at #3: each calls and defends (the beam, the break into the
    // missile), #3 with its flares (a lock alone takes no chaff; a radar missile one at its cue, then inside ecm.rs
    // WINDOW_S), #3's mate #4 calls the break, each rejoins when clear. An AWACS call ahead is reported by #2.
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    let t0 = w.t;
    assert_eq!(w.flight.awacs(w.t, 0.0, 25.0, true), 2, "#2 holds a contact ahead");
    assert_eq!(w.flight.awacs(w.t, 180.0, 25.0, true), 0, "none behind");
    assert_eq!(w.flight.awacs(w.t, 0.0, 25.0, false), 0, "no report for friendlies");
    // A lock on #2 from a radar 30 km ahead-right: the beam is 45° left of the track (north).
    let p = w.jets[1].0.ap_view().pos;
    let radar = Threat {
        pos: p + Vec3::new(21_000.0, 21_000.0, -3000.0),
        vel: Vec3::ZERO,
        launch: false,
        ir: false,
        ground: true,
    };
    w.flight.threat(2, Some(radar));
    let mut chaff = false;
    let mut steer = false;
    for _ in 0..(20.0 / w.dt) as usize {
        w.frame();
        chaff |= w.flight.member(2).unwrap().order.decoy == Some(Decoy::Chaff);
        steer |= w.jets[1].1.mode() == MODE_STEER;
    }
    // The radar off #2's track, deg.
    let v = w.jets[1].0.ap_view();
    let d = radar.pos - v.pos;
    let off = (v.vel[0] * d[1] - v.vel[1] * d[0]).atan2(v.vel[0] * d[0] + v.vel[1] * d[1]).to_degrees();
    let mud = w.said(2, "mud").map(|t| t - t0);
    println!("lock on #2: mud after {mud:?} s, chaff {chaff}, the radar {off:.0}° off the track");
    assert!(mud.is_some_and(|t| t <= 1.6), "#2 calls the lock");
    assert!(!chaff && steer, "#2 defends, no chaff against a lock");
    assert!((off.abs() - 90.0).abs() < 20.0, "#2 beams the radar ({off:.0}°)");
    // The radar's missile at #2, 30 km and some 35 s out: one chaff at the launch's cue (cmds.rs AUTO), then none
    // while it is outside the window.
    let vel = (v.pos - radar.pos).try_normalize().unwrap() * 850.0;
    w.flight.threat(2, Some(Threat { vel, launch: true, ..radar }));
    // (The order stands for one decision, DECIDE_S: its frames count once.)
    let (mut cued, mut was) = (0, false);
    for _ in 0..(5.0 / w.dt) as usize {
        w.frame();
        let now = w.flight.member(2).unwrap().order.decoy == Some(Decoy::Chaff);
        cued += (now && !was) as u32;
        was = now;
    }
    assert_eq!(cued, 1, "#2's chaff at the launch's cue");
    w.flight.threat(2, Some(radar));
    // An infrared missile at #3 from behind-left, 2.8 km and 4 s out: the break into it (left), flares at military
    // power, #4 calls it.
    let t1 = w.t;
    let q = w.jets[2].0.ap_view().pos;
    let at = q + Vec3::new(-2000.0, -2000.0, 0.0);
    let vel = (q - at).try_normalize().unwrap() * 850.0;
    w.flight.threat(3, Some(Threat { pos: at, vel, launch: true, ir: true, ground: false }));
    let (mut flares, mut g, mut thr) = (false, 0f32, 0f32);
    for _ in 0..(12.0 / w.dt) as usize {
        w.frame();
        flares |= w.flight.member(3).unwrap().order.decoy == Some(Decoy::Flare);
        if w.flight.member(3).unwrap().defending {
            g = g.max(w.jets[2].0.state().g);
            thr = thr.max(w.jets[2].0.controls().throttle);
        }
    }
    println!(
        "launch at #3: defending {:?}, #4 {:?}, flares {flares}, up to {g:.1} g, throttle at most {thr:.2}",
        w.said(3, "defending").map(|t| t - t1),
        w.said(4, "break_left").map(|t| t - t1)
    );
    assert!(w.said(3, "defending").is_some_and(|t| t >= t1), "#3 calls defending");
    assert!(w.said(4, "break_left").is_some_and(|t| t >= t1), "#4 calls the break");
    assert!(flares && g > 4.0 && thr <= 0.74, "flares, above 4 g, no afterburner");
    // Clear: both rejoin.
    let t2 = w.t;
    w.flight.threat(2, None);
    w.flight.threat(3, None);
    let back = w.until(400.0, &|w| [2, 3].iter().all(|&n| w.said(n, "in_position").is_some_and(|t| t > t2)));
    println!("clear: in position after {back:?} s; separation {:.1} m", w.sep_air);
    assert!(back.is_some(), "rejoined");
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
}

#[test]
fn engage_my_target_and_rejoin() {
    // "Engage my target" to the flight: #2 and #3 fly at the target, #4 stays on #3; with no target each says
    // "unable"; the target gone, they rejoin and call "in position".
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    let t0 = w.t;
    assert_eq!(w.flight.engage(w.t, 2, None), Some(false));
    w.run(2.0);
    assert!(w.said(2, "unable").is_some_and(|t| t >= t0) && w.flight.member(2).unwrap().tactic == Tactic::None);
    // A target 20 km ahead and 5 km left of the lead.
    let p = w.jets[0].0.ap_view().pos;
    let at = p + Vec3::new(-5_000.0, 20_000.0, 0.0);
    let t0 = w.t;
    // The host's weapons: a missile left (wing_battle.rs fights with them).
    for n in 2..=4 {
        w.flight.weapons(n, (40_000.0, 2_000.0), true, false);
    }
    w.flight.bandits(vec![Bandit::new(7, Bogey { pos: at, vel: Vec3::ZERO }, 0.0)]);
    assert_eq!(w.flight.engage(w.t, 0, Some(7)), Some(true));
    let flat = |w: &World, j: usize| {
        let q = w.jets[j].0.ap_view().pos;
        (q[0] - at[0]).hypot(q[1] - at[1])
    };
    let (d2, d3) = (flat(&w, 1), flat(&w, 2));
    w.run(30.0);
    println!("engage: #2 {d2:.0} → {:.0} m, #3 {d3:.0} → {:.0} m from the target", flat(&w, 1), flat(&w, 2));
    assert!([2, 3, 4].iter().all(|&n| w.said(n, "ack").is_some_and(|t| t >= t0)));
    let tactic = |n: u8| w.flight.member(n).unwrap().tactic;
    assert!(tactic(2) == Tactic::Engage && tactic(3) == Tactic::Engage);
    assert!(tactic(4) == Tactic::None && w.flight.leader(4) == 3, "#4 on #3");
    assert!(flat(&w, 1) < d2 - 3_000.0 && flat(&w, 2) < d3 - 3_000.0, "both close on the target");
    // The target gone: back in the shape.
    let t0 = w.t;
    w.flight.bandits(Vec::new());
    let back = w.until(600.0, &|w| [2, 3].iter().all(|&n| w.said(n, "in_position").is_some_and(|t| t > t0)));
    println!("engage: rejoined after {back:?} s; separation {:.1} m", w.sep_air);
    assert!(back.is_some() && w.flight.member(2).unwrap().task.is_none());
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
}

/// The close shapes changed in the lead's continuous 45° bank turn, as test_four_ship does in the game's: each wingman
/// calls "in position", then within 60 s all are within 60 m of their slots and stay so for 20 s (the turn's
/// tolerance there; a wingman pulled away by the collision avoidance in the change takes that long to come back, as
/// a real one drifts too).
#[test]
fn close_shapes_changed_in_a_turn() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    // Every 10 s the lead turns toward the point 90° right of its track.
    let turn = |w: &mut World| {
        let v = w.jets[0].0.ap_view();
        let (p, d) = (v.pos, v.vel.try_normalize().unwrap());
        w.lead_to(Vec3::new(p[0] + d[1] * 30_000.0, p[1] - d[0] * 30_000.0, 3000.0));
    };
    turn(&mut w);
    w.run(30.0);
    for id in ["diamond", "vic", "delta", "echelon_left", "echelon_right", "fingertip"] {
        let t0 = w.t;
        assert!(w.flight.command(w.t, 0, id));
        // In position (s after the command); all within 60 m since (s); held 20 s (s after "in position").
        let (mut said, mut since, mut held, mut worst) = (None, None, None, 0f32);
        while w.t - t0 < 300.0 && held.is_none() {
            w.frame();
            if (((w.t - t0) / w.dt).round() as usize).is_multiple_of(600) {
                turn(&mut w);
            }
            let e = (2..=4).map(|n| w.flight.member(n).unwrap().slot_error).fold(0.0, f32::max);
            if said.is_none() && (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)) {
                said = Some(w.t - t0);
            } else if let Some(s) = said {
                worst = worst.max(e);
                since = if e < 60.0 { since.or(Some(w.t)) } else { None };
                if since.is_some_and(|b| w.t - b >= 20.0) {
                    held = Some(w.t - t0 - s);
                }
            }
        }
        println!(
            "{id} in the turn: in position after {said:?} s, held 20 s within 60 m {held:?} s later (worst {worst:.0} m)"
        );
        assert!(said.is_some() && held.is_some_and(|h| h <= 80.0), "{id}: {said:?} {held:?}");
    }
    assert!(w.sep_air > 30.0, "separation {}", w.sep_air);
}

/// Shape changes in the player's turn (its autopilot on ALT HOLD and HDG SEL, up to 30° of bank either way), at 180 to
/// 230 m/s, 0.1 s and 1/60 s frames: each wingman, once it has said "in position", holds within 60 m of its slot for
/// 20 s by 80 s, and no two jets come within 50 m. By default the starts whose wingmen left their slots when the
/// collision avoidance looked 4 s ahead ([`shape_change`]'s numbers); `SHAPE_STARTS` sets a number of delta to
/// echelon left and of every close shape to every other (a sweep), from `SHAPE_FROM` on.
#[test]
fn shape_changes_settle_in_a_turn() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let env = |k: &str| std::env::var(k).ok().and_then(|s| s.parse::<usize>().ok());
    let starts: Vec<(usize, bool)> = match env("SHAPE_STARTS") {
        Some(n) => {
            let from = env("SHAPE_FROM").unwrap_or(0);
            (from..from + n).flat_map(|i| [(i, false), (i, true)]).collect()
        }
        None => {
            [(24, false), (39, false), (114, false), (156, false), (162, false), (203, false), (100, true), (421, true)]
                .to_vec()
        }
    };
    let (next, bad) = (std::sync::atomic::AtomicUsize::new(0), std::sync::Mutex::new(Vec::new()));
    std::thread::scope(|s| {
        for _ in 0..4 {
            s.spawn(|| {
                while let Some(&(i, pairs)) = starts.get(next.fetch_add(1, std::sync::atomic::Ordering::Relaxed)) {
                    let (ok, line) = shape_change(&dir, i, pairs);
                    println!("{line}");
                    if !ok {
                        bad.lock().unwrap().push(line);
                    }
                }
            });
        }
    });
    let bad = bad.into_inner().unwrap();
    println!("{} of {} shape changes bad", bad.len(), starts.len());
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

/// Start `i` of [`shape_changes_settle_in_a_turn`]: delta to echelon left, or with `pairs` the `i`-th change of one close
/// shape to another; whether it settled, and how.
fn shape_change(dir: &Path, i: usize, pairs: bool) -> (bool, String) {
    let r = |k: u32| ((i as f64 * 12.9898 + k as f64 * 78.233).sin() * 43758.5453).rem_euclid(1.0);
    let close: Vec<_> = SHAPES.iter().map(|s| s.0).filter(|s| !["line_abreast", "trail"].contains(s)).collect();
    let k = i % 30;
    let (from, to) = if pairs { (close[k / 5], close[(k / 5 + 1 + k % 5) % 6]) } else { ("delta", "echelon_left") };
    let bug = [15.0, 22.0, 30.0, 30.0][(r(1) * 4.0) as usize] * if r(0) < 0.5 { -1.0 } else { 1.0 };
    let (speed, delay) = (180.0 + 50.0 * r(2), 30.0 * r(3));
    let mut w = airborne(dir, 0.0);
    (w.dt, w.lead_steps) = if i % 3 < 2 { (0.1, 4) } else { (DT, 1) };
    w.lead_speed = Some(speed);
    let run = |w: &mut World, s: f64| {
        for _ in 0..(s / w.dt).round() as usize {
            let Fm::SixDof(l) = &mut w.jets[0].0 else { unreachable!() };
            l.ap_panel.hdg_bug = Some((l.state().heading.to_degrees() as f64 + bug).rem_euclid(360.0));
            w.frame();
        }
    };
    if let Fm::SixDof(l) = &mut w.jets[0].0 {
        l.ap_switch(1, HDG_SEL).unwrap();
        l.ap_switch(0, ALT_HOLD).unwrap();
    }
    run(&mut w, 40.0);
    assert!(w.flight.command(w.t, 0, from));
    run(&mut w, 60.0 + delay);
    let t0 = w.t;
    assert!(w.flight.command(w.t, 0, to));
    w.sep_air = f64::MAX;
    let (mut said, mut since, mut held, mut worst) = (None, None, None, 0f32);
    while w.t - t0 < 380.0 && held.is_none() {
        let tick = w.dt;
        run(&mut w, tick);
        let e = (2..=4).map(|n| w.flight.member(n).unwrap().slot_error).fold(0.0, f32::max);
        if said.is_none() && (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)) {
            said = Some(w.t);
        }
        if let Some(s) = said {
            worst = worst.max(e);
            since = if e < 60.0 { since.or(Some(w.t)) } else { None };
            held = since.filter(|b| w.t - b >= 20.0).map(|_| w.t - s);
        }
    }
    let ok = held.is_some_and(|h| h <= 80.0) && w.sep_air > 50.0;
    let line = format!(
        "{} {i} {from} to {to}: bug {bug}°, {speed:.0} m/s, {:.3} s frames: in position after {:.0?} s, held {held:.0?} s \
         later, worst {worst:.0} m, nearest jets {:.1} m",
        if ok { "ok" } else { "BAD" },
        w.dt,
        said.map(|t| t - t0),
        w.sep_air
    );
    (ok, line)
}

/// Close up, step by step to the parade spacing (flight.rs `CLOSE_STEPS`), level and in another close shape; in the
/// lead's 45° bank turn, past the parade's 30°, the flight holds the close step (`PARADE_LOOSE`); then spread out back
/// to the standard. Each step answered, in position and held; no two jets nearer than 12 m (centres: an F-16's span is
/// 10 m; the tight slots are 17 m apart). "Unable" past the last step, in line abreast, and to one jet.
#[test]
fn close_up_and_spread_out() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let mut w = airborne(&dir, 0.0);
    w.run(30.0);
    let answered = |w: &mut World, to: u8, cmd: &str, id: &str| {
        let t0 = w.t;
        w.flight.command(w.t, to, cmd);
        w.run(3.0);
        (2..=4).all(|n| w.said(n, id).is_some_and(|t| t > t0))
    };
    let step = |w: &mut World, cmd: &str, want: usize| {
        let t0 = w.t;
        assert!(answered(w, 0, cmd, "ack"), "{cmd}: acknowledged");
        assert_eq!(w.flight.close_step(), want, "{cmd}");
        let took = w.until(120.0, &|w| (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)));
        w.run(20.0);
        w.sep_air = f64::MAX;
        let held = w.worst(30.0, &|_| true);
        println!(
            "{cmd} to step {want}: in position after {took:?} s, worst slot error {held:.1} m, nearest {:.1} m",
            w.sep_air
        );
        // (The slot error allowed: a quarter of the step's spacing, at least 5 m.)
        let allowed = (60.0 * CLOSE_STEPS[want] / 4.0).max(5.0);
        assert!(took.is_some() && held <= allowed, "{cmd} to {want}: {took:?} {held}");
        w.sep_air
    };
    w.flight.command(w.t, 2, "close_up");
    w.run(3.0);
    assert!(w.said(2, "unable").is_some(), "to one jet: unable");
    assert_eq!(w.flight.close_step(), 0);
    step(&mut w, "close_up", 1);
    let tight = step(&mut w, "close_up", 2);
    assert!(answered(&mut w, 0, "close_up", "unable"), "past the tight step: unable");
    // The 45° bank turn, past the parade's 30°: the flight loosens to the close step and holds it.
    w.sep_air = f64::MAX;
    let p = w.jets[0].0.ap_view().pos;
    w.lead_to(Vec3::new(p[0] - 60_000.0, p[1] - 30_000.0, 3000.0));
    let banked = |w: &World| w.jets[0].0.ap_view().att.roll.abs() > 40f32.to_radians();
    w.until(30.0, &banked);
    w.run(15.0);
    let held = w.flight.held_step();
    let turn = w.worst(20.0, &banked);
    let turn_sep = w.sep_air;
    println!("tight, 45° bank turn: held step {held}, worst slot error {turn:.1} m, nearest {turn_sep:.1} m");
    assert_eq!(held, 1, "the 45° bank turn: loosened to close");
    // Level again, a close shape at the tight step.
    w.lead_to(Vec3::new(p[0] - 400_000.0, p[1] - 30_000.0, 3000.0));
    w.run(40.0);
    let t0 = w.t;
    assert!(w.flight.command(w.t, 0, "diamond"));
    let took = w.until(200.0, &|w| (2..=4).all(|n| w.said(n, "in_position").is_some_and(|t| t > t0)));
    w.run(20.0);
    w.sep_air = f64::MAX;
    let diamond = w.worst(30.0, &|_| true);
    println!(
        "tight diamond: in position after {took:?} s, worst slot error {diamond:.1} m, nearest {:.1} m",
        w.sep_air
    );
    assert!(took.is_some() && diamond <= 5.0, "tight diamond {took:?} {diamond}");
    let diamond_sep = w.sep_air;
    step(&mut w, "spread_out", 1);
    step(&mut w, "spread_out", 0);
    assert!(answered(&mut w, 0, "spread_out", "unable"), "at the standard: unable");
    assert!(w.flight.command(w.t, 0, "line_abreast"));
    w.run(5.0);
    assert!(answered(&mut w, 0, "close_up", "unable"), "line abreast: unable");
    assert!(turn <= 60.0 * CLOSE_STEPS[1] / 4.0, "the turn, close: {turn}");
    for sep in [tight, turn_sep, diamond_sep] {
        assert!(sep > 12.0, "tight: jets {sep:.1} m apart");
    }
}

/// The tight four-ship (flight.rs `PARADE_LOOSE`): the lead's sharp roll to 40° of bank and a 6 s pull (the player's
/// break, _close_up_shot.gd's) loosens the flight to the close step at once; each wingman no further off its slot than
/// the slot moved (tight to close) and 25 m, no two jets nearer than 12 m; level again, it closes back up to the tight
/// slots. (Without the loosening, the break threw the wingmen about 100 m out, 24 Nov 2026.)
#[test]
fn tight_flight_loosens_in_a_sharp_roll() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let faults: Vec<String> = ["F-16I", "F-35I"].iter().filter_map(|ty| tight_break(&dir, ty).err()).collect();
    assert!(faults.is_empty(), "{}", faults.join("; "));
}

/// [`tight_flight_loosens_in_a_sharp_roll`] with four jets of type `ty`: Err names what failed.
fn tight_break(dir: &Path, ty: &str) -> Result<(), String> {
    let mut w = airborne_of(dir, ty, 0.0);
    w.run(30.0);
    for _ in 0..2 {
        w.flight.command(w.t, 0, "close_up");
        w.run(40.0);
    }
    assert_eq!((w.flight.close_step(), w.flight.held_step()), (2, 2));
    let tight = w.worst(10.0, &|_| true);
    w.sep_air = f64::MAX;
    // Each wingman's worst slot error over the break, m; whether the flight loosened.
    let mut worst = [0f32; 3];
    let mut loosened = false;
    let track = |w: &World, worst: &mut [f32; 3], loosened: &mut bool| {
        *loosened |= w.flight.held_step() == 1;
        for m in w.flight.members.iter().filter(|m| m.number != 1) {
            let e = &mut worst[m.number as usize - 2];
            *e = e.max(m.slot_error);
        }
    };
    w.lead_stick = Some((0.3, 0.0));
    let t0 = w.t;
    while w.jets[0].0.ap_view().att.roll.abs() < 40f32.to_radians() && w.t - t0 < 4.0 {
        w.frame();
        track(&w, &mut worst, &mut loosened);
    }
    w.lead_stick = Some((0.0, 0.2));
    for _ in 0..(6.0 / DT) as usize {
        w.frame();
        track(&w, &mut worst, &mut loosened);
    }
    let g = w.jets[0].0.state().g;
    let p = w.jets[0].0.ap_view().pos;
    let h = w.jets[0].0.ap_view().att.heading as f64;
    w.lead_stick = None;
    w.lead_to(Vec3::new(p[0] + h.sin() * 400_000.0, p[1] + h.cos() * 400_000.0, 3000.0));
    let back = w.until(120.0, &|w| {
        let lv = w.jets[0].0.ap_view();
        lv.att.roll.abs() < 5f32.to_radians() && w.flight.held_step() == 2
    });
    let sep = w.sep_air;
    w.run(30.0);
    let after = w.worst(20.0, &|_| true);
    println!(
        "{ty}: tight {tight:.1} m; the break (lead {g:.1} g): loosened {loosened}, worst {worst:.1?} m, nearest {sep:.1} m; \
         tight again after {back:?} s, worst {after:.1} m"
    );
    let mut faults = Vec::new();
    if !loosened {
        faults.push(format!("{ty}: the break did not loosen the flight"));
    }
    for (i, e) in worst.into_iter().enumerate() {
        let s = SHAPES[0].1[i];
        let moved = s[0].hypot(s[1]) * (CLOSE_STEPS[1] - CLOSE_STEPS[2]);
        if e > moved + 25.0 {
            faults.push(format!("{ty}, the break: #{} {e:.1} m off its slot (moved {moved:.1} m)", i + 2));
        }
    }
    if sep <= 12.0 {
        faults.push(format!("{ty}, the break: jets {sep:.1} m apart"));
    }
    if back.is_none() || after > 5.0 {
        faults.push(format!("{ty}, tight again: {back:?} {after:.1}"));
    }
    if faults.is_empty() { Ok(()) } else { Err(faults.join("; ")) }
}

/// The floating origin's re-base (docs/rendering.md §11): a four-ship moved to a new origin at times `at` flies on as
/// its twin left where it was: from the shelters at Ramon into the wind (the backtrack), the take-off, the join-up, the
/// route and the landing; every jet's FM, autopilot and the flight's kept points move together.
fn rebased_run(at: &[f64], seconds: f64) -> Vec<(Vec3, String)> {
    let dir = own().unwrap();
    autopilot::reset_hangars();
    let mut bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let i = bases.iter().position(|b| b.name == "Ramon").unwrap();
    bases[i] = bases[i].reversed(None);
    let rb = bases[i].clone();
    let z = rb.lineup[2];
    let l = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, z as f64);
    let shelter = |h: usize| {
        let p = rb.hangars[h];
        (Vec3::new(p.x as f64, p.y as f64, z as f64), p.hdg.to_degrees())
    };
    let mut w =
        World::at_bases(&dir, "F-16I", [shelter(0), shelter(1), shelter(2), shelter(3)], (0.0, false, z), bases);
    let wp = |e: f64, n: f64, up: f64, action: i32| Waypoint { x: l[0] + e, y: l[1] + n, z: l[2] + up, t: 0.0, action };
    let route = vec![wp(0.0, 15_000.0, 1500.0, 2), wp(30_000.0, 30_000.0, 2500.0, 3), wp(0.0, -15_000.0, 1500.0, 7)];
    for (fm, ap) in &mut w.jets {
        ap.route = route.clone();
        fm.set_stores(2000.0, 0.0, 0.0);
    }
    w.flight.start_up(0.0);
    w.jets[0].0.start_engine();
    let d = [4096.0 * 37.0, -4096.0 * 211.0];
    let mut moved = [0.0; 2];
    let mut next = at.iter().peekable();
    while w.t < seconds {
        if next.next_if(|&&t| w.t >= t).is_some() {
            for (fm, ap) in &mut w.jets {
                fm.rebase_origin(d);
                ap.rebase_origin(d);
            }
            w.flight.rebase_origin(d);
            moved = [moved[0] + d[0], moved[1] + d[1]];
        }
        w.frame();
    }
    w.jets
        .iter()
        .map(|(fm, ap)| {
            let p = fm.ap_view().pos;
            (Vec3::new(p[0] + moved[0], p[1] + moved[1], p[2]), ap.stage())
        })
        .collect()
}

#[test]
fn rebased_four_ship_flies_on() {
    if own().is_none() {
        return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)");
    }
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    // Taxiing, backtracking, on the take-off roll, joining up, on the route, landing.
    let (a, b) = (rebased_run(&[], 900.0), rebased_run(&[30.0, 100.0, 160.0, 240.0, 500.0, 780.0], 900.0));
    for (n, ((pa, sa), (pb, sb))) in a.iter().zip(&b).enumerate() {
        let off = (*pb - *pa).length();
        println!("#{}: {sa} / {sb}, {:.0} {:.0} {:.0}, off {off:.4} m", n + 1, pa[0], pa[1], pa[2]);
        assert_eq!(sa, sb, "#{}: the same stage", n + 1);
        assert!(off < 0.05, "#{}: the same place, {off:.4} m off", n + 1);
    }
}
