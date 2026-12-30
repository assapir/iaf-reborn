//! `IafScenery`: the buildings and trees over the Survey of Israel 2 m photo (iaf_avionics::scenery,
//! docs/scenery.md §2), one process-wide store `shared/terrain/scenery.gd` loads cells into. `world::terrain` adds its
//! tops to `mission_ground`, so every Rust weapon / sensor sees roofs and trees.
//!
//! Frames: `cell_origin` and every point passed in are the engine world frame (X east, Y north, Z up); mesh vertices
//! and tree transforms are Godot axes (x east, y up, z south) relative to `cell_origin`, heights absolute.

use std::collections::{HashMap, VecDeque};
use std::sync::{LazyLock, Mutex, RwLock};

use godot::classes::mesh::ArrayType;
use godot::prelude::*;
use iaf_avionics::Vec3;
use iaf_avionics::scenery::base_buildings::{self, Site};
use iaf_avionics::scenery::{self, Cell, Clearing, Colours, Mesh, Model, Scenery};

use crate::heights::FIELD;
use crate::world::vec3;

pub static SCENERY: LazyLock<RwLock<Scenery>> = LazyLock::new(Default::default);

/// A cell's meshes and trees made off the main thread (`prepare`), handed over one piece per call (`take_next`):
/// None when the terrain under it was not loaded.
enum Piece {
    Near(Mesh),
    Far(Mesh),
    Trees(Vec<(scenery::TreeKind, Vec<f32>)>),
    Roofs(Vec<(scenery::RoofItem, Vec<f32>)>),
}
type Built = Option<VecDeque<Piece>>;

/// The cells' builds by cell: each has the token `start` gave it, and its result once made. A build whose cell was
/// dropped or started again meanwhile is refused, so a late one cannot replace a queue already being taken (its
/// pieces would be drawn twice).
#[derive(Default)]
struct Builds {
    last: u64,
    cells: HashMap<(i64, i64), (u64, Option<Built>)>,
}

impl Builds {
    fn start(&mut self, k: (i64, i64)) -> u64 {
        self.last += 1;
        self.cells.insert(k, (self.last, None));
        self.last
    }

    fn finish(&mut self, k: (i64, i64), token: u64, built: Built) {
        if let Some(c) = self.cells.get_mut(&k).filter(|c| c.0 == token) {
            c.1 = Some(built);
        }
    }

    /// `IafScenery.prepared`.
    fn state(&mut self, k: (i64, i64)) -> i64 {
        match self.cells.get(&k) {
            Some((_, Some(Some(_)))) => 1,
            Some((_, Some(None))) => {
                self.cells.remove(&k);
                -1
            }
            _ => 0,
        }
    }
}

/// The side (m) of the tiles a cell's trees and roof items are drawn in: Godot culls each tile by its own distance, not
/// the whole cell's; the shaders then cut each tree or item by its own (scenery.gd).
const TILE_M: f64 = 500.0;
/// The buildings' tiles (m): smaller, so Godot culls more of the buildings off screen or beyond their model's reach
/// (half the GPU time of the near buildings' shadows over Tel Aviv, modern-iaf/docs/scenery.md §6).
const BUILDING_TILE_M: f64 = 250.0;

/// Vertices per uploaded mesh: a dense cell reaches the GPU over several frames.
const CHUNK_VERTICES: usize = 60_000;
static BUILDS: LazyLock<Mutex<Builds>> = LazyLock::new(Default::default);

/// The vertices' colours by `colours` (`IafScenery.prepare`): 0 the 1998 photo's, 1 the modern photo's, 2 Modern IAF's
/// (the roofs the air photo's median, the walls its 2 m ring: `scenery::Colours::Ring`).
fn colours(c: i64) -> Colours {
    match c {
        1 => Colours::Modern,
        2 => Colours::Ring,
        _ => Colours::Look1998,
    }
}

/// `detailed`: Scenery = Detailed (the walls' streets and the roof clutter, docs/scenery.md §3.3); `far_light`: Far
/// towns = Light (the far mesh of a dense cell holds its tall and large buildings only, `scenery::far_light_keeps`).
fn build(i: i64, j: i64, colours: Colours, detailed: bool, far_light: bool) -> Built {
    // A copy: holding the store's read lock through the build would stall the main thread's drop_cell (a write).
    let c = SCENERY.read().unwrap().cell(i, j)?.clone();
    let (c, o) = (&c, origin(i, j));
    let model = if detailed { Model::Detailed } else { Model::Near };
    let near = scenery::mesh_chunks(c, o, model, colours, &ground, BUILDING_TILE_M, CHUNK_VERTICES)?;
    let far_model = if far_light { Model::FarLight } else { Model::Far };
    let far = scenery::mesh_chunks(c, o, far_model, colours, &ground, BUILDING_TILE_M, CHUNK_VERTICES)?;
    let trees = scenery::tree_tiles(c, o, TILE_M as f32, &ground)?;
    let mut q: VecDeque<Piece> = near.into_iter().map(Piece::Near).chain(far.into_iter().map(Piece::Far)).collect();
    q.push_back(Piece::Trees(trees));
    if detailed {
        q.push_back(Piece::Roofs(scenery::roof_tiles(c, o, TILE_M as f32, &ground)?));
    }
    Some(q)
}

fn arrays(m: &Mesh) -> VarArray {
    if m.index.is_empty() {
        return VarArray::new();
    }
    let mut a: Vec<Variant> = vec![Variant::nil(); ArrayType::MAX.ord() as usize];
    a[ArrayType::VERTEX.ord() as usize] = v3(&m.vertex).to_variant();
    a[ArrayType::NORMAL.ord() as usize] = v3(&m.normal).to_variant();
    a[ArrayType::TEX_UV.ord() as usize] = v2(&m.uv).to_variant();
    a[ArrayType::TEX_UV2.ord() as usize] = v2(&m.uv2).to_variant();
    let colors: PackedColorArray = m.color.iter().map(|c| Color::from_rgba(c[0], c[1], c[2], c[3])).collect();
    a[ArrayType::COLOR.ord() as usize] = colors.to_variant();
    let custom: PackedFloat32Array = m.custom0.iter().flatten().copied().collect();
    a[ArrayType::CUSTOM0.ord() as usize] = custom.to_variant();
    a[ArrayType::INDEX.ord() as usize] = PackedInt32Array::from(m.index.as_slice()).to_variant();
    a.into_iter().collect()
}

/// `IafScenery.top`: the scenery's height above ground at a world point; 0 where none stands.
pub(crate) fn top(w: Vector3) -> f64 {
    SCENERY.read().unwrap().top(w.x.into(), w.y.into(), &ground)
}

/// The first building or tree between two world points: what stops Modern IAF's bombs (`iaf_avionics::bombs::Solid`).
pub(crate) fn solid(a: Vec3, b: Vec3) -> Option<Vec3> {
    let d = (b - a).try_normalize()?;
    SCENERY.read().unwrap().ray(a, d, a.distance(b), &ground).map(|t| a + d * t)
}

pub(crate) fn ground(p: Vec3) -> Option<f64> {
    FIELD.read().unwrap().height(p)
}

/// The world (X, Y) of a level-1 node's north-west corner (terrain meta: level 0 spans node_pixels units).
pub(crate) fn origin(i: i64, j: i64) -> [f64; 2] {
    let m = FIELD.read().unwrap().meta();
    let span = 2.0 * m.node_pixels as f64;
    [i as f64 * span * m.m_per_unit + m.x_shift, m.y_shift - j as f64 * span * m.m_per_unit]
}

fn v3(v: &[[f32; 3]]) -> PackedVector3Array {
    v.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect()
}

fn v2(v: &[[f32; 2]]) -> PackedVector2Array {
    v.iter().map(|p| Vector2::new(p[0], p[1])).collect()
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafScenery {}

#[godot_api]
impl IafScenery {
    /// Reads a cell file (`assets/converted/scenery/L1/s_<i>_<j>.bin`); false when it is missing or unreadable.
    #[func]
    fn load_cell(path: GString, i: i64, j: i64) -> bool {
        let Some(cell) = std::fs::read(path.to_string()).ok().and_then(|d| Cell::decode(&d)) else { return false };
        SCENERY.write().unwrap().insert(i, j, cell);
        true
    }

    /// Keeps rectangles of the ground free of the scenery's buildings and trees until the next call (none: `[]`), for a
    /// mission's own buildings (modern-iaf/flight/range.gd). `rows`: 5 numbers each: world X, Y of the middle, grid
    /// heading (degrees), width across it and length along it (m). Set before the cells there are drawn.
    #[func]
    fn set_clearings(rows: PackedFloat64Array) {
        let c = rows.as_slice().as_chunks::<5>().0.iter();
        let c = c.map(|r| Clearing { at: [r[0], r[1]], heading: r[2], half: [r[3] / 2.0, r[4] / 2.0] }).collect();
        SCENERY.write().unwrap().set_clearings(c);
    }

    #[func]
    fn drop_cell(i: i64, j: i64) {
        SCENERY.write().unwrap().remove(i, j);
        BUILDS.lock().unwrap().cells.remove(&(i, j));
    }

    /// The cell's mesh origin, world frame (Z = 0); needs `IafHeights.set_meta` first.
    #[func]
    fn cell_origin(i: i64, j: i64) -> Vector3 {
        let [x, y] = origin(i, j);
        Vector3::new(x as f32, y as f32, 0.0)
    }

    /// Starts making the cell's meshes and trees on a thread of its own (the main thread only copies them out);
    /// `prepared` tells when they are done. `detailed`: Scenery = Detailed (the facades' streets, the roof clutter);
    /// `far_light`: Far towns = Light (docs/scenery.md §3.1); `colours` as `colours()`.
    #[func]
    fn prepare(i: i64, j: i64, colours: i64, detailed: bool, far_light: bool) {
        let busy = crate::workers::Busy::start();
        let token = BUILDS.lock().unwrap().start((i, j));
        std::thread::spawn(move || {
            let _busy = busy;
            let b = build(i, j, self::colours(colours), detailed, far_light);
            BUILDS.lock().unwrap().finish((i, j), token, b);
        });
    }

    /// 1 when `prepare` finished the cell (pieces wait in `take_next`), −1 when it could not (the terrain under it not
    /// loaded yet: prepare again), 0 while it runs. A −1 is reported once.
    #[func]
    fn prepared(i: i64, j: i64) -> i64 {
        BUILDS.lock().unwrap().state((i, j))
    }

    /// The prepared cell's next piece, {} when none is left: {near: true, arrays} or {near: false, arrays} (a chunk of
    /// the near / far buildings for `ArrayMesh.add_surface_from_arrays`, Mesh.ARRAY_MAX arrays: VERTEX, NORMAL, COLOR,
    /// TEX_UV, TEX_UV2, CUSTOM0 (RGBA float: the building's centre at its base), INDEX; one `BUILDING_TILE_M` tile, at most
    /// `CHUNK_VERTICES`), or {trees: [[kind (TreeKind as int), PackedFloat32Array of
    /// TRANSFORM_3D rows, 12 floats each, for a 10 m model] per `TILE_M` tile and kind]}, or (Detailed only) {roofs: [[item
    /// (RoofItem as int), PackedFloat32Array of TRANSFORM_3D rows and a colour, 16 floats each] per tile and item]}.
    /// Near = parapets, gabled and dome roofs; far = bare prisms.
    #[func]
    fn take_next(i: i64, j: i64) -> VarDictionary {
        let mut builds = BUILDS.lock().unwrap();
        let mut d = VarDictionary::new();
        let Some((_, Some(Some(q)))) = builds.cells.get_mut(&(i, j)) else { return d };
        loop {
            match q.pop_front() {
                None => {
                    builds.cells.remove(&(i, j));
                    return d;
                }
                Some(Piece::Near(m) | Piece::Far(m)) if m.index.is_empty() => continue,
                Some(Piece::Near(m)) => {
                    d.set("near", true);
                    d.set("arrays", &arrays(&m));
                }
                Some(Piece::Far(m)) => {
                    d.set("near", false);
                    d.set("arrays", &arrays(&m));
                }
                Some(Piece::Trees(t)) => {
                    let tiles: VarArray = t
                        .iter()
                        .map(|(k, r)| varray![*k as i64, &PackedFloat32Array::from(r.as_slice())].to_variant())
                        .collect();
                    d.set("trees", &tiles);
                }
                Some(Piece::Roofs(t)) => {
                    let tiles: VarArray = t
                        .iter()
                        .map(|(k, r)| varray![*k as i64, &PackedFloat32Array::from(r.as_slice())].to_variant())
                        .collect();
                    d.set("roofs", &tiles);
                }
            }
            return d;
        }
    }

    /// A base's buildings and hangars (airbases.json `furniture`; `base_buildings`) as one mesh in the towns' format
    /// (`take_next`), for the towns' material, relative to the world point (`ox`, `oy`). `kinds`: each one's kind and
    /// OpenStreetMap tag ("building house"); `rows`: 6 numbers each: world X, Y, the ground's height at its middle, grid
    /// heading (degrees), length along it and across (m). `detailed`: Scenery = Detailed.
    #[func]
    fn base_buildings(
        kinds: PackedStringArray,
        rows: PackedFloat64Array,
        ox: f64,
        oy: f64,
        detailed: bool,
    ) -> VarArray {
        let sites: Vec<Site> = kinds
            .as_slice()
            .iter()
            .zip(rows.as_slice().as_chunks::<6>().0)
            .map(|(k, r)| Site::new(&k.to_string(), [r[0], r[1]], r[2], r[3], [r[4], r[5]]))
            .collect();
        arrays(&base_buildings::mesh(&sites, [ox, oy], detailed, &ground))
    }

    /// The top of the control tower of the furniture row's `tag`, its mast included (m over the ground).
    #[func]
    fn tower_top(tag: GString) -> f64 {
        base_buildings::tower_top(&tag.to_string())
    }

    /// The scenery's height above ground (m) at a world point; 0 where none stands.
    #[func]
    fn top(w: Vector3) -> f64 {
        top(w)
    }

    /// The distance along a world-frame ray to the first building or tree within `max`, −1 for none.
    #[func]
    fn ray(from: Vector3, dir: Vector3, max: f64) -> f64 {
        SCENERY.read().unwrap().ray(vec3(from), vec3(dir), max, &ground).unwrap_or(-1.0)
    }

    /// The building nearest a world point (X, Y) within `r` m: {id, centroid (Vector2 world), height, area}, or {}.
    #[func]
    fn nearest(x: f64, y: f64, r: f64) -> VarDictionary {
        SCENERY.read().unwrap().nearest(x, y, r).map_or_else(VarDictionary::new, |f| {
            vdict! {
                "id" => f.id.as_str(),
                "centroid" => crate::world::v2(f.centroid),
                "height" => f.height,
                "area" => f.area,
            }
        })
    }

    /// Marks a building ("<i>_<j>:<index>") damaged or whole; kept across cell loads.
    #[func]
    fn set_damaged(id: GString, damaged: bool) {
        SCENERY.write().unwrap().set_damaged(&id.to_string(), damaged);
    }

    /// A bomb's, missile's or rocket's blast of radius `r` at a world point (docs/scenery.md §4): damages the building
    /// it meets and returns its id, "" for none.
    #[func]
    fn blast(w: Vector3, r: f64) -> GString {
        GString::from(SCENERY.write().unwrap().blast(vec3(w), r, &ground).unwrap_or_default().as_str())
    }

    #[func]
    fn is_damaged(id: GString) -> bool {
        SCENERY.read().unwrap().is_damaged(&id.to_string())
    }

    /// One byte per building of a loaded cell, 1 = damaged (UV2.x indexes it).
    #[func]
    fn damage_index(i: i64, j: i64) -> PackedByteArray {
        PackedByteArray::from(SCENERY.read().unwrap().damage_index(i, j).as_slice())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A cell dropped and prepared again while its first build still runs: the first one's late result is refused.
    #[test]
    fn a_late_build_of_a_dropped_cell_is_refused() {
        let (mut b, k) = (Builds::default(), (1, 2));
        let first = b.start(k);
        b.cells.remove(&k);
        b.finish(k, first, Some(VecDeque::new()));
        assert_eq!(b.state(k), 0, "dropped: nothing kept");
        let second = b.start(k);
        b.finish(k, first, Some(VecDeque::new()));
        assert_eq!(b.state(k), 0, "the first build is not the second's");
        b.finish(k, second, Some(VecDeque::from([Piece::Roofs(vec![])])));
        b.finish(k, first, Some(VecDeque::new()));
        assert!(matches!(&b.cells[&k].1, Some(Some(q)) if q.len() == 1), "the queue being taken stays");
        let third = b.start(k);
        b.finish(k, third, None);
        assert_eq!((b.state(k), b.state(k)), (-1, 0), "reported once");
    }
}
