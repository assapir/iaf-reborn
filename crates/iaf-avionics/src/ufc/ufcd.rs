//! The F-15C Baz's up-front control display (UFCD) over the F-15's up-front state (`f15.rs`): a page in colour with a
//! row of tabs on top, five options down each side beside the side keys, the radios' boxes and a strip of flight data
//! at the foot. The maker's picture of the unit shows one page lit, the radios' (modern-iaf/docs/research/f15baz.md
//! §11.4): its places, boxes and marks are this module's; every other page takes the F-15I's rows (`f15_rows`), and
//! which system each key works is inferred. It has no autopilot, JTIDS, terrain following, NAV FLIR, radar altimeter
//! or A/G delivery option: the jet has none of them.

use super::f15::{Air, F15Key, F15Page, GAP, hhmmss};
use super::f15_nav::pt_name;
use super::{Effect, NM, Nav, Radio, Ufc};
use crate::comms::GUARD_KHZ;

/// The keys this unit works its own way: the keyboard's UHF 1 / UHF 2 (13 / 14, on the F-15I the option buttons PB5 /
/// PB6: here two side keys have those), then, after `F15Key::from_id`'s 60, the ones only it has: MSN, COM, CRSR, ENT,
/// the five keys over the glass, the five under it and the minus key.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Key {
    Uhf(bool),
    Minus,
    Msn,
    Com,
    Cursor,
    Enter,
    Top(u8),
    Bottom(u8),
}

impl Key {
    pub fn from_id(i: i64) -> Option<Key> {
        Some(match i {
            13 => Key::Uhf(false),
            14 => Key::Uhf(true),
            61 => Key::Msn,
            62 => Key::Com,
            63 => Key::Cursor,
            64 => Key::Enter,
            65..=69 => Key::Top((i - 65) as u8),
            70..=74 => Key::Bottom((i - 70) as u8),
            75 => Key::Minus,
            _ => return None,
        })
    }
}

/// A text of the page; `boxed` a frame round it (the selected one, as the picture's `400` and `SQL`).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Cell {
    pub text: String,
    pub boxed: bool,
}

fn cell(text: impl Into<String>, boxed: bool) -> Cell {
    Cell { text: text.into(), boxed }
}

/// What the display shows.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Shown {
    pub tabs: [Cell; 5],
    pub title: String,
    pub left: [Cell; 5],
    pub right: [Cell; 5],
    /// The radios' boxes: `channel/ frequency`, UHF 1's on the left, UHF 2's on the right.
    pub radios: [String; 2],
    /// The strip: the jet's speed, Mach, heading and altitude; the steerpoint with its bearing, range and time; the
    /// position source, the clock, the fuel and the wind.
    pub jet: [String; 4],
    pub point: [String; 4],
    pub status: [String; 4],
    pub scratch: String,
    /// The option the cursor is on (0-4 the left ones from the top, 5-9 the right ones).
    pub cursor: Option<u8>,
}

/// The tabs of every page but the radios'.
const TABS: [(&str, F15Page); 4] =
    [("DATA 1", F15Page::Data1), ("DATA 2", F15Page::Data2), ("MENU 1", F15Page::Menu1), ("MENU 2", F15Page::Menu2)];

/// The keypad's characters after LNG: the Latin letter printed under the digit (the maker's picture); a key without one
/// types its digit.
pub(super) const LETTERS: &[u8; 10] = b"01N3WAERSB";

/// Side option `k` (0-4 left, 5-9 right, from the top) as the F-15's option button: PB1-PB5 down the left, PB10-PB6
/// down the right.
fn pb(k: u8) -> u8 {
    if k < 5 { k + 1 } else { 15 - k }
}

fn mhz(khz: u32) -> String {
    format!("{}.{:03}", khz / 1000, khz % 1000)
}

impl Ufc {
    fn radio_of(&self, two: bool) -> Radio {
        if two { self.f15.uhf2 } else { self.uhf }
    }

    /// The UFCD's page now.
    pub fn ufcd(&self, nav: &Nav, air: &Air) -> Shown {
        let f = &self.f15;
        let mut s = Shown { scratch: self.scratch.clone(), cursor: f.cursor, ..Shown::default() };
        let c = &f.comms;
        match f.page {
            F15Page::Uhf(two) | F15Page::Presets(two, _) => {
                s.tabs = [
                    cell("COMM▲", false),
                    cell("UHF 1", !two),
                    cell("UHF 2", two),
                    cell("BOTH", c.both_tx),
                    Cell::default(),
                ];
                let (r, u) = (self.radio_of(two), c.uhf[usize::from(two)]);
                if let F15Page::Presets(_, second) = f.page {
                    s.title = "PRST LIST".into();
                    s.tabs[4] = cell(if second { "11-20" } else { "1-10" }, false);
                    let from = if second { 10 } else { 0 };
                    for k in 0..10 {
                        let ch = from + k;
                        let on = r.manual.is_none() && !u.guard_ch && usize::from(r.preset) == ch + 1;
                        let x = cell(format!("{} {}", ch + 1, mhz(f.presets[ch])), on);
                        if k < 5 { s.left[k] = x } else { s.right[k - 5] = x }
                    }
                } else {
                    s.title = if c.ciphered(usize::from(two)) { "CIPHER" } else { "PLAIN" }.into();
                    let own = r.manual.or(f.manual[usize::from(two)]).unwrap_or_else(|| r.khz(&f.presets));
                    let ch = if u.guard_ch { "G".into() } else { r.preset.to_string() };
                    let preset = Radio { manual: None, ..r }.khz(&f.presets);
                    let guard = u.guard_ch;
                    s.left = [
                        cell(format!("M-{}", mhz(own)), r.manual.is_some() && !guard),
                        cell(format!("P-{}", mhz(if guard { GUARD_KHZ } else { preset })), r.manual.is_none() || guard),
                        cell(format!("T- {}", &hhmmss(nav.tod_s)[..4]), false),
                        cell(format!("CH {ch}"), false),
                        if two { Cell::default() } else { cell("ADF", f.adf) },
                    ];
                    s.right = [
                        cell("▼KY-58", false),
                        cell("▼PRST LIST", false),
                        Cell::default(),
                        cell("ON", u.on),
                        cell(if u.grec { "↻TR+G" } else { "↻TR" }, false),
                    ];
                }
            }
            page => {
                for (t, (name, p)) in s.tabs.iter_mut().zip(TABS) {
                    *t = cell(name, page == p);
                }
                s.tabs[4] = cell("COMM▼", false);
                if !TABS.iter().any(|t| t.1 == page) {
                    s.title = page.name().into();
                }
                for (k, row) in self.f15_rows(nav, air).iter().take(4).enumerate() {
                    let (l, r) = row.split_once(GAP).unwrap_or((row, ""));
                    // The F-15I's `*` before or after an option is this unit's box.
                    let mark = |t: &str| {
                        let t = t.trim_matches(|c| c == ' ' || c == GAP);
                        cell(t.trim_matches('*').trim(), t.starts_with('*') || t.ends_with('*'))
                    };
                    (s.left[k], s.right[k]) = (mark(l), mark(r));
                }
            }
        }
        let khz = self.f15_khz();
        for (k, box_) in s.radios.iter_mut().enumerate() {
            let (r, u) = (self.radio_of(k == 1), c.uhf[k]);
            *box_ = match (u.on, u.guard_ch, r.manual) {
                (false, ..) => "OFF".into(),
                (_, true, _) => format!("G/ {}", mhz(khz[k])),
                (_, _, Some(_)) => format!("M/ {}", mhz(khz[k])),
                _ => format!("{:02}/ {}", r.preset, mhz(khz[k])),
            };
        }
        let shown = self.shown(nav, air);
        s.jet = [
            format!("K {:.0}", air.kcas),
            format!("{:.1}", air.mach),
            format!("{:03}", nav.true_deg(nav.heading_deg).round() as i64 % 360),
            format!("{:.0}K", nav.alt_ft / 1000.0),
        ];
        if let Some(p) = shown.selected() {
            let (b, d) = shown.to(p.e, p.n);
            let time = match (f.pb1, p.tos_s, shown.time_for(d)) {
                (0, Some(t), _) => format!("TOT {}", super::hms(t)),
                (1, _, Some(t)) => format!("ETE {}", super::hms(t)),
                (_, _, Some(t)) => format!("ETA {}", super::hms(nav.tod_s + t)),
                _ => "TOT --:--:--".into(),
            };
            s.point = [pt_name(p.number), format!("{:03}", b.round() as i64 % 360), format!("{:.1}", d / NM), time];
        }
        s.status = [
            format!("PP-{}", f.nav.ins.source.name()),
            super::hms(nav.tod_s),
            format!("{:.0}lb", (nav.fuel_lbs / 100.0).round() * 100.0),
            format!("{:03}°/{:.0}k", nav.wind_from_deg.round() as i64 % 360, nav.wind_kt),
        ];
        s
    }

    /// A key only the UFCD has.
    pub fn ufcd_press(&mut self, key: Key, nav: &Nav, air: &Air) -> Effect {
        let radios = match self.f15.page {
            F15Page::Uhf(two) | F15Page::Presets(two, _) => Some(two),
            _ => None,
        };
        let page = match (key, radios) {
            // With an entry, that radio's channel or frequency; one it does not take stays in the scratchpad.
            (Key::Uhf(two), _) if !self.scratch.is_empty() => {
                let s = std::mem::take(&mut self.scratch);
                if !self.radio(two, &s) {
                    self.scratch = s;
                }
                return Effect::None;
            }
            (Key::Uhf(two), _) => Some(F15Page::Uhf(two)),
            (Key::Minus, _) => {
                self.type_char('-');
                return Effect::None;
            }
            (Key::Msn, _) => nav.selected().map(|p| F15Page::Point(p.number)),
            (Key::Com, None) => Some(F15Page::Uhf(false)),
            (Key::Com, Some(two)) => Some(F15Page::Uhf(!two)),
            (Key::Top(0), Some(_)) => Some(F15Page::Data1),
            (Key::Top(k @ 1..=2), Some(_)) => Some(F15Page::Uhf(k == 2)),
            (Key::Top(3), Some(_)) => {
                self.f15.comms.both_tx = !self.f15.comms.both_tx;
                None
            }
            (Key::Top(_), Some(_)) => match self.f15.page {
                F15Page::Presets(two, second) => Some(F15Page::Presets(two, !second)),
                _ => None,
            },
            (Key::Top(4), None) => Some(F15Page::Uhf(false)),
            (Key::Top(k), None) => TABS.get(usize::from(k)).map(|t| t.1),
            // The strip's marks: the time shown (time over the point, to go, of arrival), the steerpoint back and on.
            (Key::Bottom(0), _) => {
                self.f15.pb1 = (self.f15.pb1 + 1) % 3;
                None
            }
            (Key::Bottom(k @ 1..=2), _) => {
                let i = if k == 1 { nav.stpt.checked_sub(1) } else { Some(nav.stpt + 1) };
                return i.filter(|i| *i < nav.route.len()).map_or(Effect::None, Effect::Steer);
            }
            (Key::Bottom(_), _) => None,
            (Key::Cursor, _) => {
                self.f15.cursor = Some(self.f15.cursor.map_or(0, |c| (c + 1) % 10));
                return Effect::None;
            }
            (Key::Enter, _) => {
                return match self.f15.cursor {
                    Some(c) => self.f15_press(F15Key::Pb(pb(c)), nav, air),
                    None => Effect::None,
                };
            }
        };
        if let Some(p) = page {
            (self.f15.page, self.f15.cursor) = (p, None);
        }
        Effect::None
    }

    /// The consoles' radio, TACAN and ILS controls (f15baz.md §11.5): `name`'s position now, None for another name.
    pub fn panel(&self, name: &str) -> Option<i64> {
        let khz = self.f15_khz()[0];
        Some(match name {
            "uhf_chan" => i64::from(self.uhf.preset) - 1,
            "uhf2_chan" => i64::from(self.f15.uhf2.preset) - 1,
            "uhf_mode" => i64::from(self.uhf.manual.is_none()),
            "uhf_f1" => i64::from(khz / 10_000) - 22,
            "uhf_f2" => i64::from(khz / 1000 % 10),
            "uhf_f3" => i64::from(khz % 1000 / 25),
            "grec" => i64::from(self.f15.comms.uhf[0].grec),
            "adf" => i64::from(self.f15.adf),
            "cipher" => i64::from(self.f15.comms.ky.cipher),
            "tcn_xy" => i64::from(self.tcn_y),
            "tcn_chan" => i64::from(self.tcn_chan) - 1,
            "tcn_mode" => i64::from(self.tcn_mode),
            "ils_freq" => {
                let d = self.ils_khz.saturating_sub(108_100);
                i64::from(d / 200 * 2 + u32::from(d % 200 >= 50))
            }
            _ => return None,
        })
    }

    /// Control `name` turned to `v` (each knob's positions as [`Self::panel`] reads them, held to its range); "uhf_set"
    /// writes the frequency into the selected channel. False: another name.
    pub fn set_panel(&mut self, name: &str, v: i64) -> bool {
        let Some(was) = self.panel(name) else {
            if name == "uhf_set" && v > 0 {
                let khz = self.f15_khz()[0];
                self.f15.presets[usize::from(self.uhf.preset.clamp(1, 20) - 1)] = khz;
            }
            return name == "uhf_set";
        };
        let to = |top: i64| v.clamp(0, top);
        match name {
            "uhf_chan" => self.uhf.preset = (to(19) + 1) as u8,
            "uhf2_chan" => {
                // It has no MANUAL / PRESET switch: the knob brings the channel back.
                self.f15.manual[1] = self.f15.uhf2.manual.take().or(self.f15.manual[1]);
                self.f15.uhf2.preset = (to(19) + 1) as u8;
            }
            "uhf_mode" => {
                self.uhf.manual =
                    (v == 0).then(|| self.f15.manual[0].unwrap_or_else(|| self.uhf.khz(&self.f15.presets)));
            }
            "uhf_f1" | "uhf_f2" | "uhf_f3" => {
                let (step, top) = match name {
                    "uhf_f1" => (10_000, 17),
                    "uhf_f2" => (1000, 9),
                    _ => (25, 39),
                };
                let khz = i64::from(self.f15_khz()[0]) + (to(top) - was) * step;
                self.uhf.manual = Some(khz.clamp(225_000, 399_975) as u32);
                self.f15.manual[0] = self.uhf.manual;
            }
            "grec" => self.f15.comms.uhf[0].grec = v > 0,
            "adf" => self.f15.adf = v > 0,
            "cipher" => self.f15.comms.ky.cipher = v > 0,
            "tcn_xy" => self.tcn_y = v > 0,
            "tcn_chan" => self.tcn_chan = (to(125) + 1) as u8,
            "tcn_mode" => self.tcn_mode = to(2) as u8,
            _ => {
                let i = to(39) as u32;
                self.ils_khz = 108_100 + i / 2 * 200 + i % 2 * 50;
            }
        }
        // A radio's channel, mode or frequency knob turned leaves the guard channel.
        match name {
            "uhf_chan" | "uhf_mode" | "uhf_f1" | "uhf_f2" | "uhf_f3" => self.f15.comms.uhf[0].guard_ch = false,
            "uhf2_chan" => self.f15.comms.uhf[1].guard_ch = false,
            _ => {}
        }
        true
    }

    /// Side option `pb` on the radios' pages with the scratchpad `s`; None: not one of these pages'. The inner None:
    /// the entry refused.
    pub(super) fn ufcd_option(&mut self, pb: u8, s: &str) -> Option<Option<Effect>> {
        let none = Some(Some(Effect::None));
        let blank = s.is_empty();
        match self.f15.page {
            F15Page::Presets(two, second) => {
                let k = usize::from(if pb <= 5 { pb - 1 } else { 15 - pb }) + if second { 10 } else { 0 };
                if !blank {
                    let Some(khz) = super::f15::uhf_khz(s) else { return Some(None) };
                    self.f15.presets[k] = khz;
                    return none;
                }
                self.radio(two, &(k + 1).to_string());
                self.f15.page = F15Page::Uhf(two);
                none
            }
            F15Page::Uhf(two) => {
                let k = usize::from(two);
                match pb {
                    // The frequency typed, or the manual one selected; the preset channel back.
                    1 if blank => {
                        let khz = self.f15.manual[k].or(self.radio_of(two).manual);
                        let r = if two { &mut self.f15.uhf2 } else { &mut self.uhf };
                        r.manual = Some(khz.unwrap_or_else(|| r.khz(&self.f15.presets)));
                        self.f15.comms.uhf[k].guard_ch = false;
                    }
                    2 if blank => {
                        let ch = self.radio_of(two).preset;
                        self.f15.manual[k] = self.radio_of(two).manual.or(self.f15.manual[k]);
                        self.radio(two, &ch.to_string());
                    }
                    1 if super::f15::uhf_khz(s).is_some() => return Some(self.radio(two, s).then_some(Effect::None)),
                    4 if s.parse().is_ok_and(|v: u8| (1..=20).contains(&v)) => {
                        return Some(self.radio(two, s).then_some(Effect::None));
                    }
                    5 if blank && !two => self.f15.adf = !self.f15.adf,
                    10 if blank => self.f15.page = F15Page::Ky58,
                    9 if blank => self.f15.page = F15Page::Presets(two, self.radio_of(two).preset > 10),
                    7 if blank => self.f15.comms.uhf[k].on = !self.f15.comms.uhf[k].on,
                    6 if blank => self.f15.comms.uhf[k].grec = !self.f15.comms.uhf[k].grec,
                    _ if blank => {}
                    _ => return Some(None),
                }
                none
            }
            // The fifth pair of keys has no row, and the hidden options do nothing.
            _ if pb == 5 || pb == 6 => Some(blank.then_some(Effect::None)),
            F15Page::Data1 if pb == 8 => Some(blank.then_some(Effect::None)),
            F15Page::Menu1 if matches!(pb, 1 | 4 | 7 | 9) => Some(blank.then_some(Effect::None)),
            F15Page::Menu2 if matches!(pb, 1 | 2 | 8) => Some(blank.then_some(Effect::None)),
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ufc::Stpt;

    fn baz() -> (Ufc, Nav, Air) {
        let mut u = Ufc::default();
        u.f15.ufcd = true;
        let route = (1..=3)
            .map(|i| Stpt { number: i, e: 650_000.0, n: 3.4e6 + f64::from(i) * 10.0 * NM, elev_ft: 0.0, tos_s: None })
            .collect();
        let n = Nav {
            e: 650_000.0,
            n: 3.4e6,
            alt_ft: 20_100.0,
            ground_kt: 360.0,
            fuel_lbs: 13_440.0,
            tod_s: 36_000.0,
            route,
            ..Nav::default()
        };
        (u, n, Air { kcas: 325.0, mach: 0.8, ap: 1, ..Air::default() })
    }

    fn press(u: &mut Ufc, n: &Nav, a: &Air, ks: &[i64]) -> Effect {
        ks.iter().fold(Effect::None, |_, &k| match Key::from_id(k) {
            Some(x) => u.ufcd_press(x, n, a),
            None => u.f15_press(F15Key::from_id(k).unwrap(), n, a),
        })
    }

    #[test]
    fn the_radio_page_as_the_makers_picture() {
        let (mut u, n, a) = baz();
        press(&mut u, &n, &a, &[62]);
        let s = u.ufcd(&n, &a);
        assert_eq!((s.tabs[1].boxed, s.tabs[3].text.as_str(), s.right[1].text.as_str()), (true, "BOTH", "▼PRST LIST"));
        assert_eq!(s.left[2].text, "T- 1000");
        // 240.05 typed without its point beside the frequency, the preset back, then channel 7.
        press(&mut u, &n, &a, &[2, 4, 0, 0, 5, 31]);
        assert_eq!(u.f15_khz()[0], 240_050);
        assert!(u.ufcd(&n, &a).left[0].boxed);
        assert_eq!(u.ufcd(&n, &a).radios[0], "M/ 240.050");
        press(&mut u, &n, &a, &[32]);
        assert!(u.uhf.manual.is_none());
        press(&mut u, &n, &a, &[7, 34]);
        assert!(u.ufcd(&n, &a).radios[0].starts_with("07/ "));
        // The preset list: channel 12's frequency set, then selected; the guard receiver.
        press(&mut u, &n, &a, &[39, 69, 3, 0, 0, 32, 32]);
        assert_eq!((u.f15_khz()[0], u.uhf.preset), (300_000, 12));
        let g = u.f15.comms.uhf[0].grec;
        press(&mut u, &n, &a, &[36]);
        assert_ne!(u.f15.comms.uhf[0].grec, g);
    }

    #[test]
    fn no_page_offers_what_the_jet_does_not_have() {
        let (mut u, n, mut a) = baz();
        (a.tf_rdr, a.flir) = (None, None);
        for k in [65, 66, 67, 68] {
            press(&mut u, &n, &a, &[k]);
            let s = u.ufcd(&n, &a);
            assert!(s.tabs[(k - 65) as usize].boxed);
            let all: String = s.left.iter().chain(&s.right).map(|c| c.text.clone() + "|").collect();
            for no in ["A/P", "JVC", "JMC", "TF ", "N-F", "A/G DLVRY"] {
                assert!(!all.contains(no), "{no} in {all}");
            }
            for pb in 31..=40 {
                press(&mut u, &n, &a, &[pb]);
                assert!(
                    !matches!(u.f15.page, F15Page::Ap | F15Page::NavFlir | F15Page::AgDlvry),
                    "PB{} of tab {k}",
                    pb - 30
                );
                press(&mut u, &n, &a, &[k]);
            }
        }
        assert_eq!(press(&mut u, &n, &a, &[43]), Effect::None, "the keyboard's A/P key");
        assert_eq!(u.f15.page, F15Page::Menu2);
    }

    #[test]
    fn a_full_row_keeps_its_two_sides() {
        let (mut u, mut n, a) = baz();
        u.f15.page = F15Page::PpSrc;
        u.f15.nav.ins.source = crate::ins::PpSource::Tcn;
        let s = u.ufcd(&n, &a);
        assert!(s.right[1].text == "TCN" && s.right[1].boxed && !s.left[1].text.contains("TCN"), "{:?}", s.left[1]);
        n.route[n.stpt].tos_s = Some(37_794.0);
        press(&mut u, &n, &a, &[61]);
        let s = u.ufcd(&n, &a);
        assert!(s.right.iter().any(|c| c.text.starts_with("TOT ")), "{:?}", s.right);
        assert!(!s.left.iter().any(|c| c.text.contains("TOT")), "{:?}", s.left);
    }

    #[test]
    fn the_radios_keys_open_their_pages_from_every_page() {
        for (key, two) in [(13, false), (14, true)] {
            for from in [65, 66, 67, 68, 62, 39, 61] {
                let (mut u, n, a) = baz();
                press(&mut u, &n, &a, &[62, from, key]);
                assert_eq!(u.f15.page, F15Page::Uhf(two), "key {key} after {from}");
                let new = baz().0.f15;
                assert!(u.f15.adf == new.adf, "no option of the page pressed");
                assert_eq!(u.f15.comms.uhf[usize::from(two)].grec, new.comms.uhf[usize::from(two)].grec);
            }
        }
        // With an entry, that radio's channel, as on the F-15I.
        let (mut u, n, a) = baz();
        press(&mut u, &n, &a, &[9, 14]);
        assert_eq!((u.f15.uhf2.preset, u.scratch.as_str(), u.f15.page), (9, "", F15Page::Data1));
        press(&mut u, &n, &a, &[9, 9, 14]);
        assert_eq!((u.f15.uhf2.preset, u.scratch.as_str()), (9, "99"), "a refused entry stays");
    }

    #[test]
    fn lng_types_the_letters_printed_on_the_keys() {
        let (mut u, n, a) = baz();
        for d in 0..=9 {
            press(&mut u, &n, &a, &[42, d]);
        }
        assert_eq!(u.scratch, "01N3WAERSB");
        press(&mut u, &n, &a, &[11, 11, 75, 5]);
        assert_eq!(u.scratch, "-5", "the minus key");
        u.f15.ufcd = false;
        u.scratch.clear();
        press(&mut u, &n, &a, &[42, 2]);
        assert_eq!(u.scratch, "N");
        press(&mut u, &n, &a, &[42, 1]);
        assert_eq!(u.scratch, "NA", "the F-15I's own letters stay");
    }

    #[test]
    fn a_panel_knob_leaves_the_guard_channel() {
        for (name, v, k) in [("uhf_chan", 4, 0), ("uhf2_chan", 4, 1), ("uhf_mode", 0, 0), ("uhf_f1", 3, 0)] {
            let (mut u, n, a) = baz();
            // The channel knob down to G.
            while !u.f15.comms.uhf[k].guard_ch {
                press(&mut u, &n, &a, &[if k == 0 { 21 } else { 49 }]);
            }
            assert_eq!(u.f15_khz()[k], GUARD_KHZ);
            u.set_panel(name, v);
            assert!(!u.f15.comms.uhf[k].guard_ch, "{name}");
            if name == "uhf_f1" {
                assert_eq!(u.f15_khz()[0], 253_000, "from the frequency its windows showed");
            }
            assert_eq!(u.panel(name), Some(v), "{name}");
        }
        // Back to the same channel leaves it too, and UHF 2's knob leaves a typed frequency.
        let (mut u, ..) = baz();
        u.f15.comms.uhf[0].guard_ch = true;
        u.set_panel("uhf_chan", i64::from(u.uhf.preset) - 1);
        assert_eq!(u.f15_khz()[0], u.uhf.khz(&u.f15.presets));
        u.f15.uhf2.manual = Some(300_000);
        u.set_panel("uhf2_chan", 2);
        assert_eq!((u.f15.uhf2.manual, u.f15.manual[1]), (None, Some(300_000)));
    }

    #[test]
    fn no_radar_altimeter_on_any_page() {
        for agl in [None, Some(1000.0)] {
            let (mut u, n, mut a) = baz();
            a.agl_ft = agl;
            for (tab, pb) in [(65, 38), (67, 31)] {
                press(&mut u, &n, &a, &[tab]);
                let s = u.ufcd(&n, &a);
                for c in s.left.iter().chain(&s.right) {
                    assert!(c.text != "R" && !c.text.starts_with("R ") && !c.text.contains("LAW"), "{}", c.text);
                }
                let was = (u.f15.ralt, u.f15.law, u.alow_ft);
                press(&mut u, &n, &a, &[pb]);
                press(&mut u, &n, &a, &[5, 0, 0, pb]);
                assert_eq!((u.f15.ralt, u.f15.law, u.alow_ft), was, "PB{} is not an option", pb - 30);
                assert_eq!(u.scratch, "500", "the entry refused");
                u.scratch.clear();
            }
        }
    }

    #[test]
    fn every_console_control_keeps_its_position() {
        let (mut u, ..) = baz();
        for (name, top) in [
            ("uhf_chan", 19),
            ("uhf2_chan", 19),
            ("uhf_f1", 17),
            ("uhf_f2", 9),
            ("uhf_f3", 39),
            ("uhf_mode", 1),
            ("grec", 1),
            ("adf", 1),
            ("cipher", 1),
            ("tcn_xy", 1),
            ("tcn_chan", 125),
            ("tcn_mode", 2),
            ("ils_freq", 39),
        ] {
            for v in [top, if name == "uhf_f1" { 1 } else { 0 }, top] {
                assert!(u.set_panel(name, v));
                assert_eq!(u.panel(name), Some(v), "{name}");
            }
        }
        assert_eq!(u.ils_khz, 111_950);
        u.set_panel("uhf_mode", 0);
        u.set_panel("uhf_f1", 2);
        u.set_panel("uhf_f2", 3);
        u.set_panel("uhf_f3", 2);
        u.set_panel("uhf_chan", 4);
        assert!(u.set_panel("uhf_set", 1) && !u.set_panel("other", 1));
        assert_eq!(u.f15.presets[4], 243_050);
    }

    #[test]
    fn the_strip_and_the_cursor() {
        let (mut u, mut n, a) = baz();
        let s = u.ufcd(&n, &a);
        assert_eq!(s.jet.each_ref().map(String::as_str)[..2], ["K 325", "0.8"]);
        assert_eq!((s.jet[3].as_str(), s.status[2].as_str(), s.point[2].as_str()), ("20K", "13400lb", "10.0"));
        n.stpt = 1;
        assert_eq!(press(&mut u, &n, &a, &[72]), Effect::Steer(2));
        assert_eq!(press(&mut u, &n, &a, &[71]), Effect::Steer(0));
        n.stpt = 0;
        assert_eq!(press(&mut u, &n, &a, &[71]), Effect::None);
        // MENU 1, the cursor on the second left option (the TACAN), 57 typed and entered.
        press(&mut u, &n, &a, &[67, 63, 63, 5, 7, 64]);
        assert_eq!(u.tcn_chan, 57);
    }
}
