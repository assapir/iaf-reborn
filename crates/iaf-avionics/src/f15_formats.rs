//! The F-15I's display formats' own logic (docs/f15i.md §4.2; TO 1F-15E-1): the engine monitor format's values (ENG,
//! fig. 1-4), the overload warning system's stored matrix (OWS, fig. 1-10, pp. 1-35 to 1-36), the built-in test (BIT,
//! fig. 1-12, pp. 1-39 to 1-41) and the video tape recorder set (VTRS, fig. 1-48, pp. 1-132 to 1-136). The frame
//! (`mpd.rs`) holds one of each; `shared/cockpit/f15/<id>.gd` draws them.

// --- The HUD control panel ------------------------------------------------------------------------------------------

/// VID BRT's steps, the third the 12 o'clock it is usually left at (TO p. 1-69); the values are ours.
pub const VID_BRT: [f64; 5] = [0.7, 0.85, 1.0, 1.15, 1.3];
/// VID CONT's steps, the first its detented OFF (no raster; TO p. 1-69); the values are ours.
pub const VID_CONT: [f64; 4] = [0.0, 0.5, 0.75, 1.0];

/// The HUD control panel's switches (fig. 1-21) the sim keeps here: the SYM switch at REJ, VID BRT, VID CONT and the
/// test button held. SYM BRT and DAY / AUTO / NIGHT are the sim's settings.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HudPanel {
    pub rej: bool,
    pub brt: usize,
    pub cont: usize,
    pub test: bool,
}

impl Default for HudPanel {
    /// NORM, VID BRT at 12 o'clock, VID CONT full (inferred).
    fn default() -> Self {
        HudPanel { rej: false, brt: 2, cont: VID_CONT.len() - 1, test: false }
    }
}

impl HudPanel {
    /// The next VID BRT step, round to the first.
    pub fn step_brt(&mut self) {
        self.brt = (self.brt + 1) % VID_BRT.len();
    }

    /// The next VID CONT step, round to OFF.
    pub fn step_cont(&mut self) {
        self.cont = (self.cont + 1) % VID_CONT.len();
    }
}

// --- ENG ------------------------------------------------------------------------------------------------------------

/// The engine format's rows with the F100-PW-229's display ranges and steps (TO p. 1-8A, "-229 ENGINES"): name, the
/// lowest and highest value shown, the step.
pub const ENG_ROWS: [(&str, f64, f64, f64); 5] = [
    ("RPM%", 0.0, 110.0, 1.0),
    ("TEMP\u{b0} C", 100.0, 1375.0, 1.0),
    ("FF/PPH", 0.0, 150_000.0, 10.0),
    ("NOZ POS%", 0.0, 100.0, 1.0),
    ("OIL PSI", 0.0, 100.0, 1.0),
];

/// One value of row `row`: its text and whether it is boxed. Out of the row's range the limit is shown, boxed (yellow
/// on the MPCD, brighter on an MPD: the drawing's); an invalid value (NaN: no signal) shows OFF (TO p. 1-8).
pub fn eng_cell(row: usize, v: f64) -> (String, bool) {
    let (_, lo, hi, step) = ENG_ROWS[row];
    if !v.is_finite() {
        return ("OFF".into(), false);
    }
    let c = v.clamp(lo, hi);
    (format!("{}", ((c / step).round() * step) as i64), v < lo || v > hi)
}

/// The two engines' values for the rows (`[row][engine]`) from the flight model's instruments: `better` the Better
/// engine needles (three an engine: THROTTLE, RPM 0..1.1, TEMP / 1000 °C), `temp_c` the FTIT, `noz_oil` [nozzle %,
/// oil psi] an engine, `ff_pph` the jet's fuel flow, shared by the engines turning (the 6-DoF has one engine; each
/// engine's own flow comes with C1's two engines).
pub fn eng_values(better: &[f32], temp_c: &[f32], noz_oil: &[f32], ff_pph: f64) -> [[f64; 2]; 5] {
    let g = |s: &[f32], i: usize| s.get(i).map_or(f64::NAN, |v| f64::from(*v));
    let rpm = [g(better, 1), g(better, 4)].map(|r| r * 100.0);
    let turning = rpm.iter().filter(|r| **r > 1.0).count().max(1) as f64;
    let ff = rpm.map(|r| if r > 1.0 { ff_pph / turning } else { 0.0 });
    [rpm, [g(temp_c, 0), g(temp_c, 1)], ff, [g(noz_oil, 0), g(noz_oil, 2)], [g(noz_oil, 1), g(noz_oil, 3)]]
}

/// ATDP TEST is offered in low-speed ground operation only (TO p. 1-8A): on the ground below this ground speed (kt;
/// inferred, a taxi speed).
pub const ATDP_MAX_KT: f64 = 30.0;

// --- OWS ------------------------------------------------------------------------------------------------------------

/// The matrix's components (fig. 1-10's header after ACC and OVL).
pub const OWS_PARTS: [&str; 7] = ["FUS", "WNG", "LTL", "RTL", "PYL", "CFT", "MIT"];
pub const FUS: u8 = 1;
pub const WNG: u8 = 1 << 1;
pub const PYL: u8 = 1 << 4;
pub const CFT: u8 = 1 << 5;
/// Conditions are stored from 85 % of the limit (TO p. 1-36).
pub const STORE_AT: f64 = 0.85;
/// The negative load limit (g; inferred: the TO's OWS limits are positive, fig. 1-10 shows negative entries).
pub const NEG_LIMIT: f64 = -3.0;
/// The stored list's length (the format shows the latest that fit).
const KEEP: usize = 30;

/// One stored overload condition: ACC (g × 10), OVL (%), and each component's severity code (None: not loaded).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct OwsEntry {
    pub acc: i32,
    pub ovl: u32,
    pub codes: [Option<u8>; 7],
}

/// The severity code of an overload percentage (TO p. 1-36): 0 to 100 % 0, then one a 10 %, 5 from 141 %.
pub fn severity(ovl: u32) -> u8 {
    if ovl <= 100 { 0 } else { ((ovl - 91) / 10).min(5) as u8 }
}

/// The percent overload: a whole percentage, 100.01 % shown as 101 (TO p. 1-36).
pub fn overload_pct(g: f64, limit: f64) -> u32 {
    let lim = if g < 0.0 { NEG_LIMIT } else { limit.max(1.0) };
    (g / lim * 100.0 - 1e-9).ceil().max(0.0) as u32
}

/// The central computer's overload memory (fig. 1-10): the worst and latest conditions, the stored list, the flight's
/// lowest and highest g.
#[derive(Clone, Debug, PartialEq)]
pub struct OwsMatrix {
    pub worst: Option<OwsEntry>,
    pub latest: Option<OwsEntry>,
    /// Stored conditions, oldest first.
    pub list: Vec<OwsEntry>,
    pub min_g: f64,
    pub max_g: f64,
    /// The excursion over STORE_AT in progress: its peak.
    cur: Option<OwsEntry>,
}

impl Default for OwsMatrix {
    /// Empty, the lowest and highest g the 1 g at rest.
    fn default() -> Self {
        OwsMatrix { worst: None, latest: None, list: vec![], min_g: 1.0, max_g: 1.0, cur: None }
    }
}

impl OwsMatrix {
    /// One frame: load factor `g`, the OWS's allowable g `limit` (0: no OWS), `parts` the components the limiting
    /// chart stands for (FUS / WNG / PYL / CFT bits; which component each chart limits is inferred). An excursion from
    /// 85 % of the limit is stored at its peak once the load falls back under 85 %.
    pub fn step(&mut self, g: f64, limit: f64, parts: u8) {
        self.min_g = self.min_g.min(g);
        self.max_g = self.max_g.max(g);
        if limit <= 0.0 {
            return;
        }
        let lim = if g < 0.0 { NEG_LIMIT } else { limit };
        if g / lim >= STORE_AT {
            let ovl = overload_pct(g, limit);
            if self.cur.is_none_or(|c| ovl > c.ovl) {
                let code = severity(ovl);
                let parts = if g < 0.0 { FUS } else { parts };
                let codes = std::array::from_fn(|i| (parts & (1 << i) != 0).then_some(code));
                self.cur = Some(OwsEntry { acc: (g * 10.0).round() as i32, ovl, codes });
            }
        } else if let Some(e) = self.cur.take() {
            self.latest = Some(e);
            if self.worst.is_none_or(|w| e.ovl > w.ovl) {
                self.worst = Some(e);
            }
            self.list.push(e);
            if self.list.len() > KEEP {
                self.list.remove(0);
            }
        }
    }

    /// CLR: clears the matrix with weight on wheels (TO p. 1-36); true when cleared.
    pub fn clear(&mut self, on_ground: bool) -> bool {
        if on_ground {
            *self = OwsMatrix::default();
        }
        on_ground
    }
}

/// The components a limiting chart stands for: the airplane chart the wing (fig. A9-26 / A9-27), the CFT / airplane
/// interface chart the CFTs (figs. A9-28 to A9-35); wing stores add the pylons (inferred: the TO gives the charts, not
/// the components).
pub fn ows_parts(interface: bool, wing_stores: bool) -> u8 {
    (if interface { CFT } else { WNG }) | if wing_stores { PYL } else { 0 }
}

// --- BIT ------------------------------------------------------------------------------------------------------------

/// The BIT format's periphery (fig. 1-12): each push button's systems, tested together; `ground` only on the ground.
pub struct BitOption {
    pub pb: u8,
    pub systems: &'static [&'static str],
    pub ground: &'static [&'static str],
}

pub const BIT_OPTIONS: [BitOption; 12] = [
    BitOption { pb: 1, systems: &["DSPL", "UFC", "EMD"], ground: &["DSPL"] },
    BitOption { pb: 2, systems: &["AIM"], ground: &[] },
    BitOption { pb: 3, systems: &["RDR"], ground: &[] },
    BitOption { pb: 4, systems: &["LANT", "RALT"], ground: &[] },
    BitOption { pb: 5, systems: &["ADC", "EXCS"], ground: &["ADC", "EXCS"] },
    BitOption { pb: 6, systems: &["TCN", "COMM", "ADF"], ground: &[] },
    BitOption { pb: 7, systems: &["AAI", "IFF", "M/4"], ground: &[] },
    BitOption { pb: 8, systems: &["AIU"], ground: &[] },
    BitOption { pb: 9, systems: &["INS"], ground: &["INS"] },
    BitOption { pb: 15, systems: &["TEWS"], ground: &[] },
    BitOption { pb: 14, systems: &["AFCS"], ground: &["AFCS"] },
    BitOption { pb: 13, systems: &["RMR"], ground: &[] },
];
/// AUTO, STOP, MAINT and DETAIL (fig. 1-12: AUTO PB20, STOP PB19 while testing, MAINT PB18, DETAIL PB17).
pub const PB_AUTO: u8 = 20;
pub const PB_STOP: u8 = 19;
pub const PB_MAINT: u8 = 18;
pub const PB_DETAIL: u8 = 17;
/// The systems AUTO BIT tests (TO p. 1-41's list, in its order).
pub const AUTO_LIST: [&str; 24] = [
    "AAI", "ADC", "ADF", "AIM", "AIU 1A", "AIU 1B", "AIU 2", "CMD", "COMM", "EMD", "EWWS", "EXCS", "FWD UFC", "IBS",
    "ICS", "IFF", "M/4", "MPDP", "RALT", "RDR", "RMR", "RWR", "TCN", "AFT UFC",
];
/// Not tested by AUTO BIT airborne (TO p. 1-41; the radar altimeter neither with the TF radar on).
const AUTO_GROUND: [&str; 3] = ["EXCS", "ADC", "MPDP"];
/// AUTO BIT runs about 1 minute without the radar, 3 1/2 to 4 with it (TO p. 1-41): the systems in fours, 10 s each
/// (six rounds), the radar alongside for 210 s (the split inferred). A system shows at least 2 s in the window.
pub const BIT_S: f64 = 10.0;
pub const RDR_BIT_S: f64 = 210.0;
const AT_ONCE: usize = 4;
/// STOP ends every test but these, which run on (TO p. 1-41; ICSCP has no system of its own here).
const RUN_ON: [&str; 2] = ["RDR", "RALT"];

/// The damage flags (docs/damage.md) each BIT system fails by: the F-16's fault list's (f16_mfd.gd FAULTS) for the
/// F-15E's systems (inferred).
pub const BIT_FAULTS: [(&str, &[usize]); 7] = [
    ("RDR", &[15]),
    ("INS", &[11]),
    ("RWR", &[14]),
    ("CMD", &[1]),
    ("AFCS", &[24, 18, 6]),
    ("PACS", &[20, 13]),
    ("DSPL", &[12]),
];

/// The BIT format's state.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Bit {
    /// Systems in test: (name, seconds left).
    pub in_test: Vec<(String, f64)>,
    /// AUTO's systems still to test.
    queue: Vec<String>,
    pub auto: bool,
    /// Systems that failed their initiated test this flight.
    tested_bad: Vec<String>,
    /// Every system seen failed this flight (MAINT; inferred).
    pub latched: Vec<String>,
    /// The page: 0 the BIT display, 1 MAINT, 2 DETAIL.
    pub page: u8,
    /// The F-15E's systems this jet does not have, by the first word of their name: neither listed nor tested.
    pub without: Vec<String>,
}

/// The systems failed now by the damage flags.
pub fn failed_systems(flags: &[bool]) -> Vec<&'static str> {
    BIT_FAULTS.iter().filter(|(_, f)| f.iter().any(|i| flags.get(*i).copied().unwrap_or(false))).map(|x| x.0).collect()
}

impl Bit {
    fn fitted(&self, name: &str) -> bool {
        !self.without.iter().any(|w| name == w || name.strip_prefix(w.as_str()).is_some_and(|r| r.starts_with(' ')))
    }

    /// DETAIL's rows ([`detail`]) for this jet.
    pub fn detail(&self, flags: &[bool]) -> Vec<(&'static str, bool)> {
        detail(flags).into_iter().filter(|d| self.fitted(d.0)).collect()
    }

    /// The periphery's options shown: by the ground / airborne rule and armed TF (AIU, RALT and LANT removed); none
    /// while a test runs (STOP then).
    pub fn options(&self, on_ground: bool, tf_armed: bool) -> Vec<(u8, String)> {
        if self.testing() {
            return vec![];
        }
        BIT_OPTIONS
            .iter()
            .filter_map(|o| {
                let s: Vec<&str> = o
                    .systems
                    .iter()
                    .copied()
                    .filter(|s| on_ground || !o.ground.contains(s))
                    .filter(|s| self.fitted(s))
                    .filter(|s| !(tf_armed && ["AIU", "RALT", "LANT"].contains(s)))
                    .collect();
                (!s.is_empty()).then(|| (o.pb, s.join(" ")))
            })
            .collect()
    }

    pub fn testing(&self) -> bool {
        !self.in_test.is_empty() || !self.queue.is_empty()
    }

    /// A push button: an option starts its systems' test, AUTO the AUTO BIT (`radar_on`: the radar is tested too),
    /// STOP ends the tests, MAINT / DETAIL their pages (again: back).
    pub fn press(&mut self, pb: u8, on_ground: bool, tf_armed: bool, radar_on: bool) {
        if self.page > 0 {
            if pb == PB_MAINT || pb == PB_DETAIL {
                self.page = 0;
            }
            return;
        }
        if self.testing() {
            if pb == PB_STOP {
                let keep = |n: &str| self.auto && RUN_ON.contains(&n);
                self.in_test.retain(|(n, _)| keep(n));
                self.queue.clear();
                self.auto = false;
            }
            return;
        }
        match pb {
            PB_AUTO => {
                self.auto = true;
                self.queue = AUTO_LIST
                    .iter()
                    .filter(|s| on_ground || !AUTO_GROUND.contains(s))
                    .filter(|s| self.fitted(s))
                    .filter(|s| !(**s == "RALT" && !on_ground && tf_armed))
                    .filter(|s| **s != "RDR")
                    .map(|s| s.to_string())
                    .collect();
                if radar_on {
                    self.in_test.push(("RDR".into(), RDR_BIT_S));
                }
                self.next();
            }
            PB_MAINT => self.page = 1,
            PB_DETAIL => self.page = 2,
            _ => {
                if let Some((_, s)) = self.options(on_ground, tf_armed).into_iter().find(|o| o.0 == pb) {
                    for n in s.split(' ') {
                        self.in_test.push((n.into(), if n == "RDR" { RDR_BIT_S } else { BIT_S }));
                    }
                }
            }
        }
    }

    /// AUTO's next systems into the window, up to four besides the radar.
    fn next(&mut self) {
        while self.in_test.iter().filter(|t| t.0 != "RDR").count() < AT_ONCE && !self.queue.is_empty() {
            self.in_test.push((self.queue.remove(0), BIT_S));
        }
    }

    /// Time passes; `failed` the systems failed now (`failed_systems`): a finished test that failed goes to the
    /// failure window.
    pub fn tick(&mut self, dt: f64, failed: &[&str]) {
        for t in self.in_test.iter_mut() {
            t.1 -= dt;
        }
        let bad = |n: &str| failed.iter().any(|f| n.starts_with(f));
        for (n, _) in self.in_test.iter().filter(|t| t.1 <= 0.0) {
            if bad(n) && !self.tested_bad.contains(n) {
                self.tested_bad.push(n.clone());
            }
        }
        self.in_test.retain(|t| t.1 > 0.0);
        self.next();
        if !self.testing() {
            self.auto = false;
        }
        for f in failed {
            if !self.latched.iter().any(|l| l == f) {
                self.latched.push(f.to_string());
            }
        }
    }

    /// The failure window: the systems failed by continuous monitoring and those that failed their initiated test.
    pub fn failures(&self, failed: &[&str]) -> Vec<String> {
        let mut out: Vec<String> = failed.iter().map(|s| s.to_string()).collect();
        for t in &self.tested_bad {
            if !out.contains(t) {
                out.push(t.clone());
            }
        }
        out
    }
}

/// DETAIL's functional status (TO p. 1-42: the AFCS, the TGT pod, the NAV FLIR and the TF radar): each one's name and
/// GO / NO-GO from the damage flags (the AFCS by the flight control flags; the LANTIRN pods have no damage flag of
/// their own: inferred).
fn detail(flags: &[bool]) -> Vec<(&'static str, bool)> {
    let f = |i: usize| flags.get(i).copied().unwrap_or(false);
    vec![("AFCS", !(f(24) || f(18) || f(6))), ("TGT FLIR", true), ("NAV FLIR", true), ("TF RDR", true)]
}

// --- VTRS -----------------------------------------------------------------------------------------------------------

/// The record options (fig. 1-48): front cockpit down the left (PB1 HUD, PB2 LEFT MPD, PB3 MPCD, PB4 RIGHT MPD), aft
/// cockpit down the right (PB15 LEFT MPCD, PB14 LEFT MPD, PB13 RIGHT MPD, PB12 RIGHT MPCD).
pub const REC_OPTIONS: [(u8, &str); 8] = [
    (1, "HUD"),
    (2, "LEFT MPD"),
    (3, "MPCD"),
    (4, "RIGHT MPD"),
    (15, "LEFT MPCD"),
    (14, "LEFT MPD"),
    (13, "RIGHT MPD"),
    (12, "RIGHT MPCD"),
];
/// The front displays' record options by frame display (0 the left MPD, 1 the right MPD, 2 the MPCD).
pub const FRONT_OPTION: [u8; 3] = [1, 3, 2];
/// The VTRS options' push buttons: OFF, STBY, RUN, AUTO (fig. 1-48).
pub const PB_OFF: u8 = 6;
pub const PB_STBY: u8 = 7;
pub const PB_RUN: u8 = 8;
pub const PB_VAUTO: u8 = 10;
pub const OFF: u8 = 0;
pub const STBY: u8 = 1;
pub const RUN: u8 = 2;
/// Formats that cannot share a split-screen recording: of two, only the first selected records (TO p. 1-134; NAV FLIR
/// is the HUD's picture, not a format here).
pub const NO_SPLIT: [&str; 5] = ["TSD", "WPN1", "WPN2", "TGT_IR", "TF"];
/// AUTO records the HUD with the gun selected and a radar target within this range (m; 10 NM, TO p. 1-136).
pub const AUTO_GUN_M: f64 = 18_520.0;
/// The tape's length (min; inferred: the TO gives the counter, not the tape).
pub const TAPE_MIN: f64 = 120.0;

/// The VTRS.
#[derive(Clone, Debug, PartialEq)]
pub struct Vtrs {
    /// The record options picked (REC_OPTIONS index), priority order: at most two.
    pub picks: Vec<u8>,
    /// OFF, STBY or RUN.
    pub mode: u8,
    pub auto: bool,
    /// STBY or RUN tried with no record option: the cue in the middle of the format.
    pub cue: bool,
    /// Non-programmed recording of the front displays (their RCD push buttons).
    pub rcd: [bool; 3],
    /// STBY's recording after the pickle: seconds left.
    stby_s: f64,
    /// AUTO's recording after an A/A missile launch: seconds left.
    auto_s: f64,
    /// Tape left (min).
    pub tape_min: f64,
    /// The record switch at ENABLE (the VTRS panel).
    pub enabled: bool,
    /// The stick trigger's first detent held: the HUD's non-programmed recording (p. 1-133).
    pub trigger: bool,
}

impl Default for Vtrs {
    fn default() -> Self {
        Vtrs {
            picks: vec![],
            mode: OFF,
            auto: false,
            cue: false,
            rcd: [false; 3],
            stby_s: 0.0,
            auto_s: 0.0,
            tape_min: TAPE_MIN,
            enabled: true,
            trigger: false,
        }
    }
}

/// What records this frame.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Recording {
    /// Programmed recording of each record option (REC_OPTIONS index).
    pub options: [bool; 8],
    /// The HUD records (programmed, or AUTO).
    pub hud: bool,
    /// Non-programmed recording of the front displays.
    pub rcd: [bool; 3],
}

impl Recording {
    pub fn any(&self) -> bool {
        self.hud || self.options.iter().any(|x| *x) || self.rcd.iter().any(|x| *x)
    }
}

impl Vtrs {
    /// A push button on the VTRS format: a record option picked or dropped (a third ignored; dropping the first makes
    /// the second the first), OFF, STBY, RUN (STBY / RUN with no option: the cue, OFF stays), AUTO on or off.
    pub fn press(&mut self, pb: u8) {
        if let Some(i) = REC_OPTIONS.iter().position(|o| o.0 == pb) {
            let i = i as u8;
            if let Some(k) = self.picks.iter().position(|p| *p == i) {
                self.picks.remove(k);
            } else if self.picks.len() < 2 {
                self.picks.push(i);
                self.cue = false;
            }
            if self.picks.is_empty() {
                self.mode = OFF;
            }
            return;
        }
        match pb {
            PB_OFF => self.mode = OFF,
            PB_STBY | PB_RUN if self.picks.is_empty() => self.cue = true,
            PB_STBY => self.mode = STBY,
            PB_RUN => self.mode = RUN,
            PB_VAUTO => self.auto = !self.auto,
            _ => {}
        }
    }

    /// The panel's reset knob: the minutes remaining counter back to a full tape.
    pub fn reset_counter(&mut self) {
        self.tape_min = TAPE_MIN;
    }

    /// A display's RCD push button: its non-programmed recording on or off (two displays at most).
    pub fn rcd_press(&mut self, u: usize) {
        if self.rcd[u] || self.rcd.iter().filter(|x| **x).count() < 2 {
            self.rcd[u] = !self.rcd[u];
        }
    }

    /// A release (the pickle): with STBY the programmed displays record for an A/A missile's time of flight plus 5 s,
    /// an A/G release plus 10 s; with AUTO an A/A missile launch records the HUD for its time of flight plus 5 s.
    pub fn release(&mut self, aa: bool, tof_s: f64) {
        let t = if aa { tof_s.max(0.0) + 5.0 } else { 10.0 };
        if self.mode == STBY {
            self.stby_s = self.stby_s.max(t);
        }
        if aa && self.auto {
            self.auto_s = self.auto_s.max(t);
        }
    }

    /// One frame: `consent` the pickle held in A/G (STBY records from weapon consent), `gun_close` the gun selected
    /// with a radar target within 10 NM (AUTO), `shown` the front displays' formats (the split-screen rule). Returns
    /// what records; the tape runs while anything does, and nothing records at its end or with the switch off.
    pub fn tick(&mut self, dt: f64, consent: bool, gun_close: bool, shown: [&str; 3]) -> Recording {
        self.stby_s = (self.stby_s - dt).max(0.0);
        self.auto_s = (self.auto_s - dt).max(0.0);
        let mut r = Recording::default();
        if !self.enabled || self.tape_min <= 0.0 {
            return r;
        }
        let auto = self.auto && self.mode != OFF && (gun_close || self.auto_s > 0.0);
        let programmed = self.mode == RUN || (self.mode == STBY && (consent || self.stby_s > 0.0));
        if auto {
            r.hud = true;
        } else if programmed {
            let fmt = |i: u8| match i {
                0 => "HUD",
                1 => shown[0],
                2 => shown[2],
                3 => shown[1],
                _ => "",
            };
            let both_unsplit = self.picks.len() == 2 && self.picks.iter().all(|p| NO_SPLIT.contains(&fmt(*p)));
            for (k, p) in self.picks.iter().enumerate() {
                if k == 0 || !both_unsplit {
                    r.options[*p as usize] = true;
                }
            }
            r.hud = r.options[0];
        }
        if !auto {
            r.rcd = self.rcd;
            r.hud |= self.trigger;
        }
        if r.any() {
            self.tape_min = (self.tape_min - dt / 60.0).max(0.0);
        }
        r
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn eng_cells_limits_and_off() {
        assert_eq!(eng_cell(0, 77.4), ("77".into(), false));
        assert_eq!(eng_cell(1, 50.0), ("100".into(), true), "under the range: the lowest, boxed");
        assert_eq!(eng_cell(2, 9087.0), ("9090".into(), false), "10 pph steps");
        assert_eq!(eng_cell(4, f64::NAN), ("OFF".into(), false));
        let v = eng_values(&[1.0, 0.75, 0.8, 1.0, 0.0, 0.0], &[900.0, 300.0], &[5.0, 45.0, 0.0, 0.0], 8000.0);
        assert_eq!((v[0], v[2], v[4]), ([75.0, 0.0], [8000.0, 0.0], [45.0, 0.0]), "the flow on the engine turning");
    }

    #[test]
    fn ows_severity_and_overload() {
        assert_eq!([0, 100, 101, 110, 111, 140, 141, 200].map(severity), [0, 0, 1, 1, 2, 4, 5, 5]);
        assert_eq!(overload_pct(8.0, 8.0), 100);
        assert_eq!(overload_pct(8.0008, 8.0), 101, "100.01 % is 101");
        assert_eq!(overload_pct(-3.3, 8.0), 110);
    }

    #[test]
    fn ows_stores_each_excursion_at_its_peak() {
        let mut m = OwsMatrix::default();
        for g in [1.0, 6.0, 7.0, 8.4, 7.5, 6.0, 1.0, 7.5, 1.0, -2.0] {
            m.step(g, 8.0, ows_parts(false, true));
        }
        assert_eq!(m.list.iter().map(|e| (e.acc, e.ovl)).collect::<Vec<_>>(), [(84, 105), (75, 94)]);
        assert_eq!((m.worst.unwrap().ovl, m.latest.unwrap().ovl), (105, 94));
        assert_eq!(m.worst.unwrap().codes[1..5], [Some(1), None, None, Some(1)], "WNG and PYL");
        assert_eq!((m.min_g, m.max_g), (-2.0, 8.4));
        assert!(!m.clear(false) && m.worst.is_some(), "CLR only with weight on wheels");
        assert!(m.clear(true) && m.list.is_empty());
    }

    #[test]
    fn bit_lists_only_the_jets_own_systems() {
        let b = Bit { without: vec!["LANT".into(), "RALT".into(), "AIU".into(), "TGT".into()], ..Bit::default() };
        let all: Vec<(u8, String)> = b.options(true, false);
        assert!(all.iter().all(|o| o.0 != 4 && o.0 != 8), "{all:?}");
        assert_eq!(b.detail(&[]).len(), 3);
        let mut b = Bit { page: 0, ..b };
        b.press(PB_AUTO, true, false, false);
        assert!(!b.queue.iter().any(|q| q.starts_with("AIU")) && b.queue.contains(&"AFT UFC".to_string()));
    }

    #[test]
    fn bit_auto_runs_in_fours_and_stop_keeps_the_radar() {
        let mut b = Bit::default();
        assert_eq!(b.options(false, false).len(), 9, "ADC/EXCS, INS and AFCS only on the ground");
        assert_eq!(b.options(true, true).iter().find(|o| o.0 == 4), None, "armed TF: no LANT / RALT");
        b.press(PB_AUTO, false, false, true);
        assert!(b.auto && b.in_test.len() == 5 && b.options(false, false).is_empty(), "four and the radar");
        b.tick(BIT_S, &["CMD"]);
        assert_eq!(b.in_test.len(), 5);
        b.press(PB_STOP, false, false, true);
        assert_eq!(b.in_test.iter().map(|t| t.0.as_str()).collect::<Vec<_>>(), ["RDR"]);
        let mut b = Bit::default();
        b.press(3, true, false, true);
        b.tick(RDR_BIT_S, &["RDR"]);
        assert_eq!((b.testing(), b.failures(&[])), (false, vec!["RDR".to_string()]));
        assert_eq!(failed_systems(&[false, true]), ["CMD"]);
    }

    #[test]
    fn vtrs_options_priorities_and_recording() {
        let mut v = Vtrs::default();
        v.press(PB_RUN);
        assert!(v.cue && v.mode == OFF, "RUN with no option: the cue");
        for pb in [2, 12, 1] {
            v.press(pb);
        }
        assert_eq!(v.picks, [1, 7], "a third ignored");
        v.press(2);
        assert_eq!((v.picks.clone(), v.cue), (vec![7], false), "the second becomes the first");
        v.press(2);
        v.press(PB_STBY);
        let shown = ["TSD", "HSI", "TF"];
        assert!(!v.tick(1.0, false, false, shown).any(), "STBY waits for the pickle");
        v.release(false, 0.0);
        let r = v.tick(1.0, false, false, shown);
        assert!(r.options[7] && r.options[1], "A/G release: 10 s");
        v.press(PB_VAUTO);
        assert!(v.tick(1.0, false, true, shown).hud, "AUTO: the gun and a target within 10 NM");
        v.press(PB_RUN);
        v.press(12);
        v.press(3);
        let r = v.tick(1.0, false, false, shown);
        assert!(r.options[1] && !r.options[2], "TSD and TF: only the first records");
        v.rcd_press(0);
        v.rcd_press(1);
        v.rcd_press(2);
        assert_eq!(v.rcd, [true, true, false], "two displays at most");
        assert!(v.tape_min < TAPE_MIN);
    }

    #[test]
    fn hud_panel_knobs_go_round_from_their_start() {
        let mut p = HudPanel::default();
        assert_eq!((VID_BRT[p.brt], VID_CONT[p.cont]), (1.0, 1.0));
        p.step_cont();
        assert_eq!(VID_CONT[p.cont], 0.0, "the detented OFF");
        for _ in 0..VID_BRT.len() {
            p.step_brt();
        }
        assert_eq!(p.brt, 2);
    }

    #[test]
    fn the_trigger_records_the_hud_and_the_reset_refills_the_tape() {
        let mut v = Vtrs { trigger: true, ..Vtrs::default() };
        assert!(v.tick(60.0, false, false, [""; 3]).hud);
        assert!(v.tape_min < TAPE_MIN);
        v.reset_counter();
        assert_eq!(v.tape_min, TAPE_MIN);
        v.enabled = false;
        assert!(!v.tick(1.0, false, false, [""; 3]).hud);
    }
}
