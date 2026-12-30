//! `IafDamage`: the 1998 game's damage rules (`iaf_ai::damage`, docs/damage.md) for `shared/mission/damage_model.gd`
//! and the damage state machine in `mission_runtime.gd`. The CRT rand() draws stay in GDScript: `rand` is a Callable
//! that returns one (0..32767) per call.

use crate::world::num;
use godot::prelude::*;
use iaf_ai::{damage as dm, eject};

fn arr(v: Vector3) -> [f32; 3] {
    [v.x, v.y, v.z]
}

fn vector(a: [f32; 3]) -> Vector3 {
    Vector3::new(a[0], a[1], a[2])
}

fn flags(a: &VarArray) -> Vec<bool> {
    a.iter_shared().map(|v| v.booleanize()).collect()
}

fn draw(rand: &Callable) -> impl FnMut() -> i64 + '_ {
    move || rand.call(&[]).try_to::<i64>().unwrap_or(0)
}

/// fall_start's dictionary.
fn fall(m: &VarDictionary) -> dm::Fall {
    let v = |k: &str| arr(m.get(k).and_then(|v| v.try_to::<Vector3>().ok()).unwrap_or_default());
    dm::Fall {
        kind: num(m, "kind").unwrap_or(7.0) as i64,
        p0: v("p0"),
        a0: v("a0"),
        v0: v("v0"),
        t_end: num(m, "T").unwrap_or(0.1),
        s: num(m, "s").unwrap_or(0.0),
        timer: false,
        n: num(m, "n").unwrap_or(0.0) as i64,
        yaw_rate: num(m, "yaw_rate").unwrap_or(0.0),
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafDamage {}

#[godot_api]
impl IafDamage {
    /// FUN_004642f0's blast share on a target at `pos` of `size` (damage_model.gd `blast`).
    #[func]
    fn blast(pos: Vector3, size: f64, point: Vector3, power: f64, radius: f64) -> f64 {
        dm::blast(arr(pos), size, arr(point), power, radius)
    }

    /// The index of the one hardened unit a penetrator bursts inside, -1 none (mission_runtime.gd `area_damage`; ours,
    /// iaf_ai::damage::through_hit): the units' positions, blast sizes and hardness, the burst point, the penetration.
    #[func]
    fn through_hit(
        pos: PackedVector3Array,
        size: PackedFloat64Array,
        hard: PackedFloat64Array,
        point: Vector3,
        penetration_m: f64,
    ) -> i64 {
        let units: Vec<_> = pos
            .as_slice()
            .iter()
            .zip(size.as_slice())
            .zip(hard.as_slice())
            .map(|((p, s), h)| (arr(*p), *s, *h))
            .collect();
        dm::through_hit(&units, arr(point), penetration_m).map_or(-1, |i| i as i64)
    }

    /// The factor on a blast for a unit of `hardness_m` (mission_runtime.gd `area_damage`; iaf_ai::damage::hard_share).
    #[func]
    fn hard_share(hardness_m: f64, inside: bool) -> f64 {
        dm::hard_share(hardness_m, inside)
    }

    /// [new damage, destroyed] (damage_model.gd `add_damage`).
    #[func]
    fn add_damage(damage: f64, dmg: f64, strength: f64, enemy: bool, ai_level: i64, no_skill_scale: bool) -> VarArray {
        let (d, k) = dm::add_damage(damage, dmg, strength, enemy, ai_level, no_skill_scale);
        varray![d, k]
    }

    /// A hit's count (mission_runtime.gd `_hit`): [new damage, destroyed, counted].
    #[func]
    fn hit(old: f64, dmg: f64, strength: f64, enemy: bool, ai_level: i64, no_skill_scale: bool) -> VarArray {
        let (d, k, c) = dm::hit(old, dmg, strength, enemy, ai_level, no_skill_scale);
        varray![d, k, c]
    }

    #[func]
    fn friendly_voice(target_flying: bool, partner_flying: bool) -> GString {
        GString::from(dm::friendly_voice(target_flying, partner_flying))
    }

    /// The friendly-hit call's gate (mission_runtime.gd `_friendly_hit`).
    #[func]
    fn friendly_call_due(by_player: bool, on_player: bool, same_side: bool, klass: i64, now: f64, t0: f64) -> bool {
        dm::friendly_call_due(by_player, on_player, same_side, klass, now, t0)
    }

    #[func]
    fn level_for(damage: f64) -> i64 {
        dm::level_for(damage)
    }

    /// FUN_004a8ae0's level change (mission_runtime.gd `_set_damage`): [requested, state, store the damage (0 / 1),
    /// the state entered now (0 none)].
    #[func]
    fn transition(state: i64, requested: i64, damage: f64, level: i64) -> PackedInt64Array {
        let t = dm::transition(state, requested, damage, level);
        [t.requested, t.state, i64::from(t.store), t.entered].into_iter().collect()
    }

    /// FUN_004a9c60 (mission_runtime.gd `_damaged_alive`): [the hit reaction runs, the damage smoke starts].
    #[func]
    fn alive_reaction(klass: i64, damage: f64, smoke_timer: bool, state: i64) -> VarArray {
        let (r, s) = dm::alive_reaction(klass, damage, smoke_timer, state);
        varray![r, s]
    }

    #[func]
    fn system_allowed(n: i64, flags_: VarArray, twin: bool, player: bool, ecm: bool, cut_out: bool) -> bool {
        dm::system_allowed(n, &flags(&flags_), twin, player, ecm, cut_out)
    }

    /// FUN_0045cd80: [code, cut_out] (damage_model.gd `pick_system`).
    #[func]
    fn pick_system(
        damage: f64,
        flags_: VarArray,
        twin: bool,
        player: bool,
        ecm: bool,
        cut_out: bool,
        rand: Callable,
    ) -> VarArray {
        let (n, c) = dm::pick_system(damage, &flags(&flags_), twin, player, ecm, cut_out, &mut draw(&rand));
        varray![n, c]
    }

    #[func]
    fn mover_kind(klass: i64) -> i64 {
        dm::mover_kind(klass)
    }

    /// FUN_004971ae (damage_model.gd `fall_start`): {kind, p0, a0, v0, t, T, s, timer, n, yaw_rate}.
    #[func]
    fn fall_start(
        klass: i64,
        pos: Vector3,
        angles: Vector3,
        vel: Vector3,
        ground: f64,
        rand: Callable,
    ) -> VarDictionary {
        let m = dm::fall_start(klass, arr(pos), arr(angles), arr(vel), ground, &mut draw(&rand));
        vdict! {
            "kind" => m.kind, "p0" => vector(m.p0), "a0" => vector(m.a0), "v0" => vector(m.v0), "t" => 0.0,
            "T" => m.t_end, "s" => m.s, "timer" => m.timer, "n" => m.n, "yaw_rate" => m.yaw_rate,
        }
    }

    /// FUN_00497b7c (damage_model.gd `fall_at`): [position, attitude] `tau` s into the fall `m` (fall_start's).
    #[func]
    fn fall_at(m: VarDictionary, tau: f64, keep_heading: bool) -> VarArray {
        let (p, a) = dm::fall_at(&fall(&m), tau, keep_heading);
        varray![vector(p), vector(a)]
    }

    /// Modern IAF: whether the crew of a lost AI jet ejects (`iaf_ai::eject::ejects`; crew_ejections.gd). `loss`:
    /// {fall (fall_start's), keep_heading, seats, front_delay, ground, drone, shot}; `draw` 0..1.
    #[func]
    fn crew_ejects(loss: VarDictionary, draw: f64) -> bool {
        let flag = |k: &str| loss.get(k).is_some_and(|v| v.booleanize());
        let f = fall(&loss.get("fall").and_then(|v| v.try_to::<VarDictionary>().ok()).unwrap_or_default());
        let l = eject::Loss {
            fall: &f,
            keep_heading: flag("keep_heading"),
            seats: num(&loss, "seats").unwrap_or(0.0) as usize,
            front_delay: num(&loss, "front_delay").unwrap_or(0.0),
            ground: num(&loss, "ground").unwrap_or(0.0),
            drone: flag("drone"),
            shot: flag("shot"),
        };
        eject::ejects(&l, draw)
    }

    /// Where what left the falling jet `m` at `fire` is at `t`, world (`iaf_ai::eject::way`).
    #[func]
    fn crew_way(m: VarDictionary, keep_heading: bool, fire: f64, t: f64) -> Vector3 {
        vector(eject::way(&fall(&m), keep_heading, fire, t))
    }

    /// The ejection's times (s): [the pull after the loss, the first seat after the pull, a seat's rise to its
    /// parachute] (`iaf_ai::eject`).
    #[func]
    fn crew_times() -> Vector3 {
        vector([eject::PULL_S, eject::SEAT_S, eject::TOP_M / eject::RISE_MPS].map(|s| s as f32))
    }

    /// The bdb object's strength (damage_model.gd `strength_of`).
    #[func]
    fn strength_of(obj: VarDictionary) -> f64 {
        dm::strength_of(num(&obj, "0x56e").unwrap_or(0.0))
    }

    /// The bdb object's blast size (damage_model.gd `size_of`).
    #[func]
    fn size_of(obj: VarDictionary) -> f64 {
        dm::size_of(num(&obj, "0x564").unwrap_or(0.0), num(&obj, "0x5aa").unwrap_or(-1.0) as i64)
    }

    /// [group, mask], [] for none (damage_model.gd `collider`).
    #[func]
    fn collider(klass: i64, type_code: i64) -> VarArray {
        dm::collider(klass, type_code).map_or_else(VarArray::new, |[g, m]| varray![g, m])
    }
}
