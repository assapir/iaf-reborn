//! Modern IAF's telemetry, the game side (modern-iaf/docs/telemetry-plan.md §6): the player's two answers (usage
//! data, crash reports), the install id, the spool of events waiting to be sent and the sender.
//!
//! Everything lives in one folder the caller names (the game: `user://telemetry`): `state.json` (the answers, the id
//! and its month, the last batch sent) and `spool.jsonl` (one event per line). Events are kept while a group is
//! unanswered, dropped once it is "Don't send", and sent once it is "Send". Nothing is sent in a test run
//! (`test_run`) or with an empty `IAF_TELEMETRY_URL` (`endpoint`).

pub mod alone;
pub mod collect;
pub mod events;
pub mod system;

use serde_json::{Value, json};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

/// The format's version, the envelope's `v` (§5.8).
pub const FORMAT: u64 = 1;
pub const GAME: &str = "modern-iaf";
/// The largest body the server takes (§5.2).
pub const BATCH_MAX: usize = 16 * 1024;
/// The spool's cap: past it the oldest events are dropped (§6).
pub const SPOOL_MAX: usize = 256 * 1024;
/// The sender's pause between two sends (§6).
pub const SEND_EVERY: Duration = Duration::from_secs(600);
/// The install id is made again after this many months (§2.1, the CNIL's limit).
const ID_MONTHS: i64 = 13;
/// The event types of the Crash reports group; every other type is Usage data.
const CRASH_TYPES: &[&str] = &["crash"];
/// The spool line of a deletion request (§4.4): `{"t":"delete","id":…}`, sent to `/v1/delete`, never shown as an event.
const DELETE: &str = "delete";

/// Serialises every read-modify-write of the folder's files (the game thread's records, the sender, the panic hook).
static FILES: Mutex<()> = Mutex::new(());

/// The two things the player answers (§3.5).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Group {
    Usage,
    Crash,
}

impl Group {
    fn key(self) -> &'static str {
        match self {
            Group::Usage => "usage",
            Group::Crash => "crash",
        }
    }

    /// The group of an event (None: a deletion request).
    pub fn of(event: &Value) -> Option<Group> {
        match event["t"].as_str() {
            Some(DELETE) => None,
            Some(t) if CRASH_TYPES.contains(&t) => Some(Group::Crash),
            _ => Some(Group::Usage),
        }
    }
}

/// `nightly`, `release` or `local` for the game's version string (docs/release.md §3: `dev` in a checkout). Only the
/// two forms tools/release/bundle.sh writes count as a build of ours: `<x.y.z>-nightly.<stamp>` and a release's
/// `[v]x.y.z`; anything else is `local`.
pub fn channel_of(version: &str) -> &'static str {
    let semver = |v: &str| {
        let parts: Vec<&str> = v.strip_prefix('v').unwrap_or(v).split('.').collect();
        parts.len() == 3 && parts.iter().all(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit()))
    };
    match version.split_once("-nightly.") {
        Some((base, stamp)) if semver(base) && !stamp.is_empty() => "nightly",
        None if semver(version) => "release",
        _ => "local",
    }
}

/// Seconds since 1970-01-01 UTC.
pub fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64)
}

/// An event's `ts`: the UTC time to the minute, `2026-12-07T14:32Z` (§2.1).
pub fn ts(now: i64) -> String {
    let (y, m, d) = iaf_campaign::civil_from_days(now.div_euclid(86400));
    let s = now.rem_euclid(86400);
    format!("{y:04}-{m:02}-{d:02}T{:02}:{:02}Z", s / 3600, s / 60 % 60)
}

/// Months since January 1970 (the id's age).
fn month(now: i64) -> i64 {
    let (y, m, _) = iaf_campaign::civil_from_days(now.div_euclid(86400));
    y * 12 + m - 1
}

/// A random version 4 UUID, from the system's random source (§2.1: not made from the hardware).
fn new_id() -> String {
    let mut b = [0u8; 16];
    getrandom::fill(&mut b).expect("the system's random source");
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    let h: String = b.iter().map(|x| format!("{x:02x}")).collect();
    format!("{}-{}-{}-{}-{}", &h[0..8], &h[8..12], &h[12..16], &h[16..20], &h[20..32])
}

/// The project's server (§5).
pub const SERVER: &str = "https://t.moderniaf.fly";

/// The server's address: `IAF_TELEMETRY_URL` at run time, else the one the build was given, else SERVER. An empty
/// `IAF_TELEMETRY_URL` (at run time or build time) means none: nothing is sent.
pub fn endpoint() -> Option<String> {
    std::env::var("IAF_TELEMETRY_URL")
        .ok()
        .or(option_env!("IAF_TELEMETRY_URL").map(str::to_owned))
        .or(Some(SERVER.to_owned()))
        .filter(|u| !u.trim().is_empty())
}

/// True in a test, CI or agent run, which never records into the game's folder nor sends (§4.5): this process's
/// environment and arguments under `test_run_in`. `headless`: the caller saw a headless display (Godot's
/// DisplayServer), whatever the arguments.
pub fn test_run(headless: bool) -> bool {
    let args: Vec<String> = std::env::args_os().map(|a| a.to_string_lossy().into_owned()).collect();
    test_run_in(&|k| std::env::var_os(k).map(|v| v.to_string_lossy().into_owned()), &args, headless)
}

/// The rule of `test_run` over a given environment and arguments: `IAF_DEFAULT_SETTINGS=1` (cmd's
/// `set IAF_DEFAULT_SETTINGS=1 && …` keeps the space before `&&`, so spaces and quotes around it are dropped), a
/// `CI` variable, a headless display (`--headless`, `--display-driver headless`), a script run (`-s`, `--script`), an
/// editor tool run (`--import`, `--export-*`, `--doctool`, `--check-only`) or one mission (`--mission`, with its
/// number after `=` or as the next argument).
pub fn test_run_in(env: &dyn Fn(&str) -> Option<String>, args: &[String], headless: bool) -> bool {
    let defaults = env("IAF_DEFAULT_SETTINGS").is_some_and(|v| v.trim().trim_matches(['"', '\'']).trim() == "1");
    let flag = |a: &str| {
        let a = a.split_once('=').map_or(a, |(k, _)| k);
        matches!(a, "--headless" | "-s" | "--script" | "--import" | "--doctool" | "--check-only" | "--mission")
            || a.starts_with("--export")
    };
    let display = args.windows(2).any(|w| w[0] == "--display-driver" && w[1] == "headless")
        || args.iter().any(|a| a == "--display-driver=headless");
    headless || defaults || env("CI").is_some() || display || args.iter().skip(1).any(|a| flag(a))
}

/// False in a test run (`test_run`), which never sends.
pub fn may_send() -> bool {
    !test_run(false)
}

/// Modern IAF's user folder (Godot's `user://` for the project "Modern IAF"), where its `telemetry` folder is; for
/// the command-line setup, which runs without Godot.
pub fn game_dir() -> Option<PathBuf> {
    let env = |k: &str| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    let base = if cfg!(windows) {
        env("APPDATA")?.join("Godot")
    } else if cfg!(target_os = "macos") {
        env("HOME")?.join("Library/Application Support/Godot")
    } else {
        env("XDG_DATA_HOME").unwrap_or(env("HOME")?.join(".local/share")).join("godot")
    };
    Some(base.join("app_userdata").join("Modern IAF"))
}

/// One folder's telemetry.
#[derive(Clone, Debug)]
pub struct Telemetry {
    dir: PathBuf,
    /// The extension's commit and the game's version string (the start events, the User-Agent).
    pub build: String,
    pub version: String,
    channel: &'static str,
}

impl Telemetry {
    /// `dir`: the folder (made at the first write); `build`: the extension's commit (the User-Agent); `version`: the
    /// game's version string (the channel).
    pub fn new(dir: impl Into<PathBuf>, build: &str, version: &str) -> Telemetry {
        Telemetry {
            dir: dir.into(),
            build: build.to_owned(),
            version: if version.is_empty() { "dev".into() } else { version.to_owned() },
            channel: channel_of(version),
        }
    }

    fn path(&self, name: &str) -> PathBuf {
        self.dir.join(name)
    }

    fn state(&self) -> Value {
        fs::read(self.path("state.json"))
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
            .filter(Value::is_object)
            .unwrap_or_else(|| json!({}))
    }

    fn save(&self, s: &Value) {
        let _ = fs::create_dir_all(&self.dir);
        let tmp = self.path("state.json.tmp");
        if fs::write(&tmp, s.to_string()).is_ok() {
            let _ = fs::rename(tmp, self.path("state.json"));
        }
    }

    /// The player's answer: None before the first-run question was answered.
    pub fn consent(&self, g: Group) -> Option<bool> {
        let _f = lock();
        self.state()[g.key()].as_bool()
    }

    /// Removes the files a `curl` left (`curl_post`): a game that quit during a send could not. One a live `curl` of
    /// another game holds stays on Windows; without it that send is tried again.
    fn sweep(&self) {
        for f in fs::read_dir(&self.dir).into_iter().flatten().flatten() {
            if f.file_name().to_string_lossy().starts_with("curl-") {
                let _ = fs::remove_file(f.path());
            }
        }
    }

    /// Records an answer. "Don't send" drops the group's events from the spool at once (§4.2); "Send" makes the
    /// install id if there is none (§3.5).
    pub fn set_consent(&self, g: Group, send: bool, now: i64) {
        let _f = lock();
        let mut s = self.state();
        s[g.key()] = json!(send);
        self.save(&s);
        if send {
            self.id_locked(now);
        } else {
            self.sweep();
            let lines = read_lines(&self.path("spool.jsonl"));
            let keep: Vec<String> = lines.into_iter().filter(|l| group_of_line(l) != Some(g)).collect();
            write_lines(&self.path("spool.jsonl"), &keep);
        }
    }

    /// The install id, made (or made again after 13 months) when either group is "Send"; None otherwise.
    pub fn id(&self, now: i64) -> Option<String> {
        let _f = lock();
        self.id_locked(now)
    }

    fn id_locked(&self, now: i64) -> Option<String> {
        let mut s = self.state();
        if s["usage"] != json!(true) && s["crash"] != json!(true) {
            return None;
        }
        let made = s["id_made"].as_i64().unwrap_or(now);
        if let Some(id) = s["id"].as_str()
            && month(now) - month(made) < ID_MONTHS
        {
            return Some(id.to_owned());
        }
        let id = new_id();
        s["id"] = json!(id);
        s["id_made"] = json!(now);
        self.save(&s);
        Some(id)
    }

    /// Adds `event` (an object with its type `t` and its fields) to the spool with its `ts` and `channel`, unless its
    /// group is "Don't send".
    pub fn record(&self, mut event: Value, now: i64) {
        let Some(g) = Group::of(&event) else { return };
        event["ts"] = json!(ts(now));
        event["channel"] = json!(self.channel);
        if let Err(e) = events::check(&event) {
            eprintln!("telemetry: event refused: {e}");
            return;
        }
        let _f = lock();
        if self.consent_locked(g) != Some(false) {
            self.append(&[event.to_string()]);
        }
    }

    /// `record` from the panic hook: skipped when the panic happened inside this module's own lock.
    pub fn record_in_panic(&self, mut event: Value, now: i64) {
        let Ok(_f) = FILES.try_lock() else { return };
        let Some(g) = Group::of(&event) else { return };
        event["ts"] = json!(ts(now));
        event["channel"] = json!(self.channel);
        if events::check(&event).is_ok() && self.consent_locked(g) != Some(false) {
            self.append(&[event.to_string()]);
        }
    }

    fn consent_locked(&self, g: Group) -> Option<bool> {
        self.state()[g.key()].as_bool()
    }

    /// Appends lines to the spool and keeps it under SPOOL_MAX, the oldest dropped.
    fn append(&self, lines: &[String]) {
        let _ = fs::create_dir_all(&self.dir);
        let path = self.path("spool.jsonl");
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(&path) {
            for l in lines {
                let _ = writeln!(f, "{l}");
            }
        }
        if fs::metadata(&path).is_ok_and(|m| m.len() as usize > SPOOL_MAX) {
            // The oldest events go; a deletion request always stays.
            let mut all = read_lines(&path);
            let mut size: usize = all.iter().map(|l| l.len() + 1).sum();
            all.retain(|l| {
                if size <= SPOOL_MAX || group_of_line(l).is_none() {
                    return true;
                }
                size -= l.len() + 1;
                false
            });
            write_lines(&path, &all);
        }
    }

    /// "Delete my data" (§4.4): every waiting event dropped, a deletion request for the current id queued for the
    /// next send, and a new id made.
    pub fn delete_remote(&self, now: i64) {
        let _f = lock();
        self.sweep();
        let mut s = self.state();
        let deletes: Vec<String> =
            read_lines(&self.path("spool.jsonl")).into_iter().filter(|l| group_of_line(l).is_none()).collect();
        write_lines(&self.path("spool.jsonl"), &deletes);
        // A send running now drops the events it took aside (send_with).
        s["gen"] = json!(s["gen"].as_i64().unwrap_or(0) + 1);
        if let Some(old) = s["id"].as_str() {
            self.append(&[json!({"t": DELETE, "id": old}).to_string()]);
            s["id"] = Value::Null;
        }
        self.save(&s);
        self.id_locked(now);
    }

    /// The events that would go now: those of the groups answered "Send".
    fn ready(&self, lines: &[String]) -> Vec<Value> {
        let s = self.state();
        lines
            .iter()
            .filter_map(|l| serde_json::from_str::<Value>(l).ok())
            .filter(|e| Group::of(e).is_some_and(|g| s[g.key()] == json!(true)))
            .collect()
    }

    /// What `send` would send now, as the player's "Show what is sent" shows it (§4.3): each batch's envelope,
    /// indented, then the last batch sent and its day.
    pub fn preview(&self, now: i64) -> String {
        let ready = self.ready(&read_lines(&self.path("spool.jsonl")));
        let batches: Vec<Value> = match self.id(now) {
            Some(id) => batches(&id, &ready).iter().filter_map(|(b, _)| serde_json::from_str(b).ok()).collect(),
            None => Vec::new(),
        };
        let s = self.state();
        let last = serde_json::from_str::<Value>(s["last_batch"].as_str().unwrap_or("null")).unwrap_or(Value::Null);
        let out = json!({"to_send": batches, "last_sent": {"day": s["last_day"], "batch": last}});
        serde_json::to_string_pretty(&out).unwrap_or_default()
    }

    /// Sends the spool through `post` (path, body → the HTTP status, 0 for no answer): the deletion requests to
    /// `/v1/delete`, the events in batches of at most BATCH_MAX to `/v1/batch`. A 2xx or a refusal (4xx but 429)
    /// drops what was sent; anything else keeps it for the next send. Events of an unanswered group stay. A server
    /// older than a flight's `why` refuses the batch whole (400): it goes once more without it.
    pub fn send_with(&self, now: i64, post: &mut dyn FnMut(&str, &str) -> u16) {
        let spool = self.path("spool.jsonl");
        let sending = self.path("sending.jsonl");
        // Taken out of the spool, so the game's records go on while the network is slow.
        let gen_at = {
            let _f = lock();
            let mut lines = read_lines(&sending);
            lines.extend(read_lines(&spool));
            if lines.is_empty() {
                return;
            }
            write_lines(&sending, &lines);
            let _ = fs::remove_file(&spool);
            self.state()["gen"].clone()
        };
        let lines = read_lines(&sending);
        let s = self.state();
        let mut keep = Vec::new();
        let mut events = Vec::new();
        for l in lines {
            let Ok(e) = serde_json::from_str::<Value>(&l) else { continue };
            match Group::of(&e) {
                None => {
                    let body = json!({"v": FORMAT, "id": e["id"]}).to_string();
                    if !done(post("/v1/delete", &body)) {
                        keep.push(l);
                    }
                }
                Some(g) => match s[g.key()].as_bool() {
                    Some(true) => events.push((l, e)),
                    Some(false) => {}
                    None => keep.push(l),
                },
            }
        }
        if !events.is_empty()
            && let Some(id) = self.id(now)
        {
            let values: Vec<Value> = events.iter().map(|(_, e)| e.clone()).collect();
            let mut at = 0;
            for (mut body, n) in batches(&id, &values) {
                // An answer changed to "Don't send" stops the rest at once (the retain below drops it).
                let still = || {
                    let _f = lock();
                    let s = self.state();
                    s["gen"] == gen_at
                        && events[at..at + n]
                            .iter()
                            .all(|(_, e)| Group::of(e).is_some_and(|g| s[g.key()] == json!(true)))
                };
                let sent = still() && {
                    let status = post("/v1/batch", &body);
                    match without_why(&id, &values[at..at + n]).filter(|_| status == 400) {
                        Some(b) => {
                            body = b;
                            still() && done(post("/v1/batch", &body))
                        }
                        None => done(status),
                    }
                };
                if sent {
                    let _f = lock();
                    let mut s = self.state();
                    s["last_batch"] = json!(body);
                    s["last_day"] = json!(&ts(now)[..10]);
                    self.save(&s);
                } else {
                    keep.extend(events[at..at + n].iter().map(|(l, _)| l.clone()));
                }
                at += n;
            }
        }
        let _f = lock();
        let s = self.state();
        // An answer changed to "Don't send" during the send still drops its events; "Delete my data" during it drops
        // them all (its deletion request is in the spool).
        let deleted = s["gen"] != gen_at;
        keep.retain(|l| group_of_line(l).is_none_or(|g| !deleted && s[g.key()] != json!(false)));
        keep.extend(read_lines(&spool));
        write_lines(&spool, &keep);
        let _ = fs::remove_file(&sending);
    }

    /// `send_with` over the network with `curl` (§6), to `endpoint`.
    pub fn send(&self, endpoint: &str, now: i64) {
        let base = endpoint.trim_end_matches('/');
        let agent = format!("ModernIAF/{}", if self.build.is_empty() { "unknown" } else { &self.build });
        self.send_with(now, &mut |path, body| curl_post(&self.dir, &format!("{base}{path}"), body, &agent));
    }

    /// The sender thread (§6), started once per run when `may_send` and an endpoint allow it: the previous runs'
    /// spool at once, then every SEND_EVERY. Nothing is sent at the quit; the thread ends with the process.
    pub fn start_sender(&self) -> bool {
        static STARTED: Mutex<bool> = Mutex::new(false);
        let Some(url) = endpoint().filter(|_| may_send()) else { return false };
        let mut started = STARTED.lock().unwrap_or_else(|e| e.into_inner());
        if *started {
            return true;
        }
        *started = true;
        self.sweep();
        let t = self.clone();
        std::thread::Builder::new()
            .name("telemetry".into())
            .spawn(move || {
                loop {
                    t.send(&url, now());
                    std::thread::sleep(SEND_EVERY);
                }
            })
            .is_ok()
    }
}

/// The "running" mark (§2.7, an unclean exit): `running.json`, {pid, start, alive, reported}, made at the game's start,
/// kept up to date while it runs (`mark`) and removed when its quit begins (`end_run`).
impl Telemetry {
    /// At the game's start: an earlier run's mark, whose game no longer runs and which reported no crash of its own,
    /// becomes an `unclean` crash event, its minutes from its start to its last sign of life; then this run's mark.
    /// While another game runs its mark stays, and this run makes none.
    pub fn begin_run(&self, now: i64) {
        let me = std::process::id();
        if let Some(m) = self.read_mark() {
            let pid = m["pid"].as_u64().unwrap_or(0) as u32;
            if pid != me && pid != 0 && system::alive(pid, m["start"].as_i64().unwrap_or(0)) {
                return;
            }
            if pid != me && !m["reported"].as_bool().unwrap_or(false) {
                let mins = (m["alive"].as_i64().unwrap_or(0) - m["start"].as_i64().unwrap_or(0)) / 60;
                self.record(collect::crash("unclean", None, None, &[], mins), now);
            }
        }
        self.write_mark(&json!({"pid": me, "start": now, "alive": now, "reported": false}));
    }

    /// This run's sign of life at `now`; `reported`: a crash of this run is in the spool (a later exit without the
    /// clean end is not counted again).
    pub fn mark(&self, now: i64, reported: bool) {
        if let Some(mut m) = self.read_mark().filter(|m| m["pid"].as_u64() == Some(std::process::id() as u64)) {
            m["alive"] = json!(now);
            if reported {
                m["reported"] = json!(true);
            }
            self.write_mark(&m);
        }
    }

    /// The quit begins, or the clean end: this run's mark removed, and not made again.
    pub fn end_run(&self) {
        if self.read_mark().is_some_and(|m| m["pid"].as_u64() == Some(std::process::id() as u64)) {
            let _ = fs::remove_file(self.path("running.json"));
        }
    }

    fn read_mark(&self) -> Option<Value> {
        fs::read(self.path("running.json"))
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
            .filter(Value::is_object)
    }

    fn write_mark(&self, m: &Value) {
        let _ = fs::create_dir_all(&self.dir);
        let _ = fs::write(self.path("running.json"), m.to_string());
    }
}

fn lock() -> std::sync::MutexGuard<'static, ()> {
    FILES.lock().unwrap_or_else(|e| e.into_inner())
}

/// Sent or refused: either way it does not go again (a 400 kept would block the spool for good).
fn done(status: u16) -> bool {
    (200..300).contains(&status) || ((400..500).contains(&status) && status != 429)
}

fn group_of_line(l: &str) -> Option<Group> {
    serde_json::from_str::<Value>(l).ok().and_then(|e| Group::of(&e))
}

fn read_lines(path: &Path) -> Vec<String> {
    fs::read_to_string(path)
        .map(|s| s.lines().filter(|l| !l.is_empty()).map(str::to_owned).collect())
        .unwrap_or_default()
}

fn write_lines(path: &Path, lines: &[String]) {
    if lines.is_empty() {
        let _ = fs::remove_file(path);
        return;
    }
    if let Some(d) = path.parent() {
        let _ = fs::create_dir_all(d);
    }
    let tmp = path.with_extension("tmp");
    let body: String = lines.iter().map(|l| format!("{l}\n")).collect();
    if fs::write(&tmp, body).is_ok() {
        let _ = fs::rename(tmp, path);
    }
}

/// The one batch of `events` without the flights' `why` and `why_item`; None when none has them.
fn without_why(id: &str, events: &[Value]) -> Option<String> {
    let mut events = events.to_vec();
    let mut had = false;
    for e in events.iter_mut().filter_map(Value::as_object_mut) {
        had |= e.remove("why").is_some() | e.remove("why_item").is_some();
    }
    if had { batches(id, &events).pop().map(|b| b.0) } else { None }
}

/// The envelopes (§2.2) for `events`, each at most BATCH_MAX bytes, with the count of events in each. An event too
/// large for any batch goes alone (the server refuses it, and it is dropped).
pub fn batches(id: &str, events: &[Value]) -> Vec<(String, usize)> {
    let head = format!("{{\"v\":{FORMAT},\"id\":{},\"game\":\"{GAME}\",\"events\":[", json!(id));
    let mut out = Vec::new();
    let mut body = head.clone();
    let mut n = 0;
    for e in events {
        let s = e.to_string();
        if n > 0 && body.len() + 1 + s.len() + 2 > BATCH_MAX {
            out.push((body + "]}", n));
            body = head.clone();
            n = 0;
        }
        if n > 0 {
            body.push(',');
        }
        body.push_str(&s);
        n += 1;
    }
    if n > 0 {
        out.push((body + "]}", n));
    }
    out
}

/// POSTs `body` as JSON with `curl` (as setup's downloads do; no other header of the player's): the HTTP status, 0
/// when there was no answer. The body and the answer's headers go through files in `dir`, not pipes, and `curl`
/// starts with [`alone::spawn_alone`]: it can outlive a game that quits for an update (up to 30 s), and one holding
/// a file of the game or its folder keeps the update from moving the folder on Windows.
fn curl_post(dir: &Path, url: &str, body: &str, agent: &str) -> u16 {
    let null = if cfg!(windows) { "NUL" } else { "/dev/null" };
    // Windows' own curl by its path: CreateProcessW looks beside the game first.
    let curl = match std::env::var_os("SystemRoot") {
        Some(root) if cfg!(windows) => PathBuf::from(root).join(r"System32\curl.exe"),
        _ => "curl".into(),
    };
    // Names relative to `dir`: Windows' curl reads its arguments in the system's code page, the folder's path may not
    // fit it.
    let [json, headers] = ["json", "txt"].map(|x| format!("curl-{}.{x}", std::process::id()));
    // A reused process id's old answer is not this send's.
    let _ = fs::remove_file(dir.join(&headers));
    if fs::write(dir.join(&json), body).is_err() {
        return 0;
    }
    let data = format!("@{json}");
    // -q first: no ~/.curlrc, so nothing of the player's own configuration is added.
    let args = [
        &["-q", "-s", "-m", "30", "-o", null, "--suppress-connect-headers", "-D", &headers, "-A", agent][..],
        &["-H", "Content-Type: application/json", "--data-binary", &data, url],
    ]
    .concat()
    .into_iter()
    .map(str::to_owned)
    .collect::<Vec<_>>();
    if let Ok(mut curl) = alone::spawn_alone(&curl, &args, dir) {
        while matches!(curl.ended(), Ok(false)) {
            std::thread::sleep(Duration::from_millis(100));
        }
    }
    let answer = fs::read(dir.join(&headers)).unwrap_or_default();
    let _ = fs::remove_file(dir.join(json));
    let _ = fs::remove_file(dir.join(headers));
    // The last status line: a "100 Continue" comes before the answer's own.
    let status = |l: &str| l.strip_prefix("HTTP/")?.split_whitespace().nth(1)?.parse().ok();
    String::from_utf8_lossy(&answer).lines().filter_map(status).next_back().unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    const T0: i64 = 1_796_653_979; // 2026-12-07 14:32:59 UTC
    const MONTH: i64 = 31 * 86400;

    fn dir(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("iaf-telemetry-test-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        d
    }

    fn flight() -> Value {
        json!({"t": "campaign", "id": "epic_fury", "day": 3, "result": "day_done"})
    }

    #[test]
    fn time_and_channel() {
        assert_eq!(ts(T0), "2026-12-07T14:32Z");
        assert_eq!(ts(0), "1970-01-01T00:00Z");
        assert_eq!(channel_of("dev"), "local");
        assert_eq!(channel_of("0.2.0-nightly.20261207+cfd7ec58"), "nightly");
        assert_eq!(channel_of("1.0.0"), "release");
        assert_eq!(channel_of("v0.3.1"), "release");
        // Anything that is not one of bundle.sh's two forms is a developer's own build.
        for v in ["", "dev", "dev-windows", "0.2.0-nightly.", "nightly", "1.0", "1.0.0-rc1", "my build"] {
            assert_eq!(channel_of(v), "local", "{v:?}");
        }
        let id = new_id();
        assert_eq!((id.len(), &id[14..15]), (36, "4"));
    }

    fn args(a: &[&str]) -> Vec<String> {
        a.iter().map(|s| s.to_string()).collect()
    }

    /// Every way a test, CI or agent run is started, on every OS, is a test run; the game started by a player is not.
    #[test]
    fn test_runs_never_send() {
        let none = |_: &str| None;
        let exe = r"D:\iaf\tools\godot\Godot_v4.7.2-stable_win64_console.exe";
        let game = args(&[exe, "--path", "modern-iaf"]);
        assert!(!test_run_in(&none, &game, false), "the game itself");
        assert!(!test_run_in(&none, &args(&["Modern IAF.exe"]), false), "an exported game");
        assert!(test_run_in(&none, &game, true), "a headless display");
        for v in ["1", "1 ", " 1", "\"1\"", "'1'", "1\r"] {
            let env = |k: &str| (k == "IAF_DEFAULT_SETTINGS").then(|| v.to_owned());
            assert!(test_run_in(&env, &game, false), "IAF_DEFAULT_SETTINGS={v:?} (bash, cmd, PowerShell)");
        }
        let zero = |k: &str| (k == "IAF_DEFAULT_SETTINGS").then(|| "0".to_owned());
        assert!(!test_run_in(&zero, &game, false), "IAF_DEFAULT_SETTINGS=0");
        let ci = |k: &str| (k == "CI").then(|| "true".to_owned());
        assert!(test_run_in(&ci, &game, false), "CI");
        for extra in [
            &["--headless"][..],
            &["--display-driver", "headless"],
            &["--display-driver=headless"],
            &["-s", "../modern-iaf/tests/test_telemetry.gd"],
            &["--script", "x.gd"],
            &["--import"],
            &["--export-release", "Windows", "out.exe"],
            &["--", "--mission", "2012"],
            &["--", "--mission=2012"],
        ] {
            let mut a = game.clone();
            a.extend(args(extra));
            assert!(test_run_in(&none, &a, false), "{extra:?}");
        }
        // The program's own path is not an argument.
        assert!(!test_run_in(&none, &args(&["--mission"]), false));
    }

    #[test]
    fn endpoint_defaults_to_the_server() {
        if std::env::var_os("IAF_TELEMETRY_URL").is_none() && option_env!("IAF_TELEMETRY_URL").is_none() {
            assert_eq!(endpoint().as_deref(), Some(SERVER));
        }
    }

    #[test]
    fn nothing_sent_before_yes_or_after_no() {
        let d = dir("consent");
        let t = Telemetry::new(&d, "abc", "dev");
        t.record(flight(), T0);
        assert_eq!(t.id(T0), None, "no id before an answer");
        let mut posts = 0;
        t.send_with(T0, &mut |_, _| {
            posts += 1;
            200
        });
        assert_eq!(posts, 0);
        assert_eq!(read_lines(&d.join("spool.jsonl")).len(), 1, "kept until answered");
        t.set_consent(Group::Usage, false, T0);
        assert!(read_lines(&d.join("spool.jsonl")).is_empty(), "dropped on Don't send");
        t.record(flight(), T0);
        assert!(read_lines(&d.join("spool.jsonl")).is_empty(), "not recorded after Don't send");
        assert_eq!(t.id(T0), None);
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn a_quit_sends_leftover_files_go_with_a_no_and_a_delete() {
        let d = dir("sweep");
        let t = Telemetry::new(&d, "abc", "dev");
        let left = d.join("curl-1.json");
        for forget in [|t: &Telemetry| t.set_consent(Group::Usage, false, T0), |t: &Telemetry| t.delete_remote(T0)] {
            t.set_consent(Group::Usage, true, T0);
            fs::write(&left, "{}").unwrap();
            forget(&t);
            assert!(!left.exists());
        }
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn send_drops_sent_and_refused_keeps_busy() {
        let d = dir("send");
        let t = Telemetry::new(&d, "abc", "dev");
        t.set_consent(Group::Usage, true, T0);
        t.record(flight(), T0);
        t.record(json!({"t": "crash", "kind": "panic", "minutes_in": 1}), T0);
        let mut bodies = Vec::new();
        t.send_with(T0, &mut |p, b| {
            bodies.push((p.to_owned(), b.to_owned()));
            429
        });
        assert_eq!(bodies.len(), 1);
        let env: Value = serde_json::from_str(&bodies[0].1).unwrap();
        assert_eq!(env["events"].as_array().unwrap().len(), 1, "the crash group is unanswered");
        assert_eq!(env["events"][0]["channel"], "local");
        assert_eq!(env["id"].as_str(), t.id(T0).as_deref());
        assert_eq!(read_lines(&d.join("spool.jsonl")).len(), 2, "429 keeps");
        t.send_with(T0, &mut |_, _| 400);
        assert_eq!(read_lines(&d.join("spool.jsonl")).len(), 1, "400 drops; the crash waits");
        assert!(t.preview(T0).contains("\"last_sent\""));
        t.set_consent(Group::Crash, true, T0);
        t.send_with(T0, &mut |_, _| 200);
        assert!(read_lines(&d.join("spool.jsonl")).is_empty());
        assert!(t.preview(T0).contains("\"panic\""), "the last batch sent");
        let _ = fs::remove_dir_all(d);
    }

    /// A server that does not know `why` yet refuses the batch: the events arrive without it.
    #[test]
    fn an_older_server_gets_the_flight_without_why() {
        let d = dir("why");
        let t = Telemetry::new(&d, "abc", "dev");
        t.set_consent(Group::Usage, true, T0);
        let sample = include_str!("../../../backend/telemetry/schema/samples/valid/session.json");
        let mut f = serde_json::from_str::<Value>(sample).unwrap()["events"][1].take();
        f["result"] = json!("fail");
        f["why"] = json!("item_unsat");
        f["why_item"] = json!("sink_rate");
        t.record(f, T0);
        t.record(flight(), T0);
        let mut bodies = Vec::new();
        t.send_with(T0, &mut |_, b| {
            bodies.push(b.to_owned());
            if b.contains("why") { 400 } else { 204 }
        });
        assert_eq!(bodies.len(), 2);
        assert!(bodies[0].contains("\"why\":\"item_unsat\"") && !bodies[1].contains("why"));
        let env: Value = serde_json::from_str(&bodies[1]).unwrap();
        assert_eq!(env["events"].as_array().unwrap().len(), 2);
        assert!(read_lines(&d.join("spool.jsonl")).is_empty());
        assert!(!t.preview(T0).contains("why"), "the last batch sent is the one stored");
        let _ = fs::remove_dir_all(d);
    }

    /// The same server with many batches, a busy answer, the game closed after the second try and an answer changed
    /// between the tries: nothing is lost, nothing goes twice as another event, nothing goes after a no.
    #[test]
    fn an_older_server_busy_closed_or_stopped() {
        let d = dir("why-more");
        let t = Telemetry::new(&d, "abc", "dev");
        let sample = include_str!("../../../backend/telemetry/schema/samples/valid/session.json");
        let mut f = serde_json::from_str::<Value>(sample).unwrap()["events"][2].take();
        assert_eq!(f["why"], "left");
        let count = |b: &str| serde_json::from_str::<Value>(b).unwrap()["events"].as_array().unwrap().len();
        let waiting = |t: &Telemetry| read_lines(&t.path("spool.jsonl")).len();
        t.set_consent(Group::Usage, true, T0);
        for i in 0..150 {
            f["mission"] = json!(i);
            t.record(f.clone(), T0);
        }
        // Five requests, then 429: two batches arrive, the rest waits whole, and the next sends finish it.
        let (mut arrived, mut sends) = (0, 0);
        while waiting(&t) > 0 {
            let mut posts = 0;
            t.send_with(T0, &mut |_, b| {
                posts += 1;
                match (posts > 5, b.contains("why")) {
                    (true, _) => 429,
                    (_, true) => 400,
                    _ => {
                        arrived += count(b);
                        204
                    }
                }
            });
            sends += 1;
            assert_eq!(arrived + waiting(&t), 150);
            assert!(sends < 10, "it ends");
        }
        assert!(sends > 1, "more than one batch");
        // Closed once the server had taken the second try: the next start sends the same bytes, which it knows.
        t.record(f.clone(), T0);
        let mut runs: Vec<String> = Vec::new();
        let mut left = Vec::new();
        for _ in 0..2 {
            t.send_with(T0, &mut |_, b| {
                if b.contains("why") {
                    return 400;
                }
                runs.push(b.to_owned());
                left = fs::read(d.join("sending.jsonl")).unwrap();
                204
            });
            if runs.len() == 1 {
                fs::write(d.join("sending.jsonl"), &left).unwrap();
            }
        }
        assert_eq!((runs.len(), &runs[0]), (2, &runs[1]));
        assert!(waiting(&t) == 0 && !d.join("sending.jsonl").exists());
        // "Don't send" between the two tries: no second one.
        t.record(f, T0);
        let mut posts = 0;
        t.send_with(T0, &mut |_, _| {
            posts += 1;
            t.set_consent(Group::Usage, false, T0);
            400
        });
        assert_eq!((posts, waiting(&t)), (1, 0));
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn spool_cap_and_batches() {
        let d = dir("cap");
        let t = Telemetry::new(&d, "abc", "dev");
        for i in 0..400 {
            let opened: serde_json::Map<String, Value> =
                (0..60).map(|k| (format!("screen_{k:02}"), json!(i))).collect();
            t.record(json!({"t": "screens", "opened": opened}), T0);
        }
        let lines = read_lines(&d.join("spool.jsonl"));
        let size: usize = lines.iter().map(|l| l.len() + 1).sum();
        assert!(size <= SPOOL_MAX && lines.len() > 200);
        assert!(lines.last().unwrap().contains("\"screen_00\":399"), "the newest kept");
        let events: Vec<Value> = lines.iter().map(|l| serde_json::from_str(l).unwrap()).collect();
        let b = batches("id", &events);
        assert!(b.iter().all(|(s, _)| s.len() <= BATCH_MAX));
        assert_eq!(b.iter().map(|(_, n)| n).sum::<usize>(), events.len());
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn id_rotates_after_13_months_and_on_delete() {
        let d = dir("id");
        let t = Telemetry::new(&d, "abc", "dev");
        t.set_consent(Group::Crash, true, T0);
        let a = t.id(T0).unwrap();
        assert_eq!(t.id(T0 + 12 * MONTH - 86400).unwrap(), a);
        let b = t.id(T0 + 13 * MONTH).unwrap();
        assert_ne!(a, b);
        t.record(json!({"t": "crash", "kind": "unclean", "minutes_in": 0}), T0);
        t.delete_remote(T0);
        let c = t.id(T0).unwrap();
        assert_ne!(b, c);
        let mut sent = Vec::new();
        t.send_with(T0, &mut |p, body| {
            sent.push((p.to_owned(), body.to_owned()));
            200
        });
        assert_eq!(sent.len(), 1, "the events went with the deletion");
        assert_eq!(sent[0].0, "/v1/delete");
        assert!(sent[0].1.contains(&b));
        let _ = fs::remove_dir_all(d);
    }
    #[test]
    fn delete_during_send_and_under_the_cap() {
        let d = dir("del");
        let t = Telemetry::new(&d, "abc", "dev");
        t.set_consent(Group::Usage, true, T0);
        for _ in 0..3 {
            t.record(flight(), T0);
        }
        // "Delete my data" while the batch is on its way: nothing of it comes back under the new id.
        t.send_with(T0, &mut |_, _| {
            t.delete_remote(T0);
            503
        });
        let lines = read_lines(&d.join("spool.jsonl"));
        assert_eq!(lines.len(), 1, "{lines:?}");
        assert!(lines[0].contains("\"delete\""));
        // The deletion request outlives the cap.
        for i in 0..400 {
            let opened: serde_json::Map<String, Value> =
                (0..60).map(|k| (format!("screen_{k:02}"), json!(i))).collect();
            t.record(json!({"t": "screens", "opened": opened}), T0);
        }
        assert!(read_lines(&d.join("spool.jsonl"))[0].contains("\"delete\""));
        // "Don't send" stops a send: nothing posted.
        let mut posts = 0;
        t.send_with(T0, &mut |p, _| {
            posts += 1;
            if p == "/v1/delete" {
                t.set_consent(Group::Usage, false, T0);
            }
            200
        });
        assert_eq!(posts, 1);
        assert!(read_lines(&d.join("spool.jsonl")).is_empty());
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn unclean_exit_once() {
        let d = dir("unclean");
        let t = Telemetry::new(&d, "abc", "dev");
        t.set_consent(Group::Crash, true, T0);
        let crashes = |t: &Telemetry| t.preview(T0).matches("\"unclean\"").count();
        t.begin_run(T0);
        t.mark(T0 + 600, false);
        t.end_run();
        t.begin_run(T0 + 700);
        assert_eq!(crashes(&t), 0, "a clean end");
        // A run that died: its mark is another (finished) process's.
        fs::write(
            d.join("running.json"),
            json!({"pid": u32::MAX - 1, "start": T0, "alive": T0 + 720, "reported": false}).to_string(),
        )
        .unwrap();
        t.begin_run(T0 + 800);
        assert_eq!(crashes(&t), 1);
        assert!(t.preview(T0).contains("\"minutes_in\": 12"));
        // One that reported its own crash.
        fs::write(
            d.join("running.json"),
            json!({"pid": u32::MAX - 1, "start": T0, "alive": T0, "reported": true}).to_string(),
        )
        .unwrap();
        t.begin_run(T0 + 900);
        assert_eq!(crashes(&t), 1);
        let _ = fs::remove_dir_all(&d);
    }
}
