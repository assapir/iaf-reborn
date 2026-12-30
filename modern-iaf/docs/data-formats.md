# Modern IAF data formats

**Terms:** bdb = the object database the missions name (a converted `.bdb`, docs/formats/mis.md §4); hex key = a
field name of the converted JSON (`"0x514"`); Present record = a model entry of the bdb; engine frame = the game's
world metres (X east, Y north); the sim's is UTM 36N itself ([terrain.md](terrain.md) §2); "inferred" = our own reasoning; "open" = no source found.

Modern IAF keeps its units, weapons and missions as readable JSON under `modern-iaf/data/`. The compiler `iaf-sim`
(`crates/iaf-tools/src/sim.rs`; the bin `iaf-sim` is in `crates/iaf-setup`, run through setup's steps) turns them
into the files the shared readers already read, so no reader changes. This document gives each format, one full example and the compiled output.

```sh
cargo run -p iaf-setup --bin iaf-sim -- all [assets]   # or db / own / fm / airbases / missions alone
```

| step | reads | writes (under `assets/`) |
|---|---|---|
| `iaf-sim db` | `data/db/units/*.json`, `data/db/weapons/*.json`, `data/db/brains/*.json` (not the drafts in `data/db/drafts/`, §11) | `converted/missions/sim.bdb.json`; the key `"sim.bdb"` of `converted/objects/objects.json` (the other keys stay); `converted/own/resource/weaponsmotion/weapons.ibx` |
| `iaf-sim missions` | `data/missions/*.json`, the units | `converted/modern-iaf/missions/<id>.json`, `converted/modern-iaf/missions/missionlist.json` (menu id → `[<id>]`) |
| `iaf-sim airbases` | `data/airbases/*.json`, the terrain's heights (`converted/terrain/israel/`) | `converted/terrain/israel/airbases.json` and `airbases/<base>.png`, `converted/own/iaf.ibx`, `converted/own/terraintype.dat` (§12) |
| `iaf-sim terrain` | `data/airbases/*.json` (the outlines); `source/dem/` (GLO-30), `source/imagery/sentinel2/` (WorldCover tiles and listings, shared with the original game's imagery setup), `source/imagery/mapi2015/` (the Survey sheets); what is missing in the first two is downloaded into them ([terrain.md](terrain.md) §1.1) | `converted/terrain/israel/` (`L<l>/c_*.jpg`, `L<l>/h_*.png`, `meta.json`, `.work/`) |
| `iaf-sim own` | `data/sounds/soundprop.json`, `data/sounds/voices.json`, the clips `data/sounds/*.ogg` (with `en/` and `he/`), `data/keys.json`, `data/planes/_shared/cockpit/`, `data/planes/<jet>/cockpit/` | `converted/own/resource/soundfiles/` (`soundprop.trx`, `phrasetemplates.trx`, `phraseparticalsdata.trx`, the clips; other files there are removed), `converted/own/keys.json` and `keys_laptop.json` ([sound.md](sound.md)), `converted/own/planes/` (the F-16's and the MiG-29A's aircraft descriptors from our models, `shared/extra/models/f16/f16d.glb` and `shared/extra/models/mig29/mig29.glb`), `converted/own/cockpits/<jet>/` (§14) |
| `iaf-sim fm` | nothing: NASA TP-1538 and the public figures are in `crates/iaf-tools/src/sim_fm0.rs` | `converted/own/resource/md/bd.ibx`, `f16.dat`, `f15.dat` ([flight-model.md](flight-model.md)) |

`iaf-sim all` runs every step of the setup wizard's plan (`sim_plan`): terrain, db, fm, own, airbases, missions, and the
optional scenery (§15), textures and terrain-iran when they are chosen. Nothing is read
from `assets/install` or the exe. Places are the airbase files' (§10) and the missions' own lat / lon, projected to
UTM 36N.

## 1. Rules every file follows
- **Sources.** Every figure has an entry in `sources`, by field name (a nested one by a dotted name:
  `"motion._limitVel"`, `"loadout.20mm"`, `"start.lat"`). The entry is a footnote name of the file's `footnotes`,
  `"inferred"` or `"open"`, or several of them joined by commas. The compiler refuses a figure without one.
  In a mission the figures are the time, the wind, the start's place, heading and elevation, and the route (one
  source for a whole route); each flight (`start.*`, `route`) and each target or SAM site (`lat`, `lon`, `heading`,
  `alt_m`, `route`, `speed_kmh`) holds its own `sources`, naming the mission's footnotes.
- **Open values.** A field the format needs but no source gives holds a value marked `"open"`, and `notes` says
  what holds it until a source is found.
- **Notes.** `notes` explains a value by field name. No compiler reads it.
- **Numbers.** `number` is the record's id in the compiled bdb (1–999, unique per kind). Missions and loadouts
  name units and weapons by `id`, never by number.

## 2. The readable → hex mapping
One table in `sim.rs`, `FIELDS`, maps every readable field to its hex key; `CLASSES`, `KINDS` and `SIDES` map the
named values to codes. The Objects fields whose meaning is open (`OBJECT_REST`) get the format's usual values; no
reader takes them.

| record | readable | hex | named values |
|---|---|---|---|
| unit | `id`, `category` (from `class`), `label`, `brain`, `radius_m`, `strength`, `collider`, `class`, `type` | `0x514`, `0x51e`, `0x528`, `0x532`, `0x564`, `0x56e`, `0x58c`, `0x5aa`, `0x5b4` | class `fighter` 0x1c "Controlled aircraft", `radar_sam` 8 "Radar sam", `ir_sam` 9 "Infra red sam", `aaa` 10 "Gundish", `ground_radar` 11 "Ground radar", `vehicle` 6 "Vehicle", `ship` 15 "Boat" |
| unit (model) | `id`, `model`, `scale` | Present `0x640`, `0x64a`, `0x65e`; the unit's `0x53c` = its number | — |
| weapon | `name`, `kind`, `model`, `drag`, `power`, `blast_m`, `kg` (→ pounds), `generation`, type (from `kind`); a tank's `empty_kg` (→ pounds); `needs` and `gives` (lists of names; a need `!x` is unmet while a store gives x, [weapons.md](weapons.md) §7.1); `jettison` (an air-to-air missile the emergency jettison ejects) | `0x708`, `0x712`, `0x730`, `0x73a`, `0x744`, `0x74e`, `0x758`, `0x762`, `0x780`; `empty_lb` (ours: the original's record has no such field; `weapon_db.gd` reads it); `needs`, `gives`, `pod`, `jettison` (ours, unhexed) | `gun` 565, `chaff` 540, `flare` 550, `ir_missile` 570, `bomb` 500, `radar_missile` 600, `semi_radar_missile` 610, `ir_sam` 620, `radar_sam` 630, `tank` 660, `pod` 660 (found by name, as the original's FLIR pod), `laser_bomb` 650 |
| mission | `title.en`, `time`, `wind_kt`, `wind_from`, `win.en`, `lose.en`, `category` | misc `0x44c`, `0x460`, `0x46a`, `0x474`, `0x47e`, `0x492`, `0x4d8` | — |
| placed unit | name, unit, side, x, y, `alt_m`, `heading` | `0x2bc`, `0x2c6`, `0x2d0`, `0x2e4`, `0x2ee`, `0x2f8`, `0x302` | side `blue` 1, `red` 2 |

## 3. Units: `data/db/units/<id>.json`
A unit record holds what a mission needs of a unit. A flyable jet's behaviour stays in its aircraft definition
(`shared/extra/planes/<id>/airframe.json`); the record names it in `airframe`. Where the sim's jet differs from the
original game's of the same definition, `data/planes/<id>.json` holds the sim's fields, merged over the definition (`sim_settings.gd`
`airframe_def`: each top-level field replaces the definition's whole field): today's Barak's (`f16.json`; [avionics-plan.md](avionics-plan.md) §3),
and the Sufa's (`f16i.json`). The sim's own field: `nvg` true, night-vision goggles on the pilot's helmet, flipped down
and up by their key ([cockpit.md](cockpit.md) §5.5).

| field | meaning |
|---|---|
| `id`, `number`, `name`, `label` | the unit's id, bdb number, full name and short label |
| `class` | the bdb class by name (§2) |
| `type` | the type code the shared code keys on; codes from 1000 are ours (docs/adding-a-plane.md §1) |
| `airframe` | the aircraft definition of a flyable jet; the compiler checks it exists and writes it unhexed as `"airframe"` in the Objects row |
| `model`, `scale` | the model under `assets/converted/objects/` (empty: none) and its drawn scale (1 = true size) |
| `radius_m` | the unit's radius; the blast rules take half of it (docs/damage.md §2.1) |
| `strength` | hit points on our damage scale (§6) |
| `wreck` | a ground target's: what it becomes when destroyed, `vehicle`, `aircraft`, `building`, `panel` or `ship` ([weapons.md](weapons.md) §2.1) |
| `tail` | a flyable jet's tail number: the number painted on its model, so every screen shows the jet the player sees (the user, 2026-11-13, A31): the Sufa 846, the Barak 034, the Adir 937 (until 2026-11-13 482, 034 and 921, real jets of the units' squadrons from public photos; the Barak 547 until 2026-11-19); shown in the front end's subtitle, the Hangar's card, the Arming page ([front-end.md](front-end.md) §4); needs a source. The squadron shown with it is the one whose art the jet wears, 201, 109 and 116, from the base file's `squadrons` (airbases.md §3; 253, 109 and 140 before 2026-11-13; the Barak's 101 until 2026-11-19) |
| `max_takeoff_kg` | a flyable jet's maximum take-off weight, against which the briefing's Arming page weighs the take-off ([front-end.md](front-end.md) §10); needs a source |
| `loadout` | weapon id → count for the gun, chaff and flare stations (9–11); a unit with an `airframe` must give its gun rounds, the count the sim's gun fires down to empty ([weapons.md](weapons.md) §1) |
| `pylons` | station `A`..`K` → `{"weapon", "count"}` (J the F-16's left chin hardpoint, the engine's 13th station; K its centreline, the 14th; [weapons.md](weapons.md) §7.3) (the F-16s: an AIM-9M on A, B, C, G, H and I, a 370 US gal tank on D and F; the F-35I: an AIM-120 on D and F) |
| `stations` | only where the real jet's station numbers differ from A..I → 1..9, 10 → J, 11 → K (the F-35I's eleven): real number → its pylon letter, `""` for a station the engine's pylons leave out; the briefing names the stations by these numbers |
| `labels` | real station number → the name the screens show in its place (the F-16s: 5 "5R", 10 "5L", the chin hardpoints; 11 "5", the centreline); optional |
| `internal` | the real numbers of the stations inside the jet (the F-35I's bays: 4, 5, 7, 8); the briefing marks their slots "internal" |
| `lateral_limit_kgm`, `lateral_limit_hard` | the jet's largest stores rolling moment (kg·m) and whether it blocks Fly (else a warning): the briefing's imbalance marker ([front-end.md](front-end.md) §10). The F-16s: 3,459 kg·m (25,020 ft-lb, the flight manual's maximum allowable asymmetric moment as a forum quotes it[^bms-asym]; inferred), a warning; the Adir's open |
| `inventory` | the stores the briefing lists as the jet's: `{"weapon", "count"}`, each its own weapon record (§4), `count` only where a source gives one |
| `positions` | real station number → its place as the Loadout screen names it (`wingtip`, `outboard`, `mid`, `inboard`, `centreline`, `bay_outboard`, `bay_inboard`, `rails`, `wing`, `cft_front`, `cft_rear`; strings `pos_<place>`, [front-end.md](front-end.md) §10.1); optional |
| `allowed` | real station number → the stores the station takes: the loadout editor's rule ([front-end.md](front-end.md) §10). Each entry a weapon id (one store), or `{"id", "count", "rack", "rack_kg", "rack_drag"}` for several on a rack (three Mk 82 on a TER-9/A, 47.6 kg; `rack_drag` optional, in the weapons' `drag` unit, open for every rack so far); the rack's weight and drag ride in the briefing's weight and in flight (`loadout::sim_load`, `stores.rs` `rack_kg`); every station the briefing shows has a key, `[]` for one that takes none |
| `range_km`, `min_range_km`, `ceiling_m`, `floor_m`, `speed_ms`, `mach`, `radar_km`, `g_limit`, `warhead_kg` | the threat set's figures (threats.md §6), checked for sources. `radar_km`, the unit's sensor reach, is compiled unhexed as `"radar_km"` into its Objects row, and the AI takes it before the type code's range (`combat.gd` `sensor_nm`); no shared reader takes the others yet |
| `hardness_m` | a hardened target's protection in metres of reinforced concrete (§6), checked for sources; compiled unhexed as `"hardness_m"` into its Objects row, where the shared blast rule reads it (`mission_runtime.gd` `area_damage`) |
| `status` | only in a draft: `"pending the user's decision"` (§11) |

The three MVP jets: the Sufa (`f16i`, number 1, type 100), the Barak (`f16d`, 2, type 100) and the F-35I (`f35i`,
3, type 1000). The Sufa and the Barak share the F-16's type code, which the shared code keys the F-16 family on;
their aircraft definitions tell them apart. The F-15I (`f15i`, 5, type 110) has a record for the plane screen's
Ra'am card: the Hangar, Scramble, its course's first phases and the Epic Fury campaign fly it ([front-end.md](front-end.md)). `airframe::id_for(100, …)` picks `f16` or `f16i` by the F-16 switch alone, so the sim's settings set that switch from the player's Objects row's `"airframe"`: `Settings.set_jet(airframe)` in `modern-iaf/sim_settings.gd` (item A1, 2026-11-02). They carry the gun, chaff and flare; the F-35I's pylon stores are its two bay AIM-120s (below). The F-15C (`f15c`, 4,
type 110) has a record for the Baz's card, which is not flyable yet. The jets' `model`
is empty: the player's jet is drawn from its aircraft definition, and the sim's own model index comes later.

**The F-16s' loadout (2026-11-08).** The Sufa and the Barak carry an AIM-9M on each wingtip rail, stations 1 and 9
(`pylons` A and I), an AIM-9M on each underwing missile station, 2 / 8 (B, H) and 3 / 7 (C, G), and a 370 US gal tank
on each wing's inboard pylon, stations 4 and 6 (D and F). The F-16's two
wingtip rails carry its short-range missiles[^w-f16], and the Sufa's two wingtip missiles are standard[^mf-f16i]. The
Sufa's usual missile is the Python 5[^aft-f16i]; the sim has no Python 5 record yet, so the AIM-9M stands in (inferred).
The F-16 carries AIM-9s and AIM-120s on 2 / 8 and 3 / 7, one
each[^f16net-aim9][^f16net-aim120]. The sim has records of neither the Python nor the AIM-120, so the AIM-9M stands in
on both: for the Python on 2 / 8, for the AIM-120 on 3 / 7 (stand-ins; which missile the IAF hangs on which station is
inferred). The F-16 carries two 370 US gal wing tanks[^f16net-tanks], and the Sufa's stores include them[^ipms-f16i]; that they fly
on most training flights is inferred. No other underwing stores.

**The F-35I's loadout (2026-11-10).** The F-35A has eleven stations, numbered from the left wing tip: 1 / 11 the
outboard wing pylons, 2 / 10 and 3 / 9 the others, 6 the centreline, and four inside the two bays[^w-f35][^lm-f35a].
Each bay's outboard station (4, 8) carries air-to-surface weapons up to 2,500 lb, the JDAM among them; its inboard
station (5, 7) the AIM-120[^w-f35]. The training loadout is the defensive pair: an AIM-120 on 5 and 7 (`pylons` D and
F, the letters `player_aircraft.gd` `f35i_object` and docs/f35i.md §3.1 give them), 4 and 8 empty, nothing outside (a
stealthy jet's; inferred for the training). The record's `stations` maps the real numbers to the letters: the engine's
armament holds nine pylon stations, so 2 and 10 have none. In the bays the missiles add no drag (their record's
`drag` is 0) and their mass through the stores' weight, as the tanks' fuel does; the descriptor's `internal_stations`
shows them only while the doors are open. Its `inventory` lists the AIM-120 and the GBU-31 (the MK-84 record stands
in; `modern_weapons.gd` builds the GBU-31 on it); the F-16s' the AIM-9M (also standing in for the Python), the AIM-120,
the MK-84[^w-f16] and the 370 US gal tank. No source gives a count, so none is listed.

**The stations' stores (2026-11-10, re-sourced in the user's A15 round 2).** The loadout editor hangs on each
station only what the record's `allowed` lists. No public station chart of the Sufa or the Barak was found: the F-16
rules are the generic F-16's, the same for both jets (no source shows them differ).

| store | the Sufa and the Barak | the Adir |
|---|---|---|
| AIM-9M | 1 / 9, 2 / 8, 3 / 7[^f16net-aim9] | — |
| Python 5 | 1 / 9, 2 / 8 (inferred: the AIM-9 rails, a modified LAU-129[^f16net-python]); the Sufa also 3 / 7 (the IAF's picture of Sufa 816 shows one on each mid pylon[^twz-sufa-816]; the missile told by its canards, inferred) | — (not integrated on the F-35I as far as public sources show; inferred) |
| AIM-120 | 1 / 9, 2 / 8, 3 / 7[^f16net-aim120] | 5 / 7 in the bays[^w-f35]; 3 / 9 (inferred[^afm-f35]) |
| AIM-9X | — | 1 / 11 only, not in the bays[^w-f35] |
| Mk 82 | three on a TER-9/A (47.6 kg[^ter-9a]) on 3 / 7 and 4 / 6 (a forum[^f16net-mk82]: inferred; with tanks on 4 / 6 the real jet takes two on 3 / 7, not modelled) | — |
| Mk 83 | 3 / 7, 4 / 6, one each (inferred: no source gives its stations) | — |
| Mk 84 | 3 / 7, 4 / 6 (inferred[^f16net-mk82]) | — |
| GBU-31 | 3 / 7, one each[^f16net-jdam] | 4 / 8 in the bays, 3 / 9 (inferred: six 2,000 lb bombs[^w-f35]) |
| GBU-38 | two on a BRU-57/A (120.2 kg[^l3h-bru57]) on 3 / 7[^f16net-jdam] | — |
| GBU-39 | — | four on a BRU-61/A on 4 / 8[^w-f35] (the rack's 147 kg unofficial[^rk-bru61]) |
| SPICE 1000, SPICE 2000 | 3 / 7, 4 / 6 (inferred: no source gives their stations) | — |
| Delilah | none since 2026-11-14 (dropped for now: no cruise-missile flight class; its record stays) | — |
| 370 US gal tank | 4 / 6[^f16net-tanks] | — |
| 600 US gal tank | 4 / 6[^usaf-600] | — |

**Real loadouts (`real_loadouts`, 2026-11-25).** A unit record may list named loadouts a real jet of its type was
seen carrying: `{"id", "name": {"en", "he"}, "stations": {"3": "python-5", …}}`, the stations in the `loadout`
format (`loadout.rs` `parse`), sourced by `sources.real_loadouts`. The Loadout screen lists them under the mission's
own with the badge Operational ([front-end.md](front-end.md) §10.1). One exists: the Sufa's "Air-to-air, long range"
from the IAF's picture of Sufa 816[^twz-sufa-816]: an AIM-120 on 1, a Python 5 on 3 and 7, a large tank on 4 and
6 (600 US gal inferred from their size), a tank on the centreline, 11 (300 US gal inferred: our only centreline
tank), no chin pods; the right wing's outer part is out of the picture (9's AIM-120 inferred as 1's mirror, 8 left
empty), 2 is hidden behind the tank (left empty; inferred). Open, searched 2026-11-25:

- the Sufa's strike: the IAF's pictures show four Rampage missiles on 3 / 4 / 6 / 7 with the 300 gal tank (not a
  store of ours; its record and flight class are open), or a pair of GBU-31s with the other stations out of view;
- the Barak's: a pair of "GBU-31 series" JDAMs of an unusual marking under the wings[^twz-jdam], the rest out of view;
- the Adir's: the test F-35I with four external GBU-31s and an AIM-120 in a bay[^twz-beast] (the engine holds no
  stations 2 / 10, so four external bombs cannot hang; its combat loads are not shown);
- SEAD for any jet: no picture or text names one;
- the Sufa / Barak station chart (none public) and the 300 US gal tank's size (the parts listings name the tank,
  16VP037, with no size): unchanged.

What changed against the first table (2026-11-10): the F-16s gain the Python 5, the Mk 82 (racked), Mk 83, GBU-31,
GBU-38 (racked), SPICE 1000 / 2000, Delilah and the 600 US gal tank; the MK-84 goes from 3 / 7 only to 3 / 7 and
4 / 6. The Adir gains the AIM-9X on 1 / 11, the GBU-39 on 4 / 8, the GBU-31 and the AIM-120 on 3 / 9; its 2 / 10 still
take none (no pylon in the engine). The Python 4 is left out: the Python 5 replaced it on the Sufa (inferred; no
source says it retired). Each store is a weapon record of its own with its sourced weight and size (§4); a store with
no model of ours shows a flat silhouette in the briefing and nothing on the jet in flight (the 600 US gal tank until
2026-11-20, now `shared/extra/models/stores/f16ftk600.glb`). The MK-84's `model` is the original's file name, `weapons/mk84/mk84_m.gltf`, which Models: Detailed draws as
ours (`shared/extra/models/stores/mk84.glb`), as the AIM-9M's; the Mk 82 and Mk 83 likewise.

The tank (`data/db/weapons/tank-370.json`, kind `tank`: type 660, "Shell") is named for the fuel it holds in pounds,
`2470LB`, as the original's tanks are (`2700LB`): a weapon whose name holds LB is a tank, and its weight is fuel
(`stores.rs` `is_tank`). 370 US gal (1400.6 l) of JP-8 at 0.80 kg/l (the density inferred) is 1120 kg, its `kg`. The
tank's own 443 lb (201 kg) empty weight is its `empty_kg`: with the stores weight fix it loads the jet (and the
asymmetric-stores moment, and the Arming page's take-off weight) until the tank is jettisoned; the original counts a
tank's weight as fuel only. Its 18¼ ft (5.56 m) length and 26½ in (0.673 m) diameter[^f16net-tanks] are in its
notes. The sim
always runs with the stores weight fix (`sim_settings.gd` `_apply_profile`), so a store's weight and a tank's fuel
count in kg: each tank adds 1120 kg of fuel, not the original's pounds number as kg (2470). Its drag is open (0).

The AIM-9M's and the tank's `model` are the original's file names (`weapons/aim9/aim9_m.gltf`,
`weapons/f16ftk/f16ftk_m.gltf`), which Models: Detailed draws as ours (`shared/extra/models/stores/aim9.glb`,
`f16ftk370.glb`, FlightGear's AIM-9 and 370G tank, aircraft-models.md §5). Without the install a store hangs by its own
origin (`player_weapons.gd` `_pilon_of`). The sim's F-16 descriptor (`iaf-sim own`) puts the four stations where those
origins go on our model (`sim.rs` `F16_SIM_STATIONS`): the model's own helpers are the original's, which held the
AIM-9 about a missile diameter above and outboard of our rails and the tank's top inside the wing.

- Stations 1 and 9: on the outer side of the launcher rails, which end the wing. The missile is level with the wing and
  outboard of it, as photographs of F-16I 803[^f16i-803] and F-16D 027[^f16d-027] show. The place is FlightGear's
  (`loads_models-tip.xml`, to 2.5 cm sideways): the axis 4.89 m out, 9.5 cm outboard of the rail's outer face
  (4.795 m), 0.01 m down. All three missiles share it: the body's gap to the rail is 2.8 cm for the AIM-9M, 1.5 cm for
  the Python 5 and 0.4 cm for the AIM-120. The missile is turned 90° so its hangers meet the rail
  (`F16_SIM_ROLL`, the descriptor's `roll`). `modern-iaf/tests/test_wingtip_stores.gd` measures it on both jets.
- Stations 2 / 8 and 3 / 7: the AIM-9's axis one body radius below the pylon's bottom, on its middle (inferred).
- Stations 4 and 6: the tank's top on the inboard pylon's bottom, on the pylon's middle.
- Station 11, the centreline (the real 5, StationK; 2026-11-20): the 300 US gal tank's body top on the centreline
  pylon's bottom, its attach point under the pylon's middle ([weapons.md](weapons.md) §7.3).
- The bomb lugs (`sim.rs` `F16_SIM_LUGS`, the descriptor's `lugs`, 2026-11-11): on 3 / 7, 4 / 6, the chin stations
  and the centreline a bomb, a guided bomb, a tank or a pod (`stores.gd` `LUGGED`) hangs the top of its lugs on the
  pylon's bottom at its middle (`stores.gd` `attach_point`); a missile keeps the station's rail point. The lugs' top
  is the store model's highest point within the middle 40 % of its length, where the suspension lugs sit (14 or 30
  in apart about the centre); a thin arming wire does not count (`stores.gd` `_top`). The F-35I's wing pylons B / H
  have `lugs` too (their bottoms, `shared/extra/planes/f35i/aircraft.json`).
- The pitch (`sim.rs` `F16_SIM_PITCH`, the descriptor's `pitch`, 2026-11-25): the F-16's wing pylons and rails slope
  up aft, 4.5° (3 / 7, 4 / 6) and 3.5° (1 / 9, 2 / 8; FlightGear's figure, the outboard pylon's own bottom 3.1°: about 0.01 m at a missile's ends), and every store on them is drawn parallel to them, turned nose
  down about the station's lug point (`player_weapons.gd` `hang`), as FlightGear hangs them (`loads_models-*.xml`).
  The releases keep the level slots.

Until 2026-11-25 the heights were the pylons' bottoms at their noses, 0.03 to 0.095 m lower than at their middles,
and a store hung level by its highest point (the Mk 84's arming wire, 0.05 m above its lugs; the 300 US gal tank's tail cone):
the bombs hung up to 0.15 m under their pylons. Before 2026-11-11 the Mk 84 on 3 / 7 hung on the AIM-9's axis, its
top 0.3 m inside the pylon.

The left wing with an AIM-9M on stations 1 and 3 and a tank on 4, from the front (above) and from the side (below):

![The AIM-9M on the outer side of the wingtip rail, the AIM-9M under the middle pylon and the tank under the inboard pylon, front and side views](pictures/loadout/f16_stores_outside.jpg)

Example, parts of `modern-iaf/data/db/units/f16i.json`:
```json
{
  "id": "f16i",
  "number": 1,
  "name": "F-16I Sufa",
  "label": "F-16I",
  "class": "fighter",
  "type": 100,
  "airframe": "f16i",
  "model": "",
  "scale": 1.0,
  "radius_m": 4.98,
  "strength": 300,
  "loadout": { "20mm": 511, "chaff": 60, "flare": 60 },
  "pylons": {
    "A": { "weapon": "aim-9m", "count": 1 },
    "B": { "weapon": "aim-9m", "count": 1 },
    "C": { "weapon": "aim-9m", "count": 1 },
    "D": { "weapon": "tank-370", "count": 1 },
    "F": { "weapon": "tank-370", "count": 1 },
    "G": { "weapon": "aim-9m", "count": 1 },
    "H": { "weapon": "aim-9m", "count": 1 },
    "I": { "weapon": "aim-9m", "count": 1 }
  },
  "sources": {
    "type": "inferred",
    "scale": "inferred",
    "radius_m": "w-f16",
    "strength": "inferred",
    "loadout.20mm": "gdots-f16",
    "loadout.chaff": "open",
    "loadout.flare": "open",
    "pylons": "w-f16, mf-f16i, aft-f16i, ipms-f16i, inferred, f16net-aim9, f16net-aim120"
  },
  "notes": {
    "type": "the F-16's type code, the one the shared code keys the F-16 family on; the airframe definition f16i makes it the Sufa",
    "model": "none: the player's jet is drawn from its airframe definition (shared/extra/planes/f16i/airframe.json)",
    "scale": "1: our models are built true size",
    "radius_m": "half the span over the wingtip rails, 9.96 m",
    "strength": "our damage scale's fighter (modern-iaf/docs/data-formats.md, damage scale)",
    "loadout.20mm": "M61A1, 511 rounds (the F-16's; the two-seat Sufa's count is not published, inferred the same)",
    "loadout.chaff": "no public count found; 60 held until one is",
    "loadout.flare": "no public count found; 60 held until one is",
    "pylons": "an AIM-9M on each wingtip rail (stations 1 and 9, A and I): the F-16's wingtip rails carry its short-range missiles; the Sufa's two wingtip missiles are standard (mf-f16i), its usual one the Python 5 (aft-f16i), which the sim has no record of yet, so the AIM-9M stands in (inferred); a 370 US gal tank on each wing's inboard station (stations 4 and 6, D and F; the Sufa's options list two 370 gal wing tanks, ipms-f16i), carried on most flights (inferred); no other underwing stores in training (inferred); an AIM-9M on each underwing missile station, 2 / 8 (B, H) and 3 / 7 (C, G): the F-16 carries AIM-9s and AIM-120s there (f16net-aim9, f16net-aim120); on 2 / 8 the AIM-9M stands in for the IAF's Python (aft-f16i on the Sufa, inferred on the Barak), on 3 / 7 for an AIM-120, which the sim has no record of yet (stand-ins, inferred)"
  },
  "footnotes": {
    "w-f16": "Wikipedia, \"General Dynamics F-16 Fighting Falcon\" (span 32 ft 8 in, 9.96 m), https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon",
    "gdots-f16": "General Dynamics OTS, \"F-16 20mm Gatling gun system\" (511 rounds), https://www.gd-ots.com/wp-content/uploads/2017/11/F-16.pdf",
    "mf-f16i": "MilitaryFactory, \"Lockheed F-16I Sufa (Storm)\" (2 x short-range air-to-air missiles on wingtip launchers), https://www.militaryfactory.com/aircraft/detail.php?aircraft_id=2191",
    "ipms-f16i": "IPMS USA, \"F-16I Sufa Part 1\" (the Sufa's stores: 2 x 370 gallon wing tanks, 2 x 600 gallon wing tanks), https://reviews.ipmsusa.org/review/f-16i-sufa-part-1",
    "aft-f16i": "Airforce Technology, \"F-16I Soufa Multirole Fighter, Israel\" (equipped with the Rafael Python 5), https://www.airforce-technology.com/projects/f-16i-soufa/",
    "f16net-aim9": "F-16.net, \"AIM-9 Sidewinder\" (stations 1 and 9, 2 and 8, 3 and 7; one missile each), https://www.f-16.net/f-16_armament_article1.html",
    "f16net-aim120": "F-16.net, \"AIM-120 AMRAAM\" (stations 1 and 9, 2 and 8, 3 and 7; one missile each), https://www.f-16.net/f-16_armament_article3.html"
  }
}
```

## 4. Weapons: `data/db/weapons/<id>.json`

| field | meaning |
|---|---|
| `id`, `number`, `name` | the weapon's id, bdb number and the name the shared code finds it by |
| `kind` | the weapon kind by name (§2), which gives its type code and station |
| `generation` | the missile generation (weapons.ibx's: 3 = 1983–1995, 4 = from 1995); 0 otherwise. The weapons.ibx section key is generation · 1000 + the kind's type, one per weapon, so a second store of a kind takes the next free generation (the bombs 0–9, the IR missiles 2, 3, 4, 6, 7, the semi-active missiles 2, 3, the tanks 0, 1) |
| `model` | the model under `assets/converted/objects/` (empty: none) |
| `kg` | the weight (compiled to whole pounds, as the bdb holds it); a pylon store's must be above 0 |
| `power`, `blast_m` | the warhead on our damage scale (§6) and the blast's zero-damage edge; a physical missile's proximity fuze fires within `blast_m` (docs/real-weapons.md §2.5) |
| `empty_kg` | a tank's own empty weight: with the stores weight fix (the sim's) it loads the jet beside the tank's fuel until the tank is jettisoned (`stores.rs`) |
| `drag` | the carriage drag on the jet |
| `motion` | the weapons.ibx fields of its section (`_velocityJump`, `_absAcceleration`, `_reactionTime`, `_fireReleaseInterval`…, docs/weapons.md); a field left out takes the reader's default. Ours: `burn`, which `missile.rs` reads as Weapon data Real's burn (the zone from the distance really travelled); the physical missile's `_motorThrust` (N), `_motorBurn` (s), `_launchKg`, `_propellantKg`, `_diameterM`, `_dragScale`, `_maxTime` (s), `_maxG`, `_navConstant`, `_thrustVector` (1: thrust-vector control), `_loft` (1: lofts on long shots, docs/real-weapons.md §2.4), `_decoyReject` (the seeker's rejection of decoys and jamming, 0 none to 1 all, `ecm.rs`), which replace the chase motion (docs/real-weapons.md §2.1) |
| `range_km`, `min_range_km`, `ceiling_m`, `floor_m`, `speed_ms`, `mach`, `g_limit`, `warhead_kg` | the weapon's own figures (range, altitudes, speed, g limit, warhead), checked for sources, not compiled |
| `sim` | optional: the `modern_weapons.gd` record (its id) the sim flies in this store's place, built on its base record (the AIM-9X's 1001, the Python 5's 1002, the GBU-31's 1003, the GBU-38's 1006, the GBU-39's 1007, the SPICE 1000's 1009, the SPICE 2000's 1011, the Delilah's 1012: the GPS class, its cruise as a long glide); the loadout editor hands it to the flight (`loadout::sim_load`) |
| `role` | optional, `"ground"`: an air-to-ground store whose `kind` the engine has no better word for (the Delilah, a cruise missile, compiled as a bomb); the briefing's inventory lists it under air-to-ground |
| `guidance` | optional, `"gps"`: a GPS / INS guided store (the JDAMs, the GBU-39, the SPICE, the Delilah), which takes a PRE target on the briefing ([front-end.md](front-end.md) §10.2; `briefing::pre`, `gps.rs` `pick_ok`) |
| `length_m`, `diameter_m` | the store's size, sourced (null: open); the briefing and the docs only |
| `status` | only in a draft (§11) |

The AIM-120 (`aim-120.json`, number 3, kind `radar_missile`) is the AIM-120C-7: 161.5 kg, 3.65 m, Mach 4, 90 km
(the AIM-120C), a 20 kg warhead[^w-aim120]; its motion follows the R-27R draft's rule (the burn with which it flies
its range). Its name is `"AIM-120"`, so `real_weapons.gd`'s figures for the original's `"AMRAAM"` leave it alone.

Names and numbers the shared code relies on:
- `"25 MM"` (number 59, the F-35I's GAU-22/A): `real_weapons.gd` keys the gun's rate and speed on the name.
- `"20 MM"` (number 25), `"Chaff"` (33) and `"Flare"` (34): `player_aircraft.gd` `f35i_object` loads these numbers,
  and `real_weapons.gd` keys the M61A1 on the name.
- `"AIM-9M"` and `"MK-84"`: `modern_weapons.gd` builds the AIM-9X on the first and the GBU-31, BLU109, GBU-39 and
  GBU-28 on the second, by name; the SPICE 2000 on `"MK-84"` too. The Python 5's record 1002 is built on `"PYTH-4"`
  where a database has it, else on `"PYTH-5"`, this database's own (`or_base`); the Delilah's 1012 on `"DELILA"`.

weapons.ibx gets one `[WEAPONnnn]` section per weapon with `type = generation · 1000 + type code`, and the first
weapon of each type code also as that code's default section (`weapon_db.gd motion_for` falls back to it), unless a
generation-0 weapon of that code has its own; two weapons on one section are refused. The sim reads this file
through `weapon_db.gd`, which takes weapons.ibx under `Settings.own_dir()`: `converted/own/` in the sim (item A1),
the install in the original game.

Example, parts of `modern-iaf/data/db/weapons/aim-9m.json`:
```json
{
  "id": "aim-9m",
  "number": 1,
  "name": "AIM-9M",
  "kind": "ir_missile",
  "generation": 3,
  "model": "weapons/aim9/aim9_m.gltf",
  "kg": 86,
  "power": 400,
  "blast_m": 9,
  "drag": 1.8,
  "motion": {
    "_chaseType": 2.0,
    "_absAcceleration": 120.0,
    "_spiralAccelBeta": 0.141,
    "_timeAcceleration": 19.7,
    "_timeConstVel": 0.0,
    "_timeDecceleration": 0.0,
    "_timeConstOrientation": 0.5
  },
  "sources": {
    "kg": "ds-aim9",
    "power": "inferred",
    "blast_m": "ds-aim9",
    "drag": "w-aim9, inferred",
    "motion._chaseType": "inferred",
    "motion._absAcceleration": "inferred",
    "motion._spiralAccelBeta": "inferred, ds-aim9",
    "motion._timeAcceleration": "inferred, f16net",
    "motion._timeConstVel": "inferred",
    "motion._timeDecceleration": "inferred",
    "motion._timeConstOrientation": "inferred"
  },
  "notes": {
    "number": "ours; modern_weapons.gd finds its base by the name",
    "name": "the base of the AIM-9X (modern_weapons.gd RECORDS)",
    "generation": "the third generation (weapons.ibx's generations: 1983-1995)",
    "power": "one hit destroys a fighter of strength 300 (our damage scale)",
    "blast_m": "the AIM-9A / B's effective kill radius, about 9 m (the AIM-9M's is not published)",
    "motion._chaseType": "2 = proportional navigation",
    "motion._absAcceleration": "Mach 0.7 to Mach 2.5 in about 5 s of motor burn (the burn time is open)",
    "motion._spiralAccelBeta": "top speed a / beta = Mach 2.5 (851 m/s): 120 / 851",
    "motion._timeAcceleration": "the burn with which the missile flies 17.7 km from 250 m/s before its flight ends 6 s after the burn (real_weapons.gd's rule)",
    "motion._timeConstOrientation": "flies straight 0.5 s off the rail"
  },
  "footnotes": {
    "ds-aim9": "designation-systems.net, \"Raytheon AIM-9 Sidewinder\" (AIM-9L / M 86 kg, Mach 2.5+; AIM-9A / B effective kill radius about 9 m), https://www.designation-systems.net/dusrm/m-9.html",
    "f16net": "F-16.net, \"AIM-9 Sidewinder\" (AIM-9L / M / P 17.7 km), https://www.f-16.net/f-16_armament_article1.html",
    "w-aim9": "Wikipedia, \"AIM-9 Sidewinder\" (0.127 m body diameter), https://en.wikipedia.org/wiki/AIM-9_Sidewinder"
  }
}
```

## 5. Missions: `data/missions/<id>.json`

| field | meaning |
|---|---|
| `id` | the compiled file's name (letters, digits, `_`, `-`) |
| `menu_id` | the key in the compiled `missionlist.json`; ours from 2000 |
| `title`, `win`, `lose` | `{"en", "he"}`; the English title and win / lose texts fill the misc header, all three go to the compiled file's own `sim` key |
| `briefing` | the briefing's text ([front-end.md](front-end.md) §10), to the compiled file's `sim` key: `purpose` (`{"en", "he"}`, two or three lines; a training mission's "what you will learn") and `how` (`[{"en", "he", "at", "switches"}]`, at least one: the explanation of what to do and how, a paragraph each; `at`, optional, the place it is done at, `start` (the parking spot), `hold` (the holding point) or `lineup`, the briefing map's pins from it on, a paragraph without one done where the one before it was; `switches`, optional, start-up step ids whose switch pictures follow it). In the texts `{key:<record>}` is a key of `data/keys.json` as bound, `{key:<record>:<pick>}` with the radio menu's number after it, `{runway}`, `{tolerance}` and `{minutes}` the mission's runway, `heading_tolerance_deg` and `time_budget_s` in minutes. The compiler refuses a missing language, an unknown place or step |
| `category`, `time`, `wind_kt`, `wind_from` | the misc header: category, start time `HH:MM`, wind (`wind_kt` 0, 10, 15 or 20, the tower's winds; the compiler refuses another speed). A wind from more than 90° off the mission's `runway` turns the base to that runway's other end ([../../docs/autopilot.md](../../docs/autopilot.md) §2.4) |
| `start` | the player's flight (Kidon 1): `unit`, `count` (1 to 4; three or four at a parking start on the base's spots for the unit, Kidon 1-1 on the first, Kidon 1-2, 1-3 and 1-4 on the next in the base's `data/parking.json` order, [ai-plan.md](ai-plan.md) F1, or at a runway start lined up in pairs behind the lead as Scramble's runway start, `free_combat::runway_start`; a pair elsewhere has its wingman 50 m off the leader's left), `task` (optional, below), `base` (the airbase file's English name without " Airbase": "Ramon", "Ramat David", "Hatzerim", "Nevatim", "Tel Nof"), `elevation_m` (the altitude when the terrain is not built), and `at`: `"parking"` (the base's parking spot for `unit`, §10; or a spot of its own with `lat`, `lon`, `heading` true), or `"runway"` with `runway` (a designator end, "25R"); `pairs` (optional, true: the flight takes off in pairs, #2 beside #1 and #4 beside #3, [../../docs/ai.md](../../docs/ai.md) §8.7; two jets or more) and `seat` (optional, 1 to `count`, default 1: the player's number in the flight; at 2 or more an AI jet leads it, Kidon 1-1, and the player flies in its slot) |
| `lead_plan` | an AI lead's orders (`start.seat` 2 or more): `[{"wp", "order"}]`, each given once the lead has passed route point `wp` (from 0): a shape (`fingertip`, `line_abreast`, `trail`, `echelon_right`, `echelon_left`, `diamond`, `vic`, `delta`), `rejoin`, `close_up`, `spread_out`, `tac_right`, `tac_left`, `in_place_right`, `in_place_left` ([training.md](training.md) §16.8) |
| `route` | the player's waypoints: `lat`, `lon`, `alt_m`, and `speed_kmh` or `t_s`; `"target": true` marks the target steerpoint (action 5: the GPS bombs' PRE target without one set before the flight, [avionics-plan.md](avionics-plan.md) G4). `agl_ft`, optional, marks a low-level leg's steerpoint and its height above the ground (the course's low-level items, [training.md](training.md) §16.10; not compiled). The compiled waypoint holds the planned arrival time in sim seconds (docs/ai.md §7.2): `t_s`, else the time from the flight's start along the legs at each point's speed. No route gives set_flight's one point 20 km ahead |
| `date` | optional: the mission's date, `"YYYY-MM-DD"`, read by the game (`flight/fly.gd`): the sun's day, Israel's clock that day and the snow on the high ground ([terrain.md](terrain.md) §19.3). Without one the mission flies at the March equinox's sun with no date and no snow |
| `weather` | optional: the mission's own weather, `clear`, `light` or `heavy` (rain and its cloud deck, [../../docs/rendering.md](../../docs/rendering.md) §10), compiled into misc `weather`; without it the mission flies dry. The compiler refuses another |
| `lesson` | a course lesson's mission: the lesson's key (`ground.cockpit`); its briefing comes from the lesson file ([training.md](training.md) §16.2), so it has no `briefing` |
| `runway` | the runway the mission's tower clears (kept in `sim` for item E3) |
| `note` | a caveat the compiler prints and keeps in `sim` |
| `training` | the pass / fail rules ([training.md](training.md) §3), kept in `sim`: `kind` (`"startup"`, `"takeoff"`, `"range"` or `"lesson"`: a course lesson with its `end` tests and the radio `calls` it asks for, training.md §16.2), `time_budget_s`, `end_hold_s` (a fail shows its reason this long before the debrief), `goals` (the debrief items the sheet shows, in order; ids of `training::ITEMS`, refused otherwise); a start-up lesson's `checklist` (`["<item id>", …]`: the items of the jet's checklist card, `data/checklists/*.json`, it asks for, in order; training.md §12); `steps` (`[{"key", "pick", "en", "he", "wait"}]`: the pilot's sequence for the notebook, a take-off's on its TAXI / T-O page, a start-up's tower call first on its START-UP page, `key` a record of `data/keys.json`, `pick` the radio menu's number after it, `{runway}` and `{tolerance}` filled in; training.md §8); a take-off also `heading_tolerance_deg` and needs `runway` (its reference take-off speed by weight is its jet's course figures, `start.unit`); a range `air_kills` and `ground_kills` (the kills it asks for, at least one in all; training.md §3.4); `clearances`, optional, the phases that need the tower's clearance first (ids of `training::CLEARANCES`: `startup`, `taxi`, `takeoff`; `takeoff` needs `runway`; training.md §3.3). The compiler parses them and wants a source for each figure (`"training.time_budget_s"` …) |
| `failures` | optional: the lesson's failures, `[{"id", "on", "value"}]` ([training.md](training.md) §15): `id` a failure the mission's jet has, `on` `time` (s, the default), `takeoff_roll` (kt), `takeoff_roll_s` (s into the roll), `airborne` (s after lift-off) or `engine_start` (s after an engine first runs on the ground); the compiler refuses any other. The flight reads them from this readable file |
| `loadout` | optional: the mission's own load for the player's jet, real station number → the store, or `{"id", "count"}` for a rack (the shape of a pilot's loadout, [storage.md](storage.md), its `pre` too: the mission's default PRE targets of its GPS stores, [front-end.md](front-end.md) §10.2); `{}` a clean jet, nothing on any station (the basic lessons, [training.md](training.md) §16.2); without it the unit record's `pylons`. The Loadout screen's Mission row and Reset, the briefing and the flight use it (`flight/fly.gd` `own_loadout`); a pilot's own loadout for the jet takes its place. Kidon 1's wingmen carry the lead's load, whichever it is (inferred: a flight on one task flies one load; the 1998 Arming screen loads both jets of a flight the same, [../../docs/front-end.md](../../docs/front-end.md) §15; `shared/ai/combat.gd` `_armed` on every member). The range missions have one ([training.md](training.md) §3.4). Not compiled: the front end reads it from the readable file. |
| `fixed_loadout` | optional, `true`: the mission flies its own `loadout` (else the unit record's); the briefing's Arming page shows it read-only and the pilot's stored loadout is not loaded ([front-end.md](front-end.md) §10). Not compiled (the front end and `flight/fly.gd` read it from the readable file) |
| `flights` | Kidon 2..4: `unit`, `count`, `task`, `start` {`lat`, `lon`, `heading`, `alt_m`}, `route`. A flight's `task` (Kidon 1's in `start`) is one of `training`, `cap`, `strike`, `escort` (`flights.rs` `TASKS`), `training` by default in a training mission and needed in any other. The briefing lists the flights ([front-end.md](front-end.md) §10), and the compiler writes them into the compiled file's `sim.flights`: [{`callsign`, `unit`, `count`, `task`, `player`, `start`, `route` (UTM 36N), `stores` (the unit record's pylon stores, [{`weapon`, `count`}])}]. A two-flight sample, test data and not a shipped mission: `modern-iaf/tests/data/two_flights.json` |
| `drones` | the weapons range's target drones (§5.1): red flights already airborne. Each: `unit`, `count` (1 or 2), `name` (its members are "<name> 1", "<name> 2"), `brain` (a brain id of `data/db/brains`, §5.1), `start` {`lat`, `lon`, `heading`, `alt_m`}, `route` (as the player's, flown `laps` times, default 1). Their figures need sources as a flight's. Compiled with `set_red_flight` (formation 8, side red) and the role 2; `known: true` marks them known to the player (entity flag 0x35c), so the AWACS calls them hostile and vectors to them (docs/ai.md §24.1) |
| `range`, `range_threats` | optional: the training range the mission flies at (an `id` of `data/ranges`, §5.2) and, `true`, its SAM sites too (default `false`: the hulks only), or a list of the range's site names for those sites only (`["Site 2"]`; a name the range lacks is refused). The compiler copies the compiled range into `sim.range`, its `sites` the ones picked, and whether any is picked into `sim.range_threats`; `flight/range.gd` places them in flight |
| `tanker` | optional: the flight's tanker ([research/air-refuelling.md](research/air-refuelling.md) §8.1), `{"kind": "kc46" or "reem", "anchor": [x, y], "course"}`: its racetrack's inbound leg from `anchor` (UTM 36N metres, the engine frame) on `course` (deg, grid). Not compiled: `flight/sim_flight.gd` reads it from the readable file |
| `aggressor` | a lesson's training round against an aggressor ([../../docs/ai.md](../../docs/ai.md) §26, [training.md](training.md) §16.11): `unit` (a fighter record: `f16i`, `mig29a`), `setups` (in order, each `offensive`, `defensive`, `high_aspect` or `bvr`; flown once), `lat`, `lon` (the area's centre), `heading` (the player's true heading in the set-ups) and `arm` (optional: the aggressor's stores in place of its record's pylons, pylon index 0..8 → a weapon id). Its figures need sources. Compiled into `sim.aggressor` (`at` UTM 36N, the grid heading, the weapons by name); the flight starts the round once the jet flies within 10 NM of the centre above the training floor |
| `raid` | a raid on Israel flown as a mission (the prologue, [../../docs/ai.md](../../docs/ai.md) §28): `station` and `home` {`lat`, `lon`} (the patrol station, the base), `scramble` (optional, `dead_sea`: the AWACS's scramble call at the start with that patrol word, said again while the jet is still on the ground; absent on a cold start, which has no scramble call), `border` (Israel's border, `[lat, lon]` north to south: west of it is inside), `ballistic_call_s` (the AWACS's ballistic warning, mission s), `last_layer_m` and `last_layer_alt_m` (the last layer's reach: a crossed drone or cruise missile that far from its aim, a ballistic missile that high above it), `batteries` [{`kind` (`arrow3`, `arrow2`, `davids_sling`, `iron_dome`), `lat`, `lon`, `heading`, `defends` [{`lat`, `lon`, `r_m`}]}], `zones` [{`system` (`arrow`, `davids_sling`), `lat`, `lon`, `r_m`, `floor_m`, `from_s`, `to_s`}] and `waves` [{`id`, `at_s`, `unit` (a drone, cruise or ballistic type, docs/ai.md §27), `interval_s`, `target` (`nevatim`, `ramon`, `ramat_david`: the leaker call's), `layer` (the last layer's kind), `south` (optional: the AWACS sends the element after it); a drone or cruise missile wave `count` and `route` (`[lat, lon]`, the last its aim) and `call` (two words: `AWX_LOW`, `AWX_LOW_FAST` or `AWX_VERY_LOW_FAST`, then `AWX_DRONES`, `AWX_JET_DRONES` or `AWX_CRUISE`); a ballistic wave `aims` (`[lat, lon]`, one missile each), `from_deg` and `show_s`}]. Compiled into `sim.raid` (UTM 36N); the compiler refuses an unknown word, kind or type. A mission with one needs an air-to-air store aboard (`briefing.rs mission_arming`) and is flown by `flight/raid.gd` |
| `campaign` | a campaign day's mission only, written by the campaign (`iaf_campaign` `State::mission`, [campaign-plan.md](campaign-plan.md) §9.3), never a file of `data/missions` (a CAP station's day also has a `raid`, whose flow's end ends the day, §14): `id` (the campaign), `day`, `task`, and the target's area as the war left it: `targets` [{`id` (the campaign target's id), `name`, `unit` (a unit record), `lat`, `lon`, `heading`; a mobile launcher also `tel` {`out_s` (when it leaves its hide, s of the mission's clock), `toward` (its missiles' true course)}}] and `sites` [{the same with `kind`, an air-defence site kind of §5.2}], and `nets` [{`radar`, `post` {`lat`, `lon`}}] (an S-300 regiment's network: its search radar and command post, written beside the area's standing S-300 battery), and `flights` [{`unit` (a unit record), `count`, `lat`, `lon`, `alt_m` (m above the sea), `heading` (true, facing home)}] (the area's enemy patrol, the record's area `patrol`: a pair on CAP over the area's centre). The game's compile (`IafCampaign.mission`) puts them into `sim.range`, placed by `flight/range.gd`: each unit with its campaign id `cid` (a launcher with its `tel`, its course in the engine's frame, driven by IafTel, [../../docs/ai.md](../../docs/ai.md) §29), the sites switched on as the range's, each network (`nets` [{`radar`, `post`}], world points) over every site placed, each patrol (`flights` [{`unit`, `jets` (each jet's world point), `heading`, `station`}]) put in the air as an enemy pair once the jet is within 200 km, and the day into `sim.campaign` (`flight/campaign_day.gd` ends the flight); a strike needs an air-to-ground store aboard (`briefing.rs mission_arming`) |
| `targets`, `sam_sites` | placed units: `unit`, `name`, `side` (default red), `lat`, `lon`, `alt_m`, `heading`, optional `route` [{`lat`, `lon`}, at least two] and `speed_kmh`; a target takes role 1 (role 2 in a training mission, whose scorer judges it: the runtime's role rules would open the 1998 game's pass box), a SAM site role 2 |

How a mission compiles (`sim.rs compile_mission`): an empty mission with the seven parts (`skeleton`), then the
mission editor's builders: `blank`, `set_flight` for Kidon 1 (Player1 at the start, role 0 "must survive"; a four-ship's
wingmen Player11, Player111 and Player1111 on the next spots, given as `set_flight`'s `wings`: the 1998 mission editor
passes none and keeps its two member slots) and the other flights, `add_entity` and `set_role` for the placed units, `set_route` for their routes. A lat / lon becomes
UTM 36N metres (`sim_bases::utm36n`), and a true heading the grid's. The start's altitude is the terrain's ground at
the start (`mission_edit::Heights`, as the game's `height_at`), `elevation_m` without a terrain. The compiled file holds
`"frame": "real"`: its units stand at the real bases already, so no base move touches it. A runway start stands on
the lineup point of that runway end (§12: 100 m past the declared runway's start, inferred), on the runway's heading.

Red flights of the threat set wait for its records. The range's drones use `set_red_flight` with their own start
(`start` [x, y, alt, heading] in place of a 1998 base) and brains (`brains` [leader, wingman]).

### 5.0 The checklist cards: `data/checklists/<file>.json`
One card per cockpit, the same in every mission (training.md §12): `jets` (the jets that carry it: `f16i`, `f16d`;
`f35i`), `about`, and `sections` in order, each `{"id", "en", "he", "when"?, "starts"?, "items"}`: `when` `"air"`,
`"approach"` or `"landed"` (the section waits for that phase), `starts` `"hot"` or `"air"` (a jet that starts so opens the card there).
An item is `{"id", "en", "he", "how"?, "where"?, "check"?, "control"?, "key"?, "lesson"?}` (`lesson`: `true` for an
item only a lesson that asks for it shows, the night lighting, training.md §16.2) (`key`: the key table's record, or a list of them, for
a step whose control has no key of its own: the throttle, the speedbrakes, the AVIONIC POWER switches' one key; the
manuals' step tables show it): `id` unique on the card (a start-up lesson's
`training.checklist` names it; the flight model's step ids `main_power`, `starter`, `engine`, `avionics`, `ins`,
`canopy` keep their own debrief lines); `how` and `where` `{"en", "he"}`; `control` the 3D cockpit's node names the
training ring outlines; `check` the state that ticks it (`step`, `set`, `test`, `lamp_off`, `switch`, `state`, `gear`,
`throttle_off`, `speedbrake`, `ar`: training.md §12). No `check`: read and acknowledged, ticked as its section opens. `refuel`: the air refuelling
checklist, sections of the same form (`when` `"air"`), run as a second card and shown on the notebook's AIR REFUEL tab
only with a tanker (training.md §11); its item ids are unique on the whole card. Read at run time by
`modern-iaf/flight/card.gd`; not compiled.

### 5.1 The weapons range: drones, brains and ground targets

The range missions (`<base>_range`, menu 2013 / 2023 / 2033; [training.md](training.md) §3.4) give the radar, the
RWR, the missiles, the gun and the bombs something to work on (avionics-plan.md §6 slice 1). Their units are the
sim's own (the user's decision of 17 Nov 2026, avionics-plan.md §8, item 1); no threat record is used.

- **Drones** (`data/db/units/drone_f16.json`, `drone_f35.json`): our F-16 and F-35I models (`model`: the file name in
  the sim's aircraft index, `f16/f16_h.gltf`, `f35i/f35i.gltf`), flown by the shared AI (`shared/ai/ai_flights.gd`) on
  the flight model of their type code. Clean: no stores, no gun, and no `airframe`, so the Hangar does not list them.
- **Ground targets** (`target_f16.json`, `target_mig29.json`): retired airframes parked in the open (class `vehicle`,
  type −1, no brain, strength 600), drawn as range hulks (`f16_hulk`, `mig29_hulk`): our F-16D's and MiG-29's
  models stripped of canopy, panels, engine and markings, their paint faded and rusty, on their bellies as the A-4
  hulk of the Avon Park range lies[^avon-hulk].
- **The towed target** (`target_sled.json`, strength 600): each range's Target 5, the radar's GMT mover. It is a
  truck-shaped target of plywood on a skid sled (`target_sled`), pulled 55 m behind a tractor (`tow_truck`) on a
  cable. Real ranges tow such a target 150 to 200 ft behind the vehicle[^fw301-tow], or pull a sled with a
  remotely driven truck[^melrose-sled]. The unit is the sled; the tractor is only a look and cannot be hit. A destroyed sled
  stops, and the tractor with it.
- **Strafe panels** (`target_strafe.json`, strength 300): a painted cloth panel between two poles that lean back, with
  guys and an earth berm (`strafe_panel`), after the US Air Force's range standard[^afi13-212-marks].
- **Enemy ground targets** (`target_t72.json`, `target_ural.json`): a T-72 tank and a Ural-4320 truck (class
  `vehicle`, type −1, no brain), drawn with our models (`"model"`: their `res://shared/extra/models/…` file, which
  `Gltf.objects_path` takes as it is; [../../docs/credits.md](../../docs/credits.md)). The Ovda range (§5.2) places the T-72 as its bull.
- **Campaign targets** (`target_tel.json`, `target_radar.json`, `target_building.json`, `target_plant.json`,
  `target_shelter.json`; the air force command centre `target_af_command.json`; the missile plants
  `target_plant_khojir.json` and `target_plant_isfahan.json`): the units a campaign day's mission stands for a target's `unit` (a launcher, a radar, a
  command post, a production plant, an airbase's hardened aircraft shelter; class `vehicle`, type −1, no brain), drawn
  with our models ([campaign-plan.md](campaign-plan.md) §16.10) at the record's `scale`. A building's `clear_m` [width, length] (m) is the ground its
  model covers: the town's own buildings and trees there are not drawn ([scenery.md](scenery.md) §4).
- **Sea target** (`target_barge.json`): class `ship` (15, a boat, which the radar's SEA mode lists), a target barge
  towed off the coast as each range's Target 6 (docs/radar.md §9.7). The model is our own
  (`tools/enemy_models/israel_radars.py`, 4,278 triangles, 1.0 MB, textures of 2048 px): a steel deck barge
  30 m long and 10.9 m wide, its deck 2.7 m above the water, with a 20 ft container at each end, after a barge the US
  Marine Corps turned into a bombing target[^dvids-barge]. The aim point is its middle, and `radius_m` is half its
  length (15 m), so a hit anywhere on the deck counts.
- **Brains** (`data/db/brains/<id>.json`): `id`, `number` (the bdb brain id, 1..999), `name`, `rules`, `notes`. A
  rule is `{"if": [[measure, op, value], …], "then": [action, …]}`; `["always"]` is a condition that always holds.
  Measures (docs/ai.md §4): `always` 0, `altitude_m` 4, `speed_kt` 6, `target_range_m` 13, `random` 15 (0..100),
  `waypoint` 33, `damage_pct` 36; ops `==`, `>`, `<`, `>=`, `<=`, `!=`. Actions (docs/ai.md §5): `straight` 100,
  `horizontal` 150, `run_away` 160, `break_90` 170, `hold` 230, `navigate` 240 (fly the route), `select_air_target`
  400 (pick the best air contact of the unit's sensor: a lock the player's RWR hears). No weapon action exists, so no
  brain of ours shoots. Modern IAF flies a jet with one of the target drones' brains below on its own AI
  (`iaf_ai::target`, docs/ai.md §21): the record's actions name its kind (any record of only `navigate`,
  `select_air_target`, `break_90` and `run_away` is one), and the evading drone's 9 km and roll under 50 are fixed in
  `target.rs`, so a change to these records' conditions needs the same change there. For any other brain the rules
  run in order every period (2 s, × 1.5 for an enemy at the Normal AI level) and per action type the first rule that
  fires wins (`brain.gd`), so a later `navigate` runs only when no manoeuvre fired before it. `iaf-sim db` compiles them into the
  bdb's Brains part (`rules0`: `list16` the conditions, `list20` the actions) and an Actions row per action used (its
  id the action code).

| brain | does |
|---|---|
| `drone` (1) | flies its route |
| `drone_radar` (2) | its radar on (a lock on the nearest jet), flies its route |
| `drone_evade` (3) | tracks the nearest jet; inside 9 km of it breaks 90° or turns away, at random every period; else flies its route |

The first six missions, two per MVP base (plan.md, MVP): start-up (`<base>_startup`) and take-off (`<base>_takeoff`)
at Ramon (Sufa, menu 2011 / 2012), Ramat David (Barak, 2021 / 2022), Nevatim (F-35I, 2031 / 2032) and Hatzerim (F-15I, 2041 / 2042). Each jet
stands on its base's parking spot for its unit (B2b, 2026-11-03; [airbases.md](airbases.md) §5). The take-off route is
one point 10 km beyond the runway's far end, 900 m above the field. Their pass rules are in `training`
([training.md](training.md)).

Example, parts of `modern-iaf/data/missions/ramon_takeoff.json`:
```json
{
  "category": "training",
  "time": "08:00",
  "wind_kt": 0,
  "wind_from": 0,
  "start": {
    "unit": "f16i",
    "base": "Ramon",
    "at": "parking",
    "elevation_m": 648
  },
  "flights": [],
  "targets": [],
  "sam_sites": [],
  "sources": {
    "time": "inferred",
    "wind_kt": "inferred",
    "wind_from": "inferred",
    "start.elevation_m": "oa",
    "route": "inferred",
    "training.time_budget_s": "inferred",
    "training.heading_tolerance_deg": "inferred",
    "training.end_hold_s": "inferred"
  },
  "notes": {
    "start": "the base's parking spot for the unit (modern-iaf/data/airbases, airbases.md §5); the altitude: the terrain's ground there (elevation_m without the terrain)",
    "route": "the departure point: 10 km beyond runway 25R's far end on its heading, 900 m above the field"
  },
  "footnotes": {
    "oa": "OurAirports, airports.csv (public domain; LLRM elevation 2126 ft), https://davidmegginson.github.io/ourairports-data/airports.csv"
  },
  "id": "ramon_takeoff",
  "menu_id": 2012,
  "title": {
    "en": "Take-off",
    "he": "המראה"
  },
  "briefing": {
    "purpose": {
      "en": "To fly a full departure with the tower: the start-up and taxi clearances, the taxi to runway {runway}, …",
      "he": "לבצע יציאה מלאה מול המגדל: אישורי התנעה והסעה, הסעה למסלול {runway}, …"
    },
    "how": [
      {"at": "start", "en": "You start cold at your parking spot, … {key:47:1} requests start-up; …", "he": "…"},
      {"at": "hold", "en": "Stop short of runway {runway} at the holding point, … Request line-up: {key:47:3}. …", "he": "…"}
    ]
  },
  "win": {
    "en": "Mission - successful. Airborne with the gear up.",
    "he": "המשימה הצליחה. באוויר עם כן נסע אסוף."
  },
  "lose": {
    "en": "Mission - failed. Better try again.",
    "he": "המשימה נכשלה. כדאי לנסות שוב."
  },
  "runway": "25R",
  "route": [
    {
      "lat": 30.73737,
      "lon": 34.55702,
      "alt_m": 1548,
      "speed_kmh": 600
    }
  ]
}
```

### 5.2 The training range: `data/ranges/<id>.json`

One range serves every course's air-to-ground and threat lessons ([training.md](training.md) §18.1): `ovda`,
in the southern Negev 15 to 30 km north of Ovda. The IAF's training centre by Ovda has live-fire ranges with ground
targets and SAM threats[^key-aero]; the range's name, place and layout are not published (searched 28 Nov 2026), so
every figure of the file is inferred, its sites with the threat emitters of Blue Flag 2021 as their model[^bf21].

| field | meaning |
|---|---|
| `id`, `name` | the range's id (a mission's `range`) and its name `{"en", "he"}` ("Ovda range", "מטווח עובדה") |
| `area` | the range's ground, `[[lat, lon], …]` (at least three corners) |
| `circle` | the bombing circle: its centre `lat`, `lon`, the score rings `rings_m` (25, 50, 100 m, for the lessons' scoring and drawn on the ground) and the bull, a hulk of `unit` named `name` at the centre |
| `strafe` | the strafe row: `count` targets of `unit` `spacing_m` apart, centred on `lat`, `lon`, square to the run-in `heading` (true), named "`name` 1", "`name` 2", … |
| `sites` | the SAM sites: `kind` (an air-defence site of [../../docs/ai.md](../../docs/ai.md) §15: `s300`, `tor`, `zsu`, `strela`, `igla`), `name`, `lat`, `lon`, `heading` (true) |
| `control` | range control's radio station: `callsign` `{"en", "he"}` and `uhf_mhz` |
| `sources`, `notes`, `footnotes` | as every file (§1) |

The Ovda range: a T-72 hulk as the bull at 30.09° N 34.86° E; four strafe panels 30 m apart, 2.4 km east of it,
across a run-in from the east; an S-300PMU-2 battery (30.16° N 34.84° E), a Tor-M1 (30.14° N 34.91° E) and a
ZSU-23-4 (30.12° N 34.88° E), each facing south; range control "Range" ("מטווח") on 263.75 MHz, invented as the
notebook's frequencies are. From Ramon the bull is about 75 km, from Nevatim about 125 km, from Ramat David about
330 km.

`iaf-sim missions` compiles each file into `ranges.json` beside the missions ({id: range}): the points in the sim's
frame (UTM 36N, grid headings), the strafe row laid out one by one into `targets` after the bull, the sites' kinds
checked. `data/ranges` is an input of the `sim-missions` stamp. In flight `modern-iaf/flight/range.gd` stands the
targets on the ground once the ground under the jet has loaded (`convoys.gd` `vehicle`: mission entities of the unit
records, on the side against the player's, so the sensors, the weapons and the scorer take them as any ground unit),
stands them again on the finer heights every 5 s as they load, and with `range_threats` spawns the sites
(`air_defence.gd` `spawn`) once the ground under them has loaded. Checked by
`sim::tests::the_ovda_range_compiles_inside_its_area` and `modern-iaf/tests/test_range.gd`.

**The range's ground marks** (`modern-iaf/flight/range_marks.gd`; the layout is Rust's, `iaf_ai::range_marks`) are
only a look and change no score:

- **The rings:** white-painted tyres on the ground along each scoring ring, with a line of tyres at 3, 6, 9 and 12
  o'clock out to 25 ft past the outer ring, on bands of graded ground. The US Air Force's range standard marks its
  circles so[^afi13-212-marks]; the tyres' spacing and the soil's colour are inferred. The tyres show from 6 km, the
  graded bands from everywhere.
- **The strafe panels' beds:** graded ground under each panel. The standard sets the panels 150 ft apart; ours keep the
  30 m of the scoring.
- **The tow:** the tractor, its cable and the sled's turn follow the target's own path 55 m ahead.

## 6. Our damage scale
The shared damage model compares a warhead's power with a unit's strength (docs/damage.md §2). No public source gives
either, so the sim sets its own scale (inferred): a fighter has strength 300 (the value `real_weapons.gd`'s blast
rule assumes), a 20 mm hit does 100 (three hits destroy a fighter), an AIM-9M hit 400 (one hit), and a bomb
50 points per kilogram of explosive (the Mk 84: 429 kg → 21,450). Item D2 calibrates the scale against the threat set.
A hardened target's unit record gives `hardness_m` (its protection in metres of reinforced concrete; the aircraft
shelter 1.0); a penetrator on it that reaches that depth counts 2 × its power, any other burst 0.25 × (inferred;
[../../docs/damage.md](../../docs/damage.md) §4.1, the penetrations in [../../docs/real-weapons.md](../../docs/real-weapons.md) §1.6).

## 7. Where the compiled files go, and why
- `sim.bdb.json` sits beside the original's `default6_1.bdb.json`, as the brief asks: `MissionRuntime.load_bdb` reads
  `converted/missions/<bdb>.json`, and the bdb's `_file` (`"sim.bdb"`) is how `weapon_db.gd` finds its models in
  `objects.json`.
- The missions go to `converted/modern-iaf/missions/`, not `converted/missions/` (accepted by the orchestrator,
  2026-11-02). The Rust tests that read every
  file in `converted/missions` take each mission there as an original (the calibration of `mission_edit.rs` counts
  the missions that can never pass), and a sub-folder there breaks the ones that read every entry as a file. The
  game today reads only `converted/missions/missionlist.json`; the sim's front end (item A1 / E2) hands a compiled
  mission to the flight as the mission editor's Fly does (`Settings.mission_files_override`), which
  `tests/godot/test_sim_data.gd` uses.
- The original's tools leave the sim's output out: `iaf-convert aircraft` / `objects` skip `sim.bdb.json`
  (`aircraft.rs read_bdbs`), and the scenery's and roads' fingerprint (`scenery.rs converted_inputs`) skips it and
  hashes `objects.json` without its `"sim.bdb"` key, so compiling the sim makes no scenery again.
- `iaf-sim db` changes only the `"sim.bdb"` key of `objects.json`; a missing file starts empty, any other read
  error stops the step. `iaf-convert objects` rewrites the original's keys and keeps the ones it did not write
  (`convert.rs keep_others`), so the two steps run in either order.
- Every JSON file the sim writes is compact, on one line (plan.md: JSON the game reads is compact): `iaf-sim`'s
  outputs, `user://devices.json` and each sortie's debrief record in the records database (§13). `objects.json` keeps the
  indented form `iaf-convert objects` gives it, so the original game's converted files and the scenery's
  fingerprint stay as they are. The files a person edits, under `modern-iaf/data/`, are indented. The tests
  `every_data_file_compiles_and_loads` and `own_sounds_and_keys_compile` (`sim.rs`) check every compiled `.json`.

## 8. Checks
- `cargo test -p iaf-tools --lib sim::`: every data file compiles and loads as the game reads it (each entity's unit
  and each station's weapon exist in the bdb, each weapon type has a weapons.ibx section that the ini parser reads,
  the names the modern weapons base on exist, each mission's player must survive); a runway start takes the end its
  number names; a figure without a source is refused.
- `sim::tests::drafts_are_skipped_and_compile_once_approved`: the drafts stay out of the compile and compile cleanly
  once approved (§11).
- `tests/godot/test_sim_data.gd`: runs `target/release/iaf-sim`'s `db`, `own` and `missions` itself (`tools/test.sh` builds it; NEEDS DATA
  without it), which writes only the sim's own output into the shared `assets/`; then every compiled mission and sim.bdb through `MissionRuntime`, `PlayerAircraft.object_for` and
  `weapon_db.gd` (with the AIM-9X and GBU-31 built on our bases), each jet's `"airframe"`, every weapon's motion
  section through `weapon_db.gd`'s ibx reader, and the Ramat David start-up loaded into a flight (flown on the
  sim's own terrain and bases by the M0 probe, §12).
- Further unit tests in `sim.rs`: only the player's jet must survive, placed units take the grid heading, a parking
  start takes its base's spot at the terrain's height,
  duplicate ids / too many flights / two weapons on one ibx section are refused, the original's converters skip
  `sim.bdb.json`; in `scenery.rs`: the fingerprint is the same with and without the sim's output.

## 9. Sources of the first data
Each data file holds its own footnotes. The ones the first data uses:
- the bases (`data/airbases/`, §10): OpenStreetMap[^osm]; runway widths and field elevations: OurAirports[^oa];
- the jets' spans and the F-35I's gun: Wikipedia[^w-f16][^w-f35]; the F-16's 511 rounds: General Dynamics OTS[^gdots];
- the M61A1's muzzle velocity[^m61], the AIM-9M[^ds-aim9][^f16net] and the Mk 84[^mk84].

## 10. Airbases: `data/airbases/<icao>.json`

Written by `tools/modern-iaf/osm_airbase.py` from OpenStreetMap and OurAirports ([airbases.md](airbases.md)); compiled
by `iaf-sim airbases` into the theatre's frame (§12). Places are WGS-84 `lat` / `lon`, headings true degrees,
lengths metres; a polygon or polyline is a list of `[lat, lon]`. Every item names its source as §1 asks: `"source"`
(one for the item) or `"sources"` (by field), each a footnote name of the file, `"inferred"` or `"open"`; an OSM
item also holds `"osm"`, its element (`"way/188475529"`).

| field | meaning |
|---|---|
| `icao`, `name` {`en`, `he`}, `osm` | the base; `osm` is its aerodrome way |
| `elevation_m`, `reference` {`lat`, `lon`} | the field elevation and reference point |
| `boundary` | the aerodrome way's ring |
| `runways` | `designator` ("07L/25R"), `osm`, `length_m` (the way's), `length_published_m` (null: none), `width_m`, `surface`, `ends`, `sources`; `arresting_gear` [{`from` (an end's designator), `m` (from that end along the centreline; negative: on the stopway before it)}] when the base's chart shows cables |
| `runways[].ends` | two, the low number first: `designator`, `lat`, `lon` (the way's end), `heading` (toward the other end), `displaced_threshold_m`, `elevation_m` (null: none), `ils` (null: none known), `taxiway_entry_m` (the first taxiway joining from this end, null: none), `runway_start_m` (where the declared runway starts; B2b puts the lineup point from it), `sources` |
| `stopways`, `taxiways` | `osm`, `points` (the centreline); a taxiway may hold `name`, `ref`, `width_m`, `note` |
| `holding_positions` | `osm`, `lat`, `lon` |
| `aprons`, `shelters` | `osm`, `polygon`; a shelter's `kind` is `hangar` (OSM hangar) or `shelter` (OSM bunker) |
| `tower` | `lat`, `lon`, or null (`sources.tower` "open") |
| `lights` | PAPI / approach lights: `kind`, `osm`, `lat`, `lon` (none in OSM at the five bases) |
| `parking` (in `modern-iaf/data/parking.json`, by ICAO code) | the start-up spots, a unit's leader first, then its wingmen: `unit` (a unit id, `f15i` for the F-15I), `lat`, `lon`, `heading` (the nose), `source`; or instead of the place `shelter`, the `ref` of a shelter row of the base's furniture file (`data/furniture/<icao>.json`): the jet starts at the shelter's middle, nose to its door, and the furniture's parked jet there is left out ([airbases.md](airbases.md) §5). The missions step reads the furniture files for that. Their own file since 2026-11-17: the theatre's stamp hashes the airbase files, and a moved spot leaves the theatre as built. An airbase file written before then holds the spot of that time under `parking`; `sim_bases::load` takes parking.json's |
| `sources`, `footnotes` | the base's own sources and the full citations |

Example (parts of `llrm.json`):
```json
{
 "icao": "LLRM",
 "elevation_m": 648,
 "runways": [
  {
   "designator": "07L/25R",
   "osm": "way/188475529",
   "length_m": 2684.9,
   "length_published_m": 2700,
   "width_m": 45.1,
   "ends": [
    {
     "designator": "07L",
     "lat": 30.7728061,
     "lon": 34.6531986,
     "heading": 66.8,
     "displaced_threshold_m": 0.0,
     "elevation_m": 642.5,
     "ils": null,
     "taxiway_entry_m": 0,
     "runway_start_m": 0,
     "sources": {"lat": "osm", "lon": "osm", "heading": "osm", "displaced_threshold_m": "oa", "elevation_m": "oa",
                 "ils": "open", "taxiway_entry_m": "osm", "runway_start_m": "inferred"}
    }
   ],
   "sources": {"designator": "osm", "ends": "osm", "width_m": "oa", "length_published_m": "oa", "length_m": "osm",
               "surface": "osm"}
  }
 ]
}
```

`modern-iaf/data/parking.json`:

```json
{
 "LLRM": [
  {"unit": "f16i", "shelter": "S2", "source": "inferred"},
  {"unit": "f16i", "shelter": "S3", "source": "inferred"}
 ],
 "LLRD": [
  {"unit": "f16d", "lat": 32.6678273, "lon": 35.1762686, "heading": 177, "source": "inferred"}
 ]
}
```

Check: `cargo test -p iaf-tools --lib sim::tests::every_airbase_has_runways_with_two_ends_and_a_width` (every file
parses, every runway has two ends with a place and a heading, and a width; every source resolves).

### 10a. The circuit sides: `data/circuits.json`

Each runway end's traffic circuit side, `"left"` or `"right"` (left-hand or right-hand), by ICAO code and designator,
with `sources` (per base, a key of `footnotes`) and `footnotes`. Its own file, as `parking.json`: the theatre's stamp
hashes the airbase files, and a side changed there would rebuild the theatre. `sim_bases::load` reads it with the
airbase files (every end of a base needs a side once the file has the base); `iaf-sim airbases` compiles the take-off
end's side and the other end's into iaf.ibx (§12 `PatternSide`). The sides and their sources:
[training.md](training.md) §14.1. An excerpt:

```json
{
 "LLRD": {"09": "left", "27": "left"},
 "LLNV": {"08R": "right", "26L": "left"},
 "sources": {"LLRD": "icao_default", "LLNV": "nevatim_chart"}
}
```

Check: `cargo test -p iaf-tools --lib each_bases_pattern_side_is_its_data`.

### 10b. The prohibited areas: `data/airspace.json`

The prohibited areas over and by the Negev from the Israel AIP's ENR 5.1 (`prohibited`: each `id`, its `polygon` of
[lat, lon] points, and an arc of its edge as a circle in `circles`: `centre`, `r_km`), with its `source`. No setup step
reads it: the check `cargo test -p iaf-tools --lib the_training_areas_keep_clear_of_prohibited_airspace` keeps every
point of the air-to-air lessons' areas over the Negev and every point and leg flown (from the base and back) at least 10 km outside each area
([training.md](training.md) §16.11).

## 11. Drafts: `data/db/drafts/`
A draft is a unit or weapon record that waits for the user's decision. It sits in `data/db/drafts/units/` or
`data/db/drafts/weapons/`, in the same format as §3 / §4, with one more field:
`"status": "pending the user's decision"`.

- **Kept out:** `iaf-sim db` reads only `data/db/units/` and `data/db/weapons/`, so a draft never reaches the
  compiled files in `assets/`, and no mission can name it.
- **Approval:** move the file to `data/db/units/` or `data/db/weapons/` and delete its `status` line (`git mv`, one
  edit). The `status` field is the only mark of a draft. `iaf-sim db` refuses a record outside `drafts/` that still
  holds a `status`.
- **Checked while pending:** `sim::tests::drafts_are_skipped_and_compile_once_approved` approves every draft that
  way in a copy of the data and compiles it with the live records. It checks numbers, ids, classes, kinds, weights
  and every figure's source. It reads each weapon's own weapons.ibx section back through the ini parser, found as
  `weapon_db.gd` `motion_for` finds it (generation · 1000 + type, so the Ta'er-2B's 005630 too). It also checks a
  unit's `radar_km` in its Objects row, and each SAM's launch zone from rest against its `range_km` (§4, `burn`).

The first drafts are the threat set of [threats.md](threats.md) §6, listed with their figures and open points in
[threats.md](threats.md#7-the-records-drafts) §7 (item D2, 2026-11-03).

## 12. The compiled airbases (`iaf-sim airbases`)

`crates/iaf-tools/src/sim_bases.rs` turns the five files of §10 into the three shapes the shared readers take. Every
place is UTM 36N metres (the theatre's world X / Y), every heading the grid's (clockwise from grid north; the true
heading turned by the meridian convergence, about 1° over Israel). Each base has an iaf.ibx section name, which is
also its `airbases.json` name: Ramon `Ramon`, Ramat David `David`, Tel Nof `TelNof` (the original's names for these
three), Hatzerim `Hatzerim`, Nevatim `Nevatim` (appended to `iaf_flight::airbase::SECTIONS`; the original's file has
neither, so the original game reads its own ten bases).

**Take-off end and lineup (inferred).** Each base takes off from one runway end: Ramon 25R, Ramat David 27, Nevatim
26L (the missions' runways), Hatzerim 28L (its longest runway, into the prevailing westerly wind), Tel Nof 33L (into
the prevailing westerly wind; `sim_bases::BASES`). A lineup point lies
on the centreline 100 m past the declared runway's start (`runway_start_m`, airbases.md §4) of its end.

**`converted/own/iaf.ibx`**: one section per base, the keys `iaf_flight::airbase::Airbase::from_section` and the
radio (`radio.gd _load_bases`) read; no other section (the readers of `[Scenario]`, `[Debrief]` and the others take
their defaults without one). Nothing in it comes from the original's file: its keys were read there to learn the names.

| key | meaning (ours) |
|---|---|
| `TowerLocX`, `TowerLocY`, `TowerLocZ` | the tower; its ground height. Only Nevatim's tower is known (airbases.md §5): the others take the base's reference point (OurAirports, inferred). The flight model calls a start at the base when it lies within 5 km and 15 m (height) of it |
| `LineupLocX`, `LineupLocY`, `LineupLocZ` | the take-off end's lineup point; its ground height. A start within 100 m of it starts with the engine running |
| `RunwayNumber` | the take-off grid heading, whole degrees (the reader truncates; written rounded). The tower's wind rule takes it |
| `RunwayHeading` | ours: the same heading to 0.01°, for the line the AI rolls and lands on and the HUD's ILS (`iaf_flight::airbase::Airbase::runway_deg`); the original's file has none, and there `RunwayNumber` counts. Over a 1,500 m roll half a degree is 13 m, and a pairs wingman rolls 15 m beside the centreline of Hatzerim's 34 m runway |
| `GlidePath` | ours: the ILS glide path's angle above the horizon, 3° at every base (`sim_bases::GLIDE_PATH_DEG`; the usual ILS glide path[^aim-gs]; inferred for these bases, whose data has no ILS). The HUD's ILS lines, the ADI's ILS bars and the training's glide slope grade centre on it (`iaf_flight::airbase::ils`); the original's file has no `GlidePath`, and there the exe's 5° stays |
| `PatternSide`, `PatternSideOpposite` | ours: the traffic circuit's side from the take-off end and from the other end, `L` or `R` (§10a). LandingCL mirrors its points on an `R` end (`iaf_flight::airbase::Airbase::pattern_right`, [training.md](training.md) §14.1); the original's file has none, and there the exe's left-hand circuit stays |
| `RunwayDesignator`, `RunwayDesignatorOpposite` | ours: the take-off end's designator ("26L") and the other end's, the ones painted on the runway and on the signs (§10 `designators`). The tower says these (the opposite one when it turns the runway into the wind); without them it says RunwayNumber / 10 (at Nevatim's 256°, "25" for the runway marked "26L") |
| `TaxiWayPtsFrom`, `FromTaxiPtX<i>`, `FromTaxiPtY<i>`, `FromTaxiPtHdg<i>` | departure of the first spot: from its way out (the hub) along the taxiways to the take-off end's runway start, then the lineup; each point's heading is its leg's. The readers of one path take it (the radio's holding point, the tests) |
| `TaxiWayPtsTo`, `ToTaxiPtX<i>`, `ToTaxiPtY<i>`, `ToTaxiPtHdg<i>` | arrival of the first spot: from 100 m past the other end's runway start (where a jet that landed rolls out) along the taxiways to its way out |
| `HangarsNum`, `HangarPtX<i>`, `HangarPtY<i>`, `HangarPtHdg<i>` | the parking spots (§10 `parking`, in the file's order), the nose's heading |
| `ToHangarTurnPt…<i>`, `FromHangarTurnPt…<i>` | spot i's way out: where the way along its nose meets its lane (`taxi_lines`); headings toward the spot / along its departure's first leg |
| `HangarPtsFrom<i>`, `FromHangar<i>PtX<j>`, `…Y<j>`, `…Hdg<j>` | ours: spot i's own departure, from its way out along the taxiways to the lineup (the first spot's is `FromTaxiPt…`). The AI takes it in place of the turn point and the shared path (`iaf_flight::airbase::Airbase::departure`); the original's file has none |
| `HangarPtsTo<i>`, `ToHangar<i>PtX<j>`, `…Y<j>`, `…Hdg<j>` | ours: spot i's own arrival, from the landing roll's end to its way out, the last heading toward the spot (`Airbase::arrival` adds the spot) |

The taxi paths follow the shortest way on the OSM taxiway network (Dijkstra; ways joined where they share a point,
and along each runway between the taxiway points that lie on it: at Ramat David the taxiways meet only through the
runways), thinned to the points that turn by more than 8 m (Ramer–Douglas–Peucker). A metre along a runway counts as
four (`RUNWAY_TAXI_COST`, inferred, 2026-11-15): the departure keeps to the taxiways to the runway's start and crosses
a runway rather than back-taxi on it.

**`converted/terrain/israel/airbases.json`**: `{"bases": [...]}` in the shape `iaf-terrain airbases` writes for the
original (`airbases.gd`, `airbase_lights.gd`, the tower's wind turn), found through `Settings.airbases_file()`:
`name`, `lineup`, `runway_deg`, `runways` (the take-off runway first: `ends`, `width`, `heading` from ends[0], `length`,
`numbers`, `letters`, `thresholds` = the declared runway's start from each end; ours also `designators` and `lineups`
per end, and `cables`: each arresting cable's two ends at the runway's edges), `taxi` (the OSM taxiway centrelines), `mask` {`file` (under `converted/terrain`), `origin` (north-west
corner), `px_m` 2, `w`, `h`}; ours also `icao`, `tower`, `parking` [{`unit`, `at`, `heading`}] and `signs`
[{`at`, `facing` (grid degrees: the way the face looks, toward the taxiing jet), `panels` [{`style` "mandatory" or
"direction", `text`, `arrow` (the turn in degrees, positive right; null on a mandatory board)}, left to right]}]: the
taxiway signs ([airbases.md](airbases.md) §9); and `furniture` [{`kind`, `at`, `heading` (grid degrees), `size`
[along, across] m, a building's OpenStreetMap `tag` where it has one} or a fence's {`kind`, `line`}]: what stands on the base, from `data/furniture/<icao>.json`
([base-furniture.md](base-furniture.md) §3, §4).

**The masks** (`israel/airbases/<name>.png`, 2 m pixels over the base's outline and runways plus 300 m): red = paved
(runways and stopways at the runway's width, taxiways at their OSM width or 23 m, aprons and shelters), green =
concrete (aprons and shelters, blurred over one pixel), blue = the distance to the nearest taxiway centreline,
0–10 m → 0–255 (the taxi line).

**`converted/own/terraintype.dat`**: the surface flags' BSP tree (iaf_formats::terrain_types, docs/formats/ptt.md
"Terrain types") over the theatre: sea (0x4) where the 64 m height grid is 0 m and joined to the theatre's edge
(GLO-30's sea surface), within 300 m of OpenStreetMap's coastline its water side to 16 m ([terrain.md](terrain.md)
§12); inland water (0x2) inside OpenStreetMap's lakes, reservoirs and salt ponds of 10 ha or more
([terrain.md](terrain.md) §11); runways (0x10, the original's runway flag) on each runway's rectangle at its width;
the rest of each base's paved surface (taxiways, aprons, shelters' pads, stopways: the mask's red at half or more, on
an 8 m grid, a cell paved when any of its pixels is; and the AI's taxi paths of every parking spot, 23 m wide, where
OpenStreetMap maps no taxiway along them, as a spot's way out to its lane) with no flag (0x0: not land, so not the rough ground that
destroys a jet rolling faster than 25.7 m/s; not runway, which the runways alone carry); land (0x1) elsewhere. Two
equal sibling leaves are written as one. 14.9 MB (as built on 2026-11-30; the reader stops at a million nodes). GLO-30's missing tiles (open sea) are 0 m in the terrain's height nodes, so they
count as sea; a cell outside every height node counts as land.

The coastline and the inland water are cut from the OpenStreetMap extracts `sim_coast::water_extracts` lists (Israel and Palestine's
in `assets/source/scenery/`, the neighbours' whose country meets the theatre in `assets/source/roads/`: Lebanon,
Syria, Jordan, Egypt; 450 MB, the files `iaf-sim scenery` reads too), or, when one is not on the disk, read from the
game's own cut of them ([terrain.md](terrain.md) §12): the step downloads nothing. The wizard's stamp of the step holds each extract's pinned SHA-256.

The run takes about 47 s with the extracts there (40 s of it ogr2ogr cutting the water from them), and 17 s with the game's cut on a 4-core Windows PC beside other steps (measured 2026-12-22); it peaks at about 150 MB (measured 2026-11-03): the zero grid is one byte per 64 m cell
(43 MB), then the sea (43 MB, filled breadth first), the water classes (43 MB) and the inland cells (43 MB); the height nodes are dropped once the sweep has passed them, and
the masks are written into the image's bytes.

Checks (`cargo test -p iaf-tools --lib sim_bases`): the projection against GDAL; every lineup point on its runway's
centreline 100 m past the start; every parking spot on an apron; the departure path joins every spot to the lineup
and the iaf.ibx reads back through the flight model's reader; terraintype.dat flags a runway's centre as runway,
beside it land, every parking spot and each spot's path to the lineup (each 2 m) as not rough ground and the
ground 40 m beside the path as the mask has it; every base has taxiway signs off the paved surface, and Ramon's path
to 25R passes a holding and a direction sign naming 25R; the sea as sea, a lake as inland water and its island as land; the water polygons' filters (a river,
a seasonal salt pan and a small pond left out); the sea joined to the edge only. In the sim, the M0 probe flies each jet's
start-up (modern-iaf/tests/test_m0_boot.gd).

## 13. What a training flight writes (item E3b)
The game writes these at run time, under its `user://` folder (Linux: `~/.local/share/godot/app_userdata/Modern IAF/`;
tests: a temporary folder). [training.md](training.md) §9 tells when.

**The recording**, `user://flights/flight-<date>-m<menu id>.jsonl`:
the flight recorder's JSON Lines ([../../docs/blackbox.schema.json](../../docs/blackbox.schema.json)) at **version 2**:
the header's `"blackbox": 2`, its `"name"` (the jet's, e.g. "F-16I Sufa"; `"jet"` is the flight-model section) and two
more columns after the original's 26:

| column | type | meaning |
|---|---|---|
| `rpm` | number | engine RPM, %, 0.1 steps (0 cold; 60 at idle; 100 at military) |
| `avionics` | boolean | the avionics up (the start sequence's last step, training.md §7) |

and the event `radio`: `{"t", "event": "radio", "call": <"startup", "taxi" or "takeoff">, "answer": <the tower's
template, "KCH2" when no tower answers>, "text": <its words>}`; in a training mission the event `surface`:
`{"t", "event": "surface", "paved": false}` when the jet on the ground leaves the base's pavement (training.md §3.0);
the event `checklist`: `{"t", "event": "checklist", "step": <id>, "fault": <id, when refused>}` for each start-up
checklist key, and `{"t", "event": "checklist", "item": <card item id>, "on": false when unticked}` for each item of the
jet's checklist card ticked or unticked (training.md §12); and the event `eject`: `{"t", "event": "eject", "short": <below the seat's low limit>}` when the pilot ejects. The
combat logbook's events (2026-11-24, [storage.md](storage.md) §5): `kill` also carries `record` (the unit's record id
or a site part's name), `shared` and `assist` (a friendly finished it after the player's hit); `shot_down` carries `by` (`sam`, `aaa`, `fighter`, `crashed`); `fire`
`{"weapon", "n", "gun"}` for each store the player releases and each gun burst at its end; `impact` `{"weapon", "n",
"gun"}` for a round or weapon of the player's that bursts on an enemy unit; `lost` `{"key", "by"}` for a jet of the
player's flight; `countermeasure` `{"input"}` (`chaff`, `flare`, `program` or `consent`) for each countermeasure key
the player presses (training.md §16.13).
The original game keeps version 1 (no change).

**The records database**, `user://modern-iaf.sqlite` ([storage.md](storage.md) §5, `iaf_tools::pilot_log`): the table
`pilots` (`id`, the profile's `name`, `nickname` and `picture`) and one `sorties` row per scored flight (`id`, `pilot` (14 until the front end's pilot list), `mission_id`,
`mission`, `date`, `result` 1 pass / 0 fail, `elapsed_s`, `debrief`, `plane`, `combat`), the schema version in `user_version`.

**The debrief record**, a sortie's `debrief` column as JSON text: [training.md](training.md) §4's record (`mission`,
`kind`, `pass`, `reasons`, `items` (each with an optional `text`), `goals`, `strings` in English and Hebrew) plus
`flight` (the recording's absolute path), `date` (local, `YYYY-MM-DDTHH:MM:SS`) and `elapsed_s`; since 2026-11-24
`combat`, the flight's combat record ([storage.md](storage.md) §5; `{}` without combat).

**The JSON records from before the database** (until 2026-11-09), read once by the database's first open and left in
place: `user://debriefs/debrief-<date>-<mission id>.json` (one debrief record each) and `user://pilots/<pilot id>.json`
in the original game's shape (`iaf-reborn/menu/pilots.gd`): `{"missions": [{"id": <menu id>, "attempts": [{"result":
1 pass / 0 fail, "mult": 1.0, "bonus": 0, "kills": [], "losses": [], "debrief": <the debrief file>, "date": …}]}]}`.

## 14. Cockpit display data: `data/planes/_shared/cockpit/`, `data/planes/<jet>/cockpit/`
The data the 3D cockpit's screens draw ([cockpit.md](cockpit.md) §8): `_shared/cockpit/` holds every jet's files
(`tsd_map.json`, `rwrsymb.png`, `mfds.png`, `adi.png`), one folder per jet (`f16i`, `f16d`, `f35i`) its own
(`cockpit.json`); a jet's file of the same name replaces the shared one. `iaf-sim own`
(`crates/iaf-tools/src/sim_cockpit.rs`) writes both to `converted/own/cockpits/<jet>/`, the cockpit dir the shared
readers take; anything there that it did not write (files and folders) is removed.

| file in the data | compiled to | rule |
|---|---|---|
| `tsd_map.json` | `map.json`, `isr.png` | the polygons in longitude / latitude become the EMF-JSON shape `cockpit.gd _load_tsd_map` reads (a background rectangle over the frame, then one `polygon` op per ring, `brush` = the layer's colour); the background rectangle covers the theatre's box (`sim_terrain::BOX`); each point to UTM 36N (`sim_bases::utm36n`; the sim's world X / Y, [terrain.md](terrain.md) §2) and the TSD frame `u = (X + 166850) / 819200 · 1.0071394`, `v = (1043816 − Y) / 1064960 · 1.0071394` (`cockpit.gd` turns it back into X / Y). The same rings fill `isr.png` (640 × 832 at 640 m a pixel from the box's north-west corner; the GM picture `mfd.gd _isr` reads) at each layer's `radar` brightness. The original game's copy (`iaf-convert extras`, setup's `extras` step, into `assets/converted/extras/cockpit/`) compiles the same file into the 1998 frame: the background over the whole map frame, each point through the georeference, `isr.png` as the original's (1280 m a pixel, its default MAPFRAME), and `tsd.json`, the same map in the front-end TSD's frame (82.emf's: v without the factor 1.0071394); docs/front-end.md §8 "Modern map" |
| `rwrsymb.png` | copied | 17 glyphs of 10 × 10 times the scale (40 × 680 at 4); required |
| `adi.png` | copied | the ball, 128 × 128 times the scale (512 × 512) |
| `mfds.png` | copied | the MFD atlas, 264 × 924 times the scale (1056 × 3696); required |
| `cockpit.json` | copied, with `MAPFRAME` | the layout ([cockpit.md](cockpit.md) §4); required. `iaf-sim own` adds `"MAPFRAME"` {`left`, `top`, `right`, `bottom`}: `isr.png`'s frame in the terms of the original's cockpits.ibx [MAPFRAME] (`mfd.gd isr_px`: col = (X + 166828 − left) / (right − left) · 640, row = (top − (Y + 21164)) / (top − bottom) · 832), so left = E0 + 166828, top = N1 + 21164, 640 m a pixel. Refused with a `"Shared"` key (an own cockpit borrows nothing) or a section naming art (`FileName`, `NightFileName`). Its `image_scale` must match the art's |
| other `.json`, `.png`, `.webp` | copied | |

`tsd_map.json`:

| key | meaning |
|---|---|
| `background`, `background_radar` | the frame's fill (the sea, navy) and its GM brightness (0) |
| `layers` | in paint order: `name`, `brush` [r, g, b], `radar` (0..255), `rings` (each `[[lon, lat], …]`, the outer ring only; a hole is a later layer painted over it). Ours: `land`, `israel`, `area_c`, `pa`, `lakes` ([cockpit.md](cockpit.md) §8) |
| `source`, `license`, `_doc` | where it came from: OpenStreetMap, ODbL 1.0[^osm] |

The PNGs and the map are made by `tools/modern-iaf/cockpit_displays.py` (`art`: the SVG sources in
`tools/modern-iaf/cockpit/`, `map`) into `_shared/cockpit/`; the data folders hold no source. `cockpit.json` is written
by hand. Check: `cargo test -p iaf-tools --lib sim_cockpit::` (every jet compiles from the shared folder and its own,
the files have the readers' shapes; read back as `cockpit.gd` does, the map paints places at their UTM metres: Tel
Aviv, Katzrin and Majdal Shams as Israel, old Quneitra and Amman as neighbours, Ramallah and Gaza City as the PA's
areas, Ariel and Ma'ale Adumim as Area C, the Mediterranean and the Sea of Galilee as water; the GM picture through
`MAPFRAME` is lit on land and dark at sea; each layout has its sections; a stale file and folder go; a `"Shared"`
cockpit or one naming panel art is refused).

The HUD and display font is read where it lies, not compiled: `data/fonts/HersheySimplex.ttf` (`sim_settings.gd`
`HUD_FONT`), made by `python3 -I tools/modern-iaf/hershey_font.py` from `tools/modern-iaf/fonts/futural.jhf`
([cockpit.md](cockpit.md) §5).

## 15. The scenery and roads (`iaf-sim scenery`)

`crates/iaf-tools/src/sim_scenery.rs` writes the original's scenery and road formats in the theatre's frame:
`converted/terrain/israel/scenery/` (`L1/s_<i>_<j>.bin` and `lights/L1/s_<i>_<j>.bin` in `iaf_avionics::scenery`'s
cell format: f32 UTM metres; `manifest.json` with `frame` "EPSG:32636"; `theatre.json` listing the cells under
`israel`) and `converted/terrain/israel/roads/` (`iaf_avionics::roads`' format; its `manifest.json` adds `frame`
{`x_shift`, `y_shift`, `units_to_metres`}: the theatre's, which cuts the `L3` blocks). What, why and where:
[scenery.md](scenery.md).

The same step writes `converted/terrain/israel/places.json` whenever it is missing (`sim_scenery::places`, outside
the step's stamps): OpenStreetMap's `place=city`, `town` and `village` points in the theatre's box from the road
extracts (ogr2ogr's `points` layer), compact: `[{"kind", "en", "he", "x", "y"}]` (`en` = `name:en`, else `name`;
`he` = `name:he`, else `name`; UTM 36N metres), a place in two extracts once. The mission briefing's area map reads
it ([front-end.md](front-end.md) §10).

[^f16i-803]: "F-16I-Sufa-803-pic01.jpg", Wikimedia Commons, CC BY 2.0 (the left wing from ahead: an AIM-120 on the tip, a Python under station 2): https://commons.wikimedia.org/wiki/File:F-16I-Sufa-803-pic01.jpg
[^f16d-027]: Oren Rozen, "RamatDavid 020517 Barak 02.jpg", Wikimedia Commons, CC BY-SA 4.0 (the right side: an AIM-9 on the tip): https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_02.jpg
[^osm]: OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright (runway and apron ways via the Overpass API, 2026-10-20 and 2026-11-02).
[^oa]: OurAirports, runways.csv and airports.csv (public domain), https://davidmegginson.github.io/ourairports-data/
[^w-f16]: Wikipedia, "General Dynamics F-16 Fighting Falcon", https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon
[^w-f35]: Wikipedia, "Lockheed Martin F-35 Lightning II" (specifications; Armament: two bays of two stations, the outboard air-to-surface up to 2,500 lb, the inboard the AIM-120; six external stations: the wingtip pylons the AIM-9X, up to four GBU-39 on each outboard bay station; the AIM-9X not carried internally; each wing a 5,000 lb inboard and a 2,500 lb middle station; read 2026-11-10), https://en.wikipedia.org/wiki/Lockheed_Martin_F-35_Lightning_II
[^lm-f35a]: Lockheed Martin, "F-35A Conventional Takeoff and Landing Variant" (the station diagram), https://www.lockheedmartin.com/content/dam/lockheed-martin/aero/documents/F-35/f35A.pdf
[^w-aim120]: Wikipedia, "AIM-120 AMRAAM" (AIM-120C-5/6/7: 356 lb, 161.5 kg; 12 ft, 3.65 m; 44 lb, 20 kg warhead; Mach 4; AIM-120C 49 nmi, 90 km; read 2026-11-10), https://en.wikipedia.org/wiki/AIM-120_AMRAAM
[^gdots]: General Dynamics OTS, "F-16 20mm Gatling gun system", https://www.gd-ots.com/wp-content/uploads/2017/11/F-16.pdf
[^m61]: Wikipedia, "M61 Vulcan", https://en.wikipedia.org/wiki/M61_Vulcan
[^ds-aim9]: designation-systems.net, "Raytheon AIM-9 Sidewinder", https://www.designation-systems.net/dusrm/m-9.html
[^f16net]: F-16.net, "AIM-9 Sidewinder", https://www.f-16.net/f-16_armament_article1.html
[^mk84]: Wikipedia, "Mark 84 bomb", https://en.wikipedia.org/wiki/Mark_84_bomb
[^mf-f16i]: MilitaryFactory, "Lockheed F-16I Sufa (Storm)" (2 x short-range air-to-air missiles on wingtip launchers), https://www.militaryfactory.com/aircraft/detail.php?aircraft_id=2191
[^aft-f16i]: Airforce Technology, "F-16I Soufa Multirole Fighter, Israel" (equipped with the Rafael Python 5), https://www.airforce-technology.com/projects/f-16i-soufa/
[^f16net-tanks]: F-16.net, "Luke F-16 jettisons fuel tanks, lands safely" (two 370 gallon tanks, 18¼ ft long, 26½ in in diameter, 443 lb empty), https://www.f-16.net/f-16-news-article2018.html
[^ipms-f16i]: IPMS USA, "F-16I Sufa Part 1" (the Sufa's stores: 2 x 370 gallon wing tanks, 2 x 600 gallon wing tanks), https://reviews.ipmsusa.org/review/f-16i-sufa-part-1
[^f16net-aim9]: F-16.net, "AIM-9 Sidewinder" (stations 1 and 9, 2 and 8, 3 and 7; one missile each), https://www.f-16.net/f-16_armament_article1.html
[^f16net-aim120]: F-16.net, "AIM-120 AMRAAM" (stations 1 and 9, 2 and 8, 3 and 7; one missile each), https://www.f-16.net/f-16_armament_article3.html
[^f16net-jdam]: F-16.net, "GBU-31 and GBU-38 JDAM" (stations 3 and 7 have been wired to carry a single JDAM), https://www.f-16.net/f-16_armament_article9.html
[^f16net-mk82]: F-16.net forum, "Mk 82 loadouts" (TER-9A on stations 3 and 7, two with 370 gal tanks on 4 and 6; TERs on 4 / 6; four Mk 84s), https://www.f-16.net/forum/viewtopic.php?p=123057
[^twz-sufa-816]: The War Zone, "Israeli F-16I Navigator Opens Up About Striking Iran" (Howard Altman, 24 July 2025), its lead picture, credit IAF: Sufa 816 armed in its shelter, https://www.twz.com/air/flying-and-fighting-in-the-israeli-air-forces-f-16i-sufa
[^twz-beast]: The War Zone, "Israeli F-35s First To Use 'Beast Mode' In Combat" (Thomas Newdick, 17 March 2025: the IAF's picture of the test F-35I with four external GBU-31s, an AIM-120 in a bay), https://www.twz.com/air/israeli-f-35s-first-to-use-beast-mode-in-combat
[^twz-jdam]: The War Zone, "Israeli F-16 Appears Carrying A Mysterious Precision Bomb" (Thomas Newdick, 6 March 2026: two "GBU-31 series" JDAMs under an F-16C/D Barak's wings, the IAF's post), https://www.twz.com/uncategorized/israeli-f-16-appears-with-mysterious-jdam-precision-bomb
[^f16net-python]: F-16.net forum, "Python on a LAU-129?" (the Python 5 needs a modified LAU-129), https://www.f-16.net/forum/viewtopic.php?p=111724
[^usaf-600]: USAF, "600 Gallon External Fuel Tank Assembly", solicitation FA8232-26-R-B014 (600 gal tanks on wing stations four and six), https://samsearch.co/gov-explore/federal/600-gallon-external-fuel-tank-assembly/FA8232-26-R-B014
[^l3h-bru57]: L3Harris, "BRU-57" sell sheet (weight 265 lbs; two stores of 500 or 1,000 lb), https://www.l3harris.com/sites/default/files/2026-09/l3harris-ae-sell-sheet-bru-57.pdf
[^ter-9a]: Marvin Engineering, "TER-9A" data sheet (weight 105 lb, three stations), https://marvineng.com/wp-content/uploads/sites/5/2018/01/TER-9A.pdf
[^bms-asym]: Falcon BMS forum, "Asymmetric loads - Air to Ground for F16" (quotes the F-16 flight manual, section 5: the maximum allowable asymmetric (rolling) moment for ground handling, taxi, takeoff, inflight and landing is 25,020 foot-pounds), https://forum.falcon-bms.com/post/167880
[^afm-f35]: Air & Space Forces Magazine, "F-35" (up to six AIM-120 internally; eight AIM-120 and two AIM-9 in all), https://www.airandspaceforces.com/weapons/f-35
[^rk-bru61]: War Thunder forum (BRU-61 about 147 kg; unofficial), https://forum.warthunder.com/t/saab-jas-39e-f-gripen-general-discussion/291381?page=52
[^aim-gs]: Wikipedia, "Instrument landing system", "ILS concept" (the glide slope "is normally transmitted to produce a
    centerline at an angle of 3 degrees above horizontal") and "Glide slope (G/S)" ("approximately 3° above horizontal");
    read 2026-11-28, <https://en.wikipedia.org/wiki/Instrument_landing_system>
[^key-aero]: Key.aero, "Knights of the Negev": the Advanced Training Center by Ovda (115 Squadron) with live-fire
    ranges, supersonic high-altitude airspace and low-flying areas, its ranges with SAM threats and ground targets;
    quoted by a search engine, the site refuses automated access (second-hand), https://www.key.aero/article/knights-negev
[^afi13-212-marks]: US Air Force, AFI 13-212 volume 2, "Range Construction and Maintenance", 7 August 2001, §1.7.1.2
    (strafe panels, figures 1.8–1.12) and §1.7.2.2 (bombing circles, figure 1.13),
    http://uxoinfo.com/uxofiles/enclosures/afi13-212v2.pdf
[^avon-hulk]: US Air Force photograph 150609-F-LM669-391, a strafe run on an A-4 hulk at the Avon Park range, public
    domain, https://commons.wikimedia.org/wiki/File:Strafe_run_150609-F-LM669-391.jpg
[^fw301-tow]: 301st Fighter Wing Instruction 13-212 (second-hand, from a search engine's quote): a truck-shaped target
    towed 150 to 200 ft behind the vehicle.
[^melrose-sled]: Air & Space Forces Magazine, "Air Commandos Get Moving Training Aid" (a remotely operated F250 pulls a
    sled target at the Melrose range), https://www.airandspaceforces.com/aircommandosgetmovingtrainingaid/
[^bf21]: Janes, "Wide range of SAMs simulated during exercise Blue Flag in Israel" (2021): the SA-2, SA-3, SA-6, SA-8
    and the Pantsir-S1 simulated by threat emitters; quoted by a search engine, paywalled (second-hand),
    https://www.janes.com/defence-news/wide-range-of-sams-simulated-during-exercise-blue-flag-in-israel/
[^dvids-barge]: D. S. Resch, U.S. Marine Corps, a target barge moved by tug near MCAS Cherry Point, 22 January 2024, DVIDS image 8217959 and
    its series, public domain: https://www.dvidshub.net/image/8217959
