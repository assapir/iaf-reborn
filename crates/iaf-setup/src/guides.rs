//! The pilot guides (docs/guides, docs/front-end.md §14 "Pilot guide"): their pictures, real renders made by the game
//! itself (iaf-reborn/setup/guide_shots.gd, a few shots per process, several processes at once), then their PDFs
//! (iaf_tools::guide_pdf). Nothing outside the game is needed: a release bundle runs its own executable, a checkout
//! its Godot with --path. The pictures and PDFs hold the original art, so they stay under assets/ (never committed).
//!
//! A shot whose picture is up to date (its stamp, `<name>.stamp` beside it) is skipped. The stamp covers the shot's
//! entry in <jet>.shots.json, the shot script (in a checkout), Godot's version, the frame size and the data
//! (assets/install and assets/converted, the path and size of every file a shot can show: `shown`). Other game
//! code changes do not re-render (so setup runs again without rendering): `force` does. A night shot (`hour` in its
//! entry) also shows the city lights, which the scenery step makes last: its stamp holds the scenery's manifests too.

use anyhow::{Context, Result, bail};
use iaf_tools::progress::Progress;
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::time::{Duration, Instant};

/// The game's argument that runs the shot script (iaf-reborn/setup/guide_shots.gd, in the project so a bundle's .pck
/// has it) in place of the menu: menu/startup.gd. Not -s: Godot's export templates ignore a script on the command line.
const SHOTS_ARG: &str = "--guide-shots";
/// The frame (sharp crops, whatever the screen): GUIDE_SIZE overrides.
const SIZE: &str = "3840x2160";
/// Shots per process.
const BATCH: usize = 4;

/// How to start the game for a shot: its executable and the arguments before the script's.
#[derive(Clone, Debug)]
pub struct Game {
    pub exe: PathBuf,
    pub args: Vec<String>,
}

impl Game {
    /// The game this process is (the setup wizard, in-process): in a checkout (`repo` holds the project) Godot runs
    /// the project by --path; a release bundle's executable runs its own .pck.
    pub fn this_one(repo: &Path) -> Result<Game> {
        let exe = std::env::current_exe().context("the game's executable")?;
        Ok(Game { exe, args: project_args(repo) })
    }

    /// A checkout's Godot from the PATH (the iaf-setup CLI).
    pub fn checkout(repo: &Path) -> Game {
        Game { exe: "godot".into(), args: project_args(repo) }
    }
}

fn project_args(repo: &Path) -> Vec<String> {
    let p = repo.join("iaf-reborn");
    if p.join("project.godot").is_file() { vec!["--path".into(), p.to_string_lossy().into_owned()] } else { vec![] }
}

/// Which part of the guides a setup step makes: the night pictures wait for the scenery, the others do not.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Part {
    #[default]
    All,
    /// The pictures by day.
    Day,
    /// The pictures by night, then the PDFs.
    Night,
}

/// What to make: `jets` (empty: every guide), only the shots `only` (empty: all), `force` remakes what is up to date.
#[derive(Clone, Debug, Default)]
pub struct Options {
    pub jets: Vec<String>,
    pub only: Vec<String>,
    pub force: bool,
    pub part: Part,
}

/// The guides' pictures, then their PDFs.
pub fn make(
    repo: &Path,
    assets: &Path,
    game: &Game,
    o: &Options,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<()> {
    let docs = repo.join("docs/guides");
    let jets = if o.jets.is_empty() { iaf_tools::guide_pdf::all(&docs) } else { o.jets.clone() };
    shots(&docs, assets, game, &Options { jets: jets.clone(), ..o.clone() }, pr, cancel)?;
    if o.part == Part::Day {
        return Ok(());
    }
    iaf_tools::guide_pdf::make(&docs, assets, &jets, o.force, pr)
}

/// What the pictures are made with besides the data: the shot script, Godot's version and the frame size.
fn renderer(repo_script: &Path, game: &Game, size: &str) -> Vec<u8> {
    let mut v = std::fs::read(repo_script).unwrap_or_default();
    if let Ok(o) = Command::new(&game.exe).arg("--version").stderr(Stdio::null()).output() {
        v.extend(o.stdout);
    }
    v.extend(size.as_bytes());
    v
}

/// Every file of the data the pictures are made from, (path from `assets`, size) in a fixed order.
// ponytail: path and size, not the time, so identical regenerated data keeps the pictures; a same-size change goes
// unseen (force).
fn data_files(assets: &Path) -> Vec<(String, u64)> {
    fn walk(d: &Path, rel: &str, v: &mut Vec<(String, u64)>) {
        let Ok(rd) = std::fs::read_dir(d) else { return };
        let mut es: Vec<_> = rd.flatten().collect();
        es.sort_by_key(|e| e.file_name());
        for e in es {
            let name = e.file_name().to_string_lossy().into_owned();
            let rel = format!("{rel}/{name}");
            // std's metadata follows links, as the data's folders may be.
            let Ok(m) = std::fs::metadata(e.path()) else { continue };
            if m.is_dir() {
                if !name.starts_with('.') && !UNSEEN.contains(&rel.as_str()) {
                    walk(&e.path(), &rel, v);
                }
            // A step's .secs (its last run's seconds) changes every run.
            } else if !name.ends_with(".secs") {
                v.push((rel, m.len()));
            }
        }
    }
    let mut v = Vec::new();
    for top in ["install", "converted"] {
        walk(&assets.join(top), top, &mut v);
    }
    v
}

/// The guides' own output and what every shot's settings leave out (but the city lights by night: [`lights`]).
const UNSEEN: &[&str] = &["converted/guides", "converted/scenery", "converted/roads", "converted/models"];
/// The towns' names (the scenery step writes them): no shot shows them.
const PLACES: &str = "converted/terrain/theatre/places.json";

/// Whether a shot can show the file `rel` of [`data_files`]. Not what is added later and changes no picture: the
/// compressed copies of the tiles (`bc1`), the towns' names, the steps' marks, World scale Real's tiles (the game writes
/// them) and Modern IAF's data.
fn shown(rel: &str) -> bool {
    let Some(r) = rel.strip_prefix("converted/") else { return true };
    let marks = [".dds", ".dds.tmp", ".stamp", ".unfinished"];
    rel == OBJECTS
        || !(rel == PLACES
            || r.starts_with("terrain/moved_insets/")
            || marks.iter().any(|m| r.ends_with(m))
            || crate::SIM_CONVERTED.iter().any(|p| Path::new(r).starts_with(p)))
}

/// The object models' list, which Modern IAF adds its own key to: its size counts without it.
const OBJECTS: &str = "converted/objects/objects.json";

/// The stamps' common part: the renderer and the data a shot can show.
fn build_hash(renderer: &[u8], files: &[(String, u64)], assets: &Path) -> String {
    let objects = std::fs::read(assets.join(OBJECTS)).map(iaf_tools::scenery::without_sim);
    hash(renderer, files.iter().filter(|f| shown(&f.0)), objects.map_or(0, |b| b.len() as u64))
}

/// The forms it had before 25 December 2026, which held every file there was at that moment: with and without the
/// compressed tiles and the towns' names, written later in setup's first run. A picture made under one of them is
/// current and stays.
fn old_hashes(renderer: &[u8], files: &[(String, u64)]) -> [String; 4] {
    let objects = files.iter().find(|f| f.0 == OBJECTS).map_or(0, |f| f.1);
    [[false, false], [true, true], [true, false], [false, true]].map(|[dds, places]| {
        let there = |f: &&(String, u64)| (dds || !f.0.ends_with(".dds")) && (places || f.0 != PLACES);
        hash(renderer, files.iter().filter(there), objects)
    })
}

/// Whether the shot `e` shows the ground by night (the F-35I's `panel_night` looks over the sea: no town's lights).
fn night(e: &serde_json::Value) -> bool {
    !e["hour"].is_null()
}

/// What the city lights of a night shot were made from: the scenery's manifests (none without the scenery).
fn lights(assets: &Path) -> String {
    let mut h = Sha256::new();
    for f in ["manifest.json", "lights/manifest.json", "theatre.json"] {
        let b = std::fs::read(assets.join("converted/scenery").join(f)).unwrap_or_default();
        h.update(format!("{f} {}\n", b.len()));
        h.update(b);
    }
    format!("{:x}", h.finalize())
}

/// `objects`: the size [`OBJECTS`] counts with.
fn hash<'a>(renderer: &[u8], files: impl Iterator<Item = &'a (String, u64)>, objects: u64) -> String {
    let mut h = Sha256::new();
    h.update(renderer);
    for (rel, len) in files {
        let len = if rel == OBJECTS { objects } else { *len };
        h.update(format!("{rel} {len}\n").as_bytes());
    }
    format!("{:x}", h.finalize())
}

/// What every shot process shares.
#[derive(Clone, Copy)]
struct Shots<'a> {
    game: &'a Game,
    docs: &'a Path,
    assets: &'a Path,
    out: &'a Path,
    size: &'a str,
    cancel: &'a AtomicBool,
}

/// One process's shots: (jet, names).
type Job = (String, Vec<String>);

/// The pictures of `o.jets` that are not up to date into assets/converted/guides/shots/<jet>/; failures named at the
/// end with their Godot logs (kept under assets/logs).
fn shots(docs: &Path, assets: &Path, game: &Game, o: &Options, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let size = std::env::var("GUIDE_SIZE").unwrap_or_else(|_| SIZE.into());
    let repo_script = docs.join("../../iaf-reborn/setup/guide_shots.gd");
    let renderer = renderer(&repo_script, game, &size);
    let files = data_files(assets);
    let build = build_hash(&renderer, &files, assets);
    let lights = lights(assets);
    let old = std::cell::LazyCell::new(|| old_hashes(&renderer, &files));
    let out = assets.join("converted/guides/shots");
    let secs = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
    let logs = assets.join(format!("logs/guide-shots-{secs}-{}", std::process::id()));
    let mut jobs: Vec<Job> = vec![];
    let mut stamps = vec![];
    for jet in &o.jets {
        let file = docs.join(format!("{jet}.shots.json"));
        let list: serde_json::Value =
            serde_json::from_str(&std::fs::read_to_string(&file).context(file.display().to_string())?)?;
        let mut names = vec![];
        for e in list.as_array().into_iter().flatten() {
            let name = e["name"].as_str().unwrap_or("").to_string();
            let night = night(e);
            if !o.only.is_empty() && !o.only.contains(&name) || o.part == if night { Part::Day } else { Part::Night } {
                continue;
            }
            let of = |build: &str| format!("{:x}", Sha256::digest(format!("{build}{e}").as_bytes()));
            let stamp = if night { of(&format!("{build}{lights}")) } else { of(&build) };
            let pic = out.join(jet).join(&name);
            let mark = pic.with_extension("stamp");
            let was = std::fs::read_to_string(&mark).ok().filter(|_| !o.force && pic.with_extension("png").is_file());
            let current = was.as_ref() == Some(&stamp);
            // An old stamp of a night picture does not say whether the lights were there.
            if current || was.is_some_and(|w| !night && old.iter().any(|b| of(b) == w)) {
                if !current {
                    std::fs::write(&mark, &stamp).with_context(|| format!("{}", mark.display()))?;
                }
                pr.log(&format!("up to date: {jet}/{name}"));
                continue;
            }
            stamps.push((jet.clone(), name.clone(), stamp));
            names.push(name);
        }
        jobs.extend(names.chunks(BATCH).map(|c| (jet.clone(), c.to_vec())));
    }
    if jobs.is_empty() {
        pr.log("guide shots: all up to date");
        return Ok(());
    }
    std::fs::create_dir_all(&logs)?;
    let at_once = parallel();
    pr.log(&format!("guide shots: {} processes, {at_once} at once, into {}", jobs.len(), out.display()));
    let total = jobs.len();
    let queue = Mutex::new(jobs.into_iter().enumerate().collect::<Vec<_>>());
    let failed = Mutex::new(vec![]);
    let ctx = Shots { game, docs, assets, out: &out, size: &size, cancel };
    let done = Mutex::new(0usize);
    std::thread::scope(|s| {
        for _ in 0..at_once {
            s.spawn(|| {
                loop {
                    let Some((i, (jet, names))) = queue.lock().unwrap().pop() else { break };
                    if cancel.load(Ordering::Relaxed) {
                        break;
                    }
                    let log = logs.join(format!("{jet}-{}.log", names[0]));
                    let lines = run_one(&ctx, &jet, &names, &log);
                    let mut bad = false;
                    for l in &lines {
                        if l.starts_with("FAIL") || l.contains("SCRIPT ERROR") {
                            bad = true;
                            pr.warn(&format!("{l} [log: {}]", log.display()));
                        } else {
                            pr.log(l);
                        }
                    }
                    // The stamp only for a shot that passed every check.
                    for n in &names {
                        let stamp = out.join(&jet).join(format!("{n}.stamp"));
                        let ok = out.join(&jet).join(format!("{n}.png")).is_file()
                            && lines.iter().any(|l| l.starts_with(&format!("PASS shot {n} ")))
                            && !lines.iter().any(|l| l.starts_with(&format!("FAIL shot {n}:")));
                        let want = stamps.iter().find(|(j, m, _)| *j == jet && m == n).map(|x| &x.2);
                        match (ok, want) {
                            (true, Some(w)) => {
                                let _ = std::fs::write(&stamp, w);
                            }
                            _ => {
                                let _ = std::fs::remove_file(&stamp);
                            }
                        }
                    }
                    if bad {
                        failed.lock().unwrap().push((i, log));
                    }
                    let mut d = done.lock().unwrap();
                    *d += 1;
                    pr.fraction(*d as f32 / total as f32);
                }
            });
        }
    });
    if cancel.load(Ordering::Relaxed) {
        bail!("cancelled");
    }
    let mut failed = failed.into_inner().unwrap();
    if !failed.is_empty() {
        failed.sort();
        let list: Vec<String> = failed.iter().map(|(_, l)| format!("  {}", l.display())).collect();
        bail!("guide shots: {} processes failed; their Godot logs:\n{}", failed.len(), list.join("\n"));
    }
    let _ = std::fs::remove_dir_all(&logs); // kept only when something failed
    pr.log("guide shots: done");
    Ok(())
}

/// Processes at once: GUIDE_JOBS, else half the cores, at most one per 2 GB of free memory (Linux; elsewhere four).
fn parallel() -> usize {
    if let Some(n) = std::env::var("GUIDE_JOBS").ok().and_then(|v| v.parse::<usize>().ok()) {
        return n.max(1);
    }
    let cores = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(2);
    // ponytail: 2 GB per process is the measured peak (≈1.1 GB RSS) plus room; MemAvailable only on Linux.
    let mem = std::fs::read_to_string("/proc/meminfo")
        .ok()
        .and_then(|m| {
            m.lines().find(|l| l.starts_with("MemAvailable:"))?.split_whitespace().nth(1)?.parse::<usize>().ok()
        })
        .map(|kb| kb / 1_048_576 / 2)
        .unwrap_or(4);
    (cores / 2).min(mem).max(1)
}

/// The command for one process, its window never on the player's screen: on macOS the app started hidden (open -g -j:
/// it renders, no window takes the focus); on Linux inside a private headless GNOME compositor (mutter --headless in
/// its own D-Bus session) on its Xwayland, Vulkan on the GPU, or else under xvfb-run with Mesa's software present path
/// (the GPU renders, each frame is copied: slower). WAYLAND_DISPLAY names no socket, so Godot cannot fall back to the
/// desktop's compositor (docs/rendering.md §1.5). Linux with neither renders nothing: an error.
fn command(game: &Game, envs: &[(&str, String)], args: &[String]) -> Result<Command> {
    static RUN: AtomicU32 = AtomicU32::new(0);
    let all: Vec<String> = game.args.iter().chain(args).cloned().collect();
    let exe = real_path(&game.exe).to_string_lossy().into_owned();
    if cfg!(target_os = "macos")
        && let Some(i) = exe.find(".app/")
    {
        let mut c = Command::new("open");
        c.args(["-W", "-g", "-j", "-n", "-a", &exe[..i + 4]]);
        for (k, v) in envs {
            c.args(["--env", &format!("{k}={v}")]);
        }
        c.arg("--args").args(&all);
        return Ok(c);
    }
    let mut c = if !cfg!(target_os = "linux") {
        Command::new(&game.exe)
    } else if on_path("mutter") && on_path("dbus-run-session") {
        // A virtual monitor twice the 3840 x 2160 frame: mutter neither shrinks nor maximizes the window.
        let name = format!("iaf-hidden-{}-{}", std::process::id(), RUN.fetch_add(1, Ordering::Relaxed));
        let mut c = Command::new("dbus-run-session");
        c.env_remove("WAYLAND_DISPLAY");
        c.args(["--", "mutter", "--headless", "--wayland", "--virtual-monitor", "7680x4320", "--wayland-display"]);
        c.args([name.as_str(), "--", "env", "WAYLAND_DISPLAY=/nonexistent/iaf-no-desktop"]).arg(&game.exe);
        c
    } else if on_path("xvfb-run") {
        let mut c = Command::new("xvfb-run");
        c.args(["-a", "-s", "-screen 0 3840x2160x24"]).arg(&game.exe);
        c.env("WAYLAND_DISPLAY", "/nonexistent/iaf-no-desktop").env("MESA_VK_WSI_DEBUG", "sw,linear");
        c
    } else {
        bail!("the pictures render out of sight in mutter (GNOME) or xvfb-run: install mutter or the xvfb package")
    };
    if cfg!(target_os = "linux") {
        c.args(["--display-driver", "x11"]);
        c.env_remove("DISPLAY").env_remove("XAUTHORITY").env("NO_AT_BRIDGE", "1").env("GTK_A11Y", "none");
    }
    c.args(&all);
    for (k, v) in envs {
        c.env(k, v);
    }
    // In the caller's process group, so a Ctrl-C or a stopped setup stops the renders too.
    Ok(c)
}

fn on_path(name: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(name).is_file()))
}

/// The executable as a file: a bare name looked up on the PATH, links resolved (a macOS app is found by its
/// `.app/` folder in the real path).
fn real_path(exe: &Path) -> PathBuf {
    let found = if exe.components().count() == 1 {
        std::env::var_os("PATH").and_then(|p| {
            std::env::split_paths(&p)
                .map(|d| {
                    let f = d.join(exe);
                    let ext = std::env::consts::EXE_EXTENSION;
                    if ext.is_empty() { f } else { f.with_extension(ext) }
                })
                .find(|f| f.is_file())
        })
    } else {
        None
    };
    let p = found.unwrap_or_else(|| exe.to_path_buf());
    std::fs::canonicalize(&p).unwrap_or(p)
}

/// Stops a process: Godot by its log file (under mutter or xvfb-run, which then end and take their servers along; the
/// hidden macOS app, which `open` only waits for), then the process itself if it is still there after 10 s.
fn stop(child: &mut Child, log: &Path) {
    #[cfg(unix)]
    let _ = Command::new("pkill").args(["-KILL", "-f", "--", &format!("--log-file {}", log.display())]).status();
    #[cfg(not(unix))]
    let _ = log;
    for _ in 0..10 {
        if child.try_wait().ok().flatten().is_some() {
            return;
        }
        std::thread::sleep(Duration::from_secs(1));
    }
    let _ = child.kill();
    let _ = child.wait();
}

/// Runs one process's shots; its PASS / FAIL / GUIDE_INFO / SCRIPT ERROR lines, and a FAIL line when it crashed or
/// was stopped. A process that runs past GUIDE_TIMEOUT s per shot (default 600) is stopped; one that printed its
/// RESULT and is still there 30 s later (Godot's Wayland exit race, docs/rendering.md §1.5) is stopped too, its
/// pictures kept.
fn run_one(r: &Shots, jet: &str, names: &[String], log: &Path) -> Vec<String> {
    let Shots { game, docs, assets, out, size, cancel } = *r;
    let envs = [
        ("GUIDE_JSON", docs.join(format!("{jet}.shots.json")).to_string_lossy().into_owned()),
        ("GUIDE_SHOTS", names.join(",")),
        ("GUIDE_OUT", out.join(jet).to_string_lossy().into_owned()),
        ("GUIDE_SIZE", size.to_string()),
        ("IAF_DEFAULT_SETTINGS", "1".into()),
        ("IAF_ASSETS_DIR", assets.to_string_lossy().into_owned()),
    ];
    let args: Vec<String> =
        ["--log-file", &log.to_string_lossy(), "--resolution", SIZE, "--audio-driver", "Dummy", "--", SHOTS_ARG]
            .map(String::from)
            .to_vec();
    let _ = std::fs::create_dir_all(out.join(jet));
    let mut note = None;
    match command(game, &envs, &args)
        .and_then(|mut c| c.stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(Into::into))
    {
        Err(e) => note = Some(format!("FAIL {jet} {}: could not start the game: {e:#}", names.join(","))),
        Ok(mut child) => {
            let per = std::env::var("GUIDE_TIMEOUT").ok().and_then(|v| v.parse().ok()).unwrap_or(600u64);
            let limit = Duration::from_secs(per * names.len() as u64);
            let t0 = Instant::now();
            let mut result_at = None;
            while child.try_wait().ok().flatten().is_none() {
                std::thread::sleep(Duration::from_secs(1));
                if cancel.load(Ordering::Relaxed) {
                    stop(&mut child, log);
                    break;
                }
                let has_result =
                    std::fs::read_to_string(log).is_ok_and(|l| l.lines().any(|x| x.starts_with("RESULT ")));
                if has_result {
                    let at = *result_at.get_or_insert_with(Instant::now);
                    if at.elapsed() > Duration::from_secs(30) {
                        note = Some(format!(
                            "NOTE {jet} {}: still running 30 s after its RESULT, stopped",
                            names.join(",")
                        ));
                        stop(&mut child, log);
                    }
                } else if t0.elapsed() > limit {
                    note =
                        Some(format!("FAIL {jet} {}: no RESULT after {} s, stopped", names.join(","), limit.as_secs()));
                    stop(&mut child, log);
                }
            }
        }
    }
    let text = std::fs::read_to_string(log).unwrap_or_default();
    let mut lines: Vec<String> = text
        .lines()
        .filter(|l| {
            l.starts_with("PASS shot")
                || l.starts_with("FAIL shot")
                || l.starts_with("GUIDE_INFO")
                || l.contains("SCRIPT ERROR")
        })
        .map(String::from)
        .collect();
    let failed_note = note.as_ref().is_some_and(|n| n.starts_with("FAIL"));
    lines.extend(note);
    if !text.lines().any(|l| l.starts_with("RESULT ")) && !failed_note && !cancel.load(Ordering::Relaxed) {
        lines.push(format!("FAIL {jet} {}: Godot ended without a RESULT line", names.join(",")));
    }
    lines
}

#[cfg(test)]
mod tests {
    use super::*;

    /// What other steps add later, a play or Modern IAF's setup writes leaves the pictures' stamp as it is; a tile
    /// another size does not. The stamps of the form before are known.
    #[test]
    fn stamps_follow_what_the_shots_show() {
        let a = std::env::temp_dir().join(format!("iaf-guide-stamps-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&a);
        let put = |p: &str, text: &str| {
            let p = a.join(p);
            std::fs::create_dir_all(p.parent().unwrap()).unwrap();
            std::fs::write(p, text).unwrap();
        };
        put("install/iaf.ibx", "x");
        put("converted/terrain/theatre/L0/c_1_2.jpg", "tile");
        put("converted/imagery/mapi2015/L1/c_1_2.jpg", "photo");
        let objects = serde_json::json!({"default6_1.bdb": {"1": "a/b.gltf"}});
        put("converted/objects/objects.json", &serde_json::to_string_pretty(&objects).unwrap());
        let now = || build_hash(b"godot", &data_files(&a), &a);
        let first = now();
        let before = old_hashes(b"godot", &data_files(&a));
        put("converted/terrain/theatre/L0/c_1_2.dds", "dds");
        put("converted/imagery/mapi2015/L1/c_1_2.dds", "dds");
        put(PLACES, "[]");
        assert!(old_hashes(b"godot", &data_files(&a)).contains(&before[1]), "made before the .dds and the places");
        for p in ["guides/f16.pdf", "scenery/manifest.json", "launcher.stamp", "terrain/moved_insets/L0/c_1_2.jpg"] {
            put(&format!("converted/{p}"), "x");
        }
        for p in ["own/planes/f16i/f16i.glb", "terrain/israel/meta.json", "missions/sim.bdb.json"] {
            put(&format!("converted/{p}"), "x");
        }
        let mut with = objects.clone();
        with["sim.bdb"] = serde_json::json!({"3": "f16i.gltf"});
        put("converted/objects/objects.json", &serde_json::to_string_pretty(&with).unwrap());
        assert_eq!(now(), first, "nothing a shot shows");
        put("converted/imagery/mapi2015/L1/c_1_2.jpg", "another photo");
        assert_ne!(now(), first, "a tile");
        std::fs::remove_dir_all(&a).unwrap();
    }

    /// A picture by day with a stamp of the form before stays and gets today's; one by night is made again, and again
    /// when the city lights come. `Part` tells them apart. The run is cancelled, so a picture to make is an error and
    /// no game starts.
    #[test]
    fn old_stamps_count_by_day_only() {
        let a = std::env::temp_dir().join(format!("iaf-guide-shots-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&a);
        let (docs, assets) = (a.join("repo/docs/guides"), a.join("assets"));
        let out = assets.join("converted/guides/shots/f16");
        for d in [&docs, &out, &assets.join("install"), &assets.join("converted/scenery/lights")] {
            std::fs::create_dir_all(d).unwrap();
        }
        std::fs::write(assets.join("install/iaf.ibx"), "x").unwrap();
        std::fs::write(assets.join("converted/keys.stamp"), "in the form before only").unwrap();
        let list = serde_json::json!([{"name": "hud", "mission": 231}, {"name": "night", "mission": 231, "hour": 1}]);
        std::fs::write(docs.join("f16.shots.json"), list.to_string()).unwrap();
        let game = Game { exe: a.join("no-game"), args: vec![] };
        let size = std::env::var("GUIDE_SIZE").unwrap_or_else(|_| SIZE.into());
        let files = data_files(&assets);
        let old = &old_hashes(&renderer(&a.join("no-script"), &game, &size), &files)[1];
        let mark = |n: &str| out.join(format!("{n}.stamp"));
        for (e, n) in list.as_array().unwrap().iter().zip(["hud", "night"]) {
            std::fs::write(out.join(format!("{n}.png")), "x").unwrap();
            std::fs::write(mark(n), format!("{:x}", Sha256::digest(format!("{old}{e}")))).unwrap();
        }
        let was = std::fs::read_to_string(mark("hud")).unwrap();
        let run = |part: Part| {
            let o = Options { jets: vec!["f16".into()], part, ..Default::default() };
            shots(&docs, &assets, &game, &o, &iaf_tools::progress::Stdout, &AtomicBool::new(true))
        };
        run(Part::Day).unwrap();
        let now = std::fs::read_to_string(mark("hud")).unwrap();
        assert_ne!(now, was, "today's form");
        run(Part::Day).unwrap();
        assert!(run(Part::Night).is_err() && run(Part::All).is_err(), "the lights may be missing in it");
        // Made without the scenery, it stays until the lights are there.
        let build = build_hash(&renderer(&a.join("no-script"), &game, &size), &files, &assets);
        let stamp = |e: &serde_json::Value| format!("{:x}", Sha256::digest(format!("{build}{}{e}", lights(&assets))));
        std::fs::write(mark("night"), stamp(&list[1])).unwrap();
        run(Part::All).unwrap();
        std::fs::write(assets.join("converted/scenery/lights/manifest.json"), "{}").unwrap();
        run(Part::Day).unwrap();
        assert!(run(Part::Night).is_err(), "the lights came");
        std::fs::remove_dir_all(&a).unwrap();
    }
}
