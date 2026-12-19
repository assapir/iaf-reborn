//! The pilot's notebook in the flight (modern-iaf/docs/training.md §11): its sections' pages as BBCode blocks, the
//! page cutting and turning, the runway row and the current item's hint. `modern-iaf/flight/kneeboard.gd` gathers
//! the flight's state and draws; `notebook.gd` measures each block's height and shows the pages.

use serde_json::{Value, json};
use std::path::Path;

/// A heading block's start: kept with the block after it.
pub const HEADING: &str = "[font_size=16]";
/// The small lines' text size (px).
const SMALL_PX: i64 = 12;

fn s<'a>(v: &'a Value, key: &str) -> &'a str {
    v[key].as_str().unwrap_or("")
}

/// GDScript's `str(v)` of a JSON value: a text as it is, a whole float with ".0", null "<null>".
fn str_of(v: &Value) -> String {
    match v {
        Value::String(t) => t.clone(),
        Value::Null => "<null>".into(),
        Value::Number(n) if n.is_f64() => {
            let f = n.as_f64().unwrap_or(0.0);
            if f.fract() == 0.0 && f.abs() < 1e15 { format!("{f:.1}") } else { f.to_string() }
        }
        other => other.to_string(),
    }
}

/// Section `s` cut into pages: [first block, end block] each. `heights` each block's height at the body's width,
/// `heads` whether it starts with HEADING; a page of headings alone keeps the block they head, and a heading at a
/// page's foot moves to the next page with its first block (notebook.gd `_paginate`).
pub fn paginate(heights: &[f64], heads: &[bool], body_h: f64, sep: f64) -> Vec<[usize; 2]> {
    let mut pages = vec![];
    let (mut first, mut y) = (0usize, 0.0f64);
    for i in 0..heights.len() {
        let h = heights[i] + sep;
        let only_heads = (first..i).all(|k| heads[k]);
        if i > first && y + h > body_h && !only_heads {
            let mut cut = i;
            while cut - 1 > first && heads[cut - 1] {
                cut -= 1;
            }
            pages.push([first, cut]);
            y = 0.0;
            for hk in &heights[cut..i] {
                y += hk + sep;
            }
            first = cut;
        }
        y += h;
    }
    pages.push([first, heights.len()]);
    pages
}

/// The page turned by `way` (1 next, −1 previous) from section `tab`'s page `page`, `counts` each section's pages:
/// past a section's end the next section's first page (its last going back); None past the notebook's ends.
pub fn turn(counts: &[usize], tab: usize, page: i64, way: i64) -> Option<(usize, usize)> {
    let p = page + way;
    let n = *counts.get(tab)? as i64;
    if p >= n {
        if tab + 1 >= counts.len() {
            return None;
        }
        return Some((tab + 1, 0));
    }
    if p < 0 {
        if tab == 0 {
            return None;
        }
        return Some((tab - 1, counts[tab - 1].saturating_sub(1)));
    }
    Some((tab, p as usize))
}

/// The page of `pages` holding block `block` (the last that does), 0 when none.
pub fn page_of(pages: &[[usize; 2]], block: usize) -> usize {
    pages.iter().rposition(|p| block >= p[0] && block < p[1]).unwrap_or(0)
}

/// A text with its "[" escaped for BBCode.
pub fn esc(t: &str) -> String {
    t.replace('[', "[lb]")
}

/// A Latin run (a callsign, a figure) kept whole and left to right in a Hebrew line.
pub fn ltr(t: &str, he: bool) -> String {
    if he { format!("\u{2066}{t}\u{2069}") } else { t.to_string() }
}

/// A take-off step's text: escaped, its {runway} and {tolerance} filled.
pub fn fill(t: &str, runway: &str, tol: &str, he: bool) -> String {
    esc(t).replace("{runway}", &ltr(runway, he)).replace("{tolerance}", tol)
}

/// "N31°14.56′ E034°38.48′".
pub fn latlon(lat: f64, lon: f64) -> String {
    let f = |v: f64, pos: &str, neg: &str, w: usize| {
        let a = v.abs();
        let deg = a as i64;
        format!("{}{:0w$}°{:05.2}′", if v >= 0.0 { pos } else { neg }, deg, (a - deg as f64) * 60.0, w = w)
    };
    format!("{} {}", f(lat, "N", "S", 2), f(lon, "E", "W", 3))
}

/// A whole figure with thousands' commas ("2,700"; look.gd `group` of a whole number).
pub fn group(v: i64) -> String {
    let t = v.unsigned_abs().to_string();
    let mut out = String::new();
    for (i, c) in t.chars().enumerate() {
        if i > 0 && (t.len() - i).is_multiple_of(3) {
            out.push(',');
        }
        out.push(c);
    }
    if v < 0 { format!("-{out}") } else { out }
}

/// A checklist item's block: its mark (✓ done, ▶ current, ○ read and acknowledge, else its number), its line in
/// bold and the lines under it small; the current item on a yellow band, a fault in red under it.
pub fn step(i: i64, text: &str, lines: &[String], state: &str, fault: &str, he: bool) -> String {
    let mut mark = (i + 1).to_string();
    let mut ink = "#1b1b1b";
    match state {
        "done" => {
            mark = "[color=#1e7a32]✓[/color]".into();
            ink = "#6b675e";
        }
        "cur" => mark = if he { "◀" } else { "▶" }.into(),
        "ack" => {
            mark = "○".into();
            ink = "#4a4740";
        }
        _ => {}
    }
    let mut under = String::new();
    for x in lines {
        under += &format!("\n[font_size={SMALL_PX}][color=#444444]{x}[/color][/font_size]");
    }
    if !fault.is_empty() {
        under += &format!("\n[font_size=13][color=#b3261e][b]{}[/b][/color][/font_size]", esc(fault));
    }
    let bg = if state == "cur" { " bg=#ffe27a" } else { "" };
    format!(
        "[table=2][cell padding=4,5,6,5{bg}][b]{mark}[/b][/cell][cell expand=9 padding=0,5,4,5{bg}][color={ink}][b]{}[/b]{under}[/color][/cell][/table]",
        esc(text)
    )
}

/// A table block: `rows` of `cols` cells (BBCode), the first column bold.
pub fn table(rows: &[Vec<String>], cols: usize) -> String {
    let mut t = format!("[table={cols}]");
    for r in rows {
        for c in 0..cols {
            let v = r.get(c).map_or("", |x| x.as_str());
            let expand = if c == cols - 1 { " expand=1" } else { "" };
            let v = if c == 0 { format!("[b]{v}[/b]") } else { v.to_string() };
            t += &format!("[cell padding=2,4,8,4{expand}][font_size=13]{v}[/font_size][/cell]");
        }
    }
    t + "[/table]"
}

/// The runway end `designator` of base `base` from the airbase files in `dir` (the first, by file name, whose English
/// name starts with `base`): {text: "25R · 247° · 2,700 m · 2,080 ft", icao}; the heading is `heading`
/// (the briefing's, from the runway's ends), −1 for the data's. Null without the base; text "" without the end.
pub fn runway(dir: &Path, base: &str, designator: &str, heading: f64, he: bool) -> Value {
    if base.is_empty() {
        return Value::Null;
    }
    let mut names: Vec<_> = std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
    names.sort();
    for p in names {
        let Some(b) = std::fs::read_to_string(&p).ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()) else {
            continue;
        };
        if !s(&b["name"], "en").starts_with(base) {
            continue;
        }
        let icao = s(&b, "icao");
        for r in b["runways"].as_array().into_iter().flatten() {
            for e in r["ends"].as_array().into_iter().flatten() {
                if s(e, "designator") == designator {
                    let length = r.get("length_published_m").unwrap_or(&r["length_m"]).as_f64().unwrap_or(0.0) as i64;
                    let heading = if heading >= 0.0 { heading } else { e["heading"].as_f64().unwrap_or(0.0) };
                    let elev = (e["elevation_m"].as_f64().unwrap_or(0.0) / 0.3048).round() as i64;
                    let t = format!(
                        "{designator} · {:03}° · {} m · {} ft",
                        heading.round() as i64,
                        group(length),
                        group(elev)
                    );
                    return json!({"text": ltr(&t, he), "icao": icao});
                }
            }
        }
        return json!({"text": "", "icao": icao});
    }
    Value::Null
}

/// What the current item still misses: a string key of the screen's and its argument (Null none); "" when nothing.
/// `f`: {id (the item's), plane, main_power (the switch's position), starter (its step done), rpm (0..1), lightoff
/// (the RPM of the throttle's idle step, 0..1), throttle,
/// throttle_off, avionics_off (the AVIONIC POWER switches still off, upper case), avionics_all (their count),
/// ins_knob, ins_status [t, align_s, aligned], ins_norm, ins_nav, avionics (the self test passed)}.
pub fn hint(f: &Value) -> (String, Value) {
    let none = (String::new(), Value::Null);
    let num = |k: &str| f[k].as_f64().unwrap_or(0.0);
    let f35 = s(f, "plane") == "f35i";
    let starter = f["starter"] == true;
    // The RPM the throttle goes to idle at (0..1): the jet's (`lightoff`, the F-15I's 18 %), the F-16s' 20 % without.
    let lightoff = f["lightoff"].as_f64().unwrap_or(0.2);
    match s(f, "id") {
        "main_power" if num("main_power") as i64 == 1 && !f35 => ("nb_hint_batt".into(), Value::Null),
        "engine" if !f35 && starter && num("rpm") < lightoff => {
            ("nb_hint_rpm".into(), json!([(num("rpm") * 100.0) as i64, (lightoff * 100.0).round() as i64]))
        }
        "engine" if !f35 && starter && num("throttle") > num("throttle_off") => {
            ("nb_hint_throttle_off".into(), Value::Null)
        }
        "avionics" => {
            let off: Vec<&str> =
                f["avionics_off"].as_array().into_iter().flatten().filter_map(|v| v.as_str()).collect();
            if (off.len() as f64) < num("avionics_all") {
                return ("nb_hint_avionics".into(), json!(off.join(", ")));
            }
            none
        }
        "ins" => {
            let knob = num("ins_knob") as i64;
            let st = &f["ins_status"];
            if knob == 0 {
                return ("nb_hint_ins_off".into(), Value::Null);
            }
            if st[2] != true {
                let left = (st[1].as_f64().unwrap_or(0.0) - st[0].as_f64().unwrap_or(0.0)).ceil() as i64;
                let key = if knob == num("ins_norm") as i64 { "nb_hint_ins_norm" } else { "nb_hint_ins_wait" };
                return (key.into(), json!(left));
            }
            if knob != num("ins_nav") as i64 {
                return ("nb_hint_ins_nav".into(), Value::Null);
            }
            none
        }
        "selftest" if f["avionics"] == false => ("nb_hint_selftest".into(), Value::Null),
        _ => none,
    }
}

/// The notebook's sections from the flight's facts `c` (kneeboard.gd `_ctx`): [{id, tab, title, blocks, red?}], a
/// block a BBCode text or {"diagram": id} (the lesson's diagram, drawn by the kneeboard), and the CHECKLIST page's
/// block of the item to do now.
pub fn sections(c: &Value) -> (Vec<Value>, usize) {
    let he = c["he"] == true;
    let l = if he { "he" } else { "en" };
    let st = |k: &str| c["s"].get(k).map_or(k.to_string(), str_of);
    let sec = |id: &str, tab: &str, title: String, blocks: Vec<Value>| json!({"id": id, "tab": st(tab), "title": title, "blocks": blocks});
    let jet = s(c, "jet");
    let base_name = s(c, "base_name");
    let mut secs = vec![];
    // LESSON: its steps with what to wait for, its diagrams with their pins' tables, the items it is graded on.
    let le = &c["lesson"];
    if le.as_object().is_some_and(|m| !m.is_empty()) {
        let rw = ltr(s(c, "runway_in_use"), he);
        let pw0 = c["pattern"][0].as_str().unwrap_or("");
        let pw1 = c["pattern"][1].as_str().unwrap_or("");
        let fill_l = |t: &str| t.replace("{runway}", &rw).replace("{turn}", pw0).replace("{circuit}", pw1);
        let mut blocks = vec![];
        let mut drawn: Vec<String> = vec![];
        for (i, t) in le["lesson_tab"].as_array().into_iter().flatten().enumerate() {
            let wait = if t.get("wait").is_some() { fill_l(&esc(&str_of(&t["wait"][l]))) } else { String::new() };
            let lines = if wait.is_empty() { vec![] } else { vec![format!("[i]{wait}[/i]")] };
            blocks.push(json!(step(i as i64, &fill_l(&str_of(&t[l])), &lines, "", "", he)));
            if let Some(d) = t.get("diagram") {
                let d = str_of(d);
                if !drawn.contains(&d) {
                    drawn.push(d);
                }
            }
        }
        for d in drawn {
            let def = &le["diagrams"][&d];
            if def.as_object().is_none_or(|m| m.is_empty()) {
                continue;
            }
            blocks.push(json!({"diagram": d}));
            let mut rows = vec![];
            for (k, p) in def["points"].as_array().into_iter().flatten().enumerate() {
                let name = str_of(p.get(l).unwrap_or(p.get("en").unwrap_or(&json!(""))));
                let hold = str_of(p["hold"].get(l).unwrap_or(&json!("")));
                rows.push(vec![format!("[b]{} {}[/b]", k + 1, esc(&name)), esc(&hold)]);
            }
            blocks.push(json!(table(&rows, 2)));
        }
        let rows: Vec<Vec<String>> = le["items"]
            .as_array()
            .into_iter()
            .flatten()
            .map(|it| vec![format!("[b]{}[/b]", esc(&str_of(&it["label"][l]))), esc(s(it, "standard_text"))])
            .collect();
        if !rows.is_empty() {
            blocks.push(json!(table(&rows, 2)));
        }
        secs.push(sec("lesson", "nb_lesson", format!("{} {} · {jet}", st("nb_lesson"), str_of(&le["n"])), blocks));
    }
    let runway = s(c, "runway");
    // CHECKLIST: a start-up lesson's tower call, then the jet's card section by section.
    let mut blocks: Vec<Value> = vec![];
    let pending = c["call_pending"] == true;
    let cur = if pending { -1 } else { c["current"].as_i64().unwrap_or(-1) };
    let mut cur_block = 0;
    let mut n = 0i64;
    for call in c["calls"].as_array().into_iter().flatten() {
        let lines = if call.get("wait").is_some() {
            vec![format!("[i]{}[/i]", esc(&str_of(&call["wait"][l])))]
        } else {
            vec![]
        };
        blocks.push(json!(step(n, &str_of(&call[l]), &lines, if pending { "cur" } else { "done" }, "", he)));
        n += 1;
    }
    let card = &c["card"];
    let done = |id: &Value| card["done"].as_array().is_some_and(|d| d.contains(id));
    let mut at_section = -1i64;
    for (i, it) in card["flat"].as_array().into_iter().flatten().enumerate() {
        let si = it["section"].as_f64().unwrap_or(0.0) as i64;
        if si != at_section {
            at_section = si;
            let title = str_of(&card["sections"][si as usize][l]);
            blocks.push(json!(format!("{HEADING}[b]{}[/b][/font_size]", esc(&title))));
        }
        let mut state = if done(&it["id"]) {
            "done"
        } else if i as i64 == cur {
            "cur"
        } else {
            ""
        };
        if it.get("check").is_none() && state != "done" {
            state = "ack";
        }
        let mut lines = vec![];
        if it.get("how").is_some() {
            lines.push(format!("[i]{}[/i]", esc(&str_of(&it["how"][l]))));
        }
        if it.get("where").is_some() {
            lines.push(esc(&str_of(&it["where"][l])));
        }
        if it.get("check").is_none() {
            lines.push(format!("[i]{}[/i]", st("nb_ack")));
        }
        let fault = if state == "cur" { s(c, "fault") } else { "" };
        let h = if state == "cur" { s(c, "hint") } else { "" };
        if !h.is_empty() {
            lines.push(format!("[color=#1f4e8c][b]{}[/b][/color]", esc(h)));
        }
        if state == "cur" {
            cur_block = blocks.len();
        }
        blocks.push(json!(step(n + i as i64, &str_of(&it[l]), &lines, state, fault, he)));
    }
    secs.push(sec("startup", "nb_startup", format!("{} · {jet}", st("nb_startup")), blocks));
    // TAXI / T-O: the base's take-off mission's steps, the runway's row.
    let mut blocks = vec![];
    let tr = &c["takeoff"]["training"];
    let tol = (tr["heading_tolerance_deg"].as_f64().unwrap_or(10.0) as i64).to_string();
    for (i, stp) in tr["steps"].as_array().into_iter().flatten().enumerate() {
        let mut lines = vec![];
        if stp.get("wait").is_some() {
            lines.push(format!("[i]{}[/i]", esc(&fill(&str_of(&stp["wait"][l]), runway, &tol, he))));
        }
        blocks.push(json!(step(i as i64, &fill(&str_of(&stp[l]), runway, &tol, he), &lines, "", "", he)));
    }
    let rwy = &c["rwy"];
    let has_rwy = rwy.as_object().is_some_and(|m| !m.is_empty());
    if has_rwy {
        blocks.push(json!(table(&[vec![st("nb_runway"), str_of(&rwy["text"])]], 2)));
    }
    secs.push(sec("taxi", "nb_taxi", format!("{} · {}", st("nb_taxi"), base_name.to_uppercase()), blocks));
    // RADIO: the callsign, the base's frequencies, the calls and the tower's answers.
    let cs = s(c, "callsign");
    let cs_text = iaf_avionics::phrases::callsign_text(cs, he);
    let shown = if he { cs_text.clone() } else { cs.to_uppercase() };
    let mut rows = vec![vec![st("nb_callsign"), format!("[b]{shown}[/b]"), String::new()]];
    for f in c["freqs"].as_array().into_iter().flatten() {
        let mhz = f[1].as_f64().unwrap_or(0.0);
        let band = if mhz < 136.0 { "VHF" } else { "UHF" };
        rows.push(vec![format!("{base_name} {}", str_of(&f[0])), ltr(&format!("{mhz:.3}"), he), band.into()]);
    }
    let mut blocks = vec![json!(table(&rows, 3))];
    let mut rows = vec![vec![
        format!("[b]{}[/b]", st("nb_you_call")),
        format!("[b]{}[/b]", st("nb_on")),
        format!("[b]{}[/b]", st("nb_answer")),
    ]];
    for call in c["radio_calls"].as_array().into_iter().flatten() {
        let said = str_of(&call[l]).replace("{cs}", &cs_text).replace("{runway}", &ltr(runway, he));
        let item = c["items"].as_array().into_iter().flatten().find(|it| it[0] == call["call"]);
        let name = item.map_or(String::new(), |it| str_of(&it[if he { 2 } else { 1 }]));
        rows.push(vec![name, str_of(&call["on"]), said]);
    }
    blocks.push(json!(table(&rows, 3)));
    secs.push(sec("radio", "nb_radio", format!("{} · {}", st("nb_radio"), base_name.to_uppercase()), blocks));
    // LANDING
    let pages = &c["pages"];
    let mut blocks = vec![];
    for (i, stp) in pages["landing"].as_array().into_iter().flatten().enumerate() {
        let mut lines = vec![];
        for k in ["where", "wait"] {
            if stp.get(k).is_some() {
                let t = esc(&str_of(&stp[k][l]));
                lines.push(if k == "wait" { format!("[i]{t}[/i]") } else { t });
            }
        }
        blocks.push(json!(step(i as i64, &str_of(&stp[l]), &lines, "", "", he)));
    }
    secs.push(sec("landing", "nb_landing", st("nb_landing"), blocks));
    // WEAPONS: each step its switch and place, and its key as bound (`key_name`, the kneeboard's).
    let mut blocks = vec![];
    for part in pages["weapons"].as_array().into_iter().flatten() {
        blocks.push(json!(format!("{HEADING}[b]{}[/b][/font_size]", esc(&str_of(&part["title"][l])))));
        for (i, stp) in part["steps"].as_array().into_iter().flatten().enumerate() {
            let mut lines = vec![];
            if stp.get("where").is_some() {
                lines.push(esc(&str_of(&stp["where"][l])));
            }
            if stp.get("key").is_some() {
                let k = str_of(&stp["key_name"]);
                // Left to right by an override, not an isolate: inside a Hebrew line an isolated "[" still shows
                // mirrored.
                let k = if he { format!("\u{202d}{k}\u{202c}") } else { k };
                lines.push(format!("{}: [b]{}[/b]", st("nb_key"), esc(&k)));
            }
            blocks.push(json!(step(i as i64, &str_of(&stp[l]), &lines, "", "", he)));
        }
    }
    secs.push(sec("weapons", "nb_weapons", format!("{} · {jet}", st("nb_weapons")), blocks));
    // AIR REFUEL: the air refuelling checklist, only with a tanker on the flight.
    let rc = &c["refuel"];
    if rc["sections"].as_array().is_some_and(|a| !a.is_empty()) {
        let mut blocks = vec![];
        let now = rc["current"].as_array().filter(|a| a.len() == 2).map(|a| (a[0].as_i64(), a[1].as_i64()));
        let rdone = |id: &Value| rc["done"].as_array().is_some_and(|d| d.contains(id));
        let mut k = 0;
        for (si, sc) in rc["sections"].as_array().into_iter().flatten().enumerate() {
            blocks.push(json!(format!("{HEADING}[b]{}[/b][/font_size]", esc(&str_of(&sc[l])))));
            for (ii, it) in sc["items"].as_array().into_iter().flatten().enumerate() {
                let mut state = if rdone(&it["id"]) {
                    "done"
                } else if it.get("check").is_none() {
                    "ack"
                } else {
                    ""
                };
                if state.is_empty() && now == Some((Some(si as i64), Some(ii as i64))) {
                    state = "cur";
                }
                let mut lines = vec![];
                for key in ["how", "where"] {
                    if it.get(key).is_some() {
                        let t = esc(&str_of(&it[key][l]));
                        lines.push(if key == "how" { format!("[i]{t}[/i]") } else { t });
                    }
                }
                if it.get("check").is_none() {
                    lines.push(format!("[i]{}[/i]", st("nb_ack")));
                }
                blocks.push(json!(step(k, &str_of(&it[l]), &lines, state, "", he)));
                k += 1;
            }
        }
        secs.push(sec("refuel", "nb_refuel", format!("{} · {jet}", st("nb_refuel")), blocks));
    }
    // EMERGENCY
    let mut blocks = vec![];
    for e in pages["emergency"].as_array().into_iter().flatten() {
        let title = esc(&str_of(&e["title"][l]));
        blocks.push(json!(format!("{HEADING}[color=#a31515][b]{title}[/b][/color][/font_size]")));
        for (i, stp) in e["steps"].as_array().into_iter().flatten().enumerate() {
            blocks.push(json!(step(i as i64, &str_of(&stp[l]), &[], "", "", he)));
        }
    }
    let mut em = sec("emergency", "nb_emergency", st("nb_emergency"), blocks);
    em["red"] = json!(true);
    secs.push(em);
    // DATA: the mission's figures.
    let m = &c["mission"];
    let mut rows = vec![vec![st("nb_mission"), esc(&str_of(m["title"].get(l).unwrap_or(&json!(""))))]];
    rows.push(vec![st("nb_base"), format!("{base_name} ({})", ltr(s(rwy, "icao"), he))]);
    rows.push(vec![st("nb_time"), ltr(s(c, "start_time"), he)]);
    if !s(c, "date").is_empty() {
        rows.push(vec![st("nb_date"), s(c, "date").to_string()]);
    }
    let wind = m["wind_kt"].as_f64().unwrap_or(0.0) as i64;
    let wind_text = if wind == 0 {
        st("nb_calm")
    } else {
        let from = m["wind_from"].as_f64().unwrap_or(0.0) as i64;
        ltr(&format!("{from:03}° / {wind} kt"), he)
    };
    rows.push(vec![st("nb_wind"), wind_text]);
    rows.push(vec![st("nb_jet"), ltr(jet, he)]);
    if has_rwy {
        rows.push(vec![st("nb_runway"), str_of(&rwy["text"])]);
    }
    if let Some(p) = m["route"].as_array().and_then(|r| r.first()) {
        let at = latlon(p["lat"].as_f64().unwrap_or(0.0), p["lon"].as_f64().unwrap_or(0.0));
        let ft = (p["alt_m"].as_f64().unwrap_or(0.0) / 0.3048) as i64;
        rows.push(vec![st("nb_route"), ltr(&format!("{at} · {ft} ft"), he)]);
    }
    secs.push(sec("data", "nb_data", st("nb_data"), vec![json!(table(&rows, 2))]));
    (secs, cur_block)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pages_cut_at_the_body() {
        assert_eq!(paginate(&[40.0, 40.0, 40.0], &[false; 3], 100.0, 4.0), vec![[0, 2], [2, 3]]);
        // A heading at the foot moves with the block it heads.
        assert_eq!(paginate(&[40.0, 20.0, 40.0], &[false, true, false], 90.0, 0.0), vec![[0, 1], [1, 3]]);
        // A block taller than a page has a page of its own.
        assert_eq!(paginate(&[200.0, 10.0], &[false, false], 100.0, 0.0), vec![[0, 1], [1, 2]]);
        assert_eq!(paginate(&[], &[], 100.0, 0.0), vec![[0, 0]]);
        assert_eq!(page_of(&[[0, 2], [2, 5]], 3), 1);
        assert_eq!(turn(&[2, 3], 0, 1, 1), Some((1, 0)));
        assert_eq!(turn(&[2, 3], 1, 0, -1), Some((0, 1)));
        assert_eq!(turn(&[2, 3], 1, 2, 1), None);
    }

    #[test]
    fn blocks() {
        assert_eq!(latlon(31.2426407, -34.5), "N31°14.56′ W034°30.00′");
        assert_eq!(group(2700), "2,700");
        assert_eq!(group(-1234567), "-1,234,567");
        assert_eq!(group(213), "213");
        assert!(step(0, "A [x]", &[], "cur", "", true).contains("[b]◀[/b]"));
        assert!(step(0, "A [x]", &[], "", "", false).contains("A [lb]x]"));
        assert_eq!(table(&[vec!["a".into()]], 2).matches("[cell").count(), 2);
        assert_eq!(fill("to {runway} ±{tolerance}", "25R", "10", true), "to \u{2066}25R\u{2069} ±10");
        let (k, a) = hint(&json!({"id": "ins", "ins_knob": 1, "ins_status": [10.0, 90.5, false], "ins_norm": 1}));
        assert_eq!((k.as_str(), a), ("nb_hint_ins_norm", json!(81)));
        assert_eq!(hint(&json!({"id": "engine", "plane": "f16i", "starter": true, "rpm": 0.155})).1, json!([15, 20]));
        let raam = json!({"id": "engine", "plane": "f15i", "starter": true, "rpm": 0.175, "lightoff": 0.18});
        assert_eq!(hint(&raam).1, json!([17, 18]), "the F-15I's idle step at 18 %");
    }
}
