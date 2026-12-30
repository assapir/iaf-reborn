//! Modern IAF's data compilers (`iaf-sim`, modern-iaf/docs/data-formats.md): the readable unit, weapon and mission files
//! under `modern-iaf/data/` compiled into the shapes the shared readers consume today, with no reader change:
//! - `db`: `db/units/*.json` and `db/weapons/*.json` → `converted/missions/sim.bdb.json` (the parts and hex keys of a
//!   converted `.bdb`, docs/formats/mis.md §4), its models under the key `"sim.bdb"` of
//!   `converted/objects/objects.json` (the scenery's fingerprint leaves that key out), and the weapons' motion in
//!   `converted/own/resource/weaponsmotion/weapons.ibx` (`[WEAPONnnn]` by type, the shape `weapon_db.gd` reads; the
//!   game reads it once A1's `install_dir()` switch points there);
//! - `missions`: `missions/*.json` → `converted/modern-iaf/missions/<id>.json` + `missionlist.json`, built with the
//!   mission editor's builders (`mission_edit`), `bdb: "sim.bdb"`;
//! - `own`: `sounds/soundprop.json` and its clips → `converted/own/resource/soundfiles/` (`soundprop.trx`, the
//!   columns `sound_table.gd` reads), `keys.json` → `converted/own/keys.json` (the shape `key_table.gd` reads).
//!
//! Nothing is read from the install or the exe: every figure comes from the data files, each with its source; every
//! clip from an open licence or our own tones (`modern-iaf/data/sounds/SOURCES.md`).

use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::path::Path;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Map, Value, json};

use crate::flights;
use crate::log;
use crate::mission_edit;
use crate::mission_edit::Heights;
use crate::progress::{Progress, check};
use crate::sim_bases::{self, Base};
use crate::training;
use iaf_avionics::stores::{STATIONS, pylon_index};

pub use crate::sim_files::{BDB, BDB_FILE};
pub const OBJECTS_FILE: &str = "converted/objects/objects.json";
pub const IBX_FILE: &str = "converted/own/resource/weaponsmotion/weapons.ibx";
/// The sim's missions: their own folder, beside the original's `converted/missions` (whose readers and tests take
/// every file there as an original mission).
pub const MISSIONS_DIR: &str = "converted/modern-iaf/missions";
/// The sim's converted folder's name before the project folder became `modern-iaf/` (2026-11-10).
const OLD_CONVERTED: &str = "converted/iaf-2026";

/// Renames the sim's converted folder from its old name (`converted/iaf-2026`) to `converted/modern-iaf` once, when
/// only the old one exists, and the setup's stamps there to the new data path (`input modern-iaf/...`), so the built
/// data is kept rather than compiled again. True when anything changed.
pub fn move_old_converted(assets: &Path) -> Result<bool> {
    let (old, new) = (assets.join(OLD_CONVERTED), assets.join("converted/modern-iaf"));
    let mut changed = false;
    if old.is_dir() && !new.exists() {
        std::fs::rename(&old, &new).with_context(|| format!("{} -> {}", old.display(), new.display()))?;
        eprintln!("Modern IAF: moved {} to {} (the folder's new name)", old.display(), new.display());
        changed = true;
    }
    for e in std::fs::read_dir(&new).into_iter().flatten().flatten() {
        let p = e.path();
        if p.extension().is_some_and(|x| x == "stamp") {
            let t = std::fs::read_to_string(&p)?;
            if t.contains("\ninput iaf-2026/") {
                std::fs::write(&p, t.replace("\ninput iaf-2026/", "\ninput modern-iaf/"))?;
                changed = true;
            }
        }
    }
    Ok(changed)
}
/// The sim's sound table and clips (the original's `resource/soundfiles` layout, docs/sound.md §1).
pub const SOUNDS_DIR: &str = "converted/own/resource/soundfiles";
/// The sim's key table (the shape of `iaf-convert keys`' `converted/keys.json`, read by `key_table.gd`).
pub const KEYS_FILE: &str = "converted/own/keys.json";
/// The same table with the laptop map's keys (`keys.json`'s `laptop` column; modern-iaf/docs/front-end.md §9.1).
pub const KEYS_LAPTOP_FILE: &str = "converted/own/keys_laptop.json";
/// The sim's aircraft descriptors (aircraft_model.gd through `Settings.planes_folder()`): `<plane>/aircraft.json` and the
/// index `aircraft.json`, under the assets root.
pub const PLANES_DIR: &str = "converted/own/planes";
/// The sim's F-16 model (the Barak's; the Sufa's f16i.glb has the same frames), from which `own` describes the F-16.
pub const F16_GLB: &str = "shared/extra/models/f16/f16d.glb";
/// The sim's MiG-29A model (an AI jet, modern-iaf/docs/ai-plan.md K2), from which `own` describes the `mig29a` plane.
pub const MIG29_GLB: &str = "shared/extra/models/mig29/mig29.glb";
/// The sim's Yak-130 model (an AI jet, modern-iaf/docs/campaign-plan.md §3, §16.2), from which `own` describes the
/// `yak130` plane: the FlightGear Yak-130 in Iran's paint (`iaf-convert yak130-detailed`, crate::yak130).
pub const YAK130_GLB: &str = "shared/extra/models/yak130/yak130.glb";
/// The F-16's stations the sim's loadout hangs stores on (glTF metres on our model), each where its store's origin
/// goes: a store with no original model hangs by its own origin (player_weapons.gd `_pilon_of`). The model's own
/// helpers are the original's, which put the AIM-9 about a missile diameter above and outboard of our rails and the
/// tank's top inside the wing (modern-iaf/docs/data-formats.md §3, side and front views).
///   - 1 and 9 (StationA, StationI): on the outer side of the launcher rails that end the wing (their outer face x
///     4.795 m, z 1.17 to 3.54 m in f16d.glb and f16i.glb, rising 3.5° aft, `F16_SIM_PITCH`), level with the wing, as
///     photographs of the Sufa and the Barak show (modern-iaf/docs/data-formats.md §3), the missile turned so its
///     hangers face the rail (`F16_SIM_ROLL`). The places are FlightGear's (loads_models-tip.xml: the AIM-9 4.865 m
///     out, the AIM-120 4.885 m, 0.01 m down, 1.16 m aft of its origin, 1.05 m ahead of ours): 4.89 m out for
///     all, so the thickest body (the AIM-120's, 91 mm in our model) clears the rail and every missile's hangers (0.089
///     to 0.098 m above its axis) reach it;
///   - 2 and 8 (StationB, StationH), 3 and 7 (StationC, StationG): under the outboard and middle pylons (x ±3.97 and
///     ±2.98 m, bottoms y −0.321 and −0.391 m at their noses, rising aft 3.1° and 4.5°, z 1.89 to 3.10 and 0.71 to
///     3.12 m), the AIM-9's axis one body radius below the pylon's bottom at its middle (−0.288 and −0.296 m;
///     inferred);
///   - 4 and 6 (StationD, StationF): under the inboard pylons (x ±1.73 m, bottom y −0.341 m, z −0.18 to 2.23 m), the
///     370 US gal tank's top (0.328 m above its origin in stores/f16ftk.glb) on the pylon's bottom.
///   - 5 (StationE): the Sufa's targeting pod station, the right chin hardpoint under the intake (ours: the sim's
///     station 5; the model's centreline helper is StationK's place, below): under the model's right chin
///     pylon (`PylonChinR`, FlightGear's fuselage pylon, tools/f16/base.py `CHIN_PYLONS`), where FlightGear hangs its
///     Litening (loads_models.xml: 0.69 m right, its axis 1.02 m down, 2.25 m ahead of its origin, 1.05 m aft of
///     ours): the pod's top on the pylon's bottom at x 0.69 m, y −0.82 m, z −1.20 m (`F16_SIM_LUGS`), its axis
///     0.2 m lower; the right side as the Sufa's Litening (modern-iaf/docs/weapons.md §7).
///   - 5L (StationJ, the engine's 13th station, `iaf_avionics::stores::CHIN_LEFT`; ours): the navigation pod's left
///     chin hardpoint under the model's left chin pylon (`PylonChinL`), where FlightGear hangs its AN-AAQ-13
///     (loads_models.xml `Station11_LANTIRNnav`: 0.66 m left, its axis 1.02 m down, 2.45 m ahead of its origin): the
///     axis at x −0.66 m, y −1.02 m, z −1.40 m, the pod's top (its mount, 0.428 m above the axis in lantirn.glb) at
///     y −0.592 m (`F16_SIM_LUGS`), as FlightGear places it (modern-iaf/docs/weapons.md §7.3).
///   - 5, the centreline (StationK, the engine's 14th station, `iaf_avionics::stores::CENTRELINE`; ours): the 300 US
///     gal tank under the model's centreline pylon (FlightGear's central-pylon.ac on the model's own StationE helper,
///     its bottom y −1.01 m, z −0.43 to 2.49 m): the tank's attach point (its origin in stores/f16ftk300.glb) under the
///     pylon's middle, x 0, z 1.034 m, its axis at y −1.307 m, so its body's top (0.297 m above the axis) touches the
///     pylon's bottom (modern-iaf/docs/weapons.md §7.3).
///
/// These are the rail points the missiles hang at; the stores that hang by their lugs take `F16_SIM_LUGS` instead.
const F16_SIM_STATIONS: [(&str, [f64; 3]); 11] = [
    ("StationA", [-4.89, -0.01, 2.21]),
    ("StationB", [-3.974, -0.352, 2.496]),
    ("StationC", [-2.986, -0.36, 1.912]),
    ("StationD", [-1.735, -0.669, 1.023]),
    ("StationE", [0.69, -1.02, -1.2]),
    ("StationF", [1.726, -0.669, 1.023]),
    ("StationG", [2.977, -0.36, 1.912]),
    ("StationH", [3.965, -0.352, 2.496]),
    ("StationI", [4.89, -0.01, 2.21]),
    ("StationJ", [-0.66, -1.02, -1.4]),
    ("StationK", [0.0, -1.307, 1.034]),
];

/// The bomb lugs of the F-16's heavy stations 3 / 7 (StationC, StationG) and 4 / 6 (StationD, StationF): the pylon's
/// bottom at its middle (the same pylons as `F16_SIM_STATIONS`), the descriptor's `lugs`. A bomb, a guided bomb, a tank
/// or a pod hangs the top of its lugs there (stores.gd `LUGGED`, `attach_point`), so the Mk 84 on 3 / 7 hangs under the
/// pylon, not on the AIM-9's axis inside it. The pylons' bottoms slope up aft (4.5°, `F16_SIM_PITCH`): from y −0.391 m
/// at the middle pylon's nose (z 0.707 m) and −0.340 m at the inboard one's (z −0.182 m), 0.079 m a metre; at their
/// middles, −0.296 m and −0.245 m. Until 2026-11-25 the nose's height, 0.095 m lower: a level store's lugs hung that
/// far below the pylon. The chin pods (E, J) hang their mounts there too; the centreline (K), the 300 US gal tank's
/// body top on the centreline pylon's bottom (y −1.010 m).
const F16_SIM_LUGS: [(&str, [f64; 3]); 7] = [
    ("StationC", [-2.986, -0.296, 1.912]),
    ("StationD", [-1.735, -0.245, 1.023]),
    ("StationE", [0.69, -0.82, -1.2]),
    ("StationF", [1.726, -0.245, 1.023]),
    ("StationG", [2.977, -0.296, 1.912]),
    ("StationJ", [-0.66, -0.592, -1.4]),
    ("StationK", [0.0, -1.01, 1.034]),
];

/// The wing stations' pitch, degrees (nose up +), the descriptor's `pitch`: their stores hang parallel to the pylon's
/// bottom or the launcher rail, nose down, turned about the station's lug point (player_weapons.gd `hang`). FlightGear
/// pitches every store on these stations so (loads_models-tip.xml, -outer.xml: −3.5°; -middle.xml, -inner.xml:
/// −4.5°), and our model's pylons slope so (the middle and inboard pylons' bottoms 4.5°, the outboard one's 3.1°).
const F16_SIM_PITCH: [(&str, f64); 8] = [
    ("StationA", -3.5),
    ("StationB", -3.5),
    ("StationC", -4.5),
    ("StationD", -4.5),
    ("StationF", -4.5),
    ("StationG", -4.5),
    ("StationH", -3.5),
    ("StationI", -3.5),
];

/// The wingtip stations' roll, degrees (about the store's length, right wing down +), the descriptor's `roll`: the
/// missiles' hangers, on their tops, turned inboard to the rail's outer side (player_weapons.gd `hang`), as FlightGear's
/// left and right wing models of them (AIM-9M_LW.ac, AIM-9M_RW.ac).
const F16_SIM_ROLL: [(&str, f64); 2] = [("StationA", 90.0), ("StationI", -90.0)];

/// The F-16 model's own adapters (nodes of f16d.glb / f16i.glb, hidden until shown) by station: the right chin
/// pylon under the Litening, the left one under the navigation pod.
const F16_SIM_PYLONS: [(&str, &str); 2] = [("StationE", "PylonChinR"), ("StationJ", "PylonChinL")];

// --- The readable → hex mapping ------------------------------------------------------------------------------------

/// Every readable field the compilers write, by record: (record, readable name, hex key of the converted JSON,
/// docs/formats/mis.md).
pub const FIELDS: &[(&str, &str, &str)] = &[
    ("unit", "id", "0x514"),
    ("unit", "category", "0x51e"),
    ("unit", "label", "0x528"),
    ("unit", "brain", "0x532"),
    ("unit", "present", "0x53c"),
    ("unit", "radius_m", "0x564"),
    ("unit", "strength", "0x56e"),
    ("unit", "collider", "0x58c"),
    ("unit", "class", "0x5aa"),
    ("unit", "type", "0x5b4"),
    ("present", "name", "0x640"),
    ("present", "model", "0x64a"),
    ("present", "scale", "0x65e"),
    ("weapon", "name", "0x708"),
    ("weapon", "kind", "0x712"),
    ("weapon", "model", "0x730"),
    ("weapon", "drag", "0x73a"),
    ("weapon", "power", "0x744"),
    ("weapon", "blast_m", "0x74e"),
    ("weapon", "kg", "0x758"),
    ("weapon", "generation", "0x762"),
    ("weapon", "type", "0x780"),
    ("mission", "title", "0x44c"),
    ("mission", "time", "0x460"),
    ("mission", "wind_kt", "0x46a"),
    ("mission", "wind_from", "0x474"),
    ("mission", "win", "0x47e"),
    ("mission", "lose", "0x492"),
    ("mission", "category", "0x4d8"),
    ("entity", "name", "0x2bc"),
    ("entity", "unit", "0x2c6"),
    ("entity", "side", "0x2d0"),
    ("entity", "x", "0x2e4"),
    ("entity", "y", "0x2ee"),
    ("entity", "alt_m", "0x2f8"),
    ("entity", "heading", "0x302"),
];

/// The hex key of `record`'s readable `field` (FIELDS).
pub fn hex(record: &str, field: &str) -> &'static str {
    FIELDS.iter().find(|f| f.0 == record && f.1 == field).map(|f| f.2).unwrap_or_else(|| panic!("{record}.{field}"))
}

/// Unit classes: readable name → (bdb class 0x5aa, category 0x51e; docs/damage.md "By class").
const CLASSES: &[(&str, i64, &str)] = &[
    ("fighter", 0x1c, "Controlled aircraft"),
    ("radar_sam", 8, "Radar sam"),
    ("ir_sam", 9, "Infra red sam"),
    ("aaa", 10, "Gundish"),
    ("ground_radar", 11, "Ground radar"),
    ("vehicle", 6, "Vehicle"),
    ("ship", 0xf, "Boat"),
];
/// A brain rule's measures: readable name → condition code (docs/ai.md §4; `brain.gd measure`).
const MEASURES: &[(&str, i64)] = &[
    ("always", 0),
    ("altitude_m", 4),
    ("speed_kt", 6),
    ("target_range_m", 13),
    ("random", 15),
    ("waypoint", 33),
    ("damage_pct", 36),
];
/// A condition's operator → its code (docs/ai.md §4).
const OPS: &[(&str, i64)] = &[("==", 0), (">", 1), ("<", 2), (">=", 3), ("<=", 4), ("!=", 5)];
/// A brain rule's actions: readable name → action code (docs/ai.md §5). No weapon action: the range's drones never
/// shoot (avionics-plan.md §6 slice 1).
const ACTIONS: &[(&str, i64)] = &[
    ("straight", 100),
    ("horizontal", 150),
    ("run_away", 160),
    ("break_90", 170),
    ("hold", 230),
    ("navigate", 240),
    ("select_air_target", 400),
];
/// Weapon kinds: readable name → (sub type 0x780, kind 0x712, station: 9–11 for the gun / chaff / flare, -1 a pylon
/// store; weapons.ibx's OST_* enum, docs/weapons.md §1).
const KINDS: &[(&str, i64, &str, i64)] = &[
    ("gun", 565, "Gun bullet", 9),
    ("chaff", 540, "Chaff", 10),
    ("flare", 550, "Flare", 11),
    ("ir_missile", 570, "Heat missile", -1),
    ("bomb", 500, "Bomb", -1),
    ("radar_missile", 600, "Radar missile", -1),
    ("semi_radar_missile", 610, "Semi radar missile", -1),
    ("ir_sam", 620, "Heat sam", -1),
    ("radar_sam", 630, "Radar sam", -1),
    ("tank", 660, "Shell", -1),
    // Ours: the pair of conformal tanks a loadout hangs on station 0 (no pylon: the flight never carries it as a
    // store; its fuel and drag are the 6-DoF jet's).
    ("conformal_tank", 660, "Shell", -1),
    // Ours: the targeting pod (the original's FLIR pod is a 660 named "FLIR"; player_weapons.gd finds a pod by its
    // name) and the laser-guided bombs (650 without a GPS kit: the guided motion, docs/weapons.md §9.8).
    ("pod", 660, "Shell", -1),
    ("laser_bomb", 650, "Laser bomb", -1),
];
const SIDES: &[(&str, i64)] = &[("blue", 1), ("red", 2)];
/// The Objects fields whose meaning is open (docs/formats/mis.md §4): every reader ignores them; written as the
/// format's usual values.
const OBJECT_REST: &[(&str, i64)] = &[
    ("0x546", 0),
    ("0x550", 0),
    ("0x55a", 0),
    ("0x578", 1),
    ("0x582", 1),
    ("0x596", 1),
    ("0x5a0", 1),
    ("0x5be", 1),
    ("0x5c8", 0),
    ("0x5cd", 0),
    ("0x5d2", 0),
    ("0x5d7", 0),
];
/// Optional figures a unit or weapon may hold for the threat set (modern-iaf/docs/threats.md §6); checked for their
/// sources, not compiled (no shared reader takes them yet).
const THREAT_FIGURES: &[&str] =
    &["range_km", "min_range_km", "ceiling_m", "floor_m", "speed_ms", "mach", "radar_km", "g_limit", "warhead_kg"];
/// The sub-folder of `db` that holds the drafts: records pending the user's decision, which `iaf-sim db` skips
/// (modern-iaf/docs/data-formats.md §11).
pub const DRAFTS: &str = "db/drafts";
const LB_PER_KG: f64 = 1.0 / 0.45359;

fn side(name: &str) -> Result<i64> {
    SIDES.iter().find(|t| t.0 == name).map(|t| t.1).with_context(|| format!("unknown side \"{name}\""))
}

// --- Reading the data -----------------------------------------------------------------------------------------------

/// A data file: its path (for messages) and its JSON.
pub struct File {
    pub name: String,
    pub v: Value,
}

/// Every `*.json` in `dir`, by file name.
pub fn read_dir(dir: &Path) -> Result<Vec<File>> {
    let mut out = vec![];
    if !dir.exists() {
        return Ok(out);
    }
    for e in std::fs::read_dir(dir).with_context(|| dir.display().to_string())? {
        let p = e?.path();
        if p.extension().is_some_and(|x| x == "json") {
            let text = std::fs::read_to_string(&p).with_context(|| p.display().to_string())?;
            let v = serde_json::from_str(&text).with_context(|| p.display().to_string())?;
            out.push(File { name: p.display().to_string(), v });
        }
    }
    out.sort_by(|a, b| a.name.cmp(&b.name));
    Ok(out)
}

fn text<'a>(f: &'a File, k: &str) -> Result<&'a str> {
    f.v[k].as_str().with_context(|| format!("{}: \"{k}\" must be a string", f.name))
}

fn number(f: &File, k: &str) -> Result<f64> {
    f.v[k].as_f64().with_context(|| format!("{}: \"{k}\" must be a number", f.name))
}

fn int(f: &File, k: &str) -> Result<i64> {
    f.v[k].as_i64().with_context(|| format!("{}: \"{k}\" must be a whole number", f.name))
}

/// A figure the file holds: not null, not an empty list (a route with no points).
fn given(v: &Value) -> bool {
    !v.is_null() && v.as_array().is_none_or(|a| !a.is_empty())
}

/// Every figure named in `figures` that `f` holds (a dotted name reaches into an object: "motion._limitVel", or
/// "loadout.*" every key of one) has a source: a footnote of the file's `footnotes`, "inferred" or "open".
fn check_sources(f: &File, figures: &[&str]) -> Result<()> {
    let notes = f.v["footnotes"].as_object();
    let mut names = vec![];
    for fig in figures {
        match fig.split_once('.') {
            Some((obj, "*")) => {
                names.extend(f.v[obj].as_object().into_iter().flatten().map(|(k, _)| format!("{obj}.{k}")))
            }
            Some((obj, k)) if given(&f.v[obj][k]) => names.push(fig.to_string()),
            None if given(&f.v[*fig]) => names.push(fig.to_string()),
            _ => {}
        }
    }
    for n in names {
        let src = f.v["sources"][&n].as_str().with_context(|| format!("{}: \"{n}\" has no source", f.name))?;
        for s in src.split(',').map(str::trim) {
            let known = s == "inferred" || s == "open" || notes.is_some_and(|m| m.contains_key(s));
            ensure!(known, "{}: source \"{s}\" of \"{n}\" is not in \"footnotes\"", f.name);
        }
    }
    Ok(())
}

/// The units, weapons and AI brains, each with its bdb number.
pub struct Db {
    pub units: Vec<File>,
    pub weapons: Vec<File>,
    pub brains: Vec<File>,
}

impl Db {
    pub fn read(data: &Path) -> Result<Self> {
        let db = Db {
            units: read_dir(&data.join("db/units"))?,
            weapons: read_dir(&data.join("db/weapons"))?,
            brains: read_dir(&data.join("db/brains"))?,
        };
        for (files, what) in [(&db.units, "unit"), (&db.weapons, "weapon"), (&db.brains, "brain")] {
            let (mut numbers, mut ids) = (HashSet::new(), HashSet::new());
            for f in files {
                // An approved draft drops its "status" as it moves out of db/drafts.
                ensure!(f.v.get("status").is_none(), "{}: a record with a \"status\" belongs in {DRAFTS}", f.name);
                let n = int(f, "number")?;
                ensure!((1..1000).contains(&n), "{}: number {n} is not 1..999", f.name);
                ensure!(numbers.insert(n), "{}: {what} number {n} is taken", f.name);
                ensure!(ids.insert(text(f, "id")?.to_string()), "{}: {what} id is taken", f.name);
            }
        }
        Ok(db)
    }

    /// The unit whose `id` is `id`.
    pub fn unit(&self, id: &str) -> Result<&File> {
        self.units.iter().find(|u| u.v["id"] == id).with_context(|| format!("no unit \"{id}\""))
    }

    fn weapon(&self, id: &str) -> Result<&File> {
        self.weapons.iter().find(|w| w.v["id"] == id).with_context(|| format!("no weapon \"{id}\""))
    }

    fn brain(&self, id: &str) -> Result<&File> {
        self.brains.iter().find(|b| b.v["id"] == id).with_context(|| format!("no brain \"{id}\""))
    }
}

/// A brain record's rules as the bdb's Brains and Actions rows (`brain.gd rules_of`, docs/ai.md §2): each rule
/// `{"if": [[measure, op, value] | ["always"]], "then": [action]}`, evaluated in order every period; the first rule
/// that fires per action type wins (the brain's gate), so a later "navigate" runs only when no manoeuvre fired before
/// it. An action's row id is its code.
fn brain_rows(b: &File, actions: &mut BTreeSet<i64>) -> Result<Value> {
    let mut rules = vec![];
    for (i, r) in b.v["rules"]
        .as_array()
        .filter(|r| !r.is_empty())
        .context(format!("{}: no \"rules\"", b.name))?
        .iter()
        .enumerate()
    {
        let what = |k: &str| format!("{}: rules[{i}].{k}", b.name);
        let mut conds = vec![];
        for c in r["if"].as_array().filter(|c| !c.is_empty()).with_context(|| what("if"))? {
            let name = c[0].as_str().unwrap_or("");
            let code = MEASURES
                .iter()
                .find(|m| m.0 == name)
                .with_context(|| format!("{}: no measure {name:?}", what("if")))?
                .1;
            let (op, value) = if code == 0 {
                (0, 1.0)
            } else {
                let op = OPS
                    .iter()
                    .find(|o| c[1] == o.0)
                    .with_context(|| format!("{}: no operator {}", what("if"), c[1]))?
                    .1;
                (op, c[2].as_f64().with_context(|| format!("{}: {name} needs a number", what("if")))?)
            };
            conds.push(json!([-1, code, op, value]));
        }
        let mut acts = vec![];
        for a in r["then"].as_array().filter(|a| !a.is_empty()).with_context(|| what("then"))? {
            let code = ACTIONS.iter().find(|x| a == x.0).with_context(|| format!("{}: no action {a}", what("then")))?.1;
            actions.insert(code);
            acts.push(json!([0, 0, code, -1, 0]));
        }
        rules.push(json!({"0x14": 0, "0x1ae": 1, "_class": "CDMEBrainRule", "list16": conds, "list20": acts}));
    }
    Ok(json!({
        "0x14": 0, "0x1e": int(b, "number")?, "0x1f4": text(b, "name")?, "0x208": 1, "_class": "CDMEBrainItem",
        "rules0": {"_class": "CObList", "items": rules}, "rules1": {"_class": "CObList", "items": []},
    }))
}

// --- db -------------------------------------------------------------------------------------------------------------

/// A part of the bdb: its rows, then the placeholder row every part ends with (0x14 = 1, "Add data here").
fn part(class: &str, item: &str, name_key: &str, mut rows: Vec<Value>) -> Value {
    let next = rows.iter().filter_map(|r| r["0x1e"].as_i64()).max().unwrap_or(0) + 1;
    rows.push(json!({"0x14": 1, "0x1e": next, name_key: "Add data here", "_class": item}));
    json!({"_class": class, "items": rows})
}

/// The compiled object database (`sim.bdb.json`), its models ({present id: model path}) and its `weapons.ibx` text.
pub fn compile_db(db: &Db) -> Result<(Value, Map<String, Value>, String)> {
    let (mut objects, mut present, mut weapons, mut models) = (vec![], vec![], vec![], Map::new());
    let mut add_present = |id: i64, name: &str, model: &str, scale: f64| {
        present.push(json!({
            "0x14": 0, "0x1e": id, hex("present", "name"): name, hex("present", "model"): model, "0x654": 0,
            hex("present", "scale"): scale, "_class": "CDMEPresentItem",
        }));
        if !model.is_empty() {
            models.insert(id.to_string(), json!(model));
        }
    };
    for w in &db.weapons {
        check_sources(w, &["kg", "empty_kg", "power", "blast_m", "drag", "motion.*"])?;
        check_sources(w, THREAT_FIGURES)?;
        let (kind, n) = (text(w, "kind")?, int(w, "number")?);
        let (sub, kind_name, station) = KINDS
            .iter()
            .find(|k| k.0 == kind)
            .map(|k| (k.1, k.2, k.3))
            .with_context(|| format!("{}: unknown kind \"{kind}\"", w.name))?;
        // A pylon store's weight loads the jet (the gun's rounds, chaff and flare weigh nothing here).
        ensure!(station >= 0 || number(w, "kg")? > 0.0, "{}: a pylon store needs its weight (\"kg\" > 0)", w.name);
        let model = w.v["model"].as_str().unwrap_or("");
        // A weapon's Present record follows the units' (ids 1000 + number).
        let pid = if model.is_empty() { 0 } else { 1000 + n };
        if pid > 0 {
            add_present(pid, text(w, "id")?, model, 1.0);
        }
        let mut rec = json!({
            "0x14": 0, "0x1e": n, hex("weapon", "name"): text(w, "name")?, hex("weapon", "kind"): kind_name,
            "0x71c": "", "0x726": "", hex("weapon", "model"): pid, hex("weapon", "drag"): number(w, "drag")?,
            hex("weapon", "power"): number(w, "power")?, hex("weapon", "blast_m"): number(w, "blast_m")?,
            hex("weapon", "kg"): (number(w, "kg")? * LB_PER_KG).round(),
            hex("weapon", "generation"): int(w, "generation")? as f64, "0x76c": 4, "0x776": "N.A",
            hex("weapon", "type"): sub, "_class": "CDMEWeaponsItem",
        });
        // A tank's own empty weight (ours: no field in the original's record; weapon_db.gd reads "empty_lb").
        if given(&w.v["empty_kg"]) {
            rec["empty_lb"] = json!((number(w, "empty_kg")? * LB_PER_KG).round());
        }
        // Ours, unhexed: what the store needs from another and what it gives (modern-iaf/docs/weapons.md §7.1; a laser
        // bomb needs the laser a targeting pod gives), for weapon_db.gd and the release rule (stores.rs unmet).
        for k in ["needs", "gives"] {
            if given(&w.v[k]) {
                let ok = w.v[k].as_array().is_some_and(|a| a.iter().all(Value::is_string));
                ensure!(ok, "{}: \"{k}\" must be a list of names", w.name);
                rec[k] = w.v[k].clone();
            }
        }
        // Ours, unhexed: a pod (a shell that is not a tank), which the Real jettison keeps (player_weapons.gd).
        if w.v["kind"] == "pod" {
            rec["pod"] = json!(true);
        }
        // Ours, unhexed: an air-to-air missile the emergency jettison ejects (the F-15's AIM-7, player_weapons.gd).
        if w.v["jettison"] == true {
            rec["jettison"] = json!(true);
        }
        weapons.push(rec);
    }
    for u in &db.units {
        check_sources(
            u,
            &["type", "scale", "radius_m", "strength", "hardness_m", "tail", "max_takeoff_kg", "loadout.*"],
        )?;
        check_sources(u, THREAT_FIGURES)?;
        let n = int(u, "number")?;
        let (class, category) = CLASSES
            .iter()
            .find(|c| c.0 == text(u, "class").unwrap_or(""))
            .map(|c| (c.1, c.2))
            .with_context(|| format!("{}: unknown class {}", u.name, u.v["class"]))?;
        add_present(n, text(u, "id")?, u.v["model"].as_str().unwrap_or(""), number(u, "scale")?);
        let mut hard = vec![0i64; 2 * STATIONS];
        for (wid, count) in u.v["loadout"].as_object().into_iter().flatten() {
            let w = db.weapon(wid).with_context(|| u.name.clone())?;
            let station = KINDS.iter().find(|k| w.v["kind"] == k.0).map_or(-1, |k| k.3);
            ensure!(station >= 9, "{}: {wid} is a pylon store: give it under \"pylons\"", u.name);
            hard[2 * station as usize] = int(w, "number")?;
            hard[2 * station as usize + 1] = count.as_i64().with_context(|| format!("{}: loadout.{wid}", u.name))?;
        }
        // A flyable jet's gun rounds are the record's (loadout.<gun>): the sim's gun counts them down to empty, so a
        // jet without a count is refused rather than flying with no gun or an endless one.
        ensure!(
            u.v["airframe"].is_null() || hard[2 * 9 + 1] > 0,
            "{}: a flyable jet needs its gun rounds (\"loadout\": {{\"<gun id>\": rounds}})",
            u.name
        );
        for (st, p) in u.v["pylons"].as_object().into_iter().flatten() {
            // Pylon stations A..I are stations 0..8 (CArmament, docs/formats/mis.md "CArmament"), J 12, K 13 (ours).
            let i = Some(st.as_bytes()).filter(|b| b.len() == 1).and_then(|b| pylon_index(b[0]));
            let i = i.with_context(|| format!("{}: pylon \"{st}\" is not A..K", u.name))?;
            let w = db.weapon(p["weapon"].as_str().unwrap_or("")).with_context(|| u.name.clone())?;
            hard[2 * i] = int(w, "number")?;
            hard[2 * i + 1] = p["count"].as_i64().unwrap_or(1);
        }
        let mut o = Map::new();
        for (k, v) in [
            (hex("unit", "id"), json!(text(u, "id")?)),
            (hex("unit", "category"), json!(category)),
            (hex("unit", "label"), json!(text(u, "label")?)),
            (hex("unit", "brain"), json!(u.v["brain"].as_str().unwrap_or(""))),
            (hex("unit", "present"), json!(n)),
            (hex("unit", "radius_m"), json!(number(u, "radius_m")?)),
            (hex("unit", "strength"), json!(number(u, "strength")?)),
            (hex("unit", "collider"), json!(i64::from(u.v["collider"].as_bool().unwrap_or(true)))),
            (hex("unit", "class"), json!(class)),
            (hex("unit", "type"), json!(int(u, "type")?)),
        ] {
            o.insert(k.into(), v);
        }
        for (k, v) in OBJECT_REST {
            o.insert((*k).into(), json!(v));
        }
        o.insert("0x14".into(), json!(0));
        o.insert("0x1e".into(), json!(n));
        o.insert("_class".into(), json!("CDMEObjectsItem"));
        o.insert("armament".into(), json!({"_class": "CArmament", "hardpoints": hard}));
        o.insert("loads".into(), json!({"_class": "CObArray", "items": []}));
        // Ours, unhexed (as "weather" in a mission): the aircraft definition the unit flies as. The Sufa and the Barak
        // share type 100, which `airframe::id_for` resolves by the F-16 switch alone; the sim's settings (item A1)
        // set that switch from this key.
        if let Some(a) = u.v["airframe"].as_str() {
            ensure!(iaf_flight::airframe::get(a).is_some(), "{}: no aircraft definition \"{a}\"", u.name);
            o.insert("airframe".into(), json!(a));
        }
        // Ours, unhexed: the unit's sensor reach, which combat.gd `sensor_nm` takes before the type code's table.
        if let Some(km) = u.v["radar_km"].as_f64() {
            o.insert("radar_km".into(), json!(km));
        }
        // Ours, unhexed: a hardened target's protection (m of reinforced concrete), which a blast's damage reads
        // (mission_runtime.gd area_damage, iaf_ai::damage::hard_share).
        if given(&u.v["hardness_m"]) {
            o.insert("hardness_m".into(), json!(number(u, "hardness_m")?));
        }
        objects.push(Value::Object(o));
    }
    let (mut brains, mut codes) = (vec![], BTreeSet::new());
    for b in &db.brains {
        brains.push(brain_rows(b, &mut codes)?);
    }
    let actions = codes
        .iter()
        .map(|&c| {
            let name = ACTIONS.iter().find(|a| a.1 == c).map_or("", |a| a.0);
            json!({"0x14": 0, "0x1e": c, "0x64": name, "0xbe": c, "_class": "CDMEActionItem"})
        })
        .collect();
    let bdb = json!({
        "_file": BDB,
        "actions": part("CDMEActionPart", "CDMEActionItem", "0x64", actions),
        "audio": part("CDMEAudioPart", "CDMEAudioItem", "0x12c", vec![]),
        "brains": part("CDMEBrainPart", "CDMEBrainItem", "0x1f4", brains),
        "objects": part("CDMEObjectsPart", "CDMEObjectsItem", "0x514", objects),
        "present": part("CDMEPresentPart", "CDMEPresentItem", "0x640", present),
        "weapons": part("CDMEWeaponsPart", "CDMEWeaponsItem", "0x708", weapons),
    });
    Ok((bdb, models, ibx(db)?))
}

/// `weapons.ibx`: one `[WEAPONnnn]` section per weapon, `type` = generation · 1000 + sub type, then its motion; the
/// first weapon of each sub type also as the sub type's default section (generation 0: `weapon_db.gd motion_for`).
fn ibx(db: &Db) -> Result<String> {
    let mut out =
        String::from("; Modern IAF's weapon motion, compiled by iaf-sim db from modern-iaf/data/db/weapons.\n");
    let mut sections: BTreeMap<i64, (&str, &Map<String, Value>)> = BTreeMap::new();
    let mut defaults = BTreeMap::new();
    for w in &db.weapons {
        let sub = KINDS.iter().find(|k| w.v["kind"] == k.0).map(|k| k.1).unwrap_or(0);
        let motion = w.v["motion"].as_object().with_context(|| format!("{}: \"motion\" must be an object", w.name))?;
        let name = text(w, "name")?;
        let code = int(w, "generation")? * 1000 + sub;
        ensure!(sections.insert(code, (name, motion)).is_none(), "{}: a second weapon of type {code}", w.name);
        defaults.entry(sub).or_insert((name, motion));
    }
    // A type with no generation-0 weapon of its own takes its first weapon's as its default.
    for (sub, d) in defaults {
        sections.entry(sub).or_insert(d);
    }
    for (i, (code, (name, motion))) in sections.iter().enumerate() {
        out += &format!("\n; {name}\n[WEAPON{i:03}]\n\ttype = {code:06}\n");
        for (k, v) in *motion {
            let v = v.as_f64().with_context(|| format!("{name}: motion.{k} must be a number"))?;
            out += &format!("\t{k} = {v:?}\n");
        }
    }
    Ok(out)
}

/// `iaf-sim db`: compiles `<data>/db` into `<assets>/converted/…` (BDB_FILE, OBJECTS_FILE's "sim.bdb" key, IBX_FILE).
pub fn db(data: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    check(cancel)?;
    let d = Db::read(data)?;
    let (bdb, models, ibx) = compile_db(&d)?;
    write(&assets.join(BDB_FILE), &serde_json::to_string(&bdb)?)?;
    // objects.json belongs to `iaf-convert objects` too: only the "sim.bdb" key is ours. A missing file starts
    // empty; any other read error stops (never rewrite a file that could not be read).
    let objects = assets.join(OBJECTS_FILE);
    let mut index: Map<String, Value> = match std::fs::read_to_string(&objects) {
        Ok(t) => serde_json::from_str(&t).with_context(|| objects.display().to_string())?,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Map::new(),
        Err(e) => return Err(e).with_context(|| objects.display().to_string()),
    };
    index.insert(BDB.into(), Value::Object(models));
    write(&objects, &serde_json::to_string_pretty(&index)?)?;
    write(&assets.join(IBX_FILE), &ibx)?;
    log!(pr, "db: {} units, {} weapons -> {}", d.units.len(), d.weapons.len(), assets.join(BDB_FILE).display());
    Ok(())
}

fn write(path: &Path, text: &str) -> Result<()> {
    std::fs::create_dir_all(path.parent().context("no folder")?)?;
    std::fs::write(path, text).with_context(|| path.display().to_string())
}

// --- missions -------------------------------------------------------------------------------------------------------

/// The empty mission every compiled one starts from: the seven parts (docs/formats/mis.md §2), each with only its
/// placeholder row, the header row of misc, and the bdb.
pub fn skeleton() -> Value {
    let slot = json!({"0x334": "", "0x33e": 0, "0x348": 0, "0x352": 0});
    let entity = json!({
        "0x14": 1, "0x1e": 1, "0x2bc": "Add data here", "0x2c6": -1, "0x2d0": 1, "0x2da": -1, "0x2e4": -1,
        "0x2ee": -1, "0x2f8": 0, "0x302": 0, "0x30c": 0, "0x316": "", "0x320": 0, "0x32a": 2, "0x35c": 0, "0xac": -1,
        "_class": "CDMEEntitiesItem", "armament": {"_class": "CArmament", "hardpoints": vec![0; 24]},
        "scripts0": {"_class": "CObArray", "items": []}, "scripts1": {"_class": "CObArray", "items": []},
        "slots": vec![slot; 7],
    });
    let misc = |real: bool| {
        json!({
            "0x14": i64::from(!real), "0x1e": if real { 1 } else { 2 }, "0x44c": if real { "" } else { "Add data here" },
            "0x456": "", "0x460": 0.0, "0x46a": 0, "0x474": 0, "0x47e": "", "0x488": "", "0x492": "", "0x49c": "",
            "0x4a6": "", "0x4b0": "", "0x4ba": -1, "0x4c4": -1, "0x4ce": -1, "0x4d8": "", "0x4e2": 0, "0x4ec": 0,
            "_class": "CDMEMiscItem",
        })
    };
    let cond = json!({"0x3b6": "", "0x3c0": "", "0x3ca": 0, "0x3d4": 0, "0x3de": -1});
    let one = |class: &str, row: Value| json!({"_class": class, "items": [row]});
    json!({
        "bdb": BDB, "version": 9,
        "misc": {"_class": "CDMEMiscPart", "items": [misc(true), misc(false)]},
        "timevars": one("CDMETimeVarsPart",
            json!({"0x14": 1, "0x1e": 1, "0x6a4": "Add data here", "0x6ae": 0.0, "_class": "CDMETimeVarsItem"})),
        "paths": one("CDMEPathsPart",
            json!({"0x14": 1, "0x1e": 1, "0x5dc": "Add data here", "0x5e6": "", "_class": "CDMEPathsItem", "points": []})),
        "entities": one("CDMEEntitiesPart", entity),
        "formations": one("CDMEFormationPart", json!({
            "0x14": 1, "0x1e": 1, "0x3e8": "Add data here", "0x3f2": 0, "0x3fc": 0, "0x406": 0,
            "_class": "CDMEFormationItem", "members": vec![json!({"0x410": "", "0x41a": -1, "0x424": -1}); 2], "names": [],
            "points": [],
        })),
        "debrief": one("CDMEDebriefPart",
            json!({"0x14": 1, "0x1e": 1, "0x258": "Add data here", "0x262": 1, "0x26c": "", "_class": "CDMEDebriefItem"})),
        "events": one("CDMEEventPart", json!({
            "0x14": 1, "0x1e": 1, "0x384": "Add data here", "0x38e": -1, "0x398": 1, "0x3a2": "", "0x3ac": -1,
            "_class": "CDMEEventItem", "conds": vec![cond; 3], "list": [],
        })),
    })
}

/// A point of a mission file in the sim's frame: UTM 36N (x east, y north) from its "lat" / "lon"
/// (modern-iaf/docs/terrain.md §2).
pub(crate) fn place(p: &Value, what: &str) -> Result<[f64; 2]> {
    let (lat, lon) = (p["lat"].as_f64(), p["lon"].as_f64());
    let (Some(lat), Some(lon)) = (lat, lon) else { bail!("{what}: \"lat\" and \"lon\" must be numbers") };
    Ok(sim_bases::utm36n(lon, lat))
}

/// The lineup point of `base`'s runway end `number` ("25R"): (x, y, grid heading), LINEUP_IN_M past the declared
/// runway's start (modern-iaf/docs/airbases.md §4).
fn runway_start(base: &Base, number: &str) -> Result<[f64; 3]> {
    let (ri, k) = base.end(number).with_context(|| format!("{}: no runway end {number}", base.name_en))?;
    let r = &base.runways[ri];
    let [x, y] = r.lineup(k);
    Ok([x, y, r.heading(k)])
}

/// A flight's route with points; without one set_flight gives the flight its one point 20 km ahead.
fn has_route(r: &Value) -> bool {
    r.as_array().is_some_and(|a| !a.is_empty())
}

/// The figures of a mission file, of each of its flights and of each placed unit that need a source (§1 of
/// data-formats.md): a whole route is one figure.
const MISSION_FIGURES: [&str; 9] = [
    "time",
    "wind_kt",
    "wind_from",
    "start.lat",
    "start.lon",
    "start.heading",
    "start.elevation_m",
    "route",
    "weather",
];
const FLIGHT_FIGURES: [&str; 5] = ["start.lat", "start.lon", "start.heading", "start.alt_m", "route"];
const PLACED_FIGURES: [&str; 6] = ["lat", "lon", "heading", "alt_m", "route", "speed_kmh"];
const AGGRESSOR_FIGURES: [&str; 3] = ["lat", "lon", "heading"];

/// A lesson's aggressor round (`aggressor`, modern-iaf/docs/data-formats.md §5; docs/ai.md §26) for the compiled
/// `sim.aggressor`: `unit` (an aircraft record), `setups` (iaf_ai::aggressor's names, flown once in order), the area's
/// centre `at` (UTM 36N) from `lat` / `lon`, the player's grid `heading` in the set-ups, and `arm` (the aggressor's
/// stores in place of its record's pylons: pylon index 0..8 → the weapon's name). None without one.
fn aggressor(f: &File, db: &Db) -> Result<Option<Value>> {
    let a = &f.v["aggressor"];
    if a.is_null() {
        return Ok(None);
    }
    let what = format!("{}: aggressor", f.name);
    let mut v = a.clone();
    v["footnotes"] = f.v["footnotes"].clone();
    check_sources(&File { name: what.clone(), v }, &AGGRESSOR_FIGURES)?;
    let unit = a["unit"].as_str().unwrap_or("");
    let u = db.unit(unit).with_context(|| what.clone())?;
    ensure!(u.v["class"] == "fighter", "{what}: \"unit\" {unit} is no fighter");
    let setups = a["setups"].as_array().filter(|l| !l.is_empty());
    let setups = setups.with_context(|| format!("{what}: needs \"setups\""))?;
    for s in setups {
        let ok = s.as_str().and_then(iaf_ai::aggressor::SetUp::from_name).is_some();
        ensure!(ok, "{what}: set-up {s} is not offensive, defensive, high_aspect or bvr");
    }
    let [x, y] = place(a, &what)?;
    let heading = sim_bases::grid_heading(
        a["lon"].as_f64().unwrap_or(0.0),
        a["lat"].as_f64().unwrap_or(0.0),
        a["heading"].as_f64().with_context(|| format!("{what}: needs \"heading\""))?,
    );
    let mut arm = Map::new();
    for (k, w) in a["arm"].as_object().into_iter().flatten() {
        ensure!(k.parse::<u8>().is_ok_and(|i| i <= 8), "{what}: arm: {k} is no pylon index 0..8");
        let w = db.weapon(w.as_str().unwrap_or("")).with_context(|| what.clone())?;
        arm.insert(k.clone(), w.v["name"].clone());
    }
    Ok(Some(json!({"unit": unit, "setups": setups, "at": [x.round(), y.round()], "heading": heading.round(),
        "arm": arm})))
}

/// The texts of a mission file: `{"en": …, "he": …}`, both required.
fn texts(f: &File, k: &str) -> Result<Value> {
    for lang in ["en", "he"] {
        ensure!(f.v[k][lang].is_string(), "{}: \"{k}\" needs \"{lang}\"", f.name);
    }
    Ok(f.v[k].clone())
}

/// The mission's briefing (`briefing`): `purpose`, the short summary (`{"en", "he"}`; a training mission's "what you
/// will learn"), and `how`, the explanation of what to do and how, its paragraphs in order (`[{"en", "he", "at",
/// "switches"}]`; `at`, optional, the place the paragraph is done at, the map's pins: `training::STEP_PLACES`;
/// `switches`, optional, start-up step ids whose switch pictures follow the paragraph).
///
/// A course lesson's mission (`lesson`, training.md §16.2) has no briefing of its own: the lesson file's sections for
/// the mission's jet, with `purpose` the Target's paragraph and `how` the Execution's (the page's mission card until
/// the sections' page is built).
fn briefing(f: &File) -> Result<Value> {
    if let Some(key) = f.v["lesson"].as_str() {
        ensure!(f.v["briefing"].is_null(), "{}: a lesson's mission takes its briefing from the lesson file", f.name);
        let jet = f.v["start"]["unit"].as_str().unwrap_or("");
        let c = crate::course::course();
        let id = f.v["id"].as_str().unwrap_or("");
        ensure!(
            c.lesson_of(jet, id).as_deref() == Some(key),
            "{}: lesson {key} does not name this mission for {jet} (data/training/lessons)",
            f.name
        );
        let sections = match (c.find(key), c.jets.get(jet)) {
            (Some((p, l)), Some(j)) => crate::course::for_jet(&c.phases[p].lessons[l].content["briefing"], jet, j),
            _ => serde_json::Value::Null,
        };
        let purpose = sections["target"][0].clone();
        ensure!(purpose["en"].is_string(), "{}: lesson {key} has no briefing for {jet}", f.name);
        return Ok(json!({"lesson": key, "sections": sections, "purpose": purpose, "how": sections["execution"]}));
    }
    let b = &f.v["briefing"];
    for lang in ["en", "he"] {
        ensure!(b["purpose"][lang].is_string(), "{}: \"briefing.purpose\" needs \"{lang}\"", f.name);
    }
    let how = b["how"].as_array().filter(|h| !h.is_empty());
    let how = how.with_context(|| format!("{}: \"briefing.how\" needs its paragraphs", f.name))?;
    for (i, p) in how.iter().enumerate() {
        for lang in ["en", "he"] {
            ensure!(p[lang].is_string(), "{}: briefing.how[{i}] needs \"{lang}\"", f.name);
        }
        if let Some(at) = p.get("at") {
            ensure!(
                at.as_str().is_some_and(|a| training::STEP_PLACES.contains(&a)),
                "{}: briefing.how[{i}]: \"at\" {at} is not one of {:?}",
                f.name,
                training::STEP_PLACES
            );
        }
        for s in p["switches"].as_array().into_iter().flatten() {
            ensure!(
                s.as_str().is_some_and(|s| training::STEPS.contains(&s)),
                "{}: briefing.how[{i}]: switch {s} is not a start-up step",
                f.name
            );
        }
    }
    Ok(b.clone())
}

/// The site kinds `air_defence.gd` spawns (`iaf_ai::site::Kind::from_name`).
const SITE_KINDS: [&str; 5] = ["s300", "tor", "zsu", "strela", "igla"];
/// The figures of a range file that need a source (data-formats.md §5.2).
const RANGE_FIGURES: [&str; 11] = [
    "area",
    "circle.lat",
    "circle.lon",
    "circle.rings_m",
    "strafe.lat",
    "strafe.lon",
    "strafe.heading",
    "strafe.spacing_m",
    "sites",
    "control.callsign",
    "control.uhf_mhz",
];

/// One compiled range (`data/ranges/<id>.json`, modern-iaf/docs/data-formats.md §5.2) in the sim's frame (UTM 36N,
/// grid headings): `id`, `name`, `area` [[x, y]], `circle` {`at`, `rings_m`}, `targets` [{`unit`, `name`, `at`,
/// `heading`}: the bull at the circle's centre, then the strafe row across the run-in], `sites` [{`kind`, `name`,
/// `at`, `heading`}], `control` {`callsign`, `uhf_mhz`}.
pub fn compile_range(f: &File, db: &Db) -> Result<Value> {
    check_sources(f, &RANGE_FIGURES)?;
    let id = text(f, "id")?;
    texts(f, "name")?;
    for lang in ["en", "he"] {
        ensure!(f.v["control"]["callsign"][lang].is_string(), "{}: control.callsign needs \"{lang}\"", f.name);
    }
    let area = f.v["area"].as_array().filter(|a| a.len() >= 3);
    let area = area.with_context(|| format!("{}: \"area\" needs at least three [lat, lon]", f.name))?;
    let area: Vec<Value> = area
        .iter()
        .map(|p| match (p[0].as_f64(), p[1].as_f64()) {
            (Some(lat), Some(lon)) => Ok(json!(sim_bases::utm36n(lon, lat).map(f64::round))),
            _ => bail!("{}: an area point must be [lat, lon]", f.name),
        })
        .collect::<Result<_>>()?;
    let heading = |p: &Value| {
        sim_bases::grid_heading(
            p["lon"].as_f64().unwrap_or(0.0),
            p["lat"].as_f64().unwrap_or(0.0),
            p["heading"].as_f64().unwrap_or(0.0),
        )
    };
    let unit = |p: &Value| -> Result<String> {
        let u = p["unit"].as_str().unwrap_or("");
        db.unit(u).with_context(|| f.name.clone())?;
        Ok(u.to_string())
    };
    let c = &f.v["circle"];
    let at = place(c, &format!("{} circle", f.name))?;
    let mut targets = vec![json!({"unit": unit(c)?, "name": c["name"].as_str().unwrap_or("Bull"),
        "at": at.map(f64::round), "heading": 0.0})];
    // The strafe row: `count` hulks `spacing_m` apart, centred on its point, square to the run-in's heading.
    let s = &f.v["strafe"];
    let [sx, sy] = place(s, &format!("{} strafe", f.name))?;
    let (h, n, gap) = (heading(s), s["count"].as_u64().unwrap_or(1), s["spacing_m"].as_f64().unwrap_or(30.0));
    let across = (h + 90.0).to_radians();
    for k in 0..n {
        let off = (k as f64 - (n - 1) as f64 / 2.0) * gap;
        targets.push(json!({"unit": unit(s)?, "name": format!("{} {}", s["name"].as_str().unwrap_or("Strafe"), k + 1),
            "at": [(sx + off * across.sin()).round(), (sy + off * across.cos()).round()], "heading": h.round()}));
    }
    let mut sites = vec![];
    for (k, p) in f.v["sites"].as_array().into_iter().flatten().enumerate() {
        let kind = p["kind"].as_str().unwrap_or("");
        ensure!(SITE_KINDS.contains(&kind), "{}: sites[{k}]: kind \"{kind}\" is not one of {SITE_KINDS:?}", f.name);
        sites.push(json!({"kind": kind, "name": p["name"].as_str().map_or(format!("Site {}", k + 1), String::from),
            "at": place(p, &f.name)?.map(f64::round), "heading": heading(p).round()}));
    }
    Ok(json!({"id": id, "name": f.v["name"], "area": area,
        "circle": {"at": at.map(f64::round), "rings_m": c["rings_m"]}, "targets": targets, "sites": sites,
        "control": f.v["control"]}))
}

/// A mission's compiled range with the sites its `range_threats` picks (data-formats.md §5): `true` every site, a list
/// of site names those sites only, absent or `false` none (the sites stay in the range, none spawns). Refuses a name
/// the range does not have.
pub fn range_threats(range: &Value, pick: &Value) -> Result<(Value, bool)> {
    let mut r = range.clone();
    let Some(names) = pick.as_array() else {
        return match pick {
            Value::Null | Value::Bool(_) => Ok((r, pick == &json!(true))),
            _ => bail!("\"range_threats\" must be true, false or a list of the range's site names"),
        };
    };
    let sites = r["sites"].as_array().cloned().unwrap_or_default();
    let mut kept = vec![];
    for n in names {
        let s = sites.iter().find(|s| s["name"] == *n);
        kept.push(s.with_context(|| format!("\"range_threats\": {n} is no site of range {}", range["id"]))?.clone());
    }
    r["sites"] = json!(kept);
    Ok((r, !kept.is_empty()))
}

/// One compiled mission file from a readable one.
/// `bases`: the airbases (sim_bases::load); `ground`: the theatre's height at a point, None without it (the
/// start's `elevation_m` then stands).
/// A mission's lesson failures (`failures`, modern-iaf/docs/training.md §15): each `{"id", "on", "value"}` names a
/// failure the player's jet has (`Failure::allowed`, the rule the flight takes too) and a known `on`.
fn mission_failures(f: &File, unit: &File) -> Result<()> {
    use iaf_flight::sixdof::failures::{Failure, When};
    use iaf_flight::sixdof::jets;
    // The unit's label names its jet ("F-16D": the Barak, the 6-DoF's "F-16").
    let label = unit.v["label"].as_str().unwrap_or("");
    let jet = jets::by_type(label).or_else(|| jets::by_type(label.strip_suffix('D').unwrap_or(label)));
    for (k, x) in f.v["failures"].as_array().into_iter().flatten().enumerate() {
        let id = x["id"].as_str().unwrap_or("");
        let fail = Failure::from_id(id).with_context(|| format!("{}: failures[{k}]: no failure \"{id}\"", f.name))?;
        let on = x["on"].as_str().unwrap_or("time");
        ensure!(
            When::parse(on, x["value"].as_f64().unwrap_or(0.0)).is_some(),
            "{}: failures[{k}]: \"on\" is \"time\", \"takeoff_roll\", \"takeoff_roll_s\", \"engine_start\" or \"airborne\", not \"{on}\"",
            f.name
        );
        let systems = jet.map_or(iaf_flight::sixdof::jets::Systems::F16, |j| j.systems);
        let burn = jet.is_some_and(|j| j.burn_through());
        if let Err(e) = fail.allowed(systems, burn) {
            anyhow::bail!("{}: failures[{k}]: {id} on the {label}: {e}", f.name);
        }
    }
    Ok(())
}

pub fn compile_mission(
    f: &File,
    db: &Db,
    bases: &[Base],
    ground: &mut dyn FnMut(f64, f64) -> Option<f64>,
) -> Result<Value> {
    check_sources(f, &MISSION_FIGURES)?;
    // The training rules (modern-iaf/docs/training.md): they parse, and each figure has its source.
    training::rules(&f.v).with_context(|| f.name.clone())?;
    check_sources(f, &training::FIGURES)?;
    // Each flight and placed unit names its own sources (the mission's footnotes serve them).
    for (list, figures) in [
        ("flights", &FLIGHT_FIGURES[..]),
        ("drones", &FLIGHT_FIGURES),
        ("targets", &PLACED_FIGURES),
        ("sam_sites", &PLACED_FIGURES),
    ] {
        for (k, part) in f.v[list].as_array().into_iter().flatten().enumerate() {
            let mut v = part.clone();
            v["footnotes"] = f.v["footnotes"].clone();
            check_sources(&File { name: format!("{} {list}[{k}]", f.name), v }, figures)?;
        }
    }
    let id = text(f, "id")?;
    mission_edit::valid_name(id).map_err(|e| anyhow::anyhow!("{}: id: {e}", f.name))?;
    let mut m = mission_edit::blank(skeleton());
    let misc = &mut m["misc"]["items"][0];
    let time = text(f, "time")?;
    let (hh, mm) = time.split_once(':').with_context(|| format!("{}: time \"{time}\" is not HH:MM", f.name))?;
    misc[hex("mission", "title")] = f.v["title"]["en"].clone();
    misc[hex("mission", "time")] = json!(hh.parse::<f64>()? * 3600.0 + mm.parse::<f64>()? * 60.0);
    // The tower's winds (settings.gd pick_wind, FUN_00551320): any other speed would be a random one of these.
    let wind_kt = f.v["wind_kt"].as_i64().unwrap_or(0);
    ensure!([0, 10, 15, 20].contains(&wind_kt), "{}: wind_kt {wind_kt}: the tower says 0, 10, 15 or 20 kt", f.name);
    misc[hex("mission", "wind_kt")] = json!(wind_kt);
    misc[hex("mission", "wind_from")] = json!(f.v["wind_from"].as_i64().unwrap_or(0));
    misc[hex("mission", "win")] = texts(f, "win")?["en"].clone();
    misc[hex("mission", "lose")] = texts(f, "lose")?["en"].clone();
    misc[hex("mission", "category")] = json!(f.v["category"].as_str().unwrap_or(""));
    // Ours, unhexed (as the mission editor's): the mission's own weather, its rain and cloud deck
    // (docs/rendering.md §10; Settings.mission_weather).
    if let Some(w) = f.v["weather"].as_str() {
        ensure!(["clear", "light", "heavy"].contains(&w), "{}: weather {w:?}: clear, light or heavy", f.name);
        misc["weather"] = json!(w);
    }
    // The player's flight (Kidon 1): the start, its unit and its route.
    let start = &f.v["start"];
    let unit = db.unit(start["unit"].as_str().unwrap_or("")).with_context(|| f.name.clone())?;
    mission_failures(f, unit)?;
    let base_name = start["base"].as_str().with_context(|| format!("{}: start needs \"base\"", f.name))?;
    let base =
        sim_bases::by_name(bases, base_name).with_context(|| format!("{}: no airbase \"{base_name}\"", f.name))?;
    // The wingmen at a parking start stand on the unit's next spots, Kidon 1-2..1-4 in the base file's order.
    let mut wings = vec![];
    let [x, y, h] = match start["at"].as_str() {
        Some("runway") => {
            let [x, y, h] =
                runway_start(base, start["runway"].as_str().unwrap_or("")).with_context(|| f.name.clone())?;
            // A three- or four-ship lines up in pairs behind the lead, as Scramble's runway start.
            let n = start["count"].as_u64().unwrap_or(1) as usize;
            if n > 2 {
                let at = iaf_ai::free_combat::runway_start(iaf_flight::Vec3::new(x, y, 0.0), h, n);
                wings = at[1..].iter().map(|w| json!([w[0].round(), w[1].round(), w[2].round()])).collect();
            }
            [x, y, h]
        }
        // A parking start without its own place takes the base's spot for its unit (data/airbases, §10).
        Some("parking") if start["lat"].is_null() => {
            let unit = start["unit"].as_str().unwrap_or("");
            let mut spots = base.parking.iter().filter(|p| p.unit == unit);
            let p = spots.next();
            let p = p.with_context(|| format!("{}: {} has no parking spot for {unit}", f.name, base.name_en))?;
            wings = spots.map(|w| json!([w.at[0].round(), w.at[1].round(), w.heading.round()])).collect();
            [p.at[0], p.at[1], p.heading]
        }
        Some("parking") => {
            let [x, y] = place(start, &f.name)?;
            let hdg = start["heading"].as_f64().with_context(|| format!("{}: parking needs \"heading\"", f.name))?;
            [
                x,
                y,
                sim_bases::grid_heading(
                    start["lon"].as_f64().unwrap_or(0.0),
                    start["lat"].as_f64().unwrap_or(0.0),
                    hdg,
                ),
            ]
        }
        _ => bail!("{}: start \"at\" must be \"parking\" or \"runway\"", f.name),
    };
    // The start's altitude: the theatre's ground there (as the game's height_at), else the field elevation given.
    let given = start["elevation_m"].as_f64().with_context(|| format!("{}: start needs \"elevation_m\"", f.name))?;
    let elev = ground(x, y).map_or(given, |g| (g * 10.0).round() / 10.0);
    // A waypoint's fourth value is its planned arrival time in sim seconds (docs/ai.md §7.2): its own "t_s", else the
    // time from the flight's start along the legs (3-D) at each point's "speed_kmh".
    let route = |r: &Value, from: [f64; 3]| -> Result<Vec<Value>> {
        let (mut out, mut at, mut t) = (vec![], from, 0.0);
        for p in r.as_array().into_iter().flatten() {
            let [px, py] = place(p, &f.name)?;
            let alt = p["alt_m"].as_f64().unwrap_or(1000.0);
            let leg = ((px - at[0]).powi(2) + (py - at[1]).powi(2) + (alt - at[2]).powi(2)).sqrt();
            t = match p["t_s"].as_f64() {
                Some(ts) => ts,
                None => {
                    let v = p["speed_kmh"].as_f64().filter(|v| *v > 0.0);
                    t + leg
                        / (v.with_context(|| format!("{}: a waypoint needs \"speed_kmh\" or \"t_s\"", f.name))? / 3.6)
                }
            };
            // The fifth value is the waypoint's action: 5 the target (`"target": true`; the GPS bombs' PRE target,
            // gps.rs default_target, avionics-plan.md G4), else 0.
            // 7 the landing (`"land": true`: an AI lead goes home from it, autopilot.rs go_home).
            let action = if p["target"].as_bool() == Some(true) {
                5
            } else if p["land"].as_bool() == Some(true) {
                7
            } else {
                0
            };
            out.push(json!([px.round(), py.round(), alt, t.round(), action]));
            at = [px, py, alt];
        }
        Ok(out)
    };
    // Kidon 1 flies one to four jets: a pair anywhere, a three- or four-ship from the unit's parking spots (ai-plan.md F1)
    // or lined up on a runway.
    let count = start["count"].as_i64().unwrap_or(1);
    ensure!((1..=4).contains(&count), "{}: start.count {count}: Kidon 1 flies 1 to 4 jets", f.name);
    ensure!(
        count <= 2 || count as usize <= 1 + wings.len(),
        "{}: start.count {count} needs a \"runway\" start or a \"parking\" start with {count} of {}'s spots for its unit (Kidon 1-2..1-4 on the next)",
        f.name,
        base.name_en
    );
    let seat = start["seat"].as_i64().unwrap_or(1);
    ensure!((1..=count).contains(&seat), "{}: start.seat {seat}: the player's number in a flight of {count}", f.name);
    ensure!(
        start["pairs"].is_null() || (start["pairs"].is_boolean() && count >= 2),
        "{}: start.pairs is true or false, in a flight of two or more",
        f.name
    );
    let mut spec = json!({"type": int(unit, "number")?, "count": count,
        "slot_x": x.round(), "slot_y": y.round(), "alt": elev, "heading": h.round(), "wings": wings});
    if has_route(&f.v["route"]) {
        spec["points"] = json!(route(&f.v["route"], [x, y, elev])?);
    }
    m = mission_edit::set_flight(m, 1, &spec);
    // Only the player's jet (Kidon 1-1, Player1) must survive; a wingman keeps the neutral role.
    let player = m["formations"]["items"][0]["members"][0]["0x41a"].as_i64().unwrap_or(-1);
    m = mission_edit::set_role(m, &[player], mission_edit::MUST_SURVIVE);
    // The other blue flights (Kidon 2..4; set_flight's formations Bravo..Delta).
    let flights = f.v["flights"].as_array().map_or(&[][..], Vec::as_slice);
    ensure!(flights.len() <= 3, "{}: {} flights besides Kidon 1; set_flight takes 3 more", f.name, flights.len());
    for (k, fl) in flights.iter().enumerate() {
        let u = db.unit(fl["unit"].as_str().unwrap_or("")).with_context(|| f.name.clone())?;
        let at = &fl["start"];
        let [fx, fy] = place(at, &f.name)?;
        let fh = sim_bases::grid_heading(
            at["lon"].as_f64().unwrap_or(0.0),
            at["lat"].as_f64().unwrap_or(0.0),
            at["heading"].as_f64().unwrap_or(0.0),
        );
        let mut spec = json!({"type": int(u, "number")?, "count": fl["count"].as_i64().unwrap_or(2),
            "slot_x": fx.round(), "slot_y": fy.round(), "alt": at["alt_m"].as_f64().unwrap_or(elev), "heading": fh.round()});
        if has_route(&fl["route"]) {
            spec["points"] = json!(route(&fl["route"], [fx, fy, at["alt_m"].as_f64().unwrap_or(elev)])?);
        }
        m = mission_edit::set_flight(m, k as i64 + 2, &spec);
    }
    // The range's drones (ours, modern-iaf/docs/data-formats.md §5): red flights airborne at their start, each flying
    // its route `laps` times under its brain (data/db/brains); no brain of ours shoots.
    for (k, d) in f.v["drones"].as_array().into_iter().flatten().enumerate() {
        let what = format!("{}: drones[{k}]", f.name);
        let u = db.unit(d["unit"].as_str().unwrap_or("")).with_context(|| what.clone())?;
        let brain = int(db.brain(d["brain"].as_str().unwrap_or("")).with_context(|| what.clone())?, "number")?;
        let at = &d["start"];
        let [dx, dy] = place(at, &what)?;
        let alt = at["alt_m"].as_f64().with_context(|| format!("{what}: start needs \"alt_m\""))?;
        let dh = sim_bases::grid_heading(
            at["lon"].as_f64().unwrap_or(0.0),
            at["lat"].as_f64().unwrap_or(0.0),
            at["heading"].as_f64().unwrap_or(0.0),
        );
        let one = d["route"].as_array().filter(|r| !r.is_empty());
        let one = one.with_context(|| format!("{what}: a drone needs its \"route\""))?;
        let laps = d["laps"].as_u64().unwrap_or(1).max(1) as usize;
        let all: Vec<Value> = one.iter().cycle().take(one.len() * laps).cloned().collect();
        let spec = json!({"type": int(u, "number")?, "count": d["count"].as_i64().unwrap_or(1),
            "name": d["name"].as_str().map_or(format!("Drone {}", k + 1), String::from),
            "start": [dx.round(), dy.round(), alt, dh.round()], "brains": [brain, brain],
            "points": route(&Value::Array(all), [dx, dy, alt])?});
        let before: HashSet<i64> = mission_edit::spawned(&m).filter_map(|e| e["0x1e"].as_i64()).collect();
        m = mission_edit::set_red_flight(m, &spec);
        // Neutral (role 2): the range's scorer counts its kills; the runtime's role rules judge nothing of it.
        let new: Vec<i64> =
            mission_edit::spawned(&m).filter_map(|e| e["0x1e"].as_i64()).filter(|i| !before.contains(i)).collect();
        m = mission_edit::set_role(m, &new, 2);
        // `known`: an enemy the player's side knows, so the AWACS calls it hostile (docs/ai.md §24.1) and vectors to it.
        if d["known"] == true {
            m = crate::mission_intel::set_known(m, &new, true);
        }
    }
    // Targets (role 1) and SAM sites (red, neutral role), each optionally on a ground route.
    let template = skeleton()["entities"]["items"][0].clone();
    // A training mission's scorer judges its targets (training.rs): neutral to the runtime's role rules, whose pass
    // box is the 1998 game's.
    let target_role = if f.v["training"].is_null() { mission_edit::TARGET } else { 2 };
    for (list, default_side, role) in [("targets", "red", target_role), ("sam_sites", "red", 2)] {
        for (k, t) in f.v[list].as_array().into_iter().flatten().enumerate() {
            let u = db.unit(t["unit"].as_str().unwrap_or("")).with_context(|| f.name.clone())?;
            let [tx, ty] = place(t, &f.name)?;
            let mut fields = Map::new();
            for (key, v) in [
                (hex("entity", "name"), json!(t["name"].as_str().map_or(format!("{list} {}", k + 1), String::from))),
                (hex("entity", "unit"), json!(int(u, "number")?)),
                (hex("entity", "side"), json!(side(t["side"].as_str().unwrap_or(default_side))?)),
                (hex("entity", "x"), json!(tx.round())),
                (hex("entity", "y"), json!(ty.round())),
                (hex("entity", "alt_m"), json!(t["alt_m"].as_f64().unwrap_or(0.0))),
                (
                    hex("entity", "heading"),
                    json!(
                        sim_bases::grid_heading(
                            t["lon"].as_f64().unwrap_or(0.0),
                            t["lat"].as_f64().unwrap_or(0.0),
                            t["heading"].as_f64().unwrap_or(0.0)
                        )
                        .round()
                    ),
                ),
                ("0x14", json!(0)),
            ] {
                fields.insert(key.into(), v);
            }
            let (mm, eid) = mission_edit::add_entity(m, &template, &fields);
            m = mission_edit::set_role(mm, &[eid], role);
            if let Some(r) = t["route"].as_array().filter(|r| !r.is_empty()) {
                ensure!(r.len() >= 2, "{}: {list}[{k}]: a ground route needs at least two points", f.name);
                let pts: Vec<[f64; 3]> =
                    r.iter().map(|p| place(p, &f.name).map(|[a, b]| [a, b, 0.0])).collect::<Result<_>>()?;
                m = mission_edit::set_route(m, &[eid], &pts, t["speed_kmh"].as_f64().unwrap_or(30.0), true);
            }
        }
    }
    // Ours, only in the compiled JSON (as "weather" is): the texts in both languages for the sim's own screens.
    m["name"] = json!(id);
    // Placed at the real bases already: World scale Real's base move leaves the file as it is
    // (mission_runtime.gd move_with_bases).
    m["frame"] = json!("real");
    m["sim"] = json!({"title": texts(f, "title")?, "briefing": briefing(f)?, "win": f.v["win"],
        "lose": f.v["lose"], "menu_id": int(f, "menu_id")?, "runway": f.v["runway"], "training": f.v["training"],
        "base": base_name});
    // The briefing's flights (flights.rs): callsign, jet, task, route, the record's stores.
    let flights = flights::flights(&f.v, |u| db.unit(u).ok().map(|r| r.v.clone())).with_context(|| f.name.clone())?;
    m["sim"]["flights"] = flights.iter().map(flights::Flight::to_json).collect();
    if let Some(note) = f.v["note"].as_str() {
        m["sim"]["note"] = json!(note);
    }
    if let Some(a) = aggressor(f, db)? {
        m["sim"]["aggressor"] = a;
    }
    // A raid's flow (crate::raid, docs/ai.md §28): its waves, border, zones and batteries in world metres.
    if !f.v["raid"].is_null() {
        m["sim"]["raid"] = crate::raid::compile(&f.v["raid"], &f.name)?;
    }
    Ok(m)
}

/// `iaf-sim missions`: compiles `<data>/missions` into `<assets>/MISSIONS_DIR` (`<id>.json` + `missionlist.json`:
/// menu id → [id]).
pub fn missions(data: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let db = Db::read(data)?;
    let bases = sim_bases::load(&data.join("airbases"))?;
    let mut ground = Heights::open(&assets.join("converted/terrain/israel"));
    if ground.is_none() {
        pr.warn("missions: no theatre (iaf-sim terrain): the starts take the files' elevation_m");
    }
    let mut height = |x: f64, y: f64| ground.as_mut().and_then(|g| g.ground_height(x, y));
    let out = assets.join(MISSIONS_DIR);
    let mut list = Map::new();
    // The ranges (data/ranges): ranges.json beside the missions, and in each mission that names one (`range`).
    let mut ranges = Map::new();
    for f in read_dir(&data.join("ranges"))? {
        let r = compile_range(&f, &db)?;
        ensure!(ranges.insert(text(&f, "id")?.to_string(), r).is_none(), "{}: range id {} is taken", f.name, f.v["id"]);
    }
    write(&out.join("ranges.json"), &serde_json::to_string(&ranges)?)?;
    let files = read_dir(&data.join("missions"))?;
    let mut ids = HashSet::new();
    for f in &files {
        check(cancel)?;
        ensure!(ids.insert(text(f, "id")?.to_lowercase()), "{}: mission id {} is taken", f.name, f.v["id"]);
        ensure!(text(f, "id")?.to_lowercase() != "ranges", "{}: mission id \"ranges\" is ranges.json's", f.name);
        let mut m = compile_mission(f, &db, &bases, &mut height)?;
        if let Some(r) = f.v["range"].as_str() {
            let r = ranges.get(r).with_context(|| format!("{}: no range \"{r}\" in data/ranges", f.name))?;
            let (r, threats) = range_threats(r, &f.v["range_threats"]).with_context(|| f.name.clone())?;
            m["sim"]["range"] = r;
            m["sim"]["range_threats"] = json!(threats);
        }
        if let Some(note) = m["sim"]["note"].as_str() {
            pr.warn(&format!("missions: {}: {note}", m["name"].as_str().unwrap_or("")));
        }
        let key = int(f, "menu_id")?.to_string();
        ensure!(!list.contains_key(&key), "{}: menu_id {key} is taken", f.name);
        list.insert(key, json!([m["name"]]));
        write(&out.join(format!("{}.json", text(f, "id")?)), &serde_json::to_string(&m)?)?;
    }
    write(&out.join("missionlist.json"), &serde_json::to_string(&list)?)?;
    log!(pr, "missions: {} -> {}", files.len(), out.display());
    Ok(())
}

// --- own: sounds and keys -------------------------------------------------------------------------------------------

/// The sound format the sim ships (`sound_table.gd` opens it with `AudioStreamOggVorbis.load_from_file`): Ogg Vorbis,
/// mono, 22050 Hz.
pub const SOUND_RATE: u32 = 22050;

/// The length in seconds of an Ogg Vorbis mono clip at SOUND_RATE, or why it is not one: the first page's packet is
/// the Vorbis identification header (type 1, "vorbis", version, channels, rate), the last page's granule position
/// the sample count.
pub fn ogg_seconds(bytes: &[u8]) -> Result<f64> {
    ensure!(bytes.len() >= 58 && &bytes[..4] == b"OggS", "not an Ogg file");
    let id = &bytes[28 + usize::from(bytes[26]) - 1..];
    ensure!(id.len() >= 16 && &id[..7] == b"\x01vorbis", "not Ogg Vorbis");
    let rate = u32::from_le_bytes(id[12..16].try_into()?);
    ensure!(id[11] == 1, "{} channels, not mono", id[11]);
    ensure!(rate == SOUND_RATE, "{rate} Hz, not {SOUND_RATE}");
    let last = bytes.windows(4).rposition(|w| w == b"OggS").context("no page")?;
    let granule = u64::from_le_bytes(bytes.get(last + 6..last + 14).context("a short last page")?.try_into()?);
    ensure!(granule > 0, "no samples");
    Ok(granule as f64 / f64::from(rate))
}

/// The readable sound table (`sounds/soundprop.json`) as SoundProp.trx's tab-separated rows (docs/sound.md §1:
/// code, sub 1, sub 2, category, resident, cyclic, 3d, channel, # random files, inside / outside volume, 3d min / max
/// distance, file). `own` checks the clips.
pub fn compile_soundprop(table: &Value) -> Result<String> {
    let mut out = String::from("; Modern IAF's sound table, compiled by iaf-sim own from modern-iaf/data/sounds.\n");
    let (mut keys, rows) = (HashSet::new(), table["rows"].as_array().context("soundprop: no \"rows\"")?);
    for r in rows {
        let s = |k: &str| r[k].as_str().with_context(|| format!("soundprop {r}: \"{k}\" must be a string"));
        let n = |k: &str| r[k].as_f64().with_context(|| format!("soundprop {r}: \"{k}\" must be a number"));
        let yn = |k: &str| r[k].as_bool().map(|b| if b { "Y" } else { "N" }).context(format!("soundprop {r}: \"{k}\""));
        let (code, sub) = (s("code")?, r["sub"].as_str().unwrap_or("None"));
        ensure!(keys.insert(format!("{code}/{sub}")), "soundprop: {code} / {sub} twice");
        let category = match s("category")? {
            "engine" => "E",
            "effect" => "F",
            "speech" => "V",
            c => bail!("soundprop {code}: category \"{c}\" is not engine / effect / speech"),
        };
        let play = match s("play")? {
            "loop" => "C",
            "once" => "O",
            "periodic" => "T",
            p => bail!("soundprop {code}: play \"{p}\" is not loop / once / periodic"),
        };
        let file = s("file")?;
        let cols = [
            code.to_string(),
            sub.to_string(),
            "None".into(),
            category.into(),
            yn("resident")?.into(),
            play.into(),
            yn("3d")?.into(),
            (n("channel")? as i64).to_string(),
            "0".into(),
            n("volume_in")?.to_string(),
            n("volume_out")?.to_string(),
            format!("{:.1}", n("min_m")?),
            format!("{:.1}", n("max_m")?),
            file.into(),
        ];
        out += &(cols.join("\t") + "\n");
    }
    Ok(out)
}

/// DirectInput scancodes by our key names (the PC set-1 scancodes DirectInput uses; the names are ours): exactly the
/// keys `key_table.gd`'s `DIK_TO_KEY` can press (a test keeps the two in step).
const KEY_CODES: &[(&str, u32)] = &[
    ("Esc", 0x01),
    ("1", 0x02),
    ("2", 0x03),
    ("3", 0x04),
    ("4", 0x05),
    ("5", 0x06),
    ("6", 0x07),
    ("7", 0x08),
    ("8", 0x09),
    ("9", 0x0a),
    ("0", 0x0b),
    ("-", 0x0c),
    ("=", 0x0d),
    ("Backspace", 0x0e),
    ("Tab", 0x0f),
    ("Q", 0x10),
    ("W", 0x11),
    ("E", 0x12),
    ("R", 0x13),
    ("T", 0x14),
    ("Y", 0x15),
    ("U", 0x16),
    ("I", 0x17),
    ("O", 0x18),
    ("P", 0x19),
    ("[", 0x1a),
    ("]", 0x1b),
    ("Return", 0x1c),
    ("A", 0x1e),
    ("S", 0x1f),
    ("D", 0x20),
    ("F", 0x21),
    ("G", 0x22),
    ("H", 0x23),
    ("J", 0x24),
    ("K", 0x25),
    ("L", 0x26),
    (";", 0x27),
    ("'", 0x28),
    ("~", 0x29),
    ("\\", 0x2b),
    ("Z", 0x2c),
    ("X", 0x2d),
    ("C", 0x2e),
    ("V", 0x2f),
    ("B", 0x30),
    ("N", 0x31),
    ("M", 0x32),
    (",", 0x33),
    (".", 0x34),
    ("/", 0x35),
    ("Numpad *", 0x37),
    ("Space", 0x39),
    ("Caps Lock", 0x3a),
    ("F1", 0x3b),
    ("F2", 0x3c),
    ("F3", 0x3d),
    ("F4", 0x3e),
    ("F5", 0x3f),
    ("F6", 0x40),
    ("F7", 0x41),
    ("F8", 0x42),
    ("F9", 0x43),
    ("F10", 0x44),
    ("Num Lock", 0x45),
    ("Scroll Lock", 0x46),
    ("Numpad 7", 0x47),
    ("Numpad 8", 0x48),
    ("Numpad 9", 0x49),
    ("Numpad -", 0x4a),
    ("Numpad 4", 0x4b),
    ("Numpad 5", 0x4c),
    ("Numpad 6", 0x4d),
    ("Numpad +", 0x4e),
    ("Numpad 1", 0x4f),
    ("Numpad 2", 0x50),
    ("Numpad 3", 0x51),
    ("Numpad 0", 0x52),
    ("Decimal", 0x53),
    ("F11", 0x57),
    ("F12", 0x58),
    ("F13", 0x64),
    ("F14", 0x65),
    ("F15", 0x66),
    ("Numpad Enter", 0x9c),
    ("Numpad /", 0xb5),
    ("SysRQ", 0xb7),
    ("Home", 0xc7),
    ("Up", 0xc8),
    ("Page Up", 0xc9),
    ("Left", 0xcb),
    ("Right", 0xcd),
    ("End", 0xcf),
    ("Down", 0xd0),
    ("Page Down", 0xd1),
    ("Insert", 0xd2),
    ("Delete", 0xd3),
    ("Apps", 0xdd),
];

/// The modifier bits of a key (docs/controls.md §1) and the prefix the Controls page shows.
const MODIFIERS: &[(u32, &str)] = &[(0x11, "Ctrl + "), (0x22, "Shift + "), (0x44, "Alt + "), (0x88, "Win + ")];

/// Two-modifier keys the systems keep for themselves (docs/controls.md §2 "Two modifiers"): Windows' and Linux
/// desktops' (Ctrl + Alt + Delete, the task manager, the consoles on Ctrl + Alt + F-keys, workspaces on Ctrl + Alt +
/// arrows), and on a Mac, where Ctrl stands for Cmd and Alt is Option, the screenshots (Cmd + Shift + 3 / 4 / 5), log
/// out (Cmd + Shift + Q), force quit (Cmd + Option + Esc), the Dock (Cmd + Option + D), hide others (Cmd + Option + H),
/// minimise all (Cmd + Option + M) and close all (Cmd + Option + W).
const RESERVED_KEYS: &[&str] = &[
    "Ctrl + Alt + Delete",
    "Ctrl + Shift + Esc",
    "Ctrl + Alt + Left",
    "Ctrl + Alt + Right",
    "Ctrl + Alt + Up",
    "Ctrl + Alt + Down",
    "Ctrl + Alt + T",
    "Ctrl + Alt + L",
    "Ctrl + Shift + 3",
    "Ctrl + Shift + 4",
    "Ctrl + Shift + 5",
    "Ctrl + Shift + Q",
    "Ctrl + Alt + Esc",
    "Ctrl + Alt + D",
    "Ctrl + Alt + H",
    "Ctrl + Alt + M",
    "Ctrl + Alt + W",
];

/// The readable key table (`keys.json`: label {en, he}, key "Ctrl + Q", joystick, press, release, shown, group) in the
/// shape of `iaf-convert keys`' output (records with dik / modifiers / label / label_he, key_names, modifiers,
/// button_format), so `key_table.gd` reads it unchanged; `laptop`: a record's `laptop` key, when it has one, in place
/// of its `key`.
pub fn compile_keys(src: &Value, laptop: bool) -> Result<Value> {
    let (mut records, mut bound) = (vec![], HashSet::new());
    for (i, r) in src["records"].as_array().context("keys: no \"records\"")?.iter().enumerate() {
        ensure!(r["index"] == i, "keys: record {i} holds index {}", r["index"]);
        let col = if laptop && r.get("laptop").is_some() { "laptop" } else { "key" };
        let mut key = r[col].as_str().with_context(|| format!("keys {i}: \"{col}\" must be a string"))?;
        // Up to two modifiers, in MODIFIERS' order ("Ctrl + Shift + X"); Modern IAF's key_table.gd reads them all
        // (`combos`), the 1998 game's one.
        let (mut modifiers, mut n) = (0, 0);
        for &(bits, prefix) in MODIFIERS {
            if let Some(rest) = key.strip_prefix(prefix) {
                (modifiers, key, n) = (modifiers | bits, rest, n + 1);
            }
        }
        ensure!(
            n <= 2 && (n == 1 || modifiers & 0x88 == 0),
            "keys {i}: \"{}\": at most two modifiers, Win only alone",
            r[col]
        );
        let full = r[col].as_str().unwrap_or("");
        ensure!(
            !RESERVED_KEYS.contains(&full) && !(full.starts_with("Ctrl + Alt + F") && full.len() > 14),
            "keys {i}: \"{full}\" belongs to the system"
        );
        ensure!(
            MODIFIERS.iter().all(|m| !key.starts_with(m.1)),
            "keys {i}: \"{}\": modifiers go in the order Ctrl, Shift, Alt",
            r[col]
        );
        let dik = match key {
            "" => 0,
            k => {
                KEY_CODES.iter().find(|c| c.0 == k).map(|c| c.1).with_context(|| format!("keys {i}: no key \"{k}\""))?
            }
        };
        // An unlisted record may have no label: key_table.gd's "all keys" list leaves those out (records 115 / 116,
        // docs/controls.md §3).
        let shown = r["shown"].as_bool().with_context(|| format!("keys {i}: \"shown\""))?;
        let label = |l: &str| -> Result<Value> {
            let t = r["label"][l].as_str().filter(|t| !t.is_empty() || !shown);
            Ok(t.with_context(|| format!("keys {i}: no \"{l}\" label"))?.into())
        };
        let triple = |k: &str| -> Result<Value> {
            let a = r[k].as_array().filter(|a| a.len() == 3 && a.iter().all(Value::is_i64));
            Ok(a.with_context(|| format!("keys {i}: \"{k}\" must be three whole numbers"))?.clone().into())
        };
        let mut rec = json!({
            "index": i,
            "label": label("en")?,
            "label_he": label("he")?,
            "press": triple("press")?,
            "release": triple("release")?,
            "dik": dik,
            "modifiers": modifiers,
            "joystick": r["joystick"].as_i64().with_context(|| format!("keys {i}: \"joystick\""))?,
            "shown": shown,
        });
        // The Keys screen's part (modern-iaf/docs/front-end.md §9); a record without one is not listed there.
        if let Some(g) = r.get("group") {
            rec["group"] = g.as_str().with_context(|| format!("keys {i}: \"group\" must be a string"))?.into();
        }
        records.push(rec);
        ensure!(dik == 0 || bound.insert((dik, modifiers)), "keys {i}: \"{}\" is bound twice", r[col]);
    }
    let names: Map<String, Value> = KEY_CODES.iter().map(|&(n, c)| (c.to_string(), n.into())).collect();
    let modifiers: Vec<Value> =
        MODIFIERS.iter().map(|&(bits, prefix)| json!({"bits": bits, "prefix": prefix})).collect();
    Ok(json!({
        "source": "Modern IAF's own key table, compiled by iaf-sim own from modern-iaf/data/keys.json",
        "records": records,
        "key_names": names,
        "modifiers": modifiers,
        "button_format": "Button %d",
    }))
}

/// The radio's phrase files from `sounds/voices.json` (docs/radio.md §1, the shape `radio.gd` reads):
/// `phrasetemplates.trx` (`NAME token…`), `phraseparticalsdata.trx` (`KEY file text…`), `phraseparticles_he.trx`
/// (`KEY text_he`: the Hebrew subtitles), and the particles' files.
pub struct Radio {
    pub templates: String,
    pub particles: String,
    pub particles_he: String,
    pub files: Vec<String>,
}

/// Compiles the radio's files from `voices` (each particle needs its `text_he`).
pub fn compile_radio(voices: &Value) -> Result<Radio> {
    let head = "; Modern IAF's radio phrases, compiled by iaf-sim own from modern-iaf/data/sounds/voices.json.\n";
    let (mut templates, mut particles, mut files) = (head.to_string(), head.to_string(), vec![]);
    let mut particles_he = head.to_string();
    let parts = voices["particles"].as_object().context("voices: no \"particles\"")?;
    for (name, t) in voices["templates"].as_object().context("voices: no \"templates\"")? {
        let t = t.as_str().with_context(|| format!("voices: template {name} must be a string"))?;
        for tok in t.split_whitespace().filter(|t| !t.starts_with('%')) {
            ensure!(parts.contains_key(tok), "voices: template {name} names no particle \"{tok}\"");
        }
        templates += &format!("{name}\t{t}\n");
    }
    for (key, p) in parts {
        // A joined key ("ALPHA_T+,+HOLD_POS": one clip for that run of particles, radio.gd joined_wavs).
        if let Some(k) = key.split('+').find(|k| key.contains('+') && !parts.contains_key(*k)) {
            bail!("voices: joined particle {key} names no particle \"{k}\"");
        }
        let file = p["file"].as_str().with_context(|| format!("voices: particle {key} has no file"))?;
        let text = p["text"].as_str().with_context(|| format!("voices: particle {key} has no text"))?;
        let he = p["text_he"].as_str().with_context(|| format!("voices: particle {key} has no text_he"))?;
        particles += &format!("{key}\t{file}\t{text}\n");
        particles_he += &format!("{key}\t{he}\n");
        // `he_only`: its clip is only under he/<voice>/ (the words after a Hebrew callsign).
        if p["he_only"] != true {
            files.push(file.to_string());
        }
    }
    Ok(Radio { templates, particles, particles_he, files })
}

/// The Hebrew voices of `voices.json` `he` (modern-iaf/docs/sound.md §3.1): each role's voices across the casts, the
/// clips they need, and `voices_he.json`, which `sound_table.gd` reads (`casts`, `roles`: each Hebrew clip's role,
/// `genders`: each Hebrew voice's, and `en`: a role's English voice of the other gender, {role: {gender: model}}).
pub struct VoicesHe {
    pub roles: BTreeMap<String, BTreeSet<String>>,
    /// `he/<voice>/<file>`: every clip with a `say_he` in every voice its role takes; `en/<model>/<file>`: every clip
    /// with a `say` whose role has an English voice of the other gender (`voices.<role>.other`, [`en_other`]).
    pub files: Vec<String>,
    pub json: String,
}

/// A role's English voice of the other gender (`voices.<role>.other`: {model, speed, gender}), else none: the
/// AWACS's (the user, 20 November 2026: "The tower/AWACS/wingman might be a male or female").
pub fn en_other<'a>(voices: &'a Value, role: &str) -> Option<&'a Value> {
    voices["voices"][role]["other"].as_object().map(|_| &voices["voices"][role]["other"])
}

/// The instructor's clips (`calls::clips`, training.md §17) with the airbase files of `data`: made by `iaf-sim voices`,
/// deployed with the other clips.
pub fn instructor_files(data: &Path) -> Result<Vec<String>> {
    Ok(crate::calls::clips(&crate::sim_bases::load(&data.join("airbases"))?)?.into_iter().map(|c| c.file).collect())
}

/// The instructor's Hebrew clips (training.md §17.3, sound.md §3.1): each clip's file and its line's `he` as spoken
/// (`calls::Clip::say_he`): every English term in it read as `he.terms` gives it (whole words, case kept, the longest
/// first: "MASTER ARM" before "ARM"; every figure too, its gender by its noun), "°" as "מעלות", ":" and ";" as the
/// comma's pause. A Latin letter, a digit or a symbol left over is an error: every term has one reading.
pub fn instructor_he(data: &Path, voices: &Value) -> Result<Vec<crate::calls::Clip>> {
    let terms = voices["he"]["terms"].as_object().context("voices: no \"he.terms\"")?;
    let clips = crate::calls::clips(&crate::sim_bases::load(&data.join("airbases"))?)?;
    clips
        .into_iter()
        .map(|mut c| {
            let said = |text: &str| -> Result<String> {
                let t = read_terms(text, terms);
                let t = joined_prefixes(&t.replace('°', " מעלות").replace([':', ';'], ","));
                let left = t.contains(|ch: char| ch.is_ascii_alphanumeric() || "°:;{}()/".contains(ch));
                ensure!(!left, "voices: {}: \"{t}\" holds a term without a reading in he.terms", c.file);
                Ok(t)
            };
            c.say_he = said(&c.say_he)?;
            c.say_he_f = c.say_he_f.as_deref().map(said).transpose()?;
            Ok(c)
        })
        .collect()
}

/// The instructor's Hebrew clips' files under `he/<voice>/`: each clip's, and `f/<file>` for a line said otherwise to
/// a woman (`Clip::say_he_f`; sound_table.gd `hebrew` plays it for a woman pilot).
pub fn instructor_files_he(clips: &[crate::calls::Clip]) -> Vec<String> {
    let her = clips.iter().filter(|c| c.say_he_f.is_some()).map(|c| format!("f/{}", c.file));
    clips.iter().map(|c| c.file.clone()).chain(her).collect()
}

/// `text` with the hyphen after a word's prefix letters dropped where a Hebrew word follows ("ל-חמישה" as said,
/// "לחמישה"): the hyphen is the writing's, the speaker joins them. A hyphen after a whole word stays ("דרום-מערב").
fn joined_prefixes(text: &str) -> String {
    const PREFIX: &str = "ובכלמשה";
    let hebrew = |c: char| ('א'..='ת').contains(&c);
    let chars: Vec<char> = text.chars().collect();
    let mut out = String::new();
    for (i, &c) in chars.iter().enumerate() {
        let head = chars[..i].iter().rev().take_while(|c| hebrew(**c)).count();
        let prefix = (1..=3).contains(&head) && chars[i - head..i].iter().all(|c| PREFIX.contains(*c));
        if !(c == '-' && prefix && chars.get(i + 1).is_some_and(|n| hebrew(*n))) {
            out.push(c);
        }
    }
    out
}

/// `text` with each of `terms` (term: its reading) read, whole words only, the longest term first.
pub(crate) fn read_terms(text: &str, terms: &Map<String, Value>) -> String {
    let mut keys: Vec<&String> = terms.keys().collect();
    keys.sort_by_key(|k| std::cmp::Reverse(k.len()));
    keys.iter().fold(text.to_string(), |t, k| replace_word(&t, k, terms[k.as_str()].as_str().unwrap_or("")))
}

/// `text` with every whole-word `word` (no letter, digit or apostrophe on either side) as `by`.
fn replace_word(text: &str, word: &str, by: &str) -> String {
    let part = |c: Option<char>| c.is_some_and(|c| c.is_ascii_alphanumeric() || c == '\'');
    let (mut out, mut rest) = (String::new(), text);
    while let Some(i) = rest.find(word) {
        out.push_str(&rest[..i]);
        let whole = !part(out.chars().next_back()) && !part(rest[i + word.len()..].chars().next());
        out.push_str(if whole { by } else { word });
        rest = &rest[i + word.len()..];
    }
    out + rest
}

impl VoicesHe {
    pub fn voices_of(&self, role: &str) -> impl Iterator<Item = &str> {
        self.roles.get(role).into_iter().flatten().map(String::as_str)
    }
}

/// A clip's role in Hebrew: its `role_he`, else its `voice` (`role_he` for a clip whose Hebrew speaker differs from its
/// English role; no clip uses it now: every call is in its speaker's role in both languages).
pub fn role_he(clip: &Value) -> &str {
    clip["role_he"].as_str().or(clip["voice"].as_str()).unwrap_or("")
}

/// Compiles `he`: every cast names known voices, has men and women, keeps out the instructor's voice and gives every
/// role a Hebrew clip has a voice; the instructor's clips `instructor` ([`instructor_files_he`]: a woman's under
/// `f/`) are said in `he.instructor`'s voice in every cast (role `instructor`).
pub fn compile_voices_he(voices: &Value, instructor_clips: &[String]) -> Result<VoicesHe> {
    let he = &voices["he"];
    let known = he["voices"].as_object().context("voices: no \"he.voices\"")?;
    let instructor = he["instructor"].as_str().context("voices: no \"he.instructor\"")?;
    ensure!(known.contains_key(instructor), "voices: the instructor's voice {instructor} is not in he.voices");
    let casts = he["casts"].as_array().filter(|c| !c.is_empty()).context("voices: no \"he.casts\"")?;
    let mut roles: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    for (i, cast) in casts.iter().enumerate() {
        let mut genders = BTreeSet::new();
        for (role, v) in cast.as_object().with_context(|| format!("voices: cast {i} is not an object"))? {
            let names: Vec<&str> =
                v.as_array().map_or(v.as_str().into_iter().collect(), |a| a.iter().filter_map(Value::as_str).collect());
            for n in names {
                ensure!(n != instructor, "voices: cast {i} gives {role} the instructor's voice {n}");
                let g = known.get(n).with_context(|| format!("voices: cast {i}: no voice \"{n}\" in he.voices"))?;
                genders.insert(g["gender"].as_str().unwrap_or(""));
                roles.entry(role.clone()).or_default().insert(n.to_string());
            }
        }
        ensure!(genders.contains("m") && genders.contains("f"), "voices: cast {i} needs both men and women");
    }
    let (mut files, mut by_file) = (vec![], Map::new());
    for c in voices["clips"].as_array().context("voices: no \"clips\"")? {
        let (Some(file), Some(_)) = (c["file"].as_str(), c["say_he"].as_str()) else { continue };
        let role = role_he(c);
        let vs =
            roles.get(role).with_context(|| format!("voices: {file}: no cast gives the role \"{role}\" a voice"))?;
        files.extend(vs.iter().map(|v| format!("he/{v}/{file}")));
        by_file.insert(file.to_string(), role.into());
    }
    let mut en = Map::new();
    for c in voices["clips"].as_array().into_iter().flatten() {
        let (Some(file), Some(_), Some(role)) = (c["file"].as_str(), c["say"].as_str(), c["voice"].as_str()) else {
            continue;
        };
        if let Some(o) = en_other(voices, role) {
            let (model, gender) = (o["model"].as_str().unwrap_or(""), o["gender"].as_str().unwrap_or(""));
            ensure!(!model.is_empty() && !gender.is_empty(), "voices: {role}.other needs a model and a gender");
            files.push(format!("en/{model}/{file}"));
            en.insert(role.into(), json!({gender: model}));
        }
    }
    let genders: Map<String, Value> = known.iter().map(|(n, g)| (n.clone(), g["gender"].clone())).collect();
    for (i, cast) in casts.iter().enumerate() {
        for role in by_file.values().filter_map(Value::as_str) {
            ensure!(cast.get(role).is_some(), "voices: cast {i} gives the role \"{role}\" no voice");
        }
    }
    for f in instructor_clips {
        files.push(format!("he/{instructor}/{f}"));
        by_file.insert(f.trim_start_matches("f/").into(), "instructor".into());
    }
    let json = serde_json::to_string(
        &json!({"casts": casts, "roles": by_file, "genders": genders, "en": en, "instructor": instructor}),
    )?;
    Ok(VoicesHe { roles, files, json })
}

/// `iaf-sim own`: `<data>/sounds` → `<assets>/SOUNDS_DIR`: `soundprop.trx`, the radio's phrase files, and every clip
/// they name or the shared code opens by name (soundprop.json `by_name`), each checked once; any other file in that
/// folder is removed (`sound_table.gd` lists the whole folder). `<data>/keys.json` → `<assets>/KEYS_FILE` and, with its laptop column, `KEYS_LAPTOP_FILE`. Every
/// `<data>/planes/<jet>/cockpit/` → `<assets>/sim_cockpit::COCKPITS_DIR/<jet>/` (sim_cockpit.rs).
pub fn own(data: &Path, repo: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let (rows, clips) = own_sounds(data, assets, cancel)?;
    let src = read_json(&data.join("keys.json"))?;
    let keys = compile_keys(&src, false)?;
    write(&assets.join(KEYS_FILE), &serde_json::to_string(&keys)?)?;
    write(&assets.join(KEYS_LAPTOP_FILE), &serde_json::to_string(&compile_keys(&src, true)?)?)?;
    planes(repo, assets)?;
    gun_art(assets)?;
    crate::sim_cockpit::cockpits(data, assets, pr, cancel)?;
    log!(
        pr,
        "own: {rows} sound rows, {clips} clips -> {}; keys -> {}",
        assets.join(SOUNDS_DIR).display(),
        assets.join(KEYS_FILE).display()
    );
    Ok(())
}

fn read_json(p: &Path) -> Result<Value> {
    serde_json::from_str(&std::fs::read_to_string(p).with_context(|| p.display().to_string())?)
        .with_context(|| p.display().to_string())
}

/// `own`'s sounds alone (also `iaf-sim voices`'s last step): `<data>/sounds` → `<assets>/SOUNDS_DIR`, with the Hebrew
/// clips under `he/` and `voices_he.json` ([`compile_voices_he`]); returns the sound rows and the clips copied.
pub fn own_sounds(data: &Path, assets: &Path, cancel: &AtomicBool) -> Result<(usize, usize)> {
    check(cancel)?;
    let read = read_json;
    let (sounds, out) = (data.join("sounds"), assets.join(SOUNDS_DIR));
    let table = read(&sounds.join("soundprop.json"))?;
    let trx = compile_soundprop(&table)?;
    let voices = read(&sounds.join("voices.json"))?;
    let radio = compile_radio(&voices)?;
    // Every instructor line read whole (instructor_he refuses a term without a reading), its clips the Hebrew ones.
    let said = instructor_he(data, &voices)?;
    let he = compile_voices_he(&voices, &instructor_files_he(&said))?;
    let instructor = said.into_iter().map(|c| c.file);
    let names = |k: &str| table[k].as_array().into_iter().flatten().filter_map(|v| v.as_str().map(String::from));
    let rows = table["rows"].as_array().into_iter().flatten().filter_map(|r| r["file"].as_str().map(String::from));
    let files: BTreeSet<String> = rows.chain(names("by_name")).chain(radio.files.clone()).chain(instructor).collect();
    std::fs::create_dir_all(&out).with_context(|| out.display().to_string())?;
    for f in &files {
        check(cancel)?;
        let src = sounds.join(f);
        let bytes = std::fs::read(&src).with_context(|| src.display().to_string())?;
        ogg_seconds(&bytes).with_context(|| src.display().to_string())?;
        std::fs::write(out.join(f), bytes).with_context(|| out.join(f).display().to_string())?;
    }
    // The Hebrew clips (he/<voice>/<file>) and the English other-gender ones (en/<model>/<file>), the folders made anew.
    for d in ["he", "en"] {
        if out.join(d).exists() {
            std::fs::remove_dir_all(out.join(d))?;
        }
    }
    for f in &he.files {
        check(cancel)?;
        let (src, dst) = (sounds.join(f), out.join(f));
        let bytes = std::fs::read(&src).with_context(|| src.display().to_string())?;
        ogg_seconds(&bytes).with_context(|| src.display().to_string())?;
        std::fs::create_dir_all(dst.parent().context("he/ or en/")?)?;
        std::fs::write(&dst, bytes).with_context(|| dst.display().to_string())?;
    }
    let trx_files = [
        ("soundprop.trx", &trx),
        ("phrasetemplates.trx", &radio.templates),
        ("phraseparticalsdata.trx", &radio.particles),
        ("phraseparticles_he.trx", &radio.particles_he),
        ("voices_he.json", &he.json),
    ];
    for (name, text) in trx_files {
        write(&out.join(name), text)?;
    }
    for e in std::fs::read_dir(&out)? {
        let name = e?.file_name().to_string_lossy().into_owned();
        if !files.contains(&name) && name != "he" && name != "en" && !trx_files.iter().any(|t| t.0 == name) {
            std::fs::remove_file(out.join(&name)).with_context(|| out.join(&name).display().to_string())?;
        }
    }
    Ok((trx.lines().count() - 1, files.len() + he.files.len()))
}

/// The sim's effects art in the original's layout (`resource/3dobjects`, where the original keeps gunfire.tga).
pub const ART_DIR: &str = "converted/own/resource/3dobjects";

/// Our own gun art, drawn here from formulas (no source image): `gunfire.tga`, the muzzle flash on the original's two
/// crossed quads (player_weapons.gd `_muzzle_flash`: the top edge points forward, the muzzle at the centre), a flame
/// white-hot at the muzzle tapering forward to an orange tip. The alpha carries the shape (the flash's material adds
/// by it). The tracers are a shader (modern-iaf/docs/weapons.md §2): a `tracer.tga` an older run drew is removed.
fn gun_art(assets: &Path) -> Result<()> {
    let hot = [1.0, 0.95, 0.75];
    let pixel = |c: [f32; 3], edge: [f32; 3], k: f32| {
        let k = k.clamp(0.0, 1.0);
        let mix = |i: usize| edge[i] + (c[i] - edge[i]) * k * k;
        image::Rgba([mix(0), mix(1), mix(2), k].map(|v| (v * 255.0).round() as u8))
    };
    // x across (−1..1), d along the gun line: 1 the flame's tip, 0 the muzzle, −1 behind it.
    let flash = image::RgbaImage::from_fn(64, 128, |x, y| {
        let (u, d) = ((x as f32 + 0.5) / 32.0 - 1.0, 1.0 - (y as f32 + 0.5) / 64.0);
        let w = if d >= 0.0 { 0.9 * (1.0 - d).powf(0.7) } else { 0.6 * (1.0 + 4.0 * d) };
        let k = if w > 0.0 { (1.0 - (u / w).powi(2)).max(0.0) * (1.0 - 0.6 * d.max(0.0)) } else { 0.0 };
        pixel(hot, [1.0, 0.45, 0.1], k)
    });
    let dir = assets.join(ART_DIR);
    std::fs::create_dir_all(&dir).with_context(|| dir.display().to_string())?;
    flash.save(dir.join("gunfire.tga")).with_context(|| dir.join("gunfire.tga").display().to_string())?;
    let _ = std::fs::remove_file(dir.join("tracer.tga"));
    Ok(())
}

/// The F-16's descriptor from our model's frames ([`F16_GLB`] under the repo `repo`), never the original's
/// converted one: the parts' hinges, the stations, the gun and the nozzle (aircraft::describe_glb). `model` names the
/// original file the detailed-model tables key on (gltf.gd DETAILED, IafAirframe.model_for), which the sim always swaps.
fn planes(repo: &Path, assets: &Path) -> Result<()> {
    let glb = repo.join(F16_GLB);
    let bytes = std::fs::read(&glb).with_context(|| glb.display().to_string())?;
    let jet = crate::aircraft::DbObject {
        name: "f16".into(),
        class: "Controlled aircraft".into(),
        label: "F-16".into(),
        type_code: 100,
    };
    let mut d = crate::aircraft::describe_glb(&bytes, "f16", "f16_h.gltf", F16_GLB, &[jet])?;
    for (station, p) in F16_SIM_STATIONS {
        d["stations"][station] = json!(p);
    }
    for (station, p) in F16_SIM_LUGS {
        d["lugs"][station] = json!(p);
    }
    for (station, p) in F16_SIM_PITCH {
        d["pitch"][station] = json!(p);
    }
    for (station, p) in F16_SIM_ROLL {
        d["roll"][station] = json!(p);
    }
    // The model's own adapter per station, shown while the station is loaded (turntable.gd, attach_stores).
    for (station, node) in F16_SIM_PYLONS {
        d["pylons"][station] = json!(node);
    }
    let out = assets.join(PLANES_DIR);
    write(&out.join("f16/aircraft.json"), &serde_json::to_string(&d)?)?;
    // The MiG-29A (type 1020, ours): its descriptor from our model's frames; `model` the file name gltf.gd DETAILED
    // swaps for the model (the sim's Models is fixed on Detailed).
    let glb = repo.join(MIG29_GLB);
    let bytes = std::fs::read(&glb).with_context(|| glb.display().to_string())?;
    let mig = crate::aircraft::DbObject {
        name: "mig29a".into(),
        class: "Controlled aircraft".into(),
        label: "MiG-29".into(),
        type_code: 1020,
    };
    let mut d = crate::aircraft::describe_glb(&bytes, "mig29a", "mig29_h.gltf", MIG29_GLB, &[mig])?;
    // Its flight-model type (no 1998 section has the code: data_set.rs TYPES).
    d["fm_section"] = json!(iaf_flight::data_set::fm_name(1020));
    write(&out.join("mig29a/aircraft.json"), &serde_json::to_string(&d)?)?;
    // The Yak-130 (type 1030, ours): described from its own model; its file name `yak130_h.gltf` (gltf.gd DETAILED),
    // so its unit record finds this plane and not the MiG-29A.
    let glb = repo.join(YAK130_GLB);
    let bytes = std::fs::read(&glb).with_context(|| glb.display().to_string())?;
    let yak = crate::aircraft::DbObject {
        name: "yak130".into(),
        class: "Controlled aircraft".into(),
        label: "Yak-130".into(),
        type_code: 1030,
    };
    let mut d = crate::aircraft::describe_glb(&bytes, "yak130", "yak130_h.gltf", YAK130_GLB, &[yak])?;
    d["fm_section"] = json!(iaf_flight::data_set::fm_name(1030));
    write(&out.join("yak130/aircraft.json"), &serde_json::to_string(&d)?)?;
    let index = json!({"f16": {"model": "f16/f16_h.gltf", "descriptor": "f16/aircraft.json", "type": 100,
        "label": "F-16", "group": "controllableplanes"},
        "mig29a": {"model": "mig29a/mig29_h.gltf", "descriptor": "mig29a/aircraft.json", "type": 1020,
        "label": "MiG-29", "group": "controllableplanes"},
        "yak130": {"model": "yak130/yak130_h.gltf", "descriptor": "yak130/aircraft.json", "type": 1030,
        "label": "Yak-130", "group": "controllableplanes"}});
    write(&out.join("aircraft.json"), &serde_json::to_string(&index)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::progress::Stdout;

    fn data() -> std::path::PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data")
    }

    /// Every data file compiles, and the result loads as the game reads it: the bdb's references resolve (each
    /// entity's unit, each station's weapon, each weapon's motion section), the missions pass the editor's
    /// Win-and-lose reading, and weapons.ibx parses as `Settings.load_ibx` reads it (the ini parser).
    #[test]
    fn every_data_file_compiles_and_loads() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-test-{}", std::process::id()));
        let cancel = AtomicBool::new(false);
        db(&data(), &dir, &Stdout, &cancel).unwrap();
        missions(&data(), &dir, &Stdout, &cancel).unwrap();
        let read = |p: &str| -> Value { serde_json::from_str(&std::fs::read_to_string(dir.join(p)).unwrap()).unwrap() };
        assert_compact(&dir);
        let bdb = read(BDB_FILE);
        assert_eq!(bdb["_file"], BDB);
        let rows = |part: &str| -> Vec<Value> { bdb[part]["items"].as_array().unwrap().clone() };
        let ids = |part: &str| -> HashSet<i64> { rows(part).iter().map(|r| r["0x1e"].as_i64().unwrap()).collect() };
        let (objects, weapons, present) = (ids("objects"), ids("weapons"), ids("present"));
        let ini = iaf_formats::ini::Ini::parse(&std::fs::read(dir.join(IBX_FILE)).unwrap());
        let types: HashSet<i64> = ini
            .sections
            .iter()
            .filter_map(|s| s.entries.iter().find(|e| e.0 == "type").and_then(|e| e.1.parse().ok()))
            .collect();
        for w in rows("weapons").iter().filter(|w| w["0x14"] == 0) {
            let t = w["0x780"].as_i64().unwrap();
            assert!(types.contains(&t), "{} has no motion section", w["0x708"]);
        }
        for o in rows("objects").iter().filter(|o| o["0x14"] == 0) {
            assert!(present.contains(&o["0x53c"].as_i64().unwrap()));
            for pair in o["armament"]["hardpoints"].as_array().unwrap().chunks(2) {
                let w = pair[0].as_i64().unwrap();
                assert!(w == 0 || weapons.contains(&w), "{}: weapon {w}", o["0x514"]);
            }
        }
        // The Sufa and the Barak (both type 100) tell their aircraft definitions apart.
        let airframe = |id: &str| rows("objects").iter().find(|o| o["0x514"] == id).unwrap()["airframe"].clone();
        assert_eq!((airframe("f16i"), airframe("f16d")), (json!("f16i"), json!("f16")));
        // The F-15C Baz (item D3): the F-15's type code, the sim's F-15C definition, the M61A1's 940 rounds.
        let baz = rows("objects").into_iter().find(|o| o["0x514"] == "f15c").unwrap();
        assert_eq!(
            (baz["0x5aa"].as_i64(), baz["0x5b4"].as_i64(), baz["airframe"].as_str()),
            (Some(0x1c), Some(110), Some("f15c"))
        );
        assert_eq!(baz["armament"]["hardpoints"][2 * 9 + 1], 940);
        // The names the modern weapons base on (modern_weapons.gd RECORDS "base").
        let names: Vec<String> = rows("weapons").iter().map(|w| w["0x708"].as_str().unwrap().to_string()).collect();
        for n in ["AIM-9M", "MK-84", "20 MM", "25 MM"] {
            assert!(names.iter().any(|x| x == n), "{n}");
        }
        let list = read(&format!("{MISSIONS_DIR}/missionlist.json"));
        assert_eq!(list.as_object().unwrap().len(), read_dir(&data().join("missions")).unwrap().len());
        for files in list.as_object().unwrap().values() {
            let m = read(&format!("{MISSIONS_DIR}/{}.json", files[0].as_str().unwrap()));
            assert_eq!(m["bdb"], BDB);
            assert_eq!(m["frame"], "real");
            for e in mission_edit::spawned(&m) {
                assert!(objects.contains(&e["0x2c6"].as_i64().unwrap()), "{}: {}", m["name"], e["0x2bc"]);
            }
            // Waypoint "speed" = the planned arrival time (s): the take-off's point is over a minute out at 600 km/h.
            for p in m["formations"]["items"][0]["points"].as_array().unwrap() {
                assert!(p[4].as_f64().unwrap() > 60.0, "{}: {p}", m["name"]);
            }
            let c = mission_edit::conditions(&m, &bdb);
            assert_eq!(c["keep_alive"].as_array().unwrap().len(), 1, "{}: the player must survive", m["name"]);
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// Every `.json` under `dir` is compact (plan.md: JSON the game reads is compact), objects.json aside: it is
    /// `iaf-convert objects`' file, written as the original game's converter writes it.
    fn assert_compact(dir: &Path) {
        let (mut todo, mut n) = (vec![dir.to_path_buf()], 0);
        while let Some(d) = todo.pop() {
            for p in std::fs::read_dir(&d).unwrap().map(|e| e.unwrap().path()) {
                if p.is_dir() {
                    todo.push(p);
                } else if p.extension().is_some_and(|x| x == "json") && !p.ends_with(OBJECTS_FILE) {
                    let text = std::fs::read_to_string(&p).unwrap();
                    assert_eq!(text.trim_end().lines().count(), 1, "{} is not compact", p.display());
                    n += 1;
                }
            }
        }
        assert!(n > 0, "no JSON under {}", dir.display());
    }

    /// A mission file from Ramon's start-up with `extra` on top.
    fn ramon(extra: Value) -> File {
        let mut v: Value =
            serde_json::from_str(&std::fs::read_to_string(data().join("missions/ramon_startup.json")).unwrap())
                .unwrap();
        for (k, x) in extra.as_object().unwrap() {
            v[k] = x.clone();
        }
        File { name: "ramon".into(), v }
    }

    /// The range's drones: red flights airborne at their start under their brain, the route flown `laps` times,
    /// neutral to the role rules; the brains compile into rows `brain.gd` reads, each action once.
    #[test]
    fn the_range_drones_fly_their_brains() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let f = read_dir(&data().join("missions")).unwrap().into_iter().find(|f| f.v["id"] == "ramon_range").unwrap();
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        let drones = f.v["drones"].as_array().unwrap();
        let red: Vec<&Value> =
            m["formations"]["items"].as_array().unwrap().iter().filter(|r| r["0x3f2"] == 8).collect();
        assert_eq!(red.len(), drones.len());
        for (r, d) in red.iter().zip(drones) {
            let n = d["route"].as_array().unwrap().len() * d["laps"].as_u64().unwrap() as usize;
            assert_eq!(r["points"].as_array().unwrap().len(), n, "{}", d["name"]);
            let brain = db.brain(d["brain"].as_str().unwrap()).unwrap().v["number"].clone();
            for mm in r["members"].as_array().unwrap().iter().filter(|mm| mm["0x41a"].as_i64() >= Some(0)) {
                let e = m["entities"]["items"].as_array().unwrap().iter().find(|e| e["0x1e"] == mm["0x41a"]).unwrap();
                assert_eq!((e["0x2d0"].as_i64(), e["0x32a"].as_i64(), &e["0x2da"]), (Some(2), Some(2), &brain));
                assert!(e["0x2f8"].as_f64().unwrap() > 800.0, "airborne at the start (docs/ai.md §7.1)");
            }
        }
        let (bdb, _, _) = compile_db(&db).unwrap();
        let evade = bdb["brains"]["items"]
            .as_array()
            .unwrap()
            .iter()
            .find(|b| b["0x1f4"].as_str().unwrap().contains("breaks"))
            .unwrap();
        let rules = evade["rules0"]["items"].as_array().unwrap();
        assert_eq!(rules[1]["list16"], json!([[-1, 13, 2, 9000.0], [-1, 15, 2, 50.0]]));
        assert_eq!(rules[3]["list20"], json!([[0, 0, 240, -1, 0]]));
        let codes: Vec<i64> = bdb["actions"]["items"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|a| a["0x14"] == 0)
            .map(|a| a["0xbe"].as_i64().unwrap())
            .collect();
        assert_eq!(codes, [160, 170, 240, 400]);
        // An unknown measure or action is refused.
        let mut bad = Db::read(&data()).unwrap();
        bad.brains[0].v["rules"][0]["then"] = json!(["launch"]);
        assert!(compile_db(&bad).unwrap_err().to_string().contains("no action"));
    }

    #[test]
    fn placed_units_take_the_grid_heading() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let src = json!({"lat": "inferred", "lon": "inferred", "heading": "inferred"});
        let t = json!({"unit": "f16d", "name": "T", "lat": 30.9, "lon": 34.8, "heading": 90, "sources": src});
        let m = compile_mission(&ramon(json!({"targets": [t]})), &db, &bases, &mut |_, _| None).unwrap();
        let e = m["entities"]["items"].as_array().unwrap().iter().find(|e| e["0x2bc"] == "T").unwrap().clone();
        assert_eq!(e["0x302"].as_f64().unwrap(), sim_bases::grid_heading(34.8, 30.9, 90.0).round());
        // A training mission's scorer judges its targets: neutral to the runtime's role rules; elsewhere role 1.
        assert_eq!(e["0x32a"], 2);
        let mut plain = ramon(json!({"targets": [t.clone()]}));
        plain.v["training"] = Value::Null;
        let m2 = compile_mission(&plain, &db, &bases, &mut |_, _| None).unwrap();
        let e2 = m2["entities"]["items"].as_array().unwrap().iter().find(|e| e["0x2bc"] == "T").unwrap().clone();
        assert_eq!(e2["0x32a"], mission_edit::TARGET);
        assert_eq!(m["sim"]["base"], "Ramon", "the loading screen's base");
        // A ground route of one point is refused (set_route needs two).
        let mut one = t.clone();
        one["route"] = json!([{"lat": 30.9, "lon": 34.81}]);
        one["sources"]["route"] = json!("inferred");
        let e = compile_mission(&ramon(json!({"targets": [one]})), &db, &bases, &mut |_, _| None).unwrap_err();
        assert!(e.to_string().contains("at least two points"), "{e}");
        // Its figures need sources as the mission's do.
        let bare = json!({"unit": "f16d", "name": "T", "lat": 30.9, "lon": 34.8, "heading": 90});
        let e = compile_mission(&ramon(json!({"targets": [bare]})), &db, &bases, &mut |_, _| None).unwrap_err();
        assert!(e.to_string().contains("targets[0]: \"lat\" has no source"), "{e}");
    }

    #[test]
    fn only_the_players_jet_must_survive() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let mut f = ramon(json!({}));
        f.v["start"]["count"] = json!(2);
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        let c = mission_edit::conditions(&m, &Value::Null);
        assert_eq!(c["keep_alive"], json!([{"id": 1, "name": "Player1"}]), "{c}");
    }

    /// The Ovda range compiles: its bull and strafe row stand inside its area, the row 30 m apart, every site of a
    /// kind air_defence.gd spawns.
    #[test]
    fn the_ovda_range_compiles_inside_its_area() {
        let db = Db::read(&data()).unwrap();
        let v = serde_json::from_slice(&std::fs::read(data().join("ranges/ovda.json")).unwrap()).unwrap();
        let r = compile_range(&File { name: "ovda".into(), v }, &db).unwrap();
        let xy = |p: &Value| [p[0].as_f64().unwrap(), p[1].as_f64().unwrap()];
        let area: Vec<[f64; 2]> = r["area"].as_array().unwrap().iter().map(xy).collect();
        let (lo, hi) = area.iter().fold(([f64::MAX; 2], [f64::MIN; 2]), |(lo, hi), p| {
            ([lo[0].min(p[0]), lo[1].min(p[1])], [hi[0].max(p[0]), hi[1].max(p[1])])
        });
        let inside = |[x, y]: [f64; 2]| (lo[0]..hi[0]).contains(&x) && (lo[1]..hi[1]).contains(&y);
        let t = r["targets"].as_array().unwrap();
        assert_eq!(t.len(), 5, "the bull and four strafe panels");
        let sites = r["sites"].as_array().unwrap();
        assert_eq!(sites.len(), 3);
        for p in t.iter().chain(sites) {
            assert!(inside(xy(&p["at"])), "{p} outside the area");
        }
        let (a, b) = (xy(&t[1]["at"]), xy(&t[2]["at"]));
        assert!(((a[0] - b[0]).hypot(a[1] - b[1]) - 30.0).abs() < 1.5, "{a:?} {b:?}");
        let mut v: Value = serde_json::from_slice(&std::fs::read(data().join("ranges/ovda.json")).unwrap()).unwrap();
        v["sites"][0]["kind"] = json!("patriot");
        assert!(compile_range(&File { name: "ovda".into(), v }, &db).is_err(), "an unknown site kind is refused");
    }

    /// A mission's `range_threats` picks the range's sites by name: true every site, a list those, a wrong name refused.
    #[test]
    fn a_mission_picks_the_ranges_sites() {
        let db = Db::read(&data()).unwrap();
        let v = serde_json::from_slice(&std::fs::read(data().join("ranges/ovda.json")).unwrap()).unwrap();
        let r = compile_range(&File { name: "ovda".into(), v }, &db).unwrap();
        let names = |p: Value| {
            let (r, on) = range_threats(&r, &p).unwrap();
            let n: Vec<String> = r["sites"].as_array().unwrap().iter().map(|s| s["name"].to_string()).collect();
            (n.len(), on)
        };
        assert_eq!(names(json!(true)), (3, true));
        assert!(!names(Value::Null).1);
        assert_eq!(names(json!(["Site 2"])), (1, true));
        assert!(range_threats(&r, &json!(["Site 9"])).is_err());
        assert!(range_threats(&r, &json!("Site 2")).is_err());
    }

    /// The briefing's flights ride in `sim`: the two-flight sample (modern-iaf/tests/data, not a shipped mission) names
    /// Kidon 1, the player's, and Kidon 2 (set_flight's formation Bravo).
    #[test]
    fn the_briefing_flights_are_compiled() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let v = serde_json::from_slice(&std::fs::read(data().join("../tests/data/two_flights.json")).unwrap()).unwrap();
        let m = compile_mission(&File { name: "two_flights".into(), v }, &db, &bases, &mut |_, _| None).unwrap();
        let f = m["sim"]["flights"].as_array().unwrap();
        assert_eq!(f.iter().map(|f| f["callsign"].clone()).collect::<Vec<_>>(), [json!("Kidon 1"), json!("Kidon 2")]);
        assert_eq!(
            (&f[0]["player"], &f[0]["unit"], &f[1]["unit"], &f[1]["task"]),
            (&json!(true), &json!("f16i"), &json!("f15c"), &json!("cap"))
        );
        let names = m["formations"]["items"].as_array().unwrap().iter().filter_map(|f| f["0x3e8"].as_str());
        assert!(names.collect::<Vec<_>>().contains(&"Bravo"), "the formation set_flight named");
    }

    /// A flight without a route (none or empty) gets set_flight's default point, as Kidon 1 does.
    #[test]
    fn a_flight_without_a_route_gets_the_default_point() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let src = json!({"start.lat": "inferred", "start.lon": "inferred", "start.heading": "inferred"});
        let fl = |r: Value| {
            json!({"unit": "f16d", "start": {"lat": 30.9, "lon": 34.8, "heading": 0}, "route": r,
            "sources": src})
        };
        let f = ramon(json!({"flights": [fl(json!([])), fl(Value::Null)], "route": []}));
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        for fm in m["formations"]["items"].as_array().unwrap().iter().filter(|f| f["0x14"] == 0) {
            assert_eq!(fm["points"].as_array().unwrap().len(), 1, "{}", fm["0x3e8"]);
        }
    }

    #[test]
    fn clashes_are_refused() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let src = json!({"start.lat": "inferred", "start.lon": "inferred", "start.heading": "inferred"});
        let fl =
            json!({"unit": "f16d", "start": {"lat": 30.9, "lon": 34.8, "heading": 0}, "route": [], "sources": src});
        let m = compile_mission(&ramon(json!({"flights": [fl, fl, fl, fl]})), &db, &bases, &mut |_, _| None);
        assert!(m.unwrap_err().to_string().contains("4 flights"));
        let mut db = Db::read(&data()).unwrap();
        let twin = File { name: "twin".into(), v: db.weapon("aim-9m").unwrap().v.clone() };
        db.weapons.push(twin);
        assert!(ibx(&db).unwrap_err().to_string().contains("a second weapon of type 3570"));
        let root = db_copy("dup", |_| vec![]);
        let dir = &root.0;
        std::fs::create_dir_all(dir.join("missions")).unwrap();
        std::fs::create_dir_all(dir.join("airbases")).unwrap();
        for e in std::fs::read_dir(data().join("airbases")).unwrap() {
            let p = e.unwrap().path();
            std::fs::copy(&p, dir.join("airbases").join(p.file_name().unwrap())).unwrap();
        }
        let mut a = ramon(json!({})).v;
        std::fs::write(dir.join("missions/a.json"), a.to_string()).unwrap();
        a["menu_id"] = json!(9999);
        std::fs::write(dir.join("missions/b.json"), a.to_string()).unwrap();
        let e = missions(dir, &dir.join("out"), &Stdout, &AtomicBool::new(false)).unwrap_err();
        assert!(e.to_string().contains("is taken"), "{e}");
    }

    /// A temporary data root `iaf-sim-<name>-<pid>`, cleared first and removed when dropped: a copy of db/units and
    /// db/weapons, plus `extra(kind)` for each kind.
    fn db_copy(name: &str, extra: impl Fn(&str) -> Vec<File>) -> TempRoot {
        let root = TempRoot(std::env::temp_dir().join(format!("iaf-sim-{name}-{}", std::process::id())));
        let _ = std::fs::remove_dir_all(&root.0);
        for kind in ["units", "weapons"] {
            let out = root.0.join("db").join(kind);
            std::fs::create_dir_all(&out).unwrap();
            for f in read_dir(&data().join("db").join(kind)).unwrap().into_iter().chain(extra(kind)) {
                std::fs::write(out.join(Path::new(&f.name).file_name().unwrap()), f.v.to_string()).unwrap();
            }
        }
        root
    }

    /// The drafts (db/drafts, pending the user's decision) stay out of the compile, and each compiles cleanly once
    /// approved as data-formats.md §11 says (moved to db/units or db/weapons, its "status" line deleted): numbers,
    /// ids, classes, kinds, weights and every figure's source checked; each weapon finds its own weapons.ibx section
    /// as `weapon_db.gd motion_for` looks it up (generation · 1000 + type, read by the ini parser); a unit's
    /// `radar_km` reaches its Objects row; each SAM's launch zone from rest (combat.gd fires from the unit's pose at
    /// speed 0) is its published range. A moved draft that keeps its status is refused.
    #[test]
    fn drafts_are_skipped_and_compile_once_approved() {
        let live = Db::read(&data()).unwrap();
        let approved = |kind: &str| -> Vec<File> {
            let mut drafts = read_dir(&data().join(DRAFTS).join(kind)).unwrap();
            assert!(!drafts.is_empty(), "no {kind} drafts");
            for f in &mut drafts {
                let status = f.v.as_object_mut().unwrap().remove("status");
                assert_eq!(status, Some(json!("pending the user's decision")), "{}", f.name);
                assert!(f.v["notes"].get("status").is_none(), "{}: a status note outlives the approval", f.name);
                let id = f.v["id"].as_str().unwrap();
                assert!(live.unit(id).is_err() && live.weapon(id).is_err(), "{id} is compiled");
            }
            drafts
        };
        let root = db_copy("drafts", approved);
        let db = Db::read(&root.0).unwrap();
        let (bdb, _, ibx_text) = compile_db(&db).unwrap();
        // weapon_db.gd motion_for: the section of type generation · 1000 + type.
        let ini = iaf_formats::ini::Ini::parse(ibx_text.as_bytes());
        let section = |code: i64| {
            ini.sections.iter().find(|s| s.entries.iter().any(|e| e.0 == "type" && e.1.parse() == Ok(code)))
        };
        for w in &db.weapons {
            let sub = KINDS.iter().find(|k| w.v["kind"] == k.0).unwrap().1;
            let s = section(int(w, "generation").unwrap() * 1000 + sub).unwrap_or_else(|| panic!("{}", w.name));
            for (k, v) in w.v["motion"].as_object().unwrap() {
                let got = s.entries.iter().find(|e| &e.0 == k).map(|e| e.1.parse::<f64>().unwrap());
                assert_eq!(got, v.as_f64(), "{}: motion.{k}", w.name);
            }
        }
        let row = |id: &str| bdb["objects"]["items"].as_array().unwrap().iter().find(|o| o["0x514"] == id).cloned();
        assert_eq!(row("s300-tel").unwrap()["radar_km"], json!(200.0));
        assert!(row("f16i").unwrap().get("radar_km").is_none());
        // missile.rs dlz from a still launcher at a still target straight ahead (the "burn" key: the zone travelled).
        for w in db.weapons.iter().filter(|w| w.v["kind"] == "radar_sam" || w.v["kind"] == "ir_sam") {
            let (m, km) = (&w.v["motion"], number(w, "range_km").unwrap());
            let f = |k: &str| m[k].as_f64().unwrap_or_else(|| panic!("{}: motion.{k}", w.name));
            let motion = iaf_avionics::missile::ChaseMotion {
                accel: f("_absAcceleration"),
                beta: f("_spiralAccelBeta"),
                spiral: 1000.0,
                t_co: f("_timeConstOrientation"),
                burn: f("burn"),
                chase: iaf_avionics::missile::Chase::from_type(f("_chaseType") as i64),
                high_angle_turn: false,
                release_time: 0.0,
                release_accel: 0.0,
                real: true,
                off_boresight: false,
                phys: None,
            };
            use iaf_avionics::{Vec3, missile};
            let site = missile::Launcher { pos: Vec3::ZERO, vel: Vec3::ZERO, fwd: Vec3::NORTH, up: Vec3::UP };
            let target = missile::Kinematics { pos: Vec3::new(0.0, km * 1e3, 0.0), vel: Vec3::ZERO };
            let zone = motion.dlz(&site, Some(&target)).max / 1e3;
            assert!((zone / km - 1.0).abs() < 0.02, "{}: zone {zone:.1} km against {km} km", w.name);
        }
        std::fs::copy(data().join(DRAFTS).join("units/tor-m1.json"), root.0.join("db/units/tor-m1.json")).unwrap();
        let e = Db::read(&root.0).err().unwrap();
        assert!(e.to_string().contains("status"), "{e}");
    }

    /// The enemy fighters' approved missiles (the R-73, the R-27R) and the F-15I's AIM-7M, whose figures are fitted the
    /// same way, fly the physical missile (docs/real-weapons.md §2.1) from their records' motion: their published Mach
    /// from Mach 0.9 12,000 m up, and their published range on the straight shot head on, both jets at Mach 0.9
    /// 12,000 m up (the AIM-120's rule).
    #[test]
    fn threat_missiles_fly_their_published_figures() {
        use iaf_avionics::missile::{Chase, ChaseMotion, Kinematics, Launcher, Physics};
        use iaf_avionics::{Vec3, missile};
        let db = Db::read(&data()).unwrap();
        let sound = f64::from(iaf_flight::atmosphere::air(12_000.0).sound);
        for (id, mach) in [("r-73", 2.5), ("r-27r", 4.5), ("aim-7m", 4.0)] {
            let w = db.weapon(id).unwrap();
            let m = &w.v["motion"];
            let f = |k: &str| m[k].as_f64().unwrap_or_else(|| panic!("{id}: motion.{k}"));
            let p = Physics {
                mass: f("_launchKg"),
                propellant: f("_propellantKg"),
                burn: f("_motorBurn"),
                thrust: f("_motorThrust"),
                diameter: f("_diameterM"),
                drag_scale: f("_dragScale"),
                max_time: f("_maxTime"),
                max_g: f("_maxG"),
                nav: f("_navConstant"),
                tvc: false,
                loft: false,
                divert: 0.0,
                thin_air: false,
            };
            assert_eq!(p.mass, number(w, "kg").unwrap(), "{id}: the launch mass is the record's");
            let s = 0.9 * sound;
            let mut top = 0.0f64;
            p.fly_straight(s, 0.0, 12_000.0, |_, _, v| {
                top = top.max(v);
                false
            });
            let motion = ChaseMotion {
                accel: f("_absAcceleration"),
                beta: f("_spiralAccelBeta"),
                spiral: 1000.0,
                t_co: f("_timeConstOrientation"),
                burn: f("burn"),
                chase: Chase::Proportional,
                high_angle_turn: false,
                release_time: 0.0,
                release_accel: 0.0,
                real: true,
                off_boresight: false,
                phys: Some(p),
            };
            let jet = Launcher { pos: Vec3::UP * 12_000.0, vel: Vec3::NORTH * s, fwd: Vec3::NORTH, up: Vec3::UP };
            let ahead = Kinematics { pos: Vec3::new(0.0, 300e3, 12_000.0), vel: Vec3::NORTH * -s };
            let km = number(w, "range_km").unwrap();
            let zone = missile::ChaseMotion::dlz(&motion, &jet, Some(&ahead)).max / 1e3;
            assert!((top / sound / mach - 1.0).abs() < 0.02, "{id}: Mach {:.2} against {mach}", top / sound);
            assert!((zone / km - 1.0).abs() < 0.02, "{id}: {zone:.1} km against {km}");
        }
    }

    /// A pylon store without a weight is refused (the gun, chaff and flare weigh nothing in their record).
    #[test]
    fn a_pylon_store_needs_its_weight() {
        let mut db = Db::read(&data()).unwrap();
        db.weapons.iter_mut().find(|w| w.v["id"] == "mk-84").unwrap().v["kg"] = json!(0);
        assert!(compile_db(&db).unwrap_err().to_string().contains("weight"));
    }

    /// Each flyable jet's gun rounds are its record's (station 9's count in the bdb), and a jet without one is refused.
    #[test]
    fn a_flyable_jet_needs_its_gun_rounds() {
        let mut db = Db::read(&data()).unwrap();
        let (bdb, _, _) = compile_db(&db).unwrap();
        let rounds = |id: &str| {
            let rows = bdb["objects"]["items"].as_array().unwrap();
            let row = rows.iter().find(|r| r[hex("unit", "id")] == id).unwrap();
            row["armament"]["hardpoints"][19].as_i64().unwrap()
        };
        assert_eq!((rounds("f16i"), rounds("f16d"), rounds("f35i")), (511, 511, 180));
        // The Adir's gun is its own 25 mm record, the others' the 20 mm.
        let gun = |id: &str| {
            let rows = bdb["objects"]["items"].as_array().unwrap();
            let n = &rows.iter().find(|r| r[hex("unit", "id")] == id).unwrap()["armament"]["hardpoints"][18];
            let w = bdb["weapons"]["items"].as_array().unwrap().iter().find(|w| w["0x1e"] == *n);
            w.unwrap()["0x708"].as_str().unwrap().to_string()
        };
        assert_eq!((gun("f35i"), gun("f16i")), ("25 MM".into(), "20 MM".into()));
        db.units.iter_mut().find(|u| u.v["id"] == "f16i").unwrap().v["loadout"] = json!({"chaff": 60, "flare": 60});
        assert!(compile_db(&db).unwrap_err().to_string().contains("gun rounds"));
    }

    /// The original's converters (`iaf-convert aircraft` / `objects`) skip the sim's object database.
    #[test]
    fn the_converters_skip_the_sims_bdb() {
        let dir = std::env::temp_dir().join(format!("iaf-sim-bdbs-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("default6_1.bdb.json"), "{}").unwrap();
        std::fs::write(dir.join("sim.bdb.json"), "{}").unwrap();
        let names: Vec<String> = crate::aircraft::read_bdbs(&dir).unwrap().into_iter().map(|b| b.0).collect();
        assert_eq!(names, ["default6_1"]);
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_runway_start_takes_the_end_its_number_names() {
        let bases = sim_bases::load(&data().join("airbases")).unwrap();
        let ramon = sim_bases::by_name(&bases, "Ramon").unwrap();
        // 07L/25R: 25R takes off toward the west-south-west, from the east end.
        let [x25, _, h] = runway_start(ramon, "25R").unwrap();
        assert!((h - 246.0).abs() < 3.0, "{h}");
        let [x07, _, h] = runway_start(ramon, "07L").unwrap();
        assert!((h - 66.0).abs() < 3.0, "{h}");
        assert!(x25 > x07 + 2000.0, "25R starts from the east end: {x25} vs {x07}");
        assert!(runway_start(ramon, "12").is_err());
    }

    /// A parking start without its own place stands on its base's spot for its unit, at the theatre's ground there.
    #[test]
    fn a_parking_start_takes_the_bases_spot() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let mut f = ramon(json!({}));
        for k in ["lat", "lon", "heading"] {
            f.v["start"].as_object_mut().unwrap().remove(k);
        }
        let m = compile_mission(&f, &db, &bases, &mut |_, _| Some(643.27)).unwrap();
        let e = &m["entities"]["items"][0];
        let spot = &sim_bases::by_name(&bases, "Ramon").unwrap().parking[0];
        assert_eq!(
            (e["0x2e4"].as_f64().unwrap(), e["0x2ee"].as_f64().unwrap()),
            (spot.at[0].round(), spot.at[1].round())
        );
        assert_eq!(e["0x302"].as_f64().unwrap(), spot.heading.round());
        assert_eq!(e["0x2f8"].as_f64().unwrap(), 643.3, "the ground's height");
        // The wingman on the unit's second spot.
        f.v["start"]["count"] = json!(2);
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        let id = &m["formations"]["items"][0]["members"][1]["0x41a"];
        let w = m["entities"]["items"].as_array().unwrap().iter().find(|e| &e["0x1e"] == id).unwrap();
        let spot = &sim_bases::by_name(&bases, "Ramon").unwrap().parking[1];
        assert_eq!(
            (w["0x2e4"].as_f64().unwrap(), w["0x2ee"].as_f64().unwrap(), w["0x302"].as_f64().unwrap()),
            (spot.at[0].round(), spot.at[1].round(), spot.heading.round())
        );
        f.v["start"]["unit"] = json!("f35i");
        assert!(
            compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap_err().to_string().contains("no parking spot")
        );
    }

    /// A four-ship (ai-plan.md F1): Kidon 1-1..1-4 on the unit's four spots in the base file's order, one formation, only
    /// the player's jet must survive; more jets than spots, or more than two away from the spots, are refused, and the
    /// 1998 mission editor's flight (no `wings`) stays a pair.
    #[test]
    fn a_four_ship_starts_on_the_units_spots() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let mut f = ramon(json!({}));
        f.v["start"]["count"] = json!(4);
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        let members = m["formations"]["items"][0]["members"].as_array().unwrap();
        assert_eq!(members.len(), 4);
        let spots = &sim_bases::by_name(&bases, "Ramon").unwrap().parking;
        for (k, mm) in members.iter().enumerate() {
            let e = m["entities"]["items"].as_array().unwrap().iter().find(|e| e["0x1e"] == mm["0x41a"]).unwrap();
            let name = format!("Player{}", "1".repeat(k + 1));
            assert_eq!((&e["0x2bc"], &mm["0x410"]), (&json!(name), &json!(name)));
            assert_eq!(
                (e["0x2e4"].as_f64().unwrap(), e["0x2ee"].as_f64().unwrap(), e["0x302"].as_f64().unwrap()),
                (spots[k].at[0].round(), spots[k].at[1].round(), spots[k].heading.round()),
                "Kidon 1-{}",
                k + 1
            );
        }
        let c = mission_edit::conditions(&m, &Value::Null);
        assert_eq!(c["keep_alive"], json!([{"id": 1, "name": "Player1"}]), "{c}");
        f.v["start"]["count"] = json!(5);
        assert!(compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap_err().to_string().contains("1 to 4"));
        let mut f = ramon(json!({}));
        (f.v["start"]["at"], f.v["start"]["runway"], f.v["start"]["count"]) = (json!("runway"), json!("25R"), json!(3));
        let m = compile_mission(&f, &db, &bases, &mut |_, _| None).unwrap();
        assert_eq!(mission_edit::spawned(&m).count(), 3, "a runway three-ship lines up in pairs");
        let spec = json!({"type": 1, "count": 4, "slot_x": 1000.0, "slot_y": 1000.0, "alt": 0.0, "heading": 0.0});
        let pair = mission_edit::set_flight(mission_edit::blank(skeleton()), 1, &spec);
        assert_eq!(mission_edit::spawned(&pair).count(), 2, "the mission editor's flight is a pair");
    }

    /// The training rules are checked: a training figure without a source, an unknown kind and an unknown goal are
    /// refused, and every take-off mission's runway is an end of its base's airbase file.
    /// A mission's lesson failures (modern-iaf/docs/training.md §15): a known failure the jet has, a known `on`.
    #[test]
    fn lesson_failures_are_checked() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let run = |f: &File| compile_mission(f, &db, &bases, &mut |_, _| None).map_err(|e| format!("{e:#}"));
        let good = json!([{"id": "engine_fire", "on": "takeoff_roll", "value": 100}, {"id": "hyd_b", "value": 300}]);
        assert!(run(&ramon(json!({"failures": good}))).is_ok());
        let e = run(&ramon(json!({"failures": [{"id": "bird_strike"}]}))).unwrap_err();
        assert!(e.contains("no failure \"bird_strike\""), "{e}");
        let e = run(&ramon(json!({"failures": [{"id": "flameout", "on": "landing"}]}))).unwrap_err();
        assert!(e.contains("not \"landing\""), "{e}");
        // The F-35I has no EPU and no F-16 hydraulic systems.
        let mut adir: Value =
            serde_json::from_str(&std::fs::read_to_string(data().join("missions/nevatim_startup.json")).unwrap())
                .unwrap();
        adir["failures"] = json!([{"id": "gen_epu"}]);
        let e = run(&File { name: "nevatim".into(), v: adir.clone() }).unwrap_err();
        assert!(e.contains("no_epu"), "{e}");
        adir["failures"] = json!([{"id": "gen_main"}, {"id": "engine_fire"}]);
        assert!(run(&File { name: "nevatim".into(), v: adir }).is_ok());
    }

    /// A lesson's aggressor round compiles into `sim.aggressor` (UTM, the grid heading, the weapons by name); an
    /// unknown set-up, unit, pylon or a figure without its source is refused.
    #[test]
    fn a_lessons_aggressor_is_compiled() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        let run = |f: &File| compile_mission(f, &db, &bases, &mut |_, _| None).map_err(|e| format!("{e:#}"));
        let a = json!({"unit": "f16i", "setups": ["bvr", "offensive"], "lat": 30.1, "lon": 34.8, "heading": 180,
            "arm": {"0": "aim-120"}, "sources": {"lat": "inferred", "lon": "inferred", "heading": "inferred"}});
        let m = run(&ramon(json!({"aggressor": a.clone()}))).unwrap();
        let g = &m["sim"]["aggressor"];
        let [x, y] = sim_bases::utm36n(34.8, 30.1);
        assert_eq!((&g["unit"], &g["setups"], &g["arm"]), (&json!("f16i"), &a["setups"], &json!({"0": "AIM-120"})));
        assert_eq!(g["at"], json!([x.round(), y.round()]));
        assert!((g["heading"].as_f64().unwrap() - 180.0).abs() < 2.0, "the grid heading near the true");
        for (k, v, why) in [
            ("setups", json!(["dogfight"]), "not offensive"),
            ("unit", json!("target_t72"), "no fighter"),
            ("arm", json!({"9": "aim-120"}), "no pylon index"),
            ("sources", json!({}), "has no source"),
        ] {
            let mut bad = a.clone();
            bad[k] = v;
            let e = run(&ramon(json!({"aggressor": bad}))).unwrap_err();
            assert!(e.contains(why), "{k}: {e}");
        }
    }

    #[test]
    fn training_rules_are_checked() {
        let (db, bases) = (Db::read(&data()).unwrap(), sim_bases::load(&data().join("airbases")).unwrap());
        assert!(compile_mission(&ramon(json!({})), &db, &bases, &mut |_, _| None).is_ok());
        let mut unsourced = ramon(json!({}));
        unsourced.v["sources"].as_object_mut().unwrap().remove("training.time_budget_s");
        let e = compile_mission(&unsourced, &db, &bases, &mut |_, _| None).unwrap_err().to_string();
        assert!(e.contains("\"training.time_budget_s\" has no source"), "{e}");
        let unknown =
            ramon(json!({"training": {"kind": "landing", "time_budget_s": 60, "end_hold_s": 5, "goals": []}}));
        let e = compile_mission(&unknown, &db, &bases, &mut |_, _| None).unwrap_err();
        assert!(format!("{e:#}").contains("\"kind\""), "{e:#}");
        let goal =
            ramon(json!({"training": {"kind": "startup", "time_budget_s": 60, "end_hold_s": 5, "goals": ["fps"]}}));
        let e = compile_mission(&goal, &db, &bases, &mut |_, _| None).unwrap_err();
        assert!(format!("{e:#}").contains("\"fps\" is no debrief item"), "{e:#}");
        // The briefing: the purpose in both languages, the explanation's paragraphs with known places and switches.
        let bad = |b: Value, want: &str| {
            let e = compile_mission(&ramon(json!({"briefing": b})), &db, &bases, &mut |_, _| None).unwrap_err();
            assert!(e.to_string().contains(want), "{e}");
        };
        let how = json!([{"en": "x", "he": "x"}]);
        bad(json!({"purpose": {"en": "x"}, "how": how}), "\"briefing.purpose\" needs \"he\"");
        bad(json!({"purpose": {"en": "x", "he": "x"}, "how": []}), "needs its paragraphs");
        let at = json!([{"en": "x", "he": "x", "at": "tower"}]);
        bad(json!({"purpose": {"en": "x", "he": "x"}, "how": at}), "\"at\" \"tower\"");
        let sw = json!([{"en": "x", "he": "x", "switches": ["flaps"]}]);
        bad(json!({"purpose": {"en": "x", "he": "x"}, "how": sw}), "switch \"flaps\"");
        let airbases: Vec<Value> = read_dir(&data().join("airbases")).unwrap().into_iter().map(|f| f.v).collect();
        for f in read_dir(&data().join("missions")).unwrap() {
            if let Some(r) = f.v["runway"].as_str() {
                let base = training::airbase_of(&f.v, &airbases).unwrap();
                training::runway(base, r).unwrap_or_else(|e| panic!("{}: {e}", f.name));
            }
        }
    }

    #[test]
    fn a_figure_without_a_source_is_refused() {
        let f = |v: Value| File { name: "t".into(), v };
        let ok = f(json!({"kg": 1, "sources": {"kg": "mk84"}, "footnotes": {"mk84": "x"}}));
        assert!(check_sources(&ok, &["kg"]).is_ok());
        assert!(check_sources(&f(json!({"kg": 1})), &["kg"]).is_err());
        assert!(check_sources(&f(json!({"kg": 1, "sources": {"kg": "nowhere"}})), &["kg"]).is_err());
        let star = f(json!({"motion": {"a": 1, "b": 2}, "sources": {"motion.a": "inferred"}}));
        assert!(check_sources(&star, &["motion.*"]).is_err());
    }

    #[test]
    fn every_hex_key_is_named_once() {
        let mut seen = HashSet::new();
        for (rec, name, key) in FIELDS {
            assert!(seen.insert((rec, name)) && key.starts_with("0x"), "{rec}.{name}");
        }
    }

    /// A temporary assets root, removed when dropped (also after a failed assert: the clips are ~3 MB).
    struct TempRoot(std::path::PathBuf);

    impl Drop for TempRoot {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn voices_he_casts_checked() {
        let v = |casts: Value| {
            let voices = json!({"a": {"gender": "m"}, "b": {"gender": "f"}, "i": {"gender": "f"}});
            let clips = json!([
                {"file": "x.ogg", "voice": "tower", "say_he": "x"},
                {"file": "y.ogg", "voice": "tower"},
                {"file": "z.ogg", "voice": "pilot", "role_he": "wingman", "say_he": "z"}
            ]);
            json!({"he": {"voices": voices, "instructor": "i", "casts": casts}, "clips": clips})
        };
        let he = compile_voices_he(&v(json!([{"tower": "a", "wingman": ["b"]}])), &[]).unwrap();
        assert_eq!(he.files, ["he/a/x.ogg", "he/b/z.ogg"], "z in its Hebrew role's voice");
        // The tower's English voice of the other gender: each English tower clip again in it, named in the json.
        let mut w = v(json!([{"tower": "a", "wingman": ["b"]}]));
        w["clips"][1]["say"] = json!("y");
        w["voices"] = json!({"tower": {"model": "m1", "other": {"model": "f1", "speed": 1.1, "gender": "f"}}});
        let he = compile_voices_he(&w, &[]).unwrap();
        assert_eq!(he.files, ["he/a/x.ogg", "he/b/z.ogg", "en/f1/y.ogg"]);
        let j: Value = serde_json::from_str(&he.json).unwrap();
        assert_eq!((&j["en"]["tower"]["f"], &j["genders"]["b"]), (&json!("f1"), &json!("f")));
        assert!(
            compile_voices_he(&v(json!([{"tower": "a", "wingman": ["i"]}])), &[]).is_err(),
            "the instructor's voice"
        );
        assert!(compile_voices_he(&v(json!([{"tower": "a", "wingman": ["a"]}])), &[]).is_err(), "men only");
        assert!(compile_voices_he(&v(json!([{"wingman": ["a", "b"]}])), &[]).is_err(), "no voice for the tower");
        let one_without = json!([{"tower": "a", "wingman": ["b"]}, {"tower": "b", "pilot": "a"}]);
        assert!(compile_voices_he(&v(one_without), &[]).is_err(), "a cast without the wingmen");
        // The instructor's clips: in the instructor's voice, the role "instructor", which no cast names.
        let he = compile_voices_he(&v(json!([{"tower": "a", "wingman": ["b"]}])), &["ins_x.ogg".into()]).unwrap();
        assert_eq!(he.files.last().unwrap(), "he/i/ins_x.ogg");
        let j: Value = serde_json::from_str(&he.json).unwrap();
        assert_eq!((&j["roles"]["ins_x.ogg"], &j["instructor"]), (&json!("instructor"), &json!("i")));
    }

    /// The instructor's Hebrew lines as said (sound.md §3.1): every English term read, whole words only.
    #[test]
    fn instructor_he_reads_every_term() {
        assert_eq!(replace_word("MASTER ARM ל-ARM, ARMED", "ARM", "ארם"), "MASTER ארם ל-ארם, ARMED");
        assert_eq!(replace_word("ה-INS, IN RNG", "IN", "אין"), "ה-INS, אין RNG");
        assert_eq!(
            joined_prefixes("ל-חמישה, כשה-גלייד-סלופ, דרום-מערב, ל-ON"),
            "לחמישה, כשהגלייד-סלופ, דרום-מערב, ל-ON"
        );
        let v = read_json(&data().join("sounds/voices.json")).unwrap();
        let said = instructor_he(&data(), &v).unwrap();
        assert_eq!(said.len(), instructor_files(&data()).unwrap().len());
        let one = |f: &str| said.iter().find(|c| c.file == f).map(|c| c.say_he.as_str()).unwrap();
        assert!(one("ins_pattern_overhead_taxi_0_25r.ogg").contains("שתיים חמש ימין"), "the runway said");
        assert!(said.iter().any(|c| c.say_he.contains("מאסטר ארם לארם")), "MASTER ARM, then ARM alone");
        // A line said otherwise to a woman: her clip under f/, its words read too.
        let c = said.iter().find(|c| c.file == "ins_navigation_steerpoints_lined_up_0.ogg").unwrap();
        assert!(c.say_he.starts_with("קח ") && c.say_he_f.as_deref().unwrap().starts_with("קחי "));
        assert!(c.say_he_f.as_deref().unwrap().contains("חמישה עשר אלף"), "her line's terms read");
        let files = instructor_files_he(&said);
        assert!(files.contains(&"f/ins_navigation_steerpoints_lined_up_0.ogg".to_string()));
        assert!(!files.contains(&"f/ins_ground_cockpit_intro_0.ogg".to_string()), "a line said alike: one clip");
    }

    /// `iaf-sim own`: every sound row's clip exists and parses as the game's format, every code the shared flight
    /// code plays has a row, every file it opens by name is there, the radio's templates name only particles with a
    /// clip, a stale clip is removed, the key table compiles to the records `key_table.gd` reads, one per source record
    /// (the 117 of docs/controls.md and Modern IAF's own, listed in modern-iaf/data/keys.json's "about"), and the gun
    /// art is there.
    #[test]
    fn own_sounds_and_keys_compile() {
        let root = TempRoot(std::env::temp_dir().join(format!("iaf-sim-own-{}", std::process::id())));
        let sounds = root.0.join(SOUNDS_DIR);
        std::fs::create_dir_all(&sounds).unwrap();
        std::fs::write(sounds.join("stale.ogg"), b"x").unwrap();
        own(&data(), &data().join("../.."), &root.0, &Stdout, &AtomicBool::new(false)).unwrap();
        assert_compact(&root.0);
        assert!(!sounds.join("stale.ogg").exists());
        // The Hebrew voices (sound.md §3.1): voices_he.json and the first cast's tower clip.
        let he: Value = serde_json::from_slice(&std::fs::read(sounds.join("voices_he.json")).unwrap()).unwrap();
        assert_eq!(he["roles"]["twr_kidon1.ogg"], "tower");
        assert!(sounds.join("he").join(he["casts"][0]["tower"].as_str().unwrap()).join("twr_kidon1.ogg").exists());
        // The instructor's: in the instructor's voice in every cast.
        assert_eq!(he["roles"]["ins_ground_cockpit_intro_1.ogg"], "instructor");
        assert!(
            sounds.join("he").join(he["instructor"].as_str().unwrap()).join("ins_ground_cockpit_intro_1.ogg").exists()
        );
        // The F-16's descriptor from our model: its hinges, stations and gun, the type, no original source.
        let f16: Value =
            serde_json::from_slice(&std::fs::read(root.0.join(PLANES_DIR).join("f16/aircraft.json")).unwrap()).unwrap();
        assert_eq!(
            (f16["type"].as_i64(), f16["fm_section"].as_str(), f16["source"].as_str()),
            (Some(100), Some("F-16"), Some(F16_GLB))
        );
        assert!(
            f16["parts"]["LdgF"]["axis"].is_array() && f16["stations"]["StationE"].is_array() && f16["gun"].is_array()
        );
        assert_eq!(f16["engines"]["pairs"], 1);
        // The MiG-29A's from our model: twin nozzles, its gear hinges, the type and the source.
        let mig: Value =
            serde_json::from_slice(&std::fs::read(root.0.join(PLANES_DIR).join("mig29a/aircraft.json")).unwrap())
                .unwrap();
        assert_eq!(
            (mig["type"].as_i64(), mig["fm_section"].as_str(), mig["source"].as_str()),
            (Some(1020), Some("MiG-29A"), Some(MIG29_GLB))
        );
        assert!(mig["parts"]["LdgL"]["axis"].is_array() && mig["engines"]["pairs"] == 2);
        // The Yak-130's, its own plane on its own model.
        let yak: Value =
            serde_json::from_slice(&std::fs::read(root.0.join(PLANES_DIR).join("yak130/aircraft.json")).unwrap())
                .unwrap();
        assert_eq!(
            (yak["type"].as_i64(), yak["fm_section"].as_str(), yak["source"].as_str()),
            (Some(1030), Some("Yak-130"), Some(YAK130_GLB))
        );
        assert!(yak["parts"]["LdgL"]["axis"].is_array() && yak["engines"]["pairs"] == 2);
        assert!(yak["parts"]["pilot"].is_object() && yak["parts"]["pilotB"].is_object(), "its two seats");
        assert_eq!(f16["stations"]["StationA"], json!(F16_SIM_STATIONS[0].1));
        assert_eq!(f16["lugs"]["StationC"], json!(F16_SIM_LUGS[0].1));
        assert_eq!(f16["pitch"]["StationC"], json!(-4.5));
        assert_eq!((&f16["roll"]["StationA"], &f16["roll"]["StationI"]), (&json!(90.0), &json!(-90.0)));
        assert_eq!(f16["pylons"]["StationE"], "PylonChinR");
        assert_eq!(
            (f16["pylons"]["StationJ"].as_str(), f16["lugs"]["StationJ"][0].as_f64()),
            (Some("PylonChinL"), Some(-0.66))
        );
        assert_eq!(
            (f16["stations"]["StationK"][2].as_f64(), f16["lugs"]["StationK"][1].as_f64()),
            (Some(1.034), Some(-1.01))
        );
        let clip = |f: &str| ogg_seconds(&std::fs::read(sounds.join(f.to_lowercase())).unwrap()).unwrap();
        let trx = std::fs::read_to_string(sounds.join("soundprop.trx")).unwrap();
        let rows: Vec<Vec<&str>> =
            trx.lines().filter(|l| !l.starts_with(';')).map(|l| l.split('\t').collect()).collect();
        for r in &rows {
            assert_eq!(r.len(), 14, "{r:?}");
            assert!(clip(r[13]) > 0.05, "{}", r[13]);
        }
        // The codes iaf-reborn/ plays by code (flight_sounds.gd, player_weapons.gd, player_damage.gd, rwr.gd, combat.gd,
        // damage_model.gd; SFX_AB_LIGHT and SFX_JFS in the sim only); BTY_MISS, BTY_OVER_G and BTY_SPIN have no row on
        // purpose (the F-16 VMS has no such voice).
        for key in [
            "SFX_LANDING/None",
            "SFX_START_ENGINE/None",
            "SFX_DRY_THRUST/None",
            "SFX_AFTERBURNER_THRUST/None",
            "SFX_AB_LIGHT/None",
            "SFX_START_ENGINE/F15",
            "SFX_DRY_THRUST/F15",
            "SFX_AFTERBURNER_THRUST/F15",
            "SFX_JFS/None",
            "SFX_BUTTON/None",
            "SFX_LANDING_GEAR/None",
            "SFX_FLAPS/None",
            "SFX_SPEED_BREAKES/None",
            "SFX_SPEED_BREAKES_LOOP/None",
            "SFX_AIRCRAFT_FIRED_WEAPON/OST_GUNBULLET",
            "SFX_ENTITY_FIRED_WEAPON/OST_GUNBULLET",
            "SFX_AIRCRAFT_FIRED_WEAPON/OST_RADARMISSILE",
            "SFX_AIRCRAFT_FIRED_WEAPON/OST_BOMB",
            "SFX_OBJECT_SPECIFIC/OST_HEATMISSILE",
            "SFX_OBJECT_SPECIFIC/OST_BOMB",
            "SFX_WEAPON_EXPLODED/OST_BOMB",
            "SFX_WEAPON_EXPLODED/OST_ROCKET",
            "SFX_WEAPON_EXPLODED/OST_GUNBULLET",
            "SFX_AIRCRAFT_FIRED_WEAPON/LAUNCH_RAIL",
            "SFX_AIRCRAFT_FIRED_WEAPON/LAUNCH_EJECT",
            "SFX_AIRCRAFT_FIRED_WEAPON/CHAFF",
            "SFX_ENTITY_FIRED_WEAPON/LAUNCH_RAIL",
            "SFX_ENTITY_FIRED_WEAPON/LAUNCH_EJECT",
            "SFX_ENTITY_FIRED_WEAPON/LAUNCH_COLD",
            "SFX_ENTITY_FIRED_WEAPON/LAUNCH_SHOULDER",
            "SFX_WEAPON_EXPLODED/BURST_LARGE",
            "SFX_WEAPON_EXPLODED/BURST_SMALL",
            "SFX_WEAPON_EXPLODED/BURST_SHELL",
            "SFX_WEAPON_HIT_TARGET/None",
            "SFX_SPLASH/None",
            "SFX_AIRCRAFT_EXPLODED/None",
            "SFX_AIRCRAFT_DAMAGED/DAMAGED_ELECTRICITY",
            "SFX_AIRCRAFT_DAMAGED/DAMAGED_GUN_BULLETS",
            "SFX_AIRCRAFT_DAMAGED/DAMAGED_MISSILE_HIT",
            "SFX_IR_SEEK/None",
            "SFX_IR_LOCK/None",
            "SFX_WARNING/WRN_MASTER",
            "SFX_WARNING/WRN_NEW_GUY",
            "SFX_WARNING/WRN_MISSILE_LAUNCH",
            "SFX_WARNING/WRN_AOA",
            "SFX_TOUCHDOWN/None",
            "SFX_SCREECH/None",
            "SFX_FIRE_EXTINGUISHER/None",
            "VOC_BBETTY/BTY_ALT",
            "VOC_BBETTY/BTY_PULL_UP",
            "VOC_BBETTY/BTY_CAUTION",
            "VOC_BBETTY/BTY_FIRE",
            "VOC_BBETTY/BTY_ENGINE",
            "VOC_BBETTY/BTY_FUEL",
            "VOC_WINGMAN/WINGMAN_EJECT_EJECT",
            "VOC_TARGET_SAY_FRIENDLY_HIT/None",
            "VOC_WINGMAN_SAY_FRIENDLY_HIT/None",
            "VOC_TOWER_SAY_FRIENDLY_HIT/None",
        ] {
            assert!(rows.iter().any(|r| format!("{}/{}", r[0], r[1]) == key), "no row {key}");
        }
        // The files the shared code opens by name: g_effects.gd (cock_g_02; cock_bty_over is silent on purpose),
        // terrain_view.gd (EndWorld) and radio.gd (KCH2, its phrase files).
        for f in ["cock_g_02.ogg", "EndWorld.ogg", "KCH2.ogg"] {
            assert!(clip(f) > 0.05, "{f}");
        }
        let particles = std::fs::read_to_string(sounds.join("phraseparticalsdata.trx")).unwrap();
        let keys_of: HashSet<&str> = particles
            .lines()
            .filter(|l| !l.starts_with(';'))
            .map(|l| {
                let c: Vec<&str> = l.split('\t').collect();
                // A Hebrew-only joined particle (voices.json he_only): its clip is under its role's Hebrew voices.
                let he_only = |r: &str| sounds.join("he").join(he["casts"][0][r].as_str().unwrap()).join(c[1]).exists();
                assert!(he_only("tower") || he_only("pilot") || clip(c[1]) > 0.0, "{l}");
                c[0]
            })
            .collect();
        // The Hebrew subtitles: one line per particle, the tower's words in Hebrew.
        let he = std::fs::read_to_string(sounds.join("phraseparticles_he.trx")).unwrap();
        let he_keys: HashSet<&str> =
            he.lines().filter(|l| !l.starts_with(';')).map(|l| l.split('\t').next().unwrap()).collect();
        assert_eq!(he_keys, keys_of, "a Hebrew line per particle");
        assert!(he.contains("TAKEOFF\tאישור המראה"), "{he}");
        let templates = std::fs::read_to_string(sounds.join("phrasetemplates.trx")).unwrap();
        for t in [
            "ACFT_TAXI_TO_RUNWAY",
            "ACFT_CLEAR_TO_LINEUP",
            "ACFT_CLEAR_TO_LINEUP_NW",
            "ACFT_HOLD_POS",
            "ACFT_CLEAR_TO_TAKEOFF",
            "ACFT_ROGER",
        ] {
            assert!(templates.lines().any(|l| l.starts_with(&format!("{t}\t"))), "no template {t}");
        }
        // radio.gd's arguments: the callsign, greeting and wind keys, every runway number, the letters.
        let numbers: Vec<String> = (1..=36).map(|n| n.to_string()).collect();
        let args = ["ALPHA_T", "MORNING", "AFTERNOON", "EVENING", "WI_KNOTS10", "WI_KNOTS15", "WI_KNOTS20", "RWY_L"];
        for k in args.iter().copied().chain(["RWY_R", "RWY_C", ","]).chain(numbers.iter().map(String::as_str)) {
            assert!(keys_of.contains(k), "no particle {k}");
        }
        // The joined clips (modern-iaf/docs/sound.md §3): each part a particle; the training missions' calls covered.
        for k in keys_of.iter().filter(|k| k.contains('+')) {
            assert!(k.split('+').all(|p| keys_of.contains(p)), "{k}");
        }
        for k in ["ALPHA_T+,+START", "ALPHA_T+,+MORNING+,+TAXI_RWY", "ALPHA_T+,+LINEUP_RWY", "26+RWY_L", "25+RWY_R"] {
            assert!(keys_of.contains(k), "no joined particle {k}");
        }
        // Every seat's calls whole (Kidon 1 to 8, radio.gd KIDONS): its callsign for the tower, pilot and AWACS;
        // the pilot's call to each tower; each tower call and its head before a runway.
        let towers = ["RAMON", "DAVID", "HATZERIM", "NEVATIM", "TELNOF"];
        let reqs = ["STARTUP", "TAXI", "LINEUP", "TAKEOFF", "LANDING"];
        let calls = ["START", "HOLD_POS", "GO_AROUND", "TAXI_PARK", "GEAR_NOT_DOWN", "LINEUP_RWY", "LAND_RWY"];
        let calls = calls.iter().chain(&["PROCEED_RWY", "ON_RWY", "NEGATIVE_HOLD", "NEGATIVE_HOLD+,+FIRST_LINEUP"]);
        for cs in ["ALPHA", "BRAVO", "CHARLIE", "DELTA", "ECHO", "FOXTROT", "HOTEL", "INDIA"] {
            let mut want: Vec<String> = ["T", "P", "R"].iter().map(|s| format!("{cs}_{s}")).collect();
            want.extend(towers.iter().flat_map(|t| reqs.map(|r| format!("{t}_TWR+,+{cs}_P+,+REQ_{r}"))));
            want.extend(calls.clone().map(|c| format!("{cs}_T+,+{c}")));
            want.extend(["MORNING", "AFTERNOON", "EVENING"].map(|g| format!("{cs}_T+,+{g}+,+TAXI_RWY")));
            for k in want {
                assert!(keys_of.contains(k.as_str()), "no particle {k}");
            }
        }
        let keys: Value = serde_json::from_str(&std::fs::read_to_string(root.0.join(KEYS_FILE)).unwrap()).unwrap();
        let recs = keys["records"].as_array().unwrap();
        let src: Value = serde_json::from_str(&std::fs::read_to_string(data().join("keys.json")).unwrap()).unwrap();
        let n = src["records"].as_array().unwrap().len();
        assert_eq!(recs.len(), n);
        for r in recs {
            let labelled = r["label"].as_str().is_some_and(|l| !l.is_empty());
            assert!(labelled || r["shown"] == false, "{r}");
            let dik = r["dik"].as_u64().unwrap();
            assert!(dik == 0 || keys["key_names"][dik.to_string()].is_string(), "{r}");
        }
        // Records 115 / 116 stay out of the "all keys" list (no label), as in the original (docs/controls.md §3).
        assert_eq!((recs[115]["label"].as_str(), recs[116]["label"].as_str()), (Some(""), Some("")));
        // Our gun art (gun_art): the flash white-hot at the muzzle (the centre), clear at the corners; no tracer art.
        let flash = image::open(root.0.join(ART_DIR).join("gunfire.tga")).unwrap().to_rgba8();
        assert!(flash.get_pixel(32, 66)[3] > 200 && flash.get_pixel(0, 0)[3] == 0);
        assert!(!root.0.join(ART_DIR).join("tracer.tga").exists());
        // Record 1 quits on Ctrl + Q (docs/controls.md §3).
        assert_eq!((recs[1]["dik"].as_u64(), recs[1]["modifiers"].as_u64()), (Some(0x10), Some(0x11)));
        // The laptop map: the rudder on Z / X (records 37 / 38), no numpad key (front-end.md §9.1).
        let lap: Value =
            serde_json::from_str(&std::fs::read_to_string(root.0.join(KEYS_LAPTOP_FILE)).unwrap()).unwrap();
        let lrecs = lap["records"].as_array().unwrap();
        assert_eq!((lrecs.len(), lrecs[37]["dik"].as_u64(), lrecs[38]["dik"].as_u64()), (n, Some(0x2c), Some(0x2d)));
        for r in lrecs {
            let dik = r["dik"].as_u64().unwrap();
            assert!(!matches!(dik, 0x37 | 0x47..=0x53 | 0x9c | 0xb5), "{r}");
        }
    }

    /// Two records on one key, or a shown record without a label, are refused.
    #[test]
    fn a_key_bound_twice_is_refused() {
        let rec = |i: usize, key: &str, en: &str, shown: bool| {
            json!({"index": i, "label": {"en": en, "he": en}, "key": key, "joystick": -1, "press": [1, 0, 0],
                "release": [0, 0, 0], "shown": shown})
        };
        assert!(
            compile_keys(&json!({"records": [rec(0, "Ctrl + Q", "a", true), rec(1, "Q", "b", true)]}), false).is_ok()
        );
        let twice = json!({"records": [rec(0, "Ctrl + Q", "a", true), rec(1, "Ctrl + Q", "b", true)]});
        assert!(compile_keys(&twice, false).is_err());
        assert!(compile_keys(&json!({"records": [rec(0, "Q", "", true)]}), false).is_err());
        assert!(compile_keys(&json!({"records": [rec(0, "Q", "", false)]}), false).is_ok());
        // The laptop column is checked the same way: its key may not be another record's.
        let mut lap = json!({"records": [rec(0, "Numpad 0", "a", true), rec(1, "Z", "b", true)]});
        lap["records"][0]["laptop"] = "Z".into();
        assert!(compile_keys(&lap, false).is_ok() && compile_keys(&lap, true).is_err());
    }

    /// Two modifiers on a key: their bits together, apart from the same key with one; three, or out of order, refused.
    #[test]
    fn two_modifiers_on_a_key() {
        let rec = |i: usize, key: &str| {
            json!({"index": i, "label": {"en": "a", "he": "a"}, "key": key, "joystick": -1, "press": [1, 0, 0],
                "release": [0, 0, 0], "shown": true})
        };
        let k = compile_keys(&json!({"records": [rec(0, "Ctrl + Shift + W"), rec(1, "Ctrl + W")]}), false).unwrap();
        let mods: Vec<u64> =
            k["records"].as_array().unwrap().iter().map(|r| r["modifiers"].as_u64().unwrap()).collect();
        assert_eq!(mods, [0x33, 0x11]);
        assert!(compile_keys(&json!({"records": [rec(0, "Ctrl + Shift + Alt + Q")]}), false).is_err());
        assert!(compile_keys(&json!({"records": [rec(0, "Shift + Ctrl + Q")]}), false).is_err());
        assert!(compile_keys(&json!({"records": [rec(0, "Ctrl + Win + Q")]}), false).is_err());
        assert!(compile_keys(&json!({"records": [rec(0, "Ctrl + Alt + F2")]}), false).is_err(), "a Linux console");
        assert!(compile_keys(&json!({"records": [rec(0, "Ctrl + Shift + 4")]}), false).is_err(), "a Mac screenshot");
    }

    /// Every command the Keys screen lists (a record with a group) can be pressed on a Mac laptop's keyboard, where
    /// the sim starts from the laptop map (the user, 2026-11-18, plays on one): its key there, or another listed
    /// record that sends the same command, is on that keyboard. It has no numpad, Insert, forward Delete, Home, End,
    /// Page Up or Page Down without Fn, and macOS takes F11 (Show Desktop).
    #[test]
    fn every_listed_command_has_a_key_on_a_mac_laptop() {
        const LACKS: &[&str] = &["Insert", "Delete", "Home", "End", "Page Up", "Page Down", "Decimal", "F11"];
        const LACKS_MORE: &[&str] = &["SysRQ", "Num Lock", "Scroll Lock", "Apps", "F13", "F14", "F15"];
        let src: Value = serde_json::from_str(&std::fs::read_to_string(data().join("keys.json")).unwrap()).unwrap();
        let listed: Vec<&Value> =
            src["records"].as_array().unwrap().iter().filter(|r| r.get("group").is_some()).collect();
        let on_mac = |r: &Value| {
            let key = r.get("laptop").unwrap_or(&r["key"]).as_str().unwrap();
            let cap = key.rsplit(" + ").next().unwrap();
            let lacks = cap.starts_with("Numpad") || LACKS.contains(&cap) || LACKS_MORE.contains(&cap);
            !(key.is_empty() || lacks || key.starts_with("Win + "))
        };
        let lost: Vec<&Value> = listed
            .iter()
            .filter(|r| !listed.iter().any(|o| o["press"] == r["press"] && on_mac(o)))
            .map(|r| &r["label"]["en"])
            .collect();
        assert!(!listed.iter().any(|r| r["press"][0] == 133), "the 1998 On-The-Fly menu has no items here");
        assert!(lost.is_empty(), "no key on a Mac laptop (give the record a \"laptop\" key): {lost:?}");
    }

    /// KEY_CODES holds exactly the scancodes key_table.gd's DIK_TO_KEY can press (a key it cannot press would compile
    /// and never fire).
    #[test]
    fn the_key_names_are_the_keys_the_reader_presses() {
        let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let gd = ["game", "shared", "iaf-reborn"]
            .iter()
            .find_map(|d| std::fs::read_to_string(repo.join(d).join("controls/key_table.gd")).ok())
            .expect("key_table.gd");
        let body = &gd[gd.find("const DIK_TO_KEY").unwrap()..];
        let body = &body[..body.find("\n}").unwrap()];
        let reader: BTreeSet<u32> = body
            .lines()
            .filter_map(|l| l.trim().strip_prefix("0x"))
            .map(|l| u32::from_str_radix(&l[..l.find(':').unwrap()], 16).unwrap())
            .collect();
        let ours: BTreeSet<u32> = KEY_CODES.iter().map(|c| c.1).collect();
        assert_eq!(ours, reader);
        assert_eq!(ours.len(), KEY_CODES.len(), "a scancode named twice");
    }

    #[test]
    fn a_clip_in_another_format_is_refused() {
        // One Ogg page holding the Vorbis identification header, and a last page with the granule position.
        let ogg = |ch: u8, rate: u32| {
            let mut b = b"OggS\0\x02".to_vec();
            b.extend([0u8; 20]);
            b.extend([1u8, 30]);
            b.extend(b"\x01vorbis\0\0\0\0");
            b.push(ch);
            b.extend(rate.to_le_bytes());
            b.extend([0u8; 15]);
            b.extend(b"OggS\0\x04");
            b.extend(22050u64.to_le_bytes());
            b.extend([0u8; 12]);
            b
        };
        assert_eq!(ogg_seconds(&ogg(1, 22050)).unwrap(), 1.0);
        assert!(ogg_seconds(&ogg(2, 22050)).is_err());
        assert!(ogg_seconds(&ogg(1, 44100)).is_err());
        assert!(ogg_seconds(b"RIFF\0\0\0\0WAVE").is_err());
    }

    /// Every airbase layout (`airbases/*.json`, modern-iaf/docs/airbases.md) parses, and every runway has two ends
    /// with a place and a heading, and a width; every source names a footnote of the file, "inferred" or "open".
    #[test]
    fn every_airbase_has_runways_with_two_ends_and_a_width() {
        let files = read_dir(&data().join("airbases")).unwrap();
        for f in &files {
            let (base, name) = (&f.v, &f.name);
            let runways = base["runways"].as_array().unwrap();
            assert!(!runways.is_empty(), "{name}: no runway");
            for r in runways {
                let ends = r["ends"].as_array().unwrap();
                assert_eq!(ends.len(), 2, "{name} {}: two ends", r["designator"]);
                for e in ends {
                    for k in ["lat", "lon", "heading"] {
                        assert!(e[k].is_f64(), "{name} {}: end without {k}", e["designator"]);
                    }
                }
                assert!(r["width_m"].as_f64().is_some_and(|w| w > 0.0), "{name} {}: no width", r["designator"]);
            }
            // Every source, at any depth: one name or several joined by commas (§1).
            let notes = base["footnotes"].as_object().unwrap();
            let mut stack = vec![base];
            while let Some(v) = stack.pop() {
                match v {
                    Value::Object(m) => {
                        for (k, v) in m {
                            let given = match (k.as_str(), v) {
                                ("source", Value::String(s)) => vec![s.as_str()],
                                ("sources", Value::Object(s)) => s.values().filter_map(Value::as_str).collect(),
                                _ => vec![],
                            };
                            for n in given.iter().flat_map(|g| g.split(',')).map(str::trim) {
                                assert!(["inferred", "open"].contains(&n) || notes.contains_key(n), "{name}: {n}");
                            }
                            stack.push(v);
                        }
                    }
                    Value::Array(a) => stack.extend(a),
                    _ => {}
                }
            }
        }
        assert_eq!(files.len(), 5, "Ramon, Hatzerim, Nevatim, Ramat David, Tel Nof");
    }

    #[test]
    fn moves_the_old_converted_folder_once() {
        let a = std::env::temp_dir().join(format!("iaf-sim-move-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&a);
        std::fs::create_dir_all(a.join("converted/iaf-2026/missions")).unwrap();
        std::fs::write(a.join("converted/iaf-2026/missions/missionlist.json"), "[]").unwrap();
        std::fs::write(a.join("converted/iaf-2026/sim-db.stamp"), "iaf-setup 1\ninput iaf-2026/data/db/a.json 2 0\n")
            .unwrap();
        assert!(move_old_converted(&a).unwrap(), "moved");
        let stamp = std::fs::read_to_string(a.join("converted/modern-iaf/sim-db.stamp")).unwrap();
        assert_eq!(stamp, "iaf-setup 1\ninput modern-iaf/data/db/a.json 2 0\n");
        assert!(!a.join("converted/iaf-2026").exists());
        assert_eq!(std::fs::read_to_string(a.join("converted/modern-iaf/missions/missionlist.json")).unwrap(), "[]");
        assert!(!move_old_converted(&a).unwrap(), "only once");
        // Both present: the new one is kept and the old one left alone.
        std::fs::create_dir_all(a.join("converted/iaf-2026")).unwrap();
        assert!(!move_old_converted(&a).unwrap());
        assert!(a.join("converted/iaf-2026").is_dir() && a.join("converted/modern-iaf/missions").is_dir());
        std::fs::remove_dir_all(&a).unwrap();
    }
}
