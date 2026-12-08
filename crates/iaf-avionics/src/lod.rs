//! The terrain's level-of-detail quadtree walk (`shared/terrain/terrain.gd` `_reselect`, FUN_00408ea0's distances):
//! which nodes are drawn around the focus, which textures are wanted (nearest first) and which loaded ones go unused.
//! The float math follows the GDScript it replaced (Godot's f32 vectors, f64 scalars), so the choice is the same.

use std::collections::{HashMap, HashSet};

/// A quadtree node: x, y, level.
pub type Node = (i32, i32, i32);
/// A texture: kind (0 colour, 1 heights), x, y, level.
pub type Key = (i32, i32, i32, i32);

/// The nodes coarser than this level have `far_quads`; finer ones split only where finer imagery is.
pub const GEOM_MIN_LEVEL: i32 = 2;
/// Loaded textures unused for this long (ms) are dropped.
pub const EVICT_MS: i64 = 20000;

/// The theatre's tree (terrain.gd's meta and imagery).
#[derive(Clone, Debug, Default)]
pub struct Config {
    /// The side of a level-0 node in terrain units.
    pub span0: f64,
    /// The theatre's east and south limits in terrain units (`_theatre[2]`, `[3]`).
    pub theatre: [f64; 2],
    pub root_level: i32,
    pub height_level: i32,
    /// A tree beside the theatre: only its own nodes have ground.
    pub extra: bool,
    pub m_per_unit: f64,
    pub x_shift: f64,
    pub y_shift: f64,
}

/// Another view's cone (terrain_view.gd `_update_looks`): from (scene), direction (unit), cos of the half angle,
/// zoom, height above the ground (m).
#[derive(Clone, Copy, Debug)]
pub struct Look {
    pub from: [f32; 3],
    pub dir: [f32; 3],
    pub cos: f64,
    pub zoom: f64,
    pub height: f64,
}

/// One choice's inputs.
#[derive(Clone, Debug, Default)]
pub struct Params {
    /// The focus in terrain units and its height above the ground (m): terrain.gd `_eye`.
    pub eye: [f32; 3],
    pub origin: [f32; 2],
    pub looks: Vec<Look>,
    pub view_range: f64,
    pub near_range: f64,
    /// `split_factor` × the detail's DETAIL_SCALE.
    pub detail: f64,
    /// The focus and the AI jets' places in terrain units (their heights always wanted).
    pub under: [f32; 2],
    pub extra_heights: Vec<[f32; 2]>,
    pub now: i64,
}

/// One choice's result.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Choice {
    pub selected: Vec<Node>,
    /// The missing textures with their nearest wanting distance, in the order first wanted.
    pub wanted: Vec<(Key, f64)>,
    /// Near textures: loaded or not (ground_progress).
    pub near: Vec<(Key, bool)>,
    pub blocked: i64,
    pub blocked_near: i64,
}

#[derive(Default)]
pub struct Lod {
    pub cfg: Config,
    colour: HashSet<Node>,
    /// The finest level with its own imagery in a node's subtree.
    finest: HashMap<Node, i32>,
    /// The loaded textures and when each was last used (ms).
    have: HashMap<Key, i64>,
    /// The last choice's nodes (drawn when the terrain draws).
    selected: Vec<Node>,
}

/// Godot's Vector3.length(): f32.
fn len3(x: f32, y: f32, z: f32) -> f32 {
    (x * x + y * y + z * z).sqrt()
}

fn parent(n: Node) -> Node {
    (n.0 >> 1, n.1 >> 1, n.2 + 1)
}

struct Walk<'a> {
    lod: &'a mut Lod,
    p: &'a Params,
    wanted: HashMap<Key, usize>,
    near: HashMap<Key, usize>,
    out: Choice,
}

impl Lod {
    pub fn new(cfg: Config) -> Lod {
        Lod { cfg, ..Lod::default() }
    }

    /// terrain.gd `_add_colour_node`: a node with its own imagery.
    pub fn add_colour_node(&mut self, n: Node) {
        self.colour.insert(n);
        let mut a = n;
        while a.2 <= self.cfg.root_level && self.finest.get(&a).copied().unwrap_or(99) > n.2 {
            self.finest.insert(a, n.2);
            a = parent(a);
        }
    }

    /// A texture loaded (used now).
    pub fn loaded(&mut self, key: Key, now: i64) {
        self.have.insert(key, now);
    }

    fn span(&self, level: i32) -> f64 {
        self.cfg.span0 * f64::from(1 << level)
    }

    fn inside(&self, n: Node) -> bool {
        let s = self.span(n.2);
        f64::from(n.0) * s < self.cfg.theatre[0] && f64::from(n.1) * s < self.cfg.theatre[1]
    }

    fn has_ground(&self, n: Node) -> bool {
        self.inside(n) && (!self.cfg.extra || self.colour.contains(&n))
    }

    pub fn colour_source(&self, mut n: Node) -> Node {
        while !self.colour.contains(&n) && n.2 < self.cfg.root_level {
            n = parent(n);
        }
        n
    }

    pub fn height_source(&self, n: Node) -> Node {
        if n.2 >= self.cfg.height_level {
            return n;
        }
        let k = self.cfg.height_level - n.2;
        (n.0 >> k, n.1 >> k, self.cfg.height_level)
    }

    fn dist(&self, n: Node, p: &Params) -> f64 {
        let (s, m) = (self.span(n.2), self.cfg.m_per_unit);
        let (ex, ey) = (f64::from(p.eye[0]), f64::from(p.eye[1]));
        let (x, y) = (f64::from(n.0), f64::from(n.1));
        let dx = 0f64.max((x * s - ex).max(ex - (x + 1.0) * s));
        let dy = 0f64.max((y * s - ey).max(ey - (y + 1.0) * s));
        let mut d = f64::from(len3((dx * m) as f32, (dy * m) as f32, p.eye[2]));
        if p.looks.is_empty() {
            return d;
        }
        let r = 0.71 * s * m;
        let cx = ((x + 0.5) * s * m + self.cfg.x_shift - f64::from(p.origin[0])) as f32;
        let cz = ((y + 0.5) * s * m - self.cfg.y_shift + f64::from(p.origin[1])) as f32;
        for l in &p.looks {
            let v = [
                (f64::from(cx) - f64::from(l.from[0])) as f32,
                (-l.height) as f32,
                (f64::from(cz) - f64::from(l.from[2])) as f32,
            ];
            let far = f64::from(len3(v[0], v[1], v[2]));
            if far <= r {
                d = d.min(l.height / l.zoom);
                continue;
            }
            let dot = v[0] * l.dir[0] + v[1] * l.dir[1] + v[2] * l.dir[2];
            if f64::from(dot) / far >= (l.cos.clamp(-1.0, 1.0).acos() + (r / far).atan()).cos() {
                d = d.min((far - r) / l.zoom);
            }
        }
        d
    }

    fn should_split(&self, n: Node, d: f64, detail: f64) -> bool {
        if n.2 == 0 || d >= detail * (self.span(n.2) * self.cfg.m_per_unit) {
            return false;
        }
        n.2 > GEOM_MIN_LEVEL || self.finest.get(&n).copied().unwrap_or(99) < n.2
    }

    fn children(&self, n: Node) -> Vec<Node> {
        let mut out = Vec::with_capacity(4);
        for dy in 0..2 {
            for dx in 0..2 {
                let c = (n.0 * 2 + dx, n.1 * 2 + dy, n.2 - 1);
                if self.inside(c) {
                    out.push(c);
                }
            }
        }
        out
    }

    /// terrain.gd `_reselect` after the eye: the nodes drawn, the textures wanted and near, the splits blocked.
    pub fn select(&mut self, p: &Params) -> Choice {
        let mut w = Walk { lod: self, p, wanted: HashMap::new(), near: HashMap::new(), out: Choice::default() };
        let rs = w.lod.span(w.lod.cfg.root_level);
        let (ni, nj) = ((w.lod.cfg.theatre[0] / rs).ceil() as i32, (w.lod.cfg.theatre[1] / rs).ceil() as i32);
        for j in 0..nj {
            for i in 0..ni {
                let r = (i, j, w.lod.cfg.root_level);
                if !w.lod.has_ground(r) {
                    continue;
                }
                let d = w.lod.dist(r, p);
                if d <= p.view_range {
                    w.select(r, d, true);
                }
            }
        }
        let cell = |t: [f32; 2], span0: f64| {
            ((f64::from(t[0]) / span0).floor() as i32, (f64::from(t[1]) / span0).floor() as i32, 0)
        };
        let under = w.lod.height_source(cell(p.under, w.lod.cfg.span0));
        if w.lod.has_ground(under) {
            w.ready(under, 0.0, false);
        }
        for &e in &p.extra_heights {
            let n = w.lod.height_source(cell(e, w.lod.cfg.span0));
            if !w.lod.has_ground(n) {
                continue;
            }
            let key = (1, n.0, n.1, n.2);
            if let Some(t) = w.lod.have.get_mut(&key) {
                *t = p.now;
            } else {
                w.want(key, p.near_range);
            }
        }
        w.lod.selected = w.out.selected.clone();
        w.out
    }

    /// terrain.gd `_evict`: the loaded textures unused for EVICT_MS and not under a drawn node (`drawn`: the last
    /// choice's nodes are drawn), forgotten here and returned to drop.
    pub fn evict(&mut self, now: i64, drawn: bool) -> Vec<Key> {
        let mut in_use = HashSet::new();
        if drawn {
            for &n in &self.selected {
                let (c, h) = (self.colour_source(n), self.height_source(n));
                in_use.insert((0, c.0, c.1, c.2));
                in_use.insert((1, h.0, h.1, h.2));
            }
        }
        let gone: Vec<Key> =
            self.have.iter().filter(|(k, t)| now - **t > EVICT_MS && !in_use.contains(*k)).map(|(k, _)| *k).collect();
        for k in &gone {
            self.have.remove(k);
        }
        gone
    }
}

impl Walk<'_> {
    fn want(&mut self, key: Key, d: f64) {
        match self.wanted.get(&key) {
            Some(&i) => self.out.wanted[i].1 = self.out.wanted[i].1.min(d),
            None => {
                self.wanted.insert(key, self.out.wanted.len());
                self.out.wanted.push((key, d));
            }
        }
    }

    /// terrain.gd `_ready_node`.
    fn ready(&mut self, n: Node, d: f64, counts: bool) -> bool {
        let mut ok = true;
        let (c, h) = (self.lod.colour_source(n), self.lod.height_source(n));
        for key in [(0, c.0, c.1, c.2), (1, h.0, h.1, h.2)] {
            let have = match self.lod.have.get_mut(&key) {
                Some(t) => {
                    *t = self.p.now;
                    true
                }
                None => {
                    ok = false;
                    self.want(key, d);
                    false
                }
            };
            if counts || d < self.p.near_range {
                match self.near.get(&key) {
                    Some(&i) => self.out.near[i].1 = have,
                    None => {
                        self.near.insert(key, self.out.near.len());
                        self.out.near.push((key, have));
                    }
                }
            }
        }
        ok
    }

    /// terrain.gd `_select`.
    fn select(&mut self, n: Node, d: f64, draw: bool) {
        if self.lod.should_split(n, d, self.p.detail) {
            let kids = self.lod.children(n);
            let mut dists = Vec::with_capacity(kids.len());
            let mut all = true;
            for &c in &kids {
                let dc = self.lod.dist(c, self.p);
                dists.push(dc);
                if dc <= self.p.view_range && !self.ready(c, dc, false) {
                    all = false;
                }
            }
            if !all && draw {
                self.out.blocked += 1;
                if d < self.p.near_range {
                    self.out.blocked_near += 1;
                }
            }
            for (k, &c) in kids.iter().enumerate() {
                if dists[k] <= self.p.view_range {
                    self.select(c, dists[k], draw && all);
                }
            }
            if all {
                return;
            }
        }
        if draw {
            if self.ready(n, d, true) {
                self.out.selected.push(n);
            } else {
                self.out.blocked += 1;
                self.out.blocked_near += 1;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn lod() -> Lod {
        let mut l = Lod::new(Config {
            span0: 1.0,
            theatre: [16.0, 16.0],
            root_level: 4,
            height_level: 2,
            extra: false,
            m_per_unit: 100.0,
            ..Config::default()
        });
        l.add_colour_node((0, 0, 4));
        l
    }

    fn params(eye: [f32; 3]) -> Params {
        Params { eye, view_range: 1e9, near_range: 500.0, detail: 2.0, ..Params::default() }
    }

    /// Nothing loaded: the root is wanted and blocked, nothing drawn.
    #[test]
    fn a_tree_without_textures_draws_nothing_and_wants_the_root() {
        let mut l = lod();
        let c = l.select(&params([8.0, 8.0, 100.0]));
        assert!(c.selected.is_empty());
        assert!(c.wanted.iter().any(|(k, _)| *k == (0, 0, 0, 4)));
        assert!(c.blocked > 0);
    }

    /// With the root's textures loaded the root is drawn; coarse levels split near the eye once their children's
    /// textures are there, and the unused ones go after EVICT_MS.
    #[test]
    fn loaded_textures_draw_and_unused_ones_go() {
        let mut l = lod();
        l.loaded((0, 0, 0, 4), 0);
        l.loaded((1, 0, 0, 4), 0);
        let c = l.select(&params([8.0, 8.0, 5000.0]));
        assert_eq!(c.selected, vec![(0, 0, 4)], "too high to split: the root");
        assert!(l.evict(EVICT_MS + 1, true).is_empty(), "drawn: kept");
        l.loaded((1, 9, 9, 2), 0);
        assert_eq!(l.evict(EVICT_MS + 1, true), vec![(1, 9, 9, 2)], "unused and not drawn: dropped");
    }

    #[test]
    fn the_finest_imagery_marks_its_ancestors() {
        let mut l = lod();
        l.add_colour_node((3, 3, 1));
        assert_eq!(l.finest.get(&(1, 1, 2)), Some(&1));
        assert_eq!(l.finest.get(&(0, 0, 4)), Some(&1));
        assert_eq!(l.colour_source((6, 6, 0)), (3, 3, 1));
        assert_eq!(l.height_source((6, 6, 0)), (1, 1, 2));
    }
}
