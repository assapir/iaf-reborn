//! Modern IAF's data compilers (modern-iaf/docs/data-formats.md), through setup's step graph: every step a command
//! names runs as the setup wizard runs it (the steps before it first when they are not up to date), and writes the
//! stamp the wizard reads, so a step built here is "up to date" there (modern-iaf/docs/setup.md §3). Outputs built
//! before by a run that wrote no stamp are adopted when they are current (`iaf_setup::sim_adopt`).
//!
//! `iaf-sim <terrain|terrain-iran|db|missions|own|fm|airbases|models|scenery|textures|all> [assets-dir (assets)] [--redo]`
//! (run from the repo root: the data is `modern-iaf/data`)
//! `iaf-sim adopt [assets-dir (assets)]`: only stamp the current outputs built without a stamp; prints each step's state
//! `iaf-sim terrain --box E0 N0 E1 N1 | --out <dir> [--threads N] [assets-dir]`: a theatre elsewhere (tests, studies):
//!   not the theatre setup reads, so not a step and not stamped
//! `iaf-sim voices [--he] [--only <part of a file name>]` / `iaf-sim voices --say <role> <mode> <text> <out.ogg>`
//!
//! - `terrain`: the theatre (modern-iaf/docs/terrain.md) → `converted/terrain/israel/`;
//! - `terrain-iran`: the Epic Fury map east of it (terrain.md §18) → `converted/terrain/iran/`; optional and off in
//!   setup until ticked: naming it here ticks it (`setup.json` "included"). A tree built elsewhere and copied in is
//!   stamped up to date with nothing read or fetched;
//! - `db`: the units and weapons → `converted/missions/sim.bdb.json`, `converted/objects/objects.json` ("sim.bdb"),
//!   `converted/own/resource/weaponsmotion/weapons.ibx`;
//! - `missions`: the missions → `converted/modern-iaf/missions/<id>.json` + `missionlist.json`;
//! - `airbases`: the five bases into the theatre's frame (modern-iaf/docs/airbases.md "In the game") →
//!   `converted/terrain/israel/airbases.json` + masks, `converted/own/iaf.ibx`, `converted/own/terraintype.dat`;
//! - `scenery`: the buildings, trees, roads and city lights' stand-ins (modern-iaf/docs/scenery.md) →
//!   `converted/terrain/israel/scenery/`, `converted/terrain/israel/roads/`; needs GDAL;
//! - `fm`: the jets' flight data (modern-iaf/docs/flight-model.md) → `converted/own/resource/md/`;
//! - `models`: the F-15I Ra'am from the FlightGear F-15 (download) → `converted/own/planes/f15i/`;
//! - `own`: the sound table and clips, the key table, the cockpit display data, the aircraft descriptors of the F-16, the MiG-29A
//!   and the Yak-130;
//! - `textures`: the CC0 ground and model textures (download);
//! - `all`: every step of the wizard's plan;
//! - `voices`: Kokoro text to speech through Betty's chain or the radio chain (modern-iaf/docs/sound.md §5) →
//!   the clips in `modern-iaf/data/sounds/`, then `own`; needs ffmpeg and the Python of
//!   `tools/modern-iaf/kokoro_tts.py` (`IAF_KOKORO_PYTHON`); `voices --he`: the Hebrew radio clips by BlueTTS
//!   (`tools/modern-iaf/blue_tts.py`, `IAF_BLUE_PYTHON`) into `modern-iaf/data/sounds/he/`.

use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use iaf_setup::{Events, Print, SimCtx, SimInputs, State, Step};
use iaf_telemetry::collect::{SetupRun, StepState};
use iaf_tools::progress::Stdout;
use iaf_tools::{sim_terrain, sim_voices};

/// A theatre over another box or into another folder (`--box`, `--out`): not a setup step, no stamp.
fn terrain_elsewhere(args: &[String], cancel: &AtomicBool) -> Result<()> {
    let mut assets = PathBuf::from("assets");
    let (mut area, mut out, mut threads) = (sim_terrain::BOX, None, iaf_tools::progress::threads());
    let mut it = args.iter();
    while let Some(a) = it.next() {
        let mut val = || it.next().with_context(|| format!("{a}: value missing"));
        match a.as_str() {
            "--box" => {
                for v in &mut area {
                    *v = val()?.parse()?;
                }
            }
            "--out" => out = Some(PathBuf::from(val()?)),
            "--threads" => threads = val()?.parse()?,
            _ if !a.starts_with("--") => assets = PathBuf::from(a),
            _ => bail!("unknown option {a}"),
        }
    }
    let run = sim_terrain::Run {
        out: out.unwrap_or_else(|| assets.join("converted/terrain/israel")),
        dem_cache: assets.join(iaf_tools::imagery_run::DEM_CACHE),
        s2_cache: assets.join(iaf_tools::imagery_run::S2_CACHE),
        sheet_index: assets.join("converted/imagery/.work/mapi2015/sheets.tsv"),
        sheets: assets.join("source/imagery/mapi2015"),
        airbases: PathBuf::from("modern-iaf/data/airbases"),
        osm: assets.clone(),
        area,
        detail: sim_terrain::DETAIL,
        threads,
    };
    sim_terrain::terrain(&run, &Stdout, cancel)
}

fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some("voices") {
        let (data, repo) = (Path::new("modern-iaf/data"), Path::new("."));
        if let [o, role, mode, text, out] = &args[1..]
            && o == "--say"
        {
            return sim_voices::say(data, repo, role, mode, text, Path::new(out));
        }
        let (mut he, mut force, mut only) = (false, false, None);
        let mut rest = args[1..].iter();
        while let Some(a) = rest.next() {
            match a.as_str() {
                "--he" => he = true,
                "--force" => force = true,
                "--only" if only.is_none() && !rest.as_slice().is_empty() => only = rest.next().map(String::as_str),
                _ => bail!(
                    "usage: iaf-sim voices [--he] [--only <part of a file name>] [--force] \
                     | --say <role> <mode> <text> <out.ogg>"
                ),
            }
        }
        let run = if he { sim_voices::voices_he } else { sim_voices::voices };
        return run(data, repo, Path::new("assets"), only, force, &Stdout, &AtomicBool::new(false));
    }
    let cmd = args.first().map(String::as_str).unwrap_or("");
    if cmd == "terrain" && args.iter().any(|a| a == "--box" || a == "--out") {
        return terrain_elsewhere(&args[1..], &AtomicBool::new(false));
    }
    let ids: &[&str] = match cmd {
        "terrain" => &["sim-terrain"],
        "terrain-iran" => &[iaf_setup::IRAN],
        "db" => &["sim-db"],
        "missions" => &["sim-missions"],
        "own" => &["sim-own"],
        "fm" => &["sim-fm"],
        "airbases" => &["sim-airbases"],
        "scenery" => &["sim-scenery"],
        "textures" => &["sim-textures"],
        "models" => &["sim-models"],
        "all" | "adopt" => &[],
        _ => bail!(
            "usage: iaf-sim <terrain|terrain-iran|db|missions|own|fm|airbases|models|scenery|textures|all|adopt> [assets-dir (assets)] [--redo]\n       \
             iaf-sim terrain --box E0 N0 E1 N1 | --out <dir> [--threads N] [assets-dir]\n       \
             iaf-sim voices [--he] [--only <part>] | --say <role> <mode> <text> <out.ogg>"
        ),
    };
    let redo = args.iter().any(|a| a == "--redo");
    if let Some(a) = args[1..].iter().find(|a| a.starts_with("--") && *a != "--redo") {
        bail!("unknown option {a}");
    }
    let dirs: Vec<&String> = args[1..].iter().filter(|a| !a.starts_with("--")).collect();
    if dirs.len() > 1 {
        bail!("one assets folder only (the data is modern-iaf/data): {dirs:?}");
    }
    let assets = PathBuf::from(dirs.first().map_or("assets", |a| a.as_str()));
    let repo = std::env::current_dir()?;
    if !repo.join("modern-iaf/data").is_dir() {
        bail!("run iaf-sim from the repo root (modern-iaf/data not found)");
    }
    let mut excluded = iaf_setup::sim_excluded(&assets);
    // An optional step named here is wanted: ticked, as in the wizard.
    if excluded.iter().any(|e| ids.contains(&e.as_str())) {
        excluded.retain(|e| !ids.contains(&e.as_str()));
        iaf_setup::save_sim_excluded(&assets, &excluded)?;
    }
    let excluded: Vec<&str> = excluded.iter().map(String::as_str).collect();
    // The wizard's choices: the Survey photo (from the sheets on disk; iaf-sim downloads none), the optional steps it
    // left out.
    let inputs = SimInputs { survey: true, ..SimInputs::default() }.without(&excluded);
    let plan = iaf_setup::sim_plan(&inputs);
    let ctx = SimCtx { assets, repo, inputs };
    if cmd == "adopt" {
        let adopted = iaf_setup::sim_adopt(&plan, &ctx);
        println!("adopted: {}", if adopted.is_empty() { "none".to_string() } else { adopted.join(", ") });
        for (id, up) in iaf_setup::sim_preview(&plan, &ctx) {
            println!("  {id:15} {}", if up { "up to date" } else { "will run" });
        }
        return Ok(());
    }
    if let Some(id) = ids.iter().find(|id| !plan.iter().any(|s| s.id == **id)) {
        bail!("{id} is left out in setup (assets/converted/modern-iaf/setup.json)");
    }
    // A step run alone goes through the same graph, so it writes the stamp the wizard reads.
    let steps = if ids.is_empty() { plan } else { iaf_setup::only(&plan, ids) };
    let named = |id: &str| redo && (ids.is_empty() || ids.contains(&id));
    let optional: Vec<&str> = steps.iter().filter(|s| !s.required).map(|s| s.id).collect();
    let tel = setup_telemetry(&ctx.repo).map(|t| SetupRun::start(t, &ctx.assets, &optional));
    let states = iaf_setup::sim_run(&steps, &ctx, &named, &Recorded(tel.as_ref()), &AtomicBool::new(false));
    if let Some(t) = &tel {
        let cancelled = states.iter().any(|(_, s)| matches!(s, State::Cancelled));
        let failed = states.iter().any(|(_, s)| matches!(s, State::Failed(_) | State::Blocked));
        t.finish(if cancelled {
            "cancelled"
        } else if failed {
            "failed"
        } else {
            "done"
        });
    }
    let mut failed = false;
    for (id, s) in &states {
        println!("  {id:15} {s:?}");
        failed |= matches!(s, State::Failed(_) | State::Blocked | State::Cancelled);
    }
    if failed {
        bail!("not finished");
    }
    Ok(())
}

/// The game's telemetry folder when the player answered "Send" for usage data (modern-iaf/docs/telemetry-plan.md §4.7:
/// the command line reads the game's answer and never asks); none in a test run. The build is the checkout's commit.
fn setup_telemetry(repo: &Path) -> Option<iaf_telemetry::Telemetry> {
    let dir = iaf_telemetry::game_dir()?.join("telemetry");
    let commit = std::process::Command::new("git")
        .args(["rev-parse", "--short", "HEAD"])
        .current_dir(repo)
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned())?;
    let t = iaf_telemetry::Telemetry::new(dir, &commit, "dev");
    (iaf_telemetry::may_send() && t.consent(iaf_telemetry::Group::Usage) == Some(true)).then_some(t)
}

/// Print's lines, and each step's state and log line into the setup's events.
struct Recorded<'a>(Option<&'a SetupRun>);

impl Events for Recorded<'_> {
    fn state(&self, step: &Step, state: &State) {
        Print.state(step, state);
        let s = match state {
            State::Running => StepState::Running,
            State::Done => StepState::Done,
            State::Skipped(_) => StepState::Skipped,
            State::Failed(w) => StepState::Failed(w),
            State::Cancelled => StepState::Cancelled,
            State::Waiting | State::UpToDate | State::Blocked => return,
        };
        if let Some(t) = self.0 {
            t.state(step.id, s);
        }
    }
    fn log(&self, step: &Step, line: &str) {
        Print.log(step, line);
        if let Some(t) = self.0 {
            t.log(step.id, line);
        }
    }
}
