//! `IafTraining`: Modern IAF's training scorer (`iaf_tools::training`, modern-iaf/docs/training.md) for the game: the
//! live check that ends a training run at once on a fail, and the score at its end on the flight's recording.

use godot::prelude::*;
use iaf_tools::training::{self, Now, Watch, Why};
use iaf_tools::{calls, course};
use std::path::Path;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafTraining {
    watch: Option<Watch>,
    /// The live check's fail reason, once it found one.
    failed: Option<Why>,
    /// The run in the game (`training::Run`): its phase, the score's clock, failed scores in a row.
    run: training::Run,
}

#[godot_api]
impl IafTraining {
    /// Opens the run of the readable mission file `mission` with the airbase files in `airbases` (absolute paths):
    /// its rules and its base's pavement. "" when opened, else the error.
    #[func]
    fn open(&mut self, mission: GString, airbases: GString) -> GString {
        match Watch::open(Path::new(&mission.to_string()), Path::new(&airbases.to_string())) {
            Ok(w) => {
                self.watch = Some(w);
                GString::new()
            }
            Err(e) => GString::from(format!("{e:#}").as_str()),
        }
    }

    /// A start-up step's fault as the run counts it (`training::Watch::step_fault`): "" when the lesson asks for it now
    /// (the shutdown of a lesson that teaches it, `current` the card's item to do now; `fire`: after an engine fire), else `fault`.
    #[func]
    fn step_fault(&self, step: GString, fault: GString, current: GString, fire: bool) -> GString {
        let f = fault.to_string();
        let out =
            self.watch.as_ref().map_or(f.as_str(), |w| w.step_fault(&step.to_string(), &f, &current.to_string(), fire));
        GString::from(out)
    }

    /// A ground lesson's spot: the jet within this of where it started is on it, m (`training::PARKED_M`).
    #[func]
    fn parked_m() -> f64 {
        training::PARKED_M
    }

    /// How long a fail shows its reason before the debrief, s (the rules' `end_hold_s`).
    #[func]
    fn end_hold_s(&self) -> f64 {
        self.watch.as_ref().map_or(0.0, |w| w.rules.end_hold_s)
    }

    /// This frame's fail reason id ("ejected", a checklist fault, "crash", "damage", "off_pavement", "wrong_runway"
    /// (the roll on another runway end), a phase without the tower's clearance: "no_start_clearance" …), "" while
    /// nothing failed: `now` = {on_ground, x, y (the jet's centre in the engine frame, m), crashed, damage (0..1),
    /// ejected, fault (a start-up checklist step's fault id, IafFlight.start_step), rpm (%), speed_kt, heading (deg,
    /// the engine frame's), answers (the tower's answer templates so far), hot (the flight started with the engine
    /// running), heard (instructor_calls.gd heard)}. The first reason sticks.
    #[func]
    fn check(&mut self, now: VarDictionary) -> GString {
        let n = now_of(&now);
        if self.failed.is_none() {
            self.failed = self.watch.as_mut().and_then(|w| w.check(&n));
        }
        GString::from(self.failed.map_or("", Why::id))
    }

    /// The run's fail reason (`training::Run::why`), "" while none.
    #[func]
    fn run_why(&self) -> GString {
        self.run.why().into()
    }

    /// The live check found `why` ("" none): the run, not yet failing or scored, ends now (`training::Run::fail`).
    #[func]
    fn run_fail(&mut self, why: GString) {
        self.run.fail(&why.to_string());
    }

    /// A flying run's frame at `t` (the recording's s), `ready` its end reached or past its budget: true when it is
    /// scored now (`training::Run::tick`).
    #[func]
    fn run_tick(&mut self, t: f64, ready: bool) -> bool {
        self.run.tick(t, ready)
    }

    /// An ending run's score is due at `t` (`now`: at once): true when it is scored now (`training::Run::due`).
    #[func]
    fn run_due(&mut self, t: f64, now: bool) -> bool {
        self.run.due(t, now)
    }

    /// A score came out: the failures in a row start again.
    #[func]
    fn run_scored(&mut self) {
        self.run.scored();
    }

    /// A score failed: true when the run ends now, failed with "no_score" (`training::SCORE_TRIES` in a row).
    #[func]
    fn run_score_failed(&mut self) -> bool {
        self.run.score_failed()
    }

    /// The failed scores in a row.
    #[func]
    fn run_fails(&self) -> i64 {
        self.run.fails().into()
    }

    /// The run scored: passed, or failed with the debrief at `end_at` (sim s; INF none).
    #[func]
    fn run_finish(&mut self, pass: bool, end_at: f64) {
        self.run.finish(pass, end_at);
    }

    /// Scored (passed or failed).
    #[func]
    fn run_finished(&self) -> bool {
        self.run.finished()
    }

    /// When a failed run opens the debrief (sim s), INF none.
    #[func]
    fn run_end_at(&self) -> f64 {
        self.run.end_at()
    }

    /// The debrief opened: no second end.
    #[func]
    fn run_ended(&mut self) {
        self.run.ended();
    }

    /// The runway end the jet is lined up on when it is not the mission's ("07L"; `training::Watch::wrong_runway`),
    /// "" otherwise: `now` as check's.
    #[func]
    fn wrong_runway(&self, now: VarDictionary) -> GString {
        let w = self.watch.as_ref().and_then(|w| w.wrong_runway(&now_of(&now)));
        GString::from(w.unwrap_or_default().as_str())
    }

    /// The mission's runway end ("25R", the airbase file's designator), "" for none.
    #[func]
    fn runway(&self) -> GString {
        GString::from(self.watch.as_ref().map_or("", |w| w.runway_designator()))
    }

    /// The radio menu's calls, in menu order (`training::radio_calls`: "startup", "taxi", "lineup", "takeoff" on the
    /// ground, `training::AIR_CALLS` in the air): `now` as next_call's.
    #[func]
    fn radio_calls(now: VarDictionary) -> PackedStringArray {
        training::radio_calls(&radio_now(&now)).into_iter().map(GString::from).collect()
    }

    /// The tower's answer template to the overhead pattern's call `id` (`training::pattern_answer`: "initial",
    /// "break", "downwind", "final_stop", "final_touch_go", "final_low", "go_around"), "" for another call.
    #[func]
    fn pattern_answer(id: GString, gear_down: bool, runway_clear: bool) -> GString {
        GString::from(training::pattern_answer(&id.to_string(), gear_down, runway_clear).unwrap_or(""))
    }

    /// The call the moment expects next ("" none; `training::next_call`), marked in the menu: `now` = {on_ground,
    /// engine_on, avionics, lineup_m (to the near tower's lineup point; absent near no tower), hold_m (its holding
    /// point's distance to it; absent: HOLDING_POINT_M), answers (the tower's answer templates so far), hot (a ground
    /// start with the engine running)}.
    #[func]
    fn next_call(now: VarDictionary) -> GString {
        GString::from(training::next_call(&radio_now(&now)).unwrap_or(""))
    }

    /// The ground call `id` needs first while its clearance is missing ("taxi" before "lineup" …;
    /// `training::missing_before`), "" none: `answers` the tower's answer templates so far, `hot` a start with the
    /// engine running.
    #[func]
    fn missing_before(id: GString, answers: PackedStringArray, hot: bool) -> GString {
        let a: Vec<String> = answers.as_slice().iter().map(|s| s.to_string()).collect();
        GString::from(training::missing_before(&id.to_string(), &a, hot).unwrap_or(""))
    }

    /// The debrief string `id` in `lang` ("en" / "he"; a checklist fault for the card), "" when unknown.
    #[func]
    fn text(id: GString, lang: GString) -> GString {
        GString::from(training::text(&id.to_string(), &lang.to_string()))
    }

    /// The debrief record (training.md §4) of the recording `flight` against the readable mission file `mission`
    /// with the airbase files in `airbases` (absolute paths), as JSON text; `{"error": …}` when it cannot be scored.
    /// A live check's fail comes first.
    #[func]
    fn score(&self, flight: GString, mission: GString, airbases: GString) -> GString {
        let p = |s: &GString| s.to_string();
        let out = match training::score_files(Path::new(&p(&flight)), Path::new(&p(&mission)), Path::new(&p(&airbases)))
        {
            Ok(mut d) => {
                if let Some(r) = self.failed {
                    d.fail_first(r);
                }
                d.to_json()
            }
            Err(e) => serde_json::json!({ "error": format!("{e:#}") }),
        };
        GString::from(out.to_string().as_str())
    }

    /// Jet `jet`'s training course as JSON text (`course::Course::to_json`, modern-iaf/docs/training.md §13): its
    /// phases and lessons with their graded items and standards; "null" for a jet without a course.
    #[func]
    fn course(jet: GString) -> GString {
        let v = course::course().to_json(&jet.to_string()).unwrap_or_default();
        GString::from(v.to_string().as_str())
    }

    /// Lesson `lesson` (its key) is a check ride (`course::Course::is_check_ride`): no calls, no highlights.
    #[func]
    fn is_check_ride(lesson: GString) -> bool {
        course::course().is_check_ride(&lesson.to_string())
    }

    /// The unannounced emergency of the check ride `lesson` (its key) in jet `jet` as JSON text, `{"id", "at", "after_s"}`
    /// (`course::Course::check_ride_emergency`; `seed` makes the pick), "null" for none.
    #[func]
    fn check_ride_emergency(jet: GString, lesson: GString, seed: i64) -> GString {
        let e = course::course().check_ride_emergency(&jet.to_string(), &lesson.to_string(), seed as u64);
        let v = e.map_or(serde_json::Value::Null, |(id, at, t)| serde_json::json!({"id": id, "at": at, "after_s": t}));
        GString::from(v.to_string().as_str())
    }

    /// The debrief's view of the recording `flight` (`training::track_files`; its roll on the take-off runway of the
    /// readable mission file `mission`, the airbase files in `airbases`; absolute paths) as JSON text (`Track::to_json`),
    /// `{"error": …}` when the recording cannot be read.
    #[func]
    fn track(flight: GString, mission: GString, airbases: GString) -> GString {
        let p = |s: &GString| s.to_string();
        let out = match training::track_files(Path::new(&p(&flight)), Path::new(&p(&mission)), Path::new(&p(&airbases)))
        {
            Ok(t) => t.to_json(),
            Err(e) => serde_json::json!({ "error": format!("{e:#}") }),
        };
        GString::from(out.to_string().as_str())
    }
}

/// `now[key]`, a PackedStringArray, as strings.
fn list(now: &VarDictionary, key: &str) -> Vec<String> {
    now.get(key)
        .and_then(|v| v.try_to::<PackedStringArray>().ok())
        .map_or(vec![], |a| a.as_slice().iter().map(|s| s.to_string()).collect())
}

/// A frame of the run (`check`'s `now`).
fn now_of(now: &VarDictionary) -> Now {
    let f = |k: &str| now.get(k).and_then(|v| v.try_to::<f64>().ok()).unwrap_or(0.0);
    let b = |k: &str| now.get(k).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
    let heard = now.get("heard").and_then(|v| v.try_to::<VarDictionary>().ok()).unwrap_or_default();
    Now {
        on_ground: b("on_ground"),
        x: f("x"),
        y: f("y"),
        crashed: b("crashed"),
        damage: f("damage"),
        ejected: b("ejected"),
        fault: now.get("fault").map(|v| v.to_string()).and_then(|f| Why::of(&f)),
        rpm: f("rpm"),
        speed_kt: f("speed_kt"),
        heading: f("heading"),
        cleared: training::Cleared::of(&list(now, "answers"), b("hot")),
        warned: training::WARNINGS.map(|(_, call)| heard.get(call).and_then(|v| v.try_to::<f64>().ok())),
    }
}

/// The radio menu's moment (`radio_calls`' `now`).
fn radio_now(now: &VarDictionary) -> training::RadioNow {
    let b = |k: &str| now.get(k).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
    training::RadioNow {
        on_ground: b("on_ground"),
        engine_on: b("engine_on"),
        avionics: b("avionics"),
        hot: b("hot"),
        lineup_m: now.get("lineup_m").and_then(|v| v.try_to::<f64>().ok()).unwrap_or(f64::INFINITY),
        hold_m: now.get("hold_m").and_then(|v| v.try_to::<f64>().ok()).unwrap_or(training::HOLDING_POINT_M),
        answers: list(now, "answers"),
    }
}

/// `IafCalls`: the instructor's calls of a lesson in flight (`iaf_tools::calls`, modern-iaf/docs/training.md §17).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafCalls {
    calls: Option<calls::Calls>,
}

#[godot_api]
impl IafCalls {
    /// Opens lesson `lesson`'s calls in jet `jet` at the jet's home base (the airbase files in `airbases`, an absolute
    /// path), from runway end `runway` ("" the base's main end); `startup_known`: the pilot passed phase 1, so the
    /// start-up calls are left out. "" when opened, else the error.
    #[func]
    fn open(
        &mut self,
        lesson: GString,
        jet: GString,
        airbases: GString,
        runway: GString,
        startup_known: bool,
    ) -> GString {
        let run = || -> anyhow::Result<calls::Calls> {
            let bases = iaf_tools::sim_bases::load(Path::new(&airbases.to_string()))?;
            let jet = jet.to_string();
            let name = course::course().jets.get(&jet).and_then(|j| j["base"].as_str()).unwrap_or("").to_string();
            let base = iaf_tools::sim_bases::by_name(&bases, &name)
                .ok_or_else(|| anyhow::anyhow!("calls: {jet} has no home base"))?;
            calls::Calls::open(&lesson.to_string(), &jet, base, &runway.to_string(), startup_known)
        };
        match run() {
            Ok(c) => {
                self.calls = Some(c);
                GString::new()
            }
            Err(e) => GString::from(format!("{e:#}").as_str()),
        }
    }

    /// The lines to say this frame, in order, each {call, file, en, he}: `now` = {on_ground, x, y (the engine frame,
    /// m), alt_ft, speed_kt, heading (deg), roll (deg), vs_fpm, rpm (%), ins_aligned, engine_on, power (0 none, 1 the
    /// battery, 2 the displays), items (the card's items ticked), answers (the tower's answer templates), hot (the
    /// flight started with the engine running), called (the radio calls made), aoa (deg), g, failures (the failures
    /// on, the engine fire while it burns), in_slot, flight_joined, flight_landed, lead_orders (the player's flight:
    /// ai_flights.gd flight_facts), tanker (the tanker's events for the jet: tanker.gd player_events), route (the
    /// steerpoints, PackedVector2Array in the engine frame)}.
    #[func]
    fn tick(&mut self, now: VarDictionary) -> VarArray {
        let f = |k: &str| now.get(k).and_then(|v| v.try_to::<f64>().ok()).unwrap_or(0.0);
        let b = |k: &str| now.get(k).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
        let n = calls::Now {
            on_ground: b("on_ground"),
            x: f("x"),
            y: f("y"),
            alt_ft: f("alt_ft"),
            speed_kt: f("speed_kt"),
            heading: f("heading"),
            roll: f("roll"),
            vs_fpm: f("vs_fpm"),
            rpm: f("rpm"),
            ins_aligned: b("ins_aligned"),
            engine_on: b("engine_on"),
            power: now.get("power").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0),
            items: list(&now, "items"),
            cleared: training::Cleared::of(&list(&now, "answers"), b("hot")),
            called: list(&now, "called"),
            aoa: f("aoa"),
            g: f("g"),
            failures: list(&now, "failures"),
            in_slot: b("in_slot"),
            flight_joined: b("flight_joined"),
            flight_landed: b("flight_landed"),
            lead_orders: list(&now, "lead_orders"),
            tanker: list(&now, "tanker"),
            route: now
                .get("route")
                .and_then(|v| v.try_to::<PackedVector2Array>().ok())
                .map_or(vec![], |a| a.as_slice().iter().map(|p| [f64::from(p.x), f64::from(p.y)]).collect()),
            fight: now.get("fight").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0),
            kills: now.get("kills").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0),
        };
        let mut out = VarArray::new();
        for s in self.calls.as_mut().map_or(vec![], |c| c.tick(&n)) {
            let d = vdict! {
                "call" => s.call.as_str(), "file" => s.file.as_str(), "en" => s.en.as_str(), "he" => s.he.as_str(),
                "he_f" => s.he_f.as_str()
            };
            out.push(&d.to_variant());
        }
        out
    }

    /// The lesson of course jet `jet` that the readable mission `mission` flies (course.json's `missions`), "" none.
    #[func]
    fn lesson_of(jet: GString, mission: GString) -> GString {
        course::course().lesson_of(&jet.to_string(), &mission.to_string()).unwrap_or_default().as_str().into()
    }

    /// The runway end the calls name ("25R"), "" before `open`.
    #[func]
    fn runway(&self) -> GString {
        self.calls.as_ref().map_or("", |c| c.runway()).into()
    }

    /// The engine-frame point `along` m from the runway's threshold and `right` m to its right, with the base's
    /// elevation (ft): Vector3(x, y, elevation_ft); and the runway's heading (`runway_heading`). For a scripted flight.
    #[func]
    fn place(&self, along: f64, right: f64) -> Vector3 {
        self.calls.as_ref().map_or(Vector3::ZERO, |c| {
            let (p, e, _) = c.place(along, right);
            Vector3::new(p[0] as f32, p[1] as f32, e as f32)
        })
    }

    /// The heading of the runway in use, deg.
    #[func]
    fn runway_heading(&self) -> f64 {
        self.calls.as_ref().map_or(0.0, |c| c.place(0.0, 0.0).2)
    }

    /// The calls not said yet, by id.
    #[func]
    fn left(&self) -> PackedStringArray {
        self.calls.as_ref().map_or(vec![], |c| c.left()).iter().map(|s| GString::from(*s)).collect()
    }
}

/// `IafWso`: the F-15I WSO's calls (`iaf_tools::calls::Wso`, modern-iaf/docs/research/f15i.md §3.3).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafWso {
    wso: calls::Wso,
}

#[godot_api]
impl IafWso {
    /// The calls of this frame, the most urgent first, each {template, keys, urgent, timely}: `now` = {now (s),
    /// contacts, spikes, muds, missiles (each a PackedFloat64Array of id, bearing pairs: degrees off the nose, right
    /// +), to_release (s, absent: none), in_range, released}.
    #[func]
    fn tick(&mut self, now: VarDictionary) -> VarArray {
        let pairs = |k: &str| -> Vec<(i64, f64)> {
            let a = now.get(k).and_then(|v| v.try_to::<PackedFloat64Array>().ok()).unwrap_or_default();
            a.as_slice().as_chunks::<2>().0.iter().map(|&[id, b]| (id as i64, b)).collect()
        };
        let b = |k: &str| now.get(k).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
        let s = calls::WsoNow {
            now: now.get("now").and_then(|v| v.try_to::<f64>().ok()).unwrap_or(0.0),
            contacts: pairs("contacts"),
            spikes: pairs("spikes"),
            muds: pairs("muds"),
            missiles: pairs("missiles"),
            to_release: now.get("to_release").and_then(|v| v.try_to::<f64>().ok()),
            in_range: b("in_range"),
            released: b("released"),
        };
        self.wso
            .tick(&s)
            .into_iter()
            .map(|c| {
                let keys: PackedStringArray = c.keys.iter().map(|k| GString::from(k.as_str())).collect();
                vdict! {
                    "template" => c.template,
                    "keys" => &keys,
                    "urgent" => c.urgent,
                    "timely" => c.timely,
                }
                .to_variant()
            })
            .collect()
    }
}
