//! The terrain height field the weapons and sensors read (the line of sight, impacts): the streamed full-detail
//! height nodes of `shared/terrain/terrain.gd`, handed over as they load, sampled as `terrain.gd height_at` does, so the
//! answers match without a call back into GDScript per sample. One tree per theatre streamed (the theatre first, then
//! the trees beside it, Modern IAF's Epic Fury map): a point reads the first tree whose rect holds it.

use crate::Vec3;

/// The terrain's and the scenery's lookups by small integer keys, sampled thousands of times a frame (the lines of
/// sight): rustc's FxHash, at a fraction of the default hasher's cost.
pub type FxMap<K, V> = rustc_hash::FxHashMap<K, V>;

/// How the theatre maps world metres onto the nodes and raw heights (terrain `meta.json`).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Meta {
    /// Pixels per node edge; the node's terrain-unit span at the height level.
    pub node_pixels: usize,
    pub span: f64,
    pub sea_level_raw: f64,
    pub height_scale: f64,
    pub m_per_unit: f64,
    pub x_shift: f64,
    pub y_shift: f64,
    /// The theatre's size in terrain units (terrain.gd `_theatre[2]`, `[3]`): a point outside it reads the trees
    /// beside it (`height_scene`).
    pub theatre: [f64; 2],
    /// The trees beside this one (tree 0's: terrain.gd `_extras`), read in order outside the theatre.
    pub extras: usize,
}

struct Node {
    width: usize,
    raw: Vec<u16>,
    /// The terrain instances holding it (the front end's preload hands its nodes to the flight's terrain), by id (0:
    /// one that gave none).
    holders: Vec<i64>,
}

#[derive(Default)]
struct Tree {
    meta: Meta,
    /// The theatre's rect in world metres (x0, y0, x1, y1); all zero: no limit.
    bounds: [f64; 4],
    nodes: FxMap<(i64, i64), Node>,
}

#[derive(Default)]
pub struct HeightField {
    trees: Vec<Tree>,
}

impl HeightField {
    /// The theatre's (tree 0).
    pub fn set_meta(&mut self, meta: Meta) {
        self.set_meta_at(0, meta);
    }

    /// Tree `t`'s (0 the theatre, 1… the trees beside it).
    pub fn set_meta_at(&mut self, t: usize, meta: Meta) {
        if self.trees.len() <= t {
            self.trees.resize_with(t + 1, Tree::default);
        }
        self.trees[t].meta = meta;
    }

    /// Tree `t`'s rect in world metres (x0, y0, x1, y1): a point outside it reads the next tree.
    pub fn set_bounds_at(&mut self, t: usize, bounds: [f64; 4]) {
        if self.trees.len() <= t {
            self.trees.resize_with(t + 1, Tree::default);
        }
        self.trees[t].bounds = bounds;
    }

    pub fn meta(&self) -> Meta {
        self.trees.first().map(|t| t.meta).unwrap_or_default()
    }

    /// A height node of the theatre (its RG8 image bytes: raw = r·256 + g) loaded by one more terrain instance.
    pub fn add(&mut self, i: i64, j: i64, width: usize, rg8: &[u8]) {
        self.add_at(0, i, j, width, rg8);
    }

    /// `add` to tree `t`.
    pub fn add_at(&mut self, t: usize, i: i64, j: i64, width: usize, rg8: &[u8]) {
        self.add_held(t, i, j, width, rg8, 0);
    }

    /// `add_at` by the terrain instance `holder`.
    pub fn add_held(&mut self, t: usize, i: i64, j: i64, width: usize, rg8: &[u8], holder: i64) {
        if self.trees.len() <= t {
            self.trees.resize_with(t + 1, Tree::default);
        }
        let node = self.trees[t].nodes.entry((i, j)).or_insert_with(|| Node {
            width,
            raw: rg8.as_chunks::<2>().0.iter().map(|p| u16::from(p[0]) << 8 | u16::from(p[1])).collect(),
            holders: Vec::new(),
        });
        node.holders.push(holder);
    }

    /// One terrain instance dropped the node; it goes when none holds it.
    pub fn remove(&mut self, i: i64, j: i64) {
        self.remove_at(0, i, j);
    }

    /// `remove` from tree `t`.
    pub fn remove_at(&mut self, t: usize, i: i64, j: i64) {
        self.remove_held(t, i, j, 0);
    }

    /// `remove_at` by the terrain instance `holder`.
    pub fn remove_held(&mut self, t: usize, i: i64, j: i64, holder: i64) {
        let Some(tree) = self.trees.get_mut(t) else { return };
        if let Some(node) = tree.nodes.get_mut(&(i, j)) {
            if let Some(k) = node.holders.iter().position(|&h| h == holder) {
                node.holders.swap_remove(k);
            }
            if node.holders.is_empty() {
                tree.nodes.remove(&(i, j));
            }
        }
    }

    /// The terrain height (m) at a world point (X east, Y north), None where no node is loaded: the first tree whose
    /// rect holds the point answers.
    pub fn height(&self, w: Vec3) -> Option<f64> {
        let b = |t: &&Tree| {
            let b = t.bounds;
            b == [0.0; 4] || (w.x >= b[0] && w.x < b[2] && w.y > b[1] && w.y <= b[3])
        };
        self.trees.iter().find(b).and_then(|t| t.height(w))
    }

    /// The terrain height (m) under the scene point (`px`, `pz`) as terrain.gd `height_at` takes it with the terrain's
    /// world origin (`ox`, `oy`), in GDScript's float math (its `godot_to_terrain` rounds to a Vector2's f32): the
    /// theatre inside its own rect, else the first tree beside it that answers. None where nothing is loaded.
    /// `holders` (one per tree, from the theatre's; none: any) are the instances asking: a node only another holds
    /// does not answer (terrain.gd reads its own nodes).
    pub fn height_scene(&self, px: f32, pz: f32, ox: f32, oy: f32, holders: &[i64]) -> Option<f64> {
        let t0 = self.trees.first()?;
        let (tx, ty) = t0.terrain_xy(px, pz, ox, oy)?;
        let m = &t0.meta;
        if m.extras > 0 && (tx < 0.0 || ty < 0.0 || tx >= m.theatre[0] || ty >= m.theatre[1]) {
            return self.trees.iter().enumerate().skip(1).take(m.extras).find_map(|(k, t)| {
                let (tx, ty) = t.terrain_xy(px, pz, ox, oy)?;
                t.height_t(tx, ty, holders.get(k).copied())
            });
        }
        t0.height_t(tx, ty, holders.first().copied())
    }

    /// `height_scene` of tree `t` alone (a tree beside the theatre asking for its own nodes, `holder`'s).
    pub fn height_scene_tree(&self, t: usize, px: f32, pz: f32, ox: f32, oy: f32, holder: i64) -> Option<f64> {
        let tree = self.trees.get(t)?;
        let (tx, ty) = tree.terrain_xy(px, pz, ox, oy)?;
        tree.height_t(tx, ty, Some(holder))
    }
}

impl Tree {
    fn height(&self, w: Vec3) -> Option<f64> {
        let m = &self.meta;
        self.height_t((w.x - m.x_shift) / m.m_per_unit, (m.y_shift - w.y) / m.m_per_unit, None)
    }

    /// terrain.gd `godot_to_terrain`: the scene point in terrain units, each rounded to f32; None before the meta.
    fn terrain_xy(&self, px: f32, pz: f32, ox: f32, oy: f32) -> Option<(f64, f64)> {
        let m = &self.meta;
        (m.node_pixels > 0).then(|| {
            let tx = (f64::from(px) + f64::from(ox) - m.x_shift) / m.m_per_unit;
            let ty = (f64::from(pz) - f64::from(oy) + m.y_shift) / m.m_per_unit;
            (f64::from(tx as f32), f64::from(ty as f32))
        })
    }

    /// The height at terrain units (`tx`, `ty`), from a node `holder` holds (None: any).
    fn height_t(&self, tx: f64, ty: f64, holder: Option<i64>) -> Option<f64> {
        let m = &self.meta;
        let (i, j) = ((tx / m.span).floor(), (ty / m.span).floor());
        let node = self.nodes.get(&(i as i64, j as i64)).filter(|n| holder.is_none_or(|h| n.holders.contains(&h)))?;
        let px = m.node_pixels as f64;
        let upp = m.span / px;
        let gx = ((tx - i * m.span) / upp).clamp(0.0, px);
        let gy = ((ty - j * m.span) / upp).clamp(0.0, px);
        let (x0, y0) = ((gx.floor() as usize).min(m.node_pixels - 1), (gy.floor() as usize).min(m.node_pixels - 1));
        // An unreadable pixel reads 0, as Image.get_pixel out of range (the 1×1 stand-in of a node that failed to load).
        let raw =
            |x: usize, y: usize| f64::from(*node.raw.get(y * node.width + x).filter(|_| x < node.width).unwrap_or(&0));
        let (fx, fy) = (gx - x0 as f64, gy - y0 as f64);
        let (a, b, c, d) = (raw(x0, y0), raw(x0 + 1, y0), raw(x0, y0 + 1), raw(x0 + 1, y0 + 1));
        // The texel's two triangles: a-b-d when fx >= fy, else a-c-d (terrain.gdshader does the same).
        let h = if fx >= fy { a + (b - a) * fx + (d - b) * fy } else { a + (d - c) * fx + (c - a) * fy };
        Some((h - m.sea_level_raw) / m.height_scale * m.m_per_unit)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn field() -> HeightField {
        let mut f = HeightField::default();
        f.set_meta(Meta {
            node_pixels: 2,
            span: 20.0,
            sea_level_raw: 100.0,
            height_scale: 2.0,
            m_per_unit: 10.0,
            x_shift: 0.0,
            y_shift: 0.0,
            ..Meta::default()
        });
        // A 3×3 node at (0, 0): raw heights 100..900 row by row (y down = south).
        let bytes: Vec<u8> = (1..=9u16).flat_map(|k| (k * 100).to_be_bytes()).collect();
        f.add(0, 0, 3, &bytes);
        f
    }

    #[test]
    fn interpolates_on_the_texel_triangles() {
        let f = field();
        // World (0, 0) is the node's north-west corner: raw 100 = sea level.
        assert_eq!(f.height(Vec3::new(0.0, 0.0, 0.0)), Some(0.0));
        // One texel (10 units = 100 m) east: raw 200 → (200 − 100) / 2 · 10.
        assert_eq!(f.height(Vec3::new(100.0, 0.0, 0.0)), Some(500.0));
        // Inside the first texel: fx 0.5 ≥ fy 0.25 → triangle a-b-d (a 100, b 200, d 500): 100 + 50 + 75.
        let h = f.height(Vec3::new(50.0, -25.0, 0.0)).unwrap();
        assert!((h - (225.0 - 100.0) / 2.0 * 10.0).abs() < 1e-9);
        // fy > fx → a-c-d (c 400): 100 + (500 − 400)·0.25 + 300·0.5.
        let h = f.height(Vec3::new(25.0, -50.0, 0.0)).unwrap();
        assert!((h - (275.0 - 100.0) / 2.0 * 10.0).abs() < 1e-9);
        assert_eq!(f.height(Vec3::new(500.0, 0.0, 0.0)), None, "no node loaded there");
    }

    /// A tree beside the theatre answers outside the theatre's rect, the theatre inside it.
    #[test]
    fn the_tree_beside_answers_outside_the_theatre() {
        let mut f = field();
        f.set_bounds_at(0, [0.0, -200.0, 200.0, 0.0]);
        // The same node shape 200 m east, raw 1000 everywhere: 450 m.
        f.set_meta_at(1, Meta { x_shift: 200.0, ..f.meta() });
        f.set_bounds_at(1, [200.0, -200.0, 400.0, 0.0]);
        f.add_at(1, 0, 0, 3, &[3, 232].repeat(9));
        assert_eq!(f.height(Vec3::new(100.0, 0.0, 0.0)), Some(500.0), "the theatre");
        assert_eq!(f.height(Vec3::new(250.0, -50.0, 0.0)), Some(4500.0), "the tree beside");
        assert_eq!(f.height(Vec3::new(500.0, -50.0, 0.0)), None, "neither");
        f.remove_at(1, 0, 0);
        assert_eq!(f.height(Vec3::new(250.0, -50.0, 0.0)), None);
    }

    /// From a scene point: the theatre inside its rect (in terrain units), the tree beside outside it.
    #[test]
    fn a_scene_point_reads_as_height_at() {
        let mut f = field();
        assert_eq!(f.height_scene(100.0, 0.0, 0.0, 0.0, &[]), Some(500.0), "no trees beside: the theatre");
        f.set_meta_at(0, Meta { theatre: [20.0, 20.0], extras: 1, ..f.meta() });
        f.set_meta_at(1, Meta { x_shift: 200.0, ..f.meta() });
        f.add_at(1, 0, 0, 3, &[3, 232].repeat(9));
        // The origin moves the scene point: scene x 50 + origin 50 = world 100.
        assert_eq!(f.height_scene(50.0, 0.0, 50.0, 0.0, &[]), Some(500.0), "the theatre");
        assert_eq!(f.height_scene(250.0, 50.0, 0.0, 0.0, &[]), Some(4500.0), "the tree beside (scene z south)");
        assert_eq!(f.height_scene(500.0, 50.0, 0.0, 0.0, &[]), None, "neither");
        assert_eq!(HeightField::default().height_scene(0.0, 0.0, 0.0, 0.0, &[]), None, "no meta");
        // A node held by another terrain instance does not answer this one.
        f.add_held(0, 0, 0, 3, &[0; 18], 7);
        f.remove_at(0, 0, 0);
        assert_eq!(f.height_scene(50.0, 0.0, 50.0, 0.0, &[8]), None, "held by 7 only");
        assert_eq!(f.height_scene(50.0, 0.0, 50.0, 0.0, &[7]), Some(500.0), "its own");
    }

    #[test]
    fn a_node_goes_when_no_terrain_holds_it() {
        let mut f = field();
        f.add(0, 0, 3, &[0; 18]);
        f.remove(0, 0);
        assert!(f.height(Vec3::new(0.0, 0.0, 0.0)).is_some(), "still held by the other instance");
        f.remove(0, 0);
        assert!(f.height(Vec3::new(0.0, 0.0, 0.0)).is_none());
    }
}
