//! A whole campaign resolved by numbers, headless (campaign-plan.md §17 phase 1).

use iaf_campaign::{Live, LiveUnit, State, debrief, map_missing, record, records, refusal};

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
        let can = f.count == 4 && ["f16i", "f35i", "f16d", "f15i", "f15c"].contains(&f.unit.as_str());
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
fn every_squadron_the_player_can_lead_flies_a_jet_of_the_hangar() {
    let fe = include_str!("../../../modern-iaf/menu/front_end.gd");
    let t = fe.split_once("const JETS := [").unwrap().1.split_once("\n]").unwrap().0;
    let jets: Vec<_> = t.lines().filter_map(|l| l.split_once("\"unit\": \"")?.1.split_once('"')).map(|x| x.0).collect();
    for sq in record("epic_fury").unwrap().squadrons.iter().filter(|s| s.player) {
        assert!(jets.contains(&sq.unit.as_str()), "{}: {} in {jets:?}", sq.id, sq.unit);
    }
}

#[test]
fn the_baz_takes_its_cap_turns() {
    let r = record("epic_fury").unwrap();
    let mut seen = 0;
    for seed in 0..40 {
        let mut b = State::new(r, seed);
        b.prologue_flown = true;
        b.day = 2;
        b.plan(r, "f15c");
        let ato = b.ato.clone().unwrap();
        let baz: Vec<_> = ato.flights().into_iter().filter(|(_, f)| f.unit == "f15c").map(|(_, f)| f.clone()).collect();
        assert!(!baz.is_empty() && baz.iter().all(|f| f.count == 4 && f.base == "tel_nof"), "four-ships from Tel Nof");
        let caps = baz.iter().filter(|f| f.task == "cap").count();
        assert_eq!(caps, if ato.defensive { baz.len() } else { 0 }, "CAP on every defensive day, on no other");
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
        let m = b.mission(r).unwrap();
        assert_eq!((&m["start"]["unit"], &m["start"]["base"]), (&"f15c".into(), &"Tel Nof".into()));
        assert_eq!(m["loadout"]["5"], "tank-610");
        assert!(m["loadout"].get("0").is_none(), "no conformal tanks by default");
        let met: u64 = m["raid"]["waves"].as_array().unwrap().iter().map(|w| w["count"].as_u64().unwrap()).sum();
        let live: Live = serde_json::from_value(
            serde_json::json!({"jets": [{"lost": false}, {"lost": true}], "cap": {"met": met, "passed": 0}}),
        )
        .unwrap();
        let res = b.resolve(r, Some(&live));
        assert_eq!(debrief(&res, &live)["pass"], true);
        assert_eq!(b.day, 3);
    }
    assert!(seen > 0, "a defensive day");
}

/// The Baz squadrons' strikes (campaign-plan.md §7.1): on every ordinary day with a strike on the ground one of them,
/// a day each, has a four-ship the player can lead, with its own target, its GBU-31s and the tanker.
#[test]
fn the_baz_strikes_on_every_strike_day() {
    let r = record("epic_fury").unwrap();
    let mut sets = std::collections::BTreeSet::new();
    let (mut shared, mut alone) = (0, 0);
    for seed in 0..12 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f15c");
            let ato = s.ato.clone().unwrap();
            let fl = ato.flights();
            let strikes = ato.packages.iter().filter(|p| p.flights.iter().any(|f| f.task == "strike")).count();
            let baz: Vec<usize> =
                (0..fl.len()).filter(|i| fl[*i].1.unit == "f15c" && fl[*i].1.task == "strike").collect();
            assert_eq!(baz.len(), usize::from(!ato.defensive && strikes > 0), "seed {seed} day {}", s.day);
            let Some(&i) = baz.first() else {
                s.resolve(r, None);
                continue;
            };
            let (p, f) = (&ato.packages[fl[i].0], fl[i].1);
            assert_eq!(f.squadron, if s.day % 2 == 1 { "133" } else { "106" }, "a squadron a day");
            assert_eq!(ato.pick, i, "the Hangar's Baz is the default pick");
            assert!(p.flights.iter().all(|f| f.count == 4 && !f.targets.is_empty()), "{:?}", p.flights);
            assert!(p.tanker && f.takeoff_min < p.tot_min.unwrap());
            let set = &r.groups.iter().find(|g| g.id == p.group).unwrap().set;
            sets.insert(set.clone());
            shared += u32::from(p.flights.len() > 1 && p.flights[0].targets == p.flights[1].targets);
            alone += u32::from(p.flights.len() == 1);
            let m = s.mission(r).unwrap();
            assert_eq!((&m["start"]["base"], &m["start"]["at"]), (&"Tel Nof".into(), &"parking".into()));
            assert!(m["tanker"].is_object());
            let bomb = if set == "airbases" { "gbu-31v3" } else { "gbu-31" };
            for st in ["2", "5", "8"] {
                assert_eq!(m["loadout"][st], bomb, "{set}");
            }
            // Flown with every unit of its first target down: a pass, whatever the package's other flight did.
            let id = f.targets[0].clone();
            let n = ["targets", "sites"].iter().flat_map(|k| m["campaign"][*k].as_array().unwrap());
            let n = n.filter(|u| u["id"] == id.as_str()).count();
            assert!(n > 0, "{id} stands");
            let units = vec![LiveUnit { id, parts: 1, lost: 1, hit: true, ..Default::default() }; n];
            let live = Live { units, jets: vec![Default::default(); 4], cap: None };
            let v = s.resolve(r, Some(&live));
            assert_eq!(debrief(&v, &live)["pass"], true, "seed {seed} day {}: {v}", ato.day);
        }
    }
    assert_eq!(
        sets.iter().map(String::as_str).collect::<Vec<_>>(),
        ["air_defence", "airbases", "command", "production"]
    );
    assert!(shared > 0 && alone > 0, "airbases with the lead squadron {shared}, single targets alone {alone}");
}

/// The Baz strikes take no flight from the Adir (the user, 28 December 2026: "first sam suppression with adir then baz"):
/// from the same war, every day plans the Adir four-ships it plans without the Baz's turns, and on day 1 one more. An
/// Adir four-ship goes ahead of the Baz wherever its target's area has air defences standing; the sites it put out do
/// not stand in the Baz's mission, and both briefings name the other flight.
#[test]
fn the_adir_suppresses_ahead_of_the_baz() {
    let r = record("epic_fury").unwrap();
    let mut without = r.clone();
    without.squadrons.iter_mut().for_each(|s| s.tasks.retain(|t| t != "strike_turn"));
    let adirs = |s: &State| {
        let fl = s.ato.as_ref().unwrap().flights();
        (0..fl.len()).filter(|&i| fl[i].1.unit == "f35i" && refusal(r, s, i).is_none()).collect::<Vec<_>>()
    };
    let (mut led, mut fewer) = (0, 0);
    for seed in 0..12 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            let mut old = s.clone();
            old.plan(&without, "f35i");
            s.plan(r, "f15c");
            let extra = usize::from(s.day == 1);
            assert_eq!(adirs(&s).len(), adirs(&old).len() + extra, "seed {seed} day {}", s.day);
            let ato = s.ato.clone().unwrap();
            let fl = ato.flights();
            if let Some(&(pi, f)) = fl.iter().find(|(_, f)| f.unit == "f15c" && f.task == "strike") {
                let area = |id: &str| &r.groups.iter().find(|g| g.id == id).unwrap().area;
                let here = area(&ato.packages[pi].group);
                let of_area = |x: &&iaf_campaign::Group| x.set == "air_defence" && x.area == *here;
                let sites: Vec<_> = r.groups.iter().filter(of_area).flat_map(|g| &g.targets).collect();
                let site_up = |s: &State| sites.iter().filter(|t| t.kind == "site" && s.fires(t)).count();
                let first = adirs(&s).into_iter().find(|&i| area(&ato.packages[fl[i].0].group) == here);
                assert!(first.is_some() || site_up(&s) == 0, "seed {seed} day {}: sites and no Adir", s.day);
                if let Some(i) = first {
                    led += 1;
                    let (q, a) = fl[i];
                    assert!(ato.packages[q].tot_min < ato.packages[pi].tot_min && a.takeoff_min < f.takeoff_min);
                    let baz = s.mission(r).unwrap();
                    let up = baz["campaign"]["sites"].as_array().unwrap().iter().filter(|u| u["out"] != true).count();
                    assert!(up <= site_up(&s));
                    fewer += u32::from(up < site_up(&s));
                    let text =
                        |m: &serde_json::Value, l: &str| m["briefing"]["purpose"][l].as_str().unwrap().to_string();
                    assert!(text(&baz, "en").contains("Ahead of you") && text(&baz, "he").contains("לפניכם"));
                    let mut mine = s.clone();
                    mine.pick(r, i).unwrap();
                    let adir = mine.mission(r).unwrap();
                    assert!(text(&adir, "en").contains("F-15C") && text(&adir, "he").contains("אחריכם"));
                    if s.day == 1 && seed == 0 {
                        println!(
                            "{}\n{}\n{}\n{}",
                            text(&baz, "en"),
                            text(&baz, "he"),
                            text(&adir, "en"),
                            text(&adir, "he")
                        );
                    }
                }
            }
            s.resolve(r, None);
        }
    }
    assert!(led > 12 && fewer > 0, "{led} strikes behind an Adir, {fewer} with fewer sites");
}

/// Suppression that hits nothing covers nobody, one that hits a site does; a target it destroyed on the way is no miss
/// of the strike after it.
#[test]
fn only_a_suppression_that_hits_covers_the_strike() {
    let mut r = record("epic_fury").unwrap().clone();
    // Every jet near a standing site is lost, none once the area is suppressed.
    (r.rules.loss_per_site, r.rules.stealth, r.rules.suppressed) = (1.0, 0.0, 0.0);
    let mut s = State::new(&r, 1);
    s.prologue_flown = true;
    s.plan(&r, "f35i");
    let ato = s.ato.clone().unwrap();
    let fl = ato.flights();
    let baz = *fl.iter().find(|(_, f)| f.unit == "f15c" && f.task == "strike").unwrap();
    let area = |g: &str| &r.groups.iter().find(|x| x.id == g).unwrap().area;
    let adir = fl
        .iter()
        .position(|(q, f)| f.task == "sead" && area(&ato.packages[*q].group) == area(&ato.packages[baz.0].group));
    s.pick(&r, adir.unwrap()).unwrap();
    let site = &fl[adir.unwrap()].1.targets[0];
    let fly = |units: serde_json::Value| {
        let mut war = s.clone();
        let live: Live =
            serde_json::from_value(serde_json::json!({"jets": [{"lost": false}], "units": units})).unwrap();
        let v = war.resolve(&r, Some(&live));
        (war.squadrons[&baz.1.squadron].jets_lost, v["packages"].to_string())
    };
    assert_eq!(fly(serde_json::json!([{"id": site, "parts": 6, "lost": 0, "hit": false}])).0, 4, "no cover");
    let launcher = serde_json::json!([{"id": site, "parts": 6, "lost": 1, "hit": true, "gone": [2]}]);
    assert_eq!(fly(launcher).0, 4, "a launcher lost: the site still fires");
    let radar_out = serde_json::json!([{"id": site, "parts": 6, "lost": 1, "hit": true, "gone": [1], "out": true}]);
    assert_eq!(fly(radar_out).0, 0, "covered");
    // The Adirs destroy the Baz's radar too: no row for the Baz.
    let radar = &baz.1.targets[0];
    let name = &r.groups.iter().flat_map(|g| &g.targets).find(|t| t.id == *radar).unwrap().name.en;
    let v = fly(serde_json::json!([{"id": site, "parts": 6, "lost": 6}, {"id": radar, "parts": 1, "lost": 1}])).1;
    assert_eq!(v.matches(&format!("\"en\":\"{name}\"")).count(), 1, "{v}");
}

/// The far targets need the tanker on the way home too (campaign-plan.md §7.1): the briefing of every jet that does
/// says so, from its own distance, and the Adir's never.
#[test]
fn the_briefing_sends_the_far_strikes_to_the_tanker_twice() {
    let r = record("epic_fury").unwrap();
    let mut seen = std::collections::BTreeSet::new();
    for seed in 0..12 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f15c");
            let fl: Vec<_> = s.ato.as_ref().unwrap().flights().iter().map(|(_, f)| (*f).clone()).collect();
            for (i, f) in fl.iter().enumerate().filter(|(_, f)| f.task != "cap") {
                if s.pick(r, i).is_err() {
                    continue;
                }
                let m = s.mission(r).unwrap();
                let far = &r.groups.iter().find(|g| g.targets.iter().any(|t| t.id == f.targets[0])).unwrap().area;
                let far = ["tehran", "isfahan"].contains(&far.as_str());
                let again = match f.unit.as_str() {
                    "f35i" => Some(false),
                    "f15c" | "f15i" => Some(true),
                    // Hamadan's targets lie on either side of the Sufa's distance.
                    _ => far.then_some(true),
                };
                let how = &m["briefing"]["how"][0];
                let says = how["en"].as_str().unwrap().contains("refuels again");
                assert_eq!(says, how["he"].as_str().unwrap().contains("מתדלק שוב"), "{how}");
                assert!(again.is_none_or(|a| a == says), "{} {:?}: {how}", f.unit, f.targets);
                seen.insert((f.unit.clone(), says));
                // The day's list keeps the tanker on its track past the flight's last visit, by its own times.
                let ato = s.ato.as_ref().unwrap();
                let window = ato.packages.iter().find(|p| p.task == "tanker").and_then(|p| p.window);
                let (tot, w) = (ato.packages[ato.flights()[i].0].tot_min.unwrap(), window.unwrap());
                let leg =
                    (ato.packages[ato.flights()[i].0].route_km - r.rules.tanker_track_km) / r.rules.strike_kmh * 60.0;
                assert!(f64::from(w[0]) < f64::from(tot) - leg - 100.0, "there on the way out: {w:?}");
                if says {
                    assert!(f64::from(w[1]) > f64::from(tot) + leg + 60.0, "{}: {w:?}, TOT {tot}", f.unit);
                }
                let speed = &m["route"][0]["speed_kmh"];
                assert_eq!(speed.as_f64().unwrap(), 900.0);
                // The route's times hold the taxi and the tanker's minutes: no leg needs more than the strikes' speed.
                let t = |i: usize| m["route"][i]["t_s"].as_f64().unwrap() / 60.0;
                let track = r.rules.tanker_track_km / 15.0;
                assert!((t(0) - f64::from(r.rules.taxi_min) - track).abs() < 0.1, "{}", m["route"]);
                // The leg by the way home: 40 minutes are left at the tanker on the way out (the take-off rounded down
                // to 5).
                let way = t(4) - t(2);
                // (The push point, or the decision point farther out.)
                let spare = t(1) - t(0) - (way - track - (t(2) - t(1)));
                assert!((39.9..45.1).contains(&spare), "{spare}: {}", m["route"]);
            }
            s.resolve(r, None);
        }
    }
    let want = [("f15c", true), ("f15i", true), ("f16i", false), ("f16i", true), ("f35i", false)];
    assert_eq!(seen.iter().map(|(u, a)| (u.as_str(), *a)).collect::<Vec<_>>(), want);
}

/// Two four-ships on one airbase by numbers take half its shelters each: together no more than the one did.
#[test]
fn a_shared_airbase_is_split_between_its_flights() {
    let r = record("epic_fury").unwrap();
    let mut seen = 0;
    for seed in 0..12 {
        let mut s = State::new(r, seed);
        s.prologue_flown = true;
        while s.status == "in_progress" {
            s.plan(r, "f16i");
            let ato = s.ato.clone().unwrap();
            let standing = |s: &State, id: &str| s.targets[id].left;
            let pkg = ato.packages.iter().find(|p| p.group.starts_with("airbase_") && p.flights.len() == 2).cloned();
            let before = pkg.as_ref().map(|p| standing(&s, &p.flights[0].targets[0]));
            let v = s.resolve(r, None);
            let (Some(p), Some(before)) = (pkg, before) else { continue };
            let rows =
                v["packages"].as_array().unwrap().iter().find(|x| x["label"]["en"] == p.label.en.as_str()).unwrap();
            let rows = rows["rows"].as_array().unwrap();
            assert_eq!(rows.len(), 2);
            for row in rows.iter().filter(|x| x["detail"]["of"].is_array()) {
                assert!(row["detail"]["of"][1].as_u64().unwrap() <= u64::from(before.div_ceil(2)), "{row}");
            }
            seen += 1;
        }
    }
    assert!(seen > 0);
}

#[test]
fn a_war_saved_before_the_baz_strikes_goes_on() {
    // Day 4 of a war saved by the build whose Baz squadrons flew CAP only, a strike on one command post planned.
    let r = record("epic_fury").unwrap();
    let mut s: State = serde_json::from_str(include_str!("war_before_baz_strikes.json")).unwrap();
    let flights = |s: &State| s.ato.as_ref().unwrap().flights().iter().map(|(_, f)| (*f).clone()).collect::<Vec<_>>();
    let old = flights(&s);
    s.fit(r);
    s.plan(r, "f15c");
    // (Their take-offs follow the record's speed: later than when they were planned.)
    let who = |fl: &[iaf_campaign::Flight]| {
        fl.iter().map(|f| (f.squadron.clone(), f.count, f.targets.clone())).collect::<Vec<_>>()
    };
    assert_eq!(who(&old), who(&flights(&s)), "the day already planned keeps its flights");
    for (a, b) in old.iter().zip(flights(&s)).filter(|(a, _)| matches!(a.task.as_str(), "strike" | "hunt")) {
        assert!(a.takeoff_min < b.takeoff_min, "{a:?} {b:?}");
    }
    assert!(old.iter().all(|f| f.unit != "f15c"));
    let i = old.iter().position(|f| f.task == "strike").unwrap();
    s.pick(r, i).unwrap();
    assert!(s.mission(r).is_some());
    let mut strikes = 0;
    s.resolve(r, None);
    while s.status == "in_progress" {
        s.plan(r, "f15c");
        strikes += flights(&s).iter().filter(|f| f.unit == "f15c" && f.task == "strike").count();
        s.resolve(r, None);
    }
    assert!(strikes > 0, "the Baz squadrons strike from the next day");
    assert!(s.status == "won" || s.status == "lost", "{}", s.status);
}

#[test]
fn a_war_saved_before_the_baz_goes_on() {
    // Day 3 of a war saved by the build before 133 and 106 Squadrons were in the record, its day planned.
    let old = include_str!("war_before_baz.json");
    let r = record("epic_fury").unwrap();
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
            assert_eq!(&sqs[..2], ["109", "133"], "the CAP squadrons' four-ships take turns: {sqs:?}");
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
        live.units.push(LiveUnit { id: id.clone(), parts: 1, lost: u32::from(k < 3), hit: true, ..Default::default() });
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

/// The war of a strike flight `task` of `unit` in Tehran's area (its S-300's), found by its seed, the flight picked.
fn tehran(unit: &str, task: &str) -> State {
    planned(unit, task, &["tehran"])
}

fn planned(unit: &str, task: &str, areas: &[&str]) -> State {
    let r = record("epic_fury").unwrap();
    for seed in 0..200 {
        let mut s = State::new(r, seed);
        (s.prologue_flown, s.day) = (true, 2);
        s.plan(r, unit);
        let ato = s.ato.clone().unwrap();
        let at = |g: &str| r.groups.iter().find(|x| x.id == g).is_some_and(|x| areas.contains(&x.area.as_str()));
        let i = ato.flights().iter().position(|(p, f)| f.unit == unit && f.task == task && at(&ato.packages[*p].group));
        if let Some(i) = i.filter(|_| !ato.defensive)
            && s.pick(r, i).is_ok()
        {
            return s;
        }
    }
    panic!("no {task} of {unit} over {areas:?}");
}

fn site_of<'a>(m: &'a serde_json::Value, id: &str) -> Option<&'a serde_json::Value> {
    m["campaign"]["sites"].as_array().unwrap().iter().find(|u| u["id"] == id)
}

/// A battery without its track radar is out for the record's nights: no Adirs, no threat, its lost part a wreck; then it
/// fires again. A wreck met is no hit, and a second flight's losses add to the first's.
#[test]
fn a_battery_without_its_radar_is_out_until_repaired() {
    let r = record("epic_fury").unwrap();
    let id = "s300_tehran";
    let site = r.groups.iter().flat_map(|g| &g.targets).find(|t| t.id == id).unwrap();
    let mut s = tehran("f35i", "sead");
    let live = |u: serde_json::Value| -> Live {
        serde_json::from_value(serde_json::json!({"jets": [{"lost": false}], "units": [u]})).unwrap()
    };
    let day = s.day;
    let hit = live(serde_json::json!({"id": id, "parts": 6, "lost": 1, "hit": true, "gone": [1], "out": true}));
    let mut again = s.clone();
    s.resolve(r, Some(&hit));
    assert!(s.targets[id].left == 1 && !s.fires(site));
    assert_eq!((s.targets[id].parts_lost.clone(), s.targets[id].hit_day), (vec![1], day));
    // (A war saved and loaded keeps it.)
    s = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
    let mut out_days = 0;
    while !s.fires(site) && s.targets[id].left > 0 {
        s.plan(r, "f15c");
        let ato = s.ato.clone().unwrap();
        let adirs = ato.flights().iter().any(|(_, f)| f.task == "sead" && f.targets.iter().any(|t| t == id));
        assert!(!adirs, "no suppression of a battery that is out");
        let v = s.day_view(r).to_string();
        assert!(!v.contains("\"site\":\"S-300\""), "no threat ring: {v}");
        // The day by numbers without the strikes that would finish it off.
        s.ato.as_mut().unwrap().packages.retain(|p| p.task == "cap");
        s.resolve(r, None);
        out_days += 1;
    }
    assert_eq!(out_days, r.rules.repair_days - 1, "the night of the hit is the first");
    assert!(s.fires(site) && s.targets[id].parts_lost.is_empty());

    // The wreck met again: nothing hit, no new repair clock; two launchers more: half its parts, destroyed.
    let st = again.targets.get_mut(id).unwrap();
    (st.damaged, st.repair_days, st.parts_lost, st.hit_day) = (true, 1, vec![1], day - 1);
    let mut met = again.clone();
    let wreck = serde_json::json!({"id": id, "parts": 6, "lost": 1, "gone": [1], "was": [1], "out": true});
    let v = met.resolve(r, Some(&live(wreck)));
    assert!(met.targets[id].hit_day == day - 1 && met.fires(site), "repaired on its own day");
    let row = |v: &serde_json::Value| {
        let rows = v["packages"].as_array().unwrap().iter().flat_map(|p| p["rows"].as_array().unwrap());
        rows.filter(|x| x["picked"] == true && x["name"]["en"] == site.name.en.as_str())
            .map(|x| x["result"].as_str().unwrap().to_string())
            .next()
    };
    assert_eq!(row(&v).as_deref(), Some("missed"));
    let more = serde_json::json!({"id": id, "parts": 6, "lost": 3, "gone": [1, 2, 3], "was": [1], "out": true});
    let v = again.resolve(r, Some(&live(more)));
    assert_eq!((again.targets[id].left, row(&v).as_deref()), (0, Some("destroyed")));
}

/// A war saved before the parts were kept: a damaged site is out, its mission is written, and the war goes on.
#[test]
fn a_war_saved_with_a_damaged_battery_goes_on() {
    let r = record("epic_fury").unwrap();
    let mut v = serde_json::to_value(tehran("f15c", "strike")).unwrap();
    let t = v["targets"].as_object_mut().unwrap();
    for x in t.values_mut() {
        x.as_object_mut().unwrap().remove("parts_lost");
    }
    t["s300_tehran"]["damaged"] = true.into();
    t["s300_tehran"]["repair_days"] = 2.into();
    t["s300_tehran"]["hit_day"] = 1.into();
    let mut s: State = serde_json::from_value(v).unwrap();
    s.fit(r);
    let m = s.mission(r).unwrap();
    let u = site_of(&m, "s300_tehran").unwrap();
    assert!(u["out"] == true && u["lost"].is_null(), "{u}");
    assert!(m["campaign"]["decide"].is_null(), "nothing to wait for");
    let text = &m["briefing"]["purpose"];
    assert!(text["en"].as_str().unwrap().contains("S-300 site, Tehran (out of action since day 1)"));
    assert!(text["he"].as_str().unwrap().contains("סוללת S-300, טהרן (מושבתת מיום 1)"), "{text}");
    while s.status == "in_progress" {
        s.resolve(r, None);
        s.plan(r, "f15c");
    }
}

/// The two days as the briefing gives them: the Adirs in high from their push point, each site an aim; the strike's
/// decision point outside the battery's reach, with the AWACS's word by what the suppression did.
#[test]
fn the_strike_waits_for_the_word_outside_the_batterys_reach() {
    let r = record("epic_fury").unwrap();
    let adir = tehran("f35i", "sead").mission(r).unwrap();
    assert_eq!(adir["loadout"]["4"]["id"], "gbu-39");
    let route = adir["route"].as_array().unwrap();
    let target = route.iter().position(|w| w["target"] == true).unwrap();
    assert_eq!(
        (route[target - 1]["alt_m"].as_f64(), route[target]["alt_m"].as_f64()),
        (Some(10_500.0), Some(10_500.0))
    );
    assert_eq!(route[0]["alt_m"], 7600.0, "at the tanker as before");
    assert!(adir["campaign"]["aim"].as_array().unwrap().iter().any(|a| a == "s300_tehran"));
    // The suppression is called home once its bombs can be away; a day without a long-range site has no call.
    let turn = &adir["campaign"]["decide"];
    assert_eq!((turn["km"].as_f64(), turn["go"].as_bool()), (Some(72.0), Some(false)));
    assert_eq!(iaf_campaign::decision(turn, 72.0), Some("vector_home"));
    let tor = planned("f35i", "sead", &["kermanshah", "tabriz", "hamadan"]).mission(r).unwrap();
    assert!(tor["campaign"]["decide"].is_null(), "{tor}");
    let how = |m: &serde_json::Value| m["briefing"]["how"][0].to_string();
    assert!(how(&adir).contains("at 72 km") && !how(&tor).contains("vector, home plate"), "{}", how(&tor));
    assert!(how(&tor).contains("set QTY to 8"));
    assert!(adir["briefing"]["how"][0]["en"].as_str().unwrap().contains("push point 100 km short"));

    let s = tehran("f15c", "strike");
    let baz = s.mission(r).unwrap();
    let d = &baz["campaign"]["decide"];
    assert_eq!(d["km"], 220.0);
    let fires = site_of(&baz, "s300_tehran").is_some_and(|u| u["out"] != true);
    assert_eq!(d["go"], !fires);
    let how = &baz["briefing"]["how"][0];
    assert!(how["en"].as_str().unwrap().contains("decision point 220 km short"), "{how}");
    assert!(how["he"].as_str().unwrap().contains("נקודת ההחלטה 220 ק\"מ"), "{how}");
    // This morning's knowledge: the battery can fire, whatever today's Adirs do to it.
    assert!(baz["briefing"]["purpose"]["en"].as_str().unwrap().contains("S-300 site, Tehran (can fire)"));
    let at = |go: bool, km: f64| iaf_campaign::decision(&serde_json::json!({"km": 220.0, "go": go}), km);
    assert_eq!(
        (at(true, 230.0), at(true, 219.0), at(false, 219.0)),
        (None, Some("vector_target"), Some("vector_home"))
    );
    assert_eq!(iaf_campaign::decision(&serde_json::Value::Null, 1.0), None);
}
