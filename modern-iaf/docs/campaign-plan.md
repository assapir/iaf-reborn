# Modern IAF campaigns: the plan

**Terms:** ATO = air tasking order (the day's list of packages and flights); BDA = battle damage assessment (what a
strike did, seen afterwards); CAP = combat air patrol; DEAD = destruction of enemy air defences; IADS = integrated air
defence system; package = flights of different tasks working toward one goal at one time; push point = the point where
a package leaves its holding area and starts its run in, on time; SEAD = suppression of enemy air defences; TEL =
transporter-erector-launcher (a missile launcher vehicle); TOT = time over target; "inferred" = our own reasoning;
"open" = no source found, or not decided by the user; "proposal" = a new screen element or rule that waits for the
user's word.

5 December 2026. This document is a design only: it changes no code, downloads nothing and builds nothing. It holds the
user's decisions (§1), the Hebrew terms (§2), what Epic Fury was (§3), how other dynamic campaigns work (§4), campaigns
as data (§5), the war state and how a day runs (§6–§8), where the code goes and what is missing (§9), the map problem
(§10), the screens (§11), the near-future real-time campaign (§12), the phases (§13) and the open questions (§14).
Discussion is not decision: what the user did not decide is in §14, with a recommendation.

## 1. The user's decisions (5 December 2026)

His words in quotes.

1. **Design first:** "Don't impl anything yet, but let's start to design/plan what dynamic campaign we will have and
   how it will work".
2. **Time model:** "Let's start with 1, maybe evolve into 2". Option 1 is day by day: each campaign day builds an ATO
   from the war state, the player flies one flight, the other packages are resolved by numbers, and the packages near
   his flight fly live. Option 2 is a real-time war in the style of Falcon 4.
3. **Which campaign gets which model:** "for now let's agree epic fury will be day by day, next campaign (futuristic,
   need to find a background story) will be full blown dynamic". So Epic Fury is designed in full here as a day-by-day
   campaign (§5–§11). The near-future campaign is a real-time war; §12 gives its direction only. Its story is open
   (§14).
4. **Role:** flight lead. The campaign plans the ATO; the player picks the flight to lead (a four-ship) and its loadout.
5. **First theatre:** Epic Fury (Iran). Decided 12 November 2026 as the first campaign, with packages of several
   flights working together.
6. **Losses are lasting:** lost jets, pilots and wingmen stay lost; the enemy repairs and moves; the campaign can be
   lost.
7. **Several campaigns:** "Need to support few more campaigns". Known: Epic Fury (Iran, day by day), the near-future
   one (real time, story open), Syria 2025, maybe Gaza. A campaign is data (§5).
8. **The Campaign screen:** "Also design the screen and get my approval on the screen after you click 'campaign'"
   (§11; the mock pictures are on the review page, not in this document).
9. **Hebrew terms:** "Make sure we use, in Hebrew, the iaf terms for things" (§2).

Earlier decisions this plan keeps (ai-plan.md §1; the AI decisions of 19 November 2026):
- Epic Fury has no Iranian manned jets. Its air threats are one-way attack drones of the Shahed-136 class; the rest is
  ground air defence (S-300PMU-2, Tor-M1, ZSU-23-4). Enemy jets stay in the game for other campaigns.
- The player's flight is a four-ship in two elements; there is no fixed cap on the AI. The size target is the player's
  four-ship plus two or three other flights and the enemy, measured on the Iris Xe
  ([ai-plan.md](ai-plan.md) §8, row K12).
- Wingmen have one fixed skill. The enemy has three skill levels, set on the Pilot screen.
- Callsigns are Kidon N-M (כידון N-M).

## 2. The Hebrew terms

The rule (the user, 5 December 2026): every Hebrew term is the term the IAF uses. The order of search: our terms file
(`modern-iaf/manuals/text/he/terms.yaml`), the game's Hebrew strings (`modern-iaf/menu/strings_he.json`), then the
IAF's own publications and the Israeli press. Where none was found the term is **open** and no Hebrew word is coined:
the screens in §11 word around it with sourced terms until the user picks one. One thing has one term in this whole
plan.

| English | Hebrew | source |
|---|---|---|
| campaign | מערכה | the game: the Missions screen's card (`sec_campaign`) |
| sortie | גיחה | terms.yaml (field); the press on the Iran war: "הגיחות מול הטילים הבליסטיים"[^walla-sorties] |
| flight (a formation) | מבנה | terms.yaml (game) |
| four-ship | רביעייה | the game: Scramble's Flight row (`fc_flight_4`) |
| pair (an element) | זוג | the game (`fc_flight_2`); radio-terms research[^radio-terms] |
| flight lead | מוביל | the game: the formation lessons |
| strike (a task) | תקיפה | the game (`task_strike`) |
| escort | ליווי | the game (`task_escort`) |
| CAP | סיור קרב אווירי | the game (`task_cap`) |
| tanker | מטוס תדלוק | terms.yaml (field) |
| air refuelling | תדלוק אווירי | terms.yaml (field) |
| AWACS | AWACS (ה-AWACS); the jet itself עיטם | the game's strings and the notebook |
| briefing / debrief | תדריך / תחקיר | the game |
| SAM site | סוללת טילים | the game: the threat lessons |
| air defence (the enemy's) | נ"מ | the press: "חומקים מאש נ"מ"[^n12-telnof] |
| BDA | הערכת נזק | the press on the 2025 strikes ("הערכת נזק סופית"), second-hand from a search engine's quote[^kan-bda] |
| strike wave | גל תקיפות | the IDF Spokesperson's headlines, second-hand from a search engine's quote[^inn-wave] |
| campaign day | יום (יום 4) | plain Hebrew; the IAF's own term is open |
| launcher (a ballistic missile's) | משגר | plain Hebrew; the IAF's own term is open |
| aircrew | צוותי אוויר | the press: "צוותי האוויר"[^n12-telnof] |
| day by day / real time (a campaign's type) | יום אחר יום / זמן אמת | plain Hebrew |
| missing (a crew) | נעדרים | plain Hebrew |
| home front | עורף | plain Hebrew |
| drop tank | בידון | terms.yaml (game) |
| TOT | זמ"מ | the user, 6 Dec 2026: "ToT is Time over Target? then זמ"מ is the hebrew term" |
| ATO | open | the IAF magazine calls an operation order "פקודת מבצע" (פ"מ), second-hand from a search engine's quote of iaf.org.il (the site refuses automated reading)[^iaf-sead]; that is an order for one operation, not the daily list, so the ATO's term stays open |
| package | open | not found: searched iaf.org.il and the press, 5 December 2026; "חבילה עוברת" is an operation's name, not the term[^kipa-package] |
| SEAD | דיכוי נ"מ | the IAF magazine (on 1973 and on Kosovo 1999), second-hand from a search engine's quote[^iaf-sead]; an encyclopedia has "דיכוי הגנה אווירית"[^hamichlol-sead] |
| push point | open | not found: searched iaf.org.il and the press, 5 December 2026 |
| Epic Fury | שאגת הארי (Israel's name for the operation) | IDF Spokesperson's Unit[^idf-rl] |

## 3. What Epic Fury was

**Names.** Epic Fury is the US name of the war on Iran that the US and Israel began on 28 February 2026[^centcom-29];
Israel's name for its part is Roaring Lion (שאגת הארי)[^idf-rl][^jns-launchers]. The user calls the campaign Epic Fury.

**Dates.** The first Israeli wave struck on Saturday, 28 February 2026[^bd-200][^jns-launchers]. The IAF said it had
"cleared the way to Tehran" within 24 hours[^jns-700]. A two-week ceasefire was agreed on 8 April 2026[^mil-ceasefire];
the war lasted about 40 days (inferred from the two dates).

**The first day.** About 200 Israeli warplanes struck about 500 objectives at once, in the IDF's words "the largest
military flyover in the history of the Israeli Air Force"; the targets included air-defence systems near Kermanshah
(one named as "SA-65") and sites in Tabriz, and launchers and launch sites "particularly in western Iran"[^bd-200].

**The target sets.** From the IDF's figures and the press:
- Air defences first: by 2 March "more than 200 air defense systems" were targeted[^jns-700]. A figure of 85 % of
  Iran's SAM systems destroyed by day 20 is second-hand from a search engine's quote (open).
- Ballistic-missile launchers, the campaign's main hunt: more than 150 by 2 March[^jns-700], about 300 by 3 March
  ([threats.md](threats.md) §4). Launch sites "surrounded by air-defense batteries"; armed drones loitered over them
  in pairs and struck launchers standing upright[^jns-hunt].
- Command: IRGC headquarters, air force command centres, intelligence and internal-security headquarters; about 20
  sites of the defence establishment[^jns-700].
- Airbases: an F-15 strike on Mehrabad Airport on 7 March 2026 (a photo caption)[^jns-totals]; parked aircraft and
  shelters at Isfahan, Tabriz and Hamadan ([threats.md](threats.md) §4).
- Underground nuclear-linked sites (US reporting; whether the first US targets held nuclear sites differs between
  reports)[^centcom-29].

**The war's size.** The IDF's totals by the ceasefire: more than 10,800 strikes, more than 18,000 munitions, "1,000+
strike sorties" and "8,500+" operational sorties to Iran, against "6,700+ components & 4,000 targets"[^jns-totals].
Other counts in the press differ (for example 5,700 combat sorties over Iran); the sources count different things, so
this plan quotes them and does not reconcile them.

**Who flew what.**
- From Tel Nof, an F-15 flew three or four sorties a day, 1,500 km from home, with air refuelling "in close
  co-operation with the US"[^n12-telnof]. A fighter pilot gave flights of 1,800 to 2,000 km[^walla-sorties].
- Israel's tankers refuelled the fighters on the way to Iran (IDF footage)[^jdn-tanker]. A US KC-135 was lost in
  western Iraq on 12 March 2026, in "friendly airspace" (CENTCOM, second-hand from a search engine's quote; open).
- An F-35I claimed the type's first combat kill of a manned aircraft on 4 March 2026[^janes35]. The user's decision of
  19 November 2026 (no Iranian manned jets in Epic Fury) stands; §14 asks whether it should change.
- Armed Hermes drones hunted launchers from Palmachim[^jns-hunt].
- Iran sent drones at Israel: the IDF counted more than 50 intercepted by 2 March[^jns-700].

**Open:** the routes (over Syria, Iraq or elsewhere) and the tanker tracks; the size of each package and how many
packages a day (a figure of 100–150 jets per later package is second-hand from a search engine's quote); the IAF's
losses in 2026; which squadrons flew which target sets. The June 2025 war (Rising Lion) is better documented: packages
of 20–70 fighters built around the F-35I, which other manned jets followed into Iran, and no manned aircraft lost[^fpri];
that is 2025, not 2026, and is used here only where marked.

**What the campaign takes from this (inferred):** the order of the war (air defences first, then launchers, command and
production), launchers that move and fire at Israel every day until found, drones toward Israel that CAP flights
intercept, the long transit with tankers, and a war of about 40 days.

## 4. How other dynamic campaigns work

**Falcon 4.0 and Falcon BMS.** Falcon 4's campaign has no scripted missions: "missions and the rest of the game world
develop as the game progresses", and the player plans flights and packages in the briefing[^w-falcon]. The campaign
file holds objectives (with priorities 1–100, linked so ground units can move between them) and units; the theatre's
database holds their technical details[^pmc-falcon]. The ATO's priorities decide which sorties a squadron gets[^bms-ato].
Units far from the player run "aggregated" as numbers; inside the player's "bubble" they are "deaggregated" into full
simulation, so the whole theatre runs without the cost of simulating everything (BMS forum, second-hand: community
posts disagree on the ranges)[^bms-bubble]. The war runs in real time, ground war included[^csim-falcon].

**DCS Liberation and DCS Retribution.** Liberation is "a turn based single-player or co-op dynamic campaign", "an
external program that generates full and complex DCS missions and manage a persistent combat environment"[^gh-lib].
Retribution is a fork of it (2022) with more mission types[^gh-ret]. A package is "a group of one or more flights all
working toward the same goal"; all the packages of a turn form the side's ATO; each package has a TOT, and take-off
times are worked back from it; escorts, SEAD and TARCAP join on hold, join and split points[^lib-plan]. The player
picks a flight of a package to fly. After the flight the program reads the mission's result file (state.json) and moves
the campaign on a turn[^lib-first]; its own state stays the authority between missions, and a generated mission is not
reused once the campaign has moved on[^lib-search].

**What we take, and why:**

| from | we take | why |
|---|---|---|
| Liberation | the turn (our day), the ATO of packages with TOT and joins, the player picking a flight of a package, the result read back after the flight | the user's option 1 is this model; it fits one flight per day |
| Liberation | the campaign's state as the authority; the flight's mission made fresh from it each time | a flight cannot change the war except through its result |
| Falcon | the bubble: full simulation near the player, numbers elsewhere | the Iris Xe holds a few AI flights live (K12), not a war |
| Falcon | objectives with priorities and links; squadrons whose sorties follow the ATO's priorities | the planner needs both to pick targets and flights |
| Falcon | the real-time clock and moving units between numbers and simulation mid-flight | only for the near-future campaign (§12) |
| neither | Liberation's external program that edits another game's files; Falcon's ground war (FLOT) | our engine is ours, so the campaign lives inside it; Epic Fury has no front line |

## 5. Campaigns as data

A campaign is one authored record; adding a campaign is adding data, not code (the user, 5 December 2026). The same
core runs every campaign; the record's `type` picks day by day or real time.

**The record** (proposal): `modern-iaf/data/campaigns/<id>.json`, compiled by a new stamped `iaf-sim` step (§9).

| field | meaning |
|---|---|
| `id`, `title` `{"en", "he"}`, `theatre` `{"en", "he"}` | the card's title and theatre line |
| `type` | `day` or `realtime` |
| `terrain` | the theatre(s) it flies in (§10): one or more terrain ids |
| `start` | the war's first day (date, time zone) |
| `days` | the last day before the war ends by itself (Epic Fury: 40, inferred from the ceasefire) |
| `sides` | blue and red: who they are, their bases |
| `blue` | squadrons (base, jet type, jets, pilots), tankers, AWACS, drones, the weapons stock per base |
| `red` | sites (kind, place, network), targets (kind, place, value, hardness, set), launchers and their hides, stocks, repair and move rules |
| `goals` | the win and loss rules (§8), each a target set and a share or a count |
| `daily` | what the enemy does each day (drone and missile salvoes at Israel, repair, moves) |
| `rules` | the numbers the resolver uses (§7.2), each with its source or "inferred" |
| `sources`, `notes`, `footnotes` | as every data file ([data-formats.md](data-formats.md) §1) |

**The known campaigns.** Each card on the Campaign screen comes from one record; a campaign whose record has no
content yet shows the existing "Coming later" card.

| campaign | type | theatre | state |
|---|---|---|---|
| Epic Fury (שאגת הארי) | day by day | Iran | designed here |
| the near-future campaign | real time | open | direction in §12; story open |
| Syria 2025 | open (day by day recommended, §14) | Syria, inside today's terrain box | not started |
| Gaza | open | Gaza, inside today's terrain box | "maybe" (the user); not started |

**Several campaigns in progress.** The saved war is one row per pilot and campaign (§9.2), so a pilot can have Epic
Fury on day 12 and Syria 2025 on day 3 at once, and each card shows its own state. A second start of the same campaign
asks first and replaces it (proposal; §14).

## 6. The war state

Everything below is the campaign's saved state: authored once in the record, then changed only by the core (§9).

| entity | what it holds |
|---|---|
| **targets** | id, kind (launcher, launch site, SAM site part, radar, command post, airbase, shelter, production, nuclear-linked), place, the set it belongs to, value (the planner's priority), hardness (the weapons that can kill it), state (intact, damaged, destroyed), repair time left, what is known of it (§6.1) |
| **sites** | the air-defence sites of the existing AI (`crates/iaf-ai/src/site.rs`, `net.rs`): kind, parts, place, network, missiles left, skill; whether they emit; where they can move (the roads, [ai-plan.md](ai-plan.md) K5) |
| **launchers** | ballistic-missile TELs: hide, launch points, missiles, readiness; they move each night and fire at Israel by day (inferred from §3) |
| **bases** | ours (Ramon, Hatzerim, Nevatim, Tel Nof, Ramat David, Palmachim for drones) and theirs (Iranian airbases as targets) |
| **jets** | each of ours by tail number: squadron, base, state (ready, in maintenance, damaged, lost), sorties flown today |
| **pilots** | each by name: squadron, state (ready, resting, wounded, missing, captured, killed), sorties; the player is one of them |
| **stocks** | per base: each weapon record by count (GBU-31, SPICE 1000 …), fuel; tankers ready; the enemy's interceptors and ballistic missiles |
| **intel** | per enemy target: known or not, the last place seen, when, and how sure; the BDA of each strike |
| **the day** | the day number, the weather, the ATO, the events so far |
| **score** | the goals' progress; the home front's damage from what Iran landed on Israel |

### 6.1 Intel and BDA

- A target is struck only if it is known. A mobile one (a launcher, a Tor) is known at its last place seen, and that
  knowledge ages: after a night it may have moved (inferred: the record's move rule).
- A strike's result is not known at once: the day after, BDA reports it destroyed, damaged or unknown (inferred: a
  reconnaissance chance per target kind). A target thought destroyed may come back on the ATO. Our own flight's result
  is known at the debrief from its recording, as far as the player saw it.

## 7. How a day runs

A day is a window of 24 hours of campaign time. Every step below is a function of the state and the clock, with
events in and events out (§12 reuses them in real time).

1. **The enemy's night** (resolved by numbers): repair work moves on; mobile launchers and sites move under the
   record's rules; the stocks resupply from production sites still standing; intel ages.
2. **The ATO** (§7.1): the planner builds the day's packages from the state.
3. **The player picks** a flight of a package and its loadout (§11). The pick is refused where it is made when the
   flight cannot fly it: a jet not ready, a store not in stock (one rule in Rust that the screen and the flight call,
   as the load rule does today).
4. **Before the flight** (§7.2): every package whose TOT is before the player's take-off is resolved by numbers, in
   time order, so the player flies into a world those packages changed.
5. **The flight** (§7.3): the player's package flies; packages whose route or time crosses it fly live as AI flights.
6. **After the flight**: its results are written back (§7.4); every package still left is resolved by numbers.
7. **The enemy's day**: the launchers still standing fire at Israel and the drones fly; our CAP packages intercept what
   they can (by numbers, or live when the player flew that CAP); the home-front damage grows.
8. **The day's results** (§11): what each package did, BDA, losses, the goals' progress. Then the next day, or the end
   (§8).

### 7.1 The ATO planner

- **Targets by priority.** Each target's value comes from its set and the day: air defences first while they stand,
  then launchers (higher each day they keep firing), command, airbases and production (inferred from the order of §3).
  Only known targets are planned.
- **Packages.** A package is built around its strike flights; the planner adds what its route needs: a suppression
  flight against the sites in reach of the route (strike flights against those sites: the IAF has no sourced
  anti-radiation missile, [research/anti-radiation.md](research/anti-radiation.md)), escort if drones or threats need
  it, a tanker slot, the AWACS's orbit. Flights are four-ships or pairs.
- **Package roles in Epic Fury** (proposal): strike, suppression of air defences, launcher hunt (armed reconnaissance
  in a kill box), CAP over Israel against drones, tanker, AWACS. Each maps to a flight task (§9.3).
- **Squadrons and jets.** Each flight takes a squadron's ready jets and rested pilots; the jet type fits the task and
  the weapon (the F-35I leads into defended areas, inferred from 2025[^fpri]); the stocks limit the loads.
- **Timing.** Each package has a TOT; take-off, the tanker and the push point are worked back from it (Liberation's
  rule[^lib-plan]).
- **Size.** A campaign package stands for a strike wave of the real war; the planner plans a few packages a day (6–12,
  inferred), not hundreds of jets: only the player's package and those near it fly live (§7.3).

### 7.2 The numeric resolver

The resolver gives a package's result without flying it. Its rules are numbers in the campaign record, each one
sourced or marked "inferred"; it draws from a random generator seeded by the campaign and the day, so a day resolves
the same way when loaded again.

- **The route's exposure:** each leg through a live site's reach, from the site's record (its range and height band,
  and whether it emits), by the time spent inside.
- **Losses:** for each jet, a chance per exposure, lowered by the suppression flown before it, by the jet's
  self-protection and stealth (the F-35I), and raised by the site's skill (inferred; the 2025 war lost no manned
  aircraft[^fpri], so the starting chances are low).
- **Hits:** for each weapon released, a chance to destroy or damage its target by the weapon's guidance and the
  target's hardness (inferred; the stores' records give guidance and weight). A mobile target that moved is a miss.
- **The sites' answer:** a site that fired spends missiles; a site that emitted is located for tomorrow's ATO.
- **Drones and missiles at Israel:** a share intercepted by the CAP and the ground defences (open: our sources give
  counts intercepted, not shares), the rest land as home-front damage.

### 7.3 The live bubble

- The player's package flies live: his four-ship and the package's other flights, up to the size the Iris Xe holds
  (K12 measured 7 AI jets with sites, drones and a convoy inside a 60 fps frame after its fixes). A bigger package flies
  its other flights by numbers (inferred).
- Another package flies live when its route comes within a set distance of the player's planned route within a set
  time of his (proposal: 150 km and 15 minutes, inferred from the AWACS picture's reach).
- The sites, launchers and targets near the planned route are placed live in the state the war left them.
- Inside the bubble nothing is rolled: what happens in the flight is what happened.

### 7.4 Results written back

- From the flight's recording: each enemy unit's fate by its campaign id (destroyed, damaged, untouched), our jets'
  fates (landed, lost and why, ejected), the stores spent, the fuel. Today's combat record counts the player's kills by
  type; the campaign needs every unit by id, from every side, including the AI flights' work ([storage.md](storage.md)
  §5; gap in §9.4).
- A jet that ejected or was shot down: the pilot is missing; the next day's intel says rescued, captured or killed
  (inferred; rescue is not modelled).
- A flight that ended early (the player quit) counts as its jets returning to base with what they did so far
  (proposal; §14).

## 8. Winning and losing

Each campaign's record holds its goals. For Epic Fury (proposal; the numbers are inferred and tuned in play):

- **Won:** by the last day (day 40), the air defences broken (a share of the sites destroyed), the launchers cut to a
  share of their start, and the command and production sets struck. The day's results say how close each goal is.
- **Lost** when any of these happens:
  - the home front takes more damage than the record's limit;
  - the IAF loses more jets or crews than the record's limit;
  - the last day comes with the goals unmet.
- **The player's own loss:** if his pilot is lost, the campaign goes on with him as another pilot of the squadron
  (proposal; §14), and his pilot log keeps the loss.

## 9. Where the code goes

### 9.1 The core: Rust

Game logic is in Rust; Godot wires and draws.

- **A new crate**, iaf-campaign (inferred name; a module of `crates/iaf-ai` is the alternative). Pure Rust, no Godot,
  tested headless as `crates/iaf-ai` is. Its parts:
  - the record's reader;
  - the state;
  - the planner (§7.1) and the resolver (§7.2);
  - the bubble's pick (§7.3);
  - the package-to-mission writer (§9.3) and the results reader (§7.4);
  - the enemy's turn and the goals.
- **Time, not days, at the core.** The state carries a clock in seconds; every change is an event with a time. The day
  is the planner's cadence in a day-by-day campaign, not a field the core is built around. This is what lets the
  real-time campaign reuse the same state, planner and resolver (§12).
- **The resolver reads the existing records:** the sites' ranges from `crates/iaf-ai/src/site.rs` and the threat
  records ([threat-records.md](threat-records.md)), the weapons from `modern-iaf/data/db/weapons`, the jets from the
  aircraft definitions.
- **The compiler step:** a stamped `iaf-sim campaigns` step compiles `modern-iaf/data/campaigns/<id>.json` into
  `assets/converted/modern-iaf/campaigns/`, registered in the stamps as the other sim steps are.

### 9.2 Saving: the pilot log database

- A new table in `user://modern-iaf.sqlite`, owned by `crates/iaf-tools/src/pilot_log.rs` with a migration as each
  version so far ([storage.md](storage.md) §5): `campaigns` (pilot, campaign id, the record's version, status: in
  progress, won or lost; the day; the state as JSON text; updated). One row per pilot and campaign, so several
  campaigns run at once.
- The state is saved after each step of §7 in one transaction, so a crash loses at most one step.
- Each campaign sortie stays a row of `sorties` with its debrief and combat record; it also names its campaign and day
  (a new column, inferred).

### 9.3 The GDScript side, and a package as a flyable mission

- A gdext class (IafCampaign, inferred name) in `crates/iaf-godot` answers the screens: the campaigns and their states,
  the day's ATO, a flight's briefing data, the refusal line for a pick, the day's results. The screens draw what it
  answers.
- **A package becomes a mission** in today's readable format ([data-formats.md](data-formats.md) §5), written by the
  core and compiled in-process with the same compiler (`sim.rs compile_mission`) into the player's own folder, not
  `assets/`: it is a record of the game, not built data, so no stamp. It holds:
  - `start`: the player's four-ship at its squadron's base;
  - `flights`: the package's other flights (Kidon 2…4) with task, start and route;
  - `route` with the target steerpoint;
  - `targets` and the sites: the state's units near the route;
  - `tanker`: the package's tanker track;
  - `loadout`: the pick;
  - `time` and `weather`: the day's.
- **The existing pattern:** Scramble already makes a flight at run time from a base mission and places the enemy
  through the dev hooks (`flight/fly.gd prepare_free`, [front-end.md](front-end.md) §2.1), with an air start. The
  campaign either follows it or uses the compile above; the compile is the cleaner one (the briefing, the debrief and
  the scorer read the mission file as for any mission; inferred).
- The briefing, the Loadout screen and the debrief are the existing screens, fed by the generated mission.

### 9.4 What is missing (listed, not planned as built)

From the status rows of the AI plan, the avionics plan and the research pages:

1. **The package lead** ([ai-plan.md](ai-plan.md) K1, Planned): timing, push, roles and abort across flights.
2. **Placing the enemy from a mission:** the sites, the network, the drones, the convoys and the enemy flights are
   reached through dev hooks and the training ranges only ("Just isn't reachable by mission yet", K5–K7, K14). A
   mission field for them is missing; the range format (`modern-iaf/data/ranges`) is the closest.
3. **Flight tasks:** a flight's task is one of training, CAP, strike or escort (`flights.rs` `TASKS`). Missing:
   - suppression of air defences;
   - the launcher hunt in a kill box;
   - the tanker as a task;
   - the AWACS orbit as a task;
   - CAP against drones over Israel.
4. **Launchers:** no ballistic-missile TEL record, model or behaviour (hide, set-up, launch, move); no launch site.
5. **Hardened and underground targets:** shelters and bunkers with a hardness, and which weapons kill them.
6. **Every unit's fate by id** in the recording, for every side and for the AI flights (§7.4).
7. **A mission's air start:** a mission starts at parking or on a runway; Scramble has an air start, missions do not.
8. **The terrain beyond the box** (§10.4; recommended: extra trees in today's frame); the Iranian bases, targets and
   roads as data.
9. **Stand-off weapons of the war** without a record: Rampage, Air LORA, ROCKS (2025's list[^fpri]); SPICE 1000 / 2000,
   Delilah, GBU-31 / 38 / 39 have records.
10. **The F-15I as the player's jet** (listed as coming later); as an AI jet it flies the 6-DoF today.
11. **Rescue of a downed crew:** not modelled.
12. **The record of the debrief:** a campaign flight's goals and the day's results on the debrief.

## 10. The map problem

Today's theatre is a box in UTM 36N, about 33.1–36.8° E and 29.4–34.0° N, 347 × 511 km
([terrain.md](terrain.md) §2). Tehran and Natanz are about 1,600 km from Nevatim, Tabriz 1,283 km and Kermanshah
1,180 km (geodesic, PROJ's `geod`, 5 December 2026); the press gives 1,500 km and flights of 1,800–2,000
km[^n12-telnof][^walla-sorties]. The user asked of the push-point option (5 December 2026): "How would you fly if the
middle is missing?", and then for the full cost of every option, a whole-route option (D) included.

### 10.1 The frame

The world's frame is UTM zone 36N (central meridian 33° E): engine X and Y are the easting and northing
(`crates/iaf-avionics/src/frame.rs` `utm36n`; about 20 source files use it). The sim's headings are grid headings: over
Israel the grid is turned by about 1° from true north, and the airbases' runway headings are converted for it
(`sim_bases.rs`). Measured with PROJ 9.9 (`proj -V`, `geod`) on 5 December 2026:

| place | UTM 36N: scale, grid north off true | UTM 38N | UTM 39N | Lambert conic 30.5° / 36.5° N, 43° E |
|---|---|---|---|---|
| Nevatim | 1.0001, 1.0° | 1.0108, −5.2° | 1.0287, −8.4° | 0.9994, −4.4° |
| east Jordan (39° E, 32.5° N) | 1.0035, 3.2° | 1.0035, −3.2° | 1.0154, −6.5° | 0.9988, −2.2° |
| over Iraq (43° E, 33° N) | 1.0104, 5.5° | 1.0000, −1.1° | 1.0065, −4.4° | 0.9987, 0.0° |
| Kermanshah | 1.0205, 8.0° | 1.0000, 1.2° | 1.0012, −2.2° | 0.9987, 2.2° |
| Arak | 1.0275, 9.3° | 1.0015, 2.4° | 0.9999, −1.0° | 0.9987, 3.4° |
| Natanz | 1.0375, 10.7° | 1.0044, 3.7° | 0.9997, 0.4° | 0.9986, 4.8° |
| Tehran | 1.0343, 11.0° | 1.0037, 3.7° | 0.9996, 0.2° | 0.9994, 4.6° |
| Isfahan | 1.0382, 10.3° | 1.0044, 3.6° | 0.9996, 0.4° | 0.9987, 4.8° |
| Tabriz | 1.0164, 8.3° | 0.9998, 0.8° | 1.0017, −2.9° | 1.0019, 1.8° |

Over a whole route the scale averages out: Nevatim to Natanz is 1,594 km on the ground and 1,616 km on the UTM 36N
grid (+1.4 %), to Kermanshah 1,180 and 1,189 km (+0.8 %). The grid's turn from true north is exact and known at every
point, so the instruments can show the true heading (grid heading plus the turn; inferred: one function of the
position, as the runways use now). The scale cannot be corrected that way: the flight model, the sensors and the
weapons all move in grid metres.

The sim's own `utm36n` / `utm36n_geo` (a Krüger series, under 1 mm inside the zone by its comment) is open that far
from the meridian; A and E rely on it matching the grid GDAL builds the terrain in, a test in their tiered-areas job.

The world is flat: there is no Earth curvature in any option (the clouds' comment in
`shared/terrain/clouds_march.glsl`); the view reaches 200 km (`terrain.gd` `view_range`).

### 10.2 How the sizes are worked out

Measured on 5 December 2026, by bucket listings and by reading the files' headers with HTTP range requests (no pixel
data downloaded):

- **Tile sizes:** the WorldCover Sentinel-2 composite (1° tiles, 10 m)[^aws-wc], Copernicus GLO-30 and GLO-90 (1°
  tiles)[^aws-dem], every cell from 29° to 39° N and 33° to 53° E. Over 30–39° N × 36–53° E a WorldCover tile is 544–732 MB, a GLO-30
  tile up to 51 MB and a GLO-90 tile up to 5.7 MB (coast tiles are smaller).
- **The overviews' share of a file** (from the tile headers of N32E043, N33E050, N34E046 and N35E051; within 1 % of
  each other): WorldCover's 20 m overview 23.5 %, 40 m 6.9 %, 80 m 1.95 % of the file. GLO-30's 60 m overview 19 %,
  120 m 4.9 %. A coarse area is read from these overviews by range requests, as the edge tiles of today's theatre
  are (terrain.md §1), so its download is that share of the tile.
- **The GLO-30 gap:** the public GLO-30 bucket has no tile for N38E045, N38E046, N38E048 and N38E049 (north-west Iran
  by Armenia and Azerbaijan, and the Caspian shore); GLO-90 has all four[^aws-dem]. Tabriz is in N38E046. The pipeline
  takes a missing tile for open sea (terrain.md §4), so it would build Tabriz flat at 0 m: every option that covers it
  needs a GLO-90 fallback (a small job).
- **Output per 1° cell** (about 10,300 km² at 33° N), from today's built `israel` theatre (5 December 2026): the 32 m
  colour level averages 220 KB per 32.8 km node, the 64 m heights 0.88 MB per 65.5 km node. So a cell at 32 m colour
  and 64 m heights is about 5.6 MB with its coarser levels; at 64 m colour 3.5 MB; at 128 m colour 3.1 MB (the
  heights dominate; inferred from the per-node sizes).
- **OpenStreetMap** for the target areas' roads: Iran 220 MB, Iraq 88 MB (Geofabrik's list)[^geofabrik].
- **Times** (inferred from terrain.md §7): downloads 2.2–3.5 min per GB (4.6 MB/s per transfer, three at once);
  colour processing about 0.6 min per cell at 32 m and about 0.15 min at 64–128 m; heights about 6 s per tile. The
  build machine is taken as the laptop's time + 20 % (inferred). It has no GDAL installed, so installing it there is
  part of the build job.
- **Coarse colour sources considered:** WorldCover's own 40 m and 80 m overviews (CC BY 4.0, the source the terrain
  already credits; chosen); EOX's Sentinel-2 cloudless, not used: its licence needs a commercial agreement for
  commercial use and forbids sub-licensing[^eox]. **Coarse heights:** GLO-30's own 60 m overview (chosen: the same
  file and licence), or GLO-90 (the Copernicus DEM licence, as GLO-30's; terrain.md §5) where GLO-30 has no tile.

### 10.3 The areas

The cells by their south-west corner (I = today's theatre, untouched; T = full detail, as today outside Israel: 32 m
colour, heights from the whole GLO-30 tiles; w = Iran at the coarse detail; m = the middle at the coarse detail):

```text
      33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52  °E
38°N   .  .  .  .  .  .  .  .  .  .  .  w  T  T  w  w  w  w  w  w
37°N   .  .  .  .  .  .  .  .  .  .  .  w  T  T  w  w  w  w  w  w
36°N   .  .  .  .  .  .  .  .  .  .  .  w  w  w  w  w  w  w  w  w
35°N   .  .  .  m  m  m  m  m  m  m  m  w  w  w  w  w  w  T  T  w
34°N   I  I  I  I  m  m  m  m  m  m  m  w  w  T  T  T  T  T  T  w
33°N   I  I  I  I  m  m  m  m  m  m  m  w  w  T  T  T  T  T  T  w
32°N   I  I  I  I  m  m  m  m  m  m  m  w  w  w  w  w  w  T  T  w
31°N   I  I  I  I  m  m  m  m  m  m  m  w  w  w  w  w  w  w  w  w
30°N   I  I  I  I  m  m  m  m  m  m  m  .  .  .  .  .  .  .  .  .
```

- **T, the target areas (20 cells):** Tehran, Qom and Fordow (50–52° E × 34–36° N); Natanz, Kashan and Isfahan
  (50–52° E × 32–34° N); the west, Kermanshah, Hamadan, Khorramabad and Arak (46–50° E × 33–35° N); Tabriz (45–47° E
  × 37–39° N). The named targets of §3 are all inside. The routes and tanker tracks are open (§3), so the middle is a
  wide band: 37–44° E × 30–36° N (42 cells, Jordan, Syria's south and Iraq's west), and the rest of Iran's box
  44–53° E × 31–39° N (52 cells).
- **A** covers the route band 37–45° E × 31–35° N and Iran 45–53° E × 31–39° N, all at T's detail (96 cells). Built
  as one rectangle, as the pipeline takes its box today, it would hold every land cell of 37–53° E × 29–39° N
  (158 cells).
- **B** and **C** cover Iran's box 44–53° E × 31–39° N at T's detail (72 cells).
- **D** and **E** cover the map above: T at full detail, m and w coarse. Today's theatre ends at 36.7–36.8° E
  (`proj -I` of its box), so the cells marked I at 36° E are only partly covered: D and E also cover the 36° E column
  (30–36° N) coarse, under today's theatre where they overlap, so there is no gap and the view across has ground.

### 10.4 The options

Download sizes are measured (§10.2); the output, times and frame figures inferred unless marked. "Coarse" is 64 m
colour; the figure in brackets is 128 m colour.

| | **A. One frame, extended** | **B. Start at the push point** | **C. Hybrid** | **D. Whole route, tiered, the frame switched** | **E. Whole route, tiered, one frame** |
|---|---|---|---|---|---|
| what | today's theatre's box widened over the route and Iran, one UTM 36N frame, full detail | a second theatre over Iran in UTM 39N; the flight starts in the air at the push point | today's theatre for take-off and landing, B's for the fight, a cut between | today's theatre; one eastern theatre (UTM 38N) with the target areas at full detail and the rest coarse; the world's frame switches once each way, over the Jordan–Syria desert at about 38.5° E | D's areas as extra trees in today's UTM 36N frame, beside today's theatre: no switch; the instruments show true heading |
| colour | 14.3 GB (40 m colour: 4.2 GB) | 10.6 GB (3.1 GB) | as B | T 2.9 GB, coarse 4.4 GB (1.2 GB) | as D |
| heights | GLO-30 3.4 GB | GLO-30 2.5 GB | as B | T 0.7 GB, coarse 0.7 GB (60 m overview), GLO-90 0.02 GB | as D |
| OSM | 0.3 GB | 0.3 GB | as B | Iran 0.2 GB | as D |
| **download** | **18.1 GB** (8.0 GB); as one rectangle about 30 GB | **13.5 GB** (6.0 GB) | **13.5 GB** (6.0 GB) | **9.0 GB** (5.8 GB) | **9.0 GB** (5.8 GB) |
| output on disk | 0.54 GB, and today's theatre (4.7 GB) rebuilt in place | 0.40 GB | 0.40 GB | 0.46 GB | 0.46 GB |
| build, laptop | about 3–3.5 h: download 40–65 min, the new cells 70 min, today's theatre again 1 h 25 min (the box is in its stamp); on the build machine Israel's sources (26 GB: the Survey sheets, the 10 m tiles, the DEM) must be copied there first | about 1.5 h | as B | about 1–1.2 h | as D |
| build, build machine | +20 %, after GDAL is installed there | as left | as B | as left | as D |
| scale at the targets | 1.016–1.038; the route +0.8 to +1.4 % | 0.9996–1.0017 | as B; the legs at home exact | 0.9998–1.0044 (UTM 38N); with a second switch to UTM 39N at 48° E, 0.9996–1.0001 | as A: 1.016–1.038, the route +1.4 % |
| heading | grid north 8–11° off true over Iran; true in the instruments after the heading job | 0.2–2.9° off; small | as B | 0.8–3.7° off; small | as A, true in the instruments |
| the flight | the whole sortie, at full detail everywhere: about 1 h 45 min each way, 27 min at the top time compression of × 4 ([../../docs/views.md](../../docs/views.md) §2); the tanker over Iraq flown | the fight only: no take-off, tanker or landing | take-off and landing at home; the transit and the tanker are cut (a load each way) | the whole sortie as A; the middle and Iran outside the target areas are soft (64 m) when flown low; a load at each switch unless it is hidden | as D, with no switch |
| Iris Xe | as today: the terrain streams the nodes within 200 km of the camera, so the map's size costs disk only, and memory and frame time stay as today (inferred); coarse areas stream fewer, smaller nodes; at × 4 a new 32.8 km node every 30 s (inferred) | as today | two loads per sortie | as A, plus the switch's reload of the nodes in view (about a flight start's ground load; measure open) | as A |
| dev jobs | 5: wider box and Israel's rebuild; origin re-base; true heading; GLO-90 fallback; build | 4: second theatre and frame per theatre; air start; GLO-90 fallback; build | 5: B's, plus the cut between theatres | 7: tiered areas; second theatre; origin re-base; frame switch (two jobs); GLO-90 fallback; build | 5: tiered trees in one frame; origin re-base; true heading; GLO-90 fallback; build |
| main risk | today's theatre built again: the border tones depend on which 10 m tiles were whole when it was built (terrain.md §4), so Israel's look may change | a missed `utm36n` caller puts something km off | the hand-over of the flight's state | the switch: one missed position, track or missile jumps by kilometres | the re-base shifts every kept position (the switch's reach without its turn and scale); the 2–4 % scale over Iran stays |

The jobs, each about one agent's job:

- **Origin re-base** (A, D, E): the positions the scene keeps are 32-bit about the flight's start
  (`terrain.world_origin`, [../../docs/rendering.md](../../docs/rendering.md) §11): at 1,600 km a step of 0.125 m
  (inferred from the float format), against 31 mm at the 300 km the test covers. The flight's start must move with
  the jet: every kept position shifted at a quiet moment, as the drawing shift is now. Test: `test_floating_origin.gd`
  at 1,600 km.
- **True heading** (A, E): every heading and bearing shown or spoken reads true (the grid heading plus the
  convergence at the jet): the HUD, HSI, DED, the moving map, the kneeboard, the radio's bearings and the steerpoint
  entry; the wind and the sun checked the same way. Medium: many readouts, one function.
- **GLO-90 fallback** (all): a land cell with no GLO-30 tile takes GLO-90 (§10.2). Small.
- **Build** (all; mechanical): GDAL on the build machine, the stamped run there, the output copied to the laptop and
  its stamp accepted there.
- **In one frame** (A, E): navigation and the INS, the radar's and the AWACS's frame and the data link keep working in
  grid metres as today; missions give lat / lon, so they need no change.
- **Second theatre** (B, C, D): the theatre per mission (`theatre_dir()` is fixed today), the frame's zone per theatre
  (`frame.rs` holds the shifts per theatre; the zone is fixed); each of the `utm36n` callers takes the theatre's
  frame.
- **Tiered areas** (D, E): `iaf-sim terrain` builds areas with their own finest colour level (coarse from the 40 m or
  80 m overviews, heights from the 60 m overview), each area with its own stamp, so today's theatre is not built again;
  `terrain.gd` and `IafHeights` read several trees (E: in one frame; D: per theatre). A node with no colour of its own
  already draws its parent's (the 32 m ground outside Israel today), so a coarse area needs no new drawing (inferred;
  checked in the job). Where trees overlap, the finer one draws.
- **Frame switch** (D, two jobs): at the switch every kept position, speed and heading is converted between the two
  frames at one instant: the jets, the AI's state in Rust, the missiles, the radar's and the AWACS's tracks, the data
  link, the steerpoints, the sounds and effects, the flight recorder; the next theatre's nodes in view are loaded first.
- **The cut** (C): the sortie as two flights (out, back) with the state, the fuel and the clock handed over; the
  debrief joins them.
- **Air start** (B, C): a mission that starts its package in the air at the push point.

**Disk.** The laptop has 5.8 GB free, under the 5 GB that a tile download must leave free
(`imagery_run::S2_KEEP_FREE`). So every option is downloaded and built on the build machine, which has room for all
of them, and only the output (0.40–0.54 GB; A also its 4.7 GB rebuilt theatre) is copied to the laptop. The sources
stay on the build machine.

**Recommendation: E, with the 64 m coarse colour (9.0 GB to download, 0.46 GB on disk, five jobs).** It answers the
user's question: the whole sortie is flown, from the take-off at home, through the tanker over Iraq, to the target and
back, with the ground under the jet all the way. It shares the smallest download with D and needs no frame switch, the job most
likely to leave something kilometres off. Today's theatre is not built again. The cost is a scale 2–4 % too large over
Iran (1.4 % on the whole route), with the headings made true in the instruments. If the user wants exact distances
over Iran later, D is an upgrade on top of E: it reuses E's sources (nothing new to download but the overlap column),
its tiered areas and its re-base, and adds the second theatre and the switch. B and C leave the middle out, which is
the user's objection; A costs twice E's download and rebuilds today's theatre for the same error. The user decides;
nothing is downloaded.

## 11. The screens

All screens reuse the front end's patterns ([front-end.md](front-end.md) §1–§2):
- the top bar with its breadcrumbs and the pilot;
- the H1 title and the Sub line;
- the cards of the Missions screen and their "Coming soon" / "בקרוב" chip;
- the list rows and the side panel of a phase's lessons;
- the footer with Back (Esc);
- the mirrored layout in Hebrew;
- the briefing, the Loadout screen and the debrief.

A new element is marked **proposal**. The mock pictures (English and Hebrew, Heebo, the front end's colours) are on
the review page for the user's word.

### 11.1 The Campaign screen (the Campaign card opens it)

- **The title** Campaign / מערכה, its Sub line "Pick a campaign" (proposal text).
- **One card per campaign** (the Missions card's look): number, title, the theatre and the type on one Small line
  ("Iran · Day by day"; proposal), and at the foot the player's state: "Not started", "Day 4 of 40" with the Training
  card's bar (the goals' progress), "Won" or "Lost" (proposal). A campaign without content is greyed with "Coming
  soon" / "בקרוב" (the existing pattern; the user, 6 Dec 2026: "not יגיע בהמשך but like the other בקרוב, also in
  english - use the same term"). Every unbuilt slot, the Near future card included, shows this one badge.
- **Syria 2025 and Gaza stay off the screen** (the user, 5 Dec 2026: "For now, remove Gaza and Syria from public
  screens, just wrote 'coming soon'"). Cards 03 and 04 show only their number and a "Coming soon" / "בקרוב" badge, greyed,
  with no title and no theatre line. Both campaigns stay in the internal plan (§5, §14) until the user says otherwise.
- **The campaign panel** under the cards, for the focused card (proposal): the day and the date; the goals' progress,
  each a bar; the losses as counts (jets, crews) and the home front's damage. A campaign not started shows its one-line
  story and its length.
- **The footer:** Back (Esc), and at the inline end Start over / התחלה מחדש (secondary) and Continue: Day 4 / Start (primary).
  Start over restarts the picked campaign from day 1, and asks first when one is in progress (the Reset log modal's
  pattern). The user, 6 Dec 2026: "then 'new campaign' should be start over".
- **The jet:** a campaign is not tied to the Hangar's jet (the flight picked sets the jet); its card shows on every
  jet's Missions screen (proposal; §14).

### 11.2 The day: the ATO

- **The title** "Day 4" / "יום 4" with the date; the Sub line the day's weather and the war's one-line state.
- **The map** (the briefing map's look, proposal content): the theatre with the known targets and sites, the routes of
  the day's packages, the player's pick highlighted.
- **The list** at the inline start, the lessons list's rows grouped by package: each package a header (its task and
  target area: "Strike · Kermanshah" / "תקיפה · כרמאנשאה"; the term for package is open, so no word for it is shown),
  its TOT, and each flight a row: callsign, jet, count, task, base, take-off time.
- **The side panel** on the focused flight: its task, target, route length, tanker, the threats on its route, its
  loadout's summary and whether the flight can fly (the refusal line when not).
- **The footer:** Back (Esc), Briefing, Fly. Fly is the briefing's Fly. Arming is reached from the briefing only (the user,
  6 Dec 2026: "arming button inside briefing, no need to put it outside also").
- **Hebrew days in running text** are ordinal words: "נראה ביום השלישי", not "ביום 3" (the user, 6 Dec 2026: "not נראה ביום 3
  but נראה ביום השלישי"). Titles and counters such as "יום 4" and "יום 4 מתוך 40" stay digits.

### 11.3 Picking a flight

A row of the list picks the flight (Enter or a click). The player's flight is always Kidon 1 (the user, 20 November
2026), so the list numbers the picked flight Kidon 1 and the others after it, again at each pick (proposal). Only a
four-ship of a jet the sim flies can be picked (the role is a four-ship's lead); the other rows (pairs, the tanker,
the F-15I while it is not flyable) are dimmed, with no click and no focus, as the Hangar's coming jets. The Loadout screen offers what the base's stock holds; a store out of stock is greyed with the reason
on one line (the one load rule). The briefing is the existing one, fed by the generated mission.

### 11.4 The day's results

- **After the debrief**, a new screen (proposal): the day's packages as rows with their result (targets destroyed,
  damaged, missed; jets lost), the BDA that came in, the enemy's day (launches, drones, intercepted, landed), the goals'
  bars moving, and the losses.
- **The footer:** Back to the campaign, Next day.
- A won or lost campaign ends on this screen with the outcome, then the Campaign screen shows "Won" or "Lost".

### 11.5 The flow

The Hangar → Missions → Campaign (§11.1) → the day (§11.2) → a flight → the briefing (Arming ↔ the briefing) → Fly → the debrief → the
day's results (§11.4) → the next day (§11.2). Esc goes one step up, as on every screen. The breadcrumbs: Hangar · the
jet · Campaign · Epic Fury · Day 4.

### 11.6 The screen's open choices

For the user's word on the mocks; each with the recommendation.

1. **Cards with a panel under them** (the mock) or a list with a side panel (the lessons' pattern)? Recommended: the
   cards, as the Missions screen; they hold four or five campaigns.
2. **The card's bar:** the days gone of the war's length (the mock) or the goals' overall progress? Recommended: the
   days, with the goals on the panel.
3. **Start over and Continue** in the footer (the mock) or on the panel? Recommended: the footer, as every screen's
   actions.
4. **The near-future card's title** until its story exists: "Near future" / "עתיד קרוב". Recommended: keep it.
5. **The Gaza card** ("maybe"): decided 5 Dec 2026, the user: no name on any screen; an empty "Coming soon" slot (§11.1).
6. **The day's map:** a route sketch in the side panel (the mock) or a full map screen? Recommended: the sketch; the
   briefing's map is one step on.
7. **TOT on the Hebrew screen:** decided, זמ"מ. The user, 6 Dec 2026: "ToT is Time over Target? then זמ"מ is the hebrew term".
8. **Callsigns:** the picked flight renumbered Kidon 1 at each pick (the mock), or the ATO's numbers kept and the
   20 November rule changed for campaigns? Recommended: renumber.
9. **Which flights can be picked:** only four-ships of a flyable jet, the rest dimmed (the mock), or pairs too?
   Recommended: four-ships only, as decided.

## 12. The near-future campaign: a real-time war (direction only)

The user: "next campaign (futuristic, need to find a background story) will be full blown dynamic". Its story is open
(§14). What it adds on top of Epic Fury's core:

- **A running clock.** The war moves while the player is in the front end and in flight: packages take off on their
  own time, and the player joins a flight that is about to go (Falcon's model[^csim-falcon]). The core's events with
  times (§9.1) are the base; the planner runs on a cadence of hours, not days.
- **Units between numbers and full simulation mid-flight.** A flight or site entering the player's bubble is placed
  live in its state at that moment; one leaving it goes back to numbers with its live result kept (Falcon's
  deaggregation[^bms-bubble]). Today the live units are placed once, at the start; the hand-over in both directions
  is the main new work.
- **Possibly a ground war:** ground units on links between objectives and a front line (Falcon's FLOT). The existing
  convoys and roads ([ai-plan.md](ai-plan.md) K16) are its beginning.
- **What stays the same:** the record format (with `type` `realtime`), the state, the planner, the resolver, the
  results reader and the saving.

## 13. Phases

In order; each phase ends playable and tested, and waits for the user's word before the next.

1. **The core without a flight:** the record format, the compiler step, the state, the planner, the resolver, the
   enemy's turn and the goals; a whole campaign resolved by numbers in a headless test.
2. **The screens:** the Campaign screen, the day and the day's results on the core, after the user approves the mocks.
3. **The route and Iran's terrain** (§10, the option the user picks; recommended E): the terrain after the user's
   word on the download, the jobs of §10.4, the Iranian targets and sites as data.
4. **Placing the enemy from a mission** and the missing flight tasks (§9.4 items 2–3), the launchers (item 4).
5. **The player's flight live:** the package to mission, the bubble, the results by unit id (§9.4 item 6).
6. **The whole sortie in play:** the package from take-off through the tanker to the target and home, with the
   time compression; with D, the frame switch (§10.4).
7. **Tuning:** the resolver's numbers against the sources and play; the length; the goals.
8. **Later:** Syria 2025 and Gaza as data; the near-future campaign's real-time work (§12).

## 14. Open questions for the user

Each with the recommendation.

1. **The map** (§10.4): A, B, C, D or E? Recommended: E, the whole route in one frame with full detail over the
   target areas (9.0 GB to download on the build machine, 0.46 GB on disk); D later if exact distances over Iran are
   wanted.
2. **The coarse colour on the route and in Iran outside the target areas:** 64 m (E: 9.0 GB) or 128 m (5.8 GB)?
   Recommended: 64 m; the target areas at 32 m, and at 8 m later only if the look needs it.
3. **The near-future campaign's story:** open; no story is written here.
4. **Syria 2025 and Gaza:** day by day? Recommended: day by day, both inside today's terrain box.
5. **Iranian manned jets:** the press reports an F-35I kill of a manned aircraft on 4 March 2026[^janes35]. Keep "no
   Iranian manned jets" (19 November)? Recommended: keep it for now.
6. **Losses on the screens:** the losses are shown "as counts, never by jet" (24 November), but pilots now stay lost.
   Recommended: counts on the campaign's screens; names only on a squadron roster, later.
7. **The player's own loss:** go on as another pilot of the squadron, or end the campaign? Recommended: go on.
8. **Several campaigns at once:** recommended yes, one per campaign per pilot; a new start of the same campaign
   replaces it after a confirm.
9. **The jet:** a campaign's card on every jet's Missions screen, the flight picked setting the jet? Recommended: yes.
10. **The English title:** "Epic Fury" (the US name, the user's) or "Roaring Lion" (Israel's)? Recommended: Epic Fury
    in English, שאגת הארי in Hebrew.
11. **The open Hebrew terms:** ATO, package, push point (SEAD is דיכוי נ"מ, second-hand). Recommended: leave them off the screens (§11.2 words
    around them) until a source is found or the user picks.
12. **Quitting a flight midway:** count what it did, its jets home? Recommended: yes.
13. **A package's size:** a few live flights out of a real wave of 100 or more jets. Recommended: the player's package
    live up to the K12 budget, the rest by numbers.

[^walla-sorties]: A. Bohbot, Walla News, "הדרמה באוויר, השמדת המטרות ורגע השיא: טייס הקרב חושף הכול", updated
    9 March 2026 ("הגיחות מול הטילים הבליסטיים"; flights of 1,800–2,000 km), https://www.walla.co.il/news/military/3822389
[^radio-terms]: [research/radio-terms.md](research/radio-terms.md) (the pair, זוג).
[^n12-telnof]: N. Dvori, N12 (mako), "1,500 קילומטר מהבית, 4 פעמים ביום: הצצה אל "מפעל התקיפה" של תל נוף באיראן",
    7 March 2026, https://www.mako.co.il/news-military/2026_q1/Article-dc76c5eb626cc91026.htm
[^kan-bda]: Kan News, on the BDA of the June 2025 strikes ("להגיע להערכת נזק סופית"), second-hand from a search
    engine's quote, https://www.kan.org.il/content/kan-news/defense/924947/
[^inn-wave]: Arutz Sheva, a headline "גל תקיפות באיראן" with IDF Spokesperson footage, second-hand from a search
    engine's quote, https://www.israelnationalnews.com/news/423562
[^kipa-package]: Kipa, on the IAF strike in Sanaa named "חבילה עוברת", https://www.kipa.co.il/1212316-0
[^iaf-sead]: IAF magazine on iaf.org.il: "הלקח הגדול מכולם" (1973: "דיכוי נ"מ", "פקודת מבצע") and the article on
    Operation Allied Force (1999), second-hand from a search engine's quote; the site refused automated reading,
    https://www.iaf.org.il/9608-56208-he/IAF.aspx, https://www.iaf.org.il/512-18977-he/IAF.aspx
[^hamichlol-sead]: Hamichlol, "ויילד ויזל" ("דיכוי, חסימה והטעיה", "תקיפה והשמדה"),
    https://www.hamichlol.org.il/ויילד_ויזל
[^idf-rl]: IDF Spokesperson's Unit, "Operation Roaring Lion", 4 March 2026, CC BY-SA 3.0,
    https://commons.wikimedia.org/wiki/File:Operation-Roaring-Lion-0014.jpg (as cited in
    [../../docs/f16i.md](../../docs/f16i.md)); the N12 caption "מבצע "שאגת הארי"" above.
[^centcom-29]: US Department of Defense, "Operation Epic Fury fact sheet: the first 29 days", 29 March 2026,
    https://media.defense.gov/2026/Mar/29/2003904283/-1/-1/1/OPERATION-EPIC-FURY-FACT-SHEET-THE-FIRST-29-DAYS.PDF
    (the dates and figures through a search engine's summary; the PDF itself was not read).
[^jns-launchers]: JNS, "Israeli Air Force demolished 300 Iranian missile launchers",
    https://www.jns.org/israel-news/israeli-air-force-demolished-300-iranian-missile-launchers (through a search
    engine's summary).
[^bd-200]: Breaking Defense, "Israel says it struck more than 500 targets in Iran with 200 warplanes", 28 February 2026,
    https://breakingdefense.com/2026/02/israel-says-it-struck-more-than-500-targets-in-iran-with-200-warplanes/
[^jns-700]: JNS, "IAF carries out 700-plus missions after 'clearing the way to Tehran'", 2 March 2026,
    https://www.jns.org/israel-news/iaf-carries-out-700-plus-missions-after-clearing-the-way-to-tehran
[^jns-hunt]: I. Ilnai, JNS, "Inside the Israeli Air Force's hunt for Iran's launchers", 3 April 2026,
    https://www.jns.org/feature/inside-the-israeli-air-forces-hunt-for-irans-launchers
[^jns-totals]: JNS, "IDF conducted 10,800 strikes, dropped 18,000 munitions during Roaring Lion", 10 April 2026,
    https://www.jns.org/news/israel-news/idf-conducted-10-800-strikes-dropped-18-000-munitions-during-roaring-lion
[^mil-ceasefire]: Military.com (AP), "US, Israel and Iran agree to 2-week ceasefire, but details remain unclear",
    8 April 2026, https://www.military.com/daily-news/2026/04/08/us-israel-and-iran-agree-2-week-ceasefire-details-remain-unclear.html
    (through a search engine's summary).
[^jdn-tanker]: JDN, IDF Spokesperson's footage of Israeli tankers refuelling fighters on the way to Iran,
    https://www.jdn.co.il/video/2428992/ (through a search engine's summary).
[^janes35]: Janes, "Iran conflict 2026: Israeli F-35 claims type's first combat kill against manned aircraft",
    4 March 2026,
    https://www.janes.com/osint-insights/defence-news/defence/iran-conflict-2026-israeli-f-35-claims-types-first-combat-kill-against-manned-aircraft
[^fpri]: G. Plopsky, FPRI, "Rising Lion's Air Offensive: Part I", 12 March 2026 (the June 2025 war),
    https://www.fpri.org/article/2026/03/rising-lions-air-offensive-part-i/
[^w-falcon]: Wikipedia, "Falcon 4.0", https://en.wikipedia.org/wiki/Falcon_4.0
[^pmc-falcon]: PMC editing wiki, "Falcon 4 campaign", https://pmc.editing.wiki/doku.php?id=falcon4:campaign
[^bms-ato]: Falcon BMS forum, "Why is my ATO is so broken – Tiger Spirit campaign" (community posts),
    https://forum.falcon-bms.com/topic/13285/why-is-my-ato-is-so-broken-tiger-spirit-campaign
[^bms-bubble]: Falcon BMS forum, "Player Bubble and Deaggregation" (community posts),
    https://forum.falcon-bms.com/post/78101
[^csim-falcon]: COMBATSIM.COM, Falcon 4.0 review ("a real time dynamic air and ground war"),
    https://www.combatsim.com/review.php?id=484 (through a search engine's summary).
[^gh-lib]: DCS Liberation, README, https://github.com/dcs-liberation/dcs_liberation
[^gh-ret]: DCS Retribution, README, https://github.com/dcs-retribution/dcs-retribution
[^lib-plan]: DCS Liberation wiki, "Mission planning",
    https://github-wiki-see.page/m/dcs-liberation/dcs_liberation/wiki/Mission-planning
[^lib-first]: DCS Liberation wiki, "First operation",
    https://github-wiki-see.page/m/dcs-liberation/dcs_liberation/wiki/First-operation
[^lib-search]: DCS Liberation, how its campaign state stays the authority between missions, second-hand from a search
    engine's summary of its documentation.
[^geofabrik]: Geofabrik, "Asia" downloads list (file sizes only; nothing downloaded),
    https://download.geofabrik.de/asia/index.html
[^aws-wc]: ESA WorldCover Sentinel-2 composite, the public bucket's listing (`rgbnir/2021/N29/` to `N39/`, sizes only)
    and the headers of four tiles read by range requests, 5 December 2026,
    https://esa-worldcover-s2.s3.eu-central-1.amazonaws.com/?list-type=2&prefix=rgbnir/2021/
[^aws-dem]: Copernicus DEM GLO-30 and GLO-90, the public buckets' listings (sizes only) and the headers of three GLO-30
    tiles read by range requests, 5 December 2026, https://copernicus-dem-30m.s3.amazonaws.com/ and
    https://copernicus-dem-90m.s3.amazonaws.com/
[^eox]: EOX, "Sentinel-2 cloudless: license summary" (commercial use under the "EOX Commercial
    Attribution-RestrictedUse 1.2 License"; "Sub-licensing or any kind of direct resale is not permitted by default"),
    https://cloudless.eox.at/documentation/license
