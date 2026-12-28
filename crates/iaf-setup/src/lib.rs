//! The setup pipeline (docs/setup.md): from the player's own CDs to everything the game reads under `assets/`,
//! in-process. `plan` lists the steps with what each waits for; `run` runs them as a
//! dependency graph (independent steps at once), skips the steps whose stamp is unchanged, and reports per step.

use std::collections::HashMap;
#[cfg(test)]
use std::path::Path;
use std::path::PathBuf;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;

use anyhow::Result;
use iaf_tools::progress::Progress;

mod bodies;
mod checks;
mod guides;
mod saved;
mod sim;
mod stamp;
mod steps;
pub mod update;

pub use checks::{CdKind, PackInfo, Tools, check_cd, check_pack, check_patch, scan, tools};
pub use guides::{Game, Options as GuideOptions, Part as GuidePart, make as make_guides};
pub use saved::{from_json, inputs_file, load_inputs, save_inputs, to_json};
pub use sim::{
    DEFAULT_OFF, Ground, IRAN, Optional, SimCtx, SimInputs, SimSizes, THEATRE, save_sim_excluded, sim_adopt,
    sim_excluded, sim_expected, sim_ground, sim_optional, sim_plan, sim_preview, sim_remove, sim_run, sim_sizes,
    sim_terrain_fetch, survey_sheets,
};
pub use steps::{
    COCKPITS, KEPT, OUTPUTS, SIM_CONVERTED, disk_bytes, imagery_stale, photo_size, scenery_download, uninstall,
};

/// The Hebrew content: the Hebrew retail CD (everything translated), or the preflight.us packs.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub enum Hebrew {
    #[default]
    None,
    Cd(PathBuf),
    Packs {
        brief: Option<PathBuf>,
        menu: Option<PathBuf>,
    },
}

/// Modern terrain imagery (docs/imagery.md).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Imagery {
    /// ESA WorldCover 2021 Sentinel-2 outside Israel (GDAL range reads over the network).
    Sentinel2,
    /// The Survey of Israel 2015 sheets, downloaded then converted; `bases`: only the sheets around the airbases.
    Mapi2015 { bases: bool },
}

/// What the player gives setup.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Inputs {
    /// The English CD image (required).
    pub cd: PathBuf,
    /// The official v1.1 patch (self-extractor, `iafp1_1.exe` or a bare patch).
    pub patch: Option<PathBuf>,
    pub hebrew: Hebrew,
    pub imagery: Vec<Imagery>,
    /// Convert again the imagery units made under older rules, in the layers on disk not chosen above (after a
    /// restore from a mirror; `iaf-imagery --stale`).
    pub refresh: bool,
    /// Render the pilot guides (needs a display; the renderer is `Ctx::guides`).
    pub guides: bool,
    /// Scenery: buildings and trees over the Survey 2 m layer (docs/scenery.md; `scenery_download` has the size).
    pub scenery: bool,
    /// Which of the scenery's kinds to download and make (both, buildings only, trees only).
    pub scenery_kinds: iaf_tools::scenery::Kinds,
}

/// One step of the plan.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Step {
    pub id: &'static str,
    pub title: &'static str,
    /// A failure stops the setup (an optional step's failure only blocks what waits for it).
    pub required: bool,
    /// The steps whose output this one reads.
    pub after: Vec<&'static str>,
}

/// The steps for `inputs`.
pub fn plan(inputs: &Inputs) -> Vec<Step> {
    let mut v = Vec::new();
    let mut add =
        |id, title, required, after: &[&'static str]| v.push(Step { id, title, required, after: after.to_vec() });
    add("extract", "extracting the original install from the CD image", true, &[]);
    let base: &'static str = if inputs.patch.is_some() {
        add("patch", "v1.1 patch (the v1.0 originals are kept in assets/v1.0)", true, &["extract"]);
        "patch"
    } else {
        "extract"
    };
    let he = inputs.hebrew != Hebrew::None;
    let he_menu = matches!(&inputs.hebrew, Hebrew::Cd(_) | Hebrew::Packs { menu: Some(_), .. });
    add("fonts", "original HUD / MFD fonts", true, &[base]);
    add("cockpits", "cockpits (art and layout, every aircraft)", true, &[base]);
    if he {
        add("hebrew", "Hebrew briefings and menus", true, &[base]);
    }
    let with_he: &[&'static str] = if he { &[base, "hebrew"] } else { &[base] };
    add("briefings", "briefings (English + Hebrew when given)", true, with_he);
    add("reference", "Reference screen (records, descriptions, pictures)", true, &[base]);
    add("menu", "front-end menus (screens, strings, art, fonts)", true, &[base]);
    if he_menu {
        add("menu_he", "front-end menus in Hebrew", true, &[base, "hebrew"]);
    }
    add("keys", "key table (default keys from the exe + keys.trx labels)", true, with_he);
    add("missions", "missions (all .mis + object database -> JSON, mission list)", true, &[base]);
    add("aircraft", "aircraft: every plane's model and descriptor", true, &["missions"]);
    add("objects", "mission object models", true, &["missions"]);
    add("theatre", "terrain: every level and inset of map.ptt as a node quadtree", true, &[base]);
    add("airbases", "airbases: runways, taxi paths and paved surface", true, &["theatre"]);
    add(
        "extras",
        "extras: the OpenStreetMap TSD map, RWR symbols and ADI ball of Modern IAF's data (Extras options)",
        true,
        &[base],
    );
    add("icon", "icon (the original icon from iafjets.exe)", true, &[base]);
    add("launcher", "desktop launcher", false, &["icon"]);
    add(
        "textures",
        "textures: ambientCG CC0 materials for Ground textures and Model detail (download, about 497 MB)",
        false,
        &[],
    );
    add(
        "models",
        "detailed F-15 and F-15I: FlightGear F-15C/D by Enrique Laso, Richard Harrison, GeneB (GPL-2.0-only; download about 20 MB)",
        false,
        &["aircraft"],
    );
    // After models too: the F-15I's front view is made there; models is optional, so its failure only leaves the
    // F-15I's art out (run_graph).
    add(
        "arm",
        "extra planes' arming art",
        true,
        if he_menu { &["menu", "menu_he", "models"] } else { &["menu", "models"] },
    );
    let mut last: Vec<&'static str> = Vec::new();
    for im in &inputs.imagery {
        match im {
            Imagery::Sentinel2 => {
                add("sentinel2", "imagery: Sentinel-2 outside Israel (ESA WorldCover 2021)", false, &["airbases"]);
                last.push("sentinel2");
            }
            Imagery::Mapi2015 { .. } => {
                add("mapi2015-fetch", "imagery: Survey of Israel 2015 2 m sheets (data.gov.il)", false, &[]);
                add("mapi2015", "imagery: Survey of Israel 2015 2 m layer", false, &["airbases", "mapi2015-fetch"]);
                last.push("mapi2015");
            }
        }
    }
    if inputs.scenery {
        let k = inputs.scenery_kinds;
        let (fetch, make) = match (k.buildings, k.trees) {
            (true, false) => (
                "scenery: sources (OpenStreetMap, Microsoft footprints, GHSL heights; download, about 1449 MB)",
                "scenery: buildings over the Survey 2 m layer and the rest of the theatre",
            ),
            (false, true) => (
                "scenery: sources (OpenStreetMap, ETH canopy; download, about 927 MB)",
                "scenery: trees over the Survey 2 m layer and the rest of the theatre",
            ),
            _ => (
                "scenery: sources (OpenStreetMap, Microsoft footprints, GHSL heights, ETH canopy; download, about 1449 MB)",
                "scenery: buildings and trees over the Survey 2 m layer and the rest of the theatre",
            ),
        };
        add("scenery-fetch", fetch, false, &[]);
        // Beside the photos: the roads read none of them.
        add(
            "roads",
            "roads: the theatre's roads and railways (OpenStreetMap)",
            false,
            &["scenery-fetch", "missions", "airbases"],
        );
        // After Sentinel-2 when it is made: the theatre's cells stand where it shows (docs/scenery.md §1.7).
        add("scenery", make, false, &["mapi2015", "sentinel2", "scenery-fetch", "missions", "objects", "airbases"]);
    }
    if inputs.refresh {
        add("imagery-refresh", "imagery: convert again what older rules made", false, &["airbases"]);
        last.push("imagery-refresh");
    }
    // After every step that writes colour tiles; tiles added later (imagery) are picked up on the next run.
    let mut after = vec!["theatre"];
    after.extend(&last);
    add("bc1", "terrain: colour tiles pre-compressed (BC1 with mipmaps, docs/rendering.md §1.5)", false, &after);
    if inputs.guides {
        // Every step that writes a file the pictures' stamps list (`guides::shown`): one half written would be in them.
        let mut after = vec![
            "fonts",
            "cockpits",
            "briefings",
            "reference",
            "menu",
            "arm",
            "keys",
            "aircraft",
            "objects",
            "airbases",
            "extras",
            "icon",
        ];
        after.extend(last);
        add("guide-shots", "pilot guides: pictures by day", false, &after);
        // The city lights in the night pictures are the scenery's last output.
        add("guides", "pilot guides: pictures by night, PDFs", false, &["guide-shots", "scenery"]);
    }
    v
}

/// The steps `ids` of `steps` and every step they wait for (a shorter run, e.g. for a test), in `steps`' order.
pub fn only(steps: &[Step], ids: &[&str]) -> Vec<Step> {
    let mut want: Vec<&str> = ids.to_vec();
    let mut k = 0;
    while k < want.len() {
        if let Some(s) = steps.iter().find(|s| s.id == want[k]) {
            for a in &s.after {
                if !want.contains(a) {
                    want.push(a);
                }
            }
        }
        k += 1;
    }
    steps.iter().filter(|s| want.contains(&s.id)).cloned().collect()
}

/// A stamp's lines for the steps `after` names: each one's id and the CRC-32 of its stamp text in `done` ("none"
/// before it ran), so a dependency's change runs the step again. The Survey's sheets leave no line: the terrain waits
/// for them, and its own stamp lists the sheets on disk.
fn after_lines(after: &[&'static str], done: &HashMap<&'static str, String>) -> String {
    let crc = |a| crc32fast::hash(done.get(a).map_or("none", String::as_str).as_bytes());
    after.iter().filter(|a| **a != sim::SURVEY_FETCH).map(|a| format!("after {a} {:08x}\n", crc(a))).collect()
}

/// A step's state as `run` reports it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum State {
    Waiting,
    Running,
    /// Its stamp matched: nothing to do.
    UpToDate,
    Done,
    /// Not run, and why (e.g. no display for the guides).
    Skipped(String),
    Failed(String),
    /// A step it waits for failed or was cancelled.
    Blocked,
    Cancelled,
}

impl State {
    fn ok(&self) -> bool {
        matches!(self, State::UpToDate | State::Done | State::Skipped(_))
    }
    fn finished(&self) -> bool {
        !matches!(self, State::Waiting | State::Running)
    }
}

/// Where `run` reports: each step's state changes, log lines and fraction done. Called from the step threads.
pub trait Events: Sync {
    fn state(&self, step: &Step, state: &State);
    fn log(&self, step: &Step, line: &str);
    /// A line for the player beside the running step (`Progress::notice`).
    fn notice(&self, step: &Step, line: &str) {
        self.log(step, line);
    }
    fn fraction(&self, _step: &Step, _f: f32) {}
}

/// The command lines' `Events` (`iaf-setup`, `iaf-sim`): each step's start, end state and log lines on stdout.
pub struct Print;

impl Events for Print {
    fn state(&self, step: &Step, state: &State) {
        match state {
            State::Waiting => {}
            State::Running => println!("==> {}", step.title),
            s => println!("    {}: {s:?}", step.id),
        }
    }
    fn log(&self, step: &Step, line: &str) {
        println!("[{}] {line}", step.id);
    }
}

/// A step's own `Progress` (the converters' sink), forwarding to `Events`.
struct StepProgress<'a> {
    step: &'a Step,
    events: &'a dyn Events,
}

impl Progress for StepProgress<'_> {
    fn log(&self, line: &str) {
        self.events.log(self.step, line);
    }
    fn notice(&self, line: &str) {
        self.events.notice(self.step, line);
    }
    fn fraction(&self, f: f32) {
        self.events.fraction(self.step, f);
    }
}

/// Makes a part of the pilot guides (`make_guides` with the game to render with: the wizard's own, the CLI's checkout Godot).
pub type GuidesFn<'a> = dyn Fn(GuidePart, &dyn Progress, &AtomicBool) -> Result<()> + Sync + 'a;

/// Everything a run needs besides the plan.
pub struct Ctx<'a> {
    /// The assets folder (`<repo>/assets` normally).
    pub assets: PathBuf,
    /// The repo checkout (shared/extra/planes, tools/install-launcher.sh, tools/imagery).
    pub repo: PathBuf,
    pub inputs: Inputs,
    pub guides: Option<&'a GuidesFn<'a>>,
}

/// What a step body did.
pub(crate) enum Outcome {
    Done,
    UpToDate,
    Skipped(String),
}

/// One step of a running setup, for [`time_left`].
pub struct Pace {
    /// Ended (done, up to date, skipped, failed…).
    pub finished: bool,
    pub fraction: f32,
    /// Its seconds as measured on an earlier run (0: up to date), `None` never measured.
    pub expected: Option<f64>,
}

/// The whole run's time left (the wizard's "all steps").
#[derive(Debug, PartialEq)]
pub enum Left {
    /// From the measured durations of the steps still to finish.
    Secs(f64),
    /// A step still to finish was never measured: step `.0` of `.1` instead of a guess.
    Step(usize, usize),
}

/// [`Left`] for `steps`: each unfinished step's measured seconds times the part it has still to do.
// ponytail: a plain sum, while independent steps run at once; the terrain step is nearly all of the time, so the
// overlap is small. Upgrade: the longest path through the plan's graph.
pub fn time_left(steps: &[Pace]) -> Left {
    let open: Vec<&Pace> = steps.iter().filter(|p| !p.finished).collect();
    match open.iter().map(|p| p.expected.map(|e| e * f64::from(1.0 - p.fraction))).sum::<Option<f64>>() {
        Some(s) => Left::Secs(s),
        None => Left::Step((steps.len() - open.len() + 1).min(steps.len()), steps.len()),
    }
}

/// Runs `steps` (from `plan`) as a dependency graph: a step starts once every step it waits for is done or up to date;
/// independent steps run at once; a required step waits for an optional one to end, not to succeed (an optional
/// step's failure stops only itself and the optional steps after it), and so do the guides for the scenery and
/// for a picture by day that failed. A step whose stamp matches is up to date unless `redo(id)` (redo all: `&|_| true`). A required step's failure
/// sets `cancel` (the other running steps stop at their next item); setting `cancel` stops the run the same way.
/// Returns every step's final state, in `steps`' order.
pub fn run(
    steps: &[Step],
    ctx: &Ctx,
    redo: &Redo,
    events: &dyn Events,
    cancel: &AtomicBool,
) -> Vec<(&'static str, State)> {
    run_graph(steps, redo, events, cancel, &|step| stamp::of(step, ctx), &|step, pr| steps::run(step, ctx, pr, cancel))
}

/// Which steps run although they are up to date, by id.
pub type Redo<'a> = dyn Fn(&str) -> bool + Sync + 'a;
/// Which steps of `steps` (in plan order) a run would find up to date, as `run` decides it (without `redo`). Reads
/// the inputs to checksum them, so it takes as long as the stamps do (about a second with the CD images).
pub fn preview(steps: &[Step], ctx: &Ctx) -> Vec<(&'static str, bool)> {
    preview_with(steps, &|step| stamp::of(step, ctx))
}

/// Stamps the steps built without one (by an older setup or a command line run before every run stamped): a step with
/// no stamp file (nor a run that did not finish) whose output `verify` finds current gets the stamp it would have
/// written, in the plan's order (a step's stamp holds those of the steps before it). Only when every step it waits for
/// is up to date: a stale one runs again, and what it makes may differ from what the output was built from. Returns the
/// steps adopted.
pub(crate) fn adopt_with(steps: &[Step], stamp: &StampFn, verify: &dyn Fn(&Step) -> bool) -> Vec<&'static str> {
    let mut texts: HashMap<&'static str, String> = HashMap::new();
    let mut stale: Vec<&'static str> = Vec::new();
    let mut adopted = Vec::new();
    for step in steps {
        let Ok(Some(mut s)) = stamp(step) else {
            texts.insert(step.id, "ran".into());
            continue;
        };
        s.text += &after_lines(&step.after, &texts);
        if !s.path.exists()
            && !s.unfinished_path().exists()
            && s.output.as_ref().is_none_or(|o| o.exists())
            && !step.after.iter().any(|a| stale.contains(a))
            && verify(step)
            && s.write().is_ok()
        {
            adopted.push(step.id);
        }
        if !s.holds() {
            stale.push(step.id);
        }
        texts.insert(step.id, s.for_dependents());
    }
    adopted
}

/// `preview` with the stamps of `stamp`.
pub(crate) fn preview_with(steps: &[Step], stamp: &StampFn) -> Vec<(&'static str, bool)> {
    stamped_with(steps, stamp).into_iter().map(|(id, up)| (id, up == Some(true))).collect()
}

/// `preview_with`, with None for a step that keeps no stamp (it decides for itself whether it runs).
pub(crate) fn stamped_with(steps: &[Step], stamp: &StampFn) -> Vec<(&'static str, Option<bool>)> {
    let mut texts: HashMap<&'static str, String> = HashMap::new();
    steps
        .iter()
        .map(|step| {
            let Ok(Some(mut s)) = stamp(step) else {
                texts.insert(step.id, "ran".into());
                return (step.id, None);
            };
            s.text += &after_lines(&step.after, &texts);
            let up = s.holds();
            texts.insert(step.id, s.for_dependents());
            (step.id, Some(up))
        })
        .collect()
}

type StampFn<'a> = dyn Fn(&Step) -> Result<Option<stamp::Stamp>> + Sync + 'a;
type ExecFn<'a> = dyn Fn(&Step, &dyn Progress) -> Result<Outcome> + Sync + 'a;

/// `run`'s engine: `stamp` gives a step's stamp (`None`: it keeps none), `exec` runs it.
pub(crate) fn run_graph(
    steps: &[Step],
    redo: &Redo,
    events: &dyn Events,
    cancel: &AtomicBool,
    stamp: &StampFn,
    exec: &ExecFn,
) -> Vec<(&'static str, State)> {
    let states: Mutex<Vec<State>> = Mutex::new(vec![State::Waiting; steps.len()]);
    // The stamps of the finished steps: a step's stamp holds those of the steps it waits for.
    let stamps: Mutex<HashMap<&'static str, String>> = Mutex::new(HashMap::new());
    let index: HashMap<&str, usize> = steps.iter().enumerate().map(|(k, s)| (s.id, k)).collect();
    let set = |k: usize, s: State| {
        events.state(&steps[k], &s);
        states.lock().unwrap()[k] = s;
    };
    for s in steps {
        events.state(s, &State::Waiting);
    }
    let (tx, rx) = mpsc::channel::<()>();
    std::thread::scope(|scope| {
        let mut running = 0;
        loop {
            // Start every waiting step whose steps all succeeded; block the ones behind a failure.
            let snapshot = states.lock().unwrap().clone();
            for (k, step) in steps.iter().enumerate() {
                if snapshot[k] != State::Waiting {
                    continue;
                }
                // Past a failure of the step: a required one past an optional one (arm past models), the guides past
                // the scenery (night pictures without city lights) and past a picture by day that failed.
                let past = |a: &Step, s: &State| {
                    step.required && !a.required
                        || (step.id, a.id) == ("guides", "scenery")
                        || (step.id, a.id) == ("guides", "guide-shots") && matches!(s, State::Failed(_))
                };
                let dep = |&i: &usize| (past(&steps[i], &snapshot[i]), &snapshot[i]);
                let deps: Vec<(bool, &State)> = step.after.iter().filter_map(|a| index.get(a).map(dep)).collect();
                let ok = |&(past, d): &(bool, &State)| d.ok() || past && d.finished();
                if cancel.load(Ordering::Relaxed) {
                    set(k, State::Cancelled);
                } else if deps.iter().any(|d| d.1.finished() && !ok(d)) {
                    set(k, State::Blocked);
                } else if deps.iter().all(ok) {
                    set(k, State::Running);
                    running += 1;
                    let (tx, stamps, set) = (tx.clone(), &stamps, &set);
                    scope.spawn(move || {
                        let pr = StepProgress { step, events };
                        let r = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                            run_one(step, redo(step.id), &pr, stamps, stamp, exec)
                        }));
                        let state = match r {
                            Ok(Ok(s)) => s,
                            Ok(Err(_)) if cancel.load(Ordering::Relaxed) => State::Cancelled,
                            Ok(Err(e)) => State::Failed(format!("{e:#}")),
                            Err(_) => State::Failed("panicked".into()),
                        };
                        if let State::Failed(e) = &state {
                            pr.warn(&format!("FAILED: {e}"));
                            // The Survey's sheets stop only the steps that wait for them.
                            if step.required && step.id != sim::SURVEY_FETCH {
                                cancel.store(true, Ordering::Relaxed);
                            }
                        }
                        set(k, state);
                        let _ = tx.send(());
                    });
                }
            }
            if running == 0 {
                break;
            }
            let _ = rx.recv();
            running -= 1;
        }
    });
    let states = states.into_inner().unwrap();
    steps.iter().zip(states).map(|(s, st)| (s.id, if st == State::Waiting { State::Blocked } else { st })).collect()
}

/// One step: up to date when its stamp file holds the same text (and its output is there), else run and stamped.
fn run_one(
    step: &Step,
    redo: bool,
    pr: &dyn Progress,
    stamps: &Mutex<HashMap<&'static str, String>>,
    stamp: &StampFn,
    exec: &ExecFn,
) -> Result<State> {
    let s = stamp(step)?.map(|mut s| {
        let done = stamps.lock().unwrap();
        s.text += &after_lines(&step.after, &done);
        s
    });
    let record = |text: String| {
        stamps.lock().unwrap().insert(step.id, text);
    };
    if let Some(s) = &s {
        let holds = !redo && s.holds();
        let old = holds && s.is_old();
        if holds && !s.again && !(old && s.old.as_ref().is_some_and(|o| o.runs)) {
            if old {
                s.write()?;
            }
            record(s.for_dependents());
            return Ok(State::UpToDate);
        }
        if !holds {
            s.clear()?;
        }
    }
    let t0 = std::time::Instant::now();
    match exec(step, pr)? {
        Outcome::Done => {
            if let Some(s) = &s {
                s.write()?;
                // Its measured duration, for the next run's time left (a failed write only costs the estimate);
                // written then renamed, so a reader never sees half a number.
                let (secs, tmp) = (s.secs_path(), s.secs_path().with_extension("secs.tmp"));
                if std::fs::write(&tmp, format!("{:.0}\n", t0.elapsed().as_secs_f64())).is_ok() {
                    let _ = std::fs::rename(&tmp, &secs);
                }
                record(s.for_dependents());
            } else {
                record("ran".into());
            }
            Ok(State::Done)
        }
        Outcome::UpToDate => {
            // The step's own check found its outputs current (iaf-sim scenery's made_from): stamped too, so the next
            // preview says "up to date" rather than "will run".
            if let Some(s) = &s {
                s.write()?;
            }
            record(s.as_ref().map_or_else(|| "ran".to_string(), |s| s.for_dependents()));
            Ok(State::UpToDate)
        }
        Outcome::Skipped(why) => {
            // Not finished: a stamp that held while the step asked for what is missing (`Stamp::again`) goes.
            if let Some(s) = &s {
                s.clear()?;
            }
            Ok(State::Skipped(why))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::AtomicUsize;

    fn inputs() -> Inputs {
        Inputs {
            cd: "cd.iso".into(),
            patch: None,
            hebrew: Hebrew::None,
            imagery: vec![],
            refresh: false,
            guides: false,
            scenery: false,
            scenery_kinds: Default::default(),
        }
    }

    fn ids(steps: &[Step]) -> Vec<&'static str> {
        steps.iter().map(|s| s.id).collect()
    }

    #[test]
    fn plan_follows_the_inputs() {
        let base = plan(&inputs());
        assert_eq!(
            ids(&base),
            [
                "extract",
                "fonts",
                "cockpits",
                "briefings",
                "reference",
                "menu",
                "keys",
                "missions",
                "aircraft",
                "objects",
                "theatre",
                "airbases",
                "extras",
                "icon",
                "launcher",
                "textures",
                "models",
                "arm",
                "bc1"
            ]
        );
        assert!(base.iter().filter(|s| s.id != "extract" && s.after.contains(&"extract")).count() >= 8);

        let full_inputs = Inputs {
            patch: Some("p.exe".into()),
            hebrew: Hebrew::Cd("he.iso".into()),
            imagery: vec![Imagery::Sentinel2, Imagery::Mapi2015 { bases: true }],
            guides: true,
            scenery: true,
            ..inputs()
        };
        let full = plan(&full_inputs);
        let get = |id: &str| full.iter().find(|s| s.id == id).unwrap_or_else(|| panic!("{id}"));
        assert_eq!(get("fonts").after, ["patch"]);
        assert_eq!(get("briefings").after, ["patch", "hebrew"]);
        assert_eq!(get("menu_he").after, ["patch", "hebrew"]);
        assert_eq!(get("arm").after, ["menu", "menu_he", "models"]);
        assert_eq!(get("aircraft").after, ["missions"]);
        assert_eq!(get("models").after, ["aircraft"]);
        assert_eq!(get("airbases").after, ["theatre"]);
        let shots = &get("guide-shots").after;
        assert!(shots.contains(&"sentinel2") && shots.contains(&"mapi2015") && !shots.contains(&"scenery"));
        // Every step that writes what the pictures' stamps list ends first.
        assert!(["extras", "cockpits", "fonts"].iter().all(|s| shots.contains(s)));
        assert_eq!(get("guides").after, ["guide-shots", "scenery"]);
        assert_eq!(get("scenery").after, ["mapi2015", "sentinel2", "scenery-fetch", "missions", "objects", "airbases"]);
        assert_eq!(get("roads").after, ["scenery-fetch", "missions", "airbases"], "beside the photos");
        assert!(get("scenery-fetch").after.is_empty());
        assert!(get("scenery").title.starts_with("scenery: buildings and trees"), "both by default");
        // The sources' line states what the wizard does: a new package or pin fails here until it follows.
        for (kinds, makes) in [("both", "buildings and trees"), ("buildings", "buildings"), ("trees", "trees")] {
            let k = iaf_tools::scenery::Kinds::parse(kinds).unwrap();
            let p = plan(&Inputs { scenery_kinds: k, ..full_inputs.clone() });
            let t = |id: &str| p.iter().find(|s| s.id == id).unwrap().title;
            assert!(t("scenery").starts_with(&format!("scenery: {makes} over")), "{kinds}");
            let size = format!("download, about {:.0} MB)", scenery_download(k) as f64 / 1e6);
            assert!(t("scenery-fetch").ends_with(&size), "{kinds}: {size}");
        }
        assert_eq!(get("bc1").after, ["theatre", "sentinel2", "mapi2015"]);
        // Every step waits only for steps planned before it.
        for (k, s) in full.iter().enumerate() {
            for a in &s.after {
                assert!(full[..k].iter().any(|p| p.id == *a), "{} waits for {a}", s.id);
            }
        }
        // The briefings pack alone: no Hebrew menus.
        let brief = plan(&Inputs { hebrew: Hebrew::Packs { brief: Some("b.zip".into()), menu: None }, ..inputs() });
        assert!(ids(&brief).contains(&"hebrew") && !ids(&brief).contains(&"menu_he"));
        assert_eq!(ids(&only(&full, &["aircraft", "fonts"])), ["extract", "patch", "fonts", "missions", "aircraft"]);
    }

    struct Quiet;
    impl Events for Quiet {
        fn state(&self, _: &Step, _: &State) {}
        fn log(&self, _: &Step, _: &str) {}
    }

    /// The engine on made-up steps: stamps make a second run all up to date; a changed input redoes its step and
    /// what waits for it; a failed required step blocks what waits and cancels the rest.
    #[test]
    fn stamps_and_order() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-test-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let step = |id, after: &[&'static str]| Step { id, title: id, required: true, after: after.to_vec() };
        let steps = [step("a", &[]), step("b", &["a"]), step("c", &["a"]), step("d", &["b", "c"])];
        for s in &steps {
            std::fs::write(dir.join(format!("{}.in", s.id)), "1").unwrap();
        }
        let ran: Mutex<Vec<&str>> = Mutex::new(vec![]);
        let fail = AtomicUsize::new(usize::MAX);
        let go = |redo: &Redo| {
            ran.lock().unwrap().clear();
            let st = |s: &Step| -> Result<Option<stamp::Stamp>> {
                Ok(Some(stamp::Stamp {
                    path: dir.join(format!("{}.stamp", s.id)),
                    text: std::fs::read_to_string(dir.join(format!("{}.in", s.id)))?,
                    output: None,
                    view: None,
                    pending: false,
                    again: false,
                    old: None,
                }))
            };
            let ex = |s: &Step, _: &dyn Progress| -> Result<Outcome> {
                // Order: a step runs after the steps it waits for.
                let done = ran.lock().unwrap().clone();
                assert!(s.after.iter().all(|a| done.contains(a) || dir.join(format!("{a}.stamp")).exists()));
                if steps.iter().position(|x| x.id == s.id) == Some(fail.load(Ordering::Relaxed)) {
                    anyhow::bail!("boom");
                }
                ran.lock().unwrap().push(s.id);
                Ok(Outcome::Done)
            };
            let states = run_graph(&steps, redo, &Quiet, &AtomicBool::new(false), &st, &ex);
            let mut r = ran.lock().unwrap().clone();
            r.sort();
            (r, states)
        };
        assert_eq!(go(&|_| false).0, ["a", "b", "c", "d"]);
        let (r, states) = go(&|_| false);
        assert!(r.is_empty() && states.iter().all(|s| s.1 == State::UpToDate), "{states:?}");
        std::fs::write(dir.join("c.in"), "2").unwrap();
        assert_eq!(go(&|_| false).0, ["c", "d"], "c changed: c and what waits for it");
        assert_eq!(go(&|_| true).0, ["a", "b", "c", "d"], "redo all");
        assert!(go(&|_| false).0.is_empty(), "redone: the same stamps");
        assert_eq!(go(&|id| id == "b").0, ["b"], "redo one step: only it (its stamp stays the same)");
        std::fs::write(dir.join("a.in"), "2").unwrap();
        fail.store(1, Ordering::Relaxed);
        let (r, states) = go(&|_| false);
        assert!(r.contains(&"a") && !r.contains(&"d"));
        assert!(matches!(states[1].1, State::Failed(_)) && states[3].1 != State::Done, "{states:?}");
        assert!(!dir.join("b.stamp").exists(), "a failed step has no stamp");
        fail.store(usize::MAX, Ordering::Relaxed);
        assert!(go(&|_| false).0.contains(&"b"), "b runs again after its failure");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// An optional step's failure stops the optional steps after it, never a required one (arm after models) nor the
    /// guides after the scenery.
    #[test]
    fn an_optional_failure_blocks_only_optional_steps() {
        let step = |id, required, after: &[&'static str]| Step { id, title: id, required, after: after.to_vec() };
        let steps = [step("models", false, &[]), step("arm", true, &["models"]), step("extra", false, &["models"])];
        let guides = [
            step("scenery", false, &[]),
            step("guide-shots", false, &[]),
            step("guides", false, &["guide-shots", "scenery"]),
        ];
        // Without the photos there are no pictures at all.
        let blocked = [
            step("models", false, &[]),
            step("guide-shots", false, &["models"]),
            step("guides", false, &["guide-shots"]),
        ];
        let ex = |s: &Step, _: &dyn Progress| -> Result<Outcome> {
            if ["models", "scenery", "guide-shots"].contains(&s.id) {
                anyhow::bail!("offline");
            }
            Ok(Outcome::Done)
        };
        let states = run_graph(&steps, &|_| false, &Quiet, &AtomicBool::new(false), &|_| Ok(None), &ex);
        assert!(matches!(states[0].1, State::Failed(_)), "{states:?}");
        assert_eq!(states[1].1, State::Done);
        assert_eq!(states[2].1, State::Blocked);
        let states = run_graph(&guides, &|_| false, &Quiet, &AtomicBool::new(false), &|_| Ok(None), &ex);
        assert!(matches!(states[1].1, State::Failed(_)) && states[2].1 == State::Done, "{states:?}");
        let states = run_graph(&blocked, &|_| false, &Quiet, &AtomicBool::new(false), &|_| Ok(None), &ex);
        assert_eq!((&states[1].1, &states[2].1), (&State::Blocked, &State::Blocked));
    }

    /// A step its own check finds up to date is stamped (the scenery's made_from: the preview then says up to date);
    /// a skipped one keeps no stamp and carries its reason, so the wizard shows why and runs it again.
    #[test]
    fn up_to_date_stamps_and_skipped_carries_its_reason() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-own-check-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let steps = [Step { id: "a", title: "a", required: false, after: vec![] }];
        let st = |_: &Step| -> Result<Option<stamp::Stamp>> {
            Ok(Some(stamp::Stamp {
                path: dir.join("a.stamp"),
                text: "a\n".into(),
                output: None,
                view: None,
                pending: false,
                again: false,
                old: None,
            }))
        };
        let go =
            |o: fn() -> Outcome| run_graph(&steps, &|_| false, &Quiet, &AtomicBool::new(false), &st, &|_, _| Ok(o()));
        assert_eq!(go(|| Outcome::Skipped("GDAL is needed".into()))[0].1, State::Skipped("GDAL is needed".into()));
        assert!(!dir.join("a.stamp").exists(), "a skipped step has no stamp");
        assert_eq!(go(|| Outcome::UpToDate)[0].1, State::UpToDate);
        assert!(dir.join("a.stamp").exists(), "its own check's up to date is stamped");
        assert_eq!(preview_with(&steps, &st), [("a", true)]);
        // A stamp with its sources not all on disk (a download begun) does not hold: the step runs to finish them.
        let pending = stamp::Stamp {
            path: dir.join("a.stamp"),
            text: "a\n".into(),
            output: None,
            view: None,
            pending: true,
            again: false,
            old: None,
        };
        assert!(!pending.holds(), "a pending stamp does not hold");
        // A step under way in another process, or stopped half way, is not adopted; one built without a stamp is.
        let s = st(&steps[0]).unwrap().unwrap();
        s.clear().unwrap();
        assert!(adopt_with(&steps, &st, &|_| true).is_empty(), "half made");
        std::fs::remove_file(s.unfinished_path()).unwrap();
        assert_eq!(adopt_with(&steps, &st, &|_| true), ["a"]);
        s.clear().unwrap();
        s.write().unwrap();
        assert!(!s.unfinished_path().exists() && s.holds(), "finished");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// Running setup again with an extra added (or Hebrew content given) runs only the new steps and what waits for them.
    #[test]
    fn an_added_extra_runs_alone() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-extra-{}", std::process::id()));
        let ran: Mutex<Vec<&str>> = Mutex::new(vec![]);
        let go = |i: &Inputs| {
            ran.lock().unwrap().clear();
            let st = |s: &Step| -> Result<Option<stamp::Stamp>> {
                Ok(Some(stamp::Stamp {
                    path: dir.join(format!("{}.stamp", s.id)),
                    text: format!("step {}\n", s.id),
                    output: None,
                    view: None,
                    pending: false,
                    again: false,
                    old: None,
                }))
            };
            let ex = |s: &Step, _: &dyn Progress| -> Result<Outcome> {
                ran.lock().unwrap().push(s.id);
                Ok(Outcome::Done)
            };
            let states = run_graph(&plan(i), &|_| false, &Quiet, &AtomicBool::new(false), &st, &ex);
            assert!(states.iter().all(|s| s.1.ok()), "{states:?}");
            let mut r = ran.lock().unwrap().clone();
            r.sort();
            r
        };
        let first = inputs();
        assert_eq!(go(&first).len(), plan(&first).len());
        assert!(go(&first).is_empty());
        let more = Inputs { imagery: vec![Imagery::Sentinel2], ..first.clone() };
        assert_eq!(go(&more), ["bc1", "sentinel2"]);
        let scenery = Inputs { scenery: true, ..more.clone() };
        assert_eq!(go(&scenery), ["roads", "scenery", "scenery-fetch"]);
        let he = Inputs {
            hebrew: Hebrew::Packs { brief: Some("b.zip".into()), menu: Some("m.zip".into()) },
            ..more.clone()
        };
        assert_eq!(go(&he), ["arm", "briefings", "hebrew", "keys", "menu_he"]);
        assert!(go(&he).is_empty());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// Setup run again over built assets with the same files finds every stamped step up to date: the CD image, the
    /// patch and a pack folder at another path (a fresh copy elsewhere), or gone since, with the inputs from setup.json (a plain
    /// `iaf-setup`). A changed CD image redoes everything after it.
    #[test]
    fn a_rerun_with_the_same_files_is_up_to_date() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-rerun-{}", std::process::id()));
        let (a, b, assets) = (dir.join("a"), dir.join("b"), dir.join("assets"));
        std::fs::create_dir_all(&a).unwrap();
        std::fs::create_dir_all(&b).unwrap();
        std::fs::write(a.join("Jane's IAF.iso"), "cd").unwrap();
        std::fs::write(a.join("p.exe"), "patch").unwrap();
        let pack = |d: &Path| {
            std::fs::create_dir_all(d.join("Brief/Brief")).unwrap();
            for f in ["Brief/a.rtf", "Brief/b.rtf"] {
                std::fs::write(d.join("Brief").join(f), f).unwrap();
            }
        };
        pack(&a);
        let at = |d: &Path| Inputs {
            cd: d.join("Jane's IAF.iso"),
            patch: Some(d.join("p.exe")),
            hebrew: Hebrew::Packs { brief: Some(d.join("Brief")), menu: None },
            ..inputs()
        };
        let ctx = |i: &Inputs| Ctx { assets: assets.clone(), repo: dir.clone(), inputs: i.clone(), guides: None };
        let stamped: Vec<&str> =
            plan(&at(&a)).iter().filter(|s| stamp::of(s, &ctx(&at(&a))).unwrap().is_some()).map(|s| s.id).collect();
        assert!(stamped.contains(&"extract") && stamped.contains(&"hebrew"), "{stamped:?}");
        // The ids of the stamped steps that ran.
        let go = |i: &Inputs| -> Vec<&'static str> {
            let c = ctx(i);
            let ex = |s: &Step, _: &dyn Progress| -> Result<Outcome> {
                if let Some(o) = stamp::of(s, &c)?.and_then(|s| s.output) {
                    std::fs::create_dir_all(o)?;
                }
                Ok(Outcome::Done)
            };
            let states = run_graph(&plan(i), &|_| false, &Quiet, &AtomicBool::new(false), &|s| stamp::of(s, &c), &ex);
            assert!(states.iter().all(|s| s.1.ok()), "{states:?}");
            states.into_iter().filter(|(id, s)| *s == State::Done && stamped.contains(id)).map(|(id, _)| id).collect()
        };
        let first = at(&a);
        assert_eq!(go(&first), stamped);
        for f in ["Jane's IAF.iso", "p.exe", "Brief"] {
            std::fs::rename(a.join(f), b.join(f)).unwrap();
        }
        assert_eq!(go(&at(&b)), [""; 0], "the same files elsewhere");
        let c = ctx(&at(&b));
        let quick = stamped_with(&plan(&at(&b)), &|s| stamp::of_quick(s, &c));
        assert!(quick.iter().all(|(_, up)| *up != Some(false)), "the check on start: {quick:?}");
        // Saved with the paths under b, while the stamps still name a.
        save_inputs(&assets, &at(&b)).unwrap();
        std::fs::remove_dir_all(&b).unwrap();
        let saved = load_inputs(&assets).unwrap().unwrap();
        assert_eq!(saved, at(&b));
        assert_eq!(go(&saved), [""; 0], "the files gone, setup.json's inputs");
        std::fs::write(a.join("Jane's IAF.iso"), "another cd").unwrap();
        std::fs::write(a.join("p.exe"), "patch").unwrap();
        pack(&a);
        assert_eq!(go(&first), stamped, "a changed CD image: everything after it");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn time_left_needs_every_open_step_measured() {
        let p = |finished, fraction, expected| Pace { finished, fraction, expected };
        assert_eq!(
            time_left(&[p(true, 1.0, None), p(false, 0.5, Some(600.0)), p(false, 0.0, Some(0.0))]),
            Left::Secs(300.0)
        );
        assert_eq!(time_left(&[p(true, 1.0, None), p(false, 0.5, Some(600.0)), p(false, 0.0, None)]), Left::Step(2, 3));
        assert_eq!(time_left(&[p(true, 1.0, None)]), Left::Secs(0.0));
    }

    #[test]
    fn english_cd_is_english() {
        let iso = Path::new(&std::env::var("HOME").unwrap_or_default())
            .join("Downloads/Janes-Combat-Simulations-IAF-Israeli-Air-Force_Win_EN_ISO-Version/Jane's IAF.iso");
        if !iso.exists() {
            eprintln!("skipped: no English ISO at {}", iso.display());
            return;
        }
        assert_eq!(check_cd(&iso), CdKind::English);
        assert!(matches!(
            check_cd(Path::new(env!("CARGO_MANIFEST_DIR")).join("Cargo.toml").as_path()),
            CdKind::NotIaf(_)
        ));
    }
}
