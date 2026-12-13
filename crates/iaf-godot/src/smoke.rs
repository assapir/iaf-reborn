//! `IafSmoke`: the smoke ribbons' points (`iaf_avionics::smoke`) for `shared/mission/missile_fx.gd`, which keeps the
//! meshes, the flames and the owners. One call a frame lays every head that moved and gives back what to upload: a
//! ribbon's whole mesh when it is new or outgrows its room, else only the bytes of the points that changed, written
//! into the mesh in place.
//!
//! A ribbon's mesh has room for `cap` points: its strip two vertices a point and one more (a copy of the head's last
//! vertex), its puffs six a point; the rest of the room is one parked vertex repeated, so every triangle past the head
//! has two equal corners and draws nothing, wherever the shader moves them.

use std::collections::HashMap;

use crate::world::{vec3, vector3};
use godot::classes::{ArrayMesh, RenderingServer};
use godot::prelude::*;
use iaf_avionics::Vec3;
use iaf_avionics::smoke::{MAX_POINTS, Trail};

/// A puff's two triangles (UV2 corners).
const PUFF_CORNERS: [[f32; 2]; 6] = [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]];
/// The least room a mesh is made with (points).
const MIN_CAP: usize = 64;

/// Where a surface's vertex fields sit in its two streams (bytes, `RenderingServer.mesh_surface_get_format_*`): the
/// vertex stream's stride and position, the attribute stream's stride, UV, UV2 (the puffs') and CUSTOM0.
#[derive(Clone, Copy, Default)]
struct Layout {
    vstride: usize,
    pos: usize,
    astride: usize,
    uv: usize,
    uv2: usize,
    custom: usize,
}

/// One vertex's fields.
#[derive(Clone, Copy, Default)]
struct Vert {
    pos: [f32; 3],
    uv: [f32; 2],
    uv2: [f32; 2],
    custom: [f32; 4],
}

fn f3(v: Vec3) -> [f32; 3] {
    [v.x as f32, v.y as f32, v.z as f32]
}

/// Strip vertex `j` (past the head: the copy of its last vertex, then parked).
fn strip(t: &Trail, j: usize) -> Vert {
    let n = t.pts.len();
    let j = if j == 2 * n { 2 * n - 1 } else { j };
    if j >= 2 * n {
        return Vert::default();
    }
    let i = j / 2;
    let side = if j % 2 == 0 { -1.0 } else { 1.0 };
    let tan = f3(t.tan[i]);
    Vert {
        pos: f3(t.pts[i]),
        uv: [side, t.along[i] as f32],
        uv2: [0.0; 2],
        custom: [tan[0], tan[1], tan[2], t.born[i] as f32],
    }
}

/// Puff vertex `j` (past the head: parked).
fn puff(t: &Trail, j: usize) -> Vert {
    let i = j / 6;
    if i >= t.pts.len() {
        return Vert::default();
    }
    let p = f3(t.puff[i]);
    Vert {
        pos: f3(t.pts[i]),
        uv: [0.0, t.along[i] as f32],
        uv2: PUFF_CORNERS[j % 6],
        custom: [p[0], p[1], p[2], t.born[i] as f32],
    }
}

fn put(buf: &mut [u8], at: usize, v: &[f32]) {
    for (k, x) in v.iter().enumerate() {
        buf[at + 4 * k..at + 4 * k + 4].copy_from_slice(&x.to_le_bytes());
    }
}

/// Vertices `from..to` of a surface as its two streams' bytes.
fn bytes(l: &Layout, from: usize, to: usize, vert: impl Fn(usize) -> Vert, uv2: bool) -> [PackedByteArray; 2] {
    let n = to.saturating_sub(from);
    let (mut vb, mut ab) = (vec![0u8; n * l.vstride], vec![0u8; n * l.astride]);
    for k in 0..n {
        let v = vert(from + k);
        put(&mut vb, k * l.vstride + l.pos, &v.pos);
        put(&mut ab, k * l.astride + l.uv, &v.uv);
        if uv2 {
            put(&mut ab, k * l.astride + l.uv2, &v.uv2);
        }
        put(&mut ab, k * l.astride + l.custom, &v.custom);
    }
    [PackedByteArray::from(vb.as_slice()), PackedByteArray::from(ab.as_slice())]
}

/// `lo`, `hi` grown to hold `p`.
fn grow(lo: &mut Vec3, hi: &mut Vec3, p: Vec3) {
    for k in 0..3 {
        lo[k] = lo[k].min(p[k]);
        hi[k] = hi[k].max(p[k]);
    }
}

fn p3(v: &[Vert]) -> PackedVector3Array {
    v.iter().map(|v| Vector3::new(v.pos[0], v.pos[1], v.pos[2])).collect()
}

fn p2(v: &[Vert], f: fn(&Vert) -> [f32; 2]) -> PackedVector2Array {
    v.iter().map(f).map(|[x, y]| Vector2::new(x, y)).collect()
}

fn c4(v: &[Vert]) -> PackedFloat32Array {
    v.iter().flat_map(|v| v.custom).collect()
}

/// A ribbon, its mesh's room (points; 0: no mesh yet) and the points the mesh holds; the bounds of its points before
/// the head (`body`: lo, hi and how many points they hold), kept as points are laid: only the head moves.
#[derive(Default)]
struct Slot {
    trail: Trail,
    cap: usize,
    held: usize,
    body: (Vec3, Vec3, usize),
    /// The ribbon's mesh, updated in place here (`lay`'s mode 2).
    mesh: Option<Gd<ArrayMesh>>,
}

impl Slot {
    /// The points' bounds (scene), `from` the first point changed since the last call: the body's bounds grown by the
    /// points laid since, made again from the first when an older one changed (the oldest dropped).
    fn aabb(&mut self, from: usize) -> Aabb {
        let pts = &self.trail.pts;
        let n = pts.len();
        let (lo, hi, covered) = &mut self.body;
        if from < *covered || *covered == 0 {
            (*lo, *hi, *covered) = (pts[0], pts[0], 0);
        }
        for &p in &pts[*covered..n - 1] {
            grow(lo, hi, p);
        }
        *covered = n - 1;
        let (mut lo, mut hi) = (*lo, *hi);
        grow(&mut lo, &mut hi, pts[n - 1]);
        Aabb::new(vector3(lo), vector3(hi - lo))
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafSmoke {
    slots: HashMap<i64, Slot>,
    next: i64,
    /// The strip's and the puffs' layouts; None until set: whole meshes of the points only.
    layout: Option<(Layout, Layout)>,
}

#[godot_api]
impl IafSmoke {
    /// A new, empty ribbon drawn by `mesh`: its id.
    #[func]
    fn create(&mut self, mesh: Option<Gd<ArrayMesh>>) -> i64 {
        self.next += 1;
        self.slots.insert(self.next, Slot { mesh, ..Slot::default() });
        self.next
    }

    /// The ribbon goes.
    #[func]
    fn remove(&mut self, id: i64) {
        self.slots.remove(&id);
    }

    /// The surfaces' layouts (bytes): `strip` [vertex stride, position, attribute stride, UV, CUSTOM0], `puffs` [vertex
    /// stride, position, attribute stride, UV, UV2, CUSTOM0]. From then on a ribbon's mesh has room to grow into and
    /// is updated in place.
    #[func]
    fn set_layout(&mut self, strip: PackedInt64Array, puffs: PackedInt64Array) {
        let u = |a: &PackedInt64Array, i: usize| a.as_slice().get(i).map_or(0, |&x| x.max(0) as usize);
        let s = Layout {
            vstride: u(&strip, 0),
            pos: u(&strip, 1),
            astride: u(&strip, 2),
            uv: u(&strip, 3),
            uv2: 0,
            custom: u(&strip, 4),
        };
        let p = Layout {
            vstride: u(&puffs, 0),
            pos: u(&puffs, 1),
            astride: u(&puffs, 2),
            uv: u(&puffs, 3),
            uv2: u(&puffs, 4),
            custom: u(&puffs, 5),
        };
        self.layout = Some((s, p));
        // The meshes made before have no room: each is made again at its next point.
        for s in self.slots.values_mut() {
            s.cap = 0;
        }
    }

    /// The heads moved: ribbon `ids[i]` to `pos[i]` (scene) at `now[i]` (the smoke's clock), in order; `modern` lays
    /// by the way flown. Each ribbon touched, once: [id, points, the newest point's birth, head, its direction, what to
    /// upload, …]: 0 nothing (under two points); 1 the whole mesh, then its arrays (verts, uvs, custom, pverts, puvs,
    /// puv2, pcustom) and its bounds; 2 updated in place here (the strip's and the puffs' changed vertices and
    /// attributes written into the ribbon's mesh, its bounds set).
    #[func]
    fn lay(
        &mut self,
        ids: PackedInt64Array,
        pos: PackedVector3Array,
        now: PackedFloat64Array,
        modern: bool,
    ) -> VarArray {
        let mut touched: Vec<i64> = Vec::new();
        let (pos, now) = (pos.as_slice(), now.as_slice());
        for (i, id) in ids.as_slice().iter().enumerate() {
            let Some(s) = self.slots.get_mut(id) else { continue };
            s.trail.point(vec3(pos[i]), now[i], modern);
            if !touched.contains(id) {
                touched.push(*id);
            }
        }
        let mut out = VarArray::new();
        for id in touched {
            let Some(s) = self.slots.get_mut(&id) else { continue };
            let n = s.trail.pts.len();
            let from = s.trail.taken().unwrap_or(n - 1);
            let t = &s.trail;
            let mut row = varray![id, n as i64, t.born[n - 1], vector3(t.pts[n - 1]), vector3(t.tan[n - 1])];
            match self.layout {
                _ if n < 2 => row.push(0),
                Some((ls, lp)) if s.cap > n => {
                    let to = n.max(s.held);
                    let [sv, sa] = bytes(&ls, 2 * from, 2 * to + 1, |j| strip(t, j), false);
                    let [pv, pa] = bytes(&lp, 6 * from, 6 * to, |j| puff(t, j), true);
                    row.push(2);
                    let aabb = s.aabb(from);
                    if let Some(mesh) = s.mesh.as_mut() {
                        let rid = mesh.get_rid();
                        let mut rs = RenderingServer::singleton();
                        let at = |k: usize, stride: usize| (k * from * stride) as i32;
                        rs.mesh_surface_update_vertex_region(rid, 0, at(2, ls.vstride), &sv);
                        rs.mesh_surface_update_attribute_region(rid, 0, at(2, ls.astride), &sa);
                        rs.mesh_surface_update_vertex_region(rid, 1, at(6, lp.vstride), &pv);
                        rs.mesh_surface_update_attribute_region(rid, 1, at(6, lp.astride), &pa);
                        mesh.set_custom_aabb(aabb);
                    }
                    s.held = n;
                }
                _ => {
                    // Room for twice the points (the strip's extra vertex included), as many as a ribbon keeps at most.
                    s.cap = (n + 1).next_power_of_two().clamp(MIN_CAP, MAX_POINTS + 1);
                    let (strip_n, puff_n) =
                        if self.layout.is_some() { (2 * s.cap + 1, 6 * s.cap) } else { (2 * n, 6 * n) };
                    let sv: Vec<Vert> = (0..strip_n).map(|j| strip(t, j)).collect();
                    let pv: Vec<Vert> = (0..puff_n).map(|j| puff(t, j)).collect();
                    row.push(1);
                    row.push(&p3(&sv));
                    row.push(&p2(&sv, |v| v.uv));
                    row.push(&c4(&sv));
                    row.push(&p3(&pv));
                    row.push(&p2(&pv, |v| v.uv));
                    row.push(&p2(&pv, |v| v.uv2));
                    row.push(&c4(&pv));
                    row.push(s.aabb(from));
                    s.held = n;
                }
            }
            out.push(&row.to_variant());
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The kept bounds equal the points' own after every lay, through the oldest points' drops.
    #[test]
    fn bounds_follow_the_points() {
        let mut s = Slot::default();
        let mut now = 0.0;
        for k in 0..3000 {
            let f = f64::from(k);
            now += 0.05;
            s.trail.point(
                Vec3::new(40.0 * f, 300.0 * (f * 0.01).sin(), -20.0 * f + 5000.0 * (f * 0.003).cos()),
                now,
                true,
            );
            let n = s.trail.pts.len();
            let from = s.trail.taken().unwrap_or(n - 1);
            if n < 2 {
                continue;
            }
            let got = s.aabb(from);
            let (mut lo, mut hi) = (s.trail.pts[0], s.trail.pts[0]);
            for &p in &s.trail.pts {
                grow(&mut lo, &mut hi, p);
            }
            assert_eq!(got, Aabb::new(vector3(lo), vector3(hi - lo)), "lay {k}");
        }
    }
}
