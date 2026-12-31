//! The F-15C Baz's paint (modern-iaf/docs/research/f15baz.md §2.4), as 802 of 133 Squadron wears it: the colour of each
//! point of the airframe from its place and its normal, in [`crate::raam_paint`]'s frame (x right, y forward, z up, m;
//! the nose tip at y 10.13), laid on the FlightGear F-15 by [`crate::raam`] with the Ra'am's own rules for wear.
//!
//! - Two greys with a soft edge, their course read off photographs laid flat on the model: the darker, bluer one over
//!   the radome, the nose's upper half, the spine, the intakes and the middles of the wings, stabilators and fins; the
//!   lighter one below, at the wings' edges and on the flaps and ailerons. The radome's tip is dark metal.
//! - The small details, the stains and the engine bays' bare metal, colour and relief: the sheets of
//!   tools/f15baz/baz_sheets.py (`data/baz/sheet_*`).
//! - The fleet's bird of prey on the fins' outer faces (`data/baz/bird.png`, traced by tools/f15baz/trace.py). What a
//!   squadron or one jet alone wears (the badges, 133's band, 106's stripes, the numbers, 802's name and kills) is the
//!   game's decals (`f15c.tail.json`).

use std::sync::LazyLock;

use crate::f15;
use crate::raam_paint::{
    Fit, Place, Sheets, clamp01, f, finish, grain, lerp, lin, line, on_fin, over, panel_lines, sheets, value_noise,
    weather,
};

type V = [f32; 3];
type Rgb = [f32; 3];

// sRGB 0-255 albedo, measured on the photos against 802's own white roundel: the lighter grey is FS 36375 as it stands
// on the Ra'am; the darker reflects 0.77, 0.80 and 0.84 of its red, green and blue (802's nose, 673's wings).
const LIGHT: [u8; 3] = [156, 164, 172];
const DARK: [u8; 3] = [138, 148, 159];
const TIP: [u8; 3] = [62, 66, 72];
/// The engine bays' heat-stained metal under the tail, and the grime on it.
const METAL: [u8; 3] = [128, 113, 95];
const GRIME: [u8; 3] = [52, 46, 42];
/// The canopy's and the windscreen's bows: a mid grey, 0.8 of the skin's value on the photos of 802 parked and of
/// 818, darker on 802's in backlight.
const BOW: [u8; 3] = [118, 125, 133];
const BLACK: [u8; 3] = [22, 22, 25];
const RED: [u8; 3] = [178, 36, 32];
/// The formation strips, dull yellow when off.
const STRIP: [u8; 3] = [186, 164, 104];

static SHEETS: LazyLock<Sheets> = LazyLock::new(|| sheets!("../data/baz"));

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
    tip: Rgb,
    metal: Rgb,
    grime: Rgb,
    bow: Rgb,
    black: Rgb,
    red: Rgb,
    strip: Rgb,
}

static PAL: LazyLock<Palette> = LazyLock::new(|| Palette {
    light: lin(LIGHT),
    dark: lin(DARK),
    tip: lin(TIP),
    metal: lin(METAL),
    grime: lin(GRIME),
    bow: lin(BOW),
    black: lin(BLACK),
    red: lin(RED),
    strip: lin(STRIP),
});

/// The conformal tanks, the wings' pylons and what hangs on them: plain, at the same height as the drawings of the
/// intakes' sides and of the top behind them.
fn hung(p: V) -> bool {
    let (ax, y) = (p[0].abs(), p[1]);
    p[2] < 0.1 && (ax > 1.62 && (-2.55..4.7).contains(&y) || ax > 2.3 && y > -5.8)
}

/// The darker grey's share, before the radome's.
fn dark(p: V, n: V, fit: &Fit) -> f32 {
    // The spray's wavy edge, as the Ra'am's.
    let warp = [0, 1].map(|k| 0.05 * (value_noise(p.map(|c| c / 0.35 + 5.1 * k as f32), 40 + k) - 0.5));
    let share = |s: &crate::raam_paint::Sheet, u: f32, v: f32| s.field(u + warp[0], v + warp[1])[1];
    if on_fin(p, n, fit) {
        return share(&SHEETS.fin, p[1], p[2]);
    }
    if hung(p) {
        return 0.0;
    }
    let top = if n[2] > -0.2 { share(&SHEETS.top, p[0], p[1]) } else { 0.0 };
    SHEETS.side(p, n).map_or(top, |(s, w)| top + (share(s, p[1], p[2]) - top) * w)
}

/// The bare metal round the engines, 0..1: above ahead of the nozzles (673), on the sides and under them from the main
/// wheels' bays aft (802).
fn bare(p: V, n: V, fit: &Fit) -> f32 {
    let from = if n[2] > 0.3 {
        -5.8
    } else if p[2] < -0.3 {
        -3.9
    } else {
        return 0.0;
    };
    f(p[1] < from && p[0].abs() < 1.5 && !on_fin(p, n, fit))
}

/// The skin's height (0.5 the plain skin), roughness and metal at a point.
pub(crate) fn surface(p: V, n: V, fit: &Fit) -> [f32; 3] {
    if fit.tank {
        return finish(p, [0.0; 2], 0.0, fit);
    }
    let relief = if hung(p) { [0.0; 2] } else { SHEETS.details(p, n, fit).1 };
    finish(p, relief, 0.4 * bare(p, n, fit), fit)
}

/// The paint's linear albedo at point `p` with unit normal `n`, the fins placed by `fit`.
pub(crate) fn colour(p: V, n: V, fit: &Fit) -> Rgb {
    let pal = &*PAL;
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    // The conformal tanks: the lighter grey from end to end (810, 818).
    if fit.tank {
        let grain = grain(p);
        return weather(p, n, pal.light.map(|c| c * grain), 0.0);
    }
    let fin = on_fin(p, n, fit);
    let radome = clamp01((y - fit.radome_y) / 0.02 + 0.5);
    let mut out = lerp(pal.light, pal.dark, dark(p, n, fit).max(radome));
    // The engine bays underneath, below the sides' drawings: bare stained metal from the main wheels' bays aft, its
    // panels each their own shade, the grime in streaks aft; forward along the centre the grime alone, thinning out.
    let under = 1.0 - SHEETS.side(p, n).map_or(0.0, |s| s.1);
    if ax < 1.65 && z < -0.05 && n[2] < 0.3 && y < 1.5 {
        let low = clamp01((-0.05 - z) / 0.3) * under;
        let panel = value_noise([(ax / 0.55).floor() * 1.7, (y / 0.8).floor() * 1.3, 0.5], 42);
        let streak = value_noise([x / 0.12, y / 1.1, 0.0], 43);
        let bays = clamp01((-3.2 - y) / 1.6);
        out = lerp(out, pal.metal, bays * low * (0.55 + 0.45 * panel));
        let along = clamp01((1.2 - y) / 5.0) * clamp01((0.75 - ax) / 0.3 + bays);
        out = lerp(out, pal.grime, along * low * clamp01(1.5 * streak - 0.25) * 0.75);
    }
    // The soot from the bays' last joint to the nozzles, aft of the sides' drawings.
    out = lerp(out, pal.grime, 0.85 * clamp01((-6.40 - y) / 0.06) * f(ax < 1.5 && z < -0.3 && !fin));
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
    // The formation strip on the fins' outer faces ahead of the rudder's foot.
    let outer = f(fin && n[0] * x.signum() > 0.0 && z > 0.58 && z < 0.96);
    out = lerp(out, pal.strip, line(y + 7.2 + 0.17 * (z - 0.77), 0.05) * outer);
    // The red anti-collision light in each wing's leading edge.
    let red = f((2.25..2.36).contains(&ax) && y > 0.40 && y < 0.72 && (0.3..0.5).contains(&z));
    out = lerp(out, pal.red, red);
    if !hung(p) {
        out = over(out, SHEETS.details(p, n, fit).0);
    }
    // Underneath no photograph shows the joints: the inferred ones.
    let wing = ax > 1.9 && n[2].abs() > 0.6 && !fin;
    let at = Place { fuselage: ax < 2.3 && y > -9.0, side: false, fin, wing, stab: wing && y < -5.8 && z < 0.2 };
    let lines = if n[2] < -0.5 { panel_lines(p, &at, fit) } else { 0.0 };
    let grain = grain(p);
    weather(p, n, out.map(|c| c * grain), lines)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::raam_paint::FIT;
    use crate::raster::srgb;

    /// The rules land where they should: the two greys, the radome's tip, the drawings, the bare metal.
    #[test]
    fn the_paint_by_place() {
        let at = |p: V, n: V| colour(p, n, &FIT).map(srgb);
        let lum = |c: [u8; 3]| c.iter().map(|&v| v as i32).sum::<i32>() / 3;
        let (up, left, right) = ([0.0, 0.0, 1.0], [-1.0, 0.0, 0.0], [1.0, 0.0, 0.0]);
        // 802's nose: the darker grey under the roundel and by the number, the lighter one below the edge.
        for (x, n) in [(-0.6, left), (0.6, right)] {
            for (dark_z, light_z, y) in [(0.40, -0.28, 7.0), (0.55, -0.25, 6.55), (0.50, 0.15, 4.45)] {
                assert!(dark([x, y, dark_z], n, &FIT) > 0.9, "dark at {y}, {dark_z}");
                assert!(dark([x, y, light_z], n, &FIT) < 0.1, "light at {y}, {light_z}");
            }
        }
        // From above: the wing's middle dark, its flap and tip light (673).
        for x in [-3.0, 3.0] {
            assert!(dark([x, -2.0, 0.4], up, &FIT) > 0.9 && dark([x, -4.5, 0.4], up, &FIT) < 0.1, "wing at {x}");
        }
        assert!(dark([6.2, -4.0, 0.3], up, &FIT) < 0.1, "the wing's tip");
        // The tail of a conformal tank beside the engine: grey, the airframe there bare metal.
        let (tail, tank) = ([-1.45, -5.0, -0.45], Fit { tank: true, ..FIT });
        assert!(
            surface(tail, left, &tank)[2] < 0.1 && surface(tail, left, &FIT)[2] > 0.2,
            "the conformal tank's paint"
        );
        let nose = at([-0.6, 7.9, 0.0], left);
        assert!(nose[2] > nose[0], "bluish {nose:?}");
        assert!(lum(at([0.0, 10.0, -0.25], up)) < 90, "the radome's dark tip");
        // The drawings: STEP's black line, the bare band behind the lip, the radome's joint cut in the relief.
        assert!(lum(at([-0.55, 4.973, 0.65], left)) < 70, "the boarding step's line");
        assert!(lum(at([-1.55, 2.68, 0.35], left)) > 175, "the bare band");
        assert!(surface([-0.62, 8.08, 0.1], left, &FIT)[0] < 0.4, "the radome's joint");
        let bay = at([-1.4, -5.0, -0.45], left);
        assert!(bay[0] > bay[2] + 15, "the engine bay's metal {bay:?}");
        assert!(surface([0.7, -6.2, 0.5], up, &FIT)[2] > 0.2 && surface([0.7, -5.0, 0.5], up, &FIT)[2] < 0.1);
        let y = (FIT.fin.le(2.6) + FIT.fin.te(2.6)) / 2.0;
        assert!(lum(at([-FIT.fin_x, y, 2.6], right)) > 90, "no squadron's paint on the fin");
    }
}
