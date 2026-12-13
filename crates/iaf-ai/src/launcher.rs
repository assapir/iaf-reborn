//! Modern IAF's ballistic-missile launchers on a launcher hunt (modern-iaf/docs/campaign-plan.md §9.4 item 4; docs/ai.md
//! §29): each TEL waits in its hide (a missile base's tunnel), drives out across country to its launch point, sets up,
//! fires one missile, stows and drives back into the hide; after [`HIDE_S`] it comes out again while it has rounds. An
//! operator "spots a launcher leaving a tunnel"[^mako-hunt] and the hunt strikes it in the open: in the hide it is out
//! of sight and out of reach. The drive is a one-vehicle convoy (`convoy`, the TEL's [`convoy::TEL`] figures); the
//! launch is the boost seen from close by (§16.4): the missile climbs from the launcher and pitches over toward Israel,
//! its flame and smoke drawn for [`BOOST_S`] (it is out of sight by then); the arc over Iraq and the re-entry are not
//! flown here (the day's salvo is the resolver's). The caller (`flight/range.gd`) makes each TEL a mission entity of
//! the campaign day. Figures are inferred unless they say otherwise.
//!
//! [^mako-hunt]: Mako, "ציד המשגרים באיראן, המשמעות בירי לישראל - והספק",
//!     https://www.mako.co.il/pzm-soldiers/Article-1cad7f91d07dc91026.htm (through a search engine's summary).

use crate::convoy::{self, Convoy, Route};
use iaf_flight::Vec3;

/// From the halt to the launch (s): the missile raised onto its stand, the erector lowered empty, the missile aimed
/// (inferred; the erector lowered before the launch as in the photographs, campaign-plan.md §16.10).
pub const SET_UP_S: f64 = 600.0;
/// From the launch to driving off (s): the stand folded up (inferred).
pub const STOW_S: f64 = 300.0;
/// The set-up's moves (s, inferred): the erector raises the missile and unfolds the stand under its tail in
/// `RAISE_S`; `HOLD_S` before the launch it has lowered back empty over `LOWER_S`. The stow folds the stand in `FOLD_S`.
pub const RAISE_S: f64 = 240.0;
pub const LOWER_S: f64 = 120.0;
pub const HOLD_S: f64 = 60.0;
pub const FOLD_S: f64 = 120.0;
/// The standing missile's middle from the TEL's place (m): behind it along its heading, and above its ground (the
/// model's stand, tools/enemy_models/targets.py `emad_tel`): its boost starts there.
pub const LAUNCH_BACK_M: f64 = 13.1;
pub const LAUNCH_UP_M: f64 = 9.97;
/// In the hide between two sorties (s): the reload (inferred).
pub const HIDE_S: f64 = 1800.0;
/// The launch point lies this far from the hide (m): close to the tunnel (inferred).
pub const PAD_M: f64 = 4000.0;
/// The boost drawn this long (s); its motor's acceleration (m/s²) and its climb, from straight up to `PITCH_DEG` at
/// the end (inferred: a liquid-fuel motor of the Shahab family; Wikipedia gives the Emad a burn of about 100 s).
pub const BOOST_S: f64 = 60.0;
const BOOST_ACCEL: f64 = 30.0;
const PITCH_DEG: f64 = 45.0;
const G: f64 = 9.81;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Stage {
    /// In the tunnel: hidden.
    Hidden,
    /// Driving to the launch point.
    Out,
    SetUp,
    Stow,
    /// Driving back to the hide.
    Back,
    /// Destroyed.
    Down,
}

impl Stage {
    pub fn name(self) -> &'static str {
        match self {
            Stage::Hidden => "hidden",
            Stage::Out => "out",
            Stage::SetUp => "set_up",
            Stage::Stow => "stow",
            Stage::Back => "back",
            Stage::Down => "down",
        }
    }
}

/// A missile's boost from the launcher, as seen.
#[derive(Clone, Copy, Debug)]
pub struct Boost {
    pub pos: Vec3,
    pub vel: Vec3,
    /// Since the launch (s).
    pub age: f64,
    /// Toward its aim (degrees from north).
    course: f64,
}

impl Boost {
    pub fn new(at: Vec3, course: f64) -> Boost {
        Boost { pos: at, vel: Vec3::ZERO, age: 0.0, course }
    }

    /// Advances `dt` s; false once its time is over.
    pub fn step(&mut self, dt: f64) -> bool {
        self.age += dt;
        let el = (90.0 - (90.0 - PITCH_DEG) * (self.age / BOOST_S).min(1.0)).to_radians();
        let c = self.course.to_radians();
        let dir = Vec3::new(c.sin() * el.cos(), c.cos() * el.cos(), el.sin());
        self.vel += (dir * BOOST_ACCEL - Vec3::UP * G) * dt;
        self.pos += self.vel * dt;
        self.age < BOOST_S
    }
}

#[derive(Clone, Debug)]
pub struct Tel {
    pub hide: [f64; 2],
    pub pad: [f64; 2],
    pub rounds: u32,
    pub stage: Stage,
    /// Where it stands (world, z its ground), its velocity, heading and pitch (degrees).
    pub pos: Vec3,
    pub vel: Vec3,
    pub heading: f64,
    pub pitch: f64,
    /// Its missile's course (degrees from north).
    pub toward: f64,
    pub boost: Option<Boost>,
    /// The erector's and the stand's angle (degrees up from their travel place; the missile rides on the stand), and
    /// whether the missile is on the launcher; a destroyed TEL keeps them.
    pub erector: f64,
    pub stand: f64,
    pub loaded: bool,
    /// The present stage ends at (s); Hidden: it comes out then.
    until: f64,
    drive: Option<Convoy>,
}

impl Tel {
    /// A TEL in its hide at `hide` (world x, y) that comes out at `out_s` to `pad`, with `rounds`, its missiles flying
    /// toward `toward` (degrees from north).
    pub fn new(hide: [f64; 2], pad: [f64; 2], out_s: f64, rounds: u32, toward: f64) -> Tel {
        Tel {
            hide,
            pad,
            rounds,
            stage: Stage::Hidden,
            pos: Vec3::new(hide[0], hide[1], 0.0),
            vel: Vec3::ZERO,
            heading: 0.0,
            pitch: 0.0,
            toward,
            boost: None,
            erector: 0.0,
            stand: 0.0,
            loaded: rounds > 0,
            until: out_s,
            drive: None,
        }
    }

    /// Out of the hide: seen, and a target.
    pub fn shown(&self) -> bool {
        !matches!(self.stage, Stage::Hidden)
    }

    /// The game destroyed it: it stays where it is.
    pub fn down(&mut self) {
        self.stage = Stage::Down;
        self.vel = Vec3::ZERO;
    }

    fn start_drive(&mut self, to: [f64; 2]) {
        self.drive = Convoy::new(&[&convoy::TEL], Route::plan([self.pos.x, self.pos.y], to, &[]));
    }

    /// Advances `dt` s at `now` on `terrain` (world point → its ground, None where not loaded); true on the step it
    /// fires (its boost then starts at its place).
    pub fn step(&mut self, now: f64, dt: f64, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        if let Some(b) = &mut self.boost
            && !b.step(dt)
        {
            self.boost = None;
        }
        let mut fired = false;
        match self.stage {
            Stage::Hidden if now >= self.until && self.rounds > 0 => {
                self.stage = Stage::Out;
                self.loaded = true; // reloaded in the tunnel
                self.start_drive(self.pad);
            }
            Stage::Out | Stage::Back => {
                let arrived = match &mut self.drive {
                    Some(c) => {
                        c.step(now, dt, terrain);
                        let v = c.vehicles[0];
                        (self.pos, self.vel, self.heading, self.pitch) = (v.pos, v.vel, v.heading, v.pitch);
                        c.phase == convoy::Phase::Arrived
                    }
                    None => true,
                };
                if arrived {
                    self.vel = Vec3::ZERO;
                    self.drive = None;
                    if self.stage == Stage::Out {
                        self.stage = Stage::SetUp;
                        self.until = now + SET_UP_S;
                    } else {
                        self.stage = Stage::Hidden;
                        self.until = now + HIDE_S;
                    }
                }
            }
            Stage::SetUp if now >= self.until => {
                self.rounds -= 1;
                self.loaded = false;
                let h = self.heading.to_radians();
                let at = self.pos + Vec3::new(-h.sin() * LAUNCH_BACK_M, -h.cos() * LAUNCH_BACK_M, LAUNCH_UP_M);
                self.boost = Some(Boost::new(at, self.toward));
                fired = true;
                self.stage = Stage::Stow;
                self.until = now + STOW_S;
            }
            Stage::Stow if now >= self.until => {
                self.stage = Stage::Back;
                self.start_drive(self.hide);
            }
            _ => {}
        }
        if !matches!(self.stage, Stage::Out | Stage::Back) {
            self.pos.z = terrain(self.pos).unwrap_or(self.pos.z);
        }
        if self.stage != Stage::Down {
            (self.erector, self.stand) = self.pose(now);
        }
        fired
    }

    /// The erector's and the stand's angle at `now` (degrees, [`RAISE_S`]).
    fn pose(&self, now: f64) -> (f64, f64) {
        let up = |t: f64, d: f64| 90.0 * (t / d).clamp(0.0, 1.0);
        match self.stage {
            Stage::SetUp => {
                let t = now - (self.until - SET_UP_S);
                let raised = up(t, RAISE_S);
                (raised - up(t - (SET_UP_S - HOLD_S - LOWER_S), LOWER_S), raised)
            }
            Stage::Stow => (0.0, 90.0 - up(now - (self.until - STOW_S), FOLD_S)),
            _ => (0.0, 0.0),
        }
    }
}

/// The launch point of a TEL hidden at `hide` (world x, y): [`PAD_M`] off toward `toward` (degrees from north).
pub fn pad(hide: [f64; 2], toward: f64) -> [f64; 2] {
    let c = toward.to_radians();
    [hide[0] + PAD_M * c.sin(), hide[1] + PAD_M * c.cos()]
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flat(_: Vec3) -> Option<f64> {
        Some(100.0)
    }

    #[test]
    fn a_tel_comes_out_fires_once_and_hides_again() {
        let hide = [0.0, 0.0];
        let mut t = Tel::new(hide, pad(hide, 270.0), 60.0, 1, 270.0);
        let (mut now, dt) = (0.0, 1.0);
        let mut fired_at = None;
        let mut seen = vec![];
        while now < 6000.0 {
            if t.step(now, dt, &flat) {
                assert!(fired_at.is_none(), "one round, one launch");
                fired_at = Some(now);
                assert_eq!(t.stage, Stage::Stow);
                assert!((t.pos.x + PAD_M).abs() < 2.0 && t.pos.y.abs() < 2.0, "it fires at its pad: {:?}", t.pos);
            }
            if seen.last() != Some(&t.stage) {
                seen.push(t.stage);
            }
            now += dt;
        }
        let at = fired_at.expect("it fired");
        // Out at 60 s, the 4 km at the TEL's march speed, the set-up.
        let drive = PAD_M / convoy::TEL.cross_kmh / convoy::MARCH * 3.6;
        assert!((at - (60.0 + drive + SET_UP_S)).abs() < 10.0, "fired at {at}");
        assert_eq!(seen, [Stage::Hidden, Stage::Out, Stage::SetUp, Stage::Stow, Stage::Back, Stage::Hidden]);
        assert!(!t.shown() && t.pos.x.abs() < 2.0, "back in its hide, out of sight");
        assert_eq!(t.pos.z, 100.0);
    }

    #[test]
    fn it_raises_the_missile_lowers_the_erector_before_the_launch_and_folds_the_stand() {
        let hide = [0.0, 0.0];
        let mut t = Tel::new(hide, pad(hide, 0.0), 0.0, 2, 0.0);
        let (mut now, dt) = (0.0, 1.0);
        let mut halt = None;
        while now < 3000.0 {
            let fired = t.step(now, dt, &flat);
            if halt.is_none() && t.stage == Stage::SetUp {
                halt = Some(now);
            }
            if matches!(t.stage, Stage::Out | Stage::Back) {
                assert_eq!((t.erector, t.stand), (0.0, 0.0), "folded on the road");
            }
            if let Some(h) = halt
                && t.stage == Stage::SetUp
            {
                assert!(t.loaded);
                if now - h >= RAISE_S && now - h < SET_UP_S - HOLD_S - LOWER_S {
                    assert_eq!((t.erector, t.stand), (90.0, 90.0), "raised at {}", now - h);
                }
                if now - h >= SET_UP_S - HOLD_S {
                    assert_eq!((t.erector, t.stand), (0.0, 90.0), "the missile alone on its stand");
                }
            }
            if fired {
                assert!(!t.loaded && t.stand == 90.0 && t.erector == 0.0);
                let b = t.boost.unwrap();
                assert!((b.pos.y - (t.pos.y - LAUNCH_BACK_M)).abs() < 1e-9 && b.pos.z == t.pos.z + LAUNCH_UP_M);
            }
            if t.stage == Stage::Back {
                break;
            }
            now += dt;
        }
        assert_eq!((t.stand, t.loaded), (0.0, false));
        // Destroyed half-raised: it keeps its pose.
        let mut t = Tel::new(hide, pad(hide, 0.0), 0.0, 1, 0.0);
        let mut now = 0.0;
        while t.stage != Stage::SetUp {
            t.step(now, 1.0, &flat);
            now += 1.0;
        }
        t.step(now + RAISE_S / 2.0, RAISE_S / 2.0, &flat);
        let at = (t.erector, t.stand);
        assert!(at.0 > 30.0 && at.0 < 60.0, "{at:?}");
        t.down();
        t.step(now + 1000.0, 1.0, &flat);
        assert_eq!((t.erector, t.stand, t.loaded), (at.0, at.1, true));
    }

    #[test]
    fn its_boost_climbs_toward_its_aim_and_ends() {
        let mut b = Boost::new(Vec3::ZERO, 270.0);
        let mut n = 0;
        while b.step(0.1) {
            n += 1;
        }
        assert_eq!(n, (BOOST_S / 0.1) as i32 - 1);
        assert!(b.pos.z > 20_000.0 && b.pos.x < -5_000.0 && b.pos.y.abs() < 1.0, "{:?}", b.pos);
    }

    #[test]
    fn a_destroyed_tel_stays_and_fires_no_more() {
        let hide = [0.0, 0.0];
        let mut t = Tel::new(hide, pad(hide, 0.0), 0.0, 2, 0.0);
        t.step(0.0, 1.0, &flat);
        t.step(1.0, 100.0, &flat);
        let at = t.pos;
        t.down();
        for k in 0..5000 {
            assert!(!t.step(2.0 + f64::from(k), 1.0, &flat));
        }
        assert_eq!((t.stage, t.pos.x, t.pos.y), (Stage::Down, at.x, at.y));
    }
}
