//! A raid on Israel flown as a mission (the prologue, The Great Drone Night: modern-iaf/docs/campaign-plan.md §13;
//! docs/ai.md §28): the flow, a script stepped by the mission's clock and by what happened. The mission's data
//! ([`Plan`]: compiled from the readable mission's `raid` block, crates/iaf-tools/src/raid.rs) gives the waves with
//! their times, Israel's border, the patrol station, the interception zones and the last layer. Each step reads the
//! world's facts ([`Facts`]: the player's jet, the element's lead, every threat's place or fate) and answers what the
//! host does now ([`Action`]: launch a salvo or a ballistic missile, say a call, bring a threat down, send the element,
//! end), and keeps the tally the debrief reads ([`Tally`]). Nothing here moves a unit: the salvos, the ballistic
//! bodies, the batteries and their interceptors are `drone`, `ballistic` and `site` (§16, §27), placed by the host.
//!
//! The rules (campaign-plan.md §13.2; the user, 6 December 2026: "no drone/missle should hit israel"):
//! - A drone or cruise missile that crosses the border has passed the player's sector: the goal fails for it.
//! - Nothing hits Israel: a threat the batteries have not brought down by the time it is within the last layer's
//!   reach of its aim (a drone or cruise missile [`Plan::last_layer_m`] from it; a ballistic missile below
//!   [`Plan::last_layer_alt_m`] above it) is brought down by the last layer ([`Action::Down`]).
//! - An allies' wave (the allies' and the other flights' share of the night, [`Wave::allies`]) never counts for the
//!   goal and gets no calls: its `live` threats fly and are brought down [`Wave::down_m`] along their route, east of
//!   the border ([`Action::Down`] by [`ALLIES`]); the rest of its count is theirs by numbers from the start. An
//!   allies' ballistic wave (the US Navy's SM-3s, a US Patriot) has no aims: all of it is theirs by numbers.
//! - The mission ends when the player's jet stops on the ground after flying ([`STOP_S`]), or [`LOST_S`] after it is
//!   lost. What is still to come then is resolved by numbers: every drone and cruise missile not down passes the
//!   sector; every ballistic missile is its wave's layer's.

use crate::awacs;
use crate::{ballistic, free_combat};
use iaf_avionics::fctrl;
use iaf_flight::Vec3;

/// The player's jet stopped on the ground this long ends the mission (s; inferred: the roll-out over).
pub const STOP_S: f64 = 5.0;
/// The mission ends this long after the player's jet is lost (s; inferred: the crash or the ejection seen).
pub const LOST_S: f64 = 8.0;
/// The scramble is said again this long after the start when the jet is still on the ground (s; the script's 3 min).
const SCRAMBLE_AGAIN_S: f64 = 180.0;
/// The picture call this long after the lift-off (s; the script: about T+3 with the take-off at T+2).
const PICTURE_S: f64 = 60.0;
/// A group is called again this often while it flies (s; inferred: a group slipping past the station is called).
const RECALL_S: f64 = 240.0;
/// At most one group, leaker or zone call this often (s; inferred: the radio stays readable).
const GAP_S: f64 = 20.0;
/// A zone call again this often while the jet stays in the zone (s; inferred).
const ZONE_AGAIN_S: f64 = 60.0;
/// The element goes back to the patrol when the player is this near the south group and nearer than #3 (m; the
/// split's area, `flight::SAME_AREA_M`).
const BACK_M: f64 = crate::flight::SAME_AREA_M;
/// The player's "on patrol" call within this of the station (m; inferred: where the CAP orbit's steer point leaves
/// the station for the circle, `fighter::cap_point`).
const ON_STATION_M: f64 = 2.0 * crate::fighter::CAP_R;

/// What a threat is, for the goal, the last layer and the calls.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Drone,
    Cruise,
    Ballistic,
}

impl Kind {
    /// The type named in the data: a ballistic missile of `ballistic`, the Paveh class a cruise missile, else a drone.
    pub fn of(unit: &str) -> Kind {
        if ballistic::Spec::named(unit).is_some() {
            Kind::Ballistic
        } else if matches!(unit, "PAVEH" | "QUDS") {
            Kind::Cruise
        } else {
            Kind::Drone
        }
    }
}

/// One wave: a salvo of drones or cruise missiles along `route` (entry … the aim on the ground, world m), or
/// ballistic missiles, one on each of `aims`, `interval_s` apart from `at_s` (mission s).
#[derive(Clone, Debug, Default)]
pub struct Wave {
    pub id: String,
    pub at_s: f64,
    /// The type (drone.rs / ballistic.rs `Spec::named`).
    pub unit: String,
    /// The threats of a salvo; of a ballistic wave, its aims fly and the rest of its count are its layer's (or the
    /// allies') by numbers from the start: the share out of the player's sight (campaign-plan.md §13.2).
    pub count: u32,
    pub interval_s: f64,
    pub route: Vec<Vec3>,
    pub aims: Vec<Vec3>,
    /// A ballistic missile comes from this bearing (deg) and shows this long before its landing (s).
    pub from_deg: f64,
    pub show_s: f64,
    /// The words of its calls after the bearing and range: the height and speed, then what it is (voices.json
    /// particles: AWX_LOW, AWX_DRONES …).
    pub words: [String; 2],
    /// Where it is aimed, for the leaker call (AWX_FOR_NEVATIM …).
    pub target_word: String,
    /// The AWACS sends the element after it (the south group).
    pub south: bool,
    /// The layer that brings it down at the end (the last layer), and a ballistic missile's at an early end.
    pub layer: String,
    /// The allies' and the other flights' share: not the player's sector (see the module's head).
    pub allies: bool,
    /// How many of `count` fly (an allies' wave; the rest are down by numbers); `count` for the sector's waves.
    pub live: u32,
    /// An allies' threat is brought down this far along its route from its entry (m, flat).
    pub down_m: f64,
}

/// Who brings an allies' wave down (the tally's and the debrief's name).
pub const ALLIES: &str = "allies";

/// An interception zone: a cylinder over `centre` of `radius` above `floor` (world m), open from `from_s` to `to_s`
/// (mission s); `word` the call's particle (AWX_IN_ARROW_ZONE …).
#[derive(Clone, Debug, Default)]
pub struct Zone {
    pub system: String,
    pub word: String,
    pub centre: Vec3,
    pub radius: f64,
    pub floor: f64,
    pub from_s: f64,
    pub to_s: f64,
}

impl Zone {
    /// The DED's name for the zone the jet is in (24 characters a line; ours, inferred).
    pub fn ded(&self) -> &'static str {
        match self.system.as_str() {
            "arrow" => "ARROW ZONE",
            "davids_sling" => "SLING ZONE",
            _ => "IN ZONE",
        }
    }
}

/// The mission's flow as data.
#[derive(Clone, Debug, Default)]
pub struct Plan {
    /// The patrol station and the base the flight scrambles from (world m).
    pub station: Vec3,
    pub home: Vec3,
    /// The scramble call's patrol particle (AWX_PATROL_DEAD_SEA): said at the start, and again while the jet is
    /// still on the ground; empty on a cold start (a campaign day), where the flight takes off at its own time.
    pub scramble: String,
    pub waves: Vec<Wave>,
    /// Israel's border with Jordan, north to south (world m): a point west of it is inside.
    pub border: Vec<Vec3>,
    pub zones: Vec<Zone>,
    /// The ballistic warning's time (mission s).
    pub ballistic_call_s: f64,
    pub last_layer_m: f64,
    pub last_layer_alt_m: f64,
}

impl Plan {
    /// Whether `p` is west of the border (inside Israel): the border's east-west line at `p`'s y, its ends held
    /// beyond its first and last points.
    pub fn inside(&self, p: Vec3) -> bool {
        let b = &self.border;
        if b.len() < 2 {
            return false;
        }
        let x = if p.y >= b[0].y {
            b[0].x
        } else if p.y <= b[b.len() - 1].y {
            b[b.len() - 1].x
        } else {
            let i = b.windows(2).position(|w| p.y <= w[0].y && p.y >= w[1].y).unwrap_or(0);
            let (a, c) = (b[i], b[i + 1]);
            let f = if (a.y - c.y).abs() < 1e-9 { 0.0 } else { (a.y - p.y) / (a.y - c.y) };
            a.x + (c.x - a.x) * f
        };
        p.x < x
    }

    /// Threat `id`'s wave and its index in the wave (ids: wave × 100 + index).
    fn wave_of(&self, id: u32) -> Option<(&Wave, usize)> {
        self.waves.get((id / 100) as usize).map(|w| (w, (id % 100) as usize))
    }

    fn aim_of(&self, id: u32) -> Option<Vec3> {
        let (w, i) = self.wave_of(id)?;
        if Kind::of(&w.unit) == Kind::Ballistic { w.aims.get(i).copied() } else { w.route.last().copied() }
    }
}

/// Where a threat is this step, as the host sees it.
#[derive(Clone, Debug, PartialEq)]
pub enum Seen {
    Flying(Vec3),
    /// Brought down by `by` (you, flight, arrow3, arrow2, davids_sling, iron_dome, or "" another).
    Down(String),
    /// Gone without being brought down: it reached its end on the ground.
    Gone,
}

/// The world this step.
#[derive(Clone, Debug, Default)]
pub struct Facts {
    /// The mission's clock (s; any origin: the first step is the mission's start).
    pub now: f64,
    pub player: Vec3,
    pub on_ground: bool,
    /// On the ground and below a walking pace.
    pub stopped: bool,
    /// Crashed or ejected.
    pub lost: bool,
    /// #3, the element's lead, when it is an AI jet in the air.
    pub element: Option<Vec3>,
    /// Every threat launched: (id, what is seen).
    pub threats: Vec<(u32, Seen)>,
    /// Interceptors our batteries have launched so far.
    pub interceptors: u32,
}

/// What the host does now.
#[derive(Clone, Debug, PartialEq)]
pub enum Action {
    /// Launch wave `wave`'s salvo (drones.gd spawn: its route, count, interval, unit); its threats' ids wave × 100 + i.
    Salvo { wave: usize },
    /// Launch wave `wave`'s ballistic missile `i` (ballistic.gd spawn on its aim, from its bearing, shown its show_s
    /// before landing); its id wave × 100 + i.
    Ballistic { wave: usize, i: usize },
    /// Say template `template` with its particles (radio.gd say).
    Say { template: &'static str, args: Vec<String> },
    /// Bring threat `id` down by the last layer `by` (the existing damage path).
    Down { id: u32, by: String },
    /// The AWACS sends the element (#3, #4) to hunt round `at` (world m).
    Element { at: Vec3 },
    /// The mission is over: the debrief.
    End,
}

/// A threat's fate in the tally.
#[derive(Clone, Debug, PartialEq)]
pub enum Fate {
    /// Launched or due, not yet resolved.
    Open,
    Down(String),
    /// Reached its end on the ground: a hit.
    Hit,
    /// Resolved by numbers at the end, by its layer.
    Numbers(String),
}

#[derive(Clone, Debug)]
pub struct Threat {
    pub id: u32,
    pub unit: String,
    pub kind: Kind,
    pub fate: Fate,
    /// It crossed the border alive: it passed the player's sector.
    pub crossed: bool,
    /// Of an allies' wave.
    pub allies: bool,
    pub pos: Option<Vec3>,
    called_cross: bool,
    downed: bool,
}

/// What the debrief reads.
#[derive(Clone, Debug, Default)]
pub struct Tally {
    pub threats: Vec<Threat>,
    pub interceptors: u32,
    /// Time in an interception zone (s).
    pub zone_s: f64,
    /// Ballistic hits within this of the home base count as hits on it (m; inferred: the base's fence).
    pub home_hits: u32,
    pub lost: bool,
    pub elapsed_s: f64,
}

impl Tally {
    /// The drones and cruise missiles that passed the sector.
    pub fn passed(&self) -> usize {
        self.threats.iter().filter(|t| t.kind != Kind::Ballistic && !t.allies && t.crossed).count()
    }
}

/// A hit this near the home base is on it (m; inferred).
const HOME_R: f64 = 3_000.0;

/// The flow (see the module's head).
pub struct Raid {
    pub plan: Plan,
    /// The player's callsign particle (radio.gd formation_name + "_r": "Alpha_r").
    callsign: String,
    pub tally: Tally,
    t0: Option<f64>,
    last_t: f64,
    launched: Vec<usize>,
    airborne_at: Option<f64>,
    said_on_patrol: bool,
    stopped_at: Option<f64>,
    lost_at: Option<f64>,
    said_scramble_again: bool,
    said_picture: bool,
    called: Vec<f64>,
    last_call: f64,
    said_ballistic: bool,
    said_ballistic_over: bool,
    said_clean: bool,
    south_sent: bool,
    south_back: bool,
    zone_in: Option<usize>,
    zone_said: f64,
    pub ended: bool,
}

fn flat(a: Vec3, b: Vec3) -> f64 {
    ((a.x - b.x).powi(2) + (a.y - b.y).powi(2)).sqrt()
}

/// The bearing and range particles from `from` to `to`: BEARING070, MILES60 (the task call's steps).
fn bra(from: Vec3, to: Vec3) -> [String; 2] {
    let b = fctrl::tens(fctrl::true_bearing(from, to));
    [format!("BEARING{b:03}"), format!("MILES{:02}", free_combat::task_miles(flat(from, to)))]
}

impl Raid {
    pub fn new(plan: Plan, callsign: &str) -> Raid {
        let mut threats = vec![];
        for (w, wave) in plan.waves.iter().enumerate() {
            let ballistic = Kind::of(&wave.unit) == Kind::Ballistic;
            let n = if ballistic { wave.count.max(wave.aims.len() as u32) } else { wave.count };
            for i in 0..n {
                let id = w as u32 * 100 + i;
                let (unit, kind) = (wave.unit.clone(), Kind::of(&wave.unit));
                let by_numbers = if ballistic { i >= wave.aims.len() as u32 } else { wave.allies && i >= wave.live };
                threats.push(Threat {
                    id,
                    unit,
                    kind,
                    fate: match (by_numbers, wave.allies) {
                        (false, _) => Fate::Open,
                        (true, true) => Fate::Numbers(ALLIES.into()),
                        (true, false) => Fate::Numbers(wave.layer.clone()),
                    },
                    crossed: false,
                    allies: wave.allies,
                    pos: None,
                    called_cross: false,
                    downed: false,
                });
            }
        }
        let n = plan.waves.len();
        Raid {
            plan,
            callsign: callsign.into(),
            tally: Tally { threats, ..Tally::default() },
            t0: None,
            last_t: 0.0,
            launched: vec![0; n],
            airborne_at: None,
            said_on_patrol: false,
            stopped_at: None,
            lost_at: None,
            said_scramble_again: false,
            said_picture: false,
            called: vec![f64::NEG_INFINITY; n],
            last_call: f64::NEG_INFINITY,
            said_ballistic: false,
            said_ballistic_over: false,
            said_clean: false,
            south_sent: false,
            south_back: false,
            zone_in: None,
            zone_said: f64::NEG_INFINITY,
            ended: false,
        }
    }

    fn threat(&mut self, id: u32) -> Option<&mut Threat> {
        self.tally.threats.iter_mut().find(|t| t.id == id)
    }

    /// The wave's threats flying now, with their places.
    fn flying(&self, w: usize) -> Vec<Vec3> {
        self.tally
            .threats
            .iter()
            .filter(|t| t.id / 100 == w as u32 && t.fate == Fate::Open)
            .filter_map(|t| t.pos)
            .collect()
    }

    /// One step: the facts in, what to do now out. Nothing after [`Action::End`].
    pub fn step(&mut self, f: &Facts) -> Vec<Action> {
        let mut out = vec![];
        if self.ended {
            return out;
        }
        let t = f.now - *self.t0.get_or_insert(f.now);
        let dt = (t - self.last_t).max(0.0);
        self.last_t = t;
        self.tally.elapsed_s = t;
        self.tally.interceptors = self.tally.interceptors.max(f.interceptors);
        let cs = self.callsign.clone();
        let scramble = !self.plan.scramble.is_empty();
        if t == 0.0 && scramble {
            let [b, m] = bra(f.player, self.plan.station);
            out.push(Action::Say {
                template: "RAID_SCRAMBLE",
                args: vec![cs.clone(), self.plan.scramble.clone(), b, m],
            });
        }
        // The player's own calls (the pilot's voice: the callsign particle _P): airborne at the lift-off, on patrol
        // on first reaching the station.
        let pilot = format!("{}_P", cs.strip_suffix("_r").unwrap_or(&cs));
        if !f.on_ground && self.airborne_at.is_none() {
            self.airborne_at = Some(t);
            out.push(Action::Say { template: "RAID_AIRBORNE", args: vec![pilot.clone()] });
        }
        if self.airborne_at.is_some()
            && !self.said_on_patrol
            && flat(f.player, self.plan.station) < ON_STATION_M
            && t - self.last_call >= GAP_S
        {
            self.said_on_patrol = true;
            self.last_call = t;
            out.push(Action::Say { template: "RAID_ON_PATROL", args: vec![pilot] });
        }
        if scramble && self.airborne_at.is_none() && t >= SCRAMBLE_AGAIN_S && !self.said_scramble_again {
            self.said_scramble_again = true;
            out.push(Action::Say { template: "RAID_SCRAMBLE_AGAIN", args: vec![cs.clone()] });
        }
        self.launch(t, &mut out);
        self.see(t, f, &mut out);
        if let Some(up) = self.airborne_at {
            self.calls(t, up, f, &mut out);
        }
        self.zones(t, dt, f, &mut out);
        // The end: stopped on the ground after flying, or lost.
        self.stopped_at = if f.stopped && self.airborne_at.is_some() { self.stopped_at.or(Some(t)) } else { None };
        if f.lost {
            self.lost_at = self.lost_at.or(Some(t));
            self.tally.lost = true;
        }
        let stop = self.stopped_at.is_some_and(|s| t - s >= STOP_S);
        if stop || self.lost_at.is_some_and(|s| t - s >= LOST_S) {
            self.finish();
            out.push(Action::End);
        }
        out
    }

    /// The waves due: a salvo at its time, each ballistic missile at its own.
    fn launch(&mut self, t: f64, out: &mut Vec<Action>) {
        for (w, wave) in self.plan.waves.iter().enumerate() {
            if Kind::of(&wave.unit) == Kind::Ballistic {
                while self.launched[w] < wave.aims.len() && t >= wave.at_s + wave.interval_s * self.launched[w] as f64 {
                    out.push(Action::Ballistic { wave: w, i: self.launched[w] });
                    self.launched[w] += 1;
                }
            } else if self.launched[w] == 0 && t >= wave.at_s {
                out.push(Action::Salvo { wave: w });
                self.launched[w] = 1;
            }
        }
    }

    /// The threats' places and fates; a crossing, the leaker call and the last layer.
    fn see(&mut self, t: f64, f: &Facts, out: &mut Vec<Action>) {
        for (id, seen) in &f.threats {
            let id = *id;
            let Some(aim) = self.plan.aim_of(id) else { continue };
            let inside = match seen {
                Seen::Flying(p) => self.plan.inside(*p),
                _ => false,
            };
            let (layer, target_word, entry, down_m) = self
                .plan
                .wave_of(id)
                .map(|(w, _)| {
                    let entry = w.route.first().copied();
                    (w.layer.clone(), w.target_word.clone(), entry, w.down_m)
                })
                .unwrap_or_default();
            let (last_m, last_alt) = (self.plan.last_layer_m, self.plan.last_layer_alt_m);
            let Some(th) = self.threat(id) else { continue };
            if th.fate != Fate::Open {
                continue;
            }
            match seen {
                Seen::Flying(p) if th.allies => {
                    th.pos = Some(*p);
                    if !th.downed && entry.is_some_and(|e| flat(*p, e) >= down_m) {
                        th.downed = true;
                        out.push(Action::Down { id, by: ALLIES.into() });
                    }
                }
                Seen::Flying(p) => {
                    th.pos = Some(*p);
                    if th.kind != Kind::Ballistic && inside && !th.crossed {
                        th.crossed = true;
                    }
                    let near = match th.kind {
                        Kind::Ballistic => p.z - aim.z < last_alt,
                        _ => th.crossed && flat(*p, aim) < last_m,
                    };
                    if near && !th.downed {
                        th.downed = true;
                        out.push(Action::Down { id, by: layer });
                    }
                }
                Seen::Down(by) => th.fate = Fate::Down(by.clone()),
                Seen::Gone => {
                    th.fate = Fate::Hit;
                    if flat(aim, self.plan.home) < HOME_R {
                        self.tally.home_hits += 1;
                    }
                }
            }
            // Called once, when the radio is free (a crossing inside another call's gap waits for it).
            let free = t - self.last_call >= GAP_S;
            let th = self.threat(id).expect("found above");
            if th.crossed && !th.called_cross && th.fate == Fate::Open && free {
                th.called_cross = true;
                let (kind, p) = (th.kind, th.pos.unwrap_or(aim));
                self.last_call = t;
                let what = if kind == Kind::Cruise { "AWX_CROSSED_CRUISE" } else { "AWX_CROSSED_DRONE" };
                let [b, m] = bra(f.player, p);
                let args = vec![self.callsign.clone(), what.into(), b, m, target_word];
                out.push(Action::Say { template: "RAID_LEAKER", args });
            }
        }
    }

    /// The AWACS's calls once the flight is up: the picture, each group, the south group and the element, the
    /// ballistic warning and its end, picture clean.
    fn calls(&mut self, t: f64, up: f64, f: &Facts, out: &mut Vec<Action>) {
        let cs = self.callsign.clone();
        let groups: Vec<(usize, Vec3)> = (0..self.plan.waves.len())
            .filter(|&w| Kind::of(&self.plan.waves[w].unit) != Kind::Ballistic && !self.plan.waves[w].allies)
            .filter_map(|w| {
                let near = self.flying(w).into_iter().min_by(|a, b| flat(*a, f.player).total_cmp(&flat(*b, f.player)));
                near.map(|p| (w, p))
            })
            .collect();
        if !self.said_picture && t - up >= PICTURE_S && !groups.is_empty() {
            self.said_picture = true;
            let n = groups.iter().filter(|g| !self.plan.waves[g.0].south).count().clamp(1, 9);
            out.push(Action::Say { template: "AWX_PICTURE", args: vec![cs.clone(), format!("AWX_GROUPS{n}")] });
        }
        if self.said_picture {
            self.group_calls(t, f, &groups, out);
        }
        if !self.said_ballistic && t >= self.plan.ballistic_call_s && self.has_ballistic() {
            self.said_ballistic = true;
            out.push(Action::Say { template: "RAID_BALLISTIC", args: vec![] });
        }
        let ballistic_open = self.open(Some(Kind::Ballistic));
        if self.said_ballistic && !self.said_ballistic_over && self.all_launched(true) && !ballistic_open {
            self.said_ballistic_over = true;
            out.push(Action::Say { template: "RAID_BALLISTIC_OVER", args: vec![] });
        }
        let ballistic_done = self.said_ballistic_over || !self.has_ballistic();
        if !self.said_clean && self.all_launched(false) && !self.open(None) && ballistic_done {
            self.said_clean = true;
            out.push(Action::Say { template: "RAID_CLEAN_RTB", args: vec![cs] });
        }
    }

    /// The south group with the element, and each group's call in turn, once the picture is said.
    fn group_calls(&mut self, t: f64, f: &Facts, groups: &[(usize, Vec3)], out: &mut Vec<Action>) {
        let cs = self.callsign.clone();
        // The south group: the element is sent after it; back to the patrol when the player goes instead.
        for &(w, p) in groups {
            if self.plan.waves[w].south && !self.south_sent && t - self.last_call >= GAP_S {
                self.south_sent = true;
                self.called[w] = t;
                self.last_call = t;
                let [b, m] = bra(f.player, p);
                out.push(Action::Say { template: "RAID_SOUTH", args: vec![cs.clone(), b, m] });
                let at = self.plan.waves[w].route.get(1).copied().unwrap_or(p);
                out.push(Action::Element { at });
            }
            if self.plan.waves[w].south
                && self.south_sent
                && !self.south_back
                && let Some(e) = f.element
                && flat(f.player, p) < BACK_M
                && flat(f.player, p) < flat(e, p)
            {
                self.south_back = true;
                out.push(Action::Say { template: "RAID_BACK_TO_PATROL", args: vec![cs.clone()] });
                out.push(Action::Element { at: self.plan.station });
            }
        }
        // The groups: the one longest uncalled first, nearest the player.
        let due = groups.iter().filter(|(w, _)| !self.plan.waves[*w].south && t - self.called[*w] >= RECALL_S).min_by(
            |a, b| {
                self.called[a.0].total_cmp(&self.called[b.0]).then(flat(a.1, f.player).total_cmp(&flat(b.1, f.player)))
            },
        );
        if let Some(&(w, p)) = due
            && t - self.last_call >= GAP_S
        {
            self.called[w] = t;
            self.last_call = t;
            let wave = &self.plan.waves[w];
            let aim = wave.route.last().copied().unwrap_or(p);
            let heading = fctrl::bearing(p, aim) as f64;
            let [b, m] = bra(f.player, p);
            let [h, what] = wave.words.clone();
            let args = vec![cs.clone(), b, m, h, awacs::aspect(heading, p, f.player).into(), what];
            out.push(Action::Say { template: "RAID_GROUP", args });
        }
    }

    fn has_ballistic(&self) -> bool {
        self.plan.waves.iter().any(|w| Kind::of(&w.unit) == Kind::Ballistic)
    }

    /// Every wave launched (only the ballistic ones with `ballistic_only`).
    fn all_launched(&self, ballistic_only: bool) -> bool {
        self.plan.waves.iter().enumerate().all(|(w, wave)| {
            let b = Kind::of(&wave.unit) == Kind::Ballistic;
            (ballistic_only && !b) || if b { self.launched[w] >= wave.aims.len() } else { self.launched[w] > 0 }
        })
    }

    /// A threat (of `kind`, any with None) launched and not yet resolved.
    fn open(&self, kind: Option<Kind>) -> bool {
        self.tally.threats.iter().any(|t| {
            kind.is_none_or(|k| t.kind == k)
                && t.fate == Fate::Open
                && self.launched[(t.id / 100) as usize] > 0
                && (t.kind != Kind::Ballistic || (t.id % 100) < self.launched[(t.id / 100) as usize] as u32)
        })
    }

    /// The interception zones: the time in one, the call on entry and again while inside.
    fn zones(&mut self, t: f64, dt: f64, f: &Facts, out: &mut Vec<Action>) {
        let p = f.player;
        let z = self.plan.zones.iter().position(|z| {
            t >= z.from_s && t <= z.to_s && flat(p, z.centre) <= z.radius && p.z >= z.floor && !f.on_ground
        });
        if let Some(i) = z {
            if self.zone_in.is_some() {
                self.tally.zone_s += dt;
            }
            if self.zone_in != Some(i) || t - self.zone_said >= ZONE_AGAIN_S {
                self.zone_said = t;
                let word = self.plan.zones[i].word.clone();
                out.push(Action::Say { template: "RAID_ZONE", args: vec![self.callsign.clone(), word] });
            }
        }
        self.zone_in = z;
    }

    /// The end: what is still open resolved by numbers (see the module's head).
    fn finish(&mut self) {
        self.ended = true;
        for i in 0..self.tally.threats.len() {
            let id = self.tally.threats[i].id;
            let layer = self.plan.wave_of(id).map(|(w, _)| w.layer.clone()).unwrap_or_default();
            let th = &mut self.tally.threats[i];
            if th.fate == Fate::Open && th.allies {
                th.fate = Fate::Numbers(ALLIES.into());
            } else if th.fate == Fate::Open {
                if th.kind != Kind::Ballistic {
                    th.crossed = true;
                }
                th.fate = Fate::Numbers(layer);
            }
        }
    }

    /// The interception zone the jet is in as of the last step (the one its call names), None outside.
    pub fn zone(&self) -> Option<&Zone> {
        self.zone_in.map(|i| &self.plan.zones[i])
    }

    /// The mission's scripted end from outside (a test, the host's own end): the same resolution.
    pub fn end_now(&mut self) {
        if !self.ended {
            self.finish();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const KM: f64 = 1000.0;

    /// A small night: a drone wave from the east, a south wave, a ballistic missile; the border on x = 0.
    fn plan() -> Plan {
        let wave = |id: &str, at: f64, unit: &str, route: Vec<Vec3>, south: bool, layer: &str| Wave {
            id: id.into(),
            at_s: at,
            unit: unit.into(),
            count: 2,
            interval_s: 10.0,
            route,
            words: ["AWX_LOW".into(), "AWX_DRONES".into()],
            target_word: "AWX_FOR_NEVATIM".into(),
            south,
            layer: layer.into(),
            ..Wave::default()
        };
        let mut b = wave("3a", 210.0, "EMAD", vec![], false, "arrow3");
        b.aims = vec![Vec3::new(-50.0 * KM, 0.0, 400.0)];
        b.count = 1;
        Plan {
            station: Vec3::new(60.0 * KM, 20.0 * KM, 0.0),
            home: Vec3::new(-50.0 * KM, 0.0, 400.0),
            scramble: "AWX_PATROL_DEAD_SEA".into(),
            waves: vec![
                wave(
                    "1a",
                    0.0,
                    "SHAHED-136",
                    vec![Vec3::new(100.0 * KM, 0.0, 0.0), Vec3::new(-50.0 * KM, 0.0, 400.0)],
                    false,
                    "iron_dome",
                ),
                wave(
                    "S",
                    30.0,
                    "SHAHED-136",
                    vec![
                        Vec3::new(10.0 * KM, -100.0 * KM, 0.0),
                        Vec3::new(10.0 * KM, -50.0 * KM, 0.0),
                        Vec3::new(-40.0 * KM, -30.0 * KM, 0.0),
                    ],
                    true,
                    "iron_dome",
                ),
                b,
            ],
            border: vec![Vec3::new(0.0, 100.0 * KM, 0.0), Vec3::new(0.0, -100.0 * KM, 0.0)],
            zones: vec![Zone {
                system: "arrow".into(),
                word: "AWX_IN_ARROW_ZONE".into(),
                centre: Vec3::new(-50.0 * KM, 0.0, 0.0),
                radius: 20.0 * KM,
                floor: 0.0,
                from_s: 100.0,
                to_s: 400.0,
            }],
            ballistic_call_s: 200.0,
            last_layer_m: 5.0 * KM,
            last_layer_alt_m: 3.0 * KM,
        }
    }

    fn facts(now: f64, player: Vec3, threats: Vec<(u32, Seen)>) -> Facts {
        Facts { now, player, threats, ..Facts::default() }
    }

    fn says(a: &[Action], what: &str) -> bool {
        a.iter().any(|a| matches!(a, Action::Say { template, .. } if *template == what))
    }

    #[test]
    fn the_pilot_calls_airborne_once_and_on_patrol_at_the_station() {
        let mut r = Raid::new(plan(), "Alpha_r");
        let home = Vec3::new(-50.0 * KM, 0.0, 400.0);
        let a = r.step(&Facts { on_ground: true, ..facts(0.0, home, vec![]) });
        assert!(!says(&a, "RAID_AIRBORNE"), "on the runway");
        let a = r.step(&facts(30.0, home + Vec3::new(0.0, 0.0, 200.0), vec![]));
        assert!(says(&a, "RAID_AIRBORNE") && !says(&a, "RAID_ON_PATROL"), "{a:?}");
        assert!(!says(&r.step(&facts(40.0, Vec3::new(0.0, 0.0, 5000.0), vec![])), "RAID_AIRBORNE"), "once");
        let near = r.plan.station + Vec3::new(10.0 * KM, 0.0, 5500.0);
        let a = r.step(&facts(300.0, near, vec![]));
        assert!(a.contains(&Action::Say { template: "RAID_ON_PATROL", args: vec!["Alpha_P".into()] }), "{a:?}");
        assert!(!says(&r.step(&facts(400.0, near, vec![])), "RAID_ON_PATROL"), "once");
    }

    #[test]
    fn the_border_splits_inside_from_outside() {
        let mut p = plan();
        p.border = vec![Vec3::new(0.0, 10.0, 0.0), Vec3::new(-10.0, -10.0, 0.0)];
        assert!(p.inside(Vec3::new(-6.0, 0.0, 0.0)));
        assert!(!p.inside(Vec3::new(-4.0, 0.0, 0.0)));
        // Beyond the ends, the end's line.
        assert!(p.inside(Vec3::new(-11.0, -50.0, 0.0)));
        assert!(!p.inside(Vec3::new(1.0, 50.0, 0.0)));
    }

    #[test]
    fn a_cold_start_has_no_scramble_calls() {
        let mut r = Raid::new(Plan { scramble: String::new(), ..plan() }, "Alpha_r");
        let home = Vec3::new(-50.0 * KM, 0.0, 400.0);
        let mut said = r.step(&Facts { on_ground: true, ..facts(1000.0, home, vec![]) });
        said.extend(r.step(&Facts { on_ground: true, ..facts(1000.0 + SCRAMBLE_AGAIN_S + 1.0, home, vec![]) }));
        assert!(!says(&said, "RAID_SCRAMBLE") && !says(&said, "RAID_SCRAMBLE_AGAIN"), "{said:?}");
    }

    #[test]
    fn the_night_runs_from_the_scramble_to_the_debrief() {
        let mut r = Raid::new(plan(), "Alpha_r");
        let home = Vec3::new(-50.0 * KM, 0.0, 400.0);
        let a = r.step(&Facts { on_ground: true, ..facts(1000.0, home, vec![]) });
        assert_eq!(
            a[0],
            Action::Say {
                template: "RAID_SCRAMBLE",
                args: vec!["Alpha_r".into(), "AWX_PATROL_DEAD_SEA".into(), "BEARING070".into(), "MILES60".into()]
            }
        );
        assert!(a.contains(&Action::Salvo { wave: 0 }), "wave 1a at the start");
        // Airborne; the picture a minute later names the group from the east.
        let air = Vec3::new(0.0, 10.0 * KM, 5000.0);
        let east = |x: f64| {
            vec![(0, Seen::Flying(Vec3::new(x, 0.0, 300.0))), (1, Seen::Flying(Vec3::new(x + KM, 0.0, 300.0)))]
        };
        let a = r.step(&facts(1010.0, air, east(90.0 * KM)));
        assert!(a.contains(&Action::Say { template: "RAID_AIRBORNE", args: vec!["Alpha_P".into()] }), "{a:?}");
        assert!(!says(&a, "RAID_ON_PATROL"), "60 km from the station");
        let a = r.step(&facts(1031.0, air, east(85.0 * KM)));
        assert!(a.contains(&Action::Salvo { wave: 1 }), "the south wave at 30 s");
        let a = r.step(&facts(1075.0, air, east(80.0 * KM)));
        assert!(says(&a, "AWX_PICTURE") && says(&a, "RAID_GROUP"), "{a:?}");
        // The south group: the AWACS sends the element to its route's second point.
        let south = |y: f64| (100, Seen::Flying(Vec3::new(10.0 * KM, y, 300.0)));
        let mut seen = east(70.0 * KM);
        seen.push(south(-90.0 * KM));
        let a = r.step(&facts(1100.0, air, seen));
        assert!(a.contains(&Action::Element { at: Vec3::new(10.0 * KM, -50.0 * KM, 0.0) }), "{a:?}");
        // The player goes south himself, nearer than #3: the element back to the patrol.
        let me = Vec3::new(15.0 * KM, -70.0 * KM, 3000.0);
        let f = Facts {
            element: Some(Vec3::new(40.0 * KM, -20.0 * KM, 3000.0)),
            ..facts(1110.0, me, vec![south(-85.0 * KM)])
        };
        let a = r.step(&f);
        assert!(says(&a, "RAID_BACK_TO_PATROL") && a.contains(&Action::Element { at: r.plan.station }), "{a:?}");
        // One drone shot down by the player; the other crosses the border: the leaker call, then the last layer.
        let a = r.step(&facts(
            1130.0,
            air,
            vec![(0, Seen::Down("you".into())), (1, Seen::Flying(Vec3::new(-2.0 * KM, 0.0, 300.0)))],
        ));
        assert!(says(&a, "RAID_LEAKER"), "{a:?}");
        assert!(!a.iter().any(|a| matches!(a, Action::Down { .. })), "still far from its aim");
        let a = r.step(&facts(1135.0, air, vec![(1, Seen::Flying(Vec3::new(-46.0 * KM, 0.0, 300.0)))]));
        assert!(a.contains(&Action::Down { id: 1, by: "iron_dome".into() }), "{a:?}");
        let a = r.step(&facts(1136.0, air, vec![(1, Seen::Down("iron_dome".into()))]));
        assert!(!says(&a, "RAID_LEAKER"), "one call per leaker");
        // The ballistic warning, the missile, its last layer below 3 km, the end of the launches.
        let a = r.step(&facts(1121.0 + 100.0, air, vec![]));
        assert!(says(&a, "RAID_BALLISTIC") && a.contains(&Action::Ballistic { wave: 2, i: 0 }), "{a:?}");
        let a = r.step(&facts(1225.0, air, vec![(200, Seen::Flying(Vec3::new(-50.0 * KM, 0.0, 3000.0)))]));
        assert!(a.contains(&Action::Down { id: 200, by: "arrow3".into() }), "{a:?}");
        // The south drones down by the flight.
        let a = r.step(&facts(
            1230.0,
            air,
            vec![
                (200, Seen::Down("arrow3".into())),
                (100, Seen::Down("flight".into())),
                (101, Seen::Down("flight".into())),
            ],
        ));
        assert!(says(&a, "RAID_BALLISTIC_OVER") && says(&a, "RAID_CLEAN_RTB"), "{a:?}");
        // Into the Arrow zone on the way home: the call, the time counted.
        let a = r.step(&facts(1240.0, Vec3::new(-45.0 * KM, 0.0, 4000.0), vec![]));
        assert!(says(&a, "RAID_ZONE"));
        assert_eq!(r.zone().map(Zone::ded), Some("ARROW ZONE"), "the maps' and the DED's zone");
        r.step(&facts(1250.0, Vec3::new(-48.0 * KM, 0.0, 4000.0), vec![]));
        assert!((r.tally.zone_s - 10.0).abs() < 1e-9, "{}", r.tally.zone_s);
        // Landed and stopped: the end after STOP_S.
        let stop = |now| Facts { on_ground: true, stopped: true, ..facts(now, home, vec![]) };
        assert!(!r.step(&stop(1300.0)).contains(&Action::End));
        assert!(r.step(&stop(1300.0 + STOP_S)).contains(&Action::End));
        assert_eq!(r.tally.passed(), 1, "the one that crossed");
        assert_eq!(r.tally.home_hits, 0);
        assert!(r.step(&stop(1400.0)).is_empty(), "nothing after the end");
    }

    #[test]
    fn an_early_end_passes_whatever_is_still_to_come() {
        let mut r = Raid::new(plan(), "Alpha_r");
        r.step(&Facts { on_ground: true, ..facts(0.0, Vec3::ZERO, vec![]) });
        r.step(&Facts { lost: true, ..facts(5.0, Vec3::ZERO, vec![]) });
        assert!(r.step(&Facts { lost: true, ..facts(5.0 + LOST_S, Vec3::ZERO, vec![]) }).contains(&Action::End));
        assert!(r.tally.lost);
        assert_eq!(r.tally.passed(), 4, "both waves of drones");
        let b = r.tally.threats.iter().find(|t| t.kind == Kind::Ballistic).unwrap();
        assert_eq!(b.fate, Fate::Numbers("arrow3".into()));
    }

    #[test]
    fn a_ballistic_missile_reaching_the_ground_is_a_hit_on_the_base() {
        let mut r = Raid::new(plan(), "Alpha_r");
        r.step(&facts(0.0, Vec3::ZERO, vec![]));
        r.step(&facts(220.0, Vec3::ZERO, vec![(200, Seen::Gone)]));
        assert_eq!(r.tally.home_hits, 1);
    }

    #[test]
    fn an_allies_wave_is_theirs() {
        let mut p = plan();
        p.waves.push(Wave {
            id: "A".into(),
            unit: "SHAHED-136".into(),
            count: 5,
            live: 2,
            down_m: 30.0 * KM,
            route: vec![Vec3::new(100.0 * KM, 30.0 * KM, 0.0), Vec3::new(-50.0 * KM, 0.0, 400.0)],
            allies: true,
            ..Wave::default()
        });
        let mut r = Raid::new(p, "Kidon_r");
        let of = |r: &Raid| r.tally.threats.iter().filter(|t| t.allies).map(|t| t.fate.clone()).collect::<Vec<_>>();
        assert_eq!(of(&r).iter().filter(|f| **f == Fate::Numbers(ALLIES.into())).count(), 3, "three by numbers");
        let air = Vec3::new(60.0 * KM, 20.0 * KM, 6000.0);
        let a = r.step(&Facts {
            on_ground: false,
            ..facts(0.0, air, vec![(300, Seen::Flying(Vec3::new(80.0 * KM, 30.0 * KM, 300.0)))])
        });
        assert!(a.contains(&Action::Salvo { wave: 3 }), "{a:?}");
        assert!(!a.iter().any(|a| matches!(a, Action::Down { id: 300, .. })), "20 km in: still flying");
        let a = r.step(&facts(400.0, air, vec![(300, Seen::Flying(Vec3::new(69.0 * KM, 30.0 * KM, 300.0)))]));
        assert!(a.contains(&Action::Down { id: 300, by: ALLIES.into() }), "{a:?}");
        // Over the border alive: not the player's sector.
        r.step(&facts(500.0, air, vec![(301, Seen::Flying(Vec3::new(-KM, 0.0, 300.0)))]));
        assert_eq!(r.tally.passed(), 0);
        r.end_now();
        assert_eq!(of(&r).iter().filter(|f| **f == Fate::Numbers(ALLIES.into())).count(), 5, "{:?}", of(&r));
        assert!(!a.iter().any(|a| matches!(a, Action::Say { template: "RAID_LEAKER", .. })));
    }

    #[test]
    fn a_ballistic_waves_share_out_of_sight_is_by_numbers() {
        let mut p = plan();
        p.waves[2].count = 3;
        p.waves.push(Wave { id: "A".into(), unit: "EMAD".into(), count: 2, allies: true, ..Wave::default() });
        let r = Raid::new(p, "Kidon_r");
        let fates: Vec<Fate> =
            r.tally.threats.iter().filter(|t| t.kind == Kind::Ballistic).map(|t| t.fate.clone()).collect();
        let arrow = Fate::Numbers("arrow3".into());
        assert_eq!(
            fates,
            vec![Fate::Open, arrow.clone(), arrow, Fate::Numbers(ALLIES.into()), Fate::Numbers(ALLIES.into())]
        );
    }
}
