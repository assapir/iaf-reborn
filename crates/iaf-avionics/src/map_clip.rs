//! The moving map (the 1998 TSD, the F-16's HSD, the F-35I's TSD): the map's polygons, moved to the display, cut to
//! its window and triangulated in one call a frame. Clipping by `i_overlay`, triangulation by `earcut` (the georust
//! port of mapbox/earcut).
//!
//! The cut matches Godot's `Geometry2D.intersect_polygons` that the displays used before: even-odd fill, and every
//! contour of the result filled on its own (Godot returned the pieces flat, holes included, and each was filled).
//! The F-35I's outlines are only moved and culled here (`rings`): Godot's own line clip cuts them, because
//! `i_overlay` joins and splits the runs elsewhere, and an antialiased line drawn as other runs lands on other pixels
//! (up to 15 / 255 on 270 pixels of a TSD, measured 7 Dec 2026).

use earcut::Earcut;
use i_overlay::core::fill_rule::FillRule;
use i_overlay::core::overlay_rule::OverlayRule;
use i_overlay::float::single::SingleFloatOverlay;

/// A 2D affine map as Godot's `Transform2D` columns: x' = x·[0] + y·[2] + [4], y' = x·[1] + y·[3] + [5].
pub type Xform = [f32; 6];
/// A window: x, y, width, height.
pub type Win = [f32; 4];

struct Poly {
    pts: Vec<[f32; 2]>,
    /// min x, min y, max x, max y.
    bbox: [f32; 4],
    color: [f32; 4],
}

/// The map's polygons (world metres) and their colours.
#[derive(Default)]
pub struct MapClip {
    polys: Vec<Poly>,
}

/// Triangles to draw: `indices` into `points`, one colour per point.
#[derive(Default, Debug, PartialEq)]
pub struct Fill {
    pub points: Vec<[f32; 2]>,
    pub indices: Vec<u32>,
    pub colors: Vec<[f32; 4]>,
}

/// Godot's `Transform2D.xform`, in its order of operations.
fn apply(xf: &Xform, p: [f32; 2]) -> [f32; 2] {
    [xf[0] * p[0] + xf[2] * p[1] + xf[4], xf[1] * p[0] + xf[3] * p[1] + xf[5]]
}

fn corners(win: &Win) -> Vec<[f64; 2]> {
    let (x0, y0, x1, y1) = (win[0] as f64, win[1] as f64, (win[0] + win[2]) as f64, (win[1] + win[3]) as f64);
    vec![[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
}

impl MapClip {
    /// Adds a polygon (one ring, world metres) with its colour (RGBA, 0..1).
    pub fn push(&mut self, pts: Vec<[f32; 2]>, color: [f32; 4]) {
        if pts.is_empty() {
            return;
        }
        let mut bbox = [pts[0][0], pts[0][1], pts[0][0], pts[0][1]];
        for p in &pts {
            bbox = [bbox[0].min(p[0]), bbox[1].min(p[1]), bbox[2].max(p[0]), bbox[3].max(p[1])];
        }
        self.polys.push(Poly { pts, bbox, color });
    }

    pub fn is_empty(&self) -> bool {
        self.polys.is_empty()
    }

    /// The polygons whose moved bounding box overlaps the window (borders excluded, as Godot's `Rect2.intersects`),
    /// as display points.
    fn moved<'a>(&'a self, xf: &'a Xform, win: &'a Win) -> impl Iterator<Item = (&'a Poly, Vec<[f32; 2]>)> + 'a {
        self.polys.iter().filter_map(move |p| {
            let b = p.bbox;
            let c = [[b[0], b[1]], [b[2], b[1]], [b[0], b[3]], [b[2], b[3]]].map(|q| apply(xf, q));
            let lo = c.iter().fold([f32::MAX; 2], |m, q| [m[0].min(q[0]), m[1].min(q[1])]);
            let hi = c.iter().fold([f32::MIN; 2], |m, q| [m[0].max(q[0]), m[1].max(q[1])]);
            let off = lo[0] >= win[0] + win[2] || hi[0] <= win[0] || lo[1] >= win[1] + win[3] || hi[1] <= win[1];
            (!off).then(|| (p, p.pts.iter().map(|&q| apply(xf, q)).collect()))
        })
    }

    /// The map's fill inside `win`, moved by `xf`, each colour darkened by `dim` (Godot's `Color.darkened`).
    pub fn fill(&self, xf: &Xform, win: &Win, dim: f32) -> Fill {
        let clip = corners(win);
        let mut out = Fill::default();
        let mut ear = Earcut::new();
        let mut tris: Vec<u32> = Vec::new();
        for (p, pts) in self.moved(xf, win) {
            let pts: Vec<[f64; 2]> = pts.iter().map(|q| [q[0] as f64, q[1] as f64]).collect();
            let c = p.color;
            let col = [c[0] * (1.0 - dim), c[1] * (1.0 - dim), c[2] * (1.0 - dim), c[3]];
            for contour in pts.overlay(&clip, OverlayRule::Intersect, FillRule::EvenOdd).into_iter().flatten() {
                ear.earcut(contour.iter().copied(), &[], &mut tris);
                if tris.is_empty() {
                    continue;
                }
                let base = out.points.len() as u32;
                out.indices.extend(tris.iter().map(|i| base + i));
                out.points.extend(contour.iter().map(|q| [q[0] as f32, q[1] as f32]));
                out.colors.extend(std::iter::repeat_n(col, contour.len()));
            }
        }
        out
    }

    /// The rings (each closed) whose bounds overlap `win`, moved by `xf`, uncut.
    pub fn rings(&self, xf: &Xform, win: &Win) -> Vec<Vec<[f32; 2]>> {
        self.moved(xf, win)
            .map(|(_, mut pts)| {
                pts.push(pts[0]);
                pts
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const ID: Xform = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];
    const WIN: Win = [10.0, 10.0, 100.0, 100.0];

    fn area(f: &Fill) -> f32 {
        f.indices
            .chunks(3)
            .map(|t| {
                let [a, b, c] = [0, 1, 2].map(|i| f.points[t[i] as usize]);
                ((b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])).abs() / 2.0
            })
            .sum()
    }

    #[test]
    fn cut_to_window() {
        let mut m = MapClip::default();
        // Half inside the window: 50 x 100 of it is kept.
        m.push(vec![[60.0, 0.0], [200.0, 0.0], [200.0, 200.0], [60.0, 200.0]], [1.0, 0.5, 0.0, 1.0]);
        // Wholly outside: culled.
        m.push(vec![[300.0, 300.0], [310.0, 300.0], [310.0, 310.0]], [0.0, 0.0, 1.0, 1.0]);
        let f = m.fill(&ID, &WIN, 0.5);
        assert!((area(&f) - 5000.0).abs() < 0.01, "{}", area(&f));
        assert!(f.points.iter().all(|p| p[0] >= 60.0 && p[0] <= 110.0 && p[1] >= 10.0 && p[1] <= 110.0));
        assert!(f.colors.iter().all(|c| *c == [0.5, 0.25, 0.0, 1.0]));
        // Moved by xf: shifted 30 left, 50 x 100 more of it comes in.
        let f = m.fill(&[1.0, 0.0, 0.0, 1.0, -30.0, 0.0], &WIN, 0.0);
        assert!((area(&f) - 8000.0).abs() < 0.01, "{}", area(&f));
        // Its ring, closed; the one outside the window culled.
        assert_eq!(
            m.rings(&ID, &WIN),
            vec![vec![[60.0, 0.0], [200.0, 0.0], [200.0, 200.0], [60.0, 200.0], [60.0, 0.0]]]
        );
    }

    #[test]
    fn bowtie_even_odd() {
        // Two triangles of 50 x 25 each, crossing at (50, 50).
        let mut m = MapClip::default();
        m.push(vec![[0.0, 0.0], [100.0, 100.0], [100.0, 0.0], [0.0, 100.0]], [1.0; 4]);
        let f = m.fill(&ID, &[0.0, 0.0, 100.0, 100.0], 0.0);
        assert!((area(&f) - 5000.0).abs() < 0.01, "{}", area(&f));
    }
}
