//! `IafTelemetry`: Modern IAF's telemetry for the game (`iaf_telemetry`, modern-iaf/docs/telemetry-plan.md §6). The
//! game opens one folder at start (`open`); every other call works on it and does nothing before it.

use godot::classes::{DisplayServer, Os, RenderingServer};
use godot::prelude::*;
use iaf_telemetry::collect::{self, Flight, FlightInfo};
use iaf_telemetry::system::{self, Graphics};
use iaf_telemetry::{Group, Telemetry, now};
use iaf_tools::training::{Ended, Why};
use serde_json::{Map, Value, json};
use std::collections::{BTreeMap, VecDeque};
use std::sync::Mutex;
use std::time::Instant;

static OPEN: Mutex<Option<Telemetry>> = Mutex::new(None);
static SESSION: Mutex<Session> =
    Mutex::new(Session { flight: None, screens: BTreeMap::new(), start: 0, system: None, loading: None });

/// This run's measures kept in memory (§2.3, §2.4, §2.7): the flight under way, the screens opened, the start, the
/// system's fields of the start event and the last loading.
struct Session {
    flight: Option<Flight>,
    screens: BTreeMap<String, u64>,
    start: i64,
    system: Option<Map<String, Value>>,
    loading: Option<Loading>,
}

/// A flight's loading, for a hang's details: its start, the settings and window then, its last long frames.
struct Loading {
    at: Instant,
    settings: Map<String, Value>,
    win: [i64; 2],
    frames: VecDeque<Value>,
}

/// The start event's fields a hang carries too (§2.7).
const SYSTEM: [&str; 6] = ["os", "os_ver", "gpu", "gpu_driver", "api", "mon"];

fn with<T>(f: impl FnOnce(&Telemetry) -> T) -> Option<T> {
    OPEN.lock().unwrap_or_else(|e| e.into_inner()).as_ref().map(f)
}

/// The folder opened, if any (a clone: the setup's thread and the panic hook use it without the lock).
pub(crate) fn opened() -> Option<Telemetry> {
    OPEN.try_lock().ok().and_then(|o| o.clone())
}

fn session() -> std::sync::MutexGuard<'static, Session> {
    SESSION.lock().unwrap_or_else(|e| e.into_inner())
}

fn minutes_in() -> i64 {
    let start = SESSION.try_lock().map_or(0, |s| s.start);
    if start == 0 { 0 } else { (now() - start) / 60 }
}

/// The panic hook's part (lib.rs, §2.7): a crash event with the panic's place (a path of the repository only) and the
/// game's own functions of its backtrace; never the message. Skipped while the folder or its files are locked.
pub(crate) fn on_panic(info: &std::panic::PanicHookInfo, backtrace: &str) {
    let Some(t) = opened() else { return };
    let place = info.location().and_then(|l| collect::panic_place(l.file(), l.line()));
    let e = collect::crash("panic", place.as_deref(), None, &collect::stack(backtrace), minutes_in());
    t.record_in_panic(e, now());
    t.mark(now(), true);
}

/// The game's clean end (lib.rs, the extension's last stage): the session's screens recorded, the running mark
/// removed.
pub(crate) fn close() {
    let Some(t) = OPEN.lock().unwrap_or_else(|e| e.into_inner()).clone() else { return };
    if let Some(e) = collect::screens(&std::mem::take(&mut session().screens)) {
        t.record(e, now());
    }
    t.end_run();
}

/// What Godot reports of the graphics card and the screens.
fn graphics() -> Graphics {
    let rs = RenderingServer::singleton();
    let ds = DisplayServer::singleton();
    let on = ds.window_get_current_screen();
    let monitors = (0..ds.get_screen_count())
        .map(|i| {
            let size = ds.screen_get_size_ex().screen(i).done();
            let hz = ds.screen_get_refresh_rate_ex().screen(i).done() as f64;
            let sc = ds.screen_get_scale_ex().screen(i).done() as f64;
            (size.x as i64, size.y as i64, hz, sc, i == on)
        })
        .collect();
    Graphics {
        adapter: rs.get_video_adapter_name().to_string(),
        vendor: rs.get_video_adapter_vendor().to_string(),
        device_type: rs.get_video_adapter_type().ord() as i64,
        driver: Os::singleton().get_video_adapter_driver_info().as_slice().iter().map(|s| s.to_string()).collect(),
        api: rs.get_current_rendering_driver_name().to_string(),
        api_version: rs.get_video_adapter_api_version().to_string(),
        method: rs.get_current_rendering_method().to_string(),
        monitors,
    }
}

fn group(name: &GString) -> Option<Group> {
    match name.to_string().as_str() {
        "usage" => Some(Group::Usage),
        "crash" => Some(Group::Crash),
        _ => None,
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafTelemetry {}

#[godot_api]
impl IafTelemetry {
    /// True in a test, CI or agent run (iaf_telemetry::test_run, a headless display included): the game opens no
    /// folder of its own and nothing is sent.
    #[func]
    fn test_run() -> bool {
        iaf_telemetry::test_run(DisplayServer::singleton().get_name() == "headless")
    }

    /// Opens the telemetry folder `dir` (absolute) for the game of version `version` (Settings.version()) and
    /// starts the sender unless this is a test run or `IAF_TELEMETRY_URL` is empty. True when it sends. A run that is
    /// not an exported game (the editor's binary on a checkout or a copy of one) is `local` whatever its version.
    #[func]
    fn open(dir: GString, version: GString) -> bool {
        let exported = Os::singleton().has_feature("template");
        let version = if exported { version.to_string() } else { "dev".into() };
        let t = Telemetry::new(dir.to_string(), env!("IAF_GIT_COMMIT"), &version);
        // Not in the editor: it reloads the library, which only the game pins (workers.rs).
        let game = !godot::classes::Engine::singleton().is_editor_hint();
        let sends = game && !Self::test_run() && t.start_sender();
        if game {
            // An unclean end of the last run is counted, this run's mark made (§2.7).
            t.begin_run(now());
            session().start = now();
        }
        *OPEN.lock().unwrap_or_else(|e| e.into_inner()) = Some(t);
        sends
    }

    /// The answer of `group` ("usage" or "crash"): -1 not answered yet, 0 Don't send, 1 Send.
    #[func]
    fn consent(group_name: GString) -> i64 {
        group(&group_name).and_then(|g| with(|t| t.consent(g))).flatten().map_or(-1, i64::from)
    }

    /// Records the player's answer for `group` ("usage" or "crash").
    #[func]
    fn set_consent(group_name: GString, send: bool) {
        if let Some(g) = group(&group_name) {
            with(|t| t.set_consent(g, send, now()));
        }
    }

    /// Adds one event: `event` holds its type `t` and its fields (plain values).
    #[func]
    fn record(event: VarDictionary) {
        let e = Value::Object(crate::card::object(&event));
        with(|t| t.record(e, now()));
    }

    /// What is sent next and the last batch sent, as indented JSON ("Show what is sent").
    #[func]
    fn preview() -> GString {
        GString::from(with(|t| t.preview(now())).unwrap_or_default().as_str())
    }

    /// The install id ("" while neither group is Send).
    #[func]
    fn id() -> GString {
        GString::from(with(|t| t.id(now())).flatten().unwrap_or_default().as_str())
    }

    /// "Delete my data": the server's rows of this install deleted at the next send, a new id made.
    #[func]
    fn delete_remote() {
        with(|t| t.delete_remote(now()));
    }

    /// The game's start event (§2.2): the computer, its graphics card and screens read here; the game gives its
    /// language ("en", "he") and the UI's scale (the window's content scale). Once per run, after the folder is open.
    #[func]
    fn record_start(lang: GString, ui_scale: f64) {
        static ONCE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        if opened().is_none() || ONCE.swap(true, std::sync::atomic::Ordering::Relaxed) {
            return;
        }
        let g = graphics();
        let Some(e) = with(|t| system::start_event(&t.build, &t.version, &lang.to_string(), ui_scale, &g)) else {
            return;
        };
        session().system = Some(SYSTEM.iter().filter_map(|k| Some((k.to_string(), e.get(*k)?.clone()))).collect());
        with(|t| t.record(e, now()));
    }

    /// A flight's loading begins: the settings by name (as for flight_end) and the window's size, kept for a hang.
    #[func]
    fn loading_begin(settings: VarDictionary, win: Vector2i) {
        let settings = collect::settings(&crate::card::object(&settings));
        let win = [win.x as i64, win.y as i64];
        session().loading = Some(Loading { at: Instant::now(), settings, win, frames: VecDeque::new() });
    }

    /// One long loading frame (shared/terrain/terrain_view.gd's `loading: frame` line): its step, its ms, the script's
    /// and the draw's part, and the pipelines compiled in it [draw, specialization, surface]. The last 16 are kept.
    #[func]
    fn loading_frame(step: GString, ms: i64, script: i64, draw: i64, pipes: PackedInt32Array) {
        let mut s = session();
        let Some(l) = s.loading.as_mut() else { return };
        let step = collect::ident(&step.to_string()).unwrap_or_else(|| "other".into());
        let cap = |v: i64| v.clamp(0, 600_000);
        let pipes: Vec<i64> = pipes.as_slice().iter().map(|&p| (p as i64).clamp(0, 1_000_000)).collect();
        if l.frames.len() == 16 {
            l.frames.pop_front();
        }
        l.frames
            .push_back(json!({"step": step, "ms": cap(ms), "script": cap(script), "draw": cap(draw), "pipes": pipes}));
    }

    /// A flight's loading ended after `load_ms`: its frames are measured from now (§2.3).
    #[func]
    fn flight_begin(load_ms: i64) {
        session().flight = Some(Flight::new(load_ms.max(0) as u64));
    }

    /// One frame of the flight under way, its time in ms (real time, not the sim's).
    #[func]
    fn frame(ms: f64) {
        if let Some(f) = session().flight.as_mut() {
            f.frame(ms);
        }
    }

    /// The running mark's sign of life (§2.7), once a minute from the main loop, on every screen.
    #[func]
    fn alive() {
        with(|t| t.mark(now(), false));
    }

    /// The quit has begun: the running mark removed (§2.7). The quit may take seconds more (`workers::drain`), its
    /// window not answering; ended by hand then, the run is no crash.
    #[func]
    fn quitting() {
        with(|t| t.end_run());
    }

    /// Windows only: `window` (the game's HWND) hears that Windows shuts down or signs out, and the run ends cleanly
    /// (Windows ends the process after it; Godot has no notification for it); at the quit it is hidden while the last
    /// jobs end (window.rs). On the main thread, once.
    #[func]
    fn watch_window(window: i64) {
        #[cfg(windows)]
        crate::window::watch(window as isize);
        #[cfg(not(windows))]
        let _ = window;
    }

    /// The flight's end (§2.3): `info` {mission, kind, jet, result: pass, fail, quit, crash or ejected, settings
    /// (the settings by name, Settings.has_setting's); a training flight's `debrief` (its record), left (ended by the
    /// player with nothing failed), ejected, crashed, shot_down: why it was no pass (`Why::sent`)}. Nothing for a flight whose loading never ended.
    #[func]
    fn flight_end(info: VarDictionary) {
        let Some(f) = session().flight.take() else { return };
        let d = Value::Object(crate::card::object(&info));
        let settings = d["settings"].as_object().cloned().unwrap_or_default();
        let is = |k: &str| d[k] == true;
        let end =
            Ended { left: is("left"), ejected: is("ejected"), crashed: is("crashed"), shot_down: is("shot_down") };
        let why = d.get("debrief").and_then(|r| Why::sent(r, end));
        let fi = FlightInfo {
            mission: d["mission"].as_f64().unwrap_or(0.0) as i64,
            kind: d["kind"].as_str().unwrap_or(""),
            jet: d["jet"].as_str().unwrap_or(""),
            result: d["result"].as_str().unwrap_or("quit"),
            why: why.map(|(w, item)| (w.id(), item)),
            settings: &settings,
        };
        if let Some(e) = f.event(&fi) {
            with(|t| t.record(e, now()));
        }
    }

    /// A front-end screen opened (§2.4), by its fixed name; recorded once, at the game's end.
    #[func]
    fn screen(name: GString) {
        if let Some(n) = collect::ident(&name.to_string()) {
            *session().screens.entry(n).or_default() += 1;
        }
    }

    /// A campaign day's end (§2.5): `result` day_done, day_failed or left.
    #[func]
    fn campaign(id: GString, day: i64, result: GString) {
        if let Some(e) = collect::campaign(&id.to_string(), day, &result.to_string()) {
            with(|t| t.record(e, now()));
        }
    }

    /// A crash the game sees (§2.7): `kind` "crash_page" (`what` its line, never sent: its fixed reason is, or the
    /// place in the source of `source`, the logged error's `file:line`, "" none) or "hang" (`what` a fixed reason,
    /// hang() has the details); `step` the loading step ("" none). Callable from any thread.
    #[func]
    fn crash(kind: GString, what: GString, step: GString, source: GString) {
        let (kind, what, step) = (kind.to_string(), what.to_string(), step.to_string());
        let place = if kind == "crash_page" { collect::crash_where(&what, &source.to_string()) } else { what };
        let e = collect::crash(
            &kind,
            Some(&place),
            Some(&step).filter(|s| !s.is_empty()).map(|s| s.as_str()),
            &[],
            minutes_in(),
        );
        // The folder's clone: the watchdog's thread never waits on a main thread stuck inside `with`.
        if let Some(t) = opened() {
            t.record(e, now());
            t.mark(now(), true);
        }
    }

    /// The watchdog's hang (§2.7, shared/util/timed_log.gd), from its own thread: `step` the loading step ("" none),
    /// no frame for `no_frame_ms`, the step under way for `step_ms`; `native` the main thread's part of macOS
    /// `sample`'s call graph ("" elsewhere). With them: the last loading's settings, window and long frames, and the
    /// start's system fields. Nothing waits on a lock the stuck main thread may hold.
    #[func]
    fn hang(step: GString, no_frame_ms: i64, step_ms: i64, native: GString) {
        let Some(t) = opened() else { return };
        let step = step.to_string();
        let e =
            collect::crash("hang", Some("no_frame"), Some(step.as_str()).filter(|s| !s.is_empty()), &[], minutes_in());
        let mut d = Map::new();
        d.insert("no_frame_s".into(), json!(no_frame_ms.max(0) / 1000));
        if let Ok(s) = SESSION.try_lock() {
            d.extend(s.system.clone().unwrap_or_default());
            if let Some(l) = &s.loading {
                d.insert("settings".into(), Value::Object(l.settings.clone()));
                d.insert("win".into(), json!(l.win));
                if !step.is_empty() {
                    d.insert("step_s".into(), json!(step_ms.max(0) / 1000));
                    d.insert("load_s".into(), json!(l.at.elapsed().as_secs()));
                    d.insert("frames".into(), Value::Array(l.frames.iter().cloned().collect()));
                }
            }
        }
        let native = collect::native_path(&native.to_string());
        if !native.is_empty() {
            d.insert("native".into(), json!(native));
        }
        t.record(collect::hang(e, d), now());
        t.mark(now(), true);
    }
}
