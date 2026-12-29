//! The events' fields from what the game measures (modern-iaf/docs/telemetry-plan.md §2.3–§2.7): a flight's frame
//! times into its percentiles, FPS and phases; the settings snapshot; the screens; setup's steps and run; crashes.
//! Each builder fits its fields to the schema (a value that cannot fit is left out, or the event is not made), so an
//! event is never refused for one odd value.

use crate::Telemetry;
use serde_json::{Map, Value, json};
use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::sync::Mutex;
use std::time::Instant;

/// A frame longer than this is a stall (the game log's `stall:` line, shared/settings.gd STALL_MS).
pub const STALL_MS: f32 = 250.0;
/// A frame this long is a hang (the watchdog's HANG_MS, shared/util/timed_log.gd).
pub const HANG_MS: f32 = 30_000.0;
/// A flight shorter than this has the start-up phase only.
const PHASES_MS: f64 = 180_000.0;

/// `s` as an `ident` (lower case, digits, `_`, starting with a letter, at most 40), or None.
pub fn ident(s: &str) -> Option<String> {
    let s: String = s
        .trim()
        .to_lowercase()
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() { c } else { '_' })
        .collect::<String>()
        .trim_matches('_')
        .chars()
        .take(40)
        .collect();
    s.starts_with(|c: char| c.is_ascii_lowercase()).then_some(s)
}

/// One flight's frame times, from the end of its loading (§2.3).
#[derive(Default, Debug)]
pub struct Flight {
    frames: Vec<f32>,
    load_ms: u64,
}

/// What the flight was, given at its end.
pub struct FlightInfo<'a> {
    pub mission: i64,
    pub kind: &'a str,
    pub jet: &'a str,
    pub result: &'a str,
    /// A training flight without a pass: the rule that failed it (iaf-tools' `training::Why`) and the graded item it
    /// failed on.
    pub why: Option<(&'a str, Option<&'a str>)>,
    pub settings: &'a Map<String, Value>,
}

fn pct(sorted: &[f32], q: f64) -> f64 {
    let i = ((sorted.len() - 1) as f64 * q).round() as usize;
    r1(sorted[i] as f64)
}

fn r1(x: f64) -> f64 {
    (x * 10.0).round() / 10.0
}

/// {fps, p50, p95} of `frames` (not empty).
fn stats(frames: &[f32]) -> Value {
    let mut s = frames.to_vec();
    s.sort_by(f32::total_cmp);
    let total: f64 = frames.iter().map(|&f| f as f64).sum();
    json!({"fps": r1((frames.len() as f64 * 1000.0 / total.max(1.0)).min(10_000.0)), "p50": pct(&s, 0.5), "p95": pct(&s, 0.95)})
}

impl Flight {
    pub fn new(load_ms: u64) -> Flight {
        Flight { frames: Vec::new(), load_ms }
    }

    /// One frame's time in ms (a frame across a suspend counts as the schema's longest).
    pub fn frame(&mut self, ms: f64) {
        self.frames.push(ms.clamp(0.0, 600_000.0) as f32);
    }

    /// The flight event, or None for a flight with no frame after its loading.
    pub fn event(&self, info: &FlightInfo) -> Option<Value> {
        if self.frames.is_empty() {
            return None;
        }
        let total: f64 = self.frames.iter().map(|&f| f as f64).sum();
        let mut sorted = self.frames.clone();
        sorted.sort_by(f32::total_cmp);
        // The frames by the minute they end in.
        let mut minute_of = Vec::with_capacity(self.frames.len());
        let mut t = 0.0;
        for &f in &self.frames {
            t += f as f64;
            minute_of.push((t / 60_000.0).ceil().max(1.0) as usize - 1);
        }
        let mut phase = Map::new();
        let start: Vec<f32> = self.frames.iter().zip(&minute_of).filter(|(_, m)| **m == 0).map(|(f, _)| *f).collect();
        // The first minute after the loading (§2.3: start-up).
        let start = if start.is_empty() { &self.frames[..1] } else { &start[..] };
        phase.insert("start".into(), stats(start));
        if total >= PHASES_MS {
            let mut by_minute: BTreeMap<usize, Vec<f32>> = BTreeMap::new();
            for (f, m) in self.frames.iter().zip(&minute_of).filter(|(_, m)| **m > 0) {
                by_minute.entry(*m).or_default().push(*f);
            }
            let p95 = |v: &Vec<f32>| {
                let mut s = v.clone();
                s.sort_by(f32::total_cmp);
                pct(&s, 0.95)
            };
            if let Some((&busy, frames)) = by_minute.iter().max_by(|a, b| p95(a.1).total_cmp(&p95(b.1))) {
                phase.insert("busy".into(), stats(frames));
                let cruise: Vec<f32> =
                    by_minute.iter().filter(|(m, _)| **m != busy).flat_map(|(_, v)| v.clone()).collect();
                if !cruise.is_empty() {
                    phase.insert("cruise".into(), stats(&cruise));
                }
            }
        }
        let result =
            if ["pass", "fail", "quit", "crash", "ejected"].contains(&info.result) { info.result } else { "quit" };
        let mut e = json!({
            "t": "flight",
            "mission": info.mission.clamp(0, 999_999),
            "kind": ident(info.kind).unwrap_or_else(|| "other".into()),
            "jet": ident(info.jet).unwrap_or_else(|| "unknown".into()),
            "result": result,
            "min": ((total / 60_000.0) as u64).min(1440),
            "load_ms": self.load_ms.min(3_600_000),
            "ft_ms": {"p50": pct(&sorted, 0.5), "p95": pct(&sorted, 0.95), "p99": pct(&sorted, 0.99), "max": r1(sorted[sorted.len() - 1] as f64)},
            "fps": r1((self.frames.len() as f64 * 1000.0 / total.max(1.0)).min(10_000.0)),
            "phase": phase,
            "stalls": self.frames.iter().filter(|&&f| f > STALL_MS).count(),
            "hangs": self.frames.iter().filter(|&&f| f >= HANG_MS).count(),
            "settings": settings(info.settings),
        });
        if let Some((why, item)) = info.why {
            e["why"] = json!(why);
            if let Some(item) = item {
                e["why_item"] = json!(item);
            }
        }
        Some(e)
    }
}

/// The settings snapshot (§2.3): the game passes its own settings by name (Settings.has_setting's fixed list, so no
/// free text of the player's is among them); each one kept only as a yes / no, a number, a word or a list of words.
pub fn settings(raw: &Map<String, Value>) -> Map<String, Value> {
    let word = |v: &Value| {
        v.as_str()
            .filter(|s| {
                s.len() <= 32 && s.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || "_.-".contains(c))
            })
            .map(|s| json!(s))
    };
    raw.iter()
        .filter_map(|(k, v)| {
            let k = ident(k).filter(|i| i == k)?;
            let v = match v {
                Value::Bool(_) => v.clone(),
                Value::Number(n) => json!(n.as_f64()?.clamp(-1_000_000.0, 1_000_000.0)),
                Value::String(_) => word(v)?,
                Value::Array(a) => Value::Array(a.iter().filter_map(word).take(64).collect()),
                _ => return None,
            };
            Some((k, v))
        })
        .take(128)
        .collect()
}

/// The screens event (§2.4) from the session's counts; None when no screen was opened.
pub fn screens(opened: &BTreeMap<String, u64>) -> Option<Value> {
    let m: Map<String, Value> = opened.iter().take(64).map(|(k, n)| (k.clone(), json!((*n).min(1_000_000)))).collect();
    (!m.is_empty()).then(|| json!({"t": "screens", "opened": m}))
}

/// The campaign day event (§2.5); None for a day the schema has no place for (the prologue, day 0).
pub fn campaign(id: &str, day: i64, result: &str) -> Option<Value> {
    let result = ["day_done", "day_failed", "left"].contains(&result).then_some(result)?;
    let id = ident(id)?;
    (1..=1000).contains(&day).then(|| json!({"t": "campaign", "id": id, "day": day, "result": result}))
}

/// A step's failure as a class (§2.6), never its text. The setup wizard picks its line by it too. Paths and URLs are
/// left out first: a game in `Downloads` or a GDAL command's `https://` says nothing about the failure.
pub fn error_class(why: &str) -> &'static str {
    let words: Vec<&str> = why.split_whitespace().filter(|w| !w.contains(['/', '\\'])).collect();
    let w = words.join(" ").to_lowercase();
    let has = |words: &[&str]| words.iter().any(|x| w.contains(x));
    if has(&["no space", "disk full", "not enough space", "os error 28", "os error 112"]) {
        "disk_full"
    } else if has(&["permission denied", "access is denied", "read-only", "os error 13", "os error 5)", "os error 32)"])
    {
        "no_write"
    } else if has(&["checksum", "sha256", "sha-256", "hash mismatch", "size mismatch", "corrupt"]) {
        "checksum"
    } else if has(&[
        "curl",
        "download failed",
        "no download arrived",
        "download it again",
        "the download holds",
        "bytes, want",
        "http ",
        "http_code",
        "timed out",
        "resolve host",
        "connection",
        "network",
        "offline",
    ]) {
        "download"
    } else {
        "converter"
    }
}

/// A step's state as setup's pipeline reports it, without its text.
pub enum StepState<'a> {
    Running,
    Done,
    Skipped,
    Failed(&'a str),
    Cancelled,
}

#[derive(Default)]
struct StepRun {
    at: Option<Instant>,
    to_download_mb: u64,
    kept_mb: u64,
    downloaded_mb: u64,
    rate_mbs: Option<f64>,
    retries: u64,
}

/// One setup run's events (§2.6): its start at once, each step that ran as it ends, the run at `finish`.
pub struct SetupRun {
    t: Telemetry,
    at: Instant,
    optional: Vec<String>,
    steps: Mutex<HashMap<String, StepRun>>,
}

/// A number before `unit` in `line` (`"520 MB to download"`, `"4.2 MB/s"`).
fn number_before(line: &str, unit: &str) -> Option<f64> {
    let i = line.find(unit)?;
    line[..i].trim_end().rsplit(|c: char| !(c.is_ascii_digit() || c == '.')).next()?.parse().ok()
}

impl SetupRun {
    /// `optional`: the run's optional steps (the plan's steps not required: the player ticked them).
    pub fn start(t: Telemetry, assets: &Path, optional: &[&str]) -> SetupRun {
        t.record(crate::system::setup_start_event(&t.build, &t.version, assets), crate::now());
        let optional = optional.iter().filter_map(|s| ident(s)).collect();
        SetupRun { t, at: Instant::now(), optional, steps: Mutex::new(HashMap::new()) }
    }

    /// A step's log line: what it downloads ("N MB to download (K MB kept from before)", "downloaded X of Y MB, R
    /// MB/s", iaf_tools::progress::download_line) and its retries ("retrying").
    pub fn log(&self, step: &str, line: &str) {
        let mut steps = self.steps.lock().unwrap_or_else(|e| e.into_inner());
        let s = steps.entry(step.to_owned()).or_default();
        if let Some(n) = number_before(line, "MB to download") {
            s.to_download_mb += n as u64;
            s.kept_mb += line.find('(').and_then(|i| number_before(&line[i..], "MB kept")).unwrap_or(0.0) as u64;
        }
        if let Some(rest) = line.find("downloaded ").map(|i| &line[i + 11..]) {
            s.downloaded_mb = rest.split_whitespace().next().and_then(|x| x.parse().ok()).unwrap_or(s.downloaded_mb);
            s.rate_mbs = number_before(rest, "MB/s").or(s.rate_mbs);
        }
        if line.contains("retrying") {
            s.retries += 1;
        }
    }

    pub fn state(&self, step: &str, state: StepState) {
        let mut steps = self.steps.lock().unwrap_or_else(|e| e.into_inner());
        let s = steps.entry(step.to_owned()).or_default();
        let (outcome, error) = match state {
            StepState::Running => {
                s.at = Some(Instant::now());
                return;
            }
            StepState::Done => ("done", None),
            StepState::Skipped => ("skipped", None),
            StepState::Failed(why) => ("failed", Some(error_class(why))),
            StepState::Cancelled => ("cancelled", None),
        };
        let Some(id) = ident(step) else { return };
        let sec = s.at.map_or(0, |a| a.elapsed().as_secs());
        let dl = if outcome == "done" && s.to_download_mb > 0 {
            s.to_download_mb
        } else {
            s.downloaded_mb.saturating_sub(s.kept_mb)
        };
        let mut e = json!({"t": "setup_step", "step": id, "outcome": outcome, "sec": sec.min(604_800),
            "dl_mb": dl.min(1_048_576), "retries": s.retries.min(1000), "error": error});
        let mbit = s.rate_mbs.map(|r| r * 8.0).or((dl > 0 && sec > 0).then(|| dl as f64 * 8.0 / sec as f64));
        if let Some(m) = mbit.filter(|_| dl > 0) {
            e["mbit"] = json!((m.round() as u64).min(100_000));
        }
        steps.remove(step);
        drop(steps);
        self.t.record(e, crate::now());
    }

    /// The run's end: `outcome` done, failed or cancelled.
    pub fn finish(&self, outcome: &str) {
        let total = self.at.elapsed().as_secs().min(604_800);
        let outcome = if ["done", "failed", "cancelled"].contains(&outcome) { outcome } else { "failed" };
        self.t.record(
            json!({"t": "setup_run", "optional": self.optional, "total_sec": total, "outcome": outcome}),
            crate::now(),
        );
    }
}

/// A crash event (§2.7): `kind` panic, crash_page, hang or unclean; `place` the panic's file and line or a fixed
/// reason (left out when it does not fit); `step` the loading step; `stack` the panic's backtrace.
pub fn crash(kind: &str, place: Option<&str>, step: Option<&str>, stack: &[String], minutes_in: i64) -> Value {
    let mut e = json!({"t": "crash", "kind": kind, "minutes_in": minutes_in.clamp(0, 100_000)});
    if let Some(s) = step.and_then(ident) {
        e["step"] = json!(s);
    }
    if let Some(w) = place.filter(|w| fits(&e, "where", json!(w))) {
        e["where"] = json!(w);
    }
    let frames: Vec<&String> = stack.iter().filter(|f| fits(&e, "stack", json!([f]))).take(64).collect();
    if !frames.is_empty() {
        e["stack"] = json!(frames);
    }
    e
}

/// A hang event's most bytes (§2.8): past it the outermost native frames, then the oldest loading frames, then the
/// settings, then the monitors are dropped.
pub const HANG_BYTES: usize = 4096;

/// A hang's details (§2.7) added to its crash event `e`: each of `details` (no_frame_s, step_s, load_s, frames,
/// native, settings, os, os_ver, gpu, gpu_driver, api, mon, win) kept when it fits the schema; a list's odd items are
/// dropped and its oldest (frames) or outermost (native) items go first when it is too long. Then the event is cut to
/// HANG_BYTES.
pub fn hang(mut e: Value, details: Map<String, Value>) -> Value {
    for (k, mut v) in details {
        if let (Value::Array(a), "frames" | "native") = (&mut v, k.as_str()) {
            a.retain(|x| fits(&e, &k, json!([x])));
        }
        loop {
            if fits(&e, &k, v.clone()) {
                e[&k] = v;
                break;
            }
            match &mut v {
                Value::Array(a) if !a.is_empty() => _ = a.remove(0),
                _ => break,
            }
        }
    }
    while e.to_string().len() > HANG_BYTES {
        let o = e.as_object_mut().expect("an event");
        let list = ["native", "frames"]
            .into_iter()
            .find(|k| o.get(*k).and_then(Value::as_array).is_some_and(|a| !a.is_empty()));
        match list {
            Some(k) => _ = o[k].as_array_mut().expect("a list").remove(0),
            None if o.remove("settings").is_some() || o.remove("mon").is_some() => {}
            None => break,
        }
    }
    e
}

/// The heaviest call path of macOS `sample`'s call graph for one thread (its lines from the thread's line on),
/// outermost first, each as `function (binary)`: at each depth the first line (sample sorts by count), until a line
/// no deeper than the one before. No address, offset or path.
pub fn native_path(graph: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut depth = 0;
    for l in graph.lines() {
        let Some(d) = l.find(|c: char| c.is_ascii_digit()) else { continue };
        let Some((_, f)) = l[d..].split_once(' ') else { continue };
        let Some((name, image)) = f.split_once("  (in ") else { continue };
        if !out.is_empty() && d <= depth {
            break;
        }
        depth = d;
        let image = image.split(')').next().unwrap_or("");
        let name: String = name.trim().chars().take(120).collect();
        out.push(format!("{name} ({})", image.chars().take(36).collect::<String>()));
    }
    out
}

/// True when `e` with `key` = `v` still passes the schema (each value checked on its own: one odd frame is dropped,
/// not the event).
fn fits(e: &Value, key: &str, v: Value) -> bool {
    let mut e = e.clone();
    e[key] = v;
    e["ts"] = json!("2026-01-01T00:00Z");
    e["channel"] = json!("local");
    crate::events::check(&e).is_ok()
}

/// A panic's place: the source file relative to the repository and its line, `\` as `/`; None for another path (a
/// dependency's absolute path can hold the user's name).
pub fn panic_place(file: &str, line: u32) -> Option<String> {
    let f = file.replace('\\', "/");
    let f = f.strip_prefix("./").unwrap_or(&f);
    let ours = ["crates/", "shared/", "modern-iaf/", "iaf-reborn/"].iter().any(|p| f.starts_with(p));
    (ours && !f.contains("..")).then(|| format!("{f}:{line}"))
}

/// The function names of a backtrace's text (std's `Backtrace` display) of the game's own crates, without their hash.
pub fn stack(backtrace: &str) -> Vec<String> {
    backtrace
        .lines()
        .filter_map(|l| {
            let (n, name) = l.trim().split_once(": ")?;
            n.parse::<u32>().ok()?;
            let name = match name.rfind("::h") {
                Some(i) if name[i + 3..].chars().all(|c| c.is_ascii_hexdigit()) => &name[..i],
                _ => name,
            };
            (name.starts_with("iaf_") || name.starts_with("<iaf_")).then(|| name.to_owned())
        })
        .collect()
}

/// The crash page's fixed reason (§2.7) for its line `what` (modern-iaf: Settings.crash); the line itself is never
/// sent.
pub fn crash_reason(what: &str) -> &'static str {
    const REASONS: &[(&str, &str)] = &[
        ("Shaders failed", "shaders"),
        ("The loading stopped", "loading_stopped"),
        ("The ground's data is missing", "ground_data"),
        ("The flight could not start", "flight_start"),
    ];
    REASONS.iter().find(|(p, _)| what.starts_with(p)).map_or("other", |(_, r)| r)
}

/// The folders of Godot's own source.
const ENGINE: &[&str] =
    &["core/", "drivers/", "editor/", "main/", "modules/", "platform/", "scene/", "servers/", "thirdparty/"];

fn in_one_of(file: &str, folders: &[&str]) -> bool {
    folders.iter().any(|f| file.starts_with(f))
}

/// The crash page's `where`: its fixed reason, and for an error without one the place it came from (`source`, Godot's
/// `file:line`): a file of the game with its line, or `engine_<name>` for the engine's own C++ source file. "other" for
/// anything else (another path, a value the schema refuses).
pub fn crash_where(what: &str, source: &str) -> String {
    let reason = crash_reason(what);
    let place = || {
        let (file, line) = source.rsplit_once(':')?;
        let file = file.replace('\\', "/");
        let file = file.strip_prefix("./").unwrap_or(&file);
        if let Some(f) = file.strip_prefix("res://") {
            let ours = if f.starts_with("shared/") {
                f.to_owned()
            } else if f == "sim_settings.gd" || in_one_of(f, &["flight/", "menu/", "setup/"]) {
                format!("modern-iaf/{f}")
            } else {
                return None; // a file the player added
            };
            return panic_place(&ours, line.parse().ok()?);
        }
        if file.starts_with("crates/") {
            return panic_place(file, line.parse().ok()?);
        }
        let (stem, ext) = file.rsplit('/').next()?.split_once('.')?;
        let engine = in_one_of(file, ENGINE) && !file.contains([':', ' ']) && !file.contains("..");
        (engine && ["cpp", "h", "mm", "inc"].contains(&ext)).then(|| ident(&format!("engine_{stem}")))?
    };
    let e = json!({"t": "crash", "kind": "crash_page", "minutes_in": 0});
    let place = (reason == "other").then(place).flatten().filter(|p| fits(&e, "where", json!(p)));
    place.unwrap_or_else(|| reason.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::events::check;

    fn stamped(mut e: Value) -> Value {
        e["ts"] = json!("2026-12-09T10:00Z");
        e["channel"] = json!("local");
        e
    }

    fn info(settings: &Map<String, Value>) -> FlightInfo<'_> {
        FlightInfo { mission: 2012, kind: "training", jet: "f16i", result: "pass", why: None, settings }
    }

    #[test]
    fn flight_percentiles_and_phases() {
        let raw = json!({"preset": "low", "shadows": true, "terrain_detail": 0.75, "music_volume": 80,
            "cockpit_off": ["hud", "Bad Word"], "pilot": {"x": 1}, "keys_screen": null, "Bad-Key": 1,
            "language": "he", "name": "Has Spaces"});
        let s = raw.as_object().unwrap();
        // Five minutes at 16 ms, the third minute at 40 ms, one stall and one hang.
        let mut f = Flight::new(4199);
        for i in 0..(5 * 60 * 1000 / 16) {
            f.frame(if (7500..11250).contains(&i) { 40.0 } else { 16.0 });
        }
        f.frame(300.0);
        f.frame(31_000.0);
        f.frame(1e9);
        let e = stamped(f.event(&info(s)).unwrap());
        check(&e).unwrap();
        assert_eq!(e["ft_ms"]["p50"], 16.0);
        assert_eq!(e["ft_ms"]["max"], 600_000.0);
        assert_eq!((e["stalls"].as_u64(), e["hangs"].as_u64()), (Some(3), Some(2)));
        assert_eq!(e["phase"]["start"]["p50"], 16.0);
        assert_eq!(e["phase"]["busy"]["p95"], 600_000.0, "the minute of the suspend is the busiest");
        assert!(e["phase"].get("cruise").is_some());
        let set = e["settings"].as_object().unwrap();
        assert_eq!(set.len(), 6, "{set:?}");
        assert_eq!(e["settings"]["cockpit_off"], json!(["hud"]));
        assert!(e.get("why").is_none());
        for item in [None, Some("sink_rate")] {
            let e =
                stamped(f.event(&FlightInfo { result: "fail", why: Some(("item_unsat", item)), ..info(s) }).unwrap());
            check(&e).unwrap();
            assert_eq!((e["why"].as_str(), e.get("why_item").and_then(Value::as_str)), (Some("item_unsat"), item));
        }
        // A short flight: the start only; no frame: no event.
        let mut f = Flight::new(0);
        (0..100).for_each(|_| f.frame(16.0));
        let e = stamped(f.event(&FlightInfo { kind: "", jet: "", result: "odd", ..info(s) }).unwrap());
        check(&e).unwrap();
        assert_eq!((e["kind"].as_str(), e["result"].as_str()), (Some("other"), Some("quit")));
        assert!(e["phase"].get("busy").is_none());
        assert!(Flight::new(0).event(&info(s)).is_none());
    }

    #[test]
    fn screens_campaign_and_setup_pass_the_schema() {
        let mut m = BTreeMap::new();
        m.insert("hangar".to_string(), 3);
        check(&stamped(screens(&m).unwrap())).unwrap();
        assert!(screens(&BTreeMap::new()).is_none());
        check(&stamped(campaign("epic_fury", 3, "day_done").unwrap())).unwrap();
        assert!(campaign("epic_fury", 0, "day_done").is_none());
        assert_eq!(ident("scenery-fetch").as_deref(), Some("scenery_fetch"));
        assert_eq!(ident("first frames").as_deref(), Some("first_frames"));
        assert_eq!(ident("3d"), None);
        assert_eq!(error_class("curl: (28) Operation timed out"), "download");
        assert_eq!(error_class("writing /home/x/a: No space left on device (os error 28)"), "disk_full");
        assert_eq!(error_class("a.tif: download failed (the server sent nothing); run setup again later"), "download");
        // Windows: another program (a virus scanner) holds the file.
        assert_eq!(error_class("a.tif.part: The process cannot access the file (os error 32)"), "no_write");
        assert_eq!(error_class("hzr.zip: no download arrived in 60 min. Let the browser save into /x"), "download");
        assert_eq!(error_class("gdal: bad tile"), "converter");
        assert_eq!(error_class("https://x.org/a.tif: HTTP 503 (busy); run again to resume it"), "download");
        assert_eq!(error_class("https://x.org/a.zip: 10 bytes, want 20"), "download");
        let gdal = "gdalwarp /vsicurl/https://x.org/a.tif C:\\Users\\a\\Downloads\\hash\\b.tif failed (exit code: 1): bad tile";
        assert_eq!(error_class(gdal), "converter");
        assert_eq!(
            error_class("a.tif: download failed (disk full: curl could not write, curl exit code 23)"),
            "disk_full"
        );
    }

    #[test]
    fn setup_run_events() {
        let d = std::env::temp_dir().join(format!("iaf-telemetry-setup-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        let t = Telemetry::new(&d, "cfd7ec58", "dev");
        t.set_consent(crate::Group::Usage, true, crate::now());
        let run = SetupRun::start(t.clone(), &d, &["voices", "scenery-fetch"]);
        run.state("scenery-fetch", StepState::Running);
        run.log("scenery-fetch", "380 MB to download (12 MB kept from before)");
        run.log("scenery-fetch", "downloaded 200 of 392 MB, 9.3 MB/s, about 20 s left");
        run.log("scenery-fetch", "  unit 3: fetch failed, retrying (1/3)");
        run.state("scenery-fetch", StepState::Done);
        run.state("terrain", StepState::Running);
        run.state("terrain", StepState::Failed("/home/someone/x: Permission denied (os error 13)"));
        run.finish("failed");
        let p: Value = serde_json::from_str(&t.preview(crate::now())).unwrap();
        let ev = p["to_send"][0]["events"].as_array().unwrap().clone();
        let _ = std::fs::remove_dir_all(&d);
        let types: Vec<&str> = ev.iter().map(|e| e["t"].as_str().unwrap()).collect();
        assert_eq!(types, ["setup_start", "setup_step", "setup_step", "setup_run"], "{ev:?}");
        assert_eq!((ev[1]["step"].as_str(), ev[1]["dl_mb"].as_u64()), (Some("scenery_fetch"), Some(380)));
        assert_eq!((ev[1]["mbit"].as_u64(), ev[1]["retries"].as_u64()), (Some(74), Some(1)));
        assert_eq!(ev[2]["error"], "no_write");
        assert!(!ev[2].to_string().contains("someone"));
        assert_eq!(ev[3]["optional"], json!(["voices", "scenery_fetch"]));
    }

    #[test]
    fn crash_fields() {
        let bt = "   0: std::backtrace::Backtrace::force_capture\n   3: iaf_ai::bfm::Bfm::tick::h0123456789abcdef\n             at ./crates/iaf-ai/src/bfm.rs:214:9\n   4: <iaf_godot::ai::IafAi as godot_core::obj::traits::cap::ImplementsGodotApi>::__register_methods\n   5: iaf_godot::ai::IafAi::tick";
        let s = stack(bt);
        assert_eq!(s.len(), 3);
        let place = panic_place("crates\\iaf-ai\\src\\bfm.rs", 214);
        assert_eq!(place.as_deref(), Some("crates/iaf-ai/src/bfm.rs:214"));
        assert_eq!(panic_place("/home/someone/.cargo/registry/src/x/lib.rs", 3), None);
        assert_eq!(panic_place("crates/../../etc/x.rs", 3), None);
        let e = stamped(crash("panic", place.as_deref(), Some("first frames"), &s, 12));
        check(&e).unwrap();
        assert_eq!(e["stack"][0], "iaf_ai::bfm::Bfm::tick");
        assert_eq!(e["stack"].as_array().unwrap().len(), 2, "the `<X as Trait>` frame left out: {e}");
        assert_eq!(e["step"], "first_frames");
        check(&stamped(crash("crash_page", Some(crash_reason("Shaders failed: x")), None, &[], 0))).unwrap();
        check(&stamped(crash("unclean", None, None, &[], 3))).unwrap();
    }

    /// The crash page's place: a file of the game, the engine's source file as a word, never another path or the text.
    #[test]
    fn crash_page_place() {
        for (what, source, want) in [
            ("Nil", "res://shared/terrain/terrain_view.gd:498", "shared/terrain/terrain_view.gd:498"),
            ("Nil", "res://menu/front_end.gd:7", "modern-iaf/menu/front_end.gd:7"),
            ("Nil", "res://sim_settings.gd:7", "modern-iaf/sim_settings.gd:7"),
            ("Nil", "crates\\iaf-godot\\src\\lod.rs:9", "crates/iaf-godot/src/lod.rs:9"),
            ("Bad RID", "servers/rendering/rendering_device.cpp:812", "engine_rendering_device"),
            ("Bad RID", ".\\drivers\\wasapi\\audio_driver_wasapi.cpp:3", "engine_audio_driver_wasapi"),
            ("Bad", "servers/rendering/rendering_device_commons.h:3", "engine_rendering_device_commons"),
            // The fixed reasons stay.
            ("Shaders failed: x", "res://shared/x.gdshader:3", "shaders"),
            // No path outside the project, no text.
            ("Nil", "", "other"),
            ("Nil", "no line", "other"),
            ("Nil", ":0", "other"),
            ("Nil", "gdscript://-9223372036854775808.gd:4", "other"),
            ("Nil", "res://mods/someone/x.gd:1", "other"),
            ("Nil", "res://someone.gd:1", "other"),
            ("Nil", "shared/someone/x.cpp:1", "other"),
            ("Nil", "someone/src/someone.cpp:3", "other"),
            ("Nil", "\\\\pc\\someone\\core\\x.cpp:3", "other"),
            ("Nil", "C:\\Users\\someone\\game\\menu\\x.gd:3", "other"),
            ("Nil", "/home/someone/x.gd:1", "other"),
            ("Nil", "/home/someone/godot/core/x.cpp:1", "other"),
            ("Nil", "C:\\Users\\Some One\\godot\\core\\x.cpp:1", "other"),
            ("Nil", "../someone/x.cpp:1", "other"),
            ("Nil", "res://../../someone/x.gd:1", "other"),
            ("Nil", "user://someone.gd:1", "other"),
            ("Nil", "res://menu/some one.gd:1", "other"),
            ("Nil", "res://menu/a.tscn::GDScript_1:4", "other"),
        ] {
            let place = crash_where(what, source);
            assert_eq!(place, want, "{source}");
            let e = stamped(crash("crash_page", Some(&place), Some("cockpit"), &[], 25));
            check(&e).unwrap();
            assert_eq!(e["where"], want, "sent as it is");
        }
    }

    /// A hang's details: odd values and paths left out, the schema passed, the size capped (§2.7, §2.8).
    #[test]
    fn hang_payload() {
        let graph = "    2484 Thread_8577129   DispatchQueue_1: com.apple.main-thread  (serial)
    + 2484 start  (in dyld) + 6076  [0x19b0ec274]
    +   2484 main  (in Modern IAF) + 120  [0x104c3c5f8]
    +     2484 Main::iteration()  (in Modern IAF) + 1004  [0x104c7a2bc]
    +       2000 load_file(/Users/someone/x)  (in Modern IAF) + 8  [0x1]
    +         2000 -[_MTLDevice newRenderPipelineStateWithDescriptor:error:]  (in Metal) + 8  [0x4]
    +       484 MTLCompilerService::compile  (in Metal) + 8  [0x2]
    +     12 other  (in Modern IAF) + 8  [0x3]";
        let native = native_path(graph);
        assert_eq!(native[..3], ["start (dyld)", "main (Modern IAF)", "Main::iteration() (Modern IAF)"]);
        assert_eq!(native.len(), 5, "the heaviest path only: {native:?}");
        let frame = |step: &str, ms: f64| json!({"step": step, "ms": ms, "script": ms - 10.0, "draw": 10, "pipes": [0, 14, 20]});
        let mut frames: Vec<Value> = (0..30).map(|i| frame("scenery", 100.0 + i as f64)).collect();
        frames.push(frame("My Path/x", 1.0));
        let raw = json!({"antialiasing": "taa", "clouds": true, "name": "Has Spaces"});
        let mut d = Map::new();
        d.insert("no_frame_s".into(), json!(30));
        d.insert("load_s".into(), json!(64));
        d.insert("frames".into(), Value::Array(frames));
        d.insert("native".into(), json!(native));
        d.insert("settings".into(), Value::Object(settings(raw.as_object().unwrap())));
        d.insert("gpu".into(), json!("Apple M2"));
        d.insert("win".into(), json!([1440, 900]));
        d.insert("mon".into(), json!([{"w": 2560, "h": 1664, "sc": 2.0, "on": true}]));
        d.insert("os_ver".into(), json!("/home/someone"));
        let e = stamped(hang(crash("hang", Some("no_frame"), Some("first frames"), &[], 2), d));
        check(&e).unwrap();
        let s = e.to_string();
        assert!(!s.contains("someone") && !s.contains("My Path") && !s.contains("Has Spaces"), "{s}");
        assert_eq!(e["frames"].as_array().unwrap().len(), 16, "the newest 16");
        assert_eq!(e["frames"][15]["ms"], 129.0);
        assert_eq!(e["native"].as_array().unwrap().len(), 4, "the path's file frame dropped: {e}");
        assert_eq!(e["native"][3], "-[_MTLDevice newRenderPipelineStateWithDescriptor:error:] (Metal)");
        assert_eq!((e["win"][0].as_i64(), e["settings"]["antialiasing"].as_str()), (Some(1440), Some("taa")));
        assert!(e.get("os_ver").is_none());
        // Past the cap: the outermost native frames, then the oldest loading frames go.
        let mut big = Map::new();
        big.insert("native".into(), json!(vec![format!("{}::f (Modern IAF)", "a".repeat(110)); 32]));
        big.insert("frames".into(), json!(vec![frame("scenery", 2135.0); 16]));
        let e = stamped(hang(crash("hang", Some("no_frame"), None, &[], 2), big));
        check(&e).unwrap();
        assert!(e.to_string().len() <= HANG_BYTES && e["frames"].as_array().unwrap().len() == 16, "{e}");
    }
}
