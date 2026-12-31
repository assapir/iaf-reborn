//! Step stamps: `<output>.stamp` holds what the step's output was made from (the fingerprints of the source files that
//! decide it, the step's options, a checksum of each outside file it reads, the stamps of the steps it waits for). The
//! same text again: up to date.

use std::io::Read;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};

use crate::sim::{SimCtx, THEATRE};
use crate::{Ctx, Hebrew, Step};

include!(concat!(env!("OUT_DIR"), "/sources.rs"));

/// What every converter reads with: iaf-tools' lib.rs (`walk_files`), iaf-formats' lib.rs and byte readers, the
/// terrain-type table iaf-tools re-exports. progress.rs is left out (logging and threads: no output).
const BASE: &[&str] = &[
    "crates/iaf-tools/src/lib.rs",
    "crates/iaf-formats/src/lib.rs",
    "crates/iaf-formats/src/bytes.rs",
    "crates/iaf-formats/src/terrain_types.rs",
];
/// iaf_tools::extract and its formats (the CD's ISO 9660, ESA archives, SSF); `explode` unpacks the ESA entries.
const EXTRACT: &[&str] = &[
    "crates/iaf-tools/src/extract.rs",
    "crates/iaf-formats/src/iso9660.rs",
    "crates/iaf-formats/src/esa.rs",
    "crates/iaf-formats/src/ssf.rs",
    "Cargo.lock:explode",
];
/// iaf_tools::convert and every module it reaches; `image` decodes, scales and writes the pictures.
const CONVERT: &[&str] = &[
    "crates/iaf-tools/src/convert.rs",
    "crates/iaf-tools/src/aircraft.rs",
    "crates/iaf-tools/src/sim_files.rs",
    "crates/iaf-tools/src/exe.rs",
    "crates/iaf-tools/src/gltf.rs",
    "crates/iaf-tools/src/mis.rs",
    "crates/iaf-tools/src/plane.rs",
    "crates/iaf-tools/src/smooth.rs",
    "crates/iaf-tools/src/upscale.rs",
    "crates/iaf-formats/src/emf.rs",
    "crates/iaf-formats/src/ini.rs",
    "crates/iaf-formats/src/menu.rs",
    "crates/iaf-formats/src/model.rs",
    "crates/iaf-formats/src/refs.rs",
    "crates/iaf-formats/src/rtf.rs",
    "crates/iaf-formats/src/winfnt.rs",
    "crates/iaf-formats/src/xfile.rs",
    "Cargo.lock:image",
];
/// iaf_tools::terrain (the theatre and the airbases) and every module it reaches.
const TERRAIN: &[&str] = &[
    "crates/iaf-tools/src/terrain.rs",
    "crates/iaf-tools/src/airbases.rs",
    "crates/iaf-tools/src/georef.rs",
    "crates/iaf-tools/src/imagery.rs",
    "crates/iaf-tools/src/runway_fix.rs",
    "crates/iaf-tools/data/georef_points.json",
    "crates/iaf-tools/data/runway_number_fixes.json",
    "crates/iaf-formats/src/ini.rs",
    "crates/iaf-formats/src/lzo.rs",
    "crates/iaf-formats/src/ptt.rs",
    "Cargo.lock:image",
];
/// The bodies of extract, patch, hebrew and arm in this crate (their one-line calls in steps.rs do not count).
const STEPS: &[&str] = &["crates/iaf-setup/src/bodies.rs"];

/// The FlightGear F-15's conversion (iaf_tools::f15): reborn's F-15C and F-15I, and the Ra'am below.
const F15: &[&str] = &[
    "crates/iaf-tools/src/f15.rs",
    "crates/iaf-tools/src/thirdparty.rs",
    "crates/iaf-formats/src/ac3d.rs",
    "crates/iaf-tools/data/f15-livery",
    "Cargo.lock:image",
    "Cargo.lock:earcut",
];
/// Modern IAF's Ra'am and Baz made from the FlightGear F-15 (iaf_tools::raam): its paint, pictures and descriptor
/// (aircraft::describe_glb), our roundel, parts and points, the F-16s' painted pods, their tail numbers.
const RAAM: &[&str] = &[
    "crates/iaf-tools/src/raam.rs",
    "crates/iaf-tools/src/raam_paint.rs",
    "crates/iaf-tools/src/baz_paint.rs",
    "crates/iaf-tools/src/baz_rail.rs",
    "crates/iaf-tools/src/raster.rs",
    "crates/iaf-tools/src/aircraft.rs",
    "crates/iaf-tools/src/sim_files.rs",
    "crates/iaf-formats/src/model.rs",
    "crates/iaf-formats/src/xfile.rs",
    "crates/iaf-flight/src/model_pose.rs",
    "crates/iaf-flight/src/params.rs",
    "crates/iaf-tools/data/f15-livery/roundel_f15.png",
    "crates/iaf-tools/data/raam",
    "crates/iaf-tools/data/baz",
    "shared/extra/models/stores/lantirn.glb",
    "shared/extra/models/stores/litening.glb",
    "shared/extra/planes/f15i/f15i.tail.json",
    "shared/extra/planes/f15c/f15c.tail.json",
    "Cargo.lock:rayon",
];
/// The sim's compilers (`iaf_tools::sim`, `sim_bases`, `sim_cockpit`) and every module they reach.
const SIM: &[&str] = &[
    "crates/iaf-tools/src/sim_coast.rs",
    "crates/iaf-formats/src/xfile.rs",
    "crates/iaf-formats/src/model.rs",
    "crates/iaf-tools/src/aircraft.rs",
    "crates/iaf-tools/src/mission_year.rs",
    "crates/iaf-tools/src/mission_events.rs",
    "crates/iaf-formats/src/mcr.rs",
    "crates/iaf-formats/src/ini.rs",
    "crates/iaf-tools/src/mission_creator.rs",
    "crates/iaf-tools/src/sim.rs",
    "crates/iaf-tools/src/raid.rs",
    "crates/iaf-avionics/src/stores.rs",
    "crates/iaf-tools/src/flights.rs",
    "crates/iaf-tools/src/sim_bases.rs",
    "crates/iaf-tools/src/sim_scenery.rs",
    "crates/iaf-tools/src/sim_cockpit.rs",
    "crates/iaf-tools/src/thirdparty.rs",
    "crates/iaf-tools/src/itm.rs",
    "crates/iaf-tools/src/imagery_run.rs",
    "crates/iaf-tools/src/imagery_tiles.rs",
    "crates/iaf-formats/src/lzo.rs",
    "crates/iaf-formats/src/ptt.rs",
    "crates/iaf-tools/src/airbases.rs",
    "crates/iaf-tools/data/georef_points.json",
    "crates/iaf-tools/src/georef.rs",
    "crates/iaf-tools/src/imagery.rs",
    "crates/iaf-tools/src/sim_terrain.rs",
    "crates/iaf-tools/src/sim_files.rs",
    "crates/iaf-tools/src/mission_edit.rs",
    "crates/iaf-tools/src/mission_intel.rs",
    "crates/iaf-tools/src/training.rs",
    "crates/iaf-tools/src/combat_log.rs",
    "crates/iaf-tools/src/course.rs",
    "crates/iaf-tools/src/calls.rs",
    "crates/iaf-tools/src/roads.rs",
    "crates/iaf-tools/src/scenery.rs",
    "crates/iaf-tools/src/scenery/cut.rs",
];
/// The training course built into iaf-tools (course.rs), for the steps that take its words: the instructor's clips
/// (`own`), the lessons' briefings (`missions`). The other sim steps hold course.rs and read none of it.
const COURSE: &[&str] = &[
    "modern-iaf/data/training/course.json",
    "modern-iaf/data/training/lessons/ground.json",
    "modern-iaf/data/training/lessons/pattern.json",
    "modern-iaf/data/training/lessons/navigation.json",
    "modern-iaf/data/training/lessons/formation.json",
    "modern-iaf/data/training/lessons/control.json",
    "modern-iaf/data/training/lessons/air_to_air.json",
    "modern-iaf/data/training/lessons/ground_attack.json",
    "modern-iaf/data/training/lessons/threats.json",
];
/// The check rides' missions built into course.rs: `missions` compiles them.
const CHECKS: &[&str] = &[
    "modern-iaf/data/missions/f16d_ground_check.json",
    "modern-iaf/data/missions/f16i_ground_check.json",
    "modern-iaf/data/missions/f35i_ground_check.json",
    "modern-iaf/data/missions/f15i_ground_check.json",
    "modern-iaf/data/missions/f15c_ground_check.json",
    "modern-iaf/data/missions/f16d_pattern_check.json",
    "modern-iaf/data/missions/f16i_pattern_check.json",
    "modern-iaf/data/missions/f35i_pattern_check.json",
    "modern-iaf/data/missions/f15i_pattern_check.json",
    "modern-iaf/data/missions/f15c_pattern_check.json",
    "modern-iaf/data/missions/f16d_navigation_check.json",
    "modern-iaf/data/missions/f16i_navigation_check.json",
    "modern-iaf/data/missions/f35i_navigation_check.json",
    "modern-iaf/data/missions/f15i_navigation_check.json",
    "modern-iaf/data/missions/f15c_navigation_check.json",
    "modern-iaf/data/missions/f16d_formation_check.json",
    "modern-iaf/data/missions/f16i_formation_check.json",
    "modern-iaf/data/missions/f35i_formation_check.json",
    "modern-iaf/data/missions/f15i_formation_check.json",
    "modern-iaf/data/missions/f15c_formation_check.json",
    "modern-iaf/data/missions/f16d_control_check.json",
    "modern-iaf/data/missions/f16i_control_check.json",
    "modern-iaf/data/missions/f35i_control_check.json",
    "modern-iaf/data/missions/f15i_control_check.json",
    "modern-iaf/data/missions/f15c_control_check.json",
    "modern-iaf/data/missions/f16d_air_to_air_check.json",
    "modern-iaf/data/missions/f16i_air_to_air_check.json",
    "modern-iaf/data/missions/f35i_air_to_air_check.json",
    "modern-iaf/data/missions/f15i_air_to_air_check.json",
    "modern-iaf/data/missions/f15c_air_to_air_check.json",
    "modern-iaf/data/missions/f16d_ground_attack_check.json",
    "modern-iaf/data/missions/f16i_ground_attack_check.json",
    "modern-iaf/data/missions/f35i_ground_attack_check.json",
    "modern-iaf/data/missions/f15i_ground_attack_check.json",
    "modern-iaf/data/missions/f15c_ground_attack_check.json",
    "modern-iaf/data/missions/f16d_threats_check.json",
    "modern-iaf/data/missions/f16i_threats_check.json",
    "modern-iaf/data/missions/f35i_threats_check.json",
    "modern-iaf/data/missions/f15i_threats_check.json",
    "modern-iaf/data/missions/f15c_threats_check.json",
];
/// What the sounds, keys and cockpits take besides: the map frame and the Epic Fury box of the cockpit's map, the
/// aircraft's flight sections, `image` for the gun's flash.
const OWN: &[&str] = &[
    "crates/iaf-tools/src/sim_effects.rs",
    "crates/iaf-tools/src/sim_terrain/iran.rs",
    "crates/iaf-avionics/src/frame.rs",
    "crates/iaf-flight/src/data_set.rs",
    "crates/iaf-flight/src/params.rs",
    "crates/iaf-flight/src/units.rs",
    "Cargo.lock:image",
];
/// What the missions take besides: the map frame, the ground's heights, the runway starts, the raids and the aggressor.
const MISSIONS: &[&str] = &[
    "crates/iaf-avionics/src/frame.rs",
    "crates/iaf-avionics/src/heights.rs",
    "crates/iaf-avionics/src/scenery.rs",
    "crates/iaf-ai/src/aggressor.rs",
    "crates/iaf-ai/src/ballistic.rs",
    "crates/iaf-ai/src/free_combat.rs",
    "crates/iaf-ai/src/raid.rs",
    "crates/iaf-flight/src/vec3.rs",
    "Cargo.lock:image",
];
/// Modern IAF's terrain (`iaf_tools::sim_terrain`) and every module it reaches.
const SIM_TERRAIN: &[&str] = &[
    "crates/iaf-tools/src/roads.rs",
    "crates/iaf-tools/src/sim_files.rs",
    "crates/iaf-tools/src/scenery.rs",
    "crates/iaf-tools/src/scenery/cut.rs",
    "crates/iaf-tools/src/sim_bases.rs",
    "crates/iaf-tools/src/sim_coast.rs",
    "crates/iaf-tools/src/itm.rs",
    "crates/iaf-formats/src/lzo.rs",
    "crates/iaf-formats/src/ptt.rs",
    "crates/iaf-formats/src/ini.rs",
    "crates/iaf-tools/src/airbases.rs",
    "crates/iaf-tools/data/georef_points.json",
    "crates/iaf-tools/src/georef.rs",
    "crates/iaf-tools/src/sim_terrain.rs",
    "crates/iaf-tools/src/sim_scenery.rs",
    "crates/iaf-tools/src/imagery.rs",
    "crates/iaf-tools/src/imagery_run.rs",
    "crates/iaf-tools/src/imagery_tiles.rs",
    "crates/iaf-tools/src/thirdparty.rs",
    "crates/iaf-tools/src/mission_edit.rs",
    "crates/iaf-tools/src/mission_creator.rs",
    "crates/iaf-tools/src/mission_events.rs",
    "crates/iaf-tools/src/mission_year.rs",
    "crates/iaf-formats/src/mcr.rs",
    "Cargo.lock:image",
];

/// The sources (files, folders, `Cargo.lock:<crate>`) that decide each stamped step's output, as groups. A new step
/// with a stamp gets a row (the tests check every stamped step has one and that each row holds every module its
/// files reach).
pub(crate) const STEP_SOURCES: &[(&str, &[&[&str]])] = &[
    ("extract", &[BASE, EXTRACT, STEPS]),
    (
        "patch",
        &[
            BASE,
            STEPS,
            &["crates/iaf-tools/src/patch.rs", "crates/iaf-tools/src/rtpatch.rs", "crates/iaf-tools/src/exe.rs"],
        ],
    ),
    ("hebrew", &[BASE, EXTRACT, STEPS, &["crates/iaf-tools/src/pack.rs"]]),
    ("arm", &[BASE, CONVERT, STEPS]),
    ("launcher", &[&["tools/install-launcher.sh", "tools/windows/install-launcher.ps1"]]),
    ("theatre", &[BASE, TERRAIN]),
    ("airbases", &[BASE, TERRAIN]),
    ("keys", &[BASE, CONVERT]),
    ("icon", &[BASE, CONVERT]),
    ("fonts", &[BASE, CONVERT]),
    ("cockpits", &[BASE, CONVERT]),
    ("briefings", &[BASE, CONVERT]),
    ("reference", &[BASE, CONVERT]),
    ("menu", &[BASE, CONVERT]),
    ("menu_he", &[BASE, CONVERT]),
    ("missions", &[BASE, CONVERT]),
    ("aircraft", &[BASE, CONVERT]),
    ("objects", &[BASE, CONVERT]),
    ("models", &[BASE, F15, RAAM]),
    ("sim-terrain", &[BASE, SIM_TERRAIN]),
    // The Epic Fury map: the theatre's module (its submodule reads its parts) and its own.
    ("sim-terrain-iran", &[BASE, SIM_TERRAIN, &["crates/iaf-tools/src/sim_terrain/iran.rs"]]),
    ("sim-db", &[BASE, SIM]),
    ("sim-own", &[BASE, SIM, COURSE, OWN]),
    ("sim-airbases", &[BASE, SIM]),
    ("sim-missions", &[BASE, SIM, COURSE, CHECKS, MISSIONS]),
    ("sim-scenery", &[BASE, SIM, &["crates/iaf-tools/src/sim_scenery.rs"]]),
    ("sim-fm", &[&["crates/iaf-tools/src/sim_fm0.rs"]]),
    ("sim-models", &[BASE, F15, RAAM]),
    ("sim-textures", &[BASE, &["crates/iaf-tools/src/thirdparty.rs", "crates/iaf-tools/src/foliage.rs"]]),
];

/// The steps whose stamp holds a number, not their code's fingerprint: the ground, the bases and the scenery take an
/// hour or more, and most changes of their files change nothing they make. **A change that makes another output raises the
/// step's number**; a test holds a fingerprint of the files that decide it, so none goes by unseen.
const RULES: &[(&str, u32)] = &[("sim-terrain", 1), (crate::sim::IRAN, 1), ("sim-airbases", 4), ("sim-scenery", 2)];

/// The first line of step `id`'s stamp: its rules' number, else its code's fingerprint.
fn head(id: &str) -> String {
    match RULES.iter().find(|r| r.0 == id) {
        Some((_, n)) => format!("rules {n}"),
        None => format!("iaf-setup {:016x}", code(id, SOURCES)),
    }
}

type Counts = dyn Fn(&str, &str) -> bool + Send + Sync;

/// A stamp of the form before 2026-12-22 (a fingerprint of the code) that still counts.
pub(crate) struct Old {
    /// (the text on disk, today's text) → what the step made is what it would make now.
    pub counts: Box<Counts>,
    /// The step runs all the same: it finds its output current, brings its own marks to today's form and ends at once.
    pub runs: bool,
}

/// One `code <path> <hash>` line per source file of step `id` (from `sources`, the build's `SOURCES`), a folder's
/// files each; a listed source not in `sources`: `code <path> missing`. The stamp holds their hash ([`code`]).
fn code_lines(id: &str, sources: &[(&str, u64)]) -> String {
    let Some((_, groups)) = STEP_SOURCES.iter().find(|(s, _)| *s == id) else {
        return format!("code {id} undeclared\n");
    };
    let mut paths: Vec<&str> = groups.iter().flat_map(|g| g.iter().copied()).collect();
    paths.sort();
    paths.dedup();
    let mut s = String::new();
    for p in paths {
        let dir = format!("{p}/");
        let mut any = false;
        for (f, h) in sources.iter().filter(|(f, _)| *f == p || f.starts_with(&dir)) {
            s += &format!("code {f} {h:016x}\n");
            any = true;
        }
        if !any {
            s += &format!("code {p} missing\n");
        }
    }
    s
}

pub(crate) struct Stamp {
    pub path: PathBuf,
    pub text: String,
    /// Must exist for the stamp to hold.
    pub output: Option<PathBuf>,
    /// What the steps after it see of it, read when they need it (after it ran): None, its whole text. The terrain's
    /// is its frame and heights only, so a rebuild of its colour alone leaves the airbases and the missions up to date
    /// (the scenery tracks the colour images it reads itself).
    pub view: Option<Box<dyn Fn() -> String + Send + Sync>>,
    /// Its sources are not all on disk (a download begun and not finished): the stamp does not hold, so the step
    /// runs again and finishes them, though its text is unchanged.
    pub pending: bool,
    /// Something optional is missing in its output (the scenery's building heights): the step runs at every run and
    /// asks for it, though the stamp holds. The stamp stays meanwhile, so a run stopped there leaves it finished.
    pub again: bool,
    /// None: only the same text holds.
    pub old: Option<Old>,
}

impl Stamp {
    /// The text the steps after it take into their stamps (`view`, else its own).
    pub fn for_dependents(&self) -> String {
        self.view.as_ref().map_or_else(|| self.text.clone(), |v| v())
    }
    pub fn holds(&self) -> bool {
        !self.pending
            && std::fs::read_to_string(&self.path).is_ok_and(|t| {
                t == self.text
                    || t.starts_with("iaf-setup ") && self.old.as_ref().is_some_and(|o| (o.counts)(&t, &self.text))
            })
            && self.output.as_ref().is_none_or(|o| o.exists())
    }
    /// The stamp on disk is of the form before 2026-12-22 (asked when it holds).
    pub fn is_old(&self) -> bool {
        self.old.is_some() && std::fs::read_to_string(&self.path).is_ok_and(|t| t != self.text)
    }
    /// Beside the stamp while the step runs, and after a run that did not finish: what it left is half made, so
    /// `adopt_with` does not take it for a build without a stamp.
    pub fn unfinished_path(&self) -> PathBuf {
        self.path.with_extension("unfinished")
    }
    /// Removed before the step runs, so a step that fails half way is not up to date.
    pub fn clear(&self) -> Result<()> {
        if let Some(d) = self.path.parent() {
            std::fs::create_dir_all(d)?;
        }
        let mark = self.unfinished_path();
        std::fs::write(&mark, "").with_context(|| format!("{}", mark.display()))?;
        match std::fs::remove_file(&self.path) {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => {
                Err(e).with_context(|| format!("{}", self.path.display()))
            }
            _ => Ok(()),
        }
    }
    /// Beside the stamp: the seconds the step's last run took (the setup wizard's "all steps" time left). Not part of
    /// the stamp, so it never decides what runs.
    pub fn secs_path(&self) -> PathBuf {
        self.path.with_extension("secs")
    }
    pub fn write(&self) -> Result<()> {
        if let Some(d) = self.path.parent() {
            std::fs::create_dir_all(d)?;
        }
        std::fs::write(&self.path, &self.text).with_context(|| format!("{}", self.path.display()))?;
        let _ = std::fs::remove_file(self.unfinished_path());
        Ok(())
    }
}

/// Step `id`'s code fingerprint: an FNV-1a hash of [`code_lines`]. One fixed-length line, so a stamp keeps its
/// size (the guide shots' stamps, guides.rs, hold the converted files' sizes).
fn code(id: &str, sources: &[(&str, u64)]) -> u64 {
    code_lines(id, sources).bytes().fold(0xcbf29ce484222325, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3))
}

/// CRC-32 of a file's content.
fn crc_file(p: &Path) -> Result<u32> {
    let mut f = std::fs::File::open(p).with_context(|| format!("{}", p.display()))?;
    let mut h = crc32fast::Hasher::new();
    let mut buf = vec![0u8; 1 << 20];
    loop {
        let n = f.read(&mut buf)?;
        if n == 0 {
            return Ok(h.finalize());
        }
        h.update(&buf[..n]);
    }
}

/// One line per file of `p` (a file, or every file under a folder): its path relative to `base` with `/` between its
/// parts (the same stamp on every system and in every checkout), its size and CRC-32.
pub(crate) fn describe_under(p: &Path, base: &Path) -> Result<String> {
    let rel = |f: &Path| f.strip_prefix(base).unwrap_or(f).to_string_lossy().replace('\\', "/");
    let files = if p.is_dir() {
        let mut v = iaf_tools::walk_files(p)?;
        v.sort();
        v
    } else {
        vec![p.to_path_buf()]
    };
    let mut s = String::new();
    for f in files {
        s += &if f.is_file() {
            format!("input {} {} {:08x}\n", rel(&f), std::fs::metadata(&f)?.len(), crc_file(&f)?)
        } else {
            format!("input {} missing\n", rel(&f))
        };
    }
    Ok(s)
}

/// The stamp of `step`, without the lines of the steps it waits for (`run_one` adds them); `None`: the step keeps none
/// (imagery keeps its own per-unit marks; the scenery's sources their `.ok` marks and its cells `manifest.json`'s
/// `made_from`; the guides decide per picture).
pub(crate) fn of(step: &Step, ctx: &Ctx) -> Result<Option<Stamp>> {
    of_with(step, ctx, false)
}

/// [`of`] for the check on start (`update::setup_stale`): a user's file (the CD image, the patch, the Hebrew packs)
/// whose size is still the one its line in the stamp on disk lists keeps that line, so no start reads a whole CD image.
pub(crate) fn of_quick(step: &Step, ctx: &Ctx) -> Result<Option<Stamp>> {
    of_with(step, ctx, true)
}

fn of_with(step: &Step, ctx: &Ctx, quick: bool) -> Result<Option<Stamp>> {
    let a = &ctx.assets;
    let i = &ctx.inputs;
    let conv = |p: &str| a.join("converted").join(p);
    let (out, stamp, inputs): (Option<PathBuf>, PathBuf, Vec<PathBuf>) = match step.id {
        "extract" => (
            Some(a.join("install")),
            a.join("install.stamp"),
            [Some(i.cd.clone()), i.patch.clone()].into_iter().flatten().collect(),
        ),
        "patch" => (Some(a.join("v1.1")), a.join("v1.1.stamp"), i.patch.iter().cloned().collect()),
        "hebrew" => {
            let files = match &i.hebrew {
                Hebrew::None => vec![],
                Hebrew::Cd(p) => vec![p.clone()],
                Hebrew::Packs { brief, menu } => [brief.clone(), menu.clone()].into_iter().flatten().collect(),
            };
            (Some(a.join("packs/he")), a.join("packs/he.stamp"), files)
        }
        "arm" => (None, conv("arm.stamp"), vec![ctx.repo.join("shared/extra/planes")]),
        "launcher" => (None, conv("launcher.stamp"), vec![]),
        "theatre" => (Some(conv("terrain/theatre")), conv("terrain/theatre.stamp"), vec![]),
        "airbases" => (Some(conv("terrain/airbases.json")), conv("terrain/airbases.json.stamp"), vec![]),
        "keys" => (Some(conv("keys.json")), conv("keys.json.stamp"), vec![]),
        "icon" => (Some(conv("icon.png")), conv("icon.png.stamp"), vec![]),
        "fonts" | "cockpits" | "briefings" | "reference" | "menu" | "menu_he" | "missions" => {
            (Some(conv(step.id)), conv(&format!("{}.stamp", step.id)), vec![])
        }
        "aircraft" => (Some(conv("planes")), conv("planes.stamp"), vec![]),
        "objects" => (Some(conv("objects")), conv("objects.stamp"), vec![]),
        "models" => (Some(a.join(iaf_tools::f15::OUTPUT)), conv("models/f15.stamp"), vec![]),
        _ => return Ok(None),
    };
    let mut text = format!("iaf-setup {:016x}\nstep {}\n", code(step.id, SOURCES), step.id);
    if step.id == "launcher" {
        let xdg = std::env::var_os("XDG_DATA_HOME");
        text += &format!("repo {}\nassets {}\nxdg {xdg:?}\n", ctx.repo.display(), a.display());
    }
    // A file is known by its content, not by where it lies: input line k keeps the stamp's line k when that names the
    // same file under its input (a user's file by any name) with the same size and CRC-32, so the same CD image at
    // another path, or the repo in another checkout, redoes nothing. A user's file that is gone (moved or deleted after
    // setup) keeps its line too: what was made from it is still there. `quick`: a user's file of the same size.
    let old = std::fs::read_to_string(&stamp).unwrap_or_default();
    let mut old = old.lines().filter(|l| l.starts_with("input ")).peekable();
    for (k, p) in inputs.iter().enumerate() {
        if !p.exists() {
            // Gone: when every input from here on is gone, the lines left as they were (a folder's name where it lay
            // before), at least one per input; else its line, or a folder's every line under it.
            let left: Vec<&str> = old.clone().collect();
            if inputs[k..].iter().all(|q| !q.exists()) && left.len() >= inputs.len() - k {
                text += &left.iter().map(|w| format!("{w}\n")).collect::<String>();
                break;
            }
            let under = format!("input {}", p.join("").display());
            match old.next() {
                Some(w) => text += &format!("{w}\n"),
                None => text += &format!("input {} missing\n", p.display()),
            }
            while let Some(w) = old.next_if(|w| w.starts_with(&under)) {
                text += &format!("{w}\n");
            }
            continue;
        }
        let files = if p.is_dir() {
            let mut v = iaf_tools::walk_files(p)?;
            v.sort();
            v
        } else {
            vec![p.clone()]
        };
        for f in files {
            let was = old.next();
            let m = std::fs::metadata(&f)?;
            let rel = f.strip_prefix(p).unwrap_or(&f).to_string_lossy().replace('\\', "/");
            let same = |crc: Option<u32>| {
                was.is_some_and(|w| {
                    let mut r = w.rsplitn(3, ' ');
                    let (c, size, path) = (r.next(), r.next(), r.next().unwrap_or_default().replace('\\', "/"));
                    size == Some(&m.len().to_string())
                        && crc.is_none_or(|crc| c == Some(&format!("{crc:08x}")))
                        && (rel.is_empty() || path.ends_with(&format!("/{rel}")))
                })
            };
            if quick && f == *p && same(None) {
                text += &format!("{}\n", was.unwrap_or_default());
                continue;
            }
            let crc = crc_file(&f)?;
            text += &match was {
                Some(w) if same(Some(crc)) => format!("{w}\n"),
                _ => format!("input {} {} {crc:08x}\n", f.display(), m.len()),
            };
        }
    }
    Ok(Some(Stamp { path: stamp, text, output: out, view: None, pending: false, again: false, old: None }))
}

/// Where Modern IAF's step `id` keeps its stamp.
pub(crate) fn sim_stamp_path(assets: &Path, id: &str) -> PathBuf {
    assets.join("converted/modern-iaf").join(format!("{id}.stamp"))
}

/// The stamp of one of Modern IAF's steps (`sim::sim_plan`), in `converted/modern-iaf/`: the code or the rules' number
/// (`head`), the authored data it reads; for the terrain, what `iaf-sim terrain` itself compares (the box, the Survey
/// sheets' names and sizes, the bases' outlines and pavement); for the airbases, the OpenStreetMap extracts' hashes; for
/// the scenery, the ground's stamp, its sources' hashes and the bases' layouts.
pub(crate) fn sim_of(step: &Step, ctx: &SimCtx) -> Result<Option<Stamp>> {
    use iaf_tools::{sim_bases, sim_coast, sim_scenery, sim_terrain};
    let a = &ctx.assets;
    let Some((out, inputs)) = sim_io(step.id, ctx) else { return Ok(None) };
    let (run, data) = (ctx.terrain(), ctx.data());
    let geo = sim_bases::theatre_geo(run.area);
    let mut text = format!("{}\nstep {}\n", head(step.id), step.id);
    // The terrain's inputs and rules; the scenery's too: its roofs and walls take the photo's colours (the steps after
    // the terrain see only its frame and heights, `view`).
    if step.id == "sim-terrain" || step.id == "sim-scenery" {
        text += &format!("built_from {}\n", sim_terrain::stamp(&run));
    }
    if step.id == "sim-terrain" {
        text += &format!("grade {}\n", sim_terrain::grade_text(&run.airbases));
    }
    if step.id == "sim-scenery" {
        text += &format!("sources {}\nbases {}\n", sim_scenery::sources_stamp(geo), sim_scenery::bases_stamp(&data));
    }
    if step.id == crate::sim::IRAN {
        text += &format!("built_from {}\n", sim_terrain::iran::stamp());
    }
    if step.id == "sim-airbases" {
        // The OpenStreetMap extracts the coastline and the inland water are cut from, here or for the game
        // (`sim_coast::coast_and_water`), by their pinned hashes.
        for l in sim_coast::extracts_stamp(geo) {
            text += &format!("osm {l}\n");
        }
    }
    for p in &inputs {
        // The repo's path is not part of what the data is.
        text += &describe_under(p, &ctx.repo)?;
    }
    type View = Box<dyn Fn() -> String + Send + Sync>;
    let view: Option<View> = match step.id {
        // The terrain as the steps after it read it: its box and its height nodes (the airbases' heights, the scenery's
        // ground), not its colour or its code (2026-11-13: a rebuild of the photo alone made every later step run again).
        "sim-terrain" => {
            let (theatre, area) = (a.join(THEATRE), run.area);
            Some(Box::new(move || terrain_view(&theatre, area)))
        }
        // The bases' step as the scenery reads it: the ground types and the inland water.
        "sim-airbases" => {
            let files = [a.join("converted/own/terraintype.dat"), a.join(THEATRE).join(sim_bases::WATER_FILE)];
            Some(Box::new(move || files.iter().map(|f| format!("{:08x}\n", crc_file(f).unwrap_or(0))).collect()))
        }
        _ => None,
    };
    // A Sentinel-2 tile whose download stopped short (`sim_terrain::s2_pending`): the terrain runs until it is whole.
    let pending = step.id == "sim-terrain" && sim_terrain::s2_pending(&run);
    let again = step.id == "sim-scenery" && !sim_scenery::missing(a).is_empty();
    // The stamps of before 2026-12-22 held the code's hash and every byte of the authored files: what the steps' own
    // marks find current stays.
    let assets = a.clone();
    let old = match step.id {
        "sim-terrain" => Some(Old { counts: Box::new(move |_, _| sim_terrain::current(&run)), runs: true }),
        crate::sim::IRAN => {
            let theatre = a.join(sim_terrain::iran::THEATRE);
            Some(Old { counts: Box::new(move |_, _| sim_terrain::iran::built(&theatre)), runs: true })
        }
        "sim-scenery" => {
            Some(Old { counts: Box::new(move |_, _| sim_scenery::old_current(&data, &assets)), runs: true })
        }
        _ => None,
    };
    Ok(Some(Stamp { path: sim_stamp_path(a, step.id), text, output: Some(out), view, pending, again, old }))
}

/// Sim step `id`'s output (it must exist for the stamp to hold) and the authored inputs its stamp describes.
pub(crate) fn sim_io(id: &str, ctx: &SimCtx) -> Option<(PathBuf, Vec<PathBuf>)> {
    let (a, data) = (&ctx.assets, ctx.data());
    Some(match id {
        // What it reads of the bases is in its stamp's "built_from" and "grade".
        "sim-terrain" => (a.join(THEATRE).join("meta.json"), vec![]),
        // Nothing authored: its stamp's "built_from" is all it is made from.
        crate::sim::IRAN => (a.join(iaf_tools::sim_terrain::iran::THEATRE).join("meta.json"), vec![]),
        "sim-db" => (a.join("converted/missions/sim.bdb.json"), vec![data.join("db")]),
        "sim-own" => (
            a.join("converted/own/keys.json"),
            vec![
                data.join("sounds"),
                data.join("keys.json"),
                data.join("planes"),
                // The instructor's lines name the bases' runways (`calls::clips`).
                data.join("airbases"),
                data.join("circuits.json"),
                ctx.repo.join(iaf_tools::sim::F16_GLB),
                ctx.repo.join(iaf_tools::sim::MIG29_GLB),
                ctx.repo.join(iaf_tools::sim::YAK130_GLB),
            ],
        ),
        "sim-airbases" => (
            a.join("converted/own/iaf.ibx"),
            vec![data.join("airbases"), data.join("parking.json"), data.join("circuits.json"), data.join("furniture")],
        ),
        "sim-fm" => (a.join(iaf_tools::sim_fm0::MD_DIR).join("bd.ibx"), vec![]),
        // Its inputs are code and the data built into it (STEP_SOURCES). Its output: the Baz's 3D cockpit's shell,
        // written last (reborn's `models` writes the Ra'am's f15i.glb too, without the shells).
        "sim-models" => (a.join(iaf_tools::raam::BAZ.dir()).join(iaf_tools::raam::COCKPIT_FG), vec![]),
        "sim-scenery" => (a.join(THEATRE).join("scenery/manifest.json"), vec![]),
        // The ambientCG materials and the trees' foliage, composed last (`steps::textures_into`).
        "sim-textures" => (a.join("thirdparty/ambientcg/trees/foliage.json"), vec![]),
        "sim-missions" => (
            a.join("converted/modern-iaf/missions"),
            // The furniture too: a parking spot in a shelter takes the shelter's place (airbases.md §5).
            vec![
                data.join("missions"),
                data.join("ranges"),
                data.join("db"),
                data.join("airbases"),
                data.join("parking.json"),
                data.join("circuits.json"),
                data.join("furniture"),
            ],
        ),
        _ => return None,
    })
}

/// The files that decide sim step `id`'s code (its `STEP_SOURCES`, relative to the repo; a `Cargo.lock:<crate>`
/// entry as `Cargo.lock`).
pub(crate) fn code_paths(id: &str) -> Vec<&'static str> {
    STEP_SOURCES
        .iter()
        .filter(|(s, _)| *s == id)
        .flat_map(|(_, g)| g.iter().flat_map(|g| g.iter()))
        .map(|p| p.split(':').next().unwrap_or(p))
        .collect()
}

/// The theatre's box and the CRC-32 of each height node (`L<l>/h_*.png`), one line each.
fn terrain_view(theatre: &Path, area: [f64; 4]) -> String {
    let mut lines = vec![format!("box {area:?}")];
    for l in 0..=iaf_tools::sim_terrain::ROOT_LEVEL {
        let dir = theatre.join(format!("L{l}"));
        let mut names: Vec<String> = std::fs::read_dir(&dir)
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().to_string())
            .filter(|n| n.starts_with("h_"))
            .collect();
        names.sort();
        for n in names {
            lines.push(format!("L{l}/{n} {:08x}", crc_file(&dir.join(&n)).unwrap_or(0)));
        }
    }
    lines.join("\n") + "\n"
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    fn row(id: &str) -> BTreeSet<&'static str> {
        let (_, groups) = STEP_SOURCES.iter().find(|(s, _)| *s == id).unwrap_or_else(|| panic!("{id}: no row"));
        groups.iter().flat_map(|g| g.iter().copied()).collect()
    }

    #[test]
    fn every_stamped_step_has_a_row_and_every_source_exists() {
        let dir = std::env::temp_dir().join(format!("iaf-stamp-rows-{}", std::process::id()));
        let inputs = crate::Inputs {
            cd: dir.join("cd.iso"),
            patch: Some(dir.join("p.exe")),
            hebrew: Hebrew::Cd(dir.join("he.iso")),
            guides: true,
            scenery: true,
            ..Default::default()
        };
        let ctx = Ctx { assets: dir.clone(), repo: dir.clone(), inputs: inputs.clone(), guides: None };
        let mut stamped: BTreeSet<&str> =
            crate::plan(&inputs).iter().filter(|s| of(s, &ctx).unwrap().is_some()).map(|s| s.id).collect();
        let sim = SimCtx { assets: dir.clone(), repo: dir.clone(), inputs: Default::default() };
        stamped
            .extend(crate::sim_plan(&sim.inputs).iter().filter(|s| sim_of(s, &sim).unwrap().is_some()).map(|s| s.id));
        let rows: BTreeSet<&str> = STEP_SOURCES.iter().map(|(s, _)| *s).collect();
        assert_eq!(stamped, rows, "a row per stamped step, none for others");
        for id in rows {
            let lines = code_lines(id, SOURCES);
            assert!(!lines.contains("missing"), "{id}: {lines}");
        }
    }

    /// The modules and data files `path` (an iaf-tools or iaf-formats source) names: `crate::m`, `iaf_formats::m`
    /// (a name without its own file: the crate's lib.rs), `include_str!` / `include_bytes!` paths. Comment lines are
    /// skipped.
    fn reaches(root: &Path, path: &str) -> Vec<String> {
        let tools = path.starts_with("crates/iaf-tools/");
        let text: String = std::fs::read_to_string(root.join(path))
            .unwrap()
            .lines()
            .filter(|l| !l.trim().starts_with("//"))
            .map(|l| format!("{l}\n"))
            .collect();
        let mut out = Vec::new();
        let module = |krate: &str, name: &str| {
            let f = format!("crates/{krate}/src/{name}.rs");
            if root.join(&f).is_file() { f } else { format!("crates/{krate}/src/lib.rs") }
        };
        let own = if tools { "iaf-tools" } else { "iaf-formats" };
        for (prefix, krate) in [("crate::", own), ("iaf_formats::", "iaf-formats")] {
            for (k, _) in text.match_indices(prefix) {
                if text[..k].ends_with(|c: char| c == '_' || c.is_alphanumeric()) {
                    continue;
                }
                let rest = &text[k + prefix.len()..];
                let names = match rest.strip_prefix('{') {
                    Some(group) => &group[..group.find('}').unwrap()],
                    None => &rest[..rest.find(|c: char| c != '_' && !c.is_alphanumeric()).unwrap_or(rest.len())],
                };
                let names = names.split(|c: char| c != '_' && !c.is_alphanumeric());
                for n in names.filter(|n| !n.is_empty() && *n != "self") {
                    out.push(module(krate, n));
                }
            }
        }
        if tools && text.contains("iaf_formats::") {
            out.push("crates/iaf-formats/src/lib.rs".into());
        }
        let dir = Path::new(path).parent().unwrap();
        for mac in ["include_str!(\"", "include_bytes!(concat!(\"", "include_bytes!(\"", "sheets!(\""] {
            for (k, _) in text.match_indices(mac) {
                let rest = &text[k + mac.len()..];
                let mut p = dir.to_path_buf();
                for c in rest[..rest.find('"').unwrap()].trim_end_matches('/').split('/') {
                    if c == ".." {
                        p.pop();
                    } else {
                        p.push(c);
                    }
                }
                out.push(p.to_string_lossy().replace('\\', "/"));
            }
        }
        out
    }

    #[test]
    fn each_row_holds_its_steps_module_and_everything_it_reaches() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let own = |id: &str| -> &[&str] {
            match id {
                "extract" => &["crates/iaf-tools/src/extract.rs", "crates/iaf-setup/src/bodies.rs"],
                "patch" => &["crates/iaf-tools/src/patch.rs", "crates/iaf-setup/src/bodies.rs"],
                "hebrew" => &[
                    "crates/iaf-tools/src/pack.rs",
                    "crates/iaf-tools/src/extract.rs",
                    "crates/iaf-setup/src/bodies.rs",
                ],
                "arm" => &["crates/iaf-tools/src/convert.rs", "crates/iaf-setup/src/bodies.rs"],
                "theatre" | "airbases" => &["crates/iaf-tools/src/terrain.rs"],
                "models" => &["crates/iaf-tools/src/f15.rs", "crates/iaf-tools/src/raam.rs"],
                "sim-models" => &["crates/iaf-tools/src/f15.rs", "crates/iaf-tools/src/raam.rs"],
                "launcher" => &["tools/install-launcher.sh"],
                "sim-terrain" => &["crates/iaf-tools/src/sim_terrain.rs"],
                "sim-terrain-iran" => {
                    &["crates/iaf-tools/src/sim_terrain.rs", "crates/iaf-tools/src/sim_terrain/iran.rs"]
                }
                "sim-fm" => &["crates/iaf-tools/src/sim_fm0.rs"],
                "sim-textures" => &["crates/iaf-tools/src/thirdparty.rs", "crates/iaf-tools/src/foliage.rs"],
                "sim-db" | "sim-own" | "sim-airbases" | "sim-missions" => {
                    &["crates/iaf-tools/src/sim.rs", "crates/iaf-tools/src/sim_bases.rs"]
                }
                "sim-scenery" => &[
                    "crates/iaf-tools/src/sim_scenery.rs",
                    "crates/iaf-tools/src/scenery.rs",
                    "crates/iaf-tools/src/scenery/cut.rs",
                    "crates/iaf-tools/src/roads.rs",
                ],
                _ => &["crates/iaf-tools/src/convert.rs"],
            }
        };
        for (id, _) in STEP_SOURCES {
            let set = row(id);
            for m in own(id) {
                assert!(set.contains(m), "{id}: its module {m}");
            }
            let read = |f: &str| ["crates/iaf-tools/", "crates/iaf-formats/"].iter().any(|c| f.starts_with(c));
            for f in set.iter().filter(|f| f.ends_with(".rs") && read(f)) {
                for dep in reaches(&root, f) {
                    // The pins say which package is on the server, and decide no step's output: in the rows, each new
                    // package would make every step that holds sim_scenery.rs run again. The cut beside them gives
                    // what the extracts give, whose hashes the airbases' stamp holds.
                    // The course's data counts for the steps that take its words (COURSE, CHECKS).
                    let unread = dep.starts_with("modern-iaf/data/training/")
                        && !["sim-own", "sim-missions"].contains(id)
                        || dep.starts_with("modern-iaf/data/missions/") && *id != "sim-missions";
                    let covered = dep == "crates/iaf-tools/src/progress.rs"
                        || dep.starts_with("crates/iaf-tools/data/ground/")
                        || unread
                        || set.iter().any(|s| dep == *s || dep.starts_with(&format!("{s}/")));
                    assert!(covered, "{id}: {f} reaches {dep}, not in its row");
                }
            }
        }
    }

    #[test]
    fn a_step_stamp_changes_only_with_its_own_sources() {
        let changed = |path: &str| -> Vec<(&'static str, u64)> {
            SOURCES.iter().map(|&(f, h)| (f, if f == path { h ^ 1 } else { h })).collect()
        };
        let differs = |id: &str, path: &str| code(id, SOURCES) != code(id, &changed(path));
        let cockpit = "crates/iaf-tools/src/convert.rs";
        assert!(differs("cockpits", cockpit) && differs("objects", cockpit));
        assert!(!differs("extract", cockpit) && !differs("patch", cockpit) && !differs("theatre", cockpit));
        let ptt = "crates/iaf-formats/src/ptt.rs";
        assert!(differs("theatre", ptt) && !differs("cockpits", ptt) && !differs("extract", ptt));
        let shared = "crates/iaf-formats/src/bytes.rs";
        assert!(differs("extract", shared) && differs("cockpits", shared));
        assert!(!differs("extract", "crates/iaf-tools/src/progress.rs"), "logging decides no output");
        assert!(differs("cockpits", "Cargo.lock:image") && !differs("extract", "Cargo.lock:image"));
        assert!(differs("models", "crates/iaf-tools/data/f15-livery/bird.png"), "a folder's files");
        let steps = "crates/iaf-setup/src/steps.rs";
        assert!(STEP_SOURCES.iter().all(|(id, _)| !differs(id, steps)), "steps.rs: the calls only");
        assert!(differs("extract", "crates/iaf-setup/src/bodies.rs"));
        // The Epic Fury map's module leaves today's theatre and the steps after it as they are.
        let iran = "crates/iaf-tools/src/sim_terrain/iran.rs";
        assert!(
            differs("sim-terrain-iran", iran) && differs("sim-terrain-iran", "crates/iaf-tools/src/sim_terrain.rs")
        );
        assert!(["sim-terrain", "sim-scenery", "sim-airbases", "sim-missions"].iter().all(|id| !differs(id, iran)));
        // A lesson's words redo the instructor's clips and the missions' briefings, a check ride its missions alone.
        let rerun = |path: &str| -> Vec<&'static str> {
            STEP_SOURCES.iter().map(|(id, _)| *id).filter(|id| differs(id, path)).collect()
        };
        assert_eq!(rerun("modern-iaf/data/training/lessons/pattern.json"), ["sim-own", "sim-missions"]);
        assert_eq!(rerun("modern-iaf/data/missions/f16d_ground_check.json"), ["sim-missions"]);
        // The voices step (`iaf-sim voices`) is the clip makers' tool: no step's code.
        let voices = "crates/iaf-tools/src/sim_voices.rs";
        assert!(SOURCES.iter().any(|(f, _)| *f == voices) && STEP_SOURCES.iter().all(|(id, _)| !differs(id, voices)));
    }

    /// The sources in the game's own crates, which `reaches` does not follow, and the bases' files.
    #[test]
    fn the_sources_in_other_crates_and_the_bases_count() {
        let holds = |id: &str, files: &[&str]| files.iter().for_each(|f| assert!(row(id).contains(f), "{id}: {f}"));
        let frame = "crates/iaf-avionics/src/frame.rs";
        holds("sim-own", &[frame, "crates/iaf-flight/src/data_set.rs", "Cargo.lock:image"]);
        holds("sim-missions", &[frame, "crates/iaf-avionics/src/heights.rs", "crates/iaf-ai/src/raid.rs"]);
        for id in ["models", "sim-models"] {
            holds(id, &["crates/iaf-flight/src/model_pose.rs", "crates/iaf-flight/src/params.rs"]);
        }
        assert!(DECIDES.iter().all(|d| d.2.contains(&frame)), "the ground's look-at lists");
        let ctx = SimCtx { assets: "a".into(), repo: "r".into(), inputs: Default::default() };
        for id in ["sim-own", "sim-missions"] {
            let inputs = sim_io(id, &ctx).unwrap().1;
            assert!(["airbases", "circuits.json"].iter().all(|f| inputs.contains(&ctx.data().join(f))), "{id}");
        }
    }

    /// A step with a number (RULES): the files that decide its output, and their fingerprint when the number was last
    /// looked at. The test fails on a change of one of them (comments, blank lines and tests apart). Then ask: does the
    /// step make the same files? If not, raise its number in RULES (a new ground type or a new building rule raises
    /// sim_scenery.rs's VERSION too, the ground's own rules its stamp's: the steps' own marks decide what is made
    /// again). Either way write the fingerprint the failure prints.
    const DECIDES: &[(&str, u64, &[&str])] = &[
        (
            "sim-terrain",
            0x226b7fd3b4b3e99f,
            &[
                "crates/iaf-tools/src/sim_terrain.rs",
                "crates/iaf-tools/src/imagery.rs",
                "crates/iaf-tools/src/imagery_run.rs",
                "crates/iaf-tools/src/itm.rs",
                "crates/iaf-tools/src/georef.rs",
                "crates/iaf-tools/src/sim_coast.rs",
                "crates/iaf-tools/src/sim_bases.rs",
                "crates/iaf-tools/src/scenery.rs",
                "crates/iaf-tools/src/airbases.rs",
                "crates/iaf-avionics/src/frame.rs",
            ],
        ),
        (
            "sim-terrain-iran",
            0x50c46c8c653be457,
            &[
                "crates/iaf-tools/src/sim_terrain/iran.rs",
                "crates/iaf-tools/src/sim_terrain.rs",
                "crates/iaf-tools/src/imagery.rs",
                "crates/iaf-tools/src/scenery.rs",
                "crates/iaf-tools/src/roads.rs",
                "crates/iaf-tools/src/sim_bases.rs",
                "crates/iaf-tools/src/sim_scenery.rs",
                "crates/iaf-formats/src/terrain_types.rs",
                "crates/iaf-avionics/src/scenery.rs",
                "crates/iaf-avionics/src/roads.rs",
                "crates/iaf-tools/src/imagery_run.rs",
                "crates/iaf-tools/src/itm.rs",
                "crates/iaf-tools/src/georef.rs",
                "crates/iaf-tools/src/sim_coast.rs",
                "crates/iaf-avionics/src/frame.rs",
            ],
        ),
        (
            "sim-airbases",
            0xc070552ba03d0a3f,
            &[
                "crates/iaf-tools/src/sim_bases.rs",
                "crates/iaf-tools/src/sim_coast.rs",
                "crates/iaf-tools/src/scenery.rs",
                "crates/iaf-tools/src/mission_edit.rs",
                "crates/iaf-tools/src/airbases.rs",
                "crates/iaf-formats/src/terrain_types.rs",
                "crates/iaf-avionics/src/frame.rs",
                "crates/iaf-avionics/src/heights.rs",
                "crates/iaf-avionics/src/scenery.rs",
            ],
        ),
        (
            "sim-scenery",
            0x608610ecfd1b2dff,
            &[
                "crates/iaf-tools/src/sim_scenery.rs",
                "crates/iaf-tools/src/scenery.rs",
                "crates/iaf-tools/src/scenery/cut.rs",
                "crates/iaf-tools/src/roads.rs",
                "crates/iaf-tools/src/sim_bases.rs",
                "crates/iaf-tools/src/sim_coast.rs",
                "crates/iaf-tools/src/sim_terrain.rs",
                "crates/iaf-tools/src/georef.rs",
                "crates/iaf-formats/src/terrain_types.rs",
                "crates/iaf-avionics/src/scenery.rs",
                "crates/iaf-avionics/src/roads.rs",
                "crates/iaf-avionics/src/frame.rs",
            ],
        ),
    ];

    /// The FNV-1a hash of `files` without comment lines, blank lines and what follows the first `#[cfg(test)]` that
    /// opens a module.
    fn fingerprint(files: &[&str]) -> u64 {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let mut h = 0xcbf29ce484222325u64;
        for f in files {
            let text = std::fs::read_to_string(root.join(f)).unwrap().replace("\r\n", "\n");
            let code = text.split("\n#[cfg(test)]\nmod ").next().unwrap();
            for l in code.lines().filter(|l| !l.trim().is_empty() && !l.trim().starts_with("//")) {
                for b in l.bytes().chain(*b"\n") {
                    h = (h ^ u64::from(b)).wrapping_mul(0x100000001b3);
                }
            }
        }
        h
    }

    #[test]
    fn a_change_of_the_ground_code_is_looked_at() {
        let ids = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        let (numbered, held): (Vec<&str>, Vec<&str>) =
            (RULES.iter().map(|r| r.0).collect(), DECIDES.iter().map(|d| d.0).collect());
        assert_eq!(ids(&numbered), ids(&held));
        let new: Vec<String> = DECIDES
            .iter()
            .filter(|d| fingerprint(d.2) != d.1)
            .map(|d| format!("{}: 0x{:016x}", d.0, fingerprint(d.2)))
            .collect();
        assert!(new.is_empty(), "read DECIDES's comment, then write these fingerprints:\n{}", new.join("\n"));
    }

    /// The voices' lock lies outside every sim step's inputs: a voices run that makes no clip leaves the player's
    /// setup as it is.
    #[test]
    fn the_voices_lock_is_no_sim_input() {
        let ctx = SimCtx { assets: "a".into(), repo: "r".into(), inputs: Default::default() };
        let lock = ctx.data().join(iaf_tools::sim_voices::LOCK);
        for (id, _) in STEP_SOURCES {
            for input in sim_io(id, &ctx).map(|(_, i)| i).unwrap_or_default() {
                assert!(!lock.starts_with(&input), "{id}: {}", input.display());
            }
        }
        assert!(sim_io("sim-own", &ctx).unwrap().1.contains(&ctx.data().join("sounds")), "the sound folder is one");
    }

    /// A sim stamp names its inputs relative to the repo, whatever the checkout's path.
    #[test]
    fn sim_inputs_are_relative() {
        let dir = std::env::temp_dir().join(format!("iaf-stamp-rel-{}", std::process::id()));
        std::fs::create_dir_all(dir.join("modern-iaf/data/db")).unwrap();
        std::fs::write(dir.join("modern-iaf/data/db/a.json"), "{}").unwrap();
        let t = describe_under(&dir.join("modern-iaf/data/db"), &dir).unwrap();
        assert!(t.starts_with("input modern-iaf/data/db/a.json 2 "), "{t}");
        assert!(describe_under(&dir.join("nothing"), &dir).unwrap().contains("input nothing missing"));
        let _ = std::fs::remove_dir_all(&dir);
    }
}
