# Modern IAF training: pass / fail rules and the debrief

**Terms:** blackbox = the flight recorder's JSON Lines file ([../../docs/blackbox.schema.json](../../docs/blackbox.schema.json));
engine frame = the sim's world metres, UTM zone 36N (X east, Y north); runway start = where the
declared runway begins ([airbases.md](airbases.md) §4); "inferred" = our own reasoning; "open" = no source found.

The scorer reads a recorded flight and a training mission and says pass or fail, with the debrief's numbers. It is
pure Rust. The game runs the training missions (start-up, take-off, range, four-ship) without the front end: the jet
parked cold, the start-up by the checklist (§7.1), the radio menu and the tower (§8), scoring at the mission's end with
the debrief record and the pilot log (§9), and a probe that flies both missions for each jet (§10). The front end
(item E2, [front-end.md](front-end.md)) shows the record as its debrief sheet. The front end lists none of these
missions: its Training is the course (§13); the missions are flown by the automated tests and `--mission <id>`.

```sh
cargo run -p iaf-tools --bin iaf-training -- score <flight.jsonl> modern-iaf/data/missions/ramon_takeoff.json [airbases-dir] [--json debrief.json]
```

The airbases folder defaults to `airbases` beside the mission file's folder (`modern-iaf/data/airbases`), from any
working folder; a missing folder stops the run with its name.

## 1. Where the code is, and why
`crates/iaf-tools/src/training.rs` (module `training`) and the bin `iaf-training`. The module sits in iaf-tools beside
the mission compiler (`sim.rs`), whose data readers, source checks and `place()` it uses: the compiler checks the rules with the same parser the scorer uses. The module is plain Rust over JSON in
and JSON out; the game calls it through `iaf-godot`'s `IafTraining` (§9).

## 2. Positions: the engine frame
The recorder logs scene metres (x east, z south) from the terrain's origin. The scorer turns each sample into the
engine frame, `(origin.x + x, origin.y − z)`, and turns the two ends of the mission's runway (lat / lon in the airbase
file) into the same frame, UTM 36N, with `sim::place`, the call the mission compiler uses to place the jet. Two
reasons to work in the engine frame:
- the recorded heading is the frame's grid heading, so it compares with the runway's grid heading directly;
- only two points per runway are converted, not every sample.

## 3. The rules (mission JSON, `"training"`)
Each figure has a source in the mission's `sources` (`"training.time_budget_s"` …), checked by the compiler
([data-formats.md](data-formats.md) §5).

| field | start-up | take-off | default | source |
|---|---|---|---|---|
| `kind` | `"startup"` | `"takeoff"` | — | — |
| `air_kills`, `ground_kills` | — | — (a range's, §3.4) | 2 and 2 in the range missions | inferred |
| `time_budget_s` | idle with avionics up by then | airborne, gear up, on heading by then | 600 s / 900 s | inferred |
| `end_hold_s` | a fail shows its reason this long before the debrief (a pass: the flight pauses for Continue or Debrief, §9) | the same | 5 s | inferred: time to see the result before the debrief |
| `goals` | the debrief items the sheet shows, in order (§4) | the same | `[]` / `["runway", "liftoff_speed", "reference_speed", "max_centreline_offset", "tower_calls"]` | — (not a figure) |
| `heading_tolerance_deg` | — | ± from the runway heading | 10° | inferred |

A take-off mission's reference take-off speed and empty mass are its jet's (`start.unit`) course figures, the ones
the course grades against (below); the mission file holds none. The debrief's lift-off speed is calibrated, as the
reference, and lies within 10 kt of it or shows a Warn. The reference speed is a debrief number only; no rule fails
on it.

The two published take-off speed sources are weak (a forum post quoting a pilot's rule, a news photo page); no public
flight manual gives the F-16's or the F-35's take-off speeds by weight (open). At 30,000 lb the rule gives 160 kt,
and the forum's figures (rotate at 170 kt with an air-to-air load, 180 kt heavy[^bms]) lie 10–20 kt above it, as the
rotation 10–15 kt before the take-off speed implies (inferred).

The course grades the lift-off against the same reference (`liftoff_speed_error`, §16.6): each jet's
`course.takeoff_kt` in its aircraft definition is the 6-DoF model's lift-off at military power with the pull from
110 kt to 12° of pitch, the earliest it lifts (inferred; `crates/iaf-flight/tests/sixdof.rs`
`takeoff_reference_is_the_model_s_lift_off` keeps them within 5 kt). The Barak: 147 kt at 9,072 kg, 197 kt at
21,772 kg; the Sufa: 147 kt and 199 kt; the Adir: 153 kt at 13,290 kg, 181 kt at 21,568 kg, 202 kt at 29,000 kg; the Ra'am: 143 kt at 16,783 kg, 158 kt at
22,680 kg, 167 kt at 27,063 kg.
The forum's rule lies 16 kt under the model light, and below the model's earliest lift-off no pilot can fly it.

### 3.0 Every mission: fail at once
Any of these ends a training mission at once as a Fail, with its reason first in the debrief (the user's Mac play
test, 2026-11-08):

| reason | the recording's event | the game's live check (`Watch::check`, `IafTraining.check`) |
|---|---|---|
| `ejected` | `eject` | the pilot ejected |
| `crash` | `crash` | the jet crashed |
| `damage` | `hit` (any damage to the jet) | the player's unit's damage above 0 |
| `off_pavement` | `surface` with `paved` false | on the ground with the jet's centre off the base's pavement |
| a phase without clearance, `wrong_runway` (§3.3) | `clearance` with its `reason` | `Watch::check`'s clearance and runway rules |

The pavement is the mission's base from its airbase file (`sim_bases::Base::paved`), the same shapes the paved
mask is drawn from ([data-formats.md](data-formats.md) §12): within half the width of a runway's, stopway's or
taxiway's centreline (a taxiway without an OSM width: 23 m), or inside an apron or a shelter's pad, with a 5 m
margin past every edge (`PAVEMENT_MARGIN_M`, inferred: OSM draws centrelines and outlines, not the paved fillets
where a taxiway meets a runway or turns; the probe's Sufa, cutting a corner onto runway 07R at Ramon, passed its edge
by 0.05 m). The jet's centre is checked, not each wheel (inferred: a centre off the edge puts a main wheel off it; a wheel-by-wheel check would
fail a jet on the OSM shapes' rough edges). The live check writes the `surface` event, so the recording carries the
reason.

### 3.1 Start-up: pass
- The engine started (the recorder's `engine` column turns true),
- the engine at idle and the avionics up within `time_budget_s` of the flight's start, and
- nothing failed (§3.0) up to the goal; the pass is kept, whatever follows.

Modern IAF's recorder (version 2, §9) has an `rpm` and an `avionics` column, and the scorer reads them:
- **idle** = the first sample with the engine running at 60 % RPM or more (the 6-DoF's idle, §7);
- **avionics up** = the first sample whose `avionics` is true.

A recording without those columns (version 1, the original game's recorder) is scored from the model instead: idle
= the engine start + 4 s (the original model's ground start winds the RPM up from 0 at 15 %/s to the 60 % idle,
[../../docs/flight-model.md](../../docs/flight-model.md) §10.2), avionics up = idle (inferred: once the F-16's engine
is self-sustaining, at about 52 % RPM, it drives the main and standby generators[^f16net]); the debrief notes both.

### 3.2 Take-off: pass
All of:
- nothing failed (§3.0) to the mission's end;
- a lift-off (the first sample off the ground after one on it that stays off it for 1 s, or to the recording's end; inferred);
- the roll started on the mission's runway (inside its length and width) and ran toward the far end;
- every sample of the roll stayed on the runway (else: excursion);
- some sample after the lift-off is airborne, gear up, heading within `heading_tolerance_deg` of the runway's, and
  within `time_budget_s`.

The roll starts at the slowest sample on the runway between the jet's entry onto it and its last sample below
30 kt before the lift-off: the stop on the lineup point, or the entry of a rolling take-off (inferred). The lineup
heading is the heading at that stop, or, in a rolling take-off, where the roll passes 30 kt. The rotation is the first sample of the roll
with the pitch 2° above the roll's first sample (inferred). "On the runway" is the jet's centre within half the
runway's width of the centreline (inferred).

Fail reasons, in the order checked: the §3.0 reason first (the earliest event); then `no_start`, `not_done` (the
engine never at idle with the avionics up), `over_time` (start-up); `no_liftoff`, `wrong_runway`, `excursion`,
`gear_down`, `over_time`, `off_heading` (take-off; after a §3.0 fail the climb-out is not judged).

**The four-ship (2026-11-19).** `ramon_four_ship` (Sufa, menu 2014; the Ra'am's `hatzerim_four_ship`, 2044, the same from 69 Squadron's row with a box south, east and north of Hatzerim) is a take-off lesson with three AI wingmen, Kidon
1-2 to 1-4, in the next shelters ([ai-plan.md](ai-plan.md) F1). The tower's start-up clearance clears the whole flight: the
wingmen start their engines 3 s apart, taxi behind the player in order and take off in a stream, then join the
player in fingertip. The pass is the player's take-off above; the wingmen do not change it. A Take-off kneeboard page
that looks a lesson up by base takes Ramon's Take-off lesson (2012), the first by menu id.

### 3.3 The tower's clearances and the runway
A mission's `training.clearances` (mission data: the take-off and range missions `["startup", "taxi", "takeoff"]`,
the start-up missions `["startup", "taxi"]` with the tower's start-up call as the briefing's first step; the user,
2026-11-13: "missions should fail if I start without tower permissions"; "I need to be able to call tower to align and
for take off") makes each phase wait for its clearance. Doing it first fails the mission at once (§3.0's pattern: the debrief 5 s later, the reason
first), the tower says so once (sound.md §3) and the recording gets `{"event": "clearance",
"reason": …}`. `Watch::check` in `crates/iaf-tools/src/training.rs` decides; the clearances come from the tower's
answers so far (`Cleared::of`, the same state the radio menu lists its calls from):

| phase | detected when | cleared by | reason | the tower |
|---|---|---|---|---|
| `startup` | the engine turning: RPM 5 % or more (`ENGINE_TURNING_RPM`; a cold engine reads 0, the starter cranks it to 20 %) | "cleared to start" | `no_start_clearance` | "Kidon 1, engine start without clearance" / "כידון 1, התנעה ללא אישור" |
| `taxi` | on the ground, the jet's centre more than 10 m from where it first stood (`TAXI_MOVED_M`, inferred: more than brake creep or the start's jolt); in lessons 1.2 to 1.4, 60 m (`LESSON_MOVED_M`): a jet with its brake off rolls at idle, 30 m in about 8 s, and the instructor's call to brake needs its time (rolled off the pavement before that, it fails with this reason too) | "taxi to runway …" | `no_taxi_clearance` | "Kidon 1, taxi without clearance" / "כידון 1, הסעה ללא אישור" |
| `takeoff`: entering the runway | on the ground, the centre within half the width of the mission's runway's centreline (the airbase file) | "line up …" or "cleared for take-off" | `no_runway_clearance` | "Kidon 1, runway entry without clearance" / "כידון 1, כניסה למסלול ללא אישור" |
| `takeoff`: the roll | on that runway faster than 30 kt (`ROLL_START_KT`, the roll's start in §3.2) | "cleared for take-off" | `no_takeoff_clearance` | "Kidon 1, take-off without clearance" / "כידון 1, המראה ללא אישור" |

Each reason has its own "Next time" in the debrief (`Debrief::next`): the start-up and the taxi say which call to make
and that the parking brake stays on until the answer.

Lessons 1.2 to 1.4 carry `"forgives": true` in `course.json`: they alone have the 60 m, go on after a switch that did
nothing (§7.1), and wait with `no_start_clearance` and `no_taxi_clearance` until 5 s (`WARNED_S`) after the instructor's
warning (`WARNINGS`, §16.4) has been heard out. Cleared by then, nothing fails. Every other lesson fails at once.

A call asked and answered "hold position" clears nothing; the answer is decided at the pick, so no call is pending.
A clearance stays valid afterwards (a restart needs no new start-up call). The player reads each clearance back in the
player's voice ("Taxi to runway 25 right, Kidon 1": [sound.md](sound.md) §3); the readback is spoken only. A
flight that starts with the engine running holds the start, taxi and line-up clearances.

**The runway in use** is the mission's `runway`, or that runway's other end when the mission's wind blows from more
than 90° off it at 5 kt or more (the tower's rule, [../../docs/autopilot.md](../../docs/autopilot.md) §2.4;
`sim_bases::Base::mission_runway`). The tower, the scoring (`Watch`, the debrief's track), the briefing's map and
facts, the Missions screen and the notebook all name that end. On a base turned into the wind the jet taxis to the
main end's holding point, asks for line-up there and backtracks down the runway to the other end; the line-up call is
marked and cleared at that holding point (`radio.gd` `entry_of`).

**The wrong runway.** In a take-off mission the jet on the ground, on a runway of the base and lined up within 30°
(`LINED_UP_DEG`, inferred: a jet crossing at 90° is not lined up) of an end other than the mission's
(`Watch::wrong_runway`; the designators are the airbase file's, the ones the tower names) gets a warning: the tower
says once per end "Kidon 1, you are on runway 7 left, the assigned runway is 25 right" ("כידון 1, על מסלול 7 שמאל,
המסלול שהוקצה 25 ימין") and the panel shows "Wrong runway: this is 07L, the assigned one is 25R." while it lasts. Lining
up there only warns; the roll there (faster than 30 kt) fails at once with `wrong_runway`.

### 3.4 Weapons range: pass
Each flyable jet has a range mission (the user, 2026-11-17: "avionics and playability is the next big thing";
avionics-plan.md §6 slice 1): `ramon_range` (Sufa, menu 2013), `ramat_david_range` (Barak, 2023) and
`nevatim_range` (Adir, 2033) and `hatzerim_range` (Ra'am, 2043: two GBU-31, two AIM-120, four Python 5), `kind` `"range"`. Like every lesson it starts cold at the parking spot with the tower's
clearances (§3.3; the user's rule of 12 Nov: every lesson starts cold). The route's first steerpoint is the air range,
the second the ground targets ([data-formats.md](data-formats.md) §5.1):

| range | air | ground |
|---|---|---|
| Ramon, Nevatim | over the open Negev between Ramon and Revivim (centre 31.05° N 34.72° E) | four retired airframes in the Halutza sands, 31.02° N 34.57° E |
| Ramat David | over the sea west of Haifa (32.85° N 34.72° E) | four on the Golan plateau, 33.02° N 35.74° E |

The places are inferred: open ground the theatre's scenery shows no building on within 1 km; a real range's place is
not published. The five drones: Drone 1 on a 30 km racetrack at 15,000 ft (co-altitude with the route), Drone 2 low
(about 500 m above the ground or the sea), Drone 3 weaving at 20,000 ft and breaking away from a jet inside 9 km
(brain `drone_evade`), and Drones 4, a pair of F-35s on a 50 km box at 25,000 ft with their radars on (brain
`drone_radar`: the player's RWR hears their lock). They are red for the exercise and never shoot. Their decisions run
on Modern IAF's AI (`iaf_ai::target`, [../../docs/ai.md](../../docs/ai.md) §21).

The ground targets are six: the four parked airframes, Target 5 (a target on a sled, towed on a loop beside them, the radar's GMT
target) and Target 6 (a target barge at sea, the radar's SEA target); any two pass.

**The range's load (2026-11-18; the user: the lesson could not be passed as briefed, its load had no bombs).** A
range mission carries its own `loadout` ([data-formats.md](data-formats.md) §5): the Sufa and the Barak four AIM-9M,
two 370 gal tanks and six Mk 82 on two triple racks (stations 3 and 7); the Adir four AIM-120 and two GBU-31 in the
bays (stations 4 and 8), which fall on the CCIP mark without a planned target ([docs/weapons.md](../../docs/weapons.md)
§13.2). The loads are inferred. A pilot's own loadout for the jet still takes the mission's place; the Loadout
screen's Mission row brings it back. `iaf-tools`' test `every_lesson_load_can_pass_its_lesson` holds every range
mission's load to its pass rule: no unmet need, a gun or a missile for each air kill it asks for, a bomb for each
ground kill.

Pass, all of:
- nothing failed (§3.0) to the mission's end;
- the recorder's `kill` events (a unit the player destroyed; `"air": true` for an aircraft) count at least `air_kills`
  aircraft and `ground_kills` ground units;
- the last kill it needs within `time_budget_s` (45 min) of the start.

Fail reasons: the §3.0 reason first; then `no_liftoff`, `short_air_kills`, `short_ground_kills`, `over_time`. The
game scores the recording every 3 s once airborne (`sim_flight.gd`); a pass pauses the flight under the
"accomplished" panel (§9). The debrief's goal rows: drones shot down, ground targets destroyed, the time; its items
the two counts and the tower calls. The "Next time" tip names the radar lock and the gun or a missile for the
drones, the bombs' release for the ground targets.

## 4. The debrief record
`Debrief::to_json` (`iaf-training score … --json`): `mission`, `kind`, `pass`, `reasons` (ids), `items` (each `id`,
`value` rounded to 0.1 or null, `unit`, optional `text` (a name in place of the value) and `note` id), `goals` (the
rules' `goals`), `checks` (the sheet's goals, below), `next` (the "Next time" line, `{"en", "he"}`, or null) and
`strings` `{"en": {id: text}, "he": {id: text}}` with every id the record names. The CLI prints the English summary.

The record keeps every item; the debrief sheet ([front-end.md](front-end.md) §13) shows the `checks` (the user,
2026-11-08: "no one cares how long it took to start or how many times I moved the throttle unless it is a goal").
Each check has `id`, `label` (`{"en", "he"}`), `target` (`value` or `text`, `unit`; `max: true` an upper limit,
`tol` a tolerance), `flown` (the same, `value` null when not reached) and `mark` (`ok`; `warn`: off the mark, the
mission still passes; `fail`). A record from before `checks` shows its `goals` items.

| mission | the checks |
|---|---|
| start-up | idle with the avionics up within the time budget; the card items the lesson names ticked (§12) |
| take-off | the runway (the mission's against the one rolled on), within the time budget (the first airborne sample with the gear up on the heading), the gear up on the runway heading (± `heading_tolerance_deg`), the centreline offset over the roll (at most half the runway's width; `fail` on an excursion), the lift-off speed against the reference (`warn` beyond 10 kt, inferred: the reference table's own step), the tower calls (one each for the start-up and the taxi, two for the take-off; `warn` when fewer) |

Each check also has `gap` (the flown value less what should have been flown, in the target's unit; null for a name
or nothing flown) and `grade` (§13.2). The record's `grade` is the lesson's grade (`pass`, `marginal`, `unsat`),
`lesson` the course lesson the mission flies (§13.1; null outside the course) and `faults` the faults with their place
on the track: each `id` (a fail reason), `t` (s from the start) and `at` (the engine frame, [x, y], the track's frame
§4.1), in time order, each fault once, at its first time. The faults are the §3.0 events (the ejection, the crash,
damage, off the pavement, a phase without clearance, a checklist fault), the runway excursion (the roll's first sample
off the runway) and the wrong runway (the roll's start). The grades' names are in `strings` (`grade_<id>`,
`lesson_<id>`).

`next` is the tip for the reason that failed the flight first (off the pavement, an excursion, the wrong runway, no
lift-off, no engine start, a phase without clearance), else for the first check not `ok` (the lift-off: "Start the
rotation at" the reference less 10 kt, inferred), none when all are met.

### 4.1 The flight's track
`training::track` (`IafTraining.track(flight, mission, airbases)`, `Track::to_json`) is the debrief's view of a
recording: its samples thinned to at most 1,200, each with `t` (s from the start), `at` (the sim's frame, UTM 36N, a
flat [x, y, …]), `speed_kt`, `agl_ft`, `g` (empty without the column) and `phase`; `runs` (each phase's span,
`{phase, from, to}`); `marks` (`{id, t, graph, value}`: the rotation and its load, the lift-off and its speed, the
gear up and its height, the highest load in the air from 1.3 g; touchdowns, crashes, hits and ejections with no graph);
`pins` (start, lift-off, end: a sample index) and the names in English and Hebrew. The phases (`PHASES`): start-up
until the jet first moves faster than 1 kt; on the ground the taxi, a hold where it stands 5 s or longer (inferred:
a shorter stop is part of the taxi); the roll from its start (§3.2 on the mission's runway, else the last moment below
30 kt) to the lift-off; airborne after it.

| id | unit | meaning |
|---|---|---|
| `time_to_idle` | s | from the flight's start; note `from_spool` while the recorder has no RPM column |
| `time_to_avionics` | s | note `with_idle` while it has no avionics column |
| `throttle_moves` | — | runs of samples in which the lever moves more than 0.005 |
| `faults` | — | every fault the start-up switches and the cut-off recorded (`checklist` events with a `fault`, §7.1, §7.2) |
| `taxi_time` | s | from the first sample above 1 kt to the roll's start |
| `runway` | — | `text`: the runway end the roll ran on ("25R"), from the base's runways; note `not_reached` off every runway |
| `lineup_heading_error` | deg | the lineup heading (§3.2) − the runway's |
| `roll_start_from_runway_start` | m | along the centreline from the runway start (100 m from the lineup point) |
| `roll_length` | m | the roll's start to the lift-off, along the centreline |
| `runway_left` | m | from the lift-off to the far end's runway start |
| `rotation_speed`, `liftoff_speed` | kt | calibrated airspeed (the recorder's true airspeed at its altitude) |
| `gross_weight`, `reference_speed` | kg, kt | the jet's mass at the lift-off (the lift-off event's `mass_kg`; an older recording: the course's `empty_kg` + fuel); its course `takeoff_kt` at that weight |
| `gear_up_height`, `gear_up_time` | m, s | the first airborne sample with the gear up: height above the terrain, time after the lift-off |
| `roll_heading_deviation`, `max_centreline_offset` | deg, m | the largest over the roll |
| `tower_calls` | — | the `radio` events |
| `cut_lines` | — | only when the recording's last line was cut off mid-write (the game stopped while writing) and skipped; a bad line elsewhere refuses the recording |

## 5. Checks
`cargo test -p iaf-tools --lib training`: three synthetic take-offs from Ramon 25R built in the test (a clean one, a
gear-down climb-out, a runway excursion, a crash on the roll (fails at once, the crash first), damage, the wheels
off the pavement (the live check: the parking spot and the lineup paved, 200 m beside the runway not); also a rolling take-off, a one-sample glitch off the ground while
taxiing, a rotation on the lift-off sample, a recording cut mid-line at its end), a synthetic start-up (a pass at its end with no goals, a crash with the crash first, over the budget, never started), the sample take-off `modern-iaf/tests/data/ramon_takeoff_flight.jsonl` (written by `sample_flight.py` beside it: its checks, marks and Next time; its track's phases, marks and pins; a long flight thinned keeping the lift-off), and the
newest real recording in either game's flights folder (`user://flights`: `~/.local/share/godot/app_userdata/Modern IAF/flights`
or `…/iaf-reborn/flights` on Linux, the same under `~/Library/Application Support/Godot/app_userdata/` on macOS and
`%APPDATA%\Godot\app_userdata\` on Windows, or `IAF_FLIGHTS`) scored
against Ramon's take-off, skipped with a message when there is none. `IAF_TRAINING_WRITE=<dir>` keeps the synthetic
flights as JSONL. `cargo test -p iaf-tools --test training_cli`: the CLI from another working folder, a missing
airbases folder and a `--json` without a file. `sim::tests::training_rules_are_checked`: a training figure without a source and an unknown kind
are refused, an unknown goal is refused, and every take-off mission's runway is an end of its base's airbase file.

## 6. Figures without a source
- The F-16I's, F-16D's and F-35I's own empty weights and take-off speeds by weight: no public source gives them
  (open); the course figures use the F-16C Block 50 / 52's and the F-35A's empty weights and the 6-DoF model's
  lift-off speeds (§3, §16.6).
- The card (§12) holds no radio call: the calls and the ground flow around the checklist are in the game manual's
  tower section (`modern-iaf/manuals/text/*/game/flying/tower.typ`).

## 7. The start in the game
A flight starts with a clean view, the flight running (the user, 2026-11-13; [front-end.md](front-end.md) §8). The
objective is in the briefing ([front-end.md](front-end.md) §10). A start-up flight starts with the pilot's notebook raised at its CHECKLIST
page (§11).

The sim's jet starts parked cold: on its spot (airbases.md §9), engine off, no RPM, no electrical power, every screen,
the HUD and the lamps dark (`cockpit.power` 0). The throttle starts nothing (`Settings.throttle_starts_engine`, false
in the sim; in the original game any throttle command starts the engine at once, on either flight model).
The start-up checklist by keys (§7.1) runs the jet's start sequence step by step; one command, **Start engine**
(Ctrl+E, record 117 of the sim's own `keys.json`, command 200, `IafFlight.start_engine`, a hidden developer shortcut,
not in the key list), runs it all at once
(`crates/iaf-flight/src/sixdof/start.rs`), which the flight model steps every frame:

| step | F-16I Sufa, F-16D Barak (JFS) | F-35I Adir (IPP) | source |
|---|---|---|---|
| the command | battery on: the lamps and engine gauges live (`power` 1) | the same | inferred |
| starter | the JFS cranks the engine at once | the IPP runs 10 s, then cranks | F-35: three selections, battery, IPP, engine[^ayton]; the 10 s inferred |
| crank | 0 → 20 % RPM in 15 s | the same | 20 %: the throttle to idle at 20 % RPM minimum[^chk]; the 15 s inferred |
| light-off | 5 s after the fuel on | the same | inferred (open: no light-off time found in a primary source) |
| to idle | 20 → 60 % in 15 s, then the engine runs (thrust, fuel flow) | the same | 60 %: the 6-DoF's idle (flight-model.md §9.7); the 15 s inferred |
| main generator | at 52 % RPM: the engine self-sustaining, the JFS off | — | about 52 %[^f16net], the JFS cut at 50–54 %[^jfs50] |
| displays and HUD up (`power` 2) | 3 s after the generator | 3 s after the IPP runs | the 3 s warm-up inferred |
| avionics up (`avionics`) | with the displays | 90 s after the IPP switch | F-35: "after 90 seconds … ready"[^ayton]; counted from the IPP inferred (the source starts the test with a button in the cockpit, not named) |
| sum | idle and avionics at 35 s | from the IPP switch: displays 13 s, idle 45 s, avionics 90 s | |
| throttle to OFF (§7.2) | the fuel cut: the engine winds down, the generators off at 52 %, stopped after about a minute | the same | §7.2 |
| engine stopped (`set_engine_on(false)`, the ejection) | winds down as after a flame-out (phase "rundown", then "off"): the ENGINE and HYD/OIL cautions light; a new command starts from the beginning | the same | inferred |

The F-15I's is the F-16's with TO 1F-15E-1's own two figures: the throttles to IDLE at 18 % RPM and the generators
on line at 56 to 58 % (57 % here; `start.rs` `RAAM_JFS`); its times are the F-16's (inferred). The F-15s have no
battery: the main power step is their GEN switches at ON, the starter step needs no power, and the jet is dark until the
emergency generator comes on at 18 % RPM ([flight-model.md](flight-model.md) §9.25). The Baz's generators come on line
at 44 %, and its INS aligns in 3 minutes at STOR and 9½ at GC (`BAZ_JFS`). The F-15I's avionics step is
the three displays' power rockers and the HUD's BRT knob (the F-15 has no avionics master switch; TO p. 2-8); the
up-front controls, the armament and the WSO's targeting pod come with the generators (`powered`;
[../../docs/f15i.md](../../docs/f15i.md) §4.1). The F-35I's engine steps are the F-16's: no public
figure (inferred). The sound: the JFS's (the IPP's) whine, the engine clip of E1b (`SFX_START_ENGINE`) with its
pitch and level by the RPM, a light-off thump, and the JFS winding down at the generators ([sound.md](sound.md) §1.4). The probe measures 37 s to idle
for the F-16s and 47 s / 92 s for the F-35I (the recorder samples 10 times a second; the scene takes a few frames).

### 7.1 The start-up checklist by keys
The start-up mission is the real start by keys, step by step (the user, 2026-11-08: "the first mission, which is
just one click, is pointless"). The pilot's notebook (§11) shows the steps among the card's items on its CHECKLIST
page (§12), in English and
Hebrew: each step with its switch's name and place and the state to wait for, the steps taken ticked, the step to take
now marked, and a fault in red under it. It names no key (the user, 2026-11-13: "lets remove the kb hints"): the
briefing's How and the Keys screen list the keys. The F-16s' canopy step is its switch and its lock lever
([cockpit.md](cockpit.md) §5.6). Each step but the idle is a key of the sim's own
`keys.json` (records 119, 120 and 122–124,
commands 210, 211 and 213–215; `iaf-sim own` refuses a key bound twice) and a click on its switch in the 3D cockpit
([cockpit.md](cockpit.md) §5.2). The flight model takes each step
(`Start::press` in `crates/iaf-flight/src/sixdof/start.rs`, `IafFlight.start_step`); a step out of order has its
consequence and returns a fault, which ends the mission at once as a Fail with that fault first (§3.0). Lessons
1.2 to 1.4 go on after a step that did nothing (`training::REFUSED`: no power for the starter, the avionics
or the INS, the F-15s' JFS handle with its switch off or its accumulators empty, the starter above 20 % RPM, the
F-35I's engine before the IPP): the switch goes back, the notebook shows the fault until the next switch that works.
A hot start fails them, and every other lesson fails on every fault.

The idle step has no key (the user, 2026-11-09): moving the throttle up from OFF, by its keys or the axis, is the step,
as the real throttle's idle-cutoff detent, once the starter step (JFS / IPP) is done (before it the throttle moves
alone and starts nothing). OFF is the throttle's bottom (2 % allowed for a lever's noise), and the step is taken past 5 %, so a lever that jitters at the bottom takes none; a lever already up goes to OFF first, also one left up by the flight before: a ground start reads it anew. The briefing's How names the Throttle idle key (record 7, the 1 key) on that line (the user, 2026-11-09: "we have 1 for throttle"); the axis, the 0 key (Throttle up 5 %) and the 1 key all make the step (the 1 key sets the throttle to idle, which is OFF, so the key itself takes the step at OFF);
The step reaches the flight model and the recording as the key did (`sim_flight.gd _throttle_step`), so the scorer
reads the same `checklist` event. The throttle goes back to OFF by its own key, Throttle OFF (§7.2).

| # | F-16I Sufa, F-16D Barak | key | timing | out of order | source |
|---|---|---|---|---|---|
| 1 | Main power: MAIN (the battery on) | Ctrl+B (from OFF or BATT to MAIN PWR, from MAIN PWR to OFF) | at once | — | the checklist's order[^chk] |
| 2 | JFS: START 2 | Ctrl+J | cranks the engine to 20 % RPM in 15 s, then holds there | before main power: nothing runs, `no_power` | [^chk]; the 15 s inferred |
| 3 | Throttle to idle at 20 % RPM | the throttle up from OFF | light-off 5 s later, idle 15 s after it; the main generator at 52 %, the JFS off | below 20 %: a hot start, the engine shut down, `hot_start`; no rotation: no light-off, `no_rotation`; never: the JFS holds at 20 % | 20 % minimum[^chk]; 52 %[^f16net]; the times inferred |
| 4 | Avionics power: the four AVIONIC POWER switches ON, after the generators | Ctrl+A (or a click on each; the key also turns the SNSR PWR panel's FCR and RDR ALT on; it turns the four off only with all six on) | each switch's system 3 s later ([cockpit.md](cockpit.md) §5.2 "One by one") | before the generators: no power, `avionics_early` | inferred (the avionics go on after the engine start in the checklist[^chk]) |
| 5 | INS: STOR HDG, wait, then NAV | Ctrl+N or a click: the knob one position on (OFF, STOR HDG, NORM, NAV, …) | aligned 90 s after STOR HDG (ALIGN on the HUD, flashing when done; the DED's INS page, LIST then 6, counts it); the step is done at NAV once aligned | without main power: `ins_no_power` | 90 s[^ins] (a full alignment takes about 8 minutes[^ins]) |
| 6 | Canopy: close and lock | Ctrl+K, or the canopy switch held and then the lock lever ([cockpit.md](cockpit.md) §5.6) | when the canopy is down and the lever goes down; the canopy, up 34° at the cold start, comes down over 10 s | any time; taxiing with it up has no consequence | [^chk]; 10 s[^fgcanopy]; 34° measured on a side photo[^f16canopy] (`shared/extra/planes/f16/airframe.json` `canopy_deg`) |

| # | F-35I Adir | key | timing | out of order | source |
|---|---|---|---|---|---|
| 1 | Battery: ON | Ctrl+B | at once | — | battery, IPP, engine[^ayton] |
| 2 | IPP: START | Ctrl+J | runs 10 s, then holds for the engine start; the displays on its power 3 s later, the avionics after the self test (90 s from the IPP switch, inferred) without the engine | before the battery: `no_power` | [^ayton]; the 10 s inferred |
| 3 | Throttle to idle: the engine starts | the throttle up from OFF (in the 3D cockpit also the ENGINE switch or the IPP knob to START, [cockpit.md](cockpit.md) §5.2) | cranks, lights and runs to idle by itself (the F-16's figures); the displays on the IPP's power | before the IPP: `no_ipp`; before the IPP is up to speed: `ipp_not_ready` | [^ayton]; inferred |
| 4 | Canopy: close and lock | Ctrl+K | at once; the canopy, its aft end up 30° about its front hinge at the cold start, comes down over 10 s | any time; taxiing with it up has no consequence | inferred (front-hinged: [f35i.md](../../docs/f35i.md) §4; 30° and the time FlightGear's F-16's[^fgcanopy]) |

**The step's lines (2026-11-17, the user: "it needs 2 clicks. the checklist isn't clear enough", "I also see align on
the hud but no idea how to do that", "it takes to long after finishing the startup to get the mission accomplished
screen").** Each line says the position wanted and how to get there when it is more than one action (MAIN PWR: two
clicks, OFF, BATT, MAIN PWR; the INS: one click to STOR HDG, then two on to NAV), and a wait for a value says WAIT
before the next action (the JFS's 20 % RPM before the throttle). Under the current step the notebook says what it
still misses, one line in blue, and the ring's label says the same (`kneeboard.gd` `hint`): at BATT one more click; the
RPM so far of 20 % and a throttle not at OFF (the F-16s); the AVIONIC POWER switches still off; the INS's seconds left (NORM: its 8
minutes), then the knob to NAV; with every step done, the F-35I's self test still running. A later step taken while an
earlier one is open is ticked; the earlier step stays the current one, ringed, with its line of what is missing. The
INS's 90 s alignment is the INS step, with its countdown; the pass comes at the next score (every 3 s) after the knob
reaches NAV (0.7 s; `modern-iaf/tests/test_lesson_steps.gd`). Every Training lesson that starts cold rings the
start-up's current switch, in the cockpit's views; an outside view and the HUD-only view show no ring.

Each step's `wait` (mission data) says the state to wait for before the next step, in the table's figures (the JFS's
20 % RPM, the idle with the main generator, the displays, the INS's 90 s; the IPP's 10 s); the notebook shows it under the step. The briefing's text says the same in prose, its paragraphs with the steps'
switch pictures from the 3D cockpit ([front-end.md](front-end.md) §10).

The avionics of the F-35I report ready after a 90 s self test[^ayton], counted from the IPP switch (inferred: the source starts the test with a cockpit button it does not name; the sim has no such button).

### 7.2 The shutdown: the throttle to OFF
**Throttle OFF** (Shift+1, record 121 of the sim's `keys.json`, command 218) moves the throttle over the idle-cutoff
detent to OFF, which cuts the engine's fuel (T.O. checklist: "Retard THROTTLE to OFF"[^ep]). The 1 key and the axis
stop at idle: OFF takes its own key, as the real throttle's detent takes a deliberate move. The 3D cockpit's throttle
takes no mouse (2026-11-15, [cockpit.md](cockpit.md) §5.2). The flight model
(`Start::cut_off` in `crates/iaf-flight/src/sixdof/start.rs`, `IafFlight.start_step("cutoff")`) then runs the
shutdown:

| what | when, from idle | source |
|---|---|---|
| thrust and fuel flow | none at once | the fuel cut |
| RPM | falls as e^(−t / 15 s): 52 % after 2 s, 20 % after 16 s, stopped (below 1 %) after 61 s | inferred: "about a minute"; with the fuel cut the RPM dies slowly[^bmshot] |
| main generator | off line below 52 %: the displays, the HUD and the avionics dark (`power` 1, the battery), the INS to align again | the generator's on-line RPM on the way up[^f16net], taken for the way down (inferred) |
| FTIT | falls with the RPM (`EngineTemps`, [cockpit.md](cockpit.md)) | inferred |
| sound | the engine loop pitches down and fades with the RPM, silent at the stop ([sound.md](sound.md) §1.4) | inferred |
| the F-35I | the same figures; its displays also drop at 52 % (the IPP is off once the engine runs) | inferred |

A restart is the start's own steps: the starter (Ctrl+J) once the RPM is below 20 % (the RPM it cranks to; before
that the key does nothing; inferred), then the throttle up from OFF at 20 % (§7.1), or Start engine (Ctrl+E) once
below 20 %; the starter above 20 % is the fault `starter_high` and the key is taken again later. An engine started by Start engine or running from the flight's start (an airborne start) lights from the starter
alone, as Start engine does (inferred: no checklist was flown to give the throttle's step). Before the starter step the
throttle moves alone. A cut-off with no fault (a cold or cranking engine) leaves the steps taken as they were.

**In the air** (2026-11-25, `start.rs`, test `in_the_air_the_engine_windmills_the_epu_holds_and_the_throttle_relights`
and `master_fuel_off_flames_the_engine_out`), after the throttle to OFF or a flame-out:

| what | in the sim | source |
|---|---|---|
| RPM | runs down toward the windmill's RPM, 0.08 % per KCAS (20 % at 250 kt, 24 % at 300 kt), not to a stop; on the ground to a stop as above | the airflow spins the core to "20–25 %" in a dive (secondary)[^boltepu]; the line through it inferred |
| airstart | the throttle up from OFF (the F-35I's engine start) lights an engine windmilling at 12 % or more: the light-off, then idle at the start's rate, the generators at 52 % | below 12 % the main fuel pump gives too little flow (secondary, a study set's figure)[^f16num] |
| JFS-assisted airstart | below 12 %: the starter, then the throttle at 20 %, as on the ground; the F-16's JFS only below 20,000 ft and 400 KCAS (else the fault `starter_envelope`) | the dash-1's airstart, as the F-16 manual chapter quotes it (secondary)[^boltepu][^f16num] |
| F-16 EPU | starts by itself with the generators off line in flight (the EPU switch at NORM, cockpit3d.gd `_epu`); while it runs the displays and the avionics stay up (`IafFlight.set_epu`); its 10 minutes of hydrazine spent, or the switch at OFF, they go dark | "approximately 10–15 minutes" (secondary)[^boltepu]; the hydrazine's 10 min as the gauge (cockpit.md) |
| F-35I IPP | keeps the displays up in the air with no limit | inferred: the IPP is the jet's only power source besides the engine's generator; no figure is public |
| the F-15s' JFS | inside their TOs' figure 3-1: up to 450 KCAS below 15,000 ft and 325 KCAS below 20,000 ft, under 120 KCAS only below 10,000 ft, less with the centreline pylon ([flight-model.md](flight-model.md) §9.25) | the JFS assisted airstart, TO 1F-15A-1 p. 3-15, TO 1F-15E-1 p. 3-16 |
| F-15I emergency generator | one engine out, the other's generator carries the jet; with both generators off line in the air the emergency generator, on the utility hydraulic pumps, comes on by itself (EMER GEN at AUTO) or by hand (MAN) and keeps the displays and the avionics up (the real jet's front MPCD alone; twin.rs) | TO 1F-15E-1 pp. 1-18A, 3-23[^raam-to] |
| MiG-29A | no emergency power: the displays go at 52 % | inferred: none sourced |

The throttle's idle step in the air needs no starter step (`sim_flight.gd` `_idle_step_due`, `start_on("airstart")`).
Not modelled: SEC, a hot start or stall in the air start, the time to light at height.

The recording gets a `checklist` event with step `cutoff` and its fault: `shutdown` (the engine was running) or
`no_start` (it was lighting or accelerating to idle). A cold or cranking engine has nothing to cut: no fault. In a
training mission the fault fails it at once (§3.0) with "Engine shutdown: the throttle went to OFF with the engine
running." first in the debrief. The mission passes when every card item it asks for is
ticked (`skip_<step>` names a start-up step never taken, `skip_item` any other item), the engine idles and the avionics
are up within the time budget (10 min, inferred), and nothing failed, at its end. The items' lines are
the jet's card (§12); the lesson's `training.checklist` names them ([data-formats.md](data-formats.md) §5). Each key
press or switch is a `checklist` event in the recording (`step`, and `fault` when it was refused), each card item
ticked or unticked one with `item`. The take-off missions start cold too: the same keys start the jet there, the notebook stowed.

The notebook's pictures are in §11.

## 8. The radio menu and the tower
The **Call the tower** key (Ctrl+T) opens a numbered list over the view; a call's number picks it, any other key
closes the list, and it closes by itself 6 s after it opened (or after a held key) when no call was picked
(`sim_flight.gd` `MENU_S`; the user: "the radio menu should disappear after few seconds if not in use"; the original
game has no such menu, so the time is inferred). Opened again it lists the calls of that moment. The list holds every ground call on the ground (start-up, taxi,
line-up, take-off and the radio check, always 1–5) and the landing call in the air (`training::radio_calls`; the user,
2026-11-13: "all radio calls should always be available. on ground show only starting calls, in the air show
landing"). The menu marks no call (the user, 2026-11-17: "remove the (next) from the raio menu");
`training::next_call` (the "marked when" column) tells the lesson which call comes next. A ground call made before
the clearance it follows (take-off before line-up, line-up before taxi, taxi before start-up;
`training::missing_before`) gets "Kidon 1, negative, hold position, request line-up first" ("כידון 1, שלילי, המתנה במקום,
יש לבקש כניסה למסלול קודם"; `ACFT_NEGATIVE`) and clears nothing; a call repeated gets its answer again. A wrong call
alone never fails a mission; acting without the clearance does (§3.3). No "say again" call exists;
the air has the straight-in's landing call and the overhead pattern's calls (the table below; the pattern lessons
make them, §16.7). The list's first page is 1 Tower (the calls above), 2 Wingmen and 3 AWACS (the
controller's requests: picture, bogey dope, declare, the vectors; [../../docs/ai.md](../../docs/ai.md) §24.5). In a four-ship ([ai-plan.md](ai-plan.md) F5) Wingmen lists the
flight's addressees, each opening its page of commands to the wingmen (0 goes back; every line is also clickable;
the game manual's "Commands to your wingmen").

| call | English | Hebrew | marked when | the tower answers |
|---|---|---|---|---|
| start-up | Request start-up | בקשת התנעה | on the ground with the engine off | "Kidon 1, cleared to start" (`ACFT_CLEAR_TO_START`) |
| taxi | Request taxi | בקשת הסעה | on the ground with the engine running and the avionics up, taxi not yet (also after a start without start-up approval) | with the engine running: "Kidon 1, good morning, taxi to runway 25 right" (`ACFT_TAXI_TO_RUNWAY`); else "hold position" |
| line-up | Request line-up | בקשת כניסה למסלול | on the ground at the holding point or past it (no farther from the lineup point than the holding point plus 50 m, inferred; the holding point is the base's taxi-out path's last point before the lineup, `iaf.ibx` `FromTaxiPt`; on a base turned into the wind the main end's lineup, where the backtrack starts) with taxi approved, line-up not yet | within 400 m of the lineup point (or, turned into the wind, of the runway's entry) with the runway clear: "line up runway 25 right, wind calm" (`ACFT_CLEAR_TO_LINEUP_NW`; ours: the original's band starts 200 m out, which leaves out the holding point); else "hold position" |
| take-off | Request take-off | בקשת המראה | at the holding point or past it with line-up approved, take-off not yet | the original tower's rule on the ground (docs/radio.md §2 `ground()`): lined up in the lineup zone: "Kidon 1, wind calm, runway 25 right, cleared for take-off" (the wind and the runway ours, [sound.md](sound.md) §3); 200–400 m from the lineup point with the runway clear: "line up runway 25 right, wind calm"; else "hold position" |
| landing | Contact tower (landing) | קריאה למגדל (נחיתה) | in the air | the original's Ctrl+T (docs/radio.md §2): "proceed to runway …" in the air |
| radio check | Radio check | בדיקת קשר | never (lesson 1.1 asks for it; it needs no clearance and clears nothing) | "Kidon 1, read you five" / "כידון 1, שומע אותך חמש" (`ACFT_RADIO_CHECK`), no readback |
| initial | Initial | נקודת כניסה | in the air (never marked) | "Kidon 1, runway 25 right, wind calm, report the break" / "כידון 1, מסלול 25 ימין, רוח שקטה, לדווח בשבירה" (`ACFT_INITIAL` / `_NW`) |
| break | In the break | בשבירה | in the air (never marked) | "Kidon 1, report gear down" / "כידון 1, לדווח כן נסע למטה" (`ACFT_REPORT_GEAR`) |
| downwind | Downwind, gear down | בצלע עם הרוח, כן נסע למטה | in the air (never marked) | with the gear down and locked "Kidon 1, report final" / "כידון 1, לדווח בסופית" (`ACFT_REPORT_FINAL`); else "Kidon 1, check gear down" (`ACFT_GEARS_NOT_OPEN`) |
| final, full stop | Final, full stop | בסופית, נחיתה עד עצירה | in the air (never marked) | "Kidon 1, cleared to land runway 25 right, wind calm" / "כידון 1, אישור נחיתה במסלול 25 ימין, רוח שקטה" (`ACFT_CLEAR_TO_LAND`), then the original's approach: "taxi to parking" once slowed; not yet lined up with the runway (its zone, within 45°): "proceed to runway …" (`ACFT_PROCEED_TO_RUNWAY`), and the approach clears the landing once the jet is lined up |
| final, touch-and-go | Final, touch-and-go | בסופית, נגיעה והמראה | in the air (never marked) | "Kidon 1, runway 25 right, cleared touch-and-go, wind calm" / "כידון 1, מסלול 25 ימין, אישור נגיעה והמראה, רוח שקטה" (`ACFT_CLEAR_TOUCH_GO`) |
| final, low approach | Final, low approach | בסופית, גישה נמוכה | in the air (never marked) | "Kidon 1, cleared low approach runway 25 right, wind calm" / "כידון 1, אישור גישה נמוכה במסלול 25 ימין, רוח שקטה" (`ACFT_CLEAR_LOW_APPROACH`) |
| go-around | Going around | הליכה סביב | in the air (never marked) | "Kidon 1, roger" / "כידון 1, רוג'ר" (`ACFT_TOWER_ROGER`), no readback |

**The overhead pattern's calls** go to the tower
within `TOWER_RANGE` (`crates/iaf-avionics/src/phrases.rs`; `radio.gd` `pattern`); `IafTraining.pattern_answer` gives the answer. Each of the three final
calls is answered "go around, runway not clear" (`ACFT_GO_AROUND_RUNWAY`: the tower orders the go-around) while
another aircraft stands stopped in the runway zone, and "check gear down" with the gear not down and locked; else the
clearance it asks for. The full-stop clearance hands the jet to the original's approach (state CLEARED, docs/radio.md
§2: "taxi to parking" once slowed, a go-around ordered if the runway is blocked); every other pattern answer ends a
landing clearance. The pilot reads a touch-and-go or low-approach clearance back without the runway ("Cleared
touch-and-go, Kidon 1": `RB_ACFT_CLEAR_TOUCH_GO`, `RB_ACFT_CLEAR_LOW_APPROACH`) and answers a "report …" with
"Roger". The forms follow the UAE's radiotelephony standard, which follows ICAO's: the pilot's position reports
"downwind" and "final", the tower's "report final", "runway xx cleared touch and go", "cleared low approach runway
xx" and its "roger" to a pilot's "going around"[^amc69-c]; the initial, the break and the gear report are the
overhead pattern's points (§14) in the same form (inferred: no phraseology source for them was read). The Hebrew
repeats the course's terms (`text/he/terms.yaml`; "גישה נמוכה" for the low approach, inferred: no Hebrew source
found).

A call is approved by the tower's answer named in its row; "hold position" or "line up" leaves it unapproved, to ask
again. The rules are in `crates/iaf-tools/src/training.rs` (`IafTraining.radio_calls`, `next_call`,
`missing_before`); `sim_flight.gd` lists their result. Between the calls (the engine starting, the taxi to the holding
point) no call is marked. A flight that starts on the ground with the engine running (at the lineup point) has taxi
and line-up approved, so take-off is marked at once.

The pilot's call is printed and spoken by the pilot's voice through the helmet chain ("Ramon tower, Kidon 1, request
taxi"; sound.md §5.2), then 0.6 s of quiet, then the tower's answer printed and spoken by the tower's voice (sound.md
§3), then the pilot's "Roger". The landing call is "request landing" to the radio's current base, then the
original's Ctrl+T. The taxi greeting follows the mission's clock (its start time plus the sim time): good
morning 05:00–12:00, good afternoon 12:00–17:00, good evening 17:00–05:00 (`Settings.tower_greeting` in
`modern-iaf/sim_settings.gd`; the original game keeps its own table, docs/radio.md §2 code 0;
`modern-iaf/tests/test_radio_calls.gd` at 04, 08, 14, 16, 20 and 23 h). The lines show in the sim's band over the flight
([front-end.md](front-end.md) §8), wholly in the game's language: in Hebrew the pilot's call ("מגדל רמון, כידון 1,
בקשת הסעה") and the tower's answer from each phrase particle's Hebrew text (`text_he` in
`modern-iaf/data/sounds/voices.json`, compiled into `phraseparticles_he.trx`: "כידון 1, בוקר טוב, הסעה למסלול 25 ימין");
only the runway numbers stay digits. The voice speaks the game's language too (sound.md §3.1). The
tower is the base within 18.54 km: every base of the own `iaf.ibx` talks (Ramon, Ramat David, Hatzerim, Nevatim;
`Settings.tower_bases`); the mission's base's tower names the mission's runway (`"runway"`), the others their own. A request leaves the tower's
state machine as it is. On the ground the sim's tower speaks only to answer a call; the original game's tower keeps
its own calls. Each pick is a `radio` event in the recording (§9),
which the debrief counts as `tower_calls`. The scorer has no rule on the calls (a take-off without them still passes).

A take-off mission's `training.steps` (mission data) lists the pilot's sequence for the notebook's TAXI / T-O page
(the briefing tells it in prose, its `briefing.how`): each call
on its own at its place (request start-up before the engine start, taxi once at idle with the avionics up, line-up at
the holding point, take-off once lined up), each with its key, the menu's pick and the answer to wait for (the table
above). The picks are the menu's fixed order: start-up 1, taxi 2, line-up 3, take-off 4, radio check 5.

The radio check's words: "radio check" is ours ([research/radio-terms.md](research/radio-terms.md), check-in); "read
you five" is the readability scale's top (inferred), "שומע אותך חמש" its Hebrew (inferred: no Hebrew source found).

Taxi: the jet taxis on the base's taxiways to the lineup (the probe follows the own `iaf.ibx`'s taxi path). The
take-off passes by §3.2.

## 9. Scoring in the game, the debrief record and the pilot log
`modern-iaf/flight/sim_flight.gd` (the sim's part of the flight scene, `Settings.flight_addon`) runs a mission whose
compiled file has `sim.training` with an `IafTraining` (crates/iaf-godot/src/training.rs) opened on the readable
mission `modern-iaf/data/missions/<id>.json` and the airbase files:
- every frame `IafTraining.check` (§3.0) decides whether the mission failed; on a fail the mission ends at once
  (off the pavement: a `surface` event first);
- a start-up is scored once the engine idles with the avionics up, a take-off once airborne (then every 3 s until it
  passes, also with the gear down; the user, 2026-11-13: "why I didn't get completed mission … after I
  airborned?"). A goal still missing is named in the debrief; over the flight only the radio shows (the user,
  2026-11-25, [front-end.md](front-end.md) §8); a take-off that cannot pass any more (`wrong_runway`, `excursion`,
  `over_time`) ends at once as a Fail; a pass is stored at once and kept; 5 s past its time
  budget it ends as scored;
- the player ending the flight first (Esc or Ctrl + Q → End the flight) ends the mission there, scored as it stands;
- at the goal (the user, 2026-11-15: "it pause and show 'continue/debrief' buttons") the flight pauses under
  the front end's panel "Mission accomplished" / "המשימה הושלמה בהצלחה" (`front_end.gd _page_accomplished`, opened
  by `sim_flight.gd _accomplished` through `terrain_view.gd _open_front_end("done")`): Continue the flight (also Esc)
  resumes it and the panel does not come back; Debrief ends the flight into the debrief. The panel opens once the
  radio's phrase channel has said what it had queued (`flight_sounds.gd phrase_cue`), so the pause never cuts a
  voice. No radio line announces the pass;
- a fail: `end_hold_s` (5 s) of sim time later (a pause holds it) the flight ends into the debrief, the reason
  first; meanwhile only the radio shows over the view (the user, 2026-11-25). After an ejection it ends once the
  parachute has been seen, about 9 s after the pull (docs/f15i.md §4.7);
- a run that cannot be scored (the scorer's error three times in a row, `SCORE_TRIES`) ends the same way, failed; the
  debrief's remark says the flight could not be scored (`no_score`). The run's state is one Rust value,
  `training::Run` (crates/iaf-tools/src/training.rs, kept by `IafTraining`): Flying, Ready (since when), Failing (the
  live check's reason), Passed, Failed (when the debrief opens), with the score's clock (every `SCORE_EVERY` 3 s, once
  ready for `RECORDED_S` 0.25 s) and the failed scores in a row;
- an ejection ends the sortie (`Settings.eject_ends_sortie`, the sim only): every sound and the radio stop at once
  (`flight_sounds.gd silence`, no radio menu), the view stays outside at any height (no FlyTSD), on the seat and the jet
  and from 5 s on the parachute, the recording gets an `eject` event and the mission fails with `ejected` first. The
  original game's ejection keeps its own rules (tests/godot/test_eject.gd);
- `IafTraining.score(recording, mission, airbases)` runs `training::score_files` on the recording so far, with the
  live check's reason first;
- the debrief record (§4, plus `flight`: the recording's path, `date`: the end, `elapsed_s`: the flight's length) is
  stored as a sortie of the active pilot (`Settings.pilot()`: the front end's pilot, else the default pilot 14) in the records database
  `user://modern-iaf.sqlite` (`IafPilotLog.log_sortie`, [storage.md](storage.md) §5), and `Settings.flown_sortie`
  names it for the front end;
- ending the flight opens the front end's debrief sheet.

Scoring needs the recorder (Extras, on by default): with it off the flight is not scored (a warning in the log). Tests
record beside the records database, in a temporary folder. The recorder's version 2 (`Settings.blackbox_version`, [data-formats.md](data-formats.md) §13) adds `rpm`
(%) and `avionics`.

`tools/flight_timeline.py <recording> --debrief <debrief.json> [--html f.html]` (a record out of the database:
[storage.md](storage.md) §5) shows the debrief with the flight's
timeline (the radio calls, the lift-off) and the start's steps from the RPM column.

## 10. The probe and a real run
`modern-iaf/tests/test_mvp.gd` (item F's probe, started here; `-- --only clearance`: each §3.3 phase done without
its clearance, the Sufa, fails with its reason, the tower's line once and the recording's event) flies both missions for the Sufa (Ramon), the Barak
(Ramat David) and the F-35I (Nevatim) headless with scripted inputs at 6× time: the start-up (cold, the throttle
starts nothing, the checklist by its keys, the columns, the sortie's debrief, its pass in the pilot log; the JFS before the main
power fails at once) and the take-off (the four radio
calls and their answers, line-up at the holding point, a taxi along the base's taxi path to the lineup (on the taxi line, slowing to 2.5 m/s
through each turn: off the pavement fails, §3.0), the roll on the centreline, the rotation,
gear up, the debrief's goals), each ending in Pass, and a crash in the Sufa's start-up ending it at once in a Fail
with the crash first. `-- --jet f16i` / `-- --only startup` narrow it.

`modern-iaf/tests/_training_sweep.gd` (a probe, not a test; `tools/training_sweep.sh OUT [jet:lesson …]` runs it once
per jet and lesson, `JOBS` at a time) flies a course lesson's mission, armed with its loadout as the game's Fly arms it, from its cold start with a scripted pilot: lessons
1.1 and 1.2 by the card; the others the card to AFTER START, the taxi call, BEFORE TAXI, the taxi to the holding point
and, past phase 1, BEFORE TAKEOFF, the line-up, the take-off, `SWEEP_SECONDS` (1800) on the NAV autopilot along the route to its last steerpoint and
the overhead pattern on the autopilot to a stop (the take-off at military power, rotating 10 kt before the
reference speed, at ×1; the rest at the game's highest time compression, ×4); then the taxi back and the card to the shutdown, and the flight ended
into the debrief. The tower's call the menu marks is made as it comes, and the radio call (the tower's or the AWACS') the lesson's
next instructor call waits on; at a missile launched at the jet it presses the chaff and the flare keys. It works the
F-15s' emergencies (a fire on the roll aborts, a second start follows; a fire in flight holds the throttles at IDLE until it is out; the
flameout's relight), tunes UHF 1 before a call on it, times phase 3's route at its speeds, and flies by hand what the
autopilot has no mode for: the route at 500 ft (3.2), the ILS (3.3, check ride 3), the route and landing with the gear stuck down or on standby gains
(3.4; under the gear's limit from the take-off, the stick trimmed with the pitch CAS off), a go-around (2.3, check ride 2) and the slow flight, the high angle of attack and the corner turn (2.4). A wingman's lesson (`start.seat` past 1) is started and shut down on its spot: the
probe's taxi and line-up are the lead's; `test_formation_lessons.gd` flies 4.1 and 4.2 end to end. Each lesson prints one `SWEEP` line: the live
result, the instructor's calls said and the first not said with its tests (the calls come in order), the grades live
and of the recording with the autopilot column cleared (the samples the autopilot flies are left out live), the sortie,
the debrief page in English and Hebrew and the record's lesson; `SWEEP-CALLS` the calls' timeline. `SWEEP_LANG=he`
flies in Hebrew, `SWEEP_KEEP` keeps the recordings. `SWEEP-VERDICT` sums it up: "ok", or the crash, lines without
Hebrew, a missing debrief page or record, the items Unsatisfactory in the recording and the first call not said. What the autopilot cannot fly (the circuit after the instructor's
demonstration, the formation slots, the tanker, the fights) stays with each phase's own test (§16).

`./start-modern-iaf -- --mission <id>` flies one mission at once (`modern-iaf/flight/fly.gd`), then shows its debrief: 2011 / 2012 Ramon
start-up / take-off, 2021 / 2022 Ramat David, 2031 / 2032 Nevatim, 2041 / 2042 Hatzerim.
`modern-iaf/tests/_training_shot.gd` takes the pictures in a real render (its header).

## 11. The pilot's checklist notebook
Every flight of the sim carries a paper notebook (the user's decisions of 2026-11-13: "a
checklist notebook that opens on a key press, in every mission"; look A of the second mock-up approved the same day).
`modern-iaf/flight/notebook.gd` draws the notebook; `modern-iaf/flight/kneeboard.gd` gathers the flight's facts and
places it; the pages' blocks, their cutting into pages, the turns, the runway row and the current item's hint are
`iaf_tools::notebook` (`IafNotebook`); `sim_flight.gd` holds one and passes it the key and the checklist's steps.

**The key.** Checklist notebook, in Hebrew בד"ח (the user, 2026-11-13) (H; record 118 of the sim's `keys.json`, command 203; the Keys screen rebinds it as any
other) raises it and stows it again. The flight keeps running. The notebook itself names no key. It has its own key (the user, 2026-11-13: "Give
notebook its own key"); K is the GPS bomb's PRE / VIS switch ([weapons.md](../../docs/weapons.md) §13.2).

**Stowed** it is out of sight: nothing of it stands in the 3D cockpit, in any jet (the user, 2026-12-24: "the checklist
board is a bit strange in the air"). **Raised** while the checklist has an item to do now, it opens at that item: the
current step is one key away in every flight.

Tested and dropped (2026-12-24): a board clipped to the cockpit's side or frame, covering nothing. From the pilot's eye
rays 1° apart (110° to each side, 45° up to 75° down) found what stands in each direction. The largest
upright board that hides no clickable control, no display and no outside view, at 1920 x 1080 in the wide view, with
everything else counted as free (panel plates, printed labels, consoles, the throttle), so each figure is the most a
place could offer:

| jet | the board's width | its body text (15 px raised) | where |
|---|---|---|---|
| F-16D, F-16I | 13° (239 px) | 8 px | 65° left, 49° down |
| F-15I | 20° (369 px) | 12 px | 58° left, 62° down |
| F-15C | 19° (351 px) | 11 px | 95° right, 53° down |
| F-35I | 28° (522 px) | 17 px | 35° left, 57° down |

The F-16s have no place for a readable board, and the jets stay alike, so no jet has one.

**Raised** it is a 460 x 620 px panel (at the 1080-high canvas) at the screen's lower right, 26 px from the edge, in
Hebrew too, never the screen's centre. A start-up mission starts with it raised at its CHECKLIST
page; every other flight starts with it stowed. In Hebrew the page is mirrored: the tabs run down the board's left
edge, the text right to left.

**The tabs and the pages.**

| tab (English / Hebrew) | the page | from |
|---|---|---|
| LESSON / תרגול (a course lesson only, its first tab; Approvals A134) | "LESSON 1.2 · F-16I": the lesson's steps in order, each with what to wait for in grey; each diagram a step names drawn in the notebook's ink (`menu/diagram.gd`, §16.5) with its points' table; then the lesson's graded items with their standards. No current-step band; a start-up lesson opens on CHECKLIST, the tab after it | the lesson file's `lesson_tab` and `diagrams` (§16), the course's items (§13), through `IafTraining.course` |
| CHECKLIST / בד"ח | the jet's checklist card (§12), section by section: each item's line, how to do it (`how`: the clicks, the waits), its switch and place (`where`); the items whose check holds ticked (a switch back off unticks its item, [cockpit.md](cockpit.md) "Both ways"), ○ on an item read and acknowledged until its section opens in its phase, the item to do now on a yellow band with ▶ (◀ in Hebrew), a refused step's fault in red under it | the jet's card, `data/checklists` (§12); the tower's start-up call above it in a start-up mission and in a course lesson that asks for it |
| TAXI / T-O / הסעה / המראה | the radio calls, the taxi and the take-off as numbered steps, the runway's designator, heading, length and elevation | the take-off mission's `training.steps` (§8) of the flight's base (else its jet); the base's airbase file |
| RADIO / קשר | the callsign, the base's frequencies (name, MHz, VHF / UHF), the five calls with the frequency to call on and the tower's answer | `data/notebook.json` `radio` and `calls`; the call names are the radio menu's (`sim_flight.gd` `ITEMS`) |
| LANDING / נחיתה | the call, the gear, the final's AOA, the touchdown, the throttle to OFF on the spot | `data/notebook.json` `pages.<f16 / f35i / f15i / f15c>.landing` |
| WEAPONS / חימוש | arming (ST STA on the F-16s, MASTER ARM, the gear up), air-to-ground (the stores from the Arming page, the master mode and the CCIP cue, the release, the jettison) and air-to-air (the master mode, the radar lock, the release, the gun); the F-15I's in its own switches: the weapon mode select switch (SRM, MRM, GUN), BOAT forward for the next missile, the nosewheel steering button to uncage, the GPS bombs' PRE / VIS, the GBU-28's laser, the AIM-7M's lock and tank rule; each step with its switch, its place and its key as bound: the one page with keys, as the weapons' controls have no switch to click (2026-11-14, [weapons.md](weapons.md) §5) | `pages.<family>.weapons` (`key`: a record of `data/keys.json`) |
| AIR REFUEL / תדלוק אווירי (only with a tanker on the flight) | the jet's air refuelling checklist: BEFORE CONTACT, CONTACT, AFTER REFUELLING, ticked as the CHECKLIST's items are (the item to do now on the yellow band), its read-and-acknowledge items with ○. F-16s: the real -1's normal air refuelling procedure in outline (the -1's air refuelling section, p. 8-34)[^haf]; F-35I: inferred from the F-16's and the two public rules of research/air-refuelling.md. With eight tabs each tab is shorter (68 px in place of 78) to stay on the board | the card file's `refuel` sections, a second `card.gd` (`sim_flight.gd` `refuel_card`); the user, 2026-11-25: "the notebook should have air-refuling part for checklitst of it" |
| EMERGENCY / חירום (a red tab, a red strip down the page) | the hot start (the F-16s), an engine fire on the ground, the failures of §15 with their checklist steps (the F-16s: the fire on take-off and in flight, the air start, hydraulic system A and B, the generators, STBY GAIN, the trim runaway; the F-35I: the fire, the air start, ELEC FAIL, FCS DEGD, the trim runaway; the F-15I: the fire on the ground, on take-off and in flight with the extinguisher, one engine's air start and the single-engine landing, a generator, both generators, the hydraulics (PC1, PC2, UTL A, a circuit's leak), the CAS, the trim runaway, the transfer pump), the ejection | `pages.<family>.emergency`: the jet's own key in `pages` (`f35i`, `f15i`, `f15c`), else `f16` (`kneeboard.gd` `_family`) |
| DATA / נתונים | the mission, the base and its ICAO code, the time, the wind, the jet, the runway, the route's first point | the mission's readable file; the airbase file |

A section is cut into pages that fit the paper: its blocks (a step, a table, a heading) are measured at the page's
width and the page breaks between them. A heading never ends a page: it goes to the next page with the block it
heads (`notebook.gd` `HEADING`; the user, 28 Nov 2026). The pages turn by:
- a click on a tab: that section's first page;
- the page's own ‹ and › at its foot, with the section's page count between them ("1 / 2"; the user's "a clear way
  to move to the next page in the same section");
- the mouse wheel over the notebook, and the notebook's page keys while it is raised (key-table records 222 / 223,
  command 203 p1 -1 / 1: Page Up / Page Down, the laptop map's Option + Space / Shift + Space).

Past a section's last page the next section's first page opens; back from its first page, the previous section's
last. ‹ dims on the notebook's first page, › on its last. On the CHECKLIST tab the page follows the item to do now.

**No key hints, no title, no clip** (the user, 2026-11-13: "lets remove the kb hints"): the steps name the switch and
its place. In the pilot's first start-up mission only a help line stands over the raised notebook ("H stow · Page Up /
Page Down or wheel: page · click a tab", the keys as bound); `notebook_help_seen` in the settings file's `[sim]` section
remembers it.

**The training highlight.** In a start-up training mission an outline (the sim's sky blue, 2 px on a dark 4.5 px edge)
follows the shape of the current step's switch: the controls of the 3D cockpit that send its command
(`<model>_controls.json`, the F-16's engine step the throttle grip; its avionics step the AVIONIC POWER switches still
off, command 219, one fewer at each switch thrown), each its mesh's points projected through the
cockpit's camera every frame, their convex hull drawn 3 px outside. A step may also watch a gauge (`gauges` in
`data/notebook.json`, by the card item's id): its dial is drawn as the ellipse it shows, a circle of `radius_m` round
its needle's turning centre in the plane square to the needle's axis (the model's animation, `f16.json`; the user,
2026-11-15: "smaller circles around the thing … on the exact shape of the instrument"). A readout on the F-35I's
panoramic display (`pcd`: its place in panel px, `radius_px`) is circled the same way on the glass, and a readout on the F-15I's
engine monitor display (`emd`) too. The RPM is ringed
while the step waits on it (the user, 2026-12-03: "where do I see RPM gets to 20? it shuold be circled"):

| jet | step (card item) | ringed | label |
|---|---|---|---|
| F-16I, F-16D | JFS – START 2 (`starter`), Throttle – IDLE (`engine`) | the RPM gauge (the needle on `engines/engine[0]/n2`), on the engine instruments at the main panel's lower right | "RPM · watch 20 %" |
| F-16I, F-16D | MAIN PWR – OFF, below 20 % RPM (`main_power_off`) | the RPM gauge | "RPM · below 20 %" |
| F-35I | ENG – NORM (`engine`), the self test's wait (`selftest`), while the engine runs up to idle | the RPM dial and value at the left end of the panoramic display's top strip | "RPM · watch idle" |
| F-15I | Throttles – IDLE at 18 % RPM (`engine`) | both RPM readouts on the engine monitor display, at the main panel's lower right (`emd`: their centres and radius as fractions of the glass) | "RPM · watch 18 %" |
| F-15C | Throttles – IDLE at 18 % RPM (`engine`) | the right engine's RPM dial, as it starts first (`prop`: its needle's name) | "RPM · watch 18 %" |

The F-16s' HUD shows no RPM. A part out of the view (or behind the eye) gets a
pointer at the screen's edge toward it, with the step's line ("▼ Throttle to idle at 20 % RPM"). When the raised
notebook would cover an outline, it slides down its side to 18 px below it (at least 220 px of it left on the screen),
else up above it. With the pilot's body switched on (it is off), while it covers the ringed switch from the eye (the F-16s' left
glove over MAIN PWR) the body is hidden ([cockpit.md](cockpit.md) §5.3); the body is tested as posed, the glove where the throttle's shape
keys hold it. Pictures: `modern-iaf/tests/_click_areas_shot.gd`.

**Every checklist switch clickable.** With no key hints, each step's switch must answer the mouse. On the pages:

| page | step | clickable |
|---|---|---|
| CHECKLIST | every start-up step of the Sufa, the Barak and the Adir: MAIN PWR, JFS, the four AVIONIC POWER switches, the INS knob; BATT, IPP, ENG / START, CANOPY; the throttle out of OFF by its keys or lever (no mouse); the F-16s' canopy switch and lock lever | yes, except the throttle ([cockpit.md](cockpit.md) §5.2, §5.6; `test_mvp.gd` clicks each, the F-35I's CANOPY included) |
| LANDING | the landing gear handle (both cockpits) | yes: the G key's command, refused on the ground |
| LANDING, EMERGENCY | the throttle to OFF over the idle detent | no: the throttle takes no mouse; OFF is Throttle OFF (Shift + 1) |
| LANDING | the wheel brakes (the rudder pedals) | no: the brakes are the Wheel brakes key (W, held) or the joystick's |
| EMERGENCY | JFS OFF, MAIN PWR OFF, BATT OFF | the F-16s' yes: a click goes round to OFF, a drag down too ([cockpit.md](cockpit.md) §5.2); the F-35I's BATT: a click goes round from ON to RESET, which is OFF to the start model ([cockpit.md](cockpit.md) §5.2) |
| EMERGENCY | the ejection handle | no: the ejection is the Eject key (E, three times), as the original game's |
| WEAPONS (ARMING) | FCR, RDR ALT | yes: their own switches on the SNSR PWR panel (cockpit.md §5.2); Ctrl+A turns them on with the avionics |

**The radio frequencies.** `data/notebook.json` `radio`, by base, in MHz. Published: Ramon APP 120.9[^oa-llrm],
Ramat David TWR 118.6 and APP 125.8[^oa-llrd], Nevatim APP 120.9[^oa-llnv], Tel Nof APP 120.9[^oa-llek]. Every other frequency (the ground and the
tower at Ramon, Nevatim and Tel Nof, Ramat David's ground, all of Hatzerim's) is invented: no published military frequency was
found. The page shows them all alike. The calls' "on" (ground for the start-up and the taxi, the tower for the
take-off and the landing) is inferred: the sim has one tower voice for all four.

**The other pages' sources.** The F-16's hot start follows the T.O. checklist's steps[^ep] (weak); the fire on the
ground, the ejection and the F-35I's pages are inferred; the F-16's on-speed AOA of 13° is open (no primary source
checked). The F-15I's pages follow TO 1F-15E-1 sections II and III as its flight manual gives them, in the sim's
terms (the extinguisher, the relight from OFF); its weapons page holds the arming, the bombs (the CDIP reticle, the GPS bombs' PRE and VIS, the GBU-28's laser, the GBU-39), the air-to-air missiles (the weapon mode select SRM / MRM, BOAT forward, the AIM-7M's lock) and the gun, with the stick's and throttles' switches of TO 1F-15E-1 figs. 1-13 and 1-14 and the emergency jettison button left of the MPCD (p. 1-164).
The F-15C's pages follow TO 1F-15A-1 section III (the fire on the ground, on take-off and in flight with the push
lights, the restart and the one on the JFS, the generators, utility circuit A, the CAS, the trim, the transfer pump)
and its own weapons ([research/f15baz.md](research/f15baz.md) §2.3).

**The frame cost** (`_notebook_shot.gd` with `NB_BENCH=1`, 1920 x 1080, this Linux laptop's Intel Iris Xe, 300 frames
each, the scripts' process time and the GPU's render time of the window and the cockpit's world):

| head and notebook | GPU, notebook off | GPU, notebook on | the notebook's script |
|---|---|---|---|
| raised | 34.1 ms | 28.5 ms | 0.011 ms |
| raised, the training ring in view | 32.4 ms | 32.5 ms | 0.015 ms |

Measured 2026-11-16. The GPU's frame time moves by several ms from run to run on this laptop (the "raised" row is
faster with the notebook on), so the notebook's GPU cost is within that noise; its script costs under 0.04 ms a
frame.

**The pictures** (`modern-iaf/tests/_notebook_shot.gd`, a real render, its header):

| | |
|---|---|
| ![The first start-up: the raised notebook with its help line](pictures/notebook/first_training.webp) | ![Raised at START-UP, the step to take now on its yellow band](pictures/notebook/raised_en.webp) |
| ![The Hebrew notebook, mirrored](pictures/notebook/raised_he.webp) | ![The RADIO page: Ramon's frequencies and the calls](pictures/notebook/radio.webp) |
| ![A section's second page, ‹ and › both live](pictures/notebook/pages.webp) | |
| ![The training ring on the RPM gauge, the notebook slid down off it](pictures/notebook/training.webp) | ![A step's part out of the view: the pointer at the screen's edge](pictures/notebook/edge.webp) |

Taken 2026-11-16 at 1920 x 1080 on this Linux laptop.

**Checks.** `modern-iaf/tests/test_notebook.gd` (headless): the start-up mission raises it at CHECKLIST with the first
step current and no key on the page, the help line once, H stows it out of sight and raises it at the item to do now (K leaves it), a step
ticks, a tab click, the wheel, PgUp / PgDn and the page's ‹ › turn it across the sections, every section has a page,
RADIO holds Ramon's frequencies, the board at the right edge, the JFS step's mark, Hebrew mirrored, a take-off flight
stowed with the Sufa's start-up checklist and runway 25R on TAXI / T-O. `test_mvp.gd` and `test_flight_ui.gd` read the
current step from the notebook.

**The ring.** Every card item with a part in the 3D cockpit rings it (`control`), the throttle at OFF included: the
F-16s' engine lights ring their ENGINE and HYD/OIL PRESS lamps, their speedbrakes the throttle that carries the SPD BRK
switch. An item read off a display, or worked by a key with no part of its own (the F-35I's refuelling door), has no
ring. Its line says where to look. The F-35I's self test rings the RPM on the panoramic display. An item with no
`check` ticks as its section opens and is never the one to do. `modern-iaf/tests/test_training_rings.gd` checks every
item a course lesson asks for, on every jet: its parts are in the 3D cockpit and outlined in the view with the head
turned to them, its line in both languages; and lesson 1.1's ring with the body, switched on, hidden off it (the F-15I has
no body in the seat). `modern-iaf/tests/test_raam_card_switches.gd` works every switch item of the F-15I's and the F-15C's
cards on their 3D cockpits by clicks (the light knobs by the wheel) to the position the card asks for. The notebook has no
GUIDE tab:
Modern IAF's pilot guides are planned with the user before any is written (CLAUDE.md).


## 12. The jet's checklist card
Each jet carries one real checklist (the user, 2026-11-17: "the checklist isn't clear enough. we also need to make
the checklist full", "try to find a real checklist and use it", "right now the checklist is very training specfic",
"ok so all of this should be part of the checklist, ya? turning radar on etc"), the same card in every mission: the
notebook's first tab, CHECKLIST / בד"ח (§11). The card is the jet's data, not a lesson's:
`modern-iaf/data/checklists/f16.json` (the F-16I Sufa and the F-16D Barak, one cockpit), `f35i.json` (the F-35I
Adir), `f15i.json` (the F-15I Ra'am) and `f15c.json` (the F-15C Baz, TO 1F-15A-1 section II);
`modern-iaf/flight/card.gd` ticks it.

**The source.** The F-16 card follows the real F-16C/D normal procedures: their sections and their order[^haf], cross
checked with a checklist card derived from the real one for Falcon BMS[^bmscl]. Each item is written in our own words:
the switch, then its position. Radio calls, ground-crew items (chocks, pins, the fireguard) and the "as required" items
of systems the sim lacks are left off; the radio calls and the ground flow around the checklist are a manual topic
(planned separately). The F-35 card holds the one public start flow: the battery, the IPP, the engine and the 90 s self
test[^ayton], and the items a public US Air Force instruction requires of an F-35A pilot[^afi]. That instruction holds
no switch-by-switch checklist (it leaves the checklists to the jet's flight manual); it sets scattered requirements,
and the card takes these, each where its phase is: the ejection seat's survival kit switch at AUTO (its paragraph
3.1.3) and loose items stowed before the start (3.1.2, 3.3.1), the helmet display tested and adjusted by the pilot
before the flight (3.19.2), the ops check in the climb or at level-off with its six items (3.14.1, 3.14.2), the "gear
down" report before the runway's threshold (3.15.4.2) and the walk-around after the shutdown (3.28). All six are read
and acknowledged: the sim has no control or radio call for them. Its figures stand in the "how" line of the matching
item: the taxi speed, 30 kt and 10 kt in turns (3.4.1), with the brakes and steering check; the normal recovery fuel,
2,500 lb at the final approach fix (3.20.3), with the joker and bingo fuel; the "minimum fuel" call at 1,800 lb and
the "emergency fuel" call at 1,200 lb (3.20.4), with the ops check. Every other item and its section are inferred
from the F-16's and from our cockpit (no public F-35 checklist was found). The Hebrew section names are the field's:
the checklist is בד"ח (בדיקות חיוניות), its parts
"בדיקות לפני המראה", "אחרי המראה", "לפני נחיתה", "אחרי נחיתה"[^bdh]; the switches keep their English labels, as
painted in the cockpit. Hebrew terms found in use: תצוגת קסדה (the helmet display)[^hmdhe], מעצורי אוויר (the
speedbrakes)[^airbrake], פגיעת ציפור (a bird strike)[^birdhe]. Open, no source found in the search of 2026-11-18 and
written as plain descriptions: ערכת הישרדות (the survival kit), חליפת ג'י (the G-suit), גובה תא (the cabin
altitude), בדיקה חיצונית אחרי הטיסה (the post-flight walk-around), the Hebrew wording of the radio reports.

**The wording** (the user's rules for the manuals, 18 November 2026, hold for the card). An item names its control as
the panel does (IPP – ON, DIGITAL BACKUP – BACKUP, SEAT – ARM, in Hebrew text too), with the panel's position
names. Where the cockpit's data holds the reaction to an action (a lamp, a readout: the `sim` notes of
`modern-iaf/manuals/text/en/<cockpit>/systems.json`), the "how" line states it: the RUN light with the JFS, the DBU
ON lights, the radar altitude on the HUD, the F-35I's handle light and its display 3 s after the IPP has run up (13 s after the switch). A card line
describes the jet; what a lesson asks and how it is marked is the lesson's text (§7, §10).

**Where ours differs from the source** (all inferred):
- The INS: the source aligns at NORM (about 8 minutes); the card aligns at STOR HDG (90 s), the source's quick-response
  alignment[^haf], then NAV in BEFORE TAXI as the source has it.
- LEFT HDPT and RIGHT HDPT: the source has them "as required"; the card turns both on, for the chin pods the IAF
  jets carry (the navigation pod on 5L, the targeting pod on 5R). The targeting pod has power only
  with RIGHT HDPT on ([weapons.md](weapons.md) §7.2); both are switches of the flight model (`start.rs` `SYSTEMS`,
  [cockpit.md](cockpit.md) §5.2), on in a jet that starts hot, and Ctrl+A turns them on with the avionics.
- The EPU check: the source runs it before take-off with the engine at a raised RPM; the card has the EPU switch to
  OFF and back to NORM after the start (the source's items 31 and 33), as the sim's EPU runs only in flight (§7.2).
- The landing light: the source's take-off has none; the card turns LANDING on before take-off and off after it.
- The F-35I's Lights Master goes on in BEFORE TAXI, as the F-16's exterior lights do. The LAND/TAXI switch does not work
  the navigation lights. The card does not turn them off again: they go out with the generator at the shutdown.
- The F-15I's exterior lights: the source has the panel "as required"[^raam-to]; the card turns ANTI COLLISION on and
  FORMATION off at that place, as the F-15C's does. With ANTI COLLISION on the red, green and white position lights
  are on at full brightness, whatever the POSITION knob.
- The F-35I's LAND/TAXI positions (OFF, TAXI, LAND) and its PARKING BRAKE are our cockpit's (research/f35-cockpit.md).

**The sections and items.** F-16: BEFORE STARTING ENGINE, STARTING ENGINE, AFTER ENGINE START, BEFORE TAXI, TAXI,
BEFORE TAKEOFF, AFTER TAKEOFF, BEFORE LANDING, AFTER LANDING, PRIOR TO ENGINE SHUTDOWN, ENGINE SHUTDOWN: 68 items, 53
checked by the sim and 15 read and acknowledged. F-35I: the same sections less PRIOR TO ENGINE SHUTDOWN: 39 items, 29
checked and 10 read and acknowledged (the F-16's two speed brake items and the F-35I's two seat items checked;
[cockpit.md](cockpit.md) §5.12).

**An item** (`data/checklists/*.json`, [data-formats.md](data-formats.md) §5) has its line (`en`, `he`), how to do it
when that is more than one action or a wait (`how`: "two clicks …", "WAIT for 20 % RPM"), the switch's place (`where`),
the controls the training ring outlines (`control`, the 3D cockpit's node names) and its `check`, the state that ticks
it:

| check | ticked when |
|---|---|
| `step` | the flight model's start-up step is done (§7.1: MAIN PWR at MAIN PWR, the JFS, the idle, the four AVIONIC POWER switches, the INS at NAV aligned, the canopy) |
| `set` | each control is at its position (or within `[lo, hi]`) |
| `test` | each control has been at its test position (a held test switch's moment: `cockpit3d_controls.gd` `moved`) |
| `lamp_off` | that cockpit lamp is dark (MASTER CAUTION, CANOPY, ENGINE) |
| `switch` | the flight model's switch is at its value, whether a key or a click moved it (the F-15s' seat safety lever, `seat_arm`) |
| `state` | the flight state's values (the generators' power, the engine running, the F-35I's self test) |
| `gear` | the gear handle up or down |
| `throttle_off` | the throttle at OFF |
| `lights_master` | the F-35I's Lights Master `on` or `off` (its key; the cockpit model has no control for it) |
| `speedbrake` | the speed brakes `closed` (also when never opened), or `cycled`: seen open since the flight began and closed now |
| `ar` | the air refuelling door `open` or `closed`, or `contact`: the tanker's boom latched (the AIR REFUEL tab, §11) |

An item with no `check` is read and acknowledged: its system is not modelled or needs no switch moved (the oxygen, the IFF, the trim, the
F-16's ejection safety lever). It ticks as its section opens and its phase is on, as an item whose control is already
in place does (the user, 3 Dec 2026: "ok so tick also the not simulated ones"); a jet that starts cold ticks those of
the first section at once. Before that the notebook shows it with ○; under its line "Read and acknowledge: not
modelled in the sim". It is never the current item and never holds a section open.

**How it runs.** The sections run in order. The current section is the first with a checked item still open, and its
first open item is the current one: on a yellow band in the notebook and, in a Training lesson that starts cold, ringed
in the 3D cockpit (§11). In the current section a switch put back unticks its item; the sections before it stay done.
An item with `"keep": true` stays ticked (the Ra'am's BRAKE HOLD at the shutdown: the switch lets go as the engines stop).
In a lesson on the ground the last section opens again when one of its items is undone.
AFTER TAKEOFF waits for the air, BEFORE LANDING for the approach (airborne, below 3,000 ft above the ground, descending
and more than 200 ft under the highest point since the take-off, so a dip in the climb-out does not open it,
and on until the jet lands or climbs above 3,000 ft again; inferred), AFTER LANDING and the shutdown for the ground
after a flight. Once airborne (or landed) the card goes on at
that phase's first section even with an earlier item left open. A jet
that starts hot opens the card at BEFORE TAXI, one that starts in the air at AFTER TAKEOFF. Each item ticked or
unticked is a `checklist` event in the recording (`item`: its id; `"on": false` unticked), which the start-up
lessons' scorer reads.

**The lessons.** A lesson keeps its own prompts (the tower calls and their waits, the TAXI / T-O page) and names the
card's items it asks for: the start-up lessons' `training.checklist` lists every checked item from BEFORE STARTING
ENGINE through BEFORE TAXI (36 for the F-16s, 15 for the F-35I), and their time budget is 10 minutes. The scorer fails an item not ticked with its own line for the start-up's six steps and "Skipped: a
checklist item" for the rest. The take-off lessons show and ring the same card; they are scored by §3.2.

**Checks.** `modern-iaf/tests/test_checklist_card.gd` (headless, each jet): the take-off lesson flown from a cold jet
by exactly the card's items, each by real clicks on its controls (`test_mvp.gd` `_fly_card`), the taxi, BEFORE TAKEOFF
at the hold, the take-off and AFTER TAKEOFF; then the radar radiates, the INS is in NAV and aligned with its
steerpoints, no ALIGN on the HUD, RDR ALT gives the radar altitude, the targeting pod works (the F-16s) and no caution
is lit. Then the Sufa's weapons range as an ordinary sortie: the card opens on the notebook, its current item on the
page in English and Hebrew, and a click ticks it. `test_mvp.gd`, `test_lesson_steps.gd`, `test_notebook.gd` and
`test_radar_cold.gd` fly the lessons by the card. `test_checklist_card.gd` and `test_radar_cold.gd` run with
`--fixed-fps 60`, as `test_card_landing.gd` does; without it they fail at once with a line that names the option.

`modern-iaf/tests/test_card_landing.gd` (headless, each jet) proves the rest of the card in the same flight. After
AFTER TAKEOFF a scripted pilot (stick, throttle, rudder and brakes; no autopilot) climbs above 3,000 ft, flies 24 km
back along the runway's line, descends to 750 m, turns onto the final, follows a 2.5° path at 13° angle of attack,
flares with the pitch 2° under the jet's tail strike and the power only coming off, and stops on the runway. The
final's speed follows the angle of attack slowly (0.3 kt/s a degree); faster, the speed and the throttle swing in a
21 s cycle. It runs with `--fixed-fps 60`: its pilot acts once a frame, and its flare is stable at 0.1 s of flight a
frame (free-running at 40 fps, 0.15 s a frame at the test's ×6, the flare swings into bounces and strikes the tail).
Without `--fixed-fps 60` it fails at once with a line that names the option.
BEFORE LANDING is done by clicks in that descent, then AFTER LANDING, PRIOR TO ENGINE
SHUTDOWN (the F-16s) and ENGINE SHUTDOWN on the runway. It checks
that BEFORE LANDING waits above 3,000 ft and opens on the descent, that each section's items tick in the card's order
(an item whose control is already in place, as MASTER ARM at OFF, and an item with no `check` are ticked as its section
opens), that every item of the card is ticked, the read-and-acknowledged ones too, and that the jet ends cold: the engine off, no electrical power, the displays dark.
The card's rules (the sections a flight's card holds, the current section, the phases, the items ticked) are
`iaf_tools::card` (`IafCard`); `card.gd` reads the cockpit's controls, lamps, gear handle and refuelling door for it.
`card.gd` takes the height above the ground from the terrain under the jet (the flight's state holds none); a climb
above 3,000 ft closes BEFORE LANDING again. Tried and dropped (2026-11-18): the autopilot's NAV to a landing waypoint
as the test's pilot. With the Sufa it slowed to 151 kt at idle with the gear up and sank into the ground at "landing
step 5" (the 1998 landing circuit lands the 6-DoF jets, [flight-model.md](flight-model.md) §9.6; the test keeps its
own pilot).

## 13. The course, the grades and the logbook
The course of each jet (§18.3) is data, `modern-iaf/data/training/course.json`,
built into the library and read by `crates/iaf-tools/src/course.rs` (module `course`). Its rules are the one place
every screen and the flight read the course, the grades and the logbook from. The front end's Training screens show
it ([front-end.md](front-end.md) §2.2). Each lesson's content and missions are in its phase's lesson file (§16); all eight phases have one. The training missions of §3 are
listed in no front-end section (the user, 28 Nov 2026: "The current existing train should be deleted, o/c. It
replaces them"): their files stay for the automated tests and `--mission <id>` runs.

### 13.1 The course
- `jets`: per jet's unit id (`f16d`, `f16i`, `f35i`, `f15i`, `f15c`) its home base, where its instructor flies (`back_seat`, or
  `lead`: a second jet of the same type), and the names a lesson's texts fill in: `name` (the jet's), `one` (one of it, the number agreeing in
  Hebrew: "סופה אחת", "ברק אחד") and `base_name` (its home base's), each `{"en", "he"}`.
- `phases`: the eight phases in order, each with `id`, `title` (`{"en", "he"}`) and `lessons`. A lesson has `id`,
  `title`, `line` (`{"en", "he"}`: one line on what it trains, the lesson list's), `kind` (`day` by default, `night`,
  `check`), `items` (its graded items' ids) and `emergencies` (the ones it
  teaches); its `missions` (`{jet: readable mission id}`, the mission that flies it) are in its phase's lesson file
  (§16.1). A check ride has `night: true`
  when it is flown at night (check rides 3, 5 and 8). A lesson's key is `<phase>.<lesson>` (`pattern.overhead`).
- `items`: each graded item's `label` and `standard` (§13.2); `occasion`, what a check ride's mission must give for
  the item to be graded there (none: every sortie gives it, the start-up, the take-off and the landing); `comments` (`above`, `below`, each `{"en", "he"}`) and
  `tip` (`{"en", "he"}`), the debrief's comment and "Next time" line (§16.2), written by the phase that measures the
  item.
- `emergencies`: each emergency's `label`, `at` (the moment its time counts from: `roll`, the take-off roll's start,
  or `airborne`, the lift-off), `window_s` (from, to after that moment), `jets` (the jets it is taught in; none:
  every jet) and `check` (the one phase whose check ride gives it, without a lesson: the hung store, where bombs are dropped; its bombs' items are not graded when the last bomb of its kind hangs, the recording's `hung` event). The systems lesson teaches every jet an electrical failure and a flight control fault, the F-16s a
  hydraulic failure and the flight on the EPU, the F-15I a hydraulic failure and the flight on the emergency
  generator (`emer_gen`), and every jet a trim runaway; the F-15s also a transfer pump failure, a hydraulic leak and the emergencies of flight-model.md §9.29; the F-35I, which has no EPU and no central hydraulics for its
  flight controls, a landing gear fault ([research/training.md](research/training.md) §2).

The course has 31 day lessons, 8 night lessons and 8 check rides. A jet's course is built phase by phase (a phase without its missions shows its lessons as Coming later, `front_end.gd`
`_lesson_side`); the F-16s, the F-35I and
the F-15I fly all eight, and so does the F-15C, all but low level by night and the dive bombs (§16.14). The F-15I's missions `f15i_<phase>_<lesson>` fly from Hatzerim: phases 3, 4 and 6 to 8 over the F-35I's areas from Nevatim, 33 km east (the northern Negev, the Ovda range), their points on Nevatim's
runway line moved to Hatzerim's 28L at the same distance; its loads are its own (two Python 5 on each wing pylon's
rails, AIM-120 on the conformal tanks); its systems lesson flies the F-35I's failures (the gear, a generator, the CAS) until its emergency
generator and hydraulic systems are built. A phase has a mission for each of its lessons or for none of them (`course` test `flown`). A check ride grades the items of its phase's and the
earlier phases' lessons that its own mission gives occasion for (`Course::items`, `course::occasion`). Its flight
leaves out the items only emergency lessons grade when none of their emergencies came, and grades an emergency
lesson's item when one of its emergencies came, whatever the item's occasion: the altitude held after a systems
failure, in a ride without a level leg (`Course::graded_items`). An
item's `occasion` is read from the mission's data:

| `occasion` | The mission has | Items |
|---|---|---|
| `flight` | more than one jet (`start.count`) | the formation phase's |
| `night_cards` | a night card item in `training.checklist` | the night lighting |
| `route` | a route | the steerpoints |
| `level_leg` | two steerpoints in a row at one altitude, neither low | the altitude held |
| `low_leg` | two low steerpoints in a row (`agl_ft`) | the low-level height |
| `picture` | a drone group the AWACS knows (`known`) | the AWACS check-in, the vectors |
| `tanker` | a tanker | the refuelling's |
| `air_targets` | drones or aggressor set-ups | the kills, the shots in reach |
| `engagements` | aggressor set-ups | the gun's tracking |
| `ground_targets` | ground targets | the ground-attack phase's |
| `sam_sites` | SAM sites | the threats phase's |
| a task | the task in `training.tasks` | the overhead pattern (`overhead`), the go-around (`go_around`), slow flight (`slow_flight`), the corner-speed turn (`corner_turn`), the timed route (`timed_route`), the ILS (`ils`), the countermeasures against a launch (`countermeasures`) |

A task is a manoeuvre of the check ride's plan that the rest of its data does not show: check ride 2 flies `overhead`
and `go_around`, check ride 3 `timed_route` and `ils`; no check ride flies `countermeasures`, so only lesson 8.1
grades the countermeasure time. So check ride 7 grades no tanker item, a check ride without a
flight no formation item, and a check ride by day no night lighting. A jet's `airframe` names its aircraft definition, whose `course`
figures the items are measured against (§16.6). The loader refuses an item
or emergency not in the lists, a lesson without an item (check rides excepted), a phase that does not end with its one
check ride, and a jet without a course in `missions` or `jets`. Every standard is inferred: no published IAF
standard was found (§18.7). The Hebrew names use the terms of
[research/training.md](research/training.md) §3; the phases' names are its table's.

### 13.2 The grades
A standard has `limit` and three `bands`: the limits of Above average, Average and Below average, in that order; past
the last one the item is Unsatisfactory, and an item not flown is Unsatisfactory too.

| `limit` | the flown value | what should have been flown | the gap |
|---|---|---|---|
| `max` | at most each band | the Average band | flown − that band |
| `min` | at least each band (the bands fall) | the Average band | flown − that band |
| `tol` | its distance from `target` at most each band (degrees: the shorter way round) | `target` | flown − `target` |

A jet with another limit has its own standard inside the item's (`"jets": {"f15c": {…}}`): the Baz's `max_g`, 7.2 G
for Above average (the lesson's 7 G turn as a hand holds it), 7.4 G for Average, 8 G for Below average (inferred).
Its call `home_baz` comes at 6 G, where the corner turn is graded, so a turn short of 7 G does not hold up the calls.

The goals of today's missions (§4) are graded by the same rule, their standard taken from the goal: a tolerance gives
half of it for Above average, the tolerance for Average and twice it for Below average; an upper limit gives half of
it for Above average and itself for Average; the lift-off speed is graded within 5, 10 and any kt of the reference; a
count (tower calls, kills, card items) at least its target is Above average, fewer is Below average. A goal met is at
least Average, a goal off its mark at most Below average, a failed goal Unsatisfactory; the runway, a name, is Above
average when met (inferred).

The lesson's grade (§18.2.4): Unsatisfactory when the flight failed (§3.0, a fail
rule) or an item is Unsatisfactory; Marginal when an item is Below average; else Pass. Marginal counts as passed.

### 13.3 The logbook
`pilot_log::course_logbook` (`IafPilotLog.course_logbook(db, pilot, jet)`, [storage.md](storage.md) §5) reads the
pilot's sorties in the jet whose record names a `lesson`, oldest first, and answers per phase `id`, `passed` (lessons
passed), `lessons`, `next` (its first lesson not passed, or null) and `results`: per lesson its `key`, `best` (the best
attempt's grade, the latest of equals; null before the first), that attempt's `date` and `attempts`. The course's
`next` is its first lesson not passed in course order. Every lesson stays open to fly; `next` only names it.

### 13.4 The check ride's emergency
From check ride 2 on, a check ride gives one emergency already taught, at a random time
(§18.2.5): `Course::check_ride_emergency(jet, key, seed)` (`IafTraining.check_ride_emergency(jet, lesson, seed)`)
picks one of the emergencies the lessons of this phase and the earlier ones teach in that jet, and a time inside its window after
its moment, from `seed` (the same seed, the same pick). It answers the emergency, its moment and the time after it;
none for check ride 1 or a lesson that is no check ride. The failure itself is §15's.

### 13.5 The calls and checks
`IafTraining.course(jet)` answers the jet's course for the screens (each lesson's `key`, `kind`, `night`, `title`,
`mission`, its graded items with their `label` and `standard`, and its emergencies); null for a jet without one.
`cargo test -p iaf-tools --lib course` checks the course against the plan (8 phases; 31, 8 and 8 lessons; the night
check rides), the check rides' items, the grades of each `limit`, the lesson's grade, the logbook and the emergency's
pick; `training::tests` the goals' grades, gaps and the lesson grade of the sample take-off, and the faults' places;
`pilot_log::tests::course_logbook_of_the_jet` the logbook from the database. `modern-iaf/tests/test_training_grades.gd`
flies ramon_startup, ends it through `sim_flight.gd`'s score and store, and checks the stored record and the calls.

## 14. The instructor flies
The course's one demonstration (§18.2.3, §4): the instructor flies the overhead
pattern and the landing. In the F-16s lesson 2.2's "My controls" call starts it (§17.3); the other hooks in
`modern-iaf/flight/instructor.gd` are for development and tests.

**The pattern** (`iaf_flight::autopilot::OVERHEAD`, set on a jet's autopilot by `IafFlight.ap_set_overhead`): the
landing waypoint is the pattern's initial point (`ap_overhead_initial`), and the landing flies the overhead in place of
the 1998 game's circuit, at the base nearest the waypoint and on the runway the tower uses, on that runway end's
circuit side (§14.1). The steps keep the circuit's numbers (`ap_landing_step`):

| Step | Leg | Figures |
|------|-----|---------|
| 0–3 | the initial: onto the centreline, the pattern's height, the run to the break point | from 5 NM out, 1,500 ft above the field, 300 kt (inferred); a jet more than 3 km from the initial flies to it first |
| 4 | the break: a level turn of 180° onto the downwind, throttle back | starts 300 m past the lineup, over the touchdown zone (the F-35A's rule) |
| 5–7 | the downwind, descending to the perch abeam the roll-out; the gear and flaps down on entering step 7, once below 300 kt | 1 NM abeam the runway on the circuit's side, wider for a heavy jet (below); the perch 800 ft above the field (inferred) |
| 11 | the base turn: a descending turn of 180° onto the final | rolls out 1 NM out at 300 ft (the F-35A's rule), farther out on the same 3° path behind a wider downwind |
| 13, 14 | the final and the landing roll | the 6-DoF's real final ([flight-model.md](flight-model.md) §9.6) |

The turns fly the circle through the jet that meets the line of the next leg, at most 60° of bank onto the initial's
line, 80° in the break and 60° in the base turn, on a runway of any heading. The level turns fly back to their line's
height over 10 s of flight and never below 150 m over the ground ahead (the original circuit's floor): at 420 kt and
idle an 80° turn onto the initial's line sank at up to 40 m/s. The base turn descends toward the final's aim point by way of the
roll-out point, so it rolls out descending on about the 3° path; the final flies the circuit's path law (the g that
closes the path's error over 5 s) and its flare flies to the runway's height, not the ground under the jet. The final's
3° path aims 100 m down the runway past the lineup (`OVERHEAD_AIM_M`, inferred), so the flare's float puts every load
inside the course's `touchdown_distance` Above (0–300 m past the runway's start, the lineup): aimed at the lineup, the Barak with its
bombs touched Ramat David's ground 2 m above the runway 10 m short of it, a crash on the rough ground (2026-12-01). With the
original pitch law the 1 NM final's sink swung ±2 m/s up to the flare, and over Ramat David's rising ground short of
the runway a Barak with two full tanks touched at 4.9 m/s (2026-12-01). Tried and dropped then (the laden Barak over Ramat David's
ground): the flare's sum kept from going negative or from learning against the sink's error (3.7–3.8 m/s), the
final's power held into the flare (4–9.6 m/s), a sink-rate term in the final's path law (up to 11 m/s), and the base
turn descending at least at 3° (the laden Sufa's test landing at 4.5 m/s). In a turn the jet flies no slower than its final's speed (13° α;
before the gear the circuit's 11° α) at the load factor of the circle it flies, at most a 40° bank's. The base turn's
speed law keeps that speed, not the circuit's 11° α the other gear-down legs keep, and the final's speed law starts
from the turn's summed error, so the final begins on speed and flies the jet's on-speed angle of attack. The downwind
is twice the radius of a 40° bank at the jet's speed of 11° α level, at least 1 NM (the Baz 2.8 km, and its final dives at most 1.2° steeper than the path: off 1 NM the light jet met its final high and touched at 3.6 m/s): a Sufa with full fuel and 2 t of stores flies it 2.6 km out (inferred). Tried and dropped (28 November 2026): the
1 NM downwind and a perch at 1,500 ft for every jet; the laden Sufa sank into the ground in the base turn at the
11° α speed, and at a higher speed overshot the final by 4.7 km. The pattern's sources are the manuals' landing sections
(`modern-iaf/manuals/text/en/f16/ch2/landing.typ`, `f35i/ch2/landing.typ`).

### 14.1 The circuit's side

Each runway end has its traffic circuit's side in the airbase data (`data/circuits.json`, "left" or "right",
[data-formats.md](data-formats.md) §10a), compiled into iaf.ibx as `PatternSide` / `PatternSideOpposite` (§12). One
path reads it: `iaf_flight::airbase::Airbase::pattern_right` turns the landing's points (the 1998 circuit and the
overhead) across the runway's axis in LandingCL (`autopilot.rs` `Landing::new`), for the player's autopilot, the
instructor's demonstration and the AI; a runway the tower turns into the wind takes the other end's side
(`Airbase::reversed`). The grading's downwind and final turn (`calls.rs` `Test::Downwind`, `Test::FinalTurn`) count
only on that side. A lesson text's `{turn}` and `{circuit}` are the side's words (`calls::pattern_words`: "left" /
"left-hand", "שמאלה" / "שמאלית"), filled in by the briefing and the notebook (`IafBriefing.pattern_words`), and a
diagram's top view is mirrored on a right-hand end.

| Base | Circuit | Source |
|------|---------|--------|
| Ramat David | left-hand on every runway end | inferred: the ICAO default, turns to the left unless told otherwise[^icao-a2]; no source names its circuit |
| Ramon | left-hand on every runway end | inferred, as Ramat David |
| Nevatim | south of the runways: left-hand on 25, 26L and 26R, right-hand on 07, 08L and 08R | the IAF's Nevatim chart ("southern circuit only")[^nv-chart]; inferred: the chart's circling rule applied to the overhead and the circuit |
| Tel Nof, Hatzerim (the alternates) | left-hand on every runway end | inferred, as Ramat David |

The lessons fly the three home bases' take-off ends (Ramat David 27, Ramon 25R, Nevatim 26L) in a calm wind, so every
lesson's circuit is left-hand; Nevatim's 08 ends, flown with a wind from the east, are right-hand.

**The F-16s: "My controls"** (`demo`): the player's autopilot flies the player's jet through the pattern
([../../docs/autopilot.md](../../docs/autopilot.md) §2.3). The stick and the throttle in the 3D cockpit move with the
autopilot's commands. On the runway, stopped, the autopilot lets go; or the player takes the stick past the
autopilot's break-out. Then "Your controls", and the route is the mission's again.

**The F-35I: a second F-35I** (`chase`, `lead`): the instructor's jet (`ai_flights.gd spawn`, unit `f35i`) starts
400 m ahead and 100 m left of the player's, at the player's speed. `chase` puts it in the player's flight as Kidon 1-2
(`ai_flights.gd join_flight`: its slot, the radio commands, the landing sequence). `lead` takes it out of the flight
(`leave_flight`) and it flies the pattern to its landing and its shelter, "Follow me"; the player flies behind it.

**The lines** are subtitles, in the screen's language; a line the lesson's calls say with the voice (§17:
"My controls") shows once, with its call:

| Id | English | Hebrew |
|----|---------|--------|
| `my_controls` | My controls. | אני לוקחת. |
| `your_controls` | Your controls. | קח את המטוס. (to a woman pilot: קחי את המטוס.) |
| `follow_me` | Follow me. | אחריי. |

The hand-over's Hebrew is the instructor's calls' (§17.3): an IAF instructor taking the controls says "אני לוקח" (in the
instructor's voice, a woman's, "אני לוקחת")[^pereg-a4-he]; "קח את המטוס" for the hand-back is inferred.

**Checks.** `crates/iaf-flight/tests/fm.rs overhead_pattern_on_the_sixdof`: the Barak at Ramat David and the Sufa at
Ramon on the player's autopilot (the Sufa also with full fuel and 2 t of stores), the Adir at Nevatim on the AI's (at
half and at full fuel), from 12 km out on the centreline. Each flies the steps in order, breaks over the touchdown
zone, lowers the gear under 300 kt, flies the downwind to the left (the three bases' take-off ends are left-hand), rolls out on final 1.5–2.5 km out at 100–155 m,
and lands at 1.0–2.4 m/s of sink, stopping on the runway. `overhead_pattern_laden_over_hills`: the Barak with two full
tanks at Ramat David over a hill under the base turn, the ground 2 m above the runway at its threshold and rising to
12 m short of it, and hills to the north, at the game's ×4 time, clean, with 850 kg and with 2 t of stores, joined on
the centreline, abeam the initial at 443 kt and 35 km north of it; it lands at 1.0–2.2 m/s, 115–275 m past the
lineup, and its initial's turn holds its height within 35 m and 150 m over the ground.
`modern-iaf/tests/test_instructor_demo.gd` (the Sufa's demonstration: the lines, the steps in order, the stick and the
throttle moving, stopped on the runway) and `test_instructor_lead.gd` (the Adir's chase within 400 m after 60 s, then
the lead's steps and its landing at Nevatim).


## 15. Failures a lesson starts

A mission, a check ride's pick (§18.2.5) or a dev hook starts a real emergency of the
jet in flight or on the take-off roll. The failure shows as the real jet shows it, and the pilot recovers by the real
checklist's steps, which the notebook's EMERGENCY tab holds (§11). Game logic: `crates/iaf-flight/src/sixdof/failures.rs`
(`Failures`, `Failure::allowed`); the 6-DoF applies the effects (`sixdof/flight.rs`, `start.rs` `gens_failed`,
`fcs.rs` `standby_gains`). They are not the game's systems damage ([damage.md](../../docs/damage.md) §5.2, a hit's
random pick), which stays as it is; the cockpit shows both.

**Where a failure is set.**

- A mission's readable file: `"failures": [{"id": "engine_fire", "on": "takeoff_roll", "value": 100}]`. `on` is
  `time` (`value` s of flight time; the default), `takeoff_roll` (`value` kt of ground speed), `takeoff_roll_s`
  (`value` s after the roll began, at 40 kt of ground speed, inferred), `airborne` (`value` s after lift-off) or
  `engine_start` (`value` s after an engine first runs on the ground). A
  take-off roll's failure not come by the lift-off is dropped, so it never comes on a landing roll. `iaf-sim missions` refuses an unknown failure, an unknown `on` and a failure the mission's jet does
  not have ([data-formats.md](data-formats.md) §5); `sim_flight.gd` plans them on the flight (`IafFlight.plan_failure`).
- A check ride's pick (§13.4, `IafTraining.check_ride_emergency`): `IafFlight.plan_course_emergency(id, at, after_s,
  seed)` takes its answer through `failures::from_course`: `engine_fire_roll` and `engine_fire` the fire (on the roll
  `after_s` into it, in the air after lift-off), `flameout`, `hydraulic` system A or B and `epu` (the F-15I's
  `emer_gen`) both generators with or without the emergency power's automatic start (`seed` picks), `electrical` the main generator, `flight_controls` the standby
  gains, `cas` (the F-15s) a CAS axis or a ratio (`seed` picks), `start_fault` one of the six start faults (`at` "start": from the cold jet), `air_data` the computer or the probes, `gear_fault` the gear fault, `trim_runaway` and `xfer_pump` their own failures, `hydraulic_leak` a leak in one of
  PC1 A or B, PC2 A or B or UTL B (`seed` picks), the F-15s' own emergencies (`amad_fire` to `split_flap`) one of
  their failures or sides (`seed` picks), `gear_unsafe` the left or right leg's light, `ab_blowout` a blow-out that lights again or not, `hung_store` a store the jettison frees or not,
  and `engine_fire_start`, `amad_fire_start` and `cooling_start` that failure at `engine_start` (the fire in every jet, the other two in the F-15s). `sim_flight.gd` `_check_ride_emergency` calls it at a check ride's start and
  plans the answer with the mission's own failures.
- The dev hook: `sim_flight.gd` `start_failure(id)` starts it at once (`IafFlight.start_failure`).

The one rule for all three is `Failure::allowed`, on the jet's `jets::Systems`: the F-35I has no EPU and no F-16
hydraulic systems (its surfaces move on their own electric actuators), so `hyd_a`, `hyd_b`, `gen_both` and `gen_epu`
are refused for it (`no_hydraulic_systems`, `no_epu`). The F-15s have a CAS in place of the FLCS: `standby_gains` is refused for
them (`no_standby_gains`), the CAS's and the ratios' failures for every other jet (`no_cas`). They have the others, each in their own terms (TO 1F-15E-1
section III[^raam-to]; the table's F-15I rows and flight-model.md §9.25): system A is PC1, system B the utility
system's circuit A, the main generator its left generator, the EPU its emergency generator.

**At its start** the jet lights MASTER CAUTION and the voice says "Warning" for a failure that lights a red warning
light (the fire, the flameout, the F-16s' hydraulics, the standby gains) and "Caution" for the generators, the
F-15s' hydraulics and their flight controls (`Failure::warning`);
the recording gets a `failure` event with its id, and a `failure_over` event when the pilot's steps end it (a bomb that hangs adds `hung`: its `weapon` and how many of them are `left` to release), which the
checklist's score reads. A failure without a sign of its own when it comes (the oil, tank 1's pump, a leg, the anti-skid, a start fault, the blocked probes:
`Failure::quiet`) is recorded silently; its light or gauge shows it later.

| failure (`id`) | the jets | what the pilot sees | what it does in the sim | the recovery the sim answers to | source |
|---|---|---|---|---|---|
| engine fire (`engine_fire`) | all | ENG FIRE and OVERHEAT lit, FIRE on the fault list (the F-35I: ENG FIRE on its light and the ICAWS) | the engine keeps running; kept above minimum thrust for 60 s the fire burns through hydraulic system A, at 120 s the engine fails for good (ENG FAIL) | the throttle at minimum practical (a quarter of its travel or less) or OFF for 15 s puts it out; one that began below 40 kt on the ground (`engine_fire_start`) only the throttle at OFF for 15 s or the F-15s' extinguisher; FIRE & OHEAT DETECT tests the detector; on the take-off roll the abort, then the throttle and MASTER FUEL to OFF | the procedure: T.O. GR1F-16CJ-1 p. 3-61[^haf3]; the times and the quarter: inferred |
| flameout (`flameout`) | all | the RPM runs down, ENGINE lit, below 52 % MAIN GEN and STBY GEN; the F-16s' EPU starts by itself, the F-35I's IPP holds the displays | the engine stops as on an empty tank (§7.2) | the air start of §7.2: the throttle to OFF and up again with the engine windmilling at 12 % or more, the JFS below 20,000 ft and 400 kt | pp. 3-79, 3-80[^haf3] |
| flameout (`flameout`) | the F-15I | the right engine's RPM and FTIT run down on the engine monitor; the left engine and generator carry the jet, the displays stay | the right engine stops (the left keeps running); the emergency generator comes on | its own throttle to OFF (keys.json record 301), then to mid-range (record 299) as the RPM unwinds, by 30 % and with the FTIT below 800 °C, windmilling at 12 % or more; lit, back to IDLE (record 299) for the landing on the left; the JFS below 20,000 ft and 400 kt; else the single-engine landing at the on-speed AOA, the power kept on until just before touchdown | pp. 3-14, 3-30[^raam-to]; mid-range as halfway from IDLE to MIL: inferred |
| hydraulic system A (`hyd_a`) | the F-16s | HYD/OIL PRESS, HYD PRESS A at zero, ISA ALL FAIL on the fault list, FLCS FAULT | the speed brakes stay where they are; the flight controls fly on B | land as soon as practical, straight in | p. 3-123[^haf3] |
| PC1 (`hyd_a`) | the F-15I | PC1's gauge at zero | none: the flight controls fly on PC2 and the utility system; the speed brake works (it is on the utility system) | none ("a failure of a single hydraulic system is not considered a critical item"); land as soon as practical | p. 3-32[^raam-to] |
| hydraulic system B (`hyd_b`) | the F-16s | HYD/OIL PRESS, HYD PRESS B at zero, ISA ALL FAIL, FLCS FAULT | the gear handle no longer moves the gear; no nose wheel steering (the nose wheel casters, inferred); the brakes on the accumulators, 75 s of braking | ALT GEAR pulled lowers the gear (`IafFlight.set_alt_gear`); one steady brake application | p. 3-123[^haf3] |
| UTL A (`hyd_b`) | the F-15I | MASTER CAUTION and the voice's "Caution"; the UTL A caution's light is the caution lights' work (twin.rs `rls_off`) | the gear handle no longer moves the gear; the speed brake closes by air pressure (p. 3-26); no brakes, no holding brake (inferred) and the nose wheel castering until the emergency brake/steering handle is pulled | the emergency gear handle lowers the gear (its RESET leaves it down); after the nose wheel is down, the emergency brake/steering handle (`f15:emer_brake`): the brakes and steering on the JFS accumulator, kept charged by UTL B | p. 3-32, section I "Emergency brake system"[^raam-to] |
| main generator (`gen_main`) | all | MAIN GEN and ELEC SYS (the F-35I: ELEC FAIL on the ICAWS), GEN MAIN FAIL | the F-16s: the standby generator carries the jet; the F-35I (one starter/generator): its IPP holds the displays in the air | ELEC CAUTION RESET (the generator stays failed), land as soon as practical | pp. 3-43, 3-44[^haf3]; the F-35I's: inferred |
| left generator (`gen_main`) | the F-15I | the L GEN and EMER BST ON lights on the caution lights panel, MASTER CAUTION | the right generator carries the jet; the emergency generator comes on in AUTO | the GEN switch cycled: it comes back once its fault is over (30 s, inferred), else OFF; land as soon as practical | p. 3-23, "Generator failure"[^raam-to]; which side fails is inferred |
| main and standby generators (`gen_both`) | the F-16s | MAIN GEN, STBY GEN, ELEC SYS; EPU run and AIR | the generators off line: the displays drop, the EPU starts by itself and brings them back while its hydrazine lasts (§7.2) | check EPU run, land as soon as possible | p. 3-44[^haf3] |
| both generators (`gen_both`) | the F-15I | the displays stay up; the L GEN, R GEN and EMER BST ON lights on the caution lights panel, MASTER CAUTION | the emergency generator holds the essential buses and the displays (§7.2) | the displays checked on, the GEN switches cycled; land as soon as possible | p. 3-23, "Double generator failure"[^raam-to] |
| the generators and the EPU's automatic start (`gen_epu`) | the F-16s | as `gen_both`, EPU run and AIR dark, the displays dark | the EPU gets no automatic start | EPU switch to ON: it runs and the displays come back | p. 3-44 ("manually turning the EPU on may correct this failure")[^haf3] |
| both generators and the emergency generator's automatic start (`gen_epu`) | the F-15I | the displays and the caution lights dark (no bus powers them) | the emergency generator does not come on in AUTO | EMER GEN through ISOLATE to MAN: it comes on and the displays come back | p. 3-23, step 1[^raam-to] |
| gear fault (`gear_fault`) | all (the course gives it the F-35I and the F-15s) | GEAR FAIL on the ICAWS (the F-16s' fault list), the gear handle's light with the handle moved | the gear stays where it is, down or up (a check ride's comes on the take-off roll, the gear down: there is no landing with it up); down past its speed limit it is damaged as any gear (§9.20 of flight-model.md) | stay below 300 kt with the gear down, hold, then a planned full-stop landing straight in | the F-35A at Eielson, 28 January 2025: the gear did not retract after take-off, and the board's lesson is the planned full-stop landing[^aviationist-2025]; the steps' wording and the 300 kt (the gear limit, flight-model.md §9.20) inferred |
| trim runaway (`trim_runaway`) | all | none | the roll trim runs to its stop; the trim switch no longer moves it | hold the stick against it and land | the sim's own |
| transfer pump (`xfer_pump`) | F-15I | TRANSFER PUMP | the left wing tank feeds by gravity alone | watch the fuel, land | TO 1F-15E-1 section III; which tank: inferred |
| hydraulic leak (`leak_pc1_a` … `leak_utl_b`) | F-15I | the circuit's caution light (PC1 A / B, PC2 A / B, UTL B) | the reservoir level sensing shuts the circuit; a B circuit's leak shuts A first for 5 s | no action; land | TO 1F-15E-1 p. 1-20[^raam-to]; the 5 s inferred |
| CAS axis (`cas_pitch`, `cas_roll`, `cas_yaw`) | the F-15s | CAS PITCH, CAS ROLL or CAS YAW and FLT CONTR, MASTER CAUTION; with the yaw axis LAT STK LMT (the Ra'am) | the axis drops off line, pitch or yaw with roll (flight-model.md §9.26) | slow below 250 kt; the axis' CAS switch OFF, then ON (the RESET), roll last: it holds once the fault is over (30 s, inferred), the Baz's once only; land straight in | pp. 1-28A, 1-29, 3-24, 3-25[^raam-to]; TO 1F-15A-1 p. 3-25 |
| pitch or roll ratio (`pitch_ratio`, `roll_ratio`) | the F-15s | PITCH RATIO or ROLL RATIO and FLT CONTR; the pitch ratio indicator at 0.2 (inferred) | felt with that axis' CAS off: a heavy stick | slow below 250 kt; the ratio's switch to EMERG, the indicator at 0.3 to 0.5; with the pitch CAS off too a flat approach at 18 units | pp. 3-9, 3-24[^raam-to] |
| gearbox fire (`amad_fire`, `amad_fire_gen`) | the F-15s | AMAD FIRE and its voice call | flight-model.md §9.29 for this row and those below | both throttles back; the AMAD FIRE light pressed, FIRE EXT to DISCHARGE (a drag up, or X), EMER GEN at MAN, L GEN at OFF | p. 3-19[^raam-to]; TO 1F-15A-1 p. 3-17 |
| burn-through (`burn_through_r`, `burn_through_l`) | the F-15I | R or L BURN THRU and its voice call | the engine fails in afterburner | the throttle at MIL or below, then IDLE: out within 30 s | p. 3-19[^raam-to] |
| oil pressure (`oil_r`, `oil_l`) | the F-15s | the gauge falls, then R or L OIL PRESS | the engine seizes at high power | IDLE; below 8 psi OFF | p. 3-20B[^raam-to]; TO 1F-15A-1 p. 3-19 |
| overtemperature (`overtemp_r`, `overtemp_l`) | the F-15s | the FTIT over its limit, the voice call | the engine fails | 80 % RPM or less (the F-15C: IDLE) | p. 3-12[^raam-to]; TO 1F-15A-1 p. 3-11 |
| compressor stall, stagnation (`stall_r`, `stall_l`, `stagnation_r`, `stagnation_l`) | the F-15s | bangs, no thrust; then the RPM low and the FTIT rising | the engine fails | the throttle chopped to IDLE; stagnated: OFF, then the air start | pp. 3-11, 3-12[^raam-to]; TO 1F-15A-1 p. 3-11 |
| bleed air (`bleed_air_r`, `bleed_air_l`), cooling (`cooling`) | the F-15s | R or L BLEED AIR; ECS | the leak spreads; the radar overheats | AIR SOURCE at the opposite engine, both lights OFF; ram air at 250 to 450 kt; on the ground (`cooling_start`) one engine shut down, or the only one at 73 % RPM: 2 min later the ground crew has restored the cooling (ours, inferred) | p. 3-20A[^raam-to]; TO 1F-15A-1 p. 3-19 |
| boost pumps (`boost_pump_r`, `boost_pump_l`, `boost_pumps`), tank 1's pump (`tank1_pump`) | the F-15s | R or L BST PUMP with EMER BST ON, BST SYS MAL with none left; XFER PUMP | no afterburner, a flameout at low power with none left; a slow tank | below 30,000 ft, high power, land | p. 3-20C[^raam-to]; TO 1F-15A-1 p. 3-20 |
| one leg up (`leg_nose`, `leg_left`, `leg_right`) | the F-15s | that leg's light dark, the handle's light on with the gear down | the leg stays up | the emergency handle below 200 kt, or the handle cycled and g pulled; else the landing on two legs | pp. 3-32 to 3-36[^raam-to]; TO 1F-15A-1 p. 3-32 |
| afterburner blow-out (`ab_blowout`, `ab_no_relight`) | all | the thrust falls to military, the nozzle closes, no light | the control tries again every 4 s with the throttle above MIL: `ab_blowout` lights on the second try, `ab_no_relight` on none of the three | the throttle to MIL or below, then forward | p. 3-8[^raam-to]; the other jets inferred from it |
| hung store (`hung_store`, `hung_store_stuck`) | all | the first bomb released stays on: HUNG in its count's place on the F-15s' ARMT format and the F-35I's SMS, HUNG STORE on the F-16s' SMS; the jet heavy on that side | the next release takes the rack's next store or another station | MASTER ARM at SAFE; the jettison frees `hung_store`; `hung_store_stuck` stays, and the jet lands with it | HUNG: p. 1-146[^raam-to]; HUNG STORE: [real-mfd.md](../../docs/real-mfd.md); the steps inferred (the delivery manuals are not public) |
| a leg that shows unsafe (`gear_unsafe_l`, `gear_unsafe_r`) | the F-15s | that main leg's green light dark, the handle's light and tone on, the leg down | none | 2 g in the air with the gear down; or a normal landing with ANTI-SKID at PULSER or OFF | p. 3-32[^raam-to] |
| anti-skid (`anti_skid`), utility pressure (`utility`) | the F-15s | ANTI-SKID with the gear down; UTL A and UTL B, later JFS LOW | the brakes at PULSER's; the brakes on the accumulator | PULSER; the emergency brake/steering handle and one steady application | pp. 3-31, 3-32[^raam-to]; TO 1F-15A-1 pp. 3-29, 3-30 |
| split flap (`split_flap`) | the F-15s | a roll as the flaps move | one flap stays up | the flaps up; the stick against the roll | p. 3-31[^raam-to]; TO 1F-15A-1 p. 3-28 |
| start faults (`jfs_no_start`, `jfs_ready`, `jfs_engage`, `no_light`, `hung_start`, `hot_start`) | the F-15s | nothing until the start: no JFS, READY dark, no RPM, no light-off, the RPM hung at 40 %, the FTIT through 580 °C | the engine does not start; the hot start left alone destroys it | the start's steps again after the TO's wait (flight-model.md §9.29) | pp. 3-2A to 3-4[^raam-to]; TO 1F-15A-1 pp. 3-2 to 3-4 |
| central computer (`central_computer`) | the F-15s | the HUD and the displays in their backup formats | no AIM-120, no menus on the displays | CC RESET after 30 s (the Baz: the test panel's button, inferred) | pp. 3-28 to 3-28B[^raam-to]; TO 1F-15A-1 p. 3-28 |
| attitude (`attitude`) | the F-15s | ATTITUDE, an X on the ADI format, no velocity vector | the attitude hold lets go, the present position goes on with the air data | the AHRS and the standby attitude indicator | p. 3-27[^raam-to]; TO 1F-15A-1 pp. 3-26, 3-27 |
| air data (`air_data`, `pitot`) | the F-15s | the main instruments still with the gear's light and tone; or, with the probes blocked, every airspeed wrong | the HUD keeps the ladder and the heading (`air_data`) | the standby instruments; with the probes blocked, attitude and power | pp. 3-26, 3-27[^raam-to]; the probes the sim's own |
| air inlet (`inlet_l`, `inlet_r`) | the F-15s | L or R INLET (the Ra'am's with ENGINE) | less thrust above Mach 1.0; a stall with the throttle under MIL there | the INLET RAMP switch at EMERG, below Mach 1.0 | p. 3-17[^raam-to]; TO 1F-15A-1 p. 3-14 |
| smoke (`smoke_oil`, `smoke_electrical`) | all | a haze that fills the cockpit | the view gone, then the crew | the F-15s: 100 % oxygen, the emergency vent or the canopy jettisoned; the F-16s: 100 % and EMER, AIR SOURCE at RAM or the canopy; the F-35I: CABIN PRESS at DUMP (flight-model.md §9.29) | p. 3-19[^raam-to]; TO 1F-15A-1 p. 3-18; T.O. GR1F-16CJ-1 p. 3-131[^haf3]; the F-35I's: inferred |
| standby gains (`standby_gains`) | the F-16s, the F-35I | STBY GAINS and the FLCS light, STBY GAIN and FLCS ADC FAIL on the fault list, FLCS FAULT (the F-35I: FCS DEGD) | the flight controls take fixed gains, those of sea level at 600 kt with the gear handle up and 230 kt with it down, the leading-edge flaps at 0° and 15° | 1 g, AOA 12° or less, 240 to 650 kt with the gear up, FLCS RESET, land as soon as practical | p. 3-108[^haf3]; the F-35I's: inferred |

Not modelled: a reset that brings a generator back or leaves the standby gains (ELEC CAUTION RESET and FLCS RESET
are taken and do not clear the failure; the manual allows that a reset may work, p. 3-108, p. 3-44), a dual hydraulic
failure, the nozzle fire, the fire's smoke. With system B lost the parking brake holds without using the accumulators
("use of the parking brake is preferred since brake/JFS accumulator fluid is not depleted", section I, the wheel brake system).
Tests: `failures.rs` (unit), `crates/iaf-flight/tests/sixdof.rs` `failures::*` (each failure flown and recovered),
`iaf-tools` `lesson_failures_are_checked` and `course_emergencies_are_flight_failures`, `modern-iaf/tests/test_failures.gd` (one case per failure, by the dev hook,
on the Barak and the Adir).

## 16. A lesson's content

Every lesson of the course (§18.3) is made of two kinds of data: one mission file
per jet, and the lesson's content in its phase's lesson file. `crates/iaf-tools/src/course.rs` reads the lesson files
with `course.json` and checks them; `IafTraining.course(jet)` gives each lesson its content for that jet.

| What | Where | Holds |
|------|-------|-------|
| the course | `data/training/course.json` | the phases, the lessons, the graded items and their standards, the emergencies (§13) |
| the lesson's content | `data/training/lessons/<phase id>.json` | per lesson: `missions`, `briefing`, `lesson_tab`, `calls` (§16.1) |
| the mission | `data/missions/<jet>_<phase id>_<lesson id>.json` | the jet's start, time, weather, flights, targets and the pass rules (§16.2) |

A phase's file is named in `course.rs` `LESSONS` and in the stamps' sources (`crates/iaf-setup/build.rs` `SOURCES`,
`stamp.rs`). Every phase has its own file, so the phases are built in parallel without touching each other's data.

### 16.1 The lesson file

```json
{"about": "…", "lessons": {"cockpit": {
  "missions": {"f16d": "f16d_ground_cockpit", "f16i": "f16i_ground_cockpit", "f35i": "f35i_ground_cockpit"},
  "briefing": {"mission": [P], "target": [P], "enemy": [P], "our_forces": [P], "weather_area": [P],
               "execution": [P], "coordination": [P], "signal": [P]},
  "lesson_tab": [{"en", "he", "wait"?, "jets"?, "diagram"?}],
  "calls": [{"id", "when": [test], "new"?, "before"?: test, "startup"?, "jets"?, "lines": [{"en", "he"}]}]
}}, "diagrams": {"overhead": D}}
```

- **`P`, a paragraph:** `{"en", "he", "jets"?}`. `jets` lists the jets it is for; without it, every jet. One list
  can hold the F-16s' paragraph and the F-35I's side by side. An Execution paragraph may also have `at` (the
  briefing map's pin from it on: `start`, `hold`, `lineup`), `switches` (start-up step ids whose switch pictures
  follow it) and `diagram` (a diagram's id, the drawing of a manoeuvre: §18.2.2).
- **`briefing`:** the eight sections of §18.2.2 in their order, each at least one
  paragraph for every jet. The screen adds the lesson's graded items with their standards under Execution from the
  course (§13), so the file does not repeat them. A check ride's briefing says that an emergency may come, not which.
- **`lesson_tab`:** the notebook's Lesson tab, the steps in order in the notebook's step shape (`wait`: the state to
  wait for, `{"en", "he"}`), with a `diagram` beside a step that has one.
- **`diagrams`:** the file's drawings of its manoeuvres by id (§16.5), shared by its lessons; an Execution paragraph's
  or a notebook step's `diagram` names one. `IafTraining.course` gives each lesson the diagrams it names.
- **`calls`:** the instructor's calls in order (§18.2.3): a call fires when the
  call before it has fired and every test of its `when` holds; with `new` its tests must first fail after the call
  before it; `startup` leaves it out once the pilot has passed phase 1; with `before` (a test) it stands outside
  the order and is said each time its tests come to hold, until that test has held; `jets` as a paragraph's. Its `lines` are
  said one after the other, by the intercom in the F-16s and the F-15I and the radio in the F-35I. A check ride has no calls.
- **Texts** take `{jet}`, `{one}` and `{base}`, which `IafTraining.course` and the mission compiler fill in with the jet's
  `name` and its `base_name` (§13.1) in each language; `{runway}` (the runway in use) and `{key:<record>}` /
  `{key:<record>:<pick>}` (a key as bound, with the radio menu's number), which the briefing page fills in; a call's
  lines `{rwy}` (the runway, spoken). Hebrew follows `modern-iaf/manuals/text/he/terms.yaml` and the checklist cards'
  own step names, and is written from the meaning in a briefing's terse style ("סופה אחת, רמון, יום.");
  the Target opens "בסיום התרגול הזה תדעו…" with the infinitives and the standard at its end.

The loader refuses a section missing or unknown, a paragraph without both languages, a `jets` naming no jet of the
course, an Execution `at` or switch it does not know, a call id twice, a test it does not know (§16.3), a call in a
check ride, and a lesson file naming a lesson its phase does not have.

### 16.2 The lesson's mission

A lesson's mission is a mission file ([data-formats.md](data-formats.md) §5) with:

- `id` `<jet>_<phase id>_<lesson id>` and `menu_id` 3000 + 100 × phase + 10 × lesson + jet (F-16D 1, F-16I 2,
  F-35I 3, F-15I 4, F-15C 5): lesson 1.1 in the Sufa is 3112;
- `lesson`, the lesson's key (`ground.cockpit`): the briefing comes from the lesson file, so the mission has no
  `briefing` of its own. The compiler writes the jet's sections into the compiled file's `sim.briefing` (`lesson`,
  `sections`), with the Target's first paragraph as `purpose` and the Execution as `how` for the briefing page; it
  refuses a mission whose lesson does not name it for its jet;
- `category` `training`, `start` at the jet's home base (§13.1), `time` (a night lesson and the night check rides
  after dark), `wind_kt`, `wind_from`, and whatever the lesson flies with: `flights` (wingmen, aggressors, the
  tanker), `drones`, `targets`, `sam_sites`, `route`, `loadout`. The basic lessons, phases 1 and 2 (the start-up,
  the taxi and the circuit), fly a clean jet: `loadout` `{}` with `fixed_loadout`, so no stores and no external tanks
  hang on any station, whatever load the pilot stored (the user, 3 Dec 2026: "also in basic lesson - no ammo";
  `loadout` test `the_basic_lessons_fly_a_clean_jet`). No lesson of the two phases has a fuel plan that needs a tank
  (inferred). The gun's rounds, the chaff and the flares stay the unit record's;
- `training.kind` `lesson` and its rules: `end` (tests, §16.3: the lesson ends once each has failed at least once
  since the start and all hold at once), `clearances` (§3.3), `calls` (the radio calls it asks for, the
  `tower_calls` item's count), `checklist` (the card items it asks for, the `checklist_items` item's count), and
  `time_budget_s`, `end_hold_s`, `goals` as every mission's; a check ride's `tasks` (§13.1). A check ride's emergency
  comes from §13.4, its mission is built into the library (`course.rs` `CHECK_MISSIONS`) for the screens' items. A new check ride's
  mission is added there and to the stamps' sources (`crates/iaf-setup` `build.rs`, `stamp.rs`); the loader refuses a
  check ride whose mission is missing.

**The flight.** `sim_flight.gd` scores a lesson every 3 s from its start (`IafTraining.score`,
`training::lesson`): it passes when its end came within `time_budget_s`, nothing failed (§3.0) and no item is
Unsatisfactory; an end with an item Unsatisfactory fails it at once (`item_unsat`): the flight flies on
`end_hold_s`, then the debrief. Before its end it goes on (`lesson_not_done`) until the budget. The scorer reads the end from the recording (`training::end_at`); the
recorder's version 2 has the `power` column for `power_off` (0 none, 1 the battery, 2 the displays up). The record's
`graded` holds each of the lesson's course items (§13: a check ride's those its mission gives occasion for, but an emergency lesson's when none of its emergencies came: `Course::graded_items`) with its standard, what was flown, the gap
and the grade, and the lesson's grade counts them; `at`, where it was flown (the engine frame, the sample its value
comes from; null for an item of the whole flight), the debrief's pin; `comment`, the instructor's comment (the item's
`comments.above` when Above average, `comments.below` when Below average or Unsatisfactory, none when Average) and
`tip`, what to do next time (Below average and Unsatisfactory only). What each item reads (`training::measure`):

| Item | Flown value |
|------|-------------|
| `checklist_items` | the % of the mission's `checklist` items ticked |
| `tower_calls` | the % of the mission's `calls` made (the recording's `radio` events) |
| `startup_time` | the time from the start to idle (60 % RPM) with the avionics up, s; placed where the later of the two came |
| `ins_aligned` | 1 when the INS step reached NAV aligned before the taxi (moving 10 m), else 0; a jet whose lesson asks for no `ins` item (the F-35I): its self test's end |
| `taxi_speed` | the highest ground speed on the ground off the runways (a take-off roll and a landing roll-out are no taxi), kt; placed at it |
| `night_lighting` | 1 when the night items the mission asks for (`interior_lights`, `hmd_night`) are ticked, else 0 |
| `awacs_checkin` | 1 when the first request to the AWACS was the check-in (`awacs:checkin`), else 0 |
| `vector_heading_error` | each vector the AWACS gave (the heading in its answer): the mean distance of the jet's heading from it in the air, 30 to 90 s after it or to the next request; the mean over the vectors, deg (the times inferred) |
| `tanker_contact_time` | from the join-up (the tanker's `joined`) to the first `contact`, s |
| `tanker_disconnects` | the breakaways and the disconnects off the boom's limits (not `full`, `button` or `door`) |
| `fuel_taken` | the fuel the boom gave of the room in the tanks at the first contact (the planned offload: the tanks full), %, at most 100 |
| `targets_killed` | the % of the lesson's targets shot down by the player: its drones (the recording's own `kill` of an aircraft) and one aggressor in each engagement of its round (`sim_kill` by the player) |
| `shots_in_reach` | the % of the player's air-to-air missiles (`shot`) fired with the target's range inside the missile's DLZ then; a shot with no target locked (no range) counts as outside |
| `times_killed` | the aggressor's simulated kills of the player and real shoot-downs (`sim_kill` by the aggressor, `shot_down`) |
| `tracking_time` | the player's gun tracking time over the round's engagements (`engagement`'s `tracked_s`), s |
| `bomb_hits` | the % of the bombs released in a dive (10° or more down at the release, from the `vs_ms` column; else the pitch) that burst on a target: each release's `impact` events of its weapon until that weapon's next release; placed at the first dive release |
| `dive_angle_error` | the mean dive at those releases, deg (the standard: 30°) |
| `release_height_error` | the mean height above the ground at those releases, ft (the standard: 4,500 ft) |
| `guided_hits` | the % of the guided bombs (a GBU) released out of a dive that burst on a target |
| `strafe_hits` | the % of the gun's bursts (`fire` with `gun`, written at the burst's end) with a gun `impact` from 5 s before the burst's end to 3 s after |
| `recovery_height` | the lowest height above the ground in the 15 s after each pass (a burst, a dive release), ft; placed there |
| `sam_hits` | the hits on the jet by an air-defence site's part (`hit` with an `ad:` key, the shooter: its missiles and guns); placed at the first; not flown without a site's `in_sight` |
| `inside_sam_reach` | the time in the air a site's part saw the jet, s: from its `in_sight` to its `masked` (the recorder writes them for an enemy within its sensor or weapon reach with terrain line of sight; the jet leaving the reach, or the part destroyed, is a `masked`), any part counting; placed where it began |
| `sam_site_destroyed` | the site's parts the player destroyed (`kill` with an `ad:` key) |
| `countermeasure_time` | the time from a site's first `launch` at the jet (an `ad:` key) to the player's first `countermeasure` key at or after it, s; never pressed, to the recording's end; placed at the launch; not flown without a site's launch |

An item without its measure here reads as not flown (Unsatisfactory): a phase adds its items' measures with its
lessons.

**The card in a lesson** (`card.gd`): the jet's card holds only the items the mission's `checklist` asks for, with its
sections' read-only items; a section with none is left out. A lesson that asks for no item of an airborne section is
flown on the ground: its `landed` sections (the shutdown) open on the ground with the jet stopped within 30 m of the
spot it started from, and in a lesson with a `runway` (a taxi out and back) only once it has left the spot. A card item
with `"lesson": true` (the night lighting: the F-16s' and the F-15I's `interior_lights`, the F-35I's `hmd_night`; the
F-15I's power-down, `gen_off`) is only on a lesson's card that asks for it; elsewhere, and in the manuals, it is left
out. The throttle to OFF with the engine running is the shutdown a lesson teaches when its card holds `throttle_off`:
its `checklist` names it, or it names no item and flies the whole card (phases 2 on) (`Watch::step_fault`): no fault
while the card's item to do now is `throttle_off`, so the lesson goes on. After an engine fire or a wheel fire one
cut-off on the ground is no fault either, in any training mission, nor is a stalled engine's anywhere: the EMERGENCY tab
asks for them. Any other cut-off fails the mission (§7.2).

**The power off too early.** A lesson that ends dark names in its `end`, beside `power_off`, a step that comes late in
it (the radio check, the alignment, the jet moved and parked again). The power off before that step ends nothing: the
pilot switches it back on and carries on. In 1.1 and 1.2 a call out of the order (`before`, §16.1) says so each time,
until that step.

### 16.3 The tests

A call's `when` and a mission's `end` name tests of the flight's state. Each has its rule in the instructor's call
engine (§17.2, with its figures).

| Test | Holds when |
|------|------------|
| `start` | always: the lesson's start |
| `idle` | the engine at idle or above |
| `aligned` | the INS aligned |
| `hold_point` | on the ground, stopped at the runway's holding point |
| `lined_up` | on the ground, stopped on the runway in use, lined up |
| `initial`, `over_runway`, `downwind`, `final_turn`, `final` | in the air on that part of the overhead pattern (§14) |
| `touchdown_zone` | low over the touchdown zone |
| `climb_out` | in the air past the threshold, climbing |
| `slowed` | on the ground on the runway, slowed to taxi speed |
| `parked` | on the ground, stopped at the spot the flight started from |
| `rolling` | on the ground, moving (1 kt or more) |
| `starting` | the card's main power ticked, or the engine turning at 1 % RPM or more (the F-15s' JFS turns it with the generators off) |
| `engine_off` | the engine stopped (below 1 % RPM) |
| `power_off` | no electrical power: the jet dark |
| `item:<id>` | the checklist card's item `<id>` ticked (§12) |
| `cleared:<phase>` | the tower's clearance for `startup`, `taxi` or `takeoff` given (§3.3) |
| `called:<call>` | the pilot made the radio call `<call>` (§8); a flight command is `<command>:<addressee>` (`fingertip:0`), the AWACS's `awacs:<request>`, the tanker's request `tanker` |
| `failure:<id>` | the failure `<id>` of §15 is on: the engine fire while it burns, any other once it has started |
| `alt:<ft>` | in the air at least `<ft>` above the field |
| `aoa:<deg>` | in the air at an angle of attack of at least `<deg>` |
| `g:<g>` | in the air at a load factor of at least `<g>` |
| `airborne` | in the air |
| `in_slot` | the player, a wingman, within 50 m of its slot, not in a tactical turn (§16.8) |
| `flight_joined` | every other jet of the flight in position: an AI jet's "in position" since its take-off, the player in its slot |
| `flight_landed` | every jet of the flight on the ground after its flight |
| `lead_order:<order>` | the AI lead gave the order `<order>` (§16.8: a shape, `rejoin`, `close_up`, `spread_out`, `tac_right`, …) |
| `tanker:<event>` | the tanker's event for the player's jet came: `joined` (within 1 NM), `cleared_precontact`, `cleared_contact`, `contact`, `disconnect`, `breakaway`, `complete` ([../../docs/ai.md](../../docs/ai.md) §25) |
| `steerpoint:<n>` | in the air within 1 NM of the route's steerpoint `<n>` (1 the first) |
| `fight_on` | the lesson's aggressor round has started (§16.11) |
| `fight_done` | the round's last engagement has ended |
| `kills:<n>` | the player has shot down at least `n`: drones, and the aggressor by simulated shots |

The flight's tests read `ai_flights.gd flight_facts()`: `IafAi.facts` (`iaf_ai::Flight::facts`: `in_slot`, `joined`,
`landed`) and the lead's orders given.

A mission's `end` takes the tests the scorer reads from the recording (`training::END_TESTS`): `power_off`,
`engine_off`, `idle`, `aligned`, `parked` (stopped within 30 m of the start), `item:`, `called:`, `flight_landed` and
`tanker:`. A phase that
needs a new test (a steerpoint reached, a kill, the tanker's contact) adds its name and rule to the call engine
(`calls::Test::of`; to `training::holds` too for an end) and its row here.

Two checks keep the words and the screen in step. The course refuses a lesson whose briefing section or LESSON tab
shows the same text twice in one jet's view, in English or Hebrew (`course::check_content`). A call that says what to
do next names the control the kneeboard rings once it is said: in the call's English after its last "Now" or "Next",
up to a "then", the first switch label of the jet's card (the capitals before " – " in a card line) is the label of
the mission's first `checklist` item still open (`course` test `each_call_names_the_control_it_rings`).

### 16.4 Phase 1

The five lessons of §18.3, phase 1, each for the four jets at their home bases
(`lessons/ground.json`, the missions `<jet>_ground_<lesson>`, menu ids 3111–3153), cold and dark on the jet's parking
spot, the wind calm, the sky clear:

| Lesson | Time | The card it asks for | Calls asked | Ends |
|--------|------|----------------------|-------------|------|
| 1.1 Cockpit and power | 08:00 | BEFORE STARTING ENGINE; the F-16s' lamp tests (FIRE & OHEAT, MAL & IND) and MAIN PWR OFF, the F-35I's battery, IPP, self test, HMD, cautions and BATT OFF, the F-15s' generator switches, EXT PWR RESET, FIRE EXT TEST, LT TEST and EXT PWR OFF | radio check | `called:radio_check`, `power_off` |
| 1.2 Engine start and INS | 08:00 | the start-up to BEFORE TAXI's INS and canopy, then the shutdown | start-up | `aligned` (F-35I: `item:canopy`), `engine_off`, `power_off` |
| 1.3 Taxi and radio | 08:00 | the start-up, BEFORE TAXI, AFTER LANDING and the shutdown | start-up, taxi | `parked`, `engine_off`, `power_off` |
| 1.4 At night | 21:00 | 1.3's with the night lighting (F-16s and F-15I: `interior_lights`; F-35I: `hmd_night` in place of `hmd`) | start-up, taxi | `parked`, `engine_off`, `power_off` |
| 1.5 Check ride 1 | 08:00 | 1.3's with BEFORE TAKEOFF | start-up, taxi, line-up | `parked`, `engine_off`, `power_off` |

In 1.2 to 1.4 the instructor warns before a clearance rule ends the lesson, each time (`before`, §17.1): with the main
power on or the engine turning and no start-up clearance (`early_start`), and as the jet starts to roll without the taxi clearance
(`rolling_early`). The jet starts with its parking brake on (the F-15I's BRAKE HOLD) and rolls at idle without it, so
the order everywhere, in the calls, the briefing, the Lesson tab and the card's lines, is the taxi light, the tower,
then the brake; the notebook rings the brake only once the tower has cleared the taxi. 1.3 and 1.4 name the light-off
RPM again. The notebook's CHECKLIST page opens with the tower's start-up call, as in the start-up missions.

Lesson 1.2's briefing (a ground lesson's eight sections) and its calls (each naming the next card step and how it is
done) are as built (Approvals A142; the user, 29 November 2026).

1.3 to 1.5 taxi to the holding point of the take-off missions' runway (Ramon 25R and the like) and back; 1.5 also
lines up (its `clearances` hold `takeoff`, so a roll fails it). The F-16s' 1.1 stays on the battery: the displays
and the HUD need the engine's generators, which 1.2 brings. The F-35I's 1.1 powers down with BATT to OFF, the card's
one power-down item (ENGINE SHUTDOWN, §12): BATT off takes all power and stops the IPP with it (inferred). The
F-15s have no battery: their 1.1 runs on external power (the card's lesson-only `ext_pwr` and `ext_pwr_off`), and so does
their night start, for the cockpit's lights. In 1.2 to 1.5 the jet goes dark by itself as the engines run down, so those
lessons end with GEN L and R at OFF, `item:gen_off`. They taxi with the canopy open, so 1.2 alone closes it. The
instructor speaks as a person: short, warm sentences in the
first-person plural, gender-neutral in Hebrew ("היום נתניע את המנוע וניישר את ה-INS"), each naming the next task,
in 1.1 and 1.2 with its switch and the panel it is on (Approvals A224, the user, 22 December 2026) and elsewhere
without its switches, with a word on what to wait for, mid-flight as the 1998 game's instructor talks a step through
([../../docs/autopilot.md](../../docs/autopilot.md) §3); 1.1 has the most. The budgets (15 minutes for 1.1 and 1.2,
30 for the taxi lessons) are inferred. `modern-iaf/tests/test_course_lessons.gd` checks the content for each jet
(phase 2's references too), loads every lesson and flies 1.1 and 1.2 by the card's switches to a Pass.

### 16.5 The diagrams

A diagram `D` is one manoeuvre drawn for the briefing's Execution and the notebook's Lesson tab
(§18.2.2), by `modern-iaf/menu/diagram.gd`: on the briefing in the map's look (the
own path in the accent over a dark casing, numbered accent discs), in the notebook in its ink. It is a sketch, not to
scale: every coordinate is on a 0 to 100 frame of its view, which the drawing stretches to its box.

```json
{"title": {"en", "he"},
 "points": [{"en", "he", "hold": {"en", "he"}}],
 "top":  {"paths": [{"track": [[x, y]], "kind"?}], "pins": [[x, y]], "runway"?: [[x, y], [x, y]],
          "zones"?: [{"at": [x, y], "r", "en", "he"}], "notes"?: [{"at": [x, y], "en", "he"}]},
 "side"?: {"paths": [{"track": [[x, h]], "kind"?}], "pins": [[x, h]], "notes"?: [{"at": [x, h], "en", "he"}]}}
```

- **`points`:** the key points in order, numbered 1, 2 … on the drawing: each its name and what to hold there (`hold`:
  the speed, height, G, "5 nm · 300 kt · 1,500 ft"). The legend lists them beside the top view on the briefing (its
  left 40 %, the lines wrapped in it; the top view's frame scaled evenly into the rest) and in a table under the drawing
  in the notebook (the drawing under the view's caption).
- **`top`:** the view from above, x to the right and y down. `paths`: each a track of points, arrows along it;
  `kind` `own` (the default: the player's jet) or `other` (a lead, a wingman, an aggressor, the tanker: a thinner
  dashed line). `pins`: each point's place, in the order of `points`. `runway`: its two ends, the runway in use's name
  at the first. `zones`: a circle of radius `r` (frame units of x) with its name, a SAM's reach. `notes`: a short
  label at a place ("1,500 ft", "lead").
- **`side`:** the view from the side, optional: x along the way, h the height up from the ground's line (0). Its
  `pins` are the same points' heights, or none.

The loader refuses a diagram without a title, points or a top view, a view without paths, a pin count not that of the
points (a side view may have none), a coordinate off the frame, a text without both languages, and a lesson naming a
diagram its file does not have. `course.rs` `a_diagram_is_checked` holds the overhead break as its example: the
initial, the break, downwind, the final turn and the touchdown over runway 25R, with the side view's 1,500 ft.
### 16.6 The flown items

A lesson's graded items are measured from the flight's recording (`training.rs` `measure` and `flown`) against the
mission's airbase and the jet's figures. The figures are the aircraft definition's `course`
([../../docs/adding-a-plane.md](../../docs/adding-a-plane.md)): the empty mass and the take-off speed by gross mass,
the final's angle of attack, the slow flight's speed and the corner speed.

| Jet | Empty mass | Take-off speed | Final AoA | Slow flight | Corner speed |
|---|---|---|---|---|---|
| F-16D Barak | 8,573 kg[^w-f16] | 147 kt at 9,072 kg to 197 kt at 21,772 kg (the model's lift-off, inferred; §3) | 13° (the flight manual, p. 2-23) | 200 kt (inferred) | 355 kt (the game's, [docs/guides/f16.md](../../docs/guides/f16.md)) |
| F-16I Sufa | as the Barak's (inferred) | 147 kt at 9,072 kg to 199 kt at 21,772 kg (the model's lift-off, inferred) | 13° | 200 kt (inferred) | 385 kt (the game's with full fuel, [docs/guides/f16i.md](../../docs/guides/f16i.md)) |
| F-35I Adir | 13,290 kg[^w-f35] | 153 kt empty, 181 kt at 21,568 kg, 202 kt at 29,000 kg (the model's lift-off, inferred; WION's about 165 kt[^wn] between the first two) | 13° (inferred: the 6-DoF's final) | 200 kt (inferred) | 360 kt (inferred: no F-35 figure is published, open) |
| F-15I Ra'am | 16,783 kg (the sim's operating weight without fuel) | 143 kt empty, 158 kt at 22,680 kg, 167 kt at 27,063 kg (the model's lift-off; TO 1F-15E-1 fig. A3-10's 143, 150 and 163 kt at 40,000, 50,000 and 60,000 lb) | 10.8° (the 6-DoF's on-speed final: the TO's 20 to 22 units; units to degrees open) | 200 kt (inferred) | 420 kt (inferred: the 1 g stall × √8.1 at the lesson's weight; no published figure) |

The samples the instructor flies (the player's autopilot on: the demonstration) are left out. Each item carries the sample it was flown at for the debrief's marker: the lift-off for the take-off's items, the worst touchdown for the landing's, the highest load, the failure's start. In a check ride an item only emergency lessons grade, not flown, is left out (`Course::emergency_only`: an airborne fire gives no abort to grade). Every figure below is
inferred.

| Item | Measured |
|---|---|
| `max_centreline_offset` | the pilot's first take-off roll, from its start to the lift-off: the largest distance off the centreline |
| `liftoff_speed_error` | the lift-off's calibrated airspeed against the jet's take-off speed at its mass as flown (the lift-off event's `mass_kg`: the jet's own empty mass, the fuel and the stores; an older recording: the course's empty mass and the fuel) |
| `gear_up_time` | from the lift-off to the gear up |
| `touchdown_distance`, `landing_centreline`, `sink_rate` | each touchdown on a runway of the base, the worst: from the threshold, off the centreline, the sink rate |
| `pattern_altitude_error` | on the initial to the runway in use (2 to 6 NM before its threshold, within 1.5 km of its centreline, on its heading within 30°, the gear up: the call engine's `initial`, §17.2): the largest distance from 1,500 ft above the field's elevation |
| `final_aoa_error` | on final to the runway in use with the gear down (up to 6 km before the threshold, within 150 m of the centreline, on its heading within 10°, as the call engine's `final`; 50 to 1,000 ft up): the mean angle of attack against the jet's |
| `go_around_height` | each final left without a touchdown within 20 s: its lowest height |
| `max_g` | the highest load factor in the air |
| `airspeed_error` | the slow flight: the 30 s above 3,000 ft held nearest the jet's slow speed, the calibrated airspeed's largest deviation from it |
| `corner_speed_error` | the mean calibrated airspeed at 6 g or more against the jet's corner speed |
| `abort_stopped` | an engine fire on the take-off roll (40 kt or more): stopped on the runway before a lift-off (1, else 0) |
| `fire_throttle_time` | each engine fire, the worst: from its start to the throttle at minimum practical (a quarter of its travel, §15); never throttled back: to the recording's end; a fire at the start: to the engine off |
| `emergency_checklist` | the recovery steps the recording shows, done after each failure: the fire at the start the engine off within 60 s (inferred); the fire on the take-off roll the throttle back, the stop and the engine off; in the air the throttle back and the landing; the flameout the throttle back to idle and the relight. MASTER FUEL and the JFS are not recorded and not counted |
| `airstart_done` | after a flameout: the engine at idle in the air (1, else 0) |
| `flameout_landing` | after a flameout: a touchdown on a runway (1, else 0) |

The instructor's demonstration (§14) flies its final at the jet's on-speed angle of attack: 13°, and toward 12° as
the jet nears its full fuel (`Jet::final_alpha_at`, the F-16 manual's "11 or 13 degrees AOA", flight-model.md
§9.6). The measure grades it against the course's 13°: in `test_lessons_pattern.gd`'s flights of lesson 2.2 the
demonstration flies 1.2° to 1.3° below it, graded below average. `fm.rs` `overhead_pattern_on_the_sixdof` checks the final's mean angle of attack within 1° of the
jet's on-speed angle of attack (the Barak, the Sufa light and laden, the Adir at half and full fuel);
`test_lessons_pattern.gd` checks that no item of lesson 2.2's demonstration, graded as the pilot's, is
Unsatisfactory.

### 16.7 Phase 2: the pattern and landing

`data/training/lessons/pattern.json` and the missions `<jet>_pattern_<lesson>` (menu ids 3211 to 3283) fly from
each jet's home base on the runway the take-off missions use (Ramat David 27, Ramon 25R, Nevatim 26L), by day at
08:00, the night lesson at 19:30, the wind calm, with the tower's three clearances. Each lesson ends with the jet back
on its spot and the engine off. The pattern is the one the sim flies (§14): the initial 5 NM out at 1,500 ft and
300 kt, the break to the circuit's side (§14.1) over the touchdown zone, the downwind 1 NM abeam, the perch at 800 ft, wings level on
final 1 NM out at 300 ft, 13° of angle of attack.

| Lesson | The flight | Failures |
|---|---|---|
| 2.1 Take-off and first flight | the climb to 10,000 ft, a level turn each way at 45° of bank, a straight-in to a full stop | none |
| 2.2 The overhead break and landing | the F-16s and the F-15I: the instructor's demonstration from the initial (§14) to a stop on the runway, a second take-off, the pilot's pattern to a full stop; the F-35I: the instructor joins after the take-off and leads the pattern, "follow me", the pilot lands behind | none |
| 2.3 Touch-and-go and go-around | an overhead pattern to a touch-and-go, a closed pattern to a go-around at 200 ft, a closed pattern to a full stop | none |
| 2.4 High AoA and G | at 15,000 ft: 200 kt held level for 30 s, the angle-of-attack limiter (the F-16s 25°, the F-35I 50°; the F-15I, which has none, the sim's flight controls at 25°, inferred), a level turn at the corner speed to the G limiter (the F-15I: 8.1 G, the TO's limit with the conformal tanks) | none |
| 2.5 Take-off abort and engine fire | the fire on the roll and the abort, the shutdown, the restart, a second take-off, the fire in flight and a straight-in | `engine_fire` on the roll at 100 kt, `engine_fire` 180 s after the next lift-off |
| 2.6 Flameout and airstart | the climb to 15,000 ft, the flameout and the air start, the flameout pattern with the engine at idle: high key 7,000 to 10,000 ft over the touchdown point, low key abeam it at 3,000 to 5,000 ft | `flameout` 240 s after lift-off |
| 2.7 At night | an overhead pattern to a touch-and-go and a closed pattern to a full stop, with the goggles (the F-16s), the helmet's night camera (the F-35I) or the cockpit lighting alone (the F-15I) | none |
| 2.8 Check ride 2 | the start-up, the level turns, the overhead pattern to a touch-and-go, a go-around, a full stop; the tower's four calls and the cards from the start to the shutdown | the check ride's emergency (§13.4) |

The instructor asks for the tower's pattern calls (§8) and waits for them (`called:`, §17.2): in lesson 2.2's own
pattern (the F-16s) the downwind line comes once the initial was called and the final line once downwind was called;
in lesson 2.3 "Touch" comes once the touch-and-go was called on final and the climb-out after the go-around once the
go-around was called; in lesson 2.7 the closed pattern once the touch-and-go was called. Each final line asks for the
full-stop call.

The F-16s' lesson 2.2 calls are the script approved on Approvals A136, with the demonstration's two lines fitted to
the demonstration as built, which lands and stops: "And down in the touchdown zone." on the touchdown, and "Your controls" on the
runway once slowed, with the taxi back and the second take-off. The F-35I's instructor joins in the air (call
`join`: `sim_flight.gd` `_on_call`, `instructor.gd chase`) and leads the pattern (call `follow_me`: `instructor.gd
lead`). The file's nine
diagrams (§16.5) are the overhead break, the straight-in, the level turns, the touch-and-go with the closed pattern, the
go-around, slow flight and the AoA limiter, the turn at the corner speed, the take-off abort and the flameout pattern
(`overhead`, `straight_in`, `level_turns`, `touch_and_go`, `go_around`, `slow_flight`, `corner_turn`, `abort`,
`flameout_pattern`), each with its points and what to hold there. The files draw the left-hand circuit; on a right-hand runway end the
briefing and the notebook draw the top view of a diagram with a runway mirrored across the runway's line
(`menu/diagram.gd` `right`). The flameout pattern's heights are the F-16
flight manual's (section III, pp. 3-99, 3-105); the F-35I and the F-15I fly the same (inferred: their figures are
not public). The F-15I's final is flown at its on-speed AOA, 20 to 22 units (TO 1F-15E-1, "Landing technique"), so
its own copies of the overhead, straight-in and go-around diagrams say "21 units" for the F-16s' 13°; its abort
diagram ends with the throttles OFF and FIRE EXT DISCH (`abort_f15`) and its corner turn at 8 G (`corner_turn_f15`).
The F-35I has no MASTER FUEL switch: its abort ends with the throttle OFF (`abort_f35`).
Its engine fire and flameout lessons fly the sim's one engine (§15): the throttles to IDLE for a fire, the windmill
relight for the air start (§7.2).

Decided on Approvals A143 (the user, 28 and 29 November 2026):

- Lesson 2.2's demonstration lands and stops; "your controls" comes on the runway once slowed, then the taxi back and
  a second take-off.
- The pattern is flown to each runway end's own side (§14.1; the user, 29 November 2026: "As in reality").
- The alternates are built bases: Ramat David's Tel Nof (in phase 7, with the area over the Negev, Nevatim), Ramon's
  Nevatim, Nevatim's Hatzerim.
- "Knock it off" in Hebrew is the term list's סיום קרב.
- The F-35I's instructor joins after the take-off and leads lesson 2.2's pattern ("follow me"); the pilot lands
  behind.

A lesson's second engine fire comes after the first is out: a plan comes once on its own moment, and a fire put out
may break out again (`failures.rs` `Failures::start`); `sim_flight.gd` announces it again. A check ride's emergency is
planned with the mission's failures at the flight's start (`sim_flight.gd` `_check_ride_emergency`).

### 16.8 The formation phase

Phase 4 (§18.3) is the one with AI wingmen. Its lessons are in
`data/training/lessons/formation.json`, its missions `<jet>_formation_<lesson>.json`, menu ids 3411–3463.

| Lesson | The player | The flight | The AI lead's plan |
|--------|-----------|------------|--------------------|
| 4.1 Wingman, 4.5 At night | Kidon 1-2 (`start.seat` 2) | a pair, pairs take-off | close up, spread out, trail, rejoin |
| 4.2 Tactical formation | Kidon 1-2 | a pair, pairs take-off | line abreast, tac right, tac left, in-place right, fingertip |
| 4.3 Lead a pair | Kidon 1-1 | a pair, pairs take-off | none: the player's orders (echelon right, line abreast, fingertip, close up, ops check) |
| 4.4 Lead a four-ship | Kidon 1-1 | four, stream take-off | none: the player's orders (diamond, echelon left, line abreast, fingertip, ops check) |
| 4.6 Check ride 4 | Kidon 1-3, the second pair's lead | four, pairs take-off | line abreast, tac right, tac left, in-place right, trail, rejoin; the player checks in Kidon 1-4 and asks its fuel |

In the F-35I the instructor's jet is the lead (4.1, 4.2, 4.5, 4.6) or Kidon 1-2 (4.3, 4.4); in the F-16s the
instructor is in the back seat and an AI jet flies the lead. Each lesson ends parked, the engine off, every jet of the
flight down (`flight_landed`).

**The AI lead** (`start.seat` 2 or more, data-formats.md §5): the jets keep their spots and the player flies the number
the seat names; the lead has the flight's start-up clearance at the start (it talks to the tower for the flight;
nothing of it is said), starts its engine, and taxis once every other jet has run its engine 120 s (inferred: the
stored-heading alignment's 90 s and a margin). In a pairs take-off it waits on the runway for the player beside it,
without the AI wingman's 90 s limit, and rolls at military power; it takes no avoiding action from the player in its
slot. The player then orders only its own wingman (Kidon 1-4 when it flies 1-3; `Flight::player_may_order`, every
order and the radio menu's Wingmen page); the flight's orders are the lead's.
It flies the route and, once past each waypoint of the mission's `lead_plan`, gives its order: said in the
wingmen's voice ("Kidon 1, tac right", voices.json `LEAD_CALL`), recorded as a `lead_order` event. From the route's
`land` point it goes home and lands; the flight lands in its order.

**Tactical turns** (`iaf_ai::LeadStep::Turn`, CNATRA P-1221[^tac]): in the tac turn (90°) the jet on the outside of the
turn turns first, at 70° of bank (2.9 g); the jet on the inside waits until the outside jet is nose on, then turns the
same way. Ours for that moment: once the outside jet has flown the distance across between them (two equal turns then
end abeam at the same spacing; inferred). In the in-place turn (180°) every jet turns at once. Each turn swaps the sides: the
slots are mirrored after it. The AI wingmen fly the same rule; the player's turn is the player's. A turn ends when
every jet has turned within 10° of the new heading, at the latest after 120 s (inferred). A new shape or the rejoin
flies the shape as drawn again.

**The items.** `formation_position`: the mean distance from the player's slot (the recording's `formation` events, one a
second in the air until the flight goes home: none once the lead flies its landing pattern, in the landing sequence's
trail or once sent home), counted from the
first second within 50 m after each lead order and outside the turns (the tactical turns, and the lead's route turns in line abreast, whose
geometry moves the slots: `iaf_ai::Flight::spread_turn`; the 50 m at every spacing; the flight's own "in
position" in flight, `IafAi.facts`, takes the close-up step's share of it).
`rejoin_time`: from each `rejoin` order to the first second within 50 m, the longest. `flight_commands`: the share of
the mission's `training.calls` that are flight commands (`<command>:<addressee>`) the player gave; `tower_calls`
counts the others. An item with nothing asked (no tower call in a flight another jet leads) is met.
`flight_landed`: 1 when every AI jet has its `landed` event (or `flight_lost`: a lost jet counts for none) and the
player ends on the ground after its flight; the same rule ends a lesson whose `end` names it, and `IafAi.facts` gives it
in flight.

**The diagrams** (the lesson file's `diagrams`, in the diagram format of §16.5): `formation_takeoff`, `fingertip`, `close_formation`, `trail_rejoin`,
`line_abreast`, `tac_turn`, `in_place_turn`, `pair_orders`, `stream_takeoff`, `four_ship_shapes`, `landing_order`.

**Checks.** `cargo test -p iaf-ai --test lead`: the tac turn (the outside jet first, the inside waiting, both on the new
heading, the sides swapped) and the in-place turn (both at once), the plan's orders past their waypoints, and the lead
waiting for the player's engine. `cargo test -p iaf-tools --lib course` loads the phase's lessons for every jet.
`modern-iaf/tests/test_formation_lessons.gd` compiles and loads each lesson's mission per jet and checks its calls and
items, then flies 4.1 and 4.2 end to end for each jet, at the game's ×4 time compression (run with `--fixed-fps 60`: the grades repeat only on a fixed frame time), under a test pilot: `IafAi.pilot` (`iaf_ai::Flight::pilot`) runs
the AI wingman's tree on the player's jet, the same code that flies an AI #2, and its orders go to the player's
autopilot, which moves the stick, the throttle, the gear and the brakes as the instructor's demonstration does. The
player's rules stay (the lead waits for it, its slot is recorded) but the take-off's end, an AI jet's (TakeoffCL
ended), and the pilot says nothing. The run checks the
pairs take-off, the lead's whole plan said, the lesson's end (parked, the engine off, `flight_landed`) with a Pass,
and the graded `formation_position` (and 4.1's `rejoin_time`) with the values flown (`-- --full`: the flights, about 25 minutes a jet, are left out of the default run,
`tools/test.sh`'s).

[^tac]: CNATRA P-1221, Tactical Formation, Tac Turn ("The outside man ... will add power and execute a 14-unit AOA turn,
    using approximately 70 degrees AOB", 300 KIAS; "the inside man waits until the outside man is nose on"; the call
    "[Call sign], Tac right/left"), https://navyflightmanuals.tpub.com/P-1221/Tac-Turn-27.htm

### 16.9 Phase 6

The five lessons of §18.3, phase 6 (`lessons/control.json`, the missions
`<jet>_control_<lesson>`, menu ids 3611–3653), each for the four jets from their home bases, cold and dark on the
parking spot, the wind calm, the sky clear. Each takes off, flies its work and lands back to the spot with the engine
off (`end`: `parked`, `engine_off`).

| Lesson | Time | Steerpoints | Others in the sky | Graded |
|--------|------|-------------|-------------------|--------|
| 6.1 Check-in and the picture | 08:00 | the work area, 20,000 ft | two drone groups, known (hostile) | `awacs_checkin` |
| 6.2 Vectors | 08:00 | the work area | one drone on a long straight racetrack | `awacs_checkin`, `vector_heading_error` |
| 6.3 Air refuelling | 08:00 | the tanker's inbound leg, 29,000 ft | a KC-46A on its track | `tanker_contact_time`, `tanker_disconnects`, `fuel_taken` |
| 6.4 At night | 21:00 | as 6.3 | as 6.3 | as 6.3 |
| 6.5 Check ride 6 | 08:00 | both | the drone groups and the tanker | the phases' items (§13.1) |

- **The AWACS** is the virtual controller (no Eitam in the sky, [../../docs/ai.md](../../docs/ai.md) §24.1), Eitam on
  the radio. The lessons use its page's Check in and Judy ([../../docs/ai.md](../../docs/ai.md) §24.2): the hand-off
  of 6.2 is JUDY, the controller handing the intercept to the pilot once the pilot has the contact (inferred: the
  plan's "hand-off" read as the AI plan's C3, [ai-plan.md](ai-plan.md) §7).
- **The drones** are the range's target drones (`drone_f16`, the route brain) with `known` (data-formats.md §5), so
  the controller calls them hostile and vectors to them. They carry no weapons.
- **The tanker** is the mission's `tanker` ([research/air-refuelling.md](research/air-refuelling.md) §8): for Ramat
  David a track over the sea west of the Carmel coast, for Ramon and Nevatim one track over the Negev between the two
  (inferred). Its events and lights: [../../docs/ai.md](../../docs/ai.md) §25.
- **No jet figure** is in the lesson texts (bingo is "the fuel to fly home and land with the reserve"); the tanker's
  figures are its track's.
- **The diagrams** are the file's (§16.5): `awacs_braa` (a group's bearing, range, altitude and aspect), `vector_intercept` (the
  vectors, the hand-off, 2 NM behind), `tanker_join` (from below and behind to within 1 NM), `tanker_positions` (the
  observation, pre-contact and contact positions, the pilot director lights).

`modern-iaf/tests/test_course_control.gd` checks the content for each jet, loads every lesson, and flies 6.3 in each
jet from beside the tanker through the check-in, the vector, the request, pre-contact, contact and full, then checks
its graded items. The budgets (60 minutes for 6.1, 75 for 6.2 to 6.4, 90 for the check ride) are inferred.

### 16.10 Phase 3

The six lessons of §18.3, phase 3, each for the four jets at their home bases
(`lessons/navigation.json`, the missions `<jet>_navigation_<lesson>`, menu ids 3311–3363), cold and dark on the jet's
parking spot, the wind calm. Each takes off from the take-off missions' runway (Ramat David 27, Ramon 25R, Nevatim
26L) and ends parked with the engine off; none asks for card items or tower calls but the check ride. The routes and
the approach fixes are ours (inferred), placed away from the borders; a steerpoint's `agl_ft` marks a low-level leg
([data-formats.md](data-formats.md) §5).

| Lesson | Time, weather | The route | What it flies | Items |
|--------|---------------|-----------|---------------|-------|
| 3.1 Waypoint navigation | 08:00, clear | four steerpoints at 15,000 ft, 420 kt; the last on the runway's line, 15 NM out (12 at Ramat David) | the route on time, a straight-in | `steerpoint_miss`, `altitude_error`, `time_on_target` |
| 3.2 Low-level navigation | 08:00, clear | four steerpoints at 500 ft above the ground, 420 kt | the low route, a climb, a straight-in | `steerpoint_miss`, `low_level_height_error`, `time_on_target` |
| 3.3 Instrument approach | 08:00, `weather` heavy: the cloud deck from about 450 m above the ground to 5,500 m ([../../docs/rendering.md](../../docs/rendering.md) §10.1) | two fixes on the runway's line: 12 NM at 5,000 ft and 10 NM at 3,000 ft above the field (under the 3° glide path, which it meets at about 9.4 NM), 300 kt | the departure in cloud, the TACAN to the fixes, the ILS to the decision height (200 ft) and a landing | `localizer_deviation`, `glideslope_deviation`, `approach_speed_error`, `touchdown_distance` |
| 3.4 Systems failures | 08:00, clear | lesson 3.1's first two steerpoints at 12,000 ft | the F-16s: `gen_main`, `standby_gains`, `gen_epu`, `hyd_b` at 180, 330, 480 and 600 s after the lift-off; the F-35I: `gear_fault` on the roll at 100 kt, `gen_main`, `standby_gains`; the F-15s: `gear_fault`, `gen_main`, `cas_pitch` (§15) | `emergency_checklist`, `altitude_error` |
| 3.5 At night | 20:00, clear | lesson 3.2's at 1,000 ft above the ground | the low route by night, the goggles or the night camera | `steerpoint_miss`, `low_level_height_error` |
| 3.6 Check ride 3 | 20:00, clear | 3.1's first two steerpoints, 3.2's last two at 1,000 ft above the ground, 3.3's fixes | phases 1 to 3, the check ride's emergency (§13.4) | phases 1 to 3's (§13.1) |

**What the items read** (`training.rs` `Nav`, in every lesson that grades them: phase 3's and the later check rides;
every figure inferred). A steerpoint's pass is the jet's nearest airborne sample to it on its first approach within
5 NM after the pass before (without one, the nearest of the rest of the flight); the samples the autopilot flies
(`ap_mode` not 0) are not the pilot's. `touchdown_distance` and `emergency_checklist` are the field's measures of §16.6;
the systems failures add their steps there.

| Item | Flown value |
|------|-------------|
| `steerpoint_miss` | the largest distance of a pass from its steerpoint, NM; a target steerpoint (`target`, a strike's aim released on from afar, as lesson 8.3's site) is left out |
| `time_on_target` | the time from steerpoint 1's pass to the last's, less the planned time (each leg at the speed of the steerpoint it flies to), s |
| `altitude_error` | after a failure in the air: the largest change of altitude in its first minute, ft; else on the legs between two steerpoints at one altitude, neither low, the largest difference from it, ft; the 1 NM round each steerpoint left out |
| `low_level_height_error` | on the legs between two low steerpoints, the largest difference of the height above the ground from the leg's `agl_ft`, ft; the 1 NM round each steerpoint left out |
| `localizer_deviation`, `glideslope_deviation` | the largest deviation in dots from 4 NM out down to 200 ft above the field, heading for the runway; one dot is half the ADI's full scale (1.25° of localizer, 0.35° of glide slope, `instruments::pnp_bars`), on the sim's ILS: a 3° path[^aim-gs] down to the lineup point along the runway's heading (`sim_bases::GLIDE_PATH_DEG`, the bases' iaf.ibx `GlidePath`, read by `iaf_flight::airbase::ils`) |
| `approach_speed_error` | from the last steerpoint (the second fix) to the gear down, the largest difference of the calibrated airspeed (`iaf_avionics::release::kcas`) from 300 kt |
| `emergency_checklist` (§16.6's, with the systems failures' steps) | a landing on a runway after the failure (every failure); `gen_epu` the displays dark, then back (the `power` column below 2, then 2: the EPU on by hand); `standby_gains` 12° of angle of attack at most, 230 to 650 kt calibrated with the gear up; the F-15s' CAS and ratio failures 260 kt calibrated at most from 120 s after the failure (inferred); `gear_fault` at most the jet's gear limit (`gear_limit.kcas`) + 10 kt calibrated |

**The calls** name the next task only: the take-off and the turn to steerpoint 1, each steerpoint's pass
(`steerpoint:<n>`, the next leg's figure), the climb into cloud (`alt:6000`) and the fixes, each failure as it comes
(`failure:<id>`), the final, the roll-out and the shelter; the F-35I's instructor joins after the take-off (`join`).
The check ride has none. The instructor's voice clips come from `iaf-sim voices`.

**The weather** of lesson 3.3 is the mission's own (`weather` in the readable mission, the misc `weather` of the
compiled one): Modern IAF has no Rain switch, so its `Settings.rain` is `mission` and a mission without a weather flies
dry ([../../docs/rendering.md](../../docs/rendering.md) §10).

`modern-iaf/tests/test_lessons_navigation.gd` checks the content for each jet, the cloud deck of lesson 3.3's mission,
and flies lesson 3.1's route in each jet on the NAV autopilot to its grades: the steerpoints passed within 0.8 NM; the
autopilot sinks about 300 ft in its turns and flies the route 60–80 s late, so only the steerpoints' distance is held to
a grade. On the 6-DoF the player's autopilot banks and pulls no more than the wing's lift at 15° α
([../../docs/ai.md](../../docs/ai.md) "A jet on Modern IAF's 6-DoF"; `sim_fm0::tests::the_sim_jets_fly_a_route_on_nav`);
`training::tests::navigation_items_are_measured`
the items from synthetic flights; `calls::tests::the_steerpoint_and_failure_calls_fire_at_their_step` the calls.

### 16.11 Phase 7: air-to-air

The seven lessons of §18.3, phase 7, each for the four jets at their home bases
(`lessons/air_to_air.json`, the missions `<jet>_air_to_air_<lesson>`, menu ids 3711–3773), cold and dark on the
spot, the wind calm, the sky clear. Each flies the full sortie: start-up, take-off, the training area, the way home,
the landing and the shutdown; each ends `parked`, `engine_off`. After phase 1 the instructor names only the next
exercise; a lesson's only start-up call is left out once phase 1 is passed.

| Lesson | Time | What is in the area | Graded |
|--------|------|---------------------|--------|
| 7.1 Intercept a drone | 08:00 | two drones (`drone_f16`, brain `drone`) on racetracks round steerpoint 2, 15,000 and 20,000 ft | `targets_killed`, `shots_in_reach` |
| 7.2 BVR against aggressors | 08:00 | Red 1, a Sufa with AIM-120s: `bvr`, `bvr` | `targets_killed`, `shots_in_reach`, `times_killed` |
| 7.3 Offensive BFM | 08:00 | Red 1: `offensive` three times | `tracking_time`, `targets_killed`, `times_killed` |
| 7.4 Defensive BFM | 08:00 | Red 1: `defensive` three times | `times_killed`, `max_g` |
| 7.5 Against enemy types | 08:00 | Red 1, a MiG-29A: `bvr`, `high_aspect` | `targets_killed`, `times_killed` |
| 7.6 At night | 21:00 | a drone round steerpoint 2, then Red 1 with AIM-120s: `bvr` round steerpoint 3 | `targets_killed`, `shots_in_reach` |
| 7.7 Check ride 7 | 08:00 | Red 1 with AIM-120s: `bvr`, `offensive`, `defensive`; the full card, the tower's four calls | phases 1 to 7 |

- **The area.** Every base's training area lies over the Negev (the user, 29 November 2026: "All over negev"): the
  one south of Ramon (30.45° N 34.72° E and 30.1° N 34.8° E), for all four jets. Steerpoint 2 holds the drones,
  steerpoint 3 the fight. Steerpoint 1 and the last steerpoint are the way there and back: for the Adir and the Barak
  31.35° N 34.68° E, west of the prohibited area LLP14, as Nevatim lies between LLP14 and the Dimona area LLP15, a
  corridor about 5 km wide; for the Sufa 30.65° N 34.69° E, on its way. Every area point and every leg flown, from
  the base and back, keeps at least 10 km clear of the Negev's prohibited areas[^enr51] (a leg from Nevatim, 9.5 km
  from LLP14, keeps the base's own distance; check: `cargo test -p iaf-tools --lib
  the_training_areas_keep_clear_of_prohibited_airspace`). For the Barak from Ramat David the area is about 255 km out
  and 295 km back: the transit is part of the lesson, flown with full internal fuel and the two full 370 gal wing
  tanks of its load, its time allowed 30 minutes longer than Nevatim's (some 260 km more, 20 minutes at 800 km/h, and
  a margin for the climb with the tanks), and its alternate Nevatim (inferred: the IAF's own areas are not public).
- **The round** is the mission's `aggressor` ([data-formats.md](data-formats.md) §5): `sim_flight.gd` starts it
  once the jet flies within 10 NM of the fight's area (steerpoint 3) above the training floor ("fight's on", `IafAggressor.fights_on`);
  both jets are then put at the first set-up in the air ([../../docs/ai.md](../../docs/ai.md) §26). A lesson's round
  flies its set-ups once: after the last "knock it off" the aggressor stays out of the fight and the player flies
  home.
- **The load:** each jet's air-to-air load, fixed (`fixed_loadout`): the Barak four AIM-120 and two AIM-9M, the
  Sufa its real long-range load (two AIM-120, two Python 5, three tanks), the Adir four AIM-120 and two AIM-9X.
- **The shots.** Drones are shot down for real with MASTER ARM at ARM. In the fight the F-16s use SIMULATE, the
  F-35I ARM; every shot at Red 1 is simulated either way.
- **The recording** gets the player's air-to-air launches (`shot`, with the target's range and the DLZ) and the
  round's `fight`, `sim_kill` and `engagement` events ([../../docs/blackbox.schema.json](../../docs/blackbox.schema.json)),
  which the items of §16.2 read. The gun's tracking time counts while the gun's shot line is within 20 mil of
  the lead point at 500 to 3,000 ft: the target where a round fired now meets it, as the gun's own rounds fly
  (with Weapon data Real: drag and drop; `iaf_ai::aggressor::tracking`, `gun::Motion::lead_point`; the window inferred).
- **The diagrams** (§16.5): the intercept, the BVR start, the crank, the offensive and defensive set-ups, the
  pursuits, the yo-yos, the break turn, the guns jink, the reversal and the head-on pass.
- **Hebrew.** The pursuits (lag, pure, lead), the crank and the guns jink stay in English in the Hebrew text: no
  Hebrew source names them ([research/training.md](research/training.md) §3); "BFM", "BVR", "DLZ" and the panel's
  MASTER ARM positions as printed.

Decided on Approvals A144 (the user, 28 and 29 November 2026):

- the training areas as above, over the Negev;
- the pursuits, the crank and the guns jink in English in the Hebrew text; the yo-yo is יו-יו, the break turn פניית שבירה;
- the F-35I's instructor talks on the radio, with no jet of his own in the fight;
- at the area both jets are put at the set-up in the air (A138).

`modern-iaf/tests/test_course_air_to_air.gd` checks the content for each jet, loads every lesson, and flies
offensive BFM by a script from steerpoint 3: the round starts by itself, three engagements won, every graded item at
least Average. `cargo test -p iaf-tools --lib the_air_to_air_items_read_the_fight a_lessons_aggressor_is_compiled`.

### 16.12 Phase 5: air-to-ground

The five lessons of §18.3, phase 5, each for the four jets at their home bases
(`lessons/ground_attack.json`, the missions `<jet>_ground_attack_<lesson>`, menu ids 3511–3553), cold and dark on the
spot, the wind calm, the sky clear. Each is a full sortie: start-up, take-off, the Ovda range
([data-formats.md](data-formats.md) §5.2; steerpoint 1 its bull at 3,600 m), the way home, the landing and the
shutdown; each ends `parked`, `engine_off`. The range's sites stay off.

| Lesson | Time | The load (`fixed_loadout`) | The targets | Graded |
|--------|------|----------------------------|-------------|--------|
| 5.1 Unguided bombs with CCIP | 09:00 | the F-16s six Mk 82 on two triple racks; the F-35I four GBU-31 with no planned target | Targets 1 to 6, retired airframes 250 m round the bull | `bomb_hits`, `dive_angle_error`, `release_height_error` |
| 5.2 Gun strafe | 09:00 | the gun (the F-16s two tanks, the F-35I two AIM-120) | the range's strafe row | `strafe_hits`, `recovery_height` |
| 5.3 Guided bombs | 09:00 | the F-16s two GBU-31 (PRE Targets 1 and 2), two GBU-12 and the Litening pod; the F-35I two GBU-31 and four GBU-39 (PRE Targets 1 to 6) | Targets 1 to 6 | `guided_hits` |
| 5.4 At night | 21:00 | as 5.3 | as 5.3 | `guided_hits` |
| 5.5 Check ride 5 | 21:00 | the F-16s three Mk 82, a GBU-31 (PRE Target 1), two GBU-12 and the pod; the F-35I two GBU-31 and four GBU-39 (PRE Targets 1, 2, 3 and 5) | Targets 1 to 6 and the strafe row | the items its mission gives occasion for (§13): the passes' with the range's targets, and `steerpoint_miss` |

**The F-15I Ra'am's phase 5** (Hatzerim, runway 28L, the missions `f15i_ground_attack_<lesson>`; the instructor in the
back seat) has five lessons. It carries no unguided bomb (weapons.md §10), so the dive passes drop GBU-31 on the HUD's
CDIP reticle (the F-15E HUD's name for CCIP) as the F-35I does. The loads on its stations 1 to 9: 5.1 four GBU-31 on
the CFTs (3, 4, 6, 7); 5.2 the gun (M61, selected on the weapon mode select switch, key record 265); 5.3 and 5.4 two
GBU-31 (3, 7: PRE Targets 1 and 2) and two GBU-28 (2, 8: the laser bomb, designated by the built-in targeting pod and
released in AUTO, [../../docs/f15i.md](../../docs/f15i.md) §4.5); the check ride's is in its mission. Python 5 on the
rails in every one (the default load; no tank: the leg to Ovda needs none). The night lesson uses no goggles, as the
Ra'am's pattern night lesson (the cockpit lighting and the pod's picture). Its test:
`test_course_range_lessons.gd --jet f15i`.

- **The standards** (`course.json`, inferred: no IAF figure is public): a dive release at 30° and 4,500 ft above the
  ground, 500 ft the lowest after a pass.
- **The F-35I** carries no unguided bomb: in 5.1 and check ride 5 its dive passes release GBU-31s on the CCIP cue,
  which count for the dive items, not for `guided_hits` (a guided bomb there is one released out of a dive).
- **The guided bombs' test.** `modern-iaf/tests/test_guided_bombs.gd` flies 5.3 in the F-16I, the F-16D, the F-35I,
  the F-15I and the F-15C, and 5.4 in the F-16I and the F-15I: level releases of each guided type the jet carries, each
  on its target.
- **One bomb a press.** The F-16s' SMS starts in PAIR; the guided lessons and check ride 5 have the player set SGL
  (OSB 8), in the briefing, the lesson page and the notebook.
- **The diagrams** (§16.5): `dive_bomb`, `strafe` and `level_release`, each with a top and a side view.
- **The calls:** the start-up, the taxi, the line-up, the range (`steerpoint:1`), the roll-out and the shelter.
- **Check rides.** The passes' items have the occasion `ground_targets` (a mission's `targets`): only check ride 5
  flies to the range's targets, so the later check rides leave them out.

### 16.13 Phase 8: threats

The five lessons of §18.3, phase 8 (`lessons/threats.json`, the missions
`<jet>_threats_<lesson>`, menu ids 3811–3853), from the same bases to the Ovda range with its sites on: the mission's
`range_threats` names them ([data-formats.md](data-formats.md) §5), the S-300 left out (its reach covers the home
bases). No target of the range's own is graded. Each ends `parked`, `engine_off`.

| Lesson | Time | The sites | The load | The route (3,600 m unless noted) | Graded |
|--------|------|-----------|----------|---------------------|--------|
| 8.1 The RWR and countermeasures | 09:00 | Site 2 (the Tor) | air-to-air missiles, tanks; the F-35I two AIM-120 in its bays and two AIM-9X on its outboard pylons (below) | the bull | `sam_hits`, `countermeasure_time` |
| 8.2 Defeat a SAM | 09:00 | Site 2 | as 8.1; the F-35I its two AIM-120 only | the range area's south-west, then north-west corner | `sam_hits`, `inside_sam_reach` |
| 8.3 Strike a SAM site | 09:00 | Site 2 | the F-16s two GBU-31 and tanks, the F-35I two GBU-31 | the run-in about 21 km south-west of Site 2, outside its reach, then Site 2, the target steerpoint (the GPS bombs' PRE target), both at 7,600 m | `sam_site_destroyed`, `sam_hits`, `inside_sam_reach` |
| 8.4 At night | 21:00 | Site 2 | as 8.2 | as 8.2 | `sam_hits`, `inside_sam_reach` |
| 8.5 Check ride 8 | 21:00 | Sites 2 and 3 (the Tor, the ZSU-23-4) | as 8.3 | as 8.3 | the items its mission gives occasion for (§13): the sites' with `range_threats`, `times_killed`, `steerpoint_miss` (the target steerpoint left out, §16.10) and `altitude_error` for the level run-in at 25,000 ft |

- **The standards** (`course.json`, inferred): no hit; the time seen at most 60 s Above average, 240 s the limit;
  one part of the site destroyed; the countermeasures at most 3 s after the launch Above average, 6 s Average, 10 s
  the limit (inferred: inside the about 13 s a Tor-M1 missile at 850 m/s takes from a Medium crew's 11 km launch,
  [threats.md](threats.md)).
- **Lesson 8.3's run-in** is at 7,600 m (25,000 ft), above the Tor-M1's 6 km height (`site.rs`): from there a
  GBU-31 is IN RNG about 12 km from the site at the route's 800 km/h (13 km at 900 km/h) ([../../docs/weapons.md](../../docs/weapons.md) §13.3), outside the
  launch range of a Medium crew (about 11 km). `modern-iaf/tests/test_strike_sam_flown.gd` flies it for each jet:
  the release on IN RNG, the turn away, no launch at the jet, the site destroyed and the three items graded.
- **The sites switch on for the run:** the range stands its sites with their radars off and switches each on as the
  jet comes within one and a half times its search reach (`modern-iaf/flight/range.gd`; 37.5 km for the Tor). The
  Tor's duty cycle, 10 min radiating then 10 min off ([../../docs/ai.md](../../docs/ai.md) §15.1), then starts with
  the student's run: a pass flown as briefed meets the site radiating and gets a launch.
- **The F-35I in lesson 8.1** carries two AIM-9X on its outboard pylons, and its briefing's Enemy section says why.
  Clean, its radar cross-section (`airframe.json` `rcs`: 0.05 m² from the side) gives the Tor a track range of about
  6 km. A straight run from Nevatim to the bull passes about 5 km (slant) from the site, inside that range for about
  4 km only, so a launch would hang on a thin margin and a short window (inferred). Each loaded external station adds
  0.5 m² ([../../docs/ai.md](../../docs/ai.md) §15.2), which brings the track range to about 13 km.
- **Lesson 8.1's defence:** at a launch, chaff and flares at once (graded by `countermeasure_time`), a hard turn that
  puts the site at 3 or 9 o'clock, chaff each second as the missile closes until it has passed, then that heading held
  until the jet is out of the site's reach. On the beam the Tor's pulse-Doppler radar loses the jet (`site.rs`
  `sees_clear`), and a chaff bundle's chance is highest there (`ecm.rs` `decoy_chance`: 0.4 on the beam, 0.4 × 0.2
  flying at the site or away from it, against the 9M331's rejection of 0.8). A hit fails the lesson (`training.rs`
  `hard_fail`). Flown by the test, the defence met one salvo of two missiles and no hit in every run; a jet that flew
  on at the site was hit, and so was one that circled the site or turned its tail to it inside its reach (a second
  salvo, a chaff bundle's chance 0.1 to 0.2). The launch comes about 10 km from the site and 12 km before steerpoint
  1, so the instructor's `range` call teaches the defence in the climb (`alt:3000`).
- **The countermeasure key** (lesson 8.1): the recorder writes `countermeasure` when the player presses chaff (Insert),
  flare (Delete), the CMS forward (P, the program) or right (Y, consent), whether or not a decoy leaves
  ([../../docs/blackbox.schema.json](../../docs/blackbox.schema.json)).
- **The diagrams** (§16.5): `sam_masking` (the run past a site low behind the terrain, the turn that puts it at 3 o'clock at a
  lock; the site a zone) and `sam_strike` (the release on IN RNG, the turn away, the bomb's path).
- **The calls:** as phase 5's.

`modern-iaf/tests/test_course_range_lessons.gd` checks both phases' content for each jet, loads
every lesson, writes recorded events (a strafe pass over the range; a site's part in sight, then destroyed) and checks
their items graded, a dive release's items present (the test's airborne start flies level, so the dive's figures are
checked by `the_air_to_ground_items_read_the_passes`), flies lesson 8.1's engagement (`_countermeasure`: from 60 km on the autopilot to a real launch, then the defence
above by the stick) with no hit on the jet, and opens lessons 5.1 and 8.1 on the lesson screen in both languages. The
decoy roll is random (`randf`): `-- --runs N` flies only that engagement N times per jet and prints its rate.
`cargo test -p iaf-tools --lib the_air_to_ground_items_read_the_passes the_threat_items_read_the_sites
the_countermeasure_time_reads_the_keys check_ride_5 check_ride_8 a_mission_picks_the_ranges_sites`.

### 16.14 The F-15C Baz's course

The Baz (`f15c`, Tel Nof, runway 33L) flies the course as a data difference over the F-15I's: the same lessons,
machinery and tests with its own texts, card, figures and routes. It has one seat, so its instructor flies a second
Baz, Kidon 2, as the F-35I's does (`instructor.gd` `chase`, `lead`).
`iaf-sim voices` records its instructor's lines like every jet's.

- **Left out:** lesson 3.5, low level by night. The jet has no goggles, no radar altimeter and no terrain-following
  radar. Check ride 3 flies its route at 15,000 ft, so it grades no low-level height. Lesson 5.1, unguided bombs in a
  dive: the jet carries GBU-31 only. Check ride 5 flies one guided release and the gun passes, so it grades no dive.
- **Within the lessons:** no laser bombs, no targeting or navigation pod, no missile approach warner. Lessons 5.3 and
  5.4 release GBU-31 on the briefed targets (PRE).
- **Speeds and limits** are TO 1F-15A-1's ([research/f15baz.md](research/f15baz.md) §10) or the sim's own measured
  ones: half the stick back at 120 kt and the nose at 10°, 12° at most; the climb at 350 kt; the gear below 300 kt
  clean or with missiles, 250 kt with any other load; the flaps below 250 kt; 7.33 G up to 37,400 lb.
- **High AoA and G (2.4):** the jet has no limiter and no overload warning. The lesson pulls slowly to the stop, where
  the sim's jet settles at about 26°, and turns at 7 G by the HUD's figure at 350 kt.
- **Taxi (1.3, 1.4):** the turn back at the holding point needs the wide steering range, so the instructor names the
  nosewheel steering button (Shift + M): ±45° in place of ±15° (TO 1F-15A-1, [research/f15baz.md](research/f15baz.md)
  §10.6).
- **Engine fire (2.5)** follows the TO's order: the light pushed, the throttle OFF, DISCH.
- **Bingo:** 3,000 lb within 40 NM of Tel Nof, 4,000 lb from the Negev, the Ovda range and the AWACS and tanker areas:
  the TO's cruise charts for the way home, a go-around and the 1,500 lb of FUEL LOW (inferred). The alternate is
  Hatzerim.
- **Routes** (inferred, away from the borders and the prohibited areas): 3.1 over the northern Negev at 15,000 ft; 3.2
  at 500 ft between Kiryat Gat and Be'er Sheva; the formation's box over the sea off Ashdod; the fights and the range
  as every jet's, the way there and back over 31.35° N 34.69° E. Missions `f15c_<phase>_<lesson>`, menu ids ending in 5.
- **A jet's own list line:** `course.json` `lines` (`{jet: {"en", "he"}}`) on a lesson replaces its `line` for that
  jet, where the common one names a display, a limiter or a weapon the jet lacks.

| Figure (§16.6) | the Baz |
|---|---|
| Empty mass | 12,950 kg |
| Take-off speed | 133 kt at 12,950 kg, 138 kt at 16,783 kg, 158 kt at 25,000 kg (the model's lift-off) |
| Final AoA | 10.8° (the 6-DoF's on-speed final: the TO's 20 to 22 units) |
| Slow flight | 200 kt (inferred) |
| Corner speed | 350 kt: the slowest speed at which the full pull gives 7.33 G (the model's; no published figure) |

## 17. The instructor's calls
The instructor's calls in flight (§18.2.3) are data: each lesson's `calls` in its
phase's lesson file (§16.1), read by `crates/iaf-tools/src/calls.rs` (module `calls`, the call engine). The game runs
them in `modern-iaf/flight/instructor_calls.gd` through `IafCalls`.

### 17.1 How the calls fire
A call fires when the call before it has fired and every test of its `when` holds (§17.2); calls whose tests hold
together fire in the same moment, in order. So a step can carry any number of calls and a call any number of lines,
said one after the other. With `new` the call's tests must first fail after the call before it fired (a step that
comes a second time, such as the initial point after the demonstration, or the jet dark at the end of a lesson that
started dark). A call with `before` stands outside the order: it is said each time its `when` comes to hold, until
its `before` test has held once (§16.1). A call with `startup` is left out once the pilot has passed phase 1 (every
lesson of the course logbook's first phase passed, §13.3), a call with `jets` is said only in those jets, and a
check ride has no calls.
In a line, `{rwy}` is the runway in use: said "two five right" and shown "25 right" / "25 ימין"; in Hebrew a leading zero is said and shown ("אפס שבע
שמאל", "07 שמאל") (the tower's way,
[sound.md](sound.md) §3).

### 17.2 The tests
The rules of §16.3's tests. Each reads one frame: the jet's place in the engine frame, its altitude, speed, heading,
bank and climb, the engine's RPM, the INS and the electrical power, the checklist card's ticked items, the tower's
answers and the radio calls made. Places are measured from the threshold of the runway in use (the mission's, turned into
the wind) along its centreline and across it. Every figure is inferred.

| test | holds |
|---|---|
| `start` | always: the lesson's start |
| `idle` | the engine at 60 % RPM or more (the idle, §3.1) |
| `aligned` | the INS aligned with the avionics on |
| `hold_point` | on the ground, stopped (below 3 kt), within 150 m of the lineup point and not yet on the runway past the holding point (more than 50 m short of the lineup point: Nevatim's holding point lies on the centreline, §3.3's rule) |
| `lined_up` | on the ground, stopped on the runway's first half no more than 50 m short of the lineup point, on its heading within 30° |
| `initial` | in the air on the extended centreline 2 to 6 NM out, within 1.5 km of it, on the runway's heading within 30° |
| `over_runway` | in the air over the runway, within 500 m of its centreline |
| `downwind` | in the air on the reciprocal heading within 30°, 500 m to 4 km abeam the runway |
| `final_turn` | in the air abeam the threshold or past it, 500 m to 4 km out |
| `final` | in the air up to 6 km out, within 150 m of the centreline, on its heading within 10°, wings within 10° of level |
| `touchdown_zone` | below 300 ft over the first 3,000 ft of the runway |
| `climb_out` | in the air past the threshold, above 300 ft, climbing 300 ft/min or more |
| `slowed` | on the ground on the runway at 40 kt or less |
| `parked` | on the ground, stopped within 30 m of where the flight started |
| `engine_off` | the engine not running |
| `power_off` | no electrical power (the flight model's power 0: not even the battery) |
| `item:<id>` | the card's item `<id>` ticked (`card.gd` `done`, §12) |
| `cleared:<phase>` | the tower's clearance for `startup`, `taxi` or `takeoff` given (`Cleared::of`, §3.3) |
| `failure:<id>` | the failure `<id>` on (`IafFlight.failures` `active`); the engine fire only while it burns (`fire`), so a second fire is a new step |
| `alt:<ft>` | in the air at least `<ft>` above the field's elevation |
| `steerpoint:<n>` | in the air within 1 NM of the route's steerpoint `<n>` (1 the first; the frame's `route`, `terrain_view.gd` `route` in the engine frame) |
| `aoa:<deg>` | in the air at an angle of attack of at least `<deg>` |
| `g:<g>` | in the air at a load factor of at least `<g>` |
| `called:<call>` | the pilot made the radio menu's call `<call>` (`sim_flight.gd` `called`, §8; a flight command `<command>:<addressee>`, an AWACS request answered `awacs:<request>`, the tanker's request `tanker`) |
| `airborne` | in the air |
| `in_slot`, `flight_joined`, `flight_landed` | the flight's facts (`IafAi.facts`, §16.3, §16.8) |
| `lead_order:<order>` | the AI lead gave the order `<order>` (§16.8) |
| `tanker:<event>` | the tanker's event for the player's jet came (`tanker.gd` `player_events`, §16.3) |
| `fight_on` | the lesson's aggressor round started (`instructor_calls.gd` `_fight`: the Aggressor node there) |
| `fight_done` | the round's last engagement ended (the node's `done`) |
| `kills:<n>` | the player's kills at least `n`: aircraft the player destroyed and the round's simulated kills by the player (`_kills`) |

### 17.3 In the game
`sim_flight.gd` starts the calls when the mission flies a course lesson (`IafCalls.lesson_of`: the lesson's
`missions`, §16.1; `start_calls(key)` starts any lesson's). `instructor_calls.gd` reads the flight's state five times a
second and asks `IafCalls.tick` for the lines that come now. Each line's clip plays on the speech queue after any
call already playing; its subtitle shows while its clip plays (from the clip's start to its end), in the screen's language, with the other language kept
for a language change (`radio.gd` `bilingual`, `cue_subtitle`). The signal `said(call)` names each call said; the
demonstration starts on `my_controls` (`sim_flight.gd` `_on_call`: `instructor.gd` `demo`, §14). The demonstration lands and stops (§14), so lesson
2.2's hand-over call ("Your controls") comes as it rolls out (`slowed`), and the demonstration shows neither
hand-over line a second time.

**The voice:** in English Kokoro `af_aoede` at speed 1.0 (the role `instructor` in `voices.json`;
[sound.md](sound.md) §3); in Hebrew BlueTTS's `tamar` saying each line's `he` text, its English terms and figures
read as `he.terms` gives them ([sound.md](sound.md) §3.1). The F-16s' instructor sits in the back seat on the intercom: the helmet chain, always
live, no key clicks. The F-35I's flies a second jet: the radio chain with the key clicks. `iaf-sim voices` says each
line into `ins_<phase>_<lesson>_<call>_<n>.ogg` (`insr_…` on the radio), a line with `{rwy}` once for each runway end
of each jet's home base (`…_25r.ogg`), and `iaf-sim voices --he` each again into `he/tamar/` (the runway said digit by
digit with its leading zero, "אפס שבע שמאל"); `iaf-sim own` deploys them with the other clips. In Hebrew
`sound_table.gd` plays the Hebrew clip (`hebrew`, the role `instructor`), so the subtitle's time and the pass's pause
follow its length. The debrief has no voice.

**The Hebrew lines** are written as spoken Hebrew, the way an IAF instructor talks ([sound.md](sound.md) §3.1 lists the
sources): the instructor speaks of the flight in the first person plural ("נמריא", "נבדוק") and of herself in the
singular feminine ("אני לוקחת"), and tells the pilot in the singular, in the pilot's gender (the user, 3 December 2026:
"as singular, but can we have female/male as they checked in their profile?"). A line that addresses the pilot has
`he` (to a man) and `he_f` (to a woman), for example "קח את המטוס." / "קחי את המטוס."; a line said alike to both has
`he` only. The gender is the voice picked on the Pilot screen (`Settings.radio_voice()`, the one the player's own radio
calls take): `instructor_calls.gd` shows that line's subtitle (`IafCalls.tick`'s `he` or `he_f`, `calls.rs`
`line_he`) and `sound_table.gd` `hebrew` plays its clip from `he/tamar/f/` for a woman.

### 17.4 Checks
`cargo test -p iaf-tools --lib calls`: every test of §16.3 has its rule; lesson 1.1's calls in the Sufa, each at its
checklist item, the radio check and the jet dark, and the Adir's own; the overhead pattern's tests flown as a script
of frames, each call in order, once, at its step; a `new` call that waits for its step to come again; `{rwy}`; the
start-up calls left out after phase 1, none in a check ride or another jet's; the runway's words and the clips' names
(the intercom's and the radio's), the Hebrew runway's words with the leading zero, a line's Hebrew by the pilot's
gender (`line_he`). `cargo test -p iaf-tools --lib sim::`: every instructor line said in Hebrew with every term read
(`instructor_he`), a woman's line under `f/` and a line said alike once (`instructor_files_he`), the instructor's
Hebrew clips in `voices_he.json`. `modern-iaf/tests/test_instructor_calls.gd` flies lesson 1.1's mission in the Sufa:
the mission starts its calls by itself; a scripted frame per step gives the calls in order, one clip a line played,
the subtitles in English and Hebrew.

## 18. The course plan

This section is the plan for Modern IAF's training lessons: the course for each jet, what a lesson is, how the instructor
works, and how a lesson is briefed and graded. The course's data, its grades and its screens are built
(§18.5), and the lessons of all eight phases for the four jets (§16.4, §16.7 to §16.13) and the Baz (§16.14). The ten earlier training missions are not part of it: the course replaces them in
the front end (the user, 28 Nov 2026: "The current existing train should be deleted, o/c. It replaces them"). The user decided it in a planning talk on 28 November 2026; the 12 and 13 November
decisions that still stand are marked with their date.

The pass and fail rules are in §3 and §13, the briefing and debrief screens in [front-end.md](front-end.md) §10 and
§13.

### 18.1 The course

- **A course for each jet.** The F-16D Barak, the F-16I Sufa and the F-35I Adir each get their own full course (the
  user, 28 Nov 2026). The two F-16 courses have the same phases and lessons, and are built together (the user, 28 Nov
  2026: "In parallel per jet. There shouldn't be much of a difference"). Their content differs only where the jets
  differ (avionics, stores); the instructor's calls name checklist tasks, so most lines serve both jets.
- **A staged course** of eight phases, in the order of a real conversion course. Each phase has three to six day
  lessons, a night lesson, then a check ride.
- **Everything is open** (12 Nov 2026, again 28 Nov): any lesson of any phase can be flown at any time. The logbook
  shows the course's progress.
- **Where:** each course flies from its jet's home base. Cloud appears in the navigation and instruments phase.
- **Night in every phase.** Each phase ends with the same exercises at night (BFM excepted), just before its check
  ride (the user, 28 Nov 2026: "Maybe instead of sperate night phase every section will end with 'same thing, in
  night'"). The check rides of phases 3, 5 and 8 are flown at night, the rest by day. Every other lesson is by day.
- **One range for every course.** The air-to-ground and threat lessons (phases 5 and 8) use the same range in the
  southern Negev, in the training complex by Ovda[^atc]; the flight time to it differs by base (the user, 28 Nov 2026:
  "The range should be in the same place always, so it can be different time to arrive"). From Ramon it is short,
  from Nevatim longer, from Ramat David the longest. The range's real name and layout are not published, so the sim's
  range is inferred: open desert 15 to 30 km north of Ovda with a bombing circle, a strafe row, three SAM sites and
  range control ([data-formats.md](data-formats.md) §5.2).

| Jet          | Home base   | Instructor                        |
| ------------ | ----------- | --------------------------------- |
| F-16D Barak  | Ramat David | in the back seat, on the intercom |
| F-16I Sufa   | Ramon       | in the back seat, on the intercom |
| F-35I Adir   | Nevatim     | in a second F-35I, on the radio   |

Each base is one of the five built airbases ([airbases.md](airbases.md)). Each is where its jet's new pilots train:
an F-16 pilot converts in the squadron the pilot joins, an F-35I pilot in 117 Squadron at Nevatim
([research/training.md](research/training.md) §1).

### 18.2 A lesson

#### 18.2.1 The start

Every lesson starts parked, cold and dark, with the full real start-up (12 Nov 2026, again 28 Nov). Once the player
has passed the Ground and start-up phase, the instructor no longer explains the start-up, the switch highlights are
off, and long waits (the INS alignment, the taxi) can be sped up with time acceleration.

#### 18.2.2 The briefing

The user asked for the IDF / IAF format (28 Nov 2026: "brief/debrief in idf/iaf format (mission, target, ours,
enemies etc)"). No source for an IAF sortie briefing's sections was found (searched 28 Nov 2026, in English and
Hebrew), so the sections are put together from three sources:

- the IDF ground forces' operations order: at least the enemy, our forces and the mission, with the intent added
  after the mission[^pkmb];
- the NATO / US Army five-paragraph order, for the rest of the order: situation, mission, execution, support,
  command and signal[^opord];
- the user's own list: mission, target, ours, enemies.

Every briefing opens with two short paragraphs (the user, 28 Nov 2026: "Always start with short paragraph on
mission, short paragraph on target (in case of lesson: the pilot will be able to do x after this lesson, for
example)"):

- **Mission:** who flies, what, where and when, in two or three sentences.
- **Target:** what the flight is for. In a lesson it is what the pilot can do after it ("After this lesson you can
  fly the overhead break and land within the touchdown zone"). In a later mission it is the mission's target.

The order's other sections follow. Weather and area, and Coordination and safety, are inferred: they hold what a
sortie briefing needs that an order's sections do not name. The sections are replaced if an IAF source is found
(§18.7). In Hebrew and English:

| Section                     | What it holds in a lesson                                                          |
| --------------------------- | ---------------------------------------------------------------------------------- |
| Mission                     | The opening paragraph: who, what, where, when                                      |
| Target                      | The second paragraph: what the pilot can do after the lesson                       |
| Situation: enemy            | What the lesson puts against the player: none, a drone, aggressor jets, SAM sites  |
| Situation: our forces       | The aircraft: their number, type and callsigns; the other units taking part (tower, range control, AWACS, the tanker) |
| Situation: weather and area | Weather, time, the base and runway, the area or range                              |
| Execution                   | The steps in order with their diagrams, the numbers to hold (speeds, altitudes, headings, G), the range's target or the drone where the lesson has one, the graded items with their standard |
| Coordination and safety     | Height floors, the range's rules, bingo fuel, the alternate airfield, "knock it off" |
| Command and signal          | Callsigns, frequencies, code words                                                 |

The IDF order's intent is folded into the Target paragraph: in a lesson both say what a good result is (inferred).

**A diagram for every manoeuvre** (the user, 28 Nov 2026: "The brief should include pic on every maneuver etc"):
the Execution section shows each manoeuvre and procedure of the lesson as a drawn diagram, in the style of a briefing
board or a flight manual. A diagram is a top view, a side view or both: the flight path with arrows, and the speed,
altitude and G at each key point, its labels in Hebrew and English. Examples: the overhead pattern, the go-around,
the flameout pattern, a rejoin, the CCIP dive, the high and low yo-yo, the break turn, the SAM's reach and the way
round it, the tanker's pre-contact and contact positions. The diagrams are our own drawings. The same diagrams are on
the notebook's Lesson tab beside their steps (the user, 28 Nov 2026).

The map stays as on today's briefing page ([front-end.md](front-end.md) §10): base, runway, area, route and
steerpoints. The sections replace the page's mission card's content.

The player learns everything in the briefing before the flight (the user, 28 Nov 2026: "You know in advance
everything you would need to do so you can prepare"). The same steps and limits are on a Lesson tab in the checklist
notebook (§11) during the flight.

#### 18.2.3 In flight: the instructor

- **The instructor says only what comes next** (the user, 28 Nov 2026: "Talk through only what you need to do/will
  be doing next. You fly it. Get debrief"). A call names the task at the level of the checklist, never a switch to
  click (the user, 28 Nov 2026: "just something like 'follow the checklist to start engine'"); lessons 1.1 and 1.2 alone
  name each switch and its panel (Approvals A224, 22 Dec 2026). Examples: "Follow the
  checklist to start the engine." "Next: line up runway 25R and hold." A call comes when the player has finished the
  step before it. This replaces the 12 Nov "full talk-through" that explained every step.
- **Fewer calls as the course goes.** The first phases name every step; later phases name only the change to the next
  exercise.
- **No corrections in flight.** The instructor does not comment on a mistake; every fault waits for the debrief.
  The one prompt is in lessons 1.1 and 1.2: the power off too early, which would leave the lesson without an end
  (§16.2).
- **No safety calls.** In danger (low altitude, over-G, gear up on final) only the jet's own warnings speak (Betty,
  the gear horn), as in the real jet.
- **One demonstration.** In the overhead-break lesson (phase 2, lesson 2, §18.3) the F-16 instructor says "my
  controls", flies one full pattern with the stick and throttle moving, then says "your controls". The F-35I instructor leads the same
  pattern in front of the player. No other lesson has a demonstration.
- **Voice:** in English Kokoro `af_aoede` (12 Nov 2026; the user picked it from three samples on 28 Nov 2026), in
  Hebrew BlueTTS's `tamar` (§17.3), with subtitles in the screen's language. Lesson 2.2's script stands as written (the user, 28 Nov 2026: "A136 is ok, we will fix the voices or add
  more longer talking when we work on each mission").
- **The calls are data** (§17): per lesson its calls in order, each with the flight state
  it waits for and any number of lines, and any number of calls on one step. A call may explain how to do something
  at any moment of the flight, for as long as the lesson needs (the user, 28 Nov 2026: "O/c ours can have more talk
  etc.").
- **Switch highlights** in the 3D cockpit mark the switches and gauges of the current step (12 Nov 2026). The player
  can operate every switch at any time and in any order, and the result is real (11 Nov 2026).

**The 1998 game's instructor, a model for the talk.** The user, 28 Nov 2026: "See how the instructor there explain
how to do what, sometimes mid flight etc." What its training missions' instructor does[^iaf98] is a floor for ours,
not a limit (described here in our words; none of its lines is used):

- **Kinds of call:** an introduction with the sortie's aim; how to do the next step, with its numbers (the rotation
  speed, the climb attitude, the approach speed and angle); a checklist read aloud with the player; what a display or
  a sight shows and how to use it; a demonstration flown on the autopilot, then the hand-over; a reminder before the
  second try; praise when a step is done.
- **When:** at the flight's start (seconds in), at places on the route (the jet within some tens of metres of a
  marker, or past one by more than a kilometre, checked every 4 s), one call after another as each step is done,
  and in the air at the pattern's turning points (the turn onto downwind, the base turn, the final turn as the ILS
  localizer moves)[^runtime].
- **How long:** from two words of praise to about 90 words (the wingman commands, one key after another); most how-to
  calls are three to five sentences.

Ours keeps the plan's rules above (the task at the checklist's level, no switch or key named after lesson 1.2, no
corrections and no safety calls). Its calls are data, so a lesson can carry each of these kinds of call (inferred).

#### 18.2.4 The debrief

The debrief follows the IDF's debrief (תחקיר) order: what happened, what should have happened, the gap between
them, then the conclusions and the lessons to apply[^tahkir]. On today's debrief page ([front-end.md](front-end.md)
§13) this is:

1. **What happened:** the flight's track on the map, with each fault marked at the place it happened, and the
   mission clock.
2. **Each graded item:** what should have happened (its standard), what was flown, the gap, and its grade.
3. **Conclusions and lessons:** the lesson's grade, then the instructor's one-line lessons for next time, on the
   page only, with no voice (the user, 28 Nov 2026: "No need for the instructor to read the debrief").

The grades:

- **A grade for each item**, with one instructor comment, on the US Navy's flight-training scale[^cnatra-scale]:
  Unsatisfactory (below the minimum standard, or flown in a dangerous way), Below average, Average (within the
  standard), Above average (small deviations, corrected at once). Each item is judged against its own standard, not
  against other players[^cnatra-absolute]. The lesson as a whole is graded Pass, Marginal or
  Unsatisfactory[^cnatra-sortie]. No published IAF sortie scale was found (searched 28 Nov 2026, in English and
  Hebrew); if one is found later, it replaces this one.

A lesson passes when no item is Unsatisfactory. It is Marginal when it passes with an item Below average: it counts
as passed, and the logbook shows Marginal so the player knows a clean pass is still open (the user, 28 Nov 2026).
A failed lesson is flown again in full; the logbook keeps the best
attempt. A crash or a fail ends the lesson at once and opens the debrief; "Fly again" opens the briefing (13 Nov
2026). There are no checkpoints.

#### 18.2.5 The check ride

The last lesson of each phase is its check ride: one mission that covers everything from this phase and every earlier
phase (the user, 28 Nov 2026). The instructor gives the briefing and the debrief only: no calls in flight and no
switch highlights. The notebook stays available. The check ride is graded like any lesson.

The formation phase's skills appear only in its own check ride, because only that phase flies with wingmen.

**Emergencies in every check ride.** There is no emergencies phase: each emergency is taught in the phase whose skill
it uses (the user, 28 Nov 2026, "Can emergencies be folded?", "Fold them"). From check ride 2 on, every check ride
gives one unannounced emergency already taught, at a random time. The briefing says that one may happen, not which
one.

### 18.3 The phases and lessons

The lessons below are the F-16 courses'. The F-35I's differences are in §18.4. Each phase ends with its check ride.

#### Phase 1: Ground and start-up

1. **Cockpit and power.** Battery and main power, the displays, the warning lights, the radio check. No engine.
2. **Engine start and INS.** The full start-up with the stored-heading alignment, then the shutdown.
3. **Taxi and radio.** The ground calls, the taxi to the runway's hold point, back to the shelter, the shutdown.
4. **At night:** the start-up with the cockpit lighting and the NVIS setting, the taxi by night.
5. **Check ride 1.** Start-up, radio, taxi to the runway, line-up, taxi back, shutdown.

The help line above the notebook appears in lesson 1 only (13 Nov 2026).

#### Phase 2: Basic handling, the pattern and landing

1. **Take-off and first flight.** Take-off, climb, level turns, return and a straight-in landing.
2. **The overhead break and landing.** The instructor's one demonstration (§18.2.3), then the player flies the pattern.
3. **Touch-and-go and go-around.** Closed patterns, a touch-and-go, a go-around from short final.
4. **High AoA and G.** Slow flight, the AoA and G limiters, a turn at the corner speed.
5. **Take-off abort and engine fire:** an engine fire on the take-off roll (the abort), and one in flight.
6. **Flameout and airstart:** a flameout, the airstart, and the flameout landing (the simulated flame-out pattern).
7. **At night:** take-off, the pattern and landing by night, with the goggles (F-16s) or the DAS night camera in
   the helmet (F-35I).
8. **Check ride 2.**

Built for the four jets: the lessons' missions, briefings, Lesson tabs and calls (§16.7).

#### Phase 3: Navigation and instruments

1. **Steerpoint navigation** at medium altitude with the ICP and DED.
2. **Low-level navigation** along a route of steerpoints.
3. **Instrument approach** in cloud: the TACAN and ILS approaches.
4. **Systems failures:** hydraulic and electrical failures, the EPU, the flight controls' backup modes, flown on the
   standby instruments.
5. **At night:** low-level navigation with the goggles or the DAS night camera.
6. **Check ride 3**, at night.

Built (§16.10): the routes and the approach fixes are ours; lesson 3.3 flies in the
mission's own heavy rain and cloud deck; lesson 3.4 gives its failures one after the other.

#### Phase 4: Formation and flight lead

The only phase with AI wingmen (the user, 28 Nov 2026).

1. **Wingman:** formation take-off, close and route formation, the rejoin.
2. **Tactical formation:** spread formation, the tactical turns.
3. **Lead a pair:** the element commands, the pair's recovery and landing.
4. **Lead a four-ship:** the flight's commands, the take-off and landing order.
5. **At night:** formation and the rejoin by night.
6. **Check ride 4.**

Built (§16.8): the AI lead and wingmen, the tactical turns and the flight's commands.

#### Phase 5: Air-to-ground

At the range (§18.1).

1. **Unguided bombs** with CCIP.
2. **Gun strafe.**
3. **Guided bombs:** GPS bombs, and laser bombs with the targeting pod.
4. **At night:** bombing at the range with the targeting pod (F-16s) or the EOTS (F-35I), GPS and laser
   bombs.
5. **Check ride 5**, at night.

Built (§16.12) at the Ovda range.

#### Phase 6: AWACS, ground control and the tanker

1. **Check-in and the picture:** the AWACS check-in, picture calls, bogey dope.
2. **Vectors:** vectors to a contact, the hand-off, the return.
3. **Air refuelling:** the controller's vectors to the tanker, the join-up, contact, taking fuel, the disconnect
   (the user, 28 Nov 2026: "Can phase 10 be fold into one lesson in other phase?").
4. **At night:** the tanker by night.
5. **Check ride 6.**

Built (§16.9).

#### Phase 7: Air-to-air

Drones are shot down for real. Against a jet, shots are simulated as in real training: the shot's call ("Fox 3"), the
"kill" call, the killed jet leaves the fight, and "knock it off" ends the round (the user, 28 Nov 2026).

1. **Intercept a drone:** radar search, lock, a missile shot on a target that does not manoeuvre, guided by a ground
   controller (12 Nov 2026).
2. **BVR against aggressors:** beyond-visual-range shots on aggressor F-16s that manoeuvre.
3. **Offensive BFM:** from behind an aggressor: lag, lead and pure pursuit, the high and low yo-yo, IR missile and
   gun tracking.
4. **Defensive BFM:** with an aggressor behind: the break turn, the guns and missile defence, the reversal.
5. **Against enemy types:** BVR and BFM against the enemy fighters the campaigns use.
6. **At night:** the drone intercept and BVR by night (no BFM at night).
7. **Check ride 7.**

The BFM lessons (3 and 4) fly several engagements against an aggressor F-16. Each starts from a set-up in the air
(for example "you at his six o'clock, 3,000 ft"); "knock it off" ends it and the next set-up starts (the user, 28 Nov
2026). Phase 7 has five day lessons, by the user's choice. Built (§16.11).

The aggressors are F-16s flown by the enemy AI with adversary tactics; the enemy types come only in lesson 5 (the
user, 28 Nov 2026: "Aggressors first, enemy types later").

#### Phase 8: Threats and electronic warfare

At the range (§18.1), with its SAM sites.

1. **The RWR and countermeasures:** reading the threat display, chaff, flares and the turn to 3 or 9 o'clock
   against a SAM's launch.
2. **Defeat a SAM:** the notch and terrain masking.
3. **Strike a SAM site:** find the site with the RWR and the jet's sensors, stay outside its reach or behind
   terrain, and destroy it with GPS bombs. No jet in the sim carries an anti-radiation missile: the IAF strikes air
   defences with bombs and stand-off weapons, not radar-homing missiles
   ([research/anti-radiation.md](research/anti-radiation.md) §2, §4).
4. **At night:** SAM defence by night.
5. **Check ride 8**, at night: the course's last, a full sortie.

Built (§16.13) at the Ovda range, its S-300 site left out.

The course has 31 day lessons, 8 night lessons and 8 check rides, 47 in all.

### 18.4 The F-35I course

The F-35I course has the same phases. Its differences:

- The instructor flies a second F-35I and talks on the radio; the demonstration is "follow me" (§18.2.3).
- Its start-up, emergencies and systems lessons follow the F-35's own procedures (the F-35 has no EPU and no back
  seat).
- Its weapons and threat lessons use the F-35I's own stores and sensors (the GBU-31 and GBU-39; its DAS and EW
  picture).

The F-35I's avionics are built ([status.md](status.md)), so its course is built at the same time as the F-16 courses
(the user, 28 Nov 2026).

### 18.5 The front end

The course keeps the front end's design system ([front-end.md](front-end.md) §4): every screen, card, list row,
mark and colour below reuses one that exists (the user, 28 Nov 2026: "Keep the current design system. Never invent
something"). Anything the existing screens do not have is proposed on the Approvals page and built only on the
user's yes. The route is Hangar → Missions → Training → a phase → the briefing:

- **The phases (built, Approvals A130):** Training opens a screen of eight phase cards in the Missions screen's card
  look ([front-end.md](front-end.md) §2.2): each card has the phase's number, its title and the pilot's progress in it.
- **A phase's lessons (built, Approvals A131):** a card opens its lessons in the section-list look: the day lessons,
  the night lesson and the check ride, each with what it trains and its best result (Pass, Marginal, Unsatisfactory
  or not flown yet). A lesson opens its briefing.
- **Changes to existing screens (built, Approvals A132–A135):** the briefing's sections and diagrams (§18.2.2,
  [front-end.md](front-end.md) §10.3), the debrief's grades and fault markers (§18.2.4, [front-end.md](front-end.md)
  §13.1), the notebook's Lesson tab (§11), and the course's progress in the Pilot screen's
  logbook ([front-end.md](front-end.md) §3).

The briefing's diagrams use the look of the sim's existing drawings and the notebook's approved look
(13 Nov 2026), not a new style.

### 18.6 What the lessons need

The capabilities the courses need are built: the briefing, grades, calls, demonstration, failures, approaches,
wingmen, AWACS, aggressors, sites and tanker (§13–§17). Not built: time acceleration on the ground
after phase 1.

### 18.7 Without a public source

Each of these was searched for (28 Nov 2026, in English and Hebrew) and no public source gives it; the course uses
what the sections above name.

- **The F-35I's own procedures** where they differ from the F-16s' (§18.4): what is public is mapped to each emergency
  lesson in [research/training.md](research/training.md) §2; the steps beyond it are inferred.
- **The range:** its real name, place, targets and range control's callsign; the sim's range is inferred (§18.1).
- **The IAF's own briefing and debrief headings:** the sections above follow the IDF's general order and debrief.
- **The IAF's own grading scale:** the course grades on the US Navy's flight-training scale (§18.2.4).
- **Hebrew names** for some phases and lessons: the terms found and the phase names built from them are in
  [research/training.md](research/training.md) §3, with the terms no source gives.

[^ins]: F-16.net forum, "INS alignment time and time to takeoff from cold start" (a normal alignment about 8 minutes, a stored-heading alignment about 90 s), https://www.f-16.net/forum/viewtopic.php?p=7943; Eagle Dynamics forum, "What is the difference between stored INS align and normal INS align in the F-16C Viper", https://forum.dcs.world/topic/267433-what-is-the-difference-between-stored-ins-align-and-normal-ins-align-in-the-f-16c-viper (both weak: forums)
[^w-f16]: Wikipedia, "General Dynamics F-16 Fighting Falcon", Specifications (F-16C Block 50 / 52): empty weight 18,900 lb (8,573 kg), https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon
[^w-f35]: Wikipedia, "Lockheed Martin F-35 Lightning II", Specifications (F-35A): empty weight 29,300 lb (13,290 kg), https://en.wikipedia.org/wiki/Lockheed_Martin_F-35_Lightning_II
[^bms]: Falcon BMS forum, "Rotation speed" (the take-off speed 70 kt plus 3 kt per 1000 lb of gross weight; rotate at 170 kt with an air-to-air load, 180 kt heavy), https://forum.falcon-bms.com/post/314659
[^wn]: WION, the F-35's minimum lift-off speed about 165 kt (weak), https://www.wionews.com/photos/how-does-the-f-35-fighter-jet-stand-out-in-takeoff-speed-and-design-here-s-its-minimum-lift-off-speed-1752767093279
[^ayton]: Mark Ayton, "Blue Sky OPS", AIR International, 26 April 2012, quoted on F-16.net, "Engine start up procedure" (three switch selections: battery, IPP, engine; "After 90 seconds, if there are no problems, the aircraft declares itself ready for flight"), https://www.f-16.net/forum/viewtopic.php?p=317934
[^ep]: F-16 emergency procedures flashcards (sim community, after the T.O.; weak): "Retard THROTTLE to OFF, MONITOR FTIT indicator, If FTIT remains above 500C, MOTOR ENGINE with JFS until FTIT is below 200C", https://m.brainscape.com/flashcards/6169806/packs/9535586
[^bmshot]: Falcon BMS forum, "Recover from hot start" (a player: after the throttle to cutoff the "RPM die slowly"; weak: a forum, a simulation), https://forum.falcon-bms.com/post/267868
[^fgcanopy]: FlightGear F-16 (github.com/NikolaiVChr/f16 at ef4f192, GPL-2.0-or-later): `Models/F-16.xml`, the canopy's rotate animation (`canopy/position-norm` × 30°, centred aft of the cockpit), and `Systems/jsb-controls.xml`, `fcs/canopy-control-1` (shut to open in 10 s), https://github.com/NikolaiVChr/f16/blob/ef4f192f06243cf4061c2be794511db0576ac2f9/Systems/jsb-controls.xml
[^f16canopy]: Wikimedia Commons, "F-16 Vipers NL Air Force Days (9320352297)" (an F-16AM, its canopy up, seen from the side; the frame's lower edge 32.7° over the sill's 2.5°), https://commons.wikimedia.org/wiki/File:F-16_Vipers_NL_Air_Force_Days_(9320352297)_(2).jpg
[^chk]: F-16 checklist (sim community, after the T.O. checklist; weak): "THROTTLE – Advance to IDLE (20% RPM Min)", https://www.scribd.com/document/38303072/Checklist-Main
[^jfs50]: F-16.net forum, "JFS and avionics question" (the flight manual: "As the engine accelerates through 50 % rpm, a sensor causes the JFS to shut down automatically"; about 50 % on a P&W and 54 % on a GE engine), https://www.f-16.net/forum/viewtopic.php?p=13518
[^f16net]: F-16.net forum, "Main PWR on the F-16", Davis83, 7 December 2010 (the engine self-sustaining at about 52 % RPM, the JFS disengaged, the engine driving the hydraulic pumps and the main and standby generators), https://www.f-16.net/forum/viewtopic.php?p=186672
[^oa-llrm]: OurAirports, Ramon Airbase (LLRM), frequencies: APP 120.9 MHz, https://ourairports.com/airports/LLRM/
[^oa-llrd]: OurAirports, Ramat David Airbase (LLRD), frequencies: TWR 118.6 MHz, APP 125.8 MHz, https://ourairports.com/airports/LLRD/
[^oa-llnv]: OurAirports, Nevatim Airbase (LLNV), frequencies: APP 120.9 MHz, https://ourairports.com/airports/LLNV/
[^oa-llek]: OurAirports, Tel Nof Airbase (LLEK), frequencies: APP 120.9 MHz, https://ourairports.com/airports/LLEK/
[^haf]: Lockheed Martin, T.O. GR1F-16CJ-1, Flight Manual, Hellenic Air Force F-16C/D Block 50/52+, 15 October 2002, change 1 of 15 June 2003, section II "Normal Procedures" (the parent text of the -1CL-1 checklist), pp. 2-3 to 2-30; the scramble's STOR HDG alignment p. 2-30; a public copy, https://archive.org/details/haf-f-16
[^bmscl]: Combat sim checklists, Falcon BMS "Main Volume" (derived from the -1CL-1; weak: a simulation's), http://www.ravico.com/ST/Download/Checklists/BMS/Checklists/1107_02_main.pdf
[^afi]: US Air Force, Air Force Instruction 11-2F-35A, Volume 3, "F-35A Operations Procedures", 7 June 2012 (OPR ACC/A3TO; its cover: "RELEASABILITY: There are no releasability restrictions on this publication"; a text of the jet's development years, which leaves limits and checklists to the flight manual), published on the Air Force's e-Publishing site, https://www.e-publishing.af.mil
[^hmdhe]: Hebrew Wikipedia, "תצוגת קסדה עילית", through its mirror https://www.hamichlol.org.il/תצוגת_קסדה_עילית
[^airbrake]: Hebrew Wikipedia, "ספוילר (תעופה)" ("מעצורי אוויר, המגדילים משמעותית את כוח הגרר"; second-hand: read in a search engine's quote of the mirror's page), https://www.hamichlol.org.il/מחבלי_זרימה
[^birdhe]: Maariv, "הפחד הגדול של כל טייס: ציפורים במסלול ההמראה והנחיתה" (the press's term, "פגיעת ציפור"; second-hand: a search engine's listing), https://www.maariv.co.il/lifestyle/travel/article-1169648
[^bdh]: Hebrew Wikipedia, "בדיקות חיוניות" (בד"ח: the checklist booklet; its sections before and after the take-off and the landing), through its mirror https://www.hamichlol.org.il/בדיקות_חיוניות
[^raam-to]: USAF, TO 1F-15E-1, *Flight Manual, USAF Series F-15E Aircraft*, 15 August 1990, change 2 (section I: the electrical and hydraulic systems, the emergency brake system; section III: "Airstart" pp. 3-14, 3-15, "Generator failure" and "Double generator failure" p. 3-23, "Single-engine operation" p. 3-30, "Hydraulic failure" p. 3-32): https://archive.org/details/f-15-e
[^boltepu]: BoltFlight, "F-16 Emergency Power Unit (EPU): Function, Operation, and Safety" (the EPU "for approximately 10-15 minutes when the main engine fails"; it engages by itself on an engine shutdown in the air; the windmill "increasing RPM to 20-25%"; the JFS-assisted airstart "below 20,000 feet and airspeed is under 400 knots"; secondary), https://boltflight.com/f-16-emergency-power-unit-epu-function-operation-and-safety/
[^f16num]: Brainscape, "F-16 by the numbers" flashcards (12 % RPM: below it the main fuel pump does not give enough flow for an airstart; 20,000 ft / 400 kt for the JFS; secondary, a study set; second-hand: a search engine's listing), https://brainscape.com/flashcards/f-16-by-the-numbers-8760536/packs/14965827
[^haf3]: T.O. GR1F-16CJ-1 (as [^haf]), section III "Emergency procedures": "Engine fire" p. 3-61; "Airstarts" pp. 3-79, 3-80; "Electrical system failures", "Main and standby generator failure (in flight)" and "Main, standby, and EPU generator failure" pp. 3-43 to 3-45; "Air data malfunctions" p. 3-108; "Hydraulic malfunctions", "System A failure", "System B failure" p. 3-123; https://archive.org/details/haf-f-16
[^aviationist-2025]: The Aviationist, "Hydraulic Fluid Contamination and Ice Buildup Led to January F-35A Crash in Alaska", 26 August 2025 (as research/training.md), https://theaviationist.com/2025/08/26/eielson-january-2025-f-35-crash-aib-report/
[^aim-gs]: Wikipedia, "Instrument landing system", "ILS concept" (the glide slope "is normally transmitted to produce a
    centerline at an angle of 3 degrees above horizontal") and "Glide slope (G/S)" ("approximately 3° above horizontal");
    read 2026-11-28, <https://en.wikipedia.org/wiki/Instrument_landing_system>
[^icao-a2]: ICAO Annex 2, "Rules of the Air", §3.2.5 c: an aircraft in the vicinity of an aerodrome makes all turns to the left when approaching for a landing and after taking off, unless otherwise indicated or instructed by ATC.
[^nv-chart]: IAF GCU HQ (Mador Ta'avura), Nevatim transport chart, 13 October 2025, in the Israel AIP on gov.il ("Circle to land – southern circuit only"; the Nevatim circuit with its north and south entries); second-hand: a search engine's quote of the page, as the site refuses automated access, https://www.gov.il/BlobFolder/guide/aip/he/NEVATIM%20TRANSPORT%20CHART%2028.pdf
[^enr51]: Israel AIP, ENR 5.1 "Prohibited, restricted and danger areas", AIRAC 6 August 2026 (LLP14, LLP15 and LLP19 in the Negev and by Gaza, each "H24"), https://e-aip.azurefd.net/2026-08-06-AIRAC/html/eAIP/LL-ENR-5.1-en-GB.html
[^amc69-c]: General Civil Aviation Authority of the UAE, "AMC-69 UAE Radiotelephony Standards", issue 03 (1 February 2021), §3.9.2 ("XYZ DOWNWIND", "XYZ REPORT FINAL", "XYZ FINAL"), §3.10.4 ("UPS 36 CLEARED LOW APPROACH RUNWAY 09", read back "CLEARED FOR LOW APPROACH RUNWAY 09 UPS 36"), §3.10.5 ("XYZ RUNWAY xx CLEARED TOUCH AND GO"), §3.14 ("GO AROUND", "GOING AROUND", the pilot's go-around answered "ROGER"): https://www.gcaa.gov.ae/en/epublication/EPublications/Standalone%20AMC/AMC%20-%2069%20-%20UAE%20RADIOTELEPHONY%20STANDARDS%20-%20ISSUE%2003.pdf
[^pereg-a4-he]: Alon Pereg (IAF lieutenant colonel, reserve), "סולו ראשון במטוס עיט", Markia Shchakim, 10 June 2022 (the instructor taking the controls: "אני לוקח"), read 3 December 2026, https://sky-high.co.il/2022/06/10/סולו-ראשון-במטוס-עיט/
[^pkmb]: Ma'arachot (IDF), the update of the ground forces' operations order: at least enemy, our forces and
    mission, and an intent after the mission
    ([PDF](https://www.maarachot.idf.il/media/xutdstaw/עדכון-תוכנית-הפקמב-בכוחות-היבשה-למה-צריך-לעדכן-ומדוע-זה-הכרחי.pdf)).
[^opord]: [Operations order (Wikipedia)](https://en.wikipedia.org/wiki/Operations_order); the US Army's
    [OPORD outline](https://www.subr.edu/assets/subr/ArmyROTC/pics/Tac_OPORD_Outline.pdf).
[^tahkir]: IDF, guide to the values debrief: "what was", "what should have been", the gap, conclusions and lessons
    ([PDF](https://www.idf.il/media/g1cb0fyx/מנחה-לעריכת-תחקיר-ערכי-המערכה-על-הערכים_compressed-1.pdf)).
[^atc]: The IAF's Advanced Training Center by Ovda: "surface threat replicators"
    ([Air & Space Forces Magazine](https://www.airandspaceforces.com/gunfight-in-the-israeli-desert)); live-fire
    ranges, low-flying areas, and ranges with ground targets and SAM threats ([Key.aero](https://www.key.aero/article/knights-negev),
    quoted by a search engine: second-hand).
[^iaf98]: Jane's IAF (1998), its training missions 311 to 326: the instructor's spoken lines and subtitles, read on
    28 Nov 2026 in the data the setup converts from the player's own copy of the game (not in the repository).
[^runtime]: How the 1998 game fires them: [docs/mission-runtime.md](../../docs/mission-runtime.md) §4 and §7 (the
    take-off mission's markers and its chain of events).

[^cnatra-scale]: US Navy, Chief of Naval Air Training, CNATRAINST 1500.4F, the grade definitions
    ([page 60](https://navyflightmanuals.tpub.com/1500.4Fwch1&2&3&4&5/1500.4Fwch1&2&3&4&50060.htm),
    [page 61](https://navyflightmanuals.tpub.com/1500.4Fwch1&2&3&4&5/1500.4Fwch1&2&3&4&50061.htm)); CNATRAINST
    1542.146, [student performance measurement](https://navyflightmanuals.tpub.com/1542-146/Student-Performance-Measurement-1542-1460014-14.htm).
    These are 1999 to 2004 revisions.
[^cnatra-absolute]: CNATRAINST 1542.140C,
    [grading procedures](https://navyflightmanuals.tpub.com/1542.140C_wch1/Grading-Procedures-Aircraft-And-Training-Devices-1542-140C_Wch10034-34.htm).
[^cnatra-sortie]: CNATRAINST 1542.158B,
    [grading procedures](https://navyflightmanuals.tpub.com/1542.158B_wch2/Grading-Procedures-Aircraft-And-Training-Devices-1542-158B_Wch20047-47.htm).
