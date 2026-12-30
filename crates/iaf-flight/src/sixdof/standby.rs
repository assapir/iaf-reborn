//! The F-15s' standby attitude indicator, a gyro of its own (TO 1F-15E-1 p. 1-98, TO 1F-15A-1 the same): its knob
//! pulled cages it to 0° of pitch and roll whatever the jet's attitude, so let go in a bank it shows that bank as level;
//! past its pitch stops it tumbles half a turn in roll. The OFF flag shows while it is caged or without power; without
//! power it goes on reading for 9 minutes (TO 1F-15A-1 p. 3-24), then its gyro has run down and it stands still
//! (inferred).

/// The pitch stops: climb and dive, deg.
const STOPS: [f64; 2] = [90.0, -78.0];
/// Its erection takes an error out at this rate, deg/s (inferred: the TO's 4° of precession after uncaging, in a minute).
const ERECT: f64 = 4.0 / 60.0;
/// It reads this long without power, s.
const RUN_DOWN_S: f64 = 540.0;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Standby {
    /// The knob pulled.
    pub caged: bool,
    /// How long without power, s; 0 with it.
    dead_s: f64,
    /// What it shows less the jet's roll and pitch, deg.
    err: [f64; 2],
    /// The jet's now.
    at: [f64; 2],
    /// Against a pitch stop.
    stopped: bool,
}

fn wrap(a: f64) -> f64 {
    (a + 180.0).rem_euclid(360.0) - 180.0
}

impl Standby {
    /// A frame of `dt` s at the jet's `roll` and `pitch`, deg.
    pub fn step(&mut self, dt: f64, roll: f64, pitch: f64, power: bool) {
        self.dead_s = if power { 0.0 } else { self.dead_s + dt };
        if self.dead_s > RUN_DOWN_S && !self.caged {
            // Run down: what it shows stands still while the jet moves.
            self.err = [wrap(self.err[0] + self.at[0] - roll), self.err[1] + self.at[1] - pitch];
            self.at = [roll, pitch];
            return;
        }
        self.at = [roll, pitch];
        if self.caged {
            (self.err, self.stopped) = ([wrap(-roll), -pitch], false);
            return;
        }
        for e in &mut self.err {
            *e -= e.clamp(-ERECT * dt, ERECT * dt);
        }
        let shown = pitch + self.err[1];
        let stop = !(STOPS[1]..STOPS[0] - 1.0).contains(&shown);
        if stop && !self.stopped {
            self.err[0] = wrap(self.err[0] + 180.0);
        }
        self.stopped = stop;
    }

    /// What it shows: roll, pitch, deg, and its OFF flag.
    pub fn shown(&self) -> (f64, f64, bool) {
        let pitch = (self.at[1] + self.err[1]).clamp(STOPS[1], STOPS[0]);
        (wrap(self.at[0] + self.err[0]), pitch, self.caged || self.dead_s > 0.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn it_cages_level_drifts_and_tumbles() {
        let mut s = Standby::default();
        s.step(0.1, 30.0, 5.0, true);
        assert_eq!(s.shown(), (30.0, 5.0, false));
        s.caged = true;
        s.step(0.1, 30.0, 5.0, true);
        assert_eq!(s.shown(), (0.0, 0.0, true), "caged: level in a bank, the OFF flag");
        s.caged = false;
        s.step(0.1, 0.0, 0.0, true);
        let (r, p, flag) = s.shown();
        assert!((r + 30.0).abs() < 0.1 && (p + 5.0).abs() < 0.1 && !flag, "uncaged in that bank: wrong by it, {r} {p}");
        (0..60).for_each(|_| s.step(1.0, 0.0, 0.0, true));
        assert!((s.shown().1 + 1.0).abs() < 0.1, "4 degrees in a minute");
        s.caged = true;
        s.step(0.1, 0.0, 0.0, true);
        s.caged = false;
        s.step(0.1, 0.0, -80.0, true);
        s.step(0.1, 0.0, -79.0, true);
        s.step(0.1, 0.0, -10.0, true);
        assert!((s.shown().0.abs() - 180.0).abs() < 0.1, "past the dive stop: half a turn off");
        s.step(0.1, 0.0, 0.0, false);
        assert!(s.shown().2);
    }

    #[test]
    fn without_power_it_reads_nine_minutes_then_stands_still() {
        let mut s = Standby::default();
        (0..539).for_each(|_| s.step(1.0, 0.0, 0.0, false));
        s.step(1.0, 20.0, 5.0, false);
        assert_eq!(s.shown(), (20.0, 5.0, true), "still reading, its OFF flag in view");
        s.step(1.0, 50.0, -30.0, false);
        s.step(1.0, -60.0, 10.0, false);
        assert_eq!(s.shown(), (20.0, 5.0, true), "run down: it stands still");
        s.step(0.1, -60.0, 10.0, true);
        let (r, p, flag) = s.shown();
        assert!((r - 20.0).abs() < 0.1 && (p - 5.0).abs() < 0.1 && !flag, "power again: it erects slowly, {r} {p}");
        (0..1300).for_each(|_| s.step(1.0, -60.0, 10.0, true));
        assert_eq!(s.shown(), (-60.0, 10.0, false));
    }
}
