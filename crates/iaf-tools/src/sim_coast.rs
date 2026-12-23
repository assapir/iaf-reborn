//! Modern IAF's OpenStreetMap sources (modern-iaf/docs/terrain.md §12): the extracts over the theatre (the Israel and
//! Palestine one and the neighbours' that meet it), fetched into the shared cache when missing, and the coastline cut
//! from them, the one boundary of the sea for the colour (`sim_terrain`) and the surface flags (`sim_bases`).

use std::collections::HashMap;
use std::io::{Cursor, Read, Seek, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, ensure};
use serde_json::Value;

use crate::progress::{Progress, par_map};
use crate::scenery;
use crate::sim_bases::{self, Water, utm36n};
use crate::sim_terrain::BOX;
use crate::thirdparty::{self, Download};

/// The Israel and Palestine OpenStreetMap extract (`thirdparty::SCENERY`, in `assets/source/scenery`).
pub fn osm_extract() -> Download {
    *thirdparty::SCENERY.iter().find(|d| d.file.starts_with("israel-and-palestine")).expect("SCENERY lists it")
}

/// The OpenStreetMap extracts the inland water is cut from, with their folder under `assets`: Israel and Palestine's
/// and the other countries' road extracts whose country meets the box `geo` (lon / lat). The same files the sim's
/// road layer reads (`iaf-sim scenery`), in the same shared cache.
pub fn water_extracts(geo: [f64; 4]) -> Vec<(Download, &'static str)> {
    std::iter::once((osm_extract(), "source/scenery"))
        .chain(road_downloads(geo).into_iter().map(|d| (d, "source/roads")))
        .collect()
}

/// The other countries' road extracts (`thirdparty::ROADS`) whose country meets the box `geo` (lon / lat).
pub fn road_downloads(geo: [f64; 4]) -> Vec<Download> {
    thirdparty::ROADS
        .iter()
        .filter(|d| {
            let b = country_geo(d.file);
            b[0] < geo[2] && geo[0] < b[2] && b[1] < geo[3] && geo[1] < b[3]
        })
        .copied()
        .collect()
}

/// A road extract's country box [lon0, lat0, lon1, lat1], a little wider than the country (inferred from its
/// borders); the whole world for one not listed (always used).
fn country_geo(file: &str) -> [f64; 4] {
    match file.split('-').next().unwrap_or("") {
        "lebanon" => [35.0, 33.0, 36.7, 34.8],
        "syria" => [35.5, 32.2, 42.5, 37.4],
        "jordan" => [34.8, 29.1, 39.4, 33.5],
        "egypt" => [24.6, 21.7, 37.1, 31.8],
        "cyprus" => [32.2, 34.5, 34.7, 35.8],
        _ => [-180.0, -90.0, 180.0, 90.0],
    }
}

/// The extracts of `water_extracts(geo)` under `assets`, each downloaded when it is not there (one that fails is an
/// error); their paths.
pub fn fetch_extracts(assets: &Path, geo: [f64; 4], pr: &dyn Progress, cancel: &AtomicBool) -> Result<Vec<PathBuf>> {
    let mut out = Vec::new();
    for (d, dir) in water_extracts(geo) {
        let dir = assets.join(dir);
        if !thirdparty::file_done(&dir, &d) {
            thirdparty::fetch_files(std::slice::from_ref(&d), &dir, pr, cancel)
                .with_context(|| format!("the OpenStreetMap extract {} ({})", d.file, d.url))?;
        }
        out.push(dir.join(d.file));
    }
    Ok(out)
}

/// The extracts' pinned hashes, one line each: what a coastline or water cut is made from.
pub fn extracts_stamp(geo: [f64; 4]) -> Vec<String> {
    water_extracts(geo).iter().map(|(d, _)| format!("{} {}", d.file, d.sha256)).collect()
}

/// The theatre's coastline and lakes, cut from the extracts (`pack_cut`, modern-iaf/docs/terrain.md §12): what the
/// airbases' step needs of their 450 MB, so that a player whose ground came ready-made downloads none of them.
const CUT: &[u8] = include_bytes!("../data/ground/osm_israel.zip");
/// Its files: what it was cut from (`cut_from`), the two layers' features as ogr2ogr writes them, the credit.
const CUT_FROM: &str = "made_from.txt";
const CUT_COAST: &str = "coast.geojsonl";
const CUT_WATER: &str = "water.geojsonl";
const CUT_LICENCE: &str = "LICENCE.txt";
const CUT_CREDIT: &str = "The coastline and the lakes of 10 ha and more over Modern IAF's theatre, cut from OpenStreetMap.
© OpenStreetMap contributors, https://www.openstreetmap.org/copyright
This database is made available under the Open Database Licence (ODbL) 1.0: https://opendatacommons.org/licenses/odbl/1-0/
The extracts it was cut from (Geofabrik, https://download.geofabrik.de), by name and SHA-256, are in made_from.txt.
";

/// What a cut of the theatre is made from: the extracts' pins, the box and the features taken.
fn cut_from() -> String {
    let extracts = extracts_stamp(sim_bases::theatre_geo(BOX)).join("\n");
    let water = format!("{} of {} m2 or more", sim_bases::WATER_FILTER, sim_bases::WATER_MIN_M2);
    format!("{extracts}\nbox {BOX:?}\ncoast {COAST_FILTER}\nwater {water}\n")
}

/// The features of the cut's file `name`.
fn cut_lines(zip: impl Read + Seek, name: &str) -> Result<Vec<Value>> {
    let mut text = String::new();
    zip::ZipArchive::new(zip)?.by_name(name)?.read_to_string(&mut text)?;
    Ok(text.lines().map(serde_json::from_str).collect::<Result<_, _>>()?)
}

/// The coastline and the inland water of the theatre rect `r`: from the extracts when they are on the disk (a ground
/// built here fetched them) or `r` is another box, else from `CUT`, which gives the same.
pub fn coast_and_water(
    assets: &Path,
    r: [f64; 4],
    work: &Path,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<(Coast, Vec<Water>)> {
    let geo = sim_bases::theatre_geo(r);
    if r == BOX && !water_extracts(geo).iter().all(|(d, dir)| thirdparty::file_done(&assets.join(dir), d)) {
        let water = cut_lines(Cursor::new(CUT), CUT_WATER)?.iter().flat_map(sim_bases::water_from).collect();
        return Ok((Coast::new(&ways(cut_lines(Cursor::new(CUT), CUT_COAST)?)), sim_bases::drop_twin_waters(water)));
    }
    let pbfs = fetch_extracts(assets, geo, pr, cancel)?;
    Ok((Coast::load(&pbfs, geo, work)?, sim_bases::water_polygons(&pbfs, geo, work)?))
}

/// Writes `CUT` from the extracts in `assets` (`iaf-ground cut`): the lines ogr2ogr cuts, extract after extract, the
/// water's without the bodies `water_from` leaves out. None is downloaded.
pub fn pack_cut(assets: &Path, out: &Path) -> Result<()> {
    let geo = sim_bases::theatre_geo(BOX);
    let work = out.with_extension("work");
    let (mut coast, mut water) = (String::new(), String::new());
    for (d, dir) in water_extracts(geo) {
        let dir = assets.join(dir);
        ensure!(thirdparty::file_done(&dir, &d), "{}: not in {}", d.file, dir.display());
        coast += &std::fs::read_to_string(coast_cut(&dir.join(d.file), geo, &work)?)?;
        for l in std::fs::read_to_string(sim_bases::water_cut(&dir.join(d.file), geo, &work)?)?.lines() {
            if !sim_bases::water_from(&serde_json::from_str(l)?).is_empty() {
                water += &format!("{l}\n");
            }
        }
    }
    std::fs::remove_dir_all(&work)?;
    let mut z = zip::ZipWriter::new(std::fs::File::create(out)?);
    let files = [(CUT_FROM, cut_from()), (CUT_COAST, coast), (CUT_WATER, water), (CUT_LICENCE, CUT_CREDIT.into())];
    for (name, text) in files {
        z.start_file(name, zip::write::SimpleFileOptions::default())?;
        z.write_all(text.as_bytes())?;
    }
    z.finish()?;
    Ok(())
}

/// How far from the coastline (m) `Coast::sea` answers; farther the DEM's sea (its 0 m cells) decides.
pub const COAST_REACH_M: f64 = 300.0;
/// The coastline index's cell (m).
const COAST_CELL_M: f64 = 500.0;

/// OpenStreetMap's coastline (`natural=coastline`) in UTM 36N: segments with the land on their left and the water on
/// their right (the OSM rule), indexed by COAST_CELL_M cells.
#[derive(Default)]
pub struct Coast {
    segs: Vec<[[f64; 2]; 2]>,
    cells: HashMap<(i64, i64), Vec<u32>>,
}

/// The features of extract `pbf`'s `layer` that `filter` takes, over the box `geo`: `work`/osm_<what>_<pbf>.geojsonl.
/// Kept for the step after this one (the terrain and the airbases read the same cuts) until `forget_cuts`; the file
/// beside it (`.key`, written last) says what it was cut from.
pub(crate) fn cut(
    pbf: &Path,
    what: &str,
    layer: &str,
    filter: &str,
    select: &str,
    geo: [f64; 4],
    work: &Path,
) -> Result<PathBuf> {
    std::fs::create_dir_all(work)?;
    let name = pbf.file_name().unwrap_or_default().to_string_lossy();
    let size = std::fs::metadata(pbf).with_context(|| format!("{}", pbf.display()))?.len();
    let key = format!("{name} {size} {layer} {filter} {select} {geo:?}\n");
    let base = format!("osm_{what}_{}", name.split('.').next().unwrap_or_default());
    let (out, mark) = (work.join(format!("{base}.geojsonl")), work.join(format!("{base}.key")));
    if out.is_file() && std::fs::read_to_string(&mark).is_ok_and(|k| k == key) {
        return Ok(out);
    }
    for p in [&mark, &out] {
        let _ = std::fs::remove_file(p);
    }
    scenery::run(scenery::ogr_cut(pbf, layer, filter, select, geo, &out))?;
    // On the disk before the key says so.
    std::fs::File::options().write(true).open(&out)?.sync_all()?;
    std::fs::write(&mark, key)?;
    Ok(out)
}

/// Deletes the cuts kept in `work` (`cut`).
pub(crate) fn forget_cuts(work: &Path) {
    for e in std::fs::read_dir(work).into_iter().flatten().flatten() {
        if e.file_name().to_string_lossy().starts_with("osm_") {
            let _ = std::fs::remove_file(e.path());
        }
    }
}

/// The coastline's features in the extracts' `lines` layer.
const COAST_FILTER: &str = "other_tags LIKE '%\"natural\"=>\"coastline\"%'";

fn coast_cut(pbf: &Path, geo: [f64; 4], work: &Path) -> Result<PathBuf> {
    cut(pbf, "coast", "lines", COAST_FILTER, "osm_id", geo, work)
}

/// The ways (UTM points) of coastline features (ogr2ogr's `lines`).
fn ways(features: impl IntoIterator<Item = Value>) -> Vec<Vec<[f64; 2]>> {
    let mut ways = Vec::new();
    for v in features {
        let g = &v["geometry"];
        let lines: Vec<&Value> = match g["type"].as_str() {
            Some("LineString") => vec![&g["coordinates"]],
            Some("MultiLineString") => g["coordinates"].as_array().into_iter().flatten().collect(),
            _ => continue,
        };
        for l in lines {
            let pts: Vec<[f64; 2]> = l
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(|p| Some(utm36n(p[0].as_f64()?, p[1].as_f64()?)))
                .collect();
            if pts.len() >= 2 {
                ways.push(pts);
            }
        }
    }
    ways
}

impl Coast {
    /// From coastline ways (each a list of UTM points), a segment in two extracts kept once.
    pub fn new(ways: &[Vec<[f64; 2]>]) -> Self {
        let mut c = Coast::default();
        let mut seen = std::collections::HashSet::new();
        for w in ways {
            for s in w.windows(2) {
                if !seen.insert([s[0], s[1]].map(|p| p.map(f64::to_bits))) {
                    continue;
                }
                let i = c.segs.len() as u32;
                c.segs.push([s[0], s[1]]);
                let r = COAST_REACH_M;
                let cell = |v: f64| (v / COAST_CELL_M).floor() as i64;
                for x in cell(s[0][0].min(s[1][0]) - r)..=cell(s[0][0].max(s[1][0]) + r) {
                    for y in cell(s[0][1].min(s[1][1]) - r)..=cell(s[0][1].max(s[1][1]) + r) {
                        c.cells.entry((x, y)).or_default().push(i);
                    }
                }
            }
        }
        c
    }

    /// The coastline over the box `geo` (lon / lat) from the extracts (ogr2ogr's `lines`, into `work`).
    pub fn load(pbfs: &[PathBuf], geo: [f64; 4], work: &Path) -> Result<Self> {
        let one = |pbf: &PathBuf| Ok(ways(scenery::geojsonl(&coast_cut(pbf, geo, work)?)?));
        Ok(Coast::new(&par_map(pbfs, &AtomicBool::new(false), one)?.concat()))
    }

    pub fn segments(&self) -> &[[[f64; 2]; 2]] {
        &self.segs
    }

    pub fn is_empty(&self) -> bool {
        self.segs.is_empty()
    }

    /// True when a coastline segment comes within COAST_REACH_M of the rect `r` (W, S, E, N).
    pub fn touches(&self, r: [f64; 4]) -> bool {
        let cell = |v: f64| (v / COAST_CELL_M).floor() as i64;
        (cell(r[0])..=cell(r[2])).any(|x| (cell(r[1])..=cell(r[3])).any(|y| self.cells.contains_key(&(x, y))))
    }

    /// True when a coastline segment lies within `r` (≤ COAST_REACH_M) of `p`.
    pub fn near(&self, p: [f64; 2], r: f64) -> bool {
        self.nearest(p).is_some_and(|(d, _)| d <= r)
    }

    fn nearest(&self, p: [f64; 2]) -> Option<(f64, usize)> {
        let key = ((p[0] / COAST_CELL_M).floor() as i64, (p[1] / COAST_CELL_M).floor() as i64);
        let mut best: Option<(f64, usize)> = None;
        for &i in self.cells.get(&key)? {
            let s = self.segs[i as usize];
            let d = crate::scenery::dist_seg(p, s[0], s[1]);
            // At a shared vertex both segments are as near: the one whose line is farther from p decides the side
            // (the point lies outside the corner's wedge on that segment's side).
            let better = match best {
                None => true,
                Some((bd, bi)) => {
                    d < bd - 1e-9 || (d < bd + 1e-9 && line_dist(p, s).abs() > line_dist(p, self.segs[bi]).abs())
                }
            };
            if better {
                best = Some((d, i as usize));
            }
        }
        best.filter(|b| b.0 <= COAST_REACH_M)
    }

    /// Within COAST_REACH_M of the coastline: true on its water side, false on its land side; None farther.
    pub fn sea(&self, p: [f64; 2]) -> Option<bool> {
        let (_, i) = self.nearest(p)?;
        Some(line_dist(p, self.segs[i]) < 0.0)
    }
}

/// A segment's length.
pub fn len(s: &[[f64; 2]; 2]) -> f64 {
    (s[1][0] - s[0][0]).hypot(s[1][1] - s[0][1])
}

/// The signed distance of `p` from the line through segment `s`: positive on its left.
fn line_dist(p: [f64; 2], s: [[f64; 2]; 2]) -> f64 {
    let (dx, dy) = (s[1][0] - s[0][0], s[1][1] - s[0][1]);
    (dx * (p[1] - s[0][1]) - dy * (p[0] - s[0][0])) / dx.hypot(dy).max(1e-9)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A coast running north with the sea to the west (land on the left of a northward way is west... so the way runs
    /// south): the water side and the land side, a corner, and nothing beyond the reach.
    /// A kept cut is used again only for the same extract, filter and box, and goes with `forget_cuts`.
    #[test]
    fn a_kept_cut_is_used_again() {
        let d = std::env::temp_dir().join(format!("iaf-osm-cut-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        let pbf = d.join("x-260101.osm.pbf");
        std::fs::write(&pbf, "no extract").unwrap();
        let geo = [34.0, 31.0, 35.0, 32.0];
        let kept = d.join("osm_coast_x-260101.geojsonl");
        std::fs::write(&kept, "kept").unwrap();
        std::fs::write(d.join("osm_coast_x-260101.key"), format!("x-260101.osm.pbf 10 lines f s {geo:?}\n")).unwrap();
        assert_eq!(cut(&pbf, "coast", "lines", "f", "s", geo, &d).unwrap(), kept);
        assert_eq!(std::fs::read_to_string(&kept).unwrap(), "kept");
        // Another box: cut again, which this extract (or a machine without GDAL) cannot.
        assert!(cut(&pbf, "coast", "lines", "f", "s", [34.0, 31.0, 35.0, 33.0], &d).is_err());
        assert!(!d.join("osm_coast_x-260101.key").exists());
        std::fs::write(&kept, "kept").unwrap();
        forget_cuts(&d);
        assert!(!kept.exists() && pbf.exists());
        std::fs::remove_dir_all(&d).unwrap();
    }

    /// The cut in the game is of today's extracts, box and rules; with the extracts here (and ogr2ogr) it is what they
    /// give, segment for segment and lake for lake.
    #[test]
    fn the_shipped_cut_is_current() {
        let mut from = String::new();
        zip::ZipArchive::new(Cursor::new(CUT)).unwrap().by_name(CUT_FROM).unwrap().read_to_string(&mut from).unwrap();
        assert_eq!(from, cut_from(), "make it again: iaf-ground cut (modern-iaf/docs/terrain.md §12)");
        let (no, none) = (AtomicBool::new(false), Path::new("no-assets"));
        let get = |a: &Path, w: &Path| coast_and_water(a, BOX, w, &crate::progress::Stdout, &no).unwrap();
        let (coast, water) = get(none, none);
        assert!(!none.exists(), "it reads and writes no file");
        assert!(water.iter().any(|w| w.name == "Dead Sea") && water.len() > 100, "{} lakes", water.len());
        assert!(coast.segments().len() > 5000, "{} segments", coast.segments().len());
        let assets = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets");
        let here = |(d, dir): &(Download, &str)| thirdparty::file_done(&assets.join(dir), d);
        let gdal = std::process::Command::new("ogr2ogr").arg("--version").output().is_ok();
        if !gdal || !water_extracts(sim_bases::theatre_geo(BOX)).iter().all(here) {
            println!("skipped the comparison: no extracts or no ogr2ogr");
            return;
        }
        let work = std::env::temp_dir().join(format!("iaf-osm-same-{}", std::process::id()));
        let (c, w) = get(&assets, &work);
        assert_eq!(c.segments(), coast.segments());
        assert_eq!(format!("{w:?}"), format!("{water:?}"));
        std::fs::remove_dir_all(&work).unwrap();
    }

    #[test]
    fn coast_sides() {
        // Running south along x = 1000: its right is the west (the sea), its left the east (the land).
        let c = Coast::new(&[vec![[1000.0, 5000.0], [1000.0, 3000.0], [1500.0, 2000.0]]]);
        assert_eq!(c.sea([980.0, 4000.0]), Some(true));
        assert_eq!(c.sea([1020.0, 4000.0]), Some(false));
        // Near the corner (1000, 3000): south-west of it is sea, east of it land.
        assert_eq!(c.sea([990.0, 2990.0]), Some(true));
        assert_eq!(c.sea([1020.0, 3000.0]), Some(false));
        assert_eq!(c.sea([2000.0, 4000.0]), None);
        assert!(c.near([1010.0, 4000.0], 20.0) && !c.near([1100.0, 4000.0], 20.0));
    }
}
