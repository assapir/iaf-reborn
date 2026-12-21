//! `IafRelease`: the player's release rules and the HUD's weapon cues (`iaf_avionics::{release, hud}`) as statics for
//! `shared/weapons/player_weapons.gd`, and `IafRipple` (the ripple settings).

use crate::world::{vec3, vector3};
use godot::prelude::*;
use iaf_avionics::gps::Mode;
use iaf_avionics::hud;
use iaf_avionics::missile::Dlz;
use iaf_avionics::release::{self, Profile, Profiles, Ripple, Sight};

/// A DLZ [max, min] ([] none).
fn dlz(a: &VarArray) -> Option<Dlz> {
    let at = |i| a.get(i).and_then(|v| v.try_to::<f64>().ok());
    at(0).zip(at(1)).map(|(max, min)| Dlz { max, min })
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafRelease {}

#[godot_api]
impl IafRelease {
    #[func]
    fn release_allowed(load_factor: f64, roll_deg: f64) -> bool {
        release::release_allowed(load_factor, roll_deg)
    }

    /// Weapon data Real's release permission of store `type_code`: `tas` and `climb` m/s, `alt_m` m.
    #[func]
    fn real_release_allowed(type_code: i64, load_factor: f64, roll_deg: f64, tas: f64, alt_m: f64, climb: f64) -> bool {
        release::real_release_allowed(type_code, load_factor, roll_deg, tas, alt_m, climb)
    }

    /// The bay doors commanded open (`release::bay_doors`).
    #[func]
    fn bay_doors(manual: bool, now: f64, until: f64) -> bool {
        release::bay_doors(manual, now, until)
    }

    #[func]
    fn bay_release_waits(internal: bool, fraction: f64) -> bool {
        release::bay_release_waits(internal, fraction)
    }

    #[func]
    fn space_allowed(hud: i64, gear_down: bool, safety_off: bool, gun: bool, weapons_damaged: bool) -> bool {
        release::space_allowed(hud, gear_down, safety_off, gun, weapons_damaged)
    }

    /// The F-15I's armament safety switch: whether OVERRIDE stays held (`release::armt_override_held`).
    #[func]
    fn armt_override_held(was: bool, gear_down: bool, powered: bool) -> bool {
        release::armt_override_held(was, gear_down, powered)
    }

    #[func]
    fn first_bomb_waits(off_hud: bool, first: bool, ttg: f64) -> bool {
        release::first_bomb_waits(off_hud, first, ttg)
    }

    /// The launch q: HUD mode 1 the seeker (`locked`), else the sight's `q`; `ecm` the ECM loss (null none).
    #[func]
    fn launch_q(hud_mode: i64, locked: bool, q: f64, easy: bool, ecm: Variant) -> f64 {
        let sight = if hud_mode == 1 { Sight::Seeker { locked } } else { Sight::Circle { q } };
        release::launch_q(sight, easy, ecm.try_to::<f64>().ok())
    }

    /// An AI jet's launch q; `ecm` the roll (0..1) against a jamming target, null none.
    #[func]
    fn ai_launch_q(ecm: Variant) -> f64 {
        release::ai_launch_q(ecm.try_to::<f64>().ok())
    }

    /// `designation` a world point or null.
    #[func]
    fn laser_aim(own: Vector3, p: Vector3, ripple: Vector3, designation: Variant, ground: f64) -> Vector3 {
        let d = designation.try_to::<Vector3>().ok().map(vec3);
        vector3(release::laser_aim(vec3(own), vec3(p), vec3(ripple), d, ground))
    }

    /// A GPS bomb's aim: [aim, designated]; `vis` false PRE, true VIS; `pre` / `pod` / `td` world points or null.
    #[func]
    fn gps_aim(vis: bool, pre: Variant, ripple: Vector3, pod: Variant, ground: f64, td: Variant) -> VarArray {
        let v = |d: &Variant| d.try_to::<Vector3>().ok().map(vec3);
        let mode = if vis { Mode::Vis } else { Mode::Pre };
        let (a, designated) = release::gps_aim(mode, v(&pre), vec3(ripple), v(&pod), ground, v(&td));
        varray![vector3(a), designated]
    }

    /// `flying` the flying TV weapon's type (−1 none).
    #[func]
    fn tv_status(flying: i64, guided_status: i64, selected: i64, selected_left: i64) -> i64 {
        release::tv_status((flying >= 0).then_some(flying), guided_status, selected, selected_left)
    }

    #[func]
    fn shown_time(v: f64) -> f64 {
        release::shown_time(v)
    }

    #[func]
    fn shoot_cue(inside: bool, rounds_left: bool, radar_aa: bool, z: VarArray, dist: f64) -> bool {
        hud::shoot_cue(inside, rounds_left, radar_aa, dlz(&z), dist)
    }

    #[func]
    fn srm_shoot_cue(lock: bool, rounds_left: bool, max: f64, min: f64, dist: f64) -> bool {
        hud::srm_shoot_cue(lock, rounds_left, max, min, dist)
    }

    #[func]
    fn has_target(radar_target: bool, harm_target: bool, hud_mode: i64, seeker_target: bool) -> bool {
        hud::has_target(radar_target, harm_target, hud_mode, seeker_target)
    }

    #[func]
    fn harm_in_range(rounds_left: bool, z: VarArray, dist: f64) -> bool {
        hud::harm_in_range(rounds_left, dlz(&z), dist)
    }

    #[func]
    fn lock_bearing(own: Vector3, yaw: f64, target: Vector3) -> f64 {
        hud::lock_bearing(vec3(own), yaw, vec3(target))
    }

    #[func]
    fn ttg_shown(ttg: f64) -> f64 {
        hud::ttg_shown(ttg)
    }

    /// The HUD range scale's rows (min, max, caret).
    #[func]
    fn range_scale(h: i32, range_nm: f64, z: VarArray, dist: f64) -> Vector3i {
        let r = hud::range_scale(h, range_nm, dlz(&z), dist);
        Vector3i::new(r.min, r.max, r.caret)
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafRipple {
    ripple: Ripple,
    profiles: Profiles,
}

impl IafRipple {
    fn now(&self, pairs: bool) -> Profile {
        Profile { qty: self.ripple.qty, interval: self.ripple.interval, pairs }
    }
}

#[godot_api]
impl IafRipple {
    /// Events 0x4a (quantity) / 0x4b (interval), ±.
    #[func]
    fn step(&mut self, quantity: bool, up: bool) {
        self.ripple.step(quantity, up);
    }

    #[func]
    fn qty(&self) -> i64 {
        self.ripple.qty
    }

    #[func]
    fn interval(&self) -> i64 {
        self.ripple.interval
    }

    #[func]
    fn period(&self) -> f64 {
        self.ripple.period
    }

    /// `FUN_004562f0` (the AI's weapon-change actions): quantity and interval, clamped, and the period.
    #[func]
    fn set_values(&mut self, qty: i64, interval: i64) {
        self.ripple.set(qty, interval);
    }

    #[func]
    fn set_qty(&mut self, q: i64) {
        self.ripple.qty = q;
    }

    /// Extras "Bomb release" Real: the release pulses of one press (`awru`: the F-4E / Kurnass 2000).
    #[func]
    fn pulses(&self, pairs: bool, awru: bool) -> i64 {
        self.ripple.pulses(pairs, awru)
    }

    /// Ours, the F-16 SMS's PROF1 / PROF2 (`Profiles`): the active profile (0 / 1) of `name`.
    #[func]
    fn profile(&self, name: GString) -> i64 {
        self.profiles.active(&name.to_string()) as i64
    }

    /// The settings now (with `pairs`) kept in `name`'s active profile.
    #[func]
    fn keep_profile(&mut self, name: GString, pairs: bool) {
        let now = self.now(pairs);
        self.profiles.keep(&name.to_string(), now);
    }

    /// `name` selected: its active profile's settings applied; the profile's PAIR (true), SGL (false), or null when it
    /// holds none (nothing changed).
    #[func]
    fn recall_profile(&mut self, name: GString) -> Variant {
        match self.profiles.recall(&name.to_string()) {
            Some(p) => {
                self.ripple.set(p.qty, p.interval);
                p.pairs.to_variant()
            }
            None => Variant::nil(),
        }
    }

    /// The PROF OSB: the other profile applied; its PAIR / SGL.
    #[func]
    fn toggle_profile(&mut self, name: GString, pairs: bool) -> bool {
        let now = self.now(pairs);
        let p = self.profiles.toggle(&name.to_string(), now);
        self.ripple.set(p.qty, p.interval);
        p.pairs
    }

    #[func]
    fn index(&self, left: i64) -> i64 {
        self.ripple.index(left) as i64
    }
}
