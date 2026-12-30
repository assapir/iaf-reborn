//! `IafCampaign`: Modern IAF's campaigns (`iaf_campaign`, modern-iaf/docs/campaign-plan.md §9.3) for the screens and
//! the day's flight: the campaigns with the pilot's state, the day's ATO, a pick and its refusal, the picked flight's
//! mission written and compiled, its end, the day resolved with what it did and its results. The war is saved in the
//! pilot log (`db`, `Settings.records_db()`) after each step; every answer is JSON text.

use anyhow::Context;
use godot::prelude::*;
use iaf_ai::free_combat;
use iaf_ai::site::{Kind, Site};
use iaf_flight::Vec3;
use iaf_campaign::{Live, Record, State, map_missing, record, records};
use iaf_tools::{mission_edit, pilot_log, sim, sim_bases};
use serde_json::{Value, json};
use std::path::Path;

/// The day's mission's file name in the campaign folder (the readable `<name>.json`, the compiled `<name>.sim.json`).
pub const DAY: &str = "campaign_day";

/// The day's readable mission `m` (`State::mission`) made flyable: its start's field elevation and runway from its
/// base's file (`data/airbases`), its tanker's track in the engine's frame; and compiled with the missions' compiler
/// (`sim::compile_mission`; `data` the readable data folder, `terrain` the converted theatre for the start's ground)
/// with the units its flight places (`sim.range`, placed by `flight/range.gd`, each with its campaign id `cid`, a
/// launcher with its `tel`; the area's enemy patrol as `flights`, each pair's jets, heading and station) and
/// the day (`sim.campaign`). (readable, compiled).
pub fn compile_day(mut m: Value, data: &Path, terrain: &Path) -> anyhow::Result<(Value, Value)> {
    let db = sim::Db::read(data)?;
    let bases = sim_bases::load(&data.join("airbases"))?;
    let name = m["start"]["base"].as_str().unwrap_or("").to_string();
    let base = sim_bases::by_name(&bases, &name).with_context(|| format!("campaign day: no airbase {name}"))?;
    m["start"]["elevation_m"] = json!(base.elevation);
    let (ri, k) = base.main;
    m["runway"] = json!(base.runways[ri].designators[k]);
    let grid = |u: &Value, hdg: f64| {
        let (lat, lon) = (u["lat"].as_f64().unwrap_or(0.0), u["lon"].as_f64().unwrap_or(0.0));
        (sim_bases::utm36n(lon, lat).map(f64::round), sim_bases::grid_heading(lon, lat, hdg).round())
    };
    if m["tanker"].is_null() {
        m.as_object_mut().map(|o| o.remove("tanker"));
    } else {
        let (at, course) = grid(&m["tanker"], m["tanker"]["course"].as_f64().unwrap_or(0.0));
        m["tanker"] = json!({"kind": m["tanker"]["kind"], "anchor": at, "course": course});
    }
    if m["loadout"].is_null() {
        m.as_object_mut().map(|o| o.remove("loadout"));
    }
    let mut ground = mission_edit::Heights::open(&terrain.join("israel"));
    let mut height = |x: f64, y: f64| ground.as_mut().and_then(|g| g.ground_height(x, y));
    let file = sim::File { name: format!("{DAY}.json"), v: m.clone() };
    let mut c = sim::compile_mission(&file, &db, &bases, &mut height)?;
    let placed = |list: &str, what: &str| -> Vec<Value> {
        m["campaign"][list]
            .as_array()
            .into_iter()
            .flatten()
            .map(|u| {
                let (at, heading) = grid(u, u["heading"].as_f64().unwrap_or(0.0));
                let mut p = json!({what: u[what], "name": u["name"], "cid": u["id"], "at": at, "heading": heading});
                let lost = wrecks(u);
                if !lost.is_empty() {
                    p["lost"] = json!(lost);
                }
                if u["tel"].is_object() {
                    // A launcher of the hunt (docs/ai.md §29): its missiles' course in the engine's frame.
                    let toward = grid(u, u["tel"]["toward"].as_f64().unwrap_or(0.0)).1;
                    p["tel"] = json!({"out_s": u["tel"]["out_s"], "toward": toward});
                }
                p
            })
            .collect()
    };
    let nets: Vec<Value> = m["campaign"]["nets"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|n| json!({"radar": grid(&n["radar"], 0.0).0, "post": grid(&n["post"], 0.0).0}))
        .collect();
    // The area's enemy patrol (§3): the pair on CAP over its station, placed in the air (range.gd `_place_flights`).
    let flights: Vec<Value> = m["campaign"]["flights"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|f| {
            let (at, heading) = grid(f, f["heading"].as_f64().unwrap_or(0.0));
            let alt = f["alt_m"].as_f64().unwrap_or(0.0);
            let station = iaf_flight::Vec3::new(at[0], at[1], alt);
            let u = iaf_flight::Vec3::new(heading.to_radians().sin(), heading.to_radians().cos(), 0.0);
            let n = f["count"].as_u64().unwrap_or(0) as usize;
            // ponytail: one pair at most (cap_pair); a bigger patrol would need a second pair's station.
            let jets: Vec<[f64; 3]> =
                free_combat::cap_pair(station, u).iter().take(n).map(|p| [p.x, p.y, p.z]).collect();
            json!({"unit": f["unit"], "jets": jets, "heading": heading, "station": [station.x, station.y, alt]})
        })
        .collect();
    c["sim"]["range"] = json!({"id": "campaign", "targets": placed("targets", "unit"), "sites": placed("sites", "kind"),
        "nets": nets, "flights": flights, "aim": m["campaign"]["aim"]});
    c["sim"]["range_threats"] = json!(true);
    let day = &m["campaign"];
    // The decision point's target (`iaf_campaign::decision`): the route's target steerpoint on the grid.
    let mut decide = day["decide"].clone();
    let target = m["route"].as_array().and_then(|r| r.iter().find(|w| w["target"] == true));
    if let (Some(d), Some(w)) = (decide.as_object_mut(), target) {
        d.insert("at".into(), json!(grid(w, 0.0).0));
    }
    c["sim"]["campaign"] = json!({"id": day["id"], "day": day["day"], "task": day["task"], "decide": decide});
    Ok((m, c))
}

/// The parts of a placed site that stand as wrecks (indices into its make-up): the war's (`lost`), and for a site that
/// is out although those parts leave it able to fire (put out by numbers), its track radar too.
fn wrecks(u: &Value) -> Vec<u64> {
    let mut lost: Vec<u64> = u["lost"].as_array().into_iter().flatten().filter_map(Value::as_u64).collect();
    if let Some(k) = u["kind"].as_str().and_then(Kind::from_name).filter(|_| u["out"] == true) {
        let parts = k.spec().parts;
        let alive: Vec<bool> = (0..parts.len() as u64).map(|i| !lost.contains(&i)).collect();
        if !Site::new(k, Vec3::ZERO, 0.0, &[]).out(&alive) {
            lost.extend((0..parts.len()).filter(|&i| parts[i].track).map(|i| i as u64));
            lost.sort_unstable();
        }
    }
    lost
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafCampaign {}

fn text(v: &Value) -> GString {
    GString::from(v.to_string().as_str())
}

/// `r`'s value, its error logged (`what` names it) as none.
fn logged<T, E: std::fmt::Display>(r: Result<T, E>, what: &str) -> Option<T> {
    r.map_err(|e| {
        godot_error!("campaign: {what}: {e:#}");
    })
    .ok()
}

fn load(db: &GString, pilot: i64, id: &str) -> Option<State> {
    let c = logged(pilot_log::open(Path::new(&db.to_string())), "the records")?;
    let st = logged(pilot_log::campaign(&c, pilot, id), id)??;
    let mut s: State = logged(serde_json::from_str(&st), id)?;
    if let Some(r) = record(id) {
        s.fit(r);
    }
    Some(s)
}

fn save(db: &GString, pilot: i64, s: Option<&State>, id: &str) -> bool {
    let st = s.map(|s| serde_json::to_string(s).expect("the state is JSON"));
    let (status, day) = s.map_or((String::new(), 0), |s| (s.status.clone(), i64::from(s.day)));
    let c = logged(pilot_log::open(Path::new(&db.to_string())), "the records");
    c.and_then(|c| logged(pilot_log::set_campaign(&c, pilot, id, &status, day, st.as_deref()), id)).is_some()
}

fn rec(id: &GString) -> Option<&'static Record> {
    record(&id.to_string())
}

#[godot_api]
impl IafCampaign {
    /// The Campaign screen's cards in order (§11.1): {id, title, theatre, type, days, content, description,
    /// map_missing (the map rule, §11.7, on the converted `terrain` folder), state (`State::summary`, null when not
    /// started)}.
    #[func]
    fn campaigns(db: GString, pilot: i64, terrain: GString) -> GString {
        let v: Vec<Value> = records()
            .iter()
            .map(|r| {
                json!({"id": r.id, "title": r.title, "theatre": r.theatre, "type": r.kind, "days": r.days,
                       "content": r.has_content(), "description": r.description, "prologue": r.prologue, "prologue_jet": r.prologue_jet,
                       "map_missing": map_missing(r, Path::new(&terrain.to_string())),
                       "state": if r.has_content() { load(&db, pilot, &r.id).map(|s| s.summary(r)) } else { None }})
            })
            .collect();
        text(&Value::from(v))
    }

    /// Starts campaign `id` anew for the pilot (Start, and Start over after its question): a new war, day 1, the
    /// prologue not flown. False when it could not.
    #[func]
    fn start(db: GString, pilot: i64, id: GString) -> bool {
        let Some(r) = rec(&id) else { return false };
        let seed =
            std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(1, |d| d.as_nanos() as u64);
        save(&db, pilot, Some(&State::new(r, seed)), &r.id)
    }

    /// The prologue flown (§13.4): day 1 is next. False when there is no war to mark.
    #[func]
    fn prologue_flown(db: GString, pilot: i64, id: GString) -> bool {
        let Some(mut s) = load(&db, pilot, &id.to_string()) else { return false };
        s.prologue_flown = true;
        save(&db, pilot, Some(&s), &id.to_string())
    }

    /// The day screen (§11.2, `State::day_view`), the ATO planned once per day; `jet` the default pick's jet. With the
    /// campaign's map missing (§11.7): {"refusal": "cmp_refuse_map"}; null without a war.
    #[func]
    fn day(db: GString, pilot: i64, id: GString, jet: GString, terrain: GString) -> GString {
        let (Some(r), Some(mut s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return text(&Value::Null) };
        if !map_missing(r, Path::new(&terrain.to_string())).is_empty() {
            return text(&json!({"refusal": "cmp_refuse_map"}));
        }
        s.plan(r, &jet.to_string());
        save(&db, pilot, Some(&s), &r.id);
        text(&s.day_view(r))
    }

    /// Picks flight `i` of the day (§11.3): "" when picked, else the refusal's strings key.
    #[func]
    fn pick(db: GString, pilot: i64, id: GString, i: i64) -> GString {
        let (Some(r), Some(mut s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return GString::new() };
        match s.pick(r, i.max(0) as usize) {
            Ok(()) => {
                save(&db, pilot, Some(&s), &r.id);
                GString::new()
            }
            Err(why) => GString::from(why),
        }
    }

    /// The picked flight's mission (§9.3, `State::mission` and `compile_day`), written into folder `out` as
    /// `campaign_day.json` (readable; `campaign_day_<day>.json` the day's copy its sortie names) and
    /// `campaign_day.sim.json` (compiled); `data` the readable data folder,
    /// `terrain` the converted `terrain` folder. The readable file's path, "" when the picked flight cannot fly.
    #[func]
    fn mission(db: GString, pilot: i64, id: GString, data: GString, terrain: GString, out: GString) -> GString {
        let (Some(r), Some(s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return GString::new() };
        let Some(m) = s.mission(r) else { return GString::new() };
        let out = Path::new(&out.to_string()).to_path_buf();
        let written =
            compile_day(m, Path::new(&data.to_string()), Path::new(&terrain.to_string())).and_then(|(m, c)| {
                std::fs::create_dir_all(&out)?;
                std::fs::write(out.join(format!("{DAY}.sim.json")), serde_json::to_string(&c)?)?;
                let path = out.join(format!("{DAY}.json"));
                std::fs::write(&path, serde_json::to_string_pretty(&m)?)?;
                // The day's own copy, which its sortie names: an older day's debrief reads its own mission.
                let mut copy = m.clone();
                copy["id"] = json!(format!("{DAY}_{}", m["campaign"]["day"]));
                std::fs::write(
                    out.join(format!("{}.json", copy["id"].as_str().unwrap_or(DAY))),
                    serde_json::to_string_pretty(&copy)?,
                )?;
                Ok(path)
            });
        logged(written, "the day's mission").map_or(GString::new(), |p| GString::from(p.to_string_lossy().as_ref()))
    }

    /// The day's flight is over (`iaf_campaign::sortie_over`): `facts` JSON text {airborne, on_ground, speed_kt, lost}.
    #[func]
    fn ended(facts: GString) -> bool {
        serde_json::from_str::<Value>(&facts.to_string()).is_ok_and(|f| iaf_campaign::sortie_over(&f))
    }

    /// The AWACS's unasked word at a strike's decision point (`iaf_campaign::decision`): `decide` the mission's
    /// `sim.campaign.decide` (JSON text), `km` the jet's distance from the target; "" none yet.
    #[func]
    fn decision(decide: GString, km: f64) -> GString {
        let d = serde_json::from_str::<Value>(&decide.to_string()).unwrap_or_default();
        iaf_campaign::decision(&d, km).unwrap_or("").into()
    }

    /// The picked flight flown to its end: the day resolved with what it did (`live`, JSON text of
    /// `iaf_campaign::Live`: its placed units' fates by campaign id, its jets; "" the whole day by numbers, the
    /// pictures' days) and saved. {results (§11.4), debrief (the sortie's record, `iaf_campaign::debrief`)}; null
    /// without a planned day.
    #[func]
    fn flown(db: GString, pilot: i64, id: GString, live: GString) -> GString {
        let (Some(r), Some(mut s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return text(&Value::Null) };
        if s.ato.is_none() {
            return text(&Value::Null);
        }
        let live = if live.is_empty() {
            None
        } else {
            let l = logged(serde_json::from_str::<Live>(&live.to_string()), "the flight's facts");
            if l.is_none() {
                return text(&Value::Null);
            }
            l
        };
        let v = s.resolve(r, live.as_ref());
        let live = live.unwrap_or_default();
        save(&db, pilot, Some(&s), &r.id);
        text(&json!({"results": v, "debrief": iaf_campaign::debrief(&v, &live)}))
    }

    /// The last day's results (§11.4) with the state after it (`state`), null when no day was flown.
    #[func]
    fn results(db: GString, pilot: i64, id: GString) -> GString {
        let (Some(r), Some(s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return text(&Value::Null) };
        let mut v = s.results.clone().unwrap_or(Value::Null);
        if v.is_object() {
            v["state"] = s.summary(r);
        }
        text(&v)
    }

    /// The pilot's war of campaign `id` as JSON text (`iaf_campaign::State`), "null" when not started: the tests' and
    /// the pictures' view of the state.
    #[func]
    fn state(db: GString, pilot: i64, id: GString) -> GString {
        text(&load(&db, pilot, &id.to_string()).map_or(Value::Null, |s| serde_json::to_value(s).unwrap_or_default()))
    }

    /// Replaces the pilot's war of campaign `id` with `state` (JSON text of `state()`): the tests' and the pictures'
    /// set-up of a case (a squadron without jets, a quiet night). False when it is not a state.
    #[func]
    fn set_state(db: GString, pilot: i64, id: GString, state: GString) -> bool {
        // Godot's JSON writes every number as a float (7 as 7.0): whole ones back to integers for the state's counts.
        fn ints(v: Value) -> Value {
            match v {
                Value::Number(n) => match n.as_f64() {
                    Some(f) if f.fract() == 0.0 && f >= 0.0 => json!(f as u64),
                    Some(f) if f.fract() == 0.0 => json!(f as i64),
                    _ => Value::Number(n),
                },
                Value::Array(a) => Value::Array(a.into_iter().map(ints).collect()),
                Value::Object(o) => Value::Object(o.into_iter().map(|(k, v)| (k, ints(v))).collect()),
                v => v,
            }
        }
        let v = serde_json::from_str::<Value>(&state.to_string()).map(ints);
        match v.and_then(serde_json::from_value::<State>) {
            Ok(s) => save(&db, pilot, Some(&s), &id.to_string()),
            Err(e) => {
                godot_error!("campaign {id}: not a state: {e}");
                false
            }
        }
    }

    /// Deletes the pilot's war of campaign `id` (Start over). False when it could not.
    #[func]
    fn forget(db: GString, pilot: i64, id: GString) -> bool {
        save(&db, pilot, None, &id.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use iaf_tools::{briefing, loadout};

    /// Whole wars, every day: each flight that can be picked has its mission, which compiles, places its target's
    /// units and passes the one load rule; then a flight from the air (its targets' units down, a wingman lost) is
    /// written back into the war (campaign-plan.md §7.4, §9.3).
    #[test]
    fn every_pickable_flight_flies_and_its_result_feeds_the_war() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let data = root.join("modern-iaf/data");
        let terrain = root.join("assets/converted/terrain");
        let r = record("epic_fury").unwrap();
        for seed in [1, 7] {
            let mut s = State::new(r, seed);
            s.prologue_flown = true;
            while s.status == "in_progress" {
                s.plan(r, "f16i");
                let mut first = None;
                for i in 0..s.ato.as_ref().unwrap().flights().len() {
                    if s.pick(r, i).is_err() {
                        continue;
                    }
                    let what = format!("seed {seed} day {} flight {i}", s.day);
                    let m = s.mission(r).unwrap_or_else(|| panic!("{what}: no mission"));
                    let (m, c) = compile_day(m, &data, &terrain).unwrap_or_else(|e| panic!("{what}: {e:#}"));
                    let unit = m["start"]["unit"].as_str().unwrap();
                    let u: Value =
                        serde_json::from_slice(&std::fs::read(data.join(format!("db/units/{unit}.json"))).unwrap())
                            .unwrap();
                    let a =
                        briefing::mission_arming(&u, &data.join("db/weapons"), &loadout::parse(&u, &m["loadout"]), &m);
                    assert_ne!(a["blocked"], true, "{what}: the day's load cannot fly: {a}");
                    let range = &c["sim"]["range"];
                    let n = range["targets"].as_array().unwrap().len() + range["sites"].as_array().unwrap().len();
                    assert!(n > 0 || s.day > 1, "{what}: nothing placed");
                    // The area's patrol: one pair per flight written, each jet in the air at the station's height.
                    let fl = range["flights"].as_array().unwrap();
                    assert_eq!(fl.len(), m["campaign"]["flights"].as_array().map_or(0, Vec::len), "{what}");
                    for f in fl {
                        let jets = f["jets"].as_array().unwrap();
                        assert!(jets.len() == 2 && jets.iter().all(|j| j[2] == f["station"][2]), "{what}: {f}");
                        assert!(jets[0][0].as_f64() != jets[1][0].as_f64(), "{what}: two places: {f}");
                    }
                    assert_eq!(c["frame"], "real", "{what}");
                    first.get_or_insert(i);
                }
                let i = first.unwrap_or_else(|| panic!("seed {seed} day {}: no flight to fly", s.day));
                s.pick(r, i).unwrap();
                let m = s.mission(r).unwrap();
                let mut units: Vec<Value> = vec![];
                for (list, parts) in [("targets", 1), ("sites", 3)] {
                    for u in m["campaign"][list].as_array().unwrap() {
                        units.push(json!({"id": u["id"], "parts": parts, "lost": parts, "hit": true}));
                    }
                }
                // A wingman lost in the air the first days (every day would empty the squadrons of a 40-day war).
                let lost_one = s.day <= 3;
                let live: Live = serde_json::from_value(json!({"units": units,
                    "jets": [{"lost": false}, {"lost": lost_one}, {"lost": false}, {"lost": false}]}))
                .unwrap();
                let (_, f) = s.ato.as_ref().unwrap().flights()[i];
                let (targets, lost) = (f.targets.clone(), s.jets_lost);
                // A launcher group stands only the launchers the flight can kill (two a jet): those leave the war.
                let before: Vec<u32> = targets.iter().map(|t| s.targets[t].left).collect();
                let placed =
                    |t: &str| m["campaign"]["targets"].as_array().unwrap().iter().filter(|u| u["id"] == t).count();
                let v = s.resolve(r, Some(&live));
                let day_lost = v["losses"]["jets"].as_u64().unwrap() as u32;
                assert!(day_lost >= u32::from(lost_one), "the wingman lost in the air is lost");
                assert_eq!(s.jets_lost, lost + day_lost);
                for (t, before) in targets.iter().zip(before) {
                    let left = before.saturating_sub(placed(t) as u32);
                    assert!(s.targets[t].left <= left, "seed {seed} day {}: {t} down in the air stays down", v["day"]);
                    if r.groups.iter().flat_map(|g| &g.targets).any(|x| x.id == *t && x.kind != "launchers") {
                        assert_eq!(s.targets[t].left, 0, "seed {seed} day {}: {t}", v["day"]);
                    }
                }
                let d = iaf_campaign::debrief(&v, &live);
                assert_eq!(d["kind"], "campaign");
                s = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
            }
        }
    }

    /// An S-300 (part 1 its track radar, 2..5 its launchers): a site out by numbers stands without its radar.
    #[test]
    fn a_site_that_is_out_has_no_radar_left_to_fire_with() {
        let of = |lost: &[u64], out: bool| wrecks(&json!({"kind": "s300", "lost": lost, "out": out}));
        assert_eq!(of(&[], true), [1]);
        assert_eq!(of(&[2], true), [1, 2], "a launcher lost in flight, the site then put out by numbers");
        assert_eq!(of(&[1], true), [1]);
        assert_eq!(of(&[2, 3, 4, 5], true), [2, 3, 4, 5], "out without its launchers");
        assert_eq!(of(&[2], false), [2]);
    }
}
