//! `IafTelemetry`: Modern IAF's telemetry for the game (`iaf_telemetry`, modern-iaf/docs/telemetry-plan.md §6). The
//! game opens one folder at start (`open`); every other call works on it and does nothing before it.

use godot::prelude::*;
use iaf_telemetry::{Group, Telemetry, now};
use serde_json::Value;
use std::sync::Mutex;

static OPEN: Mutex<Option<Telemetry>> = Mutex::new(None);

fn with<T>(f: impl FnOnce(&Telemetry) -> T) -> Option<T> {
    OPEN.lock().unwrap_or_else(|e| e.into_inner()).as_ref().map(f)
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
    /// Opens the telemetry folder `dir` (absolute) for the game of version `version` (Settings.version()) and
    /// starts the sender when the run may send (iaf_telemetry::may_send) and an endpoint is set. True when it sends.
    #[func]
    fn open(dir: GString, version: GString) -> bool {
        let t = Telemetry::new(dir.to_string(), env!("IAF_GIT_COMMIT"), &version.to_string());
        // Not in the editor: it reloads the library, which only the game pins (workers.rs).
        let sends = !godot::classes::Engine::singleton().is_editor_hint() && t.start_sender();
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
}
