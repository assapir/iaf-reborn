# Modern IAF campaigns: the plan

**Terms:** ATO = air tasking order (the day's list of packages and flights); BDA = battle damage assessment (what a
strike did, seen afterwards); CAP = combat air patrol; DEAD = destruction of enemy air defences; IADS = integrated air
defence system; package = flights of different tasks working toward one goal at one time; push point = the point where
a package leaves its holding area and starts its run in, on time; SEAD = suppression of enemy air defences; TEL =
transporter-erector-launcher (a missile launcher vehicle); TOT = time over target; "inferred" = our own reasoning;
"open" = no source found, or not decided by the user; "proposal" = a new screen element or rule that waits for the
user's word; "translated" = a Hebrew term written by us where no source was found (§2).

5 December 2026; the prologue, air defence and the user's answers of 6 December 2026 added. This document is the
design. Built (7 December 2026, the user: "3. ok" to the screens): the core by numbers (§9.1, §9.2) and the screens
(§11), and the days flown as missions written from the war (8 December 2026, §9.3, §17 phase 6). The campaign's models (§16.9) and the map with its look (§10.4) are merged. It holds the
user's decisions (§1), the Hebrew terms (§2), what Epic Fury was (§3), how other dynamic campaigns work (§4), campaigns
as data (§5), the war state and how a day runs (§6–§8), where the code goes and what is missing (§9), the map problem
(§10), the screens (§11), the near-future real-time campaign (§12), the prologue of 13 April 2024 (§13), the defensive
days (§14), Israeli air defence in the war state (§15) and in the player's sky (§16), the phases (§17) and the open
questions (§18).
Discussion is not decision: what the user did not decide is in §18, with a recommendation.

## 1. Decided

The user's decisions, one line each, his words in quotes with the date. Everything not listed here is open (§18) or a
proposal.

**The model**
- Design first: "Don't impl anything yet, but let's start to design/plan what dynamic campaign we will have and how it
  will work" (5 Dec 2026).
- Day by day first: "Let's start with 1, maybe evolve into 2" (5 Dec 2026): each day an ATO built from the war state,
  the player flies one flight, the other packages resolved by numbers, those near his flight flown live (§5–§11).
- Campaigns are data: "Need to support few more campaigns" (5 Dec 2026); adding a campaign is adding a record (§5).

**The campaigns and their order**
- The name: "yes" (6 Dec 2026) to Epic Fury in English and שאגת הארי in Hebrew.
- Several campaigns at once: "yes, but not on the same kind" (6 Dec 2026): one save per campaign; a second start of the
  same campaign is Start over (§5, §9.2).
- One campaign for every jet: "yes" (6 Dec 2026): the Campaign card is under every jet's Missions screen and leads to
  the same campaigns (§11.1).
- Not important yet (6 Dec 2026): the near-future campaign's story, and whether Syria and Gaza are day by day.
- "for now let's agree epic fury will be day by day, next campaign (futuristic, need to find a background story) will
  be full blown dynamic" (5 Dec 2026): Epic Fury first, day by day; the near-future campaign second, in real time
  (§12); its story is "not important yet" (§1).
- Syria and Gaza: "For now, remove Gaza and Syria from public screens, just wrote 'coming soon'" (5 Dec 2026): they
  stay in the internal plan only, with no card on the screens (29 Dec 2026: no card without a
  title).

**The role**
- Flight lead (5 Dec 2026): the campaign plans the ATO; the player picks the four-ship to lead and its loadout.

**Losses**
- Lasting (5 Dec 2026): lost jets, pilots and wingmen stay lost; the enemy repairs and moves; the campaign can be lost
  (§8).
- Counts: "no need for names" (6 Dec 2026): the screens show losses as counts.
- The player's own loss: "the campagin continues, it is logged in your logbook" (6 Dec 2026). There is no
  Ironman option.

**The flights**
- Quitting mid-flight: "no" (6 Dec 2026, asked whether it counts): a flight quit before its end does not count as flown
  (§7.4).
- A package's size: "as much as needed and possible" (6 Dec 2026): the real package sizes from the sources, limited by
  the laptop's budget; whatever cannot fly live is resolved by numbers (§7.1, §7.3).

**The screens** (Approvals item A165, the Campaign screen and the day as mocked: "A165 approved", 6 Dec 2026; §11)
- The campaign without its map: approved as mocked (A168, 6 Dec 2026): Start flies the prologue, Open Setup is
  secondary, one line says why (§11.7).
- "then 'new campaign' should be start over" (6 Dec 2026): the button is Start over / התחלה מחדש.
- "arming button inside briefing, no need to put it outside also" (6 Dec 2026): the day screen has Back, Briefing and
  Fly.
- "not יגיע בהמשך but like the other בקרוב, also in english - use the same term" (6 Dec 2026): every unbuilt slot says
  "Coming soon" / "בקרוב".
- "not נראה ביום 3 but נראה ביום השלישי" (6 Dec 2026): Hebrew days in running text are ordinal words.
- "ToT is Time over Target? then זמ"מ is the hebrew term" (6 Dec 2026): TOT is זמ"מ (in `terms.yaml`).
- "Make sure we use, in Hebrew, the iaf terms for things" (5 Dec 2026): §2.
- The open Hebrew terms (ATO, package, push point, CAP): "try to find and if not try to translate" (6 Dec 2026): §2.
- CAP is פטרול: "yes, פטרול is fine" (6 Dec 2026); package is מטס: "yes, מטס is good" (6 Dec 2026). Both are in
  `terms.yaml`, and the game's `task_cap` says פטרול.
- The player's flight is marked by the pilot's initials, the top bar's round avatar, small (§11.3), not by a word:
  the user, 6 Dec 2026, of the "שלך" chip: "isn't good mark, try to find something better".
- The campaign's description is a general story line with no days, dates or mission names (the user, 6 Dec 2026:
  "no I means in the campagin description", "just give a general description", "rephrase it to something a bit
  longer"): §11.1.
- The day's results screen: "ok" (6 Dec 2026) to drawing its mock (§11.4), then "approved" with A168 (6 Dec 2026).
- The screens built: "3. ok" (7 Dec 2026), the go for the day-by-day campaign screens as approved.

**The prologue** (§13)
- "yes and prologe mission is greate" (6 Dec 2026): the attack of 13–14 April 2024 is a prologue mission before Epic
  Fury, and Epic Fury has defensive days (§14).
- "F-35I, Nevatim scramble" (6 Dec 2026): the player's four-ship of F-35Is takes off from Nevatim at the scramble.
- The campaign's first mission (6 Dec 2026), titled ליל הכטב"מים הגדול, in English "The Great Drone Night" ("ok").
- No allied flights: "no" (6 Dec 2026, asked whether the allies are flown).
- The grading: "no drone/missle should hit israel" (6 Dec 2026), made "ok" as: no drone or cruise missile that reaches
  the player's sector gets through. Arrow handles the ballistic missiles (§13.2).

**Israeli air defence** (§15, §16)
- "yes and prologe mission is greate" (6 Dec 2026, on the proposal): Israel's air defence is in the war state, with
  interceptor stocks.
- "I think there is a great value in seen the missles fly in both ways. so we will need to add the missles for both
  sides" (6 Dec 2026): Iran's missiles and drones and Israel's interceptors are seen in the player's sky.
- Iron Beam and THAAD: "not at all, it didn't worked in practice afaik" (6 Dec 2026): neither is in the game.
- The effects' budget: acceptable "if FPS isn't dropped dramatically" (6 Dec 2026). The measurable line: at most 2 ms
  of GPU and 2 ms of CPU for the whole air-defence picture on the Iris Xe at 1080p (§16.6).

**The models** (§16.2, §16.9)
- "Download where available" and "whatever you need, find a solution" (6 Dec 2026): credited redistributable models
  where they exist, the rest our own.
- "why? you can merge it for now" (6 Dec 2026): the campaign's models merge once reviewed, before the campaign is built.

**The map** (§10.4)
- Option E, "yes" (6 Dec 2026): the whole route in today's frame, full detail over the target areas, 64 m coarse
  elsewhere, today's theatre untouched. Merged: "yes and then add the approval" (6 Dec 2026, A167).
- The 32 m colour is not added to the map's coarse areas (6 Dec 2026; costed, not built: terrain.md §19.5). The map's buildings are OpenStreetMap's and
  Microsoft's.

**The enemy's jets** (§3)
- "I don't think they used any, if they are then yes, we need them" (6 Dec 2026; "ok" to the research). The sources
  show one Iranian manned jet in combat with Israel: a Yak-130 shot down over Tehran by an F-35I on 4 March
  2026[^janes35][^twz-yak]. The Yak-130 is in Epic Fury's threats; no source was found for any other Iranian manned jet
  meeting Israeli or US aircraft.

**The tuning** (§8, §15, §17 phase 8). The user, "Continue whatever parked" (13 Dec 2026), on four questions left
open; each is the default taken on that word, the numbers are the sources' and ours:
- The war's length: the war runs to the ceasefire, day 40, with about 400 launchers (§8). The sources support it: the
  real war ran from 28 February to the 8 April ceasefire, and Iran still fired after the IDF counted about two thirds
  of its launchers destroyed by 11 March (§3), so no early win by numbers. The airbases' days (§9.4 item 5) fit inside the 40.
- The interceptors' chances per interceptor stay Arrow 0.67, David's Sling 0.6 and Iron Dome 0.93, each with its
  source or its fit (§15.3).
- A launch the player sees on his flight is part of the day's salvo and does not add to it (§9.4 item 4).
- The TEL's set-up is drawn (§16.10, built 13 December 2026): the erector raises the missile onto its stand and lowers
  back empty before the launch, as the photographs show.

Earlier decisions this plan keeps (ai-plan.md §1; the AI decisions of 19 November 2026):
- Epic Fury's air threats were one-way attack drones of the Shahed-136 class and ground air defence (S-300PMU-2,
  Tor-M1, ZSU-23-4). The Yak-130 joins them (the enemy's jets above; built 10 December 2026: a pair on patrol over
  Tehran, §9.4 item 2). Enemy jets stay in the game for other campaigns.
- The player's flight is a four-ship in two elements; there is no fixed cap on the AI. The size target is the player's
  four-ship plus two or three other flights and the enemy, measured on the Iris Xe
  ([ai-plan.md](ai-plan.md) §8, row K12).
- Wingmen have one fixed skill. The enemy has three skill levels, set on the Pilot screen.
- Callsigns are Kidon N-M (כידון N-M).

## 2. The Hebrew terms

The rule (the user, 5 December 2026): every Hebrew term is the term the IAF uses. The order of search: our terms file
(`modern-iaf/manuals/text/he/terms.yaml`), the game's Hebrew strings (`modern-iaf/menu/strings_he.json`), then the
IAF's own publications and the Israeli press. Where none was found the term is written by us
and marked **translated**: native, formal Hebrew (the user, 6 December 2026: "try to find and if not try to
translate"). One thing has one term in this whole plan.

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
| CAP | פטרול (a CAP flight: טיסת פטרול; to fly it: לפטרל) | the pilots' word in the press: "הייתי חלק ממבנה בטיסת פטרול", "מטוסי פטרול", "עשינו פטרול בגובה 18 אלף רגל"[^walla-patrol]; no IAF publication found. Decided: the user, 6 Dec 2026: "yes, פטרול is fine"; in `terms.yaml`, and the game's `task_cap` says it |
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
| hardened aircraft shelter | דת"ק (plural דת"קים) | the press: "דיר תת-קרקעי (דת"ק)" (the IAF's own, at Tel Nof)[^kikar-datak]; the game (`unit_target_shelter`) |
| launcher hunt (a task) | ציד משגרים | the press: ""ציד המשגרים" באיראן"[^mako-hunt]; the game (`cmp_task_hunt`) |
| aircrew | צוותי אוויר | the press: "צוותי האוויר"[^n12-telnof] |
| day by day / real time (a campaign's type) | יום אחר יום / זמן אמת | plain Hebrew |
| missing (a crew) | נעדרים | plain Hebrew |
| home front | עורף | plain Hebrew |
| drop tank | בידון | terms.yaml (game) |
| TOT | זמ"מ | the user, 6 Dec 2026: "ToT is Time over Target? then זמ"מ is the hebrew term" |
| ATO | פקודת המשימות (translated) | not found, 5–6 December 2026. Built on the order a squadron gets from the operations staff, "פקודת המשימה"[^mako-order]; an operation's order is "פקודת מבצע" (פ"מ)[^iaf-sead][^mako-pm] |
| package | מטס (a strike package: מטס תקיפה) | the IDF: "מטוסי קרב של חיל האוויר ביצעו מטס תקיפה ממוקד"[^mako-mats]; the match to package (flights of several tasks at one target) is inferred. "חבילה עוברת" is an operation's name, not the term[^kipa-package]. Decided: the user, 6 Dec 2026: "yes, מטס is good"; in `terms.yaml` |
| SEAD | דיכוי נ"מ | the IAF magazine (on 1973 and on Kosovo 1999), second-hand from a search engine's quote[^iaf-sead]; an encyclopedia has "דיכוי הגנה אווירית"[^hamichlol-sead] |
| push point | נקודת יציאה (translated) | not found: searched iaf.org.il, the press and the IDF's and INSS's papers, 5–6 December 2026 |
| Epic Fury | שאגת הארי (Israel's name for the operation) | IDF Spokesperson's Unit[^idf-rl] |
| Iron Shield (13–14 April 2024) | מגן ברזל | Israel's name for the defence[^w-apr24] |
| Air Defence Array (part of the IAF) | מערך ההגנה האווירית | the press: "חיל האוויר, ובתוכו מערך ההגנה האווירית"[^ynet-array]; Kipa[^kipa-beam] |
| Arrow 2 / Arrow 3 | חץ 2 / חץ 3 | the press: "שיורט על-ידי… 'חץ'"[^ynet-array]; "לא ידוע אם השתמשו בחץ 3"[^ynet-dimona] |
| David's Sling | קלע דוד | the system's Hebrew name; seen only in a search engine's quotes of the press (second-hand); the IAF's own usage open |
| Iron Dome | כיפת ברזל | as David's Sling (second-hand); the IAF's own usage open |
| Iron Beam (not in the game, §1) | אור איתן | Kipa: "מערכת 'אור איתן'"[^kipa-beam] |
| interception / to intercept | יירוט / ליירט | the press: "כל הטילים והכטב"מים יורטו"[^ynet-array] |
| interceptor (a missile) | מיירט | the press: "פספסו מיירטים טילים בליסטיים"[^ynet-dimona] |
| scramble | הזנקה | the game: the Scramble card (`sec_fly_now`); the press: "והזניקו מטוסי קרב"[^ynet-array], "ומוזנקים מטוסי קרב"[^maariv-scramble] |
| UAV, drone | כטב"ם (plural כטב"מים) | the press[^ynet-array] |
| cruise missile | טיל שיוט | the press: "טיל שיוט שפוצץ על-ידי מטוס ה'אדיר'"[^ynet-array] |
| ballistic missile | טיל בליסטי | the press[^ynet-dimona]; the press also says "טיל קרקע-קרקע"[^ynet-array]; which the IAF uses is open |

TOT (זמ"מ), CAP (פטרול), package (מטס) and push point (נקודת יציאה, with a day's briefing) are in `terms.yaml`. The ATO
row and the rows from Iron Shield to ballistic missile are not: the terms file gets them with the first screen or
manual that uses them.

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
  shelters at Isfahan, Tabriz and Hamadan ([threats.md](threats.md) §4). The campaign strikes their hardened aircraft
  shelters (the `airbases` set: Mehrabad, Isfahan, Tabriz and Nojeh by Hamadan; §9.4 items 5 and 8).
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
- **Iran's manned jets.** An F-35I shot down an Iranian Yak-130 over Tehran on 4 March 2026, the type's first kill of
  a manned aircraft; the fight lasted "few seconds" (the IDF)[^janes35][^twz-yak]. Unconfirmed reports have the
  Yak-130 on a counter-drone patrol over Tehran, armed with air-to-air missiles[^twz-yak]; the campaign flies them so
  (§9.4 item 2). Qatar's air force shot down
  two Iranian Su-24s flying toward Qatar on 2 March 2026[^avi-su24]: those flew against Qatar, south of the campaign's
  map (inferred), so they are left out. No source was found for an F-14, MiG-29, F-4 or other Iranian fighter meeting
  Israeli or US aircraft; Iran's other aircraft that the sources name were struck on the ground[^twz-yak].
- Armed Hermes drones hunted launchers from Palmachim[^jns-hunt].
- Iran sent drones at Israel: the IDF counted more than 50 intercepted by 2 March[^jns-700].

**Open:** the routes (over Syria, Iraq or elsewhere) and the tanker tracks; the size of each package and how many
packages a day (a figure of 100–150 jets per later package is second-hand from a search engine's quote); the IAF's
losses in 2026; which squadrons flew which target sets. The June 2025 war (Rising Lion) is better documented: packages
of 20–70 fighters built around the F-35I, which other manned jets followed into Iran, and no manned aircraft lost[^fpri];
that is 2025, not 2026, and is used here only where marked.

**What the campaign takes from this (inferred):** the order of the war (air defences first, then launchers, command and
production), about 400 launchers ("nearly 400"[^ynet-hunt]; other counts give 470 to 500, of which about 160 stood on 11
March[^alg-launchers]) that move and fire at Israel every day until found, drones toward Israel that CAP flights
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

**The record:** `modern-iaf/data/campaigns/<id>.json`, built into the library as the training course is
(`crates/iaf-campaign`, `include_str!`): no setup step, and a record that does not parse fails the crate's tests. The
built record holds the fields below that the core reads today; `sides`, `daily` and the defensive-day rules are its
`enemy`, `air_defence` and `rules` (§7.2, §14).

| field | meaning |
|---|---|
| `id`, `title` `{"en", "he"}`, `theatre` `{"en", "he"}` | the card's title and theatre line |
| `type` | `day` or `realtime` |
| `terrain` | the theatre(s) it flies in (§10): one or more terrain ids |
| `start` | the war's first day (date, time zone) |
| `days` | the last day before the war ends by itself (Epic Fury: 40, inferred from the ceasefire) |
| `sides` | blue and red: who they are, their bases |
| `blue` | squadrons (base, jet type, jets, pilots, `stealth` for a stealth jet), tankers, AWACS, drones, the weapons stock per base |
| `red` | sites (kind, place, network), targets (kind, place: `lat`, `lon`, value, hardness, set), launchers and their hides, stocks, repair and move rules; built as `groups` of `targets`, each with its `unit`: what a day's mission stands there (a site's air-defence kind, else a unit record, §9.3), and where each of its units has its own place, `places` [[lat, lon, heading true], …] (an airbase's shelters) |
| `goals` | the win and loss rules (§8), each a target set and a share or a count |
| `daily` | what the enemy does each day (drone and missile salvoes at Israel, repair, moves) |
| `cap_stations` | the defensive days' CAP stations (§14): each its `label` and the drones it meets (`target`) |
| `rules` | the numbers the resolver uses (§7.2), each with its source or "inferred" |
| `air_defence` | our side's systems, their defended areas, stocks, resupply and rates (§15) |
| `loadouts` | the picked flight's mission load by `task.unit`: station → store, or `{id, count}` for a rack or a pylon's two rails ([data-formats.md](data-formats.md) §5 `loadout`); `loads` lists the same stores for the day screen |
| `prologue` | the id of a single mission flown before day 1 (Epic Fury: 13 April 2024, §13), a normal mission file of [data-formats.md](data-formats.md) §5; `prologue_jet` the jet it flies |
| `sources`, `notes`, `footnotes` | as every data file ([data-formats.md](data-formats.md) §1) |

**The known campaigns.** Each card on the Campaign screen comes from one record; a campaign whose record has no
content yet shows the existing "Coming soon" / "בקרוב" card.

| campaign | type | theatre | state |
|---|---|---|---|
| Epic Fury (שאגת הארי) | day by day | Iran | designed here |
| the near-future campaign | real time | open | second, after Epic Fury (§1); direction in §12; story open |
| Syria 2025 | open ("not important yet", 6 Dec 2026) | Syria, inside today's terrain box | internal only, no card (§1); not started |
| Gaza | open ("not important yet") | Gaza, inside today's terrain box | "maybe" (the user); internal only, no card (§1); not started |

**Several campaigns in progress** (the user, 6 December 2026: "yes, but not on the same kind"). The saved war is one
row per pilot and campaign (§9.2), so a pilot can have Epic Fury on day 12 and Syria 2025 on day 3 at once, and each
card shows its own state. A second start of the same campaign
asks first and replaces it (Start over, §11.1).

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
| **stocks** | per base: each weapon record by count (GBU-31, SPICE 1000 …), fuel; tankers ready; our interceptors, nationally (§15.2); the enemy's interceptors and ballistic missiles |
| **air defence** | our systems by layer, the defended areas they cover, their rates and the day's engagements (§15) |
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
- **A day's objectives** (built): two a day (one on a defensive day, §14), one group of each set first, then a second of
  the same set: the launchers stand most of the war, and the real war struck command, the airbases and production
  beside the hunt (§3; inferred).
- **Who strikes** (built): a strike has 201 Squadron's Sufa four-ship and a second element. On the day's first
  objective that is 69 Squadron's Ra'am four-ship, on its second a Baz four-ship from Tel Nof: 133 Squadron on odd days,
  106 on even ones (the record's task `strike_turn`; a day has one of them whenever it has a strike on the ground,
  inferred). The two four-ships share the targets out. Where one target has several units (an airbase's shelters)
  both strike it, each at most half by numbers; a target of one unit is the Baz's alone, as 201 Squadron hunts launchers
  that day. Baz four-ships fly no launcher hunt and no suppression of air defences.
- **The Adir goes first** (the user, 28 December 2026: "first sam suppression with adir then baz"): wherever the
  objective's area has air defences standing, 140 Squadron's F-35I four-ship strikes them `rules.sead_lead_min` before
  the strike's TOT, day 1's second objective (Tabriz) included: the Adirs take its missile site, the Baz its radar. A site they put out
  does not fire at the strike, by numbers and in the mission. Both briefings name the other flight and its
  TOT. An area whose air defences are down has no suppression flight. The Baz's turns take no four-ship from the Adir
  (`the_adir_suppresses_ahead_of_the_baz`).
- **A battery without its radar.** A site with no track radar or no launcher left is **out**: it cannot fire, needs
  no suppression flight and covers no route, until repaired (`rules.repair_days` nights, inferred). The war keeps the
  parts destroyed, and they stand as wrecks in the next flight. A site hit but still able to fire stays in the war.
- **How the two days play** (inferred; the S-300's reach 200 km, [threats.md](threats.md) §7). The Adirs, 8 GBU-39
  each, run in at 10,500 m from a push point 100 km short (`rules.standoff`), release at IN RNG (about 80 km out at
  270 m/s over the ground, 75 km at 230 m/s) and turn home at once, before 70 km: the track radar holds a side-on Adir
  at 63 km, and bay doors open for 8 s or more near the release range draw a launch. Against a long-range site the
  AWACS calls the turn at 72 km (`rules.standoff`'s third figure). A strike in the area of a long-range site that can fire has
  a decision point 220 km short in place of the push point (`rules.decide_km`), where the AWACS says whether the
  Adirs put it out. Going in anyway is allowed. The briefing says what each call means and how the area's sites stood
  in the morning.
- **Fuel for the far targets.** The tanker stands 650 km out, on the way there and on the way home. From
  `rules.tanker_home_km` on, by unit, a flight refuels there again on the way home, and its briefing says so. The
  distances come from the flight models: an AI lead and three AI wingmen with the strike load and full tanks fly the
  whole route (`crates/iaf-ai/tests/lead.rs`), and three wingmen take their turns behind the tanker
  (`crates/iaf-ai/tests/refuel_queue.rs`; the lead's turn counted as a third of theirs). The figures at a unit's own
  distance were flown once, on 28 December 2026. The least fuel of the four jets:

  | jet | farthest target | at the tanker on the way home | after its wait there | the four full, out / home | refuels twice from | lands, one refuelling, from that distance |
  |---|---|---|---|---|---|---|
  | Sufa | 1,675 km | 2,690 kg | 2,300 kg | 18 / 24 min | 1,350 km | 2,210 kg |
  | Baz | 1,618 km | 2,570 kg | 1,060 kg | 36 / 56 min | 1,200 km (every target) | 2,280 kg |
  | Ra'am | 1,656 km | 3,520 kg | 1,110 kg | 34 / 58 min | 1,000 km (every target) | 420 kg from 1,200 km |
  | Adir | 1,634 km | not needed | | 18 min / no visit | never | 2,430 kg from the farthest target |

  A wingman turns for home alone at 800 kg (`RESERVE_KG`). On its way it still takes the lead's "refuel", until its
  gear is down.
- **The strikes' speed** is 900 km/h (`rules.strike_kmh`), about 830 km/h as flown past the tanker. At 550 km/h a
  loaded four-ship holds formation near its slowest speed on much throttle, and wingmen of every jet run dry on the
  far targets. A CAP flight's speed is `rules.cruise_kmh`.
- **The route's times** (`t_s` in the day's mission): the tanker by the take-off, the target by the TOT, home after it,
  each leg at the strikes' speed, with 40 minutes at the tanker on the way out (none on the way home: flown slower to
  spend them, the last wingman came to the tanker with 2,400 kg and ran dry in the queue). The wingmen take
  off up to 4 minutes after their lead and join up on the way to the tanker: at the strikes' speed the last Baz comes to
  it with about 6,000 kg, its lead with 6,600 (`the_wingmen_join_up_from_their_take_offs_on_their_fuel`).
- **The tanker's window** in the day's list runs from 75 minutes before the first flight comes to it to 75 minutes
  after the last one has, the visits on the way home included, all from the flights' own TOTs, distances and speed
  (`tanker_window`). A flight with a tanker takes off 40 minutes earlier, for its refuelling on the way out
  (`REFUEL_MIN`).
- **A player short of fuel.** On the way home without the fuel to land, the player hears the AWACS's "vector, tanker"
  once, 100 km before the tanker ([../../docs/ai.md](../../docs/ai.md) §24.2).
- **The Baz's targets** (inferred): day 1's radar at Tabriz, command, the airbases and production, with the GBU-31, and the
  GBU-31(V)3 for the shelters. The reasons are in [research/f15baz.md](research/f15baz.md) §2.5.
- **Packages.** A package is built around its strike flights; the planner adds what its route needs: a suppression
  flight against the sites in reach of the route (strike flights against those sites: the IAF has no sourced
  anti-radiation missile, [research/anti-radiation.md](research/anti-radiation.md)), escort if drones or threats need
  it, a tanker slot, the AWACS's orbit. Flights are four-ships or pairs.
- **Package roles in Epic Fury**: strike, suppression of air defences, launcher hunt (armed reconnaissance
  in a kill box), CAP over Israel against drones, tanker, AWACS. Each maps to a flight task (§9.3).
- **Squadrons and jets.** Each flight takes a squadron's ready jets and rested pilots; the jet type fits the task and
  the weapon (the F-35I leads into defended areas, inferred from 2025[^fpri]); the stocks limit the loads.
- **Timing.** Each package has a TOT; take-off, the tanker and the push point are worked back from it (Liberation's
  rule[^lib-plan]).
- **Size** (the user, 6 December 2026: "as much as needed and possible"). Each package has its real size from the
  sources (the June 2025 war's 20–70 fighters a package[^fpri]; 2026's sizes are open). The live bubble flies as much
  of it as the laptop's budget holds (§7.3); the rest is resolved by numbers.

### 7.2 The numeric resolver

The resolver gives a package's result without flying it. Its rules are numbers in the campaign record, each one
sourced or marked "inferred"; it draws from a random generator seeded by the campaign and the day, so a day resolves
the same way when loaded again.

- **The route's exposure:** each leg through a live site's reach, from the site's record (its range and height band,
  and whether it emits), by the time spent inside.
- **Losses:** for each jet, a chance per exposure, lowered by the suppression flown before it (when that hit a site,
  or left none standing), by the jet's
  self-protection and stealth (the F-35I), and raised by the site's skill (inferred; the 2025 war lost no manned
  aircraft[^fpri], so the starting chances are low).
- **Hits:** for each weapon released, a chance to destroy or damage its target by the weapon's guidance and the
  target's hardness (inferred; the stores' records give guidance and weight). A mobile target that moved is a miss.
- **The sites' answer:** a site that fired spends missiles; a site that emitted is located for tomorrow's ATO.
- **Drones and missiles at Israel:** the CAP stations, then the ground layers, each by its rate and stock; the rest
  land as home-front damage (§14, §15).

### 7.3 The live bubble

- The player's package flies live: his four-ship and the package's other flights, up to the size the Iris Xe holds
  (K12 measured 7 AI jets with sites, drones and a convoy inside a 60 fps frame after its fixes). A bigger package flies
  its other flights by numbers (the user's rule, §1). As built, only the player's four-ship flies live until the
  package lead exists (§9.3, §9.4 item 1).
- Another package flies live when its route comes within a set distance of the player's planned route within a set
  time of his (proposal: 150 km and 15 minutes, inferred from the AWACS picture's reach).
- The sites, launchers and targets near the planned route are placed live in the state the war left them.
- Inside the bubble nothing is rolled: what happens in the flight is what happened.

### 7.4 Results written back

- From the flight's recording: each enemy unit's fate by its campaign id (destroyed, damaged, untouched), our jets'
  fates (landed, lost and why, ejected), the stores spent, the fuel. Today's combat record counts the player's kills by
  type; the campaign needs every unit by id, from every side, including the AI flights' work ([storage.md](storage.md)
  §5; gap in §9.4).
- The player's flight's lost jets and their crews leave its squadron, whatever its task. By numbers (§7.2) a CAP
  over Israel passes no site, so its other flights lose none.
- A jet that ejected or was shot down: the pilot is missing; the next day's intel says rescued, captured or killed
  (inferred; rescue is not modelled).
- A flight the player quits before its end, with the jet whole, does not count as flown (the user, 6 December 2026:
  "no"): nothing of it is written back, and the day stays open on the same flight (inferred), as a quit mission is not
  logged today.

## 8. Winning and losing

Each campaign's record holds its goals. For Epic Fury (the numbers are inferred and tuned in play):

- **The length:** the war runs to its last day, day 40 (the ceasefire, §3). Meeting the goals early does not end it:
  in the real war Iran fired to the end. Only a war with nothing left standing to strike ends before day 40.
- **Won:** on the last day, the record's goals met: the air defences broken (0.8 of the sites), the launchers cut by
  0.6 of their start (the IDF counted about two thirds by 11 March[^alg-launchers]; the share at the ceasefire is
  open), command 0.6 and production 0.5 struck.
  The day's results say how close each goal is.
- **Lost** when any of these happens:
  - the home front takes more damage than the record's limit (§15.4);
  - the IAF loses more jets or crews than the record's limit;
  - the last day comes with the goals unmet.
- **The player's own loss:** "the campagin continues, it is logged in your logbook" (the user, 6 December 2026). The
  campaign goes on, the loss stays in his pilot log, and he flies the next day's pick as before (inferred).

## 9. Where the code goes

### 9.1 The core: Rust

Game logic is in Rust; Godot wires and draws.

- **The crate** `crates/iaf-campaign` (built 7 December 2026). Pure Rust, no Godot, tested headless
  (`crates/iaf-campaign/tests/campaign.rs`: 40 days resolved, the same seed the same war, the state through its JSON,
  the picks and refusals, the map rule; `crates/iaf-godot/src/campaign.rs`: every day of two wars, every flight that
  can be picked, its mission compiled and its result written back). Its parts, all built (the mission writer and the
  results reader 8 December 2026):
  - the record's reader;
  - the state;
  - the planner (§7.1) and the resolver (§7.2);
  - the bubble's pick (§7.3);
  - the package-to-mission writer (§9.3) and the results reader (§7.4);
  - the enemy's turn and the goals;
  - the map check (§11.7): one rule, whether the campaign's terrain is installed, that the Campaign card, a day's
    start and a saved campaign's load all call.
- **Time, not days, at the core.** The state carries a clock in seconds; every change is an event with a time. The day
  is the planner's cadence in a day-by-day campaign, not a field the core is built around. This is what lets the
  real-time campaign reuse the same state, planner and resolver (§12).
- **The resolver reads the existing records:** the sites' ranges from `crates/iaf-ai/src/site.rs` and the threat
  records ([threats.md](threats.md#7-the-records-drafts) §7), the weapons from `modern-iaf/data/db/weapons`, the jets from the
  aircraft definitions.
- **No compiler step:** the records are in the library (§5), so no stamped step and no asset; a change to a record
  is a rebuild of the library. The built resolver counts the standing sites in a target's area (the record's
  `rules.loss_per_site`); reading the sites' reach from `site.rs` and the threat records is phase 8's tuning.

### 9.2 Saving: the pilot log database

- The table `campaigns` in `user://modern-iaf.sqlite` (built: schema version 10, `pilot_log.rs` `campaign`,
  `set_campaign`; [storage.md](storage.md) §5): pilot, campaign id, status (in_progress, won, lost), the day, the
  state as JSON text, updated. One row per pilot and campaign, so several campaigns run at once; a pilot's delete
  takes its rows.
- The state is saved after each step of §7 in one transaction, so a crash loses at most one step.
- Each campaign sortie stays a row of `sorties` with its debrief and combat record; it also names its campaign and day
  (a new column, inferred).

### 9.3 The GDScript side, and a package as a flyable mission

- A gdext class (`IafCampaign`) in `crates/iaf-godot` answers the screens: the campaigns and their states,
  the day's ATO, a flight's briefing data, the refusal line for a pick, the day's results. The screens draw what it
  answers.
- **As built (8 December 2026):** `State::mission` writes the picked flight's readable mission from the war as the
  flight takes off (`State::project`: the packages whose TOT comes before its take-off, and the suppression flights ahead of it in its
  area, flown by numbers on a copy;
  each flight draws from its own seed, so they resolve the same again after the flight). `IafCampaign.mission`
  compiles it in the game with `sim::compile_mission` into the records' folder (`campaign/campaign_day.json` and
  `.sim.json`, menu id 2190; no stamp), adding the field elevation and runway from the base's file, the tanker's
  track in the engine's frame and the units its flight places (`sim.range`: `flight/range.gd` stands them, each with
  its campaign id). Every reader of a readable mission asks `Settings.readable_mission`. It holds:
  - `start`: the player's four-ship cold at its squadron's base (parking);
  - `route`: the tanker's track (when the package has a tanker), the push point (`rules.push_km` short), the target
    steerpoint, the descent point 100 km short of the base (`DESCENT_KM`, inferred; a home leg flown at the landing
    waypoint's 1,500 m used up an F-16I's reserve short of the base) and home, at `rules.route_alt_m` and the planner's
    `strike_kmh`, so the target is reached at the TOT;
  - `campaign`: every unit still standing in the target's area by its campaign id, each at its target's own
    `places` when the record gives them (an airbase's shelters), else `rules.spread_m` apart: the sites
    by their air-defence kind (the record's `unit`), the rest by their unit record (`target_tel`, `target_radar`,
    `target_building` and `target_af_command` for the command posts, `target_plant` and its Khojir and Isfahan ones,
    `target_shelter`; their models §16.10); the sites stay
    silent until the jet is within one and a half times their search reach, as the range's (inferred);
  - `tanker`: a KC-46 on the route `rules.tanker_track_km` from the base, its course along the route;
    a jet listed in `rules.tanker_home_km` refuels there again on the way home (§7.1), and its briefing says so;
  - `loadout`: the record's `loadouts` for the task and jet; a strike needs an air-to-ground store (the one load
    rule, `briefing.rs mission_arming`);
  - `time` (the take-off less the taxi), `date` and `weather` (the record's "cloudy" flies as `light`): the day's;
  - the briefing in both languages; day 1's names the prologue as the story's start (§13.4).
- **The live bubble as built:** the player's four-ship and its target's area. The package's other flights and every
  other package are resolved by numbers: an AI-led blue strike flight needs the package lead (§9.4 item 1). Those
  flights also strike units of the player's area by numbers (the area's SEAD package, the second element), in TOT
  order with the player's flight: a unit they destroyed first is a miss for the player's flight. A unit's fate
  follows whichever came first.
- **The end and the results as built:** `flight/campaign_day.gd` gives Rust the flight's facts each second; the
  flight ends when the jet has flown and is stopped on the ground, or is lost (`iaf_campaign::sortie_over`). Then it
  hands Rust each placed unit's parts and the parts destroyed, and the flight's jets: `State::resolve` writes them
  into the war in TOT order (a unit with half its parts or more destroyed is down; a lost jet's crew is missing),
  every other flight by numbers, and `iaf_campaign::debrief` gives the sortie's record (its targets' units down, its
  jets lost; Debrief · Campaign). Its debrief opens; its Back opens the day's results. Whatever ends the flight
  writes the day first (`close_records`), a lost jet left from the pause menu included; a flight left with the jet
  whole writes nothing and the day stays open.
- The briefing, the Loadout screen and the debrief are the existing screens, fed by the generated mission.

### 9.4 What is missing (listed, not planned as built)

From the status rows of the AI plan, the avionics plan and the research pages:

1. **The package lead** ([ai-plan.md](ai-plan.md) K1, Planned): timing, push, roles and abort across flights.
2. **Placing the enemy from a mission:** the sites, the network, the drones, the convoys and the enemy flights are
   reached through dev hooks and the training ranges only ("Just isn't reachable by mission yet", K5–K7, K14). A
   campaign day places its area's sites and, with a standing S-300 battery, the S-300's network (its search radar
   and command post beside the battery, inferred; built 10 December 2026). The battery fires from 180 km on a Baz at
   7,600 m, and from 37 to 31 km on the Adirs with their bombs. The Baz's strike of day 2 on Tehran meets it on 14 of 50
   drawn wars, when the Adirs ahead have not put it out
   ([../../docs/ai.md](../../docs/ai.md) §15.1). The campaign screen lists the S-300 among the flight's threats and the
   briefing names the Adirs ahead; that the battery still stands, the player learns from the RWR only (open: a call
   from the AWACS). A day whose target is in Tehran meets a
   pair of Yak-130s on a counter-drone patrol over the city (the record's area `patrol`; built 10 December 2026): put
   in the air on its station as the player's jet comes within 200 km, on the area's network, with two R-73s each and
   no radar ([../../docs/ai.md](../../docs/ai.md) §18.5). The convoys are the launchers (item 4); no other enemy flight
   has a source (§3).
3. **Flight tasks:** a flight's task is one of training, CAP, strike or escort (`flights.rs` `TASKS`). Missing:
   - suppression of air defences and the launcher hunt in a kill box: a campaign's tasks (`sead`, `hunt`), each
     flown as a strike flight (the mission's `start.task`); a launcher group is hunted by the squadrons with the
     `hunt` task, laser bombs and the targeting pod aboard (built 10 December 2026);
   - the tanker and the AWACS orbit stay a mission's support, not a flight's task: only the player's four-ship flies
     live (§17 phase 6), and a day's mission places the tanker on its route and the AWACS on its station;
   - CAP against drones over Israel: built for a defensive day's station four-ship (10 December 2026, §14).
4. **Launchers:** the TEL's record and model are built (§16.10); its behaviour on a day's mission (built 10 December
   2026, [../../docs/ai.md](../../docs/ai.md) §29): hidden in its missile base's tunnel (unseen and out of reach), out
   across country to a launch point 4 km toward Israel, the set-up, the launch (the boost's flame and smoke) and back,
   from 30 minutes before the TOT, one after another (the first launch about the TOT); a launch seen does not add to the day's salvo (the resolver's
   numbers stand). The set-up moves the model (§16.10 "The set-up"): the erector raises the missile upright on its
   stand, lowers back empty, the missile fires from the stand and the stand folds up before the drive back.
   The numbers (built 13 December 2026; inferred): Epic Fury's five launcher groups hold 80 launchers each, about 400 in
   all[^ynet-hunt]; each standing launcher fires 0.033 missiles a day (the day's salvo). A hunt's four-ships all search
   the group's kill box; a jet finds at most two launchers a sortie, fewer as fewer are left (the last ones hide best),
   and kills each found with the record's `kill` chance. A day's mission stands the launchers the picked flight can
   kill (two a jet) out of their hides.
5. **Hardened and underground targets:** the airbases' hardened aircraft shelters (`target_shelter`, built 10
   December 2026) are hard: the record's `hardness_m` 1.0 (reinforced concrete; inferred:
   NATO's shelters were built for a direct hit by a 500 lb bomb, Iraq's to a higher standard[^wphas], and in 1991
   most 2,000 lb guided bombs burst in the soil between the outer slab and the roof, often enough to make the shelter
   unusable[^gwapshas]). The shared blast rule (`mission_runtime.gd` `area_damage`, `iaf_ai::damage::hard_share`;
   [../../docs/damage.md](../../docs/damage.md) §4.1) gives a penetrator that lands on the shelter (within its record's 19.5 m box, its width;
   where a row's boxes overlap, the nearer shelter) and reaches its hardness 2 × its power and any other burst 0.25 × (inferred): one GBU-31(V)3 (the BLU-109, 1.22 m) or GBU-28 (6.7
   m; [../../docs/real-weapons.md](../../docs/real-weapons.md) §1.6) puts a shelter out at every AI level and destroys
   it at Expert, a GBU-31 or Mk 84 takes four to five hits. A strike on the airbases carries the GBU-31(V)3
   (`loads` / `loadouts` `strike.airbases.<jet>`, the F-35I's from its bays as the F-35A's[^f35ablu]). Bunkers and
   underground sites are not built; the command posts and plants are drawn (§16.10) but take damage as any unit.
6. **Every unit's fate by id** in the recording, for every side and for the AI flights (§7.4).
7. **A mission's air start:** a mission starts at parking or on a runway; Scramble has an air start, missions do not.
8. **The terrain beyond the box:** merged (option E, §10.4). The Iranian targets and sites stand at their own places
   (built 10 December 2026): each target's `lat`, `lon` in the record, sourced per target (`sources` `places.<id>`): the
   missile bases from Alma's list of 25 bases[^alma], the S-300 near Tehran from GlobalSecurity's SA-10 list
   (second-hand)[^gs-ad], the Khojir missile plant[^wp-khojir]; the sites and radars with no place found stand at the
   nearest airbase[^ourairports] (inferred: an airbase keeps its air defence). The command posts and the drone and
   Isfahan plants are open and stand in their city (inferred). The Iranian airbases' shelters (built 10 December 2026),
   each at its own place (the target's `places`): Isfahan's row of four at OpenStreetMap's outlines'
   centres[^osm-shelters], 19.5 × 34.6 m each and 21.3 m apart along 123°, with the narrow gaps the imagery shows, the
   doors toward the taxiways that reach the row from the south-west, Mehrabad's four from buildings of a shelter's size
   there (that they are hardened shelters inferred), Tabriz's and Nojeh's (Hamadan) a row of four 21.3 m apart (as
   Isfahan's) beside the main runway[^ourairports] (inferred); Kermanshah's airbase is left out (no source names a strike on its shelters). A base's standing shelters take its first places (the
   war keeps a count, not which shelter fell). The set comes after the launchers and command and before production
   (§7.1); it is not a goal of the war (§8). Not started: the roads (an OpenStreetMap extract of Iran: a download).
9. **Stand-off weapons of the war** without a record: Rampage, Air LORA, ROCKS (2025's list[^fpri]); SPICE 1000 / 2000,
   Delilah, GBU-31 / 38 / 39 have records.
10. **The F-15I as the player's jet:** built (the user, 20 December 2026: "think how we can add F15I into the current
    campagin"): 69 Squadron's four-ships at Hatzerim are the player's in its strike and hunt packages, with their loads
    (`loadouts` `strike.airbases.f15i`, `strike.f15i`, `hunt.f15i`; [weapons.md](weapons.md) §10). The loads carry no
    AIM-7M: each carries the two 610 US gal tanks for the range to Iran, and the TO allows no AIM-7 with a tank aboard
    (weapons.md §10); the Loadout screen refuses that load the same way, naming the tank to take off.
    The Baz four-ships of 133 and 106 Squadrons are the player's in the strikes in the same way (the user, 28 December
    2026: "GBU-31 strike missions for the two Tel Nof Baz squadrons"; `strike.f15c`, `strike.airbases.f15c`; §7.1).
11. **Rescue of a downed crew:** not modelled.
12. **The record of the debrief:** a campaign flight's goals and the day's results on the debrief.
13. **The prologue's leftovers:** the ballistic missile's re-entry light, the debris chance, an AI-led flight's own
    CAP orbit (§13.3, §16.8).

## 10. The map problem

Today's theatre is a box in UTM 36N, about 33.1–36.8° E and 29.4–34.0° N, 347 × 511 km
([terrain.md](terrain.md) §2). Tehran and Natanz are about 1,600 km from Nevatim, Tabriz 1,283 km and Kermanshah
1,180 km (geodesic, PROJ's `geod`, 5 December 2026); the press gives 1,500 km and flights of 1,800–2,000
km[^n12-telnof][^walla-sorties]. The user asked of the push-point option (5 December 2026): "How would you fly if the
middle is missing?", and then for the full cost of every option, a whole-route option (D) included. He chose E
(6 December 2026). The table of §10.4 is what was weighed.

### 10.1 The frame

The world's frame is UTM zone 36N (central meridian 33° E): engine X and Y are the easting and northing
(`crates/iaf-avionics/src/frame.rs` `utm36n`; about 20 source files use it). The flight moves in grid headings: over
Israel the grid is turned by about 1° from true north, and the airbases' runway headings are converted for it
(`sim_bases.rs`). The instruments show true headings (`frame::convergence`, [terrain.md](terrain.md) §18.3). Measured with PROJ 9.9 (`proj -V`, `geod`) on 5 December 2026:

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
point, so the instruments show the true heading (grid heading plus the turn: one function of the position,
`frame::convergence`). The scale cannot be corrected that way: the flight model, the sensors and the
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

The estimates made before the choice: download sizes measured (§10.2); the output, times and frame figures inferred
unless marked. E's measured figures follow the table. "Coarse" is 64 m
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

**Disk.** The laptop's free space is under what a tile download must leave free
(`imagery_run::S2_KEEP_FREE`), so the map is downloaded and built on the build machine and only the output is copied
to the laptop. The sources stay on the build machine.

**Decided: E, with the 64 m coarse colour** (the user, 6 December 2026: "yes"). The whole sortie is flown, from the
take-off at home, through the tanker over Iraq, to the target and back, with the ground under the jet all the way; no
frame switch; today's theatre is not built again. The scale is 2–4 % too large over Iran (1.4 % on the whole route).

**E as built** (Approvals item A167, merged as an optional setup step; measured 6 December 2026):
- **Sources:** 15.1 GB in `assets/source` on the build machine (the WorldCover windows are stored as Cloud-Optimised
  GeoTIFFs with their own overviews, so they take more room than the 9.0 GB estimated for the range reads).
- **On disk:** 805 MB with the buildings' 161 MB (the estimate was 0.46 GB).
- **Build:** 33 min on the build machine, from nothing on disk.
- **Frame time** on the Iris Xe laptop (1920 × 1080, every setting on): 14–20 ms of GPU time over the map, against
  21 ms over Israel.
- **Its look** (merged): relief, rock and snow by date on the ground; 2.6 M buildings from OpenStreetMap and
  Microsoft in the target towns; city lights at night. The showcase's town shots over Tuyserkan and Hamadan are
  taken at the shot's place.
- **Its water and main roads** (10 December 2026, [terrain.md](terrain.md) §18.2, §18.6): the Caspian, Lake Urmia and
  the other lakes and reservoirs are water in the map's own surface types, made from its heights; its main roads, whole
  across the target areas and the ground between them, answer the convoys' routes and the road queries.
- **True heading** (built 10 December 2026): every heading and bearing shown or spoken reads true, and the sun
  and the moon stand at the camera's place ([terrain.md](terrain.md) §17, §18.3).
- **Origin re-base** (built 10 December 2026): the scene frame's origin follows the jet, so the kept positions stay
  within 70 km of it (a 32-bit step of 8 mm) all the way to Iran ([../../docs/rendering.md](../../docs/rendering.md)
  §11).
- **Still open:** the GM picture east of the theatre.

## 11. The screens

All screens reuse the front end's patterns ([front-end.md](front-end.md) §1–§2):
- the top bar with its breadcrumbs and the pilot;
- the H1 title and the Sub line;
- the cards of the Missions screen and their "Coming soon" / "בקרוב" chip;
- the list rows and the side panel of a phase's lessons;
- the footer with Back (Esc);
- the mirrored layout in Hebrew;
- the briefing, the Loadout screen and the debrief.

The Campaign screen (§11.1) and the day (§11.2–§11.3), as mocked (English and Hebrew, Heebo, the front end's
colours), are approved: Approvals item A165 (the user, 6 December 2026: "A165 approved"). The mock pictures are on the
review page. The day's results (§11.4) is mocked the same way and approved: Approvals item A168 (the user, 6 December
2026: "approved"). The three screens are built (`modern-iaf/menu/campaign_page.gd`, [front-end.md](front-end.md)
§2.3).

### 11.1 The Campaign screen (the Campaign card opens it)

- **The title** Campaign / מערכה, its Sub line "Pick a campaign".
- **One card per campaign** (the Missions card's look): number, title, the theatre and the type on one Small line
  ("Iran · Day by day"), and at the foot the player's state: "Not started", "Day 4 of 40" with the Training card's bar
  (the days gone of the war's length), "Won" or "Lost". A campaign without content is greyed with "Coming
  soon" / "בקרוב" (the existing pattern; the user, 6 Dec 2026: "not יגיע בהמשך but like the other בקרוב, also in
  english - use the same term"). The Near future card shows it.
- **Syria 2025 and Gaza stay off the screen** (the user, 5 Dec 2026: "For now, remove Gaza and Syria from public
  screens"). They have no card: the row keeps the Missions screen's four columns, and the columns after the last
  campaign are clear. Both campaigns stay in the internal plan (§5) until the user says otherwise.
- **The campaign panel** under the cards, for the focused card: the day and the date; the goals' progress,
  each a bar; the losses as counts (jets, crews) and the home front's damage. A campaign not started shows its length.
- **The campaign's description** on the panel, under the day or the length: a general story line of two sentences,
  wrapped to two or three lines at the normal text size, with no days, dates or mission names (the user, 6 Dec 2026:
  "no I means in the campagin description"; "just give a general description, something like 'Israel in the joint
  effort against Iran, 2024-2026' or something"; "no no, rephrase it to something a bit longer"). Epic Fury's:
  "From the night Iran's drones and missiles filled Israel's sky to the strikes deep inside Iran. Israel's part in the
  joint campaign against Iran's missiles, air defences and command, 2024–2026." / "מהלילה שבו כטב"מים וטילים מאיראן
  מילאו את שמי ישראל ועד התקיפות בעומק איראן. חלקה של ישראל במערכה המשותפת נגד הטילים, ההגנה האווירית והפיקוד של
  איראן, 2024–2026." "Day 4 of 40", the days bar and a campaign not started's "40 days" stay as approved.
- **The footer:** Back (Esc), and at the inline end Start over / התחלה מחדש (secondary) and Continue: Day 4 / Start (primary).
  Start over restarts the picked campaign from day 1, and asks first when one is in progress (the Reset log modal's
  pattern). The user, 6 Dec 2026: "then 'new campaign' should be start over".
- **The jet:** a campaign is not tied to the Hangar's jet (the flight picked sets the jet); its card shows on every
  jet's Missions screen and leads to the same campaign (the user, 6 December 2026: "yes").

### 11.2 The day: the ATO

- **The title** "Day 4" / "יום 4" with the date; the Sub line the day's weather and the war's one-line state.
- **The map** (the briefing map's look): a route sketch in the side panel: the theatre with the known targets and sites, the routes of
  the day's packages, the player's pick highlighted.
- **The list** at the inline start, the lessons list's rows grouped by package: each package a header (its task and
  target area: "Strike · Kermanshah" / "תקיפה · כרמאנשאה"; the header itself needs no word for package),
  its TOT, and each flight a row: callsign, jet, count, task, base, take-off time.
- **The side panel** on the focused flight: its task, target, route length, tanker, the threats on its route, its
  loadout's summary and whether the flight can fly (the refusal line when not).
- **The footer:** Back (Esc), Briefing, Fly. Fly is the briefing's Fly. Arming is reached from the briefing only (the user,
  6 Dec 2026: "arming button inside briefing, no need to put it outside also").
- **Hebrew days in running text** are ordinal words: "נראה ביום השלישי", not "ביום 3" (the user, 6 Dec 2026: "not נראה ביום 3
  but נראה ביום השלישי"). Titles and counters such as "יום 4" and "יום 4 מתוך 40" stay digits.

### 11.3 Picking a flight

A row of the list picks the flight (Enter or a click). The player's flight is always Kidon 1 (the user, 20 November
2026), so the list numbers the picked flight Kidon 1 and the others after it, again at each pick. Only a
four-ship of a jet the sim flies can be picked (the role is a four-ship's lead); the other rows (pairs, the tanker)
are dimmed, with no click and no focus, as the Hangar's coming jets. The Loadout screen offers what the base's stock holds; a store out of stock is greyed with the reason
on one line (the one load rule). The briefing is the existing one, fed by the generated mission.

The player's flight is marked on the day and the day's results by the pilot's initials ("NG" / "נג"), the top bar's
round avatar at a small size, after its callsign, and in the day's Sub line before it. The mark needs no word, so it is
the same in both languages and gender-neutral in Hebrew; a helmet icon and the row's highlight alone were weighed
(`mark_compare.webp` on the review page): the icon is unreadable at row size and the highlight alone also marks the
focused row. The user, 6 Dec 2026, of the "שלך" chip: "isn't good mark, try to find something better".

### 11.4 The day's results

After the flight, a new screen (approved, A168; mocked in English and Hebrew, `results_en.webp` and `results_he.webp` on
the review page). Its parts are the existing patterns: the top bar, H1 and Sub line, the day's list rows, the side
panel, the Campaign screen's goal bars and loss rows, and the footer.

- **The title** "Day 4: results" / "יום 4: סיכום"; the Sub line the day's headline ("Kermanshah's launchers hit; two
  salvos at Israel").
- **The list** at the inline start: the day's packages in the day screen's grouping, each target a row with its result
  (destroyed, damaged, missed), the player's flight marked by the pilot's initials (§11.3).
- **The side panel:** a small map of the day's targets, each marked hit or missed (the day's route sketch);
  under it our losses as counts (jets, aircrew missing), the home front's damage bar and the intercept stock per
  system (Arrow, David's Sling, Iron Dome) as bars.
- **The enemy's day:** one block under the list: the salvos at Israel (launched, intercepted, landed), the sites
  repaired and the launchers that moved.
- **The footer:** Back (Esc) and the primary "Continue: Day 5" / "המשך: יום 5", the Campaign screen's Continue
  pattern.
- A won or lost campaign ends on this screen with the outcome, then the Campaign screen shows "Won" or "Lost".

### 11.5 The flow

The Hangar → Missions → Campaign (§11.1) → the day (§11.2) → a flight → the briefing (Arming ↔ the briefing) → Fly → the debrief → the
day's results (§11.4) → the next day (§11.2). Esc goes one step up, as on every screen. The breadcrumbs: Hangar · the
jet · Campaign · Epic Fury · Day 4.

### 11.6 The screen's choices, decided

Approved with the mocks (A165, the user, 6 December 2026: "A165 approved"):

1. Cards with a panel under them (not a list with a side panel).
2. The card's bar shows the days gone of the war's length; the goals are on the panel.
3. Start over and Continue in the footer.
4. The near-future card's title "Near future" / "עתיד קרוב" until its story exists.
5. Syria and Gaza: no name and no card on any screen (the user, 5 and 29 December 2026).
6. The day's map: a route sketch in the side panel.
7. TOT on the Hebrew screen is זמ"מ.
8. The picked flight renumbered Kidon 1 at each pick.
9. Only four-ships of a flyable jet can be picked; the rest dimmed.

### 11.7 Without the campaign's map (decided)

The user, 6 December 2026: "btw you can't play the campagin if the map isn't downloaded, ja?" Epic Fury's days fly
over the route map (§10.4), an optional download in Setup. By CLAUDE.md's rule, the campaign is refused where it is
started, and the screen says why in one line. Approved on the Approvals page (A168, 6 December 2026), as mocked in
`nomap_en.webp` and `nomap_he.webp`:

- **The card** shows a "Map needed" / "נדרשת מפה" chip at its foot, the chip pattern of "Coming soon".
- **The panel** under the cards says the one line, in the screen's normal text size: "The first mission flies now;
  day 1 needs the Epic Fury map: add it in Setup" / "המשימה הראשונה זמינה עכשיו; ליום הראשון נדרשת מפת שאגת הארי:
  להוסיף אותה בהתקנה". The card is too narrow for it at that size, so it sits on the panel.
- **The footer:** Start stays the primary button and starts the prologue; Open Setup / פתיחת ההתקנה is the secondary
  button and opens the setup wizard with the map's row ticked.
- **The prologue** (The Great Drone Night) flies east of Israel on today's map, so it plays without the route map;
  day 1 asks for the map.
- **A saved campaign** whose map was removed later keeps its state; its Continue is refused with "Needs the Epic Fury
  map: add it in Setup" and Open Setup.
- **One check, in Rust** (§9.1): the card, a day's start and a saved campaign's load call the same rule; the
  campaign's record names its terrain ids (§5).

### 11.8 What the mocks left open, as built

The states the approved mocks do not show, built by the screens' existing patterns (7 December 2026):

- **Not started, the map installed:** the panel's left column only (Not started, 40 days, the description); the
  footer Back and Start. **Won or lost:** the card's foot and the panel's figure say "Won" / "Lost"; the footer Back
  and Start over.
- **The Missions screen's Campaign card:** open, no line at its foot (as Scramble's).
- **The day:** the focus moves the side panel; Enter or a click picks. A flight that cannot fly shows the refusal as
  the side panel's last line, in amber, and Briefing and Fly are greyed.
- **The results:** a Repairs or Moves row with nothing to report shows "—" (the side panel's empty value).
- **Hebrew days above ten** in running text are ordinal words too: ביום האחד עשר, ביום העשרים ושלושה.

## 12. The near-future campaign: a real-time war (direction only)

The user: "next campaign (futuristic, need to find a background story) will be full blown dynamic". Its story is
"not important yet" (the user, 6 December 2026). What it adds on top of Epic Fury's core:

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

## 13. The prologue: 13 April 2024

The user, 6 December 2026: "can we do the big drone/missles attack on israel as the first mission in the irian
campagin? in april 25 I think?" The attack was on the night of 13–14 April 2024. On the proposal of a prologue mission
before Epic Fury, he said: "yes and prologe mission is greate". It is the campaign's first mission, titled
ליל הכטב"מים הגדול, in English "The Great Drone Night" (the user, 6 December 2026).

### 13.1 What happened

**Names.** Iran called it True Promise; Israel's defence was Iron Shield, in Hebrew מגן ברזל[^w-apr24].

**Iran's weapons.** The IDF's spokesman gave 170 drones, 30 cruise missiles and 120 ballistic missiles; other counts
run from about 320 to more than 350[^w-apr24]. A Ynet analysis from Israeli official figures gives 185 Shahed-238 (jet)
drones, 36 cruise missiles and 110 Kheibar Shekan ballistic missiles[^ynet-zero]. Iranian state TV named the
Shahed-136, the Emad and the Paveh cruise missile; IRGC-linked channels named the Shahed-238 at about 600
km/h[^aj-tp]. The Shahed-136, a probable Paveh and an Emad were identified from video and debris[^avi-videos]. The
ballistic types also named are the Ghadr-110 and probably the Shahab-3B (an analyst quoted by Wikipedia)[^w-apr24].
The types' shares of each count are **open**.

**Other fronts.** Groups in Iraq and Yemen launched drones; Hezbollah fired about 40 rockets at the Golan[^toi-watch].

**The timing** (Israel time; inferred from the live blog's British times plus two hours, give or take an hour: the
blog's own labels disagree)[^tel-live]:

| time | event |
|---|---|
| about 23:20–23:30, 13 April | the IDF: drones launched from Iran, "several hours" to arrive[^tel-live] |
| about 00:30 | drones reported flying low over Iraq; Iranian TV: about 50 minutes over Iran, then toward Jordan[^tel-live] |
| about 02:00, 14 April | the ballistic missiles: dozens of launches, Arrow intercepting; explosions over Jerusalem (the second second-hand)[^tel-live][^w-apr24] |
| about 05:50 | US officials: the attack lasted about five hours and is over[^tel-live] |

A drone's flight took more than 8 hours (N12)[^mako-8h]. The ballistic missiles flew about 12 minutes (inferred from
their range; open).

**The routes.** Over Iraq, Syria and Jordan[^w-apr24]. US and UK jets downed drones mainly over Iraq and Syria, near
their border[^ynet-zero][^tel-live]; Jordan's on the Jordanian side of the Jordan Valley, heading toward Jerusalem
(second-hand)[^arab-news]. Shelter orders went to Nevatim, Dimona, Eilat and the Golan[^pbs-hours].

**What the IAF flew.**
- "Dozens of aircraft" were in the air. The IDF first said "more than ten" cruise missiles were downed by its jets
  outside the borders, then 25 of more than 30 (IDF transcripts, second-hand)[^gs-idf]. Both figures are quoted here,
  not reconciled.
- F-15Is with AIM-7, Python 5 and AIM-9L; F-35Is took part, some with no external stores; the IAF's videos show the
  targeting pod tracking a drone, then the missile's hit[^avi-videos].
- F-15s and F-16s with Python 5 were among the "dozens of aircraft"[^bd-f35]. Tel Nof's F-15 squadrons were tasked to
  intercept with Python 4 and 5 (second-hand)[^mako-telnof].
- Eitam, Shavit and Oron aircraft flew; an Oron pilot of 122 Squadron: "המטרה הזו בדרך. אנחנו צריכים להוריד
  אותה"[^maariv-oron].
- **Open:** squadrons and kills by jet, the CAP stations' places, and helicopters against drones that night. No named
  F-35I kill from this night was found; the F-35I's known drone kills are from March 2021 and its cruise missile from
  Yemen in November 2023[^ynet-array].
- 140, 116 and 117 Squadrons fly the F-35I from Nevatim[^bd-f35] (a base fact, not a claim about that night).

**What Arrow took.** Arrow 2 and Arrow 3 took the ballistic missiles; David's Sling made its first ballistic intercept,
one missile[^ynet-zero]. Videos show intercepts above the atmosphere (as reported)[^avi-videos]. Four (Hagari) or five
(a US official) ballistic missiles hit Nevatim, damaging a C-130, an unused runway and stores; the base kept
working[^bd-f35][^w-apr24]. At least nine got through in all[^dawn]. A girl of seven was badly hurt near Arad; no one
was killed[^w-apr24].

**The allies.**
- **US:** more than 70 drones by US aircraft[^toi-watch]. 335th Fighter Squadron's F-15Es flew a CAP across Iraq, east
  to west, about 430 miles long; its four-ship downed 6 drones in about 45 minutes, the squadron about two dozen, with
  AIM-9s; the 494th's F-15Es and F-16Cs flew too[^afa-335]. USS Carney and USS Arleigh Burke downed 4–6 ballistic
  missiles with SM-3, its first use in combat[^usni-sm3]; a Patriot at Erbil downed one[^toi-watch].
- **UK:** Typhoons from Cyprus downed drones over Syria and Iraq, 10–20 by unnamed sources (second-hand)[^irish-typhoon].
- **France:** intercepted over Jordan at Jordan's request (Macron, 15 April), Rafales in Jordan (second-hand)[^atalayar].
- **Jordan:** its jets downed "dozens" (second-hand)[^tribune-jordan].
- **Saudi Arabia and the UAE** shared radar tracks through the US centre in Qatar (second-hand)[^toi-gulf].

**The night.** At Mizpe Ramon the moon was a 28 % crescent and set at about 00:31 on 14 April[^mooninfo]: the drones
came under a low crescent, the ballistic missiles in a moonless sky. The weather is **open**.

### 13.2 The mission

**Where it fits today's map.** The theatre's box reaches 36.84° E and down to 29.38° N
([terrain.md](terrain.md) §2): Jordan to east of Amman. The Jordan Valley's east side, where Jordan's jets met the
drones, is inside it. The station and the spawn points below are inside the box (inferred from the routes above):
- the CAP station: an orbit over Jordan east of the Dead Sea, about 31.5° N 36.2° E, its axis across the threat's
  line, about 110 km from Nevatim and 60 km inside the box's east edge;
- the threats come in at the east edge (36.8° E) between 30.5° and 32.5° N, on their lines to Nevatim, Ramon and the
  Hermon (Iran's named targets[^w-apr24]); the Yemen drones at the south edge (29.4° N) over the Gulf of Aqaba;
- a Shahed at 50 m/s takes about an hour from the east edge to Nevatim (175 km; inferred).

**The start** (decided, §1):
- **Base and jet:** Nevatim, the F-35I (the user, 6 December 2026: "F-35I, Nevatim scramble"; it flew that
  night[^avi-videos]; its squadrons are at Nevatim).
- **The four-ship:** Kidon 1–4, two elements.
- **The start:** on the runway with engines running, at the scramble (הזנקה), the AWACS (Eitam) sending the flight
  to its station. A mission can start this way today.
- **The hour:** 00:00 on 14 April, under the setting crescent (inferred: the drone wave at the border).
- **Loads**: air-to-air: the F-35I's internal AIM-120s and the gun (some flew clean[^avi-videos]).

**The threats in waves** (the counts are the mission's share of the night, inferred, and compressed: the
real night ran about five hours, the mission about an hour):

| wave | when (mission minutes) | what | the flight's part |
|---|---|---|---|
| 1 | 5–25 | Shahed-136 salvos from the east, in groups of 4–6, on lines to Nevatim and Ramon | the main work: find them low and slow, shoot or gun them |
| 2 | 20–40 | Shahed-238 (jet) and Paveh-class cruise missiles, faster and lower | the hard part: short warning; the AWACS calls them |
| 3 | 35–45 | Kheibar Shekan / Emad ballistic missiles overhead toward Nevatim | not the flight's: Arrow takes them, seen in the sky (§16); the flight stays out of the engagement zone |
| leakers | any time | Yemen drones from the south; whatever the allies missed | the AWACS sends a pair after them |

**The counts** (decided 7 December 2026: the real counts, the player's four-ship one sector of them).
The mission holds the IDF's count of the night[^w-apr24]: 170 drones, 30 cruise missiles and 120 ballistic missiles.
They are split four ways:

| share | drones | cruise missiles | ballistic missiles | what the player sees |
|---|---|---|---|---|
| the player's sector (waves 1a–1d, S, 2a–2d) | 29 | 4 | — | every one flies; the goal counts these only |
| the allies and other IAF flights (waves A1–A4) | 141 | 26 | — | 68 fly in sight of the station (20 + 20 Shahed-136s, 16 Shahed-238s, 12 Pavehs) and are brought down 45–50 km inside the box, east of the border; the rest are down by numbers |
| the US (wave A5): USS Carney's and USS Arleigh Burke's SM-3s, 4–6 missiles[^usni-sm3], and a Patriot at Erbil, one[^toi-watch] | — | — | 7 | none: down by numbers, out of sight over Iraq and Jordan |
| Arrow and David's Sling (waves 3a–3d) | — | — | 113 | 42 fly, each brought down by an interceptor in sight: 3a's 12 Emads by Arrow 3, 3b's 20 Ghadrs by Arrow 2, 3c's 9 Kheibar Shekans by Arrow 3, 3d by David's Sling; the other 71 are the same layers' by numbers |

- **The sector's share** is the waves' earlier counts, which four F-35Is with 16 AIM-120s and the guns can stop
  (inferred). The allies' share is the rest of the night, mostly downed over Iraq, Syria and Jordan
  (§13.1)[^toi-watch][^afa-335]; the split by type is inferred.
- **The cap.** The allies' threats drawn live are capped at 20 + 20 Shahed-136s, 16 Shahed-238s and 12 Pavehs (the
  user, 8 December 2026: "can we have more missles at once?!"). A3's and A4's are launched 10 s apart from 1900 s and
  2040 s, so they are brought down while 3a and 3c are intercepted. With the jet held at the station and no one
  shooting the sector's drones, the most in the sky at once is 96 at 2218 s: 51 drones and cruise missiles, 17
  ballistic missiles and 28 interceptors (`modern-iaf/tests/_prologue_peak.gd`).
  The cap is set by the frame (§16.6): on the Iris Xe that load costs about the same as the earlier bench's peak. The counts
  are not capped: the debrief gives the allies' share in one line ("Allies and other flights: drones / cruise /
  ballistic missiles down"). The allies are not flown (the user, 6 December 2026: "no").
- **The ballistic missiles drawn.** Each one drawn is brought down by an interceptor the player can see, never by the
  last layer alone. The batteries in sight hold the rounds for 42 at two interceptors each (inferred): one Arrow 3 and
  one Arrow 2 battery of eight launchers of six (Wikipedia, second-hand; [../../docs/ai.md](../../docs/ai.md) §27.3),
  96 Arrows, about two thirds of the estimated national stock (§15.2), and David's Sling's 12 Stunners. Wave 3b is
  shown its last 60 s, below Arrow 3's 100 km floor, so Arrow 2 takes it (inferred staging); Arrow 3 keeps two rounds
  for wave 3d. The other 71 are the same layers' by numbers: the barrage of the night compressed into the mission's
  13 minutes (inferred). `crates/iaf-tools/tests/prologue_ballistic.rs` flies the four waves against the batteries
  and holds both rules. 3c follows 3a by 90 s and 3b starts at 2300 s, so 3a's and 3c's missiles and their
  interceptors are in the sky together: 49 at once in that test (21 missiles, 28 interceptors). Packed tighter, the
  batteries' fire channels run out and missiles reach the last layer (tried 8 December 2026: 3c at 2270 s, 3b over
  3a's peak, launches under 5 s apart).

**Goals and grading** (the user, 6 December 2026: "no drone/missle should hit israel"; then "ok"):
- **The goal:** no drone or cruise missile that reaches the player's sector gets through. One that gets through fails
  the goal. Arrow handles the ballistic missiles.
- **Also graded:** the flight home and landed; no time in an engagement zone (§16.7); the weapons spent per kill
  (inferred: an AIM-120 on a 20,000-dollar drone is allowed, but noted).
- **The debrief:** the kills by type; the leakers and where they fell; what Arrow did; Nevatim's damage.

**What the radar does to the plan.** In look-down the radar finds a Shahed only where its speed along the line of sight
passes MTR LO's gate, within about 50° of its nose or tail ([../../docs/ai.md](../../docs/ai.md) §16). So the station's
axis is set along the threat line, the jets meet the drones head on, and the AWACS's calls give the bearing (inferred);
the targeting pod finds them by their heat (§16.3).

### 13.3 What the AI has, and what is missing

Has (`crates/iaf-ai`, [../../docs/ai.md](../../docs/ai.md)):
- the Shahed-136 salvo on a route, at its cruise speed and height, with its dive at the end (`drone.rs`, §16);
- the drones as air entities that our wingmen take as bandits and shoot (`ai_flights.gd` `_bandits` reads every
  hostile air entity; a drone at its end point leaves the fight, docs/ai.md §8.8);
- Scramble's "drones" task: the AWACS sends the flight to a salvo (`free_combat.rs`);
- the AWACS and the Eitam's calls, the four-ship, the night and the goggles.

**Built (7 December 2026, [../../docs/ai.md](../../docs/ai.md) §28):** the mission `great_drone_night` (menu id 2101,
category `campaign`) with its `raid` block ([data-formats.md](data-formats.md) §5): the waves of the script
page as mission data (13: the script's salvo 3c split into 3c and 3d), the Shahed-238, the cruise missile, the ballistic
missiles and the friendly batteries with their interceptors, the leaker goal with the debrief's count by fate and the logbook entry,
the AWACS's calls with the leakers and the south group sent to the element, and the zones' call and
graded time, and the zones on the maps (10 December 2026): the briefing map draws every zone
as a ring with its name, and in flight the zone the jet is in (the one the call names, `iaf_ai::raid` `Raid::zone`)
shows as a red ring on the moving map (the F-35I's TSD, the F-16s' HSD, as a SAM site's) and by name on the DED's CNI
page (`ARROW ZONE`). Nothing hits Israel: the last layer brings down what the batteries miss. The drone is
כטב"ם across the game ([research/radio-terms.md](research/radio-terms.md), the ninth search). The script's four
internal AIM-120s are two in the bays and two on the inboard wing stations: the unit record gives the AIM-120 only the
bays' inboard stations. **The scripted Arrow 3 miss** (the script's salvo 3c, its fourth missile) is wave 3d: one Kheibar Shekan aimed
11 km east of Nevatim, inside Arrow 3's and David's Sling's areas and outside Arrow 2's and Iron Dome's, shown only
its last 75 s, so Arrow 3 tracks it late, near its 100 km floor. Both Arrow 3s miss; once they end, David's Sling
fires at it about 55 km up and brings it down at about 11 km (`crates/iaf-ai/tests/batteries.rs`, which holds the
beat for a show time 3 s either side). David's Sling is fired at a ballistic missile up to 55 km high so that the
Stunner meets it under its 15 km ceiling (§15.1); the battery stands 10 km north of Nevatim. **Not
started:** an AI-led flight's own CAP orbit (the player leads the prologue's flight).

### 13.4 From the prologue to Epic Fury's day 1

The prologue is the campaign's first mission (the user, 6 December 2026), flown before day 1. It carries no state
into the war (inferred: 22 months, the October 2024 attack and the June 2025 war lie between). Day 1's opening briefing
names it as the start of the story.
The October 2024 attack and the June 2025 war could be missions of the same kind later (listed, not started). Whether
it is also offered under Single missions is open (§18).

## 14. Defensive days

The user agreed on 6 December 2026 (§1, the prologue) that Epic Fury also has defensive days: Iran's counter-attacks on
Israel. Iran fired about 550 missiles at Israel in the 2026 war, and the IDF counted 90 ballistic impacts[^ih-summary];
more than 400 missiles had been fired by about 27 March[^jns-0327]. The drones launched at Israel in 2026 are open
(more than 50 intercepted by 2 March[^jns-700]).

**Every day is partly defensive.** Step 7 of §7 runs every day: the launchers still standing fire, and the drones fly.
A day becomes a **defensive day** when the enemy's planned salvo is large: Iran's answer to a big strike, or a salvo
that intel sees coming (inferred).

**As built (10 December 2026):** the planner rolls a big salvo on a day after the first (`rules.big_salvo`: its chance
and its size against an ordinary day's); the expected salvo is the launchers standing times `missiles_per_launcher`
plus the day's drones, both times that size. At `rules.defensive_salvo` or more the day is defensive: one strike
objective instead of two, and a CAP package per station of `cap_stations` (East and North, each with the drones it
meets), each a four-ship on station at a time, in turns of `rules.cap_turn_min` through the CAP window. The turns go
in order to every squadron with the CAP task, the one with CAP as its only task first: in Epic Fury 109 Squadron's
Barak and 69 Squadron's Ra'am (the F-15Is flew the intercepts of 13-14 April 2024 with AIM-7s,
[research/f15i.md](research/f15i.md) §5.1; its CAP load is two AIM-7M, two AIM-120 and four Python 5 with no tank, as
the AIM-7 may not be fired with a tank). Tel Nof's 133 and 106 Squadrons (the Baz) stand in the record with the CAP
task, each a turn after 109's (inferred: Tel Nof's F-15 squadrons were tasked to intercept on 13-14 April
2024[^mako-telnof]). On the other days they take turns on the strikes (§7.1). An ordinary day's CAP of pairs is the CAP-only squadron's. The resolver
fires the salvo the day's strikes left standing; it shares the drones between the stations, and each drone meets one
station's jets with a chance per pair on station (`1 − (1 − cap_kill)^pairs`). An ordinary day keeps its one CAP of
pairs.

**The CAP four-ship's mission (built 10 December 2026):** a station's four-ship can be picked and flown. Its mission is
the prologue's flow (`raid`, §13.3) written from the war: the station's record (`cap_stations[].raid`: its station,
border, Iron Dome battery and last layer; East is the prologue's sector, North a Golan station with the Golan's line
added to the border and an Iron Dome battery beside Ramat David; inferred), the jets cold at their base, and the day's
drones the station meets in this turn (its share of the stations and of the turns, 4 to 30; inferred) as salvos of
Shahed-136s from the station's `entries` to its aim, the AWACS's leaker call naming it (`nevatim`, `ramat_david`).
The day ends with the raid's flow: the sector's drones and those that passed it go back to the war, so that
station's row counts the flight's kills and the station's other turns by numbers. A station without a mission in
the record is refused at the pick (`cmp_refuse_task`). Not started: the alert pairs and the located launchers (item 4
below).

**How the ATO planner plans it** (proposal):
- **The expected salvo:** the launchers known standing, their missiles and the drones' stocks give the size and the
  hour (intel's estimate, with its uncertainty: §6.1).
- **CAP stations (DCA):** each station is an orbit across the threat's route, east (over Jordan, toward Iraq) and north
  (the Golan, toward Syria), inferred from the 2024 routes (§13.1). A station needs enough four-ships in turn to cover
  the salvo's window (the jets' time on station from their fuel; a tanker slot lengthens it).
- **Alert pairs (הזנקה):** pairs on the runway at the bases, scrambled on the AWACS's call to a leaker (the game's
  Scramble, "הזנקה", is this; the press: "הזניקו מטוסי קרב… שיירטו אותו"[^ynet-array]).
- **The trade:** every jet on CAP is a jet not striking. The planner weighs the expected home-front damage saved
  against the strike's value (inferred), so a defensive day plans fewer strikes. The day's screen shows the CAP flights
  as packages of their own ("CAP · East" / "פטרול · מזרח").
- **The player:** may pick a CAP four-ship as any flight. Its mission is the prologue's (§13) with the day's salvo, the
  day's ground air defence (§15) and the day's stocks.

**How the resolver works it out** (proposal; the numbers in the record, each sourced or inferred):
1. Each drone and cruise missile crosses the CAP stations on its route. Per station, a chance to be killed from the
   jets on station, their missiles left, the night and the target's height (inferred). In June 2025, more than 99 % of
   drones were intercepted[^mod-rl]; the starting chance is set so a full CAP and the ground layers together give
   about that (inferred).
2. What passes the CAP meets the ground layers (§15.3). Ballistic missiles meet only the ground layers.
3. What passes every layer lands: home-front damage by its warhead and aim point (§15.4).
4. **The answer:** the launchers that fired are located with a chance (they had to stand up and fire; inferred from
   §3's hunt), so the next day's ATO plans launcher hunts against them.

## 15. Israeli air defence in the war state

The Air Defence Array (מערך ההגנה האווירית) is part of the IAF: "חיל האוויר, ובתוכו מערך ההגנה האווירית, פרוס מדרום
לצפון"[^ynet-array]. In the campaign it is part of the war state (§6), with its own stocks.

### 15.1 The systems and their layers

| layer | system (Hebrew) | in service | interceptor | what it takes | reach | source |
|---|---|---|---|---|---|---|
| space | Arrow 3 (חץ 3) | 2024 and 2026 (§13.1) | Arrow 3, hit to kill: a kill vehicle that separates and steers with a rear thruster | medium-range ballistic missiles, above the atmosphere | above 100 km high (second-hand); up to 2,400 km range (CSIS) | [^csis-arrow3][^w-arrow3] |
| upper | Arrow 2 (חץ 2) | 2024 and 2026 | two-stage, blast-fragmentation | ballistic missiles in the upper atmosphere | 100 km range, 50 km high (second-hand) | [^csis-arrow2] |
| middle | David's Sling (קלע דוד) | since 2017 | Stunner, two-stage, no warhead, hit to kill | short-range ballistic missiles, large rockets, cruise missiles | 40–300 km, up to 15 km high | [^csis-ds] |
| lower | Iron Dome (כיפת ברזל) | open: the first year; 2024 and 2026 | Tamir, about 3 m, about 90 kg | rockets, mortars; drones and missiles since 2021 | up to 70 km | [^csis-dome] |
| air | the IAF's fighters on CAP (§14) | both | their air-to-air missiles and gun | drones, cruise missiles | the CAP stations | §13.1 |

- Patriot left Israeli service in 2024[^bd-patriot]; whether it stood on 13 April 2024 is open, so it is left out.
- **Iron Beam and THAAD are not in the game** (the user, 6 December 2026: "not at all, it didn't worked in practice
  afaik"). Both stood in 2026: Iron Beam was handed to the IAF on 28 December 2025[^kipa-beam]; US THAAD batteries
  came from October 2024, 6 launchers of 8 each[^npr-thaad].
- **Batteries:** Iron Dome had 10 batteries by May 2021, each 3–4 launchers of 20 Tamirs[^csis-dome]; a David's Sling
  firing unit holds up to 12 missiles[^csis-ds]. The Arrow
  batteries' number and places are **open**; Arrow 3 is test-launched from Palmachim (second-hand)[^toi-palmachim].
- **Coverage:** no source gives the batteries' places, and the plan does not invent them. The war state holds the
  coverage as defended areas, not as batteries on a map: the bases, and the home front in three regions (north,
  centre, south; inferred). Arrow 3's reach covers the whole country from any site (inferred from its range).

### 15.2 Stocks and resupply

The war state holds each interceptor as a national count, spent by the resolver and by live engagements, and resupplied
per day (proposal).

| interceptor | stock at the start | resupply | cost (for the debrief) | source |
|---|---|---|---|---|
| Arrow 2 and 3 | about 150 (an estimate; 122 used by 24 March 2026, second-hand) | open: production was sped up on 6 April 2026, no rate given | about $1.5–3 M (Arrow 2), $2–4 M (Arrow 3), second-hand | [^globes-cost][^mod-arrow] |
| THAAD (US; not in the game, §15.1) | an estimate of 48 in Israel (22 used by 24 March 2026, second-hand; two US batteries fired in June 2025, so the number varies); in June 2025 the US fired more than 100, maybe 150 | from US stock; about 100 built a year | about $12.7 M | [^globes-thaad][^ynet-thaad] |
| Stunner | open | open | about $0.7–1 M, second-hand | [^globes-cost] |
| Tamir | open (inferred: not the limit against Iran) | open | about $40–50 k | [^csis-dome] |

- **Running low is real:** in June 2025 Arrow stocks were reported low, with 10–12 days left at that rate[^toi-arrow];
  in March 2026 US officials said Israel was "critically low", which the IDF denied[^semafor][^toi-deny]; David's Sling
  was used to save Arrows (second-hand)[^calcalist].
- **In the campaign:** the record starts the stocks from these figures and adds a daily resupply: Arrow 150 and 12 a
  day, David's Sling 200 and 20 a day, Iron Dome 600 and 15 a day. The resupplies and David's Sling's stock are
  inferred: they also stand for the US interceptors (THAAD, the Navy's ships) that are not in the game, and are fitted so
  the war's whole salvo, about 550 missiles, meets two interceptors each most days. Each ballistic missile is met by two
  Arrows while Arrow's stock is above 15 % of its start, else by two Stunners while David's Sling's is; when both are
  low, by one interceptor of either (inferred).

### 15.3 Success rates

| event | what was fired | intercepted | landed | source |
|---|---|---|---|---|
| 13–14 April 2024 | 170 drones, 30+ cruise missiles, 120+ ballistic missiles | 99 % (Israel's figure) | four or five ballistic missiles at Nevatim | §13.1 |
| 1 October 2024 | about 180 ballistic missiles | open | 30–40 impacts at Nevatim (satellite counts) | [^npr-nevatim] |
| June 2025 (Rising Lion) | about 550 ballistic missiles, about 1,000 drones | 86 % of ballistic missiles, more than 99 % of drones | at least 31 impacts in populated areas; 28 killed | [^toi-numbers][^mod-rl] |
| 2026 (Roaring Lion) | about 550 missiles | 92 % by about 27 March | 90 ballistic impacts, 64 of them cluster missiles; about 30 civilians killed by Iranian missiles | [^jns-0327][^ih-summary][^ain-killed] |
| Iron Dome, rockets | about 800 at populated areas (2014) | about 90 % | | [^csis-dome] |

**The resolver's rates.** Each layer has a chance per interceptor (the record's `air_defence.<system>.rate`). No source
gives a chance per interceptor for any one system, so each is fitted to a figure the sources give:

| layer | chance per interceptor | per threat | fitted to | source |
|---|---|---|---|---|
| Arrow | 0.67 | 0.89 with two | Arrow's chief engineer: Arrow intercepted "at least 90 %" of the missiles it targeted in June 2025. A higher estimate, 80–90 % per interceptor, is an outside analyst's from the 2024 engagements | [^bi-arrow][^mm-hoffmann] |
| David's Sling | 0.6 | 0.84 with two | open: no figure for David's Sling alone; fitted so the layers together give the ballistic share of 86 % (2025) | [^mod-rl] |
| Iron Dome | 0.93 | 0.93 | about 90 % against rockets; with the CAP, more than 99 % of the drones (2025) | [^csis-dome][^mod-rl] |

Over whole wars by numbers (`crates/iaf-campaign/tests/campaign.rs`, 20 seeds) the layers intercept about 86 % of the
ballistic missiles pooled and 98 % or more of the drones in each war; about 550 ballistic missiles are fired in a war,
as in the real war. Cluster warheads (2026) count as hits spread over an area (inferred).

### 15.4 The home front and the loss condition

- **What lands** does damage by its warhead and its aim point: an airbase (runway closed for hours, jets damaged or
  lost on the ground, the base's sortie rate cut the next day; Nevatim kept working in April 2024, §13.1), a town (the
  home-front damage score, and casualties as a count), or open ground (nothing).
- **The home-front score** is §6's "home front's damage": it grows with each hit by its weight. §8's loss on the
  home-front limit reads it.
- **What it changes:** a home front taking damage raises the launchers' priority in the ATO (§7.1); stocks running low
  raise it more (inferred), so defence and offence pull on the same jets, as in the real war's hunt for launchers
  (§3).

## 16. Air defence in the player's sky

The user, 6 December 2026: "air defence: I think there is a great value in seen the missles fly in both ways. so we
will need to add the missles for both sides". So Iran's missiles and drones and Israel's interceptors fly in the
player's world, seen and heard, in the prologue (§13) and on Epic Fury's defensive days (§14).

### 16.1 What is seen

| object | what the player sees | the flight | where it comes from |
|---|---|---|---|
| Shahed-136 | the drone, no light of its own; on the radar, the targeting pod and the goggles | the existing salvo (`drone.rs`) | built (K14) |
| Shahed-238 (jet) | a drone with a hot jet nozzle: a small point in the goggles and the pod's IR picture | `drone.rs` with a second `Spec` | §13.1 |
| cruise missile (Paveh class) | a small fast body low over the ground; its jet a small hot point | `drone.rs` with a third `Spec` (it does not shoot; it ends in a dive or a level hit, by type) | §13.1 |
| ballistic missile | over Israel, its last minutes: the warhead's re-entry as a bright streak, high and steep ("the lights of missile interceptions visible in the night sky" over Jerusalem[^toi-live]); over western Iran, on a launcher hunt (§7.1), the launch close by: the boost's flame and smoke climbing from the launcher; the arc above the atmosphere is out of sight | a new ballistic flight (§16.4) | §13.1, §15 |
| Arrow 2 / Arrow 3 | the launch (Arrow 3 vertical from its tube[^csis-arrow3]; Arrow 2's from its trailer's tubes, vertical inferred), the climb out of sight; Arrow 3's intercept above the atmosphere as a far small flash | the physical missile (§16.4) | §15 |
| David's Sling (Stunner) | the vertical launch[^csis-ds], a steep climb, the intercept flash | the physical missile | §15 |
| Iron Dome (Tamir) | the launch, the motor and its smoke, the burst against a rocket, a drone or a cruise missile at low height | the physical missile | §15 |
| the intercept | a flash, a cloud of smoke, burning pieces that fall; a miss: the threat flies on | the existing explosions and debris (`damage_effects.gd`) | inferred |

**The looks** come from eyewitness reports and footage captions of 2024–2026 (§16.3, "What the night looked like").
Still open: the colour of each interceptor's plume, the shape of a Tamir's trail, and how an exo-atmospheric
kill looks from the ground (videos: [^ynet-oct-video]).

### 16.2 The models

In the game (all CC BY 4.0, credited in [../../docs/credits.md](../../docs/credits.md)):
- the seven downloaded campaign models (§16.9);
- the Shahed-136 (`shared/extra/models/shahed136`, 632 KB), in use;
- the R-17 (Scud) missile inside "MAZ-543 Uragan 9P117" (`assets/source/enemy_models`, 2.7 MB zip), cut off for the
  radar trucks; whether it can stand in for an Iranian type is open;
- the 9M83 (S-300V) missiles in the S-300 launcher's zip (22 MB) and the 9M331 in the Tor's (25 MB): Russian missiles,
  not Israeli interceptors; not used.

The user's decision (§1, the models): downloaded where a model is available, the rest our own.
**Our own:** the Stunner, Arrow 2, Arrow 3, the Shahed-238, the Kheibar Shekan and David's Sling's launcher (§16.9,
`tools/enemy_models/missiles.py`), made as the Eitam and the radar trucks were (`tools/eitam/eitam.py`,
`tools/enemy_models/radars.py`): each missile a body of revolution with its fins and stages, a few hundred triangles,
shaped and painted after photographs (not shipped), the launcher boxes of canisters on a semi-trailer. The Quds is
drawn with the Paveh's model (§16.9). A missile is seen up close for a second at most and at night mostly as
its light, so the light and the smoke matter more than the shape (inferred).

**The Yak-130** (`yak130`; the user, 13 December 2026: "The yak model just look like hunk. Find an open model"): the
FlightGear Yak-130 by pjedvaj, StuartC and Tomaskom (GPL 3.0[^fg-yak]), converted by `iaf-convert yak130-detailed`
(`crates/iaf-tools/src/yak130.rs`) into `shared/extra/models/yak130/yak130.glb` (its sources and changes in
`SOURCES.md` there). It is checked from its references' cameras, side by side and overlaid (photographs looked at
only, not shipped[^commons-yak][^iriaf-yak]).

| item | value |
|---|---|
| size | FlightGear's own, unscaled: 11.58 m from the nose to the tailplanes' tips (11.41 m to the fin's tip), 9.77 m over the wingtip rails, 4.81 m from the ground to the fin's top; published 11.49 m, 9.84 m and 4.76 m[^w-yak] (+0.8 %, −0.7 %, +1.1 %; one scale cannot bring all three closer, so none is applied). The RIAT 2012 side view[^commons-yak], scaled so its nose to the fin's tip is the published 11.49 m, lies on the model's nose, canopy, wing, gear and fin outline (the photograph is a few degrees off the side) |
| paint | Iran's Yak-130s (7-9701 and 7-9700 delivered in September 2023[^iriaf-yak]), painted over FlightGear's default livery (a yellow primer) by where each texel is on the jet, its panel lines kept: white, a dark grey radome, saffron orange along the top of the nose and the canopy's sills and on the outer wings and tailplanes, teal on the back and the extensions and in two bands across each wing, the fin orange over a white line over teal with a dark cap along its tip and the Iranian flag, the IRIAF roundel on the tail's sides, IRIAF and 7-9701 on the nose (markings ours, `tools/enemy_models/yak130_markings.png`); the undersides white: open (no photograph of an Iranian one from below was found) |
| triangles | 48,864: the airframe 19,658, the two crew 17,556, the gear legs 7,620, the doors 1,324, the control surfaces and air brake 1,840, the canopy 866 |
| textures | FlightGear's 2,048 px livery (repainted) and its gear's 512 px, the crew's and seats' (compressed to S3TC at the parse, `shared/util/gltf.gd` `YAK130_DIR`) |
| nodes | named as the 1998 game's (docs/part-animation.md): AilerL/R, FlapL/R, ElevaL/R, Rudde, SpdbrU, canopy, pilot (both crew), LdgF/L/R, LdgDr (the nose doors, the main legs' outer doors and the auxiliary intakes' doors open), LdgDrUp (the same shut, with the intakes' covers) with their `<part>1/2` hinge helpers on `Yak-130.xml`'s lines, the stations A–I on FlightGear's pylons and rails (A the left rail, E under the body), StationCha / StationFla (under the tail, inferred), Camera, EndWingL/R, height and EngineL/R with EngineL1/R1, so `aircraft::describe_glb` reads it as the MiG-29's |
| crew | the FlightGear MiG-29's pilot and K-36DM seat, twice, at the Yak-130's `Cockpit.xml` offsets; no cockpit interior (FlightGear's is a separate model) |
| gear | the legs swing forward about the jet's x axis (the doors' angles and the legs' pivots from `Yak-130.xml`; its main legs also turn their wheels flat, not drawn); the nose leg raised 5 cm, as loaded (inferred) |

- **Pictures:** `modern-iaf/tests/_yak130_shot.gd` (parked, from the two references' cameras; in the air from a chase
  camera and as a fighter sees it from behind; a parked pair as a strike sees it; `SHOT_BENCH=1` the pair's cost).
- **Open:** the undersides' paint; the dispensers' place.

### 16.3 The effects

- **Motor and smoke:** the existing Detailed missile effect (`missile_fx.gd`: the motor's flame, its light and the
  smoke ribbon) per interceptor, the burn and the smoke's width per type (table to be filled from the records). Its
  limit is 64 smoke trails at once in Modern IAF (`MODERN_TRAILS`; the 1998 game keeps 24, `MAX_TRAILS`), the oldest
  going first (§16.6).
- **Re-entry:** a new light: a glowing head with a short bright tail along the velocity, its brightness and colour from
  the speed and the air's density (inferred: a law fitted to the night videos of 14 April 2024 and 1 October 2024,
  §15's sources), drawn as the flares' glow is (`decoy_fx.gd`), visible to the view's edge.
- **Far flashes:** Arrow 3's exo-atmospheric intercepts happen above 100 km, past the camera's 200 km far plane when
  seen from the side; drawn as a far sprite in the sky (as the moon is), not as a scene object (inferred).
- **Intercept:** the existing explosion and debris (`damage_effects.gd`), with the falling pieces burning at night.
- **Night:** the scene's night and the goggles exist ([../../docs/rendering.md](../../docs/rendering.md) §5; `nvg.rs`):
  every light above shows in the goggles brighter and green; the drones and cruise missiles show in the targeting pod's
  IR picture by their engine's heat (inferred).

**What the night looked like** (the reports the effects follow; 7 December 2026):
- **Motors:** the threats showed "the yellow flame spewing from the rocket motors … streaked comet-like through the
  Jerusalem night", the interceptors "a streak of four or five red flares powered into the sky"[^fx-national-oct24];
  "smaller streaks of light" were the interceptors[^fx-nbc-oct24]; a Stunner with "its motor blazing", then a
  fireball[^fx-twz-stunner]. Iron Dome's smoke trails show at night (an AP caption, second-hand)[^fx-ksat-jun25].
- **Re-entry:** "orange fire illuminated the sky over Israel"[^fx-nbc-oct24]; an infrared video near Amman "looks like
  an immense meteor shower"[^fx-twz-ir]. The 2026 cluster warheads open while descending, 24–80 bomblets of about
  2.5 kg over about 8 km[^fx-toi-cluster]; they look like "orange fireballs" (second-hand)[^fx-hrw-cluster].
- **Intercepts:** "bright orange flashes illuminated the sky"[^fx-mee-jun25]; "streaks of light and
  fireballs"[^fx-toi-jun25]; "a wall of blasts"[^fx-ynet-oct24]; "balls of fire in the sky and remnants of drones
  crashing"[^fx-ac-jordan]. Debris started fires in 2026 (second-hand)[^fx-euronews-2026].
- **Drones:** the Shahed-136's engine is a piston "moped"[^fx-rferl-shahed]; no source shows a glow of it. The
  Shahed-238's jet adds heat seen from behind (analysis, second-hand)[^fx-twz-238]; the Paveh's is open.
- **Density:** the interceptors went up "four or five" at a time[^fx-national-oct24]; the infrared video shows dozens
  of intercepts[^fx-twz-ir]. A count per minute is open.
- **Flashes from afar:** from Tel Aviv and Jerusalem the intercepts were "flashing dots in the dark sky"[^boom-rferl];
  "explosions lit the skyline red" (AFP, second-hand)[^boom-inquirer]. An exo-atmospheric kill photographed on 1
  October 2024 is a "clear sphere of enormous size", "blue-pink", at least 50 km up; one lower down "would have looked
  much like the interceptions we are seeing in Ukraine"[^boom-militarnyi]. The flash's size against the sky, how long
  it lasts and whether it lights the clouds: open.
- **Debris:** "arcs of falling debris from intercepted ballistic missiles lit up the night sky"; "for about 15 minutes
  blazing missile fragments trailed across the sky" (the whole night's show, not one piece)[^boom-guardian]. How long
  one piece glows: open.
- **Secondary pops:** a cluster warhead opens about 7 km up into some 20 submunitions over about 16 km[^boom-twz-cluster];
  a warhead's cook-off or several pops from one intercept: open (no source), so not drawn.
- **Camera and eye:** the "meteor shower" video is infrared and sped up about ten times[^fx-twz-ir]; continuous
  streaks are what a camera makes. No caption found gives an exposure: open.

**Built (7 December 2026; Modern IAF with Detailed effects; the figures in Rust, `crates/iaf-avionics/src/fx.rs`
`IafFx`; inferred from the reports above unless sourced):**
- **Motor flames:** every interceptor's flame sized by its diameter (a plume of 25 diameters, a glow of 15, at least
  3 m), its glow at least 20 pixels wide so a far motor stays a bright point; 48 flames at once (`missile_fx.gd`).
- **Trails:** the newest 1.2 s of smoke glows the motor's orange, fading behind it; at night the smoke's brightness
  floor goes with the light (a fifth of the day's at night: the moon, the stars and the towns on it), so an old trail
  is a faint grey band and the head is bright; the four strongest intercepts' light pulses light the smoke near them
  orange (`missile_fx.gd flash_light`); a trail only a few pixels wide stays whole, without the dashes of its lumps.
- **Re-entry:** the warhead's head (30 m, at least 10 pixels) and a bright tail along its way, both by
  `fx::reentry`: brightness as the cube root of the air's density times the speed cubed (from about 60 km down,
  strongest in the last 30 km, out below about 1 km/s), the tail 0.15 s of its way (`ballistic.gd`).
- **Nozzles:** the Shahed-238's and the Paveh's small glow at the tail, brightest from behind; none on the
  Shahed-136 (`drones.gd`).
- **Intercepts:** a threat brought down in the air bursts where it was hit (`terrain_view.gd _intercepted`,
  `damage_effects.gd intercept`), scaled by its warhead with the cube root of the charge, k = (kg / 89)^⅓ (the Emad's
  750 kg and the Ghadr's 750–800 kg, the Shahed-136's 20–50 kg (CSIS)[^csis-emad][^csis-136]; the Kheibar Shekan's
  500 kg, the Shahed-238's 50 kg and the Paveh's 200 kg inferred). Its sizes and its curves in time are Rust's
  (`fx::burst`, `Burst::at`); the sizes and times are inferred, since no source gives them: an orange flash 60 m · k
  across, at least 7 % of the view's height, dying over 0.35 s · k; a fireball swelling from 40 % to 30 m · k in about
  half a second and burning out over 1.2 + 0.4 k s (its glow at least 4 % of the view's height); 24 + 24 k burning pieces flung
  at 30–120 m/s · √k that fall in arcs and burn out in 3–9 s, each a thin streak at least 3 pixels wide and 1 s of
  its way long, white-yellow at its head (the photographs' arcs; the length is inferred); a light reaching 3 km · k that
  lights the ground and the smoke near it and dies in 0.4 + 0.4 k s, with a wide glow round it on the haze and the
  cloud. Above 30 km the thin air's blue-pink sphere spreads round the burst (full at 60 km; 1.5 km · k across over
  3 s, inferred)[^boom-militarnyi]. The wreck still falls and explodes on the ground.
- **Night glow:** at night, with Detailed effects, what is brighter than 1.5 (the motors, the flashes, the fireballs)
  blooms over wide levels (`render_options.gd night_glow`), so a flash lights the sky round it as in the
  photographs[^boom-guardian]; by day and in the 1998 game there is no glow.
- **Arrow 3's kills** happen above 100 km; they are drawn only where they fall inside the 200 km view.

### 16.4 The motion

- **Interceptors** fly the physical missile (`crates/iaf-avionics/src/missile.rs` `Physics`, [../../docs/real-weapons.md](../../docs/real-weapons.md)
  §2.1): a motor, drag, gravity, proportional navigation within the g limit. New: a record per interceptor (mass,
  motor, body, g limit, flight time; sourced or inferred as §15 gives them), more than one motor stage (Arrow, the
  Stunner's pulses), the vertical launch with the turn-over, and a kill vehicle that turns by its own thrusters above
  the air (Arrow 3: the fins' turn falls to nothing there, so the thrust turns it, as the AIM-9X's vanes do today). The
  fuze: the existing proximity fuze ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.5) or a hit-to-kill (Arrow 3, the Stunner; inferred from the sources' "hit
  to kill").
- **The batteries** are sites of `crates/iaf-ai/src/site.rs` on our side: a radar, a launch rule per system (two
  interceptors per threat, inferred), the threat picked by its predicted impact on a defended area (Iron Dome's figures count the rockets aimed at
  populated areas[^csis-dome]; inferred: it lets the rest fall). New: a friendly side for the sites (today they shoot only at
  hostile jets), and the threats as their targets (a ballistic body, a drone, a cruise missile).
- **Ballistic missiles** are a new flight in Rust: a body under gravity and drag only, placed at the theatre's edge on
  its real path toward its aim point (the boost and the arc from Iran are worked out, not flown in the scene; inferred),
  re-entering at its type's speed (sourced or inferred, §13.1). The world is flat (§10.1): the Emad enters the world
  some 230 km up and 350 km out, where a round earth's ground lies 9.6 km below the flat one; over the last 100 km,
  where the batteries meet it, the difference is under 0.8 km (d² / 2R; inferred to be small for the look and the
  layers).
- **Drones and cruise missiles** fly `drone.rs` with their own `Spec`s.
- **Debris** falls under gravity and drag as the existing debris does.
- **Built (7 December 2026, [../../docs/ai.md](../../docs/ai.md) §27):** the ballistic flight (`ballistic.rs`,
  `shared/ai/ballistic.gd`), the batteries on our side with their defended areas and layers (`site.rs`,
  `air_defence.gd spawn_battery`), the interceptors' records with the vertical launch and Arrow 3's divert, the
  Shahed-238 and cruise-missile specs. One motor burn per interceptor (the stages taken as one, inferred). For these
  bodies and interceptors the air above 20 km thins by a 7 km scale height. Above Mach 4 the drag curve keeps its
  Mach 4 value. The existing closest pass over the 0.1 s step brings a re-entering Emad down at these closing speeds,
  in Rust (`crates/iaf-ai/tests/batteries.rs`) and in the game (`modern-iaf/tests/test_batteries.gd`).

### 16.5 The sounds

From the sound set ([sound.md](sound.md)): the missile's launch and flight loop and the explosion, heard to 3 km. New
(inferred list): the Shahed's engine heard close (its sound's source open), the far rumble of a launch and of an intercept, delayed by the distance at the speed of sound. Each new
sound is our own or a credited one on disk; nothing is downloaded without the user's word.

**Built (7 December 2026):** an intercept's boom reaches the camera at the speed of sound, 343 m/s, so it comes after
its flash (`fx::boom`, `flight_sounds.gd far_boom`): at full level within 3 km · k, then 6 dB fainter per doubling,
and pitched down toward 0.6 as the air takes the highs (8 kHz at 1 km, 400 Hz at 20 km; inferred). The clip is the
explosion already in the set (`sfx_aircraft_exploded`). The reports: "a mighty boom" at the intercept, then "distinct
bangs"[^fx-national-oct24]; "loud booms throughout the night"[^fx-national-apr24]; the interceptions seen, then
"after a few minutes … a huge boom" (second-hand)[^fx-afp-jun25]. The re-entry's own sonic boom is open.

### 16.6 How many, how far, and the cost on the Iris Xe

- **How many at once:** in the prologue's busiest minute (2218 s), 51 drones and cruise missiles, 17 ballistic
  missiles and 28 interceptors with their smoke (§13.2, measured with nothing shooting the sector's drones).
- **How far seen:** lights to the 200 km view edge, the models within a few km (the existing model detail rules,
  [../../docs/rendering.md](../../docs/rendering.md) §9).
- **The cost**, from K12's measured figures ([ai-plan.md](ai-plan.md)): each drone or ground unit 0.014 ms GPU and
  0.015 ms CPU (four drones 0.06 ms); 20 drones and 20 missiles are about 0.6 ms GPU and 0.6 ms CPU (inferred from the
  same figures). The smoke: Modern IAF keeps 64 trails (at most 29 alive in the bench at the peak); their cost is
  in the measured figures below. **Budget** (the user, 6 December 2026: acceptable "if FPS isn't dropped
  dramatically"): at most 2 ms of GPU and 2 ms of CPU for the whole air-defence picture on the Iris Xe at 1080p,
  measured in the prologue's real render; the oldest trails are shortened first when it is exceeded (the
  user's decision of 15 December 2026 is the entry "The CPU budget is 2 ms", below).
- **Measured** (7 December 2026, `modern-iaf/tests/_air_defence_bench_shot.gd`: ramon_range at 22:00, the cockpit
  view 15 km from the defended point, 600 frames each; five batteries, 20 Shahed-136s, 8 Emads, 9–17 interceptors
  and 11 smoke trails alive while measured). The picture's CPU is its hosts' own time plus what it adds to the
  player's weapons' update (the bench prints both). On the build PC (GTX 1070, i5-6600K; its window 1028 × 720): CPU
  3.5 ms a frame (the hosts 0.8 ms, the weapons' update +2.7 ms), GPU +0.3 ms; drawing the threats, batteries and
  interceptors costs nothing measurable (hiding them all changes the frame by under 0.4 ms). The frame time itself
  varies by several ms between runs on that machine, so the CPU figure is the one compared. What is left in the
  weapons' update scales with the interceptors: laying their smoke points (10 m apart, so a fast interceptor lays
  many a frame), the radar's feed of every unit and each missile's own update.
- **Made cheaper** (7 December 2026; behaviour unchanged): the weapons build their unit list once per update (it was
  built three times, each time searching for the player's record per unit), the runtime keeps the player's record,
  the batteries collect the jets once per step and count the interceptors at each threat by key, and a smoke trail
  drawn by the Detailed effects keeps only its head point in the original trail list. CPU on the build PC: 4.4–5.0 ms
  before, 3.5 ms after; on the Iris Xe 8.4 ms before, 6.8 ms after.
- **Tried and dropped** (7 December 2026): updating the smoke mesh in place (the new points' bytes written into a mesh
  sized for more, instead of the mesh made again each frame). It drew the same mesh, but it gained nothing: packing
  the points' bytes in GDScript cost what the engine's rebuild had cost (about 0.6 ms a frame under the profiler both
  ways), and a fast interceptor's trail fills and drops its oldest points every few frames, which makes the mesh again
  anyway. The in-place update the picture uses now is Rust's (below): there the bytes cost little and the mesh has room
  to grow into.
- **On the Iris Xe** (the laptop, 1920 × 1080, the same scene; 7 December 2026): the frame is 53 ms without the
  picture (GPU 30 ms) and 59 ms with it. The picture's CPU is 6.8 ms a frame (the hosts 1.9 ms, the weapons' update
  +4.9 ms); drawing it costs 0.55 ms of GPU.
- **The per-unit work in Rust** (7 December 2026, the user: "whatever can be in rust should be in rust"; behaviour
  unchanged; [../../docs/ai.md](../../docs/ai.md) §27.5): the weapons' unit list and the radar's feed from it
  (`IafRadar.units`, `set_input_units`), every missile's updates in one call (`IafMissile.step_all`), the smoke's points
  and their vertices written into each ribbon's mesh in place (`IafSmoke`; only the changed points' bytes are
  uploaded), the drones' step as arrays, the threats' ground from the Rust height field, and the sites' targets read
  with keys made once. The bench now also prints each host's own time and the mean interceptors alive, and counts the
  smoke's upload (laid at the frame's end) with the hosts. Measured at the same load (12.7–13.1 interceptors alive on
  average, 11 trails):
  - build PC: 3.41 ms → 2.08 ms (hosts 0.78 → 0.80, of which the smoke 0.26, the sites 0.23, the drones 0.22, the
    ballistic missiles 0.09; the weapons' update +2.64 → +1.28);
  - Iris Xe: 7.72 ms before (the hosts 2.17, the weapons' update +5.56; 6–20 interceptors alive); 4.49 ms on main
    b134babe9 on 10 December 2026, the same bench and load, one run (the hosts 3.01: the sites 1.16, the smoke 0.97,
    the drones 0.61, the ballistic missiles 0.28; the weapons' update +1.48; 9–13 interceptors, 10.7 on average). That
    run includes the later slices below, so the drop is not this slice's alone.
- **The floor** (the build PC's profile of the same window): what is left is the engine's own work per unit and the
  conversion between Godot's records and Rust's, not GDScript loops. The largest share is the unit list and the
  radar's feed (0.4 + 0.3 ms a frame on the build PC; each reads every mission entity's record, so it scales with the
  entities, not with the interceptors), then the models' and sounds' placement per missile, the smoke's upload and the
  batteries' ticks. Under 1 ms on the Iris Xe needs the entities themselves kept in Rust (the runtime's records are
  GDScript dictionaries that every system reads), not a port of more loops: built in three slices (the entries below).
- **The units kept in Rust** (7 December 2026, the user: "as a rule, everything that doesn't have to be in godot should
  be in rust"; behaviour unchanged, [../../docs/ai.md](../../docs/ai.md) §27.5): the weapons' unit list and the
  radar's units come from a Rust store (`IafEntities`) that reads each entity's fixed fields only when the units
  change and the radar reads in Rust. The same bench at the prologue's peak (`BENCH_DRONES=10 BENCH_EMADS=40`, one run
  each):
  - build PC: the picture's CPU 4.67 → 3.20 ms (the weapons' update +2.64 → +1.41; 8.0 and 7.4 interceptors alive on
    average);
  - Iris Xe: 13.15 → 8.56 ms (the weapons' update +6.20 → +3.11; 15.4 and 13.2 interceptors alive on average; the
    before run was under the profiler). On the Iris Xe's profile the two reads it replaced cost 1.59 + 1.56 ms a frame.
  - The writers' push into the store and the RWR, the data link and the HUD reading it: the third slice (below).
- **The batteries' targets and the ballistic missiles' placement in Rust** (8 December 2026, same bench and load
  `BENCH_DRONES=10 BENCH_EMADS=40`, one run each; behaviour unchanged, `IAF_ENT_CHECK` prints no mismatch). The jets
  hostile to a side are parsed once a frame into an `IafTargets`, which every battery's tick (and the network's, and
  the GCI's) takes with that site's cue, envelope and missiles in the air, instead of a dictionary copy and 13 key
  reads of each threat per battery. `IafBallistic.step_all` steps every body and writes each entity's world, velocity,
  heading and altitude and its node's transform (one write) in one call.
  - build PC, main against the branch the same day: the sites' host time 0.510 → 0.337 ms a frame, the ballistic
    missiles' 0.713 → 0.704 ms (the picture's CPU 3.49 → 3.82 ms, but 7.6 and 8.8 interceptors alive on average: the
    run-to-run spread is wider than the change);
  - Iris Xe: the picture's CPU 8.56 → 8.07 ms (the hosts 4.85: sites 1.39, ballistic 2.06; 13.4 interceptors alive;
    the before is the previous entry's run, not repeated on the same library).
  - Left open: the PC's gain on the ballistic missiles is nil, so the node write was not what cost there; the
    Iris Xe's per-body cost is not re-profiled.
- **The writers push into the store** (8 December 2026, same bench and load `BENCH_DRONES=10 BENCH_EMADS=40`, one run
  each, main against the branch the same day on the same library; behaviour unchanged, `IAF_ENT_CHECK` prints no
  mismatch; [../../docs/ai.md](../../docs/ai.md) §27.5). The store (`IafEntities`) belongs to the mission runtime and
  reads the records whole only when a unit comes, goes, shows, hides or changes state; every writer of a unit's place
  pushes it (the drones, ballistic missiles, convoys, sites, the Eitam, the tanker, paths, falls and the AI jets with
  their afterburner and jammer). The RWR, the data link, the AIFF and I-mode on the HUD read the store too.
  - Iris Xe: the picture's CPU 11.91 → 7.69 ms (the hosts 7.87 → 5.17, the weapons' update +4.04 → +2.52), but 26.9
    and 13.0 interceptors alive on average: the load differs, so part of the drop is the spread between runs.
  - build PC: the picture's CPU 4.77 → 4.47 ms (the weapons' update +2.41 → +1.78; the hosts 2.36 → 2.69), 9.4 and
    9.0 interceptors alive on average; two other jobs were building on the PC during both runs.
- **The rest of the per-frame rules in Rust** (8 December 2026; the user, 8 December: every open row closed): the
  terrain's quadtree walk (`IafLod`) and its heights for the autopilots (`IafHeights`, `ap_set_ground_field`), the
  bandits from the store, the afterburner's cones, the flight sounds' rules (`IafFlightSounds`), the Real HUD's
  primitives packed (`IafRealHud.frame_packed`), the damage model and the mission runtime's rules, the radio's
  phrases, the checklist card and the kneeboard ([../../docs/ai.md](../../docs/ai.md) §27.5). Main's scripts against
  the branch's on the same library, back to back, two runs each; behaviour unchanged (`IAF_AI_CHECK`, every rule
  compared, no mismatch).
  - Iris Xe, the big fight (`_ai_fight_bench_shot.gd`, 1080p): the AI jets' `cost_us` 6.28 / 6.36 → 4.88 / 4.91 ms a
    frame, combat 0.41 / 0.42 → 0.29 ms, the process 54.1 / 55.9 → 50.9 / 51.0 ms; the frame 43.0 / 43.6 →
    43.0 / 42.8 ms (the GPU, 32 ms, bounds it).
  - Iris Xe, the four-ship alone: the AI 2.40 / 2.38 → 1.92 / 1.99 ms, the process 45.1 / 46.1 → 44.6 / 45.7 ms.
  - Iris Xe, the prologue's peak (`BENCH_DRONES=10 BENCH_EMADS=40`, the second pair: 5–25 and 6–25 interceptors,
    13.2 and 13.1 on average): the picture's CPU 7.59 → 7.60 ms (this work is not in the picture).
  - build PC (GTX 1070), the big fight: the AI 3.59 / 3.53 → 2.84 / 2.41 ms, combat 0.36 → 0.17 / 0.16 ms, the
    process 36.2 / 31.5 → 29.7 / 26.7 ms, the frame 21.9 / 21.4 → 20.0 / 17.1 ms; alone: the AI 1.21 / 1.16 →
    1.03 / 0.87 ms, the frame 17.9 / 17.3 → 16.5 / 14.1 ms (the spread between runs is as wide as part of the gain).
  - build PC, the prologue's peak (the second pair: 5–9 and 6–9 interceptors, 7.3 and 7.6 on average): the
    picture's CPU 2.50 → 2.52 ms.
- **The prologue's peak, with the Detailed effects on and off** (7 December 2026, the same bench with
  `BENCH_DRONES=10 BENCH_EMADS=40`: 40 drones and 40 Emads, 27–28 interceptors alive on average, one run each; with
  the effects off the smoke is drawn as the original trails):
  - build PC (window 1028 × 749): CPU 4.60 ms a frame on (the hosts 2.23, the weapons' update +2.37), 4.86 ms off;
    GPU +0.29 ms on, +0.39 ms off. The effects cost nothing measurable there.
  - Iris Xe (1920 × 1080): CPU 13.1 ms a frame on (the hosts 7.69, of which the ballistic missiles 3.81, the sites
    2.38, the smoke 0.84, the drones 0.66; the weapons' update +5.44), 10.1 ms off (the hosts 5.69, of which the
    ballistic missiles 2.92, the sites 2.20, the smoke 0, the drones 0.58; the weapons' update +4.41). Drawing the
    picture costs under 0.5 ms of GPU either way. The frame with the picture is 58.0 ms on and 68.2 ms off (42.0 and
    38.6 ms without it): the scripts' CPU is higher with the effects on and the whole frame lower (open: why; the
    original trails' own cost is not counted in the hosts). The picture is over the 1 ms CPU budget either way.
- **The bigger intercepts and the night glow** (7 December 2026, §16.3; [../../docs/rendering.md](../../docs/rendering.md)
  §6; the same bench and load, one run each, before = main 671d34e60). The bench's 22:00 is night, so the glow is on
  in the "on" runs.
  - build PC (window 1028 × 749): effects on, GPU 4.64 → 4.95 ms, the picture's CPU 4.09 → 4.09 ms; effects off,
    GPU 4.26 → 4.26 ms, CPU 3.76 → 3.76 ms. The frame (26.7 ms on) is unchanged.
  - Iris Xe (1920 × 1080): effects on, frame 60.1 → 57.0 ms, GPU 31.9 → 34.6 ms, the picture's CPU 13.3 → 13.4 ms;
    effects off, GPU 24.5 → 25.3 ms. The effects' share of the GPU (on − off) grows from 7.4 to 9.3 ms: about
    +1.8 ms for the bigger bursts and the night glow, at the edge of the 2 ms budget. Single runs on this laptop
    swing by several ms, so the frame's drop is noise, not a gain.
- **The strike targets' models** (8 December 2026, §16.10; `modern-iaf/tests/_target_models_shot.gd` with
  `SHOT_PLACE=campaign SHOT_BENCH=1`: day 1's two groups of four launchers near Kermanshah and the radar, the command
  post and the plant put beside them, the HUD's view of them all from 2.7 km at 11:00 in dry weather, 300 frames
  each). Iris Xe (1920 × 1080), the eleven textured models drawn against hidden, two runs (9 December 2026): frame
  22.42 → 22.36 ms and 22.43 → 22.45 ms, GPU 21.69 → 21.66 ms and 21.72 → 21.69 ms, draw calls 96 → 125 both times:
  within the runs' noise. They have no script of their own (each is a unit the range stands), so their CPU is the
  draw.
- **The AI jets' per-frame rules in Rust** (8 December 2026, the user: "whatever can be in rust should be in rust";
  behaviour unchanged, [../../docs/ai.md](../../docs/ai.md) §27.5): the drawn jets' ramps and part poses, the enemy
  jets' missile pick, the units' sensor scan and each jet's threat. Measured with
  `modern-iaf/tests/_ai_fight_bench_shot.gd` (the big fight, docs/ai.md §22, 20 s after the sort, 1920 × 1080; "alone"
  is our four-ship with nothing spawned); the AI's own time is `ai_flights.gd` + `combat.gd` `cost_us`:
  - Iris Xe (before and after back to back under one lock, the same library): the big fight, AI 9.48 + 1.33 →
    6.16 + 0.45 ms, frame 48.2 → 44.8 ms; alone, AI 2.90 + 0.57 → 2.24 + 0.19 ms, frame 40.1 → 39.8 ms.
  - build PC (GTX 1070, window 1920 × 1080; one run each, before at main 1c630971a): the big fight, AI 5.21 + 0.82 →
    3.63 + 0.37 ms; alone, AI 1.26 + 0.36 → 1.06 + 0.15 ms. Its frame (24.9 → 25.3 ms in the fight, 15.8 → 16.8 ms
    alone) swings by more than that between runs on that machine.
  - Moved after (8 December 2026, the next entry): the jets' ground, the hostile jets' list, the rounds' count and
    the tanker's state reads.

- **More missiles at once** (8 December 2026, the user: "can we have more missles at once?!"; §13.2). The allies'
  live threats doubled and staggered onto the ballistic peak, Modern IAF's smoke trails kept 24 → 64 and the
  intercepts that light their surroundings 6 → 12 (`missile_fx.gd` `MODERN_TRAILS`, `damage_effects.gd`
  `BURST_LIGHTS`). The same bench, one run each, the same library, effects on:
  - Iris Xe (1920 × 1080), a load above the new peak's (`BENCH_DRONES=23 BENCH_EMADS=21`: 92 drones, 21 Emads, 24
    interceptors alive on average): frame 49.2 ms, the picture's CPU 6.7 ms (the hosts 3.5, the weapons' update
    +3.2), GPU +0.8 ms. The earlier peak's load (`BENCH_DRONES=10 BENCH_EMADS=40`) before the change: frame 49.3 ms,
    CPU 7.8 ms, GPU +1.1 ms. So the new peak costs about the same as the old one in single runs: 40 Emads weigh more than 52
    extra drones (the ballistic missiles' host 2.0 ms against 0.8 ms).
  - The caps alone (the old peak's load, before → after): frame 49.3 → 54.3 ms, CPU 7.8 → 9.3 ms, GPU 34.0 → 34.5 ms,
    ribbons 24 → 29. Single runs on this laptop swing by several ms; the trails kept are the likely part.
  - build PC (GTX 1070, window 1920 × 1080, the branch): the picture's CPU 2.8 ms at the old peak's load, 3.4–4.7 ms
    at 40–80 drones with 21 Emads.
  - No per-missile cost blocked it, so nothing moved to Rust in this change.

- **The hardened shelter model** (10 December 2026, §16.10; `modern-iaf/tests/_target_shelter_shot.gd`
  `SHOT_BENCH=1`): six shelters in the strike's view at 2.5 km drawn and hidden, all settings on, vsync off, 300
  frames each, on the Iris Xe at 1600 × 900: frame 14.83 → 14.80 ms, GPU 13.63 → 13.52 ms, draw calls 291 → 295;
  with the pad 0.6 m up, frame 14.36 → 14.95 ms, GPU 13.30 → 13.92 ms (single runs: up to 0.6 ms).

- **The hosts' Rust work made cheaper** (13 December 2026; behaviour unchanged but for one order, below: the same
  terrain samples a battery's tick takes, the ribbons' bounds checked against their points in a unit test;
  [../../docs/ai.md](../../docs/ai.md) §27.5, [../../docs/rendering.md](../../docs/rendering.md) §6). A battery's tick
  reads the height field and the scenery under one lock each, the scenery finds a point's buildings and trees by its
  bucket, and the terrain's and the scenery's lookups use a fast hash (a tick takes about 3,200 terrain samples on its
  lines of sight: 467 → 343 µs a tick on the build PC). The drones are stepped and placed in one call
  (`IafSalvo.step_placed`). A smoke ribbon keeps its bounds as its points are laid, and `IafSmoke.lay` writes the
  changed vertices into the ribbon's mesh itself. One order changed: a salvo's drones are all placed before any of them
  strikes, so a drone's blast finds the others where they are this frame (it found the later ones where they were the
  frame before).
  - Iris Xe (1920 × 1080, the same bench at its default load, two runs each, main de2962704 against the branch on
    the same day): the picture's CPU 4.33 / 4.28 → 3.40 / 3.77 ms (the hosts 2.70 / 2.63 → 1.86 / 1.92: the sites
    0.99 → 0.75, the smoke 0.90 → 0.44, the drones 0.55 → 0.43, the ballistic missiles 0.25 → 0.24; the weapons'
    update +1.63 / +1.66 → +1.54 / +1.85); 10.7–11.7 interceptors alive on average.
  - Over the 1 ms budget. What is left, from the Iris Xe's profile of the same window (the native calls are Rust's
    own work, the rest GDScript; under the profiler, so larger than the bench's figures): the batteries' ticks 0.42 ms
    (their lines of sight: up to one terrain sample every 20 m), the weapons' unit list 0.32 ms (`IafEntities.units`,
    every unit's record made for the scripts each frame), the drones' step 0.28 ms, the smoke's laying 0.23 ms, the
    radar's feed 0.16 ms, then each missile's own placement, sound and trail head in GDScript (`_update_missiles`,
    2.1 ms under the profiler with its calls, about 11 missiles in the air). Under 1 ms needs these done another way,
    not made faster one by one: the lines of sight on a coarser height map that gives the same answer, the units kept
    in Rust for the radar and the missiles without the per-frame records, and every missile placed in the same Rust
    call that steps it.

- **The Yak-130 model** (13 December 2026, §16.2; `modern-iaf/tests/_yak130_shot.gd` `SHOT_BENCH=1`): a pair in the
  air 400 m ahead drawn and hidden, all settings on, vsync off, 300 frames each, on the Iris Xe at 1600 × 900: frame
  17.97 → 18.26 ms (+0.29 ms), GPU 10.76 → 10.66 ms (within run-to-run noise), draw calls 113 → 149. No lower level of
  detail is needed.
- **Every missile placed in the call that steps it** (13 December 2026; behaviour unchanged: the models' transforms,
  the sounds' places and the trail heads compared with the GDScript's in the bench, all equal;
  [../../docs/ai.md](../../docs/ai.md) §27.5). `IafMissile.step_all` reads each missile's target from the runtime's
  store instead of a table made from the weapons' unit list, then moves and turns its model, places its sound and
  returns its trail head; `_update_missiles` keeps only the detonations and the smoke's `emit`.
  - Iris Xe (1920 × 1080, the same bench at its default load, two runs each, main 236ab7ccc against the branch on
    the same day): the picture's CPU 3.03 / 3.11 → 2.82 / 2.90 ms (the weapons' update +1.39 / +1.45 → +1.16 /
    +1.24; the hosts 1.64 / 1.66 both); 10.8–10.9 interceptors alive on average.
  - build PC: the weapons' update +0.98 → +0.64 ms (one run each); under the profiler `_update_missiles` 1.36 →
    0.76 ms a frame.
  - Still over the 1 ms budget. Left, by the build PC's profile: the weapons' unit list (`IafEntities.units`, about
    0.2 ms: every unit's record made each frame for the scripts that still read the list), the smoke's `emit` and laying, the drones' step (0.15 ms in Rust for four salvos), and the batteries'
    lines of sight. A coarse height map for the lines of sight cannot give the same answer with the terrain loaded
    by its level of detail and the scenery's walls on it (the sampler's 1.5 slope rule then decides by where its
    samples fall), so it is not built.
- **The unit list made only for its readers** (13 December 2026; behaviour unchanged: `IAF_ENT_CHECK` prints no
  mismatch, and the store's single records were compared with the list's in the bench, all equal;
  [../../docs/ai.md](../../docs/ai.md) §27.5). The missiles' step and the radar bring the store up to the update
  without making the list; the radar's contacts and the MRM / HARM sight take their unit by its key
  (`IafEntities.unit`). In the bench's frame no reader needs the whole list any more.
  - Iris Xe (1920 × 1080, the same bench at its default load, two runs each, main 8c224b94b against the branch on
    the same day): the picture's CPU 2.83 / 2.91 → 2.43 / 2.47 ms (the weapons' update +1.19 / +1.23 → +0.79 /
    +0.80; the hosts 1.64 / 1.68 → 1.65 / 1.67); 10.9–11.0 interceptors alive on average.
  - The 1 ms budget is out of reach at this load without changing what the picture does. What is left, from the
    Iris Xe's profile of the branch (under the profiler, ms a frame) and the build PC's timers inside the calls:

    | Share | ms | What it is |
    |---|---|---|
    | The batteries | 0.64 | `IafSite.tick` 0.36: about 3,260 terrain samples a tick on 8–9 lines of sight, hardly any asked twice (build PC); their targets 0.15 |
    | The weapons' update | 0.76 | each missile's step and placement 0.20, its smoke head 0.22, the jam rolls 0.10, the radar's contacts 0.04 |
    | The smoke | 0.36 | `IafSmoke.lay` 0.19 (the ribbons' vertices uploaded), the flames placed 0.09 |
    | The drones | 0.36 | `IafSalvo.step_placed` 0.27; on the build PC a call of five drones takes 26 µs: the step 7, the nodes' two writes 1.7 µs a drone, the rest their records and the store |
    | The ballistic missiles | 0.21 | `IafBallistic.step_all` 0.10, the re-entry glows |

    Most of it is fixed by the work itself: a terrain sample every 20 m on the lines that run near the ground (about
    110 ns each on the build PC), one transform write per drawn unit (the engine passes it to every mesh of the
    model), and the smoke's vertex uploads. Reading the drones' terrain under one lock for the whole step was
    measured and gained nothing, so it is not kept.
  - The best design option (inferred, not built): the batteries' ticks on a Rust worker thread, started when the
    frame's targets are known and applied in the next frame (a battery decides every 0.5 s; its decisions come one
    frame later), which takes about 0.5 ms off the main thread; and the drones and ballistic missiles drawn as
    instances of one multimesh per type (one buffer write a frame instead of a node per unit), which takes most of
    the node writes. Together about 1.6 ms on the Iris Xe at this load: still over 1 ms. The batteries tick a fixed
    10 times a second in all, so their share a frame falls as the frame rate rises (0.36 ms at 23 frames a second).

- **The batteries' ticks on a thread** (13 December 2026; [../../docs/ai.md](../../docs/ai.md) §27.5). The ticks due in
  a frame run on a thread of their own (`IafSiteWorker`) and their decisions are applied in the next frame. A battery
  decides every 0.5 s, so its launches, locks and moves now come one frame later. Between the two frames a site's
  `IafSite.state()` already shows the decision (its rounds taken, its phase), and a writer of the height field or the
  scenery (the terrain streamed, a blast) waits for the batch to end.
  - How the delay is kept stable: `start` returns only once the thread holds the sites and the terrain, so the
    terrain samples are this frame's, whatever is streamed or blasted meanwhile. The next frame's step waits for the
    thread before anything reads the sites. The same inputs then give the same decisions, one frame later, however
    long the thread took. Checked: `test_batteries.gd` run twice with `--fixed-fps 30` printed the same launches,
    times and targets.
  - One rule kept by hand: a battery used to see the interceptors another battery launched earlier in the same frame,
    and the layers leave a threat to the interceptors already flying at it. All batteries tick in the same frame, so
    the thread counts the launches of the layered batteries before it in the batch as flying. A launch the frame
    after cannot make (no sight from the launcher, the target gone) is then still counted for that tick.
  - Iris Xe (1920 × 1080, the same bench at its default load, two runs each, main 1617aaa9d against the branch on
    the same day): the sites 0.66 / 0.66 → 0.33 / 0.33 ms, the hosts 1.66 / 1.66 → 1.37 / 1.33 ms, the picture's
    CPU 2.64 / 2.10 → 2.17 / 2.12 ms. The weapons' update (+0.98 / +0.44 before, +0.80 / +0.79 after) is measured
    against the window without the picture, so it swings between runs; the hosts are the figure compared.
  - What is left of the sites (0.33 ms) is the scripts' part: each battery's targets made for it and its decision
    applied.
  - The threats as multimesh instances: not built. The drones' and the ballistic missiles' node writes are about a
    third of their Rust calls (0.27 + 0.10 ms under the profiler), so about 0.1 ms at most. Each threat must also keep a
    node of its own: the runtime's visibility and destruction motion, the glows and the nozzle hang on it. A
    multimesh would also lose the per-model detail (`ModelDetail.apply`) and the per-instance glow settings, so it
    would not look the same.
  - Still over the 1 ms budget: about 2.1 ms on the Iris Xe at this load. Under 1 ms needs fewer things done per
    frame, not the same things done faster.
- **Update rates tried** (14 December 2026, the user: "air defence: can you do any better?", changes of timing
  allowed). Measured with the bench's profile (`tools/gd_profile.py`) on the Iris Xe, main 7265cbde9 against the
  branch on the same library:
  - The drones' places written at a rate by distance: tried and dropped. Each drone was still stepped every frame,
    but a cruising drone no missile flew at had its record, store entry and node written only as often as it moves
    a quarter of a milliradian seen from the player's jet (half a pixel of a 1080p view 50° across, docs/views.md §4),
    at most every 0.5 s. At the bench's 15–20 km that is every second frame at most, and only for the drones not yet
    engaged: `IafSalvo.step_placed` 0.272 → 0.255 ms, the drones' host 0.41 / 0.43 → 0.40 / 0.38 ms, within the
    runs' spread. A looser bound moves the drones by a visible step, so it is not kept.
  - The ballistic missiles' glow written only when it changed by more than 0.2 %, and a flame sized once per
    missile: no measurable change (the glow 0.052 → 0.057 ms), dropped.
  - The batteries' decision period: kept at 0.5 s. The radar of Iron Dome and David's Sling turns at up to 30 rpm[^iai-mmr],
    one look every 2 s, so a 2 s period for those batteries has a source. Of the sites' 0.34 ms about 0.26 ms
    scales with the ticks, but the Arrows' ticks still need the frame's targets every 0.5 s, so the gain is about
    0.06 ms, for later launches against ballistic missiles. Not built.
  - The lines of sight cached for a scan period: not built. They run on the sites' thread; the main thread waits
    for it 0.012 ms a frame (`IafSiteWorker.finish`) and hands it over in 0.021 ms (`start`).
- **Kept from this round** (behaviour unchanged): the hostile jets' list made once a frame and shared by the batteries
  that read it, the interceptors at each threat counted once a frame for all the layered
  batteries, the jam roll skipped at once for a target that cannot jam, and the TSD's SAM sites found among the units
  only when the units change (`unit_serial` or the count, as the store reads them).
  - Iris Xe (1920 × 1080, the same bench at its default load, main 8b0b0d8cb's scripts and the branch's on the same
    library, run in turn main, branch, main, branch): the sites 0.41 / 0.34 → 0.30 / 0.29 ms, the hosts 1.52 / 1.33 →
    1.26 / 1.26 ms, the picture's CPU 2.50 / 1.90 → 1.71 / 1.57 ms (the weapons' update +0.98 / +0.57 → +0.45 /
    +0.32, measured against the window without the picture, so it swings between runs); 10.8–11.0 interceptors alive
    on average.
  - The same outcome: the bench's threats flown headless for 150 s at 20 frames a second (`BENCH_OUTCOME=150`, seeds
    1–3, the build PC) end the same on main and on the branch: 2 drones brought down, 18 still flying, the 8 Emads
    landed. The 20 seeded wars of the campaign (`wars_by_numbers_hold_the_real_wars_shares_and_length`) are not
    touched by the picture's code (`iaf-campaign` reads none of it): 86.2 % of the ballistic missiles intercepted,
    545.5 a war, 66 % of the launchers destroyed, 19 of 20 wars won.
  - The picture's CPU is about 1.6–1.7 ms at this load (commit c905cdfde). What is left is the same work per drawn
    unit every frame (each drone's and missile's place, the smoke's vertex uploads, each missile's trail head); at the
    bench's distances a slower rate for any of it either saves under 0.05 ms or moves things by a visible step.
- **The CPU budget is 2 ms** (15 December 2026, the user, asked "Accept air defence at ~1.7 ms with the budget raised
  to 2 ms?": "yes"). The air-defence picture's CPU budget on the Iris Xe at 1080p is 2 ms a frame, with the GPU's 2 ms
  unchanged. The accepted measurement is 1.6–1.7 ms at the bench's default load, 0.3–0.4 ms under the budget.

### 16.7 The player's danger

- **Our interceptors do not shoot at him:** the batteries take only hostile threats (the IFF; inferred as the real
  rule).
- **The engagement zones:** each battery's engagement zone is a volume over it (its system's height band and range,
  §15.1); the briefing map draws them, the DED and the moving map show the zone the jet is in, and the AWACS calls "Kidon
  1, you are in the Arrow zone, leave east" (proposal; the wording follows the radio terms when written).
- **What can hit him** (inferred): an interceptor's proximity burst within its blast radius (the existing blast damage),
  the falling debris of an intercept (a small chance per second inside the debris cloud), and a threat itself (a drone
  flown through at gun range). Nothing else: the game does not add friendly-fire shots.
- **The rule's place:** the danger is the world's physics (the burst, the debris), not a scripted penalty; the debrief
  lists any damage by its cause.

### 16.8 The jobs

1. Ballistic flight and the re-entry light (Rust, GDScript light): medium. The flight built (7 December 2026); the
   re-entry light not started.
2. Interceptor records, stages, vertical launch, the exo kill vehicle (Rust, `missile.rs`): medium. Built (7 December
   2026), the stages as one burn.
3. Friendly batteries: the site's side, the threat-picking rule, the defended areas (Rust, `site.rs`): medium. Built
   (7 December 2026).
4. Drone `Spec`s for the Shahed-238 and the cruise missile (Rust): small. Built (7 December 2026).
5. Models: our own, six missiles and the David's Sling launcher (a script as `radars.py`): medium; approvals round for
   the looks.
6. Effects: more trails, the far flash, the burning debris, the goggles (GDScript, shaders): medium; measured on the
   Iris Xe.
7. Sounds: small.
8. The danger: zones on the maps, the AWACS's call, the debris chance: small. The zones on the maps and the call
   built (7 and 10 December 2026, §13.3); the debris chance not started.

### 16.9 The models obtained

The user's word, 6 December 2026: "Download where available". Eight Sketchfab models are downloaded (the user's own
download, the same day), each CC BY 4.0 by its page and its `license.txt`[^sf-models]. Seven are in the game under
`shared/extra/models/` (`tools/enemy_models/convert.py`, credited in docs/credits.md, the setup wizard's Attributions
and the credits roll); the eighth, David's Sling's launcher, is replaced by our own (below). Each is checked beside a photograph on Wikimedia Commons[^commons-refs] and
changed by us where it differs:

| model | id in the game | author | source faces | in the game | real size used | beside the photographs |
|---|---|---|---|---|---|---|
| Tamir | `tamir` | netanel246135 | 2,618 | 2,490 triangles, 156 KB | 3 m[^w-dome] | matches: the body, the canards, the dark nose |
| Emad | `emad` | JamesMartinCNS | 5,704 | 3,000, 224 KB | 15.86 m (15.86–16.6 m[^csis-emad]) | matches: the slim body, the cone nose, the fins |
| Ghadr-1 | `ghadr1` | JamesMartinCNS | 19,476 | 3,000, 137 KB | 15.86 m (15.5–16.58 m[^w-ghadr]; inferred) | the shape matches; painted the photograph's khaki (the source light grey) |
| Shahab-3 | `shahab3` | JamesMartinCNS | 143,624 | 6,000, 233 KB | 16.58 m[^csis-shahab] | the shape and the fins' size match the 2009 parade; the fins rebuilt as plates (the source's tore open when reduced), its back faces dropped, painted the parade's yellow |
| Paveh | `paveh` | Chenzoss | 120,000 | 3,000, 156 KB | 7.24 m, the Soumar's[^csis-soumar] (the Paveh's is open) | the blue body, the wings and the engine pod above match the 2023 parade; one fin under the tail replaced by four tan tail fins in an X, a dorsal fin added, the mirrored lettering on the right side turned |
| Iron Dome launcher | `irondome_launcher` | Chenzoss | 119,999 | 12,000, 839 KB | 6.6 m long (inferred: the box sized for the 3 m Tamir; no launcher size is published[^csis-def]) | the towed frame and the 20-cell box match; the box raised from about 26° to 68° with its cradle, two rams of ours for its struts, its brown camouflage evened to sand, the arrow-headed mast replaced by a thin one |
| Arrow launcher | `arrow_launcher` | Chenzoss | 119,998 | 11,000, 906 KB | 12.1 m long (inferred: the canisters 7 m for the 6.8–7 m Arrow 2[^w-arrow]) | the trailer matches; the source holds four canisters (2 × 2), a third row added for six[^csis-def] |

- **Budgets** (for the Iris Xe): 3,000 triangles a missile, 6,000 the Shahab-3 (its many small parts collapse badly
  below that), 12,000 a launcher (the Arrow's reduced further before its added row); textures 512 px a missile and 1,024 px a launcher, as JPEG.
- **The Chenzoss models** each arrive at about 120,000 triangles with one texture set; their origin is not stated
  on their pages.
- **Not taken:** Chenzoss's "Iron Dome Launcher" (2a93a9f0…), a US 8×8 truck with a Patriot-style box, not the Iron
  Dome launcher in the photographs.
- **Other candidates found, not downloaded:** JamesMartinCNS's Khorramshahr, Zolfaghar, Dezful, Qiam and Sejil-2;
  Chenzoss's Kheibar Shekan (ours instead), Soumar and Sejjil-2 (each about 120,000 triangles); "Kh-55 Air-Launched Cruise Missile —
  Low Poly" by xFORTUNAx (4,572 faces); all CC BY 4.0[^sf-models]. The Kheibar Shekan is named in §13.1.
- **Login-free sources searched**, nothing of these types found: Wikimedia Commons (3D files: STL rockets and a
  Shahed-136), Poly Pizza and OpenGameArt (generic missiles only), NASA's 3D resources (space launchers only). The
  Smithsonian's 3D service refuses automated access and is not searched.

**Our own models** (`tools/enemy_models/missiles.py`, glTF under `shared/extra/models/<id>/`, one material with a small
palette texture; each matched to its reference photograph from that photograph's camera, side by side and outlined;
the photographs on Wikimedia Commons[^commons-prologue], not shipped). No downloadable model fits: Rudy27's
Shahed-238 is 1.96 million faces, JamesMartinCNS's "Quds 1" is not downloadable.

| model | id in the game | triangles | real size used | after the photographs |
|---|---|---|---|---|
| Kheibar Shekan | `kheibar_shekan` | 304 | 11.4 × 0.81 m (inferred: 14.1 diameters long in the side view, on the 0.81 m of a German estimate; Wikipedia also quotes 10.5 × 0.8 m[^w-kheibar]) | the 2022 parade's side view: the black cap, the two cones of the nose, four nose fins and four tail fins in an X, sand all over |
| Shahed-238 | `shahed238` | 368 | 3.5 m long, 3 m across[^csis-238]; the fuselage 0.43–0.5 m (inferred) | the 2024 Aerospace Park's front view: the cropped delta set high, the winglets up (the Shahed-136 beside it has them down), the air intake on the spine over the tail; black ("a black paint scheme"[^csis-238]); fitted from that photograph's camera, about 15 px off |
| Arrow 2 | `arrow2` | 280 | 7.0 m, the booster 0.8 m[^w-arrow] | the 2020 test's side view: the grey radome, the light kill vehicle with four small fins, the straight flare red on one half, the booster with its red foot; the kill vehicle 0.29 m across there (Wikipedia's 0.5 m second stage taken as the flare's middle) |
| Arrow 3 | `arrow3` | 200 | 0.53 m, the 21-inch tube it fits[^csis-arrow3]; 5.3 m (inferred: 10 diameters in MDA's launch frame of 2013 and at the full-size display at ILA 2024; no length is published) | the long ogive of the shroud, a small step to the body, no fins; dark grey as in the launch frame and the IAF's launch at dusk (the display is a white show finish) |
| Stunner | `stunner` | 392 | 4.95 m with its booster, the kill vehicle 3.38 m, the booster 0.305 m[^w-ds]; the kill vehicle 0.16 m (Rafael's full-size display; Wikipedia's 0.23 m estimate is wider) | the display: the metal tip and the drooped nose, four canards, two rows of four small fins at the kill vehicle's end, the booster's joint and four tail fins; white |
| David's Sling launcher | `davids_sling_launcher` | 812 | 11 m long; 12 canisters, each 0.52 m square and 5.15 m tall (inferred: they hold the Stunner and its 0.48 m fins; no launcher size is published[^csis-def]) | a semi-trailer, its high gooseneck with a low box and the power unit, the pack upright behind them three canisters along and four across, their tops level, standing on a lower frame in a well, the low deck with small boxes, the erector's strut, two axles; tan, the canisters cream with blue bands; fitted from the cameras of two photographs (its left side from above, its right side from the ground) |

- **Quds:** no free photograph of it was found (Wikimedia Commons, Wikipedia in three languages, the Iranian weapons
  shown at Anacostia). Iran Watch calls the Quds-1 the Houthi name of the Paveh, "visually identical"[^iranwatch-quds],
  so the game draws it with the Paveh's model (`paveh`); its 0.34 m diameter is the one measured size[^acw-quds].
- **The launch points:** David's Sling's twelve canister mouths are 6.15 m up, at x = ±0.28 and ±0.84 m across and
  z = −1.40, −1.96 and −2.52 m along (glTF metres, the front at −Z; `missiles.py` prints them as `TOP`).
- **The batteries' radars** (Arrow's Super Green Pine, the EL/M-2084 of David's Sling and of Iron Dome) are our own
  models: [../../docs/ai.md](../../docs/ai.md) §27.6.

### 16.10 The strike targets' models

The orchestrator's brief, 8 December 2026: the launchers, command posts, factories and radar stations of a day's
strike are drawn (the airbases' `target_shelter`, record 41, radius 9.75 m, drawn with its own model, the hardened shelter below), each after one real Iranian type or site. The user, 9 December 2026: "you can build
better yourself".
The models are built by `tools/enemy_models/targets.py` (Blender, glTF under `shared/extra/models/<id>/`), each the
model of a unit record (`data/db/units`) and each checked from its reference's camera beside it (photographs on
Wikimedia Commons[^commons-targets], not shipped; for the buildings, their OpenStreetMap outlines[^osm-targets]):

- **The vehicles** are low-poly parts, each baked by Cycles into one material: a 1,024 px colour atlas (the ambient
  occlusion baked into it) and a 1,024 px normal atlas. The parts' surfaces come from the CC0 ambientCG materials setup
  downloads (Metal016, Rubber004; docs/credits.md) and from decals the script draws (panel seams, doors, hinges,
  louvres, the porthole, the erector's lightening holes, the wheels' rims, bolts and tread).
- **The tractor** of both vehicles is "2007 Iveco Trakker 420 6x4" by tonielpro520 (CC BY 4.0, the user's own
  download of 9 December 2026, `assets/source/campaign_models/`): its 115,000 triangles do not decimate cleanly (its
  panels are separate shells), so its vertex colours (the red cab repainted white or olive, the rims picked out) and
  its surface detail are baked onto our own low-poly tractor measured off it. The P-18 radar model downloaded with it is
  a different radar on a Ural truck and is not used.
- **The buildings** keep their real outlines and have tiling materials: walls with windows or corrugated sheet,
  roofs, metal fittings and a chain-link fence cut out by its texture's alpha.

| record (the targets' kind) | model | real type | triangles | real size used | after the references |
|---|---|---|---|---|---|
| `target_tel` (launchers) | `emad_tel` | the Emad's semi-trailer launcher; the IDF named an Emad launcher it struck "loaded and ready" in western Iran on 18 June 2025[^inn-emad]; Ghadr launchers look the same in the parades (inferred) | 10,805: the tractor 4,092, the trailer 3,014, the erector 512, the launch stand 188, the Emad model's 2,999 | 21.7 m long, read off the 2019 parade's side view scaled by the missile's 15.86 m[^csis-emad]; the trailer 2.5 m wide, its housing 1.8 m high (inferred) | the white Trakker, a three-axle semi-trailer: the olive gooseneck with its equipment box and the erector's rams, the tan housing with its lockers, doors, porthole and ladder, the grey-green erector beams with their oval lightening holes, the cradle's clamps, the black launch stand folded up at the tail and reaching 1.35 m past it; the missile in sand paint as at the parades (the game's `emad` model, tinted) |
| `target_radar` (radars) | `matla_ul_fajr` | the Matla-ul-Fajr VHF early-warning radar; the IDF released footage of striking one on 15 June 2025[^db-matla] | 11,638: the tractor 4,092, the trailer and array 7,546 | 23.8 m from the tractor's bumper to the booms' tail; the two booms 14 m long at 8.5 and 14 m up, each post 3.8 m (inferred from the 2.5 m trailer in the photographs; Wikipedia gives 8 m set up for the first version, with 12 Yagis[^w-matla]) | as at the 2023 Kermanshah and 2020 Tehran exhibitions: an olive cab-over tractor, drawn as the Trakker (its make inferred), an olive semi-trailer with two equipment shelters on its gooseneck, a ribbed shelter body with roof rails, outrigger jacks down, the telescopic mast at its tail, two booms along the trailer (as parked), eight posts on each with a Yagi at either end; the Isfahan exhibition's one-boom set and the travel pack are not drawn |
| `target_building` (command posts) | `thar_allah_hq` | the IRGC's Thar-Allah headquarters in north Tehran, struck on 1 March 2026 as "the command responsible for defending Tehran"[^iranintl-tharallah] | 843 | the building's outline, 69 × 79 m (OSM way 954882643, `military=office`); 13 m high in three storeys, the atrium 16 m (inferred); the walls reach 8 m below the ground for a slope | cream plaster walls with a row of windows per storey on a concrete plinth, a parapet, a flat concrete roof with stair towers, air-handling units and vents, the glazed atrium in the middle, a fence 14 m out (all inferred; the satellite imagery, looked at only, shows white roofs and the grey atrium) |
| `target_af_command` (the air force command centre) | `af_command_hq` | the headquarters of the air force at Doshan Tappeh, east Tehran ("ستاد فرماندهی نیروی هوایی", OSM way 508831405[^osm-targets]) | 1,794 | three blocks of the site's OSM outlines (ways 1466837069, 1466837070, 1466837080); the storeys and heights inferred | grey stone office blocks with bands of windows, flat roofs with their plant, a lattice mast with antennas and dishes, a covered way between two blocks, a walled yard (all inferred) |
| `target_plant` (production) | `qods_plant` | Qods Aviation Industries' plant in Tehransar, west Tehran, a drone plant struck in 2026[^kcl-fasi] | 5,262 | the core block of the site's OSM outlines, 172 × 206 m (ten halls of 700–3,400 m²); halls over 1,500 m² 10 m at the eaves, the rest 7 m (inferred) | steel halls of light corrugated sheet on a concrete plinth with a strip of light panels under the eaves and roller doors, off-white roofs pitched 8° with light strips, a ridge cap and turbine vents, a fence 12 m round the block (all inferred; the satellite imagery, looked at only, shows off-white roofs) |
| `target_plant_khojir` (the Khojir missile plant) | `khojir_plant` | the solid-propellant plant at Khojir, east of Tehran[^wp-khojir] | 4,378 | the halls' OSM outlines about 35.6816° N, 51.6537° E[^osm-targets], set round the campaign's own target point 7 km from there, which is the middle hall's (way 1111032073), each hall on its own terrace of the sim's slope; heights inferred | halls of pale, streaked sheet at angles to each other, two of them behind earth berms: many of the site's buildings are "surrounded by large dirt berms"[^ct-khojir]; a casting tower, its tanks and a fence (which halls have berms, the tower and the tanks inferred) |
| `target_plant_isfahan` (the Isfahan missile plant) | `isfahan_plant` | the missile plant at Isfahan; no source publishes its outline | 5,492 | laid out as the military industry site of OSM area 864225915 looks in satellite imagery (looked at only; inferred) | rows of like halls under blue, red and grey sheet roofs on a paved ground, an office block at the gate, a water tower, a wall with corner towers (inferred) |
| `target_shelter` (aircraft shelters; the record comes with the logic that uses it) | `hardened_shelter` | the 8th Tactical Air Base's shelters at Isfahan, a row of four of which three were holed from above by 9 March 2026[^twz-has]; Hamadan's new shelters are also arched, about 25 × 30 m[^dsa-has] | 436 | OpenStreetMap's outlines of that row, 19.5 × 34.6 m each, 21.3 m apart along 123°, the doors to 212° toward the apron (ways 1198397958–61, "Military Hangar"[^osm-has]); 7.5 m high, the doors' opening 16 × 6 m (inferred: a TAB-VEE's height for its width; a swept F-14 fits) | a barrel vault of bare pale concrete with a rounded back, the flat headwall at the other end with two sliding steel door leaves under their guide beam, rails across the front, two vents on the crown (the light spots in the imagery), on the dark concrete strip under the row and 24 m in front of it (the vaults, their rounded backs, flat ends, narrow gaps and dark pad as in the imagery; the doors inferred) |

- **The set-up** (built 13 December 2026): the erector (`emad_erector`), the launch stand (`emad_stand`) and the
  missile (`emad`) are parts of their own that turn on one hinge at the trailer's tail, 1.35 m up (glTF: 10.85 m behind
  the model's origin). Over the set-up's 600 s, the erector raises the missile upright in 240 s while the stand
  unfolds under its tail, down to the ground, the missile's base 2.04 m up and 13.1 m behind the model's origin. The
  erector then lowers back empty over 120 s and is down 60 s before the launch, so the missile stands alone on its
  stand when it fires. After the launch, the stand folds up in 120 s of the 300 s stow. A destroyed TEL keeps its
  pose. The angles are Rust's (`iaf_ai::launcher`, `IafTel.step`: `erector`, `stand`, `loaded`); `flight/range.gd`
  `pose_tel` turns the parts. The timings are inferred.
  - The erector lowered before the launch is the default taken from the photographs. The 2015 Emad test's photographs
    from behind show the missile upright on its stand with nothing beside it above the trailer, before and at
    lift-off[^commons-emad-test]. A Shahab-3 launch from the same kind of semi-trailer, seen from its right front,
    shows the erector lying flat on the trailer as the missile leaves the stand[^commons-shahab-launch]; one from the
    front shows nothing upright beside it either[^commons-gp2]. The raise's and the stow's timing and the stand's frame
    are inferred.
  - The stand's frame is drawn as a black block: its folded height above the housing and its overhang past the tail
    are read off the 2019 parade's side view[^commons-targets], its table height off the 2015 photographs from behind.
- **The unit records:** `target_tel` (radius 10.75 m), `target_radar` (39, 11.9 m, a soft trailer's strength),
  `target_building` (37 m), `target_plant` (40, 85 m), and `target_af_command` (42), `target_plant_khojir` (43) and
  `target_plant_isfahan` (44) with the radius and strength of the record they split from; the record's radius and strength decide the damage as for any
  unit, so a hardened post or a plant's single hall is not modelled (§9.4 item 5). `target_shelter` (41) has a radius of
  9.75 m (half its width: the blast rule is per map axis) and draws the shelter model at scale 1 (gltf.gd UNITS name
  `HARDENED SHELTER`).
- **Textures:** each vehicle 2 × (1,024 px colour + 1,024 px normal), the missile's own two; the HQ seven materials
  (the façade 320 × 580 px, the rest 512 px or less), the plant five (the hall wall 1,024 × 512 px); all JPEG in the
  .glb, compressed to S3TC with mipmaps at load (`shared/util/gltf.gd`), with LODs (UNITS). The shelter: four
  materials (the concrete and the pad 512 × 256 px, the door 489 × 336 px, the rails' steel 512 px).
- **Open:** the radar's tractor make; the radar's version and mast height; the buildings' storeys; the Isfahan
  missile plant's site; the radar's travel pack; the shelter's height and
  doors (no ground photograph found).
- **The cost:** §16.6.
- **Pictures:** `modern-iaf/tests/_target_models_shot.gd` (each from its reference's camera on the range, then as a
  strike sees it; with `SHOT_PLACE=campaign` on the Iran map at day 1's launchers); the shelter's
  `modern-iaf/tests/_target_shelter_shot.gd` (Isfahan's row of four as OpenStreetMap places them, from above, at its doors, from behind and as
  a strike sees it; `SHOT_BENCH=1` six).

## 17. Phases

In order; each phase ends playable and tested, and waits for the user's word before the next.

1. **The core without a flight** (built 7 December 2026, the numbers inferred): the record format (in the library, no
   compiler step), the state, the planner, the resolver, the enemy's turn and the goals, our air defence with its
   stocks (§15); a whole campaign resolved by numbers in a headless test. The defensive days' larger CAP (§14)
   built 10 December 2026.
2. **The screens** (built 7 December 2026): the Campaign screen and the day as approved (A165), and the day's
   results (A168), on the core; `task_cap` says פטרול (§2). A flight's Briefing and Fly go through one hook
   (`campaign_page.gd` `mission_for`): the prologue's mission file, or the day's mission the campaign writes (phase 6).
3. **The prologue, 13 April 2024** (§13; needs no terrain beyond today's box), in this order:
   - threats placed by a mission, the Shahed-238 and cruise-missile specs, the CAP task against drones and the leaker
     goal (§13.3);
   - the ballistic flight, the friendly batteries and the interceptor records (§16.4);
   - our own models (§16.2; the downloaded seven and ours are merged, §16.9; the looks on the Approvals page), the effects measured on the Iris Xe (§16.3, §16.6), the
     sounds (§16.5) and the danger (§16.7);
   - the mission itself, as Epic Fury's first mission (built 7 December 2026, §13.3).
4. **The route and Iran's terrain** (§10, option E): the map, merged; the true heading and the sun by position, built
   (10 December 2026); the origin re-base of §10.4, built (10 December 2026); the Iranian targets and sites as data (built 10 December 2026,
   §9.4 item 8).
5. **Placing the enemy from a mission** (what the prologue did not already build) and the missing flight tasks (§9.4
   items 2–3), the launchers (item 4), and the Yak-130 (§3); built 10 December 2026: the S-300's network, the
   launcher hunt, the Yak-130 pair over Tehran (drawn with its own model, §16.2), and the
   Iranian airbases' hardened shelters as targets (§9.4 items 5 and 8; drawn with their own model, §16.10).
6. **The player's flight live** (built 8 December 2026, §9.3): the package to mission, the bubble, the results by unit
   id (§9.4 item 6, for the units the mission places). The bubble is the player's four-ship and its target's area;
   the package's other flights fly live once the package lead exists (§9.4 item 1).
7. **The whole sortie in play** (built 10 December 2026): the package from take-off through the tanker to the target
   and home, with the time compression (x4, the C key). `modern-iaf/tests/test_campaign_sortie.gd` flies day 1 hands
   off under a test's pilot (the player's jet flown by the AI lead's tree, docs/ai.md §8.7): the start and the taxi
   from parking, the take-off, the tanker (the player's jet and each wingman on the boom), the push, the target's
   sites on, the GBU-31s released in their LAR and hits, home, the landing and the stop, the day's results recorded.
   The legs at their real lengths are checked in Rust first (`crates/iaf-ai/tests/lead.rs`, `refuel.rs`).
8. **Tuning** (built 13 December 2026): the war runs to day 40 with about 400 launchers (§8); the hunt and the
   salvo by their counts (§9.4 item 4); the planner strikes one group of each set a day before a second of the same
   set, so command, the airbases and production are struck while the launcher hunt goes on (§7.1); the interceptors'
   stocks and rates (§15.2, §15.3). `crates/iaf-campaign/tests/campaign.rs` holds the shares and the length over 20
   seeds.
9. **Later:** Syria 2025 and Gaza as data; the October 2024 attack and the June 2025 war as missions like the prologue
   (listed, not started); the near-future campaign's real-time work (§12).

## 18. Open questions for the user

What the user has not decided, each with the recommendation. His decisions are in §1.

1. **The prologue under Single missions** (proposal, a new element): besides being the campaign's first mission, is
   The Great Drone Night also under Single missions? Recommended: yes, the same mission file.

[^alma]: Alma Research and Education Center, damage assessment of Iran's 25 missile bases (each base's coordinates;
    imagery of June 2025), https://israel-alma.org/?p=53060
[^gs-ad]: GlobalSecurity, "Iran Air Defense - SAM Sites" (the SA-10 site "Tehran SW"), second-hand from a search
    engine's quote: the page refused automated reading,
    https://www.globalsecurity.org/military/world/iran/air-defense-sites.htm
[^wp-khojir]: Wikipedia, "Khojir" (35°39′52″N 51°43′45″E; the Shahid Hemmat Industrial Group's missile plant),
    https://en.wikipedia.org/wiki/Khojir
[^ct-khojir]: Critical Threats, "Israeli Retaliatory Strikes on Iran",
    https://criticalthreats.org/analysis/israeli-retaliatory-strikes-on-iran
[^ourairports]: OurAirports, airports.csv and runways.csv (public domain): Kermanshah OICC, Tabriz OITT, Hamadan
    OIHH, Hamadan Nojeh OIHS, Isfahan OIFM, Mehrabad OIII, https://ourairports.com/data/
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
[^mako-hunt]: Mako, ""ציד המשגרים" באיראן, המשמעות בירי לישראל - והספק" (an operator "spots a launcher leaving
    a tunnel"), through a search engine's summary, https://www.mako.co.il/pzm-soldiers/Article-1cad7f91d07dc91026.htm
[^jns-hunt]: I. Ilnai, JNS, "Inside the Israeli Air Force's hunt for Iran's launchers", 3 April 2026,
    https://www.jns.org/feature/inside-the-israeli-air-forces-hunt-for-irans-launchers
[^kikar-datak]: Kikar HaShabat, 14 June 2026, "נפתח השבוע דיר תת-קרקעי (דת"ק) חרדי בבסיס חיל האוויר תל-נוף",
    https://www.kikar.co.il/security-news/haredi-technicians-tel-nof-f15-base
[^osm-shelters]: OpenStreetMap ways 1198397958–1198397961 (Isfahan, "Military Hangar") and 1292038198, 1292038199,
    530406739, 530406740 (Mehrabad, aeroway=hangar), © OpenStreetMap contributors, ODbL 1.0,
    https://www.openstreetmap.org/way/1198397958
[^jns-totals]: JNS, "IDF conducted 10,800 strikes, dropped 18,000 munitions during Roaring Lion", 10 April 2026,
    https://www.jns.org/news/israel-news/idf-conducted-10-800-strikes-dropped-18-000-munitions-during-roaring-lion
[^mil-ceasefire]: Military.com (AP), "US, Israel and Iran agree to 2-week ceasefire, but details remain unclear",
    8 April 2026, https://www.military.com/daily-news/2026/04/08/us-israel-and-iran-agree-2-week-ceasefire-details-remain-unclear.html
    (through a search engine's summary).
[^jdn-tanker]: JDN, IDF Spokesperson's footage of Israeli tankers refuelling fighters on the way to Iran,
    https://www.jdn.co.il/video/2428992/ (through a search engine's summary).
[^twz-yak]: The War Zone, "Israeli Air Force first to claim F-35 air-to-air kill of a crewed aircraft", 4 March 2026,
    updated 5 March (the Yak-130; the unconfirmed counter-drone reports; Su-22s destroyed on the ground),
    https://www.twz.com/air/israeli-air-force-first-to-claim-f-35-air-to-air-kill-of-a-crewed-aircraft
[^avi-su24]: The Aviationist, "Qatar shot down two Iranian Su-24s", 2 March 2026,
    https://theaviationist.com/2026/03/02/qatar-shot-down-two-iranian-su-24s/
[^walla-patrol]: A. Schwartz, Walla News, "בלדה לקרבות אויר", 14 May 2010 (pilots' quotes),
    https://www.walla.co.il/news/israel/1674210
[^mako-order]: IDF website through N12 (mako), "אולי לא שמעתם עליהן - אבל אף טיסה מבצעית לא ממריאה בלעדיהן", 16
    December 2018 ("כשמפקד הטייסת מקבל מהמטה המבצעי את פקודת המשימה"),
    https://www.mako.co.il/pzm-magazine/Article-7e42931f385b761006.htm
[^mako-pm]: S. Levi, N12 (mako), "הכל מתחיל כאן: כך מאמנים את טייסי חיל האוויר לתקיפה", 23 October 2020 ("את פקודת
    המבצע המקורית לטיסה"), https://www.mako.co.il/pzm-magazine/Article-f8d76077d704571026.htm
[^mako-mats]: S. Levi, N12 (mako), "עמדות שיגור תת-קרקע הושמדו במטס תקיפה ממוקד", 28 March 2024 (the IDF's report),
    https://www.mako.co.il/pzm-soldiers/Article-e7718eb5ed58e81027.htm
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
[^ih-summary]: Israel Hayom, the IDF's final summary of the 2026 war (about 550 missiles at Israel, 90 ballistic impacts, 64
    of them cluster missiles), through Daily Alert, 19 April 2026, https://dailyalert.org/archive/index.php?id=97230
[^jns-0327]: JNS, "Despite cluster challenge, Israel maintains high interception rate against Iranian missiles", 27
    March 2026, https://www.jns.org/analysis/despite-cluster-challenge-israel-maintains-high-interception-rate-against-iranian-missiles
[^ain-killed]: All Israel News, "At least 42 killed, over 7,000 injured in Israel during Operation Roaring Lion", 11
    April 2026, https://allisraelnews.com/at-least-42-killed-over-7000-injured-in-israel-during-operation-roaring-lion-fight-against-iran-and-hezbollah
[^ynet-array]: Ynet, on the air defence's interceptions (about 2 November 2023): "חיל האוויר, ובתוכו מערך ההגנה
    האווירית, פרוס מדרום לצפון"; "טיל שיוט שפוצץ על-ידי מטוס ה'אדיר'"; "והזניקו מטוסי קרב… שיירטו אותו",
    https://www.ynet.co.il/news/article/sjeicbbqt
[^mod-rl]: Israel Ministry of Defense, "Israel MOD concludes evaluation of advanced systems' performance in Operation
    Rising Lion" (86 % of ballistic missiles, more than 99 % of drones), 1 July 2025,
    https://www.mod.gov.il/en/press-releases/press-room/israel-mod-concludes-evaluation-of-advanced-systems-performance-in-operation-rising-lion
[^csis-arrow3]: CSIS Missile Threat, "Arrow 3 (Israel)", updated 13 October 2026, https://missilethreat.csis.org/defsys/arrow-3/
[^w-arrow3]: Wikipedia, "Arrow 3" (the intercept above 100 km, from a defence source it quotes; second-hand),
    https://en.wikipedia.org/wiki/Arrow_3
[^csis-arrow2]: CSIS Missile Threat, "Arrow 2 (Israel)" (100 km range, 50 km altitude; second-hand from a search
    engine's quote), https://missilethreat.csis.org/defsys/arrow-2/
[^csis-ds]: CSIS Missile Threat, "David's Sling (Israel)", updated 13 July 2021, https://missilethreat.csis.org/defsys/davids-sling/
[^ynet-hunt]: Ynet, Ron Ben-Yishai, "Beyond interception: How the IDF 'hunts' missile launchers in Iran" ("an estimated
    2,500 ballistic missiles stockpile and nearly 400 launchers"; no date on the page), https://www.ynetnews.com/opinions-analysis/article/bjua3fwnxl
[^alg-launchers]: Algemeiner, "Iran Has One-Third of Its Missile Launchers Left, IDF Assesses" (about 160 of an
    estimated 500 left), 11 March 2026, https://www.algemeiner.com/2026/03/11/iran-has-one-third-missile-launchers-left-idf-assesses/
[^bi-arrow]: Business Insider (on AOL), "How Israel used Iran's massive attacks to enhance its top ballistic missile
    shield" (Arrow's chief engineer: "at least 90% of the missiles that it targeted"), 26 June 2025,
    https://www.aol.com/israel-used-irans-massive-attacks-135530668.html
[^mm-hoffmann]: Fabian Hoffmann, Missile Matters, "How Did Israel's Missile Defense Perform in the '12-Day War'?" (Arrow's
    chance per interceptor "likely around 80 to 90 percent"), 29 June 2025,
    https://missilematters.substack.com/p/how-did-israels-missile-defense-perform
[^csis-dome]: CSIS Missile Threat, "Iron Dome (Israel)", updated 13 July 2021, https://missilethreat.csis.org/defsys/iron-dome/
[^kipa-beam]: Kipa, the first Iron Beam (אור איתן) system handed to the IAF, 28 December 2025 ("תצטרף למערך ההגנה
    האווירית"), https://www.kipa.co.il/1217146-0
[^npr-thaad]: NPR, "The U.S. is sending a THAAD missile defense system to Israel", 13 October 2024 (the launchers per
    battery second-hand), https://www.npr.org/2024/10/13/g-s1-28084/us-israel-thaad
[^bd-patriot]: Breaking Defense, "Israel retires Patriot air defenses as native air defense systems step up", May 2024,
    https://breakingdefense.com/2024/05/israel-retires-patriot-air-defenses-as-native-air-defense-systems-step-up/
[^toi-palmachim]: Times of Israel, "Test missile blasts off from coastal air force base" (Palmachim used for Arrow 3
    tests; second-hand from a search engine's quote), https://www.timesofisrael.com/test-missile-blasts-off-from-coastal-air-force-base/
[^globes-cost]: Globes, on the interceptors' costs (second-hand from a search engine's quote),
    https://en.globes.co.il/en/article-1001539618
[^mod-arrow]: Israel Ministry of Defense, "Israel MOD to accelerate Arrow interceptor production", 6 April 2026,
    https://mod.gov.il/en/press-releases/press-room/israel-mod-to-accelerate-arrow-interceptor-production; the estimate
    of 122 of about 150 Arrows used by 24 March 2026 is RUSI's and the Payne Institute's, second-hand from a search
    engine's summary of the press.
[^globes-thaad]: Globes, on THAAD in Israel (92 intercepts in June 2025, about $12.7 M a round, about 100 built a year),
    24 March 2026, https://en.globes.co.il/en/article-1001538340; 22 of 48 used by 24 March 2026 second-hand as above.
[^ynet-thaad]: Ynetnews, on the THAAD rounds the US fired in June 2025 (CNN: more than 100, maybe 150), July 2025,
    https://www.ynetnews.com/article/bydykiewlx
[^toi-arrow]: Times of Israel, "Israel running low on Arrow interceptors, US burning through its systems too – WSJ", 18
    June 2025, https://www.timesofisrael.com/israel-running-low-on-arrow-interceptors-us-burning-through-its-systems-too-wsj/amp/
[^semafor]: Semafor, "Israel is running critically low on interceptors, US officials say", 14 March 2026,
    https://www.semafor.com/article/03/14/2026/israel-is-running-critically-low-on-interceptors-us-officials-say
[^toi-deny]: Times of Israel live blog, the IDF denying the reports of a critical shortage, March 2026,
    https://www.timesofisrael.com/liveblog_entry/idf-indicates-that-its-not-running-critically-low-on-missile-interceptors-denying-recent-reports/
[^calcalist]: Calcalist, on David's Sling used to save Arrows (second-hand from a search engine's quote),
    https://www.calcalistech.com/ctechnews/article/r1z2xjzbge
[^npr-nevatim]: NPR, "Satellite images show dozens of Iranian missiles struck near an Israeli air base", 4 October 2024,
    https://www.npr.org/2024/10/04/nx-s1-5140058/satellite-images-dozens-iranian-missiles-struck-near-israeli-air-base
[^toi-numbers]: Times of Israel, "The Israel-Iran war by the numbers, after 12 days of fighting", 24 June 2025,
    https://www.timesofisrael.com/the-israel-iran-war-by-the-numbers-after-12-days-of-fighting/
[^maariv-scramble]: Maariv, 30 September 2026 ("ומוזנקים מטוסי קרב לצורך זיהוי וליווי"),
    https://www.maariv.co.il/news/military/article-1372289
[^ynet-dimona]: Ynet, on the hits at Dimona and Arad, March 2026 ("פספסו מיירטים טילים בליסטיים"),
    https://www.ynet.co.il/news/article/sjgany25ze
[^sf-models]: Sketchfab, each model's page and its public API's licence ("by", CC BY 4.0), read 6 December 2026:
    https://sketchfab.com/3d-models/tamir-irondome-missile-1687bfb21ae0442d995d1507c97fa49b,
    https://sketchfab.com/3d-models/emad-fef04dfdbd2743e3b73dafaa70df6772,
    https://sketchfab.com/3d-models/ghadr-1-3c00e3992c874da4ac4b43466cc94931,
    https://sketchfab.com/3d-models/shahab-3-4fd51670824f4553a9a3186fbbb26576,
    https://sketchfab.com/3d-models/paveh-a50623d70b8a4555bdeee0b282550159,
    https://sketchfab.com/3d-models/iron-dome-missile-defense-system-4c9aab0f3c014274b921e0a8c3638eee,
    https://sketchfab.com/3d-models/israels-arrow-3-missile-defense-system-8da85bde4ad34980befc9f8dbd148b08,
    https://sketchfab.com/3d-models/david-sling-israel-defense-launcher-5ac2263c6d3f409e98e6c7554d3ebccf; the candidates
    not downloaded by the same search, https://sketchfab.com/jamesmartincns, https://sketchfab.com/Chenzoss,
    https://sketchfab.com/3d-models/kh-55-air-launched-cruise-missile-low-poly-8a75b43ab65e43b39507d0d1d4ae2c03
[^commons-refs]: Wikimedia Commons: "IDF Iron Dome 2021.jpg" (CC BY-SA 3.0), "Emad missile by Tasnimnews 01.jpg" (CC BY
    4.0), "Ghadr-missile.jpg" (CC BY 3.0), "Shahab 3 MRBM.jpg" (CC BY 3.0), "Sacred Defence Week parade, 2009, in Tehran (010).jpg" (CC BY 4.0),
    "Ghaqr F Missile at the Anniversary of Islamic Revolution 2018 01.jpg" (CC BY 4.0), "Sacred Defence Week parade, 2023,
    in Tehran (020).jpg" and "(107).jpg" (CC BY 4.0), "Iron Dome Battery Deployed Near Ashkelon.jpg" (CC BY 2.0), "Arrow missile trinity.jpg"
    (public domain), "David-Sling-0016.jpg" (CC BY-SA 3.0), https://commons.wikimedia.org/wiki/File:<name>; not shipped
[^w-dome]: Wikipedia, "Iron Dome" (the Tamir: 3 m, 160 mm, 90 kg, after Jane's), https://en.wikipedia.org/wiki/Iron_Dome
[^w-ghadr]: Wikipedia, "Ghadr-110" ("a length of 15.5 to 16.58 meters"), https://en.wikipedia.org/wiki/Ghadr-110
[^w-arrow]: Wikipedia, "Arrow (missile family)" (Arrow 2: 6.8–7 m), https://en.wikipedia.org/wiki/Arrow_(missile_family)
[^w-ds]: Wikipedia, "David's Sling" (the Stunner with its booster about 4.95 m, estimated),
    https://en.wikipedia.org/wiki/David%27s_Sling
[^csis-emad]: CSIS Missile Threat, "Emad" (length 15.86–16.6 m), https://missilethreat.csis.org/missile/emad/
[^csis-shahab]: CSIS Missile Threat, "Shahab-3" (length 16.58 m), https://missilethreat.csis.org/missile/shahab-3/
[^csis-soumar]: CSIS Missile Threat, "Soumar" (length 7.24 m), https://missilethreat.csis.org/missile/soumar/
[^csis-def]: CSIS Missile Threat, "Iron Dome" (20 Tamirs a launcher), "Arrow 2" (6 missiles a launcher), "David's Sling" (up
    to 12); none gives a launcher's dimensions; read 6 December 2026, https://missilethreat.csis.org/defsys/
[^w-apr24]: Wikipedia, "April 2024 Iranian strikes on Israel" (the names, the IDF spokesman's counts, the types, the
    damage; read 6 December 2026), https://en.wikipedia.org/wiki/April_2024_Iranian_strikes_on_Israel
[^ynet-zero]: R. Ben-Yishai, Ynetnews, "Zero hits: Israel's historic achievement…", about 14 April 2024 (the page shows
    no date), https://www.ynetnews.com/article/rkrrw7yxr
[^aj-tp]: Al Jazeera, "'True Promise': Why and how did Iran launch a historic attack on Israel?", 14 April 2024,
    https://aljazeera.com/news/2024/4/14/true-promise-why-and-how-did-iran-launch-a-historic-attack-on-israel
[^avi-videos]: S. D'Urso, The Aviationist, "IAF videos of interceptions", 14 April 2024,
    https://theaviationist.com/2024/04/14/iaf-videos-of-interceptions/
[^toi-watch]: Times of Israel, "WATCH: IAF fighter jets down Iranian drones; footage shows minor damage to airbase",
    14 April 2024, https://www.timesofisrael.com/watch-iaf-fighter-jets-down-iranian-drones-footage-shows-minor-damage-to-airbase/
[^tel-live]: The Telegraph's live blog, through Yahoo News, "How the Iran attack on Israel unfolded, minute by minute",
    13–14 April 2024 (its time labels disagree between GMT and BST), https://www.yahoo.com/news/iran-attack-israel-unfolded-minute-112532533.html
[^mako-8h]: N12 (mako), on the drones' flight of more than 8 hours, 14 April 2025,
    https://www.mako.co.il/pzm-soldiers/Article-cb78f81e4033691027.htm
[^arab-news]: Arab News, on Jordan's interceptions over the Jordan Valley (regional security sources; second-hand from a
    search engine's quote), https://arab.news/g56vx
[^pbs-hours]: PBS NewsHour (AP), "Israeli military says Iran has launched drones at Israel, will take hours to
    arrive", 13 April 2024, https://www.pbs.org/newshour/world/israeli-military-says-iran-has-launched-drones-at-israel-will-take-hours-to-arrive
[^gs-idf]: IDF Spokesperson's statements of 14 April 2024 as transcribed by GlobalSecurity (second-hand from a search
    engine's quote; the site refused automated reading),
    https://www.globalsecurity.org/wmd/library/news/israel/2024/04/israel-240414-idf01.htm
[^bd-f35]: S. Frantzman, Breaking Defense, "Israeli F-35s were targeted in Iranian barrage but survived unscathed, IDF
    says", 15 April 2024, https://breakingdefense.com/2024/04/israeli-f-35s-were-targeted-in-iranian-barrage-but-survived-unscathed-idf-says/
[^mako-telnof]: N12 (mako), on Tel Nof's F-15 squadrons that night (second-hand from a search engine's quote),
    https://www.mako.co.il/pzm-soldiers/Article-d7a825f848b4191026.htm
[^maariv-oron]: Maariv, on the Eitam, Shavit and Oron crews that night, 16 April 2024,
    https://www.maariv.co.il/news/military/Article-1092363
[^dawn]: Dawn, 15 April 2024 ("at least nine" missiles through), https://www.dawn.com/news/amp/1827597
[^afa-335]: J. Gordon, Air & Space Forces Magazine, "Shooting down drones for 22 hours: the team effort to defend Israel
    from Iran", 12 May 2025, https://www.airandspaceforces.com/north-carolina-shooting-down-drones-22-hours-team-effort-defend-israel-from-iran/
[^usni-sm3]: USNI News, "SM-3 ballistic missile interceptor used for first time in combat, officials confirm", 15 April
    2024, https://news.usni.org/2024/04/15/sm-3-ballistic-missile-interceptor-used-for-first-time-in-combat-officials-confirm
[^irish-typhoon]: The Irish News (PA), on the RAF Typhoons over Syria and Iraq (second-hand from a search engine's
    quote), https://www.irishnews.com/news/uk/typhoon-fgr4-what-are-the-fighter-jets-being-used-by-the-uk-to-protect-israel-YBJ5SVKHDZOD3NIS23YZWBWGRA/
[^atalayar]: Atalayar, "France intercepts Iranian shells from Jordan, confirms Macron", 15 April 2024 (second-hand from
    a search engine's quote), https://www.atalayar.com/en/articulo/politics/france-intercepts-iranian-shells-from-jordan-confirms-macron/20240415170717198791.html
[^tribune-jordan]: The Tribune (Reuters), "Jordan air force shoots down Iranian drones flying over to Israel" (second-hand
    from a search engine's quote), https://www.tribuneindia.com/news/world/jordan-air-force-shoots-down-iranian-drones-flying-over-to-israel-610711
[^toi-gulf]: Times of Israel, "Report: Gulf states including Saudi Arabia provided intelligence on Iran attack"
    (second-hand from a search engine's quote), https://www.timesofisrael.com/report-gulf-states-including-saudi-arabia-provided-intelligence-on-iran-attack/amp/
[^mooninfo]: MoonInfo, "Moonrise and moonset, April 2024, Mizpe Ramon" (the moonset's column to be checked),
    https://mooninfo.org/world/israel/28852/moonrise-moonset-april-2024-for-mizpe-ramon.html
[^toi-live]: Times of Israel live blog, 13–14 April 2024 (the photo caption over Jerusalem),
    https://www.timesofisrael.com/liveblog-april-13-2024/amp/
[^ynet-oct-video]: Ynetnews, "Footage of Iranian missiles hitting the Negev Desert", October 2024,
    https://www.ynetnews.com/article/hytgztj0r
[^commons-prologue]: Wikimedia Commons: "Kheybar Shekan missile system.jpg" by M. Sadegh Nikgostar and "August 2024
    National Aerospace Park tour for journalists (20).jpg" by Masoud Shahrestani (CC BY 4.0); "Arrow 2 Missile experiment
    2020 1.jpg" and "David-Sling-0016.jpg" by the IDF Spokesperson's Unit (CC BY-SA 3.0); "Arrow anti-ballistic missile
    launch.jpg" and "Arrow-3 Feb-25-2013.jpg" by the US Missile Defense Agency (public domain); "Arrow 3, ILA 2024,
    Schoenefeld (ILA45487).jpg" by Matti Blume and "IAF-Arrow-3-חץ-px1066x666.jpg" by the Administration for the
    Development of Weapons and Technological Infrastructure (CC BY-SA 4.0); "Reuven Rivlin visit to Rafael, March 2018
    (5343).jpg" by Amos Ben Gershom (CC BY-SA 3.0); "U.S., Israeli Officials Visit Juniper Cobra 2016
    (24630139273).jpg" by the U.S. Embassy Tel Aviv and "SecDef Austin visit to Israel April 2021 (51112419775).jpg" by
    Matty Stern (CC BY 2.0), https://commons.wikimedia.org/wiki/File:<name>; read 7 December 2026
[^w-kheibar]: Wikipedia, "Kheibar Shekan" (dimensions not disclosed; 10.5 m, 0.8 m from two Iranian news sites; 11.8 m,
    0.81 m a German estimate), read 7 December 2026, https://en.wikipedia.org/wiki/Kheibar_Shekan
[^csis-238]: CSIS Missile Threat, "Shahed-238" ("a length of approximately 3.5 meters, a wingspan of 3 meters"; "a black
    paint scheme"), read 7 December 2026, https://missilethreat.csis.org/missile/shahed-238/
[^iranwatch-quds]: Iran Watch, as quoted by Wikipedia, "Quds (cruise missile)" (second-hand), read 7 December 2026,
    https://en.wikipedia.org/wiki/Quds_cruise_missile
[^acw-quds]: F. Hinz, Arms Control Wonk, "Meet the Quds 1", September 2019 ("With 34cm it is significantly smaller than
    the Soumar"), https://www.armscontrolwonk.com/archive/1208062/meet-the-quds-1/
[^fx-national-oct24]: The National, "Iranian missiles intercepted above Jerusalem" (an eyewitness), 2 October 2024,
    https://www.thenationalnews.com/news/mena/2024/10/02/iran-attack-israel-jerusalem/
[^fx-nbc-oct24]: NBC News, "Iran launched ballistic missile attack on Israel", 1 October 2024,
    https://www.nbcnews.com/news/world/iran-launched-ballistic-missile-attack-israel-rcna173434
[^fx-twz-stunner]: The War Zone, "Incredible Images Snapped Of Israeli Interceptor Pulverizing Incoming Rocket", 12 May
    2023, https://www.twz.com/incredible-images-snapped-of-israeli-interceptor-pulverizing-incoming-rocket
[^fx-ksat-jun25]: AP gallery via KSAT, 23 June 2025 (second-hand),
    https://www.ksat.com/gallery/news/2025/06/23/iran-launches-missiles-and-drones-at-israel-in-the-wake-of-us-strikes-on-its-nuclear-targets/
[^fx-twz-ir]: The War Zone, "Surreal Missile Battle In The Sky Seen In Astonishing Video", 3 October 2024,
    https://www.twz.com/news-features/surreal-missile-battle-in-the-sky-seen-in-astonishing-video-of-irans-ballistic-missile-barrage
[^fx-toi-cluster]: Times of Israel, "Iran's cluster missiles scatter bombs and destruction across Israel", 4 March
    2026, https://www.timesofisrael.com/irans-cluster-missiles-scattering-bombs-and-destruction-across-israel/
[^fx-hrw-cluster]: Human Rights Watch, "Iran: Unlawful Cluster Munition Strikes on Israel", 30 March 2026 (its quotes
    of the press, second-hand), https://www.hrw.org/news/2026/03/30/iran-unlawful-cluster-munition-strikes-on-israel
[^fx-mee-jun25]: Middle East Eye, 14 June 2025,
    https://www.middleeasteye.net/news/israel-euphoria-gives-way-fear-after-iranian-missiles-rain-down-tel-aviv
[^fx-toi-jun25]: Times of Israel, 13–14 June 2025,
    https://www.timesofisrael.com/iran-launches-barrages-of-ballistic-missiles-at-israel-hits-buildings-in-countrys-center/
[^fx-ynet-oct24]: Ynet, "Blast rocks Tel Aviv, missiles over Temple Mount", October 2024,
    https://www.ynetnews.com/article/bk727tk0c
[^fx-ac-jordan]: Atlantic Council, "Jordan took out Iranian munitions over its airspace", 18 April 2024,
    https://www.atlanticcouncil.org/?p=758164
[^fx-euronews-2026]: Euronews, 6 March 2026 (second-hand),
    https://www.euronews.com/2026/03/06/israel-rocket-interception-debris-sparks-fire-near-tel-aviv
[^fx-rferl-shahed]: RFE/RL, 14 April 2024, https://www.rferl.org/a/iran-shahed-drones-israel-attack/32904882.html
[^fx-twz-238]: The War Zone, "Iran's Jet-Powered Shahed Drone Could Be A Problem For Ukraine" (second-hand),
    https://www.twz.com/irans-jet-powered-shahed-drone-could-be-a-problem-for-ukraine
[^fx-national-apr24]: The National, 14 April 2024,
    https://www.thenationalnews.com/news/mena/2024/04/14/israelis-and-palestinians-recall-long-night-of-powerful-iranian-missile-attacks
[^fx-afp-jun25]: AFP via SpaceWar, 17 June 2025 (second-hand), https://www.spacewar.com/afp/250617062718.5tg6n8ga.html
[^boom-militarnyi]: Militarnyi, 13 October 2024, https://militarnyi.com/en/blogs/exoatmospheric-interception-in-the-sky-over-israel/
[^boom-rferl]: RFE/RL, 1 October 2024, https://rferl.org/amp/israel-iran-shelling-attack/33142418.html
[^boom-inquirer]: Inquirer / AFP, 14 April 2024 (second-hand), https://globalnation.inquirer.net/?p=231812
[^boom-guardian]: The Guardian (via Yahoo News), 14 April 2024, https://uk.news.yahoo.com/hope-everything-behind-us-israelis-182743371.html
[^boom-twz-cluster]: The War Zone, 19 June 2025, https://www.twz.com/land/iran-just-used-ballistic-missiles-with-cluster-warheads-to-strike-israel
[^csis-136]: CSIS Missile Threat, "Shahed-131 and 136" (payload 20–50 kg), read 7 December 2026,
    https://missilethreat.csis.org/missile/shahed-131-and-136/
[^commons-targets]: Wikimedia Commons: "2019 Sacred Defence Week parade (229).jpg" and "(232).jpg" by Majid
    Asgaripour, Mehr News Agency (CC BY 4.0); "Sacred Defence Week parade 2016 in Tehran (164).jpg" by Hamid Reza
    Nikahd, Javan Online (attribution); "2023 IRGC Aerospace Force achievements Exhibition in Kermanshah (021).jpg" by
    Yahya Biabadi, Mehr News Agency (CC BY 4.0); "2023 IRGC Aerospace Force achievements Exhibition in Isfahan
    (10).jpg" by Morteza Salehi, Tasnim News Agency (CC BY 4.0); "Eqtedar 40 defence exhibition (2020) (048).jpg" by
    Mohammadreza Abbasi, Mehr News Agency (CC BY 4.0); https://commons.wikimedia.org/
[^osm-targets]: OpenStreetMap, ways 954882643 (the headquarters' building) and 1416759582 (Qods Aviation Industries'
    site) with the buildings inside it, read 8 December 2026; way 508831405 (the air force's headquarters) with the
    blocks 1466837069, 1466837070 and 1466837080, areas 638813589 (Khojir) and 864225915 (Isfahan), read 29 December
    2026, © OpenStreetMap contributors (ODbL 1.0),
    https://www.openstreetmap.org/copyright
[^inn-emad]: Israel National News, 18 June 2025, https://www.israelnationalnews.com/news/410231
[^commons-emad-test]: Wikimedia Commons, looked at only: "Emad missile by Tasnimnews 01.jpg" and "02.jpg" by Mohammad
    Agah / Tasnim News Agency (CC BY 4.0), the Emad's test of October 2015 from behind,
    https://commons.wikimedia.org/wiki/File:Emad_missile_by_Tasnimnews_02.jpg
[^commons-shahab-launch]: Wikimedia Commons, looked at only: "Shahab missile launch photographed by Satyar Emami.jpg"
    by Satyar Emami / Fars News Agency (CC BY 4.0),
    https://commons.wikimedia.org/wiki/File:Shahab_missile_launch_photographed_by_Satyar_Emami.jpg
[^commons-gp2]: Wikimedia Commons, looked at only: "Great Prophet II (42).jpg" by Sajjad Safari / Mehr News Agency
    (CC BY 4.0), https://commons.wikimedia.org/wiki/File:Great_Prophet_II_(42).jpg
[^db-matla]: Defence Blog, June 2025,
    https://defence-blog.com/israel-destroys-irans-stealth-tracking-radar/
[^w-matla]: Wikipedia, "Matla-ul-fajr" (8 m when set up, 12 Yagis in two rows, beside the Matla-ul-Fajr-1's figures),
    https://en.wikipedia.org/wiki/Matla-ul-fajr
[^iranintl-tharallah]: Iran International, 1 March 2026, https://www.iranintl.com/en/202603018596
[^kcl-fasi]: King's College London, FASI Paper 36, June 2026, Table 3,
    https://www.kcl.ac.uk/warstudies/assets/kcl-fasi-paper36-israeli-us-strikes-iran-aerospace-industry-web.pdf
[^wphas]: Wikipedia, "Hardened aircraft shelter" (built to withstand a direct hit by a 500 lb bomb and a near miss by
    a 1,000 lb+ one; Iraq's to a higher standard), https://en.wikipedia.org/wiki/Hardened_aircraft_shelter
[^gwapshas]: Gulf War Air Power Survey, vol. II, part II, p. 39, as captioned by FAS, "Hardened Aircraft Bunkers at
    Al Jaber", https://irp.fas.org/imint/gwaps_03.htm
[^f35ablu]: F-16.net, "F-35A completes first in-flight JDAM release" (a GBU-31 BLU-109 JDAM from the left internal
    bay, 16 October 2012), https://www.f-16.net/f-35-news-article4638.html
[^twz-has]: The War Zone, "Iranian F-14 Tomcats meet their doom in Israeli airstrikes", March 2026, with Vantor's
    images of the 8th Tactical Air Base's shelters of 22 February and 9 March 2026 (looked at only),
    https://www.twz.com/air/iranian-f-14-tomcats-meet-their-doom-in-israeli-airstrikes
[^dsa-has]: Defence Security Asia, "Satellite imagery confirms Iran's final push to deploy Su-35 fighters at Hamadan
    Air Base", 25 December 2025 (arched shelters, about 25 × 30 m each),
    https://defencesecurityasia.com/en/iran-su-35-hamadan-air-base-satellite-imagery-hardened-shelters/
[^osm-has]: OpenStreetMap, ways 1198397958, 1198397959, 1198397960 and 1198397961 (© OpenStreetMap contributors, ODbL),
    https://www.openstreetmap.org/way/1198397958
[^fg-yak]: The FlightGear Yak-130, https://github.com/FGMEMBERS/Yak-130, commit ecc7910 (27 May 2017), GPL 3.0;
    its `Yak-130.xml` (hinges, door angles) and `Models/Cockpit/Cockpit.xml` (the crew's offsets)
[^commons-yak]: Wikimedia Commons, looked at only: "Yak 130 Mitten - RIAT 2012 (8688462257).jpg" by Tim Felce
    (Airwolfhound, CC BY 2.0); "Yakovlev Yak-130 (4321423919).jpg" by Dmitry Terekhov (CC BY-SA 2.0, MAKS 2009 with
    its data board)
[^iriaf-yak]: The IRIAF's and Tasnim's photographs of 7-9701 on the apron at Isfahan, as published in The
    Aviationist, 3 September 2023, https://theaviationist.com/2023/09/03/iran-yak-130 and The War Zone,
    https://www.twz.com/iran-receives-russian-yak-130-advanced-trainer-jets (looked at only)
[^w-yak]: Wikipedia, "Yakovlev Yak-130" (11.49 m long, 9.84 m span, 4.76 m high), https://en.wikipedia.org/wiki/Yakovlev_Yak-130
[^iai-mmr]: IAI ELTA, "MMR family" brochure (the ELM-2084: "Sector or rotating modes (up to 30 RPM)", the radar of Iron Dome
  and David's Sling), https://www.iai.co.il/wp-content/uploads/2025/10/MMR_family-full-AESA-4D-02.pdf
