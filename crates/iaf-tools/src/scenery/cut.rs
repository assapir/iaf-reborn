//! The scenery's sources ready-made (docs/imagery-package.md §2.1): what the scenery and the roads read of the pinned
//! OpenStreetMap extracts, Microsoft footprints, GHS-BUILT-H and the ETH canopy (`thirdparty::SCENERY`,
//! `SCENERY_THEATRE`, `ROADS`), each source still in files of its own, in lon / lat. `iaf-scenery cut` makes the tree
//! from those downloads and nothing else: a plain box chooses what is in it, no data of the 1998 game. [`OnDisk`] says
//! where a source is on this disk: the download itself, or its file in the finished tree.
//!
//! A `.gz` holds one feature a line: its properties as JSON, a tab, the shape (`A` areas, `L` lines, `P` a point) and its
//! rings or parts, each a list of `lon lat` steps from the point before in units of 1e-7° (OpenStreetMap's own).

use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};

use crate::log;
use crate::progress::{Progress, par_map, utf8};
use crate::scenery::{self, Kinds, ORCHARD_CANOPY_MIN_M, outer_rings};
use crate::thirdparty::{self, Download, ROADS};

/// The tree under `assets/`.
pub const READY: &str = "source/scenery/ready";
/// The rules' version: part of [`rules`], raised with any change of what `make` writes.
const VERSION: u32 = 1;
/// The box [lon0, lat0, lon1, lat1]: whole and half degrees around the countries of the extracts.
const BOX: [f64; 4] = [29.0, 26.5, 39.0, 37.0];
const UNITS: f64 = 1e7;

/// One cut of an extract: its file's name, the OSM driver's layer, the features and the fields taken.
pub(crate) struct Cut {
    pub name: &'static str,
    pub layer: &'static str,
    pub filter: String,
    pub fields: &'static str,
}

/// Every download the scenery and the roads can read.
fn downloads() -> impl Iterator<Item = Download> {
    let k = Kinds::BOTH;
    k.downloads().into_iter().chain(k.theatre_downloads()).chain(ROADS.iter().copied())
}

/// What decides the tree's content: the version and the downloads' pins.
pub fn rules() -> Value {
    let mut h = Sha256::new();
    downloads().for_each(|d| h.update(format!("{} {}\n", d.file, d.sha256)));
    json!({ "cut": VERSION, "sources": format!("{:x}", h.finalize())[..16] })
}

fn meta(dir: &Path) -> Option<Value> {
    serde_json::from_slice(&std::fs::read(dir.join("meta.json")).ok()?).ok()
}

/// Whether the tree `dir` is finished and by today's rules.
pub fn finished(dir: &Path) -> bool {
    meta(dir).is_some_and(|m| m["rules"] == rules())
}

/// The place of the download `d` in the tree: an extract's is a folder of its cuts.
fn place(d: &Download) -> String {
    match d.file.split_once('-') {
        _ if thirdparty::is_heights(d.file) => format!("ghs/{}", d.file),
        Some(("ms", _)) => format!("ms/{}", d.file.replace(".csv.gz", ".gz")),
        Some(("eth", _)) => format!("eth/{}", d.file),
        _ => format!("osm/{}", d.file.replace(".osm.pbf", "")),
    }
}

/// Where the scenery's sources are on this disk.
pub struct OnDisk {
    assets: PathBuf,
    /// The finished tree's `meta.json`.
    ready: Option<Value>,
}

impl OnDisk {
    pub fn open(assets: &Path) -> OnDisk {
        let dir = assets.join(READY);
        OnDisk { assets: assets.into(), ready: meta(&dir).filter(|_| finished(&dir)) }
    }

    fn folder(&self, d: &Download) -> PathBuf {
        let roads = ROADS.iter().any(|r| r.file == d.file);
        self.assets.join(if roads { "source/roads" } else { "source/scenery" })
    }

    /// The download `d` itself, or its place in the ready-made tree; None when it is not on the disk.
    pub fn get(&self, d: &Download) -> Option<PathBuf> {
        let dir = self.folder(d);
        if thirdparty::file_done(&dir, d) {
            return Some(dir.join(d.file));
        }
        self.ready.as_ref().map(|_| self.assets.join(READY).join(place(d)))
    }

    /// The day `d` was downloaded from its maker.
    pub(crate) fn date(&self, d: &Download) -> Option<String> {
        thirdparty::file_date(&self.folder(d), d).or_else(|| Some(self.ready.as_ref()?["downloaded"].as_str()?.into()))
    }
}

/// Whether `p` is an OpenStreetMap extract, or its cuts.
pub(crate) fn is_osm(p: &Path) -> bool {
    p.to_string_lossy().ends_with(".osm.pbf") || is_cut(p)
}

/// Whether the extract `p` is its cuts.
pub(crate) fn is_cut(p: &Path) -> bool {
    p.is_dir()
}

/// The features of the cut `p`, as GeoJSON.
pub(crate) fn read(p: &Path) -> Result<impl Iterator<Item = Result<Value>>> {
    let f = std::fs::File::open(p).with_context(|| format!("{}", p.display()))?;
    let at = p.to_path_buf();
    Ok(BufReader::new(flate2::read::GzDecoder::new(f)).lines().map(move |l| {
        l.map_err(anyhow::Error::from)
            .and_then(|l| parse(&l).context("not a feature"))
            .with_context(|| format!("{}: run setup again to repair it", at.display()))
    }))
}

fn parse(line: &str) -> Option<Value> {
    let (props, shape) = line.split_once('\t')?;
    let (mut x, mut y) = (0i64, 0i64);
    let mut parts = Vec::new();
    for part in shape.get(1..)?.split(';') {
        let mut v = Vec::new();
        for p in part.split(',') {
            let (dx, dy) = p.split_once(' ')?;
            (x, y) = (x + dx.parse::<i64>().ok()?, y + dy.parse::<i64>().ok()?);
            v.push(json!([x as f64 / UNITS, y as f64 / UNITS]));
        }
        parts.push(Value::Array(v));
    }
    let geometry = match shape.as_bytes()[0] {
        b'A' => {
            let areas: Vec<Value> = parts.into_iter().map(|r| json!([r])).collect();
            json!({"type": "MultiPolygon", "coordinates": areas})
        }
        b'L' => json!({"type": "MultiLineString", "coordinates": parts}),
        b'P' => json!({"type": "Point", "coordinates": parts.first()?[0]}),
        _ => return None,
    };
    Some(json!({"properties": serde_json::from_str::<Value>(props).ok()?, "geometry": geometry}))
}

/// The feature `v` as a line; None for a shape without a point or one nobody reads. `exact`: every coordinate must be a
/// whole number of units, as OpenStreetMap's are.
fn line(v: &Value, exact: bool) -> Result<Option<String>> {
    let g = &v["geometry"];
    let pt = |p: &Value| Some([p[0].as_f64()?, p[1].as_f64()?]);
    let pts = |l: &Value| l.as_array().into_iter().flatten().filter_map(pt).collect::<Vec<_>>();
    let (shape, parts) = match g["type"].as_str() {
        Some("Polygon" | "MultiPolygon") => ('A', outer_rings(g)),
        Some("LineString") => ('L', vec![pts(&g["coordinates"])]),
        Some("MultiLineString") => ('L', g["coordinates"].as_array().into_iter().flatten().map(pts).collect()),
        Some("Point") => ('P', pt(&g["coordinates"]).map(|p| vec![p]).into_iter().collect()),
        _ => return Ok(None),
    };
    let parts: Vec<Vec<[f64; 2]>> = parts.into_iter().filter(|p| !p.is_empty()).collect();
    if parts.is_empty() {
        return Ok(None);
    }
    let props: Map<String, Value> = v["properties"]
        .as_object()
        .into_iter()
        .flatten()
        .filter(|p| !p.1.is_null())
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect();
    let mut out = format!("{}\t{shape}", Value::Object(props));
    let mut at = [0i64; 2];
    for (k, part) in parts.iter().enumerate() {
        for (n, p) in part.iter().enumerate() {
            let q = p.map(|c| (c * UNITS).round() as i64);
            ensure!(!exact || q.map(|c| c as f64 / UNITS) == *p, "a coordinate finer than 1e-7 degrees: {p:?}");
            out += if n > 0 {
                ","
            } else if k > 0 {
                ";"
            } else {
                ""
            };
            out += &format!("{} {}", q[0] - at[0], q[1] - at[1]);
            at = q;
        }
    }
    Ok(Some(out))
}

/// `features` into the cut `to`, whole or not at all; the count.
fn write(features: impl Iterator<Item = Value>, to: &Path, exact: bool) -> Result<usize> {
    std::fs::create_dir_all(crate::progress::parent(to)?)?;
    let tmp = to.with_extension("tmp");
    let f = std::io::BufWriter::new(std::fs::File::create(&tmp)?);
    let mut gz = flate2::write::GzEncoder::new(f, flate2::Compression::best());
    let mut n = 0;
    for v in features {
        if let Some(l) = line(&v, exact)? {
            writeln!(gz, "{l}")?;
            n += 1;
        }
    }
    gz.finish()?.flush()?;
    std::fs::rename(&tmp, to)?;
    Ok(n)
}

/// Builds the tree in `assets` from the downloads there (ours to publish, never a player's step). A file there already
/// is kept.
pub fn make(assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let dir = assets.join(READY);
    let from = OnDisk { assets: assets.into(), ready: None };
    let mut dates = std::collections::BTreeSet::new();
    let mut jobs: Vec<(PathBuf, PathBuf, Option<Cut>)> = Vec::new();
    for d in downloads() {
        let src = from.get(&d).with_context(|| format!("{} is not downloaded (iaf-scenery fetch)", d.file))?;
        dates.extend(from.date(&d));
        let to = dir.join(place(&d));
        if is_osm(&src) {
            let cuts =
                scenery::osm_cuts().into_iter().chain([crate::roads::cut(true), crate::sim_scenery::places_cut()]);
            jobs.extend(cuts.map(|c| (src.clone(), to.join(format!("{}.gz", c.name)), Some(c))));
        } else {
            jobs.push((src, to, None));
        }
    }
    let _ = std::fs::remove_file(dir.join("meta.json"));
    par_map(&jobs, cancel, |(src, to, cut)| {
        if to.is_file() {
            return Ok(());
        }
        let folder = crate::progress::parent(to)?;
        std::fs::create_dir_all(folder)?;
        let name = to.strip_prefix(&dir)?.display();
        let n = if let Some(c) = cut {
            let tmp = to.with_extension("geojsonl");
            let _ = std::fs::remove_file(&tmp);
            let mut cmd = scenery::ogr_cut(src, c.layer, &c.filter, c.fields, BOX, &tmp);
            cmd.env("CPL_TMPDIR", folder);
            scenery::run(cmd)?;
            let n = write(scenery::geojsonl(&tmp)?, to, true)?;
            std::fs::remove_file(&tmp)?;
            n
        } else if name.to_string().starts_with("ms") {
            // Their height and confidence are unknown (-1) in this release, and nothing reads them.
            let shapes = scenery::ms_features(src)?.map(|v| json!({"geometry": v["geometry"]}));
            let first = |v: &Value| outer_rings(&v["geometry"]).first().and_then(|r| r.first().copied());
            let inside = |p: [f64; 2]| p[0] >= BOX[0] && p[0] <= BOX[2] && p[1] >= BOX[1] && p[1] <= BOX[3];
            write(shapes.filter(|v| first(v).is_some_and(inside)), to, false)?
        } else if name.to_string().starts_with("eth") {
            canopy(src, to)?;
            1
        } else {
            std::fs::copy(src, to)?;
            1
        };
        log!(pr, "{name}: {n}, {:.1} MB", std::fs::metadata(to)?.len() as f64 / 1e6);
        Ok(())
    })?;
    let (first, last) = (dates.first().context("no date")?, dates.last().context("no date")?);
    let downloaded = if first == last { first.clone() } else { format!("{first}..{last}") };
    let m = json!({ "rules": rules(), "box": BOX, "downloaded": downloaded });
    Ok(std::fs::write(dir.join("meta.json"), m.to_string() + "\n")?)
}

/// The canopy tile `src`, the heights that no tree is made from (under ORCHARD_CANOPY_MIN_M, and no data) as 0: a third
/// of the size. With the tile's own half-size copies, which gdalwarp reads for the theatre's 20 m grid.
fn canopy(src: &Path, to: &Path) -> Result<()> {
    let vrt = to.with_extension("vrt");
    let info = std::process::Command::new("gdalinfo").arg("-json").arg(src).output().context("running gdalinfo")?;
    let info: Value = serde_json::from_slice(&info.stdout).context("gdalinfo")?;
    let (w, h) = (&info["size"][0], &info["size"][1]);
    let g: Vec<String> = info["geoTransform"].as_array().into_iter().flatten().map(Value::to_string).collect();
    ensure!(g.len() == 6 && w.is_u64(), "{}: not a tile", src.display());
    let low = ORCHARD_CANOPY_MIN_M;
    std::fs::write(
        &vrt,
        format!(
            "<VRTDataset rasterXSize=\"{w}\" rasterYSize=\"{h}\"><SRS>EPSG:4326</SRS><GeoTransform>{}</GeoTransform>\
             <VRTRasterBand dataType=\"Byte\" band=\"1\"><ComplexSource><SourceFilename>{}</SourceFilename>\
             <SourceBand>1</SourceBand><LUT>0:0,{}:0,{low}:{low},254:254,255:0</LUT></ComplexSource></VRTRasterBand>\
             </VRTDataset>",
            g.join(","),
            utf8(src)?,
            low - 1
        ),
    )?;
    let tmp = to.with_extension("part");
    let mut cmd = std::process::Command::new("gdal_translate");
    cmd.args(["-q", "-of", "GTiff", "-co", "COMPRESS=DEFLATE", "-co", "ZLEVEL=9", "-co", "TILED=YES"])
        .args(["-co", "BLOCKXSIZE=1024", "-co", "BLOCKYSIZE=1024", "-co", "COPY_SRC_OVERVIEWS=YES"])
        .arg(&vrt)
        .arg(&tmp);
    scenery::run(cmd)?;
    std::fs::remove_file(&vrt)?;
    if !tmp.is_file() {
        bail!("{}: not written", tmp.display());
    }
    Ok(std::fs::rename(&tmp, to)?)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A feature read from a cut is the feature that went in: the properties, the outer rings, the parts, each
    /// coordinate to the bit. A coordinate finer than the unit is refused where it must be exact.
    #[test]
    fn a_cut_gives_the_features_back() {
        let of = |g: Value| json!({"type": "Feature", "properties": {"building": "yes", "name": null, "other_tags": "\"a\"=>\"b\tc\""}, "geometry": g});
        let hole = json!([[34.5, 31.1], [34.6, 31.1], [34.5, 31.2], [34.5, 31.1]]);
        let ring = json!([[34.7812345, 32.0812345], [34.7812346, -32.0812345], [34.7, 32.1], [34.7812345, 32.0812345]]);
        let line_of = json!([[34.1234567, 31.7654321], [34.1234568, 31.765432]]);
        for (g, want) in [
            (
                json!({"type": "Polygon", "coordinates": [ring, hole]}),
                json!({"type": "MultiPolygon", "coordinates": [[ring]]}),
            ),
            (
                json!({"type": "MultiPolygon", "coordinates": [[ring, hole], [hole]]}),
                json!({"type": "MultiPolygon", "coordinates": [[ring], [hole]]}),
            ),
            (
                json!({"type": "LineString", "coordinates": line_of}),
                json!({"type": "MultiLineString", "coordinates": [line_of]}),
            ),
            (
                json!({"type": "Point", "coordinates": [35.2137001, 31.7683]}),
                json!({"type": "Point", "coordinates": [35.2137001, 31.7683]}),
            ),
        ] {
            let back = parse(&line(&of(g), true).unwrap().unwrap()).unwrap();
            assert_eq!(back["geometry"], want);
            assert_eq!(back["properties"], json!({"building": "yes", "other_tags": "\"a\"=>\"b\tc\""}));
        }
        let fine = json!({"properties": {}, "geometry": {"type": "Point", "coordinates": [35.85815896834347, 31.7]}});
        assert!(line(&fine, true).is_err() && line(&fine, false).unwrap().is_some());
    }

    /// A finished tree stands for every download that is not on the disk; one of other rules or half made for none.
    #[test]
    fn a_finished_tree_stands_for_the_downloads() {
        let a = std::env::temp_dir().join(format!("iaf-scenery-cut-{}", std::process::id()));
        let dir = a.join(READY);
        std::fs::create_dir_all(&dir).unwrap();
        let here = || downloads().filter(|d| OnDisk::open(&a).get(d).is_some()).count();
        assert_eq!(here(), 0);
        std::fs::write(dir.join("meta.json"), json!({"rules": {"cut": 0}}).to_string()).unwrap();
        assert_eq!(here(), 0);
        std::fs::write(dir.join("meta.json"), json!({"rules": rules(), "downloaded": "2026-10-22"}).to_string())
            .unwrap();
        assert_eq!(here(), downloads().count());
        let places: std::collections::BTreeSet<String> = downloads().map(|d| place(&d)).collect();
        assert_eq!(places.len(), downloads().count(), "each has a place of its own");
        // The download itself comes first.
        let d = downloads().find(|d| d.file.starts_with("eth-")).unwrap();
        let own = a.join("source/scenery").join(d.file);
        std::fs::File::create(&own).unwrap().set_len(d.bytes).unwrap();
        std::fs::write(a.join(format!("source/scenery/{}.ok", d.file)), format!("{}\n", d.sha256)).unwrap();
        assert_eq!(OnDisk::open(&a).get(&d), Some(own));
        std::fs::remove_dir_all(&a).unwrap();
    }
}
