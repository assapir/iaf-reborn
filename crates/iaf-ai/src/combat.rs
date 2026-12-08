//! The 1998 game's unit sensor (`FUN_004af300`, combat.gd `_scan`; docs/ai.md §13) and the threat an AI jet's RWR and
//! MAW show (ai_flights.gd `_threat_of`, docs/ai.md §18.2). Positions are Godot's single-precision world vectors (X
//! east, Y north, Z up, m), measured in single precision as the scripts measured them.

/// Range factor at which a unit sees the player while the player's radar is OFF / STBY.
pub const QUIET_FACTOR: f64 = 0.7;

/// A unit the sensor may see: its world position and whether it is the player.
#[derive(Clone, Copy, Debug)]
pub struct Seen {
    pub pos: [f32; 3],
    pub player: bool,
}

/// The sensor: where it is, its range (m), the player seen only within `QUIET_FACTOR` of it (its radar quiet), the
/// player seen at any range (its jammer: the beacon), and how many contacts it keeps.
#[derive(Clone, Copy, Debug)]
pub struct Sensor {
    pub at: [f32; 3],
    pub range: f64,
    pub player_quiet: bool,
    pub player_any_range: bool,
    pub slots: usize,
}

/// The distance from `a` to `b` in single precision (Godot's `Vector3.distance_to`).
pub fn dist(a: [f32; 3], b: [f32; 3]) -> f64 {
    let d = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    f64::from((d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt())
}

/// The scan: the units in range with terrain line of sight (`los(from, to)`), scored 100 / distance, best first, the
/// sensor's slots kept: [(index in `units`, score)]. Equal scores keep the units' order.
pub fn scan(units: &[Seen], s: &Sensor, mut los: impl FnMut([f32; 3], [f32; 3]) -> bool) -> Vec<(usize, f64)> {
    let mut out: Vec<(usize, f64)> = Vec::new();
    for (i, u) in units.iter().enumerate() {
        let d = dist(s.at, u.pos);
        if u.player && s.player_quiet && d > s.range * QUIET_FACTOR {
            continue;
        }
        if !(u.player && s.player_any_range) && d > s.range {
            continue;
        }
        if !los(s.at, u.pos) {
            continue;
        }
        out.push((i, 100.0 / d.max(1.0)));
    }
    out.sort_by(|a, b| b.1.total_cmp(&a.1));
    out.truncate(s.slots);
    out
}

/// What threatens a jet: a missile flying at it (3 radar, 4 infrared) or a radar locked on it (1 from the air, 2 from
/// the ground), its world position and its velocity (zero for a lock).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Threat {
    pub kind: i64,
    pub pos: [f32; 3],
    pub vel: [f32; 3],
}

/// The nearest missile flying at the jet at `me`, else the nearest hostile radar locked on it; kind 0 none.
/// `missiles`: (position, velocity, infrared); `locks`: (position, from the air).
pub fn threat(me: [f32; 3], missiles: &[([f32; 3], [f32; 3], bool)], locks: &[([f32; 3], bool)]) -> Threat {
    let mut best = Threat::default();
    let mut d = f64::INFINITY;
    for &(p, v, ir) in missiles {
        if dist(p, me) < d {
            d = dist(p, me);
            best = Threat { kind: if ir { 4 } else { 3 }, pos: p, vel: v };
        }
    }
    if best.kind == 0 {
        for &(p, air) in locks {
            if dist(p, me) < d {
                d = dist(p, me);
                best = Threat { kind: if air { 1 } else { 2 }, pos: p, vel: [0.0; 3] };
            }
        }
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scan_keeps_the_nearest_in_range_with_sight() {
        let u = |x: f32, player| Seen { pos: [x, 0.0, 0.0], player };
        let units = [u(5000.0, false), u(1000.0, false), u(60_000.0, false), u(25_000.0, true), u(3000.0, false)];
        let mut s = Sensor { at: [0.0; 3], range: 30_000.0, player_quiet: true, player_any_range: false, slots: 3 };
        // The unit at 3 km is hidden by the terrain; the player beyond 0.7 R with its radar quiet.
        let got = scan(&units, &s, |_, b| b[0] != 3000.0);
        assert_eq!(got, vec![(1, 0.1), (0, 0.02)]);
        // Its radar on: seen within the range.
        s.player_quiet = false;
        assert_eq!(scan(&units, &s, |_, b| b[0] != 3000.0)[2], (3, 0.004));
    }

    #[test]
    fn a_missile_before_a_lock() {
        let m = [([100.0, 0.0, 0.0], [1.0, 0.0, 0.0], true), ([50.0, 0.0, 0.0], [2.0, 0.0, 0.0], false)];
        let locks = [([10.0, 0.0, 0.0], true)];
        assert_eq!(threat([0.0; 3], &m, &locks), Threat { kind: 3, pos: [50.0, 0.0, 0.0], vel: [2.0, 0.0, 0.0] });
        assert_eq!(threat([0.0; 3], &[], &locks).kind, 1);
    }
}
