//! The afterburner flame of one nozzle (FUN_004121e0's hardware path, docs/aircraft.md §3): two nested 12-segment
//! cones from the nozzle ring toward the tail (+Z), made every frame with fresh random numbers; `shared/aircraft/
//! afterburner.gd` draws the triangles. The float math follows the GDScript it replaced (Godot's f32 vectors).

/// Segments of a cone.
pub const SEGMENTS: usize = 12;
/// The cones drawn: i and the radius share (i = 2 at 0.7 r, i = 3 at r).
const CONES: [(i32, f64); 2] = [(2, 0.7), (3, 1.0)];

/// The flame's triangles at render `level` (0..100; none below 75) for the nozzle centre `nozzle` (model space),
/// base `radius` and the model's clump `scale`, with the frame's random length share `j` and each cone's texture
/// offset `u0`: 6 vertices a segment with their UVs; empty when unlit.
pub fn afterburner(
    nozzle: [f32; 3],
    radius: f64,
    scale: f64,
    level: i64,
    j: f64,
    u0: [f64; 2],
) -> (Vec<[f32; 3]>, Vec<[f32; 2]>) {
    let (mut v, mut uv) = (Vec::new(), Vec::new());
    if level <= 74 {
        return (v, uv);
    }
    let k = ((level.clamp(0, 100) - 75) as f64 * 0.04).max(0.0);
    let at = |x: f64, y: f64, z: f64| {
        let p = [x as f32, y as f32, z as f32];
        [nozzle[0] + p[0], nozzle[1] + p[1], nozzle[2] + p[2]]
    };
    let n = SEGMENTS as f64;
    for (c, &(i, share)) in CONES.iter().enumerate() {
        let r = radius * share;
        let length = (3.5 + j) * k + 1.5 * f64::from(i) / scale;
        let tip = r * (j + 0.25);
        for s in 0..SEGMENTS {
            let (a0, a1) = (std::f64::consts::TAU * s as f64 / n, std::f64::consts::TAU * (s + 1) as f64 / n);
            let (ua, ub) = ((u0[c] - s as f64 / n) as f32, (u0[c] - (s + 1) as f64 / n) as f32);
            let b0 = at(a0.cos() * r, a0.sin() * r, 0.0);
            let b1 = at(a1.cos() * r, a1.sin() * r, 0.0);
            let t0 = at(a0.cos() * tip, a0.sin() * tip, length);
            let t1 = at(a1.cos() * tip, a1.sin() * tip, length);
            v.extend([b0, t0, b1, b1, t0, t1]);
            uv.extend([[ua, 0.9999], [ua, 0.0], [ub, 0.9999], [ub, 0.9999], [ua, 0.0], [ub, 0.0]]);
        }
    }
    (v, uv)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_flame_is_two_cones_from_level_75() {
        assert!(afterburner([0.0; 3], 0.4, 5.0, 74, 0.0, [0.0; 2]).0.is_empty(), "unlit below 75");
        let (v, uv) = afterburner([0.0, 0.0, 1.0], 0.4, 5.0, 100, 0.0, [0.5, 0.5]);
        assert_eq!((v.len(), uv.len()), (2 * SEGMENTS * 6, 2 * SEGMENTS * 6));
        // The outer cone's first base vertex: radius r on +X at the nozzle; its tip 3.5·1 + 1.5·3 / 5 behind it.
        assert_eq!(v[SEGMENTS * 6], [0.4, 0.0, 1.0]);
        assert!((v[SEGMENTS * 6 + 1][2] - (1.0 + 3.5 + 0.9)).abs() < 1e-6);
        assert_eq!(uv[0], [0.5, 0.9999]);
    }
}
