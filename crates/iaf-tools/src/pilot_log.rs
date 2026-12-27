//! Modern IAF's records (modern-iaf/docs/storage.md, data-formats.md §13): the pilots and their sorties, each sortie with
//! its debrief record, in one SQLite database (`user://modern-iaf.sqlite` in the game, `IafPilotLog`).
//!
//! The schema version is SQLite's `user_version`; `open` runs the missing migrations in one transaction. The step from
//! version 0 (a new file) also imports the JSON records the sim wrote before the database, from the folders beside it:
//! `pilots/<pilot id>.json` (the original game's pilot record shape) and the debrief files it names, looked up by file
//! name in `debriefs/`. The import runs once because it is part of that step; the JSON files stay where they are.
//!
//! The 1998 game (iaf-reborn's Pilot Records) keeps its pilots here too, in its own database file: the pilot list with
//! the original's photo index and selection, and each attempt as a sortie whose record is the attempt (`history`). Its
//! JSON records from before (`pilots/pilots.json`, `pilots/<id>.json`, `pilots/<id>.png`) come in by the same import.

use crate::combat_log;
use anyhow::{Context, Result, bail};
pub use rusqlite::Connection;
use rusqlite::{OptionalExtension, Transaction, TransactionBehavior, params};
use serde_json::{Map, Value, json};
use std::fs;
use std::path::Path;

/// The pilot until the front end's pilot list (the original game's default pilot).
pub const DEFAULT_PILOT: i64 = 14;

/// The migrations, in order: entry `i` takes the schema from version `i` to `i + 1`.
const MIGRATIONS: &[&str] = &[
    "CREATE TABLE pilots (id INTEGER PRIMARY KEY);
     CREATE TABLE sorties (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       pilot INTEGER NOT NULL REFERENCES pilots(id),
       mission_id INTEGER NOT NULL,
       mission TEXT NOT NULL,
       date TEXT NOT NULL,
       result INTEGER NOT NULL,
       elapsed_s REAL NOT NULL,
       debrief TEXT
     );
     CREATE INDEX sorties_pilot ON sorties (pilot, date);",
    // 1 → 2: the pilot's profile (the Pilot screen): the name, the nickname shown everywhere, the picture's file
    // (relative to the database's folder, "" = none).
    "ALTER TABLE pilots ADD COLUMN name TEXT NOT NULL DEFAULT '';
     ALTER TABLE pilots ADD COLUMN nickname TEXT NOT NULL DEFAULT '';
     ALTER TABLE pilots ADD COLUMN picture TEXT NOT NULL DEFAULT '';",
    // 2 → 3: the plane each sortie flew (the jet's unit id, the logbook's grouping), from its debrief's `plane` where
    // it has one; "" for the sorties before (the logbook takes their mission's jet).
    "ALTER TABLE sorties ADD COLUMN plane TEXT NOT NULL DEFAULT '';
     UPDATE sorties SET plane = COALESCE(json_extract(debrief, '$.plane'), '') WHERE json_valid(debrief);",
    // 3 → 4: each pilot's loadout per jet (the briefing's Arming page): station → store id as JSON text.
    "CREATE TABLE loadouts (
       pilot INTEGER NOT NULL,
       plane TEXT NOT NULL,
       stations TEXT NOT NULL,
       PRIMARY KEY (pilot, plane)
     );",
    // 4 → 5: the 1998 game's pilot list (iaf-reborn's Pilot Records): the pilot's place in the list, the original's
    // photo index (0..13 its own pictures, the pilot's id for the pilot's picture) and the selected pilot (1 on one
    // row).
    "ALTER TABLE pilots ADD COLUMN place INTEGER NOT NULL DEFAULT 0;
     ALTER TABLE pilots ADD COLUMN photo INTEGER NOT NULL DEFAULT 0;
     ALTER TABLE pilots ADD COLUMN selected INTEGER NOT NULL DEFAULT 0;",
    // 5 → 6: the pilot's named loadouts per jet (the Loadout screen's Saved list): station → store id as JSON text.
    "CREATE TABLE saved_loadouts (
       id INTEGER PRIMARY KEY AUTOINCREMENT,
       pilot INTEGER NOT NULL,
       plane TEXT NOT NULL,
       name TEXT NOT NULL,
       stations TEXT NOT NULL
     );
     CREATE INDEX saved_loadouts_pilot ON saved_loadouts (pilot, plane);",
    // 6 → 7: the enemy's skill the pilot picked (the Pilot screen; 0 low, 1 medium, 2 high; docs/ai.md §17), the
    // medium for every pilot before.
    "ALTER TABLE pilots ADD COLUMN skill INTEGER NOT NULL DEFAULT 1;",
    // 7 → 8: the sortie's combat record (`combat_log`: kills, ground targets, weapons, losses) as JSON text, from its
    // debrief's `combat` where it has one; NULL for the sorties before (they flew no counted combat).
    "ALTER TABLE sorties ADD COLUMN combat TEXT;
     UPDATE sorties SET combat = json_extract(debrief, '$.combat')
       WHERE json_valid(debrief) AND json_type(debrief, '$.combat') = 'object';",
    // 8 → 9: the player's own radio voice the pilot picked (the Pilot screen; 0 a man's, 1 a woman's;
    // modern-iaf/docs/sound.md §3.2), a man's for every pilot before.
    "ALTER TABLE pilots ADD COLUMN voice INTEGER NOT NULL DEFAULT 0;",
    // 9 → 10: each pilot's campaigns (modern-iaf/docs/campaign-plan.md §9.2): one row per pilot and campaign, its
    // status (in_progress, won, lost), the day to fly and the war state as JSON text (`iaf_campaign::State`).
    "CREATE TABLE campaigns (
       pilot INTEGER NOT NULL,
       campaign TEXT NOT NULL,
       status TEXT NOT NULL,
       day INTEGER NOT NULL,
       state TEXT NOT NULL,
       updated TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
       PRIMARY KEY (pilot, campaign)
     );",
];

/// The schema version this build writes.
pub const SCHEMA_VERSION: i64 = MIGRATIONS.len() as i64;

/// One sortie as the Pilot log lists it (the debrief itself: `debrief`).
#[derive(Debug, Clone, PartialEq)]
pub struct Sortie {
    pub id: i64,
    pub mission_id: i64,
    /// The mission's readable name (`ramon_takeoff`), "" when its debrief is missing.
    pub mission: String,
    /// Local, `YYYY-MM-DDTHH:MM:SS`.
    pub date: String,
    /// 1 pass, 0 fail.
    pub result: i64,
    pub elapsed_s: f64,
    pub has_debrief: bool,
    /// The jet's unit id (`f16i`), "" for a sortie stored before schema version 3.
    pub plane: String,
}

impl Sortie {
    pub fn to_json(&self) -> Value {
        json!({"id": self.id, "mission_id": self.mission_id, "mission": self.mission, "date": self.date,
               "result": self.result, "elapsed_s": self.elapsed_s, "has_debrief": self.has_debrief,
               "plane": self.plane})
    }
}

/// Opens the database at `db` (made with its folder when missing) at this build's schema, importing the JSON records
/// beside it on its first open. A database from a newer build is refused.
pub fn open(db: &Path) -> Result<Connection> {
    let dir = folder(db);
    fs::create_dir_all(dir).with_context(|| format!("records folder {}", dir.display()))?;
    let mut c = Connection::open(db).with_context(|| format!("records {}", db.display()))?;
    c.pragma_update(None, "foreign_keys", true)?;
    // At this build's schema: a read-only open (no write lock, no write).
    if c.pragma_query_value(None, "user_version", |r| r.get::<_, i64>(0))? == SCHEMA_VERSION {
        return Ok(c);
    }
    // Immediate: a second process opening a new file waits, then finds the schema made (and the import done).
    let tx = c.transaction_with_behavior(TransactionBehavior::Immediate)?;
    let v: i64 = tx.pragma_query_value(None, "user_version", |r| r.get(0))?;
    if v > SCHEMA_VERSION {
        bail!("{}: schema {v} is newer than this build's {SCHEMA_VERSION}", db.display());
    }
    for m in &MIGRATIONS[v as usize..] {
        tx.execute_batch(m)?;
    }
    if v == 0 {
        import_json(&tx, db)?;
    }
    tx.pragma_update(None, "user_version", SCHEMA_VERSION)?;
    tx.commit()?;
    Ok(c)
}

fn read_json(p: &Path) -> Option<Value> {
    serde_json::from_slice(&fs::read(p).ok()?).ok()
}

/// The JSON records in `dir/pilots` and `dir/debriefs` into the new tables, oldest first (a sortie's id is its place).
/// An unreadable pilot file is skipped; an attempt whose debrief file is gone keeps its result and date. A 1998-game
/// attempt (one naming no debrief file) is its own record. A file's missions are newest first: the sorties of
/// one date go in from its last mission, so `history` gives the file's order back. The 1998 game's pilot list
/// (`pilots.json`) comes in with each pilot's own picture (`<id>.png`, copied to `pictures/`).
fn import_json(tx: &Transaction, db: &Path) -> Result<()> {
    let dir = folder(db);
    let Ok(files) = fs::read_dir(dir.join("pilots")) else { return Ok(()) };
    if let Some(list) = read_json(&dir.join("pilots/pilots.json")) {
        let selected = combat_log::whole(&list["selected"]);
        for (i, p) in list["pilots"].as_array().into_iter().flatten().enumerate() {
            if !p["id"].is_number() {
                continue;
            }
            let id = combat_log::whole(&p["id"]);
            tx.execute(
                "INSERT OR REPLACE INTO pilots (id, place, name, nickname, photo, selected) VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
                params![
                    id,
                    i as i64,
                    p["name"].as_str().unwrap_or(""),
                    p["callsign"].as_str().unwrap_or(""),
                    combat_log::whole(&p["photo"]),
                    i as i64 == selected
                ],
            )?;
            let own = dir.join(format!("pilots/{id}.png"));
            if own.exists() {
                set_picture(tx, db, id, &own)?;
            }
        }
    }
    let mut rows = Vec::new();
    for f in files.flatten() {
        let p = f.path();
        let pilot = p.file_stem().and_then(|s| s.to_str()).and_then(|s| s.parse::<i64>().ok());
        if p.extension().is_none_or(|e| e != "json") {
            continue;
        }
        let (Some(pilot), Some(log)) = (pilot, read_json(&p)) else { continue };
        for m in log["missions"].as_array().into_iter().flatten().rev() {
            if !m["id"].is_number() {
                continue;
            }
            let mission_id = combat_log::whole(&m["id"]);
            for a in m["attempts"].as_array().into_iter().flatten() {
                let name = a["debrief"].as_str().and_then(|s| s.rsplit('/').next()).unwrap_or("");
                let d = (!name.is_empty()).then(|| read_json(&dir.join("debriefs").join(name))).flatten();
                let d = d.or_else(|| a.get("debrief").is_none().then(|| a.clone()));
                let date = a["date"].as_str().or(d.as_ref().and_then(|d| d["date"].as_str())).unwrap_or("");
                rows.push((date.to_string(), pilot, mission_id, combat_log::whole(&a["result"]), d));
            }
        }
    }
    rows.sort_by(|a, b| a.0.cmp(&b.0));
    for (date, pilot, mission_id, result, d) in rows {
        insert(tx, pilot, mission_id, &date, result, d.as_ref())?;
    }
    Ok(())
}

fn insert(c: &Connection, pilot: i64, mission_id: i64, date: &str, result: i64, d: Option<&Value>) -> Result<i64> {
    c.execute("INSERT OR IGNORE INTO pilots (id) VALUES (?1)", [pilot])?;
    let mission = d.and_then(|d| d["mission"].as_str()).unwrap_or("");
    let elapsed = d.and_then(|d| d["elapsed_s"].as_f64()).unwrap_or(0.0);
    let plane = d.and_then(|d| d["plane"].as_str()).unwrap_or("");
    let combat = d.map(|d| &d["combat"]).filter(|c| c.is_object()).map(Value::to_string);
    c.execute(
        "INSERT INTO sorties (pilot, mission_id, mission, date, result, elapsed_s, debrief, plane, combat)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
        params![pilot, mission_id, mission, date, result, elapsed, d.map(|d| d.to_string()), plane, combat],
    )?;
    Ok(c.last_insert_rowid())
}

/// Stores a flown sortie of mission `mission_id` (its menu id) with its debrief record (training.md §4 plus `date`,
/// `elapsed_s` and `plane`, the jet's unit id; `pass` gives the result, or a 1998-game attempt's `result`). Its id.
pub fn log_sortie(c: &Connection, pilot: i64, mission_id: i64, debrief: &Value) -> Result<i64> {
    let date = debrief["date"].as_str().unwrap_or("");
    let result = match &debrief["result"] {
        r @ Value::Number(_) => combat_log::whole(r),
        _ => i64::from(debrief["pass"].as_bool().unwrap_or(false)),
    };
    insert(c, pilot, mission_id, date, result, Some(debrief))
}

/// The pilot's sorties, oldest first.
pub fn sorties(c: &Connection, pilot: i64) -> Result<Vec<Sortie>> {
    let mut q = c.prepare(
        "SELECT id, mission_id, mission, date, result, elapsed_s, debrief IS NOT NULL, plane FROM sorties
         WHERE pilot = ?1 ORDER BY date, id",
    )?;
    let rows = q.query_map([pilot], |r| {
        Ok(Sortie {
            id: r.get(0)?,
            mission_id: r.get(1)?,
            mission: r.get(2)?,
            date: r.get(3)?,
            result: r.get(4)?,
            elapsed_s: r.get(5)?,
            has_debrief: r.get(6)?,
            plane: r.get(7)?,
        })
    })?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

/// The debrief record of sortie `id`, None when it has none.
pub fn debrief(c: &Connection, id: i64) -> Result<Option<Value>> {
    let t: Option<Option<String>> =
        c.query_row("SELECT debrief FROM sorties WHERE id = ?1", [id], |r| r.get(0)).optional()?;
    Ok(t.flatten().and_then(|t| serde_json::from_str(&t).ok()))
}

/// The 1998 game's mission history of the pilot (iaf-reborn's pilots.gd): `[{id: <menu id>, attempts: [<each
/// sortie's record with its `result`>]}]`, the missions newest first by their first sortie, each mission's attempts
/// oldest first. By the sorties' ids, the order they were stored in (a local date can step back).
pub fn history(c: &Connection, pilot: i64) -> Result<Value> {
    let mut q = c.prepare("SELECT mission_id, result, debrief FROM sorties WHERE pilot = ?1 ORDER BY id")?;
    let rows =
        q.query_map([pilot], |r| Ok((r.get::<_, i64>(0)?, r.get::<_, i64>(1)?, r.get::<_, Option<String>>(2)?)))?;
    let mut missions: Vec<Value> = Vec::new();
    for row in rows {
        let (mission_id, result, d) = row?;
        let mut a = d.and_then(|d| serde_json::from_str::<Value>(&d).ok()).filter(Value::is_object);
        let a = a.get_or_insert_with(|| json!({}));
        a["result"] = json!(result);
        match missions.iter_mut().find(|m| m["id"] == mission_id) {
            Some(m) => m["attempts"].as_array_mut().expect("attempts").push(a.take()),
            None => missions.push(json!({"id": mission_id, "attempts": [a.take()]})),
        }
    }
    missions.reverse();
    Ok(Value::Array(missions))
}

/// Home's and Training's view of the pilot's log: `flights`, `flight_time_s`, `last` ({mission_id, result} of the
/// newest sortie, null before the first) and `missions` (by menu id: `status`, the last result, and `best_s`, the
/// shortest pass, 0 = none).
pub fn summary(c: &Connection, pilot: i64) -> Result<Value> {
    let all = sorties(c, pilot)?;
    let mut missions = Map::new();
    for s in &all {
        let m = missions.entry(s.mission_id.to_string()).or_insert_with(|| json!({"best_s": 0.0}));
        m["status"] = json!(s.result);
        let best = m["best_s"].as_f64().unwrap_or(0.0);
        if s.result == 1 && s.elapsed_s > 0.0 && (best == 0.0 || s.elapsed_s < best) {
            m["best_s"] = json!(s.elapsed_s);
        }
    }
    Ok(json!({
        "flights": all.len(),
        "flight_time_s": all.iter().map(|s| s.elapsed_s).sum::<f64>(),
        "last": all.last().map(|s| json!({"mission_id": s.mission_id, "result": s.result})),
        "missions": missions,
    }))
}

/// The Pilot screen's logbook: per plane flown, most hours first, `plane` (the unit id), `time_s`, `flights`, `passes`,
/// `fails` and `missions` (per mission, by menu id: `mission_id`, `mission`, `flights`, `passes`, `fails`, `time_s`).
/// A sortie stored without its plane (before schema version 3) counts for `units[<its menu id>]`, its mission's jet.
pub fn logbook(c: &Connection, pilot: i64, units: &Map<String, Value>) -> Result<Value> {
    fn add(v: &mut Value, s: &Sortie) {
        v["time_s"] = json!(v["time_s"].as_f64().unwrap_or(0.0) + s.elapsed_s);
        for k in ["flights", if s.result == 1 { "passes" } else { "fails" }] {
            v[k] = json!(v[k].as_i64().unwrap_or(0) + 1);
        }
    }
    let zero = json!({"time_s": 0.0, "flights": 0, "passes": 0, "fails": 0});
    let mut planes = Map::new();
    for s in sorties(c, pilot)? {
        let unit = units.get(&s.mission_id.to_string()).and_then(Value::as_str).unwrap_or("");
        let plane = if s.plane.is_empty() { unit } else { &s.plane };
        let p = planes.entry(plane).or_insert_with(|| {
            let mut p = zero.clone();
            p["plane"] = json!(plane);
            p["missions"] = json!({});
            p
        });
        // Keyed by the zero-padded menu id, so the missions come out in menu order.
        let m = p["missions"].as_object_mut().expect("missions").entry(format!("{:09}", s.mission_id));
        let m = m.or_insert_with(|| {
            let mut m = zero.clone();
            m["mission_id"] = json!(s.mission_id);
            m["mission"] = json!(s.mission);
            m
        });
        add(m, &s);
        add(p, &s);
    }
    let mut out: Vec<Value> = planes.into_values().collect();
    for p in &mut out {
        p["missions"] = Value::Array(p["missions"].as_object().into_iter().flat_map(|m| m.values().cloned()).collect());
    }
    out.sort_by(|a, b| b["time_s"].as_f64().partial_cmp(&a["time_s"].as_f64()).unwrap_or(std::cmp::Ordering::Equal));
    Ok(Value::Array(out))
}

/// The training course's logbook of jet `jet` (`course::Course::logbook`): the pilot's sorties in that jet whose
/// debrief names a course lesson (`lesson`) with its grade (`grade`), oldest first. Null for a jet without a course.
pub fn course_logbook(c: &Connection, pilot: i64, jet: &str) -> Result<Value> {
    let course = crate::course::course();
    if !course.jets.contains_key(jet) {
        return Ok(Value::Null);
    }
    let mut q = c.prepare(
        "SELECT json_extract(debrief, '$.lesson'), json_extract(debrief, '$.grade'), date FROM sorties
         WHERE pilot = ?1 AND plane = ?2 AND json_valid(debrief) AND json_extract(debrief, '$.lesson') IS NOT NULL
         ORDER BY date, id",
    )?;
    let rows = q.query_map(params![pilot, jet], |r| {
        Ok((r.get::<_, String>(0)?, r.get::<_, Option<String>>(1)?.unwrap_or_default(), r.get::<_, String>(2)?))
    })?;
    Ok(course.logbook(jet, &rows.collect::<rusqlite::Result<Vec<_>>>()?))
}

/// The combat logbook (`combat_log`): with `sortie` that sortie's record, else the sum of the pilot's sorties. Its
/// `totals` (`combat_log::totals`) and lists (`combat_log::lists`); without `sortie` also `flights`, the sorties
/// with combat newest first: `id`, `date`, `mission_id`, `mission`, `plane`, `air_kills`, `ground`, `lost`.
pub fn combat(c: &Connection, pilot: i64, sortie: Option<i64>) -> Result<Value> {
    let mut q = c.prepare(
        "SELECT id, date, mission_id, mission, plane, combat FROM sorties
         WHERE combat IS NOT NULL AND (?2 IS NULL AND pilot = ?1 OR id = ?2) ORDER BY date DESC, id DESC",
    )?;
    let rows = q.query_map(params![pilot, sortie], |r| {
        Ok((
            r.get::<_, i64>(0)?,
            r.get::<_, String>(1)?,
            r.get::<_, i64>(2)?,
            r.get::<_, String>(3)?,
            r.get::<_, String>(4)?,
            r.get::<_, String>(5)?,
        ))
    })?;
    let mut records = Vec::new();
    let mut flights = Vec::new();
    for row in rows {
        let (id, date, mission_id, mission, plane, text) = row?;
        let r: Value = serde_json::from_str(&text).unwrap_or_else(|_| json!({}));
        if !combat_log::is_combat(&r) {
            continue;
        }
        let t = combat_log::totals(&r);
        flights.push(json!({"id": id, "date": date, "mission_id": mission_id, "mission": mission, "plane": plane,
                            "air_kills": t["air_kills"], "ground": t["ground"], "lost": t["lost"]}));
        records.push(r);
    }
    let all = combat_log::sum(&records);
    let mut out = combat_log::lists(&all);
    out["totals"] = combat_log::totals(&all);
    if sortie.is_none() {
        out["flights"] = Value::Array(flights);
    }
    Ok(out)
}

/// Deletes the pilot's sorties and their debriefs (the Pilot screen's Reset); the profile stays. How many went.
pub fn reset(c: &Connection, pilot: i64) -> Result<usize> {
    Ok(c.execute("DELETE FROM sorties WHERE pilot = ?1", [pilot])?)
}

/// Deletes the pilot (the Pilot screen's Delete profile): its sorties with their debriefs, its loadouts, its row and its
/// picture file.
pub fn delete_pilot(c: &Connection, db: &Path, pilot: i64) -> Result<()> {
    let picture: Option<String> =
        c.query_row("SELECT picture FROM pilots WHERE id = ?1", [pilot], |r| r.get(0)).optional()?;
    let tx = c.unchecked_transaction()?;
    tx.execute("DELETE FROM sorties WHERE pilot = ?1", [pilot])?;
    tx.execute("DELETE FROM loadouts WHERE pilot = ?1", [pilot])?;
    tx.execute("DELETE FROM saved_loadouts WHERE pilot = ?1", [pilot])?;
    tx.execute("DELETE FROM campaigns WHERE pilot = ?1", [pilot])?;
    tx.execute("DELETE FROM pilots WHERE id = ?1", [pilot])?;
    tx.commit()?;
    if let Some(p) = picture.filter(|p| !p.is_empty()) {
        let _ = fs::remove_file(folder(db).join(p));
    }
    Ok(())
}

/// The pilot's saved war of campaign `id` (its state as JSON text), none when not started.
pub fn campaign(c: &Connection, pilot: i64, id: &str) -> Result<Option<String>> {
    Ok(c.query_row("SELECT state FROM campaigns WHERE pilot = ?1 AND campaign = ?2", params![pilot, id], |r| r.get(0))
        .optional()?)
}

/// Saves the pilot's war of campaign `id` (one transaction: a crash keeps the step before, §9.2); `state` None
/// deletes it (Start over).
pub fn set_campaign(c: &Connection, pilot: i64, id: &str, status: &str, day: i64, state: Option<&str>) -> Result<()> {
    match state {
        Some(st) => c.execute(
            "INSERT INTO campaigns (pilot, campaign, status, day, state) VALUES (?1, ?2, ?3, ?4, ?5)
             ON CONFLICT (pilot, campaign) DO UPDATE SET status = ?3, day = ?4, state = ?5,
               updated = datetime('now', 'localtime')",
            params![pilot, id, status, day, st],
        )?,
        None => c.execute("DELETE FROM campaigns WHERE pilot = ?1 AND campaign = ?2", params![pilot, id])?,
    };
    Ok(())
}

/// The pilot's saved loadout for `plane` (the jet's unit id) as stored ({"3": {"id": "mk-82", "count": 3}, …}), none
/// when never saved.
pub fn loadout(c: &Connection, pilot: i64, plane: &str) -> Result<Option<Value>> {
    let s: Option<String> = c
        .query_row("SELECT stations FROM loadouts WHERE pilot = ?1 AND plane = ?2", params![pilot, plane], |r| r.get(0))
        .optional()?;
    Ok(s.and_then(|s| serde_json::from_str(&s).ok()))
}

/// Stores the pilot's loadout for `plane`; none deletes it (the Arming page's Reset: the mission's default again).
pub fn set_loadout(c: &Connection, pilot: i64, plane: &str, stations: Option<&Value>) -> Result<()> {
    match stations {
        Some(v) => c.execute(
            "INSERT INTO loadouts (pilot, plane, stations) VALUES (?1, ?2, ?3)
             ON CONFLICT (pilot, plane) DO UPDATE SET stations = excluded.stations",
            params![pilot, plane, v.to_string()],
        )?,
        None => c.execute("DELETE FROM loadouts WHERE pilot = ?1 AND plane = ?2", params![pilot, plane])?,
    };
    Ok(())
}

/// The pilot's named loadouts for `plane` (the Loadout screen's Saved list), oldest first: [{id, name, stations}].
pub fn saved_loadouts(c: &Connection, pilot: i64, plane: &str) -> Result<Value> {
    let rows: Vec<(i64, String, String)> = c
        .prepare("SELECT id, name, stations FROM saved_loadouts WHERE pilot = ?1 AND plane = ?2 ORDER BY id")?
        .query_map(params![pilot, plane], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?
        .collect::<rusqlite::Result<_>>()?;
    Ok(Value::Array(
        rows.into_iter()
            .map(|(id, name, st)| json!({"id": id, "name": name, "stations": serde_json::from_str::<Value>(&st).unwrap_or(json!({}))}))
            .collect(),
    ))
}

/// Saves `stations` as the pilot's loadout `name` for `plane` (trimmed; a name the pilot already gave this jet is
/// replaced): its id. An empty name is refused.
pub fn save_loadout(c: &Connection, pilot: i64, plane: &str, name: &str, stations: &Value) -> Result<i64> {
    let name = name.trim();
    if name.is_empty() {
        bail!("a saved loadout needs a name");
    }
    let old: Option<i64> = c
        .query_row(
            "SELECT id FROM saved_loadouts WHERE pilot = ?1 AND plane = ?2 AND name = ?3",
            params![pilot, plane, name],
            |r| r.get(0),
        )
        .optional()?;
    if let Some(id) = old {
        c.execute("UPDATE saved_loadouts SET stations = ?1 WHERE id = ?2", params![stations.to_string(), id])?;
        return Ok(id);
    }
    c.execute(
        "INSERT INTO saved_loadouts (pilot, plane, name, stations) VALUES (?1, ?2, ?3, ?4)",
        params![pilot, plane, name, stations.to_string()],
    )?;
    Ok(c.last_insert_rowid())
}

/// Deletes the pilot's saved loadout `id`; false when the pilot has none by that id.
pub fn delete_saved_loadout(c: &Connection, pilot: i64, id: i64) -> Result<bool> {
    Ok(c.execute("DELETE FROM saved_loadouts WHERE id = ?1 AND pilot = ?2", params![id, pilot])? > 0)
}

/// The pilots with a profile (a name or a nickname), by their place in the 1998 game's list, then by id: each as
/// `pilot` answers it plus `id`, `photo` and `selected` (the 1998 game's photo index and selection).
pub fn pilots(c: &Connection, db: &Path) -> Result<Value> {
    let rows: Vec<(i64, i64, bool)> = c
        .prepare("SELECT id, photo, selected FROM pilots WHERE name != '' OR nickname != '' ORDER BY place, id")?
        .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?
        .collect::<rusqlite::Result<_>>()?;
    let mut out = Vec::new();
    for (id, photo, selected) in rows {
        let mut p = pilot(c, db, id)?;
        p["id"] = json!(id);
        p["photo"] = json!(photo);
        p["selected"] = json!(selected);
        out.push(p);
    }
    Ok(Value::Array(out))
}

/// Stores the pilot's place in the 1998 game's list and its photo index (0..13 the original's pictures, the pilot's
/// id for its own).
pub fn set_place(c: &Connection, pilot: i64, place: i64, photo: i64) -> Result<()> {
    c.execute(
        "INSERT INTO pilots (id, place, photo) VALUES (?1, ?2, ?3)
         ON CONFLICT (id) DO UPDATE SET place = excluded.place, photo = excluded.photo",
        params![pilot, place, photo],
    )?;
    Ok(())
}

/// Makes `pilot` the selected one of the 1998 game's pilot list.
pub fn select_pilot(c: &Connection, pilot: i64) -> Result<()> {
    c.execute("UPDATE pilots SET selected = (id = ?1)", [pilot])?;
    Ok(())
}

/// Makes a new pilot with `name` and `nickname`: its id (the next free one).
pub fn add_pilot(c: &Connection, name: &str, nickname: &str) -> Result<i64> {
    c.execute("INSERT INTO pilots (name, nickname) VALUES (?1, ?2)", params![name, nickname])?;
    Ok(c.last_insert_rowid())
}

/// The folder of the pilots' pictures beside the database.
const PICTURES: &str = "pictures";

/// The pilot's profile: `name`, `nickname`, `picture` (the picture file's absolute path, "" = none), `skill` (the
/// enemy's, 0..2) and `voice` (the player's radio voice: 0 a man's, 1 a woman's); empty strings, the medium skill and
/// a man's voice for a pilot never stored.
pub fn pilot(c: &Connection, db: &Path, pilot: i64) -> Result<Value> {
    let row: Option<(String, String, String, i64, i64)> = c
        .query_row("SELECT name, nickname, picture, skill, voice FROM pilots WHERE id = ?1", [pilot], |r| {
            Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?, r.get(4)?))
        })
        .optional()?;
    let (name, nickname, picture, skill, voice) = row.unwrap_or((String::new(), String::new(), String::new(), 1, 0));
    let picture = if picture.is_empty() { picture } else { folder(db).join(picture).to_string_lossy().into_owned() };
    Ok(json!({"name": name, "nickname": nickname, "picture": picture, "skill": skill, "voice": voice}))
}

/// Stores the player's radio voice the pilot picked: 0 a man's, 1 a woman's (anything else a man's; the pilot made
/// when new).
pub fn set_voice(c: &Connection, pilot: i64, voice: i64) -> Result<()> {
    c.execute(
        "INSERT INTO pilots (id, voice) VALUES (?1, ?2) ON CONFLICT (id) DO UPDATE SET voice = excluded.voice",
        params![pilot, i64::from(voice == 1)],
    )?;
    Ok(())
}

/// Stores the enemy's skill the pilot picked, clamped to 0..2 (the pilot made when new).
pub fn set_skill(c: &Connection, pilot: i64, skill: i64) -> Result<()> {
    c.execute(
        "INSERT INTO pilots (id, skill) VALUES (?1, ?2) ON CONFLICT (id) DO UPDATE SET skill = excluded.skill",
        params![pilot, skill.clamp(0, 2)],
    )?;
    Ok(())
}

/// Stores the pilot's name and nickname (the pilot made when new).
pub fn set_pilot(c: &Connection, pilot: i64, name: &str, nickname: &str) -> Result<()> {
    c.execute(
        "INSERT INTO pilots (id, name, nickname) VALUES (?1, ?2, ?3)
         ON CONFLICT (id) DO UPDATE SET name = excluded.name, nickname = excluded.nickname",
        params![pilot, name, nickname],
    )?;
    Ok(())
}

/// Copies the picture file `src` to `pictures/pilot-<id>.<its extension>` beside the database and stores that path
/// (the pilot's earlier picture removed); an empty `src` removes the picture. Its absolute path ("" = none).
pub fn set_picture(c: &Connection, db: &Path, pilot: i64, src: &Path) -> Result<String> {
    let dir = folder(db);
    let old: Option<String> =
        c.query_row("SELECT picture FROM pilots WHERE id = ?1", [pilot], |r| r.get(0)).optional()?;
    let mut rel = String::new();
    if !src.as_os_str().is_empty() {
        let ext = src.extension().and_then(|e| e.to_str()).unwrap_or("png").to_lowercase();
        rel = format!("{PICTURES}/pilot-{pilot}.{ext}");
        fs::create_dir_all(dir.join(PICTURES))?;
        let to = dir.join(&rel);
        // The stored copy picked again: copying a file onto itself would empty it.
        if fs::canonicalize(src).ok() != fs::canonicalize(&to).ok() || !to.exists() {
            fs::copy(src, &to).with_context(|| format!("picture {}", src.display()))?;
        }
    }
    if let Some(old) = old.filter(|o| !o.is_empty() && *o != rel) {
        let _ = fs::remove_file(dir.join(old));
    }
    c.execute(
        "INSERT INTO pilots (id, picture) VALUES (?1, ?2) ON CONFLICT (id) DO UPDATE SET picture = excluded.picture",
        params![pilot, rel],
    )?;
    Ok(if rel.is_empty() { rel } else { dir.join(rel).to_string_lossy().into_owned() })
}

fn folder(db: &Path) -> &Path {
    db.parent().filter(|d| !d.as_os_str().is_empty()).unwrap_or(Path::new("."))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A test's own folder, removed when it goes out of scope: declared before the connection, it drops after it
    /// (Windows refuses to delete an open database file).
    struct Temp(std::path::PathBuf);

    impl std::ops::Deref for Temp {
        type Target = Path;
        fn deref(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for Temp {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn temp(name: &str) -> Temp {
        let d = std::env::temp_dir().join(format!("iaf-pilot-log-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        Temp(d)
    }

    fn rec(mission: &str, pass: bool, date: &str, elapsed: f64) -> Value {
        json!({"mission": mission, "pass": pass, "reasons": [], "items": [], "date": date, "elapsed_s": elapsed})
    }

    #[test]
    fn schema_is_made_once_at_its_version() {
        let d = temp("schema");
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        let v: i64 = c.pragma_query_value(None, "user_version", |r| r.get(0)).unwrap();
        assert_eq!(v, SCHEMA_VERSION);
        log_sortie(&c, DEFAULT_PILOT, 2011, &rec("ramon_startup", true, "2026-11-02T07:52:00", 112.0)).unwrap();
        drop(c);
        // Opened again: no migration runs, the sortie stays.
        let c = open(&db).unwrap();
        assert_eq!(sorties(&c, DEFAULT_PILOT).unwrap().len(), 1);
        // A newer build's file is refused.
        c.pragma_update(None, "user_version", SCHEMA_VERSION + 1).unwrap();
        drop(c);
        assert!(open(&db).is_err());
    }

    #[test]
    fn sortie_round_trip_and_summary() {
        let d = temp("trip");
        let c = open(&d.join("modern-iaf.sqlite")).unwrap();
        let fail = rec("ramon_takeoff", false, "2026-11-02T08:05:00", 300.0);
        let pass = rec("ramon_takeoff", true, "2026-11-02T08:11:00", 660.0);
        let a = log_sortie(&c, DEFAULT_PILOT, 2012, &fail).unwrap();
        let b = log_sortie(&c, DEFAULT_PILOT, 2012, &pass).unwrap();
        log_sortie(&c, 3, 2011, &rec("ramon_startup", true, "2026-11-02T07:00:00", 50.0)).unwrap();
        assert_eq!(debrief(&c, b).unwrap(), Some(pass));
        let s = sorties(&c, DEFAULT_PILOT).unwrap();
        assert_eq!(s.iter().map(|s| (s.id, s.result)).collect::<Vec<_>>(), [(a, 0), (b, 1)]);
        assert_eq!((s[1].mission.as_str(), s[1].elapsed_s, s[1].has_debrief), ("ramon_takeoff", 660.0, true));
        let sum = summary(&c, DEFAULT_PILOT).unwrap();
        assert_eq!(sum["flights"], 2);
        assert_eq!(sum["flight_time_s"], 960.0);
        assert_eq!(sum["last"], json!({"mission_id": 2012, "result": 1}));
        assert_eq!(sum["missions"]["2012"], json!({"status": 1, "best_s": 660.0}));
        assert_eq!(summary(&c, 99).unwrap()["last"], Value::Null);
    }

    #[test]
    fn pilot_profile_round_trip() {
        let d = temp("profile");
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        assert_eq!(
            pilot(&c, &db, DEFAULT_PILOT).unwrap(),
            json!({"name": "", "nickname": "", "picture": "", "skill": 1, "voice": 0})
        );
        set_pilot(&c, DEFAULT_PILOT, "Noa Golan", "Viper").unwrap();
        let src = d.join("me.JPG");
        fs::write(&src, b"jpeg").unwrap();
        let to = set_picture(&c, &db, DEFAULT_PILOT, &src).unwrap();
        assert_eq!(fs::read(&to).unwrap(), b"jpeg");
        assert_eq!(
            pilot(&c, &db, DEFAULT_PILOT).unwrap(),
            json!({"name": "Noa Golan", "nickname": "Viper", "picture": to, "skill": 1, "voice": 0})
        );
        // The enemy's skill, kept within its three levels; the name stays.
        set_skill(&c, DEFAULT_PILOT, 2).unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["skill"], 2);
        set_skill(&c, DEFAULT_PILOT, 9).unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["skill"], 2);
        set_skill(&c, DEFAULT_PILOT, 0).unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["name"], "Noa Golan");
        // The radio voice: a woman's, then anything else a man's; the skill stays.
        set_voice(&c, DEFAULT_PILOT, 1).unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["voice"], 1);
        set_voice(&c, DEFAULT_PILOT, 7).unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["voice"], 0);
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["skill"], 0);
        // Another picture replaces the file; the name stays.
        let png = d.join("me.png");
        fs::write(&png, b"png").unwrap();
        let to2 = set_picture(&c, &db, DEFAULT_PILOT, &png).unwrap();
        assert!(!Path::new(&to).exists() && Path::new(&to2).exists());
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["name"], "Noa Golan");
        // The stored copy picked again keeps its bytes.
        assert_eq!(set_picture(&c, &db, DEFAULT_PILOT, Path::new(&to2)).unwrap(), to2);
        assert_eq!(fs::read(&to2).unwrap(), b"png");
        // No picture: the file goes.
        assert_eq!(set_picture(&c, &db, DEFAULT_PILOT, Path::new("")).unwrap(), "");
        assert!(!Path::new(&to2).exists() && pilot(&c, &db, DEFAULT_PILOT).unwrap()["picture"] == "");
        // A pilot made by a sortie has an empty profile.
        log_sortie(&c, 3, 2011, &rec("ramon_startup", true, "2026-11-02T07:00:00", 50.0)).unwrap();
        assert_eq!(pilot(&c, &db, 3).unwrap()["nickname"], "");
    }

    /// A version-1 file (before the profile) gains the profile's columns, its pilots and sorties kept.
    #[test]
    fn version_1_migrates_to_the_profile() {
        let d = temp("v1");
        let db = d.join("modern-iaf.sqlite");
        let c = Connection::open(&db).unwrap();
        c.execute_batch(MIGRATIONS[0]).unwrap();
        c.pragma_update(None, "user_version", 1).unwrap();
        c.execute("INSERT INTO pilots (id) VALUES (14)", []).unwrap();
        c.execute(
            "INSERT INTO sorties (pilot, mission_id, mission, date, result, elapsed_s) VALUES (14, 2011, '', '', 1, 1.0)",
            [],
        )
        .unwrap();
        drop(c);
        let c = open(&db).unwrap();
        assert_eq!(c.pragma_query_value(None, "user_version", |r| r.get::<_, i64>(0)).unwrap(), SCHEMA_VERSION);
        assert_eq!(sorties(&c, DEFAULT_PILOT).unwrap().len(), 1);
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["skill"], 1, "the medium skill");
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["voice"], 0, "a man's voice");
        set_pilot(&c, DEFAULT_PILOT, "Noa", "").unwrap();
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["name"], "Noa");
    }

    fn flown(mission: &str, pass: bool, date: &str, elapsed: f64, plane: &str) -> Value {
        let mut r = rec(mission, pass, date, elapsed);
        r["plane"] = json!(plane);
        r
    }

    /// The logbook per plane, most hours first, its missions' passes and fails; a sortie without its plane counts
    /// for its mission's jet. Reset empties the log, the profile kept.
    #[test]
    fn logbook_per_plane_and_reset() {
        let d = temp("logbook");
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        set_pilot(&c, DEFAULT_PILOT, "Noa", "Viper").unwrap();
        log_sortie(&c, DEFAULT_PILOT, 2012, &flown("ramon_takeoff", false, "2026-11-02T08:05:00", 300.0, "f16i"))
            .unwrap();
        log_sortie(&c, DEFAULT_PILOT, 2012, &flown("ramon_takeoff", true, "2026-11-02T08:11:00", 660.0, "f16i"))
            .unwrap();
        // Stored before the plane column: its mission's jet from `units`.
        log_sortie(&c, DEFAULT_PILOT, 2011, &rec("ramon_startup", true, "2026-11-02T07:52:00", 112.0)).unwrap();
        log_sortie(&c, DEFAULT_PILOT, 2031, &flown("nevatim_startup", true, "2026-11-03T09:00:00", 90.0, "f35i"))
            .unwrap();
        log_sortie(&c, 3, 2011, &flown("ramon_startup", true, "2026-11-02T07:00:00", 50.0, "f16i")).unwrap();
        let units = json!({"2011": "f16i", "2031": "f35i"});
        let book = logbook(&c, DEFAULT_PILOT, units.as_object().unwrap()).unwrap();
        assert_eq!(
            book,
            json!([
                {"plane": "f16i", "time_s": 1072.0, "flights": 3, "passes": 2, "fails": 1, "missions": [
                    {"mission_id": 2011, "mission": "ramon_startup", "time_s": 112.0, "flights": 1, "passes": 1, "fails": 0},
                    {"mission_id": 2012, "mission": "ramon_takeoff", "time_s": 960.0, "flights": 2, "passes": 1, "fails": 1},
                ]},
                {"plane": "f35i", "time_s": 90.0, "flights": 1, "passes": 1, "fails": 0, "missions": [
                    {"mission_id": 2031, "mission": "nevatim_startup", "time_s": 90.0, "flights": 1, "passes": 1, "fails": 0},
                ]},
            ])
        );
        assert_eq!(sorties(&c, DEFAULT_PILOT).unwrap()[0].plane, "");
        assert_eq!(reset(&c, DEFAULT_PILOT).unwrap(), 4);
        assert_eq!(logbook(&c, DEFAULT_PILOT, &Map::new()).unwrap(), json!([]));
        assert_eq!(summary(&c, DEFAULT_PILOT).unwrap()["flights"], 0);
        assert_eq!(pilot(&c, &db, DEFAULT_PILOT).unwrap()["nickname"], "Viper");
        // Another pilot's log stays.
        assert_eq!(sorties(&c, 3).unwrap().len(), 1);
    }

    #[test]
    fn course_logbook_of_the_jet() {
        let d = temp("course");
        let c = open(&d.join("modern-iaf.sqlite")).unwrap();
        let lesson = |lesson: &str, grade: &str, date: &str, plane: &str| {
            let mut r = flown("x", grade != "unsat", date, 60.0, plane);
            r["lesson"] = json!(lesson);
            r["grade"] = json!(grade);
            r
        };
        log_sortie(&c, DEFAULT_PILOT, 1, &lesson("ground.cockpit", "unsat", "2026-11-28T08:00:00", "f16i")).unwrap();
        log_sortie(&c, DEFAULT_PILOT, 1, &lesson("ground.cockpit", "pass", "2026-11-28T09:00:00", "f16i")).unwrap();
        log_sortie(&c, DEFAULT_PILOT, 1, &lesson("ground.engine", "pass", "2026-11-28T10:00:00", "f35i")).unwrap();
        // Outside the course: no lesson.
        log_sortie(&c, DEFAULT_PILOT, 2012, &flown("ramon_takeoff", true, "2026-11-28T11:00:00", 60.0, "f16i"))
            .unwrap();
        let book = course_logbook(&c, DEFAULT_PILOT, "f16i").unwrap();
        assert_eq!(book["phases"][0]["results"][0]["best"], "pass");
        assert_eq!(book["phases"][0]["results"][0]["attempts"], 2);
        assert_eq!(book["phases"][0]["passed"], 1);
        assert_eq!(book["next"], "ground.engine", "the F-35I's sortie counts for its own course");
        assert_eq!(course_logbook(&c, DEFAULT_PILOT, "f35i").unwrap()["next"], "ground.cockpit");
        assert_eq!(course_logbook(&c, DEFAULT_PILOT, "f15").unwrap(), Value::Null);
    }

    /// Only pilots with a name are listed; a new pilot takes the next free id.
    #[test]
    fn pilots_list_and_add() {
        let d = temp("pilots");
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        assert_eq!(pilots(&c, &db).unwrap(), json!([]));
        // A pilot made by a sortie has no profile yet.
        log_sortie(&c, DEFAULT_PILOT, 2011, &rec("ramon_startup", true, "2026-11-02T07:00:00", 50.0)).unwrap();
        assert_eq!(pilots(&c, &db).unwrap(), json!([]));
        set_pilot(&c, DEFAULT_PILOT, "Noa", "Viper").unwrap();
        let id = add_pilot(&c, "Dana", "").unwrap();
        assert_eq!(id, DEFAULT_PILOT + 1);
        assert_eq!(
            pilots(&c, &db).unwrap(),
            json!([{"id": DEFAULT_PILOT, "name": "Noa", "nickname": "Viper", "picture": "", "photo": 0, "selected": false,
                    "skill": 1, "voice": 0},
                   {"id": id, "name": "Dana", "nickname": "", "picture": "", "photo": 0, "selected": false, "skill": 1,
                    "voice": 0}])
        );
    }

    /// A version-2 file gains the sorties' plane, from the debrief's `plane` where it has one.
    #[test]
    fn version_2_migrates_to_the_plane() {
        let d = temp("v2");
        let db = d.join("modern-iaf.sqlite");
        let c = Connection::open(&db).unwrap();
        c.execute_batch(MIGRATIONS[0]).unwrap();
        c.execute_batch(MIGRATIONS[1]).unwrap();
        c.pragma_update(None, "user_version", 2).unwrap();
        c.execute("INSERT INTO pilots (id) VALUES (14)", []).unwrap();
        for (d, mission) in [(Some(json!({"plane": "f35i"})), 2031), (Some(json!({})), 2011), (None, 2012)] {
            c.execute(
                "INSERT INTO sorties (pilot, mission_id, mission, date, result, elapsed_s, debrief)
                 VALUES (14, ?1, '', '', 1, 1.0, ?2)",
                params![mission, d.map(|d| d.to_string())],
            )
            .unwrap();
        }
        drop(c);
        let c = open(&db).unwrap();
        let planes: Vec<String> = sorties(&c, DEFAULT_PILOT).unwrap().into_iter().map(|s| s.plane).collect();
        assert_eq!(planes, ["f35i", "", ""]);
    }

    #[test]
    fn loadout_per_pilot_per_jet_and_version_3_migrates() {
        let d = temp("loadouts");
        let db = d.join("modern-iaf.sqlite");
        let c = Connection::open(&db).unwrap();
        for m in &MIGRATIONS[..3] {
            c.execute_batch(m).unwrap();
        }
        c.pragma_update(None, "user_version", 3).unwrap();
        drop(c);
        let c = open(&db).unwrap();
        assert_eq!(loadout(&c, 14, "f16i").unwrap(), None);
        let lo = json!({"3": "mk-84", "7": "mk-84"});
        set_loadout(&c, 14, "f16i", Some(&lo)).unwrap();
        set_loadout(&c, 14, "f35i", Some(&json!({"4": "gbu-31"}))).unwrap();
        set_loadout(&c, 15, "f16i", Some(&json!({}))).unwrap();
        assert_eq!(loadout(&c, 14, "f16i").unwrap(), Some(lo));
        set_loadout(&c, 14, "f16i", Some(&json!({"4": "tank-370"}))).unwrap();
        assert_eq!(loadout(&c, 14, "f16i").unwrap(), Some(json!({"4": "tank-370"})));
        set_loadout(&c, 14, "f16i", None).unwrap();
        assert_eq!(loadout(&c, 14, "f16i").unwrap(), None);
        assert_eq!(loadout(&c, 14, "f35i").unwrap(), Some(json!({"4": "gbu-31"})));
    }

    #[test]
    fn saved_loadouts_named_per_pilot_per_jet() {
        let d = temp("saved");
        let c = open(&d.join("modern-iaf.sqlite")).unwrap();
        assert_eq!(saved_loadouts(&c, 14, "f16i").unwrap(), json!([]));
        let a = save_loadout(&c, 14, "f16i", " Strike ", &json!({"3": "mk-84"})).unwrap();
        let b = save_loadout(&c, 14, "f16i", "Air", &json!({"1": "aim-120"})).unwrap();
        save_loadout(&c, 15, "f16i", "Strike", &json!({})).unwrap();
        save_loadout(&c, 14, "f35i", "Strike", &json!({})).unwrap();
        assert!(save_loadout(&c, 14, "f16i", "  ", &json!({})).is_err());
        // The same name again replaces it, in its place.
        assert_eq!(save_loadout(&c, 14, "f16i", "Strike", &json!({"3": "mk-82"})).unwrap(), a);
        assert_eq!(
            saved_loadouts(&c, 14, "f16i").unwrap(),
            json!([{"id": a, "name": "Strike", "stations": {"3": "mk-82"}}, {"id": b, "name": "Air", "stations": {"1": "aim-120"}}])
        );
        assert!(!delete_saved_loadout(&c, 15, a).unwrap(), "another pilot's");
        assert!(delete_saved_loadout(&c, 14, a).unwrap());
        assert_eq!(saved_loadouts(&c, 14, "f16i").unwrap().as_array().unwrap().len(), 1);
        delete_pilot(&c, &d.join("modern-iaf.sqlite"), 14).unwrap();
        assert_eq!(saved_loadouts(&c, 14, "f16i").unwrap(), json!([]));
        assert_eq!(saved_loadouts(&c, 15, "f16i").unwrap().as_array().unwrap().len(), 1);
    }

    #[test]
    fn json_records_import_once() {
        let d = temp("import");
        fs::create_dir_all(d.join("debriefs")).unwrap();
        fs::create_dir_all(d.join("pilots")).unwrap();
        let take = rec("ramon_takeoff", true, "2026-11-02T08:11:00", 660.0);
        let file = d.join("debriefs/debrief-20261102-080000-ramon_takeoff.json");
        fs::write(&file, take.to_string()).unwrap();
        let log = json!({"missions": [
            {"id": 2012, "attempts": [{"result": 1, "debrief": "user://debriefs/debrief-20261102-080000-ramon_takeoff.json",
                                       "date": "2026-11-02T08:11:00"}]},
            {"id": 2011, "attempts": [{"result": 0, "debrief": "user://debriefs/gone.json", "date": "2026-11-02T07:52:00"}]},
        ]});
        fs::write(d.join("pilots/14.json"), log.to_string()).unwrap();
        fs::write(d.join("pilots/broken.json"), "{").unwrap();
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        let s = sorties(&c, DEFAULT_PILOT).unwrap();
        assert_eq!(s.iter().map(|s| (s.id, s.mission_id, s.result)).collect::<Vec<_>>(), [(1, 2011, 0), (2, 2012, 1)]);
        assert!(!s[0].has_debrief && s[1].has_debrief);
        assert_eq!(debrief(&c, 2).unwrap(), Some(take));
        drop(c);
        // Opened again: nothing is imported twice; the JSON files stay.
        let c = open(&db).unwrap();
        assert_eq!(sorties(&c, DEFAULT_PILOT).unwrap().len(), 2);
        assert!(file.exists() && d.join("pilots/14.json").exists());
    }

    /// The 1998 game's attempt: its kill / loss counts, multiplier and bonus as the sortie's record.
    fn attempt(result: i64, bonus: i64, date: &str) -> Value {
        let mut kills = vec![0; 37];
        kills[5] = 1;
        json!({"result": result, "mult": 1.0, "bonus": bonus, "kills": kills, "losses": vec![0; 37], "date": date})
    }

    /// iaf-reborn's JSON records (a sample of its pilots.json, a history file and a pilot's own picture) come in once,
    /// nothing lost: the list's order, names, callsigns, photo indexes and selection, every attempt with its counts,
    /// the history in the file's order; the files stay.
    #[test]
    fn reborn_json_records_import_once() {
        let d = temp("reborn");
        fs::create_dir_all(d.join("pilots")).unwrap();
        // Not in id order: the original gives a new pilot the lowest unused id.
        // Whole numbers as Godot's JSON writes them again after a read.
        let list = json!({"selected": 2.0, "pilots": [
            {"name": "Gal", "callsign": "default", "id": 14.0, "photo": 3.0},
            {"name": "", "callsign": "ghost", "id": 16, "photo": 0},
            {"name": " Dana", "callsign": "viper", "id": 15.0, "photo": 15.0},
        ]});
        fs::write(d.join("pilots/pilots.json"), list.to_string()).unwrap();
        let mut old = attempt(1, 500, "");
        old.as_object_mut().unwrap().remove("date");
        // Newest mission first, as the 1998 game writes it; 212 was flown before its war's 211 was passed.
        let log = json!({"missions": [
            {"id": 212, "attempts": [attempt(-1, 1000, "")]},
            {"id": 311, "attempts": [old.clone(), attempt(0, -250, "")]},
        ]});
        fs::write(d.join("pilots/15.json"), log.to_string()).unwrap();
        fs::write(d.join("pilots/15.png"), b"png").unwrap();
        let db = d.join("iaf-reborn.sqlite");
        let c = open(&db).unwrap();
        let ps = pilots(&c, &db).unwrap();
        let rows: Vec<_> = ps
            .as_array()
            .unwrap()
            .iter()
            .map(|p| {
                (
                    p["id"].as_i64().unwrap(),
                    p["name"].clone(),
                    p["nickname"].clone(),
                    p["photo"].clone(),
                    p["selected"].clone(),
                )
            })
            .collect();
        assert_eq!(
            rows,
            [
                (14, json!("Gal"), json!("default"), json!(3), json!(false)),
                (16, json!(""), json!("ghost"), json!(0), json!(false)),
                (15, json!(" Dana"), json!("viper"), json!(15), json!(true)),
            ]
        );
        let pic = ps[2]["picture"].as_str().unwrap();
        assert!(pic.ends_with("pilot-15.png") && fs::read(pic).unwrap() == b"png");
        assert_eq!(history(&c, 15).unwrap(), log["missions"]);
        // A new attempt goes after them; a new mission comes first.
        log_sortie(&c, 15, 111, &attempt(1, 0, "2026-11-14T10:00:00")).unwrap();
        log_sortie(&c, 15, 311, &attempt(1, 0, "2026-11-14T10:05:00")).unwrap();
        let h = history(&c, 15).unwrap();
        let ids: Vec<i64> = h.as_array().unwrap().iter().map(|m| m["id"].as_i64().unwrap()).collect();
        assert_eq!(ids, [111, 212, 311]);
        assert_eq!(h[2]["attempts"].as_array().unwrap().len(), 3);
        assert_eq!(h[1]["attempts"][0]["result"], -1);
        drop(c);
        // Opened again: nothing imported twice; the JSON files stay.
        let c = open(&db).unwrap();
        assert_eq!(sorties(&c, 15).unwrap().len(), 5);
        assert!(d.join("pilots/pilots.json").exists() && d.join("pilots/15.json").exists());
        assert!(d.join("pilots/15.png").exists());
    }

    /// The 1998 game's list order, photo index and selection round trip; one pilot is selected at a time.
    #[test]
    fn photo_and_selection() {
        let d = temp("select");
        let db = d.join("iaf-reborn.sqlite");
        let c = open(&db).unwrap();
        set_pilot(&c, 14, "Gal", "default").unwrap();
        set_pilot(&c, 15, "Dana", "viper").unwrap();
        set_place(&c, 15, 0, 7).unwrap();
        set_place(&c, 14, 1, 0).unwrap();
        select_pilot(&c, 15).unwrap();
        select_pilot(&c, 14).unwrap();
        let ps = pilots(&c, &db).unwrap();
        assert_eq!(
            (ps[0]["id"].clone(), ps[0]["photo"].clone(), ps[0]["selected"].clone(), ps[1]["selected"].clone()),
            (json!(15), json!(7), json!(false), json!(true))
        );
        assert_eq!(history(&c, 14).unwrap(), json!([]));
    }

    #[test]
    fn delete_pilot_removes_its_sorties_loadouts_and_picture() {
        let d = temp("delete");
        let db = d.join("modern-iaf.sqlite");
        let c = open(&db).unwrap();
        let a = add_pilot(&c, "Dana Levi", "Viper").unwrap();
        let b = add_pilot(&c, "Noa Cohen", "").unwrap();
        log_sortie(&c, a, 2011, &rec("ramon_startup", true, "2026-11-02T07:52:00", 112.0)).unwrap();
        log_sortie(&c, b, 2011, &rec("ramon_startup", false, "2026-11-02T08:00:00", 90.0)).unwrap();
        let src = d.join("me.png");
        fs::write(&src, b"png").unwrap();
        let pic = set_picture(&c, &db, a, &src).unwrap();
        set_loadout(&c, a, "f16i", Some(&json!({"3": "mk-84"}))).unwrap();
        set_loadout(&c, b, "f16i", Some(&json!({"3": "mk-84"}))).unwrap();
        delete_pilot(&c, &db, a).unwrap();
        assert!(!Path::new(&pic).exists());
        assert!(sorties(&c, a).unwrap().is_empty());
        assert_eq!(sorties(&c, b).unwrap().len(), 1);
        let left: i64 = c.query_row("SELECT COUNT(*) FROM loadouts", [], |r| r.get(0)).unwrap();
        assert_eq!(left, 1);
        let ids: Vec<i64> =
            pilots(&c, &db).unwrap().as_array().unwrap().iter().map(|p| p["id"].as_i64().unwrap()).collect();
        assert_eq!(ids, vec![b]);
    }
    #[test]
    fn campaigns_per_pilot_and_version_9_migrates() {
        let d = temp("campaigns");
        let db = d.join("modern-iaf.sqlite");
        let c = Connection::open(&db).unwrap();
        for m in &MIGRATIONS[..9] {
            c.execute_batch(m).unwrap();
        }
        c.pragma_update(None, "user_version", 9).unwrap();
        drop(c);
        let c = open(&db).unwrap();
        assert_eq!(c.pragma_query_value(None, "user_version", |r| r.get::<_, i64>(0)).unwrap(), SCHEMA_VERSION);
        let p = add_pilot(&c, "Noa", "").unwrap();
        assert_eq!(campaign(&c, p, "epic_fury").unwrap(), None);
        set_campaign(&c, p, "epic_fury", "in_progress", 1, Some("{\"day\":1}")).unwrap();
        set_campaign(&c, p, "epic_fury", "in_progress", 2, Some("{\"day\":2}")).unwrap();
        assert_eq!(campaign(&c, p, "epic_fury").unwrap().as_deref(), Some("{\"day\":2}"));
        assert_eq!(campaign(&c, p + 1, "epic_fury").unwrap(), None, "one row per pilot");
        set_campaign(&c, p, "epic_fury", "", 0, None).unwrap();
        assert_eq!(campaign(&c, p, "epic_fury").unwrap(), None, "Start over deletes it");
        set_campaign(&c, p, "epic_fury", "in_progress", 1, Some("{}")).unwrap();
        delete_pilot(&c, &db, p).unwrap();
        assert_eq!(campaign(&c, p, "epic_fury").unwrap(), None, "the pilot's delete takes its campaigns");
    }

    #[test]
    fn combat_per_sortie_summed_and_version_7_migrates() {
        let d = temp("combat");
        let db = d.join("modern-iaf.sqlite");
        let c = Connection::open(&db).unwrap();
        for m in &MIGRATIONS[..7] {
            c.execute_batch(m).unwrap();
        }
        c.pragma_update(None, "user_version", 7).unwrap();
        c.execute("INSERT INTO pilots (id) VALUES (14)", []).unwrap();
        // Before version 8: a debrief with a combat record (a build that wrote it) and one without.
        let old = json!({"mission": "ramon_range", "combat": {"ground": {"target_t72": 2},
                         "weapons": {"MK-82": {"fired": 4, "hits": 2}}}});
        for (date, d) in [("2026-11-01T10:00:00", old), ("2026-11-02T10:00:00", json!({"mission": "ramon_takeoff"}))] {
            c.execute(
                "INSERT INTO sorties (pilot, mission_id, mission, date, result, elapsed_s, debrief)
                 VALUES (14, 2013, '', ?1, 1, 1.0, ?2)",
                params![date, d.to_string()],
            )
            .unwrap();
        }
        drop(c);
        let c = open(&db).unwrap();
        let mut f = flown("ramon_four_ship", true, "2026-11-03T10:00:00", 900.0, "f16i");
        f["combat"] = json!({"kills": {"mig29a": 2}, "shared": {"mig29a": 1},
                             "weapons": {"AIM-120": {"fired": 2, "hits": 1}, "20 MM": {"fired": 200, "hits": 4, "gun": true}},
                             "lost": {"sam": 1}, "ejected": 1, "wingmen_lost": 1});
        let id = log_sortie(&c, DEFAULT_PILOT, 2014, &f).unwrap();
        log_sortie(&c, DEFAULT_PILOT, 2011, &flown("ramon_startup", true, "2026-11-04T10:00:00", 60.0, "f16i"))
            .unwrap();
        log_sortie(&c, 15, 2014, &f).unwrap();
        let all = combat(&c, DEFAULT_PILOT, None).unwrap();
        assert_eq!(
            all["totals"],
            json!({"air_kills": 2, "shared": 1, "ground": 2, "fired": 6, "hits": 3, "lost": 1,
                                         "shot_down": 1, "crashed": 0})
        );
        let flights: Vec<i64> =
            all["flights"].as_array().unwrap().iter().map(|f| f["air_kills"].as_i64().unwrap()).collect();
        assert_eq!(flights, [2, 0], "the combat flights newest first, the start-up and the take-off left out");
        assert_eq!(all["weapons"][2], json!(["20 MM", 200, 4, true]));
        assert_eq!((all["ejected"].as_i64(), all["wingmen_lost"].as_i64()), (Some(1), Some(1)));
        let one = combat(&c, DEFAULT_PILOT, Some(id)).unwrap();
        assert_eq!(one["totals"]["ground"], json!(0));
        assert_eq!(one["kills"], json!([["mig29a", 2, 1]]));
        assert!(one.get("flights").is_none());
        reset(&c, DEFAULT_PILOT).unwrap();
        assert_eq!(combat(&c, DEFAULT_PILOT, None).unwrap()["totals"]["air_kills"], json!(0));
    }
}
