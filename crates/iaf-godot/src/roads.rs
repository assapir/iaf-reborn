//! `IafRoads`: OpenStreetMap's roads and railways of the theatre (iaf_avionics::roads, docs/scenery.md §6), one
//! process-wide store over `assets/converted/roads`: `main.bin` (motorway to secondary, whole theatre) loaded at
//! `open`, the blocks (`L3/r_<i>_<j>.bin`, every class, about 10 km) read when a query needs them. Every point is
//! engine metres, X east / Y north (a Vector2), no height. Classes: `CLASS_*` of iaf_avionics::roads (0 motorway …
//! 7 track, 8 rail); `max_class` keeps that class and the more important ones. A query up to secondary reads
//! `main.bin`; a finer one the blocks.

use std::collections::{HashMap, VecDeque};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Sender, channel};
use std::sync::{Arc, LazyLock, Mutex};

use crate::world::v2;
use godot::prelude::*;
use iaf_avionics::roads::*;

/// A block range: its first and last block.
type Blocks = ((i32, i32), (i32, i32));

struct Store {
    dir: PathBuf,
    /// Layers beside it in the same frame (`add_dir`: Modern IAF's Epic Fury map), read for a block `dir` lacks.
    extra: Vec<PathBuf>,
    /// The frame the blocks are cut in (`manifest.json` "frame"; the 1998 game's without it).
    frame: Frame,
    main: Option<Arc<Roads>>,
    /// Blocks read (None: no file there), oldest first in `order`.
    blocks: HashMap<(i32, i32), Option<Arc<Roads>>>,
    order: VecDeque<(i32, i32)>,
    /// The last blocks merged (their first and last block) for a route: the mission editor's routes ask again and
    /// again around the same place.
    merged: Option<(Blocks, Arc<Roads>)>,
    /// Every block with a file (`L3/r_<i>_<j>.bin`).
    keys: Vec<(i32, i32)>,
}

/// Blocks kept in memory (a dense block is about 2 MB on disk).
// ponytail: oldest-first eviction; an LRU if streaming shows re-reads.
const KEEP_BLOCKS: usize = 96;
/// A route on the blocks covers the box of its ends grown by this (m), at most MAX_ROUTE_BLOCKS blocks.
const ROUTE_PAD_M: f64 = 5000.0;
const MAX_ROUTE_BLOCKS: usize = 64;

static STORE: Mutex<Option<Store>> = Mutex::new(None);

/// The blocks with a file, once the layer is open (the city lights' road lamps beyond their own blocks).
pub(crate) fn block_keys() -> Vec<(i32, i32)> {
    STORE.lock().unwrap().as_ref().map(|s| s.keys.clone()).unwrap_or_default()
}

/// The block (level-3 node) holding an engine point.
fn block_at(f: Frame, p: [f64; 2]) -> (i32, i32) {
    let (i, j) = f.node_of(BLOCK_LEVEL, p);
    (i as i32, j as i32)
}

fn frame() -> Frame {
    STORE.lock().unwrap().as_ref().map_or(GAME, |s| s.frame)
}

fn main() -> Option<Arc<Roads>> {
    STORE.lock().unwrap().as_ref()?.main.clone()
}

/// Block (i, j), read when not kept (None: no file there). The file is read outside the lock: the city lights' and
/// the road mask's threads read blocks while the game asks its own queries.
pub(crate) fn block(i: i32, j: i32) -> Option<Arc<Roads>> {
    let dir = {
        let g = STORE.lock().unwrap();
        let s = g.as_ref()?;
        if let Some(r) = s.blocks.get(&(i, j)) {
            return r.clone();
        }
        std::iter::once(s.dir.clone()).chain(s.extra.iter().cloned()).collect::<Vec<_>>()
    };
    // A block on the edge of two layers' areas is in both, each with its part of the roads: merged.
    let parts: Vec<Roads> = dir.iter().filter_map(|d| Roads::load(&d.join(format!("L3/r_{i}_{j}.bin")))).collect();
    let r = match parts.len() {
        0 => None,
        1 => parts.into_iter().next(),
        _ => Some(Roads::merge(&parts.iter().collect::<Vec<_>>())),
    }
    .map(Arc::new);
    let mut g = STORE.lock().unwrap();
    let s = g.as_mut()?;
    if s.blocks.insert((i, j), r.clone()).is_none() {
        s.order.push_back((i, j));
        while s.order.len() > KEEP_BLOCKS {
            let old = s.order.pop_front().unwrap();
            s.blocks.remove(&old);
        }
    }
    r
}

/// The blocks a road layer holds: its `L3/r_<i>_<j>.bin` files.
fn layer_keys(dir: &std::path::Path) -> Vec<(i32, i32)> {
    std::fs::read_dir(dir.join("L3"))
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            let name = e.file_name().to_string_lossy().into_owned();
            let (i, j) = name.strip_prefix("r_")?.strip_suffix(".bin")?.split_once('_')?;
            Some((i.parse().ok()?, j.parse().ok()?))
        })
        .collect()
}

/// The blocks meeting the rect, read as needed.
fn blocks(min: [f64; 2], max: [f64; 2]) -> Vec<Arc<Roads>> {
    // Block j grows southwards: the rect's north edge is the least j.
    let f = frame();
    let (a, b) = (block_at(f, [min[0], max[1]]), block_at(f, [max[0], min[1]]));
    (a.1..=b.1).flat_map(|j| (a.0..=b.0).filter_map(move |i| block(i, j))).collect()
}

/// The ground's road mask (docs/rendering.md §1.8): MASK_N² texels of mask_m() m, made on a thread of its own.
const MASK_N: usize = 2048;
const MARKS_M: f64 = 2.0;
/// The mask's texel: 2 m (4.1 km across), or with `set_far_mask` (Modern IAF: the roads out to the buildings' range,
/// modern-iaf/docs/scenery.md §7) 6 m (12.3 km).
static FAR_MASK: AtomicBool = AtomicBool::new(false);
fn mask_m() -> f64 {
    if FAR_MASK.load(Ordering::Relaxed) { 6.0 } else { 2.0 }
}
/// The marking mask (iaf_avionics::roads::marks): MARKS_N² texels of MARKS_M m on the same centre.
const MARKS_N: usize = 1024;
/// A made mask: its centre (engine metres), its texel (m), its bytes (iaf_avionics::roads::mask) and the marking mask's.
type MadeMask = ([f64; 2], f64, Vec<u8>, Vec<u8>);
static MASK: Mutex<Option<MadeMask>> = Mutex::new(None);
/// The marking mask of the road mask handed over last, until `take_marks`: its centre and bytes.
static MARKS: Mutex<Option<([f64; 2], Vec<u8>)>> = Mutex::new(None);
/// A centre asked of the mask thread, counted busy from its sending (workers.rs).
type MaskJob = ([f64; 2], crate::workers::Busy);
/// The mask thread's queue.
static MASK_QUEUE: LazyLock<Mutex<Sender<MaskJob>>> = LazyLock::new(|| {
    let (tx, rx) = channel::<MaskJob>();
    std::thread::spawn(move || {
        while let Ok(mut job) = rx.recv() {
            // Only the latest centre asked counts.
            while let Ok(n) = rx.try_recv() {
                job = n;
            }
            let c = job.0;
            let m = mask_m();
            let half = MASK_N as f64 * m * 0.5;
            let parts = blocks([c[0] - half, c[1] - half], [c[0] + half, c[1] + half]);
            let parts = parts.iter().map(Arc::as_ref).collect::<Vec<_>>();
            let bytes = mask(&parts, c[0] - half, c[1] + half, m, MASK_N);
            let h2 = MARKS_N as f64 * MARKS_M * 0.5;
            let mk = marks(&parts, c[0] - h2, c[1] + h2, MARKS_M, MARKS_N);
            *MASK.lock().unwrap() = Some((c, m, bytes, mk));
        }
    });
    Mutex::new(tx)
});

/// The roads to answer a `max_class` query around the rect: `main.bin`, or the blocks merged.
fn graph_for(min: [f64; 2], max: [f64; 2], max_class: u8) -> Option<Arc<Roads>> {
    if max_class <= MAIN_CLASS {
        return main();
    }
    let f = frame();
    let (a, b) = (block_at(f, [min[0], max[1]]), block_at(f, [max[0], min[1]]));
    if ((b.0 - a.0 + 1) * (b.1 - a.1 + 1)) as usize > MAX_ROUTE_BLOCKS {
        return None;
    }
    if let Some(m) = STORE.lock().unwrap().as_ref()?.merged.as_ref().filter(|m| m.0 == (a, b)) {
        return Some(m.1.clone());
    }
    let parts = blocks(min, max);
    let r = Arc::new(Roads::merge(&parts.iter().map(Arc::as_ref).collect::<Vec<_>>()));
    STORE.lock().unwrap().as_mut()?.merged = Some(((a, b), r.clone()));
    Some(r)
}

/// The roads for a route from `a` to `b`: around the box of the ends grown by ROUTE_PAD_M (None: too many blocks
/// for a class finer than secondary, or no road data).
pub(crate) fn route_graph(a: [f64; 2], b: [f64; 2], max_class: u8) -> Option<Arc<Roads>> {
    let pad = ROUTE_PAD_M;
    let lo = [a[0].min(b[0]) - pad, a[1].min(b[1]) - pad];
    let hi = [a[0].max(b[0]) + pad, a[1].max(b[1]) + pad];
    graph_for(lo, hi, max_class)
}

fn xy(v: Vector2) -> [f64; 2] {
    [v.x as f64, v.y as f64]
}

fn class(c: i64) -> u8 {
    c.clamp(0, CLASS_RAIL as i64) as u8
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafRoads {}

#[godot_api]
impl IafRoads {
    /// Opens the road folder (`assets/converted/roads`) and reads its `main.bin` once (later calls answer at once);
    /// false when it is missing or unreadable (an older setup): then every query answers empty.
    #[func]
    fn open(dir: GString) -> bool {
        let mut g = STORE.lock().unwrap();
        if g.as_ref().is_some_and(|s| s.main.is_some()) {
            return true;
        }
        let dir = PathBuf::from(dir.to_string());
        let Some(main) = Roads::load(&dir.join("main.bin")) else { return false };
        let keys = layer_keys(&dir);
        // Modern IAF's road layer is cut in its theatre's frame (modern-iaf/docs/scenery.md).
        let m: serde_json::Value = std::fs::read(dir.join("manifest.json"))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        let f = &m["frame"];
        let frame = match (f["x_shift"].as_f64(), f["y_shift"].as_f64(), f["units_to_metres"].as_f64()) {
            (Some(x_shift), Some(y_shift), Some(m_per_unit)) => {
                Frame { x_shift, y_shift, m_per_unit, node_pixels: f["node_pixels"].as_f64().unwrap_or(1024.0) }
            }
            _ => GAME,
        };
        *g = Some(Store {
            dir,
            extra: Vec::new(),
            frame,
            main: Some(Arc::new(main)),
            blocks: HashMap::new(),
            order: VecDeque::new(),
            merged: None,
            keys,
        });
        true
    }

    /// Adds a road layer beside the open one (`open` first), cut in the same frame (its `manifest.json` "frame"): its
    /// blocks are read with the open layer's (a block in both merged) and its `main.bin` is merged into the open
    /// layer's, so the queries up to secondary and the routes answer there too. False when it is missing, in another
    /// frame or nothing is open.
    #[func]
    fn add_dir(dir: GString) -> bool {
        let dir = PathBuf::from(dir.to_string());
        let m: serde_json::Value = std::fs::read(dir.join("manifest.json"))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        let more = Roads::load(&dir.join("main.bin"));
        let f = &m["frame"];
        let mut g = STORE.lock().unwrap();
        let Some(s) = g.as_mut() else { return false };
        if s.extra.contains(&dir) {
            return true;
        }
        if f["x_shift"].as_f64() != Some(s.frame.x_shift) || f["y_shift"].as_f64() != Some(s.frame.y_shift) {
            return false;
        }
        let keys = layer_keys(&dir);
        for k in keys {
            if !s.keys.contains(&k) {
                s.keys.push(k);
            }
        }
        if let (Some(more), Some(main)) = (more, s.main.as_deref()) {
            s.main = Some(Arc::new(Roads::merge(&[main, &more])));
        }
        // Blocks read before are read again (with this layer's part), and the routes' merged blocks.
        s.blocks.clear();
        s.order.clear();
        s.merged = None;
        s.extra.push(dir);
        true
    }

    /// The ways of class `max_class` or more important whose box meets the rect [min, max]. Up to secondary: whole
    /// ways from `main.bin`; finer: the blocks' pieces (a way is cut at each block's edge). Each: `points`
    /// (PackedVector2Array), `class`, `link`, `width` (m), `bridge`, `tunnel`, `layer`, `paved`, `oneway` (points run
    /// in the direction of travel), `lit` (1 yes, 0 no, -1 untagged), `off_ground` (over an airbase, World scale
    /// Real's base sites or the 1998 sea: not for the ground), `osm_id`.
    #[func]
    fn roads_in_rect(min: Vector2, max: Vector2, max_class: i64) -> Array<VarDictionary> {
        let (lo, hi, mc) = (xy(min), xy(max), class(max_class));
        let files = if mc <= MAIN_CLASS { main().into_iter().collect() } else { blocks(lo, hi) };
        let mut out = Array::new();
        for r in &files {
            for k in r.in_rect(lo, hi, mc) {
                let w = &r.ways[k as usize];
                let f = |b: u8| w.flags & b != 0;
                let lit = if f(FLAG_LIT) {
                    1
                } else if f(FLAG_UNLIT) {
                    0
                } else {
                    -1
                };
                let pts: PackedVector2Array = r.way_points(k).map(v2).collect();
                out.push(&vdict! {
                    "points" => &pts, "class" => w.class as i64, "link" => f(FLAG_LINK), "width" => w.width,
                    "bridge" => f(FLAG_BRIDGE), "tunnel" => f(FLAG_TUNNEL), "layer" => w.layer as i64,
                    "paved" => !f(FLAG_UNPAVED), "oneway" => f(FLAG_ONEWAY), "lit" => lit,
                    "off_ground" => f(FLAG_OFF_GROUND), "osm_id" => w.osm_id as i64,
                });
            }
        }
        out
    }

    /// Every segment of `main.bin`'s classes `min_class..=max_class` as point pairs (for a PRIMITIVE_LINES mesh).
    #[func]
    fn segments(min_class: i64, max_class: i64) -> PackedVector2Array {
        let Some(r) = main() else { return PackedVector2Array::new() };
        let mut out = Vec::new();
        for k in 0..r.ways.len() as u32 {
            if (min_class..=max_class).contains(&(r.ways[k as usize].class as i64)) {
                for s in r.way_index(k).windows(2) {
                    out.push(v2(r.point(s[0])));
                    out.push(v2(r.point(s[1])));
                }
            }
        }
        PackedVector2Array::from(out.as_slice())
    }

    /// The nearest point within 10 km on a road of class `max_class` or more important (railways left out):
    /// `point`, `distance` (m), `class`, `osm_id`; empty without one.
    #[func]
    fn nearest(p: Vector2, max_class: i64) -> VarDictionary {
        let (p, pad) = (xy(p), 10_000.0);
        let Some(r) = graph_for([p[0] - pad, p[1] - pad], [p[0] + pad, p[1] + pad], class(max_class)) else {
            return VarDictionary::new();
        };
        r.nearest(p, class(max_class)).filter(|n| n.dist <= pad).map_or_else(VarDictionary::new, |n| {
            let w = &r.ways[n.way as usize];
            vdict! {"point" => v2(n.point), "distance" => n.dist, "class" => w.class as i64, "osm_id" => w.osm_id as i64}
        })
    }

    /// The shortest road route (classes up to `max_class`, oneway ignored) from the road point nearest `a` to the one
    /// nearest `b`: the snapped start, the junctions and bends, the snapped end; empty when not connected (a finer
    /// class than secondary searches only the box of the ends grown by 5 km, at most 64 blocks, about 80 km square).
    #[func]
    fn route(a: Vector2, b: Vector2, max_class: i64) -> PackedVector2Array {
        let (a, b) = (xy(a), xy(b));
        let Some(r) = route_graph(a, b, class(max_class)) else { return PackedVector2Array::new() };
        r.route(a, b, class(max_class)).into_iter().flatten().map(v2).collect()
    }

    /// Starts making the ground's road mask centred on the engine point `c` (a thread of its own: a std thread living
    /// as long as the process, nothing for Godot's pool to wait for at quit). A newer request replaces an older one
    /// not started yet.
    /// The ground's road mask at 6 m texels over 12.3 km (true) or 2 m over 4.1 km (false), for the masks asked
    /// after this (ground_roads.gd sets it at a flight's start, before its first request).
    #[func]
    fn set_far_mask(far: bool) {
        FAR_MASK.store(far, Ordering::Relaxed);
    }

    #[func]
    fn request_mask(c: Vector2) {
        let _ = MASK_QUEUE.lock().unwrap().send((xy(c), crate::workers::Busy::start()));
    }

    /// The road mask once made (then handed over once), else {}: {bytes (RG8, row 0 north: R the signed distance to
    /// the nearest way's edge, 128 + 16 per metre, G bit 7 paved, bit 6 a railway, bits 0–5 its width in half metres),
    /// n (texels a side), m (metres a texel), x0 (west edge), y1 (north edge)}. Its marking mask waits for `take_marks`
    /// (a frame later: one upload a frame).
    #[func]
    fn take_mask() -> VarDictionary {
        let Some((c, m, bytes, mk)) = MASK.lock().unwrap().take() else { return VarDictionary::new() };
        *MARKS.lock().unwrap() = Some((c, mk));
        let half = MASK_N as f64 * m * 0.5;
        vdict! {
            "bytes" => &PackedByteArray::from(bytes.as_slice()), "n" => MASK_N as i64, "m" => m,
            "x0" => c[0] - half, "y1" => c[1] + half,
        }
    }

    /// The marking mask of the road mask taken last (handed over once), else {}: as `take_mask`, RGBA8
    /// (iaf_avionics::roads::marks).
    #[func]
    fn take_marks() -> VarDictionary {
        let Some((c, mk)) = MARKS.lock().unwrap().take() else { return VarDictionary::new() };
        let half = MARKS_N as f64 * MARKS_M * 0.5;
        vdict! {
            "bytes" => &PackedByteArray::from(mk.as_slice()), "n" => MARKS_N as i64, "m" => MARKS_M,
            "x0" => c[0] - half, "y1" => c[1] + half,
        }
    }
}
