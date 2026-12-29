//! The Eitam (docs/ai.md §24.3) on its 6-DoF (the G550, modern-iaf/docs/flight-model.md §9.22) under the steer loop:
//! its standoff orbit, its turns at an airliner's bank and its height, the retreat at the high-speed cruise with the
//! call for help. Skips with a message when `assets/converted/own` is not built.

use std::path::PathBuf;

use iaf_ai::awacs::{self, Contact, Ident};
use iaf_ai::eitam::{ALT_M, BANK_DEG, Eitam, LEG_M, ORBIT_MPS, Orbit, RETREAT_MPS, TRACKS, clear_station, station};
use iaf_ai::free_combat::{self, TANKER_LEG, TANKER_TRACKS};
use iaf_ai::site::Kind;
use iaf_ai::tanker::Track;
use iaf_avionics::fctrl;
use iaf_avionics::frame::utm36n;
use iaf_flight::Vec3;

const KM: f64 = 1000.0;
const DT: f64 = 1.0 / 30.0;

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file() {
        Some(dir)
    } else {
        println!("skipped: no assets/converted/own (iaf-sim fm, airbases)");
        None
    }
}

fn flat(a: Vec3, b: Vec3) -> f64 {
    (a.x - b.x).hypot(a.y - b.y)
}

fn mig(key: &str, pos: Vec3, heading: f64) -> Contact {
    Contact { key: key.into(), pos, ground: 0.0, heading, ident: Ident::Hostile, tanker: false }
}

/// The distance from `p` to the segment a–b (horizontal).
fn to_segment(p: Vec3, a: Vec3, b: Vec3) -> f64 {
    let ab = Vec3::new(b.x - a.x, b.y - a.y, 0.0);
    let t = (Vec3::new(p.x - a.x, p.y - a.y, 0.0).dot(ab) / ab.dot(ab)).clamp(0.0, 1.0);
    flat(p, a + ab * t)
}

#[test]
fn the_station_stands_off_the_route_and_covers_the_fight() {
    let Some(dir) = own() else { return };
    let area = Vec3::new(0.0, 150.0 * KM, 0.0);
    let home = Vec3::ZERO;
    for start in [Vec3::new(0.0, 90.0 * KM, 6000.0), Vec3::new(0.0, -20.0 * KM, 6000.0)] {
        let o = station(area, home, start);
        let mut e = Eitam::new(o, &dir).unwrap();
        let (mut far, mut near) = (0.0f64, f64::MAX);
        let (mut bank, mut off_alt, mut off_speed) = (0.0f64, 0.0f64, 0.0f64);
        let clock = std::time::Instant::now();
        let steps = (3600.0 / DT) as usize;
        for i in 0..steps {
            e.step(i as f64 * DT, DT, &[], "Alpha", start);
            far = far.max(flat(e.pos, area));
            near = near.min(to_segment(e.pos, start, area)).min(to_segment(e.pos, home, area));
            if i as f64 * DT > 120.0 {
                bank = bank.max(e.roll.abs());
                off_alt = off_alt.max((e.pos.z - ALT_M).abs());
                off_speed = off_speed.max((e.speed - ORBIT_MPS).abs());
            }
        }
        println!(
            "an hour on station: bank ≤ {bank:.1}°, height ± {off_alt:.0} m, speed ± {off_speed:.1} m/s; {:.1} µs a \
             frame",
            clock.elapsed().as_secs_f64() * 1e6 / steps as f64
        );
        // Never within 15 km of the flight's way, the fight always inside its radar, round its station.
        assert!(near > 15.0 * KM, "near the route: {near}");
        assert!(far < awacs::EITAM_RANGE_M * 0.6, "far from the fight: {far}");
        assert!(flat(e.pos, o.centre) < LEG_M);
        // Flown: an airliner's bank in the racetrack's turns, its height and cruise held as an autopilot does.
        assert!(bank > BANK_DEG - 5.0 && bank < BANK_DEG + 5.0, "bank {bank}");
        assert!(off_alt < 150.0, "height off by {off_alt}");
        assert!(off_speed < 8.0, "speed off by {off_speed}");
    }
}

/// The theatre's bases (iaf.ibx's lineup points: Ramon, Ramat David, Tel Nof, Hatzerim, Nevatim).
const BASES: [Vec3; 5] = [
    Vec3::new(660_563.2, 3_406_637.2, 632.8),
    Vec3::new(705_360.1, 3_616_494.4, 54.4),
    Vec3::new(673_421.9, 3_522_970.7, 60.0),
    Vec3::new(659_816.8, 3_455_823.8, 222.8),
    Vec3::new(693_191.3, 3_454_814.7, 401.2),
];

/// `p` on the map (`sim_terrain::BOX`) and over Israel, the territories or the sea: west of Jordan and Syria, east of
/// Egypt, south of Lebanon or off its coast. The borders as (lon, lat) points, drawn on Israel's side of them
/// (Natural Earth's Israel, 1:110 m; modern-iaf/data/campaigns' `border`); the sea's bounds inside OpenStreetMap's
/// coastline.
fn ours(p: Vec3) -> bool {
    const EAST: [(f64, f64); 10] = [
        (35.75, 33.2),
        (35.75, 32.8),
        (35.55, 32.65),
        (35.52, 32.0),
        (35.45, 31.5),
        (35.40, 31.1),
        (35.30, 30.8),
        (35.17, 30.4),
        (35.08, 30.1),
        (34.96, 29.55),
    ];
    const EGYPT: [(f64, f64); 3] = [(34.265, 31.35), (34.265, 31.219), (34.823, 29.761)];
    // The border's x at p's y (NaN, so not ours, beyond its ends).
    let x = |line: &[(f64, f64)]| {
        let at: Vec<[f64; 2]> = line.iter().map(|g| utm36n(g.0, g.1)).collect();
        at.windows(2)
            .find(|w| (w[1][1]..=w[0][1]).contains(&p.y))
            .map_or(f64::NAN, |w| w[0][0] + (w[1][0] - w[0][0]) * (w[0][1] - p.y) / (w[0][1] - w[1][1]))
    };
    let map = (507_904.0..=855_040.0).contains(&p.x) && (3_255_296.0..=3_766_272.0).contains(&p.y);
    let open_sea = p.y > 3_480_000.0 && p.x < 600_000.0 || p.y > 3_661_000.0 && p.x < 660_000.0;
    let israel = p.y < 3_661_000.0 && p.x < x(&EAST) && (p.y > 3_466_000.0 || p.x > x(&EGYPT));
    map && (open_sea || israel)
}

/// Every Scramble's station, for every pair of bases and enemy skill: the whole orbit on the map, over Israel or the sea,
/// out of the reach of the S-300 where the plan puts it, off the flight's way, the fight in its radar. The orbit as a
/// point flies it, its turns to either hand; the G550 flies the same two below.
#[test]
fn scrambles_stations_are_over_israel_or_the_sea_out_of_reach() {
    let reach = Kind::S300.spec().missile.unwrap().range.0;
    let (mut pairs, mut batteries) = (std::collections::BTreeSet::new(), 0);
    let orbits: Vec<(f64, Vec<Vec3>)> = TRACKS.iter().map(|t| (t.centre.x, point_orbit(t))).collect();
    for (h, &home) in BASES.iter().enumerate() {
        for seed in 0..200u64 {
            let a = free_combat::area(seed, home, &BASES).unwrap();
            let area = BASES[a];
            let centre = clear_station(TRACKS, area).centre;
            let orbit = &orbits.iter().find(|o| o.0 == centre.x).unwrap().1;
            for skill in 0..3 {
                for s in free_combat::plan(&free_combat::roll(seed, skill).0, home, area) {
                    let free_combat::Spawn::Site { kind: "s300", pos, .. } = s else { continue };
                    batteries += 1;
                    let near = orbit.iter().map(|p| flat(*p, pos)).fold(f64::MAX, f64::min);
                    assert!(near > reach + 5.0 * KM, "{h} to {a}: {:.0} km from the battery", near / KM);
                }
            }
            if pairs.insert((h, a)) {
                for &p in orbit {
                    assert!(ours(p), "{h} to {a}: over a neighbour or off the map: {p:?}");
                    assert!(to_segment(p, home, area) > 30.0 * KM, "{h} to {a}: on the flight's way: {p:?}");
                    // A contact 200 m up anywhere within 60 km of the fight.
                    for d in 0..8 {
                        let r = (f64::from(d) * 45.0).to_radians();
                        let at = area + Vec3::new(r.sin() * 60.0 * KM, r.cos() * 60.0 * KM, 200.0);
                        let c = Contact { ground: area.z, ..mig("low", at, 0.0) };
                        assert!(awacs::sees(awacs::Sensor::Eitam(p), home, &c), "{h} to {a}: {at:?} from {p:?}");
                    }
                }
            }
        }
    }
    assert!(pairs.len() >= 14 && batteries > 500, "{pairs:?}, {batteries}");
}

/// Every Scramble's tanker, for every pair of bases and enemy skill: its whole loop on the map, over Israel or the sea,
/// out of the reach of the S-300 where the plan puts it.
#[test]
fn scrambles_tanker_is_over_israel_or_the_sea_out_of_reach() {
    let reach = Kind::S300.spec().missile.unwrap().range.0;
    for t in TANKER_TRACKS {
        let track = Track::round(t, TANKER_LEG);
        let loop_: Vec<Vec3> = (0..400).map(|i| track.at(track.length() * f64::from(i) / 400.0).pos).collect();
        let mid = loop_.iter().fold(Vec3::ZERO, |a, p| a + *p) / 400.0;
        assert!(flat(mid, t.centre) < 100.0, "round its centre: {mid:?}");
        assert!(loop_.iter().all(|p| ours(*p)), "over a neighbour or off the map: {t:?}");
    }
    let (mut pairs, mut batteries, mut nearest) = (std::collections::BTreeSet::new(), 0, f64::MAX);
    for (h, &home) in BASES.iter().enumerate() {
        for seed in 0..200u64 {
            let a = free_combat::area(seed, home, &BASES).unwrap();
            let Some((_, track)) = free_combat::tanker(seed, home, BASES[a]) else { continue };
            pairs.insert((h, a));
            for skill in 0..3 {
                for s in free_combat::plan(&free_combat::roll(seed, skill).0, home, BASES[a]) {
                    let free_combat::Spawn::Site { kind: "s300", pos, .. } = s else { continue };
                    batteries += 1;
                    for i in 0..200 {
                        let near = flat(track.at(track.length() * f64::from(i) / 200.0).pos, pos);
                        assert!(near > reach + 5.0 * KM, "{h} to {a}: {:.0} km from the battery", near / KM);
                        nearest = nearest.min(near);
                    }
                }
            }
        }
    }
    println!("at least {:.0} km from a battery", nearest / KM);
    assert!(pairs.len() >= 14 && batteries > 200, "{pairs:?}, {batteries}");
}

/// The drone nights' stations (raid.gd: great_drone_night.json, epic_fury.json: the patrol and the base) are over Israel too.
#[test]
fn the_raids_stations_are_over_israel() {
    for (at, home) in [((36.2, 31.5), (35.0123, 31.2083)), ((35.75, 33.0), (35.18, 32.665))] {
        let [area, home] = [at, home].map(|g: (f64, f64)| utm36n(g.0, g.1)).map(|[x, y]| Vec3::new(x, y, 0.0));
        for p in point_orbit(&station(area, home, home)) {
            assert!(ours(p), "{p:?}");
        }
    }
}

/// An hour of [`Eitam`]'s racetrack flown by a point at its speed and bank, and its mirror image (turning to the other
/// hand), every 10 s.
fn point_orbit(o: &Orbit) -> Vec<Vec3> {
    let rate = 9.81 * BANK_DEG.to_radians().tan() / ORBIT_MPS;
    let (mut s, mut off, mut h, mut out) = (-LEG_M / 2.0, 0.0f64, 0.0f64, true);
    let side = Vec3::new(-o.along.y, o.along.x, 0.0);
    let mut path = vec![];
    for i in 0..3600 {
        out = if out { s < LEG_M / 2.0 } else { s <= -LEG_M / 2.0 };
        let end = if out { LEG_M } else { -LEG_M };
        let turn = (-off).atan2(end - s) - h;
        h += turn.sin().atan2(turn.cos()).clamp(-rate, rate);
        s += ORBIT_MPS * h.cos();
        off += ORBIT_MPS * h.sin();
        if i % 10 == 0 {
            path.extend([1.0, -1.0].map(|m| o.centre + o.along * s + side * (m * off)));
        }
    }
    path
}

/// The G550 on Scramble's two tracks, an hour each: over Israel or the sea and on the map.
#[test]
fn it_flies_its_tracks_over_israel_or_the_sea() {
    let Some(dir) = own() else { return };
    for area in [BASES[1], BASES[2]] {
        // Every battery there: 12 km beyond the base, seen from the player's (within 180 km).
        let every = free_combat::Setup { sam_net: true, ..Default::default() };
        let mut batteries = vec![];
        for home in BASES.into_iter().filter(|h| (1.0..180.0 * KM).contains(&flat(*h, area))) {
            for s in free_combat::plan(&every, home, area) {
                if let free_combat::Spawn::Site { kind: "s300", pos, .. } = s {
                    batteries.push(pos);
                }
            }
        }
        let mut e = Eitam::new(clear_station(TRACKS, area), &dir).unwrap();
        let mut near = f64::MAX;
        for i in 0..(3600.0 / DT) as usize {
            e.step(i as f64 * DT, DT, &[], "Alpha", area);
            assert!(ours(e.pos), "{:?}", e.pos);
            near = batteries.iter().map(|b| flat(e.pos, *b)).fold(near, f64::min);
        }
        println!("at least {:.0} km from a battery", near / KM);
        assert!(batteries.len() >= 3 && near > 205.0 * KM, "{near} from {batteries:?}");
    }
}

#[test]
fn a_threat_sends_it_away_with_a_call_for_help() {
    let Some(dir) = own() else { return };
    let o = station(Vec3::new(0.0, 150.0 * KM, 0.0), Vec3::ZERO, Vec3::ZERO);
    let mut e = Eitam::new(o, &dir).unwrap();
    let player = Vec3::new(0.0, 60.0 * KM, 6000.0);
    // A MiG pair 120 km off, pointing at it: not yet (beyond 100 km).
    let here = e.pos;
    let toward = |p: Vec3| fctrl::bearing(p, here) as f64;
    let far = e.pos + Vec3::new(0.0, 120.0 * KM, 7000.0 - ALT_M);
    assert!(e.step(0.0, DT, &[mig("a", far, toward(far))], "Alpha", player).is_empty());
    // At 90 km, cold: no threat; hot: the call and the retreat.
    let at = e.pos + Vec3::new(0.0, 90.0 * KM, 7000.0 - ALT_M);
    assert!(e.step(1.0, DT, &[mig("a", at, (toward(at) + 180.0) % 360.0)], "Alpha", player).is_empty());
    let pair = [mig("a", at, toward(at)), mig("b", at + Vec3::new(900.0, 0.0, 300.0), toward(at))];
    let calls = e.step(2.0, DT, &pair, "Alpha", player);
    assert_eq!(calls.len(), 1);
    let (t, args, named) = &calls[0];
    assert!(named.hostile && named.miles == awacs::miles(flat(player, at)));
    assert_eq!(*t, "AWX_HELP");
    assert_eq!(args[0], "Alpha_r");
    assert_eq!(args[3], "AWX_ALT25");
    // It turns away (no harder than its bank) and runs; the call comes again only after a minute.
    let start = flat(e.pos, at);
    let mut bank = 0.0f64;
    let mut now = 2.0;
    while now < 61.9 {
        now += DT;
        assert!(e.step(now, DT, &pair, "Alpha", player).is_empty(), "a call at {now}");
        bank = bank.max(e.roll.abs());
    }
    assert!(bank < BANK_DEG + 5.0, "bank {bank}");
    assert_eq!(e.step(62.5, DT, &pair, "Alpha", player).len(), 1);
    // Running until it is clear (out of the threat's range, then 30 s): turned away, at the high-speed cruise within
    // the G550's thrust up there, never past it.
    now = 62.5;
    let (mut fastest, mut ran) = (0.0f64, 0.0f64);
    while e.threat.is_some() && now < 400.0 {
        now += DT;
        e.step(now, DT, &pair, "Alpha", player);
        fastest = fastest.max(e.speed);
        ran = ran.max(flat(e.pos, at) - start);
    }
    println!(
        "retreat: clear at {now:.0} s, {:.0} km away, fastest {fastest:.1} m/s (M0.85 {RETREAT_MPS:.1})",
        ran / KM
    );
    assert!(e.threat.is_none(), "still threatened at {now}");
    // (The autothrottle overshoots by a few m/s as it reaches it; never past the G550's Mmo, Mach 0.885.)
    assert!(fastest > RETREAT_MPS - 3.0 && fastest < 0.885 * 295.07, "the high-speed cruise: {fastest}");
    assert!(ran > 15.0 * KM, "running away: {ran}");
    // Clear for 30 s: back to its station, at the long-range cruise.
    let back = now + 120.0;
    while now < back {
        now += DT;
        e.step(now, DT, &[], "Alpha", player);
    }
    assert!((e.speed - ORBIT_MPS).abs() < 3.0, "back at the long-range cruise: {}", e.speed);
    // A second threat: a new call; the station stays the planned one (pulled back it could lie over a neighbour).
    let at2 = e.pos + Vec3::new(0.0, 40.0 * KM, 0.0);
    assert_eq!(e.step(now + 1.0, DT, &[mig("c", at2, 0.0)], "Alpha", player).len(), 1);
    assert_eq!(e.orbit, o);
    // Down: no sensor, no calls.
    e.alive = false;
    assert_eq!(e.sensor(), awacs::Sensor::Lost);
    assert!(e.step(now + 2.0, DT, &pair, "Alpha", player).is_empty());
}
