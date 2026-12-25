//! The Baz's canopy rail at the height the photos show. FlightGear's F-15 has the glass's lower edge 33 cm under the
//! eye beside the seat; jet 818's profile (its pilot in the seat, Waddington 2019), jet 802's (Tel Nof 2017) and jet
//! 692's cockpit through its canopy (January 2024) put it 40 to 45 cm under (modern-iaf/docs/research/f15baz.md §3.3).
//! Made from the models [`crate::raam`] wrote, in place, the cockpit's shell and the exterior alike: the rail with the
//! frame's feet and the glass goes down by [`DROP`], the walls between it and the consoles close up, the canopy above
//! stretches, the lines ahead of the windscreen and at the canopy's hinge stay.

use std::path::Path;

use anyhow::{Context, Result, ensure};
use serde_json::Value;

use crate::raam::{BAZ, COCKPIT_FG};

type V = [f32; 3];

/// How far down the rail goes beside the seat (m).
const DROP: f32 = 0.085;
/// The consoles' height, under the eye (m): what is lower stays.
const FOOT: f32 = -0.655;
/// How far over the rail the canopy stretches (m).
const STRETCH: f32 = 0.30;
/// The exterior's nodes inside the cockpit that are no part of its walls.
const INSIDE: &[&str] = &["pilot", "seat"];

fn smooth(a: f32, b: f32, x: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// FlightGear's rail over the way ahead of the eye (m): it rises aft.
fn rail(ahead: f32) -> f32 {
    -0.325 - 0.1 * ahead.clamp(-2.4, 0.5)
}

/// How far down a point goes; `p` about the eye: right, up, aft (m).
pub fn drop(p: V) -> f32 {
    let (side, up, ahead) = (p[0].abs(), p[1], -p[2]);
    let top = rail(ahead);
    let high = if up < top { (up - FOOT) / (top - FOOT) } else { 1.0 - (up - top) / STRETCH };
    let along = smooth(0.95, 0.30, ahead) * smooth(-2.4, -0.4, ahead);
    DROP * high.clamp(0.0, 1.0) * along * smooth(0.33, 0.40, side) * smooth(0.74, 0.66, side)
}

/// The Baz's cockpit shell and exterior in `<assets>`, their rail lowered.
pub fn lower(assets: &Path) -> Result<()> {
    let dir = assets.join(BAZ.dir());
    let desc: Value = serde_json::from_slice(&std::fs::read(dir.join("aircraft.json"))?)?;
    let eye: V = serde_json::from_value(desc["eye"].clone()).context("aircraft.json: eye")?;
    for name in [COCKPIT_FG, desc["model"].as_str().context("aircraft.json: model")?] {
        let path = dir.join(name);
        let glb = warped(std::fs::read(&path)?, eye).with_context(|| name.to_string())?;
        let tmp = path.with_extension("part");
        std::fs::write(&tmp, glb)?;
        std::fs::rename(&tmp, &path)?;
    }
    Ok(())
}

/// The glb with every vertex moved by [`drop`]; `eye` in the models' frame.
fn warped(mut glb: Vec<u8>, eye: V) -> Result<Vec<u8>> {
    ensure!(glb.len() > 28 && &glb[0..4] == b"glTF" && &glb[16..20] == b"JSON", "not a glTF binary");
    let n = u32::from_le_bytes(glb[12..16].try_into()?) as usize;
    let mut doc: Value = serde_json::from_slice(&glb[20..20 + n])?;
    let mut bounds = Vec::new();
    let at = |v: &Value| v.as_u64().unwrap_or(0) as usize;
    for node in doc["nodes"].as_array().context("no nodes")? {
        let Some(mesh) = node["mesh"].as_u64() else { continue };
        if INSIDE.contains(&node["name"].as_str().unwrap_or("")) {
            continue;
        }
        let t: V = serde_json::from_value(node["translation"].clone()).unwrap_or_default();
        for p in doc["meshes"][mesh as usize]["primitives"].as_array().into_iter().flatten() {
            let a = &doc["accessors"][at(&p["attributes"]["POSITION"])];
            ensure!(a["componentType"] == 5126 && a["type"] == "VEC3", "positions not float triples");
            let view = &doc["bufferViews"][at(&a["bufferView"])];
            let step = view["byteStride"].as_u64().unwrap_or(12) as usize;
            let start = 28 + n + at(&view["byteOffset"]) + at(&a["byteOffset"]);
            let (mut lo, mut hi) = (f32::MAX, f32::MIN);
            for i in 0..at(&a["count"]) {
                let o = start + i * step;
                let v = glb.get(o..o + 12).context("positions past the end")?;
                let v = [0, 1, 2].map(|k| f32::from_le_bytes([v[4 * k], v[4 * k + 1], v[4 * k + 2], v[4 * k + 3]]));
                let up = v[1] - drop([0, 1, 2].map(|k| v[k] + t[k] - eye[k]));
                glb[o + 4..o + 8].copy_from_slice(&up.to_le_bytes());
                (lo, hi) = (lo.min(up), hi.max(up));
            }
            bounds.push((at(&p["attributes"]["POSITION"]), lo, hi));
        }
    }
    for (a, lo, hi) in bounds {
        doc["accessors"][a]["min"][1] = lo.into();
        doc["accessors"][a]["max"][1] = hi.into();
    }
    let mut json = serde_json::to_vec(&doc)?;
    json.resize(json.len().next_multiple_of(4), b' ');
    glb.splice(20..20 + n, json.iter().copied());
    let total = glb.len() as u32;
    glb[8..12].copy_from_slice(&total.to_le_bytes());
    glb[12..16].copy_from_slice(&(json.len() as u32).to_le_bytes());
    Ok(glb)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two nodes on the rail beside the seat: the wall goes down with its bounds, the seat stays.
    #[test]
    fn a_glb_is_warped_in_place() {
        let mut doc = serde_json::json!({
            "nodes": [{ "name": "wall", "mesh": 0, "translation": [0.5, 0.0, 0.0] }, { "name": "seat", "mesh": 1 }],
            "meshes": [
                { "primitives": [{ "attributes": { "POSITION": 0 } }] },
                { "primitives": [{ "attributes": { "POSITION": 1 } }] }
            ],
            "accessors": [
                { "bufferView": 0, "componentType": 5126, "type": "VEC3", "count": 1, "min": [0, 0, 0], "max": [0, 0, 0] },
                { "bufferView": 0, "byteOffset": 12, "componentType": 5126, "type": "VEC3", "count": 1 }
            ],
            "bufferViews": [{ "buffer": 0, "byteLength": 24 }]
        })
        .to_string();
        doc.push_str(&" ".repeat(doc.len().next_multiple_of(4) - doc.len()));
        let bin: Vec<u8> =
            [0.0, rail(0.0), 0.0, 0.5, rail(0.0), 0.0].iter().flat_map(|v: &f32| v.to_le_bytes()).collect();
        let mut glb = b"glTF\x02\0\0\0".to_vec();
        glb.extend((28 + doc.len() as u32 + 24).to_le_bytes());
        glb.extend((doc.len() as u32).to_le_bytes());
        glb.extend([b"JSON", doc.as_bytes(), &24u32.to_le_bytes(), b"BIN\0", &bin].concat());

        let out = warped(glb, [0.0; 3]).unwrap();
        let n = u32::from_le_bytes(out[12..16].try_into().unwrap()) as usize;
        assert_eq!(u32::from_le_bytes(out[8..12].try_into().unwrap()) as usize, out.len());
        let y = |i: usize| f32::from_le_bytes(out[28 + n + 12 * i + 4..28 + n + 12 * i + 8].try_into().unwrap());
        assert!((y(0) - (rail(0.0) - DROP)).abs() < 1e-4 && y(1) == rail(0.0), "{} {}", y(0), y(1));
        let doc: Value = serde_json::from_slice(&out[20..20 + n]).unwrap();
        assert!((doc["accessors"][0]["max"][1].as_f64().unwrap() as f32 - y(0)).abs() < 1e-6);
    }

    #[test]
    fn the_rail_goes_down_and_nothing_crosses() {
        assert!((drop([0.5, rail(0.0), 0.0]) - DROP).abs() < 1e-4, "beside the seat, whole");
        for p in [[0.0, -0.3, -0.6], [0.5, FOOT, 0.0], [1.4, -0.4, 0.5], [0.5, -0.4, -1.0], [0.4, -0.1, 2.5]] {
            assert_eq!(drop(p), 0.0, "stays: {p:?}");
        }
        for ahead in [-2.0, -1.0, -0.3, 0.1, 0.5, 0.8] {
            let mut last = f32::MIN;
            for k in 0..140 {
                let up = -0.9 + 0.01 * k as f32;
                let to = up - drop([0.5, up, -ahead]);
                assert!(to > last, "order kept at {ahead} {up}");
                last = to;
            }
        }
    }
}
