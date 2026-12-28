//! Bombs (docs/weapons.md §9): the HUD impact prediction (`FUN_0045e7f0`), the ripple line (`FUN_00457c20`) and the
//! falling store, the original's ballistic class 0x16 (solver `FUN_005611b0`, motion `FUN_00468470`, impact check
//! `FUN_00561750`). World frame X east, Y north, Z up, metres, sim seconds.

use crate::vec3::Vec3;

/// ½g and g of the impact solvers (0x601414 4.903, 0x60cde0 −19.612, 0x60cdf0 1/9.806).
const HALF_G: f64 = 4.903;
const G: f64 = 9.806;
/// The motion's vertical acceleration (0xc11ce560 = −9.806).
const ACC_Z: f64 = -9.806;
/// Impact check period (0x60ce20 −0.5), "at the aim" distance (0x60cddc 2.0) and the ground band (0x60ce18 −1.0: at
/// or below terrain + 1).
const CHECK_PERIOD: f64 = 0.5;
const HIT_AIM: f64 = 2.0;
const GROUND_BAND: f64 = 1.0;
/// The terrain height where none is loaded (0x60ce14).
const NO_GROUND: f64 = 0.1;
/// The TgenAPI terrain unit, horizontal and height (PlaneScalePR, docs/formats/ptt.md), metres.
const UNIT: f64 = 1.2411389;
/// `FUN_0045ed40` lifts both ends of the ray (0x601420 −1.5, subtracted from z).
const RAY_LIFT: f64 = 1.5;
/// The ray's ceiling (0x5fda90 4500 m): above it no terrain can be hit.
const RAY_CEILING: f64 = 4500.0;

fn height(terrain: &dyn Fn(Vec3) -> Option<f64>, p: Vec3) -> f64 {
    terrain(p).unwrap_or(NO_GROUND)
}

/// Weapon data Real: the Mk 80 series' drag coefficient on the body's frontal area, 0.45: the MK-82 Snakeye's
/// low-drag mode (US patent 4,112,843, its ballistic coefficient C_D·A/W 0.0005 ft²/lb on the 10.75 in body gives
/// 0.42). The MK-83, MK-84 and M117 fly the same coefficient (inferred: the same low-drag shape family).
pub const REAL_CD: f64 = 0.45;
/// Weapon data Real: the integration step of the falling store (s; ours).
const REAL_DT: f64 = 0.02;
/// Weapon data Real: the longest fall integrated (s; ours: a store released at 15 km falls in about 60 s).
const REAL_MAX_T: f64 = 180.0;

/// Weapon data Real: a store's β = C_D·A / (2·m) (m²/kg; the drag deceleration is β·ρ·|v|·v) from its name and mass:
/// the body's diameter by name (MK-82 0.273 m, MK-83 0.357 m, MK-84 0.458 m, M117 0.408 m; sources in
/// docs/real-weapons.md §1.10), else the MK-84's scaled by the cube root of the mass (inferred).
pub fn real_beta(name: &str, kg: f64) -> f64 {
    let kg = kg.max(1.0);
    let n = name.to_ascii_uppercase().replace([' ', '-'], "");
    let d = match n.as_str() {
        "MK82" => 0.273,
        "MK83" => 0.357,
        "MK84" => 0.458,
        "M117" => 0.408,
        _ => 0.458 * (kg / 925.0).cbrt(),
    };
    REAL_CD * std::f64::consts::PI * d * d / 4.0 / (2.0 * kg)
}

/// Weapon data Real: the store's position and velocity `t` s after leaving `p` at `v`: gravity and its drag β·ρ·|v−w|·
/// (v−w) against the air (`wind`, ISA density by height), midpoint steps of `REAL_DT`.
pub fn real_fall(p: Vec3, v: Vec3, beta: f64, wind: Vec3, t: f64) -> (Vec3, Vec3) {
    let acc = |p: Vec3, v: Vec3| {
        let rel = v - wind;
        let rho = f64::from(iaf_flight::atmosphere::air(p.z as f32).rho);
        rel * (-beta * rho * rel.length()) - Vec3::UP * iaf_flight::units::G
    };
    let (mut p, mut v, mut left) = (p, v, t.max(0.0));
    while left > 0.0 {
        let dt = left.min(REAL_DT);
        let (pm, vm) = (p + v * (0.5 * dt), v + acc(p, v) * (0.5 * dt));
        p += vm * dt;
        v += acc(pm, vm) * dt;
        left -= dt;
    }
    (p, v)
}

/// Weapon data Real: CCIP from the same fall as the store (`real_fall`): the first point at or below the terrain
/// (bisected inside the step) and its time.
pub fn real_impact(p: Vec3, v: Vec3, beta: f64, wind: Vec3, terrain: &dyn Fn(Vec3) -> Option<f64>) -> (Vec3, f64) {
    let (mut q, mut u, mut t) = (p, v, 0.0);
    while t < REAL_MAX_T {
        let (q1, u1) = real_fall(q, u, beta, wind, REAL_DT);
        if q1.z <= height(terrain, q1) {
            let (mut lo, mut hi) = (0.0, REAL_DT);
            for _ in 0..20 {
                let m = 0.5 * (lo + hi);
                let r = real_fall(q, u, beta, wind, m).0;
                if r.z <= height(terrain, r) {
                    hi = m;
                } else {
                    lo = m;
                }
            }
            let r = real_fall(q, u, beta, wind, hi).0;
            return (Vec3::new(r.x, r.y, height(terrain, r)), t + hi);
        }
        (q, u, t) = (q1, u1, t + REAL_DT);
    }
    (q, t)
}

/// `FUN_0045e330`: the later root of h + vz·t − 4.903·t² = 0 (0 when there is none).
pub fn fall_time(vz: f64, h: f64) -> f64 {
    let d = vz * vz + 4.0 * HALF_G * h;
    if d < 0.0 {
        return 0.0;
    }
    let r = d.sqrt();
    ((vz + r) / (2.0 * HALF_G)).max((vz - r) / (2.0 * HALF_G))
}

/// TgenAPI slot 0x28 (`0x404ae0`): the terrain between two points, marched from the lower end toward the higher
/// one in steps of clearance / 8 + clamp(length / 300, 80, 300) terrain units; the hit is the first sample more
/// than 5 height units under the terrain (the sample itself, not the crossing). None once the ray is above 4500 m,
/// at the end, or without terrain.
pub fn terrain_ray(a: Vec3, b: Vec3, terrain: &dyn Fn(Vec3) -> Option<f64>) -> Option<Vec3> {
    let (s, e) = if a.z > b.z { (b, a) } else { (a, b) };
    let n = s.distance(e) / UNIT;
    if n < 1.0 {
        return None;
    }
    let min_step = (n / 300.0).trunc().clamp(80.0, 300.0);
    let mut k = 0.0;
    while k < n {
        let p = s + (e - s) * (k / n);
        if p.z >= RAY_CEILING {
            return None;
        }
        let clear = (p.z / UNIT).floor() - (terrain(p)? / UNIT).floor();
        if clear < -5.0 {
            return Some(p);
        }
        k += (clear / 8.0).floor() + min_step;
    }
    None
}

/// TgenAPI slot 0x2c (`0x404e90`): the cockpit views' pick of the picture at a point's screen position, i.e. the
/// first terrain along the line of sight from `eye` toward `p`, or None (ours: marched in 1 % steps of the distance,
/// then bisected; the original reads the rendered picture, and a point off the screen finds nothing: UNCERTAIN, not
/// modelled).
pub fn sight_ray(eye: Vec3, p: Vec3, terrain: &dyn Fn(Vec3) -> Option<f64>) -> Option<Vec3> {
    let under = |q: Vec3| terrain(q).is_some_and(|g| q.z <= g);
    let at = |f: f64| eye + (p - eye) * f;
    let mut a = 0.0;
    for k in 1..=101 {
        let b = k as f64 * 0.01;
        if under(at(b)) {
            let mut b = b;
            for _ in 0..20 {
                let m = 0.5 * (a + b);
                if under(at(m)) {
                    b = m;
                } else {
                    a = m;
                }
            }
            return Some(at(b));
        }
        a = b;
    }
    None
}

/// Didion's wind drift: a store launched at speed `s0` that has covered `x` along its path by `t` lags `t − x / s0`
/// behind its drag-free self, and the wind `w` times that lag is how far the air mass has pushed it (exact for any
/// drag law, Didion 1859[^didion]). Never upwind: an accelerating motor (x > s0·t) drifts 0 (a real rocket
/// weathercocks into the wind: not modelled). `s0` 0: a store at rest in the air moves with it.
///
/// [^didion]: the "lag rule" of crosswind deflection (I. Didion, 1859), as given in R. L. McCoy, *Modern Exterior
/// Ballistics* (Schiffer, 1999).
fn drift(w: Vec3, t: f64, x: f64, s0: f64) -> Vec3 {
    if s0 <= 0.0 { w * t } else { w * (t - x / s0).max(0.0) }
}

/// `FUN_0045e7f0` (the HUD's predicted impact) and its fall time: V = the jet's velocity, minus the store's bdb `drag`
/// (0x73a) as m/s along the nose, plus `extra` m/s along the nose (rockets: _limitVel); t to the terrain under the
/// jet, I = P + V·t − (0, 0, 4.903·t²); then once more for the terrain under I, whose height I takes. Then the
/// terrain ray P → I (`FUN_0045ed40`: in the cockpit views 1 / 5 / 0x12 / 0x16 `sight_ray`, else `terrain_ray`
/// with both ends 1.5 m up): a hit H is the impact (fall time to the terrain under H); a second ray P → the impact
/// solved for that height, if it hits too, moves it to that hit, on the terrain. A hill in front of the impact
/// takes the pipper. `wind` (Better physics `wind`, ours; zero: the original): the bombing computer knows the wind,
/// and the impact moves downwind by the drag's Didion drift (`drift`): the store covers |V_h|·t of the
/// jet's |vel_h|·t, a lag growing linearly with t, so the drift is a velocity added to V.
pub fn predict_impact(
    p: Vec3,
    vel: Vec3,
    nose: Vec3,
    (drag, extra): (f64, f64),
    cockpit: bool,
    wind: Vec3,
    terrain: &dyn Fn(Vec3) -> Option<f64>,
) -> (Vec3, f64) {
    let mut v = vel;
    if extra.abs() > 0.0 {
        v += nose * extra;
    }
    if drag > 0.0 {
        v = v - nose * drag;
    }
    v += drift(wind, 1.0, v.x.hypot(v.y), vel.x.hypot(vel.y));
    let at = |t: f64| p + v * t - Vec3::UP * (HALF_G * t * t);
    let mut t = fall_time(v.z, p.z - height(terrain, p));
    let mut i = at(t);
    let gi = height(terrain, i);
    if gi < i.z {
        t = fall_time(v.z, p.z - gi);
        i = at(t);
        i.z = i.z.min(height(terrain, i));
    }
    let lift = Vec3::UP * RAY_LIFT;
    let ray = |q: Vec3| if cockpit { sight_ray(p, q, terrain) } else { terrain_ray(p + lift, q + lift, terrain) };
    if let Some(h) = ray(i) {
        t = fall_time(v.z, p.z - height(terrain, h));
        if let Some(h2) = ray(at(t)) {
            return (Vec3::new(h2.x, h2.y, height(terrain, h2)), t);
        }
        return (h, t);
    }
    (i, t)
}

/// `FUN_00457c20`: the ripple line, frozen at the first release: `qty` points `spacing` m apart along the heading,
/// centred (index qty/2) on P, each on the terrain.
pub fn ripple_line(
    p: Vec3,
    qty: usize,
    spacing: f64,
    heading: f64,
    terrain: &dyn Fn(Vec3) -> Option<f64>,
) -> Vec<Vec3> {
    let d = Vec3::new(heading.sin(), heading.cos(), 0.0);
    let start = p - d * ((qty / 2) as f64 * spacing);
    (0..qty)
        .map(|k| {
            let a = start + d * (k as f64 * spacing);
            Vec3::new(a.x, a.y, height(terrain, a))
        })
        .collect()
}

/// A falling store.
#[derive(Clone, Debug, PartialEq)]
pub struct Bomb {
    pub t0: f64,
    pub p0: Vec3,
    pub v0: Vec3,
    pub aim: Vec3,
    pub acc: Vec3,
    /// The solver's impact time.
    pub end: f64,
    /// The next impact check.
    pub next_check: f64,
    /// 510: the cluster has opened (visual).
    pub opened: bool,
    pub done: bool,
    /// Weapon data Real: β (`real_beta`) of a store that falls by its drag, nothing steering it (0: the original's
    /// steered fall).
    pub beta: f64,
    /// Weapon data Real: the air mass the store falls through (Better physics `wind`).
    pub wind: Vec3,
}

impl Bomb {
    /// The ballistic motion (the solver `FUN_005611b0` at launch): the horizontal velocity is turned toward the aim
    /// (speed kept), the fall time to the aim's height fixes the along-track acceleration that lands it on the aim,
    /// clamped to ±`clamp_acc` (the player's bombs in single player: _debugParam016 15 m/s²; 0 = none).
    ///
    /// `wind` (Better physics `wind`, ours; zero: the original): the store's along-track deceleration a makes it lag
    /// −½·a·t² / |v_h| (Didion, `drift`), so the wind adds the constant acceleration −a / |v_h| · wind. The
    /// release computer knows the wind: the still-air solution aims that drift upwind of the aim, which the store
    /// still meets.
    pub fn launch(now: f64, p: Vec3, v: Vec3, aim: Vec3, clamp_acc: f64, wind: Vec3) -> Self {
        let b = Self::solve(now, p, v, aim, clamp_acc);
        let vh = v.x.hypot(v.y);
        if wind == Vec3::ZERO || vh <= 0.0 {
            return b;
        }
        let along = (b.acc.x * b.v0.x + b.acc.y * b.v0.y) / vh;
        let acc_w = wind * ((-along).max(0.0) / vh);
        let t = b.end - now;
        let mut b = Self::solve(now, p, v, aim - acc_w * (0.5 * t * t), clamp_acc);
        b.aim = aim;
        b.acc += acc_w;
        b
    }

    /// Weapon data Real: the store leaves with the jet's velocity `v` and falls by gravity and its drag `beta` through
    /// `wind`; nothing steers it. `aim` (the CCIP point) only ends it within 2 m, as the original's; `end` = the
    /// time it reaches the aim's height.
    pub fn launch_real(now: f64, p: Vec3, v: Vec3, aim: Vec3, beta: f64, wind: Vec3) -> Self {
        let (_, t) = real_impact(p, v, beta, wind, &|_| Some(aim.z));
        Bomb {
            t0: now,
            p0: p,
            v0: v,
            aim,
            acc: Vec3::ZERO,
            end: now + t,
            next_check: now,
            opened: false,
            done: false,
            beta,
            wind,
        }
    }

    fn solve(now: f64, p: Vec3, v: Vec3, aim: Vec3, clamp_acc: f64) -> Self {
        let flat = Vec3::new(aim.x - p.x, aim.y - p.y, 0.0);
        let dist = flat.length();
        let vh = v.x.hypot(v.y);
        let u = flat.try_normalize().unwrap_or(Vec3::ZERO);
        let mut end = now;
        let mut a = 0.0;
        let d = v.z * v.z + 4.0 * HALF_G * (p.z - aim.z);
        if d >= 0.0 {
            let t = (d.sqrt() + v.z) / G;
            end = now + t;
            if t > 0.0 {
                a = 2.0 * (dist - vh * t) / (t * t);
            }
        }
        if clamp_acc > 0.0 {
            a = a.clamp(-clamp_acc, clamp_acc);
        }
        Bomb {
            t0: now,
            p0: p,
            v0: Vec3::new(u.x * vh, u.y * vh, v.z),
            aim,
            acc: Vec3::new(u.x * a, u.y * a, ACC_Z),
            end,
            next_check: now,
            opened: false,
            done: false,
            beta: 0.0,
            wind: Vec3::ZERO,
        }
    }

    /// `FUN_00468470` / `FUN_004684d0`: p0 + v0·dt + ½·acc·dt² (v1.1: no cap at the impact time).
    pub fn position(&self, now: f64) -> Vec3 {
        let dt = (now - self.t0).max(0.0);
        if self.beta > 0.0 {
            return real_fall(self.p0, self.v0, self.beta, self.wind, dt).0;
        }
        self.p0 + self.v0 * dt + self.acc * (0.5 * dt * dt)
    }

    /// Position and velocity at `now` (one integration for Weapon data Real's fall).
    pub fn state(&self, now: f64) -> (Vec3, Vec3) {
        if self.beta > 0.0 {
            return real_fall(self.p0, self.v0, self.beta, self.wind, now - self.t0);
        }
        (self.position(now), self.velocity(now))
    }

    pub fn velocity(&self, now: f64) -> Vec3 {
        if self.beta > 0.0 {
            return real_fall(self.p0, self.v0, self.beta, self.wind, now - self.t0).1;
        }
        self.v0 + self.acc * (now - self.t0).max(0.0)
    }

    /// The impact checks of `FUN_00561750` up to `now` (the first at launch, then every 0.5 s): the bomb ends within
    /// 2 m of its aim or at / below terrain + 1, bursting at the check point (quirk: up to ~0.5·|vz| under the
    /// ground). `fix_burst` (Physics "Bombs burst at the ground", ours): the burst moves up to where the last step
    /// crossed the terrain. `open_h` > 0 (510): the cluster opens that high above the terrain. The burst point and
    /// time.
    pub fn check(
        &mut self,
        now: f64,
        terrain: &dyn Fn(Vec3) -> Option<f64>,
        fix_burst: bool,
        open_h: f64,
    ) -> Option<(Vec3, f64)> {
        while !self.done && self.next_check <= now {
            let t = self.next_check;
            self.next_check = t + CHECK_PERIOD;
            let mut p = self.position(t);
            let g = height(terrain, p);
            if open_h > 0.0 && p.z <= g + open_h {
                self.opened = true;
            }
            if p.distance(self.aim) < HIT_AIM || p.z <= g + GROUND_BAND {
                self.done = true;
                if fix_burst && p.z < g {
                    p = ground_crossing(&|t| self.position(t), (t - CHECK_PERIOD).max(self.t0), t, terrain);
                }
                return Some((p, t));
            }
        }
        None
    }
}

/// The first building or tree between two points (ours: scenery.rs `ray`).
pub type Solid<'a> = &'a dyn Fn(Vec3, Vec3) -> Option<Vec3>;

/// The steps `first_hit` looks along the path in (s; at 350 m/s 17 m: no ridge fits between two).
const HIT_STEP: f64 = 0.05;

/// Where a store on the path `at` first meets the terrain or something `solid` between `t0` and `t1`, and whether it
/// is the latter (ours).
pub(crate) fn first_hit(
    at: &dyn Fn(f64) -> Vec3,
    (t0, t1): (f64, f64),
    terrain: &dyn Fn(Vec3) -> Option<f64>,
    solid: Solid,
) -> Option<(Vec3, bool)> {
    let n = ((t1 - t0) / HIT_STEP).ceil().max(1.0) as i64;
    let time = |k: i64| t0 + (t1 - t0) * k as f64 / n as f64;
    (1..=n).find_map(|k| {
        let (a, mut b) = (at(time(k - 1)), at(time(k)));
        let ground = b.z <= height(terrain, b);
        if ground {
            b = ground_crossing(at, time(k - 1), time(k), terrain);
        }
        solid(a, b).map(|q| (q, true)).or(ground.then_some((b, false)))
    })
}

/// Bisection between `t0` (above the terrain) and `t1` (below it) for the point where a store on the path `at` meets
/// the terrain (ours).
fn ground_crossing(at: &dyn Fn(f64) -> Vec3, t0: f64, t1: f64, terrain: &dyn Fn(Vec3) -> Option<f64>) -> Vec3 {
    let (mut lo, mut hi) = (t0, t1);
    for _ in 0..20 {
        let m = 0.5 * (lo + hi);
        let p = at(m);
        if p.z <= height(terrain, p) {
            hi = m;
        } else {
            lo = m;
        }
    }
    let q = at(hi);
    Vec3::new(q.x, q.y, q.z.max(height(terrain, q)))
}

#[cfg(test)]
mod tests {
    use super::*;

    const FLAT: &dyn Fn(Vec3) -> Option<f64> = &|_| Some(0.0);

    #[test]
    fn level_release_impact() {
        // 1000 m, 200 m/s north: t = √(1000 / 4.903).
        for cockpit in [false, true] {
            let (i, t) = predict_impact(
                Vec3::new(0.0, 0.0, 1000.0),
                Vec3::new(0.0, 200.0, 0.0),
                Vec3::NORTH,
                (0.0, 0.0),
                cockpit,
                Vec3::ZERO,
                FLAT,
            );
            assert!((t - (1000.0f64 / HALF_G).sqrt()).abs() < 1e-9);
            assert!((i.y - 200.0 * t).abs() < 1e-3 && i.z.abs() < 1e-3, "{cockpit} {i:?}");
        }
    }

    #[test]
    fn a_hill_in_front_takes_the_impact() {
        // A 600 m ridge 1500..1700 m north; the drag-free impact from 1000 m at 200 m/s is 2856 m north.
        let hill: &dyn Fn(Vec3) -> Option<f64> = &|q| Some(if (1500.0..1700.0).contains(&q.y) { 600.0 } else { 0.0 });
        for cockpit in [false, true] {
            let (i, _) = predict_impact(
                Vec3::new(0.0, 0.0, 1000.0),
                Vec3::new(0.0, 200.0, 0.0),
                Vec3::NORTH,
                (0.0, 0.0),
                cockpit,
                Vec3::ZERO,
                hill,
            );
            assert!((1500.0..1700.0).contains(&i.y), "{cockpit} {i:?}");
        }
        assert_eq!(terrain_ray(Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 2856.0, 1.5), FLAT), None);
    }

    #[test]
    fn the_bomb_lands_on_its_aim() {
        let aim = Vec3::new(0.0, 3000.0, 0.0);
        let mut b = Bomb::launch(0.0, Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 200.0, 0.0), aim, 0.0, Vec3::ZERO);
        assert!(b.position(b.end).distance(aim) < 1e-6);
        let (p, _) = (0..100).find_map(|k| b.check(k as f64 * 0.5, FLAT, true, 0.0)).unwrap();
        assert!(p.distance(aim) < 60.0, "{p:?}");
    }

    /// Better physics `wind`: a 20 kt wind from the west moves a draggy store's CCIP impact east by the Didion drift,
    /// and the store released at that pipper lands on it, its fall bent downwind.
    #[test]
    fn the_wind_drifts_the_bomb_and_ccip_follows() {
        let (p, vel) = (Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 200.0, 0.0));
        let wind = iaf_flight::aircraft::wind(20.0, 270.0);
        let ccip = |w: Vec3| predict_impact(p, vel, Vec3::NORTH, (30.0, 0.0), false, w, FLAT);
        let ((still, t), (windy, tw)) = (ccip(Vec3::ZERO), ccip(wind));
        // Lag t·(1 − 170 / 200) = 0.15·t.
        let expect = wind.x * 0.15 * t;
        assert!((windy.x - still.x - expect).abs() < 1e-6 && (windy.y - still.y).abs() < 1e-6, "{windy:?} {still:?}");
        assert!(tw == t && expect > 20.0, "fall {t} s, drift {expect} m");
        let mut b = Bomb::launch(0.0, p, vel, windy, 15.0, wind);
        let still_b = Bomb::launch(0.0, p, vel, still, 15.0, Vec3::ZERO);
        assert!(b.position(b.end).distance(windy) < 1e-6, "lands on the pipper");
        let mid = b.position(0.5 * t) - still_b.position(0.5 * t);
        assert!((mid.x - 0.25 * expect).abs() < 0.05 * expect, "the drift grows as t²: {mid:?}");
        let (hit, _) = (0..100).find_map(|k| b.check(k as f64 * 0.5, FLAT, true, 0.0)).unwrap();
        assert!(hit.distance(windy) < 60.0, "{hit:?}");
    }

    /// Weapon data Real: β from the sourced diameters and Cd 0.45 (US patent 4,112,843's MK-82 Snakeye low-drag
    /// ballistic coefficient, 0.0005 ft²/lb, within 10 %), a fall shorter than drag-free, CCIP on the real fall at
    /// three dive angles, and nothing steering the store.
    #[test]
    fn real_bombs_fall_by_their_drag_and_ccip_predicts_it() {
        let b82 = real_beta("MK-82", 241.0);
        let ft2_per_lb = 2.0 * b82 / 0.092903 * 0.453592;
        assert!((ft2_per_lb / 0.0005 - 1.0).abs() < 0.10, "MK-82 C_D·A/W {ft2_per_lb} ft²/lb");
        let b84 = real_beta("MK-84", 925.0);
        assert!(b84 < b82, "the heavier MK-84 slows less");
        // Level at 1,000 m, 250 m/s: the drag-free bomb travels 250·√(1000/4.903) = 3,570 m; the real one less.
        let (p, v) = (Vec3::new(0.0, 0.0, 1000.0), Vec3::new(0.0, 250.0, 0.0));
        let (i, t) = real_impact(p, v, b82, Vec3::ZERO, FLAT);
        assert!(i.y < 3500.0 && i.y > 3000.0 && t > 14.3, "{i:?} {t}");
        let (i84, _) = real_impact(p, v, b84, Vec3::ZERO, FLAT);
        assert!(i84.y > i.y, "the MK-84 travels farther");
        // A release at the pipper lands on it (within the 0.5 s check's reach, bursting at the ground) at 0°, 20°
        // and 45° of dive.
        for dive in [0.0f64, 20.0, 45.0] {
            let d = dive.to_radians();
            let v = Vec3::new(0.0, 250.0 * d.cos(), -250.0 * d.sin());
            let (pip, _) = real_impact(p, v, b84, Vec3::ZERO, FLAT);
            let mut b = Bomb::launch_real(0.0, p, v, pip, b84, Vec3::ZERO);
            let (hit, _) = (0..400).find_map(|k| b.check(f64::from(k) * 0.5, FLAT, true, 0.0)).unwrap();
            assert!(hit.distance(pip) < 1.0, "{dive}°: {hit:?} vs {pip:?}");
        }
        // A wind from the west drifts the real fall east; CCIP knows it.
        let w = iaf_flight::aircraft::wind(20.0, 270.0);
        let (iw, _) = real_impact(p, v, b82, w, FLAT);
        assert!(iw.x > 10.0, "{iw:?}");
        // Nothing steers it: aimed 500 m past its fall, it still lands on its own ballistic point.
        let mut b = Bomb::launch_real(0.0, p, v, i + Vec3::new(0.0, 500.0, 0.0), b82, Vec3::ZERO);
        let (hit, _) = (0..400).find_map(|k| b.check(f64::from(k) * 0.5, FLAT, true, 0.0)).unwrap();
        assert!(hit.distance(i) < 1.0, "{hit:?}");
    }

    #[test]
    fn ripple_centred_on_the_point() {
        let l = ripple_line(Vec3::new(0.0, 1000.0, 50.0), 4, 10.0, 0.0, FLAT);
        assert_eq!(l.len(), 4);
        assert_eq!(l[2], Vec3::new(0.0, 1000.0, 0.0));
        assert_eq!(l[0], Vec3::new(0.0, 980.0, 0.0));
    }
}
