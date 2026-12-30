//! `IafMissile` (the chase motion of a homing weapon) and `IafGuided` (the guided motion of the TV missile / laser
//! bomb) from `iaf_avionics::{missile, guided}`, for `shared/weapons/missile.gd` and `guided.gd`.

use crate::entities::IafEntities;
use crate::world::{Keys, get, num, rcs, terrain, vec3, vector3};

use godot::prelude::*;
use iaf_ai::site::FIGHTER;
use iaf_avionics::ecm::{self, Shot};
use iaf_avionics::guided::{Guided, GuidedMotion, Phase};
use iaf_avionics::missile::{Aim, Chase, ChaseMotion, Dlz, Kinematics, Launcher, Missile, Physics, Tuning};
use iaf_avionics::{Vec3, radar, sight};

/// A `_debugParam` value through `db.debug_param(i, default)`.
fn debug(f: &Callable, i: i64, default: f64) -> f64 {
    let v = f.call(&[i.to_variant(), default.to_variant()]);
    v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64)).unwrap_or(default)
}

/// player_weapons.gd MISSILE_FLARE_DISTANCE ([SFX] MissileFlareDistance, 0x6389fc): the trail's start behind the
/// model's tail.
const MISSILE_FLARE_DISTANCE: f64 = 1.0;

/// Godot's `Basis.looking_at(target, up)` (the model's front −Z), in its float math.
fn looking_at(target: Vector3, up: Vector3) -> Basis {
    let z = -target.normalized();
    let x = up.cross(z).normalized();
    Basis::from_cols(x, z.cross(x), z)
}

fn dlz_array(z: Dlz) -> VarArray {
    varray![z.max, z.min]
}

/// The chase motion of a weapons.ibx record (with its Real overrides, "burn" when set). A missing field is 0 for the
/// DLZ (`FUN_005624f0` on a zeroed record) but the motion's own default at a launch (`FUN_00561c30`).
pub(crate) fn chase_motion(m: &VarDictionary, launch: bool) -> ChaseMotion {
    let f = |k: &str, at_launch: f64| num(m, k).unwrap_or(if launch { at_launch } else { 0.0 });
    let part = |k: &str| num(m, k).unwrap_or(0.0);
    ChaseMotion {
        accel: f("_absAcceleration", 100.0),
        beta: f("_spiralAccelBeta", 0.08),
        spiral: f("_spiralAccel", 1000.0),
        t_co: f("_timeConstOrientation", 2.0),
        burn: num(m, "burn")
            .unwrap_or_else(|| part("_timeAcceleration") + part("_timeConstVel") + part("_timeDecceleration")),
        chase: Chase::from_type(num(m, "_chaseType").unwrap_or(1.0) as i64),
        high_angle_turn: part("_highAngleTurn") != 0.0,
        release_time: part("_timeRelease"),
        release_accel: part("_absReleaseAcceleration"),
        // Only the Real overlay sets "burn" (real_weapons.gd).
        real: num(m, "burn").is_some(),
        // Ours (the AIM-9X / Python 5, modern_weapons.gd).
        off_boresight: part("_offBoresight") != 0.0,
        phys: physics(m),
    }
}

/// The physical missile of a record with a motor (ours, Modern IAF's data and modern_weapons.gd; docs/real-weapons.md
/// §2.1): "_motorThrust" (N), "_motorBurn" (s), "_launchKg", "_propellantKg", "_diameterM", "_dragScale",
/// "_maxTime" (s), "_loft" (1: lofts on long shots), "_maxG", "_navConstant", "_thrustVector" (1: thrust-vector control), "_divertMs2" (a kill vehicle's thrusters, m/s²), "_thinAir" (1: the
/// air thins above 20 km).
fn physics(m: &VarDictionary) -> Option<Physics> {
    let thrust = num(m, "_motorThrust")?;
    let f = |k: &str, d: f64| num(m, k).unwrap_or(d);
    Some(Physics {
        mass: f("_launchKg", 100.0),
        propellant: f("_propellantKg", 0.0),
        burn: f("_motorBurn", 1.0).max(0.1),
        thrust,
        diameter: f("_diameterM", 0.127),
        drag_scale: f("_dragScale", 1.0),
        max_time: f("_maxTime", 60.0),
        max_g: f("_maxG", 30.0),
        nav: f("_navConstant", 4.0),
        tvc: f("_thrustVector", 0.0) != 0.0,
        loft: f("_loft", 0.0) != 0.0,
        divert: f("_divertMs2", 0.0),
        thin_air: f("_thinAir", 0.0) != 0.0,
    })
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafMissile {
    missile: Option<Missile>,
    /// Its seeker's decoy rejection (the motion's `_decoyReject`, 0 none; `ecm::decoy_chance`).
    reject: f64,
}

impl IafMissile {
    fn get<R: Default>(&self, f: impl FnOnce(&Missile) -> R) -> R {
        self.missile.as_ref().map(f).unwrap_or_default()
    }
}

#[godot_api]
impl IafMissile {
    /// Launch (`FUN_004d5d10` → `FUN_00561ef0`): motion record `m`, the Real turn limit `max_g` (0 none), `shot` =
    /// {pos, vel, nose, up: the launcher; target: the unit ("" = the point), point, q; radius: Modern IAF's fuze};
    /// `debug` = db.debug_param.
    #[func]
    fn launch(&mut self, m: VarDictionary, max_g: f64, now: f64, shot: VarDictionary, debug_param: Callable) {
        let v = |k: &str| vec3(get(&shot, k).unwrap_or_default());
        let target = get::<GString>(&shot, "target").unwrap_or_default();
        let q = num(&shot, "q").unwrap_or_default();
        let motion = chase_motion(&m, true);
        let tuning = Tuning {
            overshoot_dist: if motion.high_angle_turn {
                debug(&debug_param, 15, 1000.0)
            } else {
                debug(&debug_param, 1, 1.0e7)
            },
            no_end: debug(&debug_param, 5, 0.0) == 1.0,
            slow_launch_speed: debug(&debug_param, 0, 100.1),
            max_g: (max_g > 0.0).then_some(max_g),
        };
        let aim = if target.is_empty() { Aim::Point(v("point")) } else { Aim::Unit(target.to_string()) };
        let launcher = Launcher { pos: v("pos"), vel: v("vel"), fwd: v("nose"), up: v("up") };
        let mut mis = Missile::launch(motion, tuning, now, launcher.pos, &launcher, aim, q);
        // The physical missile's seeker in flight (docs/real-weapons.md §2.2): the gimbal is the seeker cone; the
        // active radar missile (600) goes active at its generation's active range. A radar SAM (630) flies on its
        // site's commands: no gimbal of its own to lose the target from.
        let generation = num(&shot, "generation").unwrap_or_default() as i64;
        let kind = num(&shot, "type");
        let seeks = motion.phys.is_some() && kind != Some(630.0);
        if let (true, Some(cone)) = (seeks, sight::cone_deg(generation, num(&shot, "real_cone_deg"))) {
            let active = if kind == Some(600.0) { sight::active_range(generation).unwrap_or(0.0) } else { 0.0 };
            mis.set_seeker(cone, active);
        }
        // Modern IAF's proximity fuze on the physical missile (docs/real-weapons.md §2.5): "radius", the warhead's.
        if let (true, Some(radius)) = (motion.phys.is_some(), num(&shot, "radius")) {
            mis.set_fuze(radius);
        }
        self.missile = Some(mis);
        self.reject = num(&m, "_decoyReject").unwrap_or(0.0);
    }

    /// Ours, Modern IAF (`ecm::decoy_chance`, docs/real-weapons.md §2.3): the chance that a decoy released now takes
    /// this missile's seeker: `flare` (else chaff), `ir` its seeker infrared, the target `t` {pos, vel, ab (its
    /// afterburner lit), g (its load factor)}.
    #[func]
    fn decoy_chance(&self, flare: bool, ir: bool, now: f64, t: VarDictionary) -> f64 {
        let Some(m) = &self.missile else { return 0.0 };
        let shot = Shot {
            missile_pos: m.position(now),
            missile_vel: m.velocity(now),
            target_pos: vec3(get(&t, "pos").unwrap_or_default()),
            target_vel: vec3(get(&t, "vel").unwrap_or_default()),
        };
        let ab = get(&t, "ab").unwrap_or(false);
        ecm::decoy_chance(flare, ir, self.reject, &shot, ab, num(&t, "g").unwrap_or(1.0))
    }

    /// Ours, Modern IAF (`ecm::seeker_jam_chance`, docs/real-weapons.md §2.6): the chance that the target's jammer
    /// breaks this radar seeker's track now; 0 while its seeker is not yet on (an active missile on the data link).
    /// `t` {pos, vel, rcs (its definition's), bays (open), stores (external), jam (its jammer's share)}.
    #[func]
    fn jam_chance(&self, now: f64, t: VarDictionary) -> f64 {
        let Some(m) = self.missile.as_ref().filter(|m| m.seeker_on()) else { return 0.0 };
        let (pos, vel) = (vec3(get(&t, "pos").unwrap_or_default()), vec3(get(&t, "vel").unwrap_or_default()));
        let at = m.position(now);
        let rcs = rcs(&t, "rcs").unwrap_or(FIGHTER);
        let bays = get(&t, "bays").unwrap_or(false);
        let nose = vel.try_normalize().unwrap_or(Vec3::NORTH);
        let s = radar::sigma(&rcs, nose, at - pos, bays, num(&t, "stores").unwrap_or(0.0) as u32);
        ecm::seeker_jam_chance(self.reject, at.distance(pos), s, num(&t, "jam").unwrap_or(0.0))
    }

    #[func]
    fn position(&self, now: f64) -> Vector3 {
        vector3(self.get(|m| m.position(now)))
    }

    #[func]
    fn velocity(&self, now: f64) -> Vector3 {
        vector3(self.get(|m| m.velocity(now)))
    }

    /// One update (`FUN_005627e0`) with the target as the host has it, a sample from sim time `t_at`; `ground` =
    /// terrain height under a point. True when it ends (burst at last_pos).
    #[func]
    fn update(&mut self, now: f64, t_pos: Vector3, t_vel: Vector3, t_at: f64, ground: Callable) -> bool {
        let t = terrain(Some(ground));
        let target = Kinematics { pos: vec3(t_pos), vel: vec3(t_vel) };
        self.missile.as_mut().is_some_and(|m| m.update(now, target, t_at, &t))
    }

    /// The homing weapons in flight `ms` (missile.gd, each its IafMissile `_m`, marked `stale`) stepped to `now` in
    /// one call (player_weapons.gd `_update_missiles`): each runs its updates due (`FUN_005627e0`, as `update`) at its
    /// target as the host has it: a shown unit of `store` (the runtime's `IafEntities` as the weapons' list `units`
    /// gives it, sampled at `units_at`), else `target(key)` ({pos, vel, t}, {} gone: the player's jet, a decoy). A
    /// missile without a target flies at its last position; one whose target is gone, at the origin (`FUN_0045a180`'s
    /// static default; a gone target's sample time is `units_at`). `ground` = terrain height under a point.
    /// Then each is placed as `_update_missiles` did: its model (meta "node", a child of the host whose global
    /// is `host`, terrain_view.gd) moved to its scene place (world less the terrain's `world_origin`) and turned
    /// along its velocity above 1 m/s, its sound (meta "sound") made top level at that place, and its trail head
    /// (player_weapons.gd `_trail`) given from its model's "half_length". [pos (world now; its burst point when it
    /// ends), vel, ended (1 / 0 each), age (now − its segment's start), motor (`motor_left`), head (host frame; NaN
    /// where it ended, has no model or no "half_length" yet)].
    #[func]
    fn step_all(
        ms: VarArray,
        now: f64,
        store: Option<Gd<IafEntities>>,
        target: Callable,
        units_at: f64,
        ground: Callable,
        host: Gd<Node3D>,
    ) -> VarArray {
        let origin = host
            .get("terrain")
            .try_to::<Gd<Object>>()
            .map_or(Vector2::ZERO, |t| t.get("world_origin").try_to::<Vector2>().unwrap_or_default());
        let host = host.get_global_transform();
        let k = Keys::new(["pos", "vel", "key", "t"]);
        let kin = |d: &VarDictionary| Kinematics {
            pos: vec3(k.get(d, 0).try_to().unwrap_or_default()),
            vel: vec3(k.get(d, 1).try_to().unwrap_or_default()),
        };
        let store = store.as_ref().map(|s| s.bind());
        let t = terrain(Some(ground));
        let n = ms.len();
        let (mut pos, mut vel) = (Vec::with_capacity(n), Vec::with_capacity(n));
        let (mut ended, mut age, mut motor) = (Vec::with_capacity(n), Vec::with_capacity(n), Vec::with_capacity(n));
        let mut heads = Vec::with_capacity(n);
        let nan = Vector3::new(f32::NAN, f32::NAN, f32::NAN);
        let (m_key, node_key, sound_key, half_key) = (
            StringName::from("_m"),
            StringName::from("node"),
            StringName::from("sound"),
            StringName::from("half_length"),
        );
        let stale = StringName::from("stale");
        let group = StringName::from("scene_top_level");
        for v in ms.iter_shared() {
            let mut w = v.try_to::<Gd<Object>>().ok();
            if let Some(w) = w.as_mut() {
                w.set(&stale, &true.to_variant());
            }
            let mut gd = w.as_ref().and_then(|w| w.get(&m_key).try_to::<Gd<IafMissile>>().ok());
            let mut b = gd.as_mut().map(|g| g.bind_mut());
            let (Some(w), Some(m)) = (w.as_ref(), b.as_mut().and_then(|b| b.missile.as_mut())) else {
                pos.push(Vector3::ZERO);
                vel.push(Vector3::ZERO);
                ended.push(0u8);
                age.push(0.0);
                motor.push(0.0);
                heads.push(nan);
                continue;
            };
            let mut gone = false;
            while !gone && m.next_update() <= now {
                let (has_target, key) = match m.aim() {
                    Aim::Unit(k) => (true, k.clone()),
                    Aim::Point(_) => (false, String::new()),
                };
                let found = store
                    .as_ref()
                    .and_then(|s| s.shown_kin(&key))
                    .map(|(pos, vel)| (Kinematics { pos, vel }, units_at))
                    .or_else(|| {
                        if key.is_empty() {
                            return None;
                        }
                        let d = target.call(&[key.to_variant()]).try_to::<VarDictionary>().ok()?;
                        (!d.is_empty()).then(|| (kin(&d), k.num(&d, 3).unwrap_or(units_at)))
                    });
                let (aim, at) = match found {
                    Some(f) => f,
                    None if has_target => (Kinematics { pos: Vec3::ZERO, vel: Vec3::ZERO }, units_at),
                    None => (Kinematics { pos: m.last_pos(), vel: Vec3::ZERO }, units_at),
                };
                gone = m.update(m.next_update(), aim, at, &t);
            }
            let p = vector3(if gone { m.last_pos() } else { m.position(now) });
            let v = vector3(m.velocity(now));
            pos.push(p);
            vel.push(v);
            ended.push(u8::from(gone));
            age.push(now - m.t0());
            motor.push(m.motor_left(now));
            // The placement (player_weapons.gd `_update_missiles`, `_place_sound`, `_trail`).
            let sp = crate::entities::to_scene(p, origin);
            let node = (w.has_meta(&node_key))
                .then(|| w.get_meta(&node_key).try_to::<Gd<Node3D>>().ok())
                .flatten()
                .filter(|n| n.is_instance_valid());
            let mut head = nan;
            if let Some(mut node) = node {
                let mut basis = node.get_basis();
                let dv = crate::entities::dir_to_scene(v);
                if dv.length() > 1.0 {
                    let d = dv.normalized();
                    basis = looking_at(d, if d.y.abs() < 0.99 { Vector3::UP } else { Vector3::RIGHT });
                }
                node.set_transform(Transform3D::new(basis, sp));
                if !gone && node.has_meta(&half_key) {
                    let half = node.get_meta(&half_key).try_to::<f64>().unwrap_or(0.0);
                    // Godot's normalized(): zero stays zero.
                    let back = (host.basis * basis).col_c().normalized_or_zero();
                    let at = host.affine_inverse() * (host * sp);
                    head = at + back * (MISSILE_FLARE_DISTANCE + half) as f32;
                }
            }
            heads.push(head);
            if w.has_meta(&sound_key)
                && let Ok(mut s) = w.get_meta(&sound_key).try_to::<Gd<Node3D>>()
                && s.is_instance_valid()
            {
                s.set_as_top_level(true);
                s.add_to_group(&group);
                s.set_global_position(host * sp);
            }
        }
        varray![
            &PackedVector3Array::from(pos.as_slice()),
            &PackedVector3Array::from(vel.as_slice()),
            &PackedByteArray::from(ended.as_slice()),
            &PackedFloat64Array::from(age.as_slice()),
            &PackedFloat64Array::from(motor.as_slice()),
            &PackedVector3Array::from(heads.as_slice()),
        ]
    }

    #[func]
    fn time_left(&self, now: f64) -> f64 {
        self.get(|m| m.time_left(now))
    }

    /// The motor's time left (`Missile::motor_left`): the smoke trail.
    #[func]
    fn motor_left(&self, now: f64) -> f64 {
        self.get(|m| m.motor_left(now))
    }

    /// The post-launch cues' times (`Missile::times`) at the target {pos, vel} now, the seeker going active at
    /// `active_range` m (0: none): {active, impact} in seconds, each null when none.
    #[func]
    fn times(&self, now: f64, t_pos: Vector3, t_vel: Vector3, active_range: f64) -> VarDictionary {
        let Some(m) = &self.missile else { return VarDictionary::new() };
        let target = Kinematics { pos: vec3(t_pos), vel: vec3(t_vel) };
        let t = m.times(now, target, (active_range > 0.0).then_some(active_range));
        let v = |s: Option<f64>| s.map_or(Variant::nil(), |s| s.to_variant());
        vdict! { "active" => &v(t.active), "impact" => &v(t.impact) }
    }

    #[func]
    fn retarget(&mut self, key: GString) {
        if let Some(m) = &mut self.missile {
            m.retarget(key.to_string());
        }
    }

    #[func]
    fn set_guidance_off(&mut self, off: bool) {
        if let Some(m) = &mut self.missile {
            m.guidance_off = off;
        }
    }

    /// The launcher's radar still tracks the target: the data link's mid-course updates (docs/real-weapons.md §2.2).
    #[func]
    fn set_link(&mut self, on: bool) {
        if let Some(m) = &mut self.missile {
            m.set_link(on);
        }
    }

    #[func]
    fn guidance_off(&self) -> bool {
        self.get(|m| m.guidance_off)
    }

    /// `state()`'s ended, has_target and target_key, each without the whole state.
    #[func]
    fn ended(&self) -> bool {
        self.get(Missile::ended)
    }

    #[func]
    fn has_target(&self) -> bool {
        self.get(|m| matches!(m.aim(), Aim::Unit(_)))
    }

    #[func]
    fn target_key(&self) -> GString {
        self.get(|m| match m.aim() {
            Aim::Unit(k) => GString::from(k.as_str()),
            Aim::Point(_) => GString::new(),
        })
    }

    /// {p0, v0, acc, t0, last_pos, next_update, ended, has_target, target_key, aim_point}.
    #[func]
    fn state(&self) -> VarDictionary {
        let Some(m) = &self.missile else { return VarDictionary::new() };
        let (p0, v0, acc) = m.segment();
        let (key, point) = match m.aim() {
            Aim::Unit(k) => (k.as_str(), Vector3::ZERO),
            Aim::Point(p) => ("", vector3(*p)),
        };
        vdict! {
            "p0" => vector3(p0), "v0" => vector3(v0), "acc" => vector3(acc), "t0" => m.t0(),
            "last_pos" => vector3(m.last_pos()), "next_update" => m.next_update(), "ended" => m.ended(),
            "has_target" => matches!(m.aim(), Aim::Unit(_)), "target_key" => key, "aim_point" => point,
            "dud" => m.dud(),
        }
    }

    /// `FUN_005627b0`: the distance flown in `t` seconds from speed `s` with the motion of record `m`.
    #[func]
    fn flown(m: VarDictionary, s: f64, t: f64) -> f64 {
        chase_motion(&m, false).flown(s, t)
    }

    /// Weapon data Real: the burn with which record `m` flies `range` metres (`ChaseMotion::real_burn`).
    #[func]
    fn real_burn(m: VarDictionary, range: f64) -> f64 {
        chase_motion(&m, false).real_burn(range)
    }

    /// The DLZ (`FUN_005624f0`) of record `m` from {pos, fwd, vel} at {pos, vel} ({} none): [max, min] metres.
    #[func]
    fn dlz(m: VarDictionary, own: VarDictionary, target: VarDictionary) -> VarArray {
        let v = |d: &VarDictionary, k: &str| vec3(get(d, k).unwrap_or_default());
        let launcher =
            Launcher { pos: v(&own, "pos"), vel: v(&own, "vel"), fwd: v(&own, "fwd"), up: Default::default() };
        let t = (!target.is_empty()).then(|| Kinematics { pos: v(&target, "pos"), vel: v(&target, "vel") });
        dlz_array(chase_motion(&m, false).dlz(&launcher, t.as_ref()))
    }

    /// The predicted time of flight (`ChaseMotion::tof`, the F-15E HUD's prelaunch MRM time to go) of record `m` from
    /// {pos, fwd, vel} at {pos, vel}: seconds, -1 when the flight ends first.
    #[func]
    fn tof(m: VarDictionary, own: VarDictionary, target: VarDictionary) -> f64 {
        let v = |d: &VarDictionary, k: &str| vec3(get(d, k).unwrap_or_default());
        let launcher =
            Launcher { pos: v(&own, "pos"), vel: v(&own, "vel"), fwd: v(&own, "fwd"), up: Default::default() };
        let t = Kinematics { pos: v(&target, "pos"), vel: v(&target, "vel") };
        chase_motion(&m, true).tof(&launcher, t).unwrap_or(-1.0)
    }
}

/// The guided motion of a weapons.ibx record (`FUN_00563d30`; the ibx comments name their real use) and the
/// `_debugParam` values 11 (the DLZ's dive angle), 13 (the burst snap) and 14 (the terminal phase).
fn guided_motion(m: &VarDictionary, debug_param: &Callable) -> GuidedMotion {
    let d = GuidedMotion::default();
    let f = |k: &str, v: f64| num(m, k).unwrap_or(v);
    GuidedMotion {
        engine: f("_absAcceleration", d.engine),
        t_acc: f("_timeAcceleration", d.t_acc),
        switch_near2: f("_timeConstVel", d.switch_near2),
        turn: f("_absDeceleration", d.turn),
        up_acc: f("_timeDecceleration", d.up_acc),
        down_acc: f("_spiralAccelBeta", d.down_acc),
        end_time: f("_spiralAccel", d.end_time),
        max_vel: f("_absReleaseAcceleration", d.max_vel),
        damp: f("_timeRelease", d.damp),
        t_co: f("_timeConstOrientation", d.t_co),
        max_up: f("_rollRate", d.max_up),
        burst_dist: debug(debug_param, 13, d.burst_dist),
        terminal_dist: debug(debug_param, 14, d.terminal_dist),
        dive_deg: debug(debug_param, 11, d.dive_deg),
        modern: m.get("modern").is_some_and(|v| v.booleanize()),
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafGuided {
    guided: Option<Guided>,
}

impl IafGuided {
    fn get<R: Default>(&self, f: impl FnOnce(&Guided) -> R) -> R {
        self.guided.as_ref().map(f).unwrap_or_default()
    }
}

#[godot_api]
impl IafGuided {
    /// `FUN_00563d30` + `FUN_00563f90`: record `m`, the release point / velocity, the aim point.
    #[func]
    fn launch(
        &mut self,
        m: VarDictionary,
        now: f64,
        pos: Vector3,
        vel: Vector3,
        point: Vector3,
        debug_param: Callable,
    ) {
        self.guided = Some(Guided::launch(guided_motion(&m, &debug_param), now, vec3(pos), vec3(vel), vec3(point)));
    }

    #[func]
    fn position(&self, now: f64) -> Vector3 {
        vector3(self.get(|g| g.position(now)))
    }

    #[func]
    fn velocity(&self, now: f64) -> Vector3 {
        vector3(self.get(|g| g.velocity(now)))
    }

    #[func]
    fn set_aim(&mut self, p: Vector3) {
        if let Some(g) = &mut self.guided {
            g.set_aim(vec3(p));
        }
    }

    #[func]
    fn time_left(&self, now: f64) -> f64 {
        self.get(|g| g.time_left(now))
    }

    /// One update (`FUN_005643a0`); `ground` = terrain height under a point. True when it ends (burst at last_pos).
    #[func]
    fn update(&mut self, now: f64, ground: Callable) -> bool {
        let t = terrain(Some(ground));
        self.guided.as_mut().is_some_and(|g| g.update(now, &t, &crate::scenery::solid))
    }

    /// {mode (0 far, 1 near, 2 terminal), aim, last_pos, next_update, ended}.
    #[func]
    fn state(&self) -> VarDictionary {
        let Some(g) = &self.guided else { return VarDictionary::new() };
        let mode: i64 = match g.phase() {
            Phase::Far => 0,
            Phase::Near => 1,
            Phase::Terminal => 2,
        };
        vdict! {
            "mode" => mode, "aim" => vector3(g.aim()), "last_pos" => vector3(g.last_pos()),
            "next_update" => g.next_update(), "ended" => g.ended(),
        }
    }

    /// The DLZ (`FUN_005641c0`) from `agl` above the terrain at `vel`: [range, range].
    #[func]
    fn dlz(m: VarDictionary, agl: f64, vel: Vector3, debug_param: Callable) -> VarArray {
        let r = guided_motion(&m, &debug_param).dlz_range(agl, vec3(vel));
        dlz_array(Dlz { max: r, min: r })
    }
}
