//! `IafEntities`: the mission's units as the weapons and the radar see them, kept in Rust (modern-iaf/docs/
//! campaign-plan.md §16.6). `shared/weapons/player_weapons.gd` `_units` refreshes it once an update; the radar reads
//! it directly (`IafRadar.set_input_store`), so no one reads every entity's record twice a frame.
//!
//! What only changes with the runtime's `unit_serial` (or the number of entities) is read from the records then: the
//! key, class, collision radius, type, radar cross-section, half span, player flag, pilot. Each refresh reads
//! only what moves or can go: the node, visible, state, side, world, alt, lift, vel, heading and jam.

use crate::world::{Keys, rcs, vec3};
use godot::prelude::*;
use iaf_avionics::radar::Unit;

/// One entity: its record, what is kept between serials, and its unit as of the last refresh.
struct Rec {
    ent: VarDictionary,
    key: Variant,
    side: i64,
    player: bool,
    pilot: Variant,
    half_span: Option<f64>,
    /// Shown this refresh (the weapons' filter: a live node, visible, not exploded).
    shown: bool,
    vel: Variant,
    afterburner: bool,
    unit: Unit,
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafEntities {
    recs: Vec<Rec>,
    /// (unit_serial, entities' count) of the last full read; None: never read.
    serial: Option<(i64, i64)>,
    /// The player's side; None: no player entity (sides 2 / 3 are hostile).
    own_side: Option<i64>,
}

/// The records' keys (`K` indexes).
const NAMES: [&str; 17] = [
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
];

impl IafEntities {
    /// The shown units as the radar takes them, in the records' order.
    pub fn radar_units(&self) -> Vec<Unit> {
        self.recs.iter().filter(|r| r.shown).map(|r| r.unit.clone()).collect()
    }
}

#[godot_api]
impl IafEntities {
    /// Reads `entities` (the runtime's records by key) as of now: everything when `serial` (the runtime's
    /// `unit_serial`) or the count changed since the last call, else only what moves. `player` is the player's
    /// entity ({}: none); `half_span_of(ent, node)` gives the half span of an entity without its own `half_span`.
    #[func]
    fn refresh(&mut self, serial: i64, entities: VarDictionary, player: VarDictionary, half_span_of: Callable) {
        let k = Keys::new(NAMES);
        let num = |v: Variant| v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64));
        let now = (serial, entities.len() as i64);
        if self.serial != Some(now) {
            self.serial = Some(now);
            self.recs = entities
                .iter_shared()
                .filter_map(|(_, v)| v.try_to::<VarDictionary>().ok())
                .map(|e| {
                    let unit = Unit {
                        key: k.get(&e, 10).try_to::<GString>().unwrap_or_default().to_string(),
                        class: k.num(&e, 12).map_or(-1, |x| x as i64),
                        coll_radius: k.num(&e, 13).unwrap_or_default(),
                        type_code: k.num(&e, 15).map_or(-1, |x| x as i64),
                        rcs: rcs(&e, "rcs"),
                        ..Unit::default()
                    };
                    Rec {
                        key: k.get(&e, 10),
                        side: k.get(&e, 8).try_to::<i64>().unwrap_or(0),
                        player: k.get(&e, 0).try_to().unwrap_or(false),
                        pilot: k.get(&e, 4),
                        half_span: k.num(&e, 9),
                        shown: false,
                        vel: Variant::nil(),
                        afterburner: false,
                        unit,
                        ent: e,
                    }
                })
                .collect();
        }
        // The sides are read each time: a test (or a script) may turn a unit into a friend.
        self.own_side = (!player.is_empty()).then(|| k.get(&player, 8).try_to::<i64>().unwrap_or(0));
        let own_side = self.own_side;
        for r in &mut self.recs {
            let e = &r.ent;
            // A freed node is null too (booleanize), as GDScript's `== null` took it.
            r.shown = !r.player
                && k.get(e, 1).booleanize()
                && k.get(e, 2).try_to().unwrap_or(false)
                && k.num(e, 3) != Some(5.0);
            if !r.shown {
                continue;
            }
            if r.half_span.is_none() {
                // gun_rounds.gd half_span_of: from the model, kept in the record (so asked once).
                r.half_span = num(half_span_of.call(&[e.to_variant(), k.get(e, 1)]));
            }
            r.afterburner = !r.pilot.is_nil() && {
                let st = r.pilot.call("state", &[]).try_to::<VarDictionary>().unwrap_or_default();
                st.get("afterburner").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0) > 0
            };
            r.side = k.get(e, 8).try_to::<i64>().unwrap_or(0);
            let w: Vector3 = k.get(e, 5).try_to().unwrap_or_default();
            let alt = num(k.get(e, 6)).unwrap_or(f64::from(w.z)) + num(k.get(e, 7)).unwrap_or(0.0);
            r.vel = k.get(e, 11);
            let u = &mut r.unit;
            u.pos = vec3(Vector3::new(w.x, w.y, alt as f32));
            u.vel = vec3(r.vel.try_to().unwrap_or_default());
            // Ints and floats either way, as GDScript's int() / float() took them.
            u.state = k.num(e, 3).map_or(1, |x| x as i64);
            u.heading = k.num(e, 14).unwrap_or_default();
            u.jam = k.num(e, 16).unwrap_or(0.0);
            u.hostile = match own_side {
                Some(s) => r.side != s,
                None => matches!(r.side, 2 | 3),
            };
        }
    }

    /// The weapons' unit list (player_weapons.gd `_units`) as of the last refresh: every shown entity other than the
    /// player as {key, pos (world: its position at the altitude it stands, with its lift), vel, afterburner (an AI
    /// jet's FM afterburner stage > 0), ent, hostile, half_span}, in the records' order. Fresh records each call.
    #[func]
    fn units(&self) -> VarArray {
        let k = Keys::new(["key", "pos", "vel", "afterburner", "ent", "hostile", "half_span"]);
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
            out.push(&u.to_variant());
        }
        out
    }
}
