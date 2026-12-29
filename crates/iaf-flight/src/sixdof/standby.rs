//! The F-15s' standby attitude indicator, a gyro of its own (TO 1F-15E-1 p. 1-98, TO 1F-15A-1 the same): its knob
//! pulled cages it to 0° of pitch and roll whatever the jet's attitude, so let go in a bank it shows that bank as level;
//! past its pitch stops it tumbles half a turn in roll. The OFF flag shows while it is caged or without power.

/// The pitch stops: climb and dive, deg.
const STOPS: [f64; 2] = [90.0, -78.0];
/// Its erection takes an error out at this rate, deg/s (inferred: the TO's 4° of precession after uncaging, in a minute).
const ERECT: f64 = 4.0 / 60.0;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Standby {
    /// The knob pulled.
    pub caged: bool,
    /// No power.
    dead: bool,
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
        self.dead = !power;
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
        (wrap(self.at[0] + self.err[0]), pitch, self.caged || self.dead)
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
}
