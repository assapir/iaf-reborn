//! The own jet's exterior as seen from its cockpit (the descriptor's `cockpit_cut`, docs/f15i.md §4.1): one mesh
//! surface moved into the scene's frame and the front cockpit's box round the eye cleared, for
//! `shared/aircraft/aircraft_model.gd` `cockpit_cut` (through `IafModelPose.cut_surface`).

/// An affine transform: the basis' columns (x, y, z) and the origin.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Xf {
    pub basis: [[f32; 3]; 3],
    pub origin: [f32; 3],
}

/// The box to clear about the eye: triangles whose centre minus `eye` lies within `lo`..`hi` (inclusive) go.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CutBox {
    pub eye: [f32; 3],
    pub lo: [f32; 3],
    pub hi: [f32; 3],
}

/// One surface after the cut: every vertex moved (the indices still point into them), the kept triangles' indices,
/// the normals and tangents turned (empty when the surface has none).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct CutSurface {
    pub vertices: Vec<[f32; 3]>,
    pub indices: Vec<i32>,
    pub normals: Vec<[f32; 3]>,
    pub tangents: Vec<f32>,
}

fn mul(m: &[[f32; 3]; 3], v: [f32; 3]) -> [f32; 3] {
    [0, 1, 2].map(|r| m[0][r] * v[0] + m[1][r] * v[1] + m[2][r] * v[2])
}

fn normalized(v: [f32; 3]) -> [f32; 3] {
    let l = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt();
    if l == 0.0 { v } else { v.map(|c| c / l) }
}

/// The inverse transpose of a basis (columns), which turns normals: the cofactor matrix over the determinant.
fn normal_basis(m: &[[f32; 3]; 3]) -> [[f32; 3]; 3] {
    let (a, b, c) = (m[0], m[1], m[2]);
    let cross =
        |u: [f32; 3], v: [f32; 3]| [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    let (bc, ca, ab) = (cross(b, c), cross(c, a), cross(a, b));
    let det = a[0] * bc[0] + a[1] * bc[1] + a[2] * bc[2];
    let k = if det == 0.0 { 0.0 } else { 1.0 / det };
    [bc.map(|x| x * k), ca.map(|x| x * k), ab.map(|x| x * k)]
}

/// Cuts one surface: `indices` empty means unindexed (each three vertices a triangle).
pub fn cut_surface(
    xf: &Xf,
    vertices: &[[f32; 3]],
    indices: &[i32],
    normals: &[[f32; 3]],
    tangents: &[f32],
    cut: &CutBox,
) -> CutSurface {
    let moved: Vec<[f32; 3]> = vertices
        .iter()
        .map(|&v| {
            let p = mul(&xf.basis, v);
            [0, 1, 2].map(|i| p[i] + xf.origin[i])
        })
        .collect();
    let all: Vec<i32>;
    let idx = if indices.is_empty() {
        all = (0..moved.len() as i32).collect();
        &all[..]
    } else {
        indices
    };
    let mut kept = Vec::new();
    for t in idx.as_chunks::<3>().0 {
        let [p, q, r] = t.map(|i| moved[i as usize]);
        let c = [0, 1, 2].map(|i| (p[i] + q[i] + r[i]) / 3.0 - cut.eye[i]);
        let inside = (0..3).all(|i| c[i] >= cut.lo[i] && c[i] <= cut.hi[i]);
        if !inside {
            kept.extend_from_slice(t);
        }
    }
    let nb = normal_basis(&xf.basis);
    let normals = normals.iter().map(|&n| normalized(mul(&nb, n))).collect();
    let mut tangents = tangents.to_vec();
    for t in tangents.as_chunks_mut::<4>().0 {
        let d = normalized(mul(&xf.basis, [t[0], t[1], t[2]]));
        t[..3].copy_from_slice(&d);
    }
    CutSurface { vertices: moved, indices: kept, normals, tangents }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clears_the_box_and_turns_the_frame() {
        // Scale 2 in x, moved 1 up: two triangles, one round the eye (cleared), one far ahead (kept).
        let xf = Xf { basis: [[2.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]], origin: [0.0, 1.0, 0.0] };
        let v =
            [[0.0, 0.0, 0.0], [0.1, 0.0, 0.0], [0.0, 0.1, 0.0], [0.0, 0.0, -5.0], [0.1, 0.0, -5.0], [0.0, 0.1, -5.0]];
        let cut = CutBox { eye: [0.0, 1.0, 0.0], lo: [-0.5, -0.5, -1.0], hi: [0.5, f32::INFINITY, 1.0] };
        let n = [[1.0, 0.0, 0.0]; 6];
        let tg = [[1.0, 1.0, 0.0, -1.0]; 6].concat();
        let s = cut_surface(&xf, &v, &[], &n, &tg, &cut);
        assert_eq!(s.indices, vec![3, 4, 5]);
        assert_eq!(s.vertices[1], [0.2, 1.0, 0.0]);
        assert_eq!(s.normals[0], [1.0, 0.0, 0.0]);
        let r = 1.0 / 5f32.sqrt();
        assert!((s.tangents[0] - 2.0 * r).abs() < 1e-6 && (s.tangents[1] - r).abs() < 1e-6);
        assert_eq!(s.tangents[3], -1.0);
        // Indexed, a shear: the normal stays perpendicular to the moved surface.
        let sh = Xf { basis: [[1.0, 0.0, 0.0], [1.0, 1.0, 0.0], [0.0, 0.0, 1.0]], origin: [0.0; 3] };
        let n = [[0.0, 0.0, 1.0], [1.0, 0.0, 0.0], [0.0; 3], [0.0; 3], [0.0; 3], [0.0; 3]];
        let s = cut_surface(&sh, &v, &[3, 4, 5], &n, &[], &cut);
        assert_eq!(s.indices, vec![3, 4, 5]);
        assert_eq!(s.normals[0], [0.0, 0.0, 1.0]);
        // x under the shear turns to (1, -1, 0) / sqrt 2 (the plain basis would leave it at x).
        let h = std::f32::consts::FRAC_1_SQRT_2;
        assert!((s.normals[1][0] - h).abs() < 1e-6 && (s.normals[1][1] + h).abs() < 1e-6 && s.normals[1][2] == 0.0);
        assert!(s.tangents.is_empty());
    }
}
