//! `IafEntities`: the mission's units as the weapons, the radar, the RWR and I-mode see them, kept in Rust
//! (modern-iaf/docs/campaign-plan.md §16.6). The mission runtime owns it (`mission_runtime.gd` `store`).
//!
//! Every record is read whole only when the runtime's `unit_serial` or the number of entities changes: the key,
//! class, collision radius, type, radar cross-section, half span, player flag, pilot, node, visible, state, side, size,
//! and the place (world, alt, lift, vel, heading, jam). Between those reads the writers push each unit's place
//! (`moved`: drones, convoys, sites, the Eitam, the tanker, paths, falls; `IafBallistic.step_all` from Rust), so a
//! refresh reads no record but the player's side. The AI jets push their afterburner and jammer too (`flown`).

use crate::world::{Keys, rcs, vec3};
use godot::prelude::*;
use iaf_avionics::radar::Unit;
use iaf_avionics::rwr::Emitter;
use std::collections::HashMap;

/// One entity: its record, what is kept between serials, and its unit as last read or pushed.
struct Rec {
    ent: VarDictionary,
    key: Variant,
    side: i64,
    player: bool,
    half_span: Option<f64>,
    /// Shown (the weapons' filter: a live node, visible, not exploded).
    shown: bool,
    vel: Variant,
    afterburner: bool,
    /// Its place as the runtime's `_world_of` takes it: world, the altitude it stands at (None: world's z), its lift.
    world: Vector3,
    alt: Option<f64>,
    lift: f64,
    /// The RWR's type (`type_code`, 0 absent: player_weapons.gd `_rwr_unit`) and I-mode's radius (`size`).
    rwr_type: i64,
    size: f64,
    node: Variant,
    unit: Unit,
}

impl Rec {
    /// The unit's position from its place, as `_world_of` (the altitude plus the lift, in GDScript's float math).
    fn place(&mut self) {
        let alt = self.alt.unwrap_or(f64::from(self.world.z)) + self.lift;
        self.unit.pos = vec3(Vector3::new(self.world.x, self.world.y, alt as f32));
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafEntities {
    recs: Vec<Rec>,
    by_key: HashMap<String, usize>,
    /// (unit_serial, entities' count) of the last full read; None: never read.
    serial: Option<(i64, i64)>,
    /// The player's side; None: no player entity (sides 2 / 3 are hostile).
    own_side: Option<i64>,
    /// The mission runtime (`attach`): readers between refreshes (the RWR, I-mode) catch up with its serial.
    runtime: Option<Gd<Object>>,
}

/// The records' keys (`K` indexes).
const NAMES: [&str; 19] = [
    "player",
    "node",
    "visible",
    "state",
    "pilot",
    "world",
    "alt",
    "lift",
    "side",
    "half_span",
    "key",
    "vel",
    "klass",
    "coll_radius",
    "heading",
    "type_code",
    "jam",
    "size",
    "rcs",
];

/// An AI jet's FM afterburner stage > 0 (`pilot.state()`, or the state itself), false for units without one.
fn afterburner(pilot_or_state: &Variant) -> bool {
    let st = match pilot_or_state.try_to::<VarDictionary>() {
        Ok(st) => st,
        Err(_) if pilot_or_state.is_nil() => return false,
        Err(_) => pilot_or_state.call("state", &[]).try_to::<VarDictionary>().unwrap_or_default(),
    };
    st.get("afterburner").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0) > 0
}

fn number(v: &Variant) -> Option<f64> {
    v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64))
}

impl IafEntities {
    /// The shown units as the radar takes them, in the records' order.
    pub fn radar_units(&self) -> Vec<Unit> {
        self.recs.iter().filter(|r| r.shown).map(|r| r.unit.clone()).collect()
    }

    /// Every record read whole, when `serial` or the count changed since the last read.
    fn read(&mut self, serial: i64, entities: &VarDictionary) {
        let now = (serial, entities.len() as i64);
        if self.serial == Some(now) {
            return;
        }
        self.serial = Some(now);
        let k = Keys::new(NAMES);
        self.recs = entities
            .iter_shared()
            .filter_map(|(_, v)| v.try_to::<VarDictionary>().ok())
            .map(|e| {
                let node = k.get(&e, 1);
                let state = k.num(&e, 3);
                let player = k.get(&e, 0).try_to().unwrap_or(false);
                let vel = k.get(&e, 11);
                let unit = Unit {
                    key: k.get(&e, 10).try_to::<GString>().unwrap_or_default().to_string(),
                    class: k.num(&e, 12).map_or(-1, |x| x as i64),
                    coll_radius: k.num(&e, 13).unwrap_or_default(),
                    type_code: k.num(&e, 15).map_or(-1, |x| x as i64),
                    rcs: rcs(&e, NAMES[18]),
                    // Ints and floats either way, as GDScript's int() / float() took them.
                    state: state.map_or(1, |x| x as i64),
                    heading: k.num(&e, 14).unwrap_or_default(),
                    jam: k.num(&e, 16).unwrap_or(0.0),
                    vel: vec3(vel.try_to().unwrap_or_default()),
                    ..Unit::default()
                };
                let mut r = Rec {
                    key: k.get(&e, 10),
                    side: k.get(&e, 8).try_to::<i64>().unwrap_or(0),
                    player,
                    half_span: k.num(&e, 9),
                    // A freed node is null too (booleanize), as GDScript's `== null` took it.
                    shown: !player && node.booleanize() && k.get(&e, 2).try_to().unwrap_or(false) && state != Some(5.0),
                    afterburner: afterburner(&k.get(&e, 4)),
                    vel,
                    world: k.get(&e, 5).try_to().unwrap_or_default(),
                    alt: k.num(&e, 6),
                    lift: k.num(&e, 7).unwrap_or(0.0),
                    rwr_type: k.num(&e, 15).map_or(0, |x| x as i64),
                    size: k.num(&e, 17).unwrap_or(0.0),
                    node,
                    unit,
                    ent: e,
                };
                r.place();
                r
            })
            .collect();
        self.by_key = self.recs.iter().enumerate().map(|(i, r)| (r.unit.key.clone(), i)).collect();
    }

    /// Catches up with the attached runtime's serial and entities (nothing when unattached or freed).
    pub fn sync(&mut self) {
        let Some(rt) = self.runtime.as_ref().filter(|r| r.is_instance_valid()) else { return };
        let serial = rt.get("unit_serial").try_to::<i64>().unwrap_or(0);
        let Ok(entities) = rt.get("entities").try_to::<VarDictionary>() else { return };
        self.read(serial, &entities);
    }

    /// A writer's push: `key`'s world, altitude (None: the world's z), velocity and heading. A key not yet read (a
    /// unit added since) is skipped: the next read takes its record.
    pub fn set_place(&mut self, key: &str, world: Vector3, alt: Option<f64>, vel: Variant, heading: f64) {
        let Some(&i) = self.by_key.get(key) else { return };
        let r = &mut self.recs[i];
        r.world = world;
        r.alt = alt;
        r.unit.vel = vec3(vel.try_to().unwrap_or_default());
        r.vel = vel;
        r.unit.heading = heading;
        r.place();
    }

    /// The RWR's emitter `key` (player_weapons.gd `_rwr_unit`): Some(None) gone, None the player's own entity (its
    /// place is the jet's: the caller's lookup answers).
    pub fn emitter(&self, key: &str) -> Option<Option<Emitter>> {
        let Some(&i) = self.by_key.get(key) else { return Some(None) };
        let r = &self.recs[i];
        (!r.player).then_some(Some(Emitter {
            pos: r.unit.pos,
            class: r.unit.class,
            type_code: r.rwr_type,
            state: r.unit.state,
        }))
    }
}

#[godot_api]
impl IafEntities {
    /// The runtime whose `entities` and `unit_serial` the store follows (mission_runtime.gd).
    #[func]
    fn attach(&mut self, runtime: Gd<Object>) {
        self.runtime = Some(runtime);
    }

    /// Brings the store up to `entities` (the runtime's records by key) for this update: every record read when
    /// `serial` (the runtime's `unit_serial`) or the count changed since the last read. `player` is the player's
    /// entity ({}: none); `half_span_of(ent, node)` gives the half span of an entity without its own `half_span`.
    /// Read each time: only the player's side.
    #[func]
    fn refresh(&mut self, serial: i64, entities: VarDictionary, player: VarDictionary, half_span_of: Callable) {
        self.read(serial, &entities);
        self.own_side = (!player.is_empty()).then(|| player.get_or_nil("side").try_to::<i64>().unwrap_or(0));
        let own_side = self.own_side;
        for r in self.recs.iter_mut().filter(|r| r.shown) {
            if r.half_span.is_none() {
                // gun_rounds.gd half_span_of: from the model, kept in the record (so asked once).
                r.half_span = number(&half_span_of.call(&[r.ent.to_variant(), r.node.clone()]));
            }
            r.unit.hostile = match own_side {
                Some(s) => r.side != s,
                None => matches!(r.side, 2 | 3),
            };
        }
    }

    /// A writer's push (mission_runtime.gd `moved`): unit `key`'s world, `alt` (its record's, nil absent), `vel`
    /// (its record's) and heading.
    #[func]
    fn moved(&mut self, key: GString, world: Vector3, alt: Variant, vel: Variant, heading: f64) {
        self.set_place(&key.to_string(), world, number(&alt), vel, heading);
    }

    /// An AI jet's push (ai_flights.gd `_pushed`): its flight model's `state` (the afterburner stage) and its
    /// jammer's share `jam`.
    #[func]
    fn flown(&mut self, key: GString, state: VarDictionary, jam: f64) {
        let Some(&i) = self.by_key.get(&key.to_string()) else { return };
        let r = &mut self.recs[i];
        r.afterburner = afterburner(&state.to_variant());
        r.unit.jam = jam;
    }

    /// The weapons' unit list (player_weapons.gd `_units`) as of the last refresh: every shown entity other than the
    /// player as {key, pos (world: its position at the altitude it stands, with its lift), vel, afterburner (an AI
    /// jet's FM afterburner stage > 0), ent, hostile, half_span, klass}, in the records' order. Fresh records each
    /// call.
    #[func]
    fn units(&self) -> VarArray {
        let k = Keys::new(["key", "pos", "vel", "afterburner", "ent", "hostile", "half_span", "klass"]);
        let mut out = VarArray::new();
        for r in self.recs.iter().filter(|r| r.shown) {
            let mut u = VarDictionary::new();
            u.set(&k.0[0], &r.key);
            u.set(&k.0[1], &crate::world::vector3(r.unit.pos).to_variant());
            u.set(&k.0[2], &r.vel);
            u.set(&k.0[3], &r.afterburner.to_variant());
            u.set(&k.0[4], &r.ent.to_variant());
            u.set(&k.0[5], &r.unit.hostile.to_variant());
            u.set(&k.0[6], &r.half_span.unwrap_or(0.0).to_variant());
            u.set(&k.0[7], &r.unit.class.to_variant());
            out.push(&u.to_variant());
        }
        out
    }

    /// The RWR's emitter `key` as player_weapons.gd `_rwr_unit` gives it: {pos, klass, type, state}, {} gone,
    /// {player: true} the player's own (IAF_ENT_CHECK compares the two).
    #[func]
    fn emitter_of(&mut self, key: GString) -> VarDictionary {
        self.sync();
        match self.emitter(&key.to_string()) {
            None => vdict! { "player" => true },
            Some(None) => VarDictionary::new(),
            Some(Some(e)) => vdict! {
                "pos" => crate::world::vector3(e.pos), "klass" => e.class, "type" => e.type_code, "state" => e.state,
            },
        }
    }

    /// I-mode's aircraft (terrain_view.gd `_imode_update`, FUN_0045c530): every entity but the player's of class 1,
    /// 2, 3 or 0x1c not exploded, as {node, radius (its size), side}, in the records' order; the caller keeps those
    /// drawn.
    #[func]
    fn aircraft(&mut self) -> VarArray {
        self.sync();
        let mut out = VarArray::new();
        let shown = |r: &&Rec| !r.player && matches!(r.unit.class, 1 | 2 | 3 | 0x1c) && r.unit.state != 5;
        for r in self.recs.iter().filter(shown) {
            out.push(&vdict! { "node" => &r.node, "radius" => r.size, "side" => r.side }.to_variant());
        }
        out
    }
}
