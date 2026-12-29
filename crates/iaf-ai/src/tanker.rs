//! The tanker and its boom (modern-iaf/docs/research/air-refuelling.md §7): a KC-46A on its refuelling track, the
//! boom operator who clears the receivers and flies the boom into a receptacle held within the envelope, the pilot
//! director lights, the fuel offload and the disconnects. The tanker flies its racetrack as a path (a real tanker on
//! the track flies its autopilot: a steady platform); the receivers are the player's jet and the AI wingmen
//! (`flight`), flown by their own pilots. Frame: the world's (X east, Y north, Z up, m); a body frame is
//! (forward, right, up). Every figure is the research page's, or inferred where it says so.

use crate::eitam::Orbit;
use iaf_flight::Vec3;
use iaf_flight::aircraft::Euler;
use iaf_flight::autopilot::Leader;
use iaf_flight::sixdof::body::MAX_FRAME;
use iaf_flight::vec3::wrap_pi;

const G: f64 = 9.80665;
const KT: f64 = NM / 3600.0;
const FT: f64 = 0.3048;
const LB: f32 = 0.453_592_37;
const NM: f64 = 1852.0;
const DEG: f64 = std::f64::consts::PI / 180.0;

/// One tanker type's figures (research §8.1).
#[derive(Debug, Clone, Copy)]
pub struct Spec {
    /// The boom's hinge in the tanker's body frame (forward, right, up), m: the model's `boom_pivot`
    /// (tools/tanker/build.py).
    pub pivot: [f64; 3],
    /// The fixed tube's length to the telescope's root, m, and the telescope's travel (min, max), m.
    pub boom_len: f64,
    pub ext: (f64, f64),
    /// The elevation below the tanker's horizontal (min, max), rad, and the azimuth either side, rad: the envelope a
    /// contact is held in.
    pub elev: (f64, f64),
    pub az: f64,
    /// The offload, kg/s.
    pub offload: f32,
}

impl Spec {
    /// The contact position: the envelope's elevation of 30° and the telescope's middle.
    pub fn contact(&self) -> (f64, f64) {
        (30f64.to_radians(), (self.ext.0 + self.ext.1) / 2.0)
    }
}

/// The KC-46A Gideon: its boom 57.5 ft at full extension, the KC-10's telescope (6 to 21 ft), 3,000 lb a minute.
pub const KC46: Spec = Spec {
    pivot: [-20.6, 0.0, -0.6],
    boom_len: (57.5 - 21.0) * FT,
    ext: (6.0 * FT, 21.0 * FT),
    elev: (25.0 * DEG, 40.0 * DEG),
    az: 10.0 * DEG,
    offload: 3000.0 * LB / 60.0,
};

/// The 707 Re'em: the KC-135's boom, 47 ft at full extension, its telescope 6 to 18 ft, 2,000 lb a minute.
pub const REEM: Spec = Spec {
    pivot: [-19.0, 0.0, -0.5],
    boom_len: (47.0 - 18.0) * FT,
    ext: (6.0 * FT, 18.0 * FT),
    elev: (25.0 * DEG, 40.0 * DEG),
    az: 10.0 * DEG,
    offload: 2000.0 * LB / 60.0,
};

/// The track (research §4): 310 KCAS at 30,000 ft, 480 kt true (ISA), m/s; the height, m; the legs' length and
/// the distance between them, m.
pub const TRACK_SPEED: f64 = 480.0 * KT;
pub const TRACK_ALT: f64 = 30_000.0 * FT;
pub const TRACK_LEG: f64 = 50.0 * NM;
pub const TRACK_APART: f64 = 20.0 * NM;

/// Pre-contact: this far behind and below the contact point along the tanker's axes, m (about 50 ft behind the boom's
/// nozzle and a little below it), held within `.2` m for `.3` s at under `.4` m/s relative.
pub const PRECONTACT: (f64, f64, f64, f64, f64) = (15.0, 3.0, 6.0, 2.0, 1.0);
/// The boom's rates: elevation and azimuth, rad/s; the telescope, m/s (inferred).
pub const RATE: (f64, f64) = (6.0 * DEG, 1.5);
/// The boom reaches for a receptacle within `.0` m of the contact position closing at under `.2` m/s (the receiver
/// stabilised there, research §4), and makes contact within `.1` m of it (inferred).
pub const REACH: (f64, f64, f64) = (1.5, 0.15, 0.5);
/// Breakaway: the receptacle this far inside the telescope's shortest, m, or this far above the boom's highest, rad.
pub const BREAKAWAY: (f64, f64) = (1.5, 5.0 * std::f64::consts::PI / 180.0);
/// After a breakaway the receiver is cleared again once it is this far behind the contact point, m.
pub const CLEAR_AFT: f64 = 30.0;
/// A receiver cleared to contact closes on it at this rate, m/s (2–3 kt, research §4); an AI receiver's station moves
/// from pre-contact to contact at it.
pub const CLOSURE: f64 = 2.5 * KT;
/// A receiver with room for less than this is full, kg (its last refuel valve closed: the boom unlatches, research
/// §5; the engine burns while it takes fuel, so the room never stays at zero).
pub const FULL_KG: f32 = 5.0;
/// The first in the queue not cleared to contact this long after its turn came (it turned away to fight, or is still
/// far off), s, while another waits near the tanker (`GUIDE_TAKE.0`; none does while a flight is still on its way
/// together): it goes to the back of the queue and the next is cleared (inferred).
/// An AI jet makes it from about 10 km: that far takes 200 s at [`GUIDE_CLOSE`] (Mach 0.98 up here), and turning back,
/// slowing down and settling the rest.
pub const HEAD_WAIT_S: f64 = 300.0;

/// An AI receiver's guide ([`Tanker::slot`]; every figure inferred, swept in tests/refuel_queue.rs): the point its
/// receptacle flies on, moved from where the jet is to its station within what the jet can follow. It is taken up
/// within `GUIDE_TAKE.0` m of the tanker at under `.1` m/s relative, and starts again from the jet once the jet is
/// `.2` m off it; until then the jet flies to its way's first point.
const GUIDE_TAKE: (f64, f64, f64) = (15_000.0, 120.0, 40.0);
/// The last part of the guide's way, m: there it slows at `GUIDE_NEAR.1` and turns and speeds up at `.2`, m/s².
const GUIDE_NEAR: (f64, f64, f64) = (300.0, 0.5, 0.9);
/// Before that, m/s²: it speeds up at `GUIDE_FAR.0`, slows at `.1` (about idle) and turns at `.2` (a gentle bank); and
/// closing faster than it can stop it slows at `.3` (the speed brake).
const GUIDE_FAR: (f64, f64, f64, f64) = (2.0, 1.2, 4.0, 2.0);
/// The guide's speed relative to the tanker, m/s: closing from behind, dropping back from ahead, across, round a
/// corner of its way, and dropping back in a breakaway; and its share of the distance left a second, at the end.
const GUIDE_CLOSE: f64 = 50.0;
const GUIDE_BACK: f64 = 30.0;
const GUIDE_ACROSS: f64 = 90.0;
const GUIDE_CORNER: f64 = 4.0;
const GUIDE_BREAK: f64 = 8.0;
const GUIDE_END: f64 = 0.4;
/// The guide's station is the tanker's this far ahead, s: the jets roll with the tanker.
const GUIDE_LEAD_S: f64 = 0.5;
/// On the boom the guide holds this far below the contact position, m (nearer the middle of the envelope's elevation:
/// the contact position is 5° from its upper limit and 10° from its lower), and closing to it `.1` m lower per m
/// behind.
const GUIDE_BELOW: (f64, f64) = (0.5, 0.3);
/// Each jet waiting joins this much lower than the one before it in the queue, m.
const GUIDE_UNDER: f64 = 45.0;
/// The way round the tanker, m in its horizontal frame: jets cross from side to side this far forward (behind it and
/// the jets on its wings), and pass those jets this far off its line.
const WAY: (f64, f64) = (-80.0, 140.0);
/// A jet this near its wing station is on it, m; the next one moves up behind it.
const ON_WING: f64 = 45.0;

/// The tanker's frame of `dt` s flown in `parts` equal steps: each step is cut to the flight models' longest frame, so
/// a slow frame moves the tanker as far as it moves the jets.
pub fn frame(dt: f64, parts: u32) -> f64 {
    let n = f64::from(parts.max(1));
    n * (dt / n).clamp(0.0, MAX_FRAME)
}

/// The tanker's pose.
#[derive(Debug, Clone, Copy, Default)]
pub struct Pose {
    pub pos: Vec3,
    pub vel: Vec3,
    /// Pitch, roll (right wing down +), heading (clockwise from north), rad.
    pub att: [f64; 3],
}

impl Pose {
    /// The body frame's axes in the world (forward, right, up).
    pub fn axes(&self) -> [Vec3; 3] {
        let [pitch, roll, heading] = self.att.map(|a| a as f32);
        let (f, r, u) = Euler { pitch, roll, heading }.basis();
        [f, r, u]
    }

    /// The pose as a leader of the autopilot's slot loop.
    pub fn leader(&self) -> Leader {
        Leader { pos: self.pos, vel: self.vel, att: self.att.map(|a| a as f32), active: true }
    }

    /// A body point (forward, right, up) in the world.
    pub fn to_world(&self, b: [f64; 3]) -> Vec3 {
        let [f, r, u] = self.axes();
        self.pos + f * b[0] + r * b[1] + u * b[2]
    }

    /// A world point in the body frame.
    pub fn to_body(&self, w: Vec3) -> [f64; 3] {
        let [f, r, u] = self.axes();
        let d = w - self.pos;
        [d.dot(f), d.dot(r), d.dot(u)]
    }
}

/// The tanker's roll into and out of its turns, rad/s (inferred).
const TRACK_ROLL: f64 = 5.0 * DEG;

/// The racetrack (research §4): the inbound leg starts at `anchor` on `course` (rad from north); left turns, flown at
/// `radius` and `bank` once rolled in.
#[derive(Debug, Clone, Copy)]
pub struct Track {
    pub anchor: Vec3,
    pub course: f64,
    pub leg: f64,
    pub radius: f64,
    pub speed: f64,
    pub bank: f64,
}

impl Track {
    /// The standard track from `anchor` (its height taken from [`TRACK_ALT`]) on `course`.
    pub fn new(anchor: Vec3, course: f64) -> Self {
        let radius = TRACK_APART / 2.0;
        let speed = TRACK_SPEED;
        let bank = (speed * speed / (G * radius)).atan();
        Track { anchor: Vec3::new(anchor.x, anchor.y, TRACK_ALT), course, leg: TRACK_LEG, radius, speed, bank }
    }

    /// A track of `leg` m legs round `orbit` (its centre and its legs' line), its inbound leg along `orbit.along`.
    pub fn round(orbit: Orbit, leg: f64) -> Self {
        let u = orbit.along;
        let t = Track { leg, ..Track::new(Vec3::ZERO, u.x.atan2(u.y).rem_euclid(std::f64::consts::TAU)) };
        let right = Vec3::new(u.y, -u.x, 0.0);
        let from = orbit.centre - u * (leg / 2.0) + right * (t.apart() / 2.0);
        Track { anchor: Vec3::new(from.x, from.y, TRACK_ALT), ..t }
    }

    /// The distance between the legs as flown, m.
    fn apart(&self) -> f64 {
        2.0 * self.turned(self.turn() / 2.0).1
    }

    /// The path of one roll in or out, m.
    fn ease(&self) -> f64 {
        self.speed * self.bank / TRACK_ROLL
    }

    /// The path of one turn, m: 180°, the turn rate growing and falling with the bank at its ends.
    fn turn(&self) -> f64 {
        std::f64::consts::PI * self.radius + self.ease()
    }

    pub fn length(&self) -> f64 {
        2.0 * (self.leg + self.turn())
    }

    /// `d` m into a turn, up to its middle: the way along the leg it leaves and to its left, m, and the heading
    /// turned through, rad.
    fn turned(&self, d: f64) -> (f64, f64, f64) {
        let (l, r) = (self.ease(), self.radius);
        // While it rolls in: the clothoid, its series to the first terms (good to a millimetre here).
        let c = |d: f64| {
            let h = d * d / (2.0 * l * r);
            (d * (1.0 - h * h / 10.0), d * h * (1.0 / 3.0 - h * h / 42.0), h)
        };
        if d <= l {
            return c(d);
        }
        let (x, y, h0) = c(l);
        let h = h0 + (d - l) / r;
        (x + (h.sin() - h0.sin()) * r, y + (h0.cos() - h.cos()) * r, h)
    }

    /// The pose `s` m along the loop (wrapped). In a turn the bank is eased in and out at [`TRACK_ROLL`], and the path
    /// turns as that bank turns it.
    pub fn at(&self, s: f64) -> Pose {
        use std::f64::consts::{PI, TAU};
        let s = s.rem_euclid(self.length());
        let (leg, turn) = (self.leg, self.turn());
        let dir = |h: f64| Vec3::new(h.sin(), h.cos(), 0.0);
        let left = |h: f64| Vec3::new(-h.cos(), h.sin(), 0.0);
        let half = leg + turn;
        // The loop's second half is its first turned about.
        let apart = self.apart();
        let (from, c, d) = if s < half {
            (self.anchor, self.course, s)
        } else {
            let c = self.course;
            (self.anchor + dir(c) * leg + left(c) * apart, c + PI, s - half)
        };
        let (x, y, h) = if d < leg {
            (d, 0.0, 0.0)
        } else if d < leg + turn / 2.0 {
            let (x, y, h) = self.turned(d - leg);
            (leg + x, y, h)
        } else {
            // The turn's second half is its first mirrored.
            let (x, y, h) = self.turned(half - d);
            (leg + x, apart - y, PI - h)
        };
        let k = ((d - leg).min(half - d) / self.ease()).clamp(0.0, 1.0);
        let bank = -(self.bank.tan() * k).atan();
        // A level jet flies a few degrees nose up (inferred: 3°, a cruise α).
        let att = [3.0 * DEG, bank, (c - h).rem_euclid(TAU)];
        Pose { pos: from + dir(c) * x + left(c) * y, vel: dir(c - h) * self.speed, att }
    }
}

/// The boom's state.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Boom {
    /// Up against the tail: no receiver.
    Stowed,
    /// Down at the contact position's angles, waiting.
    Trail,
    /// Flying to a cleared receiver's receptacle.
    Flying,
    /// Latched in a receptacle: fuel flows.
    Contact,
}

/// A receiver this frame: its id (the flight's number: 1 the player's lead), its receptacle's world point and the jet's
/// velocity, its door open (the receptacle ready), the fuel it has room for, kg, and the pilot's disconnect button.
#[derive(Debug, Clone, Copy)]
pub struct Receiver {
    pub id: u32,
    pub receptacle: Vec3,
    pub vel: Vec3,
    pub door: bool,
    pub room_kg: f32,
    pub disconnect: bool,
}

/// What the tanker says or does (the radio calls and the receivers' lamps).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Event {
    /// To the receiver: cleared to the pre-contact position (its request granted).
    ClearedPrecontact(u32),
    /// The boom is busy: hold on the left wing (the observation position).
    StandBy(u32),
    /// Stable in pre-contact with the door open: cleared to contact.
    ClearedContact(u32),
    /// Latched (the receiver's AR/NWS lamp).
    Contact(u32),
    /// Unlatched: by limits, by the receiver's button, or the receiver full (the DISC lamp).
    Disconnect(u32),
    /// Too close or too high under the tanker: breakaway (the receiver drops back).
    Breakaway(u32),
    /// The offload is done: kg given; cleared to the right wing.
    Complete(u32, f32),
}

/// The wing positions (forward, right, up) m in the tanker's body frame: the observation position on the left wing
/// and the reform on the right one, past the wingtips; each further jet waiting or done `WING_STEP` further out and
/// back, in echelon (inferred).
pub const OBSERVATION: [f64; 3] = [-8.0, -40.0, -3.0];
pub const REFORM: [f64; 3] = [-8.0, 40.0, -3.0];
pub const WING_STEP: [f64; 3] = [-15.0, 25.0, -3.0];

/// The `k`-th jet's wing position from `first` (the left wing's steps go left).
fn echelon(first: [f64; 3], k: usize) -> [f64; 3] {
    let side = first[1].signum();
    let k = k as f64;
    [first[0] + WING_STEP[0] * k, first[1] + side * WING_STEP[1] * k, first[2] + WING_STEP[2] * k]
}

/// The first receiver in the queue: in pre-contact (held there with the door open since), cleared to contact (at),
/// broken away (cleared again once [`CLEAR_AFT`] behind the contact point). Contact itself is the boom's
/// ([`Boom::Contact`]).
#[derive(Debug, Clone, Copy, PartialEq)]
enum RxState {
    Precontact { stable_since: Option<f64> },
    Cleared { at: f64 },
    BrokeAway,
}

impl RxState {
    const PRECONTACT: RxState = RxState::Precontact { stable_since: None };
}

/// Where a receiver in the queue is to fly ([`Tanker::station`]).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Station {
    /// Its receptacle on this body point: pre-contact, contact.
    Receptacle([f64; 3]),
    /// The jet on this body point: the observation or the reform position.
    Wing([f64; 3]),
}

/// Receiver `id`'s guide ([`GUIDE_TAKE`]): its point and velocity from the tanker (east, north, up; m, m/s). Not
/// `taken` up: the point is its way's first, where the jet flies to by itself.
#[derive(Debug, Clone, Copy)]
struct Guide {
    id: u32,
    pos: Vec3,
    vel: Vec3,
    taken: bool,
}

/// Where a jet climbs into its wing station `goal` from: `under` m below it, behind and outside.
fn below(goal: Vec3, under: f64) -> Vec3 {
    Vec3::new(goal.x - 30.0, goal.y * 1.2, goal.z - 3.0 - under)
}

/// The way from `q` to the station `goal` (both in the tanker's horizontal frame), `v` the velocity there: the points
/// to fly to in turn, never through the tanker nor through the jets on its wings ([`WAY`]), `under` m below the
/// station until the last of them.
fn way(q: Vec3, v: Vec3, goal: Vec3, under: f64) -> Vec<Vec3> {
    let (aft, lane) = WAY;
    let (wide, wing) = (q.y.abs(), goal.y.abs() > 12.0);
    // Leaving the boom for a wing: out on that wing's side.
    let side = if wing && wide < 12.0 && q.x < 0.0 { goal.y } else { q.y };
    let side = if side < 0.0 { -1.0 } else { 1.0 };
    let gate = goal.z - 3.0 - under;
    // Too fast to stop behind the tanker: past it, out in the lane.
    let stop = v.x * v.x.max(0.0) / (2.0 * GUIDE_FAR.3);
    if q.x < goal.x - 60.0 && q.x + stop > aft && v.x > GUIDE_CORNER * 2.0 && wide < lane {
        return vec![Vec3::new(q.x + 300.0, side * lane, q.z), goal];
    }
    // Straight behind the station, or a wing station's jet on its own side: nothing between.
    let behind = q.x < goal.x.min(-28.0) - (wide - 6.0).max(0.0) / 2.0;
    let beside = wing && side == goal.y.signum() && (wide > 30.0 || q.x < aft);
    let ahead = q.x > goal.x + 65.0 && q.x > 20.0;
    let mut w = Vec::new();
    if ahead && wide < lane - 5.0 {
        w.push(Vec3::new(q.x.min(40.0), side * lane, gate));
    }
    if beside && ahead {
        w.push(Vec3::new(goal.x + 60.0, side * lane, gate));
    } else if !(beside || behind && !wing) {
        if q.x > aft - 10.0 && !behind {
            w.push(Vec3::new(aft - 15.0, side * if ahead { lane } else { wide.clamp(40.0, lane) }, gate));
        }
        w.push(Vec3::new(aft - 20.0, goal.y, gate));
    }
    if wing && under > 0.0 && q.distance(goal) > under + 30.0 {
        w.push(below(goal, under));
    }
    w.push(goal);
    w
}

impl Guide {
    /// The guide `dt` s on toward the station `goal` (level, moving at `moving` m/s, east, north, up) of the tanker at
    /// `p`, whose frame turns at `turn` rad/s clockwise; at most `cap` m/s off the tanker's speed.
    fn step(&mut self, dt: f64, p: &Pose, (goal, moving): (Vec3, Vec3), under: f64, turn: f64, cap: f64) {
        let q = level(p, self.pos);
        let w = way(q, level(p, self.vel), goal, under);
        let to = w[0] - q;
        let d = to.length();
        let left = d + w.windows(2).map(|p| p[0].distance(p[1])).sum::<f64>();
        let ((near, slow, gentle), (faster, slower, turn_in, hard)) = (GUIDE_NEAR, GUIDE_FAR);
        // The speed that still stops in `x` m.
        let stops = |x: f64| (2.0 * slow * x.min(near) + 2.0 * slower * (x - near).max(0.0)).sqrt();
        let u = to.try_normalize().unwrap_or(Vec3::ZERO);
        // The jet's own speed stays under the tanker's and `cap`; dropping back it stays over its slow flight.
        let own = p.vel.length();
        let fast = (own * own * u.x * u.x + (2.0 * own + cap) * cap).sqrt() - own * u.x;
        let mut v = stops(left).min(left * GUIDE_END).min(fast).min(if cap < GUIDE_CLOSE { cap } else { GUIDE_ACROSS });
        if u.x < 0.0 {
            v = v.min(GUIDE_BACK / -u.x);
        }
        if w.len() > 1 {
            v = v.min(GUIDE_CORNER.hypot(stops(d)));
        }
        let at = if w.len() > 1 { Vec3::new(-w[0].y, w[0].x, 0.0) * turn } else { level(p, moving) };
        let (now, want) = (level(p, self.vel), u * v + at);
        let dv = want - now;
        // Far out along the jet's path what its engine gives and across it what a gentle bank gives; the last way
        // gently both ways.
        // (Closing faster than it can stop: as hard as it can.)
        let late = now.x > want.x.max(0.0) + 1.0;
        let most = |dv: Vec3, a: f64| dv * (a * dt / dv.length().max(1e-9)).min(1.0);
        let dv = unlevel(p, dv);
        self.vel += if left > near {
            let own = (p.vel + self.vel).try_normalize().unwrap_or(Vec3::NORTH);
            let along = own * dv.dot(own);
            most(
                along,
                if late {
                    hard
                } else if dv.dot(own) < 0.0 {
                    slower
                } else {
                    faster
                },
            ) + most(dv - along, turn_in)
        } else {
            most(dv, if late { hard } else { gentle })
        };
        self.pos += self.vel * dt;
    }
}

/// The tanker.
#[derive(Debug, Clone)]
pub struct Tanker {
    pub spec: Spec,
    pub track: Track,
    /// Distance flown along the track, m.
    pub s: f64,
    pub boom: Boom,
    /// The boom's elevation, azimuth (+ right), rad, and the telescope's extension, m.
    pub angles: [f64; 3],
    /// The receivers that asked, in order; the first is the one on the boom.
    pub queue: Vec<u32>,
    /// The receivers done (on the right wing until they leave).
    pub done: Vec<u32>,
    /// The first in the queue's state ([`RxState`]).
    head: RxState,
    /// When the first in the queue got its turn.
    head_at: f64,
    /// The fuel given to the first in the queue, kg.
    pub given: f32,
    /// Why the last disconnect came (for the logs): "limits" with the boom's angles there, "button", "door", "full".
    pub why: String,
    /// The pilot director lights: (elevation, telescope), each −2..=2, 0 in position; elevation + the receiver is
    /// high (fly down, D), telescope + it is forward (fly aft, A). None: dark.
    pub pdl: Option<(i8, i8)>,
    guides: Vec<Guide>,
    t: f64,
}

/// The body point's distance to another, m.
fn gap(a: [f64; 3], b: [f64; 3]) -> f64 {
    ((a[0] - b[0]).powi(2) + (a[1] - b[1]).powi(2) + (a[2] - b[2]).powi(2)).sqrt()
}

/// The world vector `d` in the horizontal frame of the tanker at `p`: along its track, right, up (the slot loop's,
/// `autopilot::slot_point`).
fn level(p: &Pose, d: Vec3) -> Vec3 {
    let (s, c) = p.vel.x.atan2(p.vel.y).sin_cos();
    Vec3::new(d.x * s + d.y * c, d.x * c - d.y * s, d.z)
}

/// [`level`] undone.
fn unlevel(p: &Pose, d: Vec3) -> Vec3 {
    let (s, c) = p.vel.x.atan2(p.vel.y).sin_cos();
    Vec3::new(d.x * s + d.y * c, d.x * c - d.y * s, d.z)
}

impl Tanker {
    /// The scene frame's origin moved by `d` (east, north, m; rendering.md §11): the track's anchor less `d`.
    pub fn rebase_origin(&mut self, d: [f64; 2]) {
        self.track.anchor[0] -= d[0];
        self.track.anchor[1] -= d[1];
    }

    pub fn new(spec: Spec, track: Track) -> Self {
        Tanker {
            spec,
            track,
            s: 0.0,
            boom: Boom::Stowed,
            angles: [0.0, 0.0, spec.ext.0],
            queue: Vec::new(),
            done: Vec::new(),
            head: RxState::PRECONTACT,
            head_at: 0.0,
            given: 0.0,
            why: String::new(),
            pdl: None,
            guides: Vec::new(),
            t: 0.0,
        }
    }

    pub fn pose(&self) -> Pose {
        self.track.at(self.s)
    }

    /// The boom's nozzle in the body frame for boom angles `a`.
    fn tip_body(&self, a: [f64; 3]) -> [f64; 3] {
        let [e, z, x] = a;
        let l = self.spec.boom_len + x;
        let pv = self.spec.pivot;
        [pv[0] - l * e.cos() * z.cos(), pv[1] + l * e.cos() * z.sin(), pv[2] - l * e.sin()]
    }

    /// The nozzle in the world.
    pub fn nozzle(&self) -> Vec3 {
        self.pose().to_world(self.tip_body(self.angles))
    }

    /// The boom angles that put the nozzle on body point `b` (unclamped).
    fn angles_to(&self, b: [f64; 3]) -> [f64; 3] {
        let pv = self.spec.pivot;
        let d = [pv[0] - b[0], b[1] - pv[1], pv[2] - b[2]];
        let l = (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt();
        [d[2].atan2(d[0].hypot(d[1])), d[1].atan2(d[0]), l - self.spec.boom_len]
    }

    /// The contact position (the nozzle at the contact angles) in the body frame.
    pub fn contact_body(&self) -> [f64; 3] {
        let (e, x) = self.spec.contact();
        self.tip_body([e, 0.0, x])
    }

    /// The pre-contact position in the body frame.
    pub fn precontact_body(&self) -> [f64; 3] {
        let c = self.contact_body();
        [c[0] - PRECONTACT.0, c[1], c[2] - PRECONTACT.1]
    }

    /// A receiver asks to refuel (its radio call): cleared to pre-contact when it is first, else stand by on the left
    /// wing. A receiver done asks again: it goes to the back of the queue.
    pub fn request(&mut self, id: u32) -> Event {
        self.done.retain(|&d| d != id);
        if !self.queue.contains(&id) {
            self.queue.push(id);
            // The head's clock starts with its turn, and again once another waits behind it (the timeout counts only
            // while others wait).
            if self.queue.len() <= 2 {
                self.head_at = self.t;
            }
        }
        if self.queue[0] == id { Event::ClearedPrecontact(id) } else { Event::StandBy(id) }
    }

    /// The receiver leaves (it flew away, or is lost): out of the queue and the done list; a contact ends
    /// (Disconnect) and the next is cleared.
    pub fn leave(&mut self, id: u32) -> Vec<Event> {
        self.done.retain(|&d| d != id);
        if self.queue.first() == Some(&id) {
            return self.next();
        }
        self.queue.retain(|&q| q != id);
        Vec::new()
    }

    /// The first in the queue is through: a boom still in its receptacle unlatches (Disconnect), the next one is
    /// cleared to pre-contact.
    fn next(&mut self) -> Vec<Event> {
        let mut ev = Vec::new();
        let head = (!self.queue.is_empty()).then(|| self.queue.remove(0));
        (self.head, self.given) = (RxState::PRECONTACT, 0.0);
        self.head_at = self.t;
        if self.boom == Boom::Contact {
            self.boom = Boom::Trail;
            ev.extend(head.map(Event::Disconnect));
        }
        ev.extend(self.queue.first().map(|&n| Event::ClearedPrecontact(n)));
        ev
    }

    /// Where receiver `id` is to fly now: its receptacle at contact once cleared (pre-contact after a breakaway), at
    /// pre-contact when first, the jet on the left wing while it waits, on the right wing once done; None for a
    /// receiver the tanker does not know.
    pub fn station(&self, id: u32) -> Option<Station> {
        if let Some(k) = self.done.iter().position(|&d| d == id) {
            return Some(Station::Wing(echelon(REFORM, k)));
        }
        let (pre, c) = (self.precontact_body(), self.contact_body());
        match (self.queue.iter().position(|&q| q == id)?, self.head) {
            (0, RxState::BrokeAway) => Some(Station::Receptacle([c[0] - CLEAR_AFT - 5.0, pre[1], pre[2] - 3.0])),
            (0, RxState::Cleared { at }) => {
                let k = ((self.t - at) * CLOSURE / gap(pre, c)).min(1.0);
                Some(Station::Receptacle([0, 1, 2].map(|i| pre[i] + (c[i] - pre[i]) * k)))
            }
            (0, RxState::Precontact { .. }) => Some(Station::Receptacle(pre)),
            (k, _) => Some(Station::Wing(echelon(OBSERVATION, k - 1))),
        }
    }

    /// AI receiver `id`'s slot now, for the autopilot's slot loop on [`Pose::leader`]: (forward, right, up) m in the
    /// tanker's horizontal frame (`autopilot::slot_point`) of the jet whose receptacle sits `receptacle` (forward,
    /// right, up) m from its centre (the jet taken level on the tanker's heading): its guide's point, on the way to
    /// its station; the station itself before the tanker has seen it ([`Tanker::work`]). None: not in the queue or
    /// done.
    pub fn slot(&self, id: u32, receptacle: [f64; 3]) -> Option<[f32; 3]> {
        let ((goal, _), _) = self.goal(id)?;
        let p = self.pose();
        let d = self.guides.iter().find(|g| g.id == id).map_or(goal, |g| level(&p, g.pos)) - Vec3::from(receptacle);
        Some([d.x as f32, d.y as f32, d.z as f32])
    }

    /// AI receiver `id`'s station for its receptacle in the tanker's horizontal frame with its velocity from the tanker
    /// (east, north, up; m/s), and its guide's highest speed, m/s: once cleared the contact position itself, closed on at [`CLOSURE`].
    fn goal(&self, id: u32) -> Option<((Vec3, Vec3), f64)> {
        let first = self.queue.first() == Some(&id);
        let (b, cap) = match (self.station(id)?, self.head) {
            (_, RxState::Cleared { .. }) if first => (self.contact_body(), CLOSURE),
            (Station::Receptacle(b), RxState::BrokeAway) => (b, GUIDE_BREAK),
            (Station::Receptacle(b) | Station::Wing(b), _) => (b, GUIDE_CLOSE),
        };
        // The next jets move up once the first has left the wing.
        let b = match self.queue.iter().position(|&q| q == id) {
            Some(k) if k > 0 && self.on_wing() => echelon(OBSERVATION, k),
            _ => b,
        };
        // The station as the tanker will be banked when the jet gets there: the jets roll with it.
        let at = |t: f64| {
            let p = self.track.at(self.s + self.track.speed * t);
            (p, p.to_world(b) - p.pos)
        };
        let ((p, now), (_, then)) = (at(GUIDE_LEAD_S), at(GUIDE_LEAD_S + 0.1));
        Some(((level(&p, now), (then - now) * 10.0), cap))
    }

    /// The jet waiting before `id` is not yet on its wing station.
    fn climbing(&self, id: u32) -> bool {
        let Some(k) = self.queue.iter().position(|&q| q == id).filter(|&k| k > 1) else { return false };
        let (p, before) = (self.pose(), self.queue[k - 1]);
        let Some(((goal, _), _)) = self.goal(before) else { return false };
        self.guides.iter().any(|g| g.id == before && level(&p, g.pos).distance(goal) > ON_WING)
    }

    /// The first receiver is still by the wing station it waited on.
    fn on_wing(&self) -> bool {
        let p = self.pose();
        let wing = p.to_world(OBSERVATION) - p.pos;
        self.guides.iter().any(|g| self.queue.first() == Some(&g.id) && g.pos.distance(wing) < 60.0)
    }

    /// The receivers' guides `dt` s on, from the jets as they are now ([`GUIDE_TAKE`]).
    fn guide(&mut self, dt: f64, receivers: &[Receiver]) {
        let p = self.pose();
        // The horizontal frame's turn, rad/s clockwise.
        let h = |s: f64| self.track.at(s).att[2];
        let turn = wrap_pi(h(self.s + 1.0) - h(self.s)) * self.track.speed;
        let known: Vec<u32> = self.queue.iter().chain(&self.done).copied().collect();
        self.guides.retain(|g| known.contains(&g.id));
        for id in known {
            let Some((goal, cap)) = self.goal(id) else { continue };
            // The jets waiting join stacked, each under the one before it.
            let under = GUIDE_UNDER * self.queue.iter().position(|&q| q == id).unwrap_or(0) as f64;
            let k = self.guides.iter().position(|g| g.id == id);
            let mut g = k.map(|k| self.guides.swap_remove(k));
            if let Some(r) = receivers.iter().find(|r| r.id == id) {
                let (pos, vel) = (r.receptacle - p.pos, r.vel - p.vel);
                let (reach, fast, loose) = GUIDE_TAKE;
                let held = g.is_some_and(|g| g.taken);
                if pos.length() > reach || !held && vel.length() > fast {
                    g = Some(Guide {
                        id,
                        pos: unlevel(&p, way(level(&p, pos), level(&p, vel), goal.0, under)[0]),
                        vel: Vec3::ZERO,
                        taken: false,
                    });
                } else if g.is_none_or(|g| !g.taken || g.pos.distance(pos) > loose) {
                    g = Some(Guide { id, pos, vel, taken: true });
                }
            }
            if let Some(mut g) = g {
                if g.taken {
                    let (mut goal, mut under) = (goal, under);
                    // (A jet waits there while the one before it still climbs into its own.)
                    if self.climbing(id) && level(&p, g.pos).distance(goal.0) > ON_WING {
                        (goal.0, under) = (below(goal.0, under), 0.0);
                    }
                    if self.queue.first() == Some(&id) && matches!(self.head, RxState::Cleared { .. }) {
                        // Up to the boom from a little below the straight way: clear of its upper limit.
                        goal.0.z -= GUIDE_BELOW.0 + GUIDE_BELOW.1 * (goal.0.x - level(&p, g.pos).x).max(0.0);
                    }
                    g.step(dt, &p, goal, under, turn, cap);
                }
                self.guides.push(g);
            }
        }
    }

    /// One frame of `dt` s: the boom operator works the first receiver in the queue (the receivers as they are at the
    /// tanker's [`Tanker::pose`] now), then the tanker flies on. Returns the calls and the fuel given (receiver, kg).
    pub fn step(&mut self, dt: f64, receivers: &[Receiver]) -> (Vec<Event>, Option<(u32, f32)>) {
        let out = self.work(dt, receivers);
        self.advance(dt);
        out
    }

    /// The tanker flies on `dt` s.
    pub fn advance(&mut self, dt: f64) {
        self.t += dt;
        self.s += self.track.speed * dt;
    }

    /// The boom operator's frame of `dt` s with the receivers as they are at the tanker's [`Tanker::pose`] now; then
    /// the AI receivers' guides ([`Tanker::slot`]).
    pub fn work(&mut self, dt: f64, receivers: &[Receiver]) -> (Vec<Event>, Option<(u32, f32)>) {
        let out = self.operate(dt, receivers);
        self.guide(dt, receivers);
        out
    }

    fn operate(&mut self, dt: f64, receivers: &[Receiver]) -> (Vec<Event>, Option<(u32, f32)>) {
        self.pdl = None;
        let mut ev = Vec::new();
        let Some(&id) = self.queue.first() else {
            self.move_boom(dt, None);
            return (ev, None);
        };
        let Some(rx) = receivers.iter().find(|r| r.id == id) else {
            // The first in the queue is gone (lost, out of reach): the next one is cleared.
            ev.extend(self.next());
            self.move_boom(dt, None);
            return (ev, None);
        };
        let pose = self.pose();
        let b = pose.to_body(rx.receptacle);
        let target = self.angles_to(b);
        let (ce, cx) = self.spec.contact();
        let c = self.contact_body();
        // The PDLs while the receiver is behind the tanker, from pre-contact in.
        if c[0] - b[0] < PRECONTACT.0 + 5.0 && b[0] < c[0] + 10.0 && b[1].abs() < 10.0 {
            let step = |x: f64, s: f64| (x / s).round().clamp(-2.0, 2.0) as i8;
            self.pdl = Some((step(ce - target[0], 2.5 * DEG), step(cx - target[2], 0.9)));
        }
        if self.head == RxState::BrokeAway {
            if c[0] - b[0] > CLEAR_AFT {
                self.head = RxState::PRECONTACT;
                ev.push(Event::ClearedPrecontact(id));
            }
            self.move_boom(dt, None);
            return (ev, None);
        }
        let near = (b[0] - c[0]).abs() < 10.0 && b[1].abs() < 10.0;
        let too_close = target[2] < self.spec.ext.0 - BREAKAWAY.0 || target[0] < self.spec.elev.0 - BREAKAWAY.1;
        if matches!(self.head, RxState::Cleared { .. }) && near && too_close {
            if self.boom == Boom::Contact {
                self.why = "breakaway".into();
                ev.push(Event::Disconnect(id));
            }
            self.head = RxState::BrokeAway;
            ev.push(Event::Breakaway(id));
            self.move_boom(dt, None);
            return (ev, None);
        }
        if self.boom == Boom::Contact {
            if self.inside(target) && !rx.disconnect && rx.door && rx.room_kg > FULL_KG {
                self.angles = target;
                let kg = (self.spec.offload * dt as f32).min(rx.room_kg);
                self.given += kg;
                return (ev, Some((id, kg)));
            }
            self.why = if rx.room_kg <= FULL_KG {
                "full".into()
            } else if rx.disconnect {
                "button".into()
            } else if !rx.door {
                "door".into()
            } else {
                let d = target.map(|a| a as f32);
                format!(
                    "limits: elevation {:.1}° azimuth {:.1}° extension {:.2} m",
                    d[0].to_degrees(),
                    d[1].to_degrees(),
                    d[2]
                )
            };
            // Unlatched: back to pre-contact, to be cleared again (research §4).
            (self.boom, self.head) = (Boom::Trail, RxState::PRECONTACT);
            ev.push(Event::Disconnect(id));
            if rx.room_kg <= FULL_KG {
                ev.push(Event::Complete(id, self.given));
                self.done.push(id);
                ev.extend(self.next());
            }
            self.move_boom(dt, None);
            return (ev, None);
        }
        let precontact = matches!(self.head, RxState::Precontact { .. });
        let waits = |r: &Receiver| self.queue[1..].contains(&r.id) && r.receptacle.distance(pose.pos) < GUIDE_TAKE.0;
        if !receivers.iter().any(waits) {
            self.head_at = self.t;
        }
        if precontact && self.t - self.head_at > HEAD_WAIT_S {
            // Its turn lapsed: to the back of the queue, the next one cleared.
            self.queue.push(id);
            ev.push(Event::StandBy(id));
            ev.extend(self.next());
            self.move_boom(dt, None);
            return (ev, None);
        }
        if let RxState::Precontact { stable_since } = self.head {
            let p = self.precontact_body();
            let held =
                (0..3).all(|i| (b[i] - p[i]).abs() < PRECONTACT.2) && (rx.vel - pose.vel).length() < PRECONTACT.4;
            let since = stable_since.unwrap_or(self.t);
            self.head = if !held || !rx.door {
                RxState::PRECONTACT
            } else if self.t - since >= PRECONTACT.3 {
                ev.push(Event::ClearedContact(id));
                RxState::Cleared { at: self.t }
            } else {
                RxState::Precontact { stable_since: Some(since) }
            };
            self.move_boom(dt, None);
            return (ev, None);
        }
        let steady = (rx.vel - pose.vel).length() < REACH.2 || self.boom == Boom::Flying;
        if self.inside(target) && rx.door && gap(c, b) < REACH.0 && steady {
            self.boom = Boom::Flying;
            self.move_boom(dt, Some(target));
            if gap(pose.to_body(self.nozzle()), b) < REACH.1 {
                self.boom = Boom::Contact;
                self.angles = target;
                ev.push(Event::Contact(id));
            }
        } else {
            self.move_boom(dt, None);
        }
        (ev, None)
    }

    /// Boom angles within the envelope.
    fn inside(&self, a: [f64; 3]) -> bool {
        let s = &self.spec;
        a[0] >= s.elev.0 && a[0] <= s.elev.1 && a[1].abs() <= s.az && a[2] >= s.ext.0 && a[2] <= s.ext.1
    }

    /// The boom moves at its rates toward `to` (a receptacle's angles, clamped to the envelope); without one to the
    /// trail position (the contact elevation, the telescope in) while a receiver waits, else stowed.
    fn move_boom(&mut self, dt: f64, to: Option<[f64; 3]>) {
        let s = self.spec;
        let goal = match to {
            Some(a) => [a[0].clamp(s.elev.0, s.elev.1), a[1].clamp(-s.az, s.az), a[2].clamp(s.ext.0, s.ext.1)],
            None => [if self.queue.is_empty() { 0.0 } else { s.contact().0 }, 0.0, s.ext.0],
        };
        if to.is_none() {
            self.boom = if self.queue.is_empty() { Boom::Stowed } else { Boom::Trail };
        }
        let mv = |x: f64, g: f64, r: f64| x + (g - x).clamp(-r * dt, r * dt);
        self.angles = [
            mv(self.angles[0], goal[0], RATE.0),
            mv(self.angles[1], goal[1], RATE.0),
            mv(self.angles[2], goal[2], RATE.1),
        ];
    }
}
