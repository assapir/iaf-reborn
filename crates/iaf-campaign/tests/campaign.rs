//! A whole campaign resolved by numbers, headless (campaign-plan.md §17 phase 1).

use iaf_campaign::{Live, State, debrief, map_missing, record, records, refusal};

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
        let can = f.count == 4 && ["f16i", "f35i", "f16d"].contains(&f.unit.as_str());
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
            assert!(caps[0].flights.iter().all(|f| f.count == 2));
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
                assert_eq!(m["loadout"]["5"], "litening", "the hunt's pod");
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
