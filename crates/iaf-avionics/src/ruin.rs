//! A bombed building (Modern IAF, modern-iaf/docs/weapons.md §2.1), made from the outline of any building model: `ruin`
//! reads its walls and its roof (`Plan`) and builds them again as thick walls broken in steps, floors and a roof hanging
//! where they still stand, columns with their bars bare, bent steel, fallen slabs and heaps of rubble. A flat roof makes
//! a concrete building with storeys and windows, a pitched one a steel hall. The shapes follow photographs of a
//! shelled concrete office block and a burnt steel warehouse (weapons.md's sources); the sizes are inferred.

use crate::wreck::{P3, Surface, Wreck, add, bounds, cross, dot, hash, len, mul, noise, smooth, sub};

/// A ruin's triangles near, further off and far away, at most (a building is as large as ten vehicles).
pub const RUIN_TRIS: [usize; 3] = [20_000, 3_500, 900];
/// Linear colours: the plaster outside, bare concrete, the hall's sheet, its steel.
const PLASTER: P3 = [0.44, 0.4, 0.33];
const CONCRETE: P3 = [0.27, 0.255, 0.23];
const SHEET: P3 = [0.36, 0.36, 0.34];
const STEEL: P3 = [0.085, 0.055, 0.04];
/// A wall's thickness and a floor's (m).
const WALL: f32 = 0.45;
const FLOOR: f32 = 0.3;
/// The step a wall's outline is read at (m).
const BIN: f32 = 0.5;
/// Walls of one direction nearer than this are one (a parapet, a plinth, a vault's strips).
const SAME_WALL: f32 = 2.0;

type P2 = [f32; 2];

/// A wall seen from above: from `at` along `dir`, its outside toward `out`; `rows` its bottom and top at each BIN.
struct Line {
    at: P2,
    dir: P2,
    out: P2,
    rows: Vec<Option<[f32; 2]>>,
}

impl Line {
    fn len(&self) -> f32 {
        self.rows.len() as f32 * BIN
    }
    /// The point `u` along it and `d` outside its face.
    fn point(&self, u: f32, d: f32) -> P2 {
        [0, 1].map(|a| self.at[a] + self.dir[a] * u + self.out[a] * d)
    }
    fn row(&self, u: f32) -> Option<[f32; 2]> {
        *self.rows.get((u / BIN) as usize)?
    }
    /// The nearest point of it to `p`.
    fn nearest(&self, p: P2) -> P2 {
        let u = (p[0] - self.at[0]) * self.dir[0] + (p[1] - self.at[1]) * self.dir[1];
        self.point(u.clamp(0.0, self.len()), 0.0)
    }
}

fn apart(a: P2, b: P2) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

/// What the model says of the building: its walls, its roof's height on a grid (None: open), its height.
struct Plan {
    walls: Vec<Line>,
    roof: Vec<Option<f32>>,
    from: P2,
    cell: f32,
    n: [usize; 2],
    lo: P3,
    hi: P3,
    high: f32,
    /// A steel hall: most of its roof is pitched.
    hall: bool,
}

impl Plan {
    fn new(tris: &[[P3; 3]]) -> Plan {
        let (lo, hi) = bounds(tris.iter().flatten());
        let size = sub(hi, lo);
        let cell = (size[0].max(size[2]) / 90.0).max(0.8);
        let n = [0, 2].map(|a| (size[a] / cell).ceil() as usize + 1);
        let mut p = Plan {
            walls: vec![],
            roof: vec![None; n[0] * n[1]],
            from: [lo[0], lo[2]],
            cell,
            n,
            lo,
            hi,
            high: 0.0,
            hall: false,
        };
        let (mut flat, mut pitched, mut volume) = (0.0f32, 0.0f32, 0.0f32);
        let mut upright: Vec<(f32, f32, [P3; 3])> = Vec::new();
        for t in tris {
            let f = cross(sub(t[1], t[0]), sub(t[2], t[0]));
            let area = 0.5 * len(f);
            let up = f[1].abs() / (2.0 * area).max(1e-6);
            let top = t.iter().map(|q| q[1]).fold(f32::MIN, f32::max);
            if area < 1e-4 {
                continue;
            }
            if up < 0.6 {
                // Its way out: Godot's front faces wind clockwise, so the face's own normal points in.
                let h = f[0].hypot(f[2]);
                upright.push((-f[0] / h, -f[2] / h, *t));
            } else if top > 0.25 * hi[1] {
                *(if up > 0.997 { &mut flat } else { &mut pitched }) += area;
                volume += area * top;
                p.cover(t);
            }
        }
        p.hall = pitched > flat;
        p.high = if flat + pitched > 0.0 { volume / (flat + pitched) } else { hi[1] };
        p.trace(&upright);
        p
    }

    /// Marks the grid under a roof's triangle with its height.
    fn cover(&mut self, t: &[P3; 3]) {
        let [a, b, c] = t;
        let det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2]);
        if det.abs() < 1e-6 {
            return;
        }
        let range = |axis: usize, k: usize| {
            let v = t.map(|q| (q[axis] - self.from[k]) / self.cell);
            let (lo, hi) = (v.iter().copied().fold(f32::MAX, f32::min), v.iter().copied().fold(f32::MIN, f32::max));
            lo.max(0.0) as usize..=(hi.max(0.0) as usize).min(self.n[k] - 1)
        };
        for j in range(2, 1) {
            for i in range(0, 0) {
                let (x, z) = (self.from[0] + (i as f32 + 0.5) * self.cell, self.from[1] + (j as f32 + 0.5) * self.cell);
                let u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / det;
                let v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / det;
                if u >= 0.0 && v >= 0.0 && u + v <= 1.0 {
                    let y = u * a[1] + v * b[1] + (1.0 - u - v) * c[1];
                    let r = &mut self.roof[j * self.n[0] + i];
                    *r = Some(r.map_or(y, |h| h.max(y)));
                }
            }
        }
    }

    /// The roof's height over a place, None outside.
    fn roof(&self, p: P2) -> Option<f32> {
        let k = [0, 1].map(|a| (p[a] - self.from[a]) / self.cell);
        if k.iter().any(|x| *x < 0.0) || k[0] as usize >= self.n[0] || k[1] as usize >= self.n[1] {
            return None;
        }
        self.roof[k[1] as usize * self.n[0] + k[0] as usize]
    }

    /// The roof's height to rebuild it by: a flat one's own (not a stair tower's on it), a pitched one's lowest round a
    /// place, which may stand at its edge.
    fn eaves(&self, p: P2) -> Option<f32> {
        if !self.hall {
            return Some(self.high);
        }
        self.roof(p).or_else(|| {
            let round = (0..25).filter_map(|k| {
                self.roof([p[0] + (k % 5 - 2) as f32 * self.cell, p[1] + (k / 5 - 2) as f32 * self.cell])
            });
            round.min_by(f32::total_cmp)
        })
    }

    /// The upright triangles as walls: those of one direction in one plane are one.
    fn trace(&mut self, upright: &[(f32, f32, [P3; 3])]) {
        let mut groups: Vec<(P2, f32, Vec<&[P3; 3]>)> = Vec::new();
        for (x, z, t) in upright {
            let mut out = [*x, *z];
            let mid = mul(t.iter().fold([0.0; 3], |a, q| add(a, *q)), 1.0 / 3.0);
            // A model wound the other way: the outside is where no roof is.
            let side = |s: f32| self.roof([mid[0] + out[0] * s, mid[2] + out[1] * s]).is_some();
            if side(1.5 * self.cell) && !side(-1.5 * self.cell) {
                out = out.map(|v| -v);
            }
            let off = mid[0] * out[0] + mid[2] * out[1];
            let same = |g: &&mut (P2, f32, Vec<&[P3; 3]>)| {
                g.0[0] * out[0] + g.0[1] * out[1] > 0.99 && (g.1 - off).abs() < SAME_WALL
            };
            match groups.iter_mut().find(same) {
                Some(g) => g.2.push(t),
                None => groups.push((out, off, vec![t])),
            }
        }
        for (out, off, list) in groups {
            let dir = [-out[1], out[0]];
            let along = |q: &P3| q[0] * dir[0] + q[2] * dir[1];
            let ends = list.iter().flat_map(|t| t.iter()).map(along);
            let (a, b) = ends.fold((f32::MAX, f32::MIN), |r, u| (r.0.min(u), r.1.max(u)));
            let mut rows: Vec<Option<[f32; 2]>> = vec![None; ((b - a) / BIN).round().max(1.0) as usize];
            for t in &list {
                for (k, row) in rows.iter_mut().enumerate() {
                    let u = a + (k as f32 + 0.5) * BIN;
                    // The triangle's heights over `u`: where its edges cross it.
                    for e in 0..3 {
                        let (p, q) = (&t[e], &t[(e + 1) % 3]);
                        let (up, uq) = (along(p), along(q));
                        if (up <= u) == (uq <= u) {
                            continue;
                        }
                        let y = p[1] + (q[1] - p[1]) * (u - up) / (uq - up);
                        let r = row.get_or_insert([y, y]);
                        *r = [r[0].min(y), r[1].max(y)];
                    }
                }
            }
            // What stands on the roof (a stair tower, a duct) is no wall, nor is a kerb.
            let stands = |r: &[f32; 2]| r[0] < 0.4 * self.high && r[1] > 0.3 * self.high;
            for r in &mut rows {
                *r = r.filter(stands);
            }
            if rows.iter().flatten().count() as f32 * BIN < 1.5 {
                continue;
            }
            let at = [0, 1].map(|k| out[k] * off + dir[k] * a);
            self.walls.push(Line { at, dir, out, rows });
        }
    }
}

/// The ruin's mesh as it grows: a triangle set for each of `RUIN_TRIS`, none over its share.
struct Build {
    w: Wreck,
    seed: u64,
    n: i32,
}

impl Build {
    fn r(&mut self) -> f32 {
        self.n += 1;
        hash(self.n, 11, 3, self.seed)
    }
    /// −1..1.
    fn s(&mut self) -> f32 {
        2.0 * self.r() - 1.0
    }
    fn room(&self, level: usize, share: f32) -> bool {
        ((self.w.lods[level].len() / 3) as f32) < share * RUIN_TRIS[level] as f32
    }

    /// A flat face with the outside toward `out`, in the sets of `levels`.
    fn face(&mut self, p: &[P3], out: P3, colour: P3, soot: f32, levels: &[usize]) {
        let f = (2..p.len()).fold([0.0; 3], |a, k| add(a, cross(sub(p[k - 1], p[0]), sub(p[k], p[0]))));
        let l = len(f);
        if l < 1e-5 {
            return;
        }
        let turned = dot(f, out) > 0.0;
        let n = mul(f, if turned { 1.0 / l } else { -1.0 / l });
        let at = self.w.v.len() as u32;
        for q in p {
            self.w.v.push(*q);
            self.w.n.push(n);
            self.w.colour.push([colour[0], colour[1], colour[2], soot]);
        }
        for level in levels {
            if self.w.lods[*level].len() / 3 + p.len() - 2 > RUIN_TRIS[*level] {
                continue;
            }
            for k in 1..p.len() as u32 - 1 {
                // Clockwise from outside.
                let t = if turned { [at, at + k + 1, at + k] } else { [at, at + k, at + k + 1] };
                self.w.lods[*level].extend(t);
            }
        }
    }

    /// A box by its corners (bit 0: along x, 1: y, 2: z), without its bottom when `open`.
    fn block(&mut self, c: &[P3; 8], open: bool, colour: P3, soot: f32, levels: &[usize]) {
        let mid = mul(c.iter().fold([0.0; 3], |a, q| add(a, *q)), 0.125);
        for q in [[2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4]]
            .iter()
            .take(6 - usize::from(open))
        {
            let p = q.map(|k| c[k]);
            let m = mul(p.iter().fold([0.0; 3], |a, q| add(a, *q)), 0.25);
            self.face(&p, sub(m, mid), colour, soot, levels);
        }
    }

    /// A bar `w` wide and `h` high through the points of `path`.
    fn bar(&mut self, path: &[P3], w: f32, h: f32, colour: P3, soot: f32, levels: &[usize]) {
        for p in path.windows(2) {
            let d = sub(p[1], p[0]);
            let l = len(d).max(1e-3);
            let d = mul(d, 1.0 / l);
            let side = if d[1].abs() > 0.95 { [1.0, 0.0, 0.0] } else { cross(d, [0.0, 1.0, 0.0]) };
            let side = mul(side, 0.5 * w / len(side));
            let up = cross(side, d);
            let up = mul(up, 0.5 * h / len(up));
            let c = std::array::from_fn(|k| {
                let q = if k & 4 == 0 { p[0] } else { p[1] };
                let q = add(q, if k & 1 == 0 { mul(side, -1.0) } else { side });
                add(q, if k & 2 == 0 { mul(up, -1.0) } else { up })
            });
            self.block(&c, false, colour, soot, levels);
        }
    }

    /// Bare reinforcing bars standing out of a break at `p` toward `d`.
    fn rods(&mut self, p: P3, d: P3, spread: f32, n: usize) {
        for _ in 0..n {
            if !self.room(0, 0.97) {
                return;
            }
            let a = add(p, [self.s() * spread, 0.0, self.s() * spread]);
            let l = 0.5 + 0.9 * self.r();
            let b = add(a, mul(d, l));
            let c = add(b, [self.s() * 0.6, 0.35 * self.s(), self.s() * 0.6]);
            for (q, r) in [(a, b), (b, c)] {
                let side = [0.035, 0.0, 0.0];
                let ahead = [0.0, 0.0, 0.035];
                self.face(&[sub(q, side), add(q, side), add(r, side), sub(r, side)], ahead, STEEL, 0.4, &[0]);
                self.face(&[sub(q, ahead), add(q, ahead), add(r, ahead), sub(r, ahead)], side, STEEL, 0.4, &[0]);
            }
        }
    }

    /// A broken piece about `at` with the half sizes `h`, turned any way by `tilt` (rad), its corners knocked off.
    fn chunk(&mut self, at: P3, h: P3, tilt: f32, colour: P3, soot: f32, levels: &[usize]) {
        let (yaw, a, b) = (self.r() * std::f32::consts::TAU, self.s() * tilt, self.s() * tilt);
        let c = std::array::from_fn(|k| {
            let q: P3 = std::array::from_fn(|i| {
                let s = if k >> i & 1 == 1 { 1.0 } else { -1.0 };
                s * h[i] * (1.0 - 0.45 * self.r())
            });
            add(at, turn(q, yaw, a, b))
        });
        self.block(&c, true, colour, soot, levels);
    }

    /// A fallen piece of floor: an uneven plate of the half sizes and the thickness `r` (x, thick, z), turned by `tilt`
    /// (its way round, then its slopes).
    fn slab(&mut self, at: P3, r: P3, tilt: [f32; 3], colour: P3, soot: f32, levels: &[usize]) {
        let n = 5 + (self.r() * 3.0) as usize;
        let ring: Vec<P2> = (0..n)
            .map(|k| {
                let a = (k as f32 + 0.35 * self.s()) / n as f32 * std::f32::consts::TAU;
                let l = 0.75 + 0.3 * self.r();
                [a.cos() * r[0] * l, a.sin() * r[2] * l]
            })
            .collect();
        let put = |q: P2, y: f32| add(at, turn([q[0], y, q[1]], tilt[0], tilt[1], tilt[2]));
        let up = turn([0.0, 1.0, 0.0], tilt[0], tilt[1], tilt[2]);
        let top: Vec<P3> = ring.iter().map(|q| put(*q, 0.5 * r[1])).collect();
        let under: Vec<P3> = ring.iter().map(|q| put(*q, -0.5 * r[1])).collect();
        self.face(&top, up, colour, soot, levels);
        self.face(&under, mul(up, -1.0), colour, 0.7, levels);
        for k in 0..n {
            let j = (k + 1) % n;
            let out = sub(mul(add(top[k], top[j]), 0.5), add(at, mul(up, 0.5 * r[1])));
            self.face(&[top[k], top[j], under[j], under[k]], out, mul(CONCRETE, 1.25), 0.1, levels);
        }
        let k = (self.r() * n as f32) as usize % n;
        let edge = mul(add(top[k], under[(k + 1) % n]), 0.5);
        let out = sub(edge, at);
        self.rods(edge, mul(out, 1.0 / len(out).max(0.1)), 0.7, 3);
    }
}

/// `q` tipped by `a` about X and `b` about Z, then turned by `yaw`.
fn turn(q: P3, yaw: f32, a: f32, b: f32) -> P3 {
    let (s, c) = a.sin_cos();
    let q = [q[0], q[1] * c - q[2] * s, q[1] * s + q[2] * c];
    let (s, c) = b.sin_cos();
    let q = [q[0] * c - q[1] * s, q[0] * s + q[1] * c, q[2]];
    let (s, c) = yaw.sin_cos();
    [q[0] * c + q[2] * s, q[1], q[2] * c - q[0] * s]
}

/// Where the bombs hit and what they left standing.
struct Hits {
    at: Vec<(P2, f32)>,
    seed: u64,
}

impl Hits {
    fn new(plan: &Plan, seed: u64) -> Hits {
        let size = sub(plan.hi, plan.lo);
        let n = (size[0] * size[2] / 4500.0).round().clamp(1.0, 6.0) as i32;
        let reach = 0.8 * (0.5 * size[0].max(size[2])).min(38.0);
        let mut at: Vec<(P2, f32)> = Vec::new();
        for k in 0..60 {
            let r = |j: i32| hash(k, j, 23, seed);
            let p = [0, 1].map(|a| plan.from[a] + size[2 * a] * (0.15 + 0.7 * r(a as i32)));
            if at.len() < n as usize && plan.roof(p).is_some() && at.iter().all(|(q, _)| apart(p, *q) > 1.2 * reach) {
                at.push((p, reach * (0.8 + 0.4 * r(2))));
            }
        }
        if at.is_empty() {
            at.push(([0, 1].map(|a| plan.from[a] + 0.5 * size[2 * a]), reach));
        }
        Hits { at, seed }
    }

    /// The share of the height that still stands at a place: 0 at a hit, 1 away from them.
    fn stands(&self, p: P2) -> f32 {
        let d = self.at.iter().map(|(q, r)| apart(p, *q) / r).fold(f32::MAX, f32::min);
        let at = |k: f32, s: u64| noise([p[0] * k, 1.5, p[1] * k], self.seed ^ s);
        smooth(0.4, 1.3, d + 0.3 * at(0.07, 1) + 0.14 * at(0.31, 2))
    }
}

/// One upright piece of a wall: from `u[0]` to `u[1]` along it, solid between each [bottom, top], its top uneven by
/// `slant` and leaning `lean` out.
struct Piece {
    u: P2,
    solid: Vec<[f32; 2]>,
    slant: f32,
    lean: f32,
}

/// The parts of `a` that `b` does not cover.
fn bare(a: [f32; 2], b: &[[f32; 2]]) -> Vec<[f32; 2]> {
    let mut out = vec![];
    let mut y = a[0];
    for r in b {
        if r[0] > y {
            out.push([y, r[0].min(a[1])]);
        }
        y = y.max(r[1]);
    }
    out.push([y, a[1]]);
    out.retain(|r| r[1] - r[0] > 0.02);
    out
}

struct Ruin<'a> {
    plan: &'a Plan,
    hits: Hits,
    storey: f32,
    b: Build,
}

impl Ruin<'_> {
    /// The rubble's height over the ground at a place; below 0 there is none.
    fn heap(&self, p: P2) -> f32 {
        let tall = self.plan.high.min(14.0);
        let gone = 1.0 - self.hits.stands(p);
        let at = |k: f32| noise([p[0] * k, 0.5, p[1] * k], self.b.seed ^ 8);
        let wall = self.plan.walls.iter().map(|w| apart(w.nearest(p), p)).fold(f32::MAX, f32::min);
        let rough = 0.35 * at(0.21) + 0.3 * at(0.55) + 0.15 * at(1.3);
        if self.plan.roof(p).is_some() {
            let foot = 0.07 * (1.0 - smooth(0.0, 5.0, wall));
            (0.03 + foot + 0.17 * gone * gone) * tall * (1.0 + 1.3 * rough) + 0.12
        } else {
            // What fell out over the wall.
            let reach = 1.5 + (2.0 + 0.45 * tall) * gone + 2.0 * at(0.17);
            (0.03 + 0.17 * gone) * tall * (1.0 + 1.2 * rough) * (1.0 - wall / reach.max(0.5)) - 0.15
        }
    }

    /// The rubble's height by a building's level `y`: a point on it.
    fn on_heap(&self, p: P2) -> P3 {
        [p[0], self.heap(p).max(0.0), p[1]]
    }

    /// A place under the roof, more often where it fell.
    fn inside(&mut self) -> Option<P2> {
        let size = sub(self.plan.hi, self.plan.lo);
        for _ in 0..12 {
            let p = [self.plan.from[0] + size[0] * self.b.r(), self.plan.from[1] + size[2] * self.b.r()];
            if self.plan.roof(p).is_some() && self.b.r() > 0.75 * self.hits.stands(p) {
                return Some(p);
            }
        }
        None
    }

    /// The wall `w` in pieces about `step` m wide; at level 0 with its windows.
    fn pieces(&mut self, w: &Line, step: f32, level: usize) -> Vec<Piece> {
        let hall = self.plan.hall;
        let mut out = Vec::new();
        let mut u = 0.0;
        let end = w.len();
        // Windows at an even pitch, a pier at each end of the wall.
        let bays = (end / 3.6).floor().max(1.0);
        let pitch = end / bays;
        while u < end - 0.05 {
            let next = u + step * (0.45 + 1.1 * self.b.r());
            let mut to = if end - next < 0.4 * step { end } else { next };
            let bay = (u / pitch).floor();
            let (l, r) = ((bay + 0.28) * pitch, (bay + 0.72) * pitch);
            let open = !hall && level == 0 && u >= l - 0.01 && u < r - 0.01;
            if !hall && level == 0 {
                let edge = if u < l - 0.01 {
                    l
                } else if open {
                    r
                } else {
                    l + pitch
                };
                if to > edge - 0.3 {
                    to = edge.min(end);
                }
            }
            // An unbroken stretch is one piece up to its next window.
            let edge = if hall || level > 0 {
                u + 3.0 * step
            } else if u < l - 0.01 {
                l
            } else if open {
                r
            } else {
                l + pitch
            };
            if self.hits.stands(w.point(u, 0.0)).min(self.hits.stands(w.point(edge.min(end), 0.0))) > 0.97 {
                to = edge.min(end);
            }
            let mid = 0.5 * (u + to);
            let Some([lo, hi]) = w.row(mid) else {
                u = to;
                continue;
            };
            let stands = self.hits.stands(w.point(mid, 0.0));
            let mut top = hi;
            let mut slant = 0.0;
            if stands < 0.96 {
                // Broken in courses.
                let share = 0.05 + 0.95 * stands + 0.16 * self.b.s() * (1.0 - stands * stands);
                top = ((hi * share / 0.4).round() * 0.4).clamp(0.4, hi);
                slant = 0.3 * self.b.s();
            }
            // Under the ground for a slope, or over a door.
            let foot = if lo > 1.5 { lo } else { lo.max(-3.0) };
            let mut solid = vec![[foot, top]];
            if open {
                for k in 0..(hi / self.storey).round() as i32 {
                    let y = k as f32 * self.storey;
                    let (sill, head) = (y + 0.28 * self.storey, y + 0.74 * self.storey);
                    let Some(last) = solid.pop() else { break };
                    if last[1] <= sill + 0.2 {
                        solid.push(last);
                        break;
                    }
                    solid.push([last[0], sill]);
                    if last[1] > head + 0.25 {
                        solid.push([head, last[1]]);
                    } else {
                        break;
                    }
                }
            }
            solid.retain(|s| s[1] - s[0] > 0.05);
            // A hall's sheet hangs from its frame: torn panels lean.
            let lean = if hall && stands < 0.96 { 0.16 * self.b.s() * top } else { 0.0 };
            if !solid.is_empty() {
                out.push(Piece { u: [u, to], solid, slant, lean });
            }
            u = to;
        }
        out
    }

    fn wall(&mut self, w: &Line, step: f32, level: usize) {
        let hall = self.plan.hall;
        let thick = if hall { 0.22 } else { WALL };
        let pieces = self.pieces(w, step, level);
        let levels = [level];
        for (k, p) in pieces.iter().enumerate() {
            if !self.b.room(level, if level == 0 { 0.42 } else { 0.62 }) {
                return;
            }
            let last = p.solid.len() - 1;
            let mid = w.point(0.5 * (p.u[0] + p.u[1]), 0.0);
            let gone = 1.0 - self.hits.stands(mid);
            let shade = 0.95 + 0.07 * self.b.r();
            let (outer, inner) = if hall { (SHEET, SHEET) } else { (PLASTER, mul(CONCRETE, 1.2)) };
            let soot = (if hall { 0.3 } else { 0.12 } + 0.5 * gone + 0.15 * self.b.s()).clamp(0.0, 0.85);
            // The point at an end (0, 1) of the piece, outside or inside, at height y.
            let tall = p.solid[last][1].max(0.5);
            let at = |e: usize, inside: bool, y: f32| {
                let q = w.point(p.u[e], p.lean * (y / tall).max(0.0) - if inside { thick } else { 0.0 });
                [q[0], y, q[1]]
            };
            let out = [w.out[0], 0.0, w.out[1]];
            for (j, [lo, hi]) in p.solid.iter().copied().enumerate() {
                let edge = if j == last { [hi - p.slant.max(0.0), hi + p.slant.min(0.0)] } else { [hi, hi] };
                let edge = edge.map(|y| y.max(lo + 0.05));
                let (paint, back) = (mul(outer, shade), mul(inner, shade));
                self.b.face(
                    &[at(0, false, lo), at(1, false, lo), at(1, false, edge[1]), at(0, false, edge[0])],
                    out,
                    paint,
                    soot,
                    &levels,
                );
                self.b.face(
                    &[at(0, true, lo), at(1, true, lo), at(1, true, edge[1]), at(0, true, edge[0])],
                    mul(out, -1.0),
                    back,
                    (soot + 0.2).min(0.85),
                    &levels,
                );
                // The broken face is raw concrete.
                let raw = mul(if hall { SHEET } else { CONCRETE }, 1.3);
                self.b.face(
                    &[at(0, false, edge[0]), at(1, false, edge[1]), at(1, true, edge[1]), at(0, true, edge[0])],
                    [0.0, 1.0, 0.0],
                    raw,
                    0.15 + 0.4 * gone,
                    &levels,
                );
                if lo > 0.0 {
                    self.b.face(
                        &[at(0, false, lo), at(1, false, lo), at(1, true, lo), at(0, true, lo)],
                        [0.0, -1.0, 0.0],
                        raw,
                        0.8,
                        &levels,
                    );
                }
                for (e, y) in edge.iter().enumerate() {
                    let next = if e == 0 { k.checked_sub(1) } else { Some(k + 1) }.and_then(|i| pieces.get(i));
                    let next = next.filter(|q| q.lean == p.lean && (q.u[1 - e] - p.u[e]).abs() < 0.05);
                    let beside: Vec<[f32; 2]> =
                        next.map_or(vec![], |q| q.solid.iter().map(|s| [s[0], s[1] - q.slant.abs()]).collect());
                    let side = if e == 0 { -1.0 } else { 1.0 };
                    for [a, b] in bare([lo, *y], &beside) {
                        let q = [at(e, false, a), at(e, true, a), at(e, true, b), at(e, false, b)];
                        self.b.face(&q, [w.dir[0] * side, 0.0, w.dir[1] * side], raw, 0.1 + 0.4 * gone, &levels);
                    }
                }
            }
            if level == 0 && !hall && p.slant != 0.0 && self.b.r() < 0.3 {
                let q = w.point(0.5 * (p.u[0] + p.u[1]), -0.5 * thick);
                self.b.rods([q[0], p.solid[last][1] - 0.3, q[1]], [0.0, 1.0, 0.0], 0.25, 2);
            }
        }
    }

    /// A floor (or the roof, `None`) where the building still stands round it: a lattice of plates, its broken edge
    /// uneven and sagging.
    fn floor(&mut self, storey: Option<f32>, cell: f32, level: usize) {
        let size = sub(self.plan.hi, self.plan.lo);
        let n = [0, 2].map(|a| (size[a] / cell).ceil() as i32);
        let from = self.plan.from;
        let seed = self.b.seed;
        let jog = if self.plan.hall { 0.18 } else { 0.32 } * cell;
        let corner = |i: i32, j: i32| -> P2 {
            let p = [from[0] + i as f32 * cell, from[1] + j as f32 * cell];
            if self.plan.roof(p).is_some() {
                return [
                    p[0] + jog * (2.0 * hash(i, j, 5, seed) - 1.0),
                    p[1] + jog * (2.0 * hash(i, j, 6, seed) - 1.0),
                ];
            }
            // One outside goes to the wall's inner face.
            let near = self
                .plan
                .walls
                .iter()
                .map(|w| (w.nearest(p), w.out))
                .min_by(|a, b| apart(a.0, p).total_cmp(&apart(b.0, p)));
            near.map_or(p, |(q, out)| [q[0] - 0.2 * out[0], q[1] - 0.2 * out[1]])
        };
        let ragged = if self.plan.hall { 0.4 } else { 0.16 };
        // How far a place is from holding: under 0 it hangs.
        let y = storey.unwrap_or(self.plan.high);
        let hold = |p: P2| match storey {
            Some(y) => self.hits.stands(p) - (0.25 + 0.6 * y / self.plan.high),
            None => self.hits.stands(p) - if self.plan.hall { 0.92 } else { 0.8 },
        };
        let there = |i: i32, j: i32| {
            let p = [from[0] + (i as f32 + 0.5) * cell, from[1] + (j as f32 + 0.5) * cell];
            i >= 0
                && j >= 0
                && i < n[0]
                && j < n[1]
                && self.plan.roof(p).is_some()
                && hold(p) + ragged * (hash(i, j, 7, seed) - 0.5) > 0.0
        };
        let thick = if self.plan.hall { 0.12 } else { FLOOR };
        let high = |p: P2| {
            let base = if storey.is_some() { y } else { self.plan.eaves(p).unwrap_or(y) - 0.05 };
            base - 0.15 + 0.25 * noise([p[0] * 0.3, 2.5, p[1] * 0.3], seed ^ 5)
                - 1.1 * (1.0 - smooth(0.0, 0.16, hold(p)))
        };
        let mut faces = Vec::new();
        for j in 0..n[1] {
            for i in 0..n[0] {
                if !there(i, j) {
                    continue;
                }
                let q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)].map(|(i, j)| corner(i, j));
                let top = q.map(|p| [p[0], high(p), p[1]]);
                let under = top.map(|p| [p[0], p[1] - thick, p[2]]);
                let soot = (0.45 + 0.35 * noise([q[0][0] * 0.12, y, q[0][1] * 0.12], seed ^ 31)).clamp(0.1, 0.85);
                faces.push((top, [0.0, 1.0, 0.0], soot));
                faces.push((under, [0.0, -1.0, 0.0], 0.75));
                for (k, (a, b)) in [(0, -1), (1, 0), (0, 1), (-1, 0)].into_iter().enumerate() {
                    if !there(i + a, j + b) {
                        let l = (k + 1) % 4;
                        faces.push(([top[k], top[l], under[l], under[k]], [a as f32, 0.0, b as f32], 0.15));
                    }
                }
            }
        }
        for (p, out, soot) in faces {
            if !self.b.room(level, if level == 0 { 0.55 } else { 0.8 }) {
                return;
            }
            self.b.face(&p, out, if self.plan.hall { SHEET } else { CONCRETE }, soot, &[level]);
            if level == 0 && out[1] == 0.0 && !self.plan.hall && self.b.r() < 0.5 {
                self.b.rods(mul(add(p[0], p[1]), 0.5), [out[0], -0.3, out[2]], 0.5, 2);
            }
        }
    }

    /// The columns inside a concrete building, broken off with the floors they bore.
    fn columns(&mut self) {
        let size = sub(self.plan.hi, self.plan.lo);
        let pitch = (size[0] * size[2] / 80.0).sqrt().max(6.0);
        for j in 1..(size[2] / pitch) as i32 + 1 {
            for i in 1..(size[0] / pitch) as i32 + 1 {
                let p = [self.plan.from[0] + (i as f32 - 0.5) * pitch, self.plan.from[1] + (j as f32 - 0.5) * pitch];
                if self.plan.roof(p).is_none() {
                    continue;
                }
                let roof = self.plan.high;
                // Up to the highest floor it still bears, else a stump.
                let floors = ((self.hits.stands(p) - 0.25) / 0.6 * roof / self.storey).floor().max(0.0);
                let stump = 0.8 + 2.4 * self.b.r();
                let top = (floors * self.storey + stump).min(roof - 0.5);
                let sway = if floors < 1.0 { 0.35 } else { 0.03 };
                let tip = [p[0] + sway * stump * self.b.s(), top, p[1] + sway * stump * self.b.s()];
                self.b.bar(&[[p[0], -0.5, p[1]], tip], 0.55, 0.55, CONCRETE, 0.4, &[0, 1]);
                if top < roof - 1.5 {
                    self.b.rods(tip, [0.0, 1.0, 0.0], 0.2, 3);
                }
            }
        }
    }

    /// A hall's steel: posts along the walls, the rafters bent down from them into the rubble.
    fn steel(&mut self, w: &Line, pitch: f32) {
        let mut u = 0.5 * pitch;
        while u < w.len() {
            if let Some([_, hi]) = w.row(u) {
                let foot = w.point(u, -0.45);
                let stands = self.hits.stands(foot);
                let share = (0.35 + 0.8 * stands + 0.15 * self.b.s()).clamp(0.2, 1.0);
                let sway = (1.0 - stands) * 0.35 * hi;
                let top = [foot[0] + self.b.s() * sway, hi * share - 0.3, foot[1] + self.b.s() * sway];
                let mid = [
                    0.5 * (foot[0] + top[0]) - 0.2 * (top[0] - foot[0]),
                    0.5 * top[1],
                    0.5 * (foot[1] + top[2]) - 0.2 * (top[2] - foot[1]),
                ];
                self.b.bar(&[[foot[0], -0.5, foot[1]], mid, top], 0.24, 0.36, STEEL, 0.35, &[0, 1]);
                // The rafter: up along the roof where it holds, else down into the rubble.
                let span = 6.0 + 7.0 * self.b.r();
                let mut path = vec![top];
                let turn = 0.5 * self.b.s() * (1.0 - stands);
                for k in 1..=4 {
                    let f = k as f32 / 4.0;
                    let p = w.point(u + span * f * turn, -0.45 - span * f);
                    let Some(roof) = self.plan.roof(p) else { break };
                    let held = self.hits.stands(p);
                    let down = self.on_heap(p)[1] + 0.15;
                    let droop = top[1] + (down - top[1]) * smooth(0.0, 0.9, f);
                    path.push([
                        p[0] + 0.3 * self.b.s(),
                        if held > 0.93 { roof - 0.4 } else { droop },
                        p[1] + 0.3 * self.b.s(),
                    ]);
                }
                if path.len() > 2 {
                    self.b.bar(&path, 0.2, 0.34, STEEL, 0.35, &[0, 1]);
                }
            }
            u += pitch;
        }
    }

    /// The heap, one grid for each distance.
    fn rubble(&mut self) {
        let size = sub(self.plan.hi, self.plan.lo);
        for (level, n) in [34u32, 22, 12].into_iter().enumerate() {
            let at = self.b.w.v.len() as u32;
            let step = [0, 2].map(|a| (size[a] + 18.0) / n as f32);
            let from = [0, 1].map(|a| self.plan.from[a] - 9.0);
            let place = |i: u32, j: u32| {
                let jog =
                    |k: i32| if level == 0 { 0.35 * (hash(i as i32, j as i32, k, self.b.seed) - 0.5) } else { 0.0 };
                [from[0] + (i as f32 + jog(1)) * step[0], from[1] + (j as f32 + jog(2)) * step[1]]
            };
            let mut v = Vec::with_capacity(((n + 1) * (n + 1)) as usize);
            for j in 0..=n {
                for i in 0..=n {
                    let p = place(i, j);
                    v.push([p[0], self.heap(p), p[1]]);
                }
            }
            for j in 0..=n {
                for i in 0..=n {
                    let k = |i: u32, j: u32| v[(j.min(n) * (n + 1) + i.min(n)) as usize];
                    let p = k(i, j);
                    let f =
                        cross(sub(k(i, j + 1), k(i, j.saturating_sub(1))), sub(k(i + 1, j), k(i.saturating_sub(1), j)));
                    self.b.w.v.push(p);
                    self.b.w.n.push(mul(f, 1.0 / len(f).max(1e-6)));
                    let shade = 0.8 + 0.35 * noise([p[0] * 0.8, 0.0, p[2] * 0.8], self.b.seed ^ 12);
                    let gone = 1.0 - self.hits.stands([p[0], p[2]]);
                    let c = mul(CONCRETE, shade);
                    let burnt = 0.3 + 0.4 * gone + 0.4 * noise([p[0] * 0.035, 3.5, p[2] * 0.035], self.b.seed ^ 14);
                    self.b.w.colour.push([c[0], c[1], c[2], burnt.clamp(0.0, 1.0)]);
                }
            }
            for j in 0..n {
                for i in 0..n {
                    let a = at + j * (n + 1) + i;
                    let q = [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1];
                    if q.iter().any(|k| self.b.w.v[*k as usize][1] > 0.0) {
                        self.b.w.lods[level].extend(q);
                    }
                }
            }
        }
    }

    /// The fallen floors and roof on the heap, some leaning on the walls.
    fn slabs(&mut self) {
        let hall = self.plan.hall;
        let size = sub(self.plan.hi, self.plan.lo);
        let n = (size[0] * size[2] / 45.0).clamp(10.0, 130.0) as usize;
        let big = (size[0].max(size[2]) / 80.0).clamp(0.6, 1.5);
        for k in 0..n {
            if !self.b.room(0, 0.75) {
                return;
            }
            let Some(p) = self.inside() else { return };
            let thick = if hall && k % 3 == 0 { 0.09 } else { FLOOR };
            let r = [big * (1.2 + 2.3 * self.b.r()), thick, big * (1.0 + 1.5 * self.b.r())];
            let near =
                self.plan.walls.iter().map(|w| w.nearest(p)).min_by(|a, b| apart(*a, p).total_cmp(&apart(*b, p)));
            let steep = near.filter(|q| apart(*q, p) < 6.0).is_some() || self.b.r() < 0.25;
            let tilt = if steep { 0.75 } else { 0.35 };
            let tilt = [self.b.r() * 6.3, tilt * self.b.s(), tilt * self.b.s()];
            let lift = 0.6 * (tilt[1].abs() * r[2] + tilt[2].abs() * r[0]);
            let at = add(self.on_heap(p), [0.0, 0.1 + lift, 0.0]);
            let levels: &[usize] = if k % 2 == 0 { &[0, 1] } else { &[0] };
            let soot = 0.2 + 0.6 * self.b.r();
            if hall && k % 3 == 1 {
                // A girder, bent, across the rubble.
                let (a, l) = (self.b.r() * 6.3, 2.5 + 3.5 * self.b.r());
                let path: Vec<P3> = (0..5)
                    .map(|i| {
                        let u = (i as f32 - 2.0) * 0.5 * l;
                        let side = 0.5 * self.b.s();
                        let q = [p[0] + a.cos() * u - a.sin() * side, p[1] + a.sin() * u + a.cos() * side];
                        add(self.on_heap(q), [0.0, 0.2 + 0.9 * self.b.r(), 0.0])
                    })
                    .collect();
                self.b.bar(&path, 0.22 * big, 0.36 * big, STEEL, 0.35, levels);
            } else if hall && k % 3 == 0 {
                self.b.slab(at, r, tilt, SHEET, soot + 0.2, levels);
            } else {
                self.b.slab(at, r, tilt, CONCRETE, soot, levels);
            }
        }
    }

    /// Broken concrete, beams and blocks, the largest first, on the heap and thrown out past the walls.
    fn chunks(&mut self) {
        let plan = self.plan;
        let size = sub(self.plan.hi, self.plan.lo);
        let big = (size[0].max(size[2]) / 80.0).clamp(0.7, 1.6);
        for k in 0..1100 {
            if !self.b.room(0, 0.985) {
                return;
            }
            let near = self.b.r() < 0.5;
            let p = if near && !self.plan.walls.is_empty() {
                // Along a wall, either side of it.
                let i = (self.b.r() * self.plan.walls.len() as f32) as usize;
                let u = self.b.r();
                let d = self.b.s();
                let w = &plan.walls[i.min(plan.walls.len() - 1)];
                let gone = 1.0 - self.hits.stands(w.point(u * w.len(), 0.0));
                w.point(u * w.len(), d * d * d * (2.0 + 9.0 * gone) + 0.8 * d.signum())
            } else {
                let Some(p) = self.inside() else { continue };
                p
            };
            let s = big * (0.2 + 0.75 * (1.0 - k as f32 / 1100.0).powi(3) * self.b.r() + 0.25 * self.b.r());
            let mut h = [s * (0.7 + 0.6 * self.b.r()), s * (0.4 + 0.4 * self.b.r()), s * (0.6 + 0.6 * self.b.r())];
            if self.b.r() < 0.1 {
                h = [0.2, 0.2, 1.2 + 1.8 * self.b.r()]; // a beam
            }
            let at = add(self.on_heap(p), [0.0, 0.35 * h[1], 0.0]);
            let colour = if self.b.r() < 0.35 { if self.plan.hall { SHEET } else { PLASTER } } else { CONCRETE };
            let shade = 0.75 + 0.5 * self.b.r();
            let soot = 0.75 * self.b.r();
            self.b.chunk(at, h, 0.5, mul(colour, shade), soot, if k < 90 { &[0, 1] } else { &[0] });
        }
    }
}

/// The ruin of a building's model.
pub fn ruin(surfaces: &[&Surface], seed: u64) -> Wreck {
    let mut tris: Vec<[P3; 3]> = Vec::new();
    for s in surfaces {
        for t in s.lods.first().map_or(&[][..], |l| l.as_chunks::<3>().0) {
            if t.iter().all(|i| (*i as usize) < s.v.len()) {
                let mut p = t.map(|i| s.v[i as usize]);
                // By the model's own normals, whichever way it is wound.
                let n = t.iter().fold([0.0; 3], |a, i| add(a, s.n.get(*i as usize).copied().unwrap_or([0.0; 3])));
                if dot(cross(sub(p[1], p[0]), sub(p[2], p[0])), n) > 0.0 {
                    p.swap(1, 2);
                }
                tris.push(p);
            }
        }
    }
    if tris.is_empty() {
        return Wreck::default();
    }
    let plan = Plan::new(&tris);
    let storeys = if plan.hall { 1.0 } else { (plan.high / 4.0).round().max(1.0) };
    let b = Build { w: Wreck { lods: vec![vec![]; RUIN_TRIS.len()], ..Default::default() }, seed, n: 0 };
    let mut r = Ruin { hits: Hits::new(&plan, seed), storey: plan.high / storeys, plan: &plan, b };
    let long: f32 = plan.walls.iter().map(Line::len).sum();
    r.rubble();
    for (level, (least, pieces)) in [(1.3f32, 330.0), (3.0, 110.0), (6.0, 36.0)].into_iter().enumerate() {
        for w in &plan.walls {
            r.wall(w, least.max(long / pieces), level);
        }
    }
    let area = plan.roof.iter().flatten().count() as f32 * plan.cell * plan.cell;
    for (level, cells) in
        (if plan.hall { [480.0f32, 120.0, 30.0] } else { [260.0, 90.0, 30.0] }).into_iter().enumerate()
    {
        let cell = (area / cells).sqrt().max(2.0);
        for k in 1..storeys as i32 {
            r.floor(Some(k as f32 * r.storey), cell, level);
        }
        r.floor(None, cell, level);
    }
    if plan.hall {
        for w in &plan.walls {
            r.steel(w, (long / 110.0).max(6.0));
        }
    } else {
        r.columns();
    }
    r.slabs();
    r.chunks();
    // The fires: in the rubble, where it fell.
    for _ in 0..6 {
        if let Some(p) = r.inside() {
            let p = add(r.on_heap(p), [0.0, 0.3, 0.0]);
            r.b.w.fires.push(p);
        }
    }
    let size = sub(plan.hi, plan.lo);
    r.b.w.radius = 0.5 * size[0].max(size[2]);
    r.b.w
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::wreck::{Kind, break_up, kind_of, tests::boxed};

    /// A block and a yard of ten halls: every ruin's sets within their caps and turned right.
    #[test]
    fn any_building_falls_to_a_ruin() {
        let block = vec![boxed([-12.0, -3.0, -8.0], [12.0, 10.0, 8.0])];
        let halls: Vec<Surface> = (0..10)
            .map(|k| {
                let (x, z) = (-85.0 + 35.0 * (k % 5) as f32, -80.0 + 90.0 * (k / 5) as f32);
                boxed([x, 0.0, z], [x + 28.0, 8.0, z + 70.0])
            })
            .collect();
        for (m, high) in [(block, 10.0f32), (halls, 8.0)] {
            assert_eq!(kind_of(&m, false, false), Kind::Building);
            for seed in 0..10 {
                let w = break_up(&m, Kind::Building, seed);
                for (l, cap) in w.lods.iter().zip(RUIN_TRIS) {
                    assert!(!l.is_empty() && l.len() / 3 <= cap, "{} of {cap}", l.len() / 3);
                    let wrong = |t: &&[u32; 3]| {
                        let [a, b, c] = t.map(|i| w.v[i as usize]);
                        let n = t.iter().fold([0.0; 3], |a, i| add(a, w.n[*i as usize]));
                        dot(cross(sub(b, a), sub(c, a)), n) > 1e-3
                    };
                    // Clockwise from outside; a warped plate's odd triangle may fold.
                    let n = l.as_chunks::<3>().0.iter().filter(wrong).count();
                    assert!(n * 200 < l.len() / 3, "{n} of {} turned wrong", l.len() / 3);
                }
                let (lo, hi) = bounds(w.lods[0].iter().map(|i| &w.v[*i as usize]));
                let (l, h) = bounds(m.iter().flat_map(|s| &s.v));
                assert!(hi[1] > 0.4 * high && hi[1] < high + 2.5, "some of it stands: {hi:?}");
                assert!(
                    (0..3).step_by(2).all(|a| lo[a] > l[a] - 16.0 && hi[a] < h[a] + 16.0),
                    "it lies where it stood"
                );
                assert!(!w.fires.is_empty() && w.n.iter().flatten().all(|x| x.is_finite()));
            }
        }
    }

    #[test]
    fn a_plan_reads_the_walls_and_the_roof() {
        let b = boxed([-12.0, -3.0, -8.0], [12.0, 10.0, 8.0]);
        let tris: Vec<[P3; 3]> = b.lods[0].as_chunks::<3>().0.iter().map(|t| t.map(|i| b.v[i as usize])).collect();
        let p = Plan::new(&tris);
        assert_eq!((p.walls.len(), p.hall), (4, false));
        assert!(p.walls.iter().all(|w| w.rows.iter().all(|r| *r == Some([-3.0, 10.0]))), "whole walls");
        assert!(p.walls.iter().all(|w| p.roof(w.point(0.5 * w.len(), 2.0)).is_none()), "their outside is open");
        assert_eq!((p.roof([0.0, 0.0]), p.roof([20.0, 0.0])), (Some(10.0), None));
    }
}
