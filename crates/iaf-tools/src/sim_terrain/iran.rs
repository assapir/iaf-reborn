//! `iaf-sim terrain-iran` (modern-iaf/docs/terrain.md §18): the Epic Fury route east of today's theatre, as a second
//! tree in the same UTM 36N frame (`converted/terrain/iran`), beside today's (`israel`), which it leaves as it is.
//!
//! The area is a list of 1° cells, each at one of two levels of detail (`CELLS`): the target areas at full detail (32 m
//! colour from WorldCover's 20 m overview, heights from the whole GLO-30 tiles), the middle and the rest of Iran
//! coarse (64 m colour from the 40 m overview, heights from GLO-30's 60 m overview). Where GLO-30 has no tile,
//! GLO-90 gives the heights; a cell with neither is open sea at 0 m. The overviews are read by range requests and
//! only their windows over the area are kept (`assets/source`, by file name), so no WorldCover tile is downloaded
//! whole. The tree's nodes are level 6 and finer (its root level is 6): a level-6 node touching a listed cell is
//! built whole, its sources read in every cell it touches. Its origin puts today's theatre's east and north edges on
//! level-6 node edges, so a node is either inside today's theatre (not built) or outside it.
//!
//! OpenStreetMap's roads over the target areas go into `roads/<area>/` in today's road frame (the blocks of
//! `converted/terrain/israel/roads`), read beside it by `IafRoads.add_dir`; their main roads, whole across the areas'
//! edges and the ground between them, into `roads/main/` (`main.bin` alone).

use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use image::RgbImage;

use super::{
    Frame, HEIGHT_SCALE, Key, NODE_PIXELS, SEA_LEVEL_RAW, geo_bbox, par, parents, sentinel_unit, units, warp, written,
};
use crate::imagery_run::{BUCKET, dem_tile, edge_file, gdal, list_tiles, resumable, tile_url};
use crate::progress::{Progress, check, utf8};
use crate::sim_bases::{utm36n, utm36n_geo};
use crate::thirdparty::{self, Download};
use crate::{log, roads, scenery};

/// The tree's box in UTM 36N metres (E0, N0, E1, N1): every listed cell inside, today's theatre's east edge (855,040 E)
/// and north edge (3,766,272 N) on level-6 node edges (i = 2, j = 12), the 64 m height grid on today's.
/// `sim_cockpit::Frame::sim` (the moving map's extent) reads it too, and the sim-own step's stamp does not cover this
/// file (its row would reach the whole terrain build): after a change here, run `iaf-sim own` as well.
pub const BOX: [f64; 4] = [723_968.0, 3_307_520.0, 2_493_440.0, 4_552_704.0];
/// The tree under `assets/`.
pub const THEATRE: &str = "converted/terrain/iran";
/// The tree's finest height level and its root: nothing coarser is built (a level-6 node is 65.5 km).
const LEVEL: u32 = 6;
/// The build's rules: raised by a change that must build the tree again (part of `stamp`; a code change alone does
/// not, so it never downloads the sources again).
const VERSION: u32 = 1;

/// The cells by their south-west corner (modern-iaf/docs/campaign-plan.md §10.3): rows 38° N down to 30° N, columns
/// 33° E to 52° E. T = full detail (the target areas), m = the middle and w = the rest of Iran (both coarse), `.` none.
/// Today's theatre's cells (I in the plan) are `.`, except the 36° E column, built coarse where it lies outside it.
const CELLS: [&str; 9] = [
    "...........wTTwwwwww",
    "...........wTTwwwwww",
    "...........wwwwwwwww",
    "...mmmmmmmmwwwwwwTTw",
    "...mmmmmmmmwwTTTTTTw",
    "...mmmmmmmmwwTTTTTTw",
    "...mmmmmmmmwwwwwwTTw",
    "...mmmmmmmmwwwwwwwww",
    "...mmmmmmmm.........",
];
const TOP_LAT: i32 = 38;
const WEST_LON: i32 = 33;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Tier {
    Coarse,
    Full,
}

/// The cell whose south-west corner is (lon, lat): its tier, None when not listed.
fn tier(lon: i32, lat: i32) -> Option<Tier> {
    let row = CELLS.get(usize::try_from(TOP_LAT - lat).ok()?)?;
    match row.as_bytes().get(usize::try_from(lon - WEST_LON).ok()?)? {
        b'T' => Some(Tier::Full),
        b'm' | b'w' => Some(Tier::Coarse),
        _ => None,
    }
}

/// A node's tier: the highest of the listed cells it touches (sampled every eighth of its side), None for none.
fn node_tier(f: &Frame, k: Key) -> Option<Tier> {
    let r = f.utm(k);
    let mut best = None;
    for a in 0..=8 {
        for b in 0..=8 {
            let (e, n) = (r[0] + (r[2] - r[0]) * f64::from(a) / 8.0, r[1] + (r[3] - r[1]) * f64::from(b) / 8.0);
            let g = utm36n_geo(e, n);
            best = best.max(tier(g[0].floor() as i32, g[1].floor() as i32));
        }
    }
    best
}

/// The node lies inside today's theatre (`super::BOX`): it is not built.
fn in_today(f: &Frame, k: Key) -> bool {
    let (r, t) = (f.utm(k), super::BOX);
    r[0] >= t[0] && r[2] <= t[2] && r[1] >= t[1] && r[3] <= t[3]
}

/// The nodes built: every level-6 node touching a listed cell outside today's theatre, and the level-5 nodes at full
/// detail (those touching a T cell).
struct Area {
    nodes: Vec<Key>,
    full: BTreeSet<Key>,
}

impl Area {
    fn new(f: &Frame) -> Self {
        let nodes: Vec<Key> =
            f.nodes(LEVEL).into_iter().filter(|&k| !in_today(f, k) && node_tier(f, k).is_some()).collect();
        let full = nodes.iter().flat_map(|&k| children(k)).filter(|&c| node_tier(f, c) == Some(Tier::Full)).collect();
        Area { nodes, full }
    }
}

fn children(k: Key) -> [Key; 4] {
    [
        (k.0 - 1, 2 * k.1, 2 * k.2),
        (k.0 - 1, 2 * k.1 + 1, 2 * k.2),
        (k.0 - 1, 2 * k.1, 2 * k.2 + 1),
        (k.0 - 1, 2 * k.1 + 1, 2 * k.2 + 1),
    ]
}

/// A 1° cell (lon, lat of its south-west corner) with a part of it (lon0, lat0, lon1, lat1).
type CellPart = ((i32, i32), [f64; 4]);

/// The cells a node's lon / lat box (grown by 0.01°) meets, each with its part of that box.
fn cells_of(f: &Frame, k: Key) -> Result<Vec<CellPart>> {
    let g = geo_bbox(f.utm(k))?;
    let g = [g[0] - 0.01, g[1] - 0.01, g[2] + 0.01, g[3] + 0.01];
    let mut v = Vec::new();
    for lat in g[1].floor() as i32..=g[3].floor() as i32 {
        for lon in g[0].floor() as i32..=g[2].floor() as i32 {
            let c = [f64::from(lon), f64::from(lat), f64::from(lon + 1), f64::from(lat + 1)];
            v.push(((lon, lat), [g[0].max(c[0]), g[1].max(c[1]), g[2].min(c[2]), g[3].min(c[3])]));
        }
    }
    Ok(v)
}

fn union(a: Option<[f64; 4]>, b: [f64; 4]) -> [f64; 4] {
    a.map_or(b, |a| [a[0].min(b[0]), a[1].min(b[1]), a[2].max(b[2]), a[3].max(b[3])])
}

fn holds(a: [f64; 4], b: [f64; 4]) -> bool {
    let e = 1e-9;
    a[0] <= b[0] + e && a[1] <= b[1] + e && a[2] >= b[2] - e && a[3] >= b[3] - e
}

/// What the build reads, per 1° cell: the WorldCover windows (20 m under the full-detail nodes, 40 m under the rest
/// where the 20 m window does not cover them) and whether its heights come from the whole GLO-30 tile.
struct Sources {
    s2: BTreeMap<(i32, i32), [Option<[f64; 4]>; 2]>,
    dem: BTreeMap<(i32, i32), Tier>,
}

impl Sources {
    fn new(f: &Frame, a: &Area) -> Result<Self> {
        let (mut all, mut fine) = (BTreeMap::new(), BTreeMap::<(i32, i32), [f64; 4]>::new());
        let mut dem = BTreeMap::new();
        for &k in &a.nodes {
            for (c, w) in cells_of(f, k)? {
                all.insert(c, union(all.get(&c).copied(), w));
                let t = tier(c.0, c.1).unwrap_or(Tier::Coarse);
                dem.entry(c).and_modify(|d: &mut Tier| *d = (*d).max(t)).or_insert(t);
            }
        }
        for &k in &a.full {
            for (c, w) in cells_of(f, k)? {
                fine.insert(c, union(fine.get(&c).copied(), w));
            }
        }
        let s2 = all
            .into_iter()
            .map(|(c, w)| {
                let f20 = fine.get(&c).copied();
                let f40 = if f20.is_some_and(|f| holds(f, w)) { None } else { Some(w) };
                (c, [f20, f40])
            })
            .collect();
        Ok(Sources { s2, dem })
    }
}

/// WorldCover's tile name of a cell ("N34E046").
fn s2_name(c: (i32, i32)) -> String {
    format!("N{:02}E{:03}", c.1, c.0)
}

/// The kept extract of tile `n` at overview `level` (0: 20 m, 1: 40 m), beside the tile's own name; its `.ok` mark
/// names the window (lon / lat) it was cut to.
fn extract(cache: &Path, n: &str, level: u32) -> PathBuf {
    let p = edge_file(cache, n);
    let name = p.file_name().map(|s| s.to_string_lossy().replace("_20m.tif", &format!("_iran{}m.tif", 20 << level)));
    p.with_file_name(name.unwrap_or_default())
}

/// Cuts tile `n`'s overview `level` over window `w` from the bucket (range reads of that window alone), unless kept.
/// Returns whether it was cut now.
fn cut(cache: &Path, n: &str, level: u32, w: [f64; 4]) -> Result<bool> {
    let dest = extract(cache, n, level);
    let ok = dest.with_extension("ok");
    let had: Vec<f64> =
        std::fs::read_to_string(&ok).unwrap_or_default().split_whitespace().filter_map(|v| v.parse().ok()).collect();
    if dest.is_file() && had.len() == 4 && holds([had[0], had[1], had[2], had[3]], w) {
        return Ok(false);
    }
    let part = dest.with_extension("part");
    let src = format!("/vsicurl/{}", tile_url(BUCKET, n));
    let (win, lvl) = (w.map(|v| v.to_string()), level.to_string());
    let lvl = format!("OVERVIEW_LEVEL={lvl}");
    let mut a = vec!["-q", "-oo", &lvl, "-projwin", &win[0], &win[3], &win[2], &win[1]];
    a.extend(["-of", "COG", "-co", "COMPRESS=DEFLATE", "-co", "PREDICTOR=2", &src, utf8(&part)?]);
    if let Err(e) = gdal("gdal_translate", &a) {
        let _ = std::fs::remove_file(&part);
        return Err(e.context(format!("{n}: the {} m extract (offline? run again when online)", 20 << level)));
    }
    std::fs::rename(&part, &dest)?;
    std::fs::write(ok, format!("{} {} {} {}\n", w[0], w[1], w[2], w[3]))?;
    Ok(true)
}

const DEM30_URL: &str = "https://copernicus-dem-30m.s3.amazonaws.com";
const DEM90_URL: &str = "https://copernicus-dem-90m.s3.amazonaws.com";
const USER_AGENT: &str = "iaf-reborn terrain setup (curl)";

/// GLO-90's name of the cell GLO-30 calls `name`.
fn glo90(name: &str) -> String {
    name.replace("_COG_10_", "_COG_30_")
}

/// A cell's heights: the whole GLO-30 tile, its 60 m overview, the GLO-90 tile, or none (open sea).
#[derive(Debug, PartialEq)]
enum Dem {
    Fine(PathBuf),
    Coarse(PathBuf),
    Glo90(PathBuf),
    Sea,
}

/// The HTTP status curl got for `url` (a HEAD request with `head`, else the body into `dest`).
fn curl_code(url: &str, dest: Option<&Path>) -> Result<(String, std::process::ExitStatus)> {
    let mut c = Command::new("curl");
    c.args(["-sS", "-L", "-A", USER_AGENT]).args(thirdparty::CURL_PATIENCE).args(["-w", "%{http_code}"]);
    match dest {
        Some(d) => c.args(["-C", "-", "-o", utf8(d)?]),
        None => c.args(["-I", "-o", if cfg!(windows) { "NUL" } else { "/dev/null" }]),
    };
    let o = c.arg(url).output().context("running curl")?;
    Ok((String::from_utf8_lossy(&o.stdout).trim().to_string(), o.status))
}

/// The bucket has no such key (S3: 404, or 403 with NoSuchKey).
fn no_key(code: &str, body: &Path) -> bool {
    code == "404" || (code == "403" && std::fs::read_to_string(body).unwrap_or_default().contains("NoSuchKey"))
}

/// Downloads `url` whole into `dest` (a `.part` resumes); false when the bucket has no such key.
fn fetch(url: &str, dest: &Path) -> Result<bool> {
    let part = dest.with_extension("part");
    // A part left by a cut download resumes; one holding anything but a TIFF's start (an error page) goes first.
    if !resumable(&part) {
        let _ = std::fs::remove_file(&part);
    }
    let (code, status) = curl_code(url, Some(&part))?;
    match code.as_str() {
        "200" | "206" if status.success() && !resumable(&part) => {
            let _ = std::fs::remove_file(&part);
            bail!("{url}: download failed (the server is unavailable: it sent no map tile); run again later")
        }
        "200" | "206" if status.success() => {
            std::fs::rename(&part, dest)?;
            Ok(true)
        }
        _ if no_key(&code, &part) => {
            let _ = std::fs::remove_file(&part);
            Ok(false)
        }
        _ => bail!("{url}: HTTP {code} ({}); run again to resume it", thirdparty::curl_error(status)),
    }
}

/// Cell `c`'s heights from the cache (`assets/source/dem`, by file name), fetched when missing: a full-detail cell's
/// whole GLO-30 tile, a coarse cell's 60 m overview (range reads); GLO-90 where GLO-30 has no tile (a `.none` mark
/// beside GLO-30's name says so, as the theatre's step writes it), open sea where GLO-90 has none either (its own
/// `.none`). Returns it and the megabytes fetched.
fn dem(cache: &Path, c: (i32, i32), t: Tier) -> Result<(Dem, f64)> {
    let name = dem_tile(c.1, c.0);
    let n90 = glo90(&name);
    let (tif, coarse) = (cache.join(format!("{name}.tif")), cache.join(format!("{name}_60m.tif")));
    let (none, tif90, none90) =
        (cache.join(format!("{name}.none")), cache.join(format!("{n90}.tif")), cache.join(format!("{n90}.none")));
    let mb = |p: &Path| std::fs::metadata(p).map_or(0.0, |m| m.len() as f64 / 1e6);
    if !none.exists() {
        match t {
            Tier::Full if tif.is_file() => return Ok((Dem::Fine(tif), 0.0)),
            Tier::Coarse if coarse.is_file() => return Ok((Dem::Coarse(coarse), 0.0)),
            _ => {}
        }
        let url = format!("{DEM30_URL}/{name}/{name}.tif");
        let have = match t {
            Tier::Full => fetch(&url, &tif)?,
            Tier::Coarse => {
                let (code, status) = curl_code(&url, None)?;
                match code.as_str() {
                    "200" => {
                        let (part, src) = (coarse.with_extension("part"), format!("/vsicurl/{url}"));
                        let a = ["-q", "-oo", "OVERVIEW_LEVEL=0", "-of", "COG", "-co", "COMPRESS=DEFLATE"];
                        if let Err(e) =
                            gdal("gdal_translate", &[&a[..], &["-co", "PREDICTOR=3", &src, utf8(&part)?]].concat())
                        {
                            let _ = std::fs::remove_file(&part);
                            return Err(
                                e.context(format!("{name}: the 60 m overview (offline? run again when online)"))
                            );
                        }
                        std::fs::rename(&part, &coarse)?;
                        true
                    }
                    "404" => false,
                    _ => bail!("{url}: HTTP {code} ({})", thirdparty::curl_error(status)),
                }
            }
        };
        if have {
            return Ok(match t {
                Tier::Full => (Dem::Fine(tif.clone()), mb(&tif)),
                Tier::Coarse => (Dem::Coarse(coarse.clone()), mb(&coarse)),
            });
        }
        std::fs::write(&none, "no GLO-30 tile\n")?;
    }
    if tif90.is_file() {
        return Ok((Dem::Glo90(tif90), 0.0));
    }
    if none90.exists() {
        return Ok((Dem::Sea, 0.0));
    }
    if fetch(&format!("{DEM90_URL}/{n90}/{n90}.tif"), &tif90)? {
        return Ok((Dem::Glo90(tif90.clone()), mb(&tif90)));
    }
    std::fs::write(&none90, "no GLO-90 tile (open sea)\n")?;
    Ok((Dem::Sea, 0.0))
}

/// The OpenStreetMap extracts the roads are cut from (Geofabrik's of 2026-01-01, pinned as the theatre's are).
const IRAN_OSM: Download = Download {
    file: "iran-260101.osm.pbf",
    url: "https://download.geofabrik.de/asia/iran-260101.osm.pbf",
    sha256: "d2f0d6b5ff0ade58aaeb40ac0a7c78886cbf8eb905c22bba08ca5a17d838df2f",
    bytes: 224_897_716,
};
const IRAQ_OSM: Download = Download {
    file: "iraq-260101.osm.pbf",
    url: "https://download.geofabrik.de/asia/iraq-260101.osm.pbf",
    sha256: "e7d2d450b0b04cb1315c41371197a2978cf55da90f29eeb910b465c79814c0a6",
    bytes: 87_225_085,
};
/// Where the Microsoft footprints are kept: the theatre's scenery cache, each by its own name.
const MS_DIR: &str = "source/scenery";
/// Microsoft's Global ML Building Footprints (release 2026-02-03, CDLA-Permissive-2.0): the Iran and Iraq files of the
/// zoom-9 quadkeys that meet `ROAD_AREAS`, from the release's `dataset-links.csv`, each pinned (53 files,
/// 290 MB). Named `ms-` so `scenery::sources` reads them as Microsoft's.
pub const MS: [Download; 53] = [
    Download {
        file: "ms-Iran-123000022.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000022/part-00047-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "8370286b4cdbc24fe9f0b736ac602000268ae01c8a39257ace445409fc70eccc",
        bytes: 2_761_390,
    },
    Download {
        file: "ms-Iran-123000023.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000023/part-00192-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "a15f244237b6890e5b1915ff6e06fe7924583caadaaa9d23d0fd9c504fba198d",
        bytes: 50_992,
    },
    Download {
        file: "ms-Iran-123000032.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000032/part-00008-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "85fbc85253b0cf11420146a0292ac19c10a9c2c28295115c1ceb9f6d157e0a9e",
        bytes: 421_317,
    },
    Download {
        file: "ms-Iran-123000200.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000200/part-00052-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "ccff61cfdc34c5038c27fe7b6a3a88821208b0e56fc790cbb16c8b0dc93709cb",
        bytes: 6_188_586,
    },
    Download {
        file: "ms-Iran-123000201.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000201/part-00195-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "11bf490837c61a820d07703493bc01fc8fed9cba3aa86265ee62d887e4a384be",
        bytes: 3_590_988,
    },
    Download {
        file: "ms-Iran-123000202.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000202/part-00195-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "b47bc0081a113994dbeaaba3097326d3349e91271b0e46566b8b6054599bd39a",
        bytes: 4_158_232,
    },
    Download {
        file: "ms-Iran-123000203.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000203/part-00037-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "d9d0429a7ff4a6603142cbe218e1bd42a2cc87efcfe1eb39e4c3b359d36b1585",
        bytes: 1_043_643,
    },
    Download {
        file: "ms-Iran-123000210.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000210/part-00131-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "30c7b58e6a97a10e5668f3bd494199a579b0536f2933e28e225f30d2b64aca2a",
        bytes: 4_175_139,
    },
    Download {
        file: "ms-Iran-123000212.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000212/part-00023-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "10fe35ab402b37ff3a8cc87f0522e11c8ec51c150ffa2cf5ecfcef81789b9576",
        bytes: 5_264_893,
    },
    Download {
        file: "ms-Iran-123000220.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000220/part-00166-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "cdc674fae170635dac39c72263a5f445553158b0a6356a7b76507850b0449b20",
        bytes: 14_149_013,
    },
    Download {
        file: "ms-Iran-123000222.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000222/part-00187-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "f2bbb7840ed2618da9883384c8b3919fe87790d5f7414146c160a883a917ee41",
        bytes: 7_545_554,
    },
    Download {
        file: "ms-Iran-123000223.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000223/part-00071-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "c7935f755b4cc5da6f3ea0f98581da2dbbe2fa0a8357454dbc1cd7d81b88084a",
        bytes: 8_361,
    },
    Download {
        file: "ms-Iran-123000230.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000230/part-00123-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "ba05eb238341393d4fdf56809a59e902cd86da963df364e34fcf6c0336970278",
        bytes: 3_080_658,
    },
    Download {
        file: "ms-Iran-123000232.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123000232/part-00039-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "e70b5af206760633649266e122ed72b985425f98c3095deedcb999a38d0ede0c",
        bytes: 853_895,
    },
    Download {
        file: "ms-Iran-123002021.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002021/part-00066-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "2b70edf3e69630ab0717b4b7caa3a03c35798abf290d4b17646369a2ea527007",
        bytes: 19_306,
    },
    Download {
        file: "ms-Iran-123002023.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002023/part-00066-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "9417a9d4bc9403822b45cb874277516729335cf739f965d02f266e97ab741270",
        bytes: 1_960_174,
    },
    Download {
        file: "ms-Iran-123002030.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002030/part-00164-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "454068f05e3d2d71b8ef2ad11d605255be8139098386a12de94995dcef25883a",
        bytes: 39_580,
    },
    Download {
        file: "ms-Iran-123002031.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002031/part-00040-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "f16b20ad1fba64a3ddd1ca0de7ae09338bf8a89ee01034a5f53c226e4b4bbf8e",
        bytes: 5_516_613,
    },
    Download {
        file: "ms-Iran-123002033.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002033/part-00049-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "a38240919427624f0ed88b8ace5407f9b287ee2399ddaab58ec84ddb5b8b8248",
        bytes: 5_686_813,
    },
    Download {
        file: "ms-Iran-123002113.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002113/part-00127-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "7ae6535bda2c850eca7669b76c637049db0a10c9ab46fe43690a7521897348e3",
        bytes: 7_723_786,
    },
    Download {
        file: "ms-Iran-123002120.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002120/part-00080-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "8d446ebcbdd0962736025edf0b23cc88fa9456dd3628b9d1817136985dcee609",
        bytes: 7_102_153,
    },
    Download {
        file: "ms-Iran-123002121.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002121/part-00012-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "3db3ee992839691ea9fe2494e63f719bdb4c12a48487e3680b02efc243909486",
        bytes: 8_996_523,
    },
    Download {
        file: "ms-Iran-123002122.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002122/part-00015-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "40ef1613adce5d2eab4643ebb50b3d224406b12d4bc570ee20acee006bfde1d7",
        bytes: 14_485_568,
    },
    Download {
        file: "ms-Iran-123002123.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002123/part-00089-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "516b90521452d509bf3f7c881e12a1b8c249a9dfad2156ad7267f6d9791a5411",
        bytes: 11_244_058,
    },
    Download {
        file: "ms-Iran-123002130.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002130/part-00053-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "d59e08dad99941c30412bddbe24cf09fedde7b2829ef27c5aef7f373ebb70b06",
        bytes: 1_071_881,
    },
    Download {
        file: "ms-Iran-123002131.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002131/part-00028-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "6d66717598e367219c3fd274f0f4d522f539c7fc69e5dbc2a08d652171739b31",
        bytes: 1_617_854,
    },
    Download {
        file: "ms-Iran-123002132.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002132/part-00047-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "a4bd6a7d6730b81abfc2836b45511a83240cc18a68d26ec0bbc8e974e4c49aaf",
        bytes: 79_436,
    },
    Download {
        file: "ms-Iran-123002133.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002133/part-00177-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "51fdad0ce2e4cb541f90ff248f46fa4b2d17423b44d9bb398c181f84ed92acc7",
        bytes: 4_109_054,
    },
    Download {
        file: "ms-Iran-123002201.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002201/part-00193-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "1e8d37efd44196c745f86c93c5afeef8d364e136196a0bf95ea83dd899f1d942",
        bytes: 368_707,
    },
    Download {
        file: "ms-Iran-123002203.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002203/part-00050-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "9628c63bd4b316caf09becc52aa7742542ac5df501d660cd58e2932df8d1b2fc",
        bytes: 61_943,
    },
    Download {
        file: "ms-Iran-123002211.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002211/part-00075-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "e10f2bee22321fe5533f727c1868c429bd0b8f0ce4aeea10d3adbd95c0370b97",
        bytes: 744_785,
    },
    Download {
        file: "ms-Iran-123002221.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002221/part-00188-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "352b0212b6da503f45b014edfccf0d705df425988dcfdacf0e07ff82c336c11a",
        bytes: 113_052,
    },
    Download {
        file: "ms-Iran-123002230.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002230/part-00051-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "2723ee8923982e2b0188f445eb9d3c2c2014a3b7e03a5e71687280ba1eaa2d4c",
        bytes: 6_672,
    },
    Download {
        file: "ms-Iran-123002231.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002231/part-00109-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "30b467ccfa01317904b92144e3dfb8df3df7c351fb05171d703e14ece32e1dfb",
        bytes: 19_119,
    },
    Download {
        file: "ms-Iran-123002300.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002300/part-00018-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "5ba96d8f6c796cb3b9a98ccab04742686592d9e03c0ef43793021fe1f4b6c839",
        bytes: 9_008_479,
    },
    Download {
        file: "ms-Iran-123002301.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002301/part-00151-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "abb8ac4cf56894b5c6723c3bbacdb0e88ebe0ad82c030533d970d5bab8dd6c83",
        bytes: 3_289_850,
    },
    Download {
        file: "ms-Iran-123002302.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002302/part-00030-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "a1c952fd9f4a145b47c24a608cebdece34571e884c6a396448a09685941f0c8e",
        bytes: 192_325,
    },
    Download {
        file: "ms-Iran-123002303.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002303/part-00099-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "774ea8d714b2430e5a1cfa4c16e6aa24428e5813df7cee0b97eb8e19ce993ca7",
        bytes: 95_011,
    },
    Download {
        file: "ms-Iran-123002311.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002311/part-00114-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "870ec8cca00225abc8b3b1824380725dde100615717f2e2b4f3c615cc347abe5",
        bytes: 3_014_331,
    },
    Download {
        file: "ms-Iran-123002313.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123002313/part-00022-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "1019fe216b89c7c371e634e128459c5ce30b7c57845d3e6f845a1abccc093e1a",
        bytes: 2_864,
    },
    Download {
        file: "ms-Iran-123003002.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003002/part-00025-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "fe60b09a08be3e3ca498929ba24f28990a093fb4bfe72b44c7485fd0d4141f46",
        bytes: 73_350_898,
    },
    Download {
        file: "ms-Iran-123003003.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003003/part-00021-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "e6d9187e189664988daf0d7693028645051587f0b9039953b6e7e3383c49598c",
        bytes: 55_560_327,
    },
    Download {
        file: "ms-Iran-123003020.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003020/part-00126-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "b93295e5a9d48668748617a910253715634973c2f2a1092cd32fa46eea5d0a14",
        bytes: 2_951_893,
    },
    Download {
        file: "ms-Iran-123003021.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003021/part-00172-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "e8b856487f021942980a429ea9fdfc3aae3059b70c546bb89e46ce8ca1e1284b",
        bytes: 16_632_495,
    },
    Download {
        file: "ms-Iran-123003022.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003022/part-00017-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "f452910fa8d659807ad1b28595f6a45bded2609f1804bbc13b6e163ed8996f4d",
        bytes: 464,
    },
    Download {
        file: "ms-Iran-123003200.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003200/part-00138-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "265d230aa9932b79fc698b884cd6ce984710ee9fb74af9528418058d6299051c",
        bytes: 6_552,
    },
    Download {
        file: "ms-Iran-123003202.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iran/quadkey=123003202/part-00065-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "71a17f5b02dad04cd460f14e2243540a168532abe61a24e834b3687ec265d0be",
        bytes: 2_180,
    },
    Download {
        file: "ms-Iraq-123000222.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123000222/part-00091-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "6495e3abff19aa3ba4de83260b67cff168592128c0067ae16ef300b01f624187",
        bytes: 77_190,
    },
    Download {
        file: "ms-Iraq-123002021.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123002021/part-00088-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "11beecf2a588f374d605d2dd36bf9d221f7b768bf3b465d0f08cb7d391793691",
        bytes: 3_765,
    },
    Download {
        file: "ms-Iraq-123002023.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123002023/part-00181-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "e93e0e44edc9967be2e45497d15436e2768b066d0d23e96f3e61d93c27409062",
        bytes: 210,
    },
    Download {
        file: "ms-Iraq-123002203.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123002203/part-00045-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "06fe0ffcf0c3d581c8ee6b409b99aa1d85562f6736f7552a0969fadb78838366",
        bytes: 142_596,
    },
    Download {
        file: "ms-Iraq-123002221.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123002221/part-00126-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "ed7991b5c25f71c03aadc70de9361f34dbae3e83e54bb907cbf57e0d4a7d3c61",
        bytes: 1_786_566,
    },
    Download {
        file: "ms-Iraq-123002230.csv.gz",
        url: "https://minedbuildings.z5.web.core.windows.net/global-buildings/2026-02-03/global-buildings.geojsonl/RegionName=Iraq/quadkey=123002230/part-00068-4feead82-d499-422b-94cb-c036c212127a.c000.csv.gz",
        sha256: "f7a9e4e943f4836bef4c06453037c06289246cd7d2ecdff446e52704fb745e91",
        bytes: 18_080,
    },
];
/// What making only the buildings downloads: the extracts not in `assets/source/roads`, the Microsoft footprints not
/// in `assets/source/scenery`.
pub fn buildings_download(assets: &Path) -> u64 {
    let ms = assets.join(MS_DIR);
    osm_download(assets) + MS.iter().filter(|d| !thirdparty::file_done(&ms, d)).map(|d| d.bytes).sum::<u64>()
}
/// What making only the main roads downloads: the extracts not in `assets/source/roads`.
pub fn osm_download(assets: &Path) -> u64 {
    let roads = assets.join("source/roads");
    [IRAN_OSM, IRAQ_OSM].into_iter().filter(|d| !thirdparty::file_done(&roads, d)).map(|d| d.bytes).sum()
}
/// The target areas' roads, each its own layer (lon / lat box): the full-detail cells.
pub const ROAD_AREAS: [(&str, [f64; 4]); 3] =
    [("tabriz", [45.0, 37.0, 47.0, 39.0]), ("west", [46.0, 33.0, 50.0, 35.0]), ("tehran", [50.0, 32.0, 52.0, 36.0])];

/// What the tree is built from (`meta.json` "built_from"): its box, cells, rules and the extracts. Nothing of the
/// machine or its cache: a tree built elsewhere and copied in is up to date here (modern-iaf/docs/setup.md).
pub fn stamp() -> serde_json::Value {
    serde_json::json!({ "box": BOX, "cells": CELLS, "version": VERSION, "osm": [IRAN_OSM.sha256, IRAQ_OSM.sha256],
        "roads": ROAD_AREAS.map(|a| a.0) })
}

/// What decides the whole tree: every part's stamp. A ready-made one with these rules is the one a local build would
/// make.
pub fn rules() -> serde_json::Value {
    serde_json::json!({ "ground": stamp(), "buildings": buildings_stamp(), "surface": surface_stamp(),
        "main_roads": main_roads_stamp(), "sea": sea_stamp(), "overview": overview_stamp(), "places": places_stamp() })
}

/// The tree's names were read from every extract they may come from: no extract that arrives later makes them again.
pub fn places_whole(out: &Path) -> bool {
    let made = json_at(&out.join(PLACES_MADE));
    let read: Vec<&str> = made["files"].as_array().into_iter().flatten().filter_map(|v| v.as_str()).collect();
    place_extracts().iter().all(|d| read.contains(&d.file))
}

/// The tree in `out` was built from what [`stamp`] says, its buildings from what [`buildings_stamp`] says, its surface
/// types from what [`surface_stamp`] says.
pub fn built(out: &Path) -> bool {
    ground_built(out)
        && buildings_built(out)
        && surface_built(out)
        && main_roads_built(out)
        && sea_built(out)
        && overview_built(out)
        && places_built(out)
}

/// The tree's buildings were made from what [`buildings_stamp`] says.
pub fn buildings_built(out: &Path) -> bool {
    json_at(&out.join(BUILDINGS).join("manifest.json"))["made_from"] == buildings_stamp()
}

/// The tree's ground in `out` (heights, colour, roads) was built from what [`stamp`] says.
pub fn ground_built(out: &Path) -> bool {
    json_at(&out.join("meta.json"))["built_from"] == stamp()
}

fn json_at(p: &Path) -> serde_json::Value {
    std::fs::read(p).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}

/// The files the step downloads and keeps under `assets` (setup's "also the downloads" removes them): the WorldCover
/// extracts, the DEM tiles, overviews and marks of its cells, the two extracts. Only those on disk.
pub fn own_sources(assets: &Path) -> Vec<PathBuf> {
    let (s2, dem) = (assets.join(crate::imagery_run::S2_CACHE), assets.join(crate::imagery_run::DEM_CACHE));
    let mut v = Vec::new();
    for e in std::fs::read_dir(&s2).into_iter().flatten().flatten() {
        let n = e.file_name().to_string_lossy().to_string();
        if n.contains("_iran20m.") || n.contains("_iran40m.") {
            v.push(e.path());
        }
    }
    if let Ok(src) = Frame::new(BOX).and_then(|f| Sources::new(&f, &Area::new(&f))) {
        // The theatre's cells (those its geo box meets, as it picks them): their whole GLO-30 tiles and `.none` marks
        // are its own.
        let g = crate::sim_bases::theatre_geo(super::BOX);
        let near = |c: (i32, i32)| {
            let (x, y) = (f64::from(c.0), f64::from(c.1));
            g[0] - 1.0 < x && x <= g[2] && g[1] - 1.0 < y && y <= g[3]
        };
        for (&c, &t) in &src.dem {
            let name = dem_tile(c.1, c.0);
            let mut own = vec![format!("{}.tif", glo90(&name)), format!("{}.none", glo90(&name))];
            if t != Tier::Full {
                own.push(format!("{name}_60m.tif"));
            } else if !near(c) {
                own.push(format!("{name}.tif"));
            }
            if !near(c) {
                own.push(format!("{name}.none"));
            }
            v.extend(own.into_iter().map(|n| dem.join(n)));
        }
    }
    let files = [IRAN_OSM, IRAQ_OSM].map(|d| (d, "source/roads")).into_iter().chain(MS.iter().map(|&d| (d, MS_DIR)));
    for (d, dir) in files {
        for x in ["", ".ok", ".part"] {
            v.push(assets.join(dir).join(format!("{}{x}", d.file)));
        }
    }
    v.retain(|p| p.exists());
    v
}

/// A level-6 node's heights: 1025² texels of 64 m (the neighbours' first row and column included), from the sources
/// in order (the whole GLO-30 tiles averaged; the 60 m overviews and GLO-90 bilinear), the first with data wins; 0 m
/// where none has (open sea). Written as `terrain::theatre` writes them (R high byte, G low byte).
fn heights_node(f: &Frame, k: Key, groups: &[(String, &str)], work: &Path, out: &Path) -> Result<()> {
    let n = NODE_PIXELS as usize + 1;
    let r = f.utm(k);
    let te = [r[0] - 32.0, r[1] - 32.0, r[2] + 32.0, r[3] + 32.0];
    let mut h = vec![f32::NAN; n * n];
    for (g, (vrt, rs)) in groups.iter().enumerate() {
        let bin = work.join(format!("h_{}_{}_{g}.bin", k.1, k.2));
        let e = warp(vrt, te, [n, n], &["-r", rs, "-ot", "Float32", "-dstnodata", "-32768"], &bin)?;
        if e.bands != 1 || e.dtype != "4" || e.raw.len() != n * n * 4 {
            bail!("heights {k:?}: want 1 band of f32, got {} / type {}", e.bands, e.dtype);
        }
        for (v, b) in h.iter_mut().zip(e.raw.as_chunks::<4>().0) {
            let x = f32::from_le_bytes(*b);
            if v.is_nan() && x > -32767.0 {
                *v = x;
            }
        }
    }
    let img = RgbImage::from_fn(n as u32, n as u32, |x, y| {
        let m = h[y as usize * n + x as usize];
        let m = if m.is_nan() { 0.0 } else { f64::from(m) };
        let v = (SEA_LEVEL_RAW + m * HEIGHT_SCALE).round().clamp(0.0, 65535.0) as u16;
        image::Rgb([(v >> 8) as u8, (v & 0xff) as u8, 0])
    });
    img.save(out.join(format!("L{}/h_{}_{}.png", k.0, k.1, k.2)))?;
    Ok(())
}

/// A VRT over `files` (none: None), the area outside them no data.
fn vrt(files: &[PathBuf], path: &Path, nodata: &str) -> Result<Option<String>> {
    if files.is_empty() {
        return Ok(None);
    }
    let mut a = vec!["-q", "-overwrite", "-resolution", "highest", "-vrtnodata", nodata, utf8(path)?];
    for p in files {
        a.push(utf8(p)?);
    }
    gdal("gdalbuildvrt", &a)?;
    Ok(Some(utf8(path)?.to_string()))
}

/// `meta.json` as `terrain::theatre` writes it, root and height level 6.
fn write_meta(f: &Frame, out: &Path) -> Result<()> {
    let mut nodes = serde_json::Map::new();
    for l in 0..=LEVEL {
        let v: Vec<[u32; 2]> = written(out, l)?.into_iter().map(|k| [k.1, k.2]).collect();
        nodes.insert(l.to_string(), serde_json::json!(v));
    }
    let meta = serde_json::json!({
        "theatre": [0, 0, f.w, f.h],
        "node_pixels": NODE_PIXELS,
        "height_level": LEVEL,
        "height_levels": [LEVEL],
        "root_level": LEVEL,
        "nodes": nodes,
        "units_to_metres": 1.0,
        "x_shift": f.e0,
        "y_shift": f.n1,
        "sea_level_raw": SEA_LEVEL_RAW,
        "height_scale": HEIGHT_SCALE,
        "crs": "EPSG:32636",
        "roads": road_layers(),
        "attribution": [super::ATTRIBUTION[0], super::ATTRIBUTION[1],
            "© OpenStreetMap contributors (openstreetmap.org/copyright), roads: Geofabrik extracts of 2026-01-01 (Iran, Iraq)"],
        "notice": super::DEM_LIABILITY,
        "built_from": stamp(),
    });
    std::fs::write(out.join("meta.json"), serde_json::to_string(&meta)?)?;
    Ok(())
}

/// `iaf-sim terrain-iran`: see the module doc. Up to date (nothing read, nothing fetched) when `meta.json` was built
/// from the same [`stamp`]; else resumable (finished units are marked in `<out>/.work`, removed at the end).
pub fn terrain(assets: &Path, threads: usize, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let out = assets.join(THEATRE);
    if built(&out) {
        log!(pr, "{}: up to date", out.display());
        return Ok(());
    }
    // A new ground makes the parts made from it again (the buildings' colours, the surface's heights).
    let fresh = !ground_built(&out);
    if fresh {
        ground(assets, threads, pr, cancel)?;
    } else {
        log!(pr, "{}: the ground is up to date", out.display());
    }
    if fresh || !buildings_built(&out) {
        buildings(assets, pr, cancel)?;
    }
    // From the tree's own heights: nothing read from the sources, nothing fetched.
    if fresh || !surface_built(&out) {
        surface(&out, pr, cancel)?;
    }
    if fresh || !main_roads_built(&out) {
        main_roads(assets, pr, cancel)?;
    }
    // From the tree's own colour nodes and surface types: nothing read from the sources, nothing fetched. The overview
    // after it (its stamp holds the sea's).
    let sea = fresh || !sea_built(&out);
    if sea {
        sea_fill(&out, threads, pr, cancel)?;
    }
    if sea || !overview_built(&out) {
        overview(&out, threads, pr, cancel)?;
    }
    // From the extracts on disk: nothing fetched.
    if fresh || !places_built(&out) {
        places(assets, &out, pr)?;
    }
    Ok(())
}

/// The ground: heights, colour and roads (`terrain`).
fn ground(assets: &Path, threads: usize, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let t0 = std::time::Instant::now();
    let out = assets.join(THEATRE);
    let f = Frame::new(BOX)?;
    let work = out.join(".work");
    std::fs::create_dir_all(&work)?;
    for l in 0..=LEVEL {
        std::fs::create_dir_all(out.join(format!("L{l}")))?;
    }
    for f in ["meta.json", super::PACKAGE_MARK] {
        let _ = std::fs::remove_file(out.join(f));
    }
    let area = Area::new(&f);
    let src = Sources::new(&f, &area)?;
    log!(
        pr,
        "iran: {} level-6 nodes ({} at full detail in {} level-5 nodes), {} cells read",
        area.nodes.len(),
        area.nodes.iter().filter(|k| children(**k).iter().any(|c| area.full.contains(c))).count(),
        area.full.len(),
        src.s2.len()
    );

    // The heights' sources, 3 cells at once.
    let (dem_cache, s2_cache) = (assets.join(crate::imagery_run::DEM_CACHE), assets.join(crate::imagery_run::S2_CACHE));
    std::fs::create_dir_all(&dem_cache)?;
    let cells: Vec<((i32, i32), Tier)> = src.dem.iter().map(|(c, t)| (*c, *t)).collect();
    let got = std::sync::Mutex::new(BTreeMap::new());
    par(&cells, 3, cancel, |&(c, t)| {
        let (d, mb) = dem(&dem_cache, c, t)?;
        if mb > 0.0 {
            log!(pr, "  DEM {c:?}: {d:?}, fetched {mb:.1} MB");
        }
        got.lock().unwrap().insert(c, d);
        Ok(())
    })?;
    let got = got.into_inner().unwrap();
    // The three kinds of source, in their order (the first with data wins): file, VRT and resampling.
    let kind = |d: &Dem| match d {
        Dem::Fine(_) => Some(0),
        Dem::Coarse(_) => Some(1),
        Dem::Glo90(_) => Some(2),
        Dem::Sea => None,
    };
    let path = |d: &Dem| match d {
        Dem::Fine(p) | Dem::Coarse(p) | Dem::Glo90(p) => Some(p.clone()),
        Dem::Sea => None,
    };
    let mut groups = Vec::new();
    for (g, (name, rs)) in
        [("dem30.vrt", "average"), ("dem60.vrt", "bilinear"), ("dem90.vrt", "bilinear")].iter().enumerate()
    {
        let files: Vec<PathBuf> = got.values().filter(|d| kind(d) == Some(g)).filter_map(path).collect();
        groups.push((files.len(), vrt(&files, &work.join(name), "-32768")?.map(|v| (v, *rs))));
    }
    log!(
        pr,
        "heights: {} whole GLO-30 tiles, {} 60 m overviews, {} GLO-90 tiles, {} open-sea cells",
        groups[0].0,
        groups[1].0,
        groups[2].0,
        got.values().filter(|d| **d == Dem::Sea).count()
    );
    units("iran_heights", &area.nodes, &work, threads, pr, cancel, |k| {
        // Only the kinds of source the node's cells have.
        let kinds: BTreeSet<usize> = cells_of(&f, k)?.iter().filter_map(|(c, _)| got.get(c).and_then(kind)).collect();
        let mine: Vec<(String, &str)> = kinds.iter().filter_map(|&g| groups[g].1.clone()).collect();
        heights_node(&f, k, &mine, &work, &out)
    })?;

    // The colour's sources: the WorldCover windows, 3 at once.
    let tiles = list_tiles(
        &s2_cache,
        BUCKET,
        src.s2.keys().map(|c| c.1).min().unwrap_or(0),
        src.s2.keys().map(|c| c.1).max().unwrap_or(0),
    )?;
    let mut jobs = Vec::new();
    for (&c, w) in &src.s2 {
        let n = s2_name(c);
        if !tiles.contains_key(&n) {
            continue;
        }
        for (level, win) in w.iter().enumerate() {
            if let Some(win) = win {
                jobs.push((n.clone(), level as u32, *win));
            }
        }
    }
    let cut_now = std::sync::atomic::AtomicUsize::new(0);
    par(&jobs, 3, cancel, |(n, level, w)| {
        if cut(&s2_cache, n, *level, *w)? {
            let p = extract(&s2_cache, n, *level);
            log!(pr, "  {n}: {} m extract cut, {:.0} MB", 20 << level, std::fs::metadata(&p)?.len() as f64 / 1e6);
            cut_now.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        }
        Ok(())
    })?;
    log!(pr, "sentinel-2: {} extracts, {} cut now", jobs.len(), cut_now.into_inner());
    // The 40 m extracts first: the 20 m ones over them win.
    let mut files: Vec<PathBuf> = jobs.iter().filter(|j| j.1 == 1).map(|j| extract(&s2_cache, &j.0, 1)).collect();
    files.extend(jobs.iter().filter(|j| j.1 == 0).map(|j| extract(&s2_cache, &j.0, 0)));
    let s2 = vrt(&files, &work.join("s2.vrt"), "0")?.context("no WorldCover tile in the area")?;
    let fine_of = |k: &Key| children(*k).iter().filter(|c| area.full.contains(c)).count();
    let coarse_units: Vec<Key> = area.nodes.iter().copied().filter(|k| fine_of(k) < 4).collect();
    let fine_units: Vec<Key> = area.nodes.iter().copied().filter(|k| fine_of(k) > 0).collect();
    units("iran_64m", &coarse_units, &work, threads, pr, cancel, |k| {
        sentinel_unit((s2.as_str(), None), &f, k, LEVEL, &|_| true, &work, &out)
    })?;
    units("iran_32m", &fine_units, &work, threads, pr, cancel, |k| {
        sentinel_unit((s2.as_str(), None), &f, k, LEVEL - 1, &|c| area.full.contains(&c), &work, &out)
    })?;
    // The level-6 nodes over full-detail ground from their children (a missing child: the node's own 64 m colour).
    parents(&out, LEVEL, Some(LEVEL), None, threads, cancel)?;
    check(cancel)?;

    // The roads of the target areas, in today's road frame.
    let roads_src = assets.join("source/roads");
    thirdparty::fetch_files(&[IRAN_OSM, IRAQ_OSM], &roads_src, pr, cancel)?;
    let inputs = [(&IRAN_OSM, roads_src.join(IRAN_OSM.file)), (&IRAQ_OSM, roads_src.join(IRAQ_OSM.file))];
    let t = super::BOX;
    let frame = iaf_avionics::frame::Frame { x_shift: t[0], y_shift: t[3], m_per_unit: 1.0, node_pixels: 1024.0 };
    let open = |_: [f64; 2]| true;
    for (name, geo) in ROAD_AREAS {
        let target = roads::Target {
            out: out.join("roads").join(name),
            frame,
            box_geo: geo,
            to_engine: &utm36n,
            open: &open,
            made: format!("iran {VERSION} {name}"),
            // The main roads are `MAIN_ROADS`' (`main_roads`).
            main: false,
            blocks: true,
        };
        roads::make(&target, &inputs, pr, cancel)?;
    }

    write_meta(&f, &out)?;
    std::fs::remove_dir_all(&work)?;
    let bytes = dir_bytes(&out);
    log!(
        pr,
        "terrain-iran done in {}: {:.0} MB -> {}",
        crate::progress::duration(t0.elapsed()),
        bytes as f64 / 1e6,
        out.display()
    );
    Ok(())
}

fn dir_bytes(p: &Path) -> u64 {
    std::fs::read_dir(p)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| {
            let p = e.path();
            if p.is_dir() { dir_bytes(&p) } else { e.metadata().map_or(0, |m| m.len()) }
        })
        .sum()
}

/// The buildings' folder in the tree: the target areas' buildings (`buildings`).
pub const BUILDINGS: &str = "scenery";
/// The buildings' rules: raised by a change that must make them again (part of `buildings_stamp`).
const BUILDINGS_VERSION: u32 = 2;

/// What the buildings are made from (their `manifest.json` "made_from"): their rules, the scenery's generator, the
/// extracts, the Microsoft footprints and the areas. Nothing of the machine: buildings made elsewhere and copied in are
/// up to date here.
pub fn buildings_stamp() -> serde_json::Value {
    serde_json::json!({ "version": BUILDINGS_VERSION, "generator": scenery::GENERATOR,
        "osm": [IRAN_OSM.sha256, IRAQ_OSM.sha256], "ms": MS.iter().map(|d| d.sha256).collect::<Vec<_>>(),
        "areas": ROAD_AREAS.map(|a| a.0) })
}

/// The target areas' buildings (modern-iaf/docs/scenery.md §10): OpenStreetMap's, then Microsoft's footprints where
/// OpenStreetMap has none, by the theatre's scenery code (`scenery::build_cell`), one cell per level-1 node in today's
/// frame (`converted/terrain/israel/scenery`'s keys, so a key may be negative: north of today's theatre), into
/// `scenery/L1/s_<i>_<j>.bin` with their list in `scenery/theatre.json` ("israel", as the theatre's own). GHS-BUILT-H
/// has no tile here and Microsoft's footprints over Iran and Iraq carry no height, so a building without a height or
/// levels tag takes `scenery::default_height`. Its roof and walls take the tree's colour under it (32 m, else 64 m).
/// The OpenStreetMap trees mapped one by one come with them; no canopy.
fn buildings(assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let t0 = std::time::Instant::now();
    let tree = assets.join(THEATRE);
    let out = tree.join(BUILDINGS);
    if out.exists() {
        std::fs::remove_dir_all(&out)?;
    }
    std::fs::create_dir_all(out.join("L1"))?;
    let work = out.join(".work");
    std::fs::create_dir_all(&work)?;
    let roads_src = assets.join("source/roads");
    thirdparty::fetch_files(&[IRAN_OSM, IRAQ_OSM], &roads_src, pr, cancel)?;
    let ms_src = assets.join(MS_DIR);
    thirdparty::fetch_files(&MS, &ms_src, pr, cancel)?;
    let files: Vec<PathBuf> = [roads_src.join(IRAN_OSM.file), roads_src.join(IRAQ_OSM.file)]
        .into_iter()
        .chain(MS.iter().map(|d| ms_src.join(d.file)))
        .collect();
    // Built in today's frame moved north by whole level-1 nodes to the tree's north edge (every key positive), written
    // in today's.
    let today = super::BOX;
    let span = 2048.0;
    let dj = -((BOX[3] - today[3]) / span).ceil() as i64;
    let own = iaf_avionics::frame::Frame {
        x_shift: today[0],
        y_shift: today[3] - dj as f64 * span,
        m_per_unit: 1.0,
        node_pixels: 1024.0,
    };
    let di = 0;
    let mut keys = BTreeSet::new();
    for (_, g) in ROAD_AREAS {
        let c = [[g[0], g[1]], [g[2], g[1]], [g[0], g[3]], [g[2], g[3]], [(g[0] + g[2]) / 2.0, g[1]]].map(|p| {
            let u = utm36n(p[0], p[1]);
            own.units(u[0], u[1])
        });
        let (lo, hi) = c.iter().fold(([f64::MAX; 2], [f64::MIN; 2]), |(lo, hi), p| {
            ([lo[0].min(p[0]), lo[1].min(p[1])], [hi[0].max(p[0]), hi[1].max(p[1])])
        });
        for i in (lo[0] / span).floor() as u32..=(hi[0] / span) as u32 {
            for j in (lo[1] / span).floor() as u32..=(hi[1] / span) as u32 {
                keys.insert((i, j));
            }
        }
    }
    let keys: Vec<(u32, u32)> = keys.into_iter().collect();
    log!(pr, "buildings: {} level-1 nodes over the target areas", keys.len());
    let kinds = scenery::Kinds { buildings: false, trees: false };
    let src = scenery::sources(own, (&keys, &|_| true), kinds, &files, &work, pr, cancel)?;
    let geos: std::collections::HashMap<(u32, u32), [f64; 4]> = keys.iter().copied().zip(src.node_geos).collect();
    let blocks = scenery::Blocks { nodes: &src.nodes, geos: &geos, chm: None, work: &work, out: &out };
    let open = |_: [f64; 2]| true;
    let none = |_: [f64; 2]| None;
    let warp = |lon: f64, lat: f64| src.warp.at(lon, lat);
    // The roofs' and walls' colour: the tree's colour node under the footprint, 32 m where there is one, else 64 m.
    let f = Frame::new(BOX)?;
    let colour = |p: [f64; 2]| -> Option<(u32, u32, u32)> {
        let t = [p[0] - f.e0, f.n1 - p[1]];
        [LEVEL - 1, LEVEL]
            .into_iter()
            .map(|l| (l, (t[0] / f64::from(NODE_PIXELS << l)) as u32, (t[1] / f64::from(NODE_PIXELS << l)) as u32))
            .find(|k| tree.join(format!("L{}/c_{}_{}.jpg", k.0, k.1, k.2)).is_file())
    };
    let cells = |images: &mut std::collections::HashMap<(u32, u32, u32), Option<RgbImage>>,
                 node: scenery::NodeIn|
     -> Result<(iaf_avionics::scenery::Cell, iaf_avionics::scenery::Cell)> {
        for b in node.osm.iter().chain(&node.ms) {
            if let Some(k) = colour(scenery::centroid(&b.pts)) {
                images.entry(k).or_insert_with(|| {
                    image::open(tree.join(format!("L{}/c_{}_{}.jpg", k.0, k.1, k.2))).ok().map(|m| m.to_rgb8())
                });
            }
        }
        let roof = |pts: &[[f64; 2]]| {
            let Some(k) = colour(scenery::centroid(pts)) else { return ([0; 3], [0; 3]) };
            let Some(Some(img)) = images.get(&k) else { return ([0; 3], [0; 3]) };
            let px = f64::from(1u32 << k.0);
            let o = [f.e0 + f64::from(k.1 * (NODE_PIXELS << k.0)), f.n1 - f64::from(k.2 * (NODE_PIXELS << k.0))];
            let q: Vec<[f64; 2]> = pts.iter().map(|p| [(p[0] - o[0]) / px, (o[1] - p[1]) / px]).collect();
            // The walls: the ring one texel wide around the footprint (the theatre's is 2 m of its 2 m photo).
            (scenery::median_ring(img, &q, 1.0), scenery::median_inside(img, &q))
        };
        let env = scenery::Env { open: &open, clears: &[], built_height: &none, roof: &roof, warp: &warp };
        Ok((scenery::build_cell(&node, &env), iaf_avionics::scenery::Cell::default()))
    };
    let written = scenery::write_blocks(&blocks, |_| scenery::THEATRE_CANOPY_STEP, cells, pr, cancel)?;
    // Today's keys.
    let (mut list, mut count, mut osm, mut trees) = (Vec::new(), 0, 0, 0);
    for (k, nb, no, nt, _, _) in written {
        if nb + nt == 0 {
            continue;
        }
        let (i, j) = (i64::from(k.0) + di, i64::from(k.1) + dj);
        let l1 = out.join("L1");
        std::fs::rename(l1.join(format!("s_{}_{}.bin", k.0, k.1)), l1.join(format!("s_{i}_{j}.bin.new")))?;
        list.push([i, j]);
        (count, osm, trees) = (count + nb, osm + no, trees + nt);
    }
    // Renamed in two passes: a key of one frame may be another's.
    for [i, j] in &list {
        let l1 = out.join("L1");
        std::fs::rename(l1.join(format!("s_{i}_{j}.bin.new")), l1.join(format!("s_{i}_{j}.bin")))?;
    }
    std::fs::write(out.join("theatre.json"), serde_json::to_string(&serde_json::json!({ "israel": list }))? + "\n")?;
    let _ = std::fs::remove_dir_all(&work);
    let manifest = serde_json::json!({
        "name": "scenery",
        "made_from": buildings_stamp(),
        "frame": "EPSG:32636",
        "attribution": ["© OpenStreetMap contributors (openstreetmap.org/copyright), Geofabrik extracts of 2026-01-01 (Iran, Iraq)",
            "Microsoft Global ML Building Footprints (CDLA-Permissive-2.0), github.com/microsoft/GlobalMLBuildingFootprints"],
        "licence": "OpenStreetMap: ODbL 1.0; Microsoft footprints: CDLA-Permissive-2.0",
        "cells": list.len(),
        "buildings": count,
        "osm": osm,
        "trees": trees,
    });
    std::fs::write(out.join("manifest.json"), serde_json::to_string(&manifest)? + "\n")?;
    log!(
        pr,
        "buildings: {} cells, {count} buildings ({osm} from OpenStreetMap) and {trees} mapped trees in {}: {:.0} MB",
        list.len(),
        crate::progress::duration(t0.elapsed()),
        dir_bytes(&out) as f64 / 1e6
    );
    Ok(())
}

/// The tree's surface types (terraintype.dat's format, docs/formats/ptt.md "Terrain types"): its water, which
/// `IafSurface.add` reads outside today's theatre (modern-iaf/docs/terrain.md §18.6).
pub const SURFACE: &str = "terraintype.dat";
/// What the surface types were made from, beside them.
pub const SURFACE_MADE: &str = "terraintype.json";
/// The surface types' rules: raised by a change that must make them again (part of `surface_stamp`).
const SURFACE_VERSION: u32 = 1;
/// The water grid's cell (m): every second texel of the tree's 64 m height grid. At 64 m the shores' steps make about
/// 2.5 million tree nodes, and the reader stops at a million (iaf_formats::terrain_types).
const WATER_M: f64 = 128.0;
/// The height texels a water cell steps.
const WATER_STEP: u32 = 2;
/// The least body of water (cells of WATER_M): 1 km² (inferred: GLO-30 makes its water bodies flat, a few flat cells
/// together are not one).
const WATER_MIN_CELLS: usize = 61;
/// The water grid's cell states while it is made (0 land, 2 inland water, 4 sea once made).
const FLAT: u8 = 1;
const VISIT: u8 = 3;
const NO_DATA: u8 = 255;

/// What the surface types are made from (`terraintype.json` "made_from"): their rules. Made again with a new ground.
pub fn surface_stamp() -> serde_json::Value {
    serde_json::json!({ "version": SURFACE_VERSION, "cell_m": WATER_M, "min_cells": WATER_MIN_CELLS })
}

/// The tree's surface types were made from what [`surface_stamp`] says.
pub fn surface_built(out: &Path) -> bool {
    json_at(&out.join(SURFACE_MADE))["made_from"] == surface_stamp() && out.join(SURFACE).is_file()
}

/// A level-6 height node (1025² texels, the neighbours' first row and column included) → its cells of WATER_M (every
/// WATER_STEP-th texel), true where the cell's height equals a neighbour cell's on each axis: the DEM's flattened water
/// (GLO-30 edits every water body to one height, terrain.md §11).
fn flat_cells(img: &RgbImage) -> Vec<bool> {
    let (n, s) = (NODE_PIXELS / WATER_STEP, WATER_STEP);
    let raw = |x: u32, y: u32| {
        let p = img.get_pixel(x * s, y * s);
        u16::from(p[0]) << 8 | u16::from(p[1])
    };
    (0..n * n)
        .map(|k| {
            let (x, y) = (k % n, k / n);
            let v = raw(x, y);
            let across = raw(x + 1, y) == v || (x > 0 && raw(x - 1, y) == v);
            let down = raw(x, y + 1) == v || (y > 0 && raw(x, y - 1) == v);
            across && down
        })
        .collect()
}

/// The water of an `nx` × `ny` grid of FLAT, 0 and NO_DATA cells: a body of at least `min` flat cells joined by their
/// sides is SEA when it touches a cell without data or the grid's edge (it goes on past the built nodes: the Caspian,
/// the Mediterranean), else INLAND_WATER; the rest, and the cells without data, land (0). Returns the bodies kept.
fn water_cells(nx: usize, ny: usize, cells: &mut [u8], min: usize) -> usize {
    use iaf_formats::terrain_types::{INLAND_WATER, SEA};
    let mut bodies = 0;
    let mut body: Vec<u32> = Vec::new();
    for s in 0..nx * ny {
        if cells[s] != FLAT {
            continue;
        }
        body.clear();
        body.push(s as u32);
        cells[s] = VISIT;
        let (mut q, mut open) = (0, false);
        while q < body.len() {
            let k = body[q] as usize;
            q += 1;
            let (i, j) = (k % nx, k / nx);
            open |= i == 0 || j == 0 || i + 1 == nx || j + 1 == ny;
            let near = [(i > 0).then(|| k - 1), (i + 1 < nx).then(|| k + 1), (j > 0).then(|| k - nx)];
            for m in near.into_iter().chain([(j + 1 < ny).then(|| k + nx)]).flatten() {
                match cells[m] {
                    FLAT => {
                        cells[m] = VISIT;
                        body.push(m as u32);
                    }
                    NO_DATA => open = true,
                    _ => {}
                }
            }
        }
        let f = match (body.len() >= min, open) {
            (false, _) => 0,
            (true, true) => SEA as u8,
            (true, false) => INLAND_WATER as u8,
        };
        bodies += usize::from(f != 0);
        for &k in &body {
            cells[k as usize] = f;
        }
    }
    for c in cells.iter_mut().filter(|c| **c == NO_DATA) {
        *c = 0;
    }
    bodies
}

/// The box's WATER_M grid (nx, ny, cells from the north-west corner, rows south): FLAT, 0, or NO_DATA outside the
/// tree's level-6 height nodes.
fn flat_grid(out: &Path, cancel: &AtomicBool) -> Result<(usize, usize, Vec<u8>)> {
    let (nx, ny) = (((BOX[2] - BOX[0]) / WATER_M) as usize, ((BOX[3] - BOX[1]) / WATER_M) as usize);
    let n = (NODE_PIXELS / WATER_STEP) as usize;
    let mut cells = vec![NO_DATA; nx * ny];
    for k in written(out, LEVEL)? {
        check(cancel)?;
        let p = out.join(format!("L{}/h_{}_{}.png", k.0, k.1, k.2));
        let img = image::open(&p).with_context(|| p.display().to_string())?.to_rgb8();
        let (i0, j0) = (k.1 as usize * n, k.2 as usize * n);
        for (q, f) in flat_cells(&img).into_iter().enumerate() {
            cells[(j0 + q / n) * nx + i0 + q % n] = if f { FLAT } else { 0 };
        }
    }
    Ok((nx, ny, cells))
}

/// terraintype.dat's bytes (iaf_formats::terrain_types: pre-order, the east or north child first) of a quadtree over
/// `cells` (`nx` × `ny` of `cell` m from the world point `nw`, rows south: 0 land, else the flag): a power-of-two
/// square from `nw`, each block one leaf when its cells are one value (outside the grid: land), else split across
/// its longer side. The theatre's writer (`sim_bases::terraintype`) splits the 64 m grid at halves of any size; here a
/// block of cells always splits on a cell edge.
fn quadtree(nx: usize, ny: usize, cells: &[u8], nw: [f64; 2], cell: f64) -> Vec<u8> {
    const LAND: i32 = 0x1;
    let at = |i: usize, j: usize| if i < nx && j < ny { cells[j * nx + i] } else { 0 };
    let uniform = |i0: usize, j0: usize, w: usize, h: usize| {
        let f = at(i0, j0);
        if i0 >= nx || j0 >= ny {
            return Some(0);
        }
        (j0..j0 + h).all(|j| (i0..i0 + w).all(|i| at(i, j) == f)).then_some(f)
    };
    let put = |out: &mut Vec<u8>, v: [i32; 4]| v.iter().for_each(|x| out.extend(x.to_le_bytes()));
    // The lookup shifts world metres by (+0x151, −0x19a): child0 is west of x, or south of y.
    let split = |out: &mut Vec<u8>, p: [f64; 3]| {
        put(out, [0, 0, 1, 1]);
        [p[0], p[1], p[2], 0.0].iter().for_each(|x| out.extend(x.to_le_bytes()));
    };
    let mut out = Vec::new();
    let mut side = 1;
    while side < nx.max(ny) {
        side *= 2;
    }
    let mut stack = vec![[0, 0, side, side]];
    while let Some([i0, j0, w, h]) = stack.pop() {
        if let Some(f) = uniform(i0, j0, w, h) {
            put(&mut out, [0, if f == 0 { LAND } else { i32::from(f) }, 0, 0]);
        } else if w >= h {
            let m = w / 2;
            split(&mut out, [1.0, 0.0, nw[0] + (i0 + m) as f64 * cell + 337.0]);
            // The east half's subtree is written first (popped first), then the west half's.
            stack.push([i0, j0, m, h]);
            stack.push([i0 + m, j0, w - m, h]);
        } else {
            let m = h / 2;
            split(&mut out, [0.0, 1.0, nw[1] - (j0 + m) as f64 * cell - 410.0]);
            // The north half (rows j0..j0 + m) first, then the south half.
            stack.push([i0, j0 + m, w, h - m]);
            stack.push([i0, j0, w, m]);
        }
    }
    out
}

/// The tree's surface types (`SURFACE`) from its own height nodes: the water as [`water_cells`] finds it on the
/// WATER_M grid of the box, as a [`quadtree`]. The rest of the box is land.
fn surface(out: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let t0 = std::time::Instant::now();
    let (nx, ny, mut cells) = flat_grid(out, cancel)?;
    let bodies = water_cells(nx, ny, &mut cells, WATER_MIN_CELLS);
    let water = cells.iter().filter(|&&c| c != 0).count();
    let bytes = quadtree(nx, ny, &cells, [BOX[0], BOX[3]], WATER_M);
    // The reader's own limit (a million nodes) holds.
    iaf_formats::terrain_types::TerrainTypes::parse(&bytes).map_err(|e| anyhow::anyhow!("{SURFACE}: {e:?}"))?;
    std::fs::write(out.join(SURFACE), &bytes)?;
    let made = serde_json::json!({ "made_from": surface_stamp(), "bodies": bodies,
        "water_km2": (water as f64 * WATER_M * WATER_M / 1e6).round() });
    std::fs::write(out.join(SURFACE_MADE), made.to_string() + "\n")?;
    log!(
        pr,
        "surface: {bodies} bodies of water, {:.0} km², {:.1} MB in {}",
        water as f64 * WATER_M * WATER_M / 1e6,
        bytes.len() as f64 / 1e6,
        crate::progress::duration(t0.elapsed())
    );
    Ok(())
}

/// The main roads' layer (`main.bin` alone): motorway to secondary over [`MAIN_ROADS_BOX`], whole across the target
/// areas' edges, so a route from one area into the next stays on the road (modern-iaf/docs/terrain.md §18.2).
pub const MAIN_ROADS: &str = "roads/main";
/// The main roads' box (lon / lat): the target areas' and the ground between them.
pub const MAIN_ROADS_BOX: [f64; 4] = [45.0, 32.0, 52.0, 39.0];
/// The main roads' rules: raised by a change that must make them again (part of `main_roads_stamp`).
const MAIN_ROADS_VERSION: u32 = 1;

/// The tree's road layers, as its `meta.json` "roads" lists them: the target areas' and the main roads.
pub fn road_layers() -> Vec<String> {
    ROAD_AREAS.iter().map(|a| format!("roads/{}", a.0)).chain([MAIN_ROADS.to_string()]).collect()
}

/// What the main roads are made from (their manifest's "made_from"): their rules, box and the extracts.
pub fn main_roads_stamp() -> String {
    serde_json::json!({ "version": MAIN_ROADS_VERSION, "box": MAIN_ROADS_BOX,
        "osm": [IRAN_OSM.sha256, IRAQ_OSM.sha256] })
    .to_string()
}

/// The tree's main roads were made from what [`main_roads_stamp`] says, and its `meta.json` lists them (a run stopped
/// between the two makes them again).
pub fn main_roads_built(out: &Path) -> bool {
    roads::up_to_date(&out.join(MAIN_ROADS), &main_roads_stamp())
        && json_at(&out.join("meta.json"))["roads"] == serde_json::json!(road_layers())
}

/// The main roads' layer from the extracts (kept in `assets/source/roads`; fetched only when missing), listed in
/// `meta.json` "roads"; the target areas' own `main.bin` of a tree built before it removed (the layer holds their
/// main roads).
fn main_roads(assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let out = assets.join(THEATRE);
    let roads_src = assets.join("source/roads");
    thirdparty::fetch_files(&[IRAN_OSM, IRAQ_OSM], &roads_src, pr, cancel)?;
    let inputs = [(&IRAN_OSM, roads_src.join(IRAN_OSM.file)), (&IRAQ_OSM, roads_src.join(IRAQ_OSM.file))];
    let t = super::BOX;
    let frame = iaf_avionics::frame::Frame { x_shift: t[0], y_shift: t[3], m_per_unit: 1.0, node_pixels: 1024.0 };
    let open = |_: [f64; 2]| true;
    let target = roads::Target {
        out: out.join(MAIN_ROADS),
        frame,
        box_geo: MAIN_ROADS_BOX,
        to_engine: &utm36n,
        open: &open,
        made: main_roads_stamp(),
        main: true,
        blocks: false,
    };
    roads::make(&target, &inputs, pr, cancel)?;
    for (name, _) in ROAD_AREAS {
        let _ = std::fs::remove_file(out.join("roads").join(name).join("main.bin"));
    }
    let meta_path = out.join("meta.json");
    let mut meta = json_at(&meta_path);
    if meta.is_object() && meta["roads"] != serde_json::json!(road_layers()) {
        meta["roads"] = serde_json::json!(road_layers());
        std::fs::write(&meta_path, serde_json::to_string(&meta)?)?;
    }
    Ok(())
}

/// The open sea's fill: what it was made from, beside the tree's `meta.json`.
pub const SEA_MADE: &str = "sea.json";
/// The sea fill's rules (part of `sea_stamp`). A filled node no longer holds the generated colour, so raising it fills
/// nothing again: a new fill needs a new ground (`iaf-sim terrain-iran` from the sources).
const SEA_VERSION: u32 = 2;
/// The fill's brightness spread at most (inferred: the real sea beside the gap spreads a few per cent).
const SEA_SPREAD_MAX: f64 = 0.12;
/// The sea fill's grid (m): 16 level-6 pixels.
const SEA_CELL: f64 = 1024.0;
/// A pixel this near the generated sea colour (each channel, JPEG's noise) is the generated sea.
const SEA_NOISE: u8 = 6;
/// The noise's wavelengths (m), coarse to fine, and each octave's share of the one before (inferred: the real sea's
/// mottling around the gap, a few hundred metres to tens of kilometres).
const SEA_WAVES: [f64; 7] = [16_384.0, 8192.0, 4096.0, 2048.0, 1024.0, 512.0, 256.0];
const SEA_GAIN: f64 = 0.65;
/// The real sea's mottling is measured about its mean over this many cells each way (16 km: the longest wave).
const SEA_WIDE: usize = 8;
/// The least gap (cells, 1 km² each): a solid patch of the generated colour this large is no real sea (inferred from
/// the sea beside the Caspian's gap, near the colour in patches of a few cells).
const SEA_GAP_MIN: usize = 256;

/// What the sea fill is made from: its rules.
pub fn sea_stamp() -> serde_json::Value {
    serde_json::json!({ "version": SEA_VERSION, "cell_m": SEA_CELL, "noise": SEA_NOISE, "waves": SEA_WAVES,
        "gain": SEA_GAIN, "spread_max": SEA_SPREAD_MAX, "gap_min": SEA_GAP_MIN })
}

/// The tree's open sea was filled by what [`sea_stamp`] says.
pub fn sea_built(out: &Path) -> bool {
    json_at(&out.join(SEA_MADE))["made_from"] == sea_stamp()
}

fn is_sea_colour(p: &image::Rgb<u8>) -> bool {
    p.0.iter().zip(super::SEA).all(|(&v, s)| v.abs_diff(s) <= SEA_NOISE)
}

/// Value noise on a lattice of `w` m (a hash of the lattice point), smooth between: −1 to 1.
fn lattice_noise(e: f64, n: f64, w: f64, seed: u64) -> f64 {
    let (x, y) = (e / w, n / w);
    let (i, j) = (x.floor(), y.floor());
    let (fx, fy) = (x - i, y - j);
    let h = |a: f64, b: f64| {
        let mut v = (a as i64 as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15)
            ^ (b as i64 as u64).wrapping_mul(0xC2B2_AE3D_27D4_EB4F)
            ^ seed;
        v ^= v >> 31;
        v = v.wrapping_mul(0xBF58_476D_1CE4_E5B9);
        v ^= v >> 29;
        (v >> 11) as f64 / (1u64 << 53) as f64 * 2.0 - 1.0
    };
    let s = |t: f64| t * t * (3.0 - 2.0 * t);
    let (sx, sy) = (s(fx), s(fy));
    let top = h(i, j) + (h(i + 1.0, j) - h(i, j)) * sx;
    let bottom = h(i, j + 1.0) + (h(i + 1.0, j + 1.0) - h(i, j + 1.0)) * sx;
    top + (bottom - top) * sy
}

/// The sea's mottling at (e, n): the octaves of [`lattice_noise`] summed, about −1 to 1.
fn sea_noise(e: f64, n: f64) -> f64 {
    let (mut v, mut a, mut sum) = (0.0, 1.0, 0.0);
    for (k, w) in SEA_WAVES.iter().enumerate() {
        v += a * lattice_noise(e, n, *w, k as u64);
        sum += a;
        a *= SEA_GAIN;
    }
    v / sum
}

/// Fills the cells of weight below 1 from the coarser cells (push-pull): each cell's colour (weighted by how much of
/// it is real sea) mixed with its parent's where its weight falls short. `c` holds colour · weight.
fn push_pull(w: usize, h: usize, c: &mut [[f64; 3]], wt: &mut [f64]) {
    if w <= 1 && h <= 1 {
        if wt[0] > 0.0 {
            c[0] = c[0].map(|v| v / wt[0]);
            wt[0] = 1.0;
        }
        return;
    }
    let (pw, ph) = (w.div_ceil(2), h.div_ceil(2));
    let (mut pc, mut pwt) = (vec![[0.0; 3]; pw * ph], vec![0.0; pw * ph]);
    for y in 0..h {
        for x in 0..w {
            let (i, p) = (y * w + x, (y / 2) * pw + x / 2);
            for k in 0..3 {
                pc[p][k] += c[i][k];
            }
            pwt[p] += wt[i];
        }
    }
    for p in 0..pw * ph {
        // A parent of four full cells counts as full: its colour the mean.
        let f = pwt[p].min(1.0) / pwt[p].max(1e-9);
        pc[p] = pc[p].map(|v| v * f);
        pwt[p] = pwt[p].min(1.0);
    }
    push_pull(pw, ph, &mut pc, &mut pwt);
    // The parents bilinear at the cell's centre: a nearest parent would leave squares of 2, 4, 8… cells in the gap.
    let up = |x: usize, y: usize| {
        let (u, v) = ((x as f64 + 0.5) / 2.0 - 0.5, (y as f64 + 0.5) / 2.0 - 0.5);
        let (u0, v0) = (u.floor().max(0.0), v.floor().max(0.0));
        let (fu, fv) = ((u - u0).clamp(0.0, 1.0), (v - v0).clamp(0.0, 1.0));
        let (u0, v0) = ((u0 as usize).min(pw - 1), (v0 as usize).min(ph - 1));
        let (u1, v1) = ((u0 + 1).min(pw - 1), (v0 + 1).min(ph - 1));
        let g = |a: usize, b: usize| pc[b * pw + a];
        [0, 1, 2].map(|k| {
            let top = g(u0, v0)[k] + (g(u1, v0)[k] - g(u0, v0)[k]) * fu;
            let bottom = g(u0, v1)[k] + (g(u1, v1)[k] - g(u0, v1)[k]) * fu;
            top + (bottom - top) * fv
        })
    };
    for y in 0..h {
        for x in 0..w {
            let i = y * w + x;
            let own = wt[i].min(1.0);
            let mean = if wt[i] > 0.0 { c[i].map(|v| v / wt[i]) } else { [0.0; 3] };
            let parent = if own < 1.0 { up(x, y) } else { [0.0; 3] };
            for k in 0..3 {
                c[i][k] = own * mean[k] + (1.0 - own) * parent[k];
            }
            wt[i] = 1.0;
        }
    }
}

/// The cells of `full` in 4-connected patches of SEA_GAP_MIN cells or more.
fn gap_core(w: usize, h: usize, full: impl Fn(usize) -> bool) -> Vec<bool> {
    let mut seen = vec![false; w * h];
    let mut core = vec![false; w * h];
    for start in 0..w * h {
        if seen[start] || !full(start) {
            continue;
        }
        seen[start] = true;
        let (mut patch, mut todo) = (vec![start], vec![start]);
        while let Some(i) = todo.pop() {
            let (x, y) = (i % w, i / w);
            let next = [
                (x > 0).then(|| i - 1),
                (x + 1 < w).then(|| i + 1),
                (y > 0).then(|| i - w),
                (y + 1 < h).then(|| i + w),
            ];
            for j in next.into_iter().flatten() {
                if !seen[j] && full(j) {
                    seen[j] = true;
                    patch.push(j);
                    todo.push(j);
                }
            }
        }
        if patch.len() >= SEA_GAP_MIN {
            for i in patch {
                core[i] = true;
            }
        }
    }
    core
}

/// The open sea where WorldCover has no tile (the generated sea colour, `super::SEA`) filled with the sea around it
/// (modern-iaf/docs/terrain.md §18.6): on a grid of SEA_CELL the real sea's mean colour (sea per the tree's surface
/// types), pushed into the gap (push-pull), and on each pixel of the gap that colour times the sea's own mottling
/// (`sea_noise`, as strong as the real sea's around the gap). Levels 5 and 6; a node without the colour is not
/// written. Nothing read from the sources, nothing fetched.
fn sea_fill(out: &Path, threads: usize, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    use std::sync::Mutex;
    let t0 = std::time::Instant::now();
    let f = Frame::new(BOX)?;
    let surface = iaf_formats::terrain_types::TerrainTypes::parse(&std::fs::read(out.join(SURFACE))?)
        .map_err(|e| anyhow::anyhow!("{SURFACE}: {e:?}"))?;
    let (gw, gh) = ((f64::from(f.w) / SEA_CELL) as usize, (f64::from(f.h) / SEA_CELL) as usize);
    let cell_of = |e: f64, n: f64| {
        let (x, y) = ((e - f.e0) / SEA_CELL, (f.n1 - n) / SEA_CELL);
        (x >= 0.0 && y >= 0.0 && (x as usize) < gw && (y as usize) < gh).then(|| y as usize * gw + x as usize)
    };
    // Per cell: the real sea's colour sum and pixel count, the generated sea's pixel count; and the luminance ratios'
    // squares of the real sea next to the gap (its mottling).
    let grid = Mutex::new((vec![[0.0f64; 3]; gw * gh], vec![0.0f64; gw * gh], vec![0u32; gw * gh]));
    let nodes: Vec<Key> = written(out, LEVEL)?.into_iter().collect();
    par(&nodes, threads, cancel, |&k| {
        let img = image::open(super::colour_path(out, k))?.to_rgb8();
        let r = f.utm(k);
        let step = (r[2] - r[0]) / f64::from(NODE_PIXELS);
        // The node's own window of the grid (NW cells a side).
        let nw = (super::span(LEVEL) / SEA_CELL) as usize;
        let (i0, j0) = (((r[0] - f.e0) / SEA_CELL) as usize, ((f.n1 - r[3]) / SEA_CELL) as usize);
        let (mut c, mut wt, mut gap) = (vec![[0.0; 3]; nw * nw], vec![0.0; nw * nw], vec![0u32; nw * nw]);
        for (x, y, p) in img.enumerate_pixels() {
            let (e, n) = (r[0] + (f64::from(x) + 0.5) * step, r[3] - (f64::from(y) + 0.5) * step);
            if surface.at(e, n) != iaf_formats::terrain_types::SEA {
                continue;
            }
            let i = (y as usize * nw / NODE_PIXELS as usize) * nw + x as usize * nw / NODE_PIXELS as usize;
            if is_sea_colour(p) {
                gap[i] += 1;
            } else {
                for k in 0..3 {
                    c[i][k] += f64::from(p.0[k]);
                }
                wt[i] += 1.0;
            }
        }
        let mut g = grid.lock().unwrap();
        for v in 0..nw {
            for u in 0..nw {
                let (l, gi) = (v * nw + u, (j0 + v) * gw + i0 + u);
                if (i0 + u) < gw && (j0 + v) < gh && (wt[l] > 0.0 || gap[l] > 0) {
                    for k in 0..3 {
                        g.0[gi][k] += c[l][k];
                    }
                    g.1[gi] += wt[l];
                    g.2[gi] += gap[l];
                }
            }
        }
        Ok(())
    })?;
    let (mut c, mut wt, gap) = grid.into_inner().unwrap();
    let px_cell = (SEA_CELL / 64.0).powi(2);
    // The gap: a cell all but full of the colour, in a patch of such cells of SEA_GAP_MIN or more (the real sea is near
    // the colour in many places, never in a solid patch that large).
    let core = gap_core(gw, gh, |i| f64::from(gap[i]) >= px_cell * 0.9);
    if !core.contains(&true) {
        log!(pr, "sea: no gap in the open sea");
    }
    // The real sea's mottling: the spread of its pixels about their cell's mean, in cells beside the gap.
    let near_gap = |i: usize| {
        let (x, y) = (i % gw, i / gw);
        (y.saturating_sub(2)..(y + 3).min(gh)).any(|v| (x.saturating_sub(2)..(x + 3).min(gw)).any(|u| core[v * gw + u]))
    };
    let lum = |p: [f64; 3]| 0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2];
    // Weights: a cell's share of real sea (its pixels at level 6, 16² a cell).
    for v in wt.iter_mut() {
        *v /= px_cell;
    }
    // The real sea's brightness about its mean over SEA_WIDE cells around (the noise's longest waves), for the cells of
    // real sea beside a gap.
    let wide: std::collections::HashMap<usize, f64> = (0..gw * gh)
        .filter(|&i| wt[i] >= 0.9 && near_gap(i))
        .map(|i| {
            let (x, y, r) = (i % gw, i / gw, SEA_WIDE);
            let (mut s, mut n) = (0.0, 0.0);
            for v in y.saturating_sub(r)..(y + r + 1).min(gh) {
                for u in x.saturating_sub(r)..(x + r + 1).min(gw) {
                    let k = v * gw + u;
                    if wt[k] >= 0.9 {
                        s += lum(c[k].map(|v| v / (wt[k] * px_cell)));
                        n += 1.0;
                    }
                }
            }
            (i, s / n)
        })
        .collect();
    let spread = Mutex::new((0.0f64, 0.0f64));
    let gap_nodes: Vec<Key> = nodes
        .iter()
        .copied()
        .filter(|&k| {
            let r = f.utm(k);
            let (i0, j0) = (((r[0] - f.e0) / SEA_CELL) as usize, ((f.n1 - r[3]) / SEA_CELL) as usize);
            let n = (super::span(LEVEL) / SEA_CELL) as usize;
            (j0..(j0 + n).min(gh)).any(|j| (i0..(i0 + n).min(gw)).any(|i| gap[j * gw + i] > 0))
        })
        .collect();
    par(&gap_nodes, threads, cancel, |&k| {
        let img = image::open(super::colour_path(out, k))?.to_rgb8();
        let r = f.utm(k);
        let step = (r[2] - r[0]) / f64::from(NODE_PIXELS);
        let (mut s, mut m) = (0.0, 0.0);
        for (x, y, p) in img.enumerate_pixels() {
            let (e, n) = (r[0] + (f64::from(x) + 0.5) * step, r[3] - (f64::from(y) + 0.5) * step);
            let Some(i) = cell_of(e, n) else { continue };
            let Some(&wm) = wide.get(&i) else { continue };
            if !is_sea_colour(p) && surface.at(e, n) == iaf_formats::terrain_types::SEA {
                let q = lum([0, 1, 2].map(|k| f64::from(p.0[k]))) / wm.max(1.0) - 1.0;
                s += q * q;
                m += 1.0;
            }
        }
        let mut g = spread.lock().unwrap();
        g.0 += s;
        g.1 += m;
        Ok(())
    })?;
    let (s, m) = spread.into_inner().unwrap();
    // The noise's own spread (sampled), so the fill's mottling is as strong as the real sea's.
    let noise_sd = {
        let v: Vec<f64> =
            (0..4096).map(|i| sea_noise(f64::from(i * 7919 % 100_000) * 37.0, f64::from(i) * 911.0)).collect();
        (v.iter().map(|x| x * x).sum::<f64>() / v.len() as f64).sqrt()
    };
    // At most SEA_SPREAD_MAX (cloud or sun glint in the sea beside the gap would make it more).
    let gain = if m > 0.0 { (s / m).sqrt().min(SEA_SPREAD_MAX) / noise_sd.max(1e-6) } else { 0.0 };
    for v in c.iter_mut() {
        *v = v.map(|x| x / px_cell);
    }
    push_pull(gw, gh, &mut c, &mut wt);
    // Bilinear in the filled grid (cell centres).
    let at = |e: f64, n: f64| {
        let (x, y) = ((e - f.e0) / SEA_CELL - 0.5, (f.n1 - n) / SEA_CELL - 0.5);
        let (x0, y0) = (x.floor().clamp(0.0, (gw - 1) as f64), y.floor().clamp(0.0, (gh - 1) as f64));
        let (fx, fy) = ((x - x0).clamp(0.0, 1.0), (y - y0).clamp(0.0, 1.0));
        let (x0, y0) = (x0 as usize, y0 as usize);
        let (x1, y1) = ((x0 + 1).min(gw - 1), (y0 + 1).min(gh - 1));
        let g = |x: usize, y: usize| c[y * gw + x];
        [0, 1, 2].map(|k| {
            let top = g(x0, y0)[k] + (g(x1, y0)[k] - g(x0, y0)[k]) * fx;
            let bottom = g(x0, y1)[k] + (g(x1, y1)[k] - g(x0, y1)[k]) * fx;
            top + (bottom - top) * fy
        })
    };
    // A pixel of the gap: the colour, on the surface's sea, in a cell of the gap or of the ring of cells around it (the
    // gap's slanted edges cut cells, some only at a corner).
    let in_gap = |i: usize| {
        let (x, y) = (i % gw, i / gw);
        core[i]
            || gap[i] > 0
                && (y.saturating_sub(1)..(y + 2).min(gh))
                    .any(|v| (x.saturating_sub(1)..(x + 2).min(gw)).any(|u| core[v * gw + u]))
    };
    // The level-5 children first, then their level-6 parents: the gap is found at level 6, so a run stopped halfway
    // still finds it there and fills the rest.
    let fine: Vec<Key> =
        written(out, LEVEL - 1)?.into_iter().filter(|k| gap_nodes.contains(&(LEVEL, k.1 >> 1, k.2 >> 1))).collect();
    let changed = std::sync::atomic::AtomicUsize::new(0);
    let fill = |k: &Key| -> Result<()> {
        let k = *k;
        let path = super::colour_path(out, k);
        let mut img = image::open(&path)?.to_rgb8();
        let r = f.utm(k);
        let step = (r[2] - r[0]) / f64::from(NODE_PIXELS);
        let mut any = false;
        for (x, y, p) in img.enumerate_pixels_mut() {
            if !is_sea_colour(p) {
                continue;
            }
            let (e, n) = (r[0] + (f64::from(x) + 0.5) * step, r[3] - (f64::from(y) + 0.5) * step);
            let Some(i) = cell_of(e, n) else { continue };
            // A stray pixel of the colour elsewhere stays.
            if !in_gap(i) || surface.at(e, n) != iaf_formats::terrain_types::SEA {
                continue;
            }
            let base = at(e, n);
            let t = 1.0 + gain * sea_noise(e, n);
            p.0 = base.map(|v| (v * t).round().clamp(0.0, 255.0) as u8);
            any = true;
        }
        if any {
            crate::imagery::save(&img, &path)?;
            changed.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        }
        Ok(())
    };
    par(&fine, threads, cancel, fill)?;
    par(&gap_nodes, threads, cancel, fill)?;
    let changed = changed.into_inner();
    let made = serde_json::json!({ "made_from": sea_stamp(), "nodes": changed, "mottling": gain * noise_sd });
    std::fs::write(out.join(SEA_MADE), made.to_string() + "\n")?;
    log!(pr, "sea: {changed} colour nodes filled in {}", crate::progress::duration(t0.elapsed()));
    Ok(())
}

/// The towns' names east of the theatre for the briefing's map (front-end.md §10), as the theatre's `places.json`
/// (`sim_scenery::places`); what they were made from beside them.
pub const PLACES: &str = "places.json";
pub const PLACES_MADE: &str = "places_made.json";
/// The names' rules: raised by a change that must make them again (part of `places_stamp`).
const PLACES_VERSION: u32 = 1;

/// The extracts the names may be read from: the map's own and the theatre's that meet its box.
fn place_extracts() -> Vec<Download> {
    let geo = geo_bbox(BOX).unwrap_or([0.0; 4]);
    [IRAN_OSM, IRAQ_OSM].into_iter().chain(crate::sim_coast::road_downloads(geo)).collect()
}

/// What the names are made from: their rules and the extracts they may be read from (by hash).
pub fn places_stamp() -> serde_json::Value {
    let osm: Vec<&str> = place_extracts().iter().map(|d| d.sha256).collect();
    serde_json::json!({ "version": PLACES_VERSION, "kinds": crate::sim_scenery::PLACE_KINDS, "osm": osm })
}

/// The tree's names were made from what [`places_stamp`] says, and from every candidate extract now on disk (one that
/// arrived since makes them again; one removed since does not).
pub fn places_built(out: &Path) -> bool {
    let made = json_at(&out.join(PLACES_MADE));
    // The tree lies at THEATRE under the assets folder.
    let assets = out.ancestors().nth(Path::new(THEATRE).components().count()).unwrap_or(out);
    let src = assets.join("source/roads");
    let read: Vec<&str> = made["files"].as_array().into_iter().flatten().filter_map(|v| v.as_str()).collect();
    made["made_from"] == places_stamp()
        && out.join(PLACES).is_file()
        && place_extracts().iter().all(|d| read.contains(&d.file) || !thirdparty::file_done(&src, d))
}

/// The cities, towns and villages of the map's box outside today's theatre's box (whose `places.json` holds those
/// inside it), from the extracts on disk (the names are optional: nothing is fetched for them; "files" lists those
/// read). A failure is logged and the step goes on, as the theatre's.
fn places(assets: &Path, out: &Path, pr: &dyn Progress) -> Result<()> {
    if let Err(e) = make_places(assets, out, pr) {
        log!(pr, "places: not written ({e:#})");
    }
    Ok(())
}

fn make_places(assets: &Path, out: &Path, pr: &dyn Progress) -> Result<()> {
    let src = assets.join("source/roads");
    let files: Vec<Download> = place_extracts().into_iter().filter(|d| thirdparty::file_done(&src, d)).collect();
    let pbfs: Vec<PathBuf> = files.iter().map(|d| src.join(d.file)).collect();
    let path = out.join(PLACES);
    crate::sim_scenery::places(&pbfs, geo_bbox(BOX)?, &path)?;
    // The theatre's names are those in its lon / lat box (`sim_scenery`'s `places` over `theatre_geo`).
    let t = crate::sim_bases::theatre_geo(super::BOX);
    let list: Vec<serde_json::Value> = serde_json::from_slice::<Vec<serde_json::Value>>(&std::fs::read(&path)?)?
        .into_iter()
        .filter(|v| {
            let g = utm36n_geo(v["x"].as_f64().unwrap_or(0.0), v["y"].as_f64().unwrap_or(0.0));
            !(g[0] >= t[0] && g[0] <= t[2] && g[1] >= t[1] && g[1] <= t[3])
        })
        .collect();
    std::fs::write(&path, serde_json::to_string(&list)?)?;
    let made = serde_json::json!({ "made_from": places_stamp(), "count": list.len(),
        "files": files.iter().map(|d| d.file).collect::<Vec<_>>() });
    std::fs::write(out.join(PLACES_MADE), made.to_string() + "\n")?;
    log!(pr, "places: {} towns and villages from {} extracts", list.len(), files.len());
    Ok(())
}

/// The briefing map's coarse colour levels above the tree's root (front-end.md §10): listed in this file beside
/// `meta.json`, which the flight reads and which keeps root level 6.
pub const OVERVIEW: &str = "overview.json";
/// The overview's rules: raised by a change that must make it again (part of `overview_stamp`).
const OVERVIEW_VERSION: u32 = 1;
/// Its root: one node (2,097 km) covers the box (1,769 × 1,245 km).
const OVERVIEW_ROOT: u32 = 11;

/// What the overview is made from (its "made_from"): its rules. Made again with a new ground.
pub fn overview_stamp() -> serde_json::Value {
    serde_json::json!({ "version": OVERVIEW_VERSION, "root": OVERVIEW_ROOT, "sea": sea_stamp() })
}

/// The tree's overview was made from what [`overview_stamp`] says.
pub fn overview_built(out: &Path) -> bool {
    json_at(&out.join(OVERVIEW))["made_from"] == overview_stamp()
}

/// The colour levels LEVEL + 1 ..= OVERVIEW_ROOT from the tree's level-6 colour nodes (`parents`; a missing child
/// black), and their list. At the whole map's zoom the briefing then draws a few nodes, not hundreds of level-6 ones.
fn overview(out: &Path, threads: usize, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let t0 = std::time::Instant::now();
    let mut nodes = serde_json::Map::new();
    for l in LEVEL + 1..=OVERVIEW_ROOT {
        let dir = out.join(format!("L{l}"));
        if dir.exists() {
            std::fs::remove_dir_all(&dir)?;
        }
        std::fs::create_dir_all(&dir)?;
        parents(out, l, None, None, threads, cancel)?;
        let v: Vec<[u32; 2]> = written(out, l)?.into_iter().map(|k| [k.1, k.2]).collect();
        nodes.insert(l.to_string(), serde_json::json!(v));
    }
    let made = serde_json::json!({ "made_from": overview_stamp(), "root_level": OVERVIEW_ROOT, "nodes": nodes });
    std::fs::write(out.join(OVERVIEW), made.to_string() + "\n")?;
    log!(pr, "overview: levels {}–{OVERVIEW_ROOT} in {}", LEVEL + 1, crate::progress::duration(t0.elapsed()));
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A flat body inside the data is inland water, one that reaches the cells without data sea; a small one, and the
    /// cells without data, land.
    #[test]
    fn flat_bodies_are_water() {
        let (nx, ny) = (12, 6);
        let mut c = vec![0u8; nx * ny];
        let set = |c: &mut [u8], i0: usize, i1: usize, j0: usize, j1: usize, v: u8| {
            for j in j0..j1 {
                c[j * nx + i0..j * nx + i1].fill(v);
            }
        };
        set(&mut c, 1, 4, 1, 4, FLAT); // a lake of 9
        set(&mut c, 5, 7, 2, 4, FLAT); // a pond of 4
        set(&mut c, 9, 12, 0, 6, NO_DATA); // past the built nodes
        set(&mut c, 8, 9, 0, 6, FLAT); // a sea of 6 along them
        assert_eq!(water_cells(nx, ny, &mut c, 5), 2);
        assert_eq!((c[2 * nx + 2], c[2 * nx + 6], c[3 * nx + 8], c[3 * nx + 10], c[0]), (2, 0, 4, 0, 0));
        // A flat node's cells: equal to a neighbour on both axes; a slope's not.
        let img = RgbImage::from_fn(NODE_PIXELS + 1, NODE_PIXELS + 1, |x, _| image::Rgb([0, (x / 4 % 2) as u8, 0]));
        let f = flat_cells(&img);
        assert!(f[0] && f[5 * NODE_PIXELS as usize + 7]);
        let slope =
            RgbImage::from_fn(NODE_PIXELS + 1, NODE_PIXELS + 1, |x, y| image::Rgb([0, ((x + y) % 256) as u8, 0]));
        assert!(!flat_cells(&slope).iter().any(|&b| b));
    }

    /// The map's surface types as built (skipped without them): the Caspian sea, Lake Urmia inland water, Tehran and
    /// Tabriz land.
    #[test]
    fn the_caspian_and_urmia_are_water() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets").join(THEATRE);
        let Ok(b) = std::fs::read(dir.join(SURFACE)) else {
            eprintln!("skipped: no {}", dir.join(SURFACE).display());
            return;
        };
        let t = iaf_formats::terrain_types::TerrainTypes::parse(&b).unwrap();
        let at = |lon: f64, lat: f64| {
            let p = utm36n(lon, lat);
            t.at(p[0], p[1])
        };
        use iaf_formats::terrain_types::{INLAND_WATER, SEA};
        assert_eq!(at(50.5, 37.5), SEA, "the Caspian off Rasht");
        assert_eq!(at(51.5, 38.5), SEA, "the Caspian's open sea");
        assert_eq!(at(45.45, 37.6), INLAND_WATER, "Lake Urmia");
        assert_eq!(at(51.39, 35.69), 1, "Tehran");
        assert_eq!(at(46.29, 38.08), 1, "Tabriz");
    }

    /// The map's main roads as built (skipped without them), merged from its layers as the game merges them
    /// (`IafRoads.add_dir`): a route from Hamadan to Tehran across 50° E, and from Tabriz to Hamadan across the ground
    /// between the target areas, on the road.
    #[test]
    fn the_main_roads_join_the_areas() {
        use iaf_avionics::roads::{CLASS_SECONDARY, Roads};
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets").join(THEATRE);
        if !main_roads_built(&dir) {
            eprintln!("skipped: no {}", dir.join(MAIN_ROADS).display());
            return;
        }
        let meta = json_at(&dir.join("meta.json"));
        let layers: Vec<Roads> = meta["roads"]
            .as_array()
            .unwrap()
            .iter()
            .filter_map(|d| Roads::load(&dir.join(d.as_str().unwrap()).join("main.bin")))
            .collect();
        assert_eq!(layers.len(), 1, "the main roads' layer alone holds main roads");
        let roads = Roads::merge(&layers.iter().collect::<Vec<_>>());
        let route = |a: [f64; 2], b: [f64; 2]| {
            let (a, b) = (utm36n(a[0], a[1]), utm36n(b[0], b[1]));
            // A route runs on the ways alone; its ends snap to the road nearest each town's centre (within 3 km).
            let r = roads.route(a, b, CLASS_SECONDARY).expect("a route");
            let (s, e) = (r[0], r[r.len() - 1]);
            assert!((s[0] - a[0]).hypot(s[1] - a[1]) < 3000.0 && (e[0] - b[0]).hypot(e[1] - b[1]) < 3000.0);
            r
        };
        let r = route([48.515, 34.799], [51.389, 35.689]);
        let x50 = utm36n(50.0, 35.2)[0];
        assert!(r.iter().any(|p| p[0] < x50) && r.iter().any(|p| p[0] > x50), "Hamadan to Tehran across 50° E");
        route([46.292, 38.080], [48.515, 34.799]);
    }

    /// A gap in the sea takes the colour around it; the real sea keeps its own.
    #[test]
    fn push_pull_fills_the_gap_from_around_it() {
        let (w, h) = (8, 8);
        let mut c = vec![[0.0; 3]; w * h];
        let mut wt = vec![0.0; w * h];
        for i in 0..w * h {
            let (x, y) = (i % w, i / w);
            if !(2..6).contains(&x) || !(2..6).contains(&y) {
                let col = if x < 4 { [40.0, 60.0, 80.0] } else { [60.0, 80.0, 100.0] };
                c[i] = col;
                wt[i] = 1.0;
            }
        }
        push_pull(w, h, &mut c, &mut wt);
        assert_eq!(c[0], [40.0, 60.0, 80.0], "the real sea");
        let mid = c[3 * w + 3];
        assert!(mid.iter().zip([40.0, 60.0, 80.0]).all(|(v, lo)| *v >= lo - 1e-9 && *v <= lo + 20.0 + 1e-9), "{mid:?}");
        assert!(c[3 * w + 2][0] < c[3 * w + 5][0], "the west of the gap like the west");
        assert!(sea_noise(1000.0, 2000.0).abs() <= 1.0 && sea_noise(1000.0, 2000.0) == sea_noise(1000.0, 2000.0));
    }

    /// A solid patch of the colour as large as the gap is kept; a small one (the real sea near the colour) is not.
    #[test]
    fn the_gap_is_a_large_patch() {
        let (w, h) = (40, 40);
        let full = |i: usize| {
            let (x, y) = (i % w, i / w);
            (2..22).contains(&x) && (2..22).contains(&y) || (30..33).contains(&x) && (30..33).contains(&y)
        };
        let core = gap_core(w, h, full);
        assert!(core[10 * w + 10], "the gap");
        assert!(!core[31 * w + 31], "a small patch");
        assert_eq!(core.iter().filter(|&&c| c).count(), 400);
    }

    #[test]
    fn the_cells_are_the_plans() {
        let count = |c: u8| CELLS.iter().map(|r| r.bytes().filter(|&b| b == c).count()).sum::<usize>();
        assert!(CELLS.iter().all(|r| r.len() == 20));
        assert_eq!(count(b'T'), 20, "the target areas");
        assert_eq!(count(b'w'), 52, "the rest of Iran");
        assert_eq!(count(b'm'), 48, "the middle and the 36° E column");
        assert_eq!(tier(46, 38), Some(Tier::Full), "Tabriz");
        assert_eq!(tier(47, 34), Some(Tier::Full), "Kermanshah");
        assert_eq!(tier(40, 32), Some(Tier::Coarse), "Iraq's west");
        assert_eq!(tier(35, 31), None, "today's theatre");
        assert_eq!(tier(53, 33), None);
    }

    #[test]
    fn today_ends_on_node_edges() {
        let f = Frame::new(BOX).unwrap();
        let s = f64::from(NODE_PIXELS << LEVEL);
        assert_eq!((super::super::BOX[2] - BOX[0]) / s, 2.0, "today's east edge");
        assert_eq!((BOX[3] - super::super::BOX[3]) / s, 12.0, "today's north edge");
        assert_eq!((BOX[0] - super::super::BOX[0]) % 64.0, 0.0, "the 64 m height grid");
        assert_eq!((BOX[3] - super::super::BOX[3]) % 64.0, 0.0);
        assert!(in_today(&f, (6, 1, 12)) && in_today(&f, (6, 0, 15)));
        assert!(!in_today(&f, (6, 2, 12)) && !in_today(&f, (6, 1, 11)));
        let a = Area::new(&f);
        assert!(!a.nodes.iter().any(|&k| in_today(&f, k)));
        assert!(a.nodes.contains(&(6, 2, 12)), "the node east of today's theatre");
        // Kermanshah (47.07° E, 34.31° N) and Tabriz (46.29° E, 38.08° N) at full detail.
        for (lon, lat) in [(47.07, 34.31), (46.29, 38.08)] {
            let p = utm36n(lon, lat);
            let k = (5, ((p[0] - BOX[0]) / 32768.0) as u32, ((BOX[3] - p[1]) / 32768.0) as u32);
            assert!(a.full.contains(&k), "{lon} {lat}");
        }
    }

    #[test]
    fn a_window_covered_at_20_m_is_not_read_at_40() {
        let f = Frame::new(BOX).unwrap();
        let s = Sources::new(&f, &Area::new(&f)).unwrap();
        let w = s.s2[&(47, 34)];
        assert!(w[0].is_some() && w[1].is_none(), "a target cell: 20 m only, {w:?}");
        let w = s.s2[&(40, 32)];
        assert!(w[0].is_none() && w[1].is_some(), "a coarse cell: 40 m only");
        assert_eq!(s.dem[&(46, 38)], Tier::Full);
        assert_eq!(s.dem[&(40, 32)], Tier::Coarse);
    }

    /// The tree is built with its buildings, its surface types and its overview; a tree built before them keeps its
    /// ground (only they are made).
    #[test]
    fn built_needs_the_buildings() {
        let dir = std::env::temp_dir().join(format!("iaf-iran-built-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(dir.join(BUILDINGS)).unwrap();
        std::fs::write(dir.join("meta.json"), serde_json::json!({ "built_from": stamp() }).to_string()).unwrap();
        assert!(ground_built(&dir) && !built(&dir));
        let m = serde_json::json!({ "made_from": buildings_stamp() });
        std::fs::write(dir.join(BUILDINGS).join("manifest.json"), m.to_string()).unwrap();
        assert!(buildings_built(&dir) && !built(&dir), "no surface types yet");
        std::fs::write(dir.join(SURFACE), b"").unwrap();
        let m = serde_json::json!({ "made_from": surface_stamp() });
        std::fs::write(dir.join(SURFACE_MADE), m.to_string()).unwrap();
        assert!(surface_built(&dir) && !built(&dir), "no main roads yet");
        std::fs::create_dir_all(dir.join(MAIN_ROADS)).unwrap();
        let m = serde_json::json!({ "made_from": main_roads_stamp() });
        std::fs::write(dir.join(MAIN_ROADS).join("manifest.json"), m.to_string()).unwrap();
        assert!(!built(&dir), "meta.json does not list them yet");
        let meta = serde_json::json!({ "built_from": stamp(), "roads": road_layers() });
        std::fs::write(dir.join("meta.json"), meta.to_string()).unwrap();
        assert!(main_roads_built(&dir) && !built(&dir), "no sea fill yet");
        std::fs::write(dir.join(SEA_MADE), serde_json::json!({ "made_from": sea_stamp() }).to_string()).unwrap();
        assert!(sea_built(&dir) && !built(&dir), "no overview yet");
        std::fs::write(dir.join(OVERVIEW), serde_json::json!({ "made_from": overview_stamp() }).to_string()).unwrap();
        assert!(overview_built(&dir) && !built(&dir), "no towns' names yet");
        std::fs::write(dir.join(PLACES), "[]").unwrap();
        // An empty list of extracts read: built only where none of them is on disk (the test's folder has no sources).
        let m = serde_json::json!({ "made_from": places_stamp(), "files": [] });
        std::fs::write(dir.join(PLACES_MADE), m.to_string()).unwrap();
        assert!(built(&dir));
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn the_stamp_holds_nothing_of_the_machine() {
        let a = stamp().to_string();
        assert_eq!(a, stamp().to_string());
        assert_eq!(glo90(&dem_tile(38, 46)), "Copernicus_DSM_COG_30_N38_00_E046_00_DEM");
        assert!(extract(Path::new("c"), "N34E046", 1).to_string_lossy().ends_with("N34E046_S2RGBNIR_iran40m.tif"));
        // `scenery::sources` reads a file as Microsoft's by its `ms-` name; the theatre's own are other regions'.
        assert!(MS.iter().all(|d| d.file.starts_with("ms-Ir") && d.url.contains(&d.file[3..7])));
    }

    /// The sim's own UTM 36N formula against GDAL's out to 53° E (20° from the zone's meridian); skipped without
    /// gdaltransform.
    #[test]
    fn the_frame_matches_gdal_at_the_far_east() {
        let pts = [(53.0, 31.0), (52.0, 36.0), (45.0, 39.0), (37.0, 30.0)];
        let input: String = pts.iter().map(|p| format!("{} {}\n", p.0, p.1)).collect();
        let Ok(mut c) = Command::new("gdaltransform")
            .args(["-s_srs", "EPSG:4326", "-t_srs", "EPSG:32636", "-output_xy"])
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped())
            .spawn()
        else {
            eprintln!("skipped: no gdaltransform");
            return;
        };
        std::io::Write::write_all(c.stdin.as_mut().unwrap(), input.as_bytes()).unwrap();
        let o = c.wait_with_output().unwrap();
        for (p, l) in pts.iter().zip(String::from_utf8_lossy(&o.stdout).lines()) {
            let v: Vec<f64> = l.split_whitespace().filter_map(|x| x.parse().ok()).collect();
            let u = utm36n(p.0, p.1);
            assert!((u[0] - v[0]).abs() < 0.05 && (u[1] - v[1]).abs() < 0.05, "{p:?}: {u:?} against {v:?}");
        }
    }
}
