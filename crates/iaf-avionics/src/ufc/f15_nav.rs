//! The F-15I's UFC: its navigation and identification submenus (TO 1F-15E-1 figs. 1-20, 1-36, 1-39, 1-43, 1-46,
//! pp. 1-108 to 1-115, 1-121 to 1-131, 2-22 to 2-25; docs/f15i.md §4.5): PP keeping and HUD titling, the updates over
//! the INS model (`crate::ins`), the TACAN and its program, the IFF and its phasing program with the Ra'am's modes 4 and
//! 5, the NAV FLIR boresight, the point data's LAT/LONG, UTM and UTM program, and the sequence points' names (M1 to
//! M5 the markpoints, B the base). `f15.rs` hands these pages here.

use super::f15::{Air, F15Page, ROWS, row};
use super::{Effect, FLIGHT, FT, MARK_FIRST, NM, Nav, STATIONS, Stpt, Ufc, deg_min, parse_deg_min, parse_hms};
use crate::frame::{utm36n, utm36n_geo};
use crate::ins::{Align, Fix, InsNav, PpSource, Truth, fix_text};

/// The TACAN program's stations (TO p. 1-130: "storing 12 tacan stations").
pub const TCN_PROG: usize = 12;
/// The IFF's phases (TO p. 1-122: "up to 13 mission segments").
pub const PHASES: usize = 13;
/// The NAV FLIR boresight's correction, at most this many milliradians either way (inferred).
pub const BST_MAX_MR: f64 = 20.0;
/// The magnetic variation over Israel (ufc.rs MAGV: about 5° east, 2026; inferred).
const MAGV_E: f64 = 5.0;
/// The IFF's emergency reply on mode 3/A (ICAO's 7700; that EMERG sends it is inferred).
pub const EMERGENCY_CODE: u16 = 7700;
/// HUD titling's fields (TO p. 2-21): month-day, year, mission, aircraft, wing, local 1, local 2.
pub const TITL: [&str; 7] = ["DATE", "YR", "MSN", "A/C", "WNG", "LOC1", "LOC2"];
/// Their buttons: PB1-PB4 down the left, PB10-PB8 up the right (inferred).
const TITL_PB: [u8; 7] = [1, 2, 3, 4, 10, 9, 8];

/// A TACAN program station (TO fig. 1-46): channel, band, latitude, longitude, elevation (ft), magnetic variation (°,
/// east +).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct TcnStn {
    pub chan: u8,
    pub y: bool,
    pub lat: f64,
    pub lon: f64,
    pub elev_ft: f64,
    pub mv: f64,
}

/// An IFF phase (TO p. 1-122): from a time of day, the modes 1, 2, 3/A, C on.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Phase {
    pub tod_s: Option<f64>,
    pub on: [bool; 4],
}

/// An interrogator's radar turns once in this time, s, and a reply lights the light this long (both inferred).
const TURN_S: f64 = 10.0;
const REPLY_S: f64 = 1.0;

/// The Ra'am's IFF beyond the UFC's modes (TO pp. 1-121, 1-122; the 2024 notice's KIV-77 mode 4 / 5): the remote
/// intercom panel's switches (package C wires their nodes) and the phasing program.
#[derive(Clone, Debug, PartialEq)]
pub struct Iff {
    /// MODE 4: 0 OUT, 1 A, 2 B.
    pub m4: u8,
    /// Mode 5 (the KIV-77; inferred on the UFC's IFF submenu PB7).
    pub m5: bool,
    /// The crypto switch: 0 HOLD, 1 NORM, 2 ZERO; the codes zeroized (ZERO, or the seat ejected).
    pub crypto: u8,
    pub zeroized: bool,
    /// The master switch: 0 LOW, 1 NORM, 2 EMERG; the emergency (EMERG, or ejection with a mode on).
    pub master: u8,
    pub emergency: bool,
    /// The mode 4 reply switch: 0 OFF, 1 AUDIO, 2 LIGHT; the antenna: 0 UPPER, 1 BOTH, 2 LOWER.
    pub reply: u8,
    pub antenna: u8,
    /// Seconds flown, and since the last mode 4 reply.
    clock_s: f64,
    replied_s: Option<f64>,
    /// Phasing: the program, the phase shown, phasing on, the PROGRAM mode.
    pub phases: [Option<Phase>; PHASES],
    pub ph: u8,
    pub phasing: bool,
    pub program: bool,
}

impl Default for Iff {
    fn default() -> Self {
        Iff {
            m4: 1,
            m5: true,
            crypto: 1,
            zeroized: false,
            master: 1,
            emergency: false,
            reply: 2,
            antenna: 1,
            clock_s: 0.0,
            replied_s: None,
            phases: [None; PHASES],
            ph: 0,
            phasing: false,
            program: false,
        }
    }
}

impl Iff {
    /// The IFF MODE 4 caution (TO p. 1-122): mode 4 selected with its codes zeroized (an
    /// internal failure is not modelled).
    pub fn mode4_caution(&self) -> bool {
        self.m4 > 0 && self.zeroized
    }

    /// A reply reaches an interrogator `elev_deg` above (+) or below the jet's wings: UPPER answers above, LOWER below,
    /// BOTH all (TO p. 1-122: "automatic antenna selection"; the split at the wings' plane is inferred).
    pub fn antenna_covers(&self, elev_deg: f64) -> bool {
        match self.antenna {
            0 => elev_deg >= 0.0,
            2 => elev_deg <= 0.0,
            _ => true,
        }
    }

    /// A frame of mode 4 (TO pp. 1-121, 1-122): a friendly interrogator that turned to the jet this frame, in the radio's
    /// line of sight and in the antenna's view, is answered; the master switch's LOW leaves mode 4 as it is. The
    /// interrogators are the Eitam and the bases' radars, each once a [`TURN_S`] (inferred).
    fn interrogate(&mut self, dt: f64, nav: &Nav, attitude: [f64; 2]) {
        let was = self.clock_s;
        self.clock_s += dt;
        self.replied_s = self.replied_s.map(|s| s + dt).filter(|s| *s < REPLY_S);
        if !self.secure_reply().0 {
            return;
        }
        let bases = STATIONS.iter().map(|s| {
            let [e, n] = utm36n(s.lon, s.lat);
            [e, n, s.elev_ft + 30.0]
        });
        for (k, at) in nav.awacs_at.into_iter().chain(bases).enumerate() {
            // Each on its own share of the turn, so that they do not all ask at once.
            let turn = |t: f64| ((t + k as f64 * 1.7) / TURN_S).floor();
            if turn(was) == turn(self.clock_s) {
                continue;
            }
            let [e, n, up] = [at[0] - nav.e, at[1] - nav.n, (at[2] - nav.alt_ft) * FT];
            let reach = 1.23 * (nav.alt_ft.max(0.0).sqrt() + at[2].max(0.0).sqrt()) * NM;
            // The way to it on the jet's own up axis.
            let (h, [p, r]) = (nav.heading_deg.to_radians(), attitude.map(f64::to_radians));
            let (ahead, right) = (e * h.sin() + n * h.cos(), e * h.cos() - n * h.sin());
            let above = up * p.cos() * r.cos() - ahead * p.sin() * r.cos() + right * r.sin();
            if e.hypot(n) <= reach && self.antenna_covers(above) {
                self.replied_s = Some(0.0);
            }
        }
    }

    /// The REPLY light: a mode 4 reply just sent, the reply switch at LIGHT or AUDIO; the tone, at AUDIO only.
    pub fn reply_light(&self) -> bool {
        self.replied_s.is_some() && self.reply > 0
    }

    pub fn reply_audio(&self) -> bool {
        self.replied_s.is_some() && self.reply == 1
    }

    /// Mode 4 and mode 5 reply (A / B selected or mode 5 on, the codes not zeroized).
    pub fn secure_reply(&self) -> (bool, bool) {
        (self.m4 > 0 && !self.zeroized, self.m5 && !self.zeroized)
    }
}

/// The navigation submenus' own state.
#[derive(Clone, Debug, PartialEq)]
pub struct F15Nav {
    pub ins: InsNav,
    pub titl: [String; 7],
    pub tcn: [Option<TcnStn>; TCN_PROG],
    /// The TACAN program's index shown (0-based).
    pub tcn_index: usize,
    /// The update submenus: the source (INS, MN; ALT for OFLY's altitude only), the frozen difference, ALT's SURF and
    /// its surface elevation (ft).
    pub upd_src: PpSource,
    pub upd_alt: bool,
    pub fix: Option<Fix>,
    pub surf: Option<f64>,
    /// The NAV FLIR boresight's correction: azimuth (right +) and elevation (up +), milliradians.
    pub bst: [f64; 2],
    pub iff: Iff,
    /// DATA 2's look-ahead point (a route index) when stepped or entered.
    pub look: Option<usize>,
    /// Each point's minimum en-route altitude (ft), by point number.
    pub mer: Vec<(u8, u32)>,
    /// The UTM program's caret on the column (false) or the row letter, and the 100 km square's offsets from the
    /// point's own (east, north).
    pub utm_caret: bool,
    pub utm_sq: [i32; 2],
    /// The offset points stored: (the point's number, the offset's 1..7, the way from the offset to the point, m east
    /// and north).
    pub offsets: Vec<(u8, u8, [f64; 2])>,
}

impl Default for F15Nav {
    fn default() -> Self {
        // The bases' stations as the data transfer module would load them (TO p. 1-130; inferred), the sim's MAGV.
        let mut tcn = [None; TCN_PROG];
        for (i, s) in STATIONS.iter().enumerate() {
            tcn[i] =
                Some(TcnStn { chan: s.channel, y: s.y_band, lat: s.lat, lon: s.lon, elev_ft: s.elev_ft, mv: MAGV_E });
        }
        F15Nav {
            ins: InsNav::default(),
            titl: Default::default(),
            tcn,
            tcn_index: 0,
            upd_src: PpSource::Ins,
            upd_alt: false,
            fix: None,
            surf: None,
            bst: [0.0; 2],
            iff: Iff::default(),
            look: None,
            mer: Vec::new(),
            utm_caret: false,
            utm_sq: [0; 2],
            offsets: Vec::new(),
        }
    }
}

/// A sequence point's name (TO p. 1-108): route steer points `17A`, the markpoints `M1` to `M5`.
pub fn pt_name(no: u8) -> String {
    if no >= MARK_FIRST { format!("M{}", no - MARK_FIRST + 1) } else { format!("{no}A") }
}

/// A sequence point typed (`17`, `17A`, `M2`, `B` the base: the CRUS home steerpoint `home`), its point number.
pub fn parse_pt(s: &str, home: u8) -> Option<u8> {
    let s = s.trim_end_matches(['A', '.']);
    if s == "B" {
        return Some(home);
    }
    match s.strip_prefix('M') {
        Some(m) => m.parse::<u8>().ok().filter(|m| (1..=super::MARKS).contains(m)).map(|m| MARK_FIRST + m - 1),
        None => s.parse().ok(),
    }
}

/// An offset point typed (`17.01`, `17.01A`): its point's number and its own, 1..7 (TO p. 1-108).
fn parse_offset(s: &str) -> Option<(u8, u8)> {
    let (no, k) = s.trim_end_matches(['A', '.']).split_once('.')?;
    let k = (k.len() == 2).then(|| k.parse::<u8>().ok()).flatten().filter(|k| (1..=7).contains(k))?;
    Some((no.parse().ok()?, k))
}

/// A latitude (`deg` 2) or longitude (3) typed with or without its hemisphere letter (SHF N / S, E / W: TO p. 1-130),
/// digits as degrees and thousandths of minutes.
fn parse_ll(s: &str, deg: usize) -> Option<f64> {
    let neg = s.starts_with(['S', 'W']);
    let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
    if s.chars().any(|c| !c.is_ascii_digit() && !"NSEW".contains(c)) {
        return None;
    }
    parse_deg_min(&t, deg, if deg == 2 { 90.0 } else { 180.0 }).map(|v| if neg { -v } else { v })
}

/// `E 5°00'` of a magnetic variation.
fn mv_text(v: f64) -> String {
    let m = (v.abs() * 60.0).round() as i64;
    format!("{}{}\u{b0}{:02}'", if v < 0.0 { 'W' } else { 'E' }, m / 60, m % 60)
}

/// MGRS's 100 km square letters at UTM 36N (e, n): zone 36's column set S-Z, its row letters from F (an even zone).
fn mgrs(e: f64, n: f64, sq: [i32; 2]) -> (String, f64, f64) {
    let col = ((e / 100_000.0).floor() as i32 + sq[0]).clamp(1, 8);
    let row = (n / 100_000.0).floor() as i32 + sq[1];
    let cols = b"STUVWXYZ";
    let rows = b"FGHJKLMNPQRSTUVABCDE";
    let lat = utm36n_geo(f64::from(col) * 100_000.0 + 50_000.0, f64::from(row) * 100_000.0 + 50_000.0)[1];
    let band = if lat >= 32.0 { 'S' } else { 'R' };
    let s = format!("36{band}{}{}", cols[(col - 1) as usize] as char, rows[row.rem_euclid(20) as usize] as char);
    (s, f64::from(col) * 100_000.0, f64::from(row) * 100_000.0)
}

impl Ufc {
    /// The F-15I's INS model fitted with its drift rate (NM an hour, the aircraft definition's; 0 none).
    pub fn f15_ins_fit(&mut self, drift_nm_h: f64) {
        self.f15.nav.ins = InsNav::new(drift_nm_h);
    }

    /// Where the steering and displays think the jet is, less the truth (m east, north): zero without the model.
    pub fn f15_ins_offset(&self, a: &Align) -> [f64; 2] {
        self.f15.nav.ins.offset(a.navigating())
    }

    /// The alignment's HUD titling (HUD window 16, the PVU display; `ins::InsNav::title`).
    pub fn f15_ins_title(&self, a: &Align) -> String {
        self.f15.nav.ins.title(a)
    }

    /// `nav` as the steering sees it: the jet where its PP keeping puts it.
    pub(super) fn shown(&self, nav: &Nav, air: &Air) -> Nav {
        let o = self.f15_ins_offset(&air.align);
        Nav { e: nav.e + o[0], n: nav.n + o[1], ..nav.clone() }
    }

    /// The TACAN program's station for the channel tuned, with the true station's position (UTM m): (stored, true).
    fn tcn_station(&self) -> Option<(TcnStn, [f64; 2], [f64; 2])> {
        if self.tcn_mode == 2 {
            return None; // another aircraft gives no position
        }
        let p = self.f15.nav.tcn.iter().flatten().find(|s| s.chan == self.tcn_chan && s.y == self.tcn_y)?;
        let s = STATIONS.iter().find(|s| s.channel == self.tcn_chan && s.y_band == self.tcn_y)?;
        Some((*p, utm36n(p.lon, p.lat), utm36n(s.lon, s.lat)))
    }

    /// One frame (`dt` s): the INS model, the TACAN-derived position's error (a station in reach on T/R with its
    /// stored coordinates), the IFF's phasing.
    pub fn f15_step(&mut self, dt: f64, nav: &Nav, air: &Air) {
        let tcn = self.tacan(nav).filter(|t| t.2 > 0.0).and_then(|_| self.tcn_station());
        let n = &mut self.f15.nav;
        if air.ins_out && matches!(n.ins.source, PpSource::Ins | PpSource::Mn) {
            n.ins.set_source(PpSource::Ad, air.align.navigating());
        }
        n.ins.tcn_err = tcn.map(|(_, st, tr)| [st[0] - tr[0], st[1] - tr[1]]);
        let to = (nav.wind_from_deg + 180.0).to_radians();
        let w = nav.wind_kt * NM / 3600.0;
        // TO p. 1-126: "the present position submenu is automatically called up" at GC or SH.
        let started = n.ins.step(dt, &air.align, &Truth { e: nav.e, n: nav.n, wind: [w * to.sin(), w * to.cos()] });
        n.iff.interrogate(dt, nav, air.attitude);
        if n.iff.phasing {
            let now = nav.tod_s.rem_euclid(86_400.0);
            let cur = n
                .iff
                .phases
                .iter()
                .flatten()
                .filter(|p| p.tod_s.is_some_and(|t| t <= now))
                .max_by(|a, b| a.tod_s.partial_cmp(&b.tod_s).unwrap_or(std::cmp::Ordering::Equal));
            if let Some(p) = cur {
                self.xpdr.on = p.on;
            }
        }
        if started {
            self.f15.page = F15Page::PpSrc;
        }
    }

    /// The IFF's mode 3/A code as replied: 7700 in an emergency.
    pub fn f15_mode3(&self) -> u16 {
        if self.f15.nav.iff.emergency { EMERGENCY_CODE } else { self.xpdr.codes[2] }
    }

    /// A remote intercom panel IFF switch or event (package C wires the nodes; docs/f15i.md §6): "m4" (0 OUT, 1 A,
    /// 2 B), "crypto" (0 HOLD, 1 NORM, 2 ZERO: ZERO zeroizes), "master" (0 LOW, 1 NORM, 2 EMERG), "reply" (0 OFF, 1
    /// AUDIO, 2 LIGHT), "antenna" (0 UPPER, 1 BOTH, 2 LOWER), "eject" (the seat: the codes zeroized, the emergency on
    /// with a mode on; TO p. 1-122). False: no such switch.
    pub fn f15_iff_switch(&mut self, name: &str, v: u8) -> bool {
        let any_on = self.xpdr.on.iter().any(|b| *b);
        let i = &mut self.f15.nav.iff;
        match name {
            "m4" => i.m4 = v.min(2),
            // The F-15C's panel: the mode 4 code (0 A, 1 B) and the modes 1, 2, 3/A and C, each OUT (0) or ON.
            "m4_code" => i.m4 = if i.m4 == 0 { 0 } else { 1 + v.min(1) },
            "m1" => self.xpdr.on[0] = v > 0,
            "m2" => self.xpdr.on[1] = v > 0,
            "m3" => self.xpdr.on[2] = v > 0,
            "mc" => self.xpdr.on[3] = v > 0,
            "crypto" => {
                i.crypto = v.min(2);
                i.zeroized |= i.crypto == 2;
            }
            "master" => {
                i.master = v.min(2);
                i.emergency = i.master == 2;
            }
            "reply" => i.reply = v.min(2),
            "antenna" => i.antenna = v.min(2),
            "eject" => {
                i.zeroized = true;
                i.emergency |= any_on;
            }
            _ => return false,
        }
        true
    }

    /// The point data of point number `no`: its route index.
    fn pt_index(nav: &Nav, no: u8) -> Option<usize> {
        nav.route.iter().position(|p| p.number == no)
    }

    /// Writes this module's page into `r`; false when `page` is not one of them.
    pub(super) fn nav_lines(&self, nav: &Nav, air: &Air, r: &mut [String; ROWS]) -> bool {
        let f = &self.f15;
        let n = &f.nav;
        let star = |on: bool, s: &str| format!("{}{s}", if on { "*" } else { " " });
        let a = &air.align;
        match f.page {
            F15Page::PpSrc => {
                // Fig. 1-39 display 2: the sources (INS, MN in R/N's place, TCN, A/D), the INS's present position,
                // HUD TITL, the magnetic variation; the alignment's titling between (inferred).
                let src = n.ins.source;
                let [lon, lat] = utm36n_geo(nav.e + n.ins.err[0], nav.n + n.ins.err[1]);
                let title = n.ins.title(a);
                r[0] = row(&star(src == PpSource::Ins, "INS"), &star(src == PpSource::Ad, "A/D"));
                let mid = format!("{:^12}", title.chars().take(12).collect::<String>());
                r[1] = row(&format!("{}{mid}", star(src == PpSource::Mn, "MN ")), &star(src == PpSource::Tcn, "TCN"));
                r[2] = row(&deg_min(lat, 'N', 'S', 2).replace(' ', ""), "HUD TITL");
                r[3] = row(&deg_min(lon, 'E', 'W', 3).replace(' ', ""), &mv_text(MAGV_E));
            }
            F15Page::HudTitl => {
                for (k, (name, pb)) in TITL.iter().zip(TITL_PB).enumerate() {
                    let s = format!("{name} {}", n.titl[k]);
                    let i = if pb <= 4 { usize::from(pb - 1) } else { usize::from(10 - pb) };
                    if pb <= 4 {
                        r[i] = row(&s, "");
                    } else {
                        let l = r[i].trim_end().to_string();
                        r[i] = row(&l, &s);
                    }
                }
            }
            F15Page::Update(k) => {
                // TO p. 2-25: the point (PB1), the source (PB10: INS / MN, ALT on OFLY), FRZ (PB2), the differences N/S
                // and E/W (INV without a source), the altitude's, ENTER (PB7), PB9 back to UPDATE (fig. 1-20).
                let names = ["OFLY", "HUD", "ALT", "TCN"];
                let pt = nav.route.get(nav.stpt).map_or("--".into(), |p| pt_name(p.number));
                let what = match k {
                    3 => format!("TCN {}{}", self.tcn_chan, if self.tcn_y { 'Y' } else { 'X' }),
                    2 if n.surf.is_some() => "ALT SURF".into(),
                    _ => format!("{} {pt}", names[usize::from(k.min(3))]),
                };
                let src = if k == 2 || n.upd_alt { "ALT" } else { n.upd_src.name() };
                r[0] = row(&what, src);
                let fix = if k == 3 { self.tcn_fix(nav, air) } else { n.fix };
                match k {
                    2 => {
                        r[1] = row(&n.surf.map_or(String::new(), |e| format!("ELEV {}'", e.round() as i64)), "UPDT");
                        let sys = nav.alt_ft + n.ins.alt_err_ft;
                        let d = fix.map_or(String::new(), |f| {
                            f.alt_ft.map_or("ALT INV".into(), |v| format!("ALT {:+} FT", v.round() as i64))
                        });
                        r[2] = row(&format!("SYS {}'", sys.round() as i64), &d);
                        r[3] = row("FRZ", "ENTER");
                    }
                    _ => {
                        r[1] = row(if k == 3 { "" } else { "FRZ" }, "UPDT");
                        if let Some(f) = fix {
                            match (f.d, n.upd_alt) {
                                (_, true) => {}
                                (Some(d), _) => r[2] = row(&fix_text(d[1], 'N', 'S'), &fix_text(d[0], 'E', 'W')),
                                (None, _) => r[2] = row("INV", "INV"),
                            }
                            if k == 0 {
                                let alt =
                                    f.alt_ft.map_or("ALT INV".into(), |v| format!("ALT {:+} FT", v.round() as i64));
                                r[3] = row(&alt, "ENTER");
                            }
                        }
                        if r[3].is_empty() {
                            r[3] = row("", "ENTER");
                        }
                    }
                }
            }
            F15Page::Tacan => {
                // Fig. 1-46: the channel (its power colon; PB1 blank switches it), X / Y on PB10, A/A, T-R and REC
                // down the left, PROGRAM on PB9; the station's name and bearing / range on the right (inferred).
                let m = |k: u8, s: &str| star(self.tcn_mode == k, s);
                r[0] = row(
                    &format!("{}TCN {}", if self.tcn_on { ":" } else { " " }, self.tcn_chan),
                    if self.tcn_y { "Y" } else { "X" },
                );
                r[1] = row(&m(2, "A/A"), "PROGRAM");
                r[2] = row(&m(1, "T-R"), "");
                r[3] = row(&m(0, "REC"), "");
                if let Some((name, b, d)) = self.tacan(nav) {
                    let rng = if d > 0.0 { format!("/{:.1}", d / NM) } else { String::new() };
                    r[2] = row(&m(1, "T-R"), &name.chars().take(11).collect::<String>());
                    let brg = if name == FLIGHT { "---".into() } else { format!("{:03}", b.round() as i64 % 360) };
                    r[3] = row(&m(0, "REC"), &format!("{brg}{rng}"));
                }
            }
            F15Page::TcnProg => {
                // Fig. 1-46's TACAN PROGRAM: the index's channel and band, INDEX, its latitude, longitude, altitude and
                // magnetic variation.
                let s = n.tcn[n.tcn_index];
                let ch = s.map_or(String::new(), |s| s.chan.to_string());
                r[0] = row(&format!("TCN {ch}"), if s.is_some_and(|s| s.y) { "Y" } else { "X" });
                r[1] = row(&format!("INDEX {}", n.tcn_index + 1), "PROGRAM*");
                if let Some(s) = s {
                    r[2] =
                        row(&deg_min(s.lat, 'N', 'S', 2).replace(' ', ""), &format!("{}'", s.elev_ft.round() as i64));
                    r[3] = row(&deg_min(s.lon, 'E', 'W', 3).replace(' ', ""), &mv_text(s.mv));
                }
            }
            F15Page::Iff => {
                // Fig. 1-43: PH (the phase in effect; in PROGRAM the one edited), the modes 1, 2, 3 with their codes
                // down the left, mode C and PROGRAM on the right; the Ra'am's mode 5 on PB7 (inferred) and mode 4's
                // switch and EMER on the top row (inferred).
                let i = &n.iff;
                let (on, ph) = if i.program {
                    let p = i.phases[usize::from(i.ph.max(1) - 1)];
                    (p.map_or([false; 4], |p| p.on), i.ph.max(1))
                } else {
                    (self.xpdr.on, if i.phasing { self.phase_now(nav) } else { 0 })
                };
                let right = if i.program {
                    i.phases[usize::from(ph - 1)].and_then(|p| p.tod_s).map_or(String::new(), super::f15::hhmmss)
                } else if self.xpdr.ident(nav.tod_s) {
                    "I/P".into()
                } else if i.emergency {
                    "EMER".into()
                } else {
                    format!("M4 {}", ["OUT", "A", "B"][usize::from(i.m4)])
                };
                r[0] = row(&format!("{}PH-{ph} -IFF-", if i.phasing { "*" } else { "" }), &right);
                let c = self.xpdr.codes;
                r[1] = row(
                    &format!("{}MODE 1-{:02}", if on[0] { "*" } else { " " }, c[0]),
                    &format!("MODE C{}", if on[3] { "*" } else { " " }),
                );
                r[2] = row(&star(on[1], "MODE 2"), &format!("PROGRAM{}", if i.program { "*" } else { " " }));
                r[3] = row(
                    &format!("{}MODE 3-{:04}", if on[2] { "*" } else { " " }, self.f15_mode3()),
                    &format!("MODE 5{}", if i.m5 { "*" } else { " " }),
                );
            }
            F15Page::FlirBst => {
                // Ours (the boresight's page is TO 1F-15E-34's): the correction in azimuth and elevation, RESET; PB9
                // back to NAV FLIR (fig. 1-20).
                let v = air.flir.unwrap_or(0);
                r[0] = row(&format!("{}BORESIGHT", if v > 0 { ":" } else { " " }), "");
                r[1] = row(&format!("AZ {:+.1}", n.bst[0]), "NAV FLIR");
                r[2] = row(&format!("EL {:+.1}", n.bst[1]), "");
                r[3] = row("RESET", "");
            }
            F15Page::Point(no) | F15Page::Utm(no) | F15Page::UtmProg(no) => {
                // Fig. 1-36 sheet 3: the point's name, latitude and longitude (or UTM), its time over it, MER and
                // elevation; UTM / LAT/LONG on PB4, PROGRAM on PB8.
                r[0] = row(&format!("{} {}", if no >= MARK_FIRST { "MARK" } else { "STR" }, pt_name(no)), "");
                let Some(p) = Self::pt_index(nav, no).map(|i| nav.route[i]) else { return true };
                let tot = p.tos_s.map_or("TOT OFF".into(), |t| format!("TOT {}", super::f15::hhmmss(t)));
                let mer = n.mer.iter().find(|m| m.0 == no).map_or("MER".into(), |m| format!("MER {}'", m.1));
                let elev = if p.elev_ft.is_finite() { format!("{}'", p.elev_ft.round() as i64) } else { "-'".into() };
                match f.page {
                    F15Page::Point(_) => {
                        let [lon, lat] = utm36n_geo(p.e, p.n);
                        r[1] = row(&deg_min(lat, 'N', 'S', 2).replace(' ', ""), &tot);
                        r[2] = row(&deg_min(lon, 'E', 'W', 3).replace(' ', ""), &mer);
                        r[3] = row("UTM", &elev);
                    }
                    F15Page::Utm(_) => {
                        let (sq, e0, n0) = mgrs(p.e, p.n, [0, 0]);
                        r[1] = row(&sq, &tot);
                        let d = format!("{:05}{:05}", (p.e - e0).round() as i64, (p.n - n0).round() as i64);
                        r[2] = row(&d, "PROGRAM");
                        r[3] = row("LAT/LONG", &elev);
                    }
                    _ => {
                        let (sq, ..) = mgrs(p.e, p.n, n.utm_sq);
                        let caret = if n.utm_caret { 4 } else { 3 };
                        r[1] = row(&format!("{}>{}", &sq[..caret], &sq[caret..]), "WGS");
                        r[2] = row("", "PROGRAM*");
                        r[3] = row("INC", "DECR");
                    }
                }
            }
            F15Page::Offset(no, k) | F15Page::RngBrg(no, k) | F15Page::DirRng(no, k) => {
                // PB4 steps LAT/LONG, RNG/BRG, DIR/RNG ("Coordinate button - press until RNG/BRG is displayed").
                r[0] = row(&format!("OFS {}.{k:02}A", no), "");
                let found = (Self::pt_index(nav, no), self.offset(no, k));
                let (Some(i), Some(d)) = found else { return true };
                match f.page {
                    F15Page::Offset(..) => {
                        let [lon, lat] = utm36n_geo(nav.route[i].e - d[0], nav.route[i].n - d[1]);
                        r[1] = row(&deg_min(lat, 'N', 'S', 2).replace(' ', ""), "");
                        r[2] = row(&deg_min(lon, 'E', 'W', 3).replace(' ', ""), "");
                        r[3] = row("RNG/BRG", "");
                    }
                    F15Page::RngBrg(..) => {
                        let brg = (d[0].atan2(d[1]).to_degrees() - MAGV_E).rem_euclid(360.0).round() % 360.0;
                        r[1] = row(&format!("RNG {:.1}NM", d[0].hypot(d[1]) / NM), "");
                        r[2] = row(&format!("BRG {brg:03}\u{b0}"), "");
                        r[3] = row("DIR/RNG", "");
                    }
                    _ => {
                        let ft = |v: f64, pos: char, neg: char| {
                            format!("{}{} FT", if v < 0.0 { neg } else { pos }, (v.abs() / FT).round() as i64)
                        };
                        r[1] = row(&format!("N/S {}", ft(d[1], 'N', 'S')), "");
                        r[2] = row(&format!("E/W {}", ft(d[0], 'E', 'W')), "");
                        r[3] = row("LAT/LONG", "");
                    }
                }
            }
            _ => return false,
        }
        true
    }

    /// The stored TACAN stations' places, UTM 36N m: the ground beacons the A/G radar's BCN mode draws (inferred:
    /// the sim has no other ground beacon).
    pub fn beacons(&self) -> Vec<[f64; 2]> {
        self.f15.nav.tcn.iter().flatten().map(|s| utm36n(s.lon, s.lat)).collect()
    }

    /// Offset `k` of point `no`: the way from it to the point, m.
    pub fn offset(&self, no: u8, k: u8) -> Option<[f64; 2]> {
        self.f15.nav.offsets.iter().find(|o| (o.0, o.1) == (no, k)).map(|o| o.2)
    }

    fn set_offset(&mut self, no: u8, k: u8, d: [f64; 2]) {
        if let Some(o) = self.f15.nav.offsets.iter_mut().find(|o| (o.0, o.1) == (no, k)) {
            o.2 = d;
        }
    }

    /// The IFF phase in effect now (0 none).
    fn phase_now(&self, nav: &Nav) -> u8 {
        let now = nav.tod_s.rem_euclid(86_400.0);
        let i = &self.f15.nav.iff;
        (0..PHASES)
            .filter_map(|k| i.phases[k].and_then(|p| p.tod_s).filter(|t| *t <= now).map(|t| (k, t)))
            .max_by(|a, b| a.1.partial_cmp(&b.1).unwrap_or(std::cmp::Ordering::Equal))
            .map_or(0, |(k, _)| k as u8 + 1)
    }

    /// The TACAN update's difference (TO p. 1-114): the INS (or MN) position less the one the TACAN's range and
    /// bearing put the jet at from the stored station; INV without a station in reach on T/R or its coordinates.
    fn tcn_fix(&self, nav: &Nav, _air: &Air) -> Option<Fix> {
        let n = &self.f15.nav;
        let refp = self.tacan(nav).filter(|t| t.2 > 0.0).and_then(|_| self.tcn_station()).map(|(_, st, tr)| {
            // The jet as seen from the stored station: the true offset from the true station, laid on the stored one.
            [st[0] + nav.e - tr[0], st[1] + nav.n - tr[1]]
        });
        Some(n.ins.fix(n.upd_src, refp, [nav.e, nav.n], None, nav.alt_ft))
    }

    /// Option button `pb` with scratchpad `s` on this module's pages: None when the page is not one of them; Some(None)
    /// the entry refused.
    pub(super) fn nav_option(&mut self, pb: u8, s: &str, nav: &Nav, air: &Air) -> Option<Option<Effect>> {
        let blank = s.is_empty();
        let none = Some(Some(Effect::None));
        let page = self.f15.page;
        let a = air.align;
        let ok = |b: bool| if b { Some(Some(Effect::None)) } else { Some(None) };
        match (page, pb) {
            // MENU 2's PP keeping (PB4) and its submenu.
            (F15Page::Menu2, 4) if blank => self.f15.page = F15Page::PpSrc,
            (F15Page::PpSrc, 1 | 2 | 9 | 10) if blank => {
                let src = match pb {
                    1 => PpSource::Ins,
                    2 => PpSource::Mn,
                    9 => PpSource::Tcn,
                    _ => PpSource::Ad,
                };
                self.f15.nav.ins.set_source(src, a.navigating());
            }
            (F15Page::PpSrc, 3 | 4) if !blank => {
                let n = &mut self.f15.nav.ins;
                let [lon, lat] = utm36n_geo(nav.e + n.err[0], nav.n + n.err[1]);
                let v = parse_ll(s, if pb == 3 { 2 } else { 3 });
                let Some(v) = v else { return Some(None) };
                let at = if pb == 3 { utm36n(lon, v) } else { utm36n(v, lat) };
                n.enter_pp(at, [nav.e, nav.n]);
                return Some(Some(Effect::InsPp));
            }
            (F15Page::PpSrc, 8) if blank => self.f15.page = F15Page::HudTitl,
            (F15Page::HudTitl, _) if !blank => {
                let Some(k) = TITL_PB.iter().position(|p| *p == pb) else { return Some(None) };
                let max = [5, 2, 2, 8, 4, 4, 4][k];
                return ok(s.len() <= max && s.chars().all(|c| c.is_ascii_digit() || c == '-') && {
                    self.f15.nav.titl[k] = s.into();
                    true
                });
            }
            (F15Page::HudTitl, 7) if blank => self.f15.page = F15Page::PpSrc,
            // The update submenus (TO p. 2-25).
            (F15Page::Updt, 7..=10) if blank => {
                self.f15.page = F15Page::Update(10 - pb);
                (self.f15.nav.fix, self.f15.nav.upd_alt) = (None, false);
            }
            (F15Page::Update(_), 9) if blank => self.f15.page = F15Page::Updt,
            (F15Page::Update(k), 10) if blank && k != 2 => {
                let n = &mut self.f15.nav;
                // INS, MN, and on OFLY ALT (the altitude only).
                (n.upd_src, n.upd_alt) = match (n.upd_src, n.upd_alt) {
                    (PpSource::Ins, false) => (PpSource::Mn, false),
                    (_, false) if k == 0 => (PpSource::Ins, true),
                    _ => (PpSource::Ins, false),
                };
                n.fix = None;
            }
            (F15Page::Update(_), 1) if !blank => {
                let Some(i) = parse_pt(s, self.home).and_then(|no| Self::pt_index(nav, no)) else { return Some(None) };
                self.f15.nav.fix = None;
                return Some(Some(Effect::Steer(i)));
            }
            (F15Page::Update(2), 1) if blank => {
                let n = &mut self.f15.nav;
                n.surf = if n.surf.is_some() { None } else { Some(0.0) };
            }
            (F15Page::Update(2), 2) if !blank => {
                let v: f64 = s.parse::<u32>().ok().filter(|v| *v <= 30_000)?.into();
                if self.f15.nav.surf.is_none() {
                    return Some(None);
                }
                self.f15.nav.surf = Some(v);
            }
            // FREEZE: OFLY over the point, HUD at the HUD's ground point (ours: the HUD mark's), ALT over the point or
            // the surface (the radar altitude under the jet).
            (F15Page::Update(k @ 0..=2), b) if blank && ((k != 2 && b == 2) || (k == 2 && b == 4)) => {
                let n = &self.f15.nav;
                let p = nav.route.get(nav.stpt);
                let refp = match k {
                    1 => nav.hud_at.map(|h| [h[0], h[1]]),
                    _ => p.map(|p| [p.e, p.n]),
                };
                let elev =
                    if k == 2 && n.surf.is_some() { n.surf } else { p.map(|p| p.elev_ft).filter(|e| e.is_finite()) };
                let ref_alt = match (k, air.agl_ft, elev) {
                    (0 | 2, Some(h), Some(e)) => Some(e + h),
                    _ => None,
                };
                let refp = if k == 2 { None } else { refp };
                self.f15.nav.fix = Some(n.ins.fix(n.upd_src, refp, [nav.e, nav.n], ref_alt, nav.alt_ft));
            }
            (F15Page::Update(k), 7) if blank => {
                let f = if k == 3 { self.tcn_fix(nav, air) } else { self.f15.nav.fix.take() };
                let n = &mut self.f15.nav;
                if let Some(f) = f {
                    let alt_only = k == 2 || n.upd_alt;
                    let src = if alt_only { PpSource::Ins } else { n.upd_src };
                    n.ins.accept(src, alt_only, &f);
                }
            }
            // TACAN (fig. 1-46).
            (F15Page::Tacan, 1) => match s.parse::<u32>().ok() {
                None if blank => self.tcn_on = !self.tcn_on,
                Some(v @ 1..=126) => self.tcn_chan = v as u8,
                _ => return Some(None),
            },
            (F15Page::Tacan, 10) if blank => self.tcn_y = !self.tcn_y,
            (F15Page::Tacan, 2..=4) if blank => self.tcn_mode = [2, 1, 0][usize::from(pb - 2)],
            (F15Page::Tacan, 9) if blank => self.f15.page = F15Page::TcnProg,
            (F15Page::TcnProg, 9) if blank => self.f15.page = F15Page::Tacan,
            (F15Page::TcnProg, 2) => {
                let n = &mut self.f15.nav;
                n.tcn_index = match s.parse::<usize>().ok() {
                    None if blank => (n.tcn_index + 1) % TCN_PROG,
                    Some(v @ 1..=TCN_PROG) => v - 1,
                    _ => return Some(None),
                };
            }
            (F15Page::TcnProg, 1) if !blank => {
                let v = s.parse::<u8>().ok().filter(|v| (1..=126).contains(v))?;
                let n = &mut self.f15.nav;
                let st = n.tcn[n.tcn_index].get_or_insert(TcnStn {
                    chan: v,
                    y: false,
                    lat: 0.0,
                    lon: 0.0,
                    elev_ft: 0.0,
                    mv: MAGV_E,
                });
                st.chan = v;
            }
            (F15Page::TcnProg, 3 | 4 | 7 | 8 | 10) => {
                let n = &mut self.f15.nav;
                let Some(st) = n.tcn[n.tcn_index].as_mut() else { return Some(None) };
                match pb {
                    10 if blank => st.y = !st.y,
                    3 if !blank => st.lat = parse_ll(s, 2)?,
                    4 if !blank => st.lon = parse_ll(s, 3)?,
                    8 if !blank => st.elev_ft = f64::from(s.parse::<u32>().ok().filter(|v| *v <= 30_000)?),
                    7 if !blank => {
                        // SHF E / W then degrees and minutes (`E0500` 5°00' east).
                        let neg = s.starts_with('W');
                        let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
                        let v: u32 = t.parse().ok()?;
                        let (d, m) = (v / 100, v % 100);
                        if d > 90
                            || m >= 60
                            || !(s.starts_with(['E', 'W']) || s.starts_with(|c: char| c.is_ascii_digit()))
                        {
                            return Some(None);
                        }
                        let mv = f64::from(d) + f64::from(m) / 60.0;
                        st.mv = if neg { -mv } else { mv };
                    }
                    _ => return Some(None),
                }
            }
            // IFF (fig. 1-43) and its phasing program (TO p. 1-122).
            (F15Page::Iff, 2..=4 | 9) => {
                let m = if pb == 9 { 3 } else { usize::from(pb - 2) };
                let i = &mut self.f15.nav.iff;
                if blank {
                    if i.program {
                        let k = usize::from(i.ph.max(1) - 1);
                        let p = i.phases[k].get_or_insert(Phase { tod_s: None, on: [false; 4] });
                        p.on[m] = !p.on[m];
                    } else {
                        self.xpdr.on[m] = !self.xpdr.on[m];
                    }
                } else if pb == 2 || pb == 4 {
                    // Modes 1 and 3/A take a code (TO p. 1-122; mode 2's is set in door 3R); trailing zeros optional.
                    let w = if pb == 2 { 2 } else { 4 };
                    if s.len() > w {
                        return Some(None);
                    }
                    let c = super::octal(&format!("{s:0<w$}"), w)?;
                    // Mode 1: seven and three the largest first and second digits.
                    if pb == 2 && c % 10 > 3 {
                        return Some(None);
                    }
                    self.xpdr.codes[if pb == 2 { 0 } else { 2 }] = c;
                } else {
                    return Some(None);
                }
            }
            (F15Page::Iff, 8) if blank => {
                let i = &mut self.f15.nav.iff;
                i.program = !i.program;
                i.ph = if i.program { 1 } else { 0 };
            }
            (F15Page::Iff, 7) if blank => self.f15.nav.iff.m5 = !self.f15.nav.iff.m5,
            (F15Page::Iff, 1) => {
                let i = &mut self.f15.nav.iff;
                match (s.parse::<usize>().ok(), i.program) {
                    (None, true) if blank => i.ph = i.ph % PHASES as u8 + 1,
                    (None, false) if blank => i.phasing = !i.phasing,
                    (Some(0), true) => i.phases[usize::from(i.ph.max(1) - 1)] = None,
                    (Some(v @ 1..=PHASES), true) => i.ph = v as u8,
                    _ => return Some(None),
                }
            }
            (F15Page::Iff, 10) if !blank => {
                let i = &mut self.f15.nav.iff;
                if !i.program {
                    return Some(None);
                }
                let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
                let tod = parse_hms(&t)?;
                let k = usize::from(i.ph.max(1) - 1);
                i.phases[k].get_or_insert(Phase { tod_s: None, on: [false; 4] }).tod_s = Some(tod);
            }
            // DATA 2's sequence points (TO p. 1-112): PB1 steps the line-of-sight point, PB3 the look-ahead point, or
            // takes the point typed (`17`, `M2`, `B`).
            (F15Page::Data2, 1 | 3) => {
                let len = nav.route.len();
                let typed =
                    if blank { None } else { Some(parse_pt(s, self.home).and_then(|no| Self::pt_index(nav, no))?) };
                if len == 0 {
                    return Some(None);
                }
                if pb == 1 {
                    let i = typed.unwrap_or((nav.stpt + 1) % len);
                    self.f15.nav.look = None;
                    return Some(Some(Effect::Steer(i)));
                }
                let cur = self.f15.nav.look.unwrap_or(nav.stpt + 1);
                let k = typed.unwrap_or(if self.f15.nav.look.is_some() { cur + 1 } else { cur });
                self.f15.nav.look = (k > nav.stpt && k < len).then_some(k);
            }
            // The NAV FLIR boresight (fig. 1-20: NAV FLIR's PB9 and back).
            (F15Page::NavFlir, 9) if blank => self.f15.page = F15Page::FlirBst,
            (F15Page::FlirBst, 9) if blank => self.f15.page = F15Page::NavFlir,
            (F15Page::FlirBst, 2 | 3) if !blank => {
                let v: f64 = s.replace('-', "").parse().ok()?;
                let v = if s.starts_with('-') { -v } else { v };
                if v.abs() > BST_MAX_MR {
                    return Some(None);
                }
                self.f15.nav.bst[usize::from(pb - 2)] = v;
            }
            (F15Page::FlirBst, 4) if blank => self.f15.nav.bst = [0.0; 2],
            // Point data (fig. 1-36): LAT/LONG ↔ UTM on PB4, UTM's PROGRAM on PB8 and back, MER on PB8, TOT on PB9,
            // elevation on PB7.
            (F15Page::Point(no), 4) if blank => self.f15.page = F15Page::Utm(no),
            (F15Page::Utm(no), 4) if blank => self.f15.page = F15Page::Point(no),
            (F15Page::Utm(no), 8) if blank => {
                self.f15.page = F15Page::UtmProg(no);
                self.f15.nav.utm_sq = [0, 0];
            }
            (F15Page::UtmProg(no), 8) if blank => self.f15.page = F15Page::Utm(no),
            (F15Page::UtmProg(_), 2) if blank => self.f15.nav.utm_caret = !self.f15.nav.utm_caret,
            (F15Page::UtmProg(_), 4 | 7) if blank => {
                let n = &mut self.f15.nav;
                let k = usize::from(n.utm_caret);
                n.utm_sq[k] += if pb == 4 { 1 } else { -1 };
            }
            // An offset point typed (17.01A): stored at its point until its range and bearing are entered.
            (F15Page::Point(_) | F15Page::Offset(..) | F15Page::RngBrg(..) | F15Page::DirRng(..), 1)
                if parse_offset(s).is_some() =>
            {
                let (no, k) = parse_offset(s)?;
                Self::pt_index(nav, no)?;
                if self.offset(no, k).is_none() {
                    self.f15.nav.offsets.push((no, k, [0.0; 2]));
                }
                self.f15.page = F15Page::Offset(no, k);
            }
            (F15Page::Offset(_, _) | F15Page::RngBrg(_, _) | F15Page::DirRng(_, _), 1) if !blank => {
                let v = parse_pt(s, self.home)?;
                Self::pt_index(nav, v)?;
                self.f15.page = F15Page::Point(v);
            }
            (F15Page::Offset(no, k), 4) if blank => self.f15.page = F15Page::RngBrg(no, k),
            (F15Page::RngBrg(no, k), 4) if blank => self.f15.page = F15Page::DirRng(no, k),
            (F15Page::DirRng(no, k), 4) if blank => self.f15.page = F15Page::Offset(no, k),
            // The range (NM) on PB2 and the magnetic bearing on PB3, from the offset to the point; DIR/RNG's N or S
            // and E or W distances in feet.
            (F15Page::RngBrg(no, k), 2 | 3) if !blank => {
                let d = self.offset(no, k)?;
                let max = if pb == 2 { 999.0 } else { 360.0 };
                let v: f64 = s.parse().ok().filter(|v: &f64| (0.0..=max).contains(v))?;
                let (mut rng, mut brg) = (d[0].hypot(d[1]), d[0].atan2(d[1]));
                if pb == 2 {
                    rng = v * NM;
                } else {
                    brg = (v + MAGV_E).to_radians();
                    // A millimetre of range keeps a bearing typed before its range.
                    rng = rng.max(1e-3);
                }
                self.set_offset(no, k, [rng * brg.sin(), rng * brg.cos()]);
            }
            (F15Page::DirRng(no, k), 2 | 3) if !blank => {
                let mut d = self.offset(no, k)?;
                let (axis, pos, neg) = if pb == 2 { (1, 'N', 'S') } else { (0, 'E', 'W') };
                let sign = if s.starts_with(pos) {
                    1.0
                } else if s.starts_with(neg) {
                    -1.0
                } else {
                    return Some(None);
                };
                let ft: u32 = s[1..].parse().ok().filter(|v| *v <= 999_999)?;
                d[axis] = sign * f64::from(ft) * FT;
                self.set_offset(no, k, d);
            }
            (F15Page::Point(no) | F15Page::Utm(no) | F15Page::UtmProg(no), 1) if !blank => {
                let v = parse_pt(s, self.home)?;
                Self::pt_index(nav, v)?;
                self.f15.page = match page {
                    F15Page::Utm(_) => F15Page::Utm(v),
                    _ if no == v => page,
                    _ => F15Page::Point(v),
                };
            }
            (F15Page::Point(no), 2 | 3) if !blank => {
                let i = Self::pt_index(nav, no)?;
                let mut p = nav.route[i];
                let [lon, lat] = utm36n_geo(p.e, p.n);
                let ll = if pb == 2 { [lon, parse_ll(s, 2)?] } else { [parse_ll(s, 3)?, lat] };
                [p.e, p.n] = utm36n(ll[0], ll[1]);
                return Some(Some(Effect::Edit(i, p)));
            }
            (F15Page::Utm(no) | F15Page::UtmProg(no), 3) if !blank => {
                // An even count of digits: the first half east, the second north, within the square (TO p. 1-112).
                let i = Self::pt_index(nav, no)?;
                if !s.len().is_multiple_of(2) || s.len() > 10 || !s.bytes().all(|c| c.is_ascii_digit()) {
                    return Some(None);
                }
                let h = s.len() / 2;
                let scale = 10f64.powi(5 - h as i32);
                let (de, dn): (f64, f64) = (s[..h].parse().ok()?, s[h..].parse().ok()?);
                let mut p = nav.route[i];
                let sq = if page == F15Page::Utm(no) { [0, 0] } else { self.f15.nav.utm_sq };
                let (_, e0, n0) = mgrs(p.e, p.n, sq);
                [p.e, p.n] = [e0 + de * scale, n0 + dn * scale];
                self.f15.nav.utm_sq = [0, 0];
                return Some(Some(Effect::Edit(i, p)));
            }
            (F15Page::Point(no) | F15Page::Utm(no), 7) if !blank => {
                let i = Self::pt_index(nav, no)?;
                let v: u32 = s.parse().ok().filter(|v| *v <= 30_000)?;
                return Some(Some(Effect::Edit(i, Stpt { elev_ft: f64::from(v), ..nav.route[i] })));
            }
            (F15Page::Point(no), 8) if !blank => {
                let v: u32 = s.parse().ok().filter(|v| *v <= 60_000)?;
                let m = &mut self.f15.nav.mer;
                m.retain(|x| x.0 != no);
                m.push((no, v));
            }
            (F15Page::Point(no) | F15Page::Utm(no), 9) if !blank => {
                let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
                let tot = parse_hms(&t)?;
                let i = Self::pt_index(nav, no)?;
                return Some(Some(Effect::Edit(i, Stpt { tos_s: Some(tot), ..nav.route[i] })));
            }
            (
                F15Page::PpSrc
                | F15Page::HudTitl
                | F15Page::Update(_)
                | F15Page::Tacan
                | F15Page::TcnProg
                | F15Page::Iff
                | F15Page::FlirBst
                | F15Page::Point(_)
                | F15Page::Utm(_)
                | F15Page::UtmProg(_)
                | F15Page::Offset(..)
                | F15Page::RngBrg(..)
                | F15Page::DirRng(..),
                _,
            ) => return ok(blank),
            _ => return None,
        }
        none
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ufc::f15::W15;
    use crate::ufc::{F15Key, Ins};

    fn nav() -> Nav {
        let [e, n] = utm36n(34.662601, 31.2334);
        Nav {
            e,
            n,
            alt_ft: 1000.0,
            ground_kt: 360.0,
            tod_s: 9.0 * 3600.0,
            ins: Ins { knob: 3, elapsed_s: 480.0, need_s: 480.0, aligned: true },
            route: (1..=3)
                .map(|i| Stpt { number: i, e, n: n + f64::from(i) * 10.0 * NM, elev_ft: 700.0, tos_s: None })
                .chain(std::iter::once(Stpt { number: 26, e, n, elev_ft: 700.0, tos_s: None }))
                .collect(),
            ..Nav::default()
        }
    }

    fn navigating() -> Air {
        let align = Align { knob: 3, ran_s: 480.0, need_s: 480.0, aligned: true, gc: true, ..Align::default() };
        Air { agl_ft: Some(300.0), align, ..Air::default() }
    }

    fn keys(u: &mut Ufc, n: &Nav, a: &Air, ks: &[i64]) -> Effect {
        let mut fx = Effect::None;
        for &k in ks {
            fx = u.f15_press(F15Key::from_id(k).unwrap(), n, a);
        }
        fx
    }

    fn lines(u: &Ufc, n: &Nav, a: &Air) -> Vec<String> {
        let l = u.f15_lines(n, a);
        for s in &l {
            assert_eq!(s.chars().count(), W15, "{l:?}");
        }
        l.to_vec()
    }

    #[test]
    fn sequence_point_names_and_entry() {
        assert_eq!((pt_name(3), pt_name(26), pt_name(30)), ("3A".into(), "M1".into(), "M5".into()));
        assert_eq!(
            (parse_pt("M2", 1), parse_pt("17A", 1), parse_pt("B", 2), parse_pt("M6", 1)),
            (Some(27), Some(17), Some(2), None)
        );
    }

    #[test]
    fn pp_source_submenu_entry_and_the_update_that_takes_it_out() {
        let mut u = Ufc::default();
        u.f15_ins_fit(0.8);
        let n = nav();
        let a = navigating();
        keys(&mut u, &n, &a, &[12, 12, 34]);
        assert_eq!(u.f15.page, F15Page::PpSrc);
        let l = lines(&u, &n, &a);
        assert!(
            l[0].starts_with(" INS")
                && l[1].starts_with("*MN")
                && l[2].starts_with("N31")
                && l[2].ends_with("HUD TITL"),
            "{l:?}"
        );
        keys(&mut u, &n, &a, &[31]);
        assert_eq!(u.f15.nav.ins.source, PpSource::Ins);
        // A latitude 1' north of the truth: the INS 1852 m off, and the steering's position with it.
        let [_, lat] = utm36n_geo(n.e, n.n);
        let typed =
            format!("{:02}{:05}", lat.floor() as i64, (((lat - lat.floor()) * 60.0 + 1.0) * 1000.0).round() as i64);
        for c in typed.bytes() {
            keys(&mut u, &n, &a, &[i64::from(c - b'0')]);
        }
        assert_eq!(keys(&mut u, &n, &a, &[33]), Effect::InsPp);
        let o = u.f15_ins_offset(&a.align);
        // 1' north along the meridian: the grid's convergence (about 0.9° here) turns it 28 m west on the UTM grid.
        assert!((o[1] - 1852.0).abs() < 25.0 && o[0].abs() < 40.0, "{o:?}");
        // OFLY over steer point M1 (the jet's place): the INS's 1 NM north found, ENTER takes it out.
        u.f15.page = F15Page::Updt;
        keys(&mut u, &n, &a, &[40]);
        let nm = Nav { stpt: 3, ..n.clone() };
        let l = lines(&u, &nm, &a);
        assert!(l[0].starts_with("OFLY M1") && l[0].ends_with("INS"), "{l:?}");
        keys(&mut u, &nm, &a, &[32]);
        let l = lines(&u, &nm, &a);
        assert!(l[2].starts_with("N 1.0 NM"), "{l:?}");
        assert!(l[3].starts_with("ALT +0 FT") && l[3].ends_with("ENTER"), "{l:?}");
        keys(&mut u, &nm, &a, &[37]);
        let o = u.f15_ins_offset(&a.align);
        assert!(o[0].hypot(o[1]) < 1.0, "{o:?}");
        // With MN PP keeping the INS's update is INV.
        u.f15.nav.ins.set_source(PpSource::Mn, true);
        keys(&mut u, &nm, &a, &[32]);
        assert!(lines(&u, &nm, &a)[2].starts_with("INV"));
        // HUD TITL takes a mission number on PB3.
        u.f15.page = F15Page::HudTitl;
        keys(&mut u, &n, &a, &[0, 5, 33]);
        assert_eq!(u.f15.nav.titl[2], "05");
        assert!(lines(&u, &n, &a)[2].starts_with("MSN 05"));
    }

    #[test]
    fn tacan_program_and_tcn_update() {
        let mut u = Ufc::default();
        u.f15_ins_fit(0.8);
        let n = Nav { alt_ft: 20_000.0, ..nav() };
        let a = navigating();
        keys(&mut u, &n, &a, &[12, 6, 2, 32, 32]);
        assert_eq!(u.f15.page, F15Page::Tacan);
        let l = lines(&u, &n, &a);
        assert!(l[0].starts_with(":TCN 62") && l[1].ends_with("PROGRAM") && l[2].starts_with("*T-R"), "{l:?}");
        keys(&mut u, &n, &a, &[39]);
        let l = lines(&u, &n, &a);
        assert!(l[1].starts_with("INDEX 1") && l[0].starts_with("TCN 75"), "Ramon's at index 1: {l:?}");
        keys(&mut u, &n, &a, &[32, 32]);
        assert!(lines(&u, &n, &a)[0].starts_with("TCN 62"), "index 3 Hatzerim");
        // The TCN update with the right coordinates: no difference; with Hatzerim's latitude 1' off: 1 NM.
        u.f15.nav.ins.set_source(PpSource::Ins, true);
        u.f15.page = F15Page::Update(3);
        let d = |u: &Ufc| u.tcn_fix(&n, &a).and_then(|f| f.d).unwrap();
        assert!(d(&u)[0].hypot(d(&u)[1]) < 1.0);
        u.f15.nav.tcn[2].as_mut().unwrap().lat += 1.0 / 60.0;
        assert!((d(&u)[1] + 1852.0).abs() < 30.0, "{:?}", d(&u));
        u.f15.nav.tcn[2] = None;
        assert_eq!(u.tcn_fix(&n, &a).and_then(|f| f.d), None, "no stored coordinates: INV");
    }

    #[test]
    fn iff_layout_phasing_and_emergency() {
        let mut u = Ufc::default();
        let n = nav();
        let a = navigating();
        keys(&mut u, &n, &a, &[12, 33]);
        let l = lines(&u, &n, &a);
        assert!(l[0].starts_with("PH-0 -IFF-") && l[0].ends_with("M4 A"), "{l:?}");
        assert!(
            l[1].starts_with("*MODE 1-00") && l[1].ends_with("MODE C*") && l[3].starts_with("*MODE 3-2000"),
            "{l:?}"
        );
        keys(&mut u, &n, &a, &[3, 4, 1, 34]);
        assert_eq!(u.xpdr.codes[2], 3410, "trailing zeros not required");
        // A phase from 09:00:00 with mode 2 only; phasing on applies it.
        keys(&mut u, &n, &a, &[38, 33]);
        keys(&mut u, &n, &a, &[8, 5, 9, 0, 0, 40]);
        keys(&mut u, &n, &a, &[38, 31]);
        assert!(u.f15.nav.iff.phasing && !u.f15.nav.iff.program);
        u.f15_step(0.1, &n, &a);
        assert_eq!(u.xpdr.on, [false, true, false, false]);
        assert!(lines(&u, &n, &a)[0].starts_with("*PH-1"));
        // EMERG: 7700; ejection zeroizes: the mode 4 caution.
        assert!(u.f15_iff_switch("master", 2));
        assert_eq!(u.f15_mode3(), 7700);
        assert!(!u.f15.nav.iff.mode4_caution());
        u.f15_iff_switch("eject", 1);
        assert!(u.f15.nav.iff.mode4_caution() && u.f15.nav.iff.secure_reply() == (false, false));
        assert!(!u.f15_iff_switch("nope", 1));
        u.f15_iff_switch("antenna", 0);
        assert!(u.f15.nav.iff.antenna_covers(10.0) && !u.f15.nav.iff.antenna_covers(-10.0));
    }

    #[test]
    fn mode_4_replies_light_the_light_by_the_switches() {
        let (mut u, n) = (Ufc::default(), Nav { alt_ft: 5_000.0, ..nav() });
        let mut a = navigating();
        // The light and the tone over a turn, over Hatzerim at 5,000 ft: every base in reach is below.
        let turn = |u: &mut Ufc, a: &Air| {
            let (mut light, mut tone) = (0, 0);
            for _ in 0..100 {
                u.f15_step(0.1, &n, a);
                light += i32::from(u.f15.nav.iff.reply_light());
                tone += i32::from(u.f15.nav.iff.reply_audio());
            }
            (light > 5, tone > 5)
        };
        assert_eq!(turn(&mut u, &a), (true, false), "LIGHT");
        u.f15_iff_switch("reply", 1);
        u.f15_iff_switch("master", 0);
        assert_eq!(turn(&mut u, &a), (true, true), "AUDIO; the master at LOW answers mode 4 as before");
        u.f15_iff_switch("reply", 0);
        assert_eq!(turn(&mut u, &a), (false, false));
        u.f15_iff_switch("reply", 2);
        u.f15_iff_switch("m4", 0);
        turn(&mut u, &a);
        assert_eq!(turn(&mut u, &a), (false, false), "MODE 4 OUT");
        u.f15_iff_switch("m4", 2);
        // The base is under the jet: the lower antenna, or the upper one flying upside down.
        for (antenna, roll, want) in [(0, 0.0, false), (2, 0.0, true), (0, 180.0, true), (2, 180.0, false)] {
            u.f15_iff_switch("antenna", antenna);
            a.attitude[1] = roll;
            turn(&mut u, &a);
            assert_eq!(turn(&mut u, &a).0, want, "antenna {antenna}, roll {roll}");
        }
    }

    #[test]
    fn point_data_utm_mer_and_flir_boresight() {
        let mut u = Ufc::default();
        let n = nav();
        let a = Air { flir: Some(3), ..navigating() };
        u.f15.page = F15Page::Point(1);
        let l = lines(&u, &n, &a);
        assert!(
            l[0].starts_with("STR 1A")
                && l[1].ends_with("TOT OFF")
                && l[3].starts_with("UTM")
                && l[3].ends_with("700'"),
            "{l:?}"
        );
        keys(&mut u, &n, &a, &[5, 0, 0, 38]);
        assert!(lines(&u, &n, &a)[2].ends_with("MER 500'"));
        keys(&mut u, &n, &a, &[34]);
        let l = lines(&u, &n, &a);
        assert!(l[1].starts_with("36R") && l[3].starts_with("LAT/LONG"), "{l:?}");
        // A UTM entry: 12300 m east, 45600 m north in the point's square.
        let fx = keys(&mut u, &n, &a, &[1, 2, 3, 4, 5, 6, 33]);
        let Effect::Edit(0, p) = fx else { panic!("{fx:?}") };
        assert_eq!(((p.e % 100_000.0).round(), (p.n % 100_000.0).round()), (12_300.0, 45_600.0));
        keys(&mut u, &n, &a, &[38]);
        assert_eq!(u.f15.page, F15Page::UtmProg(1));
        assert!(lines(&u, &n, &a)[3].starts_with("INC"));
        // NAV FLIR boresight: PB9 from NAV FLIR, 2.5 mr up.
        u.f15.page = F15Page::NavFlir;
        keys(&mut u, &n, &a, &[39, 2, 41, 5, 33]);
        assert_eq!((u.f15.page, u.f15.nav.bst), (F15Page::FlirBst, [0.0, 2.5]));
        keys(&mut u, &n, &a, &[34, 39]);
        assert_eq!((u.f15.page, u.f15.nav.bst), (F15Page::NavFlir, [0.0, 0.0]));
    }

    #[test]
    fn an_offset_point_takes_its_range_bearing_and_direction() {
        let mut u = Ufc::default();
        let (n, a) = (nav(), navigating());
        let typed = |u: &mut Ufc, t: &str, pb: i64| {
            u.scratch = t.into();
            keys(u, &n, &a, &[30 + pb]);
        };
        u.f15.page = F15Page::Point(2);
        typed(&mut u, "2.01", 1);
        assert_eq!(u.f15.page, F15Page::Offset(2, 1));
        keys(&mut u, &n, &a, &[34]);
        typed(&mut u, "10", 2);
        typed(&mut u, "90", 3);
        let l = lines(&u, &n, &a);
        assert!(
            l[0].starts_with("OFS 2.01A") && l[1].starts_with("RNG 10.0NM") && l[2].starts_with("BRG 090"),
            "{l:?}"
        );
        keys(&mut u, &n, &a, &[34]);
        typed(&mut u, "S1000", 2);
        let d = u.offset(2, 1).unwrap();
        assert!((d[1] + 1000.0 * FT).abs() < 0.1, "{d:?}");
        let l = lines(&u, &n, &a);
        assert!(l[1].starts_with("N/S S1000 FT") && l[2].starts_with("E/W E"), "{l:?}");
        // A bearing typed before its range is kept.
        typed(&mut u, "2.02", 1);
        u.f15.page = F15Page::RngBrg(2, 2);
        typed(&mut u, "90", 3);
        typed(&mut u, "10", 2);
        let l = lines(&u, &n, &a);
        assert!(l[2].starts_with("BRG 090"), "{l:?}");
        u.f15.page = F15Page::Offset(2, 1);
        // A point's own number goes back to it; an offset of a point not in the route is refused.
        typed(&mut u, "2", 1);
        assert_eq!(u.f15.page, F15Page::Point(2));
        typed(&mut u, "9.01", 1);
        assert_eq!(u.f15.page, F15Page::Point(2));
    }
}
