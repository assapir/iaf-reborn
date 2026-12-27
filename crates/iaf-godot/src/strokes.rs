//! `IafStrokes`: a display's antialiased lines, polylines, arcs and circles collected and drawn as one triangle array
//! (`iaf_avionics::strokes`, the pixels of Godot's own `draw_*`). A drawing adds its strokes, then calls `flush` with its
//! canvas item before anything else is drawn there and at its end, so the order on the canvas stays.

use crate::map_clip::{IafMapClip, win, xform};
use godot::classes::RenderingServer;
use godot::prelude::*;
use iaf_avionics::strokes::{P, Rgba, Strokes, arc_points};
use std::f64::consts::{FRAC_PI_2, TAU};

fn p(v: Vector2) -> P {
    [v.x, v.y]
}

fn v(p: P) -> Vector2 {
    Vector2::new(p[0], p[1])
}

fn rgba(c: Color) -> Rgba {
    [c.r, c.g, c.b, c.a]
}

fn color(c: Rgba) -> Color {
    Color::from_rgba(c[0], c[1], c[2], c[3])
}

fn points(a: &PackedVector2Array) -> Vec<P> {
    a.as_slice().iter().map(|q| p(*q)).collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafStrokes {
    s: Strokes,
}

#[godot_api]
impl IafStrokes {
    /// As `CanvasItem.draw_line(a, b, col, w, true)`.
    #[func]
    fn line(&mut self, a: Vector2, b: Vector2, col: Color, w: f32) {
        self.s.line(p(a), p(b), rgba(col), w);
    }

    /// As `draw_polyline(pts, col, w, true)`.
    #[func]
    fn poly(&mut self, pts: PackedVector2Array, col: Color, w: f32) {
        self.s.poly(&points(&pts), rgba(col), w);
    }

    /// As `draw_arc(c, r, from, to, n, col, w, true)`; `span` is (from, to).
    #[func]
    fn arc(&mut self, c: Vector2, r: f32, span: Vector2, n: u32, col: Color, w: f32) {
        self.s.poly(&arc_points(p(c), r, span.x, span.y, n as usize), rgba(col), w);
    }

    /// A circle of `n` dashes, each over 0.55 of its share.
    #[func]
    fn dashed_circle(&mut self, c: Vector2, r: f32, col: Color, w: f32, n: u32) {
        let step = TAU / f64::from(n);
        for i in 0..n {
            let a = TAU * f64::from(i) / f64::from(n);
            self.s.poly(&arc_points(p(c), r, a as f32, (a + step * 0.55) as f32, 4), rgba(col), w);
        }
    }

    /// The runs of `pts` inside `rect` (as `Geometry2D.intersect_polyline_with_polygon`), each a `poly`.
    #[func]
    fn clipped(&mut self, pts: PackedVector2Array, rect: Rect2, col: Color, w: f32) {
        self.s.clipped(&points(&pts), &win(rect), rgba(col), w);
    }

    /// The runs of a circle (72 legs) inside `rect`.
    #[func]
    fn circle_clipped(&mut self, c: Vector2, r: f32, rect: Rect2, col: Color, w: f32) {
        let pts: Vec<P> = (0..73)
            .map(|i| {
                let a = TAU * f64::from(i) / 72.0;
                p(c + Vector2::new(a.cos() as f32, a.sin() as f32) * r)
            })
            .collect();
        self.s.clipped(&pts, &win(rect), rgba(col), w);
    }

    /// The map's outlines inside `rect`, moved by `xf`.
    #[func]
    fn outline(&mut self, map: Gd<IafMapClip>, xf: Transform2D, rect: Rect2, col: Color, w: f32) {
        map.bind().map.outline(&xform(xf), &win(rect), rgba(col), w, &mut self.s);
    }

    /// The Real HUD's lines, circles, dots and arcs of a layer (`IafRealHud.frame_packed`: `kinds`, `n`) at `place`
    /// (x, y the centre, z the scale; canvas px) in `col`, `pen` (width, halo's reach) px wide; `halo` is drawn under them,
    /// its reach wider on each side, when its alpha is over 0. Returns the texts' numbers (x, y, alignment, size), in order.
    #[func]
    fn hud(
        &mut self,
        kinds: PackedByteArray,
        n: PackedFloat64Array,
        place: Vector3,
        col: Color,
        halo: Color,
        pen: Vector2,
    ) -> PackedFloat64Array {
        let n = n.as_slice();
        let (w, halo_side) = (f64::from(pen.x), f64::from(pen.y));
        let c = Vector2::new(place.x, place.y);
        let at = |x: f64, y: f64| p(c + Vector2::new(x as f32, y as f32) * place.z);
        let s = f64::from(place.z);
        let mut texts = Vec::new();
        for under in [true, false] {
            if under && halo.a <= 0.0 {
                continue;
            }
            let ink = rgba(if under { halo } else { col });
            let wide = |w: f64| (if under { w + 2.0 * halo_side } else { w }) as f32;
            let mut i = 0;
            for k in kinds.as_slice() {
                let v = &n[i..];
                match k {
                    0 => self.s.line(at(v[0], v[1]), at(v[2], v[3]), ink, wide(w)),
                    1 => {
                        let ring = arc_points(at(v[0], v[1]), (v[2] * s) as f32, 0.0, TAU as f32, 32);
                        self.s.poly(&ring, ink, wide(w));
                    }
                    2 if !under => self.s.dot(at(v[0], v[1]), (v[2] * s).max(w) as f32, ink),
                    3 => {
                        let a = v[3] - FRAC_PI_2;
                        let arc = arc_points(at(v[0], v[1]), (v[2] * s) as f32, a as f32, (a + v[4]) as f32, 24);
                        self.s.poly(&arc, ink, wide(w * 1.6));
                    }
                    4 if !under => texts.extend_from_slice(&v[..4]),
                    _ => {}
                }
                i += [4, 3, 3, 5, 4][usize::from(*k).min(4)];
            }
        }
        texts.into()
    }

    /// Draws what waits on canvas item `item`, in the order added, and forgets it.
    #[func]
    fn flush(&mut self, item: Rid) {
        if self.s.is_empty() {
            return;
        }
        let mut rs = RenderingServer::singleton();
        for &(a, b, col, w) in &self.s.lines {
            rs.canvas_item_add_line_ex(item, v(a), v(b), color(col)).width(w).antialiased(true).done();
        }
        if !self.s.indices.is_empty() {
            let points: PackedVector2Array = self.s.points.iter().map(|q| v(*q)).collect();
            let colors: PackedColorArray = self.s.colors.iter().map(|c| color(*c)).collect();
            let indices = PackedInt32Array::from(self.s.indices.as_slice());
            rs.canvas_item_add_triangle_array(item, &indices, &points, &colors);
        }
        self.s.clear();
    }
}
