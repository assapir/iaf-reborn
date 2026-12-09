//! The computer's facts for the start events (modern-iaf/docs/telemetry-plan.md §2.2, §2.6): the OS's name and
//! version, the cores, the RAM, the free disk, the graphics card's memory, all read here (the `sysinfo` crate), so the
//! game and the command-line setup send the same values; and the cleaning of what Godot reports about the graphics
//! card and the monitors, each field fitted to the schema or left out.

use serde_json::{Map, Value, json};
use std::path::Path;

/// `os` and `os_ver` (§2.2): `ubuntu` `24.04`, `windows` `11 24H2`, `macos` `15.2`, `arch linux` `rolling 6.14`.
pub fn os() -> (String, String) {
    let name = sysinfo::System::name().unwrap_or_default();
    let version = sysinfo::System::os_version().unwrap_or_default();
    let kernel = sysinfo::System::kernel_version().unwrap_or_default();
    os_of(std::env::consts::OS, &name, &version, &kernel)
}

/// `os()` from the system's raw values: `family` std's OS name, `name` the distribution's, `version` its version (none
/// for a rolling one), `kernel` the kernel's version (Windows: the build number).
pub fn os_of(family: &str, name: &str, version: &str, kernel: &str) -> (String, String) {
    match family {
        "windows" => ("windows".into(), windows_release(kernel)),
        "macos" => ("macos".into(), word(version, 32)),
        _ => {
            let os = word(&name.to_lowercase(), 32);
            let os = if os.is_empty() { family.to_owned() } else { os };
            let v = word(version, 32);
            if v.is_empty() || v == "rolling" {
                let mm: Vec<&str> =
                    kernel.split(|c: char| !c.is_ascii_digit()).filter(|s| !s.is_empty()).take(2).collect();
                (os, if mm.len() == 2 { format!("rolling {}.{}", mm[0], mm[1]) } else { "rolling".into() })
            } else {
                (os, v)
            }
        }
    }
}

/// Windows' release name for its build number (`26100` → `11 24H2`); another build as `10.0.<build>`.
pub fn windows_release(build: &str) -> String {
    let b: u32 = build.trim().rsplit('.').next().and_then(|s| s.parse().ok()).unwrap_or(0);
    let name = match b {
        26200.. => "11 25H2",
        26100.. => "11 24H2",
        22631.. => "11 23H2",
        22621.. => "11 22H2",
        22000.. => "11 21H2",
        19045.. => "10 22H2",
        19044.. => "10 21H2",
        _ => return if b > 0 { format!("10.0.{b}") } else { "10".into() },
    };
    name.into()
}

/// `os_ver`'s and `os`'s characters: ASCII letters, digits, space, `.`, `_`, `-`, at most `max`, starting with a
/// letter or digit.
fn word(s: &str, max: usize) -> String {
    let s: String = s.trim().chars().filter(|c| c.is_ascii_alphanumeric() || " ._-".contains(*c)).take(max).collect();
    s.trim_start_matches(|c: char| !c.is_ascii_alphanumeric()).trim_end().to_owned()
}

/// The logical cores and the RAM in whole GB.
pub fn cpu_ram() -> (u64, u64) {
    let cores = std::thread::available_parallelism().map_or(1, |n| n.get() as u64);
    let ram = sysinfo::System::new().map_or(0, |mut s| {
        s.refresh_memory();
        s.total_memory()
    });
    (cores, (ram as f64 / 1_073_741_824.0).round() as u64)
}

/// The free space in whole GB on the disk holding `dir` (the longest mount point it is under); 0 when unknown.
pub fn disk_gb(dir: &Path) -> u64 {
    // Windows' canonical form (`\\?\D:\…`) matches no mount point: the plain absolute path there.
    let full = if cfg!(windows) { std::path::absolute(dir).ok() } else { dir.canonicalize().ok() };
    let dir = full.unwrap_or_else(|| dir.to_path_buf());
    let Ok(disks) = sysinfo::Disks::new_with_refreshed_list() else { return 0 };
    disks
        .iter()
        .filter(|d| dir.starts_with(d.mount_point()))
        .max_by_key(|d| d.mount_point().as_os_str().len())
        .map_or(0, |d| d.available_space() / 1_000_000_000)
}

/// True while process `pid`, started by `since` (seconds since 1970), runs: the unclean-exit mark of a second game
/// running (lib.rs). A process of that id started later is another one (the id reused).
pub fn alive(pid: u32, since: i64) -> bool {
    let p = sysinfo::Pid::from_u32(pid);
    sysinfo::System::new().is_ok_and(|mut s| {
        s.refresh_processes(sysinfo::ProcessesToUpdate::Some(&[p]), true);
        s.process(p).is_some_and(|pr| pr.start_time() as i64 <= since + 5)
    })
}

/// The graphics card's own memory in MB (§10): Windows' adapters in the registry, Linux's driver file
/// (`mem_info_vram_total`, amdgpu); the largest card. None elsewhere, and for a card that does not report it.
pub fn vram_mb() -> Option<u64> {
    #[cfg(target_os = "linux")]
    {
        let cards = std::fs::read_dir("/sys/class/drm").ok()?;
        cards
            .filter_map(|e| std::fs::read_to_string(e.ok()?.path().join("device/mem_info_vram_total")).ok())
            .filter_map(|s| s.trim().parse::<u64>().ok())
            .max()
            .map(|b| b / 1_048_576)
            .filter(|&m| m > 0)
    }
    #[cfg(windows)]
    {
        windows_vram()
    }
    #[cfg(not(any(target_os = "linux", windows)))]
    {
        None
    }
}

/// The display adapters' `HardwareInformation.qwMemorySize` (the driver's dedicated memory, the value Windows' own
/// display settings show), the largest.
#[cfg(windows)]
fn windows_vram() -> Option<u64> {
    use windows_sys::Win32::System::Registry::{HKEY_LOCAL_MACHINE, RRF_RT_REG_QWORD, RegGetValueW};
    let wide = |s: &str| s.encode_utf16().chain(Some(0)).collect::<Vec<u16>>();
    let value = wide("HardwareInformation.qwMemorySize");
    (0..8)
        .filter_map(|i| {
            let key = wide(&format!(
                r"SYSTEM\CurrentControlSet\Control\Class\{{4d36e968-e325-11ce-bfc1-08002be10318}}\{i:04}"
            ));
            let mut v: u64 = 0;
            let mut n = 8u32;
            // SAFETY: the key and value names are NUL-terminated, `v` holds the 8 bytes `n` names.
            let r = unsafe {
                RegGetValueW(
                    HKEY_LOCAL_MACHINE,
                    key.as_ptr(),
                    value.as_ptr(),
                    RRF_RT_REG_QWORD,
                    std::ptr::null_mut(),
                    (&mut v as *mut u64).cast(),
                    &mut n,
                )
            };
            (r == 0).then_some(v / 1_048_576)
        })
        .max()
        .filter(|&m| m > 0)
}

/// What Godot says of the graphics card and the screens (the game's start, §2.2), as the bridge reads it.
#[derive(Default, Debug, Clone)]
pub struct Graphics {
    pub adapter: String,
    pub vendor: String,
    /// RenderingDevice.DeviceType: 0 other, 1 integrated, 2 discrete, 3 virtual, 4 CPU.
    pub device_type: i64,
    pub driver: Vec<String>,
    /// The rendering driver's name (`vulkan`, `d3d12`, `metal`, `opengl3`…).
    pub api: String,
    pub api_version: String,
    pub method: String,
    /// Per monitor: width, height, refresh rate (-1 unknown), scale, the game window on it.
    pub monitors: Vec<(i64, i64, f64, f64, bool)>,
}

/// The game's start event (§2.2), every field cleaned to the schema; an optional one that does not fit is left out.
pub fn start_event(build: &str, version: &str, lang: &str, ui_scale: f64, g: &Graphics) -> Value {
    start_event_of(build, version, lang, ui_scale, g, &Machine::this())
}

/// The computer's own facts of a start event.
pub struct Machine {
    pub os: (String, String),
    pub cores: u64,
    pub ram_gb: u64,
    pub vram_mb: Option<u64>,
}

impl Machine {
    pub fn this() -> Machine {
        let (cores, ram_gb) = cpu_ram();
        Machine { os: os(), cores, ram_gb, vram_mb: vram_mb() }
    }
}

fn start_event_of(build: &str, version: &str, lang: &str, ui_scale: f64, g: &Graphics, m: &Machine) -> Value {
    let (os, (cores, ram), vram) = (&m.os, (m.cores, m.ram_gb), m.vram_mb);
    let v = g.vendor.to_lowercase();
    let vendor = ["intel", "nvidia", "amd", "apple", "qualcomm", "arm", "microsoft"]
        .into_iter()
        .find(|n| v.contains(n) || (*n == "amd" && (v.contains("ati ") || v.contains("advanced micro"))))
        .unwrap_or("other");
    let kind = match g.device_type {
        1 => "integrated",
        2 => "discrete",
        3 => "virtual",
        4 => "cpu",
        _ => "other",
    };
    let api = match g.api.as_str() {
        a if a.starts_with("opengl") => "opengl",
        "d3d12" => "d3d12",
        "metal" => "metal",
        _ => "vulkan",
    };
    let renderer = match g.method.as_str() {
        m @ ("mobile" | "gl_compatibility") => m,
        _ => "forward_plus",
    };
    let api_ver: String =
        g.api_version.trim().chars().take_while(|c| c.is_ascii_digit() || *c == '.').take(20).collect();
    let mut mon: Vec<Value> = g
        .monitors
        .iter()
        .filter(|m| m.0 > 0 && m.1 > 0)
        .take(16)
        .map(|&(w, h, hz, sc, on)| {
            let mut m = json!({"w": w.min(32768), "h": h.min(32768), "sc": sc.clamp(0.25, 8.0), "on": on});
            if hz >= 1.0 {
                m["hz"] = json!((hz.round() as i64).min(1000));
            }
            m
        })
        .collect();
    if mon.is_empty() {
        mon.push(json!({"w": 1, "h": 1, "sc": 1.0, "on": true}));
    }
    let mut e = Map::new();
    e.insert("t".into(), json!("start"));
    e.insert("build".into(), json!(build));
    e.insert("version".into(), json!(version));
    e.insert("os".into(), json!(os.0));
    e.insert("os_ver".into(), json!(os.1));
    e.insert("lang".into(), json!(if lang == "he" { "he" } else { "en" }));
    e.insert("cpu_cores".into(), json!(cores.clamp(1, 4096)));
    e.insert("ram_gb".into(), json!(ram.min(65536)));
    e.insert("gpu".into(), json!(printable(&g.adapter, 128).unwrap_or_else(|| "unknown".into())));
    e.insert("gpu_vendor".into(), json!(vendor));
    e.insert("gpu_type".into(), json!(kind));
    if let Some(d) =
        printable(&g.driver.iter().map(|s| s.trim()).filter(|s| !s.is_empty()).collect::<Vec<_>>().join(" "), 64)
    {
        e.insert("gpu_driver".into(), json!(d));
    }
    e.insert("api".into(), json!(api));
    e.insert("api_ver".into(), json!(if api_ver.is_empty() { "0".into() } else { api_ver }));
    e.insert("renderer".into(), json!(renderer));
    if let Some(m) = vram {
        e.insert("vram_mb".into(), json!(m.min(1_048_576)));
    }
    e.insert("mon".into(), Value::Array(mon));
    e.insert("ui_scale".into(), json!(ui_scale.clamp(0.25, 8.0)));
    Value::Object(e)
}

/// `s` with the schema's characters only (ASCII letters, digits, space and `()._+/,-`), starting with a letter or
/// digit, runs of spaces as one, at most `max` characters; None when nothing is left.
fn printable(s: &str, max: usize) -> Option<String> {
    let s: String = s.chars().filter(|c| c.is_ascii_alphanumeric() || " ()._+/,-".contains(*c)).collect();
    let s = s.trim_start_matches(|c: char| !c.is_ascii_alphanumeric());
    let s: String = s.split_whitespace().collect::<Vec<_>>().join(" ").chars().take(max).collect();
    (!s.is_empty()).then_some(s)
}

/// The setup start (§2.6): the same system fields as the game's start, and the free disk where the data goes.
pub fn setup_start_event(build: &str, version: &str, assets: &Path) -> Value {
    let (os, os_ver) = os();
    let (cores, ram) = cpu_ram();
    json!({"t": "setup_start", "build": build, "version": version, "os": os, "os_ver": os_ver,
        "cpu_cores": cores.clamp(1, 4096), "ram_gb": ram.min(65536), "disk_gb": disk_gb(assets).min(1_048_576)})
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::events::check;

    fn stamped(mut e: Value) -> Value {
        e["ts"] = json!("2026-12-09T10:00Z");
        e["channel"] = json!("local");
        e
    }

    #[test]
    fn os_names() {
        assert_eq!(os_of("linux", "Ubuntu", "24.04", "6.8.0-45-generic"), ("ubuntu".into(), "24.04".into()));
        assert_eq!(os_of("linux", "Arch Linux", "", "6.17.9-arch1-1"), ("arch linux".into(), "rolling 6.17".into()));
        assert_eq!(os_of("linux", "Arch Linux", "rolling", "x"), ("arch linux".into(), "rolling".into()));
        assert_eq!(os_of("linux", "Debian GNU/Linux", "12", "6.1").0, "debian gnulinux");
        assert_eq!(os_of("windows", "Windows", "11 (26100)", "26100"), ("windows".into(), "11 24H2".into()));
        assert_eq!(os_of("windows", "", "", "19045").1, "10 22H2");
        assert_eq!(os_of("windows", "", "", "17763").1, "10.0.17763");
        assert_eq!(os_of("macos", "Darwin", "15.2", "24.2.0"), ("macos".into(), "15.2".into()));
        let (os, ver) = os();
        eprintln!("this computer: {os} / {ver}, {:?} cores / GB, vram {:?} MB", cpu_ram(), vram_mb());
        assert!(!os.is_empty() && !ver.is_empty(), "this computer: {os} {ver}");
    }

    #[test]
    fn start_passes_the_schema_with_odd_input() {
        let g = Graphics {
            adapter: "(Intel(R) Iris(R) Xe Graphics: ünïcode #1)".into(),
            vendor: "Intel".into(),
            device_type: 1,
            driver: vec!["i915".into(), "".into()],
            api: "opengl3".into(),
            api_version: "4.6 (Core Profile) Mesa 24.1".into(),
            method: "gl_compatibility".into(),
            monitors: vec![(1920, 1080, 59.94, 1.0, true), (2560, 1440, -1.0, 9.0, false), (0, 0, 60.0, 1.0, false)],
        };
        let e = stamped(start_event_of(
            "cfd7ec58",
            "dev",
            "he",
            1.0,
            &g,
            &Machine { os: ("arch linux".into(), "rolling 6.17".into()), cores: 8, ram_gb: 16, vram_mb: Some(2048) },
        ));
        check(&e).unwrap();
        assert_eq!(e["gpu_driver"], "i915");
        assert_eq!(e["api"], "opengl");
        assert_eq!(e["api_ver"], "4.6");
        assert_eq!(e["mon"].as_array().unwrap().len(), 2);
        assert!(e["mon"][1].get("hz").is_none());
        // Headless: nothing reported.
        let e = stamped(start_event_of(
            "cfd7ec58",
            "dev",
            "en",
            0.0,
            &Graphics::default(),
            &Machine { vram_mb: None, ..Machine::this() },
        ));
        check(&e).unwrap();
        assert!(e.get("gpu_driver").is_none() && e.get("vram_mb").is_none());
        check(&stamped(start_event("cfd7ec58", "dev", "en", 1.0, &g))).unwrap();
    }

    #[test]
    fn setup_start_passes_the_schema() {
        let e = stamped(setup_start_event("cfd7ec58", "0.2.0-nightly.20261207+cfd7ec58", Path::new(".")));
        check(&e).unwrap();
        assert!(e["disk_gb"].as_u64().unwrap() > 0, "{e}");
    }
}
