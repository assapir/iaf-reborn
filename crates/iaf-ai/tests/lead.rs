//! An AI lead with the player in its flight (a lesson's `start.seat`, modern-iaf/docs/training.md §16.8): its tactical
//! turns (CNATRA P-1221's tac turn and in-place turn, `iaf_ai::LeadStep::Turn`) with an AI wingman in line abreast,
//! the plan's orders by waypoint, and its wait on the ground for the player's engine. Skips with a message when
//! `assets/converted/own` is not built.

use std::path::{Path, PathBuf};

use iaf_ai::{Flight, LeadStep, apply};
use iaf_flight::autopilot::{Autopilot, Config, Host, MODE_TAKE_OFF, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    (dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file()).then_some(dir)
}

fn jet(dir: &Path, pos: Vec3, speed: f64, airborne: bool) -> (Fm, Autopilot) {
    jet_of(dir, "F-16I", pos, 0.0, speed, airborne)
}

fn jet_of(dir: &Path, ty: &str, pos: Vec3, heading: f32, speed: f64, airborne: bool) -> (Fm, Autopilot) {
    jet_with(dir, (ty, false), pos, heading, speed, airborne)
}

/// [`jet_of`] with the jet's optional conformal tanks on (`cft`).
fn jet_with(
    dir: &Path,
    (ty, cft): (&str, bool),
    pos: Vec3,
    heading: f32,
    speed: f64,
    airborne: bool,
) -> (Fm, Autopilot) {
    let (prm, env) = iaf_flight::load_with(dir, ty, DataSet::Original).unwrap();
    let st = Start {
        position: pos,
        pitch: 0.0,
        roll: 0.0,
        heading,
        velocity: Vec3::NORTH * speed,
        airborne,
        engine_on: airborne,
    };
    (Fm::start_with(ty, prm, env, st, cft), Autopilot::new(Config::load(dir)))
}

/// Two jets and their flight; #1 the AI lead on its route (or the player's under a test's pilot), #2 `ai` (else the
/// player's, flown here by its own slot loop as a stand-in for the student).
struct Pair {
    jets: Vec<(Fm, Autopilot)>,
    flight: Flight,
    t: f64,
    /// The ground's height, m.
    ground: f32,
}

impl Pair {
    fn step(&mut self, seconds: f64) {
        for _ in 0..(seconds / DT) as usize {
            for (i, (fm, ap)) in self.jets.iter().enumerate() {
                self.flight.sense(i as u8 + 1, true, fm, ap);
            }
            self.flight.step(self.t);
            for (i, (fm, ap)) in self.jets.iter_mut().enumerate() {
                if self.flight.members[i].flown() {
                    apply(&self.flight.members[i].order, ap, fm);
                }
                let g = self.ground;
                if let Fm::SixDof(s) = fm {
                    s.set_ground_height(g);
                }
                ap.step(fm, &|_, _| g);
                fm.step(DT);
                let v = fm.ap_view();
                let st = fm.state();
                assert!(
                    st.crashed.is_none(),
                    "#{} crashed at {:.1} s: {:?} m, {:?} m/s, {} kg, {}",
                    i + 1,
                    self.t,
                    v.pos,
                    v.vel,
                    st.fuel_kg,
                    ap.stage()
                );
            }
            self.t += DT;
        }
    }

    fn track(&self, i: usize) -> f64 {
        let v = self.jets[i].0.ap_view().vel;
        v[0].atan2(v[1]).to_degrees().rem_euclid(360.0)
    }

    /// #2's place right of #1 across #1's track, m.
    fn right(&self) -> f64 {
        let (a, b) = (self.jets[0].0.ap_view().pos, self.jets[1].0.ap_view().pos);
        let h = self.track(0).to_radians();
        let d = b - a;
        d[0] * h.cos() - d[1] * h.sin()
    }
}

fn airborne_pair(dir: &Path, route: Vec<Waypoint>) -> Pair {
    let z = 3000.0;
    let mut jets =
        vec![jet(dir, Vec3::new(0.0, 0.0, z), 160.0, true), jet(dir, Vec3::new(-1500.0, 0.0, z), 160.0, true)];
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.route = route.clone();
        flight.add(i as u8 + 1, true, fm, ap);
    }
    Pair { jets, flight, t: 0.0, ground: 0.0 }
}

fn off(a: f64, b: f64) -> f64 {
    (a - b + 180.0).rem_euclid(360.0) - 180.0
}

#[test]
fn tac_turn_and_in_place_turn_swap_the_sides() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let far = |x: f64, y: f64| Waypoint { x, y, z: 3000.0, t: 0.0, action: 0 };
    let mut p = airborne_pair(&dir, vec![far(0.0, 200_000.0)]);
    assert!(p.flight.lead_order(0.0, LeadStep::Shape(1)), "line abreast");
    p.step(60.0);
    println!("line abreast: #2 {:.0} m right, slot error {:.0} m", p.right(), p.flight.members[1].slot_error);
    assert!((p.right() + 1500.0).abs() < 300.0, "#2 abeam on the left before the turn: {:.0} m", p.right());

    // Tac right: #2 (on the left: outside) turns first; the lead waits for #2's nose on it.
    let h0 = p.track(0);
    p.jets[0].1.route = vec![far(200_000.0, 1500.0)];
    assert!(p.flight.lead_order(p.t, LeadStep::Turn { right: true, in_place: false }));
    p.step(6.0);
    let (lead_turned, wing_turned) = (off(p.track(0), h0), off(p.track(1), h0));
    println!("tac right after 6 s: the lead {lead_turned:.0}°, #2 {wing_turned:.0}°");
    assert!(wing_turned > 15.0 && lead_turned.abs() < 5.0, "the outside jet first, the inside waits");
    let t0 = p.t;
    while p.flight.turning() && p.t - t0 < 120.0 {
        p.step(0.5);
    }
    p.step(40.0);
    println!(
        "tac right over after {:.0} s: tracks {:.0}° and {:.0}°, #2 {:.0} m right, slot error {:.0} m",
        p.t - t0,
        p.track(0),
        p.track(1),
        p.right(),
        p.flight.members[1].slot_error
    );
    assert!(
        off(p.track(0), h0 + 90.0).abs() < 15.0 && off(p.track(1), h0 + 90.0).abs() < 15.0,
        "both on the new heading"
    );
    assert!((p.right() - 1500.0).abs() < 500.0, "#2 now abeam on the lead's right: {:.0} m", p.right());
    assert!(p.flight.shape().1, "the slots mirrored");

    // In-place left: both at once, 180°; #2 back on the left.
    let h1 = p.track(0);
    p.jets[0].1.route = vec![far(-200_000.0, 1500.0)];
    assert!(p.flight.lead_order(p.t, LeadStep::Turn { right: false, in_place: true }));
    p.step(6.0);
    assert!(off(p.track(0), h1) < -10.0 && off(p.track(1), h1) < -10.0, "both turn at once");
    let t0 = p.t;
    while p.flight.turning() && p.t - t0 < 120.0 {
        p.step(0.5);
    }
    p.step(40.0);
    println!("in-place left over: tracks {:.0}° and {:.0}°, #2 {:.0} m right", p.track(0), p.track(1), p.right());
    assert!(off(p.track(0), h1 + 180.0).abs() < 15.0, "the lead on the reciprocal");
    assert!(p.right() < -800.0, "#2 on the lead's left again: {:.0} m", p.right());

    // A tac turn swaps the sides again (one turn more: mirrored); fingertip then flies as drawn, #2 on the left.
    let at = p.jets[0].0.ap_view().pos;
    p.jets[0].1.route = vec![far(at[0], at[1] + 200_000.0)];
    assert!(p.flight.lead_order(p.t, LeadStep::Turn { right: true, in_place: false }));
    let t0 = p.t;
    while p.flight.turning() && p.t - t0 < 120.0 {
        p.step(0.5);
    }
    assert!(p.flight.shape().1, "three turns: mirrored");
    assert!(p.flight.lead_order(p.t, LeadStep::Shape(0)));
    p.step(90.0); // (it crosses under the lead at 55 to 65 s)
    println!("fingertip after three turns: #2 {:.0} m right", p.right());
    assert!(!p.flight.shape().1 && p.right() < 0.0, "fingertip as drawn: #2 on the left ({:.0} m)", p.right());
}

#[test]
fn the_plan_gives_its_orders_past_their_waypoints() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let w = |y: f64| Waypoint { x: 0.0, y, z: 3000.0, t: 0.0, action: 0 };
    let mut p = airborne_pair(&dir, vec![w(5_000.0), w(15_000.0), w(200_000.0)]);
    p.flight.set_plan(vec![(0, LeadStep::Shape(2)), (1, LeadStep::Rejoin)]);
    p.step(10.0);
    assert_eq!(p.flight.shape().0, 0, "fingertip before the first point");
    p.step(40.0);
    assert_eq!(p.flight.shape().0, 2, "trail past the first point");
    p.step(70.0);
    assert_eq!(p.flight.shape().0, 0, "the rejoin past the second");
}

#[test]
fn an_ai_lead_waits_for_the_players_engine() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    let home = Waypoint { x: r[0], y: r[1] + 30_000.0, z: r[2] + 3000.0, t: 0.0, action: 0 };
    let mut jets = vec![
        jet(&dir, Vec3::new(r[0] - 300.0, r[1] - 300.0, r[2]), 0.0, false),
        jet(&dir, Vec3::new(r[0] - 350.0, r[1] - 300.0, r[2]), 0.0, false),
    ];
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = vec![home];
        flight.add(i as u8 + 1, i == 0, fm, ap);
    }
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    p.flight.start_up(0.0);
    p.step(90.0);
    assert!(p.jets[0].0.engine_on(), "the lead starts on the flight's clearance");
    assert_ne!(p.jets[0].1.mode(), MODE_TAKE_OFF, "it waits for the player's engine");
    p.jets[1].0.set_engine_on(true);
    p.step(60.0);
    assert_ne!(p.jets[0].1.mode(), MODE_TAKE_OFF, "the player's engine has run only 60 s");
    p.step(70.0);
    assert_eq!(p.jets[0].1.mode(), MODE_TAKE_OFF, "it taxis once the player's engine has run two minutes");
}

/// The player's jet as the lead under a test's pilot (a campaign day's whole sortie flown hands-off,
/// modern-iaf/tests/test_campaign_sortie.gd): it starts on the flight's clearance, waits for its AI wingman's engine as
/// an AI lead does, then taxies and takes off on its route.
#[test]
fn a_test_pilots_lead_starts_taxies_and_takes_off() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    let out = Waypoint { x: r[0], y: r[1] + 30_000.0, z: r[2] + 3000.0, t: 0.0, action: 0 };
    let mut jets = vec![
        jet(&dir, Vec3::new(r[0] - 300.0, r[1] - 300.0, r[2]), 0.0, false),
        jet(&dir, Vec3::new(r[0] - 350.0, r[1] - 300.0, r[2]), 0.0, false),
    ];
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = vec![out];
        flight.add(i as u8 + 1, i == 1, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1), "the test's pilot flies the player's jet");
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    p.flight.start_up(0.0);
    p.step(90.0);
    assert!(p.jets[0].0.engine_on(), "the lead starts on the flight's clearance");
    assert_ne!(p.jets[0].1.mode(), MODE_TAKE_OFF, "it waits for its wingman's engine");
    let t0 = p.t;
    while !p.jets[0].1.airborne && p.t - t0 < 900.0 {
        p.step(1.0);
    }
    println!("the lead airborne {:.0} s after the clearance", p.t);
    assert!(p.jets[0].1.airborne, "the lead takes off");
}

/// Check ride 4's flight on its spots at Tel Nof, #3's the one nearest the runway: the jets taxi out in order, none
/// near another, and #3 falls in behind #2.
#[test]
fn a_wingman_nearer_the_runway_lets_the_jets_ahead_pass() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let base = bases.iter().find(|b| b.name == "TelNof").unwrap();
    let r = Vec3::new(base.lineup[0] as f64, base.lineup[1] as f64, base.lineup[2] as f64);
    let out = Waypoint { x: r[0], y: r[1] + 30_000.0, z: r[2] + 3000.0, t: 0.0, action: 0 };
    let spot = |k: usize| Vec3::new(base.hangars[k].x as f64, base.hangars[k].y as f64, r[2]);
    let mut jets: Vec<_> = [1, 2, 0, 3].map(|k| jet_of(&dir, "F-15C", spot(k), base.hangars[k].hdg, 0.0, false)).into();
    let mut flight = Flight::default();
    flight.pairs(true);
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = vec![out];
        flight.add(i as u8 + 1, i != 0, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1));
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    p.flight.start_up(0.0);
    let pos = |p: &Pair, i: usize| p.jets[i].0.ap_view().pos;
    let mut near = f64::MAX;
    // Until #3 is in the air, at most 15 minutes.
    while p.t < 900.0 && p.jets[2].0.state().on_ground {
        p.step(1.0);
        for i in 0..4 {
            for j in 0..i {
                near = near.min((pos(&p, i) - pos(&p, j)).length());
            }
        }
    }
    println!("nearest {near:.0} m, #3 off the ground at {:.0} s", p.t);
    assert!(p.t < 900.0, "#3 takes off");
    // (A pair lines up 15 m abreast.)
    assert!(near > 13.0, "two jets came within {near:.0} m");
}

/// The player's jet as the lead under a test's pilot past its target (modern-iaf/tests/test_campaign_sortie.gd's last
/// legs): over the target waypoint (action 5), then home to its landing waypoint (action 7) at Ramon, where it lands
/// and stops, its AI wingman after it.
#[test]
fn a_test_pilots_lead_flies_home_and_lands() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let ramon = bases.iter().find(|b| b.name == "Ramon").unwrap();
    let r = Vec3::new(ramon.lineup[0] as f64, ramon.lineup[1] as f64, ramon.lineup[2] as f64);
    // 90 km north of Ramon at the campaign's cruise height, heading south: the target 30 km on, then home.
    let z = r[2] + 7000.0;
    let route = vec![
        Waypoint { x: r[0], y: r[1] + 60_000.0, z, t: 0.0, action: 5 },
        Waypoint { x: r[0], y: r[1], z: r[2] + 1500.0, t: 0.0, action: 7 },
    ];
    let mut jets = vec![
        jet(&dir, Vec3::new(r[0], r[1] + 90_000.0, z), 220.0, true),
        jet(&dir, Vec3::new(r[0] + 1500.0, r[1] + 90_500.0, z), 220.0, true),
    ];
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = route.clone();
        flight.add(i as u8 + 1, i == 1, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1));
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    let stopped = |p: &Pair, i: usize| {
        let s = p.jets[i].0.state();
        let v = s.velocity;
        s.on_ground && (v[0] * v[0] + v[1] * v[1]).sqrt() < 1.5
    };
    let mut landed = [None, None];
    while p.t < 2400.0 && landed.iter().any(Option::is_none) {
        p.step(5.0);
        for (i, l) in landed.iter_mut().enumerate() {
            if l.is_none() && p.jets[i].0.state().on_ground {
                *l = Some(p.t);
            }
        }
        if (p.t as i64) % 300 == 0 {
            let v = p.jets[0].0.ap_view();
            println!(
                "{:.0} s: #1 {} mode {} at {:.0} m, {:.0} km from Ramon",
                p.t,
                p.jets[0].1.stage(),
                p.jets[0].1.mode(),
                v.pos[2],
                (v.pos - r).length() / 1000.0
            );
        }
    }
    println!("landed at {landed:?} s");
    assert!(landed.iter().all(Option::is_some), "both jets land: {landed:?}");
    p.step(120.0);
    for (i, (fm, _)) in p.jets.iter().enumerate() {
        let d = (fm.ap_view().pos - r).length();
        assert!(d < 5000.0, "#{} at Ramon: {d:.0} m", i + 1);
    }
    let t0 = p.t;
    while !stopped(&p, 0) && p.t - t0 < 600.0 {
        p.step(1.0);
    }
    assert!(stopped(&p, 0), "the lead stops");
}

/// A campaign strike day's legs at their real lengths (Epic Fury day 1: Ramon to Kermanshah, about 1,220 km; the tanker
/// 650 km out, the push 60 km short, home over the descent point; modern-iaf/data/campaigns/epic_fury.json `rules`,
/// iaf_campaign `DESCENT_KM`), flown by the player's jet as
/// the lead under a test's pilot and an AI wingman over flat ground at the cruise height: neither turns home on its
/// fuel before the target (refuelled to full at the tanker), and both land at Ramon with fuel left.
#[test]
fn a_test_pilots_lead_flies_a_strike_days_legs_on_its_fuel() {
    strike_legs(Legs {
        base: "Ramon",
        ty: ("F-16I", false),
        jets: 4,
        far: 1220.0,
        climb: 600.0,
        load: None,
        tanks: 0.0,
        wait: 280.0,
        home_tanker: false,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (60.0, 7600.0),
    });
}

/// The Baz's strike load, kg and drag index (the records' of modern-iaf/data/db/weapons), before and after its bombs:
/// three GBU-31(V)3 (981 kg, 14.9), four Python 5 (105, 2.9), two AIM-7M (230, 4.6), an AIM-120 (161.5, 3.6) and the
/// EL/L-8222 (100, 6.0).
const BAZ_STRIKE: [(f32, f32); 2] = [(4084.5, 75.1), (1141.5, 30.4)];

/// The Baz's farthest strike (Tel Nof to the Khojir plant, 1,618 km) with its strike load and conformal tanks, by the
/// same legs, with a second visit to the tanker on the way home (the record's `tanker_home_km`); the take-off and the
/// climb of the heavier jet 1,600 kg (inferred).
#[test]
fn the_baz_flies_its_farthest_strikes_legs_on_its_fuel() {
    strike_legs(Legs {
        base: "TelNof",
        ty: ("F-15C", true),
        jets: 4,
        far: 1618.0,
        climb: 1600.0,
        load: Some(BAZ_STRIKE),
        tanks: 0.0,
        wait: 1310.0,
        home_tanker: true,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (60.0, 7600.0),
    });
}

/// The same with the lead half an hour late on the way home: it flies home at its cruise all the same. At the route's
/// top speed, 300 m/s, the wingmen landed on their reserve.
#[test]
fn the_baz_late_on_its_way_home_saves_its_fuel() {
    let left = strike_legs(Legs {
        base: "TelNof",
        ty: ("F-15C", true),
        jets: 4,
        far: 1618.0,
        climb: 1600.0,
        load: Some(BAZ_STRIKE),
        tanks: 0.0,
        wait: 1310.0,
        home_tanker: true,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 1800.0,
        run: (60.0, 7600.0),
    });
    assert!(left.iter().all(|&kg| kg > 1300.0), "{left:?}");
}

/// The Sufa's farthest strike (Ramon to the Khojir plant, 1,675 km), the same: two GBU-31(V)3, two Python 5 and two
/// 370 US gal tanks (201 kg empty, 919 kg of fuel each; drag index 19.1), the wingmen's tanks full too.
#[test]
fn the_sufa_flies_its_farthest_strikes_legs_on_its_fuel() {
    strike_legs(Legs {
        base: "Ramon",
        ty: ("F-16I", false),
        jets: 4,
        far: 1675.0,
        climb: 1000.0,
        load: Some([(2574.0, 73.8), (612.0, 44.0)]),
        tanks: 1838.0,
        wait: 280.0,
        home_tanker: true,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (60.0, 7600.0),
    });
}

/// The Ra'am's farthest strike (Hatzerim to the Khojir plant, 1,656 km), the same: four GBU-31(V)3 and two 610 US gal
/// tanks.
#[test]
fn the_raam_flies_its_farthest_strikes_legs_on_its_fuel() {
    let load = Some([(4920.0, 128.0), (996.0, 68.4)]);
    strike_legs(Legs {
        base: "Hatzerim",
        ty: ("F-15I", false),
        jets: 4,
        far: 1656.0,
        climb: 1700.0,
        load,
        tanks: 3118.0,
        wait: 1890.0,
        home_tanker: true,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (60.0, 7600.0),
    });
}

/// The Adir's farthest strike (Nevatim to the Khojir plant, 1,634 km), its two GBU-31 inside, no external tanks: home on
/// the one refuelling.
#[test]
fn the_adir_flies_its_farthest_strikes_legs_on_one_refuelling() {
    let load = Some([(2285.0, 0.0), (323.0, 0.0)]);
    strike_legs(Legs {
        base: "Nevatim",
        ty: ("F-35I", false),
        jets: 4,
        far: 1634.0,
        climb: 1200.0,
        load,
        tanks: 0.0,
        wait: 360.0,
        home_tanker: false,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (60.0, 7600.0),
    });
}

/// The Adirs' stand-off run on the same route (epic_fury.json `standoff`: 8 GBU-39 inside, the push point 100 km short
/// and 10,500 m from there to the target): home on the one refuelling.
#[test]
fn the_adirs_stand_off_run_flies_home_on_one_refuelling() {
    let load = Some([(1645.0, 0.0), (323.0, 0.0)]);
    strike_legs(Legs {
        base: "Nevatim",
        ty: ("F-35I", false),
        jets: 4,
        far: 1634.0,
        climb: 1200.0,
        load,
        tanks: 0.0,
        wait: 360.0,
        home_tanker: false,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.0,
        late: 0.0,
        run: (100.0, 10_500.0),
    });
}

/// The same run with the lead ahead of its time from the tanker to the target: it arrives early at its economical
/// cruise. Slowing to 188 m/s at 11 km to lose the time, the wingmen in its slot ran dry.
#[test]
fn the_adirs_lead_ahead_of_its_time_keeps_its_cruise() {
    let load = Some([(1645.0, 0.0), (323.0, 0.0)]);
    strike_legs(Legs {
        base: "Nevatim",
        ty: ("F-35I", false),
        jets: 4,
        far: 1634.0,
        climb: 1200.0,
        load,
        tanks: 0.0,
        wait: 360.0,
        home_tanker: false,
        gap: 0.5,
        kmh: STRIKE_KMH,
        early: 1.3,
        late: 0.0,
        run: (100.0, 10_500.0),
    });
}

/// The wingmen of a strike 15 km behind one another after their take-offs (Tel Nof, one runway: 74 s apart) catch their
/// lead at the strikes' speed, and the Baz's follow one at 1,000 km/h, and come to the tanker with fuel in hand.
#[test]
fn the_wingmen_join_up_from_their_take_offs_on_their_fuel() {
    for (base, ty, climb, kg_di, tanks, kmh) in [
        ("TelNof", ("F-15C", true), 1600.0, BAZ_STRIKE[0], 0.0, STRIKE_KMH),
        ("TelNof", ("F-15C", true), 1600.0, BAZ_STRIKE[0], 0.0, 1000.0),
        ("Ramon", ("F-16I", false), 1000.0, (2574.0, 73.8), 1838.0, STRIKE_KMH),
        ("Hatzerim", ("F-15I", false), 1700.0, (4920.0, 128.0), 3118.0, STRIKE_KMH),
        ("Nevatim", ("F-35I", false), 1200.0, (2285.0, 0.0), 0.0, STRIKE_KMH),
    ] {
        strike_legs(Legs {
            base,
            ty,
            jets: 4,
            far: 1600.0,
            climb,
            load: Some([kg_di; 2]),
            tanks,
            wait: 0.0,
            home_tanker: false,
            gap: 15.0,
            kmh,
            early: 1.0,
            late: 0.0,
            run: (60.0, 7600.0),
        });
    }
}

/// The Baz with its strike load, conformal tanks and full fuel leaves Tel Nof's runway under the AI.
#[test]
fn the_baz_takes_off_with_its_strike_load() {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm)") };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let base = bases.iter().find(|b| b.name == "TelNof").unwrap();
    let r = Vec3::new(base.lineup[0] as f64, base.lineup[1] as f64, base.lineup[2] as f64);
    let out = Waypoint { x: r[0], y: r[1] + 30_000.0, z: r[2] + 3000.0, t: 0.0, action: 0 };
    let mut jets: Vec<_> = (0..2)
        .map(|k| {
            let h = &base.hangars[k];
            jet_with(&dir, ("F-15C", true), Vec3::new(h.x as f64, h.y as f64, r[2]), h.hdg, 0.0, false)
        })
        .collect();
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = vec![out];
        let (kg, di) = BAZ_STRIKE[0];
        fm.set_stores(kg, di * 0.5e-4, di * 0.5e-4);
        flight.add(i as u8 + 1, i == 1, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1));
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    p.flight.start_up(0.0);
    let ground_speed = |p: &Pair, i: usize| p.jets[i].0.ap_view().vel.length();
    let mut roll = [None, None];
    let mut run = [None, None];
    while p.t < 1200.0 && run.iter().any(Option::is_none) {
        p.step(0.25);
        for i in 0..2 {
            let s = p.jets[i].0.state();
            let pos = p.jets[i].0.ap_view().pos;
            if !s.on_ground && run[i].is_none() {
                run[i] = roll[i].map(|a: Vec3| ((pos - a).length(), ground_speed(&p, i), p.jets[i].0.state().fuel_kg));
            } else if s.on_ground && (ground_speed(&p, i) < 15.0 || roll[i].is_none()) {
                roll[i] = Some(pos);
            }
        }
    }
    println!("take-off run m, speed m/s, fuel kg: {run:?}");
    // Tel Nof's shortest runway is about 2,400 m (OurAirports).
    assert!(run.iter().all(|x| x.is_some_and(|x| x.0 < 2000.0)), "both take off: {run:?}");
    p.step(60.0);
    assert!((0..2).all(|i| !p.jets[i].0.state().on_ground), "and climb away");
}

/// A strike's legs ([`strike_legs`]).
struct Legs<'a> {
    base: &'a str,
    /// The type, with conformal tanks or not.
    ty: (&'a str, bool),
    /// How many jets.
    jets: usize,
    /// The target's distance, km.
    far: f64,
    /// The fuel used by the start of the cruise, kg.
    climb: f32,
    /// The stores (kg, drag index) to the target and after it.
    load: Option<[(f32, f32); 2]>,
    /// The external tanks' fuel, kg.
    tanks: f32,
    /// The fuel the first jet burns at the tanker on the way out while the others fill, kg (`tests/refuel_queue.rs`);
    /// each later one a third less.
    wait: f32,
    /// They refuel again on the way home.
    home_tanker: bool,
    /// Each wingman starts this far behind the one before, km; over 1 the flight is flown to the tanker only.
    gap: f64,
    /// The route's planned speed, km/h.
    kmh: f64,
    /// The push point short of the target (km) and the height from there to the target (m).
    run: (f64, f64),
    /// The route's times past the tanker are this much longer than the planned speed's: the lead is ahead of them.
    early: f64,
    /// The way home's planned times are this much sooner, s: the lead is late on it, as after a long refuelling.
    late: f64,
}

/// The planned cruise speed, km/h (epic_fury.json `strike_kmh`). At 550 a loaded four-ship holds formation near its
/// slowest and wingmen of all four jets run dry.
const STRIKE_KMH: f64 = 900.0;
/// A strike's jets come to the tanker on the way home with at least this, kg: 500 over the reserve they turn home
/// alone at.
const AT_TANKER_KG: f32 = 1300.0;

/// The strike flown out and home: each jet refuels to full at the tanker, 650 km out, and lands with fuel left (returned,
/// kg by jet; empty when skipped).
fn strike_legs(l: Legs) -> Vec<f32> {
    let Legs { base, ty, far, climb, load, tanks, wait, home_tanker, gap, kmh, run, early, late, .. } = l;
    let Some(dir) = own() else {
        println!("skipped: no assets/converted/own (iaf-sim fm)");
        return vec![];
    };
    let bases = iaf_flight::airbase::Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let field = bases.iter().find(|b| b.name == base).unwrap();
    let r = Vec3::new(field.lineup[0] as f64, field.lineup[1] as f64, field.lineup[2] as f64);
    let (z, v) = (r[2] + 7600.0, kmh / 3.6);
    let at = |km: f64, z: f64, action: i32| {
        let t = km * 1000.0 / v * if km > 650.0 { early } else { 1.0 };
        Waypoint { x: r[0], y: r[1] + km * 1000.0, z, t, action }
    };
    // (Home over the descent point 100 km short of the base, iaf_campaign `DESCENT_KM`.)
    let home = Waypoint { t: far * 2e3 / v - late, ..at(0.0, r[2] + 1500.0, 7) };
    let route = vec![
        at(650.0, z, 0),
        at(far - run.0, r[2] + run.1, 0),
        at(far, r[2] + run.1, 5),
        Waypoint { t: (far * 2.0 - 100.0) * 1e3 / v - late, ..at(100.0, z, 0) },
        home,
    ];
    let start = |k: f64| Vec3::new(r[0] + 1500.0 * k, r[1] + 30_000.0 - 1000.0 * gap * k, z);
    let mut jets: Vec<_> = (0..l.jets).map(|k| jet_with(&dir, ty, start(k as f64), 0.0, v, true)).collect();
    let mut flight = Flight::default();
    for (i, (fm, ap)) in jets.iter_mut().enumerate() {
        ap.bases = bases.clone();
        ap.route = route.clone();
        if tanks > 0.0 {
            fm.set_fuel_capacity(tanks, 0.0);
        }
        // The take-off and the climb's fuel.
        let kg = fm.fuel_capacity_kg() - climb;
        fm.set_fuel_aboard(kg);
        if let Some([(kg, di), _]) = load {
            fm.set_stores(kg, di * 0.5e-4, di * 0.5e-4);
        }
        flight.add(i as u8 + 1, i > 0, fm, ap);
    }
    assert!(flight.pilot(1, true, &mut jets[0].1));
    let mut p = Pair { jets, flight, t: 0.0, ground: r[2] as f32 };
    let (mut done, mut landed) = ((false, false, false), vec![None; l.jets]);
    while p.t < 6.0 * 3600.0 && landed.iter().any(Option::is_none) {
        p.step(10.0);
        if !done.0 && p.jets[0].0.ap_view().pos[1] > r[1] + 650_000.0 {
            done.0 = true;
            for (i, (fm, _)) in p.jets.iter_mut().enumerate() {
                let kg = fm.state().fuel_kg;
                println!("{:.0} s: #{} at the tanker with {kg:.0} kg", p.t, i + 1);
                assert!(kg >= AT_TANKER_KG, "#{} joins up and reaches the tanker: {kg:.0} kg", i + 1);
                let kg = fm.fuel_capacity_kg() - wait * (3 - i) as f32 / 3.0;
                fm.set_fuel_aboard(kg);
            }
        }
        if done.0 && gap > 1.0 {
            return vec![];
        }
        if !done.1 && p.jets[0].1.wp_index > 2 {
            done.1 = true;
            for (i, (fm, _)) in p.jets.iter_mut().enumerate() {
                println!("{:.0} s: #{} past the target with {:.0} kg", p.t, i + 1, fm.state().fuel_kg);
                if let Some([_, (kg, di)]) = load {
                    fm.set_stores(kg, di * 0.5e-4, di * 0.5e-4);
                }
            }
        }
        if home_tanker && done.1 && !done.2 && p.jets[0].0.ap_view().pos[1] < r[1] + 650_000.0 {
            done.2 = true;
            for (i, (fm, _)) in p.jets.iter_mut().enumerate() {
                let kg = fm.state().fuel_kg;
                println!("{:.0} s: #{} at the tanker again with {kg:.0} kg", p.t, i + 1);
                assert!(kg >= AT_TANKER_KG, "#{} reaches the tanker again: {kg:.0} kg", i + 1);
                // (The lead fills up; the wingmen take what the flight lets them, as tanker.gd does.)
                fm.add_fuel(p.flight.refuel_room(i as u8 + 1, fm.fuel_capacity_kg() - kg));
            }
        }
        // No jet hangs on its stall between the tanker and the target (the climb to the run's height).
        if done.0 && !done.1 {
            for (i, (fm, _)) in p.jets.iter().enumerate() {
                let speed = fm.ap_view().vel.length();
                assert!(speed >= 150.0, "#{} at {speed:.0} m/s at {:.0} s", i + 1, p.t);
            }
        }
        for (i, m) in p.flight.members.iter().enumerate() {
            // (The lead's route: a wingman flies its slot.)
            let past = p.jets[0].1.wp_index > 2;
            assert!(
                past || (m.mode != iaf_flight::autopilot::MODE_GO_HOME && !m.rtb),
                "#{} home before the target at {:.0} s ({:.0} kg)",
                i + 1,
                p.t,
                m.fuel_kg
            );
            if landed[i].is_none() && p.jets[i].0.state().on_ground {
                landed[i] = Some((p.t, p.jets[i].0.state().fuel_kg));
            }
        }
    }
    println!("landed (s, kg): {landed:?}");
    assert!(
        landed.iter().all(|l| l.is_some_and(|l| l.1 > iaf_ai::flight::RESERVE_KG)),
        "all land with fuel: {landed:?}"
    );
    for (i, (fm, _)) in p.jets.iter().enumerate() {
        let d = (fm.ap_view().pos - r).length();
        assert!(d < 5000.0, "#{} at {base}: {d:.0} m", i + 1);
    }
    landed.iter().flatten().map(|l| l.1).collect()
}
