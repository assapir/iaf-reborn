//! An AI wingman refuels from the tanker (modern-iaf/docs/research/air-refuelling.md §8.3): the lead's "refuel", the
//! slot loop on the tanker's stations (pre-contact, contact, the right wing) on the 6-DoF Sufa, the boom operator's
//! clearances, the contact, the offload to full and the rejoin. Skips with a message when `assets/converted/own` is
//! not built.

use std::path::PathBuf;

use iaf_ai::tanker::{Boom, Event, KC46, Receiver, Station, Tanker, Track};
use iaf_ai::{Flight, apply};
use iaf_flight::autopilot::{Autopilot, Config, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;
/// The Sufa's receptacle from its centre (forward, right, up), m: the airframe definition's (shared/extra/planes).
const RECEPTACLE: [f64; 3] = [1.6, 0.0, 1.1];

#[test]
fn an_ai_wingman_refuels_to_full_and_rejoins() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("resource/md/bd.ibx").is_file() {
        println!("skipped: assets/converted/own not built");
        return;
    }
    let (p, e) = iaf_flight::load_with(&dir, "F-16I", DataSet::Original).unwrap();
    let mut tanker = Tanker::new(KC46, Track::new(Vec3::ZERO, 0.0));
    // 90 s before the end of the inbound leg: the contact goes on into the turn.
    tanker.s = tanker.track.leg - tanker.track.speed * 90.0;
    let t0 = tanker.pose();
    let v = t0.vel;
    // #1 (the player, flown by its autopilot) ahead and right; #2 300 m behind the tanker and 100 m below.
    // (#2 2 km behind and to the left, 200 m below: the far join to its station.)
    let starts = [t0.pos + Vec3::new(200.0, 500.0, 0.0), t0.pos + Vec3::new(-800.0, -2000.0, -200.0)];
    let mut jets: Vec<(Fm, Autopilot)> = starts
        .iter()
        .map(|&pos| {
            let st = Start {
                position: pos,
                pitch: 0.0,
                roll: 0.0,
                heading: 0.0,
                velocity: v,
                airborne: true,
                engine_on: true,
            };
            (Fm::start("F-16I", p.clone(), e.clone(), st), Autopilot::new(Config::load(&dir)))
        })
        .collect();
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    {
        let (fm, ap) = &mut jets[0];
        ap.route = vec![Waypoint { x: 0.0, y: 400_000.0, z: t0.pos.z, t: 0.0, action: 3 }];
        ap.set_mode(fm, 0);
        ap.set_mode(fm, 9);
    }
    // Room for 1,500 kg: the fuel taken down that far.
    {
        let fm = &mut jets[1].0;
        let cap = fm.fuel_capacity_kg();
        fm.set_fuel(cap - 1500.0);
    }
    let mut t = 0.0;
    let mut events: Vec<(f64, Event)> = Vec::new();
    let mut given = 0.0f32;
    let mut asked = false;
    let mut worst_contact: f64 = 0.0;
    let mut contact_s = 0.0;
    let mut banked_s = 0.0;
    while t < 600.0 {
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        if !asked && t > 1.0 {
            assert!(flight.command(t, 2, "refuel"));
            assert_eq!(tanker.request(2), Event::ClearedPrecontact(2));
            asked = true;
        }
        // The receiver as it is now; the tanker's work; its station for the AI.
        let s = jets[1].0.state();
        let rcpt = s.position + s.forward * RECEPTACLE[0] + s.right * RECEPTACLE[1] + s.up * RECEPTACLE[2];
        let vel = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
        let room = (jets[1].0.fuel_capacity_kg() - s.fuel_kg).max(0.0);
        let rx = Receiver { id: 2, receptacle: rcpt, vel, door: true, room_kg: room, disconnect: false };
        // The station at the tanker's pose now (the jets' instant), then the tanker's frame.
        let station = tanker.slot(2, RECEPTACLE).map(|slot| (tanker.pose().leader(), slot));
        let latched = tanker.boom == Boom::Contact;
        let off = tanker.nozzle().distance(rcpt);
        let (ev, fuel) = tanker.step(DT, &[rx]);
        if let Some((_, kg)) = fuel {
            given += kg;
            jets[1].0.add_fuel(kg);
        }
        if latched && tanker.boom == Boom::Contact {
            contact_s += DT;
            worst_contact = worst_contact.max(off);
            if tanker.pose().att[1].abs() > 0.3 {
                banked_s += DT;
            }
        }
        for e in ev {
            println!(
                "t {t:.1}: {e:?} {} room {room:.0}",
                if matches!(e, Event::Disconnect(_)) { tanker.why.as_str() } else { "" }
            );
            events.push((t, e));
        }
        if asked && flight.members[1].refuelling {
            flight.set_refuel(2, station);
        }
        flight.step(t);
        for (i, (fm, ap)) in jets.iter_mut().enumerate() {
            if i > 0 {
                apply(&flight.members[i].order, ap, fm);
            }
            ap.step(fm, &|_, _| 0.0);
            fm.step(DT);
            assert!(fm.state().crashed.is_none(), "#{} crashed at {t:.1}", i + 1);
        }
        t += DT;
        if events.iter().any(|(_, e)| matches!(e, Event::Complete(..))) && t > 30.0 {
            break;
        }
    }
    let when = |want: fn(&Event) -> bool| events.iter().find(|(_, e)| want(e)).map(|(t, _)| *t);
    let cleared = when(|e| matches!(e, Event::ClearedContact(2)));
    let contact = when(|e| matches!(e, Event::Contact(2)));
    let complete = when(|e| matches!(e, Event::Complete(2, _)));
    println!(
        "cleared {cleared:?} contact {contact:?} complete {complete:?}, {given:.0} kg, {contact_s:.0} s in contact, {banked_s:.0} s banked"
    );
    assert!(cleared.is_some_and(|c| c < 120.0), "stable at pre-contact within 2 min");
    assert!(contact.is_some(), "contact made");
    assert!(complete.is_some(), "refuelled to full");
    // 1,500 kg and what the engine burnt meanwhile (about 0.7 kg/s).
    assert!(given > 1500.0 && given < 1600.0, "1,500 kg taken and the burn: {given}");
    let disconnects = events.iter().filter(|(_, e)| matches!(e, Event::Disconnect(_))).count();
    assert!(disconnects <= 2, "held the contact: {disconnects} disconnects");
    assert!(worst_contact < 0.2, "the boom on the receptacle: {worst_contact}");
    assert!(banked_s > 20.0, "held the contact in the tanker's turn: {banked_s:.0} s at its full bank");
    assert_eq!(tanker.station(2), Some(Station::Wing(iaf_ai::tanker::REFORM)));
    // On the right wing within a minute; then the tanker lets it go and it rejoins the flight.
    for _ in 0..(60.0 / DT) as usize {
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        let station = tanker.slot(2, RECEPTACLE).map(|slot| (tanker.pose().leader(), slot));
        tanker.step(DT, &[]);
        flight.set_refuel(2, station);
        flight.step(t);
        for (i, (fm, ap)) in jets.iter_mut().enumerate() {
            if i > 0 {
                apply(&flight.members[i].order, ap, fm);
            }
            ap.step(fm, &|_, _| 0.0);
            fm.step(DT);
        }
        t += DT;
    }
    let wing = tanker.pose().to_world(iaf_ai::tanker::REFORM);
    let d = jets[1].0.state().position.distance(wing);
    assert!(d < 30.0, "on the tanker's right wing: {d:.0} m off");
    tanker.leave(2);
    flight.set_refuel(2, None);
    assert!(!flight.members[1].refuelling, "back to the flight");
    // Sent to the tanker again, then home: the RTB holds once the tanker lets it go.
    assert!(flight.command(t, 2, "refuel"));
    assert!(flight.command(t, 2, "rtb"));
    assert!(!flight.members[1].refuelling && flight.members[1].rtb, "rtb ends the refuelling");
    flight.set_refuel(2, None);
    assert!(flight.members[1].rtb, "the lead's RTB stays");
}

/// The player's jet as the lead under a test's pilot (modern-iaf/tests/test_campaign_sortie.gd) refuels as an AI
/// wingman does: it asks the tanker (the player's radio call), the station the host gives it starts its refuelling,
/// and the lead's tree flies the stations to the contact and the offload; with a strike load it holds the contact
/// to full, its receptacle within 2 m of its station up and down.
#[test]
fn a_test_pilots_lead_refuels() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("resource/md/bd.ibx").is_file() {
        println!("skipped: assets/converted/own not built");
        return;
    }
    let (p, e) = iaf_flight::load_with(&dir, "F-16I", DataSet::Original).unwrap();
    let mut tanker = Tanker::new(KC46, Track::new(Vec3::ZERO, 0.0));
    tanker.s = tanker.track.leg - tanker.track.speed * 120.0;
    let t0 = tanker.pose();
    // The lead (the player's jet) 1 km behind the tanker and 100 m below, on its route ahead.
    let st = Start {
        position: t0.pos + Vec3::new(0.0, -1000.0, -100.0),
        pitch: 0.0,
        roll: 0.0,
        heading: 0.0,
        velocity: t0.vel,
        airborne: true,
        engine_on: true,
    };
    let mut fm = Fm::start("F-16I", p, e, st);
    let mut ap = Autopilot::new(Config::load(&dir));
    ap.route = vec![Waypoint { x: 0.0, y: 400_000.0, z: t0.pos.z, t: 0.0, action: 0 }];
    let cap = fm.fuel_capacity_kg();
    fm.set_fuel(cap - 1000.0);
    // A strike load (2,600 kg and its drag, as the campaign day's two GBU-31s, tanks and missiles; inferred).
    fm.set_stores(2600.0, 0.006, 0.006);
    let mut flight = Flight::default();
    flight.add(1, false, &fm, &mut ap);
    assert!(flight.pilot(1, true, &mut ap));
    assert_eq!(tanker.request(1), Event::ClearedPrecontact(1));
    let (mut t, mut given, mut complete, mut swing, mut lost) = (0.0, 0.0f32, false, 0.0f64, vec![]);
    while t < 600.0 && !complete {
        flight.sense(1, true, &fm, &ap);
        let s = fm.state();
        let rcpt = s.position + s.forward * RECEPTACLE[0] + s.right * RECEPTACLE[1] + s.up * RECEPTACLE[2];
        let vel = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
        let room = (fm.fuel_capacity_kg() - s.fuel_kg).max(0.0);
        let rx = Receiver { id: 1, receptacle: rcpt, vel, door: true, room_kg: room, disconnect: false };
        flight.set_refuel(1, tanker.slot(1, RECEPTACLE).map(|slot| (tanker.pose().leader(), slot)));
        if let Some(iaf_ai::tanker::Station::Receptacle(b)) = tanker.station(1) {
            let p = tanker.pose();
            let u = (rcpt - p.to_world(b)).dot(p.axes()[2]);
            if t > 60.0 {
                swing = swing.max(u.abs());
            }
        }
        let (ev, fuel) = tanker.step(DT, &[rx]);
        if let Some((_, kg)) = fuel {
            given += kg;
            fm.add_fuel(kg);
        }
        for e in &ev {
            if matches!(e, Event::Disconnect(_)) && tanker.why != "full" {
                lost.push(format!("{t:.0} s: {}", tanker.why));
            }
        }
        complete = ev.iter().any(|e| matches!(e, Event::Complete(..)));
        flight.step(t);
        apply(&flight.members[0].order, &mut ap, &mut fm);
        ap.step(&mut fm, &|_, _| 0.0);
        fm.step(DT);
        assert!(fm.state().crashed.is_none(), "crashed at {t:.1}");
        t += DT;
    }
    println!("the lead refuelled {given:.0} kg in {t:.0} s; vertical swing {swing:.2} m");
    assert!(flight.members[0].refuelling, "the station started its refuelling");
    assert!(complete && given > 1000.0, "refuelled to full: {given:.0} kg, complete {complete}");
    assert!(lost.is_empty(), "held the contact: {lost:?}");
    assert!(swing < 2.0, "held its station up and down: {swing:.2} m");
}

/// A campaign four-ship on the tanker (modern-iaf/tests/test_campaign_sortie.gd, as shared/ai/tanker.gd hosts it): the
/// player's jet as the lead under a test's pilot asks first, the lead's "refuel" sends its three AI wingmen, who ask in
/// their number's order; each flies its stations (pre-contact, contact, the left wing's queue, the right wing's) and
/// refuels to full, all let go together; no two jets ever come within a collision's reach of each other.
#[test]
fn a_four_ship_refuels_without_a_collision() {
    four_ship(2000.0, 1800.0);
}

/// The same from 200 km behind: each flies straight to the tanker, takes up its station there and refuels, the four
/// done in the time of the way at 200 m/s more.
#[test]
fn a_four_ship_far_from_the_tanker_flies_to_it_and_refuels() {
    four_ship(200_000.0, 1800.0 + 1000.0);
}

/// The four-ship `back` m behind the tanker sent to it, for at most `limit` s.
fn four_ship(back: f64, limit: f64) {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("resource/md/bd.ibx").is_file() {
        println!("skipped: assets/converted/own not built");
        return;
    }
    let (p, e) = iaf_flight::load_with(&dir, "F-16I", DataSet::Original).unwrap();
    let mut tanker = Tanker::new(KC46, Track::new(Vec3::ZERO, 0.0));
    tanker.s = tanker.track.leg - tanker.track.speed * 300.0;
    let t0 = tanker.pose();
    // In its fingertip 300 m below the tanker, on its route ahead.
    let at = [(0.0, 0.0), (-150.0, -150.0), (150.0, -150.0), (300.0, -300.0)];
    let mut jets: Vec<(Fm, Autopilot)> = at
        .iter()
        .map(|&(x, y)| {
            let st = Start {
                position: t0.pos + Vec3::new(x, y - back, -300.0),
                pitch: 0.0,
                roll: 0.0,
                heading: 0.0,
                velocity: t0.vel,
                airborne: true,
                engine_on: true,
            };
            let mut fm = Fm::start("F-16I", p.clone(), e.clone(), st);
            fm.set_fuel(fm.fuel_capacity_kg() - 1500.0);
            let mut ap = Autopilot::new(Config::load(&dir));
            ap.route = vec![Waypoint { x: 0.0, y: 400_000.0, z: t0.pos.z, t: 0.0, action: 0 }];
            (fm, ap)
        })
        .collect();
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1));
    let mut asked: Vec<u32> = vec![];
    let (mut t, mut closest, mut complete, mut done_at) = (0.0, f64::MAX, vec![], f64::MAX);
    // (On until 90 s after the last is done: the four let go together rejoin the flight.)
    while t < limit && t < done_at + 90.0 {
        for (i, (fm, ap)) in jets.iter().enumerate() {
            flight.sense(i as u8 + 1, true, fm, ap);
        }
        if t > 1.0 && asked.is_empty() {
            // The player's radio call, then the lead's "refuel" to the flight.
            tanker.request(1);
            asked.push(1);
            assert!(flight.command(t, 0, "refuel"));
        }
        for n in 2..=4u32 {
            if !asked.contains(&n) && flight.members[n as usize - 1].refuelling {
                tanker.request(n);
                asked.push(n);
            }
        }
        let rx: Vec<Receiver> = asked
            .iter()
            .map(|&n| {
                let fm = &jets[n as usize - 1].0;
                let s = fm.state();
                let rcpt = s.position + s.forward * RECEPTACLE[0] + s.right * RECEPTACLE[1] + s.up * RECEPTACLE[2];
                let vel = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
                let room = (fm.fuel_capacity_kg() - s.fuel_kg).max(0.0);
                Receiver { id: n, receptacle: rcpt, vel, door: true, room_kg: room, disconnect: false }
            })
            .collect();
        // Each one's station at the tanker's pose now; all let go together once every one is done.
        let all_done = asked.len() == 4 && asked.iter().all(|n| tanker.done.contains(n));
        for &n in &asked {
            let station = tanker.slot(n, RECEPTACLE).filter(|_| !all_done).map(|s| (tanker.pose().leader(), s));
            flight.set_refuel(n as u8, station);
        }
        let (ev, fuel) = tanker.step(DT, &rx);
        if let Some((n, kg)) = fuel {
            jets[n as usize - 1].0.add_fuel(kg);
        }
        for e in ev {
            println!("t {t:.1}: {e:?} {}", if matches!(e, Event::Disconnect(_)) { tanker.why.as_str() } else { "" });
            if let Event::Complete(n, _) = e {
                complete.push(n);
                if complete.len() == 4 {
                    done_at = t;
                }
            }
        }
        flight.step(t);
        for (i, (fm, ap)) in jets.iter_mut().enumerate() {
            apply(&flight.members[i].order, ap, fm);
            ap.step(fm, &|_, _| 0.0);
            fm.step(DT);
            assert!(fm.state().crashed.is_none(), "#{} crashed at {t:.1}", i + 1);
        }
        for i in 0..4 {
            for j in i + 1..4 {
                let d = jets[i].0.state().position.distance(jets[j].0.state().position);
                if d < closest {
                    closest = d;
                }
                assert!(d > 12.0, "#{} and #{} {d:.1} m apart at {t:.1} s", i + 1, j + 1);
            }
        }
        t += DT;
    }
    println!("complete {complete:?} in {t:.0} s; the closest two jets {closest:.0} m apart");
    assert_eq!(complete.len(), 4, "every jet refuelled: {complete:?}");
    assert!(flight.members.iter().all(|m| !m.refuelling), "all let go together");
}
