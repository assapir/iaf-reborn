//! Modern IAF's training course (modern-iaf/docs/training.md §13, the plan §18): per jet
//! the eight phases and their lessons, each lesson's graded items with their standard (the data:
//! `modern-iaf/data/training/course.json`, built into the library), and the rules every screen and the flight call:
//! an item's grade against its standard, a lesson's grade from its items, the lesson a mission flies, the logbook
//! (each lesson's best attempt, each phase's progress, the next lesson) and a check ride's unannounced emergency.

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Map, Value, json};
use std::sync::OnceLock;

const DATA: &str = include_str!("../../../modern-iaf/data/training/course.json");

/// Each phase's lesson content (training.md §16): `(phase id, the text of modern-iaf/data/training/lessons/<id>.json)`.
/// A phase without a file has no content yet; a new phase's file is added here and to the stamps' sources.
const LESSONS: &[(&str, &str)] = &[
    ("ground", include_str!("../../../modern-iaf/data/training/lessons/ground.json")),
    ("pattern", include_str!("../../../modern-iaf/data/training/lessons/pattern.json")),
    ("formation", include_str!("../../../modern-iaf/data/training/lessons/formation.json")),
    ("control", include_str!("../../../modern-iaf/data/training/lessons/control.json")),
    ("navigation", include_str!("../../../modern-iaf/data/training/lessons/navigation.json")),
    ("air_to_air", include_str!("../../../modern-iaf/data/training/lessons/air_to_air.json")),
    ("ground_attack", include_str!("../../../modern-iaf/data/training/lessons/ground_attack.json")),
    ("threats", include_str!("../../../modern-iaf/data/training/lessons/threats.json")),
];

/// The check rides' missions (`modern-iaf/data/missions`), by readable id: what each gives occasion for decides the
/// items it grades (`Course::items`), on the screens as in the flight. A check ride's new mission is added here.
const CHECK_MISSIONS: &[(&str, &str)] = &[
    ("f16d_ground_check", include_str!("../../../modern-iaf/data/missions/f16d_ground_check.json")),
    ("f16i_ground_check", include_str!("../../../modern-iaf/data/missions/f16i_ground_check.json")),
    ("f35i_ground_check", include_str!("../../../modern-iaf/data/missions/f35i_ground_check.json")),
    ("f15i_ground_check", include_str!("../../../modern-iaf/data/missions/f15i_ground_check.json")),
    ("f15c_ground_check", include_str!("../../../modern-iaf/data/missions/f15c_ground_check.json")),
    ("f16d_pattern_check", include_str!("../../../modern-iaf/data/missions/f16d_pattern_check.json")),
    ("f16i_pattern_check", include_str!("../../../modern-iaf/data/missions/f16i_pattern_check.json")),
    ("f35i_pattern_check", include_str!("../../../modern-iaf/data/missions/f35i_pattern_check.json")),
    ("f15i_pattern_check", include_str!("../../../modern-iaf/data/missions/f15i_pattern_check.json")),
    ("f15c_pattern_check", include_str!("../../../modern-iaf/data/missions/f15c_pattern_check.json")),
    ("f16d_navigation_check", include_str!("../../../modern-iaf/data/missions/f16d_navigation_check.json")),
    ("f16i_navigation_check", include_str!("../../../modern-iaf/data/missions/f16i_navigation_check.json")),
    ("f35i_navigation_check", include_str!("../../../modern-iaf/data/missions/f35i_navigation_check.json")),
    ("f15i_navigation_check", include_str!("../../../modern-iaf/data/missions/f15i_navigation_check.json")),
    ("f15c_navigation_check", include_str!("../../../modern-iaf/data/missions/f15c_navigation_check.json")),
    ("f16d_formation_check", include_str!("../../../modern-iaf/data/missions/f16d_formation_check.json")),
    ("f16i_formation_check", include_str!("../../../modern-iaf/data/missions/f16i_formation_check.json")),
    ("f35i_formation_check", include_str!("../../../modern-iaf/data/missions/f35i_formation_check.json")),
    ("f15i_formation_check", include_str!("../../../modern-iaf/data/missions/f15i_formation_check.json")),
    ("f15c_formation_check", include_str!("../../../modern-iaf/data/missions/f15c_formation_check.json")),
    ("f16d_control_check", include_str!("../../../modern-iaf/data/missions/f16d_control_check.json")),
    ("f16i_control_check", include_str!("../../../modern-iaf/data/missions/f16i_control_check.json")),
    ("f35i_control_check", include_str!("../../../modern-iaf/data/missions/f35i_control_check.json")),
    ("f15i_control_check", include_str!("../../../modern-iaf/data/missions/f15i_control_check.json")),
    ("f15c_control_check", include_str!("../../../modern-iaf/data/missions/f15c_control_check.json")),
    ("f16d_air_to_air_check", include_str!("../../../modern-iaf/data/missions/f16d_air_to_air_check.json")),
    ("f16i_air_to_air_check", include_str!("../../../modern-iaf/data/missions/f16i_air_to_air_check.json")),
    ("f35i_air_to_air_check", include_str!("../../../modern-iaf/data/missions/f35i_air_to_air_check.json")),
    ("f15i_air_to_air_check", include_str!("../../../modern-iaf/data/missions/f15i_air_to_air_check.json")),
    ("f15c_air_to_air_check", include_str!("../../../modern-iaf/data/missions/f15c_air_to_air_check.json")),
    ("f16d_ground_attack_check", include_str!("../../../modern-iaf/data/missions/f16d_ground_attack_check.json")),
    ("f16i_ground_attack_check", include_str!("../../../modern-iaf/data/missions/f16i_ground_attack_check.json")),
    ("f35i_ground_attack_check", include_str!("../../../modern-iaf/data/missions/f35i_ground_attack_check.json")),
    ("f15i_ground_attack_check", include_str!("../../../modern-iaf/data/missions/f15i_ground_attack_check.json")),
    ("f15c_ground_attack_check", include_str!("../../../modern-iaf/data/missions/f15c_ground_attack_check.json")),
    ("f16d_threats_check", include_str!("../../../modern-iaf/data/missions/f16d_threats_check.json")),
    ("f16i_threats_check", include_str!("../../../modern-iaf/data/missions/f16i_threats_check.json")),
    ("f35i_threats_check", include_str!("../../../modern-iaf/data/missions/f35i_threats_check.json")),
    ("f15i_threats_check", include_str!("../../../modern-iaf/data/missions/f15i_threats_check.json")),
    ("f15c_threats_check", include_str!("../../../modern-iaf/data/missions/f15c_threats_check.json")),
];

/// The tasks a mission's plan flies that its data does not show otherwise (`training.tasks`): the occasion of the items
/// only such a task gives (an item's `occasion`).
pub const TASKS: [&str; 7] =
    ["overhead", "go_around", "slow_flight", "corner_turn", "timed_route", "ils", "countermeasures"];

/// The occasions read from a mission's own data (`occasion`).
const OCCASIONS: [&str; 11] = [
    "flight",
    "night_cards",
    "route",
    "level_leg",
    "low_leg",
    "picture",
    "tanker",
    "air_targets",
    "engagements",
    "ground_targets",
    "sam_sites",
];

/// The card items that set the cockpit for the night (data/checklists: the F-16s' interior lights, the F-35I's HMD),
/// graded as the night lighting (`night_lighting`).
pub const NIGHT_ITEMS: [&str; 2] = ["interior_lights", "hmd_night"];

/// Mission `m` gives occasion for `what` (an item's `occasion`, training.md §13): a flight of more than one jet
/// (`flight`), the night cards asked (`night_cards`), a route (`route`), a leg between two steerpoints at one altitude,
/// neither low (`level_leg`; as the altitude's measure), a leg between two low steerpoints (`low_leg`), a group the
/// AWACS calls (`picture`: a drone `known`), a tanker, drones or aggressor set-ups to shoot (`air_targets`), aggressor
/// set-ups (`engagements`), ground targets, SAM sites (its own, or the range's by `range_threats`); else a task of its
/// plan (`training.tasks`, `TASKS`).
pub fn occasion(m: &Value, what: &str) -> bool {
    fn list(v: &Value) -> &[Value] {
        v.as_array().map_or(&[], Vec::as_slice)
    }
    let route = list(&m["route"]);
    let low = |p: &Value| p["agl_ft"].is_number();
    let alt = |p: &Value| p["alt_m"].as_f64().unwrap_or(0.0);
    match what {
        "flight" => m["start"]["count"].as_u64().unwrap_or(1) > 1,
        "night_cards" => list(&m["training"]["checklist"]).iter().any(|i| NIGHT_ITEMS.iter().any(|n| i == n)),
        "route" => !route.is_empty(),
        "level_leg" => route.windows(2).any(|w| level_leg([low(&w[0]), low(&w[1])], [alt(&w[0]), alt(&w[1])])),
        "low_leg" => route.windows(2).any(|w| low(&w[0]) && low(&w[1])),
        "picture" => list(&m["drones"]).iter().any(|d| d["known"] == true),
        "tanker" => m["tanker"].is_object(),
        "air_targets" => !list(&m["drones"]).is_empty() || occasion(m, "engagements"),
        "engagements" => !list(&m["aggressor"]["setups"]).is_empty(),
        "ground_targets" => !list(&m["targets"]).is_empty(),
        "sam_sites" => {
            !list(&m["sam_sites"]).is_empty() || m["range_threats"] == true || !list(&m["range_threats"]).is_empty()
        }
        task => list(&m["training"]["tasks"]).iter().any(|t| t == task),
    }
}

/// A leg between two steerpoints (`low`: each flown low, `agl_ft`; `alt_m`: each one's altitude) is flown level: at
/// one altitude, neither low. The altitude's measure grades such legs (`training.rs` `Nav`).
pub fn level_leg(low: [bool; 2], alt_m: [f64; 2]) -> bool {
    !low[0] && !low[1] && (alt_m[0] - alt_m[1]).abs() < 30.0
}

/// The briefing's sections in their order (training.md §18.2.2): each a list of paragraphs.
pub const SECTIONS: [&str; 8] =
    ["mission", "target", "enemy", "our_forces", "weather_area", "execution", "coordination", "signal"];

/// The tanker's events for the player's jet (`shared/ai/tanker.gd`, the flight's `tanker` events): within 1 NM of it
/// (`joined`), then the boom operator's calls (`iaf_ai::tanker::Event`).
pub const TANKER_EVENTS: [&str; 7] =
    ["joined", "cleared_precontact", "cleared_contact", "contact", "disconnect", "breakaway", "complete"];

/// An item's grade on the US Navy's flight-training scale (training.md §18.2.4), worst first.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum Grade {
    Unsatisfactory,
    BelowAverage,
    Average,
    AboveAverage,
}

impl Grade {
    pub fn id(self) -> &'static str {
        match self {
            Grade::Unsatisfactory => "unsat",
            Grade::BelowAverage => "below",
            Grade::Average => "average",
            Grade::AboveAverage => "above",
        }
    }
}

/// A lesson's grade (training.md §18.2.4): Pass, Marginal (passed with an item Below average), Unsatisfactory.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum LessonGrade {
    Unsatisfactory,
    Marginal,
    Pass,
}

impl LessonGrade {
    pub fn id(self) -> &'static str {
        match self {
            LessonGrade::Unsatisfactory => "unsat",
            LessonGrade::Marginal => "marginal",
            LessonGrade::Pass => "pass",
        }
    }

    pub fn of(id: &str) -> Option<LessonGrade> {
        [LessonGrade::Unsatisfactory, LessonGrade::Marginal, LessonGrade::Pass].into_iter().find(|r| r.id() == id)
    }

    /// Marginal counts as passed.
    pub fn passed(self) -> bool {
        self != LessonGrade::Unsatisfactory
    }
}

/// The lesson's grade: Unsatisfactory when the flight failed (a crash, a fail rule) or an item is Unsatisfactory,
/// Marginal with an item Below average, else Pass.
pub fn lesson_grade(flight_passed: bool, items: &[Grade]) -> LessonGrade {
    match items.iter().min() {
        _ if !flight_passed => LessonGrade::Unsatisfactory,
        Some(Grade::Unsatisfactory) => LessonGrade::Unsatisfactory,
        Some(Grade::BelowAverage) => LessonGrade::Marginal,
        _ => LessonGrade::Pass,
    }
}

/// How a standard reads the flown value: at most (`Max`), at least (`Min`), or its distance from a target (`Tol`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Limit {
    Max,
    Min,
    Tol(f64),
}

/// A graded item's standard: the limits of Above average, Average (the standard itself) and Below average, in that
/// order; past the last, Unsatisfactory. `Max`: the flown value at most each; `Min`: at least each (falling);
/// `Tol(target)`: the distance from the target at most each.
#[derive(Debug, Clone, PartialEq)]
pub struct Standard {
    pub limit: Limit,
    pub bands: [f64; 3],
    pub unit: String,
}

impl Standard {
    pub fn parse(v: &Value) -> Result<Standard> {
        let b = v["bands"].as_array().context("standard: \"bands\" must be [above, average, below]")?;
        let b: Vec<f64> = b.iter().filter_map(Value::as_f64).collect();
        let bands: [f64; 3] = b.try_into().ok().context("standard: \"bands\" must be three numbers")?;
        let limit = match v["limit"].as_str() {
            Some("max") => Limit::Max,
            Some("min") => Limit::Min,
            Some("tol") => Limit::Tol(v["target"].as_f64().context("standard: \"tol\" needs \"target\"")?),
            l => bail!("standard: \"limit\" must be \"max\", \"min\" or \"tol\", not {l:?}"),
        };
        let rising = bands.windows(2).all(|w| w[0] <= w[1]);
        let falling = bands.windows(2).all(|w| w[0] >= w[1]);
        ensure!(if limit == Limit::Min { falling } else { rising }, "standard: bands {bands:?} out of order");
        Ok(Standard { limit, bands, unit: v["unit"].as_str().context("standard: \"unit\"")?.to_string() })
    }

    /// The grade of the flown value; not flown (None) is Unsatisfactory.
    pub fn grade(&self, flown: Option<f64>) -> Grade {
        let Some(f) = flown else { return Grade::Unsatisfactory };
        let within = |b: f64| match self.limit {
            Limit::Max => f <= b,
            Limit::Min => f >= b,
            Limit::Tol(_) => self.gap(f).abs() <= b,
        };
        match self.bands.iter().position(|b| within(*b)) {
            Some(0) => Grade::AboveAverage,
            Some(1) => Grade::Average,
            Some(_) => Grade::BelowAverage,
            None => Grade::Unsatisfactory,
        }
    }

    /// The gap: the flown value less what should have been flown (the target, or the Average limit); in degrees the
    /// shorter way round (359° against 1° is −2°).
    pub fn gap(&self, flown: f64) -> f64 {
        let d = flown - self.should();
        if self.unit == "deg" { (d + 180.0).rem_euclid(360.0) - 180.0 } else { d }
    }

    /// What should have been flown: the target (`Tol`) or the Average limit.
    pub fn should(&self) -> f64 {
        match self.limit {
            Limit::Tol(t) => t,
            _ => self.bands[1],
        }
    }

    pub fn to_json(&self) -> Value {
        let mut v = json!({"bands": self.bands, "unit": self.unit});
        match self.limit {
            Limit::Max => v["limit"] = json!("max"),
            Limit::Min => v["limit"] = json!("min"),
            Limit::Tol(t) => {
                v["limit"] = json!("tol");
                v["target"] = json!(t);
            }
        }
        v
    }
}

/// A lesson's kind: a day lesson, the phase's night lesson, its check ride.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Kind {
    Day,
    Night,
    Check,
}

#[derive(Debug, Clone)]
pub struct Lesson {
    pub id: String,
    pub kind: Kind,
    /// Flown at night: the night lesson, and the check rides that say so.
    pub night: bool,
    /// A new pilot's first starts and taxis (course.json `forgives`): a switch that did nothing does not fail it, and a
    /// phase without clearance waits for the instructor's warning (training.md §3.3).
    pub forgives: bool,
    pub title: Value,
    /// What it trains, one line for the lesson list.
    pub line: Value,
    /// The line of a jet that trains it another way, by jet (course.json `lines`).
    pub lines: Map<String, Value>,
    /// Its graded items' ids (a check ride: `Course::items`).
    pub items: Vec<String>,
    /// The emergencies it teaches.
    pub emergencies: Vec<String>,
    /// The jets whose course has the lesson (course.json `jets`); empty: every jet's.
    pub jets: Vec<String>,
    /// The mission that flies it, by jet.
    pub missions: Map<String, Value>,
    /// Its content from the phase's lesson file (training.md §16): `briefing`, `lesson_tab`, `calls`, `diagrams` (the
    /// file's diagrams it names); null without.
    pub content: Value,
}

#[derive(Debug, Clone)]
pub struct Phase {
    pub id: String,
    pub title: Value,
    pub lessons: Vec<Lesson>,
}

#[derive(Debug, Clone)]
pub struct Emergency {
    /// The moment its time counts from: "start" (the cold jet, a start fault), "roll" (the take-off roll's start) or "airborne" (the lift-off).
    pub at: String,
    /// Its time after that moment: from, to (s).
    pub window_s: [f64; 2],
    pub label: Value,
    /// The jets it is taught in; empty: every jet.
    pub jets: Vec<String>,
    /// Comes in this phase's check ride alone, the one whose flight gives its occasion (a hung store: the one that
    /// drops bombs), without a lesson of its own; None: in every check ride after the lesson that teaches it.
    pub check: Option<String>,
}

impl Emergency {
    pub fn of(&self, jet: &str) -> bool {
        self.jets.is_empty() || self.jets.iter().any(|j| j == jet)
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Item {
    pub label: Value,
    pub standard: Standard,
    /// The standard of a jet with another limit, by jet (course.json `jets` in the standard).
    pub jets: Map<String, Value>,
    /// What a check ride's mission must give for the item to be graded there (`occasion`); None: every sortie gives it.
    pub occasion: Option<String>,
    /// The instructor's comments on the item flown (`{"above", "below"}`, each `{"en", "he"}`: Above average; Below
    /// average or Unsatisfactory) and what to do next time (`tip`, `{"en", "he"}`); None for an item its phase has not
    /// written them for yet.
    pub comments: Option<Value>,
    pub tip: Option<Value>,
}

impl Item {
    /// The standard `jet` is graded against.
    pub fn standard(&self, jet: &str) -> Standard {
        self.jets.get(jet).and_then(|v| Standard::parse(v).ok()).unwrap_or_else(|| self.standard.clone())
    }

    /// The instructor's comment on the item graded `g` and what to do next time: Above average its `above` comment;
    /// Below average and Unsatisfactory its `below` comment and the tip; Average none.
    pub fn comment(&self, g: Grade) -> (Option<Value>, Option<Value>) {
        let c = |k: &str| self.comments.as_ref().map(|c| c[k].clone()).filter(|v| !v.is_null());
        match g {
            Grade::AboveAverage => (c("above"), None),
            Grade::Average => (None, None),
            _ => (c("below"), self.tip.clone()),
        }
    }
}

#[derive(Debug, Clone)]
pub struct Course {
    /// Per jet's unit id: `airframe` (its aircraft definition, whose `course` figures the items are measured against),
    /// `base`, `instructor`.
    pub jets: Map<String, Value>,
    pub phases: Vec<Phase>,
    pub items: Vec<(String, Item)>,
    pub emergencies: Vec<(String, Emergency)>,
}

fn strings(v: &Value, what: &str) -> Result<Vec<String>> {
    v.as_array()
        .map_or(Ok(vec![]), |a| a.iter().map(|s| s.as_str().map(String::from).context(what.to_string())).collect())
}

fn label(v: &Value, what: &str) -> Result<Value> {
    ensure!(v["en"].is_string() && v["he"].is_string(), "{what}: needs \"en\" and \"he\"");
    Ok(v.clone())
}

/// Phase `phase`'s lesson file, parsed; None for a phase without one.
fn lesson_file(phase: &str) -> Result<Option<Value>> {
    let f = LESSONS.iter().find(|l| l.0 == phase);
    f.map(|l| serde_json::from_str(l.1).with_context(|| format!("lessons/{phase}.json"))).transpose()
}

/// Lesson `id`'s content in phase `phase`'s lesson file, the file's diagrams it names (a paragraph's or a notebook
/// line's `diagram`) added as `diagrams`; null without one.
fn lesson_content(phase: &str, id: &str) -> Result<Value> {
    let Some(f) = lesson_file(phase)? else { return Ok(Value::Null) };
    let mut c = f["lessons"][id].clone();
    if c.is_object() {
        let named: Vec<String> = c["briefing"]["execution"]
            .as_array()
            .into_iter()
            .flatten()
            .chain(c["lesson_tab"].as_array().into_iter().flatten())
            .filter_map(|p| p["diagram"].as_str().map(String::from))
            .collect();
        let mut d = Map::new();
        for n in named {
            let def = f["diagrams"].get(&n).with_context(|| format!("lessons/{phase}.json: {id}: no diagram {n}"))?;
            d.insert(n, def.clone());
        }
        c["diagrams"] = Value::Object(d);
    }
    Ok(c)
}

/// The coordinates of a diagram's view: [x, y] pairs on its 0 to 100 frame.
fn check_points(v: &Value, what: &str) -> Result<usize> {
    let a = v.as_array().with_context(|| format!("{what}: needs its points"))?;
    for p in a {
        let ok = p.as_array().is_some_and(|xy| {
            xy.len() == 2 && xy.iter().all(|c| c.as_f64().is_some_and(|c| (0.0..=100.0).contains(&c)))
        });
        ensure!(ok, "{what}: {p} is no [x, y] on the 0 to 100 frame");
    }
    Ok(a.len())
}

/// A diagram of a lesson file (training.md §16.5): its title and points in both languages, a top view with at least
/// one path and a pin for each point, a side view optional with its paths and pins (none or one for each point), every
/// coordinate on the 0 to 100 frame, every note and zone named in both languages.
fn check_diagram(id: &str, d: &Value) -> Result<()> {
    let what = format!("diagram {id}");
    label(&d["title"], &what)?;
    let points = d["points"].as_array().filter(|a| !a.is_empty());
    let points = points.with_context(|| format!("{what}: needs \"points\""))?;
    for (i, p) in points.iter().enumerate() {
        label(p, &format!("{what}: points[{i}]"))?;
        label(&p["hold"], &format!("{what}: points[{i}].hold"))?;
    }
    for view in ["top", "side"] {
        let v = &d[view];
        if v.is_null() {
            ensure!(view == "side", "{what}: needs \"top\"");
            continue;
        }
        for k in v.as_object().with_context(|| format!("{what}: {view}"))?.keys() {
            let ok = ["paths", "pins", "runway", "zones", "notes"].contains(&k.as_str());
            ensure!(ok, "{what}: {view}.{k} is no field");
        }
        let paths = v["paths"].as_array().filter(|a| !a.is_empty());
        for (i, p) in paths.with_context(|| format!("{what}: {view} needs \"paths\""))?.iter().enumerate() {
            ensure!(
                check_points(&p["track"], &format!("{what}: {view}.paths[{i}]"))? >= 2,
                "{what}: a path of one point"
            );
            let kind = p["kind"].as_str().unwrap_or("own");
            ensure!(["own", "other"].contains(&kind), "{what}: {view}.paths[{i}]: \"kind\" {kind}");
        }
        let pins = check_points(&v["pins"], &format!("{what}: {view}.pins"))?;
        ensure!(pins == points.len() || (view == "side" && pins == 0), "{what}: {view} needs a pin for each point");
        if !v["runway"].is_null() {
            ensure!(check_points(&v["runway"], &what)? == 2, "{what}: {view}.runway is [from, to]");
        }
        for (i, z) in v["zones"].as_array().into_iter().flatten().enumerate() {
            check_points(&json!([z["at"]]), &what)?;
            ensure!(z["r"].as_f64().is_some_and(|r| r > 0.0), "{what}: {view}.zones[{i}] needs \"r\"");
            label(z, &format!("{what}: {view}.zones[{i}]"))?;
        }
        for (i, n) in v["notes"].as_array().into_iter().flatten().enumerate() {
            check_points(&json!([n["at"]]), &what)?;
            label(n, &format!("{what}: {view}.notes[{i}]"))?;
        }
    }
    Ok(())
}

/// A paragraph, a notebook line or a call's line: `en` and `he`, and `jets`, optional, jets of the course.
fn check_text(v: &Value, what: &str, jets: &Value) -> Result<()> {
    label(v, what)?;
    for j in strings(&v["jets"], what)? {
        ensure!(jets[&j].is_object(), "{what}: \"jets\" names {j}, no jet of the course");
    }
    Ok(())
}

/// Lesson `key`'s content (training.md §16): every section of the briefing with a paragraph, the Execution's places and
/// switches known, the notebook's lines, the calls' ids unique and their tests known; a check ride has no calls.
fn check_content(key: &str, c: &Value, jets: &Value, check_ride: bool) -> Result<()> {
    if c.is_null() {
        return Ok(());
    }
    for k in c.as_object().with_context(|| format!("{key}: its content must be an object"))?.keys() {
        let ok = ["missions", "briefing", "lesson_tab", "calls", "diagrams"].contains(&k.as_str());
        ensure!(ok, "{key}: \"{k}\" is no field");
    }
    let b = &c["briefing"];
    for s in SECTIONS {
        let ps = b[s].as_array().filter(|a| !a.is_empty());
        let ps = ps.with_context(|| format!("{key}: \"briefing.{s}\" needs its paragraphs"))?;
        for (i, p) in ps.iter().enumerate() {
            let what = format!("{key}: briefing.{s}[{i}]");
            check_text(p, &what, jets)?;
            if let Some(at) = p.get("at") {
                let ok = at.as_str().is_some_and(|a| crate::training::STEP_PLACES.contains(&a));
                ensure!(ok, "{what}: \"at\" {at} is no place");
            }
            for sw in strings(&p["switches"], &what)? {
                ensure!(crate::training::STEPS.contains(&sw.as_str()), "{what}: switch {sw} is no start-up step");
            }
        }
    }
    if let Some(o) = b.as_object() {
        for k in o.keys() {
            ensure!(SECTIONS.contains(&k.as_str()), "{key}: \"briefing.{k}\" is no section");
        }
    }
    for (i, l) in c["lesson_tab"].as_array().into_iter().flatten().enumerate() {
        let what = format!("{key}: lesson_tab[{i}]");
        check_text(l, &what, jets)?;
        if !l["wait"].is_null() {
            label(&l["wait"], &what)?;
        }
    }
    // A section shows each text once in each jet's lesson, in both languages (an entry for all jets and its copy for
    // one jet showed the tower call twice in the Adir's lesson 1.2, 3 Dec 2026).
    for (jet, j) in jets.as_object().into_iter().flatten() {
        let c = for_jet(c, jet, j);
        let secs = SECTIONS.iter().map(|s| (format!("briefing.{s}"), &c["briefing"][s]));
        for (s, ps) in secs.chain([("lesson_tab".to_string(), &c["lesson_tab"])]) {
            let ps = ps.as_array().map_or(&[][..], |a| a.as_slice());
            for (i, p) in ps.iter().enumerate() {
                for lang in ["en", "he"] {
                    let twice = ps[..i].iter().any(|q| q[lang] == p[lang]);
                    ensure!(!twice, "{key} {jet}: {s}[{i}] repeats an earlier {lang} text");
                }
            }
        }
    }
    let calls = c["calls"].as_array().map_or(&[][..], |a| a.as_slice());
    ensure!(!check_ride || calls.is_empty(), "{key}: a check ride has no calls");
    let mut ids: Vec<&str> = vec![];
    for (i, call) in calls.iter().enumerate() {
        let id = call["id"].as_str().with_context(|| format!("{key}: calls[{i}] without \"id\""))?;
        ensure!(!ids.contains(&id), "{key}: call {id} twice");
        ids.push(id);
        let when = strings(&call["when"], id)?;
        ensure!(!when.is_empty(), "{key}: call {id} needs \"when\"");
        for t in &when {
            ensure!(crate::calls::Test::of(t).is_ok(), "{key}: call {id}: \"{t}\" is no test");
        }
        if let Some(b) = call["before"].as_str() {
            ensure!(crate::calls::Test::of(b).is_ok(), "{key}: call {id}: \"before\": \"{b}\" is no test");
        }
        for j in strings(&call["jets"], id)? {
            ensure!(jets[&j].is_object(), "{key}: call {id}: \"jets\" names {j}, no jet of the course");
        }
        let lines = call["lines"].as_array().filter(|a| !a.is_empty());
        for (n, line) in lines.with_context(|| format!("{key}: call {id} needs \"lines\""))?.iter().enumerate() {
            label(line, &format!("{key}: call {id} line {n}"))?;
        }
    }
    Ok(())
}

/// `v` for jet `jet` (`j`: its entry of `jets`): every array's entries whose `jets` leave it out dropped, at any
/// depth, and in each `en` and `he` text `{jet}`, `{one}` and `{base}` the jet's name, "one" of it (the number agreeing
/// in Hebrew: סופה אחת, ברק אחד) and its home base's name in that language.
pub(crate) fn for_jet(v: &Value, jet: &str, j: &Value) -> Value {
    match v {
        Value::Array(a) => Value::Array(
            a.iter()
                .filter(|e| e["jets"].as_array().is_none_or(|js| js.iter().any(|x| x == jet)))
                .map(|e| for_jet(e, jet, j))
                .collect(),
        ),
        Value::Object(o) => Value::Object(
            o.iter()
                .map(|(k, e)| match (k.as_str(), e.as_str()) {
                    (lang @ ("en" | "he"), Some(t)) => {
                        let name = |f: &str| j[f][lang].as_str().unwrap_or("").to_string();
                        let t = t.replace("{jet}", &name("name")).replace("{one}", &name("one"));
                        (k.clone(), json!(t.replace("{base}", &name("base_name"))))
                    }
                    _ => (k.clone(), for_jet(e, jet, j)),
                })
                .collect(),
        ),
        _ => v.clone(),
    }
}

impl Course {
    /// The course of the data file's text, checked: every lesson's items and emergencies named, a check ride last
    /// in each phase.
    pub fn parse(text: &str) -> Result<Course> {
        let v: Value = serde_json::from_str(text)?;
        let items = v["items"]
            .as_object()
            .context("\"items\"")?
            .iter()
            .map(|(id, i)| {
                let standard = Standard::parse(&i["standard"]).with_context(|| format!("item {id}"))?;
                let jets = i["standard"]["jets"].as_object().cloned().unwrap_or_default();
                for (jet, s) in &jets {
                    ensure!(v["jets"][jet].is_object(), "item {id}: a standard for {jet}, no jet of the course");
                    Standard::parse(s).with_context(|| format!("item {id}, {jet}"))?;
                }
                let text = |v: &Value, what: &str| (!v.is_null()).then(|| label(v, &format!("item {id}: {what}")));
                let tip = text(&i["tip"], "tip").transpose()?;
                let comments = (!i["comments"].is_null()).then(|| i["comments"].clone());
                for k in ["above", "below"] {
                    text(&comments.as_ref().map_or(Value::Null, |c| c[k].clone()), k).transpose()?;
                }
                let occasion = i["occasion"].as_str().map(String::from);
                if let Some(o) = &occasion {
                    ensure!(
                        OCCASIONS.contains(&o.as_str()) || TASKS.contains(&o.as_str()),
                        "item {id}: \"occasion\" {o} is no occasion"
                    );
                }
                Ok((id.clone(), Item { label: label(&i["label"], id)?, standard, jets, occasion, comments, tip }))
            })
            .collect::<Result<Vec<_>>>()?;
        let emergencies = v["emergencies"]
            .as_object()
            .context("\"emergencies\"")?
            .iter()
            .map(|(id, e)| {
                let w: Vec<f64> = e["window_s"].as_array().into_iter().flatten().filter_map(Value::as_f64).collect();
                ensure!(w.len() == 2 && w[0] <= w[1], "emergency {id}: \"window_s\" must be [from, to]");
                let at = e["at"].as_str().unwrap_or("");
                ensure!(
                    ["start", "engine_start", "roll", "airborne"].contains(&at),
                    "emergency {id}: \"at\" must be \"start\", \"engine_start\", \"roll\" or \"airborne\""
                );
                let jets = strings(&e["jets"], id)?;
                for j in &jets {
                    ensure!(v["jets"][j].is_object(), "emergency {id}: \"jets\" names {j}, no jet of the course");
                }
                let label = label(&e["label"], id)?;
                let check = e["check"].as_str().map(String::from);
                if let Some(c) = &check {
                    let phase = v["phases"].as_array().into_iter().flatten().any(|p| p["id"] == **c);
                    ensure!(phase, "emergency {id}: \"check\" names {c}, no phase of the course");
                }
                Ok((id.clone(), Emergency { at: at.into(), window_s: [w[0], w[1]], label, jets, check }))
            })
            .collect::<Result<Vec<_>>>()?;
        let mut phases = vec![];
        for p in v["phases"].as_array().context("\"phases\"")? {
            let pid = p["id"].as_str().context("phase without \"id\"")?.to_string();
            let mut lessons = vec![];
            for l in p["lessons"].as_array().with_context(|| format!("{pid}: \"lessons\""))? {
                let id = l["id"].as_str().with_context(|| format!("{pid}: a lesson without \"id\""))?.to_string();
                let key = format!("{pid}.{id}");
                let kind = match l["kind"].as_str() {
                    None | Some("day") => Kind::Day,
                    Some("night") => Kind::Night,
                    Some("check") => Kind::Check,
                    Some(k) => bail!("{key}: \"kind\" {k} is no lesson kind"),
                };
                let items = strings(&l["items"], &key)?;
                let emergencies = strings(&l["emergencies"], &key)?;
                for i in &items {
                    ensure!(v["items"][i].is_object(), "{key}: item {i} is not in \"items\"");
                }
                for e in &emergencies {
                    ensure!(v["emergencies"][e].is_object(), "{key}: emergency {e} is not in \"emergencies\"");
                }
                ensure!(kind == Kind::Check || !items.is_empty(), "{key}: a lesson grades at least one item");
                let content = lesson_content(&pid, &id)?;
                let mut missions = l["missions"].as_object().cloned().unwrap_or_default();
                if let Some(m) = content["missions"].as_object() {
                    ensure!(missions.is_empty(), "{key}: \"missions\" both in course.json and in its lesson file");
                    missions = m.clone();
                }
                check_content(&key, &content, &v["jets"], kind == Kind::Check)?;
                for (jet, m) in &missions {
                    ensure!(v["jets"][jet].is_object(), "{key}: \"missions\" names {jet}, no jet of the course");
                    if kind == Kind::Check {
                        let m = check_mission(m.as_str().unwrap_or(""))
                            .with_context(|| format!("{key}: mission {m} is not in CHECK_MISSIONS"))?;
                        for t in m["training"]["tasks"].as_array().into_iter().flatten() {
                            ensure!(TASKS.iter().any(|k| t == k), "{key} {jet}: \"tasks\" {t} is no task");
                        }
                    }
                }
                let lines = l["lines"].as_object().cloned().unwrap_or_default();
                for (jet, line) in &lines {
                    ensure!(v["jets"][jet].is_object(), "{key}: \"lines\" names {jet}, no jet of the course");
                    label(line, &format!("{key}: \"lines\" {jet}"))?;
                }
                lessons.push(Lesson {
                    jets: strings(&l["jets"], &key)?,
                    night: kind == Kind::Night || l["night"] == true,
                    forgives: l["forgives"] == true,
                    title: label(&l["title"], &key)?,
                    line: label(&l["line"], &format!("{key}: \"line\""))?,
                    lines,
                    id,
                    kind,
                    items,
                    emergencies,
                    missions,
                    content,
                });
            }
            ensure!(
                lessons.last().is_some_and(|l| l.kind == Kind::Check)
                    && lessons.iter().filter(|l| l.kind == Kind::Check).count() == 1,
                "{pid}: a phase ends with its one check ride"
            );
            phases.push(Phase { title: label(&p["title"], &pid)?, id: pid, lessons });
        }
        for (id, j) in v["jets"].as_object().context("\"jets\"")? {
            label(&j["name"], &format!("jet {id}: \"name\""))?;
            label(&j["base_name"], &format!("jet {id}: \"base_name\""))?;
            label(&j["one"], &format!("jet {id}: \"one\""))?;
        }
        for (pid, _) in LESSONS {
            let p =
                phases.iter().find(|p| p.id == *pid).with_context(|| format!("lessons/{pid}.json: no such phase"))?;
            let file = lesson_file(pid)?.unwrap_or_default();
            for (id, d) in file["diagrams"].as_object().into_iter().flatten() {
                check_diagram(id, d).with_context(|| format!("lessons/{pid}.json"))?;
            }
            for id in file["lessons"].as_object().cloned().unwrap_or_default().keys() {
                ensure!(p.lessons.iter().any(|l| l.id == *id), "lessons/{pid}.json: {id} is no lesson of the phase");
            }
        }
        let jets = v["jets"].as_object().context("\"jets\"")?.clone();
        for (j, d) in &jets {
            let a = d["airframe"].as_str().unwrap_or("");
            ensure!(iaf_flight::airframe::get(a).is_some(), "jet {j}: \"airframe\" {a:?} is no aircraft definition");
        }
        Ok(Course { jets, phases, items, emergencies })
    }

    /// A lesson's key: `<phase id>.<lesson id>`.
    pub fn key(&self, phase: usize, lesson: usize) -> String {
        format!("{}.{}", self.phases[phase].id, self.phases[phase].lessons[lesson].id)
    }

    /// The lesson of key `key`: (phase, lesson) indices.
    pub fn find(&self, key: &str) -> Option<(usize, usize)> {
        let (p, l) = key.split_once('.')?;
        let pi = self.phases.iter().position(|x| x.id == p)?;
        Some((pi, self.phases[pi].lessons.iter().position(|x| x.id == l)?))
    }

    /// Lesson `key` is a check ride: no instructor's calls or highlights in flight, an unannounced emergency
    /// (training.md §18.2.5); false for a key that is no lesson.
    pub fn is_check_ride(&self, key: &str) -> bool {
        self.find(key).is_some_and(|(p, l)| self.phases[p].lessons[l].kind == Kind::Check)
    }

    /// Lesson `key` forgives (`Lesson::forgives`); false for a key that is no lesson.
    pub fn forgives(&self, key: &str) -> bool {
        self.find(key).is_some_and(|(p, l)| self.phases[p].lessons[l].forgives)
    }

    /// The lesson the mission `mission` (its readable id) flies in jet `jet`'s course, by key.
    pub fn lesson_of(&self, jet: &str, mission: &str) -> Option<String> {
        self.phases.iter().enumerate().find_map(|(pi, p)| {
            let li = p.lessons.iter().position(|l| l.missions.get(jet).and_then(Value::as_str) == Some(mission))?;
            Some(self.key(pi, li))
        })
    }

    pub fn item(&self, id: &str) -> Option<&Item> {
        self.items.iter().find(|i| i.0 == id).map(|i| &i.1)
    }

    /// A lesson's graded items. A check ride's, flown as mission `mission`: every item of this phase's and the earlier
    /// phases' lessons, in course order, that the mission gives occasion for (the item's `occasion`, `occasion`: the
    /// formation's items only with a flight, the tanker's only with a tanker, the night lighting only with the night
    /// cards, an overhead pattern only when its plan flies one). Another lesson's: its own items.
    pub fn items(&self, phase: usize, lesson: usize, mission: &Value) -> Vec<String> {
        self.ride_items(phase, lesson, mission, |i| self.given(i, mission))
    }

    /// Jet `jet`'s course has lesson `l`.
    fn flies(l: &Lesson, jet: &str) -> bool {
        l.jets.is_empty() || l.jets.iter().any(|j| j == jet)
    }

    /// Mission `mission` gives occasion for item `id` (its `occasion`; none: every sortie).
    fn given(&self, id: &str, mission: &Value) -> bool {
        self.item(id).is_some_and(|x| x.occasion.as_ref().is_none_or(|o| occasion(mission, o)))
    }

    /// A lesson's own items; a check ride's, the items of its phase's and the earlier phases' lessons that `keep`
    /// keeps, in course order.
    fn ride_items(&self, phase: usize, lesson: usize, mission: &Value, keep: impl Fn(&String) -> bool) -> Vec<String> {
        let l = &self.phases[phase].lessons[lesson];
        if l.kind != Kind::Check {
            return l.items.clone();
        }
        let mut out: Vec<String> = vec![];
        let jet = mission["start"]["unit"].as_str().unwrap_or("");
        for i in
            self.phases[..=phase].iter().flat_map(|p| &p.lessons).filter(|x| Self::flies(x, jet)).flat_map(|x| &x.items)
        {
            if !out.contains(i) && keep(i) {
                out.push(i.clone());
            }
        }
        out
    }

    /// The items a flight of lesson (`phase`, `lesson`) as mission `mission` is graded on, with `failures` the flight's
    /// failures (their flight ids, `iaf_flight::sixdof::failures::Failure::id`, and whether each came on the ground):
    /// in a check ride, an item of a lesson without emergencies when the mission gives its occasion (`items`), one of an
    /// emergency lesson when one of that lesson's emergencies came (an emergency of the take-off roll comes on the
    /// ground, one of the flight in the air).
    pub fn graded_items(&self, phase: usize, lesson: usize, mission: &Value, failures: &[(&str, bool)]) -> Vec<String> {
        let came = |e: &String| {
            let roll = self.emergency(e).is_some_and(|x| x.at != "airborne");
            // Any of the failures the emergency stands for (the seeds cover its picks: two, the leak's five, the
            // start's six).
            (0..30).any(|seed| {
                iaf_flight::sixdof::failures::from_course(e, "airborne", 0.0, seed)
                    .is_some_and(|(f, _)| failures.contains(&(f.id(), roll)))
            })
        };
        let jet = mission["start"]["unit"].as_str().unwrap_or("");
        let lessons = || self.phases[..=phase].iter().flat_map(|p| &p.lessons).filter(|x| Self::flies(x, jet));
        // An item is given when a lesson grading it teaches no emergency and the mission gives its occasion, or one of
        // the lesson's emergencies came (a failure's altitude held, without a level leg). One come on the ground gives
        // only the emergency lessons' own items: nothing in the air to hold an altitude from (a gear fault on the roll).
        let own = |i: &String, e: &String| {
            came(e) && (self.emergency(e).is_some_and(|x| x.at == "airborne") || self.emergency_only(phase, i))
        };
        let given = |i: &String| {
            lessons().any(|x| {
                x.items.contains(i)
                    && if x.emergencies.is_empty() {
                        self.given(i, mission)
                    } else {
                        x.emergencies.iter().any(|e| own(i, e))
                    }
            })
        };
        self.ride_items(phase, lesson, mission, given)
    }

    /// Item `id` is graded by emergency lessons only, in phases up to `phase`: a check ride leaves it out when the
    /// flight gave no occasion for it (an airborne fire: no abort to grade).
    pub fn emergency_only(&self, phase: usize, id: &str) -> bool {
        let mut grading =
            self.phases[..=phase].iter().flat_map(|p| &p.lessons).filter(|l| l.items.iter().any(|i| i == id));
        grading.all(|l| !l.emergencies.is_empty())
    }

    pub fn emergency(&self, id: &str) -> Option<&Emergency> {
        self.emergencies.iter().find(|e| e.0 == id).map(|e| &e.1)
    }

    /// The emergencies jet `jet`'s course has taught by phase `phase`'s check ride: those of its lessons and the
    /// earlier phases', and those of that check ride alone ([`Emergency::check`]).
    pub fn taught(&self, phase: usize, jet: &str) -> Vec<String> {
        let mut out: Vec<String> = vec![];
        for e in self.phases[..=phase]
            .iter()
            .flat_map(|p| &p.lessons)
            .filter(|l| Self::flies(l, jet))
            .flat_map(|l| &l.emergencies)
        {
            if !out.contains(e) && self.emergency(e).is_some_and(|x| x.of(jet)) {
                out.push(e.clone());
            }
        }
        let here = |e: &Emergency| e.check.as_ref() == Some(&self.phases[phase].id) && e.of(jet);
        out.extend(self.emergencies.iter().filter(|(_, e)| here(e)).map(|(id, _)| id.clone()));
        out
    }

    /// A check ride's unannounced emergency (training.md §18.2.5) in jet `jet`: from check ride 2 on, one emergency
    /// already taught, at a random time inside its window after its moment (`Emergency::at`). `seed` makes the pick; None for
    /// a lesson that is no check ride, check ride 1, or nothing taught. (emergency id, its moment, the time after it s)
    pub fn check_ride_emergency(&self, jet: &str, key: &str, seed: u64) -> Option<(String, String, f64)> {
        let (p, l) = self.find(key)?;
        if self.phases[p].lessons[l].kind != Kind::Check || p == 0 {
            return None;
        }
        let taught = self.taught(p, jet);
        let mut r = Mix(seed);
        let id = taught.get((r.next() % taught.len().max(1) as u64) as usize)?;
        let e = self.emergency(id)?;
        let f = (r.next() >> 11) as f64 / (1u64 << 53) as f64;
        let t = e.window_s[0] + f * (e.window_s[1] - e.window_s[0]);
        Some((id.clone(), e.at.clone(), (t * 10.0).round() / 10.0))
    }

    /// Jet `jet`'s figures the items are measured against (its aircraft definition's `course`); None without.
    pub fn figures(&self, jet: &str) -> Option<&'static iaf_flight::airframe::CourseFigures> {
        iaf_flight::airframe::get(self.jets.get(jet)?["airframe"].as_str()?)?.course.as_ref()
    }

    /// The course of jet `jet` for the screens: `jet`, `base`, `instructor`, `phases` (each `id`, `title`, `lessons`:
    /// `key`, `kind`, `night`, `title`, `mission` (the readable id, or null), `items` (`id`, `label`, `standard`),
    /// `emergencies` (`id`, `label`)). None for a jet without a course.
    pub fn to_json(&self, jet: &str) -> Option<Value> {
        let j = self.jets.get(jet)?;
        let phases: Vec<Value> = self
            .phases
            .iter()
            .enumerate()
            .map(|(pi, p)| {
                let lessons: Vec<Value> = p
                    .lessons
                    .iter()
                    .enumerate()
                    .filter(|(_, l)| Self::flies(l, jet))
                    .map(|(li, l)| {
                        let mission = l.missions.get(jet).and_then(Value::as_str).and_then(check_mission);
                        let items: Vec<Value> = self
                            .items(pi, li, mission.unwrap_or(&Value::Null))
                            .iter()
                            .filter_map(|id| {
                                let i = self.item(id)?;
                                Some(json!({"id": id, "label": i.label, "standard": i.standard(jet).to_json()}))
                            })
                            .collect();
                        let emergencies: Vec<Value> = l
                            .emergencies
                            .iter()
                            .filter_map(|id| Some((id, self.emergency(id).filter(|e| e.of(jet))?)))
                            .map(|(id, e)| json!({"id": id, "label": e.label}))
                            .collect();
                        json!({
                            "key": self.key(pi, li),
                            "kind": match l.kind { Kind::Day => "day", Kind::Night => "night", Kind::Check => "check" },
                            "night": l.night,
                            "title": l.title,
                            "line": l.lines.get(jet).unwrap_or(&l.line),
                            "mission": l.missions.get(jet).cloned().unwrap_or(Value::Null),
                            "items": items,
                            "emergencies": emergencies,
                            "briefing": for_jet(&l.content["briefing"], jet, j),
                            "lesson_tab": for_jet(&l.content["lesson_tab"], jet, j),
                            "diagrams": for_jet(&l.content["diagrams"], jet, j),
                            "calls": for_jet(&l.content["calls"], jet, j),
                        })
                    })
                    .collect();
                json!({"id": p.id, "title": p.title, "lessons": lessons})
            })
            .collect();
        Some(json!({"jet": jet, "base": j["base"], "instructor": j["instructor"], "phases": phases}))
    }

    /// The logbook of jet `jet`'s course from the pilot's attempts (lesson key, grade id, date), oldest first: per
    /// lesson its `best` grade (the best attempt; the latest of equals) with its `date` and its `attempts`; per phase
    /// `passed` (lessons passed, Marginal included), `lessons` and `next` (the first lesson not passed, or null); the
    /// course's `next` (the first not passed in course order, or null when all are). Attempts of keys outside the
    /// course are left out.
    pub fn logbook(&self, jet: &str, attempts: &[(String, String, String)]) -> Value {
        let mut phases = vec![];
        let mut next = Value::Null;
        for (pi, p) in self.phases.iter().enumerate() {
            let mut lessons = vec![];
            let mut passed = 0;
            let mut first_open = Value::Null;
            let mine_lessons = (0..p.lessons.len()).filter(|&li| Self::flies(&p.lessons[li], jet));
            for li in mine_lessons {
                let key = self.key(pi, li);
                let mine: Vec<_> = attempts.iter().filter(|a| a.0 == key).collect();
                let best = mine.iter().filter_map(|a| Some((LessonGrade::of(&a.1)?, a))).fold(
                    None,
                    |b: Option<(LessonGrade, _)>, x| if b.is_some_and(|b| b.0 > x.0) { b } else { Some(x) },
                );
                let ok = best.is_some_and(|b| b.0.passed());
                if ok {
                    passed += 1;
                } else if first_open.is_null() {
                    first_open = json!(key);
                }
                lessons.push(json!({
                    "key": key,
                    "best": best.map(|b| b.0.id()),
                    "date": best.map(|b| b.1.2.clone()),
                    "attempts": mine.len(),
                }));
            }
            if next.is_null() {
                next = first_open.clone();
            }
            phases.push(json!({
                "id": p.id,
                "passed": passed,
                "lessons": lessons.len(),
                "next": first_open,
                "results": lessons,
            }));
        }
        json!({"phases": phases, "next": next})
    }
}

/// splitmix64: a seed's stream of numbers, enough for the check ride's pick.
struct Mix(u64);

impl Mix {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^ (z >> 31)
    }
}

/// A course lesson's mission's Execution paragraphs for its jet (its `lesson`, `start.unit`; training.md §16.2), for
/// the briefing map's pins; empty for another mission.
pub fn lesson_execution(mission: &Value) -> Vec<Value> {
    let c = course();
    let jet = mission["start"]["unit"].as_str().unwrap_or("");
    let (Some((p, l)), Some(j)) = (mission["lesson"].as_str().and_then(|k| c.find(k)), c.jets.get(jet)) else {
        return vec![];
    };
    for_jet(&c.phases[p].lessons[l].content["briefing"]["execution"], jet, j).as_array().cloned().unwrap_or_default()
}

/// The check ride's mission of readable id `id` built into the library (`CHECK_MISSIONS`).
pub fn check_mission(id: &str) -> Option<&'static Value> {
    static M: OnceLock<Vec<(&str, Value)>> = OnceLock::new();
    let all = M.get_or_init(|| {
        CHECK_MISSIONS.iter().map(|(k, t)| (*k, serde_json::from_str(t).expect("a check ride's mission"))).collect()
    });
    all.iter().find(|m| m.0 == id).map(|m| &m.1)
}

/// The course data built into the library (`modern-iaf/data/training/course.json`).
pub fn course() -> &'static Course {
    static C: OnceLock<Course> = OnceLock::new();
    C.get_or_init(|| Course::parse(DATA).expect("modern-iaf/data/training/course.json"))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Jet `jet`'s checklist card (the data/checklists file whose `jets` names it).
    fn card_of(jet: &str) -> Value {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/checklists");
        std::fs::read_dir(dir)
            .unwrap()
            .filter_map(|e| serde_json::from_str::<Value>(&std::fs::read_to_string(e.ok()?.path()).ok()?).ok())
            .find(|v| v["jets"].as_array().is_some_and(|js| js.iter().any(|j| j == jet)))
            .unwrap_or_else(|| panic!("no card names {jet}"))
    }

    /// The phases jet `jet`'s course flies: those whose lessons name its missions (a jet's course is built phase by
    /// phase: modern-iaf/docs/training.md §13.1).
    fn flown(c: &Course, jet: &str, p: &Phase) -> bool {
        let own = p.lessons.iter().filter(|l| Course::flies(l, jet));
        let n = own.clone().filter(|l| l.missions.contains_key(jet)).count();
        assert!(n == 0 || n == own.count(), "{}: {jet} has missions for some lessons only", p.id);
        n > 0 && c.jets.contains_key(jet)
    }

    /// Each course emergency the flight can start is a failure the jet has (`failures::from_course`,
    /// `Failure::allowed`, modern-iaf/docs/training.md §15).
    #[test]
    fn course_emergencies_are_flight_failures() {
        use iaf_flight::sixdof::failures::from_course;
        let jets = |jet: &str| match jet {
            "f16d" => iaf_flight::sixdof::jets::by_type("F-16"),
            "f16i" => iaf_flight::sixdof::jets::by_type("F-16I"),
            "f15i" => iaf_flight::sixdof::jets::by_type("F-15I"),
            "f15c" => iaf_flight::sixdof::jets::by_type("F-15C"),
            _ => iaf_flight::sixdof::jets::by_type("F-35I"),
        };
        for (id, e) in &course().emergencies {
            for jet in course().jets.keys().map(String::as_str).filter(|j| e.of(j)) {
                for seed in 0..5 {
                    let (f, _) =
                        from_course(id, &e.at, e.window_s[0], seed).unwrap_or_else(|| panic!("{id}: no failure"));
                    let j = jets(jet).unwrap();
                    assert_eq!(f.allowed(j.systems, j.burn_through()), Ok(()), "{id} on {jet}");
                }
            }
        }
    }

    /// Every failure built for a jet has a way into its course (a lesson teaches an emergency that starts it, so a
    /// check ride can give it): the F-15s all of their failures, every jet the trim runaway. A failure that came is
    /// recognised for its grade, whichever of the emergency's failures the pick chose.
    #[test]
    fn built_failures_have_a_way_into_the_course() {
        use iaf_flight::sixdof::failures::{Failure, from_course};
        use iaf_flight::sixdof::jets::Systems;
        let c = course();
        for (jet, systems) in
            [("f15i", Systems::F15), ("f15c", Systems::F15), ("f16i", Systems::F16), ("f35i", Systems::None)]
        {
            // The last check ride's, and those that come in one phase's check ride alone.
            let mut taught = c.taught(c.phases.len() - 1, jet);
            taught.extend((0..c.phases.len()).flat_map(|p| c.taught(p, jet)));
            taught.sort();
            taught.dedup();
            let starts: Vec<(Failure, &str, bool)> = taught
                .iter()
                .flat_map(|id| {
                    let at = c.emergency(id).unwrap().at.clone();
                    (0..30).map(move |seed| (from_course(id, &at, 0.0, seed).unwrap().0, id.as_str(), at != "airborne"))
                })
                .collect();
            let want = Failure::ALL.into_iter().filter(|f| f.allowed(systems, jet == "f15i").is_ok());
            let lacking: Vec<&str> = want
                .filter(|f| systems == Systems::F15 || *f == Failure::TrimRunaway)
                .filter(|f| !starts.iter().any(|s| s.0 == *f))
                .map(Failure::id)
                .collect();
            assert!(lacking.is_empty(), "{jet}: no way in for {lacking:?}");
            let (phase, lesson) = (2, c.phases[2].lessons.iter().position(|l| l.id == "systems").unwrap());
            let mission = json!({"start": {"unit": jet}});
            for (f, id, roll) in
                starts.iter().filter(|s| c.phases[phase].lessons[lesson].emergencies.iter().any(|e| e == s.1))
            {
                let graded = c.graded_items(phase, lesson, &mission, &[(f.id(), *roll)]);
                assert!(graded.iter().any(|i| i == "emergency_checklist"), "{jet} {id}: {} not graded", f.id());
            }
        }
    }

    #[test]
    fn the_course_is_the_plans() {
        let c = course();
        assert_eq!(c.phases.len(), 8);
        let count = |k: Kind| c.phases.iter().flat_map(|p| &p.lessons).filter(|l| l.kind == k).count();
        assert_eq!((count(Kind::Day), count(Kind::Night), count(Kind::Check)), (31, 8, 8));
        let night_checks: Vec<usize> = (0..8).filter(|&p| c.phases[p].lessons.last().unwrap().night).collect();
        assert_eq!(night_checks, [2, 4, 7], "check rides 3, 5 and 8 at night");
        for jet in c.jets.keys().map(String::as_str) {
            let j = c.to_json(jet).unwrap();
            assert_eq!(j["phases"].as_array().unwrap().len(), 8);
            assert!(j["phases"][1]["lessons"][1]["line"]["he"].is_string(), "each lesson's line for the list");
        }
        assert!(c.to_json("f15").is_none());
        // The plan: the existing missions are not part of the course.
        assert!(c.lesson_of("f16i", "ramon_takeoff").is_none());
    }

    #[test]
    fn every_lesson_content_resolves_for_each_jet() {
        let c = course();
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let read =
            |p: std::path::PathBuf| -> Value { serde_json::from_str(&std::fs::read_to_string(&p).unwrap()).unwrap() };
        let card_ids = |jet: &str| -> Vec<String> {
            let v = card_of(jet);
            let all = v["sections"].as_array().into_iter().chain(v["refuel"]["sections"].as_array()).flatten();
            all.flat_map(|s| s["items"].as_array().cloned().unwrap_or_default())
                .filter_map(|i| i["id"].as_str().map(String::from))
                .collect()
        };
        // The radio menu's calls (training.md §8; `called:` names them).
        let tower: Vec<&str> = crate::training::GROUND_CALLS
            .into_iter()
            .chain(["radio_check"])
            .chain(crate::training::AIR_CALLS)
            .collect();
        // A flight command, `<command>:<addressee>` (sim_flight.gd COMMANDS, SHAPES, SPACING; 0 the flight, 2..4 one
        // jet, 5 the second element).
        let commands = [
            "rejoin",
            "split",
            "engage",
            "sort",
            "free",
            "low",
            "high",
            "cover",
            "refuel",
            "rtb",
            "check",
            "ops_check",
            "fingertip",
            "line_abreast",
            "trail",
            "echelon_right",
            "echelon_left",
            "diamond",
            "vic",
            "delta",
            "close_up",
            "spread_out",
        ];
        // The AWACS page's requests (docs/ai.md §24.5) and the tanker's request (§25).
        let awacs =
            ["picture", "bogey_dope", "declare", "vector_target", "vector_home", "vector_tanker", "checkin", "judy"];
        let radio = |r: &str| {
            tower.contains(&r)
                || r == "tanker"
                || r.strip_prefix("awacs:").is_some_and(|a| awacs.contains(&a))
                || r.split_once(':')
                    .is_some_and(|(c, n)| commands.contains(&c) && n.parse::<u8>().is_ok_and(|n| n <= 5))
        };
        for (pid, _) in LESSONS {
            let p = c.phases.iter().find(|p| p.id == *pid).unwrap();
            for l in p.lessons.iter().filter(|l| !l.content.is_null()) {
                let key = format!("{pid}.{}", l.id);
                for jet in c.jets.keys().map(String::as_str).filter(|j| flown(c, j, p) && Course::flies(l, j)) {
                    let id = l
                        .missions
                        .get(jet)
                        .and_then(Value::as_str)
                        .unwrap_or_else(|| panic!("{key}: no {jet} mission"));
                    let m = read(data.join("missions").join(format!("{id}.json")));
                    assert_eq!(m["lesson"], key.as_str(), "{id}: its lesson");
                    assert_eq!(m["start"]["unit"], jet, "{id}: its jet");
                    assert_eq!(m["start"]["base"], c.jets[jet]["base"], "{id}: the jet's home base");
                    assert_eq!(c.lesson_of(jet, id).as_deref(), Some(key.as_str()));
                    let ids = card_ids(jet);
                    let j = c.to_json(jet).unwrap();
                    let le = j["phases"]
                        .as_array()
                        .unwrap()
                        .iter()
                        .flat_map(|p| p["lessons"].as_array().unwrap().clone())
                        .find(|x| x["key"] == key.as_str())
                        .unwrap();
                    for s in SECTIONS {
                        assert!(!le["briefing"][s].as_array().unwrap().is_empty(), "{key} {jet}: {s} empty");
                    }
                    let mut tests: Vec<String> = le["calls"]
                        .as_array()
                        .into_iter()
                        .flatten()
                        .flat_map(|x| strings(&x["when"], "").unwrap())
                        .collect();
                    tests.extend(strings(&m["training"]["end"], "").unwrap());
                    for t in tests {
                        match t.split_once(':') {
                            Some(("item", i)) => assert!(ids.contains(&i.to_string()), "{key} {jet}: no card item {i}"),
                            Some(("called", r)) => assert!(radio(r), "{key} {jet}: no radio call {r}"),
                            _ => {}
                        }
                    }
                    for i in strings(&m["training"]["checklist"], "").unwrap() {
                        assert!(ids.contains(&i), "{id}: no card item {i}");
                    }
                    for r in strings(&m["training"]["calls"], "").unwrap() {
                        assert!(radio(&r), "{id}: no radio call {r}");
                    }
                    if l.kind != Kind::Check {
                        assert!(le["calls"].as_array().is_some_and(|c| !c.is_empty()), "{key} {jet}: no calls");
                    }
                }
            }
        }
    }

    /// A call that says what to do now names the control the lesson rings once it is said (kneeboard.gd `_marks`: the
    /// first of the mission's `checklist` items still open), so the voice, its subtitle and the ring agree (3 Dec 2026:
    /// lesson 1.1's power-down said "the IPP first" while BATT was ringed). The call's names are the capitals of the
    /// card's "LABEL – POSITION" items in its text after its last "Now" or "Next", up to a "then"; the first named is
    /// the ringed item's.
    #[test]
    fn each_call_names_the_control_it_rings() {
        let c = course();
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let read =
            |p: std::path::PathBuf| -> Value { serde_json::from_str(&std::fs::read_to_string(&p).unwrap()).unwrap() };
        // The word `w` in `t` (not inside a longer word): the byte offsets of each time it stands there.
        let words = |t: &str, w: &str| -> Vec<usize> {
            let edge = |ch: Option<char>| !ch.is_some_and(|ch| ch.is_alphanumeric());
            let whole = |i: &usize| edge(t[..*i].chars().next_back()) && edge(t[*i + w.len()..].chars().next());
            t.match_indices(w).map(|(i, _)| i).filter(whole).collect()
        };
        let mut checked = 0;
        for jet in c.jets.keys().map(String::as_str) {
            let card = card_of(jet);
            let items: Vec<Value> = card["sections"]
                .as_array()
                .unwrap()
                .iter()
                .flat_map(|s| s["items"].as_array().unwrap().clone())
                .collect();
            let label = |id: &str| -> Option<String> {
                let it = items.iter().find(|i| i["id"] == id)?;
                let (l, _) = it["en"].as_str()?.split_once(" – ")?;
                l.chars()
                    .all(|ch| ch.is_ascii_uppercase() || ch.is_ascii_digit() || " /&".contains(ch))
                    .then(|| l.into())
            };
            let labels: Vec<String> = items.iter().filter_map(|i| label(i["id"].as_str()?)).collect();
            let j = c.to_json(jet).unwrap();
            for le in j["phases"].as_array().unwrap().iter().flat_map(|p| p["lessons"].as_array().unwrap().clone()) {
                let calls = le["calls"].as_array().cloned().unwrap_or_default();
                let Some(id) = le["mission"].as_str().filter(|_| !calls.is_empty()) else { continue };
                let m = read(data.join("missions").join(format!("{id}.json")));
                let list = strings(&m["training"]["checklist"], id).unwrap();
                let mut done = 0; // the items up to the last one a call so far waited for
                for call in &calls {
                    for t in strings(&call["when"], "").unwrap() {
                        if let Some(p) = t.strip_prefix("item:").and_then(|i| list.iter().position(|x| x == i)) {
                            done = done.max(p + 1);
                        }
                    }
                    let lines = call["lines"].as_array().unwrap().iter().filter_map(|l| l["en"].as_str());
                    let text = lines.collect::<Vec<_>>().join(" ");
                    let Some(from) = ["Now", "Next"].iter().filter_map(|w| words(&text, w).pop()).max() else {
                        continue;
                    };
                    // What comes after a "then" is a later step.
                    let tail = &text[from..];
                    let tail = &tail[..words(tail, "then").first().copied().unwrap_or(tail.len())];
                    let Some((_, named)) = labels.iter().filter_map(|l| Some((*words(tail, l).first()?, l))).min()
                    else {
                        continue;
                    };
                    let ringed = list.get(done).and_then(|i| label(i));
                    assert_eq!(Some(named), ringed.as_ref(), "{} {jet}: call {} says {tail:?}", le["key"], call["id"]);
                    checked += 1;
                }
            }
        }
        assert!(checked > 0, "no call named a control");
    }

    /// Check ride `key` grades `want` and the emergency's items in every jet, no emergency come: the items its mission
    /// gives occasion for, each one its plan (its briefing) flies, so a sortie that flies the plan can pass it (an item
    /// not flown is Unsatisfactory).
    fn ride(key: &str, want: &[&[&str]]) {
        let c = course();
        let (p, l) = c.find(key).unwrap();
        let missions = &c.phases[p].lessons[l].missions;
        assert!(missions.len() >= 3, "{key}: a mission per jet");
        let mut want: Vec<&str> = want.concat();
        want.sort();
        for (jet, m) in missions {
            let m = check_mission(m.as_str().unwrap()).unwrap();
            let mut got = c.graded_items(p, l, m, &[]);
            got.sort();
            let mut want = want.clone();
            if jet == "f15c" {
                // No low level by night (no sensor for it, lesson 3.5) and no dive passes (no dumb bomb, lesson 5.1).
                want.retain(|i| match key {
                    "navigation.check" => *i != "low_level_height_error",
                    "ground_attack.check" => !["bomb_hits", "dive_angle_error", "release_height_error"].contains(i),
                    _ => true,
                });
            }
            assert_eq!(got, want, "{key} {jet}");
        }
    }

    /// Phase 1's start-up, cards, tower calls and taxi.
    const GROUND: &[&str] = &["checklist_items", "tower_calls", "startup_time", "ins_aligned", "taxi_speed"];
    /// A sortie's take-off, landing and load.
    const SORTIE: &[&str] = &[
        "max_centreline_offset",
        "liftoff_speed_error",
        "gear_up_time",
        "touchdown_distance",
        "sink_rate",
        "final_aoa_error",
        "landing_centreline",
        "max_g",
    ];

    /// By day: no night lighting.
    #[test]
    fn check_ride_1_grades_the_ground_phase() {
        ride("ground.check", &[GROUND]);
    }

    /// The overhead pattern and the go-around of its plan; its level turns at 45° of bank give no corner speed, and it
    /// flies no slow flight.
    #[test]
    fn check_ride_2_grades_the_pattern_it_flies() {
        ride("pattern.check", &[GROUND, SORTIE, &["pattern_altitude_error", "go_around_height"]]);
    }

    /// At night: the night lighting; the timed route at altitude and low, the ILS to the landing.
    #[test]
    fn check_ride_3_grades_the_night_route_and_the_ils() {
        let nav = [
            "steerpoint_miss",
            "altitude_error",
            "time_on_target",
            "low_level_height_error",
            "localizer_deviation",
            "glideslope_deviation",
            "approach_speed_error",
        ];
        ride("navigation.check", &[GROUND, &["night_lighting"], SORTIE, &nav]);
    }

    /// The four-ship: the formation's items; the box of steerpoints at one altitude.
    #[test]
    fn check_ride_4_grades_the_formation() {
        let four = ["formation_position", "rejoin_time", "flight_commands", "flight_landed"];
        ride("formation.check", &[GROUND, SORTIE, &["steerpoint_miss", "altitude_error"], &four]);
    }

    /// At night at the range: the dive, guided and strafe passes on its targets; one steerpoint, so no leg.
    #[test]
    fn check_ride_5_grades_the_passes() {
        let passes =
            ["bomb_hits", "dive_angle_error", "release_height_error", "strafe_hits", "recovery_height", "guided_hits"];
        ride("ground_attack.check", &[GROUND, &["night_lighting"], SORTIE, &["steerpoint_miss"], &passes]);
    }

    /// The AWACS picture and the tanker; no flight, so no formation item, and its climbing route no level leg.
    #[test]
    fn check_ride_6_grades_the_controller_and_the_tanker() {
        let control =
            ["awacs_checkin", "vector_heading_error", "tanker_contact_time", "tanker_disconnects", "fuel_taken"];
        ride("control.check", &[GROUND, SORTIE, &["steerpoint_miss"], &control]);
    }

    /// Each switch a lesson's briefing shows has its picture from the jet's cockpit (data/switches, front-end.md §10).
    #[test]
    fn every_switch_in_a_briefing_has_its_picture() {
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let file = std::fs::read(data.join("training/lessons/ground.json")).unwrap();
        let ground: Value = serde_json::from_slice(&file).unwrap();
        let mut seen = std::collections::BTreeSet::new();
        for lesson in ground["lessons"].as_object().unwrap().values() {
            for p in lesson["briefing"]["execution"].as_array().unwrap() {
                for sw in strings(&p["switches"], "switches").unwrap() {
                    for jet in strings(&p["jets"], "jets").unwrap() {
                        let pic = data.join(format!("switches/{jet}/{sw}.webp"));
                        assert!(pic.is_file(), "no picture {}", pic.display());
                        seen.insert(jet);
                    }
                }
            }
        }
        assert_eq!(seen.len(), 5, "the five jets' lessons: {seen:?}");
    }

    /// A systems failure in check ride 6 brings the altitude held after it, though the ride's route has no level leg.
    #[test]
    fn a_failure_brings_its_lessons_items_without_their_occasion() {
        let c = course();
        let (p, l) = c.find("control.check").unwrap();
        let m = check_mission("f16i_control_check").unwrap();
        let has = |f: &[(&str, bool)]| c.graded_items(p, l, m, f).contains(&"altitude_error".to_string());
        let (hyd, _) = iaf_flight::sixdof::failures::from_course("hydraulic", "airborne", 0.0, 0).unwrap();
        assert!(!has(&[]) && has(&[(hyd.id(), false)]));
        // A gear fault comes on the take-off roll: no altitude to hold from it, its checklist only.
        for ride in ["f15c_control_check", "f15i_ground_attack_check", "f35i_control_check"] {
            let key = if ride.ends_with("control_check") { "control.check" } else { "ground_attack.check" };
            let (p, l) = c.find(key).unwrap();
            let got = c.graded_items(p, l, check_mission(ride).unwrap(), &[("gear_fault", true)]);
            assert!(got.iter().any(|i| i == "emergency_checklist"), "{ride}");
            assert!(!got.iter().any(|i| i == "altitude_error"), "{ride}: no altitude to grade");
        }
    }

    /// Red 1's three engagements; no tanker and no picture, so neither's items.
    #[test]
    fn check_ride_7_grades_the_fight() {
        let fight = ["targets_killed", "shots_in_reach", "times_killed", "tracking_time"];
        ride("air_to_air.check", &[GROUND, SORTIE, &["steerpoint_miss", "altitude_error"], &fight]);
    }

    /// At night against the range's sites (`range_threats`), with GPS bombs for one; no target of the range, so no
    /// pass is graded; the times shot down, as every sortie's after phase 7; the level run-in at 25,000 ft its
    /// altitude.
    #[test]
    fn check_ride_8_grades_the_sites() {
        let sites = ["sam_hits", "inside_sam_reach", "sam_site_destroyed", "times_killed"];
        ride("threats.check", &[GROUND, &["night_lighting"], SORTIE, &["steerpoint_miss", "altitude_error"], &sites]);
    }

    /// The overhead break of training.md §16.5 is a diagram the loader takes; a pin missing or a point off the frame
    /// is refused.
    #[test]
    fn a_diagram_is_checked() {
        let d: Value = serde_json::from_str(OVERHEAD).unwrap();
        check_diagram("overhead", &d).unwrap();
        let mut bad = d.clone();
        bad["top"]["pins"].as_array_mut().unwrap().pop();
        assert!(check_diagram("overhead", &bad).is_err());
        let mut off = d.clone();
        off["side"]["paths"][0]["track"][0] = json!([120, 0]);
        assert!(check_diagram("overhead", &off).is_err());
    }

    // The same as modern-iaf/tests/data/overhead_diagram.json (inline: a test file read here would join the
    // stamps' sources, crates/iaf-setup stamp.rs).
    const OVERHEAD: &str = r#"{"title": {"en": "The overhead break", "he": "ההקפה עם שבירה"}, "points": [{"en": "Initial", "he": "כניסה", "hold": {"en": "5 nm · 300 kt · 1,500 ft", "he": "5 מייל · 300 קשר · 1,500 רגל"}}, {"en": "Break", "he": "שבירה", "hold": {"en": "4–5 G · level", "he": "4–5 G · אופקית"}}, {"en": "Downwind", "he": "עם הרוח", "hold": {"en": "200 kt · gear down", "he": "200 קשר · כן נסע למטה"}}, {"en": "Final turn", "he": "פנייה לסופית", "hold": {"en": "at the perch", "he": "בנקודת הפנייה"}}, {"en": "Touchdown", "he": "נגיעה", "hold": {"en": "first 1,000 ft", "he": "1,000 רגל ראשונות"}}], "top": {"runway": [[42.0, 62.0], [52.0, 62.0]], "paths": [{"track": [[99.0, 74.0], [64.0, 74.0], [64.0, 74.0], [59.7, 72.3], [56.1, 67.6], [53.7, 60.4], [52.8, 52.0], [53.7, 43.6], [56.1, 36.4], [59.7, 31.7], [64.0, 30.0], [82.0, 30.0], [85.1, 31.2], [87.7, 34.7], [89.5, 39.9], [90.1, 46.0], [89.5, 52.1], [87.7, 57.3], [85.1, 60.8], [82.0, 62.0], [48.0, 62.0]]}], "pins": [[92.0, 74.0], [64.0, 74.0], [73.0, 30.0], [90.1, 46.0], [48.0, 62.0]]}, "side": {"paths": [{"track": [[48, 100], [60, 100], [72, 100], [84, 45], [96, 0]]}], "pins": [[48, 100], [60, 100], [72, 100], [84, 45], [96, 0]], "notes": [{"at": [74, 100], "en": "1,500 ft", "he": "1,500 רגל"}]}}"#;

    #[test]
    fn a_check_ride_grades_what_its_flight_gave_occasion_for() {
        let c = course();
        assert!(c.is_check_ride("pattern.check") && !c.is_check_ride("pattern.overhead") && !c.is_check_ride("x.y"));
        let (p, l) = c.find("pattern.check").unwrap();
        let has = |v: &[String], i: &str| v.iter().any(|x| x == i);
        let m = check_mission("f16i_pattern_check").unwrap();
        let calm = c.graded_items(p, l, m, &[]);
        assert!(has(&calm, "touchdown_distance") && has(&calm, "startup_time"));
        assert!(!has(&calm, "night_lighting"), "a day ride: no night lesson's items");
        assert!(!has(&calm, "fire_throttle_time") && !has(&calm, "airstart_done"), "no emergency came");
        let roll = c.graded_items(p, l, m, &[("engine_fire", true)]);
        assert!(has(&roll, "fire_throttle_time") && has(&roll, "abort_stopped") && !has(&roll, "airstart_done"));
        assert!(c.emergency_only(p, "abort_stopped") && !c.emergency_only(p, "touchdown_distance"));
        let (p, l) = c.find("pattern.engine_fire").unwrap();
        assert_eq!(c.graded_items(p, l, m, &[]), c.items(p, l, m), "a lesson grades its own items");
        assert!(c.figures("f35i").is_some_and(|f| f.final_aoa_deg == 13.0) && c.figures("f15").is_none());
    }

    #[test]
    fn grades_against_the_standard() {
        let s = |t: &str| Standard::parse(&serde_json::from_str(t).unwrap()).unwrap();
        let max = s(r#"{"limit": "max", "bands": [3, 8, 15], "unit": "m"}"#);
        let g: Vec<Grade> = [2.0, 3.0, 5.0, 12.0, 16.0].iter().map(|v| max.grade(Some(*v))).collect();
        use Grade::*;
        assert_eq!(g, [AboveAverage, AboveAverage, Average, BelowAverage, Unsatisfactory]);
        assert_eq!(max.grade(None), Unsatisfactory);
        assert_eq!(max.gap(12.0), 4.0);
        let min = s(r#"{"limit": "min", "bands": [200, 100, 50], "unit": "ft"}"#);
        assert_eq!(
            [250.0, 150.0, 60.0, 40.0].map(|v| min.grade(Some(v))),
            [AboveAverage, Average, BelowAverage, Unsatisfactory]
        );
        let tol = s(r#"{"limit": "tol", "target": 13, "bands": [0.5, 1, 2], "unit": "deg"}"#);
        assert_eq!(
            [13.2, 12.2, 14.5, 10.0].map(|v| tol.grade(Some(v))),
            [AboveAverage, Average, BelowAverage, Unsatisfactory]
        );
        assert_eq!(tol.gap(14.5), 1.5);
        let heading = s(r#"{"limit": "tol", "target": 359, "bands": [5, 10, 20], "unit": "deg"}"#);
        assert_eq!((heading.gap(3.0), heading.grade(Some(3.0))), (4.0, AboveAverage));
        assert!(Standard::parse(&json!({"limit": "max", "bands": [3, 1, 2], "unit": "m"})).is_err());
        assert!(Standard::parse(&json!({"limit": "tol", "bands": [1, 2, 3], "unit": "m"})).is_err());
    }

    #[test]
    fn a_lesson_is_pass_marginal_or_unsatisfactory() {
        use Grade::*;
        assert_eq!(lesson_grade(true, &[AboveAverage, Average]), LessonGrade::Pass);
        assert_eq!(lesson_grade(true, &[Average, BelowAverage]), LessonGrade::Marginal);
        assert_eq!(lesson_grade(true, &[BelowAverage, Unsatisfactory]), LessonGrade::Unsatisfactory);
        assert_eq!(lesson_grade(false, &[AboveAverage]), LessonGrade::Unsatisfactory, "a crash or a fail rule");
        assert!(LessonGrade::Marginal.passed() && !LessonGrade::Unsatisfactory.passed());
    }

    #[test]
    fn the_logbook_keeps_the_best_attempt_and_names_the_next_lesson() {
        let c = course();
        let a = |k: &str, g: &str, d: &str| (k.to_string(), g.to_string(), d.to_string());
        let log = c.logbook(
            "f16i",
            &[
                a("ground.cockpit", "unsat", "2026-11-28T10:00:00"),
                a("ground.cockpit", "marginal", "2026-11-28T11:00:00"),
                a("ground.cockpit", "unsat", "2026-11-28T12:00:00"),
                a("ground.taxi", "pass", "2026-11-28T13:00:00"),
                a("pattern.overhead", "pass", "2026-11-28T14:00:00"),
                a("nowhere.lesson", "pass", "2026-11-28T15:00:00"),
            ],
        );
        let g = &log["phases"][0];
        assert_eq!(g["results"][0]["best"], "marginal");
        assert_eq!(g["results"][0]["date"], "2026-11-28T11:00:00");
        assert_eq!(g["results"][0]["attempts"], 3);
        assert_eq!((g["passed"].as_i64(), g["lessons"].as_i64()), (Some(2), Some(5)));
        assert_eq!(g["next"], "ground.engine", "everything is open: the first lesson not passed");
        assert_eq!(log["next"], "ground.engine");
        assert_eq!(log["phases"][1]["next"], "pattern.first_flight");
        assert_eq!(c.logbook("f16i", &[])["next"], "ground.cockpit");
    }

    #[test]
    fn a_check_ride_from_the_second_gets_one_taught_emergency() {
        let c = course();
        assert!(c.check_ride_emergency("f16i", "ground.check", 1).is_none(), "check ride 1 has none");
        assert!(c.check_ride_emergency("f16i", "pattern.overhead", 1).is_none(), "not a check ride");
        let mut seen = vec![];
        for seed in 0..200 {
            let (id, at, t) = c.check_ride_emergency("f16i", "pattern.check", seed).unwrap();
            assert!(
                ["engine_fire_start", "engine_fire_roll", "engine_fire", "flameout"].contains(&id.as_str()),
                "{id}: taught by phase 2"
            );
            let e = &c.emergencies.iter().find(|e| e.0 == id).unwrap().1;
            assert!(at == e.at && t >= e.window_s[0] && t <= e.window_s[1]);
            if !seen.contains(&id) {
                seen.push(id);
            }
        }
        assert_eq!(seen.len(), 4, "every taught one can come");
        assert_eq!(
            c.check_ride_emergency("f16i", "threats.check", 7),
            c.check_ride_emergency("f16i", "threats.check", 7)
        );
        let adir: Vec<String> =
            (0..200).filter_map(|s| c.check_ride_emergency("f35i", "threats.check", s)).map(|e| e.0).collect();
        assert!(adir.iter().any(|e| e == "gear_fault") && !adir.iter().any(|e| e == "hydraulic"), "the F-35I's own");
        // Before the lift-off: the fault holds the gear where it is, and up there is no landing.
        assert_eq!(c.emergency("gear_fault").unwrap().at, "roll");
        assert!(!adir.iter().any(|e| e == "epu") && adir.iter().any(|e| e == "flight_controls"), "no EPU in the F-35I");
        let later: Vec<String> =
            (0..200).filter_map(|s| c.check_ride_emergency("f16i", "threats.check", s)).map(|e| e.0).collect();
        assert!(later.iter().any(|e| e == "hydraulic"), "phase 3's are taught by then");
        // A hung store comes where bombs are dropped.
        let hangs =
            |key: &str| (0..400).filter_map(|s| c.check_ride_emergency("f15i", key, s)).any(|e| e.0 == "hung_store");
        assert!(hangs("ground_attack.check") && !hangs("air_to_air.check") && !hangs("navigation.check"));
    }
}
