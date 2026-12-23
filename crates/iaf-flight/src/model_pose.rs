//! The drawn aircraft's moving parts (`shared/aircraft/aircraft_model.gd`): the original's animation ramps, driven by
//! the levers' events and the stick, and each part's angle and visibility from them, as the flight-model part callback
//! `FUN_005a09c0` gives them (docs/part-animation.md, docs/aircraft.md). Angles in radians; the parts' ids are the
//! loader's table ids. Godot keeps the node writes.

/// The ramps, in this order (`ModelPose::ramps`).
pub const RAMPS: [&str; 10] =
    ["flaps", "gear", "speed_brake", "hook", "rudder", "elevator_l", "elevator_r", "aileron_l", "aileron_r", "bay"];
const FLAPS: usize = 0;
const GEAR: usize = 1;
const SPEED_BRAKE: usize = 2;
const HOOK: usize = 3;
const RUDDER: usize = 4;
const ELEVATOR_L: usize = 5;
const ELEVATOR_R: usize = 6;
const AILERON_L: usize = 7;
const AILERON_R: usize = 8;
const BAY: usize = 9;

pub const FLAPS_MAX: f64 = 0.29275; // 16.8°
const F16_FLAPS_FACTOR: f64 = 0.33; // event 6 on the F-16 (type 100)
pub const GEAR_MAX: f64 = 1.569; // 89.9°, 0 = down
pub const SPEED_BRAKE_MAX: f64 = 0.855; // 49°
const HOOK_MAX: f64 = 0.7855; // 45°
/// 22.5° as the exe and aircraft_model.gd write it: 0.3926 (bits, as the f64 literal; not π/8).
const RUDDER_MAX: f64 = f64::from_bits(0x3fd9_205b_c01a_36e3);
/// 30°: 0.5236 (bits, as the f64 literal; not π/6).
const ELEVATOR_MAX: f64 = f64::from_bits(0x3fe0_c154_c985_f06f);
const AILERON_MAX: f64 = 0.7855; // 45°
const RATE_CONFIG: f64 = 0.5; // S+0x300..0x360
const RATE_SURFACE: f64 = 0.7; // S+0x380..0x400
pub const BAY_MAX: f64 = 1.4;
const RATE_BAY: f64 = 3.0;
pub const EPS: f64 = 1e-5;
/// LdgDrUp (ours, the detailed models): the gear doors shut.
pub const LDG_DOORS_UP: i64 = 0x94;

/// One frame's levers and stick (aircraft_model.gd `update`'s input). `None`: the key was not given.
#[derive(Clone, Copy, Debug, Default)]
pub struct ModelInput {
    pub flaps: f64,
    pub gear_down: Option<bool>,
    pub brakes: bool,
    /// Ours, the 6-DoF jets: the speedbrakes as open as the flight model has them (0..1).
    pub speed_brake_open: Option<f64>,
    pub hook: bool,
    pub bay_open: bool,
    pub stick_x: f64,
    pub stick_y: f64,
    pub rudder: f64,
    pub on_ground: bool,
    /// The flight model's own gear ramp (rad).
    pub gear: Option<f64>,
    /// Ours: the 6-DoF's trailing-edge flaps (deg down).
    pub tef: Option<f64>,
}

/// What the crew object draws (aircraft_model.gd's fields): the pilots, the canopies, the chute.
#[derive(Clone, Copy, Debug, Default)]
pub struct Crew {
    pub visible: bool,
    pub ejected: bool,
    pub canopy_gone: bool,
    /// The canopy's angle open (rad).
    pub canopy_angle: f64,
    pub chute_angle: f64,
    pub chute_state: i64,
}

/// The lever positions last seen (the original's events retarget a ramp only when its lever moves).
#[derive(Clone, Copy, Debug, Default)]
struct Levers {
    flaps: Option<f64>,
    gear_down: Option<bool>,
    brakes: Option<bool>,
    hook: Option<bool>,
}

/// A lever moved: the first call only records the start position (no event).
fn lever<T: PartialEq + Copy>(last: &mut Option<T>, value: T) -> bool {
    let moved = last.is_some_and(|l| l != value);
    *last = Some(value);
    moved
}

/// Godot's `move_toward`.
fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta { to } else { from + (to - from).signum() * delta }
}

#[derive(Clone, Debug)]
pub struct ModelPose {
    pub type_code: i64,
    pub ramps: [f64; 10],
    targets: [f64; 10],
    levers: Levers,
    /// The flaps ramp is the 6-DoF's trailing-edge flaps: the flaperons droop with it on every jet.
    tef: bool,
    /// The rotors' angle (deg; crew object +0x10).
    rotor: f64,
}

impl ModelPose {
    /// The start ramps (FUN_005a5820): airborne gear up, flaps 0, speed brake 0; on the ground gear down, flaps
    /// 0.29275 (the full value, also on the F-16), speed brake 0.855.
    pub fn new(type_code: i64, on_ground: bool) -> Self {
        let mut ramps = [0.0; 10];
        ramps[GEAR] = if on_ground { 0.0 } else { GEAR_MAX };
        ramps[FLAPS] = if on_ground { FLAPS_MAX } else { 0.0 };
        ramps[SPEED_BRAKE] = if on_ground { SPEED_BRAKE_MAX } else { 0.0 };
        Self { type_code, ramps, targets: ramps, levers: Levers::default(), tef: false, rotor: 0.0 }
    }

    /// One frame (FUN_0059fba0 / d170 / d370 / d570 events, the rudder FUN_0059f5a0 / FUN_005a03c0, the ailerons
    /// FUN_005a03c0, the pitch mixer FUN_005a0650), the ramps moved toward their targets.
    pub fn update(&mut self, i: &ModelInput, delta: f64) {
        let t = self.type_code;
        let tg = &mut self.targets;
        if lever(&mut self.levers.flaps, i.flaps) {
            tg[FLAPS] = i.flaps * FLAPS_MAX * if t == 100 { F16_FLAPS_FACTOR } else { 1.0 };
        }
        let gear_down = i.gear_down.unwrap_or(tg[GEAR] < GEAR_MAX);
        if lever(&mut self.levers.gear_down, gear_down) {
            tg[GEAR] = if gear_down { 0.0 } else { GEAR_MAX };
        }
        if let Some(open) = i.speed_brake_open {
            tg[SPEED_BRAKE] = SPEED_BRAKE_MAX * open.clamp(0.0, 1.0);
        } else if lever(&mut self.levers.brakes, i.brakes) {
            tg[SPEED_BRAKE] = if i.brakes { SPEED_BRAKE_MAX } else { 0.0 };
        }
        if lever(&mut self.levers.hook, i.hook) {
            tg[HOOK] = if i.hook { HOOK_MAX } else { 0.0 };
        }
        tg[BAY] = if i.bay_open { BAY_MAX } else { 0.0 };
        let (sr, sp) = (i.stick_x, i.stick_y);
        tg[RUDDER] = if i.on_ground { -sr * RUDDER_MAX } else { i.rudder * RUDDER_MAX };
        let delta_wing = matches!(t, 130 | 190);
        if !i.on_ground && !delta_wing {
            tg[AILERON_L] = -AILERON_MAX * sr;
            tg[AILERON_R] = -AILERON_MAX * sr;
        }
        let a = if delta_wing { AILERON_MAX } else { ELEVATOR_MAX };
        let f = match t {
            110 | 190 | 130 => 0.5,
            100 => 0.65,
            _ => 1.0,
        };
        let m = if matches!(t, 110 | 100 | 190 | 130) { (1.0 - f) * sr * a } else { 0.0 };
        let mut l = sp * f * a - m;
        let mut r = -sp * f * a - m;
        if matches!(t, 120 | 200) {
            l *= 0.6;
            r *= 0.6;
        }
        let (li, ri) = if delta_wing { (AILERON_L, AILERON_R) } else { (ELEVATOR_L, ELEVATOR_R) };
        tg[li] = l;
        tg[ri] = r;
        for (k, (ramp, &target)) in self.ramps.iter_mut().zip(tg.iter()).enumerate() {
            let rate = match k {
                RUDDER | ELEVATOR_L | ELEVATOR_R | AILERON_L | AILERON_R => RATE_SURFACE,
                BAY => RATE_BAY,
                _ => RATE_CONFIG,
            };
            *ramp = move_toward(*ramp, target, rate * delta);
        }
        if let Some(g) = i.gear {
            self.ramps[GEAR] = g;
        }
        self.tef = i.tef.is_some();
        if let Some(tef) = i.tef {
            self.ramps[FLAPS] = tef.to_radians();
            tg[FLAPS] = self.ramps[FLAPS];
        }
    }

    /// Ends every ramp at its target at once (posed captures and tests).
    pub fn settle(&mut self) {
        self.ramps = self.targets;
    }

    /// Angle θ and visibility of part `id` (FUN_005a09c0) from the current ramps. A rotor turns 10° a call, as the
    /// crew object's (0x53eb50: frame-rate dependent, as the original).
    pub fn part_pose(&mut self, id: i64, crew: &Crew) -> (f64, bool) {
        let t = self.type_code;
        let r = &self.ramps;
        let g = r[GEAR];
        let gear_out = (g - GEAR_MAX).abs() >= EPS;
        let droop = if t == 100 || self.tef { r[FLAPS] } else { 0.0 };
        match id {
            1 => (r[AILERON_L] - droop, true),
            2 => (r[AILERON_R] + droop, true),
            5 | 6 => (r[RUDDER], true),
            7 => (-r[FLAPS], true),
            8 => (r[FLAPS], true),
            9 | 10 => {
                let mut sb = r[SPEED_BRAKE] * if id == 9 { 1.0 } else { -1.0 };
                if matches!(t, 110 | 140 | 160 | 190) {
                    sb = -sb;
                }
                (sb, t == 100 || sb.abs() >= EPS)
            }
            11 => (if t == 140 { -r[ELEVATOR_L] } else { r[ELEVATOR_L] }, true),
            12 => (if t == 140 { -r[ELEVATOR_R] } else { r[ELEVATOR_R] }, true),
            13 => (r[AILERON_L], true),
            14 => (r[AILERON_R], true),
            15 => match t {
                180 => (-g, g < 0.8889 * GEAR_MAX),
                190 => (g, g < 0.7778 * GEAR_MAX),
                110 => (-g, gear_out),
                _ => (g, gear_out),
            },
            16 => match t {
                180 => (g, g < 0.8889 * GEAR_MAX),
                190 => (-g, g < 0.7778 * GEAR_MAX),
                110 => (g, gear_out),
                _ => (-g, gear_out),
            },
            17 => match t {
                180 => (g.min(0.87264), gear_out),
                110 | 130 | 140 | 160 => (g, gear_out),
                _ => (-g, gear_out),
            },
            18 => (0.0, gear_out),
            LDG_DOORS_UP => (0.0, !gear_out),
            19 => (r[HOOK], r[HOOK].abs() >= EPS),
            0x14 | 0x15 => (0.0, crew.visible && !crew.ejected),
            0x16 | 0x17 if crew.ejected || crew.canopy_gone => (0.0, !crew.canopy_gone),
            0x16 | 0x17 => (crew.canopy_angle, crew.visible),
            0x27 => (crew.chute_angle, crew.chute_state == 2),
            0x90..=0x93 => (r[BAY], true),
            0x1d..=0x20 => {
                self.rotor += 10.0;
                if self.rotor > 360.0 {
                    self.rotor = 0.0;
                }
                (self.rotor.to_radians(), t < 0)
            }
            // Canards, turret, radar, wheels, engines…: not drawn on a flown aircraft.
            _ => (0.0, false),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn levers_retarget_only_when_moved() {
        let mut m = ModelPose::new(100, false);
        let mut i = ModelInput { gear_down: Some(true), ..Default::default() };
        m.update(&i, 0.1);
        // The first frame only records the lever.
        assert_eq!(m.ramps[GEAR], GEAR_MAX);
        i.gear_down = Some(false);
        m.update(&i, 0.1);
        i.gear_down = Some(true);
        m.update(&i, 1.0);
        assert!((m.ramps[GEAR] - (GEAR_MAX - 0.5)).abs() < 1e-12);
        // The F-16's flaperons droop with the flaps; the speed brake always drawn.
        let crew = Crew::default();
        m.ramps[FLAPS] = 0.1;
        assert_eq!(m.part_pose(1, &crew), (m.ramps[AILERON_L] - 0.1, true));
        assert!(m.part_pose(9, &crew).1);
        // A rotor turns 10° a call and wraps past 360°.
        for _ in 0..37 {
            m.part_pose(0x1d, &crew);
        }
        assert_eq!(m.rotor, 0.0);
    }
}
