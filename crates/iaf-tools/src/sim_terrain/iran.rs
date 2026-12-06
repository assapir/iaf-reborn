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
//! `converted/terrain/israel/roads`), read beside it by `IafRoads.add_dir`.

use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use image::RgbImage;

use super::{
    Frame, HEIGHT_SCALE, Key, NODE_PIXELS, SEA_LEVEL_RAW, geo_bbox, par, parents, sentinel_unit, units, warp, written,
};
use crate::imagery_run::{BUCKET, dem_tile, edge_file, gdal, list_tiles, tile_url};
use crate::progress::{Progress, check, utf8};
use crate::sim_bases::{utm36n, utm36n_geo};
use crate::thirdparty::{self, Download};
use crate::{log, roads};

/// The tree's box in UTM 36N metres (E0, N0, E1, N1): every listed cell inside, today's theatre's east edge (855,040 E)
/// and north edge (3,766,272 N) on level-6 node edges (i = 2, j = 12), the 64 m height grid on today's.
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
    let mut head = [0u8; 4];
    let tiff = std::fs::File::open(&part).and_then(|mut f| std::io::Read::read_exact(&mut f, &mut head)).is_ok()
        && (head == *b"II*\0" || head == *b"MM\0*");
    if !tiff {
        let _ = std::fs::remove_file(&part);
    }
    let (code, status) = curl_code(url, Some(&part))?;
    match code.as_str() {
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
/// The target areas' roads, each its own layer (lon / lat box): the full-detail cells.
pub const ROAD_AREAS: [(&str, [f64; 4]); 3] =
    [("tabriz", [45.0, 37.0, 47.0, 39.0]), ("west", [46.0, 33.0, 50.0, 35.0]), ("tehran", [50.0, 32.0, 52.0, 36.0])];

/// What the tree is built from (`meta.json` "built_from"): its box, cells, rules and the extracts. Nothing of the
/// machine or its cache: a tree built elsewhere and copied in is up to date here (modern-iaf/docs/setup.md).
pub fn stamp() -> serde_json::Value {
    serde_json::json!({ "box": BOX, "cells": CELLS, "version": VERSION, "osm": [IRAN_OSM.sha256, IRAQ_OSM.sha256],
        "roads": ROAD_AREAS.map(|a| a.0) })
}

/// The tree in `out` was built from what [`stamp`] says.
pub fn built(out: &Path) -> bool {
    let m: serde_json::Value =
        std::fs::read(out.join("meta.json")).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
    m["built_from"] == stamp()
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
    for d in [IRAN_OSM, IRAQ_OSM] {
        for x in ["", ".ok", ".part"] {
            v.push(assets.join("source/roads").join(format!("{}{x}", d.file)));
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
        "roads": ROAD_AREAS.map(|a| format!("roads/{}", a.0)),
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
    let t0 = std::time::Instant::now();
    let out = assets.join(THEATRE);
    if built(&out) {
        log!(pr, "{}: up to date", out.display());
        return Ok(());
    }
    let f = Frame::new(BOX)?;
    let work = out.join(".work");
    std::fs::create_dir_all(&work)?;
    for l in 0..=LEVEL {
        std::fs::create_dir_all(out.join(format!("L{l}")))?;
    }
    let _ = std::fs::remove_file(out.join("meta.json"));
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
    parents(&out, LEVEL, Some(LEVEL), threads, cancel)?;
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

#[cfg(test)]
mod tests {
    use super::*;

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

    #[test]
    fn the_stamp_holds_nothing_of_the_machine() {
        let a = stamp().to_string();
        assert_eq!(a, stamp().to_string());
        assert_eq!(glo90(&dem_tile(38, 46)), "Copernicus_DSM_COG_30_N38_00_E046_00_DEM");
        assert!(extract(Path::new("c"), "N34E046", 1).to_string_lossy().ends_with("N34E046_S2RGBNIR_iran40m.tif"));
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
