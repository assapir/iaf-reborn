//! Modern IAF's ready-made data (modern-iaf/docs/ground-package.md): the theatre's ground, the Epic Fury map and the
//! scenery, built once by us and downloaded in parts, so a player's setup neither fetches their sources nor builds
//! them. `pack` makes a package from a finished tree; `fetch` brings the one pinned in this version of the game
//! (`data/ground/<name>.json`) into `assets/`. A server that fails gives `Got::Unavailable`: setup then builds here.
//!
//! On the server a package is `ground/<name>/<id>/manifest.json` with `LICENCE.txt`, and zip parts of about 64 MB in
//! `ground/<name>/parts/`. The id comes from the manifest's hash and a part's name from the part's, so a path never
//! changes its content, and a new package shares the parts that stayed the same. A part's files go into a staging
//! folder in the tree once the part's SHA-256 holds, and into place only when every one is there, the tree's last file
//! (`Kind::last`: the one that says "finished") at the very end: a run stopped anywhere leaves nothing half made that
//! counts as done, and the next one goes on from the files it has.
//!
//! The 1998 game's setup takes its photos the same way (docs/imagery-package.md), and the scenery's sources from our
//! copies of them (`copies`).

use std::collections::{BTreeMap, HashSet};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::progress::{Progress, check, download_line, par_map, par_map_all};
use crate::thirdparty::{Download, fetch_files, fetch_into, file_done, sha256_file};
use crate::{imagery_tiles, log, scenery, sim_scenery, sim_terrain};

/// Where the packages are; `IAF_GROUND_URL` names another place (a test server, a `file://` folder), "off" none: all is
/// built here.
pub const BASE_URL: &str = "https://data.moderniaf.fly/";
/// Beside a tree's last file: the package it came from.
pub const MARK: &str = sim_terrain::PACKAGE_MARK;
/// A part's size before the next begins (the files in it whole).
const PART_BYTES: u64 = 64_000_000;
/// Parts downloading at once.
const JOBS: usize = 4;
/// The waits before a part that failed (each with `fetch_files`' own tries) is asked for again.
const WAITS_S: &[u64] = if cfg!(test) { &[0] } else { &[5, 20, 60] };
/// The free space a download leaves beside its own files.
const KEEP_FREE: u64 = 1_000_000_000;
const FORMAT: u64 = 1;
/// The licence of Microsoft's building footprints.
const CDLA: &str = include_str!("../data/ground/CDLA-Permissive-2.0.txt");
/// The Survey of Israel's sheets (`mapi2015_fetch`): a ground made from fewer is not whole.
pub const SHEETS: usize = 79;

/// One package: what of `assets/` it holds.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// The theatre's heights and colour (`iaf-sim terrain`).
    Israel,
    /// The Epic Fury map (`iaf-sim terrain-iran`), its buildings and roads with it.
    Iran,
    /// The theatre's buildings, trees, roads, city lights and towns' names (`iaf-sim scenery`).
    Scenery,
    /// The 1998 game's photos (`imagery_tiles`): the Survey's sheets around its airbases.
    SurveyBases,
    /// The Survey's other sheets.
    Survey,
    /// The Sentinel-2 composite.
    Sentinel2,
    /// What the 1998 game's scenery and roads read of their sources (`scenery::cut`).
    ScenerySources,
}

impl Kind {
    pub const ALL: [Kind; 7] = [
        Kind::Israel,
        Kind::Iran,
        Kind::Scenery,
        Kind::SurveyBases,
        Kind::Survey,
        Kind::Sentinel2,
        Kind::ScenerySources,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Kind::Israel => "israel",
            Kind::Iran => "iran",
            Kind::Scenery => "scenery",
            Kind::SurveyBases => "survey-bases",
            Kind::Survey => "survey",
            Kind::Sentinel2 => "sentinel2",
            Kind::ScenerySources => "scenery-sources",
        }
    }

    /// One of the 1998 game's photos.
    fn photo(self) -> bool {
        matches!(self, Kind::SurveyBases | Kind::Survey | Kind::Sentinel2)
    }

    /// Its tree under `assets/`.
    pub fn tree(self) -> &'static str {
        match self {
            Kind::Iran => sim_terrain::iran::THEATRE,
            Kind::SurveyBases => "source/imagery/ready/survey-bases",
            Kind::Survey => "source/imagery/ready/survey",
            Kind::Sentinel2 => "source/imagery/ready/sentinel2",
            Kind::ScenerySources => scenery::cut::READY,
            _ => "converted/terrain/israel",
        }
    }

    /// The tree's file written last: with it there, the step's output is finished.
    fn last(self) -> &'static str {
        match self {
            Kind::Scenery => "scenery/manifest.json",
            _ => "meta.json",
        }
    }

    /// Its files and folders in the tree; the other steps' stay.
    fn tops(self) -> Vec<String> {
        let levels = (0..=sim_terrain::ROOT_LEVEL).map(|l| format!("L{l}"));
        match self {
            Kind::Israel => levels.chain(["meta.json".into(), sim_terrain::GRADE_FILE.into()]).collect(),
            Kind::Iran => {
                let rest = ["meta.json", "overview.json", "places.json", "places_made.json", "sea.json"];
                let more = ["terraintype.dat", "terraintype.json", "roads", "scenery"];
                levels.chain(rest.into_iter().chain(more).map(String::from)).collect()
            }
            Kind::Scenery => ["scenery", "roads", "places.json"].map(String::from).to_vec(),
            Kind::SurveyBases | Kind::Survey | Kind::Sentinel2 => ["t", "meta.json"].map(String::from).to_vec(),
            Kind::ScenerySources => ["osm", "ms", "ghs", "eth", "meta.json"].map(String::from).to_vec(),
        }
    }

    fn mark(self, tree: &Path) -> PathBuf {
        tree.join(self.last()).with_file_name(MARK)
    }

    /// The licences and credits that go with it, as a file of the package and beside its manifest.
    fn licence(self) -> String {
        let own = match self {
            Kind::Israel => include_str!("../data/ground/LICENCE_israel.txt"),
            Kind::Iran => include_str!("../data/ground/LICENCE_iran.txt"),
            Kind::Scenery => include_str!("../data/ground/LICENCE_scenery.txt"),
            Kind::SurveyBases | Kind::Survey => include_str!("../data/ground/LICENCE_survey.txt"),
            Kind::Sentinel2 => include_str!("../data/ground/LICENCE_sentinel2.txt"),
            Kind::ScenerySources => include_str!("../data/ground/LICENCE_scenery-sources.txt"),
        };
        format!("{own}{}", if matches!(self, Kind::Iran | Kind::Scenery | Kind::ScenerySources) { CDLA } else { "" })
    }

    /// The licence text's name in the tree (two packages share the theatre's).
    fn licence_file(self) -> String {
        format!("LICENCE_{}.txt", self.name())
    }

    /// What decides its content: a local build by this code, from the sheets `zips`, makes the same.
    fn rules(self, airbases: &Path, zips: &[String]) -> Value {
        match self {
            Kind::Israel => sim_terrain::rules(airbases, zips),
            Kind::Iran => sim_terrain::iran::rules(),
            Kind::Scenery => {
                json!({ "ground": sim_terrain::rules(airbases, zips), "scenery": sim_scenery::rules(airbases) })
            }
            Kind::SurveyBases | Kind::Survey | Kind::Sentinel2 => imagery_tiles::rules(),
            Kind::ScenerySources => scenery::cut::rules(),
        }
    }
}

/// The server's address; None when `IAF_GROUND_URL` is "off".
pub fn base() -> Option<String> {
    let set = std::env::var("IAF_GROUND_URL").ok().filter(|u| !u.is_empty());
    let url = set.unwrap_or_else(|| BASE_URL.into());
    (url != "off").then(|| format!("{}/", url.trim_end_matches('/')))
}

/// A package this version of the game knows: its place, its manifest's hash and its sizes.
#[derive(Clone, Debug)]
pub struct Pin {
    pub kind: Kind,
    pub id: String,
    manifest_sha256: String,
    manifest_bytes: u64,
    /// The parts' bytes, and their files' unpacked.
    pub bytes: u64,
    pub unpacked: u64,
    rules: Value,
    /// The server's address, "/" at its end.
    pub base: String,
}

impl Pin {
    /// The package of `kind` pinned in this version; None before one is published.
    pub fn of(kind: Kind) -> Option<Pin> {
        let text = match kind {
            Kind::Israel => include_str!("../data/ground/israel.json"),
            Kind::Iran => include_str!("../data/ground/iran.json"),
            Kind::Scenery => include_str!("../data/ground/scenery.json"),
            Kind::SurveyBases => include_str!("../data/ground/survey-bases.json"),
            Kind::Survey => include_str!("../data/ground/survey.json"),
            Kind::Sentinel2 => include_str!("../data/ground/sentinel2.json"),
            Kind::ScenerySources => include_str!("../data/ground/scenery-sources.json"),
        };
        Pin::parse(kind, text, &base()?)
    }

    /// A pin file's text (`pack` writes it); None for an empty one.
    pub fn parse(kind: Kind, text: &str, base: &str) -> Option<Pin> {
        let v: Value = serde_json::from_str(text).ok()?;
        let s = |k: &str| v[k].as_str().map(String::from);
        Some(Pin {
            kind,
            id: s("id")?,
            manifest_sha256: s("manifest_sha256")?,
            manifest_bytes: v["manifest_bytes"].as_u64()?,
            bytes: v["bytes"].as_u64()?,
            unpacked: v["unpacked"].as_u64()?,
            rules: v["rules"].clone(),
            base: format!("{}/", base.trim_end_matches('/')),
        })
    }

    /// Whether this version's code would build the same: a package older than a change of the rules is not used.
    pub fn current(&self, airbases: &Path) -> bool {
        self.rules == self.kind.rules(airbases, &self.sheets())
    }

    /// The Survey sheets its ground was built from.
    fn sheets(&self) -> Vec<String> {
        let from = if self.kind == Kind::Scenery { &self.rules["ground"] } else { &self.rules };
        let zips = from["built_from"]["survey_zips"].as_array();
        zips.into_iter().flatten().filter_map(|z| z.as_str().map(String::from)).collect()
    }

    /// `current`, and for the scenery: the ground in `assets` is the one it was built on.
    pub fn fits(&self, airbases: &Path, assets: &Path) -> bool {
        let ground = || sim_terrain::made_by(&assets.join(Kind::Israel.tree()), &self.rules["ground"], airbases);
        self.current(airbases) && (self.kind != Kind::Scenery || ground())
    }

    /// Whether the data in `assets` is this package, whole.
    pub fn here(&self, assets: &Path) -> bool {
        let tree = assets.join(self.kind.tree());
        tree.join(self.kind.last()).is_file() && marked(self.kind, assets).as_ref() == Some(&self.id)
    }
}

/// The id of the package `kind`'s data in `assets` came from; None for data built here.
pub fn marked(kind: Kind, assets: &Path) -> Option<String> {
    let v: Value = serde_json::from_slice(&std::fs::read(kind.mark(&assets.join(kind.tree()))).ok()?).ok()?;
    v["id"].as_str().map(String::from)
}

/// A file of a package: its path in the tree, its size and hash.
struct Entry {
    path: String,
    bytes: u64,
    sha256: String,
}

struct Part {
    file: String,
    bytes: u64,
    sha256: String,
    files: Vec<Entry>,
}

/// The manifest's parts. Its hash is pinned; the paths are checked all the same, since files are written by them.
fn parts_of(manifest: &[u8]) -> Result<Vec<Part>> {
    let v: Value = serde_json::from_slice(manifest)?;
    ensure!(v["format"] == FORMAT, "manifest format {}", v["format"]);
    let part = |p: &Value| -> Option<Part> {
        let files = p["files"]
            .as_array()?
            .iter()
            .map(|f| Some(Entry { path: f[0].as_str()?.into(), bytes: f[1].as_u64()?, sha256: f[2].as_str()?.into() }));
        Some(Part {
            file: p["file"].as_str()?.into(),
            bytes: p["bytes"].as_u64()?,
            sha256: p["sha256"].as_str()?.into(),
            files: files.collect::<Option<_>>()?,
        })
    };
    let parts: Vec<Part> =
        v["parts"].as_array().and_then(|a| a.iter().map(part).collect()).context("the manifest's parts")?;
    let plain = |p: &str| {
        !p.contains(['\\', ':']) && p.split('/').all(|c| !c.is_empty() && !c.starts_with('.')) && !p.is_empty()
    };
    for p in &parts {
        ensure!(plain(&p.file) && !p.file.contains('/'), "part name {}", p.file);
        for f in &p.files {
            ensure!(plain(&f.path), "file name {}", f.path);
        }
    }
    Ok(parts)
}

/// How `fetch` ended.
#[derive(Debug, PartialEq)]
pub enum Got {
    Ready,
    /// The server does not give the package (down, a web page, a bad part), and why.
    Unavailable(String),
}

/// A part's own progress: its fraction, and the lines worth keeping of `fetch_files`.
struct PartProgress<'a> {
    pr: &'a dyn Progress,
    bytes: u64,
    now: &'a AtomicU64,
}

impl Progress for PartProgress<'_> {
    fn log(&self, line: &str) {
        if !line.contains("MB to download") && !line.starts_with("downloaded ") {
            self.pr.log(line);
        }
    }
    fn fraction(&self, f: f32) {
        self.now.store((self.bytes as f64 * f64::from(f)) as u64, Ordering::Relaxed);
    }
}

/// One file of the package into `dir`, checked against its hash (`thirdparty::fetch_files`: resumed, a web page is
/// refused).
// ponytail: leaks the three strings a `Download` holds, a few hundred bytes a part; an owned `Download` if that grows.
fn get(pin: &Pin, name: &str, sum: &str, bytes: u64, dir: &Path, pr: &PartProgress, stop: &AtomicBool) -> Result<()> {
    let leak = |s: String| -> &'static str { Box::leak(s.into_boxed_str()) };
    let folder = if name.ends_with(".zip") { "parts" } else { &pin.id };
    let url = leak(format!("{}ground/{}/{folder}/{name}", pin.base, pin.kind.name()));
    let d = Download { file: leak(name.into()), url, sha256: leak(sum.into()), bytes };
    fetch_files(&[d], dir, pr, stop).map(|_| ())
}

/// A failed download: this computer's fault (the disk is full, a file is in use) is an error, anything else the
/// server's.
fn server_fault(e: anyhow::Error, cancel: &AtomicBool) -> Result<String> {
    check(cancel)?;
    let t = format!("{e:#}");
    if ["disk full", "still in use", "os error"].iter().any(|w| t.contains(w)) { Err(e) } else { Ok(t) }
}

fn remove(p: &Path) -> Result<()> {
    let r = if p.is_dir() { std::fs::remove_dir_all(p) } else { std::fs::remove_file(p) };
    match r {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e).with_context(|| format!("{}", p.display())),
        _ => Ok(()),
    }
}

/// A downloaded file and its mark.
fn forget_file(dir: &Path, name: &str) -> Result<()> {
    remove(&dir.join(format!("{name}.ok")))?;
    remove(&dir.join(name))
}

/// Where a package waits in its tree until it is whole.
pub fn staging(kind: Kind, assets: &Path) -> PathBuf {
    assets.join(kind.tree()).join(format!(".package_{}", kind.name()))
}

/// `from` to `to`, over a file that is there.
fn place(from: &Path, to: &Path) -> Result<()> {
    if let Some(d) = to.parent() {
        std::fs::create_dir_all(d)?;
    }
    std::fs::rename(from, to).with_context(|| format!("{}", to.display()))
}

/// Puts the files on the disk itself, so that a power cut later finds them whole.
fn flush(new: &mut Vec<(PathBuf, std::fs::File)>) -> Result<()> {
    par_map_all(new, |(p, f)| f.sync_all().with_context(|| format!("{}", p.display())))
        .into_iter()
        .collect::<Result<()>>()?;
    new.clear();
    Ok(())
}

/// The files `want` of the part `zip` into `stage`, each checked against its own hash and on the disk before the part
/// goes.
fn unpack(zip: &Path, part: &Part, want: &HashSet<&str>, stage: &Path) -> Result<()> {
    let mut z = zip::ZipArchive::new(std::io::BufReader::new(std::fs::File::open(zip)?))?;
    let mut new = Vec::new();
    for e in part.files.iter().filter(|e| want.contains(e.path.as_str())) {
        let mut b = Vec::with_capacity(e.bytes as usize);
        z.by_name(&e.path)?.take(e.bytes + 1).read_to_end(&mut b)?;
        ensure!(format!("{:x}", Sha256::digest(&b)) == e.sha256, "{}: {} does not fit the manifest", part.file, e.path);
        let to = stage.join(&e.path);
        std::fs::create_dir_all(to.parent().unwrap_or(stage))?;
        let mut f = std::fs::File::create(&to).with_context(|| format!("{}", to.display()))?;
        f.write_all(&b).with_context(|| format!("{}", to.display()))?;
        new.push((to, f));
        // A few files flushed together: one by one, the scenery's 23,500 took most of its time. macOS allows 256 open files.
        if new.len() >= 24 {
            flush(&mut new)?;
        }
    }
    flush(&mut new)
}

/// Brings the package `pin` into `assets`: only the parts with a file that is missing or other there. Errors are this
/// computer's (the disk, a cancel); the data there before stays until every new file has arrived.
pub fn fetch(pin: &Pin, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Got> {
    let tree = assets.join(pin.kind.tree());
    std::fs::create_dir_all(&tree)?;
    fetch_in(pin, &tree, crate::imagery_run::free_bytes(&tree), pr, cancel)
}

/// `fetch` into `tree`, on a disk with `free` bytes (None: not known).
fn fetch_in(pin: &Pin, tree: &Path, free: Option<u64>, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Got> {
    let hold = tree.join(format!(".package_{}", pin.kind.name()));
    let (dir, stage) = (hold.join(&pin.id), hold.join(&pin.id).join("files"));
    // What a run for another version left.
    for e in std::fs::read_dir(&hold).into_iter().flatten().flatten().filter(|e| e.path() != dir) {
        remove(&e.path())?;
    }
    std::fs::create_dir_all(&stage)?;
    log!(pr, "ready-made {}: {}ground/{}/{}", pin.kind.name(), pin.base, pin.kind.name(), pin.id);
    let none = AtomicU64::new(0);
    let quiet = PartProgress { pr, bytes: 0, now: &none };
    // Its mark says that it was whole once; a power cut since may have emptied it.
    if !sha256_file(&dir.join("manifest.json")).is_ok_and(|s| s == pin.manifest_sha256) {
        forget_file(&dir, "manifest.json")?;
    }
    if let Err(e) = get(pin, "manifest.json", &pin.manifest_sha256, pin.manifest_bytes, &dir, &quiet, cancel) {
        return server_fault(e, cancel).map(Got::Unavailable);
    }
    let parts = parts_of(&std::fs::read(dir.join("manifest.json"))?)?;

    // The files there already, in the tree or unpacked by a run that stopped.
    let files: Vec<&Entry> = parts.iter().flat_map(|p| &p.files).collect();
    let same = |p: PathBuf, e: &Entry| {
        std::fs::metadata(&p).is_ok_and(|m| m.len() == e.bytes) && sha256_file(&p).is_ok_and(|s| s == e.sha256)
    };
    let have = par_map(&files, cancel, |e| Ok(same(tree.join(&e.path), e) || same(stage.join(&e.path), e)))?;
    let want: HashSet<&str> = files.iter().zip(&have).filter(|(_, h)| !**h).map(|(e, _)| e.path.as_str()).collect();
    let todo: Vec<&Part> = parts.iter().filter(|p| p.files.iter().any(|e| want.contains(e.path.as_str()))).collect();
    let need: u64 = files.iter().filter(|e| want.contains(e.path.as_str())).map(|e| e.bytes).sum::<u64>()
        + todo.iter().map(|p| p.bytes).max().unwrap_or(0) * JOBS as u64
        + KEEP_FREE;
    if let Some(free) = free.filter(|f| *f < need && !todo.is_empty()) {
        let gb = |b: u64| b as f64 / 1e9;
        bail!("disk full: {:.1} GB free, the ready-made data needs {:.1} GB", gb(free), gb(need));
    }
    let (all, total) = (parts.iter().map(|p| p.bytes).sum::<u64>(), todo.iter().map(|p| p.bytes).sum::<u64>());
    log!(pr, "{} MB to download ({} MB kept from before)", total / 1_000_000, (all - total) / 1_000_000);

    let failed: Mutex<Option<Result<String>>> = Mutex::new(None);
    let (next, done, stop) = (AtomicUsize::new(0), AtomicU64::new(0), AtomicBool::new(false));
    let slots: Vec<AtomicU64> = (0..JOBS).map(|_| AtomicU64::new(0)).collect();
    let fail = |r: Result<String>| {
        failed.lock().unwrap().get_or_insert(r);
        stop.store(true, Ordering::Relaxed);
    };
    let worker = |now: &AtomicU64| {
        while let Some(p) = todo.get(next.fetch_add(1, Ordering::Relaxed)) {
            let ppr = PartProgress { pr, bytes: p.bytes, now };
            let mut waits = WAITS_S.iter();
            // A part that does not unpack (its bytes lost in a power cut) goes and is asked for again.
            let take = || -> Result<()> {
                get(pin, &p.file, &p.sha256, p.bytes, &dir, &ppr, &stop)?;
                let r = unpack(&dir.join(&p.file), p, &want, &stage);
                forget_file(&dir, &p.file)?;
                r
            };
            while let Err(e) = take() {
                if stop.load(Ordering::Relaxed) {
                    return;
                }
                match (server_fault(e, cancel), waits.next()) {
                    (Ok(why), Some(s)) => {
                        log!(pr, "{why}; trying again");
                        let t0 = Instant::now();
                        while t0.elapsed() < Duration::from_secs(*s) && !stop.load(Ordering::Relaxed) {
                            std::thread::sleep(Duration::from_millis(100));
                        }
                    }
                    (r, _) => return fail(r),
                }
            }
            now.store(0, Ordering::Relaxed);
            done.fetch_add(p.bytes, Ordering::Relaxed);
        }
    };
    std::thread::scope(|sc| {
        let (worker, t0) = (&worker, Instant::now());
        let workers: Vec<_> = slots.iter().map(|s| sc.spawn(move || worker(s))).collect();
        let mut last = 0;
        while !workers.iter().all(|w| w.is_finished()) {
            if cancel.load(Ordering::Relaxed) {
                stop.store(true, Ordering::Relaxed);
            }
            std::thread::sleep(Duration::from_millis(100));
            let now = done.load(Ordering::Relaxed) + slots.iter().map(|s| s.load(Ordering::Relaxed)).sum::<u64>();
            pr.fraction((now as f64 / total.max(1) as f64) as f32 * 0.98);
            if t0.elapsed().as_secs() >= last + crate::thirdparty::FETCH_LOG_S {
                last = t0.elapsed().as_secs();
                pr.log(&download_line(now, total, now, t0.elapsed().as_secs_f64()));
            }
        }
    });
    check(cancel)?;
    if let Some(r) = failed.into_inner().unwrap() {
        return r.map(Got::Unavailable);
    }
    install(pin, tree, &stage, &files)?;
    // A leftover here costs space only; the next run for another version clears it.
    let _ = std::fs::remove_dir_all(&hold);
    log!(pr, "ready-made {}: in place", pin.kind.name());
    Ok(Got::Ready)
}

/// The files of `stage` into the tree. The last file leaves the tree first and comes back last, so a run stopped here
/// is not finished; the next one finds every file in the one place or the other.
fn install(pin: &Pin, tree: &Path, stage: &Path, files: &[&Entry]) -> Result<()> {
    let last = pin.kind.last();
    if stage.join(last).is_file() {
        remove(&tree.join(last))?;
    } else {
        place(&tree.join(last), &stage.join(last))?;
    }
    // The marks of units built here say nothing about these files.
    if pin.kind != Kind::Scenery {
        remove(&tree.join(".work"))?;
    }
    for e in files.iter().filter(|e| e.path != last) {
        let from = stage.join(&e.path);
        if from.is_file() {
            place(&from, &tree.join(&e.path))?;
        }
    }
    // What the package does not hold, in its own folders: nodes of an older build.
    let ours: HashSet<PathBuf> = files.iter().map(|e| tree.join(&e.path)).collect();
    for top in pin.kind.tops().iter().map(|t| tree.join(t)).filter(|t| t.is_dir()) {
        for f in crate::walk_files(&top)?.iter().filter(|f| !ours.contains(*f)) {
            remove(f)?;
        }
    }
    let mark = pin.kind.mark(tree);
    std::fs::create_dir_all(mark.parent().unwrap_or(tree))?;
    std::fs::write(&mark, json!({ "id": pin.id, "rules": pin.rules }).to_string() + "\n")?;
    place(&stage.join(last), &tree.join(last))
}

/// Packs `kind`'s finished data in `assets` into `out`: `ground/<name>/<id>/` as the server holds it, `<name>.json` (the
/// pin, for `data/ground/`) and `upload_<name>.tsv` (each file's path, content type and cache header). Refuses data that
/// this version's code would build again. `on`: the manifest of the package it follows, whose parts it keeps
/// (`write_package`).
pub fn pack(kind: Kind, assets: &Path, data: &Path, out: &Path, on: Option<&Path>, pr: &dyn Progress) -> Result<Value> {
    let (tree, airbases) = (assets.join(kind.tree()), data.join("airbases"));
    let theatre = assets.join(Kind::Israel.tree());
    let zips = sim_terrain::built_sheets(&theatre);
    let rules = kind.rules(&airbases, &zips);
    ensure!(marked(kind, assets).is_none(), "{}: came from a package itself", tree.display());
    if kind.photo() {
        ensure!(imagery_tiles::finished(&tree), "{}: not finished: run iaf-imagery tiles", tree.display());
        let (all, want) = (imagery_tiles::zips(&tree), crate::mapi2015_fetch::BASES.len());
        let want = match kind {
            Kind::SurveyBases => want,
            Kind::Survey => SHEETS - want,
            _ => 0,
        };
        ensure!(all.len() == want, "made from {} of the {want} Survey sheets", all.len());
    } else if kind == Kind::ScenerySources {
        ensure!(scenery::cut::finished(&tree), "{}: not finished: run iaf-scenery cut", tree.display());
    } else if kind != Kind::Iran {
        ensure!(zips.len() == SHEETS, "the ground was built from {} of the {SHEETS} Survey sheets", zips.len());
        let ground = Kind::Israel.rules(&airbases, &zips);
        ensure!(
            sim_terrain::made_by(&theatre, &ground, &airbases),
            "the ground is not this version's: run iaf-sim terrain"
        );
    }
    match kind {
        Kind::Iran => ensure!(
            sim_terrain::iran::built(&tree) && sim_terrain::iran::places_whole(&tree),
            "the Epic Fury map is not this version's, or its names lack an extract: run iaf-sim terrain-iran"
        ),
        Kind::Scenery => ensure!(
            sim_scenery::current(data, assets) && sim_scenery::missing(assets).is_empty(),
            "the scenery is not this version's, or lacks a source: run iaf-sim scenery"
        ),
        _ => {}
    }
    write_package(kind, &tree, rules, out, on, pr)
}

/// `pack` without its checks of the data. A part of the package `on` stays as it is on the server, listed with those
/// of its files that are still the same (the others in it are never read); only the new files go into new parts. So a
/// change of a few files is a small upload, and a small download for who has the package before.
fn write_package(
    kind: Kind,
    tree: &Path,
    rules: Value,
    out: &Path,
    on: Option<&Path>,
    pr: &dyn Progress,
) -> Result<Value> {
    let no = &AtomicBool::new(false);
    let root = out.join("ground").join(kind.name());
    let new = root.join("new");
    remove(&new)?;
    std::fs::create_dir_all(&new)?;
    std::fs::write(new.join("LICENCE.txt"), kind.licence())?;
    let mut paths = BTreeMap::from([(kind.licence_file(), new.join("LICENCE.txt"))]);
    for top in kind.tops() {
        let p = tree.join(&top);
        let found = if p.is_dir() { crate::walk_files(&p)? } else { vec![p] };
        for f in found.into_iter().filter(|f| f.is_file()) {
            let rel = f.strip_prefix(tree)?.to_string_lossy().replace('\\', "/");
            if !rel.split('/').any(|c| c.starts_with('.')) {
                paths.insert(rel, f);
            }
        }
    }
    // The Epic Fury map's tree is the package's alone: a new kind of file in it has to be named in `tops`.
    if kind == Kind::Iran {
        for f in crate::walk_files(tree)? {
            let rel = f.strip_prefix(tree)?.to_string_lossy().replace('\\', "/");
            ensure!(
                paths.contains_key(&rel) || rel.starts_with('.') || rel.contains("/."),
                "{rel}: not in the package"
            );
        }
    }
    ensure!(paths.contains_key(kind.last()), "{}: not finished (no {})", tree.display(), kind.last());
    let mut kept = Vec::new();
    for p in on.map(|m| parts_of(&std::fs::read(m)?)).transpose()?.unwrap_or_default() {
        let same = par_map(&p.files, no, |e| {
            Ok(match paths.get(&e.path) {
                Some(f) => std::fs::metadata(f)?.len() == e.bytes && sha256_file(f)? == e.sha256,
                None => false,
            })
        })?;
        let files: Vec<&Entry> = p.files.iter().zip(same).filter(|(_, s)| *s).map(|(e, _)| e).collect();
        if files.is_empty() {
            continue;
        }
        files.iter().for_each(|e| {
            paths.remove(&e.path);
        });
        let list: Vec<Value> = files.iter().map(|e| json!([e.path, e.bytes, e.sha256])).collect();
        let part = json!({ "file": p.file, "bytes": p.bytes, "sha256": p.sha256, "files": list });
        kept.push((part, p.bytes, files.iter().map(|e| e.bytes).sum::<u64>()));
    }
    ensure!(!paths.is_empty(), "{}: nothing new to publish", kind.name());
    // Whole files up to PART_BYTES a part, in path order, the tree's own few files last: a new `meta.json` changes the last
    // part alone.
    let mut paths: Vec<(String, PathBuf)> = paths.into_iter().collect();
    paths.sort_by_key(|p| !p.0.contains('/'));
    let mut groups: Vec<Vec<(String, PathBuf)>> = vec![Vec::new()];
    let mut size = 0;
    for (rel, f) in paths {
        if size >= PART_BYTES {
            groups.push(Vec::new());
            size = 0;
        }
        size += std::fs::metadata(&f)?.len();
        groups.last_mut().expect("a group").push((rel, f));
    }
    log!(pr, "{}: {} parts to write", kind.name(), groups.len());
    let numbered: Vec<(usize, Vec<(String, PathBuf)>)> = groups.into_iter().enumerate().collect();
    let parts = par_map(&numbered, no, |(k, files)| {
        use zip::{CompressionMethod, write::SimpleFileOptions};
        let path = new.join(format!("{k}.tmp"));
        let mut z = zip::ZipWriter::new(std::io::BufWriter::new(std::fs::File::create(&path)?));
        let (mut list, mut bytes) = (Vec::new(), 0);
        for (rel, f) in files {
            let b = std::fs::read(f)?;
            // The photos are JPEG (zstd took 0.2 % off them), the cuts gzip.
            let method = if rel.ends_with(".jpg") || rel.ends_with(".gz") {
                CompressionMethod::Stored
            } else {
                CompressionMethod::Deflated
            };
            z.start_file(rel, SimpleFileOptions::default().compression_method(method))?;
            z.write_all(&b)?;
            list.push(json!([rel, b.len(), format!("{:x}", Sha256::digest(&b))]));
            bytes += b.len() as u64;
        }
        z.finish()?.into_inner().map_err(|e| e.into_error())?.sync_all()?;
        let (len, sum) = (std::fs::metadata(&path)?.len(), sha256_file(&path)?);
        let name = format!("{}.zip", &sum[..16]);
        place(&path, &root.join("parts").join(&name))?;
        Ok((json!({ "file": name, "bytes": len, "sha256": sum, "files": list }), len, bytes))
    })?;
    let names: Vec<String> = parts.iter().filter_map(|p| p.0["file"].as_str().map(String::from)).collect();
    let parts: Vec<(Value, u64, u64)> = kept.into_iter().chain(parts).collect();
    let (bytes, unpacked) = parts.iter().fold((0, 0), |a, p| (a.0 + p.1, a.1 + p.2));
    let manifest = json!({ "format": FORMAT, "name": kind.name(), "bytes": bytes, "unpacked": unpacked,
        "licence": "LICENCE.txt", "attribution": attribution(kind),
        "parts": parts.into_iter().map(|p| p.0).collect::<Vec<_>>() });
    let text = manifest.to_string() + "\n";
    std::fs::write(new.join("manifest.json"), &text)?;
    let sum = format!("{:x}", Sha256::digest(text.as_bytes()));
    let id = &sum[..16];
    remove(&root.join(id))?;
    std::fs::rename(&new, root.join(id))?;
    let pin = json!({ "id": id, "manifest_sha256": sum, "manifest_bytes": text.len(), "bytes": bytes,
        "unpacked": unpacked, "rules": rules });
    std::fs::write(out.join(format!("{}.json", kind.name())), serde_json::to_string_pretty(&pin)? + "\n")?;
    let mut list = String::from(UPLOAD_HEAD);
    let types = [("LICENCE.txt", "text/plain; charset=utf-8"), ("manifest.json", "application/json")];
    let zips = names.iter().map(|n| (n.as_str(), "application/zip"));
    for (n, t) in zips.chain(types) {
        let folder = if n.ends_with(".zip") { "parts" } else { id };
        let len = std::fs::metadata(root.join(folder).join(n))?.len();
        let path = format!("ground/{}/{folder}/{n}", kind.name());
        list += &upload_line(&path, t, len);
    }
    std::fs::write(out.join(format!("upload_{}.tsv", kind.name())), list)?;
    log!(
        pr,
        "{}: {} files, {} MB, {} new parts -> {id}",
        kind.name(),
        manifest["parts"]
            .as_array()
            .map_or(0, |p| p.iter().map(|p| p["files"].as_array().map_or(0, Vec::len)).sum::<usize>()),
        bytes / 1_000_000,
        names.len()
    );
    Ok(pin)
}

const UPLOAD_HEAD: &str = "path\tcontent-type\tcache-control\tbytes\n";

/// A file's line in an upload list: no path ever changes its content.
fn upload_line(path: &str, kind: &str, bytes: u64) -> String {
    format!("{path}\t{kind}\tpublic, max-age=31536000, immutable\t{bytes}\n")
}

/// Where our copy of the source `d` is on the server: by its pin, so a new pin is another file.
fn copy_path(d: &Download) -> String {
    format!("sources/{}/{}", &d.sha256[..16], d.file)
}

/// Downloads the sources `list` (each with its folder) from our copies of them (docs/imagery-package.md), those that are
/// not there yet; each is checked against its pin and marked as its own server's file would be. True when all of them
/// are there. A server that fails is no error: the caller's own download then takes what is missing, from the sources'
/// own servers, and goes on from the parts.
pub fn copies(list: &[(Download, &Path)], pr: &dyn Progress, cancel: &AtomicBool) -> Result<bool> {
    base().map_or(Ok(false), |b| copies_from(&b, list, pr, cancel))
}

/// `copies` from the server `base`.
pub fn copies_from(base: &str, list: &[(Download, &Path)], pr: &dyn Progress, cancel: &AtomicBool) -> Result<bool> {
    let mut todo: Vec<_> = list.iter().filter(|(d, dir)| !file_done(dir, d)).copied().collect();
    if todo.is_empty() {
        return Ok(true);
    }
    for (d, _) in &mut todo {
        // ponytail: leaks one address a file, as `get` does.
        d.url = Box::leak(format!("{base}{}", copy_path(d)).into_boxed_str());
    }
    // The smallest first, alone: a server that is away is met once, not by every file.
    todo.sort_by_key(|(d, _)| d.bytes);
    let got = fetch_into(&todo[..1], None, pr, cancel).and_then(|_| fetch_into(&todo, None, pr, cancel));
    let Err(e) = got else { return Ok(true) };
    log!(pr, "our copies of the sources: {}", server_fault(e, cancel)?);
    Ok(false)
}

/// Our copies of the scenery's sources and of the ground textures' zips, from the files in `assets/source`, as the
/// server holds them, into `out`, with `upload_sources.tsv`. Files that are missing or other than their pins are an
/// error.
pub fn pack_copies(assets: &Path, out: &Path, pr: &dyn Progress) -> Result<()> {
    use crate::thirdparty::{AMBIENTCG, AMBIENTCG_SOURCE, LISTS, ROADS, SCENERY, SCENERY_THEATRE, zips};
    let (scenery, roads) = (assets.join("source/scenery"), assets.join("source/roads"));
    let own = SCENERY.iter().chain(SCENERY_THEATRE).map(|d| (d, &scenery));
    let (textures, from) = (zips(LISTS.iter().flat_map(|l| l.1), AMBIENTCG), assets.join(AMBIENTCG_SOURCE));
    let textures = textures.iter().map(|d| (d, &from));
    let mut list = String::from(UPLOAD_HEAD);
    for (d, from) in own.chain(ROADS.iter().map(|d| (d, &roads))).chain(textures) {
        // Copied as a download is: checked against the pin.
        let from = std::path::absolute(from.join(d.file))?.to_string_lossy().replace('\\', "/");
        let url = Box::leak(format!("file:///{}", from.trim_start_matches('/')).into_boxed_str());
        let to = out.join(copy_path(d));
        let dir = to.parent().unwrap_or(out);
        fetch_into(&[(Download { url, ..*d }, dir)], None, pr, &AtomicBool::new(false))?;
        remove(&dir.join(format!("{}.ok", d.file)))?;
        list += &upload_line(&copy_path(d), "application/octet-stream", std::fs::metadata(&to)?.len());
    }
    let text = format!("{}{CDLA}", include_str!("../data/ground/LICENCE_sources.txt"));
    std::fs::write(out.join("sources/LICENCE.txt"), &text)?;
    // Read by people alone, and the one file that a new source changes.
    list += &format!("sources/LICENCE.txt\ttext/plain; charset=utf-8\tpublic, max-age=3600\t{}\n", text.len());
    Ok(std::fs::write(out.join("upload_sources.tsv"), list)?)
}

/// The credit lines of `kind`'s sources (the licence file has the terms).
fn attribution(kind: Kind) -> Vec<&'static str> {
    use crate::sim_terrain::{ATTRIBUTION, DEM_LIABILITY};
    // The licence of the Copernicus WorldDEM™-90 (GLO-90), Article 6 (b) and (c).
    const DEM90: &str = "produced using Copernicus WorldDEM™-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved";
    const DEM90_LIABILITY: &str = "The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM™-90";
    const OSM: &str = "© OpenStreetMap contributors (openstreetmap.org/copyright), ODbL 1.0";
    const GHS: &str = "GHS-BUILT-H R2023A, European Commission, Joint Research Centre (JRC)";
    const CANOPY: &str = "Global Canopy Height 2020, Lang et al., ETH Zürich (EcoVision Lab), CC BY 4.0";
    const MS: &str = "Microsoft Global ML Building Footprints, release 2026-02-03 (CDLA-Permissive-2.0), github.com/microsoft/GlobalMLBuildingFootprints";
    let [dem, sentinel, survey] = ATTRIBUTION;
    match kind {
        Kind::Israel => vec![dem, DEM_LIABILITY, sentinel, survey, OSM],
        Kind::Iran => vec![dem, DEM_LIABILITY, DEM90, DEM90_LIABILITY, sentinel, OSM, MS],
        Kind::Scenery => vec![OSM, MS, GHS, CANOPY, survey, sentinel],
        Kind::SurveyBases | Kind::Survey => vec![survey],
        Kind::Sentinel2 => vec![sentinel],
        Kind::ScenerySources => vec![OSM, MS, GHS, CANOPY],
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::thirdparty::fetch_zips;
    use std::io::{BufRead, BufReader};
    use std::net::TcpListener;
    use std::sync::Arc;

    struct Quiet;
    impl Progress for Quiet {
        fn log(&self, _: &str) {}
    }

    /// What the server does with a request: (path, its number for that path from 0) → how.
    #[derive(Clone, Copy, PartialEq)]
    enum Answer {
        Good,
        /// An error (503) in place of the file.
        Refused,
        /// Half of what was asked, then nothing on an open connection.
        Stalled,
        /// The connection cut after half of what was asked.
        Cut,
        /// Other bytes, as many.
        Bad,
        Html,
    }

    /// A file server over `root` with range answers; returns its address and the requests it had: (path, first byte).
    type Hits = Arc<Mutex<Vec<(String, u64)>>>;
    fn serve(root: PathBuf, how: impl Fn(&str, usize) -> Answer + Send + 'static) -> (String, Hits) {
        let l = TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}", l.local_addr().unwrap());
        let hits: Hits = Arc::default();
        let seen = hits.clone();
        std::thread::spawn(move || {
            for s in l.incoming().map_while(Result::ok) {
                let (mut path, mut from) = (String::new(), 0u64);
                for line in BufReader::new(&s).lines().map_while(Result::ok).take_while(|l| !l.is_empty()) {
                    let lower = line.to_lowercase();
                    if let Some(p) = line.strip_prefix("GET ") {
                        path = p.split(' ').next().unwrap().trim_start_matches('/').into();
                    } else if let Some(r) = lower.strip_prefix("range: bytes=") {
                        from = r.trim_end_matches('-').parse().unwrap();
                    }
                }
                let n = seen.lock().unwrap().iter().filter(|h| h.0 == path).count();
                seen.lock().unwrap().push((path.clone(), from));
                let mut s = &s;
                let answer = how(&path, n);
                if answer == Answer::Html {
                    let b = "<!DOCTYPE html><html><body>Back soon</body></html>";
                    let _ = write!(s, "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{b}", b.len());
                    continue;
                }
                if answer == Answer::Refused {
                    let _ = write!(s, "HTTP/1.1 503 Busy\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                    continue;
                }
                let mut b = std::fs::read(root.join(&path)).unwrap();
                if answer == Answer::Bad {
                    b.iter_mut().for_each(|x| *x ^= 0x55);
                }
                let (all, body) = (b.len(), &b[from as usize..]);
                let head = if from > 0 {
                    format!("206 Partial Content\r\nContent-Range: bytes {from}-{}/{all}", all - 1)
                } else {
                    "200 OK".into()
                };
                let _ = write!(s, "HTTP/1.1 {head}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n", body.len());
                let half = matches!(answer, Answer::Cut | Answer::Stalled);
                let _ = s.write_all(if half { &body[..body.len() / 2] } else { body });
                if answer == Answer::Stalled {
                    std::thread::sleep(std::time::Duration::from_secs(5));
                }
            }
        });
        (url, hits)
    }

    /// A small packed ground: the folder, the finished tree it was made from, its pin (no server yet).
    struct Fixture {
        dir: PathBuf,
        pin: Pin,
    }

    impl Drop for Fixture {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.dir);
        }
    }

    fn fixture(name: &str) -> Fixture {
        let dir = std::env::temp_dir().join(format!("iaf-ground-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let src = dir.join("src");
        for (p, n) in [("L1/c_0_0.jpg", 70_000), ("L1/c_0_1.jpg", 50_000), ("L6/h_0_0.png", 9_000)] {
            std::fs::create_dir_all(src.join(p).parent().unwrap()).unwrap();
            let noise: Vec<u8> = (0..n as u32).map(|k| (k.wrapping_mul(2_654_435_761) >> 13) as u8).collect();
            std::fs::write(src.join(p), noise).unwrap();
        }
        std::fs::write(src.join("grade.txt"), "graded").unwrap();
        std::fs::write(src.join("meta.json"), r#"{"built_from":{}}"#).unwrap();
        // Another step's file: not packed.
        std::fs::write(src.join("airbases.json"), "[]").unwrap();
        let pin = write_package(Kind::Israel, &src, json!({}), &dir.join("www"), None, &Quiet).unwrap();
        let pin = Pin::parse(Kind::Israel, &pin.to_string(), "http://127.0.0.1:9").unwrap();
        Fixture { dir, pin }
    }

    impl Fixture {
        fn assets(&self) -> PathBuf {
            self.dir.join("assets")
        }
        fn tree(&self) -> PathBuf {
            self.assets().join(Kind::Israel.tree())
        }
        fn part(&self) -> String {
            let parts = std::fs::read_dir(self.dir.join("www/ground/israel/parts")).unwrap();
            let names: Vec<String> = parts.map(|e| e.unwrap().file_name().to_string_lossy().into()).collect();
            assert_eq!(names.len(), 1);
            format!("ground/israel/parts/{}", names[0])
        }
        fn served(&self, how: impl Fn(&str, usize) -> Answer + Send + 'static) -> (Pin, Hits) {
            let (url, hits) = serve(self.dir.join("www"), how);
            (Pin { base: format!("{url}/"), ..self.pin.clone() }, hits)
        }
        fn run(&self, pin: &Pin) -> Result<Got> {
            fetch(pin, &self.assets(), &Quiet, &AtomicBool::new(false))
        }
        fn whole(&self) {
            for f in ["L1/c_0_0.jpg", "L1/c_0_1.jpg", "L6/h_0_0.png", "grade.txt", "meta.json"] {
                let (a, b) = (self.tree().join(f), self.dir.join("src").join(f));
                assert!(std::fs::read(a).unwrap() == std::fs::read(b).unwrap(), "{f}");
            }
            assert!(self.pin.here(&self.assets()) && self.tree().join("LICENCE_israel.txt").is_file());
            assert!(!self.tree().join(".package_israel").exists(), "nothing left behind");
        }
    }

    /// A download into an empty folder, over the other steps' files; again: no part is asked for.
    #[test]
    fn a_package_arrives_whole_and_once() {
        let f = fixture("normal");
        let (pin, hits) = f.served(|_, _| Answer::Good);
        std::fs::create_dir_all(f.tree().join(".work")).unwrap();
        std::fs::create_dir_all(f.tree().join("L1")).unwrap();
        std::fs::write(f.tree().join("L1/c_9_9.jpg"), "an older build's node").unwrap();
        std::fs::write(f.tree().join("airbases.json"), "mine").unwrap();
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        assert!(!f.tree().join("L1/c_9_9.jpg").exists() && !f.tree().join(".work").exists());
        assert_eq!(std::fs::read_to_string(f.tree().join("airbases.json")).unwrap(), "mine");
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        assert_eq!(hits.lock().unwrap().iter().filter(|h| h.0 == f.part()).count(), 1, "the part once");
        // A damaged file is mended.
        std::fs::write(f.tree().join("L1/c_0_0.jpg"), "damaged").unwrap();
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
    }

    /// A package that follows another keeps its part for the files that stayed: only the new file's part is written and
    /// listed for upload; who has the package before downloads that part alone, a new player both, each whole.
    #[test]
    fn a_new_package_keeps_the_old_ones_parts() {
        let mut f = fixture("next");
        let old = f.part();
        let (pin, _) = f.served(|_, _| Answer::Good);
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        std::fs::write(f.dir.join("src/L6/h_0_0.png"), "new heights").unwrap();
        let (www, src) = (f.dir.join("www"), f.dir.join("src"));
        let was = www.join("ground/israel").join(&f.pin.id).join("manifest.json");
        let next = write_package(Kind::Israel, &src, json!({}), &www, Some(&was), &Quiet).unwrap();
        f.pin = Pin::parse(Kind::Israel, &next.to_string(), "http://127.0.0.1:9").unwrap();
        let list = std::fs::read_to_string(www.join("upload_israel.tsv")).unwrap();
        assert!(!list.contains(&old) && list.matches(".zip").count() == 1, "{list}");
        for (tree_there, first) in [(true, 0), (false, 1)] {
            if !tree_there {
                std::fs::remove_dir_all(f.tree()).unwrap();
            }
            let (pin, hits) = f.served(|_, _| Answer::Good);
            assert_eq!(f.run(&pin).unwrap(), Got::Ready);
            f.whole();
            let hits = hits.lock().unwrap();
            assert_eq!(hits.iter().filter(|h| h.0 == old).count(), first, "the old part");
            assert_eq!(hits.iter().filter(|h| h.0.ends_with(".zip")).count(), first + 1);
        }
        assert!(write_package(Kind::Israel, &src, json!({}), &www, Some(&www.join("none")), &Quiet).is_err());
    }

    /// A part and a manifest marked as checked whose bytes a power cut emptied: both are fetched again.
    #[test]
    fn a_part_emptied_by_a_power_cut_is_fetched_again() {
        let f = fixture("emptied");
        let (pin, hits) = f.served(|_, _| Answer::Good);
        let dir = f.tree().join(".package_israel").join(&pin.id);
        std::fs::create_dir_all(&dir).unwrap();
        let v: Value = serde_json::from_slice(
            &std::fs::read(f.dir.join("www/ground/israel").join(&pin.id).join("manifest.json")).unwrap(),
        )
        .unwrap();
        let p = &v["parts"][0];
        for (name, bytes, sum) in [
            ("manifest.json", pin.manifest_bytes, pin.manifest_sha256.as_str()),
            (p["file"].as_str().unwrap(), p["bytes"].as_u64().unwrap(), p["sha256"].as_str().unwrap()),
        ] {
            std::fs::write(dir.join(name), vec![0; bytes as usize]).unwrap();
            std::fs::write(dir.join(format!("{name}.ok")), sum).unwrap();
        }
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        assert_eq!(hits.lock().unwrap().iter().filter(|h| h.0 == f.part()).count(), 1);
    }

    /// The sources from our copies: marked as their own server's files are; one that is not there leaves the others, and
    /// the caller to fetch it.
    #[test]
    fn our_copies_stand_in_for_the_sources() {
        let dir = std::env::temp_dir().join(format!("iaf-copies-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let leak = |s: String| -> &'static str { Box::leak(s.into_boxed_str()) };
        let of = |file: &'static str, text: &str| {
            let sha256 = leak(format!("{:x}", Sha256::digest(text)));
            let d = Download { file, url: "http://127.0.0.1:9/x", sha256, bytes: text.len() as u64 };
            let to = dir.join("www").join(copy_path(&d));
            std::fs::create_dir_all(to.parent().unwrap()).unwrap();
            std::fs::write(to, text).unwrap();
            d
        };
        let (small, large) = (of("a.osm.pbf", "roads"), of("b.zip", "many heights"));
        let (one, two) = (dir.join("scenery"), dir.join("roads"));
        let list = [(large, one.as_path()), (small, two.as_path())];
        let base =
            format!("file:///{}/", dir.join("www").display().to_string().replace('\\', "/").trim_start_matches('/'));
        let no = AtomicBool::new(false);
        let gone = dir.join("www").join(copy_path(&large));
        std::fs::rename(&gone, dir.join("away")).unwrap();
        assert!(!copies_from(&base, &list, &Quiet, &no).unwrap(), "one is missing");
        assert!(file_done(&two, &small) && !file_done(&one, &large));
        std::fs::rename(dir.join("away"), &gone).unwrap();
        assert!(copies_from(&base, &list, &Quiet, &no).unwrap() && file_done(&one, &large));
        std::fs::remove_dir_all(dir.join("www")).unwrap();
        assert!(copies_from(&base, &list, &Quiet, &no).unwrap(), "all there: nobody is asked");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// The lines a download logs.
    #[derive(Default)]
    struct Lines(Mutex<Vec<String>>);
    impl Progress for Lines {
        fn log(&self, line: &str) {
            self.0.lock().unwrap().push(line.into());
        }
    }

    /// The textures' zips from a server that cuts, stalls and refuses: each try goes on from what the last one brought,
    /// a refused file waits for the others, one that never comes leaves them, and the next run asks for it alone. The
    /// bytes and the retries are in the lines telemetry reads.
    #[test]
    fn a_bad_line_brings_every_zip() {
        let d = std::env::temp_dir().join(format!("iaf-thirdparty-line-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(d.join("www")).unwrap();
        let (names, size) = (["cut.zip", "stalled.zip", "refused.zip", "good.zip"], 3_000_000usize);
        let data = |k: usize| -> Vec<u8> {
            (0..size as u32).map(|i| (i.wrapping_mul(2_654_435_761).wrapping_add(k as u32) >> 13) as u8).collect()
        };
        let of = |url: &str| -> Vec<Download> {
            let all = names.iter().enumerate().map(|(k, file)| {
                std::fs::write(d.join("www").join(file), data(k)).unwrap();
                let sha256 = Box::leak(format!("{:x}", Sha256::digest(data(k))).into_boxed_str());
                Download { file, url: Box::leak(format!("{url}/{file}").into_boxed_str()), sha256, bytes: size as u64 }
            });
            all.collect()
        };
        // Cut nine times in a row (more than a file has tries), stalled once, refused twice.
        let (url, hits) = serve(d.join("www"), |p, n| match (p, n) {
            ("cut.zip", 0..9) => Answer::Cut,
            ("stalled.zip", 0) => Answer::Stalled,
            ("refused.zip", 0..2) => Answer::Refused,
            _ => Answer::Good,
        });
        let (list, out, no, lines) = (of(&url), d.join("a"), AtomicBool::new(false), Lines::default());
        assert_eq!(fetch_zips(&list, &out, &lines, &no).unwrap(), 4);
        assert!(names.iter().enumerate().all(|(k, f)| std::fs::read(out.join(f)).unwrap() == data(k)));
        let asked: Vec<(String, u64)> = hits.lock().unwrap().clone();
        let from = |f: &str| asked.iter().filter(|h| h.0 == f).map(|h| h.1).collect::<Vec<_>>();
        let cut = from("cut.zip");
        assert!(cut.len() == 10 && cut.windows(2).all(|w| w[0] < w[1]), "each try goes on: {cut:?}");
        assert_eq!(from("stalled.zip"), [0, size as u64 / 2]);
        assert_eq!(from("refused.zip"), [0, 0, 0]);
        let at = |f: &str, n: usize| asked.iter().enumerate().filter(|(_, h)| h.0 == f).nth(n).unwrap().0;
        assert!(at("refused.zip", 0) < at("good.zip", 0) && at("good.zip", 0) < at("refused.zip", 1), "{asked:?}");
        let said = lines.0.into_inner().unwrap();
        assert_eq!(said.iter().filter(|l| l.contains("MB to download")).count(), 1, "{said:?}");
        assert!(said.contains(&"12 MB to download (0 MB kept from before)".to_string()), "{said:?}");
        assert_eq!(said.iter().filter(|l| l.contains("retrying")).count(), 9 + 1 + 2, "{said:?}");

        // One file refused every time: the others are there, the bytes are said, and the next run asks for it alone.
        let (url, hits) = serve(d.join("www"), |p, _| if p == "refused.zip" { Answer::Refused } else { Answer::Good });
        let (list, out, lines) = (of(&url), d.join("b"), Lines::default());
        let e = format!("{:#}", fetch_zips(&list, &out, &lines, &no).unwrap_err());
        assert!(e.contains("refused.zip: download failed (the server answered with an error"), "{e}");
        assert!(list.iter().all(|x| file_done(&out, x) == (x.file != "refused.zip")));
        assert!(lines.0.into_inner().unwrap().iter().any(|l| l.starts_with("downloaded 9 of 12 MB")));
        // The pauses start again after a round that brought something: the first, then three.
        assert_eq!(hits.lock().unwrap().iter().filter(|h| h.0 == "refused.zip").count(), 1 + 3);
        let (url, hits) = serve(d.join("www"), |_, _| Answer::Good);
        assert_eq!(fetch_zips(&of(&url), &out, &Lines::default(), &no).unwrap(), 1);
        assert_eq!(hits.lock().unwrap().iter().map(|h| h.0.as_str()).collect::<Vec<_>>(), ["refused.zip"]);
        // Three files in a row bring nothing: the rest waits for the next round, and goes first there.
        let (url, hits) = serve(d.join("www"), |p, _| if p == "good.zip" { Answer::Good } else { Answer::Refused });
        let (list, out) = (of(&url), d.join("c"));
        assert!(fetch_zips(&list, &out, &Lines::default(), &no).is_err());
        assert!(list.iter().all(|x| file_done(&out, x) == (x.file == "good.zip")));
        let asked: Vec<String> = hits.lock().unwrap().iter().map(|h| h.0.clone()).collect();
        // The first round, the second that brings the good one, then the three pauses again.
        assert!(asked.len() == 3 + 4 + 3 * 3 && asked[3] == "good.zip", "{asked:?}");
        // A run stopped in the middle kept its part: counted as there, and gone on from.
        std::fs::remove_dir_all(&out).unwrap();
        std::fs::create_dir_all(&out).unwrap();
        std::fs::write(out.join("cut.zip.part"), &data(0)[..2_000_000]).unwrap();
        let (url, hits) = serve(d.join("www"), |_, _| Answer::Good);
        let lines = Lines::default();
        fetch_zips(&of(&url), &out, &lines, &no).unwrap();
        assert_eq!(lines.0.into_inner().unwrap()[0], "10 MB to download (2 MB kept from before)");
        assert_eq!(hits.lock().unwrap()[0], ("cut.zip".to_string(), 2_000_000));
        std::fs::remove_dir_all(&d).unwrap();
    }

    /// The disk's free space is known on every system: the checks before a download rest on it.
    #[test]
    fn the_free_space_is_known() {
        assert!(crate::imagery_run::free_bytes(&std::env::temp_dir()).is_some_and(|b| b > 0));
    }

    /// A connection cut in the middle: the part is asked for again. A run stopped in the middle of a part: the next one
    /// asks for the rest only.
    #[test]
    fn a_cut_download_resumes() {
        let f = fixture("cut");
        let part = f.part();
        let (pin, _) = f.served(move |p, n| if p == part && n == 0 { Answer::Cut } else { Answer::Good });
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        std::fs::remove_dir_all(f.tree()).unwrap();
        let (pin, hits) = f.served(|_, _| Answer::Good);
        let (dir, whole) = (f.tree().join(".package_israel").join(&pin.id), f.dir.join("www").join(f.part()));
        std::fs::create_dir_all(&dir).unwrap();
        let name = whole.file_name().unwrap().to_string_lossy();
        let half = std::fs::read(&whole).unwrap();
        std::fs::write(dir.join(format!("{name}.part")), &half[..half.len() / 2]).unwrap();
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        let hits = hits.lock().unwrap();
        let from: Vec<u64> = hits.iter().filter(|h| h.0 == f.part()).map(|h| h.1).collect();
        assert_eq!(from, [half.len() as u64 / 2], "from where it stopped");
    }

    /// A bad part once is fetched again; bad every time, or a web page in its place, the package is unavailable and the
    /// ground there before stays.
    #[test]
    fn bad_answers_are_never_data() {
        let f = fixture("bad");
        let part = f.part();
        std::fs::create_dir_all(f.tree()).unwrap();
        std::fs::write(f.tree().join("meta.json"), "the old one").unwrap();
        for answer in [Answer::Bad, Answer::Html] {
            let part = part.clone();
            let (pin, _) = f.served(move |p, _| if p == part { answer } else { Answer::Good });
            assert!(matches!(f.run(&pin).unwrap(), Got::Unavailable(_)));
            assert_eq!(std::fs::read_to_string(f.tree().join("meta.json")).unwrap(), "the old one");
        }
        let (pin, _) = f.served(|_, _| Answer::Html);
        let Got::Unavailable(why) = f.run(&pin).unwrap() else { panic!("a web page for a manifest") };
        assert!(why.contains("unavailable"), "{why}");
        let (pin, _) = f.served(move |p, n| if p == part && n == 0 { Answer::Bad } else { Answer::Good });
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
    }

    #[test]
    fn a_server_that_is_down_is_unavailable() {
        let f = fixture("down");
        assert!(matches!(f.run(&f.pin).unwrap(), Got::Unavailable(_)), "nothing answers on the port");
        assert!(!f.tree().join("meta.json").exists());
    }

    #[test]
    fn a_full_disk_is_said_before_the_download() {
        let f = fixture("disk");
        let (pin, hits) = f.served(|_, _| Answer::Good);
        std::fs::create_dir_all(f.tree()).unwrap();
        let e = fetch_in(&pin, &f.tree(), Some(1_000_000), &Quiet, &AtomicBool::new(false)).unwrap_err();
        assert!(format!("{e:#}").starts_with("disk full: 0.0 GB free"), "{e:#}");
        assert!(!hits.lock().unwrap().iter().any(|h| h.0 == f.part()), "no part asked for");
    }

    /// Stopped while unpacking (some files staged, one cut short, the part still there or gone) and while moving in
    /// (the last file out): never finished, and the next run goes on.
    #[test]
    fn a_stopped_run_is_not_finished_and_goes_on() {
        let f = fixture("kill");
        let src = f.dir.join("src");
        let (pin, hits) = f.served(|_, _| Answer::Good);
        let stage = f.tree().join(".package_israel").join(&pin.id).join("files");
        std::fs::create_dir_all(stage.join("L1")).unwrap();
        std::fs::copy(src.join("L1/c_0_0.jpg"), stage.join("L1/c_0_0.jpg")).unwrap();
        std::fs::write(stage.join("L1/c_0_1.jpg"), "cut sho").unwrap();
        assert!(!pin.here(&f.assets()));
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        // While moving in: the last file waits in the stage, the mark is there.
        std::fs::create_dir_all(stage.join("L1")).unwrap();
        std::fs::rename(f.tree().join("meta.json"), stage.join("meta.json")).unwrap();
        std::fs::rename(f.tree().join("L1/c_0_1.jpg"), stage.join("L1/c_0_1.jpg")).unwrap();
        assert!(!pin.here(&f.assets()), "no meta.json: not finished");
        let before = hits.lock().unwrap().iter().filter(|h| h.0 == f.part()).count();
        assert_eq!(f.run(&pin).unwrap(), Got::Ready);
        f.whole();
        assert_eq!(hits.lock().unwrap().iter().filter(|h| h.0 == f.part()).count(), before, "no part again");
    }

    #[test]
    fn a_cancel_is_an_error() {
        let f = fixture("cancel");
        let (pin, _) = f.served(|_, _| Answer::Good);
        assert!(fetch(&pin, &f.assets(), &Quiet, &AtomicBool::new(true)).is_err());
        assert!(!f.tree().join("meta.json").exists());
    }

    #[test]
    fn a_manifest_names_no_file_outside_the_tree() {
        for p in ["../x", "/x", "a//b", "C:/x", "a\\b", ".work/x", ""] {
            let m =
                json!({ "format": 1, "parts": [{ "file": "p.zip", "bytes": 1, "sha256": "", "files": [[p, 1, ""]] }] });
            assert!(parts_of(m.to_string().as_bytes()).is_err(), "{p}");
        }
    }

    /// The packages pinned in this version are the ones its code would build: after a change of the ground's rules or
    /// the airbases' layouts, pack and publish again (modern-iaf/docs/ground-package.md), or empty the pin.
    #[test]
    fn the_pinned_packages_are_current() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let old = Kind::ALL.into_iter().filter_map(Pin::of).filter(|p| !p.current(&data));
        let old: Vec<String> =
            old.map(|p| format!("{}: {}", p.kind.name(), p.kind.rules(&data, &p.sheets()))).collect();
        assert!(old.is_empty(), "packages out of date, with their rules now:\n{}", old.join("\n"));
    }

    /// A ready-made scenery stays current by its mark, with its ground's files of any time; not over another ground.
    #[test]
    fn a_ready_made_scenery_is_current_by_its_mark() {
        let assets = std::env::temp_dir().join(format!("iaf-ground-scenery-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&assets);
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let rules = Kind::Scenery.rules(&data.join("airbases"), &["a.zip 1".into()]);
        let theatre = assets.join(Kind::Israel.tree());
        let mark = Kind::Scenery.mark(&assets.join(Kind::Scenery.tree()));
        std::fs::create_dir_all(mark.parent().unwrap()).unwrap();
        let ground = |from: &Value| {
            std::fs::write(theatre.join("meta.json"), json!({ "built_from": from }).to_string()).unwrap();
            std::fs::write(theatre.join("grade.txt"), rules["ground"]["grade"].as_str().unwrap()).unwrap();
        };
        ground(&rules["ground"]["built_from"]);
        std::fs::write(&mark, json!({ "id": "x", "rules": rules }).to_string()).unwrap();
        assert!(!sim_scenery::current(&data, &assets), "not finished");
        std::fs::write(assets.join(Kind::Scenery.tree()).join(Kind::Scenery.last()), "{}").unwrap();
        assert!(sim_scenery::current(&data, &assets));
        let mut other = rules["ground"]["built_from"].clone();
        other["survey_zips"] = json!(["b.zip 1"]);
        ground(&other);
        assert!(!sim_scenery::current(&data, &assets), "another ground");
        std::fs::remove_dir_all(&assets).unwrap();
    }
}
