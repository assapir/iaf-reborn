//! The imagery layers' photos ready-made (docs/imagery-package.md): the Survey of Israel's sheets and the WorldCover
//! Sentinel-2 composite cut into tiles on their own grids, one JPEG of the display colours and, where there are any,
//! one PNG of the marks (no data; Sentinel-2's open water, which its near-infrared tells) each. `make` builds them from
//! the open sources alone: nothing of the 1998 game is read, no warp, mask or outline of it is applied. `imagery_run`
//! reads them in the sources' place and does the rest (the warp into the game's frame, the blend with the 1998 art) on
//! the player's computer.

use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

use anyhow::{Context, Result, ensure};
use rayon::prelude::*;
use serde_json::{Value, json};

use crate::imagery::{Imagery, Px, is_photo_water};
use crate::imagery_run::{self, BUCKET, Prep, Sheet, Unpacked};
use crate::progress::{Progress, check};
use crate::{itm, log};

/// The trees under `assets/`: `survey-bases` (the sheets around the 1998 game's airbases), `survey` (the others),
/// `sentinel2`. Each holds `t/<row>_<column>.jpg`, `.png` and, written last, `meta.json`.
pub const READY: &str = "source/imagery/ready";
/// A tree's rules: a change of what `make` writes raises it, and every player then downloads the new package.
const VERSION: u32 = 1;
/// The tiles are compressed once more after the blend (at 88): this one must not show.
pub const QUALITY: u8 = 93;
const NODATA: u8 = 1;
const WATER: u8 = 2;
/// Tiles a side cut from the sources at once.
const BLOCK: i64 = 4;

/// The theatre in lon / lat (west, south, east, north), on the Sentinel-2 grid's lines, with a margin: Cyprus to the
/// Red Sea, the Western Desert to the Jordanian one.
const S2_BOX: [f64; 4] = [29.5, 26.0 + 5.0 / 6.0, 38.5, 36.0 + 5.0 / 6.0];

/// A source's own pixel grid: pixels per unit (metre or degree) from the projection's origin, x east, y north; a tile
/// is `side` pixels square, tile (i, j) begins at pixel (i, j) · side.
#[derive(Clone, Copy)]
struct Grid {
    per: f64,
    side: i64,
    /// The colours tell the open water (`is_photo_water`); else the marks do.
    blue: bool,
    project: fn(f64, f64) -> [f64; 2],
}

/// 2 m on the Israeli TM Grid, tiles of 4 km.
const SURVEY: Grid = Grid { per: 0.5, side: 2048, blue: true, project: itm::from_wgs84 };
/// The composite's 1/12000°, tiles of 1/6°.
const SENTINEL2: Grid = Grid { per: 12000.0, side: 2000, blue: false, project: |lon, lat| [lon, lat] };

fn grid(id: &str) -> Grid {
    if id == "sentinel2" { SENTINEL2 } else { SURVEY }
}

/// What decides a tree's content.
pub fn rules() -> Value {
    json!({ "tiles": VERSION })
}

/// Whether the tree `dir` is finished and by today's rules.
pub fn finished(dir: &Path) -> bool {
    meta(dir).is_some_and(|m| m["rules"] == rules())
}

fn meta(dir: &Path) -> Option<Value> {
    serde_json::from_slice(&std::fs::read(dir.join("meta.json")).ok()?).ok()
}

/// The Survey ZIPs the tree `dir` was made from.
pub fn zips(dir: &Path) -> BTreeSet<String> {
    let m = meta(dir).unwrap_or_default();
    let names = m["sheets"].as_array().into_iter().flatten().filter_map(|s| s[0].as_str());
    names.map(|n| Sheet::known(n, [0.0; 4]).zip().to_string()).collect()
}

fn tile(dir: &Path, i: i64, j: i64, ext: &str) -> PathBuf {
    dir.join(format!("t/{j:03}_{i:03}.{ext}"))
}

/// A source's tiles on the disk.
pub struct Tiles {
    grid: Grid,
    dirs: Vec<PathBuf>,
    /// The Survey's sheets in them, in `imagery_run::list_sheets`' order (the resume marks name them so).
    pub(crate) sheets: Vec<Sheet>,
    /// The days the sheets were downloaded.
    pub(crate) dates: Vec<String>,
}

impl Tiles {
    /// No tile: for a dry run, which then asks no server what the source holds.
    pub fn none(id: &str) -> Tiles {
        Tiles { grid: grid(id), dirs: Vec::new(), sheets: Vec::new(), dates: Vec::new() }
    }

    /// The tiles of the imagery `id` in `ready` (`assets/` + [`READY`]); None when a tree it needs is not there. With
    /// `bases` the Survey's sheets around the airbases are enough.
    pub fn open(ready: &Path, id: &str, bases: bool) -> Option<Tiles> {
        let (need, more): (&[&str], &[&str]) = match (id, bases) {
            ("sentinel2", _) => (&["sentinel2"], &[]),
            (_, true) => (&["survey-bases"], &["survey"]),
            _ => (&["survey-bases", "survey"], &[]),
        };
        let there = |n: &&&str| finished(&ready.join(n));
        if !need.iter().all(|n| there(&n)) {
            return None;
        }
        let dirs: Vec<PathBuf> = need.iter().chain(more.iter().filter(there)).map(|n| ready.join(n)).collect();
        let (mut sheets, mut dates) = (Vec::new(), Vec::new());
        for m in dirs.iter().map(|d| meta(d)) {
            let m = m?;
            for s in m["sheets"].as_array().into_iter().flatten() {
                let bbox: Vec<f64> = s[1].as_array()?.iter().filter_map(Value::as_f64).collect();
                sheets.push(Sheet::known(s[0].as_str()?, bbox.try_into().ok()?));
            }
            dates.extend(m["dates"].as_array().into_iter().flatten().filter_map(|d| d.as_str().map(String::from)));
        }
        // By ZIP; the sheets of one ZIP keep their order.
        sheets.sort_by(|a, b| a.zip().cmp(b.zip()));
        Some(Tiles { grid: grid(id), dirs, sheets, dates })
    }

    /// The Survey ZIPs they were made from.
    pub fn zips(&self) -> BTreeSet<String> {
        self.sheets.iter().map(|s| s.zip().to_string()).collect()
    }

    /// The photo over `b` (west, south, east, north on the source's projection). A tree with a damaged tile no longer
    /// counts as finished: the next run repairs it.
    pub(crate) fn window(&self, b: [f64; 4]) -> Result<Window> {
        let g = self.grid;
        let (x0, y0) = ((b[0] * g.per).floor() as i64, (b[1] * g.per).floor() as i64);
        let (x1, y1) = ((b[2] * g.per).ceil() as i64, (b[3] * g.per).ceil() as i64);
        let (w, h) = ((x1 - x0) as usize, (y1 - y0) as usize);
        let mut out = Window { grid: g, x0, y1, w, h, rgb: vec![0; w * h * 3], marks: vec![NODATA; w * h] };
        for j in y0.div_euclid(g.side)..=(y1 - 1).div_euclid(g.side) {
            for i in x0.div_euclid(g.side)..=(x1 - 1).div_euclid(g.side) {
                let Some(dir) = self.dirs.iter().find(|d| tile(d, i, j, "jpg").is_file()) else { continue };
                let read = |ext: &str| {
                    image::open(tile(dir, i, j, ext)).map_err(|e| {
                        let _ = std::fs::remove_file(dir.join("meta.json"));
                        anyhow::anyhow!("a damaged tile, {j}_{i}.{ext} ({e}): run setup again to repair it")
                    })
                };
                let img = read("jpg")?.into_rgb8();
                let marks = if tile(dir, i, j, "png").is_file() { Some(read("png")?.into_luma8()) } else { None };
                let side = g.side as u32;
                ensure!(img.dimensions() == (side, side), "tile {j}_{i}: {:?}", img.dimensions());
                ensure!(marks.as_ref().is_none_or(|m| m.dimensions() == (side, side)), "tile {j}_{i}: its marks");
                let side = g.side as usize;
                // The tile's left and top pixel in the window.
                let (left, top) = (i * g.side - x0, y1 - (j + 1) * g.side);
                let (a, z) = ((-left).max(0) as usize, (w as i64 - left).min(g.side) as usize);
                for row in (-top).max(0) as usize..(h as i64 - top).min(g.side) as usize {
                    let to = (row as i64 + top) as usize * w + (a as i64 + left) as usize;
                    let from = row * side + a;
                    let n = z - a;
                    out.rgb[to * 3..(to + n) * 3].copy_from_slice(&img.as_raw()[from * 3..(from + n) * 3]);
                    match &marks {
                        Some(m) => out.marks[to..to + n].copy_from_slice(&m.as_raw()[from..from + n]),
                        None => out.marks[to..to + n].fill(0),
                    }
                }
            }
        }
        Ok(out)
    }
}

/// A cut of the tiles in memory.
pub(crate) struct Window {
    grid: Grid,
    /// The left pixel, and the pixel row above the top one (y grows north).
    x0: i64,
    y1: i64,
    w: usize,
    h: usize,
    rgb: Vec<u8>,
    marks: Vec<u8>,
}

impl Imagery for Window {
    fn pixel(&self, lon: f64, lat: f64) -> [f64; 2] {
        let [x, y] = (self.grid.project)(lon, lat);
        [x * self.grid.per - self.x0 as f64, self.y1 as f64 - y * self.grid.per]
    }

    fn sample(&self, x: f64, y: f64) -> Px {
        let (u, v) = (x - 0.5, y - 0.5);
        if u < 0.0 || v < 0.0 || u >= (self.w - 1) as f64 || v >= (self.h - 1) as f64 {
            return Px { nodata: true, ..Px::default() };
        }
        let (i, fx, fy) = (v as usize * self.w + u as usize, u.fract() as f32, v.fract() as f32);
        let at = [i, i + 1, i + self.w, i + self.w + 1];
        let by = [(1.0 - fx) * (1.0 - fy), fx * (1.0 - fy), (1.0 - fx) * fy, fx * fy];
        let (mut rgb, mut water, mut nodata) = ([0f32; 3], 0f32, false);
        for (k, f) in at.into_iter().zip(by) {
            for (c, v) in rgb.iter_mut().zip(&self.rgb[k * 3..k * 3 + 3]) {
                *c += f * f32::from(*v);
            }
            water += if self.marks[k] & WATER != 0 { f } else { 0.0 };
            nodata |= self.marks[k] & NODATA != 0;
        }
        Px { rgb, water: if self.grid.blue { is_photo_water(rgb) } else { water > 0.5 }, nodata }
    }
}

/// A tile's column and row, and its tree in `make`'s list.
type InTree = (i64, i64, usize);

/// Where `make` reads and which part it makes.
pub struct Make<'a> {
    /// "sentinel2" or "mapi2015".
    pub id: &'a str,
    /// The folder of the source: the WorldCover tiles' cache or the Survey's ZIPs.
    pub source: &'a Path,
    /// [`READY`]'s folder, written into.
    pub ready: &'a Path,
    /// The ZIPs (file stems) of the `survey-bases` tree.
    pub bases: &'a [&'a str],
    /// Only the tiles over lon0, lat0, lon1, lat1 (a trial: `meta.json` is not written).
    pub area: Option<[f64; 4]>,
    /// The tiles' JPEG quality ([`QUALITY`]).
    pub quality: u8,
    pub threads: usize,
}

/// Builds the tiles of a source (ours to publish, never a player's step). A tile there already is kept.
pub fn make(m: &Make, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let (g, survey) = (grid(m.id), m.id != "sentinel2");
    let names: &[&str] = if survey { &["survey-bases", "survey"] } else { &["sentinel2"] };
    // Hidden: no part of a package. Its marks are of these rules and this quality.
    let work = m.ready.join(format!(".work/{}-{VERSION}-{}", m.id, m.quality));
    // The marks of another quality would keep the tiles that this run writes over.
    for e in std::fs::read_dir(m.ready.join(".work")).into_iter().flatten().flatten() {
        if e.path() != work && e.file_name().to_string_lossy().starts_with(&format!("{}-", m.id)) {
            std::fs::remove_dir_all(e.path())?;
        }
    }
    std::fs::create_dir_all(&work)?;
    for n in names {
        std::fs::create_dir_all(m.ready.join(n).join("t"))?;
    }
    // The sheets out of their ZIPs, where the disk has the room; the folder goes at the end.
    let up = Unpacked::new(&work)?;
    let prep = if survey {
        let (mut sheets, zips) = imagery_run::list_sheets(m.source, &work, Some(&up), pr, cancel)?;
        if m.area.is_none() {
            up.fill(&sheets, m.source, pr, cancel)?;
        }
        sheets.iter_mut().for_each(|s| s.gdal = up.gdal(s));
        Prep::survey(sheets, &zips)?
    } else {
        // A tile not in the cache is read over the network.
        let tiles = imagery_run::list_tiles(m.source, BUCKET, S2_BOX[1].floor() as i32, S2_BOX[3].floor() as i32)?;
        let over = |n: &str| imagery_run::tile_box(n).is_some_and(|b| imagery_run::overlap(&b, &S2_BOX) > 0.0);
        let path = |n: &String| imagery_run::tile_path(m.source, &tiles, n);
        let paths = tiles.keys().filter(|n| over(n)).map(|n| Ok((n.clone(), path(n)?))).collect::<Result<_>>()?;
        Prep::Sentinel { tiles, paths }
    };
    let sheets: &[Sheet] = if let Prep::Mapi { sheets, .. } = &prep { sheets } else { &[] };
    // The tiles by their block, each with its tree.
    let mut blocks: BTreeMap<(i64, i64), Vec<InTree>> = BTreeMap::new();
    let mut tiles: BTreeMap<(i64, i64), usize> = BTreeMap::new();
    let boxes: Vec<([f64; 4], usize)> = if survey {
        sheets.iter().map(|s| (s.bbox, usize::from(!m.bases.contains(&s.zip().trim_end_matches(".zip"))))).collect()
    } else {
        vec![(S2_BOX, 0)]
    };
    let only = m.area.map(|a| {
        crate::bbox([[a[0], a[1]], [a[2], a[1]], [a[0], a[3]], [a[2], a[3]]].map(|p| (g.project)(p[0], p[1])))
    });
    let size = g.side as f64 / g.per;
    for (b, tree) in &boxes {
        let first = |v: f64| (v / size + 1e-6).floor() as i64;
        let past = |v: f64| (v / size - 1e-6).ceil() as i64;
        for j in first(b[1])..past(b[3]) {
            for i in first(b[0])..past(b[2]) {
                let t = [i as f64 * size, j as f64 * size, (i + 1) as f64 * size, (j + 1) as f64 * size];
                if only.is_none_or(|o| imagery_run::overlap(&o, &t) > 0.0) {
                    let was = tiles.entry((i, j)).or_insert(*tree);
                    *was = (*was).min(*tree);
                }
            }
        }
    }
    for ((i, j), tree) in &tiles {
        // The mark of a tile looked at: one with no photo has no file.
        if !work.join(format!("{j}_{i}")).exists() {
            blocks.entry((i.div_euclid(BLOCK), j.div_euclid(BLOCK))).or_default().push((*i, *j, *tree));
        }
    }
    if !blocks.is_empty() {
        for n in names {
            let meta = m.ready.join(n).join("meta.json");
            if meta.exists() {
                std::fs::remove_file(meta)?;
            }
        }
    }
    let (done, blocks): (_, Vec<_>) = (AtomicUsize::new(0), blocks.into_iter().collect());
    crate::progress::pool(m.threads)?.install(|| {
        blocks.par_iter().try_for_each(|((bi, bj), list)| -> Result<()> {
            check(cancel)?;
            let edge = |f: fn(i64, i64) -> i64, k: fn(&InTree) -> i64| list.iter().map(k).reduce(f).unwrap_or(0);
            // Two pixels more for the bilinear neighbours.
            let px = [
                edge(i64::min, |t| t.0) * g.side - 2,
                edge(i64::min, |t| t.1) * g.side - 2,
                (edge(i64::max, |t| t.0) + 1) * g.side + 2,
                (edge(i64::max, |t| t.1) + 1) * g.side + 2,
            ];
            let b = px.map(|v| v as f64 / g.per);
            let near: Vec<&Sheet> = sheets.iter().filter(|s| imagery_run::overlap(&b, &s.bbox) > 0.0).collect();
            // The sheets whose levels reach in (`imagery::levels_at`).
            let wide = [b[0] - 2000.0, b[1] - 2000.0, b[2] + 2000.0, b[3] + 2000.0];
            let levels: Vec<&Sheet> = sheets.iter().filter(|s| imagery_run::overlap(&wide, &s.bbox) > 0.0).collect();
            let cut = imagery_run::cut(&prep, b, [&near, &levels], &work.join(format!("block_{bi}_{bj}")), pr)
                .with_context(|| format!("block {bi} {bj}"))?;
            for (i, j, tree) in list {
                let dir = m.ready.join(names[*tree]);
                for ext in ["jpg", "png"] {
                    let _ = std::fs::remove_file(tile(&dir, *i, *j, ext));
                }
                if let Some((src, at)) = &cut {
                    // The tile's top left pixel in the cut.
                    let left = ((i * g.side) as f64 / g.per - at[0]) / at[2];
                    let top = (at[1] - ((j + 1) * g.side) as f64 / g.per) / at[3];
                    ensure!((left - left.round()).abs() < 0.01 && (top - top.round()).abs() < 0.01, "off the grid");
                    write(src.as_ref(), [left.round(), top.round()], &g, m.quality, |ext| tile(&dir, *i, *j, ext))?;
                }
                std::fs::write(work.join(format!("{j}_{i}")), "")?;
            }
            let d = done.fetch_add(1, Ordering::Relaxed) + 1;
            pr.fraction(d as f32 / blocks.len() as f32);
            log!(pr, "  block {d}/{}", blocks.len());
            Ok(())
        })
    })?;
    if m.area.is_some() {
        return Ok(());
    }
    for (k, n) in names.iter().enumerate() {
        let mine = sheets.iter().zip(&boxes).filter(|(_, b)| b.1 == k).map(|(s, _)| json!([s.name, s.bbox]));
        let mut out = json!({ "rules": rules(), "sheets": mine.collect::<Vec<_>>() });
        if let Prep::Mapi { dates, .. } = &prep {
            out["dates"] = json!(dates);
        }
        std::fs::write(m.ready.join(n).join("meta.json"), out.to_string() + "\n")?;
    }
    Ok(())
}

/// One tile from the cut `src`, its top left pixel at `at`; nothing when it holds no photo.
fn write(src: &dyn Imagery, at: [f64; 2], g: &Grid, quality: u8, path: impl Fn(&str) -> PathBuf) -> Result<()> {
    let side = g.side as u32;
    let mut img = image::RgbImage::new(side, side);
    let mut marks = image::GrayImage::new(side, side);
    for (x, y, p) in img.enumerate_pixels_mut() {
        let s = src.sample(at[0] + f64::from(x) + 0.5, at[1] + f64::from(y) + 0.5);
        p.0 = s.rgb.map(|v| v.round().clamp(0.0, 255.0) as u8);
        let mark = if s.nodata {
            NODATA
        } else if s.water && !g.blue {
            WATER
        } else {
            0
        };
        marks.put_pixel(x, y, image::Luma([mark]));
    }
    if marks.as_raw().iter().all(|m| *m == NODATA) {
        return Ok(());
    }
    if marks.as_raw().iter().any(|m| *m != 0) {
        marks.save(path("png"))?;
    }
    let mut f = std::io::BufWriter::new(std::fs::File::create(path("jpg"))?);
    img.write_with_encoder(image::codecs::jpeg::JpegEncoder::new_with_quality(&mut f, quality))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A photo of 3 × 2 Survey tiles that begins at tile (10, 20): soft waves, nothing on its top right.
    struct Waves;
    impl Imagery for Waves {
        fn pixel(&self, lon: f64, lat: f64) -> [f64; 2] {
            let [x, y] = itm::from_wgs84(lon, lat);
            [x / 2.0 - 10.0 * 2048.0, 22.0 * 2048.0 - y / 2.0]
        }
        fn sample(&self, x: f64, y: f64) -> Px {
            let wave = |v: f64| (128.0 + 90.0 * (v / 60.0).sin()) as f32;
            let rgb = [wave(x), wave(y), wave(x + y)];
            Px { rgb, water: is_photo_water(rgb), nodata: x > 5000.0 && y < 900.0 }
        }
    }

    fn put(ready: &Path, name: &str, tiles: &[(i64, i64)], sheet: &str) {
        let dir = ready.join(name);
        std::fs::create_dir_all(dir.join("t")).unwrap();
        for (i, j) in tiles {
            let at = [(i - 10) as f64 * 2048.0, (21 - j) as f64 * 2048.0];
            write(&Waves, at, &SURVEY, QUALITY, |ext| tile(&dir, *i, *j, ext)).unwrap();
        }
        let m = json!({ "rules": rules(), "sheets": [[sheet, [0.0, 0.0, 1.0, 1.0]]], "dates": ["2026-01-02"] });
        std::fs::write(dir.join("meta.json"), m.to_string()).unwrap();
    }

    /// The photo read back over the tiles' borders and both trees is the source's; the marks are exact away from their
    /// edges, and there is nothing outside the tiles.
    #[test]
    fn the_tiles_give_the_photo_back() {
        let ready = std::env::temp_dir().join(format!("iaf-tiles-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&ready);
        assert!(Tiles::open(&ready, "mapi2015", true).is_none());
        put(&ready, "survey-bases", &[(10, 20), (11, 20), (12, 20)], "b.zip/b.tif");
        assert!(Tiles::open(&ready, "mapi2015", false).is_none(), "the other sheets are missing");
        assert_eq!(Tiles::open(&ready, "mapi2015", true).unwrap().zips().len(), 1);
        put(&ready, "survey", &[(10, 21), (11, 21), (12, 21)], "a.zip/a.tif");
        let t = Tiles::open(&ready, "mapi2015", false).unwrap();
        assert_eq!(t.sheets.iter().map(|s| s.name.as_str()).collect::<Vec<_>>(), ["a.zip/a.tif", "b.zip/b.tif"]);
        assert_eq!(zips(&ready.join("survey")).into_iter().collect::<Vec<_>>(), ["a.zip"]);
        // From inside the first tile to beyond the last one.
        let (x0, y1) = (10.0 * 4096.0 + 600.0, 22.0 * 4096.0 - 200.0);
        let w = t.window([x0, y1 - 7000.0, x0 + 13000.0, y1]).unwrap();
        let (mut worst, mut n) = (0f32, 0);
        for k in 0..6000 {
            // Metres from the window's corner.
            let (x, y) = (f64::from(k * 97 % 6470), f64::from(k * 53 % 3480));
            let got = w.sample(x + 0.5 + 0.25, y + 0.5 + 0.5);
            let (sx, sy) = (x + 300.0, y + 100.0);
            let want = Waves.sample(sx + 0.75, sy + 1.0);
            let edge = |v: f64, at: f64| (v - at).abs() < 3.0;
            if sx > 3.0 * 2048.0 - 3.0 {
                assert!(got.nodata || sx < 3.0 * 2048.0, "outside the tiles at {sx} {sy}");
                continue;
            }
            if edge(sx, 5000.0) || edge(sy, 900.0) {
                continue;
            }
            assert_eq!(got.nodata, want.nodata, "{sx} {sy}");
            if !got.nodata {
                worst = (0..3).map(|c| (got.rgb[c] - want.rgb[c]).abs()).fold(worst, f32::max);
                n += 1;
            }
        }
        assert!(n > 3000 && worst < 8.0, "{n} samples, the worst off by {worst}");
        // A place on the map is the same pixel as in the source.
        let (p, q) = (w.pixel(34.9, 31.5), Waves.pixel(34.9, 31.5));
        assert!((p[0] - (q[0] - 300.0)).abs() < 1e-6 && (p[1] - (q[1] - 100.0)).abs() < 1e-6, "{p:?} {q:?}");
        std::fs::write(ready.join("survey/meta.json"), r#"{"rules":{"tiles":0}}"#).unwrap();
        assert!(Tiles::open(&ready, "mapi2015", false).is_none(), "tiles of older rules");
        std::fs::remove_dir_all(&ready).unwrap();
    }
}
