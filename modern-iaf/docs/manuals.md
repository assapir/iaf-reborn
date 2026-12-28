# Modern IAF's manuals

Six manuals and one Hebrew edition, seven PDFs, built by one command from text, the game's data and pictures taken
from the game:

| manual | PDF (`modern-iaf/manuals/pdf/`) | text (`modern-iaf/manuals/text/en/`) |
|---|---|---|
| F-16I Sufa flight manual | `f16i-sufa-flight-manual.pdf` | `f16i/outline.yaml`, `f16/` |
| F-16D Barak flight manual | `f16d-barak-flight-manual.pdf` | `f16d/outline.yaml`, `f16/` |
| F-35I Adir flight manual | `f35i-adir-flight-manual.pdf` | `f35i/` |
| F-15I Ra'am flight manual (§2 "The F-15I") | `f15i-raam-flight-manual.pdf` | `f15i/` |
| F-15C Baz flight manual (§2 "The F-15C") | `f15c-baz-flight-manual.pdf` | `f15c/` |
| Modern IAF game manual | `game-manual.pdf` | `game/outline.yaml`, `game/<chapter>/<section>.typ` |
| the game manual in Hebrew (§2.1) | `game-manual-he.pdf` | `text/he/game/`, the same files |

The plan is the user's (17 November 2026): each jet has a full flight manual in the real manual's order, complete
about its jet; the game manual holds what is not about a jet and links to the jets' manuals; PDF is the only
published form.

## 1. State

**State.** The user approved the manuals on 18 November 2026 ("Ok with manauals, finish them"); they are on `main`.
Written in the four jet manuals: chapter 1 "Description and systems" whole (1.1 The aircraft, 1.2 Cockpit
arrangement with every panel and item numbered, 1.3 to 1.12 the systems; §2) and chapter 2 "Normal procedures" whole
(2.1 Preflight and cockpit entry, 2.2 Cold start to take-off, 2.3 Climb, cruise and descent, 2.4 Approach and landing,
2.5 After landing and engine shutdown, 2.6 Air refuelling; §2 "Chapter 2") and chapter 3 "Emergency procedures" whole
(3.1 to 3.8; §2 "Chapter 3"), chapter 4 "Limits" whole (4.1 to 4.4) and chapter 5 "Flight characteristics" whole (5.1 to
5.5; §2 "Chapters 4 and 5"). The
appendices (checklist, key card, controls, abbreviations, attributions, index) are drawn from the game's data, so they
are whole. The Hangar's Manuals entry opens the six manuals, the game manual in the game's language
([front-end.md](front-end.md) §1).

Chapter 6 "Weapons and avionics" is written whole in the four jet manuals (§2 "Chapter 6"), with its pictures (the
last two, the F-16s' gun funnel with a lock and the helmet, taken 19 November 2026).

The game manual is written whole (§2 "The game manual"): six chapters, 42 sections, with the screens' pictures; no
outline holds a planned section.

The game manual has a Hebrew edition (§2.1), written whole on 18 November 2026. The user reads it before it counts as
final: no agent is a native reviewer.

## 2. The outline

A manual's outline is `text/en/<manual>/outline.yaml`: its chapters and sections in order. The PDF is put together
from it (`main.typ`), so the contents page of each PDF is the outline.

| key | meaning |
|---|---|
| `id` | the section's label: the target of cross-references, and of links from the other manuals |
| `title` | the heading |
| `sim` | `full` (modelled), `part` (partly modelled), `none` (not modelled: the real jet's content, for reference). One rule sets it in every jet manual: "The state chips" below |
| `covers`, `not` | a planned section: what it will cover, and what of it the sim does not model |
| `file` | a written section: its text file under `text/en/` |
| `see` | links to the other manuals' sections, `[manual, section id]` |

A jet manual's chapters: 1 Description and systems, 2 Normal procedures, 3 Emergency procedures, 4 Limits, 5 Flight
characteristics, 6 Weapons and avionics; then the appendices A Checklist, B Key card, C Controls of the 3D cockpit, D
Abbreviations, E Glossary, F Index. The game manual's appendices: A Key card, B Attributions, C Glossary, D Index. The `sim` marks come from [avionics-plan.md](avionics-plan.md) §2–4, [cockpit.md](cockpit.md) §5.2
and [training.md](training.md); each is checked against the game again when its section is written.

**The F-15I** (the user, 15 December 2026, asked for the Ra'am's manuals that night; the outline is the agreed
plan of this page applied to the jet, the default of the orchestrator's brief). Its outline is the F-15E's flight
manual, TO 1F-15E-1 (1990, Change 2 of 1991; a public scan with no text layer: read from its OCR text and the page images), in the TO's own order, mapped to
the jet manuals' chapters: section I "Description and operation" is chapter 1 (its sections in the TO's order:
engines, fire, secondary power and the JFS, fuel with the conformal tanks, electrical, hydraulic, gear, flight
controls, the OWS, warnings, instruments, lighting, then canopy, seat and oxygen in one section as in the other jets' manuals), II "Normal procedures" chapter 2, III "Emergency
procedures and abnormal operation" chapter 3, V "Operating limitations" chapter 4, VI "Flight characteristics" chapter
5, and appendix A's charts section 5.5. Left out: section IV (crew duties: the rear seat is not modelled) and section VII (adverse weather). Section I's other
systems are written in the TO's order (the environmental control system, anti-ice and the central computer joined on
16 December 2026, the user: "A194: we should modeled much more"; the user chose "Manual covers the whole jet"), and
chapter 6 holds section I's avionics and armament: the stick and throttle switches (figures 1-13 and 1-14), the
displays (MPD / MPCD frame, menus, rotation, take command), the UFC, the HUD, the INS, AHRS, TACAN and ILS, the radios,
the IFF and the interference blanker, and the stores jettison systems with the armament panel. Where the flight manual
holds only a reference (radar, the LANTIRN pods, TEWS, PACS, the weapons: "Refer to TO 1F-15E-34-1-1", which is not
public), the section says so, gives what the project's own sources record (docs/f15i.md) and marks the rest open. Each section's "In the sim" box
says what the sim does with the displays, the radar, the UFC, navigation and the rest (docs/f15i.md §4) and lists what
is not modelled; chapter 6 describes the real jet's controls first and the sim's keys after. Pictures
of the cockpit show it as the player sees it, the shell setup makes from the FlightGear F-15 included (the user, 19
December 2026: Ra'am pictures may be published with the FlightGear F-15's credit); "About this manual" credits it from
`shared/credits.json` (the outline's `picture_credits`). The pictures show the cockpit of 25 December 2026 without
the pilot's body; the displays, the UFC and the HUD have figures of their own (§4). The "In the sim" figures are the Ra'am flight model's of [flight-model.md](flight-model.md) §9.24
and its validation table. Appendix A's charts are the F100-PW-220's (appendix B, the -229's, was still empty in
this change), so a performance figure is marked as the -220's. The manual is English only, as the other jets' (§2.1).
Its checklist card is `modern-iaf/data/checklists/f15i.json` (from section II, read by the Ra'am's training lessons).
Its sim figures are the Ra'am flight model's ([flight-model.md](flight-model.md) §9.24).

The Sufa and the Barak share one cockpit and one checklist card in the game, so their written sections share text files
(`text/en/f16/`), filled with each jet's own name, base, pictures and data. Each PDF is complete by itself.

A jet's manual is general (the user, 18 November 2026: "Aircraft guides: should be general. 'puts you in the seat at
Ramon' is specific"): it describes the aircraft and its procedures as a real flight manual does, independent of any
base, lesson, mission, the instructor, the menus or the scoring. That context (where a flight starts, the tower's
radio flow, what fails a lesson) is the game manual's, and the jet's manual links to it. The build checks it: the
word list is `GAME_FLOW` in `tools/manuals.py`, read against each jet manual's outline, section files, the About
text, its glossary entries and the controls' names; a link to the game manual is exempt.

Every manual, in each language, follows ISO 24495-1 plain language (the user, 18 November 2026: "do iso sweep on all
guides"). Modern IAF stands alone: a manual names no other game, its data or the sim's history, and says what a thing
is and does. The build checks it: the word list is `PLAIN` in `tools/manuals.py` (another game and history words, and
the commonest "what it isn't" phrasings), read against each manual's outline, section files, About text and glossary.
A line that marks what is not modelled, a warning or a caution is exempt, and so are comments and quoted sources.
The same check stops scripts, options and commands (the user, 18 November 2026: "we should not encourage script usage"): the player starts the game and the setup from the system's menu (the entries "Modern IAF" and "Modern IAF — Setup" that the wizard's last page adds), and the one first step that starts the wizard (`./modern-iaf-setup`, `.ps1` on Windows) is the only terminal step; nothing else; installing a program is said by its package manager (the distribution's, Homebrew, winget), never as a command.

A jet's manual states the aircraft's consequence of an action, never the game's (the user, 18 November 2026: "When
you talk about hot start … don't mention it fails the mission. This is game side"): what happens to the engine or the
system, the limit passed, the damage, and what the pilot does. An abnormal condition is explained where it first
appears: what it is, why it matters, how the pilot recognises it, the action, and where else it has a use. Every
term of the glossary (`text/en/glossary.yaml`) is a link to its entry at its first use in a written section
(`term("…")`); the build stops otherwise (`glossary_links` in `tools/manuals.py`). The game's consequences are the
game manual's: its chapter "Missions and training" (`missions-training`) holds them, and a jet's procedure links to it
for how the sim marks the procedure.

**Chapter 1's cockpit arrangement** (the user, 18 November 2026: "On cockpit arrangements don't show only the keys you
think that are needed. Show arrows to all. Then the checklist/manual can refer to a key by number"). Section 1.2 shows
every panel of each jet's cockpit and names everything on it: each control of the control table, each lamp, gauge and
display.

| data | holds |
|---|---|
| `text/en/<cockpit>/systems.json` `panels` | per panel its id, title, area (left, front, right) and rows; a row is a node of the control table or of the model (`nodes`: several parts under one number, a lamp's segments or a rocker's halves), its label as the panel writes it, the full name, the positions, what it does in the real jet, and `sim`, what the sim does with it |
| `numbers.json` | cockpit → panel → node → the number on its arrow. `python3 -I tools/manuals.py --numbers` gives a new row its panel's next number; a number given stays, so a row added later renumbers nothing and a removed row's number is not used again |
| `shared/extra/models/cockpit3d/<cockpit>_status.json` | per control, lamp, gauge and display its state in the sim, `status` (`works`, `partly`, `moves`, `none`) and a short `note`: on 1 December 2026 the F-16's file holds 278 `works`, 12 `partly`, 29 `moves` and 36 `none`, the F-35I's 29, 5, 18 and 0 (cockpit.md §5.9), each part that only moves with its reason in the `note`, the lamps, gauges and displays traced to the reader of their state (`iaf-avionics` `cockpit3d.rs`: `Cockpit3d::raw`, `Cockpit3d::src`) |
| `pictures/<cockpit>/p_<panel>.jpg`, `overview_all.jpg`, `marks.json` | the panel's picture with each row's box; the whole cockpit's picture with each panel's box (§4) |

The layout (`control-tables`) draws first the overview, one figure of the whole cockpit from above the seat with every
panel in its box under its figure's number (`overview_all`: the head raised and back, a view 110° high, wider than the
game's widest; the F-15C's from over the seat's back, `PLACE` in `_manual_shots.gd`, so the canopy bow and the
consoles' aft ends are in it), then per
panel its figure and its table: number, label and full name, positions, what it does and "In the sim", and the state
as a chip. A figure shows the part of the picture that holds the panel; the numbers stand in a column on each side with
a leader line to each item (`callouts`), so no number covers a control or another number, and the build stops when a
column has no room ("split the panel"). An arrow ends in the middle of its mark, or at the point that `marks.json`
gives after the box: on the control nearest to the middle of a panel or of a row of several controls, never on bare
metal. The numbers are 7 pt, the tables 8 pt.

**Chapter 1's system sections** (1.1 and 1.3 to 1.12; `text/en/f16/ch1/`, `text/en/f35i/ch1/`, a file a section).
Each describes the real system first, every statement with a footnote that names the exact place of its source, or the
word "inferred"; then a box "In the sim:" (`in-sim`) with what the sim does, each reaction in bold after an arrow, and
last what is not modelled, from the status data. A control, light or gauge is named with `row("<node>")`: its label on
the panel with its figure and number. The Sufa and the Barak share the F-16's files; `sufa` chooses the sentences
that differ (engine, fuel, weights).

| jet | sources |
|---|---|
| F-16 | the Hellenic Air Force's flight manual T.O. GR1F-16CJ-1 (F-16C/D Blocks 50 and 52+, 15 October 2002, Change 1 of 15 June 2003), a public copy at https://archive.org/details/haf-f-16. The PDF has a text layer (`pdftotext`), so a statement is checked by a search; the footnotes give the manual's page. F-16.net and Airforce Technology for the Israeli jets. |
| F-35I | Lockheed Martin's AIAA papers on the air vehicle and the mission systems, its F-35A product card, a US Air Force accident report (the engine start), Martin-Baker, and Wikipedia where no first source was found. The F-35's flight manual is not public: what this cockpit's switches do in the real jet is "inferred from their names". |

Sites that refused automated access and were left alone (18 November 2026): af.mil, e-publishing.af.mil,
prattwhitney.com, keymilitary.com.

**The state chips.** One rule sets `sim` in the outlines and `state()` in chapter 3, the same in every jet manual.

- `part`: something the section describes, and the pilot uses, is missing or works only in part:
  - a control, light, tone, page, symbol or weapon mode;
  - a limit or a behaviour the pilot flies by;
  - a failure. A failure counts at its own item in chapter 3, or in the system's section when chapter 3 has none.
- `full`: all of that works. Only details are missing, and the section still names them after "Not modelled":
  - the ground crew's and maintenance steps;
  - the rear seat, whose work the pilot does from the front;
  - inner workings with nothing to see in the cockpit;
  - a control that is dead in the real jet, or whose use no public source gives;
  - a fine effect that changes no step.
- `none`: the sim has none of it.
- A procedure (chapter 2) is `full` when the pilot can take the jet through it with its card. A step the sim does not
  check carries ○.
- A section of chapter 3 is `full` when all its emergencies are.
- In doubt the state is `part`. A change to `full` needs the code that does it.

**Chapter 2** (`text/en/f16/ch2/`, `text/en/f35i/ch2/`, and `cold-start.typ`). Every step table is drawn from the
checklist card (`steps("<card section>")`); the text files hold only the reactions and notes by item id, so a change of
the card's wording or items shows in the next build, and a note for an item the card no longer has stops it. The
pictures are the cold start's, drawn again with each section's step numbers. Section 2.1 gives the real jet's
content only (`sim: none`); section 2.6 "Air refuelling" is partly modelled (`sim: part`) in all five jet manuals.

| jet | chapter 2's sources |
|---|---|
| F-16 | the flight manual's section II, pages 2-2 to 2-30 (take-off 2-20 and 2-21, the checks in flight 2-22 and 2-23, the landing 2-23 to 2-27 with figure 2-3's approach speeds, the shutdown 2-27 to 2-30), the hot start on the ground page 3-26, air refuelling page 8-34. Section 2.2's footnotes name these pages; its JFS and generator figures are the manual's (55 % and 60 %), with the sim's 52 % said beside them. |
| F-35I | US Air Force Instruction 11-2F-35A Volume 3 (7 June 2012, no releasability restrictions), by paragraph: flying rules of the jet's development period (taxi speeds, the checks in flight, the fuel calls, the pattern, the approach category). It holds no checklist, and the manual says so; a copy and notes are kept outside the repo. The footnotes carry no link: the publisher's site refuses automated access. Climb schedule, approach speeds and the landing technique are "open". |

**Chapter 3** (`text/en/f16/ch3/`, `text/en/f35i/ch3/`, a file a section, in the order of a flight: how an emergency
shows, ground, take-off, engine, systems, out-of-control, landing, ejection). Each emergency is a heading with its
own state chip under it (`state("full" | "part" | "none")` in `ch3/src.typ`): what it is, why it matters, the
indications in bold with each light by figure and number (`row`), the actions in order, what follows, and an "In the
sim:" box. The sim's side was written from an inventory of the code (the damage flags of
`shared/mission/player_damage.gd`, the lamps of `shared/cockpit/cockpit3d.gd`, the start's faults in
`crates/iaf-flight/src/sixdof/start.rs`, the status data), not from the outline's plan.

| jet | chapter 3's sources |
|---|---|
| F-16 | the flight manual's section III, by page: 3-3, 3-26 to 3-29, 3-33 to 3-41, 3-43 to 3-45, 3-61, 3-62, 3-70, 3-79, 3-80, 3-98, 3-99, 3-105, 3-108, 3-117, 3-118, 3-121, 3-123, 3-124, 3-128 to 3-131, 3-134, 3-136, 3-139, 3-140. Where the steps read are the Pratt & Whitney engine's, the Barak's text says "inferred". The single FLCS procedures (pages 3-108 to 3-116) are named, not repeated. |
| F-35I | US Air Force Instruction 11-2F-35A Volume 3, chapter 7 and the paragraphs named in the footnotes. No emergency checklist of the F-35 is public: every procedure it would hold is "open", and the manual gives no invented steps. |

**The F-15C** (the user, 24 December 2026, approved the outline). Its outline is TO 1F-15A-1 (15 January 1984, change 5 of 1 March 1986;
[research/f15baz.md](research/f15baz.md) §7 and §10), mapped to the chapters as the F-15I's is. The Israeli upgrade's
parts, which no public manual describes, come from [research/f15baz.md](research/f15baz.md) §2 and §11 with their
sources, and the text marks what is inferred. A control that only moves (`f15c_status.json`) is written as "Not
modelled". It has the F-15I's six chapters and appendices, in English: the checklist card
(`modern-iaf/data/checklists/f15c.json`) makes chapter 2's steps and Appendix A, and the training course is a link to
the game manual. No public source gives the air refuelling procedure (TO 1-1C-1-25) or the Baz's own one-engine and
glide figures: the text leaves them out.

**Chapters 4 and 5** (`text/en/f16/ch4/`, `ch5/`, `text/en/f35i/ch4/`, `ch5/`, a file a section; `ch4/src.typ` holds
both chapters' sources). Each section gives the real jet's limit or behaviour with its footnote, the word "open" where
no public source gives the figure, and an "In the sim:" box with the sim's own value and what is not modelled. The
sim's side is written from [flight-model.md](flight-model.md) §9.7 to §9.19, `docs/damage.md` §5.2 (the gear's limits),
the aircraft definitions (`gear_limit`) and the units' records (`max_takeoff_kg`, `lateral_limit_kgm`,
`crates/iaf-tools/src/briefing.rs`). Section 5.5 "Performance" holds the sim's own figures only: the real charts are
in supplements that are not public.

| jet | chapters 4 and 5's sources |
|---|---|
| F-16 | the flight manual's section V (pages 5-1 to 5-5, figures 5-1 to 5-8 on pages 5-6 to 5-15) and section VI (pages 6-1 to 6-9), section I page 1-121 (the limiters) and 1-135 (the gains with the gear down), section II pages 2-21, 2-24, 2-26 and 2-27. Open, because they are in the supplements T.O. GR1F-16CJ-1-1 (performance), -1-2 (stores) and -5-2 (centre of gravity): the stores' categories as a list and every store's limits, the rolling g limits, the centre-of-gravity limits, the crosswind limits, the brake speeds, the take-off speeds and every performance chart; also the service ceiling, a landing weight, the touchdown sink rate, the nose tyre's limit for the Israeli builds and the arresting speeds (figure 5-5's first sheet is a picture in this copy). |
| F-16D Barak | The sim's Barak is an F-16D Block 40 with the F110-GE-100 (`crates/iaf-flight/src/sixdof/jets.rs` `f110_100`, [flight-model.md](flight-model.md) §9.7; F-16.net for the Israeli F-16Ds). The public flight manual covers Blocks 50 and 52 with the F100-PW-229 and the F110-GE-129. The Barak's engine limits are therefore the manual's F110-GE-129 figures, each marked "inferred" for the F110-GE-100, whose own limits are open; the figures of the airframe are marked "inferred" for its blocks. Chapter 3 does the same: its engine section says that its signs and actions are the F100-PW-229's pages (inferred for the Barak), the hot start's 935 °C and the 10 s light-off are the F110-GE-129's, and the Barak's own air start is open. |
| F-35I | The maker's product card (9 g), the 50° angle-of-attack limit (Second Line of Defense), US Air Force Instruction 11-2F-35A Volume 3 by paragraph. Every other limit, the control laws and the handling with stores are "open". Five footnotes (the top speeds, the Eglin accident's approach figures, a pilot's account of the handling, the lowered turn specification, the F135's response) carry sources taken from `docs/f35i.md` and [flight-model.md](flight-model.md) with the words "not read again for this chapter"; the F-16's Block 40 weight and NASA TM-4320 the same. |

**Chapter 6** (`text/en/f16/ch6/`, `text/en/f35i/ch6/`, a file a section; `ch6/src.typ` holds the sources and the
chapter's parts). It describes the sim's avionics as built and how the pilot works them: each display's pages button
by button (`osb(n)`: an MFD button with its figure and number), each switch with its key, and each weapon's
employment as numbered steps with the reaction in bold (`then[…]`). It is written from the avionics docs
([avionics-plan.md](avionics-plan.md) §2 to §4, [ufc.md](ufc.md), [ews.md](ews.md), [weapons.md](weapons.md),
`docs/radar.md` §9, `docs/mfd.md` §9), not from the outline's plan. A real-jet statement carries a footnote to the
public Block 50 manuals those docs cite (marked "not read again for this chapter") or the word "inferred"; each
F-16 section opens with the line that the jet's own pages are not public. Missile performance is in scope
since 19 November 2026 (avionics-plan.md §7.1), and the missile warning names no missile (the sim's does not).
Countermeasure effectiveness and electronic attack were unparked the same day (avionics-plan.md §7.3) and written on
22 November 2026, once built (ai-plan.md K8, K9): the EW sections give what a flare and chaff do to a missile's seeker
and the Sufa's jammer with its burn-through range, at the level of the sim's own rules (each figure inferred), and the
radar sections the jam strobe. The Adir's sections describe what is on
`main` and mark the rest "not in the sim yet".

A display's picture is `display("<name>", [caption])`: `pictures/<cockpit>/d_<name>.jpg`, a figure labelled
`fig-d-<name>` (§4).

**The game manual** (`text/en/game/`, a folder a chapter, a file a section). Its chapters: 1 Getting started
(what you need, setup, starting the game, flying a mission in four steps, the manuals), 2 The menus (the Hangar, pilots and the
pilot log, jet and base, the Missions screen with Training's phases and lessons and Scramble, the briefing, the
Loadout screen and its rules, Settings with every option, keys and joystick, language), 3 Flying a mission (loading,
views, the pointer, the notebook, the tower and the radio flow, the AWACS, the tanker, pause / time / leaving, the
debrief), 4 Missions and training (the training course, the instructor, its eight phases, the training fight, the campaign), 5 Air
bases, 6 Troubleshooting (setup faults, after an update, the crash page, slow flight, keys on a Mac). It is written from the game as built: the code, the data and the docs named in
each section's brief.

| part | rule |
|---|---|
| a screen's, button's, option's or tab's name | `scr("<key>")`, drawn from the front end's strings (`modern-iaf/menu/strings_<lang>.json`); the setup wizard's with `stp("<key>")` (`modern-iaf/setup/strings_<lang>.json`). A key a table no longer has stops the build, so a renamed screen renames itself in the manual and a removed one is found. |
| the Settings' options | `settings-table((keys…))`: each option's name and the game's own description (`<key>_about`) |
| a screen's picture | `screen("<name>", [caption])`: `pictures/game/<name>.jpg` (§4), a figure labelled `fig-s-<name>` |
| a screen's parts | `screen("<name>", [caption], numbered: true)` draws a number beside each part of `<name>.json` (§4), and `screen-table("<name>", cols, head, ("<node>", cells…), …)` is its table: one row a part, by its node, drawn in the numbers' order with the number first ("No."). A text names a part by its name, or by its number where that finds it faster: "(2)". The build stops on a row without a number, a number without a row, and a numbered picture without its table in the same file (`screen_tables` in `tools/manuals.py`) |
| a task | a numbered list, one instruction a step, its reaction after `then[…]`; a safety box stands before its step |
| a glossary term | linked at its first use in a section; the build checks it for the game manual too (`glossary_links`) |

The text files hold no layout beyond these calls, so the Hebrew edition is a `text/he/game/` folder with the same
calls: the names then come from the Hebrew string tables by themselves.

### 2.1 The Hebrew edition of the game manual

The user's decision (18 November 2026: "wdyt with translating only the game manual to hebrew? but keep initials and
techincal terms in english?", and "yes" to the plan): only the game manual has a Hebrew edition; the five jets'
manuals stay English. The Hebrew manual links to the English jets' manuals and says so once, in "על המדריך".

| part | rule |
|---|---|
| the registry | `manuals.json` `"game-he": {"file": "game-manual-he.pdf", "of": "game", "lang": "he"}`: an edition names its manual and its language; the build passes `lang=he` and reads `text/he/` |
| initials, a panel's or a display's text | English, exactly as shown |
| a technical term | the Hebrew term the field uses, English where Hebrew speakers say it in English, never a coined word. One thing has one term: `text/he/terms.yaml` is the term table (the English term, the Hebrew one, where it comes from, and `not`: other words for the same thing) |
| a screen's, button's or option's name | `scr`, `stp`, `settings-table`: the game's own Hebrew strings, so the manual says what the screen says |
| the wording | gender-neutral and formal, as the front end's strings: the infinitive or "יש ל…" for an instruction |
| an abbreviation in Hebrew | the straight " and ' (בד"ח, ת'רדים), never the Hebrew gershayim and geresh (the user, 18 November 2026: "no one really use the hebrew quotes"); the build stops on one (`edition` in `tools/manuals.py`) |
| the glossary | `text/he/glossary.yaml`: the Hebrew terms; an inflected form in a text is `term("מגדל", shown: "המגדל")` |
| the pictures | `pictures/game-he/`, the same names as `pictures/game/`, taken with the game in Hebrew (§4) |
| the key card, the Attributions | drawn from the same data: the key table's `he` labels, `own_keys.json`'s `he`, the setup's Hebrew strings; the fixed labels are `text/he/ui.yaml` |

**Right to left.** Typst sets the text right to left from `lang: he`; tables, step columns, the header and the footer
mirror with it. The layout mirrors what has a side of its own: the title page's edge, a safety box's bar, the
reaction's arrow. Code, file paths, commands and key caps are set left to right in their own box, and the keyboard's
drawing keeps its places (it is a picture of a physical keyboard). The Attributions' licences and credit lines are
English, so their cells read left to right; the index's page numbers stand in a box, so they keep their end of the
line after an entry that ends in Latin letters.

**The build stops** for the Hebrew edition (`edition` in `tools/manuals.py`) when:

- its outline's chapters, sections, ids or files differ from the English outline's;
- a section's file is missing or still holds English text;
- a section names a screen, option, picture, key or link (`scr`, `stp`, `screen`, `key`, `other`, a `settings-table`
  key) that its English section lacks, or lacks one the English has: the two editions hold the same keys, and a key
  without a Hebrew string stops Typst, so the editions cannot drift;
- a Hebrew word holds a Hebrew gershayim or geresh instead of a straight quote;
- a text holds a `not` word of the term table;
- the first use of a glossary term in a section is no link (as in English; a one-letter prefix counts).

`IAF_MANUAL_DRAFT=1` builds the edition anyway, for a look at its pages while a chapter is translated.

**References.** Every mention of a control carries its figure and number as a link to its row, in one form: "MAIN PWR
(1-8, 1)" (`ctl-ref`): a procedure's steps, the checklist card, the Controls appendix, and `ctl("…")` in a text. Figures
are numbered chapter-figure ("1-8").

**The build stops** (`cockpit_data` in `tools/manuals.py`) on a control of the control table that no panel has, a row
without its number or without its arrow (its box in the panel's picture), a panel the overview does not show, and a
control or row without a status; each is listed.

**No place in words beside a picture** (the user, 18 November 2026: "Under every pic there is a table that say where
it is which is always the above pic"). No table under a picture has a "where" column, and a step's line names a place
only when no figure of chapter 1 shows its control (the figure and number say where it is).

**The abbreviations.** In a procedure an abbreviation's full name stands once a chapter, in brackets under the first
step that has it. Appendix "Abbreviations" lists `systems.json`'s `abbreviations` and `short`; the build stops on a
word in capitals that is in none of the file's lists (`abbreviations` in `tools/manuals.py`). It reads every written
text of the manual: the sections with their footnotes, the About text, the checklist card, the controls' names and
notes, the glossary's entries, the outline's titles and introductions, and `systems.json` itself. The planned
sections' plans join when they are written. The game manual has no such list yet.

Weapons sections give the employment procedure: switches, pages, cues, counts. Missile performance may be written
since 19 November 2026 (avionics-plan.md §7.1); what a countermeasure does and the jammer since 22 November 2026, as
the sim models them (§2 "Chapter 6").

## 3. The build

```sh
python3 -I tools/manuals.py            # all six PDFs
python3 -I tools/manuals.py game-he    # the game manual's Hebrew edition
python3 -I tools/manuals.py f35i       # one
```

It needs Typst 0.15 (`$IAF_TYPST`, `typst` on the PATH, or `~/.local/share/iaf-typst/typst`; the official release from
https://github.com/typst/typst/releases, checked against the release's SHA-256). Fonts: Heebo from
`modern-iaf/data/fonts/` (the front end's; it has Hebrew and Latin) and the DejaVu Sans Mono that Typst carries. The
build reads no system font and fetches nothing.

| file (`modern-iaf/manuals/`) | holds |
|---|---|
| `manuals.json` | each manual's PDF name, checklist card, cockpit; under `drafts` the manuals that are not published (none today): their PDFs go to `drafts/`, which git ignores, and no list, download or page of the site has them; the build and its checks run on them as on the others |
| `main.typ` | puts one manual together from its outline |
| `layout/manual.typ` | the page design and every part a text may use; no sentence of a manual |
| `text/<lang>/ui.yaml` | the layout's own words (Contents, WARNING, column heads) |
| `text/<lang>/controls.yaml` | the controls' names and places, by the control table's node |
| `text/<lang>/glossary.yaml` | the glossary |
| `text/<lang>/…/*.typ` | a written section: prose and calls of the layout's parts |
| `shots.json`, `pictures/<cockpit>/` | the pictures' list; the pictures and `marks.json` (§4) |

Text and layout are apart, so a Hebrew edition is a `text/he/` folder: `--input lang=he` reads it, Typst sets the
text right to left, and the checklist's lines come from the card's `he`. The game manual has one (§2.1).

**Drawn from the game's data** at every build:

| part | from |
|---|---|
| a procedure's steps (`steps("before_start")`) | the checklist card, `modern-iaf/data/checklists/*.json`: each item's line, how, where, and whether the sim ticks it |
| a step's key; a key named in the text (`key("Call the tower")`) | the sim's key table, `modern-iaf/data/keys.json` |
| a control named in the text (`ctl("MAIN_PWR")`) with its figure and number; the numbers and arrows on a picture | the cockpit's control table, `shared/extra/models/cockpit3d/<cockpit>.json` `controls` under `<cockpit>_controls.json`; `numbers.json`; `pictures/<cockpit>/marks.json` |
| a control's state in the sim | `shared/extra/models/cockpit3d/<cockpit>_status.json` |
| appendix A Checklist, B Key card, C Controls | the same three |
| the key card's keyboards (below) | the key table: the commands the Keys screen lists, each on its key's cap; and `own_keys.json`, the keys the flight scene reads by itself (`shared/terrain/terrain_view.gd` `_own_key`) that work in Modern IAF and have no record in its key table. `manuals.json` names a jet's `keys_out`, the records of switches and displays that its cockpit lacks, which its card, tables and index leave out, and its `key_names`, a key's name where the table's is another jet's display. The build stops when the scene no longer has a name of a record's `code`, and when `_own_key` reads a key that no record names (`own_keys` in `tools/manuals.py`): an own key keeps its row and its key, and a new command takes a free key |
| the game manual's Attributions | the game's record of credits, `shared/credits.json` `sim` and `made_with` (docs/credits.md), with each use's words from the setup's strings (`modern-iaf/setup/strings_<lang>.json`) |
| the game manual's screen, option and step names (`scr`, `stp`, `settings-table`) | the front end's and the setup's strings, `modern-iaf/menu/strings_<lang>.json`, `modern-iaf/setup/strings_<lang>.json` |
| a link to another manual (`other("game", "tower")`) | that manual's outline: the section's number and title |

**The build stops**, naming the file and the name, when a text names a key command the key table lacks, a control
the control table lacks, a checklist section or item the card lacks, a picture or pictured control without a name, a
section another manual's outline lacks, a listed key that the keyboard drawing has no cap for (or a modifier without a
keyboard, or two commands on one key), a credit without its use, licence, link or lines, a jet manual's text with one of the game's words (§2), or a picture that is black (§4 "Black captures"). A change to a key, a control, the card or a procedure therefore updates the
manuals' text and PDFs in the same merge: run the build.

**The keyboards** (the key card of every manual): landscape pages, one keyboard for the keys alone and one for each
modifier that has commands (Shift, Ctrl, Alt; a command has one modifier). The drawing is the ISO physical layout
(tall Enter, the key beside the left Shift) with the function row, the navigation keys and the numpad, in Typst
(`manual.typ` `kb-caps`); the sim reads keys by their place, so the caps carry the US legends. A cap shows its legend and
the command's name in 6 pt on its group's colour (the Keys screen's five groups). The colour is the group's only mark
(the user, 18 November 2026: "Keycard: no need for both color and a letter"); the five differ in lightness, each a
step darker than the one before (CIE lightness about 95, 89, 83, 73, 65), so they stay apart in a greyscale print; a name too long for its cap becomes a number, listed under the keyboard. The held
modifier's caps are dark. The keyboards and the tables hold every command of the table that has a group and a key,
the ones the Keys screen leaves out too (the stick on the arrows, the throttle steps on 9 and 0, the rudder).

**Keys on macOS** (the user, 18 November 2026: "Where we state ctrl key need to know if it is replaced with cmd on Mac
or not"). The facts, from `shared/controls/key_table.gd` and [front-end.md](front-end.md) §9.1: on macOS the sim
reads Cmd as Ctrl (`ctrl()`, `_held_modifiers()`), Ctrl still works, its Keys screen names Ctrl ⌘ and Alt Option, and
it starts from the laptop map (the record's `laptop` key). Keys are read by their place (`physical_keycode`), so
Option's characters change nothing. Inferred, not yet tried on the Mac: macOS keeps Cmd + Q (quit), Cmd + M
(minimise) and Cmd + H (hide) for itself, and Ctrl + arrows for its desktops. Every key a manual shows goes through one part of the
layout (`key-of`, behind `key("<command>")`, the steps' Key column, the controls list and the key tables): it prints
the key and, where macOS differs, one cap with the key on top and the macOS key under it, smaller (the user, 18
November 2026: "No need to write (macos: key). Just have the other option written below the current key"): the laptop
map's key, Cmd for Ctrl (Ctrl kept for Q, M and H, `mac-keeps-ctrl`), Option for Alt. The cap takes one line's height in
running text. "About this manual" explains it. The keyboards name both on the modifier caps (Win / Cmd, Alt / Option), darken Cmd
with Ctrl, and each page says which modifier a Mac takes. The build stops on a key combination typed by hand in a
text ("Ctrl +", `hand_keys` in `tools/manuals.py`). The keyboards draw the default map; the laptop map's 21 moved
commands show their macOS key in the tables.

For a Mac laptop's keyboard ([front-end.md](front-end.md) §9.1): Drop chaff and Drop flares are on Ctrl + Z and
Ctrl + X; the Keys screen shows Ctrl + Q for Leave mission and Ctrl + M for Mute, which work on a Mac;
View from the weapon is on F2; the eight commands on Home, End, Page Up and Page Down have laptop keys. A test of the
key table fails on a listed command with no key on that keyboard.

**Finding things in a PDF:** the contents, the bookmarks, every cross-reference, footnote and index entry are links.
A link to another manual is a relative link to `<file>.pdf#<section id>` (Typst writes each section's label as a
named destination), so it works while the PDFs sit in one folder. Whether a viewer opens the other file at that
section is the viewer's: checked 18 November 2026 only that the destinations are in the files (`pdfinfo -dests`);
macOS Preview is open.

### 3.1 The build in CI

The user's decision (18 November 2026): "Yes, ci to build manuals and update the repo on change".
[The Manuals workflow](../../.github/workflows/manuals.yml) runs when a push or a pull request changes an input of the
build: `modern-iaf/manuals/` (text, layout, pictures, lists), `modern-iaf/data/checklists/`, `modern-iaf/data/keys.json`,
`modern-iaf/data/fonts/`, the logo `modern-iaf/branding/`, the control tables `shared/extra/models/cockpit3d/*.json`, the credits `shared/credits.json`, the setup's strings
`modern-iaf/setup/strings_*.json`, the front end's `modern-iaf/menu/strings_*.json`, `tools/manuals.py`, `shared/terrain/terrain_view.gd` (its own keys are on the key card), or the
workflow.

| where | what it does |
|---|---|
| a branch, a pull request | installs the same Typst release (0.15.1, the official asset, checked against its SHA-256), runs the build, and keeps the PDFs for 7 days as the run's `manuals` artifact. A stop of the build (the list above) fails the run. |
| `main` | the same; then, when a built PDF differs from the committed one, the `publish` job commits the PDFs to `main` as `github-actions[bot]`: `Manuals: the PDFs rebuilt by CI from <commit> [skip ci]`. |

- The commit is a normal new commit on top of `main`. When `main` moved during the run, the job rebases its commit (its own PDFs win over an earlier run's)
  and pushes once more; a second refusal fails the run.
- Only the `publish` job may write to the repo (`contents: write`); it runs no build, it takes the PDFs from the
  build job's artifact.
- The bot's commit starts no new run: it changes only `modern-iaf/manuals/pdf/`, which the workflow's paths leave
  out, and its message holds `[skip ci]`.
- CI has no game assets and starts no Godot. It uses the pictures committed under `modern-iaf/manuals/pictures/`;
  every picture and `marks.json` the manuals use is tracked. A cockpit change that needs new pictures is shot locally
  (§4) and committed with the change.
- The same inputs give the same bytes: Typst gets a fixed creation time and the edition date, both from the last
  commit to the manuals' sources (the PDFs themselves do not count; sources edited and not yet committed count as
  today). Checked 18 November 2026: two builds in a row gave the same SHA-256 for all four PDFs, and the same day for the Hebrew edition.

## 4. The pictures

`modern-iaf/tests/_manual_shots.gd` (a real render; its header has the command) takes them from the game. For each
cockpit it starts a cold start-up lesson and hides the overlays. It saves
`pictures/<cockpit>/<shot>.jpg` (1,600 px wide) and, in `marks.json`, each part's box in its picture: the box round
the part's own mesh as the picture shows it, so a turned lever's box ends at the lever (19 November 2026: the box of the
mesh's turned bounding box reached the next row, and the ATT/FPM switch's number stood on another switch). A panel's
table lists its rows in their numbers' order. The Sufa and the
Barak share the F-16's cockpit, so both manuals draw the one set `pictures/f16/`, but for what the Barak's cockpit has
of its own (the HUD's frame, the threat warning's panel). Those pictures and their `marks.json` are in `pictures/f16d/`:
`shots.json` names the shots to take of the Barak (`only`), `manuals.json` the folder (`own_pictures`) and its display
pictures (`displays`).

| shots | from | camera | marks |
|---|---|---|---|
| a procedure's (`elec`, `jfs`, …) | `shots.json` | the pilot's eye: the head turns to the parts, as close as keeps them all in the picture; the cockpit cold and dark, as the procedure finds it. The F-15I's and the F-16's stand square in front of a few controls of one panel, as a panel's picture (only `canopy` is from the eye), and the F-15I's `avionics` has the displays on | each control's box; the build draws a numbered arrow to each, the number of the step that uses it, at the nearest free spot |
| `p_<panel>` | every row of the panel in `systems.json` | square in front of the panel (below) | each row's box (a row's `nodes` together); the build crops to them and numbers them |
| `overview_all` | every panel | the whole cockpit from above the seat | each panel's box |
| `d_<name>` (the F-15I) | `modern-iaf/tests/_f15i_manual_shot.gd` (its header has the command) | a display's or the UFC's own drawing; for the HUD the combiner glass in the pilot's view, in flight | none: the caption names the format |

**A panel's picture** is a figure, so it is taken from where every control shows (the orchestrator's brief, 18
November 2026), with the battery on and the lamp test held, so every lamp and legend is lit:

- The F-15I's overview is 2,560 px wide and closer (`PLACE`, `WIDTH_OF`), so that its boxes and pointers can be read;
  its HUD draws no symbols there. The seat above its cushion is cut out of the shell (`SHELL_CUT`), so that the stick,
  the throttles and the consoles show; two panels are marked on one control (`OVERVIEW_ON`).
- A pointer ends in the middle of its mark. So the mark of a row whose parts stand round bare panel is its first part
  (`FIRST_PART`: the AERP fittings, the HUD's mode buttons), and the mark of an F-15I light or switch guard is its
  outer end, clear of its words and of the switch (`_clear_legends`). `MARK_ON` names the part of any other control
  whose middle lies under a word or a neighbour.
- The F-35I's pictures are 2,560 px wide, its overview 1,500 × 1,760 from over the seat's back (taken last, `SHOT_ONLY=overview` with `--resolution 1500x1760`). Its panels that stand
  behind the throttle or beside the seat have a camera of their own (`PLACE`), and its small panels are cut to their
  marks by the layout. The running jet lights the display's and the front panel's (`RUNNING`).
- The PDFs are committed, so the F-16s' pictures are no bigger than their print shows: JPEG 4:4:4, quality 82 (`p_hud`
  92), a procedure's picture 1,120 px wide (`_jpeg`). The F-15I's are quality 82 too, at their full width. The game manuals' cockpit pictures (`flight_*`, `notebook_*`) are
  saved the same way, at 1,600 px (`magick <png> -sampling-factor 4:4:4 -quality 82 <jpg>`).
- The F-16's overview and HUD pictures are 2,560 px wide (`WIDTH_OF`). All are taken with `SHOT_NO_EXTERIOR=1` (the Barak's: `SHOT_JETS=f16d`). The panels
  with a display or a gauge have the jet running (`RUNNING`), and hydraulic system A fails for the pilot fault list's
  picture, which then has a fault to show. A panel of one control or one row takes its plane from its neighbours
  (`PLANE_OF`); the ELEC, EPU and AVTR legends read toward the nose (`NOSE_UP`); the marks of slanted lights are the
  lights' ends (`SLANT`). A `MARK_ON` entry of six numbers holds the arrow's point after the box.
- With `wide_figures` (`manuals.json`, the F-16s) a figure shows every mark whole with a wider margin, one number alone
  stands on its control's side of the picture, and a procedure's picture is whole with its steps' numbers beside it
  (`stepped`, `layout/manual.typ`).
- The camera stands on the normal of the plane through the marked parts' middles, on the pilot's side, far enough to
  hold them in 0.8 of the picture at a 30° view (`FILL_OF`: less for a panel whose legends stand far outside its
  controls). Parts on one line (a row of switches) span no plane: the camera
  looks across the line from the eye's side.
- Its near plane is 4 cm before the nearest marked part, so what stands in the way (the stick, the throttle, the
  ICP's edge before the MFDs' inner buttons, a sill) is cut away without a list of things to hide.
- The picture's top is the pilot's own: up on the front panels; on a console the nose or the outboard side, whichever
  is nearer to the top of the pilot's view of it from the seat, as the F-16's console legends are turned. The Adir's
  console legends all read toward the nose (`"legends": "nose"` in `shots.json`).
- The marks are projected through the camera that drew the picture, in the same frame, so picture and marks agree.
- A panel that stands turned about its own normal to the jet's axes (the caution light panel, about 15°; `GRID` in
  the script) has its picture's top turned to the grid of its marks, so its rows lie level.
- A panel whose far rows the model's own side wall hides from the square view (the landing gear panel's GND JETT and
  EMER JETT behind the cockpit's left wall) has its camera turned about the picture's top (`TURN`, 25° for `p_gear`).
- The stick and the throttle are hidden in every picture but their own, the whole cockpit's and a panel's that
  marks them (`HIDE`): from the seat they stand before the panels beside
  them (the AIR SOURCE knob was behind the stick).
- The stick, the throttle, the HUD, the DED's group and the canopy's panel are no flat panel: their pictures stay
  from the pilot's eye (`EYE` in the script; the stick's with a lamp at the eye and the head leant, `LAMP`, `LEAN`).

**The numbers on a panel's picture** stand in a column at each side with a leader to their mark. A number whose
leader would run over another mark (the ICP's inner keys, an MFD's top buttons) sits on its own mark's edge without a
leader, in 6 pt. The build stops when two numbers' boxes overlap or a number is drawn under 6 pt: each number's drawn
height is measured against a 6 pt digit's (`checked` in `callouts`, `layout/manual.typ`; a number that is a link to a
figure has no size yet, so a digit drawn the same way is measured for it).

**The displays' pictures** (`d_<name>.jpg`, chapter 6) are taken by the avionics slices' own shot scripts, each a
real render with its command in its header, and then cut and joined with ImageMagick: `_fcr_shot.gd` (`d_fcr_modes`,
`d_fcr_pages`, `d_hud_lock`), `_fcr_ag_shot.gd` (`d_fcr_ag`), `_mfd_s4_shot.gd` (`d_mfd_formats`, `d_mfd_menu_sms`),
`_avionics_s5_shot.gd` (`d_ded_pages`, `d_ded_ins`, `d_hud_modes`, `d_hsd`, `d_fcr_aiff`, `d_threat`, `d_threat_radars`) and
`_adir_s7b_shot.gd` (the Adir's), `_adir_tflir_shot.gd` (`d_tflir`), `_adir_gps_shot.gd` (`d_helmet_gps`), `_f16_weapons_shot.gd` (`d_hud_ccip_delayed`, `d_hud_gps`, `d_hud_gps_inrng`, `d_hud_gun_lock`; the HUD's part of the frame; `d_helmet`, the helmet's). The Sufa's serve both F-16 manuals, but for the six `d_hud_*`: the
Barak's, taken with `IAF_SIM_JET=f16d`, are in `pictures/f16d/`. The HUD's are taken at `--resolution 3840x2160`: its
lines are thin, so a smaller frame or a JPEG with halved colour (4:2:0) smears them. They are saved as JPEG 4:4:4,
quality 92 (`-sampling-factor 4:4:4 -quality 92`).

**The F-15C's displays** are taken by `_f15c_manual_shot.gd` (its header has the command), a group of pictures a run:
`SHOT_GROUP` is `mpcd`, `aa`, `ag`, `ils`, `ew` or `night`. The head-up display draws only with the game's own lens, so
the script runs at 3840 x 2160 (`night` at 1920 x 1080) and cuts the HUD's part out. The two pictures of the whole jet (`d_jet_side`,
`d_jet_cft`) are `_baz_shot.gd`'s, scaled to 1,200 px. Their `SHOTS` entries:

| picture | `eye` | `at` | `fov` | `size` | conformal tanks |
|---|---|---|---|---|---|
| `d_jet_side` | -28, 2.5, -9 | 0, 0.8, 0.1 | 13 | 1400, 420 | no |
| `d_jet_cft` | -24, -8, -14 | 0, 0.3, 0 | 13.5 | 1400, 420 | yes |

A control that is only a part of a bigger mesh has its place in `shots.json` `places`: a point in the cockpit, and
optionally a fourth number, half the mark's size in metres.

**The game manual's screens** (`pictures/game/`, 18 November 2026) are taken in English by the front end's own shot
scripts, each a real render with its command in its header, and scaled to 1,600 px JPEGs with ImageMagick (the name
without `_en`; a prefix per script): `_front_end_shot.gd` (no prefix), `_loadout_shot.gd` (`loadout_`),
`_briefing_shot.gd` (no prefix), `_notebook_shot.gd` (`notebook_`), `_flight_ui_shot.gd` (`flight_`),
`_devices_shot.gd` (`devices_`); `pilot`, `log` and `more_stats` are `_logbook_shot.gd`'s `pilot`, `log` and
`more_pilot` (24 November 2026, the combat logbook's sample flights). The setup wizard's (`setup_*`) and the loading screen's are the pictures of
`_setup_wizard_shot.gd` (`setup_welcome`, `setup_imagery`, `setup_install`, and since 25 November 2026 the skipped
step and the remove dialog, `setup_install_skipped` and `setup_install_remove`, staged on its Install page) and `front-end/loading_en.webp`. Only the pictures a section uses are
kept. The pilot on them is the shot scripts' sample pilot, without a picture: the game's default, the name's initials (25 November 2026; the user: "use the current default"). Every screen picture of both editions but the ground's was taken again on 25 November 2026 (the logbook's `pilot`, `log` and `more_stats` with the Pilot screens, for the initials), with the logo in the top bar and the Hebrew wording of that day; `devices_joystick_two` shows a second device. The training screens (28 November 2026, from main on the Mac): `training` and `lessons` are `_training_screens_shot.gd`'s `phases` and `lessons`; `lesson_brief`, `lesson_debrief` and `notebook_training` (the LESSON tab) are `_training_lesson_shot.gd`'s `brief_top`, `debrief` and `nb_1`; `missions` was taken again with them. `lesson_debrief` shows lesson 1.3 (Taxi and radio) over the sample take-off recording cut at the line-up call (the start-up and the taxi), taken again on 29 November 2026.

**A screen's numbered parts** (the user, 18 November 2026: "in game manual: use numbers on the screen shot instead
of where coulmn in the table"). The shot script writes beside a screen's picture `<screen>_<lang>.json`: `parts`, the
box of each node its `MARKS` lists (`get_global_rect()`, as fractions of the picture; a picture with a transparent
ground, the Hangar's jet, only where it draws), and `busy`, the boxes of the screen's other texts, buttons and
pictures. It is copied to `pictures/game/<name>.json` (`pictures/game-he/` from the Hebrew picture, whose layout is
mirrored). The parts are numbered in reading order, by lines from the top and in a line from the left, or from the right
in Hebrew. Each number stands outside its part, in the first free place beside it with a short leader to its edge
(`callouts` with `src`, `layout/manual.typ`): on no other part and no busy box, apart from the other numbers; the build
stops when a part has no such place. Numbered: the Hangar (`_front_end_shot.gd`, `hangar`).

**The ground's pictures** (`ground_signs`, `runway_markings`, `runway_aiming`; `pictures/game/` and `game-he/`, 18
November 2026) are taken by `_ground_shot.gd` (header: the command), a free camera over Ramon on the chase camera's
node, the lesson's boxes and the jet hidden (`SHOT_POSE="x y up heading pitch fov"`, UTM metres). The signs are from
`airbases.json`: Ramon's 07R / 07L direction sign (`658554 3404946`, 12 m from it) and its 07R holding sign
(`658864 3405388`); the markings from 14 m over the 25R threshold (`660664 3406682`) and 22 m over the runway 330 m in.
Each is cropped or joined with ImageMagick; its numbers' boxes are written by hand beside it (`<name>.json`, no
`busy`), as the build reads them (`screen`, `numbered`). The Ramon runway has no yellow chevrons before its start, so
the text names them without a number. The crash page (`crash_page`) is `_crash_page_shot.gd` (a sample loading fault,
English and Hebrew, cropped to 1,520 x 380 px).

**The Hebrew edition's screens** (`pictures/game-he/`, 18 November 2026) are the same scripts' Hebrew pictures
(`<name>_he.png`), scaled the same way. Three pictures have no language in their script: `notebook_radio` and
`notebook_training` are taken with `SHOT_LANG=he NB_SHOTS=radio,training` (`_notebook_shot.gd`), `devices_keys_mac`
with `SHOT_LANG=he` (`_devices_shot.gd`). `flight_mfd_view` shows a display of the jet, which is English in both.
`setup_install_remove` and `setup_install_skipped` are the same script's Hebrew pictures.

**Black captures** (found 18 November 2026). `_mfd_s4_shot.gd`, `_fcr_ag_shot.gd` and `_avionics_s5_shot.gd` put the
jet in the air and then sent the "start engine" command (213). An air start has every system running; the command ran
the start sequence again, so the AVIONIC POWER systems (MMC, ST STA, MFD, UFC) were off and the MFDs and the DED drew
nothing until the script's next air start. The three scripts put the jet in the air without it. The build stops on a picture
under `pictures/` whose mean brightness is under 0.005 of white (`dark_pictures` in `tools/manuals.py`, measured with
ImageMagick; the darkest good picture, the Adir's threat display with a missile warning, has 0.011).

**A drone in a picture** flies where its own flight model is: moving its node (`mission_entity_moved`) does not move
it, and it is back on its path the next frame. A script puts the jet behind the drone where it flies (`_behind` in
`_fcr_shot.gd` and `_f16_weapons_shot.gd`: the drone's flight model state, the jet at its velocity and pitch). For the
helmet (`d_helmet`) the lock is taken ahead, then the jet moved, and the script turns the head itself, the camera
`VIEW_3D_LOOK_DOWN_DEG` below it on the drone.

**A night picture** (checked 19 November 2026). Modern IAF's front end has no hour setting: a mission's hour is its
`time` in `modern-iaf/data/missions/<name>.json`, compiled into the start time (misc `0x460`). A flight that starts at
night has a night sky and a night cockpit, as the player gets. A script sets the hour with `-- --hour H` on the command
line (`terrain_view.gd` `_spawn_mission_objects`), which is the same start time. Setting `runtime.misc["0x460"]` in
flight darkens the world at the next second but not the cockpit: its night is set once at the start, as in the
original (`FUN_004d8eb0`); such a script also sets `cockpit.night` (`_cockpit_sharp_shot.gd`). `SHOT_HOUR` of
`_imagery_shot.gd` changes only a flight with no mission.

`SHOT_ONLY=p_` (or `overview`) takes only those and keeps the others' pictures and marks. A picture is taken again
when the cockpit's model, the shot list or a panel's rows change. `RUNNING` names the pictures of displays: they are
taken with the jet running, so that no display is black.

The F-16's cockpit model is derived from the FlightGear F-16 (GPL-2.0-or-later,
`shared/extra/models/cockpit3d/SOURCES.md`), so its pictures carry that licence; the F-35I's cockpit is ours. The
F-15I's pictures show its shell made from the FlightGear F-15 (GPL 2.0 only) and carry that credit
([../../docs/aircraft-models.md](../../docs/aircraft-models.md) §6.7).

## 5. The page design

A4, one column, Heebo 10.5 pt, the front end's navy and blue. A title page (navy: the sim's logo at the top, 36 mm
tall, the lockup of the edition's language from `modern-iaf/branding/`, aligned with the title's edge; the title and
the subtitle in the middle; the edition at the foot); a header with the manual and the chapter;
a footer with the edition (the date of the last commit to the manual's sources, `modern-iaf/branding/` among them)
and the page. Chapters start a page.
Parts:

- **Status chips** on the contents page and on each planned section: Modelled, Partly modelled, Not modelled.
- **Steps**: a numbered table; the control in bold, then its position; how to do it; where it is; the key. The
  reaction to the action (a light, a needle, a message on a display) stands on its own line, bold after a blue arrow
  (the user, 18 November 2026: "bold on reactions like a light should turn on or needle move because of the click");
  "About this manual" states the convention. The card holds no reaction field, so a section's text gives them
  (`steps(..., seen:)`), only ones the card's `how` or `check` or the sim shows. A step of a system that is not modelled carries ○ and "Not modelled: read and
  acknowledge". The ○ has its own column beside the number's (the user, 18 November 2026: "the circle symbol … is
  moving the number, not good"), so numbers, circles and texts stand in straight columns in every step table and on
  the checklist card; a step's row stays on one page.
- **Contents**: a section's status chip has its own column before the page number.
- **Pictures in a procedure** (the user, 18 November 2026: "the legend for each pic is disturbing the read flow"): a
  picture stands just before the first step that uses a control on it, and the number on each arrow is the number of
  the step that uses that control (two steps: both numbers); no legend. `steps(sid, figs:)` derives it from the card's
  `control` and `marks.json`; a picture of another section is drawn again with that section's numbers. The build
  stops when a picture shows no control of its section's steps, or a step uses a pictured control that none of the
  section's pictures shows.
- **Pictures in "Description and systems"** (`callouts`): the panel's part of its picture, the numbers in a column on
  each side with leader lines, the panel's table under it (§2).
- **WARNING / CAUTION / NOTE** boxes (red, amber, blue): what happens and how to avoid it. They describe the sim.
- **Sources** as footnotes; our own reasoning is said to be inferred in the text.

## 6. The standards

| standard | how the manuals meet it |
|---|---|
| ISO 24495-1 (plain language) | short sentences, the pilot addressed as "you", one term per thing (the glossary), what the reader needs first (purpose, then steps), findable through contents, bookmarks, cross-references and index |
| ISO/IEC/IEEE 26514 (software user documentation) | a title page with the edition, contents, "About this manual" (audience, scope, conventions), procedures as numbered steps with their start conditions and results, a troubleshooting table per procedure, reference appendices, glossary, index; the manual is checked against the software by the build |
| IEC/IEEE 82079-1 (instructions for use) | the signal words WARNING, CAUTION and NOTE with one meaning each, stated in "About this manual"; a safety message names the consequence and how to avoid it and stands before the step it concerns; pictures beside the steps they serve; the statement that the manual instructs for the sim, not for a real aircraft |

## 7. Open

- Cross-manual links in macOS Preview: to check on the Mac.
- The manuals' marks checked against the status data and the code on 2026-11-18: the F-16's CMDS O1, O2 and JMR
  switches only move (`cmds.rs` keeps their state and nothing reads it), so their status is `moves`.
- Found while writing chapter 1, the game's and listed, not changed here: the Manuals screen names the game manual
  "Modern IAF".
- Open in chapter 1's sources: the AOA indexer's colours, the caution panel's count and the cabin pressure schedule
  (pictures in the flight manual); for the F-35 the tank layout, the gear and brake systems, the ICAWS categories'
  definitions and the cockpit switches' functions.
- Found while writing chapter 2, the game's and listed, not changed here: the card has no line for the speedbrakes or the
  altimeter before landing, which the real "Descent/before landing" has.
- Found while writing chapter 3, the game's and listed, not changed here:
  - STORES CONFIG lights on an inferred rule of which loads are category III (cockpit.md §5.7). FLCS BIT FAIL lights
    from the MFD's BIT only.
  - The "engine cut out" damage (flag 2) is never picked, so its restart path is dead code.
  - An engine fire stops the thrust of a single-engine jet (`damage_bits`); the extinguisher (a 1998 function; the real
    jets have none in the cockpit procedure) restores the engine at once.
  - An ejection works at any height: the low limits (50 m, 200 m inverted) only mark the recording's `eject` event
    `short` (`Settings.eject_ends_sortie`).
  - "Bingo" is spoken at a fixed 1,000 lb and 500 lb; the HUD's FUEL cue uses the pilot's bingo.
  - The F-16's hook switch lights the HOOK caution only; the F-35I's hook and FCS RESET move only, and its AUTO
    RECOVERY switch only silences the "Pull up" call (the cockpits' `_status.json`).
  - With the brakes damaged (flag 5) the wheel brake key does nothing, but the parking brake still holds the wheels
    (`flight.rs` reads it apart from the key; found 2026-11-18, the manuals say so).
  - The notebook's EMERGENCY pages (`modern-iaf/data/notebook.json`) hold steps the sim cannot do: motoring after a
    hot start, an engine fire on the ground, the ejection handle.
  - No horn or light warns of a low speed. (The gear's horn and `horn_silencer`, the F-16's `alt-gear` and its EPU work,
    cockpit.md §5.9.)
- Found while writing chapters 4 and 5, the game's and listed, not changed here:
  - The speed and g limits, the tyres, the brakes, the c.g. and the category III load have
    consequences on the 6-DoF ([flight-model.md](flight-model.md) §9.20); the chapters say so.
  - The limits with the gear down (g, 15° angle of attack with stores, roll) and category I loads' rolling g limits are not there.
  - The control laws do not change with the gear handle down (read from flight-model.md §9.11, not from the code): the stick commands g on the approach, where the real
    F-16 commands pitch rate up to 10° angle of attack.
  - The inverted deep stall is not modelled; open speedbrakes do not lower the departure resistance.
  - The Adir's limits (checked 2026-11-18): its sourced ones are its own data (`data_set::F35I`: +9 g, 50° angle of
    attack, the approach; `jets.rs`: the top speeds' fit; `modern-iaf/data/db/units/f35i.json`: the 70,000 lb take-off weight). Open, no
    public figure found, so the F-16's value stays (inferred): the touchdown limits, the gear limit (`gear_limit`),
    the negative g limit, the roll and the control laws; it has no asymmetric-load limit, so no warning.
  - The JFS's time limits and the negative-g fuel limits are not there.
  - The low-speed warning tone follows the angle of attack alone (27°, the Adir 52°); the real F-16's tone has its own
    conditions (the flight manual's figure 1-50, a picture; not compared).
- Open after the footnote check (§8): the Barak's own engine limits and air start (F110-GE-100, a Block 40 manual) have
  no public source found.
- Open in chapter 3's sources: for the F-35 every emergency procedure (fire, engine failure and restart, electrical
  and flight control failures, out-of-control recovery, alternate gear, ejection envelope).
- Open in chapter 2's sources: the F-16's climb schedules (the performance manual, not public); for the F-35 the climb
  schedule, the approach speeds, the landing technique and the air-refuelling cockpit procedure; the footnote for the
  F-16's exterior inspection names figure 2-4 without its page.
- Found by the black captures, the game's and listed, not changed here: the "start engine" command (213) sent in the
  air runs the start sequence again, so MMC, ST STA, MFD and UFC go off and the displays go dark until it ends.
- Found while writing chapter 6, the game's and listed, not changed here:
  - A GPS bomb's PRE target cannot be set in Modern IAF (avionics-plan.md G4): PRE has a target only when the route
    has a target steerpoint.
- The Adir's GPS bomb helmet picture (`d_helmet_gps`, `_adir_gps_shot.gd`, 19 November 2026) is taken level, inside the release range and outside the minimum range (inside the minimum range the HUD shows no TMR / IN RNG). PRE aims at the route's Target 1, and the radar point gets its own circle.
- Not verified in the game: how
  the gun is selected in A-A and A-G, the zoom keys and the cursor keys on the TFLIR, the dispenser's modes on the Adir.
- The review of 18 November 2026 checked the lessons, the
  tower, the Settings, the Loadout rules, setup and the bases against the code; the pilots, Hangar, keys and joystick
  and troubleshooting sections were read with few code checks, and the one-instruction-a-step rule was sampled.
- Found while writing the game manual, the game's and listed, not changed here (read from the code, not run):
  - `keys.json`: record 0 is labelled "Toggle map / cockpit" while Esc opens the pause menu; "Look forward" sends
    the F1 command, so in the cockpit it toggles the HUD-only view.
  - `strings_en.json` `shadow_reach_about` says "Far draws…" while the row is an Off / On switch; the fourth
    Antialiasing choice (FSR 2 / MetalFX) has no string key.
  - The Keys screen's "Reset all" asks no confirmation.
- Resolved on `main` (22 December 2026): the F-15I Ra'am's display formats, pilot body/canopy, stencils, radios and
  navigation, course phases 3–8, Epic Fury CAP, Hatzerim shelters (S7, S13, S14, S11)
  and taxi signs, Hatzerim arresting cables, emergency generator MPCD, MPD caution page, voice warnings, sounds,
  engine monitor display, radar auto acquisition, NCTR, EWWS, A/G radar PVU and dual-seat ejection (A207–A222) are
  built; its checklist card `modern-iaf/data/checklists/f15i.json` is now read by the Ra'am's training lessons.

## 8. The footnotes checked at their sources

Checked 18 November 2026: every footnote of the three jet manuals was read at its cited place. The F-16 flight manual
(T.O. GR1F-16CJ-1) and the avionics manual (T.O. GR1F-16CJ-34-1-1, page scans) were read from their public copies; web
pages were fetched once each. A citation stays only where the source was seen to support the statement.

| manual | uses | confirmed (place fixed) | corrected to the source | downgraded to inferred / open | removed |
|---|---|---|---|---|---|
| F-16I Sufa and F-16D Barak (one text, `f16/`) | 284 | 260 (28) | 24 | 0 | 0 |
| F-35I Adir (`f35i/`) | 130 | 104 (5) | 19 | 6 | 1 |

- The F-16's section 1.2 rows (`f16/systems.json` "does"): 299 checked against the flight manual's section I; 29
  corrected, 144 marked inferred (avionics the section does not describe: the MFD's buttons, the ICP, the CMDS, the
  threat warning, the HUD's remote panel, AVIONIC POWER, the KY-58), 126 agree.
- Corrected in the F-16s, the larger ones: the thrust in SEC (70 to 80 % for the Sufa's engine), the Barak's zoom
  speed, the air start's wording, the trapped fuel's AIR SOURCE positions, the roll rate in CAT III, the arresting
  speeds, the oxygen levers and OXY LOW, the FUSELAGE and FORM lights, the bingo cue; the INS alignment times are the
  simulator manual's.
- The Adir's downgraded: the grips' switch list (sam.gov), the helmet's frames (slideshare, four uses), a lift-off
  speed (WION). Removed: the bay doors' timing. One footnote stays second-hand and says so (Pratt & Whitney's page
  returned no text). The real maximum take-off weight is 65,918 lb; the sim's own 70,000 lb stays in its data.
- Of the Adir's 104 confirmed, one is the second-hand footnote.
