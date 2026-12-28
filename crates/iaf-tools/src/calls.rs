//! The instructor's calls in flight (modern-iaf/docs/training.md §17, §18.2.3): each lesson's calls in
//! order, from its content in the phase's lesson file (training.md §16, `course::Lesson::content`). A call fires when
//! the call before it has fired and the flight's state passes its tests (§16.3); a call is any number of lines, and
//! any number of calls may fire on one step. The voices step (`sim_voices`) says each line into its clip, the flight
//! (`IafCalls`) plays them.

use crate::course::{self, Kind};
use crate::sim_bases::{Base, Runway};
use crate::training::{IDLE_RPM, PARKED_M, angle};
use anyhow::{Context, Result, bail, ensure};
use serde_json::Value;

/// Stopped, kt (inferred: below brake creep).
pub(crate) const STOPPED_KT: f64 = 3.0;
/// The initial point: on the runway's extended centreline 2 to 6 NM out, within 1.5 km of it, on the runway's heading
/// within 30° (inferred: the overhead pattern's initial lies 3 to 5 NM out).
pub(crate) const INITIAL_M: [f64; 2] = [3_704.0, 11_112.0];
pub(crate) const INITIAL_CROSS_M: f64 = 1_500.0;
/// On a leg's heading (deg; inferred).
pub(crate) const LEG_DEG: f64 = 30.0;
/// Over the runway (the break): within this of its centreline, m (inferred).
const OVER_RUNWAY_M: f64 = 500.0;
/// The downwind leg: this far abeam the runway, m (inferred: about 1 NM, A137's pattern).
const DOWNWIND_M: [f64; 2] = [500.0, 4_000.0];
/// The final: up to 6 km out, within 150 m of the centreline, on its heading within 10°, wings within 10° of level
/// (inferred).
pub(crate) const FINAL_M: f64 = 6_000.0;
pub(crate) const FINAL_CROSS_M: f64 = 150.0;
pub(crate) const FINAL_DEG: f64 = 10.0;
const LEVEL_DEG: f64 = 10.0;
/// The touchdown zone: the first 3,000 ft of the runway, below 300 ft over it (FAA's touchdown zone).
const TDZ_M: f64 = 914.4;
const LOW_FT: f64 = 300.0;
/// Climbing out: above 300 ft and climbing at 300 ft/min or more (inferred).
const CLIMB_FPM: f64 = 300.0;
/// Slowed on the runway: at most this, kt (inferred: taxi speed plus a margin).
const SLOWED_KT: f64 = 40.0;
/// The engine turns: 1 % RPM, which the F-15s' JFS reaches about 3 s before ENGINE_TURNING_RPM (training.rs).
const STARTING_RPM: f64 = 1.0;
/// At a steerpoint: within 1 NM of it, m (inferred: the HUD's steering turns the jet to the next leg about there).
const STEER_M: f64 = 1_852.0;

/// A test of the flight's state a call waits for (training.md §16.3; its names in `Test::of`).
#[derive(Debug, Clone, PartialEq)]
pub enum Test {
    /// Always: the lesson's start.
    Start,
    /// The engine at idle or above.
    Idle,
    /// The INS aligned.
    Aligned,
    /// On the ground, stopped at the runway's holding point.
    HoldPoint,
    /// On the ground, stopped on the runway in use, lined up on it.
    LinedUp,
    /// In the air at the initial point.
    Initial,
    /// In the air over the runway.
    OverRunway,
    /// In the air on the downwind leg, on the circuit's side (data/circuits.json).
    Downwind,
    /// In the air abeam the threshold or past it on the circuit's side: the final turn's start.
    FinalTurn,
    /// In the air on final, wings level.
    Final,
    /// Low over the touchdown zone (in the air or on the ground).
    TouchdownZone,
    /// In the air past the threshold, climbing.
    ClimbOut,
    /// On the ground on the runway, slowed to taxi speed.
    Slowed,
    /// On the ground, stopped at the spot the flight started from.
    Parked,
    /// On the ground, moving.
    Rolling,
    /// The start-up begun: the main power on, or the engine turning (an F-15's JFS turns it with the generators off),
    /// from STARTING_RPM, before the clearance rule (training.rs ENGINE_TURNING_RPM).
    Starting,
    /// The engine stopped.
    EngineOff,
    /// No electrical power: the jet dark.
    PowerOff,
    /// The checklist card's item ticked (training.md §12).
    Item(String),
    /// The tower's clearance given for `startup`, `taxi` or `takeoff` (§3.3).
    Cleared(String),
    /// The pilot made the radio call (§8); a flight command is `<command>:<addressee>`.
    Called(String),
    /// The failure is on (training.md §15): the engine fire while it burns, any other once started.
    Failure(String),
    /// In the air at least this far above the field, ft.
    Alt(f64),
    /// In the air at an angle of attack of at least this, deg.
    Aoa(f64),
    /// In the air at a load factor of at least this, g.
    G(f64),
    /// In the air.
    Airborne,
    /// The player, a wingman, in its slot (§16.8: `iaf_ai::Flight::facts`).
    InSlot,
    /// Every other live jet of the flight in position.
    FlightJoined,
    /// Every live jet of the flight down after its flight.
    FlightLanded,
    /// The AI lead gave the order (`iaf_ai::LEAD_CALLS` without "lead_").
    LeadOrder(String),
    /// The tanker's event for the player's jet came (`course::TANKER_EVENTS`, training.md §16.3).
    Tanker(String),
    /// In the air within STEER_M of the route's steerpoint (1 the first).
    Steerpoint(usize),
    /// The lesson's aggressor round has started (training.md §16.11).
    FightOn,
    /// The round's last engagement has ended.
    FightDone,
    /// The player has shot down at least this many: drones, and the aggressor by simulated shots.
    Kills(u32),
}

impl Test {
    pub(crate) fn of(s: &str) -> Result<Test> {
        Ok(match s {
            "start" => Test::Start,
            "idle" => Test::Idle,
            "aligned" => Test::Aligned,
            "hold_point" => Test::HoldPoint,
            "lined_up" => Test::LinedUp,
            "initial" => Test::Initial,
            "over_runway" => Test::OverRunway,
            "downwind" => Test::Downwind,
            "final_turn" => Test::FinalTurn,
            "final" => Test::Final,
            "touchdown_zone" => Test::TouchdownZone,
            "climb_out" => Test::ClimbOut,
            "slowed" => Test::Slowed,
            "parked" => Test::Parked,
            "rolling" => Test::Rolling,
            "starting" => Test::Starting,
            "engine_off" => Test::EngineOff,
            "power_off" => Test::PowerOff,
            "airborne" => Test::Airborne,
            "in_slot" => Test::InSlot,
            "flight_joined" => Test::FlightJoined,
            "flight_landed" => Test::FlightLanded,
            "fight_on" => Test::FightOn,
            "fight_done" => Test::FightDone,
            t => match t.split_once(':') {
                Some(("item", a)) if !a.is_empty() => Test::Item(a.into()),
                Some(("cleared", a)) if ["startup", "taxi", "takeoff"].contains(&a) => Test::Cleared(a.into()),
                Some(("called", a)) if !a.is_empty() => Test::Called(a.into()),
                Some(("failure", a)) if !a.is_empty() => Test::Failure(a.into()),
                Some((k @ ("alt" | "aoa" | "g"), a)) if a.parse::<f64>().is_ok() => {
                    let v = a.parse::<f64>().unwrap_or(0.0);
                    match k {
                        "alt" => Test::Alt(v),
                        "aoa" => Test::Aoa(v),
                        _ => Test::G(v),
                    }
                }
                Some(("lead_order", a)) if !a.is_empty() => Test::LeadOrder(a.into()),
                Some(("tanker", a)) if course::TANKER_EVENTS.contains(&a) => Test::Tanker(a.into()),
                Some(("steerpoint", a)) if a.parse::<usize>().is_ok_and(|n| n > 0) => {
                    Test::Steerpoint(a.parse().unwrap_or(1))
                }
                Some(("kills", a)) if a.parse::<u32>().is_ok() => Test::Kills(a.parse()?),
                _ => bail!("calls: \"{t}\" is no test"),
            },
        })
    }
}

#[derive(Debug, Clone)]
pub struct Call {
    pub id: String,
    pub when: Vec<Test>,
    /// Its tests must first fail after the call before it fired.
    pub new: bool,
    /// A start-up call: left out once the pilot has passed phase 1.
    pub startup: bool,
    /// Out of the order: said each time its tests come to hold (they must fail first), until this test has held once.
    pub before: Option<Test>,
    /// The jets it is said in.
    pub jets: Vec<String>,
    /// Its lines, each {en, he}.
    pub lines: Vec<Value>,
}

impl Call {
    /// A call of a lesson file (training.md §16.1, checked by `course`): `jets` none, every jet of the course.
    fn of(v: &Value) -> Result<Call> {
        let strings = |v: &Value| -> Vec<String> {
            v.as_array().into_iter().flatten().filter_map(|s| s.as_str().map(String::from)).collect()
        };
        let id = v["id"].as_str().context("calls: a call without \"id\"")?;
        let when = strings(&v["when"]).iter().map(|t| Test::of(t)).collect::<Result<Vec<_>>>()?;
        let jets =
            if v["jets"].is_array() { strings(&v["jets"]) } else { course::course().jets.keys().cloned().collect() };
        Ok(Call {
            id: id.into(),
            when,
            new: v["new"] == true,
            startup: v["startup"] == true,
            before: v["before"].as_str().map(Test::of).transpose()?,
            jets,
            lines: v["lines"].as_array().cloned().unwrap_or_default(),
        })
    }
}

impl Call {
    /// Said in jet `jet`: none in a check ride, a start-up call not once the pilot passed phase 1 (`startup_known`).
    fn said_in(&self, jet: &str, check: bool, startup_known: bool) -> bool {
        !check && self.jets.iter().any(|j| j == jet) && !(self.startup && startup_known)
    }
}

/// Every lesson's calls: (lesson key, its calls), the lessons with content; each call's jets those the lesson has a
/// mission for.
pub fn all() -> Result<Vec<(String, Vec<Call>)>> {
    let c = course::course();
    let mut out = vec![];
    for (pi, p) in c.phases.iter().enumerate() {
        for (li, l) in p.lessons.iter().enumerate() {
            let mut calls =
                l.content["calls"].as_array().into_iter().flatten().map(Call::of).collect::<Result<Vec<_>>>()?;
            // Said only in the jets that fly the lesson (a jet's course is built phase by phase: the F-15I's phases 1
            // and 2), so the voices step makes no clip of a lesson a jet has no mission for.
            for call in &mut calls {
                call.jets.retain(|j| l.missions.contains_key(j));
            }
            if !calls.is_empty() {
                out.push((c.key(pi, li), calls));
            }
        }
    }
    Ok(out)
}

/// The runway end `d` ("25R", "07L") as said ("two five right", "seven left"), shown in English ("25 right") and in
/// Hebrew ("25 ימין", "07 שמאל"), and said in Hebrew ("שתיים חמש ימין", "אפס שבע שמאל": the tower's digit words); in
/// Hebrew a leading zero is shown and said as [`RUNWAY_ZERO_HE`] sets: the tower's way (modern-iaf/docs/sound.md §3,
/// §3.1).
pub fn runway_words(d: &str) -> [String; 4] {
    const DIGITS: [&str; 10] = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"];
    const DIGITS_HE: [&str; 10] = ["אפס", "אחת", "שתיים", "שלוש", "ארבע", "חמש", "שש", "שבע", "שמונה", "תשע"];
    let digits: String = d.chars().take_while(char::is_ascii_digit).collect();
    let n = digits.trim_start_matches('0');
    let letter = &d[digits.len()..];
    let [en, he] = match letter {
        "L" => [" left", " שמאל"],
        "R" => [" right", " ימין"],
        "C" => [" centre", " מרכז"],
        _ => ["", ""],
    };
    let said = |t: &[&str; 10], n: &str| n.bytes().map(|b| t[(b - b'0') as usize]).collect::<Vec<_>>().join(" ");
    let n_he = if RUNWAY_ZERO_HE { digits.as_str() } else { n };
    [
        format!("{}{en}", said(&DIGITS, n)),
        format!("{n}{en}"),
        format!("{n_he}{he}"),
        format!("{}{he}", said(&DIGITS_HE, n_he)),
    ]
}

/// The instructor says and shows a runway's leading zero in Hebrew ("אפס שבע שמאל", "07 שמאל", as the tower's "אפס
/// שבע"; the user, 3 December 2026: "with I think", "the caption should say 07 שמאל").
pub const RUNWAY_ZERO_HE: bool = true;

/// Line `l`'s Hebrew for a pilot of gender `female` (the Pilot screen's voice, training.md §17.3): its `he_f` for a
/// woman where the line has one, else its `he` (a man's, or a line said the same to both).
pub fn line_he(l: &Value, female: bool) -> &str {
    l["he_f"].as_str().filter(|_| female).or(l["he"].as_str()).unwrap_or("")
}

/// A lesson text's words for the traffic circuit's side (`right`: right-hand), in Hebrew with `he`: `{turn}` the way
/// the break and the circuit's turns go ("left", "שמאלה"), `{circuit}` the circuit itself ("left-hand", "שמאלית").
pub fn pattern_words(right: bool, he: bool) -> [&'static str; 2] {
    match (right, he) {
        (false, false) => ["left", "left-hand"],
        (true, false) => ["right", "right-hand"],
        (false, true) => ["שמאלה", "שמאלית"],
        (true, true) => ["ימינה", "ימנית"],
    }
}

/// The clip of line `n` of call `call` of lesson `key` for runway end `rwy` (a line with {rwy}, else None), through
/// the radio (`radio`: the F-35I's instructor in a second jet) or the intercom.
pub fn file(key: &str, call: &str, n: usize, rwy: Option<&str>, radio: bool) -> String {
    let r = rwy.map_or(String::new(), |r| format!("_{}", r.to_lowercase()));
    format!("ins{}_{}_{call}_{n}{r}.ogg", if radio { "r" } else { "" }, key.replace('.', "_"))
}

/// The instructor of jet `jet` talks on the radio (a second jet, `lead`), not the intercom (`back_seat`).
fn on_radio(jet: &str) -> bool {
    course::course().jets.get(jet).is_some_and(|j| j["instructor"] == "lead")
}

/// One clip the voices step says: its file, the words said in English and in Hebrew (the line's `he`, its runway
/// said; `iaf-sim voices --he` reads its English terms, sim.rs `instructor_he`), to a woman where the line says it
/// otherwise (`he_f`, its clip under `f/`), and whether it goes through the radio chain (else the helmet's, the
/// intercom).
pub struct Clip {
    pub file: String,
    pub say: String,
    pub say_he: String,
    pub say_he_f: Option<String>,
    pub radio: bool,
}

/// Every clip of every lesson's calls: each line in each jet's chain, a line with {rwy} once per runway end of the
/// jet's home base (`bases`: the airbase files).
pub fn clips(bases: &[Base]) -> Result<Vec<Clip>> {
    let c = course::course();
    let mut out: Vec<Clip> = vec![];
    for (key, calls) in all()? {
        for call in &calls {
            for jet in &call.jets {
                let name = c.jets[jet]["base"].as_str().unwrap_or("");
                let base = crate::sim_bases::by_name(bases, name).with_context(|| format!("calls: no base {name}"))?;
                let ends: Vec<&str> =
                    base.runways.iter().flat_map(|r| r.designators.iter().map(|d| d.as_str())).collect();
                for (n, l) in call.lines.iter().enumerate() {
                    let (en, he) = (l["en"].as_str().unwrap_or(""), l["he"].as_str().unwrap_or(""));
                    let he_f = l["he_f"].as_str();
                    ensure!(
                        en.contains("{rwy}") == he.contains("{rwy}")
                            && he_f.is_none_or(|f| f.contains("{rwy}") == he.contains("{rwy}")),
                        "calls: {key} {}: {{rwy}} in one language only",
                        call.id
                    );
                    let rwys: Vec<Option<&str>> =
                        if en.contains("{rwy}") { ends.iter().map(|e| Some(*e)).collect() } else { vec![None] };
                    for r in rwys {
                        let f = file(&key, &call.id, n, r, on_radio(jet));
                        if out.iter().all(|x| x.file != f) {
                            let w = r.map(runway_words);
                            let say = w.as_ref().map_or(en.to_string(), |w| en.replace("{rwy}", &w[0]));
                            let said_he = |h: &str| w.as_ref().map_or(h.to_string(), |w| h.replace("{rwy}", &w[3]));
                            let (say_he, say_he_f) = (said_he(he), he_f.map(said_he));
                            out.push(Clip { file: f, say, say_he, say_he_f, radio: on_radio(jet) });
                        }
                    }
                }
            }
        }
    }
    Ok(out)
}

/// One frame of the flight for the calls.
#[derive(Debug, Clone, Default)]
pub struct Now {
    pub on_ground: bool,
    /// The jet's centre in the engine frame, m.
    pub x: f64,
    pub y: f64,
    /// Altitude above sea level, ft.
    pub alt_ft: f64,
    pub speed_kt: f64,
    /// The engine frame's heading and the bank, deg.
    pub heading: f64,
    pub roll: f64,
    pub vs_fpm: f64,
    pub rpm: f64,
    pub ins_aligned: bool,
    pub engine_on: bool,
    /// Electrical power: 0 none, 1 the battery, 2 the displays up (`IafFlight` state's `power`).
    pub power: i64,
    /// The checklist card's items ticked, by id.
    pub items: Vec<String>,
    /// The tower's clearances so far.
    pub cleared: crate::training::Cleared,
    /// The radio calls the pilot made, by id; a flight command `<command>:<addressee>`.
    pub called: Vec<String>,
    /// The angle of attack (deg) and the load factor (g).
    pub aoa: f64,
    pub g: f64,
    /// The failures on (training.md §15; the engine fire while it burns), by id.
    pub failures: Vec<String>,
    /// The player's flight (`IafAi.facts`, §16.8): the player in its slot, every other jet in position, every jet
    /// down; the AI lead's orders given.
    pub in_slot: bool,
    pub flight_joined: bool,
    pub flight_landed: bool,
    pub lead_orders: Vec<String>,
    /// The tanker's events for the player's jet so far (`course::TANKER_EVENTS`).
    pub tanker: Vec<String>,
    /// The route's steerpoints in the engine frame, m, the first first.
    pub route: Vec<[f64; 2]>,
    /// The lesson's aggressor round: 0 none yet, 1 on, 2 over (training.md §16.11).
    pub fight: i64,
    /// The player's kills so far: drones, and the aggressor by simulated shots.
    pub kills: i64,
}

/// A line said: its call, its clip, its English and Hebrew subtitles (the Hebrew to a man and to a woman, the same
/// where the line does not change, [`line_he`]).
#[derive(Debug, Clone, PartialEq)]
pub struct Said {
    pub call: String,
    pub file: String,
    pub en: String,
    pub he: String,
    pub he_f: String,
}

/// A lesson's calls in one flight.
pub struct Calls {
    key: String,
    calls: Vec<Call>,
    /// The calls out of the order (`Call::before`), each with its tests failed since it was last said.
    asides: Vec<(Call, bool)>,
    radio: bool,
    runway: Runway,
    /// The runway end in use (its index in `runway`).
    end: usize,
    /// The base's elevation, ft.
    elevation_ft: f64,
    /// Where the jet first stood on the ground.
    spot: Option<[f64; 2]>,
    next: usize,
    /// A `new` call's tests failed since the call before it fired.
    armed: bool,
}

impl Calls {
    /// The calls of lesson `key` in jet `jet` at `base`, from runway end `rwy` ("" the base's main end); none in a
    /// check ride or a lesson without calls, and no start-up call once `startup_known` (the pilot passed phase 1).
    pub fn open(key: &str, jet: &str, base: &Base, rwy: &str, startup_known: bool) -> Result<Calls> {
        let c = course::course();
        let (p, l) = c.find(key).with_context(|| format!("calls: {key} is no lesson"))?;
        let check = c.phases[p].lessons[l].kind == Kind::Check;
        let content = &c.phases[p].lessons[l].content["calls"];
        let calls = content.as_array().into_iter().flatten().map(Call::of).collect::<Result<Vec<_>>>()?;
        let said = calls.into_iter().filter(|x| x.said_in(jet, check, startup_known));
        let (calls, asides): (Vec<Call>, Vec<Call>) = said.partition(|x| x.before.is_none());
        let (ri, end) = if rwy.is_empty() { Some(base.main) } else { base.end(rwy) }
            .with_context(|| format!("calls: {} has no runway {rwy}", base.name_en))?;
        Ok(Calls {
            key: key.into(),
            calls,
            asides: asides.into_iter().map(|c| (c, false)).collect(),
            radio: on_radio(jet),
            runway: base.runways[ri].clone(),
            end,
            elevation_ft: base.elevation * 3.28084,
            spot: None,
            next: 0,
            armed: false,
        })
    }

    /// The runway end in use.
    pub fn runway(&self) -> &str {
        &self.runway.designators[self.end]
    }

    /// The engine-frame point `along` m from the threshold of the runway in use and `right` m to its right, the
    /// base's elevation (ft) and the runway's heading (deg): where a scripted flight puts the jet.
    pub fn place(&self, along: f64, right: f64) -> ([f64; 2], f64, f64) {
        let (e, d) = (self.runway.ends[self.end], self.runway.dir(self.end));
        let p = [e[0] + d[0] * along + d[1] * right, e[1] + d[1] * along - d[0] * right];
        (p, self.elevation_ft, self.runway.heading(self.end))
    }

    /// The calls left to say, by id.
    pub fn left(&self) -> Vec<&str> {
        self.calls[self.next.min(self.calls.len())..].iter().map(|c| c.id.as_str()).collect()
    }

    fn holds(&self, t: &Test, s: &Now) -> bool {
        let r = &self.runway;
        let k = self.end;
        let (e, d) = (r.ends[k], r.dir(k));
        let (dx, dy) = (s.x - e[0], s.y - e[1]);
        let along = dx * d[0] + dy * d[1];
        let right = dx * d[1] - dy * d[0];
        let cross = right.abs();
        // How far out on the circuit's side (data/circuits.json): the downwind and the final turn lie there.
        let out = if r.right[k] { right } else { -right };
        let off = angle(r.heading(k), s.heading).abs();
        let air = !s.on_ground;
        let agl = s.alt_ft - self.elevation_ft;
        let stopped = s.speed_kt < STOPPED_KT;
        let on_runway = cross <= r.width / 2.0 && (0.0..=r.length()).contains(&along);
        // On the runway past the holding point, HOLDING_POINT_MARGIN_M short of the lineup point at most (training.rs
        // `clearance`'s rule: Nevatim's holding point lies on the centreline, 86 m short of its lineup point).
        let l = r.lineup(k);
        let entered =
            on_runway && along >= (l[0] - e[0]) * d[0] + (l[1] - e[1]) * d[1] - crate::training::HOLDING_POINT_MARGIN_M;
        match t {
            Test::Start => true,
            Test::Idle => s.rpm >= IDLE_RPM,
            Test::Aligned => s.ins_aligned,
            Test::HoldPoint => {
                let near = (s.x - l[0]).hypot(s.y - l[1])
                    <= crate::training::HOLDING_POINT_M + crate::training::HOLDING_POINT_MARGIN_M;
                s.on_ground && stopped && near && !entered
            }
            Test::LinedUp => {
                s.on_ground && stopped && entered && along < r.length() / 2.0 && off <= crate::training::LINED_UP_DEG
            }
            Test::Initial => {
                air && (-INITIAL_M[1]..=-INITIAL_M[0]).contains(&along) && cross <= INITIAL_CROSS_M && off <= LEG_DEG
            }
            Test::OverRunway => air && (0.0..=r.length()).contains(&along) && cross <= OVER_RUNWAY_M,
            Test::Downwind => air && 180.0 - off <= LEG_DEG && (DOWNWIND_M[0]..=DOWNWIND_M[1]).contains(&out),
            Test::FinalTurn => air && along <= 0.0 && (DOWNWIND_M[0]..=DOWNWIND_M[1]).contains(&out),
            Test::Final => {
                air && (-FINAL_M..=0.0).contains(&along)
                    && cross <= FINAL_CROSS_M
                    && off <= FINAL_DEG
                    && s.roll.abs() <= LEVEL_DEG
            }
            Test::TouchdownZone => (0.0..=TDZ_M).contains(&along) && cross <= OVER_RUNWAY_M && agl <= LOW_FT,
            Test::ClimbOut => air && along > 0.0 && agl > LOW_FT && s.vs_fpm >= CLIMB_FPM,
            Test::Slowed => s.on_ground && on_runway && s.speed_kt <= SLOWED_KT,
            Test::Parked => {
                s.on_ground && stopped && self.spot.is_some_and(|p| (s.x - p[0]).hypot(s.y - p[1]) <= PARKED_M)
            }
            Test::Rolling => s.on_ground && !stopped,
            Test::Starting => s.rpm >= STARTING_RPM || s.items.iter().any(|i| i == "main_power"),
            Test::EngineOff => !s.engine_on,
            Test::PowerOff => s.power == 0,
            Test::Item(id) => s.items.contains(id),
            Test::Cleared(k) => match k.as_str() {
                "startup" => s.cleared.start,
                "taxi" => s.cleared.taxi,
                _ => s.cleared.takeoff,
            },
            Test::Called(id) => s.called.contains(id),
            Test::Failure(id) => s.failures.contains(id),
            Test::Alt(ft) => air && agl >= *ft,
            Test::Aoa(deg) => air && s.aoa >= *deg,
            Test::G(g) => air && s.g >= *g,
            Test::Airborne => air,
            Test::InSlot => s.in_slot,
            Test::FlightJoined => s.flight_joined,
            Test::FlightLanded => s.flight_landed,
            Test::LeadOrder(o) => s.lead_orders.contains(o),
            Test::Tanker(e) => s.tanker.contains(e),
            Test::Steerpoint(n) => air && s.route.get(n - 1).is_some_and(|p| (s.x - p[0]).hypot(s.y - p[1]) <= STEER_M),
            Test::FightOn => s.fight >= 1,
            Test::FightDone => s.fight >= 2,
            Test::Kills(n) => s.kills >= i64::from(*n),
        }
    }

    /// Call `c`'s lines as said.
    fn lines(&self, c: &Call) -> Vec<Said> {
        let rwy = self.runway();
        let w = runway_words(rwy);
        let said = |(n, l): (usize, &Value)| {
            let (en, he) = (l["en"].as_str().unwrap_or(""), l["he"].as_str().unwrap_or(""));
            Said {
                call: c.id.clone(),
                file: file(&self.key, &c.id, n, en.contains("{rwy}").then_some(rwy), self.radio),
                en: en.replace("{rwy}", &w[1]),
                he: he.replace("{rwy}", &w[2]),
                he_f: line_he(l, true).replace("{rwy}", &w[2]),
            }
        };
        c.lines.iter().enumerate().map(said).collect()
    }

    /// The lines to say now: those of every call whose turn came and whose tests hold, in order, then the calls out
    /// of the order.
    pub fn tick(&mut self, s: &Now) -> Vec<Said> {
        if s.on_ground && self.spot.is_none() {
            self.spot = Some([s.x, s.y]);
        }
        let mut out = vec![];
        while let Some(c) = self.calls.get(self.next) {
            let ok = c.when.iter().all(|t| self.holds(t, s));
            if c.new && !self.armed {
                self.armed = !ok;
                break;
            }
            if !ok {
                break;
            }
            out.extend(self.lines(c));
            self.next += 1;
            self.armed = false;
        }
        let mut asides = std::mem::take(&mut self.asides);
        asides.retain(|(c, _)| !c.before.as_ref().is_some_and(|t| self.holds(t, s)));
        for (c, armed) in &mut asides {
            let ok = c.when.iter().all(|t| self.holds(t, s));
            if ok && *armed {
                out.extend(self.lines(c));
            }
            *armed = !ok;
        }
        self.asides = asides;
        out
    }
}

// --- The WSO ------------------------------------------------------------------------------------------------------

/// The WSO's first contact waits for the radar to have shown none for this long, s (inferred: one call a fight, not
/// one a track).
pub const WSO_CONTACT_QUIET_S: f64 = 20.0;
/// A spike or a mud call again after this, s (inferred).
pub const WSO_LOCK_AGAIN_S: f64 = 5.0;
/// The bomb-timing calls: the seconds to release each is said at (inferred, after the F-15E crews' count).
pub const WSO_TIMES: [(f64, &str); 2] = [(30.0, "WSO_30S"), (10.0, "WSO_10S")];
/// "Bombs away" again only after this, s: a ripple's stores are one release (inferred).
pub const WSO_AWAY_AGAIN_S: f64 = 3.0;
/// A timing call is said only within this of its time, s: later it would be wrong.
const WSO_LATE_S: f64 = 2.0;

/// What the WSO sees this frame (modern-iaf/docs/research/f15i.md §3.3): each list (id, bearing off the nose in
/// degrees, right +).
#[derive(Debug, Clone, Default)]
pub struct WsoNow {
    pub now: f64,
    /// The radar's contacts.
    pub contacts: Vec<(i64, f64)>,
    /// The threat display's air radars locking the jet, and the ground ones.
    pub spikes: Vec<(i64, f64)>,
    pub muds: Vec<(i64, f64)>,
    /// The missiles launched at the jet (the MAW's, the RWR's launch).
    pub missiles: Vec<(i64, f64)>,
    /// Seconds to the release point or into the GPS bomb's range (None: no solution).
    pub to_release: Option<f64>,
    /// The GPS bomb's aim in range.
    pub in_range: bool,
    /// An air-to-ground store left the jet since the last frame.
    pub released: bool,
}

/// One WSO call: its template (`WSO_CALL` with one particle, `WSO_CALL2`, `WSO_CALL3`) and particles; `urgent` (a
/// missile: ahead of the calls waiting), `timely` (a bomb-timing call: dropped when it cannot be said at once).
#[derive(Debug, Clone, PartialEq)]
pub struct WsoCall {
    pub template: &'static str,
    pub keys: Vec<String>,
    pub urgent: bool,
    pub timely: bool,
}

/// The WSO's voice in the F-15I (f15i.md §3.3): the radar's first contact, a lock or a missile from the threat
/// warning and the bomb timing, each said once as it comes up. No actions of its own.
#[derive(Debug, Clone, Default)]
pub struct Wso {
    seen: [Vec<i64>; 3],
    lock_at: [Option<f64>; 2],
    /// The radar shows a contact; when its last one went.
    contact_on: bool,
    contact_gone: Option<f64>,
    last_ttr: Option<f64>,
    in_range: bool,
    away_at: Option<f64>,
}

/// The clock position of `bearing` (degrees off the nose, right +): its particle, `WSO_CLOCK1`..`WSO_CLOCK12`.
pub fn wso_clock(bearing: f64) -> String {
    let h = (bearing / 30.0).round().rem_euclid(12.0) as i64;
    format!("WSO_CLOCK{}", if h == 0 { 12 } else { h })
}

impl Wso {
    /// The calls of this frame, the most urgent first.
    pub fn tick(&mut self, s: &WsoNow) -> Vec<WsoCall> {
        let call = |template, keys: Vec<String>, urgent, timely| WsoCall { template, keys, urgent, timely };
        let mut out = vec![];
        // Each list's ids new since the last frame (the first new one's bearing).
        let mut fresh = |i: usize, l: &[(i64, f64)]| {
            let b = l.iter().find(|(id, _)| !self.seen[i].contains(id)).map(|&(_, b)| b);
            self.seen[i] = l.iter().map(|&(id, _)| id).collect();
            b
        };
        let missile = fresh(0, &s.missiles);
        let spike = fresh(1, &s.spikes);
        let mud = fresh(2, &s.muds);
        if let Some(b) = missile {
            let side = if b < 0.0 { "WSO_BREAK_LEFT" } else { "WSO_BREAK_RIGHT" };
            out.push(call("WSO_CALL3", vec!["WSO_MISSILE".into(), wso_clock(b), side.into()], true, false));
        }
        for (i, b, key) in [(0, spike, "WSO_SPIKE"), (1, mud, "WSO_MUD")] {
            if let Some(b) = b.filter(|_| self.lock_at[i].is_none_or(|t| s.now - t >= WSO_LOCK_AGAIN_S)) {
                self.lock_at[i] = Some(s.now);
                out.push(call("WSO_CALL2", vec![key.into(), wso_clock(b)], false, false));
            }
        }
        match s.contacts.first() {
            None if self.contact_on => {
                self.contact_on = false;
                self.contact_gone = Some(s.now);
            }
            Some(&(_, b)) if !self.contact_on => {
                self.contact_on = true;
                if self.contact_gone.is_none_or(|t| s.now - t >= WSO_CONTACT_QUIET_S) {
                    out.push(call("WSO_CALL2", vec!["WSO_CONTACT".into(), wso_clock(b)], false, false));
                }
            }
            _ => {}
        }
        if let (Some(was), Some(t)) = (self.last_ttr, s.to_release) {
            for (at, key) in WSO_TIMES {
                if was > at && t <= at && t > at - WSO_LATE_S {
                    out.push(call("WSO_CALL", vec![key.into()], false, true));
                }
            }
        }
        self.last_ttr = s.to_release;
        if s.in_range && !self.in_range {
            out.push(call("WSO_CALL", vec!["WSO_IN_RANGE".into()], false, true));
        }
        self.in_range = s.in_range;
        if s.released && self.away_at.is_none_or(|t| s.now - t >= WSO_AWAY_AGAIN_S) {
            self.away_at = Some(s.now);
            out.push(call("WSO_CALL", vec!["WSO_AWAY".into()], false, false));
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn ramon() -> Base {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let bases = crate::sim_bases::load(&dir).unwrap();
        crate::sim_bases::by_name(&bases, "Ramon").unwrap().clone()
    }

    /// Calls of ids and tests, one line each ("en" its id).
    fn calls(list: &[(&str, &[&str], bool)]) -> Vec<Call> {
        list.iter()
            .map(|(id, when, new)| {
                Call::of(&json!({"id": id, "when": when, "new": new, "lines": [{"en": id, "he": id}]})).unwrap()
            })
            .collect()
    }

    #[test]
    fn every_test_has_its_rule_and_the_runway_its_words() {
        let args = ["item:batt", "cleared:taxi", "called:radio_check", "failure:flameout", "alt:9500", "aoa:15", "g:7"];
        for t in args.into_iter().chain([
            "called:fingertip:0",
            "lead_order:tac_right",
            "called:awacs:checkin",
            "tanker:contact",
            "steerpoint:4",
            "kills:2",
        ]) {
            assert!(Test::of(t).is_ok(), "{t}");
        }
        assert!(Test::of("cleared:landing").is_err() && Test::of("nope").is_err() && Test::of("aoa:x").is_err());
        assert!(Test::of("tanker:nope").is_err() && Test::of("kills:two").is_err());
        assert_eq!(
            runway_words("25R"),
            ["two five right".to_string(), "25 right".into(), "25 ימין".into(), "שתיים חמש ימין".into()]
        );
        assert_eq!(runway_words("07L")[0], "seven left");
        assert_eq!(runway_words("07L")[3], "אפס שבע שמאל", "the leading zero said (RUNWAY_ZERO_HE)");
        assert_eq!(runway_words("07L")[2], "07 שמאל", "the leading zero shown (RUNWAY_ZERO_HE)");
        let l = json!({"en": "x", "he": "קח", "he_f": "קחי"});
        assert_eq!(
            (line_he(&l, false), line_he(&l, true), line_he(&json!({"he": "נמריא"}), true)),
            ("קח", "קחי", "נמריא")
        );
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let clips = clips(&crate::sim_bases::load(&dir).unwrap()).unwrap();
        assert!(clips.iter().any(|c| c.file == "ins_ground_cockpit_intro_1.ogg" && !c.radio), "the F-16s' intercom");
        assert!(clips.iter().any(|c| c.file == "insr_ground_cockpit_intro_1.ogg"), "the F-35I's radio");
        assert_eq!(file("pattern.overhead", "taxi", 0, Some("25R"), false), "ins_pattern_overhead_taxi_0_25r.ogg");
    }

    /// Phase 7's fight calls (training.md §16.11): the round on, a kill, the round over, each once in order.
    #[test]
    fn the_fights_calls_follow_the_round_and_the_kills() {
        let b = ramon();
        let mut c = Calls::open("air_to_air.night", "f16i", &b, "", true).unwrap();
        let air = Now { on_ground: false, alt_ft: 15_000.0, called: vec!["awacs:bogey_dope".into()], ..Now::default() };
        let said = |c: &mut Calls, n: &Now| c.tick(n).into_iter().map(|s| s.call).collect::<Vec<_>>();
        c.calls.retain(|x| ["radar", "on", "fight", "home"].contains(&x.id.as_str()));
        assert_eq!(said(&mut c, &air), ["radar"]);
        assert!(said(&mut c, &air).is_empty(), "no kill yet");
        let one = Now { kills: 1, ..air.clone() };
        assert_eq!(said(&mut c, &one), ["on"]);
        assert_eq!(said(&mut c, &Now { fight: 1, ..one.clone() }), ["fight"]);
        assert_eq!(said(&mut c, &Now { fight: 2, ..one }), ["home"]);
    }

    /// Lesson 1.1 (ground.json) in the Sufa: each call at its checklist item, the radio call, then the jet dark.
    #[test]
    fn the_cockpit_lessons_calls_fire_in_order() {
        let b = ramon();
        let mut c = Calls::open("ground.cockpit", "f16i", &b, "", false).unwrap();
        let mut n = Now { on_ground: true, ..Now::default() };
        let mut flown: Vec<String> = vec![];
        let mut fly = |c: &mut Calls, n: &Now| flown.extend(c.tick(n).into_iter().map(|s| s.call));
        fly(&mut c, &n);
        for item in ["batt", "flcs_pwr_test", "main_power", "fire_test"] {
            n.items.push(item.into());
            n.power = 1;
            fly(&mut c, &n);
        }
        n.items.push("mal_ind_test".into());
        fly(&mut c, &n);
        n.called.push("radio_check".into());
        fly(&mut c, &n);
        n.power = 0;
        fly(&mut c, &n);
        let want = [
            "intro",
            "intro",
            "first",
            "batt",
            "main_power",
            "dark_displays",
            "dark_displays",
            "radio",
            "power_down",
            "end",
        ];
        assert_eq!(flown, want, "each line of each call");
        assert!(c.left().is_empty());
        // The Adir's calls are its own.
        let c = Calls::open("ground.cockpit", "f35i", &b, "", false).unwrap();
        assert!(c.left().contains(&"ipp") && !c.left().contains(&"batt"));
    }

    /// Lesson 2.4 (pattern.json) in the Sufa, its exercises' calls on the height, the angle of attack and the load; and
    /// lesson 2.5's fire calls on the fire burning, the second once the first is out.
    #[test]
    fn the_figures_and_failures_calls_fire_at_their_values() {
        let b = ramon();
        let mut c = Calls::open("pattern.high_aoa", "f16i", &b, "25R", true).unwrap();
        c.calls.retain(|x| ["slow", "limiter", "corner", "home"].contains(&x.id.as_str()));
        let (p, elev, hdg) = c.place(2000.0, 0.0);
        let mut n = Now { x: p[0], y: p[1], heading: hdg, alt_ft: elev + 15_000.0, g: 1.0, aoa: 5.0, ..Now::default() };
        let mut flown: Vec<String> = vec![];
        let mut fly = |c: &mut Calls, n: &Now| flown.extend(c.tick(n).into_iter().map(|s| s.call));
        fly(&mut c, &n);
        n.aoa = 14.0;
        fly(&mut c, &n);
        n.aoa = 24.0;
        fly(&mut c, &n);
        n.g = 8.0;
        fly(&mut c, &n);
        assert_eq!(flown, ["slow", "limiter", "corner", "home"]);
        let mut c = Calls::open("pattern.engine_fire", "f16i", &b, "25R", true).unwrap();
        c.calls.retain(|x| ["abort", "fire"].contains(&x.id.as_str()));
        c.calls[1].new = true;
        let mut n = Now { failures: vec!["engine_fire".into()], ..Now::default() };
        assert_eq!(c.tick(&n).len(), 1, "the roll's fire");
        assert!(c.tick(&n).is_empty(), "the same fire: no second call");
        n.failures.clear();
        c.tick(&n);
        n.failures.push("engine_fire".into());
        assert_eq!(c.tick(&n).len(), 1, "the flight's fire");
    }

    /// Lesson 3.1 (navigation.json) in the Sufa: each steerpoint's call within a mile of it, in the air, in order; and
    /// lesson 3.4's failure calls as each failure comes, the Adir's gear fault its own.
    #[test]
    fn the_steerpoint_and_failure_calls_fire_at_their_step() {
        let b = ramon();
        let mut c = Calls::open("navigation.steerpoints", "f16i", &b, "25R", true).unwrap();
        c.calls.retain(|x| x.id.starts_with("sp"));
        let route = vec![
            [700_000.0, 3_420_000.0],
            [710_000.0, 3_400_000.0],
            [720_000.0, 3_410_000.0],
            [715_000.0, 3_415_000.0],
        ];
        let mut n = Now { alt_ft: 15_000.0, route: route.clone(), ..Now::default() };
        let mut flown: Vec<String> = vec![];
        for (k, p) in route.iter().enumerate() {
            [n.x, n.y] = [p[0] + 2_500.0, p[1]];
            assert!(c.tick(&n).is_empty(), "steerpoint {} not yet: 2.5 km out", k + 1);
            n.x = p[0] + 1_000.0;
            n.on_ground = k == 0;
            flown.extend(c.tick(&n).into_iter().map(|s| s.call));
            n.on_ground = false;
            flown.extend(c.tick(&n).into_iter().map(|s| s.call));
        }
        assert_eq!(flown, ["sp1", "sp2", "sp3", "sp4"]);
        assert!(Test::of("steerpoint:0").is_err() && Test::of("steerpoint:x").is_err());
        let mut c = Calls::open("navigation.systems", "f16i", &b, "25R", true).unwrap();
        c.calls.retain(|x| x.id.starts_with('g') || ["epu", "hyd"].contains(&x.id.as_str()));
        assert_eq!(c.left(), ["gen", "gains", "epu", "hyd"], "the Sufa's: no gear fault");
        let mut n = Now::default();
        let mut said = vec![];
        for f in ["gen_main", "standby_gains", "gen_epu", "hyd_b"] {
            n.failures.push(f.into());
            said.extend(c.tick(&n).into_iter().map(|s| s.call));
        }
        assert_eq!(said, ["gen", "gains", "epu", "hyd"]);
        let c = Calls::open("navigation.systems", "f35i", &b, "25R", true).unwrap();
        assert!(c.left().contains(&"gear") && !c.left().contains(&"epu"), "the Adir's: the gear fault, no EPU");
    }

    /// Phase 6's lessons (control.json) open in each jet: their AWACS `called:` and `tanker:` tests are known.
    #[test]
    fn the_control_lessons_calls_open() {
        let b = ramon();
        for l in ["checkin", "vectors", "tanker", "night"] {
            for jet in ["f16d", "f16i", "f35i", "f15i", "f15c"] {
                let c = Calls::open(&format!("control.{l}"), jet, &b, "", true).unwrap();
                assert!(!c.left().is_empty(), "control.{l} {jet}");
            }
        }
        let t = Test::of("tanker:contact").unwrap();
        let c = Calls::open("control.tanker", "f16i", &b, "", true).unwrap();
        let mut n = Now::default();
        assert!(!c.holds(&t, &n));
        n.tanker.push("contact".into());
        assert!(c.holds(&t, &n));
    }

    /// A lesson of the overhead pattern flown as a script of frames: every call in order, each once, at its step.
    #[test]
    fn the_pattern_tests_fire_in_order() {
        let b = ramon();
        let mut c = Calls::open("ground.cockpit", "f16i", &b, "25R", false).unwrap();
        c.calls = calls(&[
            ("intro", &["start"], false),
            ("taxi", &["idle", "aligned"], false),
            ("hold", &["hold_point"], false),
            ("lined_up", &["lined_up"], false),
            ("my_controls", &["initial"], false),
            ("demo_break", &["over_runway"], false),
            ("demo_downwind", &["downwind"], false),
            ("demo_final_turn", &["final_turn"], false),
            ("demo_touchdown", &["touchdown_zone"], false),
            ("your_controls", &["climb_out"], false),
            ("initial", &["initial"], true),
            ("downwind", &["downwind"], false),
            ("final", &["final"], false),
            ("rollout", &["slowed"], false),
            ("shelter", &["parked"], true),
        ]);
        c.elevation_ft = 0.0;
        let r = c.runway.clone();
        let (e, d) = (r.ends[c.end], r.dir(c.end));
        let hdg = r.heading(c.end);
        assert_eq!(c.place(10.0, 0.0).0, [e[0] + d[0] * 10.0, e[1] + d[1] * 10.0]);
        // A point `along` the runway from its threshold and `cross` to its right, m.
        let at = |along: f64, cross: f64| [e[0] + d[0] * along + d[1] * cross, e[1] + d[1] * along - d[0] * cross];
        let ground = |p: [f64; 2], kt: f64, hdg: f64, rpm: f64| Now {
            on_ground: true,
            x: p[0],
            y: p[1],
            speed_kt: kt,
            heading: hdg,
            rpm,
            ins_aligned: rpm > 0.0,
            ..Now::default()
        };
        let air = |p: [f64; 2], ft: f64, hdg: f64, vs: f64| Now {
            x: p[0],
            y: p[1],
            alt_ft: ft,
            speed_kt: 300.0,
            heading: hdg,
            vs_fpm: vs,
            rpm: 90.0,
            ins_aligned: true,
            ..Now::default()
        };
        let spot = at(-400.0, 600.0);
        let lu = r.lineup(c.end);
        let frames = [
            ground(spot, 0.0, 0.0, 0.0),
            ground(spot, 0.0, 0.0, 70.0),
            ground([lu[0] - d[1] * 80.0, lu[1] + d[0] * 80.0], 0.0, hdg, 70.0),
            ground(lu, 0.0, hdg, 90.0),
            air(at(3000.0, 0.0), 500.0, hdg, 2000.0), // the climb after take-off: nothing yet
            air(at(-7000.0, 0.0), 1500.0, hdg, 0.0),  // initial: my controls
            air(at(300.0, 0.0), 1500.0, hdg, 0.0),    // the break
            air(at(1500.0, -1800.0), 1500.0, hdg + 180.0, 0.0),
            air(at(-200.0, -1800.0), 1000.0, hdg + 180.0, -500.0),
            air(at(300.0, 0.0), 50.0, hdg, 0.0), // low over the touchdown zone
            air(at(2000.0, 0.0), 800.0, hdg, 2000.0),
            air(at(-7000.0, 0.0), 1500.0, hdg, 0.0),
            air(at(1500.0, -1800.0), 1500.0, hdg + 180.0, 0.0),
            air(at(-2000.0, 0.0), 600.0, hdg, -700.0),
            ground(at(1500.0, 0.0), 30.0, hdg, 90.0),
            ground(spot, 0.0, 0.0, 90.0),
        ];
        let flown: Vec<String> = frames.iter().flat_map(|f| c.tick(f)).map(|s| s.call).collect();
        let want = [
            "intro",
            "taxi",
            "hold",
            "lined_up",
            "my_controls",
            "demo_break",
            "demo_downwind",
            "demo_final_turn",
            "demo_touchdown",
            "your_controls",
            "initial",
            "downwind",
            "final",
            "rollout",
            "shelter",
        ];
        assert_eq!(flown, want);
    }

    /// Nevatim's holding point lies on 26L's centreline, 86 m short of the lineup point (its taxi-out path's last leg
    /// runs down the runway): stopped there is the hold, not lined up; at the lineup point it is lined up.
    #[test]
    fn a_holding_point_on_the_runway_is_the_hold() {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let bases = crate::sim_bases::load(&dir).unwrap();
        let nv = crate::sim_bases::by_name(&bases, "Nevatim").unwrap();
        let mut c = Calls::open("ground.cockpit", "f35i", nv, "26L", false).unwrap();
        c.elevation_ft = 0.0;
        let (l, d, hdg) = (c.runway.lineup(c.end), c.runway.dir(c.end), c.runway.heading(c.end));
        let at = |back: f64| Now {
            on_ground: true,
            x: l[0] - d[0] * back,
            y: l[1] - d[1] * back,
            heading: hdg,
            ..Now::default()
        };
        let (hold, lined) = (Test::of("hold_point").unwrap(), Test::of("lined_up").unwrap());
        assert!(c.holds(&hold, &at(86.0)) && !c.holds(&lined, &at(86.0)), "at the holding point");
        assert!(!c.holds(&hold, &at(0.0)) && c.holds(&lined, &at(0.0)), "at the lineup point");
    }

    /// The downwind and the final turn lie on the runway end's circuit side: left of Nevatim's 26L, right of its 08R
    /// (the circuit south of the runways).
    #[test]
    fn the_downwind_is_on_the_circuits_side() {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
        let bases = crate::sim_bases::load(&dir).unwrap();
        let nv = crate::sim_bases::by_name(&bases, "Nevatim").unwrap();
        for (rwy, right) in [("26L", false), ("08R", true)] {
            let mut c = Calls::open("ground.cockpit", "f35i", nv, rwy, false).unwrap();
            c.elevation_ft = 0.0;
            let (e, d) = (c.runway.ends[c.end], c.runway.dir(c.end));
            let hdg = c.runway.heading(c.end) + 180.0;
            // Abeam the runway, 1,800 m to its right (+) or left (-), flying the downwind's way.
            let abeam = |cross: f64| Now {
                x: e[0] + d[0] * 1500.0 + d[1] * cross,
                y: e[1] + d[1] * 1500.0 - d[0] * cross,
                alt_ft: 1500.0,
                heading: hdg,
                ..Now::default()
            };
            let s = if right { 1.0 } else { -1.0 };
            assert!(c.holds(&Test::Downwind, &abeam(1800.0 * s)), "{rwy}: the circuit's side");
            assert!(!c.holds(&Test::Downwind, &abeam(-1800.0 * s)), "{rwy}: the other side");
        }
    }

    /// A `new` call waits for its tests to fail once after the call before it; `{rwy}` takes the runway.
    #[test]
    fn a_new_call_waits_for_its_step_to_come_again() {
        let b = ramon();
        let mut c = Calls::open("ground.cockpit", "f16i", &b, "25R", false).unwrap();
        c.calls = calls(&[("a", &["idle"], false), ("b", &["idle"], true)]);
        c.calls[0].lines.push(json!({"en": "Taxi to runway {rwy}.", "he": "הסעה למסלול {rwy}."}));
        let idle = Now { rpm: 70.0, ..Now::default() };
        let said = c.tick(&idle);
        assert_eq!(said.len(), 2, "a: its two lines");
        assert_eq!((said[1].en.as_str(), said[1].he.as_str()), ("Taxi to runway 25 right.", "הסעה למסלול 25 ימין."));
        assert_eq!(said[1].file, file("ground.cockpit", "a", 1, Some("25R"), false));
        assert!(c.tick(&idle).is_empty(), "b's step has not come again");
        assert!(c.tick(&Now::default()).is_empty());
        assert_eq!(c.tick(&idle).len(), 1, "b");
    }

    /// The early power-off's prompt (`before`) in each jet: said each time the power goes off until the step that ends
    /// the lesson beside it, then no more.
    #[test]
    fn the_early_power_off_is_said_until_the_lessons_late_step() {
        let radio = Now { called: vec!["radio_check".into()], ..Now::default() };
        let item = |i: &str| Now { items: vec![i.into()], ..Now::default() };
        for jet in ["f16d", "f16i", "f35i", "f15i", "f15c"] {
            let late = item(if jet == "f35i" { "canopy" } else { "ins" });
            for (lesson, step) in [("ground.cockpit", &radio), ("ground.engine", &late)] {
                let mut c = Calls::open(lesson, jet, &ramon(), "", false).unwrap();
                let off = Now { on_ground: true, ..Now::default() };
                let on = Now { power: 1, ..off.clone() };
                let mut early = |n: &Now| c.tick(n).iter().filter(|s| s.call.starts_with("early_off")).count();
                assert_eq!(early(&off), 0, "{jet} {lesson}: the cold jet is dark from the start");
                assert_eq!(early(&on), 0);
                assert_eq!(early(&off), 1, "{jet} {lesson}: off too early");
                assert_eq!(early(&off), 0, "once");
                assert_eq!(early(&on), 0);
                assert_eq!(early(&off), 1, "off again");
                assert_eq!(early(&Now { power: 1, on_ground: true, ..step.clone() }), 0);
                assert_eq!(early(&off), 0, "{jet} {lesson}: after the step the power off is the lesson's");
            }
        }
    }

    /// Phase 1's warnings before a clearance rule ends the lesson: the power on without the start-up clearance, a roll
    /// without the taxi's (each time it starts to roll); none once the tower has cleared it.
    #[test]
    fn a_lesson_warns_before_a_phase_without_clearance() {
        use crate::training::Cleared;
        for jet in ["f16d", "f16i", "f35i", "f15i", "f15c"] {
            for lesson in ["ground.engine", "ground.taxi", "ground.night"] {
                let mut c = Calls::open(lesson, jet, &ramon(), "", false).unwrap();
                let mut said = |n: &Now, id: &str| c.tick(n).iter().filter(|s| s.call == id).count();
                let cold = Now { on_ground: true, ..Now::default() };
                let power = Now { items: vec!["main_power".into()], ..cold.clone() };
                let roll = Now { speed_kt: 3.0, ..power.clone() };
                assert_eq!(said(&cold, "early_start"), 0);
                assert_eq!(said(&power, "early_start"), 1, "{jet} {lesson}");
                let mut dark = Calls::open(lesson, jet, &ramon(), "", false).unwrap();
                let turns = Now { rpm: STARTING_RPM, ..cold.clone() };
                let early = |s: Vec<Said>| s.iter().filter(|s| s.call == "early_start").count();
                assert_eq!((early(dark.tick(&cold)), early(dark.tick(&turns))), (0, 1), "{jet} {lesson}: no power on");
                assert_eq!(said(&roll, "rolling_early"), 1, "{jet} {lesson}");
                assert_eq!(said(&roll, "rolling_early"), 0, "once a roll");
                assert_eq!(said(&power, "rolling_early"), 0);
                assert_eq!(said(&roll, "rolling_early"), 1, "rolling again");
                if lesson != "ground.engine" {
                    let cleared = Cleared { start: true, taxi: true, ..Cleared::default() };
                    assert_eq!(said(&Now { cleared, ..power.clone() }, "rolling_early"), 0);
                    assert_eq!(said(&Now { cleared, ..roll.clone() }, "rolling_early"), 0, "{jet} {lesson}: cleared");
                }
            }
        }
    }

    #[test]
    fn no_start_up_calls_once_phase_1_is_passed_and_none_in_check_rides() {
        let mut c = calls(&[("a", &["start"], false)]).remove(0);
        assert!(c.said_in("f16i", false, true) && c.said_in("f35i", false, false));
        assert!(!c.said_in("f16i", true, false), "a check ride");
        c.startup = true;
        assert!(c.said_in("f16i", false, false) && !c.said_in("f16i", false, true), "phase 1 passed");
        c.jets = vec!["f35i".into()];
        assert!(!c.said_in("f16i", false, false), "another jet's");
        assert!(Calls::open("ground.check", "f16i", &ramon(), "", false).unwrap().left().is_empty());
    }

    /// The WSO says each event once as it comes up: the first contact, a new lock, a missile with its break, the bomb
    /// timing as the release nears, the release.
    #[test]
    fn wso_calls() {
        let mut w = Wso::default();
        let keys = |c: Vec<WsoCall>| c.into_iter().map(|c| c.keys.join(" ")).collect::<Vec<_>>();
        let mut s = WsoNow { contacts: vec![(1, 58.0)], to_release: Some(35.0), ..WsoNow::default() };
        assert_eq!(keys(w.tick(&s)), ["WSO_CONTACT WSO_CLOCK2"]);
        s.now = 1.0;
        s.contacts.push((2, 0.0));
        s.to_release = Some(29.5);
        assert_eq!(keys(w.tick(&s)), ["WSO_30S"], "no second contact call; thirty seconds");
        s.contacts.clear();
        s.now = 2.0;
        w.tick(&s);
        s.contacts = vec![(3, -10.0)];
        s.now = 10.0;
        assert!(w.tick(&s).is_empty(), "contact again after a short gap: quiet");
        s.missiles = vec![(7, -120.0)];
        s.spikes = vec![(4, 95.0)];
        let c = w.tick(&s);
        assert!(c[0].urgent);
        assert_eq!(keys(c), ["WSO_MISSILE WSO_CLOCK8 WSO_BREAK_LEFT", "WSO_SPIKE WSO_CLOCK3"]);
        assert!(w.tick(&s).is_empty(), "said once");
        s.to_release = Some(5.0);
        s.in_range = true;
        s.released = true;
        assert_eq!(keys(w.tick(&s)), ["WSO_IN_RANGE", "WSO_AWAY"], "ten seconds passed unsaid: too late");
        s.now = 10.2;
        assert!(w.tick(&s).is_empty(), "a ripple's next store: one release");
        s.now = 14.0;
        assert_eq!(keys(w.tick(&s)), ["WSO_AWAY"], "the next release");
        assert_eq!(wso_clock(-10.0), "WSO_CLOCK12");
        assert_eq!(wso_clock(180.0), "WSO_CLOCK6");
    }
}
