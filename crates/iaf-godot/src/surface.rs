//! `IafSurface`: terraintype.dat's surface flags (iaf_formats::terrain_types) rasterised around the camera for the
//! terrain shader (`terrain/render_options.gd`: the close up's airbases, the water's inland water).

use std::sync::{LazyLock, RwLock};

use godot::prelude::*;
use iaf_formats::terrain_types::{RUNWAY, TerrainTypes};

/// The theatre's terraintype.dat and the trees beside it (Modern IAF's Epic Fury map, `add`).
#[derive(Default)]
struct Types {
    theatre: Option<TerrainTypes>,
    /// Each answers outside `rect` (the theatre's [x0, y0, x1, y1]), the first one added first.
    // ponytail: one rect for all; a rect of its own each when a second map is beside the theatre.
    extra: Vec<TerrainTypes>,
    rect: [f64; 4],
}

impl Types {
    fn at(&self, x: f64, y: f64) -> i32 {
        let r = self.rect;
        let inside = (r[0]..r[2]).contains(&x) && (r[1]..r[3]).contains(&y);
        match (self.extra.first(), &self.theatre) {
            (Some(e), _) if !inside => e.at(x, y),
            (_, Some(t)) => t.at(x, y),
            _ => 0,
        }
    }
}

/// One set for the process.
static TYPES: LazyLock<RwLock<Types>> = LazyLock::new(Default::default);

/// The surface flags at engine metres (X east, Y north): terraintype.dat, through the base moves in World scale
/// Real (`bases.rs`); 0 without the file.
pub fn at(x: f64, y: f64) -> i32 {
    let t = TYPES.read().unwrap();
    match &*crate::bases::MOVES.read().unwrap() {
        Some(m) => m.surface([x, y], |x, y| t.at(x, y)),
        None => t.at(x, y),
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafSurface {}

#[godot_api]
impl IafSurface {
    /// Reads terraintype.dat (the trees `add` put beside it are dropped); false when it is missing or bad (the raster
    /// is then all land).
    #[func]
    fn load(path: GString) -> bool {
        let t = std::fs::read(path.to_string()).ok().and_then(|d| TerrainTypes::parse(&d).ok());
        let ok = t.is_some();
        *TYPES.write().unwrap() = Types { theatre: t, ..Types::default() };
        ok
    }

    /// Adds the surface types of a tree beside the theatre (Modern IAF's Epic Fury map, `sim_terrain::iran::SURFACE`):
    /// they answer outside the theatre's `rect` [x0, y0, x1, y1] (engine metres). False when missing or bad.
    #[func]
    fn add(path: GString, rect: PackedFloat64Array) -> bool {
        let r = rect.as_slice();
        let t = std::fs::read(path.to_string()).ok().and_then(|d| TerrainTypes::parse(&d).ok());
        let (Some(t), [x0, y0, x1, y1]) = (t, r) else { return false };
        let mut g = TYPES.write().unwrap();
        g.extra.push(t);
        g.rect = [*x0, *y0, *x1, *y1];
        true
    }

    /// An `n` × `n` RG8 image of `cell` m texels whose (0, 0) texel's north-west corner is at engine metres (x0, y0),
    /// rows running south: R = water (islands excluded), G = airbase (runway flag).
    #[func]
    fn raster_rg8(x0: f64, y0: f64, cell: f64, n: i64) -> PackedByteArray {
        let n = n.max(0) as usize;
        let t = TYPES.read().unwrap();
        if t.theatre.is_none() && t.extra.is_empty() {
            return PackedByteArray::from(vec![0u8; 2 * n * n]);
        }
        let px = |m: i32| [if TerrainTypes::is_water(m) { 255 } else { 0 }, if m & RUNWAY != 0 { 255 } else { 0 }];
        let moves = crate::bases::MOVES.read().unwrap();
        let flags = (0..n * n).map(|k| {
            let p = [x0 + ((k % n) as f64 + 0.5) * cell, y0 - ((k / n) as f64 + 0.5) * cell];
            match &*moves {
                Some(m) => m.surface(p, |x, y| t.at(x, y)),
                None => t.at(p[0], p[1]),
            }
        });
        PackedByteArray::from(flags.flat_map(px).collect::<Vec<u8>>())
    }
}
