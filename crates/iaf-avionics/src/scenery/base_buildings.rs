//! The buildings of Modern IAF's airbases (modern-iaf/docs/base-furniture.md §5): walls with windows and doors, flat
//! roofs behind a parapet and pitched ones with eaves, in the towns' mesh format, so the towns' material draws them
//! (scenery.gdshader, scenery_detailed.gdshader) with its wall textures and its windows lit at night. OpenStreetMap
//! gives a footprint and at most a tag: what a building is, its height and its colours are inferred from its size and
//! shape and its place's seed, so the same building always looks the same. They are drawn only: weapons and the
//! collision do not know them (they are not in `Scenery`).

use super::{Builder, GABLED, Mesh, OPEN_STREET, PARAPET, PARAPET_INSIDE, ROOF_TILE};
use crate::Vec3;

/// The shaders' window grid (m): a window in the middle of each bay of each level.
const BAY_M: f64 = 3.2;
const LEVEL_M: f64 = 3.0;
/// The wall textures' height at a building's foot (m, whole levels): the towns' shaders darken a street's lowest 12 m,
/// and a base's low buildings stand in the open.
const FOOT: f64 = 3.0 * LEVEL_M;
/// The wall materials (iaf_tools::thirdparty::SCENERY_WALLS): plaster, concrete, corrugated sheet (no windows, and its
/// own colour: doors and trim too).
const PLASTER: u8 = 0;
const CONCRETE: u8 = 2;
const SHEET: u8 = 3;
/// A sheet roof's colour alpha: the shaders keep the given colour (as a dome's).
const SHEET_ROOF: f32 = 1.0;
/// `Builder::height` on a wall with no parapet line at its top.
const NO_LINE: f32 = 999.0;
/// Texture heights (m) of a level's window band and of a stretch between two bands.
const BAND: [f64; 2] = [FOOT + 0.75, FOOT + 2.55];
const BLANK: [f64; 2] = [FOOT - 0.5, FOOT - 0.1];
/// A hangar (m, inferred; base_furniture.gd's ridge light stands on it).
const HANGAR_EAVES: f64 = 10.0;
const HANGAR_RIDGE: f64 = 13.0;

type Rgb = [u8; 3];
/// Sun-bleached paints (sRGB, inferred): sheet walls, sheet roofs, flat roofs, tiles, steel doors, trim.
const SHEET_WALLS: [Rgb; 4] = [[206, 196, 172], [188, 184, 172], [176, 180, 178], [198, 182, 150]];
const SHEET_ROOFS: [Rgb; 4] = [[186, 184, 176], [172, 164, 148], [160, 164, 164], [178, 160, 134]];
const FLAT_ROOFS: [Rgb; 4] = [[164, 158, 146], [146, 142, 134], [176, 166, 146], [132, 128, 120]];
const TILES: [Rgb; 3] = [[166, 108, 82], [152, 100, 78], [172, 122, 96]];
const DOORS: [Rgb; 4] = [[96, 108, 116], [104, 112, 92], [128, 120, 106], [84, 96, 110]];
const TRIM: Rgb = [150, 146, 136];
/// The street colour that gives a plaster wall the palette's weathered greys and beiges (palette_ring).
const PLASTER_RING: Rgb = [112, 105, 95];
const DARK: Rgb = [70, 72, 74];

/// What a footprint is taken for.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Use {
    /// A guard room, a store, a transformer room.
    Hut,
    /// A long one-storey hut under a pitched roof: living quarters, a squadron's rooms.
    Barrack,
    /// Offices, a mess, quarters: flat-roofed, of so many storeys.
    Block(u8),
    /// A sheet-metal hall with roller doors and a band of high windows.
    Workshop,
    /// A large sheet-metal hall with tall doors.
    Store,
    /// A family house (OpenStreetMap's `house`).
    House,
    /// A garage (OpenStreetMap's `garage`).
    Garage,
    /// A roof on posts (OpenStreetMap's `roof`).
    Canopy,
    /// An aircraft hangar, its door toward the row's heading.
    Hangar,
    /// A control tower, of the base's own shape.
    Tower(&'static Tower),
}

/// A base's control tower (m; estimated by eye from the photo of the real one, modern-iaf/docs/base-furniture.md §5):
/// a low building, a shaft with windows or none, a gallery round their top and a glass cab leaning out under
/// its roof.
#[derive(Debug, PartialEq)]
pub struct Tower {
    /// The furniture row's `tag`.
    tag: &'static str,
    /// The low building: its middle and size along and across, and its height.
    annex: [f64; 5],
    /// The shaft's half length and width, its cut corners, its height.
    shaft: [f64; 4],
    /// The foot of each row of windows in the shaft, their height, and how many on each side.
    windows: &'static [f64],
    window: [f64; 2],
    /// The gallery: half its width, its cut corners, its foot and top; the shaft widens to it over `flare` m below.
    gallery: [f64; 4],
    flare: f64,
    /// The cab: half its width at the foot and under the roof, its cut corners, the height under the roof, the top.
    cab: [f64; 5],
    /// The mast on the roof (m).
    mast: f64,
    wall: Rgb,
    band: Rgb,
    glass: Rgb,
}

static TOWERS: [Tower; 3] = [
    Tower {
        tag: "hatzerim",
        annex: [-1.0, 5.0, 12.0, 14.0, 3.6],
        shaft: [3.0, 3.0, 0.0, 8.7],
        windows: &[1.5, 7.3],
        window: [1.1, 3.0],
        gallery: [3.8, 0.0, 8.7, 10.2],
        flare: 0.0,
        cab: [3.1, 3.5, 0.5, 13.2, 13.9],
        mast: 7.0,
        wall: [204, 184, 150],
        band: [196, 176, 142],
        glass: [40, 52, 54],
    },
    Tower {
        tag: "ramat_david",
        annex: [-1.5, 0.0, 17.0, 12.0, 3.6],
        shaft: [2.7, 2.7, 1.1, 13.4],
        windows: &[],
        window: [0.0, 0.0],
        gallery: [4.5, 2.4, 13.4, 16.6],
        flare: 1.6,
        cab: [3.5, 4.1, 2.0, 19.9, 21.2],
        mast: 5.0,
        wall: [190, 168, 134],
        band: [134, 138, 144],
        glass: [28, 74, 68],
    },
    Tower {
        tag: "tel_nof",
        annex: [0.0; 5],
        shaft: [4.4, 4.4, 0.0, 15.6],
        windows: &[3.6, 6.6, 9.6, 13.0],
        window: [1.1, 4.0],
        gallery: [4.7, 0.0, 15.6, 16.0],
        flare: 0.0,
        cab: [3.6, 4.1, 1.4, 19.8, 21.2],
        mast: 9.0,
        wall: [150, 134, 106],
        band: [172, 160, 134],
        glass: [34, 42, 44],
    },
];

/// The tower of the row's `tag`; the first one's shape without a known tag.
fn tower(tag: &str) -> &'static Tower {
    TOWERS.iter().find(|t| t.tag == tag).unwrap_or(&TOWERS[0])
}

/// The height of the top of the tower `tag`, its mast included (m; its obstruction light).
pub fn tower_top(tag: &str) -> f64 {
    let t = tower(tag);
    t.cab[4] + t.mast
}

/// The rectangle of half length and width `h` round the middle, its corners cut by `cut`.
fn rect(h: [f64; 2], cut: f64) -> Vec<[f64; 2]> {
    let [l, w] = h;
    if cut == 0.0 {
        return vec![[l, -w], [l, w], [-l, w], [-l, -w]];
    }
    let (a, b) = (l - cut, w - cut);
    vec![[l, -b], [l, b], [a, w], [-a, w], [-l, b], [-l, -b], [-a, -w], [a, -w]]
}

/// One building: its middle (world X / Y), the ground's height there, and its long side's direction and size.
#[derive(Clone, Copy, Debug)]
pub struct Site {
    pub of: Use,
    at: [f64; 2],
    ground: f64,
    /// Unit vectors along and across.
    u: [f64; 2],
    v: [f64; 2],
    /// Length and width (m).
    pub size: [f64; 2],
    seed: u32,
}

/// A number from a place (decimetres) that differs for neighbours.
fn seed(at: [f64; 2]) -> u32 {
    let k = |x: f64| (x * 10.0).round() as i64 as u32;
    let mut h = k(at[0]).wrapping_mul(0x9E37_79B1) ^ k(at[1]).wrapping_mul(0x85EB_CA77);
    h = (h ^ (h >> 15)).wrapping_mul(0xC2B2_AE3D);
    h ^ (h >> 13)
}

/// What a `size` [length, width] footprint is (inferred: the sizes of such buildings), its seed choosing between likes.
fn use_of(kind: &str, size: [f64; 2], seed: u32) -> Use {
    let [l, w] = size;
    let area = l * w;
    let one_in = |n: u32| (seed >> 8).is_multiple_of(n);
    match kind {
        "hangar" => Use::Hangar,
        _ if kind.starts_with("tower") => Use::Tower(tower(kind.trim_start_matches("tower").trim())),
        "building house" => Use::House,
        "building garage" => Use::Garage,
        "building roof" => Use::Canopy,
        _ if area <= 60.0 => Use::Hut,
        _ if w <= 10.0 && l >= 2.0 * w => Use::Barrack,
        _ if area >= 900.0 && w >= 16.0 => Use::Store,
        _ if l >= 3.0 * w => Use::Block(if one_in(3) { 3 } else { 2 }),
        _ if area >= 400.0 && !one_in(3) => Use::Workshop,
        _ if area >= 250.0 && w >= 12.0 && one_in(3) => Use::Workshop,
        _ => Use::Block(if area >= 150.0 && one_in(2) { 2 } else { 1 }),
    }
}

impl Site {
    /// `kind`: the furniture row's kind and OpenStreetMap tag; `heading`: grid degrees; `size`: along it and across (m).
    pub fn new(kind: &str, at: [f64; 2], ground: f64, heading: f64, size: [f64; 2]) -> Site {
        let (s, c) = heading.to_radians().sin_cos();
        let (mut u, mut v, mut size) = ([s, c], [c, -s], size);
        if size[1] > size[0] && kind != "hangar" && !kind.starts_with("tower") {
            (u, v, size) = (v, [-u[0], -u[1]], [size[1], size[0]]);
        }
        let seed = seed(at);
        Site { of: use_of(kind, size, seed), at, ground, u, v, size, seed }
    }

    /// The world point `a` metres along and `c` across.
    fn p(&self, a: f64, c: f64) -> [f64; 2] {
        [self.at[0] + self.u[0] * a + self.v[0] * c, self.at[1] + self.u[1] * a + self.v[1] * c]
    }

    fn pick<T: Copy>(&self, from: &[T], shift: u32) -> T {
        from[(self.seed >> shift) as usize % from.len()]
    }
}

fn paint(c: Rgb, a: f32) -> [f32; 4] {
    let [r, g, b] = c.map(|v| f32::from(v) / 255.0);
    [r, g, b, a]
}

fn wall(c: Rgb, material: u8) -> [f32; 4] {
    paint(c, f32::from(material) / 255.0)
}

/// A side of a building: across the length (`Right`, `Left`: the long sides) or at an end.
#[derive(Clone, Copy)]
enum Side {
    Right,
    Left,
    Front,
    Back,
}

const SIDES: [Side; 4] = [Side::Right, Side::Left, Side::Front, Side::Back];

struct Draw<'a> {
    b: Builder<'a>,
    s: Site,
    base: f64,
    detailed: bool,
}

impl Draw<'_> {
    /// The scene point `a` along, `c` across, `z` above the building's base.
    fn at(&self, a: f64, c: f64, z: f64) -> [f32; 3] {
        let [x, y] = self.s.p(a, c);
        self.b.at(x, y, self.base + z)
    }

    /// The scene direction of `a` along, `c` across, `up`.
    fn dir(&self, a: f64, c: f64, up: f64) -> [f32; 3] {
        let (u, v) = (self.s.u, self.s.v);
        [(u[0] * a + v[0] * c) as f32, up as f32, -(u[1] * a + v[1] * c) as f32]
    }

    /// A side's outward direction (along, across) and its length.
    fn side(&self, side: Side) -> ([f64; 2], f64) {
        let [l, w] = self.s.size;
        match side {
            Side::Right => ([0.0, 1.0], l),
            Side::Left => ([0.0, -1.0], l),
            Side::Front => ([1.0, 0.0], w),
            Side::Back => ([-1.0, 0.0], w),
        }
    }

    /// A rectangle parallel to `side`, `out` metres before it, from `t0` to `t1` along it (from its middle) and `z0`
    /// to `z1` up; `uv`: its texture metres along and up, `n`: 1 facing out, −1 in.
    fn panel(&mut self, side: Side, out: f64, t: [f64; 2], z: [f64; 2], [u, v]: [[f64; 2]; 2], n: f64) {
        let ([oa, oc], _) = self.side(side);
        let half = if oa == 0.0 { self.s.size[1] } else { self.s.size[0] } / 2.0;
        let d = half + out;
        let p = |s: &Self, t: f64, z: f64| s.at(oa * d - oc * t, oc * d + oa * t, z);
        let q = [p(self, t[0], z[0]), p(self, t[1], z[0]), p(self, t[1], z[1]), p(self, t[0], z[1])];
        let uv = [[u[0], v[0]], [u[1], v[0]], [u[1], v[1]], [u[0], v[1]]].map(|c| c.map(|x| x as f32));
        let street = if n > 0.0 { OPEN_STREET } else { PARAPET_INSIDE };
        let n = self.dir(oa * n, oc * n, 0.0);
        self.b.face_street(&q, &uv, n, false, street);
    }

    /// The four walls to `top`, each side a whole number of window bays.
    fn walls(&mut self, top: f64) {
        for (k, side) in SIDES.into_iter().enumerate() {
            let len = self.side(side).1;
            // Each side's own bays, so its lit windows differ from the others'.
            let u0 = k as f64 * 64.0 * BAY_M;
            let u = [u0, u0 + (len / BAY_M).round().max(1.0) * BAY_M];
            self.panel(side, 0.0, [-len / 2.0, len / 2.0], [0.0, top], [u, [FOOT, FOOT + top]], 1.0);
        }
    }

    /// A flat roof (or a floor facing down) over `a` × `c` at `z`.
    fn slab(&mut self, a: [f64; 2], c: [f64; 2], z: f64) {
        let q = [(a[0], c[0]), (a[1], c[0]), (a[1], c[1]), (a[0], c[1])];
        let v = q.map(|(a, c)| self.at(a, c, z));
        let k = if self.detailed { 1.0 } else { ROOF_TILE };
        let uv = q.map(|(a, c)| [(a / k) as f32, (c / k) as f32]);
        self.b.face(&v, &uv, [0.0, 1.0, 0.0], true);
    }

    /// A plain box in one paint, its top closed: trim, posts, roof plant.
    fn block(&mut self, a: [f64; 2], c: [f64; 2], z: [f64; 2], colour: Rgb) {
        let (keep, height) = (self.b.wall, self.b.height);
        (self.b.wall, self.b.height) = (wall(colour, SHEET), NO_LINE);
        let sides = [
            ([(a[0], c[1]), (a[1], c[1])], [0.0, 1.0]),
            ([(a[0], c[0]), (a[1], c[0])], [0.0, -1.0]),
            ([(a[1], c[0]), (a[1], c[1])], [1.0, 0.0]),
            ([(a[0], c[0]), (a[0], c[1])], [-1.0, 0.0]),
        ];
        for ([p, q], n) in sides {
            let v =
                [self.at(p.0, p.1, z[0]), self.at(q.0, q.1, z[0]), self.at(q.0, q.1, z[1]), self.at(p.0, p.1, z[1])];
            let len = (q.0 - p.0 + q.1 - p.1) as f32;
            // The texture from 10 m up: clear of the walls' dark foot.
            let (z0, z1) = (10.0, (10.0 + z[1] - z[0]) as f32);
            let n = self.dir(n[0], n[1], 0.0);
            self.b.face_street(&v, &[[0.0, z0], [len, z0], [len, z1], [0.0, z1]], n, false, OPEN_STREET);
        }
        for (z, up) in [(z[1], 1.0), (z[0], -1.0)] {
            let v = [self.at(a[0], c[0], z), self.at(a[1], c[0], z), self.at(a[1], c[1], z), self.at(a[0], c[1], z)];
            self.b.face_street(&v, &[[0.0, 10.0]; 4], [0.0, up, 0.0], false, OPEN_STREET);
        }
        (self.b.wall, self.b.height) = (keep, height);
    }

    /// `block` before `side`: from `t` − `w` / 2 to + `w` / 2 along it, `out` metres deep, `z` up.
    fn block_on(&mut self, side: Side, t: f64, w: f64, out: f64, z: [f64; 2], colour: Rgb) {
        let ([oa, oc], _) = self.side(side);
        let half = if oa == 0.0 { self.s.size[1] } else { self.s.size[0] } / 2.0;
        let sorted = |a: f64, b: f64| [a.min(b), a.max(b)];
        let (deep, wide) = (half + out, [t - w / 2.0, t + w / 2.0]);
        if oa == 0.0 {
            self.block(sorted(-oc * wide[0], -oc * wide[1]), sorted(oc * half, oc * deep), z, colour);
        } else {
            self.block(sorted(oa * half, oa * deep), sorted(oa * wide[0], oa * wide[1]), z, colour);
        }
    }

    /// A door `w` × `h` at `t` along `side`, on the ground there, its lintel over it.
    fn door(&mut self, side: Side, t: f64, w: f64, h: f64, colour: Rgb, ground: &dyn Fn(Vec3) -> Option<f64>) {
        let ([oa, oc], _) = self.side(side);
        let half = if oa == 0.0 { self.s.size[1] } else { self.s.size[0] } / 2.0;
        let [x, y] = self.s.p(oa * half - oc * t, oc * half + oa * t);
        let z = ground(Vec3::new(x, y, 0.0)).map_or(0.0, |g| (g - self.base).clamp(0.0, 1.0));
        let (keep, height) = (self.b.wall, self.b.height);
        (self.b.wall, self.b.height) = (wall(colour, SHEET), NO_LINE);
        self.panel(side, 0.06, [t - w / 2.0, t + w / 2.0], [z, z + h], [[0.0, w], [10.0, 10.0 + h]], 1.0);
        (self.b.wall, self.b.height) = (keep, height);
        let deep = if w > 2.5 { 0.3 } else { 0.9 };
        self.block_on(side, t, w + 0.5, deep, [z + h, z + h + 0.18], TRIM);
    }

    /// Two slopes, the ridge along the length, `over` metres past the walls, with their fascias and soffits; the gable
    /// ends close the walls.
    fn pitched(&mut self, eaves: f64, rise: f64, over: f64) {
        const THICK: f64 = 0.16;
        let [l, w] = self.s.size.map(|x| x / 2.0);
        let slope = rise / w;
        let (la, lc, low) = (l + over, w + over, eaves - over * slope);
        let k = if self.detailed { 1.0 } else { ROOF_TILE };
        let height = self.b.height;
        self.b.height = NO_LINE;
        for side in [Side::Front, Side::Back] {
            let ([oa, _], _) = self.side(side);
            let v = [self.at(oa * l, -w, eaves), self.at(oa * l, w, eaves), self.at(oa * l, 0.0, eaves + rise)];
            let uv = [[0.0, BLANK[0]], [2.0 * w, BLANK[0]], [w, BLANK[1]]].map(|c| c.map(|x| x as f32));
            let n = self.dir(oa, 0.0, 0.0);
            self.b.face_street(&v, &uv, n, false, OPEN_STREET);
        }
        let keep = self.b.wall;
        self.b.wall = wall(TRIM, SHEET);
        for s in [-1.0, 1.0] {
            let p = |d: &Self, a: f64, c: f64, dz: f64| d.at(a, s * c, if c == 0.0 { eaves + rise } else { low } + dz);
            let n = self.dir(0.0, s * slope, 1.0);
            let q = [(-la, lc), (la, lc), (la, 0.0), (-la, 0.0)];
            let uv = q.map(|(a, c)| [(a / k) as f32, (s * c / k) as f32]);
            self.b.face(&q.map(|(a, c)| p(self, a, c, THICK)), &uv, n, true);
            let under = q.map(|(a, c)| p(self, a, c, 0.0));
            self.b.face_street(&under, &[[0.0, 10.0]; 4], n.map(|x| -x), false, OPEN_STREET);
            let edge = [p(self, -la, lc, 0.0), p(self, la, lc, 0.0), p(self, la, lc, THICK), p(self, -la, lc, THICK)];
            let out = self.dir(0.0, s, 0.0);
            self.b.face_street(&edge, &[[0.0, 10.0]; 4], out, false, OPEN_STREET);
            for e in [-1.0, 1.0] {
                let a = e * la;
                let verge = [p(self, a, lc, 0.0), p(self, a, 0.0, 0.0), p(self, a, 0.0, THICK), p(self, a, lc, THICK)];
                let out = self.dir(e, 0.0, 0.0);
                self.b.face_street(&verge, &[[0.0, 10.0]; 4], out, false, OPEN_STREET);
            }
        }
        (self.b.wall, self.b.height) = (keep, height);
    }

    /// Walls to `top` with a flat roof behind their parapet.
    fn flat(&mut self, top: f64) {
        let (deck, [l, w]) = (top - f64::from(PARAPET), self.s.size);
        self.b.height = (FOOT + top) as f32;
        self.walls(top);
        for side in SIDES {
            let len = self.side(side).1;
            let t = [-len / 2.0, len / 2.0];
            let v = [FOOT + deck, FOOT + top];
            self.panel(side, 0.0, t, [deck, top], [[0.0, len], v], -1.0);
        }
        self.slab([-l / 2.0, l / 2.0], [-w / 2.0, w / 2.0], deck);
    }

    /// A band of high windows `down` metres under `eaves` on the long sides.
    fn high_windows(&mut self, eaves: f64, down: f64) {
        let (keep, height) = (self.b.wall, self.b.height);
        (self.b.wall, self.b.height) = (wall(TRIM, CONCRETE), NO_LINE);
        let h = BAND[1] - BAND[0];
        for (k, side) in [Side::Right, Side::Left].into_iter().enumerate() {
            let len = self.side(side).1 - 1.0;
            let u0 = k as f64 * 64.0 * BAY_M;
            let u = [u0, u0 + (len / BAY_M).round() * BAY_M];
            let z = [eaves - down - h, eaves - down];
            self.panel(side, 0.04, [-len / 2.0, len / 2.0], z, [u, BAND], 1.0);
        }
        (self.b.wall, self.b.height) = (keep, height);
    }

    fn build(&mut self, ground: &dyn Fn(Vec3) -> Option<f64>) {
        let s = self.s;
        let [l, w] = s.size;
        let long = if s.seed & 1 == 0 { Side::Right } else { Side::Left };
        let steel = s.pick(&DOORS, 3);
        let masonry = if (s.seed >> 5).is_multiple_of(3) { CONCRETE } else { PLASTER };
        self.b.wall = wall(PLASTER_RING, masonry);
        self.b.roof = wall(s.pick(&FLAT_ROOFS, 7), masonry);
        // Between two windows: a bay's edge near `t` along a wall `len` long.
        let jamb = |t: f64, len: f64| {
            let bay = len / (len / BAY_M).round().max(1.0);
            (((t + len / 2.0) / bay).round() * bay - len / 2.0).clamp(1.0 - len / 2.0, len / 2.0 - 1.0)
        };
        match s.of {
            Use::Hut | Use::Garage => {
                let garage = s.of == Use::Garage;
                let sheet = garage || (s.seed >> 9).is_multiple_of(3);
                if sheet {
                    self.b.wall = wall(s.pick(&SHEET_WALLS, 11), SHEET);
                    self.b.roof = paint(s.pick(&SHEET_ROOFS, 13), SHEET_ROOF);
                    self.walls(2.7);
                    self.pitched(2.7, w * 0.12, 0.25);
                } else {
                    self.flat(3.7);
                }
                if garage {
                    self.door(Side::Front, 0.0, (w - 1.0).min(3.0), 2.3, steel, ground);
                } else {
                    self.door(long, jamb(0.0, l), 1.0, 2.1, steel, ground);
                }
            }
            Use::Barrack | Use::House => {
                let eaves = 3.2;
                self.b.roof = if s.of == Use::House || (s.seed >> 9).is_multiple_of(3) {
                    paint(s.pick(&TILES, 13), GABLED)
                } else {
                    paint(s.pick(&SHEET_ROOFS, 13), SHEET_ROOF)
                };
                self.b.height = NO_LINE;
                self.walls(eaves);
                self.pitched(eaves, w * 0.5 * 0.42, 0.5);
                // A door for each few rooms, on the one long side.
                let n = if s.of == Use::House { 1.0 } else { (l / 9.0).round().max(1.0) };
                for k in 0..n as u32 {
                    let t = ((f64::from(k) + 0.5) / n - 0.5) * l;
                    self.door(long, jamb(t, l), 1.0, 2.1, steel, ground);
                }
            }
            Use::Block(levels) => {
                let top = f64::from(levels) * LEVEL_M + f64::from(PARAPET);
                self.flat(top);
                self.door(long, jamb(0.0, l), 1.3, 2.2, steel, ground);
                self.block_on(long, jamb(0.0, l), 3.4, 1.8, [2.6, 2.8], TRIM);
                self.door(Side::Front, jamb(0.0, w), 1.0, 2.1, steel, ground);
                self.roof_plant(top - f64::from(PARAPET), levels);
            }
            Use::Workshop | Use::Store => {
                let store = s.of == Use::Store;
                let eaves = if store { 7.5 } else { 5.6 };
                self.b.wall = wall(s.pick(&SHEET_WALLS, 11), SHEET);
                self.b.roof = paint(s.pick(&SHEET_ROOFS, 13), SHEET_ROOF);
                self.walls(eaves);
                self.pitched(eaves, (w * 0.09).min(3.5), 0.4);
                self.high_windows(eaves, 0.35);
                let (dw, dh, every) = if store { (4.6, 4.8, 14.0) } else { (3.8, 3.3, 8.0) };
                let n = (l / every).floor().max(1.0);
                for k in 0..n as u32 {
                    self.door(long, ((f64::from(k) + 0.5) / n - 0.5) * l, dw, dh, steel, ground);
                }
                self.door(Side::Front, 0.0, dw, dh, steel, ground);
                self.door(Side::Front, w / 2.0 - 1.6, 1.0, 2.1, DARK, ground);
            }
            Use::Canopy => {
                self.b.roof = paint(s.pick(&SHEET_ROOFS, 13), SHEET_ROOF);
                self.block([-l / 2.0, l / 2.0], [-w / 2.0, w / 2.0], [4.0, 4.25], TRIM);
                self.slab([-l / 2.0, l / 2.0], [-w / 2.0, w / 2.0], 4.27);
                let n = (l / 6.0).ceil().max(1.0);
                for k in 0..=n as u32 {
                    let a = (f64::from(k) / n - 0.5) * (l - 0.6);
                    for c in [-w / 2.0 + 0.4, w / 2.0 - 0.4] {
                        self.block([a - 0.1, a + 0.1], [c - 0.1, c + 0.1], [0.0, 4.0], DARK);
                    }
                }
            }
            Use::Hangar => {
                self.b.wall = wall(s.pick(&SHEET_WALLS, 11), SHEET);
                self.b.roof = paint(s.pick(&SHEET_ROOFS, 13), SHEET_ROOF);
                self.walls(HANGAR_EAVES);
                self.pitched(HANGAR_EAVES, HANGAR_RIDGE - HANGAR_EAVES, 0.4);
                self.high_windows(HANGAR_EAVES, 0.8);
                // The front's sliding leaves on two rails under their beam, every other one behind its neighbour.
                let (dw, dh) = (w * 0.84, HANGAR_EAVES * 0.8);
                let n = (dw / 5.0).round().max(2.0);
                for k in 0..n as u32 {
                    let t = ((f64::from(k) + 0.5) / n - 0.5) * dw;
                    let deep = if k % 2 == 0 { 0.45 } else { 0.2 };
                    self.block_on(Side::Front, t, dw / n, deep, [0.0, dh], steel);
                }
                self.block_on(Side::Front, 0.0, dw + 1.0, 0.7, [dh, dh + 0.6], TRIM);
                self.door(Side::Back, 0.0, 1.0, 2.1, DARK, ground);
                self.door(long, l * 0.3, 1.0, 2.1, DARK, ground);
            }
            Use::Tower(t) => self.tower(t),
        }
    }

    /// A smooth face in one paint: no wall texture (one point of it) and no windows.
    fn plain(&mut self, v: &[[f32; 3]], n: [f32; 3], colour: Rgb) {
        let (keep, height) = (self.b.wall, self.b.height);
        (self.b.wall, self.b.height) = (wall(colour, SHEET), NO_LINE);
        self.b.face_street(v, &[[0.0, 10.0]; 4][..v.len()], n, false, OPEN_STREET);
        (self.b.wall, self.b.height) = (keep, height);
    }

    /// The sides between the rings `lo` at `z[0]` and `hi` at `z[1]` (as many corners, counter-clockwise), their middle
    /// at `at` along and across; `inset`: each side only between these shares of its length and height.
    fn sides(&mut self, at: [f64; 2], [lo, hi]: [&[[f64; 2]]; 2], z: [f64; 2], inset: [f64; 4], out: f64, colour: Rgb) {
        for k in 0..lo.len() {
            let j = (k + 1) % lo.len();
            let ([a, b], [c, d]) = ([lo[k], lo[j]], [hi[k], hi[j]]);
            let edge = [b[0] - a[0], b[1] - a[1]];
            let len = edge[0].hypot(edge[1]);
            let n = [edge[1] / len, -edge[0] / len];
            // How far the side leans out over its height.
            let lean = ((c[0] - a[0]) * n[0] + (c[1] - a[1]) * n[1]) / (z[1] - z[0]);
            let p = |s: &Self, u: f64, t: f64| {
                let q = |k: usize| {
                    let (l, h) = (a[k] + (b[k] - a[k]) * u, c[k] + (d[k] - c[k]) * u);
                    at[k] + l + (h - l) * t + n[k] * out
                };
                s.at(q(0), q(1), z[0] + (z[1] - z[0]) * t)
            };
            let [u0, u1, t0, t1] = inset;
            let v = [p(self, u0, t0), p(self, u1, t0), p(self, u1, t1), p(self, u0, t1)];
            let n = self.dir(n[0], n[1], -lean);
            self.plain(&v, n, colour);
        }
    }

    /// The flat top (`up` 1) or underside (−1) of a ring at `z`.
    fn cap(&mut self, at: [f64; 2], ring: &[[f64; 2]], z: f64, up: f32, colour: Rgb) {
        let v: Vec<[f32; 3]> = ring.iter().map(|p| self.at(at[0] + p[0], at[1] + p[1], z)).collect();
        for k in 1..v.len() - 1 {
            self.plain(&[v[0], v[k], v[k + 1]], [0.0, up, 0.0], colour);
        }
    }

    /// The control tower `t`, its middle the row's place.
    fn tower(&mut self, t: &Tower) {
        const ALL: [f64; 4] = [0.0, 1.0, 0.0, 1.0];
        const RED: Rgb = [176, 58, 40];
        const WHITE: Rgb = [222, 220, 212];
        let [aa, ac, al, aw, ah] = t.annex;
        if ah > 0.0 {
            let foot = rect([al / 2.0, aw / 2.0], 0.0);
            self.sides([aa, ac], [&foot, &foot], [0.0, ah], ALL, 0.0, t.wall);
            self.cap([aa, ac], &foot, ah, 1.0, TRIM);
            let brow = rect([al / 2.0 + 0.25, aw / 2.0 + 0.25], 0.0);
            self.sides([aa, ac], [&brow, &brow], [ah - 0.35, ah], ALL, 0.0, t.band);
            self.cap([aa, ac], &brow, ah - 0.35, -1.0, t.band);
            let n = (al / 3.0) as u32;
            for k in 0..n {
                let u = (f64::from(k) + 0.5) / f64::from(n);
                let w = 0.55 / al;
                self.sides([aa, ac], [&foot, &foot], [0.0, ah], [u - w, u + w, 1.2 / ah, 2.3 / ah], 0.03, t.glass);
            }
        }
        // The shaft, from the ground, to the gallery.
        let [sl, sw, cut, top] = t.shaft;
        let foot = rect([sl, sw], cut);
        self.sides([0.0; 2], [&foot, &foot], [0.0, top - t.flare], ALL, 0.0, t.wall);
        for &z in t.windows {
            let [h, n] = t.window;
            for k in 0..n as u32 {
                let u = (f64::from(k) + 0.5) / n;
                // The top row of windows is a ribbon, the others stand apart.
                let w = if z + 4.0 > top { 0.45 / n } else { 0.25 / n };
                self.sides([0.0; 2], [&foot, &foot], [z, z + h], [u - w, u + w, 0.0, 1.0], 0.03, t.glass);
            }
        }
        let [gr, gcut, g0, g1] = t.gallery;
        let gallery = rect([gr, gr], gcut);
        if t.flare > 0.0 {
            self.sides([0.0; 2], [&foot, &gallery], [top - t.flare, g0], ALL, 0.0, t.wall);
        }
        self.cap([0.0; 2], &gallery, g0, -1.0, t.wall);
        self.sides([0.0; 2], [&gallery, &gallery], [g0, g1], ALL, 0.0, t.band);
        self.cap([0.0; 2], &gallery, g1, 1.0, t.band);
        // The cab: a sill, the glass between its posts, the roof's band over it.
        let [c0, c1, ccut, c_top, roof] = t.cab;
        let (lo, hi) = (rect([c0, c0], ccut * c0 / c1), rect([c1, c1], ccut));
        self.sides([0.0; 2], [&lo, &hi], [g1, c_top], ALL, 0.0, t.wall);
        for k in 0..2 {
            let u = f64::from(k) * 0.48;
            self.sides([0.0; 2], [&lo, &hi], [g1, c_top], [u + 0.04, u + 0.48, 0.2, 0.98], 0.03, t.glass);
        }
        let brow = rect([c1 + 0.2, c1 + 0.2], ccut);
        self.cap([0.0; 2], &brow, c_top, -1.0, t.band);
        self.sides([0.0; 2], [&brow, &hi], [c_top, roof], ALL, 0.0, t.band);
        self.cap([0.0; 2], &hi, roof, 1.0, TRIM);
        // The door, in the front of the low building or the shaft.
        let front = if ah > 0.0 { aa + al / 2.0 } else { sl };
        let c = if ah > 0.0 { ac } else { 0.0 };
        self.block([front, front + 0.06], [c - 0.6, c + 0.6], [0.0, 2.2], DARK);
        // The mast, red and white, its cross-arms, a whip aerial each side.
        let m = |z: f64| roof + t.mast * z;
        for k in 0..5 {
            let c = if k % 2 == 0 { RED } else { WHITE };
            self.block([-0.12, 0.12], [-0.12, 0.12], [m(0.2 * f64::from(k)), m(0.2 * f64::from(k + 1))], c);
        }
        for z in [0.55, 0.8] {
            self.block([-0.04, 0.04], [-1.3, 1.3], [m(z), m(z) + 0.08], RED);
        }
        for s in [-1.0, 1.0] {
            let c = s * c0 * 0.6;
            self.block([-0.04, 0.04], [c - 0.04, c + 0.04], [roof, roof + 2.6], WHITE);
        }
    }

    /// On a flat roof at `z`: the stair head of a building of two storeys and more, an air-conditioning unit or three.
    fn roof_plant(&mut self, z: f64, levels: u8) {
        let s = self.s;
        let [l, w] = s.size.map(|x| x / 2.0 - 1.0);
        if levels > 1 && w > 3.0 {
            let a = if s.seed & 2 == 0 { -l * 0.5 } else { l * 0.5 };
            self.block([a - 1.6, a + 1.6], [-1.5, 1.5], [z, z + 2.4], [196, 186, 164]);
        }
        let n = ((s.size[0] * s.size[1] / 120.0) as u32).min(3);
        for k in 0..n {
            let a = (f64::from(k) + 0.5) / f64::from(n) * l * 0.8;
            let c = if (s.seed >> (16 + k)) & 1 == 0 { -w * 0.6 } else { w * 0.6 };
            self.block([a - 0.7, a + 0.7], [c - 0.5, c + 0.5], [z, z + 1.1], [176, 176, 170]);
        }
    }
}

/// The base's buildings as one mesh relative to the world point `origin`: each on the lowest `ground` under its corners
/// (its middle's where that is not loaded), as the towns'. `detailed`: for scenery_detailed.gdshader (a flat roof's
/// texture in metres).
pub fn mesh(sites: &[Site], origin: [f64; 2], detailed: bool, ground: &dyn Fn(Vec3) -> Option<f64>) -> Mesh {
    let mut out = Mesh::default();
    for &s in sites {
        let [l, w] = s.size.map(|x| x / 2.0);
        let base = [(l, w), (l, -w), (-l, w), (-l, -w)].into_iter().fold(s.ground, |m, (a, c)| {
            let [x, y] = s.p(a, c);
            m.min(ground(Vec3::new(x, y, 0.0)).unwrap_or(m))
        });
        let mut b = Builder {
            m: std::mem::take(&mut out),
            origin,
            // The shaders' seed of the building (and its texel in their damage texture: none is ever damaged).
            building: (s.seed & 0xFFFF) as f32,
            height: NO_LINE,
            roof: [0.0; 4],
            wall: [0.0; 4],
            centre: [0.0; 4],
            streets: None,
            roof_frame: None,
        };
        let c = b.at(s.at[0], s.at[1], base);
        b.centre = [c[0], c[1], c[2], 0.0];
        let mut d = Draw { b, s, base, detailed };
        d.build(ground);
        out = d.b.m;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn site(kind: &str, l: f64, w: f64) -> Site {
        Site::new(kind, [700_000.0 + l, 3_616_000.0 + w], 30.0, 40.0, [l, w])
    }

    #[test]
    fn a_footprint_says_what_it_is() {
        assert_eq!(site("building", 6.0, 6.0).of, Use::Hut);
        assert_eq!(site("building", 27.0, 7.0).of, Use::Barrack);
        assert_eq!(site("building", 7.0, 27.0).of, Use::Barrack, "its long side across the heading");
        assert_eq!(site("building", 138.0, 46.0).of, Use::Store);
        assert!(matches!(site("building", 58.0, 16.0).of, Use::Store | Use::Block(_)));
        assert!(matches!(site("building", 45.0, 14.0).of, Use::Block(2 | 3)));
        assert_eq!(site("building house", 20.0, 16.0).of, Use::House);
        assert_eq!(site("hangar", 30.0, 50.0).size, [30.0, 50.0], "a hangar keeps its door's end");
        assert_eq!(site("tower tel_nof", 10.0, 12.0).of, Use::Tower(tower("tel_nof")));
        assert_eq!(site("tower", 10.0, 12.0).of, Use::Tower(&TOWERS[0]), "without a known tag");
        assert!((tower_top("tel_nof") - 30.2).abs() < 1e-9);
    }

    /// Every kind: inside its footprint but the eaves, canopies and lintels, on the ground, every face with an area and
    /// its front the way its normal says; the same again each time.
    #[test]
    fn buildings_stand_on_their_footprints() {
        let sizes = [(6.0, 6.0), (27.0, 7.0), (20.0, 16.0), (30.0, 21.0), (42.0, 25.0), (45.0, 14.0), (138.0, 46.0)];
        let mut sites: Vec<Site> = sizes.iter().map(|&(l, w)| site("building", l, w)).collect();
        sites.extend(["building house", "building garage", "building roof", "hangar"].map(|k| site(k, 24.0, 18.0)));
        sites.extend(TOWERS.iter().map(|t| site(&format!("tower {}", t.tag), 20.0, 24.0)));
        let ground = |p: Vec3| Some(30.0 + (p.x - 700_000.0) * 0.002);
        for s in &sites {
            for detailed in [false, true] {
                let m = mesh(&[*s], s.at, detailed, &ground);
                assert_eq!(m.vertex, mesh(&[*s], s.at, detailed, &ground).vertex);
                assert!(m.index.len() / 3 < 600, "{:?}: {} triangles", s.of, m.index.len() / 3);
                for v in &m.vertex {
                    let (x, y) = (f64::from(v[0]), -f64::from(v[2]));
                    let (a, c) = (x * s.u[0] + y * s.u[1], x * s.v[0] + y * s.v[1]);
                    let past = (a.abs() - s.size[0] / 2.0).max(c.abs() - s.size[1] / 2.0);
                    assert!(past < 1.85, "{:?}: {past:.2} m out of its footprint", s.of);
                    assert!((29.0..62.0).contains(&v[1]), "{:?}: a point at {} m", s.of, v[1]);
                }
                for t in m.index.as_chunks::<3>().0 {
                    let n = super::super::front(t.map(|k| m.vertex[k as usize]));
                    assert!(super::super::dot(n, m.normal[t[0] as usize]) > 1e-4, "{:?}: a face turned in", s.of);
                }
            }
        }
    }

    /// A row's place alone makes its building: the others' order or number does not change it.
    #[test]
    fn a_building_is_its_own() {
        let (a, b) = (site("building", 27.0, 8.0), site("building", 42.0, 25.0));
        let flat = |_: Vec3| Some(0.0);
        let (one, two) = (mesh(&[b], [0.0; 2], false, &flat), mesh(&[a, b], [0.0; 2], false, &flat));
        let n = two.vertex.len() - one.vertex.len();
        assert_eq!((&one.vertex[..], &one.uv2[..], &one.color[..]), (&two.vertex[n..], &two.uv2[n..], &two.color[n..]));
    }
}
