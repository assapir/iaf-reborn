//! The F-15I's A/G radar PVU (precision velocity update; TO 1F-15E-1 fig. 1-45, pp. 2-25, 2-26, p. 1-125): the radar
//! measures the jet's ground velocity from the ground return and shows it beside the INS's (or the mission navigator's)
//! GS, N/S and E/W; once the errors have appeared and settled, the TDC's full action (pilot) or the trigger's second
//! detent (WSO) sends the update. The MN's update is zeroed after 5 minutes (p. 2-25 NOTE).
//!
//! INS update: the full action initiates it, the errors appear and settle, the full action again sends it (p. 2-26);
//! the MN's errors start with its selection. MN is the source on taking the page (fig. 1-45 boxes it).
//!
//! The INS's velocity error is the drift model's own (`ins::InsNav::vel_err`, fed in [`Pvu::ins`]); an accepted
//! update takes it out of the model (`ins::InsNav::pvu`, wired in player_weapons.gd). Ours (inferred, the TO gives no
//! numbers): the MN's error, which only this page shows, grows by [`DRIFT`] a second along a fixed bearing; the
//! radar's measure is the true velocity within [`NOISE`]; the errors settle [`SETTLE`] seconds after they are asked.

use crate::vec3::Vec3;

/// Seconds from the selection to errors that can be accepted ("wait for errors to appear and stabilize").
pub const SETTLE: f64 = 8.0;
/// How long the MN's update lasts (TO 1F-15E-1 p. 2-25).
pub const MN_HOLD: f64 = 300.0;
/// The MN's error growth (m/s per second).
const DRIFT: f64 = 1.0e-4;
/// The radar's own velocity error (m/s, one sigma-ish peak).
const NOISE: f64 = 0.05;
/// The fixed bearing (east, north unit vector) of the MN's drift.
const MN_DIR: [f64; 2] = [-0.8, 0.6];
const KT: f64 = 1.943_844_5;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Source {
    Ins,
    #[default]
    Mn,
}

/// One column: ground speed, north and east velocity (kt, N/S + north, E/W + east).
pub type Column = [f64; 3];

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Pvu {
    /// The PVU function is selected on the A/G radar display.
    pub on: bool,
    pub source: Source,
    /// The errors are asked for (MN at once, INS after its initiating full action).
    pub started: bool,
    since: f64,
    last: f64,
    /// The INS's velocity error (m/s east, north), the drift model's, fed by the caller.
    pub ins: [f64; 2],
    mn: [f64; 2],
    /// The MN's drift cancelled at its update, and when.
    mn_fix: Option<(f64, [f64; 2])>,
    /// Updates accepted into the INS.
    pub updates: u32,
}

fn add(a: [f64; 2], d: [f64; 2], k: f64) -> [f64; 2] {
    [a[0] + d[0] * k, a[1] + d[1] * k]
}

fn column(v: [f64; 2]) -> Column {
    [v[0].hypot(v[1]) * KT, v[1] * KT, v[0] * KT]
}

impl Pvu {
    pub fn new() -> Self {
        Pvu::default()
    }

    /// The drift to `now`.
    pub fn step(&mut self, now: f64) {
        let dt = (now - self.last).clamp(0.0, 1.0);
        self.last = now;
        self.mn = add(self.mn, MN_DIR, DRIFT * dt);
    }

    /// The PVU function selected (or left) at `now`; the errors start to settle.
    pub fn select(&mut self, on: bool, now: f64) {
        if on && !self.on {
            self.since = now;
            (self.source, self.started) = (Source::Mn, true);
        }
        self.on = on;
    }

    /// PB8 MN / PB9 INS: the source compared with the radar; the errors settle again.
    pub fn set_source(&mut self, s: Source, now: f64) {
        if self.on && s != self.source {
            self.since = now;
            self.started = s == Source::Mn;
        }
        self.source = s;
    }

    pub fn settled(&self, now: f64) -> bool {
        self.on && self.started && now - self.since >= SETTLE
    }

    fn mn_err(&self, now: f64) -> [f64; 2] {
        match self.mn_fix {
            Some((t, off)) if now - t < MN_HOLD => add(self.mn, off, -1.0),
            _ => self.mn,
        }
    }

    /// The source's velocity error now (m/s east, north).
    pub fn source_err(&self, now: f64) -> [f64; 2] {
        if self.source == Source::Ins { self.ins } else { self.mn_err(now) }
    }

    /// The two columns for the true ground velocity `vel` (world: x east, y north): the source's, the radar's.
    pub fn columns(&self, vel: Vec3, now: f64) -> (Column, Column) {
        let e = self.source_err(now);
        let n = NOISE * (now * 0.7).sin();
        let t = [vel.x, vel.y];
        (column([t[0] + e[0], t[1] + e[1]]), column([t[0] + n * 0.6, t[1] + n * 0.8]))
    }

    /// The TDC's full action (the trigger's second detent): initiates the INS's update; once the errors have settled
    /// accepts it, the drift model then taking the error out, or zeroes the MN's for 5 minutes.
    pub fn full_action(&mut self, now: f64) -> bool {
        if self.on && !self.started {
            (self.started, self.since) = (true, now);
            return true;
        }
        if !self.settled(now) {
            return false;
        }
        match self.source {
            Source::Ins => {
                self.ins = [0.0; 2];
                self.updates += 1;
            }
            Source::Mn => self.mn_fix = Some((now, self.mn)),
        }
        self.since = now; // the next errors appear and settle
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_mn_zeroes_for_five_minutes_and_the_ins_takes_two_full_actions() {
        let v = Vec3::new(150.0, 100.0, 0.0);
        let off = |p: &Pvu, now: f64| {
            let (src, radar) = p.columns(v, now);
            (src[1] - radar[1]).hypot(src[2] - radar[2])
        };
        let mut p = Pvu::new();
        p.select(true, 0.0);
        assert_eq!(p.source, Source::Mn);
        assert!(!p.full_action(1.0), "the errors have not settled");
        for t in 1..=60 {
            p.step(f64::from(t));
        }
        assert!(p.full_action(60.0));
        assert!(p.source_err(61.0).iter().all(|e| e.abs() < 1e-9), "the MN's error zeroed");
        assert!(p.source_err(60.0 + MN_HOLD + 1.0).iter().any(|e| e.abs() > 1e-6), "and back after 5 minutes");
        assert_eq!(p.updates, 0, "an MN update is not an INS update");
        // The INS: the full action initiates, the errors settle, the full action sends it.
        p.ins = [0.3, -0.3];
        p.set_source(Source::Ins, 100.0);
        assert!(!p.settled(200.0), "not initiated");
        assert!(p.full_action(200.0));
        assert_eq!(p.updates, 0);
        assert!(!p.full_action(201.0), "the errors have not settled");
        assert!(off(&p, 208.0) > 0.5);
        assert!(p.full_action(208.0));
        assert_eq!(p.updates, 1);
        assert!(off(&p, 209.0) < 0.25);
        p.select(false, 210.0);
        p.select(true, 211.0);
        assert_eq!(p.source, Source::Mn, "the page is taken on the MN again");
    }
}
