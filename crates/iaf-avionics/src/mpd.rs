//! The F-15I's front display frame (docs/f15i.md §4.2, TO 1F-15E-1 figs. 1-24 to 1-28): the two MPDs and the MPCD, each
//! with 20 push buttons, MENU 1 / MENU 2, the programmed display rotation (PROG, up to three formats a display), the
//! master-mode programming, the INST master mode's fixed set, and take command (the castle switch pressed, then moved
//! toward a display within two seconds). The formats themselves are drawn by `shared/cockpit/f15/<id>.gd`; this module
//! keeps what each display shows and which format the front seat commands.
//!
//! Push buttons are the TO's: PB1–PB5 down the left side, PB6–PB10 along the bottom left to right, PB11–PB15 up the
//! right side, PB16–PB20 along the top right to left (PB20 the top left one). Displays: 0 the left MPD, 1 the right MPD,
//! 2 the MPCD (the colour one), in `mfd.gd`'s index order. Only the front seat: the player flies it (docs/research/
//! f15i.md §3.3).
//!
//! A jet with other displays on the same frame gives them in its definition (`displays`, [`Mpd::fit`]): the F-15C Baz's
//! radar scope and round warning scope show one format each, without push buttons, and its colour display's menus only
//! the formats it has (modern-iaf/docs/research/f15baz.md §11).

use crate::f15_formats::{Bit, HudPanel, OwsMatrix, Recording, Vtrs};
use crate::jettison::Jettison;

/// Master modes (the HUD control panel's A/A, A/G, NAV and INST buttons, fig. 1-27).
pub const NAV: u8 = 0;
pub const AA: u8 = 1;
pub const AG: u8 = 2;
pub const INST: u8 = 3;
/// The master modes' legends (index = the master mode).
pub const MASTER_NAMES: [&str; 4] = ["NAV", "A/A", "A/G", "INST"];

/// The F-15's master mode for the selected store's (`master::Master` as u8): NAV, the A-A ones (the AA gun, the
/// missiles) A/A, the rest A/G.
pub fn master_of(game: u8) -> u8 {
    use crate::master::Master;
    match game {
        g if g == Master::Nav as u8 => NAV,
        g if g == Master::AaGun as u8 || g == Master::Missiles as u8 => AA,
        _ => AG,
    }
}

/// The displays.
pub const LEFT: usize = 0;
pub const RIGHT: usize = 1;
pub const MPCD: usize = 2;

/// One menu entry: `id` names the format's drawing (`shared/cockpit/f15/<id lower case>.gd`), `legend` its menu text,
/// `menu` / `pb` where MENU 1 or 2 shows it, `soi` the sensor the HOTAS works when it is commanded (FCR, TGP and WPN
/// as the F-16's sensors of interest; TSD the F-15's map; None: no take command), `mono` only on a monochrome MPD,
/// `video` only with a video weapon loaded, `action` a press that shows no format (EVENT marks the recorder).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Format {
    pub id: &'static str,
    pub legend: &'static str,
    pub menu: u8,
    pub pb: u8,
    pub soi: Option<&'static str>,
    pub mono: bool,
    pub video: bool,
    pub action: bool,
}

const fn f(id: &'static str, legend: &'static str, menu: u8, pb: u8) -> Format {
    Format { id, legend, menu, pb, soi: None, mono: false, video: false, action: false }
}

const fn cmd(mut x: Format, soi: &'static str) -> Format {
    x.soi = Some(soi);
    x
}

/// MENU 1 and MENU 2 (fig. 1-24 and its list; the TO's names: the F-15I's own are open). TEWS is the F-15E's; on the
/// Ra'am the legend opens its threat display (inferred). The TO counts 18 selections on MENU 1, fig. 1-24 shows 16 with
/// PB16 blank; fig. 1-48's MENU 1 has OWS on PB16 and DTM on PB19: OWS goes on PB16, DTM stays on MENU 2 so that EVENT
/// keeps fig. 1-24's PB19 (inferred).
///
/// The last two are on no menu (menu 0): the F-15C's radar scope (VSD) and round warning scope (RWR), each the fixed
/// format of its own display ([`Fit`]).
pub const FORMATS: [Format; 20] = [
    f("ADI", "ADI", 1, 1),
    f("ARMT", "ARMT", 1, 2),
    f("HSI", "HSI", 1, 3),
    f("TF", "TF", 1, 4),
    cmd(f("TSD", "TSD", 1, 5), "TSD"),
    Format { video: true, ..cmd(f("WPN1", "WPN 1", 1, 8), "WPN") },
    Format { video: true, ..cmd(f("WPN2", "WPN 2", 1, 9), "WPN") },
    f("VTRS", "VTRS", 1, 10),
    cmd(f("TGT_IR", "TGT IR", 1, 12), "TGP"),
    f("TEWS", "TEWS", 1, 13),
    Format { mono: true, ..cmd(f("AG_RDR", "A/G RDR", 1, 14), "FCR") },
    cmd(f("AA_RDR", "A/A RDR", 1, 15), "FCR"),
    f("HUD", "HUD", 1, 17),
    f("ENG", "ENG", 1, 18),
    Format { action: true, ..f("EVENT", "EVENT", 1, 19) },
    f("BIT", "BIT", 1, 20),
    f("OWS", "OWS", 1, 16),
    f("DTM", "DTM", 2, 19),
    cmd(f("VSD", "VSD", 0, 1), "FCR"),
    f("RWR", "RWR", 0, 2),
];

/// The frame's own buttons on the menus: PROG, the M/M legend (the master mode being programmed), M2 / M.
pub const PB_PROG: u8 = 6;
pub const PB_MM: u8 = 7;
pub const PB_MENU: u8 = 11;

/// A format's index by id.
pub fn index(id: &str) -> Option<usize> {
    FORMATS.iter().position(|x| x.id == id)
}

fn fi(id: &str) -> usize {
    index(id).expect("a known format")
}

/// A format on the side columns takes up to three master modes, one on the top or bottom row only one (fig. 1-27).
fn side(x: &Format) -> bool {
    (1..=5).contains(&x.pb) || (11..=15).contains(&x.pb)
}

/// One display's state.
#[derive(Clone, Debug, PartialEq)]
pub struct Display {
    /// The format shown (an index into FORMATS).
    pub shown: usize,
    /// 0 a format, 1 MENU 1, 2 MENU 2.
    pub menu: u8,
    /// PROG boxed.
    pub prog: bool,
    /// The M/M legend: the master mode being programmed (None blank).
    pub mm: Option<u8>,
    /// The programmed rotation: (format, its master modes as bits 1 << NAV / AA / AG), in sequence order.
    pub program: Vec<(usize, u8)>,
}

impl Display {
    fn new(shown: &str, program: &[(&str, &[u8])]) -> Self {
        Display {
            shown: fi(shown),
            menu: 0,
            prog: false,
            mm: None,
            program: program.iter().map(|(id, m)| (fi(id), m.iter().fold(0, |a, b| a | 1 << b))).collect(),
        }
    }
}

/// What the jet's displays can show: the F-15I's by default (three displays with the menus), another jet's from its
/// definition ([`Mpd::fit`]).
#[derive(Clone, Debug, PartialEq)]
pub struct Fit {
    /// A display with one format of its own and no push buttons (an index into FORMATS).
    pub fixed: [Option<usize>; 3],
    /// The menus' formats this jet has, by FORMATS' index.
    pub has: [bool; FORMATS.len()],
    /// The cautions written on the displays (else the jet's caution lights only).
    pub cautions: bool,
}

impl Default for Fit {
    fn default() -> Self {
        Fit { fixed: [None; 3], has: std::array::from_fn(|i| FORMATS[i].menu > 0), cautions: true }
    }
}

/// Take command: the display commanded (None the HUD) and its format.
pub type Command = (Option<usize>, Option<usize>);

/// The front cockpit's three displays.
#[derive(Clone, Debug, PartialEq)]
pub struct Mpd {
    pub fit: Fit,
    pub units: [Display; 3],
    pub master: u8,
    /// The format the front seat commands: (display, format), (None, None) the HUD ("IN CMD" in HUD window 4).
    pub command: Command,
    /// A video weapon loaded: WPN 1 / WPN 2 offered.
    pub video: bool,
    /// Seconds left to move the castle switch after its press (take command).
    arm: f64,
    /// Command of the A/G radar refused (`set_ag_refusal`).
    pub ag_refused: bool,
    /// EVENT presses so far: each marks the flight recorder (the caller compares the count).
    pub marks: u32,
    /// The formats' own logic (`f15_formats`): the VTRS, BIT, the OWS matrix, ATDP TEST selected (ENG).
    pub vtrs: Vtrs,
    pub bit: Bit,
    pub hud: HudPanel,
    /// The selective jettison and the PACS training mode.
    pub jett: Jettison,
    pub ows: OwsMatrix,
    pub atdp: bool,
    /// What the VTRS records this frame.
    pub rec: Recording,
    /// The MPD / MPCD cautions on now, in the order they came (fig. 1-11; `set_cautions`).
    pub cautions: Vec<String>,
    /// The display the cautions are on (the right MPD at first; MASTER CAUTION held with the castle switch moves them).
    pub caution_unit: usize,
    /// MASTER CAUTION held (the castle switch then moves the cautions).
    pub mc_held: bool,
    /// Both generators off line with the emergency generator running: the cautions only on the MPCD, the castle aft
    /// removing them and a second move restoring them (`off`).
    emer_only: bool,
    cautions_off: bool,
    /// The central computer failed ([`Mpd::set_backup`]): the displays and the master mode before it.
    before: Option<([Display; 3], u8)>,
}

/// The cautions that are lights only, not MPD / MPCD cautions (TO 1F-15E-1 p. 1-37: ENGINE, FLT CONTR and HYD the
/// caution lights panel's major category lights that prompt the MPD cautions; only EMER BST ON and BST SYS MAL are
/// both a light and an MPD caution, so FUEL LOW is a light only). L GEN and R GEN show on the MPD as fig.
/// 1-11 draws L GEN there (the text's "only two" and the figure differ: the figure taken).
pub const LIGHT_ONLY: [&str; 4] = ["ENGINE", "FLT CONTR", "HYD", "FUEL LOW"];

/// Command of the A/G radar is refused within this time to release (s; TO p. 1-81 "Take command operation").
pub const AG_REFUSE_S: f64 = 15.0;

/// The castle switch's directions (fig. 1-26): forward the HUD, aft the MPCD, left / right the MPDs.
pub const FWD: u8 = 0;
pub const AFT: u8 = 1;
pub const TO_LEFT: u8 = 2;
pub const TO_RIGHT: u8 = 3;
/// The take command window after the castle switch's press (s).
pub const ARM_S: f64 = 2.0;

impl Default for Mpd {
    /// At power up each display shows the format it showed at shutdown; ours start on these programs (inferred, as the
    /// INST set: radar left, the map in colour, the HSI right).
    fn default() -> Self {
        Mpd {
            fit: Fit::default(),
            units: [
                Display::new("AA_RDR", &[("AA_RDR", &[AA, NAV]), ("AG_RDR", &[AG])]),
                Display::new("HSI", &[("HSI", &[NAV]), ("ARMT", &[AA]), ("TGT_IR", &[AG])]),
                Display::new("TSD", &[("TSD", &[NAV, AA, AG]), ("ADI", &[])]),
            ],
            master: NAV,
            command: (None, None),
            video: false,
            arm: 0.0,
            ag_refused: false,
            marks: 0,
            vtrs: Vtrs::default(),
            bit: Bit::default(),
            hud: HudPanel::default(),
            jett: Jettison::default(),
            ows: OwsMatrix::default(),
            atdp: false,
            rec: Recording::default(),
            cautions: Vec::new(),
            caution_unit: RIGHT,
            mc_held: false,
            emer_only: false,
            cautions_off: false,
            before: None,
        }
    }
}

impl Mpd {
    /// The jet's own displays (its definition's `displays`): `fixed` each display's one format ("" the menus'),
    /// `formats` the menus' formats it has, `program` the colour display's rotation at power up (each format with its
    /// master modes), `cautions` whether the displays carry the cautions. Unknown ids are left out.
    pub fn fit(&mut self, fixed: [&str; 3], formats: &[&str], program: &[(&str, &[u8])], cautions: bool) {
        self.fit =
            Fit { fixed: fixed.map(index), has: std::array::from_fn(|i| formats.contains(&FORMATS[i].id)), cautions };
        for (d, i) in self.units.iter_mut().zip(self.fit.fixed) {
            if let Some(i) = i {
                *d = Display::new(FORMATS[i].id, &[(FORMATS[i].id, &[])]);
            }
        }
        let known: Vec<(&str, &[u8])> =
            program.iter().filter(|p| formats.contains(&p.0) && index(p.0).is_some()).copied().collect();
        if let Some(first) = known.first() {
            self.units[MPCD] = Display::new(first.0, &known);
        }
    }

    /// The central computer failed, the MPDP drives the displays (TO 1F-15E-1 pp. 1-42, 3-28): the left MPD the A/A
    /// radar (the castle switch steps to the A/G radar and back: inferred), the MPCD the ADI (the
    /// castle's aft move steps to the backup TSD: inferred), the right MPD TEWS; no menus, no master modes; the cautions on the radar's display. The displays before it come back with the
    /// computer. The F-15C's displays have no such mode.
    pub fn set_backup(&mut self, on: bool) {
        if on == self.before.is_some() || self.fit.fixed.iter().any(Option::is_some) {
            return;
        }
        if let Some((units, m)) = self.before.take() {
            self.units = units;
            let now = std::mem::replace(&mut self.master, m);
            self.set_master(now);
            self.set_video(self.video);
            return;
        }
        let new = [
            Display::new("AA_RDR", &[("AA_RDR", &[]), ("AG_RDR", &[])]),
            Display::new("TEWS", &[("TEWS", &[])]),
            Display::new("ADI", &[("ADI", &[]), ("TSD", &[])]),
        ];
        self.before = Some((std::mem::replace(&mut self.units, new), self.master));
        self.command = (None, None);
    }

    /// The displays in their backup formats.
    pub fn backup(&self) -> bool {
        self.before.is_some()
    }

    /// Format `i` can be shown on display `u` now.
    pub fn offered(&self, u: usize, i: usize) -> bool {
        if let Some(own) = self.fit.fixed[u] {
            return i == own;
        }
        if self.backup() {
            return self.units[u].program.iter().any(|p| p.0 == i);
        }
        let x = &FORMATS[i];
        self.fit.has[i] && !(x.mono && u == MPCD) && !(x.video && !self.video) && !x.action
    }

    /// Display `u` shows format `i` (when offered there), its menu closed.
    pub fn show(&mut self, u: usize, i: usize) {
        if self.offered(u, i) {
            let d = &mut self.units[u];
            d.shown = i;
            d.menu = 0;
            d.prog = false;
        }
    }

    /// The format id display `u` shows, "MENU" while a menu is up.
    pub fn shown(&self, u: usize) -> &'static str {
        if self.units[u].menu > 0 { "MENU" } else { FORMATS[self.units[u].shown].id }
    }

    /// A push button on display `u`: Some(pb) when it belongs to the format shown (its own legends), None when the
    /// frame took it.
    pub fn press(&mut self, u: usize, pb: u8) -> Option<u8> {
        if self.fit.fixed[u].is_some() {
            return None;
        }
        if self.backup() {
            return (pb != PB_MENU).then_some(pb);
        }
        let d = &mut self.units[u];
        if d.menu == 0 {
            if pb == PB_MENU {
                d.menu = 1;
                return None;
            }
            return Some(pb);
        }
        match pb {
            PB_MENU => d.menu = 3 - d.menu,
            PB_PROG => d.prog = !d.prog,
            PB_MM if d.prog => {
                d.mm = match d.mm {
                    None => Some(AA),
                    Some(AA) => Some(AG),
                    Some(AG) => Some(NAV),
                    _ => None,
                }
            }
            _ => {
                let menu = d.menu;
                if let Some(i) = FORMATS.iter().position(|x| x.menu == menu && x.pb == pb) {
                    if FORMATS[i].action && self.fit.has[i] {
                        self.marks += 1;
                        return None;
                    }
                    if !self.offered(u, i) {
                        return None;
                    }
                    if self.units[u].prog {
                        self.program(u, i);
                    } else {
                        self.show(u, i);
                    }
                }
            }
        }
        None
    }

    /// PROG: format `i` into display `u`'s sequence (with the M/M legend's master mode), its master mode added, or
    /// taken out (TO p. 1-85: a master mode on one format a display; the top and bottom rows' formats one master
    /// mode, the sides' up to three).
    fn program(&mut self, u: usize, i: usize) {
        let d = &mut self.units[u];
        let bit = d.mm.map_or(0, |m| 1u8 << m);
        let at = d.program.iter().position(|p| p.0 == i);
        match at {
            None if d.program.len() < 3 => d.program.push((i, 0)),
            Some(k) if bit != 0 && d.program[k].1 & bit == 0 => {}
            Some(k) => {
                d.program.remove(k);
                return;
            }
            None => return,
        }
        if bit != 0 {
            for p in d.program.iter_mut() {
                p.1 &= !bit;
            }
            let p = d.program.iter_mut().find(|p| p.0 == i).expect("just programmed");
            p.1 = if side(&FORMATS[i]) { p.1 | bit } else { bit };
        }
    }

    /// A new master mode: each display shows the format programmed to it; INST the fixed set (A/A radar, ADI, HSI).
    pub fn set_master(&mut self, m: u8) {
        if m == self.master || m > INST {
            return;
        }
        self.master = m;
        if m == INST {
            self.show(LEFT, fi("AA_RDR"));
            self.show(MPCD, fi("ADI"));
            self.show(RIGHT, fi("HSI"));
            return;
        }
        for u in 0..3 {
            if let Some(&(i, _)) = self.units[u].program.iter().find(|p| p.1 & (1 << m) != 0) {
                self.show(u, i);
            }
        }
    }

    /// A video weapon loaded or not: WPN 1 / 2 offered; a display showing one goes to its menu without.
    pub fn set_video(&mut self, on: bool) {
        self.video = on;
        for u in 0..3 {
            if !self.offered(u, self.units[u].shown) {
                self.units[u].menu = 1;
            }
        }
    }

    /// Command of the A/G radar "cannot be taken ... if in radar A/A priority mode or the aircraft is within 15 seconds
    /// time to release" (TO p. 1-81): `radar_aa` the radar in an air-to-air mode (our reading of "A/A priority":
    /// inferred), `to_release_s` the time to release when a release is computed (None or negative: none).
    pub fn set_ag_refusal(&mut self, radar_aa: bool, to_release_s: Option<f64>) {
        self.ag_refused = radar_aa || to_release_s.is_some_and(|t| (0.0..AG_REFUSE_S).contains(&t));
    }

    /// Time passes (the take command window).
    pub fn tick(&mut self, dt: f64) {
        self.arm = (self.arm - dt).max(0.0);
    }

    /// The formats' time: BIT's tests (`failed` the systems failed now), the VTRS (`consent` the pickle held in A/G,
    /// `gun_close` the gun with a radar target within 10 NM) with the front displays' formats.
    pub fn tick_formats(&mut self, dt: f64, failed: &[&str], consent: bool, gun_close: bool) {
        self.bit.tick(dt, failed);
        let shown = [0, 1, 2].map(|u| FORMATS[self.units[u].shown].id);
        self.rec = self.vtrs.tick(dt, consent, gun_close, shown);
    }

    /// The castle switch pressed and released: the next move takes command (within ARM_S).
    pub fn castle_press(&mut self) {
        self.arm = ARM_S;
    }

    /// The castle switch moved (FWD, AFT, TO_LEFT, TO_RIGHT): take command after its press, else the display's next
    /// programmed format (fig. 1-26; the MPCD's first aft move the ADI). True when something changed.
    pub fn castle(&mut self, dir: u8) -> bool {
        // MASTER CAUTION held: the castle switch moves the cautions toward a display (p. 1-37).
        if self.fit.cautions && self.mc_held && matches!(dir, AFT | TO_LEFT | TO_RIGHT) && !self.emer_only {
            self.caution_unit = [MPCD, LEFT, RIGHT][usize::from(dir - AFT)];
            return true;
        }
        // On the emergency generator the aft move removes the cautions, a second one restores them (p. 1-38).
        if self.fit.cautions && self.emer_only && dir == AFT && self.arm <= 0.0 && !self.cautions.is_empty() {
            self.cautions_off = !self.cautions_off;
            return true;
        }
        let u = match dir {
            FWD => None,
            AFT => Some(MPCD),
            TO_LEFT => Some(LEFT),
            TO_RIGHT => Some(RIGHT),
            _ => return false,
        };
        if self.arm > 0.0 {
            self.arm = 0.0;
            return self.take(u);
        }
        match u {
            Some(u) => self.scroll(u),
            None => false,
        }
    }

    /// The cautions on now (the jet's `cautions15` legends, the light-only ones left out); `emer_only` both generators
    /// off line with the emergency generator running. A caution keeps its place while it stays on; new ones join at
    /// the end.
    pub fn set_cautions(&mut self, on: &[String], emer_only: bool) {
        self.cautions.retain(|c| on.contains(c));
        for c in on {
            if !LIGHT_ONLY.contains(&c.as_str()) && !self.cautions.contains(c) {
                self.cautions.push(c.clone());
            }
        }
        if emer_only != self.emer_only {
            (self.emer_only, self.cautions_off) = (emer_only, false);
        }
    }

    /// The display showing the cautions now (None: removed on the emergency generator).
    pub fn cautions_on(&self) -> Option<usize> {
        if !self.fit.cautions {
            return None;
        }
        match (self.emer_only, self.cautions_off) {
            (true, true) => None,
            (true, false) => Some(MPCD),
            _ if self.backup() => Some(LEFT),
            _ => Some(self.caution_unit),
        }
    }

    /// Display `u`'s caution lines: (column 0..3, row from the top, legend). Fig. 1-11: three columns written left to
    /// right as they come, the latest at the top of the right column; read as columns filled top down, left to right,
    /// each as tall as a third of the list (inferred: it gives the figure's five, two, two and one).
    pub fn caution_lines(&self, u: usize) -> Vec<(u8, u8, &str)> {
        if self.cautions_on() != Some(u) {
            return Vec::new();
        }
        let rows = self.cautions.len().div_ceil(3).max(1);
        self.cautions.iter().enumerate().map(|(k, c)| ((k / rows) as u8, (k % rows) as u8, c.as_str())).collect()
    }

    /// Take command of the HUD (None) or of the format display `u` shows, when that format can be commanded.
    pub fn take(&mut self, u: Option<usize>) -> bool {
        match u {
            None => self.command = (None, None),
            Some(u) => {
                let d = &self.units[u];
                if d.menu > 0 || FORMATS[d.shown].soi.is_none() || (self.ag_refused && d.shown == fi("AG_RDR")) {
                    return false;
                }
                self.command = (Some(u), Some(d.shown));
            }
        }
        true
    }

    /// Display `u` to its next programmed format (the MPCD's rotation starts at the ADI when it is not programmed).
    pub fn scroll(&mut self, u: usize) -> bool {
        let mut list: Vec<usize> = self.units[u].program.iter().map(|p| p.0).filter(|&i| self.offered(u, i)).collect();
        let adi = fi("ADI");
        if u == MPCD && !list.contains(&adi) && self.offered(u, adi) {
            list.insert(0, adi);
        }
        let d = &self.units[u];
        let next = match list.iter().position(|&i| i == d.shown) {
            Some(k) if d.menu == 0 => list.get((k + 1) % list.len()),
            _ => list.first(),
        };
        match next {
            Some(&i) if i != d.shown || d.menu > 0 => {
                self.show(u, i);
                true
            }
            _ => false,
        }
    }

    /// Display `u` shows the commanded format (the vertical bars along its foot).
    pub fn commanded(&self, u: usize) -> bool {
        self.command.0 == Some(u) && self.units[u].menu == 0 && self.command.1 == Some(self.units[u].shown)
    }

    /// The sensor the HOTAS works: the commanded format's (FCR, TSD, TGP, WPN) while it is in view, "" the HUD (and a
    /// commanded format scrolled off: its HOTAS functions wait until it is shown again).
    pub fn soi(&self) -> &'static str {
        match self.command {
            (Some(u), Some(i)) if self.commanded(u) => FORMATS[i].soi.unwrap_or(""),
            _ => "",
        }
    }

    /// The menu legends of display `u` by push button (index 0 = PB1) and which are boxed; empty strings on a format
    /// (its own legends are its drawing's), except PB11's M.
    pub fn legends(&self, u: usize) -> ([String; 20], [bool; 20]) {
        let d = &self.units[u];
        let mut t: [String; 20] = Default::default();
        let mut boxed = [false; 20];
        let pb = |n: u8| n as usize - 1;
        if self.fit.fixed[u].is_some() || self.backup() {
            return (t, boxed);
        }
        if d.menu == 0 {
            t[pb(PB_MENU)] = "M".into();
            return (t, boxed);
        }
        for (i, x) in FORMATS.iter().enumerate() {
            if x.menu == d.menu && (self.offered(u, i) || (x.action && self.fit.has[i])) {
                t[pb(x.pb)] = x.legend.into();
                boxed[pb(x.pb)] = d.prog && d.program.iter().any(|p| p.0 == i);
            }
        }
        t[pb(PB_PROG)] = "PROG".into();
        boxed[pb(PB_PROG)] = d.prog;
        t[pb(PB_MM)] = d.mm.map_or("", |m| MASTER_NAMES[m as usize]).into();
        t[pb(PB_MENU)] = if d.menu == 1 { "M2" } else { "M" }.into();
        (t, boxed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn id(m: &Mpd, u: usize) -> &'static str {
        m.shown(u)
    }

    #[test]
    fn menus_alternate_and_pick_a_format() {
        let mut m = Mpd::default();
        assert_eq!(m.press(LEFT, 3), Some(3), "a format's own button");
        assert_eq!(m.press(LEFT, PB_MENU), None);
        assert_eq!(id(&m, LEFT), "MENU");
        let (t, _) = m.legends(LEFT);
        assert_eq!((t[0].as_str(), t[14].as_str(), t[10].as_str(), t[19].as_str()), ("ADI", "A/A RDR", "M2", "BIT"));
        assert_eq!(t[15], "OWS", "PB16 (fig. 1-48)");
        m.press(LEFT, PB_MENU);
        let (t, _) = m.legends(LEFT);
        assert_eq!((t[15].as_str(), t[18].as_str(), t[10].as_str()), ("", "DTM", "M"));
        m.press(LEFT, PB_MENU);
        m.press(LEFT, 5);
        assert_eq!(id(&m, LEFT), "TSD");
        assert_eq!(m.legends(LEFT).0[10], "M");
    }

    #[test]
    fn the_central_computers_failure_gives_the_backup_formats() {
        let mut m = Mpd::default();
        m.press(RIGHT, PB_MENU);
        m.set_backup(true);
        m.set_cautions(&["ATTITUDE".to_string()], false);
        assert_eq!([LEFT, MPCD, RIGHT].map(|u| id(&m, u)), ["AA_RDR", "ADI", "TEWS"]);
        assert_eq!((m.press(LEFT, PB_MENU), m.press(MPCD, 6)), (None, Some(6)), "no menus");
        m.set_master(AG);
        m.show(LEFT, fi("TSD"));
        assert_eq!([LEFT, MPCD, RIGHT].map(|u| id(&m, u)), ["AA_RDR", "ADI", "TEWS"]);
        assert!(m.castle(TO_LEFT) && m.castle(AFT) && !m.castle(TO_RIGHT));
        assert_eq!(id(&m, MPCD), "TSD", "the backup TSD");
        assert_eq!(id(&m, LEFT), "AG_RDR");
        assert_eq!(m.cautions_on(), Some(LEFT));
        m.set_backup(false);
        assert_eq!(id(&m, RIGHT), "TGT_IR", "the A/G program chosen meanwhile");
        assert_eq!(m.cautions_on(), Some(RIGHT));
        let mut baz = Mpd::default();
        baz.fit(["VSD", "RWR", ""], &["ARMT"], &[("ARMT", &[AA])], false);
        baz.set_backup(true);
        assert!(!baz.backup());
    }

    #[test]
    fn cautions_in_three_columns_and_moved() {
        let mut m = Mpd::default();
        let n = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        m.set_cautions(&n(&["L GEN", "UTL B", "ENGINE", "CAS YAW", "BINGO FUEL"]), false);
        m.set_cautions(&n(&["L GEN", "UTL B", "ENGINE", "CAS YAW", "BINGO FUEL", "ECS"]), false);
        assert!(m.caution_lines(LEFT).is_empty());
        assert_eq!(
            m.caution_lines(RIGHT),
            vec![(0, 0, "L GEN"), (0, 1, "UTL B"), (1, 0, "CAS YAW"), (1, 1, "BINGO FUEL"), (2, 0, "ECS")],
            "fig. 1-11's five, the light-only ENGINE left out"
        );
        m.castle(TO_LEFT);
        assert_eq!(m.caution_unit, RIGHT, "the castle alone steps the format");
        m.mc_held = true;
        assert!(m.castle(TO_LEFT));
        assert_eq!(m.cautions_on(), Some(LEFT));
        m.mc_held = false;
        m.set_cautions(&n(&["ECS", "L GEN", "R GEN"]), true);
        assert_eq!(m.caution_lines(MPCD), vec![(0, 0, "L GEN"), (1, 0, "ECS"), (2, 0, "R GEN")], "on the MPCD only");
        let shown = m.shown(MPCD);
        assert!(m.castle(AFT));
        assert_eq!((m.cautions_on(), m.shown(MPCD)), (None, shown), "aft removes them");
        m.castle(AFT);
        assert_eq!(m.cautions_on(), Some(MPCD), "a second move restores them");
        m.set_cautions(&n(&["ECS"]), false);
        assert_eq!(m.cautions_on(), Some(LEFT));
    }

    #[test]
    fn event_marks_the_recorder() {
        let mut m = Mpd::default();
        m.press(LEFT, PB_MENU);
        assert_eq!(m.press(LEFT, 19), None);
        assert_eq!((m.marks, id(&m, LEFT)), (1, "MENU"), "EVENT shows no format");
    }

    #[test]
    fn ag_radar_command_refused_in_aa_priority_or_near_release() {
        let mut m = Mpd::default();
        m.set_master(AG);
        assert_eq!(id(&m, LEFT), "AG_RDR");
        for (aa, t, ok) in
            [(true, None, false), (false, Some(14.0), false), (false, Some(16.0), true), (false, None, true)]
        {
            m.take(None);
            m.set_ag_refusal(aa, t);
            assert_eq!(m.take(Some(LEFT)), ok, "{aa} {t:?}");
        }
        m.set_ag_refusal(true, None);
        assert!(m.take(Some(RIGHT)), "another format is still taken");
    }

    #[test]
    fn colour_and_video_limits() {
        let mut m = Mpd::default();
        m.press(MPCD, PB_MENU);
        assert_eq!(m.legends(MPCD).0[13], "", "no A/G radar on the MPCD");
        m.press(MPCD, 14);
        assert_eq!(id(&m, MPCD), "MENU");
        assert_eq!(m.legends(MPCD).0[7], "", "WPN 1 only with a video weapon");
        m.set_video(true);
        m.press(MPCD, 8);
        assert_eq!(id(&m, MPCD), "WPN1");
        m.set_video(false);
        assert_eq!(id(&m, MPCD), "MENU");
    }

    #[test]
    fn programming_and_master_modes() {
        let mut m = Mpd::default();
        m.units[LEFT].program.clear();
        m.press(LEFT, PB_MENU);
        m.press(LEFT, PB_PROG);
        m.press(LEFT, 12); // TGT IR, no master mode
        m.press(LEFT, PB_MM); // A/A
        m.press(LEFT, 15); // A/A RDR with A/A
        m.press(LEFT, PB_MM); // A/G
        m.press(LEFT, 12); // TGT IR gets A/G
        m.press(LEFT, PB_MM); // NAV
        m.press(LEFT, 4); // TF with NAV
        m.press(LEFT, 3); // a fourth: refused
        let p: Vec<(&str, u8)> = m.units[LEFT].program.iter().map(|p| (FORMATS[p.0].id, p.1)).collect();
        assert_eq!(p, [("TGT_IR", 1 << AG), ("AA_RDR", 1 << AA), ("TF", 1 << NAV)]);
        let (t, b) = m.legends(LEFT);
        assert!(b[5] && b[11] && b[14] && b[3] && !b[2] && t[6] == "NAV");
        // A master mode on one format a display: NAV moves from TF to A/A RDR (a side format keeps its A/A too).
        m.press(LEFT, 15);
        assert_eq!(m.units[LEFT].program[1].1, 1 << AA | 1 << NAV);
        assert_eq!(m.units[LEFT].program[2].1, 0);
        // The bottom row's WPN 1 takes one master mode only.
        m.set_video(true);
        m.press(LEFT, PB_MM); // none
        m.press(LEFT, 4); // TF out
        m.press(LEFT, PB_MM); // A/A
        m.press(LEFT, PB_MM); // A/G
        m.press(LEFT, 8); // WPN 1 with A/G (TGT IR loses it)
        m.press(LEFT, PB_MM); // NAV
        m.press(LEFT, 8); // NAV replaces A/G there, leaves A/A RDR
        let p: Vec<(&str, u8)> = m.units[LEFT].program.iter().map(|p| (FORMATS[p.0].id, p.1)).collect();
        assert_eq!(p, [("TGT_IR", 0), ("AA_RDR", 1 << AA), ("WPN1", 1 << NAV)]);
        m.press(LEFT, PB_PROG);
        m.press(LEFT, PB_MENU);
        m.press(LEFT, PB_MENU);
        m.set_master(AA);
        assert_eq!(id(&m, LEFT), "AA_RDR");
        assert_eq!((id(&m, RIGHT), id(&m, MPCD)), ("ARMT", "TSD"));
        m.set_master(NAV);
        assert_eq!((id(&m, LEFT), id(&m, RIGHT)), ("WPN1", "HSI"));
        m.set_master(INST);
        assert_eq!((id(&m, LEFT), id(&m, MPCD), id(&m, RIGHT)), ("AA_RDR", "ADI", "HSI"));
    }

    #[test]
    fn castle_scrolls_and_takes_command() {
        let mut m = Mpd::default();
        assert!(m.castle(AFT));
        assert_eq!(id(&m, MPCD), "ADI", "the MPCD's rotation: TSD then ADI");
        m.units[MPCD].program.retain(|p| p.0 != fi("ADI"));
        m.show(MPCD, fi("TSD"));
        m.castle(AFT);
        assert_eq!(id(&m, MPCD), "ADI", "the first aft move: the ADI");
        m.castle(AFT);
        assert_eq!(id(&m, MPCD), "TSD");
        m.castle(TO_RIGHT);
        assert_eq!(id(&m, RIGHT), "ARMT");
        // Take command: press, then move within two seconds.
        assert_eq!(m.soi(), "");
        m.castle_press();
        m.tick(1.5);
        assert!(m.castle(TO_LEFT));
        assert_eq!((m.soi(), m.commanded(LEFT)), ("FCR", true));
        assert_eq!(id(&m, LEFT), "AA_RDR", "the move took command, no scroll");
        // Too late: the move scrolls.
        m.castle_press();
        m.tick(2.1);
        m.castle(TO_LEFT);
        assert_eq!(id(&m, LEFT), "AG_RDR");
        assert_eq!(m.soi(), "", "the commanded format out of view: its HOTAS waits");
        m.castle(TO_LEFT);
        assert_eq!(m.soi(), "FCR", "back in view");
        // A format without take command; then the HUD.
        m.castle_press();
        assert!(!m.castle(TO_RIGHT));
        m.castle_press();
        assert!(m.castle(FWD));
        assert_eq!(m.command, (None, None));
    }

    #[test]
    fn game_master_modes() {
        use crate::master::Master;
        let m = |g: Master| master_of(g as u8);
        assert_eq!(
            [m(Master::Nav), m(Master::Missiles), m(Master::AaGun), m(Master::Bombs), m(Master::Tv)],
            [NAV, AA, AA, AG, AG]
        );
    }

    #[test]
    fn the_baz_has_two_fixed_scopes_and_its_own_menu() {
        let mut m = Mpd::default();
        assert!(!m.offered(LEFT, fi("VSD")) && !m.offered(RIGHT, fi("RWR")), "not the Ra'am's");
        let menu = ["ADI", "ARMT", "HSI", "TSD", "BIT", "DTM"];
        m.fit(["VSD", "RWR", ""], &menu, &[("TSD", &[NAV]), ("ARMT", &[AA, AG]), ("HSI", &[])], false);
        let scopes = |m: &Mpd| (id(m, LEFT), id(m, RIGHT));
        for k in [AA, AG, INST, NAV] {
            m.set_master(k);
            assert_eq!(scopes(&m), ("VSD", "RWR"), "master mode {k}");
            assert_eq!(id(&m, MPCD), ["TSD", "ARMT", "ARMT", "ADI"][usize::from(k)]);
        }
        for pb in 1..=20 {
            assert_eq!((m.press(LEFT, pb), m.press(RIGHT, pb)), (None, None), "the scopes have no push buttons");
        }
        for dir in [TO_LEFT, TO_RIGHT] {
            assert!(!m.castle(dir), "nor another format");
        }
        assert_eq!((scopes(&m), m.legends(LEFT).0.concat()), (("VSD", "RWR"), String::new()));
        m.press(MPCD, PB_MENU);
        let (t, _) = m.legends(MPCD);
        assert_eq!(
            (t[0].as_str(), t[3].as_str(), t[11].as_str(), t[18].as_str()),
            ("ADI", "", "", ""),
            "no F-15E format"
        );
        m.press(MPCD, 19);
        assert_eq!(m.marks, 0, "no EVENT");
        m.press(MPCD, 4);
        assert_eq!(id(&m, MPCD), "MENU", "no TF");
        m.set_cautions(&["L GEN".into()], true);
        assert!((0..3).all(|u| m.caution_lines(u).is_empty()), "its cautions are lights");
        m.castle_press();
        m.castle(TO_LEFT);
        assert_eq!(m.soi(), "FCR", "take command of the radar scope");
    }

    #[test]
    fn an_unknown_format_in_a_definition_is_left_out() {
        let mut m = Mpd::default();
        m.fit(["VSD", "RWR", ""], &["ADI", "TSD", "NEW"], &[("NEW", &[AA]), ("TSD", &[NAV]), ("NEW", &[AG])], false);
        assert_eq!((id(&m, MPCD), m.units[MPCD].program.len()), ("TSD", 1));
    }

    #[test]
    fn formats_have_one_button_each() {
        for (i, a) in FORMATS.iter().enumerate() {
            if a.menu == 0 {
                continue;
            }
            assert!((1..=20).contains(&a.pb) && ![PB_PROG, PB_MM, PB_MENU].contains(&a.pb), "{}", a.id);
            assert!(FORMATS[i + 1..].iter().all(|b| (a.menu, a.pb) != (b.menu, b.pb) && a.id != b.id), "{}", a.id);
        }
    }
}
