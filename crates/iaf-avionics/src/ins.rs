//! The F-15I Ra'am's INS and present position keeping, after the F-15E's (TO 1F-15E-1 pp. 1-112 to 1-115, 1-124 to
//! 1-127, 2-22 to 2-25; docs/f15i.md §4.5): the INS's position error that grows once it navigates, the present
//! position (PP) keeping source the steering and the displays read (INS, MN, TCN, A/D), the PP entered on the UFC, the
//! alignment's HUD titling (GC / SH / IFA with OK, PP REQ, NO TAXI, HOLD, the quality XX.X, NAV DEGD) and the updates'
//! differences. The flight model keeps the true position: the error moves only where the jet thinks it is.
//!
//! A jet without drift data (`drift_nm_h` 0, the Sufa's) has no model: its offset is always zero (one rule,
//! [`InsNav::offset`]). World frame metres, UTM 36N (x east, y north).

const NM: f64 = 1852.0;
const FT: f64 = 0.3048;
const KT: f64 = NM / 3600.0;

/// The alignment's HUD titling shows nothing for this long after the alignment starts (TO p. 2-22: "After
/// approximately 7 seconds, HUD displays GC PP REQ or GC NO TAXI").
pub const TITLE_S: f64 = 7.0;
/// NO TAXI, the attitude not yet valid (TO p. 2-22: 60 s; the flight model's `INS_NO_TAXI_S`).
pub const NO_TAXI_S: f64 = 60.0;
/// The quality number counts down from this to [`Q_DONE`] over the rest of the alignment (TO p. 1-126: "a numerical
/// countdown from 15.9", "a full GC should result in an indication of approximately 1.0"; linear: inferred).
pub const Q_START: f64 = 15.9;
pub const Q_DONE: f64 = 1.0;
/// PP REQ: the stored position more than this far from the base point (TO p. 1-126: 2 NM).
pub const PP_REQ_M: f64 = 2.0 * NM;
/// The updates' differences show in feet up to this, beyond it in NM to a tenth (TO p. 2-25).
pub const FEET_MAX: f64 = 3000.0;
/// The mission navigator's own error, once an update put one in, fades as its GPS aiding pulls it back (s; inferred).
pub const MN_TAU_S: f64 = 60.0;

/// The PP keeping source (TO p. 1-65: "INS, MN, TCN or A/D; current selection is mission navigator").
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum PpSource {
    Ins,
    /// The mission navigator: the INS blended with the Ra'am's GPS (its Israeli GPS / INS, docs/f15i.md §1; that the
    /// MN is GPS-aided is inferred).
    #[default]
    Mn,
    /// The TACAN's range and bearing from the stored station's coordinates (the TACAN program, B11).
    Tcn,
    /// Air data dead reckoning: the true airspeed and heading with the wind entered on DATA 1.
    Ad,
}

impl PpSource {
    pub const ALL: [PpSource; 4] = [PpSource::Ins, PpSource::Mn, PpSource::Tcn, PpSource::Ad];

    pub fn name(self) -> &'static str {
        match self {
            PpSource::Ins => "INS",
            PpSource::Mn => "MN",
            PpSource::Tcn => "TCN",
            PpSource::Ad => "A/D",
        }
    }
}

/// The alignment as the flight model runs it (`start.rs`: `ins_knob`, `ins_status`, `ins_mode`) and the jet off the
/// ground.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Align {
    /// 0 OFF, 1 STORE, 2 GC, 3 NAV, 4 IFA, 5 ATT (the sim's knob).
    pub knob: u8,
    pub ran_s: f64,
    pub need_s: f64,
    pub aligned: bool,
    pub held: bool,
    pub gc: bool,
    /// Navigating from an unfinished alignment (taken off held: `start.rs` `ins_mode`).
    pub degraded: bool,
    pub airborne: bool,
}

impl Align {
    /// The INS runs (any knob position but OFF and ATT).
    fn on(&self) -> bool {
        !matches!(self.knob, 0 | 5)
    }

    /// It navigates: aligned at NAV or IFA, or aligned in the air.
    pub fn navigating(&self) -> bool {
        self.aligned && (matches!(self.knob, 3 | 4) || self.airborne)
    }

    /// The quality number (TO p. 1-126): 15.9 through NO TAXI, then down to 1.0 at the alignment's end (linear,
    /// inferred; the sim's alignment lengths, docs/f15i.md §4.5).
    pub fn quality(&self) -> f64 {
        // Aligned in full (an air or hot start, the alignment done): 1.0; degraded, the number it stopped at.
        if self.aligned && !self.degraded {
            return Q_DONE;
        }
        let nt = NO_TAXI_S.min(self.need_s);
        if self.ran_s <= nt || self.need_s <= nt {
            return if self.ran_s >= self.need_s && self.need_s > 0.0 { Q_DONE } else { Q_START };
        }
        Q_START - (Q_START - Q_DONE) * ((self.ran_s - nt) / (self.need_s - nt)).clamp(0.0, 1.0)
    }

    /// The mode's letters: IFA at IFA, GC for a gyrocompass alignment, else SH.
    fn letters(&self) -> &'static str {
        if self.knob == 4 {
            "IFA"
        } else if self.gc {
            "GC"
        } else {
            "SH"
        }
    }
}

/// The jet's true state for a step.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Truth {
    pub e: f64,
    pub n: f64,
    /// The true wind, metres a second toward east and north.
    pub wind: [f64; 2],
}

/// An update's frozen difference (TO p. 2-25): the source's position less the reference's, metres east / north and
/// feet of altitude; None parts are invalid (INV).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Fix {
    pub d: Option<[f64; 2]>,
    pub alt_ft: Option<f64>,
}

/// The INS and the PP keeping.
#[derive(Clone, Debug, PartialEq)]
pub struct InsNav {
    /// The INS's drift rate with a full alignment, NM an hour (the aircraft definition's `ins.drift_nm_h`; 0 none).
    pub drift_nm_h: f64,
    /// The INS's position less the true one (m east, north) and its system altitude's error (ft).
    pub err: [f64; 2],
    pub alt_err_ft: f64,
    /// Its error's growth while it navigates (m/s east, north), drawn when it starts to.
    rate: [f64; 2],
    /// The quality the INS started to navigate at (None: not navigating); above 1.0 NAV DEGD.
    pub q_nav: Option<f64>,
    pub source: PpSource,
    /// The MN's own error (updates put into it, faded by its GPS) and the air data's dead-reckoning error.
    mn_err: [f64; 2],
    ad_err: [f64; 2],
    /// The wind entered on DATA 1 for A/D (from °, kt).
    pub ad_wind: (f64, f64),
    /// The TACAN-derived position's error this frame (the stored station less the true one), None without one.
    pub tcn_err: Option<[f64; 2]>,
    /// The base point (TO p. 1-108: "should agree with the PP coordinates during INS alignment"): the jet's place at
    /// the first step, then the PP entered.
    pub base: Option<[f64; 2]>,
    /// PP REQ at this alignment's start; the alignment running at the last step.
    pub pp_req: bool,
    aligning: bool,
    seed: u64,
}

impl Default for InsNav {
    fn default() -> Self {
        InsNav {
            drift_nm_h: 0.0,
            err: [0.0; 2],
            alt_err_ft: 0.0,
            rate: [0.0; 2],
            q_nav: None,
            source: PpSource::Mn,
            mn_err: [0.0; 2],
            ad_err: [0.0; 2],
            ad_wind: (0.0, 0.0),
            tcn_err: None,
            base: None,
            pp_req: false,
            aligning: false,
            seed: 0x9E37_79B9_7F4A_7C15,
        }
    }
}

impl InsNav {
    pub fn new(drift_nm_h: f64) -> InsNav {
        InsNav { drift_nm_h: drift_nm_h.max(0.0), ..InsNav::default() }
    }

    /// The model runs (the aircraft definition gives a drift rate).
    pub fn fitted(&self) -> bool {
        self.drift_nm_h > 0.0
    }

    /// A direction for the next drift, deterministic (an xorshift over the alignments so far).
    fn next_angle(&mut self) -> f64 {
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 7;
        self.seed ^= self.seed << 17;
        ((self.seed % 3600) as f64 / 10.0).to_radians()
    }

    /// One frame of `dt` s; true when a ground alignment started in it (the UFC then calls up the PP submenu).
    pub fn step(&mut self, dt: f64, a: &Align, t: &Truth) -> bool {
        if !self.fitted() || dt.is_nan() || dt <= 0.0 {
            return false;
        }
        self.base.get_or_insert([t.e, t.n]);
        // The alignment starts: PP REQ if the stored position (where the INS last was) is over 2 NM from the base.
        let aligning = a.on() && !a.aligned;
        let started = aligning && !self.aligning;
        if started {
            let b = self.base.unwrap_or([t.e, t.n]);
            self.pp_req = (t.e + self.err[0] - b[0]).hypot(t.n + self.err[1] - b[1]) > PP_REQ_M;
        }
        self.aligning = aligning;
        if a.navigating() {
            if self.q_nav.is_none() {
                let q = a.quality();
                let v = self.drift_nm_h * q * KT;
                let th = self.next_angle();
                self.rate = [v * th.sin(), v * th.cos()];
                self.q_nav = Some(q);
                self.pp_req = false;
            }
            self.err[0] += self.rate[0] * dt;
            self.err[1] += self.rate[1] * dt;
        } else {
            self.q_nav = None;
        }
        let k = (-dt / MN_TAU_S).exp();
        self.mn_err = self.mn_err.map(|v| v * k);
        // Air data, in the air: the true airspeed's track with the entered wind against the true wind.
        if !a.airborne {
            return started && matches!(a.knob, 1 | 2);
        }
        let (from, kt) = self.ad_wind;
        let to = (from + 180.0).to_radians();
        let set = [kt * KT * to.sin(), kt * KT * to.cos()];
        self.ad_err[0] += (set[0] - t.wind[0]) * dt;
        self.ad_err[1] += (set[1] - t.wind[1]) * dt;
        started && matches!(a.knob, 1 | 2)
    }

    /// The precision velocity update (TO p. 1-124; A4's A/G PVU): the INS's velocity error taken out, its position
    /// error kept.
    pub fn pvu(&mut self) {
        self.rate = [0.0; 2];
    }

    /// Its velocity error now (m/s east, north): the drift rate while it navigates.
    pub fn vel_err(&self) -> [f64; 2] {
        if self.q_nav.is_some() { self.rate } else { [0.0; 2] }
    }

    /// The INS position's error (the INS's own, whatever the source).
    pub fn ins_err(&self) -> [f64; 2] {
        if self.fitted() { self.err } else { [0.0; 2] }
    }

    /// Where the steering and the displays think the jet is, less where it is (m east, north): the source's error.
    /// The MN needs the INS navigating and TCN a station (else the INS's); zero for a jet without the model.
    pub fn offset(&self, navigating: bool) -> [f64; 2] {
        if !self.fitted() {
            return [0.0; 2];
        }
        match self.source {
            PpSource::Ins => self.err,
            PpSource::Mn if navigating => self.mn_err,
            PpSource::Mn => self.err,
            PpSource::Tcn => self.tcn_err.unwrap_or(self.err),
            PpSource::Ad => self.ad_err,
        }
    }

    /// The PP keeping source changed: A/D starts its dead reckoning from the position shown then.
    pub fn set_source(&mut self, s: PpSource, navigating: bool) {
        if s == PpSource::Ad && self.source != PpSource::Ad {
            self.ad_err = self.offset(navigating);
        }
        self.source = s;
    }

    /// A present position entered (true metres where the INS is told it is, `truth` the true one): the INS takes it,
    /// and it becomes the base point (TO p. 2-24). PP REQ goes.
    pub fn enter_pp(&mut self, at: [f64; 2], truth: [f64; 2]) {
        self.err = [at[0] - truth[0], at[1] - truth[1]];
        self.base = Some(at);
        self.pp_req = false;
    }

    /// An update's difference (TO p. 2-25): the source's (INS, MN or ALT, `src`) position less the reference point
    /// `refp` the jet is taken to be over (true metres), and the system altitude less `ref_alt_ft`. With MN PP keeping
    /// the INS's horizontal difference is invalid (INV); without a reference, INV.
    pub fn fix(
        &self,
        src: PpSource,
        refp: Option<[f64; 2]>,
        truth: [f64; 2],
        ref_alt_ft: Option<f64>,
        alt_ft: f64,
    ) -> Fix {
        let e = match src {
            PpSource::Ins if self.source == PpSource::Mn => None,
            PpSource::Mn => Some(self.mn_err),
            _ => Some(self.ins_err()),
        };
        let d = match (e, refp) {
            (Some(e), Some(r)) => Some([truth[0] + e[0] - r[0], truth[1] + e[1] - r[1]]),
            _ => None,
        };
        Fix { d, alt_ft: ref_alt_ft.map(|r| alt_ft + self.alt_err_ft - r) }
    }

    /// ENTER: the update accepted into `src` (INS, MN, or the altitude only for ALT); the system altitude with it.
    pub fn accept(&mut self, src: PpSource, alt_only: bool, f: &Fix) {
        if let (Some(d), false) = (f.d, alt_only) {
            let e = if src == PpSource::Mn { &mut self.mn_err } else { &mut self.err };
            e[0] -= d[0];
            e[1] -= d[1];
        }
        if let Some(a) = f.alt_ft {
            self.alt_err_ft -= a;
        }
    }

    /// The HUD titling of the alignment (TO pp. 1-126, 1-127; HUD window 16 and the PVU display): by priority OK, PP
    /// REQ, NO TAXI, HOLD, the quality; NAV DEGD while navigating from a degraded alignment; "" otherwise.
    pub fn title(&self, a: &Align) -> String {
        if !self.fitted() || !a.on() {
            return String::new();
        }
        let l = a.letters();
        if a.navigating() || (a.aligned && a.airborne) {
            return if self.q_nav.is_some_and(|q| q > Q_DONE + 0.05) { "NAV DEGD".into() } else { String::new() };
        }
        if a.aligned {
            return format!("{l} OK");
        }
        if a.ran_s < TITLE_S && !a.held {
            return String::new();
        }
        if self.pp_req {
            format!("{l} PP REQ")
        } else if a.ran_s < NO_TAXI_S.min(a.need_s) && !a.held {
            format!("{l} NO TAXI")
        } else if a.held {
            format!("{l} HOLD")
        } else {
            format!("{l} {:.1}", a.quality())
        }
    }
}

/// A difference as the update submenus show it (TO p. 2-25): feet up to 3000, else NM to a tenth; `pos` / `neg` the
/// hemisphere letters ("N" / "S", "E" / "W").
pub fn fix_text(m: f64, pos: char, neg: char) -> String {
    let h = if m < 0.0 { neg } else { pos };
    let ft = m.abs() / FT;
    if ft <= FEET_MAX { format!("{h} {} FT", ft.round() as i64) } else { format!("{h} {:.1} NM", m.abs() / NM) }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn gc(ran: f64) -> Align {
        Align { knob: 2, ran_s: ran, need_s: 480.0, gc: true, ..Align::default() }
    }

    #[test]
    fn titles_by_the_to_s_priority() {
        let i = InsNav::new(0.8);
        assert_eq!(i.title(&gc(3.0)), "");
        assert_eq!(i.title(&gc(30.0)), "GC NO TAXI");
        assert_eq!(i.title(&gc(60.0)), "GC 15.9");
        assert_eq!(i.title(&gc(165.0)), "GC 12.2");
        assert_eq!(i.title(&Align { held: true, ..gc(200.0) }), "GC HOLD");
        assert_eq!(i.title(&Align { aligned: true, ran_s: 480.0, ..gc(0.0) }), "GC OK");
        let sh = Align { knob: 1, ran_s: 30.0, need_s: 90.0, ..Align::default() };
        assert_eq!(i.title(&sh), "SH NO TAXI");
        let req = InsNav { pp_req: true, ..i.clone() };
        assert_eq!(req.title(&gc(30.0)), "GC PP REQ", "PP REQ over NO TAXI");
        assert_eq!(InsNav::default().title(&gc(30.0)), "", "no model, no titling");
    }

    #[test]
    fn drift_grows_only_while_navigating_and_degraded_nav_drifts_faster() {
        let t = Truth::default();
        let mut i = InsNav::new(0.8);
        i.step(1.0, &gc(100.0), &t);
        assert_eq!(i.err, [0.0; 2], "aligning: no drift");
        let nav = Align { knob: 3, ran_s: 480.0, need_s: 480.0, aligned: true, gc: true, ..Align::default() };
        for _ in 0..3600 {
            i.step(1.0, &nav, &t);
        }
        let d = i.err[0].hypot(i.err[1]) / NM;
        assert!((d - 0.8).abs() < 0.01, "0.8 NM in an hour: {d}");
        assert_eq!(i.title(&nav), "", "a full alignment: no NAV DEGD");
        assert_eq!(i.offset(true), [0.0; 2], "MN (GPS-aided): exact");
        i.set_source(PpSource::Ins, true);
        assert_eq!(i.offset(true), i.err);
        // An air start (aligned, nothing run): a full alignment's drift.
        let air = Align { knob: 3, aligned: true, airborne: true, ..Align::default() };
        assert_eq!(air.quality(), Q_DONE);
        // Taken off while held at quality 15.9: NAV DEGD, 15.9 times the drift.
        let mut j = InsNav::new(0.8);
        let degd = Align { ran_s: 60.0, airborne: true, degraded: true, ..nav };
        for _ in 0..360 {
            j.step(1.0, &degd, &t);
        }
        assert_eq!(j.title(&degd), "NAV DEGD");
        let d = j.err[0].hypot(j.err[1]) / NM;
        assert!((d - 0.8 * 15.9 / 10.0).abs() < 0.01, "{d}");
        // The Sufa: no drift data, no model.
        let mut s = InsNav::new(0.0);
        s.set_source(PpSource::Ins, true);
        for _ in 0..3600 {
            s.step(1.0, &nav, &t);
        }
        assert_eq!(s.offset(true), [0.0; 2]);
    }

    #[test]
    fn a_velocity_update_stops_the_drift_and_keeps_the_position_error() {
        let t = Truth::default();
        let nav = Align { knob: 3, aligned: true, airborne: true, ..Align::default() };
        let mut i = InsNav::new(0.8);
        for _ in 0..600 {
            i.step(1.0, &nav, &t);
        }
        let e = i.err;
        assert!(e != [0.0; 2] && i.vel_err() != [0.0; 2]);
        i.pvu();
        i.step(1.0, &nav, &t);
        assert_eq!((i.err, i.vel_err()), (e, [0.0; 2]));
    }

    #[test]
    fn pp_entry_updates_and_air_data() {
        let mut i = InsNav::new(0.8);
        i.set_source(PpSource::Ins, false);
        i.enter_pp([100.0, -50.0], [0.0, 0.0]);
        assert_eq!(i.offset(false), [100.0, -50.0]);
        // An overfly freeze over the point at (0, 0): the INS's 100 m east / 50 m south found and taken out.
        let f = i.fix(PpSource::Ins, Some([0.0, 0.0]), [0.0, 0.0], Some(1000.0), 1020.0);
        assert_eq!(f.d, Some([100.0, -50.0]));
        assert_eq!(f.alt_ft, Some(20.0));
        assert_eq!((fix_text(100.0, 'E', 'W'), fix_text(-50.0, 'N', 'S')), ("E 328 FT".into(), "S 164 FT".into()));
        assert_eq!(fix_text(2000.0, 'N', 'S'), "N 1.1 NM");
        i.accept(PpSource::Ins, false, &f);
        assert_eq!((i.offset(false), i.alt_err_ft), ([0.0, 0.0], -20.0));
        // With MN PP keeping the INS's difference is INV.
        i.set_source(PpSource::Mn, true);
        assert_eq!(i.fix(PpSource::Ins, Some([0.0; 2]), [0.0; 2], None, 0.0).d, None);
        // A/D with no wind entered in a 20 kt wind from the west: the jet drifts 2 NM east of where A/D puts it in 6 min.
        i.set_source(PpSource::Ad, true);
        let t = Truth { wind: [20.0 * KT, 0.0], ..Truth::default() };
        for _ in 0..360 {
            i.step(1.0, &Align { airborne: true, ..Align::default() }, &t);
        }
        assert!((i.offset(true)[0] + 2.0 * NM).abs() < 1.0, "{:?}", i.offset(true));
        i.ad_wind = (270.0, 20.0);
        let before = i.offset(true);
        i.step(10.0, &Align { airborne: true, ..Align::default() }, &t);
        assert!((i.offset(true)[0] - before[0]).abs() < 1e-6, "the right wind entered: no more error");
    }

    #[test]
    fn pp_req_when_the_ins_was_moved_off() {
        let mut i = InsNav::new(0.8);
        let t = Truth::default();
        i.step(1.0, &Align::default(), &t);
        i.err = [5.0 * NM, 0.0];
        i.step(1.0, &gc(10.0), &t);
        assert!(i.pp_req && i.title(&gc(10.0)) == "GC PP REQ");
        i.enter_pp([0.0, 0.0], [0.0, 0.0]);
        assert_eq!(i.title(&gc(10.0)), "GC NO TAXI");
    }
}
