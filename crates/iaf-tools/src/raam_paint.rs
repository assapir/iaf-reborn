//! 69 Squadron's F-15I paint (docs/f15i.md §7.1): the colour of each point of the airframe from its place and its
//! normal, so it lands on whatever geometry carries it (setup's FlightGear F-15, [`crate::raam`]). [`colour`] takes a
//! point in the airframe's frame (x right, y forward, z up, metres; the nose tip at y 10.13, the wheels' foot at
//! z -2.28) and its unit normal, and returns linear albedo.
//!
//! - The upper surfaces: the fleet's one pattern (IsraDecal IAF-124's "General Scheme Pattern"; 227 and 241 alike), as
//!   traced from the 2016 plan view into `data/raam/pattern_top.png` (tools/f15i/trace.py), seen straight down onto
//!   every surface that faces up or sideways above the demarcation. The edges are sprayed: soft over about 6 cm, and
//!   wavy.
//! - The undersides, and the fuselage's sides below the demarcation (the intakes, the CFTs' sides, the booms' sides):
//!   FS 36375. The nose's grey was sprayed after the camouflage, a straight line at mid-height (IAF-124).
//! - The fins' outer faces: the brown field, the eagle's head (cream, black detail), the green tip band and the badge
//!   (`data/raam/fin_art.png`, traced from 232's left fin); the inner faces plain camouflage (IAF-124's inner-face
//!   drawings).
//! - Roundels: the detailed F-15C's, put on by [`crate::raam`] (`MARKS`) after this paint. The numbers are the game's
//!   decals (f15i.tail.json).
//! - Wear (232, 259 and 227 are faded and dirty, not new paint): panel lines, the panels' own shades, a mottled fade
//!   bleached on the upper faces, streaks running aft, soot behind the gun and round the nozzles; and the markings 232
//!   shows: formation lights, the rescue triangles, the ejection-seat warning, the refuelling door (its stencils are
//!   decals, f15i.tail.json).
//!
//! The colours are measured on the photos against each photo's own white roundel (its albedo taken as 236, 236, 230):
//! 232 (low sun, Hatzerim 2013) and 234 (high sun, 2004; docs/f15i.md §7) give sand 193-220, 172-210, 140-181; brown
//! 110-156, 89-142, 84-124; green 181-189, 180-199, 159-160: the faded paint of jets in service (FS 33531 sand,
//! FS 30219 tan, FS 34424 green). The sand is the two photos' mean; the green is darkened about 10 % and the tan's blue
//! lowered, so the three stay apart from above after the sun-bleach (the 2016 plan view; inferred).

use std::sync::LazyLock;

type V = [f32; 3];
type Rgb = [f32; 3];

// sRGB 0-255 albedo.
const SAND: [u8; 3] = [208, 188, 150];
const TAN: [u8; 3] = [138, 112, 90];
const GREEN: [u8; 3] = [168, 178, 138];
const UNDER: [u8; 3] = [150, 155, 159];
const RADOME: [u8; 3] = [92, 98, 104];
const EAGLE: [u8; 3] = [222, 214, 194]; // the eagle's head: lighter than the sand camouflage (232, 227, 259)
const BLACK: [u8; 3] = [22, 22, 24];
const BADGE_DARK: [u8; 3] = [40, 42, 60];
const BADGE_GOLD: [u8; 3] = [210, 165, 50];
const RED: [u8; 3] = [170, 40, 35];
const YELLOW: [u8; 3] = [215, 175, 40];
const SLIME: [u8; 3] = [70, 78, 62]; // the formation lights' strips (dark, greenish when off)
/// The canopy's arches (the windscreen's aft arch and the canopy's middle bow): the sand paint on 232 and 234; 215's
/// are a paler beige, 227's near white in hard sun.
const FRAME: [u8; 3] = SAND;

/// A fin's outline seen from the side: its leading and trailing edges as lines y = a + b·z (the airframe's frame).
pub struct Outline {
    pub le: (f32, f32),
    pub te: (f32, f32),
}

impl Outline {
    pub(crate) fn le(&self, z: f32) -> f32 {
        self.le.0 + self.le.1 * z
    }
    pub(crate) fn te(&self, z: f32) -> f32 {
        self.te.0 + self.te.1 * z
    }
}

/// Where the airframe's features are, in the frame above. Measured on 232's side and the 2016 plan view, then each
/// checked on the FlightGear F-15 as setup fits it (its fins, radome joint and intakes: [`crate::raam`]).
pub struct Fit {
    /// The radome's joint (y).
    pub radome_y: f32,
    /// The fins' middle plane (|x|).
    pub fin_x: f32,
    /// The fins' outline on the model: the fin art and the fin's markings are placed by their share of the chord
    /// between its leading and trailing edges ([`ART_FIN`]), so they keep their place on the fin as 232 wears it.
    pub fin: Outline,
}

/// Measured on 232 (docs/f15i.md §7.1) and checked on the fitted FlightGear F-15. The fin: its edges fitted on setup's
/// model between the root and the tip cap (z 0.55 to 3.15; leading edge swept 38°, the tip cap from z 3.26).
pub const FIT: Fit = Fit { radome_y: 8.08, fin_x: 1.72, fin: Outline { le: (-4.672, -0.792), te: (-7.882, -0.042) } };

/// The left fin's outline on 232's side (the photo's frame of [`FIN_ART`] and the fin's markings: 64 px/m, the nose
/// tip at y 10.13): the leading edge through (y -4.85, z 0.58) and (-6.84, 3.36), the trailing edge at y -7.64 at the
/// root and -7.70 under the tip cap. There the fin stands 0.25 to 0.5 m ahead of the model's: 232 is seen from aft of
/// the beam at the tail (the right fin's trailing edge shows 0.66 m behind the left's, the fins 3.44 m apart, so the
/// near fin is drawn about 0.33 m forward of its place), and FlightGear's fin tip is a little narrower. So the art is
/// looked up by its share of the chord, not by its place.
const ART_FIN: Outline = Outline { le: (-4.441, -0.7136), te: (-7.632, -0.0196) };
/// The fin art's top-front corner on the photo (y, z) and its cell (m): its cells run aft and down from there.
const FIN_ART_Y0: f32 = -4.3;
const FIN_ART_Z0: f32 = 3.45;
const FIN_STEP: f32 = 0.01;
/// The fin's root on setup's model (z): below it the boom's outer wall, flush with the fin, down to the stabilator.
const FIN_ROOT_Z: f32 = 0.55;

/// A point (y, z) on the model's fin to the same share of the chord on 232's (the art's y; z is kept: the two fins'
/// heights differ by under 6 cm).
fn on_art_fin(y: f32, z: f32, fit: &Fit) -> f32 {
    let (le, te) = (fit.fin.le(z), fit.fin.te(z));
    // Kept 2 % inside the edges: beyond them the photo shows the ground and the other fin.
    let c = ((le - y) / (le - te)).clamp(0.02, 0.98);
    ART_FIN.le(z) - c * (ART_FIN.le(z) - ART_FIN.te(z))
}

/// The brown band on a side of the nose (the plan view sees only the nose's top): its top edge through (y, z) points
/// front to back, its rear end (y), and the sand above it, under the canopy's sill, back to `sand_to` (y); ahead of
/// its first point the side is sand up to the radome.
struct NoseBand {
    top: &'static [(f32, f32)],
    rear: f32,
    sand_to: f32,
}

impl NoseBand {
    /// The band's top (z) at y: linear between its points; ahead of the first, below the side (no band).
    fn top(&self, y: f32) -> f32 {
        let t = self.top;
        if y > t[0].0 {
            return -9.0;
        }
        for w in t.windows(2) {
            let ((y0, z0), (y1, z1)) = (w[0], w[1]);
            if y <= y0 && y >= y1 {
                return z0 + (z1 - z0) * (y0 - y) / (y0 - y1);
            }
        }
        t[t.len() - 1].1
    }
}

/// 232's left side (the 64 px/m strip): brown from the radome's joint, its top 0.46 m up at the front, down over the
/// roundel's top to its end 0.5 m behind the roundel; sand above it under the front cockpit.
const NOSE_LEFT: NoseBand =
    NoseBand { top: &[(8.1, 0.46), (7.4, 0.46), (7.0, 0.40), (6.5, 0.23), (5.7, 0.10)], rear: 5.5, sand_to: 6.9 };
/// 227's right side (through its fitted camera): sand behind the radome, then brown from 7.2 m up to the windscreen's
/// sill, down to 0.25 m up behind the roundel, ending 0.7 m behind it; sand above it under the front cockpit.
const NOSE_RIGHT: NoseBand =
    NoseBand { top: &[(7.2, 0.62), (6.8, 0.60), (6.3, 0.45), (5.7, 0.35), (5.3, 0.25)], rear: 5.15, sand_to: 6.4 };

/// The plan view's grid (trace.py): 2.5 cm a cell, its first cell's corner at x -6.8, y 10.3.
const TOP_STEP: f32 = 0.025;
const TOP_X0: f32 = -6.8;
const TOP_Y0: f32 = 10.3;

/// Panel lines, from the joints visible on 232's side and the 2016 plan view (their exact places on the F-15E
/// inferred): the fuselage's frames, two lengthwise joints on its sides, the wings' ribs and spars (chord fractions),
/// the stabilators' and fins' ribs.
const FRAMES: [f32; 15] =
    [8.08, 7.62, 7.05, 6.86, 2.86, 2.25, 1.15, 0.05, -1.05, -2.15, -3.35, -4.45, -5.55, -6.35, -7.05];
const SIDE_JOINTS: [(f32, f32, f32); 2] = [(-0.62, -1.0, 8.0), (0.30, -5.5, 2.8)]; // z, from y, to y
const RIBS: [f32; 7] = [2.35, 2.95, 3.55, 4.15, 4.75, 5.35, 5.95];
const SPARS: [f32; 3] = [0.10, 0.36, 0.64];
/// The wing's planform for its panel lines: the root's x, leading and trailing edges' y, the tip's trailing edge and
/// where the tip's rake starts (the 2016 plan view).
const WING_ROOT_X: f32 = 1.55;
const WING_ROOT_LE: f32 = 1.30;
const WING_ROOT_TE: f32 = -4.55;
const WING_TIP_TE: f32 = -5.20;
const WING_RAKE_X: f32 = 5.85;
/// Access panels on the fuselage's sides (y front, y aft, z bottom, z top), both sides (232: the avionics bays behind
/// the radome, the panels under the canopy and on the intakes' sides).
const PANELS: [(f32, f32, f32, f32); 7] = [
    (7.55, 6.95, -0.55, 0.05),
    (6.75, 6.05, -0.72, -0.30),
    (5.30, 4.65, -0.65, -0.25),
    (2.55, 1.85, -0.60, 0.05),
    (0.95, 0.20, -0.62, -0.10),
    (-0.35, -1.25, -0.60, -0.08),
    (-3.05, -3.95, -0.55, 0.10),
];

/// A label map (trace.py's 8-bit grey: the label in each pixel), row 0 at the top.
struct Labels {
    w: usize,
    h: usize,
    px: Vec<u8>,
}

fn labels(png: &[u8]) -> Labels {
    let img = image::load_from_memory(png).expect("raam label map").to_luma8();
    Labels { w: img.width() as usize, h: img.height() as usize, px: img.into_raw() }
}

static TOP: LazyLock<Labels> = LazyLock::new(|| labels(include_bytes!("../data/raam/pattern_top.png")));
static FIN_ART: LazyLock<Labels> = LazyLock::new(|| labels(include_bytes!("../data/raam/fin_art.png")));

/// Each class's share at fractional (row, col), bilinear between the four cells round the point.
fn shares<const K: usize>(lab: &Labels, row: f32, col: f32) -> [f32; K] {
    let r0 = ((row - 0.5).floor() as isize).clamp(0, lab.h as isize - 2) as usize;
    let c0 = ((col - 0.5).floor() as isize).clamp(0, lab.w as isize - 2) as usize;
    let fr = (row - 0.5 - r0 as f32).clamp(0.0, 1.0);
    let fc = (col - 0.5 - c0 as f32).clamp(0.0, 1.0);
    let mut out = [0.0; K];
    for (dr, dc, w) in
        [(0, 0, (1.0 - fr) * (1.0 - fc)), (1, 0, fr * (1.0 - fc)), (0, 1, (1.0 - fr) * fc), (1, 1, fr * fc)]
    {
        let k = lab.px[(r0 + dr) * lab.w + c0 + dc] as usize;
        if k < K {
            out[k] += w;
        }
    }
    out
}

/// The classes' shares averaged over a disc of `radius` cells (the spray's soft edge, and antialiasing), then
/// sharpened by the power `sharp`: the weights the colours mix by.
fn soft<const K: usize>(lab: &Labels, row: f32, col: f32, radius: f32, sharp: f32) -> [f32; K] {
    let mut acc = shares::<K>(lab, row, col);
    let mut n = 1.0;
    for k in 0..8 {
        let a = k as f32 * std::f32::consts::TAU / 8.0;
        let s = shares::<K>(lab, row + radius * a.cos(), col + radius * a.sin());
        acc = std::array::from_fn(|j| acc[j] + s[j]);
        n += 1.0;
    }
    for k in 0..6 {
        let a = 0.4 + k as f32 * std::f32::consts::TAU / 6.0;
        let s = shares::<K>(lab, row + 0.5 * radius * a.cos(), col + 0.5 * radius * a.sin());
        acc = std::array::from_fn(|j| acc[j] + s[j]);
        n += 1.0;
    }
    let mut w: [f32; K] = std::array::from_fn(|j| (acc[j] / n).powf(sharp));
    let sum: f32 = w.iter().sum();
    if sum < 1e-6 {
        w = [0.0; K];
        w[0] = 1.0;
        return w;
    }
    w.map(|x| x / sum)
}

fn mix<const K: usize>(w: &[f32; K], c: &[Rgb; K]) -> Rgb {
    let mut o = [0.0; 3];
    for k in 0..K {
        for j in 0..3 {
            o[j] += w[k] * c[k][j];
        }
    }
    o
}

pub(crate) fn lin(c: [u8; 3]) -> Rgb {
    c.map(|v| {
        let v = v as f32 / 255.0;
        if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
    })
}

pub(crate) fn lerp(a: Rgb, b: Rgb, t: f32) -> Rgb {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
}

pub(crate) fn clamp01(x: f32) -> f32 {
    x.clamp(0.0, 1.0)
}

/// Smooth value noise in 3D (lattice spacing 1), 0..1, `seed` picks the lattice's values.
pub(crate) fn value_noise(p: V, seed: u64) -> f32 {
    let hash = |i: [i64; 3]| -> f32 {
        let mut x = (i[0].wrapping_mul(73856093) ^ i[1].wrapping_mul(19349663) ^ i[2].wrapping_mul(83492791)) as u64;
        x = x.wrapping_add(seed.wrapping_mul(0x9E3779B97F4A7C15));
        // splitmix64
        x = (x ^ (x >> 30)).wrapping_mul(0xBF58476D1CE4E5B9);
        x = (x ^ (x >> 27)).wrapping_mul(0x94D049BB133111EB);
        x ^= x >> 31;
        (x >> 40) as f32 / (1u64 << 24) as f32
    };
    let i = p.map(|c| c.floor() as i64);
    let f = [p[0] - i[0] as f32, p[1] - i[1] as f32, p[2] - i[2] as f32];
    let u = f.map(|f| f * f * (3.0 - 2.0 * f));
    let mut out = 0.0;
    for d in 0..8 {
        let (dx, dy, dz) = (d & 1, (d >> 1) & 1, (d >> 2) & 1);
        let w = (if dx == 1 { u[0] } else { 1.0 - u[0] })
            * (if dy == 1 { u[1] } else { 1.0 - u[1] })
            * (if dz == 1 { u[2] } else { 1.0 - u[2] });
        out += w * hash([i[0] + dx as i64, i[1] + dy as i64, i[2] + dz as i64]);
    }
    out
}

/// The grey's top on the fuselage's side (z) at station y: the nose's straight line at mid-height to the windscreen,
/// then rising to the intake's top; under the wing's glove the camouflage comes down the trunk's side to the CFT's
/// upper shoulder (227), back to the intake's top behind the wing's root (232, 227); under the fin's leading edge it
/// drops to the middle of the boom's fairing (its vents half grey on 232, 241) and reaches the stabilator 1.1 m aft
/// (241), so behind that the fin's paint comes down to the stabilator.
fn demarcation(y: f32, radome_y: f32) -> f32 {
    const XS: [f32; 12] = [0.0, -5.0, -3.8, -3.2, -2.6, 1.6, 2.8, 3.6, 4.2, 5.1, 5.3, 6.3];
    const ZS: [f32; 12] = [-0.18, -0.18, 0.36, 0.36, 0.14, 0.14, 0.36, 0.36, 0.12, 0.12, -0.02, -0.2];
    let mut xs = XS;
    xs[0] = -radome_y;
    let x = -y;
    if x <= xs[0] {
        return ZS[0];
    }
    for k in 1..XS.len() {
        if x <= xs[k] {
            let t = (x - xs[k - 1]) / (xs[k] - xs[k - 1]);
            return ZS[k - 1] + (ZS[k] - ZS[k - 1]) * t;
        }
    }
    ZS[XS.len() - 1]
}

/// A line's coverage at distance d (m) from its centre: `half` the half width, antialiased over 4 mm.
pub(crate) fn line(d: f32, half: f32) -> f32 {
    clamp01((half + 0.002 - d.abs()) / 0.004)
}

/// Coverage of a rectangle's outline (a0..a1, b0..b1) in the (a, b) plane.
pub(crate) fn box_outline(a: f32, b: f32, a0: f32, a1: f32, b0: f32, b1: f32, half: f32) -> f32 {
    let in_a = (a > a0 - half && a < a1 + half) as u8 as f32;
    let in_b = (b > b0 - half && b < b1 + half) as u8 as f32;
    (line(a - a0, half).max(line(a - a1, half)) * in_b).max(line(b - b0, half).max(line(b - b1, half)) * in_a)
}

pub(crate) fn f(b: bool) -> f32 {
    b as u8 as f32
}

/// Where a point is, for the paint's rules.
pub(crate) struct Place {
    pub(crate) fuselage: bool,
    pub(crate) side: bool,
    pub(crate) fin: bool,
    pub(crate) wing: bool,
    pub(crate) stab: bool,
}

fn panel_lines(p: V, at: &Place, fit: &Fit) -> f32 {
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    let mut out: f32 = 0.0;
    let fus = at.fuselage && !at.fin && y < fit.radome_y - 0.02;
    if fus {
        for fr in FRAMES {
            out = out.max(line(y - fr, 0.003));
        }
    }
    let side = fus && at.side;
    if side {
        for (zz, y0, y1) in SIDE_JOINTS {
            out = out.max(line(z - zz, 0.003) * f(y > y0 && y < y1));
        }
        if ax < 1.3 {
            for (y0, y1, z0, z1) in PANELS {
                out = out.max(box_outline(y, z, y1, y0, z0, z1, 0.003));
            }
        }
    }
    if at.wing && !at.stab {
        let le = WING_ROOT_LE - (ax - WING_ROOT_X);
        let t = clamp01((ax - WING_ROOT_X) / (WING_RAKE_X - WING_ROOT_X));
        let te = WING_ROOT_TE + (WING_TIP_TE - WING_ROOT_TE) * t;
        let c = (le - y) / (le - te).max(0.1);
        for r in RIBS {
            out = out.max(line(ax - r, 0.003) * f(c > SPARS[0] && c < 0.8));
        }
        for s in SPARS {
            out = out.max(line((c - s) * (le - te), 0.003));
        }
    }
    if at.stab {
        for r in [2.6, 3.3] {
            out = out.max(line(ax - r, 0.003));
        }
    }
    if at.fin {
        for zz in [1.2, 2.1] {
            out = out.max(line(z - zz, 0.003));
        }
    }
    out
}

struct Palette {
    camo: [Rgb; 3],
    art: [Rgb; 6],
    under: Rgb,
    radome: Rgb,
    black: Rgb,
    red: Rgb,
    yellow: Rgb,
    slime: Rgb,
    frame: Rgb,
}

static PAL: LazyLock<Palette> = LazyLock::new(|| Palette {
    camo: [lin(SAND), lin(TAN), lin(GREEN)],
    art: [lin(EAGLE), lin(TAN), lin(GREEN), lin(BLACK), lin(BADGE_DARK), lin(BADGE_GOLD)],
    under: lin(UNDER),
    radome: lin(RADOME),
    black: lin(BLACK),
    red: lin(RED),
    yellow: lin(YELLOW),
    slime: lin(SLIME),
    frame: lin(FRAME),
});

/// The paint's linear albedo at point `p` with unit normal `n` (the airframe's frame), placed by `fit`.
pub fn colour(p: V, n: V, fit: &Fit) -> Rgb {
    let pal = &*PAL;
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    // The spray's wavy edge: the lookup moves by up to 4 cm with a smooth noise.
    let warp = [0, 1].map(|k| value_noise(p.map(|c| c / 0.35 + 5.1 * k as f32), 40 + k) - 0.5);
    // The sides look the plan view up a little inboard of their own place: the plan view's outermost cells are its
    // silhouette's edge (shade and sky in the photo).
    let side = n[2].abs() < 0.6;
    let xs = if side { x * 0.85 } else { x };
    let rows = (TOP_Y0 - y) / TOP_STEP + warp[0] * 3.2;
    let cols = (xs - TOP_X0) / TOP_STEP + warp[1] * 3.2;
    let mut out = mix(&soft::<3>(&TOP, rows, cols, 1.4, 1.6), &pal.camo);
    // The nose's sides, which the plan view does not see: the brown band round the roundel, sand above it.
    if side && ax < 1.0 && y > 5.0 && y < fit.radome_y {
        let band = if x < 0.0 { &NOSE_LEFT } else { &NOSE_RIGHT };
        let top = band.top(y) + warp[0] * 0.04;
        let brown = clamp01((top - z) / 0.05 + 0.5) * clamp01((y - band.rear) / 0.05 + 0.5);
        // Sand above the band and under the canopy's sill (the rails keep the camouflage), and ahead of a band that
        // starts behind the radome.
        let sill = 0.87 - 0.08 * (y - 4.3) - 0.02;
        let reach = f(y < band.sand_to || y > band.top[0].0) * clamp01((y - band.rear) / 0.05 + 0.5);
        let sand = clamp01((z - top) / 0.05 + 0.5) * clamp01((sill - z) / 0.03 + 0.5) * reach;
        out = lerp(lerp(out, pal.camo[0], sand), pal.camo[1], brown);
    }
    // Below the demarcation on the fuselage's sides, and every face looking down: grey, with the spray's soft edge.
    let fuselage = ax < 2.3 && y > -9.0;
    let dz = demarcation(y, fit.radome_y) + warp[0] * 0.04 - z;
    let mut grey = if side && fuselage { clamp01(dz / 0.05 + 0.5) } else { 0.0 };
    grey = grey.max(clamp01((-n[2] - 0.30) / 0.12));
    // The wing pylons, under the wing's lower skin: grey as the wing's underside (241, 227); their sides, and every
    // face of their keel whatever its normal (FlightGear's right pylon has its keel's faces turned inside out).
    if (2.3..3.6).contains(&ax) && y > -5.8 && (side && z < 0.31 || z < 0.1) {
        grey = 1.0;
    }
    out = lerp(out, pal.under, grey);
    // The fins.
    let fin = (ax - fit.fin_x).abs() < 0.2 && z > 0.25 && y < -4.2 && n[0].abs() > 0.5;
    let outer = fin && n[0] * x.signum() > 0.0;
    if fin && !outer {
        let blob = [1u64, 2, 3].map(|s| value_noise(p.map(|c| c / 1.2 + 3.3 * s as f32), s));
        let m = blob.iter().cloned().fold(f32::MIN, f32::max);
        let e = blob.map(|b| ((b - m) * 30.0).exp());
        let s: f32 = e.iter().sum();
        out = mix(&e.map(|v| v / s), &pal.camo);
    }
    // Under the fin, the boom's outer wall down to the stabilator takes the fin's paint (its lowest row), with the
    // grey below the demarcation: a wedge under the fin's leading edge (232, 241).
    let boom = (ax - fit.fin_x).abs() < 0.3
        && n[0] * x.signum() > 0.9
        && z > -0.3
        && z <= 0.25
        && y < fit.fin.le(FIN_ROOT_Z)
        && fuselage;
    if outer || boom {
        let ya = on_art_fin(y, z, fit);
        let w = soft::<6>(&FIN_ART, (FIN_ART_Z0 - z) / FIN_STEP, (FIN_ART_Y0 - ya) / FIN_STEP, 0.35, 2.0);
        out = mix(&w, &pal.art);
    }
    if boom {
        out = lerp(out, pal.under, grey);
    }
    // The canopy's arches above its sills (the sills and the canopy's rear stay in the camouflage, as on 227).
    let sill = 0.87 - 0.08 * (y - 4.3);
    if ax < 0.6 && ((4.1..4.6).contains(&y) || (5.72..6.05).contains(&y)) && z > sill + 0.06 {
        out = pal.frame;
    }
    // The radome, with a soft joint.
    out = lerp(out, pal.radome, clamp01((y - fit.radome_y) / 0.02 + 0.5));
    out = markings(p, n, out, pal, side, fit);
    let wing = ax > 1.9 && n[2].abs() > 0.6 && !fin;
    let stab = y < -5.8 && ax > 1.9 && n[2].abs() > 0.6 && z < 0.2;
    let at = Place { fuselage, side: n[2].abs() < 0.7, fin, wing, stab };
    wear(p, n, out, &at, fit)
}

/// The small markings of 232's side and the plan view (places measured on the photos, sizes inferred).
fn markings(p: V, n: V, mut out: Rgb, pal: &Palette, side: bool, fit: &Fit) -> Rgb {
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    let body_side = f(side && ax < 1.1);
    let near_side = f(side && ax < 1.8);
    // Formation lights: the strip under the roundel (232: 0.9 m long), one on each intake's side, one on each fin.
    for (y0, y1, zz) in [(6.55, 5.65, -0.45), (1.6, 0.4, 0.10)] {
        out = lerp(out, pal.slime, line(z - zz, 0.025) * f(y < y0 && y > y1) * near_side);
    }
    let fin_out = (ax - fit.fin_x).abs() < 0.2 && n[0] * x.signum() > 0.5;
    let ya = on_art_fin(y, z, fit);
    out = lerp(out, pal.slime, line(ya - (-5.05 - 0.45 * (z - 0.6)), 0.025) * f(z > 0.6 && z < 1.6 && fin_out));
    // The rescue triangles under each cockpit's sill (red, point down).
    for ty in [5.03, 3.87] {
        let (u, v) = (y - ty, z - 0.47);
        out = lerp(out, pal.red, f(v < 0.05 && v > -0.07 && u.abs() < (v + 0.07) * 0.65) * body_side * f(ax < 0.7));
    }
    // The ejection seat's warning on the fuselage's side ahead of the intake (a yellow triangle, a black mark in it).
    let (u, v) = (y - 5.02, z + 0.30);
    out = lerp(out, pal.yellow, f(v < 0.06 && v > -0.06 && u.abs() < (0.06 - v) * 0.7) * body_side);
    out = lerp(out, pal.black, f(u.abs() < 0.012 && v.abs() < 0.03) * body_side);
    // The stencils are the game's decals, sharper than the atlas's 6.4 mm (`f15i.tail.json`, tools/f15i/stencils.py).
    // The refuelling receptacle's door on the left intake's top, outlined in black (the 2016 plan view: an H and a
    // box with a rounded aft end, 1.2 m long).
    if n[2] > 0.6 && x < 0.0 && y > 0.4 && y < 1.8 {
        let (a, b) = (y, -x);
        let bx = if a < 0.70 {
            line((a - 0.70).hypot(b - 1.78) - 0.16, 0.008)
        } else {
            box_outline(a, b, 0.62, 1.40, 1.62, 1.94, 0.008)
        };
        let hh = (line(a - 1.72, 0.008).max(line(a - 1.52, 0.008)) * f(b > 1.62 && b < 1.94))
            .max(line(b - 1.78, 0.008) * f(a > 1.52 && a < 1.72));
        out = lerp(out, pal.black, bx.max(hh));
    }
    out
}

/// The light left in the air intake, 1 outside it: the game draws no sky occlusion there, so the paint holds it. The
/// cowl's side (|x| 1.50) and the splitter plate facing it (0.74) start on one raked lip, y 4.12 at z 0.38 to y 2.52 at
/// z -0.47; a point `d` behind the lip and `w` from the other wall sees (1 - d / hypot(d, w)) / 2 of its side open.
fn intake_light(p: V, n: V) -> f32 {
    let (ax, y, z) = (p[0].abs(), p[1], p[2]);
    let out = n[0] * p[0].signum();
    if !(0.3..1.52).contains(&ax) || !(1.0..6.5).contains(&y) || !(-0.8..0.6).contains(&z) {
        return 1.0;
    }
    let d = (4.12 + (z - 0.38) * 1.882 - y) / 2.131;
    let open = |w: f32| (1.0 - d / d.hypot(w)) / 2.0;
    let light = if out < -0.5 && ax > 1.4 {
        open(0.76) * 0.7 // the cowl's inside: the body beside it closes the front too
    } else if n[2] < -0.5 && z > 0.5 && ax > 0.7 {
        open(0.9) // the ramp's underside
    } else if out > 0.3 && (0.7..0.8).contains(&ax) {
        // The splitter plate, seen past the lip: the photos' dark gap, darkest at the floor.
        open(0.76).powf(1.4) * (0.4 + 0.6 * clamp01((z + 0.5) / 1.0))
    } else if out > 0.3 && ax < 0.7 {
        // The body ahead of it, fading out up to the cowl's roof, down to its floor and forward.
        let fade = clamp01((0.6 - z) / 0.35) * clamp01((z + 0.65) / 0.3) * clamp01((d + 1.2) / 0.8);
        1.0 - (1.0 - open(0.9).powf(0.8).max(0.3)) * fade
    } else {
        1.0
    };
    // Below the cowl's floor: back to full light.
    light + (1.0 - light) * clamp01((-0.6 - z) / 0.2)
}

/// The paint as 232 shows it after years of desert sun: panels of slightly different shade, a mottled fade, bleached
/// on the upper faces, grime in streaks running aft, soot behind the gun and on the aft fuselage round the nozzles,
/// and the panel lines as dark grooves.
pub(crate) fn wear(p: V, n: V, mut out: Rgb, at: &Place, fit: &Fit) -> Rgb {
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
    let lines = panel_lines(p, at, fit);
    // Each panel its own shade (±3 %): a cell between the frames, the ribs and the side joints.
    let digitize = |v: f32, edges: &[f32]| -> f32 {
        // numpy.digitize on increasing or decreasing edges: the count of edges on v's side.
        if edges[0] < edges[edges.len() - 1] {
            edges.iter().filter(|&&e| v >= e).count() as f32
        } else {
            edges.iter().filter(|&&e| v < e).count() as f32
        }
    };
    let cell = digitize(y, &FRAMES) * 31.0 + digitize(ax, &RIBS) * 7.0 + f(z > 0.3) * 3.0 + f(x > 0.0);
    let shade = 1.0 + 0.06 * (((cell * 12.9898).sin() * 43_758.547).rem_euclid(1.0) - 0.5);
    let mott = 1.0
        + 0.10 * (value_noise(p.map(|c| c / 2.2), 71) - 0.5)
        + 0.07 * (value_noise(p.map(|c| c / 0.45), 72) - 0.5)
        + 0.035 * (value_noise(p.map(|c| c / 0.09), 73) - 0.5);
    out = out.map(|c| c * shade * mott);
    // Sun-bleached upper faces: lighter and greyer (the paint chalks).
    let up = n[2].clamp(0.0, 1.0).powf(1.5);
    let lum = out[0] * 0.2126 + out[1] * 0.7152 + out[2] * 0.0722;
    out = out.map(|c| c + (lum * 1.03 - c) * 0.10 * up);
    // Grime in streaks running aft, on the sides and under.
    let streak = value_noise([x / 0.06, y / 1.6, z / 0.06], 74);
    let g = 1.0 - clamp01((streak - 0.55) * 2.5) * (1.0 - up) * 0.10;
    out = out.map(|c| c * g);
    // Soot: behind the gun's port (right wing root) and on the aft fuselage and booms round the nozzles.
    let gun = (-((x - 1.25) / 0.25).powi(2) - ((y - 1.6).clamp(-9.0, 0.0) / 1.2).powi(2) - ((z - 0.44) / 0.25).powi(2))
        .exp()
        * f(y < 1.9 && x > 0.0);
    let aft = clamp01((-6.1 - y) / 1.6) * f(ax < 1.6 && z < 0.35);
    let soot = (0.55 * gun + 0.45 * aft * (0.7 + 0.6 * value_noise(p.map(|c| c / 0.2), 75))).clamp(0.0, 0.7);
    out = out.map(|c| c * (1.0 - soot) + 0.012 * soot);
    let light = intake_light(p, n);
    out.map(|c| (c * (1.0 - 0.55 * lines) * light).clamp(0.0, 1.0))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn srgb(c: Rgb) -> [u8; 3] {
        c.map(|v| {
            let s = if v <= 0.0031308 { v * 12.92 } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 };
            (s * 255.0).round() as u8
        })
    }

    /// The paint's rules land where they should: the grey under the belly, the dark radome, the camouflage's three
    /// colours from above, the fin's brown down the boom to the stabilator, the pylons grey (their keels too).
    #[test]
    fn the_paint_by_place() {
        let left = [-1.0, 0.0, 0.0];
        let is_grey = |c: [u8; 3]| c.iter().all(|&v| (110..190).contains(&v)) && c[2] >= c[0];
        // Under the fin, the boom's outer wall: the fin's brown down to the stabilator behind the fairing's grey
        // wedge, which covers the fairing's lower half under the fin's leading edge (232, 241).
        let boom = srgb(colour([-1.81, -6.8, -0.05], left, &FIT));
        assert!(!is_grey(boom) && boom[0] > boom[2] + 20, "the fin's brown down the boom: {boom:?}");
        let wedge = srgb(colour([-1.95, -5.5, -0.15], left, &FIT));
        assert!(is_grey(wedge), "the fairing's lower half grey: {wedge:?}");
        let pylon = srgb(colour([-3.0, -3.0, 0.15], left, &FIT));
        assert!(is_grey(pylon), "the pylon's side grey: {pylon:?}");
        let keel = srgb(colour([2.94, -2.0, -0.06], [0.0, 0.0, 1.0], &FIT));
        assert!(is_grey(keel), "the right pylon's keel grey, its faces inside out: {keel:?}");
        let under = srgb(colour([0.0, 0.0, -0.9], [0.0, 0.0, -1.0], &FIT));
        assert!(is_grey(under), "grey under: {under:?}");
        let radome = srgb(colour([0.0, 9.5, -0.2], [0.0, 0.3, 0.95], &FIT));
        assert!(radome.iter().all(|&c| c < 120), "dark radome: {radome:?}");
        // The fin art keeps its place on the model's fin (232: brown between the leading edge and the beak, the
        // eagle's feathers reaching the trailing edge), at 12 % and 85 % of the chord, 1.7 m up.
        let fin = |c: f32| {
            let (le, te) = (FIT.fin.le(1.7), FIT.fin.te(1.7));
            srgb(colour([-FIT.fin_x, le - c * (le - te), 1.7], left, &FIT))
        };
        let (front, back) = (fin(0.12), fin(0.85));
        assert!(front[1] < 150, "brown ahead of the beak: {front:?}");
        assert!(back.iter().all(|&c| c > 170), "the eagle's feathers by the trailing edge: {back:?}");
        // The nose's sides (232 left, 227 right): brown in the band, sand above it and ahead of the right one.
        let camo = |p: V, n: V| {
            let c = colour(p, n, &FIT);
            let d = |q: Rgb| (0..3).map(|t| (c[t] - q[t]).powi(2)).sum::<f32>();
            (0..3).min_by(|&a, &b| d(PAL.camo[a]).total_cmp(&d(PAL.camo[b]))).unwrap()
        };
        let right = [1.0, 0.0, 0.0];
        assert_eq!(camo([-0.5, 7.5, 0.2], left), 1, "brown on the left behind the radome");
        assert_eq!(camo([-0.5, 6.3, 0.45], left), 0, "sand on the left above the band");
        assert_eq!(camo([0.5, 6.5, 0.3], right), 1, "brown on the right round the roundel");
        assert_eq!(camo([0.5, 7.6, 0.3], right), 0, "sand on the right behind the radome");
        // The canopy's arches in the sand paint, its sill in the camouflage.
        let up = [0.0, 0.0, 1.0];
        let arch = srgb(colour([0.0, 4.35, 1.6], up, &FIT));
        assert!((0..3).all(|t| arch[t].abs_diff(SAND[t]) < 20), "the bow sand: {arch:?}");
        // From above, over the wings: all three colours, each a fair share.
        let mut seen = [0; 3];
        for i in 0..200 {
            for j in 0..100 {
                let c = colour([-6.0 + i as f32 * 0.03, -2.0 + j as f32 * 0.03, 0.4], [0.0, 0.0, 1.0], &FIT);
                let k = (0..3)
                    .min_by(|&a, &b| {
                        let d = |q: Rgb| (0..3).map(|t| (c[t] - q[t]).powi(2)).sum::<f32>();
                        d(PAL.camo[a]).total_cmp(&d(PAL.camo[b]))
                    })
                    .unwrap();
                seen[k] += 1;
            }
        }
        assert!(seen.iter().all(|&s| s > 1500), "camouflage shares {seen:?}");
    }

    #[test]
    fn the_intake_is_dark_behind_its_lip() {
        let out = [-1.0, 0.0, 0.0];
        assert!(intake_light([-0.74, 2.6, -0.2], out) < 0.15, "the splitter plate behind the lip");
        assert!(intake_light([-0.62, 3.9, 0.0], out) < 0.8, "the body beside the lip");
        assert!(intake_light([-0.62, 5.8, 0.2], out) > 0.95, "the body well ahead");
        assert!(intake_light([-0.6, 4.4, 0.59], out) > 0.95, "no edge along the roof's height");
        for p in [[-1.55, 3.0, 0.2], [-0.5, 3.5, 0.9], [-0.6, -5.0, 0.0]] {
            assert_eq!(intake_light(p, out), 1.0, "the cowl's outside, the body above it, the tail: {p:?}");
        }
    }

    #[test]
    fn noise_is_smooth_and_in_range() {
        let a = value_noise([0.3, 1.2, -4.0], 7);
        let b = value_noise([0.301, 1.2, -4.0], 7);
        assert!((0.0..1.0).contains(&a) && (a - b).abs() < 0.01);
    }
}
