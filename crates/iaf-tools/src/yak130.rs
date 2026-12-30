//! Modern IAF's Yak-130 (Iran's jets, modern-iaf/docs/campaign-plan.md §16.2), built by a developer and shipped in the
//! repo (`shared/extra/models/yak130/yak130.glb`).
//!
//! Source: the FlightGear Yak-130 (`github.com/FGMEMBERS/Yak-130`, by pjedvaj, StuartC and Tomaskom), GPL-3.0. [`build`]
//! converts it with the F-15's machinery ([`crate::f15`]):
//!
//! 1. reads `Yak-130.ac` at its own size (the real jet's), its middle along the jet on our origin and its main wheels
//!    [`AXIS_H`] below it; adds two pilots and K-36 seats (the MiG-29's FlightGear files) at its Cockpit.xml's offsets;
//! 2. splits the moving parts under the 1998 game's names on Yak-130.xml's hinge lines; the gear doors and the
//!    auxiliary intakes' doors open with the gear down (`LdgDr`) and shut with it up (`LdgDrUp`), by its angles;
//! 3. repaints FlightGear's yellow primer as Iran's 7-9701 (white, saffron orange, teal, a dark radome and fin cap;
//!    [`paint`]) and stamps our markings (`tools/enemy_models/yak130_markings.png`: IRIAF, 7-9701, the roundel, the
//!    flag) where the photographs show them;
//! 4. adds the helpers the game reads: the stations on FlightGear's pylons and rails, the nozzles, the wing tips, the
//!    wheels' ground and the front pilot's eye.
//!
//! `iaf-convert yak130-detailed <src dir> <mig29 src dir> <out.glb>` fetches the pinned files into `<src dir>` (kept;
//! the pilot and seat into the MiG-29's, where they already are) and writes the glb.

use std::path::Path;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, ensure};
use iaf_formats::ac3d;
use image::{Rgba, RgbaImage};

use crate::f15::{
    Hinge, Node, Piece, Tri, V, ac, add, engine_helpers, fg, norm, pieces, rotate, scale, sub, write_glb,
};
use crate::progress::Progress;
use crate::thirdparty::Download;

/// The Yak-130 commit the files come from (its last, 2017-05-27).
pub const COMMIT: &str = "ecc7910dfac87c198313c526959bf71c4c75426d";

macro_rules! raw {
    ($p:literal) => {
        concat!("https://raw.githubusercontent.com/FGMEMBERS/Yak-130/", "ecc7910dfac87c198313c526959bf71c4c75426d/", $p)
    };
}

/// The files the model is made from (about 3.9 MB; the livery is FlightGear's default, Russian Air Force 04).
pub const SOURCE: &[Download] = &[
    Download {
        file: "Yak-130.ac",
        url: raw!("Models/Yak-130.ac"),
        sha256: "9bdcb74219fe0422b6a83caf0a732fd2ba49ac82a255458c8b1c0683ff470eb0",
        bytes: 2_705_297,
    },
    Download {
        file: "Default.png",
        url: raw!("Models/Liveries/Default.png"),
        sha256: "bc114984878397006187f56b9ea95e00dfbc189df11cf1b2eb03b73c5cbf9e82",
        bytes: 1_161_611,
    },
    Download {
        file: "Gear.png",
        url: raw!("Models/Liveries/Gear.png"),
        sha256: "7a2dea584478e4f57a74a8171a278023f7dac9786ac970f2ae28bfbc1e108e53",
        bytes: 32_102,
    },
    Download {
        file: "License.txt",
        url: raw!("License.txt"),
        sha256: "8ceb4b9ee5adedde47b31e975c1d90c73ad27b6b165a1dcd80c7c545eb65b903",
        bytes: 35_147,
    },
];

/// `iaf-convert yak130-detailed`: the sources into `src` and the crew's into `crew` (kept), then the glb at `out`.
pub fn setup(src: &Path, crew: &Path, out: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    crate::thirdparty::fetch_files(SOURCE, src, pr, cancel)?;
    crate::thirdparty::fetch_files(&crate::mig29::SOURCE[3..], crew, pr, cancel)?;
    let (tris, bytes) = build(src, crew, out)?;
    pr.log(&format!("{}: {tris} triangles, {:.1} MB", out.display(), bytes as f64 / 1e6));
    Ok(())
}

/// The model's origin over the ground with the gear down (the main wheels' lowest point), as our earlier model's.
pub const AXIS_H: f32 = 1.35;

/// The textures (the AC3D files' names -> ours).
const TEXTURES: &[(&str, &str)] = &[
    ("Liveries/Default.png", "yak130.png"),
    ("Liveries/Gear.png", "Gear.png"),
    ("fighter_pilot_proto.png", "fighter_pilot_proto.png"),
    ("K-36DM.png", "K-36DM.png"),
];

/// The nose leg's objects (one part with its wheel).
const NOSE_LEG: &[&str] =
    &["WheelNose", "WheelShaft", "WheelShaftStrut", "NoseStrutMain", "NoseStrutUp1", "NoseStrutUp2", "NoseStrutDown"];
/// A main leg's objects, `{}` its side.
const MAIN_LEG: &[&str] = &[
    "Wheel{}",
    "WheelShaft{}",
    "StrutDown{}",
    "StrutDown1{}",
    "StrutDown2{}",
    "StrutUp{}",
    "StrutUpFront{}",
    "StrutMiddle1{}",
    "StrutMiddle2{}",
    "StrutFront{}",
    "LeverUp{}",
];

/// The moving parts: the 1998 game's name, FlightGear's objects and hinge (Yak-130.xml's `rotate` animations, its
/// frame: x aft, y right, z up). The gear legs' hinges are set below (each swinging forward, as our earlier model's).
const PARTS: &[(&str, &[&str], Hinge)] = &[
    ("AilerL", &["L.Aeleron"], ([2.2872, -3.0199, 0.2877], [2.5811, -4.7151, 0.2900])),
    ("AilerR", &["R.Aeleron"], ([2.2872, 3.0199, 0.2877], [2.5811, 4.7151, 0.2900])),
    ("FlapL", &["L.Flap"], ([2.1193, -1.6800, 0.1616], [2.1193, -2.4341, 0.1674])),
    ("FlapR", &["R.Flap"], ([2.1193, 1.6800, 0.1616], [2.1193, 2.4341, 0.1674])),
    ("ElevaL", &["L.Elevator"], ([4.9067, -0.3255, 0.3564], [4.9067, -1.3255, 0.3564])),
    ("ElevaR", &["R.Elevator"], ([4.9067, 0.3255, 0.3564], [4.9067, 1.3255, 0.3564])),
    ("Rudde", &["Rudder"], ([4.3692, 0.0, 0.8180], [5.3726, 0.0, 2.8088])),
    ("SpdbrU", &["Airbrake", "Cylinder", "CylinderT"], ([1.1934, 0.2208, 0.8704], [1.1934, -0.2208, 0.8704])),
    ("canopy", &["CanopyArch", "Glass"], ([-0.5467, 0.4722, 0.8232], [-2.6963, 0.4776, 0.2720])),
];

/// The doors moved with the gear: objects, hinge (FlightGear's frame), the angle with the gear down (Yak-130.xml's
/// interpolation tables' last entries; right hand about the hinge's first point to its second).
const DOORS: &[(&str, Hinge, f32)] = &[
    ("F.NoseGearDoorR", ([-3.0286, 0.1876, -0.5629], [-2.7163, 0.1912, -0.5684]), 90.0),
    ("F.NoseGearDoorL", ([-3.0286, -0.1876, -0.5629], [-2.7163, -0.1912, -0.5684]), -90.0),
    ("R.GearDoor1", ([0.6516, 1.1095, -0.3704], [1.1122, 1.1068, -0.3464]), 90.0),
    ("L.GearDoor1", ([0.6516, -1.1095, -0.3704], [1.1122, -1.1068, -0.3464]), -90.0),
    ("R.FodDoor", ([-0.8539, 0.6490, 0.4007], [-0.8346, 1.0054, 0.2985]), 65.0),
    ("L.FodDoor", ([-0.8539, -0.6490, 0.4007], [-0.8346, -1.0054, 0.2985]), -65.0),
];
/// Shown only with the gear up (Yak-130.xml's `select`: the auxiliary intakes' covers).
const LIDS: &[&str] = &["R.Lid", "L.Lid"];

/// The pilots (Cockpit.xml's Pilot and Co-pilot offsets, FlightGear's frame); each K-36 seat as the MiG-29's below
/// its pilot.
const CREW: [&str; 2] = ["pilot", "pilotB"];
const CREW_AT: [V; 2] = [[-2.38, 0.0, 0.20], [-0.98, 0.0, 0.55]];
const SEAT_DROP: V = [0.09, 0.0, -0.615];

/// What [`build`] made: triangles, bytes.
pub type Stats = (usize, usize);

/// Makes `out` from the files in `src` and the pilot and seat in `crew`.
pub fn build(src: &Path, crew: &Path, out: &Path) -> Result<Stats> {
    let read = |dir: &Path, f: &str| -> Result<ac3d::Model> {
        let b = std::fs::read(dir.join(f)).with_context(|| format!("reading {f}"))?;
        ac3d::parse(&String::from_utf8_lossy(&b)).with_context(|| f.to_string())
    };
    let mut all: Vec<Piece> = pieces(&read(src, "Yak-130.ac")?, ac, TEXTURES);
    for p in &mut all {
        if p.name.ends_with(".Exhaust") {
            p.top = "nozzle".into();
        }
    }
    let crew_model = read(crew, "fighter_pilot_proto.ac")?;
    let seat_model = read(crew, "K-36DM.ac")?;
    for (top, at) in CREW.into_iter().zip(CREW_AT) {
        for mut p in pieces(&crew_model, |v| add(ac(v), fg(at)), TEXTURES) {
            p.top = top.into();
            all.push(p);
        }
        for p in pieces(&seat_model, |v| add(ac(v), fg(add(at, SEAT_DROP))), TEXTURES) {
            all.push(p);
        }
    }

    // Placed: the main wheels' lowest point AXIS_H below the origin, the middle of the length on it.
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    let mut wheel_lo = f32::MAX;
    for p in &all {
        for v in p.tris.iter().flat_map(|t| t.1) {
            if p.name == "WheelLeft" || p.name == "WheelRight" {
                wheel_lo = wheel_lo.min(v[1]);
            }
            lo = [0, 1, 2].map(|k| lo[k].min(v[k]));
            hi = [0, 1, 2].map(|k| hi[k].max(v[k]));
        }
    }
    ensure!(wheel_lo < f32::MAX, "Yak-130.ac: no main wheels");
    let shift = [0.0, -AXIS_H - wheel_lo, -(lo[2] + hi[2]) / 2.0];
    let place = |v: V| add(v, shift);
    let place_fg = |v: V| place(fg(v));
    for p in &mut all {
        for t in &mut p.tris {
            t.1 = t.1.map(place);
        }
    }
    // The nose leg as loaded: its wheel on the main wheels' ground (FlightGear's model has the struts unloaded,
    // its nose wheel 5 cm lower; inferred).
    let nose_lo = all.iter().filter(|p| p.name == "WheelNose").flat_map(|p| p.tris.iter().flat_map(|t| t.1));
    let lift = -AXIS_H - nose_lo.map(|v| v[1]).fold(f32::MAX, f32::min);
    for p in all.iter_mut().filter(|p| NOSE_LEG.contains(&p.name.as_str())) {
        for t in &mut p.tris {
            t.1 = t.1.map(|v| add(v, [0.0, lift, 0.0]));
        }
    }
    let nose = lo[2] + shift[2];

    // The paint, on the placed model.
    let mut livery = image::open(src.join("Default.png"))?.to_rgba8();
    paint(&mut livery, &all, nose)?;

    // The left main wheel's middle, for `height`.
    let wheel = all
        .iter()
        .filter(|p| p.name == "WheelLeft")
        .flat_map(|p| p.tris.iter().flat_map(|t| t.1))
        .fold(([0.0f32; 3], 0usize), |(s, n), v| (add(s, v), n + 1));
    let wheel = scale(wheel.0, 1.0 / wheel.1.max(1) as f32);

    // The gear doors: open in LdgDr, shut in LdgDrUp.
    let mut dr = Node { name: "LdgDr".into(), at: [0.0; 3], tris: Vec::new() };
    let mut dr_up = Node { name: "LdgDrUp".into(), at: [0.0; 3], tris: Vec::new() };
    for (name, (a, b), deg) in DOORS {
        let (c, axis) = (place_fg(*a), norm(sub(fg(*b), fg(*a))));
        let door: Vec<Tri> = all.iter().filter(|p| p.name == *name).flat_map(|p| p.tris.clone()).collect();
        ensure!(!door.is_empty(), "Yak-130.ac: no {name}");
        dr_up.tris.extend(door.iter().cloned());
        dr.tris.extend(
            door.into_iter().map(|t| {
                (t.0, t.1.map(|v| rotate(v, c, axis, *deg)), t.2.map(|n| rotate(n, [0.0; 3], axis, *deg)), t.3)
            }),
        );
        all.retain(|p| p.name != *name);
    }
    dr_up.tris.extend(all.iter().filter(|p| p.is(LIDS)).flat_map(|p| p.tris.clone()));
    all.retain(|p| !p.is(LIDS));

    // The moving parts, each about its hinge; the helpers `<part>1` / `<part>2` on its line.
    let mut nodes: Vec<Node> = Vec::new();
    let mut helpers: Vec<(String, V)> = Vec::new();
    let mut part = |all: &mut Vec<Piece>, name: &str, objs: &[String], pivot: V, h: Option<(V, V)>| -> Result<()> {
        let tris: Vec<Tri> =
            all.iter().filter(|p| objs.contains(&p.name)).flat_map(|p| p.tris.clone()).collect::<Vec<_>>();
        ensure!(!tris.is_empty(), "Yak-130.ac: no {objs:?}");
        all.retain(|p| !objs.contains(&p.name));
        if let Some((h1, h2)) = h {
            helpers.push((format!("{name}1"), h1));
            helpers.push((format!("{name}2"), h2));
        }
        nodes.push(Node { name: name.into(), at: pivot, tris });
        Ok(())
    };
    let names = |l: &[&str]| l.iter().map(|s| s.to_string()).collect::<Vec<_>>();
    for (name, objs, (a, b)) in PARTS {
        let (a, b) = (place_fg(*a), place_fg(*b));
        part(&mut all, name, &names(objs), a, Some((a, b)))?;
    }
    // The gear (Yak-130.xml's pivots; the legs swing about the jet's x axis): LdgF about -x, LdgL about +x, LdgR
    // about -x, each nearer point first, as our earlier model's (the game turns LdgL by +g, LdgF and LdgR by -g).
    let nose_pivot = add(place_fg([-2.7246, 0.0, -0.4231]), [0.0, lift, 0.0]);
    part(
        &mut all,
        "LdgF",
        &names(NOSE_LEG),
        nose_pivot,
        Some((add(nose_pivot, [-0.05, 0.0, 0.0]), add(nose_pivot, [-1.05, 0.0, 0.0]))),
    )?;
    for (side, k) in [("Left", -1.0f32), ("Right", 1.0)] {
        let objs: Vec<String> = MAIN_LEG.iter().map(|o| o.replace("{}", side)).collect();
        let piv = place_fg([1.3286, k * 0.8282, -0.4460]);
        let (h1, h2) = ([k * 0.2, piv[1], piv[2]], [-k * 0.8, piv[1], piv[2]]);
        part(&mut all, if k < 0.0 { "LdgL" } else { "LdgR" }, &objs, piv, Some((h1, h2)))?;
    }
    let eye = add(place_fg(CREW_AT[0]), [0.0, 0.62, 0.0]);
    for (top, at) in CREW.into_iter().zip(CREW_AT) {
        let tris: Vec<Tri> = all.iter().filter(|p| p.top == top).flat_map(|p| p.tris.clone()).collect();
        all.retain(|p| p.top != top);
        nodes.push(Node { name: top.into(), at: place_fg(at), tris });
    }
    nodes.push(dr);
    nodes.push(dr_up);

    engine_helpers(&all, &mut helpers)?;
    helpers.extend(stations(&all)?);
    helpers.push(("Camera".into(), eye));
    helpers.push(("height".into(), [wheel[0], -AXIS_H, wheel[2]]));

    let body = Node { name: "yak130".into(), at: [0.0; 3], tris: all.into_iter().flat_map(|p| p.tris).collect() };
    let triangles = body.tris.len() + nodes.iter().map(|n| n.tris.len()).sum::<usize>();
    let mut png = Vec::new();
    livery.write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png)?;
    let mut images = vec![("yak130.png", png, "image/png")];
    images.push(("Gear.png", std::fs::read(src.join("Gear.png"))?, "image/png"));
    for f in ["fighter_pilot_proto.png", "K-36DM.png"] {
        images.push((f, std::fs::read(crew.join(f))?, "image/png"));
    }
    let glb = write_glb(
        body,
        [0.0; 3],
        nodes,
        helpers,
        &images,
        "FlightGear Yak-130: pjedvaj, StuartC, Tomaskom (GPL-3.0); pilot and seat: FlightGear MiG-29 9-12 (GPL-3.0)",
        false,
    )?;
    if let Some(d) = out.parent() {
        std::fs::create_dir_all(d)?;
    }
    std::fs::write(out, &glb)?;
    Ok((triangles, glb.len()))
}

/// The stations, as the 1998 game's letters: A the left wingtip rail, B–D the left pylons outboard in, E the
/// centreline, F–H the right pylons inboard out, I the right rail; StationCha / StationFla, the dispensers (inferred:
/// under the tail, not seen in the photographs). A station is its pylon's lowest middle.
fn stations(all: &[Piece]) -> Result<Vec<(String, V)>> {
    let bottom = |name: &str| -> Result<V> {
        let v: Vec<V> = all.iter().filter(|p| p.name == name).flat_map(|p| p.tris.iter().flat_map(|t| t.1)).collect();
        ensure!(!v.is_empty(), "Yak-130.ac: no {name}");
        let (lo, hi) = v.iter().fold(([f32::MAX; 3], [f32::MIN; 3]), |(lo, hi), p| {
            ([0, 1, 2].map(|k| lo[k].min(p[k])), [0, 1, 2].map(|k| hi[k].max(p[k])))
        });
        Ok([(lo[0] + hi[0]) / 2.0, lo[1], (lo[2] + hi[2]) / 2.0])
    };
    // The lowest skin on the centre line at `z`.
    let belly = |z: f32| -> f32 {
        all.iter()
            .filter(|p| p.name == "Fuselage")
            .flat_map(|p| p.tris.iter().flat_map(|t| t.1))
            .filter(|v| v[0].abs() < 0.12 && (v[2] - z).abs() < 0.25)
            .map(|v| v[1])
            .fold(f32::MAX, f32::min)
    };
    let mut out = Vec::new();
    for (letter, obj) in [
        ("A", "L.E.Pylon1"),
        ("B", "L.Pylon1"),
        ("C", "L.Pylon2"),
        ("D", "L.Pylon3"),
        ("F", "R.Pylon3"),
        ("G", "R.Pylon2"),
        ("H", "R.Pylon1"),
        ("I", "R.E.Pylon1"),
    ] {
        out.push((format!("Station{letter}"), bottom(obj)?));
    }
    let d = bottom("L.Pylon3")?;
    out.push(("StationE".into(), [0.0, belly(d[2]), d[2]]));
    let tail = d[2] + 3.3;
    for (name, x) in [("StationCha", -0.3f32), ("StationFla", 0.3)] {
        out.push((name.into(), [x, belly(tail), tail]));
    }
    // The wing tips: the rails' outer middle.
    for (name, obj) in [("EndWingL", "L.E.Pylon1"), ("EndWingR", "R.E.Pylon1")] {
        let b = bottom(obj)?;
        out.push((name.into(), [b[0], b[1] + 0.05, b[2]]));
    }
    ensure!(out.iter().all(|h| h.1.iter().all(|c| c.is_finite() && c.abs() < 20.0)), "a station off the skin");
    Ok(out)
}

/// Iran's colours (7-9701, the IRIAF's and Tasnim's photographs of 2023; campaign-plan.md §16.2), sRGB.
const WHITE: [f32; 3] = [232.0, 234.0, 236.0];
const ORANGE: [f32; 3] = [226.0, 98.0, 38.0];
const TEAL: [f32; 3] = [44.0, 150.0, 140.0];
const RADOME: [f32; 3] = [55.0, 58.0, 62.0];
const CAP: [f32; 3] = [78.0, 80.0, 82.0];
/// FlightGear's primer (the paint we replace; its markings, red stars and arrows, the dark blue "04" and "Як", are
/// painted over too).
const PRIMER: [f32; 3] = [218.0, 240.0, 107.0];

/// Ours: IRIAF, 7-9701, the IRIAF roundel and the Iranian flag (1024 x 512 px), and each one's box in it (x0, y0, x1,
/// y1, from the top left).
const MARKINGS: &[u8] = include_bytes!("../../../tools/enemy_models/yak130_markings.png");
const M_TITLE: [u32; 4] = [0, 0, 640, 180];
const M_SERIAL: [u32; 4] = [0, 200, 640, 330];
const M_ROUNDEL: [u32; 4] = [700, 0, 956, 256];
const M_FLAG: [u32; 4] = [700, 280, 1000, 451];

/// Which surface a texel is on, for the paint.
#[derive(Clone, Copy, PartialEq)]
enum Group {
    Body,
    Wing,
    Stab,
    Fin,
}

/// Repaints the livery `img` (FlightGear's yellow primer, Russian Air Force 04) as Iran's 7-9701 on the placed
/// model's surfaces (`nose`: the nose's z): every primer texel takes its paint by where it is on the jet, its shading
/// kept (the texel's lightness over the primer's), then the markings go on.
fn paint(img: &mut RgbaImage, all: &[Piece], nose: f32) -> Result<()> {
    let marks = image::load_from_memory(MARKINGS)?.to_rgba8();
    let (w, h) = img.dimensions();
    let src = img.clone();
    // FlightGear's markings: the stars' and arrows' red, the numbers' dark blue.
    let is_mark =
        |c: [f32; 3]| (c[0] > c[1] + 60.0 && c[0] > c[2] + 60.0) || (c[2] > c[0] + 25.0 && c[1] < c[2] + 10.0);
    // The primer's yellow green, its panel lines (darker) and its edges into the markings.
    let is_primer = |c: [f32; 3]| (c[1] > c[2] + 45.0 && c[0] > c[2] + 30.0) || is_mark(c);
    // Within 3 texels of a marking: painted flat (no ghost of its anti-aliased edge).
    let mut near_mark = vec![false; (w * h) as usize];
    for (x, y, p) in src.enumerate_pixels() {
        if is_mark([p[0] as f32, p[1] as f32, p[2] as f32]) {
            for yy in y.saturating_sub(3)..(y + 4).min(h) {
                for xx in x.saturating_sub(3)..(x + 4).min(w) {
                    near_mark[(yy * w + xx) as usize] = true;
                }
            }
        }
    }
    // The padding round the islands first: white (the far mipmaps blend it in).
    for p in img.pixels_mut() {
        if is_primer([p[0] as f32, p[1] as f32, p[2] as f32]) {
            *p = Rgba([WHITE[0] as u8, WHITE[1] as u8, WHITE[2] as u8, 255]);
        }
    }
    // The fuselage's top line (y) along the jet, 0.1 m bins from the nose: under the canopy, its sills.
    let mut top = vec![f32::MIN; 130];
    for v in all.iter().filter(|p| p.name == "Fuselage").flat_map(|p| p.tris.iter().flat_map(|t| t.1)) {
        let i = (((v[2] - nose) / 0.1) as usize).min(top.len() - 1);
        if v[0].abs() < 0.2 {
            top[i] = top[i].max(v[1]);
        }
    }
    for i in 1..top.len() {
        if top[i] == f32::MIN {
            top[i] = top[i - 1];
        }
    }
    let top_at = |s: f32| {
        let f = (s / 0.1 - 0.5).clamp(0.0, (top.len() - 2) as f32);
        let i = f as usize;
        top[i] + (top[i + 1] - top[i]) * (f - i as f32)
    };
    // The fin: its root and tip heights, and its leading and trailing edges at each.
    let fin: Vec<V> = all.iter().filter(|p| p.name == "Fin").flat_map(|p| p.tris.iter().flat_map(|t| t.1)).collect();
    ensure!(!fin.is_empty(), "Yak-130.ac: no Fin");
    let (f_lo, f_hi) = fin.iter().fold((f32::MAX, f32::MIN), |m, v| (m.0.min(v[1]), m.1.max(v[1])));
    let edge = |y: f32| {
        fin.iter().filter(|v| (v[1] - y).abs() < 0.12).fold((f32::MAX, f32::MIN), |m, v| (m.0.min(v[2]), m.1.max(v[2])))
    };
    let (root, tip) = (edge(f_lo + 0.1), edge(f_hi - 0.1));
    let ground = -AXIS_H;
    for p in all {
        let group = match p.name.as_str() {
            "L.Aeleron" | "R.Aeleron" | "L.Flap" | "R.Flap" => Group::Wing,
            n if n.contains("Slat") => Group::Wing,
            "L.Elevator" | "R.Elevator" => Group::Stab,
            "Fin" | "Rudder" => Group::Fin,
            _ => Group::Body,
        };
        for t in p.tris.iter().filter(|t| t.0.texture == "yak130.png") {
            crate::mig29::texels(t, w, h, |tx, ty, at, n| {
                let s0 = src.get_pixel(tx, ty);
                let c = [s0[0] as f32, s0[1] as f32, s0[2] as f32];
                let (x, s, hh, ax) = (at[0], at[2] - nose, at[1] - ground, at[0].abs());
                let group = if group == Group::Body && ax > 1.15 { Group::Wing } else { group };
                // Round a marking (its anti-aliased edge, the stars' white rims) every texel.
                let white = near_mark[(ty * w + tx) as usize];
                if !is_primer(c) && !white {
                    return;
                }
                let up = n[1] > 0.0;
                let mut col = WHITE;
                match group {
                    Group::Wing => {
                        // The outer wing orange, two teal bands across the inner part; white below.
                        let d = ax + 0.6 * (s - 6.0);
                        if up && d > 3.4 {
                            col = ORANGE;
                        } else if up && ((d > 2.75 && d < 3.1) || (d > 2.05 && d < 2.4)) {
                            col = TEAL;
                        }
                    }
                    Group::Stab => {
                        let d = ax + 0.6 * (s - 10.0);
                        if up && d > 1.95 {
                            col = ORANGE;
                        } else if up && d > 1.40 && d < 1.70 {
                            col = TEAL;
                        }
                    }
                    Group::Fin => {
                        // The dark cap along the tip, orange along the leading edge over a white line over teal.
                        let hn = ((at[1] - f_lo) / (f_hi - f_lo)).clamp(0.0, 1.0);
                        let le = root.0 + hn * (tip.0 - root.0);
                        let te = root.1 + hn * (tip.1 - root.1);
                        let cn = (at[2] - le) / (te - le).max(0.1);
                        let b = 0.18 + 0.48 * cn;
                        if at[1] > f_hi - 0.28 {
                            col = CAP;
                        } else if hn > b + 0.035 {
                            col = ORANGE;
                        } else if hn < b - 0.035 && hn > 0.12 {
                            col = TEAL;
                        }
                    }
                    Group::Body => {
                        let band =
                            if s < 1.8 { 0.13 + (s - 0.65) / 1.15 * 0.03 } else { 0.16 - (s - 1.8) / 3.6 * 0.08 };
                        let t = top_at(s);
                        if s < 0.8 {
                            col = RADOME;
                        } else if n[1] < -0.55 {
                            col = WHITE;
                        } else if (s > 0.65
                            && s < 5.4
                            && ((at[1] > t - band && n[1] > -0.2) || (n[1] > 0.45 && ax < 0.4)))
                            || ((5.3..6.3).contains(&s) && n[1] > 0.6 && ax < 0.4)
                        {
                            col = ORANGE;
                        } else if (s >= 5.3 && hh > 1.75 + (s - 5.3) / 5.6 * (1.42 - 1.75))
                            || (n[1] > 0.5 && ax > 0.42 && s > 3.4 && s < 7.0 && hh > 1.6)
                        {
                            col = TEAL;
                        }
                    }
                }
                // The panel lines kept: the texel's lightness over the primer's.
                let shade =
                    if white { 1.0 } else { (c.iter().sum::<f32>() / PRIMER.iter().sum::<f32>()).clamp(0.78, 1.04) };
                let mut v = col.map(|p| p * shade);
                // The markings, read from outside on each side.
                let side = x.signum();
                let mut stamp = |u: f32, vv: f32, b: [u32; 4]| {
                    if !(0.0..1.0).contains(&u) || !(0.0..1.0).contains(&vv) {
                        return;
                    }
                    let px = (b[0] as f32 + u * (b[2] - b[0]) as f32) as u32;
                    let py = (b[3] as f32 - 1.0 - vv * (b[3] - b[1]) as f32) as u32;
                    let m = marks.get_pixel(px.min(b[2] - 1), py.clamp(b[1], b[3] - 1));
                    let a = m[3] as f32 / 255.0;
                    v = [0, 1, 2].map(|k| v[k] * (1.0 - a) + m[k] as f32 * a);
                };
                if group == Group::Body && n[0].abs() > 0.45 {
                    stamp((side * (3.4 - s)) / 0.95 + 0.5, (hh - 1.32) / 0.27 + 0.5, M_TITLE);
                    stamp((side * (3.1 - s)) / 0.88 + 0.5, (hh - 1.05) / 0.19 + 0.5, M_SERIAL);
                }
                if group == Group::Body && n[0].abs() > 0.4 {
                    stamp((s - 8.6) / 0.40 + 0.5, (hh - 1.47) / 0.40 + 0.5, M_ROUNDEL);
                }
                if group == Group::Fin && n[0].abs() > 0.5 {
                    stamp((side * (9.95 - s)) / 0.62 + 0.5, (hh - 2.58) / 0.354 + 0.5, M_FLAG);
                }
                let v = v.map(|p| p.round().clamp(0.0, 255.0) as u8);
                img.put_pixel(tx, ty, Rgba([v[0], v[1], v[2], 255]));
            });
        }
    }
    Ok(())
}
