//! Landing gear on a runway, a plane that may slope: per strut a spring and damper along the world vertical, and
//! tyre forces in the runway plane (rolling friction, braking, side grip, nose-wheel steering). All forces go
//! through the rigid body's force closure (modern-iaf/docs/flight-model.md §9.8).

use super::body::Body;
use crate::Vec3;

/// One strut, its wheel's contact point given with the strut fully extended.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Strut {
    /// Contact point in body axes (x forward, y right, z down from the c.g.), m.
    pub pos: Vec3,
    /// Spring (N/m) and damper (N·s/m).
    pub k: f64,
    pub c: f64,
    /// Steered by the nose-wheel steering; braked.
    pub steer: bool,
    pub brake: bool,
}

/// Tyre and runway friction on a dry runway (modern-iaf/docs/flight-model.md §9.8). No public figure for these jets'
/// tyres: the braking from NASA TP-1051's antiskid tests on a DC-9 main-gear tyre (inferred for a fighter's).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Tyres {
    /// Rolling friction on concrete (inferred).
    pub rolling: f64,
    /// The tyre's peak friction (braking and cornering together): TP-1051's maximum drag-force friction coefficient
    /// on the dry runway, about 0.55.
    pub peak: f64,
    /// Braking friction at full brake: the antiskid holds the tyre near its peak, averaging 0.91–0.93 of it on a dry
    /// runway (TP-1051's braking-behaviour index): 0.92 × 0.55.
    pub braking: f64,
    /// Side grip: the same tyre's peak (TP-1051), shared with braking through the friction circle. (Until
    /// 2026-11-16 the 1998 data's nose-wheel "grip 0.3 g", `data_set.rs`: full rudder at 66–100 kt then slid the
    /// jet 9–13° sideways with the nose wheel free.)
    pub side: f64,
}

pub const TYRES: Tyres = Tyres { rolling: 0.02, peak: 0.55, braking: 0.92 * 0.55, side: 0.55 };

/// Below this slip speed (m/s) friction grows linearly from 0 (a regularised Coulomb law, so a standing jet holds
/// still instead of chattering; inferred).
const SLIP: f64 = 0.03;

/// The slip angle (between the wheel's heading and its path) at which a rolling tyre's side force reaches its
/// friction limit; below it the force grows in proportion to the angle, the tyre's cornering stiffness (inferred: a
/// typical tyre's cornering curve; no public figure for these jets' tyres).
const CORNER_SLIP_DEG: f64 = 8.0;

/// An oleo strut's damping while it extends, × its damping while it compresses: the oil returns through a smaller
/// orifice, so the strut eases back out instead of bouncing (inferred: no public figure for these struts). At × 1
/// (until 2026-11-17) the jet pitched 0.4° nose up past level when a full stop under the brakes took the braking
/// force away, and rocked three times; at × 4 it eases back to level with no overshoot
/// (modern-iaf/docs/flight-model.md §9.8).
const REBOUND: f64 = 4.0;

/// The gear's three struts: nose, left main, right main; and the runway's tilt under the jet.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Gear {
    pub struts: [Strut; 3],
    /// The ground's slope under the jet (NED): how much its height `z` grows per metre north and per metre east, so
    /// each wheel meets the ground under itself (a sloping apron), not the height under the c.g.
    pub ground_slope: [f64; 2],
    /// Where the ground height given to the gear was taken (NED north, east): the sloping ground is a plane through
    /// that spot, so it stays in place while the jet rolls on between two readings. (Until 2026-11-18 the height
    /// moved along under the c.g. until the next reading: at 130 kt on a runway falling 1.3 % the ground dropped
    /// 2 cm each frame, the wheels left it and fell back on it every frame.)
    pub ground_at: [f64; 2],
    /// A burst tyre per strut (`limits::Limits::tyre_kt`): its wheel runs on the rim, [`BURST`]'s friction, no brake.
    pub burst: [bool; 3],
    /// A leg jammed up (0 nose, 1 left, 2 right): what the jet comes down on in its place ([`Gear::rest`]).
    pub up: Option<usize>,
}

/// The jet on two legs lies down this far (inferred: an external tank or the wing on the side of a main leg up, inside
/// the 10° of bank a landing allows; the nose down to its radome), resting this far out from its centreline, m.
const REST_BANK_DEG: f64 = 8.0;
const REST_NOSE_DEG: f64 = 5.0;
const REST_OUT_M: f64 = 4.0;

/// A burst tyre's wheel on its rim: rolling 0.3, side grip 0.3 (within a peak of 0.42), no braking (inferred: a rim
/// drags and slides on concrete; the jet pulls toward that side).
pub const BURST: Tyres = Tyres { rolling: 0.3, peak: 0.42, braking: 0.0, side: 0.3 };

/// Where each braked tyre sticks to the runway (world, NED), if it does: a held brake pins the tyre to its spot
/// through a stiff tangential spring until the spring's pull exceeds the braking friction (a "bristle" model, so a
/// braked jet stands still against its idle thrust; inferred). Updated once per frame by [`Gear::update`].
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Anchors(pub [Option<Vec3>; 3]);

/// The anchor spring's stiffness and damping, × the strut's (1.5 cm of give under the strut's load; inferred).
const ANCHOR_K: f64 = 10.0;

/// What the pilot does to the wheels.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Wheels {
    /// Brake pedals 0…1 (both).
    pub brake: f64,
    /// Nose-wheel angle, deg, positive right.
    pub steer: f64,
    /// The nose-wheel steering is off: the nose wheel castors, rolling along its path with no side force.
    pub castor: bool,
}

impl Gear {
    /// A tricycle gear: the mains `track` apart, `wheelbase` behind the nose wheel, the c.g. `height` above the
    /// ground with the struts extended; `nose_share` of the weight on the nose wheel; springs that sink `sag` m
    /// under `weight` N and damp at ratio `zeta` (inferred values per jet in `jets.rs`).
    pub fn tricycle(wheelbase: f64, track: f64, height: f64, nose_share: f64, weight: f64, sag: f64) -> Gear {
        const ZETA: f64 = 0.6;
        let main_x = -nose_share * wheelbase;
        let strut = |x: f64, y: f64, share: f64, nose: bool| {
            let load = weight * share;
            let k = load / sag;
            let c = 2.0 * ZETA * (k * load / crate::units::G).sqrt();
            Strut { pos: Vec3::new(x, y, height), k, c, steer: nose, brake: !nose }
        };
        let main = (1.0 - nose_share) / 2.0;
        Gear {
            struts: [
                strut(main_x + wheelbase, 0.0, nose_share, true),
                strut(main_x, -track / 2.0, main, false),
                strut(main_x, track / 2.0, main, false),
            ],
            ground_slope: [0.0; 2],
            ground_at: [0.0; 2],
            burst: [false; 3],
            up: None,
        }
    }

    /// Strut `n`, or what stands for it with its leg up: the airframe's lowest point there, on the runway once the jet
    /// has leaned or nosed down onto it.
    fn rest(&self, n: usize) -> Strut {
        let s = self.struts[n];
        if self.up != Some(n) {
            return s;
        }
        let pos = if n == 0 {
            let z = self.struts[1].pos.z - (s.pos.x - self.struts[1].pos.x) * REST_NOSE_DEG.to_radians().tan();
            Vec3::new(s.pos.x, 0.0, z)
        } else {
            let z = s.pos.z - (REST_OUT_M + s.pos.y.abs()) * REST_BANK_DEG.to_radians().tan();
            Vec3::new(s.pos.x, REST_OUT_M * s.pos.y.signum(), z)
        };
        Strut { pos, steer: false, brake: false, ..s }
    }

    /// The wheels' height set from the drawn model: at weight `weight` (N), standing on level ground, every tyre's
    /// bottom `height` m below the c.g. (the model's wheels as drawn; the struts' static sag added to their extended
    /// length). The static loads share the weight by the wheels' places along the body.
    pub fn set_static_height(&mut self, height: f64, weight: f64) {
        let Some(sag) = self.static_sag(weight) else { return };
        for (s, sag) in self.struts.iter_mut().zip(sag) {
            s.pos.z = height + sag;
        }
    }

    /// Each strut's compression (m) standing on level ground at weight `weight` (N): the static loads share the
    /// weight by the wheels' places along the body. None for a gear with the nose wheel not ahead of the mains.
    pub fn static_sag(&self, weight: f64) -> Option<[f64; 3]> {
        let (nose_x, main_x) = (self.struts[0].pos.x, self.struts[1].pos.x);
        if nose_x - main_x <= 0.0 {
            return None;
        }
        let nose_share = -main_x / (nose_x - main_x);
        Some(std::array::from_fn(|n| {
            let share = if n == 0 { nose_share } else { (1.0 - nose_share) / 2.0 };
            weight * share / self.struts[n].k
        }))
    }

    /// A strut's wheel on the runway at `ground_z` (at `ground_at`; under the wheel by `ground_slope`): the compressed
    /// wheel's position in body axes (the strut gives along its body z axis, inferred), its world position and
    /// velocity, and its normal load (N); None in the air. The wheel is on the runway while its strut is compressed;
    /// the load is 0 while the damper holds an extending strut back.
    fn contact(&self, s: &Strut, b: &Body, ground_z: f64) -> Option<(Vec3, Vec3, Vec3, f64)> {
        let depth = self.depth(b.pos + b.att.rotate(s.pos), ground_z);
        let [north, east] = self.ground_slope;
        if depth <= 0.0 {
            return None;
        }
        let r = s.pos - Vec3::new(0.0, 0.0, depth);
        let v = b.att.rotate(b.vel + b.omega.cross(r));
        // The strut's compression rate: the wheel's sink against the ground it rolls over (down a slope the wheel
        // sinks with the runway and the strut stands still).
        let rate = v.z - north * v.x - east * v.y;
        // An extending strut damps harder (`REBOUND`).
        let c = if rate < 0.0 { s.c * REBOUND } else { s.c };
        Some((r, b.pos + b.att.rotate(r), v, (s.k * depth + c * rate).max(0.0)))
    }

    /// How far the world point `w` (NED) lies below the runway at `ground_z` (at `ground_at`, sloping by
    /// `ground_slope`), m; negative above it.
    pub fn depth(&self, w: Vec3, ground_z: f64) -> f64 {
        let ([north, east], [x, y]) = (self.ground_slope, self.ground_at);
        w.z - (ground_z + north * (w.x - x) + east * (w.y - y))
    }

    /// Weight on wheels: a strut is compressed (a wheel on the runway at `ground_z`).
    pub fn on_ground(&self, b: &Body, ground_z: f64) -> bool {
        (0..3).any(|n| self.contact(&self.rest(n), b, ground_z).is_some())
    }

    /// Each strut's normal load (N) on a runway at `ground_z`.
    pub fn loads(&self, b: &Body, ground_z: f64) -> [f64; 3] {
        [0, 1, 2].map(|n| self.contact(&self.rest(n), b, ground_z).map_or(0.0, |c| c.3))
    }

    /// Body-axis force and moment from the runway at world height `ground_z` (NED, down positive), and each
    /// strut's normal load (N).
    pub fn forces(&self, b: &Body, ground_z: f64, w: &Wheels, t: &Tyres, anchors: &Anchors) -> (Vec3, Vec3, [f64; 3]) {
        let (mut f, mut m, mut loads) = (Vec3::ZERO, Vec3::ZERO, [0.0; 3]);
        for n in 0..3 {
            let s = &self.rest(n);
            let Some((r, p, v, normal)) = self.contact(s, b, ground_z) else { continue };
            loads[n] = normal;
            let t = if self.burst[n] || self.up == Some(n) { &BURST } else { t };
            // The wheel's rolling direction on the runway; none when the wheel points straight up or down (a nose-
            // or tail-first impact): then the runway pushes only.
            let steer = if s.steer { w.steer.to_radians() } else { 0.0 };
            let heading = b.att.rotate(Vec3::new(steer.cos(), steer.sin(), 0.0));
            let castor = s.steer && w.castor && v.x.hypot(v.y) > SLIP;
            let heading = if castor { v } else { heading };
            let tangential = match Vec3::new(heading.x, heading.y, 0.0).try_normalize() {
                None => Vec3::ZERO,
                Some(roll) => {
                    let side = Vec3::new(-roll.y, roll.x, 0.0);
                    let sat = |u: f64| (u / SLIP).clamp(-1.0, 1.0);
                    let mu_roll = t.rolling + if s.brake { t.braking * w.brake.clamp(0.0, 1.0) } else { 0.0 };
                    // Braking and cornering share the tyre's peak (a friction circle): a braked tyre grips less
                    // sideways (TP-1051: the side force falls during antiskid braking).
                    let mu_side = t.side.min((t.peak * t.peak - mu_roll * mu_roll).max(0.0).sqrt());
                    // The side force grows with the slip angle up to `CORNER_SLIP_DEG`, then holds at the friction
                    // limit; at walking pace and below, the regularised Coulomb law (a standing jet holds still).
                    let (v_roll, v_side) = (v.dot(roll), v.dot(side));
                    let corner = SLIP.max(v_roll.abs() * CORNER_SLIP_DEG.to_radians().tan());
                    let held =
                        anchors.0[n].map(|a| Self::anchor_force(s, p, v, a)).filter(|h| h.length() <= mu_roll * normal);
                    held.unwrap_or_else(|| {
                        roll * -(mu_roll * normal * sat(v_roll))
                            - side * (mu_side * normal * (v_side / corner).clamp(-1.0, 1.0))
                    })
                }
            };
            let fb = b.att.rotate_inv(Vec3::new(0.0, 0.0, -normal) + tangential);
            f += fb;
            m += r.cross(fb);
        }
        (f, m, loads)
    }

    /// The anchor spring's horizontal pull on a tyre at `p` moving at `v` (world).
    fn anchor_force(s: &Strut, p: Vec3, v: Vec3, a: Vec3) -> Vec3 {
        let d = Vec3::new(p.x - a.x, p.y - a.y, 0.0);
        let vh = Vec3::new(v.x, v.y, 0.0);
        d * -(ANCHOR_K * s.k) - vh * (ANCHOR_K.sqrt() * s.c)
    }

    /// After a frame: a braked tyre on the runway that has (nearly) stopped sticks where it is; one whose anchor
    /// pulls harder than its braking friction, or that leaves the runway or loses its brake, slides again.
    pub fn update(&self, b: &Body, ground_z: f64, w: &Wheels, t: &Tyres, anchors: &mut Anchors) {
        for n in 0..3 {
            let s = &self.rest(n);
            let held = match self.contact(s, b, ground_z) {
                Some((_, p, v, normal)) if s.brake && !self.burst[n] && w.brake > 0.0 && normal > 0.0 => {
                    let cap = (t.rolling + t.braking * w.brake.clamp(0.0, 1.0)) * normal;
                    match anchors.0[n] {
                        Some(a) => (Self::anchor_force(s, p, v, a).length() <= cap).then_some(a),
                        None => (Vec3::new(v.x, v.y, 0.0).length() < SLIP).then_some(p),
                    }
                }
                _ => None,
            };
            anchors.0[n] = held;
        }
    }
}

/// The F-15E's normal nose-wheel steering range, deg; the NWS button selects the manoeuvring range, the jet's
/// [`super::jets::Jet::nws_deg`] (45°) (TO 1F-15E-1 p. 1-21).
pub const F15_NWS_NORMAL_DEG: f64 = 15.0;
/// Without anti-skid (OFF, the emergency brakes) a pedal pressed past this locks the wheels: the tyres slide (inferred
/// point).
const SKID_PEDAL: f64 = 0.8;
/// A sliding (locked) tyre's friction against the anti-skid's braking: TP-1051's locked-wheel runs give about 0.6
/// of the peak friction against the anti-skid's 0.92 (inferred from its dry-runway plots).
const SKID_K: f64 = 0.6 / 0.92;
/// The brake pulser's mean braking against the anti-skid's (inferred: the TO gives no figure; it interrupts the
/// pressure "repeatedly").
const PULSER_K: f64 = 0.7;
/// The arresting hook's travel times, s: down by gravity and its dashpot, up by utility hydraulic pressure (inferred).
const HOOK_DOWN_S: f64 = 1.0;
const HOOK_UP_S: f64 = 4.0;

/// The F-15E's brake and steering controls and the arresting hook (TO 1F-15E-1 pp. 1-21 to 1-23).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct F15Brakes {
    /// The anti-skid switch: 0 OFF, 1 PULSER, 2 NORM.
    pub anti_skid: u8,
    /// The emergency brake / steering handle pulled: the brakes and the steering on the JFS accumulator, no anti-skid
    /// (it stays pulled until reset).
    pub emer: bool,
    /// The NWS button's manoeuvring range (on the ground; off as the nose strut extends).
    pub nws_high: bool,
    /// The arresting hook switch DOWN, and the hook's travel 0 (up and locked) … 1 (down).
    pub hook_down: bool,
    pub hook: f64,
    /// The anti-skid failed: the pulser brakes at NORM (TO 1F-15E-1 pp. 3-31, 3-32; TO 1F-15A-1 p. 3-30).
    pub failed: bool,
    /// The JFS accumulators' brake applications used, the emergency brakes pressed at the last step, and nothing left.
    pub used: f64,
    pressed: bool,
    pub spent: bool,
}

impl Default for F15Brakes {
    fn default() -> F15Brakes {
        F15Brakes {
            anti_skid: 2,
            emer: false,
            nws_high: false,
            hook_down: false,
            hook: 0.0,
            failed: false,
            used: 0.0,
            pressed: false,
            spent: false,
        }
    }
}

impl F15Brakes {
    /// A switch set: "anti_skid" 0 OFF, 1 PULSER, 2 NORM; "emer_brake" 1 pulled, 0 reset; "nws_high" 1 the
    /// manoeuvring range (only with weight on the nose wheel, `on_ground`); "hook" 0 UP, 1 DOWN. False for another
    /// name.
    pub fn set(&mut self, name: &str, pos: i8, on_ground: bool) -> bool {
        let b = |now: bool| super::fuel::next_pos(i8::from(now), pos, 2) == 1;
        match name {
            "anti_skid" => self.anti_skid = super::fuel::next_pos(self.anti_skid as i8, pos, 3) as u8,
            "emer_brake" => self.emer = b(self.emer),
            "nws_high" => self.nws_high = on_ground && b(self.nws_high),
            "hook" => self.hook_down = b(self.hook_down),
            _ => return false,
        }
        true
    }

    /// A switch's position ([`F15Brakes::set`]'s values); None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        Some(match name {
            "anti_skid" => self.anti_skid as i8,
            "emer_brake" => i8::from(self.emer),
            "nws_high" => i8::from(self.nws_high),
            "hook" => i8::from(self.hook_down),
            _ => return None,
        })
    }

    /// A step of `dt` s: the hook moves (up only with utility hydraulic pressure, `utl`); the manoeuvring range
    /// ends in the air.
    pub fn step(&mut self, dt: f64, on_ground: bool, utl: bool) {
        self.nws_high &= on_ground;
        if self.hook_down {
            self.hook = (self.hook + dt / HOOK_DOWN_S).min(1.0);
        } else if utl {
            self.hook = (self.hook - dt / HOOK_UP_S).max(0.0);
        }
    }

    /// The emergency brakes over `dt` s at pedal travel `pedal`: with the utility system charging the JFS accumulators
    /// (`charged`) they last; without it each press uses one of the applications they hold, and a held one more
    /// ("repeated brake applications deplete the system faster than a smooth steady application", TO 1F-15E-1 p. 3-32).
    pub fn accumulator(&mut self, a: &super::emergencies::Accumulator, pedal: f64, charged: bool, dt: f64) {
        if charged {
            (self.used, self.spent) = (0.0, false);
        }
        let on = self.emer && pedal > 0.1;
        if on && !charged {
            self.used += if self.pressed { dt / a.held_s } else { 1.0 };
            self.spent = self.used > a.applications;
        }
        self.pressed = on;
    }

    /// The JFS handle takes one of the two accumulators, half of what they hold. False: too little left to turn the JFS.
    pub fn jfs_start(&mut self, a: &super::emergencies::Accumulator) -> bool {
        let one = a.applications / 2.0;
        let ok = a.applications - self.used >= one;
        self.used += if ok { one } else { 0.0 };
        ok
    }

    /// The ground crew's hand pump on the accumulators for `dt` s, one of them in `pump_s`.
    pub fn hand_pump(&mut self, a: &super::emergencies::Accumulator, pump_s: f64, dt: f64) {
        self.used = (self.used - 0.5 * a.applications * dt / pump_s).max(0.0);
        self.spent &= self.used > a.applications;
    }

    /// The braking at pedal travel `pedal` (0…1) against the anti-skid's (the `Wheels::brake` to use): NORM the
    /// pedal's; PULSER [`PULSER_K`] of it; OFF and the emergency brakes the pedal's until the wheels lock, then the
    /// sliding tyre's (TO 1F-15E-1 p. 1-22: "emergency brakes may feel more sensitive than normal brakes because
    /// anti-skid protection is not available").
    pub fn braking(&self, pedal: f64) -> f64 {
        match (self.emer, self.anti_skid) {
            (true, _) if self.spent => 0.0,
            (false, 2) if self.failed => pedal * PULSER_K,
            (false, 2) => pedal,
            (false, 1) => pedal * PULSER_K,
            _ if pedal > SKID_PEDAL => pedal * SKID_K,
            _ => pedal,
        }
    }

    /// The nose-wheel steering's limit, deg, the jet's manoeuvring range `high_deg` with the NWS button.
    pub fn nws_deg(&self, high_deg: f64) -> f64 {
        if self.nws_high { high_deg } else { F15_NWS_NORMAL_DEG.min(high_deg) }
    }

    /// The ANTI-SKID caution, with the gear down: the anti-skid failed ("whenever the landing gear is down and a system
    /// failure is detected", TO 1F-15E-1 section I) or out of NORM (PULSER, p. 1-22; OFF inferred alike).
    pub fn caution(&self, gear_down: bool) -> bool {
        gear_down && (self.failed || self.anti_skid != 2)
    }

    /// The HOOK caution: the hook not up and locked.
    pub fn hook_caution(&self) -> bool {
        self.hook > 0.0
    }
}

/// MAAS's greatest engagement ground speed (kt; TO 1F-15A-1 figure 3-3, "Arrestment gear data": MAAS 150 knots; the
/// same table in our copy of TO 1F-15E-1, table 3-1, lost its numbers in the scan). The IAF's arresting gear is MAAS
/// (BAK-12 based; modern-iaf/docs/research/f15i.md).
pub const ARREST_MAX_KT: f64 = 150.0;
/// Over this ground speed the hook fails at the cable (kt; inferred from figure 3-3's note: "engagements may be made
/// at speeds slightly higher ... but there is then a possibility of hook failure").
pub const ARREST_FAIL_KT: f64 = 165.0;
/// The cable's runout: a standard BAK-12's 950 ft (m, inferred for MAAS).
pub const ARREST_RUNOUT_M: f64 = 290.0;
/// The hook's point behind the c.g. (m, inferred from the F-15's drawings: the hook hangs under the engines' nozzles).
pub const HOOK_ARM_M: f64 = 6.0;
/// Below this ground speed the cable's pull fades out: the jet stops on it, held, not pulled back (m/s, inferred).
const ARREST_HOLD_MS: f64 = 0.5;

/// The runways' arresting cables and the hook's catch: the hook down on the ground crossing a cable engages it, and
/// the cable then pulls the jet to a stop in its runout; the hook up lets it go.
#[derive(Clone, Debug, Default)]
pub struct Arrest {
    /// Each cable's two ends (NED north, east).
    pub cables: Vec<[[f64; 2]; 2]>,
    /// The hook's point the step before (NED north, east), while it is down on the ground.
    last: Option<[f64; 2]>,
    /// Engaged: the cable's deceleration (m/s²), set by the speed at the catch.
    pub engaged: Option<f64>,
    /// The hook failed at a cable taken too fast: it catches nothing more.
    pub hook_failed: bool,
}

impl Arrest {
    /// The scene's origin moved by `d` (east, north): the cables keep their place.
    pub fn rebase_origin(&mut self, d: [f64; 2]) {
        for p in self.cables.iter_mut().flatten().chain(self.last.iter_mut()) {
            p[0] -= d[1];
            p[1] -= d[0];
        }
    }

    /// A step: the hook's point `hook` (NED north, east), the hook down on the ground `down`, the ground speed `gs`
    /// (m/s).
    pub fn step(&mut self, hook: [f64; 2], down: bool, gs: f64) {
        if !down {
            (self.engaged, self.last) = (None, None);
            return;
        }
        if let Some(a) = self.last.filter(|_| self.engaged.is_none() && !self.hook_failed)
            && self.cables.iter().any(|c| crosses(a, hook, c[0], c[1]))
        {
            if gs * KT > ARREST_FAIL_KT {
                self.hook_failed = true;
            } else {
                self.engaged = Some(gs * gs / (2.0 * ARREST_RUNOUT_M));
            }
        }
        self.last = Some(hook);
    }

    /// The cable's pull on a jet of `mass` kg moving at `v` (NED, m/s): against its ground track (NED, N).
    pub fn force(&self, mass: f64, v: Vec3) -> Vec3 {
        let (Some(a), s) = (self.engaged, v.x.hypot(v.y)) else { return Vec3::ZERO };
        if s < 1.0e-3 {
            return Vec3::ZERO;
        }
        let f = mass * a * (s / ARREST_HOLD_MS).min(1.0) / s;
        Vec3::new(-v.x * f, -v.y * f, 0.0)
    }
}

/// m/s → kt.
const KT: f64 = 1.943_844;

/// The segment a–b crosses the segment c–d.
fn crosses(a: [f64; 2], b: [f64; 2], c: [f64; 2], d: [f64; 2]) -> bool {
    let side = |p: [f64; 2], q: [f64; 2], r: [f64; 2]| (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]);
    side(a, b, c) * side(a, b, d) < 0.0 && side(c, d, a) * side(c, d, b) < 0.0
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sixdof::Quat;

    /// A cable across the runway at 100 m: the hook down rolling over it at 140 kt catches it and the jet stops in the
    /// runout; at 170 kt the hook fails; the hook up lets the jet go.
    #[test]
    fn the_hook_catches_a_cable() {
        let mass = 20_000.0;
        let run = |kt: f64| {
            let mut a = Arrest { cables: vec![[[100.0, -20.0], [100.0, 20.0]]], ..Arrest::default() };
            let (mut x, mut v, dt) = (0.0, kt / KT, 0.01);
            for _ in 0..6000 {
                a.step([x, 0.0], true, v);
                v += a.force(mass, Vec3::new(v, 0.0, 0.0)).x / mass * dt;
                x += v * dt;
            }
            (a, x, v)
        };
        let (a, x, v) = run(140.0);
        assert!(a.engaged.is_some() && v < 0.6 && x > 100.0 && x < 100.0 + ARREST_RUNOUT_M + 5.0, "{x} {v}");
        let (a, x, _) = run(170.0);
        assert!(a.hook_failed && a.engaged.is_none() && x > 1000.0);
        let mut a = run(140.0).0;
        a.step([400.0, 0.0], false, 0.0);
        assert!(a.engaged.is_none() && a.force(mass, Vec3::new(1.0, 0.0, 0.0)) == Vec3::ZERO);
    }

    #[test]
    fn nose_first_impact_pushes_back() {
        // Pointing straight down onto the runway, the wheels have no rolling direction: the runway still pushes.
        let g = Gear::tricycle(4.0, 2.4, 1.75, 0.12, 100_000.0, 0.15);
        let att = Quat::from_euler(0.0, -std::f64::consts::FRAC_PI_2, 0.0);
        // The nose wheel's contact point is 1.75 m along the body z axis: horizontal now; sink the c.g. so the
        // nose strut's wheel is 0.1 m into the runway.
        let nose = att.rotate(g.struts[0].pos);
        let b = Body::new(Vec3::new(0.0, 0.0, 0.1 - nose.z), Vec3::new(0.0, 0.0, 0.0), att);
        let (f, _, loads) = g.forces(&b, 0.0, &Wheels::default(), &TYRES, &Anchors::default());
        assert!(loads[0] > 0.0, "{loads:?}");
        assert!(b.att.rotate(f).z < 0.0, "pushed up: {f:?}");
    }

    #[test]
    fn the_drawn_wheels_set_the_static_height() {
        // At its weight, level with the c.g. 1.674 m over the ground (the Sufa model's wheels), the struts carry the
        // whole weight: the drawn tyres stand on the ground.
        let w = 110_000.0;
        let mut g = Gear::tricycle(4.0, 2.4, 1.75, 0.12, 90_000.0, 0.15);
        g.set_static_height(1.674, w);
        let b = Body::new(Vec3::new(0.0, 0.0, -1.674), Vec3::ZERO, Quat::from_euler(0.0, 0.0, 0.0));
        let total: f64 = g.loads(&b, 0.0).iter().sum();
        assert!((total - w).abs() < 1.0, "{total}");
        assert!(g.struts.iter().all(|s| s.pos.z > 1.674), "the struts extended beyond the drawn wheels");
    }

    #[test]
    fn each_wheel_meets_the_ground_under_itself() {
        // The ground rises 5 cm per metre to the east: the right main wheel (east, heading north) is deeper in it.
        let mut g = Gear::tricycle(4.0, 2.4, 1.75, 0.12, 100_000.0, 0.15);
        let b = Body::new(Vec3::new(0.0, 0.0, -1.65), Vec3::ZERO, Quat::from_euler(0.0, 0.0, 0.0));
        let level = g.loads(&b, 0.0);
        g.ground_slope = [0.0, -0.05];
        let tilted = g.loads(&b, 0.0);
        assert!((level[1] - level[2]).abs() < 1e-6);
        assert!(tilted[2] > level[2] && tilted[1] < level[1], "{tilted:?}");
    }

    #[test]
    fn the_f15e_brakes_steering_and_hook() {
        let mut b = F15Brakes::default();
        assert_eq!((b.braking(1.0), b.nws_deg(45.0), b.caution(true)), (1.0, 15.0, false));
        b.set("anti_skid", 1, true);
        assert!((b.braking(1.0) - PULSER_K).abs() < 1e-12 && b.caution(true) && !b.caution(false));
        b.set("anti_skid", 0, true);
        assert_eq!(b.braking(0.5), 0.5);
        assert!((b.braking(1.0) - SKID_K).abs() < 1e-12, "locked wheels");
        b.set("nws_high", 1, false);
        assert!(!b.nws_high, "only on the ground");
        b.set("nws_high", -1, true);
        assert_eq!(b.nws_deg(45.0), 45.0);
        b.step(0.1, false, true);
        assert!(!b.nws_high, "the strut extends");
        b.set("hook", 1, false);
        b.step(0.5, false, true);
        assert!(b.hook_caution() && b.hook == 0.5);
        b.set("hook", 0, false);
        b.step(10.0, false, false);
        assert_eq!(b.hook, 0.5, "no utility pressure: stays where it is");
        b.step(10.0, false, true);
        assert!(!b.hook_caution());
    }
}
