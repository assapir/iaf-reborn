//! The F-15E's up-front controls (UFC) on the F-15I Ra'am: six 20-character rows, ten option buttons beside them (PB1
//! to PB5 down the left, PB6 to PB10 up the right: TO 1F-15E-1 fig. 1-20's numbering, counter-clockwise), the keypad
//! (0–9 with the letters under SHF, the decimal point, CLR, DATA, MENU, MARK, SHF, A/P, I/P), the two UHF channel
//! knobs, GREC C/M and EMIS LMT (TO 1F-15E-1 figs. 1-18 to 1-20, pp. 1-60 to 1-67; docs/f15i.md §4.5).
//!
//! The pages are the TO's DATA 1, DATA 2, MENU 1 and MENU 2 and the submenus of the systems the sim has: TACAN, IFF,
//! UHF 1, UHF 2, POINT DATA (latitude / longitude), the autopilot, AAI, NAV FLIR and the updates. They run on the
//! F-16's state (`Ufc`): the TACAN, ILS, radios, transponder, LAW height (`alow_ft`) and the route through `Nav` and
//! `Effect`; the autopilot and the navigation pod through `Air` and `Effect`. The rows of systems the sim does not have
//! (KY-58, BOTH TX, PP keeping, A/G DLVRY, the radios' anti-jam) stay blank (docs/f15i.md §4.5). Each option is
//! entered by typing into the scratchpad and pressing the button beside it; a button pressed with an empty scratchpad
//! opens its submenu or steps its option (TO p. 1-65).

use super::{Effect, MARK_FIRST, MARKS, NM, Nav, Radio, Stpt, UHF_PRESETS, Ufc, deg_min, parse_deg_min, parse_hms};
use crate::frame::{utm36n, utm36n_geo};

/// The width of a row.
pub const W15: usize = 20;
/// The rows.
pub const ROWS: usize = 6;
/// ENTR, then a digit within this long (s), presses that option button (the keyboard's way to them; ours).
pub const CHORD_S: f64 = 2.0;
/// An IFF code entered shows this long (s) on MENU 1 before only the modes show again (TO p. 1-64).
pub const IFF_CODE_S: f64 = 5.0;

/// A UFC page.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum F15Page {
    #[default]
    Data1,
    Data2,
    Menu1,
    Menu2,
    Tacan,
    Iff,
    /// UHF 1 (false) or UHF 2 (true).
    Uhf(bool),
    /// POINT DATA (LAT/LONG) of steerpoint number n.
    Point(u8),
    /// The autopilot submenu (MENU 1 PB9, the A/P key).
    Ap,
    /// The AAI submenu (MENU 1 PB8).
    Aai,
    /// The NAV FLIR submenu (MENU 1 PB7).
    NavFlir,
    /// The update select submenu (MENU 2 PB9).
    Updt,
    /// An update submenu: 0 OFLY, 1 HUD, 2 ALT, 3 TCN (fig. 1-20: UPDT SEL's PB10 to PB7).
    Update(u8),
}

/// The update submenus' names (fig. 1-20).
const UPDATES: [&str; 4] = ["OFLY", "HUD", "ALT", "TCN"];

impl F15Page {
    pub fn name(self) -> &'static str {
        match self {
            F15Page::Data1 => "DATA 1",
            F15Page::Data2 => "DATA 2",
            F15Page::Menu1 => "MENU 1",
            F15Page::Menu2 => "MENU 2",
            F15Page::Tacan => "TACAN",
            F15Page::Iff => "IFF",
            F15Page::Uhf(false) => "UHF 1",
            F15Page::Uhf(true) => "UHF 2",
            F15Page::Point(_) => "POINT DATA",
            F15Page::Ap => "AUTOPILOT",
            F15Page::Aai => "AAI",
            F15Page::NavFlir => "NAV FLIR",
            F15Page::Updt => "UPDATE",
            F15Page::Update(_) => "UPDATE DATA",
        }
    }
}

/// A UFC key.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum F15Key {
    /// An option button, 1–10.
    Pb(u8),
    Digit(u8),
    Dot,
    Clr,
    Data,
    Menu,
    Mark,
    Shf,
    Ap,
    Ip,
    Emis,
    /// GREC C/M left (false) or right (true): preset channel or manual frequency on that radio.
    Grec(bool),
    /// A UHF channel knob, left (false) or right (true), a click either way.
    Knob(bool, i8),
    /// ENTR, the keyboard's: the next digit within [`CHORD_S`] presses that option button (0 = PB10).
    Chord,
}

impl F15Key {
    /// Command 250's numbers, the F-16 ICP's keys standing for the UFC's (docs/f15i.md §4.5): 0–9 the digits, 10
    /// ENTR (the option-button chord), 11 RCL (CLR), 12 LIST (MENU), 13 COM1 (PB5, UHF 1), 14 COM2 (PB6, UHF 2), 16
    /// DCS up (MARK), 18 RTN (DATA), 20 / 21 INC / DEC (the left channel knob); the 3D cockpit's own: 31–40 PB1–PB10,
    /// 41 the decimal point, 42 SHF, 43 A/P, 44 I/P, 45 EMIS LMT, 46 / 47 GREC C/M left / right, 48 / 49 the right
    /// channel knob up / down, 50 MARK.
    pub fn from_id(i: i64) -> Option<F15Key> {
        Some(match i {
            0..=9 => F15Key::Digit(i as u8),
            10 => F15Key::Chord,
            11 => F15Key::Clr,
            12 => F15Key::Menu,
            13 => F15Key::Pb(5),
            14 => F15Key::Pb(6),
            16 | 50 => F15Key::Mark,
            18 => F15Key::Data,
            20 => F15Key::Knob(false, 1),
            21 => F15Key::Knob(false, -1),
            31..=40 => F15Key::Pb((i - 30) as u8),
            41 => F15Key::Dot,
            42 => F15Key::Shf,
            43 => F15Key::Ap,
            44 => F15Key::Ip,
            45 => F15Key::Emis,
            46 => F15Key::Grec(false),
            47 => F15Key::Grec(true),
            48 => F15Key::Knob(true, 1),
            49 => F15Key::Knob(true, -1),
            _ => return None,
        })
    }
}

/// The UFC's own state; the systems' state is the `Ufc`'s.
#[derive(Clone, Debug, PartialEq)]
pub struct F15 {
    pub page: F15Page,
    /// DATA 1's PB1: 0 bearing / range to the steerpoint, 1 time to go (ETE), 2 time of arrival (ETA).
    pub pb1: u8,
    /// DATA 1's PB7: the wind in place of the clock.
    pub wind: bool,
    /// The HUD's and ADI's speed: 0 calibrated (C), 1 true (T), 2 ground speed (G) (DATA 1 PB3 / PB4).
    pub speed: u8,
    /// The radar altitude on the HUD and ADI (DATA 1 PB8).
    pub ralt: bool,
    /// DATA 2: ETE in place of ETA (PB9), bearing / range in place of the fuel (PB10).
    pub ete: bool,
    pub brg: bool,
    /// DATA 2's CG selected (PB4, `*`): the command ground speed on the HUD under the AoA (TO p. 1-63).
    pub cg: bool,
    /// LAW enabled (MENU 1 PB1); its height is the `Ufc`'s `alow_ft`.
    pub law: bool,
    /// The ILS receiver on (MENU 2 PB3).
    pub ils_on: bool,
    /// EMIS LMT on.
    pub emis: bool,
    /// SHF pressed: the next key gives its upper case.
    pub shift: bool,
    /// CLR's pushes in a row: 0–4 (3 blanks the top four rows, 4 all six).
    pub clr: u8,
    /// ENTR pressed at this time of day (s): the next digit is an option button.
    pub chord_at: Option<f64>,
    /// The IFF mode and code just entered, shown on MENU 1 until then (time of day, s).
    pub iff_shown: Option<(u8, f64)>,
    /// GREC C/M: each radio's manual frequency kept while it is on its preset (kHz).
    pub manual: [Option<u32>; 2],
    /// UHF 2's state (UHF 1 is the `Ufc`'s `uhf`).
    pub uhf2: Radio,
    /// UHF 1's automatic direction finding (fig. 1-41: its submenu's PB2; the HSI's ADF symbol, `Ufc::adf`).
    pub adf: bool,
    /// The autopilot submenu's NAV steer mode selected: coupled when the A/P key engages (TO p. 1-30, preselection).
    pub ap_nav: bool,
    /// The AAI's mode (1–3) and each mode's code (octal digits, as the IFF's), kept: the sim's interrogator answers
    /// by side, not by code.
    pub aai: u8,
    pub aai_codes: [u16; 3],
    /// JTIDS voice code and mission code, kept (TO p. 1-65: "provisions only").
    pub jvc: String,
    pub jmc: String,
}

impl Default for F15 {
    fn default() -> Self {
        F15 {
            page: F15Page::Data1,
            pb1: 0,
            wind: false,
            speed: 0,
            ralt: true,
            ete: false,
            brg: false,
            cg: false,
            law: false,
            ils_on: true,
            emis: false,
            shift: false,
            clr: 0,
            chord_at: None,
            iff_shown: None,
            manual: [None; 2],
            uhf2: Radio { preset: 2, manual: None },
            adf: false,
            ap_nav: false,
            aai: 3,
            aai_codes: [0; 3],
            jvc: String::new(),
            jmc: String::new(),
        }
    }
}

/// The F-15's view of the jet beyond `Nav`: the speeds, the radar altitude, the autopilot and the navigation pod.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Air {
    pub kcas: f64,
    pub ktas: f64,
    /// The radar altimeter's height (ft), None when it is off or out of track.
    pub agl_ft: Option<f64>,
    /// The autopilot's mode: 0 off, 1 level, 2 NAV (shared/controls/autopilot.gd).
    pub ap: u8,
    /// The TF RDR switch (0 OFF, 1 STBY, 2 ON), None without a terrain-following radar.
    pub tf_rdr: Option<u8>,
    /// The TFR follows the terrain (nav_pod.rs `operating`), in its mode `tf_mode` (NORM, WX, LPI, VLC).
    pub tf_operating: bool,
    pub tf_mode: String,
    /// The NAV FLIR's state (0 off, 1 warming up, 2 STBY, 3 OPER; nav_pod::flir_state), None without one; its
    /// polarity.
    pub flir: Option<u8>,
    pub black_hot: bool,
}

/// One row: `l` from the left, `r` to the right edge.
fn row(l: &str, r: &str) -> String {
    let l: String = l.chars().take(W15).collect();
    let room = W15 - l.chars().count();
    let r: String = r.chars().rev().take(room).collect::<Vec<_>>().into_iter().rev().collect();
    format!("{l}{r:>room$}")
}

/// hhmmss of seconds of the day (the TO's "ETA 102954").
fn hhmmss(s: f64) -> String {
    let t = s.rem_euclid(86_400.0).floor() as i64;
    format!("{:02}{:02}{:02}", t / 3600, t / 60 % 60, t % 60)
}

/// A radio's frequency as the UFC shows it: `U` and MHz to three places.
fn freq(khz: u32) -> String {
    format!("U{}.{:03}", khz / 1000, khz % 1000)
}

/// A number typed with or without its decimal point, in thousandths (`226.125` and `226125` both 226125; `109.7`
/// 109700). Letters (SHF's) are not a number.
fn milli(s: &str, int_digits: usize) -> Option<u32> {
    if s.is_empty() || !s.bytes().all(|c| c.is_ascii_digit() || c == b'.') {
        return None;
    }
    match s.split_once('.') {
        Some((i, f)) if !f.contains('.') && f.len() <= 3 && !i.is_empty() => {
            Some(i.parse::<u32>().ok()? * 1000 + format!("{f:0<3}").parse::<u32>().ok()?)
        }
        Some(_) => None,
        None if s.len() > int_digits => format!("{s:0<width$}", width = int_digits + 3)[..int_digits + 3].parse().ok(),
        None => Some(s.parse::<u32>().ok()? * 1000),
    }
}

/// A TF set clearance the TFR has (ft).
fn iaf_scp(v: f64) -> bool {
    crate::nav_pod::SCP_FT.contains(&v)
}

/// MENU 1's and the autopilot submenu's status (TO p. 1-30): A/P, A/P HDG (the sim's level mode: heading hold and a
/// level path), A/P NAV.
fn ap_status(ap: u8) -> String {
    ["A/P", "A/P HDG", "A/P NAV"][usize::from(ap.min(2))].into()
}

impl Ufc {
    /// DATA 2's points from the line-of-sight point on: each one's (time, distance) along the route from the jet.
    fn along(nav: &Nav) -> Vec<(f64, f64)> {
        let (mut at, mut t, mut d) = ([nav.e, nav.n], 0.0, 0.0);
        let mut along = Vec::new();
        for p in nav.route.iter().skip(nav.stpt) {
            let m = (p.e - at[0]).hypot(p.n - at[1]);
            at = [p.e, p.n];
            d += m;
            t += nav.time_for(m).unwrap_or(f64::INFINITY);
            along.push((t, d));
        }
        along
    }

    /// The point DATA 2 shows second: the next after the line-of-sight point with a time over it, else the next one.
    fn data2_next(nav: &Nav) -> usize {
        let i = nav.stpt;
        (i + 1..nav.route.len()).find(|&k| nav.route[k].tos_s.is_some()).unwrap_or(i + 1)
    }

    /// The command ground speed (kt) to make DATA 2's next point at its time over it; None without one or past it.
    fn cg_kt(nav: &Nav, along: &[(f64, f64)]) -> Option<i64> {
        let k = Self::data2_next(nav);
        let tot = nav.route.get(k)?.tos_s.filter(|t| *t > nav.tod_s)?;
        let &(_, dk) = along.get(k - nav.stpt)?;
        Some((dk / NM / (tot - nav.tod_s) * 3600.0).round() as i64)
    }

    /// The HUD's CG under the AoA (TO p. 1-63): the command ground speed while DATA 2's CG is selected.
    pub fn f15_cg(&self, nav: &Nav) -> Option<i64> {
        if self.f15.cg { Self::cg_kt(nav, &Self::along(nav)) } else { None }
    }

    /// The UFC's six rows of [`W15`] characters.
    pub fn f15_lines(&self, nav: &Nav, air: &Air) -> [String; ROWS] {
        let f = &self.f15;
        let mut r: [String; ROWS] = std::array::from_fn(|_| String::new());
        let str_row = || format!("STR {}", nav.selected().map_or("--".to_string(), |p| format!("{}A", p.number)));
        match f.page {
            F15Page::Data1 => {
                let l1 = match (nav.selected(), f.pb1) {
                    (None, _) => String::new(),
                    (Some(p), k) => {
                        let (b, d) = nav.to(p.e, p.n);
                        match (k, nav.time_for(d)) {
                            (0, _) => format!("{:03}/{:.1}", b.round() as i64 % 360, d / NM),
                            (1, Some(t)) => format!("ETE {}", hhmmss(t)),
                            (2, Some(t)) => format!("ETA {}", hhmmss(nav.tod_s + t)),
                            _ => "ETE ------".into(),
                        }
                    }
                };
                let star = |on: bool, s: String| if on { format!("*{s}") } else { s };
                let ralt = air.agl_ft.map_or("R".into(), |h| format!("R {}", (h / 10.0).round() as i64 * 10));
                r[0] = row(&l1, &str_row());
                r[1] = row(&format!("C {}", air.kcas.round() as i64), &format!("B {}", nav.alt_ft.round() as i64));
                r[2] = row(&star(f.speed == 1, format!("T {}", air.ktas.round() as i64)), &star(f.ralt, ralt));
                let r4 = if f.wind {
                    format!("W {:03}/{}", nav.wind_from_deg.round() as i64 % 360, nav.wind_kt.round() as i64)
                } else {
                    format!("TIME {}", super::hms(nav.tod_s))
                };
                r[3] = row(&star(f.speed == 2, format!("G {}", nav.ground_kt.round() as i64)), &r4);
            }
            F15Page::Data2 => {
                // The line-of-sight point (the steerpoint) and the next one with a time over it, else the next one;
                // their times and distances along the route from the jet.
                let i = nav.stpt;
                let along = Self::along(nav);
                let fuel = |t: f64| match t.is_finite() {
                    true => format!(
                        "{} LBS",
                        ((nav.fuel_lbs - nav.fuel_pph * t / 3600.0).max(0.0) / 10.0).round() as i64 * 10
                    ),
                    false => "---- LBS".into(),
                };
                let clock = |t: f64| if t.is_finite() { hhmmss(t) } else { "------".into() };
                if let (Some(p), Some(&(t1, _))) = (nav.route.get(i), along.first()) {
                    let (b, dist) = nav.to(p.e, p.n);
                    let rhs = if f.brg { format!("{:03}/{:.1}", b.round() as i64 % 360, dist / NM) } else { fuel(t1) };
                    r[0] = row(&format!("SP {}A", p.number), &rhs);
                    let when =
                        if f.ete { format!("ETE {}", clock(t1)) } else { format!("ETA {}", clock(nav.tod_s + t1)) };
                    r[1] = row(&format!("G {}", nav.ground_kt.round() as i64), &when);
                    let k = Self::data2_next(nav);
                    if let (Some(q), Some(&(tk, _))) = (nav.route.get(k), along.get(k - i)) {
                        r[2] = row(&format!("SP {}A", q.number), &fuel(tk));
                        // The command ground speed that makes the time over it; `*` selected for the HUD.
                        let cg = |v: &str| format!("{}CG{v}", if f.cg { "*" } else { "" });
                        r[3] = match (q.tos_s, Self::cg_kt(nav, &along)) {
                            (Some(tot), Some(v)) => row(&cg(&v.to_string()), &format!("TOT {}", hhmmss(tot))),
                            (Some(tot), None) => row(&cg("---"), &format!("TOT {}", hhmmss(tot))),
                            (None, _) => row(&cg(" OFF"), &format!("TOA {}", clock(nav.tod_s + tk))),
                        };
                    }
                }
            }
            F15Page::Menu1 => {
                let colon = |on: bool| if on { ":" } else { " " };
                let modes: Vec<&str> =
                    ["1", "2", "3", "C"].into_iter().zip(self.xpdr.on).filter(|m| m.1).map(|m| m.0).collect();
                let iff = match f.iff_shown {
                    Some((m, until)) if nav.tod_s < until => {
                        let c = self.xpdr.codes[usize::from(m - 1)];
                        format!("{}IFF {m}-{:0w$}", colon(true), c, w = if m == 1 { 2 } else { 4 })
                    }
                    _ => format!("{}IFF {}", colon(!modes.is_empty()), modes.join("/")),
                };
                r[0] =
                    row(&format!("{}LAW {}", if f.law { "*" } else { " " }, self.alow_ft.round() as i64), &str_row());
                r[1] = row(
                    &format!("{}TCN {}{}", colon(self.tcn_on), self.tcn_chan, if self.tcn_y { 'Y' } else { 'X' }),
                    &ap_status(air.ap),
                );
                // The AAI's mode and code, its colon after it, a space from the IFF's: with too little room the colon
                // gives way, then the code's last digits (fig. 1-19 shows "AAI3-432 :" for 3-4321).
                let aai = nav.ews.as_ref().filter(|e| e.aiff).map(|_| {
                    let m = f.aai;
                    let a = format!("AAI{m}-{:0w$}", f.aai_codes[usize::from(m - 1)], w = if m == 1 { 2 } else { 4 });
                    let room = W15 - iff.chars().count() - 1;
                    if a.len() < room { a + ":" } else { a[..a.len().min(room)].to_string() }
                });
                r[2] = row(&iff, &aai.unwrap_or_default());
                // TF (TO p. 1-64): blank OFF, N/R not ready, STBY, or the mode; N-F the NAV FLIR's (ours: N/R while
                // it warms up). Each with a colon while the pod has power.
                let pod_on = air.flir.is_some_and(|v| v > 0);
                let tf = air.tf_rdr.map(|sw| {
                    let st = match sw {
                        0 => "",
                        1 => "STBY",
                        _ if air.tf_operating => air.tf_mode.as_str(),
                        _ => "N/R",
                    };
                    format!("{}TF {st}", colon(pod_on))
                });
                let nf = air.flir.map(|v| {
                    format!(
                        "N-F {}{}",
                        ["", "N/R", "STBY", "NORM"][usize::from(v.min(3))],
                        if pod_on { ":" } else { "" }
                    )
                });
                r[3] = row(&tf.unwrap_or_default(), &nf.unwrap_or_default());
            }
            F15Page::Menu2 => {
                // JVC and JMC (provisions only, TO p. 1-65): kept, the colon with the data link on (the JTIDS knob
                // not at OFF). A/G DLVRY, PP keeping, KY-58 and BOTH TX are blank (docs/f15i.md §4.5).
                let jtids = nav.ews.as_ref().is_some_and(|e| e.dl);
                let mhz = self.ils_khz;
                r[0] = row(&format!("{}JVC {}", if jtids { ":" } else { " " }, f.jvc), "");
                r[1] = row("", "UPDT SEL");
                r[2] = row(
                    &format!("{}ILS {}.{:02}", if f.ils_on { ":" } else { " " }, mhz / 1000, mhz % 1000 / 10),
                    &format!("JMC {}", f.jmc),
                );
            }
            F15Page::Ap => {
                // TO p. 1-30: the status centred on the top line, the HSI's steer mode on line 2 (the sim's autopilot
                // couples NAV only), ALT HOLD and its source: the sim's level mode holds a level path on the
                // barometric altitude (inferred).
                let st = ap_status(air.ap);
                r[0] = format!("{st:^W15$}");
                r[1] = row(if f.ap_nav { "*NAV" } else { " NAV" }, "");
                r[2] = row(if air.ap == 1 { "*ALT HOLD" } else { " ALT HOLD" }, "BARO");
            }
            F15Page::Aai => {
                let on = nav.ews.as_ref().is_some_and(|e| e.aiff);
                r[0] = row(&format!("{}AAI", if on { ":" } else { " " }), "");
                for (k, w) in [2, 4, 4].into_iter().enumerate() {
                    let m = k as u8 + 1;
                    r[k + 1] = row(&format!("{}M{m} {:0w$}", if f.aai == m { "*" } else { " " }, f.aai_codes[k]), "");
                }
            }
            F15Page::NavFlir => {
                // Ours (the layout is TO 1F-15E-34's): power, STBY / OPER and the polarity.
                let v = air.flir.unwrap_or(0);
                r[0] = row(&format!("{}NAV FLIR", if v > 0 { ":" } else { " " }), "");
                r[1] = row(if v == 3 { "*OPER  STBY" } else { " OPER *STBY" }, "");
                r[2] = row(if air.black_hot { " WHOT *BHOT" } else { "*WHOT  BHOT" }, "");
            }
            F15Page::Updt => {
                for (k, u) in UPDATES.into_iter().enumerate() {
                    r[k] = row("", u);
                }
            }
            F15Page::Update(k) => {
                // TO p. 2-25: the point (OFLY, HUD, ALT) or the TACAN channel (TCN) on line 2, the source on PB10 (INS:
                // the sim has no mission navigator), the difference found: N/S and E/W in feet under 3000 ft, and the
                // altitude's (OFLY, ALT). ENTER on PB7 accepts them (p. 2-25 "To accept the update, ENTER button";
                // its place fig. 1-39's). The sim's INS keeps its position exactly: every update finds no difference,
                // so accepting it changes nothing (as the F-16's FIX).
                let no = nav.selected().map_or("--".into(), |p| format!("{}A", p.number));
                r[0] = row(&format!("{} UPDT", UPDATES[usize::from(k.min(3))]), "INS");
                r[1] = match k {
                    3 => row(&format!("TCN {}{}", self.tcn_chan, if self.tcn_y { 'Y' } else { 'X' }), ""),
                    _ => row(&format!("PT {no}"), ""),
                };
                if k != 2 {
                    r[2] = row("N 0 FT", "E 0 FT");
                }
                r[3] = row(if k == 0 || k == 2 { "ALT 0 FT" } else { "" }, "ENTER");
            }
            F15Page::Tacan => {
                let star = |m: u8, s: &str| format!("{}{s}", if self.tcn_mode == m { "*" } else { " " });
                r[0] = row(
                    &format!(
                        "{}TCN {}{}",
                        if self.tcn_on { ":" } else { " " },
                        self.tcn_chan,
                        if self.tcn_y { 'Y' } else { 'X' }
                    ),
                    &star(1, "T/R"),
                );
                r[1] = row(if self.tcn_on { "*ON  OFF" } else { " ON *OFF" }, &star(2, "A/A"));
                r[2] = row(if self.tcn_y { " X *Y" } else { "*X  Y" }, &star(0, "REC"));
                if let Some((name, b, d)) = self.tacan(nav) {
                    let rng = if d > 0.0 { format!("/{:.1}", d / NM) } else { String::new() };
                    r[3] = row(name, &format!("{:03}{rng}", b.round() as i64 % 360));
                }
            }
            F15Page::Iff => {
                for (k, (m, w)) in [("1", 2), ("2", 4), ("3", 4)].into_iter().enumerate() {
                    let on = if self.xpdr.on[k] { "*" } else { " " };
                    r[k] = row(&format!("{on}M{m} {:0w$}", self.xpdr.codes[k]), "");
                }
                r[3] = row(
                    &format!("{}MC", if self.xpdr.on[3] { "*" } else { " " }),
                    if self.xpdr.ident(nav.tod_s) { "I/P" } else { "" },
                );
            }
            F15Page::Uhf(two) => {
                // Fig. 1-41: the radio on (colon), its preset channel and that channel's frequency; ADF on UHF 1's
                // PB2 (UHF 2's has none), `*` on. WB / NB, AJ, -HQ- and TOD are blank: the sim has no anti-jam radio
                // (docs/f15i.md §4.5).
                let radio = if two { f.uhf2 } else { self.uhf };
                let p = Radio { manual: None, ..radio };
                r[0] = row(
                    &format!(":U{} CHAN-{}", if two { 2 } else { 1 }, radio.preset),
                    &freq(p.khz(&UHF_PRESETS))[1..],
                );
                if !two {
                    r[1] = row(if f.adf { "*ADF" } else { " ADF" }, "");
                }
            }
            F15Page::Point(no) => {
                r[0] = row(&format!("PT {no}A"), "LAT/LONG");
                if let Some(p) = nav.route.iter().find(|p| p.number == no) {
                    let [lon, lat] = utm36n_geo(p.e, p.n);
                    r[1] = row(&deg_min(lat, 'N', 'S', 2), "");
                    r[2] = row(&deg_min(lon, 'E', 'W', 3), "");
                    let el = if p.elev_ft.is_finite() {
                        format!("ELEV {}", p.elev_ft.round() as i64)
                    } else {
                        "ELEV".into()
                    };
                    r[3] = row(&el, &p.tos_s.map_or(String::new(), |t| format!("TOT {}", hhmmss(t))));
                }
            }
        }
        // The radios (row 5, every page), the channels and the scratchpad (row 6; inferred: fig. 1-18 shows a channel
        // by each knob and the scratchpad between them).
        let chan = |r: Radio| if r.manual.is_some() { "M".to_string() } else { r.preset.to_string() };
        r[4] = row(&freq(self.uhf.khz(&UHF_PRESETS)), &freq(f.uhf2.khz(&UHF_PRESETS)));
        let ch1 = chan(self.uhf);
        let ch2 = chan(f.uhf2);
        let room = W15 - ch1.len() - ch2.len() - 1;
        r[5] = format!(
            "{ch1}{:>room$} {ch2}",
            self.scratch.chars().rev().take(room).collect::<Vec<_>>().into_iter().rev().collect::<String>()
        );
        let blank = match f.clr {
            3 => 4,
            4 => ROWS,
            _ => 0,
        };
        for (k, l) in r.iter_mut().enumerate() {
            *l = if k < blank { " ".repeat(W15) } else { row(l, "") };
        }
        r
    }

    /// A UFC key.
    pub fn f15_press(&mut self, key: F15Key, nav: &Nav, air: &Air) -> Effect {
        // ENTR then a digit within CHORD_S: that option button.
        let key = match (key, self.f15.chord_at.take()) {
            (F15Key::Digit(d), Some(at)) if nav.tod_s - at <= CHORD_S => F15Key::Pb(if d == 0 { 10 } else { d }),
            (k, _) => k,
        };
        // CLR's fourth push leaves MARK, A/P, DATA, MENU, I/P and EMIS LMT working; after its third, one of the top
        // eight option buttons brings the rows back (TO p. 1-60).
        match (self.f15.clr, key) {
            (4, F15Key::Clr | F15Key::Data | F15Key::Menu | F15Key::Mark | F15Key::Ap | F15Key::Ip | F15Key::Emis) => {}
            (4, _) => return Effect::None,
            (3, F15Key::Pb(1..=4 | 7..=10)) => {
                // With data in the scratchpad the entry is invalid (the TO: it flashes) and the rows stay blank.
                if self.scratch.is_empty() {
                    self.f15.clr = 0;
                }
                return Effect::None;
            }
            _ => {}
        }
        if matches!(key, F15Key::Pb(_) | F15Key::Data | F15Key::Menu | F15Key::Mark | F15Key::Ap | F15Key::Ip)
            || (self.f15.clr < 3 && matches!(key, F15Key::Digit(_) | F15Key::Dot | F15Key::Shf))
        {
            self.f15.clr = 0;
        }
        let shift = std::mem::take(&mut self.f15.shift);
        match key {
            F15Key::Chord => {
                self.f15.chord_at = Some(nav.tod_s);
                Effect::None
            }
            F15Key::Digit(d) => {
                // SHF: the letter or sign on the key (fig. 1-18: A 1, N 2, B 3, W 4, M 5, E 6, : 7, S 8, C 9, - 0).
                let c = if shift { b"-ANBWME:SC"[usize::from(d)] as char } else { (b'0' + d) as char };
                if self.scratch.chars().count() < 12 {
                    self.scratch.push(c);
                }
                Effect::None
            }
            F15Key::Dot => {
                if self.scratch.chars().count() < 12 {
                    self.scratch.push('.');
                }
                Effect::None
            }
            F15Key::Shf => {
                self.f15.shift = !shift;
                Effect::None
            }
            F15Key::Clr => {
                // 1st push the last character, 2nd the scratchpad, 3rd the top four rows, 4th all six.
                // After the third, the rows stay blank while it clears data typed since (the TO: "if data is
                // displayed, the CLR key blanks the scratchpad only").
                let typed = !self.scratch.is_empty();
                if self.f15.clr == 0 {
                    self.scratch.pop();
                } else {
                    self.scratch.clear();
                }
                if !(self.f15.clr == 3 && typed) {
                    self.f15.clr = (self.f15.clr + 1).min(4);
                }
                Effect::None
            }
            F15Key::Data => {
                self.f15.page = if self.f15.page == F15Page::Data1 { F15Page::Data2 } else { F15Page::Data1 };
                Effect::None
            }
            F15Key::Menu => {
                self.f15.page = if self.f15.page == F15Page::Menu1 { F15Page::Menu2 } else { F15Page::Menu1 };
                Effect::None
            }
            F15Key::Mark => {
                // A markpoint at the jet's position (overfly), its point data shown.
                let number = MARK_FIRST + self.next_mark;
                self.next_mark = (self.next_mark + 1) % MARKS;
                self.f15.page = F15Page::Point(number);
                Effect::Mark(Stpt { number, e: nav.e, n: nav.n, elev_ft: f64::NAN, tos_s: None })
            }
            F15Key::Ip => {
                self.ident(nav.tod_s);
                Effect::None
            }
            F15Key::Ap => {
                // TO p. 1-30: the basic autopilot engaged (with the NAV steer mode preselected, coupled), the autopilot
                // submenu shown.
                self.f15.page = F15Page::Ap;
                if air.ap == 0 { Effect::Autopilot(if self.f15.ap_nav { 2 } else { 1 }) } else { Effect::None }
            }
            F15Key::Emis => {
                // EMIS LMT: the TACAN's transmitter and the transponder's modes off; pressed again they stay so until
                // they are selected again (TO p. 1-61).
                self.f15.emis = !self.f15.emis;
                if self.f15.emis {
                    self.tcn_mode = 0;
                    self.xpdr.on = [false; 4];
                }
                Effect::None
            }
            F15Key::Grec(right) => {
                let k = usize::from(right);
                let r = if right { &mut self.f15.uhf2 } else { &mut self.uhf };
                match r.manual.take() {
                    Some(m) => self.f15.manual[k] = Some(m),
                    None => r.manual = self.f15.manual[k],
                }
                Effect::None
            }
            F15Key::Knob(right, d) => {
                let r = if right { &mut self.f15.uhf2 } else { &mut self.uhf };
                r.preset = ((i16::from(r.preset) - 1 + i16::from(d)).rem_euclid(20) + 1) as u8;
                if let Some(m) = r.manual.take() {
                    self.f15.manual[usize::from(right)] = Some(m);
                }
                Effect::None
            }
            F15Key::Pb(pb) => {
                let s = std::mem::take(&mut self.scratch);
                let fx = self.option(pb, &s, nav, air);
                if let Some(fx) = fx {
                    fx
                } else {
                    // An entry the option does not take: kept in the scratchpad (the TO: it flashes; inferred).
                    self.scratch = s;
                    Effect::None
                }
            }
        }
    }

    /// Option button `pb` with the scratchpad `s` (empty: its submenu or its next setting). None: `s` refused.
    fn option(&mut self, pb: u8, s: &str, nav: &Nav, air: &Air) -> Option<Effect> {
        let f = &mut self.f15;
        let num = s.parse::<u32>().ok();
        let blank = s.is_empty();
        let none = Some(Effect::None);
        // PB5 / PB6: the radios' submenus on every page; with an entry, that radio's channel or frequency.
        if pb == 5 || pb == 6 {
            let two = pb == 6;
            if blank {
                f.page = F15Page::Uhf(two);
                return none;
            }
            return self.radio(two, s).then_some(Effect::None);
        }
        let steer = |s: &str| -> Option<Effect> {
            if s.is_empty() {
                return None;
            }
            let v: u32 = s.trim_end_matches(['A', '.']).parse().ok()?;
            nav.route.iter().position(|p| u32::from(p.number) == v).map(Effect::Steer)
        };
        match (f.page, pb) {
            (F15Page::Data1, 1) if blank => f.pb1 = (f.pb1 + 1) % 3,
            (F15Page::Data1, 3) if blank => f.speed = if f.speed == 1 { 0 } else { 1 },
            (F15Page::Data1, 4) if blank => f.speed = if f.speed == 2 { 0 } else { 2 },
            (F15Page::Data1, 7) if blank => f.wind = !f.wind,
            (F15Page::Data1, 8) if blank => f.ralt = !f.ralt,
            (F15Page::Data1 | F15Page::Menu1, 10) => {
                if blank {
                    let no = nav.selected().map(|p| p.number)?;
                    f.page = F15Page::Point(no);
                } else {
                    return steer(s);
                }
            }
            (F15Page::Data2, 9) if blank => f.ete = !f.ete,
            (F15Page::Data2, 4) if blank => f.cg = !f.cg,
            (F15Page::Menu1, 9) if blank => f.page = F15Page::Ap,
            (F15Page::Menu1, 8) if blank => f.page = F15Page::Aai,
            // The AAI's mode and code as the IFF's: "3-4321" on MENU 1, the code beside its mode on the submenu; a
            // mode's button (PB2 to PB4, beside its row) with a blank scratchpad selects it.
            (F15Page::Menu1, 8) | (F15Page::Aai, 2..=4) => {
                let t: String = s.chars().filter(|c| *c != '-').collect();
                let (m, code) =
                    if pb == 8 { (t.get(..1)?.parse::<u8>().ok()?, t.get(1..)?) } else { (pb - 1, t.as_str()) };
                if !(1..=3).contains(&m) {
                    return None;
                }
                if !code.is_empty() {
                    f.aai_codes[usize::from(m - 1)] = super::octal(code, if m == 1 { 2 } else { 4 })?;
                }
                f.aai = m;
            }
            (F15Page::Menu1, 7) if blank => f.page = F15Page::NavFlir,
            // The TF set clearance typed on MENU 1 (TO p. 1-113: "change the TF set clearance"), one of the TFR's.
            (F15Page::Menu1, 4) if !blank => {
                air.tf_rdr?;
                let v = f64::from(num?);
                return iaf_scp(v).then_some(Effect::TfScp(v));
            }
            (F15Page::Menu2, 1) if !blank => {
                if s.len() > 5 || !s.chars().all(|c| c.is_ascii_alphanumeric()) {
                    return None;
                }
                f.jvc = s.into();
            }
            (F15Page::Menu2, 8) if !blank => {
                if s.len() > 3 || num.is_none() {
                    return None;
                }
                f.jmc = s.into();
            }
            (F15Page::Menu2, 9) if blank => f.page = F15Page::Updt,
            (F15Page::Updt, 7..=10) if blank => f.page = F15Page::Update(10 - pb),
            // Each update submenu's PB9 goes back to the update select submenu (fig. 1-20's matrix).
            (F15Page::Update(_), 9) if blank => f.page = F15Page::Updt,
            // ENTER accepts the update: its differences are all 0 with the sim's exact INS.
            (F15Page::Update(_), 7) if blank => {}
            (F15Page::Ap, 2) if blank => {
                f.ap_nav = !f.ap_nav;
                if air.ap > 0 {
                    return Some(Effect::Autopilot(if f.ap_nav { 2 } else { 1 }));
                }
            }
            (F15Page::NavFlir, 2) if blank => return Some(Effect::NavFlir("stby")),
            (F15Page::NavFlir, 3) if blank => return Some(Effect::NavFlir("polarity")),
            (F15Page::Data2, 10) if blank => f.brg = !f.brg,
            (F15Page::Menu1, 1) => match num {
                None if blank => f.law = !f.law,
                Some(v @ 0..=50_000) => self.alow_ft = f64::from(v),
                _ => return None,
            },
            (F15Page::Tacan, 1) | (F15Page::Menu1, 2) => match num {
                None if blank => f.page = F15Page::Tacan,
                Some(v @ 1..=126) => self.tcn_chan = v as u8,
                _ => return None,
            },
            (F15Page::Menu1, 3) => {
                if blank {
                    f.page = F15Page::Iff;
                } else {
                    // The mode's number, then its code (the TO's "3-1234"; the dash may be left out).
                    let t: String = s.chars().filter(|c| *c != '-').collect();
                    let m = t.get(..1)?.parse::<u8>().ok().filter(|m| (1..=3).contains(m))?;
                    self.iff_code(m, &t[1..])?;
                    self.f15.iff_shown = Some((m, nav.tod_s + IFF_CODE_S));
                }
            }
            // The ILS's frequency with its decimal point (TO p. 1-62: only manual UHF frequencies may leave it out).
            (F15Page::Menu2, 3) => match milli(s, 3).filter(|_| s.contains('.')) {
                None if blank => f.ils_on = !f.ils_on,
                Some(v) if (108_100..=111_950).contains(&v) => self.ils_khz = v,
                _ => return None,
            },
            (F15Page::Uhf(false), 2) if blank => f.adf = !f.adf,
            (F15Page::Tacan, 2) if blank => self.tcn_on = !self.tcn_on,
            (F15Page::Tacan, 3) if blank => self.tcn_y = !self.tcn_y,
            (F15Page::Tacan, 10) if blank => self.tcn_mode = 1,
            (F15Page::Tacan, 9) if blank => self.tcn_mode = 2,
            (F15Page::Tacan, 8) if blank => self.tcn_mode = 0,
            (F15Page::Iff, 1..=4) => {
                let k = usize::from(pb - 1);
                if blank {
                    self.xpdr.on[k] = !self.xpdr.on[k];
                } else if pb <= 3 {
                    self.iff_code(pb, s)?;
                } else {
                    return None;
                }
            }
            (F15Page::Point(_), 1) if !blank => {
                let v: u8 = s.parse().ok()?;
                nav.route.iter().find(|p| p.number == v)?;
                f.page = F15Page::Point(v);
            }
            (F15Page::Point(no), 2..=4) if !blank => {
                let i = nav.route.iter().position(|p| p.number == no)?;
                let mut p = nav.route[i];
                let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
                match pb {
                    2 | 3 => {
                        let [lon, lat] = utm36n_geo(p.e, p.n);
                        let ll = if pb == 2 {
                            parse_deg_min(&t, 2, 90.0).map(|v| [lon, v])
                        } else {
                            parse_deg_min(&t, 3, 180.0).map(|v| [v, lat])
                        }?;
                        [p.e, p.n] = utm36n(ll[0], ll[1]);
                    }
                    _ => p.elev_ft = f64::from(t.parse::<u32>().ok().filter(|v| *v <= 30_000)?),
                }
                return Some(Effect::Edit(i, p));
            }
            (F15Page::Point(no), 7) if !blank => {
                let t: String = s.chars().filter(|c| c.is_ascii_digit()).collect();
                let tot = parse_hms(&t)?;
                let i = nav.route.iter().position(|p| p.number == no)?;
                return Some(Effect::Edit(i, Stpt { tos_s: Some(tot), ..nav.route[i] }));
            }
            _ if blank => {}
            _ => return None,
        }
        none
    }

    /// Mode `m`'s code typed as `s` (octal: two digits for mode 1, four for 2 and 3).
    fn iff_code(&mut self, m: u8, s: &str) -> Option<()> {
        let c = super::octal(s, if m == 1 { 2 } else { 4 })?;
        self.xpdr.codes[usize::from(m - 1)] = c;
        Some(())
    }

    /// UHF 1 or 2: 1–20 a preset, else a frequency of 225.000–399.975 MHz (typed with or without its point).
    fn radio(&mut self, two: bool, s: &str) -> bool {
        let r = if two { &mut self.f15.uhf2 } else { &mut self.uhf };
        match (s.parse::<u32>().ok(), milli(s, 3)) {
            (Some(v @ 1..=20), _) => *r = Radio { preset: v as u8, manual: None },
            (_, Some(khz)) if (225_000..=399_975).contains(&khz) => r.manual = Some(khz),
            _ => return false,
        }
        if !two {
            self.uhf_backup = None;
        }
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ufc::Ins;

    fn nav() -> Nav {
        let [e, n] = utm36n(34.666698, 30.7761);
        Nav {
            e,
            n,
            alt_ft: 1000.0,
            ground_kt: 360.0,
            fuel_lbs: 12_000.0,
            fuel_pph: 7200.0,
            tod_s: 9.0 * 3600.0,
            ins: Ins { knob: 3, elapsed_s: 90.0, need_s: 90.0, aligned: true },
            route: (1..=3)
                .map(|i| Stpt { number: i, e, n: n + f64::from(i) * 10.0 * NM, elev_ft: 2000.0, tos_s: None })
                .collect(),
            ..Nav::default()
        }
    }

    fn keys(u: &mut Ufc, n: &Nav, ks: &[i64]) -> Effect {
        keys_in(u, n, &air(), ks)
    }

    fn keys_in(u: &mut Ufc, n: &Nav, a: &Air, ks: &[i64]) -> Effect {
        let mut fx = Effect::None;
        for &k in ks {
            fx = u.f15_press(F15Key::from_id(k).unwrap(), n, a);
        }
        fx
    }

    fn air() -> Air {
        Air { kcas: 425.0, ktas: 521.0, agl_ft: Some(1000.0), ..Air::default() }
    }

    #[test]
    fn rows_are_twenty_wide_on_every_page() {
        let mut u = Ufc::default();
        let n = nav();
        for p in [
            F15Page::Data1,
            F15Page::Data2,
            F15Page::Menu1,
            F15Page::Menu2,
            F15Page::Tacan,
            F15Page::Iff,
            F15Page::Uhf(false),
            F15Page::Uhf(true),
            F15Page::Point(2),
            F15Page::Ap,
            F15Page::Aai,
            F15Page::NavFlir,
            F15Page::Updt,
            F15Page::Update(0),
            F15Page::Update(2),
            F15Page::Update(3),
        ] {
            u.f15.page = p;
            for l in u.f15_lines(&n, &air()) {
                assert_eq!(l.chars().count(), W15, "{p:?} {l:?}");
            }
        }
    }

    #[test]
    fn data_1_shows_the_jet_as_fig_1_18() {
        let u = Ufc::default();
        let l = u.f15_lines(&nav(), &air());
        assert!(l[0].contains("/10.0") && l[0].ends_with("STR 1A"), "{l:?}");
        assert!(l[1].starts_with("C 425") && l[1].ends_with("B 1000"), "{l:?}");
        assert!(l[2].starts_with("T 521") && l[2].ends_with("*R 1000"), "{l:?}");
        assert!(l[3].starts_with("G 360") && l[3].ends_with("TIME 09:00:00"), "{l:?}");
        assert!(l[4].starts_with("U305.000"), "{l:?}");
    }

    #[test]
    fn data_and_menu_keys_step_their_pages() {
        let mut u = Ufc::default();
        let n = nav();
        keys(&mut u, &n, &[18]);
        assert_eq!(u.f15.page, F15Page::Data2);
        keys(&mut u, &n, &[12]);
        assert_eq!(u.f15.page, F15Page::Menu1);
        keys(&mut u, &n, &[12]);
        assert_eq!(u.f15.page, F15Page::Menu2);
        keys(&mut u, &n, &[12]);
        assert_eq!(u.f15.page, F15Page::Menu1);
    }

    #[test]
    fn tacan_channel_by_scratchpad_and_its_submenu() {
        let mut u = Ufc::default();
        let n = nav();
        keys(&mut u, &n, &[12, 6, 2, 32]);
        assert_eq!(u.tcn_chan, 62);
        assert!(u.f15_lines(&n, &air())[1].starts_with(":TCN 62X"));
        keys(&mut u, &n, &[32]);
        assert_eq!(u.f15.page, F15Page::Tacan);
        keys(&mut u, &n, &[32]);
        assert!(!u.tcn_on && u.tacan(&n).is_none(), "OFF: no station");
        keys(&mut u, &n, &[33, 39]);
        assert_eq!(u.tcn_mode, 2);
    }

    #[test]
    fn the_enter_chord_presses_an_option_button() {
        let mut u = Ufc::default();
        let n = nav();
        assert_eq!(keys(&mut u, &n, &[2, 10, 0]), Effect::Steer(1), "STR 2 entered by ENTR + 0 (PB10)");
        let late = Nav { tod_s: n.tod_s + 3.0, ..n.clone() };
        keys(&mut u, &n, &[10]);
        keys(&mut u, &late, &[4]);
        assert_eq!(u.scratch, "4", "after 2 s the digit is a digit");
    }

    #[test]
    fn ils_law_iff_and_radios() {
        let mut u = Ufc::default();
        let n = nav();
        keys(&mut u, &n, &[12, 12, 1, 0, 9, 41, 7, 33]);
        assert_eq!(u.ils_khz, 109_700);
        keys(&mut u, &n, &[33]);
        assert!(!u.f15.ils_on);
        keys(&mut u, &n, &[12, 3, 0, 0, 31]);
        assert_eq!((u.alow_ft, u.f15.law), (300.0, false));
        keys(&mut u, &n, &[31]);
        assert!(u.f15.law);
        keys(&mut u, &n, &[3, 1, 2, 3, 4, 33]);
        assert_eq!(u.xpdr.codes[2], 1234);
        assert!(u.f15_lines(&n, &air())[2].starts_with(":IFF 3-1234"));
        keys(&mut u, &n, &[2, 2, 6, 41, 1, 2, 5, 35]);
        assert_eq!(u.uhf.manual, Some(226_125));
        keys(&mut u, &n, &[46]);
        assert_eq!(u.uhf.manual, None, "GREC: back to the preset");
        keys(&mut u, &n, &[46]);
        assert_eq!(u.uhf.manual, Some(226_125), "and to the manual frequency");
        keys(&mut u, &n, &[48]);
        assert_eq!(u.f15.uhf2.preset, 3);
    }

    #[test]
    fn adf_on_uhf_1s_submenu() {
        let mut u = Ufc::default();
        let n = nav();
        keys(&mut u, &n, &[35, 32]);
        assert!(u.f15.adf && u.f15.page == F15Page::Uhf(false));
        let l = u.f15_lines(&n, &air());
        assert!(l[0].starts_with(":U1 CHAN-1") && l[0].ends_with("305.000"), "fig. 1-41's top row: {l:?}");
        assert!(l[1].starts_with("*ADF"));
        keys(&mut u, &n, &[32]);
        assert!(!u.f15.adf && u.f15_lines(&n, &air())[1].starts_with(" ADF"));
        keys(&mut u, &n, &[36, 32]);
        assert!(!u.f15.adf, "UHF 2's submenu has no ADF");
    }

    #[test]
    fn mark_point_data_and_clr() {
        let mut u = Ufc::default();
        let n = nav();
        let Effect::Mark(m) = keys(&mut u, &n, &[50]) else { panic!() };
        assert_eq!((m.number, u.f15.page), (26, F15Page::Point(26)));
        u.f15.page = F15Page::Point(2);
        let fx = keys(&mut u, &n, &[1, 5, 0, 0, 34]);
        assert!(matches!(fx, Effect::Edit(1, p) if p.elev_ft == 1500.0), "{fx:?}");
        keys(&mut u, &n, &[7, 7]);
        keys(&mut u, &n, &[11]);
        assert_eq!(u.scratch, "7");
        keys(&mut u, &n, &[11, 11]);
        assert!(u.f15_lines(&n, &air())[0].trim().is_empty(), "the third push blanks the top rows");
        keys(&mut u, &n, &[5, 34]);
        assert!(u.f15_lines(&n, &air())[0].trim().is_empty(), "typed after the third push: the rows stay blank");
        assert_eq!(u.scratch, "5", "and an option button with data is refused");
        keys(&mut u, &n, &[11]);
        assert!(u.scratch.is_empty() && u.f15.clr == 3, "CLR then blanks the scratchpad only");
        keys(&mut u, &n, &[18]);
        assert!(!u.f15_lines(&n, &air())[0].trim().is_empty());
        u.f15.page = F15Page::Point(2);
        let fx = keys(&mut u, &n, &[1, 2, 3, 0, 0, 0, 37]);
        assert!(matches!(fx, Effect::Edit(1, p) if p.tos_s == Some(45_000.0)), "TOT 12:30:00 on PB7: {fx:?}");
    }

    fn ews(aiff: bool, dl: bool) -> Option<crate::ufc::EwsView> {
        Some(crate::ufc::EwsView { aiff, dl, ..Default::default() })
    }

    #[test]
    fn menu_1_shows_the_autopilot_aai_tf_and_nav_flir_as_fig_1_19() {
        let mut u = Ufc::default();
        let n = Nav { ews: ews(true, false), ..nav() };
        let mut a = Air { ap: 2, tf_rdr: Some(2), tf_operating: true, tf_mode: "NORM".into(), flir: Some(3), ..air() };
        keys_in(&mut u, &n, &a, &[12]);
        keys_in(&mut u, &n, &a, &[3, 4, 3, 2, 1, 38]);
        assert_eq!((u.f15.aai, u.f15.aai_codes[2]), (3, 4321));
        let l = u.f15_lines(&n, &a);
        assert!(l[1].ends_with("A/P NAV"), "{l:?}");
        assert!(l[2].ends_with(" AAI3-4321") || l[2].ends_with(" AAI3-4321:"), "{l:?}");
        assert!(l[3].starts_with(":TF NORM") && l[3].ends_with("N-F NORM:"), "{l:?}");
        // The IFF's code shown for 5 s: a space between, the AAI's last digit gives way (as fig. 1-19's "AAI3-432").
        keys_in(&mut u, &n, &a, &[3, 1, 2, 3, 4, 33]);
        let l = u.f15_lines(&n, &a);
        assert!(l[2].starts_with(":IFF 3-1234 ") && l[2].ends_with(" AAI3-432"), "{l:?}");
        (a.tf_operating, a.flir) = (false, Some(1));
        let l = u.f15_lines(&n, &a);
        assert!(l[3].starts_with(":TF N/R") && l[3].ends_with("N-F N/R:"), "{l:?}");
        a.tf_rdr = Some(0);
        assert!(u.f15_lines(&n, &a)[3].starts_with(":TF "), "OFF: blank");
        // The TF set clearance typed beside TF; 400 ft is not one of the TFR's.
        assert_eq!(keys_in(&mut u, &n, &a, &[5, 0, 0, 34]), Effect::TfScp(500.0));
        assert_eq!(keys_in(&mut u, &n, &a, &[4, 0, 0, 34]), Effect::None);
        assert_eq!(u.scratch, "400");
        keys_in(&mut u, &n, &a, &[11, 11]);
        let no_tfr = Air { tf_rdr: None, ..a.clone() };
        assert_eq!(keys_in(&mut u, &n, &no_tfr, &[5, 0, 0, 34]), Effect::None, "no TFR: no set clearance");
    }

    #[test]
    fn the_ap_key_engages_and_couples_nav() {
        let mut u = Ufc::default();
        let n = nav();
        let off = air();
        assert_eq!(keys_in(&mut u, &n, &off, &[43]), Effect::Autopilot(1));
        assert_eq!(u.f15.page, F15Page::Ap);
        let on = Air { ap: 1, ..air() };
        assert!(u.f15_lines(&n, &on)[0].trim() == "A/P HDG");
        assert_eq!(keys_in(&mut u, &n, &on, &[32]), Effect::Autopilot(2), "NAV coupled");
        assert_eq!(keys_in(&mut u, &n, &off, &[32]), Effect::None, "preselection with the autopilot off");
        assert!(!u.f15.ap_nav);
        keys_in(&mut u, &n, &off, &[32]);
        assert_eq!(keys_in(&mut u, &n, &off, &[43]), Effect::Autopilot(2), "the preselected NAV coupled on engaging");
    }

    #[test]
    fn cg_on_data_2_and_the_hud() {
        // TO p. 1-63: CG, the ground speed that makes the next point's time over it; selected (`*`) it shows on the HUD.
        let mut u = Ufc::default();
        let mut n = nav();
        n.route[2].tos_s = Some(n.tod_s + 600.0);
        keys(&mut u, &n, &[18]);
        assert_eq!(u.f15.page, F15Page::Data2);
        assert!(u.f15_lines(&n, &air())[3].starts_with("CG180"), "30 NM in 10 min: {:?}", u.f15_lines(&n, &air()));
        assert_eq!(u.f15_cg(&n), None, "not selected");
        keys(&mut u, &n, &[34]);
        assert!(u.f15_lines(&n, &air())[3].starts_with("*CG180"));
        assert_eq!(u.f15_cg(&n), Some(180));
        n.route[2].tos_s = None;
        assert_eq!(u.f15_cg(&n), None, "no time over it: CG OFF, none on the HUD");
    }

    #[test]
    fn nav_flir_aai_and_update_submenus() {
        let mut u = Ufc::default();
        let n = Nav { ews: ews(true, true), ..nav() };
        let a = Air { flir: Some(2), ..air() };
        keys_in(&mut u, &n, &a, &[12, 37]);
        assert_eq!(u.f15.page, F15Page::NavFlir);
        assert_eq!(keys_in(&mut u, &n, &a, &[33]), Effect::NavFlir("polarity"));
        assert_eq!(keys_in(&mut u, &n, &a, &[32]), Effect::NavFlir("stby"));
        keys_in(&mut u, &n, &a, &[12, 12, 12, 38, 32]);
        assert_eq!((u.f15.page, u.f15.aai), (F15Page::Aai, 1), "PB2 beside M1");
        assert!(u.f15_lines(&n, &a)[1].starts_with("*M1"));
        keys_in(&mut u, &n, &a, &[2, 5, 32]);
        assert_eq!(u.f15.aai_codes, [25, 0, 0], "a code beside its mode");
        keys_in(&mut u, &n, &a, &[2, 5, 34]);
        assert_eq!(u.scratch, "25", "mode 3's code has four digits");
        keys_in(&mut u, &n, &a, &[11, 11]);
        keys_in(&mut u, &n, &a, &[12, 12, 4, 1, 32 - 1, 1, 0, 2, 38]);
        assert_eq!((u.f15.jvc.as_str(), u.f15.jmc.as_str()), ("41", "102"));
        let l = u.f15_lines(&n, &a);
        assert!(l[0].starts_with(":JVC 41") && l[2].ends_with("JMC 102"), "{l:?}");
        keys_in(&mut u, &n, &a, &[39, 38]);
        assert_eq!(u.f15.page, F15Page::Update(2));
        assert!(u.f15_lines(&n, &a)[0].starts_with("ALT UPDT"));
        assert!(u.f15_lines(&n, &a)[3].ends_with("ENTER"), "ENTER beside PB7 (fig. 1-39)");
        assert_eq!(keys_in(&mut u, &n, &a, &[37]), Effect::None);
        assert_eq!(u.f15.page, F15Page::Update(2), "ENTER accepts, the submenu stays");
        keys_in(&mut u, &n, &a, &[39]);
        assert_eq!(u.f15.page, F15Page::Updt, "PB9 back to UPDATE (fig. 1-20)");
    }
}
