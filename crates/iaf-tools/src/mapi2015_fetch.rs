//! The Survey of Israel 2015 2 m orthophoto sheets (data.gov.il, 79 ZIPs, ~250 MB each) into
//! `assets/source/imagery/mapi2015` (docs/imagery.md §5). data.gov.il sits behind an AWS WAF JavaScript challenge
//! that blocks a plain curl. With the WAF token (`aws-waf-token`) a Firefox profile earned, curl downloads the
//! sheets; without one (or when the site refuses it) the links open in the default browser a few at a time, and each
//! finished ZIP is moved from the download folder into place. The token is looked for again meanwhile: the tab that
//! opened first may have earned it, and curl then fetches the sheets not yet opened. Sheets already present are
//! skipped; run again to resume.
//! Licence: data.gov.il open licence, credit "© Survey of Israel 2015, via data.gov.il" (docs/imagery.md §14.2).

use std::cell::Cell;
use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::AtomicBool;
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail};

use crate::progress::{Progress, check, duration};

/// Every sheet: its Hebrew name, then its download link.
const SHEETS: &str = include_str!("../../../tools/imagery/mapi2015_sheets.tsv");
/// The sheets around the 1998 game's airbases (Ramat David, Tel Nof, Ramon; ~2 GB).
pub const BASES: &[&str] = &["shf", "nzr", "nzl", "gdr", "rng", "rsh", "mzr", "hrd", "hlz"];
/// The sheets within 3 km of Modern IAF's airbases' reference points (modern-iaf/data/airbases: Ramat David, Tel Nof,
/// Hatzerim, Nevatim, Ramon; ~2.4 GB).
pub const SIM_BASES: &[&str] = &["nzr", "gdr", "rsh", "bsv", "zlm", "tmt", "hmr", "mzr", "sdb", "svt"];
/// The browser curl presents itself as.
const UA: &str = "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0";
/// Links opened in the browser at once.
const BATCH: usize = 4;

/// A sheet: its Hebrew name, its file, its link.
type Sheet = (&'static str, &'static str, &'static str);

/// The sheets still missing from `dest` (only those named in `only`, by file stem, unless it is empty).
fn todo(dest: &Path, only: &[&str]) -> Vec<Sheet> {
    SHEETS
        .lines()
        .filter_map(|l| l.split_once('\t'))
        .map(|(name, url)| (name, url.rsplit('/').next().unwrap_or(url), url))
        .filter(|(_, f, _)| only.is_empty() || only.iter().any(|b| f.strip_suffix(".zip") == Some(b)))
        .filter(|(_, f, _)| !present(dest, f))
        .collect()
}

fn present(dest: &Path, f: &str) -> bool {
    std::fs::metadata(dest.join(f)).is_ok_and(|m| m.len() > 0)
}

/// How many of the sheets in `only` (all when empty) are still missing from `dest`.
pub fn missing(dest: &Path, only: &[&str]) -> usize {
    todo(dest, only).len()
}

/// Downloads the missing sheets in `only` (all when empty) into `dest` (module doc).
pub fn fetch(dest: &Path, only: &[&str], pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    std::fs::create_dir_all(dest)?;
    let todo = todo(dest, only);
    if todo.is_empty() {
        pr.log(&format!("all sheets present in {}", dest.display()));
        return Ok(());
    }
    let run = Run { all: &todo, dest, pr, cancel, got: Cell::new(0) };
    let refused = match firefox_token() {
        Some(t) if with_token(&run, &todo, &t)? => return Ok(()),
        Some(t) => Some(t),
        None => {
            pr.log("no aws-waf-token for data.gov.il in Firefox (open one sheet link in Firefox, cancel the download, run again");
            pr.log("for the fast path); fetching through your browser's tabs instead");
            None
        }
    };
    let browser = Browser {
        dirs: vec![downloads()?],
        open: &open,
        token: &firefox_token,
        fetch: &|sheets, t| with_token(&run, sheets, t),
        tick: Duration::from_secs(5),
        look: Duration::from_secs(30),
        quiet: Duration::from_secs(5 * 60),
        limit: Duration::from_secs(60 * 60),
    };
    with_browser(&run, &browser, refused)
}

/// One run: the sheets missing at its start, where they go, whom it tells.
struct Run<'a> {
    all: &'a [Sheet],
    dest: &'a Path,
    pr: &'a dyn Progress,
    cancel: &'a AtomicBool,
    /// The bytes curl got, with every token so far (telemetry's `dl_mb` reads the last line's total).
    got: Cell<u64>,
}

impl Run<'_> {
    /// The sheets of this run still missing.
    fn left(&self) -> Vec<Sheet> {
        self.all.iter().filter(|s| !present(self.dest, s.1)).copied().collect()
    }
    fn fraction(&self) {
        self.pr.fraction(1.0 - self.left().len() as f32 / self.all.len() as f32);
    }
}

/// The Firefox profile folders on Linux (classic, XDG, snap, flatpak), macOS and Windows.
fn profile_roots() -> Vec<PathBuf> {
    let mut v = Vec::new();
    if let Some(h) = std::env::home_dir() {
        for r in [
            ".mozilla/firefox",
            ".config/mozilla/firefox",
            "snap/firefox/common/.mozilla/firefox",
            ".var/app/org.mozilla.firefox/.mozilla/firefox",
            "Library/Application Support/Firefox/Profiles",
        ] {
            v.push(h.join(r));
        }
    }
    if let Some(a) = std::env::var_os("APPDATA") {
        v.push(PathBuf::from(a).join("Mozilla/Firefox/Profiles"));
    }
    v
}

/// The newest data.gov.il WAF token in any Firefox profile. The cookie store is copied first (Firefox keeps it
/// open), with its write-ahead log, which holds the cookies set since Firefox last checkpointed.
fn firefox_token() -> Option<String> {
    let tmp = std::env::temp_dir().join(format!("iaf-cookies-{}", std::process::id()));
    let mut best: Option<(i64, String)> = None;
    for profile in profile_roots().iter().filter_map(|r| std::fs::read_dir(r).ok()).flatten().flatten() {
        let src = profile.path().join("cookies.sqlite");
        let _ = std::fs::remove_dir_all(&tmp);
        if std::fs::create_dir_all(&tmp).is_err() || std::fs::copy(&src, tmp.join("c.sqlite")).is_err() {
            continue;
        }
        let _ = std::fs::copy(profile.path().join("cookies.sqlite-wal"), tmp.join("c.sqlite-wal"));
        let row = rusqlite::Connection::open(tmp.join("c.sqlite")).ok().and_then(|c| {
            c.query_row(
                "select expiry, value from moz_cookies where host like '%data.gov.il' and name = 'aws-waf-token' \
                 order by expiry desc limit 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .ok()
        });
        if let Some(r) = row
            && best.as_ref().is_none_or(|b| r.0 > b.0)
        {
            best = Some(r);
        }
    }
    let _ = std::fs::remove_dir_all(&tmp);
    best.map(|b| b.1).filter(|t| !t.is_empty())
}

/// True when `p` is a whole ZIP: every member reads back with its CRC.
fn zip_ok(p: &Path) -> bool {
    let Ok(mut z) = std::fs::File::open(p).map_err(anyhow::Error::from).and_then(|f| Ok(zip::ZipArchive::new(f)?))
    else {
        return false;
    };
    (0..z.len()).all(|i| z.by_index(i).is_ok_and(|mut e| std::io::copy(&mut e, &mut std::io::sink()).is_ok()))
}

/// `sheets` through curl with the token; false at the first one the site refuses (HTTP 202: the token expired; 403 and its like: not from curl).
fn with_token(run: &Run, sheets: &[Sheet], token: &str) -> Result<bool> {
    let Run { dest, pr, cancel, .. } = *run;
    let (t0, mut got) = (Instant::now(), 0u64);
    for (k, (name, f, url)) in sheets.iter().enumerate() {
        check(cancel)?;
        pr.log(&format!("== sheet {} of {}: {f} {name}", k + 1, sheets.len()));
        let part = dest.join(format!("{f}.part"));
        let mut c = Command::new("curl")
            .args(["-sS", "-L", "-C", "-", "-A", UA, "-b", &format!("aws-waf-token={token}"), "-w", "%{http_code}"])
            .args(crate::thirdparty::CURL_PATIENCE)
            .arg("-o")
            .arg(&part)
            .arg(url)
            .stdout(Stdio::piped())
            .spawn()
            .context("running curl")?;
        let status = loop {
            if let Some(s) = c.try_wait()? {
                break s;
            }
            if cancel.load(std::sync::atomic::Ordering::Relaxed) {
                let _ = c.kill();
                let _ = c.wait();
                let _ = std::fs::remove_file(&part);
                bail!("cancelled");
            }
            std::thread::sleep(Duration::from_millis(250));
        };
        let code = std::io::read_to_string(c.stdout.take().context("curl's stdout")?)?;
        let whole = code == "200" || code == "206";
        if !status.success() && whole {
            // A broken connection: the part is kept, and the next run resumes it.
            bail!("{f}: download failed ({}); run setup again to resume it", crate::thirdparty::curl_error(status));
        }
        if status.success() && whole && zip_ok(&part) {
            let size = std::fs::metadata(&part)?.len();
            std::fs::rename(&part, dest.join(f))?;
            got += size;
            run.got.set(run.got.get() + size);
            let secs = t0.elapsed().as_secs_f64();
            let left = Duration::from_secs_f64(secs / (k + 1) as f64 * (sheets.len() - k - 1) as f64);
            pr.log(&format!(
                "   {:.0} MB; downloaded {:.0} MB so far, {:.1} MB/s, about {} left",
                size as f64 / 1e6,
                run.got.get() as f64 / 1e6,
                got as f64 / 1e6 / secs.max(0.001),
                duration(left)
            ));
            run.fraction();
        } else {
            let page = crate::thirdparty::web_page(&part);
            let _ = std::fs::remove_file(&part);
            if ["202", "401", "403", "405", "429"].contains(&code.as_str()) {
                pr.log(&format!("data.gov.il turned {f} away (HTTP {code}): the browser goes on"));
                return Ok(false);
            }
            if whole && page {
                bail!("{f}: {}; run setup again later", crate::thirdparty::UNAVAILABLE);
            }
            if whole {
                bail!("{f} is not a whole ZIP: removed, run setup again to download it again");
            }
            bail!("{f}: data.gov.il answered HTTP {code} ({}); run setup again", crate::thirdparty::curl_error(status));
        }
        std::thread::sleep(Duration::from_secs(2));
    }
    Ok(true)
}

/// The user's download folder, moved or not (Windows' known folder, XDG's on Linux), else `~/Downloads`.
fn downloads() -> Result<PathBuf> {
    dirs::download_dir().or_else(|| Some(std::env::home_dir()?.join("Downloads"))).context("no home folder")
}

/// Opens `url` in the default browser.
fn open(url: &str) -> Result<()> {
    let mut c = if cfg!(windows) {
        let mut c = Command::new("rundll32");
        c.args(["url.dll,FileProtocolHandler", url]);
        c
    } else {
        let mut c = Command::new(if cfg!(target_os = "macos") { "open" } else { "xdg-open" });
        c.arg(url);
        c
    };
    c.stdout(Stdio::null()).stderr(Stdio::null()).spawn().context("opening the browser")?;
    Ok(())
}

/// True when `p` is the ZIP of sheet `stem` ("hzr"), by what it holds: every sheet's ZIP has its files in a folder of
/// the sheet's name, among them `HZR/HZR_res200-M.tif`.
fn is_sheet(p: &Path, stem: &str) -> bool {
    let Ok(z) = std::fs::File::open(p).map_err(anyhow::Error::from).and_then(|f| Ok(zip::ZipArchive::new(f)?)) else {
        return false;
    };
    // A name that cannot be read is none of a sheet's.
    let lower = |n: &str| n.to_lowercase().replace('\\', "/");
    let names: Vec<String> = z.file_names().map(|n| n.map_or_else(|_| String::new(), |n| lower(&n))).collect();
    let photo = |n: &String| n.starts_with(&format!("{stem}/{stem}_")) && n.contains("res200") && n.ends_with(".tif");
    names.iter().all(|n| n.starts_with(&format!("{stem}/"))) && names.iter().any(photo)
}

/// The files in `dirs` named as sheet `f`'s download: `hzr.zip`, or a browser's name for a second one (`hzr (1).zip`,
/// `hzr(1).zip`, `hzr-1.zip`).
fn named(f: &str, dirs: &[PathBuf]) -> Vec<PathBuf> {
    let stem = f.trim_end_matches(".zip");
    let ours = |p: &PathBuf| {
        let name = p.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
        name.strip_prefix(stem)
            .and_then(|r| r.strip_suffix(".zip"))
            .is_some_and(|r| r.chars().all(|c| c.is_ascii_digit() || " ()-".contains(c)))
    };
    dirs.iter().filter_map(|d| std::fs::read_dir(d).ok()).flatten().flatten().map(|e| e.path()).filter(ours).collect()
}

/// The bytes of the downloads under way in `dirs`, for whether anything still arrives: the browsers' partial files
/// (Firefox's `.part`, Chromium's `.crdownload`, Safari's `.download` folder by its entries) and the named sheets.
fn arriving(sheets: &[Sheet], dirs: &[PathBuf]) -> u64 {
    let size = |p: &Path| std::fs::metadata(p).map_or(0, |m| m.len());
    let partial = |p: &PathBuf| p.extension().is_some_and(|e| e == "part" || e == "crdownload" || e == "download");
    let files = dirs.iter().filter_map(|d| std::fs::read_dir(d).ok()).flatten().flatten().map(|e| e.path());
    let parts: u64 = files
        .filter(partial)
        .map(|p| match std::fs::read_dir(&p) {
            Ok(d) => d.flatten().map(|e| size(&e.path())).sum(),
            Err(_) => size(&p),
        })
        .sum();
    parts + sheets.iter().flat_map(|s| named(s.1, dirs)).map(|p| size(&p)).sum::<u64>()
}

/// The browser's side of the download, and its waits (short in the tests).
struct Browser<'a> {
    /// Where the browser saves.
    dirs: Vec<PathBuf>,
    open: &'a dyn Fn(&str) -> Result<()>,
    /// The token the player's own Firefox holds now.
    token: &'a dyn Fn() -> Option<String>,
    /// `with_token`: false when the site refuses it.
    fetch: &'a dyn Fn(&[Sheet], &str) -> Result<bool>,
    /// Between two looks at the download folder, and at Firefox's token.
    tick: Duration,
    look: Duration,
    /// Nothing arriving for so long: the links are opened once more; for `limit`: the step fails.
    quiet: Duration,
    limit: Duration,
}

impl Browser<'_> {
    /// The ones of `sheets` still missing, with a token not refused before: whether all are there now; None without
    /// such a token.
    fn with_new_token(&self, dest: &Path, sheets: &[Sheet], refused: &mut Option<String>) -> Result<Option<bool>> {
        let Some(t) = (self.token)().filter(|t| refused.as_ref() != Some(t)) else {
            return Ok(None);
        };
        let missing: Vec<Sheet> = sheets.iter().filter(|s| !present(dest, s.1)).copied().collect();
        let got = (self.fetch)(&missing, &t)?;
        if !got {
            *refused = Some(t);
        }
        Ok(Some(got))
    }

    /// Moves sheet `f` into `dest` when its download is whole; true once it is there. `seen` holds the sizes of the
    /// last look: a file is read only when it has stopped growing, and one that is no sheet only once.
    fn collect(&self, f: &str, dest: &Path, seen: &mut HashSet<(PathBuf, u64)>) -> Result<bool> {
        if present(dest, f) {
            return Ok(true);
        }
        for p in named(f, &self.dirs) {
            let Ok(m) = std::fs::metadata(&p) else { continue };
            let key = (p.clone(), m.len());
            // First seen at this size: read at the next look. Read already: the empty path marks it.
            let read = (p.join("read"), m.len());
            // One another program holds (a virus scanner) is read at a later look.
            if m.len() == 0 || seen.insert(key) || std::fs::File::open(&p).is_err() || !seen.insert(read) {
                continue;
            }
            if !is_sheet(&p, f.trim_end_matches(".zip")) || !zip_ok(&p) {
                continue;
            }
            if std::fs::rename(&p, dest.join(f)).is_err() {
                // Across disks: copied under another name first, so half a sheet is never taken for one.
                let part = dest.join(format!("{f}.part"));
                std::fs::copy(&p, &part)?;
                std::fs::rename(&part, dest.join(f))?;
                let _ = std::fs::remove_file(&p);
            }
            return Ok(true);
        }
        Ok(false)
    }
}

/// The run's sheets through the browser's tabs, `BATCH` at a time (module doc). `refused`: the token the site turned
/// away before.
fn with_browser(run: &Run, b: &Browser, mut refused: Option<String>) -> Result<()> {
    let Run { all, dest, pr, cancel, .. } = *run;
    let mut seen = HashSet::new();
    loop {
        let left = run.left();
        if left.is_empty() {
            return Ok(());
        }
        let (group, rest) = left.split_at(BATCH.min(left.len()));
        let first = all.len() - left.len() + 1;
        let mut wait: Vec<Sheet> = group.to_vec();
        let open = |sheets: &[Sheet]| -> Result<()> {
            for (_, _, url) in sheets {
                (b.open)(url)?;
                std::thread::sleep(b.tick / 5);
            }
            Ok(())
        };
        // One a run before left in the download folder needs no tab.
        let fresh: Vec<Sheet> = wait
            .iter()
            .filter(|s| !named(s.1, &b.dirs).iter().any(|p| is_sheet(p, s.1.trim_end_matches(".zip"))))
            .copied()
            .collect();
        pr.log(&format!(
            "opening {} link(s) in the browser ({first}–{} of {})…",
            fresh.len(),
            first + group.len() - 1,
            all.len()
        ));
        open(&fresh)?;
        let (mut moved, mut looked, mut said) = (Instant::now(), Instant::now(), 0);
        let (mut bytes, mut again, mut direct) = (0, false, rest.is_empty());
        loop {
            check(cancel)?;
            let mut still = Vec::new();
            for s in wait {
                if b.collect(s.1, dest, &mut seen)? {
                    pr.log(&format!("  ok {}", s.1));
                    run.fraction();
                    moved = Instant::now();
                } else {
                    still.push(s);
                }
            }
            wait = still;
            if wait.is_empty() {
                break;
            }
            // The tabs may have earned the token: the sheets not opened yet go straight to curl.
            if !direct && looked.elapsed() >= b.look {
                looked = Instant::now();
                if let Some(all) = b.with_new_token(dest, rest, &mut refused)? {
                    // It took its time: the tabs' own wait starts again.
                    (direct, moved) = (all, Instant::now());
                }
            }
            let now = arriving(&wait, &b.dirs);
            if now != bytes {
                (bytes, moved, said) = (now, Instant::now(), 0);
            }
            let names = wait.iter().map(|s| s.1).collect::<Vec<_>>().join(", ");
            if !again && moved.elapsed() >= b.quiet {
                again = true;
                moved = Instant::now();
                if b.with_new_token(dest, &wait, &mut refused)? == Some(true) {
                    continue;
                }
                // Without the ones that fetch got before it was refused.
                let lost: Vec<Sheet> = wait.iter().filter(|s| !present(dest, s.1)).copied().collect();
                pr.log(&format!("  nothing arrives: opening {} link(s) once more", lost.len()));
                open(&lost)?;
                moved = Instant::now();
            }
            if moved.elapsed() >= b.limit {
                bail!(
                    "{names}: no download arrived in {}. Let the browser save into {}, then run setup again: {}",
                    duration(b.limit),
                    b.dirs[0].display(),
                    wait[0].2
                );
            }
            let min = moved.elapsed().as_secs() / 60;
            if min > said {
                said = min;
                pr.log(&format!("  waiting for {names} in {} ({min} min)…", b.dirs[0].display()));
            }
            std::thread::sleep(b.tick);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sheet_list() {
        let dir = std::env::temp_dir().join(format!("iaf-mapi-fetch-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        assert_eq!(todo(&dir, &[]).len(), 79);
        assert_eq!(todo(&dir, BASES).len(), BASES.len());
        // Every named sheet is in the list.
        assert_eq!(missing(&dir, SIM_BASES), SIM_BASES.len());
        std::fs::write(dir.join("shf.zip"), b"x").unwrap();
        assert_eq!(todo(&dir, BASES).len(), BASES.len() - 1);
        assert_eq!(missing(&dir, SIM_BASES), SIM_BASES.len());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// A sheet's ZIP as the site sends it, its files in `folder`.
    fn sheet_zip(p: &Path, folder: &str) {
        let mut z = zip::ZipWriter::new(std::fs::File::create(p).unwrap());
        z.start_file(format!("{folder}/{folder}_res200-M.tif"), zip::write::SimpleFileOptions::default()).unwrap();
        std::io::Write::write_all(&mut z, folder.as_bytes()).unwrap();
        z.finish().unwrap();
    }

    struct Quiet;
    impl Progress for Quiet {
        fn log(&self, _: &str) {}
    }

    /// A run over `only` with fake folders and a fake browser and site.
    struct Fake<'a> {
        only: &'a [&'static str],
        /// A tab: the download folder, the sheet's stem, how many links were opened before it.
        tab: &'a dyn Fn(&Path, &str, usize),
        /// The token Firefox holds, by the fetches with one so far.
        token: &'a dyn Fn(usize) -> Option<&'static str>,
        /// How many sheets the site gives in the fetch of this number before it refuses.
        gives: &'a dyn Fn(usize) -> usize,
        /// The first tabs' downloads end only after the first fetch with a token.
        late: bool,
        quiet: u64,
    }

    /// The outcome, the links opened, the sheets fetched with a token, the folder (`dl`, `dest`).
    fn browse(name: &str, fake: &Fake) -> (Result<()>, Vec<String>, Vec<String>, PathBuf) {
        use std::cell::RefCell;
        let dir = std::env::temp_dir().join(format!("iaf-sheets-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let (dl, dest) = (dir.join("dl"), dir.join("dest"));
        std::fs::create_dir_all(&dl).unwrap();
        std::fs::create_dir_all(&dest).unwrap();
        let (opened, fetched, held) = (RefCell::new(vec![]), RefCell::new(vec![]), RefCell::new(vec![]));
        let calls = Cell::new(0);
        let stem = |s: &str| s.rsplit('/').next().unwrap().trim_end_matches(".zip").to_string();
        let all = todo(&dest, fake.only);
        let run = Run { all: &all, dest: &dest, pr: &Quiet, cancel: &AtomicBool::new(false), got: Cell::new(0) };
        let ms = Duration::from_millis;
        let b = Browser {
            dirs: vec![dl.clone()],
            open: &|url| {
                let (s, n) = (stem(url), opened.borrow().len());
                opened.borrow_mut().push(s.clone());
                if fake.late && calls.get() == 0 {
                    held.borrow_mut().push((s, n));
                } else {
                    (fake.tab)(&dl, &s, n);
                }
                Ok(())
            },
            token: &|| (fake.token)(calls.get()).map(String::from),
            fetch: &|sheets, _| {
                let gives = (fake.gives)(calls.get());
                calls.set(calls.get() + 1);
                for (_, f, _) in sheets.iter().take(gives) {
                    std::fs::write(dest.join(f), "z").unwrap();
                    fetched.borrow_mut().push(stem(f));
                }
                for (s, n) in held.take() {
                    (fake.tab)(&dl, &s, n);
                }
                Ok(gives >= sheets.len())
            },
            tick: ms(5),
            look: ms(10),
            quiet: ms(fake.quiet),
            limit: ms(fake.quiet.min(5_000) * 4),
        };
        let r = with_browser(&run, &b, None);
        (r, opened.into_inner(), fetched.into_inner(), dir)
    }

    fn whole(dl: &Path, s: &str, _: usize) {
        sheet_zip(&dl.join(format!("{s}.zip")), &s.to_uppercase());
    }

    #[test]
    fn browser_sheets_are_known_by_content() {
        // A second download's name, and a folder of the player's zipped under the sheet's name.
        let tab = |dl: &Path, s: &str, _: usize| {
            let mut z = zip::ZipWriter::new(std::fs::File::create(dl.join(format!("{s}.zip"))).unwrap());
            z.start_file(format!("{s}/notes.txt"), zip::write::SimpleFileOptions::default()).unwrap();
            z.finish().unwrap();
            sheet_zip(&dl.join(format!("{s} (1).zip")), &s.to_uppercase());
        };
        let fake =
            Fake { only: &["hzr", "shf"], tab: &tab, token: &|_| None, gives: &|_| 0, late: false, quiet: 60_000 };
        let (r, opened, _, dir) = browse("names", &fake);
        r.unwrap();
        assert_eq!(opened.len(), 2);
        assert!(is_sheet(&dir.join("dest/hzr.zip"), "hzr") && is_sheet(&dir.join("dest/shf.zip"), "shf"));
        assert!(dir.join("dl/hzr.zip").exists(), "a file that is no sheet stays the player's");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn the_token_a_tab_earned_fetches_the_rest() {
        let fake = Fake { only: BASES, tab: &whole, token: &|_| Some("t"), gives: &|_| 99, late: true, quiet: 60_000 };
        let (r, opened, fetched, dir) = browse("token", &fake);
        r.unwrap();
        assert_eq!((opened.len(), fetched.len()), (BATCH, BASES.len() - BATCH), "only the first tabs");
        assert!(opened.iter().all(|s| !fetched.contains(s)), "no sheet twice");
        std::fs::remove_dir_all(&dir).unwrap();
        // Refused after two sheets: the browser goes on with the others, and the refused token is not used again.
        let (r, opened, fetched, dir) = browse("refused", &Fake { gives: &|_| 2, ..fake });
        r.unwrap();
        assert_eq!((opened.len(), fetched.len()), (BASES.len() - 2, 2));
        assert!(opened.iter().all(|s| !fetched.contains(s)), "no sheet twice");
        std::fs::remove_dir_all(&dir).unwrap();
        // Refused after two, then a tab earns a new token while the first tabs still wait (they never arrive).
        let none = |_: &Path, _: &str, _: usize| {};
        let new = Fake {
            tab: &none,
            token: &|n| Some(if n == 0 { "t" } else { "u" }),
            gives: &|n| if n == 0 { 2 } else { 99 },
            quiet: 150,
            ..fake
        };
        let (r, opened, mut fetched, dir) = browse("new-token", &new);
        r.unwrap();
        assert_eq!((opened.len(), fetched.len()), (BATCH, BASES.len()), "each sheet once, the first tabs' too");
        fetched.sort();
        fetched.dedup();
        assert_eq!(fetched.len(), BASES.len());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_lost_download_is_opened_once_more() {
        let second = |dl: &Path, s: &str, n: usize| {
            if n > 0 {
                whole(dl, s, n);
            }
        };
        let fake = Fake { only: &["hzr"], tab: &second, token: &|_| None, gives: &|_| 0, late: false, quiet: 150 };
        let (r, opened, _, dir) = browse("lost", &fake);
        r.unwrap();
        assert_eq!(opened, ["hzr", "hzr"]);
        std::fs::remove_dir_all(&dir).unwrap();
        // The quiet fetch gets two of the four before it is refused: only the other two open again.
        let again = |dl: &Path, s: &str, n: usize| {
            if n >= BATCH {
                whole(dl, s, n);
            }
        };
        let half = Fake { only: &BASES[..BATCH], tab: &again, token: &|_| Some("t"), gives: &|_| 2, ..fake };
        let (r, opened, fetched, dir) = browse("half", &half);
        r.unwrap();
        assert_eq!((opened.len(), fetched.len()), (BATCH + 2, 2));
        assert!(opened[BATCH..].iter().all(|s| !fetched.contains(s)), "no sheet twice");
        std::fs::remove_dir_all(&dir).unwrap();
        let (r, opened, _, dir) = browse("never", &Fake { tab: &|_, _, _| {}, ..fake });
        assert!(format!("{:#}", r.unwrap_err()).contains("https://data.gov.il/"), "the failure names the link");
        assert_eq!(opened.len(), 2, "once more, not again and again");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_slow_download_is_waited_for() {
        // Chromium's partial file, then Firefox's (it holds the name with an empty file), each alone and growing for
        // longer than the quiet wait, then the whole sheet.
        for (part, name) in [("hzr (1).zip.crdownload", "hzr (1).zip"), ("hzr.Xy12.zip.part", "hzr.zip")] {
            let tab = |dl: &Path, _: &str, _: usize| {
                let (part, name) = (dl.join(part), dl.join(name));
                std::thread::spawn(move || {
                    if part.extension().is_some_and(|e| e == "part") {
                        std::fs::write(&name, b"").unwrap();
                    }
                    for k in 1..=30 {
                        std::fs::write(&part, vec![b'x'; k * 100]).unwrap();
                        std::thread::sleep(Duration::from_millis(50));
                    }
                    sheet_zip(&part, "HZR");
                    std::fs::rename(&part, &name).unwrap();
                });
            };
            let fake = Fake { only: &["hzr"], tab: &tab, token: &|_| None, gives: &|_| 0, late: false, quiet: 1000 };
            let (r, opened, _, dir) = browse("slow", &fake);
            r.unwrap();
            assert_eq!(opened.len(), 1, "{part}: what still grows is not opened again");
            assert!(is_sheet(&dir.join("dest/hzr.zip"), "hzr"), "{part}");
            std::fs::remove_dir_all(&dir).unwrap();
        }
    }

    #[test]
    fn half_a_download_or_the_check_page_is_no_sheet() {
        // A stalled partial file, half a ZIP under the sheet's own name, the site's check page saved as one.
        type Tab<'a> = &'a dyn Fn(&Path, &str);
        let first: [Tab; 4] = [
            &|dl, s| std::fs::write(dl.join(format!("{s}.zip.crdownload")), b"PK half").unwrap(),
            &|dl, s| std::fs::write(dl.join(format!("{s}.Xy12.zip.part")), b"PK half").unwrap(),
            &|dl, s| {
                let p = dl.join(format!("{s}.zip"));
                sheet_zip(&p, &s.to_uppercase());
                let b = std::fs::read(&p).unwrap();
                std::fs::write(&p, &b[..b.len() / 2]).unwrap();
            },
            &|dl, s| std::fs::write(dl.join(format!("{s}.zip")), b"<!DOCTYPE html><html>challenge.js</html>").unwrap(),
        ];
        for (k, first) in first.iter().enumerate() {
            let tab = |dl: &Path, s: &str, n: usize| match n {
                0 => first(dl, s),
                _ => sheet_zip(&dl.join(format!("{s} (1).zip")), &s.to_uppercase()),
            };
            let fake = Fake { only: &["hzr"], tab: &tab, token: &|_| None, gives: &|_| 0, late: false, quiet: 150 };
            let (r, opened, _, dir) = browse(&format!("half-{k}"), &fake);
            r.unwrap();
            assert_eq!(opened.len(), 2, "case {k}: opened once more");
            assert!(is_sheet(&dir.join("dest/hzr.zip"), "hzr"), "case {k}");
            assert_eq!(std::fs::read_dir(dir.join("dl")).unwrap().count(), 1, "case {k}: the player's file stays");
            std::fs::remove_dir_all(&dir).unwrap();
        }
    }

    #[test]
    fn one_sheet_never_comes_and_the_others_stay() {
        let tab = |dl: &Path, s: &str, n: usize| {
            if s != "hzr" {
                whole(dl, s, n);
            }
        };
        let fake =
            Fake { only: &["hzr", "shf", "nzr"], tab: &tab, token: &|_| None, gives: &|_| 0, late: false, quiet: 150 };
        let (r, opened, _, dir) = browse("one", &fake);
        let e = format!("{:#}", r.unwrap_err());
        assert!(e.starts_with("hzr.zip: no download arrived") && e.contains("/hzr.zip"), "{e}");
        assert_eq!(opened.iter().filter(|s| *s == "hzr").count(), 2);
        assert_eq!(opened.len(), 4, "only the missing one again");
        assert!(present(&dir.join("dest"), "shf.zip") && present(&dir.join("dest"), "nzr.zip"));
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_browser_that_saves_elsewhere() {
        // The browser's own download folder is not the system's: the message names the folder setup reads.
        let tab = |dl: &Path, s: &str, n: usize| {
            let other = dl.parent().unwrap().join("other");
            std::fs::create_dir_all(&other).unwrap();
            whole(&other, s, n);
        };
        let fake = Fake { only: &["hzr"], tab: &tab, token: &|_| None, gives: &|_| 0, late: false, quiet: 150 };
        let (r, _, _, dir) = browse("elsewhere", &fake);
        let e = format!("{:#}", r.unwrap_err());
        assert!(e.contains(&format!("save into {}", dir.join("dl").display())), "{e}");
        assert!(dir.join("other/hzr.zip").exists());
        std::fs::remove_dir_all(&dir).unwrap();
        // Firefox earned the token there: the quiet fetch gets the sheet.
        let (r, _, fetched, dir) = browse("elsewhere-token", &Fake { token: &|_| Some("t"), gives: &|_| 9, ..fake });
        r.unwrap();
        assert_eq!(fetched, ["hzr"]);
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_site_that_refuses_curl_after_the_pass() {
        // The token is refused at its first sheet: the tabs bring them all, and it is not tried again.
        let calls = Cell::new(0);
        let gives = |n: usize| {
            calls.set(n + 1);
            0
        };
        let fake = Fake { only: BASES, tab: &whole, token: &|_| Some("t"), gives: &gives, late: true, quiet: 60_000 };
        let (r, opened, fetched, dir) = browse("refuses", &fake);
        r.unwrap();
        assert_eq!((opened.len(), fetched.len(), calls.get()), (BASES.len(), 0, 1));
        assert!(BASES.iter().all(|s| is_sheet(&dir.join(format!("dest/{s}.zip")), s)));
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
