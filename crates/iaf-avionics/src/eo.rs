//! The player's EO sensor (docs/mfd.md "FLIR (6), TV (5)"): the controller's EO mode (ctl+0x7f4: 1 TV weapon, 2 FLIR
//! pod), the camera of view slot 1 (type 0xb: `FUN_005817a0` start, `FUN_005805e0` angles, `FUN_00581b30` slew,
//! `FUN_005820e0` / `FUN_00582160` zoom), WIDE / SPOT (the FLIR object's +0x14), the laser flag (ctl+0x960) and the
//! FLIR / TV page values (`FUN_0045d7f0` / `FUN_004604c0`).
//!
//! World frame X east, Y north, Z up, metres, radians, sim seconds; headings clockwise from north. A base is the jet's
//! (heading, pitch).

use crate::vec3::Vec3;
use std::f64::consts::PI;

/// The start elevation (0xbdb2b8c2 = −5°).
pub const EL0: f64 = -0.08726646;
/// Zoom 1, 2, 4, 8 (`FUN_005820e0` while < 8, `FUN_00582160` while > 1).
const ZOOM_MAX: f64 = 8.0;
/// The FLIR / TV page scales (0x601354 = 4/π: ±45° = ±56 px about −5°; 0x601524 = 6/π: ±30°).
const FLIR_K: f64 = 1.2732395;
const TV_K: f64 = 1.9098593;
/// 1/1853 NM per m (0x60c4a0); "XXX.X" from 20 NM (0x60c4a8).
const NM: f64 = 1853.0;
/// The slew keys' rest value (DAT_00843b84 / 88).
const KEYS_REST: (i64, i64) = (6, 6);

/// The controller's EO mode.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Mode {
    #[default]
    None = 0,
    Tv = 1,
    Flir = 2,
}

/// The gimbal limits by the store's class (`FUN_005817a0`): az ±, el max / min.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Limits {
    pub az: f64,
    pub el_max: f64,
    pub el_min: f64,
}

/// Class 0x1a (660, the pod): az ±45°, el +30° / −80°.
pub const POD_LIMITS: Limits = Limits { az: PI / 4.0, el_max: PI / 6.0, el_min: -1.3962634015954636 };
/// The weapons: az ±30°, el +15° / −45°.
pub const WEAPON_LIMITS: Limits = Limits { az: PI / 6.0, el_max: PI / 12.0, el_min: -PI / 4.0 };

/// What the camera looks at (+0x50: 1 free from the slew rates, 2 tracking; +0x1e0 point, +0x60 unit).
#[derive(Clone, Debug, PartialEq)]
pub enum Aim {
    Free,
    Point(Vec3),
    Unit(String),
}

#[derive(Clone, Debug)]
pub struct Eo {
    pub mode: Mode,
    /// Slot 1 holds the EO camera once one was started; it stays (zoom keys still act on it).
    camera: bool,
    limits: Limits,
    /// Ours (Modern IAF): the tracking angles wrap below −π too (guided.rs `wrap`).
    pub short_way: bool,
    aim: Aim,
    /// +0x1e0: the tracked point (a tracked unit's last position).
    point: Vec3,
    /// +0x1ec / +0x1f0.
    az: f64,
    el: f64,
    /// +0x1f4 az, +0x1f8 el (rad/s).
    rate: (f64, f64),
    /// +0x1d8.
    t0: f64,
    /// +0xc.
    zoom: f64,
    /// +0x208 / +0x220: the base frozen when a slew starts from tracking; None = the jet's live one.
    frozen: Option<(f64, f64)>,
    /// The FLIR object's +0x14 (false = WIDE).
    spot: bool,
    /// ctl+0x960.
    pub laser: bool,
    /// weapons.ibx _debugParam008 (0.09): °/s per key unit (±100) at zoom 1.
    pub pan_k: f64,
    keys: (i64, i64),
}

impl Default for Eo {
    fn default() -> Self {
        Eo {
            mode: Mode::None,
            camera: false,
            limits: POD_LIMITS,
            short_way: false,
            aim: Aim::Free,
            point: Vec3::ZERO,
            az: 0.0,
            el: EL0,
            rate: (0.0, 0.0),
            t0: 0.0,
            zoom: 1.0,
            frozen: None,
            spot: false,
            laser: false,
            pan_k: 0.09,
            keys: KEYS_REST,
        }
    }
}

impl Eo {
    pub fn camera(&self) -> bool {
        self.camera
    }
    pub fn limits(&self) -> Limits {
        self.limits
    }
    pub fn aim(&self) -> &Aim {
        &self.aim
    }
    pub fn point(&self) -> Vec3 {
        self.point
    }
    pub fn zoom(&self) -> f64 {
        self.zoom
    }
    pub fn spot(&self) -> bool {
        self.spot
    }
    /// The base frozen by a slew from tracking.
    pub fn frozen(&self) -> Option<(f64, f64)> {
        self.frozen
    }
    /// The slew rates (az, el) in rad/s.
    pub fn rate(&self) -> (f64, f64) {
        self.rate
    }

    fn set_aim(&mut self, aim: Aim) {
        if let Aim::Point(p) = aim {
            self.point = p;
        }
        self.aim = aim;
    }

    /// `FUN_00450280` → `FUN_005817a0` with a store: EO mode `mode`, limits by the store's class (`pod` = class 0x1a),
    /// the aim. The zoom starts at 1 only when slot 1 had no EO camera.
    pub fn start(&mut self, mode: Mode, pod: bool, aim: Aim, t: f64) {
        self.mode = mode;
        self.limits = if pod { POD_LIMITS } else { WEAPON_LIMITS };
        self.az = 0.0;
        self.el = EL0;
        self.rate = (0.0, 0.0);
        self.t0 = t;
        self.frozen = None;
        self.set_aim(aim);
        if !self.camera {
            self.zoom = 1.0;
            self.camera = true;
        }
        self.keys = KEYS_REST;
    }

    /// `FUN_0044e6e0`: leaving the EO master modes.
    pub fn stop(&mut self) {
        self.mode = Mode::None;
    }

    /// `FUN_005805e0`: the camera's (az, el) at `t` against `base` from `eye`; tracking stores them (unclamped) as the
    /// new az / el; then clamped to the limits.
    pub fn angles(
        &mut self,
        t: f64,
        base: (f64, f64),
        eye: Vec3,
        unit_pos: &dyn Fn(&str) -> Option<Vec3>,
    ) -> (f64, f64) {
        let b = self.frozen.unwrap_or(base);
        let wrap = |a: f64| crate::guided::wrap(a, self.short_way);
        let (a, e) = match &self.aim {
            Aim::Free => (self.az + self.rate.0 * (t - self.t0), self.el + self.rate.1 * (t - self.t0)),
            aim => {
                if let Aim::Unit(k) = aim
                    && let Some(p) = unit_pos(k)
                {
                    self.point = p;
                }
                let d = self.point - eye;
                let a = wrap(d.x.atan2(d.y) - b.0);
                let e = wrap(d.z.atan2(d.x.hypot(d.y)) - b.1);
                self.az = a;
                self.el = e;
                (a, e)
            }
        };
        let l = self.limits;
        (a.clamp(-l.az, l.az), e.min(l.el_max).max(l.el_min))
    }

    /// The camera's line of sight (world unit vector) for angles `ae` on `base`: heading + az, pitch + el, roll 0.
    pub fn los(&self, ae: (f64, f64), base: (f64, f64)) -> Vec3 {
        let b = self.frozen.unwrap_or(base);
        let (h, p) = (b.0 + ae.0, b.1 + ae.1);
        Vec3::new(h.sin() * p.cos(), h.cos() * p.cos(), p.sin())
    }

    /// Event 0x8a(x, y) (Ctrl+arrows, ±100; release 0): `lock` = (`centre`, a TV weapon launched). With the keys
    /// released and (a launched TV weapon or FLIR) the camera locks on `centre`; else `FUN_00581b30`: a changed (x, y) restarts the slew from the current angles (from
    /// tracking: free, the base frozen) at 0.09·x / zoom, 0.09·y / zoom °/s.
    pub fn pan(
        &mut self,
        keys: (i64, i64),
        t: f64,
        base: (f64, f64),
        eye: Vec3,
        lock: (Aim, bool),
        unit_pos: &dyn Fn(&str) -> Option<Vec3>,
    ) {
        let (centre, launched) = lock;
        if self.mode == Mode::None || !self.camera {
            return;
        }
        if keys.0.abs() < 10 && keys.1.abs() < 10 && (launched || self.mode == Mode::Flir) {
            self.frozen = None;
            self.set_aim(centre);
            self.keys = KEYS_REST;
            return;
        }
        if keys == self.keys {
            return;
        }
        self.keys = keys;
        if self.aim == Aim::Free {
            (self.az, self.el) = self.angles(t, base, eye, unit_pos);
        } else {
            self.angles(t, base, eye, unit_pos); // the stored az / el are the current ones
            self.aim = Aim::Free;
            self.frozen = Some(base);
        }
        self.t0 = t;
        let k = self.pan_k.to_radians() / self.zoom;
        self.rate = (k * keys.0 as f64, k * keys.1 as f64);
    }

    /// Events 0x14 / 0x15 on the EO camera: ×2 while < 8 / ×0.5 while > 1, the slew rates the other way; az0 / t0 stay
    /// (original quirk: zooming during a slew jumps the picture).
    pub fn zoom_step(&mut self, zoom_in: bool) {
        if !self.camera {
            return;
        }
        if zoom_in && self.zoom < ZOOM_MAX {
            self.zoom *= 2.0;
            self.rate = (self.rate.0 * 0.5, self.rate.1 * 0.5);
        } else if !zoom_in && self.zoom > 1.0 {
            self.zoom *= 0.5;
            self.rate = (self.rate.0 * 2.0, self.rate.1 * 2.0);
        }
    }

    /// Event 0x20 (FLIR OSB 5): WIDE ↔ SPOT and three zoom steps in (to SPOT) or out (to WIDE).
    pub fn wide_spot(&mut self) {
        let was = self.spot;
        self.spot = !self.spot;
        for _ in 0..3 {
            self.zoom_step(!was);
        }
    }

    /// Event 0x6a (L, FLIR OSB 3): only with the pod fitted (ctl+0x93c).
    pub fn laser_key(&mut self, pod_fitted: bool) {
        if pod_fitted {
            self.laser = !self.laser;
        }
    }

    /// The page zoom 1..10.
    fn page_zoom(&self) -> i64 {
        (self.zoom as i64).clamp(1, 10)
    }

    /// The FLIR page (`FUN_0045d7f0` → state+0x5e0..0x600): zoom, gimbal u / v, the range text.
    pub fn flir_page(&self, ae: (f64, f64), range_m: f64) -> (i64, f64, f64, String) {
        let nm = range_m / NM;
        let range = if nm >= 20.0 { "XXX.X".to_owned() } else { format!("{nm:3.1}") };
        (self.page_zoom(), ae.0 * FLIR_K, (ae.1 - EL0) * FLIR_K, range)
    }

    /// The TV page (`FUN_004604c0` → state+0x5e0..0x5f4): zoom, seeker u / v.
    pub fn tv_page(&self, ae: (f64, f64)) -> (i64, f64, f64) {
        (self.page_zoom(), ae.0 * TV_K, ae.1 * TV_K)
    }
}

/// The full-screen weapon MFD (key Z, docs/mfd.md §3) opens and stays open while an EO mode is on with a picture: the
/// TV with a status (RDY / TRA / TER, `FUN_00460940`), the FLIR always (`FUN_0044a240` case 0x1f, `FUN_00448b20`).
pub fn full_screen_ok(mode: Mode, tv_status: i64) -> bool {
    match mode {
        Mode::None => false,
        Mode::Tv => tv_status != 0,
        Mode::Flir => true,
    }
}

/// The units / buildings part of the EO centre point (ours for the centre-pixel depth pick, `FUN_00401fc0` in
/// `FUN_004d9080`): the distance along the ray (`dir` a unit vector) at which it first enters a unit's box (centre,
/// half extents: the drawn model's bounds), within `max`; None when it hits none. The caller takes it when it is
/// nearer than the terrain point.
pub fn unit_pick(from: Vec3, dir: Vec3, boxes: &[(Vec3, Vec3)], max: f64) -> Option<f64> {
    boxes
        .iter()
        .filter_map(|&(c, h)| {
            let (mut near, mut far) = (0.0_f64, max);
            for i in 0..3 {
                if dir[i].abs() < 1e-12 {
                    if (from[i] - c[i]).abs() > h[i] {
                        return None;
                    }
                    continue;
                }
                let (a, b) = ((c[i] - h[i] - from[i]) / dir[i], (c[i] + h[i] - from[i]) / dir[i]);
                near = near.max(a.min(b));
                far = far.min(a.max(b));
                if near > far {
                    return None;
                }
            }
            Some(near)
        })
        .min_by(f64::total_cmp)
}

// --- Ours, Modern IAF: the targeting pod's cockpit procedure (modern-iaf/docs/weapons.md §7.2) ---------------------

/// The pod's cool-down after power-up, the TGP page's NOT TIMED OUT (inferred: the public sources say only that the
/// page shows it while the detector cools, research/pods.md §3.1).
pub const POD_COOL_S: f64 = 180.0;
/// The DED's LASER ST TIME (its 16 s, ufc.rs): the automatic laser fires this long before the bomb's impact.
pub const LASER_START_S: f64 = 16.0;
/// The laser bombs' code, set on the ground (inferred: the DED's default TGP code, ufc.rs).
pub const BOMB_CODE: u16 = 1688;
/// The masking line: a line of sight more than 2° above the belly's plane passes through the jet (inferred: the pod
/// under the intake sees the lower half of the sky; the fuselage hides the upper).
const MASK_Z: f64 = 0.0348995;

/// The targeting pod's state.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pod {
    /// No power.
    Off,
    /// Powered less than POD_COOL_S: NOT TIMED OUT.
    Cooling,
    /// STBY: the picture, no tracking, no laser.
    Standby,
    /// A-G: the pod works.
    Operate,
}

/// The pod's state from how long it has had power (None: none) and the TGP page's STBY.
pub fn pod_state(powered_s: Option<f64>, standby: bool) -> Pod {
    pod_state_after(powered_s, standby, POD_COOL_S)
}

/// `pod_state` for a pod that needs `cool_s` with power before it works (the navigation pod's FLIR, `nav_pod`).
pub fn pod_state_after(powered_s: Option<f64>, standby: bool, cool_s: f64) -> Pod {
    match powered_s {
        None => Pod::Off,
        Some(t) if t < cool_s => Pod::Cooling,
        _ if standby => Pod::Standby,
        _ => Pod::Operate,
    }
}

/// The line of sight `los_body` (a unit vector in the jet's body frame: x right, y forward, z up) passes through the
/// jet: the masking cue, no laser.
pub fn masked(los_body: Vec3) -> bool {
    los_body.z > MASK_Z
}

/// The laser fires: the pod working, LASER ARM on, the line of sight clear, and the player's laser key on (`fire`) or
/// the automatic laser's time (`auto`).
pub fn lasing(pod: Pod, armed: bool, masked: bool, fire: bool, auto: bool) -> bool {
    pod == Pod::Operate && armed && !masked && (fire || auto)
}

/// The automatic laser's time: a released laser bomb's time to impact `ttg` (s) within LASER_START_S.
pub fn auto_laser(ttg: Option<f64>) -> bool {
    ttg.is_some_and(|t| t > 0.0 && t <= LASER_START_S)
}

/// A laser bomb takes the pod's spot at its release when the laser fires now or will by itself before the impact
/// (`set`: LASER ARM with the pod working and the line of sight clear), and the pod's code (the DED's TGP CODE) is
/// the bomb's.
pub fn bomb_sees_spot(lasing: bool, set: bool, pod_code: u16) -> bool {
    (lasing || set) && pod_code == BOMB_CODE
}

/// A falling bomb's time to impact (s): its distance to its aim over its speed (inferred: the TGP page's countdown).
pub fn time_to_impact(pos: Vec3, vel: Vec3, aim: Vec3) -> f64 {
    (aim - pos).length() / vel.length().max(1.0)
}

/// The Litening's picture modes on the TGP format's OSB 6 (modern-iaf/docs/research/pods.md §3.1): 0 the FLIR
/// white-hot, 1 the FLIR black-hot, 2 the CCD television; all three monochrome.
pub const VIDEO: [&str; 3] = ["WHOT", "BHOT", "TV"];

/// The next picture mode after `cur`: OSB 6 (`polarity_only` false) steps WHOT, BHOT, TV; TMS left with the TGP the
/// SOI (`polarity_only`) flips the FLIR's polarity, from TV back to WHOT (secondary: simulator manuals, §3.1).
pub fn video_next(cur: i64, polarity_only: bool) -> i64 {
    match (cur, polarity_only) {
        (0, _) => 1,
        (1, false) => 2,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const NONE: &dyn Fn(&str) -> Option<Vec3> = &|_| None;

    #[test]
    fn video_modes() {
        let osb: Vec<_> = (0..3).map(|v| VIDEO[video_next(v, false) as usize]).collect();
        assert_eq!(osb, ["BHOT", "TV", "WHOT"]);
        let tms: Vec<_> = (0..3).map(|v| VIDEO[video_next(v, true) as usize]).collect();
        assert_eq!(tms, ["BHOT", "WHOT", "WHOT"]);
    }

    #[test]
    fn pod_procedure() {
        assert_eq!(pod_state(None, false), Pod::Off);
        assert_eq!(pod_state(Some(10.0), false), Pod::Cooling);
        assert_eq!(pod_state(Some(POD_COOL_S), true), Pod::Standby);
        assert_eq!(pod_state(Some(POD_COOL_S), false), Pod::Operate);
        assert!(masked(Vec3::new(0.0, 0.7, 0.7)) && !masked(Vec3::new(0.0, 0.7, -0.7)));
        assert!(lasing(Pod::Operate, true, false, true, false));
        assert!(lasing(Pod::Operate, true, false, false, true), "the automatic laser");
        assert!(!lasing(Pod::Operate, false, false, true, false), "no LASER ARM");
        assert!(!lasing(Pod::Operate, true, true, true, false), "masked");
        assert!(!lasing(Pod::Standby, true, false, true, false) && !lasing(Pod::Cooling, true, false, true, false));
        assert!(auto_laser(Some(16.0)) && !auto_laser(Some(16.5)) && !auto_laser(Some(0.0)) && !auto_laser(None));
        assert!(bomb_sees_spot(false, true, BOMB_CODE) && bomb_sees_spot(true, false, BOMB_CODE));
        assert!(!bomb_sees_spot(true, true, 1511), "another code");
        assert!(!bomb_sees_spot(false, false, BOMB_CODE));
        let t = time_to_impact(Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 0.0, -100.0), Vec3::ZERO);
        assert!((t - 10.0).abs() < 1e-9);
    }

    #[test]
    fn unit_pick_takes_the_nearest_box_on_the_ray() {
        let (eye, down_north) = (Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 1.0, -1.0) * (0.5f64.sqrt()));
        let cube = Vec3::new(3.0, 3.0, 3.0);
        let tank = (Vec3::new(0.0, 1000.0, 2.0), cube);
        let behind = (Vec3::new(0.0, 990.0, 12.0), cube);
        let beside = (Vec3::new(50.0, 990.0, 12.0), cube);
        let d = unit_pick(eye, down_north, &[tank, beside], 1e5).unwrap();
        assert!((d - 997.0 * 2f64.sqrt()).abs() < 1e-6, "enters the tank's near face: {d}");
        let d2 = unit_pick(eye, down_north, &[tank, behind, beside], 1e5).unwrap();
        assert!(d2 < d, "the nearer box wins");
        assert_eq!(unit_pick(eye, down_north, &[beside], 1e5), None);
        assert_eq!(unit_pick(eye, down_north, &[tank], 100.0), None, "beyond max");
        // A flat runway 3 km long under the jet: the ray meets it at the ground, not 1.5 km up as a cube would.
        let runway = (Vec3::new(0.0, 1000.0, 0.5), Vec3::new(30.0, 1500.0, 0.5));
        let d3 = unit_pick(eye, down_north, &[runway], 1e5).unwrap();
        assert!((d3 - 999.0 * 2f64.sqrt()).abs() < 1e-6, "the runway's top face: {d3}");
    }

    #[test]
    fn full_screen() {
        assert!(!full_screen_ok(Mode::None, 1) && !full_screen_ok(Mode::Tv, 0));
        assert!(full_screen_ok(Mode::Tv, 3) && full_screen_ok(Mode::Flir, 0));
    }

    #[test]
    fn tracks_a_point_within_the_limits() {
        let mut eo = Eo::default();
        eo.start(Mode::Flir, true, Aim::Point(Vec3::new(1000.0, 1000.0, 0.0)), 0.0);
        let (a, e) = eo.angles(0.0, (0.0, 0.0), Vec3::new(0.0, 0.0, 1000.0), NONE);
        assert!((a - PI / 4.0).abs() < 1e-9 && (e + (1000.0 / 2f64.sqrt() / 1000.0).atan()).abs() < 1e-9);
        let far_right = Aim::Point(Vec3::new(1000.0, 0.0, 1000.0));
        eo.start(Mode::Tv, false, far_right, 0.0);
        assert_eq!(eo.angles(0.0, (0.0, 0.0), Vec3::new(0.0, 0.0, 1000.0), NONE).0, WEAPON_LIMITS.az);
    }

    #[test]
    fn tracks_the_short_way_on_every_heading() {
        let at = |heading: f64, off: f64, short_way: bool| {
            let mut eo = Eo { short_way, ..Default::default() };
            let b = (heading + off).to_radians();
            eo.start(Mode::Flir, true, Aim::Point(Vec3::new(b.sin() * 1e4, b.cos() * 1e4, 0.0)), 0.0);
            eo.angles(0.0, (heading.to_radians(), 0.0), Vec3::ZERO, NONE).0.to_degrees()
        };
        for heading in [0.0, 90.0, 176.0, 179.0, -179.0, -176.0, -90.0] {
            for off in [-5.0, 5.0] {
                assert!((at(heading, off, true) - off).abs() < 1e-6, "{heading} {off}: {}", at(heading, off, true));
            }
        }
        assert!((at(179.0, 5.0, false) + 45.0).abs() < 1e-6, "the original's jump to the limit");
    }

    #[test]
    fn slew_freezes_the_base_and_zoom_halves_the_rate() {
        let mut eo = Eo::default();
        eo.start(Mode::Tv, false, Aim::Point(Vec3::new(0.0, 1000.0, 0.0)), 0.0);
        eo.pan((100, 0), 1.0, (0.0, 0.0), Vec3::ZERO, (Aim::Free, false), NONE);
        assert_eq!(*eo.aim(), Aim::Free);
        let (a, _) = eo.angles(2.0, (1.0, 0.0), Vec3::ZERO, NONE);
        assert!((a - 9f64.to_radians()).abs() < 1e-9, "1 s at 9°/s, base frozen: {a}");
        eo.zoom_step(true);
        assert_eq!(eo.zoom(), 2.0);
        assert_eq!(eo.flir_page((0.0, EL0), 40000.0).3, "XXX.X");
        assert_eq!(eo.flir_page((0.0, EL0), 18530.0).3, "10.0");
    }
}
