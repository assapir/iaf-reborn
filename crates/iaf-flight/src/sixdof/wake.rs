//! Wake turbulence: the two trailing vortices every aircraft leaves, and what they do to the player's jet that crosses
//! them (modern-iaf/docs/flight-model.md §9.30, its sources there). An aircraft's lift L at the speed V rolls its wake
//! up into two vortices π/4 of its span apart, of the circulation Γ = L / (ρ V b₀); they sink together, keep their
//! strength for a while and fade. The air they turn meets each part of the crossing wing differently: its mean is a
//! gust, its slope along the span rolls the jet.
//!
//! The frame is the flight's (NED, m, s). Only a jet given the others' trails feels them: the player's.

use super::body::Quat;
use crate::Vec3;
use std::collections::BTreeMap;
use std::f64::consts::{FRAC_PI_4, PI, TAU};

/// The vortices' distance, × the span (an elliptic lift's).
const SPACING: f64 = FRAC_PI_4;
/// A vortex's core, × the span (what numerical models use, 5 %; measured cores are nearer 1 %).
const CORE: f64 = 0.05;
/// In units of T0, the time the pair takes to sink by its own spacing: sinking, and at full strength, this long; then
/// fading by this time constant; forgotten after this (inferred, held to the FAA's descent of 500 to 900 ft behind a
/// large aircraft).
const SINKS_T0: f64 = 5.0;
const HOLDS_T0: f64 = 4.0;
const FADES_T0: f64 = 1.5;
const LASTS_T0: f64 = 9.0;
const LASTS_S: f64 = 300.0;
/// The wake rolls up from none this many spans behind the aircraft to its full strength by this many (inferred: close
/// formation and the boom fly inside the first).
const ROLLS_UP: [f64; 2] = [3.0, 12.0];
/// Past this many spans to the side the vortices' air is left out.
const REACH: f64 = 4.0;
/// The most a wake does to the jet: the gust, m/s, and the roll, rad/s (ours, for play: a bump the pilot holds with part
/// of the stick; the vortices of a hard turning fighter alone would break the airframe of a jet that crosses them).
const MOST: (f64, f64) = (5.0, 0.6);
/// The crossing wing's strips.
const STRIPS: i32 = 9;

/// An aircraft that leaves a wake, now.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Source {
    pub pos: Vec3,
    pub vel: Vec3,
    /// Its right wing's direction.
    pub right: Vec3,
    pub mass_kg: f64,
    /// Its load factor, g, and its span, m.
    pub g: f64,
    pub span: f64,
}

/// The trail where the aircraft was: the pair's circulation (m²/s), the time then and the way flown since the first
/// point.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Point {
    pos: Vec3,
    right: Vec3,
    up: Vec3,
    gamma: f64,
    t: f64,
    way: f64,
}

#[derive(Clone, Debug, Default, PartialEq)]
struct Trail {
    span: f64,
    points: Vec<Point>,
}

/// The wake's air at a jet: its mean over the wing (m/s, NED) and the roll rate that gives the same lift difference
/// along the wing, rad/s (as the body's own, positive right wing down).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Air {
    pub wind: Vec3,
    pub roll: f64,
}

/// The wakes round one jet.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Wakes {
    trails: BTreeMap<i64, Trail>,
}

impl Wakes {
    /// Aircraft `id` at `t` flies `s`; its trail grows by a point each span flown.
    pub fn feed(&mut self, id: i64, s: &Source, rho: f64, t: f64) {
        let v = s.vel.length();
        if s.span <= 0.0 || v < 30.0 {
            return;
        }
        let trail = self.trails.entry(id).or_default();
        trail.span = s.span;
        let b0 = SPACING * s.span;
        let gamma = s.mass_kg * super::G * s.g / (rho * v * b0);
        let up = s.right.cross(s.vel * (1.0 / v));
        let mut p = Point { pos: s.pos, right: s.right, up, gamma, t, way: 0.0 };
        // The last point follows the aircraft until it is a span from the one before.
        let n = trail.points.len();
        if n >= 2 && (trail.points[n - 1].pos - trail.points[n - 2].pos).length() < s.span {
            trail.points.pop();
        }
        if let Some(last) = trail.points.last() {
            let d = (s.pos - last.pos).length();
            // A jump (a jet re-placed) starts anew.
            if d > 10.0 * s.span.max(v * 0.25) {
                trail.points.clear();
            } else {
                p.way = last.way + d;
            }
        }
        trail.points.push(p);
        let old = trail.points.iter().take_while(|q| t - q.t > lasts(q.gamma, b0)).count();
        trail.points.drain(..old);
    }

    /// Everything faded by `t` forgotten (an aircraft gone is fed no more).
    pub fn prune(&mut self, t: f64) {
        self.trails.retain(|_, r| r.points.last().is_some_and(|p| t - p.t <= lasts(p.gamma, SPACING * r.span)));
    }

    /// The scene's origin moved by `d`, NED.
    pub fn rebase(&mut self, d: Vec3) {
        for p in self.trails.values_mut().flat_map(|r| r.points.iter_mut()) {
            p.pos = p.pos - d;
        }
    }

    /// The wakes' air a jet feels ([`Wakes::air`]), held under [`MOST`].
    pub fn at(&self, pos: Vec3, att: &Quat, span: f64, t: f64, ground_z: f64, wind: Vec3) -> Air {
        let a = self.air(pos, att, span, t, ground_z, wind);
        let held = |x: f64, most: f64| 1.0 / (x / most).hypot(1.0);
        Air { wind: a.wind * held(a.wind.length(), MOST.0), roll: a.roll * held(a.roll, MOST.1) }
    }

    /// The wakes' air at a jet at `pos` with its `att` and wing `span`, at `t`, over the ground at `ground_z`, the
    /// trails carried by the `wind`.
    fn air(&self, pos: Vec3, att: &Quat, span: f64, t: f64, ground_z: f64, wind: Vec3) -> Air {
        let (y, z) = (att.rotate(Vec3::new(0.0, 1.0, 0.0)), att.rotate(Vec3::new(0.0, 0.0, 1.0)));
        let mut air = Air::default();
        for trail in self.trails.values() {
            let Some(pair) = trail.nearest(pos, t, ground_z, wind) else { continue };
            // The lift's difference along the wing, ∫ w y dy over ∫ y² dy.
            let (mut wy, mut yy) = (0.0, 0.0);
            for n in 0..STRIPS {
                let s = span * ((n as f64 + 0.5) / STRIPS as f64 - 0.5);
                let v = pair.velocity(pos + y * s);
                air.wind += v * (1.0 / STRIPS as f64);
                wy -= v.dot(z) * s;
                yy += s * s;
            }
            air.roll += wy / yy;
        }
        air
    }
}

/// The time a pair `b0` apart takes to sink by `b0`, s.
fn t0(gamma: f64, b0: f64) -> f64 {
    TAU * b0 * b0 / gamma.abs().max(1.0)
}

/// How long a pair is kept, s: an unloaded wing's weak one no longer than an airliner's.
fn lasts(gamma: f64, b0: f64) -> f64 {
    (LASTS_T0 * t0(gamma, b0)).min(LASTS_S)
}

/// The vortex pair in the plane across the trail beside a jet.
struct Pair {
    centre: Vec3,
    right: Vec3,
    up: Vec3,
    gamma: f64,
    b0: f64,
    core: f64,
}

impl Pair {
    /// The air's velocity at `p`: each vortex's Burnham-Hallock profile, down between them, up outside.
    fn velocity(&self, p: Vec3) -> Vec3 {
        let d = p - self.centre;
        let (x, h) = (d.dot(self.right), d.dot(self.up));
        [(self.b0 / 2.0, 1.0), (-self.b0 / 2.0, -1.0)].into_iter().fold(Vec3::ZERO, |v, (at, turn)| {
            let x = x - at;
            let k = turn * self.gamma / (2.0 * PI) / (x * x + h * h + self.core * self.core);
            v + self.right * (-k * h) + self.up * (k * x)
        })
    }
}

impl Trail {
    /// The pair where the sunk trail passes nearest to `pos`; None out of its reach.
    fn nearest(&self, pos: Vec3, t: f64, ground_z: f64, wind: Vec3) -> Option<Pair> {
        let b0 = SPACING * self.span;
        // Where a point's pair is now: sunk against its lift, carried by the wind, and held half its spacing over the
        // ground.
        let now = |p: &Point| {
            let age = t - p.t;
            let mut at = p.pos - p.up * (b0 * (age / t0(p.gamma, b0)).min(SINKS_T0)) + wind * age;
            at.z = at.z.min(ground_z - b0 / 2.0);
            at
        };
        let end = self.points.last()?.way;
        let mut best: Option<(f64, Pair)> = None;
        // The points too far to matter however they sank and drifted are passed over first: a flight's trails hold
        // thousands.
        let (near, drift) = (REACH * self.span + (SINKS_T0 + 0.5) * b0 + 2.0 * self.span, wind.length());
        for w in self.points.windows(2) {
            let (d, r) = (pos - w[0].pos, near + (w[1].pos - w[0].pos).length() + drift * (t - w[0].t));
            if d.dot(d) > r * r {
                continue;
            }
            let (a, b) = (now(&w[0]), now(&w[1]));
            let ab = b - a;
            let len2 = ab.dot(ab);
            if len2 < 1e-6 {
                continue;
            }
            let k = (pos - a).dot(ab) / len2;
            if !(0.0..=1.0).contains(&k) {
                continue;
            }
            let centre = a + ab * k;
            let d = (pos - centre).length();
            if d > REACH * self.span || best.as_ref().is_some_and(|(least, _)| *least <= d) {
                continue;
            }
            let mix = |x: f64, y: f64| x + (y - x) * k;
            let gamma = mix(w[0].gamma, w[1].gamma);
            let behind = (end - mix(w[0].way, w[1].way)) / self.span;
            let grown = ((behind - ROLLS_UP[0]) / (ROLLS_UP[1] - ROLLS_UP[0])).clamp(0.0, 1.0);
            let age = (t - mix(w[0].t, w[1].t)) / t0(gamma, b0);
            let left = (-(age - HOLDS_T0).max(0.0) / FADES_T0).exp();
            let (right, up) = (w[0].right, w[0].up);
            best = Some((d, Pair { centre, right, up, gamma: gamma * grown * left, b0, core: CORE * self.span }));
        }
        best.map(|(_, p)| p)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `kg`, `span` flown north for `s` seconds at `v` from the origin at 5,000 m; the jet `behind` it, `y` to the
    /// right and `down` below its path, wings level.
    fn cross(kg: f64, span: f64, v: f64, behind: f64, y: f64, down: f64) -> Air {
        let mut w = Wakes::default();
        let (rho, s) = (0.736, 60.0);
        let at = |t: f64| Vec3::new(v * t, 0.0, -5_000.0);
        for n in 0..=(s * 30.0) as i32 {
            let t = n as f64 / 30.0;
            let right = Vec3::new(0.0, 1.0, 0.0);
            let src = Source { pos: at(t), vel: Vec3::new(v, 0.0, 0.0), right, mass_kg: kg, g: 1.0, span };
            w.feed(1, &src, rho, t);
        }
        let pos = at(s) + Vec3::new(-behind, y, down);
        w.air(pos, &Quat::from_euler(0.0, 0.0, 0.0), 9.45, s, 0.0, Vec3::ZERO)
    }

    const KC46: (f64, f64) = (140_000.0, 47.57);
    const F16: (f64, f64) = (12_000.0, 9.45);

    #[test]
    fn a_crossed_wake_bumps_and_rolls() {
        // Half a mile behind a tanker, in the middle of its wake sunk by its way: air going down; a vortex's core: a
        // roll as fast as a fighter's own; outside: up.
        let (kg, b) = KC46;
        let half = SPACING * b / 2.0;
        let sunk = |v: f64, behind: f64, kg: f64, b: f64| {
            let b0 = SPACING * b;
            behind / v / t0(kg * super::super::G / (0.736 * v * b0), b0) * b0
        };
        let d = sunk(170.0, 1_000.0, kg, b);
        let mid = cross(kg, b, 170.0, 1_000.0, 0.0, d);
        assert!(mid.wind.z > 3.0 && mid.roll.abs() < 0.05, "{mid:?}");
        let (left, right) = (cross(kg, b, 170.0, 1_000.0, -half, d), cross(kg, b, 170.0, 1_000.0, half, d));
        assert!(right.roll > 1.5 && (left.roll + right.roll).abs() < 0.01, "{left:?} {right:?}");
        assert!(cross(kg, b, 170.0, 1_000.0, half * 1.8, d).wind.z < -2.0);
        // A fighter's: weaker, its roll still felt; 30 s behind it is gone.
        let (kg, b) = F16;
        let d = sunk(200.0, 300.0, kg, b);
        let f = cross(kg, b, 200.0, 300.0, SPACING * b / 2.0, d);
        assert!(f.roll > 0.3 && f.roll < right.roll, "{f:?}");
        let gone = cross(kg, b, 200.0, 9_500.0, SPACING * b / 2.0, SINKS_T0 * SPACING * b);
        assert!(gone.roll.abs() < 0.02 && gone.wind.length() < 0.1, "{gone:?}");
    }

    /// Right behind an F-15 in a 7 g turn the air alone would break a jet that crosses it; what the jet feels is held.
    #[test]
    fn a_hard_turns_wake_is_a_bump() {
        let mut w = Wakes::default();
        let (v, up) = (200.0, Vec3::new(0.0, 0.0, -1.0));
        let at = |t: f64| Vec3::new(v * t, 0.0, -3_000.0);
        for n in 0..=120 {
            let t = n as f64 / 30.0;
            let (vel, right) = (Vec3::new(v, 0.0, 0.0), Vec3::new(0.0, 1.0, 0.0));
            w.feed(1, &Source { pos: at(t), vel, right, mass_kg: 20_000.0, g: 7.0, span: 13.05 }, 0.909, t);
        }
        let level = Quat::from_euler(0.0, 0.0, 0.0);
        let (mut raw, mut felt) = ((0.0f64, 0.0f64), (0.0f64, 0.0f64));
        for y in -20..=20 {
            for h in -20..=20 {
                let p = at(4.0) + Vec3::new(-200.0, y as f64, 0.0) - up * h as f64;
                let (a, b) =
                    (w.air(p, &level, 9.45, 4.0, 0.0, Vec3::ZERO), w.at(p, &level, 9.45, 4.0, 0.0, Vec3::ZERO));
                raw = (raw.0.max(a.wind.length()), raw.1.max(a.roll.abs()));
                felt = (felt.0.max(b.wind.length()), felt.1.max(b.roll.abs()));
            }
        }
        assert!(raw.0 > 40.0 && raw.1 > 5.0, "{raw:?}");
        assert!((4.0..MOST.0).contains(&felt.0) && (0.5..MOST.1).contains(&felt.1), "{felt:?}");
    }

    #[test]
    fn heavy_and_slow_is_stronger() {
        let roll = |kg: f64, v: f64| {
            let b0 = SPACING * F16.1;
            let d = 300.0 / v / t0(kg * super::super::G / (0.736 * v * b0), b0) * b0;
            cross(kg, F16.1, v, 300.0, b0 / 2.0, d).roll
        };
        assert!(roll(18_000.0, 200.0) > 1.3 * roll(12_000.0, 200.0));
        assert!(roll(12_000.0, 130.0) > 1.3 * roll(12_000.0, 200.0));
    }

    #[test]
    fn the_boom_and_close_formation_fly_in_clean_air() {
        // The boom's contact place and the pre-contact 15 m behind it (research/air-refuelling.md), a wing's place in
        // fingertip and in route.
        let (kg, b) = KC46;
        for (behind, y, down) in [(25.0, 0.0, 9.0), (45.0, 0.0, 14.0), (20.0, 30.0, 0.0), (60.0, 40.0, 5.0)] {
            assert_eq!(cross(kg, b, 160.0, behind, y, down), Air::default(), "tanker {behind} {y} {down}");
        }
        let (kg, b) = F16;
        for (behind, y, down) in [(12.0, 11.0, 0.0), (12.0, -11.0, 1.0), (25.0, 22.0, 2.0), (18.0, 0.0, 4.0)] {
            assert_eq!(cross(kg, b, 180.0, behind, y, down), Air::default(), "lead {behind} {y} {down}");
        }
        let route = cross(kg, b, 180.0, 60.0, 80.0, 5.0);
        assert!(route.roll.abs() < 0.02 && route.wind.length() < 0.2, "{route:?}");
    }

    #[test]
    fn a_tankers_wake_sinks_as_the_faa_says() {
        // Several hundred ft/min at first, 500 to 900 ft below the flight path at the end (AC 90-23H).
        let (kg, b) = KC46;
        let b0 = SPACING * b;
        let t = t0(kg * super::super::G / (0.736 * 170.0 * b0), b0);
        let fpm = b0 / t / super::super::FT * 60.0;
        assert!((200.0..600.0).contains(&fpm), "{fpm}");
        assert!((500.0..=900.0).contains(&(SINKS_T0 * b0 / super::super::FT)));
    }
}
