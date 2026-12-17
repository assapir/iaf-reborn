//! A small software rasterizer for the pictures setup makes from a model it built (the Ra'am's Arming art, front
//! drawing and Hangar still, [`crate::raam`]): no GPU or window, the same picture on every machine. It fills a
//! G-buffer (coverage, depth, linear albedo and the surface's normal per pixel) through an orthographic or perspective
//! camera; each picture shades it its own way.

use std::collections::HashMap;

use image::RgbaImage;

use crate::f15::{Tri, V, add, cross, dot, norm, scale, sub};

/// A camera: its place, its forward, up and right (unit, right = forward × up's side the image's x grows on), and the
/// projection: `ortho` the world's metres a pixel, else the vertical field of view (radians).
pub struct Camera {
    pub at: V,
    pub forward: V,
    pub up: V,
    pub right: V,
    pub ortho: Option<f32>,
    pub fov: f32,
    /// The image's size in pixels.
    pub w: usize,
    pub h: usize,
    /// Where the camera's axis meets the image (pixels), the image's centre by default.
    pub centre: (f32, f32),
}

impl Camera {
    /// A camera at `at` looking along `forward` with `up` roughly up; `mirror` flips the image left for right.
    pub fn looking(at: V, forward: V, up: V, w: usize, h: usize, mirror: bool) -> Camera {
        let forward = norm(forward);
        let mut right = norm(cross(forward, up));
        if mirror {
            right = scale(right, -1.0);
        }
        let up = norm(cross(if mirror { scale(right, -1.0) } else { right }, forward));
        Camera { at, forward, up, right, ortho: None, fov: 0.5, w, h, centre: (w as f32 / 2.0, h as f32 / 2.0) }
    }

    /// A world point's pixel (x right, y down) and its depth along the forward axis.
    pub fn project(&self, p: V) -> (f32, f32, f32) {
        let d = sub(p, self.at);
        let (x, y, z) = (dot(d, self.right), dot(d, self.up), dot(d, self.forward));
        match self.ortho {
            Some(m) => (self.centre.0 + x / m, self.centre.1 - y / m, z),
            None => {
                let f = self.h as f32 / 2.0 / (self.fov / 2.0).tan();
                let z = z.max(1e-3);
                (self.centre.0 + x / z * f, self.centre.1 - y / z * f, z)
            }
        }
    }
}

/// One pixel of the G-buffer.
#[derive(Clone, Copy, Default)]
pub struct Px {
    pub covered: bool,
    pub depth: f32,
    /// Linear albedo and alpha.
    pub albedo: [f32; 4],
    /// The surface's unit normal (world), turned towards the camera.
    pub normal: V,
}

/// The textures a model's triangles name ([`crate::f15::Mat::texture`]), decoded.
pub type Textures<'a> = HashMap<&'a str, &'a RgbaImage>;

fn lin(c: u8) -> f32 {
    let v = c as f32 / 255.0;
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
}

/// sRGB 0-255 of a linear value.
pub fn srgb(v: f32) -> u8 {
    let v = v.clamp(0.0, 1.0);
    let s = if v <= 0.0031308 { v * 12.92 } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 };
    (s * 255.0).round() as u8
}

fn sample(img: &RgbaImage, uv: [f32; 2]) -> [f32; 4] {
    let (w, h) = img.dimensions();
    let x = ((uv[0].rem_euclid(1.0) * w as f32) as u32).min(w - 1);
    let y = ((uv[1].rem_euclid(1.0) * h as f32) as u32).min(h - 1);
    let p = img.get_pixel(x, y);
    [lin(p[0]), lin(p[1]), lin(p[2]), p[3] as f32 / 255.0]
}

/// The triangles `tris` drawn through `cam`; a blended (see-through) surface lies over what is behind it by its alpha
/// in `albedo`'s alpha only where nothing opaque is nearer.
pub(crate) fn draw(tris: &[&Tri], textures: &Textures, cam: &Camera) -> Vec<Px> {
    let (w, h) = (cam.w, cam.h);
    let mut buf = vec![Px { depth: f32::MAX, ..Default::default() }; w * h];
    // Opaque first, then the blended ones over them.
    for pass in [false, true] {
        for t in tris.iter().filter(|t| (t.0.rgba[3] < 255) == pass) {
            let s = t.1.map(|p| cam.project(p));
            if s.iter().any(|q| q.2 <= 0.0) {
                continue;
            }
            let den = (s[1].1 - s[2].1) * (s[0].0 - s[2].0) + (s[2].0 - s[1].0) * (s[0].1 - s[2].1);
            if den.abs() < 1e-12 {
                continue;
            }
            let x0 = s.iter().map(|q| q.0).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
            let x1 = (s.iter().map(|q| q.0).fold(f32::MIN, f32::max).ceil() as usize).min(w);
            let y0 = s.iter().map(|q| q.1).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
            let y1 = (s.iter().map(|q| q.1).fold(f32::MIN, f32::max).ceil() as usize).min(h);
            let face = norm(cross(sub(t.1[1], t.1[0]), sub(t.1[2], t.1[0])));
            for py in y0..y1 {
                for px in x0..x1 {
                    let (qx, qy) = (px as f32 + 0.5, py as f32 + 0.5);
                    let l0 = ((s[1].1 - s[2].1) * (qx - s[2].0) + (s[2].0 - s[1].0) * (qy - s[2].1)) / den;
                    let l1 = ((s[2].1 - s[0].1) * (qx - s[2].0) + (s[0].0 - s[2].0) * (qy - s[2].1)) / den;
                    let l2 = 1.0 - l0 - l1;
                    if l0 < 0.0 || l1 < 0.0 || l2 < 0.0 {
                        continue;
                    }
                    let z = l0 * s[0].2 + l1 * s[1].2 + l2 * s[2].2;
                    let b = &mut buf[py * w + px];
                    if z >= b.depth {
                        continue;
                    }
                    let uv = [0, 1].map(|k| l0 * t.3[0][k] + l1 * t.3[1][k] + l2 * t.3[2][k]);
                    let base = t.0.rgba;
                    let mut c = [lin(base[0]), lin(base[1]), lin(base[2]), base[3] as f32 / 255.0];
                    if let Some(img) = textures.get(t.0.texture) {
                        let tc = sample(img, uv);
                        c = [c[0] * tc[0], c[1] * tc[1], c[2] * tc[2], c[3]];
                    }
                    let mut n = norm(add(add(scale(t.2[0], l0), scale(t.2[1], l1)), scale(t.2[2], l2)));
                    if dot(n, n) < 0.5 {
                        n = face;
                    }
                    // Seen from behind (a two-sided or open surface): its other side.
                    let towards = match cam.ortho {
                        Some(_) => scale(cam.forward, -1.0),
                        None => norm(sub(cam.at, t.1[0])),
                    };
                    if dot(n, towards) < 0.0 {
                        n = scale(n, -1.0);
                    }
                    if pass {
                        let a = c[3];
                        if b.covered {
                            for k in 0..3 {
                                b.albedo[k] = b.albedo[k] * (1.0 - a) + c[k] * a;
                            }
                        } else {
                            *b = Px { covered: true, depth: z, albedo: c, normal: n };
                        }
                        continue;
                    }
                    *b = Px { covered: true, depth: z, albedo: [c[0], c[1], c[2], 1.0], normal: n };
                }
            }
        }
    }
    buf
}

/// `buf` (w × h) shrunk by `k` (each output pixel the mean of k × k, colour weighted by alpha).
pub fn shrink(img: &RgbaImage, k: u32) -> RgbaImage {
    let (w, h) = (img.width() / k, img.height() / k);
    RgbaImage::from_fn(w, h, |x, y| {
        let mut acc = [0.0f32; 4];
        for dy in 0..k {
            for dx in 0..k {
                let p = img.get_pixel(x * k + dx, y * k + dy);
                let a = p[3] as f32 / 255.0;
                for c in 0..3 {
                    acc[c] += p[c] as f32 * a;
                }
                acc[3] += a;
            }
        }
        let a = acc[3] / (k * k) as f32;
        let c = |i: usize| if acc[3] > 0.0 { (acc[i] / acc[3]).round() as u8 } else { 0 };
        image::Rgba([c(0), c(1), c(2), (a * 255.0).round() as u8])
    })
}

/// The smallest box (x0, y0, x1, y1) holding every pixel with alpha, `margin` px round it (within the image).
pub fn content_box(img: &RgbaImage, margin: u32) -> (u32, u32, u32, u32) {
    let (mut x0, mut y0, mut x1, mut y1) = (u32::MAX, u32::MAX, 0, 0);
    for (x, y, p) in img.enumerate_pixels() {
        if p[3] > 0 {
            (x0, y0, x1, y1) = (x0.min(x), y0.min(y), x1.max(x), y1.max(y));
        }
    }
    if x0 == u32::MAX {
        return (0, 0, img.width(), img.height());
    }
    (
        x0.saturating_sub(margin),
        y0.saturating_sub(margin),
        (x1 + margin + 1).min(img.width()),
        (y1 + margin + 1).min(img.height()),
    )
}
