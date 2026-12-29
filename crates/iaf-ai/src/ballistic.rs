//! Modern IAF's ballistic missiles (docs/ai.md §27; modern-iaf/docs/campaign-plan.md §16.4): a body under gravity and
//! drag only, placed on its descending arc toward its aim point. The boost and the arc from Iran are worked out, not
//! flown: [`Body::aimed`] integrates the arc backward from the impact the type arrives with to the top of the arc, so
//! the body enters the world there (some 200 km up and 300 km east of its aim) and the batteries' radars track it from
//! there (the Arrow's radar sees it hundreds of km out; §15.1). The world is flat (campaign-plan.md §10.1).
//! The caller (`shared/ai/ballistic.gd`) makes each a mission entity the batteries take as a target.

use iaf_avionics::missile::Physics;
use iaf_flight::Vec3;
use iaf_flight::airframe::Rcs;

const G: f64 = 9.81;
/// The integration step (s): at 3 km/s a step is 150 m, the drag's change over it small (inferred).
const STEP: f64 = 0.05;

/// A ballistic missile type's figures: the body that re-enters, how it arrives, its cross-section.
#[derive(Clone, Copy, Debug)]
pub struct Spec {
    /// The re-entering body's mass (kg) and diameter (m) and its drag (`missile::Physics`'s, no motor).
    pub mass: f64,
    pub diameter: f64,
    pub drag_scale: f64,
    /// The speed (m/s) and the angle below the horizon (degrees) of its arc where it would meet the ground with no
    /// air: the arc it comes down on; the air then slows it in its last tens of km.
    pub entry_speed: f64,
    pub entry_deg: f64,
    pub rcs: Rcs,
}

impl Spec {
    /// The body as the missile model's drag reads it: no motor.
    fn body(&self) -> Physics {
        Physics {
            mass: self.mass,
            propellant: 0.0,
            burn: 0.0,
            thrust: 0.0,
            diameter: self.diameter,
            drag_scale: self.drag_scale,
            max_time: f64::INFINITY,
            max_g: 0.0,
            nav: 0.0,
            tvc: false,
            loft: false,
            divert: 0.0,
            thin_air: true,
        }
    }

    /// A type of [`TYPES`] by its name; None for an unknown one.
    pub fn named(name: &str) -> Option<&'static Spec> {
        TYPES.iter().find(|t| t.0 == name).map(|t| t.1)
    }
}

/// The types by their placed names (the model table's, `shared/util/gltf.gd` UNITS).
pub const TYPES: [(&str, &Spec); 3] = [("EMAD", &EMAD), ("GHADR-1", &GHADR), ("KHEIBAR SHEKAN", &KHEIBAR_SHEKAN)];

/// The re-entering missile's cross-section: open; a slim cone seen nose-on, a long body side-on (inferred).
const RV_RCS: Rcs = Rcs { front_m2: 0.1, side_m2: 2.0, rear_m2: 0.3, bays_open_m2: 0.0, store_m2: 0.0 };

/// The Emad (campaign-plan.md §13.1): the whole missile taken as the body (the re-entry vehicle's separation is not
/// modelled), its diameter 1.25 m as the Shahab-3 family's; its re-entry mass, landing speed and angle are open
/// (inferred: 2,000 kg; an arc of 2.8 km/s at 50°, which tops out about 200 km up, as a missile of about 1,200 km
/// range).
pub const EMAD: Spec =
    Spec { mass: 2000.0, diameter: 1.25, drag_scale: 1.0, entry_speed: 2800.0, entry_deg: 50.0, rcs: RV_RCS };
/// The Ghadr (§13.1): as the Emad (inferred).
pub const GHADR: Spec = EMAD;
/// The Kheibar Shekan (§13.1): a smaller body (inferred: 1,200 kg, 0.8 m, an arc of 2.6 km/s at 50°).
pub const KHEIBAR_SHEKAN: Spec =
    Spec { mass: 1200.0, diameter: 0.8, drag_scale: 1.0, entry_speed: 2600.0, entry_deg: 50.0, rcs: RV_RCS };

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Flight,
    /// On the ground: the caller shows the impact and removes it.
    Impact,
    /// Destroyed by the game: it flies no more.
    Down,
}

impl Phase {
    pub fn name(self) -> &'static str {
        match self {
            Phase::Flight => "flight",
            Phase::Impact => "impact",
            Phase::Down => "down",
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Body {
    pub spec: &'static Spec,
    pub pos: Vec3,
    pub vel: Vec3,
    /// Where it lands (world, on the ground): the batteries' defended areas read it (`site::Target::aim`).
    pub aim: Vec3,
    pub phase: Phase,
    /// From its placing to its landing (s).
    pub flight: f64,
    /// The step not yet flown (s): `step` flies whole steps.
    left: f64,
}

impl Body {
    /// The acceleration at `p` moving at `v`: gravity and the body's drag.
    fn accel(spec: &Spec, p: Vec3, v: Vec3) -> Vec3 {
        let sp = v.length();
        let drag = spec.body().drag(sp, p.z, spec.mass, 0.0);
        let d = if sp > 0.0 { v * (-drag / spec.mass / sp) } else { Vec3::ZERO };
        d - Vec3::UP * G
    }

    /// A body of `spec` that lands on `aim` (world, on the ground) coming from `from_deg` (degrees clockwise from
    /// north: the direction it comes from), placed at the top of its arc: the type's arc without air traced back to
    /// its top, then moved until the flight through the air lands on `aim` (a few trial flights). `flight` is then the
    /// time to its landing.
    pub fn aimed(spec: &'static Spec, aim: Vec3, from_deg: f64) -> Body {
        let b = from_deg.to_radians();
        let back = Vec3::new(b.sin(), b.cos(), 0.0);
        let g = spec.entry_deg.to_radians();
        let mut v = -(Vec3::UP * g.sin() + back * g.cos()) * spec.entry_speed;
        let mut p = aim;
        // Back to the top of the arc (a guard of 10 minutes: every arc tops out long before).
        let mut t = 0.0;
        while v.z < 0.0 && t < 600.0 {
            p = p - v * STEP;
            v += Vec3::UP * (G * STEP);
            t += STEP;
        }
        let mut body = Body { spec, pos: p, vel: v, aim, phase: Phase::Flight, flight: 0.0, left: 0.0 };
        for _ in 0..4 {
            let mut trial = body;
            let mut t = 0.0;
            while trial.phase == Phase::Flight && t < 900.0 {
                trial.step(STEP, &|_| None);
                t += STEP;
            }
            body.flight = t;
            let miss = trial.pos - aim;
            body.pos = body.pos - Vec3::new(miss.x, miss.y, 0.0);
        }
        body
    }

    /// Advances `dt` s; it lands where it meets the ground (`terrain`, else the aim point's height).
    pub fn step(&mut self, dt: f64, terrain: &dyn Fn(Vec3) -> Option<f64>) {
        if self.phase != Phase::Flight {
            return;
        }
        self.left += dt.max(0.0);
        while self.left >= STEP {
            self.left -= STEP;
            self.vel += Self::accel(self.spec, self.pos, self.vel) * STEP;
            self.pos += self.vel * STEP;
            let ground = terrain(self.pos).unwrap_or(self.aim.z);
            if self.pos.z <= ground {
                self.pos.z = ground;
                self.phase = Phase::Impact;
                return;
            }
        }
    }

    /// The game destroyed it.
    pub fn down(&mut self) {
        self.phase = Phase::Down;
    }

    /// Seconds to its landing at its speed straight on (an estimate for the debrief and the calls).
    pub fn to_impact(&self) -> f64 {
        self.pos.distance(self.aim) / self.vel.length().max(1.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_aimed_body_lands_on_its_aim_point() {
        for spec in [&EMAD, &KHEIBAR_SHEKAN] {
            let aim = Vec3::new(10_000.0, -5_000.0, 400.0);
            let mut b = Body::aimed(spec, aim, 80.0);
            // It starts at the top of its arc, high and far east.
            assert!(b.vel.z.abs() < 1.0 && b.pos.z > 150_000.0 && b.pos.x - aim.x > 200_000.0, "{:?}", b.pos);
            println!(
                "top {:.0} km, {:.0} km out, {:.0} s, {:.0} m/s",
                b.pos.z / 1e3,
                (b.pos - aim).length() / 1e3,
                b.flight,
                b.vel.length()
            );
            let mut t = 0.0;
            while b.phase == Phase::Flight && t < 400.0 {
                b.step(0.1, &|_| None);
                t += 0.1;
            }
            assert_eq!(b.phase, Phase::Impact);
            assert!((t - b.flight).abs() < 1.0, "{t}");
            assert!(b.pos.distance(aim) < 100.0, "{:?}", b.pos);
            assert!(b.vel.length() < spec.entry_speed, "the air slows it: {}", b.vel.length());
        }
    }
}
