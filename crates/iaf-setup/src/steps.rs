//! The steps' work, through the iaf-tools library (outside programs as child processes).

use std::collections::BTreeSet;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use iaf_tools::convert::{self, Options};
use iaf_tools::ground::{self, Kind, Pin};
use iaf_tools::imagery_run::{self, MAPI2015, Run, SENTINEL2};
use iaf_tools::imagery_tiles::{self, Tiles};
use iaf_tools::progress::{Part, Progress, check, par_map, threads};
use iaf_tools::scenery::cut::OnDisk;
use iaf_tools::thirdparty::{self, Material};
use iaf_tools::{f15, foliage, mapi2015_fetch, terrain};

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

/// `p` from the root (the launcher scripts change their folder), as it is when the system cannot say.
fn full_path(p: &Path) -> PathBuf {
    std::path::absolute(p).unwrap_or_else(|_| p.to_path_buf())
}

/// The launcher step's command: tools/install-launcher.sh (it reads XDG_DATA_HOME itself), with the data folder that
/// holds the game's icon.
#[cfg(not(windows))]
fn launcher(ctx: &Ctx) -> Command {
    let mut c = Command::new(ctx.repo.join(LAUNCHER));
    c.env("IAF_ASSETS_DIR", full_path(&ctx.assets));
    c
}

/// The launcher step's command: Start Menu shortcuts (with XDG_DATA_HOME set: into a folder there instead), with the
/// data folder that holds the game's icon.
#[cfg(windows)]
fn launcher(ctx: &Ctx) -> Command {
    let script = plain_path(&ctx.repo.join(LAUNCHER));
    let mut c = Command::new("powershell");
    c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", &script]);
    c.env("IAF_ASSETS_DIR", plain_path(&full_path(&ctx.assets)));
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
        "sentinel2" => return sentinel2(ctx, pr, cancel),
        "mapi2015" => return survey(ctx, pr, cancel),
        "textures" => return textures_into(a, pr, cancel),
        "scenery-fetch" => {
            let list = ctx.inputs.scenery_kinds.downloads();
            if let Some(o) = ready_sources(a, ctx.inputs.scenery_kinds, pr, cancel)? {
                return Ok(o);
            }
            if copies(a, &list, ctx.inputs.scenery_kinds, pr, cancel)? {
                return Ok(Outcome::Done);
            }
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
        "roads" => return roads(a, pr, cancel),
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
                let mut r = imagery_job(ctx, spec, true);
                if id == "mapi2015" && r.ready.is_none() && !made_here(a) {
                    pr.warn("the Survey sheets are not here (assets/source/imagery/mapi2015): the mapi2015 units keep their older rules");
                    continue;
                }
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
        "mapi2015-fetch" => return survey_fetch(ctx, pr, cancel),
        "guide-shots" | "guides" => {
            let Some(g) = ctx.guides else { return Ok(Outcome::Skipped("no guide renderer".into())) };
            g(if step.id == "guides" { crate::GuidePart::Night } else { crate::GuidePart::Day }, pr, cancel)?;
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
    let ours = texture_copies();
    textures(&src, &assets.join("thirdparty/ambientcg"), ours.as_deref(), thirdparty::AMBIENTCG, pr, cancel)
}

/// Whether our server holds copies of ambientCG's zips (`ground::pack_copies` lists them for the upload): they are then
/// asked for first. Off until they are published.
const TEXTURE_COPIES: bool = false;

/// The server that holds them.
fn texture_copies() -> Option<String> {
    ground::base().filter(|_| TEXTURE_COPIES)
}

/// `textures_into` from our copies on the server `ours`, then from `base`. A zip that does not come leaves the others:
/// the lists that are whole are packed, and the next run fetches only what is missing.
fn textures(
    src: &Path,
    dir: &Path,
    ours: Option<&str>,
    base: &str,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<Outcome> {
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
    let here = |m: &Material| thirdparty::is_done(dir, m) || thirdparty::zip_kept(src, m);
    let missing = || thirdparty::zips(all().filter(|m| !here(m)), base);
    if let Some(ours) = ours {
        let list = missing();
        let list: Vec<_> = list.iter().map(|d| (*d, src)).collect();
        ground::copies_from(ours, &list, pr, cancel)?;
    }
    let left = missing();
    if !left.is_empty() && !reachable(base) {
        return Ok(Outcome::Skipped(
            "ambientcg.com cannot be reached (offline?): Ground textures and Model detail stay Original, scenery trees plain; run setup again online".into(),
        ));
    }
    // The packing is a fifth of the work at most.
    let part = |from, to| Part { pr, from, to };
    let got = if left.is_empty() { Ok(0) } else { thirdparty::fetch_zips(&left, src, &part(0.0, 0.8), cancel) };
    check(cancel)?;
    let step = 0.2 / thirdparty::LISTS.len() as f32;
    for (i, (name, list)) in thirdparty::LISTS.iter().enumerate().filter(|(_, (_, l))| l.iter().all(here)) {
        let from = 0.8 + i as f32 * step;
        thirdparty::fetch(name, list, base, src, dir, &part(from, from + step), cancel)?;
    }
    got?;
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
    iaf_tools::baz_rail::lower(a)?;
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

const SCENERY_GDAL: &str = "GDAL is needed (gdalwarp, ogr2ogr)";
const NO_SOURCES: &str = "the scenery's sources are not downloaded (step scenery-fetch)";

/// The road layer (iaf_tools::roads, docs/scenery.md §6): skipped without GDAL or the OpenStreetMap extract, the only
/// source it needs.
fn roads(a: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if !crate::tools().gdal {
        return Ok(Outcome::Skipped(SCENERY_GDAL.into()));
    }
    if iaf_tools::roads::inputs(a).is_err() {
        return Ok(Outcome::Skipped(NO_SOURCES.into()));
    }
    Ok(if iaf_tools::roads::build(a, pr, cancel)?.up_to_date { Outcome::UpToDate } else { Outcome::Done })
}

/// The scenery cells, the city lights' buildings and the rest of the theatre's cells (iaf_tools::scenery): skipped
/// without GDAL, the sources or the Survey 2 m layer.
fn scenery(a: &Path, kinds: iaf_tools::scenery::Kinds, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if !crate::tools().gdal {
        return Ok(Outcome::Skipped(SCENERY_GDAL.into()));
    }
    let src = OnDisk::open(a);
    let there = |d: &thirdparty::Download| thirdparty::is_heights(d.file) || src.get(d).is_some();
    if !kinds.downloads().iter().all(there) {
        return Ok(Outcome::Skipped(NO_SOURCES.into()));
    }
    if !a.join("converted/imagery/mapi2015/L1").is_dir() {
        return Ok(Outcome::Skipped("Scenery needs the Survey of Israel 2 m layer (imagery mapi2015)".into()));
    }
    let r = iaf_tools::scenery::Run { assets: a.to_path_buf(), near: None, kinds };
    let cells = iaf_tools::scenery::build(&r, pr, cancel)?.up_to_date;
    // The city lights' buildings where the scenery stops (docs/rendering.md §5.1).
    let lights = iaf_tools::scenery::build_lights(&r, pr, cancel)?.up_to_date;
    // The rest of the theatre: its cells and its city lights' buildings (docs/scenery.md §1.7).
    let theatre = iaf_tools::scenery::build_theatre(&r, pr, cancel)?.up_to_date;
    Ok(if cells && lights && theatre { Outcome::UpToDate } else { Outcome::Done })
}

/// Every source the scenery step reads for `kinds`: the scenery's, the rest of the theatre's, the roads'.
fn all_sources(kinds: iaf_tools::scenery::Kinds) -> impl Iterator<Item = thirdparty::Download> {
    kinds.downloads().into_iter().chain(kinds.theatre_downloads()).chain(thirdparty::ROADS.iter().copied())
}

/// The scenery's sources ready-made (docs/imagery-package.md §2.1): up to date when every source is on this disk in one
/// form or the other; the package when it is the smaller download of what is missing. None: the sources themselves.
fn ready_sources(
    a: &Path,
    kinds: iaf_tools::scenery::Kinds,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<Option<Outcome>> {
    let src = OnDisk::open(a);
    let missing: u64 = all_sources(kinds).filter(|d| src.get(d).is_none()).map(|d| d.bytes).sum();
    if missing == 0 {
        return Ok(Some(Outcome::UpToDate));
    }
    let Some(p) = Pin::of(Kind::ScenerySources).filter(|p| p.bytes < missing && p.current(a)) else { return Ok(None) };
    Ok(crate::sim::ready_made(&p, None, a, pr, cancel)?.then_some(Outcome::Done))
}

/// The bytes the scenery's sources for `kinds` download on a disk without them: the smaller of the two forms.
pub fn scenery_download(kinds: iaf_tools::scenery::Kinds) -> u64 {
    let own = all_sources(kinds).map(|d| d.bytes).sum();
    Pin::of(Kind::ScenerySources).filter(|p| p.current(Path::new(""))).map_or(own, |p| p.bytes.min(own))
}

/// The scenery's sources not on this disk, from our copies of them (`ground::copies`): true when that brought all of
/// them.
fn copies(
    a: &Path,
    list: &[thirdparty::Download],
    kinds: iaf_tools::scenery::Kinds,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<bool> {
    let (scenery, roads) = (a.join("source/scenery"), a.join("source/roads"));
    let theatre = kinds.theatre_downloads();
    let own = list.iter().chain(&theatre).map(|d| (*d, scenery.as_path()));
    let all: Vec<_> = own.chain(thirdparty::ROADS.iter().map(|d| (*d, roads.as_path()))).collect();
    let there = all.iter().all(|(d, dir)| thirdparty::file_done(dir, d));
    Ok(!there && ground::copies(&all, pr, cancel)?)
}

const NEEDS_GDAL: &str = "GDAL is needed (gdal_translate, gdalbuildvrt)";
/// The Survey of Israel's downloaded sheets under `assets/`.
const SHEETS: &str = "source/imagery/mapi2015";
/// A sheet's mean size, and the two photo layers' (docs/imagery.md §5): the space a build from the sources needs.
const SHEET_BYTES: u64 = 17_270_000_000 / 79;
const LAYER_BYTES: u64 = 5_200_000_000;

/// The sheets the chosen Survey layer needs (file stems; empty: all of them).
fn survey_only(inputs: &crate::Inputs) -> &'static [&'static str] {
    let all = inputs.imagery.contains(&Imagery::Mapi2015 { bases: false });
    if inputs.imagery.contains(&Imagery::Mapi2015 { bases: true }) && !all { mapi2015_fetch::BASES } else { &[] }
}

/// The ZIPs the finished Survey layer in `a` was made from (its `manifest.json`, written last).
fn survey_made(a: &Path) -> BTreeSet<String> {
    let text = std::fs::read(a.join("converted/imagery/mapi2015_modern/manifest.json")).unwrap_or_default();
    let m: serde_json::Value = serde_json::from_slice(&text).unwrap_or_default();
    let sheets = m["sheets"].as_array().into_iter().flatten().filter_map(|s| s.as_str());
    sheets.filter_map(|s| s.split('/').next()).map(String::from).collect()
}

/// The finished layer holds every sheet of `only`.
fn survey_whole(a: &Path, only: &[&str]) -> bool {
    let made = survey_made(a);
    if only.is_empty() { made.len() >= ground::SHEETS } else { only.iter().all(|z| made.contains(&format!("{z}.zip"))) }
}

/// The sheets the finished layer in `a` was made from are here (without one: any).
fn made_here(a: &Path) -> bool {
    let made = survey_made(a);
    let made: Vec<&str> = made.iter().map(|z| z.trim_end_matches(".zip")).collect();
    a.join(SHEETS).is_dir() && (made.is_empty() || mapi2015_fetch::missing(&a.join(SHEETS), &made) == 0)
}

/// The sheets of `only` are here, and those of the finished layer: a layer never loses a sheet it has.
fn sheets_here(a: &Path, only: &[&str]) -> bool {
    mapi2015_fetch::missing(&a.join(SHEETS), only) == 0 && made_here(a)
}

/// The ready-made photo the Survey layer is made from: none while the sheets themselves are here, and none that
/// holds fewer sheets than the layer already does.
fn survey_tiles(a: &Path, only: &[&str]) -> Option<Tiles> {
    if sheets_here(a, only) {
        return None;
    }
    let t = Tiles::open(&a.join(imagery_tiles::READY), "mapi2015", !only.is_empty())?;
    survey_made(a).is_subset(&t.zips()).then_some(t)
}

/// The packages still to fetch for the Survey layer's photo: none of them for a finished layer or with the photo here;
/// None when the sheets are read instead (all here, the smaller download, or no package in this version).
fn survey_pins(a: &Path, only: &[&str]) -> Option<Vec<Pin>> {
    let missing = mapi2015_fetch::missing(&a.join(SHEETS), only) as u64 * SHEET_BYTES;
    if missing == 0 {
        return None;
    }
    if survey_whole(a, only) || survey_tiles(a, only).is_some() {
        return Some(Vec::new());
    }
    let kinds = if only.is_empty() { &[Kind::SurveyBases, Kind::Survey][..] } else { &[Kind::SurveyBases] };
    let pins: Vec<Pin> = kinds.iter().map(|k| Pin::of(*k).filter(|p| p.current(a))).collect::<Option<_>>()?;
    let pins: Vec<Pin> = pins.into_iter().filter(|p| !p.here(a)).collect();
    (!pins.is_empty() && pins.iter().map(|p| p.bytes).sum::<u64>() < missing).then_some(pins)
}

/// The ready-made photo of the imagery `id` ("mapi2015", "mapi2015-bases", "sentinel2"): the bytes setup would still
/// download, and those it takes on the disk; None when the source itself is read.
pub fn photo_size(a: &Path, id: &str) -> Option<(u64, u64)> {
    let (pins, kinds) = if id == "sentinel2" {
        let here = a.join("converted/imagery/sentinel2_modern/manifest.json").is_file();
        let pin = Pin::of(Kind::Sentinel2).filter(|p| p.current(a))?;
        (if here || pin.here(a) { Vec::new() } else { vec![pin] }, &[Kind::Sentinel2][..])
    } else if id == "mapi2015" {
        (survey_pins(a, &[])?, &[Kind::SurveyBases, Kind::Survey][..])
    } else {
        (survey_pins(a, mapi2015_fetch::BASES)?, &[Kind::SurveyBases][..])
    };
    let disk = kinds.iter().filter_map(|k| Pin::of(*k)).map(|p| p.unpacked).sum();
    Some((pins.iter().map(|p| p.bytes).sum(), disk))
}

/// The Survey layer's photo: the ready-made one, or the sheets (`survey_pins`), these also when its server fails.
fn survey_fetch(ctx: &Ctx, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let (a, only) = (ctx.assets.as_path(), survey_only(&ctx.inputs));
    let sheets = a.join(SHEETS);
    if let Some(pins) = survey_pins(a, only) {
        if pins.is_empty() {
            return Ok(Outcome::UpToDate);
        }
        let need = || mapi2015_fetch::missing(&sheets, only) as u64 * SHEET_BYTES + LAYER_BYTES;
        let mut got = true;
        for p in &pins {
            got = got && crate::sim::ready_made(p, Some(&need), a, pr, cancel)?;
        }
        if got {
            return Ok(Outcome::Done);
        }
    }
    if mapi2015_fetch::missing(&sheets, only) > 0 && !crate::tools().gdal {
        return Ok(Outcome::Skipped(NEEDS_GDAL.into()));
    }
    mapi2015_fetch::fetch(&sheets, only, pr, cancel)?;
    Ok(Outcome::Done)
}

/// The Survey layer, from the sheets or the ready-made photo; without either a finished layer stays as it is.
fn survey(ctx: &Ctx, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let (a, only) = (ctx.assets.as_path(), survey_only(&ctx.inputs));
    let r = imagery_job(ctx, &MAPI2015, true);
    if r.ready.is_none() && !sheets_here(a, only) && survey_whole(a, only) {
        pr.log("the layer is finished and its photo is no longer on this disk: it stays as it is");
        return Ok(Outcome::UpToDate);
    }
    if r.ready.is_none() && !crate::tools().gdal {
        return Ok(Outcome::Skipped(NEEDS_GDAL.into()));
    }
    if imagery_run::run(&r, pr, cancel)?.to_convert == 0 {
        return Ok(Outcome::UpToDate);
    }
    convert(r, pr, cancel)
}

/// The Sentinel-2 layer: from the ready-made photo, or from WorldCover's tiles when those not on this disk are the
/// smaller download or the photo's server fails.
fn sentinel2(ctx: &Ctx, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let a = ctx.assets.as_path();
    // What is left to convert, without asking a server.
    let dry = Run { ready: Some(Tiles::none("sentinel2")), ..imagery_job(ctx, &SENTINEL2, true) };
    if imagery_run::run(&dry, pr, cancel)?.to_convert == 0 {
        return Ok(Outcome::UpToDate);
    }
    let mut r = imagery_job(ctx, &SENTINEL2, true);
    if let Some(p) = Pin::of(Kind::Sentinel2).filter(|p| r.ready.is_none() && p.current(a)) {
        // A listing that does not come leaves the ready-made photo.
        let own = imagery_run::run(&r, pr, cancel).map_or(u64::MAX / 2, |e| e.download_bytes as u64);
        let take = own > p.bytes || !crate::tools().gdal;
        if take && crate::sim::ready_made(&p, None, a, pr, cancel)? {
            r = imagery_job(ctx, &SENTINEL2, true);
        } else if take {
            // A tile with no room on the disk is read over the network: no space to ask for.
            pr.notice(crate::sim::NOT_READY_MADE);
        }
    }
    convert(r, pr, cancel)
}

/// The layer `r` describes. Without the ready-made photo GDAL reads the source.
fn convert(r: Run, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if r.ready.is_none() && !crate::tools().gdal {
        return Ok(Outcome::Skipped(NEEDS_GDAL.into()));
    }
    imagery_run::run(&Run { dry_run: false, ..r }, pr, cancel)?;
    Ok(Outcome::Done)
}

/// An imagery run on `ctx`'s assets.
fn imagery_job(ctx: &Ctx, spec: &'static imagery_run::Spec, dry_run: bool) -> Run {
    let a = &ctx.assets;
    Run {
        spec,
        install: a.join("install"),
        theatre: a.join("converted/terrain/theatre"),
        out: a.join("converted/imagery"),
        sheets: a.join(SHEETS),
        s2_cache: a.join(iaf_tools::imagery_run::S2_CACHE),
        ready: if std::ptr::eq(spec, &SENTINEL2) {
            Tiles::open(&a.join(imagery_tiles::READY), "sentinel2", false)
        } else {
            // A refresh, with no Survey layer chosen: the photo of whichever the layer is.
            let any = !ctx.inputs.imagery.iter().any(|m| matches!(m, Imagery::Mapi2015 { .. }));
            let photo = |only| survey_tiles(a, only);
            photo(survey_only(&ctx.inputs)).or_else(|| photo(mapi2015_fetch::BASES).filter(|_| any))
        },
        area: None,
        dry_run,
        stale: false,
        threads: threads(),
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

    /// The launcher's icon is the one in the data folder setup fills, wherever that is.
    #[test]
    fn the_launchers_icon_comes_from_the_data_folder() {
        let tmp = std::env::temp_dir().join(format!("iaf-launcher-{}", std::process::id()));
        let repo = std::path::absolute(Path::new(env!("CARGO_MANIFEST_DIR")).join("../..")).unwrap();
        let assets = tmp.join("elsewhere");
        std::fs::create_dir_all(assets.join("converted")).unwrap();
        std::fs::copy(repo.join("iaf-reborn/setup/icon.png"), assets.join("converted/icon.png")).unwrap();
        let ctx = Ctx { assets: assets.clone(), repo, inputs: Default::default(), guides: None };
        let out = launcher(&ctx).env("IAF_LAUNCHER_ROOT", tmp.join("menu")).output().unwrap();
        assert!(out.status.success(), "{}", String::from_utf8_lossy(&out.stderr));
        if cfg!(windows) {
            assert!(assets.join("converted/iafjets.ico").is_file());
        } else if cfg!(target_os = "macos") {
            let app = tmp.join("menu/Applications/Jane's IAF (reborn).app");
            assert!(app.join("Contents/Resources/icon.icns").is_file());
        } else {
            let entry = std::fs::read_to_string(tmp.join("menu/applications/iaf-reborn.desktop")).unwrap();
            let icon = format!("Icon={}", assets.join("converted/icon.png").display());
            assert!(entry.lines().any(|l| l == icon), "{entry}");
        }
        std::fs::remove_dir_all(&tmp).unwrap();
    }
}

#[cfg(test)]
mod survey_tests {
    use super::*;

    /// A finished Survey layer whose sheets were deleted: nothing is downloaded and it stays, whichever scope is chosen;
    /// a layer of the airbases' sheets does not stand in for all of Israel.
    #[test]
    fn a_finished_layer_needs_no_photo() {
        let a = std::env::temp_dir().join(format!("iaf-survey-whole-{}", std::process::id()));
        let dir = a.join("converted/imagery/mapi2015_modern");
        std::fs::create_dir_all(&dir).unwrap();
        let sheets = include_str!("../../../tools/imagery/mapi2015_sheets.tsv").lines().filter(|l| l.contains('\t'));
        let sheets: Vec<String> = sheets.map(|l| format!("{}/x.tif", l.rsplit('/').next().unwrap())).collect();
        assert_eq!(sheets.len(), ground::SHEETS);
        let made = |list: &[String]| {
            std::fs::write(dir.join("manifest.json"), serde_json::json!({ "sheets": list }).to_string()).unwrap();
        };
        let ctx = |bases: bool| {
            let inputs = crate::Inputs { imagery: vec![Imagery::Mapi2015 { bases }], ..Default::default() };
            Ctx { assets: a.clone(), repo: PathBuf::new(), inputs, guides: None }
        };
        made(&sheets);
        let no = AtomicBool::new(false);
        for bases in [true, false] {
            assert!(matches!(survey_fetch(&ctx(bases), &Quiet, &no), Ok(Outcome::UpToDate)));
            assert!(matches!(survey(&ctx(bases), &Quiet, &no), Ok(Outcome::UpToDate)));
        }
        assert_eq!(photo_size(&a, "mapi2015").unwrap().0, 0);
        // The airbases' sheets alone do not take all of Israel's layer apart.
        std::fs::create_dir_all(a.join(SHEETS)).unwrap();
        for b in mapi2015_fetch::BASES {
            std::fs::write(a.join(SHEETS).join(format!("{b}.zip")), "x").unwrap();
        }
        assert!(matches!(survey(&ctx(true), &Quiet, &no), Ok(Outcome::UpToDate)));
        assert!(!made_here(&a));
        let few = |s: &&String| mapi2015_fetch::BASES.iter().any(|b| s.starts_with(&format!("{b}.zip")));
        made(&sheets.iter().filter(few).cloned().collect::<Vec<_>>());
        assert!(survey_whole(&a, mapi2015_fetch::BASES) && !survey_whole(&a, &[]));
        assert!(sheets_here(&a, mapi2015_fetch::BASES) && !sheets_here(&a, &[]));
        assert!(survey_pins(&a, &[]).is_none_or(|p| !p.is_empty()), "the other sheets are still to come");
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
        std::fs::File::create(&zip).unwrap().set_len(thirdparty::TREE_TEXTURES[0].bytes).unwrap();
        std::fs::write(zip.with_extension("zip.ok"), thirdparty::TREE_TEXTURES[0].sha256).unwrap();
        forget_unpacked(&dir.join("src"), &dir).unwrap();
        assert!(unpacked(&m).is_empty() && m.join("material.json").exists() && m.join("color.dds").exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// Our copies are asked for first, once they are published: a file that is there is kept, the others are left to
    /// ambientCG (here away: the step is skipped, a later run goes on). Until then no copy is asked for.
    #[test]
    fn our_copies_of_the_textures_come_first() {
        assert_eq!(texture_copies(), None, "published: say so in docs/imagery-package.md, and drop this line");
        let dir = std::env::temp_dir().join(format!("iaf-setup-copies-{}", std::process::id()));
        let l = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        l.set_nonblocking(true).unwrap();
        let ours = format!("http://{}/", l.local_addr().unwrap());
        let (src, no, gone) = (dir.join("src"), AtomicBool::new(false), "http://127.0.0.1:9/");
        let r = textures(&src, &dir, None, gone, &Quiet, &no).unwrap();
        assert!(matches!(r, Outcome::Skipped(_)) && l.accept().is_err(), "our server not asked");
        drop(l);
        // Asked, and away: ambientCG's turn, as without it.
        let r = textures(&src, &dir, Some(&ours), gone, &Quiet, &no).unwrap();
        assert!(matches!(r, Outcome::Skipped(_)));
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn textures_skip_offline() {
        let dir = std::env::temp_dir().join(format!("iaf-setup-textures-{}", std::process::id()));
        let gone = "http://127.0.0.1:9/";
        let r = textures(&dir.join("src"), &dir, None, gone, &Quiet, &AtomicBool::new(false)).unwrap();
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
