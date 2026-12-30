//! Modern IAF's campaigns (modern-iaf/docs/campaign-plan.md §5–§9): the authored records, the war state, the day's
//! plan (the ATO, §7.1) and its results by numbers (§7.2), the enemy's day with our air defence (§14, §15), the goals
//! (§8) and the map rule (§11.7). Pure Rust: the screens (`IafCampaign`) draw what it answers, the pilot log keeps the
//! state as JSON text.
//!
//! A day runs: the planner builds the ATO from the state (`State::plan`); the player picks a flight (`State::pick`,
//! refused by the one rule `refusal`) and flies its mission (`State::mission`, written from the war as it takes off,
//! `State::project`); at the flight's end (`sortie_over`) every package is resolved in TOT order, the picked flight from
//! what it did in the air (`Live`) and the rest by numbers, then the enemy's day and night (`State::resolve`), and the
//! sortie's record is written (`debrief`). Every number of the planner and the resolver is the record's `rules`.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::sync::OnceLock;

/// The campaign records (modern-iaf/data/campaigns), in the library as the training course is.
const DATA: &[&str] = &[
    include_str!("../../../modern-iaf/data/campaigns/epic_fury.json"),
    include_str!("../../../modern-iaf/data/campaigns/near_future.json"),
];

/// A text in both languages.
#[derive(Deserialize, Serialize, Clone, Default, Debug)]
pub struct Text {
    pub en: String,
    pub he: String,
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Squadron {
    pub id: String,
    pub unit: String,
    pub code: String,
    pub base: String,
    pub jets: u32,
    pub crews: u32,
    pub tasks: Vec<String>,
    /// The sim flies its jet: its four-ships can be picked (§11.3).
    pub player: bool,
    /// A stealth jet: its losses to the sites scaled by the rules' `stealth` (§7.3).
    #[serde(default)]
    pub stealth: bool,
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Area {
    pub name: Text,
    pub lat: f64,
    pub lon: f64,
    /// The enemy's patrol over the area (§3: the Yak-130s over Tehran), on every day whose target is in it.
    #[serde(default)]
    pub patrol: Option<Patrol>,
}

/// An area's enemy patrol: `count` jets of unit record `unit` on CAP over the area's centre at `alt_m` (m above the
/// sea), placed in the air by the day's mission (`campaign.flights`).
#[derive(Deserialize, Clone, Default, Debug)]
pub struct Patrol {
    pub unit: String,
    pub count: u32,
    pub alt_m: f64,
}

#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Target {
    pub id: String,
    pub name: Text,
    /// site, radar, launchers, command, production, shelters.
    pub kind: String,
    /// A site's system name (Tor-M1, S-300 …).
    pub site: String,
    pub range_km: f64,
    pub count: u32,
    pub mobile: bool,
    /// Its place (the record's `sources` `places.<id>` says where it is from).
    pub lat: f64,
    pub lon: f64,
    /// What stands there in a day's mission (§9.3): a site's air-defence kind (`air_defence.gd`: tor, s300, zsu), else
    /// a unit record (`data/db/units`).
    pub unit: String,
    /// Each unit's own place, [lat, lon, heading (deg true)], in the order they stand (an airbase's shelters); none:
    /// the units in a row across the meridian at the target's place, `spread_m` apart, facing north.
    pub places: Vec<[f64; 3]>,
}

impl Target {
    /// Its place (lat, lon).
    pub fn at(&self) -> (f64, f64) {
        (self.lat, self.lon)
    }
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Group {
    pub id: String,
    /// air_defence, launchers, command, airbases, production (`SETS`; the goals' sets but airbases).
    pub set: String,
    pub area: String,
    pub label: Text,
    pub value: f64,
    pub targets: Vec<Target>,
}

/// A CAP station (§14): the package's label and the drones it meets (its results row).
#[derive(Deserialize, Clone, Default, Debug)]
pub struct Station {
    pub label: Text,
    pub target: Text,
    /// Its CAP four-ship's mission (§14: the prologue's, with the day's drones): the `raid` block without its waves
    /// (data-formats.md §5 `raid`), and the drones' waves: from `entries` (lat, lon) to `aim_at`, the leaker call's
    /// `aim` word, the last `layer`.
    #[serde(default)]
    pub raid: Value,
    #[serde(default)]
    pub entries: Vec<[f64; 2]>,
    #[serde(default)]
    pub aim: String,
    #[serde(default)]
    pub aim_at: [f64; 2],
    #[serde(default)]
    pub layer: String,
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Enemy {
    pub missiles: f64,
    pub drones: f64,
    pub missiles_per_launcher: f64,
    pub drones_per_day: f64,
    pub salvo: f64,
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Layer {
    pub stock: f64,
    pub resupply: f64,
    pub rate: f64,
}

#[derive(Deserialize, Clone, Default, Debug)]
pub struct Rules {
    pub first_tot_min: u32,
    pub wave_min: u32,
    pub sead_lead_min: u32,
    pub cruise_kmh: f64,
    pub taxi_min: u32,
    pub tanker_km: f64,
    /// The CAP pairs: [take-off, window start, window end] in minutes of the day.
    pub cap_windows: Vec<[u32; 3]>,
    pub kill: f64,
    /// A single target's chances: [destroyed, damaged].
    pub single: [f64; 2],
    #[serde(rename = "move")]
    pub moves: f64,
    pub repair_days: u32,
    pub loss_per_site: f64,
    pub stealth: f64,
    pub suppressed: f64,
    pub missing: f64,
    pub cap_kill: f64,
    pub home_ballistic: f64,
    pub home_drone: f64,
    pub jets_limit: u32,
    /// A day's mission (§9.3): the cruise height (m), the push point short of the target (km), the tanker's track from
    /// the base along the route (km), a group's units apart (m).
    #[serde(default)]
    pub route_alt_m: f64,
    #[serde(default)]
    pub push_km: f64,
    /// By unit, a suppression flight's stand-off run: its height past the tanker (m), its push point short of the target
    /// (km), in place of `route_alt_m` and `push_km`, and where the AWACS calls the turn home (km short of a long-range
    /// site it strikes, [`decision`]).
    #[serde(default)]
    pub standoff: HashMap<String, [f64; 3]>,
    /// By a site's air-defence kind, the decision point of a strike in the area of one that can fire: this far short of
    /// the target (km), outside the site's reach, in place of the push point. There the AWACS says whether the site is
    /// out ([`decision`]).
    #[serde(default)]
    pub decide_km: HashMap<String, f64>,
    #[serde(default)]
    pub tanker_track_km: f64,
    /// By unit: from this route length (km) its jets refuel again at the tanker on the way home (the briefing says so).
    #[serde(default)]
    pub tanker_home_km: HashMap<String, f64>,
    /// The strikes' cruise speed (km/h); a CAP flight's is `cruise_kmh`.
    #[serde(default)]
    pub strike_kmh: f64,
    #[serde(default)]
    pub spread_m: f64,
    /// The defensive days (§14): a day's big salvo [chance, size against an ordinary day's], the expected salvo
    /// (missiles and drones) that makes the day defensive, a CAP four-ship's turn on station (min).
    #[serde(default)]
    pub big_salvo: [f64; 2],
    #[serde(default)]
    pub defensive_salvo: f64,
    #[serde(default)]
    pub cap_turn_min: u32,
}

impl Rules {
    /// A strike of `unit` `dist` km from its base refuels again at the tanker on the way home.
    fn again(&self, unit: &str, dist: f64) -> bool {
        self.tanker_home_km.get(unit).is_some_and(|km| dist > *km)
    }
}

/// One campaign record (campaign-plan.md §5). A record without `groups` has no content yet ("Coming soon").
#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Record {
    pub id: String,
    pub order: u32,
    pub title: Text,
    pub theatre: Option<Text>,
    #[serde(rename = "type")]
    pub kind: String,
    pub description: Option<Text>,
    pub terrain: Vec<String>,
    pub start: String,
    pub days: u32,
    pub prologue: String,
    /// The jet the prologue flies (a unit id).
    #[serde(default)]
    pub prologue_jet: String,
    pub callsigns: BTreeMap<String, Text>,
    pub weather: Vec<(String, f64)>,
    pub bases: HashMap<String, [f64; 2]>,
    pub squadrons: Vec<Squadron>,
    pub loads: HashMap<String, Vec<(String, u32)>>,
    /// The picked flight's mission load by "task.unit": station → store, or {id, count} for a rack or a pylon's two
    /// rails (data-formats.md §5 `loadout`).
    pub loadouts: HashMap<String, BTreeMap<String, Value>>,
    pub areas: HashMap<String, Area>,
    pub tanker_area: Text,
    pub cap_area: Text,
    pub cap_target: Text,
    /// The CAP stations of a defensive day (§14), each a package of four-ships in turn.
    pub cap_stations: Vec<Station>,
    pub groups: Vec<Group>,
    pub enemy: Enemy,
    pub air_defence: BTreeMap<String, Layer>,
    pub rules: Rules,
    pub goals: BTreeMap<String, f64>,
}

impl Record {
    /// It can be played (else the card says "Coming soon").
    pub fn has_content(&self) -> bool {
        !self.groups.is_empty()
    }

    fn target(&self, id: &str) -> Option<(&Group, &Target)> {
        self.groups.iter().find_map(|g| g.targets.iter().find(|t| t.id == id).map(|t| (g, t)))
    }

    /// The key of a flight's load in `loads` / `loadouts` (§9.4 item 5): "<task>.<set>.<unit>" where the record gives
    /// one for the set of the package's group (`has`; the airbases' penetrators), else "<task>.<unit>".
    fn load_key(&self, has: impl Fn(&str) -> bool, task: &str, group: &str, unit: &str) -> String {
        let set = self.groups.iter().find(|g| g.id == group).map_or("", |g| g.set.as_str());
        let k = format!("{task}.{set}.{unit}");
        if has(&k) { k } else { format!("{task}.{unit}") }
    }

    fn squadron(&self, id: &str) -> &Squadron {
        self.squadrons.iter().find(|s| s.id == id).expect("a planned flight's squadron is the record's")
    }

    /// Israel on the sketches: the bases' middle.
    pub fn home(&self) -> [f64; 2] {
        let n = self.bases.len().max(1) as f64;
        let (a, b) = self.bases.values().fold((0.0, 0.0), |(a, b), p| (a + p[0], b + p[1]));
        [a / n, b / n]
    }

    /// The date of day `day` (1 = `start`) as "YYYY-MM-DD".
    pub fn date(&self, day: u32) -> String {
        let p: Vec<i64> = self.start.split('-').filter_map(|x| x.parse().ok()).collect();
        if p.len() != 3 {
            return String::new();
        }
        let n = days_from_civil(p[0], p[1], p[2]) + i64::from(day.max(1)) - 1;
        let (y, m, d) = civil_from_days(n);
        format!("{y:04}-{m:02}-{d:02}")
    }
}

/// The records, by their card order.
pub fn records() -> &'static [Record] {
    static R: OnceLock<Vec<Record>> = OnceLock::new();
    R.get_or_init(|| {
        let mut v: Vec<Record> =
            DATA.iter().map(|s| serde_json::from_str(s).expect("modern-iaf/data/campaigns: a record")).collect();
        v.sort_by_key(|r| r.order);
        v
    })
}

/// Campaign `id`'s record.
pub fn record(id: &str) -> Option<&'static Record> {
    records().iter().find(|r| r.id == id)
}

/// The map rule (§11.7): the campaign's terrain ids that are not built under `terrain_dir` (the converted
/// `terrain/` folder: `<id>/meta.json`). Empty: its days can fly. The Campaign card, a day's start and a saved
/// campaign's load all ask here.
pub fn map_missing(r: &Record, terrain_dir: &Path) -> Vec<String> {
    r.terrain.iter().filter(|t| !terrain_dir.join(t).join("meta.json").is_file()).cloned().collect()
}

// --- the state ----------------------------------------------------------------------------------------------------

#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct TargetState {
    /// Units still standing (a launcher group's launchers; 1 or 0 for a single target).
    pub left: u32,
    /// The record's count `left` is of (0 in a war saved before it was kept: `fit` takes the count then).
    pub count: u32,
    /// Hit and not destroyed, until it is repaired. A site: out of action, it cannot fire (`State::fires`).
    pub damaged: bool,
    /// A site's parts destroyed (indices into its make-up, `iaf_ai::site`), wrecks until it is repaired. Empty for a
    /// site put out by numbers, and in a war saved before it was kept: its track radar then.
    pub parts_lost: Vec<u32>,
    pub repair_days: u32,
    pub hit_day: u32,
}

#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct SquadronState {
    pub jets_lost: u32,
    pub crews_missing: u32,
}

#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Flight {
    pub squadron: String,
    pub unit: String,
    pub code: String,
    pub base: String,
    pub count: u32,
    /// strike, sead, cap, tanker.
    pub task: String,
    pub takeoff_min: u32,
    pub targets: Vec<String>,
}

#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Package {
    pub task: String,
    pub group: String,
    pub label: Text,
    /// TOT in minutes of the day (strike, sead); a window [from, to] (cap, tanker).
    pub tot_min: Option<u32>,
    pub window: Option<[u32; 2]>,
    pub flights: Vec<Flight>,
    /// The route's length from the lead's base to the target (km); 0 for cap and tanker.
    pub route_km: f64,
    pub tanker: bool,
}

#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Ato {
    pub day: u32,
    pub weather: String,
    pub packages: Vec<Package>,
    /// The picked flight, an index into `flights()`.
    pub pick: usize,
    /// The enemy's salvo against an ordinary day's (intel sees a big one coming, §14); 0 in a war saved before it: 1.
    pub salvo: f64,
    /// A defensive day (§14): one strike objective, the CAP stations manned by four-ships in turn.
    pub defensive: bool,
}

impl Ato {
    fn salvo(&self) -> f64 {
        if self.salvo > 0.0 { self.salvo } else { 1.0 }
    }

    /// Every flight in list order: (package index, flight).
    pub fn flights(&self) -> Vec<(usize, &Flight)> {
        self.packages.iter().enumerate().flat_map(|(i, p)| p.flights.iter().map(move |f| (i, f))).collect()
    }

    /// Each flight's callsign number (§11.3): the picked fighter flight Kidon 1, the other fighter flights after it in
    /// list order; the tankers their own 1, 2 ….
    pub fn numbers(&self) -> Vec<u32> {
        let fl = self.flights();
        let (mut n, mut t) = (2, 1);
        fl.iter()
            .enumerate()
            .map(|(i, (_, f))| {
                if f.task == "tanker" {
                    t += 1;
                    t - 1
                } else if i == self.pick {
                    1
                } else {
                    n += 1;
                    n - 1
                }
            })
            .collect()
    }

    /// Each package's first flight, an index into `flights()`.
    pub fn starts(&self) -> Vec<usize> {
        self.packages
            .iter()
            .scan(0, |n, p| {
                let s = *n;
                *n += p.flights.len();
                Some(s)
            })
            .collect()
    }
}

/// One unit the picked flight's mission placed, at the flight's end (§7.4): its campaign target's id, its parts (a
/// site's launcher, radars and command post; 1 for any other unit), the parts destroyed, and whether any part was hit.
#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct LiveUnit {
    pub id: String,
    pub parts: u32,
    /// The parts destroyed at the flight's end, the wrecks it met among them.
    pub lost: u32,
    pub hit: bool,
    /// A site: which parts those are, and which of them stood as wrecks when the flight came.
    pub gone: Vec<u32>,
    pub was: Vec<u32>,
    /// A site: it has no track radar or no launcher left (`iaf_ai::site::Site::out`).
    pub out: bool,
}

impl LiveUnit {
    /// The flight hit it: a part destroyed that was no wreck before, or a part damaged.
    pub fn touched(&self) -> bool {
        self.hit || self.lost as usize > self.was.len()
    }

    /// Destroyed by the flight: half its parts or more (inferred: a site without half its radars and launchers is out
    /// of the war), with the wrecks of the flights before.
    pub fn down(&self) -> bool {
        self.touched() && self.lost > 0 && self.lost * 2 >= self.parts.max(1)
    }
}

/// One jet of the picked flight at the end: `lost` shot down, crashed or ejected.
#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct LiveJet {
    pub lost: bool,
}

/// What the picked flight did in the air (§7.3, §7.4), from the flight's facts: every unit its mission placed, its jets.
#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct Live {
    pub units: Vec<LiveUnit>,
    pub jets: Vec<LiveJet>,
    /// A CAP flight's sector (§14): the drones its mission flew at it and those that passed it.
    pub cap: Option<LiveCap>,
}

#[derive(Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct LiveCap {
    pub met: u32,
    pub passed: u32,
}

/// A day's packages as they are flown: the results' rows by package, what moved, the map's points and areas, the
/// areas suppressed so far, the losses.
#[derive(Default)]
struct Day {
    rows_by: BTreeMap<usize, Vec<Value>>,
    moves: Vec<Value>,
    points: Vec<Value>,
    areas: Vec<Value>,
    suppressed: Vec<String>,
    jets_lost: u32,
    missing: u32,
}

/// The war state (§6), saved as JSON text in the pilot log (one row per pilot and campaign).
#[derive(Serialize, Deserialize, Clone, Default, Debug)]
#[serde(default)]
pub struct State {
    pub campaign: String,
    pub seed: u64,
    /// The day to fly next (1 = the war's first).
    pub day: u32,
    /// The campaign's clock: seconds since the first day's midnight (the real-time campaign runs on it, §9.1).
    pub time_s: f64,
    pub prologue_flown: bool,
    /// in_progress, won, lost.
    pub status: String,
    pub targets: BTreeMap<String, TargetState>,
    pub squadrons: BTreeMap<String, SquadronState>,
    /// Our interceptors by system (§15.2).
    pub stocks: BTreeMap<String, f64>,
    pub enemy_missiles: f64,
    pub enemy_drones: f64,
    /// The home front's damage as a share of the record's limit (1 = lost, §15.4).
    pub home_front: f64,
    pub jets_lost: u32,
    pub aircrew_missing: u32,
    pub ato: Option<Ato>,
    /// The last day's results (the results screen, §11.4).
    pub results: Option<Value>,
}

/// SplitMix64: the resolver's draws, seeded by the campaign and the day (§7.2: a day resolves the same when loaded).
struct Rng(u64);

impl Rng {
    fn new(seed: u64, day: u32, salt: u64) -> Rng {
        Rng(seed ^ (u64::from(day) << 32) ^ salt.wrapping_mul(0x9E37_79B9_7F4A_7C15))
    }
    fn next(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }
    fn chance(&mut self, p: f64) -> bool {
        self.next() < p
    }
    fn count(&mut self, n: u32, p: f64) -> u32 {
        (0..n).filter(|_| self.chance(p)).count() as u32
    }
}

/// The target sets in the war's order (§3, §7.1): the air defences first, then the launchers, command, the airbases
/// (Mehrabad was struck on day 8; inferred) and production.
const SETS: [&str; 5] = ["air_defence", "launchers", "command", "airbases", "production"];

/// Why flight `i` of the day cannot be picked or flown, as a strings key; None when it can. The one rule the day's
/// list, the side panel and Fly call (CLAUDE.md: a pick that cannot fly is refused where it is made).
pub fn refusal(r: &Record, s: &State, i: usize) -> Option<&'static str> {
    let ato = s.ato.as_ref()?;
    let (pi, f) = *ato.flights().get(i)?;
    let sq = r.squadron(&f.squadron);
    if !sq.player || f.count != 4 {
        return Some("cmp_refuse_flight");
    }
    if !matches!(f.task.as_str(), "strike" | "sead" | "hunt" | "cap")
        || (f.task == "cap" && station(r, &ato.packages[pi].label).is_none())
    {
        // A day's mission is written for a strike, SEAD or hunt flight and a CAP station's four-ship (§9.3, §14).
        return Some("cmp_refuse_task");
    }
    if s.ready(r, &f.squadron).0 < f.count {
        return Some("cmp_refuse_jets");
    }
    None
}

fn km(a: (f64, f64), b: (f64, f64)) -> f64 {
    let (la1, la2) = (a.0.to_radians(), b.0.to_radians());
    let (dla, dlo) = ((b.0 - a.0).to_radians(), (b.1 - a.1).to_radians());
    let h = (dla / 2.0).sin().powi(2) + la1.cos() * la2.cos() * (dlo / 2.0).sin().powi(2);
    6371.0 * 2.0 * h.sqrt().asin()
}

/// The strikes' take-offs (minutes of the day), worked back from the TOT at each flight's own first target, at the
/// strikes' cruise speed, with the tanker's time for the packages beyond its range.
fn takeoffs(r: &Record, packages: &mut [Package]) {
    let ru = &r.rules;
    for p in packages {
        let Some(tot) = p.tot_min else { continue };
        let refuel = if p.route_km > ru.tanker_km { REFUEL_MIN } else { 0.0 };
        for f in &mut p.flights {
            let at = f.targets.first().and_then(|t| r.target(t)).map(|(_, t)| t.at());
            if let (Some(at), Some(b)) = (at, r.bases.get(&f.base)) {
                let m = f64::from(tot) - km((b[0], b[1]), at) / ru.strike_kmh * 60.0 - refuel;
                f.takeoff_min = ((m.max(0.0) / 5.0).floor() * 5.0) as u32;
            }
        }
    }
}

/// The tanker's window on its track (minutes of the day) for `packages`: from TANKER_MARGIN_MIN before the first
/// flight reaches it on the way out to as long after the last one has come to it, the visits on the way home included.
/// None: no package needs it.
fn tanker_window(r: &Record, packages: &[Package]) -> Option<[u32; 2]> {
    let ru = &r.rules;
    let mut visits: Vec<f64> = vec![];
    for p in packages.iter().filter(|p| p.route_km > ru.tanker_km) {
        for f in &p.flights {
            let (Some(tot), Some(b)) = (p.tot_min, r.bases.get(&f.base)) else { continue };
            let Some((_, t)) = f.targets.first().and_then(|t| r.target(t)) else { continue };
            let dist = km((b[0], b[1]), t.at());
            let leg = (dist - ru.tanker_track_km).max(0.0) / ru.strike_kmh * 60.0;
            visits.push(f64::from(tot) - leg - REFUEL_MIN);
            if ru.again(&f.unit, dist) {
                visits.push(f64::from(tot) + leg);
            }
        }
    }
    let first = visits.iter().copied().reduce(f64::min)?;
    let last = visits.iter().copied().reduce(f64::max)?;
    Some([(first - TANKER_MARGIN_MIN).max(0.0) as u32, (last + TANKER_MARGIN_MIN) as u32])
}

impl State {
    /// A new war of record `r` (day 1, the prologue not flown).
    pub fn new(r: &Record, seed: u64) -> State {
        let mut s = State {
            campaign: r.id.clone(),
            seed,
            day: 1,
            status: "in_progress".into(),
            enemy_missiles: r.enemy.missiles,
            enemy_drones: r.enemy.drones,
            ..State::default()
        };
        for g in &r.groups {
            for t in &g.targets {
                s.targets.insert(t.id.clone(), TargetState { left: t.count, count: t.count, ..TargetState::default() });
            }
        }
        for sq in &r.squadrons {
            s.squadrons.insert(sq.id.clone(), SquadronState::default());
        }
        for (k, l) in &r.air_defence {
            s.stocks.insert(k.clone(), l.stock);
        }
        s
    }

    /// The saved war fitted to record `r` as it is now (the records change between versions): a target, squadron or
    /// interceptor stock the war has not seen starts as a new war's, a target whose count changed keeps its share
    /// standing. A day already planned takes its take-offs and the tanker's window from the record's speeds.
    pub fn fit(&mut self, r: &Record) {
        for t in r.groups.iter().flat_map(|g| &g.targets) {
            let st = self.targets.entry(t.id.clone()).or_insert(TargetState {
                left: t.count,
                count: t.count,
                ..TargetState::default()
            });
            if st.count == 0 {
                // Saved before the count was kept: the launcher groups held LAUNCHERS_BEFORE then, the rest as now.
                st.count = if t.kind == "launchers" { LAUNCHERS_BEFORE } else { t.count };
            }
            if st.count != t.count {
                st.left = (u64::from(st.left.min(st.count)) * u64::from(t.count)).div_ceil(u64::from(st.count)) as u32;
                st.count = t.count;
            }
            st.left = st.left.min(t.count);
        }
        for sq in &r.squadrons {
            self.squadrons.entry(sq.id.clone()).or_default();
        }
        for (k, l) in &r.air_defence {
            self.stocks.entry(k.clone()).or_insert(l.stock);
        }
        let Some(ato) = &mut self.ato else { return };
        takeoffs(r, &mut ato.packages);
        let window = tanker_window(r, &ato.packages);
        if let Some(t) = ato.packages.iter_mut().find(|p| p.task == "tanker") {
            t.window = window.or(t.window);
        }
    }

    /// The enemy's day at `salvo` times an ordinary day's (§7 step 7, §14): (ballistic missiles, drones), from the
    /// launchers standing and the drone plants' share left, no more than the stocks.
    fn salvo_size(&self, r: &Record, salvo: f64) -> (u32, u32) {
        let launchers: f64 = r
            .groups
            .iter()
            .flat_map(|g| &g.targets)
            .filter(|t| t.kind == "launchers")
            .map(|t| f64::from(self.targets[&t.id].left))
            .sum();
        let production = self.goal(r, "production");
        let missiles = (launchers * r.enemy.missiles_per_launcher * salvo).round().min(self.enemy_missiles).max(0.0);
        let drones = (r.enemy.drones_per_day * (1.0 - production) * salvo).round().min(self.enemy_drones).max(0.0);
        (missiles as u32, drones as u32)
    }

    /// Squadron `id`'s (jets ready, crews ready).
    pub fn ready(&self, r: &Record, id: &str) -> (u32, u32) {
        let sq = r.squadron(id);
        let st = self.squadrons.get(id).cloned().unwrap_or_default();
        (sq.jets.saturating_sub(st.jets_lost), sq.crews.saturating_sub(st.crews_missing))
    }

    fn standing(&self, t: &Target) -> bool {
        self.targets.get(&t.id).is_some_and(|x| x.left > 0)
    }

    /// Site `t` can fire (§7.2): standing and not out of action. The one rule of a damaged site: the numbers' exposure,
    /// the need for the Adirs, the day's threats, the mission's units and its briefing all ask it.
    pub fn fires(&self, t: &Target) -> bool {
        self.standing(t) && !self.targets[&t.id].damaged
    }

    fn group_standing(&self, g: &Group) -> bool {
        g.targets.iter().any(|t| self.standing(t))
    }

    /// The decision point (km short of the target) of flight `f` in area `area`, for the sites that can fire this
    /// morning; None: no such site there (the push point), or the flight is the one that strikes it.
    fn decide_km(&self, r: &Record, f: &Flight, area: &str) -> Option<f64> {
        let sites = r.groups.iter().filter(|g| g.area == area && g.set == "air_defence").flat_map(|g| &g.targets);
        let sites: Vec<&Target> = sites.filter(|t| t.kind == "site" && self.fires(t)).collect();
        if sites.iter().any(|t| f.targets.contains(&t.id)) {
            return None;
        }
        sites.iter().filter_map(|t| r.rules.decide_km.get(&t.unit)).copied().reduce(f64::max)
    }

    /// The briefing's sentence on the sites of area `area` as this morning found them (English, Hebrew): able to fire,
    /// out of action, destroyed. (A suppression flown today, ahead of the flight, is the AWACS's to report.) "" for an
    /// area without sites.
    fn sites_text(&self, r: &Record, area: &str) -> [String; 2] {
        let groups = r.groups.iter().filter(|g| g.area == area && g.set == "air_defence");
        let (mut en, mut he) = (vec![], vec![]);
        for t in groups.flat_map(|g| &g.targets).filter(|t| t.kind == "site") {
            let st = &self.targets[&t.id];
            // The Hebrew adjective by the name's gender: a battery is feminine, a gun masculine.
            let g = |f: &'static str, m: &'static str| if t.name.he.starts_with("סוללת") { f } else { m };
            let day = st.hit_day;
            let (e, h) = if st.left == 0 {
                (format!("destroyed on day {day}"), format!("{} ביום {day}", g("הושמדה", "הושמד")))
            } else if st.damaged {
                (format!("out of action since day {day}"), format!("{} מיום {day}", g("מושבתת", "מושבת")))
            } else {
                ("can fire".into(), g("כשירה לירי", "כשיר לירי").into())
            };
            en.push(format!("{} ({e})", t.name.en));
            he.push(format!("{} ({h})", t.name.he));
        }
        if en.is_empty() {
            return Default::default();
        }
        [format!(" Air defences there: {}.", en.join("; ")), format!(" הנ\"מ באזור: {}.", he.join("; "))]
    }

    /// Set `set`'s progress, 0..1: its units destroyed (a damaged one half) of all.
    pub fn goal(&self, r: &Record, set: &str) -> f64 {
        let (mut done, mut all) = (0.0, 0.0);
        for t in r.groups.iter().filter(|g| g.set == set).flat_map(|g| &g.targets) {
            let st = &self.targets[&t.id];
            all += f64::from(t.count);
            done += f64::from(t.count.saturating_sub(st.left)) + if st.damaged && st.left > 0 { 0.5 } else { 0.0 };
        }
        if all > 0.0 { done / all } else { 0.0 }
    }

    /// The day's ATO (§7.1), planned once per day from the state; `jet` (a unit id) is the default pick's jet.
    pub fn plan(&mut self, r: &Record, jet: &str) {
        if self.ato.as_ref().is_some_and(|a| a.day == self.day) || self.status != "in_progress" {
            return;
        }
        let ru = &r.rules;
        self.time_s = f64::from(self.day - 1) * 86400.0;
        let mut rng = Rng::new(self.seed, self.day, 1);
        let roll = rng.next();
        let mut acc = 0.0;
        let mut weather = r.weather.first().map(|w| w.0.clone()).unwrap_or_default();
        for (w, p) in &r.weather {
            acc += p;
            if roll < acc {
                weather = w.clone();
                break;
            }
        }
        // The enemy's salvo intel sees coming (§14): a big one some days, after the first; over the record's size the
        // day is defensive.
        let salvo = if self.day > 1 && rng.chance(ru.big_salvo[0]) { ru.big_salvo[1].max(1.0) } else { 1.0 };
        let (missiles, drones) = self.salvo_size(r, salvo);
        let defensive = salvo > 1.0 && f64::from(missiles + drones) >= ru.defensive_salvo;
        // The objectives: the standing groups by priority, the air defences first while they stand (§7.1), at most
        // two a day (one on a defensive day: its jets fly CAP, §14); a group whose area has standing air defences
        // gets a strike on them first.
        let rank = |g: &Group| SETS.iter().position(|s| *s == g.set).unwrap_or(9) as f64 * 100.0 - g.value;
        let mut groups: Vec<&Group> = r.groups.iter().filter(|g| self.group_standing(g)).collect();
        groups.sort_by(|a, b| rank(a).total_cmp(&rank(b)));
        let ad_left = groups.iter().any(|g| g.set == "air_defence");
        let n = if defensive { 1 } else { 2 };
        // One group of each set first, so the launchers, standing most of the war, do not hold back command, the
        // airbases and production (the real war struck them side by side, §3); then the next groups by rank.
        let rest: Vec<&Group> = groups.iter().filter(|g| g.set != "air_defence").copied().collect();
        let mut objectives: Vec<&Group> = vec![];
        for by_set in [true, false] {
            for g in &rest {
                if objectives.len() < n
                    && !objectives.iter().any(|o| if by_set { o.set == g.set } else { o.id == g.id })
                {
                    objectives.push(g);
                }
            }
        }
        if objectives.is_empty() || (ad_left && self.day == 1) {
            objectives = groups.iter().filter(|g| g.set == "air_defence").take(n).copied().collect();
        }
        let by_task = |t: &str| r.squadrons.iter().filter(move |s| s.tasks.iter().any(|x| x == t)).collect::<Vec<_>>();
        let flight = |sq: &Squadron, count: u32, task: &str, takeoff: u32, targets: Vec<String>| Flight {
            squadron: sq.id.clone(),
            unit: sq.unit.clone(),
            code: sq.code.clone(),
            base: sq.base.clone(),
            count,
            task: task.into(),
            takeoff_min: takeoff,
            targets,
        };
        let strikers = by_task("strike");
        let sead = by_task("sead");
        // A launcher group is hunted in its kill box (§9.4 items 3-4) by the squadrons with the hunt task.
        let hunters = by_task("hunt");
        // The squadrons that take the day's strikes in turn beside the lead squadron (the Baz squadrons of Tel Nof).
        let turns = by_task("strike_turn");
        let mut packages = vec![];
        for (k, g) in objectives.iter().enumerate() {
            let tot = ru.first_tot_min + ru.wave_min * k as u32 + ru.sead_lead_min;
            let area = &r.areas[&g.area];
            // The TOT and the route are timed to the objective's first standing target (its own place).
            let at = g.targets.iter().find(|t| self.standing(t)).map_or((area.lat, area.lon), |t| t.at());
            let hunt = g.set == "launchers" && !hunters.is_empty();
            let turn =
                turns.get((self.day as usize + turns.len() - 1) % turns.len().max(1)).filter(|_| !hunt && k % 2 == 1);
            // The suppression goes first: the area's air defences, or the sites of an air-defence objective whose rest
            // is for the squadron whose turn it is. A site out of action needs none; the strikes finish it off.
            let site = |t: &Target| t.kind == "site";
            let needs = |t: &Target| if site(t) { self.fires(t) } else { self.standing(t) };
            let split = g.set == "air_defence"
                && turn.is_some()
                && !sead.is_empty()
                && g.targets.iter().any(|t| site(t) && needs(t));
            if (g.set != "air_defence" || split)
                && let Some(ad) = r.groups.iter().find(|x| x.set == "air_defence" && x.area == g.area)
                && ad.targets.iter().any(|t| needs(t) && (!split || site(t)))
                && let Some(sq) = sead.first()
            {
                let tg = ad.targets.iter().filter(|t| needs(t) && (!split || site(t)));
                let tg = tg.map(|t| t.id.clone()).collect();
                packages.push(Package {
                    task: "sead".into(),
                    group: ad.id.clone(),
                    label: area.name.clone(),
                    tot_min: Some(tot - ru.sead_lead_min),
                    flights: vec![flight(sq, 4, "sead", 0, tg)],
                    ..Package::default()
                });
            }
            // The objective: a four-ship of the first strike squadron with a second element, alternately another
            // strike squadron's four-ship and the four-ship of the squadron whose turn it is, a stealth pair in a
            // record without such squadrons (inferred).
            let tg = g.targets.iter().filter(|t| self.standing(t) && !(split && site(t)));
            let tg: Vec<String> = tg.map(|t| t.id.clone()).collect();
            if tg.is_empty() {
                continue;
            }
            let units: u32 = tg.iter().map(|t| self.targets[t].left).sum();
            // Several units in one target (an airbase's shelters): both four-ships strike it. A single unit is the
            // turn's alone, so that its squadron flies on every strike day (the lead squadron hunts that day).
            let shared = turn.is_some() && tg.len() == 1 && units > 1;
            let alone = turn.filter(|_| units == 1);
            let (task, lead) =
                if hunt { ("hunt", hunters[0]) } else { ("strike", alone.copied().unwrap_or(strikers[0])) };
            let mut fl = vec![flight(lead, 4, task, 0, vec![])];
            let second = if hunt {
                hunters.get(1).map(|s| (*s, 4))
            } else if k % 2 == 0 {
                strikers.get(1).map(|s| (*s, 4))
            } else if turn.is_some() {
                turn.filter(|_| alone.is_none()).map(|s| (*s, 4))
            } else {
                sead.first().map(|s| (*s, 2))
            };
            if let Some((sq, n)) = second {
                fl.push(flight(sq, n, task, 0, vec![]));
            }
            if hunt || shared {
                // A hunt's four-ships all search the group's kill box (§9.4 item 4).
                for f in &mut fl {
                    f.targets.clone_from(&tg);
                }
            } else {
                for (i, t) in tg.iter().enumerate() {
                    let n = fl.len();
                    fl[i % n].targets.push(t.clone());
                }
            }
            fl.retain(|f| !f.targets.is_empty());
            let label = if g.set == "air_defence" { area.name.clone() } else { g.label.clone() };
            let base = r.bases.get(&lead.base).map_or(at, |b| (b[0], b[1]));
            packages.push(Package {
                task: if g.set == "air_defence" && !split { "sead" } else { task }.into(),
                group: g.id.clone(),
                label,
                tot_min: Some(tot),
                flights: fl,
                route_km: km(base, at),
                ..Package::default()
            });
        }
        for p in packages.iter_mut().filter(|p| p.route_km == 0.0) {
            let at = p.flights.first().and_then(|f| f.targets.first()).and_then(|t| r.target(t)).map(|(_, t)| t.at());
            let base = p.flights.first().and_then(|f| r.bases.get(&f.base)).map(|b| (b[0], b[1]));
            if let (Some(a), Some(b)) = (at, base) {
                p.route_km = km(b, a);
            }
        }
        takeoffs(r, &mut packages);
        // The tanker for the packages beyond its range, one track over Iraq (§7.1: worked back from the TOTs).
        let tanker = tanker_window(r, &packages).zip(by_task("tanker").first()).map(|(w, sq)| Package {
            task: "tanker".into(),
            label: r.tanker_area.clone(),
            window: Some(w),
            flights: vec![flight(sq, 1, "tanker", w[0].saturating_sub(80), vec![])],
            ..Package::default()
        });
        for p in packages.iter_mut() {
            p.tanker = tanker.is_some() && p.route_km > ru.tanker_km;
        }
        if let Some(t) = tanker {
            let at = packages
                .iter()
                .position(|p| matches!(p.task.as_str(), "strike" | "hunt"))
                .map_or(packages.len(), |i| i + 1);
            packages.insert(at, t);
        }
        // CAP over Israel against the drones, every day (§14): a pair at a time, by the squadron with CAP as its only
        // task; on a defensive day each station a four-ship at a time, in turns through the window, the turns shared
        // in order by every squadron with the CAP task (the F-15Is flew the intercepts of 13-14 April 2024,
        // research/f15i.md §5.1).
        let mut caps = by_task("cap");
        caps.sort_by_key(|s| s.tasks.len());
        if let Some(sq) = caps.first() {
            let c0 = ru.cap_windows.first().copied().unwrap_or([0, 0, 0]);
            let w = [c0[1], c0[2]];
            if defensive && !r.cap_stations.is_empty() && ru.cap_turn_min > 0 {
                let turns = (w[1].saturating_sub(w[0])).div_ceil(ru.cap_turn_min);
                for st in &r.cap_stations {
                    packages.push(Package {
                        task: "cap".into(),
                        label: st.label.clone(),
                        window: Some(w),
                        flights: (0..turns)
                            .map(|k| {
                                flight(caps[k as usize % caps.len()], 4, "cap", c0[0] + k * ru.cap_turn_min, vec![])
                            })
                            .collect(),
                        ..Package::default()
                    });
                }
            } else {
                packages.push(Package {
                    task: "cap".into(),
                    label: r.cap_area.clone(),
                    window: Some(w),
                    flights: ru.cap_windows.iter().map(|c| flight(sq, 2, "cap", c[0], vec![])).collect(),
                    ..Package::default()
                });
            }
        }
        let mut ato = Ato { day: self.day, weather, packages, pick: 0, salvo, defensive };
        // The default pick: the first flight that can fly in `jet`, else the first that can fly.
        self.ato = Some(ato.clone());
        let fl = ato.flights();
        let ok: Vec<usize> = (0..fl.len()).filter(|i| refusal(r, self, *i).is_none()).collect();
        ato.pick = ok.iter().copied().find(|i| fl[*i].1.unit == jet).or(ok.first().copied()).unwrap_or(0);
        self.ato = Some(ato);
    }

    /// Picks flight `i` of the day; the refusal's strings key when it cannot be picked.
    pub fn pick(&mut self, r: &Record, i: usize) -> Result<(), &'static str> {
        if let Some(why) = refusal(r, self, i) {
            return Err(why);
        }
        if let Some(a) = self.ato.as_mut() {
            a.pick = i;
        }
        Ok(())
    }

    /// The packages in TOT order (a window by its start), as the day resolves them.
    fn order(ato: &Ato) -> Vec<usize> {
        let mut order: Vec<usize> = (0..ato.packages.len()).collect();
        order.sort_by_key(|i| ato.packages[*i].tot_min.or(ato.packages[*i].window.map(|w| w[0])).unwrap_or(0));
        order
    }

    /// Target `t` of group `g` after what the flight saw of it (`units`: its placed units, §7.4): its units down
    /// leave the war, a hit one is damaged; a site keeps the parts it lost and is out of action only without its track
    /// radar or its launchers (`LiveUnit::out`). Its result row's (result, detail).
    fn live_target(&mut self, r: &Record, t: &Target, units: &[&LiveUnit]) -> (&'static str, Value) {
        let st = self.targets.get_mut(&t.id).expect("every target has a state");
        let before = st.left;
        if before == 0 {
            // Already down by a flight resolved before this one today: nothing left to hit.
            return ("missed", Value::Null);
        }
        let down = (units.iter().filter(|u| u.down()).count() as u32).min(before);
        let hit = units.iter().any(|u| u.touched());
        st.left -= down;
        let met = before.min(units.len() as u32);
        let res = if t.count > 1 {
            if met > 0 && down * 2 >= met {
                "destroyed"
            } else if down > 0 || hit {
                "damaged"
            } else {
                "missed"
            }
        } else if down > 0 {
            "destroyed"
        } else if hit {
            if t.kind == "site" {
                st.damaged |= units.iter().any(|u| u.out);
                st.parts_lost.extend(units.iter().flat_map(|u| &u.gone));
                st.parts_lost.sort_unstable();
                st.parts_lost.dedup();
            } else {
                st.damaged = true;
            }
            st.repair_days = r.rules.repair_days;
            "damaged"
        } else {
            "missed"
        };
        if res != "missed" {
            st.hit_day = self.day;
        }
        (res, if t.count > 1 { json!({"of": [down, met]}) } else { Value::Null })
    }

    /// Package `pi` of `ato` flown (§7.2): each flight by numbers with its own draws (seeded by the day and the
    /// flight, so a package resolves the same before the flight, `project`, and after it), the picked flight from
    /// what it did in the air when `live` (§7.3: inside the bubble nothing is rolled).
    fn fly_package(&mut self, r: &Record, ato: &Ato, pi: usize, live: Option<&Live>, d: &mut Day) {
        let ru = &r.rules;
        let p = &ato.packages[pi];
        let (nums, start) = (ato.numbers(), ato.starts()[pi]);
        // The picked flight's jets lost in the air and their crews missing, whatever its task (§7.4: the next day's
        // intel is not modelled).
        if let Some(l) = live
            && let Some(f) = ato.pick.checked_sub(start).and_then(|i| p.flights.get(i))
        {
            let lost = (l.jets.iter().filter(|j| j.lost).count() as u32).min(f.count);
            let sq = self.squadrons.entry(f.squadron.clone()).or_default();
            sq.jets_lost += lost;
            sq.crews_missing += lost;
            d.jets_lost += lost;
            d.missing += lost;
        }
        if !matches!(p.task.as_str(), "strike" | "sead" | "hunt") {
            return;
        }
        let g = r.groups.iter().find(|g| g.id == p.group);
        let area = g.map(|g| g.area.clone()).unwrap_or_default();
        if let Some(a) = r.areas.get(&area)
            && !d.areas.iter().any(|x| x["id"] == area.as_str())
        {
            d.areas.push(json!({"id": area, "name": a.name, "lat": a.lat, "lon": a.lon}));
        }
        // The exposure: the area's sites that can fire, less once suppressed today (§7.2).
        let sites = r
            .groups
            .iter()
            .filter(|x| x.area == area && x.set == "air_defence")
            .flat_map(|x| &x.targets)
            .filter(|t| t.kind == "site" && self.fires(t))
            .count() as f64;
        // Each target's units as the package comes to it, and the flights that strike it.
        let shares: HashMap<&String, (u32, u32)> = p
            .flights
            .iter()
            .flat_map(|f| &f.targets)
            .map(|t| {
                let n = p.flights.iter().filter(|f| f.targets.contains(t)).count() as u32;
                (t, (self.targets.get(t).map_or(0, |s| s.left), n))
            })
            .collect();
        let mut rows = vec![];
        for (fi, f) in p.flights.iter().enumerate() {
            let gi = start + fi;
            let row = |name: &Text, result: &str, detail: Value| json!({"n": [nums[gi]], "picked": gi == ato.pick, "name": name, "result": result, "detail": detail});
            if let Some(l) = live.filter(|_| gi == ato.pick) {
                // The flight's own: every unit it met by its campaign id, its targets first.
                let mut ids: Vec<&str> = f.targets.iter().map(String::as_str).collect();
                for u in &l.units {
                    if !ids.contains(&u.id.as_str()) && u.touched() {
                        ids.push(&u.id);
                    }
                }
                for tid in ids {
                    let Some((_, t)) = r.target(tid) else { continue };
                    if t.kind != "launchers" && self.targets.get(tid).is_none_or(|s| s.left == 0) {
                        // Destroyed before the flight came to it: no row of its own.
                        continue;
                    }
                    let units: Vec<&LiveUnit> = l.units.iter().filter(|u| u.id == tid).collect();
                    if units.is_empty() && t.kind == "launchers" {
                        // None of its launchers out on the flight's sortie (`mission`): not searched.
                        continue;
                    }
                    let (result, detail) = self.live_target(r, t, &units);
                    let (lat, lon) = t.at();
                    d.points.push(json!({"lat": lat, "lon": lon, "hit": result != "missed"}));
                    rows.push(row(&t.name, result, detail));
                }
                continue;
            }
            let mut rng = Rng::new(self.seed, self.day, 100 + gi as u64);
            let mut pl = ru.loss_per_site * sites;
            if r.squadron(&f.squadron).stealth {
                pl *= ru.stealth;
            }
            if d.suppressed.contains(&area) {
                pl *= ru.suppressed;
            }
            let lost = rng.count(f.count, pl);
            if lost > 0 {
                let m = rng.count(lost, ru.missing);
                let sq = self.squadrons.entry(f.squadron.clone()).or_default();
                sq.jets_lost += lost;
                sq.crews_missing += m;
                d.jets_lost += lost;
                d.missing += m;
            }
            // The launchers a flight finds and can kill in a sortie: HUNT_PER_JET a jet over its targets (inferred).
            let mut room = HUNT_PER_JET * f.count;
            for tid in &f.targets {
                let Some((_, t)) = r.target(tid) else { continue };
                let st = self.targets.get_mut(tid).expect("every target has a state");
                let before = st.left;
                if t.kind == "launchers" && before > 0 && room == 0 {
                    // Not searched: the flight's launchers were all found in its other targets.
                    continue;
                }
                let (left, flights) = shares[tid];
                if before == 0 && t.kind != "launchers" {
                    // Destroyed before the flight came to it: no row of its own.
                    continue;
                }
                let (lat, lon) = t.at();
                let (result, detail) = if before == 0 {
                    ("missed", Value::Null)
                } else if t.mobile && rng.chance(ru.moves) {
                    d.moves.push(json!({"name": t.name, "kind": t.kind}));
                    ("missed", json!({"moved": true}))
                } else if t.count > 1 {
                    // The fewer launchers left, the fewer found (inferred: the last ones hide best, §3).
                    let met = if t.kind == "launchers" {
                        (room * before).div_ceil(t.count).min(before)
                    } else {
                        // Its share of the units (an airbase's shelters between two four-ships).
                        left.div_ceil(flights).min(before)
                    };
                    room -= met.min(room);
                    let k = rng.count(met, ru.kill);
                    st.left -= k;
                    let share = f64::from(k) / f64::from(met.max(1));
                    let res = if share >= 0.5 {
                        "destroyed"
                    } else if k > 0 {
                        "damaged"
                    } else {
                        "missed"
                    };
                    (res, json!({"of": [k, met]}))
                } else {
                    let x = rng.next();
                    if x < ru.single[0] {
                        st.left = 0;
                        ("destroyed", Value::Null)
                    } else if x < ru.single[0] + ru.single[1] {
                        st.damaged = true;
                        st.repair_days = ru.repair_days;
                        ("damaged", Value::Null)
                    } else {
                        ("missed", Value::Null)
                    }
                };
                if result != "missed" {
                    st.hit_day = self.day;
                }
                d.points.push(json!({"lat": lat, "lon": lon, "hit": result != "missed"}));
                rows.push(row(&t.name, result, detail));
            }
        }
        // Suppressed for the strikes after it: a site put out of action today, or none left that can fire.
        let groups = r.groups.iter().filter(|x| x.area == area && x.set == "air_defence");
        let sites: Vec<&Target> = groups.flat_map(|x| &x.targets).filter(|t| t.kind == "site").collect();
        if p.task == "sead"
            && (sites.iter().any(|t| self.targets[&t.id].hit_day == self.day && !self.fires(t))
                || !sites.iter().any(|t| self.fires(t)))
        {
            d.suppressed.push(area);
        }
        d.rows_by.insert(pi, rows);
    }

    /// The suppression flights (`true`) that go ahead of package `pi`, or the packages (`false`) that follow it when it
    /// is one: the same area's, by TOT.
    fn beside(r: &Record, ato: &Ato, pi: usize, ahead: bool) -> Vec<usize> {
        let area = |p: &Package| r.groups.iter().find(|g| g.id == p.group).map(|g| &g.area);
        let sead = |p: &Package| p.flights.iter().any(|f| f.task == "sead");
        let me = &ato.packages[pi];
        let mut out = vec![];
        for (i, p) in ato.packages.iter().enumerate() {
            let (first, then) = if ahead { (p, me) } else { (me, p) };
            if area(me).is_some() && area(p) == area(me) && sead(first) && !sead(then) && first.tot_min < then.tot_min {
                out.push(i);
            }
        }
        out
    }

    /// The war as the picked flight reaches its target's area (§7 step 4): every package whose TOT comes before its
    /// take-off, and the suppression flights ahead of it, flown by numbers, on a copy. A day's mission is written from
    /// it (`mission`); the war itself changes only when the flight ends (`resolve`), so a flight quit writes nothing
    /// (§7.4).
    pub fn project(&self, r: &Record) -> State {
        let mut s = self.clone();
        let Some(ato) = self.ato.clone() else { return s };
        let (mine, take) = ato.flights().get(ato.pick).map_or((0, 0), |(pi, f)| (*pi, f.takeoff_min));
        let ahead = State::beside(r, &ato, mine, true);
        let mut d = Day::default();
        for pi in State::order(&ato) {
            let p = &ato.packages[pi];
            if p.tot_min.or(p.window.map(|w| w[0])).unwrap_or(0) < take || ahead.contains(&pi) {
                s.fly_package(r, &ato, pi, None, &mut d);
            }
        }
        s
    }

    /// The day after the flight (§7 steps 4–8): every package in TOT order, by numbers but for the picked flight when
    /// `live` (what it did in the air, §7.4), the enemy's day, the night's repairs, the goals. Its results (also kept
    /// in `results`); the day moves on.
    pub fn resolve(&mut self, r: &Record, live: Option<&Live>) -> Value {
        let ru = &r.rules;
        let Some(ato) = self.ato.clone() else { return Value::Null };
        let day = self.day;
        let mut rng = Rng::new(self.seed, day, 2);
        let nums = ato.numbers();
        let starts = ato.starts();
        let mut d = Day::default();
        for pi in State::order(&ato) {
            self.fly_package(r, &ato, pi, live, &mut d);
        }
        let Day { mut rows_by, moves, points, areas, jets_lost, missing, .. } = d;
        // The enemy's day (§7 step 7, §14): the launchers standing fire, the drones fly; the CAP, then the layers.
        let (missiles, drones) = self.salvo_size(r, ato.salvo());
        self.enemy_missiles -= f64::from(missiles);
        self.enemy_drones -= f64::from(drones);
        // The CAP stations share the drones; each drone meets one station's jets on station, a chance per pair
        // (§14: a four-ship on station twice a pair's).
        let caps: Vec<usize> = (0..ato.packages.len()).filter(|i| ato.packages[*i].task == "cap").collect();
        let n = caps.len() as u32;
        let cap_met: Vec<u32> = (0..n).map(|i| drones / n + u32::from(i < drones % n)).collect();
        let pick_pkg = ato.flights().get(ato.pick).map(|x| x.0);
        let cap_down: Vec<u32> = caps
            .iter()
            .zip(&cap_met)
            .map(|(pi, met)| {
                let pairs = ato.packages[*pi].flights.iter().map(|f| f.count).max().unwrap_or(0) as f64 / 2.0;
                // The picked CAP flight's share is what it did in the air; the station's other turns by numbers.
                let (flown, down) = match live.and_then(|l| l.cap.as_ref()).filter(|_| pick_pkg == Some(*pi)) {
                    Some(c) => (c.met.min(*met), c.met.saturating_sub(c.passed).min(*met)),
                    None => (0, 0),
                };
                down + rng.count(met - flown, 1.0 - (1.0 - ru.cap_kill).powf(pairs))
            })
            .collect();
        let cap_kills: u32 = cap_down.iter().sum();
        let mut landed_b = 0;
        for _ in 0..missiles {
            let mut down = false;
            // Two interceptors a threat from the first layer whose stock holds (Arrow, then David's Sling), one from
            // the first with any left when both run low (§15.2).
            'pick: for (low, shots) in [(LOW_STOCK, 2.0_f64), (0.0, 1.0)] {
                for k in ["arrow", "davids_sling"] {
                    let (Some(l), Some(st)) = (r.air_defence.get(k), self.stocks.get_mut(k)) else { continue };
                    if *st >= 1.0 && *st > l.stock * low {
                        let shots = shots.min(*st);
                        *st -= shots;
                        down = rng.chance(1.0 - (1.0 - l.rate).powf(shots));
                        break 'pick;
                    }
                }
            }
            if !down {
                landed_b += 1;
            }
        }
        let mut landed_d = 0;
        for _ in cap_kills..drones {
            let mut down = false;
            if let (Some(l), Some(st)) = (r.air_defence.get("iron_dome"), self.stocks.get_mut("iron_dome"))
                && *st >= 1.0
            {
                *st -= 1.0;
                down = rng.chance(l.rate);
            }
            if !down {
                landed_d += 1;
            }
        }
        self.home_front += f64::from(landed_b) * ru.home_ballistic + f64::from(landed_d) * ru.home_drone;
        let launched = missiles + drones;
        let salvos = if launched == 0 { 0 } else { (f64::from(launched) / r.enemy.salvo).ceil() as u32 };
        // Each CAP's row (§11.4): the drones it met.
        for ((pi, met), down) in caps.iter().copied().zip(cap_met).zip(cap_down) {
            let ns: Vec<u32> = (0..ato.packages[pi].flights.len()).map(|i| nums[starts[pi] + i]).collect();
            let res = if met == 0 {
                "missed"
            } else if down * 2 >= met {
                "destroyed"
            } else if down > 0 {
                "damaged"
            } else {
                "missed"
            };
            rows_by.insert(
                pi,
                vec![json!({"n": ns, "picked": (starts[pi]..starts[pi] + ns.len()).contains(&ato.pick),
                "name": cap_target(r, &ato.packages[pi].label), "result": res, "detail": {"of": [down, met]}})],
            );
        }
        // The night (§7 step 1): repairs move on; a site repaired fires again.
        let mut repairs = vec![];
        for g in &r.groups {
            for t in &g.targets {
                let st = self.targets.get_mut(&t.id).expect("every target has a state");
                if st.left > 0 && st.repair_days > 0 {
                    st.repair_days -= 1;
                    if st.repair_days == 0 {
                        if t.kind == "site" && st.damaged {
                            repairs.push(json!({"name": t.name, "hit_day": st.hit_day}));
                        }
                        st.damaged = false;
                        st.parts_lost.clear();
                    }
                }
            }
        }
        for (k, l) in &r.air_defence {
            if let Some(st) = self.stocks.get_mut(k) {
                *st = (*st + l.resupply).min(l.stock);
            }
        }
        self.jets_lost += jets_lost;
        self.aircrew_missing += missing;
        // The goals (§8).
        let goals: BTreeMap<&str, f64> = SETS.iter().map(|s| (*s, self.goal(r, s))).collect();
        let met = r.goals.iter().all(|(k, v)| goals.get(k.as_str()).is_some_and(|g| g >= v));
        // The war runs to its last day (the ceasefire, §8); won there with the goals met, or before it when nothing
        // is left standing.
        let standing = r.groups.iter().any(|g| self.group_standing(g));
        self.status = if met && (day >= r.days || !standing) {
            "won"
        } else if self.home_front >= 1.0 || self.jets_lost >= ru.jets_limit || day >= r.days {
            "lost"
        } else {
            "in_progress"
        }
        .into();
        // The headline (§11.4): the picked flight's package and whether it hit.
        let hit =
            pick_pkg.and_then(|i| rows_by.get(&i)).is_some_and(|rows| rows.iter().any(|r| r["result"] != "missed"));
        let packages: Vec<Value> = (0..ato.packages.len())
            .filter_map(|i| {
                let p = &ato.packages[i];
                rows_by.get(&i).map(|rows| {
                    json!({"task": p.task, "label": p.label, "tot_min": p.tot_min, "window": p.window, "rows": rows})
                })
            })
            .collect();
        let stocks: BTreeMap<&String, f64> = r
            .air_defence
            .iter()
            .map(|(k, l)| (k, if l.stock > 0.0 { self.stocks.get(k).copied().unwrap_or(0.0) / l.stock } else { 0.0 }))
            .collect();
        let res = json!({
            "day": day,
            "date": r.date(day),
            "packages": packages,
            "headline": {"label": pick_pkg.map(|i| &ato.packages[i].label), "hit": hit, "salvos": salvos,
                         "landed": landed_b + landed_d},
            "enemy": {"salvos": salvos, "launched": launched, "intercepted": launched - landed_b - landed_d,
                      "landed": landed_b + landed_d, "repairs": repairs, "moves": moves,
                      "ballistic": [missiles, landed_b], "drones": [drones, landed_d]},
            "losses": {"jets": jets_lost, "aircrew": missing},
            "home_front": self.home_front.min(1.0),
            "stocks": stocks,
            "points": points,
            "areas": areas,
            "home": r.home(),
            "home_name": r.cap_area,
            "callsigns": r.callsigns,
            "status": self.status,
        });
        self.results = Some(res.clone());
        self.ato = None;
        if self.status == "in_progress" {
            self.day += 1;
            self.time_s = f64::from(self.day - 1) * 86400.0;
        }
        res
    }

    /// The readable mission (data-formats.md §5) of the picked flight (§9.3), written from the war as it takes off
    /// (`project`); None when there is no flight it can fly. The player's four-ship parked at its squadron's base;
    /// its route over the tanker's track (when the package has one) and the push point to the target steerpoint and
    /// home; the day's time, date and weather; its load (`loadouts`); and `campaign`: every unit still standing in
    /// the target's area by its campaign id, the sites by their air-defence kind and the rest by their unit record, in
    /// lat / lon, which the game compiles into the units its flight places (§7.3: the live bubble is the player's
    /// four-ship and its target's area; every other flight is resolved by numbers).
    pub fn mission(&self, r: &Record) -> Option<Value> {
        let ato = self.ato.as_ref()?;
        if refusal(r, self, ato.pick).is_some() {
            return None;
        }
        let (pi, f) = *ato.flights().get(ato.pick)?;
        let p = &ato.packages[pi];
        let ru = &r.rules;
        let world = self.project(r);
        if f.task == "cap" {
            return self.cap_mission(r, &world, p, f);
        }
        let (g0, t0) = f.targets.first().and_then(|t| r.target(t))?;
        let aim = t0.at();
        let base = r.bases.get(&f.base).map(|b| (b[0], b[1]))?;
        let (mut targets, mut sites) = (vec![], vec![]);
        let start_min = f.takeoff_min.saturating_sub(ru.taxi_min);
        let tot = p.tot_min.unwrap_or(f.takeoff_min);
        // The launchers (§9.4 item 4, docs/ai.md §29) come out of their hides one after another from TEL_OUT_S before
        // the TOT (s of the mission's clock), each with its missiles' course to Israel.
        let mut tels = 0.0;
        // The launchers out of their hides on the sortie: those the flight can kill (HUNT_PER_JET a jet).
        let mut tel_room = HUNT_PER_JET * f.count;
        let tel_out = |k: f64| (f64::from(tot.saturating_sub(start_min)) * 60.0 - TEL_OUT_S + TEL_EACH_S * k).max(0.0);
        for g in r.groups.iter().filter(|g| g.area == g0.area) {
            for t in &g.targets {
                let mut left = world.targets.get(&t.id).map_or(0, |x| x.left);
                if t.kind == "launchers" {
                    // As the numbers find them (`fly_package`): fewer as fewer are left.
                    left = (tel_room * left).div_ceil(t.count.max(1)).min(left);
                    tel_room -= left;
                }
                let (lat, lon) = t.at();
                for k in 0..left {
                    // Each unit at its own place, else the group's units in a row across the meridian, `spread_m`
                    // apart (inferred).
                    let off = (f64::from(k) - f64::from(left - 1) / 2.0) * ru.spread_m;
                    let [lat, lon, heading] = t.places.get(k as usize).copied().unwrap_or([
                        lat,
                        lon + off / (111_320.0 * lat.to_radians().cos()),
                        0.0,
                    ]);
                    let name = if left > 1 { format!("{} {}", t.name.en, k + 1) } else { t.name.en.clone() };
                    let mut u = json!({"id": t.id, "name": name, "lat": lat, "lon": lon, "heading": heading});
                    if t.mobile && t.kind == "launchers" {
                        u["tel"] = json!({"out_s": tel_out(tels), "toward": bearing((lat, lon), r.home().into())});
                        tels += 1.0;
                    }
                    if t.kind == "site" {
                        u["kind"] = json!(t.unit);
                        if !world.fires(t) {
                            u["out"] = json!(true);
                        }
                        let lost = &world.targets[&t.id].parts_lost;
                        if !lost.is_empty() {
                            u["lost"] = json!(lost);
                        }
                        sites.push(u);
                    } else {
                        u["unit"] = json!(t.unit);
                        targets.push(u);
                    }
                }
            }
        }
        // The S-300 regiment's network (docs/ai.md §15.5, ai-plan.md K6): its 64N6E2 search radar and 54K6E2 post
        // beside the area's first standing S-300 battery, over every site of the area; gone with the battery.
        let nets: Vec<Value> = sites
            .iter()
            .find(|u| u["kind"] == "s300")
            .map(|u| {
                let (lat, lon) = (u["lat"].as_f64().unwrap_or(0.0), u["lon"].as_f64().unwrap_or(0.0));
                let at = |north: f64, east: f64| {
                    json!({"lat": lat + north / 111_320.0, "lon": lon + east / (111_320.0 * lat.to_radians().cos())})
                };
                json!({"radar": at(NET_NORTH_M, 0.0), "post": at(NET_NORTH_M + 1_000.0, 1_000.0)})
            })
            .into_iter()
            .collect();
        // The area's enemy patrol (§3), facing home.
        let flights: Vec<Value> = r
            .areas
            .get(&g0.area)
            .and_then(|a| a.patrol.as_ref().map(|p| (a, p)))
            .map(|(a, p)| {
                json!({"unit": p.unit, "count": p.count, "lat": a.lat, "lon": a.lon, "alt_m": p.alt_m,
                       "heading": bearing((a.lat, a.lon), r.home().into())})
            })
            .into_iter()
            .collect();
        let dist = km(base, aim);
        // A stand-off suppression flight runs in higher and from farther out; a strike near a long-range site that can
        // fire waits for the AWACS's word at a decision point outside the site's reach.
        let decide = self.decide_km(r, f, &g0.area);
        let standoff = ru.standoff.get(&f.unit).filter(|_| f.task == "sead");
        let run_alt = standoff.map_or(ru.route_alt_m, |s| s[0]);
        let push_km = decide.unwrap_or(standoff.map_or(ru.push_km, |s| s[1]));
        // A stand-off flight against a long-range site is called home once its bombs can be away.
        let long = |id: &String| r.target(id).is_some_and(|(_, t)| ru.decide_km.contains_key(&t.unit));
        let turn = standoff.filter(|_| f.targets.iter().any(long)).map(|s| s[2]);
        let go = !r
            .groups
            .iter()
            .filter(|g| g.area == g0.area)
            .flat_map(|g| &g.targets)
            .any(|t| t.kind == "site" && ru.decide_km.contains_key(&t.unit) && world.fires(t));
        let lerp = |x: f64| (base.0 + (aim.0 - base.0) * x, base.1 + (aim.1 - base.1) * x);
        let wp = |(lat, lon): (f64, f64), alt: f64| json!({"lat": lat, "lon": lon, "alt_m": alt, "speed_kmh": ru.strike_kmh});
        // The planned times, s of the mission's clock: the tanker by the take-off, the target by the TOT with the
        // tanker's minutes between ([`takeoffs`]). The way home has none for a second refuelling: a lead that spends
        // them before the tanker flies so slowly that its wingmen come to it short of fuel.
        let leg_s = |km: f64| km / ru.strike_kmh * 3600.0;
        let tot_s = f64::from(tot.saturating_sub(start_min)) * 60.0;
        let by = |mut w: Value, s: f64| {
            w["t_s"] = json!(s.max(0.0).round());
            w
        };
        let mut route = vec![];
        let mut tanker = Value::Null;
        if p.tanker && dist > ru.tanker_track_km {
            let at = lerp(ru.tanker_track_km / dist);
            let off = f64::from(f.takeoff_min.saturating_sub(start_min)) * 60.0;
            route.push(by(wp(at, ru.route_alt_m), off + leg_s(ru.tanker_track_km)));
            tanker = json!({"kind": "kc46", "lat": at.0, "lon": at.1, "course": bearing(base, aim)});
        }
        let push = lerp(((dist - push_km) / dist).max(0.0));
        route.push(by(wp(push, run_alt), tot_s - leg_s(push_km.min(dist))));
        let mut tgt = by(wp(aim, run_alt), tot_s);
        tgt["target"] = json!(true);
        route.push(tgt);
        // Back at the cruise height to the descent point (a home leg flown at the landing waypoint's height burned the
        // reserve before the base: crates/iaf-ai/tests/lead.rs), then the base, low for the join-up and the circuit
        // (inferred).
        if dist > DESCENT_KM {
            route.push(by(wp(lerp(DESCENT_KM / dist), ru.route_alt_m), tot_s + leg_s(dist - DESCENT_KM)));
        }
        let mut home = by(wp(base, 1500.0), tot_s + leg_s(dist));
        home["land"] = json!(true);
        route.push(home);
        let weather = match ato.weather.as_str() {
            "clear" => "clear",
            _ => "light",
        };
        let base_name = f.base.split('_').map(cap).collect::<Vec<_>>().join(" ");
        let cs = r.callsigns.get("fighter").cloned().unwrap_or_default();
        let names = |lang: fn(&Text) -> &String| {
            f.targets.iter().filter_map(|t| r.target(t)).map(|(_, t)| lang(&t.name).clone()).collect::<Vec<_>>()
        };
        let (en_t, he_t) = (names(|t| &t.en).join("; "), names(|t| &t.he).join("; "));
        let hm = |m: u32| format!("{:02}:{:02}", m / 60, m % 60);
        // A hunt, or a strike on a launcher group (an ATO saved before the hunt task): the launchers drive.
        let hunt = f.task == "hunt" || g0.set == "launchers";
        let mut purpose_en = format!(
            "Day {}: lead {} 1, four {}s, {} {}: {}. TOT {}.",
            self.day,
            cs.en,
            f.code,
            if hunt { "on a launcher hunt at" } else { "against" },
            p.label.en,
            en_t,
            hm(tot)
        );
        let mut purpose_he = format!(
            "יום {}: הובלת {} 1, רביעיית {}, {}{}: {}. זמ\"מ {}.",
            self.day,
            cs.he,
            f.code,
            if hunt { "לציד משגרים ב" } else { "לתקיפה ב" },
            p.label.he,
            he_t,
            hm(tot)
        );
        if self.day == 1 {
            // Day 1's opening briefing names the prologue as the story's start (§13.4).
            purpose_en.insert_str(
                0,
                "It began with The Great Drone Night, 13–14 April 2024. Today the strikes inside Iran begin. ",
            );
            purpose_he.insert_str(
                0,
                "הכול התחיל בליל הכטב\"מים הגדול, 13–14 באפריל 2024. היום מתחילות התקיפות בעומק איראן. ",
            );
        }
        let [sites_en, sites_he] = self.sites_text(r, &g0.area);
        purpose_en += &sites_en;
        purpose_he += &sites_he;
        // Who goes ahead to suppress the air defences, or who comes after the suppression.
        let (nums, starts) = (ato.numbers(), ato.starts());
        let list = |i: usize, name: &str| {
            let fl = ato.packages[i].flights.iter().enumerate();
            fl.map(|(k, f)| format!("{name} {} ({} × {})", nums[starts[i] + k], f.count, f.code))
                .collect::<Vec<_>>()
                .join(", ")
        };
        for i in State::beside(r, ato, pi, true) {
            let at = hm(ato.packages[i].tot_min.unwrap_or(0));
            purpose_en += &format!(" Ahead of you, TOT {at}: {}, to suppress the air defences there.", list(i, &cs.en));
            purpose_he += &format!(" לפניכם, זמ\"מ {at}: {}, לדיכוי הנ\"מ באזור.", list(i, &cs.he));
        }
        for i in State::beside(r, ato, pi, false) {
            let q = &ato.packages[i];
            let at = hm(q.tot_min.unwrap_or(0));
            purpose_en += &format!(
                " After you, TOT {at}: {}, against {}. A site without its radar cannot fire at them.",
                list(i, &cs.en),
                q.label.en
            );
            purpose_he += &format!(
                " אחריכם, זמ\"מ {at}: {}, לתקיפה ב{}. סוללה ללא מכ\"ם לא תירה עליהם.",
                list(i, &cs.he),
                q.label.he
            );
        }
        let via_en = if tanker.is_null() { String::new() } else { format!("the tanker over {}, ", r.tanker_area.en) };
        let via_he = if tanker.is_null() {
            String::new()
        } else {
            format!("מטוס התדלוק מעל {}, ", r.tanker_area.he)
        };
        let (aim_en, aim_he) = if hunt {
            (
                format!(
                    "The launchers hide in their tunnels by the target steerpoint and come out to fire from about \
                     {} minutes before the TOT: find them in the open with the targeting pod and strike them there.",
                    TEL_OUT_S as u32 / 60
                ),
                format!(
                    "המשגרים מסתתרים במנהרות ליד נקודת הציון של המטרה ויוצאים לשגר מכ-{} דקות לפני זמ\"מ: יש לאתר \
                     אותם בשטח הפתוח בפוד הייעוד ולתקוף אותם שם.",
                    TEL_OUT_S as u32 / 60
                ),
            )
        } else if standoff.is_some() {
            let call_en = turn.map(|km| format!(": the AWACS calls \"vector, home plate\" at {km} km"));
            let call_he = turn.map(|km| format!(": הבקר האווירי מודיע \"כיוון, בסיס האם\" ב-{km} ק\"מ"));
            let (call_en, call_he) = (call_en.unwrap_or_default(), call_he.unwrap_or_default());
            (
                format!(
                    "Each GPS bomb has its own aim point in the site, the track radar first. On the run-in hold 500 knots \
                 true or more. On WPN-S set QTY to 8, and at IN RNG hold the release until all are away, so the bays \
                 are open only for seconds. Order the flight to attack your target and turn for home at once, before \
                 70 km{call_en}."
                ),
                format!(
                    "לכל פצצת GPS נקודת מכוון משלה בסוללה, ומכ\"ם העקיבה ראשון. בגישה יש לשמור על 500 קשר אמיתית ומעלה. \
                 ב-WPN-S יש לקבוע QTY על 8, וב-IN RNG להחזיק את לחצן ההטלה עד שכולן משתחררות, כדי שתאי החימוש \
                 ייפתחו לשניות בלבד. יש להורות למבנה לתקוף את המטרה ולפנות מיד הביתה, לפני 70 ק\"מ{call_he}."
                ),
            )
        } else {
            (
                "The GPS bombs aim at the target steerpoint.".to_string(),
                "פצצות ה-GPS מכוונות לנקודת הציון של המטרה.".to_string(),
            )
        };
        let again = !tanker.is_null() && ru.again(&f.unit, dist);
        let (home_en, home_he) = if again {
            (
                format!("On the way home the flight refuels again at the tanker over {}. ", r.tanker_area.en),
                format!("בדרך הביתה המבנה מתדלק שוב ממטוס התדלוק מעל {}. ", r.tanker_area.he),
            )
        } else {
            Default::default()
        };
        let (point_en, point_he, call_en, call_he) = if decide.is_some() {
            (
                "decision point",
                "נקודת ההחלטה",
                "At the decision point the AWACS calls: \"vector, target\" means that the S-300 is out of action, go in; \
                 \"vector, home plate\" means that it can still fire, go home with the bombs. ",
                "בנקודת ההחלטה מתקבלת קריאה מהבקר האווירי: \"כיוון, מטרה\" - סוללת ה-S-300 מושבתת, יש להמשיך למטרה; \
                 \"כיוון, בסיס האם\" - הסוללה עדיין כשירה לירי, יש לחזור הביתה עם הפצצות. ",
            )
        } else {
            ("push point", "נקודת היציאה", "", "")
        };
        let how_en = format!(
            "Cold at the parking spot: start up, taxi and take off at {}; the wingmen follow. The route: {}the \
             {point_en} {push_km} km short of the target, the target steerpoint, home. {call_en}{aim_en} {home_en}\
             The flight counts once you land and stop, or are lost; leaving it before then, the day stays open.",
            hm(f.takeoff_min),
            via_en
        );
        let how_he = format!(
            "בעמדת החניה, במטוס קר: התנעה, הסעה והמראה ב-{}; המספרים אחרי המוביל. המסלול: {}{point_he} {push_km} ק\"מ לפני המטרה, \
             נקודת הציון של המטרה, חזרה הביתה. {call_he}{aim_he} {home_he}הטיסה נספרת בנחיתה ועצירה, \
             או באבדן המטוס; יציאה לפני כן משאירה את היום פתוח.",
            hm(f.takeoff_min),
            via_he
        );
        // The mission's start task (data-formats.md §5): a SEAD or hunt flight is a strike flight in the air.
        let task = if matches!(f.task.as_str(), "sead" | "hunt") { "strike" } else { f.task.as_str() };
        // The sites the flight is sent against: its GPS bombs' aim points (range.gd), and the AWACS's word (`decision`).
        let mine: Vec<&String> =
            f.targets.iter().filter(|id| r.target(id).is_some_and(|(_, t)| t.kind == "site")).collect();
        let decide =
            decide.map(|km| (km, go)).or(turn.map(|km| (km, false))).map(|(km, go)| json!({"km": km, "go": go}));
        let src = "campaign";
        Some(json!({
            "id": "campaign_day",
            "menu_id": CAMPAIGN_MENU_ID,
            "category": "campaign",
            "title": {"en": format!("Day {}: {}", self.day, p.label.en), "he": format!("יום {}: {}", self.day, p.label.he)},
            "briefing": {"purpose": {"en": purpose_en, "he": purpose_he}, "how": [{"at": "start", "en": how_en, "he": how_he}]},
            "win": {"en": "Flight over.", "he": "הטיסה הסתיימה."},
            "lose": {"en": "Flight over.", "he": "הטיסה הסתיימה."},
            "time": hm(start_min),
            "date": r.date(self.day),
            "weather": weather,
            "wind_kt": 0,
            "wind_from": 0,
            "start": {"unit": f.unit, "base": base_name, "at": "parking", "count": f.count, "task": task, "elevation_m": 0},
            "route": route,
            "loadout": r.loadouts.get(&r.load_key(|k| r.loadouts.contains_key(k), &f.task, &p.group, &f.unit)),
            "flights": [],
            "targets": [],
            "sam_sites": [],
            "tanker": tanker,
            "campaign": {"id": r.id, "day": self.day, "task": f.task, "targets": targets, "sites": sites, "nets": nets,
                         "flights": flights, "aim": mine, "decide": decide},
            "sources": {"time": src, "date": src, "weather": src, "wind_kt": "inferred", "wind_from": "inferred",
                        "start.elevation_m": src, "route": src, "loadout": src, "campaign": src},
            "notes": {"": "written by the campaign from the war state for the day's picked flight (crates/iaf-campaign State::mission)"},
            "footnotes": {src: "the campaign's day (modern-iaf/docs/campaign-plan.md §9.3): the ATO's flight, its times and the war state's units, from the campaign record's figures"},
        }))
    }

    /// The CAP four-ship's mission of package `p` (§14): its station's raid (the prologue's flow, data-formats.md §5
    /// `raid`) with the drones the station meets in its turn, as salvos of Shahed-136s from the station's entries to
    /// its aim; the four-ship cold at its base, its route the station and home. `world` is the war as it takes off.
    fn cap_mission(&self, r: &Record, world: &State, p: &Package, f: &Flight) -> Option<Value> {
        let ato = self.ato.as_ref()?;
        let st = station(r, &p.label)?;
        let ru = &r.rules;
        let base = r.bases.get(&f.base).map(|b| (b[0], b[1]))?;
        // The drones the station meets in this turn: the day's share of the stations, of its turns (4 to 30: a
        // sector the four-ship's missiles and guns can stop, as the prologue's; inferred).
        let (_, drones) = world.salvo_size(r, ato.salvo());
        let stations = ato.packages.iter().filter(|x| x.task == "cap").count().max(1) as u32;
        let turns = p.flights.len().max(1) as u32;
        let n = (drones.div_ceil(stations).div_ceil(turns)).clamp(4, 30);
        let mut raid = st.raid.clone();
        raid["home"] = json!({"lat": base.0, "lon": base.1});
        let mut waves = vec![];
        let (mut left, mut k) = (n, 0usize);
        while left > 0 {
            let c = left.min(6);
            let e = st.entries[k % st.entries.len().max(1)];
            waves.push(json!({"id": format!("{}", k + 1), "at_s": 1800 + 300 * k, "unit": "SHAHED-136", "count": c,
                "interval_s": 20, "route": [e, st.aim_at], "call": ["AWX_LOW", "AWX_DRONES"], "target": st.aim,
                "layer": st.layer}));
            left -= c;
            k += 1;
        }
        raid["waves"] = json!(waves);
        let at = (st.raid["station"]["lat"].as_f64()?, st.raid["station"]["lon"].as_f64()?);
        let wp = |(lat, lon): (f64, f64), alt: f64| json!({"lat": lat, "lon": lon, "alt_m": alt, "speed_kmh": ru.cruise_kmh});
        let mut home = wp(base, 1500.0);
        home["land"] = json!(true);
        let hm = |m: u32| format!("{:02}:{:02}", m / 60, m % 60);
        let cs = r.callsigns.get("fighter").cloned().unwrap_or_default();
        let base_name = f.base.split('_').map(cap).collect::<Vec<_>>().join(" ");
        let purpose_en = format!(
            "Day {}: lead {} 1, four {}s, on CAP · {}: {}. Iran's salvo is coming; stop the drones that reach your \
             sector.",
            self.day, cs.en, f.code, st.label.en, st.target.en
        );
        let purpose_he = format!(
            "יום {}: הובלת {} 1, רביעיית {}, בפטרול · {}: {}. מטח מאיראן בדרך; יש ליירט את הכטב\"מים שמגיעים לגזרה.",
            self.day, cs.he, f.code, st.label.he, st.target.he
        );
        let how_en = format!(
            "Cold at the parking spot: start up, taxi and take off at {}; the wingmen follow. Fly to the CAP station \
             and hold there; the AWACS calls the drones. The flight counts once you land and stop, or are lost; \
             leaving it before then, the day stays open.",
            hm(f.takeoff_min)
        );
        let how_he = format!(
            "בעמדת החניה, במטוס קר: התנעה, הסעה והמראה ב-{}; המספרים אחרי המוביל. טיסה לנקודת הפטרול והחזקה בה; \
             הבקר האווירי מכוון אל הכטב\"מים. הטיסה נספרת בנחיתה ועצירה, או באבדן המטוס; יציאה לפני כן משאירה את \
             היום פתוח.",
            hm(f.takeoff_min)
        );
        let src = "campaign";
        Some(json!({
            "id": "campaign_day",
            "menu_id": CAMPAIGN_MENU_ID,
            "category": "campaign",
            "title": {"en": format!("Day {}: CAP · {}", self.day, st.label.en), "he": format!("יום {}: פטרול · {}", self.day, st.label.he)},
            "briefing": {"purpose": {"en": purpose_en, "he": purpose_he}, "how": [{"at": "start", "en": how_en, "he": how_he}]},
            "win": {"en": "No drone passed your sector.", "he": "אף כטב\"ם לא עבר את הגזרה."},
            "lose": {"en": "Flight over.", "he": "הטיסה הסתיימה."},
            "time": hm(f.takeoff_min.saturating_sub(ru.taxi_min)),
            "date": r.date(self.day),
            "weather": if ato.weather == "clear" { "clear" } else { "light" },
            "wind_kt": 0,
            "wind_from": 0,
            "start": {"unit": f.unit, "base": base_name, "at": "parking", "count": f.count, "task": "cap", "elevation_m": 0},
            "route": [wp(at, ru.route_alt_m), home],
            "loadout": r.loadouts.get(&format!("cap.{}", f.unit)),
            "flights": [],
            "targets": [],
            "sam_sites": [],
            "tanker": Value::Null,
            "raid": raid,
            "campaign": {"id": r.id, "day": self.day, "task": "cap", "targets": [], "sites": []},
            "sources": {"time": src, "date": src, "weather": src, "wind_kt": "inferred", "wind_from": "inferred",
                        "start.elevation_m": src, "route": src, "loadout": src, "raid": src, "campaign": src},
            "notes": {"": "written by the campaign from the war state for the day's picked CAP flight (crates/iaf-campaign State::mission)"},
            "footnotes": {src: "the campaign's day (modern-iaf/docs/campaign-plan.md §9.3, §14): the station's raid and the day's drones, from the campaign record's figures"},
        }))
    }

    /// The Campaign screen's card and panel for this war (§11.1).
    pub fn summary(&self, r: &Record) -> Value {
        let goals: Vec<Value> = SETS.iter().map(|s| json!({"set": s, "share": self.goal(r, s)})).collect();
        json!({"status": self.status, "day": self.day, "date": r.date(self.day), "prologue_flown": self.prologue_flown,
               "goals": goals, "jets_lost": self.jets_lost, "aircrew_missing": self.aircrew_missing,
               "home_front": self.home_front.min(1.0)})
    }

    /// The day screen (§11.2–§11.3): the ATO's packages with each flight's callsign number, its facts and refusal.
    pub fn day_view(&self, r: &Record) -> Value {
        let Some(ato) = &self.ato else { return Value::Null };
        let nums = ato.numbers();
        let mut i = 0;
        let mut packages = vec![];
        for p in &ato.packages {
            let mut flights = vec![];
            for f in &p.flights {
                let sq = r.squadron(&f.squadron);
                // The threats on its route: the sites that can fire in reach of its target area (§11.2).
                let from = r.bases.get(&f.base).copied().unwrap_or(r.home());
                let to = f.targets.first().and_then(|t| r.target(t)).map(|(_, t)| t.at());
                let (area, target) = match p.task.as_str() {
                    "cap" => (None, cap_target(r, &p.label)),
                    "tanker" => (None, r.tanker_area.clone()),
                    _ => {
                        let t = f.targets.first().and_then(|t| r.target(t));
                        (t.map(|(g, _)| g.area.clone()), t.map(|(_, t)| t.name.clone()).unwrap_or_default())
                    }
                };
                let threats: Vec<Value> = r
                    .groups
                    .iter()
                    .filter(|g| Some(&g.area) == area.as_ref() && g.set == "air_defence")
                    .flat_map(|g| &g.targets)
                    .filter(|t| t.kind == "site" && self.fires(t))
                    .map(|t| {
                        let (lat, lon) = t.at();
                        json!({"site": t.site, "last_seen": if t.mobile && self.day > 1 { self.day - 1 } else { 0 },
                               "lat": lat, "lon": lon, "range_km": t.range_km})
                    })
                    .collect();
                let load = r.loads.get(&r.load_key(|k| r.loads.contains_key(k), &f.task, &p.group, &f.unit));
                flights.push(json!({
                    "i": i, "n": nums[i], "kind": if f.task == "tanker" { "tanker" } else { "fighter" },
                    "unit": f.unit, "code": f.code, "base": f.base, "count": f.count, "task": f.task,
                    "takeoff_min": f.takeoff_min, "target": target, "route_km": p.route_km, "tanker": p.tanker,
                    "threats": threats, "load": load, "from": from, "to": to.map(|(a, b)| [a, b]), "jets_ready": self.ready(r, &f.squadron).0.min(f.count),
                    "pickable": sq.player && f.count == 4, "refusal": refusal(r, self, i), "picked": i == ato.pick,
                }));
                i += 1;
            }
            packages.push(json!({"task": p.task, "label": p.label, "tot_min": p.tot_min, "window": p.window,
                                 "flights": flights}));
        }
        let tanker_n = nums.iter().zip(ato.flights()).find(|(_, (_, f))| f.task == "tanker").map(|(n, _)| *n);
        json!({"day": self.day, "date": r.date(self.day), "weather": ato.weather, "flights": i, "pick": ato.pick,
               "defensive": ato.defensive,
               "packages": packages, "tanker_n": tanker_n, "callsigns": r.callsigns})
    }
}

// Howard Hinnant's civil-date conversions (days since 1970-01-01); `civil_from_days` also dates telemetry.
fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let doy = (153 * (m + if m > 2 { -3 } else { 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146097 + doe - 719468
}

/// (year, month, day) of `z` days since 1970-01-01.
pub fn civil_from_days(z: i64) -> (i64, i64, i64) {
    let z = z + 719468;
    let era = z.div_euclid(146097);
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    (yoe + era * 400 + i64::from(m <= 2), m, d)
}

/// A strike day's descent point short of the base on the way home (§9.3), km: the home leg is flown at the cruise
/// height to it (inferred: 6 km of height over it at about 3°).
const DESCENT_KM: f64 = 100.0;
/// A four-ship's time at the tanker on the way out, min, and the tanker's on its track before the first flight comes to
/// it and after the last one has (the longest refuelling and a flight behind its plan). Both from the refuelling flown in
/// crates/iaf-ai/tests/refuel_queue.rs, which holds them to it.
const REFUEL_MIN: f64 = 40.0;
const TANKER_MARGIN_MIN: f64 = 75.0;
/// A network's search radar this far north of its S-300 battery, its post 1 km beyond and east (m; inferred, as free
/// combat's layout: iaf_ai::free_combat NET_SIDE).
const NET_NORTH_M: f64 = 3_000.0;
/// The first launcher leaves its hide this long before the TOT, the next ones this long apart (s): with the drive and
/// the set-up (docs/ai.md §29: about 1,030 s across country, then 600 s) the first launch comes about 3 minutes
/// before the TOT and the next ones every 4 minutes after it, in the flight's time over the kill box (inferred).
const TEL_OUT_S: f64 = 1800.0;
/// The launchers a jet finds and can kill in a sortie (inferred: campaign-plan.md §9.4 item 4).
const HUNT_PER_JET: u32 = 2;
/// A launcher group's count before 13 December 2026 (four in each), for a war saved then (`State::fit`).
const LAUNCHERS_BEFORE: u32 = 4;
/// An interceptor stock's share under which it fires one a threat (campaign-plan.md §15.2; inferred).
const LOW_STOCK: f64 = 0.15;
const TEL_EACH_S: f64 = 240.0;

/// The menu id of the day's generated mission (`State::mission`; ours from 2000, data-formats.md §5).
pub const CAMPAIGN_MENU_ID: u32 = 2190;

/// The flight stopped on the ground below this speed (kt), as the prologue's (raid.gd STOP_KT).
pub const STOP_KT: f64 = 3.0;

/// The day's flight is over (§7.4): the player's jet has flown and is stopped on the ground, or it is lost. `facts`
/// {airborne (it has flown), on_ground, speed_kt, lost}.
pub fn sortie_over(facts: &Value) -> bool {
    let stopped = facts["on_ground"] == true && facts["speed_kt"].as_f64().is_some_and(|v| v < STOP_KT);
    facts["lost"] == true || (facts["airborne"] == true && stopped)
}

/// The AWACS's word at a strike's decision point (`decide`: the mission's `campaign.decide` {km, go}), unasked, once the
/// jet is `km` km or less from its target: the request the controller answers (docs/ai.md §24.2), "vector_target" (the
/// long-range site is out: go in) or "vector_home" (it can still fire: go home). None: not there yet, or no such point.
pub fn decision(decide: &Value, km: f64) -> Option<&'static str> {
    let at = decide["km"].as_f64()?;
    (km <= at).then_some(if decide["go"] == true { "vector_target" } else { "vector_home" })
}

/// The debrief record of the day's flight (the debrief page's checks, reasons and strings, as a raid's): the picked
/// flight's rows of the day's `results` (`State::resolve`), each target's units down of those placed, and its jets
/// lost, of what it did (`live`; the player's jet first). A pass: a target of it hit; on a CAP day (`live.cap`),
/// no drone passed the flight's sector.
pub fn debrief(results: &Value, live: &Live) -> Value {
    let mut checks = vec![];
    let mut hit = false;
    let rows =
        results["packages"].as_array().into_iter().flatten().flat_map(|p| p["rows"].as_array().into_iter().flatten());
    for row in rows.filter(|row| row["picked"] == true) {
        // A CAP day's check is the flight's own sector (the station's row also counts its other turns by numbers).
        let (ok, down, of) = match &live.cap {
            Some(c) => (c.passed == 0, u64::from(c.met.saturating_sub(c.passed)), u64::from(c.met)),
            None => match row["detail"]["of"].as_array() {
                Some(a) => (row["result"] != "missed", a[0].as_u64().unwrap_or(0), a[1].as_u64().unwrap_or(0)),
                None => (row["result"] != "missed", u64::from(row["result"] == "destroyed"), 1),
            },
        };
        hit |= ok;
        checks.push(json!({"mark": if ok { "ok" } else { "warn" }, "label": row["name"],
            "target": {"value": of}, "flown": {"value": down}}));
    }
    let lost = live.jets.iter().filter(|j| j.lost).count();
    checks.push(json!({"mark": if lost == 0 { "ok" } else { "warn" },
        "label": {"en": "Jets lost", "he": "מטוסים שאבדו"}, "target": {"value": 0}, "flown": {"value": lost}}));
    let me_lost = live.jets.first().is_some_and(|j| j.lost);
    let (mut reasons, mut en, mut he) = (vec![], serde_json::Map::new(), serde_json::Map::new());
    if !hit && live.cap.is_some() {
        reasons.push("passed");
        en.insert("passed".into(), json!("Drones passed your sector."));
        he.insert("passed".into(), json!("כטב\"מים עברו את הגזרה."));
    } else if !hit {
        reasons.push("missed");
        en.insert("missed".into(), json!("No target of the flight was hit."));
        he.insert("missed".into(), json!("אף מטרה של המבנה לא נפגעה."));
    }
    if me_lost {
        reasons.push("lost");
        en.insert("lost".into(), json!("Your jet was lost. The campaign goes on; the sortie is in your logbook."));
        he.insert("lost".into(), json!("המטוס אבד. המערכה נמשכת; הגיחה נרשמה ביומן הטיסות."));
    }
    json!({"pass": hit, "kind": "campaign", "checks": checks, "reasons": reasons, "strings": {"en": en, "he": he},
           "items": [], "day": results["day"], "lost": me_lost})
}

/// The true bearing from `a` to `b` (lat, lon in degrees), 0..360.
fn bearing(a: (f64, f64), b: (f64, f64)) -> f64 {
    let (la1, la2, dlo) = (a.0.to_radians(), b.0.to_radians(), (b.1 - a.1).to_radians());
    let y = dlo.sin() * la2.cos();
    let x = la1.cos() * la2.sin() - la1.sin() * la2.cos() * dlo.cos();
    y.atan2(x).to_degrees().rem_euclid(360.0)
}

/// The drones a CAP package meets: its station's, else the record's (an ordinary day's pair over Israel).
fn cap_target(r: &Record, label: &Text) -> Text {
    station(r, label).map_or_else(|| r.cap_target.clone(), |s| s.target.clone())
}

/// The CAP station a package of label `label` mans, with its mission (§14); None for an ordinary day's pairs.
fn station<'a>(r: &'a Record, label: &Text) -> Option<&'a Station> {
    r.cap_stations.iter().find(|s| s.label.en == label.en && s.raid.is_object())
}

/// `w` with its first letter upper case ("ramat" → "Ramat").
fn cap(w: &str) -> String {
    let mut c = w.chars();
    c.next().map_or_else(String::new, |f| f.to_uppercase().chain(c).collect())
}
