//! `IafCityLights`: the city lights at night (iaf_avionics::city_lights, docs/rendering.md §5.1) for
//! `shared/terrain/city_lights.gd`, in blocks of 4 × 4 scenery cells (≈ 10 km). One thread of its own reads a block's
//! cell files (the buildings only), places the lights and stands them on the terrain height field.
//!
//! Frames: `blocks_near` takes the engine world frame (X east, Y north); a block's `origin` is its north-west corner,
//! world frame (Z = 0); its points are Godot axes (x east, y up, z south) relative to it, heights absolute.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Sender, channel};
use std::sync::{LazyLock, Mutex};

use godot::prelude::*;
use iaf_avionics::Vec3;
use iaf_avionics::city_lights::{self, Glow};
use iaf_avionics::scenery::Cell;

use crate::scenery::{ground, origin};

/// A block is this many scenery cells on a side.
const BLOCK: i64 = 4;
/// A block's meshes by the lights' rank: below SHARES[0] (the farthest), below SHARES[1], the rest; city_lights.gd
/// draws them to its FAR_RANGE, MID_RANGE and NEAR_RANGE.
const SHARES: [f32; 3] = [0.02, 0.1, 1.0];

type Points = (PackedVector3Array, PackedColorArray);

/// A made block: its points by mesh (SHARES, the farthest first) and where each mesh ends; None when the terrain
/// under it was not loaded.
type Made = Option<(Vec<[f32; 3]>, Vec<[f32; 4]>, Vec<usize>)>;

/// A cell file: its path and the seed of its lights.
type CellFile = (PathBuf, u32);

struct State {
    /// Block → its cell files: the scenery's and the city lights' own (where the scenery stops).
    blocks: HashMap<(i64, i64), Vec<CellFile>>,
}

static STATE: LazyLock<Mutex<State>> = LazyLock::new(|| Mutex::new(State { blocks: HashMap::new() }));
static MADE: LazyLock<Mutex<HashMap<(i64, i64), Made>>> = LazyLock::new(Default::default);
/// Lamps along the roads too (`set_road_lamps`).
static ROAD_LAMPS: AtomicBool = AtomicBool::new(false);
/// The towns' glow when made (`glow`).
static GLOW: LazyLock<Mutex<Option<Glow>>> = LazyLock::new(Default::default);
/// The glow was asked for since the last `open` (`request_glow`, `want_glow`).
static GLOW_ASKED: AtomicBool = AtomicBool::new(false);
/// The glow's square (m), and the most squares on a side: over a larger box (the whole theatre's lights) the square
/// grows by whole steps of GLOW_M (250 m over the theatre: 3 200 × 4 200, 13 MB).
const GLOW_M: f64 = 125.0;
const GLOW_MAX: f64 = 4500.0;

/// A job of the lights thread.
enum Job {
    /// A block, its meshes 0 to the given one (SHARES).
    Block((i64, i64), usize),
    /// The towns' glow over every cell.
    Glow,
}
/// A job of the lights thread, counted busy from its sending (workers.rs).
type Queued = (Job, crate::workers::Busy);
/// The lights thread's queue.
static QUEUE: LazyLock<Mutex<Sender<Queued>>> = LazyLock::new(|| {
    let (tx, rx) = channel::<Queued>();
    std::thread::spawn(move || {
        while let Ok((job, _busy)) = rx.recv() {
            match job {
                Job::Block(b, mesh) => {
                    let made = make(b, mesh);
                    MADE.lock().unwrap().insert(b, made);
                }
                Job::Glow => *GLOW.lock().unwrap() = Some(glow()),
            }
        }
    });
    Mutex::new(tx)
});

/// Every cell's lights summed per GLOW_M square.
fn glow() -> Glow {
    let (keys, cells): (Vec<(i64, i64)>, Vec<CellFile>) = {
        let s = STATE.lock().unwrap();
        (s.blocks.keys().copied().collect(), s.blocks.values().flatten().cloned().collect())
    };
    let mut b = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
    for &(bi, bj) in &keys {
        let ([x0, y1], [x1, y0]) = (origin(bi * BLOCK, bj * BLOCK), origin((bi + 1) * BLOCK, (bj + 1) * BLOCK));
        b = [b[0].min(x0), b[1].min(y0), b[2].max(x1), b[3].max(y1)];
    }
    let m = GLOW_M * ((b[2] - b[0]).max(b[3] - b[1]) / (GLOW_M * GLOW_MAX)).ceil().max(1.0);
    let mut g = Glow::new(if keys.is_empty() { [0.0; 4] } else { b }, m);
    for (path, seed) in cells {
        if let Some(bs) = Cell::read_buildings(&path) {
            city_lights::lights(&bs, seed).iter().for_each(|l| g.add(l));
        }
    }
    g
}

/// The towns' glow at a world point, 0..1, 0 until made: the real FCR's GM picture shows the towns bright (radar.rs).
pub fn town(p: Vec3) -> f64 {
    GLOW.lock().unwrap().as_ref().map_or(0.0, |g| g.at(p.x, p.y))
}

/// The towns' glow for the GM picture by day: the scenery's cells under `dir` indexed if no flight did (city_lights.gd
/// opens them at night), and the glow made once on the lights thread.
pub fn want_glow(dir: &str) {
    if STATE.lock().unwrap().blocks.is_empty() {
        IafCityLights::open(dir.into());
    }
    if !GLOW_ASKED.swap(true, Ordering::Relaxed) {
        let _ = QUEUE.lock().unwrap().send((Job::Glow, crate::workers::Busy::start()));
    }
}

/// The block's lights of rank below SHARES[mesh], sorted into its meshes 0..=mesh, the farthest first.
fn make(b: (i64, i64), mesh: usize) -> Made {
    let cells = STATE.lock().unwrap().blocks.get(&b).cloned().unwrap_or_default();
    let o = origin(b.0 * BLOCK, b.1 * BLOCK);
    let mut all = Vec::new();
    for (path, seed) in cells {
        if let Some(bs) = Cell::read_buildings(&path) {
            all.extend(city_lights::lights(&bs, seed));
        }
    }
    // The road lamps (Graphics → MORE "Roads" Detailed): the roads' block is the same 4 × 4 cells.
    if ROAD_LAMPS.load(Ordering::Relaxed)
        && let Some(r) = crate::roads::block(b.0 as i32, b.1 as i32)
    {
        let lamps = city_lights::road_lamps(&r, &all);
        all.extend(lamps);
    }
    let mut meshes = vec![Vec::new(); mesh + 1];
    for l in all {
        let Some(k) = SHARES[..=mesh].iter().position(|&s| l.rank < s) else { continue };
        let (x, y) = (l.at[0] as f64, l.at[1] as f64);
        let h = ground(Vec3::new(x, y, 0.0))?;
        let p = [(x - o[0]) as f32, (h + l.up as f64) as f32, -(y - o[1]) as f32];
        meshes[k].push((p, [l.color[0], l.color[1], l.color[2], l.rank]));
    }
    let ends = meshes.iter().scan(0, |n, m| {
        *n += m.len();
        Some(*n)
    });
    let ends = ends.collect();
    let (p, c) = meshes.into_iter().flatten().unzip();
    Some((p, c, ends))
}

fn points(p: &[[f32; 3]], c: &[[f32; 4]]) -> Points {
    (
        p.iter().map(|v| Vector3::new(v[0], v[1], v[2])).collect(),
        c.iter().map(|v| Color::from_rgba(v[0], v[1], v[2], v[3])).collect(),
    )
}

/// The cell files under `dir` by block: the scenery's (`L1`) and the city lights' own where the scenery stops
/// (`lights/L1`, `iaf-scenery lights`).
fn index(dir: &std::path::Path, blocks: &mut HashMap<(i64, i64), Vec<CellFile>>) {
    for (sub, salt) in [("L1", 0u32), ("lights/L1", 0x5bd1_e995)] {
        for e in std::fs::read_dir(dir.join(sub)).into_iter().flatten().flatten() {
            let name = e.file_name().to_string_lossy().into_owned();
            let ij = name.strip_prefix("s_").and_then(|n| n.strip_suffix(".bin")).and_then(|n| n.split_once('_'));
            if let Some((Ok(i), Ok(j))) = ij.map(|(i, j)| (i.parse::<i64>(), j.parse::<i64>())) {
                let seed = (i as u32).wrapping_mul(7919) ^ j as u32 ^ salt;
                blocks.entry((i.div_euclid(BLOCK), j.div_euclid(BLOCK))).or_default().push((e.path(), seed));
            }
        }
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafCityLights {}

#[godot_api]
impl IafCityLights {
    /// Indexes the cell files under `dir` (`assets/converted/scenery`) by block (`index`); the number of blocks.
    #[func]
    fn open(dir: GString) -> i64 {
        let mut blocks: HashMap<(i64, i64), Vec<CellFile>> = HashMap::new();
        index(&PathBuf::from(dir.to_string()), &mut blocks);
        let n = blocks.len() as i64;
        *STATE.lock().unwrap() = State { blocks };
        MADE.lock().unwrap().clear();
        *GLOW.lock().unwrap() = None;
        GLOW_ASKED.store(false, Ordering::Relaxed);
        n
    }

    /// Indexes a scenery folder beside the one `open` read, in its frame and keys (Modern IAF's Epic Fury map:
    /// `converted/terrain/iran/scenery`); the number of blocks now. Its blocks are made from now on.
    #[func]
    fn add_dir(dir: GString) -> i64 {
        let mut s = STATE.lock().unwrap();
        index(&PathBuf::from(dir.to_string()), &mut s.blocks);
        *GLOW.lock().unwrap() = None;
        GLOW_ASKED.store(false, Ordering::Relaxed);
        s.blocks.len() as i64
    }

    /// Lamps along the lit roads too (iaf_avionics::city_lights::road_lamps; the road layer opened by `IafRoads.open`):
    /// the blocks made from now on (city_lights.gd makes its blocks again when this changes).
    #[func]
    fn set_road_lamps(on: bool) {
        ROAD_LAMPS.store(on, Ordering::Relaxed);
    }

    /// The blocks whose square lies within `range` m of the world point (x, y): [bi, bj, distance m] per block. With
    /// the road lamps, the road layer's blocks too (lamps along their roads where there are no buildings: outside
    /// Israel).
    #[func]
    fn blocks_near(x: f64, y: f64, range: f64) -> PackedInt32Array {
        let s = STATE.lock().unwrap();
        let mut out = PackedInt32Array::new();
        let roads = if ROAD_LAMPS.load(Ordering::Relaxed) { crate::roads::block_keys() } else { Vec::new() };
        let roads = roads.into_iter().map(|(i, j)| (i as i64, j as i64)).filter(|b| !s.blocks.contains_key(b));
        for (bi, bj) in s.blocks.keys().copied().chain(roads) {
            let [x0, y1] = origin(bi * BLOCK, bj * BLOCK);
            let [x1, y0] = origin((bi + 1) * BLOCK, (bj + 1) * BLOCK);
            let d = (x - x.clamp(x0, x1)).hypot(y - y.clamp(y0, y1));
            if d <= range {
                out.extend([bi as i32, bj as i32, d as i32]);
            }
        }
        out
    }

    /// Makes the block's lights on the lights thread (`take` hands them over): its meshes 0 (the farthest lights) to
    /// `mesh` (2: every light).
    #[func]
    fn request(bi: i64, bj: i64, mesh: i64) {
        // The thread lives as long as the process (a std thread: nothing for Godot's pool to wait for at quit).
        let mesh = mesh.clamp(0, SHARES.len() as i64 - 1) as usize;
        let _ = QUEUE.lock().unwrap().send((Job::Block((bi, bj), mesh), crate::workers::Busy::start()));
    }

    /// The requested block: {} while it is made; {retry: true} when the terrain under it was not loaded (request
    /// again later); else {origin: Vector3 (world), meshes: [[PackedVector3Array, PackedColorArray], ...] (mesh 0 to
    /// the one asked)}: colour × brightness in RGB, the light's rank in A.
    #[func]
    fn take(bi: i64, bj: i64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(made) = MADE.lock().unwrap().remove(&(bi, bj)) else { return d };
        let Some((p, c, ends)) = made else {
            d.set("retry", true);
            return d;
        };
        let [x, y] = origin(bi * BLOCK, bj * BLOCK);
        d.set("origin", Vector3::new(x as f32, y as f32, 0.0));
        let mut meshes = VarArray::new();
        let mut a = 0;
        for e in ends {
            let (mp, mc) = points(&p[a..e], &c[a..e]);
            meshes.push(&varray![&mp, &mc].to_variant());
            a = e;
        }
        d.set("meshes", &meshes);
        d
    }

    /// Starts making the towns' glow on the lights thread (after the blocks asked so far).
    #[func]
    fn request_glow() {
        GLOW_ASKED.store(true, Ordering::Relaxed);
        let _ = QUEUE.lock().unwrap().send((Job::Glow, crate::workers::Busy::start()));
    }

    /// The towns' glow once made, else {}: {bytes: one per square (R8, row 0 north), w, h, x0: west edge, y1: north
    /// edge (world m), m: the square's side}.
    #[func]
    fn glow() -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(g) = GLOW.lock().unwrap().as_ref() {
            d.set("bytes", &PackedByteArray::from(g.bytes().as_slice()));
            d.set("w", g.w as i64);
            d.set("h", g.h as i64);
            d.set("x0", g.x0);
            d.set("y1", g.y1);
            d.set("m", g.m);
        }
        d
    }
}
