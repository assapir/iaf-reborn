//! The converters' sources, one fingerprint per file (`$OUT_DIR/sources.rs`: `SOURCES`, path and FNV-1a hash). A
//! step's stamp holds the fingerprints of the files that decide its output (`stamp::STEP_SOURCES`), so new code in
//! one converter redoes only its steps. A Rust file's comment lines and `mod x;` lines are left out of its hash (they
//! change no output). `Cargo.lock:<crate>` is a crate's locked version(s).

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

fn walk(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(rd) = std::fs::read_dir(dir) else { return };
    for e in rd.flatten() {
        let p = e.path();
        if p.is_dir() { walk(&p, out) } else { out.push(p) }
    }
}

fn fnv(bytes: impl IntoIterator<Item = u8>) -> u64 {
    bytes.into_iter().fold(0xcbf29ce484222325, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3))
}

/// The bytes that decide what `f` does: a Rust file without its comment and module-declaration lines.
fn content(f: &Path) -> Vec<u8> {
    let bytes = std::fs::read(f).unwrap_or_default();
    if f.extension().is_none_or(|e| e != "rs") {
        return bytes;
    }
    let text = String::from_utf8_lossy(&bytes);
    let dropped = |l: &str| {
        let l = l.trim();
        let m = l.strip_prefix("pub ").unwrap_or(l);
        l.starts_with("//")
            || m.strip_prefix("mod ")
                .and_then(|m| m.strip_suffix(';'))
                .is_some_and(|m| m.chars().all(|c| c == '_' || c.is_alphanumeric()))
    };
    text.lines().filter(|l| !dropped(l)).flat_map(|l| l.bytes().chain(*b"\n")).collect()
}

fn main() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let parts = [
        "crates/iaf-tools/src",
        "crates/iaf-tools/data",
        "crates/iaf-formats/src",
        "crates/iaf-setup/src",
        // The Ra'am's pods, built into its model (raam.rs `PODS`).
        "shared/extra/models/stores/lantirn.glb",
        "shared/extra/models/stores/litening.glb",
        // The Ra'am's and the Baz's tail numbers, copied beside the models setup makes (raam.rs).
        "shared/extra/planes/f15i/f15i.tail.json",
        "shared/extra/planes/f15c/f15c.tail.json",
        // What the compilers take from the game's own crates (stamp.rs: the station table, the map frame, ...).
        "crates/iaf-ai/src",
        "crates/iaf-avionics/src",
        "crates/iaf-flight/src",
        // The training course built into iaf-tools (course.rs).
        "modern-iaf/data/training/course.json",
        "modern-iaf/data/training/lessons/ground.json",
        "modern-iaf/data/training/lessons/pattern.json",
        "modern-iaf/data/training/lessons/navigation.json",
        "modern-iaf/data/training/lessons/formation.json",
        "modern-iaf/data/training/lessons/control.json",
        "modern-iaf/data/training/lessons/air_to_air.json",
        "modern-iaf/data/training/lessons/ground_attack.json",
        "modern-iaf/data/training/lessons/threats.json",
        // The check rides' missions built into course.rs (CHECK_MISSIONS).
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
        "tools/install-launcher.sh",
        "tools/windows/install-launcher.ps1",
    ];
    let mut files = Vec::new();
    for p in parts {
        let p = root.join(p);
        println!("cargo:rerun-if-changed={}", p.display());
        let n = files.len();
        if p.is_dir() {
            walk(&p, &mut files)
        } else if p.is_file() {
            files.push(p.clone())
        }
        // A missing source would hash as nothing and every step's code fingerprint would stop following the code
        // (2026-11-16: a shared target's run in a worktree being removed wrote an empty SOURCES, one stamp for all).
        assert!(files.len() > n, "build.rs: no source at {}", p.display());
    }
    files.sort();
    let mut out = String::from("pub(crate) const SOURCES: &[(&str, u64)] = &[\n");
    for f in &files {
        let rel = f.strip_prefix(&root).unwrap_or(f).to_string_lossy().replace('\\', "/");
        out += &format!("    ({rel:?}, 0x{:016x}),\n", fnv(content(f)));
    }
    // Cargo.lock: each crate's versions.
    let lock = root.join("Cargo.lock");
    println!("cargo:rerun-if-changed={}", lock.display());
    let mut crates: BTreeMap<String, String> = BTreeMap::new();
    let mut name = None;
    for l in std::fs::read_to_string(&lock).unwrap_or_default().lines() {
        if let Some(n) = l.strip_prefix("name = ") {
            name = Some(n.trim_matches('"').to_string());
        } else if let (Some(v), Some(n)) = (l.strip_prefix("version = "), name.take()) {
            *crates.entry(n).or_default() += &format!("{v} ");
        }
    }
    for (n, v) in &crates {
        out += &format!("    (\"Cargo.lock:{n}\", 0x{:016x}),\n", fnv(v.bytes()));
    }
    out += "];\n";
    std::fs::write(PathBuf::from(std::env::var("OUT_DIR").unwrap()).join("sources.rs"), out).unwrap();
}
