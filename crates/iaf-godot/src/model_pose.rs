//! `IafModelPose`: a drawn aircraft's ramps and part poses (`iaf_flight::model_pose`, FUN_005a09c0) for
//! `shared/aircraft/aircraft_model.gd`: `update` once a frame with the levers, `poses` the angle and visibility of
//! every part in the model's order; the script turns the part nodes.

use crate::world::Keys;
use godot::prelude::*;
use iaf_flight::cockpit_cut::{CutBox, Xf, cut_surface};
use iaf_flight::model_pose::{Crew, ModelInput, ModelPose, RAMPS};

/// The input's keys (aircraft_model.gd `update`); the first `AI_KEYS` are the ones an AI jet's state gives
/// (ai_flights.gd `_place`), the rest only the player's.
const NAMES: [&str; 12] = [
    "stick_x",
    "stick_y",
    "rudder",
    "flaps",
    "gear_down",
    "brakes",
    "gear",
    "on_ground",
    "tef",
    "speed_brake_open",
    "hook",
    "bay_open",
];
const AI_KEYS: usize = 9;

#[derive(GodotClass)]
#[class(base = RefCounted)]
pub struct IafModelPose {
    pose: ModelPose,
    /// Per part, in the model's order: its id, its descriptor's `part_rules` sign and visibility (None: its own).
    parts: Vec<(i64, f64, Option<bool>)>,
    crew: Crew,
    keys: Keys<12>,
}

#[godot_api]
impl IRefCounted for IafModelPose {
    fn init(_base: Base<RefCounted>) -> Self {
        Self { pose: ModelPose::new(100, false), parts: Vec::new(), crew: Crew::default(), keys: Keys::new(NAMES) }
    }
}

#[godot_api]
impl IafModelPose {
    /// The model's type code, its start ramps (`on_ground`: FUN_005a5820's ground start) and its parts: ids, signs,
    /// visibility overrides (-1 none, 0 hidden, 1 shown).
    #[func]
    fn setup(
        &mut self,
        type_code: i64,
        on_ground: bool,
        ids: PackedInt32Array,
        signs: PackedFloat64Array,
        shown: PackedInt32Array,
    ) {
        self.pose = ModelPose::new(type_code, on_ground);
        self.parts = ids
            .as_slice()
            .iter()
            .zip(signs.as_slice())
            .zip(shown.as_slice())
            .map(|((&id, &s), &v)| (i64::from(id), s, (v >= 0).then_some(v > 0)))
            .collect();
    }

    /// One frame's levers (`input` as aircraft_model.gd `update` takes it; `ai`: only an AI jet's keys are read, the
    /// rest as not given). Returns the gear ramp.
    #[func]
    fn update(&mut self, input: VarDictionary, delta: f64, ai: bool) -> f64 {
        let k = &self.keys;
        let n = if ai { AI_KEYS } else { NAMES.len() };
        let opt = |i: usize| (i < n).then(|| k.get(&input, i)).filter(|v| !v.is_nil());
        let f = |i: usize| opt(i).map(|v| num(&v));
        let b = |i: usize| opt(i).map(|v| v.booleanize());
        let i = ModelInput {
            stick_x: f(0).unwrap_or(0.0),
            stick_y: f(1).unwrap_or(0.0),
            rudder: f(2).unwrap_or(0.0),
            flaps: f(3).unwrap_or(0.0),
            gear_down: b(4),
            brakes: b(5).unwrap_or(false),
            gear: f(6),
            on_ground: b(7).unwrap_or(false),
            tef: f(8),
            speed_brake_open: f(9),
            hook: b(10).unwrap_or(false),
            bay_open: b(11).unwrap_or(false),
        };
        self.pose.update(&i, delta);
        self.pose.ramps[1]
    }

    /// The crew's fields as aircraft_model.gd has them (`canopy_angle` = canopy_open × canopy_up), for the poses.
    #[func]
    fn set_crew(
        &mut self,
        crew_visible: bool,
        ejected: bool,
        canopy_gone: bool,
        canopy_angle: f64,
        chute_angle: f64,
        chute_state: i64,
    ) {
        self.crew = Crew { visible: crew_visible, ejected, canopy_gone, canopy_angle, chute_angle, chute_state };
    }

    /// Part `id`'s [angle, visible] from the current ramps and crew (FUN_005a09c0; no `part_rules`).
    #[func]
    fn part_pose(&mut self, id: i64) -> VarArray {
        let (a, v) = self.pose.part_pose(id, &self.crew);
        varray![a, v]
    }

    /// Each part's [angle, visible (0 / 1)] in the setup's order, its `part_rules` applied.
    #[func]
    fn poses(&mut self) -> PackedFloat64Array {
        let mut out = PackedFloat64Array::new();
        for &(id, sign, shown) in &self.parts {
            let (a, v) = self.pose.part_pose(id, &self.crew);
            out.push(a * sign);
            out.push(f64::from(u8::from(shown.unwrap_or(v))));
        }
        out
    }

    /// One surface of the own jet's exterior cut for its cockpit view (`iaf_flight::cockpit_cut`, aircraft_model.gd
    /// `cockpit_cut`): `xf` moves it into the scene's frame, `cut` is [eye, lo, hi] (the box about the eye whose
    /// triangles go), `indices` empty for an unindexed surface. Returns [vertices, kept indices, normals, tangents]
    /// (empty normals / tangents when given none).
    #[func]
    fn cut_surface(
        xf: Transform3D,
        vertices: PackedVector3Array,
        indices: PackedInt32Array,
        normals: PackedVector3Array,
        tangents: PackedFloat32Array,
        cut: PackedVector3Array,
    ) -> VarArray {
        let r = xf.basis.rows;
        let a = |v: Vector3| [v.x, v.y, v.z];
        let x = Xf { basis: [0, 1, 2].map(|c| [0, 1, 2].map(|i| a(r[i])[c])), origin: a(xf.origin) };
        let c = cut.as_slice();
        if c.len() < 3 {
            let none = PackedInt32Array::new();
            return varray![&vertices, &none, &normals, &tangents];
        }
        let b = CutBox { eye: a(c[0]), lo: a(c[1]), hi: a(c[2]) };
        let v: Vec<[f32; 3]> = vertices.as_slice().iter().map(|&p| a(p)).collect();
        let n: Vec<[f32; 3]> = normals.as_slice().iter().map(|&p| a(p)).collect();
        let s = cut_surface(&x, &v, indices.as_slice(), &n, tangents.as_slice(), &b);
        let v3 = |p: &Vec<[f32; 3]>| p.iter().map(|q| Vector3::new(q[0], q[1], q[2])).collect::<PackedVector3Array>();
        varray![
            &v3(&s.vertices),
            &s.indices.iter().copied().collect::<PackedInt32Array>(),
            &v3(&s.normals),
            &s.tangents.iter().copied().collect::<PackedFloat32Array>()
        ]
    }

    /// Every ramp at its target at once.
    #[func]
    fn settle(&mut self) {
        self.pose.settle();
    }

    /// The ramps by name (rad).
    #[func]
    fn ramps(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        for (name, v) in RAMPS.iter().zip(self.pose.ramps) {
            d.set(*name, v);
        }
        d
    }

    /// One ramp by its index in `ramps` (0 flaps, 1 gear, … 9 bay).
    #[func]
    fn ramp(&self, i: i64) -> f64 {
        usize::try_from(i).ok().and_then(|i| self.pose.ramps.get(i).copied()).unwrap_or(0.0)
    }
}

fn num(v: &Variant) -> f64 {
    v.try_to::<f64>()
        .ok()
        .or_else(|| v.try_to::<i64>().ok().map(|i| i as f64))
        .or_else(|| v.try_to::<bool>().ok().map(|b| if b { 1.0 } else { 0.0 }))
        .unwrap_or(0.0)
}
