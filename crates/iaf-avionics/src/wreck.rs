//! What a destroyed ground target leaves (Modern IAF, modern-iaf/docs/weapons.md §2.1): `break_up` makes
//! the burnt-out wreck of any unit's own model by one rule, `Field` runs the wrecks' fires, their cooling, a ship's
//! sinking and the caps, `crater` gives a bomb's crater. Lengths in metres; a model's frame is X right, Y up, the nose
//! along −Z, the ground at y = 0. The shapes and the times are inferred unless a source is named.

use crate::ruin::ruin;
use std::collections::{HashMap, HashSet};

pub type P3 = [f32; 3];

/// The wrecks standing at once, those burning and the ground's marks (craters, scorched earth); the oldest go first.
pub const MAX_WRECKS: usize = 40;
pub const MAX_BURNING: usize = 8;
pub const MAX_MARKS: usize = 48;
/// A wreck's triangles near, further off and far away, at most.
pub const TRIS: [usize; 3] = [12_000, 3_500, 900];
/// A coarse model is cut finer until it has this many triangles, so it can bend.
const CUT_TRIS: usize = 5_000;

/// How a model breaks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Vehicle,
    Aircraft,
    Building,
    Ship,
    /// A cloth target between two poles (the range's strafe panel).
    Panel,
}

impl Kind {
    /// The kind named in a unit's record (its `wreck`, modern-iaf/docs/data-formats.md §3).
    pub fn named(name: &str) -> Option<Kind> {
        Some(match name {
            "vehicle" => Kind::Vehicle,
            "aircraft" => Kind::Aircraft,
            "building" => Kind::Building,
            "ship" => Kind::Ship,
            "panel" => Kind::Panel,
            _ => return None,
        })
    }
}

/// One surface of a model in the unit's frame: its triangles from the finest to the coarsest set.
#[derive(Clone, Debug, Default)]
pub struct Surface {
    pub v: Vec<P3>,
    pub n: Vec<P3>,
    pub colour: P3,
    /// Seen through where its texture is empty (a chain-link fence): a ruin has none.
    pub net: bool,
    pub lods: Vec<Vec<u32>>,
}

/// A wreck: one mesh. `colour` is the paint and how burnt it is (0 whole paint, 1 all soot); `lods` as `TRIS`; `fires`
/// the points that burn; `radius` the model's half size over the ground.
#[derive(Clone, Debug, Default)]
pub struct Wreck {
    pub v: Vec<P3>,
    pub n: Vec<P3>,
    pub colour: Vec<[f32; 4]>,
    pub lods: Vec<Vec<u32>>,
    pub fires: Vec<P3>,
    pub radius: f32,
    /// The wheels found and those blown off.
    pub wheels: [usize; 2],
}

pub(crate) fn sub(a: P3, b: P3) -> P3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
pub(crate) fn add(a: P3, b: P3) -> P3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
pub(crate) fn mul(a: P3, k: f32) -> P3 {
    a.map(|x| x * k)
}
pub(crate) fn dot(a: P3, b: P3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
pub(crate) fn cross(a: P3, b: P3) -> P3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
pub(crate) fn len(a: P3) -> f32 {
    dot(a, a).sqrt()
}
pub(crate) fn smooth(a: f32, b: f32, x: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// 0..1 from an integer cell (splitmix64's finisher).
pub(crate) fn hash(x: i32, y: i32, z: i32, seed: u64) -> f32 {
    let mut h = seed ^ (x as u32 as u64) ^ ((y as u32 as u64) << 21) ^ ((z as u32 as u64) << 42);
    h = h.wrapping_add(0x9e37_79b9_7f4a_7c15);
    h = (h ^ (h >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    h = (h ^ (h >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    ((h ^ (h >> 31)) >> 40) as f32 / (1u32 << 24) as f32
}

/// Value noise, −1..1.
pub(crate) fn noise(p: P3, seed: u64) -> f32 {
    let c = p.map(f32::floor);
    let f = sub(p, c).map(|t| t * t * (3.0 - 2.0 * t));
    let i = c.map(|x| x as i32);
    let mut out = 0.0;
    for k in 0..8 {
        let b = [k & 1, k >> 1 & 1, k >> 2 & 1];
        let w = (0..3).map(|a| if b[a] == 1 { f[a] } else { 1.0 - f[a] }).product::<f32>();
        out += w * hash(i[0] + b[0], i[1] + b[1], i[2] + b[2], seed);
    }
    out * 2.0 - 1.0
}

fn noise3(p: P3, seed: u64) -> P3 {
    [noise(p, seed), noise(p, seed ^ 0x51), noise(p, seed ^ 0xa7)]
}

/// Bounds of the points (min, max).
pub(crate) fn bounds<'a>(v: impl Iterator<Item = &'a P3>) -> (P3, P3) {
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    for p in v {
        for a in 0..3 {
            lo[a] = lo[a].min(p[a]);
            hi[a] = hi[a].max(p[a]);
        }
    }
    (lo, hi)
}

/// The whole model as one mesh, its paint by vertex.
struct Soup {
    v: Vec<P3>,
    n: Vec<P3>,
    c: Vec<P3>,
    lods: Vec<Vec<u32>>,
}

/// Which of a model's triangle sets serve `TRIS` (`sizes`: each surface's sets' triangles, the finest first): the first
/// small enough, else the coarsest.
pub fn ranks(sizes: &[Vec<usize>]) -> Vec<usize> {
    let sets = sizes.iter().map(Vec::len).max().unwrap_or(0);
    let total = |k: usize| sizes.iter().filter_map(|s| s.get(k).or(s.last())).sum::<usize>();
    TRIS.iter().filter_map(|want| (0..sets).find(|k| total(*k) <= *want).or(sets.checked_sub(1))).collect()
}

/// The surfaces as one mesh with a triangle set for each of `TRIS`, only the vertices they use. A model with no coarse
/// enough set keeps its largest triangles.
fn merge(surfaces: &[&Surface]) -> Soup {
    let sizes: Vec<Vec<usize>> = surfaces.iter().map(|s| s.lods.iter().map(|l| l.len() / 3).collect()).collect();
    let mut out = Soup { v: vec![], n: vec![], c: vec![], lods: vec![] };
    let mut at: HashMap<(usize, u32), u32> = HashMap::new();
    for (want, k) in TRIS.into_iter().zip(ranks(&sizes)) {
        let mut tris: Vec<[u32; 3]> = Vec::new();
        for (si, s) in surfaces.iter().enumerate().filter(|(_, s)| !s.lods.is_empty()) {
            for t in s.lods[k.min(s.lods.len() - 1)].as_chunks::<3>().0 {
                if t.iter().any(|i| *i as usize >= s.v.len()) {
                    continue;
                }
                tris.push(t.map(|i| {
                    *at.entry((si, i)).or_insert_with(|| {
                        out.v.push(s.v[i as usize]);
                        out.n.push(s.n.get(i as usize).copied().unwrap_or([0.0, 1.0, 0.0]));
                        out.c.push(s.colour);
                        out.v.len() as u32 - 1
                    })
                }));
            }
        }
        if tris.len() > want {
            // ponytail: the smallest triangles go, which leaves pinholes; every unit model of ours has coarser sets.
            let area = |t: &[u32; 3]| {
                let [a, b, c] = t.map(|i| out.v[i as usize]);
                len(cross(sub(b, a), sub(c, a)))
            };
            tris.sort_by(|a, b| area(b).total_cmp(&area(a)));
            tris.truncate(want);
        }
        out.lods.push(tris.into_flattened());
    }
    out
}

impl Soup {
    /// Cuts every edge longer than `edge` in its middle, again and again, until the finest set is fine enough or holds
    /// CUT_TRIS triangles. Two triangles sharing an edge cut it at the same point, so no gap opens.
    fn cut(&mut self, edge: f32) {
        for _ in 0..8 {
            let Some(near) = self.lods.first() else { return };
            if near.len() / 3 >= CUT_TRIS {
                return;
            }
            let long = |v: &[P3], a: u32, b: u32| len(sub(v[a as usize], v[b as usize])) > edge;
            let mut mids: HashMap<(u32, u32), u32> = HashMap::new();
            let mut out = Vec::with_capacity(near.len() * 2);
            for t in near.as_chunks::<3>().0 {
                let m: [Option<u32>; 3] = std::array::from_fn(|k| {
                    let (a, b) = (t[k], t[(k + 1) % 3]);
                    long(&self.v, a, b).then(|| {
                        *mids.entry((a.min(b), a.max(b))).or_insert_with(|| {
                            let (a, b) = (a as usize, b as usize);
                            self.v.push(mul(add(self.v[a], self.v[b]), 0.5));
                            self.n.push(mul(add(self.n[a], self.n[b]), 0.5));
                            self.c.push(self.c[a]);
                            self.v.len() as u32 - 1
                        })
                    })
                });
                match m {
                    [None, None, None] => out.extend(t),
                    [Some(a), Some(b), Some(c)] => {
                        out.extend([t[0], a, c, a, t[1], b, c, b, t[2], a, b, c]);
                    }
                    _ => {
                        // The corners and the cuts in order round the triangle, as a fan from a cut.
                        let mut ring = Vec::with_capacity(5);
                        for k in 0..3 {
                            ring.push(t[k]);
                            ring.extend(m[k]);
                        }
                        let s = ring.iter().position(|i| m.contains(&Some(*i))).unwrap_or(0);
                        ring.rotate_left(s);
                        for k in 1..ring.len() - 1 {
                            out.extend([ring[0], ring[k], ring[k + 1]]);
                        }
                    }
                }
            }
            if mids.is_empty() {
                return;
            }
            // The far sets keep the uncut triangles.
            self.lods[0] = out;
        }
    }

    /// The model's loose parts: each vertex's part and each part's bounds (points within 5 mm count as one).
    fn parts(&self) -> (Vec<usize>, Vec<(P3, P3)>) {
        fn root(up: &mut [usize], mut i: usize) -> usize {
            while up[i] != i {
                up[i] = up[up[i]];
                i = up[i];
            }
            i
        }
        let mut up: Vec<usize> = (0..self.v.len()).collect();
        let mut seen: HashMap<[i32; 3], usize> = HashMap::new();
        for (i, p) in self.v.iter().enumerate() {
            let j = *seen.entry(p.map(|x| (x * 200.0).round() as i32)).or_insert(i);
            up[i] = j;
        }
        for t in self.lods.iter().flat_map(|l| l.as_chunks::<3>().0) {
            let a = root(&mut up, t[0] as usize);
            for k in [t[1], t[2]] {
                let b = root(&mut up, k as usize);
                up[b] = a;
            }
        }
        let mut ids: HashMap<usize, usize> = HashMap::new();
        let mut boxes: Vec<(P3, P3)> = Vec::new();
        let part = (0..self.v.len())
            .map(|i| {
                let r = root(&mut up, i);
                let id = *ids.entry(r).or_insert_with(|| {
                    boxes.push(([f32::MAX; 3], [f32::MIN; 3]));
                    boxes.len() - 1
                });
                for a in 0..3 {
                    boxes[id].0[a] = boxes[id].0[a].min(self.v[i][a]);
                    boxes[id].1[a] = boxes[id].1[a].max(self.v[i][a]);
                }
                id
            })
            .collect();
        (part, boxes)
    }
}

/// A road wheel among the parts: a disc standing on the ground, 0.5 to 1.7 m high, at most half as thick.
fn is_wheel((lo, hi): &(P3, P3)) -> bool {
    let [w, h, l] = sub(*hi, *lo);
    (0.5..1.7).contains(&h) && (h - l).abs() < 0.15 * h && w < 0.5 * h && w > 0.1 && lo[1] < 0.2
}

/// Each vertex's wheel (None: not a wheel's) and the wheels' bounds; what lies inside a tyre (its hub) goes with it.
fn wheels(s: &Soup) -> (Vec<Option<usize>>, Vec<(P3, P3)>) {
    let (part, boxes) = s.parts();
    let mut tyres: Vec<(P3, P3)> = boxes.iter().filter(|b| is_wheel(b)).copied().collect();
    tyres.dedup_by(|a, b| len(sub(a.0, b.0)) < 0.1);
    let inside = |b: &(P3, P3), t: &(P3, P3)| (0..3).all(|a| b.0[a] >= t.0[a] - 0.06 && b.1[a] <= t.1[a] + 0.06);
    let of: Vec<Option<usize>> = boxes.iter().map(|b| tyres.iter().position(|t| inside(b, t))).collect();
    (part.iter().map(|p| of[*p]).collect(), tyres)
}

/// The burnt-out wreck of a model. `seed` changes the damage from one wreck to the next.
pub fn break_up(surfaces: &[Surface], kind: Kind, seed: u64) -> Wreck {
    if kind == Kind::Building {
        return ruin(&surfaces.iter().filter(|s| !s.net).collect::<Vec<_>>(), seed);
    }
    let mut s = merge(&surfaces.iter().collect::<Vec<_>>());
    if s.v.is_empty() {
        return Wreck::default();
    }
    let (lo, hi) = bounds(s.v.iter());
    let size = sub(hi, lo);
    let extent = size[0].max(size[2]);
    if kind == Kind::Panel {
        s.cut(0.5);
        let mut w = fallen_panel(&s, seed);
        w.radius = 0.5 * extent;
        finish(&mut w, &s.n);
        return w;
    }
    s.cut((extent / 22.0).max(0.45));
    let r = |k: i32| hash(k, 7, 13, seed);
    let mut w = match kind {
        Kind::Aircraft => burnt_jet(&s, lo, hi, seed),
        _ => burnt_vehicle(&s, lo, hi, kind, seed),
    };
    w.radius = 0.5 * extent;
    // The holes blown in the skin.
    let holes: Vec<(P3, f32)> = (0..6)
        .map(|k| {
            let side = if r(k * 5) < 0.5 { lo[0] } else { hi[0] };
            let z = lo[2] + size[2] * (0.2 + 0.6 * r(k * 5 + 1));
            let c = [side * (0.4 + 0.6 * r(k * 5 + 2)), lo[1] + size[1] * (0.4 + 0.55 * r(k * 5 + 3)), z];
            (c, (0.05 + 0.055 * r(k * 5 + 4)) * extent.min(14.0))
        })
        .collect();
    let open = |i: u32| {
        let p = s.v.get(i as usize).copied().unwrap_or([0.0; 3]);
        holes.iter().any(|(c, r)| len(sub(p, *c)) < r * (1.0 + 0.45 * noise(mul(p, 2.3), seed ^ 3)))
    };
    for l in &mut w.lods {
        *l = l.as_chunks::<3>().0.iter().filter(|t| !t.iter().all(|i| open(*i))).flatten().copied().collect();
    }
    finish(&mut w, &s.n);
    // The fires: points spread over the upper surfaces.
    let tris = w.lods[0].as_chunks::<3>().0;
    let top = bounds(w.v.iter()).1[1];
    let mut up: Vec<P3> = tris
        .iter()
        .map(|t| mul(t.iter().fold([0.0; 3], |a, i| add(a, w.v[*i as usize])), 1.0 / 3.0))
        .filter(|p| p[1] > 0.25 * top)
        .collect();
    up.sort_by(|a, b| a[2].total_cmp(&b[2]));
    let n = 4;
    w.fires = (0..n).filter_map(|k| up.get(up.len() * (2 * k + 1) / (2 * n)).copied()).collect();
    w
}

/// The normals of the bent mesh (the model's own sharp edges stay sharp), its emptied triangles gone.
fn finish(w: &mut Wreck, old: &[P3]) {
    for l in &mut w.lods {
        let v = &w.v;
        let whole = |t: &[u32; 3]| {
            let [a, b, c] = t.map(|i| v[i as usize]);
            len(cross(sub(b, a), sub(c, a))) > 1e-5
        };
        *l = l.as_chunks::<3>().0.iter().filter(|t| whole(t)).flatten().copied().collect();
    }
    let mut n = vec![[0.0f32; 3]; w.v.len()];
    let mut done: HashSet<u32> = HashSet::new();
    for l in &w.lods {
        let fresh: HashSet<u32> = l.iter().copied().filter(|i| !done.contains(i)).collect();
        for t in l.as_chunks::<3>().0 {
            let [a, b, c] = t.map(|i| w.v[i as usize]);
            let f = cross(sub(b, a), sub(c, a));
            for i in t.iter().filter(|i| fresh.contains(i)) {
                n[*i as usize] = add(n[*i as usize], f);
            }
        }
        done.extend(fresh);
    }
    w.n = n
        .iter()
        .enumerate()
        .map(|(i, f)| {
            let keep = old.get(i).copied().unwrap_or([0.0, 1.0, 0.0]);
            let l = len(*f);
            if l < 1e-9 {
                return keep;
            }
            // Godot's front faces wind clockwise: the face normal points in; the model's own tells the side.
            let f = mul(*f, 1.0 / l);
            if dot(f, keep) < -0.2 || (dot(f, keep) < 0.2 && f[1] < 0.0) { mul(f, -1.0) } else { f }
        })
        .collect();
}

/// The dents of blast and heat: a few deep ones pushed in from the sides and the top, the skin buckled between.
struct Dents {
    at: Vec<(P3, P3, f32)>,
    fine: f32,
    seed: u64,
}

impl Dents {
    fn new(lo: P3, hi: P3, n: i32, fine: f32, seed: u64) -> Dents {
        let size = sub(hi, lo);
        let mid = mul(add(lo, hi), 0.5);
        let at = (0..n)
            .map(|k| {
                let r = |j: i32| hash(k, j, 99, seed);
                let mut c = [lo[0] + size[0] * r(0), lo[1] + size[1] * (0.4 + 0.6 * r(1)), lo[2] + size[2] * r(2)];
                if r(3) < 0.6 {
                    c[0] = if r(4) < 0.5 { lo[0] } else { hi[0] };
                } else {
                    c[1] = hi[1];
                }
                let to = sub([mid[0], mid[1], c[2]], c);
                let rad = (0.1 + 0.12 * r(5)) * size[0].max(size[2]);
                (c, mul(to, 0.5 / len(to).max(0.1) * rad), rad)
            })
            .collect();
        Dents { at, fine, seed }
    }

    fn bend(&self, p: P3) -> P3 {
        let mut q = p;
        for (c, push, r) in &self.at {
            q = add(q, mul(*push, 1.0 - smooth(0.0, 1.0, len(sub(p, *c)) / r)));
        }
        q = add(q, mul(noise3(mul(p, 0.9), self.seed), self.fine));
        add(q, mul(noise3(mul(p, 3.1), self.seed ^ 5), 0.35 * self.fine))
    }
}

/// `p` turned by `a` about the line along Z through (x, y).
fn roll(p: P3, x: f32, y: f32, a: f32) -> P3 {
    let (s, c) = a.sin_cos();
    let (dx, dy) = (p[0] - x, p[1] - y);
    [x + dx * c + dy * s, y + dy * c - dx * s, p[2]]
}

/// `p` turned by `a` about the line along X through (y, z).
fn pitch(p: P3, y: f32, z: f32, a: f32) -> P3 {
    let (s, c) = a.sin_cos();
    let (dy, dz) = (p[1] - y, p[2] - z);
    [p[0], y + dy * c - dz * s, z + dz * c + dy * s]
}

/// How high over the ground the hull's underside is (m): what lies under it covers an eighth of the footprint.
fn underside(s: &Soup, size: P3) -> f32 {
    let mut flat: Vec<(f32, f32)> = s.lods[0]
        .as_chunks::<3>()
        .0
        .iter()
        .map(|t| {
            let [a, b, c] = t.map(|i| s.v[i as usize]);
            ((a[1] + b[1] + c[1]) / 3.0, 0.5 * cross(sub(b, a), sub(c, a))[1].abs())
        })
        .collect();
    flat.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut left = size[0] * size[2] / 8.0;
    let at = flat.iter().find(|(_, area)| {
        left -= area;
        left <= 0.0
    });
    at.map_or(0.0, |(y, _)| *y)
}

/// A vehicle: the raised gear (a launcher, a radar) down over its side, the back sagging, some wheels blown off and
/// lying beside it, the hull down on its rims and leaning to the side with fewer wheels. A ship's hulk has its
/// dents only: it goes down (`Field`).
fn burnt_vehicle(s: &Soup, lo: P3, hi: P3, kind: Kind, seed: u64) -> Wreck {
    let r = |k: i32| hash(k, 31, 5, seed);
    let size = sub(hi, lo);
    let mid = mul(add(lo, hi), 0.5);
    let (of, tyres) = if kind == Kind::Ship { (vec![None; s.v.len()], vec![]) } else { wheels(s) };
    let gone: Vec<bool> = (0..tyres.len()).map(|k| hash(k as i32, 3, 77, seed) < 0.35).collect();
    let lean = |left: bool| tyres.iter().zip(&gone).filter(|(t, g)| **g && (t.0[0] < mid[0]) == left).count() as f32;
    let side = if r(0) < 0.5 { 1.0 } else { -1.0 };
    // Without a wheel found (merged into the hull, tracks, legs) the hull lies on the ground.
    let drop = match tyres.iter().map(|t| t.1[1] - t.0[1]).reduce(f32::max) {
        Some(high) => 0.3 * high,
        None => underside(s, size).clamp(0.12, 1.2),
    };
    let tilt = if kind == Kind::Ship {
        0.0
    } else {
        ((lean(false) - lean(true)) * 0.03).clamp(-0.08, 0.08) + side * 0.02 + 0.02 * (r(1) - 0.5)
    };
    // The hinge the raised gear falls over at: a mast all the way down, a launcher or a radar by a part.
    let mast = size[1] > 8.0;
    let hinge = if mast { lo[1] + 0.16 * size[1] } else { lo[1] + (0.42 * size[1]).max(2.0) };
    let fall = if kind == Kind::Ship || size[1] < 2.9 {
        0.0
    } else if mast {
        1.38 * side
    } else {
        (0.3 + 0.2 * r(2)) * side
    };
    let nod = if mast { 0.1 } else { 0.1 + 0.12 * r(3) };
    let dents = Dents::new(lo, hi, 6, (0.012 * size[2]).clamp(0.04, 0.11), seed);
    let bend = |p: P3| {
        let mut q = dents.bend(p);
        let up = smooth(0.0, 0.12 * size[1], p[1] - hinge);
        if up > 0.0 && fall != 0.0 {
            q = roll(q, mid[0] + side * 0.3 * size[0].min(3.0), hinge, fall * up);
            q = pitch(q, hinge, mid[2], nod * up);
            q[1] = q[1].min(p[1] + 0.1); // it falls: the far side does not rise
        }
        let along = ((p[2] - mid[2]) / (0.5 * size[2])).clamp(-1.0, 1.0);
        if kind != Kind::Ship {
            q[1] -= 0.022 * size[2].min(12.0) * (1.0 - along * along) + drop;
            q = roll(q, mid[0], 0.0, tilt);
        }
        // What reaches the ground crumples on it.
        let floor = 0.04 + 0.1 * (noise(mul(p, 1.7), seed ^ 9) + 1.0);
        if kind != Kind::Ship && q[1] < floor { [q[0], floor, q[2]] } else { q }
    };
    let mut v = Vec::with_capacity(s.v.len());
    let mut colour = Vec::with_capacity(s.v.len());
    for (i, p) in s.v.iter().enumerate() {
        let char = match of[i] {
            Some(k) => {
                let (a, b) = tyres[k];
                let c = mul(add(a, b), 0.5);
                let (h, w) = (b[1] - a[1], b[0] - a[0]);
                let d = sub(*p, c);
                v.push(if gone[k] {
                    // Flat on the ground beside the hull, 1 to 3 m out.
                    let out = if c[0] < mid[0] { -1.0 } else { 1.0 };
                    let at = out * (0.5 * size[0].min(4.0) + 0.5 * h + 0.4 + 2.0 * hash(k as i32, 4, 1, seed));
                    let z = c[2] + 2.0 * hash(k as i32, 5, 1, seed) - 1.0;
                    [mid[0] + at + d[1], 0.5 * w + d[0] * out, z + d[2]]
                } else {
                    // The tyre burnt off: the wheel sits lower, its rim on the ground.
                    [p[0], a[1] + (p[1] - a[1]) * 0.72, p[2]]
                });
                1.0
            }
            None => {
                v.push(bend(*p));
                (0.86 + 0.3 * noise(mul(*p, 0.55), seed ^ 21)).clamp(0.4, 1.0)
            }
        };
        colour.push([s.c[i][0], s.c[i][1], s.c[i][2], char]);
    }
    let wheels = [tyres.len(), gone.iter().filter(|g| **g).count()];
    Wreck { v, colour, lods: s.lods.clone(), wheels, ..Default::default() }
}

/// An aircraft burnt out where it stood: down on its belly, its back broken where the tanks burnt, one wing on the
/// ground, the fin leaning.
fn burnt_jet(s: &Soup, lo: P3, hi: P3, seed: u64) -> Wreck {
    let r = |k: i32| hash(k, 17, 3, seed);
    let size = sub(hi, lo);
    let mid = mul(add(lo, hi), 0.5);
    let side = if r(0) < 0.5 { 1.0 } else { -1.0 };
    let belly = 0.2 * size[1];
    let zb = mid[2] + size[2] * (0.02 + 0.12 * r(1));
    let dents = Dents::new(lo, hi, 5, 0.06, seed);
    let mut v = Vec::with_capacity(s.v.len());
    let mut colour = Vec::with_capacity(s.v.len());
    for (i, p) in s.v.iter().enumerate() {
        let mut q = dents.bend(*p);
        let x = q[0] - mid[0];
        let near = 1.0 - smooth(0.05, 0.24, (p[2] - zb).abs() / size[2]);
        let fin = smooth(0.5, 0.62, (p[1] - lo[1]) / size[1]);
        q = roll(q, mid[0], lo[1] + 0.5 * size[1], fin * 0.32 * side);
        // The wing on `side` hangs from its root to the ground.
        let out = (x * side - 0.13 * size[0]).max(0.0);
        q[1] -= belly + out * 0.3;
        q[1] = lo[1] + (q[1] - lo[1]) * (1.0 - 0.62 * near);
        // Both ends lift off the break.
        q[1] += 0.045 * ((p[2] - zb).abs() - 0.12 * size[2]).max(0.0);
        let floor = 0.03 + 0.09 * (noise(mul(*p, 1.9), seed ^ 9) + 1.0);
        q[1] = q[1].max(floor);
        v.push(q);
        let char = 0.55 + 0.6 * near + 0.45 * noise(mul(*p, 0.5), seed ^ 21);
        colour.push([s.c[i][0], s.c[i][1], s.c[i][2], char.clamp(0.25, 1.0)]);
    }
    let gone = |i: u32| {
        let p = s.v[i as usize];
        let d = [(p[0] - mid[0]) / 1.3, 0.0, p[2] - zb];
        len(d) < 0.085 * size[2] * (1.0 + 0.6 * noise(mul(p, 1.4), seed ^ 4)) && p[1] > lo[1] + 0.35 * size[1]
    };
    let lods = s
        .lods
        .iter()
        .map(|l| l.as_chunks::<3>().0.iter().filter(|t| !t.iter().any(|i| gone(*i))).flatten().copied().collect())
        .collect();
    Wreck { v, colour, lods, ..Default::default() }
}

/// The strafe panel's cloth, orange middle, wood and earth (linear, by eye).
const CLOTH: P3 = [0.5, 0.48, 0.41];
const ORANGE: P3 = [0.65, 0.08, 0.02];
const WOOD: P3 = [0.11, 0.07, 0.04];
const EARTH: P3 = [0.3, 0.2, 0.1];

/// A strafe panel shot down: the poles and the torn cloth flat on the ground, fallen the way they lean (away from the
/// shooter, along −Z), the cables slack, the earth berm before its foot as it was. Nothing burns.
fn fallen_panel(s: &Soup, seed: u64) -> Wreck {
    // The poles lean back 12 degrees and the cloth hangs between them (tools/enemy_models/range.py): how far before
    // that plane a point is, the cloth's own billow within 0.7 m.
    let (sin, cos) = 12f32.to_radians().sin_cos();
    let before = |p: P3| p[2] * cos + p[1] * sin;
    let stays = |p: P3| p[1] < 1.0 && p[2].abs() > 1.5;
    let cloth = |p: P3| p[1] > 1.2 && p[0].abs() < 8.1 && before(p).abs() < 0.7;
    let r = |k: i32| hash(k, 23, 11, seed);
    let holes: Vec<(P3, f32)> =
        (0..7).map(|k| ([15.0 * r(3 * k) - 7.5, 1.5 + 6.5 * r(3 * k + 1), 0.0], 0.5 + 0.9 * r(3 * k + 2))).collect();
    let skew = 0.3 * (r(90) - 0.5);
    let fall = |p: P3| {
        if stays(p) || p[1] <= 0.0 {
            return p;
        }
        // Laid along the ground by its length up the pole; a pole keeps its thickness, the cloth lies in folds.
        let d = before(p);
        let thick = if d.abs() < 0.7 { d.clamp(-0.17, 0.17) } else { -0.12 };
        let fold = if cloth(p) { 0.14 * (noise(mul(p, 1.3), seed) + 1.0) } else { 0.0 };
        let along = p[2] - p[1] * (1.0 / cos - sin / cos);
        let low = smooth(0.0, 0.6, p[1]);
        [p[0] + skew * p[1], p[1] * (1.0 - low) + (0.2 + thick + fold) * low, along]
    };
    let paint = |p: P3| {
        if cloth(p) {
            if p[0].abs() < 1.5 && (p[1] - 4.9).abs() < 1.5 { ORANGE } else { CLOTH }
        } else if p[1] < 1.0 && p[2] > 1.5 {
            EARTH
        } else {
            WOOD
        }
    };
    let torn = |t: &[u32; 3]| {
        t.iter().all(|i| {
            let p = s.v[*i as usize];
            let gap =
                |(c, r): &(P3, f32)| (p[0] - c[0]).hypot(p[1] - c[1]) < r * (1.0 + 0.6 * noise(mul(p, 2.1), seed ^ 3));
            cloth(p) && holes.iter().any(gap)
        })
    };
    let lods = s.lods.iter().map(|l| l.as_chunks::<3>().0.iter().filter(|t| !torn(t)).flatten().copied().collect());
    let colour = s.v.iter().map(|p| {
        let c = paint(*p);
        [c[0], c[1], c[2], 0.0]
    });
    Wreck {
        v: s.v.iter().map(|p| fall(*p)).collect(),
        colour: colour.collect(),
        lods: lods.collect(),
        ..Default::default()
    }
}

/// What the bomb hit.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ground {
    Soil,
    Runway,
    Roof,
    /// Under a wreck that did not burn: nothing is drawn, only a crater there is filled.
    Bare,
}

/// The crater of `kg` of explosive: [rim radius, depth, the scorched and strewn ground's radius] (m; docs: a Mk 84's
/// 429 kg make one 15 m wide, a smaller charge by the cube root; a runway's is narrower and shallow, a roof is only
/// scorched).
pub fn crater(kg: f64, ground: Ground) -> [f64; 3] {
    let r = 7.5 * (kg.max(1.0) / 429.0).cbrt();
    match ground {
        Ground::Soil => [r, 0.6 * r, 2.9 * r],
        Ground::Runway => [0.78 * r, 0.2 * r, 2.2 * r],
        Ground::Roof => [0.0, 0.0, 0.8 * r],
        Ground::Bare => [0.0; 3],
    }
}

/// A fire's flames and smoke (s) and the time its heat takes to fall to 1/e after the flames.
const FLAMES_S: f64 = 210.0;
const FLAMES_OUT_S: f64 = 300.0;
const SMOKE_OUT_S: f64 = 600.0;
const COOL_S: f64 = 240.0;
/// A fire put out by the cap dies in this time.
const CUT_S: f64 = 10.0;
/// A hit ship goes down in this time, listing SHIP_LIST.
const SINK_S: f64 = 150.0;
const SHIP_LIST: f64 = 0.45;

/// How a wreck stands `t` s after the hit.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Look {
    /// 0..1: the flames, the smoke, the heat an infrared camera sees, the glow of the embers.
    pub flames: f64,
    pub smoke: f64,
    pub heat: f64,
    pub glow: f64,
    /// A ship's: how far down, in its own heights, and its list (rad).
    pub sunk: f64,
    pub list: f64,
}

/// One wreck of the field.
#[derive(Clone, Debug)]
struct Fire {
    id: i64,
    born: f64,
    /// Put out by the cap at this time.
    cut: Option<f64>,
    ship: bool,
    size: f64,
    points: Vec<P3>,
    due: [f64; 2],
}

impl Fire {
    fn look(&self, now: f64) -> Look {
        let t = (now - self.born).max(0.0);
        let cut = self.cut.map_or(1.0, |c| (1.0 - (now - c) / CUT_S).clamp(0.0, 1.0));
        let out = self.cut.map_or(FLAMES_S, |c| (c - self.born).min(FLAMES_S));
        let sunk = if self.ship { (t / SINK_S).min(1.0).powf(1.6) } else { 0.0 };
        // What has nothing to burn (a strafe panel, a team's launcher) is cold.
        let dry = if self.points.is_empty() { 0.0 } else { 1.0 - (sunk * 1.6).min(1.0) };
        let flames = (1.0 - (t - FLAMES_S) / (FLAMES_OUT_S - FLAMES_S)).clamp(0.0, 1.0) * cut * dry;
        let smoke = (1.0 - (t - FLAMES_OUT_S) / (SMOKE_OUT_S - FLAMES_OUT_S)).clamp(0.0, 1.0) * cut * dry;
        Look {
            flames,
            smoke,
            heat: (-(t - out).max(0.0) / COOL_S).exp() * dry,
            glow: flames * (0.6 + 0.4 * (t * 1.7).sin().abs()),
            sunk,
            list: if self.ship { SHIP_LIST * (t / (0.4 * SINK_S)).min(1.0) } else { 0.0 },
        }
    }
}

/// One puff to draw: its wreck, the place in the wreck's frame, its speed up and sideways, life, widths, grey, whether
/// it is flame.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Puff {
    pub id: i64,
    pub at: P3,
    pub vel: P3,
    pub life: f64,
    pub width: [f64; 2],
    pub grey: f64,
    pub alpha: f64,
    pub fire: bool,
}

/// The wrecks of a flight, on the mission's clock.
#[derive(Clone, Debug, Default)]
pub struct Field {
    fires: Vec<Fire>,
    n: i32,
}

impl Field {
    /// A new wreck `id` with its burning points; the ids gone to keep MAX_WRECKS. Over MAX_BURNING the oldest fire
    /// goes out.
    pub fn add(&mut self, id: i64, now: f64, ship: bool, size: f64, points: Vec<P3>) -> Vec<i64> {
        self.fires.push(Fire { id, born: now, cut: None, ship, size, points, due: [now; 2] });
        let over = self.fires.len().saturating_sub(MAX_WRECKS);
        let gone = self.fires.drain(..over).map(|f| f.id).collect();
        let burning: Vec<usize> = (0..self.fires.len()).filter(|i| self.burns(*i, now)).collect();
        for i in &burning[..burning.len().saturating_sub(MAX_BURNING)] {
            self.fires[*i].cut = Some(now);
        }
        gone
    }

    fn burns(&self, i: usize, now: f64) -> bool {
        self.fires[i].cut.is_none() && self.fires[i].look(now).smoke > 0.0
    }

    pub fn len(&self) -> usize {
        self.fires.len()
    }

    pub fn is_empty(&self) -> bool {
        self.fires.is_empty()
    }

    /// The fires burning at `now`, those the cap has just put out left out.
    pub fn burning(&self, now: f64) -> usize {
        (0..self.fires.len()).filter(|i| self.burns(*i, now)).count()
    }

    /// Takes the wreck `id` off the field.
    pub fn remove(&mut self, id: i64) {
        self.fires.retain(|f| f.id != id);
    }

    /// Each wreck's look at `now`, and the puffs due since the last step: flames about 22 a second for a full
    /// fire, smoke 3.
    pub fn step(&mut self, now: f64) -> (Vec<(i64, Look)>, Vec<Puff>) {
        let mut looks = Vec::with_capacity(self.fires.len());
        let mut puffs = Vec::new();
        for f in &mut self.fires {
            let look = f.look(now);
            looks.push((f.id, look));
            for (k, (share, period)) in [(look.flames, 0.045), (look.smoke, 0.3)].into_iter().enumerate() {
                // A clock that jumped (a pause's end, time compression) owes no more than a second.
                f.due[k] = f.due[k].max(now - 1.0);
                while f.due[k] <= now {
                    // A dying fire's smoke thins but stays one column.
                    f.due[k] += if k == 0 { period / share.max(0.15) } else { period };
                    self.n = self.n.wrapping_add(1);
                    let n = self.n;
                    let r = |j: i32| f64::from(hash(n, j, 1, 0x5eed));
                    let Some(at) = f.points.get((r(0) * f.points.len() as f64) as usize).filter(|_| share > 0.0) else {
                        continue;
                    };
                    // Fires of a large thing are larger, up to a building's.
                    let big = (f.size / 4.5).sqrt().clamp(0.6, 2.2);
                    let jit = |j: i32, k: f64| ((r(j) - 0.5) * k * big) as f32;
                    puffs.push(if k == 0 {
                        Puff {
                            id: f.id,
                            at: add(*at, [jit(1, 1.8), jit(2, 0.5), jit(3, 1.8)]),
                            vel: [jit(4, 0.8), (1.4 + 2.2 * r(5)) as f32, jit(6, 0.8)],
                            life: 0.45 + 0.6 * r(7),
                            width: [(0.8 + 0.8 * r(8)) * big * share.sqrt(), 0.35 * big * share.sqrt()],
                            grey: 0.75 + 0.35 * r(9),
                            alpha: 0.7,
                            fire: true,
                        }
                    } else {
                        // Oil smoke: black over the flames, grey and thinner as the fire dies.
                        Puff {
                            id: f.id,
                            at: add(*at, [jit(1, 1.6), 0.6, jit(3, 1.6)]),
                            vel: [jit(4, 0.7), ((2.4 + 1.2 * r(5)) * (0.5 + 0.5 * look.flames)) as f32, jit(6, 0.7)],
                            life: 12.0 + 8.0 * r(7),
                            width: [2.2 * big, (11.0 + 5.0 * r(8)) * big * (0.4 + 0.6 * share)],
                            grey: 0.05 + 0.03 * r(9) + 0.16 * (1.0 - look.flames),
                            alpha: 0.12 + 0.43 * share * (0.45 + 0.55 * look.flames),
                            fire: false,
                        }
                    });
                }
            }
        }
        (looks, puffs)
    }
}

/// A mark on the ground: a bomb's crater or a wreck's scorched earth. `at` world (X east, Y north, height).
#[derive(Clone, Debug)]
pub struct Mark {
    pub at: [f64; 3],
    pub rim: f64,
    pub depth: f64,
    pub reach: f64,
    pub ground: Ground,
    pub born: f64,
    pub seed: f64,
    /// Its rings' points (world), laid on the ground when it was made.
    v: Vec<[f64; 3]>,
}

const SPOKES: usize = 28;
/// The rings, in rim radii inside the crater and as shares of the way from the rim to the reach outside.
const RINGS: [f64; 9] = [0.0, 0.5, 0.85, 1.0, 1.15, 0.12, 0.35, 0.65, 1.0];

/// The marks' one mesh: each vertex's point, its place in the mark (m from the middle), and [rim, depth, reach, kind],
/// [seed, birth].
#[derive(Clone, Debug, Default)]
pub struct MarkMesh {
    pub v: Vec<P3>,
    pub uv: Vec<[f32; 2]>,
    pub shape: Vec<f32>,
    pub age: Vec<[f32; 2]>,
    pub idx: Vec<u32>,
}

/// The ground's marks, the oldest first, at most MAX_MARKS.
#[derive(Clone, Debug, Default)]
pub struct Marks {
    pub list: Vec<Mark>,
}

impl Marks {
    /// Lays a mark on the ground `height` (world x, y; None: not loaded, the mark's own height).
    pub fn add(&mut self, mut m: Mark, height: impl Fn(f64, f64) -> Option<f64>) {
        let up = 0.05 + 0.1 * m.depth;
        for (k, ring) in RINGS.iter().enumerate() {
            let r = if k < 5 { ring * m.rim } else { 1.15 * m.rim + ring * (m.reach - 1.15 * m.rim) };
            // The rim's lip.
            let lip = if m.depth > 0.0 { up * [0.0, 0.0, 0.35, 1.0, 0.7, 0.3, 0.0, 0.0, 0.0][k] } else { 0.0 };
            for s in 0..SPOKES {
                let a = std::f64::consts::TAU * s as f64 / SPOKES as f64;
                let (x, y) = (m.at[0] + r * a.sin(), m.at[1] + r * a.cos());
                let h = if m.ground == Ground::Roof { None } else { height(x, y) };
                m.v.push([x, y, h.unwrap_or(m.at[2]) + 0.06 + lip]);
            }
        }
        self.list.push(m);
        let over = self.list.len().saturating_sub(MAX_MARKS);
        self.list.drain(..over);
    }

    /// Whether a wreck stands over the crater `m`: its mark (burnt or bare earth, no rim, a little wider than the wreck)
    /// reaches in. The hole is drawn in the ground's picture only, so a wreck would hang over it: it is drawn filled.
    fn under_wreck(&self, m: &Mark) -> bool {
        let mut burnt = self.list.iter().filter(|s| s.rim == 0.0 && s.ground != Ground::Roof);
        m.rim > 0.0 && burnt.any(|s| (s.at[0] - m.at[0]).hypot(s.at[1] - m.at[1]) < m.rim + 0.45 * s.reach)
    }

    /// The mesh in the scene's axes (X east, Y up, Z south) about the world point `from`.
    pub fn mesh(&self, from: [f64; 3]) -> MarkMesh {
        let mut out = MarkMesh::default();
        for m in &self.list {
            let at = out.v.len() as u32;
            let depth = if self.under_wreck(m) { 0.0 } else { m.depth };
            let kind = match m.ground {
                Ground::Soil => 0.0,
                Ground::Runway => 1.0,
                Ground::Roof => 2.0,
                Ground::Bare => continue,
            };
            for p in &m.v {
                out.v.push([(p[0] - from[0]) as f32, (p[2] - from[2]) as f32, (from[1] - p[1]) as f32]);
                out.uv.push([(p[0] - m.at[0]) as f32, (m.at[1] - p[1]) as f32]);
                out.shape.extend([m.rim as f32, depth as f32, m.reach as f32, kind]);
                out.age.push([m.seed as f32, m.born as f32]);
            }
            for k in 0..RINGS.len() - 1 {
                for s in 0..SPOKES {
                    let [a, b] = [s, (s + 1) % SPOKES].map(|s| at + (k * SPOKES + s) as u32);
                    let n = SPOKES as u32;
                    out.idx.extend([a, a + n, b + n, a, b + n, b]);
                }
            }
        }
        out
    }
}

impl Mark {
    pub fn new(at: [f64; 3], shape: [f64; 3], ground: Ground, now: f64, seed: f64) -> Mark {
        let [rim, depth, reach] = shape;
        Mark { at, rim, depth, reach, ground, born: now, seed, v: Vec::new() }
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// A box from `lo` to `hi` as a surface (12 triangles).
    pub(crate) fn boxed(lo: P3, hi: P3) -> Surface {
        let v =
            (0..8).map(|k| std::array::from_fn(|a| if k >> a & 1 == 1 { hi[a] } else { lo[a] })).collect::<Vec<P3>>();
        let mid = mul(add(lo, hi), 0.5);
        let n = v.iter().map(|p| sub(*p, mid)).collect();
        let q = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]];
        let idx = q.iter().flat_map(|q| [q[0], q[1], q[2], q[0], q[2], q[3]]).collect();
        Surface { v, n, colour: [0.3, 0.3, 0.2], net: false, lods: vec![idx] }
    }

    /// A truck: a hull and eight wheels (boxes as high as long stand for the tyres).
    fn truck() -> Vec<Surface> {
        let mut out = vec![boxed([-1.5, 0.8, -6.0], [1.5, 3.8, 6.0])];
        for x in [-1.5f32, 1.0] {
            for z in [-5.0f32, -2.5, 2.5, 5.0] {
                out.push(boxed([x, 0.0, z - 0.6], [x + 0.5, 1.2, z + 0.6]));
            }
        }
        out
    }

    #[test]
    fn a_vehicle_loses_wheels_and_height() {
        for seed in 0..20 {
            let m = truck();
            let w = break_up(&m, Kind::Vehicle, seed);
            assert_eq!(w.wheels[0], 8, "every wheel found");
            assert!(w.wheels[1] < 8);
            let (lo, hi) = bounds(w.v.iter());
            assert!(lo[1] >= -0.01, "nothing under the ground: {lo:?}");
            assert!(hi[1] > 1.5 && hi[1] < 4.4, "lower than it stood, and still there: {hi:?}");
            assert_eq!(w.fires.len(), 4);
            assert!(w.n.iter().all(|n| n.iter().all(|x| x.is_finite())));
        }
        assert!((0..20).any(|s| break_up(&truck(), Kind::Vehicle, s).wheels[1] > 1), "some wheels blown off");
    }

    #[test]
    fn a_mast_falls() {
        let mast = [boxed([-6.0, 0.0, -7.0], [6.0, 0.5, 7.0]), boxed([-0.5, 0.5, -0.5], [0.5, 25.0, 0.5])];
        let hi = bounds(break_up(&mast, Kind::Vehicle, 3).v.iter()).1;
        assert!(hi[1] < 12.0, "the mast is down: {hi:?}");
    }

    /// Every ground target of the data becomes what it is: its record names it, whatever its size.
    #[test]
    fn every_ground_target_by_its_record() {
        let want = [
            ("target_af_command", Kind::Building),
            ("target_barge", Kind::Ship),
            ("target_building", Kind::Building),
            ("target_f16", Kind::Aircraft),
            ("target_mig29", Kind::Aircraft),
            ("target_plant", Kind::Building),
            ("target_plant_isfahan", Kind::Building),
            ("target_plant_khojir", Kind::Building),
            ("target_radar", Kind::Vehicle),
            ("target_shelter", Kind::Building),
            ("target_sled", Kind::Vehicle),
            ("target_strafe", Kind::Panel),
            ("target_t72", Kind::Vehicle),
            ("target_tel", Kind::Vehicle),
            ("target_ural", Kind::Vehicle),
        ];
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/db/units");
        let mut got = Vec::new();
        for file in std::fs::read_dir(dir).unwrap() {
            let text = std::fs::read_to_string(file.unwrap().path()).unwrap();
            let rec: serde_json::Value = serde_json::from_str(&text).unwrap();
            let id = rec["id"].as_str().unwrap().to_string();
            if matches!(rec["class"].as_str(), Some("vehicle" | "ship")) {
                let kind = rec["wreck"].as_str().and_then(Kind::named);
                got.push((id.clone(), kind.unwrap_or_else(|| panic!("{id}: its record names no wreck"))));
            }
        }
        got.sort_by(|a, b| a.0.cmp(&b.0));
        assert_eq!(got, want.map(|(id, k)| (id.to_string(), k)));
    }

    /// A strafe panel as range.py builds it: two leaning poles, the cloth, the berm on the shooter's side.
    #[test]
    fn a_strafe_panel_falls_and_burns_not() {
        let lean = |mut s: Surface| {
            s.v.iter_mut().for_each(|p| p[2] -= p[1] * 12f32.to_radians().tan());
            s
        };
        let berm = boxed([-9.5, 0.0, 2.1], [9.5, 0.8, 4.4]);
        let mut m = vec![berm, lean(boxed([-8.0, 1.4, -0.02], [8.0, 8.4, 0.02]))];
        m.extend([-10.7f32, 10.7].map(|x| lean(boxed([x - 0.17, 0.0, -0.17], [x + 0.17, 9.5, 0.17]))));
        for seed in 0..20 {
            let w = break_up(&m, Kind::Panel, seed);
            let (lo, hi) = bounds(w.v.iter());
            assert!(lo[1] >= 0.0 && hi[1] < 0.95, "flat on the ground: {lo:?} {hi:?}");
            assert!((-10.5..-9.0).contains(&lo[2]), "away from the shooter, a pole's length: {lo:?}");
            assert!((hi[2] - 4.4).abs() < 0.01, "the berm stands: {hi:?}");
            assert!(w.fires.is_empty() && w.colour.iter().all(|c| c[3] == 0.0), "no fire");
        }
        let mut f = Field::default();
        f.add(1, 0.0, false, 13.0, vec![]);
        assert_eq!((f.burning(1.0), f.step(1.0).0[0].1.heat), (0, 0.0));
    }

    #[test]
    fn a_far_wreck_is_simpler() {
        let n = 200u32;
        let mut grid = Surface { colour: [0.2; 3], ..Default::default() };
        for j in 0..=n {
            for i in 0..=n {
                grid.v.push([i as f32 * 0.015 - 1.5, 1.0, j as f32 * 0.04 - 4.0]);
                grid.n.push([0.0, 1.0, 0.0]);
            }
        }
        let set = |step: usize| -> Vec<u32> {
            let quads = (0..n).step_by(step).flat_map(|j| (0..n).step_by(step).map(move |i| (i, j)));
            let (s, w) = (step as u32, n + 1);
            quads.flat_map(|(i, j)| [(i, j), (i + s, j), (i + s, j + s)]).map(|(i, j)| j * w + i).collect()
        };
        grid.lods = vec![set(1), set(2), set(4), set(8)];
        let w = break_up(&[grid], Kind::Vehicle, 1);
        let tris: Vec<usize> = w.lods.iter().map(|l| l.len() / 3).collect();
        assert!(tris.iter().zip(TRIS).all(|(t, max)| *t <= max && *t > 0), "{tris:?}");
        assert!(tris[2] < tris[0]);
    }

    #[test]
    fn a_cut_leaves_no_gap() {
        let mut s = merge(&[&boxed([-3.0, 0.0, -5.0], [3.0, 4.0, 5.0])]);
        s.cut(0.5);
        // Every edge of a closed box is shared by two triangles.
        let mut edges: HashMap<(u32, u32), i32> = HashMap::new();
        for t in s.lods[0].as_chunks::<3>().0 {
            for k in 0..3 {
                let (a, b) = (t[k], t[(k + 1) % 3]);
                *edges.entry((a.min(b), a.max(b))).or_default() += 1;
            }
        }
        assert!(edges.values().all(|n| *n == 2));
        assert!(s.lods[0].len() / 3 > 200);
    }

    #[test]
    fn caps_take_the_oldest_first() {
        let mut f = Field::default();
        for id in 0..MAX_WRECKS as i64 {
            assert!(f.add(id, id as f64, false, 4.0, vec![[0.0; 3]]).is_empty());
            assert!(f.burning(id as f64) <= MAX_BURNING);
        }
        let now = MAX_WRECKS as f64;
        assert_eq!(f.add(99, now, false, 4.0, vec![[0.0; 3]]), [0], "the oldest wreck goes");
        assert_eq!((f.len(), f.burning(now)), (MAX_WRECKS, MAX_BURNING));
        let (looks, _) = f.step(now + CUT_S);
        assert_eq!(looks[0].1.flames, 0.0, "the oldest fire is out");
        assert_eq!(looks.last().unwrap().1.flames, 1.0, "the newest burns");
        let mut m = Marks::default();
        for k in 0..MAX_MARKS + 5 {
            m.add(Mark::new([k as f64, 0.0, 0.0], crater(89.0, Ground::Soil), Ground::Soil, 0.0, 0.0), |_, _| None);
        }
        assert_eq!((m.list.len(), m.list[0].at[0]), (MAX_MARKS, 5.0));
        assert_eq!(m.mesh([0.0; 3]).v.len(), MAX_MARKS * RINGS.len() * SPOKES);
    }

    #[test]
    fn a_fire_burns_down_and_cools() {
        let mut f = Field::default();
        f.add(1, 100.0, false, 4.0, vec![[0.0, 2.0, 0.0]]);
        let (looks, puffs) = f.step(100.5);
        assert_eq!((looks[0].1.flames, looks[0].1.heat), (1.0, 1.0));
        assert!(puffs.iter().any(|p| p.fire) && puffs.iter().any(|p| !p.fire));
        assert!(f.step(5000.0).1.len() < 40, "a jump of the clock owes no flood");
        let at = |t: f64| f.fires[0].look(100.0 + t);
        assert!(at(FLAMES_OUT_S).flames == 0.0 && at(FLAMES_OUT_S).smoke == 1.0 && at(SMOKE_OUT_S).smoke == 0.0);
        assert!(at(400.0).heat < 0.5 && at(400.0).heat > 0.3 && at(1200.0).heat < 0.05);
    }

    #[test]
    fn a_hull_without_wheels_lies_on_the_ground() {
        // A launcher whose wheels are part of its hull's mesh: the hull 0.9 m up on thin legs.
        let mut m = vec![boxed([-1.5, 0.9, -6.0], [1.5, 2.5, 6.0])];
        m.push(boxed([-1.5, 0.0, -5.0], [-1.4, 0.9, -4.9]));
        for seed in 0..20 {
            let w = break_up(&m, Kind::Vehicle, seed);
            assert_eq!(w.wheels[0], 0);
            let low = w.v.iter().filter(|p| p[1] < 0.35).count();
            assert!(low * 5 > w.v.len(), "its underside on the ground: {low} of {}", w.v.len());
        }
    }

    #[test]
    fn a_wreck_stands_over_no_hole() {
        let soil = |x: f64, shape| Mark::new([x, 0.0, 0.0], shape, Ground::Soil, 0.0, 0.0);
        let bare = Mark::new([0.0; 3], [0.0, 0.0, 13.0], Ground::Bare, 0.0, 0.0);
        let mut panel = Marks::default();
        panel.add(bare, |_, _| None);
        assert!(panel.mesh([0.0; 3]).v.is_empty(), "nothing is drawn under a wreck that did not burn");
        panel.add(soil(3.0, crater(89.0, Ground::Soil)), |_, _| None);
        assert_eq!(panel.mesh([0.0; 3]).shape[1], 0.0, "but a crater there is filled");
        let mut m = Marks::default();
        m.add(soil(0.0, crater(89.0, Ground::Soil)), |_, _| None);
        m.add(soil(100.0, crater(89.0, Ground::Soil)), |_, _| None);
        m.add(soil(4.0, [0.0, 0.0, 8.0]), |_, _| None); // the wreck, after the bomb
        let depth: Vec<f32> = m.mesh([0.0; 3]).shape.chunks(4 * RINGS.len() * SPOKES).map(|s| s[1]).collect();
        assert!(depth[0] == 0.0 && depth[1] > 1.0, "{depth:?}");
    }

    #[test]
    fn a_ship_sinks() {
        let mut f = Field::default();
        f.add(1, 0.0, true, 10.0, vec![[0.0; 3]]);
        let (looks, _) = f.step(SINK_S);
        assert_eq!((looks[0].1.sunk, looks[0].1.flames), (1.0, 0.0));
    }

    #[test]
    fn craters_by_the_charge_and_the_ground() {
        let [r, d, reach] = crater(429.0, Ground::Soil);
        assert_eq!((2.0 * r, reach > 2.0 * r, d > 0.0), (15.0, true, true));
        let small = crater(89.0, Ground::Soil);
        assert!((2.0 * small[0] - 8.9).abs() < 0.1, "a Mk 82's: {small:?}");
        assert!(crater(429.0, Ground::Runway)[1] < 0.5 * d);
        assert_eq!(crater(429.0, Ground::Roof)[..2], [0.0, 0.0]);
    }
}
