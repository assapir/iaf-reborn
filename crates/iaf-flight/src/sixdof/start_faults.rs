//! The F-15s' start faults, as section III of TO 1F-15E-1 (pp. 3-2A to 3-4) and TO 1F-15A-1 (pp. 3-2 to 3-4) give them:
//! the JFS that does not start, its READY light out, the JFS that does not engage, no light-off, a hung start and a hot
//! start (modern-iaf/docs/flight-model.md §9.29). A fault waits for the next start on the ground, shows on the engine
//! that start turns, and ends with the TO's steps. The figures are the jet's definition's (`emergencies.start`).

use super::start::Phase;
use serde::{Deserialize, Serialize};

/// `emergencies.start`: times s, RPM %, temperatures °C.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Spec {
    /// A JFS that did not start tries again this long after its switch went OFF.
    pub jfs_wait_s: f64,
    /// The engine turns this long with the throttle at OFF before another light-off.
    pub windmill_s: f64,
    /// A hung start stops here.
    pub hung_rpm: f64,
    /// A hot start's temperature runs toward `hot_c`, by e every `rise_s`; `engine_s` over the start's limit `limit_c`
    /// destroys the engine. With the throttle at OFF it falls by e every `cool_s`; the retry counts from `cool_c`.
    pub hot_c: f64,
    pub rise_s: f64,
    pub limit_c: f64,
    pub engine_s: f64,
    pub cool_s: f64,
    pub cool_c: f64,
    /// The ground crew's hand pump fills one empty JFS accumulator in this time.
    pub pump_s: f64,
}

/// The faults by [`super::failures::Failure::Start`]'s number.
const NO_START: usize = 0;
const READY: usize = 1;
const NO_ENGAGE: usize = 2;
const NO_LIGHT: usize = 3;
const HUNG: usize = 4;
const HOT: usize = 5;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
enum Stage {
    /// Not planned, or ended by its steps.
    #[default]
    None,
    /// Waits for the next start.
    Armed,
    /// Shows on this engine.
    Shows(usize),
}

/// What the JFS handle (the engine's finger lift) does.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pull {
    Turns,
    /// The JFS does not start.
    NoStart,
    /// The JFS runs and does not turn the engine.
    NoEngage,
}

/// An engine as the faults read it.
#[derive(Clone, Copy, Debug)]
pub struct Engine {
    pub phase: Phase,
    /// The throttle off OFF.
    pub fuel_on: bool,
    /// ENG MASTER ON.
    pub master: bool,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct StartFaults {
    stage: [Stage; 6],
    /// The pilot's steps for a showing fault are done; the next start tells.
    done: [bool; 6],
    /// The hot start destroyed its engine.
    dead: bool,
    /// Since the JFS switch went OFF after the JFS did not start.
    rest_s: Option<f64>,
    /// ENG MASTER went OFF with the JFS not engaging.
    cycled: bool,
    /// The throttle at OFF after no light-off.
    off_s: f64,
    /// The hot start's temperature, the time over the limit and the time cooled.
    c: f64,
    over_s: f64,
    cooled_s: f64,
}

impl StartFaults {
    pub fn arm(&mut self, n: u8) {
        let n = usize::from(n).min(HOT);
        (self.stage[n], self.done[n]) = (Stage::Armed, false);
    }

    /// The start engine command's healthy start: no fault left, but an engine its hot start destroyed stays dead.
    pub fn clear(&mut self) {
        if !self.dead {
            *self = StartFaults::default();
        }
    }

    fn at(&self, n: usize) -> Option<usize> {
        match self.stage[n] {
            Stage::Shows(k) => Some(k),
            _ => None,
        }
    }

    /// The handle pulled for engine `k`, the JFS running already or not.
    pub fn pull(&mut self, p: &Spec, k: usize, running: bool, on_ground: bool) -> Pull {
        let armed = |s: Stage| s == Stage::Armed && on_ground;
        if !running && (armed(self.stage[NO_START]) || self.at(NO_START).is_some()) {
            if self.rest_s.is_none_or(|s| s < p.jfs_wait_s) {
                (self.stage[NO_START], self.rest_s) = (Stage::Shows(k), None);
                return Pull::NoStart;
            }
            self.stage[NO_START] = Stage::None;
        }
        if armed(self.stage[READY]) {
            self.stage[READY] = Stage::Shows(k);
        }
        if armed(self.stage[NO_ENGAGE]) {
            (self.stage[NO_ENGAGE], self.cycled) = (Stage::Shows(k), false);
        }
        if self.at(NO_ENGAGE) == Some(k) {
            if !self.cycled {
                return Pull::NoEngage;
            }
            self.stage[NO_ENGAGE] = Stage::None;
        }
        Pull::Turns
    }

    /// The JFS did not start, and its switch is still to be cycled.
    pub fn no_start(&self) -> bool {
        self.at(NO_START).is_some()
    }

    /// The JFS switch went OFF.
    pub fn jfs_off(&mut self) {
        if self.no_start() && self.rest_s.is_none() {
            self.rest_s = Some(0.0);
        }
    }

    /// A frame of `dt` s.
    pub fn step(&mut self, p: &Spec, e: [Engine; 2], jfs_run: bool, on_ground: bool, dt: f64) {
        self.rest_s = self.rest_s.map(|s| s + dt);
        if self.at(READY).is_some() && !jfs_run {
            self.stage[READY] = Stage::None;
        }
        if let Some(k) = self.at(NO_ENGAGE) {
            self.cycled |= !e[k].master;
        }
        if let Some(k) = e.iter().position(|e| e.phase == Phase::LightOff).filter(|_| on_ground) {
            for n in [NO_LIGHT, HUNG, HOT] {
                if self.stage[n] == Stage::Armed {
                    self.stage[n] = Stage::Shows(k);
                }
            }
        }
        if let Some(k) = self.at(NO_LIGHT) {
            if !e[k].fuel_on {
                self.off_s += dt;
            } else if self.off_s >= p.windmill_s {
                self.stage[NO_LIGHT] = Stage::None;
            } else {
                self.off_s = 0.0;
            }
            self.done[NO_LIGHT] = self.off_s >= p.windmill_s;
        }
        if self.at(HUNG).is_some_and(|k| !e[k].fuel_on && !e[k].master) {
            self.stage[HUNG] = Stage::None;
        }
        if let Some(k) = self.at(HOT) {
            let lit = matches!(e[k].phase, Phase::Accel | Phase::Running);
            let (to, tau) = if lit { (p.hot_c, p.rise_s) } else { (0.0, p.cool_s) };
            self.c = to + (self.c - to) * (-dt / tau).exp();
            if !e[k].fuel_on {
                self.cooled_s = if self.c < p.cool_c { self.cooled_s + dt } else { 0.0 };
            } else if self.cooled_s >= p.windmill_s {
                self.stage[HOT] = Stage::None;
            } else {
                self.cooled_s = 0.0;
            }
            self.over_s += if lit && self.c > p.limit_c { dt } else { 0.0 };
            self.dead |= self.over_s >= p.engine_s;
            self.done[HOT] = self.cooled_s >= p.windmill_s && !self.dead;
        }
    }

    /// Fault `n`'s steps are still to do.
    pub fn now(&self, n: u8) -> bool {
        let n = usize::from(n).min(HOT);
        self.stage[n] != Stage::None && !self.done[n]
    }

    /// The READY light stays out with the JFS running.
    pub fn ready_out(&self) -> bool {
        self.at(READY).is_some()
    }

    /// Engine `k` does not light; it hangs at this RPM.
    pub fn no_light(&self, k: usize) -> bool {
        self.at(NO_LIGHT) == Some(k)
    }
    pub fn hang_rpm(&self, p: &Spec, k: usize) -> Option<f64> {
        (self.at(HUNG) == Some(k)).then_some(p.hung_rpm)
    }

    /// Engine `k`'s temperature in its hot start, °C.
    pub fn ftit_c(&self, k: usize) -> Option<f64> {
        (self.at(HOT) == Some(k) && self.c > 1.0).then_some(self.c)
    }

    /// Engine `k` destroyed by its hot start.
    pub fn dead(&self, k: usize) -> bool {
        self.dead && self.at(HOT) == Some(k)
    }

    /// Engine `k` has a start fault that ends with its throttle at OFF: the JFS goes on turning it.
    pub fn motors(&self, k: usize) -> bool {
        [NO_LIGHT, HUNG, HOT].iter().any(|n| self.at(*n) == Some(k))
    }
}
