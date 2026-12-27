//! Many antialiased strokes as one triangle list. Godot makes three polygons (a GPU buffer each) of every antialiased
//! polyline or arc, about 27 µs a call on the main thread; the displays draw hundreds a frame. The vertices here are
//! the ones Godot 4.8's renderer_canvas_cull.cpp makes (canvas_item_add_line, _polyline, _ellipse; canvas_item.cpp
//! draw_arc), in its order and its 32-bit arithmetic, so the pixels are the same (tests/godot/_strokes_shot.gd compares).

use std::f32::consts::TAU;

pub type P = [f32; 2];
pub type Rgba = [f32; 4];

/// Godot's antialiasing border (px).
const FEATHER: f32 = 1.25;
/// Godot's CMP_EPSILON.
const EPS: f32 = 0.00001;
/// The decimals Godot's `Geometry2D` clips at (Clipper's precision).
const CLIP_SCALE: f64 = 1e5;

fn add(a: P, b: P) -> P {
    [a[0] + b[0], a[1] + b[1]]
}

fn sub(a: P, b: P) -> P {
    [a[0] - b[0], a[1] - b[1]]
}

fn mul(a: P, k: f32) -> P {
    [a[0] * k, a[1] * k]
}

fn neg(a: P) -> P {
    [-a[0], -a[1]]
}

fn orthogonal(a: P) -> P {
    [a[1], -a[0]]
}

fn length(a: P) -> f32 {
    (a[0] * a[0] + a[1] * a[1]).sqrt()
}

fn normalized(a: P) -> P {
    let l = length(a);
    if l == 0.0 { [0.0; 2] } else { [a[0] / l, a[1] / l] }
}

fn is_zero(a: P) -> bool {
    a[0].abs() < EPS && a[1].abs() < EPS
}

fn is_equal(a: P, b: P) -> bool {
    let eq = |a: f32, b: f32| a == b || (a - b).abs() < (EPS * a.abs()).max(EPS);
    eq(a[0], b[0]) && eq(a[1], b[1])
}

fn clear(c: Rgba) -> Rgba {
    [c[0], c[1], c[2], 0.0]
}

/// Godot's width less what the border adds (canvas_item_get_compensated_antialiasing_width).
fn compensated(w: f32) -> f32 {
    if w <= 0.0 {
        w
    } else if w <= FEATHER * 2.0 + EPS {
        w * 0.5
    } else if w <= FEATHER * 4.0 + EPS {
        let (from, to) = (w * 0.5, w - FEATHER * 0.5);
        from + (to - from) * ((w - FEATHER * 2.0) / (FEATHER * 4.0 - FEATHER * 2.0))
    } else {
        w - FEATHER * 0.5
    }
}

/// The offset of a polyline's edge at a joint (compute_polyline_edge_offset_clamped).
fn edge_offset(dir: P, prev: P) -> P {
    let bisector = normalized(sub(mul(prev, length(dir)), mul(dir, length(prev))));
    let angle = (bisector[0] * prev[1] - bisector[1] * prev[0]).atan2(bisector[0] * prev[0] + bisector[1] * prev[1]);
    let sin = angle.sin();
    if sin.abs() < EPS || is_equal(dir, prev) || is_zero(bisector) {
        return orthogonal(dir);
    }
    mul(bisector, (1.0 / sin).clamp(-3.0, 3.0))
}

/// The points of Godot's draw_arc.
pub fn arc_points(c: P, r: f32, from: f32, to: f32, n: usize) -> Vec<P> {
    let delta = (to - from).clamp(-TAU, TAU);
    (0..n)
        .map(|i| {
            let a = (i as f32 / (n as f32 - 1.0)) * delta + from;
            add(c, [r * a.cos(), r * a.sin()])
        })
        .collect()
}

/// A straight stroke: its ends, colour and width.
pub type Line = (P, P, Rgba, f32);

/// Strokes waiting to be drawn, in their order.
#[derive(Default)]
pub struct Strokes {
    pub points: Vec<P>,
    pub colors: Vec<Rgba>,
    pub indices: Vec<i32>,
    /// Lines before the first stroke that needs a polygon: alone they are cheaper as Godot's own lines (no buffer).
    pub lines: Vec<Line>,
}

impl Strokes {
    pub fn is_empty(&self) -> bool {
        self.lines.is_empty() && self.indices.is_empty()
    }

    pub fn clear(&mut self) {
        self.points.clear();
        self.colors.clear();
        self.indices.clear();
        self.lines.clear();
    }

    /// The lines waiting turned into triangles: what follows is one polygon with them.
    fn solidify(&mut self) {
        for (a, b, col, w) in std::mem::take(&mut self.lines) {
            self.line_quads(a, b, col, w);
        }
    }

    /// Draw_line, antialiased.
    pub fn line(&mut self, a: P, b: P, col: Rgba, w: f32) {
        if self.indices.is_empty() { self.lines.push((a, b, col, w)) } else { self.line_quads(a, b, col, w) }
    }

    fn quad(&mut self, p: [P; 4], c: [Rgba; 4]) {
        let k = self.points.len() as i32;
        self.points.extend(p);
        self.colors.extend(c);
        self.indices.extend([k, k + 1, k + 2, k, k + 2, k + 3]);
    }

    fn line_quads(&mut self, a: P, b: P, col: Rgba, w: f32) {
        let diff = sub(a, b);
        let dir = normalized(orthogonal(diff));
        let w = compensated(w);
        let t = mul(mul(dir, w), 0.5);
        let (al, ar, bl, br) = (add(a, t), sub(a, t), add(b, t), sub(b, t));
        self.quad([al, ar, br, bl], [col; 4]);
        let size = if w < 1.0 { FEATHER * w } else { FEATHER };
        let (e, f) = (mul(dir, size), mul(normalized(diff), size));
        let o = clear(col);
        let side = [col, o, o, col];
        let corner = [col, o, o, o];
        self.quad([al, add(al, e), add(bl, e), bl], side);
        self.quad([ar, sub(ar, e), sub(br, e), br], side);
        self.quad([al, add(al, f), add(ar, f), ar], side);
        self.quad([bl, sub(bl, f), sub(br, f), br], side);
        self.quad([al, add(al, f), add(add(al, e), f), add(al, e)], corner);
        self.quad([ar, add(ar, f), add(sub(ar, e), f), sub(ar, e)], corner);
        self.quad([bl, sub(bl, f), sub(add(bl, e), f), add(bl, e)], corner);
        self.quad([br, sub(br, f), sub(sub(br, e), f), sub(br, e)], corner);
    }

    /// A triangle strip's vertices as triangles.
    fn strip(&mut self, v: &[(P, Rgba)]) {
        let k = self.points.len() as i32;
        self.points.extend(v.iter().map(|x| x.0));
        self.colors.extend(v.iter().map(|x| x.1));
        for i in 0..v.len().saturating_sub(2) as i32 {
            let odd = i & 1;
            self.indices.extend([k + i + odd, k + i + 1 - odd, k + i + 2]);
        }
    }

    /// Draw_polyline, antialiased; nothing under two points (Godot reports an error).
    pub fn poly(&mut self, pts: &[P], col: Rgba, w: f32) {
        let n = pts.len();
        if n < 2 {
            return;
        }
        self.solidify();
        let w = compensated(w);
        let size = if w < 1.0 { FEATHER * w } else { FEATHER };
        let closed = is_equal(pts[0], pts[n - 1]);
        let dir = |i: usize| normalized(sub(pts[i], pts[i - 1]));
        // The first and last legs with a length (the last tried where none has).
        let first = (1..n).map(dir).find(|d| !is_zero(*d)).unwrap_or(dir(n - 1));
        let last = (1..n).rev().map(dir).find(|d| !is_zero(*d)).unwrap_or(dir(1));
        let o = clear(col);
        let mut mid = Vec::with_capacity(n * 2 + 4);
        let mut left = Vec::with_capacity(n * 2 + 5);
        let mut right = Vec::with_capacity(n * 2 + 5);
        let mut prev = [0.0; 2];
        for (i, &p) in pts.iter().enumerate() {
            let (at_first, at_last) = (i == 0, i == n - 1);
            let mut d = if at_last { prev } else { dir(i + 1) };
            if is_zero(d) {
                d = prev;
            }
            if closed && at_first {
                prev = last;
            } else if closed && at_last {
                prev = first;
            }
            let base = if at_first && !closed {
                orthogonal(first)
            } else if at_last && !closed {
                orthogonal(last)
            } else {
                edge_offset(d, prev)
            };
            let (e, b) = (mul(base, w * 0.5), mul(base, size));
            let (l, r) = (add(p, e), sub(p, e));
            if at_first && !closed {
                let s = mul(neg(d), size);
                mid.extend([(add(l, s), o), (add(r, s), o)]);
                left.extend([(add(l, s), o), (add(add(l, s), b), o)]);
                right.extend([(add(r, s), o), (sub(add(r, s), b), o)]);
            }
            mid.extend([(l, col), (r, col)]);
            left.extend([(l, col), (add(l, b), o)]);
            right.extend([(r, col), (sub(r, b), o)]);
            if at_last && !closed {
                let s = mul(prev, size);
                mid.extend([(add(l, s), o), (add(r, s), o)]);
                left.extend([(l, col), (add(add(l, s), b), o), (add(l, s), o)]);
                right.extend([(r, col), (sub(add(r, s), b), o), (add(r, s), o)]);
            }
            prev = d;
        }
        self.strip(&mid);
        self.strip(&left);
        self.strip(&right);
    }

    /// Draw_circle, filled and antialiased.
    pub fn dot(&mut self, c: P, r: f32, col: Rgba) {
        const N: usize = 64;
        self.solidify();
        let r = (r - FEATHER * 0.25).max(0.0);
        let size = if r * 2.0 < 1.0 { FEATHER * (r * 2.0 * 0.5) } else { FEATHER };
        let at = |i: usize, r: f32| {
            let a = i as f32 * (TAU / N as f32);
            add([a.cos() * r, a.sin() * r], c)
        };
        let k = self.points.len() as i32;
        self.points.extend((0..=N).map(|i| at(i, r)).chain([c]));
        self.colors.extend([col; N + 2]);
        let hub = k + N as i32 + 1;
        self.indices.extend((0..N as i32).flat_map(|i| [hub, k + i, k + i + 1]));
        let rim: Vec<_> = (0..=N).flat_map(|i| [(at(i, r), col), (at(i, r + size), clear(col))]).collect();
        self.strip(&rim);
    }

    /// The runs of polyline `pts` inside `win`, each a poly.
    pub fn clipped(&mut self, pts: &[P], win: &[f32; 4], col: Rgba, w: f32) {
        for run in clip(pts, win) {
            self.poly(&run, col, w);
        }
    }
}

/// The runs of polyline `pts` inside the window (x, y, width, height), their points on Clipper's 1e-5 grid, as Godot's
/// `Geometry2D.intersect_polyline_with_polygon` gives for a rectangle.
pub fn clip(pts: &[P], win: &[f32; 4]) -> Vec<Vec<P>> {
    let snap = |v: f64| (v * CLIP_SCALE).round_ties_even();
    let lo = [snap(win[0] as f64), snap(win[1] as f64)];
    let hi = [snap((win[0] + win[2]) as f64), snap((win[1] + win[3]) as f64)];
    let out = |p: [f64; 2]| [(p[0] / CLIP_SCALE) as f32, (p[1] / CLIP_SCALE) as f32];
    let mut runs: Vec<Vec<P>> = Vec::new();
    let mut run: Vec<P> = Vec::new();
    let mut end = |run: &mut Vec<P>| {
        let r = std::mem::take(run);
        if r.len() > 1 {
            runs.push(r);
        }
    };
    let mut grid = pts.iter().map(|p| [snap(p[0] as f64), snap(p[1] as f64)]);
    let Some(mut a) = grid.next() else { return Vec::new() };
    for b in grid {
        if a == b {
            continue;
        }
        // Liang-Barsky: the share of a to b inside.
        let (mut t0, mut t1) = (0.0_f64, 1.0_f64);
        let mut inside = true;
        for k in 0..2 {
            let d = b[k] - a[k];
            if d == 0.0 {
                // Along an edge counts as outside, as a cut there would have no width inside.
                inside &= a[k] > lo[k] && a[k] < hi[k];
                continue;
            }
            let (u, v) = ((lo[k] - a[k]) / d, (hi[k] - a[k]) / d);
            t0 = t0.max(u.min(v));
            t1 = t1.min(u.max(v));
        }
        if inside && t0 < t1 {
            let at = |t: f64| [(a[0] + (b[0] - a[0]) * t).round(), (a[1] + (b[1] - a[1]) * t).round()];
            if t0 > 0.0 {
                end(&mut run);
            }
            if run.is_empty() {
                run.push(out(if t0 > 0.0 { at(t0) } else { a }));
            }
            run.push(out(if t1 < 1.0 { at(t1) } else { b }));
            if t1 < 1.0 {
                end(&mut run);
            }
        } else {
            end(&mut run);
        }
        a = b;
    }
    end(&mut run);
    runs
}

#[cfg(test)]
mod tests {
    use super::*;

    const RED: Rgba = [1.0, 0.0, 0.0, 1.0];

    /// The area each vertex set covers, its opaque triangles only.
    fn solid_area(s: &Strokes) -> f32 {
        s.indices
            .chunks(3)
            .filter(|t| t.iter().all(|&i| s.colors[i as usize][3] == 1.0))
            .map(|t| {
                let [a, b, c] = [0, 1, 2].map(|i| s.points[t[i] as usize]);
                ((b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])).abs() / 2.0
            })
            .sum()
    }

    #[test]
    fn lines_alone_stay_lines() {
        let mut s = Strokes::default();
        s.line([0.0, 0.0], [10.0, 0.0], RED, 1.0);
        assert_eq!((s.lines.len(), s.indices.len()), (1, 0));
        s.poly(&[[0.0, 5.0], [10.0, 5.0]], RED, 1.0);
        s.line([0.0, 9.0], [10.0, 9.0], RED, 1.0);
        assert!(s.lines.is_empty());
        // Two lines of nine quads and an open two-point strip of 6 + 7 + 7 triangles' vertices less two each.
        assert_eq!(s.indices.len(), 3 * (2 * 18 + 6 + 7 + 7));
        // 1 px wide drawn 0.5 wide plus its border: three strokes of 10 by 0.5.
        assert!((solid_area(&s) - 15.0).abs() < 1e-4, "{}", solid_area(&s));
        s.clear();
        assert!(s.is_empty());
    }

    #[test]
    fn dot_is_a_disc() {
        let mut s = Strokes::default();
        s.dot([50.0, 50.0], 20.3125, RED);
        assert!((solid_area(&s) - 1254.6).abs() < 1.0, "{}", solid_area(&s));
    }

    #[test]
    fn clip_runs() {
        let win = [0.0, 0.0, 10.0, 10.0];
        // In, out through the right side, back in and out through the top.
        let z = [[5.0, 5.0], [15.0, 5.0], [15.0, 8.0], [5.0, 8.0], [5.0, -2.0]];
        assert_eq!(clip(&z, &win), [vec![[5.0, 5.0], [10.0, 5.0]], vec![[10.0, 8.0], [5.0, 8.0], [5.0, 0.0]]]);
        // Through a corner's outside, and a ring inside kept whole.
        assert!(clip(&[[-5.0, 4.0], [4.0, -5.0]], &win).is_empty());
        let ring = [[1.0, 1.0], [9.0, 1.0], [5.0, 9.0], [1.0, 1.0]];
        assert_eq!(clip(&ring, &win), [ring.to_vec()]);
        // Across the whole window.
        assert_eq!(clip(&[[-5.0, 5.0], [20.0, 5.0]], &win), [vec![[0.0, 5.0], [10.0, 5.0]]]);
        assert!(clip(&[], &win).is_empty());
    }
}
