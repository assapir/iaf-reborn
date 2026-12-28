//! Modern IAF's setup steps (modern-iaf/docs/setup.md): the `iaf-sim` compilers as a plan for [`run_graph`], with stamps
//! like the original game's steps. The terrain first (heights and imagery, downloads), the airbases on it, the
//! missions on the bases; the database and the sounds beside them.

use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result};
use iaf_tools::ground::{self, Got, Kind, Pin};
use iaf_tools::progress::Progress;
use iaf_tools::{sim, sim_bases, sim_fm0, sim_scenery, sim_terrain};

use crate::{Events, Outcome, Redo, State, Step, stamp};

/// What the player chooses for the sim.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SimInputs {
    /// The Survey of Israel 2 m photo over Israel, from the sheet ZIPs in `assets/source/imagery/mapi2015` (else
    /// Sentinel-2 everywhere).
    pub survey: bool,
    /// The sheets the run downloads first (step `mapi2015-fetch`, only the missing ones): `Some(&[])` all of Israel,
    /// `Some(SIM_BASES)` around the airbases; `None` only the sheets already on disk.
    pub survey_fetch: Option<&'static [&'static str]>,
    /// The optional steps, each included (the default) or left out: neither downloaded nor built.
    pub scenery: bool,
    pub textures: bool,
    /// The Epic Fury map east of today's theatre (`IRAN`): off until the player ticks it (`DEFAULT_OFF`).
    pub iran: bool,
}

impl Default for SimInputs {
    fn default() -> Self {
        SimInputs { survey: false, survey_fetch: None, scenery: true, textures: true, iran: true }
    }
}

impl SimInputs {
    /// These inputs with the imagery by its id (the original game's `setup.json` ids): "mapi2015" the Survey over all
    /// of Israel (Modern IAF's wizard always passes it), "mapi2015-bases" around the airbases, anything else
    /// Sentinel-2 alone.
    pub fn with_survey(self, id: &str) -> Self {
        let fetch = match id {
            "mapi2015" => Some(&[][..]),
            "mapi2015-bases" => Some(iaf_tools::mapi2015_fetch::SIM_BASES),
            _ => None,
        };
        SimInputs { survey: fetch.is_some(), survey_fetch: fetch, ..self }
    }

    /// The Survey sheets the choice still lacks on disk (0 without a Survey download).
    pub fn survey_missing(&self, assets: &Path) -> usize {
        self.survey_fetch.map_or(0, |only| iaf_tools::mapi2015_fetch::missing(&survey_dir(assets), only))
    }

    /// These inputs with the optional steps `ids` left out (the wizard's unticked rows; unknown ids ignored).
    pub fn without(self, ids: &[&str]) -> Self {
        SimInputs {
            scenery: !ids.contains(&"sim-scenery"),
            textures: !ids.contains(&"sim-textures"),
            iran: !ids.contains(&IRAN),
            ..self
        }
    }
}

/// The sim's choice file: the optional steps the player left out, remembered for the next run of the wizard.
pub fn sim_choice_file(assets: &Path) -> PathBuf {
    assets.join("converted/modern-iaf/setup.json")
}

/// The Epic Fury map's step (`iaf-sim terrain-iran`, `sim_terrain::iran`).
pub const IRAN: &str = "sim-terrain-iran";
/// The optional steps left out until the player ticks them (the file's "included" lists those ticked): a player who
/// never flies the campaign downloads nothing for its map.
pub const DEFAULT_OFF: &[&str] = &[IRAN];

/// The optional steps left out at the last run (none before the first but `DEFAULT_OFF`). Only the plan's optional
/// steps: an id that is required (or unknown) in the file is dropped, so a required step always runs.
pub fn sim_excluded(assets: &Path) -> Vec<String> {
    let t = std::fs::read_to_string(sim_choice_file(assets)).unwrap_or_default();
    let v: serde_json::Value = serde_json::from_str(&t).unwrap_or_default();
    let optional: Vec<_> = sim_plan(&SimInputs::default()).into_iter().filter(|s| !s.required).map(|s| s.id).collect();
    let list = |k: &str| -> Vec<String> {
        v[k].as_array().map_or(vec![], |a| a.iter().filter_map(|x| x.as_str()).map(String::from).collect())
    };
    let (mut out, included) = (list("excluded"), list("included"));
    let off: Vec<String> =
        DEFAULT_OFF.iter().filter(|d| !included.iter().chain(&out).any(|i| i == *d)).map(|d| d.to_string()).collect();
    out.extend(off);
    out.retain(|x| optional.contains(&x.as_str()));
    out
}

/// Remembers the optional steps left out (`sim_excluded` reads them back; the game greys their Preferences rows), and
/// the `DEFAULT_OFF` steps ticked.
pub fn save_sim_excluded(assets: &Path, ids: &[String]) -> Result<()> {
    let f = sim_choice_file(assets);
    std::fs::create_dir_all(f.parent().unwrap_or(assets))?;
    let included: Vec<&str> = DEFAULT_OFF.iter().copied().filter(|d| !ids.iter().any(|i| i == d)).collect();
    std::fs::write(&f, serde_json::json!({ "excluded": ids, "included": included }).to_string() + "\n")
        .with_context(|| format!("{}", f.display()))
}

/// One optional step's sizes for the wizard's row: `download` the bytes still to fetch (0 when `assets/source` holds
/// them), `disk` the bytes its outputs take (built) or will take (an estimate from a full build), `sources` the bytes
/// of its own downloads kept in `assets/source` (what "also the downloads" frees), `shared` when another setup in
/// this assets folder (the original game's, `assets/install`) reads the same files, so they stay.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Optional {
    pub id: &'static str,
    pub built: bool,
    pub download: u64,
    pub disk: u64,
    pub sources: u64,
    pub shared: bool,
}

/// A full build's outputs (2026-11-12, the 21-node theatre): the scenery 1,056 MB plus the roads 118 MB; the
/// ambientCG materials 313 MB, downloaded as 497 MB of zips (19 files, measured 2026-12-28).
const SCENERY_DISK: u64 = 1_174_000_000;
const TEXTURES_DISK: u64 = 313_000_000;
const TEXTURES_DOWNLOAD: u64 = 496_592_700;
/// The Epic Fury map's first build (modern-iaf/docs/terrain.md §18): its downloads (the Microsoft footprints' 290 MB
/// included) and its tree with its buildings.
const IRAN_DOWNLOAD: u64 = 15_140_000_000;
const IRAN_DISK: u64 = 805_000_000;
const IRAN_BUILDINGS_DISK: u64 = 161_000_000;

/// The scenery's own downloads (not the extracts the airbases' water is cut from, which stay), with their folders.
fn scenery_own_sources(assets: &Path) -> Vec<(iaf_tools::thirdparty::Download, PathBuf)> {
    let geo = iaf_tools::sim_bases::theatre_geo(sim_terrain::BOX);
    let water: Vec<&str> = iaf_tools::sim_coast::water_extracts(geo).iter().map(|(d, _)| d.file).collect();
    sim_scenery::downloads(geo)
        .into_iter()
        .filter(|d| !water.contains(&d.file))
        .map(|d| (d, assets.join("source/scenery")))
        .collect()
}

/// The scenery's and the roads' trees.
fn scenery_trees(assets: &Path) -> [PathBuf; 2] {
    ["scenery", "roads"].map(|d| assets.join(THEATRE).join(d))
}

/// The outputs of optional step `id` under `assets`.
fn optional_outputs(assets: &Path, id: &str) -> Vec<PathBuf> {
    match id {
        "sim-scenery" => {
            let [scenery, roads] = scenery_trees(assets);
            vec![scenery, roads, ground::staging(Kind::Scenery, assets)]
        }
        "sim-textures" => vec![assets.join("thirdparty/ambientcg")],
        IRAN => vec![assets.join(sim_terrain::iran::THEATRE)],
        _ => vec![],
    }
}

/// The bytes of the scenery's sources that are not on the disk: its own files and the extracts the roads read. With
/// none missing it is built here, not fetched ready-made.
fn scenery_download(assets: &Path) -> u64 {
    let geo = iaf_tools::sim_bases::theatre_geo(sim_terrain::BOX);
    let own = sim_scenery::downloads(geo).into_iter().map(|d| (d, assets.join("source/scenery")));
    let roads = iaf_tools::sim_coast::road_downloads(geo).into_iter().map(|d| (d, assets.join("source/roads")));
    own.chain(roads).filter(|(d, dir)| !iaf_tools::thirdparty::file_done(dir, d)).map(|(d, _)| d.bytes).sum()
}

/// The Epic Fury map's own downloads on the disk (`iran::own_sources`). Finding them takes seconds (the map's cells are
/// worked out) and every size on the wizard asks, so the list is kept while the download folders stay as they were (a
/// file added or removed changes its folder's time).
fn iran_own(assets: &Path) -> Vec<PathBuf> {
    use iaf_tools::imagery_run::{DEM_CACHE, S2_CACHE};
    type Key = (PathBuf, [Option<std::time::SystemTime>; 4]);
    static LAST: std::sync::Mutex<Option<(Key, Vec<PathBuf>)>> = std::sync::Mutex::new(None);
    let dirs = [S2_CACHE, DEM_CACHE, "source/roads", "source/scenery"].map(|d| filled_since(&assets.join(d)));
    if dirs.iter().all(Option::is_none) {
        return Vec::new();
    }
    let key = (assets.to_path_buf(), dirs);
    let mut last = LAST.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((_, v)) = last.as_ref().filter(|(k, _)| *k == key) {
        return v.clone();
    }
    let v = sim_terrain::iran::own_sources(assets);
    *last = Some((key, v.clone()));
    v
}

/// The folder's own time; None when it holds nothing.
fn filled_since(dir: &Path) -> Option<std::time::SystemTime> {
    std::fs::read_dir(dir).ok()?.next()?.ok()?;
    std::fs::metadata(dir).ok()?.modified().ok()
}

/// What the Epic Fury map downloads and what its tree then takes: from the package `ready`, or None built here.
fn iran_sizes(assets: &Path, ready: Option<Pin>) -> (u64, u64) {
    use sim_terrain::iran;
    let tree = assets.join(iran::THEATRE);
    let on_disk = own_bytes(&tree, &[Kind::Iran], assets);
    if iran::built(&tree) {
        return (0, on_disk);
    }
    if iran::ground_built(&tree) {
        // Its buildings too: only the surface types (from its own heights), the open sea's fill and the briefing's
        // coarse levels (from its own colour) and the towns' names (from the extracts on disk), a few MB, nothing
        // fetched, and the main roads, from the extracts (kept or fetched again).
        if iran::buildings_built(&tree) {
            return (if iran::main_roads_built(&tree) { 0 } else { iran::osm_download(assets) }, on_disk);
        }
        // A tree built before its buildings: only they are made, from the extracts (kept or fetched again).
        return (iran::buildings_download(assets), on_disk + IRAN_BUILDINGS_DISK);
    }
    if let Some(p) = ready {
        return (p.bytes, p.unpacked);
    }
    let sources: u64 = iran_own(assets).iter().map(|p| crate::disk_bytes(p)).sum();
    (IRAN_DOWNLOAD.saturating_sub(sources), IRAN_DISK)
}

/// The sim's optional steps' sizes (`Optional`), in the plan's order. The scenery and the Epic Fury map come ready-made
/// when this version has their package (`ground`): its sizes then.
pub fn sim_optional(assets: &Path, repo: &Path) -> Vec<Optional> {
    let pin = |k: Kind| Pin::of(k).filter(|p| p.current(&repo.join("modern-iaf/data/airbases")));
    use iaf_tools::thirdparty;
    let shared = assets.join("install").is_dir();
    let out = |id| optional_outputs(assets, id).iter().map(|p| crate::disk_bytes(p)).sum::<u64>();
    let scenery_dl = scenery_download(assets);
    let own = scenery_own_sources(assets);
    let scenery_built = assets.join(THEATRE).join("scenery/manifest.json").is_file();
    let scenery_pin = pin(Kind::Scenery);
    let scenery_dl = match &scenery_pin {
        _ if sim_scenery::ready_made(&repo.join("modern-iaf/data"), assets) => 0,
        Some(p) if scenery_dl > 0 => p.bytes,
        _ => scenery_dl,
    };
    // The textures: the zips not yet packed nor kept, a share of the whole download.
    let (src, dir) = (assets.join("source/ambientcg"), assets.join("thirdparty/ambientcg"));
    let mats: Vec<_> = thirdparty::LISTS.iter().flat_map(|(_, l)| l.iter()).collect();
    let textures_built = mats.iter().all(|m| thirdparty::is_done(&dir, m)) && iaf_tools::foliage::is_done(&dir);
    let missing = mats.iter().filter(|m| !thirdparty::is_done(&dir, m) && !thirdparty::zip_kept(&src, m)).count();
    vec![
        Optional {
            id: "sim-scenery",
            built: scenery_built,
            download: scenery_dl,
            disk: if scenery_built { out("sim-scenery") } else { scenery_pin.map_or(SCENERY_DISK, |p| p.unpacked) },
            sources: own.iter().map(|(d, dir)| crate::disk_bytes(&dir.join(d.file))).sum(),
            shared,
        },
        Optional {
            id: "sim-textures",
            built: textures_built,
            download: TEXTURES_DOWNLOAD * missing as u64 / mats.len().max(1) as u64,
            disk: if textures_built { out("sim-textures") } else { TEXTURES_DISK },
            sources: crate::disk_bytes(&src),
            shared,
        },
        {
            let built = sim_terrain::iran::built(&assets.join(sim_terrain::iran::THEATRE));
            let (download, disk) = iran_sizes(assets, pin(Kind::Iran));
            let sources = iran_own(assets).iter().map(|p| crate::disk_bytes(p)).sum();
            // Its downloads are its own (files of their own names in the shared caches): freed with it.
            Optional { id: IRAN, built, download, disk, sources, shared: false }
        },
    ]
}

/// What the terrain step would fetch over the network for these choices (`sim_terrain::would_fetch`): empty when it
/// reads only local files (the wizard's "Nothing to download" on the step's row). It reads the airbases' layouts
/// under `repo`; it only looks at files, never downloads.
pub fn sim_terrain_fetch(assets: &Path, repo: &Path, survey: bool) -> Result<Vec<String>> {
    let inputs = SimInputs { survey, ..SimInputs::default() };
    sim_terrain::would_fetch(&SimCtx { assets: assets.to_path_buf(), repo: repo.to_path_buf(), inputs }.terrain())
}

/// Removes optional step `id`'s data (its outputs and stamp) and, with `downloads`, its own downloads in
/// `assets/source`; returns the bytes freed. Data another setup in this folder reads too stays (an error says so).
pub fn sim_remove(assets: &Path, id: &str, downloads: bool) -> Result<u64> {
    let shared = assets.join("install").is_dir();
    let outputs = optional_outputs(assets, id);
    anyhow::ensure!(!outputs.is_empty(), "{id}: not an optional step");
    anyhow::ensure!(!(shared && id == "sim-textures"), "the textures are shared with another setup in this folder");
    let mut gone: Vec<PathBuf> = outputs;
    let stamp = stamp::sim_stamp_path(assets, id);
    gone.extend([stamp.with_extension("secs"), stamp.with_extension("unfinished"), stamp]);
    if downloads {
        // The Epic Fury map's downloads are its own (files of their own names in the shared caches).
        anyhow::ensure!(!shared || id == IRAN, "the downloads are shared with another setup in this folder");
        match id {
            "sim-scenery" => {
                for (d, dir) in scenery_own_sources(assets) {
                    gone.extend(["", ".ok", ".part"].map(|x| dir.join(format!("{}{x}", d.file))));
                }
            }
            IRAN => gone.extend(sim_terrain::iran::own_sources(assets)),
            _ => gone.push(assets.join("source/ambientcg")),
        }
    }
    let mut freed = 0;
    for p in gone {
        let n = crate::disk_bytes(&p);
        let r = if p.is_dir() { std::fs::remove_dir_all(&p) } else { std::fs::remove_file(&p) };
        match r {
            Ok(()) => freed += n,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => return Err(e).with_context(|| format!("{}", p.display())),
        }
    }
    Ok(freed)
}

/// Everything a sim run needs.
pub struct SimCtx {
    pub assets: PathBuf,
    /// The repo checkout (`modern-iaf/data`).
    pub repo: PathBuf,
    pub inputs: SimInputs,
}

impl SimCtx {
    pub(crate) fn data(&self) -> PathBuf {
        self.repo.join("modern-iaf/data")
    }

    /// The terrain run for these choices (`iaf-sim terrain`'s defaults); without the Survey no sheet folder.
    pub(crate) fn terrain(&self) -> sim_terrain::Run {
        sim_terrain::Run {
            out: self.assets.join(THEATRE),
            dem_cache: self.assets.join(iaf_tools::imagery_run::DEM_CACHE),
            s2_cache: self.assets.join(iaf_tools::imagery_run::S2_CACHE),
            sheet_index: self.assets.join("converted/imagery/.work/mapi2015/sheets.tsv"),
            sheets: if self.inputs.survey { survey_dir(&self.assets) } else { PathBuf::new() },
            airbases: self.data().join("airbases"),
            osm: self.assets.clone(),
            area: sim_terrain::BOX,
            detail: sim_terrain::DETAIL,
            threads: iaf_tools::progress::threads(),
        }
    }
}

/// Where the theatre's ground comes from in a run.
#[derive(Clone, Debug)]
pub enum Ground {
    /// Finished and current: nothing to fetch.
    Here,
    /// Ready-made, from the package of this version (`iaf_tools::ground`).
    Package(Pin),
    /// Built here, after the Survey's `sheets` still missing are downloaded.
    Local { sheets: usize },
}

/// Where the theatre's ground comes from for `ctx`'s choices. The one rule of every step, size and page that depends on
/// it. A ground whose sources are all here is built here: nothing to download then.
pub fn sim_ground(ctx: &SimCtx) -> Ground {
    let missing = ctx.inputs.survey_missing(&ctx.assets);
    if ctx.inputs.survey_fetch != Some(&[]) {
        return Ground::Local { sheets: missing };
    }
    let run = ctx.terrain();
    if sim_terrain::finished(&run) && sim_terrain::built_sheets(&run.out).len() >= ground::SHEETS {
        return Ground::Here;
    }
    if missing == 0 && sim_terrain::would_fetch(&run).is_ok_and(|v| v.is_empty()) {
        return Ground::Local { sheets: 0 };
    }
    match Pin::of(Kind::Israel).filter(|p| p.current(&run.airbases)) {
        Some(p) => Ground::Package(p),
        None => Ground::Local { sheets: missing },
    }
}

/// What a ground built here takes: the heights, the theatre, the compiled data, and a Survey sheet's mean size
/// (the wizard's `need_gb`). Sentinel-2 tiles with no room are read online.
const DEM_BYTES: u64 = 627_000_000;
const THEATRE_BYTES: u64 = 3_570_000_000;
const DATA_BYTES: u64 = 200_000_000;
const SHEET_BYTES: u64 = 17_270_000_000 / 79;
/// All the theatre's Sentinel-2 tiles, kept when the disk has room (the wizard's `S2_GB`).
const S2_BYTES: u64 = 8_280_000_000;

/// The room a package's download takes beside its files: the parts under way and what `iaf_tools::ground` keeps free.
const PARTS_BYTES: u64 = 1_300_000_000;

/// What setup still downloads and takes on the disk for a run's choices (the wizard's Welcome page), in bytes. A step
/// that is done and a file that is on the disk already add no download.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SimSizes {
    pub download: u64,
    /// The data once the run is done: the built files and the downloads it keeps.
    pub disk: u64,
    /// The free space the run needs at its peak.
    pub need: u64,
    /// The same without the optional steps: less than this and no run can start.
    pub need_required: u64,
    /// For a ground built here, the sources still to download: heights, Sentinel-2 and the Survey's sheets.
    pub dem: u64,
    pub s2: u64,
    pub sheets: u64,
}

/// The F-15's sources for the Ra'am and the Baz (step `sim-models`): (all of them, those not on the disk).
pub(crate) fn f15_bytes(assets: &Path) -> (u64, u64) {
    let src = assets.join("source/f15");
    let all = || iaf_tools::f15::SOURCE.iter().chain(iaf_tools::raam::COCKPIT_SOURCE);
    let missing = all().filter(|d| !iaf_tools::thirdparty::file_done(&src, d));
    (all().map(|d| d.bytes).sum(), missing.map(|d| d.bytes).sum())
}

/// [`SimSizes`] for `ctx`'s choices, from the packages' pins, the sources' sizes and what is on the disk.
// ponytail: an update of a package counts all of it, though only the changed parts download; reading its manifest
// before the run would give the exact figure.
pub fn sim_sizes(ctx: &SimCtx) -> SimSizes {
    let (assets, inputs) = (ctx.assets.as_path(), ctx.inputs);
    let on = |p: PathBuf| crate::disk_bytes(&p);
    let mut z = SimSizes::default();
    let (f15_all, f15_missing) = f15_bytes(assets);
    z.download = f15_missing;
    z.disk = f15_all + DATA_BYTES;
    z.need_required = f15_missing;
    let mut package = false;
    match sim_ground(ctx) {
        Ground::Here => {
            z.disk += THEATRE_BYTES;
            z.need_required += DATA_BYTES.saturating_sub(on(assets.join("converted/own")));
        }
        Ground::Package(p) => {
            let staged = on(ground::staging(Kind::Israel, assets));
            z.download += p.bytes.saturating_sub(staged);
            z.disk += p.unpacked;
            z.need_required += p.unpacked.saturating_sub(staged);
            z.need_required += DATA_BYTES.saturating_sub(on(assets.join("converted/own")));
            z.need_required += PARTS_BYTES;
            package = true;
        }
        Ground::Local { sheets } => {
            let kept = sim_terrain::s2_cached_bytes(&assets.join(iaf_tools::imagery_run::S2_CACHE));
            z.dem = DEM_BYTES.saturating_sub(on(assets.join(iaf_tools::imagery_run::DEM_CACHE)));
            z.s2 = S2_BYTES.saturating_sub(kept);
            z.sheets = sheets as u64 * SHEET_BYTES;
            let extracts = iaf_tools::sim_coast::water_extracts(iaf_tools::sim_bases::theatre_geo(sim_terrain::BOX));
            z.disk += DEM_BYTES + S2_BYTES + THEATRE_BYTES + ground::SHEETS as u64 * SHEET_BYTES;
            z.disk += extracts.iter().map(|(d, _)| d.bytes).sum::<u64>();
            z.download += z.dem + z.s2 + z.sheets;
            // The scenery built here downloads the same extracts among its sources: counted once, with it.
            if !inputs.scenery || Pin::of(Kind::Scenery).is_some() {
                let missing =
                    extracts.iter().filter(|(d, dir)| !iaf_tools::thirdparty::file_done(&assets.join(dir), d));
                z.download += missing.map(|(d, _)| d.bytes).sum::<u64>();
            }
            // Sentinel-2 is left out: a tile with no room on the disk is read online.
            z.need_required += ground_need(assets, sheets);
        }
    }
    let mut extra = 0;
    for o in sim_optional(assets, &ctx.repo) {
        let ticked = match o.id {
            "sim-scenery" => inputs.scenery,
            "sim-textures" => inputs.textures,
            _ => inputs.iran,
        };
        if !ticked {
            continue;
        }
        // The textures' zips are kept; a package's parts go once they are unpacked.
        let zips = if o.id == "sim-textures" { o.download } else { 0 };
        z.download += o.download;
        z.disk += o.disk + o.sources + zips;
        if !o.built {
            let made: u64 = optional_outputs(assets, o.id).into_iter().map(on).sum();
            extra += o.disk.saturating_sub(made) + zips;
        }
        let kind = match o.id {
            "sim-scenery" => Some(Kind::Scenery),
            IRAN => Some(Kind::Iran),
            _ => None,
        };
        if !package && o.download > 0 && kind.and_then(Pin::of).is_some() {
            extra += PARTS_BYTES;
            package = true;
        }
    }
    z.need = z.need_required + extra;
    z
}

/// The player's line when the server fails; the wizard says it in its language by this start (wizard.gd `reason`).
pub const NOT_READY_MADE: &str = "ready-made data unavailable";

/// The free space a build on this computer needs, asked for only once the server has failed: the other steps have
/// downloaded theirs meanwhile. None: the data is not built here instead.
pub(crate) type Here<'a> = Option<&'a dyn Fn() -> u64>;

/// Fetches the package `pin`; false when its server does not give it. The space `here` is checked before anything of
/// that build is downloaded; then the player is told that it starts.
pub(crate) fn ready_made(pin: &Pin, here: Here, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<bool> {
    came(ground::fetch(pin, assets, pr, cancel)?, here, assets, pr)
}

/// `ready_made` once the server has answered `got`.
fn came(got: Got, here: Here, assets: &Path, pr: &dyn Progress) -> Result<bool> {
    match got {
        Got::Ready => Ok(true),
        Got::Unavailable(why) => {
            pr.warn(&why);
            if let Some(need) = here {
                room(assets, need(), NOT_READY_MADE)?;
                pr.notice(NOT_READY_MADE);
            }
            Ok(false)
        }
    }
}

/// Fails when `assets`' disk has less than `need` bytes free, with the space to free (wizard.gd `failure` reads it).
fn room(assets: &Path, need: u64, why: &str) -> Result<()> {
    let short = need.saturating_sub(iaf_tools::imagery_run::free_bytes(assets).unwrap_or(u64::MAX));
    // Rounded up: freeing what the line says is enough.
    anyhow::ensure!(short == 0, "disk full: {why}: free {:.1} GB more", short.div_ceil(100_000_000) as f64 / 10.0);
    Ok(())
}

/// The bytes under `dir` without the packages under way in it.
fn own_bytes(dir: &Path, kinds: &[Kind], assets: &Path) -> u64 {
    let parts: u64 = kinds.iter().map(|k| crate::disk_bytes(&ground::staging(*k, assets))).sum();
    crate::disk_bytes(dir).saturating_sub(parts)
}

/// The free space the ground built here still needs, with `sheets` to download: without what is on the disk already, so
/// that a build that stopped goes on.
// ponytail: the Iran map's height tiles in the same cache count as the theatre's (0.6 GB at most); count by name if
// that ever fills a disk.
fn ground_need(assets: &Path, sheets: usize) -> u64 {
    let scenery: u64 = scenery_trees(assets).iter().map(|p| crate::disk_bytes(p)).sum();
    let theatre = own_bytes(&assets.join(THEATRE), &[Kind::Israel, Kind::Scenery], assets).saturating_sub(scenery);
    let dem = crate::disk_bytes(&assets.join(iaf_tools::imagery_run::DEM_CACHE));
    let extracts = iaf_tools::sim_coast::water_extracts(iaf_tools::sim_bases::theatre_geo(sim_terrain::BOX));
    let extracts = extracts.iter().filter(|(d, dir)| !iaf_tools::thirdparty::file_done(&assets.join(dir), d));
    DEM_BYTES.saturating_sub(dem)
        + THEATRE_BYTES.saturating_sub(theatre)
        + DATA_BYTES
        + extracts.map(|(d, _)| d.bytes).sum::<u64>()
        + sheets as u64 * SHEET_BYTES
}

/// The same for the scenery and its roads.
fn scenery_need(assets: &Path) -> u64 {
    let made: u64 = scenery_trees(assets).iter().map(|p| crate::disk_bytes(p)).sum();
    scenery_download(assets) + SCENERY_DISK.saturating_sub(made)
}

/// The same for the Epic Fury map.
fn iran_need(assets: &Path) -> u64 {
    let (download, disk) = iran_sizes(assets, None);
    let made = own_bytes(&assets.join(sim_terrain::iran::THEATRE), &[Kind::Iran], assets);
    download + disk.saturating_sub(made)
}

/// What the theatre's ground, and the scenery after it, may still take in this run when both are built here, the
/// Sentinel-2 tiles they would keep included. The Epic Fury map builds beside them and may be left out, so its check
/// counts this too: the disk has room for all of it, or the map is not started.
fn beside_iran(ctx: &SimCtx) -> u64 {
    let assets = ctx.assets.as_path();
    let ground = |sheets| {
        let kept = sim_terrain::s2_cached_bytes(&assets.join(iaf_tools::imagery_run::S2_CACHE));
        ground_need(assets, sheets) + S2_BYTES.saturating_sub(kept)
    };
    // Without the Survey's choice (the map's step alone on the command line) a finished ground is not built again.
    let done = ctx.inputs.survey_fetch.is_none() && sim_terrain::finished(&ctx.terrain());
    let ground = match sim_ground(ctx) {
        _ if done => 0,
        Ground::Here => 0,
        Ground::Local { sheets } => ground(sheets),
        Ground::Package(_) => ground(ctx.inputs.survey_missing(assets)),
    };
    let scenery = ctx.inputs.scenery && !sim_scenery::current(&ctx.data(), assets);
    ground + if scenery { scenery_need(assets) } else { 0 }
}

/// The parts of a package that never came whole, once the data was built here. Left behind they cost space only.
fn forget_package(kind: Kind, assets: &Path) {
    let _ = std::fs::remove_dir_all(ground::staging(kind, assets));
}

/// The package that mends `kind`'s data in a redo: the one it came from.
fn repair_pin(kind: Kind, redo: bool, ctx: &SimCtx) -> Option<Pin> {
    Pin::of(kind).filter(|p| redo && p.here(&ctx.assets) && p.current(&ctx.data().join("airbases")))
}

/// The sim's theatre under `assets/`.
pub const THEATRE: &str = "converted/terrain/israel";

/// Where the Survey of Israel sheet ZIPs are (`iaf-imagery fetch-mapi2015`).
pub fn survey_dir(assets: &Path) -> PathBuf {
    assets.join("source/imagery/mapi2015")
}

/// The Survey of Israel sheet ZIPs in `assets` (0: the Survey choice is not available).
pub fn survey_sheets(assets: &Path) -> usize {
    std::fs::read_dir(survey_dir(assets)).map_or(0, |d| {
        d.filter_map(|e| e.ok()).filter(|e| e.path().extension().is_some_and(|x| x.eq_ignore_ascii_case("zip"))).count()
    })
}

/// The sim's steps, in `iaf-sim all`'s order.
pub fn sim_plan(inputs: &SimInputs) -> Vec<Step> {
    let mut v = Vec::new();
    let mut add = |id, title, after: &[&'static str]| v.push(Step { id, title, required: true, after: after.to_vec() });
    // The Survey's missing sheets, before the terrain (`sim_run`).
    if inputs.survey_fetch.is_some() {
        add(SURVEY_FETCH, "imagery: Survey of Israel 2015 2 m sheets (data.gov.il)", &[]);
    }
    add(
        "sim-terrain",
        if inputs.survey {
            "terrain: Copernicus GLO-30 heights, Sentinel-2 imagery, the Survey of Israel 2 m photo over Israel"
        } else {
            "terrain: Copernicus GLO-30 heights, Sentinel-2 imagery"
        },
        &[],
    );
    add("sim-db", "units and weapons", &[]);
    add("sim-fm", "flight data: the jets' bd.ibx and envelopes", &[]);
    add("sim-own", "sounds, voices, keys and effects art", &[]);
    add(
        "sim-models",
        "the F-15I Ra'am and the F-15C Baz: the FlightGear F-15 in our paint (download, about 34 MB)",
        &[],
    );
    add("sim-airbases", "airbases: Ramon, Hatzerim, Nevatim, Ramat David, Tel Nof", &["sim-terrain"]);
    add("sim-missions", "training missions", &["sim-airbases", "sim-db"]);
    // Optional: the sim flies without it (no GDAL, offline, or left out).
    if inputs.scenery {
        v.push(Step {
        id: "sim-scenery",
        title: "scenery: buildings, trees, roads and city lights (OpenStreetMap, Microsoft footprints, GHS-BUILT-H, ETH canopy)",
        required: false,
        after: vec!["sim-airbases"],
        });
    }
    // Optional: the ground textures, the model detail and the scenery trees' foliage (the original's "textures" step).
    if inputs.textures {
        v.push(Step {
            id: "sim-textures",
            title: "textures: ambientCG CC0 materials for the ground, the models and the trees (download, about 497 MB)",
            required: false,
            after: vec![],
        });
    }
    // Optional, off until ticked (DEFAULT_OFF): the Epic Fury map east of today's theatre, its own tree.
    if inputs.iran {
        v.push(Step {
            id: IRAN,
            title: "Epic Fury map: Jordan, Iraq and Iran (Copernicus GLO-30 / GLO-90, Sentinel-2, OpenStreetMap, Microsoft building footprints; download, about 0.7 GB ready-made)",
            required: false,
            after: vec![],
        });
    }
    v
}

/// The converted folder's old name moved to the new one before the stamps are read (`iaf_tools::sim::move_old_converted`).
fn move_old_converted(ctx: &SimCtx) {
    if let Err(e) = iaf_tools::sim::move_old_converted(&ctx.assets) {
        eprintln!("Modern IAF: {e:#}");
    }
}

/// The step that downloads the Survey's missing sheets (the original game's step of the same id).
pub const SURVEY_FETCH: &str = "mapi2015-fetch";

/// Runs the sim's `steps` (from [`sim_plan`]) as [`crate::run`] does the original's. The terrain waits for the
/// Survey's sheets, and the steps that need neither run meanwhile. The wait is added here and leaves no line in the
/// terrain's stamp (`crate::after_lines`), which lists the sheets on disk: every theatre already built stays current.
/// A scenery built without some building heights holds its stamp (the game does not offer it at its start), and runs
/// here all the same: it asks for them again (`Stamp::again`).
pub fn sim_run(
    steps: &[Step],
    ctx: &SimCtx,
    redo: &Redo,
    events: &dyn Events,
    cancel: &AtomicBool,
) -> Vec<(&'static str, State)> {
    move_old_converted(ctx);
    sim_adopt(steps, ctx);
    let exec = |s: &Step, pr: &dyn Progress| exec(s, ctx, redo(s.id), pr, cancel);
    let stamp = |s: &Step| stamp::sim_of(s, ctx);
    crate::run_graph(&with_sheets_first(steps), redo, events, cancel, &stamp, &exec)
}

/// `steps` with the terrain waiting for the Survey's sheets.
fn with_sheets_first(steps: &[Step]) -> Vec<Step> {
    let mut steps = steps.to_vec();
    if let Some(t) = steps.iter_mut().find(|s| s.id == "sim-terrain") {
        t.after.push(SURVEY_FETCH);
    }
    steps
}

/// Stamps the steps whose outputs were built without a stamp and are current (`crate::adopt_with`), so the wizard
/// and the command line find them up to date instead of building them again: the terrain when its `meta.json` was
/// built from the same inputs and rules (`sim_terrain::stamp`), the scenery when its own stamps hold
/// (`sim_scenery::current`), any other step when its output is newer than every file that decides it (its code and
/// its authored inputs). Run before every preview and run (the wizard's and `iaf-sim`'s); `iaf-sim adopt` alone.
pub fn sim_adopt(steps: &[Step], ctx: &SimCtx) -> Vec<&'static str> {
    crate::adopt_with(steps, &|s| stamp::sim_of(s, ctx), &|s| sim_current(s.id, ctx))
}

/// Whether sim step `id`'s output on disk is what a run would make now (`sim_adopt`).
fn sim_current(id: &str, ctx: &SimCtx) -> bool {
    match id {
        "sim-terrain" => sim_terrain::current(&ctx.terrain()),
        IRAN => sim_terrain::iran::built(&ctx.assets.join(sim_terrain::iran::THEATRE)),
        "sim-scenery" => iaf_tools::sim_scenery::current(&ctx.data(), &ctx.assets),
        _ => {
            let Some((out, inputs)) = stamp::sim_io(id, ctx) else { return false };
            let code = stamp::code_paths(id).into_iter().map(|p| ctx.repo.join(p));
            let built = newest(&out);
            built.is_some() && inputs.into_iter().chain(code).all(|p| newest(&p) <= built)
        }
    }
}

/// The newest modification time of `p` or of any file under it; None when it does not exist.
fn newest(p: &Path) -> Option<std::time::SystemTime> {
    let m = std::fs::metadata(p).ok()?;
    if !m.is_dir() {
        return m.modified().ok();
    }
    std::fs::read_dir(p).ok()?.flatten().filter_map(|e| newest(&e.path())).max()
}

/// Which of the sim's steps a run would find up to date ([`crate::preview`]). With no step's output on disk (a new
/// player) none is, and no stamp is worked out: that hashes about 150 MB of authored files.
pub fn sim_preview(steps: &[Step], ctx: &SimCtx) -> Vec<(&'static str, bool)> {
    move_old_converted(ctx);
    let built = steps.iter().any(|s| stamp::sim_io(s.id, ctx).is_some_and(|(out, _)| out.exists()));
    if built {
        sim_adopt(steps, ctx);
    }
    // The Survey's download keeps no stamp: up to date with the ground finished or the scope's sheets on disk; else the
    // terrain runs too (its stamp lists the sheets it was built from).
    let missing = !matches!(sim_ground(ctx), Ground::Here | Ground::Local { sheets: 0 });
    let mut v = crate::preview_with(steps, &|s| if built { stamp::sim_of(s, ctx) } else { Ok(None) });
    for (id, up) in &mut v {
        match *id {
            SURVEY_FETCH => *up = !missing,
            "sim-terrain" => *up = *up && !missing,
            "sim-scenery" => *up = *up && sim_scenery::missing(&ctx.assets).is_empty(),
            _ => {}
        }
    }
    v
}

/// Each step's expected seconds for a run of `steps` (the wizard's "all steps" time left): 0 when up to date and not
/// redone, else the seconds its last finished run took (`Stamp::secs_path`), `None` when it never ran here.
pub fn sim_expected(steps: &[Step], ctx: &SimCtx, redo: &Redo) -> Vec<Option<f64>> {
    sim_preview(steps, ctx)
        .into_iter()
        .map(|(id, up)| {
            if up && !redo(id) {
                return Some(0.0);
            }
            let secs = stamp::sim_stamp_path(&ctx.assets, id).with_extension("secs");
            std::fs::read_to_string(secs).ok()?.trim().parse().ok()
        })
        .collect()
}

/// Runs one step; `redo`: the player asked to run it although it is up to date.
fn exec(step: &Step, ctx: &SimCtx, redo: bool, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    let (data, assets) = (ctx.data(), ctx.assets.as_path());
    match step.id {
        "sim-terrain" => {
            let run = ctx.terrain();
            // A finished ground whose sheets are not on this disk (ready-made, or deleted since) cannot be built again: the
            // package mends it, and without one it stays.
            let built = if ctx.inputs.survey { sim_terrain::built_sheets(&run.out).len() } else { 0 };
            let gone = built.saturating_sub(survey_sheets(assets));
            let sheets = ctx.inputs.survey_missing(assets).max(gone);
            let again = redo || gone > 0 && !sim_terrain::finished(&run);
            let mend = || Pin::of(Kind::Israel).filter(|p| sheets > 0 && p.current(&run.airbases));
            if again && let Some(p) = repair_pin(Kind::Israel, redo, ctx).or_else(mend) {
                anyhow::ensure!(ready_made(&p, None, assets, pr, cancel)?, "download failed: {NOT_READY_MADE}");
            } else if again {
                anyhow::ensure!(sheets == 0, "download failed: the ground's {sheets} sheets are not on this disk");
                forget_terrain(&run.out)?;
            }
            let up = sim_terrain::current(&run);
            sim_terrain::terrain(&run, pr, cancel)?;
            forget_package(Kind::Israel, assets);
            if up {
                return Ok(Outcome::UpToDate);
            }
        }
        "sim-db" => sim::db(&data, assets, pr, cancel)?,
        "sim-own" => {
            sim::own(&data, &ctx.repo, assets, pr, cancel)?;
            iaf_tools::sim_effects::effects_art(assets)?
        }
        "sim-airbases" => sim_bases::airbases(&data, assets, pr, cancel)?,
        "sim-missions" => sim::missions(&data, assets, pr, cancel)?,
        "sim-fm" => sim_fm0::fm(assets, pr)?,
        "sim-models" => return crate::steps::raam(assets, pr, cancel),
        "sim-scenery" => {
            let repair = repair_pin(Kind::Scenery, redo, ctx);
            let stale = || !sim_scenery::current(&data, assets) || !sim_scenery::missing(assets).is_empty();
            let wanted = |p: &Pin| scenery_download(assets) > 0 && p.fits(&data.join("airbases"), assets) && stale();
            let new = || Pin::of(Kind::Scenery).filter(wanted);
            let mend = repair.is_some();
            let need = || scenery_need(assets);
            let here: Here = if mend { None } else { Some(&need) };
            if let Some(p) = repair.or_else(new) {
                if ready_made(&p, here, assets, pr, cancel)? {
                    return Ok(Outcome::Done);
                }
                anyhow::ensure!(!mend, "download failed: {NOT_READY_MADE}");
            }
            return scenery(&data, assets, pr, cancel);
        }
        "sim-textures" => return crate::steps::textures_into(assets, pr, cancel),
        IRAN => {
            let tree = assets.join(sim_terrain::iran::THEATRE);
            let came = ground::marked(Kind::Iran, assets).is_some();
            let wanted = !sim_terrain::iran::built(&tree) && (came || !sim_terrain::iran::ground_built(&tree));
            let new = || Pin::of(Kind::Iran).filter(|p| wanted && p.current(&data.join("airbases")));
            let repair = repair_pin(Kind::Iran, redo, ctx);
            let mend = repair.is_some();
            let need = || iran_need(assets) + beside_iran(ctx);
            let here: Here = if mend { None } else { Some(&need) };
            if let Some(p) = repair.or_else(new) {
                if ready_made(&p, here, assets, pr, cancel)? {
                    return Ok(Outcome::Done);
                }
                anyhow::ensure!(!mend, "download failed: {NOT_READY_MADE}");
            }
            if redo {
                forget_terrain(&tree)?;
            }
            let up = sim_terrain::iran::built(&assets.join(sim_terrain::iran::THEATRE));
            sim_terrain::iran::terrain(assets, iaf_tools::progress::threads(), pr, cancel)?;
            forget_package(Kind::Iran, assets);
            if up {
                return Ok(Outcome::UpToDate);
            }
        }
        SURVEY_FETCH => {
            match sim_ground(ctx) {
                Ground::Here | Ground::Local { sheets: 0 } => return Ok(Outcome::UpToDate),
                Ground::Local { sheets } => room(assets, ground_need(assets, sheets), "the ground is built here")?,
                Ground::Package(p) => {
                    let need = || ground_need(assets, ctx.inputs.survey_missing(assets));
                    if ready_made(&p, Some(&need), assets, pr, cancel)? {
                        return Ok(Outcome::Done);
                    }
                }
            }
            let only = ctx.inputs.survey_fetch.unwrap_or_default();
            iaf_tools::mapi2015_fetch::fetch(&survey_dir(assets), only, pr, cancel)?
        }
        id => anyhow::bail!("unknown step {id}"),
    }
    Ok(Outcome::Done)
}

/// The scenery and road layer (`iaf-sim scenery`, modern-iaf/docs/scenery.md): skipped without GDAL, or offline with a
/// file to download.
fn scenery(data: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Outcome> {
    if !crate::tools().gdal && !sim_scenery::current(data, assets) {
        return Ok(Outcome::Skipped("GDAL is needed (gdalwarp, ogr2ogr)".into()));
    }
    match sim_scenery::scenery(data, assets, pr, cancel) {
        Ok(s) => {
            forget_package(Kind::Scenery, assets);
            Ok(if s.up_to_date { Outcome::UpToDate } else { Outcome::Done })
        }
        // Before the probe: a stop by the player is no missing connection.
        Err(e) if cancel.load(std::sync::atomic::Ordering::Relaxed) => Err(e),
        Err(_) if !crate::steps::reachable(crate::steps::SCENERY_PROBE) => Ok(Outcome::Skipped(
            "the scenery's sources cannot be reached (offline?): Scenery stays off; run setup again online".into(),
        )),
        Err(e) => Err(e),
    }
}

/// Makes `iaf-sim terrain` build the theatre in `out` again (a redo): its `meta.json` (whose `built_from` would say
/// "up to date") and its finished-unit marks (`.work/`) go; the tiles stay until they are written over.
fn forget_terrain(out: &Path) -> Result<()> {
    for p in [out.join("meta.json"), out.join(".work")] {
        let r = if p.is_dir() { std::fs::remove_dir_all(&p) } else { std::fs::remove_file(&p) };
        match r {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => {
                return Err(e).with_context(|| format!("{}", p.display()));
            }
            _ => {}
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    /// The steps that need no sheets run while they download, and also when that fails; the terrain waits for them, and
    /// its stamp has no line of it.
    #[test]
    fn only_the_terrain_waits_for_the_sheets() {
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let steps = with_sheets_first(&sim_plan(&SimInputs::default().with_survey("mapi2015")));
        let get = |id: &str| steps.iter().find(|s| s.id == id).unwrap();
        assert_eq!(get("sim-terrain").after, [SURVEY_FETCH]);
        assert_eq!(crate::after_lines(&get("sim-terrain").after, &Default::default()), "");
        for fails in [false, true] {
            // The sheets end only after a step that does not need them.
            let db = std::sync::Barrier::new(2);
            let sheets = AtomicBool::new(false);
            let exec = |s: &Step, _: &dyn Progress| -> Result<Outcome> {
                match s.id {
                    "sim-db" => _ = db.wait(),
                    SURVEY_FETCH => {
                        db.wait();
                        sheets.store(true, std::sync::atomic::Ordering::SeqCst);
                        anyhow::ensure!(!fails, "no sheet arrived");
                    }
                    "sim-terrain" => assert!(sheets.load(std::sync::atomic::Ordering::SeqCst)),
                    _ => {}
                }
                Ok(Outcome::Done)
            };
            let states = crate::run_graph(&steps, &|_| false, &Quiet, &AtomicBool::new(false), &|_| Ok(None), &exec);
            for (id, state) in states {
                let behind = ["sim-terrain", "sim-airbases", "sim-missions", "sim-scenery"].contains(&id);
                match id {
                    SURVEY_FETCH if fails => assert!(matches!(state, State::Failed(_)), "{state:?}"),
                    _ if fails && behind => assert_eq!(state, State::Blocked, "{id}"),
                    _ => assert_eq!(state, State::Done, "{id}"),
                }
            }
        }
    }

    #[test]
    fn the_plan_waits_terrain_then_bases_then_missions() {
        let p = sim_plan(&SimInputs::default());
        let after = |id: &str| p.iter().find(|s| s.id == id).unwrap().after.clone();
        assert_eq!(after("sim-airbases"), ["sim-terrain"]);
        assert_eq!(after("sim-missions"), ["sim-airbases", "sim-db"]);
        assert!(after("sim-fm").is_empty());
        assert_eq!(after("sim-scenery"), ["sim-airbases"]);
        assert!(!p.iter().find(|s| s.id == "sim-scenery").unwrap().required);
        assert!(!p.iter().find(|s| s.id == "sim-textures").unwrap().required);
        assert!(sim_plan(&SimInputs { survey: true, ..Default::default() })[0].title.contains("Survey"));
    }

    /// The Survey choice downloads first, only the sheets of its scope still missing: with them on disk the step is
    /// up to date without the network; the terrain keeps no `after` line for it (its stamp stays as built).
    #[test]
    fn the_survey_choice_fetches_only_missing_sheets() {
        use iaf_tools::mapi2015_fetch::SIM_BASES;
        assert!(sim_plan(&SimInputs::default()).iter().all(|s| s.id != SURVEY_FETCH));
        let bases = SimInputs::default().with_survey("mapi2015-bases");
        assert!(bases.survey && !SimInputs::default().with_survey("").survey);
        let p = sim_plan(&bases);
        assert!(p[0].id == SURVEY_FETCH && p[0].required);
        assert!(p.iter().all(|s| !s.after.contains(&SURVEY_FETCH)));
        let dir = std::env::temp_dir().join(format!("iaf-sim-survey-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        assert_eq!(bases.survey_missing(&dir), SIM_BASES.len());
        std::fs::create_dir_all(survey_dir(&dir)).unwrap();
        for s in SIM_BASES {
            std::fs::write(survey_dir(&dir).join(format!("{s}.zip")), "z").unwrap();
        }
        assert_eq!(bases.survey_missing(&dir), 0);
        assert_eq!(SimInputs::default().with_survey("mapi2015").survey_missing(&dir), 79 - SIM_BASES.len());
        let ctx = SimCtx { assets: dir.clone(), repo: dir.clone(), inputs: bases };
        let pr = iaf_tools::progress::Stdout;
        assert!(matches!(exec(&p[0], &ctx, false, &pr, &AtomicBool::new(false)), Ok(Outcome::UpToDate)));
        let up = |c: &SimCtx| sim_preview(&p, c).into_iter().find(|x| x.0 == SURVEY_FETCH).unwrap().1;
        assert!(up(&ctx), "the scope's sheets on disk: the download is up to date");
        assert!(sim_preview(&p, &ctx).iter().all(|x| !x.1 || x.0 == SURVEY_FETCH), "nothing built: every step runs");
        let all = SimCtx { inputs: SimInputs::default().with_survey("mapi2015"), ..ctx };
        assert!(!up(&all), "sheets missing: it will run");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A finished ground is kept, with its sheets gone from the disk or never there (ready-made): no download, no build,
    /// nothing to redo without them. Without the ground the sheets are asked for (no package here).
    #[test]
    fn a_finished_ground_needs_no_sheets() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-ground-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default().with_survey("mapi2015") };
        let run = ctx.terrain();
        assert!(!matches!(sim_ground(&ctx), Ground::Here));
        let zips: Vec<String> = (10..10 + ground::SHEETS).map(|n| format!("a{n}.zip 1")).collect();
        let built = |zips: &[String]| {
            let meta = serde_json::json!({ "built_from": sim_terrain::rules(&run.airbases, zips)["built_from"] });
            std::fs::create_dir_all(&run.out).unwrap();
            std::fs::write(run.out.join("meta.json"), meta.to_string()).unwrap();
        };
        built(&zips);
        assert!(matches!(sim_ground(&ctx), Ground::Here), "built here, its sheets deleted since");
        built(&zips[1..]);
        assert!(!matches!(sim_ground(&ctx), Ground::Here), "one sheet short: not whole");
        // A Sentinel-2 tile begun and not finished: that tile alone is owed, no package; not without the sheets.
        built(&zips);
        std::fs::create_dir_all(&run.s2_cache).unwrap();
        std::fs::write(run.s2_cache.join("ESA_WorldCover_10m_2021_v200_N31E034_S2RGBNIR.part"), "12").unwrap();
        assert!(!sim_terrain::s2_pending(&run) && matches!(sim_ground(&ctx), Ground::Here), "begun, no sheets");
        std::fs::create_dir_all(&run.sheets).unwrap();
        for n in 10..10 + ground::SHEETS {
            std::fs::write(run.sheets.join(format!("a{n}.zip")), "z").unwrap();
        }
        assert!(sim_terrain::s2_pending(&run) && matches!(sim_ground(&ctx), Ground::Here), "begun, every sheet");
        std::fs::remove_dir_all(&run.sheets).unwrap();
        std::fs::write(run.out.join(sim_terrain::PACKAGE_MARK), r#"{"id":"x"}"#).unwrap();
        std::fs::create_dir_all(&run.sheets).unwrap();
        std::fs::write(run.sheets.join("new.zip"), "z").unwrap();
        assert!(matches!(sim_ground(&ctx), Ground::Here), "ready-made: a sheet on the disk changes nothing");
        let plan = sim_plan(&ctx.inputs);
        let (pr, no) = (iaf_tools::progress::Stdout, AtomicBool::new(false));
        assert!(matches!(exec(&plan[0], &ctx, false, &pr, &no), Ok(Outcome::UpToDate)), "no sheet is fetched");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A server without the package: the step goes on, and the player is told in one line. With no room for the build
    /// here it stops before a source is asked for, and says how much to free.
    #[test]
    fn an_unavailable_package_is_told_and_passed_over() {
        struct Told(Mutex<Vec<String>>);
        impl Progress for Told {
            fn log(&self, _: &str) {}
            fn notice(&self, line: &str) {
                self.0.lock().unwrap().push(line.into());
            }
        }
        let dir = std::env::temp_dir().join(format!("iaf-sim-unavailable-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let told = Told(Mutex::default());
        let get = |here: Here| came(Got::Unavailable("no answer".into()), here, &dir, &told);
        let e = get(Some(&|| u64::MAX / 2)).unwrap_err().to_string();
        assert!(e.starts_with("disk full: ready-made data unavailable: free ") && e.ends_with(" GB more"), "{e}");
        assert!(!get(None).unwrap(), "a repair is not built here");
        assert!(told.0.lock().unwrap().is_empty(), "no build here is announced");
        assert!(!get(Some(&|| 0)).unwrap());
        assert_eq!(*told.0.lock().unwrap(), [NOT_READY_MADE]);
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The space a build here needs: all of it for a new player, only the rest where a build stopped; the parts of a
    /// package under way are no part of it.
    #[test]
    fn the_need_leaves_out_what_is_on_the_disk() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-need-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let put = |p: PathBuf, bytes: u64| {
            std::fs::create_dir_all(p.parent().unwrap()).unwrap();
            std::fs::write(p, vec![0; bytes as usize]).unwrap();
        };
        let new = ground_need(&dir, ground::SHEETS);
        assert!((21_500_000_000..22_500_000_000).contains(&new), "a new player: {new}");
        assert_eq!(new - ground_need(&dir, 0), ground::SHEETS as u64 * SHEET_BYTES);
        let (scenery, iran) = (scenery_need(&dir), iran_need(&dir));
        assert_eq!(iran, IRAN_DOWNLOAD + IRAN_DISK);
        for k in [Kind::Israel, Kind::Scenery, Kind::Iran] {
            put(ground::staging(k, &dir).join("part_001.bin"), 500);
        }
        assert_eq!([ground_need(&dir, ground::SHEETS), scenery_need(&dir), iran_need(&dir)], [new, scenery, iran]);
        put(dir.join(THEATRE).join("L1/a.png"), 1000);
        put(dir.join(iaf_tools::imagery_run::DEM_CACHE).join("a.tif"), 200);
        put(dir.join(THEATRE).join("scenery/b.bin"), 30);
        put(dir.join(sim_terrain::iran::THEATRE).join("L1/a.png"), 4);
        assert_eq!(new - ground_need(&dir, ground::SHEETS), 1200, "the theatre and the heights, not the scenery");
        assert_eq!((scenery - scenery_need(&dir), iran - iran_need(&dir)), (30, 4));
        // The Epic Fury map leaves room for a ground and a scenery that may be built beside it.
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let inputs = SimInputs::default().with_survey("mapi2015");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs };
        let ground = ground_need(&dir, ground::SHEETS) + S2_BYTES;
        assert_eq!(beside_iran(&ctx), ground + scenery_need(&dir));
        let ctx = SimCtx { inputs: ctx.inputs.without(&["sim-scenery"]), ..ctx };
        assert_eq!(beside_iran(&ctx), ground, "the scenery left out");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A left-out optional step is neither in the plan nor run; the choice is remembered.
    #[test]
    fn an_optional_step_left_out_is_not_planned() {
        let ids = |i: SimInputs| sim_plan(&i).iter().map(|s| s.id).collect::<Vec<_>>();
        let all = ids(SimInputs::default());
        assert!(all.contains(&"sim-scenery") && all.contains(&"sim-textures"));
        let without = ids(SimInputs::default().without(&["sim-scenery", "sim-terrain"]));
        assert!(!without.contains(&"sim-scenery") && without.contains(&"sim-textures"));
        assert!(without.contains(&"sim-terrain"), "a required step cannot be left out");
        let dir = std::env::temp_dir().join(format!("iaf-sim-choice-{}", std::process::id()));
        assert_eq!(sim_excluded(&dir), [IRAN], "only the default-off steps left out before the first run");
        save_sim_excluded(&dir, &["sim-textures".into()]).unwrap();
        assert_eq!(sim_excluded(&dir), ["sim-textures"], "the Epic Fury map ticked");
        save_sim_excluded(&dir, &[IRAN.into()]).unwrap();
        assert_eq!(sim_excluded(&dir), [IRAN]);
        save_sim_excluded(&dir, &[IRAN.into(), "sim-textures".into()]).unwrap();
        assert_eq!(sim_excluded(&dir), [IRAN, "sim-textures"], "left out once");
        assert!(!ids(SimInputs::default().without(&[IRAN])).contains(&IRAN));
        // A choice saved before the map existed has no "included": the map stays left out.
        std::fs::write(sim_choice_file(&dir), r#"{"excluded":[]}"#).unwrap();
        assert_eq!(sim_excluded(&dir), [IRAN]);
        // A required step left out by an older file is read back as included: it runs.
        save_sim_excluded(&dir, &["sim-missions".into(), "sim-terrain".into(), "sim-scenery".into()]).unwrap();
        assert_eq!(sim_excluded(&dir), ["sim-scenery"]);
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// Removing a left-out step's data: its outputs and stamp go, its downloads only when asked, the airbases' extracts
    /// never; with another setup in the folder the shared files stay.
    #[test]
    fn removing_an_optional_step() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-remove-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let put = |p: &str, n: usize| {
            std::fs::create_dir_all(dir.join(p).parent().unwrap()).unwrap();
            std::fs::write(dir.join(p), vec![0u8; n]).unwrap();
        };
        put("converted/terrain/israel/scenery/manifest.json", 10);
        put("converted/terrain/israel/roads/main.bin", 5);
        put("converted/modern-iaf/sim-scenery.stamp", 1);
        let own = &scenery_own_sources(&dir)[0].0;
        put(&format!("source/scenery/{}", own.file), 7);
        put(&format!("source/scenery/{}", iaf_tools::sim_coast::osm_extract().file), 3);
        let o = sim_optional(&dir, &dir);
        assert!(o[0].built && o[0].disk == 15 && o[0].sources == 7 && !o[0].shared, "{o:?}");
        assert_eq!(sim_remove(&dir, "sim-scenery", false).unwrap(), 16);
        assert!(
            !dir.join(THEATRE).join("scenery").exists() && !dir.join("converted/modern-iaf/sim-scenery.stamp").exists()
        );
        assert!(dir.join("source/scenery").join(own.file).exists(), "the downloads stay unless asked");
        assert!(!sim_optional(&dir, &dir)[0].built);
        std::fs::create_dir_all(dir.join("install")).unwrap();
        assert!(sim_remove(&dir, "sim-scenery", true).is_err(), "shared with another setup: kept");
        assert!(sim_remove(&dir, "sim-textures", false).is_err());
        std::fs::remove_dir(dir.join("install")).unwrap();
        assert_eq!(sim_remove(&dir, "sim-scenery", true).unwrap(), 7);
        assert!(
            dir.join("source/scenery").join(iaf_tools::sim_coast::osm_extract().file).exists(),
            "the airbases' extract stays"
        );
        assert!(sim_remove(&dir, "sim-terrain", false).is_err(), "a required step has no removal");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A sim run on a scratch root with a fake terrain: the small steps run, then are up to date; the terrain's
    /// stamp follows the Survey choice.
    #[test]
    fn stamps_make_a_second_run_up_to_date() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-setup-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(dir.join(THEATRE)).unwrap();
        std::fs::write(dir.join(THEATRE).join("meta.json"), "{}").unwrap();
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo: repo.clone(), inputs: SimInputs::default() };
        // The textures step has no stamp (it checks its own files, as the original's does).
        let steps: Vec<_> = sim_plan(&ctx.inputs).into_iter().filter(|s| s.id != "sim-textures").collect();
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let ran = Mutex::new(Vec::new());
        let go = |ctx: &SimCtx| {
            ran.lock().unwrap().clear();
            crate::run_graph(
                &steps,
                &|_| false,
                &Quiet,
                &AtomicBool::new(false),
                &|s| stamp::sim_of(s, ctx),
                &|s, _| {
                    ran.lock().unwrap().push(s.id);
                    Ok(Outcome::Done)
                },
            )
        };
        assert!(go(&ctx).iter().all(|(_, s)| *s == State::Done));
        // The outputs the stamps ask for (the fake run wrote none).
        for f in [
            "converted/missions/sim.bdb.json",
            "converted/own/keys.json",
            "converted/own/iaf.ibx",
            "converted/own/resource/md/bd.ibx",
            "converted/own/planes/f15c/cockpit_fg.glb",
            "converted/terrain/israel/scenery/manifest.json",
            "converted/terrain/iran/meta.json",
        ] {
            std::fs::create_dir_all(dir.join(f).parent().unwrap()).unwrap();
            std::fs::write(dir.join(f), "").unwrap();
        }
        std::fs::create_dir_all(dir.join("converted/modern-iaf/missions")).unwrap();
        let st = go(&ctx);
        assert!(st.iter().all(|(_, s)| *s == State::UpToDate), "{st:?}");
        assert!(sim_expected(&steps, &ctx, &|_| false).iter().all(|e| *e == Some(0.0)), "up to date: no time");
        assert!(sim_expected(&steps, &ctx, &|_| true).iter().all(|e| e.is_some()), "each run's seconds were recorded");
        assert!(sim_preview(&steps, &ctx).iter().all(|(_, up)| *up));
        let survey = SimCtx { inputs: SimInputs { survey: true, ..Default::default() }, ..ctx };
        std::fs::create_dir_all(survey_dir(&dir)).unwrap();
        std::fs::write(survey_dir(&dir).join("a.zip"), "z").unwrap();
        assert_eq!(survey_sheets(&dir), 1);
        let up: Vec<_> = sim_preview(&steps, &survey).into_iter().filter(|p| !p.1).map(|p| p.0).collect();
        assert_eq!(
            up,
            ["sim-terrain", "sim-scenery"],
            "the Survey redoes the terrain and the scenery (its roofs' colours), not the bases nor the missions"
        );
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A failed scenery step costs no finished step: the second run finds both terrains up to date and runs the
    /// scenery alone. A redo of everything that failed there goes on the same way once the redo is asked no more.
    #[test]
    fn a_failed_scenery_leaves_the_terrain_finished() {
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let dir = std::env::temp_dir().join(format!("iaf-sim-scenery-fails-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let steps = sim_plan(&ctx.inputs);
        // The steps a run executes; the scenery fails when `fails`. Adoption first, as `sim_run`.
        let go = |redo: bool, fails: bool| {
            sim_adopt(&steps, &ctx);
            let ran = Mutex::new(Vec::new());
            let exec = |s: &Step, _: &dyn Progress| {
                ran.lock().unwrap().push(s.id);
                anyhow::ensure!(!(fails && s.id == "sim-scenery"), "no canopy tile");
                let out = stamp::sim_io(s.id, &ctx).unwrap().0;
                std::fs::create_dir_all(out.parent().unwrap())?;
                if s.id == "sim-missions" {
                    std::fs::create_dir_all(out)?
                } else {
                    std::fs::write(out, "{}")?
                }
                Ok(Outcome::Done)
            };
            let stamp = |s: &Step| stamp::sim_of(s, &ctx);
            crate::run_graph(&steps, &|_| redo, &Quiet, &AtomicBool::new(false), &stamp, &exec);
            ran.into_inner().unwrap()
        };
        assert_eq!(go(false, true).len(), steps.len(), "the first run");
        assert_eq!(go(false, true), ["sim-scenery"], "it fails again");
        assert_eq!(go(true, true).len(), steps.len(), "a redo of every step");
        assert_eq!(go(false, false), ["sim-scenery"], "Retry after it");
        assert!(go(false, false).is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// Built without its building heights the scenery is done and stamped: the game offers no step at its start. Each
    /// later run runs it, and it alone, with nothing ticked, until the heights are there.
    #[test]
    fn a_scenery_without_heights_asks_for_them_at_every_run() {
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let dir = std::env::temp_dir().join(format!("iaf-sim-heights-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let steps = sim_plan(&ctx.inputs);
        // The steps a run executes, and the states it ends with; the scenery lacks `missing`, and with `gap` also
        // another source.
        let gap = AtomicBool::new(false);
        let go = |missing: &str| {
            sim_adopt(&steps, &ctx);
            let ran = Mutex::new(Vec::new());
            let exec = |s: &Step, _: &dyn Progress| {
                ran.lock().unwrap().push(s.id);
                anyhow::ensure!(missing != "stopped", "stopped");
                let out = stamp::sim_io(s.id, &ctx).unwrap().0;
                std::fs::create_dir_all(out.parent().unwrap())?;
                match s.id {
                    "sim-missions" => std::fs::create_dir_all(out)?,
                    "sim-scenery" => std::fs::write(out, format!("{{\"missing\": [{missing}]}}"))?,
                    _ => std::fs::write(out, "{}")?,
                }
                if s.id == "sim-scenery" && gap.load(std::sync::atomic::Ordering::Relaxed) {
                    return Ok(Outcome::Skipped("built, incomplete".into()));
                }
                Ok(Outcome::Done)
            };
            let stamp = |s: &Step| stamp::sim_of(s, &ctx);
            let states = crate::run_graph(&steps, &|_| false, &Quiet, &AtomicBool::new(false), &stamp, &exec);
            let ok = |s: &State| matches!(s, State::Done | State::UpToDate | State::Skipped(_));
            assert!(missing == "stopped" || states.iter().all(|(_, s)| ok(s)), "{states:?}");
            ran.into_inner().unwrap()
        };
        let to_do = || -> Vec<_> { sim_preview(&steps, &ctx).into_iter().filter(|p| !p.1).map(|p| p.0).collect() };
        let stamped = || {
            let of = |s: &Step| stamp::sim_of(s, &ctx);
            crate::stamped_with(&steps, &of).iter().all(|(_, up)| *up == Some(true))
        };
        assert_eq!(go(r#""a", "b", "c", "d""#).len(), steps.len(), "the first run, no heights at all");
        assert!(stamped(), "nothing to offer at the game's start");
        assert_eq!(to_do(), ["sim-scenery"]);
        assert_eq!(go("stopped"), ["sim-scenery"], "a run stopped while it asks");
        assert!(stamped(), "leaves the scenery finished");
        assert_eq!(go(r#""a", "b""#), ["sim-scenery"], "a later run, two of them there");
        gap.store(true, std::sync::atomic::Ordering::Relaxed);
        assert_eq!(go(""), ["sim-scenery"], "the server is back, another source is gone");
        assert!(!stamped() && to_do() == ["sim-scenery"], "built with a gap: not finished");
        gap.store(false, std::sync::atomic::Ordering::Relaxed);
        assert_eq!(go(""), ["sim-scenery"], "all there");
        assert!(go("").is_empty() && to_do().is_empty() && stamped(), "then up to date");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A terrain that failed in a redo goes on from its finished units: at Retry, and after the wizard was closed in
    /// the middle of that and opened again. Then it is up to date.
    #[test]
    fn a_failed_terrain_goes_on_from_its_marks() {
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let dir = std::env::temp_dir().join(format!("iaf-sim-terrain-fails-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let out = dir.join(THEATRE);
        std::fs::create_dir_all(&out).unwrap();
        // One run of the terrain, 4 units long, in a wizard just opened (a new context, adoption first): the units it
        // makes until it stops `after` that many, with an error or by the wizard's close.
        let go = |redo: bool, after: usize, close: bool| {
            let ctx = SimCtx { assets: dir.clone(), repo: repo.clone(), inputs: SimInputs::default() };
            let steps = crate::only(&sim_plan(&ctx.inputs), &["sim-terrain"]);
            assert!(sim_adopt(&steps, &ctx).is_empty(), "a half made terrain is not adopted");
            let (made, cancel) = (Mutex::new(Vec::new()), AtomicBool::new(false));
            let exec = |_: &Step, _: &dyn Progress| {
                if redo {
                    forget_terrain(&out)?;
                }
                std::fs::create_dir_all(out.join(".work"))?;
                for u in 0..4 {
                    let mark = out.join(".work").join(format!("done_{u}"));
                    if mark.exists() {
                        continue;
                    }
                    if made.lock().unwrap().len() == after {
                        cancel.store(close, std::sync::atomic::Ordering::Relaxed);
                        anyhow::bail!("stopped");
                    }
                    std::fs::write(mark, "")?;
                    made.lock().unwrap().push(u);
                }
                std::fs::write(out.join("meta.json"), "{}")?;
                Ok(Outcome::Done)
            };
            let stamp = |s: &Step| stamp::sim_of(s, &ctx);
            let state = crate::run_graph(&steps, &|_| redo, &Quiet, &cancel, &stamp, &exec).remove(0).1;
            (made.into_inner().unwrap(), state)
        };
        assert_eq!(go(false, 4, false), (vec![0, 1, 2, 3], State::Done));
        assert_eq!(go(true, 1, false), (vec![0], State::Failed("stopped".into())), "a redo starts from nothing");
        assert_eq!(go(false, 2, true), (vec![1, 2], State::Cancelled), "Retry goes on, the wizard is closed");
        assert_eq!(go(false, 4, false), (vec![3], State::Done), "opened again, it goes on");
        assert_eq!(go(false, 4, false), (vec![], State::UpToDate));
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The wizard's "Nothing to download" check on an empty root: it reads the airbases under the repo given, not
    /// under the working folder (Godot runs in the project's folder, the tests in the crate's), lists what the
    /// terrain would fetch, and writes nothing.
    #[test]
    fn terrain_fetch_reads_the_repo_given_and_writes_nothing() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-fetch-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let v = sim_terrain_fetch(&dir, &repo, false).expect("the check runs outside the repo root");
        assert!(v.iter().any(|n| n == "sentinel-2"), "an empty root reads Sentinel-2: {v:?}");
        assert!(v.len() > 1, "and the DEM tiles: {v:?}");
        assert!(!dir.exists(), "the check writes nothing");
    }

    /// Outputs built without a stamp (a command line run before every run stamped, an agent's build): the current
    /// ones are adopted (the terrain by its meta.json's `built_from`, the others newer than their code and inputs),
    /// so the wizard finds them up to date; an output older than its code, a terrain from other inputs, a scenery
    /// whose own stamps do not hold are not.
    #[test]
    fn current_outputs_without_stamps_are_adopted() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-adopt-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let steps: Vec<_> = sim_plan(&ctx.inputs).into_iter().filter(|s| s.id != "sim-textures").collect();
        std::fs::create_dir_all(dir.join(THEATRE)).unwrap();
        let meta = serde_json::json!({ "built_from": sim_terrain::stamp(&ctx.terrain()) });
        std::fs::write(dir.join(THEATRE).join("meta.json"), meta.to_string()).unwrap();
        let grade = sim_terrain::grade_text(&ctx.terrain().airbases);
        std::fs::write(dir.join(THEATRE).join("grade.txt"), grade).unwrap();
        for f in [
            "converted/missions/sim.bdb.json",
            "converted/own/keys.json",
            "converted/own/iaf.ibx",
            "converted/own/resource/md/bd.ibx",
            "converted/terrain/israel/scenery/manifest.json",
            "converted/modern-iaf/missions/missionlist.json",
        ] {
            std::fs::create_dir_all(dir.join(f).parent().unwrap()).unwrap();
            std::fs::write(dir.join(f), "").unwrap();
        }
        // The Epic Fury map built on another machine and copied in (no stamp, no sources): adopted by its built_from.
        let iran = dir.join(sim_terrain::iran::THEATRE);
        std::fs::create_dir_all(&iran).unwrap();
        let meta =
            serde_json::json!({ "built_from": sim_terrain::iran::stamp(), "roads": sim_terrain::iran::road_layers() });
        std::fs::write(iran.join("meta.json"), meta.to_string()).unwrap();
        let roads = iran.join(sim_terrain::iran::MAIN_ROADS);
        std::fs::create_dir_all(&roads).unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::main_roads_stamp() });
        std::fs::write(roads.join("manifest.json"), made.to_string()).unwrap();
        let b = iran.join(sim_terrain::iran::BUILDINGS);
        std::fs::create_dir_all(&b).unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::buildings_stamp() });
        std::fs::write(b.join("manifest.json"), made.to_string()).unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::surface_stamp() });
        std::fs::write(iran.join(sim_terrain::iran::SURFACE_MADE), made.to_string()).unwrap();
        std::fs::write(iran.join(sim_terrain::iran::SURFACE), "").unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::overview_stamp() });
        std::fs::write(iran.join(sim_terrain::iran::OVERVIEW), made.to_string()).unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::sea_stamp() });
        std::fs::write(iran.join(sim_terrain::iran::SEA_MADE), made.to_string()).unwrap();
        // No extract on disk here: the names were made from none.
        std::fs::write(iran.join(sim_terrain::iran::PLACES), "[]").unwrap();
        let made = serde_json::json!({ "made_from": sim_terrain::iran::places_stamp(), "files": [] });
        std::fs::write(iran.join(sim_terrain::iran::PLACES_MADE), made.to_string()).unwrap();
        // The flight data built before its code: not adopted.
        let old = std::fs::File::options().write(true).open(dir.join("converted/own/resource/md/bd.ibx")).unwrap();
        old.set_modified(std::time::UNIX_EPOCH + std::time::Duration::from_secs(86400)).unwrap();
        let adopted = sim_adopt(&steps, &ctx);
        assert_eq!(adopted, ["sim-terrain", "sim-db", "sim-own", "sim-airbases", "sim-missions", IRAN], "{adopted:?}");
        let stale: Vec<_> = sim_preview(&steps, &ctx).into_iter().filter(|p| !p.1).map(|p| p.0).collect();
        assert_eq!(stale, ["sim-fm", "sim-models", "sim-scenery"], "only what is not current will run");
        assert!(sim_adopt(&steps, &ctx).is_empty(), "a stamp once written is not adopted again");
        // A terrain built from other inputs (another box) is not adopted.
        std::fs::remove_file(stamp::sim_stamp_path(&dir, "sim-terrain")).unwrap();
        std::fs::write(dir.join(THEATRE).join("meta.json"), r#"{"built_from":{"box":[0,0,1,1]}}"#).unwrap();
        assert!(!sim_adopt(&steps, &ctx).contains(&"sim-terrain"));
        // A stale step's dependents are not adopted: it runs again, and may make something else.
        for id in ["sim-db", "sim-missions"] {
            std::fs::remove_file(stamp::sim_stamp_path(&dir, id)).unwrap();
        }
        let db = std::fs::File::options().write(true).open(dir.join("converted/missions/sim.bdb.json")).unwrap();
        db.set_modified(std::time::UNIX_EPOCH + std::time::Duration::from_secs(86400)).unwrap();
        assert!(sim_adopt(&steps, &ctx).is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The textures step keeps a stamp as the others do: after its run the plan finds it up to date ("will run" every
    /// time before 2026-11-14, `stamp::sim_io` had no arm for it).
    #[test]
    fn the_textures_step_keeps_a_stamp() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-textures-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let plan: Vec<_> = sim_plan(&ctx.inputs).into_iter().filter(|s| s.id == "sim-textures").collect();
        assert_eq!(plan.len(), 1);
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let st = crate::run_graph(
            &plan,
            &|_| false,
            &Quiet,
            &AtomicBool::new(false),
            &|s| stamp::sim_of(s, &ctx),
            &|s, _| {
                let out = stamp::sim_io(s.id, &ctx).unwrap().0;
                std::fs::create_dir_all(out.parent().unwrap()).unwrap();
                std::fs::write(&out, "{}").unwrap();
                Ok(Outcome::Done)
            },
        );
        assert!(st.iter().all(|(_, s)| *s == State::Done), "{st:?}");
        assert_eq!(crate::preview_with(&plan, &|s| stamp::sim_of(s, &ctx)), [("sim-textures", true)]);
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// `iaf-sim airbases` runs the airbases' step and the terrain it waits for through the graph: the wizard then
    /// finds both up to date, as after its own run.
    #[test]
    fn a_step_run_alone_writes_the_wizards_stamp() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-alone-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let plan: Vec<_> = sim_plan(&ctx.inputs).into_iter().filter(|s| s.id != "sim-textures").collect();
        let alone = crate::only(&plan, &["sim-airbases"]);
        assert_eq!(alone.iter().map(|s| s.id).collect::<Vec<_>>(), ["sim-terrain", "sim-airbases"]);
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let st = crate::run_graph(
            &alone,
            &|_| false,
            &Quiet,
            &AtomicBool::new(false),
            &|s| stamp::sim_of(s, &ctx),
            &|s, _| {
                let out = stamp::sim_io(s.id, &ctx).unwrap().0;
                std::fs::create_dir_all(out.parent().unwrap()).unwrap();
                std::fs::write(&out, "{}").unwrap();
                Ok(Outcome::Done)
            },
        );
        assert!(st.iter().all(|(_, s)| *s == State::Done), "{st:?}");
        let up: Vec<_> =
            crate::preview_with(&plan, &|s| stamp::sim_of(s, &ctx)).into_iter().filter(|p| p.1).map(|p| p.0).collect();
        assert_eq!(up, ["sim-terrain", "sim-airbases"]);
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// A redo of the terrain drops its "up to date" mark and its unit marks, not its tiles.
    #[test]
    fn a_terrain_redo_forgets_the_marks() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-forget-{}", std::process::id()));
        std::fs::create_dir_all(dir.join(".work")).unwrap();
        std::fs::create_dir_all(dir.join("L3")).unwrap();
        for f in ["meta.json", ".work/s2_8m_1", "L3/c_0_0.jpg"] {
            std::fs::write(dir.join(f), "x").unwrap();
        }
        forget_terrain(&dir).unwrap();
        assert!(!dir.join("meta.json").exists() && !dir.join(".work").exists() && dir.join("L3/c_0_0.jpg").exists());
        forget_terrain(&dir).unwrap();
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// The airbases' outlines decide the terrain (the Survey photo gives way inside them): a changed outline makes
    /// the terrain, and what stands on it, out of date.
    #[test]
    fn an_airbase_change_redoes_the_terrain() {
        let root = std::env::temp_dir().join(format!("iaf-sim-bases-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let (repo, assets) = (root.join("repo"), root.join("assets"));
        let bases = repo.join("modern-iaf/data/airbases");
        std::fs::create_dir_all(&bases).unwrap();
        std::fs::write(bases.join("ramon.json"), "{}").unwrap();
        std::fs::create_dir_all(assets.join(THEATRE)).unwrap();
        std::fs::write(assets.join(THEATRE).join("meta.json"), "{}").unwrap();
        let ctx = SimCtx { assets: assets.clone(), repo, inputs: SimInputs::default() };
        let steps = sim_plan(&ctx.inputs);
        let terrain = steps.iter().find(|s| s.id == "sim-terrain").unwrap();
        stamp::sim_of(terrain, &ctx).unwrap().unwrap().write().unwrap();
        assert!(stamp::sim_of(terrain, &ctx).unwrap().unwrap().holds());
        std::fs::write(bases.join("ramon.json"), "{\"boundary\": []}").unwrap();
        assert!(!stamp::sim_of(terrain, &ctx).unwrap().unwrap().holds());
        let _ = std::fs::remove_dir_all(&root);
    }

    /// A ground with a stamp of before 2026-12-22 (the code's hash, every byte of the layouts) is current for the
    /// wizard, the game's start and a run, which writes today's stamp; one of another box is not.
    #[test]
    fn an_old_terrain_stamp_counts_while_the_ground_is_current() {
        struct Quiet;
        impl Events for Quiet {
            fn state(&self, _: &Step, _: &State) {}
            fn log(&self, _: &Step, _: &str) {}
        }
        let dir = std::env::temp_dir().join(format!("iaf-sim-old-stamp-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let ctx = SimCtx { assets: dir.clone(), repo, inputs: SimInputs::default() };
        let steps = crate::only(&sim_plan(&ctx.inputs), &["sim-terrain"]);
        std::fs::create_dir_all(dir.join(THEATRE)).unwrap();
        let grade = sim_terrain::grade_text(&ctx.terrain().airbases);
        std::fs::write(dir.join(THEATRE).join("grade.txt"), grade).unwrap();
        let built = |meta: serde_json::Value| {
            std::fs::write(dir.join(THEATRE).join("meta.json"), meta.to_string()).unwrap();
            let path = stamp::sim_stamp_path(&dir, "sim-terrain");
            std::fs::create_dir_all(path.parent().unwrap()).unwrap();
            std::fs::write(path, "iaf-setup 0123456789abcdef\nstep sim-terrain\n").unwrap();
        };
        let up = || sim_preview(&steps, &ctx)[0].1;
        built(serde_json::json!({ "built_from": { "box": [0, 0, 1, 1] } }));
        assert!(!up(), "another box");
        built(serde_json::json!({ "built_from": sim_terrain::stamp(&ctx.terrain()) }));
        assert!(up());
        let stamp = |s: &Step| stamp::sim_of(s, &ctx);
        let exec = |s: &Step, pr: &dyn Progress| exec(s, &ctx, false, pr, &AtomicBool::new(false));
        let go = || crate::run_graph(&steps, &|_| false, &Quiet, &AtomicBool::new(false), &stamp, &exec).remove(0).1;
        assert_eq!(go(), State::UpToDate);
        let text = std::fs::read_to_string(stamp::sim_stamp_path(&dir, "sim-terrain")).unwrap();
        assert!(text.starts_with("rules ") && up(), "{text}");
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// What of a base's layout each step sees: a cable or a name nothing of the ground, a parking spot the scenery
    /// alone, a taxiway the heights and the scenery, the outline both.
    #[test]
    fn a_layout_change_redoes_only_what_reads_it() {
        let root = std::env::temp_dir().join(format!("iaf-sim-layout-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let bases = root.join("modern-iaf/data/airbases");
        std::fs::create_dir_all(&bases).unwrap();
        let ctx = SimCtx { assets: root.join("assets"), repo: root.clone(), inputs: SimInputs::default() };
        let texts = |layout: serde_json::Value| {
            std::fs::write(bases.join("a.json"), layout.to_string()).unwrap();
            let steps = sim_plan(&ctx.inputs);
            ["sim-terrain", "sim-scenery"]
                .map(|id| stamp::sim_of(steps.iter().find(|s| s.id == id).unwrap(), &ctx).unwrap().unwrap().text)
        };
        let layout = serde_json::json!({ "icao": "LLXX", "boundary": [[31.0, 34.0], [31.0, 34.1], [31.1, 34.1]],
            "parking": [{ "ref": "1", "lat": 31.0, "lon": 34.0 }], "taxiways": [] });
        let was = texts(layout.clone());
        let changes = |key: &str, v: serde_json::Value| {
            let mut l = layout.clone();
            l[key] = v;
            let now = texts(l);
            [now[0] != was[0], now[1] != was[1]]
        };
        assert_eq!(changes("cables", serde_json::json!([1])), [false, false]);
        assert_eq!(changes("name", serde_json::json!("other")), [false, false]);
        assert_eq!(changes("parking", serde_json::json!([])), [false, true]);
        assert_eq!(changes("taxiways", serde_json::json!([{ "points": [[31.0, 34.0]], "width_m": 9 }])), [true, true]);
        assert_eq!(changes("boundary", serde_json::json!([[31.0, 34.0]])), [true, true]);
        let _ = std::fs::remove_dir_all(&root);
    }
}
