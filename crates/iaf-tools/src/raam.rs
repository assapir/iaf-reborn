//! Modern IAF's F-15I Ra'am exterior (docs/f15i.md §7.1), made on the player's machine: the FlightGear F-15 that
//! reborn's detailed F-15 is made from ([`crate::f15`], GPL-2.0-only, so it is never committed), in 69 Squadron's
//! paint and with the Ra'am's own parts, in the converted F-15's frame at its true size. [`setup`]:
//!
//! 1. downloads [`f15::SOURCE`] into `assets/source/f15/` (the files there kept: reborn's `models` step fetches the
//!    same) and assembles the two-seat F-15 with its conformal tanks, canopy, cockpits and crew ([`f15::assemble`]),
//!    fitted to the airframe's true length (19.43 m), its nose tip 10.13 m ahead of the origin and its main wheels on
//!    the descriptor's `height`;
//! 2. leaves FlightGear's F-15C gear legs out and puts ours in (`data/raam/parts.glb`, tools/f15i/raam.py: the F-15E
//!    gear with its larger main wheels, on their hinges), with the Litening and LANTIRN pods under the intakes;
//! 3. paints the skin with [`raam_paint::colour`] into a new atlas: FlightGear's skin texture shares texels between
//!    the two sides, the conformal tanks and the fuselage, so every painted triangle gets its own place ([`atlas`]);
//! 4. writes the glb, its descriptor (our points, `data/raam/aircraft.json`, with the parts, engines and canopy hinge
//!    of the model made) and its tail numbers (`shared/extra/planes/f15i/f15i.tail.json`) into [`DIR`];
//! 5. draws the pictures made from it ([`pictures`]): the Arming screen's front view, the briefing's front drawing
//!    and the Hangar's still.

use std::collections::HashMap;
use std::path::Path;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, ensure};
use image::{Rgba, RgbaImage};
use rayon::prelude::*;
use serde_json::{Value, json};

use crate::baz_paint;
use crate::f15::{self, Assembled, Mat, Node, Original, Tri, V, Variant, add, cross, dot, norm, scale, sub};
use crate::progress::Progress;
use crate::raam_paint;
use crate::raster::{self, Camera, Px};

macro_rules! cockpit_url {
    ($p:literal) => {
        concat!(
            "https://raw.githubusercontent.com/Zaretto/fg-aircraft/",
            "062cb58a87e1bb97367bfa3b169778ce26aacc76",
            "/aircraft/F-15/Models/Cockpit/",
            $p
        )
    };
}
macro_rules! cockpit_file {
    ($f:literal, $sha:literal, $n:literal) => {
        crate::thirdparty::Download { file: $f, url: cockpit_url!($f), sha256: $sha, bytes: $n }
    };
}

/// Where the Ra'am is made, under `assets/`: the plane folder Modern IAF reads (`own/planes`, sim_settings.gd).
pub const DIR: &str = "converted/own/planes/f15i";
/// Our parts (tools/f15i/raam.py): the Ra'am's gear and pods, and the HUD both jets wear.
const PARTS: &[u8] = include_bytes!("../data/raam/parts.glb");

/// The skin's height, roughness and metal at a place and its normal ([`paint_frame`]).
type Surface = fn(V, V, &raam_paint::Fit) -> [f32; 3];

/// What one jet is made with, its folder [`Jet::dir`]: the Ra'am ([`RAAM`]) and the F-15C Baz ([`BAZ`]) differ in
/// these alone.
pub struct Jet {
    /// The folder, the model's file and its root node.
    name: &'static str,
    /// What the log says it makes.
    makes: &'static str,
    /// Who the pictures and credits name.
    who: &'static str,
    /// Two seats (the rear cockpit, the back-seater his own part `pilotB`), else one.
    two_seat: bool,
    /// The gear and pods of [`PARTS`]; else FlightGear's F-15C gear, without pods.
    our_gear: bool,
    /// FlightGear's missile launchers on the wing pylons ([`f15::LAUNCHER`]).
    launchers: bool,
    /// The conformal tanks part of the airframe; else their own node ([`f15::TANKS_NODE`]), not shown.
    tanks_fixed: bool,
    points: &'static str,
    tail: &'static str,
    marks: &'static [f15::Mark],
    /// The paint at a place and its normal ([`paint_frame`]).
    colour: fn(V, V, &raam_paint::Fit) -> [f32; 3],
    /// The skin's height, roughness and metal there (its own normal and ORM maps); else one flat paint.
    surface: Option<Surface>,
    /// The fuselage's sides ahead of the wing, whose print is read from close by: their charts this many times denser.
    side_boost: f32,
    /// The painted pods of the F-16s it carries built in.
    pods: &'static [Pod],
    /// Blade antennas FlightGear's model lacks: the root's leading corner, chord, height (down when negative; m).
    blades: &'static [(V, f32, f32)],
    /// The descriptor's `source` and the credit after FlightGear's names.
    source: &'static str,
    credit: &'static str,
}

/// One of the F-16s' painted pods (tools/stores/store_paint.py), with its own textures.
struct Pod {
    /// Its textures' name: [`f15::write_glb`]'s for its surface.
    name: &'static str,
    normal: &'static str,
    orm: &'static str,
    glb: &'static [u8],
    /// Where the model's own axis x 0, y 0 lies in the jet's frame (raam.py `pods` sets the pylons by the same), and
    /// its foremost point (z).
    at: V,
}

/// The Litening on the left, the LANTIRN navigation pod on the right, their noses under the intakes' lips (217, 215).
const PODS: &[Pod] = &[
    Pod {
        name: "litening",
        normal: "litening_normal",
        orm: "litening_orm",
        glb: include_bytes!("../../../shared/extra/models/stores/litening.glb"),
        at: [-1.22, -1.6497, -2.65],
    },
    Pod {
        name: "lantirn",
        normal: "lantirn_normal",
        orm: "lantirn_orm",
        glb: include_bytes!("../../../shared/extra/models/stores/lantirn.glb"),
        at: [1.22, -1.4965, -2.65],
    },
];

impl Jet {
    /// Where it is made, under `assets/`.
    pub fn dir(&self) -> String {
        format!("converted/own/planes/{}", self.name)
    }
}

pub const RAAM: Jet = Jet {
    name: "f15i",
    makes: "the F-15I Ra'am: the FlightGear F-15 in 69 Squadron's paint, with the F-15E gear and the pods",
    who: "Ra'am",
    two_seat: true,
    our_gear: true,
    launchers: false,
    tanks_fixed: true,
    points: include_str!("../data/raam/aircraft.json"),
    tail: include_str!("../../../shared/extra/planes/f15i/f15i.tail.json"),
    marks: MARKS,
    colour: raam_paint::colour,
    surface: Some(raam_paint::surface),
    side_boost: 1.8,
    pods: PODS,
    blades: &[],
    source: "made by setup (crates/iaf-tools/src/raam.rs): the FlightGear F-15 (Zaretto; GPL-2.0-only) in our paint, with our gear and the FlightGear F-16's pods (tools/f15i/raam.py)",
    credit: "the Ra'am's paint and gear: Modern IAF; its pods' shapes: the FlightGear F-16",
};

/// Modern IAF's F-15C Baz (modern-iaf/docs/research/f15baz.md §6): 133 Squadron's single-seat jet as 802 wears it.
pub const BAZ: Jet = Jet {
    name: "f15c",
    makes: "the F-15C Baz: the FlightGear F-15 in 133 Squadron's paint",
    who: "Baz",
    two_seat: false,
    our_gear: false,
    launchers: true,
    tanks_fixed: false,
    points: include_str!("../data/baz/aircraft.json"),
    tail: include_str!("../../../shared/extra/planes/f15c/f15c.tail.json"),
    marks: baz_paint::MARKS,
    colour: baz_paint::colour,
    surface: Some(baz_paint::surface),
    side_boost: 1.8,
    pods: &[],
    blades: baz_paint::BLADES,
    source: "made by setup (crates/iaf-tools/src/raam.rs): the FlightGear F-15 (Zaretto; GPL-2.0-only) in our paint",
    credit: "the Baz's paint: Modern IAF",
};

/// The airframe's length and its nose tip (glTF metres: nose towards -z; TO 1F-15E-1 §I).
const LENGTH: f32 = 19.43;
const NOSE_Z: f32 = -10.13;
const HALF_SPAN: f32 = 6.525;

/// The moving parts' hinge axes the way the game turns them (the original F-15's descriptor's signs), so FlightGear's
/// hinge lines are turned the same way.
const AXES: &[(&str, V)] = &[
    ("AilerL", [-1.0, 0.0, 0.0]),
    ("AilerR", [1.0, 0.0, 0.0]),
    ("FlapL", [-1.0, 0.0, 0.0]),
    ("FlapR", [1.0, 0.0, 0.0]),
    ("ElevaL", [-1.0, 0.0, 0.0]),
    ("ElevaR", [1.0, 0.0, 0.0]),
    ("RuddeL", [0.0, 1.0, 0.0]),
    ("Rudde", [0.0, 1.0, 0.0]),
    ("SpdbrU", [1.0, 0.0, 0.0]),
    ("Hook", [1.0, 0.0, 0.0]),
    // FlightGear's gear (the Baz's), the legs' bottoms going forward as they fold.
    ("LdgF", [1.0, 0.0, 0.0]),
    ("LdgL", [-1.0, 0.0, 0.0]),
    ("LdgR", [1.0, 0.0, 0.0]),
];

/// The front seat's eye in FlightGear's AC3D frame (x aft, y up, z left; m), measured on the model: over the seat,
/// ahead of the canopy sill's rise. Its place after the fit is the descriptor's `eye` (the 3D cockpit's).
const EYE_AC: V = [-5.0, 1.40, 0.0];

/// The front cockpit's pieces (f15.rs COCKPIT) go into their own part `cockpit`, which the cockpit view's cut leaves
/// out: the 3D cockpit draws them (tools/f15i/cockpit3d.py).
const FRONT_COCKPIT: &str = "cockpit";
/// FlightGear's tub lies within 1 cm of the skin, which a far jet's reduced mesh cuts deeper into. So the tub ends at
/// the windscreen's foot (z, m), and its walls below the sill (y, m) lean in by up to TUB_IN (m).
const TUB_FRONT: f32 = -6.95;
const TUB_SILL: f32 = 0.72;
const TUB_IN: f32 = 0.15;
/// The ejection seats, front and rear, each its own part: it leaves with its crew member ([`CREW`]).
const SEATS: [&str; 2] = ["seat", "seatB"];
const CREW: [&str; 2] = ["pilot", "pilotB"];
/// FlightGear's objects a seat is made of.
const SEAT_OBJECTS: &[&str] = &["aces2", "seat-cushion"];
/// The gear's doors shut ([`f15::assemble`]).
const DOORS_UP: &str = "LdgDrUp";
/// Our HUD on FlightGear's glare shield (tools/f15i/raam.py `hud`, tools/f15i/hud.py: the combiner's frame, posts and glass), in
/// parts.glb about the eye; it joins [`FRONT_COCKPIT`], so the cockpit view shows the 3D cockpit's own.
const HUD: &str = "hud";
/// The HUD projector's lens, about the eye: it closes the opening in FlightGear's glare shield under the combiner.
const LENS: Mat = Mat { texture: "", rgba: [8, 10, 14, 255], two_sided: true };
const LENS_QUAD: [V; 4] =
    [[-0.13, -0.183, -0.69], [0.13, -0.183, -0.69], [0.13, -0.167, -0.985], [-0.13, -0.167, -0.985]];

/// The roundels, the Baz's too (`data/f15-livery/roundel_f15.svg`: a white disc with a Star of David in the blue
/// measured on photos), put on the skin by the detailed F-15C's painter
/// ([`f15::paint`]), in this frame (x right, y up, z aft; m), each mirrored onto the right half. The fuselage's:
/// below the front cockpit, 4.12 m behind the nose tip, 2.34 m over the ground, 0.60 m across (232); the wings':
/// above and below, 5.15 m out, ahead of the aileron, 0.62 m across, the star's points outboard (the 2016 plan view
/// from above, a 2021 photo from below). Their centres on the skin of setup's model.
const MARKS: &[f15::Mark] = &[
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.60, [-0.60, 0.37, -5.93], f15::LEFT, true),
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.62, [-5.15, 0.32, 3.3], f15::UP, true, true),
    f15::mark!(include_bytes!("../data/f15-livery/roundel_f15.png"), 0.62, [-5.15, 0.20, 3.3], f15::DOWN, true, true),
];

/// The atlas's size (px a side) and the margin round each chart (px).
const ATLAS: u32 = 4096;
const MARGIN: f32 = 4.0;
/// The fins' outer faces carry the eagle's head: their charts this many times denser.
const FIN_BOOST: f32 = 2.0;

/// FlightGear's objects inside the air intakes, ahead of DUCT_END (z, m: just behind the fans' faces); `convexhull` is
/// the right duct's last metre before the fan (the left one's is in its engine's object).
const DUCT_PARTS: &[&str] =
    &["Intake.002", "left-engine-and-inlet", "right-engine-and-inlet", "convexhull", "IntakeRamp", "Fan"];
const DUCT_END: f32 = 3.6;
/// The duct's paint, a warm off-white as on photos of F-15 intakes (docs/f15i.md §7.1); its texture ([`duct_shade`]) is
/// the sky light left `u` · DUCT_M m behind the lip.
const DUCT: Mat = Mat { texture: f15::SHADE, rgba: [205, 200, 188, 255], two_sided: false };
/// The paint's linear albedo: what a wall passes on to the next.
const DUCT_ALBEDO: f32 = 0.6;
const DUCT_M: f32 = 8.0;

/// The duct's shade along its depth (a strip, u the depth): the sky the walls see past the lip over the duct's 0.76 m
/// and what they pass on to each other.
fn duct_shade() -> RgbaImage {
    RgbaImage::from_fn(256, 4, |x, _| {
        let sky = raam_paint::sky_open((x as f32 + 0.5) / 256.0 * DUCT_M, 0.76);
        let v = (sky / (1.0 - DUCT_ALBEDO * (1.0 - sky)) * 255.0).round() as u8;
        Rgba([v, v, v, 255])
    })
}

/// A face of the skin inside an intake, from its raked lip to the duct: the splitter plate (|x| 0.75), the cowl's inside
/// (1.50) or the roof's underside.
fn lip_wall(t: &Tri) -> bool {
    let within = |a: f32, b: f32| t.1.iter().all(|v| (a..b).contains(&v[0].abs()));
    let n = norm(cross(sub(t.1[1], t.1[0]), sub(t.1[2], t.1[0])));
    let out = n[0] * t.1[0][0].signum();
    t.1.iter().all(|v| (-0.8..0.75).contains(&v[1]) && (-6.0..0.0).contains(&v[2]))
        && (within(0.69, 0.8) && out > 0.5
            || within(1.38, 1.54) && out < -0.5
            || within(0.69, 1.54) && n[1] < -0.5 && t.1.iter().all(|v| v[1] > 0.4))
}

/// What [`build`] made.
pub struct Stats {
    pub triangles: usize,
    pub bytes: usize,
    /// The paint's texel (mm) and the scale FlightGear's model took.
    pub texel_mm: f32,
    pub scale: f32,
    /// The share of the atlas's texels two triangles fall on.
    pub shared: f32,
    /// The fit: a point of FlightGear's (our frame, before the fit) is at `p · scale + shift`.
    pub shift: V,
    /// The canopy's frame (no glass) as made, and its hinge: the 3D cockpit's canopy ([`cockpit`]).
    pub(crate) canopy: Vec<Tri>,
    pub(crate) hinge: V,
}

/// The FlightGear F-15's full cockpit (Zaretto's `Models/Cockpit/all-interior.ac`, the same repository and commit as
/// [`f15::SOURCE`], GPL-2.0-only), into `assets/source/f15/` by file name: the Ra'am's 3D cockpit's tub, consoles,
/// seat and canopy frame (docs/f15i.md §4.1), made at setup by [`cockpit`].
pub const COCKPIT_SOURCE: &[crate::thirdparty::Download] = &[
    cockpit_file!("all-interior.ac", "a93df346f53466656eb0c8c5ef3f42aedb4dede5986231ced8930b69593ebbbc", 13_471_614),
    cockpit_file!("all-interior-0.jpg", "bd6293df9b7b95afe6f2e24696a1eb497f7b7e9087d64bd7aa56f70d39a29281", 1_601_642),
    cockpit_file!("tranbg.png", "cd423e7088f6fd1dab6be54c6019dc411d392ea4c010e7a8dce553a3f88eecc6", 170),
    crate::thirdparty::Download {
        file: "numbers.png",
        url: cockpit_url!("Instruments/numbers.png"),
        sha256: "4eb955cea0300cbbfc38f3a4708976fa0fef666c2c64e8bbd35056f24071b234",
        bytes: 13_697,
    },
];

/// The FlightGear cockpit made at setup in each jet's folder ([`cockpit`]), in the exterior's frame and fit, under
/// the jet's own canopy frame.
pub const COCKPIT_FG: &str = "cockpit_fg.glb";

/// Setup's step (Modern IAF's `sim-models`, and reborn's `models` for the Arming art): the sources into
/// `<assets>/source/f15` (kept), then the Ra'am into `<assets>/`[`DIR`]; with `cockpit` (Modern IAF's) also the
/// Baz ([`BAZ`]) and each jet's FlightGear cockpit ([`COCKPIT_SOURCE`], [`COCKPIT_FG`]).
pub fn setup(assets: &Path, cockpit: bool, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let src = assets.join("source/f15");
    crate::thirdparty::fetch_files(f15::SOURCE, &src, pr, cancel)?;
    if cockpit {
        crate::thirdparty::fetch_files(COCKPIT_SOURCE, &src, pr, cancel)?;
    }
    let make = |jet: &Jet| -> Result<Stats> {
        pr.log(&format!("making {}", jet.makes));
        let st = build(&src, &assets.join(jet.dir()), jet)?;
        pr.log(&format!(
            "{}: {} triangles, {:.1} MB, paint {:.1} mm a texel, {:.3} % shared (scale {:.4})",
            jet.dir(),
            st.triangles,
            st.bytes as f64 / 1e6,
            st.texel_mm,
            st.shared * 100.0,
            st.scale
        ));
        Ok(st)
    };
    let st = make(&RAAM)?;
    if cockpit {
        crate::progress::check(cancel)?;
        let st_baz = make(&BAZ)?;
        for (jet, st) in [(&RAAM, &st), (&BAZ, &st_baz)] {
            let (tris, bytes) = self::cockpit(&src, &assets.join(jet.dir()), st, jet)?;
            pr.log(&format!("{}/{COCKPIT_FG}: {tris} triangles, {:.1} MB", jet.dir(), bytes as f64 / 1e6));
        }
    }
    Ok(())
}

/// all-interior.ac's textures -> ours (its SGI .rgb drums, the F-15C panel's digits on parts the shell drops, are not
/// fetched: a dark grey, pieces()).
const COCKPIT_TEXTURES: &[(&str, &str)] = &[
    ("all-interior-0.jpg", "all-interior-0.jpg"),
    ("Instruments/numbers.png", "numbers.png"),
    ("tranbg.png", "tranbg.png"),
];

/// all-interior.ac's objects the 3D cockpit does not draw: the F-15C's panel, glareshields, instruments and consoles
/// (`mm_*`, `Consoles`), whose places tools/f15i/cockpit3d.py's FO-3 panel and consoles take.
const COCKPIT_DROP: &[&str] =
    &["main-instrument-panel", "GlareShield", "HudGlareShield", "HSI-bkg", "convexhull", "Consoles"];
/// Its equipment bay behind a single seat: the two-seater has the rear cockpit there.
const COCKPIT_BAY: &[&str] = &["avionics-bay"];
/// The canopy frame's inside, seen from the seat: near-black, as the photo from the seat shows the arch.
const CANOPY_INSIDE: Mat = Mat { texture: "", rgba: [30, 31, 33, 255], two_sided: true };
/// The windscreen's aft arch: the canopy frame's triangles ahead of this z (m; the arch is 4 cm deep at -5.97..-5.93,
/// the canopy's next frame at -4.39). It stays when the canopy opens (the photo from the sill shows it, canopy up).
const BOW_Z: f32 = -5.5;
/// The canopy's seal: aft of its frame's inner flange the frame's foot hangs 1 to 2 cm over the sill's ledge, an open
/// slot from the seat. The seal's top on the left, front to back (m), 1 cm up inside the foot, and how far down it goes,
/// into the ledge.
const SEAL: [V; 2] = [[-0.499, 0.834, -4.97], [-0.415, 0.914, -4.2]];
const SEAL_DOWN: f32 = 0.04;
/// FlightGear's frame stands this far left of the middle: the right foot's line is the left's mirrored, less this (m).
const SEAL_LEFT: f32 = 0.014;
/// The equipment bay's front bulkhead: its corners' top, under the sill's ledge (FlightGear's stand 1 cm over it).
const BAY_TOP: f32 = 0.80;

/// The FlightGear cockpit ([`COCKPIT_SOURCE`]) into `<dir>/`[`COCKPIT_FG`], fitted as the exterior is
/// (`p · s + shift`): the shell the 3D cockpit (tools/f15i/cockpit3d.py) sits in, as two nodes: `shell` (the tub,
/// walls, seat and pedals, with the windscreen's arch) and `canopy_frame` (the canopy's frame, about its hinge, which
/// the flight turns as the jet's canopy: sim_flight.gd `_canopy`). Returns its triangles and bytes.
pub fn cockpit(src: &Path, dir: &Path, st: &Stats, jet: &Jet) -> Result<(usize, usize)> {
    let b = std::fs::read(src.join("all-interior.ac")).context("reading all-interior.ac")?;
    let m = iaf_formats::ac3d::parse(&String::from_utf8_lossy(&b)).context("all-interior.ac")?;
    let place = |v: V| add(scale(f15::ac(v), st.scale), st.shift);
    let mut shell: Vec<Tri> = f15::pieces(&m, place, COCKPIT_TEXTURES)
        .into_iter()
        .filter(|p| !p.is(COCKPIT_DROP) && !p.top.starts_with("mm_") && (!jet.two_seat || !p.is(COCKPIT_BAY)))
        .flat_map(|mut p| {
            if p.is(COCKPIT_BAY) {
                for v in p.tris.iter_mut().flat_map(|t| &mut t.1).filter(|v| v[2] < -5.0) {
                    v[1] = v[1].min(BAY_TOP);
                }
            }
            p.tris
        })
        .collect();
    ensure!(!shell.is_empty(), "all-interior.ac: no surfaces");
    let inside = |t: &Tri| (CANOPY_INSIDE, t.1, t.2, t.3);
    let (bow, canopy): (Vec<&Tri>, Vec<&Tri>) = st.canopy.iter().partition(|t| t.1.iter().all(|v| v[2] < BOW_Z));
    ensure!(!bow.is_empty() && !canopy.is_empty(), "the canopy: no windscreen arch or no frame");
    shell.extend(bow.into_iter().map(inside));
    let mut canopy: Vec<Tri> = canopy.into_iter().map(inside).collect();
    for side in [1.0, -1.0] {
        let [a, b] = SEAL.map(|p| [p[0] * side - if side < 0.0 { SEAL_LEFT } else { 0.0 }, p[1], p[2]]);
        let [c, d] = [b, a].map(|p| [p[0], p[1] - SEAL_DOWN, p[2]]);
        canopy.extend([[a, b, c], [a, c, d]].map(|t| (CANOPY_INSIDE, t, [[side, 0.0, 0.0]; 3], [[0.0; 2]; 3])));
    }
    let nodes = vec![
        Node { name: "shell".into(), at: centre(&shell), tris: shell },
        Node { name: "canopy_frame".into(), at: st.hinge, tris: canopy },
    ];
    let tris = nodes.iter().map(|n| n.tris.len()).sum();
    let images: Vec<(&'static str, Vec<u8>, &'static str)> = vec![
        ("all-interior-0.jpg", std::fs::read(src.join("all-interior-0.jpg"))?, "image/jpeg"),
        ("numbers.png", std::fs::read(src.join("numbers.png"))?, "image/png"),
        ("tranbg.png", std::fs::read(src.join("tranbg.png"))?, "image/png"),
    ];
    let body = Node { name: format!("{}_cockpit", jet.name), at: [0.0; 3], tris: Vec::new() };
    let glb = f15::write_glb(
        body,
        [0.0; 3],
        nodes,
        Vec::new(),
        &images,
        "FlightGear F-15 cockpit (all-interior) and canopy: Richard Harrison (Zaretto) and contributors (GPL-2.0-only)",
        true,
    )?;
    std::fs::create_dir_all(dir)?;
    write(&dir.join(COCKPIT_FG), &glb)?;
    Ok((tris, glb.len()))
}

/// One node of a glb of ours: name, translation, triangles in the root's frame.
struct GlbNode {
    name: String,
    at: V,
    tris: Vec<Tri>,
}

/// The root and its direct children of a flat glb of ours (as describe_glb reads it), with their meshes'
/// triangles (plain colours: the material's base colour; the texture coordinates kept) in the root's frame.
fn read_glb(glb: &[u8]) -> Result<Vec<GlbNode>> {
    ensure!(glb.len() > 20 && &glb[0..4] == b"glTF" && &glb[16..20] == b"JSON", "not a glTF binary");
    let n = u32::from_le_bytes(glb[12..16].try_into()?) as usize;
    let j: Value = serde_json::from_slice(&glb[20..20 + n])?;
    let bin = glb.get(20 + n + 8..).context("glb: no BIN chunk")?;
    let acc = |i: &Value| -> Result<(Vec<f32>, usize)> {
        let a = &j["accessors"][i.as_u64().context("accessor")? as usize];
        let v = &j["bufferViews"][a["bufferView"].as_u64().context("view")? as usize];
        let off = v["byteOffset"].as_u64().unwrap_or(0) as usize + a["byteOffset"].as_u64().unwrap_or(0) as usize;
        let count = a["count"].as_u64().context("count")? as usize;
        let k = match a["type"].as_str() {
            Some("VEC3") => 3,
            Some("VEC2") => 2,
            _ => 1,
        };
        let stride = v["byteStride"].as_u64().map(|s| s as usize);
        let out: Vec<f32> = match a["componentType"].as_u64() {
            Some(5126) => {
                let s = stride.unwrap_or(4 * k);
                (0..count * k)
                    .map(|e| {
                        let p = off + (e / k) * s + (e % k) * 4;
                        f32::from_le_bytes(bin[p..p + 4].try_into().unwrap_or_default())
                    })
                    .collect()
            }
            Some(5125) => (0..count)
                .map(|e| u32::from_le_bytes(bin[off + 4 * e..off + 4 * e + 4].try_into().unwrap_or_default()) as f32)
                .collect(),
            Some(5123) => {
                (0..count).map(|e| u16::from_le_bytes([bin[off + 2 * e], bin[off + 2 * e + 1]]) as f32).collect()
            }
            Some(5121) => (0..count).map(|e| bin[off + e] as f32).collect(),
            t => anyhow::bail!("glb: component type {t:?}"),
        };
        Ok((out, k))
    };
    let mesh_tris = |m: usize, at: V| -> Result<Vec<Tri>> {
        let mut tris = Vec::new();
        for p in j["meshes"][m]["primitives"].as_array().into_iter().flatten() {
            let (pos, _) = acc(&p["attributes"]["POSITION"])?;
            let (nrm, _) = acc(&p["attributes"]["NORMAL"])?;
            let uv = match p["attributes"].get("TEXCOORD_0") {
                Some(i) => acc(i)?.0,
                None => vec![0.0; pos.len() / 3 * 2],
            };
            let idx: Vec<usize> = match p.get("indices") {
                Some(i) => acc(i)?.0.into_iter().map(|x| x as usize).collect(),
                None => (0..pos.len() / 3).collect(),
            };
            let mat = &j["materials"][p["material"].as_u64().unwrap_or(0) as usize];
            let c = &mat["pbrMetallicRoughness"]["baseColorFactor"];
            let ch = |k: usize| c[k].as_f64().unwrap_or(1.0) as f32;
            let mat = Mat {
                texture: "",
                rgba: [raster::srgb(ch(0)), raster::srgb(ch(1)), raster::srgb(ch(2)), (ch(3) * 255.0).round() as u8],
                two_sided: mat["doubleSided"].as_bool().unwrap_or(false),
            };
            let v3 = |a: &[f32], i: usize| [a[3 * i], a[3 * i + 1], a[3 * i + 2]];
            for t in idx.as_chunks::<3>().0 {
                tris.push((
                    mat.clone(),
                    [0, 1, 2].map(|k| add(v3(&pos, t[k]), at)),
                    [0, 1, 2].map(|k| v3(&nrm, t[k])),
                    [0, 1, 2].map(|k| [uv[2 * t[k]], uv[2 * t[k] + 1]]),
                ));
            }
        }
        Ok(tris)
    };
    let nodes = j["nodes"].as_array().context("glb: no nodes")?;
    let root_i = j["scenes"][0]["nodes"][0].as_u64().context("glb: no root")? as usize;
    let t = |nd: &Value| -> V { [0, 1, 2].map(|k| nd["translation"][k].as_f64().unwrap_or(0.0) as f32) };
    let root = &nodes[root_i];
    let mut out = vec![GlbNode {
        name: root["name"].as_str().unwrap_or("").into(),
        at: [0.0; 3],
        tris: match root["mesh"].as_u64() {
            Some(m) => mesh_tris(m as usize, [0.0; 3])?,
            None => vec![],
        },
    }];
    for c in root["children"].as_array().into_iter().flatten() {
        let nd = &nodes[c.as_u64().context("child")? as usize];
        let at = t(nd);
        let tris = match nd["mesh"].as_u64() {
            Some(m) => mesh_tris(m as usize, at)?,
            None => vec![],
        };
        out.push(GlbNode { name: nd["name"].as_str().unwrap_or("").into(), at, tris });
    }
    Ok(out)
}

/// The images a glb holds, in order: their bytes and MIME types.
fn glb_images(glb: &[u8]) -> Result<Vec<(Vec<u8>, &'static str)>> {
    let n = u32::from_le_bytes(glb[12..16].try_into()?) as usize;
    let j: Value = serde_json::from_slice(&glb[20..20 + n])?;
    let bin = glb.get(20 + n + 8..).context("glb: no BIN chunk")?;
    j["images"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|im| {
            let v = &j["bufferViews"][im["bufferView"].as_u64().context("image")? as usize];
            let off = v["byteOffset"].as_u64().unwrap_or(0) as usize;
            let len = v["byteLength"].as_u64().context("image length")? as usize;
            let mime = match im["mimeType"].as_str() {
                Some("image/ktx2") => f15::KTX2,
                Some("image/png") => "image/png",
                t => anyhow::bail!("glb: image type {t:?}"),
            };
            Ok((bin.get(off..off + len).context("glb: image")?.to_vec(), mime))
        })
        .collect()
}

impl Pod {
    /// Its triangles in the jet's frame.
    fn tris(&self) -> Result<Vec<Tri>> {
        let mut tris: Vec<Tri> = read_glb(self.glb)?.into_iter().flat_map(|n| n.tris).collect();
        let nose = tris.iter().flat_map(|t| t.1).map(|v| v[2]).fold(f32::MAX, f32::min);
        for t in &mut tris {
            t.0.texture = self.name;
            t.1 = t.1.map(|v| add(sub(v, [0.0, 0.0, nose]), self.at));
        }
        Ok(tris)
    }
}

/// Makes `jet` from the downloaded files in `src` into `dir` (the glb, its descriptor, tail numbers and pictures).
pub fn build(src: &Path, dir: &Path, jet: &Jet) -> Result<Stats> {
    let ours = read_glb(PARTS)?;
    let points: Value = serde_json::from_str(jet.points)?;
    let height = points["height"].as_f64().context("points: height")? as f32;
    // The frame FlightGear's F-15 is fitted to: our points; its length, nose and wheels.
    let mut helpers: Vec<(String, V)> =
        ours.iter().filter(|n| n.tris.is_empty()).map(|n| (n.name.clone(), n.at)).collect();
    helpers.retain(|h| h.0 != "height" && (jet.our_gear || !h.0.starts_with("Ldg")));
    // The stations are where PARTS has them (the Ra'am's), else the jet's own.
    for h in helpers.iter_mut().filter(|_| !jet.our_gear) {
        if let Some(at) = points["stations"][&h.0].as_array() {
            h.1 = [0, 1, 2].map(|k| at[k].as_f64().unwrap_or(0.0) as f32);
        }
    }
    helpers.push(("height".into(), [0.0, height, 0.0]));
    let o = Original {
        helpers,
        root_translation: [0.0; 3],
        lo: [-HALF_SPAN, height, NOSE_Z],
        hi: [HALF_SPAN, 0.0, NOSE_Z + LENGTH],
        axes: AXES.iter().map(|(k, a)| (k.to_string(), *a)).collect(),
    };
    let Assembled { mut body, mut nodes, mut helpers, scale: s, shift, .. } = f15::assemble(
        src,
        &o,
        Variant {
            two_seat: jet.two_seat,
            tanks: true,
            fg_gear: !jet.our_gear,
            split_crew: jet.two_seat,
            bay: !jet.two_seat,
            launchers: jet.launchers,
        },
    )?;
    // The wing and the stabilators to their true spans: outboard of their roots FlightGear's wing (with its flaps,
    // ailerons and their hinge helpers) and stabilators stretched across, the pylons left on their stations.
    let half = |ts: &mut dyn Iterator<Item = &Tri>| ts.flat_map(|t| t.1).map(|v| v[0].abs()).fold(0.0f32, f32::max);
    let k = (HALF_SPAN - WING_ROOT) / (half(&mut body.iter().flat_map(|p| &p.tris)) - WING_ROOT);
    let stab = half(&mut nodes.iter().filter(|n| n.name.starts_with("Eleva")).flat_map(|n| &n.tris));
    let k_stab = (STAB_HALF_SPAN - STAB_ROOT) / (stab - STAB_ROOT);
    for p in body.iter_mut().filter(|p| !p.is(WING_KEEP)) {
        p.tris.iter_mut().for_each(|t| widen(t, WING_ROOT, k));
    }
    for (parts, r, k) in [(WING_PARTS, WING_ROOT, k), (STAB_PARTS, STAB_ROOT, k_stab)] {
        for n in nodes.iter_mut().filter(|n| parts.contains(&n.name.as_str())) {
            n.tris.iter_mut().for_each(|t| widen(t, r, k));
            n.at = widen_at(n.at, r, k);
        }
        for h in &mut helpers {
            if parts.iter().any(|w| h.0.strip_prefix(w).is_some_and(|n| n == "1" || n == "2")) {
                h.1 = widen_at(h.1, r, k);
            }
        }
    }
    // The intakes' ducts, ramps and fans, and the walls from the lip to them, in the shade of their depth (raam_paint's
    // intake_light does the body beside them).
    for p in body.iter_mut() {
        let duct = DUCT_PARTS.iter().any(|d| p.name.starts_with(d));
        for t in p.tris.iter_mut().filter(|t| match t.0.texture {
            "common.png" => duct && t.1.iter().all(|v| v[2] < DUCT_END),
            "livery" => lip_wall(t),
            _ => false,
        }) {
            t.0 = Mat { two_sided: t.0.two_sided, ..DUCT };
            t.3 = t.1.map(|v| [raam_paint::behind_lip(-v[2], v[1]).max(0.02) / DUCT_M, 0.5]);
        }
    }
    let place = |v: V| add(scale(v, s), shift);
    // The eye: the 3D cockpit's, and the Camera helper.
    // On the centre line (the back-seater's FlightGear offset is 9 mm to the left).
    let eye = [0.0, place(f15::ac(EYE_AC))[1], place(f15::ac(EYE_AC))[2]];
    // The front cockpit its own part, with our HUD (made about the eye); the rest is the body, with our pods.
    let (seats, body): (Vec<_>, Vec<_>) =
        body.into_iter().partition(|p| p.top.starts_with(FRONT_COCKPIT) && p.is(SEAT_OBJECTS));
    let (front_seat, rear_seat): (Vec<_>, Vec<_>) = seats.into_iter().partition(|p| p.top == FRONT_COCKPIT);
    for (name, seat) in SEATS.into_iter().zip([front_seat, rear_seat]) {
        let tris: Vec<Tri> = seat.into_iter().flat_map(|p| p.tris).collect();
        if !tris.is_empty() {
            nodes.push(Node { name: name.into(), at: centre(&tris), tris });
        }
    }
    let (front, mut rest): (Vec<_>, Vec<_>) = body.into_iter().partition(|p| p.top == FRONT_COCKPIT);
    if !jet.tanks_fixed {
        // Without FlightGear's long keels under them (the F-15E's bomb pylons): the Baz's tanks carry none (§2.4).
        let tanks: Vec<Tri> =
            rest.iter().filter(|p| p.is(&f15::TANKS[..2])).flat_map(|p| p.tris.iter().cloned()).collect();
        rest.retain(|p| !p.is(f15::TANKS));
        nodes.push(Node { name: f15::TANKS_NODE.into(), at: centre(&tanks), tris: tanks });
    }
    if !jet.two_seat {
        // The deck behind the seat rides on the canopy, black, and is seen through the glass too.
        for t in nodes.iter_mut().filter(|n| n.name == "canopy").flat_map(|n| &mut n.tris) {
            let across = cross(sub(t.1[1], t.1[0]), sub(t.1[2], t.1[0]));
            if t.0 != f15::GLASS && norm(across)[1] < -0.9 && dot(across, across).sqrt() > 2.0 * DECK_FACE {
                t.0 = CANOPY_INSIDE;
            }
        }
    }
    let mut body_tris: Vec<Tri> = rest.into_iter().flat_map(|p| p.tris).collect();
    let mut front: Vec<Tri> = front.into_iter().flat_map(|p| p.tris).collect();
    front.retain(|t| t.1.iter().any(|v| v[2] > TUB_FRONT));
    for v in front.iter_mut().flat_map(|t| t.1.iter_mut()) {
        let lean = (TUB_SILL - v[1]).clamp(0.0, TUB_IN);
        v[0] -= lean.min(v[0].abs()).copysign(v[0]);
        v[2] = v[2].max(TUB_FRONT);
    }
    for n in &ours {
        if n.name == ours[0].name && jet.our_gear {
            body_tris.extend(n.tris.iter().cloned());
        } else if n.name == HUD {
            front.extend(n.tris.iter().map(|t| (t.0.clone(), t.1.map(|v| add(v, eye)), t.2, t.3)));
        } else if jet.our_gear && n.name.starts_with("Ldg") && !n.tris.is_empty() {
            nodes.push(Node { name: n.name.clone(), at: n.at, tris: n.tris.clone() });
        }
    }
    ensure!(ours.iter().any(|n| n.name == HUD && !n.tris.is_empty()), "parts.glb: no {HUD}");
    let [a, b, c, d] = LENS_QUAD.map(|v| add(v, eye));
    front.extend([[a, b, c], [a, c, d]].map(|q| (LENS, q, [[0.0, 1.0, 0.0]; 3], [[0.0; 2]; 3])));
    for p in jet.pods {
        body_tris.extend(p.tris()?);
    }
    body_tris.extend(jet.blades.iter().flat_map(|&(at, chord, height)| blade(at, chord, height)));
    let front_at = centre(&front);
    nodes.push(Node { name: FRONT_COCKPIT.into(), at: front_at, tris: front });
    let back = add(eye, scale(f15::fg(f15::BACKSEATER), s));
    let eye_rear = [0.0, back[1], back[2]];
    helpers.retain(|h| h.0 != "Camera");
    helpers.push(("Camera".into(), eye));

    // The paint: every skin triangle (FlightGear's livery texture) into our atlas.
    let mut body = Node { name: jet.name.into(), at: [0.0; 3], tris: body_tris };
    let Atlas { img: skin_img, maps, texel, shared } = {
        let mut from = body.tris.len();
        let mut tanks = 0..0;
        for n in &nodes {
            let to = from + n.tris.len();
            if n.name == f15::TANKS_NODE {
                tanks = from..to;
            }
            from = to;
        }
        let mut all: Vec<&mut Tri> =
            body.tris.iter_mut().chain(nodes.iter_mut().flat_map(|n| n.tris.iter_mut())).collect();
        atlas(&mut all, jet, tanks)?
    };
    let triangles = body.tris.len() + nodes.iter().map(|n| n.tris.len()).sum::<usize>();

    let mut jpg = Vec::new();
    image::DynamicImage::ImageRgba8(skin_img.clone())
        .to_rgb8()
        .write_with_encoder(image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpg, 92))?;
    let common = std::fs::read(src.join("common.png"))?;
    let aces = std::fs::read(src.join("aces2.png"))?;
    let patch = std::fs::read(src.join("patch.IAF.jpg"))?;
    let mut shade = std::io::Cursor::new(Vec::new());
    duct_shade().write_to(&mut shade, image::ImageFormat::Png)?;
    let mut images: Vec<(&'static str, Vec<u8>, &'static str)> = vec![
        ("livery", jpg, "image/jpeg"),
        (f15::SHADE, shade.into_inner(), "image/png"),
        ("common.png", common.clone(), "image/png"),
        ("aces2.png", aces.clone(), "image/png"),
        ("patch.IAF.jpg", patch.clone(), "image/jpeg"),
    ];
    if let Some((normal, orm)) = maps {
        for (name, map) in [("livery_normal", normal), ("livery_orm", orm)] {
            let mut png = std::io::Cursor::new(Vec::new());
            map.write_to(&mut png, image::ImageFormat::Png)?;
            images.push((name, png.into_inner(), "image/png"));
        }
    }
    for p in jet.pods {
        let own = glb_images(p.glb)?;
        ensure!(own.len() == 3, "{}: {} images, not colour, normal and ORM", p.name, own.len());
        images.extend([p.name, p.normal, p.orm].into_iter().zip(own).map(|(n, (bytes, mime))| (n, bytes, mime)));
    }
    // Pictures are drawn from the model as made (before write_glb takes the nodes).
    let mut decoded: Vec<(&str, RgbaImage)> = vec![
        ("livery", skin_img),
        (f15::SHADE, duct_shade()),
        ("common.png", image::load_from_memory(&common)?.to_rgba8()),
        ("aces2.png", image::load_from_memory(&aces)?.to_rgba8()),
        ("patch.IAF.jpg", image::load_from_memory(&patch)?.to_rgba8()),
    ];
    // The pods in their paint's grey (their textures are compressed for the game).
    decoded.extend(jet.pods.iter().map(|p| (p.name, RgbaImage::from_pixel(1, 1, Rgba([82, 90, 99, 255])))));
    std::fs::create_dir_all(dir)?;
    pictures(&body, &nodes, &helpers, &decoded, dir, jet)?;

    let canopy_hinge = canopy_hinge(&nodes)?;
    let canopy: Vec<Tri> = nodes
        .iter()
        .filter(|n| n.name == "canopy")
        .flat_map(|n| &n.tris)
        .filter(|t| t.0 != f15::GLASS)
        .cloned()
        .collect();
    let drawn: Vec<String> = nodes.iter().filter(|n| !n.tris.is_empty()).map(|n| n.name.clone()).collect();
    let glb = f15::write_glb(
        body,
        [0.0; 3],
        nodes,
        helpers,
        &images,
        &format!("FlightGear F-15C: Enrique Laso, Richard Harrison, GeneB (GPL-2.0-only); {}", jet.credit),
        true,
    )?;
    let desc = descriptor(&glb, &points, eye, eye_rear, canopy_hinge, jet)?;
    // Not the conformal tanks: hidden until the loadout asks for them (aircraft_model.gd show_conformal_tanks).
    for n in drawn.iter().filter(|n| *n != f15::TANKS_NODE) {
        ensure!(desc["parts"].get(n).is_some(), "{n}: not in the descriptor's parts, so the game would not draw it");
    }
    write(&dir.join(format!("{}.glb", jet.name)), &glb)?;
    write(&dir.join("aircraft.json"), serde_json::to_string_pretty(&desc)?.as_bytes())?;
    write(&dir.join(format!("{}.tail.json", jet.name)), jet.tail.as_bytes())?;
    Ok(Stats {
        triangles,
        bytes: glb.len(),
        texel_mm: texel * 1000.0,
        scale: s,
        shared,
        shift,
        canopy,
        hinge: canopy_hinge,
    })
}

fn write(path: &Path, bytes: &[u8]) -> Result<()> {
    let tmp = path.with_extension("part");
    std::fs::write(&tmp, bytes)?;
    std::fs::rename(&tmp, path)?;
    Ok(())
}

/// To 0.1 px, as f64 (the JSON's digits).
fn round1(v: f32) -> f64 {
    (v as f64 * 10.0).round() / 10.0
}

/// A blade antenna on the centre line: a swept plate 2 cm thick, `at` its root's leading corner, in the skin's paint.
fn blade(at: V, chord: f32, height: f32) -> Vec<Tri> {
    let p = |x: f32, up: f32, aft: f32| add(at, [x, up * height, aft * chord]);
    // The outline: the root's leading and trailing corners, the tip's trailing and leading ones; the leading edge
    // sharp on the centre line, the plate at its thickest behind it.
    let rim = |x: f32| [p(x, 0.0, 0.2), p(x, 0.0, 1.0), p(x, 1.0, 1.0), p(x, 1.0, 0.45)];
    let edge = [p(0.0, 0.0, 0.0), p(0.0, 1.0, 0.3)];
    let (l, r) = (rim(-0.01), rim(0.01));
    let mut faces = vec![[l[0], l[1], l[2]], [l[0], l[2], l[3]], [edge[0], l[0], l[3]], [edge[0], l[3], edge[1]]];
    faces.extend([
        [l[1], r[1], r[2]],
        [l[1], r[2], l[2]],
        [l[3], l[2], r[2]],
        [l[3], r[2], r[3]],
        [edge[1], l[3], r[3]],
    ]);
    faces.extend([[r[0], r[2], r[1]], [r[0], r[3], r[2]], [edge[0], r[3], r[0]], [edge[0], edge[1], r[3]]]);
    let skin = Mat { texture: "livery", rgba: [255; 4], two_sided: true };
    let mid = add(at, [0.0, height / 2.0, chord / 2.0]);
    faces
        .into_iter()
        .map(|mut f| {
            let mut n = norm(cross(sub(f[1], f[0]), sub(f[2], f[0])));
            if dot(n, sub(centre_of(&f), mid)) < 0.0 {
                f.swap(1, 2);
                n = scale(n, -1.0);
            }
            (skin.clone(), f, [n; 3], [[0.0; 2]; 3])
        })
        .collect()
}

fn centre_of(f: &[V; 3]) -> V {
    scale(add(add(f[0], f[1]), f[2]), 1.0 / 3.0)
}

fn centre(tris: &[Tri]) -> V {
    scale(tris.iter().flat_map(|t| t.1).fold([0.0; 3], add), 1.0 / (3 * tris.len().max(1)) as f32)
}

/// The canopy's hinge: its frame's aft end, low on the centre line (the canopy turns up about it).
fn canopy_hinge(nodes: &[Node]) -> Result<V> {
    let c = nodes.iter().find(|n| n.name == "canopy").context("no canopy")?;
    let vs: Vec<V> = c.tris.iter().flat_map(|t| t.1).collect();
    let zmax = vs.iter().map(|v| v[2]).fold(f32::MIN, f32::max);
    let ylo = vs.iter().filter(|v| v[2] > zmax - 0.15).map(|v| v[1]).fold(f32::MAX, f32::min);
    Ok([0.0, ylo, zmax])
}

/// The descriptor: the parts, engines and helpers of the model made (aircraft::describe_glb), our points over them
/// (the eye at the model's seat), the canopy on its hinge, the cockpit cut leaving the front cockpit to the 3D one.
fn descriptor(glb: &[u8], points: &Value, eye: V, eye_rear: V, hinge: V, jet: &Jet) -> Result<Value> {
    let file = format!("{}.glb", jet.name);
    let mut d = crate::aircraft::describe_glb(glb, jet.name, &file, "setup: crates/iaf-tools/src/raam.rs", &[])?;
    let r = |v: V| json!(v.map(|c| (c as f64 * 1e4).round() / 1e4));
    for k in [
        "label",
        "fm_section",
        "type",
        "types",
        "objects",
        "scale",
        "height",
        "gun",
        "end_wing",
        "stations",
        "lugs",
        "rails",
        "landing_light",
        "cockpit_cut",
        "notes",
    ] {
        d[k] = points[k].clone();
    }
    // The Baz's: its speed brake and hook drawn shut too; the fuselage missiles' and the pod's places with the
    // conformal tanks on.
    for k in ["part_rules", "stations_cft", "lugs_cft"] {
        if let Some(v) = points.get(k) {
            d[k] = v.clone();
        }
    }
    d["model"] = json!(file);
    d["source"] = json!(jet.source);
    d["eye"] = r(eye);
    if jet.two_seat {
        d["eye_rear"] = r(eye_rear);
    }
    // Hinged aft: about +x its front edge rises.
    d["parts"]["canopy"] = json!({"id": 22, "pivot": r(hinge), "axis": [1.0, 0.0, 0.0], "hinge": r(hinge)});
    for (k, at) in [("pilot", eye), ("pilotB", eye_rear)] {
        if d["parts"].get(k).is_some() {
            d["parts"][k]["pivot"] = r(at);
        }
    }
    // Parts of ours, which AircraftModel draws only when they are listed: the tub (always), the seats (as their crew),
    // the gear's doors shut (with the gear up).
    d["parts"][FRONT_COCKPIT] = json!({"id": 0x95, "axis": null});
    d["part_rules"][FRONT_COCKPIT] = json!({"visible": true});
    for (seat, crew) in SEATS.into_iter().zip(CREW) {
        if d["parts"].get(crew).is_some() {
            d["parts"][seat] = json!({"id": d["parts"][crew]["id"], "axis": null});
        }
    }
    d["parts"][DOORS_UP] = json!({"id": iaf_flight::model_pose::LDG_DOORS_UP, "axis": null});
    let listed = d["parts"].clone();
    d["dropped"].as_array_mut().context("dropped")?.retain(|n| listed.get(n.as_str().unwrap_or("")).is_none());
    let drop = d["cockpit_cut"]["drop"].as_array_mut().context("cockpit_cut.drop")?;
    for part in [FRONT_COCKPIT, SEATS[0], DOORS_UP] {
        if !drop.contains(&json!(part)) {
            drop.push(json!(part));
        }
    }
    Ok(d)
}

/// The airframe's frame of the paint (x right, y forward, z up) from the model's (x right, y up, z aft).
fn paint_frame(v: V) -> V {
    [v[0], -v[2], v[1]]
}

/// The faces of the single-seat canopy's deck are larger than this (m²), its frame's undersides smaller.
const DECK_FACE: f32 = 0.05;
/// Where the wings are stretched from (|x|, m): just outboard of the fuselage and the conformal tanks (2.17 m), so only
/// FlightGear's wings (12.55 m across) and their tip lights are stretched to the real span (13.05 m, [`HALF_SPAN`]).
const WING_ROOT: f32 = 2.2;
/// The moving parts on the wing, stretched with it.
const WING_PARTS: &[&str] = &["AilerL", "AilerR", "FlapL", "FlapR"];
/// FlightGear's objects outboard of the wing's root that keep their size: the wing pylons (on our stations) with
/// their launchers.
const WING_KEEP: &[&str] = &["su59-l", "su59-r", f15::LAUNCHER[0], f15::LAUNCHER[1]];
/// The stabilators: stretched from their inner edge (|x| 1.78 m) to 4.30 m, their tips' place on the 2016 plan view
/// (FlightGear's reach 4.19 m).
const STAB_PARTS: &[&str] = &["ElevaL", "ElevaR"];
const STAB_ROOT: f32 = 1.78;
const STAB_HALF_SPAN: f32 = 4.30;

/// A point outboard of `r` (|x|, m) moved `k` times as far from it.
fn widen_at(v: V, r: f32, k: f32) -> V {
    let a = v[0].abs();
    if a <= r {
        return v;
    }
    [v[0].signum() * (r + (a - r) * k), v[1], v[2]]
}

/// A triangle stretched by [`widen_at`], its outboard corners' normals with it.
fn widen(t: &mut Tri, r: f32, k: f32) {
    for c in 0..3 {
        if t.1[c][0].abs() > r {
            t.2[c] = norm([t.2[c][0] / k, t.2[c][1], t.2[c][2]]);
        }
        t.1[c] = widen_at(t.1[c], r, k);
    }
}

/// A chart: triangles projected on one plane, its size and place in the atlas (px).
struct Chart {
    tris: Vec<usize>,
    /// The plane's axes (u, v) in the model's frame.
    axes: (V, V),
    lo: [f32; 2],
    size: [f32; 2],
    /// Its triangles on the plane (m from `lo`).
    flat: Vec<[[f32; 2]; 3]>,
    density: f32,
    at: [f32; 2],
}

/// The packing's cell (px): charts are placed on a grid of these, each chart's cells those its triangles reach with
/// [`MARGIN`] round them.
const CELL: f32 = 8.0;

/// Places every chart in the atlas at `px_m` px a metre: the larger first, each at the first free place (row by row)
/// its cells fit; false when one does not fit.
fn pack(charts: &mut [Chart], px_m: f32) -> bool {
    let g = (ATLAS as f32 / CELL) as usize;
    let mut grid = vec![false; g * g];
    for c in charts.iter_mut() {
        let d = px_m * c.density;
        // The chart's cells: local px (coord - lo) * d + CELL, cell (cx, cy) covering [cx, cx + 1) * CELL.
        let (w, h) = (((c.size[0] * d) / CELL).ceil() as usize + 2, ((c.size[1] * d) / CELL).ceil() as usize + 2);
        if w > g || h > g {
            return false;
        }
        let mut mask = vec![false; w * h];
        for t in &c.flat {
            let px = t.map(|q| [q[0] * d + CELL, q[1] * d + CELL]);
            let x0 = (px.iter().map(|q| q[0]).fold(f32::MAX, f32::min) / CELL - 1.0).floor().max(0.0) as usize;
            let x1 = ((px.iter().map(|q| q[0]).fold(f32::MIN, f32::max) / CELL + 1.0).ceil() as usize).min(w);
            let y0 = (px.iter().map(|q| q[1]).fold(f32::MAX, f32::min) / CELL - 1.0).floor().max(0.0) as usize;
            let y1 = ((px.iter().map(|q| q[1]).fold(f32::MIN, f32::max) / CELL + 1.0).ceil() as usize).min(h);
            for cy in y0..y1 {
                for cx in x0..x1 {
                    let q = [(cx as f32 + 0.5) * CELL, (cy as f32 + 0.5) * CELL];
                    if !mask[cy * w + cx] && bary(&px, q, CELL * 0.71 + MARGIN).is_some() {
                        mask[cy * w + cx] = true;
                    }
                }
            }
        }
        let cells: Vec<(usize, usize)> = (0..w * h).filter(|&i| mask[i]).map(|i| (i % w, i / w)).collect();
        let mut placed = None;
        'search: for y in 0..=g - h {
            for x in 0..=g - w {
                if cells.iter().all(|&(cx, cy)| !grid[(y + cy) * g + x + cx]) {
                    placed = Some((x, y));
                    break 'search;
                }
            }
        }
        let Some((x, y)) = placed else { return false };
        for &(cx, cy) in &cells {
            grid[(y + cy) * g + x + cx] = true;
        }
        c.at = [x as f32 * CELL + CELL, y as f32 * CELL + CELL];
    }
    true
}

/// What [`atlas`] paints.
struct Atlas {
    img: RgbaImage,
    /// The normal and ORM maps, half the atlas's size.
    maps: Option<(image::RgbImage, image::RgbImage)>,
    texel: f32,
    shared: f32,
}

/// The classes of the fuselage's sides ahead of the wing ([`Jet::side_boost`]) are this much higher.
const NEAR: usize = 6;

/// Paints the skin triangles (texture "livery") into a new atlas: each triangle's charts by its normal's main axis
/// and its neighbours along edges, each chart projected on that axis's plane and packed ([`pack`]) at one density
/// (the fins' outer faces [`FIN_BOOST`] times it), then every covered texel coloured by [`Jet::colour`] at its
/// place on the jet. The triangles' uvs are rewritten. Returns the atlas, the texel's size (m) and the share of
/// texels two triangles fall on (a chart folding over itself), with the normal and ORM maps of [`Jet::surface`].
/// `tanks`: the triangles of the conformal tanks' own node.
fn atlas(tris: &mut [&mut Tri], jet: &Jet, tanks: std::ops::Range<usize>) -> Result<Atlas> {
    let skin: Vec<usize> = (0..tris.len()).filter(|&i| tris[i].0.texture == "livery").collect();
    ensure!(!skin.is_empty(), "no skin triangles");
    let face = |t: &Tri| cross(sub(t.1[1], t.1[0]), sub(t.1[2], t.1[0]));
    let class = |t: &Tri| -> usize {
        let n = face(t);
        let k = (0..3).max_by(|&a, &b| n[a].abs().total_cmp(&n[b].abs())).unwrap_or(0);
        let c = 2 * k + (n[k] < 0.0) as usize;
        let m = scale(add(add(t.1[0], t.1[1]), t.1[2]), 1.0 / 3.0);
        let near = jet.side_boost > 1.0 && k == 0 && m[2] < -0.8 && m[0].abs() < 2.25 && m[0] * n[0] > 0.0;
        if near { c + NEAR } else { c }
    };
    let axes_of = |c: usize| -> (V, V) {
        match c % NEAR / 2 {
            0 => ([0.0, 0.0, 1.0], [0.0, 1.0, 0.0]),
            1 => ([1.0, 0.0, 0.0], [0.0, 0.0, 1.0]),
            _ => ([1.0, 0.0, 0.0], [0.0, 1.0, 0.0]),
        }
    };
    let ro: Vec<&Tri> = tris.iter().map(|t| &**t).collect();
    // Charts that fold over themselves give up their overlapping triangles, which chart again (alone at the last).
    let mut groups = Vec::new();
    let mut todo = join(&ro, &skin, &class);
    for round in 0..6 {
        let mut spill = Vec::new();
        for g in todo {
            let axes = axes_of(class(ro[g[0]]));
            let (keep, out) = untangle(&ro, g, axes);
            groups.push(keep);
            spill.extend(out);
        }
        if spill.is_empty() {
            break;
        }
        todo = if round < 4 { join(&ro, &spill, &class) } else { spill.into_iter().map(|i| vec![i]).collect() };
    }
    let mut charts: Vec<Chart> = groups
        .into_iter()
        .map(|ts| {
            let c = class(tris[ts[0]]);
            let axes = axes_of(c);
            let (mut lo, mut hi) = ([f32::MAX; 2], [f32::MIN; 2]);
            for &i in &ts {
                for p in tris[i].1 {
                    let q = [dot(p, axes.0), dot(p, axes.1)];
                    lo = [lo[0].min(q[0]), lo[1].min(q[1])];
                    hi = [hi[0].max(q[0]), hi[1].max(q[1])];
                }
            }
            // The fins' outer faces: high, |x| about the fins', facing outboard.
            let m = centre(&ts.iter().map(|&i| tris[i].clone()).collect::<Vec<_>>());
            let fin = c % NEAR / 2 == 0
                && m[1] > 0.6
                && m[2] > 4.0
                && (m[0].abs() - raam_paint::FIT.fin_x).abs() < 0.3
                && (c % 2 == 0) == (m[0] > 0.0);
            let flat =
                ts.iter().map(|&i| tris[i].1.map(|p| [dot(p, axes.0) - lo[0], dot(p, axes.1) - lo[1]])).collect();
            Chart {
                tris: ts,
                axes,
                lo,
                size: [hi[0] - lo[0], hi[1] - lo[1]],
                flat,
                density: if fin {
                    FIN_BOOST
                } else if c >= NEAR {
                    jet.side_boost
                } else {
                    1.0
                },
                at: [0.0; 2],
            }
        })
        .collect();
    charts.sort_by(|a, b| (b.size[0] * b.size[1] * b.density).total_cmp(&(a.size[0] * a.size[1] * a.density)));
    // The density (px a metre): the largest at which every chart fits (between a third and all of the atlas filled).
    let area: f32 = charts.iter().map(|c| c.size[0] * c.size[1] * c.density * c.density).sum();
    let full = (ATLAS as f32).powi(2);
    // The charts' boxes overlap where their shapes leave room: with some charts denser more than one atlas's area fits.
    let room = if jet.side_boost > 1.0 { 1.6 } else { 1.0 };
    let (mut lo, mut hi) = ((0.2 * full / area).sqrt(), (room * full / area).sqrt());
    ensure!(pack(&mut charts, lo), "the atlas does not fit");
    for _ in 0..10 {
        let mid = (lo + hi) / 2.0;
        if pack(&mut charts, mid) { lo = mid } else { hi = mid }
    }
    let px_m = lo;
    ensure!(pack(&mut charts, px_m), "the atlas does not fit");
    // The uvs, and which triangle covers each texel.
    let n = ATLAS as usize;
    let mut owner = vec![u32::MAX; n * n];
    let mut inside = vec![false; n * n];
    let mut shared = 0usize;
    for c in &charts {
        let d = px_m * c.density;
        for &i in &c.tris {
            let px: [[f32; 2]; 3] = tris[i]
                .1
                .map(|p| [c.at[0] + (dot(p, c.axes.0) - c.lo[0]) * d, c.at[1] + (dot(p, c.axes.1) - c.lo[1]) * d]);
            tris[i].3 = px.map(|q| [q[0] / ATLAS as f32, q[1] / ATLAS as f32]);
            tris[i].0.texture = "livery";
            // Every texel the triangle touches (its centre inside, or within half a texel of its edge).
            let x0 = px.iter().map(|q| q[0]).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
            let x1 = (px.iter().map(|q| q[0]).fold(f32::MIN, f32::max).ceil() as usize).min(n);
            let y0 = px.iter().map(|q| q[1]).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
            let y1 = (px.iter().map(|q| q[1]).fold(f32::MIN, f32::max).ceil() as usize).min(n);
            for y in y0..y1 {
                for x in x0..x1 {
                    let q = [x as f32 + 0.5, y as f32 + 0.5];
                    if bary(&px, q, 0.0).is_some() {
                        shared += inside[y * n + x] as usize;
                        inside[y * n + x] = true;
                        owner[y * n + x] = i as u32;
                    } else if owner[y * n + x] == u32::MAX && bary(&px, q, 0.7).is_some() {
                        owner[y * n + x] = i as u32;
                    }
                }
            }
        }
    }
    // Each covered texel's colour at its place (rows in parallel).
    let rows: Vec<Vec<([u8; 3], [f32; 3])>> = (0..n)
        .into_par_iter()
        .map(|y| {
            (0..n)
                .map(|x| {
                    let i = owner[y * n + x];
                    if i == u32::MAX {
                        return ([0, 0, 0], PLAIN);
                    }
                    let t = &*tris[i as usize];
                    let px = t.3.map(|q| [q[0] * ATLAS as f32, q[1] * ATLAS as f32]);
                    let l = bary_any(&px, [x as f32 + 0.5, y as f32 + 0.5]);
                    let p = add(add(scale(t.1[0], l[0]), scale(t.1[1], l[1])), scale(t.1[2], l[2]));
                    let mut nr = norm(add(add(scale(t.2[0], l[0]), scale(t.2[1], l[1])), scale(t.2[2], l[2])));
                    if dot(nr, nr) < 0.5 {
                        nr = norm(face(t));
                    }
                    let (p, nr) = (paint_frame(p), paint_frame(nr));
                    let fit = raam_paint::Fit { tank: tanks.contains(&(i as usize)), ..raam_paint::FIT };
                    ((jet.colour)(p, nr, &fit).map(raster::srgb), jet.surface.map_or(PLAIN, |s| s(p, nr, &fit)))
                })
                .collect()
        })
        .collect();
    let maps = jet.surface.map(|_| relief_maps(&rows));
    let mut img = RgbaImage::new(ATLAS, ATLAS);
    let mut known = vec![false; n * n];
    for (y, row) in rows.iter().enumerate() {
        for (x, (c, _)) in row.iter().enumerate() {
            if owner[y * n + x] != u32::MAX {
                img.put_pixel(x as u32, y as u32, Rgba([c[0], c[1], c[2], 255]));
                known[y * n + x] = true;
            }
        }
    }
    let marked: Vec<f15::Skin> = skin.iter().map(|&i| (tris[i].1, tris[i].2, tris[i].3)).collect();
    f15::paint(&mut img, &marked, jet.marks)?;
    // The margins take their neighbours' colour (the mipmaps read past a chart's edge).
    for _ in 0..MARGIN as usize {
        let was = known.clone();
        for y in 0..n {
            for x in 0..n {
                if was[y * n + x] {
                    continue;
                }
                let mut acc = [0u32; 3];
                let mut k = 0;
                for (dx, dy) in [(-1i32, 0i32), (1, 0), (0, -1), (0, 1)] {
                    let (xx, yy) = (x as i32 + dx, y as i32 + dy);
                    if xx >= 0
                        && yy >= 0
                        && (xx as usize) < n
                        && (yy as usize) < n
                        && was[yy as usize * n + xx as usize]
                    {
                        let p = img.get_pixel(xx as u32, yy as u32);
                        acc = [acc[0] + p[0] as u32, acc[1] + p[1] as u32, acc[2] + p[2] as u32];
                        k += 1;
                    }
                }
                if let [Some(r), Some(g), Some(b)] = acc.map(|a| a.checked_div(k)) {
                    img.put_pixel(x as u32, y as u32, Rgba([r as u8, g as u8, b as u8, 255]));
                    known[y * n + x] = true;
                }
            }
        }
    }
    let covered = inside.iter().filter(|&&b| b).count().max(1);
    Ok(Atlas { img, maps, texel: 1.0 / px_m, shared: shared as f32 / covered as f32 })
}

/// A plain skin's height, roughness and metal (outside the charts).
const PLAIN: [f32; 3] = [0.5, 0.58, 0.03];

/// The normal map (OpenGL: green up) and the occlusion / roughness / metal map of the atlas's texels, at half its
/// size, as the F-16s' paint makes them (tools/f16/sufa_paint.py `paint`: a joint's cut leans the light by about 25
/// degrees at its walls).
fn relief_maps(rows: &[Vec<([u8; 3], [f32; 3])>]) -> (image::RgbImage, image::RgbImage) {
    const LEAN: f32 = 1.5;
    let n = rows.len();
    let h = |x: usize, y: usize| rows[y.min(n - 1)][x.min(n - 1)].1[0];
    let half = (n / 2) as u32;
    let four = |x: u32, y: u32| [(0, 0), (1, 0), (0, 1), (1, 1)].map(|(i, j)| (2 * x as usize + i, 2 * y as usize + j));
    let byte = |v: f32| (v.clamp(0.0, 1.0) * 255.0).round() as u8;
    let normal = image::RgbImage::from_fn(half, half, |x, y| {
        let mut s = [0.0, 0.0, 4.0];
        for (i, j) in four(x, y) {
            s[0] -= (h(i + 1, j) - h(i.saturating_sub(1), j)) / 2.0 * LEAN;
            s[1] += (h(i, j + 1) - h(i, j.saturating_sub(1))) / 2.0 * LEAN;
        }
        image::Rgb(norm(s).map(|v| byte(v * 0.5 + 0.5)))
    });
    let orm = image::RgbImage::from_fn(half, half, |x, y| {
        let sum = |k: usize| four(x, y).iter().map(|&(i, j)| rows[j][i].1[k]).sum::<f32>() / 4.0;
        image::Rgb([255, byte(sum(1)), byte(sum(2))])
    });
    (normal, orm)
}

/// The triangles `ids` joined into charts: those of one class (`class`: the normal's main axis and its sign) that
/// share an edge (corners matched to 0.1 mm).
fn join(tris: &[&Tri], ids: &[usize], class: &dyn Fn(&Tri) -> usize) -> Vec<Vec<usize>> {
    let key = |v: V| v.map(|c| (c * 1e4).round() as i64);
    let mut parent: Vec<usize> = (0..ids.len()).collect();
    fn find(p: &mut [usize], mut i: usize) -> usize {
        while p[i] != i {
            p[i] = p[p[i]];
            i = p[i];
        }
        i
    }
    let mut edges: HashMap<([i64; 3], [i64; 3], usize), usize> = HashMap::new();
    for (si, &i) in ids.iter().enumerate() {
        let c = class(tris[i]);
        for k in 0..3 {
            let (a, b) = (key(tris[i].1[k]), key(tris[i].1[(k + 1) % 3]));
            let e = if a < b { (a, b, c) } else { (b, a, c) };
            if let Some(&o) = edges.get(&e) {
                let (ra, rb) = (find(&mut parent, si), find(&mut parent, o));
                parent[ra] = rb;
            } else {
                edges.insert(e, si);
            }
        }
    }
    let mut groups: HashMap<usize, Vec<usize>> = HashMap::new();
    for (si, &id) in ids.iter().enumerate() {
        let r = find(&mut parent, si);
        groups.entry(r).or_default().push(id);
    }
    let mut out: Vec<Vec<usize>> = groups.into_values().collect();
    out.sort();
    out
}

/// A chart's triangles drawn on its plane at 5 mm a cell, in order: (those that fall on no other's cells, those
/// that do).
fn untangle(tris: &[&Tri], ids: Vec<usize>, axes: (V, V)) -> (Vec<usize>, Vec<usize>) {
    const PX_M: f32 = 200.0;
    let flat: Vec<[[f32; 2]; 3]> =
        ids.iter().map(|&i| tris[i].1.map(|p| [dot(p, axes.0) * PX_M, dot(p, axes.1) * PX_M])).collect();
    let lo = flat.iter().flatten().fold([f32::MAX; 2], |m, q| [m[0].min(q[0]), m[1].min(q[1])]);
    let hi = flat.iter().flatten().fold([f32::MIN; 2], |m, q| [m[0].max(q[0]), m[1].max(q[1])]);
    let (w, h) = ((hi[0] - lo[0]).ceil() as usize + 1, (hi[1] - lo[1]).ceil() as usize + 1);
    let mut grid = vec![false; w * h];
    let (mut keep, mut out) = (Vec::new(), Vec::new());
    for (k, t) in flat.iter().enumerate() {
        let t = t.map(|q| [q[0] - lo[0], q[1] - lo[1]]);
        let x0 = t.iter().map(|q| q[0]).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
        let x1 = (t.iter().map(|q| q[0]).fold(f32::MIN, f32::max).ceil() as usize).min(w);
        let y0 = t.iter().map(|q| q[1]).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
        let y1 = (t.iter().map(|q| q[1]).fold(f32::MIN, f32::max).ceil() as usize).min(h);
        let cells: Vec<usize> = (y0..y1)
            .flat_map(|y| (x0..x1).map(move |x| (x, y)))
            .filter(|&(x, y)| bary(&t, [x as f32 + 0.5, y as f32 + 0.5], -0.25).is_some())
            .map(|(x, y)| y * w + x)
            .collect();
        if cells.iter().any(|&c| grid[c]) {
            out.push(ids[k]);
        } else {
            cells.iter().for_each(|&c| grid[c] = true);
            keep.push(ids[k]);
        }
    }
    (keep, out)
}

/// The barycentric weights of `q` in triangle `t` (2D), when inside it or within `slack` px of it (a negative slack:
/// that far inside).
fn bary(t: &[[f32; 2]; 3], q: [f32; 2], slack: f32) -> Option<[f32; 3]> {
    let l = bary_any(t, q);
    let area2 = ((t[1][0] - t[0][0]) * (t[2][1] - t[0][1]) - (t[2][0] - t[0][0]) * (t[1][1] - t[0][1])).abs();
    if area2 < 1e-9 {
        return None;
    }
    // A weight of -e is a distance of about e × (twice the area / the opposite edge's length).
    let ok = (0..3).all(|k| {
        let (a, b) = (t[(k + 1) % 3], t[(k + 2) % 3]);
        let len = ((b[0] - a[0]).powi(2) + (b[1] - a[1]).powi(2)).sqrt().max(1e-6);
        l[k] * area2 / len >= -slack
    });
    ok.then_some(l)
}

fn bary_any(t: &[[f32; 2]; 3], q: [f32; 2]) -> [f32; 3] {
    let den = (t[1][1] - t[2][1]) * (t[0][0] - t[2][0]) + (t[2][0] - t[1][0]) * (t[0][1] - t[2][1]);
    if den.abs() < 1e-12 {
        return [1.0 / 3.0; 3];
    }
    let l0 = ((t[1][1] - t[2][1]) * (q[0] - t[2][0]) + (t[2][0] - t[1][0]) * (q[1] - t[2][1])) / den;
    let l1 = ((t[2][1] - t[0][1]) * (q[0] - t[2][0]) + (t[0][0] - t[2][0]) * (q[1] - t[2][1])) / den;
    [l0, l1, 1.0 - l0 - l1]
}

/// The Arming art's frame (menu px, docs/adding-a-plane.md §5): 454 × 357, made 4 times larger; the F-15I's 13.05 m
/// span at 32 px a metre with the jet's origin at (227, 160), as the F-16's art (tools/plane/kit.py ARM_SIZE).
const ARM_SIZE: (usize, usize) = (454, 357);
const ARM_SCALE: usize = 4;
const ARM_PX_M: f32 = 32.0;
const ARM_CENTRE: (f32, f32) = (227.0, 160.0);
/// The front view's light (ambient and sun; the sun from the front, above and the jet's right): set so the art's mean
/// shade matches the other extra planes' front views (tools/plane/kit.py arm_front_view: Blender, sun 4, world 0.35).
const ARM_AMBIENT: f32 = 0.045;
const ARM_SUN: f32 = 0.16;
/// The arming art's two greens (sRGB 0..1; kit.py ARM_DARK / ARM_LIGHT).
const ARM_DARK: [f32; 3] = [0.03, 0.08, 0.02];
const ARM_LIGHT: [f32; 3] = [0.42, 0.7, 0.36];
/// The briefing drawing's scale (px a metre), supersampling and line colour (sRGB; modern-iaf/docs/front-end.md §10).
const DRAW_PX_M: f32 = 90.0;
const DRAW_SS: usize = 2;
const DRAW_LINE: [u8; 3] = [0xdf, 0xe3, 0xe8];
/// The F-15I's stations on the drawing, by the unit record's numbers (modern-iaf/data/db/units/f15i.json `positions`):
/// 1..9 from the left wing, the engine's pylons A..I. The wing pylons' rails 1 / 9, the wing pylons 2 / 8 (the real
/// 2 and 8), the CFTs' lower rear and front racks 3 / 7 and 4 / 6 (one place each side from ahead), the centreline 5.
const DRAW_STATIONS: &[(&str, &str)] = &[
    ("1", "StationA"),
    ("2", "StationB"),
    ("3", "StationC"),
    ("4", "StationD"),
    ("5", "StationE"),
    ("6", "StationF"),
    ("7", "StationG"),
    ("8", "StationH"),
    ("9", "StationI"),
];

/// The model's triangles as it stands on the ground (every part at rest, the closed gear doors left out), for the
/// pictures.
fn standing<'a>(body: &'a Node, nodes: &'a [Node]) -> Vec<&'a Tri> {
    body.tris
        .iter()
        .chain(nodes.iter().filter(|n| n.name != "LdgDrUp" && n.name != f15::TANKS_NODE).flat_map(|n| n.tris.iter()))
        .collect()
}

/// The pictures made from the model, into `dir`: `arm_front.png` and `arm_front.json` (the Arming screen's front view
/// in its greens, mirrored as the original's art, with the stations' leader points: arm.json's `front`), `front.png`
/// and `front.json` (the briefing's front drawing: light lines where the surface turns or ends, and the stations'
/// places), `hangar.png` (the Hangar's still: the jet from ahead and to its left, lit, on a clear ground).
fn pictures(
    body: &Node,
    nodes: &[Node],
    helpers: &[(String, V)],
    tex: &[(&str, RgbaImage)],
    dir: &Path,
    jet: &Jet,
) -> Result<()> {
    let tris = standing(body, nodes);
    let textures: raster::Textures = tex.iter().map(|(k, v)| (*k, v)).collect();
    let helper = |n: &str| helpers.iter().find(|h| h.0 == n).map(|h| h.1);

    // The Arming art: from ahead, orthographic, the jet's origin at ARM_CENTRE.
    let (w, h) = (ARM_SIZE.0 * ARM_SCALE, ARM_SIZE.1 * ARM_SCALE);
    let mut cam = Camera::looking([0.0, 0.0, -40.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0], w, h, true);
    cam.ortho = Some(1.0 / (ARM_PX_M * ARM_SCALE as f32));
    cam.centre = (ARM_CENTRE.0 * ARM_SCALE as f32, ARM_CENTRE.1 * ARM_SCALE as f32);
    let g = raster::draw(&tris, &textures, &cam);
    let sun = norm([-0.35, 0.65, -0.65]);
    let img = RgbaImage::from_fn(w as u32, h as u32, |x, y| {
        let p = g[y as usize * w + x as usize];
        if !p.covered {
            return Rgba([0, 0, 0, 0]);
        }
        let light = ARM_AMBIENT + ARM_SUN * dot(p.normal, sun).max(0.0);
        let s = [0, 1, 2].map(|k| raster::srgb(p.albedo[k] * light) as f32 / 255.0);
        let lum = ((s[0] * 0.30 + s[1] * 0.59 + s[2] * 0.11) * 2.0).clamp(0.0, 1.0).powf(1.1);
        let c = [0, 1, 2].map(|k| ((ARM_DARK[k] * (1.0 - lum) + ARM_LIGHT[k] * lum) * 255.0).round() as u8);
        Rgba([c[0], c[1], c[2], 255])
    });
    img.save(dir.join("arm_front.png"))?;
    let leaders: Vec<Value> = "ABCDEFGHI"
        .chars()
        .map(|c| {
            let p = helper(&format!("Station{c}")).unwrap_or([0.0; 3]);
            let (x, y, _) = cam.project(p);
            json!([round1(x / ARM_SCALE as f32), round1(y / ARM_SCALE as f32)])
        })
        .collect();
    write(&dir.join("arm_front.json"), serde_json::to_string(&json!({"points": leaders}))?.as_bytes())?;

    // The front drawing: from ahead, orthographic, the model's box and 0.3 m round it.
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    for t in &tris {
        for p in t.1 {
            lo = [0, 1, 2].map(|k| lo[k].min(p[k]));
            hi = [0, 1, 2].map(|k| hi[k].max(p[k]));
        }
    }
    let m = 0.3;
    let k = DRAW_PX_M * DRAW_SS as f32;
    let (w, h) = (((hi[0] - lo[0] + 2.0 * m) * k).ceil() as usize, ((hi[1] - lo[1] + 2.0 * m) * k).ceil() as usize);
    let c = [(lo[0] + hi[0]) / 2.0, (lo[1] + hi[1]) / 2.0];
    let mut cam = Camera::looking([c[0], c[1], -40.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0], w, h, false);
    cam.ortho = Some(1.0 / k);
    let g = raster::draw(&tris, &textures, &cam);
    let edge = |a: &Px, b: &Px| -> bool {
        a.covered != b.covered
            || (a.covered && b.covered && (0..3).map(|i| (a.normal[i] - b.normal[i]).abs() * 0.5).sum::<f32>() > 0.175)
    };
    let mut lines = RgbaImage::new(w as u32, h as u32);
    let r = 2i32;
    for y in 0..h - 1 {
        for x in 0..w - 1 {
            let a = &g[y * w + x];
            if edge(a, &g[y * w + x + 1]) || edge(a, &g[(y + 1) * w + x]) {
                for dy in -r..=r {
                    for dx in -r..=r {
                        if dx * dx + dy * dy <= r * r {
                            let (xx, yy) =
                                ((x as i32 + dx).clamp(0, w as i32 - 1), (y as i32 + dy).clamp(0, h as i32 - 1));
                            lines.put_pixel(
                                xx as u32,
                                yy as u32,
                                Rgba([DRAW_LINE[0], DRAW_LINE[1], DRAW_LINE[2], 255]),
                            );
                        }
                    }
                }
            }
        }
    }
    raster::shrink(&lines, DRAW_SS as u32).save(dir.join("front.png"))?;
    let mut stations = serde_json::Map::new();
    for (n, st) in DRAW_STATIONS {
        let (x, y, _) = cam.project(helper(st).with_context(|| format!("no {st}"))?);
        stations.insert(n.to_string(), json!([round1(x / DRAW_SS as f32), round1(y / DRAW_SS as f32)]));
    }
    let meta = json!({
        "_doc": format!("The {}'s front view, made by setup (crates/iaf-tools/src/raam.rs): the image and the stations' places on it (px).", jet.who),
        "image": "front.png",
        "px_per_m": DRAW_PX_M,
        "stations": stations,
    });
    write(&dir.join("front.json"), serde_json::to_string_pretty(&meta)?.as_bytes())?;

    // The Hangar's still: from ahead and to the jet's left, a little above, lit by a high sun from the front left.
    let (w, h) = (1920 * 2, 1080 * 2);
    let mid = [0.0, -0.6, 0.0];
    let from = add(mid, [-17.0, 5.5, -14.0]);
    let mut cam = Camera::looking(from, sub(mid, from), [0.0, 1.0, 0.0], w, h, false);
    cam.fov = 0.62;
    let g = raster::draw(&tris, &textures, &cam);
    let sun = norm([-0.5, 0.8, -0.35]);
    let img = RgbaImage::from_fn(w as u32, h as u32, |x, y| {
        let p = g[y as usize * w + x as usize];
        if !p.covered {
            return Rgba([0, 0, 0, 0]);
        }
        let sky = 0.45 + 0.25 * p.normal[1];
        let light = sky + 1.1 * dot(p.normal, sun).max(0.0);
        let c = [0, 1, 2].map(|k| raster::srgb(p.albedo[k] * light));
        Rgba([c[0], c[1], c[2], (p.albedo[3] * 255.0).round().max(200.0) as u8])
    });
    let small = raster::shrink(&img, 2);
    let (x0, y0, x1, y1) = raster::content_box(&small, 6);
    image::imageops::crop_imm(&small, x0, y0, x1 - x0, y1 - y0).to_image().save(dir.join("hangar.png"))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn our_parts_and_points_read() {
        let n = read_glb(PARTS).unwrap();
        for leg in ["LdgF", "LdgL", "LdgR"] {
            assert!(n.iter().any(|x| x.name == leg && x.tris.len() > 500), "{leg}");
        }
        assert!(n[0].tris.len() > 100, "the pods' pylons in the root");
        for p in PODS {
            assert!(p.tris().unwrap().len() > 500 && glb_images(p.glb).unwrap().len() == 3, "{}", p.name);
        }
        let hud = n.iter().find(|x| x.name == HUD).expect("the HUD");
        assert!(hud.tris.iter().any(|t| t.0.rgba[3] < 255), "the combiner's glass blended");
        assert!(hud.tris.iter().flat_map(|t| t.1).all(|v| v[0].abs() < 0.2 && v[2] < -0.6 && v[2] > -0.8), "ahead");
        for h in ["StationB", "StationE", "StationH", "EndWingL", "LdgL1", "height"] {
            assert!(n.iter().any(|x| x.name == h && x.tris.is_empty()), "{h}");
        }
        let p: Value = serde_json::from_str(RAAM.points).unwrap();
        assert!(p["cockpit_cut"]["drop"].is_array() && p["stations"]["StationE"].is_array());
    }

    /// The roundels land where MARKS puts them, through the detailed F-15C's painter: a 1 m square of skin facing out
    /// round the nose roundel's centre takes its navy star in the middle and white ring, its corners untouched, on
    /// both sides; and a square facing up round the wing's, the star's points outboard.
    #[test]
    fn roundels_land_in_place() {
        let grey = Rgba([128, 128, 128, 255]);
        let square = |c: V, a: V, b: V, n: V| -> Vec<f15::Skin> {
            let q = |s: f32, t: f32| add(c, add(scale(a, s), scale(b, t)));
            let n = [n; 3];
            vec![
                ([q(-0.5, -0.5), q(0.5, -0.5), q(0.5, 0.5)], n, [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0]]),
                ([q(-0.5, -0.5), q(0.5, 0.5), q(-0.5, 0.5)], n, [[0.0, 0.0], [1.0, 1.0], [0.0, 1.0]]),
            ]
        };
        let side = MARKS[0].at;
        let wing = MARKS[1].at;
        for (skin, on_wing) in [
            (square(side, [0.0, 0.0, 1.0], [0.0, -1.0, 0.0], [-1.0, 0.0, 0.0]), false),
            (square([-side[0], side[1], side[2]], [0.0, 0.0, 1.0], [0.0, -1.0, 0.0], [1.0, 0.0, 0.0]), false),
            (square(wing, [1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]), true),
        ] {
            let mut img = RgbaImage::from_pixel(64, 64, grey);
            f15::paint(&mut img, &skin, MARKS).unwrap();
            let at = |s: f32, t: f32| *img.get_pixel(((s + 0.5) * 64.0) as u32, ((t + 0.5) * 64.0) as u32);
            let (mid, ring, corner) = (at(0.0, 0.0), at(0.0, 0.27), at(0.45, 0.45));
            let navy = |p: Rgba<u8>| p[2] > p[0] + 50 && p[0] < 40;
            assert!(navy(mid), "star {mid:?}");
            assert!(ring[0] > 220 && ring[2] > 220, "ring {ring:?}");
            assert_eq!(corner, grey, "corner");
            if on_wing {
                // 0.2 m out: a point of the star along the span, the white between two points fore and aft.
                let (out, aft) = (at(0.2, 0.0), at(0.0, 0.2));
                assert!(navy(out), "a point outboard {out:?}");
                assert!(aft[0] > 220, "white aft {aft:?}");
            }
        }
    }

    /// Every surface inside the intakes, ahead of the fans, takes its light by its depth: none in the full sky's.
    fn shaded_ducts(glb: &[u8], body: &GlbNode) {
        let n = u32::from_le_bytes(glb[12..16].try_into().unwrap()) as usize;
        let j: Value = serde_json::from_slice(&glb[20..20 + n]).unwrap();
        let shade = j["materials"].as_array().unwrap().iter().filter(|m| m.get("occlusionTexture").is_some());
        assert!(shade.count() >= 1, "the duct's material holds the shade as occlusion");
        let inside = |t: &&Tri| {
            t.1.iter().all(|v| {
                (0.55..1.45).contains(&v[0].abs()) && (-0.6..0.55).contains(&v[1]) && (-2.4..DUCT_END).contains(&v[2])
            })
        };
        let (shaded, lit): (Vec<&Tri>, Vec<&Tri>) =
            body.tris.iter().filter(inside).partition(|t| t.0.rgba == DUCT.rgba);
        // The others: the painted walls' ends at the lip (intake_light).
        assert!(shaded.len() > 300 && lit.len() < 10, "{} of the duct's faces shaded, {} not", shaded.len(), lit.len());
        // The walls ahead of them, from the lip: the splitter plates, the cowls' insides and the roofs.
        let ahead = body.tris.iter().filter(|t| t.0.rgba == DUCT.rgba && t.1.iter().all(|v| v[2] < -2.2 && v[1] < 0.6));
        assert!(ahead.count() >= 100, "the walls from the lip shaded");
        // The left duct's wall round the fan where the right's is, across the middle: no sky past a fan.
        let wall = |right: bool| -> Vec<f32> {
            let duct = body.tris.iter().filter(|t| t.0.rgba == DUCT.rgba && t.1.iter().all(|v| v[2] > 3.42));
            duct.flat_map(|t| t.1).filter(|v| (v[0] > 0.0) == right).map(|v| v[0].abs()).collect()
        };
        let far = |x: &[f32]| x.iter().copied().fold(0.0, f32::max);
        let (right, left) = (wall(true), wall(false));
        assert!(right.len() > 200 && left.len() > 200, "the walls at the fans: {}, {}", right.len(), left.len());
        assert!((far(&right) - far(&left)).abs() < 0.05, "out to {} right, {} left", far(&right), far(&left));
        let at = |d: f32| duct_shade().get_pixel((d / DUCT_M * 256.0) as u32, 0)[0];
        assert!(at(0.3) > 100 && at(1.5) < 40 && at(4.0) < 8, "pale at the lip, dark at the fan");
    }

    /// The Baz on the downloaded sources, when they are there: one seat, FlightGear's gear, the conformal tanks a node
    /// of their own that is not shown, its paint without two triangles on a texel.
    #[test]
    fn builds_the_baz() {
        let a = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets");
        let src = a.join("source/f15");
        if !f15::SOURCE.iter().all(|d| crate::thirdparty::file_done(&src, d)) {
            eprintln!("skipped: no assets/source/f15 (setup's models step)");
            return;
        }
        let dir = std::env::temp_dir().join(format!("iaf-baz-{}", std::process::id()));
        let st = build(&src, &dir, &BAZ).unwrap();
        assert!(st.texel_mm < 7.0 && st.shared < 0.002, "texel {} mm, shared {}", st.texel_mm, st.shared);
        let d: Value = serde_json::from_slice(&std::fs::read(dir.join("aircraft.json")).unwrap()).unwrap();
        for p in [
            "AilerL", "Rudde", "SpdbrU", "LdgF", "LdgL", "LdgR", "LdgDr", "LdgDrUp", "canopy", "pilot", "cockpit",
            "seat",
        ] {
            assert!(d["parts"].get(p).is_some(), "part {p}");
        }
        assert_eq!(d["parts"]["LdgL"]["axis"][0], json!(-1.0), "both main legs fold forward");
        assert_eq!(d["parts"]["canopy"]["axis"][0], json!(1.0), "the canopy opens up about its aft hinge");
        assert_eq!(d["stations_cft"].as_object().map(|m| m.len()), Some(4), "the missiles' places on the tanks");
        assert!(d["parts"].get("pilotB").is_none() && d.get("eye_rear").is_none(), "one seat");
        assert!(d["parts"].get(f15::TANKS_NODE).is_none(), "the tanks are no part: AircraftModel hides them");
        let glb = std::fs::read(dir.join("f15c.glb")).unwrap();
        let made = read_glb(&glb).unwrap();
        shaded_ducts(&glb, &made[0]);
        let deck = made.iter().filter(|n| n.name == "canopy").flat_map(|n| &n.tris);
        assert_eq!(deck.filter(|t| t.0.rgba == CANOPY_INSIDE.rgba).count(), 7, "the deck behind the seat");
        // A launcher on each side of both wing pylons, its face a missile's radius from the rail's point.
        for st in ["StationA", "StationI"] {
            for rail in d["rails"][st].as_array().unwrap() {
                let p = [0, 1, 2].map(|k| rail[k].as_f64().unwrap() as f32);
                let near = made[0].tris.iter().flat_map(|t| t.1).filter(|v| (v[1] - p[1]).abs() < 0.06);
                let gap = near.filter(|v| (v[2] - p[2]).abs() < 2.0).map(|v| (v[0] - p[0]).abs()).fold(9.0, f32::min);
                assert!((0.078..0.095).contains(&gap), "{st} {p:?}: its launcher {gap} m away");
            }
        }
        let tanks = made.iter().find(|n| n.name == f15::TANKS_NODE).expect("the conformal tanks");
        let reach = tanks.tris.iter().flat_map(|t| t.1).map(|v| v[0].abs()).fold(0.0f32, f32::max);
        assert!(tanks.tris.len() > 300 && (2.0..2.3).contains(&reach), "the tanks {} {reach}", tanks.tris.len());
        let n = u32::from_le_bytes(glb[12..16].try_into().unwrap()) as usize;
        let j: Value = serde_json::from_slice(&glb[20..20 + n]).unwrap();
        for node in j["nodes"].as_array().unwrap() {
            let hidden = node["extensions"]["KHR_node_visibility"]["visible"] == json!(false);
            assert_eq!(hidden, node["name"] == f15::TANKS_NODE, "{}", node["name"]);
        }
        for f in ["f15c.tail.json", "arm_front.png", "front.png", "front.json", "hangar.png"] {
            assert!(dir.join(f).is_file(), "{f}");
        }
        let made: Value = serde_json::from_slice(&std::fs::read(dir.join("front.json")).unwrap()).unwrap();
        let kept = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/drawings/f15c_front.json");
        let kept: Value = serde_json::from_slice(&std::fs::read(kept).unwrap()).unwrap();
        assert_eq!(made["stations"], kept["stations"], "modern-iaf/data/drawings/f15c_front.json");
        // The 3D cockpit's shell under the Baz's own canopy frame.
        if COCKPIT_SOURCE.iter().all(|d| crate::thirdparty::file_done(&src, d)) {
            cockpit(&src, &dir, &st, &BAZ).unwrap();
            let made = read_glb(&std::fs::read(dir.join(COCKPIT_FG)).unwrap()).unwrap();
            assert_eq!(
                made.iter().map(|n| n.name.as_str()).collect::<Vec<_>>(),
                ["f15c_cockpit", "shell", "canopy_frame"]
            );
            assert!(made[2].at == st.hinge && !made[2].tris.is_empty());
            let bay = made[1].tris.iter().filter(|t| t.1.iter().all(|v| v[2] > -5.3 && v[1] < 0.3));
            assert!(bay.count() > 0, "the equipment bay's floor behind the seat");
            // Aft of the frame's flange the canopy's foot meets the sill's ledge on both sides (SEAL).
            for x in [-0.499, 0.485] {
                let foot = made[2].tris.iter().flat_map(|t| t.1).filter(|v| (v[0] - x).abs() < 0.005);
                let low = foot.filter(|v| (-4.98..-4.96).contains(&v[2])).map(|v| v[1]).fold(9.0, f32::min);
                assert!(low < 0.81, "the canopy's seal at {x}: {low}");
            }
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// The whole step on the downloaded sources (setup's `sim-models`), when they are there: every skin triangle in
    /// the atlas and no two of them sharing a texel, the parts and points the game reads, the pictures.
    #[test]
    fn builds_from_the_sources() {
        let a = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets");
        let src = a.join("source/f15");
        if !f15::SOURCE.iter().all(|d| crate::thirdparty::file_done(&src, d)) {
            eprintln!("skipped: no assets/source/f15 (setup's models step)");
            return;
        }
        let dir = std::env::temp_dir().join(format!("iaf-raam-{}", std::process::id()));
        let st = build(&src, &dir, &RAAM).unwrap();
        assert!((50_000..90_000).contains(&st.triangles), "{} triangles", st.triangles);
        assert!(st.texel_mm < 7.0, "texel {} mm", st.texel_mm);
        assert!((st.scale - 1.0).abs() < 0.08, "scale {}", st.scale);
        assert!(st.shared < 0.002, "texels shared by two triangles: {}", st.shared);
        let d: Value = serde_json::from_slice(&std::fs::read(dir.join("aircraft.json")).unwrap()).unwrap();
        for p in [
            "AilerL", "Rudde", "SpdbrU", "LdgF", "LdgL", "LdgDr", "canopy", "pilot", "pilotB", "cockpit", "seat",
            "seatB", "LdgDrUp",
        ] {
            assert!(d["parts"].get(p).is_some(), "part {p}");
        }
        assert!(
            d["engines"]["left"].is_array() && d["cockpit_cut"]["drop"].as_array().unwrap().contains(&json!("cockpit"))
        );
        let eye = d["eye"].as_array().unwrap().iter().map(|v| v.as_f64().unwrap()).collect::<Vec<_>>();
        assert!(eye[0].abs() < 0.05 && (0.6..1.4).contains(&eye[1]) && (-6.5..-4.5).contains(&eye[2]), "eye {eye:?}");
        let glb = std::fs::read(dir.join("f15i.glb")).unwrap();
        let made = read_glb(&glb).unwrap();
        shaded_ducts(&glb, &made[0]);
        let half = made.iter().flat_map(|n| &n.tris).flat_map(|t| t.1).map(|v| v[0].abs()).fold(0.0f32, f32::max);
        assert!((half - HALF_SPAN).abs() < 0.01, "half span {half}");
        let stab = made.iter().filter(|n| n.name.starts_with("Eleva")).flat_map(|n| &n.tris).flat_map(|t| t.1);
        let stab = stab.map(|v| v[0].abs()).fold(0.0f32, f32::max);
        assert!((stab - STAB_HALF_SPAN).abs() < 0.01, "stabilators' half span {stab}");
        // The fins' outline the paint places the fin art by (raam_paint::FIT.fin): where the fins' faces cross 1, 2
        // and 3 m up, their foremost points on its leading edge, and their aftmost on its trailing edge above the rudders
        // (up to 1.96 m, their own parts).
        let fin = raam_paint::FIT.fin;
        let fin_t: Vec<[V; 3]> = made
            .iter()
            .filter(|n| n.name == "f15i")
            .flat_map(|n| &n.tris)
            .map(|t| t.1.map(paint_frame))
            .filter(|t| t.iter().all(|p| (p[0].abs() - raam_paint::FIT.fin_x).abs() < 0.15 && p[1] < -4.5))
            .collect();
        for h in [1.0f32, 2.0, 3.0] {
            let ys: Vec<f32> = fin_t
                .iter()
                .flat_map(|t| (0..3).map(move |k| (t[k], t[(k + 1) % 3])))
                .filter(|(a, b)| (a[2] - h) * (b[2] - h) < 0.0)
                .map(|(a, b)| a[1] + (b[1] - a[1]) * (h - a[2]) / (b[2] - a[2]))
                .collect();
            let (le, te) = ys.iter().fold((f32::MIN, f32::MAX), |(l, t), &y| (l.max(y), t.min(y)));
            assert!((le - fin.le.0 - fin.le.1 * h).abs() < 0.05, "fin leading edge at {h} m: {le}");
            assert!(h < 1.96 || (te - fin.te.0 - fin.te.1 * h).abs() < 0.05, "fin trailing edge at {h} m: {te}");
        }
        // The drawing's station places as the briefing reads them before setup (modern-iaf/data/drawings).
        let made: Value = serde_json::from_slice(&std::fs::read(dir.join("front.json")).unwrap()).unwrap();
        let kept = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/drawings/f15i_front.json");
        let kept: Value = serde_json::from_slice(&std::fs::read(kept).unwrap()).unwrap();
        assert_eq!(made["stations"], kept["stations"], "modern-iaf/data/drawings/f15i_front.json");
        for f in
            ["f15i.glb", "f15i.tail.json", "arm_front.png", "arm_front.json", "front.png", "front.json", "hangar.png"]
        {
            assert!(dir.join(f).is_file(), "{f}");
        }
        // The 3D cockpit's shell (Modern IAF's sim-models): the kept parts with the windscreen's arch, the canopy on
        // its hinge.
        if COCKPIT_SOURCE.iter().all(|d| crate::thirdparty::file_done(&src, d)) {
            cockpit(&src, &dir, &st, &RAAM).unwrap();
            let made = read_glb(&std::fs::read(dir.join(COCKPIT_FG)).unwrap()).unwrap();
            assert_eq!(
                made.iter().map(|n| n.name.as_str()).collect::<Vec<_>>(),
                ["f15i_cockpit", "shell", "canopy_frame"]
            );
            assert!(made[2].at == st.hinge && made[2].tris.iter().all(|t| t.1.iter().any(|v| v[2] >= BOW_Z)));
            let arch = made[1].tris.iter().flat_map(|t| t.1).filter(|v| v[2] < BOW_Z && v[0].abs() < 0.05);
            let top = arch.map(|v| v[1]).fold(0.0f32, f32::max);
            assert!((1.3..1.4).contains(&top), "the windscreen's arch's top {top}");
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
