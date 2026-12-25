//! A whole campaign resolved by numbers, headless (campaign-plan.md §17 phase 1).

use iaf_campaign::{Live, LiveUnit, Record, State, debrief, map_missing, record, records, refusal};

fn play(seed: u64) -> (State, u32) {
    let r = record("epic_fury").unwrap();
    let mut s = State::new(r, seed);
    s.prologue_flown = true;
    let mut days = 0;
    while s.status == "in_progress" {
        s.plan(r, "f16i");
        let v = s.day_view(r);
        assert!(v["packages"].as_array().is_some_and(|p| !p.is_empty()), "day {} has packages", s.day);
        // The state round-trips through its saved JSON text.
        s = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
        s.resolve(r, None);
        days += 1;
        assert!(days <= r.days, "the war ends by its last day");
    }
    (s, days)
}

#[test]
fn records_parse_with_content_where_built() {
    let ids: Vec<&str> = records().iter().map(|r| r.id.as_str()).collect();
    assert_eq!(ids, ["epic_fury", "near_future"]);
    assert!(record("epic_fury").unwrap().has_content());
    assert!(!record("near_future").unwrap().has_content());
    let r = record("epic_fury").unwrap();
    assert_eq!(r.date(1), "2026-02-28");
    assert_eq!(r.date(4), "2026-03-03");
    assert_eq!(r.date(40), "2026-04-08");
}

#[test]
fn a_whole_campaign_ends_the_same_way_from_the_same_seed() {
    let (a, days) = play(7);
    let (b, _) = play(7);
    assert!(a.status == "won" || a.status == "lost", "{}", a.status);
    assert_eq!(serde_json::to_string(&a).unwrap(), serde_json::to_string(&b).unwrap());
    assert!(days > 1);
    let r = a.results.unwrap();
    assert_eq!(r["status"], a.status.as_str());
}

#[test]
fn the_day_plans_picks_and_refuses() {
    let r = record("epic_fury").unwrap();
    let mut s = State::new(r, 1);
    s.day = 4;
    s.plan(r, "f16i");
    let ato = s.ato.clone().unwrap();
    let fl = ato.flights();
    // The default pick flies the Hangar's jet, numbered Kidon 1.
    assert_eq!(fl[ato.pick].1.unit, "f16i");
    assert_eq!(ato.numbers()[ato.pick], 1);
    // A pair, the tanker and a jet the sim does not fly are refused; the pick renumbers.
    for (i, (_, f)) in fl.iter().enumerate() {
        let can = f.count == 4 && ["f16i", "f35i", "f16d", "f15i"].contains(&f.unit.as_str());
        assert_eq!(refusal(r, &s, i).is_none(), can, "{} × {}", f.unit, f.count);
        if can {
            s.pick(r, i).unwrap();
            assert_eq!(s.ato.as_ref().unwrap().numbers()[i], 1);
        } else {
            assert!(s.pick(r, i).is_err());
        }
    }
    // A squadron without jets left refuses its flights.
    let f35 = fl.iter().position(|(_, f)| f.unit == "f35i" && f.count == 4).unwrap();
    s.squadrons.get_mut("140").unwrap().jets_lost = 14;
    assert_eq!(refusal(r, &s, f35), Some("cmp_refuse_jets"));
}

#[test]
fn the_map_rule_names_the_missing_terrain() {
    let r = record("epic_fury").unwrap();
    let dir = std::env::temp_dir().join(format!("iaf-campaign-map-{}", std::process::id()));
    std::fs::create_dir_all(dir.join("israel")).unwrap();
    std::fs::write(dir.join("israel/meta.json"), "{}").unwrap();
    assert_eq!(map_missing(r, &dir), ["iran"]);
    std::fs::create_dir_all(dir.join("iran")).unwrap();
    std::fs::write(dir.join("iran/meta.json"), "{}").unwrap();
    assert!(map_missing(r, &dir).is_empty());
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn a_saved_war_fits_a_changed_record() {
    let r = record("epic_fury").unwrap();
    let mut v = serde_json::to_value(State::new(r, 3)).unwrap();
    // An older war: a target and a squadron it never saw, a field it did not have, a target's count grown smaller.
    let o = v.as_object_mut().unwrap();
    let tid = o["targets"].as_object().unwrap().keys().next().unwrap().clone();
    o["targets"].as_object_mut().unwrap().remove(&tid);
    o["squadrons"].as_object_mut().unwrap().remove("140");
    o.remove("aircrew_missing");
    let other = o["targets"].as_object().unwrap().keys().next().unwrap().clone();
    o["targets"][&other]["left"] = 99.into();
    let mut s: State = serde_json::from_value(v).unwrap();
    s.fit(r);
    assert!(s.targets.contains_key(&tid) && s.squadrons.contains_key("140"));
    let count = r.groups.iter().flat_map(|g| &g.targets).find(|t| t.id == other).unwrap().count;
    assert_eq!(s.targets[&other].left, count);
    s.prologue_flown = true;
    s.plan(r, "f16i");
    s.resolve(r, None);
    assert_eq!(s.day, 2, "the fitted war resolves its day");
}

/// Epic Fury with the Baz offered or not: its squadrons' `soon` (the switch of research/f15baz.md §8.2).
fn with_the_baz(offered: bool) -> Record {
    let mut r = record("epic_fury").unwrap().clone();
    r.squadrons.iter_mut().filter(|s| s.unit == "f15c").for_each(|s| s.soon = !offered);
    r
}

#[test]
fn the_squadrons_of_a_soon_jet_are_the_hangars() {
    let fe = include_str!("../../../modern-iaf/menu/front_end.gd");
    let list = |name: &str| {
        let t = fe.split_once(&format!("const {name} := [")).unwrap().1.split_once("\n]").unwrap().0;
        t.lines().filter_map(|l| l.split_once("\"unit\": \"")?.1.split_once('"')).map(|x| x.0).collect::<Vec<_>>()
    };
    let (jets, soon) = (list("JETS"), list("SOON"));
    for sq in record("epic_fury").unwrap().squadrons.iter().filter(|s| s.player) {
        assert_eq!(sq.soon, soon.contains(&sq.unit.as_str()), "{}: soon as the Hangar's row", sq.id);
        assert_ne!(sq.soon, jets.contains(&sq.unit.as_str()), "{}: in JETS once it is offered", sq.id);
    }
}

#[test]
fn the_baz_takes_its_cap_turns_once_it_is_offered() {
    let (before, then) = (with_the_baz(false), with_the_baz(true));
    let mut seen = 0;
    for seed in 0..40 {
        let plan = |r: &Record| {
            let mut s = State::new(r, seed);
            s.prologue_flown = true;
            s.day = 2;
            s.plan(r, "f15c");
            s
        };
        let (a, mut b) = (plan(&before), plan(&then));
        assert!(a.ato.as_ref().unwrap().flights().iter().all(|(_, f)| f.unit != "f15c"), "no Baz before it is offered");
        let ato = b.ato.clone().unwrap();
        let baz: Vec<_> = ato.flights().into_iter().filter(|(_, f)| f.unit == "f15c").map(|(_, f)| f.clone()).collect();
        assert!(baz.iter().all(|f| f.task == "cap" && f.count == 4 && f.base == "tel_nof"), "CAP four-ships only");
        assert_eq!(ato.defensive, !baz.is_empty(), "on every defensive day, on no other");
        if !ato.defensive {
            continue;
        }
        seen += 1;
        for p in ato.packages.iter().filter(|p| p.task == "cap") {
            let sqs: Vec<&str> = p.flights.iter().map(|f| f.squadron.as_str()).collect();
            assert_eq!(sqs, ["109", "133", "106", "69"], "each CAP squadron one turn");
        }
        // The Hangar's Baz gets its flight by default: from Tel Nof, with the air patrol load.
        assert_eq!(ato.flights()[ato.pick].1.unit, "f15c");
        let m = b.mission(&then).unwrap();
        assert_eq!((&m["start"]["unit"], &m["start"]["base"]), (&"f15c".into(), &"Tel Nof".into()));
        assert_eq!(m["loadout"]["5"], "tank-610");
        assert!(m["loadout"].get("0").is_none(), "no conformal tanks by default");
        let met: u64 = m["raid"]["waves"].as_array().unwrap().iter().map(|w| w["count"].as_u64().unwrap()).sum();
        let live: Live = serde_json::from_value(
            serde_json::json!({"jets": [{"lost": false}, {"lost": true}], "cap": {"met": met, "passed": 0}}),
        )
        .unwrap();
        let res = b.resolve(&then, Some(&live));
        assert_eq!(debrief(&res, &live)["pass"], true);
        assert_eq!(b.day, 3);
    }
    assert!(seen > 0, "a defensive day");
}

#[test]
fn a_war_saved_before_the_baz_goes_on() {
    // Day 3 of a war saved by the build before 133 and 106 Squadrons were in the record, its day planned.
    let old = include_str!("war_before_baz.json");
    for r in [&with_the_baz(false), &with_the_baz(true)] {
        let mut s: State = serde_json::from_str(old).unwrap();
        assert!(s.day == 3 && !s.squadrons.contains_key("133") && s.squadrons["201"].jets_lost == 1);
        s.fit(r);
        assert_eq!((s.squadrons["133"].jets_lost, s.squadrons["201"].jets_lost), (0, 1), "added fresh, the rest kept");
        let fl = s.ato.as_ref().unwrap().flights().len();
        let can = (0..fl).find(|i| refusal(r, &s, *i).is_none()).expect("its planned day can still be flown");
        s.pick(r, can).unwrap();
        assert!(s.mission(r).is_some());
        while s.status == "in_progress" {
            s.resolve(r, None);
            s.plan(r, "f16i");
        }
        assert!(s.status == "won" || s.status == "lost", "{}", s.status);
    }
}

#[test]
fn a_big_salvo_makes_a_defensive_day_with_cap_stations() {
    let r = record("epic_fury").unwrap();
    let (mut seen, mut ordinary) = (0, 0);
    for seed in 0..40 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        s.day = 2;
        s.plan(r, "f16i");
        let ato = s.ato.clone().unwrap();
        let caps: Vec<_> = ato.packages.iter().filter(|p| p.task == "cap").collect();
        let strikes = ato.packages.iter().filter(|p| matches!(p.task.as_str(), "strike" | "sead" | "hunt")).count();
        if !ato.defensive {
            ordinary += 1;
            assert_eq!(caps.len(), 1, "an ordinary day: one CAP of pairs");
            assert!(caps[0].flights.iter().all(|f| f.count == 2 && f.squadron == "109"), "the Barak's own CAP");
            continue;
        }
        seen += 1;
        assert!(ato.salvo > 1.0);
        assert_eq!(caps.len(), r.cap_stations.len(), "a defensive day: a CAP package per station");
        for p in &caps {
            assert!(p.flights.len() >= 2 && p.flights.iter().all(|f| f.count == 4), "four-ships in turns");
            let w = p.window.unwrap();
            let turns = p.flights.len() as u32 * r.rules.cap_turn_min;
            assert!(turns >= w[1] - w[0], "the turns cover the window");
            let sqs: Vec<&str> = p.flights.iter().map(|f| f.squadron.as_str()).collect();
            assert_eq!(&sqs[..2], ["109", "69"], "the CAP squadrons' four-ships take turns: {sqs:?}");
        }
        assert!(strikes <= 2, "one objective (and its SEAD) on a defensive day: {strikes}");
        // Each station's CAP four-ship flies its station's raid with the day's drones (§14).
        let fl = ato.flights();
        let mut met = 0;
        for (i, (pi, f)) in fl.iter().enumerate() {
            if f.task != "cap" || ato.starts()[*pi] != i {
                continue;
            }
            s.pick(r, i).unwrap();
            let m = s.mission(r).expect("a CAP four-ship's mission");
            let waves = m["raid"]["waves"].as_array().unwrap();
            met = waves.iter().map(|w| w["count"].as_u64().unwrap()).sum::<u64>() as u32;
            assert!((4..=30).contains(&met), "the sector's drones: {met}");
            assert!(m["raid"]["batteries"].as_array().is_some_and(|b| !b.is_empty()));
            assert_eq!(m["start"]["task"], "cap");
        }
        // Flown: the sector's drones all down in the air; that station's row counts them.
        let live: Live =
            serde_json::from_value(serde_json::json!({"jets": [{"lost": false}], "cap": {"met": met, "passed": 0}}))
                .unwrap();
        let picked = s.ato.as_ref().unwrap().pick;
        let res = s.resolve(r, Some(&live));
        let caps: Vec<_> = res["packages"].as_array().unwrap().iter().filter(|p| p["task"] == "cap").collect();
        assert_eq!(caps.len(), r.cap_stations.len(), "each station has its results row");
        let row = caps.iter().flat_map(|p| p["rows"].as_array().unwrap()).find(|r| r["picked"] == true).unwrap();
        let of = row["detail"]["of"].as_array().unwrap();
        assert!(of[0].as_u64().unwrap() >= u64::from(met.min(of[1].as_u64().unwrap() as u32)), "{picked}: {row}");
        // The debrief checks the flight's own sector: all down passes; one passed fails.
        let d = debrief(&res, &live);
        assert_eq!(d["pass"], true, "{d}");
        assert_eq!(d["checks"][0]["target"]["value"], met, "{d}");
        let leak: Live =
            serde_json::from_value(serde_json::json!({"jets": [{"lost": false}], "cap": {"met": met, "passed": 1}}))
                .unwrap();
        let d = debrief(&res, &leak);
        assert_eq!(d["pass"], false, "{d}");
        assert_eq!(d["checks"][0]["flown"]["value"], met - 1, "{d}");
    }
    assert!(seen > 0 && ordinary > 0, "both kinds of day: {seen} defensive, {ordinary} ordinary");
}

#[test]
fn every_target_has_its_own_sourced_place_near_its_area() {
    let r = record("epic_fury").unwrap();
    let raw: serde_json::Value =
        serde_json::from_str(include_str!("../../../modern-iaf/data/campaigns/epic_fury.json")).unwrap();
    for g in &r.groups {
        let a = &r.areas[&g.area];
        for t in &g.targets {
            assert!(raw["sources"][format!("places.{}", t.id)].is_string(), "{}: its place's source", t.id);
            let (lat, lon) = t.at();
            let (dy, dx) = ((lat - a.lat) * 111.0, (lon - a.lon) * 111.0 * a.lat.to_radians().cos());
            assert!(dy.hypot(dx) < 100.0, "{} stands {:.0} km from {}", t.id, dy.hypot(dx), g.area);
        }
    }
}

#[test]
fn an_s300_area_has_its_network_with_its_battery() {
    let r = record("epic_fury").unwrap();
    let mut seen = 0;
    for seed in 0..4 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            let fl = s.ato.as_ref().unwrap().flights().len();
            let can: Vec<usize> = (0..fl).filter(|i| refusal(r, &s, *i).is_none()).collect();
            for i in can {
                s.pick(r, i).unwrap();
                let Some(m) = s.mission(r) else { continue };
                let c = &m["campaign"];
                let s300 = c["sites"].as_array().unwrap().iter().any(|u| u["kind"] == "s300");
                let nets = c["nets"].as_array().map_or(0, Vec::len);
                assert_eq!(nets, usize::from(s300), "one network with a standing S-300: {c}");
                if s300 {
                    seen += 1;
                    assert!(c["nets"][0]["radar"]["lat"].is_f64() && c["nets"][0]["post"]["lon"].is_f64());
                }
            }
            s.resolve(r, None);
        }
    }
    assert!(seen > 0, "a day against an S-300 area");
}

#[test]
fn a_day_over_tehran_meets_its_yak130_pair() {
    // The area's enemy patrol (campaign-plan.md §3, §9.4 item 2): a day whose target is in Tehran writes the pair of
    // Yak-130s on CAP over the city facing home; a day elsewhere writes none.
    let r = record("epic_fury").unwrap();
    let area = |t: &str| r.groups.iter().find(|g| g.targets.iter().any(|x| x.id == t)).map(|g| g.area.clone());
    let (mut tehran, mut other) = (0, 0);
    for seed in 0..4 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            let fl = s.ato.as_ref().unwrap().flights().len();
            let can: Vec<usize> = (0..fl).filter(|i| refusal(r, &s, *i).is_none()).collect();
            for i in can {
                s.pick(r, i).unwrap();
                let Some(m) = s.mission(r) else { continue };
                let f = s.ato.as_ref().unwrap().flights()[i].1;
                if f.task == "cap" {
                    continue;
                }
                let flights = m["campaign"]["flights"].as_array().cloned().unwrap_or_default();
                if f.targets.first().and_then(|t| area(t)).as_deref() == Some("tehran") {
                    tehran += 1;
                    assert_eq!(flights.len(), 1, "the Tehran day's patrol: {flights:?}");
                    let p = &flights[0];
                    assert_eq!((p["unit"].as_str(), p["count"].as_u64()), (Some("yak130"), Some(2)));
                    assert!((p["lat"].as_f64().unwrap() - 35.69).abs() < 0.01 && p["alt_m"].as_f64() > Some(4000.0));
                    // Facing home: Israel lies west of Tehran.
                    assert!((200.0..340.0).contains(&p["heading"].as_f64().unwrap()), "{p}");
                } else {
                    other += 1;
                    assert!(flights.is_empty(), "no patrol away from Tehran: {flights:?}");
                }
            }
            s.resolve(r, None);
        }
    }
    assert!(tehran > 0 && other > 0, "days over Tehran ({tehran}) and elsewhere ({other})");
}

#[test]
fn a_launcher_group_is_hunted_and_its_launchers_come_out_by_the_tot() {
    let r = record("epic_fury").unwrap();
    let mut seen = 0;
    for seed in 0..4 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            let ato = s.ato.clone().unwrap();
            for p in &ato.packages {
                let launchers = r.groups.iter().any(|g| g.id == p.group && g.set == "launchers");
                assert_eq!(launchers, p.task == "hunt", "a launcher group, and only one, is hunted: {}", p.group);
            }
            let fl = ato.flights();
            for i in 0..fl.len() {
                if fl[i].1.task != "hunt" || refusal(r, &s, i).is_some() {
                    continue;
                }
                s.pick(r, i).unwrap();
                let m = s.mission(r).expect("a hunt flight's mission");
                assert_eq!(m["start"]["task"], "strike");
                // The Sufa's hunt carries the Litening and laser bombs, the Ra'am's (built-in pod) small-diameter bombs.
                match fl[i].1.unit.as_str() {
                    "f15i" => assert_eq!(m["loadout"]["4"]["id"], "gbu-39", "the Ra'am's hunt"),
                    _ => assert_eq!(m["loadout"]["5"], "litening", "the hunt's pod"),
                }
                let tels: Vec<_> =
                    m["campaign"]["targets"].as_array().unwrap().iter().filter(|u| u["tel"].is_object()).collect();
                assert!(!tels.is_empty(), "its launchers drive: {}", m["campaign"]);
                // The first leaves its hide 30 minutes before the TOT, of the mission's clock (its start the taxi).
                let tot = ato.packages[fl[i].0].tot_min.unwrap();
                let start = fl[i].1.takeoff_min - r.rules.taxi_min;
                assert_eq!(
                    tels[0]["tel"]["out_s"].as_f64().unwrap(),
                    (f64::from(tot - start) * 60.0 - 1800.0).max(0.0)
                );
                // Their missiles fly west, to Israel.
                let to = tels[0]["tel"]["toward"].as_f64().unwrap();
                assert!((225.0..300.0).contains(&to), "{to}");
                seen += 1;
            }
            s.resolve(r, None);
        }
    }
    assert!(seen > 0, "a hunt flight the player can fly");
}

#[test]
fn the_airbases_shelters_stand_at_their_bases_and_a_day_against_one_writes_and_counts_them() {
    // The airbases set (campaign-plan.md §3, §9.4 items 5 and 8): each base's shelters at their own places, within
    // the airfield (OurAirports' reference point), after the launchers and command in the war's order.
    let r = record("epic_fury").unwrap();
    let near = |a: [f64; 3], b: (f64, f64)| ((a[0] - b.0) * 111.0).hypot((a[1] - b.1) * 111.0 * b.0.to_radians().cos());
    let bases = [
        ("shelters_mehrabad", (35.689, 51.314)),
        ("shelters_isfahan", (32.755, 51.884)),
        ("shelters_tabriz", (38.134, 46.235)),
        ("shelters_nojeh", (35.212, 48.653)),
    ];
    for (id, at) in bases {
        let g = r.groups.iter().find(|g| g.targets.iter().any(|t| t.id == id)).expect(id);
        let t = &g.targets[0];
        assert_eq!((g.set.as_str(), t.unit.as_str(), t.places.len()), ("airbases", "target_shelter", t.count as usize));
        assert_eq!([t.lat, t.lon], [t.places[0][0], t.places[0][1]], "{id}: the aim is its first shelter");
        for p in &t.places {
            assert!(near(*p, at) < 4.0, "{id}: a shelter {:.1} km from its base", near(*p, at));
        }
    }
    // A war with its launchers and command down plans its airbases (one strike flight of the player's jet each).
    let mut s = State::new(r, 3);
    s.prologue_flown = true;
    s.day = 9;
    for t in r.groups.iter().filter(|g| matches!(g.set.as_str(), "launchers" | "command")).flat_map(|g| &g.targets) {
        s.targets.get_mut(&t.id).unwrap().left = 0;
    }
    s.plan(r, "f16i");
    let ato = s.ato.clone().unwrap();
    let fl = ato.flights();
    let i = (0..fl.len())
        .find(|i| fl[*i].1.targets.iter().any(|t| t.starts_with("shelters_")) && refusal(r, &s, *i).is_none())
        .expect("a strike on an airbase the player can fly");
    let id = fl[i].1.targets[0].clone();
    s.pick(r, i).unwrap();
    let m = s.mission(r).unwrap();
    let t = r.groups.iter().flat_map(|g| &g.targets).find(|t| t.id == id).unwrap();
    let units: Vec<_> =
        m["campaign"]["targets"].as_array().unwrap().iter().filter(|u| u["id"] == id.as_str()).collect();
    assert_eq!(units.len(), 4, "its four shelters: {}", m["campaign"]);
    // Its load is the airbases' penetrators (§9.4 item 5: `strike.airbases.<unit>` before `strike.<unit>`).
    let unit = fl[i].1.unit.clone();
    let pens = m["loadout"].as_object().unwrap().values().filter(|v| *v == "gbu-31v3").count();
    let want = r.loadouts[&format!("strike.airbases.{unit}")].values().filter(|v| *v == "gbu-31v3").count();
    assert!(want >= 2 && pens == want, "the {unit}'s load: {}", m["loadout"]);
    let day = s.day_view(r);
    let mut load = day["packages"].as_array().unwrap().iter().flat_map(|p| p["flights"].as_array().unwrap());
    let load = load.find(|f| f["picked"] == true).unwrap()["load"].clone();
    assert_eq!(load[0], serde_json::json!(["GBU-31(V)3", want]), "the day screen's load");
    for (u, p) in units.iter().zip(&t.places) {
        assert_eq!(u["unit"], "target_shelter");
        assert_eq!([u["lat"].as_f64(), u["lon"].as_f64(), u["heading"].as_f64()], p.map(Some));
    }
    // Flown: three shelters down, one hit; the day's row counts them and the set's share moves.
    let mut live = Live::default();
    for k in 0..4 {
        live.units.push(LiveUnit { id: id.clone(), parts: 1, lost: u32::from(k < 3), hit: true });
    }
    let v = s.resolve(r, Some(&live));
    let row = v["packages"]
        .as_array()
        .unwrap()
        .iter()
        .flat_map(|p| p["rows"].as_array().unwrap())
        .find(|row| row["picked"] == true)
        .unwrap();
    assert_eq!((row["result"].as_str(), &row["detail"]["of"]), (Some("destroyed"), &serde_json::json!([3, 4])));
    assert_eq!(s.targets[&id].left, 1);
    assert!(s.goal(r, "airbases") > 0.0);
    // Left to itself, a war reaches its airbases.
    let mut seen = 0;
    for seed in 0..4 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            seen += s.ato.as_ref().unwrap().packages.iter().filter(|p| p.group.starts_with("airbase_")).count();
            s.resolve(r, None);
        }
    }
    assert!(seen > 0, "the wars by seed strike an airbase");
}

/// Phase 8's tuning (campaign-plan.md §8, §15.3, §17 item 8): whole wars by numbers over seeds hold the real war's
/// shares and length. Every war runs to the ceasefire (day 40) with a flight to pick each day; about 550 ballistic
/// missiles a war; 86-92 % of them intercepted pooled, 98 % or more of the drones each war; the launchers about
/// 60-75 % destroyed by the end (the IDF counted about two thirds by 11 March), and most wars won.
#[test]
fn wars_by_numbers_hold_the_real_wars_shares_and_length() {
    let r = record("epic_fury").unwrap();
    let (mut tb, mut tbl, mut won, mut kills) = (0u64, 0u64, 0, 0.0);
    let seeds = 20;
    for seed in 0..seeds {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        let (mut d, mut dl) = (0u64, 0u64);
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            let pick = s.ato.as_ref().unwrap().pick;
            assert!(refusal(r, &s, pick).is_none(), "seed {seed} day {}: a flight to pick", s.day);
            let v = s.resolve(r, None);
            let e = &v["enemy"];
            tb += e["ballistic"][0].as_u64().unwrap();
            tbl += e["ballistic"][1].as_u64().unwrap();
            d += e["drones"][0].as_u64().unwrap();
            dl += e["drones"][1].as_u64().unwrap();
        }
        assert_eq!(s.day, r.days, "seed {seed}: the war runs to its ceasefire ({})", s.status);
        assert!(d > 0 && 1.0 - dl as f64 / d as f64 >= 0.98, "seed {seed}: drones {dl} of {d} landed");
        won += u32::from(s.status == "won");
        kills += s.goal(r, "launchers");
    }
    let share = 1.0 - tbl as f64 / tb as f64;
    assert!((0.86..=0.92).contains(&share), "ballistic intercepted {share:.3}");
    let missiles = tb as f64 / seeds as f64;
    assert!((400.0..=650.0).contains(&missiles), "ballistic missiles a war {missiles:.0}");
    let kills = kills / seeds as f64;
    assert!((0.6..=0.75).contains(&kills), "launchers destroyed {kills:.2}");
    assert!(won * 4 >= seeds as u32 * 3, "wars won {won} of {seeds}");
}

#[test]
fn a_war_saved_with_four_launchers_a_group_keeps_its_share_standing() {
    // Saved before 13 December 2026 (no count kept): three launchers of four left is three quarters of today's count.
    let r = record("epic_fury").unwrap();
    let mut s = State::new(r, 1);
    let t = r.groups.iter().flat_map(|g| &g.targets).find(|t| t.kind == "launchers").unwrap();
    let st = s.targets.get_mut(&t.id).unwrap();
    (st.left, st.count) = (3, 0);
    s.fit(r);
    assert_eq!((s.targets[&t.id].left, s.targets[&t.id].count), (t.count * 3 / 4, t.count));
}

#[test]
fn the_picked_flights_lost_jets_leave_its_squadron_whatever_its_task() {
    // A day with strikes and CAP flights to pick: the war saved in war_before_baz.json, day 3.
    let r = record("epic_fury").unwrap();
    let mut s: State = serde_json::from_str(include_str!("war_before_baz.json")).unwrap();
    s.fit(r);
    let flights: Vec<(String, String)> =
        s.ato.as_ref().unwrap().flights().iter().map(|(_, f)| (f.task.clone(), f.squadron.clone())).collect();
    let mut tasks = vec![];
    for (i, (task, sq)) in flights.iter().enumerate() {
        if refusal(r, &s, i).is_some() {
            continue;
        }
        s.pick(r, i).unwrap();
        let fly = |lost: bool| {
            let live: Live =
                serde_json::from_value(serde_json::json!({"jets": [{"lost": false}, {"lost": lost}]})).unwrap();
            let mut war = s.clone();
            let v = war.resolve(r, Some(&live));
            let (jets, crews) = war.ready(r, sq);
            let day = (v["losses"]["jets"].as_u64().unwrap(), v["losses"]["aircrew"].as_u64().unwrap());
            (jets, crews, war.jets_lost, war.aircrew_missing, day)
        };
        let (a, b) = (fly(false), fly(true));
        assert_eq!(b, (a.0 - 1, a.1 - 1, a.2 + 1, a.3 + 1, (a.4.0 + 1, a.4.1 + 1)), "{task} flight of {sq}");
        tasks.push(task.clone());
    }
    assert!(tasks.iter().any(|t| t == "cap") && tasks.iter().any(|t| t != "cap"), "{tasks:?}");
}
