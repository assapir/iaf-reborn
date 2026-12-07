//! The smoke ribbons' points (Detailed effects, docs/rendering.md §6; `shared/mission/missile_fx.gd` draws them): where
//! a missile's or rocket's trail lays its points as its head moves, and the vertex arrays the smoke shader reads. The
//! points are in the scene's frame (metres); the shader moves them by their age.

use crate::Vec3;

/// A new ribbon point every 1/30 s; a point within that moves with the head.
pub const SPACING: f64 = 1.0 / 30.0;
/// Modern IAF: a point every SPACING_M m of the way.
pub const SPACING_M: f64 = 10.0;
/// Points kept per trail; a full trail drops its oldest DROP.
pub const MAX_POINTS: usize = 1024;
const DROP: usize = 64;
/// The first point's direction before a second one gives it (Godot's forward, −Z).
const FORWARD: Vec3 = Vec3::new(0.0, 0.0, -1.0);

/// One ribbon: per point its position, birth (s on the smoke's clock), direction toward the head, puff tangent (as
/// long as the way back to the point before) and distance along the ribbon.
#[derive(Clone, Debug, Default)]
pub struct Trail {
    pub pts: Vec<Vec3>,
    pub born: Vec<f64>,
    pub tan: Vec<Vec3>,
    pub puff: Vec<Vec3>,
    pub along: Vec<f64>,
    /// The way laid so far (m).
    pub way: f64,
    /// The first point changed since the drawing last took the points (`taken`), None none.
    pub dirty: Option<usize>,
}

/// The vertex arrays of a ribbon: the strip (two vertices a point) and the puffs (six a point), each vertex's CUSTOM0
/// the tangent and the birth.
#[derive(Debug, Default)]
pub struct Arrays {
    pub verts: Vec<Vec3>,
    pub uvs: Vec<[f64; 2]>,
    pub custom: Vec<f32>,
    pub pverts: Vec<Vec3>,
    pub puvs: Vec<[f64; 2]>,
    pub puv2: Vec<[f64; 2]>,
    pub pcustom: Vec<f32>,
}

/// A puff's two triangles (UV2 corners).
const PUFF_CORNERS: [[f64; 2]; 6] = [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]];

fn lerp(a: Vec3, b: Vec3, f: f64) -> Vec3 {
    a + (b - a) * f
}

impl Trail {
    fn mark(&mut self, i: usize) {
        self.dirty = Some(self.dirty.map_or(i, |d| d.min(i)));
    }

    /// The first point changed since the last call, and none from now.
    pub fn taken(&mut self) -> Option<usize> {
        self.dirty.take()
    }

    /// The head is at `pos` at `now`: `modern` (Modern IAF) lays a point every SPACING_M of the way, else one every
    /// SPACING s.
    pub fn point(&mut self, pos: Vec3, now: f64, modern: bool) {
        let n = self.pts.len();
        if modern && n >= 2 {
            self.lay(pos, now);
        } else if n <= 1 || now - self.born[n - 1] >= SPACING * 0.99 {
            self.append(pos, now);
        } else {
            self.move_head(pos);
        }
    }

    /// Points laid every SPACING_M of the way since the last one laid, their births spread over the frame by the way,
    /// the newest following the head.
    fn lay(&mut self, pos: Vec3, now: f64) {
        let n = self.pts.len();
        let prev = self.pts[n - 2];
        let tp = self.born[n - 2];
        let d = prev.distance(pos);
        let mut k = 1.0;
        while d > SPACING_M * k {
            let f = SPACING_M * k / d;
            let born = tp + (now - tp) * f;
            if k == 1.0 {
                self.move_head(lerp(prev, pos, f));
                *self.born.last_mut().unwrap() = born;
            } else {
                self.append(lerp(prev, pos, f), born);
            }
            k += 1.0;
        }
        if k == 1.0 { self.move_head(pos) } else { self.append(pos, now) }
    }

    /// A new point at `pos`, its direction from the previous point, born at `born`.
    fn append(&mut self, pos: Vec3, born: f64) {
        if self.pts.len() >= MAX_POINTS {
            for p in [&mut self.pts, &mut self.tan, &mut self.puff] {
                p.drain(..DROP);
            }
            self.born.drain(..DROP);
            self.along.drain(..DROP);
            self.mark(0);
        }
        let n = self.pts.len();
        let (mut t, mut gap) = (FORWARD, 0.0);
        if n > 0 {
            let d = pos - self.pts[n - 1];
            gap = d.length();
            self.way += gap;
            t = if gap > 1e-4 { d * (1.0 / gap) } else { self.tan[n - 1] };
        }
        self.pts.push(pos);
        self.born.push(born);
        self.tan.push(t);
        self.puff.push(t * gap.max(0.001));
        self.along.push(self.way);
        self.mark(n);
        if n == 1 {
            // The first point takes the first segment's direction.
            self.tan[0] = t;
            self.puff[0] = t * 0.001;
            self.mark(0);
        }
    }

    /// The newest point follows the head until the next one is laid.
    fn move_head(&mut self, pos: Vec3) {
        let n = self.pts.len();
        let d = pos - self.pts[n - 2];
        let len = d.length();
        let t = if len > 1e-4 { d * (1.0 / len) } else { self.tan[n - 1] };
        self.way = self.along[n - 2] + len;
        self.pts[n - 1] = pos;
        self.along[n - 1] = self.way;
        self.tan[n - 1] = t;
        self.puff[n - 1] = t * len.max(0.001);
        self.mark(n - 1);
    }

    /// The vertex arrays for the smoke shader.
    pub fn arrays(&self) -> Arrays {
        let n = self.pts.len();
        let mut a = Arrays {
            verts: Vec::with_capacity(2 * n),
            uvs: Vec::with_capacity(2 * n),
            custom: Vec::with_capacity(8 * n),
            pverts: Vec::with_capacity(6 * n),
            puvs: Vec::with_capacity(6 * n),
            puv2: Vec::with_capacity(6 * n),
            pcustom: Vec::with_capacity(24 * n),
        };
        for i in 0..n {
            let (p, t, pt, b, s) = (self.pts[i], self.tan[i], self.puff[i], self.born[i] as f32, self.along[i]);
            for side in [-1.0, 1.0] {
                a.verts.push(p);
                a.uvs.push([side, s]);
                a.custom.extend([t.x as f32, t.y as f32, t.z as f32, b]);
            }
            for c in PUFF_CORNERS {
                a.pverts.push(p);
                a.puvs.push([0.0, s]);
                a.puv2.push(c);
                a.pcustom.extend([pt.x as f32, pt.y as f32, pt.z as f32, b]);
            }
        }
        a
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn v(x: f64) -> Vec3 {
        Vec3::new(x, 0.0, 0.0)
    }

    #[test]
    fn time_spaced_points_move_the_head_between() {
        let mut t = Trail::default();
        t.point(v(0.0), 0.0, false);
        t.point(v(1.0), 0.01, false);
        t.point(v(2.0), 0.02, false); // within SPACING: the head moves
        assert_eq!(t.pts.len(), 2);
        assert_eq!(t.pts[1], v(2.0));
        assert_eq!(t.along[1], 2.0);
        t.point(v(3.0), 0.05, false);
        assert_eq!(t.pts.len(), 3);
        assert_eq!(t.tan[0], v(1.0));
        assert_eq!(t.puff[0], v(0.001));
    }

    #[test]
    fn modern_lays_a_point_every_ten_metres() {
        let mut t = Trail::default();
        t.point(v(0.0), 0.0, true);
        t.point(v(5.0), 0.1, true);
        t.point(v(45.0), 0.2, true);
        // 0, then 10 (the head moved there), 20, 30, 40 and the head at 45.
        let xs: Vec<f64> = t.pts.iter().map(|p| p.x).collect();
        assert_eq!(xs, [0.0, 10.0, 20.0, 30.0, 40.0, 45.0]);
        assert!((t.born[1] - 0.2 * 10.0 / 45.0).abs() < 1e-9, "{}", t.born[1]);
        assert_eq!(t.born[5], 0.2);
        let a = t.arrays();
        assert_eq!((a.verts.len(), a.custom.len(), a.pverts.len(), a.pcustom.len()), (12, 48, 36, 144));
    }

    #[test]
    fn the_changed_points_are_tracked() {
        let mut t = Trail::default();
        t.point(v(0.0), 0.0, true);
        t.point(v(5.0), 0.1, true);
        assert_eq!(t.taken(), Some(0));
        assert_eq!(t.taken(), None);
        t.point(v(25.0), 0.2, true); // the head moved to 10, a point at 20, the head at 25
        assert_eq!(t.taken(), Some(1));
    }

    #[test]
    fn a_full_trail_drops_its_oldest() {
        let mut t = Trail::default();
        for i in 0..MAX_POINTS + 1 {
            t.point(v(i as f64), i as f64, false);
        }
        assert_eq!(t.pts.len(), MAX_POINTS + 1 - DROP);
        assert_eq!(t.pts[0], v(DROP as f64));
    }
}
