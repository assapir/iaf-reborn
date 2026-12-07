//! `IafCampaign`: Modern IAF's campaigns (`iaf_campaign`, modern-iaf/docs/campaign-plan.md §9.3) for the screens: the
//! campaigns with the pilot's state, the day's ATO, a pick and its refusal, the day resolved and its results. The war
//! is saved in the pilot log (`db`, `Settings.records_db()`) after each step; every answer is JSON text.

use godot::prelude::*;
use iaf_campaign::{Record, State, map_missing, record, records};
use iaf_tools::pilot_log;
use serde_json::{Value, json};
use std::path::Path;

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

    /// The picked flight flown: the day resolved (`State::resolve`) and saved; its results (§11.4), null without a
    /// planned day.
    #[func]
    fn flown(db: GString, pilot: i64, id: GString) -> GString {
        let (Some(r), Some(mut s)) = (rec(&id), load(&db, pilot, &id.to_string())) else { return text(&Value::Null) };
        if s.ato.is_none() {
            return text(&Value::Null);
        }
        let v = s.resolve(r);
        save(&db, pilot, Some(&s), &r.id);
        text(&v)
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
