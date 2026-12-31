//! The F-15C Baz's paint (modern-iaf/docs/research/f15baz.md §2.4), as 802 of 133 Squadron wears it: the colour of each
//! point of the airframe from its place and its normal, in [`crate::raam_paint`]'s frame (x right, y forward, z up, m;
//! the nose tip at y 10.13), laid on the FlightGear F-15 by [`crate::raam`] with the Ra'am's own rules for panel lines
//! and wear.
//!
//! - Two bluish greys with a soft edge, the darker one over the spine, the wings' and stabilators' middles and the
//!   fins' middles; the undersides and the radome in the lighter one, the radome's tip bare dark metal, the engine bays stained.
//! - The fleet's bird of prey on the fins' outer faces (`data/baz/bird.png`, traced by tools/f15baz/trace.py). What a
//!   squadron or one jet alone wears (the badges, 133's band, 106's stripes, the numbers, 802's name and kills) is the
//!   game's decals (`f15c.tail.json`).
//! - The roundels, the dull yellow formation strips, the rescue marks, the armament panel's box.

use std::sync::LazyLock;

use crate::f15;
use crate::raam_paint::{Fit, Place, box_outline, clamp01, f, lerp, lin, line, value_noise, wear};

type V = [f32; 3];
type Rgb = [f32; 3];

// sRGB 0-255 albedo, measured on the photos against 802's own white roundel.
const LIGHT: [u8; 3] = [156, 164, 172];
const DARK: [u8; 3] = [144, 152, 161];
/// The bare triangle behind each intake's lip, where the lip turns.
const BARE: [u8; 3] = [196, 198, 194];
const WHITE: [u8; 3] = [222, 223, 219];
const TIP: [u8; 3] = [62, 66, 72];
/// The engine bays' heat-stained metal under the tail, and the grime on it.
const METAL: [u8; 3] = [128, 113, 95];
const GRIME: [u8; 3] = [52, 46, 42];
/// The canopy's and the windscreen's bows: a mid grey, 0.8 of the skin's value on the photos of 802 parked and of
/// 818, darker on 802's in backlight.
const BOW: [u8; 3] = [118, 125, 133];
const BLACK: [u8; 3] = [22, 22, 25];
const RED: [u8; 3] = [178, 36, 32];
const YELLOW: [u8; 3] = [206, 160, 44];
/// The formation strips, dull yellow when off.
const STRIP: [u8; 3] = [186, 164, 104];

/// The markings every jet wears (the frame of [`f15::Mark`]: x right, y up, z aft; m).
pub(crate) const MARKS: &[f15::Mark] = &[
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.57, [-0.62, 0.42, -5.85], f15::LEFT, true),
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.60, [-4.95, 0.34, 3.2], f15::UP, true),
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.60, [-4.95, 0.22, 3.2], f15::DOWN, true),
    f15::mark!(include_bytes!("../data/baz/bird.png"), 0.93, [-1.76, 1.85, 6.805], f15::LEFT, false),
];

/// The blade antenna ahead of the windscreen, which FlightGear's model lacks.
pub(crate) const BLADES: &[(V, f32, f32)] = &[([0.0, 0.42, -7.05], 0.16, 0.10)];

struct Palette {
    light: Rgb,
    dark: Rgb,
    bare: Rgb,
    tip: Rgb,
    metal: Rgb,
    grime: Rgb,
    bow: Rgb,
    black: Rgb,
    red: Rgb,
    yellow: Rgb,
    strip: Rgb,
    white: Rgb,
}

static PAL: LazyLock<Palette> = LazyLock::new(|| Palette {
    light: lin(LIGHT),
    dark: lin(DARK),
    bare: lin(BARE),
    tip: lin(TIP),
    metal: lin(METAL),
    grime: lin(GRIME),
    bow: lin(BOW),
    black: lin(BLACK),
    red: lin(RED),
    yellow: lin(YELLOW),
    strip: lin(STRIP),
    white: lin(WHITE),
});

/// How far inside (positive, m) a point is of the convex outline `c` (its corners in order, either way round).
fn inside(c: &[[f32; 2]], p: [f32; 2]) -> f32 {
    let area: f32 = (0..c.len()).map(|k| cross(c[k], c[(k + 1) % c.len()])).sum();
    (0..c.len())
        .map(|k| {
            let (a, b) = (c[k], c[(k + 1) % c.len()]);
            let e = [b[0] - a[0], b[1] - a[1]];
            cross(e, [p[0] - a[0], p[1] - a[1]]) * area.signum() / e[0].hypot(e[1])
        })
        .fold(f32::MAX, f32::min)
}

fn cross(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[1] - a[1] * b[0]
}

/// The darker grey's fields: seen from above (|x|, y; the spine's runs on past the centre line, so it has no edge
/// there), and on a fin's side (y, z).
const TOP: &[&[[f32; 2]]] = &[
    &[[-1.0, 4.6], [0.55, 4.2], [1.1, 1.0], [1.3, -4.5], [0.9, -6.6], [-1.0, -6.6]],
    &[[2.2, 0.0], [4.6, -2.4], [4.9, -4.2], [2.2, -3.9]],
    &[[2.3, -6.9], [3.5, -8.2], [3.4, -8.9], [2.3, -8.7]],
];
const FIN: &[[f32; 2]] = &[[-5.8, 0.5], [-7.0, 2.9], [-7.6, 2.9], [-7.3, 0.5]];

/// The paint's linear albedo at point `p` with unit normal `n`, the fins placed by `fit`.
pub(crate) fn colour(p: V, n: V, fit: &Fit) -> Rgb {
    let pal = &*PAL;
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    let side = n[2].abs() < 0.6;
    let wave = (value_noise(p.map(|c| c / 0.6), 41) - 0.5) * 0.25;
    let fin = (ax - fit.fin_x).abs() < 0.2 && z > 0.25 && y < -4.2 && n[0].abs() > 0.5;
    let outer = fin && n[0] * x.signum() > 0.0;
    let soft = |d: f32| clamp01((d + wave) / 0.16 + 0.5);
    let dark = if fin {
        soft(inside(FIN, [y, z]))
    } else if n[2] > -0.2 && z > 0.1 {
        TOP.iter().map(|c| soft(inside(c, [ax, y]))).fold(0.0, f32::max)
    } else {
        0.0
    };
    let mut out = lerp(pal.light, pal.dark, dark);
    // The engine bays under the tail: bare stained metal from the main wheels' bays aft, its panels each their own
    // shade, the grime in streaks aft; forward along the centre the grime alone, thinning out.
    if ax < 1.65 && z < -0.05 && n[2] < 0.3 && y < 1.5 {
        let low = clamp01((-0.05 - z) / 0.3);
        let panel = value_noise([(ax / 0.55).floor() * 1.7, (y / 0.8).floor() * 1.3, 0.5], 42);
        let streak = value_noise([x / 0.12, y / 1.1, 0.0], 43);
        let bays = clamp01((-3.2 - y) / 1.6);
        out = lerp(out, pal.metal, bays * low * (0.55 + 0.45 * panel));
        let along = clamp01((1.2 - y) / 5.0) * clamp01((0.75 - ax) / 0.3 + bays);
        out = lerp(out, pal.grime, along * low * clamp01(1.5 * streak - 0.25) * 0.75);
    }
    // The chaff and flare dispensers under each intake: two by two black mouths; a small pair on the centre line.
    if n[2] < -0.5 && z < -0.5 {
        let mouths = |a: f32, b: f32, half: f32| f(a.abs().max(b.abs()) < half) * f(a.abs().min(b.abs()) > 0.012);
        out = lerp(out, pal.black, mouths(ax - 0.99, y - 0.42, 0.16).max(mouths(x - 0.12, y - 0.54, 0.09)));
    }
    // The windscreen's bow and the canopy's frame, over the sill, which rises aft.
    if ax < 0.62 && y > 3.0 && y < 6.6 && n[1].abs() < 0.9 {
        let sill = 0.74 + 0.1 * (5.7 - y).max(0.0);
        out = lerp(out, pal.bow, clamp01((z - sill) / 0.03 + 0.5));
    }
    out = lerp(out, pal.tip, clamp01((y - 9.83) / 0.02 + 0.5));
    let body = f(side && ax < 1.1);
    // The bare triangle behind the intake's lip: its front edge down and aft from the top.
    let bare = inside(&[[2.75, 0.38], [2.18, 0.24], [2.18, -0.28]], [y, z]);
    out = lerp(out, pal.bare, clamp01(bare / 0.01 + 0.5) * f(side && ax > 1.2 && ax < 1.9));
    // Formation strips: under the roundel, on the fins ahead of the rudder's foot.
    out = lerp(out, pal.strip, line(z + 0.14, 0.035) * f(y > 5.44 && y < 6.26) * body);
    out = lerp(out, pal.strip, line(y + 7.2 + 0.17 * (z - 0.77), 0.05) * f(outer && z > 0.58 && z < 0.96));
    // On the wing tips' upper edge, and on the boom's side under the fin with the hook's warning below it.
    out = lerp(out, pal.strip, line(ax - 6.42, 0.03) * f(n[2] > 0.6 && y < -3.9 && y > -4.36));
    let boom = f(side && ax > 1.5 && y < -4.85 && y > -5.35);
    out = lerp(out, pal.strip, line(z - 0.22, 0.04) * boom);
    out = lerp(out, pal.white, line(z - 0.06, 0.07) * boom * f(y > -5.28));
    // The rescue marks behind the roundel: the red triangle at the sill, the yellow box, arrow and E's place.
    let (u, v) = (y - 4.86, z - 0.72);
    out = lerp(out, pal.red, f(v < 0.05 && v > -0.07 && u.abs() < (v + 0.07) * 0.6) * body);
    out = lerp(out, pal.yellow, f((y - 5.02).abs() < 0.06 && (z + 0.03).abs() < 0.05) * body);
    out = lerp(out, pal.yellow, line((y - 4.8) * 0.5 + (z - 0.09), 0.028) * f((y - 4.8).abs() < 0.1) * body);
    out = lerp(out, pal.black, line(y - 4.99, 0.011) * f(z > 0.48 && z < 0.80) * body);
    // The armament panel's black box, its sides leaning.
    let lean = y - 0.12 * (z + 0.37);
    out = lerp(out, pal.black, box_outline(lean, z, 7.22, 7.61, -0.49, -0.26, 0.009) * f(n[2] < 0.6 && ax > 0.15));
    // The red anti-collision light in each wing's leading edge.
    let red = f((2.25..2.36).contains(&ax) && y > 0.40 && y < 0.72 && (0.3..0.5).contains(&z));
    out = lerp(out, pal.red, red);
    let wing = ax > 1.9 && n[2].abs() > 0.6 && !fin;
    let stab = y < -5.8 && ax > 1.9 && n[2].abs() > 0.6 && z < 0.2;
    wear(p, n, out, &Place { fuselage: ax < 2.3 && y > -9.0, side: n[2].abs() < 0.7, fin, wing, stab }, fit)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::raam_paint::FIT;
    use crate::raster::srgb;

    /// The rules land where they should: the two greys, the radome's tip.
    #[test]
    fn the_paint_by_place() {
        let at = |p: V, n: V| colour(p, n, &FIT).map(srgb);
        let lum = |c: [u8; 3]| c.iter().map(|&v| v as i32).sum::<i32>() / 3;
        let (up, left, right) = ([0.0, 0.0, 1.0], [-1.0, 0.0, 0.0], [1.0, 0.0, 0.0]);
        // Over several panels: each has its own shade (±3 %, `wear`), another one where the platform's sine rounds apart.
        let mean = |ys: [f32; 8], x: f32, z: f32, n: V| ys.iter().map(|&y| lum(at([x, y, z], n))).sum::<i32>() / 8;
        let spine = mean([3.7, 2.6, 1.5, 0.4, -0.7, -1.8, -2.9, -4.0], 0.0, 0.9, up);
        let side = mean([9.5, 9.0, 8.5, 8.0, 7.5, 7.0, 6.6, 6.4], -0.6, 0.0, left);
        assert!(side > spine + 4, "the nose {side} lighter than the spine {spine}");
        let nose = at([-0.6, 7.9, 0.0], left);
        assert!(nose[2] > nose[0], "bluish {nose:?}");
        let y = (FIT.fin.le(2.6) + FIT.fin.te(2.6)) / 2.0;
        assert!(lum(at([-FIT.fin_x, y, 2.6], right)) > 90, "no squadron's paint on the fin");
        assert!(lum(at([0.0, 10.0, -0.25], up)) < 90, "the radome's dark tip");
    }

    #[test]
    fn inside_a_convex_outline() {
        let q = [[0.0, 0.0], [2.0, 0.0], [2.0, 1.0], [0.0, 1.0]];
        let r: Vec<_> = q.iter().rev().copied().collect();
        for c in [&q[..], &r[..]] {
            assert!((inside(c, [1.0, 0.25]) - 0.25).abs() < 1e-6);
            assert!((inside(c, [3.0, 0.5]) + 1.0).abs() < 1e-6);
        }
    }
}
