//! `iaf-sim scenery` (modern-iaf/docs/scenery.md): the original game's scenery and road layer (docs/scenery.md) made
//! for Modern IAF's theatre, in its UTM 36N frame (modern-iaf/docs/terrain.md §2), by the same code with the frame as a
//! parameter (`scenery::Frame::Utm`, `roads::make`):
//! - `converted/terrain/israel/roads/`: the road layer (`main.bin`, `L3/r_<i>_<j>.bin`, the manifest with "frame");
//! - `converted/terrain/israel/scenery/`: one cell per level-1 node of the theatre with a building or tree
//!   (`L1/s_<i>_<j>.bin`), the city lights' stand-ins (`lights/L1`), `manifest.json`, `theatre.json` (the cells under
//!   "israel": drawn whatever the imagery).
//!
//! The sources are the original's downloads, shared in `assets/source/scenery` and `assets/source/roads` (only what
//! is missing is downloaded). Nothing stands on water or a runway (the sim's `terraintype.dat`, `iaf-sim airbases`)
//! or inside an airbase's OpenStreetMap outline; no tree and no Microsoft footprint on OpenStreetMap's roads, railways,
//! runways, taxiways and aprons (`scenery::build_cell`); no house on an ancient site
//! (`scenery::NodeIn::drop_ruins`). Over the Survey of Israel's 2 m nodes the trees come from the
//! 10 m canopy, elsewhere from the 20 m one, as the original's rest of the theatre (docs/scenery.md §1.7).

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::AtomicBool;
use std::time::Duration;

use anyhow::{Context, Result, bail};
use iaf_avionics::scenery::Cell;
use iaf_formats::terrain_types::TerrainTypes;
use image::RgbImage;
use serde_json::json;
use sha2::{Digest, Sha256};

use crate::progress::{Progress, check};
use crate::scenery::cut::{self, Cut};
use crate::scenery::{self, Env, Kinds, NodeIn, Sources};
use crate::sim_terrain::Meta;
use crate::thirdparty::{self, Download, is_heights};
use crate::{log, roads, sim_bases, sim_coast};

/// The version of these rules: part of `made_from`.
pub const VERSION: u32 = 6;
/// The road layer's own: a new rule for the cells leaves the roads as they are.
const ROADS_VERSION: u32 = 5;

/// Layer `what`'s version.
fn version(what: &str) -> u32 {
    if what == "roads" { ROADS_VERSION } else { VERSION }
}

/// The width (m) of the ring around a footprint whose photo pixels (the wall tops, the street beside it) colour the
/// walls (modern-iaf/docs/scenery.md §7).
const RING_M: f64 = 2.0;
/// The theatre, and the scenery's and roads' folders, under `assets/`.
pub const THEATRE: &str = "converted/terrain/israel";
pub const SCENERY_DIR: &str = "converted/terrain/israel/scenery";
pub const ROADS_DIR: &str = "converted/terrain/israel/roads";
/// The towns' names for the mission briefing's map (front-end.md §10), in the theatre's folder.
pub const PLACES_FILE: &str = "converted/terrain/israel/places.json";
/// The OpenStreetMap places kept (`place=*`), most important first.
pub const PLACE_KINDS: [&str; 3] = ["city", "town", "village"];
/// The colour levels a roof takes its colour from, finest first: the 2 m Survey, the 8 m and 32 m Sentinel-2 nodes.
const COLOUR_LEVELS: [u32; 3] = [1, 3, 5];

/// The colour node (level, i, j) a point (terrain units) takes its roof colour from: the finest the theatre has.
fn colour_node(th: &Meta, t: [f64; 2]) -> Option<(u32, u32, u32)> {
    COLOUR_LEVELS.iter().find_map(|&l| {
        let span = th.frame.span(l);
        let k = ((t[0] / span).floor().max(0.0) as u32, (t[1] / span).floor().max(0.0) as u32);
        th.nodes.get(&l).is_some_and(|n| n.contains(&k)).then_some((l, k.0, k.1))
    })
}

/// The box [lon0, lat0, lon1, lat1] of a Microsoft quadkey tile (its name's last part) or an ETH canopy tile
/// (`eth-N30E033`: 3° from its south-west corner); None for any other file (always used).
fn tile_geo(file: &str) -> Option<[f64; 4]> {
    if let Some(n) = file.strip_prefix("eth-").and_then(|n| n.strip_suffix(".tif")) {
        let (lat, lon) = (n[1..3].parse::<f64>().ok()?, n[4..7].parse::<f64>().ok()?);
        return Some([lon, lat, lon + 3.0, lat + 3.0]);
    }
    let qk = file.strip_prefix("ms-")?.strip_suffix(".csv.gz")?.rsplit('-').next()?;
    let (mut x, mut y) = (0u64, 0u64);
    for c in qk.chars() {
        let d = c.to_digit(4)? as u64;
        (x, y) = (x * 2 + (d & 1), y * 2 + (d >> 1));
    }
    let n = (1u64 << qk.len()) as f64;
    let lon = |x: f64| x / n * 360.0 - 180.0;
    let lat = |y: f64| (std::f64::consts::PI * (1.0 - 2.0 * y / n)).sinh().atan().to_degrees();
    Some([lon(x as f64), lat(y as f64 + 1.0), lon(x as f64 + 1.0), lat(y as f64)])
}

/// OpenStreetMap's places (`PLACE_KINDS`) in the box `geo` (lon / lat) of the extracts `pbfs` into `out`, compact
/// JSON: `[{"kind", "en", "he", "x", "y"}]` (UTM 36N metres; `en` = `name:en`, else `name`; `he` = `name:he`, else
/// `name`), a place in two extracts once. Answers how many.
pub fn places(pbfs: &[PathBuf], geo: [f64; 4], out: &Path) -> Result<usize> {
    places_in(pbfs, geo, &sim_bases::utm36n, out, &out.with_extension("geojsonl"))
}

/// The towns' names in `out` from the road extracts `files`, whenever `out` is missing (the step's stamps leave it out)
/// and every extract is there. Optional: a failure is logged and the step goes on.
fn places_from(files: &[(Download, &Path)], geo: [f64; 4], out: &Path, pr: &dyn Progress) {
    if out.is_file() || !files.iter().all(|(d, dir)| thirdparty::file_done(dir, d)) {
        return;
    }
    let pbfs: Vec<PathBuf> = files.iter().map(|(d, dir)| dir.join(d.file)).collect();
    match places(&pbfs, geo, out) {
        Ok(n) => log!(pr, "places: {n} towns and villages"),
        Err(e) => log!(pr, "places: not written ({e:#})"),
    }
}

/// The places of an extract.
pub(crate) fn places_cut() -> Cut {
    let kinds = PLACE_KINDS.map(|k| format!("'{k}'")).join(",");
    let filter = format!("place IN ({kinds})");
    Cut { name: "places", layer: "points", filter, fields: "osm_id,name,place,other_tags" }
}

/// `places` with the position in the frame `to_engine` (lon, lat) -> (x, y) gives: the original's for its scenery step
/// (scenery.rs `build`). `work`: the extract's cut, then the list until it is whole; gone at the end.
pub fn places_in(
    pbfs: &[PathBuf],
    geo: [f64; 4],
    to_engine: &dyn Fn(f64, f64) -> [f64; 2],
    out: &Path,
    work: &Path,
) -> Result<usize> {
    let mut seen = std::collections::HashSet::new();
    let mut list = vec![];
    let of = places_cut();
    for pbf in pbfs {
        let _ = std::fs::remove_file(work);
        let made = pbf.join(format!("{}.gz", of.name));
        let made = if cut::is_cut(pbf) {
            made
        } else {
            scenery::run(scenery::ogr_cut(pbf, of.layer, &of.filter, of.fields, geo, work))?;
            work.to_path_buf()
        };
        for v in scenery::features(&made)? {
            let v = v?;
            let pr = &v["properties"];
            let (Some(name), Some(kind)) = (pr["name"].as_str(), pr["place"].as_str()) else { continue };
            let c = &v["geometry"]["coordinates"];
            let (Some(lon), Some(lat)) = (c[0].as_f64(), c[1].as_f64()) else { continue };
            // A ready-made cut holds a wider box.
            if lon < geo[0] || lon > geo[2] || lat < geo[1] || lat > geo[3] {
                continue;
            }
            if !seen.insert(pr["osm_id"].as_str().unwrap_or(name).to_string()) {
                continue;
            }
            let tags = scenery::other_tags(pr["other_tags"].as_str().unwrap_or(""));
            let [x, y] = to_engine(lon, lat);
            let tag = |k: &str| tags.get(k).map_or(name, String::as_str).to_string();
            list.push(
                json!({"kind": kind, "en": tag("name:en"), "he": tag("name:he"), "x": x.round(), "y": y.round()}),
            );
        }
    }
    // Whole or not at all: a file cut short by a full disk would stay, as only a missing one is made.
    std::fs::write(work, serde_json::to_string(&list)?)?;
    // Copied when a linked folder puts the two on different disks.
    std::fs::rename(work, out).or_else(|_| std::fs::copy(work, out).map(drop))?;
    let _ = std::fs::remove_file(work);
    Ok(list.len())
}

/// The scenery's downloads (the original's `SCENERY` and `SCENERY_THEATRE`) whose tile meets the box `geo`.
pub fn downloads(geo: [f64; 4]) -> Vec<Download> {
    let k = Kinds::BOTH;
    k.downloads()
        .into_iter()
        .chain(k.theatre_downloads())
        .filter(|d| tile_geo(d.file).is_none_or(|b| b[0] < geo[2] && geo[0] < b[2] && b[1] < geo[3] && geo[1] < b[3]))
        .collect()
}

/// The exclusion zones: true where scenery may stand (engine metres): land in `terraintype.dat` (not the sea, a lake
/// or a runway), outside the inland water's own polygons (the grid's 64 m cells reach past a shore) and outside every
/// airbase outline.
pub fn open_at(tt: &TerrainTypes, water: &sim_bases::WaterIndex, outlines: &[Vec<[f64; 2]>], p: [f64; 2]) -> bool {
    let m = tt.at(p[0], p[1]);
    TerrainTypes::is_land(m) && m & 0x10 == 0 && !water.contains(p) && !outlines.iter().any(|o| scenery::contains(o, p))
}

/// How near an inland water body's box (m) a tree has the photo's water test (`photo_water`).
const WATER_NEAR_M: f64 = 1000.0;

/// A photo pixel that shows water: green over red by 20 or more (of 255) and blue at least red. The Dead Sea's pans
/// and the reservoirs are blue-green; vegetation is green over red with blue under it (inferred from the theatre's
/// tiles: the pans 176, 215, 186 and 165, 189, 165; an orchard about 90, 110, 70).
fn photo_water(c: [u8; 3]) -> bool {
    let [r, g, b] = c.map(i32::from);
    b >= r && g - r >= 20
}

/// The roofs' colour images (the theatre's 2 m, 8 m and 32 m colour nodes, L1 / L3 / L5), sorted: each file's name
/// (`L1/c_i_j.jpg`), size and modification time (ns).
fn colour_files(theatre: &Path) -> Vec<(String, u64, u128)> {
    let mut v = Vec::new();
    for l in COLOUR_LEVELS {
        for e in std::fs::read_dir(theatre.join(format!("L{l}"))).into_iter().flatten().flatten() {
            let n = e.file_name().to_string_lossy().to_string();
            if !n.starts_with("c_") {
                continue;
            }
            let m = e.metadata().ok();
            let t =
                m.as_ref().and_then(|m| m.modified().ok()).and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok());
            v.push((format!("L{l}/{n}"), m.map_or(0, |m| m.len()), t.map_or(0, |t| t.as_nanos())));
        }
    }
    v.sort();
    v
}

/// Beside the theatre's `meta.json`: the colour images' checksums (`pictures`), so only a new or changed file is read.
const PICTURES_FILE: &str = "pictures.tsv";

/// The CRC-32 of the colour images by block of the scenery (`scenery::THEATRE_BLOCK`): their names and contents. A
/// file's time only says whether PICTURES_FILE's checksum of it still counts.
fn pictures(theatre: &Path, cancel: &AtomicBool) -> Result<BTreeMap<(u32, u32), u32>> {
    let kept = std::fs::read_to_string(theatre.join(PICTURES_FILE)).unwrap_or_default();
    let known: HashMap<&str, u32> =
        kept.lines().filter_map(|l| l.rsplit_once(' ')).filter_map(|(f, c)| Some((f, c.parse().ok()?))).collect();
    let sums = crate::progress::par_map(&colour_files(theatre), cancel, |(name, size, time)| {
        let key = format!("{name} {size} {time}");
        let sum = match known.get(key.as_str()) {
            Some(c) => *c,
            None => crc32fast::hash(&std::fs::read(theatre.join(name)).with_context(|| name.clone())?),
        };
        Ok((name.clone(), key, sum))
    })?;
    let text: String = sums.iter().map(|(_, key, c)| format!("{key} {c}\n")).collect();
    if text != kept {
        let tmp = theatre.join(PICTURES_FILE).with_extension("tmp");
        std::fs::write(&tmp, text)?;
        std::fs::rename(&tmp, theatre.join(PICTURES_FILE))?;
    }
    let mut blocks: BTreeMap<(u32, u32), crc32fast::Hasher> = BTreeMap::new();
    for (name, _, sum) in &sums {
        let mut p = name.trim_end_matches(".jpg").split(['L', '/', '_']).filter_map(|x| x.parse::<u32>().ok());
        let (Some(l), Some(i), Some(j)) = (p.next(), p.next(), p.next()) else { continue };
        // A block is THEATRE_BLOCK level-1 nodes a side: one level-5 node.
        let k = (i >> (5 - l), j >> (5 - l));
        blocks.entry(k).or_default().update(format!("{name} {sum:08x}\n").as_bytes());
    }
    Ok(blocks.into_iter().map(|(k, h)| (k, h.finalize())).collect())
}

/// What `scenery` made.
#[derive(Debug, Default)]
pub struct Summary {
    pub cells: usize,
    pub buildings: usize,
    pub osm: usize,
    pub trees: usize,
    pub light_cells: usize,
    pub lights: usize,
    pub bytes: u64,
    pub roads: Option<roads::Summary>,
    pub up_to_date: bool,
    /// The optional sources still missing after the downloads (offline, a failed fetch): their areas are left out,
    /// and the next run fetches them and builds again (the manifests' `made_from` names them missing).
    pub missing: Vec<&'static str>,
}

/// What the layers are made from besides their sources: the theatre's frame, the terrain types, the water, the bases.
struct StampInputs<'a> {
    theatre: &'a Path,
    meta: &'a Meta,
    types: &'a [u8],
    water: &'a [u8],
    bases: &'a [sim_bases::Base],
    /// Each base's hash: the outline, the paved ground and the parking spots (the taxi paths) of its layout.
    base_hashes: Vec<(String, u64)>,
}

/// How far (m) from a base's layout its cells and the ground types may change with it: a footprint's reach and margin.
const BASE_REACH_M: f64 = 1000.0;

/// What a layer is made from, in parts (the scenery's in its manifest, "inputs"): `rules` (the version, the release, each
/// source, the frame, the water, the height grading), `surface` (terraintype.dat), `bases` (each one's hash and
/// box) and, for the scenery, `pictures` (the roofs' colour images by block).
struct Parts {
    rules: String,
    surface: String,
    bases: BTreeMap<String, (String, [f64; 4])>,
    pictures: BTreeMap<(u32, u32), u32>,
}

impl Parts {
    /// Layer `what`'s parts from the `files` it reads (a missing file counts as missing: the next run tries it again;
    /// `all`: as if every one were there).
    fn new(
        i: &StampInputs,
        what: &str,
        files: &[(Download, &Path)],
        all: bool,
        pictures: &BTreeMap<(u32, u32), u32>,
    ) -> Self {
        let mut h = Sha256::new();
        h.update(format!("sim {what} {} {}\n", version(what), scenery::release(Kinds::BOTH)).as_bytes());
        for (d, dir) in files {
            let here = all || thirdparty::file_done(dir, d);
            h.update(format!("{} {}\n", d.file, if here { d.sha256 } else { "missing" }).as_bytes());
        }
        h.update(format!("{:?} {:?} {}\n", i.meta.frame, i.meta.rect, crate::sim_terrain::GRADE).as_bytes());
        h.update(i.water);
        let layout = |b: &sim_bases::Base| {
            let pts = b.runways.iter().flat_map(|r| r.ends).chain(b.taxiways.iter().flat_map(|t| t.0.iter().copied()));
            let areas = b.aprons.iter().chain(&b.shelters).chain(&b.stopways).flatten().chain(&b.boundary).copied();
            let c = crate::bbox(pts.chain(areas).chain(b.parking.iter().map(|p| p.at)));
            [c[0].floor(), c[1].floor(), c[2].ceil(), c[3].ceil()]
        };
        let hash = |icao: &str| i.base_hashes.iter().find(|h| h.0 == icao).map_or(0, |h| h.1);
        Parts {
            rules: format!("{:x}", h.finalize()),
            surface: format!("{:08x}", crc32fast::hash(i.types)),
            bases: i.bases.iter().map(|b| (b.icao.clone(), (format!("{:016x}", hash(&b.icao)), layout(b)))).collect(),
            pictures: if what == "scenery" { pictures.clone() } else { BTreeMap::new() },
        }
    }

    /// The layer's stamp (`made_from`).
    fn stamp(&self) -> String {
        let bases: Vec<_> = self.bases.iter().map(|(k, b)| (k, &b.0)).collect();
        let text = format!("{}\n{}\n{bases:?}\n{:?}\n", self.rules, self.surface, self.pictures);
        format!("{:x}", Sha256::digest(text.as_bytes()))
    }

    fn json(&self) -> serde_json::Value {
        let bases: serde_json::Map<_, _> =
            self.bases.iter().map(|(k, (h, b))| (k.clone(), json!({ "hash": h, "box": b }))).collect();
        let pictures: serde_json::Map<_, _> =
            self.pictures.iter().map(|(k, c)| (format!("{}_{}", k.0, k.1), json!(c))).collect();
        json!({ "rules": self.rules, "surface": self.surface, "bases": bases, "pictures": pictures })
    }

    /// The parts a manifest holds (`json`); None without them.
    fn read(v: &serde_json::Value) -> Option<Self> {
        let text = |v: &serde_json::Value| v.as_str().map(str::to_string);
        let base = |(k, b): (&String, &serde_json::Value)| {
            let c: Vec<f64> = b["box"].as_array()?.iter().filter_map(|x| x.as_f64()).collect();
            Some((k.clone(), (text(&b["hash"])?, c.try_into().ok()?)))
        };
        let picture = |(k, c): (&String, &serde_json::Value)| {
            let (i, j) = k.split_once('_')?;
            Some(((i.parse().ok()?, j.parse().ok()?), c.as_u64()? as u32))
        };
        Some(Parts {
            rules: text(&v["rules"])?,
            surface: text(&v["surface"])?,
            bases: v["bases"].as_object()?.iter().map(base).collect::<Option<_>>()?,
            pictures: v["pictures"].as_object()?.iter().map(picture).collect::<Option<_>>()?,
        })
    }

    /// The blocks to make again on a scenery made from `was`: those whose pictures changed and those near a base whose
    /// layout did. None: all of them (other rules or sources, or ground types that changed without a base).
    fn changed(&self, was: &Parts, nodes: &[(u32, u32)], frame: scenery::Frame) -> Option<BTreeSet<(u32, u32)>> {
        let bases: BTreeSet<&String> = self
            .bases
            .keys()
            .chain(was.bases.keys())
            .filter(|k| self.bases.get(*k).map(|b| &b.0) != was.bases.get(*k).map(|b| &b.0))
            .collect();
        if self.rules != was.rules || (self.surface != was.surface && bases.is_empty()) {
            return None;
        }
        let near: Vec<[f64; 4]> = bases
            .iter()
            .flat_map(|k| [self.bases.get(*k), was.bases.get(*k)])
            .flatten()
            .map(|(_, b)| [b[0] - BASE_REACH_M, b[1] - BASE_REACH_M, b[2] + BASE_REACH_M, b[3] + BASE_REACH_M])
            .collect();
        let meets = |k: &(u32, u32)| {
            let n = scenery::rect_in(frame, k.0, k.1);
            near.iter().any(|b| b[0] < n[2] && n[0] < b[2] && b[1] < n[3] && n[1] < b[3])
        };
        let pictures = self.pictures.keys().chain(was.pictures.keys());
        Some(
            pictures
                .filter(|k| self.pictures.get(k) != was.pictures.get(k))
                .copied()
                .chain(nodes.iter().filter(|k| meets(k)).map(|&k| block_of(k)))
                .collect(),
        )
    }
}

/// The block (`scenery::THEATRE_BLOCK` nodes a side) of a level-1 node.
fn block_of(k: (u32, u32)) -> (u32, u32) {
    (k.0 / scenery::THEATRE_BLOCK, k.1 / scenery::THEATRE_BLOCK)
}

/// A layer's stamp ("roads" or "scenery") as it was before 2026-12-22 (`Parts::stamp` now): the theatre's `meta.json`
/// whole, the bases' outlines, the colour images' names, sizes and times. A scenery with it is current, and gets the new
/// one without a build.
fn old_stamp(i: &StampInputs, what: &str, files: &[(Download, &Path)], all: bool) -> String {
    let mut h = Sha256::new();
    h.update(format!("sim {what} {} {}\n", version(what), scenery::release(Kinds::BOTH)).as_bytes());
    for (d, dir) in files {
        let here = all || thirdparty::file_done(dir, d);
        h.update(format!("{} {}\n", d.file, if here { d.sha256 } else { "missing" }).as_bytes());
    }
    h.update(&i.meta.bytes);
    h.update(i.types);
    h.update(i.water);
    for b in i.bases {
        h.update(format!("{} {:?}\n", b.icao, b.boundary).as_bytes());
    }
    if what == "scenery" {
        let lines: Vec<String> = colour_files(i.theatre).iter().map(|(n, s, t)| format!("{n} {s} {t}")).collect();
        h.update(lines.join("\n").as_bytes());
    }
    format!("{:x}", h.finalize())
}

/// The two layers' sources and what decides them besides (`StampInputs`), read once for a check or a run.
struct Layers {
    th: Meta,
    types: Vec<u8>,
    water: Vec<u8>,
    bases: Vec<sim_bases::Base>,
    base_hashes: Vec<(String, u64)>,
    theatre: PathBuf,
    src: PathBuf,
    roads_src: PathBuf,
}

impl Layers {
    fn load(data: &Path, assets: &Path) -> Result<Self> {
        let th = Meta::load(&assets.join(THEATRE))?;
        if th.crs != "EPSG:32636" {
            bail!("{THEATRE}: not Modern IAF's UTM 36N theatre");
        }
        let dir = data.join("airbases");
        let hash = |v: &serde_json::Value| {
            (v["icao"].as_str().unwrap_or_default().to_string(), crate::sim_terrain::layout_hash(v))
        };
        Ok(Layers {
            th,
            types: std::fs::read(assets.join("converted/own/terraintype.dat"))
                .context("no terraintype.dat of the sim (iaf-sim airbases)")?,
            water: std::fs::read(assets.join(THEATRE).join(sim_bases::WATER_FILE)).unwrap_or_default(),
            bases: sim_bases::load(&dir)?,
            base_hashes: sim_bases::files(&dir)?.iter().map(hash).collect(),
            theatre: assets.join(THEATRE),
            src: assets.join("source/scenery"),
            roads_src: assets.join("source/roads"),
        })
    }

    fn geo(&self) -> [f64; 4] {
        sim_bases::theatre_geo(self.th.rect)
    }

    fn inputs(&self) -> StampInputs<'_> {
        StampInputs {
            theatre: &self.theatre,
            meta: &self.th,
            types: &self.types,
            water: &self.water,
            bases: &self.bases,
            base_hashes: self.base_hashes.clone(),
        }
    }

    /// The road layer's files and the scenery's, each with its folder.
    fn files(&self) -> [Vec<(Download, &Path)>; 2] {
        let geo = self.geo();
        let extracts = || sim_coast::road_downloads(geo).into_iter().map(|d| (d, self.roads_src.as_path()));
        [
            std::iter::once((sim_coast::osm_extract(), self.src.as_path())).chain(extracts()).collect(),
            downloads(geo).into_iter().map(|d| (d, self.src.as_path())).chain(extracts()).collect(),
        ]
    }

    /// Layer `what` on disk carries its stamp of before 2026-12-22 (`old_stamp`), with every file (`Some(true)`) or with
    /// those there now (`Some(false)`).
    fn old(&self, assets: &Path, what: &str) -> Option<bool> {
        let ([roads_files, files], i) = (self.files(), self.inputs());
        let (dir, files) = if what == "roads" { (ROADS_DIR, roads_files) } else { (SCENERY_DIR, files) };
        [true, false].into_iter().find(|&all| roads::up_to_date(&assets.join(dir), &old_stamp(&i, what, &files, all)))
    }
}

/// Every scenery and road source by its pinned hash (setup's stamp of the step).
pub fn sources_stamp(geo: [f64; 4]) -> String {
    let mut h = Sha256::new();
    for d in downloads(geo).iter().chain(&sim_coast::road_downloads(geo)).chain([&sim_coast::osm_extract()]) {
        h.update(format!("{} {}\n", d.file, d.sha256).as_bytes());
    }
    format!("{:x}", h.finalize())
}

/// The bases' layouts as the scenery reads them (setup's stamp of the step).
pub fn bases_stamp(data: &Path) -> String {
    let files = sim_bases::files(&data.join("airbases")).unwrap_or_default();
    let hash = |v: &serde_json::Value| format!("{} {:016x}", v["icao"], crate::sim_terrain::layout_hash(v));
    files.iter().map(hash).collect::<Vec<_>>().join(", ")
}

/// Whether the scenery and the road layer on disk are finished with their stamp of before 2026-12-22 (`old_stamp`),
/// also with optional files missing then as now; the roads also with today's (a run stopped between the two). Reads no
/// picture.
pub fn old_current(data: &Path, assets: &Path) -> bool {
    Layers::load(data, assets).is_ok_and(|l| {
        let new = |all| Parts::new(&l.inputs(), "roads", &l.files()[0], all, &BTreeMap::new()).stamp();
        l.old(assets, "scenery").is_some()
            && (l.old(assets, "roads").is_some()
                || [true, false].iter().any(|&all| roads::up_to_date(&assets.join(ROADS_DIR), &new(all))))
    })
}

/// What decides the scenery's and the roads' content besides the ground: the code's version, the sources by their
/// pinned hashes and the bases' layouts, the same on every system. A ready-made one (`crate::ground`) with these rules
/// is the one a build here would make.
pub fn rules(airbases: &Path) -> serde_json::Value {
    let sources = sources_stamp(sim_bases::theatre_geo(crate::sim_terrain::BOX));
    let bases = bases_stamp(airbases.parent().unwrap_or(airbases));
    json!({ "version": VERSION, "release": scenery::release(Kinds::BOTH), "sources": sources, "bases": bases })
}

/// The scenery on disk is a ready-made one, whole, of these rules on the ground in `assets`: its own stamp cannot hold
/// (it lists the ground files' times on the computer that built it).
pub fn ready_made(data: &Path, assets: &Path) -> bool {
    let read = |f: &str| -> Option<serde_json::Value> {
        serde_json::from_slice(&std::fs::read(assets.join(SCENERY_DIR).join(f)).ok()?).ok()
    };
    let Some(mark) = read(crate::sim_terrain::PACKAGE_MARK) else { return false };
    // This version's package may write its rules in another form than the version that brought it.
    let pin: serde_json::Value = serde_json::from_str(include_str!("../data/ground/scenery.json")).unwrap_or_default();
    let by = if pin["id"].is_string() && pin["id"] == mark["id"] { &pin["rules"] } else { &mark["rules"] };
    let airbases = data.join("airbases");
    read("manifest.json").is_some()
        && by["scenery"] == rules(&airbases)
        && crate::sim_terrain::made_by(&assets.join(THEATRE), &by["ground"], &airbases)
}

/// Whether the scenery and the road layer on disk are up to date for `data` and `assets` (what `scenery` checks
/// before any work): setup adopts a scenery built without its stamp (`iaf_setup::sim_adopt`).
pub fn current(data: &Path, assets: &Path) -> bool {
    if ready_made(data, assets) {
        return true;
    }
    let check = || -> Result<bool> {
        let (roads_out, out) = (assets.join(ROADS_DIR), assets.join(SCENERY_DIR));
        if !roads_out.join("manifest.json").is_file() || !out.join("manifest.json").is_file() {
            return Ok(false);
        }
        let l = Layers::load(data, assets)?;
        let old = |what: &str| l.old(assets, what) == Some(true);
        let ([roads_files, files], i) = (l.files(), l.inputs());
        let new = |dir: &Path, what: &str, files: &[(Download, &Path)], pics: &BTreeMap<(u32, u32), u32>| {
            roads::up_to_date(dir, &Parts::new(&i, what, files, true, pics).stamp())
        };
        Ok((old("roads") || new(&roads_out, "roads", &roads_files, &BTreeMap::new()))
            && (old("scenery") || new(&out, "scenery", &files, &pictures(&l.theatre, &AtomicBool::new(false))?)))
    };
    check().unwrap_or(false)
}

/// The longest a run waits for the optional files; what is not there then comes in a later run.
const OPTIONAL_WAIT: Duration = Duration::from_secs(15 * 60);

/// Downloads what the shared cache lacks of `files` (each with its folder); the files still missing then. The Israel
/// and Palestine extract and the Survey layer's files are required; the rest is optional and gets `wait` at most: a
/// file that is not there leaves its area without buildings, trees or roads, and one of the building heights its
/// buildings with `scenery::default_height`, until a later run has it.
fn fetch(
    files: &[(Download, &Path)],
    bases: &[sim_bases::Base],
    wait: Duration,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<Vec<&'static str>> {
    let missing = || files.iter().copied().filter(|(d, dir)| !thirdparty::file_done(dir, d));
    let required = |d: &Download| !is_heights(d.file) && thirdparty::SCENERY.iter().any(|s| s.file == d.file);
    if missing().any(|(d, _)| required(&d)) {
        thirdparty::fetch_into(
            &files.iter().copied().filter(|f| required(&f.0)).collect::<Vec<_>>(),
            None,
            pr,
            cancel,
        )?;
    }
    let mut list: Vec<(Download, &Path)> = missing().collect();
    if !list.is_empty() {
        list.sort_by_key(|(d, _)| (from_bases(d.file, bases), std::cmp::Reverse(d.bytes)));
        log!(pr, "scenery: {} optional files, for {} min at most", list.len(), wait.as_secs() / 60);
        let r = thirdparty::fetch_into(&list, Some(wait), pr, cancel);
        check(cancel)?;
        if let Err(e) = r {
            log!(pr, "scenery: built without some optional files, a later setup run adds them ({e:#})");
        }
    }
    let left: Vec<&'static str> = missing().map(|(d, _)| d.file).collect();
    for f in &left {
        log!(pr, "scenery: {f} not downloaded, {}", thirdparty::without(f));
    }
    Ok(left)
}

/// How far a tile lies from the nearest base, in steps of 50 km (the order of the optional downloads: near the bases
/// first, and there the largest, the most built up); a file that is no tile comes with the nearest.
fn from_bases(file: &str, bases: &[sim_bases::Base]) -> u32 {
    let Some(g) = tile_geo(file) else { return 0 };
    let (a, b) = (sim_bases::utm36n(g[0], g[1]), sim_bases::utm36n(g[2], g[3]));
    let away = |p: [f64; 2]| {
        let d = [0, 1].map(|k| (a[k] - p[k]).max(p[k] - b[k]).max(0.0));
        (d[0].hypot(d[1]) / 50_000.0) as u32
    };
    bases.iter().map(|b| away(b.reference)).min().unwrap_or(0)
}

/// Written whole or not at all: its being there says that the scenery is finished.
fn write_manifest(p: &Path, m: &serde_json::Value) -> Result<()> {
    let tmp = p.with_extension("tmp");
    std::fs::write(&tmp, serde_json::to_string(m)? + "\n")?;
    Ok(std::fs::rename(&tmp, p)?)
}

fn read_json(p: &Path) -> serde_json::Value {
    std::fs::read(p).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}

/// Writes the files `left` out into the scenery's manifest (`missing`).
fn note_missing(manifest: &Path, left: &[&str]) -> Result<()> {
    let mut m: serde_json::Value = serde_json::from_slice(&std::fs::read(manifest)?)?;
    if m["missing"] != json!(left) {
        m["missing"] = json!(left);
        write_manifest(manifest, &m)?;
    }
    Ok(())
}

/// The optional files the scenery in `assets` was built without: every setup run then asks for them again
/// (`iaf_setup::sim_run`) and builds the scenery anew once some came.
pub fn missing(assets: &Path) -> Vec<String> {
    let m: serde_json::Value = std::fs::read(assets.join(SCENERY_DIR).join("manifest.json"))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default();
    // "heights_missing": the manifests of 2026-12-22.
    let list = m["missing"].as_array().or(m["heights_missing"].as_array());
    list.into_iter().flatten().filter_map(|f| f.as_str().map(str::to_string)).collect()
}

/// `iaf-sim scenery`: downloads what the shared cache lacks, then the road layer and the cells (module doc). Up to
/// date when the manifests say they were made from the same inputs. Needs the theatre (`iaf-sim terrain`), its
/// `terraintype.dat` (`iaf-sim airbases`) and GDAL.
pub fn scenery(data: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<Summary> {
    if ready_made(data, assets) {
        return Ok(Summary { up_to_date: true, ..Default::default() });
    }
    let started = std::time::Instant::now();
    let layers = Layers::load(data, assets)?;
    let (th, bases, src) = (&layers.th, &layers.bases, &layers.src);
    let survey = th.nodes.get(&1).cloned().unwrap_or_default();
    let tt = TerrainTypes::parse(&layers.types).map_err(|e| anyhow::anyhow!("terraintype.dat: {e:?}"))?;
    let geo = layers.geo();
    // The sources the theatre needs: the scenery's files and the countries' road extracts whose box meets it.
    let list = downloads(geo);
    let outlines: Vec<Vec<[f64; 2]>> = bases.iter().map(|b| b.boundary.clone()).collect();
    let water = sim_bases::WaterIndex::load(&assets.join(THEATRE).join(sim_bases::WATER_FILE))?;
    let open = |p: [f64; 2]| open_at(&tt, &water, &outlines, p);
    let inputs = layers.inputs();
    let [road_files, scenery_files] = layers.files();
    let (roads_out, out) = (assets.join(ROADS_DIR), assets.join(SCENERY_DIR));
    let mut s = Summary::default();
    let towns = || places_from(&road_files, geo, &assets.join(PLACES_FILE), pr);
    towns();
    let pics = pictures(&layers.theatre, cancel)?;
    let parts = |what: &str, all: bool| {
        Parts::new(&inputs, what, if what == "roads" { &road_files } else { &scenery_files }, all, &pics)
    };
    // Built before 2026-12-22 and still what a build would make: the new stamps in the manifests, no build.
    for (dir, what) in [(&roads_out, "roads"), (&out, "scenery")] {
        let Some(all) = layers.old(assets, what) else { continue };
        let (p, parts) = (dir.join("manifest.json"), parts(what, all));
        let mut m = read_json(&p);
        m["made_from"] = json!(parts.stamp());
        if what == "scenery" {
            m["inputs"] = parts.json();
        }
        write_manifest(&p, &m)?;
    }
    if roads::up_to_date(&roads_out, &parts("roads", true).stamp())
        && roads::up_to_date(&out, &parts("scenery", true).stamp())
    {
        s.up_to_date = true;
        return Ok(s);
    }

    s.missing = fetch(&scenery_files, bases, OPTIONAL_WAIT, pr, cancel)?;
    // Again: the extracts may have come just now.
    towns();
    let files: Vec<PathBuf> = list.iter().filter(|d| thirdparty::file_done(src, d)).map(|d| src.join(d.file)).collect();
    let pbfs: Vec<(&Download, PathBuf)> = road_files
        .iter()
        .filter(|(d, dir)| thirdparty::file_done(dir, d))
        .map(|(d, dir)| (d, dir.join(d.file)))
        .collect();

    let made = parts("roads", false).stamp();
    if !roads::up_to_date(&roads_out, &made) {
        let t = roads::Target {
            out: roads_out,
            frame: th.frame,
            box_geo: geo,
            to_engine: &sim_bases::utm36n,
            open: &open,
            made,
            main: true,
            blocks: true,
        };
        s.roads = Some(roads::make(&t, &pbfs, pr, cancel)?);
    }
    let made_of = parts("scenery", false);
    let made = made_of.stamp();
    if roads::up_to_date(&out, &made) {
        note_missing(&out.join("manifest.json"), &s.missing)?;
        return Ok(s);
    }
    // Every level-1 node of the theatre, and the blocks of them to make: all, or on a finished scenery those that change.
    let n = [th.rect[2] - th.rect[0], th.rect[3] - th.rect[1]]
        .map(|v| (v / (th.frame.span(1) * th.frame.m_per_unit)).ceil() as u32);
    let keys: Vec<(u32, u32)> = (0..n[0]).flat_map(|i| (0..n[1]).map(move |j| (i, j))).collect();
    let old = read_json(&out.join("manifest.json"));
    let todo = Parts::read(&old["inputs"])
        .filter(|w| old["made_from"] == w.stamp().as_str())
        .and_then(|w| made_of.changed(&w, &keys, th.frame));
    let make = |k: (u32, u32)| todo.as_ref().is_none_or(|t| t.contains(&block_of(k)));
    let _ = std::fs::remove_file(out.join(crate::sim_terrain::PACKAGE_MARK));
    // First, and only with it gone the cells: what is left half way is never taken for a finished scenery.
    match std::fs::remove_file(out.join("manifest.json")) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => {
            return Err(e).with_context(|| format!("{}", out.join("manifest.json").display()));
        }
        _ => {}
    }
    let mut cells: Vec<[u32; 2]> = Vec::new();
    match &todo {
        None => {
            for d in ["L1", "lights/L1"] {
                if out.join(d).is_dir() {
                    std::fs::remove_dir_all(out.join(d))?;
                }
                std::fs::create_dir_all(out.join(d))?;
            }
        }
        // The other blocks' cells stay, and their counts.
        Some(t) => {
            log!(pr, "scenery: {} of its blocks of 32 km changed, only they are made again", t.len());
            let count = |k: &str| old[k].as_u64().unwrap_or(0) as usize;
            (s.buildings, s.trees) = (count("buildings"), count("trees"));
            (s.light_cells, s.lights) = (count("light_cells"), count("light_buildings"));
            let k = |v: &serde_json::Value| Some([v[0].as_u64()? as u32, v[1].as_u64()? as u32]);
            let was = read_json(&out.join("theatre.json"));
            cells = was["israel"].as_array().into_iter().flatten().filter_map(k).collect();
            cells.retain(|c| !make((c[0], c[1])));
            s.cells = cells.len();
            for &(i, j) in keys.iter().filter(|&&k| make(k)) {
                let take = |p: PathBuf| -> Result<Option<Cell>> {
                    let Ok(b) = std::fs::read(&p) else { return Ok(None) };
                    std::fs::remove_file(&p)?;
                    Ok(Cell::decode(&b))
                };
                if let Some(c) = take(out.join(format!("L1/s_{i}_{j}.bin")))? {
                    s.buildings = s.buildings.saturating_sub(c.buildings.len());
                    s.trees = s.trees.saturating_sub(c.trees.len());
                }
                if let Some(c) = take(out.join(format!("lights/L1/s_{i}_{j}.bin")))? {
                    s.lights = s.lights.saturating_sub(c.buildings.len());
                    s.light_cells = s.light_cells.saturating_sub(1);
                }
            }
        }
    }
    let work = out.join(".work");
    std::fs::create_dir_all(&work)?;

    log!(pr, "scenery: {} nodes ({} over the Survey 2 m), {} files", keys.len(), survey.len(), files.len());
    let mut all_files = files.clone();
    all_files.extend(pbfs.iter().skip(1).map(|(_, p)| p.clone()));
    let Sources { warp, nodes, node_geos, heights, chm } =
        scenery::sources(th.frame, (&keys, &make), Kinds::BOTH, &all_files, &work, pr, cancel)?;
    let geos: HashMap<(u32, u32), [f64; 4]> = keys.iter().copied().zip(node_geos).collect();
    let built = |g: [f64; 2]| heights.at(g);
    let w = |lon: f64, lat: f64| warp.at(lon, lat);

    let colour_dir = assets.join(THEATRE);
    let blocks = scenery::Blocks { nodes: &nodes, geos: &geos, chm: chm.as_ref(), work: &work, out: &out };
    // The canopy over a block: 10 m where it holds a Survey node, else 20 m.
    let step = |block: &[&NodeIn]| {
        if block.iter().any(|nd| survey.contains(&nd.key)) {
            scenery::CANOPY_STEP
        } else {
            scenery::THEATRE_CANOPY_STEP
        }
    };
    // The colour nodes the roofs read: a 2 m node is a node's own (dropped after it), the 8 m and 32 m ones are shared
    // by the block (16 and 1 of them at most): about 60 MB a worker.
    let cell_of =
        |images: &mut HashMap<(u32, u32, u32), Option<Arc<RgbImage>>>, mut node: NodeIn| -> Result<(Cell, Cell)> {
            images.retain(|k, _| k.0 > 1);
            // The city lights' stand-ins where a town's footprints are sparse (docs/rendering.md §5.1), counted before the
            // ruins lose theirs: no stand-in takes their place.
            let lights =
                Cell { buildings: scenery::fill_lights(&node, &heights, geos[&node.key], &w, &open), trees: vec![] };
            node.drop_ruins();
            // The roofs' colour: the theatre's own colour node under the footprint (both looks: the sim has one).
            for f in node.osm.iter().chain(&node.ms) {
                let c = scenery::centroid(&f.pts);
                if let Some(k) = colour_node(th, th.frame.units(c[0], c[1])) {
                    images.entry(k).or_insert_with(|| {
                        let p = colour_dir.join(format!("L{}/c_{}_{}.jpg", k.0, k.1, k.2));
                        image::open(p).ok().map(|m| Arc::new(m.to_rgb8()))
                    });
                }
            }
            let roof = |pts: &[[f64; 2]]| {
                let c = scenery::centroid(pts);
                let Some(k) = colour_node(th, th.frame.units(c[0], c[1])) else { return ([0; 3], [0; 3]) };
                let Some(Some(img)) = images.get(&k) else { return ([0; 3], [0; 3]) };
                let (px, span) = (f64::from(1u32 << k.0), th.frame.span(k.0));
                let o = [k.1 as f64 * span, k.2 as f64 * span];
                let q: Vec<[f64; 2]> = pts
                    .iter()
                    .map(|&p| {
                        let t = th.frame.units(p[0], p[1]);
                        [(t[0] - o[0]) / px, (t[1] - o[1]) / px]
                    })
                    .collect();
                // The roof: the photo's median inside the footprint (the modern slot); the walls: its median in a ring
                // RING_M wide around it (the 1998 slot: the sim has one photo; iaf_avionics::scenery::Colours::Ring).
                let ring = RING_M / (px * th.frame.m_per_unit);
                (scenery::median_ring(img, &q, ring), scenery::median_inside(img, &q))
            };
            let env = Env { open: &open, clears: &[], built_height: &built, roof: &roof, warp: &w };
            let mut cell = scenery::build_cell(&node, &env);
            // Near the inland water, no tree on the photo's water where OpenStreetMap's outline stops short of it (the
            // canopy map reads 30 m "trees" over the Dead Sea's pans; scenery.md §4).
            cell.trees.retain(|t| {
                let p = [f64::from(t.x), f64::from(t.y)];
                if !water.near(p, WATER_NEAR_M) {
                    return true;
                }
                let tp = th.frame.units(p[0], p[1]);
                let Some(k) = colour_node(th, tp) else { return true };
                let img = images.entry(k).or_insert_with(|| {
                    let p = colour_dir.join(format!("L{}/c_{}_{}.jpg", k.0, k.1, k.2));
                    image::open(p).ok().map(|m| Arc::new(m.to_rgb8()))
                });
                let Some(img) = img else { return true };
                let (px, span) = (f64::from(1u32 << k.0), th.frame.span(k.0));
                let (x, y) = ((tp[0] - k.1 as f64 * span) / px, (tp[1] - k.2 as f64 * span) / px);
                let c = img.get_pixel((x as u32).min(img.width() - 1), (y as u32).min(img.height() - 1)).0;
                !photo_water(c)
            });
            Ok((cell, lights))
        };
    let results = scenery::write_blocks(&blocks, step, cell_of, pr, cancel)?;
    for (k, nb, osm, nt, nl, bytes) in results {
        if nb + nt > 0 {
            s.cells += 1;
            cells.push([k.0, k.1]);
        }
        s.light_cells += (nl > 0) as usize;
        (s.buildings, s.osm, s.trees, s.lights, s.bytes) =
            (s.buildings + nb, s.osm + osm, s.trees + nt, s.lights + nl, s.bytes + bytes);
    }
    let attribution = json!([
        format!(
            "© OpenStreetMap contributors (openstreetmap.org/copyright), Geofabrik extracts of 2026-01-01 ({})",
            pbfs.iter().map(|(d, _)| roads::country(d.file)).collect::<Vec<_>>().join(", ")
        ),
        "Microsoft Global ML Building Footprints",
        "GHS-BUILT-H R2023A, European Commission, Joint Research Centre (JRC)",
        "Global Canopy Height 2020, Lang et al., ETH Zürich (EcoVision Lab)",
    ]);
    cells.sort_unstable();
    // The game lists the cells by theatre.json's "israel" (drawn whatever the imagery, shared/terrain/scenery.gd).
    std::fs::write(out.join("theatre.json"), serde_json::to_string(&json!({ "israel": cells }))? + "\n")?;
    let mut manifest = json!({
        "name": "scenery",
        "release": scenery::release(Kinds::BOTH),
        "generator": scenery::GENERATOR,
        "kinds": "both",
        "made_from": made,
        "inputs": made_of.json(),
        "frame": "EPSG:32636",
        "attribution": attribution,
        "licence": "OpenStreetMap: ODbL 1.0; Microsoft footprints: CDLA-Permissive-2.0; GHSL: free re-use with credit (CC BY 4.0); canopy height: CC BY 4.0",
        "cells": s.cells,
        "buildings": s.buildings,
        "trees": s.trees,
        "light_cells": s.light_cells,
        "light_buildings": s.lights,
    });
    manifest["missing"] = json!(s.missing);
    write_manifest(&out.join("manifest.json"), &manifest)?;
    // The countries' cut extracts are not kept (as the original's rest of the theatre, docs/scenery.md §1.7).
    let _ = std::fs::remove_dir_all(&work);
    log!(
        pr,
        "scenery: {} cells, {} buildings ({} OpenStreetMap), {} trees; city lights' stand-ins: {} in {} cells; {:.1} MB in {}",
        s.cells,
        s.buildings,
        s.osm,
        s.trees,
        s.lights,
        s.light_cells,
        s.bytes as f64 / 1e6,
        crate::progress::duration(started.elapsed())
    );
    Ok(s)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scenery::{Footprint, Warp};
    use iaf_avionics::scenery::{Roof, SOURCE_OSM};

    fn meta() -> Meta {
        let frame = iaf_avionics::frame::Frame {
            x_shift: 507_904.0,
            y_shift: 3_766_272.0,
            m_per_unit: 1.0,
            node_pixels: 1024.0,
        };
        let rect = [507_904.0, 3_700_736.0, 573_440.0, 3_766_272.0];
        Meta { frame, rect, nodes: Default::default(), crs: "EPSG:32636".into(), bytes: b"m".to_vec() }
    }

    /// What makes the cells again: nothing changed, nothing; one base's layout or one picture, the blocks there; other
    /// rules, or ground types that changed without a base, everything. The times of the pictures do not count.
    #[test]
    fn only_what_changed_is_made_again() {
        let d = std::env::temp_dir().join(format!("iaf-sim-scenery-parts-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        for (f, text) in [("L1/c_0_0.jpg", "a"), ("L1/c_16_3.jpg", "b"), ("L3/c_4_4.jpg", "c"), ("L5/c_1_1.jpg", "d")] {
            std::fs::create_dir_all(d.join(f).parent().unwrap()).unwrap();
            std::fs::write(d.join(f), text).unwrap();
        }
        let pics = || pictures(&d, &AtomicBool::new(false)).unwrap();
        let first = pics();
        assert_eq!(first.keys().copied().collect::<Vec<_>>(), [(0, 0), (1, 0), (1, 1)]);
        // Copied or unpacked again: other times, the same pictures.
        let touch = std::fs::File::options().write(true).open(d.join("L1/c_0_0.jpg")).unwrap();
        touch.set_modified(std::time::UNIX_EPOCH + Duration::from_secs(86400)).unwrap();
        assert_eq!(pics(), first);
        std::fs::remove_file(d.join(PICTURES_FILE)).unwrap();
        assert_eq!(pics(), first, "without the kept checksums");

        let (meta, data) = (meta(), Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases"));
        let mut base = sim_bases::load(&data).unwrap().remove(0);
        // Its layout in the box's north-west block.
        let at = |x: f64, y: f64| [507_904.0 + x, 3_766_272.0 - y];
        base.boundary = vec![at(2000.0, 2000.0), at(4000.0, 2000.0), at(4000.0, 4000.0)];
        (base.runways, base.taxiways, base.aprons) = (vec![], vec![], vec![]);
        (base.stopways, base.shelters, base.parking) = (vec![], vec![], vec![]);
        let bases = [base];
        let nodes: Vec<(u32, u32)> = (0..32).flat_map(|i| (0..32).map(move |j| (i, j))).collect();
        let parts = |hash: u64, types: &[u8], pics: &BTreeMap<(u32, u32), u32>, water: &[u8]| {
            let base_hashes = vec![(bases[0].icao.clone(), hash)];
            let i = StampInputs { theatre: &d, meta: &meta, types, water, bases: &bases, base_hashes };
            Parts::new(&i, "scenery", &[], true, pics)
        };
        let was = parts(1, b"t", &first, b"w");
        let read = Parts::read(&serde_json::from_str(&was.json().to_string()).unwrap()).unwrap();
        assert_eq!(read.stamp(), was.stamp(), "the manifest holds it whole");
        let changed = |p: &Parts| {
            let c = p.changed(&read, &nodes, meta.frame);
            assert_eq!(p.stamp() == was.stamp(), c.as_ref().is_some_and(|c| c.is_empty()), "stamp and blocks agree");
            c.map(|c| c.into_iter().collect::<Vec<_>>())
        };
        assert_eq!(changed(&parts(1, b"t", &first, b"w")), Some(vec![]), "nothing changed");
        assert_eq!(changed(&parts(2, b"u", &first, b"w")), Some(vec![(0, 0)]), "the base's layout");
        std::fs::write(d.join("L3/c_4_4.jpg"), "C").unwrap();
        assert_eq!(changed(&parts(1, b"t", &pics(), b"w")), Some(vec![(1, 1)]), "a picture");
        assert_eq!(changed(&parts(1, b"u", &first, b"w")), None, "the ground types alone");
        assert_eq!(changed(&parts(1, b"t", &first, b"x")), None, "the water");
        std::fs::remove_dir_all(&d).unwrap();
    }

    /// A building lands where its lat / lon says in UTM 36N (gdaltransform's numbers for Ramon's reference point,
    /// sim_bases::utm_matches_gdal), within 5 m, through the warp, the gathering into the node and the cell's f32
    /// points; the node is the one holding it.
    #[test]
    fn a_building_lands_at_its_lat_lon() {
        let (lon, lat, e, n): (f64, f64, f64, f64) = (34.666, 30.776, 659_427.796_112_835, 3_405_963.754_670_05);
        let frame = iaf_avionics::frame::Frame {
            x_shift: 507_904.0,
            y_shift: 3_766_272.0,
            m_per_unit: 1.0,
            node_pixels: 1024.0,
        };
        let warp = Warp::new(&sim_bases::utm36n, [34.6, 30.7, 34.7, 30.8], 0.005);
        // A 20 m square house around the point, in lon / lat.
        let (dl, dp) = (10.0 / (111_320.0 * lat.to_radians().cos()), 10.0 / 110_850.0);
        let ring = [[lon - dl, lat - dp], [lon + dl, lat - dp], [lon + dl, lat + dp], [lon - dl, lat + dp]];
        let pts: Vec<[f64; 2]> = ring.iter().map(|p| warp.at(p[0], p[1])).collect();
        let key = scenery::node_of(frame, scenery::centroid(&pts));
        let r = scenery::rect_in(frame, key.0, key.1);
        assert!(r[0] <= e && e < r[2] && r[1] <= n && n < r[3], "{key:?} {r:?}");
        let f = Footprint {
            pts,
            geo: [lon, lat],
            height: Some(6.0),
            levels: 2,
            roof: Roof::Flat,
            wall: 0,
            source: SOURCE_OSM,
        };
        let node = NodeIn { key, rect: r, osm: vec![f], ..NodeIn::default() };
        let w = |lon: f64, lat: f64| warp.at(lon, lat);
        let roof = |_: &[[f64; 2]]| ([0; 3], [0; 3]);
        let env = Env { open: &|_| true, clears: &[], built_height: &|_| None, roof: &roof, warp: &w };
        let cell = scenery::build_cell(&node, &env);
        assert_eq!(cell.buildings.len(), 1);
        let c = cell.buildings[0].centroid();
        let d = (f64::from(c[0]) - e).hypot(f64::from(c[1]) - n);
        assert!(d < 5.0, "{d} m off");
        assert!(d < 0.5, "in fact within the f32 points' quarter metre: {d}");
    }

    /// The exclusion zones: the sea, a lake and the runways (terraintype.dat), inside an airbase's outline; land
    /// beside them is open.
    #[test]
    fn exclusion_zones() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let bases = sim_bases::load(&data).unwrap();
        let rws: Vec<&sim_bases::Runway> = bases.iter().flat_map(|b| b.runways.iter()).collect();
        // Ramon's box (64 km): the west quarter sea, a 6.4 km lake in the north-east.
        let r = [600_000.0, 3_380_000.0, 664_000.0, 3_444_000.0];
        let cells: Vec<u8> = (0..1000 * 1000)
            .map(|k| match (k % 1000, k / 1000) {
                (i, _) if i < 250 => 0x4,
                (800..900, 100..200) => 0x2,
                _ => 0,
            })
            .collect();
        let tt = TerrainTypes::parse(&sim_bases::terraintype(
            r,
            &sim_bases::Surface {
                water: &sim_bases::WaterGrid::new(1000, 1000, &cells),
                coast: &Default::default(),
                paved: &[],
            },
            &rws,
        ))
        .unwrap();
        let outlines: Vec<Vec<[f64; 2]>> = bases.iter().map(|b| b.boundary.clone()).collect();
        // A pond the 64 m grid misses: its own polygon keeps scenery off.
        let pond = sim_bases::WaterIndex::new(vec![vec![vec![
            [630_000.0, 3_400_000.0],
            [630_030.0, 3_400_000.0],
            [630_030.0, 3_400_030.0],
            [630_000.0, 3_400_030.0],
        ]]]);
        assert!(!open_at(&tt, &pond, &outlines, [630_015.0, 3_400_015.0]), "a pond the grid misses");
        assert!(open_at(&tt, &pond, &outlines, [630_045.0, 3_400_015.0]), "beside the pond");
        let water = sim_bases::WaterIndex::default();
        let ramon = &bases[0];
        let rw = &ramon.runways[0];
        assert!(!open_at(&tt, &water, &outlines, rw.at(0, rw.length() / 2.0)), "a runway");
        assert!(!open_at(&tt, &water, &outlines, ramon.parking[0].at), "inside the base's outline");
        assert!(!open_at(&tt, &water, &outlines, [605_000.0, 3_400_000.0]), "the sea");
        assert!(!open_at(&tt, &water, &outlines, [654_000.0, 3_434_000.0]), "the lake");
        assert!(open_at(&tt, &water, &outlines, [640_000.0, 3_400_000.0]), "the desert west of the base");
    }

    /// The server of the building heights down (it sends a web page): the scenery goes on without them, all or some;
    /// back again, only they are fetched and only the scenery's stamp changes. Any other of the Survey layer's
    /// sources still stops it.
    #[test]
    fn the_heights_are_optional() {
        let d = std::env::temp_dir().join(format!("iaf-sim-heights-fetch-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        let (web, src) = (d.join("web"), d.join("src"));
        std::fs::create_dir_all(&web).unwrap();
        let url = |f: &str| -> &'static str { Box::leak(format!("file://{}", web.join(f).display()).into_boxed_str()) };
        // The real names, small files.
        let names: Vec<&'static str> = thirdparty::SCENERY
            .iter()
            .chain(thirdparty::SCENERY_THEATRE)
            .map(|d| d.file)
            .filter(|f| is_heights(f) || f.starts_with("israel-and") || *f == "eth-N30E033.tif")
            .collect();
        let heights: Vec<&'static str> = names.iter().copied().filter(|f| is_heights(f)).collect();
        assert_eq!((names.len(), heights.len()), (6, 4));
        let list: Vec<Download> = names
            .iter()
            .map(|&file| {
                std::fs::write(web.join(file), format!("the bytes of {file}")).unwrap();
                let sum = thirdparty::sha256_file(&web.join(file)).unwrap();
                let bytes = std::fs::metadata(web.join(file)).unwrap().len();
                Download { file, url: url(file), sha256: Box::leak(sum.into_boxed_str()), bytes }
            })
            .collect();
        let files: Vec<(Download, &Path)> = list.iter().map(|d| (*d, src.as_path())).collect();
        let page = |f: &str| std::fs::write(web.join(f), "<!DOCTYPE html><html>until 4 January</html>").unwrap();
        let real = |f: &str| std::fs::write(web.join(f), format!("the bytes of {f}")).unwrap();
        let fetch = |wait| fetch(&files, &[], wait, &crate::progress::Stdout, &AtomicBool::new(false));
        let go = || fetch(OPTIONAL_WAIT);
        let meta = meta();
        let stamps = || {
            let i = StampInputs { theatre: &d, meta: &meta, types: b"t", water: b"w", bases: &[], base_hashes: vec![] };
            let of = |what: &str, f: &[(Download, &Path)]| Parts::new(&i, what, f, false, &BTreeMap::new()).stamp();
            (of("roads", &files[..1]), of("scenery", &files))
        };

        heights.iter().for_each(|f| page(f));
        assert_eq!(go().unwrap(), heights, "all four missing");
        assert_eq!(std::fs::read_dir(&src).unwrap().count(), 4, "the two others and their marks, no web page");
        let none = stamps();
        real(heights[0]);
        real(heights[3]);
        assert_eq!(go().unwrap(), heights[1..3], "some missing");
        let some = stamps();
        // Back again: what is there is not asked for (its address is gone).
        for f in names.iter().filter(|f| !heights[1..3].contains(f)) {
            std::fs::remove_file(web.join(f)).unwrap();
        }
        heights[1..3].iter().for_each(|f| real(f));
        assert!(go().unwrap().is_empty());
        let all = stamps();
        assert!(none.0 == some.0 && some.0 == all.0, "the roads stay");
        assert!(none.1 != some.1 && some.1 != all.1, "the scenery is built again");

        // The manifest of a build that did not note them yet.
        let m = d.join(SCENERY_DIR).join("manifest.json");
        std::fs::create_dir_all(m.parent().unwrap()).unwrap();
        std::fs::write(&m, "{\"made_from\":\"x\"}\n").unwrap();
        assert!(missing(&d).is_empty());
        note_missing(&m, &["eth-N30E030.tif", heights[1]]).unwrap();
        assert_eq!(missing(&d), ["eth-N30E030.tif", heights[1]]);
        assert!(std::fs::read_to_string(&m).unwrap().contains("\"made_from\":\"x\""));
        note_missing(&m, &[]).unwrap();
        assert!(missing(&d).is_empty());
        std::fs::write(&m, "{\"heights_missing\":[\"GHS_x.zip\"]}\n").unwrap();
        assert_eq!(missing(&d), ["GHS_x.zip"], "a manifest of 2026-12-22");

        // No time left: the required files alone, then the optional ones in a later run.
        std::fs::remove_dir_all(&src).unwrap();
        names.iter().for_each(|f| real(f));
        assert_eq!(fetch(Duration::ZERO).unwrap(), heights, "the time is up");
        assert!(go().unwrap().is_empty(), "a later run");

        std::fs::remove_file(src.join("eth-N30E033.tif")).unwrap();
        page("eth-N30E033.tif");
        assert!(format!("{:#}", go().unwrap_err()).contains("the server is unavailable"));
        std::fs::remove_dir_all(&d).unwrap();
    }

    /// The optional downloads' order: the neighbours' towns by the bases before the far desert, the largest first.
    #[test]
    fn near_the_bases_first() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let bases = sim_bases::load(&data).unwrap();
        let at = |f| from_bases(f, &bases);
        assert_eq!((at("lebanon-260101.osm.pbf"), at("ms-Israel-122112223.csv.gz")), (0, 0));
        // Irbid, then Beirut, then the desert past Azraq.
        let far =
            [at("ms-Jordan-122112232.csv.gz"), at("ms-Lebanon-122112210.csv.gz"), at("ms-Jordan-122130211.csv.gz")];
        assert!(far[0] == 0 && far[1] <= 2 && far[2] >= 2, "{far:?}");
    }

    /// The tiles' boxes: a zoom-9 quadkey and an ETH tile; the downloads over the sim's box leave out what lies
    /// outside it (Cyprus, the Nile delta).
    #[test]
    fn tiles_and_downloads() {
        let b = tile_geo("ms-Israel-122103300.csv.gz").unwrap();
        let q = scenery::quadkey((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0, 9);
        assert_eq!(q, "122103300");
        assert_eq!(tile_geo("eth-N30E033.tif"), Some([33.0, 30.0, 36.0, 33.0]));
        assert_eq!(tile_geo("israel-and-palestine-260101.osm.pbf"), None);
        let geo = sim_bases::theatre_geo(crate::sim_terrain::BOX);
        let d = downloads(geo);
        assert!(d.iter().any(|d| d.file.starts_with("israel-and-palestine")));
        assert!(!d.iter().any(|d| d.file.starts_with("ms-Cyprus")), "Cyprus lies north of the box");
        assert!(d.iter().any(|d| d.file.starts_with("ms-Jordan")));
        assert!(!d.iter().any(|d| d.file == "eth-N30E027.tif"));
        assert!(
            photo_water([176, 215, 186]) && photo_water([130, 195, 153]) && photo_water([165, 189, 165]),
            "the pans"
        );
        assert!(!photo_water([90, 110, 70]) && !photo_water([237, 215, 166]), "an orchard, the shore's sand");
        let r: Vec<&str> = sim_coast::road_downloads(geo).iter().map(|d| d.file.split('-').next().unwrap()).collect();
        assert_eq!(r, ["lebanon", "syria", "jordan", "egypt"], "Cyprus lies north of the box");
    }
}
