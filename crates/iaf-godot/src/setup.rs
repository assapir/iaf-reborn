//! `IafSetup`: the setup pipeline (`iaf_setup`, docs/setup.md) for the wizards (`iaf-reborn/setup/wizard.gd`, IAF
//! 2026's `modern-iaf/setup/wizard.gd`). `start` (`sim_start`) runs the plan on its own thread; the wizard calls `poll`
//! every frame for the steps' states, fractions and new log lines.
//! Inputs travel as setup.json's JSON text (`iaf_setup::to_json` / `from_json`).

use std::io::Write;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use godot::prelude::*;
use iaf_setup::{CdKind, Ctx, Events, SimCtx, SimInputs, State, Step};
use iaf_telemetry::collect::{SetupRun, StepState, error_class};
use iaf_tools::progress::Progress;

struct Row {
    id: &'static str,
    title: &'static str,
    required: bool,
    state: &'static str,
    detail: String,
    fraction: f32,
    /// Its measured seconds (`iaf_setup::Pace`).
    expected: Option<f64>,
}

#[derive(Default)]
struct Shared {
    rows: Vec<Row>,
    log: Vec<String>,
    done: bool,
    error: String,
    /// A run was launched (its thread runs until `done`).
    launched: bool,
}

impl Shared {
    /// A run's thread is still at work: launched and not done (between two steps no row says "running").
    fn running(&self) -> bool {
        self.launched && !self.done
    }
}

/// The run's events into `Shared`; log lines name files relative to the assets folder (`prefix`). The log file gets
/// every line and state change with full paths.
/// The fourth: Modern IAF's setup events (telemetry-plan.md §2.6), when its telemetry folder is open.
struct Sink(Arc<Mutex<Shared>>, String, Option<Mutex<std::fs::File>>, Option<SetupRun>);

impl Sink {
    fn write(&self, line: &str) {
        if let Some(f) = &self.2 {
            let _ = writeln!(f.lock().unwrap(), "{line}");
        }
    }
}

fn state_name(s: &State) -> (&'static str, String) {
    match s {
        State::Waiting => ("waiting", String::new()),
        State::Running => ("running", String::new()),
        State::UpToDate => ("up_to_date", String::new()),
        State::Done => ("done", String::new()),
        State::Skipped(w) => ("skipped", w.clone()),
        State::Failed(w) => ("failed", w.clone()),
        State::Blocked => ("blocked", String::new()),
        State::Cancelled => ("cancelled", String::new()),
    }
}

impl Events for Sink {
    fn state(&self, step: &Step, state: &State) {
        let (name, why) = state_name(state);
        self.write(&format!("{}: [{name}] {why}", step.id));
        if let Some(t) = &self.3 {
            let s = match state {
                State::Running => Some(StepState::Running),
                State::Done => Some(StepState::Done),
                State::Skipped(_) => Some(StepState::Skipped),
                State::Failed(w) => Some(StepState::Failed(w)),
                State::Cancelled => Some(StepState::Cancelled),
                State::Waiting | State::UpToDate | State::Blocked => None,
            };
            if let Some(s) = s {
                t.state(step.id, s);
            }
        }
        let mut sh = self.0.lock().unwrap();
        if let Some(r) = sh.rows.iter_mut().find(|r| r.id == step.id) {
            (r.state, r.detail) = state_name(state);
            if matches!(state, State::Done | State::UpToDate) {
                r.fraction = 1.0;
            }
        }
    }
    fn log(&self, step: &Step, line: &str) {
        self.write(&format!("{}: {line}", step.id));
        if let Some(t) = &self.3 {
            t.log(step.id, line);
        }
        self.0.lock().unwrap().log.push(format!("{}: {}", step.id, line.replace(&self.1, "")));
    }
    fn notice(&self, step: &Step, line: &str) {
        self.log(step, line);
        if let Some(r) = self.0.lock().unwrap().rows.iter_mut().find(|r| r.id == step.id) {
            r.detail = line.into();
        }
    }
    fn fraction(&self, step: &Step, f: f32) {
        if let Some(r) = self.0.lock().unwrap().rows.iter_mut().find(|r| r.id == step.id) {
            r.fraction = f.clamp(0.0, 1.0);
        }
    }
}

/// One wizard's setup at a time in the assets folder `dir`, across processes: a lock on its `setup.lock`, held until the
/// file is dropped (the system lets go of a dead process's). A game that quit in the middle of a setup step ends the
/// step after its window is gone (workers.rs); one started meanwhile waits here for it, unless cancelled; `wait` is
/// called once when it has to. None when cancelled, or when the file cannot be made (the steps then say why).
fn alone(dir: &std::path::Path, cancel: &AtomicBool, wait: impl FnOnce()) -> Option<std::fs::File> {
    let _ = std::fs::create_dir_all(dir);
    let f = std::fs::File::create(dir.join("setup.lock")).ok()?;
    let mut wait = Some(wait);
    loop {
        match f.try_lock() {
            Ok(()) => return Some(f),
            Err(std::fs::TryLockError::Error(_)) => return None,
            Err(std::fs::TryLockError::WouldBlock) => {
                if cancel.load(Ordering::Relaxed) {
                    return None;
                }
                if let Some(w) = wait.take() {
                    w();
                }
                std::thread::sleep(std::time::Duration::from_millis(100));
            }
        }
    }
}

fn err(e: anyhow::Error) -> GString {
    GString::from(format!("{e:#}").as_str())
}

fn inputs(json: &GString) -> anyhow::Result<iaf_setup::Inputs> {
    iaf_setup::from_json(&serde_json::from_str(&json.to_string())?)
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafSetup {
    shared: Arc<Mutex<Shared>>,
    cancel: Arc<AtomicBool>,
    /// The background jobs (`begin`): name → None while it runs, else its result as JSON text.
    jobs: Arc<Mutex<std::collections::HashMap<String, Option<String>>>>,
    /// The update jobs' stop (`cancel_jobs`): each job keeps the one current at its start.
    job_stop: Arc<AtomicBool>,
}

#[godot_api]
impl IafSetup {
    /// {kind: "english" | "hebrew" | "none", why}.
    #[func]
    fn check_cd(path: GString) -> VarDictionary {
        match iaf_setup::check_cd(&PathBuf::from(path.to_string())) {
            CdKind::English => vdict! { "kind" => "english", "why" => "" },
            CdKind::Hebrew => vdict! { "kind" => "hebrew", "why" => "" },
            CdKind::NotIaf(why) => vdict! { "kind" => "none", "why" => why.as_str() },
        }
    }

    /// {ok, records, why}.
    #[func]
    fn check_patch(path: GString) -> VarDictionary {
        match iaf_setup::check_patch(&PathBuf::from(path.to_string())) {
            Ok(n) => vdict! { "ok" => true, "records" => n as i64, "why" => "" },
            Err(e) => vdict! { "ok" => false, "records" => 0, "why" => &err(e) },
        }
    }

    /// {ok, brief, menu (file counts), why}.
    #[func]
    fn check_pack(path: GString) -> VarDictionary {
        match iaf_setup::check_pack(&PathBuf::from(path.to_string())) {
            Ok(p) => vdict! { "ok" => true, "brief" => p.brief as i64, "menu" => p.menu as i64, "why" => "" },
            Err(e) => vdict! { "ok" => false, "brief" => 0, "menu" => 0, "why" => &err(e) },
        }
    }

    /// {gdal, curl, firefox, display}: the outside programs present.
    #[func]
    fn tools() -> VarDictionary {
        let t = iaf_setup::tools();
        vdict! { "gdal" => t.gdal, "curl" => t.curl, "firefox" => t.firefox, "display" => t.display }
    }

    /// The CD launcher's UNINSTALL: removes what the setup wrote under `assets` (`iaf_setup::OUTPUTS`), with
    /// `everything` also the imported packs and the imagery downloads (`iaf_setup::KEPT`); "" or the error.
    #[func]
    fn uninstall(assets: GString, everything: bool) -> GString {
        match iaf_setup::uninstall(&PathBuf::from(assets.to_string()), everything) {
            Ok(()) => GString::new(),
            Err(e) => err(e),
        }
    }

    /// The bytes of the files under `path` (0 when missing): what an earlier run left on disk.
    #[func]
    fn disk_bytes(path: GString) -> i64 {
        iaf_setup::disk_bytes(&PathBuf::from(path.to_string())) as i64
    }

    /// The ready-made photo of the imagery `id` ("mapi2015", "mapi2015-bases", "sentinel2") for the data in `assets`:
    /// {download, disk (bytes)}; {} when setup reads the source itself (`iaf_setup::photo_size`).
    #[func]
    fn photo_size(assets: GString, id: GString) -> VarDictionary {
        match iaf_setup::photo_size(&PathBuf::from(assets.to_string()), &id.to_string()) {
            Some((download, disk)) => vdict! { "download" => download as i64, "disk" => disk as i64 },
            None => VarDictionary::new(),
        }
    }

    /// The bytes the scenery's sources for `kinds` ("both", "buildings", "trees") download (the pinned sizes, or the ready-made package's).
    #[func]
    fn scenery_download_bytes(kinds: GString) -> i64 {
        let k = iaf_tools::scenery::Kinds::parse(&kinds.to_string()).unwrap_or_default();
        // With the rest of the theatre's sources and the other countries' extracts (docs/scenery.md §1.1).
        iaf_setup::scenery_download(k) as i64
    }

    /// The last run's inputs (setup.json's text), or "" before the first run.
    #[func]
    fn load_inputs(assets: GString) -> GString {
        match iaf_setup::load_inputs(&PathBuf::from(assets.to_string())) {
            Ok(Some(i)) => GString::from(iaf_setup::to_json(&i).to_string().as_str()),
            _ => GString::new(),
        }
    }

    /// The plan for `inputs` (setup.json text): [{id, title, required}], empty when the inputs do not parse.
    #[func]
    fn plan(inputs_json: GString) -> VarArray {
        let Ok(i) = inputs(&inputs_json) else { return VarArray::new() };
        iaf_setup::plan(&i)
            .iter()
            .map(|s| vdict! { "id" => s.id, "title" => s.title, "required" => s.required }.to_variant())
            .collect()
    }

    /// True when the release's version `remote` should replace `own` (`iaf_setup::update::newer`).
    #[func]
    fn update_newer(own: GString, remote: GString) -> bool {
        iaf_setup::update::newer(&own.to_string(), &remote.to_string())
    }

    /// The release manifest's download for `project` on `os`: {name, version, size, sha256}, {} when none.
    #[func]
    fn update_pick(manifest: GString, project: GString, os: GString) -> VarDictionary {
        match iaf_setup::update::pick(&manifest.to_string(), &project.to_string(), &os.to_string()) {
            Some(o) => {
                vdict! { "name" => o.name, "version" => o.version, "size" => o.size as i64, "sha256" => o.sha256 }
            }
            None => VarDictionary::new(),
        }
    }

    /// The game's folder from its program's path (the `.app` on macOS).
    #[func]
    fn update_app_dir(exe: GString, os: GString) -> GString {
        GString::from(iaf_setup::update::app_dir(exe.to_string().as_ref(), &os.to_string()).to_string_lossy().as_ref())
    }

    /// True when `path` is the folder `folder` or inside it (`update::inside`).
    #[func]
    fn update_inside(path: GString, folder: GString, os: GString) -> bool {
        iaf_setup::update::inside(path.to_string().as_ref(), folder.to_string().as_ref(), &os.to_string())
    }

    /// Where the download is unpacked, beside the game's folder `app`.
    #[func]
    fn update_stage_dir(app: GString) -> GString {
        GString::from(iaf_setup::update::stage_dir(app.to_string().as_ref()).to_string_lossy().as_ref())
    }

    /// The swap (`update::swap`): "" when done, else why not (the old folder is back then). The game runs it as job
    /// "update_swap"; this is the tests' direct call.
    #[func]
    fn update_swap(app: GString, new: GString) -> GString {
        iaf_setup::update::swap(app.to_string().as_ref(), new.to_string().as_ref())
            .map_or_else(err, |()| GString::new())
    }

    /// The old version back in the game's folder: "" when done, else why not.
    #[func]
    fn update_rollback(app: GString) -> GString {
        iaf_setup::update::rollback(app.to_string().as_ref()).map_or_else(err, |()| GString::new())
    }

    /// The old version and the unpacked download removed (before a new download).
    #[func]
    fn update_cleanup(app: GString) {
        iaf_setup::update::cleanup(app.to_string().as_ref())
    }

    /// The new version's first start: once the copy that swapped (process `pid`) has quit, the old version and the
    /// unpacked download go (`update::cleanup`). On its own thread, so it does not depend on the screen that asked.
    #[func]
    fn update_finish(pid: i64, app: GString) {
        let app = app.to_string();
        let busy = crate::workers::Busy::start();
        std::thread::spawn(move || {
            let _busy = busy;
            if iaf_setup::update::wait_exit(pid as u32, 300.0) {
                iaf_setup::update::cleanup(app.as_ref());
            }
        });
    }

    /// Starts `exe` with `args` in the folder `cwd` (`update::launch`): its process id, -1 when it did not start.
    #[func]
    fn update_launch(exe: GString, args: PackedStringArray, cwd: GString) -> i64 {
        let args: Vec<String> = args.as_slice().iter().map(|s| s.to_string()).collect();
        iaf_setup::update::launch(exe.to_string().as_ref(), &args, cwd.to_string().as_ref()).map_or(-1, i64::from)
    }

    /// `update::open_outside` for the game in `app`: false when the caller has to open `target` itself (every system
    /// but Windows, and a failure).
    #[func]
    fn update_open_outside(target: GString, app: GString) -> bool {
        #[cfg(windows)]
        return iaf_setup::update::open_outside(&target.to_string(), app.to_string().as_ref());
        #[cfg(not(windows))]
        {
            let _ = (target, app);
            false
        }
    }

    /// Starts a background job (gdext objects can only be called on the main thread, so the slow checks run here);
    /// `result(job)` gives its answer. `job` is a kind, optionally with `#<anything>` after it:
    /// - "preview" [assets, repo, inputs JSON]: {step id: true when a run would find it up to date} (reads the inputs);
    /// - "sim_preview" [assets, repo, survey ("mapi2015": `SimInputs::with_survey`), left-out
    ///   step ids…]: the same for Modern IAF's steps;
    /// - "scan" [folder]: {"english" | "hebrew" | "patch" | "brief" | "menu": path} found in it (`iaf_setup::scan`);
    /// - "stale" [assets, layer ids…]: the imagery units older rules made, -1 when it cannot tell (e.g. offline).
    /// - "setup_stale" [assets, repo, "sim" | "reborn"]: [{id, title, download}] the steps a run would do again
    ///   (`iaf_setup::update::setup_stale`; download: bytes, -1 unknown);
    /// - "update_verify" [file, size, sha256]: "" when the download is the release's, else why not;
    /// - "update_unpack" [archive, game folder, OS name]: {dir: the new game's folder, error} (`update::unpack`);
    /// - "update_wait" [pid, seconds]: true once process `pid` has ended, false when it still ran after `seconds`.
    /// - "update_swap" [game folder, new folder]: {error ("" when swapped), intact: the game's folder still holds the
    ///   old version} (`update::swap_or_keep`);
    /// - "update_start" [program, working folder, started file, seconds, its arguments…]: "started", "ended" or
    ///   "stopped" (`update::start_and_wait`), else why it did not start.
    #[func]
    fn begin(&mut self, job: GString, args: PackedStringArray) {
        let (job, args): (String, Vec<String>) =
            (job.to_string(), args.as_slice().iter().map(|s| s.to_string()).collect());
        let jobs = self.jobs.clone();
        let stop = self.job_stop.clone();
        jobs.lock().unwrap().insert(job.clone(), None);
        let busy = crate::workers::Busy::start();
        std::thread::spawn(move || {
            let _busy = busy;
            let r = std::panic::catch_unwind(|| -> serde_json::Value {
                // "preview#2": the kind before '#', the rest tells runs of the same kind apart.
                match (job.split('#').next().unwrap_or_default(), args.as_slice()) {
                    ("preview", [assets, repo, i]) => {
                        let Ok(i) = iaf_setup::from_json(&serde_json::from_str(i).unwrap_or_default()) else {
                            return serde_json::json!({});
                        };
                        let steps = iaf_setup::plan(&i);
                        let ctx = Ctx { assets: assets.into(), repo: repo.into(), inputs: i, guides: None };
                        iaf_setup::preview(&steps, &ctx)
                            .into_iter()
                            .map(|(id, up)| (id.to_string(), serde_json::Value::Bool(up)))
                            .collect()
                    }
                    ("sim_preview", [assets, repo, survey, out @ ..]) => {
                        let out: Vec<&str> = out.iter().map(String::as_str).collect();
                        let inputs = SimInputs::default().with_survey(survey).without(&out);
                        let ctx = SimCtx { assets: assets.into(), repo: repo.into(), inputs };
                        iaf_setup::sim_preview(&iaf_setup::sim_plan(&inputs), &ctx)
                            .into_iter()
                            .map(|(id, up)| (id.to_string(), serde_json::Value::Bool(up)))
                            .collect()
                    }
                    ("scan", [dir]) => iaf_setup::scan(dir.as_ref())
                        .into_iter()
                        .map(|(k, p)| (k.to_string(), serde_json::Value::String(p.display().to_string())))
                        .collect(),
                    ("stale", [assets, layers @ ..]) => {
                        let n: anyhow::Result<usize> =
                            layers.iter().map(|id| iaf_setup::imagery_stale(assets.as_ref(), id)).sum();
                        n.map_or(-1, |n| n as i64).into()
                    }
                    ("setup_stale", [assets, repo, game]) => {
                        let v = iaf_setup::update::setup_stale(assets.as_ref(), repo.as_ref(), game == "sim");
                        v.iter()
                            .map(|s| serde_json::json!({"id": s.id, "title": s.title, "download": s.download}))
                            .collect()
                    }
                    ("update_verify", [file, size, sha]) => {
                        let r = iaf_setup::update::verify(file.as_ref(), size.parse().unwrap_or(0), sha, &stop);
                        r.map_or_else(|e| format!("{e:#}"), |()| String::new()).into()
                    }
                    ("update_unpack", [archive, app, os]) => {
                        let stage = iaf_setup::update::stage_dir(app.as_ref());
                        match iaf_setup::update::unpack(archive.as_ref(), &stage, app.as_ref(), os, &stop) {
                            Ok(d) => serde_json::json!({"dir": d.display().to_string(), "error": ""}),
                            Err(e) => serde_json::json!({"dir": "", "error": format!("{e:#}")}),
                        }
                    }
                    ("update_swap", [app, new]) => {
                        let (error, intact) = iaf_setup::update::swap_or_keep(app.as_ref(), new.as_ref());
                        serde_json::json!({"error": error, "intact": intact})
                    }
                    ("update_start", [exe, cwd, started, secs, rest @ ..]) => {
                        use iaf_setup::update::Start;
                        let secs = secs.parse().unwrap_or(0.0);
                        match iaf_setup::update::start_and_wait(
                            exe.as_ref(),
                            rest,
                            cwd.as_ref(),
                            started.as_ref(),
                            secs,
                        ) {
                            Ok(Start::Started) => "started".into(),
                            Ok(Start::Ended) => "ended".into(),
                            Ok(Start::Stopped) => "stopped".into(),
                            Err(e) => format!("{e:#}").into(),
                        }
                    }
                    ("update_wait", [pid, secs]) => {
                        iaf_setup::update::wait_exit(pid.parse().unwrap_or(0), secs.parse().unwrap_or(0.0)).into()
                    }
                    _ => serde_json::Value::Null,
                }
            });
            jobs.lock().unwrap().insert(job, Some(r.unwrap_or_default().to_string()));
        });
    }

    /// A job's result as JSON text, once (then it is forgotten); "" while it runs or when there is none.
    #[func]
    fn result(&mut self, job: GString) -> GString {
        let mut jobs = self.jobs.lock().unwrap();
        match jobs.get(&job.to_string()) {
            Some(Some(_)) => GString::from(jobs.remove(&job.to_string()).flatten().unwrap_or_default().as_str()),
            _ => GString::new(),
        }
    }

    /// Starts setup on its own thread: saves the inputs to setup.json, then runs the plan (or only the steps `only`
    /// and what they wait for); the steps in `redo` run although they are up to date ("*": all). The whole log also
    /// goes to `log_file` (its folder made; "" none). "" when started, else why not.
    #[func]
    fn start(
        &mut self,
        assets: GString,
        repo: GString,
        inputs_json: GString,
        redo: PackedStringArray,
        only: PackedStringArray,
        log_file: GString,
    ) -> GString {
        if self.running() {
            return "setup is running".into();
        }
        let i = match inputs(&inputs_json) {
            Ok(i) => i,
            Err(e) => return err(e),
        };
        let (assets, repo) = (PathBuf::from(assets.to_string()), PathBuf::from(repo.to_string()));
        if let Err(e) = iaf_setup::save_inputs(&assets, &i) {
            return err(e);
        }
        let redo: Vec<String> = redo.as_slice().iter().map(|s| s.to_string()).collect();
        let mut steps = iaf_setup::plan(&i);
        let only: Vec<String> = only.as_slice().iter().map(|s| s.to_string()).collect();
        if !only.is_empty() {
            steps = iaf_setup::only(&steps, &only.iter().map(String::as_str).collect::<Vec<_>>());
        }
        let header = format!("setup: {inputs_json}\nredo: {redo:?}, only: {only:?}");
        let prefix = format!("{}/", assets.display());
        self.launch(steps.clone(), &header, log_file, prefix, None, move |sink, cancel| {
            // The pictures by this game's own executable (a bundle's, or the checkout's Godot), the PDFs in Rust.
            let game = iaf_setup::Game::this_one(&repo);
            // A redo of the guides (or of everything) renders every picture and makes every PDF again; one of the
            // pictures by day only those.
            let day = |p| p == iaf_setup::GuidePart::Day;
            let guides = |part, pr: &dyn Progress, c: &AtomicBool| {
                let force = redo.iter().any(|r| r == "*" || r == "guides" || r == "guide-shots" && day(part));
                let game = game.as_ref().map_err(|e| anyhow::anyhow!("{e:#}"))?;
                let o = iaf_setup::GuideOptions { part, force, ..Default::default() };
                iaf_setup::make_guides(&repo, &assets, game, &o, pr, c)
            };
            let ctx = Ctx { assets: assets.clone(), repo: repo.clone(), inputs: i, guides: Some(&guides) };
            iaf_setup::run(&steps, &ctx, &|id| redo.iter().any(|r| r == "*" || r == id), sink, cancel)
        });
        GString::new()
    }

    /// Modern IAF's plan (`iaf_setup::sim_plan`) with every optional step, for the imagery `survey`
    /// (`SimInputs::with_survey`): [{id, title, required}].
    #[func]
    fn sim_plan(survey: GString) -> VarArray {
        iaf_setup::sim_plan(&SimInputs::default().with_survey(&survey.to_string()))
            .iter()
            .map(|s| vdict! { "id" => s.id, "title" => s.title, "required" => s.required }.to_variant())
            .collect()
    }

    /// A failed step's error as a class (`iaf_telemetry::collect::error_class`: download, checksum, no_write,
    /// disk_full, converter), for the wizard's line about it.
    #[func]
    fn error_class(why: GString) -> GString {
        error_class(&why.to_string()).into()
    }

    /// The optional steps the player left out at the last run (`iaf_setup::sim_excluded`).
    #[func]
    fn sim_excluded(assets: GString) -> PackedStringArray {
        iaf_setup::sim_excluded(&PathBuf::from(assets.to_string())).iter().map(|s| GString::from(s.as_str())).collect()
    }

    /// What the scenery was built without (`sim_scenery::missing`): "" nothing, "heights" only building heights,
    /// "areas" more.
    #[func]
    fn sim_scenery_missing(assets: GString) -> GString {
        let left = iaf_tools::sim_scenery::missing(&PathBuf::from(assets.to_string()));
        let heights = left.iter().all(|f| iaf_tools::thirdparty::is_heights(f));
        GString::from(if left.is_empty() {
            ""
        } else if heights {
            "heights"
        } else {
            "areas"
        })
    }

    /// Remembers the optional steps the player left out (the wizard's unticked rows); "" or the error.
    #[func]
    fn sim_save_excluded(assets: GString, ids: PackedStringArray) -> GString {
        let ids: Vec<String> = ids.as_slice().iter().map(|s| s.to_string()).collect();
        match iaf_setup::save_sim_excluded(&PathBuf::from(assets.to_string()), &ids) {
            Ok(()) => GString::new(),
            Err(e) => err(e),
        }
    }

    /// The optional steps' sizes (`iaf_setup::sim_optional`): [{id, built, download, disk, sources, shared}].
    #[func]
    fn sim_optional(assets: GString, repo: GString) -> VarArray {
        iaf_setup::sim_optional(&PathBuf::from(assets.to_string()), &PathBuf::from(repo.to_string()))
            .iter()
            .map(|o| {
                vdict! { "id" => o.id, "built" => o.built, "download" => o.download as i64, "disk" => o.disk as i64,
                "sources" => o.sources as i64, "shared" => o.shared }
                .to_variant()
            })
            .collect()
    }

    /// What the sim's terrain step would fetch (`iaf_setup::sim_terrain_fetch`): the sources by name, empty when it
    /// reads only local files; ["?"] when it cannot tell.
    #[func]
    fn sim_terrain_fetch(assets: GString, repo: GString, survey: bool) -> PackedStringArray {
        let (assets, repo) = (PathBuf::from(assets.to_string()), PathBuf::from(repo.to_string()));
        match iaf_setup::sim_terrain_fetch(&assets, &repo, survey) {
            Ok(v) => v.iter().map(|n| GString::from(n.as_str())).collect(),
            Err(_) => PackedStringArray::from(&[GString::from("?")]),
        }
    }

    /// Removes a left-out optional step's data (`iaf_setup::sim_remove`): {freed: bytes, error: "" or why}.
    #[func]
    fn sim_remove(assets: GString, id: GString, downloads: bool) -> VarDictionary {
        match iaf_setup::sim_remove(&PathBuf::from(assets.to_string()), &id.to_string(), downloads) {
            Ok(n) => vdict! { "freed" => n as i64, "error" => "" },
            Err(e) => vdict! { "freed" => 0i64, "error" => format!("{e:#}").as_str() },
        }
    }

    /// The bytes of the sim's Sentinel-2 tiles already cached under `assets` (the wizard's disk check).
    #[func]
    fn sim_s2_cached(assets: GString) -> i64 {
        let cache = PathBuf::from(assets.to_string()).join(iaf_tools::imagery_run::S2_CACHE);
        iaf_tools::sim_terrain::s2_cached_bytes(&cache) as i64
    }

    /// The Survey of Israel sheet ZIPs already under `assets`.
    #[func]
    fn survey_sheets(assets: GString) -> i64 {
        iaf_setup::survey_sheets(&PathBuf::from(assets.to_string())) as i64
    }

    /// Where the ground comes from for the imagery `survey` (`iaf_setup::sim_ground`): {from: "here" (built, nothing to
    /// fetch), "package" (ready-made) or "local" (built here), download, disk: the package's bytes, sheets: the Survey
    /// sheets still to download}.
    #[func]
    fn sim_ground(assets: GString, repo: GString, survey: GString) -> VarDictionary {
        let inputs = SimInputs::default().with_survey(&survey.to_string());
        let (assets, repo) = (PathBuf::from(assets.to_string()), PathBuf::from(repo.to_string()));
        let ctx = iaf_setup::SimCtx { assets, repo, inputs };
        let (from, download, disk, sheets) = match iaf_setup::sim_ground(&ctx) {
            iaf_setup::Ground::Here => ("here", 0, 0, 0),
            iaf_setup::Ground::Package(p) => ("package", p.bytes as i64, p.unpacked as i64, 0),
            iaf_setup::Ground::Local { sheets } => ("local", 0, 0, sheets as i64),
        };
        vdict! { "from" => from, "download" => download, "disk" => disk, "sheets" => sheets }
    }

    /// What setup still downloads and takes on the disk without the optional steps `excluded` (`iaf_setup::sim_sizes`):
    /// {download, disk, need, need_required, dem, s2, sheets}, bytes.
    #[func]
    fn sim_sizes(assets: GString, repo: GString, survey: GString, excluded: PackedStringArray) -> VarDictionary {
        let out: Vec<String> = excluded.as_slice().iter().map(|s| s.to_string()).collect();
        let inputs = SimInputs::default()
            .with_survey(&survey.to_string())
            .without(&out.iter().map(String::as_str).collect::<Vec<_>>());
        let (assets, repo) = (PathBuf::from(assets.to_string()), PathBuf::from(repo.to_string()));
        let z = iaf_setup::sim_sizes(&iaf_setup::SimCtx { assets, repo, inputs });
        vdict! { "download" => z.download as i64, "disk" => z.disk as i64, "need" => z.need as i64,
        "need_required" => z.need_required as i64, "dem" => z.dem as i64, "s2" => z.s2 as i64, "sheets" => z.sheets as i64 }
    }

    /// Starts Modern IAF's setup (`iaf_setup::sim_run`) on its own thread, as `start` does the original's, without the
    /// optional steps `excluded` (remembered: `sim_excluded`); `poll` and `cancel` serve both.
    #[func]
    fn sim_start(
        &mut self,
        assets: GString,
        repo: GString,
        survey: GString,
        redo: PackedStringArray,
        excluded: PackedStringArray,
        log_file: GString,
    ) -> GString {
        if self.running() {
            return "setup is running".into();
        }
        let redo: Vec<String> = redo.as_slice().iter().map(|s| s.to_string()).collect();
        let out: Vec<String> = excluded.as_slice().iter().map(|s| s.to_string()).collect();
        if let Err(e) = iaf_setup::save_sim_excluded(&PathBuf::from(assets.to_string()), &out) {
            return err(e);
        }
        let inputs = SimInputs::default()
            .with_survey(&survey.to_string())
            .without(&out.iter().map(String::as_str).collect::<Vec<_>>());
        let steps = iaf_setup::sim_plan(&inputs);
        let ctx = SimCtx { assets: PathBuf::from(assets.to_string()), repo: PathBuf::from(repo.to_string()), inputs };
        let header = format!("Modern IAF setup: survey {survey}\nredo: {redo:?}\nleft out: {out:?}");
        let prefix = format!("{}/", ctx.assets.display());
        let optional: Vec<&str> = steps.iter().filter(|s| !s.required).map(|s| s.id).collect();
        let tel = crate::telemetry::opened().map(|t| SetupRun::start(t, &ctx.assets, &optional));
        self.launch(steps.clone(), &header, log_file, prefix, tel, move |sink, cancel| {
            let redo = |id: &str| redo.iter().any(|r| r == "*" || r == id);
            let expected = iaf_setup::sim_expected(&steps, &ctx, &redo);
            for (r, e) in sink.0.lock().unwrap().rows.iter_mut().zip(expected) {
                r.expected = e;
            }
            iaf_setup::sim_run(&steps, &ctx, &redo, sink, cancel)
        });
        GString::new()
    }

    /// {steps: [{id, title, required, state, detail, fraction}], log: new lines since the last poll, done, error, left:
    /// all steps' seconds left from measured durations (-1: not measured), step, of: step `step` of `of` instead}.
    #[func]
    fn poll(&mut self) -> VarDictionary {
        let mut sh = self.shared.lock().unwrap();
        let steps: VarArray = sh
            .rows
            .iter()
            .map(|r| {
                vdict! { "id" => r.id, "title" => r.title, "required" => r.required, "state" => r.state, "detail" => r.detail.as_str(), "fraction" => r.fraction }
                    .to_variant()
            })
            .collect();
        let paces: Vec<iaf_setup::Pace> = sh
            .rows
            .iter()
            .map(|r| iaf_setup::Pace {
                finished: !matches!(r.state, "waiting" | "running"),
                fraction: r.fraction,
                expected: r.expected,
            })
            .collect();
        let (left, step, of) = match iaf_setup::time_left(&paces) {
            iaf_setup::Left::Secs(s) => (s, 0, 0),
            iaf_setup::Left::Step(n, m) => (-1.0, n as i64, m as i64),
        };
        let log: PackedStringArray = sh.log.drain(..).map(|l| GString::from(l.as_str())).collect();
        vdict! {
            "steps" => &steps, "log" => &log, "done" => sh.done, "error" => sh.error.as_str(),
            "left" => left, "step" => step, "of" => of,
        }
    }

    /// Stops the update jobs running now ("update_verify", "update_unpack": the unpack's stage removed); jobs begun
    /// later run.
    #[func]
    fn cancel_jobs(&mut self) {
        self.job_stop.store(true, Ordering::Relaxed);
        self.job_stop = Arc::new(AtomicBool::new(false));
    }

    /// Stops the run: the running steps end at their next item.
    #[func]
    fn cancel(&self) {
        self.cancel.store(true, Ordering::Relaxed);
    }
}

impl IafSetup {
    fn running(&self) -> bool {
        self.shared.lock().unwrap().running()
    }

    /// Runs `body` on its own thread with fresh rows for `steps`, the log also to `log_file` (after `header`).
    fn launch(
        &mut self,
        steps: Vec<Step>,
        header: &str,
        log_file: GString,
        prefix: String,
        tel: Option<SetupRun>,
        body: impl FnOnce(&Sink, &AtomicBool) -> Vec<(&'static str, State)> + Send + 'static,
    ) {
        *self.shared.lock().unwrap() = Shared {
            rows: steps
                .iter()
                .map(|s| Row {
                    id: s.id,
                    title: s.title,
                    required: s.required,
                    state: "waiting",
                    detail: String::new(),
                    fraction: 0.0,
                    expected: None,
                })
                .collect(),
            launched: true,
            ..Default::default()
        };
        let log_file = PathBuf::from(log_file.to_string());
        let file = (!log_file.as_os_str().is_empty())
            .then(|| {
                std::fs::create_dir_all(log_file.parent()?).ok()?;
                let mut f = std::fs::File::create(&log_file).ok()?;
                let _ = writeln!(f, "{header}");
                Some(Mutex::new(f))
            })
            .flatten();
        self.cancel = Arc::new(AtomicBool::new(false));
        let (shared, cancel) = (self.shared.clone(), self.cancel.clone());
        let busy = crate::workers::Busy::start();
        std::thread::spawn(move || {
            let _busy = busy;
            let sink = Sink(shared.clone(), prefix, file, tel);
            let _alone = alone(sink.1.as_ref(), &cancel, || {
                let line = "waiting for another setup in this folder to end";
                sink.write(line);
                shared.lock().unwrap().log.push(line.into());
            });
            let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| body(&sink, &cancel)));
            if let Some(t) = &sink.3 {
                t.finish(match &result {
                    Ok(states) if states.iter().any(|(_, s)| matches!(s, State::Cancelled)) => "cancelled",
                    Ok(states) if !states.iter().any(|(_, s)| matches!(s, State::Failed(_) | State::Blocked)) => "done",
                    _ => "failed",
                });
            }
            let mut sh = shared.lock().unwrap();
            sh.error = match result {
                Err(_) => "setup stopped: an internal error (panic)".into(),
                Ok(states) => states
                    .iter()
                    .filter(|(_, s)| matches!(s, State::Failed(_) | State::Blocked | State::Cancelled))
                    .map(|(id, s)| format!("{id}: {}", state_name(s).0))
                    .collect::<Vec<_>>()
                    .join(", "),
            };
            sh.done = true;
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_setup_at_a_time() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-lock-{}", std::process::id()));
        let go = AtomicBool::new(false);
        let first = alone(&dir, &go, || panic!("nothing to wait for")).unwrap();
        assert!(alone(&dir, &AtomicBool::new(true), || ()).is_none(), "cancelled while another runs");
        let t = std::thread::spawn(move || {
            std::thread::sleep(std::time::Duration::from_millis(300));
            drop(first);
        });
        let (t0, waited) = (std::time::Instant::now(), std::cell::Cell::new(false));
        assert!(alone(&dir, &go, || waited.set(true)).is_some());
        assert!(waited.get() && t0.elapsed().as_millis() >= 250, "waits for the first to end");
        t.join().unwrap();
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn a_run_is_running_until_its_thread_is_done() {
        // Between two steps every row is waiting or done, yet the run's thread is at work (the statemachines audit,
        // #5): a second start is refused until `done`.
        let row = |state| Row {
            id: "x",
            title: "",
            required: true,
            state,
            detail: String::new(),
            fraction: 0.0,
            expected: None,
        };
        let mut sh = Shared { rows: vec![row("done"), row("waiting")], launched: true, ..Default::default() };
        assert!(sh.running());
        sh.done = true;
        assert!(!sh.running());
        assert!(!Shared::default().running(), "nothing launched");
    }
}
