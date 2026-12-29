//! The jet's checklist card in the flight (modern-iaf/docs/training.md §12): which sections a flight's card holds,
//! and the card worked from the flight's state every frame (the current section, the items ticked, the phases).
//! `modern-iaf/flight/card.gd` reads the cockpit (its controls, lamps, gear handle, refuelling door) and the jet; the
//! checks on those come back through a callback.

use serde_json::{Map, Value};
use std::path::Path;

/// The approach: airborne and descending below this height above the ground, ft.
const APPROACH_FT: f64 = 3000.0;
/// It descends once this far below the highest point since the take-off, ft (inferred: more than a dip in the climb-out,
/// less than the turn to base from a circuit).
const DESCENT_FT: f64 = 200.0;
/// A ground lesson's spot: stopped below this, kt.
const STOPPED_KT: f64 = 1.0;
/// The speed brakes open past this, deg.
const SPEED_BRAKE_OPEN_DEG: f64 = 1.0;

fn text<'a>(v: &'a Value, key: &str) -> &'a str {
    v[key].as_str().unwrap_or("")
}

/// The card file of `plane` in `dir` (the last, by name, whose "jets" holds it); Null without.
pub fn card_file(dir: &Path, plane: &str) -> Value {
    let mut names: Vec<_> = std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
    names.sort();
    let mut out = Value::Null;
    for p in names {
        let Some(d) = std::fs::read_to_string(&p).ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()) else {
            continue;
        };
        if d["jets"].as_array().is_some_and(|j| j.iter().any(|x| x == plane)) {
            out = d;
        }
    }
    out
}

/// The sections a flight's card runs, each item with its section's index ("section"): the file's `key` list
/// ("sections", or "refuel"). A course lesson (`asked`: the items its mission asks for) keeps the items it asks for
/// and its sections' read-only items, and the sections holding one; without, the lesson-only items are left out.
/// Also whether the lesson is flown on the ground (none of its sections airborne).
pub fn sections(card: &Value, key: &str, asked: &[String]) -> (Vec<Value>, bool) {
    let all = card[key].as_array().cloned().unwrap_or_default();
    let mut kept = vec![];
    let mut air = false;
    let lesson = !asked.is_empty() && key == "sections";
    for sec in all {
        let items = sec["items"].as_array().cloned().unwrap_or_default();
        let asks = |it: &Value| asked.iter().any(|a| it["id"] == *a.as_str());
        let keep: Vec<Value> = if lesson {
            if !items.iter().any(asks) {
                continue;
            }
            if ["air", "approach"].contains(&text(&sec, "when")) {
                air = true;
            }
            items.into_iter().filter(|it| asks(it) || it.get("check").is_none()).collect()
        } else {
            items.into_iter().filter(|it| !truthy(it.get("lesson"))).collect()
        };
        let mut c = sec.clone();
        c["items"] = Value::Array(keep);
        kept.push(c);
    }
    for (i, sec) in kept.iter_mut().enumerate() {
        for it in sec["items"].as_array_mut().into_iter().flatten() {
            it["section"] = i.into();
        }
    }
    (kept, lesson && !air)
}

/// GDScript's `bool(v)` of a JSON value (missing: false).
fn truthy(v: Option<&Value>) -> bool {
    match v {
        None | Some(Value::Null) => false,
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().is_some_and(|f| f != 0.0),
        Some(Value::String(s)) => !s.is_empty(),
        Some(_) => true,
    }
}

/// GDScript's `==` of a flight-state value and the card's: numbers by value, the rest as they are.
fn same(a: &Value, b: &Value) -> bool {
    match (a.as_f64(), b.as_f64()) {
        (Some(x), Some(y)) => x == y,
        _ => a == b,
    }
}

/// The flight's state this frame, as card.gd reads it.
pub struct Facts<'a> {
    /// A flight-state value by name (`IafFlight.state`), None when missing.
    pub state: &'a dyn Fn(&str) -> Option<Value>,
    /// The flight model's start-up steps done (sim_flight.gd `done`).
    pub steps: &'a [String],
    pub throttle: f64,
    pub throttle_off: f64,
    pub speed_brake_deg: f64,
    /// The rig's place (the scene's frame).
    pub pos: [f32; 3],
    /// The rig's height and the ground's under it (None: no ground loaded).
    pub y: f64,
    pub ground: Option<f64>,
    /// "air" an airborne start, "hot" the engine running on the ground, else "".
    pub start: &'a str,
}

impl Facts<'_> {
    fn on_ground(&self) -> bool {
        (self.state)("on_ground").is_none_or(|v| truthy(Some(&v)))
    }

    fn num(&self, key: &str) -> f64 {
        (self.state)(key).and_then(|v| v.as_f64()).unwrap_or(0.0)
    }
}

/// A check on the cockpit: its key ("set", "test", "lamp_off", "gear", "ar") and value; true when it holds.
pub type Cockpit<'a> = dyn FnMut(&str, &Value) -> bool + 'a;

/// The card's state.
#[derive(Default)]
pub struct Card {
    pub sections: Vec<Value>,
    /// The items ticked, in the order ticked.
    pub done: Vec<String>,
    /// The current section (sections.len() when all are done), −1 before the first update.
    pub section: i64,
    /// The items ticked (true) or unticked (false) by the last update, in order.
    pub ticks: Vec<(String, bool)>,
    flown: bool,
    ground_lesson: bool,
    taxis: bool,
    spot: Option<[f32; 3]>,
    left: bool,
    spot_m: f64,
    brakes_out: bool,
    approach: bool,
    /// The highest `Facts::y` since the jet left the ground (None on it).
    top: Option<f64>,
}

impl Card {
    /// The card of `sections` (sections()); `ground_lesson`, `taxis` (a ground lesson with a runway); `spot_m` the
    /// spot's radius (IafTraining.parked_m).
    pub fn new(sections: Vec<Value>, ground_lesson: bool, taxis: bool, spot_m: f64) -> Card {
        Card { sections, section: -1, ground_lesson, taxis, spot_m, ..Card::default() }
    }

    fn items(&self, s: usize) -> &[Value] {
        self.sections[s]["items"].as_array().map_or(&[], |v| v.as_slice())
    }

    fn is_done(&self, id: &str) -> bool {
        self.done.iter().any(|d| d == id)
    }

    /// The item to do now: [section, item] of the current section's first open item with a check.
    pub fn current(&self) -> Option<(usize, usize)> {
        let s = usize::try_from(self.section).ok().filter(|&s| s < self.sections.len())?;
        self.items(s).iter().position(|it| it.get("check").is_some() && !self.is_done(text(it, "id"))).map(|i| (s, i))
    }

    /// The jet within the spot's radius of where it started (2-D, GDScript's Vector2 in f32).
    fn near_spot(&self, p: [f32; 3]) -> bool {
        let Some(s) = self.spot else { return true };
        let (x, z) = ((p[0] as f64 - s[0] as f64) as f32, (p[2] as f64 - s[2] as f64) as f32);
        ((x * x + z * z).sqrt() as f64) <= self.spot_m
    }

    fn phase(&self, when: &str, f: &Facts) -> bool {
        match when {
            "air" => !f.on_ground(),
            "approach" => self.approach,
            "landed" => {
                if self.ground_lesson && self.spot.is_some() {
                    let back = self.near_spot(f.pos) && (self.left || !self.taxis);
                    return back && f.num("speed_kt") < STOPPED_KT && f.on_ground();
                }
                self.flown && f.on_ground()
            }
            _ => true,
        }
    }

    /// The current section's phase is on; true when every section is done.
    pub fn phase_ok(&self, f: &Facts) -> bool {
        match usize::try_from(self.section).ok().filter(|&s| s < self.sections.len()) {
            Some(s) => self.phase(text(&self.sections[s], "when"), f),
            None => true,
        }
    }

    fn first(&self, key: &str, value: &str) -> usize {
        self.sections.iter().position(|s| text(s, key) == value).unwrap_or(self.sections.len())
    }

    /// Check `c` holds: every key of it; "step", "state", "throttle_off" and "speedbrake" from the facts, the rest
    /// by `cockpit`.
    pub fn holds(&self, c: &Map<String, Value>, f: &Facts, cockpit: &mut Cockpit) -> bool {
        for (k, v) in c {
            let ok = match k.as_str() {
                "step" => f.steps.iter().any(|s| v.as_str() == Some(s)),
                "state" => {
                    v.as_object().is_none_or(|m| m.iter().all(|(n, want)| (f.state)(n).is_some_and(|x| same(&x, want))))
                }
                "throttle_off" => f.throttle <= f.throttle_off,
                "speedbrake" => f.speed_brake_deg <= SPEED_BRAKE_OPEN_DEG && (v == "closed" || self.brakes_out),
                _ => cockpit(k, v),
            };
            if !ok {
                return false;
            }
        }
        true
    }

    fn tick(&mut self, id: &str, on: bool) {
        if on {
            if !self.is_done(id) {
                self.done.push(id.to_string());
            }
        } else {
            self.done.retain(|d| d != id);
        }
        self.ticks.push((id.to_string(), on));
    }

    /// The card from the flight's state; true when an item or the section changed (`ticks` the items). On a ground
    /// lesson the last section stays current when done: the power off too early (lesson 1.1) unticks with the power on
    /// again, so the item is rung when its turn comes.
    pub fn update(&mut self, f: &Facts, cockpit: &mut Cockpit) -> bool {
        self.ticks.clear();
        if self.sections.is_empty() {
            return false;
        }
        if self.spot.is_none() {
            self.spot = Some(f.pos);
        }
        self.left = self.left || !self.near_spot(f.pos);
        let air = !f.on_ground();
        self.flown |= air;
        self.brakes_out |= f.speed_brake_deg > SPEED_BRAKE_OPEN_DEG;
        let low = f.ground.is_some_and(|g| (f.y - g) / 0.3048 < APPROACH_FT);
        self.top = air.then(|| self.top.map_or(f.y, |t| t.max(f.y)));
        let descends = f.num("vs_fpm") < 0.0 && self.top.is_some_and(|t| (t - f.y) / 0.3048 > DESCENT_FT);
        self.approach = air && low && (self.approach || descends);
        let mut changed = false;
        let n = self.sections.len() as i64;
        let was = self.section;
        if self.ground_lesson && was == n {
            self.section = n - 1;
        }
        // The flight's phase moved past an open section: the card goes on at the phase's first section.
        let at = self.first(
            "when",
            if air {
                "air"
            } else if self.flown {
                "landed"
            } else {
                "-"
            },
        ) as i64;
        if at > self.section && at < n && self.section >= 0 {
            self.section = at;
            changed = true;
        }
        if self.section < 0 {
            self.section = 0;
            if !f.start.is_empty()
                && let Some(i) = self.sections.iter().position(|s| text(s, "starts") == f.start)
            {
                self.section = i as i64;
            }
            for i in 0..self.section as usize {
                let ids: Vec<String> = self.items(i).iter().map(|it| text(it, "id").to_string()).collect();
                for id in ids {
                    if !self.is_done(&id) {
                        self.done.push(id);
                    }
                }
            }
            changed = true;
        }
        while self.section < n {
            let s = self.section as usize;
            let on = self.phase(text(&self.sections[s], "when"), f);
            let mut open = false;
            let items = self.items(s).to_vec();
            let empty = Map::new();
            for it in &items {
                let id = text(it, "id");
                // `keep`: what the pilot did stays done when the jet undoes it (the Ra'am's holding brake lets go as the
                // engines stop).
                let kept = truthy(it.get("keep")) && self.is_done(id);
                let now = on && (kept || self.holds(it["check"].as_object().unwrap_or(&empty), f, cockpit));
                if now != self.is_done(id) {
                    self.tick(id, now);
                    changed = true;
                }
                open = open || !now;
            }
            if open {
                break;
            }
            self.section += 1;
        }
        changed || self.section != was
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn card() -> Value {
        json!({"jets": ["f16i"], "sections": [
            {"id": "a", "items": [{"id": "p", "check": {"state": {"power": 2}}}, {"id": "r"}, {"id": "n", "lesson": true}]},
            {"id": "b", "when": "air", "starts": "air", "items": [{"id": "g", "check": {"gear": "up"}}]},
            {"id": "c", "when": "landed", "items": [{"id": "t", "check": {"throttle_off": true}}]}
        ]})
    }

    #[test]
    fn sections_for_a_lesson_or_not() {
        let (s, ground) = sections(&card(), "sections", &[]);
        assert_eq!(s[0]["items"].as_array().unwrap().len(), 2);
        assert_eq!(s[2]["items"][0]["section"], 2);
        assert!(!ground);
        let (s, ground) = sections(&card(), "sections", &["p".into(), "t".into()]);
        assert_eq!(s.len(), 2);
        assert!(ground);
    }

    /// The approach opens on a descent, not on a dip in the climb-out; a circuit that never tops 3,000 ft has one too.
    #[test]
    fn a_dip_after_the_take_off_is_no_approach() {
        let secs = json!([{"id": "air", "when": "air", "items": [{"id": "g", "check": {"gear": "up"}}]},
            {"id": "land", "when": "approach", "items": [{"id": "l", "check": {"lights": "on"}}]}]);
        let mut c = Card::new(secs.as_array().unwrap().clone(), false, false, 30.0);
        let mut at = |on_ground: bool, ft: f64, vs: f64| {
            let state = |k: &str| match k {
                "on_ground" => Some(json!(on_ground)),
                "vs_fpm" => Some(json!(vs)),
                _ => None,
            };
            let f = Facts {
                state: &state,
                steps: &[],
                throttle: 1.0,
                throttle_off: 0.0,
                speed_brake_deg: 0.0,
                pos: [0.0; 3],
                y: ft * 0.3048,
                ground: Some(0.0),
                start: "",
            };
            c.update(&f, &mut |k, _| k == "gear");
            c.section == 1 && c.phase_ok(&f)
        };
        assert!(!at(true, 0.0, 0.0));
        assert!(!at(false, 400.0, 2000.0) && !at(false, 380.0, -300.0), "a dip in the climb-out");
        assert!(!at(false, 1500.0, 0.0) && !at(false, 1450.0, -200.0), "the circuit's height held");
        assert!(at(false, 1200.0, -900.0), "the turn to base");
        assert!(at(false, 1400.0, 800.0), "on until it lands or climbs above 3,000 ft");
        assert!(!at(true, 0.0, 0.0) && !at(false, 300.0, 1500.0) && !at(false, 290.0, -100.0), "a touch-and-go");
        assert!(!at(false, 5000.0, 0.0) && !at(false, 3100.0, -2000.0) && at(false, 2900.0, -2000.0));
    }

    #[test]
    fn works_the_card() {
        let (s, _) = sections(&card(), "sections", &[]);
        let mut c = Card::new(s, false, false, 30.0);
        let power = std::cell::Cell::new(0);
        let on_ground = std::cell::Cell::new(true);
        let state = |k: &str| match k {
            "power" => Some(json!(power.get())),
            "on_ground" => Some(json!(on_ground.get())),
            _ => None,
        };
        let f = |throttle| Facts {
            state: &state,
            steps: &[],
            throttle,
            throttle_off: 0.0,
            speed_brake_deg: 0.0,
            pos: [0.0; 3],
            y: 0.0,
            ground: None,
            start: "",
        };
        let mut gear_up = false;
        assert!(c.update(&f(1.0), &mut |_, _| gear_up));
        assert_eq!(c.section, 0);
        assert_eq!(c.current(), Some((0, 0)));
        assert_eq!(c.done, ["r"]);
        power.set(2);
        assert!(c.update(&f(1.0), &mut |_, _| gear_up));
        assert_eq!((c.section, c.ticks.clone()), (1, vec![("p".to_string(), true)]));
        assert!(!c.phase_ok(&f(1.0)));
        on_ground.set(false);
        gear_up = true;
        c.update(&f(1.0), &mut |_, _| gear_up);
        assert_eq!(c.section, 2);
        on_ground.set(true);
        c.update(&f(0.0), &mut |_, _| gear_up);
        assert_eq!(c.section, 3);
        assert!(c.phase_ok(&f(0.0)));
        // Done, the card stays done when its last item is undone, but on a ground lesson that item opens again.
        c.update(&f(1.0), &mut |_, _| gear_up);
        assert_eq!(c.section, 3);
        let last = json!([{"id": "off", "items": [{"id": "off", "check": {"set": {"SW": 0}}}]}]);
        let mut c = Card::new(last.as_array().unwrap().clone(), true, false, 30.0);
        assert!(c.update(&f(1.0), &mut |_, _| true));
        assert_eq!((c.section, c.current()), (1, None));
        assert!(!c.update(&f(1.0), &mut |_, _| true), "nothing changed");
        assert!(c.update(&f(1.0), &mut |_, _| false));
        assert_eq!((c.current(), c.ticks.clone()), (Some((0, 0)), vec![("off".to_string(), false)]));
        // An item with `keep` stays done.
        let kept = json!([{"id": "off", "items": [{"id": "off", "keep": true, "check": {"set": {"SW": 0}}}]}]);
        let mut c = Card::new(kept.as_array().unwrap().clone(), true, false, 30.0);
        c.update(&f(1.0), &mut |_, _| false);
        assert!(c.done.is_empty());
        c.update(&f(1.0), &mut |_, _| true);
        c.update(&f(1.0), &mut |_, _| false);
        assert_eq!((c.current(), c.done.clone()), (None, vec!["off".to_string()]));
    }
}
