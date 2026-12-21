# F-15C/D Baz in Modern IAF: research and proposed plan

**Terms:** AUP = avionics upgrade programme; CFT = conformal fuel tank; DASH = Elbit's display and sight helmet; JFS =
jet fuel starter; MPCD = multipurpose colour display; MSIP = the US multistage improvement programme (the later F-15C
cockpit); TEWS = the F-15's threat warning display; TO = USAF technical order (flight manual); UFCD = up-front control
display; VSD = vertical situation display (the F-15A/C's radar scope). "Inferred" = our own reasoning; "open" = no
source was found.

The user, 14 December 2026: "lets sstart invesitgate how to add the F15s, at least in the F16I level. do it one by
one, start with the F15I Raam", "don't forget guides etc" and "don't forget the approval page"; 21 December 2026, with
the F-15I finished: "fix everything and move on". The Baz is the next F-15 ([f15i.md](f15i.md) l.14; plan item
[D3](../plan.md#d3-f-15c-baz-at-tel-nof)).

This page is research only. It changes no code and decides nothing. It says what Modern IAF needs to fly the Baz at
the level of the F-16I Sufa, what already exists for it, and what each missing piece costs. §9 is a proposed plan;
every row in it is a proposal. The F-15I's page [f15i.md](f15i.md) is the model: where a fact or a system is already
there, this page links to it.

## 1. What exists today

| piece | where | state |
|---|---|---|
| aircraft definition | `shared/extra/planes/f15/airframe.json` | the F-15 family's base (`original_model` only); the 1998 Baz's behaviour is the original's type-code tables (type 110) |
| unit record | `modern-iaf/data/db/units/f15c.json` | type 110, 940 rounds, chaff and flare 60 (open); `"pylons": {}`; no model, so not offered ([../plan.md](../plan.md) D3) |
| base | Tel Nof's `modern-iaf/data/airbases/llek.json` (one Baz apron spot placed by eye, no shelters) | built; `modern-iaf/data/parking.json` names four `f15c` shelter spots (S5 to S8, inferred) that `llek.json` does not define |
| flight data | the REAL row "F-15" (`crates/iaf-flight/src/data_set.rs` l.375: the F-15C, two F100-PW-220, USAF SAC chart of February 1992) | built for reborn ([../../../docs/real-aircraft.md](../../../docs/real-aircraft.md) §3) |
| 6-DoF | `crates/iaf-flight/src/sixdof/jets.rs` l.684: `"F-15I" \| "F-15"` both resolve to the Ra'am's entry | the Baz flies the F-15E's weights, CFT drag and -229s today |
| Real HUD | `crates/iaf-avionics/src/real_hud/f15.rs` (TO 1F-15A-1 HUD, LCOS, ASE, IN RNG) and `dash.rs` | built for reborn's 2D view ([../../../docs/guides/f15.md](../../../docs/guides/f15.md)) |
| radar | `real_weapons.gd` type 110: 135 km (AN/APG-63); the 1998 F-15 mode table, row 0 ([../../../docs/radar.md](../../../docs/radar.md) §1) | reborn only; no Modern IAF row of its own |
| head-down displays | [../../../docs/real-mfd.md](../../../docs/real-mfd.md) "F-15C/D Baz": the VSD, TEWS, HSI, ADI and MPCD ARMT layouts researched | research only; not drawn |
| exterior model | `crates/iaf-tools/src/f15.rs` makes `f15c.glb` from the FlightGear F-15 at setup, as F-15C 802 "Panther" of 133 Squadron | reborn only (Graphics → Models: Detailed); the CFTs and the two-seat parts are stripped ([../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6) |
| cockpit model | Zaretto's `f15c-interior-front.ac` (the US F-15C front panel) and `f15-interior-back.ac` (the F-15D rear), on disk in `assets/source/f15/` | unused; GPL-2.0-only, setup only ([f15i.md](f15i.md) §7) |
| the Ra'am's systems | `mpd.rs`, `ufc/f15.rs`, `shared/cockpit/f15/*.gd`, `ows.rs`, `raam.rs`, the Ra'am's 3D cockpit | built 2026-12-15 to 2026-12-21 ([f15i.md](f15i.md) §10) |
| missile warning | [missile-warning.md](missile-warning.md) "F-15C/D Baz" | research: RWR and MAW open |
| reborn pilot guide | [../../../docs/guides/f15.md](../../../docs/guides/f15.md) (the 1998 Baz with the realistic options) | reborn's; no Modern IAF guide |

So the Baz has its data, its HUD and its paint in reborn. Modern IAF lacks its own flight-model entry, the model it
draws, the cockpit, the head-down displays and everything end to end (§8).

## 2. The jet as the IAF flies it

### 2.1 Variants, squadrons, numbers

- **Deliveries:** the first F-15As landed at Tel Nof on 10 December 1976[^hamichlol]; 19 F-15As and 2 F-15Bs followed
  in 1977, 18 F-15Cs and 8 F-15Ds in 1981 ("Peace Marble III")[^jvl]; ex-USAF F-15A/Bs came after the 1991 Gulf War
  (the count is open)[^jvl]; nine ex-Air National Guard F-15Ds came in 2016. Four of the nine were converted first and
  the other five replace five single-seat Baz, which are retired[^twz-f15d].
- **Squadrons:** two, both at Tel Nof[^twz-cockpit][^hamichlol]:
  - 133 Squadron, "Knights of the Twin Tail" (אבירי הזנב הכפול), formed on 1 June 1976[^hamichlol].
  - 106 Squadron, "Tip of the Spear" (חוד החנית)[^twz-photos], formed as a separate squadron on 13 June
    1982[^hamichlol][^hewiki-133].
- **Which variants each flies: the sources conflict.** Hebrew Wikipedia gives 133 the F-15A/B/D[^hewiki-133];
  English Wikipedia gives 133 the F-15A/B/D in its lead and the F-15A/B/C/D in its infobox[^wp-133], and 106 the
  F-15B/C/D[^wp-106]. IDF photos of 26 October 2024 show F-15C 673 and F-15D 957 of 133 Squadron at Tel
  Nof[^c-673][^c-957].
  TWZ's 2022 photos show F-15Cs and F-15Ds of 106 Squadron[^twz-photos]. An F-15A of 133 Squadron flew strikes in
  Gaza in October 2023[^avi-2023], and an IAF cockpit photo of January 2024 shows F-15A 692[^twz-cockpit]. Inferred:
  both squadrons fly mixed fleets today.
- **Numbers:** English Wikipedia's inventory lists 66 F-15A/C and 21 F-15B/D, with the note "F-15C/D MSIP II"[^wp-iaf].
  [../../../docs/real-mfd.md](../../../docs/real-mfd.md) "F-15C/D Baz" says that all IAF airframes predate the MSIP
  cut-in (TO 1F-15A-1). These two claims conflict. The count is open: it has no dated source.

### 2.2 The upgrades

- **Baz 2000 ("Improved Baz", בז משופר, בזמ"ש):** 1995 to 2005, by the IAF's Unit 22 with the defence industries; the
  cockpit and radar displays, a new fire-control computer and GPS navigation; the first jet rolled out on 30 November
  1998, the last on 28 November 2005[^hamichlol][^hewiki-133]. TWZ, after Janes 2003: Elbit was the partner, "three
  new multifunction displays provided by Elbit Systems"; the two-seaters were upgraded first[^twz-cockpit].
- **What the upgraded jet has** (TWZ, 2017, on the converted F-15Ds; "front and aft" on the B/D)[^twz-f15d]:
  multifunction displays, a radar "upgraded to fire the AIM-120", the Python 4 with the DASH helmet, a new HOTAS,
  "enhanced data-links", a new EW suite, mission computers, GPS-embedded navigation, better cooling and full rewiring.
  The D models also carry a satellite communications dome on the spine[^twz-photos][^twz-f15d].
- **Today's cockpit:** an IAF photo published on X around 10 January 2024 shows F-15A 692's front cockpit[^twz-cockpit]:
  - a large portrait colour display in a new centre console;
  - an Astronautics UFCD in place of the old up-front panel: a 5.7 in colour LCD with 20 "software selectable
    switches" and a keypad;
  - the old radar scope with its sunshade still on the left.

  TWZ adds that two more displays may be out of the frame (unconfirmed). The photo's licence is not stated. It is a
  reference only. Whether every Baz has this cockpit is open.
- **Life extension (2009):** "the first-ever comprehensive upgrade" of the F-15C/Ds was being finalised: structure,
  wiring, hydraulics, air conditioning, "new avionics and displays", health monitoring, at least ten more
  years[^fg-2009]. Whether it was carried out as described is open.
- **Radar: open.** The Baz flew with the APG-63 (reborn's row). The sources say different things:
  - TWZ 2017: "upgraded to fire the AIM-120"[^twz-f15d];
  - The Aviationist 2023: "the Baz 2000 configuration with multifunction displays, AESA radar"[^avi-2023];
  - TWZ 2017 discusses an AESA only as a possibility[^twz-f15d];
  - Hebrew Wikipedia names only the radar's displays[^hewiki-133].

  No primary source names a new radar. Inferred: an upgraded APG-63 that guides the AIM-120. The AESA claim stays
  quoted and unused.
- **Engines: open.** The US F-15A/B and the early F-15C/D were built with the F100-PW-100; reborn's F-15C row uses
  the 1992 chart's -220 ([../../../docs/real-aircraft.md](../../../docs/real-aircraft.md) §3). No source was found for
  the Baz's engine today (searched 21 December 2026).
- **CFTs:** "the Israeli F-15A-to-D fighters retain their conformal fuel tanks"[^twz-cockpit], and missiles, AIM-7s
  among them, and ECM pods hang on them[^twz-photos][^twz-b52].

### 2.3 Weapons seen or sourced

| store | source | Modern IAF record |
|---|---|---|
| Python 4 (with DASH) | TWZ 2017, 2024[^twz-f15d][^twz-cockpit] | none (reborn's 1998 Python 4 exists) |
| Python 5 | Tel Nof's F-15 squadrons were tasked to intercept with Python 4 and 5 in April 2024 (second-hand)[^mako-telnof]; TWZ 2022 cannot tell a Python 4 from a 5[^twz-photos] | `python-5` |
| AIM-120 | on the CFT stations[^twz-photos] | `aim-120` |
| AIM-7 | on the CFT stations, 2021 and 2022[^twz-b52][^twz-photos] | `aim-7m` (variant open, as the Ra'am's: [f15i.md](f15i.md) §5.1) |
| GBU-31 JDAM | from 2008/9 ([hebrew-store-names.md](hebrew-store-names.md) "ברד כבד"); three on the centreline and wing stations in October 2023, "external fuel tanks are not being used"[^avi-2023]; three on one jet in 2022[^twz-photos] | `gbu-31`, `gbu-31v3` |
| SPICE 2000 | "a pair of 2,000-pound Rafael SPICE" under the wings, 2022[^twz-photos] | `spice-2000` |
| Litening pod | the IDF's 2009 report on JDAM, SPICE and Litening for the Baz and Ra'am ([hebrew-store-names.md](hebrew-store-names.md), footnote `bamahane-2009`) | `litening` |
| Elta EL/L-8222 ECM pod | on the CFTs[^twz-photos]; with the JDAMs in 2023[^avi-2023] | none |
| Popeye | the upgraded Baz can carry and launch it (Hebrew encyclopedia, no source given)[^hamichlol] | none: open |
| M61A1 | 940 rounds (`f15c.json`) | `20mm` |
| Derby, GBU-39, AIM-9X | no Baz source found | not offered |

The station chart is TO 1F-15A-1's (wing stations 2 and 8 with their missile rails, the centreline 5, the four
fuselage missile stations, and the CFT stations; open until read: the TO is not on disk, §7).

### 2.4 Paint and markings

Reborn's model already wears F-15C 802 "Panther" of 133 Squadron: the Baz's bluish grey, 133's black fin-tip band
with its emblem, the name and four kill marks, and upper-wing roundels (partly inferred). It is drawn from four CC BY
4.0 photos of 2017 ([../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6.2). 106 Squadron wears
twin red stripes and its badge on the inner faces of the fins. A bird-of-prey motif runs across the fleet, and kill
roundels sit on the forward fuselage (979 three, 802 four, 832 a half)[^twz-photos].

### 2.5 Current role

- Air-to-air and air-to-ground both[^twz-ia]. Gaza 2023: GBU-31 strikes[^avi-2023].
- Iran, 26 October 2024: 133 Squadron's F-15C 673 and F-15D 957 before the strikes[^c-673][^c-957].
- The 2026 war: from Tel Nof, "an F-15" flew three or four sorties a day, 1,500 km from home, with air refuelling
  ([../campaign-plan.md](../campaign-plan.md) §3, its footnote `n12-telnof`). Tel Nof's fighter squadrons are the two
  Baz squadrons, so these are Baz sorties (inferred).
- Retirement is open. Israel signed for 25 F-15IAs on 7 November 2024, with an option for 25 more from 2031[^jvl].
  TWZ says it "seems reasonable to assume" they replace part of the Baz fleet[^twz-ia]; The Aviationist calls the
  future fleet's make-up unclear (second-hand)[^avi-ia].

## 3. Cockpit

### 3.1 Two cockpits, two costs

The Baz's cockpit can be built in one of two eras. The choice decides most of the reuse column of §5 and §9. It is
the user's to make; this page only sets out both.

| | A: the US F-15C cockpit (pre-MSIP, as delivered) | B: today's Baz 2000 cockpit |
|---|---|---|
| sources | TO 1F-15A-1 (public domain mark, §7), with its instrument-panel foldout; Zaretto's F-15C front panel; public domain and CC photos (§3.2) | one IAF photo (2024, no stated licence), Janes 2003 via TWZ (three Elbit MFDs), Astronautics' UFCD brochure[^twz-cockpit] |
| displays | VSD (radar), TEWS, ADI, HSI, armament panel; layouts in [../../../docs/real-mfd.md](../../../docs/real-mfd.md) from two simulator manuals[^bms][^dcs] | a portrait colour MFD, the old VSD, a UFCD; formats not public (every one inferred) |
| model | Zaretto's `f15c-interior-front.ac` made by setup (GPL-2.0-only, as the Ra'am's tub) with our animation names | ours in Blender after the photo, as the Ra'am's panel |
| HUD | `real_hud/f15.rs` as is | `real_hud/f15.rs` (no source names a new HUD on the Baz) |
| reuse of the Ra'am's | the 3D cockpit machinery (it already animates the F-16s' mechanical instruments); the Ra'am's `tews.gd`, `aa_rdr.gd`, `armt.gd` adapted to the round TEWS CRT, the VSD and the armament panel; the ADI and HSI as moving instruments, not `adi.gd` / `hsi.gd` pages (inferred) | `mpd.rs`'s frame and `ufc/f15.rs` adapted, the formats redrawn |
| matches the 2026 jet | no: a 1980s panel with 2026 weapons (AIM-120, JDAM) on it | yes, where the photo shows it; the rest inferred |
| size | M | L |

### 3.2 Reference photos (not downloaded)

| photo | licence | size | shows |
|---|---|---|---|
| "F-15 Eagle Cockpit.jpg", Holloman AFB, 1 May 1980[^c-f15a] | public domain (USAF) | 2,820 × 1,900, 2.05 MB | an F-15A's instrument panel close up |
| "F-15C Eagle cockpit.jpg", 493rd FS, 9 November 2004[^c-f15c] | public domain (USAF) | 1,312 × 2,000, 893 KB | a pilot strapping into an F-15C |
| "F-15C Eagle kokpit.jpg", Slovak air show, 29 August 2015[^c-f15c-sk] | CC BY-SA 4.0 | 4,608 × 3,456, 3.18 MB | an F-15C's cockpit at a show |
| "F-15D Eagle Cockpit.jpg", Kadena, 24 June 1982[^c-f15d] | public domain (USAF) | 2,870 × 1,910, 1.58 MB | an F-15D's cockpit (seat not stated) |
| IDF, F-15C 673 and F-15D 957 of 133 Squadron, 26 October 2024[^c-673][^c-957] | CC BY-SA 3.0 | 1,920 × 1,080, 352 KB and 319 KB | the jets' noses, markings and kill marks |
| IAF, F-15A 692's cockpit, January 2024 (via TWZ)[^twz-cockpit] | not stated: reference only | — | the Baz 2000 cockpit (§2.2) |

No free photo of an upgraded Baz cockpit was found (Commons categories "F-15A Baz", "F-15C Baz", "F-15D Baz" and
"Cockpit of Boeing F-15 Eagle", 21 December 2026). An F-15C is one seat, so the Ra'am's back-seat questions
([f15i.md](f15i.md) §3.3) do not arise. An F-15D is flown from the front, and its rear seat is a later option (§9).

## 4. Flight model

- **Figures:** reborn's F-15C row (SAC 1992: 13,455 lb internal fuel, 180°/s roll, 130 kt stall, the -220) is the
  public set ([../../../docs/real-aircraft.md](../../../docs/real-aircraft.md) §3). The Ra'am's 6-DoF entry
  ([../flight-model.md](../flight-model.md) §9.24) carries the F-15's aerodynamics fitted to TO 1F-15E-1's appendix A.
- **Proposed:** the Baz gets its own 6-DoF entry. It keeps the Ra'am's aerodynamic tables (the same wing and the same
  tails; inferred) and takes the F-15C's weights and the -220's thrust. It adds the two CFTs' drag, which the Ra'am's
  entry already holds (drag number 20.1, TO 1F-15E-1 fig. A1-1; the Baz's CFTs are an earlier model, so this is
  inferred). It drops the Ra'am's OWS, which the F-15C does not have (open: TO 1F-15A-1 not yet read for it). This
  is a data difference.
- **To read:** TO 1F-15A-1's appendix (performance charts) for the F-15C with CFTs. Its parts are listed in §7.

## 5. Avionics at F-16I level

Reuse levels as [f15i.md](f15i.md) §4: **data** = a shared module with the Baz's rows; **adapted** = shared logic
under a new drawing; **new** = new logic. Where the two cockpits of §3.1 differ, the row gives both.

| F-16I rows | the Baz's counterpart | reuse | source |
|---|---|---|---|
| R1–R9 A-A radar | the APG-63 (upgraded, §2.2): RWS, TWS, STT, the F-15C's auto-acquisition modes | data: a `radar.rs` row (135 km from reborn), the Ra'am's real FCR controls; A: the VSD format of real-mfd.md (adapted); B: the Ra'am's `aa_rdr.gd` on the VSD (adapted) | [../../../docs/real-mfd.md](../../../docs/real-mfd.md) "VSD" |
| R10–R14 A-G radar | open: whether the Baz maps; its bombs are JDAM / SPICE (GPS) | not started until a source is found | open |
| R15, B4 AIFF | the VSD's IFF symbols (TO 1F-15A-1) | data | real-mfd.md "VSD" |
| M1 MFD frame | A: none (dedicated displays); B: Elbit MFDs, 20-switch UFCD | A: none; B: adapted `mpd.rs` | §3.1 |
| M2–M9 formats | A: VSD, TEWS, ADI, HSI, ARMT panel; B: open | A: adapted, the Ra'am's `aa_rdr.gd`, `tews.gd`, `armt.gd` redrawn after real-mfd.md, the ADI and HSI as animated instruments; B: adapted, the Ra'am's formats, inferred | §3.1 |
| H1–H4 HUD | the F-15A/C HUD | data: `real_hud/f15.rs` fitted to a 3D combiner, as the Ra'am's | [../../../docs/real-hud.md](../../../docs/real-hud.md) "F-15A/C" |
| H5 helmet | DASH[^twz-f15d] | data: `dash.rs` | §2.2 |
| H9 goggles | open | data if sourced | open |
| N2 steerpoints, keypad | A: the navigation control panel; B: the UFCD | A: new panel on `ufc.rs`'s state; B: adapted `ufc/f15.rs` | §3.1 |
| N1, N3, N4, N6 INS / GPS, TACAN, ILS, radios | GPS-embedded navigation[^twz-f15d][^hamichlol] | data | §2.2 |
| N5 data link | "enhanced data-links"[^twz-f15d] | data (`datalink.rs`); which link is open | §2.2 |
| N7 HOTAS | the F-15C grips; a new HOTAS in the upgrade[^twz-f15d] | adapted: the Ra'am's records under the F-15C's names | TO 1F-15A-1 |
| E1 RWR | open in IAF service ([missile-warning.md](missile-warning.md) "F-15C/D Baz"); "a new EW suite"[^twz-f15d] | adapted: the Ra'am's `tews.gd` | missile-warning.md |
| E2 MAW | open | none until sourced | missile-warning.md |
| E3 jammer | the EL/L-8222 pod on a CFT[^twz-photos] | data: a pod record with `jammer` | §2.3 |
| E4 chaff, flares | counts open (`f15c.json`) | data | open |
| S1–S8 release, CCIP | the F-15C's A-G modes (TO 1F-15A-1) | data: `release.rs`, `delivery.rs` | TO 1F-15A-1 |
| S9, S10 GPS bombs, SPICE | GBU-31, SPICE 2000 | data | §2.3 |
| S11 TGP | Litening (2009) | data: the Litening record; on the Baz, its station is open | §2.3 |
| S12 gun | M61A1, 940 rounds | data | `f15c.json` |
| W1–W4 missiles | Python 4 / 5, AIM-7, AIM-120 | data, plus a Python 4 record | §2.3 |
| Betty | the F-15's smaller voice set (reborn, [../../../docs/deviations.md](../../../docs/deviations.md)) | data | — |

In short: on the data side the Baz is the Ra'am with its own rows, a lighter jet, the -220 and one seat. The cost is
in the cockpit era (§3.1). Era A reuses reborn's research, Zaretto's panel and the Ra'am's display scripts. Era B
reuses the Ra'am's display frame and UFC with inferred formats.

## 6. Exterior model

- **Reuse:** `crates/iaf-tools/src/f15.rs` already makes the F-15C from the FlightGear F-15 at setup in 802's markings
  (GPL-2.0-only, never in the repo; [../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6). The
  Ra'am's path (`raam.rs`, `tools/f15i/raam.py`) adds the CFTs, our paint, the hangar still, the front drawing and the
  Arming art, all made by setup. The user decided "FlightGear F-15 at setup" for the Ra'am on 16 December 2026
  ([f15i.md](f15i.md) §6).
- **Differences:** keep the CFTs that `f15.rs` strips (§2.2); the F-15C gear as it comes (the Baz has no F-15E gear);
  the satcom dome on the F-15D only; the EL/L-8222 pod as a new store model.
- **Paint:** 802 as in reborn, or a jet of the war years (673 of 133 Squadron, or a 106 Squadron jet with its red
  fin stripes). Each has free photos (§2.4, §3.2).

## 7. Manuals, guides, sounds

- **Flight manual source:** TO 1F-15A-1, *F-15A/B/C/D*, on the Internet Archive in two copies:
  - "F-15A/B/C/D Block 7 and up", 15 January 1984, change 5 of 1 March 1986: a 43.4 MB PDF and a 0.78 MB text
    layer[^to-a1-b7];
  - 15 January 1984: a 347 MB scan, a 35.8 MB PDF with a text layer, and a 0.80 MB text layer[^to-a1].

  The uploader marks both public domain. The cover still carries the US distribution statement ("Distribution is
  limited to US Government agencies"). Neither is on disk. No later TO 1F-15C-1 was found. Reborn's docs already cite
  the 1984 copy ([../../../docs/real-hud.md](../../../docs/real-hud.md)).
- **Manual:** a flight manual for the Baz in TO 1F-15A-1's order, built as the Ra'am's ([../manuals.md](../manuals.md)).
  Its outline is agreed with the user first.
- **Pilot guide:** planned with the user before any is written (CLAUDE.md "Modern IAF rules"). Reborn's
  [../../../docs/guides/f15.md](../../../docs/guides/f15.md) is the 1998 game's guide and stays.
- **Sounds:** two F100s. The sim's engine and afterburner clips and the JFS whine apply (inferred, as the Ra'am's
  [f15i.md](f15i.md) §8). No WSO voice is needed: the F-15C is one seat.

## 8. End to end: what the Ra'am has, and the Baz's row

| piece | the Ra'am's (built) | the Baz today |
|---|---|---|
| definition and sim override | `shared/extra/planes/f15i/airframe.json`, `modern-iaf/data/planes/f15i.json` | `f15` base only; no sim override |
| unit record with stores | `f15i.json` (stations, racks, real load) | `f15c.json`, no pylons |
| exterior, tail numbers | `raam.rs`, `f15i.tail.json` | reborn's `f15.rs` (no CFTs, one tail number) |
| 3D cockpit | `shared/extra/models/cockpit3d/f15i.glb`, `modern-iaf/data/planes/f15i/cockpit/` | none |
| switches, checklist, card | `modern-iaf/data/checklists/f15i.json` | none |
| hangar still, front drawing, Arming art | made by setup | none |
| course, calls, notebook | the course's `f15i` jet, 13 lessons | none |
| parking | four Hatzerim spots | one apron spot in `llek.json`; four shelter spots S5 to S8 in `parking.json` that `llek.json` (no shelters) does not define |
| campaign | 69 Squadron's strike and hunt four-ships | none: the Tel Nof F-15 sorties of §2.5 have no flight |
| keys, controls doc, strings, terms | the F-15 HOTAS and UFC records | the F-15C's names (§5 N7) |
| manual, guide | `modern-iaf/manuals/text/en/f15i/` | none |
| tests | `test_sim_raam.gd` and the course's | none |
| pages | Approvals and showcase pictures | none |

## 9. Proposed plan

Every row is proposed: none is decided. The order is the Ra'am's: flyable first, then the Sufa's equal. Each phase
ends playable and testable. Each one updates [../status.md](../status.md), the controls doc and this page. Each
visible phase (2, 3, 4 drawings, the front end) waits on its own branch with before / after pictures on the Approvals
page until the user says yes. A model or cockpit look is matched to its reference photo from the same camera.

| phase | scope (proposed) | reuse level | size |
|---|---|---|---|
| 1 Flight model and airframe | the Baz's 6-DoF entry (§4) in place of the Ra'am's for "F-15"; a sim override in `modern-iaf/data/planes/` (`f15c`); the definition's fields (Jet list name, model, HUD `f15`, radar, gun) | data difference | S |
| 2 Exterior | the F-15C from `f15.rs` with the CFTs kept, our paint by `raam.rs`'s path (§6), tail numbers, LODs, hangar still, front drawing, Arming art; Tel Nof parking spots | data difference over the Ra'am's pipeline | M |
| 3 Cockpit | era A or B (§3.1): A from Zaretto's front panel and TO 1F-15A-1's foldout; B ours after the 2024 photo; every control clickable or keyed; the HUD on its glass; the Jet list card leaves `SOON` | A: reuse of Zaretto plus the 3D cockpit machinery; B: new model, reused machinery | A: M; B: L |
| 4a Displays | A: VSD, TEWS, armament panel from the Ra'am's scripts redrawn after real-mfd.md, ADI and HSI animated; B: the Ra'am's `mpd.rs` frame and formats on the Elbit displays, inferred | adapted | M |
| 4b HUD, helmet, up-front | `real_hud/f15.rs` on the 3D glass, DASH; A: the navigation panel; B: the UFCD over `ufc/f15.rs` | data / adapted | S–M |
| 4c Radar, AIFF, data link | the APG-63 row; the VSD's IFF; the data link | data | M |
| 4d EW | TEWS over `ews.rs`, the EL/L-8222 pod's jammer, chaff and flares; no MAW until sourced | data / adapted | S |
| 4e Navigation, Betty | INS / GPS, TACAN, ILS; the F-15's voice set | data | S |
| 5 Weapons and stores | the stations by TO 1F-15A-1, the CFT missile stations, a Python 4 and an EL/L-8222 record, the real loads of §2.3, the one-load rule on the loadout screen, presets and mission defaults | data | M |
| 6 Training | the checklist and card from TO 1F-15A-1 (JFS start as the Ra'am's), the course's `f15c` jet at Tel Nof, its lessons and notebook pages | data difference over the course machinery | M |
| 7 Manuals and guides | the Baz's flight manual after its outline is agreed; pilot guides only as planned with the user | the manuals' build | L |
| 8 Missions, campaign, front end | Tel Nof's Scramble start, 133 / 106 Squadron flights in the campaign (§2.5), strings and terms, credits, the showcase and Approvals pictures | the campaign planner | M |
| later | the F-15D (two seats, the satcom dome; flown from the front); the F-15A/B | data difference | M |

[^hamichlol]: Hamichlol (Hebrew encyclopedia), "מקדונל דאגלס F-15 איגל" (the Baz's squadrons, Baz 2000 dates and
    contents, the first deliveries; the first 100,000 characters read), read 21 December 2026:
    https://www.hamichlol.org.il/מקדונל_דאגלס_F-15_איגל
[^hewiki-133]: Hebrew Wikipedia, "טייסת 133" ("כיום מפעילה הטייסת מטוסי F-15A/B/D איגל"; Baz 2000, 1995–2005),
    read 21 December 2026: https://he.wikipedia.org/wiki/טייסת_133
[^wp-133]: Wikipedia, "133 Squadron (Israel)", read 21 December 2026: https://en.wikipedia.org/wiki/133_Squadron_(Israel)
[^wp-106]: Wikipedia, "106 Squadron (Israel)" (F-15B/C/D, Tel Nof), read 21 December 2026:
    https://en.wikipedia.org/wiki/106_Squadron_(Israel)
[^wp-iaf]: Wikipedia, "Israeli Air Force", aircraft inventory (F-15A/C 66, F-15B/D 21, "F-15C/D MSIP II"; no date),
    read 21 December 2026: https://en.wikipedia.org/wiki/Israeli_Air_Force
[^jvl]: Jewish Virtual Library, "IAF Aircraft Inventory: McDonnell Douglas F-15 Eagle" (the 1977 and 1981 batches,
    the F-15IA deal of 7 November 2024), read 21 December 2026:
    https://www.jewishvirtuallibrary.org/mcdonnell-douglas-f-15-eagle
[^twz-f15d]: T. Rogoway, The War Zone, "Israel Is Treating America's Throwaway F-15D Eagles As New Found Treasure",
    19 December 2017: https://www.twz.com/17102/israel-is-treating-americas-throw-away-f-15d-eagles-as-new-found-treasure
[^twz-cockpit]: T. Newdick, The War Zone, "F-15A 'Baz' upgraded cockpit seen in rare Israeli Air Force photo", 11
    January 2024: https://www.twz.com/f-15a-baz-upgraded-cockpit-seen-in-rare-israeli-air-force-photo
[^twz-photos]: The War Zone, "These Are The Best Photos Of Israeli F-15 Baz Eagles We've Ever Seen", 4 November 2022
    (photos by Amit Agronov, licence not stated):
    https://www.twz.com/these-are-the-best-photos-of-israeli-f-15-baz-eagles-weve-ever-seen
[^twz-b52]: The War Zone, "Israeli F-15s Were Armed With Old Missiles During B-52 Escort", 8 March 2021:
    https://www.twz.com/39648/israeli-f-15s-were-armed-with-old-missiles-during-b-52-escort
[^twz-ia]: The War Zone, "Israel rearming its Eagle force with new F-15IA" (date not read), read 21 December 2026:
    https://www.twz.com/air/israel-rearming-its-eagle-force-with-new-f-15ia
[^avi-2023]: S. D'Urso, The Aviationist, "IAF aircraft in the war with Hamas", 12 October 2023 (the Baz 2000 sentence;
    the typical load; 133 Squadron's F-15A in a quoted post):
    https://theaviationist.com/2023/10/12/iaf-aircraft-war-with-hamas/
[^avi-ia]: The Aviationist, "Israel Signs Contract for 25 F-15IA Aircraft", 1 January 2026, second-hand from a search
    engine's quote: https://theaviationist.com/2026/01/01/israel-25-f-15ia-deal/
[^fg-2009]: A. Egozi, Flight International, "Israel looks to F-15C/D upgrade", 15 October 2009:
    https://www.flightglobal.com/israel-looks-to-f-15c/d-upgrade/89552.article
[^mako-telnof]: N12 (mako), on Tel Nof's F-15 squadrons on the night of 13–14 April 2024, second-hand from a search
    engine's quote ([../campaign-plan.md](../campaign-plan.md)):
    https://www.mako.co.il/pzm-soldiers/Article-d7a825f848b4191026.htm
[^c-673]: IDF Spokesperson's Unit, "2024-10-26 Israeli strikes on Iran, F-15C -673 before the attack.jpg", CC BY-SA
    3.0: https://commons.wikimedia.org/wiki/File:2024-10-26_Israeli_strikes_on_Iran,_F-15C_-673_before_the_attack.jpg
[^c-957]: IDF Spokesperson's Unit, "2024-10-26 Israeli strikes on Iran, F-15D -957 before the attack.jpg", CC BY-SA
    3.0: https://commons.wikimedia.org/wiki/File:2024-10-26_Israeli_strikes_on_Iran,_F-15D_-957_before_the_attack.jpg
[^c-f15a]: Holloman AFB, "F-15 Eagle Cockpit.jpg" (DF-ST-82-05603), public domain:
    https://commons.wikimedia.org/wiki/File:F-15_Eagle_Cockpit.jpg
[^c-f15c]: SSgt J. Williams, USAF, "F-15C Eagle cockpit.jpg", public domain:
    https://commons.wikimedia.org/wiki/File:F-15C_Eagle_cockpit.jpg
[^c-f15c-sk]: Andrej-airliner, "F-15C Eagle kokpit.jpg", CC BY-SA 4.0:
    https://commons.wikimedia.org/wiki/File:F-15C_Eagle_kokpit.jpg
[^c-f15d]: T. J. Koniares, USAF, "F-15D Eagle Cockpit.jpg", public domain:
    https://commons.wikimedia.org/wiki/File:F-15D_Eagle_Cockpit.jpg
[^bms]: Falcon BMS, *TO 1F-15C-34-1-1 BMS* (Change 4.37.6), a simulator manual, 3.7 MB PDF:
    https://cdn.falcon-bms.com/docs/4.37/TO%201F-15C-34-1-1%20BMS.pdf
[^dcs]: Eagle Dynamics / Belsimtek, *DCS F-15C Flight Manual* (2014), a simulator manual, 12.4 MB PDF:
    https://www.digitalcombatsimulator.com/upload/iblock/1ad/F-15C%20DCS%20Flaming%20Cliffs%20Flight%20Manual%20EN.pdf
[^to-a1-b7]: USAF, TO 1F-15A-1, *F-15A/B/C/D Aircraft, Block 7 and up*, 15 January 1984, change 5 of 1 March 1986,
    Internet Archive (public domain mark by the uploader; "F-15A Flight Manual.pdf" 43,426,566 bytes):
    https://archive.org/details/f-15-a-b-c-d-block7-flight-manual
[^to-a1]: USAF, TO 1F-15A-1, 15 January 1984, Internet Archive (public domain mark by the uploader; "F15 Manual.pdf"
    346,737,081 bytes, "F15 Manual_text.pdf" 35,814,975 bytes): https://archive.org/details/f-15-manual
