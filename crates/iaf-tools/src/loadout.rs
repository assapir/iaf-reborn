//! Modern IAF's loadout editor (modern-iaf/docs/front-end.md §10, data-formats.md §3): the stores a pilot hangs on the
//! jet's stations on the briefing's Arming page. A loadout is real station number → the store's id (its weapon
//! record's) and how many hang there (a rack's: three Mk 82 on a TER); the unit record's `allowed` says which stores
//! each station takes and how many, its `pylons` the default. `IafBriefing` hands these rules to `menu/front_end.gd`;
//! `pilot_log` keeps each pilot's per jet.

pub use iaf_avionics::gps::PreAim;
use iaf_avionics::stores::{CENTRELINE, CHIN_LEFT, STATIONS, pylon_index};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::path::Path;

/// Real station number → (the store's id, how many hang there).
pub type Loadout = BTreeMap<u32, (String, u32)>;

/// The record's stations, by real number (the keys of `allowed`).
pub fn stations(unit: &Value) -> Vec<u32> {
    let mut v: Vec<u32> =
        unit["allowed"].as_object().into_iter().flatten().filter_map(|(k, _)| k.parse().ok()).collect();
    v.sort_unstable();
    v
}

/// The stores station `st` takes: each its id and how many it holds there (1, or its rack's count). An entry is the
/// id, or `{"id", "count", "rack", "rack_kg"}` for a rack.
pub fn allowed(unit: &Value, st: u32) -> Vec<(String, u32)> {
    unit["allowed"][st.to_string()]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|s| match s.as_str() {
            Some(id) => Some((id.to_string(), 1)),
            None => Some((s["id"].as_str()?.to_string(), s["count"].as_u64().unwrap_or(1) as u32)),
        })
        .collect()
}

/// How many of `id` station `st` holds (0: it does not take it).
fn holds(unit: &Value, st: u32, id: &str) -> u32 {
    allowed(unit, st).into_iter().find(|a| a.0 == id).map_or(0, |a| a.1)
}

/// The rack's weight on station `st` for store `id` (kg; 0 without a rack).
pub fn rack_kg(unit: &Value, st: u32, id: &str) -> f64 {
    rack(unit, st, id, "rack_kg")
}

/// Field `f` of the rack entry for store `id` on station `st` (0 without one).
fn rack(unit: &Value, st: u32, id: &str, f: &str) -> f64 {
    let list = unit["allowed"][st.to_string()].as_array();
    list.into_iter().flatten().find(|s| s["id"] == id).and_then(|s| s[f].as_f64()).unwrap_or(0.0)
}

/// The station across the jet from `st` (stations numbered from the left wing tip: 3 ↔ 7 of nine), none for the
/// middle one, the left chin hardpoint and the centreline (pylons J and K, numbered after the wing's: the F-16's 5L
/// and 5).
pub fn mirror(unit: &Value, st: u32) -> Option<u32> {
    let after = |s: u32| matches!(letter(unit, s), Some(CHIN_LEFT | CENTRELINE));
    let all: Vec<u32> = stations(unit).into_iter().filter(|&s| !after(s)).collect();
    let n = (all.last()? + 1).checked_sub(st)?;
    (n != st && all.contains(&n)).then_some(n)
}

/// The engine's station index of station `st`'s pylon letter (A..I 0..8, J 12, K 13: `iaf_avionics::stores::LETTERS`;
/// the record's `stations` where its numbers differ, else the number's letter, 10 → J, 11 → K), none for a station
/// the engine's pylons leave out.
pub fn letter(unit: &Value, st: u32) -> Option<usize> {
    let l = match unit["stations"].as_object() {
        Some(m) => m.get(&st.to_string())?.as_str()?.bytes().next()?,
        None => b'A' + u8::try_from(st.checked_sub(1)?).ok()?,
    };
    pylon_index(l)
}

/// The inventory entry of store `id`.
fn entry<'a>(unit: &'a Value, id: &str) -> Option<&'a Value> {
    unit["inventory"].as_array()?.iter().find(|e| e["weapon"].as_str() == Some(id))
}

/// The record's default loadout: its `pylons` on their real stations.
pub fn default(unit: &Value) -> Loadout {
    let mut lo = Loadout::new();
    for (k, p) in unit["pylons"].as_object().into_iter().flatten() {
        let Some(w) = p["weapon"].as_str() else { continue };
        let Some(i) = k.bytes().next().and_then(pylon_index) else { continue };
        if let Some(st) = stations(unit).into_iter().find(|&s| letter(unit, s) == Some(i)) {
            lo.insert(st, (w.to_string(), p["count"].as_u64().unwrap_or(1) as u32));
        }
    }
    lo
}

/// A loadout from JSON ({"3": "aim-9m"} or {"3": {"id": "mk-82", "count": 3}}), keeping only what the record allows
/// where it stands, at most as many as the station holds.
pub fn parse(unit: &Value, v: &Value) -> Loadout {
    let mut lo = Loadout::new();
    for (k, e) in v.as_object().into_iter().flatten() {
        let (id, n) = match e.as_str() {
            Some(id) => (id, 1),
            // A count written by Godot's JSON is a float (3.0).
            None => (e["id"].as_str().unwrap_or(""), e["count"].as_f64().unwrap_or(1.0) as u32),
        };
        if let Ok(st) = k.parse::<u32>() {
            let max = holds(unit, st, id);
            if max > 0 && n > 0 {
                lo.insert(st, (id.to_string(), n.min(max)));
            }
        }
    }
    lo
}

pub fn to_json(lo: &Loadout) -> Value {
    Value::Object(lo.iter().map(|(k, (id, n))| (k.to_string(), json!({"id": id, "count": n}))).collect::<Map<_, _>>())
}

/// A GPS store's PRE pick made on the briefing (A61, `iaf_avionics::gps::pick_ok`): its station, its bomb (None: the
/// whole station; 0 the first to leave) and its aim.
#[derive(Clone, Debug, PartialEq)]
pub struct Pick {
    pub station: u32,
    pub bomb: Option<u32>,
    pub aim: PreAim,
}

/// The PRE picks of a loadout's JSON (its `pre`: {"3": {"target": 1}, "4-2": {"steer": 2}, "4-4": {"lat": 31.04,
/// "lon": 34.61, "mission": "ramon_range"}}; a bomb's key "station-bomb" with the bomb 1-based, as the screens name
/// it). A loadout without `pre` (every one saved before 19 Nov 2026) has none; an entry it cannot read is left out.
pub fn picks(v: &Value) -> Vec<Pick> {
    let n = |e: &Value, k: &str| e[k].as_f64().filter(|f| *f >= 1.0).map(|f| f as usize);
    let mut out = vec![];
    for (k, e) in v["pre"].as_object().into_iter().flatten() {
        let (st, bomb) = match k.split_once('-') {
            Some((s, b)) => (s.parse::<u32>().ok(), b.parse::<u32>().ok().filter(|b| *b >= 1).map(|b| Some(b - 1))),
            None => (k.parse::<u32>().ok(), Some(None)),
        };
        let aim = if let Some(t) = n(e, "target") {
            Some(PreAim::Target(t))
        } else if let Some(s) = n(e, "steer") {
            Some(PreAim::Steer(s))
        } else {
            e["lat"].as_f64().zip(e["lon"].as_f64()).map(|(lat, lon)| PreAim::Point {
                lat,
                lon,
                mission: e["mission"].as_str().unwrap_or("").to_string(),
            })
        };
        if let (Some(station), Some(bomb), Some(aim)) = (st, bomb, aim) {
            out.push(Pick { station, bomb, aim });
        }
    }
    out
}

/// The picks as a loadout's `pre` (`picks`).
pub fn picks_json(p: &[Pick]) -> Value {
    let entry = |a: &PreAim| match a {
        PreAim::Target(n) => json!({ "target": n }),
        PreAim::Steer(n) => json!({ "steer": n }),
        PreAim::Point { lat, lon, mission } => json!({ "lat": lat, "lon": lon, "mission": mission }),
    };
    let key = |p: &Pick| p.bomb.map_or(p.station.to_string(), |b| format!("{}-{}", p.station, b + 1));
    Value::Object(p.iter().map(|p| (key(p), entry(&p.aim))).collect())
}

/// The loadout `lo` as JSON with its PRE picks `p` (`to_json`, plus `pre` when there are any).
pub fn to_json_with(lo: &Loadout, p: &[Pick]) -> Value {
    let mut v = to_json(lo);
    if !p.is_empty() {
        v["pre"] = picks_json(p);
    }
    v
}

/// The picks that stay through an edit of the loadout from `before` to `after`: those whose station still holds the
/// same store, as many (a pick belongs to the store it was made for).
pub fn keep_picks(before: &Loadout, after: &Loadout, p: &[Pick]) -> Vec<Pick> {
    p.iter().filter(|k| before.get(&k.station).is_some_and(|b| after.get(&k.station) == Some(b))).cloned().collect()
}

/// How many of store `id` hang on the jet.
pub fn used(lo: &Loadout, id: &str) -> u32 {
    lo.values().filter(|v| v.0 == id).map(|v| v.1).sum()
}

/// How many of store `id` are left in the inventory (its record's `count` less those on the jet); none: no count.
pub fn left(unit: &Value, lo: &Loadout, id: &str) -> Option<i64> {
    Some(entry(unit, id)?["count"].as_i64()? - i64::from(used(lo, id)))
}

/// Hangs store `id` on station `st` (a full rack where the station holds several, as many as are left), and with
/// `pair` on its mirror station too where that takes it (real loadouts are symmetric); a store already there goes
/// back to the inventory. False (nothing changed) when `st` does not take it or none is left.
pub fn put(unit: &Value, lo: &mut Loadout, st: u32, id: &str, pair: bool) -> bool {
    let hang = |lo: &mut Loadout, s: u32| -> bool {
        let max = holds(unit, s, id);
        let back = lo.remove(&s);
        let free = left(unit, lo, id).map_or(i64::from(max), |n| n.min(i64::from(max)));
        if max == 0 || free < 1 {
            if let Some(b) = back {
                lo.insert(s, b);
            }
            return false;
        }
        lo.insert(s, (id.to_string(), free as u32));
        true
    };
    if !hang(lo, st) {
        return false;
    }
    if pair && let Some(m) = mirror(unit, st) {
        hang(lo, m);
    }
    true
}

/// Takes the store off station `st` (and with `pair` the same store off its mirror station): the store's id.
pub fn take(unit: &Value, lo: &mut Loadout, st: u32, pair: bool) -> Option<String> {
    let (id, _) = lo.remove(&st)?;
    if pair
        && let Some(m) = mirror(unit, st)
        && lo.get(&m).is_some_and(|v| v.0 == id)
    {
        lo.remove(&m);
    }
    Some(id)
}

/// The next count of the rack on station `st` (the "×n" badge): one fewer, from one back to the full rack (as many as
/// are left); with `pair` the mirror station's rack of the same store takes the same count. False when `st` holds no
/// rack.
pub fn cycle(unit: &Value, lo: &mut Loadout, st: u32, pair: bool) -> bool {
    let Some((id, n)) = lo.get(&st).cloned() else { return false };
    let max = holds(unit, st, &id);
    if max < 2 {
        return false;
    }
    let mut next = if n > 1 { n - 1 } else { max };
    if let Some(l) = left(unit, lo, &id) {
        next = next.min((l + i64::from(n)).max(1) as u32);
    }
    lo.insert(st, (id.clone(), next));
    if pair
        && let Some(m) = mirror(unit, st)
        && lo.get(&m).is_some_and(|v| v.0 == id)
    {
        let free = left(unit, lo, &id).map_or(next, |l| (l + i64::from(lo[&m].1)).clamp(1, i64::from(next)) as u32);
        lo.insert(m, (id, free.min(holds(unit, m, &lo[&m].0))));
    }
    true
}

/// Moves the store on `from` to `to` (with `pair`, its mirror's along); false (nothing changed) when `to` does not
/// take it.
pub fn shift(unit: &Value, lo: &mut Loadout, from: u32, to: u32, pair: bool) -> bool {
    let mut next = lo.clone();
    let Some(id) = take(unit, &mut next, from, pair) else { return false };
    if !put(unit, &mut next, to, &id, pair) {
        return false;
    }
    *lo = next;
    true
}

/// The stores' weight on a jet, the one rule of both games' arming checks (reborn's `mission_weapons.gd` `check`,
/// FUN_00507bd0 / FUN_00507480, in lb; the sim's `briefing::arming`, in kg): `base` plus every store's mass, each
/// wing's share and the rolling moment. A store is (arm, mass): its distance from the jet's middle, + toward the
/// right wing (any unit; the 1998 rule counts sides only, ±1), 0 on the middle.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Weight {
    pub total: f64,
    pub left: f64,
    pub right: f64,
    /// Σ mass × arm: + the right wing heavier.
    pub moment: f64,
}

pub fn weigh(base: f64, stores: &[(f64, f64)]) -> Weight {
    let mut w = Weight { total: base, left: 0.0, right: 0.0, moment: 0.0 };
    for &(arm, m) in stores {
        w.total += m;
        w.moment += m * arm;
        if arm > 0.0 {
            w.right += m;
        } else if arm < 0.0 {
            w.left += m;
        }
    }
    w
}

/// The stores on the pylons as the engine's armament holds them, [weapon number, count, rack kg, rack drag, internal]
/// by station index × 14 (A..I 0..8, J 12, K 13; 9..11 the gun, chaff and flares, left empty) (`Settings.arm_loadouts`, player_weapons.gd `_armed`, stores.gd `setup`): each store's weapon
/// record's `sim` (a `modern_weapons.gd` record built on it, the GBU-31's 1003), else its `number`, its rack's
/// `rack_kg` / `rack_drag` (0 without a rack), and 1 on a station inside a weapons bay (the record's `internal`: its
/// stores and rack add no drag, the rack's drag written 0), else 0; a station the engine has no pylon for carries nothing.
pub fn sim_load(unit: &Value, weapons: &Path, lo: &Loadout) -> Vec<Value> {
    let mut out = vec![json!([0, 0, 0.0, 0.0, 0]); STATIONS];
    let bays = unit["internal"].as_array();
    for (&st, (id, n)) in lo {
        let rec: Option<Value> =
            std::fs::read(weapons.join(format!("{id}.json"))).ok().and_then(|b| serde_json::from_slice(&b).ok());
        let number = rec.and_then(|w| w["sim"].as_i64().or(w["number"].as_i64()));
        if let (Some(i), Some(num)) = (letter(unit, st), number) {
            let bay = bays.is_some_and(|b| b.iter().any(|s| s.as_u64() == Some(st.into())));
            let rack_drag = if bay { 0.0 } else { rack(unit, st, id, "rack_drag") };
            out[i] = json!([num, n, rack(unit, st, id, "rack_kg"), rack_drag, i32::from(bay)]);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn unit(id: &str) -> Value {
        let p = Path::new(env!("CARGO_MANIFEST_DIR")).join(format!("../../modern-iaf/data/db/units/{id}.json"));
        serde_json::from_slice(&std::fs::read(p).unwrap()).unwrap()
    }

    fn weapons() -> std::path::PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/db/weapons")
    }

    fn at(lo: &Loadout, st: u32) -> (&str, u32) {
        lo.get(&st).map_or(("", 0), |(id, n)| (id.as_str(), *n))
    }

    #[test]
    fn sufa_rules_pairs_racks_and_sim_load() {
        let u = unit("f16i");
        let mut lo = default(&u);
        assert_eq!(lo.len(), 8);
        assert_eq!(at(&lo, 4), ("tank-370", 1));
        assert_eq!(mirror(&u, 3), Some(7));
        assert_eq!(mirror(&u, 9), Some(1));
        // A tank on a missile station and a missile on a tank station are refused; a bomb on 3 fills 7 too, or 3 alone
        // with the modifier.
        assert!(!put(&u, &mut lo, 2, "tank-370", true));
        assert!(!put(&u, &mut lo, 4, "python-5", true));
        assert!(put(&u, &mut lo, 3, "mk-84", true));
        assert_eq!((at(&lo, 3), at(&lo, 7)), (("mk-84", 1), ("mk-84", 1)));
        assert!(put(&u, &mut lo, 3, "aim-120", false));
        assert_eq!((at(&lo, 3), at(&lo, 7)), (("aim-120", 1), ("mk-84", 1)));
        // A TER: three Mk 82 on a station, counted per bomb; two GBU-38 on a BRU-57/A.
        assert!(put(&u, &mut lo, 4, "mk-82", true));
        assert_eq!((at(&lo, 4), at(&lo, 6)), (("mk-82", 3), ("mk-82", 3)));
        assert_eq!(used(&lo, "mk-82"), 6);
        assert_eq!(rack_kg(&u, 4, "mk-82"), 47.6);
        assert!(put(&u, &mut lo, 7, "gbu-38", false));
        assert_eq!(at(&lo, 7), ("gbu-38", 2));
        // The badge: 3 → 2 → 1 → 3 on the TER, the pair along; 2 → 1 → 2 on the BRU-57/A; none on a single store.
        assert!(cycle(&u, &mut lo, 4, true));
        assert_eq!((at(&lo, 4), at(&lo, 6)), (("mk-82", 2), ("mk-82", 2)));
        assert!(cycle(&u, &mut lo, 4, true) && cycle(&u, &mut lo, 4, true));
        assert_eq!((at(&lo, 4), at(&lo, 6)), (("mk-82", 3), ("mk-82", 3)));
        assert!(cycle(&u, &mut lo, 7, false) && at(&lo, 7) == ("gbu-38", 1));
        assert!(cycle(&u, &mut lo, 7, false) && at(&lo, 7) == ("gbu-38", 2));
        assert!(!cycle(&u, &mut lo, 9, true));
        // Off the jet: the pair goes when the same store hangs across, else the one.
        assert_eq!(take(&u, &mut lo, 4, true).as_deref(), Some("mk-82"));
        assert!(!lo.contains_key(&4) && !lo.contains_key(&6));
        assert_eq!(take(&u, &mut lo, 3, true).as_deref(), Some("aim-120"));
        assert_eq!(at(&lo, 7), ("gbu-38", 2));
        // A move: 7's JDAMs cannot go to 8; 9's missile goes to 3 (and 1's to 7 with the pair).
        assert!(!shift(&u, &mut lo, 7, 8, false));
        assert!(shift(&u, &mut lo, 9, 3, true));
        assert_eq!((lo.get(&9), lo.get(&1), at(&lo, 3), at(&lo, 7)), (None, None, ("aim-9m", 1), ("aim-9m", 1)));
        assert!(put(&u, &mut lo, 4, "mk-82", false));
        let load = sim_load(&u, &weapons(), &lo);
        assert_eq!(load[2], json!([1, 1, 0.0, 0.0, 0])); // C: an AIM-9M (number 1)
        assert_eq!(load[3], json!([4, 3, 47.6, 4.2, 0])); // D: three Mk 82 (number 4) on their TER-9/A
        assert_eq!(load[0], json!([0, 0, 0.0, 0.0, 0])); // A: empty
        // The JDAM flies as modern_weapons.gd's record; two GBU-38 on the BRU-57/A carry its 265 lb.
        assert!(put(&u, &mut lo, 3, "gbu-31", false));
        assert_eq!(sim_load(&u, &weapons(), &lo)[2], json!([1003, 1, 0.0, 0.0, 0]));
        assert!(put(&u, &mut lo, 7, "gbu-38", false));
        assert_eq!(sim_load(&u, &weapons(), &lo)[6], json!([1006, 2, 120.2, 5.3, 0]));
        // A saved loadout keeps only what the record allows, as many as the station holds.
        let p = parse(&u, &json!({"2": "tank-370", "4": "tank-370", "6": {"id": "mk-82", "count": 9}, "x": "mk-84"}));
        assert_eq!(to_json(&p), json!({"4": {"id": "tank-370", "count": 1}, "6": {"id": "mk-82", "count": 3}}));
    }

    /// A61: the PRE picks stored in a loadout, the one rule over them (a saved one, an old one, a mission's own) and an
    /// edit keeping those of the stores left as they were.
    #[test]
    fn pre_picks_store_check_and_survive_edits() {
        use crate::briefing::{pre, pre_set, valid_picks};
        let u = unit("f35i");
        let w = weapons();
        let m: Value = serde_json::from_slice(
            &std::fs::read(
                Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/missions/nevatim_range.json"),
            )
            .unwrap(),
        )
        .unwrap();
        let mut lo = default(&u);
        assert!(put(&u, &mut lo, 4, "gbu-39", true) && put(&u, &mut lo, 3, "aim-120", false));
        let base = to_json(&lo);
        // An old loadout has no picks; every GPS station and each bomb of its rack is listed, the default the target
        // steerpoint.
        assert!(picks(&base).is_empty());
        let p = pre(&u, &w, &base, &m);
        let rows = p["rows"].as_array().unwrap();
        assert_eq!(rows.len(), 10, "two racks of four: a row each and one per bomb");
        assert_eq!(
            (rows[0]["station"].as_u64(), rows[0]["bomb"].as_i64(), rows[1]["bomb"].as_i64()),
            (Some(4), Some(-1), Some(0))
        );
        assert_eq!(p["default"]["kind"], "steer");
        assert_eq!(p["aims"].as_array().unwrap().len(), 6 + 2);
        // Station 4 on Target 2, its third bomb on a map point, station 8 on steerpoint 1.
        let pt = PreAim::Point { lat: 31.04, lon: 34.61, mission: "nevatim_range".into() };
        let lo1 = pre_set(&u, &w, &base, &m, (4, None), Some(PreAim::Target(2))).unwrap();
        let lo1 = pre_set(&u, &w, &lo1, &m, (4, Some(2)), Some(pt.clone())).unwrap();
        let lo1 = pre_set(&u, &w, &lo1, &m, (8, None), Some(PreAim::Steer(1))).unwrap();
        assert_eq!(
            lo1["pre"],
            json!({"4": {"target": 2}, "4-3": {"lat": 31.04, "lon": 34.61, "mission": "nevatim_range"},
                   "8": {"steer": 1}})
        );
        assert_eq!(picks(&lo1).len(), 3);
        let p = pre(&u, &w, &lo1, &m);
        assert_eq!(p["rows"][0]["aim"]["name"], "Target 2");
        assert!(p["rows"][1]["aim"].is_null(), "bomb 4-1 takes its station's");
        assert_eq!(p["rows"][3]["aim"]["kind"], "point");
        // Refused: a missile station, a fifth bomb, a target the mission lacks, a point of another mission.
        assert!(pre_set(&u, &w, &lo1, &m, (3, None), Some(PreAim::Target(1))).is_none());
        assert!(pre_set(&u, &w, &lo1, &m, (4, Some(4)), Some(PreAim::Target(1))).is_none());
        assert!(pre_set(&u, &w, &lo1, &m, (4, None), Some(PreAim::Target(9))).is_none());
        let far = PreAim::Point { lat: 31.0, lon: 34.6, mission: "ramon_range".into() };
        assert!(pre_set(&u, &w, &lo1, &m, (4, None), Some(far)).is_none());
        // Clearing the station clears its bombs' own picks too.
        let cleared = pre_set(&u, &w, &lo1, &m, (4, None), None).unwrap();
        assert_eq!(cleared["pre"], json!({"8": {"steer": 1}}));
        // The same picks on another mission: the target and steerpoint stand, the point does not.
        let mut other = m.clone();
        other["id"] = json!("ramon_range");
        assert_eq!(valid_picks(&u, &w, &lo1, &other).len(), 2);
        // A saved loadout whose station now holds a missile loses that station's picks; an edit keeps the untouched.
        let edited = parse(&u, &lo1);
        let mut after = edited.clone();
        assert!(put(&u, &mut after, 8, "spice-1000", false));
        let kept = keep_picks(&edited, &after, &picks(&lo1));
        assert_eq!(kept.iter().map(|p| (p.station, p.bomb)).collect::<Vec<_>>(), [(4, None), (4, Some(2))]);
        // A mission's own loadout carries picks the same way; a stray key and a pick on a missile are left out.
        let own = json!({"4": {"id": "gbu-39", "count": 4}, "5": "aim-120",
                         "pre": {"4-1": {"target": 1}, "5": {"target": 1}, "x": {"target": 1}}});
        assert_eq!(picks(&own).len(), 2);
        assert_eq!(valid_picks(&u, &w, &own, &m), [Pick { station: 4, bomb: Some(0), aim: PreAim::Target(1) }]);
    }

    #[test]
    fn chin_stations_take_their_own_pods() {
        // The Sufa's LANTIRN navigation pod and the Barak's Pathfinder on 10 (5L, pylon J: station index 12) only;
        // the Litening on 5 (5R) only; neither chin station has a mirror.
        for (id, nav, number) in [("f16i", "lantirn-nav", 20), ("f16d", "pathfinder", 21)] {
            let u = unit(id);
            let mut lo = default(&u);
            assert_eq!((letter(&u, 10), letter(&u, 5), letter(&u, 9)), (Some(12), Some(4), Some(8)), "{id}");
            assert_eq!((mirror(&u, 10), mirror(&u, 5), mirror(&u, 1)), (None, None, Some(9)), "{id}");
            assert!(!put(&u, &mut lo, 5, nav, true) && !put(&u, &mut lo, 10, "litening", true), "{id}");
            assert!(put(&u, &mut lo, 10, nav, true) && put(&u, &mut lo, 5, "litening", true), "{id}");
            assert_eq!((at(&lo, 10), at(&lo, 5)), ((nav, 1), ("litening", 1)), "{id}");
            let load = sim_load(&u, &weapons(), &lo);
            assert_eq!(load.len(), STATIONS);
            assert_eq!((load[12][0].as_i64(), load[4][0].as_i64()), (Some(number), Some(19)), "{id}");
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            assert_eq!((a["labels"]["10"].as_str(), a["labels"]["5"].as_str()), (Some("5L"), Some("5R")), "{id}");
            assert_eq!((a["pylons"]["10"].as_i64(), a["slots"]["10"]["pylon"].as_i64()), (Some(12), Some(12)), "{id}");
            assert!(a["inventory"].as_array().unwrap().iter().any(|e| e["id"] == nav && e["group"] == "pod"));
        }
    }

    #[test]
    fn centreline_takes_the_300_tank() {
        // The Sufa's and the Barak's 300 US gal tank on the centreline, the real jet's 5, the record's 11 (pylon K:
        // station index 13), shown as 5; nowhere else, and no mirror.
        for id in ["f16i", "f16d"] {
            let u = unit(id);
            let mut lo = default(&u);
            assert_eq!((letter(&u, 11), mirror(&u, 11), mirror(&u, 3)), (Some(13), None, Some(7)), "{id}");
            assert!(!put(&u, &mut lo, 4, "tank-300", true) && put(&u, &mut lo, 11, "tank-300", true), "{id}");
            assert_eq!(at(&lo, 11), ("tank-300", 1), "{id}");
            let load = sim_load(&u, &weapons(), &lo);
            assert_eq!((load.len(), load[13][0].as_i64()), (STATIONS, Some(22)), "{id}");
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            assert_eq!((a["labels"]["11"].as_str(), a["pylons"]["11"].as_i64()), (Some("5"), Some(13)), "{id}");
        }
    }

    #[test]
    fn adir_bays_and_racks() {
        let u = unit("f35i");
        let mut lo = default(&u);
        assert_eq!(to_json(&lo), json!({"5": {"id": "aim-120", "count": 1}, "7": {"id": "aim-120", "count": 1}}));
        assert_eq!(mirror(&u, 4), Some(8));
        assert!(!put(&u, &mut lo, 5, "gbu-31", true));
        // The AIM-9X on the wingtips only, not in the bays.
        assert!(!put(&u, &mut lo, 5, "aim-9x", true));
        assert!(put(&u, &mut lo, 1, "aim-9x", true));
        assert!(put(&u, &mut lo, 4, "gbu-39", true));
        assert_eq!((at(&lo, 4), at(&lo, 8)), (("gbu-39", 4), ("gbu-39", 4)));
        let load = sim_load(&u, &weapons(), &lo);
        // A / I the AIM-9X (1001), C / G four GBU-39 (1007), D / F the AIM-120 (3).
        let ids: Vec<(i64, i64)> =
            [0, 8, 2, 6, 3].iter().map(|&i| (load[i][0].as_i64().unwrap(), load[i][1].as_i64().unwrap())).collect();
        assert_eq!(ids, [(1001, 1), (1001, 1), (1007, 4), (1007, 4), (3, 1)]);
        assert_eq!(load[2][2], 147.0, "the BRU-61/A");
        assert_eq!((load[2][4].as_i64(), load[0][4].as_i64()), (Some(1), Some(0)), "C in the bay, A on the wingtip");
        assert_eq!(load[2][3], 0.0, "no rack drag in the bay");
        // The SPICE 1000 (avionics-plan.md §8.6): inside, on the bays' air-to-ground stations only, one each; the sim
        // flies its record 1009 there, with nothing it needs unmet.
        assert!(!put(&u, &mut lo, 3, "spice-1000", false) && !put(&u, &mut lo, 5, "spice-1000", false));
        assert!(put(&u, &mut lo, 4, "spice-1000", true));
        assert_eq!((at(&lo, 4), at(&lo, 8)), (("spice-1000", 1), ("spice-1000", 1)));
        let load = sim_load(&u, &weapons(), &lo);
        assert_eq!((load[2][0].as_i64(), load[2][4].as_i64()), (Some(1009), Some(1)), "C: the SPICE 1000, in the bay");
        assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["unmet"], json!([]));
    }

    #[test]
    fn raam_rails_cfts_and_racks() {
        // The Ra'am (docs/f15i.md §3): 1..9 the engine's A..I, two missiles to a pylon's rails, the CFTs' tandem racks.
        let u = unit("f15i");
        let mut lo = default(&u);
        assert_eq!((at(&lo, 1), at(&lo, 9), at(&lo, 4)), (("python-5", 2), ("python-5", 2), ("aim-120", 1)));
        assert_eq!((mirror(&u, 1), mirror(&u, 3), mirror(&u, 4), mirror(&u, 5)), (Some(9), Some(7), Some(6), None));
        assert_eq!((letter(&u, 3), letter(&u, 5)), (Some(2), Some(4)), "3 the CFT's rear rack C, 5 the centreline E");
        // One Python off the left pylon: the two acted at its rails' mean (2.95 m), the one left at its own (3.12 m).
        let moment = |lo: &Loadout| crate::briefing::arming(&u, &weapons(), lo)["moment_kgm"].as_f64().unwrap();
        let mut one = lo.clone();
        one.insert(1, ("python-5".into(), 1));
        let record: Value = serde_json::from_slice(&std::fs::read(weapons().join("python-5.json")).unwrap()).unwrap();
        let change = moment(&one) - moment(&lo);
        assert!((change - record["kg"].as_f64().unwrap() * (2.0 * 2.95 - 3.12)).abs() <= 1.0, "{change}");
        // The 2,000 lb penetrators on the wing pylons and both CFT racks, as the 2024 photos; none on the rails.
        for st in [2, 3, 4] {
            assert!(put(&u, &mut lo, st, "gbu-31v3", true), "{st}");
        }
        assert!(!put(&u, &mut lo, 1, "gbu-31v3", true));
        assert_eq!((at(&lo, 6), at(&lo, 7), at(&lo, 8)), (("gbu-31v3", 1), ("gbu-31v3", 1), ("gbu-31v3", 1)));
        // Four GBU-39 to a BRU-61/A on a CFT's front rack, not its rear one (it holds the LAU-106).
        assert!(put(&u, &mut lo, 4, "gbu-39", true) && !put(&u, &mut lo, 3, "gbu-39", false));
        let load = sim_load(&u, &weapons(), &lo);
        let row = |i: usize| (load[i][0].as_i64().unwrap(), load[i][1].as_i64().unwrap());
        assert_eq!([row(0), row(1), row(2), row(3), row(5)], [(1002, 2), (1004, 1), (1004, 1), (1007, 4), (1007, 4)]);
        assert_eq!(load[3][2], 147.0, "the BRU-61/A");
        // The centreline's rack weighs on neither wing.
        assert!(put(&u, &mut lo, 5, "gbu-39", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!(a["imbalance_kg"].as_f64(), Some(0.0), "{}", a["imbalance_kg"]);
        assert_eq!((&a["unmet"], &a["blocked"], &a["imbalanced"]), (&json!([]), &json!(false), &json!(false)));
        assert_eq!((a["positions"]["4"].as_str(), a["labels"]["4"].as_str()), (Some("cft_front"), Some("LCT-3")));
        // One penetrator off the left wing: past the TO's 7,000 ft-lb, a warning only.
        take(&u, &mut lo, 2, false);
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((a["imbalanced"].as_bool(), a["blocked"].as_bool()), (Some(true), Some(false)));
        // Its sourced loadout hangs as written.
        let real = &u["real_loadouts"][0]["stations"];
        assert_eq!(parse(&u, real).len(), real.as_object().unwrap().len());
    }

    #[test]
    fn raam_aim7_on_the_cfts_and_never_with_a_tank() {
        // TO 1F-15E-1 fig. 5-9 sheets 7 and 8: the AIM-7F / M on the CFTs' LAU-106s only; note 6, no employment with a
        // fuel tank on the centreline or the wings: the load is refused where it is made, the tank named to take off.
        let u = unit("f15i");
        let mut lo = default(&u);
        for st in [3, 4] {
            assert!(put(&u, &mut lo, st, "aim-7m", true), "{st}");
        }
        assert!(!put(&u, &mut lo, 1, "aim-7m", true) && !put(&u, &mut lo, 2, "aim-7m", true));
        assert!(!put(&u, &mut lo, 5, "aim-7m", false));
        assert_eq!((at(&lo, 6), at(&lo, 7)), (("aim-7m", 1), ("aim-7m", 1)));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((&a["unmet"], &a["blocked"]), (&json!([]), &json!(false)));
        assert!(put(&u, &mut lo, 5, "tank-610", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!(a["blocked"], true, "an AIM-7 with a tank aboard: Fly off");
        assert_eq!(a["unmet"][0], json!({"weapon": "aim-7m", "need": "!tank", "store": "tank-610", "station": 5}));
    }

    #[test]
    fn raam_aim9_two_on_each_wing_pylon() {
        // TO 1F-15E-1 fig. 5-9 sheet 7, line 303: the AIM-9P / L / M on the wing pylons' rails, stations 2 and 8 only.
        let u = unit("f15i");
        let mut lo = default(&u);
        // The AIM-9L, the variant the IAF photos' reader names (research/f15i.md §5.2); not the F-16s' AIM-9M.
        assert!(!put(&u, &mut lo, 1, "aim-9m", true));
        assert!(put(&u, &mut lo, 1, "aim-9l", true));
        assert_eq!((at(&lo, 1), at(&lo, 9)), (("aim-9l", 2), ("aim-9l", 2)));
        assert!(!put(&u, &mut lo, 3, "aim-9l", true) && !put(&u, &mut lo, 5, "aim-9l", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((&a["unmet"], &a["blocked"]), (&json!([]), &json!(false)));
    }

    #[test]
    fn baz_presets_hang_and_fly() {
        // research/f15baz.md §2.3: every sourced preset and the record's default hang as written, under 68,000 lb.
        let u = unit("f15c");
        let presets = u["real_loadouts"].as_array().unwrap();
        for (name, lo) in presets.iter().map(|p| (p["id"].as_str().unwrap(), parse(&u, &p["stations"]))) {
            let want = presets.iter().find(|p| p["id"] == name).unwrap()["stations"].as_object().unwrap().len();
            assert_eq!(lo.len(), want, "{name}");
            assert_eq!((at(&lo, 1), at(&lo, 9)), (("python-5", 2), ("python-5", 2)), "{name}");
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            assert_eq!(
                (&a["blocked"], &a["unmet"], &a["imbalanced"]),
                (&json!(false), &json!([]), &json!(false)),
                "{name}"
            );
        }
        assert_eq!(default(&u).len(), 7, "two Python rails, four AIM-120, the centreline tank");
    }

    #[test]
    fn baz_tanks_pod_and_aim7() {
        let u = unit("f15c");
        let mut lo = default(&u);
        let kg = |lo: &Loadout, k: &str| crate::briefing::arming(&u, &weapons(), lo)[k].as_f64().unwrap();
        let (fuel, takeoff) = (kg(&lo, "fuel_kg"), kg(&lo, "takeoff_kg"));
        // The EL/L-8222 goes only on a jet with its conformal tanks; it takes the left forward station.
        assert!(put(&u, &mut lo, 4, "ell-8222", false) && !put(&u, &mut lo, 6, "ell-8222", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((&a["unmet"][0]["need"], &a["unmet"][0]["station"]), (&json!("cft"), &json!(0)));
        // The tanks: no pylon, 9,631 lb of fuel and 2,349 lb empty (less the AIM-120 the pod took).
        assert!(put(&u, &mut lo, 0, "cft", true));
        assert_eq!((mirror(&u, 0), letter(&u, 0)), (None, None));
        assert!((kg(&lo, "fuel_kg") - fuel - 4368.5).abs() < 2.0);
        assert!((kg(&lo, "takeoff_kg") - takeoff - 4368.5 - 1065.5 + 161.5 - 100.0).abs() < 3.0);
        assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["unmet"], json!([]));
        assert!(sim_load(&u, &weapons(), &lo).iter().all(|r| r[0] != 58), "the flight carries no tank store");
        // The F-15C fires its AIM-7s with tanks aboard (TO 1F-15A-1 p. 5-8A); the F-15E does not.
        assert!(put(&u, &mut lo, 3, "aim-7m", true) && put(&u, &mut lo, 5, "tank-610", false));
        assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["unmet"], json!([]));
        // Three tanks on a full jet are past 68,000 lb.
        assert!(put(&u, &mut lo, 2, "tank-610", true));
        assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["over"], json!(true));
    }

    /// The Baz's campaign strike (research/f15baz.md §8.1.1): the ready strike load of jet 832, with the GBU-31(V)3
    /// against the airbases.
    #[test]
    fn the_baz_strikes_with_the_ready_load() {
        let u = unit("f15c");
        let c: Value = serde_json::from_str(include_str!("../../../modern-iaf/data/campaigns/epic_fury.json")).unwrap();
        let ready = u["real_loadouts"].as_array().unwrap().iter().find(|p| p["id"] == "strike").unwrap();
        assert_eq!(c["loadouts"]["strike.f15c"], ready["stations"]);
        for (key, bomb) in [("strike.f15c", "gbu-31"), ("strike.airbases.f15c", "gbu-31v3")] {
            let lo = parse(&u, &c["loadouts"][key]);
            assert!([2, 5, 8].iter().all(|&s| at(&lo, s) == (bomb, 1)) && at(&lo, 0).0 == "cft", "{key}");
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            println!("{key}: fuel {} kg, take-off {} kg of {}", a["fuel_kg"], a["takeoff_kg"], u["max_takeoff_kg"]);
            assert!(a["takeoff_kg"].as_f64().unwrap() < u["max_takeoff_kg"].as_f64().unwrap(), "{key}");
        }
    }

    /// Every campaign's flight loads (its `loadouts`, a day's mission's default) hang as written on their unit and fly
    /// (the one-load rule: a mission's default is refused where it is made).
    #[test]
    fn every_campaign_load_hangs_and_flies() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/campaigns");
        for f in std::fs::read_dir(dir).unwrap() {
            let c: Value = serde_json::from_slice(&std::fs::read(f.unwrap().path()).unwrap()).unwrap();
            for (key, load) in c["loadouts"].as_object().into_iter().flatten() {
                let u = unit(key.rsplit('.').next().unwrap());
                let lo = parse(&u, load);
                assert_eq!(lo.len(), load.as_object().unwrap().len(), "{key}: a store its station does not take");
                let a = crate::briefing::arming(&u, &weapons(), &lo);
                assert_eq!(
                    (&a["unmet"], &a["blocked"], &a["over"]),
                    (&json!([]), &json!(false), &json!(false)),
                    "{key}"
                );
            }
        }
    }

    #[test]
    fn modern_records_carry_their_public_figures() {
        // id → its modern_weapons.gd record, then each figure within its public range (real-weapons.md §1.6).
        type Range = (&'static str, f64, f64);
        let figures: [(&str, i64, &[Range]); 5] = [
            ("aim-9x", 1001, &[("range_km", 10.0, 35.4), ("mach", 2.5, 3.0), ("g_limit", 60.0, 60.0)]),
            ("python-5", 1002, &[("range_km", 20.0, 40.0), ("mach", 4.0, 4.0), ("warhead_kg", 11.0, 11.0)]),
            ("spice-1000", 1009, &[("range_km", 60.0, 125.0)]),
            ("spice-2000", 1011, &[("range_km", 60.0, 60.0)]),
            ("delilah", 1012, &[("range_km", 250.0, 250.0), ("mach", 0.3, 0.85), ("warhead_kg", 30.0, 30.0)]),
        ];
        for (id, sim, checks) in figures {
            let w: Value =
                serde_json::from_slice(&std::fs::read(weapons().join(format!("{id}.json"))).unwrap()).unwrap();
            assert_eq!(w["sim"].as_i64(), Some(sim), "{id}");
            for &(f, lo, hi) in checks {
                let v = w[f].as_f64().unwrap_or_else(|| panic!("{id}: {f}"));
                assert!((lo..=hi).contains(&v), "{id}: {f} {v} outside {lo}..{hi}");
                assert!(w["sources"][f].as_str().is_some_and(|s| !s.is_empty()), "{id}: {f} unsourced");
            }
        }
    }

    #[test]
    fn weigh_sums_sides_and_moment() {
        // Reborn's sides (±1): 2 × 500 lb on the right wing, 300 on the middle, 400 on the left.
        let w = weigh(20000.0, &[(1.0, 1000.0), (0.0, 300.0), (-1.0, 400.0)]);
        assert_eq!(w, Weight { total: 21700.0, left: 400.0, right: 1000.0, moment: 600.0 });
        assert_eq!(weigh(5.0, &[]), Weight { total: 5.0, left: 0.0, right: 0.0, moment: 0.0 });
    }

    #[test]
    fn one_sided_loads_warn_past_the_sufas_limit() {
        let u = unit("f16i");
        let mut lo = default(&u);
        // One tank off: 1,120 kg of fuel and 201 kg empty on the left wing's station 4 alone, under the 3,459 kg·m limit.
        take(&u, &mut lo, 6, false);
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((a["imbalance_kg"].as_f64(), a["imbalanced"].as_bool()), (Some(1321.0), Some(false)));
        // An MK-84 on 3 too: past it; a warning, not a block.
        assert!(put(&u, &mut lo, 3, "mk-84", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((a["imbalanced"].as_bool(), a["blocked"].as_bool()), (Some(true), Some(false)));
        assert!(a["moment_kgm"].as_f64().unwrap() < -3459.0, "{}", a["moment_kgm"]);
        assert_eq!(a["balance"].as_f64(), Some(-1.0), "the left wing heavier, past the limit");
        assert_eq!(a["slots"]["3"]["kg"].as_f64(), Some(925.0), "the Mk 84's weight on its station");
        assert_eq!(a["positions"]["3"], "mid");
    }

    #[test]
    fn laser_bombs_need_the_pod() {
        let u = unit("f16i");
        let mut lo = default(&u);
        assert!(put(&u, &mut lo, 3, "gbu-12", true));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!(a["blocked"], true, "a laser bomb without a designator: Fly off");
        assert_eq!(a["unmet"], json!([{"weapon": "gbu-12", "need": "laser", "store": "litening", "station": 5}]));
        assert!(put(&u, &mut lo, 5, "litening", false));
        let a = crate::briefing::arming(&u, &weapons(), &lo);
        assert_eq!((a["blocked"].as_bool(), a["unmet"].as_array().map(Vec::len)), (Some(false), Some(0)));
        // The F-35I's EOTS is a built-in pod (its aircraft definition's `flir`).
        let mut adir = unit("f35i");
        adir["allowed"]["4"] = json!(["gbu-12"]);
        let lo = parse(&adir, &json!({"4": "gbu-12"}));
        assert_eq!(crate::briefing::arming(&adir, &weapons(), &lo)["unmet"], json!([]));
    }

    #[test]
    fn a_range_lesson_refuses_a_load_without_bombs() {
        // The user, 2026-11-18: a saved load with no bombs flew the range lesson (two ground kills).
        let read = |p: &str| -> Value {
            let p = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data").join(p);
            serde_json::from_slice(&std::fs::read(p).unwrap()).unwrap()
        };
        let (u, m) = (unit("f16i"), read("missions/ramon_range.json"));
        let air = parse(&u, &json!({"1": "aim-9m", "2": "aim-9m", "8": "aim-9m", "9": "aim-9m"}));
        let a = crate::briefing::mission_arming(&u, &weapons(), &air, &m);
        assert_eq!(a["blocked"], true, "no bombs on the range: Fly off");
        assert_eq!(a["unmet"], json!([{"weapon": null, "need": "ground", "store": "mk-82", "station": 3}]));
        assert_eq!(crate::briefing::mission_arming(&u, &weapons(), &air, &Value::Null)["blocked"], false);
        let own = parse(&u, &m["loadout"]);
        assert_eq!(crate::briefing::mission_arming(&u, &weapons(), &own, &m)["unmet"], json!([]));
    }

    #[test]
    fn every_default_load_can_be_employed() {
        // Every unit's own load (the AI's, and a mission's without a load of its own) meets its needs.
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/db/units");
        for f in std::fs::read_dir(dir).unwrap() {
            let u: Value = serde_json::from_slice(&std::fs::read(f.unwrap().path()).unwrap()).unwrap();
            let a = crate::briefing::arming(&u, &weapons(), &default(&u));
            assert_eq!(a["unmet"], json!([]), "{}", u["id"]);
        }
    }

    /// The basic lessons (phases 1 and 2: the start-up, the taxi, the circuit) fly a clean jet, whatever the pilot
    /// stored (the user, 3 Dec 2026: "also in basic lesson - no ammo"): their missions write an empty load, which hangs
    /// nothing on any station and carries no tank's fuel; the player may arm the jet from it (31 Dec 2026).
    #[test]
    fn a_weapon_lessons_weapon_taken_off_is_said_and_never_blocks() {
        let missions = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/missions");
        let read = |id: &str| -> Value {
            serde_json::from_slice(&std::fs::read(missions.join(format!("{id}.json"))).unwrap()).unwrap()
        };
        let needs = |id: &str, lo: Option<Value>| {
            let m = read(id);
            let u = unit(m["start"]["unit"].as_str().unwrap());
            let lo = parse(&u, &lo.unwrap_or_else(|| m["loadout"].clone()));
            let a = crate::briefing::mission_arming(&u, &weapons(), &lo, &m);
            assert_eq!((&a["unmet"], &a["blocked"]), (&json!([]), &json!(false)), "{id}");
            a["lesson_needs"].clone()
        };
        assert_eq!(needs("f16i_ground_attack_ccip", None), json!([]));
        assert_eq!(needs("f16i_ground_attack_ccip", Some(json!({}))), json!(["mk-82"]));
        assert_eq!(needs("f16i_air_to_air_bvr", Some(json!({"3": "python-5"}))), json!(["aim-120"]));
        // A self-defence missile is not the lesson's subject; a lesson of another phase needs no weapon.
        assert_eq!(needs("f16i_threats_rwr", Some(json!({}))), json!([]));
        assert_eq!(needs("f16i_pattern_overhead", Some(json!({"3": "mk-82"}))), json!([]));
    }

    #[test]
    fn the_basic_lessons_fly_a_clean_jet() {
        let missions = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/missions");
        let mut basic = 0;
        for f in std::fs::read_dir(missions).unwrap() {
            let m: Value = serde_json::from_slice(&std::fs::read(f.unwrap().path()).unwrap()).unwrap();
            let lesson = m["lesson"].as_str().unwrap_or("");
            if !(lesson.starts_with("ground.") || lesson.starts_with("pattern.")) {
                continue;
            }
            let id = &m["id"];
            assert_eq!(m["loadout"], json!({}), "{id}: an empty load of its own");
            let u = unit(m["start"]["unit"].as_str().unwrap());
            let lo = parse(&u, &m["loadout"]);
            assert!(sim_load(&u, &weapons(), &lo).iter().all(|s| s[1] == 0), "{id}: a store hung");
            assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["tank_fuel_kg"], json!(0.0), "{id}: tank fuel");
            basic += 1;
        }
        assert_eq!(basic, 65, "13 basic lessons × 5 jets");
    }

    /// Every mission's load for its player's jet (its own `loadout`, else the unit record's) hangs as written, can
    /// be employed and flown, and a range lesson's can pass the lesson (the user, 2026-11-18: the range asked for
    /// two ground kills with no bomb aboard): a gun or a missile for each air kill, a bomb for each ground kill.
    #[test]
    fn every_lesson_load_can_pass_its_lesson() {
        let kind = |w: &str| -> String {
            let v: Value =
                serde_json::from_slice(&std::fs::read(weapons().join(format!("{w}.json"))).unwrap()).unwrap();
            v["kind"].as_str().unwrap().to_string()
        };
        let missions = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/missions");
        let mut ranges = 0;
        for f in std::fs::read_dir(missions).unwrap() {
            let m: Value = serde_json::from_slice(&std::fs::read(f.unwrap().path()).unwrap()).unwrap();
            let (id, u) = (&m["id"], unit(m["start"]["unit"].as_str().unwrap()));
            let lo = match m["loadout"].as_object() {
                Some(own) => {
                    let lo = parse(&u, &m["loadout"]);
                    // A mission's PRE targets (`pre`) are its GPS stores' picks: each on a station the load fills.
                    let pre = picks(&m["loadout"]);
                    assert_eq!(
                        pre.len(),
                        own.get("pre").and_then(Value::as_object).map_or(0, |p| p.len()),
                        "{id}: pre"
                    );
                    assert!(pre.iter().all(|p| lo.contains_key(&p.station)), "{id}: a PRE pick on an empty station");
                    let own: Map<String, Value> =
                        own.iter().filter(|(k, _)| *k != "pre").map(|(k, v)| (k.clone(), v.clone())).collect();
                    assert_eq!(lo.len(), own.len(), "{id}: a store its station does not take");
                    let godot = json!({"3": {"id": "mk-82", "count": 3.0}});
                    assert_eq!(parse(&unit("f16i"), &godot)[&3].1, 3, "a count as Godot's JSON writes it");
                    for (st, e) in &own {
                        let n = e["count"].as_u64().unwrap_or(1) as u32;
                        assert_eq!(lo[&st.parse().unwrap()].1, n, "{id}: station {st} holds fewer");
                    }
                    lo
                }
                None => default(&u),
            };
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            assert_eq!((&a["unmet"], &a["blocked"], &a["over"]), (&json!([]), &json!(false), &json!(false)), "{id}");
            let count = |want: &dyn Fn(&str) -> bool| -> u64 {
                lo.values().filter(|(w, _)| want(&kind(w))).map(|(_, n)| u64::from(*n)).sum()
            };
            let rounds =
                u["loadout"].as_object().unwrap().iter().any(|(w, n)| kind(w) == "gun" && n.as_i64() > Some(0));
            let t = &m["training"];
            if t["kind"] == "range" {
                ranges += 1;
                let (air, ground) = (t["air_kills"].as_u64().unwrap_or(0), t["ground_kills"].as_u64().unwrap_or(0));
                assert!(rounds || count(&|k| k.ends_with("missile")) >= air, "{id}: {air} air kills");
                assert!(count(&|k| k.ends_with("bomb")) >= ground, "{id}: {ground} ground kills, no bombs for them");
            }
        }
        assert_eq!(ranges, 4, "the four jets' range lessons");
    }

    #[test]
    fn heaviest_loadouts_stay_under_the_maximum() {
        // No sourced loadout reaches a jet's maximum: the heaviest store on every station; a lower maximum is over.
        let heavy: [(&str, &[(u32, &str)]); 3] = [
            ("f16i", &[(1, "aim-120"), (2, "aim-120"), (3, "gbu-31"), (4, "tank-600")]),
            ("f35i", &[(1, "aim-9x"), (3, "gbu-31"), (4, "gbu-31"), (5, "aim-120")]),
            ("f15i", &[(1, "aim-120"), (2, "gbu-31v3"), (3, "gbu-31v3"), (4, "gbu-31v3"), (5, "gbu-31v3")]),
        ];
        for (id, stores) in heavy {
            let mut u = unit(id);
            let mut lo = default(&u);
            for &(s, w) in stores {
                assert!(put(&u, &mut lo, s, w, true), "{id} {s} {w}");
            }
            let a = crate::briefing::arming(&u, &weapons(), &lo);
            assert_eq!(a["over"], false, "{id}: {}", a["takeoff_kg"]);
            u["max_takeoff_kg"] = json!(a["takeoff_kg"].as_f64().unwrap() - 1.0);
            assert_eq!(crate::briefing::arming(&u, &weapons(), &lo)["over"], true);
        }
    }
}
