//! `IafAi`: Modern IAF's flight AI (`iaf_ai`, modern-iaf/docs/ai-plan.md §6) for one flight of up to four `IafFlight`
//! jets. Each frame, after every jet's `step` (one instant), `step` reads every jet's flight model and autopilot and
//! sets the AI jets' autopilot for their next `ap_step` (mode, leader, slot, engine start); the player's jet is read
//! only but for its home hangar (`add_member`). `IafSite`: an air-defence site (`iaf_ai::site`, docs/ai.md §15) for
//! `shared/ai/air_defence.gd`, its ticks of a frame run on a thread by `IafSiteWorker`; `IafNet` their network
//! (`iaf_ai::net`, §15.5). `IafSalvo`: one-way attack drones (`iaf_ai::drone`, §16) for `shared/ai/drones.gd`. An
//! `IafAi` made an enemy pair (`enemy`) flies the enemy fighter's trees (`iaf_ai::fighter`, §18); `IafGci` is a
//! network's ground-controlled intercept (`iaf_ai::net::Gci`). `IafConvoy`: a column of ground vehicles on the roads
//! (`iaf_ai::convoy`, §19) for `shared/ai/convoys.gd`. `IafTargetDrone`: a target drone's decisions (`iaf_ai::target`,
//! §21) for `shared/ai/ai_flights.gd`. `IafFreeCombat`: Scramble's roll, refusal, layout, air start and AWACS task call
//! (`iaf_ai::free_combat`, §23). `IafAggressor`: the training round against an aggressor with simulated shots
//! (`iaf_ai::aggressor`, §26). `IafTel`: a ballistic-missile launcher on a launcher hunt (`iaf_ai::launcher`, §29).

use std::collections::HashMap;
use std::sync::{Arc, Mutex, MutexGuard};

use godot::prelude::*;
use iaf_ai::aggressor::{self, Round, SetUp, Side};
use iaf_ai::ballistic::{self, Body};
use iaf_ai::convoy::{self, Convoy, Route};
use iaf_ai::drone::{self, SHAHED_136, Salvo};
use iaf_ai::fighter;
use iaf_ai::free_combat::{self, Area};
use iaf_ai::launcher;
use iaf_ai::net::{self, Gci, Member, Net};
use iaf_ai::range_marks;
use iaf_ai::site::{self, Emcon, Kind, Site, Target};
use iaf_ai::strike::{self, Pylon};
use iaf_ai::target::{Drone, Kind as DroneKind};
use iaf_ai::{Bandit, Bogey, Decoy, Flight, LeadStep, Skill, Tactic, Threat};
use iaf_avionics::gps::Kit;
use iaf_flight::Vec3;
use iaf_flight::autopilot::Leader;

use crate::entities::{BanditIn, IafEntities};
use crate::flight::{IafFlight, to_enu, to_godot};
use crate::world::{Keys, get, num, rcs, terrain, vec3, vector3, with_terrain};

/// A lead's order by its name (`IafAi.set_plan`).
fn lead_step(order: &str) -> Option<LeadStep> {
    Some(match order {
        "rejoin" => LeadStep::Rejoin,
        "close_up" => LeadStep::Close,
        "spread_out" => LeadStep::Spread,
        "tac_right" | "tac_left" | "in_place_right" | "in_place_left" => {
            LeadStep::Turn { right: order.ends_with("right"), in_place: order.starts_with("in_place") }
        }
        s => LeadStep::Shape(iaf_ai::SHAPES.iter().position(|x| x.0 == s)?),
    })
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafAi {
    flight: Flight,
    /// Each jet's number, flight and the host's word that it is alive.
    jets: Vec<(u8, Gd<IafFlight>, bool)>,
}

#[godot_api]
impl IafAi {
    /// The scene frame's origin moved by `d` (world east, north, m; terrain_view.gd `_move_origin`, rendering.md
    /// §11): every kept scene position less `d`.
    #[func]
    fn rebase_origin(&mut self, d: Vector2) {
        self.flight.rebase_origin([f64::from(d.x), f64::from(d.y)]);
    }

    /// Adds jet `number` (1..4; #3 leads the second element) flown by `flight`, after its `ap_setup` and route; `ai`
    /// false: the player's jet. The first one names the home base (the base nearest its route's last waypoint); a jet
    /// on the ground at a shelter parks there again after landing (the player's autopilot too). False, and not added:
    /// a number already in the flight, or a jet not started or without `ap_setup`.
    #[func]
    fn add_member(&mut self, mut flight: Gd<IafFlight>, number: i64, ai: bool) -> bool {
        let n = number.clamp(1, 4) as u8;
        if self.jets.iter().any(|j| j.0 == n) {
            return false;
        }
        if let Some((fm, ap)) = flight.bind_mut().parts() {
            self.flight.add(n, ai, fm, ap);
        } else {
            return false;
        }
        self.jets.push((n, flight, true));
        true
    }

    /// A test's pilot (`iaf_ai::Flight::pilot`): the player's jet `number` flown by the wingman's tree, its orders set on
    /// the player's autopilot each `step` (the host's autopilot mirrors them on the levers). False: no such jet, or an
    /// AI one.
    #[func]
    fn pilot(&mut self, number: i64, on: bool) -> bool {
        let n = number.clamp(1, 4) as u8;
        let Some((_, jet, _)) = self.jets.iter_mut().find(|j| j.0 == n) else { return false };
        let mut b = jet.bind_mut();
        let Some((_, ap)) = b.parts() else { return false };
        self.flight.pilot(n, on, ap)
    }

    /// Jet `number` lost (shot down, crashed, ejected) or back: the lead's loss promotes the next (1 → 3 → 2 → 4).
    #[func]
    fn set_alive(&mut self, number: i64, alive: bool) {
        for j in self.jets.iter_mut().filter(|j| j.0 as i64 == number) {
            j.2 = alive;
        }
    }

    /// Jet `number` has a radar (true, the default) or none (`iaf_ai::Flight::set_radar`: its aircraft definition's radar
    /// of no reach, the Yak-130's).
    #[func]
    fn set_radar(&mut self, number: i64, fitted: bool) {
        self.flight.set_radar(number.clamp(1, 4) as u8, fitted);
    }

    /// The tower's start-up clearance at `now` (s): the wingmen start their engines, 3 s apart, and taxi behind the
    /// jet ahead.
    #[func]
    fn start_up(&mut self, now: f64) {
        self.flight.start_up(now);
    }

    /// The take-off in pairs (true: #2 lines up beside #1, #4 beside #3, each rolls with its lead) or in a stream
    /// behind the lead (false, the default; docs/ai.md §8.7).
    #[func]
    fn pairs(&mut self, on: bool) {
        self.flight.pairs(on);
    }

    /// An AI lead's plan (a lesson mission's `lead_plan`, modern-iaf/docs/data-formats.md §5): each entry
    /// `{"wp": the waypoint index, "order": a shape of iaf_ai::SHAPES, "rejoin", "close_up", "spread_out",
    /// "tac_right", "tac_left", "in_place_right" or "in_place_left"}`, given once the lead has passed the waypoint. An
    /// unknown order is left out (false).
    #[func]
    fn set_plan(&mut self, plan: VarArray) -> bool {
        let mut out = vec![];
        let mut ok = true;
        for v in plan.iter_shared() {
            let Ok(d) = v.try_to::<VarDictionary>() else {
                ok = false;
                continue;
            };
            // (A JSON number: a float in Godot's parse.)
            let wp = num(&d, "wp").unwrap_or(-1.0) as i64;
            let order = d.get("order").map(|o| o.to_string()).unwrap_or_default();
            match lead_step(&order) {
                Some(step) if wp >= 0 => out.push((wp as usize, step)),
                _ => ok = false,
            }
        }
        self.flight.set_plan(out);
        ok
    }

    /// The player may order `to` (0 the flight, 5 the element, 2..4 one jet): as the lead always, in an AI lead's
    /// flight only its own wingman (`Flight::player_may_order`); the radio menu offers only these.
    #[func]
    fn may_order(&self, to: i64) -> bool {
        self.flight.player_may_order(to.clamp(0, 5) as u8)
    }

    /// The flight for the instructor's calls (training.md §16.3, `Flight::facts`): `in_slot` (the player, a wingman,
    /// in its slot), `joined` (every other live jet in position), `landed` (every live jet down after its flight),
    /// `circuit` (the lead flies its landing pattern, `Flight::lead_in_circuit`).
    #[func]
    fn facts(&self) -> VarDictionary {
        let (in_slot, joined, landed) = self.flight.facts();
        let circuit = self.flight.lead_in_circuit();
        vdict! { "in_slot" => in_slot, "joined" => joined, "landed" => landed, "circuit" => circuit }
    }

    /// The lead's order `order` now (as `set_plan`'s), said by the AI lead. False: unknown or refused (a turn under
    /// way, the lead on the ground).
    #[func]
    fn lead_order(&mut self, now: f64, order: GString) -> bool {
        lead_step(&order.to_string()).is_some_and(|s| self.flight.lead_order(now, s))
    }

    /// A radio command at `now` to `to` (0 the flight, 5 the element #3–#4, 2..4 one wingman): check, ops_check,
    /// a shape of `iaf_ai::SHAPES` (fingertip, line_abreast, trail, echelon_right, echelon_left, diamond, vic, delta),
    /// close_up / spread_out (one step of `iaf_ai::CLOSE_STEPS`, to the flight), rejoin, rtb, cover (keep the slot,
    /// fight a bandit that attacks the lead). False: unknown, or nobody to take it.
    /// The answers come from `step` as calls.
    #[func]
    fn command(&mut self, now: f64, to: i64, cmd: GString) -> bool {
        self.flight.command(now, to.clamp(0, 5) as u8, &cmd.to_string())
    }

    /// The lead's split at `now`: element 2 (#3, #4 on it) takes its own task at the scene position `at` (its target,
    /// within 40 km of the flight lead), circles it at its height until a "regroup". False: no AI #3 in the air to
    /// take it; the answers (ack, unable: too far) come as calls.
    #[func]
    fn split(&mut self, now: f64, at: Vector3) -> bool {
        self.flight.split(now, to_enu(at))
    }

    /// The lead's "engage my target" at `now` to `to` (0 the flight, 5 the element #3–#4, 2..4 one wingman) on the
    /// bandit `id` (of `set_bandits`; 0 none: each answers "unable"). 1: a jet took it; 0: each answered "unable" (a jet
    /// already engaging keeps its bandit); -1: nobody to take it. The engaging jets fight it (`state` "foe" its id); the
    /// host feeds their weapons and fires them (`shoot`, `gun`).
    #[func]
    fn engage(&mut self, now: f64, to: i64, id: i64) -> i64 {
        let id = (id > 0).then_some(id as u32);
        self.flight.engage(now, to.clamp(0, 5) as u8, id).map_or(-1, i64::from)
    }

    /// The lead's sort at `now` (to the flight, docs/ai.md §8.11): the picture's groups and jets shared out between the
    /// elements and their jets; the answers (targeted, ack, unable) come as calls. False: no AI wingman.
    #[func]
    fn sort(&mut self, now: f64) -> bool {
        self.flight.sort(now)
    }

    /// The lead's "attack my target" at `now` to `to` (0 the flight, 5 the element #3–#4, 2..4 one wingman) on the
    /// ground target at the scene position `at` moving at `vel` (docs/ai.md §8.10); `has` false: none (each answers
    /// "unable"). 1: a jet took it; 0: none could (no air-to-ground weapon, not flying); -1: nobody to take it. The
    /// attacking jets fly their runs one after the other (`state` "strike"); the host feeds `set_ground_target`,
    /// `set_ground_pylons` and `released`.
    #[func]
    fn attack(&mut self, now: f64, to: i64, has: bool, at: Vector3, vel: Vector3) -> i64 {
        let b = Bogey { pos: to_enu(at), vel: to_enu(vel) };
        self.flight.attack(now, to.clamp(0, 5) as u8, has.then_some(b)).map_or(-1, i64::from)
    }

    /// An AI-led flight's own attack at `now` (its lead first, then its wingmen) on the ground target at the scene
    /// position `at` moving at `vel`. False: the lead is the player's, or no jet could take it.
    #[func]
    fn strike(&mut self, now: f64, at: Vector3, vel: Vector3) -> bool {
        self.flight.strike(now, Bogey { pos: to_enu(at), vel: to_enu(vel) })
    }

    /// The flight's low level (docs/ai.md §20): its AI jets' steer loops fly `agl` m above the terrain ahead (150–500
    /// ft, clamped) and an attack's run comes in low and pops up; 0 or less: off.
    #[func]
    fn set_low(&mut self, agl: f64) {
        self.flight.low((agl > 0.0).then_some(agl as f32));
    }

    /// Jet `number`'s station on the tanker this frame (`IafTanker.slot`'s {position, velocity, attitude, slot}: the
    /// tanker as its leader, its slot on it), while it is refuelling (the lead's "refuel", `state` refuelling); an
    /// empty dictionary: the tanker is through with it, it rejoins the flight.
    #[func]
    fn set_refuel(&mut self, number: i64, station: VarDictionary) {
        let n = number.clamp(0, 255) as u8;
        let leader = |d: &VarDictionary| {
            let att: Vector3 = get(d, "attitude")?;
            let slot: Vector3 = get(d, "slot")?;
            let ld = Leader {
                pos: to_enu(get(d, "position")?),
                vel: to_enu(get(d, "velocity")?),
                att: [att.x, att.y, att.z],
                active: true,
            };
            Some((ld, [slot.x, slot.y, slot.z]))
        };
        self.flight.set_refuel(n, leader(&station));
    }

    /// The fuel AI jet `number` takes at the tanker, kg, with `room` kg in its tanks (`flight::refuel_room`).
    #[func]
    fn refuel_room(&self, number: i64, room: f32) -> f32 {
        self.flight.refuel_room(number.clamp(0, 255) as u8, room)
    }

    /// The flight flies low ([`Self::set_low`], the lead's "low" order).
    #[func]
    fn is_low(&self) -> bool {
        self.flight.low_m().is_some()
    }

    /// The attacked ground target this frame at the scene position `at` moving at `vel`; `alive` false: gone (the
    /// attacking jets end their attack and rejoin).
    #[func]
    fn set_ground_target(&mut self, alive: bool, at: Vector3, vel: Vector3) {
        self.flight.ground_target(alive.then(|| Bogey { pos: to_enu(at), vel: to_enu(vel) }));
    }

    /// Jet `number`'s pylons this frame (`pylons`: 4 values each, combat.gd's stations 0..8: the weapon's type, 1 when
    /// GPS-guided, the stores left, the weapon's id): its air-to-ground weapon left (`iaf_ai::strike::pylon`).
    #[func]
    fn set_ground_pylons(&mut self, number: i64, pylons: PackedInt64Array) {
        let guided = strike::pylon(&pylons_of(&pylons)).map(|p| p.1);
        self.flight.ground_weapon(number.clamp(0, 255) as u8, guided);
    }

    /// Jet `number`'s GPS bomb's kit (its record's `gps`: glide, min_speed, max_speed, max_g), {}: no GPS bomb.
    #[func]
    fn set_ground_kit(&mut self, number: i64, kit: VarDictionary) {
        let f = |k: &str| kit.get(k).and_then(|v| v.try_to::<f64>().ok());
        let kit = (|| {
            Some(Kit { glide: f("glide")?, min_speed: f("min_speed")?, max_speed: f("max_speed")?, max_g: f("max_g")? })
        })();
        self.flight.ground_kit(number.clamp(0, 255) as u8, kit);
    }

    /// The sites that can fire this frame: each radar's scene position and reach, m (`Flight::rings`).
    #[func]
    fn set_rings(&mut self, at: PackedVector3Array, reach: PackedFloat32Array) {
        let rings = at.as_slice().iter().zip(reach.as_slice()).map(|(&p, &r)| (to_enu(p), f64::from(r))).collect();
        self.flight.rings(rings);
    }

    /// The aim points of jet `number`'s ripple of `count` GPS bombs on `target` among a site's `points`, in turn; none:
    /// every bomb on the target (`iaf_ai::strike::aim_turns`; world).
    #[func]
    fn aim_turns(number: i64, count: i64, target: Vector3, points: PackedVector3Array) -> PackedVector3Array {
        let points: Vec<Vec3> = points.as_slice().iter().map(|&p| vec3(p)).collect();
        strike::aim_turns(number.clamp(0, 255) as u8, count.clamp(0, 255) as u32, vec3(target), &points)
            .into_iter()
            .map(vector3)
            .collect()
    }

    /// Whether an AI jet's bay doors stand open to the radars, its last bay release at `released`
    /// (`iaf_ai::site::bays_open`).
    #[func]
    fn bays_open(released: f64, now: f64) -> bool {
        site::bays_open(released, now)
    }

    /// The release of an attack from the pylons `pylons` (as `set_ground_pylons`): (the pylon, the stores of one
    /// ripple, their spacing m); the pylon −1: none (`iaf_ai::strike::pylon`, `ripple`).
    #[func]
    fn ground_release(&self, pylons: PackedInt64Array) -> Vector3i {
        let ps = pylons_of(&pylons);
        strike::pylon(&ps).map_or(Vector3i::new(-1, 0, 0), |(i, _)| {
            Vector3i::new(i as i32, strike::ripple(&ps, i) as i32, strike::RIPPLE_M as i32)
        })
    }

    /// "Attack my target"'s ground target (`iaf_ai::strike::pick`) among the hostile ground units alive at the world
    /// positions `units`: `locked` (an index, −1 none: the radar's lock), else the one nearest the SPI `spi` (world)
    /// within 500 m; −1: the SPI itself.
    #[func]
    fn pick_ground(&self, locked: i64, spi: Vector3, units: PackedVector3Array) -> i64 {
        let us: Vec<Vec3> = units.as_slice().iter().map(|&u| vec3(u)).collect();
        let lock = usize::try_from(locked).ok();
        strike::pick(lock, vec3(spi), &us).map_or(-1, |i| i as i64)
    }

    /// Jet `number`'s release made at `now` (after `step`'s `release` order: combat.gd's AI ripple started): it calls
    /// "release" and egresses.
    #[func]
    fn released(&mut self, number: i64, now: f64) {
        self.flight.released(now, number.clamp(0, 255) as u8);
    }

    /// The ground target destroyed at `now` (before `set_ground_target` says it is gone): the jet that released last
    /// calls "alpha", the hit.
    #[func]
    fn ground_hit(&mut self, now: f64) {
        self.flight.ground_hit(now);
    }

    /// Jet `number` releases its air-to-ground weapon this frame (after `step`; the host's AI ripple, combat.gd).
    #[func]
    fn release(&self, number: i64) -> bool {
        self.flight.member(number.clamp(0, 255) as u8).is_some_and(|m| m.order.release)
    }

    /// The lead's "weapons free" at `now` to `to` (0 the flight, 5 the element #3–#4, 2..4 one wingman) in the area
    /// round the scene position `at` (within 40 km of the flight lead): the jets hunt the bandits there until a rejoin
    /// or joker fuel. 1: a jet took it; 0: none could; -1: nobody to take it. Not `free`: GDScript calls Object.free.
    #[func]
    fn weapons_free(&mut self, now: f64, to: i64, at: Vector3) -> i64 {
        self.flight.free(now, to.clamp(0, 5) as u8, to_enu(at)).map_or(-1, i64::from)
    }

    /// The AWACS's tasking of `to` (as weapons_free's) on the bandits round the scene position `at`, at any distance
    /// from the flight lead (a raid's south group, docs/ai.md §28). 1, 0, -1 as weapons_free.
    #[func]
    fn awacs_free(&mut self, now: f64, to: i64, at: Vector3) -> i64 {
        self.flight.awacs_free(now, to.clamp(0, 5) as u8, to_enu(at)).map_or(-1, i64::from)
    }

    /// Jet `number` (the player's) shot at a bandit: an element lead's shot clears its wingman holding in a sort.
    #[func]
    fn fired(&mut self, number: i64) {
        self.flight.fired(number.clamp(0, 255) as u8);
    }

    /// The hostile jets this frame: each {id (the host's, > 0, never reused), pos, vel, nose (scene), jam (its jammer's
    /// burn-through share, 0 none), rcs (its definition's; none: an untreated fighter's), bays (open), stores (loaded
    /// external stations)}. A bandit an order named that is gone from the list is gone.
    #[func]
    fn set_bandits(&mut self, list: VarArray) {
        let bandits = list
            .iter_shared()
            .filter_map(|v| v.try_to::<VarDictionary>().ok())
            .map(|d| {
                bandit(&BanditIn {
                    id: num(&d, "id").unwrap_or(0.0) as u32,
                    pos: get(&d, "pos").unwrap_or_default(),
                    vel: get(&d, "vel").unwrap_or_default(),
                    nose: get(&d, "nose").unwrap_or_default(),
                    jam: num(&d, "jam").unwrap_or(0.0),
                    rcs: rcs(&d, "rcs"),
                    bays: get(&d, "bays").unwrap_or(false),
                    stores: num(&d, "stores").unwrap_or(0.0).max(0.0) as u32,
                })
            })
            .collect();
        self.flight.bandits(bandits);
    }

    /// `set_bandits` with the hostile jets of the store (`IafEntities.bandits`: those not of `side`; `player`: the
    /// player's {pos, vel (world), rcs, bays, stores, jam}; scene frame of `origin`), read in Rust.
    #[func]
    fn set_bandits_from(&mut self, mut store: Gd<IafEntities>, side: i64, player: VarDictionary, origin: Vector2) {
        let list = store.bind_mut().bandit_list(side, &player, origin);
        self.flight.bandits(list.iter().map(bandit).collect());
    }

    /// The bandit `id` shot down at `now`: the wingmen whose weapons were on it call "splash".
    #[func]
    fn splash(&mut self, now: f64, id: i64) {
        self.flight.splash(now, id.max(0) as u32);
    }

    /// The threat jet `number`'s RWR and MAW show this frame, at the scene position `at`: `kind` 0 none, 1 a radar
    /// locked on it from the air, 2 from the ground, 3 a radar missile flying at it, 4 an infrared one; `vel` the
    /// missile's scene velocity (zero for a lock).
    #[func]
    fn set_threat(&mut self, number: i64, kind: i64, at: Vector3, vel: Vector3) {
        let t = (1..=4).contains(&kind).then(|| Threat {
            pos: to_enu(at),
            vel: to_enu(vel),
            launch: kind >= 3,
            ir: kind == 4,
            ground: kind == 2,
        });
        self.flight.threat(number.clamp(0, 255) as u8, t);
    }

    /// Makes the flight an enemy pair on station at the scene position `station` (a CAP orbit's centre at its height,
    /// or where it was spawned in the air), every jet at the enemy's skill `level` (0 low, 1 medium, 2 high), after
    /// its `add_member`s.
    #[func]
    fn enemy(&mut self, level: i64, station: Vector3) {
        self.flight.enemy(Skill::enemy(level), to_enu(station));
    }

    /// The enemy pair's own side lies on the bearing `out_deg` (deg): at bingo or with nothing left to shoot it flies
    /// out on it (`iaf_ai::Flight::leaves`); after `enemy`.
    #[func]
    fn leaves(&mut self, out_deg: f64) {
        self.flight.leaves(out_deg.to_radians());
    }

    /// Enemy jet `number` has flown out of the fight (`iaf_ai::Flight::left`): out of the world with it.
    #[func]
    fn left(&self, number: i64) -> bool {
        self.flight.left(number.clamp(0, 255) as u8)
    }

    /// An enemy pair's vector this frame: the ground's track (`has`; scene position and velocity) as the network
    /// reckons it and the id of the bandit it tracks (0 unknown). Its lead fights that bandit, else the one nearest the
    /// pair (`set_bandits`); its wingmen their share once committed (`state` "foe").
    #[func]
    fn set_gci(&mut self, has: bool, pos: Vector3, vel: Vector3, id: i64) {
        self.flight.gci(has.then(|| Bogey { pos: to_enu(pos), vel: to_enu(vel) }), id.max(0) as u32);
    }

    /// A jet `number`'s weapons this frame: its selected missile's envelope against its bogey (an enemy's; one of our
    /// wingmen's foe) (m), a missile or rounds left, its own missile flying at it.
    #[func]
    fn set_weapons(&mut self, number: i64, max: f64, min: f64, armed: bool, in_air: bool) {
        self.flight.weapons(number.clamp(0, 255) as u8, (max, min), armed, in_air);
    }

    /// A jet `number`'s selected missile homes on infrared: its pilot's helmet sight cues it on a bogey in sight.
    #[func]
    fn set_ir(&mut self, number: i64, ir: bool) {
        self.flight.weapon_ir(number.clamp(0, 255) as u8, ir);
    }

    /// An enemy jet `number` shoots at its bogey this frame (after `step`; the host's launch: combat.gd's).
    #[func]
    fn shoot(&self, number: i64) -> bool {
        self.flight.member(number.clamp(0, 255) as u8).is_some_and(|m| m.order.shoot)
    }

    /// An enemy jet `number` in the dogfight fires a gun burst at its bogey this frame (after `step`; the host's launch:
    /// combat.gd's).
    #[func]
    fn gun(&self, number: i64) -> bool {
        self.flight.member(number.clamp(0, 255) as u8).is_some_and(|m| m.order.gun)
    }

    /// One of the jets `mates` (world) is in the line of fire of a jet at `pos` flying `vel`: it holds its burst.
    #[func]
    fn mate_in_line(pos: Vector3, vel: Vector3, mates: PackedVector3Array) -> bool {
        iaf_ai::bfm::mate_in_line(vec3(pos), vec3(vel), mates.as_slice().iter().map(|&m| vec3(m)))
    }

    /// An AWACS contact call at `now` (IafFlightController.scan's {bearing, miles, code}): an AI jet holding it in its
    /// radar reports "contact". Returns its number, 0 for none.
    #[func]
    fn awacs(&mut self, now: f64, bearing: f64, miles: f64, enemy: bool) -> i64 {
        self.flight.awacs(now, bearing, miles, enemy) as i64
    }

    /// Jet `number` has its jammer on this frame (after `step`; `Flight::jams`), when its definition has one.
    #[func]
    fn jams(&self, number: i64) -> bool {
        self.flight.jams(number.clamp(0, 255) as u8)
    }

    /// The decoy jet `number` releases this frame (after `step`): 0 none, 1 chaff, 2 flares (combat.gd's release, one
    /// each 4 s at most, and the decoy rule).
    #[func]
    fn decoy(&self, number: i64) -> i64 {
        match self.flight.member(number.clamp(0, 255) as u8).and_then(|m| m.order.decoy) {
            Some(Decoy::Chaff) => 1,
            Some(Decoy::Flare) => 2,
            None => 0,
        }
    }

    /// One frame at `now` (s), after every jet's steps of the frame (one instant, `Flight::sense`): the AI's decisions
    /// and its jets' orders for their next `ap_step`. Returns the calls due, each
    /// {from: number, id: ack, unable, joker, bingo, rtb, fuel_state, lead_change, in_position, spike, mud, defending,
    /// break_left, break_right, contact, engaged, targeted, splash, winchester, in, release, alpha, done; the tower's to
    /// it: tower_land, tower_park}. `ground` (Callable(Vector3) -> float or null, at a world point) is the terrain the
    /// radars see over; `origin` the terrain's world origin (the flight's frame is the scene's: world = scene + origin).
    #[func]
    fn step(&mut self, now: f64, ground: Callable, origin: Vector2) -> VarArray {
        for (n, jet, alive) in &mut self.jets {
            if let Some((fm, ap)) = jet.bind_mut().parts() {
                self.flight.sense(*n, *alive, fm, ap);
            }
        }
        let (ground, o) = (terrain(Some(ground)), Vec3::new(f64::from(origin.x), f64::from(origin.y), 0.0));
        let calls = self.flight.step_on(now, &|p| ground(p + o));
        for (n, jet, _) in &mut self.jets {
            let Some(m) = self.flight.member(*n).filter(|m| m.flown()) else { continue };
            let order = m.order;
            if let Some((fm, ap)) = jet.bind_mut().parts() {
                iaf_ai::apply(&order, ap, fm);
            }
        }
        let mut out = VarArray::new();
        for c in calls {
            let mut d = VarDictionary::new();
            d.set("from", c.from as i64);
            d.set("id", c.id);
            out.push(&d.to_variant());
        }
        out
    }

    /// Jet `number`'s foe, the bandit it fights (`state`'s "foe"), 0 none or an unknown number.
    #[func]
    fn foe(&self, number: i64) -> i64 {
        self.flight.member(number.clamp(0, 255) as u8).and_then(|m| m.bandit).map_or(0, i64::from)
    }

    /// Jet `number`'s radar on its bogey (`state`'s "contact" and "strobe"): 1 its radar holds it, 2 it tracks its
    /// jammer's angle, 3 both, 0 neither or an unknown number.
    #[func]
    fn radar_track(&self, number: i64) -> i64 {
        self.flight
            .member(number.clamp(0, 255) as u8)
            .map_or(0, |m| i64::from(m.enemy.contact) | (i64::from(m.enemy.strobe) << 1))
    }

    /// Jet `number` for tests and logs: role (lead / wingman), leader (the number it flies on, 0 none), stage (its
    /// control loop), slot_error (m), close (the flight's close-up step, 0 standard), held (the step it holds now: looser
    /// while the lead manoeuvres past the parade's limits, iaf_ai `PARADE_LOOSE`), avoiding (it pulls away from
    /// another jet), task (element 2's lead on its split task), defending, tactic (the lead's order: "", cover, engage,
    /// sort, free), engaging, covering, holding (a sorted wingman holding its fire), foe (the bandit it fights, 0 none),
    /// fuel_kg, bingo_kg, released (sent home), rtb (it wants to go home: the flight's landing sequence too), hold (it
    /// waits on the ground: taxiing in behind a jet, a pair's lead for its wingman), strike (its attack's phase: "",
    /// wait, run, egress), profile (its run: level, dive, pop), low (the flight flies low, docs/ai.md §20), refuelling
    /// (sent to the tanker), station (an enemy jet's: its CAP's centre, scene position), piloted (the player's jet under a
    /// test's pilot, `pilot`); empty for an unknown number.
    #[func]
    fn state(&self, number: i64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(m) = self.flight.member(number.clamp(0, 255) as u8) else { return d };
        d.set("role", if m.number == self.flight.lead() { "lead" } else { "wingman" });
        d.set("refuelling", m.refuelling);
        d.set("piloted", m.piloted);
        if let Some((_, jet, _)) = self.jets.iter().find(|j| j.0 == m.number) {
            d.set("stage", &jet.bind().ap_stage());
        }
        d.set("leader", self.flight.leader(m.number) as i64);
        d.set("slot_error", m.slot_error);
        let (shape, mirror) = self.flight.shape();
        d.set("shape", iaf_ai::SHAPES[shape].0);
        d.set("mirror", mirror);
        // (A tactical turn, or the lead's route turn in line abreast: `Flight::spread_turn`.)
        d.set("turning", self.flight.turning() || self.flight.spread_turn());
        d.set("close", self.flight.close_step() as i64);
        d.set("held", self.flight.held_step() as i64);
        d.set("avoiding", m.order.avoid.is_some());
        d.set("task", m.task.is_some());
        d.set("defending", m.defending);
        let tactic = match m.tactic {
            Tactic::None => "",
            Tactic::Cover => "cover",
            Tactic::Engage => "engage",
            Tactic::Sort => "sort",
            Tactic::Free => "free",
        };
        d.set("tactic", tactic);
        d.set("engaging", m.tactic == Tactic::Engage);
        d.set("covering", m.tactic == Tactic::Cover);
        d.set("holding", m.holding);
        d.set("foe", m.bandit.map_or(0, i64::from));
        d.set("fuel_kg", m.fuel_kg);
        d.set("bingo_kg", m.bingo_kg);
        d.set("released", m.released);
        d.set("rtb", m.rtb);
        d.set("hold", m.order.hold);
        d.set("phase", m.enemy.phase.name());
        d.set("station", to_godot(m.enemy.station));
        d.set("committed", m.enemy.committed);
        d.set("contact", m.enemy.contact);
        d.set("strobe", m.enemy.strobe);
        d.set("visual", m.enemy.visual);
        d.set("strike", m.strike.phase.name());
        d.set("profile", m.strike.profile.name());
        d.set("low", m.order.low);
        d
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafGci {
    gci: Gci,
}

#[godot_api]
impl IafGci {
    /// The ground-controlled intercept of a network whose 64N6E2 stands at `radar` (world).
    #[func]
    fn create(radar: Vector3) -> Gd<Self> {
        Gd::from_object(Self { gci: Gci::new(vec3(radar)) })
    }

    /// One tick at `now` (s): the radar and the post alive (`up`), the jets hostile to the network (target
    /// dictionaries as `IafSite.tick`'s; only id, pos, vel, nose, rcs, bays, stores are read), the terrain
    /// (Callable(Vector3) -> float or null).
    #[func]
    fn tick(&mut self, now: f64, up: bool, jets: Variant, ground: Callable) {
        let jets = targets_of(&jets);
        self.gci.tick(now, up, &jets, &terrain(Some(ground)));
    }

    /// The jets the network's other radars hold this tick (the sites' tracks, the fighters' contacts): ids.
    #[func]
    fn set_shared(&mut self, ids: PackedStringArray) {
        self.gci.shared = ids.as_slice().iter().map(|s| s.to_string()).collect();
    }

    /// The vector for fighters on station at `station` (world): {id, pos, vel} (world) of the track nearest it within
    /// the commit range (`iaf_ai::fighter::COMMIT_M`), reckoned to `now`; empty for none.
    #[func]
    fn vector(&self, now: f64, station: Vector3) -> VarDictionary {
        let Some(k) = self.gci.vector(now, vec3(station), fighter::COMMIT_M) else { return VarDictionary::new() };
        vdict! { "id" => k.id.as_str(), "pos" => vector3(k.pos), "vel" => vector3(k.vel) }
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafSite {
    /// Shared with the batteries' worker (`IafSiteWorker`) while its tick runs there: every other call waits for it.
    site: Arc<Mutex<Site>>,
}

/// A target dictionary: {id, pos, vel, nose (world), rcs (an airframe's `rcs`, else a fighter's), bays, stores,
/// cued, dlz (Vector2: max, min m), in_air, jam (its jammer's burn-through share, 0 not jamming), aim (a threat's end
/// point, world; absent for a jet)}.
/// The keys of a target dictionary (`target`), made once per call.
fn target_keys() -> Keys<13> {
    Keys::new(["dlz", "id", "pos", "vel", "nose", "rcs", "bays", "stores", "cued", "in_air", "jam", "ab", "aim"])
}

fn target(k: &Keys<13>, d: &VarDictionary) -> Target {
    let dlz: Vector2 = k.get(d, 0).try_to().unwrap_or_default();
    Target {
        id: k.get(d, 1).try_to::<GString>().unwrap_or_default().to_string(),
        pos: vec3(k.get(d, 2).try_to().unwrap_or_default()),
        vel: vec3(k.get(d, 3).try_to().unwrap_or_default()),
        nose: vec3(k.get(d, 4).try_to().unwrap_or_default()),
        rcs: if k.get(d, 5).is_nil() { site::FIGHTER } else { rcs(d, "rcs").unwrap_or(site::FIGHTER) },
        bays_open: k.get(d, 6).try_to().unwrap_or(false),
        stores: k.num(d, 7).unwrap_or(0.0) as u32,
        cued: k.get(d, 8).try_to().unwrap_or(false),
        dlz: (dlz.x.into(), dlz.y.into()),
        in_air: k.num(d, 9).unwrap_or(0.0) as u32,
        jam: k.num(d, 10).unwrap_or(0.0),
        ab: k.get(d, 11).try_to().unwrap_or(false),
        aim: k.get(d, 12).try_to::<Vector3>().ok().map(vec3),
    }
}

/// The hostile jets of one frame as targets, parsed once (`from_jets`) and shared by every battery's tick:
/// `for_site` copies them with that site's cue, launch envelope and missiles in the air. `IafSite.tick`,
/// `IafNet.tick` and `IafGci.tick` take one in place of the target dictionaries.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafTargets {
    list: Vec<Target>,
}

#[godot_api]
impl IafTargets {
    /// `jets` (target dictionaries as `IafSite.tick`'s) parsed once.
    #[func]
    fn from_jets(jets: VarArray) -> Gd<Self> {
        Gd::from_object(Self { list: parse_targets(&jets) })
    }

    /// The same targets for one site: `cued` (ids to true), `in_air` (id to the site's missiles flying at it), the
    /// envelope `dlz` (Vector2: max, min m) of each target when `per` is not empty, else `dlz` for every one.
    #[func]
    fn for_site(&self, cued: VarDictionary, in_air: VarDictionary, dlz: Vector2, per: PackedVector2Array) -> Gd<Self> {
        let list = self
            .list
            .iter()
            .enumerate()
            .map(|(i, t)| {
                let id = GString::from(t.id.as_str()).to_variant();
                let d = per.get(i).unwrap_or(dlz);
                Target {
                    cued: cued.contains_key(&id),
                    dlz: (d.x.into(), d.y.into()),
                    in_air: in_air.get(&id).and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0) as u32,
                    ..t.clone()
                }
            })
            .collect();
        Gd::from_object(Self { list })
    }
}

fn parse_targets(a: &VarArray) -> Vec<Target> {
    let tk = target_keys();
    a.iter_shared().filter_map(|v| v.try_to::<VarDictionary>().ok()).map(|d| target(&tk, &d)).collect()
}

/// Targets from an `IafTargets` or an array of target dictionaries.
fn targets_of(v: &Variant) -> Vec<Target> {
    if let Ok(t) = v.try_to::<Gd<IafTargets>>() {
        return t.bind().list.clone();
    }
    parse_targets(&v.try_to::<VarArray>().unwrap_or_default())
}

#[godot_api]
impl IafSite {
    /// A site of `kind` (s300, tor, zsu, strela, igla) centred at `pos` (world), facing `heading` (degrees), with its
    /// alternate positions (Vector3s); null for an unknown kind.
    #[func]
    fn create(kind: GString, pos: Vector3, heading: f64, alternates: VarArray) -> Option<Gd<Self>> {
        let kind = Kind::from_name(&kind.to_string())?;
        let alt: Vec<Vec3> = alternates.iter_shared().filter_map(|v| v.try_to::<Vector3>().ok()).map(vec3).collect();
        Some(Gd::from_object(Self { site: Arc::new(Mutex::new(Site::new(kind, vec3(pos), heading, &alt))) }))
    }

    /// Its parts in order: [{name, type_code, klass, search, track, rounds, reach_km (a radar's reach, else 0)}].
    #[func]
    fn parts(&self) -> VarArray {
        let spec = self.site().spec();
        spec.parts
            .iter()
            .map(|p| {
                let reach = if p.search {
                    spec.search_reach
                } else if p.track {
                    spec.track_reach
                } else {
                    0.0
                };
                vdict! {
                    "name" => p.name, "type_code" => spec.type_code, "klass" => spec.class, "search" => p.search,
                    "track" => p.track, "rounds" => i64::from(p.rounds), "reach_km" => reach / 1000.0,
                }
                .to_variant()
            })
            .collect()
    }

    /// The site's own missile (docs/ai.md §15.1, §15.8), {} for a gun: {name, generation, ir (an infrared seeker, else
    /// radar-guided), kg, power, radius (the blast's, m), motion (the physical missile's keys, `missile.rs` Physics,
    /// and its seeker's `_decoyReject`), range (Vector2: its launch envelope's max, min m), vertical (it leaves its
    /// launcher straight up)}.
    #[func]
    fn missile(&self) -> VarDictionary {
        let Some(m) = self.site().spec().missile else { return VarDictionary::new() };
        let p = m.phys;
        let motion = vdict! {
            "_motorThrust" => p.thrust, "_motorBurn" => p.burn, "_launchKg" => p.mass, "_propellantKg" => p.propellant,
            "_diameterM" => p.diameter, "_dragScale" => p.drag_scale, "_maxTime" => p.max_time, "_maxG" => p.max_g,
            "_navConstant" => p.nav, "_thrustVector" => if p.tvc { 1.0 } else { 0.0 },
            "_loft" => if p.loft { 1.0 } else { 0.0 }, "_decoyReject" => m.reject, "_divertMs2" => p.divert,
            "_thinAir" => if p.thin_air { 1.0 } else { 0.0 },
        };
        vdict! {
            "name" => m.name, "generation" => m.generation, "ir" => m.lock.is_some(), "kg" => p.mass,
            "power" => m.power, "radius" => m.blast(), "motion" => &motion,
            "range" => Vector2::new(m.range.0 as f32, m.range.1 as f32), "vertical" => m.vertical,
        }
    }

    /// Each part's ground position (world) on the terrain `ground` (Callable(Vector3) -> float or null).
    #[func]
    fn positions(&self, ground: Callable) -> VarArray {
        let ground = terrain(Some(ground));
        let site = self.site();
        (0..site.spec().parts.len()).map(|i| vector3(site.part_pos(i, &ground)).to_variant()).collect()
    }

    /// Emission control: radiate, silent or cue; false for an unknown one.
    #[func]
    fn set_emcon(&mut self, mode: GString) -> bool {
        let e = match mode.to_string().as_str() {
            "radiate" => Emcon::Radiate,
            "silent" => Emcon::Silent,
            "cue" => Emcon::Cue,
            _ => return false,
        };
        self.site().emcon = e;
        true
    }

    /// The 30N6E2 on its 40V6M tower.
    #[func]
    fn set_mast(&mut self, on: bool) {
        self.site().mast = on;
    }

    /// The areas an Israeli battery defends: [[centre (world, Vector3), radius m], …]; it engages only a threat aimed
    /// inside one (docs/ai.md §27). Empty: everything hostile.
    #[func]
    fn set_defended(&mut self, areas: VarArray) {
        self.site().defended = areas
            .iter_shared()
            .filter_map(|v| v.try_to::<VarArray>().ok())
            .filter_map(|a| Some((vec3(a.get(0)?.try_to::<Vector3>().ok()?), a.get(1)?.try_to::<f64>().ok()?)))
            .collect();
    }

    /// The crew's skill: the enemy's level (0 low, 1 medium, 2 high; docs/ai.md §17).
    #[func]
    fn set_skill(&mut self, level: i64) {
        self.site().skill = Skill::enemy(level);
    }

    /// One decision at `now` (s): `alive` per part, the hostile jets alive (target dictionaries), the terrain
    /// (Callable(Vector3) -> float or null). {search, track, tracks, launches: [[part, id]], bursts: [[part, id,
    /// rounds, the laying error (Vector2, rad: across the line of sight, up)]], parts: [each part's ground position],
    /// heading (the vehicles', their course on the move), phase}.
    #[func]
    fn tick(&mut self, now: f64, alive: VarArray, targets: Variant, ground: Callable) -> VarDictionary {
        let alive = bools(&alive);
        let targets = targets_of(&targets);
        let mut site = self.site();
        let done = with_terrain(Some(ground), |ground| site_tick(&mut site, now, &alive, &targets, ground));
        done_dict(&mut site, done, now)
    }

    /// Its track radar's reach while it can fire (m), 0 out of action.
    #[func]
    fn reach(&self, alive: VarArray) -> f64 {
        let site = self.site();
        if site.out(&bools(&alive)) { 0.0 } else { site.spec().track_reach }
    }

    /// No track radar or no launcher left (`Site::out`).
    #[func]
    fn out(&self, alive: VarArray) -> bool {
        self.site().out(&bools(&alive))
    }

    /// The standing parts in the order a salvo aims at them (`Site::aim_order`).
    #[func]
    fn aim_order(&self, alive: VarArray) -> PackedInt64Array {
        self.site().aim_order(&bools(&alive)).iter().map(|&i| i as i64).collect()
    }

    /// Its missiles in the air are still guided (`Site::guides`).
    #[func]
    fn guides(&self, alive: VarArray) -> bool {
        self.site().guides(&bools(&alive))
    }

    /// The march order now (`now` s) to its next position, its route on the roads where they serve (dev hook: a
    /// site relocates by itself after an engagement).
    #[func]
    fn relocate(&mut self, now: f64) {
        self.site().relocate(now);
    }

    /// A launch the caller could not make: its round back to `part`.
    #[func]
    fn refund(&mut self, part: i64, target: GString) {
        self.site().refund(part.max(0) as usize, &target.to_string());
    }

    /// For tests and logs: {phase, rounds (per part), engagements, at (the position index), pos (world), route (as
    /// IafConvoy's: its march's, empty in place)}.
    #[func]
    fn state(&self, now: f64) -> VarDictionary {
        let site = self.site();
        let rounds: PackedInt64Array = site.rounds.iter().map(|&r| i64::from(r)).collect();
        let route = crate::world::route_dict(&site.route);
        vdict! {
            "phase" => site.phase(now), "rounds" => &rounds, "engagements" => i64::from(site.engagements),
            "at" => site.at as i64, "pos" => vector3(site.pos),
            "route" => &route,
        }
    }
}

impl IafSite {
    /// The site, after any tick of it the worker still runs.
    fn site(&self) -> MutexGuard<'_, Site> {
        held(&self.site)
    }
}

/// A site's lock; a tick that panicked on the worker leaves it usable for the next (the panic is reported by `join`).
fn held(site: &Mutex<Site>) -> MutexGuard<'_, Site> {
    site.lock().unwrap_or_else(std::sync::PoisonError::into_inner)
}

fn bools(a: &VarArray) -> Vec<bool> {
    a.iter_shared().map(|v| v.try_to::<bool>().unwrap_or(true)).collect()
}

/// One site's decision and its parts' ground positions, made without Godot (on the worker or in `IafSite.tick`).
struct Done {
    out: site::Out,
    parts: Vec<Vec3>,
}

fn site_tick(
    site: &mut Site,
    now: f64,
    alive: &[bool],
    targets: &[Target],
    ground: &dyn Fn(Vec3) -> Option<f64>,
) -> Done {
    let out = site.tick(now, alive, targets, ground);
    let parts = (0..site.spec().parts.len()).map(|i| site.part_pos(i, ground)).collect();
    Done { out, parts }
}

/// `IafSite.tick`'s dictionary for a decision; a march ordered by it gets its route on the roads here.
fn done_dict(site: &mut Site, d: Done, now: f64) -> VarDictionary {
    if site.replan {
        // The march order: its route on the roads where they serve, as a convoy's (IafConvoy).
        let to = site.positions[site.at];
        let (a, b) = ([site.pos.x, site.pos.y], [to.x, to.y]);
        let road =
            crate::roads::route_graph(a, b, CONVOY_CLASS).and_then(|r| r.route(a, b, CONVOY_CLASS)).unwrap_or_default();
        site.reroute(&road);
    }
    let out = d.out;
    let parts: VarArray = d.parts.iter().map(|&p| vector3(p).to_variant()).collect();
    let tracks: PackedStringArray = out.tracks.iter().map(|s| GString::from(s.as_str())).collect();
    let launches: VarArray = out.launches.iter().map(|(p, id)| varray![*p as i64, id.as_str()].to_variant()).collect();
    let bursts: VarArray = out
        .bursts
        .iter()
        .map(|(p, id, n, e)| {
            varray![*p as i64, id.as_str(), i64::from(*n), Vector2::new(e[0] as f32, e[1] as f32)].to_variant()
        })
        .collect();
    vdict! {
        "search" => out.search, "track" => out.track, "tracks" => &tracks, "launches" => &launches,
        "sighted" => out.sighted.as_deref().unwrap_or(""),
        "bursts" => &bursts, "parts" => &parts, "heading" => site.course, "phase" => site.phase(now),
    }
}

/// One battery's tick for the worker: its site, its parts alive, its targets, and whether it is one of the layered
/// batteries (each takes the interceptors the layers before it in the same batch launch as already flying).
struct Job {
    site: Arc<Mutex<Site>>,
    alive: Vec<bool>,
    targets: Vec<Target>,
    layer: bool,
}

/// The jobs in order, as `IafSite.tick` would run them one after the other: a layered battery's targets count the
/// launches of the layered batteries before it in the batch (as it read their missiles in the air when each tick
/// launched at once).
fn run_jobs(jobs: Vec<Job>, now: f64, ground: &dyn Fn(Vec3) -> Option<f64>) -> Vec<Done> {
    let mut sites: Vec<_> = jobs.iter().map(|j| held(&j.site)).collect();
    run_locked(&jobs, &mut sites, now, ground)
}

fn run_locked(
    jobs: &[Job],
    sites: &mut [MutexGuard<'_, Site>],
    now: f64,
    ground: &dyn Fn(Vec3) -> Option<f64>,
) -> Vec<Done> {
    let mut launched: HashMap<String, u32> = HashMap::new();
    let mut done = Vec::with_capacity(jobs.len());
    for (j, site) in jobs.iter().zip(sites.iter_mut()) {
        let d = if j.layer && !launched.is_empty() {
            let targets: Vec<Target> = j
                .targets
                .iter()
                .map(|t| Target { in_air: t.in_air + launched.get(&t.id).copied().unwrap_or(0), ..t.clone() })
                .collect();
            site_tick(site, now, &j.alive, &targets, ground)
        } else {
            site_tick(site, now, &j.alive, &j.targets, ground)
        };
        if j.layer {
            for (_, id) in &d.out.launches {
                *launched.entry(id.clone()).or_default() += 1;
            }
        }
        done.push(d);
    }
    done
}

/// The batteries' ticks of one frame on a thread of their own, their decisions applied in the next frame
/// (campaign-plan.md §16.6). `start` hands the frame's due sites over and returns once the thread holds them and the
/// terrain (so the samples are the ones of this frame, whatever is streamed meanwhile); `finish` waits for the thread
/// and returns each site's `IafSite.tick` dictionary. With a terrain other than the mission's (a test's callable),
/// the ticks run in `start` itself and `finish` returns them the same way.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafSiteWorker {
    sites: Vec<Gd<IafSite>>,
    now: f64,
    thread: Option<std::thread::JoinHandle<Vec<Done>>>,
    done: Vec<Done>,
}

#[godot_api]
impl IafSiteWorker {
    /// The ticks at `now` of `jobs` ([[site (IafSite), its parts alive (bools), its targets (IafTargets or target
    /// dictionaries), layered (bool)]], in order) on the terrain `ground`; a batch still pending is finished first.
    #[func]
    fn start(&mut self, now: f64, jobs: VarArray, ground: Callable) {
        self.join();
        let mut list = Vec::new();
        self.sites.clear();
        for v in jobs.iter_shared() {
            let m = v.try_to::<VarArray>().unwrap_or_default();
            let Some(site) = m.get(0).and_then(|v| v.try_to::<Gd<IafSite>>().ok()) else { continue };
            list.push(Job {
                site: site.bind().site.clone(),
                alive: bools(&m.get(1).and_then(|v| v.try_to().ok()).unwrap_or_default()),
                targets: targets_of(&m.get(2).unwrap_or_default()),
                layer: m.get(3).and_then(|v| v.try_to().ok()).unwrap_or(false),
            });
            self.sites.push(site);
        }
        self.now = now;
        let field = ground.is_valid() && ground.method_name().is_some_and(|m| m == "mission_ground");
        if !field {
            self.done = with_terrain(Some(ground), |g| run_jobs(list, now, g));
            return;
        }
        let (ready, wait) = std::sync::mpsc::channel();
        let busy = crate::workers::Busy::start();
        self.thread = Some(std::thread::spawn(move || {
            let _busy = busy;
            let field = crate::heights::FIELD.read().unwrap();
            let scenery = crate::scenery::SCENERY.read().unwrap();
            let mut sites: Vec<_> = list.iter().map(|j| held(&j.site)).collect();
            let _ = ready.send(());
            run_locked(&list, &mut sites, now, &|p| crate::world::field_ground(&field, &scenery, p))
        }));
        // Returns once the thread holds the sites and the terrain (or has ended).
        let _ = wait.recv();
    }

    /// The pending batch's decisions, one `IafSite.tick` dictionary per site in `start`'s order (waits for the thread);
    /// [] when none is pending.
    #[func]
    fn finish(&mut self) -> VarArray {
        self.join();
        let done = std::mem::take(&mut self.done);
        let sites = std::mem::take(&mut self.sites);
        sites.iter().zip(done).map(|(g, d)| done_dict(&mut g.bind().site(), d, self.now).to_variant()).collect()
    }
}

impl IafSiteWorker {
    fn join(&mut self) {
        if let Some(t) = self.thread.take() {
            self.done = t.join().unwrap_or_else(|_| {
                godot_error!("IafSiteWorker: a battery's tick failed; its batch is dropped");
                Vec::new()
            });
        }
    }
}

impl Drop for IafSiteWorker {
    fn drop(&mut self) {
        self.join();
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafNet {
    net: Net,
}

#[godot_api]
impl IafNet {
    /// An 83M6E2 network whose 64N6E2 search radar stands at `radar` (world).
    #[func]
    fn create(radar: Vector3) -> Gd<Self> {
        Gd::from_object(Self { net: Net::new(vec3(radar)) })
    }

    /// The jets the network's fighters hold in their radars this tick: ids (their tracks cue the sites).
    #[func]
    fn set_shared(&mut self, ids: PackedStringArray) {
        self.net.shared = ids.as_slice().iter().map(|s| s.to_string()).collect();
    }

    /// Its parts, as `IafSite.parts`: the 64N6E2 search radar (the S-300's RWR symbol) and the 54K6E2 command post.
    #[func]
    fn parts() -> VarArray {
        let s = Kind::S300.spec();
        let radar = vdict! {
            "name" => net::PARTS[0], "type_code" => s.type_code, "klass" => s.class, "search" => true,
            "track" => false, "rounds" => 0, "reach_km" => net::REACH / 1000.0,
        };
        let post = vdict! {
            "name" => net::PARTS[1], "type_code" => s.type_code, "klass" => s.class, "search" => false, "track" => false,
            "rounds" => 0, "reach_km" => 0.0,
        };
        varray![&radar, &post]
    }

    /// One decision at `now` (s), before the sites' ticks: the radar and the post alive, the members ([site
    /// (IafSite), its parts alive (bools), its targets (target dictionaries as `IafSite.tick`, each with that site's
    /// envelope)]), the terrain (Callable(Vector3) -> float or null). Each member's cues (target ids); all empty, the
    /// sites autonomous, while the radar or the post is lost. A member that is no site, or a site listed again, gets
    /// none.
    #[func]
    fn tick(&mut self, now: f64, radar_alive: bool, post_alive: bool, members: VarArray, ground: Callable) -> VarArray {
        let n = members.len();
        let mut gds: Vec<Gd<IafSite>> = Vec::new();
        let mut at = Vec::new();
        let mut alive: Vec<Vec<bool>> = Vec::new();
        let mut targets: Vec<Vec<Target>> = Vec::new();
        for (k, v) in members.iter_shared().enumerate() {
            let m = v.try_to::<VarArray>().unwrap_or_default();
            let Some(site) = m.get(0).and_then(|v| v.try_to::<Gd<IafSite>>().ok()) else { continue };
            if gds.iter().any(|g| g.instance_id() == site.instance_id()) {
                continue;
            }
            let list = |i: usize| m.get(i).and_then(|v| v.try_to::<VarArray>().ok()).unwrap_or_default();
            gds.push(site);
            at.push(k);
            alive.push(list(1).iter_shared().map(|v| v.try_to::<bool>().unwrap_or(true)).collect());
            targets.push(targets_of(&m.get(2).unwrap_or_default()));
        }
        let ground = terrain(Some(ground));
        let shared: Vec<_> = gds.iter().map(|g| g.bind().site.clone()).collect();
        let mut guards: Vec<_> = shared.iter().map(|s| held(s)).collect();
        let mut members: Vec<Member> = guards
            .iter_mut()
            .zip(&alive)
            .zip(&targets)
            .map(|((g, alive), targets)| Member { site: g, alive, targets })
            .collect();
        let cues = self.net.tick(now, radar_alive, post_alive, &mut members, &ground);
        let mut out = vec![PackedStringArray::new(); n];
        for (k, c) in at.into_iter().zip(cues) {
            out[k] = c.iter().map(|s| GString::from(s.as_str())).collect();
        }
        out.iter().map(|c| c.to_variant()).collect()
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafSalvo {
    salvo: Salvo,
}

#[godot_api]
impl IafSalvo {
    /// `count` drones of the Shahed-136 class along `route` (world Vector3s; the last is the end point on the ground),
    /// `agl` m above the terrain (0: the type's; clamped to its band), launched `interval` s apart (< 0: the type's);
    /// null for a route of fewer than two points.
    #[func]
    fn create(route: VarArray, count: i64, agl: f64, interval: f64) -> Option<Gd<Self>> {
        let route: Vec<Vec3> = route.iter_shared().filter_map(|v| v.try_to::<Vector3>().ok()).map(vec3).collect();
        let s = &SHAHED_136;
        let agl = if agl > 0.0 { agl } else { s.agl };
        let interval = if interval < 0.0 { s.interval } else { interval };
        let salvo = Salvo::new(s, &route, count.max(0) as usize, agl, interval)?;
        Some(Gd::from_object(Self { salvo }))
    }

    /// The type's radar cross-section, as an airframe's `rcs` (the player's radar reads it from the entity).
    #[func]
    fn rcs() -> VarDictionary {
        rcs_dict(&SHAHED_136.rcs)
    }

    /// As `create`, of the type placed as `kind` (SHAHED-136, SHAHED-238, PAVEH, QUDS: campaign-plan.md §16.1); null
    /// for an unknown type.
    #[func]
    fn create_kind(kind: GString, route: VarArray, count: i64, agl: f64, interval: f64) -> Option<Gd<Self>> {
        let s = drone::Spec::named(&kind.to_string())?;
        let route: Vec<Vec3> = route.iter_shared().filter_map(|v| v.try_to::<Vector3>().ok()).map(vec3).collect();
        let agl = if agl > 0.0 { agl } else { s.agl };
        let interval = if interval < 0.0 { s.interval } else { interval };
        let salvo = Salvo::new(s, &route, count.max(0) as usize, agl, interval)?;
        Some(Gd::from_object(Self { salvo }))
    }

    /// Its type's radar cross-section, as `rcs`.
    #[func]
    fn type_rcs(&self) -> VarDictionary {
        rcs_dict(&self.salvo.spec.rcs)
    }

    /// Advances `dt` s on the terrain `ground` (Callable(Vector3) -> float or null), then places each flying drone
    /// whose entity of `ents` (drones.gd, null before its launch) still holds "drone", as drones.gd `_place` does:
    /// its world, vel, heading and alt set as terrain_view.gd `mission_entity_moved` with `field_ground` does (scene
    /// = world less `origin`, the terrain's `world_origin`; kept off the ground, put on it only within 10 m), pushed
    /// into `store` (the runtime's `IafEntities`; null none), its node moved and turned. [phase (wait, cruise, dive,
    /// impact, down), pos (world), heading]: the drones in launch order, an array each.
    #[func]
    fn step_placed(
        &mut self,
        dt: f64,
        ground: Callable,
        ents: VarArray,
        origin: Vector2,
        mut store: Option<Gd<IafEntities>>,
    ) -> VarArray {
        let ground = terrain(Some(ground));
        self.salvo.step(dt.max(0.0), &ground);
        let mut store = store.as_mut().map(|s| s.bind_mut());
        let k = Keys::new(["world", "vel", "heading", "alt", "node", "key", "drone"]);
        let d = &self.salvo.drones;
        for (i, e) in ents.iter_shared().enumerate() {
            let (Some(d), Ok(mut e)) = (d.get(i), e.try_to::<VarDictionary>()) else { continue };
            if matches!(d.phase.name(), "wait" | "down") || !e.contains_key(&k.0[6]) {
                continue;
            }
            let (w, v, heading) = (vector3(d.pos), vector3(d.vel), d.heading());
            e.set(&k.0[0], w);
            e.set(&k.0[1], v);
            e.set(&k.0[2], heading);
            let mut pos = Vector3::new(w.x - origin.x, w.z, -(w.y - origin.y));
            if let Some(g) = crate::heights::FIELD.read().unwrap().height(vec3(w))
                && f64::from(pos.y) <= g + 10.0
            {
                pos.y = g as f32;
            }
            e.set(&k.0[3], f64::from(pos.y));
            if let Some(st) = store.as_mut() {
                let key = k.get(&e, 5).try_to::<GString>().unwrap_or_default().to_string();
                st.set_place(&key, w, Some(f64::from(pos.y)), v.to_variant(), heading);
            }
            if let Ok(mut node) = k.get(&e, 4).try_to::<Gd<godot::classes::Node3D>>() {
                node.set_position(pos);
                node.set_rotation(Vector3::new(d.pitch().to_radians() as f32, -heading.to_radians() as f32, 0.0));
            }
        }
        let phase: PackedStringArray = d.iter().map(|d| GString::from(d.phase.name())).collect();
        let pos: PackedVector3Array = d.iter().map(|d| vector3(d.pos)).collect();
        let heading: PackedFloat64Array = d.iter().map(|d| d.heading()).collect();
        varray![&phase, &pos, &heading]
    }

    /// Drone `i` now: [pos, vel (world), heading, pitch (degrees)]; [] none.
    #[func]
    fn drone(&self, i: i64) -> VarArray {
        let Some(d) = usize::try_from(i).ok().and_then(|i| self.salvo.drones.get(i)) else { return VarArray::new() };
        varray![vector3(d.pos), vector3(d.vel), d.heading(), d.pitch()]
    }

    /// The game destroyed drone `i`: it flies no more.
    #[func]
    fn down(&mut self, i: i64) {
        self.salvo.down(i.max(0) as usize);
    }
}

/// A cross-section as an airframe's `rcs`.
fn rcs_dict(r: &iaf_flight::airframe::Rcs) -> VarDictionary {
    vdict! {
        "front_m2" => r.front_m2, "side_m2" => r.side_m2, "rear_m2" => r.rear_m2, "bays_open_m2" => r.bays_open_m2,
        "store_m2" => r.store_m2,
    }
}

/// A ballistic missile on its descending arc (`iaf_ai::ballistic`, docs/ai.md §27) for `shared/ai/ballistic.gd`.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafBallistic {
    body: Body,
}

#[godot_api]
impl IafBallistic {
    /// A missile of the type placed as `kind` (EMAD, GHADR-1, KHEIBAR SHEKAN) landing on `aim` (world, on the ground),
    /// coming from `from_deg` (degrees from north), placed at the top of its arc; null for an unknown type.
    #[func]
    fn create(kind: GString, aim: Vector3, from_deg: f64) -> Option<Gd<Self>> {
        let spec = ballistic::Spec::named(&kind.to_string())?;
        Some(Gd::from_object(Self { body: Body::aimed(spec, vec3(aim), from_deg) }))
    }

    /// Advances `dt` s on the terrain `ground` (Callable(Vector3) -> float or null): {phase (flight, impact, down),
    /// pos, vel (world), to_impact (s), glow: its re-entry glow (brightness 0..1, tail m; `iaf_avionics::fx::reentry`)}.
    #[func]
    fn step(&mut self, dt: f64, ground: Callable) -> VarDictionary {
        let ground = terrain(Some(ground));
        self.body.step(dt, &ground);
        let b = &self.body;
        let glow = iaf_avionics::fx::reentry(b.vel.length(), b.pos.z);
        vdict! {
            "phase" => b.phase.name(), "pos" => vector3(b.pos), "vel" => vector3(b.vel), "to_impact" => b.to_impact(),
            "glow" => Vector2::new(glow[0] as f32, glow[1] as f32),
        }
    }

    /// `step` for every body of `bodies` with its entity of `ents` (ballistic.gd), placed as `_place` did and
    /// terrain_view.gd `mission_entity_moved` with `field_ground`: each entity's world, vel, heading and alt set, its
    /// node moved in one transform write (scene = world less `origin`, the terrain's `world_origin`; pitched and
    /// turned along its velocity above 1 m/s), and pushed into `store` (the runtime's `IafEntities`; null none).
    /// [phases (PackedStringArray), glows (PackedVector2Array)].
    #[func]
    fn step_all(
        bodies: VarArray,
        ents: VarArray,
        dt: f64,
        ground: Callable,
        origin: Vector2,
        mut store: Option<Gd<crate::entities::IafEntities>>,
    ) -> VarArray {
        let ground = terrain(Some(ground));
        let mut store = store.as_mut().map(|s| s.bind_mut());
        let k = Keys::new(["world", "vel", "heading", "alt", "node", "key"]);
        let mut phases = PackedStringArray::new();
        let mut glows = PackedVector2Array::new();
        for (b, e) in bodies.iter_shared().zip(ents.iter_shared()) {
            let (Ok(mut b), Ok(mut e)) = (b.try_to::<Gd<Self>>(), e.try_to::<VarDictionary>()) else {
                phases.push("down");
                glows.push(Vector2::ZERO);
                continue;
            };
            let mut bind = b.bind_mut();
            let b = &mut bind.body;
            b.step(dt, &ground);
            let glow = iaf_avionics::fx::reentry(b.vel.length(), b.pos.z);
            phases.push(b.phase.name());
            glows.push(Vector2::new(glow[0] as f32, glow[1] as f32));
            let (w, v) = (vector3(b.pos), vector3(b.vel));
            // As GDScript's float math on the Vector3's 32-bit components.
            let heading = f64::from(v.x).atan2(f64::from(v.y)).to_degrees();
            e.set(&k.0[0], w);
            e.set(&k.0[1], v);
            e.set(&k.0[2], heading);
            let mut pos = Vector3::new(w.x - origin.x, w.z, -(w.y - origin.y));
            // Airborne: kept off the ground, put on it only within 10 m.
            if let Some(g) = crate::heights::FIELD.read().unwrap().height(vec3(w))
                && f64::from(pos.y) <= g + 10.0
            {
                pos.y = g as f32;
            }
            e.set(&k.0[3], f64::from(pos.y));
            if let Some(st) = store.as_mut() {
                let key = k.get(&e, 5).try_to::<GString>().unwrap_or_default().to_string();
                st.set_place(&key, w, Some(f64::from(pos.y)), v.to_variant(), heading);
            }
            let node = k.get(&e, 4);
            if !node.booleanize() {
                continue;
            }
            let Ok(mut node) = node.try_to::<Gd<godot::classes::Node3D>>() else { continue };
            if v.length() > 1.0 {
                let r = Vector3::new(
                    f64::from(v.z).atan2(f64::from(Vector2::new(v.x, v.y).length())) as f32,
                    -heading.to_radians() as f32,
                    0.0,
                );
                let basis = Basis::from_euler(EulerOrder::YXZ, r) * Basis::from_scale(node.get_scale());
                node.set_transform(Transform3D::new(basis, pos));
            } else {
                node.set_position(pos);
            }
        }
        varray![&phases, &glows]
    }

    /// From its placing to its landing (s).
    #[func]
    fn flight(&self) -> f64 {
        self.body.flight
    }

    /// Its aim point (world).
    #[func]
    fn aim(&self) -> Vector3 {
        vector3(self.body.aim)
    }

    /// Its radar cross-section, as an airframe's `rcs`.
    #[func]
    fn rcs(&self) -> VarDictionary {
        rcs_dict(&self.body.spec.rcs)
    }

    /// The game destroyed it.
    #[func]
    fn down(&mut self) {
        self.body.down();
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafTargetDrone {
    drone: Drone,
}

#[godot_api]
impl IafTargetDrone {
    /// The target drone flying under the brain record whose actions' codes are `actions` (brain.gd's rules); null
    /// when that is not a target drone's brain.
    #[func]
    fn create(actions: PackedInt64Array) -> Option<Gd<Self>> {
        let kind = DroneKind::of_actions(actions.as_slice())?;
        Some(Gd::from_object(Self { drone: Drone::new(kind) }))
    }

    /// Its kind: route, radar, evade.
    #[func]
    fn kind(&self) -> GString {
        match self.drone.kind {
            DroneKind::Route => "route",
            DroneKind::Radar => "radar",
            DroneKind::Evade => "evade",
        }
        .into()
    }

    /// A decision is due at `now` (s); then `scans` (pick the best air contact first) and `mode`.
    #[func]
    fn due(&mut self, now: f64) -> bool {
        self.drone.due(now)
    }

    #[func]
    fn scans(&self) -> bool {
        self.drone.scans()
    }

    /// Its autopilot loop this decision: `range_m` to its contact alive (< 0: none), `roll` 0..100 at random.
    #[func]
    fn mode(&self, range_m: f64, roll: i64) -> i64 {
        self.drone.mode((range_m >= 0.0).then_some(range_m), roll.clamp(0, 100) as u32) as i64
    }
}

/// The host's pylons, 4 values each (type, GPS, count, id).
fn pylons_of(a: &PackedInt64Array) -> Vec<Pylon> {
    a.as_slice()
        .as_chunks::<4>()
        .0
        .iter()
        .map(|&[kind, gps, count, id]| Pylon { kind, gps: gps != 0, count, id })
        .collect()
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafConvoy {
    convoy: Convoy,
}

/// A convoy keeps to roads of this class and the more important ones (tertiary; the route's cost per class prefers
/// the big ones, iaf_avionics::roads).
const CONVOY_CLASS: u8 = iaf_avionics::roads::CLASS_TERTIARY;

#[godot_api]
impl IafConvoy {
    /// A column of the unit records `ids` (head first: target_t72, target_ural) from `from` to `to` (world; z
    /// ignored): on the roads (IafRoads, opened) where they serve, else across country; its tail at `from`. Null
    /// without a known vehicle.
    #[func]
    fn create(ids: PackedStringArray, from: Vector3, to: Vector3) -> Option<Gd<Self>> {
        let specs: Vec<_> = ids.as_slice().iter().filter_map(|id| convoy::spec(&id.to_string())).collect();
        let (a, b) = ([from.x as f64, from.y as f64], [to.x as f64, to.y as f64]);
        let road =
            crate::roads::route_graph(a, b, CONVOY_CLASS).and_then(|r| r.route(a, b, CONVOY_CLASS)).unwrap_or_default();
        let convoy = Convoy::new(&specs, Route::plan(a, b, &road))?;
        Some(Gd::from_object(Self { convoy }))
    }

    /// The route: {points (PackedVector2Array, world), road (per segment), length (m)}.
    #[func]
    fn route(&self) -> VarDictionary {
        crate::world::route_dict(&self.convoy.route)
    }

    /// A blast at the world point `at` at `now` (s): within reach of a vehicle the convoy scatters; true when it did.
    #[func]
    fn alarm(&mut self, now: f64, at: Vector3) -> bool {
        self.convoy.alarm(now, vec3(at))
    }

    /// The game destroyed vehicle `i`: it stays where it is.
    #[func]
    fn down(&mut self, i: i64) {
        self.convoy.down(i.max(0) as usize);
    }

    /// The phase: move, scatter, rejoin, arrived.
    #[func]
    fn phase(&self) -> GString {
        self.convoy.phase.name().into()
    }

    /// Advances `dt` s at `now` on the terrain `ground` (Callable(Vector3) -> float or null): each vehicle head first
    /// {id, alive, pos, vel (world), heading, pitch (degrees), roll (how far its left and right wheels or track have
    /// run, m)}.
    #[func]
    fn step(&mut self, now: f64, dt: f64, ground: Callable) -> VarArray {
        let ground = terrain(Some(ground));
        self.convoy.step(now, dt.max(0.0), &ground);
        self.convoy
            .vehicles
            .iter()
            .map(|v| {
                vdict! {
                    "id" => v.spec.id, "alive" => v.alive, "pos" => vector3(v.pos), "vel" => vector3(v.vel),
                    "heading" => v.heading, "pitch" => v.pitch, "roll" => crate::world::v2(v.roll),
                }
                .to_variant()
            })
            .collect()
    }
}

/// `IafTel`: a ballistic-missile launcher on a launcher hunt (`iaf_ai::launcher`, docs/ai.md §29) for
/// `modern-iaf/flight/range.gd`.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafTel {
    tel: launcher::Tel,
}

#[godot_api]
impl IafTel {
    /// A TEL hidden at `hide` (world; z ignored) that comes out at `out_s` (s, the runtime's clock) to its launch point
    /// toward `toward` (degrees from north, its missiles' course), with `rounds`.
    #[func]
    fn create(hide: Vector3, out_s: f64, rounds: i64, toward: f64) -> Gd<Self> {
        let h = [f64::from(hide.x), f64::from(hide.y)];
        let tel = launcher::Tel::new(h, launcher::pad(h, toward), out_s, rounds.max(0) as u32, toward);
        Gd::from_object(Self { tel })
    }

    /// The game destroyed it: it stays where it is.
    #[func]
    fn down(&mut self) {
        self.tel.down();
    }

    /// Advances `dt` s at `now` on the terrain `ground` (Callable(Vector3) -> float or null): {stage (hidden, out,
    /// set_up, stow, back, down), shown, fired (this step), pos, vel (world), heading, pitch (degrees), rounds, erector,
    /// stand (degrees up from their travel place; the missile rides on the stand), loaded (its missile on it), boost
    /// (its missile's boost: {pos, vel, age}, or null)}.
    #[func]
    fn step(&mut self, now: f64, dt: f64, ground: Callable) -> VarDictionary {
        let ground = terrain(Some(ground));
        let fired = self.tel.step(now, dt.max(0.0), &ground);
        let t = &self.tel;
        let boost = t.boost.map_or(Variant::nil(), |b| {
            vdict! {"pos" => vector3(b.pos), "vel" => vector3(b.vel), "age" => b.age}.to_variant()
        });
        vdict! {
            "stage" => t.stage.name(), "shown" => t.shown(), "fired" => fired, "pos" => vector3(t.pos),
            "vel" => vector3(t.vel), "heading" => t.heading, "pitch" => t.pitch, "rounds" => i64::from(t.rounds),
            "erector" => t.erector, "stand" => t.stand, "loaded" => t.loaded, "boost" => &boost,
        }
    }
}

/// `IafFreeCombat`: Scramble's rules (`iaf_ai::free_combat`, docs/ai.md §23) for the front end's Scramble screen,
/// `modern-iaf/flight/fly.gd` and `modern-iaf/flight/free_combat.gd`. A setup is {cap_pairs, late_pairs (ints),
/// sam_net, shorad, drones, convoy (bools)}.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafFreeCombat {}

fn free_setup(d: &VarDictionary) -> free_combat::Setup {
    let pairs = |k: &str| num(d, k).unwrap_or(0.0).clamp(0.0, f64::from(free_combat::MAX_PAIRS)) as u8;
    let on = |k: &str| get::<bool>(d, k).unwrap_or(false);
    free_combat::Setup {
        cap_pairs: pairs("cap_pairs"),
        late_pairs: pairs("late_pairs"),
        sam_net: on("sam_net"),
        shorad: on("shorad"),
        drones: on("drones"),
        convoy: on("convoy"),
    }
}

#[godot_api]
impl IafFreeCombat {
    /// The name of the fight's place drawn from `seed`, within reach of the player's `home` (world).
    #[func]
    fn area(seed: i64, home: Vector3) -> GString {
        free_combat::area(seed as u64, vec3(home)).name.into()
    }

    /// The place `name`: {at (world, the fight's centre on the ground), side (deg, the bearing the enemy fighters come
    /// from and leave on)}; empty for no place of that name.
    #[func]
    fn place(name: GString) -> VarDictionary {
        Area::named(&name.to_string())
            .map_or_else(VarDictionary::new, |a| vdict! {"at" => vector3(a.at), "side" => a.side_deg})
    }

    /// Scramble's tanker drawn from `seed` for a fight at `area` (world): {kind (kc46, reem), anchor (world, the inbound
    /// leg's start), course (deg), leg (m)}; empty: no tanker on this flight.
    #[func]
    fn tanker(seed: i64, area: Vector3) -> VarDictionary {
        free_combat::tanker(seed as u64, vec3(area)).map_or_else(VarDictionary::new, |(k, t)| {
            let anchor = Vector3::new(t.anchor.x as f32, t.anchor.y as f32, 0.0);
            vdict! {"kind" => k, "anchor" => anchor, "course" => t.course.to_degrees(), "leg" => t.leg}
        })
    }

    /// The runway start of a flight of `count` at the lineup point `lineup` (world) facing `heading` (deg): one {pos
    /// (world, the lineup's height), heading} per jet, the lead first, lined up in pairs.
    #[func]
    fn runway_start(lineup: Vector3, heading: f64, count: i64) -> VarArray {
        free_combat::runway_start(vec3(lineup), heading, count.max(1) as usize)
            .into_iter()
            .map(|[x, y, h]| vdict! {"pos" => Vector3::new(x as f32, y as f32, lineup.z), "heading" => h}.to_variant())
            .collect()
    }

    /// The enemy drawn from `seed` at enemy skill `skill` (0..2): a setup with its `task` (cap, drones, convoy, sam).
    #[func]
    fn roll(seed: i64, skill: i64) -> VarDictionary {
        let (s, task) = free_combat::roll(seed as u64, skill);
        vdict! {
            "cap_pairs" => i64::from(s.cap_pairs), "late_pairs" => i64::from(s.late_pairs), "sam_net" => s.sam_net,
            "shorad" => s.shorad, "drones" => s.drones, "convoy" => s.convoy, "task" => task.name()
        }
    }

    /// The air start of a flight of `count` for a fight at `area` from the player's `home` among the
    /// theatre's `bases` (world): one {pos (world, the start's height), heading} per jet, the lead first.
    #[func]
    fn air_start(home: Vector3, area: Vector3, bases: PackedVector3Array, count: i64) -> VarArray {
        let bases: Vec<Vec3> = bases.as_slice().iter().map(|&b| vec3(b)).collect();
        free_combat::air_start(vec3(home), vec3(area), &bases, count.max(1) as usize)
            .into_iter()
            .map(|[x, y, h]| {
                let pos = Vector3::new(x as f32, y as f32, free_combat::START_ALT as f32);
                vdict! {"pos" => pos, "heading" => h}.to_variant()
            })
            .collect()
    }

    /// `min` stepped by `hours` hours and `steps` five-minute steps, round the clock.
    #[func]
    fn time_step(min: i64, hours: i64, steps: i64) -> i64 {
        free_combat::time_step(min, hours * free_combat::HOUR_STEP + steps * free_combat::MINUTE_STEP)
    }

    /// The start time as 24-hour military time HHMM ("0630").
    #[func]
    fn clock(min: i64) -> GString {
        GString::from(&free_combat::clock(min))
    }

    /// The flight's start time (minutes after local midnight): the set `min`, or drawn from `seed` with `random`.
    #[func]
    fn start_time(seed: i64, random: bool, min: i64) -> i64 {
        free_combat::start_time(seed as u64, random, min)
    }

    /// Israel's clock on `year`-`month`-`day`, hours ahead of UTC (3 on summer time, else 2).
    #[func]
    fn utc_offset(year: i64, month: i64, day: i64) -> f64 {
        free_combat::utc_offset(year, month, day)
    }

    /// The month (x, 1 to 12) and its day (y) of day `doy` of `year`.
    #[func]
    fn month_day(year: i64, doy: i64) -> Vector2i {
        let (m, d) = free_combat::month_day(year, doy);
        Vector2i::new(m as i32, d as i32)
    }

    /// The Scramble's date `doy` of `year` stepped by `days` days, then `months` months, round the year.
    #[func]
    fn date_step(year: i64, doy: i64, days: i64, months: i64) -> i64 {
        free_combat::date_step(year, doy, days, months)
    }

    /// The flight's day of `year`: the set `doy`, or drawn from `seed` with `random`.
    #[func]
    fn start_day(seed: i64, random: bool, year: i64, doy: i64) -> i64 {
        free_combat::start_day(seed as u64, random, year, doy)
    }

    /// The day of the year of `year`-`month`-`day` (1 for 1 January).
    #[func]
    fn day_of_year(year: i64, month: i64, day: i64) -> i64 {
        free_combat::day_of_year(year, month, day)
    }

    /// The AWACS's task call is due `airborne_s` after the player's jet left the ground, `since_s` after the last.
    #[func]
    fn task_due(airborne_s: f64, since_s: f64) -> bool {
        free_combat::task_due(airborne_s, since_s)
    }

    /// The AWACS's call of task `task` to `callsign` (the player's formation name) at `player` for its target at
    /// `target` (world): [template, its %S particles]; [] for an unknown task.
    #[func]
    fn task_call(task: GString, callsign: GString, player: Vector3, target: Vector3) -> VarArray {
        let Some(t) = free_combat::Task::from_name(&task.to_string()) else {
            return VarArray::new();
        };
        let (template, args) = free_combat::task_call(t, &callsign.to_string(), vec3(player), vec3(target));
        let args: PackedStringArray = args.iter().map(GString::from).collect();
        varray![template, &args]
    }

    /// Where the late pair `n` for `station` at the place `area` starts with the player at `player` (world): {jets [2],
    /// heading}; empty for no place of that name.
    #[func]
    fn late_start(n: i64, area: GString, station: Vector3, player: Vector3) -> VarDictionary {
        let Some(a) = Area::named(&area.to_string()) else { return VarDictionary::new() };
        let (jets, heading) = free_combat::late_start(n.clamp(0, 255) as u8, a, vec3(station), vec3(player));
        let j: VarArray = jets.iter().map(|&v| vector3(v).to_variant()).collect();
        vdict! {"jets" => &j, "heading" => heading}
    }

    /// The enemy of `setup` round the fight's place `area` (its name) facing the player's `home` (world), in
    /// placing order: each {kind: site (kind, pos, heading), net (radar, post, heading), cap (jets [2], heading,
    /// station), late (n, station: `late_start`'s), convoy (from, to), drones (route, count, interval)}. Empty for no
    /// place of that name.
    #[func]
    fn plan(setup: VarDictionary, home: Vector3, area: GString) -> VarArray {
        use free_combat::Spawn;
        let Some(a) = Area::named(&area.to_string()) else { return VarArray::new() };
        free_combat::plan(&free_setup(&setup), vec3(home), a)
            .into_iter()
            .map(|s| {
                match s {
                    Spawn::Site { kind, pos, heading } => {
                        vdict! {"kind" => "site", "site" => kind, "pos" => vector3(pos), "heading" => heading}
                    }
                    Spawn::Net { radar, post, heading } => {
                        vdict! {"kind" => "net", "radar" => vector3(radar), "post" => vector3(post), "heading" => heading}
                    }
                    Spawn::Cap { jets, heading, station } => {
                        let j: VarArray = jets.iter().map(|&v| vector3(v).to_variant()).collect();
                        vdict! {"kind" => "cap", "jets" => &j, "heading" => heading, "station" => vector3(station)}
                    }
                    Spawn::Late { n, station } => {
                        vdict! {"kind" => "late", "n" => i64::from(n), "station" => vector3(station)}
                    }
                    Spawn::Convoy { from, to } => vdict! {"kind" => "convoy", "from" => vector3(from), "to" => vector3(to)},
                    Spawn::Drones { route, count, interval } => {
                        let r: VarArray = route.iter().map(|&v| vector3(v).to_variant()).collect();
                        vdict! {"kind" => "drones", "route" => &r, "count" => i64::from(count), "interval" => interval}
                    }
                }
                .to_variant()
            })
            .collect()
    }
}

/// `IafAggressor`: the training round against an aggressor F-16 with simulated shots (`iaf_ai::aggressor`, docs/ai.md
/// §26) for `shared/ai/aggressor.gd`. A side is 0 the player, 1 the aggressor; a call {from (side), id}.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafAggressor {
    round: Option<Round>,
}

fn side(s: i64) -> Side {
    if s == 0 { Side::Player } else { Side::Aggressor }
}

fn start_dict(s: aggressor::Start) -> VarDictionary {
    vdict! {"pos" => vector3(s.pos), "heading" => s.heading, "speed" => s.speed}
}

#[godot_api]
impl IafAggressor {
    /// The training floor (m above the ground): either jet below it knocks the engagement off.
    #[func]
    fn floor() -> f64 {
        aggressor::FLOOR
    }

    /// The round of the set-ups named in `setups` (offensive, defensive, high_aspect, bvr; none or an unknown name:
    /// the three BFM ones in turn), its first engagement starting at `now`; `once`: a lesson's, its set-ups flown once.
    #[func]
    fn start(&mut self, setups: PackedStringArray, now: f64, once: bool) {
        let list = setups.as_slice().iter().filter_map(|s| SetUp::from_name(&s.to_string())).collect();
        let mut r = Round::new(list, now);
        r.once = once;
        self.round = Some(r);
    }

    /// Whether a lesson's round is over (its last engagement ended).
    #[func]
    fn done(&self) -> bool {
        self.round.as_ref().is_some_and(Round::done)
    }

    /// Whether a lesson's fight is on: the player `dist` m from the area's centre, `agl` m above the ground.
    #[func]
    fn fights_on(dist: f64, agl: f64) -> bool {
        aggressor::fights_on(dist, agl)
    }

    /// One frame of `dt` s: whether the player's gun (`own`: {pos, line (its shot line), lead (its lead point on the
    /// aggressor, `IafRounds.lead_point`)}) tracks the aggressor (at `tgt`), all world; counted towards the
    /// engagement's tracking time.
    #[func]
    fn track(&mut self, dt: f64, own: VarDictionary, tgt: Vector3) -> bool {
        let v = |k: &str| own.get(k).and_then(|x| x.try_to::<Vector3>().ok()).map_or(Vec3::ZERO, vec3);
        let on = aggressor::tracking(v("pos"), v("line"), v("lead"), vec3(tgt));
        if let Some(r) = self.round.as_mut() {
            r.track(dt, on);
        }
        on
    }

    /// The two jets' starts of set-up `name` round `at` (world), the player heading `heading` (deg): {player,
    /// aggressor}, each {pos (world), heading, speed (m/s)}; {} for an unknown name.
    #[func]
    fn place(name: GString, at: Vector3, heading: f64) -> VarDictionary {
        let Some(s) = SetUp::from_name(&name.to_string()) else { return VarDictionary::new() };
        let (p, a) = aggressor::place(s, vec3(at), heading);
        vdict! {"player" => &start_dict(p), "aggressor" => &start_dict(a)}
    }

    /// Whether a simulated missile bursting at `burst` kills the jet at `target` (world), its blast `radius` m, `dud`.
    #[func]
    fn missile_kill(burst: Vector3, target: Vector3, radius: f64, dud: bool) -> bool {
        aggressor::missile_kill(vec3(burst), vec3(target), radius, dud)
    }

    /// The engagement's set-up's name ("" before `start`).
    #[func]
    fn setup(&self) -> GString {
        self.round.as_ref().map_or_else(GString::new, |r| GString::from(r.setup().name()))
    }

    /// Whether jet `side` is out of the fight (killed, or the engagement knocked off).
    #[func]
    fn out(&self, side_: i64) -> bool {
        self.round.as_ref().is_some_and(|r| r.out(side(side_)))
    }

    /// `side_` launched a missile at `now`, its call `fox` (fox_1..fox_3): whether it is called.
    #[func]
    fn fox(&mut self, now: f64, side_: i64, fox: GString) -> bool {
        let id = match fox.to_string().as_str() {
            "fox_1" => "fox_1",
            "fox_2" => "fox_2",
            _ => "fox_3",
        };
        self.round.as_mut().is_some_and(|r| r.fox(now, side(side_), id))
    }

    /// `side_` fired a gun round at `now` ("guns" at a burst's first).
    #[func]
    fn round_fired(&mut self, now: f64, side_: i64) {
        if let Some(r) = self.round.as_mut() {
            r.round_fired(now, side(side_));
        }
    }

    /// `side_`'s simulated missile killed the other jet at `now`: whether it counts.
    #[func]
    fn missile_hit(&mut self, now: f64, side_: i64) -> bool {
        self.round.as_mut().is_some_and(|r| r.missile_hit(now, side(side_)))
    }

    /// One of `side_`'s gun rounds hit the other jet at `now`: whether it was the kill.
    #[func]
    fn gun_hit(&mut self, now: f64, side_: i64) -> bool {
        self.round.as_mut().is_some_and(|r| r.gun_hit(now, side(side_)))
    }

    /// `side_` calls "knock it off" at `now`: whether it ended the engagement (false: already knocked off).
    #[func]
    fn knock_it_off(&mut self, now: f64, side_: i64) -> bool {
        self.round.as_mut().is_some_and(|r| r.knock_it_off(now, side(side_)))
    }

    /// One frame at `now`, the jets `apart` m apart, `low` either below the floor: {calls [{from, id}], next (the
    /// set-up starting now, "" none)}.
    #[func]
    fn step(&mut self, now: f64, apart: f64, low: bool) -> VarDictionary {
        let Some(r) = self.round.as_mut() else { return VarDictionary::new() };
        let (calls, next) = r.step(now, apart, low);
        let calls: VarArray =
            calls.iter().map(|c| vdict! {"from" => c.from as i64, "id" => c.id}.to_variant()).collect();
        vdict! {"calls" => &calls, "next" => next.map_or("", |s| s.name())}
    }

    /// {engagements (flown to their end), kills [the player's, the aggressor's], tracked_s (the player's gun tracking
    /// time in each engagement flown, s)}.
    #[func]
    fn score(&self) -> VarDictionary {
        let Some(r) = self.round.as_ref() else { return VarDictionary::new() };
        let kills: VarArray = r.kills.iter().map(|&k| i64::from(k).to_variant()).collect();
        let tracked: VarArray = r.tracked_s.iter().map(|t| t.to_variant()).collect();
        vdict! {"engagements" => i64::from(r.engagements), "kills" => &kills, "tracked_s" => &tracked}
    }
}

/// A bandit from its scene-frame record (`set_bandits`' dictionaries, `IafEntities::bandit_list`).
fn bandit(b: &BanditIn) -> Bandit {
    let mut out = Bandit::new(b.id, Bogey { pos: to_enu(b.pos), vel: to_enu(b.vel) }, b.jam);
    if let Some(n) = to_enu(b.nose).try_normalize() {
        out.nose = n;
    }
    out.rcs = b.rcs.unwrap_or(out.rcs);
    out.bays_open = b.bays;
    out.stores = b.stores;
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use iaf_flight::airframe::Rcs;

    /// Two Iron Domes side by side ticking in one batch, with the drone's interceptors of the batches before counted
    /// as flying, as air_defence.gd does: layered, the second takes the first's launches of the same batch as flying
    /// too, so only one of them engages (as when each tick launched before the next site read its missiles in the
    /// air); unlayered, both do.
    #[test]
    fn a_batch_layers_its_batteries() {
        let launches = |layer: bool| {
            let aim = Vec3::new(0.0, 0.0, 400.0);
            let dome = |x| {
                let mut s = Site::new(Kind::IronDome, Vec3::new(x, 3_000.0, 400.0), 90.0, &[]);
                s.defended = vec![(aim, 10_000.0)];
                Arc::new(Mutex::new(s))
            };
            let sites = [dome(3_000.0), dome(3_100.0)];
            let m = sites[0].lock().unwrap().spec().missile.unwrap();
            let rcs = Rcs { front_m2: 0.01, side_m2: 0.01, rear_m2: 0.01, bays_open_m2: 0.0, store_m2: 0.0 };
            let mut launched = [0u32; 2];
            let mut t = 0.0;
            while t < 120.0 {
                let target = Target {
                    id: "x".into(),
                    pos: Vec3::new(20_000.0 - 50.0 * t, 1_000.0, 900.0),
                    vel: Vec3::new(-50.0, 0.0, 0.0),
                    nose: Vec3::new(-1.0, 0.0, 0.0),
                    rcs,
                    bays_open: false,
                    stores: 0,
                    cued: false,
                    dlz: m.range,
                    in_air: launched.iter().sum(),
                    jam: 0.0,
                    ab: false,
                    aim: Some(aim),
                };
                let jobs = sites
                    .iter()
                    .map(|s| Job { site: s.clone(), alive: vec![true; 12], targets: vec![target.clone()], layer })
                    .collect();
                for (k, d) in run_jobs(jobs, t, &|_| Some(400.0)).iter().enumerate() {
                    launched[k] += d.out.launches.len() as u32;
                }
                t += 0.5;
            }
            launched
        };
        let both = launches(false);
        assert!(both[0] > 0 && both[1] > 0, "unlayered, both engage: {both:?}");
        let one = launches(true);
        assert!(one[0] > 0, "the first battery engages");
        assert_eq!(one[1], 0, "the second leaves it to the first");
    }
}

/// White pixels of these alphas (Image.FORMAT_LA8).
fn white(alpha: &[u8]) -> PackedByteArray {
    alpha.iter().flat_map(|&a| [255, a]).collect()
}

/// `IafRangeMarks`: a weapons range's look on the ground, the bombing circle, the graded bed and the towed target
/// (`iaf_ai::range_marks`), for `modern-iaf/flight/range_marks.gd`.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafRangeMarks {}

#[godot_api]
impl IafRangeMarks {
    /// The rings' tyres round the world point `at` as MultiMesh rows (TRANSFORM_3D, 12 floats each, Godot axes from
    /// `at` at altitude 0), each on the terrain `ground` (Callable(Vector3) -> float or null), else at `at`'s altitude.
    #[func]
    fn tyres(at: Vector3, rings: PackedFloat64Array, ground: Callable) -> PackedFloat32Array {
        let (ground, at) = (terrain(Some(ground)), vec3(at));
        let row = |[e, n, turn]: [f64; 3]| {
            let z = ground(at + Vec3::new(e, n, 0.0)).unwrap_or(at.z);
            let (s, c) = turn.sin_cos();
            [c, 0.0, -s, e, 0.0, 1.0, 0.0, z, s, 0.0, c, -n].map(|v| v as f32)
        };
        range_marks::tyres(rings.as_slice()).into_iter().flat_map(row).collect()
    }

    /// The side (m) of the square `circle_ground` covers.
    #[func]
    fn circle_side(rings: PackedFloat64Array) -> f64 {
        range_marks::circle_side(rings.as_slice())
    }

    /// The graded bands under the rings: a `px` × `px` image, north up (Image.FORMAT_LA8: white, its alpha how bare).
    #[func]
    fn circle_ground(rings: PackedFloat64Array, px: i64) -> PackedByteArray {
        white(&range_marks::circle_ground(rings.as_slice(), px.clamp(1, 4096) as usize))
    }

    /// A graded bed `size` m (across, along) in the middle of a `side` m square, as `circle_ground`.
    #[func]
    fn bed_ground(side: f64, size: Vector2, px: i64) -> PackedByteArray {
        white(&range_marks::bed_ground(side, size.x.into(), size.y.into(), px.clamp(1, 4096) as usize))
    }

    /// The vehicle towing the target that stands `s` m along `points` (world): {pos (world), heading, pitch,
    /// target_heading, target_pitch (degrees), cable (PackedVector3Array, Godot axes from `pos` at altitude 0)}.
    #[func]
    fn tow(points: PackedVector2Array, s: f64, ground: Callable) -> VarDictionary {
        let pts: Vec<[f64; 2]> = points.as_slice().iter().map(|p| [p.x.into(), p.y.into()]).collect();
        if pts.len() < 2 {
            return VarDictionary::new();
        }
        let t = range_marks::tow(&Route::line(&pts), s, &terrain(Some(ground)));
        let near = |p: &Vec3| Vector3::new((p.x - t.pos.x) as f32, p.z as f32, (t.pos.y - p.y) as f32);
        let cable: PackedVector3Array = t.cable.iter().map(near).collect();
        vdict! {
            "pos" => vector3(t.pos), "heading" => t.heading, "pitch" => t.pitch,
            "target_heading" => t.target_heading, "target_pitch" => t.target_pitch, "cable" => &cable,
        }
    }
}
