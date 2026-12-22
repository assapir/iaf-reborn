//! `IafMissionRules`: the 1998 mission runtime's rules (`iaf_tools::mission_rules`, docs/mission-runtime.md) for
//! `shared/mission/mission_runtime.gd`. The mission's records stay Godot dictionaries: the rules read them here and
//! return the caller's own records (a spawned entity, a bdb object), or write into them in place (the wind, World scale
//! Real, a unit's damage fields), with the same keys, order and number types the script gave them.

use crate::bases::IafBases;
use godot::prelude::*;
use iaf_tools::mission_rules as mr;

/// GDScript's `int(v)`: an int as is, a float truncated, a bool 0 / 1; `def` for anything else.
fn int(v: &Variant, def: i64) -> i64 {
    v.try_to::<i64>()
        .ok()
        .or_else(|| v.try_to::<f64>().ok().map(|f| f as i64))
        .or_else(|| v.try_to::<bool>().ok().map(i64::from))
        .unwrap_or(def)
}

/// GDScript's `float(v)`.
fn float(v: &Variant, def: f64) -> f64 {
    v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64)).unwrap_or(def)
}

fn at(d: &VarDictionary, key: &str) -> Variant {
    d.get_or_nil(key)
}

fn int_of(d: &VarDictionary, key: &str, def: i64) -> i64 {
    d.get(key).map_or(def, |v| int(&v, def))
}

fn float_of(d: &VarDictionary, key: &str, def: f64) -> f64 {
    d.get(key).map_or(def, |v| float(&v, def))
}

/// `d.get(part, {}).get("items", [])`.
fn items(d: &VarDictionary, part: &str) -> VarArray {
    d.get(part)
        .and_then(|p| p.try_to::<VarDictionary>().ok())
        .and_then(|p| p.get("items"))
        .and_then(|i| i.try_to::<VarArray>().ok())
        .unwrap_or_default()
}

fn dicts(a: &VarArray) -> impl Iterator<Item = VarDictionary> + '_ {
    a.iter_shared().filter_map(|v| v.try_to::<VarDictionary>().ok())
}

fn spawned_map(mission: &VarDictionary, jet_picked: bool) -> VarDictionary {
    let mut out = VarDictionary::new();
    for e in dicts(&items(mission, "entities")) {
        let name = e.get("0x2bc").map_or_else(String::new, |v| v.stringify().to_string());
        if mr::spawned_row(int_of(&e, "0x14", 0), &name, jet_picked) {
            out.set(int_of(&e, "0x1e", -1), &e);
        }
    }
    out
}

/// The members' object ids of formation `f` (0x41a), the first `n`.
fn members(f: &VarDictionary, n: usize) -> Vec<i64> {
    let m = f.get("members").and_then(|m| m.try_to::<VarArray>().ok()).unwrap_or_default();
    dicts(&m).take(n).map(|m| int_of(&m, "0x41a", -1)).collect()
}

/// mission_runtime.gd `_list`: a script list by list index ("raw10").
fn list(obj: &Variant) -> VarDictionary {
    let mut out = VarDictionary::new();
    let items =
        obj.try_to::<VarDictionary>().ok().and_then(|o| o.get("items")).and_then(|i| i.try_to::<VarArray>().ok());
    for sc in dicts(&items.unwrap_or_default()) {
        out.set(int_of(&sc, "raw10", -1), &sc);
    }
    out
}

/// GDScript's `ent.key = v`: a new key is a StringName, an existing one keeps its own.
fn put(d: &mut VarDictionary, key: &str, v: impl ToGodot) {
    d.set(&StringName::from(key).to_variant(), &v.to_variant());
}

/// GDScript's `maxf`.
fn maxf(a: f64, b: f64) -> f64 {
    if a > b { a } else { b }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafMissionRules {}

#[godot_api]
impl IafMissionRules {
    /// mission_runtime.gd `spawned`: {id (0x1e): entity} of the rows the spawn creates; `jet_picked` = Settings.jet_id
    /// >= 0.
    #[func]
    fn spawned(mission: VarDictionary, jet_picked: bool) -> VarDictionary {
        spawned_map(&mission, jet_picked)
    }

    /// mission_runtime.gd `bdb_objects`: a bdb's Objects by id (0x1e).
    #[func]
    fn bdb_objects(bdb: VarDictionary) -> VarDictionary {
        let mut out = VarDictionary::new();
        for o in dicts(&items(&bdb, "objects")) {
            out.set(int(&at(&o, "0x1e"), 0), &o);
        }
        out
    }

    /// mission_runtime.gd `flight_slots`: {formation id: Arming slot k}.
    #[func]
    fn flight_slots(mission: VarDictionary, jet_picked: bool) -> VarDictionary {
        let objs = spawned_map(&mission, jet_picked);
        let fs: Vec<mr::Formation> = dicts(&items(&mission, "formations"))
            .map(|f| mr::Formation {
                id: int_of(&f, "0x1e", -1),
                number: int_of(&f, "0x3f2", 0),
                spawned_member: members(&f, 2).iter().any(|&id| objs.contains_key(id)),
            })
            .collect();
        let mut out = VarDictionary::new();
        for (id, k) in mr::flight_slots(&fs) {
            out.set(id, k);
        }
        out
    }

    /// mission_runtime.gd `player_flight`: {flight, entity} of the player's formation, {} for none.
    #[func]
    fn player_flight(mission: VarDictionary, wanted: i64, jet_picked: bool) -> VarDictionary {
        let by_id = spawned_map(&mission, jet_picked);
        let fs: Vec<VarDictionary> = dicts(&items(&mission, "formations")).collect();
        let leader = |f: &VarDictionary| -> Option<Variant> {
            let m = f.get("members").and_then(|m| m.try_to::<VarArray>().ok()).unwrap_or_default();
            let first = m.get(0)?.try_to::<VarDictionary>().ok()?;
            by_id.get(int_of(&first, "0x41a", -1))
        };
        let leads: Vec<mr::Lead> = fs
            .iter()
            .map(|f| mr::Lead {
                id: int_of(f, "0x1e", -1),
                number: int_of(f, "0x3f2", 0),
                has_leader: leader(f).is_some_and(|e| e.try_to::<VarDictionary>().is_ok_and(|e| !e.is_empty())),
            })
            .collect();
        match mr::player_flight(&leads, wanted) {
            Some((i, flight)) => vdict! {"flight" => flight, "entity" => &leader(&fs[i]).unwrap_or_default()},
            None => VarDictionary::new(),
        }
    }

    /// mission_runtime.gd `entity`: a unit's run-time record from its mission record `e`.
    #[func]
    fn entity(e: VarDictionary, key: GString, fi: i64, is_player: bool) -> VarDictionary {
        let ctl = int_of(&e, "0x320", 0) & 1 == 1;
        let lists: VarArray = varray![&list(&at(&e, "scripts0")), &list(&at(&e, "scripts1"))];
        let world = Vector3::new(
            float(&at(&e, "0x2e4"), 0.0) as f32,
            float(&at(&e, "0x2ee"), 0.0) as f32,
            float_of(&e, "0x2f8", 0.0) as f32,
        );
        let slots = e.get("slots").unwrap_or_else(|| VarArray::new().to_variant());
        let name = e.get("0x2bc").map_or_else(GString::new, |v| v.stringify());
        vdict! {
            "key" => &key,
            "name" => &name,
            "file" => fi,
            "id" => int(&at(&e, "0x1e"), 0),
            "world" => world,
            "role" => int_of(&e, "0x32a", 2),
            "mission_ctl" => ctl,
            "slots" => &slots,
            "watched" => int_of(&e, "0xac", -1),
            "sensor" => true,
            "alive_scenario" => true,
            "state" => 1,
            "visible" => true,
            "node" => &Variant::nil(),
            "player" => is_player,
            "lists" => &lists,
            "current" => &varray![-1, -1],
            "path" => &Variant::nil(),
            "type" => int_of(&e, "0x2c6", -1),
            "control" => if is_player { 3 } else if ctl { 2 } else { 1 },
            "side" => int_of(&e, "0x2d0", 0),
            "heading" => float_of(&e, "0x302", 0.0),
            "vel" => Vector3::ZERO,
            "fall" => &Variant::nil(),
            "combat" => true,
            "brain" => int_of(&e, "0x2da", -1),
            "armament" => &at(&e, "armament"),
            "known" => int_of(&e, "0x35c", 0) != 0,
            "base_scale" => float_of(&e, "base_scale", 1.0),
            "unit" => "",
            "hit_by" => &VarDictionary::new(),
            "hit_kind" => "",
        }
    }

    /// mission_runtime.gd `_init_damage`: the unit's damage fields from its bdb object `obj` (docs/damage.md).
    #[func]
    fn init_damage(mut ent: VarDictionary, obj: VarDictionary) {
        put(&mut ent, "klass", int_of(&obj, "0x5aa", -1));
        put(&mut ent, "unit", obj.get("0x514").map_or_else(GString::new, |v| v.stringify()));
        put(&mut ent, "type_code", int_of(&obj, "0x5b4", -1));
        put(&mut ent, "strength", iaf_ai::damage::strength_of(float_of(&obj, "0x56e", 0.0)));
        put(&mut ent, "size", iaf_ai::damage::size_of(float_of(&obj, "0x564", 0.0), int_of(&obj, "0x5aa", -1)));
        put(&mut ent, "damageable", true);
        put(&mut ent, "collidable", int_of(&obj, "0x58c", 0) != 0);
        if let Some(r) = obj.get("radar_km") {
            put(&mut ent, "radar_km", float(&r, 0.0));
        }
        // Ours: a hardened target's protection in metres of reinforced concrete (iaf_ai::damage::hard_share).
        if let Some(h) = obj.get("hardness_m") {
            put(&mut ent, "hardness_m", float(&h, 0.0));
        }
        put(&mut ent, "damage", 0.0);
        put(&mut ent, "requested", -1);
        put(&mut ent, "killer", VarDictionary::new());
        put(&mut ent, "hit_by", VarDictionary::new());
        put(&mut ent, "hit_kind", "");
        put(&mut ent, "shield", false);
        put(&mut ent, "smoke", false);
        put(&mut ent, "smoke_timer", false);
    }

    /// mission_runtime.gd `_scenery_target`: a scenery target's marker takes its building's box (docs/scenery.md §5).
    #[func]
    fn scenery_target(mut ent: VarDictionary, e: VarDictionary) {
        let h = float_of(&e, "scenery_height", 0.0);
        let area = float_of(&e, "scenery_area", 0.0);
        put(&mut ent, "scenery", at(&e, "scenery").stringify());
        put(&mut ent, "scenery_area", area);
        let size = float_of(&ent, "size", 0.0);
        put(&mut ent, "size", maxf(size, maxf(area.sqrt() / 2.0, h / 2.0)));
        put(&mut ent, "lift", h / 2.0);
    }

    /// mission_runtime.gd `_condition`: the event's conditions on the counters (§3.1).
    #[func]
    fn condition(counters: VarDictionary, conds: VarArray) -> bool {
        dicts(&conds).all(|c| {
            let k = int_of(&c, "0x3de", -1);
            counters.get(k).is_none_or(|v| mr::compare(int(&v, 0), int_of(&c, "0x3d4", -1), int_of(&c, "0x3ca", 0)))
        })
    }

    /// mission_runtime.gd `_counter_action`: the counter action `c` on `counters`, in place.
    #[func]
    fn counter_action(mut counters: VarDictionary, c: VarDictionary) {
        let k = int_of(&c, "0x3de", -1);
        if let Some(v) = counters.get(k)
            && let Some(n) = mr::counter_action(int(&v, 0), int_of(&c, "0x3d4", -1), int_of(&c, "0x3ca", 0))
        {
            counters.set(k, n);
        }
    }

    /// mission_runtime.gd `_into_wind`'s move: every aircraft at a turned base's lineup moves to the other end's.
    #[func]
    fn into_wind(m: VarDictionary) {
        for mut e in dicts(&items(&m, "entities")) {
            if !e.contains_key("0x2e4") {
                continue;
            }
            let q = IafBases::lineup_into_wind(
                float(&at(&e, "0x2e4"), 0.0),
                float(&at(&e, "0x2ee"), 0.0),
                float_of(&e, "0x2f8", 0.0),
                float_of(&e, "0x302", 0.0),
            );
            if !q.is_empty() {
                e.set("0x2e4", q[0]);
                e.set("0x2ee", q[1]);
                e.set("0x302", q[3]);
            }
        }
    }

    /// mission_runtime.gd `move_with_bases` (docs/world-scale.md §3.3), on bases set up (Settings.sync_bases()).
    #[func]
    fn move_with_bases(m: VarDictionary) {
        if at(&m, "frame").stringify() == "real" {
            return;
        }
        for mut e in dicts(&items(&m, "entities")) {
            if float_of(&e, "0x2e4", -1.0) < 0.0 && float_of(&e, "0x2ee", -1.0) < 0.0 {
                continue;
            }
            let mv = IafBases::map(float(&at(&e, "0x2e4"), 0.0), float(&at(&e, "0x2ee"), 0.0));
            if mv.is_empty() {
                continue;
            }
            e.set("0x2e4", mv[0]);
            e.set("0x2ee", mv[1]);
            e.set("0x2f8", float_of(&e, "0x2f8", 0.0) + mv[4]);
            e.set("0x302", fposmod(float_of(&e, "0x302", 0.0) + mv[2], 360.0));
            e.set("base_scale", mv[3]);
        }
        for kind in ["paths", "formations"] {
            for p in dicts(&items(&m, kind)) {
                let pts = p.get("points").and_then(|v| v.try_to::<VarArray>().ok()).unwrap_or_default();
                for mut q in pts.iter_shared().filter_map(|q| q.try_to::<VarArray>().ok()) {
                    let mv = IafBases::map(float(&q.at(1), 0.0), float(&q.at(2), 0.0));
                    if !mv.is_empty() {
                        q.set(1, &mv[0].to_variant());
                        q.set(2, &mv[1].to_variant());
                        q.set(3, &(float(&q.at(3), 0.0) + mv[4]).to_variant());
                    }
                }
            }
        }
    }

    /// mission_runtime.gd `debrief_text`'s tally: [kills, losses], each [type code, class] of a destroyed unit (state
    /// 4 / 5); the player's side's (side 1 without a player) are the losses.
    #[func]
    fn tally(entities: VarDictionary, player: VarDictionary) -> VarArray {
        let (mut kills, mut losses) = (VarArray::new(), VarArray::new());
        let side = (!player.is_empty()).then(|| int_of(&player, "side", 0));
        for (_, v) in entities.iter_shared() {
            let Ok(ent) = v.try_to::<VarDictionary>() else { continue };
            if !matches!(int_of(&ent, "state", 1), 4 | 5) {
                continue;
            }
            let row = varray![&at(&ent, "type_code"), &at(&ent, "klass")];
            (if mr::is_loss(int_of(&ent, "side", 0), side) { &mut losses } else { &mut kills }).push(&row.to_variant());
        }
        varray![&kills, &losses]
    }

    /// mission_runtime.gd `debrief_text`'s evNotDestroy (FUN_004a63c0): [file, debrief id] of every unit not in
    /// state 4 / 5 whose live scenario has a slot-2 id.
    #[func]
    fn open_debriefs(entities: VarDictionary) -> VarArray {
        let mut out = VarArray::new();
        for (_, v) in entities.iter_shared() {
            let Ok(ent) = v.try_to::<VarDictionary>() else { continue };
            if matches!(int_of(&ent, "state", 1), 4 | 5) || !ent.get("alive_scenario").is_some_and(|v| v.booleanize()) {
                continue;
            }
            let slots = ent.get("slots").and_then(|s| s.try_to::<VarArray>().ok()).unwrap_or_default();
            let id = slots.get(2).and_then(|s| s.try_to::<VarDictionary>().ok()).map_or(0, |s| int_of(&s, "0x33e", 0));
            if id > 0 {
                out.push(&varray![int_of(&ent, "file", 0), id].to_variant());
            }
        }
        out
    }

    /// Modern IAF: when the flight may end after an ejection, s after the last pull (`mission_rules::eject_end`):
    /// `chute_open` when the player's parachute opened (< 0: none), `kit_down` how long after it the kit is down.
    #[func]
    fn eject_end(chute_open: f64, kit_down: f64) -> f64 {
        mr::eject_end((chute_open >= 0.0).then_some(chute_open), kit_down)
    }

    /// The debrief's bonus (FUN_0059a0f0): the MissBonus when passed, else trunc(-0.5 · bonus).
    #[func]
    fn debrief_bonus(bonus: i64, passed: bool) -> i64 {
        mr::debrief_bonus(bonus, passed)
    }

    /// mission_runtime.gd `mc_headline` (FUN_0059a480) from iaf.ibx `ibx` (Settings.load_ibx): [headline, result].
    /// `player_red` -1 without a player, else 0 / 1.
    #[func]
    fn mc_headline(ibx: VarDictionary, blue: i64, red: i64, by_kills: bool, passed: bool, player_red: i64) -> VarArray {
        let mut sec = VarDictionary::new();
        for (k, v) in ibx.iter_shared() {
            if k.stringify().to_string().to_lowercase() == "debrief" {
                sec = v.try_to().unwrap_or_default();
            }
        }
        let text = |key: &str, def: &str| -> String {
            sec.iter_shared()
                .find(|(k, _)| k.stringify().to_string().to_lowercase() == key.to_lowercase())
                .map_or_else(|| def.to_string(), |(_, v)| v.stringify().to_string())
        };
        let red_side = (player_red >= 0).then_some(player_red == 1);
        let (head, result) = mr::mc_headline([blue, red], by_kills, passed, red_side, &text);
        varray![&GString::from(head.as_str()), result]
    }

    /// mission_runtime.gd `mission_bonus`'s entry: the MissBonus text of mission `id` in scores.ibx `ibx`, "" when not
    /// listed (the script takes its `to_int()`).
    #[func]
    fn bonus_text(ibx: VarDictionary, id: i64) -> GString {
        let key = id.to_string();
        for (s, v) in ibx.iter_shared() {
            if s.stringify().to_string().to_lowercase() == "missbonus"
                && let Ok(sec) = v.try_to::<VarDictionary>()
                && let Some(b) = sec.get(key.as_str())
            {
                return b.stringify();
            }
        }
        GString::new()
    }
}

/// Godot's `fposmod`.
fn fposmod(x: f64, y: f64) -> f64 {
    let mut v = x % y;
    if (v < 0.0 && y > 0.0) || (v > 0.0 && y < 0.0) {
        v += y;
    }
    v + 0.0
}
