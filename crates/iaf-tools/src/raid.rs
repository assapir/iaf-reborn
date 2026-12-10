//! A raid mission's data and debrief (the prologue, The Great Drone Night: modern-iaf/docs/campaign-plan.md §13,
//! docs/ai.md §28; the flow itself is `iaf_ai::raid`). [`compile`] turns a readable mission's `raid` block
//! (modern-iaf/docs/data-formats.md §5.4: places as lat / lon) into the compiled mission's `sim.raid` (world metres,
//! UTM 36N); [`plan`] reads that into the flow's [`Plan`]; [`record`] is the debrief's record from the flow's tally,
//! in the shape the debrief screen draws (training.md §4: `pass`, `checks`, `reasons`, `strings`, `combat`).

use crate::sim::place;
use anyhow::{Context, Result, bail, ensure};
use iaf_ai::raid::{Fate, Kind, Plan, Tally, Wave, Zone};
use iaf_flight::Vec3;
use serde_json::{Value, json};

/// The zones' systems and their call's particle.
const ZONE_WORDS: [(&str, &str); 2] = [("arrow", "AWX_IN_ARROW_ZONE"), ("davids_sling", "AWX_IN_SLING_ZONE")];
/// The leaker call's target particle by the wave's `target`.
const TARGET_WORDS: [(&str, &str); 3] =
    [("nevatim", "AWX_FOR_NEVATIM"), ("ramon", "AWX_FOR_RAMON"), ("ramat_david", "AWX_FOR_RAMAT_DAVID")];
/// The scramble call's patrol particle by the raid's `scramble` (absent: a cold start, no scramble call).
const SCRAMBLE_WORDS: [(&str, &str); 1] = [("dead_sea", "AWX_PATROL_DEAD_SEA")];
/// The words a wave's calls may use after the bearing and range: the height and speed, then what it is.
const HEIGHT_WORDS: [&str; 3] = ["AWX_LOW", "AWX_LOW_FAST", "AWX_VERY_LOW_FAST"];
const WHAT_WORDS: [&str; 3] = ["AWX_DRONES", "AWX_JET_DRONES", "AWX_CRUISE"];
/// The layers that bring a threat down (site.rs kinds).
const LAYERS: [&str; 4] = ["arrow3", "arrow2", "davids_sling", "iron_dome"];

fn num(v: &Value, k: &str, what: &str) -> Result<f64> {
    v[k].as_f64().with_context(|| format!("{what}: \"{k}\" must be a number"))
}

fn word(v: &Value, k: &str, what: &str) -> Result<String> {
    Ok(v[k].as_str().with_context(|| format!("{what}: \"{k}\" must be a string"))?.to_string())
}

/// `[lat, lon]` pairs as world points `[x, y]` (rounded to the metre).
fn points(v: &Value, what: &str) -> Result<Vec<Value>> {
    let a = v.as_array().with_context(|| format!("{what}: a list of [lat, lon]"))?;
    a.iter()
        .map(|p| match (p[0].as_f64(), p[1].as_f64()) {
            (Some(lat), Some(lon)) => Ok(json!(place(&json!({"lat": lat, "lon": lon}), what)?.map(f64::round))),
            _ => bail!("{what}: a point must be [lat, lon]"),
        })
        .collect()
}

fn xy(v: &Value, what: &str) -> Result<Value> {
    Ok(json!(place(v, what)?.map(f64::round)))
}

/// The readable `raid` block of mission `name` compiled (world metres; checked: every word known, every wave sound).
pub fn compile(r: &Value, name: &str) -> Result<Value> {
    let what = format!("{name}: raid");
    let border = points(&r["border"], &format!("{what}.border"))?;
    ensure!(border.len() >= 2, "{what}.border: at least two points, north to south");
    let mut waves = vec![];
    for (i, w) in r["waves"].as_array().with_context(|| format!("{what}: \"waves\" must be a list"))?.iter().enumerate()
    {
        let wn = format!("{what}.waves[{i}]");
        let unit = word(w, "unit", &wn)?;
        let kind = Kind::of(&unit);
        ensure!(
            kind == Kind::Ballistic || iaf_ai::drone::Spec::named(&unit).is_some(),
            "{wn}: unit {unit} is no drone, cruise or ballistic missile"
        );
        let allies = w["allies"].as_bool().unwrap_or(false);
        let mut c = json!({"id": word(w, "id", &wn)?, "at_s": num(w, "at_s", &wn)?, "unit": unit,
            "interval_s": num(w, "interval_s", &wn)?, "south": w["south"].as_bool().unwrap_or(false)});
        if allies && kind == Kind::Ballistic {
            // Out of sight (the US Navy's SM-3s, a US Patriot): all by numbers, nothing flies (iaf_ai raid).
            let count = w["count"].as_u64().filter(|n| (1..100).contains(n));
            c["allies"] = json!(true);
            c["count"] = json!(count.with_context(|| format!("{wn}: count 1 to 99"))?);
            c["live"] = json!(0);
            c["aims"] = json!([]);
            waves.push(c);
            continue;
        }
        if allies {
            // The allies' and other flights' share: no layer, no calls; brought down along the route (iaf_ai raid).
            let route = points(&w["route"], &format!("{wn}.route"))?;
            ensure!(route.len() >= 2, "{wn}: a route of at least two points");
            let count = w["count"].as_u64().filter(|n| (1..100).contains(n));
            let count = count.with_context(|| format!("{wn}: count 1 to 99"))?;
            let live = w["live"].as_u64().filter(|n| *n <= count);
            let down_m = num(w, "down_m", &wn)?;
            // Brought down east of the border: the point down_m along the route is outside Israel.
            let at = along(&pts(&json!(route)), down_m);
            let edge = Plan { border: border.iter().map(pt).collect(), ..Plan::default() };
            ensure!(
                down_m > 0.0 && at.is_some_and(|p| !edge.inside(p)),
                "{wn}: down_m within the route, east of the border"
            );
            c["allies"] = json!(true);
            c["count"] = json!(count);
            c["live"] = json!(live.with_context(|| format!("{wn}: live 0 to its count"))?);
            c["down_m"] = json!(down_m);
            c["route"] = json!(route);
            waves.push(c);
            continue;
        }
        let layer = word(w, "layer", &wn)?;
        ensure!(LAYERS.contains(&layer.as_str()), "{wn}: layer {layer}: one of {LAYERS:?}");
        let target = word(w, "target", &wn)?;
        ensure!(TARGET_WORDS.iter().any(|t| t.0 == target), "{wn}: target {target}: nevatim, ramon or ramat_david");
        c["layer"] = json!(layer);
        c["target"] = json!(target);
        if kind == Kind::Ballistic {
            let aims = points(&w["aims"], &format!("{wn}.aims"))?;
            ensure!(!aims.is_empty() && aims.len() < 100, "{wn}: 1 to 99 aims");
            // Its count: the aims fly, the rest are its layer's by numbers (iaf_ai raid `Wave::count`).
            let count = w["count"].as_u64().unwrap_or(aims.len() as u64);
            ensure!((aims.len() as u64..100).contains(&count), "{wn}: count from its aims to 99");
            c["count"] = json!(count);
            c["aims"] = json!(aims);
            c["from_deg"] = json!(num(w, "from_deg", &wn)?);
            c["show_s"] = json!(num(w, "show_s", &wn)?);
        } else {
            let route = points(&w["route"], &format!("{wn}.route"))?;
            ensure!(route.len() >= 2, "{wn}: a route of at least two points, the last its aim");
            let count = w["count"].as_u64().filter(|n| (1..100).contains(n));
            let count = count.with_context(|| format!("{wn}: count 1 to 99"))?;
            c["count"] = json!(count);
            c["live"] = json!(count);
            c["route"] = json!(route);
            let call: Vec<&str> = w["call"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
            ensure!(
                call.len() == 2 && HEIGHT_WORDS.contains(&call[0]) && WHAT_WORDS.contains(&call[1]),
                "{wn}: call: [{HEIGHT_WORDS:?} one, {WHAT_WORDS:?} one]"
            );
            c["call"] = json!(call);
        }
        waves.push(c);
    }
    let scramble = match r["scramble"].as_str() {
        None => "",
        Some(k) => {
            SCRAMBLE_WORDS.iter().find(|w| w.0 == k).with_context(|| format!("{what}: scramble {k}: dead_sea"))?.1
        }
    };
    let mut zones = vec![];
    for (i, z) in r["zones"].as_array().into_iter().flatten().enumerate() {
        let zn = format!("{what}.zones[{i}]");
        let system = word(z, "system", &zn)?;
        ensure!(ZONE_WORDS.iter().any(|w| w.0 == system), "{zn}: system {system}: arrow or davids_sling");
        zones.push(json!({"system": system, "at": xy(z, &zn)?, "r_m": num(z, "r_m", &zn)?,
            "floor_m": num(z, "floor_m", &zn)?, "from_s": num(z, "from_s", &zn)?, "to_s": num(z, "to_s", &zn)?}));
    }
    let mut batteries = vec![];
    for (i, b) in r["batteries"].as_array().into_iter().flatten().enumerate() {
        let bn = format!("{what}.batteries[{i}]");
        let kind = word(b, "kind", &bn)?;
        ensure!(LAYERS.contains(&kind.as_str()), "{bn}: kind {kind}: one of {LAYERS:?}");
        let mut areas = vec![];
        for a in b["defends"].as_array().into_iter().flatten() {
            let [x, y] = place(a, &bn)?;
            areas.push(json!([x.round(), y.round(), num(a, "r_m", &bn)?]));
        }
        ensure!(!areas.is_empty(), "{bn}: \"defends\" at least one area");
        batteries.push(json!({"kind": kind, "at": xy(b, &bn)?, "heading": num(b, "heading", &bn)?, "areas": areas}));
    }
    // A wave's last layer brings its threats down from a battery of that kind (raid.gd "down"): one must stand.
    for w in waves.iter().filter(|w| w["allies"] != true) {
        let layer = w["layer"].as_str().unwrap_or("");
        ensure!(batteries.iter().any(|b| b["kind"] == layer), "{what}: wave {}: no {layer} battery", w["id"]);
    }
    Ok(
        json!({"station": xy(&r["station"], &format!("{what}.station"))?, "home": xy(&r["home"], &format!("{what}.home"))?,
        "scramble": scramble, "border": border, "waves": waves, "zones": zones, "batteries": batteries,
        "ballistic_call_s": num(r, "ballistic_call_s", &what)?, "last_layer_m": num(r, "last_layer_m", &what)?,
        "last_layer_alt_m": num(r, "last_layer_alt_m", &what)?}),
    )
}

/// The point `d` m (flat) along `route`, None past its end.
fn along(route: &[Vec3], mut d: f64) -> Option<Vec3> {
    for w in route.windows(2) {
        let len = ((w[1].x - w[0].x).powi(2) + (w[1].y - w[0].y).powi(2)).sqrt();
        if d <= len {
            let f = if len > 0.0 { d / len } else { 0.0 };
            return Some(Vec3::new(w[0].x + (w[1].x - w[0].x) * f, w[0].y + (w[1].y - w[0].y) * f, 0.0));
        }
        d -= len;
    }
    None
}

fn pt(v: &Value) -> Vec3 {
    Vec3::new(v[0].as_f64().unwrap_or(0.0), v[1].as_f64().unwrap_or(0.0), v[2].as_f64().unwrap_or(0.0))
}

fn pts(v: &Value) -> Vec<Vec3> {
    v.as_array().into_iter().flatten().map(pt).collect()
}

fn s(v: &Value) -> String {
    v.as_str().unwrap_or("").to_string()
}

/// The flow's plan from a compiled `sim.raid` (as [`compile`] wrote it).
pub fn plan(c: &Value) -> Plan {
    let waves = c["waves"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|w| Wave {
            id: s(&w["id"]),
            at_s: w["at_s"].as_f64().unwrap_or(0.0),
            unit: s(&w["unit"]),
            count: whole(&w["count"]),
            interval_s: w["interval_s"].as_f64().unwrap_or(0.0),
            route: pts(&w["route"]),
            aims: pts(&w["aims"]),
            from_deg: w["from_deg"].as_f64().unwrap_or(90.0),
            show_s: w["show_s"].as_f64().unwrap_or(0.0),
            words: [s(&w["call"][0]), s(&w["call"][1])],
            target_word: TARGET_WORDS.iter().find(|t| t.0 == w["target"]).map_or("", |t| t.1).to_string(),
            south: w["south"].as_bool().unwrap_or(false),
            layer: s(&w["layer"]),
            allies: w["allies"].as_bool().unwrap_or(false),
            live: whole(&w["live"]),
            down_m: w["down_m"].as_f64().unwrap_or(0.0),
        })
        .collect();
    let zones = c["zones"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|z| Zone {
            system: s(&z["system"]),
            word: ZONE_WORDS.iter().find(|w| w.0 == z["system"]).map_or("", |w| w.1).to_string(),
            centre: pt(&z["at"]),
            radius: z["r_m"].as_f64().unwrap_or(0.0),
            floor: z["floor_m"].as_f64().unwrap_or(0.0),
            from_s: z["from_s"].as_f64().unwrap_or(0.0),
            to_s: z["to_s"].as_f64().unwrap_or(0.0),
        })
        .collect();
    Plan {
        station: pt(&c["station"]),
        home: pt(&c["home"]),
        scramble: s(&c["scramble"]),
        waves,
        border: pts(&c["border"]),
        zones,
        ballistic_call_s: c["ballistic_call_s"].as_f64().unwrap_or(f64::INFINITY),
        last_layer_m: c["last_layer_m"].as_f64().unwrap_or(5_000.0),
        last_layer_alt_m: c["last_layer_alt_m"].as_f64().unwrap_or(3_000.0),
    }
}

/// A count read from the compiled raid. Godot hands the plan back with every number a float (`JSON.stringify` writes
/// 20 as 20.0), so a whole number is read from either form.
fn whole(v: &Value) -> u32 {
    v.as_f64().unwrap_or(0.0).max(0.0) as u32
}

fn label(en: &str, he: &str) -> Value {
    json!({"en": en, "he": he})
}

/// A drone's or a cruise missile's name in the debrief, in both languages.
fn type_name(unit: &str, kind: Kind) -> (String, String) {
    match (kind, unit) {
        (Kind::Cruise, _) => ("Cruise missiles".into(), "טילי שיוט".into()),
        (_, "SHAHED-136") => ("Shahed-136".into(), "שאהד-136".into()),
        (_, "SHAHED-238") => ("Shahed-238".into(), "שאהד-238".into()),
        (_, u) => (u.into(), u.into()),
    }
}

/// A jet of the flight this near the ground at the end, not lost, has landed (m; inferred: a jet on its wheels, with
/// the terrain's error).
pub const LANDED_M: f64 = 10.0;

/// The flight's jets on the ground at the end, of `jets` (each `{"lost": bool, "agl_m": its height above the
/// ground}`; no height: not over loaded ground).
pub fn landed(jets: &[Value]) -> u32 {
    let down = |j: &&Value| j["lost"] == false && j["agl_m"].as_f64().is_some_and(|h| h < LANDED_M);
    jets.iter().filter(down).count() as u32
}

/// The debrief record of a raid (the flow's `tally`; `combat` the recording's combat record, combat_log.rs; `landed`
/// of the flight's `flight` jets on the ground at the end). The goal: no drone or cruise missile through the sector.
pub fn record(t: &Tally, combat: Value, landed: u32, flight: u32) -> Value {
    let mut checks = vec![];
    let passed = t.passed();
    let mark = |ok: bool, bad: &str| if ok { "ok".to_string() } else { bad.to_string() };
    checks.push(json!({"mark": mark(passed == 0, "fail"),
        "label": label("Drones and cruise missiles through your sector", "כטב\"מים וטילי שיוט שעברו את הגזרה"),
        "target": {"value": 0}, "flown": {"value": passed}}));
    // The kills by type and by whom: you, the flight, the air defence (the layers and the last layer).
    let mut types: Vec<(String, String)> = vec![];
    for th in t.threats.iter().filter(|th| th.kind != Kind::Ballistic && !th.allies) {
        let n = type_name(&th.unit, th.kind);
        if !types.contains(&n) {
            types.push(n);
        }
    }
    for (en, he) in types {
        let of: Vec<_> = t
            .threats
            .iter()
            .filter(|th| !th.allies && th.kind != Kind::Ballistic && type_name(&th.unit, th.kind).0 == en)
            .collect();
        let by = |who: &str| of.iter().filter(|th| th.fate == Fate::Down(who.into())).count();
        let ad = of.iter().filter(|th| matches!(&th.fate, Fate::Down(b) if b != "you" && b != "flight")).count();
        checks.push(json!({"mark": "",
            "label": label(&format!("{en} down: you / the flight / air defence"), &format!("{he} שהופלו: המטוס שלך / המבנה / ההגנה האווירית")),
            "target": {"value": of.len()}, "flown": {"text": format!("{} / {} / {}", by("you"), by("flight"), ad)}}));
    }
    // The allies' and the other flights' share of the night (campaign-plan.md §13.2).
    let allies = |k: Kind| t.threats.iter().filter(|th| th.allies && th.kind == k).count();
    let (drones, cruise, ballistic) = (allies(Kind::Drone), allies(Kind::Cruise), allies(Kind::Ballistic));
    if drones + cruise + ballistic > 0 {
        checks.push(
            json!({"mark": "", "label": label("Allies and other flights: drones / cruise / ballistic missiles down",
            "בעלות הברית ומבנים אחרים: כטב\"מים / טילי שיוט / טילים בליסטיים שהופלו"), "target": {},
            "flown": {"text": format!("{drones} / {cruise} / {ballistic}")}}),
        );
    }
    // The ballistic missiles by layer, the interceptors launched, the home base.
    let ballistic: Vec<_> = t.threats.iter().filter(|th| th.kind == Kind::Ballistic && !th.allies).collect();
    if !ballistic.is_empty() {
        let by = |l: &str| {
            ballistic.iter().filter(|th| matches!(&th.fate, Fate::Down(b) | Fate::Numbers(b) if b == l)).count()
        };
        checks.push(json!({"mark": "",
            "label": label("Ballistic missiles: Arrow 3 / Arrow 2 / David's Sling", "טילים בליסטיים: חץ 3 / חץ 2 / קלע דוד"),
            "target": {"value": ballistic.len()},
            "flown": {"text": format!("{} / {} / {}", by("arrow3"), by("arrow2"), by("davids_sling"))}}));
        checks.push(json!({"mark": "", "label": label("Interceptors launched", "מיירטים ששוגרו"), "target": {},
            "flown": {"value": t.interceptors}}));
        checks.push(json!({"mark": mark(t.home_hits == 0, "fail"), "label": label("Hits on Nevatim", "פגיעות בנבטים"),
            "target": {"value": 0}, "flown": {"value": t.home_hits}}));
    }
    checks.push(json!({"mark": mark(landed >= flight, "warn"), "label": label("The flight landed", "המבנה נחת"),
        "target": {"value": flight}, "flown": {"value": landed}}));
    let zone = t.zone_s.round();
    checks.push(
        json!({"mark": mark(zone < 1.0, "warn"), "label": label("Time in an interception zone", "זמן באזור יירוט"),
        "target": {"value": 0, "unit": "s", "max": true}, "flown": {"value": zone, "unit": "s"}}),
    );
    // The weapons spent per kill (campaign-plan.md §13.2: an AIM-120 on a drone is allowed, but noted).
    let fired = combat["weapons"]["AIM-120"]["fired"].as_u64().unwrap_or(0);
    if fired > 0 {
        let kills = t.threats.iter().filter(|th| th.fate == Fate::Down("you".into())).count();
        checks
            .push(json!({"mark": "", "label": label("AIM-120 fired / your kills", "טילי AIM-120 ששוגרו / ההפלות שלך"),
            "target": {}, "flown": {"text": format!("{fired} / {kills}")}}));
    }
    let mut reasons = vec![];
    let mut en = serde_json::Map::new();
    let mut he = serde_json::Map::new();
    if passed > 0 {
        reasons.push("passed");
        en.insert(
            "passed".into(),
            json!(format!("{passed} passed your sector; the air defence brought them down over Israel.")),
        );
        he.insert("passed".into(), json!(format!("{passed} עברו את הגזרה; ההגנה האווירית יירטה אותם מעל ישראל.")));
    }
    if t.lost {
        reasons.push("lost");
        en.insert("lost".into(), json!("Your jet was lost. The campaign goes on; the sortie is in your logbook."));
        he.insert("lost".into(), json!("המטוס שלך אבד. המערכה נמשכת; הגיחה נרשמה ביומן הטיסות."));
    }
    reasons.push("history");
    en.insert("history".into(), json!("On the real night, Israel and its allies stopped about 99% of more than 300 drones and missiles. Four or five ballistic missiles hit Nevatim; the base kept working."));
    he.insert("history".into(), json!("בלילה האמיתי יירטו ישראל ובעלות בריתה כ-99% מיותר מ-300 כטב\"מים וטילים. ארבעה או חמישה טילים בליסטיים פגעו בנבטים; הבסיס המשיך לפעול."));
    json!({"pass": passed == 0, "kind": "raid", "checks": checks, "reasons": reasons, "strings": {"en": en, "he": he},
        "combat": combat, "passed": passed, "lost": t.lost})
}

#[cfg(test)]
mod tests {
    use super::*;
    use iaf_ai::raid::{Action, Facts, Raid, Seen};

    fn readable() -> Value {
        json!({
            "station": {"lat": 31.5, "lon": 36.2}, "home": {"lat": 31.2083, "lon": 35.0123},
            "border": [[32.0, 35.55], [30.0, 35.08]],
            "ballistic_call_s": 60, "last_layer_m": 5000, "last_layer_alt_m": 3000,
            "batteries": [{"kind": "iron_dome", "lat": 31.21, "lon": 35.02, "heading": 90,
                "defends": [{"lat": 31.2083, "lon": 35.0123, "r_m": 10000}]},
                {"kind": "arrow3", "lat": 31.92, "lon": 34.7, "heading": 110,
                "defends": [{"lat": 31.2083, "lon": 35.0123, "r_m": 15000}]}],
            "zones": [{"system": "arrow", "lat": 31.2083, "lon": 35.0123, "r_m": 30000, "floor_m": 0, "from_s": 0, "to_s": 600}],
            "waves": [
                {"id": "1a", "at_s": 0, "unit": "SHAHED-136", "count": 2, "interval_s": 10,
                 "route": [[31.55, 36.5], [31.2083, 35.0123]], "call": ["AWX_LOW", "AWX_DRONES"], "target": "nevatim", "layer": "iron_dome"},
                {"id": "3a", "at_s": 90, "unit": "EMAD", "aims": [[31.2083, 35.0123]], "interval_s": 10, "from_deg": 80,
                 "show_s": 240, "target": "nevatim", "layer": "arrow3"}
            ]
        })
    }

    #[test]
    fn a_wave_needs_a_battery_of_its_layer() {
        let mut r = readable();
        r["batteries"].as_array_mut().unwrap().retain(|b| b["kind"] != "arrow3");
        assert!(compile(&r, "t").unwrap_err().to_string().contains("no arrow3 battery"));
    }

    #[test]
    fn an_allies_wave_is_brought_down_east_of_the_border() {
        let mut r = readable();
        let a = json!({"id": "A1", "at_s": 0, "unit": "SHAHED-136", "count": 40, "live": 6, "interval_s": 30,
            "allies": true, "down_m": 50000, "route": [[31.7, 36.8], [31.2083, 35.0123]]});
        r["waves"].as_array_mut().unwrap().push(a);
        let p = plan(&compile(&r, "t").unwrap());
        let w = &p.waves[2];
        assert!(w.allies && w.count == 40 && w.live == 6 && w.down_m == 50000.0, "{w:?}");
        assert_eq!(p.waves[0].live, 2, "a sector wave flies its count");
        // As Godot hands it back (raid.gd: JSON.stringify writes every number as a float).
        let mut c = compile(&r, "t").unwrap();
        c["waves"][2]["count"] = json!(40.0);
        c["waves"][2]["live"] = json!(6.0);
        let w = &plan(&c).waves[2];
        assert!(w.count == 40 && w.live == 6, "{w:?}");
        // The allies' ballistic share: a count, nothing flies.
        let mut b = r.clone();
        b["waves"].as_array_mut().unwrap().push(json!({"id": "A5", "at_s": 0, "unit": "EMAD", "count": 7,
            "interval_s": 6, "allies": true}));
        let p = plan(&compile(&b, "t").unwrap());
        assert!(p.waves[3].allies && p.waves[3].count == 7 && p.waves[3].aims.is_empty(), "{:?}", p.waves[3]);
        // 150 km along the route is west of the border.
        r["waves"][2]["down_m"] = json!(150000);
        assert!(compile(&r, "t").unwrap_err().to_string().contains("east of the border"));
    }

    /// Every number a float, as Godot's JSON gives it back (raid.gd hands the compiled raid to IafRaid through
    /// `JSON.stringify`, which writes 20 as 20.0).
    fn as_godot(v: &Value) -> Value {
        match v {
            Value::Number(n) => json!(n.as_f64().unwrap()),
            Value::Array(a) => Value::Array(a.iter().map(as_godot).collect()),
            Value::Object(o) => Value::Object(o.iter().map(|(k, v)| (k.clone(), as_godot(v))).collect()),
            v => v.clone(),
        }
    }

    #[test]
    fn the_prologue_reads_back_as_the_game_hands_it() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/missions/great_drone_night.json");
        let m: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
        let c = compile(&m["raid"], "great_drone_night").unwrap();
        let (ours, game) = (plan(&c), plan(&as_godot(&c)));
        assert_eq!(ours.waves.len(), game.waves.len());
        for (a, b) in ours.waves.iter().zip(&game.waves) {
            assert!(a.count == b.count && a.live == b.live && a.aims.len() == b.aims.len(), "{a:?} / {b:?}");
            assert!(b.count > 0, "wave {}: no threats", b.id);
        }
        assert!(game.waves.iter().any(|w| w.allies && w.live > 0), "the allies' live threats");
    }

    #[test]
    fn a_raid_compiles_to_world_metres_and_reads_back() {
        let c = compile(&readable(), "t").unwrap();
        let p = plan(&c);
        assert_eq!(p.waves.len(), 2);
        assert_eq!(p.waves[0].words, ["AWX_LOW".to_string(), "AWX_DRONES".into()]);
        assert_eq!(p.waves[1].aims.len(), 1);
        assert_eq!(p.zones[0].word, "AWX_IN_ARROW_ZONE");
        // The station east of the border, Nevatim west of it.
        assert!(!p.inside(p.station) && p.inside(p.home));
        let mut bad = readable();
        bad["waves"][0]["call"] = json!(["AWX_HIGH", "AWX_DRONES"]);
        assert!(compile(&bad, "t").is_err());
        let mut bad = readable();
        bad["waves"][0]["unit"] = json!("MIG-29");
        assert!(compile(&bad, "t").is_err());
    }

    #[test]
    fn the_debrief_counts_the_fates() {
        let p = plan(&compile(&readable(), "t").unwrap());
        let (home, station) = (p.home, p.station);
        let mut r = Raid::new(p, "Alpha_r");
        let f = |now: f64, player: Vec3, on_ground: bool, threats: Vec<(u32, Seen)>| Facts {
            now,
            player,
            on_ground,
            stopped: on_ground,
            threats,
            interceptors: 2,
            ..Facts::default()
        };
        r.step(&f(0.0, home, true, vec![]));
        r.step(&f(10.0, station, false, vec![(0, Seen::Down("you".into())), (1, Seen::Down("flight".into()))]));
        r.step(&f(100.0, station, false, vec![(100, Seen::Down("arrow3".into()))]));
        r.step(&f(200.0, home, true, vec![]));
        assert!(r.step(&f(206.0, home, true, vec![])).contains(&Action::End));
        let combat = json!({"weapons": {"AIM-120": {"fired": 2, "hits": 1}}});
        let jets = [
            json!({"lost": false, "agl_m": 1.5}),
            json!({"lost": true, "agl_m": 0.0}),
            json!({"lost": false, "agl_m": 900.0}),
            json!({"lost": false}),
        ];
        assert_eq!(landed(&jets), 1);
        let d = record(&r.tally, combat, 4, 4);
        assert_eq!(d["pass"], true);
        let checks = d["checks"].as_array().unwrap();
        assert_eq!(checks[0]["flown"]["value"], 0);
        assert_eq!(checks[1]["flown"]["text"], "1 / 1 / 0");
        assert_eq!(checks[2]["flown"]["text"], "1 / 0 / 0");
        assert!(checks.iter().any(|c| c["flown"]["text"] == "2 / 1"), "{checks:?}");
        assert_eq!(d["reasons"], json!(["history"]));
    }
}
