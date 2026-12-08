//! The AI units' per-frame combat rules for `shared/ai/combat.gd` and `shared/ai/ai_flights.gd`: `IafCombat.scan`
//! the unit sensor (`iaf_ai::combat::scan`, FUN_004af300), `IafCombat.threat` an AI jet's threat
//! (`iaf_ai::combat::threat`), `IafAaPick` an enemy jet's missile pick (`iaf_ai::fighter::pick_aa`) with its
//! pylons' motions read once.

use crate::missile::chase_motion;
use crate::world::{Keys, get, num, terrain, vec3};
use godot::prelude::*;
use iaf_ai::combat::{self, Seen, Sensor};
use iaf_ai::fighter::{AaStation, pick_aa};
use iaf_avionics::missile::{ChaseMotion, Kinematics, Launcher};

fn arr(v: Vector3) -> [f32; 3] {
    [v.x, v.y, v.z]
}

fn vector(a: [f32; 3]) -> Vector3 {
    Vector3::new(a[0], a[1], a[2])
}

/// The line-of-sight raise at both ends (combat.gd LOS_RAISE, m).
const LOS_RAISE: f32 = 1.5;
/// The air (0x1c, 3, 2, 1) and ground unit classes a sensor sees (combat.gd AIR, GROUND).
const CLASSES: [i64; 15] = [0x1c, 3, 2, 1, 10, 8, 9, 0xb, 0xd, 0x1d, 0x1e, 5, 6, 0xf, 0x10];
/// The records' keys (`K` indexes).
const NAMES: [&str; 9] = ["key", "state", "side", "klass", "player", "node", "world", "alt", "lift"];

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafCombat {}

#[godot_api]
impl IafCombat {
    /// The sensor scan (combat.gd `_scan`): of `entities` (the runtime's records by key), the units other than `me`
    /// alive (state < 4), not of its side, of an air or ground class, drawn (a node) or the player, in range with
    /// terrain line of sight (`ground`, both ends raised). `sensor`: {at (me's world position), range (m), slots,
    /// player_at (the player's world position), player_quiet (seen only within 0.7 of the range), player_any_range}.
    /// The best as [{ent, score}], best first; equal scores in the records' order.
    #[func]
    fn scan(entities: VarDictionary, me: VarDictionary, sensor: VarDictionary, ground: Callable) -> VarArray {
        let k = Keys::new(NAMES);
        let my_side = k.get(&me, 2);
        let my_key = k.get(&me, 0);
        let player_at: Vector3 = get(&sensor, "player_at").unwrap_or_default();
        let mut ents = Vec::new();
        let mut seen = Vec::new();
        for (_, v) in entities.iter_shared() {
            let Ok(e) = v.try_to::<VarDictionary>() else { continue };
            let player = k.get(&e, 4).booleanize();
            let class = k.num(&e, 3).map_or(-1, |c| c as i64);
            if k.get(&e, 0) == my_key
                || k.num(&e, 1).unwrap_or(0.0) >= 4.0
                || k.get(&e, 2) == my_side
                || !CLASSES.contains(&class)
                || (!player && !k.get(&e, 5).booleanize())
            {
                continue;
            }
            // mission_runtime.gd _world_of: the player's own position, else the record's at its altitude and lift.
            let pos = if player {
                player_at
            } else {
                let w: Vector3 = k.get(&e, 6).try_to().unwrap_or_default();
                let z = k.num(&e, 7).unwrap_or(f64::from(w.z)) + k.num(&e, 8).unwrap_or(0.0);
                Vector3::new(w.x, w.y, z as f32)
            };
            seen.push(Seen { pos: arr(pos), player });
            ents.push(e);
        }
        let s = Sensor {
            at: arr(get(&sensor, "at").unwrap_or_default()),
            range: num(&sensor, "range").unwrap_or(0.0),
            player_quiet: get(&sensor, "player_quiet").unwrap_or(false),
            player_any_range: get(&sensor, "player_any_range").unwrap_or(false),
            slots: num(&sensor, "slots").map_or(0, |n| n as usize),
        };
        let ground = terrain(Some(ground));
        let raise = Vector3::new(0.0, 0.0, LOS_RAISE);
        let los = |a: [f32; 3], b: [f32; 3]| {
            iaf_avionics::radar::line_of_sight(vec3(vector(a) + raise), vec3(vector(b) + raise), &ground)
        };
        let mut out = VarArray::new();
        for (i, score) in combat::scan(&seen, &s, los) {
            let mut c = VarDictionary::new();
            c.set("ent", &ents[i]);
            c.set("score", score);
            out.push(&c.to_variant());
        }
        out
    }

    /// The nearest threat of a jet at `me` (ai_flights.gd `_threat_of`): of the missiles flying at it (their positions
    /// and velocities; `ir`: 1 for an infrared one) the nearest, else of the hostile radars locked on
    /// it (`locks`: their positions; `air`: 1 from the air) the nearest; [kind (0 none, 1 air lock, 2 ground lock,
    /// 3 radar missile, 4 infrared missile), world position, world velocity].
    #[func]
    fn threat(
        me: Vector3,
        positions: PackedVector3Array,
        velocities: PackedVector3Array,
        ir: PackedByteArray,
        locks: PackedVector3Array,
        air: PackedByteArray,
    ) -> VarArray {
        let m: Vec<_> = positions
            .as_slice()
            .iter()
            .zip(velocities.as_slice())
            .zip(ir.as_slice())
            .map(|((&p, &v), &i)| (arr(p), arr(v), i != 0))
            .collect();
        let l: Vec<_> = locks.as_slice().iter().zip(air.as_slice()).map(|(&p, &a)| (arr(p), a != 0)).collect();
        let t = combat::threat(arr(me), &m, &l);
        varray![t.kind, vector(t.pos), vector(t.vel)]
    }
}

/// An enemy jet's air-to-air pick (ai_flights.gd `_pick_aa`): its pylons' motions are read once (`set_stations`), and
/// each envelope is worked out once a pick for pylons with the same record.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafAaPick {
    motions: Vec<ChaseMotion>,
    /// Per pylon: its weapon type and its motion's index.
    stations: Vec<(i64, usize)>,
}

#[godot_api]
impl IafAaPick {
    /// The pylons: `kinds` their weapon types, `motion` the index in `motions` (weapons.ibx motion records, as
    /// player_weapons.gd `_motion` gives them) of each.
    #[func]
    fn set_stations(&mut self, kinds: PackedInt32Array, motion: PackedInt32Array, motions: VarArray) {
        self.motions = motions
            .iter_shared()
            .map(|m| chase_motion(&m.try_to::<VarDictionary>().unwrap_or_default(), false))
            .collect();
        self.stations = kinds
            .as_slice()
            .iter()
            .zip(motion.as_slice())
            .map(|(&k, &m)| (i64::from(k), usize::try_from(m).unwrap_or(0)))
            .collect();
    }

    /// The missile to shoot from a launcher at `pos` (nose `fwd`, velocity `vel`, world) at a target at `t_pos`
    /// (velocity `t_vel`) with `counts` stores left per pylon: [pylon (-1 none), max, min (m), infrared (0 / 1)].
    #[func]
    fn pick(
        &self,
        pos: Vector3,
        fwd: Vector3,
        vel: Vector3,
        t_pos: Vector3,
        t_vel: Vector3,
        counts: PackedInt32Array,
    ) -> PackedFloat64Array {
        let launcher = Launcher { pos: vec3(pos), vel: vec3(vel), fwd: vec3(fwd), up: Default::default() };
        let target = Kinematics { pos: vec3(t_pos), vel: vec3(t_vel) };
        let st: Vec<AaStation> = self
            .stations
            .iter()
            .zip(counts.as_slice())
            .map(|(&(kind, motion), &c)| AaStation { count: i64::from(c), kind, motion })
            .collect();
        let dist = combat::dist(arr(pos), arr(t_pos));
        let p = pick_aa(&st, dist, |m| {
            let z = self.motions.get(m).map(|mm| mm.dlz(&launcher, Some(&target)));
            z.map_or((0.0, 0.0), |z| (z.max, z.min))
        });
        let out = match p {
            Some(p) => [p.station as f64, p.max, p.min, f64::from(u8::from(p.ir))],
            None => [-1.0, 0.0, 0.0, 0.0],
        };
        PackedFloat64Array::from(&out[..])
    }
}
