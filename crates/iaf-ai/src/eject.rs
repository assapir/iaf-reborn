//! Modern IAF: the crew of a lost AI jet ejects (docs/ai.md §30): who gets out, and the way of each seat and parachute.
//! The player's ejection is terrain_view.gd `_eject` (docs/f15i.md §4.7); the seat's delay, rise and top are its. Times
//! are seconds after the loss; positions and velocities in the world frame (X east, Y north, Z up; m, m/s).

use crate::damage::{FIXED_WING_G, Fall, fall_at};
use iaf_flight::atmosphere::air;

/// The crew pulls this long after the hit (inferred): the canopies leave.
pub const PULL_S: f64 = 1.0;
/// The first seat leaves this long after the pull (`EJECT_SEAT_DELAY`).
pub const SEAT_S: f64 = 2.0;
/// A thrown canopy and seat rise this fast (`EJECT_STEP` a tick), and the seat becomes the parachuter at this height.
pub const RISE_MPS: f64 = 60.0;
pub const TOP_M: f64 = 100.0;
/// The seats' highest speed (knots equivalent): the ACES II's and the US16E's 600 KEAS; the K-36DM's 1,400 km/h is
/// higher (docs/ai.md §30).
pub const MAX_KEAS: f64 = 600.0;
/// The parachute opens at least this high above the ground (the player's low limit `EJECT_LOW`; as a limit on the
/// opening: inferred).
pub const OPEN_MIN_M: f64 = 50.0;
/// The share of the jets shot down whose crew lives through the hit (inferred: no published figure found); the others
/// blow up at once.
pub const LIVES: f64 = 0.6;
/// The parachute's descent (m/s): a 28 ft C-9's 22 to 26 ft/s, the middle (second-hand).
pub const DESCENT_MPS: f64 = 7.3;
/// The air stops the seat's way along, and the parachute's, with this time constant (s; inferred).
const DRAG_S: f64 = 1.0;

/// A lost jet: its fall (`damage::fall_start`), whether its heading holds in it, the crew's seats, the front seat's
/// delay after the rear's (s), the ground under it (m).
pub struct Loss<'a> {
    pub fall: &'a Fall,
    pub keep_heading: bool,
    pub seats: usize,
    pub front_delay: f64,
    pub ground: f64,
    /// A target drone: nobody aboard.
    pub drone: bool,
    /// Lost to a weapon in the air; else it flew into the ground or another jet.
    pub shot: bool,
}

/// Whether the crew gets out. `draw` 0..1: below `LIVES` the crew lives through the hit.
pub fn ejects(l: &Loss, draw: f64) -> bool {
    if l.seats == 0 || l.drone || !l.shot || draw >= LIVES {
        return false;
    }
    let last = PULL_S + SEAT_S + if l.seats > 1 { l.front_delay } else { 0.0 };
    [PULL_S + SEAT_S, last].into_iter().all(|fire| {
        let at = fall_at(l.fall, fire, l.keep_heading).0;
        let open = way(l.fall, l.keep_heading, fire, fire + TOP_M / RISE_MPS)[2];
        keas(velocity(l.fall, fire), f64::from(at[2])) <= MAX_KEAS
            && f64::from(at[2]) > l.ground
            && f64::from(open) - l.ground >= OPEN_MIN_M
    })
}

/// Where what left the jet at `fire` is at `t` (from the jet's origin): it rises along the jet's up axis at `RISE_MPS`,
/// its way along dying in the air; from `TOP_M` it hangs under the parachute, sinking at `DESCENT_MPS`.
pub fn way(fall: &Fall, keep_heading: bool, fire: f64, t: f64) -> [f32; 3] {
    let (p0, a) = fall_at(fall, fire, keep_heading);
    let (v, up) = (velocity(fall, fire), up(a));
    let top = TOP_M / RISE_MPS;
    let s = (t - fire).clamp(0.0, top);
    let along = |s: f64| DRAG_S * (1.0 - (-s / DRAG_S).exp());
    let hang = (t - fire - top).max(0.0);
    let left = (-top / DRAG_S).exp();
    std::array::from_fn(|k| {
        let sink = if k == 2 { -DESCENT_MPS } else { 0.0 };
        let v_open = v[k] * left + up[k] * RISE_MPS;
        (f64::from(p0[k]) + v[k] * along(s) + up[k] * RISE_MPS * s + sink * hang + (v_open - sink) * along(hang)) as f32
    })
}

/// The falling jet's velocity at `t` (`fall_at`'s motion of a fixed-wing jet).
fn velocity(fall: &Fall, t: f64) -> [f64; 3] {
    let v = fall.v0.map(f64::from);
    [v[0], v[1], v[2] - FIXED_WING_G * t]
}

/// The up axis of a jet at `a` (pitch, roll, heading; degrees), as terrain_view.gd turns it.
fn up(a: [f32; 3]) -> [f64; 3] {
    let [p, r, h] = a.map(|d| f64::from(d).to_radians());
    let (x, z) = (r.sin(), r.cos() * p.sin());
    [x * h.cos() - z * h.sin(), -(x * h.sin() + z * h.cos()), r.cos() * p.cos()]
}

/// The equivalent airspeed (knots) of `v` at `alt` m.
fn keas(v: [f64; 3], alt: f64) -> f64 {
    let density = f64::from(air(alt as f32).rho / air(0.0).rho);
    v.iter().map(|c| c * c).sum::<f64>().sqrt() * density.sqrt() / 0.514_444
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::damage::fall_start;

    fn fall(alt: f32, vel: [f32; 3]) -> Fall {
        // rand() at its middle: the jet does not roll.
        fall_start(0x1c, [0.0, 0.0, alt], [0.0; 3], vel, 0.0, &mut || 16384)
    }

    fn loss(fall: &Fall) -> Loss<'_> {
        Loss { fall, keep_heading: true, seats: 1, front_delay: 0.0, ground: 0.0, drone: false, shot: true }
    }

    #[test]
    fn who_gets_out() {
        let f = fall(5000.0, [0.0, 250.0, 0.0]);
        assert!(ejects(&loss(&f), 0.0));
        assert!(ejects(&Loss { seats: 2, front_delay: 0.4, ..loss(&f) }, 0.0));
        assert!(!ejects(&loss(&f), LIVES), "blown up at once");
        assert!(!ejects(&Loss { seats: 0, ..loss(&f) }, 0.0), "no ejection seats: the tanker, the Eitam");
        assert!(!ejects(&Loss { drone: true, ..loss(&f) }, 0.0), "a target drone");
        assert!(!ejects(&Loss { shot: false, ..loss(&f) }, 0.0), "flown into the ground");
    }

    #[test]
    fn too_low_or_too_fast() {
        let v = [0.0, 250.0, 0.0];
        assert!(!ejects(&loss(&fall(200.0, v)), 0.0), "on the ground before the seat leaves");
        assert!(!ejects(&Loss { ground: 4900.0, ..loss(&fall(5000.0, v)) }, 0.0), "over a mountain");
        assert!(ejects(&loss(&fall(1000.0, v)), 0.0));
        assert!(!ejects(&loss(&fall(1000.0, [0.0, 340.0, 0.0])), 0.0), "over 600 KEAS");
        assert!(ejects(&loss(&fall(9000.0, [0.0, 340.0, 0.0])), 0.0), "the same speed in thin air");
        // The lower limit is the opening's height, for one seat and for the second of two.
        let edge = (200..1000).find(|h| ejects(&loss(&fall(*h as f32, v)), 0.0)).unwrap();
        let f = fall(edge as f32, v);
        let open = way(&f, true, PULL_S + SEAT_S, PULL_S + SEAT_S + TOP_M / RISE_MPS)[2];
        assert!((f64::from(open) - OPEN_MIN_M).abs() < 1.5, "{edge}: {open}");
        assert!(!ejects(&Loss { seats: 2, front_delay: 0.4, ..loss(&f) }, 0.0), "the front seat is too late");
    }

    #[test]
    fn the_seat_and_the_parachute() {
        let f = fall(5000.0, [0.0, 250.0, 0.0]);
        let fire = PULL_S + SEAT_S;
        assert_eq!(way(&f, true, fire, fire), fall_at(&f, fire, true).0, "from the jet");
        // One smooth way, also where the parachute opens.
        let step = |t: f64| {
            let (a, b) = (way(&f, true, fire, t), way(&f, true, fire, t + 0.01));
            [0, 1, 2].map(|k| f64::from(b[k] - a[k]) / 0.01)
        };
        let top = fire + TOP_M / RISE_MPS;
        let (before, after) = (step(top - 0.02), step(top + 0.01));
        assert!((0..3).all(|k| (before[k] - after[k]).abs() < 5.0), "{before:?} {after:?}");
        let late = step(fire + 30.0);
        assert!((late[2] + DESCENT_MPS).abs() < 0.1 && late[0].abs() < 0.1 && late[1].abs() < 0.1, "{late:?}");
    }

    #[test]
    fn up_follows_the_jet() {
        let near = |a: [f64; 3], b: [f64; 3]| a.iter().zip(b).all(|(x, y)| (x - y).abs() < 1e-6);
        assert!(near(up([0.0, 0.0, 70.0]), [0.0, 0.0, 1.0]));
        assert!(near(up([0.0, 180.0, 0.0]), [0.0, 0.0, -1.0]));
        assert!(near(up([0.0, 90.0, 0.0]), [1.0, 0.0, 0.0]), "a right roll, flying north: up is east");
        assert!(near(up([90.0, 0.0, 0.0]), [0.0, -1.0, 0.0]), "nose up, flying north: up is south");
        assert!(near(up([0.0, 90.0, 90.0]), [0.0, -1.0, 0.0]), "a right roll, flying east: up is south");
    }
}
