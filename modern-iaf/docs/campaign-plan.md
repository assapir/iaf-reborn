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
| TOT | TOT, in Latin letters | open: no Hebrew term found; kept as the screens keep AWACS |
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
8. **The terrain beyond the box** and a second frame (§10); the Iranian bases, targets and roads as data.
9. **Stand-off weapons of the war** without a record: Rampage, Air LORA, ROCKS (2025's list[^fpri]); SPICE 1000 / 2000,
   Delilah, GBU-31 / 38 / 39 have records.
10. **The F-15I as the player's jet** (listed as coming later); as an AI jet it flies the 6-DoF today.
11. **Rescue of a downed crew:** not modelled.
12. **The record of the debrief:** a campaign flight's goals and the day's results on the debrief.

## 10. The map problem

Today's theatre is a box in UTM 36N, about 33.1–36.8° E and 29.4–34.0° N, 347 × 511 km
([terrain.md](terrain.md) §2). Tehran and Natanz are about 1,600 km from Nevatim (great circle, inferred from their
coordinates); the press gives 1,500 km and flights of 1,800–2,000 km[^n12-telnof][^walla-sorties].

### 10.1 The frame

The world's frame is UTM zone 36N (central meridian 33° E): engine X and Y are the easting and northing
(`crates/iaf-avionics/src/frame.rs` `utm36n`; about 20 source files use it). Tehran is 18.4° east of that meridian.
Measured with `gdaltransform` on 5 December 2026: there a 0.01° step east is 936 m of grid against about 905 m on the
ground, a scale of about 1.034, and the grid north is turned by about 11° from true north. In zone 39N (central
meridian 51° E) the same step is 905 m. So in one UTM 36N frame every distance over Iran is about 3 % long and the grid
headings about 11° off true. Sensor and weapon ranges, the flight model's ground track and the maps would all carry
it. The series' own accuracy that far from the meridian is open (its comment gives under 1 mm inside the zone).

### 10.2 How the sizes are worked out

All figures are estimates from today's measured build (inferred unless marked):

- **Sources per 1° cell of land** (about 10,000 km² at 33° N):
  - Copernicus GLO-30 heights, about 30 MB (measured: the theatre's 21 tiles are 627 MB, terrain.md §7).
  - Colour for 32 m from WorldCover's 20 m overview, cut over the network: about 0.16 GB (inferred: a quarter of
    the 650 MB 10 m tile). Reading the coarser 40 m overview instead would be about 0.04 GB (inferred) and slightly
    softer than 32 m.
- **Output per 1° cell** at 32 m colour and 64 m heights: about 9 MB, from today's `israel` theatre (its 32 m level
  averages about 350 KB per 32.8 km node on land; its 64 m heights about 1.5 MB per 65.5 km node; the coarser levels
  add about a third).
- **OpenStreetMap** for the sites' roads: Iran 220 MB, Iraq 88 MB (Geofabrik's list, 5 December 2026)[^geofabrik].
- **Times:** today's DEM rate (627 MB in 2 min) and the WorldCover rate (4.6 MB/s per transfer, three at once);
  processing about a minute per 131 km unit at 32 m (inferred from the 21 min of today's Sentinel-2 step).
- **Disk:** the development laptop had 5.8 GB free on 5 December 2026; every option needs room made first.

### 10.3 The options

| | **A. One frame, extended** | **B. Start at the push point** | **C. Hybrid** |
|---|---|---|---|
| what | UTM 36N box widened along a route (37–45° E, 31–35° N) and over the targets (45–53° E, 31–39° N); the build takes one rectangle, so the build's own box would be larger still | a second theatre over Iran in its own frame (UTM 39N), 44–53° E × 31–38.5° N; the flight starts in the air at the push point and ends at the egress point | today's theatre for the take-off and the landing, B's theatre for the fight; the transit between is a cut with the clock and fuel moved on |
| cells | about 93 new land cells | about 65 | about 65 |
| download | GLO-30 2.8 GB, colour 14.9 GB (3.7 GB at 40 m), OSM 0.3 GB: **about 18 GB** (6.8 GB at 40 m) | GLO-30 2.0 GB, colour 10.4 GB (2.6 GB), OSM 0.3 GB: **about 12.7 GB** (4.9 GB) | as B |
| output on disk | about 0.85 GB | about 0.6 GB | about 0.6 GB |
| build | about 1.5 h for the new area, plus a rebuild of today's whole theatre (1 h 42 min, terrain.md §7): the box is part of the build's stamp | about 1 h, a theatre of its own with its own stamp; today's theatre untouched | as B |
| frame | Iran 3 % long, grids 11° off (§10.1); positions 1,600 km from the start (the floating origin is tested to 300 km) | exact over Iran | exact in both |
| the flight | the whole sortie flown: about 1 h 45 min each way, 27 min each way at the top time compression of x4 ([../../docs/views.md](../../docs/views.md) §2) | the fight only: no take-off, landing or tanker from home | the whole sortie, with two loading pauses (out and back); the transit takes seconds, or the player flies it on the fast clock to the box's edge |
| code | small for the terrain; the 3 % error stays | a second theatre in the frame code (the projection per theatre: `frame.rs` holds the shifts per theatre already, the zone is fixed), a mission's air start | B's, plus moving a flight between theatres mid-sortie |
| Iris Xe | drawing cost unchanged: the terrain streams the nodes near the camera; distant units cost little (K12); disk only | as A | as A, plus the two loads (each about a flight's start, measure open) |

**Recommendation: C, built as B first.** Phase one flies the fight from the push point (B: the smaller download, no
rebuild of today's theatre, an exact frame); phase two adds the legs from home and back on today's theatre and the cut
between them (C). It keeps the take-off and the landing at the real bases, which training teaches, without hours of
transit. A is not recommended: the biggest download, a rebuild of today's theatre, and a frame 3 % wrong over the
targets. The user decides; nothing is downloaded.

## 11. The screens

All screens reuse the front end's patterns ([front-end.md](front-end.md) §1–§2):
- the top bar with its breadcrumbs and the pilot;
- the H1 title and the Sub line;
- the cards of the Missions screen and their "Coming later" chip;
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
  later" (the existing pattern).
- **Syria 2025 and Gaza stay off the screen** (the user, 5 Dec 2026: "For now, remove Gaza and Syria from public
  screens, just wrote 'coming soon'"). Cards 03 and 04 show only their number and a "Coming soon" / "בקרוב" badge, greyed,
  with no title and no theatre line. Both campaigns stay in the internal plan (§5, §14) until the user says otherwise.
- **The campaign panel** under the cards, for the focused card (proposal): the day and the date; the goals' progress,
  each a bar; the losses as counts (jets, crews) and the home front's damage. A campaign not started shows its one-line
  story and its length.
- **The footer:** Back (Esc), and at the inline end New campaign (secondary) and Continue: Day 4 / Start (primary).
  New campaign over a campaign in progress asks first (the Reset log modal's pattern).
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
- **The footer:** Back (Esc), Arming (the Loadout screen), Briefing, Fly. Fly is the briefing's Fly.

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

The Hangar → Missions → Campaign (§11.1) → the day (§11.2) → a flight → Arming ↔ the briefing → Fly → the debrief → the
day's results (§11.4) → the next day (§11.2). Esc goes one step up, as on every screen. The breadcrumbs: Hangar · the
jet · Campaign · Epic Fury · Day 4.

### 11.6 The screen's open choices

For the user's word on the mocks; each with the recommendation.

1. **Cards with a panel under them** (the mock) or a list with a side panel (the lessons' pattern)? Recommended: the
   cards, as the Missions screen; they hold four or five campaigns.
2. **The card's bar:** the days gone of the war's length (the mock) or the goals' overall progress? Recommended: the
   days, with the goals on the panel.
3. **New campaign and Continue** in the footer (the mock) or on the panel? Recommended: the footer, as every screen's
   actions.
4. **The near-future card's title** until its story exists: "Near future" / "עתיד קרוב". Recommended: keep it.
5. **The Gaza card** ("maybe"): decided 5 Dec 2026, the user: no name on any screen; an empty "Coming soon" slot (§11.1).
6. **The day's map:** a route sketch in the side panel (the mock) or a full map screen? Recommended: the sketch; the
   briefing's map is one step on.
7. **TOT in Latin letters** on the Hebrew screen (no Hebrew term found). Recommended: keep it until a source is found.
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
3. **The Iran theatre at the push point** (§10, B): the terrain after the user's word on the download, the second
   frame, the air start, the Iranian targets and sites as data.
4. **Placing the enemy from a mission** and the missing flight tasks (§9.4 items 2–3), the launchers (item 4).
5. **The player's flight live:** the package to mission, the bubble, the results by unit id (§9.4 item 6).
6. **The legs from home** (§10, C): take-off and landing on today's theatre, the cut between.
7. **Tuning:** the resolver's numbers against the sources and play; the length; the goals.
8. **Later:** Syria 2025 and Gaza as data; the near-future campaign's real-time work (§12).

## 14. Open questions for the user

Each with the recommendation.

1. **The map** (§10): A, B or C? Recommended: C, built as B first (about 12.7 GB to download, 4.9 GB with the 40 m
   colour; 0.6 GB on disk).
2. **The colour's detail over Iran:** the 20 m overview (12.7 GB) or the 40 m one (4.9 GB)? Recommended: 40 m for
   the theatre, the targets' areas later at 8 m only if the look needs it.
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
