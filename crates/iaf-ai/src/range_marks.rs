//! What a weapons range has on the ground beside its targets (modern-iaf/docs/data-formats.md §5.2): the bombing
//! circle's rings of tyres with their marks at 3, 6, 9 and 12 o'clock, the graded ground under them and before the
//! strafe panels, and the vehicle that tows the moving target on its cable. Only a look: the scoring reads none of it.
//! The layout is the U.S. Air Force's (AFI 13-212 volume 2, 7 August 2001, §1.7.1 and §1.7.2); figures of our own are
//! marked inferred.

use crate::convoy::Route;
use iaf_flight::Vec3;

/// Between two tyres of a ring (m): a truck tyre's 1.2 m and a small gap (inferred).
const TYRE_STEP: f64 = 1.5;
/// The marks at the four clock points reach this far beyond the outer ring (m): the AFI's 25 feet.
pub const MARK_M: f64 = 7.62;
/// The graded band under a ring and under a mark (m): a bulldozer blade's width (inferred).
const BAND_M: f64 = 4.0;
/// The tow cable's length (m): 150 to 200 feet (301st Fighter Wing Instruction 13-212, second-hand).
pub const CABLE_M: f64 = 55.0;
/// The cable's sag in its middle (m), and the points it is drawn through (both inferred).
const SAG_M: f64 = 1.0;
const CABLE_POINTS: usize = 12;
/// The cable's ends: behind the towing vehicle's middle and ahead of the target's, each at its height (m; our models').
const HITCH: (f64, f64) = (3.4, 1.0);
const EYE: (f64, f64) = (4.0, 0.35);

/// The tyres of the rings of radii `rings` (m) round the circle's centre: each [east, north, turn (radians)].
pub fn tyres(rings: &[f64]) -> Vec<[f64; 3]> {
    let mut out = vec![];
    for r in rings.iter().filter(|r| **r > 0.0) {
        let n = (std::f64::consts::TAU * r / TYRE_STEP).round().max(1.0);
        out.extend((0..n as usize).map(|k| {
            let a = k as f64 / n * std::f64::consts::TAU;
            [r * a.sin(), r * a.cos(), a]
        }));
    }
    let outer = rings.iter().copied().fold(0.0, f64::max);
    for q in 0..4 {
        let a = f64::from(q) * std::f64::consts::FRAC_PI_2;
        let n = (MARK_M / TYRE_STEP) as usize;
        out.extend((1..=n).map(|k| {
            let r = outer + k as f64 * TYRE_STEP;
            [r * a.sin(), r * a.cos(), a]
        }));
    }
    out
}

/// A cheap repeatable noise, 0 to 1, for the grading's uneven edge.
fn noise(x: usize, y: usize) -> f64 {
    let h = (x as u32).wrapping_mul(0x9E37_79B1) ^ (y as u32).wrapping_mul(0x85EB_CA77);
    let h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
    f64::from((h ^ (h >> 13)) & 0xFFFF) / 65535.0
}

/// How graded the ground is (0 to 255) over a `side` m square of `px` × `px`, by `d`: the distance (m) from a point
/// (east, north of the middle) to the graded shape's edge, negative inside. Soft at the edge.
fn graded(side: f64, px: usize, d: impl Fn(f64, f64) -> f64) -> Vec<u8> {
    let m = side / px as f64;
    (0..px * px)
        .map(|i| {
            let (x, y) = (i % px, i / px);
            let (e, n) = ((x as f64 + 0.5) * m - side / 2.0, side / 2.0 - (y as f64 + 0.5) * m);
            // Clumps about 1.5 m wide over the pixels' own grain.
            let c = (1.5 / m).max(1.0) as usize;
            let rough = 0.6 * noise(x / c, y / c) + 0.4 * noise(x, y);
            let a = (0.5 - (d(e, n) + rough - 0.5) / 1.2).clamp(0.0, 1.0);
            (a * (0.75 + 0.25 * rough) * 255.0) as u8
        })
        .collect()
}

/// The side (m) of the square the bombing circle's grading covers.
pub fn circle_side(rings: &[f64]) -> f64 {
    2.0 * (rings.iter().copied().fold(0.0, f64::max) + MARK_M + BAND_M)
}

/// The graded bands under the rings and the marks, [`circle_side`] across.
pub fn circle_ground(rings: &[f64], px: usize) -> Vec<u8> {
    let outer = rings.iter().copied().fold(0.0, f64::max);
    graded(circle_side(rings), px, |e, n| {
        let r = e.hypot(n);
        let ring = rings.iter().map(|k| (r - k).abs()).fold(f64::INFINITY, f64::min);
        let along = e.abs().max(n.abs());
        let mark = e.abs().min(n.abs()).max(outer - along).max(along - outer - MARK_M);
        ring.min(mark) - BAND_M / 2.0
    })
}

/// A graded bed `w` × `l` m in the middle of a `side` m square (the strafe panels' impact area).
pub fn bed_ground(side: f64, w: f64, l: f64, px: usize) -> Vec<u8> {
    graded(side, px, |e, n| (e.abs() - w / 2.0).max(n.abs() - l / 2.0))
}

/// The tow at one moment.
#[derive(Clone, Debug)]
pub struct Tow {
    /// The towing vehicle: world (z its ground), degrees from north, degrees nose up.
    pub pos: Vec3,
    pub heading: f64,
    pub pitch: f64,
    /// The target behind it: it faces the vehicle.
    pub target_heading: f64,
    pub target_pitch: f64,
    /// The cable, vehicle to target.
    pub cable: Vec<Vec3>,
}

/// Degrees nose up of a `length` m long body at `p` facing `heading`.
fn pitch(p: Vec3, heading: f64, length: f64, ground: &dyn Fn(Vec3) -> Option<f64>) -> f64 {
    let h = heading.to_radians();
    let half = Vec3::new(h.sin(), h.cos(), 0.0) * (length / 2.0);
    match (ground(p + half), ground(p - half)) {
        (Some(a), Some(b)) => (a - b).atan2(length).to_degrees(),
        _ => 0.0,
    }
}

/// The vehicle that tows the target standing `s` m along `route`, [`CABLE_M`] ahead of it on the same route (round
/// again from the start on a closed one, straight on past the end of an open one).
pub fn tow(route: &Route, s: f64, ground: &dyn Fn(Vec3) -> Option<f64>) -> Tow {
    let len = route.length();
    let (first, last) = (route.at(0.0).0, route.at(len).0);
    let closed = (first[0] - last[0]).hypot(first[1] - last[1]) < 1.0;
    let gap = CABLE_M + HITCH.0 + EYE.0;
    let ahead = s + gap;
    let (mut p, heading, _) = route.at(if closed && ahead > len { ahead - len } else { ahead });
    if !closed && ahead > len {
        let h = heading.to_radians();
        p = [p[0] + (ahead - len) * h.sin(), p[1] + (ahead - len) * h.cos()];
    }
    let t = route.at(s).0;
    let stand = |q: [f64; 2]| {
        let v = Vec3::new(q[0], q[1], 0.0);
        Vec3::new(q[0], q[1], ground(v).unwrap_or(0.0))
    };
    let (pos, target) = (stand(p), stand(t));
    let target_heading = (p[0] - t[0]).atan2(p[1] - t[1]).to_degrees().rem_euclid(360.0);
    let end = |at: Vec3, h: f64, (off, up): (f64, f64)| {
        let h = h.to_radians();
        at + Vec3::new(off * h.sin(), off * h.cos(), up)
    };
    let (a, b) = (end(pos, heading, (-HITCH.0, HITCH.1)), end(target, target_heading, EYE));
    let cable = (0..CABLE_POINTS)
        .map(|k| {
            let f = k as f64 / (CABLE_POINTS - 1) as f64;
            let mut q = a + (b - a) * f;
            q.z = (q.z - 4.0 * SAG_M * f * (1.0 - f)).max(ground(q).map_or(f64::MIN, |g| g + 0.05));
            q
        })
        .collect();
    Tow {
        pos,
        heading,
        pitch: pitch(pos, heading, 6.0, ground),
        target_heading,
        target_pitch: pitch(target, target_heading, 7.0, ground),
        cable,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_rings_and_their_marks() {
        let t = tyres(&[25.0, 50.0, 100.0]);
        for r in [25.0, 50.0, 100.0] {
            let n = t.iter().filter(|p| (p[0].hypot(p[1]) - r).abs() < 0.01).count();
            assert_eq!(n, (std::f64::consts::TAU * r / TYRE_STEP).round() as usize, "{r} m");
        }
        let far = t.iter().filter(|p| p[0].hypot(p[1]) > 100.5).collect::<Vec<_>>();
        assert_eq!(far.len(), 20, "five tyres a mark");
        assert!(far.iter().all(|p| p[0].hypot(p[1]) <= 100.0 + MARK_M));
        // The grading: on the ring, not between two rings, on the north mark.
        let (px, side) = (512, circle_side(&[25.0, 50.0, 100.0]));
        let g = circle_ground(&[25.0, 50.0, 100.0], px);
        let at = |e: f64, n: f64| {
            let f = |v: f64| ((v + side / 2.0) / side * px as f64) as usize;
            g[f(-n) * px + f(e)]
        };
        assert!(at(100.0, 0.0) > 100 && at(0.0, 105.0) > 100);
        assert_eq!((at(75.0, 0.0), at(0.0, 0.0), at(75.0, 75.0)), (0, 0, 0));
    }

    #[test]
    fn the_tow_leads_the_target_round_its_route() {
        let square = [[0.0, 0.0], [1000.0, 0.0], [1000.0, 1000.0], [0.0, 1000.0], [0.0, 0.0]];
        let r = Route::line(&square);
        let flat = |_: Vec3| Some(10.0);
        let t = tow(&r, 100.0, &flat);
        assert!((t.pos.x - 162.4).abs() < 0.01 && t.pos.y.abs() < 0.01 && t.pos.z == 10.0, "{:?}", t.pos);
        assert!((t.heading - 90.0).abs() < 1e-6 && (t.target_heading - 90.0).abs() < 1e-6);
        assert!((t.cable[0].x - 159.0).abs() < 0.01 && (t.cable.last().unwrap().x - 104.0).abs() < 0.01);
        assert!(t.cable.iter().all(|p| p.z > 10.0), "above the ground");
        // The vehicle round the corner first, the target turning after it.
        let t = tow(&r, 970.0, &flat);
        assert!(t.heading.abs() < 1e-6 && t.target_heading > 0.0 && t.target_heading < 90.0);
        // Over the end of the closed route: round again.
        assert!((tow(&r, 3990.0, &flat).heading - 90.0).abs() < 1e-6);
    }
}
