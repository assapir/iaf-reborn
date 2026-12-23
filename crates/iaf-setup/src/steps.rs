//! The steps' work, through the iaf-tools library (outside programs as child processes).

use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use iaf_tools::convert::{self, Options};
use iaf_tools::imagery_run::{self, MAPI2015, Run, SENTINEL2};
use iaf_tools::progress::{Progress, check, par_map, threads};
use iaf_tools::{f15, foliage, terrain, thirdparty};

use crate::bodies::{self, Quiet, remove_dir};
use crate::{Ctx, Hebrew, Imagery, Outcome, Step};

/// The cockpits setup converts (every flyable jet).
pub const COCKPITS: [&str; 9] = ["f16", "f15", "f4-2000", "phantom", "cfir", "lavi", "mirage", "mig23", "mig29"];

/// What the setup writes under `assets/` (folders and files), which the CD launcher's UNINSTALL removes
/// (docs/setup.md "Uninstall"), `converted` but for [`SIM_CONVERTED`]. Anything else there (the decompile, the
/// manuals) stays.
pub const OUTPUTS: &[&str] = &[
    "install",
    "install.stamp",
    "install.secs",
    "install.unfinished",
    "v1.0",
    "v1.1",
    "v1.1.stamp",
    "v1.1.secs",
    "v1.1.unfinished",
    "patch",
    "converted",
    "packs-none",
    "hebrew-cd",
    "hebrew-cd-pick",
    "setup.json",
    "setup.lock",
];

/// Modern IAF's compiled data and its stamps (in `modern-iaf`) under `assets/converted`, as its game reads them
/// (modern-iaf/sim_settings.gd `OWN_CONVERTED`): the 1998 game's UNINSTALL keeps them. `objects/objects.json` is
/// shared (Modern IAF's key "sim.bdb" in it).
pub const SIM_CONVERTED: &[&str] =
    &["own", "terrain/israel", "terrain/iran", "modern-iaf", "missions/sim.bdb.json", "objects/objects.json"];

/// What the setup keeps on an uninstall unless asked: the imported packs (the pack zips may be gone) and the
/// downloads (imagery: hours and tens of GB to fetch again; the scenery's and the F-15's sources; the third-party
/// textures).
pub const KEPT: &[&str] =
    &["packs", "source/imagery", "source/scenery", "source/roads", "source/f15", "source/ambientcg", "thirdparty"];

/// Removes the setup's outputs ([`OUTPUTS`]) from `assets`, Modern IAF's ([`SIM_CONVERTED`]) kept, and with
/// `everything` the [`KEPT`] ones too; a missing one is fine.
pub fn uninstall(assets: &Path, everything: bool) -> Result<()> {
    let kept: &[&str] = if everything { KEPT } else { &[] };
    for name in OUTPUTS.iter().chain(kept) {
        let p = assets.join(name);
        if *name == "converted" && p.is_dir() {
            remove_except(assets, &p, SIM_CONVERTED)?;
        } else if p.is_dir() {
            remove_dir(assets, &p)?;
        } else if p.exists() {
            std::fs::remove_file(&p).with_context(|| format!("removing {}", p.display()))?;
        }
    }
    Ok(())
}

/// Removes everything in `dir` but the paths `keep` (relative to `dir`, `/` between their parts), then `dir` itself
/// when that left it empty.
fn remove_except(assets: &Path, dir: &Path, keep: &[&str]) -> Result<()> {
    for e in std::fs::read_dir(dir).with_context(|| format!("reading {}", dir.display()))?.flatten() {
        let (p, name) = (e.path(), e.file_name().to_string_lossy().into_owned());
        let inner: Vec<&str> = keep.iter().filter_map(|k| k.strip_prefix(name.as_str())?.strip_prefix('/')).collect();
        if keep.contains(&name.as_str()) {
            continue;
        } else if p.is_dir() && !inner.is_empty() {
            remove_except(assets, &p, &inner)?;
        } else if p.is_dir() {
            remove_dir(assets, &p)?;
        } else {
            std::fs::remove_file(&p).with_context(|| format!("removing {}", p.display()))?;
        }
    }
    let _ = std::fs::remove_dir(dir); // only when empty
    Ok(())
}

/// The bytes of the files under `p` (a file: its size; missing: 0), for the wizard's expected size.
pub fn disk_bytes(p: &Path) -> u64 {
    let files = if p.is_dir() { iaf_tools::walk_files(p).unwrap_or_default() } else { vec![p.to_path_buf()] };
    files.iter().filter_map(|f| std::fs::metadata(f).ok()).map(|m| m.len()).sum()
}

/// The launcher step's script under the repo.
#[cfg(not(windows))]
pub(crate) const LAUNCHER: &str = "tools/install-launcher.sh";
#[cfg(windows)]
pub(crate) const LAUNCHER: &str = r"tools\windows\install-launcher.ps1";

/// The launcher step's command: tools/install-launcher.sh (it reads XDG_DATA_HOME itself).
#[cfg(not(windows))]
fn launcher(ctx: &Ctx) -> Command {
    Command::new(ctx.repo.join(LAUNCHER))
}

/// The launcher step's command: Start Menu shortcuts (with XDG_DATA_HOME set: into a folder there instead).
#[cfg(windows)]
fn launcher(ctx: &Ctx) -> Command {
    let script = plain_path(&ctx.repo.join(LAUNCHER));
    let mut c = Command::new("powershell");
    c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", &script]);
    if let Some(x) = std::env::var_os("XDG_DATA_HOME") {
        c.args(["-Menu", &plain_path(&Path::new(&x).join("Start Menu"))]);
    }
    c
}

/// `p` without Windows' verbatim prefix (`\\?\C:\…` → `C:\…`, `\\?\UNC\server\…` → `\\server\…`): PowerShell's
/// -File leaves a verbatim script's $PSScriptRoot empty.
#[cfg(windows)]
fn plain_path(p: &Path) -> String {
    let s = p.to_string_lossy();
    if let Some(unc) = s.strip_prefix(r"\\?\UNC\") {
        format!(r"\\{unc}")
    } else {
        s.strip_prefix(r"\\?\").unwrap_or(&s).to_string()
    }
}

/// Runs `cmd`, its output lines into the step's log.
fn child(mut cmd: Command, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let name = format!("{:?}", cmd.get_program());
    let mut c = cmd.stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().with_context(|| format!("running {name}"))?;
    let (out, err) = (c.stdout.take().context("stdout")?, c.stderr.take().context("stderr")?);
    std::thread::scope(|s| {
        s.spawn(|| BufReader::new(err).lines().map_while(Result::ok).for_each(|l| pr.warn(&l)));
        BufReader::new(out).lines().map_while(Result::ok).for_each(|l| pr.log(&l));
    });
    let status = c.wait()?;
    check(cancel)?;
    if !status.success() {
        bail!("{name} failed ({status})");
    }
    Ok(())
}

pub(crate) fn run(step: &Step, ctx: &Ctx, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let a = &ctx.assets;
    let install = a.join("install");
    let conv = a.join("converted");
    let up = Options { upscale: true, smooth: false };
    let smooth = Options { upscale: true, smooth: true };
    let he = ctx.inputs.hebrew != Hebrew::None;
    // Without Hebrew content the converters see no pack (a pack left by an earlier run is not used).
    let packs = if he { a.join("packs") } else { a.join("packs-none") };
    match step.id {
        "extract" => bodies::extract(ctx, pr, cancel)?,
        "patch" => bodies::patch(ctx, pr, cancel)?,
        "fonts" => convert::fonts(&install, &conv.join("fonts"), pr, cancel)?,
        "cockpits" => {
            par_map(&COCKPITS, cancel, |c| {
                convert::cockpit(&install, c, &conv.join("cockpits").join(c), &up, pr, cancel)
            })?;
        }
        "hebrew" => bodies::hebrew(ctx, pr, cancel)?,
        "briefings" => convert::briefings(&install, &packs, &conv.join("briefings"), &up, pr, cancel)?,
        "reference" => convert::reference(&install, &conv.join("reference"), &up, pr, cancel)?,
        "menu" => convert::menu(&install, None, &conv.join("menu"), &up, pr, cancel)?,
        "menu_he" => convert::menu(&install, Some(&a.join("packs/he")), &conv.join("menu_he"), &up, pr, cancel)?,
        "arm" => bodies::arm(ctx, pr, cancel)?,
        "keys" => convert::keys(&install, &packs, &conv.join("keys.json"), pr, cancel)?,
        "missions" => convert::missions(&install, &conv.join("missions"), pr, cancel)?,
        "aircraft" => convert::aircraft(&install, &conv.join("missions"), &conv.join("planes"), &smooth, pr, cancel)?,
        "objects" => convert::objects(&install, &conv.join("missions"), &conv.join("objects"), &smooth, pr, cancel)?,
        "theatre" => {
            remove_dir(a, &conv.join("terrain/israel_l4"))?; // the old Israel-only layout
            terrain::theatre(
                &install.join("resource/terrain/map.ptt"),
                &conv.join("terrain/theatre"),
                threads(),
                pr,
                cancel,
            )?;
        }
        "airbases" => {
            terrain::airbases(&install, &conv.join("terrain/theatre"), &conv.join("terrain"), None, pr, cancel)?
        }
        "extras" => {
            let out = conv.join("extras/cockpit");
            let isr = install.join("resource/cockpits/isr.bmp");
            let data = ctx.repo.join("modern-iaf/data");
            iaf_tools::sim_cockpit::extras(&data, &out, Some(&isr), pr, cancel).map(|_| ())?
        }
        "icon" => convert::icon(&install, &conv.join("icon.png"), pr, cancel)?,
        // A release bundle (docs/release.md) has no launcher script: the game's own folder or app is the launcher.
        "launcher" if !ctx.repo.join(LAUNCHER).is_file() => {
            return Ok(Outcome::Skipped("a release bundle: the game is its own launcher".into()));
        }
        "launcher" => child(launcher(ctx), pr, cancel)?,
        "sentinel2" | "mapi2015" => return imagery(step, ctx, pr, cancel),
        "textures" => return textures_into(a, pr, cancel),
        "scenery-fetch" => {
            let list = ctx.inputs.scenery_kinds.downloads();
            let scenery = scenery_fetch(&list, &a.join("source/scenery"), SCENERY_PROBE, pr, cancel)?;
            // The road layer's other countries (docs/scenery.md §1.1), each optional.
            // The rest of the theatre's sources (docs/scenery.md §1.7), each optional.
            let kinds = ctx.inputs.scenery_kinds;
            let src = a.join("source/scenery");
            if matches!(scenery, Outcome::Skipped(_))
                || (thirdparty::ROADS.iter().all(|d| thirdparty::file_done(&a.join("source/roads"), d))
                    && kinds.theatre_downloads().iter().all(|d| thirdparty::file_done(&src, d)))
            {
                return Ok(scenery);
            }
            iaf_tools::roads::fetch(a, pr, cancel)?;
            iaf_tools::scenery::fetch_theatre(a, kinds, pr, cancel)?;
            return Ok(Outcome::Done);
        }
        "scenery" => return scenery(a, ctx.inputs.scenery_kinds, pr, cancel),
        "models" => return f15(a, F15_PROBE, pr, cancel),
        "bc1" => {
            let mut dirs = vec![conv.join("terrain/theatre")];
            // Only the imagery layers the game is set to show (each layer's .dds is ~4.5 GB); without the game's
            // settings every converted layer. A layer chosen later loads through the CPU fallback until the next run.
            let chosen = game_imagery_layers();
            if let Ok(rd) = std::fs::read_dir(conv.join("imagery")) {
                dirs.extend(rd.flatten().map(|e| e.path()).filter(|p| {
                    let name = p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
                    p.is_dir() && !name.starts_with('.') && chosen.as_ref().is_none_or(|c| c.contains(&name))
                }));
            }
            dirs.sort();
            if iaf_tools::bc1::trees(&dirs, pr, cancel)? == 0 {
                return Ok(Outcome::UpToDate);
            }
        }
        "imagery-refresh" => {
            let mut any = false;
            for spec in [&SENTINEL2, &MAPI2015] {
                let id = if std::ptr::eq(spec, &SENTINEL2) { "sentinel2" } else { "mapi2015" };
                let chosen = ctx.inputs.imagery.iter().any(|m| {
                    matches!((m, id), (Imagery::Sentinel2, "sentinel2") | (Imagery::Mapi2015 { .. }, "mapi2015"))
                });
                if chosen || !a.join("converted/imagery").join(id).is_dir() {
                    continue;
                }
                if id == "mapi2015" && !a.join("source/imagery/mapi2015").is_dir() {
                    pr.warn("the Survey sheets are not here (assets/source/imagery/mapi2015): the mapi2015 units keep their older rules");
                    continue;
                }
                let mut r = imagery_job(ctx, spec, true);
                r.stale = true;
                if imagery_run::run(&r, pr, cancel)?.to_convert > 0 {
                    r.dry_run = false;
                    imagery_run::run(&r, pr, cancel)?;
                    any = true;
                }
            }
            if !any {
                return Ok(Outcome::UpToDate);
            }
        }
        "mapi2015-fetch" => {
            let bases = ctx.inputs.imagery.contains(&Imagery::Mapi2015 { bases: true })
                && !ctx.inputs.imagery.contains(&Imagery::Mapi2015 { bases: false });
            let only = if bases { iaf_tools::mapi2015_fetch::BASES } else { &[] };
            iaf_tools::mapi2015_fetch::fetch(&a.join("source/imagery/mapi2015"), only, pr, cancel)?;
        }
        "guides" => {
            let Some(g) = ctx.guides else { return Ok(Outcome::Skipped("no guide renderer".into())) };
            g(pr, cancel)?;
        }
        other => bail!("unknown step {other}"),
    }
    Ok(Outcome::Done)
}

/// The third-party textures (iaf_tools::thirdparty::LISTS) into `dir` from `base`: up to date when every material is
/// there; skipped (the game's switch then stays Original) when `base` cannot be reached.
/// The imagery layers the game's settings.cfg chooses (`imagery_israel`, `imagery_outside`; "original" is no layer),
/// None when the file is missing or names neither (then every layer is compressed).
fn game_imagery_layers() -> Option<Vec<String>> {
    let cfg = game_settings()?.iter().find_map(|p| std::fs::read_to_string(p).ok())?;
    imagery_layers_in(&cfg)
}

/// Where Godot keeps the game's settings.cfg: the Linux and the macOS user data.
#[cfg(not(windows))]
fn game_settings() -> Option<Vec<PathBuf>> {
    let home = PathBuf::from(std::env::var_os("HOME")?);
    let data = std::env::var_os("XDG_DATA_HOME").map(PathBuf::from).unwrap_or_else(|| home.join(".local/share"));
    Some(vec![
        data.join("godot/app_userdata/iaf-reborn/settings.cfg"),
        home.join("Library/Application Support/Godot/app_userdata/iaf-reborn/settings.cfg"),
    ])
}

/// Where Godot keeps the game's settings.cfg: %APPDATA% (no HOME there).
#[cfg(windows)]
fn game_settings() -> Option<Vec<PathBuf>> {
    let appdata = PathBuf::from(std::env::var_os("APPDATA")?);
    Some(vec![appdata.join("Godot/app_userdata/iaf-reborn/settings.cfg")])
}

/// `imagery_israel` / `imagery_outside` values of a Godot ConfigFile text other than "original".
fn imagery_layers_in(cfg: &str) -> Option<Vec<String>> {
    let mut seen = false;
    let mut out = Vec::new();
    for line in cfg.lines() {
        let Some((k, v)) = line.split_once('=') else { continue };
        if matches!(k.trim(), "imagery_israel" | "imagery_outside") {
            seen = true;
            let v = v.trim().trim_matches('"').to_string();
            if v != "original" && !v.is_empty() {
                out.push(v);
            }
        }
    }
    seen.then_some(out)
}

/// The textures step of both games (the original's "textures", the sim's "sim-textures"): ambientCG's zips kept in
/// `assets`/source/ambientcg, packed into `assets`/thirdparty/ambientcg.
pub(crate) fn textures_into(assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let src = assets.join(thirdparty::AMBIENTCG_SOURCE);
    textures(&src, &assets.join("thirdparty/ambientcg"), thirdparty::AMBIENTCG, pr, cancel)
}

fn textures(src: &Path, dir: &Path, base: &str, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let all = || thirdparty::LISTS.iter().flat_map(|(_, l)| l.iter());
    if all().all(|m| thirdparty::is_done(dir, m)) && foliage::is_done(dir) {
        forget_unpacked(src, dir)?;
        return Ok(Outcome::UpToDate);
    }
    // The foliage is composed from its materials' pictures: gone, those materials are unpacked again from their zips.
    for m in thirdparty::TREE_TEXTURES.iter().filter(|_| !foliage::is_done(dir)) {
        if thirdparty::is_done(dir, m) && unpacked(&dir.join(m.id)).is_empty() {
            std::fs::remove_file(dir.join(m.id).join("material.json"))?;
        }
    }
    // Every zip still to pack kept in `src`: no network at all.
    if !all().all(|m| thirdparty::is_done(dir, m) || thirdparty::zip_kept(src, m)) && !reachable(base) {
        return Ok(Outcome::Skipped(
            "ambientcg.com cannot be reached (offline?): Ground textures and Model detail stay Original, scenery trees plain; run setup again online".into(),
        ));
    }
    for (name, list) in thirdparty::LISTS {
        thirdparty::fetch(name, list, base, src, dir, pr, cancel)?;
    }
    if !foliage::is_done(dir) {
        pr.log("composing the scenery trees' foliage");
        foliage::build(dir)?;
    }
    forget_unpacked(src, dir)?;
    Ok(Outcome::Done)
}

/// The pictures of a material's zip as unpacked (`<id>_2K-JPG_*.jpg`): only the foliage reads them, the game the
/// packed ones.
fn unpacked(material: &Path) -> Vec<PathBuf> {
    let files = std::fs::read_dir(material).into_iter().flatten().flatten().map(|e| e.path());
    files.filter(|p| p.extension().is_some_and(|e| e == "jpg") && p.to_string_lossy().contains("_2K-JPG_")).collect()
}

/// Deletes them once the foliage is made. A material whose zip is not kept in `src` (packed before the zips were) keeps
/// its pictures: a new foliage would have to download it again.
fn forget_unpacked(src: &Path, dir: &Path) -> Result<()> {
    for m in thirdparty::LISTS.iter().flat_map(|(_, l)| l.iter()) {
        let files = unpacked(&dir.join(m.id));
        if files.is_empty() || !thirdparty::zip_kept(src, m) {
            continue;
        }
        for p in files {
            std::fs::remove_file(&p).with_context(|| format!("{}", p.display()))?;
        }
    }
    Ok(())
}

/// True when `url`'s server answers: any answer will do (no -f); no connection is offline.
pub(crate) fn reachable(url: &str) -> bool {
    Command::new("curl")
        .args(["-sI", "--max-time", "15", url])
        .stdout(Stdio::null())
        .status()
        .is_ok_and(|s| s.success())
}

/// The detailed F-15 (iaf_tools::f15, docs/aircraft-models.md §6): its FlightGear sources into `assets/source/f15`
/// (kept), then the model; skipped (the F-15 stays Original with Models Detailed) when GitHub cannot be reached.
fn f15(a: &Path, probe: &str, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let src = a.join("source/f15");
    if !f15::SOURCE.iter().all(|d| thirdparty::file_done(&src, d)) && !reachable(probe) {
        return Ok(Outcome::Skipped(
            "GitHub cannot be reached (offline?): the F-15 stays Original with Models Detailed; run setup again online"
                .into(),
        ));
    }
    f15::setup(a, pr, cancel)?;
    // The Ra'am Modern IAF flies, made from the same files: its front view is reborn's Arming art for the F-15I
    // (shared/extra/planes/f15i/arm/arm.json `front`).
    iaf_tools::raam::setup(a, false, pr, cancel)?;
    Ok(Outcome::Done)
}

/// Modern IAF's `sim-models`: the F-15I Ra'am and the F-15C Baz made from the FlightGear F-15 (iaf_tools::raam);
/// skipped offline without its sources, the Ra'am then absent from the Hangar until setup runs again online.
pub(crate) fn raam(a: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let src = a.join("source/f15");
    let have = f15::SOURCE.iter().chain(iaf_tools::raam::COCKPIT_SOURCE).all(|d| thirdparty::file_done(&src, d));
    if !have && !reachable(F15_PROBE) {
        return Ok(Outcome::Skipped(
            "GitHub cannot be reached (offline?): the F-15I Ra'am, its cockpit and the F-15C Baz are not made (those \
             made before stay as they were); run setup again online"
                .into(),
        ));
    }
    iaf_tools::raam::setup(a, true, pr, cancel)?;
    Ok(Outcome::Done)
}

/// Answers when the F-15's sources can be downloaded.
const F15_PROBE: &str = "https://raw.githubusercontent.com/";

/// Answers when the scenery's sources can be downloaded (Geofabrik, the largest).
pub(crate) const SCENERY_PROBE: &str = "https://download.geofabrik.de/";

/// The scenery's sources the chosen kinds need (`list`, from iaf_tools::thirdparty::SCENERY) into `dir`: up to date
/// when every file is there; done also without the building heights; skipped (Scenery then stays off in the game) when `probe` cannot be reached.
fn scenery_fetch(
    list: &[thirdparty::Download],
    dir: &Path,
    probe: &str,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<Outcome> {
    if list.iter().all(|d| thirdparty::file_done(dir, d)) {
        return Ok(Outcome::UpToDate);
    }
    let (heights, rest): (Vec<_>, Vec<_>) = list.iter().copied().partition(|d| thirdparty::is_heights(d.file));
    if !reachable(probe) {
        if rest.iter().all(|d| thirdparty::file_done(dir, d)) {
            pr.log("offline: the building heights are added by a later setup run");
            return Ok(Outcome::Done);
        }
        return Ok(Outcome::Skipped(
            "the scenery's sources cannot be reached (offline?): Scenery stays off; run setup again online".into(),
        ));
    }
    thirdparty::fetch_files(&rest, dir, pr, cancel)?;
    // The building heights are optional: a later run asks for them again, and the scenery is then made anew.
    if let Err(e) = thirdparty::fetch_files(&heights, dir, pr, cancel) {
        iaf_tools::progress::check(cancel)?;
        pr.log(&format!("the building heights are added by a later setup run: {e:#}"));
    }
    Ok(Outcome::Done)
}

/// The road layer (iaf_tools::roads), the scenery cells, the city lights' buildings and the rest of the theatre's cells
/// (iaf_tools::scenery): skipped
/// without GDAL or the sources; the cells and lights also without the Survey 2 m layer.
fn scenery(a: &Path, kinds: iaf_tools::scenery::Kinds, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if !crate::tools().gdal {
        return Ok(Outcome::Skipped("GDAL is needed (gdalwarp, ogr2ogr)".into()));
    }
    let there = |d: &thirdparty::Download| {
        thirdparty::is_heights(d.file) || thirdparty::file_done(&a.join("source/scenery"), d)
    };
    if !kinds.downloads().iter().all(there) {
        return Ok(Outcome::Skipped("the scenery's sources are not downloaded (step scenery-fetch)".into()));
    }
    // The road layer (docs/scenery.md §6) needs only the OpenStreetMap extract.
    let roads = iaf_tools::roads::build(a, pr, cancel)?.up_to_date;
    if !a.join("converted/imagery/mapi2015/L1").is_dir() {
        return Ok(Outcome::Skipped("Scenery needs the Survey of Israel 2 m layer (imagery mapi2015)".into()));
    }
    let r = iaf_tools::scenery::Run { assets: a.to_path_buf(), near: None, kinds };
    let cells = iaf_tools::scenery::build(&r, pr, cancel)?.up_to_date;
    // The city lights' buildings where the scenery stops (docs/rendering.md §5.1).
    let lights = iaf_tools::scenery::build_lights(&r, pr, cancel)?.up_to_date;
    // The rest of the theatre: its cells and its city lights' buildings (docs/scenery.md §1.7).
    let theatre = iaf_tools::scenery::build_theatre(&r, pr, cancel)?.up_to_date;
    Ok(if cells && lights && theatre && roads { Outcome::UpToDate } else { Outcome::Done })
}

/// A modern imagery layer: the estimate first; nothing to convert (every unit's mark holds) is up to date.
fn imagery(step: &Step, ctx: &Ctx, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if !crate::tools().gdal {
        return Ok(Outcome::Skipped("GDAL is needed (gdal_translate, gdalbuildvrt)".into()));
    }
    let spec = if step.id == "sentinel2" { &SENTINEL2 } else { &MAPI2015 };
    let mut r = imagery_job(ctx, spec, true);
    if imagery_run::run(&r, pr, cancel)?.to_convert == 0 {
        return Ok(Outcome::UpToDate);
    }
    r.dry_run = false;
    imagery_run::run(&r, pr, cancel)?;
    Ok(Outcome::Done)
}

/// An imagery run on `ctx`'s assets (sentinel2: 4 network workers; mapi2015: all cores but two).
fn imagery_job(ctx: &Ctx, spec: &'static imagery_run::Spec, dry_run: bool) -> Run {
    let a = &ctx.assets;
    let n = threads();
    Run {
        spec,
        install: a.join("install"),
        theatre: a.join("converted/terrain/theatre"),
        out: a.join("converted/imagery"),
        sheets: a.join("source/imagery/mapi2015"),
        s2_cache: a.join(iaf_tools::imagery_run::S2_CACHE),
        area: None,
        dry_run,
        stale: false,
        threads: if std::ptr::eq(spec, &SENTINEL2) {
            4
        } else if n > 2 {
            n - 2
        } else {
            1
        },
    }
}

/// The units of the imagery layer `id` ("sentinel2", "mapi2015") on disk that older rules made (what
/// "imagery-refresh" converts again); 0 without the layer or the theatre. sentinel2 lists WorldCover over the network.
pub fn imagery_stale(assets: &Path, id: &str) -> Result<usize> {
    let spec = match id {
        "sentinel2" => &SENTINEL2,
        "mapi2015" => &MAPI2015,
        _ => bail!("unknown imagery layer {id}"),
    };
    if !assets.join("converted/imagery").join(id).is_dir()
        || !assets.join("converted/terrain/theatre/meta.json").is_file()
    {
        return Ok(0);
    }
    let ctx =
        Ctx { assets: assets.to_path_buf(), repo: PathBuf::new(), inputs: crate::Inputs::default(), guides: None };
    let mut r = imagery_job(&ctx, spec, true);
    r.stale = true;
    Ok(imagery_run::run(&r, &Quiet, &AtomicBool::new(false))?.to_convert)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uninstall_removes_only_the_setups_outputs() {
        let a = std::env::temp_dir().join(format!("iaf-uninstall-{}", std::process::id()));
        for d in ["install/resource", "converted/terrain", "source/imagery/mapi2015", "source/keep", "ghidra"] {
            std::fs::create_dir_all(a.join(d)).unwrap();
        }
        for f in ["setup.json", "install.stamp", "converted/terrain/x.json", "ghidra/iafjets.c"] {
            std::fs::write(a.join(f), "x").unwrap();
        }
        uninstall(&a, true).unwrap();
        for gone in ["install", "converted", "source/imagery", "setup.json", "install.stamp"] {
            assert!(!a.join(gone).exists(), "{gone} removed");
        }
        assert!(a.join("ghidra/iafjets.c").exists() && a.join("source/keep").is_dir(), "the rest stays");
        uninstall(&a, true).unwrap(); // nothing left to remove: fine
        assert_eq!(disk_bytes(&a), 1, "ghidra/iafjets.c");
        assert_eq!(disk_bytes(&a.join("nothing")), 0);
        std::fs::remove_dir_all(&a).unwrap();
    }
}

#[cfg(test)]
mod textures_tests {
    use super::*;

    #[test]
    fn pictures_without_their_zip_stay() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-unpacked-{}", std::process::id()));
        let id = thirdparty::TREE_TEXTURES[0].id;
        let m = dir.join(id);
        std::fs::create_dir_all(&m).unwrap();
        for f in [format!("{id}_2K-JPG_Color.jpg"), "material.json".into(), "color.dds".into()] {
            std::fs::write(m.join(f), "x").unwrap();
        }
        assert_eq!(unpacked(&m), [m.join(format!("{id}_2K-JPG_Color.jpg"))], "the zip's pictures only");
        forget_unpacked(&dir.join("src"), &dir).unwrap();
        assert_eq!(unpacked(&m).len(), 1);
        let zip = dir.join("src").join(format!("{id}_2K-JPG.zip"));
        std::fs::create_dir_all(dir.join("src")).unwrap();
        std::fs::write(&zip, "z").unwrap();
        std::fs::write(zip.with_extension("zip.ok"), thirdparty::TREE_TEXTURES[0].sha256).unwrap();
        forget_unpacked(&dir.join("src"), &dir).unwrap();
        assert!(unpacked(&m).is_empty() && m.join("material.json").exists() && m.join("color.dds").exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn textures_skip_offline() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-textures-{}", std::process::id()));
        let r = textures(&dir.join("src"), &dir, "http://127.0.0.1:9/", &Quiet, &AtomicBool::new(false)).unwrap();
        assert!(matches!(r, Outcome::Skipped(ref w) if w.contains("Original")));
        assert!(!dir.exists(), "nothing written");
        let list = thirdparty::SCENERY;
        let r = scenery_fetch(list, &dir, "http://127.0.0.1:9/", &Quiet, &AtomicBool::new(false)).unwrap();
        assert!(matches!(r, Outcome::Skipped(ref w) if w.contains("offline")));
        assert!(!dir.exists(), "nothing written");
        // The building heights' server down: the rest is there and the step is done; back again, they are fetched.
        let web = dir.with_extension("web");
        std::fs::create_dir_all(&web).unwrap();
        let of = |file: &'static str, text: &str| {
            std::fs::write(web.join(file), text).unwrap();
            let sum = thirdparty::sha256_file(&web.join(file)).unwrap();
            let url = format!("file://{}", web.join(file).display());
            let (url, sha256) = (&*Box::leak(url.into_boxed_str()), &*Box::leak(sum.into_boxed_str()));
            thirdparty::Download { file, url, sha256, bytes: text.len() as u64 }
        };
        let list = [of("a.osm.pbf", "roads"), of("GHS_x.zip", "heights")];
        std::fs::write(web.join("GHS_x.zip"), "<html>closed</html>").unwrap();
        let go = || scenery_fetch(&list, &dir, list[0].url, &Quiet, &AtomicBool::new(false)).unwrap();
        assert!(matches!(go(), Outcome::Done));
        assert!(thirdparty::file_done(&dir, &list[0]) && !dir.join("GHS_x.zip").exists());
        let offline = scenery_fetch(&list, &dir, "http://127.0.0.1:9/", &Quiet, &AtomicBool::new(false)).unwrap();
        assert!(matches!(offline, Outcome::Done), "offline with the heights alone missing");
        std::fs::write(web.join("GHS_x.zip"), "heights").unwrap();
        assert!(matches!(go(), Outcome::Done) && thirdparty::file_done(&dir, &list[1]));
        assert!(matches!(go(), Outcome::UpToDate));
        std::fs::remove_dir_all(&dir).unwrap();
        std::fs::remove_dir_all(&web).unwrap();
        let r = f15(&dir, "http://127.0.0.1:9/", &Quiet, &AtomicBool::new(false)).unwrap();
        assert!(matches!(r, Outcome::Skipped(ref w) if w.contains("F-15 stays Original")));
        assert!(!dir.exists(), "nothing written");
    }
}

#[cfg(test)]
mod uninstall_tests {
    use super::*;

    #[test]
    fn keeps_packs_and_downloads_unless_asked() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-uninstall-{}", std::process::id()));
        let make = || {
            for d in ["install/resource", "converted/fonts", "packs/he", "source/imagery/x", "manual_en"] {
                std::fs::create_dir_all(dir.join(d)).unwrap();
            }
            std::fs::write(dir.join("setup.json"), "{}").unwrap();
        };
        make();
        uninstall(&dir, false).unwrap();
        assert!(!dir.join("install").exists() && !dir.join("converted").exists() && !dir.join("setup.json").exists());
        assert!(
            dir.join("packs/he").exists() && dir.join("source/imagery/x").exists() && dir.join("manual_en").exists()
        );
        uninstall(&dir, true).unwrap();
        assert!(!dir.join("packs").exists() && !dir.join("source/imagery").exists() && dir.join("manual_en").exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// The 1998 game's UNINSTALL keeps Modern IAF's compiled data and stamps in a folder both games share.
    #[test]
    fn keeps_modern_iafs_data() {
        // The list is the one Modern IAF reads its converted data through.
        let gd = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/sim_settings.gd"));
        let gd = gd.unwrap();
        let own = gd.lines().skip_while(|l| !l.starts_with("const OWN_CONVERTED")).nth(1).unwrap();
        let mut listed: Vec<&str> = own.split('"').skip(1).step_by(2).map(|k| k.trim_end_matches('/')).collect();
        listed.sort();
        let mut ours = SIM_CONVERTED.to_vec();
        ours.sort();
        assert_eq!(listed, ours, "sim_settings.gd OWN_CONVERTED");
        let dir = std::env::temp_dir().join(format!("iaf-setup-uninstall-sim-{}", std::process::id()));
        let c = dir.join("converted");
        for d in [
            "own/planes",
            "terrain/israel",
            "terrain/iran",
            "terrain/theatre",
            "modern-iaf/missions",
            "missions",
            "objects",
        ] {
            std::fs::create_dir_all(c.join(d)).unwrap();
        }
        for f in [
            "own/keys.json",
            "modern-iaf/sim-db.stamp",
            "missions/sim.bdb.json",
            "missions/311.json",
            "objects/objects.json",
            "objects/tank.gltf",
            "terrain/airbases.json",
            "keys.json",
            "planes.stamp",
        ] {
            std::fs::write(c.join(f), "x").unwrap();
        }
        uninstall(&dir, false).unwrap();
        for kept in SIM_CONVERTED.iter().chain(&["modern-iaf/sim-db.stamp", "own/keys.json"]) {
            assert!(c.join(kept).exists(), "{kept} kept");
        }
        for gone in ["terrain/theatre", "terrain/airbases.json", "missions/311.json", "objects/tank.gltf", "keys.json"]
        {
            assert!(!c.join(gone).exists(), "{gone} removed");
        }
        assert!(!c.join("planes.stamp").exists(), "the 1998 game's stamps removed");
        std::fs::remove_dir_all(&dir).unwrap();
        // Without Modern IAF's data the folder goes as a whole.
        std::fs::create_dir_all(c.join("terrain/theatre")).unwrap();
        uninstall(&dir, false).unwrap();
        assert!(!c.exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }
}

#[cfg(test)]
mod bc1_layer_tests {
    #[test]
    fn imagery_layers_from_settings() {
        let cfg = "[game]\nimagery_israel=\"mapi2015_modern\"\nimagery_outside=\"sentinel2_modern\"\n";
        assert_eq!(super::imagery_layers_in(cfg).unwrap(), ["mapi2015_modern", "sentinel2_modern"]);
        let off = "imagery_israel=\"original\"\nimagery_outside=\"original\"\n";
        assert_eq!(super::imagery_layers_in(off).unwrap(), Vec::<String>::new());
        assert!(super::imagery_layers_in("[game]\nlanguage=\"he\"\n").is_none());
    }
}
