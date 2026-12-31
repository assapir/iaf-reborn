//! Modern IAF's air-defence sites (docs/ai.md §15; modern-iaf/docs/ai-plan.md K5, K7): an S-300PMU-2 battery, a
//! Tor-M1 and a ZSU-23-4 with the crews' procedure of modern-iaf/docs/research/enemies.md §2.3–§2.6, §3.1 and §5.2.
//! A plain state machine per site (one fixed procedure needs no behaviour tree): the site is Ready (silent or
//! searching), and each of its channels takes one target through Acquire → Track → launch → Guide → assess; after the
//! engagement it ceases, marches, moves to its next position and sets up. Detection and tracking scale with the
//! target's radar cross-section and need terrain line of sight over the earth's curvature. The crew's skill
//! (`skill`, §17) sets its reaction, its drills, its gun's laying error and how deep in the envelope it fires. The
//! caller (`shared/ai/air_defence.gd`) fires through the existing weapons; no mission uses a site yet.

use crate::convoy::Route;
use crate::skill::Skill;
use iaf_avionics::ecm::jammed_reach;
use iaf_avionics::missile::{Kinematics, Physics, Tuning};
use iaf_avionics::radar::{line_of_sight, sigma};
use iaf_avionics::sight::RealLock;
use iaf_flight::Vec3;
use iaf_flight::airframe::Rcs;

/// A jet without an `rcs` (the 1998 types, the drones): an untreated fighter at the reference size (inferred).
pub const FIGHTER: Rcs = Rcs { front_m2: 5.0, side_m2: 25.0, rear_m2: 12.5, bays_open_m2: 0.0, store_m2: 0.5 };
/// An AI jet's bay doors stand open to the radars this long (s) after a store has left the bay (0.47 s to open, 0.5 s to
/// shut, a ripple).
const BAY_OPEN_S: f64 = 2.0;

/// Whether an AI jet's bay doors stand open at `now`, its last bay release at `released`.
pub fn bays_open(released: f64, now: f64) -> bool {
    (0.0..BAY_OPEN_S).contains(&(now - released))
}

/// The earth's radius (m) and the standard refraction's 4/3 earth radius for the radar horizon (inferred standard).
const EARTH_R: f64 = 6_371_000.0;
const REFRACTION: f64 = 4.0 / 3.0;
/// The quiet time after the last track ends before the crew ceases fire and moves (s, inferred), by the skill's
/// tactics (0, 1, 2): a capable crew moves "as often as every 10 minutes" (TC 7-100.2 §11-121), the Serbian crews of
/// 1999 stayed "dispersed and mobile" (Lambeth 2002); a slow one lingers.
const CEASE: [f64; 3] = [60.0, 20.0, 5.0];
/// A High crew's search when autonomous and engaging nothing: on this long (s) in each period (s): the Serbian SAM
/// crews of 1999 "would periodically emit with their radars for 20 seconds and then shut down the radars" (Lambeth
/// 2002); the period is inferred.
const BLINK: (f64, f64) = (20.0, 60.0);
/// On the move off the roads a site drives at this share of its road speed (inferred).
const CROSS_SHARE: f64 = 0.6;
/// The 30N6E2 on its optional 40V6M tower (enemies.md §2.3): the antenna's height (m, inferred).
pub const MAST: f64 = 25.0;
/// The Tor's duty limits (enemies.md §2.6): 10 min on, 10 min off; after three engagements at least an hour off, in
/// which it may be switched on once for one minute to fire.
const DUTY_ON: f64 = 600.0;
const DUTY_OFF: f64 = 600.0;
const BREAK_AFTER: u32 = 3;
const BREAK: f64 = 3600.0;
const BREAK_WINDOW: f64 = 60.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    S300,
    Tor,
    Zsu,
    /// Shoulder-fired teams (docs/ai.md §15.8): a first-generation seeker (the 9K32M Strela-2M) and a third (the
    /// 9K38 Igla).
    Strela,
    Igla,
    /// Israel's batteries (docs/ai.md §27; modern-iaf/docs/campaign-plan.md §15.1, §16.4): on the player's side, fixed
    /// in place, taking only the threats aimed into their defended areas (`Site::defended`).
    Arrow3,
    Arrow2,
    DavidsSling,
    IronDome,
}

/// Emission control (enemies.md §5.2), the caller's choice per site: Radiate searches all the time; Silent never
/// radiates (a gun lays optically); Cue keeps the radars off until a cued target (the network's track, §11-35) is
/// seconds from the launch envelope, then the track radar comes on to acquire it and fire (§11-134). A radar track
/// the cue is taken from ends unless its salvo flies (the network handed the target over, `net`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Emcon {
    Radiate,
    Silent,
    Cue,
}

/// One vehicle of a site.
#[derive(Clone, Copy, Debug)]
pub struct Part {
    /// Its placed name: a radar's holds "RADAR" (the RWR's and HARM's class-8 rule, `harm.rs` `radar_class`).
    pub name: &'static str,
    pub search: bool,
    pub track: bool,
    pub rounds: u32,
    /// The antenna's height above the ground (m).
    pub antenna: f64,
    /// Where it stands from the site's centre (m): right, ahead. No source gives the distances (inferred).
    pub at: [f64; 2],
}

/// A site type's make-up and the figures of its procedure.
#[derive(Clone, Copy, Debug)]
pub struct Spec {
    /// The RWR's symbol (modern-iaf/docs/threats.md §7.3: the 1998 code of the closest system).
    pub type_code: i64,
    /// 8 a radar SAM, 10 a gun (iaf-tools `sim.rs` classes).
    pub class: i64,
    pub parts: &'static [Part],
    /// The search and track radars' reach against `radar::REF_RCS` (m).
    pub search_reach: f64,
    pub track_reach: f64,
    /// The optical sight's reach (m), 0 without one.
    pub optical: f64,
    /// Ground clutter (docs/ai.md §15.3): the radars lose a target slower than this along the line of sight (m/s, the
    /// pulse-Doppler rejection speed; 0: none) or lower than `floor` above the ground (m; 0: none).
    pub reject: f64,
    pub floor: f64,
    /// Targets engaged at once.
    pub channels: usize,
    /// Missiles per target (a gun: rounds per burst).
    pub salvo: u32,
    /// Time between launches across the site (a gun: between bursts), s.
    pub spacing: f64,
    pub gun: bool,
    /// From designation to a track (s).
    pub acquire: f64,
    /// From cease to moving (s).
    pub march: f64,
    /// From a halt at the new position to search (s).
    pub setup: f64,
    /// Road speed (m/s).
    pub speed: f64,
    pub searches_moving: bool,
    pub fires_moving: bool,
    /// The stop before a shot when it cannot fire on the move (s).
    pub halt: f64,
    /// The Tor's duty limits.
    pub duty: bool,
    /// The site's own missile (a shoulder-fired team's, an S-300's, a Tor's), None for a gun.
    pub missile: Option<SiteMissile>,
}

/// A site's missile (docs/ai.md §15.1, §15.8): what its seeker locks, where it reaches and what it flies.
#[derive(Clone, Copy, Debug)]
pub struct SiteMissile {
    /// The record's name and generation (the seeker cone in flight, `sight::cone_deg`).
    pub name: &'static str,
    pub generation: i64,
    /// An infrared seeker's lock before the launch (`RealLock::holds`): the rear range is the afterburner's, half of
    /// it a jet's at military power. None: a radar-guided missile (the site's track radar holds the target).
    pub lock: Option<RealLock>,
    /// The launch envelope (m): the slant range and the target's height above the team.
    pub range: (f64, f64),
    pub height: (f64, f64),
    /// The fastest target it engages (m/s): approaching, receding.
    pub speed: (f64, f64),
    /// The seeker's decoy rejection (`ecm::decoy_chance`).
    pub reject: f64,
    /// The warhead (kg): the record's blast radius (`SiteMissile::blast`), and its power on our damage scale.
    pub warhead: f64,
    pub power: f64,
    /// The missile's motor, body and guidance (`missile.rs`).
    pub phys: Physics,
    /// It leaves its launcher straight up and turns over in the air (`missile.rs`); else it leaves at the target.
    pub vertical: bool,
}

const S300_PARTS: &[Part] = &[
    // The antennas' heights on their vehicles: inferred.
    Part { name: "96L6E RADAR", search: true, track: false, rounds: 0, antenna: 6.0, at: [0.0, -300.0] },
    Part { name: "30N6E2 RADAR", search: false, track: true, rounds: 0, antenna: 8.0, at: [0.0, 0.0] },
    // Four launchers round the engagement radar's berm (enemies.md §2.3), four rounds each.
    Part { name: "5P85TE2", search: false, track: false, rounds: 4, antenna: 0.0, at: [-150.0, 150.0] },
    Part { name: "5P85TE2", search: false, track: false, rounds: 4, antenna: 0.0, at: [150.0, 150.0] },
    Part { name: "5P85TE2", search: false, track: false, rounds: 4, antenna: 0.0, at: [-150.0, -150.0] },
    Part { name: "5P85TE2", search: false, track: false, rounds: 4, antenna: 0.0, at: [150.0, -150.0] },
];
// The radar on the turret, 5.1 m high raised (enemies.md §2.5); eight rounds.
const TOR_PARTS: &[Part] =
    &[Part { name: "9A331 TOR RADAR", search: true, track: true, rounds: 8, antenna: 5.0, at: [0.0, 0.0] }];
// The dish on the turret (inferred height); about 2,000 rounds (enemies.md §3.1).
const ZSU_PARTS: &[Part] =
    &[Part { name: "ZSU-23-4", search: true, track: true, rounds: 2000, antenna: 3.5, at: [0.0, 0.0] }];

const S300: Spec = Spec {
    type_code: 310,
    class: 8,
    parts: S300_PARTS,
    search_reach: 300_000.0, // the 96L6E's 5–300 km (missilery.info)
    track_reach: 200_000.0,  // the 30N6E2: open; the record's 200 km held (threats.md §7)
    optical: 0.0,
    reject: 30.0, // the 96L6E's Doppler speeds ±30 to ±1,200 m/s (missilery.info); the 30N6E2's taken as its (inferred)
    floor: 0.0,
    channels: 6,  // six targets at once (FAS)
    salvo: 2,     // two missiles per target (FAS)
    spacing: 3.0, // 3 s; FAS's "three per second" conflicts (enemies.md §2.4)
    gun: false,
    acquire: 5.0, // inferred
    march: 300.0, // inferred: the set-up's 5 min taken for the march order too
    setup: 300.0, // "five minutes to deploy once it comes to the halt" (FAS)
    speed: 10.0,  // inferred: a tractor and semi-trailer on roads
    searches_moving: false,
    fires_moving: false,
    halt: 0.0,
    duty: false,
    missile: Some(SiteMissile {
        name: "48N6E2",
        generation: 4,
        lock: None,
        range: (200_000.0, 3_000.0), // 3–200 km (threats.md §7, w-s300)
        height: (10.0, 27_000.0),    // 10 m–27 km (w-s300)
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,    // inferred: the AIM-120's, its stand-in until 25 Nov (docs/real-weapons.md §2.3)
        warhead: 180.0, // (w-s300's comparison table)
        power: SAM_POWER,
        phys: Physics {
            mass: 1_900.0,       // the upper end of the PMU-2 column's 330–1,900 kg (threats.md §7)
            propellant: 1_140.0, // inferred: 60 % of the launch mass, the share a 1,900 m/s rocket from rest needs
            burn: 50.0,          // inferred: one steady burn standing in for the boost and the high coast (fitted)
            thrust: 71_357.0,    // fitted: its longest, highest shot peaks at 1,900 m/s (w-s300)
            diameter: 0.519,     // the 48N6's (Wikipedia's specification table, second-hand)
            drag_scale: 1.217,
            max_time: 327.6, // fitted: the zone from rest 10,000 m up at a still target is the published 200 km
            max_g: 25.0,     // open (inferred)
            nav: 4.0,
            tvc: false,
            loft: true, // inferred: it climbs on a long shot (the AIM-120's loft, docs/real-weapons.md §2.4)
            divert: 0.0,
            thin_air: false,
        },
        vertical: true,
    }),
};

const TOR: Spec = Spec {
    type_code: 330,
    class: 8,
    parts: TOR_PARTS,
    search_reach: 25_000.0, // F-band search 25 km (threats.md §2)
    track_reach: 20_000.0,  // G/H-band track 20 km (threats.md §2)
    optical: 0.0,
    reject: 30.0, // both radars pulse-Doppler (Wikipedia); the speed inferred
    floor: 0.0,
    channels: 2, // two targets at once (enemies.md §2.6)
    salvo: 2,    // one or two missiles, about 4 s apart: two taken
    spacing: 4.0,
    gun: false,
    acquire: 3.0, // inferred
    march: 10.0,  // inferred: the antenna folded, then off
    setup: 0.0,   // it searches on the move
    speed: 8.0,   // inferred: a tracked vehicle across country
    searches_moving: true,
    fires_moving: false, // fires only at a halt
    halt: 5.0,           // inferred
    duty: true,
    missile: Some(SiteMissile {
        name: "9M331",
        generation: 3,
        lock: None,
        range: (12_000.0, 1_500.0), // 1.5–12 km (w-tor; the 12 km "citation needed")
        height: (10.0, 6_000.0),    // to 6 km (w-tor); the floor inferred
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,   // inferred: "designed to shoot down guided weapons ... in jamming situations" (w-tor)
        warhead: 15.0, // (w-tor)
        power: SAM_POWER,
        phys: Physics {
            mass: 167.0,      // (w-tor)
            propellant: 58.0, // inferred: 35 % of the launch mass
            burn: 3.0,        // inferred
            thrust: 42_153.0, // fitted: 850 m/s (w-tor) from rest 3,000 m up (the middle of its ceiling)
            diameter: 0.235,  // (w-tor)
            drag_scale: 1.217,
            max_time: 32.1, // fitted: the zone from rest 3,000 m up at a still target is the published 12 km
            max_g: 30.0,    // "up to 30 g" (w-tor)
            nav: 4.0,
            tvc: false,
            loft: false,
            divert: 0.0,
            thin_air: false,
        },
        vertical: true,
    }),
};

const ZSU: Spec = Spec {
    type_code: 360,
    class: 10,
    parts: ZSU_PARTS,
    search_reach: 20_000.0, // the RPK-2's 20 km (threats.md §2)
    track_reach: 20_000.0,
    optical: 5_000.0, // inferred: the optical sight's useful reach
    reject: 0.0,      // the radar's processing: open
    floor: 60.0,      // "many false returns (ground clutter) under 60 m" (Wikipedia)
    channels: 1,      // stays on one target (§11-132)
    salvo: 10,        // "2-3 rounds per barrel" × 4 (FAS's text; its table's 30 conflicts)
    spacing: 3.0,     // inferred
    gun: true,
    acquire: 2.0, // inferred
    march: 5.0,   // inferred
    setup: 0.0,
    speed: 8.0, // inferred
    searches_moving: true,
    fires_moving: true, // it fires on the move (§11-70)
    halt: 0.0,
    duty: false,
    missile: None,
};

// One gunner with the launcher at the shoulder, 1.7 m (inferred).
const STRELA_PARTS: &[Part] =
    &[Part { name: "9K32M STRELA-2M", search: false, track: true, rounds: 2, antenna: 1.7, at: [0.0, 0.0] }];
const IGLA_PARTS: &[Part] =
    &[Part { name: "9K38 IGLA", search: false, track: true, rounds: 2, antenna: 1.7, at: [0.0, 0.0] }];

/// A team's procedure (both types): the eye's reach, one target, a missile, the reload, the drill from the shoulder,
/// on foot. The part "tracks" with its seeker; with no radar (`track_reach` 0) it holds a target by eye only.
const TEAM: Spec = Spec {
    type_code: -1, // no radar: no RWR symbol (threats.md §7.3)
    class: 9,      // an infrared SAM (iaf-tools sim.rs CLASSES)
    parts: STRELA_PARTS,
    search_reach: 0.0,
    track_reach: 0.0,
    optical: 10_000.0, // "a target detection range of about 10 km" (Wikipedia, MANPADS)
    reject: 0.0,
    floor: 0.0,
    channels: 1,
    salvo: 1,
    spacing: 20.0, // inferred: the spent tube off the gripstock, a new one on
    gun: false,
    acquire: 8.0, // "6–10 seconds" from the shoulder, covers off, sights up (Wikipedia, Strela-2): the middle
    march: 10.0,  // inferred
    setup: 5.0,   // inferred
    speed: 1.5,   // inferred: on foot with the tubes
    searches_moving: true,
    fires_moving: false,
    halt: 3.0, // inferred
    duty: false,
    missile: None,
};

const STRELA: Spec = Spec {
    missile: Some(SiteMissile {
        name: "STRELA",
        generation: 1,
        // Rear only: an uncooled PbS seeker sees a jet's nozzle (Wikipedia, Strela-2); its lock range open, the
        // missile's reach taken at military power.
        lock: Some(RealLock { rear: 8_400.0, front_mil: 0.0, front_ab: 0.0 }),
        range: (4_200.0, 800.0), // 2M: 800 m to 4,200 m (Wikipedia)
        height: (50.0, 2_300.0), // 2M: 50 m to 2,300 m (Wikipedia)
        speed: (0.0, 260.0),     // no approaching jet; receding 260 m/s (Wikipedia)
        reject: 0.0,             // "flares proved to be a highly effective countermeasure" (Wikipedia)
        warhead: 1.15,           // the 2M's (Wikipedia's infobox)
        power: TEAM_POWER,
        phys: Physics {
            mass: 9.8,       // the 2M's (Wikipedia)
            propellant: 2.0, // inferred
            burn: 2.5,       // the booster's 0.5 s and the sustainer's about 2.0 s (Wikipedia), one steady burn here
            thrust: 1900.0,  // inferred: fitted to the 2M's 500 m/s (Wikipedia)
            diameter: 0.072,
            drag_scale: 1.217,
            max_time: 16.0, // inside the self-destruct's 14–17 s (Wikipedia), fitted to the range
            max_g: 12.0,    // open
            nav: 4.0,
            tvc: false,
            loft: false,
            divert: 0.0,
            thin_air: false,
        },
        vertical: false,
    }),
    ..TEAM
};

const IGLA: Spec = Spec {
    parts: IGLA_PARTS,
    missile: Some(SiteMissile {
        name: "IGLA",
        generation: 3,
        // Cooled InSb and PbS, IR and UV; "straight-approaching fighters ... under favourable circumstances"
        // (Wikipedia, Igla): the front ranges inferred.
        lock: Some(RealLock { rear: 10_400.0, front_mil: 2_500.0, front_ab: 4_000.0 }),
        range: (5_200.0, 500.0), // 5.2 km (Wikipedia); the minimum inferred
        height: (10.0, 3_500.0), // the ceiling 3.5 km (Wikipedia); the floor inferred
        speed: (320.0, 360.0),   // approaching 320 m/s, receding 360 m/s (Wikipedia)
        reject: 0.6,             // inferred: two bands, "much improved resistance against flares" (Wikipedia)
        warhead: 1.17,           // (Wikipedia)
        power: TEAM_POWER,
        phys: Physics {
            mass: 10.8,      // (Wikipedia)
            propellant: 2.5, // inferred
            burn: 2.0,       // inferred: "shorter-burning" than the Igla-1's (Wikipedia)
            thrust: 2950.0,  // inferred: fitted to its 570 m/s (Wikipedia)
            diameter: 0.072,
            drag_scale: 1.217,
            max_time: 17.0, // inferred: the Strela's self-destruct
            max_g: 16.0,    // open
            nav: 4.0,
            tvc: false,
            loft: false,
            divert: 0.0,
            thin_air: false,
        },
        vertical: false,
    }),
    ..TEAM
};

// Israel's batteries (docs/ai.md §27; campaign-plan.md §15.1, §16.4). No source gives their layouts, so the parts'
// places are ours (inferred). Their radars: the Arrow's Green Pine and the EL/M-2084 of David's Sling and Iron Dome.
// type_code -1: no RWR symbol (the player's own side). Each launches vertically (`vertical` in air_defence.gd) and
// fires two interceptors per threat (inferred, §16.4); a threat with interceptors flying at it from any battery is
// left to them (the caller's `in_air` counts them all), so the next layer takes only what the one above missed.
const ARROW_PARTS: &[Part] = &[
    Part { name: "GREEN PINE RADAR", search: true, track: true, rounds: 0, antenna: 6.0, at: [0.0, -400.0] },
    // Four to eight launchers a battery, six tubes each (Wikipedia, second-hand; campaign-plan.md §16.9: the model's
    // third row added for six): eight, so one battery of each holds the prologue's live share (§13.2).
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [-120.0, 100.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [120.0, 100.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [-360.0, 100.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [360.0, 100.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [-120.0, 300.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [120.0, 300.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [-360.0, 300.0] },
    Part { name: "ARROW LAUNCHER", search: false, track: false, rounds: 6, antenna: 0.0, at: [360.0, 300.0] },
];
/// The Citron Tree's intercepts at once ("up to 14 intercepts simultaneously", Wikipedia, second-hand).
const ARROW_CHANNELS: usize = 14;
const SLING_PARTS: &[Part] = &[
    Part { name: "EL/M-2084 RADAR", search: true, track: true, rounds: 0, antenna: 5.0, at: [0.0, -300.0] },
    // "up to 12 missiles" a firing unit (CSIS).
    Part { name: "DAVIDS SLING LAUNCHER", search: false, track: false, rounds: 12, antenna: 0.0, at: [0.0, 100.0] },
];
const DOME_PARTS: &[Part] = &[
    Part { name: "EL/M-2084 RADAR", search: true, track: true, rounds: 0, antenna: 5.0, at: [0.0, -300.0] },
    // 3–4 launchers of 20 Tamirs a battery (CSIS): three.
    Part { name: "IRON DOME LAUNCHER", search: false, track: false, rounds: 20, antenna: 0.0, at: [-150.0, 150.0] },
    Part { name: "IRON DOME LAUNCHER", search: false, track: false, rounds: 20, antenna: 0.0, at: [150.0, 150.0] },
    Part { name: "IRON DOME LAUNCHER", search: false, track: false, rounds: 20, antenna: 0.0, at: [0.0, 300.0] },
];

/// What every Israeli battery shares: in place, always radiating, no clutter limit (inferred: the radars are made to
/// see slow, low drones and rockets), no move.
const BATTERY: Spec = Spec {
    type_code: -1,
    class: 8,
    parts: ARROW_PARTS,
    search_reach: 470_000.0, // the EL/M-2084's surveillance reach (Wikipedia, second-hand)
    track_reach: 470_000.0,
    optical: 0.0,
    reject: 0.0,
    floor: 0.0,
    channels: 4, // inferred
    salvo: 2,    // two interceptors per threat (inferred, campaign-plan.md §16.4)
    spacing: 2.0,
    gun: false,
    acquire: 3.0, // inferred
    march: 0.0,
    setup: 0.0,
    speed: 0.0,
    searches_moving: false,
    fires_moving: false,
    halt: 0.0,
    duty: false,
    missile: None,
};

/// A hit-to-kill interceptor's (Arrow 3, the Stunner) or a blast one's power on our damage scale: one hit destroys a
/// threat (inferred).
pub const INTERCEPTOR_POWER: f64 = 1000.0;

const ARROW3: Spec = Spec {
    channels: ARROW_CHANNELS,
    // The Green Pine: 500–900 km by its versions (second-hand); 1,000 km against the reference fighter taken, so it
    // holds a re-entering missile's slim nose from the top of its arc (inferred, fitted).
    search_reach: 1_000_000.0,
    track_reach: 1_000_000.0,
    missile: Some(SiteMissile {
        name: "ARROW 3",
        generation: 4,
        lock: None,
        // Its reach up to 2,400 km (CSIS); fired at a threat inside 800 km (inferred: this theatre's), above 100 km:
        // it intercepts above the atmosphere (Wikipedia, second-hand), so a miss is left to Arrow 2.
        range: (800_000.0, 20_000.0),
        height: (100_000.0, 2_000_000.0),
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,
        // Hit to kill (CSIS): no warhead; its kill vehicle's closest pass taken as a 20 kg blast's reach (inferred).
        warhead: 20.0,
        power: INTERCEPTOR_POWER,
        phys: Physics {
            mass: 2500.0,       // open (inferred)
            propellant: 1900.0, // inferred
            burn: 40.0,         // the two stages and the kill vehicle's motor as one burn (inferred)
            thrust: 133_000.0,  // inferred: about 4 km/s at burn-out, so it meets the threat above 100 km
            diameter: 0.6,      // inferred
            drag_scale: 1.0,
            max_time: 250.0,
            max_g: 15.0,
            nav: 4.0,
            tvc: true, // above the air the kill vehicle's thrusters turn it (CSIS), as the vanes do
            loft: false,
            divert: 50.0, // the kill vehicle's thrusters (CSIS: it "steers with a rear thruster"); 5 g inferred
            thin_air: true,
        },
        vertical: true,
    }),
    ..BATTERY
};

const ARROW2: Spec = Spec {
    channels: ARROW_CHANNELS,
    search_reach: 1_000_000.0,
    track_reach: 1_000_000.0,
    missile: Some(SiteMissile {
        name: "ARROW 2",
        generation: 4,
        lock: None,
        // 100 km range, 50 km high (CSIS, second-hand); fired at a threat inside 150 km slant, from 10 km up to
        // 120 km: it falls about 2.5 km a second, so the intercept lies below 50 km (inferred, as David's Sling's
        // gate; fired higher, the interceptor burns out below a threat still out of its reach).
        range: (150_000.0, 5_000.0),
        height: (10_000.0, 120_000.0),
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,
        warhead: 150.0, // blast-fragmentation (CSIS); its mass second-hand (Wikipedia)
        power: INTERCEPTOR_POWER,
        phys: Physics {
            mass: 1300.0,      // (Wikipedia, second-hand)
            propellant: 800.0, // inferred
            burn: 20.0,        // two stages as one burn (inferred)
            thrust: 120_000.0, // inferred: Mach 9 (Wikipedia, second-hand), about 2.8 km/s high up
            diameter: 0.8,     // the booster's (Wikipedia, second-hand)
            drag_scale: 1.0,
            max_time: 90.0,
            max_g: 30.0,
            nav: 4.0,
            tvc: true,
            loft: false,
            divert: 0.0,
            thin_air: true,
        },
        vertical: true,
    }),
    ..BATTERY
};

const SLING: Spec = Spec {
    parts: SLING_PARTS,
    missile: Some(SiteMissile {
        name: "STUNNER",
        generation: 4,
        lock: None,
        // 40–300 km, up to 15 km high (CSIS): the intercept's ceiling. A ballistic missile falls about 2 km a second
        // and a Stunner climbs to it in about 20 s, so it is fired at a threat up to 55 km high, to meet it at about
        // 10–15 km (inferred; crates/iaf-ai/tests/batteries.rs). A threat taken below 30 km is passed before the
        // Stunner reaches it.
        range: (300_000.0, 4_000.0),
        height: (10.0, 55_000.0),
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,
        warhead: 10.0, // hit to kill, no warhead (CSIS): as Arrow 3 (inferred)
        power: INTERCEPTOR_POWER,
        phys: Physics {
            mass: 400.0,       // open (inferred)
            propellant: 250.0, // inferred
            burn: 15.0,        // two stages (CSIS) as one burn (inferred)
            thrust: 40_000.0,  // inferred
            diameter: 0.3,     // inferred
            drag_scale: 1.0,
            max_time: 120.0,
            max_g: 40.0,
            nav: 4.0,
            tvc: true,
            loft: false,
            divert: 0.0,
            thin_air: true,
        },
        vertical: true,
    }),
    ..BATTERY
};

const DOME: Spec = Spec {
    parts: DOME_PARTS,
    missile: Some(SiteMissile {
        name: "TAMIR",
        generation: 4,
        lock: None,
        range: (70_000.0, 4_000.0), // up to 70 km (CSIS); the minimum inferred
        height: (10.0, 10_000.0),   // inferred
        speed: (f64::INFINITY, f64::INFINITY),
        reject: 0.8,
        warhead: 11.0, // (Wikipedia, second-hand)
        power: INTERCEPTOR_POWER,
        phys: Physics {
            mass: 90.0,       // about 90 kg (CSIS)
            propellant: 35.0, // inferred
            burn: 5.0,        // inferred
            thrust: 16_000.0, // inferred: about Mach 2.2 (Wikipedia, second-hand)
            diameter: 0.16,   // (Wikipedia, second-hand)
            drag_scale: 1.217,
            max_time: 100.0,
            max_g: 30.0,
            nav: 4.0,
            tvc: false,
            loft: false,
            divert: 0.0,
            thin_air: true,
        },
        vertical: true,
    }),
    ..BATTERY
};

/// A shoulder-fired missile's power on our damage scale: one hit damages a fighter of 300, two destroy it
/// (threats.md §7.3, the Misagh-2's rule for a warhead of about 1.4 kg; inferred).
pub const TEAM_POWER: f64 = 250.0;
/// A SAM's: one hit destroys a fighter of 300 (threats.md §7.3, as the AIM-9M; inferred).
pub const SAM_POWER: f64 = 400.0;

impl SiteMissile {
    /// The blast radius (m): the AIM-9A / B's 9 m for 4.5 kg times the cube root of the warhead's share
    /// (threats.md §7.3's blast scaling; inferred).
    pub fn blast(&self) -> f64 {
        9.0 * (self.warhead / 4.5).cbrt()
    }
}

impl Kind {
    pub fn spec(self) -> &'static Spec {
        match self {
            Kind::S300 => &S300,
            Kind::Tor => &TOR,
            Kind::Zsu => &ZSU,
            Kind::Strela => &STRELA,
            Kind::Igla => &IGLA,
            Kind::Arrow3 => &ARROW3,
            Kind::Arrow2 => &ARROW2,
            Kind::DavidsSling => &SLING,
            Kind::IronDome => &DOME,
        }
    }

    /// Every kind by the name a mission gives it.
    pub const NAMES: [(&str, Kind); 9] = [
        ("s300", Kind::S300),
        ("tor", Kind::Tor),
        ("zsu", Kind::Zsu),
        ("strela", Kind::Strela),
        ("igla", Kind::Igla),
        ("arrow3", Kind::Arrow3),
        ("arrow2", Kind::Arrow2),
        ("davids_sling", Kind::DavidsSling),
        ("iron_dome", Kind::IronDome),
    ];

    pub fn from_name(name: &str) -> Option<Kind> {
        Kind::NAMES.iter().find(|k| k.0 == name).map(|k| k.1)
    }

    /// One of Israel's batteries.
    pub fn is_battery(self) -> bool {
        matches!(self, Kind::Arrow3 | Kind::Arrow2 | Kind::DavidsSling | Kind::IronDome)
    }
}

/// A jet the site may engage (the caller passes only the hostile ones alive).
#[derive(Clone, Debug)]
pub struct Target {
    pub id: String,
    pub pos: Vec3,
    pub vel: Vec3,
    /// Its nose direction.
    pub nose: Vec3,
    pub rcs: Rcs,
    pub bays_open: bool,
    /// Loaded external stations.
    pub stores: u32,
    /// The network cues it (EMCON Cue).
    pub cued: bool,
    /// The caller's launch envelope from the site (m: max, min): `Missile.dlz` from a launcher, a gun's range.
    pub dlz: (f64, f64),
    /// The site's missiles flying at it.
    pub in_air: u32,
    /// Its self-protection jammer on: the jammer's burn-through share (its definition's `jammer.burn_through`), 0 not
    /// jamming (`ecm::jammed_reach`, docs/ai.md §15.6).
    pub jam: f64,
    /// Its afterburner lit (an infrared seeker's lock, `SiteMissile::lock`).
    pub ab: bool,
    /// Where a drone, cruise missile or ballistic missile is aimed (its end point, on the ground); None for a jet.
    pub aim: Option<Vec3>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Mode {
    /// In place: silent or searching by its EMCON.
    Ready,
    /// The march order until the time; radars off.
    March(f64),
    /// Driving to its next position.
    Move,
    /// Setting up until the time; radars off.
    Setup(f64),
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Stage {
    /// The track radar looks for the designated target until the time.
    Acquire(f64),
    /// Locked; launches when inside the envelope.
    Track,
    /// The salvo flies; the track holds until its missiles end.
    Guide,
}

#[derive(Clone, Debug)]
pub struct Channel {
    pub target: String,
    pub stage: Stage,
    /// Missiles of this salvo launched.
    pub fired: u32,
    /// Tracked by radar (a lock on the RWR); false: laid optically.
    pub radar: bool,
    /// Its salvo counted as an engagement (a refund takes it back).
    pub counted: bool,
    /// When its salvo is due at the target: the crew looks at the result then, not before.
    pub due: f64,
}

/// A tick's result.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Out {
    /// The search radar radiates.
    pub search: bool,
    /// The track radar radiates.
    pub track: bool,
    /// The targets locked by radar.
    pub tracks: Vec<String>,
    /// The first target held by eye (a shoulder-fired team's, from its sighting on: the picture's aim).
    pub sighted: Option<String>,
    /// Missiles to launch: (part, target).
    pub launches: Vec<(usize, String)>,
    /// Gun bursts: (part, target, rounds, the laying error in rad: across the line of sight, up).
    pub bursts: Vec<(usize, String, u32, [f64; 2])>,
}

#[derive(Clone, Debug)]
pub struct Site {
    pub kind: Kind,
    /// The areas it defends (centre on the ground, radius m): it engages only a threat aimed inside one
    /// (campaign-plan.md §16.4: Iron Dome's figures count the rockets aimed at populated areas, so it lets the rest
    /// fall). Empty: it engages everything hostile (the enemy's sites).
    pub defended: Vec<(Vec3, f64)>,
    /// The crew's.
    pub skill: Skill,
    pub emcon: Emcon,
    /// The network commands it (`net::Net`): it runs Cue whatever its own `emcon`, which holds again once the network
    /// is lost.
    pub net: bool,
    /// The 30N6E2 on its tower.
    pub mast: bool,
    /// Where it was placed, then its alternate positions (§11-121: two or three).
    pub positions: Vec<Vec3>,
    /// The position it holds or drives to.
    pub at: usize,
    /// Its centre now, on the ground (the placed height where the terrain has none).
    pub pos: Vec3,
    /// The layout's heading, degrees from north, clockwise.
    pub heading: f64,
    /// The vehicles' heading on the move (their travel bearing); the layout's in place.
    pub course: f64,
    /// The route to the position it moves to (`convoy::Route`: on the roads where they serve, else across country;
    /// straight across country until the host routes it, [`Site::reroute`]) and how far along it, m.
    pub route: Route,
    pub along: f64,
    /// A march order was given: the host may route it on the roads ([`Site::reroute`]).
    pub replan: bool,
    pub mode: Mode,
    /// Rounds left per part.
    pub rounds: Vec<u32>,
    pub channels: Vec<Channel>,
    /// Salvos fired since the last break (the Tor's break counts them; none counted in a break's window).
    pub engagements: u32,
    next_shot: f64,
    /// Launches and bursts at this position (a refund takes one back).
    fired_here: u32,
    quiet_since: f64,
    last: f64,
    on_since: Option<f64>,
    /// The radars forced off until then (the Tor's duty limits); a break may open one window, until `window_until`.
    off_until: f64,
    window_ok: bool,
    window_until: f64,
    halt_until: Option<f64>,
    /// The laying errors' sequence: its seed (the placed position) and the bursts fired.
    seed: u64,
    burst_n: u64,
}

/// The launch envelope at `t` (m: max, min): the caller's, inside the site's missile's published range.
fn envelope(spec: &Spec, t: &Target) -> (f64, f64) {
    match spec.missile {
        Some(m) => (t.dlz.0.min(m.range.0), t.dlz.1.max(m.range.1)),
        None => t.dlz,
    }
}

/// The farthest a crew of `skill` fires at `t`: its share of the envelope from the minimum range out; a gun, the
/// whole.
fn fire_range(spec: &Spec, skill: Skill, t: &Target) -> f64 {
    let (max, min) = envelope(spec, t);
    if spec.gun { max } else { min + (max - min) * skill.launch_range }
}

/// A site at `at` may launch its missile at `t` (docs/ai.md §15.1, §15.8): the jet inside the height band above it,
/// no faster than the missile engages, and an infrared seeker locked on it.
fn ready(m: &SiteMissile, at: Vec3, t: &Target) -> bool {
    let d = t.pos - at;
    let approach = -t.vel.dot(d.try_normalize().unwrap_or(Vec3::ZERO));
    let h = t.pos.z - at.z;
    h >= m.height.0
        && h <= m.height.1
        && approach <= m.speed.0
        && -approach <= m.speed.1
        && m.lock.is_none_or(|l| l.holds(d, t.vel, t.ab))
}

/// The earth's bulge (m) at `s` along a line of length `l` over the 4/3 earth.
fn bulge(s: f64, l: f64) -> f64 {
    s * (l - s) / (2.0 * REFRACTION * EARTH_R)
}

/// A radar at `from` with `reach_m` against `radar::REF_RCS` sees a jet at `pos` of cross-section `sigma` (m²) jamming
/// with share `jam`: inside its range for that σ (its burn-through when it jams) and in sight over the terrain and the
/// earth's curvature. The sites' rule and the AI fighters' radar's (`flight.rs`, docs/ai.md §15.2, §18.1).
pub fn in_reach(
    from: Vec3,
    reach_m: f64,
    sigma: f64,
    pos: Vec3,
    jam: f64,
    terrain: &dyn Fn(Vec3) -> Option<f64>,
) -> bool {
    pos.distance(from) <= jammed_reach(reach_m, sigma, jam) && visible(from, pos, terrain)
}

/// Terrain line of sight from `a` to `b` over the curved earth: the radar's `line_of_sight` with the ground lifted
/// by the bulge at each sample, so the radar horizon of the two heights holds; sea level where the terrain has none.
pub fn visible(a: Vec3, b: Vec3, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
    let l = (b.x - a.x).hypot(b.y - a.y);
    line_of_sight(a, b, &|p: Vec3| Some(terrain(p).unwrap_or(0.0) + bulge((p.x - a.x).hypot(p.y - a.y), l)))
}

/// Time to arrive at `at` (s): the "most dangerous" measure (inferred); opening targets come last by distance.
pub(crate) fn arrival(t: &Target, at: Vec3) -> f64 {
    let d = at - t.pos;
    let dist = d.length();
    dist / (t.vel.dot(d) / dist.max(1.0)).max(1.0)
}

impl Site {
    pub fn new(kind: Kind, pos: Vec3, heading: f64, alternates: &[Vec3]) -> Site {
        let spec = kind.spec();
        Site {
            defended: Vec::new(),
            kind,
            skill: Skill::MEDIUM,
            emcon: Emcon::Radiate,
            net: false,
            mast: false,
            positions: std::iter::once(pos).chain(alternates.iter().copied()).collect(),
            at: 0,
            pos,
            heading,
            course: heading,
            route: Route::default(),
            along: 0.0,
            replan: false,
            mode: Mode::Ready,
            rounds: spec.parts.iter().map(|p| p.rounds).collect(),
            channels: Vec::new(),
            engagements: 0,
            next_shot: f64::NEG_INFINITY,
            fired_here: 0,
            quiet_since: f64::NEG_INFINITY,
            last: f64::NEG_INFINITY,
            on_since: None,
            off_until: f64::NEG_INFINITY,
            window_ok: false,
            window_until: f64::NEG_INFINITY,
            halt_until: None,
            seed: pos.x.to_bits() ^ pos.y.to_bits().rotate_left(32),
            burst_n: 0,
        }
    }

    /// It engages `t`: no defended areas, or `t` aimed inside one.
    pub fn defends(&self, t: &Target) -> bool {
        self.defended.is_empty()
            || t.aim.is_some_and(|a| self.defended.iter().any(|(c, r)| (a.x - c.x).hypot(a.y - c.y) <= *r))
    }

    /// From a target found to a track (s): the crew's reaction, then the acquisition drill.
    fn acquire_s(&self) -> f64 {
        self.skill.reaction_s + self.spec().acquire * self.skill.procedure
    }

    /// The farthest the crew fires at `t`: its share of the envelope from the minimum range out (a gun: the whole).
    fn fire_range(&self, t: &Target) -> f64 {
        fire_range(self.spec(), self.skill, t)
    }

    pub fn spec(&self) -> &'static Spec {
        self.kind.spec()
    }

    /// In place, or on the move with radars that work on the move.
    fn placed(&self) -> bool {
        match self.mode {
            Mode::Ready => true,
            Mode::Move => self.spec().searches_moving,
            Mode::March(_) | Mode::Setup(_) => false,
        }
    }

    /// A High crew's search is off in its blink (the emission control by skill, [`BLINK`]): autonomous, engaging
    /// nothing, outside its 20 s of each minute; each site's minute starts at its own time (its seed).
    fn blinked(&self, now: f64) -> bool {
        let offset = (self.seed % 120) as f64 * 0.5;
        self.skill.tactics >= 2
            && self.emission() == Emcon::Radiate
            && self.channels.is_empty()
            && (now + offset).rem_euclid(BLINK.1) >= BLINK.0
    }

    /// The EMCON it runs: Cue under the network, else its own.
    fn emission(&self) -> Emcon {
        if self.net { Emcon::Cue } else { self.emcon }
    }

    /// Part `i` on the ground (z: the terrain's height there).
    pub fn part_pos(&self, i: usize, terrain: &dyn Fn(Vec3) -> Option<f64>) -> Vec3 {
        let p = &self.spec().parts[i];
        let (s, c) = self.heading.to_radians().sin_cos();
        let q = Vec3::new(self.pos.x + p.at[0] * c + p.at[1] * s, self.pos.y - p.at[0] * s + p.at[1] * c, 0.0);
        Vec3::new(q.x, q.y, terrain(q).unwrap_or(self.pos.z))
    }

    /// Part `i`'s antenna (its sight for the optical one).
    fn antenna(&self, i: usize, terrain: &dyn Fn(Vec3) -> Option<f64>) -> Vec3 {
        let p = &self.spec().parts[i];
        // The tower is the 30N6E2's (a track radar only).
        self.part_pos(i, terrain).raised(if p.track && !p.search && self.mast { MAST } else { p.antenna })
    }

    /// The first part alive that searches (`track` false) or tracks.
    fn radar(&self, alive: &[bool], track: bool) -> Option<usize> {
        let parts = self.spec().parts;
        (0..parts.len())
            .find(|&i| alive.get(i).copied().unwrap_or(true) && if track { parts[i].track } else { parts[i].search })
    }

    /// Out of action (docs/ai.md §15.1): no track radar left, or no launcher (a part that holds rounds). Spent rounds
    /// put no site out.
    pub fn out(&self, alive: &[bool]) -> bool {
        let parts = self.spec().parts;
        self.radar(alive, true).is_none()
            || !(0..parts.len()).any(|i| parts[i].rounds > 0 && alive.get(i).copied().unwrap_or(true))
    }

    /// The parts a salvo of one precision bomb each goes to, in order: the track radar, the launchers, the rest; none
    /// that is destroyed.
    pub fn aim_order(&self, alive: &[bool]) -> Vec<usize> {
        let parts = self.spec().parts;
        let mut order: Vec<usize> = (0..parts.len()).filter(|&i| alive.get(i).copied().unwrap_or(true)).collect();
        order.sort_by_key(|&i| {
            if parts[i].track {
                0
            } else if parts[i].rounds > 0 {
                1
            } else {
                2
            }
        });
        order
    }

    /// Its missiles in the air are still guided: an infrared seeker guides itself; a radar-guided one needs a track
    /// radar standing (guided from the ground, modern-iaf/docs/threats.md §7). A track lost is not a radar destroyed.
    pub fn guides(&self, alive: &[bool]) -> bool {
        self.spec().missile.is_some_and(|m| m.lock.is_some()) || self.radar(alive, true).is_some()
    }

    /// The radar at `from` with `reach_m` against `radar::REF_RCS` sees `t`: inside its range for the jet's
    /// cross-section from there (inside its burn-through when it jams), and in sight over the terrain and the earth's
    /// curvature.
    pub(crate) fn sees(from: Vec3, reach_m: f64, t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        let s = sigma(&t.rcs, t.nose, from - t.pos, t.bays_open, t.stores);
        in_reach(from, reach_m, s, t.pos, t.jam, terrain)
    }

    /// This site's radar at `from` sees `t` (`sees`) clear of the ground's clutter: fast enough along the line of
    /// sight for its Doppler rejection and above its floor (docs/ai.md §15.3).
    fn sees_clear(&self, from: Vec3, reach_m: f64, t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        let spec = self.spec();
        let along = t.vel.dot((t.pos - from).try_normalize().unwrap_or(Vec3::ZERO)).abs();
        along >= spec.reject
            && t.pos.z - terrain(t.pos).unwrap_or(0.0) >= spec.floor
            && Self::sees(from, reach_m, t, terrain)
    }

    /// The search radar (alive, radiating or not) detects `t`.
    pub fn detects(&self, alive: &[bool], t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        self.radar(alive, false)
            .is_some_and(|i| self.sees_clear(self.antenna(i, terrain), self.spec().search_reach, t, terrain))
    }

    /// The track radar (alive) can hold `t`.
    pub fn trackable(&self, alive: &[bool], t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        self.radar(alive, true)
            .is_some_and(|i| self.sees_clear(self.antenna(i, terrain), self.spec().track_reach, t, terrain))
    }

    /// Seconds until the site could fire at `t` (the network's pick, `net`): 0 inside its envelope with the track
    /// radar able to hold it, else the time to the envelope's edge at the closing speed; infinite when it cannot (no
    /// rounds or track radar, not set up, in the Tor's break with its window spent, masked or too close inside the
    /// envelope, opening outside it). The edge is the nearer of the envelope's and the track radar's reach for the
    /// jet's cross-section.
    pub fn eta(&self, now: f64, alive: &[bool], t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> f64 {
        let spec = self.spec();
        let placed = self.placed();
        let resting = now < self.off_until && now >= self.window_until && !self.window_ok;
        // A team without a radar takes no cue (docs/ai.md §15.8).
        let radar = spec.track_reach > 0.0;
        let Some(i) = self.radar(alive, true).filter(|_| radar && placed && !resting && t.dlz.0 > 0.0) else {
            return f64::INFINITY;
        };
        if !self.rounds.iter().any(|&r| r > 0) {
            return f64::INFINITY;
        }
        let at = self.antenna(i, terrain);
        let s = sigma(&t.rcs, t.nose, at - t.pos, t.bays_open, t.stores);
        let edge = t.dlz.0.min(jammed_reach(spec.track_reach, s, t.jam));
        let d = t.pos.distance(self.pos);
        if d <= edge {
            return if d >= t.dlz.1 && visible(at, t.pos, terrain) { 0.0 } else { f64::INFINITY };
        }
        let closing = t.vel.dot(self.pos - t.pos) / d;
        if closing > 0.0 { (d - edge) / closing } else { f64::INFINITY }
    }

    /// The optical sight sees `t`.
    fn sighted(&self, alive: &[bool], t: &Target, terrain: &dyn Fn(Vec3) -> Option<f64>) -> bool {
        let spec = self.spec();
        spec.optical > 0.0
            && self.radar(alive, true).is_some_and(|i| {
                let eye = self.antenna(i, terrain);
                t.pos.distance(eye) <= spec.optical && visible(eye, t.pos, terrain)
            })
    }

    /// A cued target seconds from the crew's launch range: the track radar comes on for it (§11-134).
    fn cue_due(&self, t: &Target) -> bool {
        let d = self.pos - t.pos;
        let closing = t.vel.dot(d) / d.length().max(1.0);
        self.emission() == Emcon::Cue
            && t.cued
            && d.length() <= self.fire_range(t) + closing.max(0.0) * self.acquire_s()
    }

    /// One decision at `now` (s; about every 0.5 s): `alive` per part, the hostile jets alive, the terrain's height.
    pub fn tick(&mut self, now: f64, alive: &[bool], targets: &[Target], terrain: &dyn Fn(Vec3) -> Option<f64>) -> Out {
        let spec = self.spec();
        let dt = if self.last.is_finite() { (now - self.last).max(0.0) } else { 0.0 };
        self.last = now;
        self.pos.z = terrain(self.pos).unwrap_or(self.pos.z);
        // A part destroyed takes its rounds.
        for (r, a) in self.rounds.iter_mut().zip(alive) {
            if !a {
                *r = 0;
            }
        }
        match self.mode {
            Mode::March(t) if now >= t => self.mode = Mode::Move,
            Mode::Setup(t) if now >= t => self.mode = Mode::Ready,
            Mode::Move => self.drive(dt, now),
            _ => {}
        }
        let can_track = self.radar(alive, true).is_some();
        // The Tor's third engagement starts its hour's break here, a tick after the salvo: a launch the caller
        // refused (`refund`) is uncounted first.
        if spec.duty && now >= self.off_until && self.engagements >= BREAK_AFTER {
            self.engagements = 0;
            self.rest(now + BREAK, true);
        }
        // The Tor's break: one window of a minute for a cued target in reach.
        if now < self.off_until
            && self.window_ok
            && targets.iter().any(|t| t.cued && t.pos.distance(self.pos) <= spec.track_reach)
        {
            self.window_ok = false;
            self.window_until = now + BREAK_WINDOW;
        }
        let duty_off = now < self.off_until && now >= self.window_until;
        let placed = self.placed();
        let up = placed && !duty_off;
        let search_on =
            up && !self.blinked(now) && self.emission() == Emcon::Radiate && self.radar(alive, false).is_some();
        let track_ok = up && can_track && self.emission() != Emcon::Silent;
        // How the site holds `t` now: Some(true) by radar, Some(false) optically.
        let hold = |s: &Site, t: &Target, radar_before: bool| -> Option<bool> {
            let radar = track_ok && (s.emission() == Emcon::Radiate || radar_before || s.cue_due(t));
            if radar && s.trackable(alive, t, terrain) {
                Some(true)
            } else if placed && s.sighted(alive, t, terrain) {
                Some(false)
            } else {
                None
            }
        };
        // Tracks lost (gone, out of reach, masked) end; with no rounds left, each once its missiles have ended; under
        // Cue a radar track whose cue was taken away, unless its salvo flies.
        let armed = self.rounds.iter().any(|&r| r > 0);
        let cue = self.emission() == Emcon::Cue;
        let mut kept = std::mem::take(&mut self.channels);
        kept.retain_mut(|c| {
            let Some(t) = targets.iter().find(|t| t.id == c.target) else { return false };
            let guide = c.stage == Stage::Guide;
            (armed || guide)
                && !(cue && c.radar && !t.cued && !guide)
                && hold(self, t, c.radar).inspect(|&r| c.radar = r).is_some()
        });
        self.channels = kept;
        // New ones: the most dangerous detected first, while a channel is free.
        if armed && self.channels.len() < spec.channels {
            let mut seen: Vec<&Target> = targets
                .iter()
                .filter(|t| !self.channels.iter().any(|c| c.target == t.id))
                .filter(|t| self.defends(t))
                // A threat the batteries' interceptors already fly at is theirs (the layers, docs/ai.md §27).
                .filter(|t| self.defended.is_empty() || t.in_air == 0)
                .filter(|t| {
                    (search_on && self.detects(alive, t, terrain))
                        || (track_ok && self.cue_due(t))
                        || (placed && self.sighted(alive, t, terrain))
                })
                .collect();
            seen.sort_by(|a, b| arrival(a, self.pos).total_cmp(&arrival(b, self.pos)));
            for t in seen {
                if self.channels.len() >= spec.channels {
                    break;
                }
                if let Some(radar) = hold(self, t, false) {
                    let stage = Stage::Acquire(now + self.acquire_s());
                    self.channels.push(Channel {
                        target: t.id.clone(),
                        stage,
                        fired: 0,
                        radar,
                        counted: false,
                        due: now,
                    });
                }
            }
        }
        let mut out = Out { search: search_on, ..Out::default() };
        self.engage(now, targets, &mut out);
        out.track = self.channels.iter().any(|c| c.radar);
        out.tracks = self
            .channels
            .iter()
            .filter(|c| c.radar && !matches!(c.stage, Stage::Acquire(_)))
            .map(|c| c.target.clone())
            .collect();
        out.sighted = self.channels.iter().find(|c| !c.radar).map(|c| c.target.clone());
        self.cease(now);
        self.duty(now, out.search || out.track);
        out
    }

    /// The channels' stages: acquisition, the launches inside the envelope, the salvo's flight, the assessment.
    fn engage(&mut self, now: f64, targets: &[Target], out: &mut Out) {
        let spec = self.spec();
        let skill = self.skill;
        let in_env = |t: &Target, at: Vec3| {
            let d = t.pos.distance(at);
            t.dlz.0 > 0.0
                && d >= envelope(spec, t).1
                && d <= fire_range(spec, skill, t)
                && spec.missile.is_none_or(|m| ready(&m, at.raised(spec.parts[0].antenna), t))
        };
        let target = |id: &str| targets.iter().find(|t| t.id == id);
        // A site that fires only at a halt stops first (the Tor on the move).
        let wants = self
            .channels
            .iter()
            .any(|c| c.stage == Stage::Track && target(&c.target).is_some_and(|t| in_env(t, self.pos)))
            && self.rounds.iter().any(|&r| r > 0);
        let firing = match self.mode {
            Mode::Ready => true,
            Mode::Move if spec.fires_moving => true,
            Mode::Move if wants => *self.halt_until.get_or_insert(now + spec.halt * self.skill.procedure) <= now,
            _ => false,
        };
        if !wants {
            self.halt_until = None;
        }
        for k in 0..self.channels.len() {
            let Some(t) = target(&self.channels[k].target) else { continue };
            if let Stage::Acquire(until) = self.channels[k].stage
                && now >= until
            {
                self.channels[k].stage = Stage::Track;
            }
            // A battery starts no salvo at a threat other interceptors already fly at: the layer below takes only
            // what the one above missed (docs/ai.md §27), whenever it was designated.
            let left_to_others = !self.defended.is_empty() && self.channels[k].fired == 0 && t.in_air > 0;
            match self.channels[k].stage {
                Stage::Track if firing && now >= self.next_shot && !left_to_others && in_env(t, self.pos) => {
                    // The launcher (or gun) with the most rounds left.
                    let Some(p) =
                        (0..self.rounds.len()).filter(|&i| self.rounds[i] > 0).max_by_key(|&i| self.rounds[i])
                    else {
                        continue;
                    };
                    self.next_shot = now + spec.spacing;
                    self.fired_here += 1;
                    if spec.gun {
                        let n = spec.salvo.min(self.rounds[p]);
                        self.rounds[p] -= n;
                        out.bursts.push((p, t.id.clone(), n, self.skill.lay(self.seed, self.burst_n)));
                        self.burst_n += 1;
                        continue;
                    }
                    self.rounds[p] -= 1;
                    out.launches.push((p, t.id.clone()));
                    let due = now + self.flight_s(t);
                    let c = &mut self.channels[k];
                    c.fired += 1;
                    if c.fired >= spec.salvo {
                        c.due = due;
                        c.stage = Stage::Guide;
                        c.counted = now >= self.off_until;
                        self.engagements += u32::from(c.counted);
                    }
                }
                // The salvo ended and its time to the target is over: assess; a target still alive is engaged again
                // (shoot-look-shoot). A salvo lost on its way costs the crew that time, not the battery's rounds.
                Stage::Guide if t.in_air == 0 && now >= self.channels[k].due => {
                    self.channels[k].fired = 0;
                    self.channels[k].stage = Stage::Track;
                }
                _ => {}
            }
        }
    }

    /// The time (s) the crew gives a missile to reach `t`: its fly-out at the target as it flies now, at most the
    /// missile's life. The batteries with a defended area look at once: seconds decide against a ballistic missile.
    fn flight_s(&self, t: &Target) -> f64 {
        let Some(m) = self.spec().missile.filter(|_| self.defended.is_empty()) else { return 0.0 };
        // It leaves as `combat.gd _release` launches it: straight up or at the target, at the slow launch speed.
        let at = (t.pos - self.pos).try_normalize().filter(|_| !m.vertical).unwrap_or(Vec3::UP);
        let site = Kinematics { pos: self.pos, vel: at * Tuning::default().slow_launch_speed };
        let jet = Kinematics { pos: t.pos, vel: t.vel };
        m.phys.time_to(0.0, site, jet, m.blast()).unwrap_or(m.phys.max_time)
    }

    /// A launch the caller could not make: its round back, and the launch and the salvo's engagement uncounted.
    pub fn refund(&mut self, part: usize, target: &str) {
        if let Some(r) = self.rounds.get_mut(part) {
            *r += 1;
        }
        self.fired_here = self.fired_here.saturating_sub(1);
        if let Some(c) = self.channels.iter_mut().find(|c| c.target == target) {
            c.fired = c.fired.saturating_sub(1);
            if c.stage == Stage::Guide {
                c.stage = Stage::Track;
                if c.counted {
                    self.engagements = self.engagements.saturating_sub(1);
                }
            }
        }
    }

    /// After an engagement, quiet for `CEASE` s: march order to the next position (§11-121; a single site moves whole,
    /// inferred from §11-119's third).
    fn cease(&mut self, now: f64) {
        if !self.channels.is_empty() || self.mode != Mode::Ready {
            self.quiet_since = now;
            return;
        }
        let cease = CEASE[usize::from(self.skill.tactics.min(2))];
        if self.fired_here > 0 && self.positions.len() > 1 && now - self.quiet_since >= cease {
            self.relocate(now);
        }
    }

    /// The march order at `now` to its next position (after an engagement, or the host's order): radars off, the
    /// march drill, then the drive ([`Site::reroute`]). A site with no other position stays.
    pub fn relocate(&mut self, now: f64) {
        if self.positions.len() < 2 {
            return;
        }
        self.fired_here = 0;
        self.channels.clear();
        self.at = (self.at + 1) % self.positions.len();
        self.mode = Mode::March(now + self.spec().march * self.skill.procedure);
        self.reroute(&[]);
        self.replan = true;
    }

    /// The route from where it is to the position it moves to: along `road` (the host's road route between the road
    /// points nearest the two, empty for none) when it serves, else straight across country (`convoy::Route::plan`).
    pub fn reroute(&mut self, road: &[[f64; 2]]) {
        let to = self.positions[self.at];
        self.route = Route::plan([self.pos.x, self.pos.y], [to.x, to.y], road);
        (self.along, self.replan) = (0.0, false);
    }

    /// Drives its route to the position it moves to, at its road speed on the roads and [`CROSS_SHARE`] of it across
    /// country; at a halt for a shot it waits.
    fn drive(&mut self, dt: f64, now: f64) {
        if self.halt_until.is_some() {
            return;
        }
        if self.route.road.is_empty() {
            self.reroute(&[]);
        }
        let road = self.route.at(self.along).2;
        self.along += self.spec().speed * if road { 1.0 } else { CROSS_SHARE } * dt;
        if self.along >= self.route.length() {
            let to = self.positions[self.at];
            self.pos = Vec3::new(to.x, to.y, to.z);
            self.course = self.heading;
            self.route = Route::default();
            let setup = self.spec().setup * self.skill.procedure;
            self.mode = if setup > 0.0 { Mode::Setup(now + setup) } else { Mode::Ready };
        } else {
            let (p, course, _) = self.route.at(self.along);
            (self.pos.x, self.pos.y, self.course) = (p[0], p[1], course);
        }
    }

    /// The Tor's duty limit: 10 min on forces 10 min off (its hour's break after three engagements: `tick`).
    fn duty(&mut self, now: f64, on: bool) {
        if !self.spec().duty {
            return;
        }
        let window = now < self.window_until;
        if !on {
            self.on_since = None;
        } else if now - *self.on_since.get_or_insert(now) >= DUTY_ON && !window {
            self.rest(now + DUTY_OFF, false);
        }
    }

    fn rest(&mut self, until: f64, window: bool) {
        self.off_until = until;
        self.window_ok = window;
        self.window_until = f64::NEG_INFINITY;
        self.on_since = None;
        self.channels.clear();
    }

    /// The state's name: silent, search, engage, march, move, setup, rest.
    pub fn phase(&self, now: f64) -> &'static str {
        match self.mode {
            Mode::March(_) => "march",
            Mode::Move => "move",
            Mode::Setup(_) => "setup",
            Mode::Ready if now < self.off_until && now >= self.window_until => "rest",
            Mode::Ready if !self.channels.is_empty() => "engage",
            Mode::Ready if self.emission() == Emcon::Radiate && !self.blinked(now) => "search",
            Mode::Ready => "silent",
        }
    }
}
