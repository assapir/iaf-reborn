//! 69 Squadron's F-15I paint (docs/f15i.md §7.1): the colour of each point of the airframe from its place and its
//! normal, so it lands on whatever geometry carries it (setup's FlightGear F-15, [`crate::raam`]). [`colour`] takes a
//! point in the airframe's frame (x right, y forward, z up, metres; the nose tip at y 10.13, the wheels' foot at
//! z -2.28) and its unit normal, and returns linear albedo; [`surface`] its relief, roughness and metal.
//!
//! - The upper surfaces: the fleet's one pattern (IsraDecal IAF-124's "General Scheme Pattern"; 227 and 241 alike), as
//!   traced from the 2016 plan view into `data/raam/pattern_top.png` (tools/f15i/trace.py), seen straight down onto
//!   every surface that faces up. The edges are sprayed: soft over about 6 cm, and wavy.
//! - The sides above the grey, and the fins' inner faces: the pattern's course read off 201 and 232 laid flat on the
//!   model (tools/f15i/raam_sheets.py, `data/raam/sheet_*_field.png`).
//! - The undersides, and the fuselage's sides below the demarcation (the intakes, the CFTs' sides, the booms' sides):
//!   FS 36375. The nose's grey was sprayed after the camouflage, a straight line at mid-height (201, 217, 232).
//! - The fins' outer faces: the brown field, the eagle's head (cream, black detail), the green tip band and the badge
//!   (`data/raam/fin_art.png`, traced from 232's left fin).
//! - The small details (joints, screws, latches, stencils, grilles, aerials), colour and relief: the sheets of
//!   tools/f15i/raam_sheets.py.
//! - Roundels: the detailed F-15C's, put on by [`crate::raam`] (`MARKS`) after this paint. The numbers are the game's
//!   decals (f15i.tail.json).
//! - Weather: a mottled fade bleached on the upper faces, streaks running aft, soot behind the gun and round the
//!   nozzles, the bare burnt metal round the engines behind y -6.05 (the 2016 plan view, 250).
//!
//! The colours are measured on sunlit photos (201, 217, 250; docs/f15i.md §7.1), each against its own white roundel and
//! its own grey underside: FS 33531 sand, FS 30219 tan, FS 34424 green, FS 36375 grey and the blue-grey radome as they
//! stand on jets in service.

use std::sync::LazyLock;

type V = [f32; 3];
type Rgb = [f32; 3];

// sRGB 0-255 albedo.
const SAND: [u8; 3] = [217, 200, 173];
const TAN: [u8; 3] = [156, 125, 98];
const GREEN: [u8; 3] = [163, 170, 135];
const UNDER: [u8; 3] = [156, 164, 171];
const RADOME: [u8; 3] = [128, 144, 159];
const EAGLE: [u8; 3] = [222, 214, 194]; // the eagle's head: lighter than the sand camouflage (232, 227, 259)
const BLACK: [u8; 3] = [22, 22, 24];
const BADGE_DARK: [u8; 3] = [40, 42, 60];
const BADGE_GOLD: [u8; 3] = [210, 165, 50];
/// The engines' bare burnt metal.
const BURNT: [u8; 3] = [92, 88, 84];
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
    /// The point is on conformal tanks of their own node ([`crate::f15::TANKS_NODE`]).
    pub tank: bool,
}

/// Measured on 232 (docs/f15i.md §7.1) and checked on the fitted FlightGear F-15. The fin: its edges fitted on setup's
/// model between the root and the tip cap (z 0.55 to 3.15; leading edge swept 38°, the tip cap from z 3.26).
pub const FIT: Fit =
    Fit { radome_y: 8.08, fin_x: 1.72, fin: Outline { le: (-4.672, -0.792), te: (-7.882, -0.042) }, tank: false };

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
const FIN_STEP: f32 = 0.005;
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
/// A drawing of tools/f15i/raam_sheets.py: px a metre, its left edge's and top's place, seen from the left (its columns
/// run aft) or not; its labels are [`TOP_STEP`] a cell.
pub(crate) struct Sheet {
    col: image::RgbaImage,
    relief: image::RgbImage,
    field: Labels,
    k: f32,
    u0: f32,
    v1: f32,
    aft: bool,
}

impl Sheet {
    pub(crate) fn new(col: &[u8], relief: &[u8], field: &[u8], k: f32, (u0, v1, aft): (f32, f32, bool)) -> Sheet {
        let open = |b: &[u8]| image::load_from_memory(b).expect("raam sheet");
        Sheet { col: open(col).to_rgba8(), relief: open(relief).to_rgb8(), field: labels(field), k, u0, v1, aft }
    }

    /// The columns and rows of (u, v) at `k` px a metre.
    fn at(&self, u: f32, v: f32, k: f32) -> (f32, f32) {
        ((if self.aft { self.u0 - u } else { u - self.u0 }) * k, (self.v1 - v) * k)
    }

    /// The details' colour (sRGB 0..1, premultiplied) and alpha at (u, v), and the relief's height and shine
    /// (-0.5..0.5, 0 the plain skin), bilinear.
    fn detail(&self, u: f32, v: f32) -> ([f32; 4], [f32; 2]) {
        let (x, y) = self.at(u, v, self.k);
        let (w, h) = self.col.dimensions();
        let (x, y) = (x - 0.5, y - 0.5);
        let mut out = ([0.0; 4], [0.0; 2]);
        if x < 0.0 || y < 0.0 || x >= (w - 1) as f32 || y >= (h - 1) as f32 {
            return out;
        }
        let (i, j, fx, fy) = (x as u32, y as u32, x.fract(), y.fract());
        for (di, dj, t) in
            [(0, 0, (1.0 - fx) * (1.0 - fy)), (1, 0, fx * (1.0 - fy)), (0, 1, (1.0 - fx) * fy), (1, 1, fx * fy)]
        {
            let c = self.col.get_pixel(i + di, j + dj).0.map(|c| c as f32 / 255.0);
            let r = self.relief.get_pixel(i + di, j + dj).0;
            for m in 0..3 {
                out.0[m] += c[m] * c[3] * t;
            }
            out.0[3] += c[3] * t;
            for m in 0..2 {
                out.1[m] += (r[m] as f32 - 128.0) / 255.0 * t;
            }
        }
        out
    }

    /// The camouflage's shares at (u, v): the plan view's, then sand, tan and green.
    pub(crate) fn field(&self, u: f32, v: f32) -> [f32; 4] {
        let (x, y) = self.at(u, v, 1.0 / TOP_STEP);
        soft(&self.field, y, x, 1.4, 1.6)
    }
}

/// The drawings of one jet, with raam_sheets.py's frames: the trunk's sides [left, right], the intakes' and conformal
/// tanks' outer sides [left, right], the top, a fin's face.
pub(crate) struct Sheets {
    pub(crate) trunk: [Sheet; 2],
    pub(crate) cowl: [Sheet; 2],
    pub(crate) top: Sheet,
    pub(crate) fin: Sheet,
}

/// The [`Sheets`] in a folder, by its path from this one (iaf-setup's stamp test reads it).
macro_rules! sheets {
    ($dir:literal) => {{
        macro_rules! sheet {
            ($n:literal, $k:expr, $at:expr) => {
                $crate::raam_paint::Sheet::new(
                    include_bytes!(concat!($dir, "/sheet_", $n, ".png")),
                    include_bytes!(concat!($dir, "/sheet_", $n, "_relief.png")),
                    include_bytes!(concat!($dir, "/sheet_", $n, "_field.png")),
                    $k,
                    $at,
                )
            };
        }
        let (left, right) = ((8.3, 1.25, true), (-6.5, 1.25, false));
        $crate::raam_paint::Sheets {
            trunk: [sheet!("left", 320.0, left), sheet!("right", 320.0, right)],
            cowl: [sheet!("cowl_left", 320.0, left), sheet!("cowl_right", 320.0, right)],
            top: sheet!("top", 200.0, (-6.8, 10.3, false)),
            fin: sheet!("fin", 200.0, (-4.3, 3.45, true)),
        }
    }};
}
pub(crate) use sheets;

static SHEETS: LazyLock<Sheets> = LazyLock::new(|| sheets!("../data/raam"));

/// The plan view's camouflage, with what the drawing of the top puts right in it.
fn plan(row: f32, col: f32, camo: &[Rgb; 3]) -> Rgb {
    let [sand, tan, green] = *camo;
    let traced = mix(&soft::<3>(&TOP, row, col, 1.4, 1.6), camo);
    let field = SHEETS.top.field(TOP_X0 + col * TOP_STEP, TOP_Y0 - row * TOP_STEP);
    mix(&field, &[traced, sand, tan, green])
}

/// `t` from 0 at `a` to 1 at `b`, smooth.
pub(crate) fn step(t: f32, a: f32, b: f32) -> f32 {
    let t = clamp01((t - a) / (b - a));
    t * t * (3.0 - 2.0 * t)
}

/// The fins' faces, inner and outer.
pub(crate) fn on_fin(p: V, n: V, fit: &Fit) -> bool {
    (p[0].abs() - fit.fin_x).abs() < 0.2 && p[2] > 0.25 && p[1] < -4.2 && n[0].abs() > 0.5
}

impl Sheets {
    /// The drawing a point of the side is on (its u the y, its v the z) and how far it faces it, 0..1.
    pub(crate) fn side(&self, p: V, n: V) -> Option<(&Sheet, f32)> {
        let ax = p[0].abs();
        let right = (p[0] > 0.0) as usize;
        let out = n[0] * p[0].signum();
        if ax > 2.25 || out < 0.35 || p[2] < -0.85 {
            return None;
        }
        // The conformal tank's shoulder slopes: the top's drawing reaches further down it.
        if ax > 0.72 && p[1] > -2.55 && p[1] < 4.7 {
            Some((&self.cowl[right], step(out, 0.55, 0.75)))
        } else {
            Some((&self.trunk[right], step(out, 0.40, 0.60)))
        }
    }

    /// The small details at a point: their colour (as [`Sheet::detail`]) and relief, each drawing as far as the point faces it.
    pub(crate) fn details(&self, p: V, n: V, fit: &Fit) -> ([f32; 4], [f32; 2]) {
        if on_fin(p, n, fit) {
            return self.fin.detail(p[1], p[2]);
        }
        let side = self.side(p, n).filter(|_| p[1] < fit.radome_y + 0.03);
        let w = side.map_or(0.0, |s| s.1);
        let up = step(n[2], 0.2, 0.4) * (1.0 - w);
        let mut out = ([0.0; 4], [0.0; 2]);
        let mut put = |(c, r): ([f32; 4], [f32; 2]), w: f32| {
            out.0 = std::array::from_fn(|k| out.0[k] + c[k] * w);
            out.1 = std::array::from_fn(|k| out.1[k] + r[k] * w);
        };
        if let Some((s, w)) = side {
            put(s.detail(p[1], p[2]), w);
        }
        if up > 0.0 {
            put(self.top.detail(p[0], p[1]), up);
        }
        out
    }
}

/// The bare metal round the engines, 0..1: above behind the painted skin's last joint (the 2016 plan view), the grey of
/// the sides and the belly reaching further aft (201, 232).
fn burnt(p: V, n: V, fit: &Fit) -> f32 {
    f(p[1] < if n[2] > -0.2 { -6.05 } else { -6.7 } && p[0].abs() < 1.45 && !on_fin(p, n, fit))
}

/// The skin's height (0.5 the plain skin), roughness and metal at a point.
pub fn surface(p: V, n: V, fit: &Fit) -> [f32; 3] {
    finish(p, SHEETS.details(p, n, fit).1, burnt(p, n, fit), fit)
}

/// [`surface`] from the drawings' relief at the point and its share of bare metal, `m`.
pub(crate) fn finish(p: V, [height, shine]: [f32; 2], m: f32, fit: &Fit) -> [f32; 3] {
    let slow = value_noise(p.map(|c| c / 0.6), 31) - 0.5 + 0.6 * (value_noise(p.map(|c| c / 0.2), 32) - 0.5);
    let streak = value_noise([p[0] / 0.045, p[1] / 0.7, p[2] / 0.045], 33) - 0.5;
    let mut rough = 0.58 + 0.10 * slow + 0.06 * streak - 0.8 * shine;
    if p[1] > fit.radome_y {
        rough -= 0.10;
    }
    rough += (0.45 + 0.15 * slow - rough) * m;
    [0.5 + height, rough.clamp(0.1, 1.0), 0.03 + 0.55 * m]
}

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
    c.map(|v| srgb_lin(v as f32 / 255.0))
}

fn srgb_lin(v: f32) -> f32 {
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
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

/// The grey's top on the fuselage's side (z) at station y: the nose's straight line at mid-height (201, 217, 232); on the
/// intake's side (`cowl`) level with the conformal tank's nose, then along the tank's shoulder (201); under the wing up
/// to the wing's root; under the fin's leading edge it drops to the middle of the boom's fairing (its vents half grey on
/// 232, 241) and reaches the stabilator 1.1 m aft (241), so behind that the fin's paint comes down to the stabilator.
fn demarcation(y: f32, cowl: bool) -> f32 {
    const LINE: [(f32, f32); 12] = [
        (-2.95, 0.39),
        (-2.6, 0.29),
        (-2.1, 0.235),
        (-1.5, 0.23),
        (0.0, 0.16),
        (1.6, 0.14),
        (2.8, 0.36),
        (3.6, 0.36),
        (4.2, 0.12),
        (5.1, 0.12),
        (5.3, -0.02),
        (6.3, -0.2),
    ];
    if !cowl && y > 1.0 {
        return 0.235;
    }
    let x = -y;
    if x <= LINE[0].0 {
        return LINE[0].1;
    }
    for w in LINE.windows(2) {
        let ((x0, z0), (x1, z1)) = (w[0], w[1]);
        if x <= x1 {
            return z0 + (z1 - z0) * (x - x0) / (x1 - x0);
        }
    }
    LINE[LINE.len() - 1].1
}

/// A line's coverage at distance d (m) from its centre: `half` the half width, antialiased over 4 mm.
pub(crate) fn line(d: f32, half: f32) -> f32 {
    clamp01((half + 0.002 - d.abs()) / 0.004)
}

/// Coverage of a rectangle's outline (a0..a1, b0..b1) in the (a, b) plane.
fn box_outline(a: f32, b: f32, a0: f32, a1: f32, b0: f32, b1: f32, half: f32) -> f32 {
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

pub(crate) fn panel_lines(p: V, at: &Place, fit: &Fit) -> f32 {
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
    burnt: Rgb,
    frame: Rgb,
}

static PAL: LazyLock<Palette> = LazyLock::new(|| Palette {
    camo: [lin(SAND), lin(TAN), lin(GREEN)],
    art: [lin(EAGLE), lin(TAN), lin(GREEN), lin(BLACK), lin(BADGE_DARK), lin(BADGE_GOLD)],
    under: lin(UNDER),
    radome: lin(RADOME),
    burnt: lin(BURNT),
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
    let mut out = plan(rows, cols, &pal.camo);
    let sheet = SHEETS.side(p, n);
    let cowl = ax > 0.72;
    let [sand, tan, green] = pal.camo;
    if let Some((s, w)) = sheet {
        let drawn = mix(&s.field(y + warp[0] * 0.05, z + warp[1] * 0.05), &[out, sand, tan, green]);
        out = lerp(out, drawn, w);
    }
    // Below the demarcation on the fuselage's sides, and every face looking down: grey, with the spray's soft edge.
    let fuselage = ax < 2.3 && y > -9.0;
    let dz = demarcation(y, cowl) + warp[0] * 0.03 - z;
    let mut grey = if (side || y > 4.6) && fuselage { clamp01(dz / 0.05 + 0.5) } else { 0.0 };
    grey = grey.max(clamp01((-n[2] - 0.30) / 0.12));
    // The wing pylons, under the wing's lower skin: grey as the wing's underside (241, 227); their sides, and every
    // face of their keel whatever its normal (FlightGear's right pylon has its keel's faces turned inside out).
    if (2.3..3.6).contains(&ax) && y > -5.8 && (side && z < 0.31 || z < 0.1) {
        grey = 1.0;
    }
    out = lerp(out, pal.under, grey);
    // The fins.
    let fin = on_fin(p, n, fit);
    let outer = fin && n[0] * x.signum() > 0.0;
    if fin && !outer {
        out = mix(&SHEETS.fin.field(y + warp[0] * 0.05, z + warp[1] * 0.05), &[tan, sand, tan, green]);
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
        let w = soft::<6>(&FIN_ART, (FIN_ART_Z0 - z) / FIN_STEP, (FIN_ART_Y0 - ya) / FIN_STEP, 1.8, 5.0);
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
    let wing = ax > 1.9 && n[2].abs() > 0.6 && !fin;
    let stab = y < -5.8 && ax > 1.9 && n[2].abs() > 0.6 && z < 0.2;
    let at = Place { fuselage, side: n[2].abs() < 0.7, fin, wing, stab };
    // The metal round the engines, in bands across it, sooty towards the nozzles.
    let bands = value_noise([0.0, y / 0.05, 0.0], 42) - 0.5 + 0.6 * (value_noise(p.map(|c| c / 0.25), 41) - 0.5);
    let bare = pal.burnt.map(|c| c * (1.0 + 0.5 * bands) * (1.0 - 0.45 * clamp01((-6.3 - y) / 0.7)));
    out = lerp(out, bare, burnt(p, n, fit));
    out = over(out, SHEETS.details(p, n, fit).0);
    // Underneath no photograph shows the joints: the inferred ones.
    let lines = if n[2] < -0.5 { panel_lines(p, &at, fit) } else { 0.0 };
    let grain = grain(p);
    weather(p, n, out.map(|c| c * grain), lines)
}

/// The drawings' colour `c` ([`Sheets::details`]) over the paint.
pub(crate) fn over(out: Rgb, c: [f32; 4]) -> Rgb {
    if c[3] <= 0.001 {
        return out;
    }
    lerp(out, [0, 1, 2].map(|k| srgb_lin(c[k] / c[3])), c[3].min(1.0))
}

/// The paint's grain: without it the game's BC1 blocks show their colour steps as pink and green patches.
pub(crate) fn grain(p: V) -> f32 {
    1.0 + 0.05 * (value_noise(p.map(|c| c / 0.035), 76) - 0.5) + 0.06 * (value_noise(p.map(|c| c / 0.012), 77) - 0.5)
}

/// How far behind the intake's raked lip (m, square to its plane) a point of this frame lies: the lip runs from y 4.12
/// at z 0.38 to y 2.52 at z -0.47.
pub(crate) fn behind_lip(y: f32, z: f32) -> f32 {
    (4.12 + (z - 0.38) * 1.882 - y) / 2.131
}

/// The share of the sky a wall `d` m behind the lip sees past the opposite wall, `w` m from it.
pub(crate) fn sky_open(d: f32, w: f32) -> f32 {
    (1.0 - d / d.hypot(w)) / 2.0
}

/// The light left on the body beside the air intake, 1 elsewhere: the game draws no sky occlusion there, so the paint
/// holds it, fading out up to the cowl's roof, down to its floor and forward of the raked lip ([`behind_lip`]). The
/// intake's own walls hold their shade in their material (raam.rs `DUCT`).
fn intake_light(p: V, n: V) -> f32 {
    let (ax, y, z) = (p[0].abs(), p[1], p[2]);
    if !(0.3..0.7).contains(&ax) || !(1.0..6.5).contains(&y) || !(-0.8..0.6).contains(&z) || n[0] * p[0].signum() <= 0.3
    {
        return 1.0;
    }
    let d = behind_lip(y, z);
    let fade = clamp01((0.6 - z) / 0.35) * clamp01((z + 0.65) / 0.3) * clamp01((d + 1.2) / 0.8);
    1.0 - (1.0 - sky_open(d, 0.9).powf(0.8).max(0.3)) * fade
}

/// The paint as 232 shows it after years of desert sun: panels of slightly different shade, a mottled fade, bleached
/// on the upper faces, grime in streaks running aft, soot behind the gun and on the aft fuselage round the nozzles,
/// and the panel lines (`lines`, their share) as dark grooves.
pub(crate) fn weather(p: V, n: V, mut out: Rgb, lines: f32) -> Rgb {
    let (x, y, z) = (p[0], p[1], p[2]);
    let ax = x.abs();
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
        assert!(radome[2] > radome[0] + 15 && radome[0] < 150, "the blue-grey radome: {radome:?}");
        // The fin art keeps its place on the model's fin (232: brown between the leading edge and the beak, the
        // eagle's feathers reaching the trailing edge), at 12 % and 85 % of the chord, 1.7 m up.
        let fin = |c: f32| {
            let (le, te) = (FIT.fin.le(1.7), FIT.fin.te(1.7));
            srgb(colour([-FIT.fin_x, le - c * (le - te), 1.7], left, &FIT))
        };
        let (front, back) = (fin(0.12), fin(0.85));
        assert!(front[1] < 165 && front[0] > front[2] + 30, "brown ahead of the beak: {front:?}");
        assert!(back.iter().all(|&c| c > 170), "the eagle's feathers by the trailing edge: {back:?}");
        // The sides (232 and 201 left, 201 right): the course of the pattern, grey under the nose's line.
        let camo = |p: V, n: V| {
            let c = colour(p, n, &FIT);
            let d = |q: Rgb| (0..3).map(|t| (c[t] - q[t]).powi(2)).sum::<f32>();
            (0..3).min_by(|&a, &b| d(PAL.camo[a]).total_cmp(&d(PAL.camo[b]))).unwrap()
        };
        let right = [1.0, 0.0, 0.0];
        assert_eq!(camo([-0.6, 7.5, 0.35], left), 1, "tan on the left behind the radome");
        assert_eq!(camo([-0.6, 5.3, 0.7], left), 0, "sand on the left under the canopy");
        assert_eq!(camo([-0.6, 4.2, 0.5], left), 2, "green on the left under the rear cockpit");
        assert_eq!(camo([0.6, 6.7, 0.4], right), 1, "tan on the right round the roundel");
        assert_eq!(camo([0.6, 7.75, 0.4], right), 0, "sand on the right behind the radome");
        for x in [-0.6, 0.6] {
            let low = srgb(colour([x, 5.7, 0.12], [x.signum(), 0.0, 0.0], &FIT));
            assert!(is_grey(low), "grey under the nose's line: {low:?}");
        }
        // The drawings land: the black of STEP's line, a joint cut in the relief, the engines' bare metal.
        let line = srgb(colour([-0.62, 4.975, 0.68], left, &FIT));
        assert!(line.iter().all(|&c| c < 90), "the boarding step's line: {line:?}");
        assert!(surface([-0.62, 8.08, 0.1], left, &FIT)[0] < 0.4, "the radome's joint");
        assert!(surface([0.7, -6.5, 0.5], [0.0, 0.0, 1.0], &FIT)[2] > 0.4, "metal round the engines");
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
    fn the_body_beside_the_intake_is_shaded() {
        let out = [-1.0, 0.0, 0.0];
        assert!(intake_light([-0.62, 3.9, 0.0], out) < 0.8, "the body beside the lip");
        assert!(intake_light([-0.62, 5.8, 0.2], out) > 0.95, "the body well ahead");
        assert!(intake_light([-0.6, 4.4, 0.59], out) > 0.95, "no edge along the roof's height");
        for p in [[-1.55, 3.0, 0.2], [-0.74, 2.6, -0.2], [-0.5, 3.5, 0.9], [-0.6, -5.0, 0.0]] {
            assert_eq!(
                intake_light(p, out),
                1.0,
                "the cowl's outside, the splitter plate, the body above, the tail: {p:?}"
            );
        }
    }

    #[test]
    fn noise_is_smooth_and_in_range() {
        let a = value_noise([0.3, 1.2, -4.0], 7);
        let b = value_noise([0.301, 1.2, -4.0], 7);
        assert!((0.0..1.0).contains(&a) && (a - b).abs() < 0.01);
    }
}
