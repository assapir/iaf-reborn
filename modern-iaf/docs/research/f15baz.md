# F-15C/D Baz in Modern IAF: research and proposed plan

**Terms:** AUP = avionics upgrade programme; CFT = conformal fuel tank; DASH = Elbit's display and sight helmet; JFS =
jet fuel starter; MPCD = multipurpose colour display; MSIP = the US multistage improvement programme (the later F-15C
cockpit); TEWS = the F-15's threat warning display; TO = USAF technical order (flight manual); UFCD = up-front control
display; VSD = vertical situation display (the F-15A/C's radar scope). "Read" = we opened the page or looked at the
picture; "second-hand" = a search engine's quote, or a page that repeats another; "inferred" = our own reasoning;
"open" = no source was found.

The user, 14 December 2026: "lets sstart invesitgate how to add the F15s, at least in the F16I level. do it one by
one, start with the F15I Raam", "don't forget guides etc" and "don't forget the approval page"; 21 December 2026, with
the F-15I finished: "fix everything and move on". The Baz is the next F-15 ([f15i.md](f15i.md) l.14; plan item
[D3](../plan.md#d3-f-15c-baz-at-tel-nof)).

This page says what Modern IAF needs to fly the Baz at the level of the F-16I Sufa and how the jet is built. §8 lists
every piece and where the jet can be flown; §9 holds the phases. §10 holds the flight manual's facts for the other phases. The F-15I's page [f15i.md](f15i.md) is the model: where a fact or a system is already
there, this page links to it.

## 1. What exists today

| piece | where | state |
|---|---|---|
| aircraft definition | `shared/extra/planes/f15c/airframe.json`, `modern-iaf/data/planes/f15c.json` | Modern IAF's Baz over the family's base `f15` (`original_model` only); the 1998 Baz's behaviour is the original's type-code tables (type 110) |
| unit record | `modern-iaf/data/db/units/f15c.json` | type 110, 940 rounds, chaff and flare 60 (inferred: no source gives a count); stations, loads and ready loads (§2.3) |
| base | Tel Nof's `modern-iaf/data/airbases/llek.json`, its furniture `modern-iaf/data/furniture/llek.json` (13 shelters) and `modern-iaf/data/parking.json` | built; the Baz starts in the shelters S5 to S8 (inferred) |
| flight data | the REAL row "F-15" (`crates/iaf-flight/src/data_set.rs` l.375: the F-15C, two F100-PW-220, USAF SAC chart of February 1992) | built for reborn ([../../../docs/real-aircraft.md](../../../docs/real-aircraft.md) §3) |
| 6-DoF | `crates/iaf-flight/src/sixdof/jets.rs` `baz()` | its own entry for the type "F-15C" ([../flight-model.md](../flight-model.md) §9.27); an AI-flown Baz still flies the Ra'am's entry ("F-15") unless the player flies the Baz |
| Real HUD | `crates/iaf-avionics/src/real_hud/f15.rs` (TO 1F-15A-1 HUD, LCOS, ASE, IN RNG) and `dash.rs` | built for reborn's 2D view ([../../../docs/guides/f15.md](../../../docs/guides/f15.md)) |
| radar | `real_weapons.gd` type 110: 135 km (AN/APG-63); the 1998 F-15 mode table, row 0 ([../../../docs/radar.md](../../../docs/radar.md) §1) | both games; Modern IAF adds the real radar's controls (§11.1) |
| displays and avionics | `displays` and the other keys of `modern-iaf/data/planes/f15c.json` over the Ra'am's frame; [../../../docs/real-mfd.md](../../../docs/real-mfd.md) "F-15C/D Baz" for the layouts | built for Modern IAF (§11) |
| Modern IAF's exterior model | setup's `f15c.glb` in our paint (§6) | built; the AI's jets wear it |
| reborn's exterior model | `crates/iaf-tools/src/f15.rs` makes `f15c.glb` from the FlightGear F-15 at setup, as F-15C 802 "Panther" of 133 Squadron | reborn only (Graphics → Models: Detailed); the CFTs and the two-seat parts are stripped ([../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6) |
| cockpit model | Zaretto's `f15c-interior-front.ac` (the US F-15C front panel) and `f15-interior-back.ac` (the F-15D rear), on disk in `assets/source/f15/` | unused; GPL-2.0-only, setup only ([f15i.md](f15i.md) §7) |
| the Ra'am's systems | `mpd.rs`, `ufc/f15.rs`, `shared/cockpit/f15/*.gd`, `ows.rs`, `raam.rs`, the Ra'am's 3D cockpit | built 2026-12-15 to 2026-12-21 ([f15i.md](f15i.md) §10) |
| missile warning | [missile-warning.md](missile-warning.md) "F-15C/D Baz" | research: RWR and MAW open |
| reborn pilot guide | [../../../docs/guides/f15.md](../../../docs/guides/f15.md) (the 1998 Baz with the realistic options) | reborn's; Modern IAF has the flight manual (§7) |

So the Baz has its data, its HUD and its paint in reborn, and its flight model, definition, model, cockpit (§3.3) and
displays (§11), missions and campaign flights (§8.1) in Modern IAF. The Hangar offers it (§8.2).

## 2. The jet as the IAF flies it

### 2.1 Variants, squadrons, numbers

- **Deliveries:** the first F-15As landed at Tel Nof on 10 December 1976[^hamichlol]; 19 F-15As and 2 F-15Bs followed
  in 1977, 18 F-15Cs and 8 F-15Ds in 1981 ("Peace Marble III")[^jvl]; ex-USAF F-15A/Bs came after the 1991 Gulf War
  (the count is open)[^jvl]; nine ex-Air National Guard F-15Ds came in 2016. Four of the nine were converted first and
  the other five replace five single-seat Baz, which are retired[^twz-f15d]. The sources differ on when the first was
  converted (§2.2).
- **Squadrons:** two, both at Tel Nof[^twz-cockpit][^hamichlol]:
  - 133 Squadron, "Knights of the Twin Tail" (אבירי הזנב הכפול), formed on 1 June 1976[^hamichlol].
  - 106 Squadron, "Tip of the Spear" (חוד החנית)[^twz-photos], formed as a separate squadron on 13 June
    1982[^hamichlol][^hewiki-133].
- **Which variants each flies: the sources conflict.** Hebrew Wikipedia gives 133 the F-15A/B/D[^hewiki-133];
  English Wikipedia gives 133 the F-15A/B/D in its lead and the F-15A/B/C/D in its infobox[^wp-133], and 106 the
  F-15B/C/D[^wp-106]. IDF photos of 26 October 2024 show F-15A 673 and F-15D 957 of 133 Squadron at Tel
  Nof[^c-673][^c-957]; the first photo's caption calls 673 an F-15C, the list of the fleet an F-15A[^dor].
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
- **Today's cockpit:** an IAF photo published on X around 10 January 2024 shows F-15A 692's front cockpit from the
  side[^twz-cockpit]. An Astronautics up-front control display (UFCD) stands in the middle, in place of the old radio
  and HUD panels: a portrait colour LCD with keys round it and a keypad[^ufcd]. The old radar scope with its sunshade
  is still left of it. TWZ describes a large portrait display and a UFCD; the photo shows one unit, the UFCD. The
  lower panel is out of the picture. Its newest source is a book's photos of about 2005. §3.3 lists the cockpit panel
  by panel. The photo's licence is not stated: it is a reference only. Whether every Baz has this cockpit is open.
- **"Three new multifunction displays"** (Janes 2003): one in the front cockpit and two in the rear one, as the
  book's photos of a two-seater show them[^isradecal] (the count is inferred from the photos).
- **"Baz 2025" (בז 2025):** the IAF magazine names the project so in February 2011 (second-hand)[^iaf-mag].
  - February 2011: the same article lists digital communications and a renewal of blind-landing and guidance aids;
    these may be the Barak's (second-hand)[^iaf-mag].
  - That the two 2009 reports below are about this upgrade is inferred.
  - July 2009: about NIS 400 million for a longer life and better technology in the Baz and the Barak; new computers
    and displays, "like a new cockpit". The display details it gives are the Barak's (read)[^globes-2009].
  - October 2009: "the first-ever comprehensive upgrade" of the F-15C/Ds was being finalised: structure, wiring,
    hydraulics, air conditioning, "new avionics and displays", health monitoring, at least ten more years[^fg-2009].
  - 106 Squadron's page: the jet "is undergoing another upgrade" to serve until 2025, mainly maintenance and
    structure, with better avionics and easier operation "with the installation of an upper control display" (צג
    שליטה עליון) (second-hand)[^iaf-106]. The Internet Archive lists a copy of the page from 10 November 2010; the
    copy is unopened, so whether that text has the display sentence is open.
  - An article of about 2018 to 2020: new wiring and electrics and a stronger airframe (second-hand)[^km-enduring].
  - **Open:** when it ended, which jets got it and how many. Modern IAF takes jet 802 as upgraded (inferred).
  - Other names: "Baz 2030" is found only as "at least until 2030", a service date; "Baz 2020" is not found for the
    Baz.
- **Until 2040:** from about 2016, a further project to fly the Baz until 2040, with money for maintenance, avionics
  and weapons; the same article dates JDAM's integration to 2007, and §2.3 has 2008/9 from another source
  (second-hand)[^iaf-2018]. About 2021: about 60 years of service, a "second life extension"
  (second-hand)[^calcalist].
- **Toward the Ra'am** (read): 106 Squadron's commander says the newest version "really approaches the Ra'am", with
  many Israeli systems (February 2018)[^id-106]. A jet at Unit 22 is the prototype of a project that renews all
  systems, "almost a Ra'am" (about 2020)[^id-unit22]. Which programme either belongs to is open.
- **The ex-US F-15Ds:** over 600 changes each and all wiring new, about two years a jet; the first was finished after
  7 October 2023, the second before June 2025 and the third was in work (read)[^maariv-2025]. This differs from TWZ's
  count of 2017 (§2.1).
- **Which programme fitted the UFCD:**

  | date | what | how sure |
  |---|---|---|
  | about 2005 | the improved Baz still has the radio panel where the UFCD stands (§3.3)[^isradecal] | read; date inferred |
  | by January 2012 | new mechanical instruments for the Israeli F-15s, which fits the round gauges that stay[^ast-inst] | read |
  | 2012 to 6 January 2020 | no F-15 UFCD in the maker's display list, a page that hardly changed[^ast-old] | read; weak |
  | December 2017 | TWZ lists "new cockpit display interfaces" among possible future upgrades[^twz-f15d] | read |
  | 29 May 2019 | the maker's UFCD brochure file is made: it "replaces aging Head Up Display panel"[^ufcd] | read |
  | 15 August 2020 | the first archived maker's page that lists a 5.7" UFCD[^ast-new] | read |
  | 7 April 2023 | the first Baz seen with it, single-seat jet 832, switched off[^kan-832] | read |
  | January 2024 | in jet 692; TWZ: "some indications that it was installed in the last decade"[^twz-cockpit] | read |

  - The photo of January 2024 shows a cockpit changed after Baz 2000 (the radio panel is gone). It shows nothing of
    the radar, the warfare systems, the data link or the wiring.
  - Inferred: the UFCD is probably the "upper control display" planned in the until-2025 upgrade, as the two names
    nearly match, and it was fitted some time between 2005 and April 2023. No source ties the UFCD or Astronautics to
    "Baz 2025".
  - **Open:** the year, the number of jets, and whether the until-2040 project fitted it instead; its dates fit as
    well or better.
- **Radar: open.** The Baz flew with the APG-63 (reborn's row). The sources say different things:
  - TWZ 2017: "upgraded to fire the AIM-120"[^twz-f15d];
  - The Aviationist 2023: "the Baz 2000 configuration with multifunction displays, AESA radar"[^avi-2023];
  - TWZ 2017 discusses an AESA only as a possibility[^twz-f15d];
  - Hebrew Wikipedia names only the radar's displays[^hewiki-133].

  The APG-63(V)1 was "being offered" to Israel in September 1999, and no sale is found (read)[^fg-1999]. A Key
  Military article names the (V)1 and Link 16 for Japan's F-15MJ, and only the Baz 2000 items for Israel
  (second-hand)[^km-throttle]. The 2025 notice of the APG-82(V)1 covers the F-15I and F-15IA only
  (second-hand)[^fedreg]. No primary source names a new radar. Inferred: an upgraded APG-63 that guides the AIM-120.
  The AESA claim stays quoted and unused.
- **Data link:** the upgrade's data links (above) have no name; the console has a DATA LINK panel (§3.3). The IAF had no
  Link 16 before the F-35, by three reports of November 2019 that share one wording, so they count as one
  source[^milavia][^jns][^sld]. No source is found that fits Link 16 to the Baz; later years and the link's name are
  open.
- **Engines:** §4.
- **CFTs:** "the Israeli F-15A-to-D fighters retain their conformal fuel tanks"[^twz-cockpit], and missiles, AIM-7s
  among them, and ECM pods hang on them[^twz-photos][^twz-b52]. Photos show F-15Cs with them and 802 without (§2.4).

### 2.3 Weapons seen or sourced

| store | source | Modern IAF record |
|---|---|---|
| Python 4 (with DASH) | TWZ 2017, 2024[^twz-f15d][^twz-cockpit] | `python-4` |
| Python 5 | Tel Nof's F-15 squadrons were tasked to intercept with Python 4 and 5 in April 2024 (second-hand)[^mako-telnof]; TWZ 2022 cannot tell a Python 4 from a 5[^twz-photos] | `python-5` |
| AIM-120 | on the CFT stations[^twz-photos] | `aim-120` |
| AIM-7 | on the CFT stations, 2021 and 2022[^twz-b52][^twz-photos] | `aim-7m` (variant open, as the Ra'am's: [f15i.md](f15i.md) §5.1) |
| GBU-31 JDAM | from 2008/9 ([hebrew-store-names.md](hebrew-store-names.md) "ברד כבד"); three on the centreline and wing stations in October 2023, "external fuel tanks are not being used"[^avi-2023]; three on one jet in 2022[^twz-photos]; a GBU-31(V)3 (BLU-109) under the right wing of 133 Squadron's two-seat 986 on 28 February 2026[^avi-0228] | `gbu-31`, `gbu-31v3` |
| SPICE 2000 | "a pair of 2,000-pound Rafael SPICE" under the wings, 2022[^twz-photos] | `spice-2000` |
| Litening pod | the IDF's 2009 report on JDAM, SPICE and Litening for the Baz and Ra'am ([hebrew-store-names.md](hebrew-store-names.md), footnote `bamahane-2009`) | `litening` |
| Elta EL/L-8222 ECM pod | on the CFTs[^twz-photos]; with the JDAMs in 2023[^avi-2023] | `ell-8222` |
| Popeye | the upgraded Baz can carry and launch it (Hebrew encyclopedia, no source given)[^hamichlol] | none: open |
| M61A1 | 940 rounds (`f15c.json`) | `20mm` |
| Derby, GBU-39, AIM-9X | no Baz source found | not offered |

A wing pylon's two rails stand 3.355 m (outer) and 2.545 m from the jet's middle, and the outer one empties last: two
missiles act on the balance at 2.95 m, one at 3.355 m ([../../../docs/flight-model.md](../../../docs/flight-model.md)
§10; the F-15I's rails are 3.12 and 2.78 m).

The stations are TO 1F-15A-1's: the wing stations 2 and 8 with their missile rails, the centreline 5, the four
fuselage missile stations, and on a jet with conformal tanks the stations LCFT and RCFT (§10.2). No source shows a
store on the LCFT / RCFT bomb racks, so the tanks add no station: they are a load option, off by default (jet 802
flies without them), and with them on the four fuselage missiles hang on the tanks.

**What the loadout offers** (`modern-iaf/data/db/units/f15c.json`), each shown on a single-seat jet but the GBU-31(V)3:

| station | stores |
|---|---|
| 1, 9 (wing pylon rails) | Python 5, Python 4, two a side: Pythons on the rails of jets 802 and 832[^twz-photos] (a photo cannot tell a 4 from a 5; the 5 is inferred from the squadrons' 2024 tasking[^mako-telnof]) |
| 2, 8 (wing pylons) | 610 US gal tank[^c-673], GBU-31 (jet 832[^twz-photos]), GBU-31(V)3 (two-seat jet 986[^avi-0228]; on a single-seater inferred) |
| 3, 6, 7 (fuselage) | AIM-120, AIM-7[^twz-photos][^twz-b52] |
| 4 (left forward) | AIM-120, AIM-7, EL/L-8222 (only with the conformal tanks[^twz-photos]) |
| 5 (centreline) | 610 US gal tank[^c-673], GBU-31[^avi-2023], GBU-31(V)3 (inferred: the GBU-31's station) |
| conformal tanks | TO 1F-15A-1's pair: 2,349 lb empty, 9,631 lb of fuel |

The AIM-7 may be fired with tanks aboard: TO 1F-15A-1 p. 5-8A carries the AIM-7 with any load on stations 2, 5 and 8.
The F-15E's limit on it is waived (`weapons.waived_needs`). Lateral asymmetry past 7,000 ft-lb is a warning (p. 5-9);
the take-off weight is refused past 68,000 lb. SPICE 2000 is not offered: the only photo of it is on two-seat jet 979.
AIM-9 is not offered. Litening and Popeye are open: no source places them on a single-seat jet.

The loadout screen's ready loads are air patrol (the default: four AIM-120, four Python, centreline tank), interception
(two AIM-120, two AIM-7, four Python), long range (conformal tanks, centreline tank, pod) and a GBU-31 strike as jet
832 wears it (conformal tanks, pod, three GBU-31).

Other weapon reports, which add no store to the single-seater:

- Popeye: an F-15D strike in Yemen on 19 December 2024 (Wikipedia, link not recorded; second-hand).
- AIM-120: US notices for 250 AIM-120C (2015)[^fr1536] and 30 AIM-120C-8 (13 August 2024)[^dsca24]; neither names the
  Baz (second-hand, from press reports of DSCA notices).
- AIM-9X: 600 AIM-9X-2 notified to Israel on 14 July 2014 (second-hand, the same way)[^isr9x].
- SPICE 1000 and 250: only a game forum's claim. Rampage, ROCKS and other stand-off missiles: not found on the Baz.

### 2.4 Paint and markings

What free photos of the single-seaters show, 802 first.

**802** is an F-15C: F-15C-27-MC, USAF serial 80-0122, 133 Squadron, named "Panther"
([../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6.2). Its newest free photo was uploaded in
April 2019[^c-802-side]; three are from 2 May 2017[^c-802-nose]. In November 2022 it has the same name and four kill
marks, and 106 Squadron's red stripes and badge on the fins[^twz-photos]; the game keeps 133's, as the free photos show.
What it wears since is open.

| item | 802 | other jets |
|---|---|---|
| greys | two bluish greys with a soft edge: the darker over the spine, the middle of the wings, the stabilators and the fins; the underside light[^c-802-side][^c-673-above] | the same |
| radome | the body's grey, a bare dark tip[^c-802-nose] | dark grey on 810, 818 and 583 (2019)[^c-810][^c-818][^c-583] and on a 133 Squadron jet in March 2026[^c-lion] |
| number | black on the outer fin, 0.33 m, block digits with cut corners; blue on the nose, 0.2 m, narrower[^c-802-side] | the same; stencil breaks on 818's[^c-818] |
| fin, outer face | the fleet's bird of prey; at the top 133's red badge[^c-802-side] | 106 Squadron's badge: a black bird over a red star[^c-818] |
| fin, inner face | 133's black band with a white eagle's head[^c-802-side] | 106's two red wedges with a black edge[^c-818] |
| nose, left | the name in blue, four Syrian kill marks, the armament panel's black box, the rescue triangle and arrow[^c-802-nose] | each jet its own name, some with kill marks (§2.6) |
| nose, right | the number alone[^twz-photos] | the same (§2.6) |
| conformal tanks | **none** (2017, 2019)[^c-802-side][^c-802-nose] | **on** 810, 818 and 583 (August 2019)[^c-810][^c-818][^c-583], 560 (May 2017)[^c-560], 673 (2019, October 2024)[^c-673-above][^c-673], 689 (July 2020)[^c-689], 280 (April 2023)[^c-280] and a jet of March 2026[^c-lion]. "CFT-1" is stencilled on 810's, "CFT II" on 583's: the tanks move between jets (inferred) |
| wing pylons | one each side, two missile rails on each; a centreline pylon[^c-802-side] | the same; wing drop tanks on the three jets of 2019 |
| nozzles | without the outer petals, the links bare[^c-802-side] | the same |
| formation strips | dull yellow when off: under the nose roundel, at the outer fin's foot, on the boom under the fin, on the wing tips[^c-802-side] | the same |
| antennas | blades: two under the nose, one ahead of the windscreen, one on the spine[^c-802-side] | the same |
| belly | not seen | 280's: stained bare metal under the engines, grime along the centre line, the chaff and flare dispensers as black squares under the intakes[^c-280] |

658, 673 and 689 are F-15As and 280 an F-15D (§2.6).

### 2.5 Current role

- Air-to-air and air-to-ground both[^twz-ia]. Gaza 2023: GBU-31 strikes[^avi-2023].
- Iran, 26 October 2024: 133 Squadron's F-15A 673 and F-15D 957 before the strikes[^c-673][^c-957].
- The 2026 war: from Tel Nof, "an F-15" flew three or four sorties a day, 1,500 km from home, with air refuelling
  ([../campaign-plan.md](../campaign-plan.md) §3, its footnote `n12-telnof`). Tel Nof's fighter squadrons are the two
  Baz squadrons, so these are Baz sorties (inferred).
- What Tel Nof's F-15s struck in 2026, by the sources read on 28 December 2026 (paraphrased):
  - The base's commander: the C and D models carry heavy munitions, reach Iran fully armed, and took part in the
    opening assault on Iran's missile array[^mako-base]; launchers and missile sites across Iran[^jdn-telnof].
  - 106 Squadron: daily bombing sorties, mostly to western Iran, 1,500 to 1,800 km away, with one-ton JDAMs, in single-
    and two-seat jets[^ynet-106].
  - 133 Squadron: a two-seat jet with a GBU-31(V)3, a bomb for hardened targets, on the war's first day[^avi-0228].
  - The air force's commander flew an F-15 strike in Iran on 6 March[^toi-0307]; an opinion piece puts that in a 133
    Squadron two-seater and passes on one report that ties it to the aircraft destroyed at Mehrabad[^inn-bar].
  - June 2025: 133 Squadron struck in Tehran[^kikar-133].
- No source gives a squadron's list of targets. The campaign's choice is inferred from these: fixed targets that a
  2,000 lb GPS bomb suits (the radar at Tabriz on day 1, command posts, missile and drone plants, airbase shelters with the
  penetrator). The launchers come out of their hides for minutes, so their hunt stays with the jets that carry eight
  GBU-39s.
- Retirement is open (§2.2 has the upgrades' target dates). On 29 June 2025, 106 Squadron's technical officer gave at
  least ten more years of flying (Israel Hayom, link not recorded; read). Israel signed for 25 F-15IAs on 7 November
  2024, with an option for 25 more from 2031[^jvl]. TWZ says it "seems reasonable to assume" they replace part of the
  Baz fleet[^twz-ia]; The Aviationist calls the future fleet's make-up unclear (second-hand)[^avi-ia].

### 2.6 The names

Every Baz carries a name of its own, painted by hand on the nose. Brigadier General Moshe Melnik had the idea in 1981;
a single-seater's name is one word and a two-seater's two, except 832's[^isradecal]. Read 24 December 2026.

**Where.** On the left side of the nose alone, behind the radome joint, ahead of and above the number. The right side
carries the number and nothing else: sharp photos show it on 802 and 832 (November 2022)[^twz-photos], 810, 818 and 583
(August 2019)[^c-810][^c-818][^c-583], 560 (May 2017)[^c-560], 840 (November 2017)[^c-840r], 667 (November
2019)[^c-667r] and 689[^twz-f15d]. The museum's F-15A, marked 695, has its name on both sides[^c-695m]; it is an
airframe of its own: it stood in the museum in 2006, and the flying 695 was photographed at Ramat David in April
2013 (second-hand, a search engine's quote of AirHistory.net's caption)[^ah-695]. In the 1980s the names of 530, 541,
552 and 583 stood on the radome[^isradecal]; since the 1990s photos show them behind the joint.

**The look.** Hebrew script in blue, from light to navy, the letters leaning forward and the line rising aft; small
letters 0.11 to 0.2 m tall, a name 0.4 to 0.8 m long (measured against the number, 0.3 m wide).

**Kill marks.** One Syrian roundel, 0.19 m across, for each victory, half of one for a shared victory; behind the name,
or in a row above it from three on.

**Do names change?** One did: 689 was "Boomerang", then עפרוני (Lark), then "Boomerang" again[^dor]; photos of 2014 and
2020 show the last[^israd129][^c-689-2]. No other source names a change.

The jets the game draws. "Photo": a photo shows the name and ties it to the number. "List": only a list or a caption
does.

| number | type | squadron | name | kill marks (photo) | proof |
|---|---|---|---|---|---|
| 802 | F-15C | 133 | פנתר, Panther | 4 | photo, 2017 to 2022[^c-802-nose][^twz-photos] |
| 658 | F-15A | 133 | טייפון, Typhoon | 2 | photo, 2007 to 2016[^c-658] |
| 663 | F-15A | 133 | המדליק, The Lighter | 1 | photo, 2015 and 2022[^israd129] |
| 667 | F-15A | 133 | ציקלון, Cyclone | 1 | photo, 2010[^israd129] |
| 673 | F-15A[^dor] | 133 | העוקץ, The Sting | 1 | photo, October 2024[^c-673]; its caption says F-15C |
| 678 | F-15A | 133 | היורה, The Shooter | 2 | photo, March 2021[^c-678] |
| 681 | F-15A | 133 | רומח, Spear | none | photo, November 2019[^c-681] |
| 686 | F-15A | 133 | הלוהט, The Hot One | 2 | photo, 2003 to 2022[^israd129] |
| 689 | F-15A | 133 | בומרנג, Boomerang | 1 | photo, July 2020[^c-689-2] |
| 692 | F-15A | 133 | גלקסייה, Galaxy | 1 | photo, no date[^israd129] |
| 695 | F-15A | 133 | הכוכב, The Star | 4 | photo, no date[^israd129] |
| 698 | F-15A | 133 | שביט, Comet | none | list[^dor]; a photo of 2015 shows the name on a jet whose number is painted out[^c-698] |
| 848 | F-15C | 133 | בז, Falcon | 2 | photo, February 2006[^isradecal] |
| 505 | F-15C | 106 | נחשון, Nachshon | none | photo, 1980s[^isradecal] |
| 519 | F-15C | 106 | איתן, Eitan | none | photo, blurred[^isradecal] |
| 525 | F-15C | 106 | נץ, Hawk | none | photo, August 2005 and later[^isradecal][^israd129] |
| 530 | F-15C | 106 | חץ, Arrow | none | photo, no date[^isradecal] |
| 541 | F-15C | 106 | הוק, Hawk | none | photo, no date[^isradecal] |
| 552 | F-15C | 106 | עקב, Buzzard | none | photo, 1980s and 2015[^isradecal][^israd129] |
| 560 | F-15C | 106 | צדק, Jupiter | none | photo, 2003 and 2012[^israd129] |
| 575 | F-15C | 106 | מאדים, Mars | none | list and caption[^dor][^isradecal]; the photo of 2004 is too blurred to read |
| 583 | F-15C | 106 | גולן, Golan | none | photo, no date[^isradecal] |
| 810 | F-15C | 106 | פתן, Cobra | none | photo, 2019[^c-810l] |
| 812 | F-15C | 106 | אפעה, Viper | none found | list and caption[^dor][^isradecal] |
| 818 | F-15C | 106 | תמנון, Octopus | none found | list and caption[^dor][^isradecal] |
| 828 | F-15C | 106 | אוח, Eagle Owl | none found | list and caption[^dor][^isradecal] |
| 832 | F-15C | 106 | השישי ביוני, The Sixth of June, on two lines | half | photo, November 2022[^twz-photos] |
| 840 | F-15C | 106 | קומנדו, Commando | 3½ | photo, 2015 and 2022[^israd129] |

The book credits victories to 818 and 828 too[^isradecal]; no photo of their left side was found, so the game paints
none.

**Squadrons.** The newest dated photo decides. 802 wore 106's art in November 2022 and 678 flew with 133's in 2021; jets
change squadron. 505, 530, 541, 575, 812 and 828 have no photo of their fins newer than the book (2005 or earlier): 106
is the book's squadron for them. IsraDecal's caption puts 552 in 133 in 2015, but the badge on its fin in that photo is
106's.

**F-15A numbers on the game's F-15C: used.** By the winter of 2005 every IAF F-15 had the Improved Baz
upgrade[^isradecal], and a photo of an F-15A shows the upgraded cockpit[^twz-cockpit]. Photos show the F-15As with the
same paint, art and conformal tanks[^c-689-2][^c-673]. 133 Squadron, the player's, flies them, so its wingmen wear its
own numbers.

**Left out.** 821 (פרס, Lammergeier), written off on 10 February 1991, the only F-15C lost[^isradecal]. 672, 676 and
684, lost before 1989[^isradecal]. The F-15As a list alone names, with no photo of the name and no dated sign that they
still fly: 620 סופה, 622 סער, 644 ברק, 646 רעם, 654 הוריקן, 661 חמסין, 669 להק, 693 בזק, 696 חזיז, and the former USAF
jets numbered 3xx[^dor].

**The two-seaters** (F-15B and D, for a later model): 404 / 704 חץ מקשת, 408 / 708 מרכבת אש, 450 / 950 חרב פיפיות,
455 / 955 רוח פרצים, 957 מרקיע שחקים, 965 ציפור האש, 970 איילת השחר, 979 משק כנפיים, 223 הנמר המעופף, 280 יד הנפץ, 701
שועל האש, 706 כוכב הצפון, 714 נשר הברזל, 715 שושנת הרוחות, 733 רץ המלך, 109 קליע כסף, 110 / 122 ראש חץ, 111 חוד החנית,
113 זאב בודד, 137 חץ הכסף, 142 קרן אור[^dor]; 980 חוד החנית, 982 סופה וסער, 984 ברק ורעם, 986 חרב ברזל[^israd129].

**The Ra'am carries no names.** A photo of 232's left side, where a Baz has its name, shows the number, the roundel
and stencils only (2013)[^c-raam232]. No photo of a name on an F-15I and no list of such names was found (searched 24
December 2026).

## 3. Cockpit

### 3.1 Two cockpits, two costs

The Baz's cockpit could be built in one of two eras. The user chose B, today's upgraded cockpit, on 21 December 2026;
§3.3 has its sources panel by panel. The table sets out both.

| | A: the US F-15C cockpit (pre-MSIP, as delivered) | B: today's upgraded cockpit |
|---|---|---|
| sources | TO 1F-15A-1 (public domain mark, §7), with its instrument-panel foldout; Zaretto's F-15C front panel; public domain and CC photos (§3.2) | the photos of §3.3 (none of an upgraded cockpit has a free licence), Janes 2003 via TWZ (three Elbit MFDs), Astronautics' UFCD brochure[^twz-cockpit] |
| displays | VSD (radar), TEWS, ADI, HSI, armament panel; layouts in [../../../docs/real-mfd.md](../../../docs/real-mfd.md) from two simulator manuals[^bms][^dcs] | a UFCD, the old VSD and TEWS scope, one multifunction display; formats not public (every one inferred) |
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
| IDF, F-15A 673 and F-15D 957 of 133 Squadron, 26 October 2024[^c-673][^c-957] | CC BY-SA 3.0 | 1,920 × 1,080, 352 KB and 319 KB | the jets' noses, markings and kill marks |
| IAF, F-15A 692's cockpit, January 2024 (via TWZ)[^twz-cockpit] | not stated: reference only | — | today's upgraded cockpit (§2.2) |

No free photo of an upgraded Baz cockpit was found (Commons categories "F-15A Baz", "F-15C Baz", "F-15D Baz" and
"Cockpit of Boeing F-15 Eagle", 21 December 2026). An F-15C is one seat, so the Ra'am's back-seat questions
([f15i.md](f15i.md) §3.3) do not arise. An F-15D is flown from the front, and its rear seat is a later option (§9).

### 3.3 The upgraded front cockpit, panel by panel

Searched on 21 to 24 December 2026, in Hebrew and English. Four sources show an upgraded Baz's front cockpit:

- **2005**: a photo walk-around in a book, pp. 118 to 123: an improved Baz with its paint worn, about 2005 (no date or
  tail number printed)[^isradecal]. It shows the whole front panel, both consoles, the stick and the HUD. Not free.
- **2024**: F-15A 692, January 2024, from the left rear (§2.2)[^twz-cockpit]. It shows the up-front display, the radar
  scope's sunshade, the HUD, the canopy's bow and one mirror. Not free.
- **April 2023**: a news film of single-seat jet 832, from beside the pilot[^kan-832]. It shows the up-front display
  (switched off) with its keypad and knobs, the HUD, the right half of the panel with its round gauges and the HSI,
  the stick, and the three cards on the right sill. Not free.
- **January 2026**: a film of the F-15 simulator, dark and out of focus[^idf-sim]. The up-front display is lit: words at
  its top left, in its upper middle and down its right edge, and a dense block at its foot. No word can be read.
  The jet is a Baz by that display's layout (inferred). Not free.

**Is it the latest configuration?** (Which upgrade fitted it is open: §2.2.) Yes, as far as the sources go: 2023 and
2024 show the up-front display over the panel of 2005, with the round gauges still in place, and no source shows a newer
display. Outside photos of Baz jets from 2021 to 2024 show the same HUD plates and the same
hose[^commons-2021][^commons-2024]. Open: the radar scope's and the lower left display's faces, the consoles and the
throttles have no source newer than 2005.

Where the sources differ, the model follows the newest. The parts the upgrade left alone are the F-15C's: TO 1F-15A-1's cockpit
foldouts give their places and words[^to-a1], a public domain photo of an F-15A's cockpit their look[^c-nmusaf].

| part | what is there | source |
|---|---|---|
| paint | black panel and consoles, black sheepskin on the seat's back | 2005 |
| up-front display | the UFCD: portrait display, five keys above, below and at each side, a keypad, ENT, CLR, LNG, MENU, MSN, COM, DAT, MRK, four double knobs, INS knob, MASTER CAUTION, AI and SAM lights, PWR, DSPLY, HUD and DAY / NIGHT / OFF switches | 2024 (it is there); its maker's picture (the face)[^ufcd] |
| the same place before | a radio panel with dark digital windows and five knobs over a HUD and video panel | 2005 (not built) |
| radar scope | the F-15C's, with its sunshade and SYM, BRT, CONT knobs | 2024, 2005 |
| warning scope | the F-15C's round TEWS scope, INT knob | 2005 |
| lower left display | one multifunction display, a glass about 13 cm square, five keys above, five at each side, a row below, rockers; the armament panel is gone | 2005 |
| under it | the jettison knob with its red JETT button | 2005 |
| right of it | a column with two switches; the upper one is the place of MASTER ARM (inferred) | 2005 |
| fire panel | L and R engine and AMAD fire lights, the extinguisher switch on a striped plate | 2005, TO |
| flight instruments | airspeed, angle of attack, accelerometer, attitude (ADI), horizontal situation (HSI), altimeter, vertical velocity, clock | 2005, TO |
| centre column | EMERG JETT in a yellow ring, steer mode knob, emergency brake handle; A/G, ADI, VI buttons, beacon light, pedal adjust | 2005, TO |
| engine instruments | two each of rpm, temperature, fuel flow, nozzle, oil; PC1, PC2 and utility pressure; fuel quantity with its selector | 2023, 2005, TO |
| pedestal | standby airspeed, attitude and altimeter; an air outlet between circuit breakers | 2005, TO |
| lower left | gear lights and handle, tone silence, pitch ratio gauge and switch, hook, emergency gear handle, flap lights, radio call plate | 2005, TO |
| lower right | starter handle, cabin altimeter, caution lights, emergency vent handle | 2005, TO |
| left wall | a plate with printed lines between large fasteners, under the windscreen's sill ahead of the bow's foot (its words cannot be read); the canopy jettison grip, yellow with thin black lines, on a thin black rod, so that the hook switch and the flap lights under it stay in sight | 2005 |
| the seat's left side | the ejection controls' safety lever behind the yellow handle, a black lever with a yellow and black checked placard, EJECTION CONTROLS LOCKED; at ARMED its other face shows a black and white one, laid out alike (inferred) | 2005, the USAF museum's F-15A[^c-nmusaf], TO |
| instruments' flags | OFF and MACH red in the airspeed's windows, orange across the altitude's counter, OFF red in the vertical velocity's and the angle of attack's, a red crescent on the standby attitude; its knob on a stem at the case's lower right | 2005, TO |
| right wall | a unit with three windows and a guarded yellow switch under the hood's end (its use inferred: countermeasures); from it to the bow's foot, three small checklist cards in a row along the sill; the canopy handle: a black lever; behind it the ribbed green oxygen hose and its black cable, their coupling on the rail | 2005 |
| both walls | riveted sheet with frames, stringers and a clamped bundle of cables; a moulding along the rail's inner edge, worn to the metal | 2005 (the cables' run inferred) |
| knobs | light blue-grey on the consoles and at the steer mode; the displays' dark | 2005, 2024 |
| seat | a green padded cushion with a cut-out that clears the stick by 1 cm over its whole travel, piping, lap belts, a yellow ejection handle each side | 2005 |
| left console | the F-15C's MISC, FUEL, RADAR, IFF, AAI, ILS / TACAN, CAS and throttle panels; new: a blank strip, a four-switch panel with a red guard, a six-switch DATA LINK / RECORDER / POWER panel, an audio panel, a panel with a big knob and a FREQ window | 2005, TO |
| right console | the F-15C's oxygen, engine, ECS, temperature and interior light panels; new: a dark window and a keypad of grey keys with a square button (the navigation panel), a block of eight brown caps, a panel with three windows and knobs, a mostly blank panel | 2005, TO |
| stick | the later F-15C's grip[^c-stick], the F-15E's front one too (TO 1F-15E-1 Figs 1-6 and 1-13): a wide flat head with the red weapon release at its left, the castle in the middle and the trim switch at its right, a pod with the auto acquisition switch on the stem's left, a red nosewheel steering button low at the front, the paddle ahead of it | 2023, 2005 |
| throttles | the F-15C's two grips, black barrels with a pale ribbed wheel at the outboard end, on an arched quadrant with the flap paddle and the rudder trim toggle beside it (the F-15 kit's, docs/f15i.md §4.1 "The handles, levers and switch types") | TO; NASA's F-15 simulator, 1990[^baz-pca] |
| handles | the gear handle a red-brown wheel edge-on; the emergency gear, brake and vent handles upright yellow ovals with slanted black bands, PULL on a black label (the vent's after the other two, inferred); the canopy jettison a yellow dome with thin black lines and a white tab; the canopy handle a black crank with a ball | 2005 |
| HUD | the F-15A's: two flat braced plates that hold a tall glass with cut corners and a lower flat one, on a tray; a camera at the tray's right, a ribbed hose from its left | 2024, 2023, 2005 |
| hood | a thin sheet with a sharp edge, in three pieces; the black box of 2005 left of the HUD is gone | 2024 (the edge, the box), 2005 (the three pieces) |
| canopy bow | black frame with a row of bolts and worn edges, a worn orange-brown seal, painted grey outside; long mirrors at both sides, grab handles low | 2024, 2023 |
| on the bow | a middle mirror and the standby compass at its right; the LOCK / SHOOT lights on the windscreen's arch | TO, 2005 |
| footwells | grey heel plates, the rudder pedals on their hangers, a damper at the right | 2005; the pedals' shape inferred |
| small parts | the HSI's range window; rockers with two marks at the lower left display's corners | the window's place inferred; the rockers 2005, their use open |

**The HUD's and the hood's places** come from the 2024 photo: its camera is solved from 17 of the up-front display's keys
and knobs (0.8 px on average), and the plates, glasses, tray, camera and the hood's edge are read along its rays.
`_f15c_cockpit_shot.gd`'s view `jan2024` renders the game from that camera.

**The canopy's side rail.** FlightGear's stands 8.5 cm too high: its top is 0.35 m under the eye at the bow's foot. Three
photos give the real one's place there: 0.43 to 0.45 m under the eye on the photo of January 2024[^twz-cockpit], 0.42 on
one of jet 802 (2017)[^c-802-nose], 0.44 by the HUD's top and 0.40 at the eye on a side view of jet 818 (2019)[^c-818]. That side view shows the rail rising
aft as FlightGear's does. So setup lowers the rail, with the skin and the glass's lower edge round it, by 8.5 cm and
keeps its slope (`crates/iaf-tools/src/baz_rail.rs`, in the shell and in the outside model).

**The paint.** The builder bakes the worn paint, the edges and the shading of every fixed part into one 2048-pixel
picture (`cockpit_baked`). Its colour and
its fill stay PNGs in the .glb, compressed when the game loads them: a KTX2 of its dark tones shows a woven pattern. Each
paint has its own roughness: crinkle paint on the panel, smoother cases and bezels, dull rubber on the hood, bare metal
at the worn edges.

**The light.** One more picture comes from the bake: the paint under the sky's light inside the jet's shell (the day
fill, so the hood shades the panel and the sills the consoles). The other parts take most of their fill from the light through the canopy ([../cockpit.md](../cockpit.md) §5.5).
Words, screw heads and glasses cast no shadow.
Every round instrument has a domed glass that shows only what it reflects.
A lamp that is off has a near black lens with white words, the fire lights a dull dark red one (2005); a lit one glows
with black words.

**Frame time** on an Iris Xe at 1920 × 1080, the flight frozen in one pose, 24 December 2026: the GPU's time for the
cockpit's picture times the GPU's clock read with each frame, given at 1000 MHz (the clock falls to 650 MHz when the
laptop is warm, so plain milliseconds of two runs do not compare). Three models by turns, six runs each, medians; the
runs of one model lie within 0.1 ms, but for a new model's first run (3 ms more).

| model | ahead | to the left |
|---|---|---|
| the first one of 23 December | 8.60 | 8.25 |
| with worn paint, the HUD, hood and bow of 2024 | 8.84 | 8.41 |
| this one | 8.99 | 8.77 |

By part, taken out by turns, ahead and to the left: the dials' glasses 0.41 and 0.19, the light through the canopy 0.21
and 0.23, the seat's cushion and belts 0 and 0.10, the baked shade 0.03 and 0.06, the hose under 0.02.

**No source shows, so nothing is built or a part only moves:** the pages of every display;
the words on the lower left display's keys; the names and use of the new console panels' switches; the four small
blocks on the right console's blank panel.

**The up-front display's size.** Its sheet gives 8 × 10.3 × 1.1 in[^ufcd]. The sheet's own picture shows a face about
as wide as tall: with its display at 3:4 the face is 203 × 195 mm. The model uses that (inferred). It fits the 239 mm
between the radar scope and the warning scope on the TO's drawing.

**The model.** `tools/f15c/cockpit3d.py` builds `shared/extra/models/cockpit3d/f15c.glb` from `front.json` and
`consoles.json` beside it, with the F-15I's builder for the parts the two jets share (switches, throttles, canopy bow,
mirrors); it sits in the Baz's setup-made shell (§6). Its pilot is the Ra'am's, posed on
the Baz's own stick and throttles (`f15c_pilot.glb`, `tools/f16d/pilot.py`). The build stops on a legend a knob or handle hides from the
pilot's eye. A control named `BAZ_*` is the Baz's own; `f15c_status.json` says what each does, or why it only moves. The
CAS panel's ATT HOLD and ALT HOLD (§10.7), the gear warning with its tone silence button (§10.6) and the interior light
knobs (§10.10) work (`iaf-flight` `sixdof`). The layout file is `f15c/cockpit/cockpit.json` under
`modern-iaf/data/planes/` when the end-to-end pieces of §8 are in: that folder puts the jet on the Jet list
(`sim_settings.gd` `_planes`).

```sh
blender -b --python tools/f15c/cockpit3d.py -- $PWD/assets/converted/own/planes/f15i \
  --glb $PWD/shared/extra/models/cockpit3d/f15c.glb
```

**The rear cockpit** has two multifunction displays side by side[^isradecal]. It matters for the F-15D only.

**Looked at without a cockpit photo:** the air force's site and its magazine's archive (refuses automated access),
key.aero and Britmodeller (the same), Mako, Israel Defense (the 2024 photo again), Sky-High's page on jet 689,
Wikimedia Commons (outside views only), and videos named after the Baz (one shows a US cockpit).

## 4. Flight model

Built: [../flight-model.md](../flight-model.md) §9.27. The Baz is a data difference over the Ra'am's 6-DoF entry: the
F-15C's weights, fuel, drag, limits and starter, fit to TO 1F-15A-1's charts with and without the conformal tanks.

- **Engines: two F100-PW-220.** The IAF's own page on the Baz lists two F100-PW-220 of 10,637 kg (23,450 lbf) each
  (second-hand: the site refuses automated access, so this is a search engine's quote of it)[^iaf-baz]. The
  jets were delivered with F100-PW-100s[^jvl]; no source for the date of the change was found (open). In October 1989,
  upgrade kits for 30 F-15 engines (15 jets) were in work, two done by Pratt & Whitney and 28 at Bet Shemesh; the
  report names no engine version (read)[^gao-1989].
- **The overload warning system (OWS)** is a modification on the US jets, TO 1F-15-655 (TO p. 1-57). Whether the IAF's
  jets have it is open, so the Baz flies without it.
- **The conformal tanks are an option of the load**, off by default: photos show 802 without them and other Baz jets
  with them.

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
| N5 data link | "enhanced data-links"[^twz-f15d] | data (`datalink.rs`); which link: §2.2 | §2.2 |
| N7 HOTAS | the F-15C grips; a new HOTAS in the upgrade[^twz-f15d] | adapted: the Ra'am's records under the F-15C's names | TO 1F-15A-1 |
| E1 RWR | open in IAF service ([missile-warning.md](missile-warning.md) "F-15C/D Baz"); "a new EW suite"[^twz-f15d] | adapted: the Ra'am's `tews.gd` | missile-warning.md |
| E2 MAW | open | none until sourced | missile-warning.md |
| E3 jammer | the EL/L-8222 pod on a CFT[^twz-photos] | data: a pod record with `jammer` | §2.3 |
| E4 chaff, flares | 60 / 60, inferred: no source gives a count (`f15c.json`) | data | open |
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

Setup makes the Baz from the FlightGear F-15 (GPL-2.0-only, never in the repo;
[../../../docs/aircraft-models.md](../../../docs/aircraft-models.md) §6) in the same step and by the same code as the
Ra'am: `iaf-sim models`, `crates/iaf-tools/src/raam.rs`, whose `Jet` records hold what differs (`RAAM`, `BAZ`).

| part | the Baz |
|---|---|
| files | `assets/converted/own/planes/f15c/`: `f15c.glb` (45,482 triangles, 7.0 MB), `cockpit_fg.glb`, `aircraft.json`, `f15c.tail.json`, `hangar.png`, `front.png`, `arm_front.png` |
| airframe | one seat and one pilot in FlightGear's tub under the F-15C's canopy, whose black deck behind the seat rises with it; the equipment bay below the deck; FlightGear's own F-15C gear and doors; a blade ahead of the windscreen |
| conformal tanks | a node of their own, `conformal_tanks`, off as the file loads (802 wears none); `AircraftModel.show_conformal_tanks(true)` puts them on. The load's option `cft` puts them on |
| stations | each wing pylon with FlightGear's LAU-128 launcher and its adapter on both sides, a Python on each, as on 802[^c-802-side]; the four fuselage missiles along the intake trunks' lower corners, one behind the other as on FlightGear's model, or along the tanks when they are on (`stations_cft`); the pod under the left tank (`lugs_cft`, its place inferred); bombs and tanks by their lugs under the pylons |
| seen from the seat | the 3D cockpit sits in `cockpit_fg.glb`, FlightGear's tub with its equipment bay under the Baz's own canopy frame and deck; round it the jet's own exterior, cut at the seat (`cockpit_cut`) |
| paint | `baz_paint.rs`, a 4096 px atlas of its own (6.7 mm a texel, 3.7 mm on the nose's sides) with relief and shine maps; the small details are drawn by `tools/f15baz/baz_sheets.py` (§6.1) |
| numbers and art | decals from `shared/extra/planes/f15c/f15c.tail.json`: the player's jet is 802; the others are the 27 jets of §2.6, each with its own name and kill marks on the left side, 133 Squadron's in its art, 106's in its own with the dark radome. `tools/f15baz/trace.py` traced the squadrons' art, `tools/f15baz/names.py` draws the names |
| moving parts | gear, gear doors, canopy, speed brake, ailerons, flaps, stabilators, rudders, hook; the nozzles hold one opening, as the Ra'am's |
| lights | the shared `exterior_lights` of the definition |
| who wears it | the AI's Baz jets: their unit names its definition (`airframe`), so an AI Baz is drawn as a Baz beside a player in any F-15 |

Its cost beside the Ra'am's, measured alone at 1920 × 1080 on the Intel Iris Xe (23 December 2026, two runs each): one
jet 10.4–10.8 ms (Ra'am 10.8–10.9), eight jets 12.4–12.8 ms (12.8), 27,000 and 186,000 primitives drawn (38,000 and
240,000), video memory +446 MB for the first jet (+439).

Differences from the photos: the intakes stay up, where 802 on the ground has them turned down[^c-802-side] (the sim
does not move the ramps); the nozzles' texture is FlightGear's; the paint's are in §6.1.

### 6.1 The paint

The Baz is painted by the Ra'am's method ([../../../docs/f15i.md](../../../docs/f15i.md) §7.1): the photos are laid flat
on the model through fitted cameras, the details are drawn over them in metres (`tools/f15baz/baz_sheets.py` writes
`crates/iaf-tools/data/baz/sheet_*.png`, each with its relief and its map of the two greys), and `baz_paint.rs` puts
them on the skin. No photo pixel is in them.

| what | how it looks | photos |
|---|---|---|
| the greys | light 156, 164, 172 (FS 36375), dark 138, 148, 159, a soft wavy edge; the dark one over the nose's upper half, the spine, the middle of the wings, the stabilators and the fins | 802[^c-802-side][^c-802-nose], 560 for the right side[^c-560], 673 from above[^c-673-above] |
| left side | the rescue arrow and plate, the canopy handle's marks and the ejection triangle, STEP, the door joints and screws, the panels' numbers. "CONTEROL HAND" is 802's own spelling | 802 |
| right side | the black and yellow rescue plate and the ejection triangle | 560, 583[^c-583], 818[^c-818] |
| intakes | the bare pale band behind the lip, the grilles, the missile wells' fittings along the lower corner | 802 |
| above | the walkway's dotted lines, the dashed "no step" boxes, the vents behind the canopy, dark smudges on the wings | 673 |
| engines | bare metal ahead of the nozzles above, stained metal on the sides and under them, soot at the nozzles | 802, 673, 280[^c-280] |
| conformal tanks | plain light grey from end to end | 810[^c-810], 818 |

Print a photo shows clearly is written out; the rest is a row of dashes: the number print under the wing, the fin's
serial and the right side's small print. The skin has its own stains, so its `wear` is 0
([../../../docs/rendering.md](../../../docs/rendering.md) §1.11).

Differences from the photos: the conformal tanks' print ("CFT II", "49R") is left out, as the tanks move between jets;
802's right side follows other jets, for no openly licensed photo shows it up close; the underside's joints are
inferred.

Cost on the Intel Iris Xe at 1920 × 1080 (31 December 2026), against the flat paint before it: no more
GPU time (up close 21.8 ms a frame against 22.9 ms, parked 25.1 ms against 25.5 ms; medians of three runs each) and
9 MB more texture memory.

Tests: `modern-iaf/tests/test_baz_model.gd`; `cargo test -p iaf-tools baz`.

## 7. Manuals, guides, sounds

- **Flight manual source:** TO 1F-15A-1, *F-15A/B/C/D*, on the Internet Archive in two copies:
  - "F-15A/B/C/D Block 7 and up", 15 January 1984, change 5 of 1 March 1986: a 43.4 MB PDF and a 0.78 MB text
    layer[^to-a1-b7];
  - 15 January 1984: a 347 MB scan, a 35.8 MB PDF with a text layer, and a 0.80 MB text layer[^to-a1].

  The uploader marks both public domain. The cover still carries the US distribution statement ("Distribution is
  limited to US Government agencies"). Both text layers and both text PDFs are on
  disk in `assets/source/research/f15/` (never committed); §10 holds what was read from them. No later TO 1F-15C-1 was found. Reborn's docs already cite
  the 1984 copy ([../../../docs/real-hud.md](../../../docs/real-hud.md)).
- **Manual:** a flight manual for the Baz in TO 1F-15A-1's order, built as the Ra'am's ([../manuals.md](../manuals.md)).
  What it holds and its sources: [../manuals.md](../manuals.md) §2 "The F-15C".
- **Pilot guide:** planned with the user before any is written (CLAUDE.md "Modern IAF rules"). Reborn's
  [../../../docs/guides/f15.md](../../../docs/guides/f15.md) is the 1998 game's guide and stays.
- **Sounds:** two F100s. The sim's engine and afterburner clips and the JFS whine apply (inferred, as the Ra'am's
  [f15i.md](f15i.md) §8). No WSO voice is needed: the F-15C is one seat.

## 8. End to end: what the Ra'am has, and the Baz's row

| piece | the Ra'am's (built) | the Baz today |
|---|---|---|
| definition and sim override | `shared/extra/planes/f15i/airframe.json`, `modern-iaf/data/planes/f15i.json` | `shared/extra/planes/f15c/airframe.json`, `modern-iaf/data/planes/f15c.json` |
| unit record with stores | `f15i.json` (stations, racks, real load) | `f15c.json` (stations, four ready-made loads) |
| exterior, tail numbers | `raam.rs`, `f15i.tail.json` | `raam.rs` `BAZ`, `f15c.tail.json` (§6) |
| 3D cockpit | `shared/extra/models/cockpit3d/f15i.glb`, `modern-iaf/data/planes/f15i/cockpit/` | the model `f15c.glb` (§3.3), `modern-iaf/data/planes/f15c/cockpit/` |
| switches, checklist, card | `modern-iaf/data/checklists/f15i.json` | `modern-iaf/data/checklists/f15c.json` |
| hangar still, front drawing, Arming art | made by setup | made by setup |
| course, calls, notebook | the course's `f15i` jet | the course's `f15c` jet: every lesson but low level by night and the dive bombs ([../training.md](../training.md) §16.14), its recorded lines and its notebook pages |
| parking | four Hatzerim shelters | four Tel Nof shelters, S5 to S8 |
| Scramble | `hatzerim_free.json` | `tel_nof_free.json` |
| campaign | 69 Squadron's strike, hunt and CAP four-ships | 133 and 106 Squadrons' strike and CAP four-ships (§8.1) |
| keys, controls doc, strings, terms | the F-15 HOTAS and UFC records | the F-15C's names (§5 N7) |
| manual, guide | `modern-iaf/manuals/text/en/f15i/` | `modern-iaf/manuals/text/en/f15c/` (§7); no guide |
| tests | `test_sim_raam.gd` and the course's | `test_baz_model.gd`, `test_sim_baz_stores.gd`, `test_f15c_cockpit.gd`, `test_f15c_avionics.gd`, `test_sim_baz_missions.gd` |
| pages | Approvals and showcase pictures | none |

### 8.1 Where each jet can be flown: the Ra'am and the Baz

Every place of missions, Scramble, the campaign and the front end.

| row | the Ra'am | the Baz | action |
|---|---|---|---|
| Hangar: row and card | 69 Squadron, Hatzerim, tail 232, the model on the turntable | 133 Squadron, Tel Nof, tail 802 | built |
| Scramble | `hatzerim_free` (2049): in the air, on the runway, cold | `tel_nof_free` (2059), the same three starts from 33L and the shelters S5 to S8 | built |
| course | 47 lessons from Hatzerim | 45 lessons from Tel Nof ([../training.md](../training.md) §16.14) | none: built |
| start-up, take-off, range and four-ship missions (Hatzerim's 2041 to 2044) | on no screen: the course replaced them; tests and `--mission` fly them | the course's lessons cover the same ground | none: the player loses nothing |
| single missions | none | none | none |
| campaign: the first mission, 13 April 2024 | flies the F-35I from Nevatim (`prologue_jet`), whichever jet is picked | the same | none |
| campaign: CAP on a defensive day | 69 Squadron's four-ship in the stations' turns | 133 and 106 Squadrons, a turn each, from Tel Nof | built |
| campaign: strike | 69 Squadron | 133 and 106 Squadrons, a day each, from Tel Nof ([../campaign-plan.md](../campaign-plan.md) §7.1) | built; the targets inferred (§2.5) |
| campaign: launcher hunt | 69 Squadron | none | none: §2.5 |
| campaign: escort, sweep | none | none | **open:** the planner has no such package for any jet; one needs a new mechanic |
| campaign: an ordinary day | strike or hunt | a strike on every day that has one. Once only launchers are left to strike (about day 20), no flight to pick, as 109 Squadron: a CAP pair cannot be picked | **open:** the last days need the same new mechanic |
| campaign: the 106 Squadron flight's tail numbers | one squadron | an AI jet takes its number from the pool in order, whichever squadron flies | **open:** needs the flight's squadron on the jet, for every type |
| campaign: jets lost on the CAP flight the pilot leads | off 69 Squadron's strength, as on every flight ([../campaign-plan.md](../campaign-plan.md) §7.4) | off 133's or 106's | none: built |
| Loadout screen | presets, station art, the refusal line | four presets (§2.3), station art, the refusal line | none: built |
| default load | four Python 5, four AIM-120 | four Python 5, four AIM-120, the centreline tank; the conformal tanks off | none: built (§2.3) |
| campaign load | CAP: AIM-7, AIM-120, Python 5 | CAP: the default load. Strike: the ready strike load (§8.1.1), the GBU-31(V)3 against the airbases | built |
| briefing, debrief, Pilot log, records | by the jet's row | by the jet's row | none: they read the row |
| the tower by voice and name | the pilot's calls to "Hatzerim tower", the base's name in both languages | the calls to "Tel Nof tower" had no recording, and the Hebrew line named the base in English | the recordings (the player's two English voices, and the Hebrew ones) and the name added; the course uses them too |
| notebook, checklist card, frequencies | Hatzerim's | Tel Nof's | none: built |
| Controls screen, key table | the F-15 records | the same records | none: built |
| the switches' pictures in the start-up briefing | `data/switches/f15i/` | `data/switches/f15c/`, in lesson 1.2's briefing | none: built |
| Manuals screen | the flight manual | the flight manual (§7) | built |
| credits | in the credits roll and setup's Attributions | the same | none: built |

#### 8.1.1 The strike load

As jet 832: conformal tanks, a GBU-31 on each wing pylon and the centreline, four Python 5, two AIM-7M, an AIM-120, the
EL/L-8222 pod, no external tank.

| figure | value | from |
|---|---|---|
| fuel | 10,469 kg (23,081 lb), internal and conformal tanks | `loadout.rs` `the_baz_strikes_with_the_ready_load` |
| take-off weight | 28,464 kg (62,750 lb) with the GBU-31, 28,569 kg (62,980 lb) with the GBU-31(V)3; the limit is 68,000 lb | the same |
| take-off run | about 800 m under the AI | `crates/iaf-ai/tests/lead.rs` |
| at the tanker, 650 km out | the four come with 6,030 kg or more and are full in 36 min; the first burns 1,310 kg while the others fill | `crates/iaf-ai/tests/refuel_queue.rs`, the lead's turn counted as a third of the wingmen's |
| one refuelling | the four land with 2,280 kg or more from 1,200 km, 500 kg from 1,400 km | the legs of `lead.rs`, flown once at those lengths |
| a target 1,618 km away (Khojir, the farthest) | past the target with 5,690 kg or more; at the tanker again with 2,650 kg or more, 1,140 kg after the wait for its turn | `lead.rs`, `refuel_queue.rs` |

So every strike of the Baz (1,238 km and more) uses the tanker twice, and the briefing says so (the record's
`tanker_home_km`, 1,200 km). The tanker stands on the way home, and the flight asks for it by radio both times.

### 8.2 What offers the jet

- **The cockpit:** `modern-iaf/data/planes/f15c/cockpit/cockpit.json` makes the unit a plane to pick
  (`modern-iaf/sim_settings.gd` `_planes`); `iaf-sim own` compiles it.
- **The Hangar:** the Baz's row of `JETS` in `modern-iaf/menu/front_end.gd`.
- **The campaign:** 133 and 106 Squadrons in `modern-iaf/data/campaigns/epic_fury.json`, inside the library.
  `cargo test -p iaf-campaign` fails when a squadron the player can lead flies a jet the Hangar does not list.
- **The manual:** its entry of `modern-iaf/manuals/manuals.json` (§7).

A war saved before the squadrons were in the record goes on: they join it with no losses, and the day already planned
keeps its flights. `modern-iaf/tests/test_sim_baz_missions.gd` flies Scramble, the campaign's CAP day and the start of
a strike day.

### 8.3 The whole flight

`modern-iaf/tests/_baz_mission_shot.gd` flies the jet by the player's controls through Training 7.1, from the cold
start to the debrief, and through the same lesson in another order. What the flight relies on:

| in the flight | how it works |
|---|---|
| the Eitam on UHF 1 | it answers in the mode of the radio tuned to it, clear or ciphered (inferred); the tanker and the flight are ciphered only, and a call to them on a clear radio is refused with a line that says so (`crates/iaf-avionics/src/comms.rs` `Agency::takes_clear`) |
| kills and shots in the debrief and the Pilot log | counted from the flight's record, whole numbers written as `1.0` too, so records already saved count (`crates/iaf-tools/src/combat_log.rs` `whole`) |
| one engine off | each engine's round dials, fuel flow, sound and flame show that engine (`crates/iaf-avionics/src/cockpit3d.rs`) |
| a single contact on the radar | the Next target key selects it in Modern IAF, for every jet (`crates/iaf-avionics/src/radar.rs` `next_target`) |
| a single throttle's OFF key after the Start engine key | the first press shuts the engine down (`crates/iaf-flight/src/sixdof/start.rs`) |
| the checklist card after the take-off | BEFORE LANDING comes after 200 ft of descent below 3,000 ft (inferred; `crates/iaf-tools/src/card.rs`) |
| the Quick-command menu | the 1998 game's; Modern IAF has no key for it |

The script's own habits: it holds its fire until 18 km and calls the tower only near Tel Nof.

## 9. Proposed plan

Phases 1 to 6 and 8 and the manual of phase 7 are built. Every other row is proposed: none is decided. The order is the Ra'am's: flyable first, then the Sufa's equal. Each phase
ends playable and testable. Each one updates [../status.md](../status.md), the controls doc and this page. Each
visible phase (2, 3, 4 drawings, the front end) waits on its own branch with before / after pictures on the Approvals
page until the user says yes. A model or cockpit look is matched to its reference photo from the same camera.

| phase | scope (proposed) | reuse level | size |
|---|---|---|---|
| 1 Flight model and airframe (built, 23 December 2026) | the Baz's 6-DoF entry (§4) as the type "F-15C"; the definition `f15c` with its sim file in `modern-iaf/data/planes/` (cabin and oxygen, engine spool, gear limit, tail, gun rounds, receptacle, lights). The HUD and the radar fields come with phases 3 and 4 | data difference | S |
| 2 Exterior (built: §6) | the F-15C from `f15.rs` with the CFTs as an option, our paint by `raam.rs`'s path (§6), tail numbers, LODs, hangar still, front drawing, Arming art; Tel Nof parking spots | data difference over the Ra'am's pipeline | M |
| 3 Cockpit (the model built, 23 December 2026, era B) | era A or B (§3.1): A from Zaretto's front panel and TO 1F-15A-1's foldout; B ours after the 2024 photo; every control clickable or keyed; the HUD on its glass; the Jet list card | A: reuse of Zaretto plus the 3D cockpit machinery; B: new model, reused machinery | A: M; B: L |
| 4a Displays (built, 24 December 2026, §11.1 to 11.3) | the radar scope and the round warning scope with their own pages, the colour display's menu on the Ra'am's `mpd.rs` frame | adapted | M |
| 4b HUD, helmet, up-front (built, 24 December 2026, §11.4, §11.6) | `real_hud/f15.rs` on the 3D glass, DASH, the UFCD over `ufc/f15.rs` | data / adapted | S–M |
| 4c Radar, AIFF, data link (built, 24 December 2026, §11.1, §11.5) | the APG-63 row; the VSD's IFF; the data link | data | M |
| 4d EW (built, 24 December 2026, §11.2, §11.6) | the warning scope over `ews.rs`, the EL/L-8222 pod's jammer, chaff and flares; no MAW until sourced | data / adapted | S |
| 4e Navigation, Betty (built, 24 December 2026, §11.5, §11.6) | INS / GPS, TACAN, ILS; the F-15C's voice set | data | S |
| 5 Weapons and stores | the stations by TO 1F-15A-1, the CFT missile stations, a Python 4 and an EL/L-8222 record, the real loads of §2.3, the one-load rule on the loadout screen, presets and mission defaults | data | M |
| 6 Training (built, 24 December 2026, [../training.md](../training.md) §16.14) | the checklist and card from TO 1F-15A-1 (JFS start as the Ra'am's), the course's `f15c` jet at Tel Nof, its lessons and notebook pages | data difference over the course machinery | M |
| 7 Manuals and guides (the flight manual built, §7) | the Baz's flight manual after its outline is agreed; pilot guides only as planned with the user | the manuals' build | L |
| 8 Missions, campaign, front end (built, §8.1, §8.2) | Tel Nof's Scramble start, 133 / 106 Squadron CAP and strike flights in the campaign, the tower's calls | the campaign planner | M |
| later | the F-15D (two seats, the satcom dome; flown from the front); the F-15A/B | data difference | M |

## 10. What TO 1F-15A-1 says

The facts the cockpit, weapons, training and manual phases need, with the page of TO 1F-15A-1 with change 5[^to-a1-b7].
The manual covers the F-15A, B, C and D of the US Air Force up to 1986. **The IAF's upgraded jet may differ** in its
displays, its navigation set, its countermeasures, its radios and every item marked "after TO …" (a later modification).

### 10.1 The jet

| item | figure | page |
|---|---|---|
| span, length, height, track | 42 ft 10 in, 63 ft 9 in, 18 ft 8 in, 9 ft | 1-1 |
| operating weight, F-15A / B / C / D | 27,500 / 28,000 / 28,500 / 29,000 lb | A1-5 |
| with full internal fuel, F-15A / B / C / D | 39,000 / 39,500 / 42,000 / 42,500 lb | A1-5 |
| maximum weight | F-15A/B 56,000 lb; F-15C/D 68,000 lb | 5-7 |
| internal fuel, F-15C/D (JP-4) | 13,450 lb: tank 1 4,250, right feed tank 1,500, left feed tank 1,250, wings about 3,225 each | 1-15 |
| internal fuel, F-15A/B | 11,500 lb | 1-15 |
| a 610-gallon external tank; a conformal tank | 3,950 lb; 4,900 lb | 1-15 |
| the two conformal tanks with missile launchers | 2,349 lb empty, 11,980 lb full, drag index 4.0 | A1-5 |
| centre of gravity | forward limit 22 % MAC, 23 % with wing pylons and no conformal tanks; aft 29.0–29.9 % | 5-7 |

### 10.2 Stores

Bombs and external tanks hang on stations 2, 5 and 8 and on the conformal tanks (LCFT, RCFT); the limits by store are
fig. 5-6 (p. 5-11 to 5-14). Weights and drag indexes (p. A1-5; centreline / wing / wing with conformal tanks):

| item | weight, lb | drag index |
|---|---|---|
| AIM-9L/M; its adapter and launcher | 195; 79 | 2.1; 1.2 |
| AIM-7F/M | 510 | 1.8 |
| centreline pylon; wing pylon | 296; 345 | 3.3; 3.3 |
| 610-gallon tank | 320 empty, 4,285 full | 12.2 / 5.5 / 6.0 |
| MK-84 | 1,970 | 3.0 / 2.1 / 2.3 |
| GBU-10 | 2,053 | 10.5 / 7.5 / 8.2 |
| MK-82; Snakeye | 505; 550 | 1.6 / 1.2 / 1.3; 2.3 / 1.6 / 1.8 |
| multiple ejector rack (BRU-26A/A) | 523 | 15.2 / 11.3 / 12.4 |
| ALQ-119; ALQ-131 pod | 580 or 406; 659 | 6.0; 6.0 (estimated in the TO) |
| 940 rounds, live / spent | 531 / 249 | — |

The chaff and flare dispenser (ALE-45) came to US F-15Cs by a modification or on the production line from 83-0028. The
manual gives no count for the IAF's jets (open).

### 10.3 Engines, starter, fire

- **F100-PW-220:** a digital control (DEEC) with a backup mode (SEC). ENG CONTR OFF gives the backup mode: no
  afterburner, about 80 % rpm at most, the nozzle nearly closed (p. 1-4), about 80 % of military thrust (p. 3-16). The DEEC relights the afterburner by itself,
  three tries in about 12 s (p. 3-9). The PW-100 has EEC switches and a fuel flow switch HIGH / AUTO / LOW in its place.
- **Inlets:** ramp switches AUTO / EMERG, INLET lights. No automatic thrust departure prevention (ATDPS) is described.
- **Jet fuel starter (JFS):** two hydraulic accumulators; the handle pulled uses one, turned 45° and pulled uses both;
  READY within 10 s (15 s below 0 °F); engage for 90 s at most; it stops by itself when the second engine passes about
  50 % rpm, its switch staying ON. The start needs no external power (p. 1-7 to 1-9, 5-9). In the air it runs up to
  450 kt below 15,000 ft and 325 kt below 20,000 ft, under 120 kt below 10,000 ft (fig. 3-1, p. 3-15). No light: wait 30 s before another try (p. 3-2).
- **Start:** the right engine first; IDLE at 18 % rpm; the generator comes on line at about 44 % rpm (p. 2-6). The
  start's FTIT limit is 680 °C. A hot start shows as FTIT above 500 °C below 40 % rpm. With no light-off in 30 s:
  throttle OFF, 10 s of windmilling, IDLE again (p. 3-4).
- **Fire:** L and R ENG FIRE PUSH lights, an AMAD FIRE PUSH light, one bottle, a DISCHARGE / TEST switch. Drill: push the
  light, throttle OFF, DISCHARGE (p. 3-2, 3-17).

### 10.4 Fuel system (p. 1-9 to 1-18)

Two feed tanks, one for each engine. FUEL LOW comes from sensors at 960 lb (right) and 540 lb (left). A bingo bug sets
BINGO FUEL. The dump at the right wing tip stops at the bingo setting. External transfer: WING / CTR or CONF; the
conformal tanks: STOP / NORM, and an emergency transfer switch L / NORM / R. A slipway receptacle for the boom.

### 10.5 Electrics and hydraulics

- **Two AC generators**, each able to carry everything; L and R GEN OUT lights. The emergency generator runs on the
  utility hydraulic system, its switch AUTO / MAN / ISOLATE. Lights EMER BST ON and BST SYS MAL. External power NORM / OFF
  / RESET; RESET establishes it. A failed generator may come back when its switch is cycled (p. 3-23). Five ground power switches: 1, 2, 3, 4 and CC (the F-15E has seven) (p. 1-18A to 1-21).
- **Three hydraulic systems**, 3,000 psi: PC1, PC2 and utility, each with circuits A and B and reservoir level sensing.
  Normal 2,750–3,250 psi, 3,400 at most (p. 1-22, 5-3). A failure of utility circuit A is the only single one that needs
  the pilot's hand: the emergency gear and brake handles (p. 3-30). Resetting MASTER CAUTION puts the HYDRAULIC light out
  (p. 1-22).

### 10.6 Gear, flaps, speed brake (p. 1-22 to 1-25)

- The gear warning sounds below 10,000 ft and 200 kt in a descent over 250 ft/min with the gear up. An emergency gear
  handle; an emergency brake and steering handle; anti-skid NORM / PULSER / OFF; steering ±15°, ±45° with the
  manoeuvring button; an arresting hook.
- The flap switch is up or down; the flaps blow up at about 250 kt and return at about 240 kt. The speed brake
  retracts by itself above about 25 units of angle of attack.

### 10.7 Flight controls and autopilot (p. 1-26 to 1-31)

- Hydromechanical controls with a three-axis, dual-channel control augmentation (CAS), one switch an axis. Pitch and
  roll ratio switches AUTO / EMERG; pitch trim compensator; aileron-rudder interconnect; a rudder limiter above Mach
  1.5; a T/O TRIM button. The F-15C has no fly-by-wire and no limiter of load factor or angle of attack.
- The autopilot holds attitude (±45° of pitch, ±60° of roll) and altitude, and leaves above +4 g or below 0 g. It has
  no coupled steering and no radar altitude hold. No terrain following.
- **Warnings:** a tone at about 30 units with the gear down; a departure tone from 30°/s of yaw, at its fastest at 60°/s.
- **After TO 1F-15-655,** the overload warning system: a 900 Hz tone at 85 % (4 a second) and 92 % (10 a second) of the
  limit, "OVER G, OVER G" at 100 % (p. 1-57).
- **After TO 1F-15-857,** a voice: ENGINE FIRE LEFT / RIGHT, AMAD FIRE, FTIT OVERTEMP (above 1,000 °C), BINGO FUEL, FUEL
  LOW.

### 10.8 Limits (section V)

| limit | figure | page |
|---|---|---|
| speed, clean (PW-220) | 800 KCAS to about 35,000 ft, then Mach 2.3; Mach 2.5 for 1 minute | 5-8 |
| speed with conformal tanks | 700 KCAS or Mach 2.0 | 5-8 |
| load factor without the overload warning system | +7.33 g to 37,400 lb, 6.1 at 45,000, 5.5 at 50,000, 4.55 at 60,000, 4.0 at 68,000 lb; −3 g; rolling 5.8 falling to 3.3 | 5-10 |
| gear down | 300 kt at up to 1.25 g, clean or with missiles; 250 kt and 2 g with any load | 5-9 |
| flaps down | 250 kt, 3 g | 5-9 |
| negative g | 10 s | section V |
| angle of attack | 30 units with an asymmetric load over 600 lb, wing stores or the gear down | section V |
| canopy open | 60 kt, the wind included | 5-9 |

### 10.9 Flying it (sections II and VI)

- **Take-off:** half aft stick at 120 kt to 10° of pitch, 12° for the shortest run. Climb at 350 kt, then Mach 0.90 in
  military power or 0.95 in maximum. Cruise at 12 units, endurance at 14.5; holding 250 kt, penetration 300 kt.
- **Landing:** on speed at 20–22 units; 13° of pitch for the aerodynamic brake, 15° at most (the tail).
- **High angle of attack:** buffet at about 18 units; no departure was met below 30 units; the full stall is above 45
  units at 100 kt or less. Built: [flight-model.md](../flight-model.md) §9.28.
- **Out of control:** controls neutral, throttles to military if in afterburner. A spin: full lateral stick with the
  yaw. Eject by 10,000 ft above the ground (p. 3-10). The seat's envelope is 0–600 kt.

### 10.10 Air, oxygen, lights, alignment

- **Air conditioning (p. 1-39 to 1-42):** the air source knob BOTH / L ENG / R ENG / OFF; cabin temperature AUTO /
  MANUAL / OFF with a knob; an emergency vent handle that dumps the pressure when turned 45° and gives ram air when
  pulled; anti-fog NORMAL / HOT / COLD; windshield anti-ice; engine anti-ice ON / OFF / TEST. Lights ECS, L and R BLEED
  AIR, WINDSHLD HOT, INLET ICE. The seat is the ACES II.
- **Oxygen (p. 1-55, 1-56):** liquid oxygen, supply ON / OFF, NORMAL / 100 %, EMERGENCY / NORMAL / TEST MASK; 55–90 psi;
  OXY LOW below 2 litres on a single-seat jet (4 on a two-seat). The two-seater's gauge is singled out for reading to
  10 litres, so the single-seater's holds 5 (inferred). A 10-minute emergency bottle.
- **Lights (p. 1-54):** a LDG / TAXI switch that needs the nose gear down; dimmers for the flight, engine and auxiliary
  instruments and both consoles; storm flood; a utility light; a lamp test.
- **Inertial navigation (p. 3-5, 3-6):** OFF / STOR / GC / INS; gyrocompass alignment 9½ to 14 minutes, stored heading about
  3 (p. 2-17). The jet stays still during it. The IAF's jets navigate with a GPS-aided set (§2.2), whose alignment is open.

### 10.11 Emergencies (section III)

| case | action or figure | page |
|---|---|---|
| engine failure on take-off | military power on the other should sustain flight | 3-8 |
| abort | IDLE, brakes, hook | 3-8 |
| stall, stagnation | IDLE (military if in afterburner); FTIT still rising: OFF and restart; above 1,000 °C the engine is damaged | 3-11 |
| air start, PW-220 | 30–50 % rpm, FTIT below 800 °C; at least 12 % rpm (up to 450 kt to regain it) | 3-12, 3-13 |
| both engines out | 350 kt keeps 12 % rpm; 210 kt glide with the JFS | 3-12, 3-13 |
| air start on the JFS | begin below 45 % rpm, at 200 kt or more, the centreline store dropped; engage the JFS only below 30 % rpm (above, its shaft may shear) | 3-13 |
| INLET light | EMERG, throttle not below MIL above Mach 1.0, below Mach 1.0, +4 / −1 g above Mach 0.95 | 3-14 |
| smoke | 100 % oxygen, the vent handle below 25,000 ft, generators off with EMER GEN at MAN | 3-18 |
| oil pressure | below 8 psi: IDLE; 0 or 100 psi: OFF | 3-19 |
| boost pump failure | descend; military power for 3 minutes at least | 3-20 |
| transfer failure | below 3,500 lb/h an engine, 250 kt | 3-21 |
| both generators out | the emergency generator runs the essential systems; the HUD is blank; with no generator at all the standby attitude reads for 9 minutes | 3-23, 3-24 |
| pitch ratio at EMERG | below 250 kt, a flat approach at 18 units | 3-25 |
| emergency gear extension | on the JFS accumulator's pressure | 3-32 |

The emergency power tables are figs. 3-5, the hydraulic diagram fig. 3-2 and the light tables the end of section III.

## 11. The displays and avionics as built

The Baz flies the Ra'am's avionics code with its own data: `displays`, `radar`, `ews`, `jammer` and `warnings` in
`modern-iaf/data/planes/f15c.json`. No public source shows a page of the upgraded displays except one page of the
up-front display. So each page is marked: **sourced** (a photo, TO 1F-15A-1 or its maker shows it) or **inferred** (it
follows the Ra'am's or the US F-15C's).

### 11.1 The radar scope

The old scope is kept in the upgraded cockpit (§3.3). It shows one picture, the radar's, on its whole wide glass
(`shared/cockpit/f15/vsd.gd`), and has no push buttons.

- **Sourced:** the scope, its sunshade and its SYM, BRT and CONT knobs.
- **Inferred:** the picture: the F-15I's air-to-air format, with the mode in the middle of the foot
  ([../../../docs/real-mfd.md](../../../docs/real-mfd.md) "VSD").
- **The radar** is the F-15's mode table with a detection range of 135 km (§5) and the shared radar controls. The
  radar panel's knobs set the range scale (10 to 160 NM), the bars (1, 2, 4), the width (10, 30, 60 degrees either
  side), the frame store and the search mode. **Open:** the panel's SPL and CONTR positions. No air-to-ground radar
  page: no source shows that the Baz maps.

### 11.2 The round warning scope

`shared/cockpit/f15/rwr.gd`, green on black, inside the round glass: a ring of 12 ticks, an inner ring and a cross.

- A radar is its code at its bearing; the nearer the middle, the stronger the threat. An aircraft's has a hat, a new
  one a half circle, the first in priority a diamond, a launch a flashing circle.
- An open X in the middle is the jammer: flashing on standby, steady while it works.
- **Inferred:** the page (real-mfd.md "TEWS display"). **No missile approach warner:** no source shows one on the
  F-15C ([missile-warning.md](missile-warning.md)).

### 11.3 The colour display

The lower left display has 20 push buttons and a menu (`mpd.rs` `Fit`).

| page | basis |
|---|---|
| ARMT, armament | sourced: the format's name and the stations L, LC, C, RC, R (TO 1F-15A-1, jets 84-0001 and up); the drawing is the Ra'am's |
| BIT, DTM | the names sourced (the same menu); the drawings the Ra'am's; BIT leaves out what the F-15C lacks (LANTIRN, radar altimeter) |
| ADI, HSI, TSD (moving map) | inferred from the Ra'am's |

The WPN page of the same menu is **open**: the TO names it and does not show it. Cautions are lamps in this jet, not
lines on a display. The mechanical HSI has its compass card, course arrow with deviation bar, heading marker and
bearing pointer.

### 11.4 The up-front control display

`crates/iaf-avionics/src/ufc/ufcd.rs` holds the pages, `shared/cockpit/f15c_ufcd.gd` draws them.

- **Sourced** (the maker's picture[^ufcd]): the radio page's layout and colours; the keypad with its Hebrew and Latin
  letters, the point and the minus key; the INS knob's words OFF, STORE and GC; the marks on the three rockers
  beside it (sun, half disc, wave).
- **Inferred:** the point key enters the decimal point; the sun rocker is the display's brightness; the INS knob's
  half-hidden fourth word is NAV, and two more positions (IFA, ATT) have no word.
- **Inferred:** the other pages. They hold the Ra'am's up-front controller's items (navigation, IFF, TACAN, ILS, data
  link, INS and GPS) in the same layout, without the autopilot, terrain following, JTIDS, radar altimeter and A/G
  delivery lines (the F-15C has none of these). The four corner knobs work the two radios' channels and volumes.
- **Letters:** LNG, then a digit, types the Latin letter printed on the key: 2 N, 4 W, 5 A, 6 E, 7 R, 8 S, 9 B. The
  minus key types a minus sign (inferred). No key has an M, so a markpoint is entered by its number, 26 to 30.
- The two right keys under the glass, the half disc and wave rockers, and the three rockers below the colour display
  only move: **open**, no source says what they do.

### 11.5 The panels

`f15c_status.json` says what each control does. The radios, IFF, ILS, TACAN, compass, interrogator and data link
panels work the same systems as the up-front display. The steering knob (NAV, TCN, ILS/NAV, ILS/TCN) picks what the
HUD and the HSI steer to. A UHF channel, mode or frequency knob turned leaves the guard channel.

These controls only move, each for its own reason (**open**):

- **No source shows the legend or the use:** the navigation keypad, the recorder, the second data link switch, the
  switch under MASTER ARM and the attitude indicator's right knob.
- **The built-in test panel:** TO 1F-15A-1 (p. 1-58A) names a select knob and an initiate button, and the photos do not
  show this panel's positions. The tests run from the colour display's BIT page.
- **The sim has nothing for them to change:** the attitude indicator's pitch trim and the UHF antenna switch.

### 11.6 HUD, helmet and warfare

- **HUD:** the F-15A/C's ([../../../docs/real-hud.md](../../../docs/real-hud.md)) without the F-15E's target designator
  from a pod, laser and terrain-following symbols. The load factor shows in tenths in every mode except VI (TO
  1F-15A-1). The steering source's name is in the navigation window. The scales are fitted to the
  Baz's own glass (`Inset`, `ScalesY`, `ScalesHalf`, `RowsY` in the layout `modern-iaf/data/planes/f15c/cockpit/cockpit.json`; `Fit` in
  `real_hud/f15.rs`): further in from the sides, higher, and three quarters of their height on the original game's
  glass, so that a five-digit altitude, the heading and the text rows stay on the glass and over the camera's box. The
  order of the symbols is the flight manual's.
  - The text rows stand clear of the lower pane's two edges, which cross the view: three rows between them, and a
    fourth under the lower one for `GSUP` / `GSDN`, `IN RNG` and `TMR`. TO 1F-15A-1 shows no air-to-air HUD, so the
    last two's place is ours.
  - With the gear down the AoA scale's numbers stand outboard of its line, and it takes the lower 0.62 of the airspeed
    scale, as fig. 1-15 draws it.
  - The ladder's angles, the velocity vector and the gun cross keep their true scale. The ladder's bars and the horizon
    line end inside the scales, at 0.50 and 0.75 of the scales' distance from the centre, as TO 1F-15A-1 figs. 1-14 and
    1-15 (pp. 1-71, 1-72) draw them. A bar's number that would lie on the AoA scale's numbers or on a row is left out
    (inferred: the figures show no such case).
  - In level flight the 5° dive bar lies at or under the glass's foot, 6.6° under the eye's level. **Open:** the real
    HUD's field of view; TO 1F-15A-1 gives no figure.
  - `test_f15c_avionics.gd` checks every mode at its widest values from the seat.
- **Helmet:** the DASH[^twz-f15d], as the shared helmet code draws it.
- **Jammer:** the EL/L-8222 pod's. It works only while the pod hangs on the jet, the player's or an AI jet; its
  strength is the Ra'am's (inferred: no figure is public).
- **NCTR and EWWS:** none, so the COOLIE switch inboard does nothing. **Open:** TO 1F-15A-1 (p. 1-6) gives every F-15C
  an EWWS enable switch and some an NCTR enable switch; the photos of the Baz show neither.
- **Overload warning system:** none, **open**. TO 1F-15A-1 (p. 1-57) gives its tones, its voice and the g limit on the
  HUD, for jets after TO 1F-15-655, and figs. A9-8 and A9-9 the limit itself. No source says that the IAF's jets have
  the modification.
- **Autopilot:** no steering mode is coupled to it (`autopilot.coupled` in the definition): TO 1F-15A-1 (p. 1-31) has
  attitude hold and altitude hold only. The A key's level and route modes are the game's, as on every jet.
- **Interrogator, chaff and flares:** the shared ones; the counts are inferred (§5).
- **Sparrows:** ready with a tank or the conformal tanks on (§2.3).
- **Navigation:** INS aided by GPS[^twz-f15d][^hamichlol], so the position does not drift.
- **Voice:** engine fire left and right, AMAD fire, FTIT overtemperature, bingo fuel, fuel low (§10.7). The AMAD
  fire and the overtemperature come from their emergencies ([flight-model.md](../flight-model.md) §9.29).
- **One seat:** no page, call or voice comes from a second crew member.

Tests: `modern-iaf/tests/test_f15c_cockpit.gd` and `test_f15c_avionics.gd`.

[^iaf-baz]: Israeli Air Force, the F-15 Baz's page, second-hand from a search engine's quote (the site refuses automated
    access), read 23 December 2026: https://www.iaf.org.il/185-he/IAF.aspx
[^iaf-mag]: Israeli Air Force magazine, article naming "Baz 2025", February 2011, second-hand from a search engine's
    quote, read 28 December 2026: https://www.iaf.org.il/5674-36252-he/IAF.aspx
[^iaf-106]: Israeli Air Force, 106 Squadron's page, second-hand from a search engine's quote, read 28 December 2026:
    https://www.iaf.org.il/4968-33514-he/IAF.aspx
[^iaf-2018]: Israeli Air Force, article of December 2018, second-hand from a search engine's quote, read 28 December
    2026: https://www.iaf.org.il/4474-50271-he/IAF.aspx
[^globes-2009]: Globes (Hebrew), 25 July 2009: https://www.globes.co.il/news/article.aspx?did=1000483786
[^km-enduring]: Key Military, "Enduring Baz", second-hand from a search engine's quote:
    https://www.keymilitary.com/article/enduring-baz
[^km-throttle]: Key Military, "Eagle at Full Throttle", second-hand from two search quotes; the link is not
    recorded.
[^calcalist]: Calcalist (Hebrew), second-hand from a search engine's quote:
    https://www.calcalist.co.il/local_news/article/r1bngvnqk
[^id-106]: Israel Defense, 106 Squadron's commander, 22 February 2018: https://www.israeldefense.co.il/node/33172
[^id-unit22]: Israel Defense, on a Baz at Unit 22, about 2020: https://www.israeldefense.co.il/node/42703
[^maariv-2025]: Maariv (Hebrew), 23 September 2025: https://www.maariv.co.il/news/military/article-1235356
[^ast-inst]: Astronautics (Israel), "Cockpit instruments", archived 20 January 2012:
    https://web.archive.org/web/20120120045136/http://www.astronautics.co.il:80/air/cockpit-instruments
[^ast-old]: Astronautics (Israel), "Avionics displays", archived 6 January 2020:
    https://web.archive.org/web/20200106152740/http://astronautics.co.il/air/avionics-displays
[^ast-new]: Astronautics (Israel), "Displays", archived 15 August 2020:
    https://web.archive.org/web/20200815141611/https://www.astronautics.co.il/displays
[^fg-1999]: Flight International, "F-15 radar", September 1999:
    https://www.flightglobal.com/archive/1999/09/f-15-radar/
[^fedreg]: US Federal Register, "Arms Sales Notification", 18 November 2025, second-hand:
    https://www.federalregister.gov/documents/2025/11/18/2025-20065/arms-sales-notification
[^milavia]: MilAvia, "Blue Flag 2019", November 2019: https://milavia.net/specials/blue-flag-2019-israel/
[^jns]: JNS, on Blue Flag 2019:
    https://www.jns.org/israels-blue-flag-international-air-force-drill-was-most-advanced-to-date/
[^sld]: SLDinfo, "Blue Flag 2019: most advanced to date", November 2019:
    https://sldinfo.com/2019/11/blue-flag-2019-most-advanced-to-date/
[^fr1536]: US Federal Register 80 FR 31582, 3 June 2015, Transmittal No. 15-36 (the link as [../../../docs/f15i.md](../../../docs/f15i.md) records it):
    https://www.govinfo.gov/content/pkg/FR-2015-06-03/pdf/2015-13478.pdf
[^dsca24]: Congressional Record S5919, printing DSCA transmittal 24-01 of 13 August 2024 on 10 September 2024:
    https://www.congress.gov/118/crec/2024/09/10/170/140/CREC-2024-09-10-pt1-PgS5919.pdf
[^isr9x]: US Federal Register, 23 July 2014, printing arms sales notification 14-21 (the link as
    [../../../docs/real-weapons.md](../../../docs/real-weapons.md) records it):
    https://www.govinfo.gov/content/pkg/FR-2014-07-23/pdf/2014-17308.pdf
[^gao-1989]: US General Accounting Office, report NSIAD-90-3, pp. 4 and 5, 26 October 1989:
    https://www.gao.gov/assets/nsiad-90-3.pdf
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
[^kan-832]: Kan 11, news report with jet 832's pilot, 7 April 2023, 0:36 to 0:41: <https://www.youtube.com/watch?v=SzkGNsnanFo>.
[^commons-2021]: Wikimedia Commons, "Isaac Herzog in Tel Nof IAF base, October 2021 (GPOABG 6950).jpg", CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Isaac_Herzog_in_Tel_Nof_IAF_base,_October_2021_(GPOABG_6950).jpg>.
[^commons-2024]: Wikimedia Commons, "Israeli attacks on Yemen, September 2024. XXIII.jpg", CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen,_September_2024._XXIII.jpg>.
[^idf-sim]: IDF, film of the F-15 simulator, published 20 January 2026 (the filming date is not given), 0:07, 0:24 and
    0:33: <https://www.youtube.com/watch?v=OOmnbm2aFkU>.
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
[^avi-0228]: The Aviationist, "Israel, US attack Iran", 28 February 2026 (G. Plopsky's reading of a still of an IDF
    video): https://theaviationist.com/2026/02/28/israel-us-attack-iran/
[^mako-base]: mako, the interview with Tel Nof's commander, 6 March 2026 (Hebrew):
    https://www.mako.co.il/pzm-magazine/Article-975bab4c1d1cc91026.htm
[^jdn-telnof]: JDN, Tel Nof's commander on the strikes, 5 March 2026 (Hebrew): https://www.jdn.co.il/news/2600148/
[^ynet-106]: Ynet, on 106 Squadron, 6 March 2026: https://www.ynet.co.il/news/article/yokra14698874 (Hebrew),
    https://www.ynetnews.com/magazine/article/h19w5fj5we (English)
[^toi-0307]: The Times of Israel, 7 March 2026:
    https://www.timesofisrael.com/israel-pounds-iran-missile-sites-as-tehran-fires-back-repeated-salvos/
[^inn-bar]: Israel National News, an opinion piece, 15 March 2026 (Hebrew): https://www.inn.co.il/news/692272
[^kikar-133]: Kikar HaShabat, 19 June 2025 (Hebrew): https://www.kikar.co.il/security-news/sy2fa4
[^avi-ia]: The Aviationist, "Israel Signs Contract for 25 F-15IA Aircraft", 1 January 2026, second-hand from a search
    engine's quote: https://theaviationist.com/2026/01/01/israel-25-f-15ia-deal/
[^fg-2009]: A. Egozi, Flight International, "Israel looks to F-15C/D upgrade", 15 October 2009:
    https://www.flightglobal.com/israel-looks-to-f-15c/d-upgrade/89552.article
[^mako-telnof]: N12 (mako), on Tel Nof's F-15 squadrons on the night of 13–14 April 2024, second-hand from a search
    engine's quote ([../campaign-plan.md](../campaign-plan.md)):
    https://www.mako.co.il/pzm-soldiers/Article-d7a825f848b4191026.htm
[^c-673]: IDF Spokesperson's Unit, "2024-10-26 Israeli strikes on Iran, F-15C -673 before the attack.jpg", CC BY-SA
    3.0: https://commons.wikimedia.org/wiki/File:2024-10-26_Israeli_strikes_on_Iran,_F-15C_-673_before_the_attack.jpg
[^c-802-side]: D. Vardi (דוידי ורדי), "PikiWiki Israel 77274 f15 quotbazquot.jpg" (802 from the left, both fins), uploaded
    11 April 2019, CC BY 2.5: https://commons.wikimedia.org/wiki/File:PikiWiki_Israel_77274_f15_quotbazquot.jpg
[^c-802-nose]: MathKnight, "IAF-F-15C-Baz--Independence-Day-2017-Tel-Nof-IZE-082.jpg", "-084.jpg" and "-086.jpg", 2 May
    2017, CC BY 4.0: https://commons.wikimedia.org/wiki/File:IAF-F-15C-Baz--Independence-Day-2017-Tel-Nof-IZE-084.jpg
[^c-673-above]: D. Vardi (דוידי ורדי), "PikiWiki Israel 77380 baz.jpg" (673 from above), uploaded 11 April 2019, CC BY
    2.5: https://commons.wikimedia.org/wiki/File:PikiWiki_Israel_77380_baz.jpg
[^c-810]: A. Wilson, "McDonnell Douglas F-15C-27-MC Eagle (Baz) ‘810’ (48643730588).jpg", 28 August 2019, CC BY-SA 2.0:
    https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-27-MC_Eagle_(Baz)_‘810’_(48643730588).jpg
[^c-818]: A. Wilson, "McDonnell Douglas F-15C-28-MC Eagle (Baz) ‘818’ (48644369646).jpg", 28 August 2019, CC BY-SA 2.0:
    https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-28-MC_Eagle_(Baz)_‘818’_(48644369646).jpg
[^c-583]: A. Wilson, "McDonnell Douglas F-15C-36-MC Eagle (Baz) ‘583’ (48644374547).jpg", 28 August 2019, CC BY-SA 2.0:
    https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-36-MC_Eagle_(Baz)_‘583’_(48644374547).jpg
[^c-560]: O. Rozen, "RamatDavid 020517 Eagle 01.jpg", 2 May 2017, CC BY-SA 4.0:
    https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Eagle_01.jpg
[^c-689]: A. Agronov, IDF Spokesperson's Unit, "Joint course of the 133rd Squadron and the ATC division. I.jpg", July
    2020, CC BY-SA 3.0: https://commons.wikimedia.org/wiki/File:Joint_course_of_the_133rd_Squadron_and_the_ATC_division._I.jpg
[^c-280]: IDF Spokesperson's Unit, "Israel 75th Independence Day - Israeli Air Force Fly By LXVII.jpeg" (from below), 26
    April 2023, CC BY-SA 3.0: https://commons.wikimedia.org/wiki/File:Israel_75th_Independence_Day_-_Israeli_Air_Force_Fly_By_LXVII.jpeg
[^c-lion]: IDF Spokesperson's Unit, "Operation-Roaring-Lion-0002.jpg" (the number blurred), 4 March 2026, CC BY-SA 3.0:
    https://commons.wikimedia.org/wiki/File:Operation-Roaring-Lion-0002.jpg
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
[^isradecal]: IsraDecal Publications, *Aircraft of the Israeli Air Force 5: F-15 Baz*, the photo walk-around on
    pp. 118 to 123 (front cockpit 118 and 119, rear 122 and 123), the names' photos and captions (pp. 46, 74 to 100), the
    kill board (pp. 116 and 117). Copyright: a reference only. Read 23 and 24 December 2026:
    https://archive.org/details/F-15BAZ
[^dor]: A. Dor (עמוס דור), "מספרי וכינויי מטוסי הבז בחיל האויר" (the numbers and names of the IAF's Baz jets, from his
    own photo collection), 2017: https://www.iafe.net/pdf/f15names.pdf
[^israd129]: IsraDecal Studio, instructions of decal sheet IAF-129, "F-15A/B/C/D Baz, Iron Swords War", 2024, with photos
    by S. Finkelman and others. Copyright: a reference only:
    https://www.isradecal.com/_files/ugd/ddb4b4_629901b10aa348a6ace9f71ec3ce7fac.pdf
[^c-658]: O. Rozen, "Hatzerim 280616 Baz 01.jpg", 28 June 2016, CC BY-SA 4.0: https://commons.wikimedia.org/wiki/File:Hatzerim_280616_Baz_01.jpg;
    Ynhockey, "F-15A-658-IAF.jpg", 24 May 2007, CC BY-SA 3.0: https://commons.wikimedia.org/wiki/File:F-15A-658-IAF.jpg
[^c-678]: IDF Spokesperson's Unit, "RAF Commander Completes First Israel Visit, March 2021. II.jpg", 18 March 2021, CC
    BY-SA 3.0: https://commons.wikimedia.org/wiki/File:RAF_Commander_Completes_First_Israel_Visit,_March_2021._II.jpg
[^c-681]: K. Cope, US Air Force, "Blue Flag November 2019 (191106-F-YU906-0018).jpg", 6 November 2019, public domain:
    https://commons.wikimedia.org/wiki/File:Blue_Flag_November_2019_(191106-F-YU906-0018).jpg
[^c-689-2]: A. Agronov, IDF Spokesperson's Unit, "Joint course of the 133rd Squadron and the ATC division. II.jpg", July
    2020, CC BY-SA 3.0:
    https://commons.wikimedia.org/wiki/File:Joint_course_of_the_133rd_Squadron_and_the_ATC_division._II.jpg
[^c-698]: US Embassy Tel Aviv, "Blue Flag 2015. October 26, 2015 (22123777804).jpg", CC BY 2.0:
    https://commons.wikimedia.org/wiki/File:Blue_Flag_2015._October_26,_2015_(22123777804).jpg
[^c-810l]: D. Vardi (דוידי ורדי), "95432 ampquotbazampquot fighter plane PikiWiki Israel.jpg", uploaded 23 December 2019,
    CC BY 2.5: https://commons.wikimedia.org/wiki/File:95432_ampquotbazampquot_fighter_plane_PikiWiki_Israel.jpg
[^c-840r]: US Embassy Tel Aviv, "Enhancing Partnerships at Blue Flag 2017 (38405395226).jpg", 14 November 2017, CC BY
    2.0: https://commons.wikimedia.org/wiki/File:Enhancing_Partnerships_at_Blue_Flag_2017_(38405395226).jpg
[^c-667r]: K. Cope, US Air Force, "Blue Flag November 2019 (191105-F-YU906-0398).jpg", 5 November 2019, public domain:
    https://commons.wikimedia.org/wiki/File:Blue_Flag_November_2019_(191105-F-YU906-0398).jpg
[^c-695m]: Bukvoed, "F-15A-hatzerim-2.jpg" and "F-15A-hatzerim-3.jpg" (both sides), 3 March 2006, CC BY 2.5:
    https://commons.wikimedia.org/wiki/File:F-15A-hatzerim-3.jpg
[^ah-695]: AirHistory.net, the photos of 695 in 133 Squadron's markings; the site refuses automated access, so its
    captions are second-hand: https://www.airhistory.net/registration/695
[^c-raam232]: O. Rozen, "Hatzerim 240613 Raam.jpg", June 2013, CC BY-SA 3.0: https://commons.wikimedia.org/wiki/File:Hatzerim_240613_Raam.jpg
[^ufcd]: Astronautics Corporation of America, "Up Front Control Display", product page, picture and sheet, read
    23 December 2026 (the brochure file's own date is 29 May 2019). Copyright: a reference only: https://www.astronautics.co.il/up-front-control-display-ufcd
[^baz-pca]: NASA, "F-15 PCA (Propulsion Controlled Aircraft) simulation cockpit (EC90-227-1).jpg", public domain:
    https://commons.wikimedia.org/wiki/File:F-15_PCA_(Propulsion_Controlled_Aircraft)_simulation_cockpit_(EC90-227-1).jpg
[^c-stick]: Senior Airman J. Linzmeier, USAF, photo 160422-F-GR156-141, an F-15C's cockpit over the left sill, Kadena,
    22 April 2016, public domain: https://commons.wikimedia.org/wiki/File:44th_FS,_18th_OSS_provide_STEM_education_160422-F-GR156-141.jpg
[^c-nmusaf]: USAF, photo 150817-F-IO108-010, the F-15A cockpit at the National Museum of the United States Air Force,
    17 August 2015, public domain (a US government work), as carried by TWZ:
    https://www.twz.com/wp-content/uploads/2024/01/11/150817-F-IO108-010.jpg
