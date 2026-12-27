# Modern IAF: the F-16s' threat warning, MAW, countermeasures, AIFF, data link and AWACS

**Terms:** AIFF = advanced identification friend or foe (an interrogator); AWACS = the airborne early-warning
controller; CMDS = countermeasures dispenser set; CMS = countermeasures management switch (on the throttle); DL = data
link; LOS = line of sight; MAW = missile approach warning; RWR = radar warning receiver; TTI = time to impact; TWP =
threat warning prime panel; VMS = the F-16's voice message system. "Inferred" = our own reasoning; "open" = no source
found.

17 November 2026 (avionics slice 5, part B; [avionics-plan.md](avionics-plan.md) E1, E2, E4, R15, N5, N6, N7; gaps
G3's threat display, G13, G19, G20, G30, G31). The Sufa's and the Barak's electronic warfare and identification in the
3D cockpit. The logic is Rust in `crates/iaf-avionics` (`ews.rs`, `cmds.rs`, `aiff.rs`, `datalink.rs`), bridged by
`IafEws` (`crates/iaf-godot/src/ews.rs`); `shared/weapons/ews.gd` wires it to the game and `player_weapons.gd` runs it
on the modern F-16s only (`modern_f16`), so reborn's own jets are unchanged. Every modern F-16 has the threat display,
the CMDS and the data link; the aircraft definition adds the AIFF and the MAW (`airframe.json` `"ews": {"aiff": true,
"maw": true}`, the Sufa's). The Barak has the AIFF, not the MAW (`modern-iaf/data/planes/f16.json`; avionics-plan.md B4, B8).

The F-35I Adir runs the same set (slice 7, 17 Nov; `airframe.json` `"ews": {"maw": true, "combat_id": true}`): the
threat display on its TWD ([../../docs/f35i.md](../../docs/f35i.md) §4.3) with the TWP keys of §1, the MAW as its DAS's
warning on the TWD and in the helmet (§3), the data link on its TSD, on from the start (MADL / Link 16 run by the
mission systems; inferred: no DL switch), and its combat ID instead of the AIFF's interrogations (§5): every unit's
identity in `state.ident` (`aiff.rs` `combat_id`, inferred: a friend that answers the interrogator, which runs by
itself, is a friend; a unit the AWACS's track names hostile or whose radar the threat warning hears is hostile; else
unknown). The CMDS runs as the F-16s' (STBY at the start, its keys of §1); the jet has no CMDS panel.

The F-15I Ra'am runs the set from its definition's `ews` too (`modern-iaf/data/planes/f15i.json` `"ews": {"aiff":
true, "maw": true}`; `player_weapons.gd` makes the set for any Modern IAF jet whose definition has an `ews`): the AIFF
on its keys of §1, its replies on the A/A radar format, and the data link on the JTIDS knob, on at any position but OFF
(inferred), its tracks on the TSD ([../../docs/f15i.md](../../docs/f15i.md) §4.3). With the set its RWR takes the
modern F-16s' rules: every aspect, radars only, the new-threat tone played by the threat display. Its MAW (the Elisra
suite's, a PAWS inferred: [research/missile-warning.md](research/missile-warning.md) §6) warns of every missile at the
jet as §3, so an infrared launch, silent on the RWR, is warned of. The threat display and the MAW's warnings are on the
TEWS format, with the CMDS's mode, program and counts at its foot; PB20 PRI / OPEN, PB18 UNKNOWN, PB16 the CMDS's programs page (seen and set there). The CMDS runs as the
F-16s' on its keys of §1 (STBY at the start): the F-15E's dispenser and TEWS control panels are the rear cockpit's, so
the front seat has the throttle's CMD switch (the CMS keys) and the intercom panel's TEWS knob (the THREAT knob's
tones). The
jammer is the suite's (the definition's `jammer`, on J). Its sources and layout: [../../docs/f15i.md](../../docs/f15i.md)
§4.4, §5.

## 1. Keys and controls

The user has no HOTAS ([avionics-plan.md](avionics-plan.md) §8, decision 3), so each function has a key, a click in the 3D cockpit, or both.

| key | command | does |
|---|---|---|
| O | 260, 0 | AIFF SCAN interrogation (the real TMS left, short) |
| Shift + O | 260, 1 | AIFF LOS interrogation about the FCR's cursor (TMS left, held) |
| Shift + `;` | 221, 3 | TMS left: in CRM and STT also the AIFF's SCAN (ACM keeps its SLEW pattern) |
| P | 261, 0 | CMS forward: run the selected program |
| Shift + P | 261, 1 | CMS aft: stop dispensing; AUTO's enable and SEMI's request dropped |
| Y | 261, 2 | CMS right: consent in SEMI, enable AUTO |
| Shift + Y | 262 | the CMDS MODE knob, one position on (OFF, STBY, MAN, SEMI, AUTO, BYP, round) |
| Ctrl + Y | 263 | the next manual program (1–4, round): the PRGM knob turns with it |
| Alt + Y | 264, 0 | TWP HANDOFF: the diamond to the next threat (inferred) |
| Alt + I | 264, 1 | TWP MODE: PRI (the 5 highest-priority threats) or OPEN (up to 16) |
| Alt + O | 264, 2 | TWP UNKNOWN: the unknown emitters shown |
| Alt + J (held) | 264, 3 | TWP TGT SEP: overlapping symbols spread wider |
| Ctrl + I | 264, 4 | TWP SYS TEST: a test pattern for 3 s |
| Alt + K | 255 | IFF IDENT: the transponder's IDENT for 18 s (§8); the left eyebrow's IFF IDENT button sends it too |
| — | — | the DL switch: a click on the 3D cockpit's DL switch only (ews.gd `link_power`) |

Clickable (`shared/extra/models/cockpit3d/f16_controls.json`, each row's `system` in `cockpit3d_controls.gd`): the
TWP's HANDOFF, `pri`, `unk`, `sep` and SYS TEST buttons; the CMDS panel's `MODE_50_knob`, `PRGM_50_knob`, `CH_50_switch`, `FL_50_switch`,
`01_50_switch`, `02_50_switch`, `RWR_50_switch`, `JMR_50_switch`, `MWS_50_switch` and `JETT_50_switch`; the AVIONIC
POWER panel's `dl-switch`; the THREAT and MSL volume knobs (`threat-vol-knob`, `msl-vol-knob`). A key moves its
switch too (the switch shows the system's state each frame). HANDOFF and SYS TEST have
no part of their own that moves: their lamps' faces take the click (`click`: the key's command). LAUNCH is a light. The MODE knob has all six positions and the PRGM knob stops at the programs 1 to 4 (BIT is a
painted mark); both are ours over FlightGear's model ([cockpit.md](cockpit.md) §5.13).

## 2. The threat display (E1)

On the 3D cockpit's RWR scope (`cockpit3d_display.gd` `_threats`), from the RWR's cockpit copy (`rwr.rs` `display`),
after the dash-34's threat azimuth indicator ([../../docs/real-mfd.md](../../docs/real-mfd.md) "The threat azimuth
indicator") and the MLU's ALR-69[^mlu1]:
- the ownship "+" in the centre, 12 ticks at 30° on the edge and the inner ring;
- each threat at its bearing on the ring of its lethality: a launch at 0.3 of the scope's radius, a lock on the inner
  ring (0.58), a search radar at 0.9 (inferred: the ALR-69 class of sets places a symbol by lethality; the dash-34's
  set places it by the range it estimates, which would pile the range's close drones on the centre);
- the label by class (`ews.rs` `identify`, inferred from figs. 1-133 / 1-134): an aircraft by its number under a hat
  ("16", "15", "35" for the F-35), a SAM by its digit ("2", "6", "H"), AAA "A" in a box, a ship "S"; anything else
  "U", shown only with UNKNOWN on;
- priority: a launch, then a lock, then the nearest; the top one in a diamond (HANDOFF moves it); a lock in a square,
  a launch in a circle flashing at 3 Hz (the MLU's launch light);
- a launch shows on its launcher's symbol, so the type the scope names for a missile is the radar that guides it ("35"
  in the circle: an F-35's radar). Only a radar-guided missile's launch is heard (`rwr.rs` `radar_only`, the weapon's
  kind: 600, 610, 630); an infrared one (570, 580, 620) sends no radar signal, so it lights no circle, no launch lamp and
  no launch tone, and it does not start the CMDS's RWR program. It stays on the list of missiles at the jet (the
  decoys', the MAW's). Sources and reasoning: [research/missile-warning.md](research/missile-warning.md) §2;
- PRI shows 5, OPEN up to 16 (MLU fig. 7-3); PRI at power-up (inferred);
- a new threat flashes for 4 s with the new-threat tone (WRN_NEW_GUY; the time inferred); HANDOFF plays the same tone
  (inferred: the real set plays the handed-off threat's own tone, which the sim does not have);
- separation: a symbol within 0.45 of the scope's radius of one already placed (the top threat's diamond is 0.43
  wide) moves along its ring, counter-clockwise then clockwise in turn, until clear; TGT SEP held widens the gap to
  0.65 (inferred);
- SYS TEST: one symbol of each class on the inner ring for 3 s (inferred);
- the own jammer on (the Sufa's, J; [../../docs/ai.md](../../docs/ai.md) §15.6): every named radar's label between
  chevrons, ">6<" (the dash-34's "jamming (steady)", fig. 1-133; docs/real-mfd.md); the Barak has no jammer modelled.

The THREAT knob scales the new-threat tone, the MSL knob the launch tone. On the modern F-16s the RWR hears an
aircraft's radar from every side (`rwr.rs` `all_aspect`); the 1998 rule heard an aircraft only more than 120° off the
nose. With that and the "35" label the range's radar drones (`drone_radar`, Drones 4) show on the scope, also from
ahead (the 1998 glyphs have no F-35).

## 3. The MAW (E2)

The Sufa's PAWS gives "the direction, missile type, and time to impact"[^janes]; it sees every missile's motor, whatever
its seeker. `ews.rs` `Maw` reads the list of missiles launched at the jet, radar-guided and infrared: for each, its
direction off the nose, the range over the closing speed (TTI; inferred), "--" while it does not close, and its class.
The RWR scope shows an "M" on the edge at that direction, flashing, with the class and the seconds under it: "AAM 12".

- The class (`ews.rs` `launch_class`, inferred): "SAM" for a missile launched from the ground or the sea, "AAM" from the
  air. The PAWS reports where a missile was launched from and names air-to-air missiles, SAMs and MANPADS among what it
  detects; how finely its "missile type" goes is open, and no source shows a warning that writes a missile's
  designation (AIM-9X, R-73), so the sim names the class only. The sim takes the launch point from the launcher's
  unit class (`rwr.rs` `ground_class`, the same classes as the RWR's SAM light). Sources:
  [research/missile-warning.md](research/missile-warning.md) §3. The text under the "M" is made in Rust
  (`ews.rs` `Warning::label`) for every display that draws it.
- The tone: the launch tone runs while the MAW warns, so an infrared missile, which the RWR does not hear, sounds it
  too (`rwr.gd` `maw_warning`; inferred: the PAWS gives "audio-visual warning signals", their sound on the Sufa is open).
  No voice: the F-16's voice message system has no missile call.
- The Barak has no MAW: an infrared missile at it gives no warning at all.

The F-35I's DAS gives the same warning, with the same class, on the TWD, the DAS format and the helmet
([../../docs/f35i.md](../../docs/f35i.md) §4.3). Whether the real DAS names a type is open.

## 4. The CMDS (E4)

A cockpit procedure; what each decoy then does to a missile is each seeker's own chance (Modern IAF's,
[../../docs/real-weapons.md](../../docs/real-weapons.md) §2.3).
After the simulator manual the plan cites[^dcs]: MODE OFF / STBY / MAN / SEMI / AUTO / BYP; CMS forward runs the
selected program in MAN, SEMI and AUTO (BYP one chaff and one flare); CMS aft stops it; CMS right gives consent in SEMI
and enables AUTO. A missile launch heard by the RWR (RWR switch on; a radar-guided one, §2) or seen by the MAW (MWS switch on) makes SEMI ask
for consent with the VMS's "Counter", and AUTO, enabled, run the program and say "Counter". SEMI's request lapses
once no launch is left at the jet (the RWR's and the MAW's lists empty): a later CMS right starts nothing (inferred). The JMR switch's input
starts nothing (the jammer runs on its own J key, [../../docs/ai.md](../../docs/ai.md) §15.6). CH and FL power each dispenser; O1 and O2 move only (the sim
carries no other dispenser). JETT releases every flare, one each 0.1 s (inferred). Each release goes through the
game's own dispense (`player_weapons.gd` `dispense`), so it is counted, refused with the gear down and limited by the
decoy pool as the Drop chaff and Drop flares keys are (Ctrl + Z and Ctrl + X).

The programs (ours, inferred): burst quantity and interval, salvo quantity and interval per expendable.

| program | chaff | flares |
|---|---|---|
| 1 | 1 × 1 | 1 × 1 |
| 2 | 2 bursts 0.1 s apart, 2 salvos 1 s apart | the same |
| 3 | 2 bursts 0.1 s apart, 4 salvos 0.75 s apart | none |
| 4 | none | 2 bursts 0.1 s apart, 3 salvos 1 s apart |

"Chaff flare, low" as either count falls to its BINGO quantity (10 at first, inferred; set on the EWS page) and "Chaff
flare, out" as one reaches none, both with the EWS page's BINGO option on (the VMS's words; the sim's Betty clips `BTY_CHAFF_FLARE`, `BTY_LOW`, `BTY_OUT`, `BTY_COUNTER`, [sound.md](sound.md)
§3). The panel starts as a hot jet's: STBY, CH, FL, RWR, JMR and MWS on (inferred). The DED's EWS pages set the
programs, the BINGO quantities and the options (§8).

## 5. The AIFF (R15)

The Sufa and the Barak (`airframe.json` `ews.aiff`; the Barak's in `modern-iaf/data/planes/f16.json`). After the MLU M1 guide[^mlu1] (docs/real-hud.md "IFF"): SCAN covers ±60°
in azimuth and elevation, LOS ±15° in azimuth about the FCR's cursor; a friend replies with a green circle, a reply of
unknown nature with a yellow square, no reply shows nothing; the replies show where they came from, on the FCR's A-A
format (at the reply's bearing and slant range, as the radar places its contacts: `f16_mfd.gd` `fcr_place`, so a
reply sits on its contact) and the HSD, for 3 s (a simulator guide's figure); a SCAN blanks the FCR's own targets meanwhile (1 s, inferred).
The interrogator reaches 160 NM, the FCR's longest scale (inferred). In the sim a unit on the player's side is a
friend and a hostile one does not reply; no unit answers "unknown" yet (the sim has no neutral aircraft).

## 6. The data link (N5)

With the DL switch on (it starts off), the HSD and the FCR show the flight's other jets (a cyan circle with their
number in the flight) and the AWACS's tracks of the aircraft it sees (a green circle for a friend, a red diamond for a
hostile, after the F-35's identity shapes, docs/real-hud.md "IFF"), each with a line along its heading; the symbols and
their colours on the F-16 are inferred. The AWACS sees as the game's AWACS calls do (`fctrl.rs`: about 96 km round the
jet, aircraft above the terrain + 175 m) and names each track by its side (inferred). The tracks refresh every 4 s
(inferred). On the FCR they show in the A-A search modes, not over EXP, by slant range as the AIFF's replies (§5).

## 7. The AWACS (N6)

The game's contact calls (docs/radio.md §4, `fctrl.rs`, `radio.gd` `_awacs`) run in every mission: from 60 s into the
flight, every 12 s, an aircraft within 35 NM: "Kidon 1, bearing 090, 15 miles, target, heading 270, free to engage". While an Eitam flies they cover only what its radar sees, and
none once it is lost ([docs/ai.md](../../docs/ai.md) §24.4). The
range's drones are the calls' contacts. The sim's voices file holds their templates (`ACFT_FCTRL_LONG`, `_SHORT`) and
97 particles in the AWACS's voice `am_fenrir`, with Hebrew subtitles; the `voices` step (Kokoro, [sound.md](sound.md)
§5) makes the `awx_*.ogg` clips.

## 8. The DED pages

On the ICP and DED of [ufc.md](ufc.md) (`ufc.rs` `ews_lines`; the jet's state through `Nav.ews`, an entry back as
`Effect::Cmds`, applied by `ews.gd` `ded_edit`). The layouts follow the DCS guide's EWS, IFF, DLNK and INTG pages[^dcs]
as far as the sim has the data (inferred where they differ). A jet without these systems (reborn's) has none of them.

| page | how | shows / sets |
|---|---|---|
| EWS CONTROLS | LIST 7 | the chaff and flare counts, the CMDS mode; the options REQCTR ("Counter" in SEMI / AUTO), BINGO (the low / out calls), FDBK ("Chaff flare" as a program starts), REQJAM (shown and set only: the sim's jammer takes no request), each toggled by M-SEL (0, ENTR) |
| CMDS BINGO | SEQ | the chaff and flare BINGO quantities (0–99) |
| CMDS CHAFF / FLARE PRGM | SEQ, SEQ; INC / DEC the program 1–4 | BQ (0–99), BI (typed in thousandths: 20 = 0.020 s, to 10.000 s), SQ (0–99), SI (typed in hundredths: 50 = 0.50 s, to 150.00 s) |
| IFF | the ICP's IFF button (a click on the 3D ICP only; the AIFF itself is on O / Shift + O) | the transponder (XPDR): modes 1, 2, 3/A and C, each on or off by M-SEL (0, ENTR), the codes of modes 1 (two octal digits), 2 and 3/A (four), IDENT while it replies; SEQ: the AIFF's SCAN and LOS volumes, reach and reply time, "NO INTERROGATOR" without one |
| DLNK | LIST ENTR | the DL switch, the flight's jets and the tracks on the link, its update time |
| INTG | LIST RCL | the last interrogation (SCAN / LOS) and the friendly and unknown replies on show |

The transponder is a cockpit procedure: its modes and codes are set and shown, and nothing in the sim interrogates
the jet. At power-up modes 1, 3/A and C are on, mode 3/A at 2000 (ICAO's code for none assigned; inferred). IFF IDENT
(Alt + K, or a click on the left eyebrow's IFF IDENT button) replies with IDENT for 18 s (inferred, within the 15–30 s transponders
give it). The CNI page's IFF field (line 5, left) shows "M" and the modes on, with "I" during IDENT (inferred, after
the DCS guide's CNI page). The real jet's crypto modes (4 and 5) are open.

## 9. Tests

- Rust: `ews.rs` (symbols, priority, PRI / OPEN, separation, HANDOFF, SYS TEST, the jamming chevrons, the MAW's
  direction, TTI and class),
  `cmds.rs` (a program's count at its interval, SEMI / AUTO, low / out, JETT), `aiff.rs` (a friend replies, a hostile
  does not; SCAN and LOS volumes), `datalink.rs` (members, AWACS tracks, the switch), `rwr.rs` (all-aspect, stable
  ids, `radar_only_hears_no_infrared_launch`), `betty.rs` (the CMDS calls).
- Headless: `modern-iaf/tests/test_sim_ews.gd` on the range: the drones' lock as "35", each symbol on its ring and
  apart from the others, each TWP key, a radar-guided launch in the launch circle and an infrared one off the RWR, the
  MAW's "AAM" warning and its tone (none on the Barak), the CMDS in MAN and SEMI, the AIFF by O and by TMS left (its circle on
  its FCR contact), the data link, the DED's EWS, transponder (a mode 3/A code, IDENT on Alt + K), IFF, DLNK and INTG
  pages, the DED's texture over its screen, an AWACS contact call heard in its voice. `ufc.rs`
  `ews_pages_edit_the_cmds`, `iff_dlnk_and_intg_pages`, `the_transponder_page_and_ident`; `cmds.rs`
  `the_ews_options_and_edited_programs`.

## 10. Open

- The transponder's crypto modes 4 and 5 (§8).

[^mlu1]: Lockheed Martin, F-16 A/B MLU Production Tape M1 pilot's guide (16PR14341, 15 Nov 1998): AIFF pp. 49–55, the
    EWPI (ALR-69) fig. 7-3 p. 209: https://falcon.blu3wolf.com/Docs/MLU_M1.pdf
[^janes]: Janes, "Elbit Systems to equip Israel's F-16Is with self-protection suite", 28 January 2025:
    https://www.janes.com/defence-intelligence-insights/defence-news/defence/elbit-systems-to-equip-israels-f-16is-with-self-protection-suite
[^dcs]: Eagle Dynamics, *DCS: F-16C Viper Early Access Guide* (EN, 2026), "CMDS", a simulator manual of a Block 50 M4
    tape: https://www.digitalcombatsimulator.com/en/downloads/documentation/dcs-viper_early_access_manual_en/
