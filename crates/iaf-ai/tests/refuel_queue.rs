//! The tanker's queue over many starts (docs/ai.md §25): a four-ship of each jet, light and heavy, sent to the tanker
//! from places round it, on its legs and in its turns, in wind, at the game's frame times (steady, slow, uneven,
//! with hitches), hosted as `shared/ai/ai_flights.gd` and `tanker.gd` do. Every wingman settles in pre-contact well
//! inside its turn ([`HEAD_WAIT_S`]), holds the contact and never comes near another jet. `REFUEL_STARTS` sets the
//! number of starts (a sweep); `REFUEL_START` (numbers, by commas) flies those with their stories. Skips with a
//! message when `assets/converted/own` is not built.

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Mutex, PoisonError};

use iaf_ai::flight::refuel_room;
use iaf_ai::tanker::{Boom, Event, HEAD_WAIT_S, KC46, REEM, Receiver, Station, Tanker, Track, frame};
use iaf_ai::{Flight, apply};
use iaf_flight::autopilot::{Autopilot, Config, Host, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

/// A jet's strike load: its stores to the target and after it (kg, drag a side: half the records' index, as
/// `tests/lead.rs`), its external tanks' fuel (kg), with conformal tanks or not, and the least fuel of the four when
/// they come to the tanker on the way to their farthest target and home (kg, `tests/lead.rs`; None: not measured, or
/// no second refuelling).
struct Strike {
    out: (f32, f32),
    home: (f32, f32),
    tanks: f32,
    cft: bool,
    arrives: [Option<f32>; 2],
}

/// Each jet: its flight model's name, its aircraft definition, its strike load (the campaign's; the F-16's inferred).
const JETS: [(&str, &str, Strike); 5] = [
    ("F-16I", "f16i", strike((2574.0, 0.00369), (612.0, 0.0022), 1838.0, false, [Some(3730.0), Some(2480.0)])),
    ("F-16", "f16", strike((2600.0, 0.006), (600.0, 0.003), 0.0, false, [None; 2])),
    ("F-35I", "f35i", strike((2285.0, 0.0), (323.0, 0.0), 0.0, false, [Some(5610.0), None])),
    ("F-15I", "f15i", strike((4920.0, 0.0064), (996.0, 0.00342), 3118.0, false, [Some(8340.0), Some(3100.0)])),
    ("F-15C", "f15c", strike((4084.5, 0.003755), (1141.5, 0.00152), 0.0, true, [Some(6030.0), Some(2245.0)])),
];

const fn strike(out: (f32, f32), home: (f32, f32), tanks: f32, cft: bool, arrives: [Option<f32>; 2]) -> Strike {
    Strike { out, home, tanks, cft, arrives }
}

const FRAMES: [&str; 6] = ["60 Hz", "15 Hz", "0.13 s", "0.25 s", "uneven", "hitches"];

/// The plan's times at the tanker, min (iaf_campaign's own).
const REFUEL_MIN: f64 = 40.0;
const TANKER_MARGIN_MIN: f64 = 75.0;

/// Nearly every turn settles within this, s (all but one in 100: a start 9 km off, flying the other way).
const LATE_S: f64 = 0.9 * HEAD_WAIT_S;

/// A repeatable draw (splitmix64), 0..1.
struct Draw(u64);

impl Draw {
    fn next(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }

    fn within(&mut self, a: f64, b: f64) -> f64 {
        a + (b - a) * self.next()
    }
}

/// One wingman's refuelling: when its turn came, the seconds from there to "cleared contact", to the contact and to
/// full; its breakaways, its contacts lost to the limits, its turns lapsed; and, from its first clearance to contact
/// on, how often its throttle went from stop to stop a minute.
#[derive(Debug, Clone, Default)]
struct Turn {
    at: Option<f64>,
    cleared: Option<f64>,
    contact: Option<f64>,
    full: Option<f64>,
    breakaways: u32,
    lost: u32,
    lapsed: u32,
    slams: u32,
    stop: Option<bool>,
    /// The farthest off its receptacle station once it had been within 5 m of it, m.
    swing: f64,
    near: bool,
    station: [f64; 3],
    /// The least fuel it had before its contact, and its fuel when the last wingman was full, kg.
    least_kg: f32,
    left_kg: f32,
    /// In contact, off its station along, across and up and down: the summed squares, m², and the frames.
    held: [f64; 3],
    frames: u32,
}

impl Turn {
    /// Off its station in contact along, across and up and down, m (root mean square).
    fn rms(&self) -> [f64; 3] {
        self.held.map(|h| (h / f64::from(self.frames.max(1))).sqrt())
    }
}

/// A body point's distance off the KC-46A's fuselage and wings, m, as two boxes (its published length and span).
fn off_tanker(b: [f64; 3]) -> f64 {
    let off = |lo: [f64; 3], hi: [f64; 3]| {
        (0..3).map(|i| (lo[i] - b[i]).max(b[i] - hi[i]).max(0.0).powi(2)).sum::<f64>().sqrt()
    };
    off([-26.0, -2.5, -3.0], [25.0, 2.5, 3.0]).min(off([-14.0, -24.0, -2.0], [8.0, 24.0, 3.0]))
}

struct Flown {
    label: String,
    frames: usize,
    turns: [Turn; 3],
    /// The nearest two jets' centres came, m, and the nearest a jet's centre came to the tanker's fuselage or wings, m.
    jets_apart: f64,
    tanker_apart: f64,
    crashed: bool,
    /// From the lead's "refuel" to the last wingman full, s.
    took: f64,
    /// A jet's tanks, kg.
    capacity: f32,
    /// The story every second (`REFUEL_START`).
    story: Vec<String>,
}

/// Start `k`; `leg`: a strike's flight on its way out (0) or home (1, its bombs gone), with the fuel it comes to the
/// tanker with.
fn fly(dir: &Path, k: usize, tell: bool, leg: Option<usize>) -> Flown {
    let mut r = Draw(k as u64 * 7919 + 13);
    let (name, id, strike) = &JETS[k % 5];
    let rc = iaf_flight::airframe::get(id).and_then(|a| a.receptacle).unwrap().map(f64::from);
    let frames = (k / 5) % 6;
    let loaded = leg.is_some() || (k % 5 + k / 5 + k / 30).is_multiple_of(2);
    let spec = if r.next() < 0.7 { KC46 } else { REEM };
    let mut tanker = Tanker::new(spec, Track::new(Vec3::ZERO, r.within(0.0, std::f64::consts::TAU)));
    tanker.s = if r.next() < 0.5 {
        r.within(0.0, tanker.track.length())
    } else {
        // The turn comes while the flight joins and refuels.
        tanker.track.leg - tanker.track.speed * r.within(-60.0, 400.0)
    };
    let p0 = tanker.pose();
    let [f, right, _] = p0.axes();
    let f = Vec3::new(f[0], f[1], 0.0).try_normalize().unwrap_or(Vec3::NORTH);
    let base = p0.pos + f * r.within(-7000.0, 3000.0) + right * r.within(-3000.0, 3000.0);
    let base = Vec3::new(base[0], base[1], p0.pos[2] + r.within(-1500.0, 500.0));
    let turned = if r.next() < 0.3 { r.within(-2.0, 2.0) } else { r.within(-0.3, 0.3) };
    let heading = p0.vel[0].atan2(p0.vel[1]) + turned;
    let (fwd, rt) = (Vec3::new(heading.sin(), heading.cos(), 0.0), Vec3::new(heading.cos(), -heading.sin(), 0.0));
    let speed = r.within(200.0, 320.0);
    let (wind, from) = (r.within(0.0, 20.0) as f32, r.within(0.0, 360.0) as f32);
    let room = r.within(500.0, 2500.0) as f32;
    let label = format!(
        "{k} {name} {} {} wind {wind:.0} track {:.0} turned {:.0}",
        if loaded { "heavy" } else { "light" },
        FRAMES[frames],
        tanker.s,
        turned.to_degrees()
    );
    let (p, e) = iaf_flight::load_with(dir, name, DataSet::Original).unwrap();
    let mut jets: Vec<(Fm, Autopilot)> = [(0.0, 0.0), (-150.0, -150.0), (150.0, -150.0), (300.0, -300.0)]
        .iter()
        .map(|&(x, y)| {
            let st = Start {
                position: base + rt * x + fwd * y,
                pitch: 0.0,
                roll: 0.0,
                heading: heading as f32,
                velocity: fwd * speed,
                airborne: true,
                engine_on: true,
            };
            let mut fm = Fm::start_with(name, p.clone(), e.clone(), st, loaded && strike.cft);
            if loaded && strike.tanks > 0.0 {
                fm.set_fuel_capacity(strike.tanks, 0.0);
            }
            // (At least 40 % of its tanks: over bingo.)
            let full = fm.fuel_capacity_kg();
            let kg = leg.and_then(|l| strike.arrives[l]).unwrap_or((full - room).max(0.4 * full));
            if loaded {
                let (kg, di) = if leg == Some(1) { strike.home } else { strike.out };
                fm.set_stores(kg, di, di);
            }
            fm.set_fuel_aboard(kg);
            if let Fm::SixDof(s) = &mut fm {
                s.set_wind(wind, from);
            }
            let mut ap = Autopilot::new(Config::load(dir));
            let to = base + fwd * 400_000.0;
            ap.route = vec![Waypoint { x: to[0], y: to[1], z: base[2], t: 0.0, action: 0 }];
            (fm, ap)
        })
        .collect();
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    {
        let (fm, ap) = &mut jets[0];
        ap.set_mode(fm, 0);
        ap.set_mode(fm, 9);
    }
    let mut out = Flown {
        label,
        frames,
        turns: Default::default(),
        jets_apart: f64::MAX,
        tanker_apart: f64::MAX,
        crashed: false,
        took: 0.0,
        capacity: jets[1].0.fuel_capacity_kg(),
        story: vec![],
    };
    // (The tanker's turns run on its own clock, `tk`.)
    let (mut t, mut tk, mut asked, mut told) = (0.0, 0.0, false, 0.0);
    let (mut close, mut leaving) = ([false; 4], [false; 4]);
    while t < if leg.is_some() { 4800.0 } else { 2400.0 } {
        let dt = match frames {
            0 => 1.0 / 60.0,
            1 => 1.0 / 15.0,
            2 => 2.0 / 15.0,
            3 => 0.25,
            4 => r.within(0.016, 0.25),
            _ if r.next() < 0.02 => r.within(0.25, 0.6),
            _ => 1.0 / 60.0,
        };
        for (fm, ap) in jets.iter_mut() {
            ap.step(fm, &|_, _| 0.0);
            fm.step(dt);
        }
        t += dt;
        if !asked && t > 1.0 {
            assert!(flight.command(t, 0, "refuel"));
            for n in 2..=4 {
                tanker.request(n);
            }
            out.turns[0].at = Some(tk);
            asked = true;
        }
        let rx: Vec<Receiver> = (2..=4)
            .map(|n| {
                let fm = &jets[n as usize - 1].0;
                let s = fm.state();
                let receptacle = s.position + s.forward * rc[0] + s.right * rc[1] + s.up * rc[2];
                let vel = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
                let room_kg = (fm.fuel_capacity_kg() - s.fuel_kg).max(0.0);
                let room_kg = if leg == Some(1) {
                    refuel_room(room_kg, s.fuel_kg, 650e3, 1650e3, fm.ap_view().engines)
                } else {
                    room_kg
                };
                Receiver { id: n, receptacle, vel, door: true, room_kg, disconnect: false }
            })
            .collect();
        let dt_tk = frame(dt, 1);
        tk += dt_tk;
        tanker.advance(dt_tk);
        let (ev, fuel) = tanker.work(dt_tk, &rx);
        if let Some((n, kg)) = fuel {
            jets[n as usize - 1].0.add_fuel(kg);
        }
        for e in ev {
            if tell {
                let b = rx.iter().map(|r| tanker.pose().to_body(r.receptacle)).collect::<Vec<_>>();
                let at = |n: u32| b.get(n as usize - 2).map(|b| b.map(|x| x as f32));
                let who = if let Event::Breakaway(n) = e { at(n) } else { None };
                out.story.push(format!("{t:.1} {e:?} {} {who:?}", tanker.why));
            }
            match e {
                Event::ClearedContact(n) => close[n as usize - 1] = true,
                Event::Complete(n, _) | Event::StandBy(n) => leaving[n as usize - 1] = true,
                _ => {}
            }
            match e {
                Event::ClearedPrecontact(n) => {
                    let u = &mut out.turns[n as usize - 2];
                    u.at = u.at.or(Some(tk));
                }
                Event::ClearedContact(n) => {
                    let u = &mut out.turns[n as usize - 2];
                    u.cleared = u.cleared.or(u.at.map(|a| tk - a));
                }
                Event::Contact(n) => {
                    let u = &mut out.turns[n as usize - 2];
                    u.contact = u.contact.or(u.at.map(|a| tk - a));
                }
                Event::Complete(n, _) => {
                    let u = &mut out.turns[n as usize - 2];
                    u.full = u.at.map(|a| tk - a);
                }
                Event::Breakaway(n) => out.turns[n as usize - 2].breakaways += 1,
                Event::Disconnect(n) if tanker.why.starts_with("limits") => out.turns[n as usize - 2].lost += 1,
                Event::StandBy(n) => out.turns[n as usize - 2].lapsed += 1,
                Event::Disconnect(_) => {}
            }
        }
        let pose = tanker.pose();
        for n in 2..=4u32 {
            flight.set_refuel(n as u8, tanker.slot(n, rc).map(|s| (pose.leader(), s)).filter(|_| asked));
        }
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        flight.step(t);
        for (i, (fm, ap)) in jets.iter_mut().enumerate().skip(1) {
            apply(&flight.members[i].order, ap, fm);
        }
        // How it flew.
        let s: Vec<_> = jets.iter().map(|j| j.0.state()).collect();
        for i in 0..4 {
            out.crashed |= s[i].crashed.is_some();
            for j in i + 1..4 {
                out.jets_apart = out.jets_apart.min(s[i].position.distance(s[j].position));
            }
            if i == 0 {
                continue;
            }
            let b = pose.to_body(s[i].position);
            // (From its clearance to contact until it has left again, it is at the boom: the breakaway watches it there.)
            let off = off_tanker(b);
            if leaving[i] && off > 8.0 {
                (close[i], leaving[i]) = (false, false);
            }
            let off = if close[i] { f64::MAX } else { off };
            if tell && off < out.tanker_apart.min(7.0) - 0.5 {
                let refuel = flight.members[i].order.slot;
                out.story
                    .push(format!("{t:.1} NEAR #{} {off:.1} m off the tanker at {b:.0?}, slot {refuel:.0?}", i + 1));
                out.tanker_apart = off;
            }
            out.tanker_apart = out.tanker_apart.min(off);
            if tell && t >= told {
                let o = &flight.members[i].order;
                let at = |p: Vec3| pose.to_body(p).map(|x| (x * 10.0).round() / 10.0);
                let to = iaf_flight::autopilot::slot_point(&pose.leader(), o.slot);
                out.story.push(format!(
                    "{t:.1} #{} at {:?} slot {:?} v {:.1} thr {:.2} avoid {} precise {} bank {:.0}/{:.0}",
                    i + 1,
                    at(s[i].position),
                    at(to),
                    s[i].speed,
                    s[i].throttle,
                    o.avoid.is_some(),
                    o.precise,
                    s[i].roll.to_degrees(),
                    pose.att[1].to_degrees(),
                ));
            }
            let u = &mut out.turns[i - 1];
            let Some(Station::Receptacle(b)) = tanker.station(i as u32 + 1) else {
                continue;
            };
            let off = rx[i - 1].receptacle.distance(pose.to_world(b));
            // (A new station, pre-contact after a breakaway or a disconnect: near it anew.)
            if (0..3).any(|k| (b[k] - u.station[k]).abs() > 2.0) {
                u.near = false;
            }
            u.station = b;
            u.near |= off < 5.0;
            if tanker.boom == Boom::Contact {
                let c = pose.to_world(b) - rx[i - 1].receptacle;
                for (h, axis) in u.held.iter_mut().zip(pose.axes()) {
                    *h += c.dot(axis).powi(2);
                }
                u.frames += 1;
            }
            if u.near {
                u.swing = u.swing.max(off);
                let thr = s[i].throttle;
                let stop = if thr < 0.02 { Some(false) } else { (thr > 0.98).then_some(true) };
                if stop.is_some() && u.stop.is_some() && stop != u.stop {
                    u.slams += 1;
                }
                u.stop = stop.or(u.stop);
            }
        }
        if tell && t >= told {
            told = t + 1.0;
        }
        for (u, (fm, _)) in out.turns.iter_mut().zip(&jets[1..]) {
            u.left_kg = fm.state().fuel_kg;
            if u.contact.is_none() {
                u.least_kg = u.left_kg;
            }
        }
        out.took = t - 1.0;
        if out.crashed || out.turns.iter().all(|u| u.full.is_some()) {
            break;
        }
    }
    out
}

#[test]
fn every_wingman_settles_within_its_turn() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("resource/md/bd.ibx").is_file() {
        println!("skipped: assets/converted/own not built");
        return;
    }
    let env = |n: &str| std::env::var(n).ok().and_then(|v| v.parse::<usize>().ok());
    if let Ok(one) = std::env::var("REFUEL_START") {
        for k in one.split(',').filter_map(|k| k.parse().ok()) {
            let f = fly(&dir, k, true, std::env::var("REFUEL_LEG").ok().and_then(|v| v.parse().ok()));
            println!("== {}\n{}", f.label, f.story.join("\n"));
        }
        return;
    }
    let n = env("REFUEL_STARTS").unwrap_or(30);
    let (next, all) = (AtomicUsize::new(0), Mutex::new(Vec::new()));
    std::thread::scope(|s| {
        for _ in 0..4 {
            s.spawn(|| {
                loop {
                    let k = next.fetch_add(1, Ordering::Relaxed);
                    if k >= n {
                        break;
                    }
                    let f = fly(&dir, k, false, None);
                    all.lock().unwrap_or_else(PoisonError::into_inner).push(f);
                }
            });
        }
    });
    let all = all.into_inner().unwrap_or_else(PoisonError::into_inner);
    let mut bad = 0;
    for (g, name) in FRAMES.iter().enumerate() {
        for w in 0..3 {
            let us: Vec<&Turn> = all.iter().filter(|f| f.frames == g).map(|f| &f.turns[w]).collect();
            let mut c: Vec<f64> = us.iter().filter_map(|u| u.cleared).collect();
            c.sort_by(f64::total_cmp);
            let sum = |g: fn(&Turn) -> u32| us.iter().map(|u| g(u)).sum::<u32>();
            println!(
                "{name:8} #{}: {} starts, settled median {:.0} worst {:.0} s, lapsed {}, never full {}, breakaways {}, \
                 lost {}, slams {}, worst swing {:.1} m",
                w + 2,
                us.len(),
                c.get(c.len() / 2).copied().unwrap_or(f64::NAN),
                c.last().copied().unwrap_or(f64::NAN),
                us.iter().filter(|u| u.lapsed > 0).count(),
                us.iter().filter(|u| u.full.is_none()).count(),
                sum(|u| u.breakaways),
                sum(|u| u.lost),
                sum(|u| u.slams),
                us.iter().map(|u| u.swing).fold(0.0, f64::max),
            );
        }
    }
    let least = |g: fn(&Flown) -> f64| all.iter().map(g).fold(f64::MAX, f64::min);
    let count = |g: &dyn Fn(&Flown) -> bool| all.iter().filter(|f| g(f)).count();
    let turns = |g: &dyn Fn(&Turn) -> bool| all.iter().flat_map(|f| &f.turns).filter(|u| g(u)).count();
    println!(
        "of {} starts: a turn lapsed in {}, a breakaway in {}, a contact lost in {}, jets under 12 m in {}, under 7 m \
         off the tanker in {}; of {} turns: over 180 s to settle {}, over {LATE_S} s {}, slammed 3 times or more {}",
        all.len(),
        count(&|f| f.turns.iter().any(|u| u.lapsed > 0)),
        count(&|f| f.turns.iter().any(|u| u.breakaways > 0)),
        count(&|f| f.turns.iter().any(|u| u.lost > 0)),
        count(&|f| f.jets_apart < 12.0),
        count(&|f| f.tanker_apart < 7.0),
        all.len() * 3,
        turns(&|u| u.cleared.is_none_or(|c| c > 180.0)),
        turns(&|u| u.cleared.is_none_or(|c| c > LATE_S)),
        turns(&|u| u.slams > 2),
    );
    for (j, (name, ..)) in JETS.iter().enumerate() {
        let of =
            |f: &&Flown| f.label.split(' ').next().and_then(|k| k.parse::<usize>().ok()).is_some_and(|k| k % 5 == j);
        let mine: Vec<&Flown> = all.iter().filter(of).collect();
        println!(
            "{name}: a breakaway, a lost contact or a lapse in {} of {}; held in contact within {:.2?} m (worst rms)",
            mine.iter().filter(|f| f.turns.iter().any(|u| u.breakaways + u.lost + u.lapsed > 0)).count(),
            mine.len(),
            [0, 1, 2].map(|k| mine.iter().flat_map(|f| &f.turns).map(|u| u.rms()[k]).fold(0.0, f64::max))
        );
    }
    println!("nearest jets {:.1} m, nearest the tanker {:.1} m", least(|f| f.jets_apart), least(|f| f.tanker_apart));
    for f in &all {
        let late = |u: &Turn| {
            u.lapsed > 0 || u.full.is_none() || u.breakaways + u.lost > 0 || u.cleared.is_none_or(|c| c > HEAD_WAIT_S)
        };
        if f.crashed || f.jets_apart < 12.0 || f.tanker_apart < 7.0 || f.turns.iter().any(late) {
            bad += 1;
            let t = f.turns.iter().map(|u| {
                format!(
                    "[{:.0} s, b{} l{} x{} {} swing {:.0}]",
                    u.cleared.unwrap_or(f64::NAN),
                    u.breakaways,
                    u.lost,
                    u.lapsed,
                    if u.full.is_some() { "full" } else { "NOT FULL" },
                    u.swing
                )
            });
            println!(
                "BAD {}: {} jets {:.0} tanker {:.0}{}",
                f.label,
                t.collect::<Vec<_>>().join(" "),
                f.jets_apart,
                f.tanker_apart,
                if f.crashed { " CRASHED" } else { "" }
            );
        }
    }
    println!("{bad} of {} starts bad", all.len());
    let late = turns(&|u| u.cleared.is_none_or(|c| c > LATE_S));
    assert!(late * 100 <= all.len() * 3, "{late} turns over {LATE_S} s");
    assert_eq!(bad, 0, "every wingman settles, holds the contact and keeps clear");
}

#[test]
fn a_wingman_fills_up_on_the_way_out_and_takes_what_it_needs_on_the_way_home() {
    assert_eq!(refuel_room(5000.0, 5400.0, 650e3, 650e3, 1), 5000.0);
    assert_eq!(refuel_room(5000.0, 5400.0, 650e3, 800e3, 1), 5000.0); // round the tanker's track
    assert_eq!(refuel_room(8000.0, 2300.0, 650e3, 1650e3, 1), 1800.0); // to 4,100 kg
    assert_eq!(refuel_room(8000.0, 2300.0, 650e3, 1650e3, 2), 3100.0); // a twin to 5,400 kg
    assert_eq!(refuel_room(500.0, 2300.0, 650e3, 1650e3, 1), 500.0);
    assert_eq!(refuel_room(4000.0, 6000.0, 650e3, 1650e3, 1), 0.0);
}

/// On a strike's two visits to the tanker each four-ship comes to it with the fuel `tests/lead.rs` finds: no wingman
/// falls to its reserve while it waits its turn, and the four are through in the plan's time (iaf_campaign `REFUEL_MIN`
/// on the way out, `TANKER_MARGIN_MIN` home). The lead's turn before theirs counts as a third of the three wingmen's.
#[test]
fn a_strikes_four_ship_refuels_in_the_plans_time_over_its_reserve() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("resource/md/bd.ibx").is_file() {
        println!("skipped: assets/converted/own not built");
        return;
    }
    let n = std::env::var("REFUEL_STARTS").ok().and_then(|v| v.parse().ok()).unwrap_or(10);
    let mut bad = vec![];
    for (j, (name, _, strike)) in JETS.iter().enumerate() {
        for (leg, limit) in [(0, REFUEL_MIN), (1, TANKER_MARGIN_MIN)] {
            let Some(comes) = strike.arrives[leg] else { continue };
            let (mut took, mut least, mut burnt, mut full) = (0.0f64, f32::MAX, 0.0f32, true);
            for k in (j..n).step_by(5) {
                let f = fly(&dir, k, false, Some(leg));
                took = took.max(f.took * 4.0 / 3.0 / 60.0);
                let low = f.turns.iter().map(|u| u.least_kg).fold(f32::MAX, f32::min);
                least = least.min(low - (comes - low) / 2.0);
                // (#2 waits for two turns, the lead for three.)
                burnt = burnt.max((f.capacity - f.turns[0].left_kg) * 1.5);
                full &= !f.crashed && f.turns.iter().all(|u| u.full.is_some());
            }
            println!(
                "{name} {}: comes with {comes:.0} kg, waits down to {least:.0} kg, the four through in {took:.0} min, \
                 the first burns {burnt:.0} kg by then",
                ["out", "home"][leg]
            );
            if !full || least < iaf_ai::flight::RESERVE_KG || took > limit {
                bad.push((name, leg));
            }
        }
    }
    assert!(bad.is_empty(), "{bad:?}");
}
