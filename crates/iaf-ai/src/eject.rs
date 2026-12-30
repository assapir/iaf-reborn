//! Modern IAF's ejection (docs/ai.md §30), the player's and the AI jets': who gets out of a lost AI jet, when each seat
//! fires, and the way of what leaves the jet. Everything leaves with the jet's velocity at its own place in the jet
//! (velocity + spin × distance from the centre), its attitude and its spin; then its rocket pushes along its own up
//! axis and the air slows and steadies it. Frame: the scene's axes (X east, Y up, Z south; m, m/s, rad/s); a body's
//! are the drawn model's (X right, Y up, Z back). The numbers' sources are in the doc.

use crate::damage::{Fall, fall_at};
use iaf_flight::{atmosphere::air, vec3::Vec3};

/// The crew pulls this long after the hit (s; inferred).
pub const PULL_S: f64 = 1.0;
/// The parachute is full at least this high above the ground (m; the player's low limit `EJECT_LOW`; inferred).
pub const OPEN_MIN_M: f64 = 50.0;
/// The share of the jets shot down whose crew lives through the hit (inferred: no published figure found); the others
/// blow up at once.
pub const LIVES: f64 = 0.6;
/// The parachute's descent (m/s): a 28 ft C-9's 22 to 26 ft/s, the middle (second-hand).
pub const DESCENT_MPS: f64 = 7.3;

const G: f64 = 9.806;
const DT: f64 = 1.0 / 240.0;
const KT: f64 = 0.514_444;
/// The ACES II's catapult stroke ends at 43 ft/s; its time on the rails (inferred: the pitch rocket's lighting time).
const CATAPULT_MPS: f64 = 13.1;
const RAILS_S: f64 = 0.18;
/// Seat and crew member (kg: the seat's 127 lb with 220 lb of crew and kit, inferred), then the crew member alone.
const SEAT_KG: f64 = 157.0;
const CREW_KG: f64 = 100.0;
/// The seat's rocket: 1,150 lb·s and the vernier's 235 lb·s along the seat's up axis, over 0.3 s (the vernier's time).
const ROCKET_MPS: f64 = (1150.0 + 235.0) * 4.448 / SEAT_KG;
const ROCKET_S: f64 = 0.3;
/// The two seats' sideways push away from each other (m/s; inferred: the ACES II has a divergence rocket, the K-36
/// roll rockets that part a crew of two; no figure found).
const APART_MPS: f64 = 4.0;
/// Drag areas (m²; inferred): the seat with its crew member, its small parachute, the canopy; the parachute's follows
/// from its descent.
const SEAT_CDA: f64 = 0.65;
const DROGUE_CDA: f64 = 0.8;
const CANOPY_CDA: f64 = 0.8;
/// The thrown canopy's mass, the push of its rockets along the jet's up axis, how fast its front edge rises (inferred).
const CANOPY_KG: f64 = 100.0;
const CANOPY_MPS: f64 = 18.0;
const CANOPY_PITCH: f64 = 3.0;

/// The parachute's times after the seat's catapult fires (s): it is fired, the crew member leaves the seat, it is full.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Chute {
    pub fired: f64,
    pub apart: f64,
    pub full: f64,
}

/// An ejection seat in its jet.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Seat {
    /// The canopy is thrown off; else its glass is broken and the seat goes through.
    pub throws_canopy: bool,
    /// The catapult fires this long after the pull (s) at rest and at 600 knots equivalent.
    pub first_s: [f64; 2],
    /// The parachute up to `slow_keas`, and over it.
    pub slow: Chute,
    pub fast: Chute,
    pub slow_keas: f64,
    /// Over `slow_keas` the parachute waits until the seat is that slow (the K-36).
    pub waits: bool,
    /// The small parachute (the K-36: its booms) steadies the seat from here, in full there (s after the catapult).
    pub drogue: [f64; 2],
    pub max_keas: f64,
}

/// The ACES II's parachute, modes 1 and 2.
const ACES_SLOW: Chute = Chute { fired: 0.20, apart: 0.45, full: 1.80 };
const ACES_FAST: Chute = Chute { fired: 1.17, apart: 1.42, full: 2.80 };
/// The ACES II in the F-16D: the canopy is off 0.75 s (at rest) to 0.13 s (600 knots) after the pull, the rear seat
/// 0.33 s later.
const ACES_F16: Seat = Seat {
    throws_canopy: true,
    first_s: [0.75 + 0.33, 0.13 + 0.33],
    slow: ACES_SLOW,
    fast: ACES_FAST,
    slow_keas: 250.0,
    waits: false,
    drogue: [0.17, 0.38],
    max_keas: 600.0,
};
/// The same seat in the F-15: the canopy pulls the first seat's lanyard, about 0.3 s after the pull.
const ACES_F15: Seat = Seat { first_s: [0.3, 0.25], drogue: [0.17, 0.41], ..ACES_F16 };
/// The K-36DM: the seat moves 0.35 s after the pull; the parachute 0.8 s after the pull, or once slow enough.
const K36: Seat = Seat {
    throws_canopy: true,
    first_s: [0.35; 2],
    slow: Chute { fired: 0.45, apart: 0.6, full: 2.05 },
    fast: Chute { fired: 0.45, apart: 0.6, full: 2.05 },
    slow_keas: 250.0,
    waits: true,
    drogue: [0.05, 0.15],
    max_keas: 1400.0 / 3.6 / KT,
};
/// The US16E: Martin-Baker's sequence, whose published times are its Mk18's; the glass is broken.
const US16E: Seat = Seat {
    throws_canopy: false,
    first_s: [0.1; 2],
    slow: Chute { fired: 1.0, apart: 1.5, full: 2.0 },
    fast: Chute { fired: 1.0, apart: 1.5, full: 2.0 },
    slow_keas: 250.0,
    waits: false,
    drogue: [0.1, 0.2],
    max_keas: 600.0,
};

/// The seat a definition names (`Airframe::seat`); without a name the F-16's.
pub fn seat(name: &str) -> &'static Seat {
    match name {
        "aces2_f15" => &ACES_F15,
        "k36" => &K36,
        "k36_glass" => &K36_GLASS,
        "us16e" => &US16E,
        _ => &ACES_F16,
    }
}

/// The Yak-130's K-36: a cord breaks the glass as the seat fires.
const K36_GLASS: Seat = Seat { throws_canopy: false, ..K36 };

impl Seat {
    /// The first seat fires this long after the pull (s) at `v` (m/s) and `alt` (m).
    pub fn first(&self, v: Vec3, alt: f64) -> f64 {
        let k = (keas(v, alt) / 600.0).min(1.0);
        self.first_s[0] + (self.first_s[1] - self.first_s[0]) * k
    }

    fn chute(&self, keas: f64) -> Chute {
        if keas > self.slow_keas { self.fast } else { self.slow }
    }
}

/// An attitude: the body's right, up and back axes in the scene.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rot(pub [Vec3; 3]);

impl Rot {
    /// A jet's (pitch, roll, heading; degrees), as terrain_view.gd turns it.
    pub fn of(a: [f32; 3]) -> Rot {
        let [p, r, h] = a.map(|d| f64::from(d).to_radians());
        let x = Vec3::new(1.0, 0.0, 0.0);
        let y = Vec3::new(0.0, 1.0, 0.0);
        let z = Vec3::new(0.0, 0.0, 1.0);
        Rot([x, y, z].map(|v| v.rotated(z, -r).rotated(x, p).rotated(y, -h)))
    }

    /// `v` of the body's frame in the scene's.
    pub fn out(&self, v: Vec3) -> Vec3 {
        self.0[0] * v.x + self.0[1] * v.y + self.0[2] * v.z
    }

    /// Turned by `w` (rad, the scene's frame).
    fn turned(&self, w: Vec3) -> Rot {
        let a = w.length();
        if a < 1e-12 { *self } else { Rot(self.0.map(|v| v.rotated(w * (1.0 / a), a))) }
    }

    /// The spin (rad/s) that turns `self` into `next` in `dt` s.
    pub fn spin_to(&self, next: &Rot, dt: f64) -> Vec3 {
        let s = (0..3).fold(Vec3::ZERO, |s, k| s + self.0[k].cross(next.0[k])) * 0.5;
        let l = s.length();
        if l < 1e-9 || dt <= 0.0 { Vec3::ZERO } else { s * (l.min(1.0).asin() / l / dt) }
    }
}

/// A jet's motion at one moment.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Jet {
    pub alt: f64,
    pub vel: Vec3,
    pub rot: Rot,
    pub spin: Vec3,
}

/// The falling jet at `t` s after its loss (`damage::fall_at`'s motion).
pub fn jet_at(fall: &Fall, keep_heading: bool, t: f64) -> Jet {
    let at = |t: f64| fall_at(fall, t, keep_heading);
    let (p, a) = at(t);
    let v = fall.v0.map(f64::from);
    let rot = Rot::of(a);
    let vel = Vec3::new(v[0], v[2] - fall.g * t, -v[1]);
    Jet { alt: f64::from(p[2]), vel, rot, spin: rot.spin_to(&Rot::of(at(t + 0.01).1), 0.01) }
}

/// What left the jet.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Thrown {
    Canopy,
    /// A crew member in the seat; `side`: -1 pushed left, 1 right, 0 alone.
    Crew {
        side: f64,
    },
}

/// Something thrown out of a jet, on its way.
#[derive(Clone, Debug)]
pub struct Body {
    what: Thrown,
    seat: &'static Seat,
    chute: Chute,
    alt0: f64,
    /// Its time (s) since it left, its way from there, its velocity, attitude and spin.
    pub t: f64,
    pub at: Vec3,
    pub vel: Vec3,
    pub rot: Rot,
    pub spin: Vec3,
}

impl Body {
    /// `what` leaves `jet` from `place`, metres from the jet's centre in its own axes.
    pub fn throw(jet: &Jet, place: Vec3, what: Thrown, seat: &'static Seat) -> Body {
        let mut b = Body {
            what,
            seat,
            chute: seat.chute(keas(jet.vel, jet.alt)),
            alt0: jet.alt + jet.rot.out(place).y,
            t: 0.0,
            at: Vec3::ZERO,
            vel: jet.vel + jet.spin.cross(jet.rot.out(place)),
            rot: jet.rot,
            spin: jet.spin,
        };
        if what == Thrown::Canopy {
            b.vel += b.rot.0[1] * CANOPY_MPS;
            b.spin += b.rot.0[0] * CANOPY_PITCH;
        }
        b
    }

    pub fn alt(&self) -> f64 {
        self.alt0 + self.at.y
    }

    /// The crew member hangs under the parachute, out of the seat.
    pub fn apart(&self) -> bool {
        self.what != Thrown::Canopy && self.t >= self.chute.apart
    }

    /// How far the parachute is open, and the seat's small one: 0 to 1.
    pub fn open(&self) -> f64 {
        if self.what == Thrown::Canopy { 0.0 } else { share(self.t, self.chute.fired, self.chute.full) }
    }

    pub fn drogue(&self) -> f64 {
        if self.what == Thrown::Canopy || self.apart() {
            return 0.0;
        }
        share(self.t, self.seat.drogue[0], self.seat.drogue[1])
    }

    /// Moves it on to `t` s after it left.
    pub fn fly_to(&mut self, t: f64) {
        while self.t + DT <= t {
            self.step();
        }
    }

    fn step(&mut self) {
        let crew = self.what != Thrown::Canopy;
        // The K-36 keeps its parachute until it is slow enough.
        if crew && self.seat.waits && self.t >= self.chute.fired - DT && self.t < self.chute.fired {
            let late = keas(self.vel, self.alt()) > self.seat.slow_keas;
            if late {
                self.chute.fired += DT;
                self.chute.apart += DT;
                self.chute.full += DT;
            }
        }
        let up = self.rot.0[1];
        let mut push = Vec3::new(0.0, -G, 0.0);
        if let Thrown::Crew { side } = self.what {
            if self.t < RAILS_S {
                push += up * (CATAPULT_MPS / RAILS_S);
            } else if self.t < RAILS_S + ROCKET_S {
                push += (up * ROCKET_MPS + self.rot.0[0] * (side * APART_MPS)) * (1.0 / ROCKET_S);
            }
        }
        self.vel += push * DT;
        let (open, drogue) = (self.open(), self.drogue());
        let (cda, kg) = match self.what {
            Thrown::Canopy => (CANOPY_CDA, CANOPY_KG),
            Thrown::Crew { .. } => {
                let full = 2.0 * CREW_KG * G / (1.225 * DESCENT_MPS * DESCENT_MPS);
                let seat = SEAT_CDA + DROGUE_CDA * drogue;
                (seat + (full - seat) * open * open, if self.apart() { CREW_KG } else { SEAT_KG })
            }
        };
        let rho = f64::from(air(self.alt() as f32).rho);
        let speed = self.vel.length();
        self.vel = self.vel * (1.0 / (1.0 + 0.5 * rho * cda / kg * speed * DT));
        self.at += self.vel * DT;
        // The air turns a body until what trails (the seat's back, the crew member's risers) points downwind.
        let back = self.vel * (-1.0 / speed.max(1e-6));
        let (axis, stiff, damp) = if !crew {
            (up, 0.0, 0.3)
        } else if open > 0.0 {
            (up, 2.0 + 2.0 * open, 1.6)
        } else if drogue > 0.0 {
            (self.rot.0[2], 5.0 * drogue * (speed / 100.0).min(1.0), 0.5 + 4.0 * drogue)
        } else {
            (up, 0.0, 0.5)
        };
        // On the rails the seat turns with the jet.
        if !crew || self.t >= RAILS_S {
            self.spin += axis.cross(back) * (stiff * stiff * DT);
            self.spin = self.spin * (1.0 / (1.0 + damp * DT));
        }
        self.rot = self.rot.turned(self.spin * DT);
        self.t += DT;
    }
}

/// `t` between `a` and `b` as 0 to 1.
fn share(t: f64, a: f64, b: f64) -> f64 {
    ((t - a) / (b - a)).clamp(0.0, 1.0)
}

/// The equivalent airspeed (knots) of `v` at `alt` m.
fn keas(v: Vec3, alt: f64) -> f64 {
    let density = f64::from(air(alt as f32).rho / air(0.0).rho);
    v.length() * density.sqrt() / KT
}

/// A lost jet: its fall (`damage::fall_start`), whether its heading holds in it, the crew's seats, the front seat's
/// delay after the rear's (s), the ground under it (m).
pub struct Loss<'a> {
    pub fall: &'a Fall,
    pub keep_heading: bool,
    pub seat: &'static Seat,
    pub seats: usize,
    pub front_delay: f64,
    pub ground: f64,
    /// A target drone: nobody aboard.
    pub drone: bool,
    /// Lost to a weapon in the air; else it flew into the ground or another jet.
    pub shot: bool,
}

/// When the first seat of a jet lost at 0 fires (s).
pub fn first_fire(fall: &Fall, keep_heading: bool, seat: &Seat) -> f64 {
    let jet = jet_at(fall, keep_heading, PULL_S);
    PULL_S + seat.first(jet.vel, jet.alt)
}

/// Whether the crew gets out. `draw` 0..1: below `LIVES` the crew lives through the hit.
pub fn ejects(l: &Loss, draw: f64) -> bool {
    if l.seats == 0 || l.drone || !l.shot || draw >= LIVES {
        return false;
    }
    let first = first_fire(l.fall, l.keep_heading, l.seat);
    let last = first + if l.seats > 1 { l.front_delay } else { 0.0 };
    [first, last].into_iter().all(|fire| {
        let jet = jet_at(l.fall, l.keep_heading, fire);
        if keas(jet.vel, jet.alt) > l.seat.max_keas || jet.alt <= l.ground {
            return false;
        }
        let mut b = Body::throw(&jet, Vec3::ZERO, Thrown::Crew { side: 0.0 }, l.seat);
        while b.open() < 1.0 && b.alt() - l.ground >= OPEN_MIN_M {
            b.step();
        }
        b.alt() - l.ground >= OPEN_MIN_M
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::damage::fall_start;

    const CREW: Thrown = Thrown::Crew { side: 0.0 };

    /// A jet that rolls left 180 degrees a second and noses over, as every jet's fall (`fall_start`), at 1 g.
    fn fall(alt: f32, vel: [f32; 3]) -> Fall {
        Fall { g: G, ..fall_start(0x1c, [0.0, 0.0, alt], [0.0; 3], vel, 0.0, &mut || 16384) }
    }

    fn loss(fall: &Fall) -> Loss<'_> {
        Loss {
            fall,
            keep_heading: true,
            seat: seat(""),
            seats: 1,
            front_delay: 0.0,
            ground: 0.0,
            drone: false,
            shot: true,
        }
    }

    fn level(alt: f64, vel: Vec3) -> Jet {
        Jet { alt, vel, rot: Rot::of([0.0; 3]), spin: Vec3::ZERO }
    }

    #[test]
    fn who_gets_out() {
        let f = fall(5000.0, [0.0, 250.0, 0.0]);
        assert!(ejects(&loss(&f), 0.0));
        assert!(ejects(&Loss { seats: 2, front_delay: 0.4, ..loss(&f) }, 0.0));
        assert!(!ejects(&loss(&f), LIVES), "blown up at once");
        assert!(!ejects(&Loss { seats: 0, ..loss(&f) }, 0.0), "no ejection seats: the tanker, the Eitam");
        assert!(!ejects(&Loss { drone: true, ..loss(&f) }, 0.0), "a target drone");
        assert!(!ejects(&Loss { shot: false, ..loss(&f) }, 0.0), "flown into the ground");
    }

    #[test]
    fn too_low_or_too_fast() {
        let v = [0.0, 250.0, 0.0];
        assert!(!ejects(&Loss { ground: 4970.0, ..loss(&fall(5000.0, v)) }, 0.0), "over a mountain");
        assert!(ejects(&loss(&fall(1000.0, v)), 0.0));
        assert!(!ejects(&loss(&fall(1000.0, [0.0, 340.0, 0.0])), 0.0), "over 600 KEAS");
        assert!(
            ejects(&Loss { seat: seat("k36"), ..loss(&fall(1000.0, [0.0, 340.0, 0.0])) }, 0.0),
            "the K-36 stands it"
        );
        assert!(ejects(&loss(&fall(9000.0, [0.0, 340.0, 0.0])), 0.0), "the same speed in thin air");
        let edge = (50..1000).find(|h| ejects(&loss(&fall(*h as f32, v)), 0.0)).unwrap();
        assert!((60..300).contains(&edge), "{edge}");
        assert!(!ejects(&loss(&fall(edge as f32 - 1.0, v)), 0.0));
    }

    /// The pull to the seat, each jet: tenths of a second (docs/ai.md §30).
    #[test]
    fn the_seats_leave_at_the_published_times() {
        let v = |kt: f64| Vec3::new(0.0, 0.0, -kt * KT);
        for (name, kt, want) in [
            ("", 0.0, 1.08),
            ("", 600.0, 0.46),
            ("aces2_f15", 0.0, 0.3),
            ("k36", 400.0, 0.35),
            ("k36_glass", 400.0, 0.35),
            ("us16e", 400.0, 0.1),
        ] {
            assert!((seat(name).first(v(kt), 0.0) - want).abs() < 1e-3, "{name} {kt}");
        }
        assert!(!seat("us16e").throws_canopy && !seat("k36_glass").throws_canopy && seat("k36").throws_canopy);
        // The parachute: the ACES II's modes 1 and 2; the K-36 waits until it is slow.
        let full = |name: &str, kt: f64| {
            let mut b = Body::throw(&level(1000.0, v(kt)), Vec3::ZERO, CREW, seat(name));
            while b.open() < 1.0 {
                b.step();
            }
            b.t
        };
        assert!((full("", 200.0) - 1.8).abs() < 0.01 && (full("", 400.0) - 2.8).abs() < 0.01);
        assert!((full("k36", 200.0) - 2.05).abs() < 0.01 && full("k36", 550.0) > 2.2);
    }

    #[test]
    fn from_rest_on_the_ground() {
        // A light crew member's top "close to 200 feet" from rest (docs/ai.md §30); then the C-9's descent.
        let mut b = Body::throw(&level(0.0, Vec3::ZERO), Vec3::ZERO, CREW, seat(""));
        let mut top: f64 = 0.0;
        while b.t < 20.0 && b.at.y >= 0.0 {
            b.step();
            top = top.max(b.at.y);
        }
        assert!((35.0..70.0).contains(&top), "{top}");
        assert!((b.vel.y + DESCENT_MPS).abs() < 0.2, "{:?}", b.vel);
        assert!(b.rot.0[1].y > 0.95, "upright under the parachute: {:?}", b.rot);
    }

    /// Newton: out of a jet in a roll of 180 degrees a second (the user, 30 Dec 2026).
    #[test]
    fn a_rolling_jet_gives_its_spin_and_a_way_to_the_side() {
        use std::f64::consts::PI;
        let v = Vec3::new(0.0, 0.0, -200.0); // north
        // Rolled right to 90 degrees, rolling right: about its nose (-Z).
        let jet = Jet { alt: 3000.0, vel: v, rot: Rot::of([0.0, 90.0, 0.0]), spin: Vec3::new(0.0, 0.0, -PI) };
        let place = Vec3::new(0.0, 1.0, -3.0);
        let mut b = Body::throw(&jet, place, CREW, seat(""));
        // 1 m above the axis, now to its right (east): the roll takes it down at pi m/s.
        assert!((b.vel - (v + Vec3::new(0.0, -PI, 0.0))).length() < 1e-9, "{:?}", b.vel);
        assert_eq!((b.spin, b.rot), (jet.spin, jet.rot));
        b.fly_to(0.1);
        assert!((b.spin - jet.spin).length() < 1e-9, "on the rails it turns with the jet");
        b.fly_to(0.5);
        assert!(b.vel.x > 15.0, "thrown to the side its seat points, east: {:?}", b.vel);
        assert!(b.vel.y < -5.0, "and on round with the roll, down: {:?}", b.vel);
        let turned = b.rot.0[1].dot(jet.rot.0[1]);
        assert!(turned < 0.6, "it tumbles: {turned}");
        b.fly_to(1.4);
        assert!(b.spin.length() < 0.5 * PI, "the small parachute calms it: {:?}", b.spin);
        // The same jet, level and steady: straight up, no spin.
        let mut s = Body::throw(&level(3000.0, v), place, CREW, seat(""));
        s.fly_to(0.5);
        assert!(s.vel.x.abs() < 1e-9 && s.vel.y > 30.0, "{:?}", s.vel);
        // Upside down it goes down.
        let mut d = Body::throw(&Jet { rot: Rot::of([0.0, 180.0, 0.0]), ..level(3000.0, v) }, place, CREW, seat(""));
        d.fly_to(0.5);
        assert!(d.vel.y < -30.0, "{:?}", d.vel);
        // The canopy obeys the same rule.
        let c = Body::throw(&jet, place, Thrown::Canopy, seat(""));
        assert!(c.vel.x > 15.0 && (c.vel.y + PI).abs() < 1e-9 && c.spin.dot(jet.spin) > 0.0, "{:?}", c.vel);
    }

    #[test]
    fn the_fall_gives_its_spin() {
        let f = fall(5000.0, [30.0, 250.0, 5.0]);
        let j = jet_at(&f, true, 1.0);
        // Left at pi rad/s about the jet's long axis, the nose going down 18 degrees a second.
        assert!((j.spin.dot(j.rot.0[2]) - std::f64::consts::PI).abs() < 0.02, "{:?}", j.spin);
        assert!((j.vel - Vec3::new(30.0, 5.0 - G, -250.0)).length() < 1e-6, "{:?}", j.vel);
        let up = |a| Rot::of(a).0[1];
        assert!((up([0.0, 90.0, 0.0]) - Vec3::new(1.0, 0.0, 0.0)).length() < 1e-6, "a right roll, flying north");
        assert!((up([90.0, 0.0, 0.0]) - Vec3::new(0.0, 0.0, 1.0)).length() < 1e-6, "nose up, flying north");
    }

    /// Two seats 0.4 s apart: apart enough not to touch, near enough to be seen together.
    #[test]
    fn a_crew_of_two_comes_down_together() {
        let f = fall(5000.0, [0.0, 200.0, 0.0]);
        let first = first_fire(&f, true, seat(""));
        let far = [(first, -1.0), (first + 0.4, 1.0)].map(|(fire, side)| {
            let mut b = Body::throw(&jet_at(&f, true, fire), Vec3::ZERO, Thrown::Crew { side }, seat(""));
            b.fly_to(first + 8.0 - fire);
            let p = fall_at(&f, fire, true).0.map(f64::from);
            b.at + Vec3::new(p[0], p[2], -p[1])
        });
        let d = far[0].distance(far[1]);
        assert!((15.0..160.0).contains(&d), "{d}");
    }
}
