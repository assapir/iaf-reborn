# Modern IAF: status

What works and what is open, by work item ([plan.md](plan.md)). Newest first.

## Works
- **The Adir's paint after photos (2026-12-31; [../../docs/f35i.md](../../docs/f35i.md) §5.1):** one even matte coating
  from nose to tail, lighter tape along the joints and in zigzags on the back, the ladder's and the latched doors, the
  rescue and DANGER print, the refuelling marks, white gear legs and black tyres. The number and the badge are as
  before. Test: `modern-iaf/tests/test_real_look.gd`. Open: the squadron's fin art of today has no free source.
- **The Baz's paint after photos (2026-12-31; [research/f15baz.md](research/f15baz.md) §6.1):** 802 wears the two greys
  in their real course, its rescue marks, canopy print, screwed panels, vents, the bare band on the intakes and the bare
  metal round the engines, with relief and shine maps. The roundel's blue on both F-15s is measured on seven jets
  ([../../docs/f15i.md](../../docs/f15i.md) §7.1). Tests: `cargo test -p iaf-tools baz`,
  `modern-iaf/tests/test_baz_model.gd`. The conformal tanks
  carry no print: they move between jets and no photo shows any on 802. Open, for want of an openly licensed photo:
  802's right side up close.
- **The Barak's paint and the jets' pods after photos (2026-12-31;
  [../../docs/aircraft-models.md](../../docs/aircraft-models.md) §1.7, §5.7):** the F-16D wears 034's camouflage, its
  faded colours, stencils, screwed panels and vents, and its number on the intake in blue. The Litening, the LANTIRN
  navigation pod and the Pathfinder have their latches, covers, windows and labels, in blue-grey. The Ra'am's pods are the same models on their real pylons, in flat tones
  ([../../docs/f15i.md](../../docs/f15i.md) §7.1), and the Baz's EL/L-8222 has its joints and screws. Tests:
  `tests/godot/test_detailed_models.gd`, `test_sufa_model.gd`. Open: the left wing's top is the Sufa's
  pattern, for no photo shows a Barak's.
- **The joystick's full precision for roll and pitch (2026-12-30; [../../docs/controls.md](../../docs/controls.md)
  §5.2):** the flight model gets the stick as it is after the dead zone and the curve, not in whole per cents. The 1998
  game keeps its whole numbers. `test_joy_hotplug.gd`, `test_devices.gd`. Open: whether the T.Flight Hotas X reports
  every raw step just past its centre.
- **The Sufa's paint after photos (2026-12-30, the user: "less painted and more real"; [../../docs/f16i.md](../../docs/f16i.md)
  §8.1):** the camouflage every Sufa wears, its faded colours, the stencils, panels, screws and vents, and the F-16's
  370 and 600 gal wing tanks with their joints and marks (Modern IAF's; the 1998 game keeps its tanks). Test: `tests/godot/test_sufa_model.gd`.
- **The targets look like themselves (2026-12-30; [data-formats.md](data-formats.md) §4, §5.2,
  [campaign-plan.md](campaign-plan.md) §16.10):** the F-16 and MiG-29 hulks are derelict; the moving target is a sled
  on a cable behind a tractor; the Ovda range has its scoring rings on the ground and strafe panels; the convoy's wheels
  and tracks turn; the air force command centre and the Khojir and Isfahan plants have models of their own, and the
  town's buildings keep off the ground of every campaign building. The Khojir plant's aim point is its middle hall; the
  other aim points, the hit rules and the scoring are unchanged. The Khojir and Isfahan plants' own places and every
  height are inferred. Checked by `modern-iaf/tests/test_range.gd`, `test_convoy.gd` and `test_campaign_buildings.gd`.
- **Chaff, missile smoke, the Adir's warnings and nozzle, the F-16s' pitch ladder (2026-12-30; [weapons.md](weapons.md)
  §2, [../../docs/real-hud.md](../../docs/real-hud.md), [../../docs/f35i.md](../../docs/f35i.md) §5.1):** chaff is a
  cloud of small glinting strips; the missile smoke is soft up close and where it meets the ground; the helmet's
  missile warnings never print on each other or on the heading tape; a hung store reads from the seat (`HUNG STA 3` on
  the SMS); the nozzle is matte brown grey; on the Barak and the Sufa the ladder's bars and numbers stay inside the
  scales. Tests: `fx.rs`, `real_hud/f16.rs`, `real_hud/f35.rs`.
- **A lost sound device is a normal event (2026-12-30, the user: "fix the base problem"; [sound.md](sound.md) §1.14,
  [front-end.md](front-end.md) §11):** the flight loads on, the radio and its subtitles keep the flight's time without
  sound, and the engine, the radio and the music are back with the device. Godot's two limits: a game started with no
  device stays silent until its next start, and so does one whose driver thread ends on another Windows error.
- **Smoke, hot brakes, engine stalls and wakes in every jet (2026-12-30; [flight-model.md](flight-model.md) §9.20,
  §9.29, §9.30, [training.md](training.md) §15):** smoke in the cockpit of the F-16s and the F-35I, cleared by each
  jet's own controls; brakes that smoke, let their tyres down and burn after a heavy or fast stop, with the ground
  crew's calls; an engine that stalls out of control by its type's throttle rule; the wake of the tanker and of the
  other jets, a bump and a roll held under 5 m/s and 34° a second. Inferred: the F-35I's figures, the wheel fire's
  energy, the stall's angles and the wake's ageing. The AI's jets and the autopilot's loops feel no wake and have no
  hot brakes. The wheel's fire crew is a radio call: no fire engine is drawn.
- **Control towers, gun flashes and water hits (2026-12-30, the user: no "leftovers";
  [base-furniture.md](base-furniture.md) §2.1 and §5, [weapons.md](weapons.md) §2):** Hatzerim, Ramat David and Tel Nof
  have a control tower, each shaped after photos of its own, at an invented place. The ZSU-23-4 and the AI jets' guns
  show a muzzle flash. A hit on water throws up a column of water that falls back, with spray and foam. Test:
  `test_gunfire_water.gd`. Open: the ground crew; the towers of Ramon and Nevatim are plain shapes.
- **The S-300 and the Tor launch straight up (2026-12-29; [../../docs/ai.md](../../docs/ai.md) §15.1,
  [../../docs/real-weapons.md](../../docs/real-weapons.md) §2.7):** the missile turns over a few hundred metres up and
  reaches a jet over the whole published range, 3–200 km and 1.5–12 km. The crew waits for the salvo's time to the
  target before it fires again. Its 48N6E2 peaks at the published 1,900 m/s. Flown on Epic Fury's day 2, the lead
  defending as the AI does, with chaff and flares released for it: the Adirs' lead is shot at from 31 km, destroys the
  Tehran battery's track radar and flies on; with the battery standing, the Baz's lead is shot at from 180 km, outlasts
  its 16 missiles and destroys its target. Both lost all three wingmen, to the S-300 and the Yak-130s. Open: a sourced
  hit chance; a call that a battery still stands; a battery without its track radar counts as damaged and stands whole
  the next day; the missiles fly on when the site
  loses its track; the S-300's canisters are drawn lowered.
- **The wingmen's fuel home (2026-12-29; [../../docs/ai.md](../../docs/ai.md) §25):** at the homeward tanker a twin takes
  fuel for two engines. A jet sent home short of its joker flies at its cruise speed, 180 m/s near the base, and one
  below its reserve goes before the others. On the Baz's day against Tehran the
  wingmen stop at Tel Nof with 1,563, 1,355 and 1,039 kg.
- **The F-15s' missing cockpit parts (2026-12-29, the user: "there should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md)
  §4.1, [research/f15baz.md](research/f15baz.md) §3.3):** both cockpits have the seat's safety lever, which a click moves
  between LOCKED and ARMED, and the standby attitude's knob, held to cage it. The OFF flags show without power and when
  the air data computer fails: the angle of attack's and the vertical velocity's in the Ra'am, the Baz's main airspeed and
  altimeter too. The Ra'am has the button that silences the gear warning's tone; the Baz's stands above its words, as in the
  photo. The checklist cards ring the lever in the cockpit. Without power the standby attitude
  reads for 9 minutes. Open: no source gives the standby attitude's knob a trim, so it has none.
  Keys only in the Baz: the compass's PUSH TO SYNC and latitude, the emergency air refuelling switch, the anti-g and CAS
  tests and the stick's nose-wheel steering button. The American manual names or draws some of them, but the photos of a
  Baz show a different compass panel and do not show the others legibly.
- **The GBU-28 and the 610 gal tank have their pictures on the Arming page (2026-12-30; [front-end.md](front-end.md)
  §10):** dragging either shows it on the pointer, as every other store.
- **Wrecks and craters (2026-12-29; [weapons.md](weapons.md) §2.1):** a destroyed launcher, radar, vehicle, parked jet or
  building stays as its own model burnt out and broken, on fire for some minutes, hot in the infrared pictures at
  first. A building falls to a ruin on its own outline: broken walls, hanging floors or bent steel, slabs and rubble. A
  unit on the water goes down, a missile team leaves its launcher, a strafe panel falls flat. Each target's record
  names its wreck, so a jet hulk of the range breaks as an aircraft. A bomb leaves a crater sized to its
  explosive. The scoring and the war state are the same. Setup step: none.
  Open: the wheels do not feel a crater.
- **Lessons 1.2 to 1.4 warn before they fail (2026-12-28; [training.md](training.md) §3.3, §7.1, §16.4):** the taxi call
  comes before the brake's release in every text, as the jet rolls at idle; the instructor warns of a start or a roll
  without clearance and the fail waits until 5 s after that warning, a roll has 60 m to stop, a switch that did nothing
  ends nothing, and the debrief says what to do next time. `test_taxi_lesson.gd` flies lesson 1.3 to the instructor's
  word in each jet.
- **Israel's radars and the range's target barge (2026-12-29; [../../docs/ai.md](../../docs/ai.md) §27.6,
  [data-formats.md](data-formats.md) §5.1):** Iron Dome's and David's Sling's EL/M-2084 and Arrow's Super Green Pine are
  models shaped after photographs, and Target 6 at sea is a rusty deck barge, hit anywhere on its deck.
  Setup step: `iaf-sim db`; nothing to download. Open: which EL/M-2084 David's Sling has (no source found).
- **The F-15s' missing details (2026-12-28, the user: "btw why we are still 'partially modeled' everwheer in the
  raam?"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** the Ra'am's OBST light comes on with the terrain following's
  obstacle fly-up, and a bell rings when automatic terrain following ends. It has the gear warning's light and low tone,
  and its holding brake lets go by itself when a throttle leaves IDLE. In both F-15s: the controls stiffen and stop with
  both engines out and the speed gone, the rudder rolls the jet the other way at negative g, a gear leg can show unsafe
  while it is down, the paddle switch works the emergency steering, the seat has its safety lever and the standby
  attitude its cage. TACAN reads the distance to the tanker and to the flight (the F-16s too). Every jet has a pitch trim, an
  afterburner that can blow out and light again, an engine fire at the start, and a bomb that can hang on its station
  until it is jettisoned, or for good ([training.md](training.md) §15); the F-15s a gearbox fire and a cooling
  failure there ([flight-model.md](flight-model.md) §9.28, §9.29).
- **The F-16s' wingtip missiles on their rails (2026-12-28; [data-formats.md](data-formats.md) §3):** on the Barak and
  the Sufa the missiles of stations 1 and 9 ride the outer side of the wingtip rail, level with the wing, in flight, on
  the AI's jets, in the Hangar and on the Loadout screen. The F-35I's AIM-9X on 1 / 11 hangs under its pylon by its
  hangers ([f35i.md](../../docs/f35i.md) §3.1). Setup step: `iaf-sim own`. Open: the F-16s' stations 2 / 8 hang their
  missile straight on the pylon; the real jet has a launcher rail between them.
- **The F-16s' last still switches, sharp lamp legends, and the runway through the goggles (2026-12-27;
  [cockpit.md](cockpit.md) §5.12.1, [rendering.md](../../docs/rendering.md) §8 step 4):** HANDOFF, SYS TEST, MANUAL TF
  FLYUP and the guarded ENG CONT take clicks. The warning lamps' words are drawn as type. The Barak's gear, CMDS,
  threat warning and MISC panels have the tone of the panels around them. On final by night the runway
  shows between its lamps in the goggles, with and without a moon. Open: when HANDOFF's light comes on in
  flight.
- **A steady frame on the Iris Xe (2026-12-27):** no freeze when another base becomes the nearest one (longest frame of
  a minute's flight 558 → 64 ms), the GPU's frame 47 → 34 ms in the F-16I, 44 → 26 in the F-15I, 42 → 26 in the F-35I
  at 1920 × 1080 with the same picture ([rendering.md](../../docs/rendering.md) §1.10).
- **The F-35I's cockpit at the F-15s' level (2026-12-27, the user: "can we add a task to try to make the Adir cockpit
  into F15I/F16 level?"; [../../docs/f35i.md](../../docs/f35i.md) §4.6):** grey structure with black inserts in worn
  paint, daylight shaded by the hood and the sills, a cloth seat with straps, new grips, pedestal foot, bow handles and
  footwell. Every control keeps its click. Open: the pedals' and side walls' real shapes (no open photo) and the
  hood's sides.
- **The daylight look (2026-12-30; [rendering.md](../../docs/rendering.md)
  §1.11):** darker and bluer shade, calmer colours, deeper cockpits with black footwells, the jets' baked contact shade
  and uneven sheen, none of it on a paint with its own wear (the Sufa's). Open: the slices for buildings, ground contact, the ground up close, air, trees and cockpit details.
- **The Ra'am's cockpit in the Baz's finish (2026-12-28; [../../docs/f15i.md](../../docs/f15i.md) §4.1 "The finish"):** worn
  paint, the glareshield's shade on the panel, glass on the round gauges, painted walls and sills. Every control keeps
  its place and click; the frame costs what it did.
- **The F-15s' handles, levers and switch types (2026-12-28; [../../docs/f15i.md](../../docs/f15i.md) §4.1 "The handles,
  levers and switch types"):** real throttle grips on their arched quadrant, each switch on the grip the manual names;
  the gear, emergency, canopy and JFS handles in their real shapes; lever-lock, bat, paddle and guarded switches told
  apart; pale consoles' knobs with pointers. The Baz takes the parts its own photos show. Open: the compass panel's
  FAST ERECT button and the engine fire lights' guards.
- **The Ra'am's frame cost (2026-12-27; [cockpit.md](cockpit.md) §5 "The text's cost"):** the scripts take 34 ms a frame
  in the Ra'am on the Iris Xe, near the Baz's 33 ms: its displays' text stays in the font's cache, and a symbol needs no
  search for a system font.
- **The F-15I's seat, footwell and pedals (2026-12-25, the user: "Raam should also have them, no?";
  [../../docs/f15i.md](../../docs/f15i.md) §4.1 "The seat and the footwell"):** looking down shows a padded cushion with
  lap belts and buckles, grey heel plates, a closed floor and the stick's housing, from the same code as the Baz's.
  Open: the pedals do not move and the knee panels hide them from the seat; the cushion's colour is
  inferred from other F-15 seats.
- **The F-16s' seat, pedals, throttle and floor (2026-12-24; [cockpit.md](cockpit.md) §5.15):** looking down or back in
  the Barak and the Sufa shows the ACES II seat with its belts, the rudder pedals in their wells, a throttle with grey
  buttons and a clean grey floor. The yellow ejection handle is clickable: three pulls eject, as the E key. Open: the
  seat's safety lever and the pedals do not move, and no open photograph shows an Israeli jet's seat.
- **No checklist board in the cockpits (2026-12-24, the user: "the checklist board is a bit strange in the air";
  [training.md](training.md) §11):** in all five jets the notebook is out of sight until its key (H) raises it, at the
  checklist item to do now while there is one. The F-15I's chart light shines on its aim, the pilot's lap.
- **Every Baz its own name (2026-12-24, the user: "in baz it also should change the plane name";
  [research/f15baz.md](research/f15baz.md) §2.6):** 28 real single-seaters, each with its own Hebrew name beside its
  number and its kill marks, on the left side of the nose alone as in the photos; the right side, 802's too, carries the
  number only. Wingmen and Tel Nof's parked jets are 133 Squadron's first. `modern-iaf/tests/test_baz_model.gd`.
- **The pilot's body off in every jet (2026-12-24, the user: "turn the pilot body off in all jets";
  [cockpit.md](cockpit.md) §5.3):** no 3D cockpit loads the legs, arms and hands; the pilot seen from outside stays. The Pilot screen's Gender sets the radio voice, the Hebrew address and the
  cast. `sim_settings.gd` `pilot_body` brings the body back.
- **The F-15C Baz, flyable (2026-12-27; [research/f15baz.md](research/f15baz.md) §8):** the Hangar's fifth jet, 133
  Squadron at Tel Nof: Scramble, 45 lessons of the course, strike and CAP four-ships in the campaign, its own cockpit, displays
  and checklist. `test_hangar.gd`, `test_sim_baz_missions.gd`.
- **The F-16I Sufa's and the F-16D Barak's flight manuals (2026-12-27; [manuals.md](manuals.md) §4):** their pictures
  show the cockpits of 27 December 2026 with the displays lit, and each key card holds its own jet's keys only.
- **The F-35I Adir's flight manual (2026-12-27; [manuals.md](manuals.md) §4):** its pictures show the cockpit of 27
  December 2026, its key card holds the Adir's keys only. Its display shows the flaps where the
  flight control system holds them. `modern-iaf/tests/test_sim_adir_pcd.gd`.
- **A switch's key works only in a jet that has the switch (2026-12-27; [docs/controls.md](../../docs/controls.md)):**
  MANUAL PITCH, STORES CONFIG, MASTER FUEL and ENG FEED do nothing in the F-15s and the F-35I; the flaps, FUEL QTY
  SEL, RET DEPR, the backup UHF and the voice silence nothing in the F-35I. `test_sim_adir_pcd.gd`,
  `test_f15c_switches.gd`, `test_f15i_panels.gd`.
- **The F-15C Baz's flight manual (2026-12-27; [manuals.md](manuals.md) §2 "The F-15C"):**
  `f15c-baz-flight-manual.pdf`, chapters 1 to 6 and the appendices in the order of TO 1F-15A-1, in English, with
  pictures of the cockpit, the displays and the jet; in the Manuals screen and on the site.
- **The F-15C Baz from outside (2026-12-23; [research/f15baz.md](research/f15baz.md) §6):** `iaf-sim models` makes its
  model from the FlightGear F-15 as 802 of 133 Squadron: one seat, our paint after photos, launchers on the
  wing pylons, every ready-made load on its rails and pylons, the conformal tanks shown when the load has them, its own
  exterior round its seat, each jet in its squadron's art. The AI's Baz jets wear it.
  `modern-iaf/tests/test_baz_model.gd`.
- **The F-15I's front cockpit from outside, and its gear's doors shut (2026-12-23; [../../docs/f15i.md](../../docs/f15i.md)
  §7.1):** the tub, glare shield, HUD and ejection seat show through the canopy; with the gear up the doors close its
  wells; each seat leaves with its crew member. Setup stops on a model with a piece in no part, and
  `modern-iaf/tests/test_model_parts.gd` checks every jet.
- **The F-15I's canopy opens upward (2026-12-23; [../../docs/f15i.md](../../docs/f15i.md) "The canopy"):** about its aft
  hinge, 22° as on two photos, from outside and from the seat. `modern-iaf/tests/test_canopy_spider.gd` checks every
  jet's canopy.
- **The F-16s' and the F-35I's cabin air, oxygen, fog and canopy (2026-12-23, the user: "2 also need to be done for
  F16s/F35?"; [cockpit.md](cockpit.md) §5.14):** on the Sufa and the Barak the oxygen regulator, AIR SOURCE, TEMP, the
  new DEFOG lever and the new CANOPY JETTISON T-handle work: the crew can lack oxygen, the canopy can fog, and it can be
  thrown off without ejecting. On the F-35I CABIN PRESSURE, DEFOG and IPP EMER OFF do, with a backup oxygen supply, and
  green formation strips glow with the Lights Master. One system for every jet, the F-15I's. A normal start and flight
  never fog or lack oxygen. Inferred: the fog's times, the F-35I's cabin schedule. Open: the Sufa's
  own oxygen system, the F-35I's messages and its backup's duration. `modern-iaf/tests/test_jets_cabin.gd`.
- **Faults of the F-15I found by the manuals' check (2026-12-23, the user: "fix all small faults when you done"):** the
  full view of the right MFD shows the right MPD; the canopy jettison handle works only with the canopy closed and
  locked; a check ride can give the trim runaway (every jet) and, to the
  F-15I, a transfer pump failure or a hydraulic leak, each with its steps on the notebook's EMERGENCY tab
  ([training.md](training.md) §15).
- **The F-15I Ra'am's console and panel controls (2026-12-23, the user, 21 Dec: "FINISH THE F15I. there should be
  NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.8):** ATDP TEST, the VTRS panel and the HUD's recording clock,
  the secure radio, IFF and volume controls, the throttle levers apart, the fuel panel and indicator, the flight
  control and compass panels, the MPD rockers, the pinky and trim presses, the paddle, and the autopilot's bank, TACAN,
  ground track and radar altitude modes. `modern-iaf/tests/test_f15i_panels.gd`.
- **The F-15I Ra'am's last warning lights and its oxygen gauge (2026-12-23, the user, 21 Dec: "FINISH THE F15I. there
  should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** LOW ALT lights by the LAW height and the terrain
  following's set clearance, CAN UNLKD with the canopy, the two FLAP lights with the flaps moving and down. AMAD FIRE and
  L / R BURN THRU light with FIRE EXT at TEST and the lamp test only: the sim has neither failure. The liquid oxygen
  gauge follows the converter and OXY TEST, and OXY LOW shows on the displays under 4 l. Inferred: the converter's 10 l,
  the use rate (the F-100D's table), the yellow FLAP light over the green. `modern-iaf/tests/test_f15i_lights.gd`.
- **The F-15I Ra'am's printed cockpit legends (2026-12-23, the user, 21 Dec: "FINISH THE F15I. there should be NO
  GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** every legend of the front panel and the consoles that a source
  gives is sharp text and glows at night: the UFC's keypad, the displays' bezels, the lamps' lenses, the armament, fire,
  gear, jettison, hook, JFS and pedestal panels, all console panels. Seven controls and lights stand where FO-3 draws
  them, beside their legends. Open: the placards no source reads.
- **The F-15I Ra'am's canopy bow lights and HUD control panel in the 3D cockpit (2026-12-23, the user, 21 Dec: "FINISH
  THE F15I. there should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** READY lights with the refuelling
  door open and goes out in contact; LOCK / SHOOT are steady with a radar lock and flash with the shoot cue, in A/A; the
  WARNING CAUTION knob has its day and night ranges. The HUD control panel's switches, knobs, test button and four
  master mode buttons take clicks, the selected mode's button is lit, and the BIT indicator turns white with the HUD
  failed. Inferred: the flash's rate, the night range's top, the lit legends' green, the knobs' angles.
  `modern-iaf/tests/test_f15i_lights.gd`.
- **The ground comes ready-made (2026-12-22, the user: "maybe in cloudflare behind the cdn", "both is a must";
  [ground-package.md](ground-package.md)):** setup downloads the theatre's ground, its scenery and the optional Epic Fury
  map as finished packages (3.75, 0.52 and 0.68 GB) with both photo sets at full quality. Without the server it builds
  them on the computer from the original sources and says so in one line. Finished data stays as it is: nothing is
  downloaded or built again. The airbases' step downloads nothing: the coastline and the lakes it needs of OpenStreetMap's
  450 MB are in the game (0.57 MB). The packages are public at `data.moderniaf.fly` since 2026-12-23.
- **The F-15I Ra'am's A/G delivery modes and HUD reticle setting (2026-12-22, the user, 21 Dec: "FINISH THE F15I. there
  should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.5 "A/G delivery modes"):** CDIP, AUTO, DIRECT,
  MANUAL and LADD (the loft) for the GBU-28 (Ctrl + G, or the UFC's A/G DLVRY submenu with HUD RET in mils), `GUIDED` for the GPS bombs and
  the height above target sensor in HUD window 20. Tests: `delivery.rs`, `ufc/f15.rs`, `real_hud/f15e.rs`,
  `test_f15i_dlvry.gd`. Inferred: the list in that section.
- **The F-15I Ra'am's HUD control panel and TF FAIL (2026-12-22, the user, 21 Dec: "FINISH THE F15I. there should be
  NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** INST, DAY / AUTO / NIGHT, the SYM switch at REJ, VID BRT
  and VID CONT, the test pattern, and the back-up HUD with the central computer off. `TF
  FAIL` shows on the F-15I's and the F-16s' HUD when the TF radar stops under automatic terrain following.
- **The F-15I Ra'am's selective jettison and PACS training mode (2026-12-22, the user, 21 Dec: "FINISH THE F15I. there
  should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.2):** the SELECT JETT knob and its button, the CBT
  JETT programs, the A/A and A/G jettison pages of the ARMT format, and TRNG (HUD window 21; releases simulated).
  Tests: `jettison.rs`, `test_f15i_jettison.gd`. Inferred: the list in that section.
- **Setup mends a bad download (2026-12-22, the user: "important: fix the setup!"; GitHub issue 5;
  [../../docs/setup.md](../../docs/setup.md) "Running only what changed"):** ETH's canopy tiles come from the share's
  direct addresses, so the scenery step downloads again; an empty or short answer is a failed download, asked for
  again; a part or file cut short or of other bytes is fetched again on the next run. A failed optional step leaves
  its reason and Retry on its row, and Next goes on to Done.
- **The ejection's seat and parachute (2026-12-22, approved by the user the same day;
  [docs/f15i.md](../../docs/f15i.md) §4.7):** every jet throws its own crew figure, then a pilot in the harness under the
  canopy of its seat (the C-9, the F-35I's IGQ 6000) and the survival kit on its line. The two-seat jets eject both seats, the rear first and the front 0.4 s later
  (the F-15I's and the F-16D's manuals; the Sufa's inferred from the F-16D). The flight stays about 9 s after the pull, until the pilot has hung under the open
  parachute (the user, 22 Dec: "yes"). A raid's record is closed by whatever ends the flight, so a jet lost in the
  prologue or on a CAP day is logged once. Pictures by `modern-iaf/tests/_eject_shot.gd`. Inferred: the canopies' inflated size and
  where their colours lie, the kit's timing.
- **The ground equipment's models (2026-12-29; [base-furniture.md](base-furniture.md) §5.1):** the fuel truck, the power
  cart, the wheeled extinguisher, the tow tractor and the shelters' kit are textured models shaped after photographs.
  Nothing to download or build.
- **The F-15I Ra'am's auto acquisition switch forward and the Python 5's HUD letter (2026-12-22, the user, 21 Dec: "FINISH
  THE F15I. there should be NO GAPS"; [docs/f15i.md](../../docs/f15i.md) §4.3):** TMS forward (record 266, Alt + F2)
  toggles HDR in TWS (half the scan, so the frame and track updates are half as long), RAM in RWS on a bugged
  contact (a raid inside one beam cell shows as one return with its count; RAM resolves it) and SS / BST in ACM; the
  HUD's window 5 shows `P` for the Python 5. The factor, the cell and the letter are inferred (the TO names no
  numbers).
- **The F-15s' emergencies (2026-12-25, the user, 21 Dec: "FINISH THE F15I. there should be NO GAPS";
  [flight-model.md](flight-model.md) §9.29, [training.md](training.md) §15):** a gearbox fire, an afterburner burn-through (the
  Ra'am), oil, overtemperature, a compressor stall, a bleed air leak, lost cooling, fuel boost pumps, one leg up, the
  anti-skid, the brakes on their accumulator and a split flap come in the systems lesson and the check rides, each with its
  sign, its steps in the notebook and what happens without them. The AMAD FIRE light can be pressed, X or FIRE EXT fires the
  bottle, and the Baz's caution panel lights BST PMP, BLEED AIR, ECS and JFS LOW. Open: how they feel by hand (flown by tests only).
- **The F-15s at high angle of attack, their flight control failures and the Ra'am's displays (2026-12-25, the user, 25 Dec:
  "everything is partially modeled - why not the same level of the f16s?"; [flight-model.md](flight-model.md) §9.28,
  [training.md](training.md) §15, [docs/f15i.md](../../docs/f15i.md) §4.6):** both F-15s buffet, rock, depart, spin and
  recover by section VI of their flight manuals, and full aft stick stalls them (no limiter by hand); a CAS axis or a
  ratio fails with its caution, its steps in the notebook and in the systems lesson; the notebook has the out-of-control
  steps. The Ra'am's TGT IR steps WHOT, BHOT and TV with the track word; its TEWS format shows and sets the
  countermeasures programs. Open: how they feel by hand (flown by tests only).
- **The F-15I Ra'am's fuel, flight control, brake, ECS and compass systems (2026-12-21, the user, 21 Dec: "FINISH THE
  F15I. there should be NO GAPS"; [docs/f15i.md](../../docs/f15i.md) §4.1, [flight-model.md](flight-model.md) §9.26):**
  the F-15E's tanks with their transfer order, the fuel control panel (CONF TANK / WING / CTR, EXT TRANS, CFT emergency
  transfer, DUMP), the quantity selector, BINGO and FUEL LOW; the CAS switches, PITCH / ROLL RATIO, T/O TRIM, the BIT,
  the rudder limiter and a trim runaway; ANTI-SKID with PULSER, the emergency brake, the NWS button's 45° range, the
  hook; AIR SOURCE and the cabin's pressure, the oxygen regulator, the LOX gauge and its test, hypoxia, the cockpit
  temperature, the anti-g test; the compass control panel. Keys: Ctrl + Alt, records 306-318. All five bases'
  arresting cables lie where the IAF's charts draw them and catch the hook. Open: the lamps, voices and gauges that
  show them (the next slice); icing (the user's word).
- **The F-15I Ra'am's two engines, electrical and hydraulic systems (2026-12-21, the user, 21 Dec: "FINISH THE F15I.
  there should be NO GAPS"; [flight-model.md](flight-model.md) §9.25, [../../docs/f15i.md](../../docs/f15i.md)
  §4.1):** each engine has its own start, spool, fuel flow and damage; with both alike the thrust and fuel flow are the
  single engine's exactly. The right engine starts first, then the left (the Start engine command too); one engine's
  thrust lost yaws the jet. ENG MASTER L / R cut each engine's fuel and the JFS's coupling, ENG CONTR OFF its
  secondary mode, the ATDPS both in it; a stopped engine windmills and relights in the air. Each generator on its own
  switch and engine, EMER GEN AUTO / MAN / ISOLATE, external power and the GND PWR panel (TO pp. 1-18 to 1-20); PC1,
  PC2 and the utility system on their engines' pumps, each gauge its own system. Keys: Ctrl + Shift + 1 / 2 a
  throttle alone OFF / IDLE, Ctrl + Alt + 3 / 4 a throttle held apart at mid-range or IDLE (the airstart), Ctrl + Alt
  + 1 / 2 an ENG MASTER (records 298–303, command 320). Each engine's RPM, FTIT,
  fuel flow, nozzle and oil pressure are computed and drawn on the engine monitor display. Open: the split
  throttle's look; the JFS's air-start chart (TO figure 3-1, not in the text layer); the
  ATDP test; a lost hydraulic system's flight effects (C6). The caution legends (GEN, EMER BST ON, BST SYS MAL, ENG
  CONTR, OIL PRESS, ATDP, pumps, fuel, CAS, ratios, ANTI-SKID, HOOK, OXY LOW) are computed and light MASTER CAUTION;
  the MPD caution page (TO figure 1-11) shows them; the voice warnings speak with them
  (../../docs/f15i.md §6); open: their own lamps on the caution panel, the ENGINE / FLT CONTR / HYD lights (C8b).
- **The F-15I Ra'am's wall switches at work (2026-12-21, the user, 21 Dec: "FINISH THE F15I. there should be NO
  GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** FLYUP ENABLE arms the TF's manual flyup (as the F-16s'
  MANUAL TF FLYUP key); the armament safety switch's OVERRIDE bypasses the gear handle's interlock for every store and
  drops to SAFE with the gear handle up or the power off (TO 1F-15E-1 p. 1-144, `release.rs` `armt_override_held`);
  SEAT ADJUST held moves the seat and the eye over 5 inches (its speed inferred). VMAX moves only: the F100-PW-229
  does not respond to it. NCTR and EWWS ENABLE work (A3: the COOLIE inboard, Alt + F3, activates; NCTR names an STT lock, the EWWS arms the jammer). Open, with the rows that own them: the IFF antenna (B7), the boarding
  steps (no photo shows them out). C23 waits on the user.
- **The F-15I Ra'am's INS and navigation, IFF and JTIDS modes (2026-12-21, the user, 21 Dec: "FINISH THE F15I. there
  should be NO GAPS"; [../../docs/f15i.md](../../docs/f15i.md) §4.3, §4.5, §6):** the INS drifts 0.8 NM an hour once it
  navigates (the definition's `ins.drift_nm_h`; the Sufa none), and the steering uses the PP keeping source's position
  (MN, GPS-aided and exact, by default; INS, TCN, A/D); the alignment's titling (GC / SH, NO TAXI, PP REQ, HOLD, the
  quality, OK, NAV DEGD) in HUD window 16, on the HSI and the UFC, with HOLD while moving and a GC restart on a new PP;
  the update submenus freeze and accept real differences; the TACAN program's twelve stations; point data's UTM and
  UTM program, M1 to M5 and B; DATA 2's point steps; the NAV FLIR boresight; the IFF's mode 4 / 5, phasing and EMERG
  7700 with the remote panel's switches as logic; the JTIDS knob's POLL, NORM, SIL and HOLD.
- **The infrared pictures show heat (2026-12-22, the user, 21 Dec: "FINISH THE F15I. there should be NO GAPS";
  [../../docs/rendering.md](../../docs/rendering.md) §8.4):** the targeting pods' FLIR, the navigation pods' picture on
  the HUD and the F-35I's DAS draw the surfaces' heat by the hour, with no lamps or stars and a cold sky; the TV mode
  keeps the lit scene. Water is warm by night also where the photo shows it near black or brown (the sea off
  Eilat, the Dead Sea's pans) and in the reservoirs from afar; bluish land in the Jordan valley shows as land. Single
  clouds hide the ground behind them (Clouds Volumetric). Known limit: flames and smoke show through clouds in the
  infrared picture.
- **The targeting pods' picture in black and white (2026-12-21, the user, 21 Dec: "pods: ok";
  [research/pods.md](research/pods.md) §3.5, [weapons.md](weapons.md) §7.2):** the F-16s' TGP and the F-35I's TFLIR
  show the pod's video monochrome, through the F-15I TGT IR's pass (`pod_video.gdshader`). The F-16s' Litening steps
  WHOT, BHOT and TV (its CCD camera) on OSB 6; TMS left flips WHOT and BHOT. The F-35I's EOTS and the F-15I's pod show
  white-hot only (the EOTS's polarity and TV are open). Live: the user approved it on 21 Dec ("A204 approved").
- **The F-15I Ra'am in the Epic Fury campaign (2026-12-21, the user, 20 Dec: "think how we can add F15I into the
  current campagin", "do all steps at once"; [campaign-plan.md](campaign-plan.md) §9.4 item 10):** 69 Squadron's
  strike and hunt four-ships at Hatzerim can be picked: two 610 US gal tanks, four Python 5 and four GBU-31(V)3
  (airbases) or GBU-31 on the CFTs; the hunt eight GBU-39 and two AIM-120. A campaign load may name a rack's or the
  rails' count (`{id, count}`). The loads hold the one-load rule (`loadout.rs` `every_campaign_load_hangs_and_flies`);
  no AIM-7M, as every load carries the tanks and the TO allows no AIM-7 with a tank aboard.
- **The F-15I Ra'am's AIM-7M Sparrow (2026-12-21, the user, 21 Dec: "if IAF has aim7 then we need to add it";
  [weapons.md](weapons.md) §10, [research/f15i.md](research/f15i.md) §5.1):** IAF photos of April 2024 show F-15Is
  with AIM-7s. The record `aim-7m` hangs on the CFTs' four LAU-106 stations, as the F-15E's flight manual puts it. It
  guides only while the radar illuminates its target: STT, or FLOOD's nearest aircraft for a launch with no lock. A
  fuel tank aboard refuses the load where it is made, and the flight holds the release until the tanks are gone. The
  emergency jettison ejects the AIM-7s. The HUD's window 19 shows the MRM time to go: the predicted time of flight
  before the launch, the flashing count after it, LOST for 15 s. The IAF's own variant is open (the M is held).
- **The F-15I Ra'am's WSO voice (2026-12-20, the user, 20 Dec: "think how we can add F15I into the current campagin";
  [research/f15i.md](research/f15i.md) §10 phase 4h):** the back seat's calls on the intercom, a new voice in the cast
  ([sound.md](sound.md) §3, §3.2): the radar's first contact, a lock and a missile with its break from the threat
  warning, the bomb timing (30 s, 10 s, in range) and the release, each with its clock position, in English and
  Hebrew (`calls.rs` `Wso`, `modern-iaf/flight/wso.gd`); 0.5 s of quiet after each call and a higher, faster
  delivery (21 Dec, A202). Live: the user approved the voice on 21 Dec ("a202 much better"; `Settings.wso_voice` on).
- **The F-15I Ra'am's EW suite and pods (2026-12-20, the user, 20 Dec: "think how we can add F15I into the current
  campagin"; [research/f15i.md](research/f15i.md) §10 phases 4e, 4f):** the MAW (an infrared launch warned of), the
  jammer on J, the TEWS format with the CMDS's state; the LANTIRN navigation pod built in, worked by NAV FLIR, NAV
  FLIR GAIN, TF RDR and TF COUPLE (the FLIR's picture on the HUD, terrain following), the TF format and the F-15E
  HUD's TF cues; the TGT IR format; the GBU-28 on stations 2, 5 and 8 ([../../docs/f15i.md](../../docs/f15i.md) §4.6).
  Live in the cockpit (the user, 21 Dec: "A201: nice"). The HUD shows the TF bank limit carets and turn obstacle
  windows. The FLIR's polarity is on the UFC's NAV FLIR submenu (A198).
- **The F-15I Ra'am's up-front controls, warning tones and goggles (2026-12-20, the user, 20 Dec: "think how we can add
  F15I into the current campagin"; [research/f15i.md](research/f15i.md) §10 phases 4b, 4g):** the F-15E's UFC on the 3D
  cockpit's UFC glass ([../../docs/f15i.md](../../docs/f15i.md) §4.5: DATA 1 / 2, MENU 1 / 2, the TACAN, IFF, UHF and
  point-data submenus over `ufc.rs`; MENU 1's A/P, AAI, TF and N-F rows and MENU 2's JTIDS codes and UPDT SEL with
  the autopilot, AAI, NAV FLIR and update submenus; its keypad and knobs clickable, the ICP's keys standing for its
  keys; the A/P key on the sim's autopilot); DATA 1's
  speed and radar altitude on the HUD and ADI; the OWS's allowable g on the HUD with its tones and "Over G", the
  high-AOA, gear-down AOA and departure tones, LAW's "Low altitude" (§6.1); RDR ALT's OVERRIDE; the night-vision
  goggles; the ADI's turn rate scale, inclinometer and flight path symbol with its drift; the HSI's two bearing
  pointers, TACAN station and NAV position symbols (§4.4); the OWS by the stores (the airplane and interface charts).
  Live with the display frame (the user, 21 Dec: "A198: approved"). The UFC rows of systems the sim does not have (PP
  keeping) are blank, each with its reason (§4.5).
- **The F-15I Ra'am's radios (2026-12-21, the user, 21 Dec: "FINISH THE F15I. there should be NO GAPS"):** UHF 1 and
  UHF 2 with their channels per agency, the guard receiver, the microphone switch and BOTH TX, the KY-58 (MENU 2's
  submenu) and Have Quick (AJ, TOD, WOD) in `crates/iaf-avionics/src/comms.rs`
  ([../../docs/f15i.md](../../docs/f15i.md) §4.5): the Ra'am hears a radio line only on a radio tuned to its speaker, the
  Eitam in the clear or ciphered as the radio is, the tanker's or the flight's line on a radio in the clear as the
  cipher's noise; the radio menu's call to an agency not on the
  transmitting radio gets no answer and the page says why. The UFC's VOL and BRT knobs, the intercom panel's levels
  and VW silence (logic entries for its 3D nodes), keys for the UFC's in-flight buttons. Every other jet hears every
  call as before. Owed: the cipher, garbled and TOD clips (`iaf-sim voices --only cipher,garbled,tod`); the enemy's
  comms jamming (`comms_jam`) is built and set by no mission.
- **The F-15I Ra'am's radar, TSD, data link and AIFF (2026-12-20, the user, 20 Dec: "think how we can add F15I into
  the current campagin"; [research/f15i.md](research/f15i.md) §10 phases 4c, 4d):** the APG-70I's row (`radar.rs`
  `F15I`, 56 NM) on the shared real FCR's controls; the A/A radar format after TO 1F-15E-1 fig. 1-28, the A/G radar
  format and the TSD in the display frame (`shared/cockpit/f15/`; [../../docs/f15i.md](../../docs/f15i.md) §4.3); the
  EW set's AIFF and data link from the definition's `ews`, the JTIDS knob working the link. Live (the user, 21 Dec:
  "A200: awosome"). Every legend of the A/A figure works (the user, 20 Dec: "why not fix knonw issues in A200?"): the
  PRFs and RGH, VS, BCN (the tanker's beacon), the frame store, GMTR, VI (the HUD's target Mach), SNIFF and FLOOD (the
  HUD's window 14; FLOOD ranges for the gun), RCD (the video recorder, in the flight recorder), E-1 to E-3 against the
  jammers and the radar channel against the flight's own radars (`radar.rs` `Apg70`); FLOOD's AIM-7 launch (since
  2026-12-21). ENTER is not drawn: TO 1F-15E-1 uses an ENTER only for the UFC's INS update and the jettison
  programs; the radar's is in the non-public TO 1F-15E-34.
- **The F-15I Ra'am's release sequence, 610 US gal tank and ARMT format (2026-12-20, the user, 20 Dec: "think how we
  can add F15I into the current campagin"; [../../docs/f15i.md](../../docs/f15i.md) §11):** the definition's
  `weapons.release_order` (the TO's sequence: the CFTs before the wings) for Bomb release Real, the F-15's 610 US gal
  tank (`tank-610`, ours), the descriptor's lugs and the wing pylons' two rails, and the ARMT format on the display
  frame (layout inferred). The stations and the Loadout screen were approved on 20 December 2026 (A199). Fixed:
  Epic Fury's Barak CAP load named the AIM-9X, which the Barak does not take, so it flew two missiles short; it
  carries the Python 5, and a test checks that every campaign load hangs as written.
- **The F-15I Ra'am's display frame (2026-12-20, the user, 20 Dec: "think how we can add F15I into the current
  campagin"; [research/f15i.md](research/f15i.md) §10 phase 4a):** the two MPDs and the MPCD as one frame
  (`crates/iaf-avionics/src/mpd.rs`, `shared/cockpit/f15_mpd.gd`; [../../docs/f15i.md](../../docs/f15i.md) §4.2):
  MENU 1 / 2 by the TO's push buttons, the programmed rotation and master modes, the castle switch's take command.
  The ADI and the HSI after the TO (figs. 1-29, 1-35); the castle's press on Alt + F5. Live (`Settings.mpd_frame` on): the user
  approved it on 21 December 2026 (A198).
- **The F-15I's avionics switches (2026-12-20, the user on A196: "instead of removing from the checklist, add the
  buttons?!"; [../../docs/f15i.md](../../docs/f15i.md) §4.1):** the front cockpit's own avionics power, by TO 1F-15E-1:
  each display's power rocker (Fig 1-24, FO-3: MPD L, MPD R, the MPCD, each lighting its own display), the HUD's BRT
  knob (Fig 1-21: the HUD's power), RDR ALT on the SENSOR panel (Fig 1-44: the radar altimeter's power). They work by
  click; Ctrl+A throws the rockers, the HUD, RADAR, RDR ALT and NAV FLIR on together. The card and lessons 1.1 and 1.2 ask for them in the TO's
  order (p. 2-8). TGT FLIR is the rear cockpit's (TO p. 2-12A, FO-7): the briefings name it as the instructor's in the
  back seat, and the targeting pod, the up-front controls and the armament come with the generators. The HUD's BRT
  knob's wheel turns its brightness (2026-12-20); RDR ALT's OVERRIDE (2026-12-20).
- **The F-15I Ra'am's stations and stores (2026-12-20, the user, 20 Dec: "think how we can add F15I into the current
  campagin"; [weapons.md](weapons.md) §10, [research/f15i.md](research/f15i.md) §10 phase 5):** the unit record's nine
  stations named by TO 1F-15E-1 fig. 5-9 (the wing pylons and their rails, each CFT's front and rear stations in
  tandem, the centreline), the Python 5, AIM-120, GBU-31, GBU-31(V)3, GBU-39 on BRU-61/A, SPICE 1000 and our 610 US gal
  tank; the default air-to-air load and the real load "Strike, six penetrators"; the TO's 81,000 lb maximum and its
  7,000 ft-lb asymmetry as the balance warning; the Loadout screen draws the Ra'am from below. The AIM-9 two on each
  wing pylon's rails (the AIM-9L record; [research/f15i.md](research/f15i.md) §5.2; 2026-12-21).
- **The F-15I Ra'am's exterior made by setup (2026-12-16, the user on A192: "FlightGear F-15 at setup";
  [../../docs/f15i.md](../../docs/f15i.md) §7.1, [research/f15i.md](research/f15i.md) §6):** `iaf-sim models` makes the
  Ra'am from the FlightGear F-15 that reborn's setup downloads (GPL-2.0-only, never in the repo), with its canopy and
  HUD housing, in our 69 Squadron paint (`raam_paint.rs`, a 4096 px atlas of its own, about 6.7 mm a texel, 3 mm on the fins, with a relief map and the small details read off photographs, `tools/f15i/raam_sheets.py`), our F-15E
  gear and pods, its descriptor, tail numbers and the pictures made from it (the Arming art, the front drawing, the
  Hangar's still). Our Blender exterior is gone from the game; `tools/f15i/raam.py` makes the gear, pods and points.
  FlightGear's wing is stretched to the real 13.05 m outboard of 2.2 m and its stabilators to 4.30 m; our HUD combiner
  (`tools/f15i/hud.py`, the 3D cockpit's) sits on the glare shield. The roundels are ours, the star in
  the blue measured on photos (`data/f15-livery/roundel_f15.svg`, the Baz's too), the boom's
  walls under the fins carry the fins' paint down to the stabilators, and the wing pylons are grey (2026-12-17, the
  user on A192). The pods under the intakes are the F-16s' painted ones. Open: the camouflage edges sit a few centimetres off where FlightGear's shape differs
  from the F-15E's (no measured F-15E shape is public).
- **The F-15I Ra'am's emergencies in its own terms (2026-12-21, the user: "FINISH THE F15I. there should be NO
  GAPS"; [training.md](training.md) §7.2, §15; [flight-model.md](flight-model.md) §9.25):** the lesson failures on
  the twin from TO 1F-15E-1 section III: a generator, both generators with the emergency generator on by itself or by
  MAN (`emer_gen`, the Ra'am's flight on its emergency power in place of the F-16s' EPU), PC1, and UTL A with the
  emergency gear handle and the emergency brake/steering handle; the flameout lesson as one engine's air start and a
  single-engine landing, its calls, briefing and notebook page; the notebook's double generator and hydraulic pages.
  On the emergency generator alone only the front MPCD is lit, in the ADI, as on the real jet (TO p. 3-23;
  [../../docs/f15i.md](../../docs/f15i.md) §4.2).
- **The F-15I Ra'am's training, phases 1 and 2 (2026-12-16, the user, 15 Dec: "if you have time then yes add the
  appropriate trainings"; [training.md](training.md) §13.1, §16.4, §16.7; [research/f15i.md](research/f15i.md) §10
  phase 6):** the course's Ra'am at Hatzerim with the instructor in the back seat: the 13 lessons of the ground phase
  and the pattern phase, their briefings, notebook steps and instructor's calls in English and Hebrew, their missions
  `f15i_ground_*` and `f15i_pattern_*` (28L), the check rides 1 and 2; the notebook's Ra'am pages (landing, weapons,
  emergencies); the card's lesson items (the night lighting, the generators OFF); the start at TO 1F-15E-1's 18 % and
  57 %; the interior lights' CONSOLE, INST and FLOOD knobs dim the cockpit's night light. Phase 5 (air-to-ground, 22-23 Dec 2026): all five lessons
  and missions `f15i_ground_attack_*` ([training.md](training.md) §16.12; GBU-31 on the CDIP reticle in the dive lesson;
  GPS and laser bombs in level flight in the guided lessons, the laser bomb in AUTO). In every Modern IAF jet a laser
  bomb and the pod turn the short way to a point across south, and a guided bomb ends where its path meets the ground.
  Every 5 s the static ground units are stood on the ground as loaded, so a bomb's blast reaches the lesson's targets.
  `test_guided_bombs.gd` flies the guided lessons in the F-16I, the F-16D, the F-35I, the F-15I and the F-15C.
  The Baz has no targeting pod: a GBU-31 goes to the briefing's PRE target or the one Shift+K steps to.
  Phases 3, 4, 6, 7 and 8 fly
  from Hatzerim too ([training.md](training.md) §18.3), so the Ra'am has every other lesson of the course.
- **The F-15I Ra'am's flight manual (2026-12-15, the user: "you goal for tonight: F15I in approval page with exact
  paiting, available in hanger, no training or missions yet, including cockpit and manuals"; [manuals.md](manuals.md)
  §2 "The F-15I"):** `f15i-raam-flight-manual.pdf`, chapters 1 to 6 (chapter 6 and the ECS and central computer sections added 2026-12-16,
  A194, the user: "we should modeled much more"; 151 pages) in the order of the F-15E's flight manual, TO
  1F-15E-1, with chapter 1.2's panels on the Ra'am's 3D cockpit and its checklist card
  `modern-iaf/data/checklists/f15i.json`. Its "In the sim" boxes carry the flight model's
  figures, air refuelling included. Chapter 6 gives the real jet's controls from the TO (the stick and throttle switches,
  the display frame, the UFC, the HUD, the INS, TACAN and ILS, the radios, the stores jettison systems) and marks every
  part the game does not have yet; radar, pods, TEWS and the weapons are a reference to the non-public TO
  1F-15E-34-1-1 and say so. The pictures and the switch pictures were taken on the approved cockpit on 2026-12-19,
  the FlightGear shell shown and credited; the chapters 3 to 5 figures are the refit flight model's.
- **The F-15I's front cockpit (2026-12-15, the user: "F15I in approval page with exact paiting, available in hanger
  ... including cockpit and manuals"; [research/f15i.md](research/f15i.md) §10 phase 3; [../../docs/f15i.md](../../docs/f15i.md)
  §4.1):** the main panel drawn from TO 1F-15E-1's foldout FO-3 at 1:1 (`tools/f15i/panel/`; 2026-12-17, the user:
  "don't comeback until the pics are 1:1 sitting on you reference pic"), both consoles, HUD and combiner, two MPDs, the
  MPCD, the UFC, the standby instruments (their dials FlightGear's photo faces, through the shell's texture), stick and throttles,
  ours in Blender; the tub, walls, seat, pedals,
  windscreen arch and canopy the FlightGear F-15's, made by setup into the shell the model sits in (`raam.rs`
  `cockpit`), with our own arch and canopy front frame over them (`tools/f15i/arch.py`: the seal, the standby compass
  with a turning card, the mirrors, the grips, the LOCK / SHOOT and READY lights; the mirrors reflect the
  jet, the ground and the sky, docs/f15i.md §4.1); 83,339 triangles, 9.1 MB (the shell 14,077 triangles, 2.7 MB, made by setup). Frame cost (Ramon,
  1920 × 1080, the Iris Xe laptop, `_cockpit_sharp_shot.gd`, two interleaved runs each): the main view and the
  cockpit's own viewport together 22.1 ms of GPU time against the F-16I's 21.8-23.0 ms, the frame 23.5 ms against
  23.6-24.6 ms; the main view alone is 0.4-1.0 ms longer, the cockpit's viewport 0.7-1.4 ms shorter. The cut exterior
  seen from the seat is within the runs' noise (1.2 ms). The display formats' own viewports are in neither figure (the
  F-16I draws its formats; measured with the Ra'am's displays blank).
  Every control moves; the start (generators, JFS), canopy, INS, the radar's, radar altimeter's and navigation pod's power, the displays' and HUD's power, gear, brake hold, flaps, master arm, jettison, extinguisher and its fire test (both engine fire lights, the voice warning), the ENG FIRE push lights (each cuts its engine's fuel), master caution (lit by the computed caution legends), lamp test, lights, ejection and the SLIPWAY switch (the refuelling door)
  work by click and key (`f15i_status.json`). The MPDs and MPCD draw the F-15E's formats and the UFC its
  pages ([../../docs/f15i.md](../../docs/f15i.md) §4.2 to §4.6); the engine monitor display draws both engines' readouts (TO figure 1-3). Pictures by `modern-iaf/tests/_f15i_cockpit_shot.gd`. The pilot's body sits in the front seat,
  the man's or the woman's, the right glove on the centre stick and following it, the left over both throttles
  ([cockpit.md](cockpit.md) §5.3); the control surfaces seen from the seat move with the jet's.
  The user approved it on 19 December 2026 (Approvals A193).
- **The F-15I Ra'am's flight model, phase 1 (2026-12-14; refit 2026-12-15, the user: "why not exactly as manual?";
  tables 2026-12-16; [flight-model.md](flight-model.md) §9.24, [research/f15i.md](research/f15i.md) §10):** the Ra'am
  flies TP-1538's tables with its own lift factor (the TO's 155 KCAS stall), the final α that flies its 174 kt
  approach, a drag table by Mach and lift, thrust tables by Mach and height and fuel consumption by height, fit
  together to 120 of TO 1F-15E-1's appendix A figures on the TO's -220s: 108 within their tolerance, every earlier
  figure among them (ceiling 49,110 ft against 49,700, cruise 6,505 lb/h against 6,600, Mach 1.52 against 1.52); 12
  cruise table cells that conflict with their neighbours within 2.75 ×. A store's drag grows with Mach on every modern
  jet (the Sufa, the Barak, the Adir and the Ra'am, §9.18). The F-15's 30° flaps on their switch (up past 250 KCAS),
  its 15° tail strike, brake energy and gear limit. Open: the F-15's own low-α wind-tunnel tables (none public in a
  usable form), the -229's own charts, the full-stick roll rate, the AOA units in degrees (no source found for the last
  two).
- **The campaign tuned (2026-12-13, the user: "Continue whatever parked"; [campaign-plan.md](campaign-plan.md) §8,
  §15.3, §17 phase 8):** Epic Fury runs to the ceasefire, day 40, and is won or lost there by its goals (or lost
  before it on the home front or the jets); about 400 launchers, hunted two a jet a sortie, about two thirds destroyed
  by the end; command, the airbases and production are struck beside the hunt. Over whole wars by numbers about 86 % of
  the ballistic missiles and 98 % or more of the drones are intercepted (Arrow 0.67, David's Sling 0.6, Iron Dome
  0.93 per interceptor). Checked by `crates/iaf-campaign/tests/campaign.rs` (20 seeds) and
  `crates/iaf-godot/src/campaign.rs`. The TEL's raised erector is not drawn (not started).
- **Other monitors (2026-12-13, the user: "we will need to suppport any number of monitors, and if possible, also just
  streching the main view (not strechine, just showing bigger angle?"; [cockpit.md](cockpit.md) §9):** Preferences →
  Monitors, a section of its own: the monitors' layout on top, a box per monitor; the picked one's row under it, Off,
  MFDs, Map, Side view or Main view. MFDs and Map show the jet's
  displays from the textures the 3D cockpit already draws (about 0.3 ms of GPU a window on the Iris Xe, the frame 2 to 5 ms longer), worked with
  the mouse there. Side view widens the view: one camera per monitor, turned so it joins the main view's edge, the
  cockpit drawn in it too so the canopy frame runs on across the monitors, the main view unchanged (DCS World's way);
  it costs a second draw of the world and the cockpit. Main view spreads the game's window over
  the monitor, the view centred across them (the HUD on the join of two). Checked by
  `modern-iaf/tests/test_front_end.gd` and `modern-iaf/tests/test_monitors.gd`; pictures by
  `modern-iaf/tests/_monitors_shot.gd`.
- **A campaign day's whole sortie (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §17 phase 7):** a strike day flies from the parking at Ramon through the
  tanker to the target and home at x4: the player's jet and each wingman refuel, the target's sites come on, the
  GBU-31s hit, the flight lands, and the day's results are recorded. The home leg is flown at the cruise height to a
  descent point 100 km short of the base. Checked by `crates/iaf-ai/tests/lead.rs`, `crates/iaf-ai/tests/refuel.rs`
  and `modern-iaf/tests/test_campaign_sortie.gd` (about 40 minutes: `tools/test.sh` gives it 3,600 s).
- **Iranian airbases as campaign targets (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §3, §9.4 items 5 and 8, §17 phase 5):** Epic Fury's `airbases` set: the hardened
  aircraft shelters (דת"קים) of Mehrabad, Isfahan, Tabriz and Nojeh (Hamadan), four a base, each at its own place
  (Isfahan's row and Mehrabad's from OpenStreetMap, Tabriz's and Nojeh's a row beside the runway, inferred). The planner
  strikes them after the launchers and command, a SEAD flight first where the area's air defences stand; the results
  count them as any target. The unit record `target_shelter` (41) is hardened (`hardness_m`, §9.4 item 5): one
  penetrator on it (the GBU-31(V)3, the GBU-28) puts it out, a GBU-31 or Mk 84 takes four to five hits; a strike on the
  airbases carries two GBU-31(V)3 (the Sufa, the Adir). Drawn with the shelter's own model (below). Checked by `crates/iaf-campaign/tests/campaign.rs`
  `the_airbases_shelters_stand_at_their_bases_and_a_day_against_one_writes_and_counts_them` and
  `modern-iaf/tests/test_campaign_airbase.gd`.
- **The Yak-130 over Tehran (2026-12-10, the user: "yes sure finish the campaign e2e"; [campaign-plan.md](campaign-plan.md)
  §3, §9.4 item 2, §17 phase 5; [../../docs/ai.md](../../docs/ai.md) §18.5):** a campaign day whose target is in Tehran
  meets a pair of Iran's Yak-130s on a counter-drone patrol over the city, put in the air as the jet comes within 200
  km and flown by the enemy brain on the area's network: two R-73s each, no gun, no radar (its pilots' eyes and the
  ground's vector). Its own unit record, aircraft definition (type 1030) and 6-DoF set, its thrust fit to its published climb
  (flight-model.md §9.23); a jet without an afterburner keeps its military thrust above the detent (the Eitam's too). Drawn
  with its own model, the FlightGear Yak-130 in Iran's paint (campaign-plan.md §16.2). Checked by `crates/iaf-flight/tests/sixdof.rs` `yak130_flies_its_figures`,
  `crates/iaf-ai/tests/intercept.rs`, `crates/iaf-campaign/tests/campaign.rs` and
  `modern-iaf/tests/test_campaign_yak.gd`. Not started: its name in the AWACS's calls
  (a voice line).
- **The launcher hunt on a campaign day (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §9.4 items 3–4, §17 phase 5):** a launcher group is hunted (ציד משגרים) by a
  four-ship of the hunt squadrons (the F-16I: GBU-12s and the Litening pod); on its mission each launcher waits in its
  tunnel, unseen and out of reach, drives out 4 km toward Israel from 30 minutes before the TOT, sets up (the erector
  raises the missile onto its stand and lowers back empty, 2026-12-13, [campaign-plan.md](campaign-plan.md) §16.10),
  launches from the stand (the boost's flame and smoke), folds the stand and drives back (`flight/range.gd`, IafTel,
  [../../docs/ai.md](../../docs/ai.md) §29). Checked by `crates/iaf-ai/src/launcher.rs`,
  `crates/iaf-campaign/tests/campaign.rs` and `modern-iaf/tests/test_campaign_hunt.gd`.
- **The S-300's network on a campaign day (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §9.4 item 2, §17 phase 5):** a day against an area with a standing S-300 battery
  (Tehran, Isfahan) also places the battery's network: its 64N6E2 search radar and 54K6E2 command post beside it, over
  every site of the area (`flight/range.gd`, the K6 network of [../../docs/ai.md](../../docs/ai.md) §15.5). Checked by
  `crates/iaf-campaign/tests/campaign.rs`.
- **A campaign CAP day flies (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §14, §17 phase 5):** on a defensive day a CAP station's four-ship (East over
  Jordan, North over the Golan) can be picked: its mission is the prologue's raid flow with the day's drones for the
  station's turn, the jets cold at Ramat David. The raid's end ends the day: the flight's kills and the drones that
  passed it go into the station's row; the sortie is logged. The AWACS's leaker call has "heading for Ramat David".
  Checked by `crates/iaf-campaign/tests/campaign.rs` and `modern-iaf/tests/test_campaign_cap.gd`.
- **Epic Fury's targets at their own places (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §9.4 item 8, §17 phase 4):** each Iranian target and site of the record stands
  at its own `lat`, `lon`, sourced per target: the missile bases from Alma's list, the S-300 near Tehran, the Khojir
  missile plant; the sites and radars with no place found at the nearest airbase (inferred). A day's mission places
  its units there.
- **The defensive days' larger CAP (2026-12-10, the user: "yes sure finish the campaign e2e";
  [campaign-plan.md](campaign-plan.md) §14, §17 phase 1):** some days after the first, intel sees a big salvo coming
  (the record's `big_salvo`); when the expected missiles and drones reach `defensive_salvo`, the day is defensive: one
  strike objective instead of two, and a CAP package per station (East, North), each a four-ship on station at a time
  in turns of `cap_turn_min` through the window. The resolver shares the day's drones between the stations; a drone
  meets one station's jets, a chance per pair on station. Each station has its row in the day's results. Checked by
  `crates/iaf-campaign/tests/campaign.rs`. Not started: the alert pairs and the located launchers of §14.
- **The telemetry server (2026-12-09, the user: "finish all telemetry"; [telemetry-plan.md](telemetry-plan.md) §5,
  §8 phase 1; [../../backend/telemetry/README.md](../../backend/telemetry/README.md))**: the Cloudflare Worker in
  `backend/telemetry/` takes batches and delete requests, checks them against the JSON Schema
  (`schema/events.schema.json`, shared with the game), keeps no IP, folds raw events into daily counts after 90 days
  (crashes 180), and serves the A175 dashboard (React, Recharts) and its API behind Cloudflare Access. Tested locally
  under `wrangler dev` (CI job `telemetry`). Live at `https://t.moderniaf.fly` since 9 Dec 2026: `/v1/batch` and
  `/v1/delete` take requests; `/dashboard` and `/api` open only through Cloudflare Access (since 10 Dec 2026),
  to the owner's login. The dashboard opens with the repository's open issues and pull requests and whether each has a
  reply (read from GitHub by the viewer's browser, without a login, 23 Dec 2026). The course has one funnel per jet, its
  rows the lessons' English titles (`npm run names`; telemetry-plan.md §5.7), and under it why each lesson was not passed
  (a flight's `why`, §2.3; in the repository since 28 Dec 2026, live after the next deploy). `https://privacy.moderniaf.fly` redirects (301) to the privacy page,
  `https://moderniaf.fly/privacy/`.
- **Telemetry, the game's module (2026-12-09, the user: "finish all telemetry"; [telemetry-plan.md](telemetry-plan.md)
  §6)**: the crate `iaf-telemetry` keeps the player's two answers (Usage data, Crash reports), the install id (made at
  the first Send, renewed after 13 months, new after Delete my data) and the spool of events, and sends it with `curl`
  from one background thread to `https://t.moderniaf.fly` (on since 10 Dec 2026, every build;
  `IAF_TELEMETRY_URL` names another server, an empty one turns it off). It sends nothing in test runs or before a
  Send; an event the schema refuses is never spooled. `IafTelemetry` in the extension. The events (phase 4): the
  start (the computer read in Rust with `sysinfo`, the graphics card and screens from Godot), each flight (frame
  times, FPS, phases, the settings snapshot), the screens, a campaign day, setup's start, steps and run (the wizard and
  `iaf-sim`). Crashes (phase 5): a Rust panic, the crash page's fixed reason or the source file and line of its error, the watchdog's hang and an unclean exit
  (the running mark). The UI (phase 3): the first-run question (the setup wizard's page, or once in the Hangar), the
  General rows Usage data, Crash reports, Show what is sent, Delete my data and Privacy, and the Show what is sent
  screen.
- **Report a problem** ([front-end.md](front-end.md) §11): Settings → General opens the crash page's prefilled GitHub
  issue at any time, with a place for the player's words; the game sends nothing, and the issue holds no home folder.
- **Telemetry, the privacy page and the disclosure (2026-12-09, the user: "finish all telemetry";
  [telemetry-plan.md](telemetry-plan.md) §4.6, §7)**: the site builds the privacy page in English and Hebrew
  (`privacy/`, `privacy/he.html`, linked in the footer); `modern-iaf/README.md` holds the full disclosure in both
  languages, and `bundle.sh` copies the same text into each download's README.txt; the game manual's Settings,
  General section has the paragraph. privacy@moderniaf.fly forwards through Email Routing, and
  `https://privacy.moderniaf.fly` redirects (301) to the page.
- **More missiles at once in the prologue (2026-12-08, the user: "can we have more missles at once?!";
  [campaign-plan.md](campaign-plan.md) §13.2, §16.6)**: the allies' live drones and cruise missiles 34 → 68, A3, A4
  and the ballistic wave 3c moved onto 3a's intercepts, 64 smoke trails kept and 12 lit bursts. The most in the sky at
  once 61 → 96. On the Iris Xe the new peak's load costs about the same as the earlier peak's in single runs (frame 49 ms, CPU
  6.7 ms against 7.8 ms); the caps alone add about 1.5 ms of CPU at the earlier load (§16.6).
- **Bigger intercepts at night (2026-12-07, the user: "I want to see more action! booms and kabooms! more
  missles!", "if FPS isn't dropped dramatically"; [campaign-plan.md](campaign-plan.md) §16.3, §16.6;
  [../../docs/rendering.md](../../docs/rendering.md) §6)**: an intercept's flash swells into a fireball in about half a
  second; its burning pieces fall as long soft streaks; its light pulse lights the smoke near it; above 30 km a faint
  blue-pink sphere; the motors light more of their smoke; with Detailed effects at night the bright things bloom
  (night glow). Figures in Rust (`fx.rs`). Cost at the prologue's peak: GPU +0.3 ms on the build PC, about +1.8 ms on the Iris Xe (§16.6).
- **The air-defence fight's effects (2026-12-07, the user: "I want to see more action! booms and kabooms! more
  missles!"; [campaign-plan.md](campaign-plan.md) §16.3, §16.5)**: every interceptor's motor a bright point sized by
  its diameter and the newest smoke lit by it; at night the smoke as dark as its light; the re-entering warheads'
  glowing heads and tails; the jet drones' nozzles; an intercept's flash, fireball glow, falling embers and light,
  scaled by the warhead; its boom heard at the speed of sound. Figures in Rust (`iaf-avionics` `fx.rs`, `IafFx`).
  On the Iris Xe at the prologue's peak: the picture's CPU 13.1 ms on, 10.1 ms off; the frame 58 ms on, 68 ms off (§16.6).
- **The air-defence picture's per-unit work in Rust (2026-12-07, the user: "whatever can be in rust should be in
  rust"; [campaign-plan.md](campaign-plan.md) §16.6; [../../docs/ai.md](../../docs/ai.md) §27.5)**: the unit list and
  the radar's feed, the missiles' updates, the smoke's points (written into the meshes in place), the drones' step.
  The picture's CPU: build PC 3.41 → 2.08 ms; the Iris Xe figure is owed (7.72 ms before). The mission's entities
  are kept in Rust (`IafEntities`, 2026-12-07 and 08, three slices): the weapons' unit list and the radar's units, the
  batteries' targets and the ballistic missiles' placement, and every writer of a unit's place pushes it into the
  store, which the RWR, the data link and I-mode read. At the prologue's peak load on the Iris Xe the picture's CPU
  per slice: 13.15 → 8.56 ms, 8.56 → 8.07 ms, 11.91 → 7.69 ms (the last two runs with different loads, §16.6). The missiles are placed in the call that steps them (2026-12-13): at the
  default load 3.03 / 3.11 → 2.82 / 2.90 ms (§16.6). The unit list is made only for its readers (2026-12-13):
  2.83 / 2.91 → 2.43 / 2.47 ms. The batteries' ticks run on a thread, applied a frame later (2026-12-13): the sites
  0.66 → 0.33 ms, the picture 2.64 / 2.10 → 2.17 / 2.12 ms. The threats as multimesh instances are not built (about
  0.1 ms, and they would not look the same). The per-frame work shared (2026-12-14) brings it to 1.6–1.7 ms at the default load, inside the 2 ms
  budget (15 December 2026, the user's yes; §16.6).
- **The prologue flies: The Great Drone Night (2026-12-07, the user on the campaign tree: "I am ok with that, lets
  getting it started"; [campaign-plan.md](campaign-plan.md) §13.3; [../../docs/ai.md](../../docs/ai.md) §28):** the
  Campaign card's Start, with or without the Epic Fury map, and `./start-modern-iaf -- --mission 2101` fly it: Kidon 1,
  four F-35Is on Nevatim's runway at 00:00 on 14 April 2024, engines running. The flow is Rust
  (`crates/iaf-ai/src/raid.rs`): the Shahed-136, Shahed-238, cruise and ballistic waves on time, the Yemen drones with
  the element sent after them, Israel's five batteries, the Eitam's calls in English and Hebrew (scramble, picture,
  groups, leakers, the ballistic warning and its end, the zones, picture clean) and the pilot's own "airborne" and
  "on patrol" calls, the last layer so nothing hits
  Israel, and the end when the jet stops on the ground or is lost. Its debrief (the goal: nothing through the sector;
  kills by type and by whom, the ballistic missiles by layer, the flight landed, the time in a zone) is logged in the
  pilot log, the prologue counts as flown and day 1 is next; a quit from the pause menu is not flown. A raid needs an
  air-to-air store aboard (the one load rule). The drone is כטב"ם across the game. `test_prologue.gd`; Rust tests in
  `raid.rs` (both crates) and `batteries.rs`. The zones on the maps (2026-12-10, campaign-plan.md §16.7): the
  briefing map draws each with its name; in flight the zone the jet is in is a red ring on the moving map and its
  name on the DED's CNI page. Open: an AI-led flight's own CAP orbit.
- **Ballistic missiles and Israel's batteries (2026-12-07, the user, 6 Dec: "there is a great value in seen the
  missles fly in both ways"; [campaign-plan.md](campaign-plan.md) §16.4; [../../docs/ai.md](../../docs/ai.md)
  §27):** an Emad, Ghadr-1 or Kheibar Shekan comes down its arc from some 230 km up onto its aim point
  (`shared/ai/ballistic.gd`); the Shahed-238 and the Paveh and Quds cruise missiles fly as the Shahed-136 does
  (`drones.gd`). Arrow 3, Arrow 2, David's Sling and Iron Dome batteries stand on our side (`air_defence.gd
  spawn_battery`): each takes only the threats aimed into its defended areas, launches two interceptors straight up,
  and leaves to the others a threat they already fly at. The interceptors fly the physical missile and bring the
  threats down through the existing damage path; they never fly at the player. Each is drawn as its own model. The prologue places them. `crates/iaf-ai/tests/batteries.rs`, `modern-iaf/tests/test_batteries.gd`; the cost:
  `modern-iaf/tests/_air_defence_bench_shot.gd`.
- **The campaign screens and the war by numbers (2026-12-07, the user: "3. ok"; [campaign-plan.md](campaign-plan.md)
  §11, §17 phases 1–2; [front-end.md](front-end.md) §2.3):** the Missions screen's Campaign card opens the Campaign
  screen (Epic Fury, and Near future "Coming soon"; the panel with the day, the goals, the losses and the
  home front; Start over, Start or Continue), the day (the ATO's packages, the pick marked by the pilot's initials and
  renumbered Kidon 1, pairs and the tanker dimmed, the side panel with the route sketch, Briefing and Fly) and the day's
  results (each target's result, the enemy's day, our losses, the home front and the intercept stocks). Without the
  Epic Fury map the card says "Map needed", the panel says why in one line and Open Setup ticks the map's row. The
  war is `crates/iaf-campaign` (the record, the state, the planner, the resolver, the goals; 40 days resolved
  headless) through `IafCampaign`, saved per pilot in the pilot log's `campaigns` table. The prologue flies its own
  mission; the days fly the missions below.
- **Epic Fury's days fly (2026-12-08, the orchestrator's brief of 8 Dec; [campaign-plan.md](campaign-plan.md) §7.3,
  §7.4, §9.3, §17 phase 6):** a day's Briefing and Fly write the picked flight's mission from the war
  (`iaf_campaign` `State::mission`, compiled in the game by the missions' compiler into the records' folder): the
  four-ship cold at its base, its route over the tanker and the push point to the target steerpoint and home, the
  day's time, date and weather, the record's load (a strike's needs an air-to-ground store, the one load rule), and
  every unit still standing in the target's area, placed by the range's placer with its campaign id (the sites are
  live, radiating once the jet nears them). The flight ends when the jet has landed and stopped, or is lost
  (`flight/campaign_day.gd`, the rule in Rust); then the day is resolved with what it did (each unit's parts lost,
  the flight's jets lost) and every other flight by numbers, and the sortie is logged with its debrief. A quit writes
  nothing. Checked by `IafCampaign`'s Rust test (two wars, every day, every flight that can be picked: the mission
  compiles, passes the load rule, and a flight's result goes back into the war), `modern-iaf/tests/test_campaign.gd`
  and `modern-iaf/tests/test_campaign_day.gd`. Open: below.
- **The strike targets are drawn (2026-12-08, the orchestrator's brief of 8 Dec; [campaign-plan.md](campaign-plan.md)
  §16.10):** a day's launchers as the Emad's semi-trailer launcher with its missile, its radars as the Matla-ul-Fajr,
  its command posts as the Thar-Allah headquarters and its plants as Qods Aviation's halls
  (`tools/enemy_models/targets.py`): textured and baked vehicles on the Iveco Trakker tractor (CC BY 4.0), textured
  buildings on their OpenStreetMap outlines, each matched to its reference photographs; the cost on the Iris Xe in
  §16.6. Pictures: `modern-iaf/tests/_target_models_shot.gd`.
- **The hardened aircraft shelter model (2026-12-10; [campaign-plan.md](campaign-plan.md) §16.10):** a concrete
  barrel vault with a rounded back and a flat headwall with sliding doors, as the shelters at Isfahan's 8th Tactical Air
  Base (`tools/enemy_models/targets.py` `hardened_shelter`), approved by the user on 12 December 2026; the
  `target_shelter` record draws it at each shelter's place, its doors to the place's heading. Pictures: `modern-iaf/tests/_target_shelter_shot.gd`.
- **True headings and the sky by position (2026-12-10, the user: "do everything you don't need me into it";
  [terrain.md](terrain.md) §17, §18.3):** every heading and bearing the player reads or hears is true, the grid's
  turn at the jet added (8–11° over Iran, about 1° over Israel): the HUD, the helmet, the DED, the EHSI and its
  heading marker, the HSD, the F-35I's displays, the AWACS's and Eitam's calls, the briefing's and the kneeboard's
  runway headings. The sun, the moon and the stars stand where they stand over the camera (Rust: `iaf-avionics`
  `sky.rs`, `frame::convergence`).
- **The Epic Fury map's look: relief, rock, snow, the target towns' buildings and lights (2026-12-06, the user on A167:
  "yes please do all of the easy one, and calculate how bad is 32m"; [terrain.md](terrain.md) §19,
  [scenery.md](scenery.md) §10):** far nodes are lit by a per-pixel normal from the heights, so the ridges keep their
  relief; on the 32 m and 64 m colour the slopes are darker, greyer rock and the near ground has patches, grain and
  gullies; a dated flight in winter (a mission's `date`, a Scramble) has white snow above each map's line by month
  (`modern-iaf/data/snow.json`: the Hermon from 1,600 m in January, the Zagros 2,400 m in March), lower on north
  faces; in winter the theatre's rain-fed ground is greener by month and by the year's rainfall (`modern-iaf/data/green.json`,
  [terrain.md](terrain.md) §19.6: full in February and March on the Galilee, the Golan and the hills, none in the
  Negev and the desert); the target areas have 2,621,920 buildings with their city lights at night: OpenStreetMap's 275,590, and
  Microsoft's footprints where OpenStreetMap has none (Tehran 30 % → 94 % of its streets built up, Hamadan 7 % → 99 %). The lights
  cost about 1 ms of GPU time over Tehran at night (Tel Aviv 1.3–3.8 ms). GPU time on the
  Iris Xe laptop at 2560 × 1440, every setting on: up to 1.1 ms more over the map (3–4 % of a frame), none over the theatre's low ground; over the Hermon in January within the runs' spread (terrain.md §19.4). 32 m colour along the whole route is costed, not
  built (terrain.md §19.5: +10.9 GB download, +0.29 GB on disk).
- **The Epic Fury map: Jordan, Iraq and Iran (2026-12-06, the user on the campaign plan's option E: "Yes, bring full
  cost for all options", then "yes" to its download list; [terrain.md](terrain.md) §18):** an optional setup step
  (`iaf-sim terrain-iran`, off in the wizard until ticked) builds a second ground tree east of the theatre in its UTM
  36N frame: 32 m colour and full GLO-30 heights over Tabriz, the west (Kermanshah to Arak) and Tehran to Isfahan, 64 m
  elsewhere from Jordan to Iran's east, the target areas' roads. The game streams it beside the theatre, so a sortie
  flies over ground from home to Iran and back; heights (`IafHeights`, one tree per theatre) and Roads Detailed cover
  it. The theatre is not built again. Built in 33 min from 14.8 GB of sources, 644 MB on disk. On the Iris Xe laptop
  (1920 × 1080, every setting on) a frame over the map takes 14–20 ms of GPU time, against 21 ms over Israel. Since
  10 December 2026 its water is water ([terrain.md](terrain.md) §18.6): the Caspian, Lake Urmia, the reservoirs and the
  Iraqi lakes and marshes, found in its own heights (GLO-30 makes water flat) as the map's own surface types, which
  the flight model and the water shader read outside the theatre; and its main roads, whole from Tabriz to Isfahan
  across the target areas' edges and the ground between them, are merged into the theatre's when the road layer
  opens, so the convoys' routes and the road queries use them (Roads Detailed off too).
  The moving map (the HSD, the TSD page, the PCD's TSD) draws its land and lakes east to 56° E and north to 41.2° N
  ([cockpit.md](cockpit.md) §8 "TSD map"), and the briefing map scrolls over the whole map with its ground colour and
  its main roads ([front-end.md](front-end.md) §10). The Caspian's open sea where WorldCover has no tile
  takes the colour and mottling of the sea around it ([terrain.md](terrain.md) §18.6), and the briefing map names its
  towns from the extracts on disk (§18.8).
- **The F-35I's grips and rudder pedals (2026-12-28, the user on A255: "the controllers seems a bit odd and what it the
  bit stange bars?"; [../../docs/f35i.md](../../docs/f35i.md) §4.6,
  [research/f35-cockpit.md](research/f35-cockpit.md) §2.9, §2.10):** the side-stick and the throttle have the real
  grips' shape and all their switches (parts of the grip, not clickable: the keys work them). The bars under the
  display are the real jet's rudder pedals, whole, in open knee wells. The stick's shape and switches are traced from its
  maker's views and checked on the mock-up's photo (the user on A265: "the lower button is too low"). Open: the pedals'
  exact size.
- **The F-35I's knee wells after the photos; its pilot clear of the cockpit (2026-12-04, the user on A164: "Match real
  photos"; [../../docs/f35i.md](../../docs/f35i.md) §4.1 "Knee wells", [cockpit.md](cockpit.md) §5.3):** the knee
  wells are open beside the centre pedestal, from right under the display, as in the mock-up's photo; the master caution and engine fire lamps sit on a housing no taller than their
  insert. The seat sits 4.5 cm down its height travel. Neither body (the man's, the woman's) cuts the cockpit at any
  of the throttle's places (`pilot.py`'s `PILOT clear of the cockpit`).
- **The speedbrakes drawn as they are, and a real flight's net (2026-12-04, the user on the hook films: "why the air
  brake are open", "the AWACS voices are still going after the point"):** the jet's model draws the 6-DoF jets'
  speedbrakes as open as the flight model has them each frame (`aircraft_model.gd` `speed_brake_open`); a ground start's open
  speedbrakes no longer stay drawn open in the air until the switch is worked. On the radio a wingman's "break" is said
  right after the line being said, ahead of the lines waiting, and once the player's jet is destroyed the flight's
  net is no longer heard (`flight_sounds.gd` `phrase_group`, `radio_stop`; `Settings.real_radio_net`, Modern IAF only;
  sources in [radio.md](../../docs/radio.md) §5). Every line queued is said in order, and on time compression the radio
  speaks at the clock's rate (the user, 2026-12-04: "if time is x4 then it should speak x4"; `flight_sounds.gd`
  `_radio_rate`, pitch_scale, so the voice's pitch rises with it). `test_switch_keys.gd`, `test_radio_late.gd`.
- **The pilot's body clear of the cockpit, its suit's cloth and the kneeboard at the knee (2026-12-04, the user on A164:
  "the body are passing through the central console", "The board isn't on the knee", "It is rendering but like a smooth
  without any fabric"; [cockpit.md](cockpit.md) §5.3):** in the F-16s neither body (the man's, the woman's) passes
  through the centre pedestal, the panel or a console at any of the throttle's places; the legs narrowed across from the
  knee down, the woman's pedals adjusted back. The flight suit shows creases and a heather; the kneeboard sits over the
  right knee. Built by `tools/f16d/pilot.py`, which prints what each body cuts.
- **A new pilot's body, a man's and a woman's (2026-12-03, the user: "can we try to find a better body model maybe? it
  doesn't looks great", "see if we can have female body based on the character", "It should follow the female/male in
  the pilot record"; [cockpit.md](cockpit.md) §5.3):** every jet's 3D cockpit shows a MakeHuman body (MPFB 2) in an
  IAF sage flight suit with the zip, the velcro name field, the sleeve's pen pocket and the flag's plain patch, under
  a grey-green G-suit with thigh pockets and a pale blue-grey harness; gloves on the grips, a kneeboard strapped on
  the right thigh. A pilot whose Gender on the Pilot screen is Woman
  flies with the woman's body. Test: `test_cockpit_view.gd`.
- **Settings → General (2026-12-03, the user: "can we move updates and language to the same "general" settings
  page?", "and move it to the buttom"; [front-end.md](front-end.md) §14):** the last section holds the Language row and
  Updates on start. Test: `test_front_end.gd`.
- **The pilot's body in the F-35I; the legs re-posed in every jet (2026-12-03, the user on A155: "the legs seems a bit
  strange"; "also in the adir there is no pilot, why?"; [cockpit.md](cockpit.md) §5.3):** the F-35I's 3D cockpit
  shows the pilot's body as the F-16s do (`f35i_pilot.glb`), the right glove on the side-stick, the left on the
  throttle (following its slide), the feet on the pedals, the seat and harness on the US16E; it hides with the head
  off the seat and on Alt + H / Alt + G, and the head bends forward over it looking down. In every jet the knees end
  under the panel's lower edge and the legs are narrower. Test: `test_cockpit_view.gd`.
- **The sim's music (2026-12-03, the user: "A152 is approved and very very awosome"; [sound.md](sound.md) §1.12):**
  the sting plays once at the start (as the splash gives way to the Hangar), then the main theme loops with no gap on every front-end screen; Fly
  fades it out over 6 s, and back in the front end it plays again. Our own music, CC BY-SA 4.0, played by the
  FluidR3_GM SoundFont (credited on the wizard, the Credits page and the credits roll). It plays at the stored music
  volume and Mute; the Sound page's Music slider sets it, and the playing theme follows at once. Tests:
  `test_music.gd`, `test_front_end.gd`.
- **The instructor speaks Hebrew (2026-12-03, the user: "so lets do it"; [sound.md](sound.md) §3.1,
  [training.md](training.md) §17.3):** with the game in Hebrew every instructor call of every lesson plays in
  BlueTTS's `tamar` (`he/tamar/ins_*.ogg`, `insr_*.ogg`), the subtitle its lesson file's Hebrew line; each English
  term and figure in a line has one Hebrew reading (`voices.json` `he.terms`, `he.ipa`), and `iaf-sim own` refuses a
  line with a term left unread. The lines are spoken Hebrew written from their meaning (sound.md §3.1 its sources), at speed 1.0, each clip ending
  in 1 s of silence; they tell the pilot in the singular, in the gender picked on the Pilot screen (a line's `he_f`,
  its clip under `he/tamar/f/`); a runway is said with its leading zero ("אפס שבע שמאל"). Tests:
  `cargo test -p iaf-tools --lib sim:: calls`, `test_instructor_calls.gd` (the Hebrew clip, the subtitles' times in
  both languages).
- **Every cockpit switch clicks; a scripted stick reads the switches (2026-12-03, the user on the start-up film's
  findings: "Fix all"; [sound.md](sound.md) §1.11, [cockpit.md](cockpit.md) §5.2):** a start-up key (MAIN PWR, JFS,
  avionics, INS, canopy), every panel switch's key or joystick button and a click on the INS knob, the JFS switch or
  a toggle play the game's switch click once (`IafCockpitSound.switch_sound`, one rule for the keys and the 3D
  cockpit; the stick's and the throttle's switches play none). A test's or a film director's scripted stick takes the
  stick and the rudder only: the SPD BRK switch, the trim, MPO and STORES CONFIG are read as in any flight (a player's
  joystick and keyboard stick never skipped them). Tests: `test_one_click.gd` (Ctrl + B and the INS knob),
  `test_switch_keys.gd` (the speedbrakes with a scripted stick), `cargo test -p iaf-flight cockpit_sound`.
- **Phases 5 and 8, air-to-ground and threats (2026-11-29, the user: "ok do everything beside the text, I will do
  it", then "go with opus agnet on phases 5 and 8 wording and fix where you think it should";
  [training.md](training.md) §18.3; [training.md](training.md) §16.12, §16.13):** each phase's five lessons for the F-16D at Ramat David, the F-16I at Ramon and the F-35I at Nevatim, each
  a full sortie to the Ovda range: a mission per jet (menu ids 3511–3553, 3811–3853), the lesson files' structure
  (the briefing's sections, the Lesson tab's steps, the calls' triggers, five diagrams' geometry), the graded items
  measured from the recording (lesson 8.1's countermeasure time from the recorder's `countermeasure` key event, 30 Nov), check rides 5 and 8, with their briefings, Lesson tab steps, calls, graded items'
  texts and manual sections written in English and Hebrew. Checked by `course` and `training` tests
  and `modern-iaf/tests/test_course_range_lessons.gd`.
- **The training range by Ovda (2026-11-28, the user: "The range should be in the same place always";
  [training.md](training.md) §18.1, [data-formats.md](data-formats.md) §5.2):** one range for every course's
  air-to-ground and threat lessons, as world data (`data/ranges/ovda.json`, compiled by `iaf-sim missions`): its area
  north of Ovda, a bombing circle with a T-72 hulk as the bull, a strafe row of four panels, an S-300, a Tor and a
  ZSU-23-4 site, and range control's station. A mission names it with `range` (and `range_threats` for the sites);
  in flight the targets stand as ground units the sensors, weapons and scorer take, and the sites run as the enemy's
  air defence. The real range's name and layout are not published: all of it is inferred. Phases 5 and 8 fly to it.
  The scoring rings lie on the ground as
  painted tyres, the hulks look derelict, and the moving target is a sled on a cable behind a tractor. Checked by
  `modern-iaf/tests/test_range.gd`.
- **Phase 3's lessons, navigation and instruments (2026-11-28, [training.md](training.md) §18.3 phase 3;
  [training.md](training.md) §16.10):** the six lessons (waypoint navigation at 15,000 ft, low-level navigation at
  500 ft, the instrument approach in cloud by the TACAN fixes and the ILS, the systems failures one after the other,
  the low route by night, check ride 3 at night) for the F-16D at Ramat David, the F-16I at Ramon and the F-35I at
  Nevatim: a mission per jet, the briefing's eight sections with five diagrams, the notebook's Lesson tab and the
  instructor's calls in English and Hebrew. Their items are measured from the recording against the mission's route
  and runway (the steerpoints' passes, the times, the heights, the ILS's dots, the failures' steps); the call test
  `steerpoint:<n>`; a mission's own `weather`, which Modern IAF now draws (its rain setting `mission`). The
  instructor's clips (Kokoro `af_aoede`).
  `course`, `training` and `calls` tests, `test_lessons_navigation.gd` (lesson 3.1's route flown on the NAV
  autopilot in the three jets and graded).
- **The player's autopilot on the 6-DoF (2026-11-28, [../../docs/ai.md](../../docs/ai.md) "A jet on Modern IAF's
  6-DoF"):** LEVEL and NAV bank and pull within the wing's lift at 15° α, as the AI's route loops: the three jets fly
  a route on NAV at 380 kt or more.
  Test `sim_fm0::tests::the_sim_jets_fly_a_route_on_nav`.
- **The formation phase's lessons (2026-11-28, [training.md](training.md) §16.8, [training.md](training.md)
  §18.3 phase 4):** the six lessons of phase 4 for the Barak, the Sufa and the Adir: as number two behind an AI lead
  (the wingman lesson, tactical formation, at night), leading a pair and a four-ship, and check ride 4 as Kidon 1-3.
  A mission's `start.seat` puts the player in an AI lead's flight: the lead starts, waits for the player's engine,
  takes off in pairs with the player beside it and gives its orders from the mission's `lead_plan` (the shapes, the
  rejoin, close up and spread out, the tac turn and the in-place turn, said in the wingmen's voice); `start.pairs`
  the take-off in pairs. The tactical turns are the AI lead's (CNATRA P-1221: the outside jet first, the inside on
  its nose, the sides swapped). The items `formation_position`, `rejoin_time`, `flight_commands` and
  `flight_landed` are measured from the recording. `crates/iaf-ai/tests/lead.rs`,
  `modern-iaf/tests/test_formation_lessons.gd` (4.1 and 4.2 flown end to end per jet by a test pilot, the AI
  wingman's tree on the player's jet: `IafAi.pilot`).
  The lead's talk to the tower is not voiced.
- **Phase 6's lessons (2026-11-28, [training.md](training.md) §18.3 phase 6; [training.md](training.md) §16.9):**
  the AWACS check-in and picture, the vectors to a contact with the hand-off (JUDY), air refuelling, the tanker at
  night and check ride 6, for the Barak, the Sufa and the Adir from their home bases (15 missions, menu ids
  3611–3653); the AWACS page's Check in and Judy with their voices; the tanker's events for the player in the
  recording and its navigation lights and strobe; the phase's five graded items measured from the recording; a
  mission's drones can be known to the player. The instructor's calls wait on the tanker's events
  (the call engine's `tanker:` test). `course`, `training` and `calls` tests, `iaf-ai awacs`, `test_course_control.gd`.
- **The instructor's calls in flight (2026-11-28, [training.md](training.md) §18.2.3;
  [training.md](training.md) §17):** each lesson's calls as data, fired in order by the flight's state in Rust (any
  number of calls on a step, any number of lines in a call), the start-up calls left out once phase 1 is passed, none
  in a check ride; the voice Kokoro `af_aoede`, on the F-16s' intercom without key clicks, from the F-35I's second
  jet on the radio; English and Hebrew subtitles. Each lesson's calls are its lesson file's (training.md §16), lesson
  1.1's the first; lesson 2.2's script (Approvals A136) goes into the pattern phase's file. "My controls" starts the
  F-16 demonstration. `calls` tests, `test_instructor_calls.gd`.
- **Lessons 1.1 and 1.2 say where each switch is (2026-12-22, Approvals A224; [training.md](training.md) §16.2, §16.4):**
  the instructor names the switch and its panel, the checklist names the place of every switch these lessons ask for,
  and the power off too early does not end the lesson: the instructor says to bring it back. `calls`, `training` and
  `sim_voices` tests, `test_instructor_calls.gd`, `test_course_lessons.gd`.
- **The training rings on every lesson's steps (2026-12-14, [training.md](training.md) §11):** every card item a lesson
  asks for rings its part on all three jets, the F-16s' engine lights and speedbrakes included; the body hides off a
  ringed switch it covers as posed (the left glove at OFF over MAIN PWR). `test_training_rings.gd`.
- **A lesson's briefing, debrief, notebook tab and logbook box (2026-11-28, Approvals A132–A135;
  [front-end.md](front-end.md) §10.3, §13.1, §3; [training.md](training.md) §11, §16.5):** a lesson of the list opens
  its briefing in the IDF order (Mission and Target on the card; enemy, our forces, weather and area, Execution with
  its diagrams, the graded items with their standards, coordination and safety, command and signal on the text card);
  its debrief in the IDF's order (the faults as numbered pins on the map, each item's standard, flown value, gap, grade
  and the instructor's comment, the conclusions with the lesson's grade and the tips; MARGINAL stamped); the
  notebook's first tab LESSON (the steps, the diagrams in its ink with their points, the graded items' standards); the
  Pilot screen's training course box per jet. The lesson files' diagram format and the course items' comments, tips
  and places in Rust. `course` and `training` tests, `test_training_lesson.gd`, `test_course_lessons.gd`.
- **Phase 1's lessons (2026-11-28, [training.md](training.md) §18.3 phase 1; [training.md](training.md) §16):**
  the lesson content's shape (one file per phase: the missions by jet, the briefing's eight sections, the notebook's
  Lesson tab, the instructor's calls with their tests) and phase 1 in it for the Barak, the Sufa and the Adir at their
  home bases: cockpit and power, engine start and INS, taxi and radio, the night start-up and taxi, check ride 1; 15
  missions of the new kind `lesson`, scored every 3 s with their end read from the recording and the course's items
  graded; the card holds what a lesson asks for and opens a ground lesson's shutdown on its spot; the lesson's own
  shutdown is no fault; the tower's radio check (menu 5); the night lighting items; the recorder's `power` column.
  The calls are played by the call engine ([training.md](training.md) §17); the briefing's sections and the Lesson tab are shown by
  the lesson screens (above). `course` and `training` tests, `test_course_lessons.gd`. Phases 1 and 2 fly a clean
  jet, no stores and no tanks, whatever the pilot stored (3 Dec 2026, [training.md](training.md) §16.2).
- **The training course's screens (2026-11-28, Approvals A130 and A131; [front-end.md](front-end.md) §2.2,
  [training.md](training.md) §18.5):** Missions → Training opens the Hangar jet's course: eight phase cards in
  two rows of four, each with its number, title and lessons passed of its own, the title line the course's lessons
  passed of 47, counted per jet (a Marginal counts as passed). A phase opens its lessons, numbered 1.1, 1.2 …, each
  with its title, one line on what it trains (the course's `line`) and the best grade (Pass, Marginal, Unsatisfactory,
  Not flown yet), beside them a panel on the lesson under the focus or the pointer. The Missions screen's Training
  card shows the course's count. The Hangar's jet card shows no training box. The ten training missions are
  listed in no section (the user, 28 Nov 2026: "The current existing train should be deleted, o/c. It replaces
  them"); their ten files are test fixtures only: the cockpit, weapons, AI and avionics tests start them (and
  `--mission <id>` for a developer), no player screen lists them. `test_training_phases.gd`, `test_front_end.gd`,
  `test_hangar.gd`.
- **Phase 2's lessons, the pattern and landing (2026-11-28, [training.md](training.md) §18.3 phase 2;
  [training.md](training.md) §16.6, §16.7):** the eight lessons (take-off and first flight, the overhead break, the
  touch-and-go and go-around, high AoA and G, the abort and engine fire, the flameout and air start, the night pattern,
  check ride 2) for the F-16D at Ramat David, the F-16I at Ramon and the F-35I at Nevatim: a mission per jet, the
  briefing's eight sections, the notebook's Lesson tab and the instructor's calls in English and Hebrew; lesson 2.2's
  F-16 calls are the A136 script. Their items are measured from the recording against the jet's figures in its aircraft
  definition (the take-off speed, the final's AoA, the slow flight, the corner speed). A check ride plans its
  unannounced emergency and grades only the items its mission gives occasion for (training.md §13.1: a tanker's items
  with a tanker, the formation's with a flight, the night lighting at night) and the emergency items its flight gave
  occasion for. Lesson 2.5 has two
  engine fires. The F-35I's instructor joins after the take-off and leads lesson 2.2's pattern. Nine manoeuvre
  diagrams (the overhead break, the go-around, the flameout pattern …) as data. Since 2026-11-29 each runway end has
  its circuit side (`data/circuits.json`, [training.md](training.md) §14.1: Nevatim's circuit south of its runways,
  the other bases left-hand): the autopilot, the AI and the grading's downwind follow it, the briefing and the
  notebook name it and mirror the diagrams on a right-hand end. `course`, `training` and `calls` tests,
  `each_bases_pattern_side_is_its_data`, `failures::a_lesson_has_a_fire_on_the_roll_then_one_in_flight`,
  `test_lessons_pattern.gd`.
- **Failures a lesson starts (2026-11-28, the training plan's §6):** a mission, a check ride's pick or the dev hook
  starts an engine fire (on the take-off roll or in flight), a flameout, hydraulic system A or B, the main generator,
  both generators (with or without the EPU's automatic start), the FLCS's standby gains or a gear fault, on the F-16D, the F-16I and
  the F-35I (no EPU or F-16 hydraulics: refused for it). Each shows its real lamps, fault list lines and ICAWS
  cautions, MASTER CAUTION and the voice, acts on the flight model, and answers to the real checklist's steps, which
  the notebook's EMERGENCY tab holds ([training.md](training.md) §15). A check ride's pick maps onto them (`IafFlight.plan_course_emergency`), planned at the check ride's start. `failures.rs`, `sixdof.rs failures::*`,
  `test_failures.gd`.
- **The training course's records and rules (2026-11-28, [training.md](training.md) §18.2.4, §18.2.5, §18.3;
  [training.md](training.md) §13):** each jet's course as data (eight phases, 31 day lessons, 8 night lessons, 8
  check rides, each lesson's graded items with their standard), the grades in Rust (each item Unsatisfactory to Above
  average against its standard, the lesson Pass, Marginal or Unsatisfactory), the debrief record's gap and grade per
  goal, the lesson's grade and the faults with their place on the track, the course logbook (each lesson's best
  attempt, each phase's progress, the next lesson) and the check ride's unannounced emergency (the pick and the time).
  The training missions grade the same way.
  `course` and `training` tests, `test_training_grades.gd`.
- **The instructor flies (2026-11-28, [training.md](training.md) §18.2.3; [training.md](training.md) §14):** the
  overhead pattern on the autopilot (the initial, the break over the touchdown zone, the downwind 1 NM abeam on the circuit's side, the
  descending base turn onto a final 1 NM out, the landing). The F-16 instructor's "My controls" flies the player's jet
  through it, the stick and the throttle moving in the 3D cockpit, then "Your controls"; the F-35I instructor flies a
  second F-35I, as Kidon 1-2 beside the player or leading the pattern ("Follow me"). Dev hooks and subtitles only: no
  lesson starts it yet, and the voice comes with the course's script. A laden jet over hilly ground, a join at 440 kt
  abeam the initial and a join far from it fly it too (2026-12-01): every touchdown under the gear's 10 ft/s, on the
  runway 115–275 m past the lineup (the final aims 100 m past it).
  `overhead_pattern_on_the_sixdof`, `overhead_pattern_laden_over_hills`, `test_instructor_demo.gd`,
  `test_instructor_lead.gd`.
- **The canopy's glass by the viewer's side (2026-12-03, the user: "it looks clear from inside and the tint from
  outside"):** on all three jets the canopy is clear from the seat whether shut, moving or open, and tinted from
  outside ([cockpit.md](cockpit.md) §5.6). `test_canopy_spider.gd`.
- **Hidden state machines, clarity: the start-up switches and the canopy (2026-11-25, the audit's #10 and #11):**
  MAIN PWR, the JFS and RDR ALT are each one position in the flight model, and the canopy's travel, its switch, the
  lock lever and the Canopy key's sequence moved into the flight model ([cockpit.md](cockpit.md) §5.2, §5.6); the
  game draws it. No change in play.
- **Hidden state machines, bugs and risks, part 2 (2026-11-25, the audit of 25 Nov):** a training run whose scorer
  keeps failing ends, failed, with "could not be scored" in the debrief, and a fail's hold before the debrief runs on
  sim time ([training.md](training.md)); the frozen CCIP pipper tracks again after the last bomb and when the HUD
  leaves the bomb modes, and the pod leaving A-G ends the laser key's latch ([weapons.md](weapons.md)).
- **Hidden state machines, bugs and risks, part 1 (2026-11-25, the user: "run a job to find all hidden state machines
  and audit it", then "fix all that you found in your review"):** the ejection stops the engine by its phase, so the
  ENGINE and HYD/OIL cautions light ([training.md](training.md) §7); Start engine over an open canopy lowers it, then
  locks the lever ([cockpit.md](cockpit.md)); the DGFT / MSL OVRD switch's position is kept in Rust and the master-mode
  keys wait while it is thrown ([ufc.md](ufc.md) §5); SEMI's consent request lapses when the threat is gone
  ([ews.md](ews.md)); a receiver leaving the boom in contact (ejected, fatally hit, called back) is disconnected, and
  the first in the tanker's queue loses its turn after 5 minutes while others wait
  ([research/air-refuelling.md](research/air-refuelling.md) §8.3); a wingman's joker and bingo calls are armed again
  after a refuel; the updater's Later stops the check and the unpack, and Close quits the copy that could not put the
  old version back ([../../docs/release.md](../../docs/release.md) §7); setup refuses a second run until the first
  one's thread is done; an AI pilot given the same manoeuvre on a new target starts it again, as the exe does
  ([../../docs/ai.md](../../docs/ai.md) §5).
- **The Givatayim fly-by's faults (2026-11-25, the user: "no loose corners";
  [../../docs/real-hud.md](../../docs/real-hud.md) "DASH helmet", [../../docs/rendering.md](../../docs/rendering.md) §6,
  [../../docs/scenery.md](../../docs/scenery.md)):** the Sufa's and the Barak's helmet display blanks while the head
  looks into the cockpit (CKPT BLNK ON on the DED): its cross and numbers no longer draw over the canopy rail and the
  consoles; looking out to the side it shows as before; the Adir's helmet display is unchanged. The town's buildings
  take a material per model instead of an instance uniform: over Tel Aviv at 300 m the log had 1,039 (Sufa) and 1,145
  (Barak) "Too many instances using shader instance variables" errors, now none, the same picture; on the laptop's Iris
  Xe (Everything on, 1080p) the frame over Tel Aviv took 37.5 / 36.0 ms at 150 / 300 m before and 36.0 / 35.6 ms after.
  The engine's heat haze never bends the town or the sky over the jet's own body. With Scenery Detailed the far
  towers keep their rows of windows (box-filtered, the same mean colour) instead of plain one-colour boxes. Pictures:
  `modern-iaf/tests/_flyby_shot.gd`.
- **Only radio over the flight; no reason lines; no pane on Updates (2026-11-25, the user's third notes on A86, A98,
  A101; [front-end.md](front-end.md) §8, §14):** every in-flight line that is not a radio call (switch states,
  refusals, damage, cheats, the training's "To complete" and wrong-runway lines and its fail banner) is gone from the screen and kept in
  the recorded flight; the AWACS page dims a request it cannot take without a reason line; Settings → General → Updates on start shows no
  explanation pane. The game manual (English and Hebrew) explains each. The CMDS manual program shows on the CMDS
  panel's PRGM knob, added to the F-16 cockpit model on 2026-11-25 with the MODE knob's six positions
  ([cockpit.md](cockpit.md) §5.13).
- **The enemy's dogfight moves and the air-defence network's shared tracks (2026-11-25, the user: "no loose corners";
  the enemy-AI list's "IADS network, enemy-fighter BFM"; [ai-plan.md](ai-plan.md) K4–K6, X4;
  [../../docs/ai.md](../../docs/ai.md) §15.1, §15.5, §17, §18.2):** a MiG-29A in the dogfight also flies the reversal
  (it slows into an attacker closing fast so the attacker overshoots), the flat and rolling scissors, and the
  extension (away at full power when low on energy in the bogey's rear quarter, then back by the intercept), by its
  skill's tactics; it fires its R-73 on a bogey its pilot sees (the helmet sight), without its radar. The S-300
  network takes its fighters' radar contacts and the sites' tracks into its picture: a site cued on a MiG's track fires
  with its own search off, and the GCI vectors on a jet below the search radar's horizon that a site or a MiG holds.
  The crews' emission control and move by skill: a High crew's search radiates 20 s a minute while it is alone and
  idle; after an engagement a crew moves 60 s (Low), 20 s (Medium) or 5 s (High) after its last track. Tests:
  `crates/iaf-ai/tests/dogfight.rs`, `net.rs`, `sites.rs`, `modern-iaf/tests/test_bfm_iads.gd`. No mission places
  one.
- **The full AWACS (2026-11-25, the user: "Full AWACS"; "The eitam should be in the sky in makes sense place - where
  it not directly in the middle of the flight. It's ai should know to run away if needed or call for help"; ai-plan
  C1, C2, K10; [../../docs/ai.md](../../docs/ai.md) §24):** the radio menu's third page asks the AWACS for a picture,
  bogey dope, declare and the vectors to the target, home and the tanker; it answers in NATO brevity (BRAA from the
  player), voiced in English and Hebrew, and a request it cannot take is dimmed (since 2026-11-25 without a reason line: the game manual says when). In Scramble the Eitam
  (our own G550 CAEW model) flies a standoff racetrack behind the flight's way at 41,000 ft; a hostile group near it
  sends it away at Mach 0.85 with a call for help ("threat ... Eitam retrograding, commit"). Its radar feeds the
  picture, the contact calls and the data link; the enemy can shoot it down, which ends the service. `test_awacs.gd`, `cargo test -p iaf-ai --lib -- awacs`, `--test eitam`.
- **A second of silence after every call; the AWACS's Hebrew terms (2026-11-25, the user on Approvals A99;
  [sound.md](sound.md) §5.2, [../../docs/ai.md](../../docs/ai.md) §24.2):** every keyed call (the tower, the AWACS,
  the wingmen, the tanker, the player; both languages) ends with 1 s of quiet after the squelch's click (0.2 s
  before), so a call no longer sounds cut. In Hebrew the AWACS's vector is כיוון ("כיוון 040", "כיוון למטרה") and
  its picture תמונת מצב, on the menu, in the subtitles, the voices and the manual. `sim_voices::tests`.
- **The Eitam's look and flight (2026-11-25, the user: "The eitam looks strange, only white. look online for pics, look
  for a better model"; [../../docs/ai.md](../../docs/ai.md) §24.3, [flight-model.md](flight-model.md) §9.22):** its
  model matched to photographs of the IAF's CAEW (the drooped nose radome, the tail radome, the side cheeks, the
  satcom bullet, the flight deck's six dark windows in thin frames; white with the blue cheatline, the roundels,
  537 and ISRAEL AIR FORCE); it flies on its own 6-DoF (the G550's wing, weights, BR710s and limits; its ceiling fit
  to 51,000 ft) under the autopilot's steer loop, banking 25° in its turns. No free G550 CAEW model was found
  (Sketchfab, FlightGear, CGTrader: only plain Gulfstreams).
- **Air refuelling (2026-11-25, the user: "Air refuelling", "it should be in coms, if available (not for every
  mission) and ask and get approval to start"; [research/air-refuelling.md](research/air-refuelling.md) §8,
  [../../docs/ai.md](../../docs/ai.md) §25):** a KC-46A Gideon or a 707 Re'em (our own models, `tools/tanker/`, with the
  most detail where a receiver looks; pictures: `modern-iaf/tests/_plain_models_shot.gd`) on a left-hand racetrack at
  30,000 ft, on half of Scramble's flights (out of the S-300's reach, over the sea north-west of
  Haifa or off Caesarea, or the southern Negev), a mission's `tanker`, or `--tanker kc46|reem`; a
  friendly contact on the radar. The radio menu's Tanker page (only with a tanker): "Request refuelling", then the
  boom operator's clearances; the door (Shift + F1: the F-16's AIR REFUEL switch, the F-35I's door on the PCD's FUEL
  portal), the boom flown into a receptacle held at the contact position, the pilot director lights, the fuel at
  3,000 lb a minute (Re'em 2,000), disconnects on the envelope's limits, A/R DISC (Shift + F2) or full, breakaway;
  the F-16's RDY, AR/NWS and DISC lamps; the external tanks hold their fuel with the door open, and the door is drawn
  open on the jet's model (the F-16s' slipway, the F-35I's door up; research §8.2). The wingmen's
  command "Refuel": each refuels in turn and they rejoin; each closes on a guided way that keeps it clear of the tanker
  and the other jets. The AWACS's "Vector to tanker" answers with a tanker in
  the air. The notebook's AIR REFUEL tab (only with a tanker; the user: "the notebook should have air-refuling part
  for checklitst of it"): the jet's refuelling checklist, ticked in flight, the same steps in the jets' manuals
  ([training.md](training.md) §11). The tanker can be shot down: a blast that brings it to the hit level ends its
  requests, its Tanker page and its lights ([../../docs/ai.md](../../docs/ai.md) §25).
  `crates/iaf-ai/tests/tanker.rs`, `refuel.rs`, `refuel_queue.rs`, `test_air_refuel.gd`,
  `test_awacs.gd`. Open: the flight controls' gains with the door open, the hose and drogue, the radio-silent
  procedure (research §8.5).
- **The training fight against an aggressor (2026-11-28; [training.md](training.md) §18.3 phase 7,
  [../../docs/ai.md](../../docs/ai.md) §26):** an aggressor Sufa flown by the enemy fighter's trees at the High
  tactics; the engagements start in the air from their set-ups (offensive "at his six o'clock, 3,000 ft", defensive,
  high aspect, BVR 40 NM head-on), one after the other. A shot between the two jets is simulated: the missile flies
  unseen and harmless on the physical missile and its burst is judged, the gun's hits count (three are a kill), the
  jets are shielded; shots at drones stay live (at SIMULATE every shot of the player's is simulated). The calls "Fox"
  / "guns", "kill" and "knock it off" are said in the pilot's voice ("Kidon 1") and the wingmen's ("Red 1") with
  Hebrew subtitles; the killed jet leaves the fight; "knock it off" (the aggressor's after a kill, apart, too long or
  below the floor; the player's on Shift + F4) starts the next set-up. Phase 7's lessons fly it from their missions
  (below). `cargo test -p iaf-ai --lib aggressor`, `modern-iaf/tests/test_aggressor.gd`.
- **Phase 7's lessons, air-to-air (2026-11-28; [training.md](training.md) §16.11):** for the three jets the drone
  intercept (two drones, Eitam's bogey dope, live missiles), BVR, offensive and defensive BFM against an aggressor
  Sufa, the MiG-29A, the drone and BVR at night, and check ride 7: each a full sortie from the jet's home base to a
  training area over the Negev and back (the one south of Ramon for every jet, reached round the prohibited areas; from Ramat David about
  255 km), its briefing's eight sections, eleven diagrams, the Lesson tab and the instructor's calls.
  A mission's `aggressor` starts the round at the area ("fight's on") and flies its set-ups once; the recording's
  shots (with the DLZ), simulated kills and gun tracking grade the targets shot down, the shots inside the reach, the
  times shot down, the tracking time and the highest G. The instructor's calls follow the round
  and the kills (`fight_on`, `fight_done`, `kills:<n>`). `modern-iaf/tests/test_course_air_to_air.gd`,
  `cargo test -p iaf-tools --lib calls`.
- **Every seat's radio calls whole, Kidon 5–8 voiced (2026-11-25, the game gaps' row 15; [sound.md](sound.md) §3,
  §5.2):** the player's call to a tower ("Hatzerim tower, Kidon 3, request taxi") is one clip as Kidon 1 to 8 (160
  English clips; before, Kidon 2–4 played the address, the callsign and the request apart); the tower's "negative,
  hold position, request … first" is whole in every seat; the callsigns Kidon 5–8 (the formation names Echo,
  Foxtrot, Hotel, India) have their tower, pilot and AWACS particles and the tower's whole calls and heads, English
  and Hebrew. `iaf-sim voices --only` takes several name parts, and a line new in both languages is made by the two
  runs in either order; a run makes only the clips whose input changed or that are missing (`--force` all;
  `voices.lock.json`, sound.md §5.5). `test_radio_calls.gd`, `sim::tests` (every seat's particles), `sim_voices::tests`.
- **The F-16s' canopy actuator (2026-12-03, the user: "when the cockpit is open, there is a bar holding it in the
  middle"; [docs/aircraft-models.md](../../docs/aircraft-models.md) "The canopy's actuator"):** the Sufa and the
  Barak hold the raised canopy on a telescopic strut from behind the front seat to the centre bow, its body and rod
  turning with the canopy outside and from the seat. The F-35I has none (docs/f35i.md §4.1 "Canopy"). Pictures:
  `_canopy_shot.gd`.
- **The F-35I's canopy bow and exterior lights (2026-11-25, the user on Approvals A88 and A90; [cockpit.md](cockpit.md)
  §5.5, [docs/f35i.md](../../docs/f35i.md) §4.1 "Canopy"):** from the seat the raised canopy shows one dark arch, the
  3D cockpit's own bow (its glass clear from the seat since 2026-12-03); the Lights Master key (Alt + F6)
  turns the navigation lights and the strobe on and off, and the jet starts with them off; the landing / taxi lamp sits
  on the nose gear's strut. Pictures: `_canopy_shot.gd`, `_lights_shot.gd` (f35i).
- **The controls and lamps that moved only, round two (2026-11-25, the user, 18 Nov: "How much of our controls
  actually controls?"; [cockpit.md](cockpit.md) §5.12):** the F-35I's firing handle ejects with the seat at ARM (three pulls, as the E key; the
  seat at SAFE on a cold jet; the card's two seat items tick from it), LAND/TAXI LIGHTS light the taxi or landing
  light, JETTISON picks ALL / EXT / SEL for EMER JETT, COM A sets the radio's volume, AUTO RECOVERY off silences "Pull
  up", IPP EMER OFF shuts the IPP down, the ENG FIRE push fires the extinguisher, VIDEO BRT / CONT step the helmet's
  picture; the F-16's ANTI SKID, STBY GAINS and AR RDY lights read their systems; the F-16's card checks its speed
  brakes. The status data now count the F-35I 28 works, 4 partly, 20 moves; the F-16 273 works, 13 partly, 29 moves,
  37 lamps lit in the lamp test only, each with the reason it stays so. `test_gap_controls.gd`.
- **The tower's pattern calls (2026-11-29, the user chose "Tower pattern calls"; [training.md](training.md) §8,
  §16.7, [sound.md](sound.md) §3):** in the air the radio menu holds the straight-in's landing call and the overhead
  pattern's: initial, in the break, downwind with the gear, final for a full stop, a touch-and-go or a low approach,
  and going around. The tower answers "report the break", "report gear down", "report final", clears each final, orders
  a go-around while the runway is blocked, warns of the gear and says "roger" to the pilot's go-around
  (`training.rs` `pattern_answer`, `radio.gd` `pattern`); the pilot reads a touch-and-go or low approach back. Phase
  2's instructor asks for the calls and waits for them. Tests: `training.rs the_pattern_calls_get_their_answers`,
  `test_radio_calls.gd`, `test_lessons_pattern.gd`.
- **The tower's readback and the runway for the wind (2026-11-24, the user, 17 Nov: "also "ramon tower, this is...
  request start" the readback and not only "roger""; 21 Oct: "can we do that the tower will give us the right runway
  for the wind?"; [sound.md](sound.md) §3, [training.md](training.md) §3.3, [../../docs/autopilot.md](../../docs/autopilot.md)
  §2.4):** the player's request is said in full ("Ramon tower, Kidon 1, request start-up", since 12 Nov) and each
  clearance is now read back in the player's voice, the callsign last ("Taxi to runway 25 right, Kidon 1",
  "Holding, Kidon 1"); only the gear advisory keeps "Roger". The take-off clearance gives the wind and the runway
  ("Kidon 1, wind 270 degrees, 10 knots, runway 25 right, cleared for take-off"). A mission's wind of 10–20 kt from more than 90° off
  its runway turns the base to the runway's other end: the tower, the briefing, the Missions screen, the notebook and
  the scoring name that end, the line-up is cleared at the main end's holding point and the jet backtracks; the AI
  flight backtracks in order, each jet holding short while one ahead is on the runway. Every mission is calm now, so
  the turn shows with a wind in a mission's file. Tests: `test_radio_calls.gd`, `test_tower_wind.gd`, `briefing.rs`,
  `training.rs`, `four_ship.rs ground_run_at_ramon_into_the_wind`. The line-up, landing and take-off clearances say
  the wind as "wind 270 degrees, 10 knots".
- **Close up / spread out (2026-11-24, the user, 20 Nov: "we should allow ask for "get closer", which will even lead
  to 10m apart"; [ai-plan.md](ai-plan.md) F4, F5; [../../docs/ai.md](../../docs/ai.md) §8.7):** the radio menu's
  Formation page has a Spacing page: Close up takes the close shapes from 60 m between the slots to 30 m, then to 12 m
  (the parade position: 2 m between an F-16's wingtips); Spread out goes back one step. The command and each wingman's
  answer are said with subtitles, English and Hebrew; "unable" past the last step, in line abreast or trail. Close up,
  the wingmen roll with the lead and use a quicker throttle, and the pull-away's distances shrink with the spacing:
  in the Rust test the tight slots held within 2 m level, no two jets nearer than 16.8 m (`four_ship.rs
  close_up_and_spread_out`; `test_four_ship.gd`'s spacing phase drives the menu). When the lead banks past 35°, rolls
  faster than 20°/s or pulls more than 1.5 g, the tight flight moves out to 30 m on its own (the parade's lead turns
  at 30° of bank; harder, the formation flies cruise) and closes back up 5 s after; in a sharp break the wingmen keep
  15 m from each other (`four_ship.rs tight_flight_loosens_in_a_sharp_roll`).
- **The combat logbook (2026-11-24, the user, 23 Nov: "Is the pilot logs count kills/targets destroyed/lost?"; the
  round-2 mock approved on A79 with his answers of 24 Nov; [storage.md](storage.md) §5, [front-end.md](front-end.md)
  §3 and §13):** each scored flight counts its combat from its recording in Rust (`crates/iaf-tools/src/combat_log.rs`):
  air kills by type with the shared ones, ground targets by type, each weapon's releases and hits (the gun's rounds
  apart), the jets lost by cause (the player's and the flight's other jets together; ejections apart). The records
  keep it per sortie (schema version 8, older sorties without one). The Pilot screen's logbook shows four totals of
  every flight and More stats / "סטטיסטיקה מפורטת"; a combat flight's debrief shows its four totals and its More
  stats. The weapons' verbs are the user's (missiles שוגרו, bombs הוטלו, the gun נורו). The same change makes the
  Pilot screen's form narrower with Choose a picture… as the picture's bottom (the user, 24 Nov), and the logbook
  counts "1 flight" / "טיסה אחת" in the singular. Every unit that can be shot or bombed has its name in both languages
  (the strings `unit_<record>`; a Rust test fails on a missing one). Tests: `cargo test -p iaf-tools --lib combat_log pilot_log`,
  `modern-iaf/tests/test_combat_log.gd` (the events from a flight), `test_combat_screens.gd` (the screens, en + he).
  The unit names in Hebrew (משגר S-300, מכ"ם גילוי S-300, גרוטת F-16 …) are ours: the system names as Israeli press
  writes them with the Hebrew noun for the vehicle; an IAF source for each: no public source found (searched
  2026-11-26).
- **The big fight (2026-11-23, the user, 22 Nov: "If possible create a video of your multiplabes multi sam etc
  dogfight?"; [ai-plan.md](ai-plan.md) K12, X5; [../../docs/ai.md](../../docs/ai.md) §22):** one dev-hook scenario
  with everything at once. Our four-ship flies low and gets the sort, weapons free and a ground attack. It faces a MiG-29A pair on
  CAP and a pair that scrambles from a base, the S-300 network with a Tor and a ZSU, a convoy on the road and four
  Shahed-136s. The headless test `modern-iaf/tests/test_big_fight.gd` passes: missiles fly both ways, MiGs and
  vehicles go down, no jet hits the ground, none is stuck. Profiled and fixed (23 Nov): the frame's CPU time fell
  from 24.3 to 15.2 ms on the Iris Xe, inside a 60 fps frame, at 0.38 ms per AI jet. A movie script films the fight
  (`_big_fight_movie.gd`). No mission places it. The test flies at a fixed frame time, seeded.
- **The target drones on Modern IAF's AI (2026-11-23, the user, 22 Nov: "Ok follow your suggested order";
  [ai-plan.md](ai-plan.md) C4; [../../docs/ai.md](../../docs/ai.md) §21):** the weapons range's drones decide in Rust
  (`iaf_ai::target`, gdext `IafTargetDrone`) in place of the 1998 brain: each by its brain record's kind, every 3 s,
  flies its route, keeps its radar's lock on the best air contact (Drones 4), or breaks 90° or runs from a fighter
  inside 9 km (Drone 3); none shoots. The intercept lesson's drone is the route kind, non-manoeuvring. What the
  player sees is unchanged: a decision every 3 s, the brain's at the Normal AI level Modern IAF keeps. The 1998 game
  keeps its brain. Checked by `crates/iaf-ai/tests/target_drones.rs` and `modern-iaf/tests/test_sim_range.gd`.
- **The flight lands in order, the pairs line up 15 m apart (2026-11-23; [ai-plan.md](ai-plan.md) F3, F7;
  [../../docs/ai.md](../../docs/ai.md) §8.7):** going home, each wingman keeps at least 30 s behind the one sent home
  before it, slowing until the turn to final: Kidon 1-4, sent 20 s after 1-3 and faster on the circuit, had landed
  first. They now land 26-57 s apart. A pairs wingman steers onto its line on the leg to the lineup and lines up 15 m beside its lead
  (it had rolled 9.6 m beside it at Nevatim, the wings 0.2 m apart). Tests: `four_ship` (`ground_run_*`,
  `taxi_in_behind_a_stopped_lead`, `pairs_take_off_*`, `a_lead_landing_away_from_home`).
- **Low level and ground collision avoidance (2026-11-23, the user, 22 Nov: "Ok follow your suggested order", which
  named the AI's terrain following for attack runs; [ai-plan.md](ai-plan.md) K17; [../../docs/ai.md](../../docs/ai.md)
  §20):** every AI jet, ours and the enemy's, predicts a fly-up (a roll to wings level and 5 g, as the F-16's Auto
  GCAS) and flies it before it would come within 30 m of the terrain, in every mode but the take-off and the landing.
  It climbs steeper than 20° where a mountain's flank asks it. A missile defence that begins in a dogfight's dive pulls
  out of the dive before it turns. A climb that runs out of speed noses over before the jet stalls.
  A flight ordered low (150 to 500 ft; the dev hook `ai_flights.gd flight_low`) follows the terrain 10 s ahead, and
  its bomb runs come in low and pop up into the dive 4 nm out. A SAM site's move to its next position keeps to the
  roads. The lead orders the low level (300 ft) and its end from the radio menu's flight page or with `Ctrl + \` (record
  257); each wingman acknowledges. Tests `crates/iaf-ai/tests/lowlevel.rs`, `modern-iaf/tests/test_low_level.gd`. No
  mission sets the low level yet.
- **Release bundles, the nightly (2026-11-23, the user: "Have only the nightly builds";
  [../../docs/release.md](../../docs/release.md)):** each day `main` changed, the Nightly workflow builds both games
  for Linux, macOS (Apple silicon, unsigned) and Windows and replaces the `nightly` pre-release. The game opens its
  setup wizard while its data is missing and with `--setup`; the data goes to a per-user folder (shown on the wizard's
  first page, Change… picks another), so an update keeps it. Version `0.2.0-nightly.<date>+<hash>` under the
  Attributions screen's title, `dev` in the checkout. The bundle carries GDAL and curl for setup (`tools/`,
  conda-forge's builds), so a player installs nothing.
- **Updates on start (2026-11-24, the user: "auto update on startup for released assests", "same for setup";
  [../../docs/release.md](../../docs/release.md) §7):** the bundle offers a newer nightly (download, size and SHA-256
  check, swap with the old version kept until the new one starts, rollback); the bundle and `./start-modern-iaf` offer
  the setup steps whose stamps no longer hold and run them in the wizard (a data folder never set up: none). A dialog
  asks (a click outside is Later; Don't ask me again); Settings → General → Updates on start: Ask / Always download / Never (2026-11-25).
- **The lead assigns targets (2026-11-23, the user, 22 Nov: "The leader (on our side) should assign targets to the
  other pair and to their wingman"; [ai-plan.md](ai-plan.md) F5; [../../docs/ai.md](../../docs/ai.md) §8.11):** with
  no order the wingmen keep their slots, call each new radar contact and fight only a jet that attacks them. Engage my
  target names one bandit per jet or element (lock it, then the command). Sort (the radio menu, Alt + W) shares the
  bandits the flight sees out between the pairs and their jets, by side or by range (NATO GROUP, AZIMUTH, RANGE):
  #3 calls "targeted" and attacks, #2 and #4 hold their fire until their leader shoots or a threat is on them.
  Weapons free (the radio menu, `Alt + \`) sends the jets hunting round the SPI until joker fuel or rejoin. Cover me
  (Alt + P to Kidon 1-2) now fights a jet that attacks the lead, not any jet near it. Enemy pairs sort by the same
  rule, so two MiGs take two of our jets. The voices of "sort", "weapons free" and "targeted" come from `iaf-sim
  voices`. Tests: `crates/iaf-ai/tests/wing_battle.rs`, `crates/iaf-ai/src/sort.rs`,
  `modern-iaf/tests/test_target_assign.gd`.
- **Moving ground vehicles (2026-11-23, the user, 22 Nov: "Ok follow your suggested order", which named "ground
  units that move: convoys on roads; ground attack needs moving targets"; [ai-plan.md](ai-plan.md) K16;
  [../../docs/ai.md](../../docs/ai.md) §19):** a convoy of T-72s and Ural-4320s drives as one column on
  OpenStreetMap's roads (across country where no road serves), 100 m apart, at its slowest vehicle's march speed for
  road or open ground, on the terrain under it (its ground kept far from the player). A blast within 500 m (a bomb, a
  missile, rockets, gun rounds) scatters it off the road; 60 s after the last one the survivors drive back onto the
  route and on. The AI jets' attack leads a moving vehicle. The dev hook `shared/ai/convoys.gd spawn`; tests
  `crates/iaf-ai/tests/convoy.rs`, `modern-iaf/tests/test_convoy.gd`. No mission places one. The wheels and
  tracks turn at the speed driven.
- **The flight's landing and the take-off in pairs (2026-11-22, the user: "Finish landing"; [ai-plan.md](ai-plan.md)
  F3, F7; [../../docs/ai.md](../../docs/ai.md) §8.7):** the wingmen go home one by one after the lead, each on the
  circuit; the tower clears each to land on its turn to final and sends it to parking after its roll ("Kidon 1-2,
  cleared to land runway 25 right"; "Kidon 1-2, welcome back, taxi to parking"), each answering with its callsign.
  Taxiing in, an AI jet holds for a jet of the flight in its way, and every AI jet slows before a taxi turn: at Nevatim
  #4 no longer swings into #2's spot (1 m, now 44 m at the least). The take-off in pairs (a dev hook, `ai_flights.gd
  flight_pairs`; no mission sets it): #2 beside #1 and #4 beside #3, each pair rolling and lifting off together; every
  AI jet's roll holds the runway's heading. Enemy flights land and space their taxi the same way, without the tower's
  calls, and take off in a stream. Tests: `four_ship` (`ground_run_*`, `taxi_in_behind_a_stopped_lead`, `pairs_take_off_*`),
  `modern-iaf/tests/test_four_ship.gd`, `modern-iaf/tests/test_pairs_takeoff.gd`.
- **The AI jets' air-to-ground attack (2026-11-23, the user, 22 Nov: "We don't have bomb release yet? So this is
  missing in ai, no?", "Both for enemies and wingman"; [ai-plan.md](ai-plan.md) F15, K15;
  [../../docs/ai.md](../../docs/ai.md) §8.10):** "engage my target" (the radio menu; Alt + E to Kidon 1-2) with no
  aircraft locked attacks the player's ground target (the radar's locked ground unit, else the one nearest the SPI,
  else the SPI; no SPI: "unable"): each wingman with bombs in turn, a 30° dive for plain bombs, a level run for
  guided ones, the release by the CCIP's vacuum impact through combat.gd's AI ripple, the egress and the rejoin; calls in / נכנס, bombs away /
  חימוש שוחרר, shack / אלפא on the target destroyed (the jet that released last, also after its done), done / ביצעתי. A new order from the lead (engage my target again, cover me, split, rejoin, RTB) ends the
  attack at once and is obeyed. An enemy pair attacks on its lead's own order (the dev hook `ai_flights.gd enemy_strike`, a
  target unit or a base's point; a MiG-29A with MK-83s standing in for its FAB-500s by `spawn`'s `arm`). Tests:
  `crates/iaf-ai/tests/strike.rs`, `modern-iaf/tests/test_ground_attack.gd`. No mission orders one; the low
  pop-up attack is built on the AI's low-level flight (b9a71eb33).
- **Our wingmen in a fight (2026-11-22, the user: "Finish wingman in battle"; [ai-plan.md](ai-plan.md) F5, K4;
  [../../docs/ai.md](../../docs/ai.md) §8.9):** a wingman told "engage my target" fights it with the enemy fighters'
  leaves: the collision course, a missile inside its share of the envelope, the crank, the BFM leaf and the gun, the
  fighters' defence (a lock called, the attack goes on; a missile notched or broken with chaff or flares). "Cover me"
  (the radio menu) keeps it in its slot until a jet attacks the lead (since 23 Nov; before, any hostile jet within
  37 km of the lead); a jet attacking a wingman is fought uncommanded. Calls: engaged, Fox 1 / 2 / 3, guns, splash, winchester (voices from `iaf-sim voices`). Tests:
  `crates/iaf-ai/tests/wing_battle.rs`, `modern-iaf/tests/test_wing_battle.gd` (the four-ship put in the air by the
  dev hook `ai_flights.gd flight_in_air` against a MiG-29A pair). No mission places the enemy.
- **AI jets' stores weight in kg (2026-11-25):** an AI jet's stores weigh in kg as the player's
  ([../../docs/weapons.md](../../docs/weapons.md) §2.5): the MiG-29A with 2 R-27R and 4 R-73 weighs 15,426 kg
  ([flight-model.md](flight-model.md) §9.21). The intercept's collision course aims at the bogey's present height, so
  the MiG pair and the Sufas do not feed each other's climb ([../../docs/ai.md](../../docs/ai.md) §18.1). Tests: `modern-iaf/tests/test_mig29.gd`,
  `modern-iaf/tests/test_wing_battle.gd`.
- **Countermeasures and jamming (2026-11-22, the user: "Yes start whatever you didn't finished"; [ai-plan.md](ai-plan.md)
  K8, K9; [../../docs/real-weapons.md](../../docs/real-weapons.md) §2.3, [../../docs/ai.md](../../docs/ai.md)
  §15.6):** flares and chaff act on each missile's own seeker (its record's rejection, the beam for chaff, the time to
  go, the afterburner, the g), for the player and every AI jet; the AI jets release them at a missile's launch cue and
  within 6 s of its arriving, none against a lock. The Sufa's jammer (J) holds the enemy's site, network and fighter radars to its
  burn-through; an AI jet with a jammer in its definition (the Sufa wingmen) jams under a lock or a missile, not on
  the commit alone, and an enemy fighter's radar flies at its strobe (home on jam) to the burn-through; an enemy jet
  with one would jam the player's radar (the MiG-29A (9.12) has none: its jammer came with the 9.13); the threat
  display's chevrons and the FCR's and PCD's jam strobe. Tests: `ecm.rs`, `sites`, `intercept`, `four_ship`,
  `modern-iaf/tests/test_countermeasures.gd`. Built 25 Nov: the jammer against a radar missile's own seeker: outside
  the seeker's burn-through each missile at the jamming jet rolls once on 0.6 · (1 − its rejection) and loses its
  guidance when taken ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.6;
  `modern-iaf/tests/test_threat_missiles.gd`). Built 25 Nov (the user: "Is the F-35I's jammer real?" "IDK, check
  it"): the Adir's jammer, as the real jet's AN/ASQ-239 and Elbit EW jam ([../../docs/f35i.md](../../docs/f35i.md)
  §7.1): its definition's `jammer` (the Sufa's 0.3, inferred) on J, ECM ON on the ICAWS (`test_sim_pcd.gd`). The
  Barak's jammer is not built. The Adir's radar EA mode is out of the plan (25 November, the user: "don't do it").
- **Shoulder-fired SAMs (2026-11-23, the user, 22 Nov: "Ok follow your suggested order"; [ai-plan.md](ai-plan.md) K19;
  [../../docs/ai.md](../../docs/ai.md) §15.8):** a Strela-2M or an Igla team (`air_defence.gd spawn("strela" |
  "igla", …)`) sees a low jet by eye to 10 km, launches after its crew's reaction and drill once the jet is inside
  its envelope and its seeker has it (the Strela only at a jet's tail), two rounds, shoot-look-shoot. Nothing shows on
  the RWR; the Sufa's MAW warns "SAM". A flare takes the Strela's seeker one time in two, the Igla's one in five
  (inferred). Drawn as our own model of the two men: the gunner turns to the jet and raises the launcher, whose tube
  is empty after a shot; the enemy sites' missiles have their own models too (§15.4). `crates/iaf-ai/tests/sites.rs`,
  `modern-iaf/tests/test_manpads.gd`; no mission places one.
- **Enemy scramble from a base and the Tor's moving parts (2026-11-22, the user, 22 Nov: "Yes start whatever you
  didn't finished"; [ai-plan.md](ai-plan.md) K3; [../../docs/ai.md](../../docs/ai.md) §18.3, §15.4):** an enemy pair
  parked in a base's shelters, engines off, starts on the S-300 network's vector after the lead's reaction time, taxies
  and takes off by the autopilot's ground loops, intercepts, and after the sortie goes home, lands and parks in its
  shelters (`crates/iaf-ai/tests/scramble.rs`, `modern-iaf/tests/test_enemy_scramble.gd` through the dev hook
  `ai_flights.gd` `enemy_base`). The sim has no enemy base, so any base stands in by the hook's argument; only
  tests use it: every enemy aircraft in the game starts in the air. The Tor-M1's search radar turns while it searches, its turret and tracking radar lay on the track and its
  cell covers open at a launch (`modern-iaf/tests/test_enemy_sites.gd`). Every AI jet has its ground wherever the
  player is, flares over the runway's height with a lead on its sink and ends GoHome when it passes near its waypoint
  ([../../docs/ai.md](../../docs/ai.md) §18.4; `crates/iaf-ai/tests/landing.rs`, `modern-iaf/tests/test_ai_far_landing.gd`).
- **Enemy fighter step 3: the dogfight (2026-11-22, the user, 21 Nov: "Ok finish all enemies things you can",
  "Ok, do it"; [ai-plan.md](ai-plan.md) K4, X4, X5; [../../docs/ai.md](../../docs/ai.md) §18.2):** inside 6 km of a
  hostile jet it sees, a committed MiG-29A flies an energy-aware BFM leaf: pursuit (lead, pure, lag) and the yo-yos when
  offensive, the break or the guns jink when defensive, the rate, radius or vertical fight when neutral, picked by its
  skill's tactics and its own turn from the 6-DoF (the corner speed), the energy heights and the bogey's turn as seen;
  it fires its 30 mm through combat.gd with its skill's laying error. A High MiG beats a Low one from head-on passes
  (`crates/iaf-ai/tests/dogfight.rs`, `modern-iaf/tests/test_dogfight.gd` through the dev hook `enemy_flight`). No
  mission places one. CPU: 4.1–7.8 µs per jet per frame for the Rust part on the Mac, 0.16–0.18 ms per AI jet per frame on the laptop. Our
  wingmen fly it too (the entry above). Fixed the same day: a level hard turn holds its height within 30 m (the fighter's
  turn laws: an 85° bank, a fast roll-in, the lift upward held; it climbed up to 1.6 km in 12 s), and behind a jet
  flying straight it controls its closure (throttle, speed brake) and settles 480 m behind instead of passing it.
- **Enemy fighter step 2: the intercept (2026-11-22, the user, 21 Nov: "Ok finish all enemies things you can", "Ok, do
  it"; [ai-plan.md](ai-plan.md) K3, X4, X5; [../../docs/ai.md](../../docs/ai.md) §18.1):** an enemy pair of MiG-29As on
  a CAP orbit or started in the air is vectored by the S-300 network's 64N6E2 and 54K6E2 onto a hostile jet; it commits
  after the lead's reaction time, flies a collision course, shoots an R-27R or R-73 inside its skill's share of the DLZ
  after its reaction time through combat.gd's launch, cranks, and defends against a missile by its tactics (beam, notch,
  drag, break) with chaff or flares (`crates/iaf-ai/tests/intercept.rs`, `modern-iaf/tests/test_intercept.gd` through
  the dev hook `ai_flights.gd` `enemy_flight`). No mission places one. CPU: about 3.9 µs per jet per frame for the Rust
  part on the Mac, 0.17 ms per AI jet per frame on the laptop (with the scripted jet and the network).
- **Enemy fighter step 1: the MiG-29A flies (2026-11-22, the user, 21 Nov: "Ok finish all enemies things you can",
  "Ok, do it"; [ai-plan.md](ai-plan.md) K2, X2; [../../docs/ai.md](../../docs/ai.md) §18):** the MiG-29A is an AI type
  of its own aircraft definition (type 1020). Its 6-DoF set is TP-1538's tables on its wing with its masses, RD-33s and
  limits ([flight-model.md](flight-model.md) §9.21): Mach 1.24 at sea level and 2.30 at 40,000 ft (fit), 9.3 g, α 24–25°
  at full pull, a 280 m/s climb against the published 330. Its record and its 30 mm, R-73 and R-27R records are
  approved; it is drawn with our MiG-29 model. A four-ship of them starts up, takes off, flies the route, lands and
  parks at Ramon in the Rust test, about 4.2 µs per jet per frame on the Mac (0.149 ms with its model and sound on the laptop); one takes off, flies its route and
  lands in the headless game (`modern-iaf/tests/test_mig29.gd`, the dev hook `ai_flights.gd` `spawn`). No mission
  places one. Open: its ceiling runs high (every 6-DoF jet's does: no thrust lapse figure for the engines aloft), its roll rate (a forum's 160 deg/s with no source named, not used; searched 2026-11-25) and gear geometry (no public figure).
- **Enemy models (2026-11-22, the user's downloads of 22 Nov; [../../docs/ai.md](../../docs/ai.md) §15.4, §16.4;
  [../../docs/credits.md](../../docs/credits.md) § Model credits):** seven CC BY 4.0 Sketchfab models, made once by
  `tools/enemy_models/convert.py` and committed under `shared/extra/models/<id>/` (setup needs no login), true size:
  the S-300 launcher, the 30N6E on its 40V6M tower (a site spawned with `mast`), the Tor-M1, the ZSU-23-4, the
  Shahed-136, the T-72 and the Ural-4320. The sites and drones draw them by placed name (`Gltf.UNITS`); the Ural
  stands in for the network's 54K6E2 command post. Two ground-target records, `target_t72` and `target_ural`
  (`modern-iaf/data/db/units`, no mission places them yet). About 13 MB together. The 64N6E2 and 96L6E search radars
  and the 30N6E2 on its truck (2026-11-23, the user 22 Nov: "No, don't leave it open. Finish to the end") are our own
  low-poly radars (`tools/enemy_models/radars.py`), since 2026-11-24 on the MAZ-543 chassis of a CC BY 4.0 Sketchfab
  model, its missile and launcher cut off, repainted olive (the user, 24 Nov: "don't forget to add credits"; about
  0.9 MB each): the search radars' antennas turn while they radiate, the 30N6E2's
  lays on its track (`modern-iaf/tests/test_sam_net.gd`). The models stand in their rest pose (the S-300's canisters
  down).
- **Ground clutter for the radars (2026-11-21, the user: "Ok finish all enemies things you can";
  [ai-plan.md](ai-plan.md) K14, K5; [../../docs/radar.md](../../docs/radar.md) §9.8,
  [../../docs/ai.md](../../docs/ai.md) §15.3):** the Sufa's and the Adir's pulse-Doppler radars lose a target in
  look-down whose speed along the line of sight is under CNTL's MTR (60 kt LO, 100 kt HI; inferred): a jet on the beam
  drops off the scope and an STT lock on it breaks; a drone at 180 km/h is found at MTR LO only within about 50° of
  its nose or tail, at MTR HI not at all. Look-up is unchanged; the 1998 game's radar has no such rule. The Tor's
  pulse-Doppler radars lose a jet slower than 30 m/s along the line of sight (the wingmen's beam now breaks its
  track); the ZSU's radar loses a jet under 60 m and lays optically. The FCR page draws its contacts as symbols and
  no clutter: no source shows ground clutter on the air-to-air format (searched 25 Nov). Since 2026-11-25 the
  S-300's radars lose a jet slower than 30 m/s along the line of sight (the 96L6E's published Doppler speeds; the
  30N6E2's taken as its, inferred).
- **The AI fighters' radar sees stealth, clutter and terrain (2026-11-25, the user, 19 Nov: "They should take into
  consideration the stealth of the adir", "Also terrain shape"; [ai-plan.md](ai-plan.md) K3;
  [../../docs/ai.md](../../docs/ai.md) §18.1):** every AI jet's radar, the enemy fighters' and the wingmen's, takes
  the sites' rule: the reach for the target's cross-section seen from it (the clean Adir held head on inside 9.7 km,
  50 km with its bays open; the clean Sufa 52 km; against 74 km before), terrain sight over the earth's curvature,
  and in look-down the loss of a jet slower than 30 m/s along the line of sight (inferred). An enemy fighter shoots
  only once its radar holds the jet.
- **Enemy skill (2026-11-21, the user, 19 Nov: "wingman are always the same, it only effect enemeis, choosen from 3
  options per player"; 21 Nov: "Ok finish all enemies things you can"; [ai-plan.md](ai-plan.md) X4;
  [../../docs/ai.md](../../docs/ai.md) §17):** three levels, Low / Medium / High ("נמוכה / בינונית / גבוהה"), picked per
  pilot on the Pilot screen and stored with the pilot (Medium by default, old records too). `iaf_ai::Skill` holds the
  reaction, the drills' share, the gun's laying error and the launch range. The air-defence crews take the pilot's
  level: Low answers in 3 s with drills 1.5 times as long, lays its guns at 8 mrad and fires at the envelope's edge;
  High answers in 0.5 s, drills in three quarters of the time, lays at 2 mrad and holds fire to 80 % of the range. The
  radars, missiles and rounds are the same at every level; the wingmen stay at Medium. The drones fly a programmed
  route and take none. Checked by `cargo test -p iaf-ai --test sites skill`.
- **The voice cast (2026-11-25, the user: "for each mission, the voices not switched in the middle"; [sound.md](sound.md)
  §3.2):** the player's own radio voice is picked per pilot on the Pilot screen (Man / Woman, a man's by default; in
  English `am_puck` or `af_sarah`, in Hebrew `ariel` or `shira`); the flight's cast is drawn once per mission among
  the casts with that voice, so the tower, the AWACS, each wingman and another flight's member keep one voice for the
  whole mission and no wingman speaks in the player's. The friendly-fire calls are the wingman's voice in both
  languages, "Eject, eject, eject!" the player's. One rule for every role (`sound_table.gd` `cast_voice`), a new role
  (the boom operator) one key of the casts; `test_voice_cast.gd`.
- **Enemy AI step 3: the SAM network (2026-11-21, the user: "Ok finish all enemies things you can";
  [ai-plan.md](ai-plan.md) K6; [../../docs/ai.md](../../docs/ai.md) §15.5):** an S-300 regiment's search radar (the
  64N6E2, 300 km, a sweep every 12 s) and command post (the 54K6E2) run the sites together. The post fuses the radar's
  picture with the sites' own tracks and cues one site's track radar onto each jet, the site that can fire first, while
  the sites' own search radars stay off; a jet leaving one site's envelope goes to the next. The threat display hears
  the search radar, then only the engaging site's lock. With the radar or the post destroyed every site fights alone
  again. No mission places one: the dev hook (`AirDefence.spawn_net`) and the tests (`crates/iaf-ai/tests/net.rs`,
  `modern-iaf/tests/test_sam_net.gd`).
- **The four-ship's AI (2026-11-19 to 2026-11-20, [ai-plan.md](ai-plan.md) milestone 1):** Built (19 Nov,
  milestone 1 slice 1, no change on screen): the Rust core `crates/iaf-ai` and `IafAi`, the slot loop and the AI's
  6-DoF cases and the flight's collision avoidance ([../../docs/ai.md](../../docs/ai.md) §8.7), tested from Ramon's
  shelters to parked again and with a lead landing away from home. Built (19 Nov, slice 2): the four-ship lesson
  `ramon_four_ship` (the Sufa's; a test fixture, in no front-end section): Kidon 1-2 to 1-4 in the next shelters with the player's load, started by the
  tower's start-up clearance, taxiing in order, a stream take-off, the join-up calling "in position", the slots in the
  player's turns, the commands through `IafAi.command`, RTB, the landing and each parked at its own shelter
  (`modern-iaf/tests/test_four_ship.gd`); 0.17 ms CPU and 0.127 ms GPU per AI jet on the Iris Xe laptop (ai-plan X5).
  Built (19 Nov, slice 4, ai-plan F12–F14, [../../docs/ai.md](../../docs/ai.md) §8.8): the two pairs (#4 on #3 when
  #3 flies on its own), the split (element 2 to its own target in the same area) and the regroup, the reactions to a
  lock or a launch (the call, the beam or the break into an infrared missile, chaff or flares by the existing decoy
  rule, the mate's break call, the rejoin) and the report of an AWACS contact; in the game a scripted ground radar's
  lock on Kidon 1-2 is called, defended with chaff and left for its slot again (`test_four_ship.gd`).
  Built (19 Nov, slice 3's logic, ai-plan F5, F8, F13, F14): every call of the flight said in the wingmen's own voice
  (Kokoro `am_eric`) with its subtitle in the game's language (the words in
  [research/radio-terms.md](research/radio-terms.md): IAF terms where a source has one, else NATO brevity);
  `IafAi.engage` ("engage my target": the jets fly at the radar's locked enemy aircraft and fire through combat.gd,
  then rejoin); a real S-300PMU-2 locking and launching at the wingmen in `test_four_ship.gd`.
  Callsigns (20 Nov, the user: "Use kidon style, where kidon 1 is the first formation the second is kidon 2 etc"):
  the flights are Kidon 1..4 and the jets Kidon 1-1..1-4 on every screen, subtitle and voice, in English and Hebrew
  ([research/radio-terms.md](research/radio-terms.md)); in Hebrew a runway's side is ימין / שמאל ("25 ימין"), the
  AWACS's clearance "רשאי לתקוף", and "מייל" is read as the mile ([sound.md](sound.md) §3.1).
  Built (20 Nov, A72): the radio menu's Tower / Wingmen / AWACS pages, the wingman commands through the menu.
- **Enemy AI step 2: the one-way attack drones (2026-11-19, the user: "we need to have the code for ai enemies. Just
  isn't reachable by mission yet"; Epic Fury's air threats are drones of the Shahed-136 class; [ai-plan.md](ai-plan.md)
  K14; [../../docs/ai.md](../../docs/ai.md) §16):** a salvo of drones launched one after another flies a route of
  waypoints in Rust (`iaf_ai::drone`): 180 km/h, 500 m above the terrain within the published 60–4,000 m band, turns,
  climbs and sinks within inferred limits, then dives at 40° onto its end point, where it explodes and is removed (its
  damage there comes with the mission work). A point mass: the type has no 6-DoF data (open). The player's radar finds
  one by its cross-section (0.01 m², the one published estimate): the Sufa's TWS at about 9.5 NM instead of 45 NM, and
  the terrain hides it; the data link lists it as hostile; the gun and the missiles bring it down through the existing
  damage path; it does not shoot. The shape is our own stand-in. No mission launches one: a dev hook
  (`shared/ai/drones.gd`) and the tests (`crates/iaf-ai/tests/drones.rs`, `modern-iaf/tests/test_enemy_drones.gd`).
  Enemy-fighter BFM (K4) is built: the BFM leaf and loop, the gun, scissors, reversal, extension and the R-73.
- **Enemy AI step 1: the air-defence sites (2026-11-19, the user: "we need to have the code for ai enemies. Just isn't
  reachable by mission yet", "They should take into consideration the stealth of the adir", "Also terrain shape etc.";
  [ai-plan.md](ai-plan.md) K5, K7; [../../docs/ai.md](../../docs/ai.md) §15):** the S-300PMU-2 battery (96L6E search,
  30N6E2 track, four launchers of four), the Tor-M1 and the ZSU-23-4 run their crews' procedure in Rust (`iaf_ai::site`):
  search, acquisition, track (a lock on the RWR), two missiles per target 3 s (S-300) or 4 s (the Tor, at a halt) apart,
  six or two targets at once, shoot-look-shoot; EMCON radiate / silent / cue; relocation after the engagement; the Tor's
  duty limits; the ZSU's radar or optical laying and bursts on the move. Detection and track ranges follow the jet's
  radar cross-section (the new `rcs` on each aircraft definition: the clean Adir is found head on at about a fifth of an
  F-16's range; its open bays or external stores bring it back) and need sight over the terrain and the earth's
  curvature. They fire the existing missile and gun-round models with the AIM-120's and the 20 mm's records standing
  in; the shapes are our own stand-ins. The threat display now lists the radars searching the jet. No mission places a
  site: a dev hook (`shared/ai/air_defence.gd`) and the tests (`crates/iaf-ai/tests/sites.rs`,
  `modern-iaf/tests/test_enemy_sites.gd`). Later: the sites' own records.
- **Modern IAF in the applications menu (2026-11-19, the user: "also as game icon in windows/linux/mac? deskop files
  etc?"; [setup.md](setup.md) "Applications menu"):** the setup wizard's Done page has the tick "Add Modern IAF to
  the applications menu" (the Start menu on Windows, the Applications folder on macOS), on by default. It adds "Modern
  IAF" and "Modern IAF — Setup" with the app icon: on Linux `.desktop` files (Hebrew name הזרוע הארוכה) and the icon in
  the user's hicolor theme, on macOS app bundles in `~/Applications` (the Dock shows the icon from the start), on
  Windows Start Menu shortcuts with `icon.ico`. Unticking removes them; the choice is remembered. `logo.py` also writes
  `icon.ico`, `icon.icns` and the 24 and 48 px PNGs. One script per system for both games
  (`tools/install-launcher.sh`, `tools/windows/install-launcher.ps1`, now with `modern-iaf` and a remove switch). Tested
  on Linux (headless wizard test, `desktop-file-validate`, the entry and its icon found by GLib / GTK) and on the Mac
  (a bundle in a temporary folder); Windows is the user's test.
- **The logo (2026-11-19, the user on Approvals A67: "e3 is selected. apply it everywhere"; [front-end.md](front-end.md)
  §4):** concept 4, the four-ship, with the medium faint roundel behind it, in `modern-iaf/branding/` (SVG masters, the
  lockups' PNGs, the app icon at 1024 to 16 px; `tools/modern-iaf/logo.py`). Its horizontal lockup (the mark beside the
  name in one line) is the front end's top bar (every screen), the pause menu's and the Mission accomplished panel's
  head, the setup wizard's top bar and, the English and the Hebrew lockup each over its loading line, the start's splash
  (approved 26 Nov 2026, A128; the boot splash image `branding/splash.png` from the first frame, then the front end's
  own, the same picture; [front-end.md](front-end.md) intro); the stacked lockup is on the manuals' title pages and the
  READMEs; the four-ship on the navy tile is the project's window and Dock icon. Hebrew screens and the Hebrew game
  manual show the Hebrew name. Its F-35 outline is traced from the F-35I model: the F-35I credit carries it
  (docs/credits.md "Modern IAF's logo"). The desktop launchers with the icon came the same day (above).
- **The F-16s' night-vision goggles (2026-11-19, the user on Approvals A66: "night googles: as suggested";
  [research/nvg.md](research/nvg.md) options O1–O4, [cockpit.md](cockpit.md) §5.5):** in the Sufa and the Barak
  Shift + N (record 255, command 303) flips the goggles down and up, at any height; down, the late Gen III tubes'
  picture ([../../docs/rendering.md](../../docs/rendering.md) §8) fills a round field 40° across, fixed to the head in
  the view's upper part; below it the pilot sees the panel in its own night lighting with the naked eye (the user's
  "fix", 19 Nov: the picture had covered the whole screen, the 3D cockpit too). The lighting panel's NVIS / NORMAL
  switch keeps the cockpit's own light out of the tubes at NVIS and lights the cockpit NVIS Green A (MIL-STD-3009); at
  NORMAL it glares and washes out the field's lower part. By day the field washes out bright, soft and pale (since 25
  Nov, the user on Approvals A87: "it should be bright, not dark"; rendering.md §8.3). While they are down the helmet display shows no symbols. The F-35I has none (a notice): its helmet keeps the
  night camera (Alt + F7). Also fixed: the HMCS SYM INT knob at OFF now darkens the helmet display with the Real HUD
  (its symbols drew on). Not started (the user's pick): the exterior lights' covert mode (with the AI wingmen), white
  phosphor, ejection with goggles. Tests: `nvg.rs`, `real_hud::tests::the_helmet_display_is_dark_with_the_hmcs_off_or_the_goggles_down`,
  `test_cockpit_lights.gd` (the field, NVIS green), `test_sim_adir_pcd.gd`.
- **The missile warning's type (2026-11-19, missile step 4, avionics-plan.md E1, E2, E5 and §7.2; [ews.md](ews.md) §2,
  §3; the research, the F-15s' included, in [research/missile-warning.md](research/missile-warning.md)); a visible
  change on `wt/missile-warning`, awaiting the user's approval:** the RWR names a radar-guided missile by its launcher's
  radar (its symbol in the launch circle) and no longer hears an infrared one (no circle, launch lamp, tone or CMDS
  start from the RWR); the MAW (the Sufa's PAWS, the Adir's DAS) warns of every missile with its class and seconds,
  "AAM 12" or "SAM 12", on the RWR scope, the TWD, the DAS format and the Adir's helmet, its launch tone also for an
  infrared missile; the Barak gets no warning of an infrared missile. Tests: `rwr.rs`, `ews.rs`, `real_hud/f35.rs`,
  `test_sim_ews.gd`.
- **The Barak's own HUD (2026-11-19, the user's "on it's own", avionics-plan.md B9):** the Barak's 3D cockpit shows the
  F-16C/D's combiner, two slender grey posts joined by an arched bar, untinted (`hud_3d` "HUD_arch", its own node in
  `f16.glb`; the original game keeps the Block 50 frame), in place of the Sufa's wide-angle plate it drew from 17 Nov;
  the symbols on it are the Sufa's Real HUD, in a field narrowed to fit the glass (cockpit.md §4). The Block 40 came with
  the LANTIRN diffractive HUD; Barak 2020's new HUD is not named or pictured in public, so the frame is matched to the
  US Air Force's front-seat photo of a colour-display F-16C from that photo's fitted camera (its depth inferred).
  `test_sim_mfd.gd` checks each F-16's HUD node and, with `test_sim_missiles.gd`, that the combiner holds the field and
  every Real HUD symbol, in `test_sim_mfd.gd` also with every readout at its widest, in the project's window size: the
  Barak's field ±4.8°, the Sufa's ±6.0° (since 2026-11-20, the user's "Do the fix": the right data column was moved
  under the altitude scale, as in the dash-34, and the fields widened by the inset that freed; ±4.0° and ±5.6° before).
  Since 2026-11-20 ALT AUTO's `AR` box sits on the thermometer's index, off the right column. The lower data block
  is centred: the two data columns sit symmetric about the HUD centre (cockpit.json `DataColumns`: Sufa ±66 px, about
  the real place; Barak ±47 px, as far out as its glass holds the widest row), and the roll indicator has its real
  70 mr radius on both jets, clear of the columns (docs/real-hud.md "Data windows", "Scales";
  `real_hud::f16::tests::ar_and_the_roll_tics_stay_off_the_text`). Before, the block was off-centre and the arc was
  shrunk to clear the right column. The F-16D manual's HUD pictures show its
  own frame. Open: the new HUD's maker, field of view and look.
- **Real missile performance, the core (2026-11-19, the user's "ok so finish the missile works", avionics-plan.md
  §7):** the AIM-9M, AIM-9X, Python 5 and AIM-120 fly a physical missile: the motor's real thrust and burn, drag by Mach
  and height, gravity, proportional navigation within the g limit, turns bleeding speed, the flight's end when too
  slow; the DLZ, the AI's launch range and the post-launch times from the same fly-out
  ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.1). Next steps 1–5 (seekers in flight, loft, fuzes, the
  missile warning's type, the threat missiles) in avionics-plan.md §7.2. Tests: `missile.rs`, `test_sim_missiles.gd`.
  Step 1 the same day: the seekers in flight (a target outside the cone is lost) and the AIM-120's data link until its
  seeker goes active (real-weapons.md §2.2); the AIM-9X's thrust-vectored turn no longer brakes it to a stop, and the
  guidance acts across the missile's velocity, so the 70° off-boresight shot hits. The burst is the same at any frame
  rate: the closest pass of the missile and the moving target over each step (real-weapons.md §2.1).
  Steps 2 and 3 (23 Nov): the AIM-120 lofts on long shots, the enemy SAM sites' then stand-in too (real-weapons.md §2.4):
  6,000 m up its zone grows from 36 to 50 km at a still target and from 56 to 86 km head on; the AIM-9X's thrust
  vectoring adds the motor's thrust to its fins' turn. Each physical missile's proximity fuze fires only within its
  blast radius, past a wider pass it self-destructs, and a hit before it arms is a dud (§2.5).
- **No band line for a change the cockpit shows (2026-11-19, the user's "Do it"):** the master arm switch, the
  helmet's picture, the DGFT / MSL OVRD switch, LASER ARM, DL, ADV MODE, the fuel switches, IFF IDENT, the bay doors,
  the bombs' submode, fuze and delay, PRE / VIS, SPOT / SCAN and the autopilot (its switches, a refused PITCH
  switch, TRIM/AP DISC and FLCS RESET, since 2026-11-25) put no line in the top strip;
  the radio lines and the lines with no cockpit sign stay ([front-end.md](front-end.md) §8 lists each). The original
  game keeps its console lines. Tests `test_sim_adir_pcd.gd`, `tests/godot/test_cockpit_notes.gd`.
- **The Adir's DAS picture and FLC (2026-11-19, avionics-plan.md slice 7 parts D and E, P9, P12, G35):** the DAS
  format shows the forward aperture's picture, grey, from a camera on the nose that renders only while the format is
  drawn; in the helmet Alt + F7 steps the night camera, the DAS's video and off (the pilot picks one, as the AFI
  says). The throttle's FLC turned (Alt + F9 / F10) steps the cursor portal's format, pushed (Alt + F8) steps the
  TSD's layers (all, without the map and route, the tracks only; inferred from the switch's name). Keys records
  251–254 ([../../docs/f35i.md](../../docs/f35i.md) §4.3). Rust test `pcd::tests::flc_turns_formats_and_steps_the_tsd_layers`.
  The per-bomb PRE pick on the briefing map (part F, G4) is built (4bdaa96ee).
- **The Adir's panoramic display and stores (2026-11-19, avionics-plan.md slice 7 part C, P1, P3, P4, P6–P11, S13,
  S15, N8; G16, G29, G34):** the pilot lays out the display ([../../docs/f35i.md](../../docs/f35i.md) §4.3): the MENU
  grid's 20 formats, widening a portal over its half, enlarging it over its windows, a window or tab into its portal,
  the five presets, the function bar's pop-ups, its SWAP and MENU (CRUS), by taps and by keys (records 241–250, each
  with a key on the laptop map); the layout is Rust
  (`crates/iaf-avionics/src/pcd.rs`). New formats on inferred layouts: WPN-A, WPN-S (the F-16 SMS's profiles, a GPS
  bomb's per-bomb targets), CNI (radios, TACAN, IFF over the F-16's up-front controls), FCS, PHM, CHKLST, DIM, the
  HUD repeat and the DAS format's frame. The SMS draws the bays and their doors with DOORS (Ctrl + Delete); the TFLIR
  has the TGP's track modes, zoom, WIDE / NARO, laser and CZ; the TMS keys act on the cursor's portal. The SPICE 1000
  goes in the bays on 4 / 8 ([weapons.md](weapons.md) §5). Tests: `modern-iaf/tests/test_sim_pcd.gd`,
  `test_sim_adir_pcd.gd`. The per-bomb PRE pick (G4) is on the briefing map (4bdaa96ee); the DAS picture and
  the FLC came with parts D and E (above).
- **A lesson's load needs its bombs (2026-11-19, fixed, [weapons.md](weapons.md) §7.1):** a load with fewer
  air-to-ground stores than the mission's ground kills is refused on the Loadout screen and the briefing ("The mission
  needs bombs: add a Mk 82 bomb"), and a `--mission` run flies the mission's own load instead. Before, a saved load
  with no bombs flew the range lesson.
- **The F-16s' fuel tanks, the STORES CONFIG light and the last own keys (2026-11-18, [cockpit.md](cockpit.md) §5.7,
  [front-end.md](front-end.md) §9.1):** the 6-DoF carries the F-16's tanks (two systems of reservoir, fuselage, wing
  and external tank, emptying from the far end; `sixdof/fuel.rs`): ENG FEED's AFT and FWD feed the engine from one
  system and move fuel into the other, OFF stops the electric pumps only (the engine runs on: until this day OFF cut
  the fuel, a misreading of the flight manual); FUEL QTY SEL shows each position's tanks, NORM runs the automatic
  forward transfer; the FUEL LOW lights read the reservoirs (and TEST). The STORES CONFIG caution lights while the
  switch is off the load's category (CAT III with air-to-ground stores or a 600 gal tank, inferred; `stores.rs`
  `loading_category`). Ctrl + F1 / F2 / F12 (quit box, cockpit / outside, flight information line) are key-table
  records 219–221, and the notebook's pages records 222 / 223 (Page Up / Page Down, the laptop map's Option + Space /
  Shift + Space). Shift + N, the 1998 game's night-vision goggles' key, is record 255 since 2026-11-19 (the F-16s'
  goggles, the entry above). Tests: `test_fuel_brake_switches.gd`, `test_switches_click.gd`, `test_notebook.gd`; the iaf-flight and
  iaf-avionics tests.
- **The F-16s' fuel and brake switches (2026-11-18, [cockpit.md](cockpit.md) §5.7):** PARKING BRAKE holds the jet
  (Shift + G; a ground start begins with it set; the F-35I's switch too), MASTER FUEL OFF flames the engine out
  (Ctrl + F), ENG FEED and FUEL QTY SEL work (Shift + E, Shift + U; over every tank since the entry above).
- **DRIFT C/O and the display knobs (2026-11-18, [cockpit.md](cockpit.md) §5.8):** DRIFT C/O centres the HUD's flight
  path marker (Shift + J), WARN RESET puts the FUEL cue and the repeating "Altitude" call out (Ctrl + R), the MFDs'
  CON and GAIN rockers set each display's contrast and sensor picture (Shift + 7 / 8 / 9 / 0). Partly: the HUD's CONT
  wheel (Ctrl + H) washes out the symbols' edges, a stand-in: the HUD draws no infrared picture. The directions of
  these and of the fuel and brake switches were checked: none reversed.
- **The F-16s' controls that moved only (2026-11-19, [cockpit.md](cockpit.md) §5.9):** of the 47 that moved and did
  nothing, 13 work their system: the OXY QTY test (OXY LOW), the EPU and its guard (its lights and EPU FUEL), the LG
  warning horn and HORN SILENCER, ALT GEAR, GND JETT ENABLE, VOICE MESSAGE, F-ACK (the fault list), COMM 1, MAX POWER
  (inoperative on the real jet); partly ILS, TACAN and INTERCOM; then ALT REL (the stick's WPN REL) and the threat
  display's brightness knob. 29 stay moves only with their reason in `f16_status.json` (no system in the sim, or
  parked; the HUD's TEST and GPS among them); 1 is still to wire (RF); the autopilot's PITCH and ROLL work since
  2026-11-19 (below). Tests: `test_move_only_wired.gd`, `test_controls_all.gd`.
- **The F-16's own autopilot (2026-11-19, [research/f16-autopilot.md](research/f16-autopilot.md), [cockpit.md](cockpit.md)
  §5.10):** the PITCH switch engages ALT HOLD or pitch ATT HOLD, the ROLL switch HDG SEL (the EHSI's heading marker),
  roll ATT HOLD or STRG SEL (the steerpoint), as the flight manual gives them: +0.5 to +2 g, 30° of bank, 20°/s, ±60°
  of attitude, stick steering in the attitude modes, the paddle (Shift + I, held), and the PITCH switch dropping to
  A/P OFF with AIR REFUEL open, ALT FLAPS below 400 kt, the gear handle down, MPO, TRIM/AP DISC (Shift + 6 or its switch), the low
  speed tone or the sim's own autopilot flying. Above 15° of α or without its data, FLCS A/P FAIL (FLCS FAULT, the fault
  list) until FLCS RESET (Ctrl + L or its switch); A/P DEGR on the manual's three timers. Its commands add to the stick's in the
  control laws. Keys Shift + 2 / 3 (PITCH), Shift + 4 / 5 (ROLL). The A key's autopilot is unchanged. Tests: the
  autopilot's Rust unit tests, `f16_autopilot_flies_each_mode_through_the_control_laws`, `test_f16_autopilot.gd`.
- **The key faults the manuals exposed (2026-11-18; the user plays on a Mac laptop's keyboard, no HOTAS;
  [front-end.md](front-end.md) §9.1):** the speedbrakes have their own switch keys (Speedbrakes open (hold) on
  B, Speedbrakes close on Shift + B: open while held, they stay when let go; [flight-model.md](flight-model.md)
  §9.11) and Wheel brakes (hold), on W, brakes the wheels only while it is held (a ground start is held by the parking brake, Shift + G; 18 Nov),
  with Next waypoint on Shift + W and Previous waypoint on Shift + Q (the user, 2026-11-18); the Drag chute key and row
  are gone (no jet has one);
  the roll trim, MANUAL PITCH, STORES CONFIG and the GPS bomb's keys are rows of the Keys screen and of the manuals' key card;
  the cards' Throttle – OFF items carry their key (Shift + 1). For the Mac: chaff and flares on Ctrl + Z / Ctrl + X,
  the weapon view on F2, laptop keys for the eight commands on Page Up / Page Down / Home / End, and Ctrl + Q /
  Ctrl + M named with Ctrl. A test fails on a listed command with no key on a Mac laptop
  (`every_listed_command_has_a_key_on_a_mac_laptop`); `modern-iaf/tests/test_switch_keys.gd`, `test_devices.gd`. Not started (not in the user's words): a
  SPD BRK switch to click (the cockpit models have none); the speedbrakes' own line on the F-16's landing card; a
  speedbrake button in the Hotas X's map (`data/devices/hotas_x.json`: its brake button is the wheel brakes now).
  The own keys' records and the notebook's laptop keys were done later the same day (the entry above).
  The notebook's card keeps naming no key (the user, 2026-11-13); the manuals' step tables show the throttle's keys.
  With an autopilot mode flying, the brake control still opens the speedbrakes in the air.
- **The F-16s' lighting controls (2026-11-17, the lights audit part B, [cockpit.md](cockpit.md) §5.5; approved
  17 Nov):** the lighting panel's dimmers, MAL & IND LTS, NVIS, INDV LTG CONT and DATA ENTRY DISPLAY,
  the ICP's BRT wheel, the exterior lights panel and LANDING / TAXI each do their job; LE FLAPS rests at AUTO and its
  caution lights at LOCK (`modern-iaf/tests/test_cockpit_lights.gd`). ANTI SKID and SEAT NOT ARMED stay
  test only: the anti-skid system and the seat lever are not modelled (STORES CONFIG lights since 2026-11-18, the first
  entry).
- **The Adir's TFLIR camera and display controls (2026-11-18, fixed):** the TFLIR picture starts when the pilot picks
  TFLIR (a tab, a window, the MENU grid), presses the FLIR page key with TFLIR already shown, or clicks its picture;
  it stayed at NO VIDEO before because the display set the page alone and the key refused a page already shown. The
  function bar's SWAP trades the bar's halves; its MENU opens the MENU page as a pop-up (CRUS: the default layout); a
  portal's `CNTL>` opens the format's control page (TSD, SRCH, TFLIR: zoom, WIDE / SPOT, the laser)
  ([../../docs/real-mfd.md](../../docs/real-mfd.md) "F-35I", [../../docs/f35i.md](../../docs/f35i.md) §4.3;
  `modern-iaf/tests/test_sim_adir_pcd.gd`). The MENU page's LITES and HMD are not built.
- **The bombs' release submodes and fuzing (2026-11-18, avionics-plan.md slice 9, S3–S6, S8, M4; G21, G22, G25):**
  on the Sufa and the Barak the SMS's A-G menu has CCIP, CCRP, DTOS, LADD and MAN; CCRP and LADD aim at the radar's
  designated point, the pod's track or the steerpoint and release by themselves with WPN REL held, DTOS designates
  under its TD box in the dive, LADD gives the pull-up cues for a 4 g loft to 45°, MAN shows the primary reticle on the
  RET DEPR wheel; OSB 18 the fuze, OSB 17 the arming delay; a bomb hitting before it arms is a dud, with `LOW` on the
  HUD ([weapons.md](weapons.md) §9; keys Ctrl + G, Alt + Q, Alt + 0, Ctrl + V / Alt + V;
  `modern-iaf/tests/test_sim_bombs.gd`, the laser path included). The range missions' second steerpoint is their
  target steerpoint, every GPS bomb's PRE target without a pick of its own. Not started (outside the plan's rows): RBS, ULOFT, the CNTL pages. The Adir carries
  only GPS bombs: its share is the PRE target.
- **The GPS bombs' PRE targets on the briefing (2026-11-19, A61 option A; avionics-plan.md S14, G4):** the map's
  PRE targets chip (with a GPS store aboard) puts a panel in the text card's place: each GPS station, a rack opened
  into its bombs; a click on a row, then on a mission target, a steerpoint or any point of the map sets its target, a
  right click (or Delete) clears it ([front-end.md](front-end.md) §10.2). The picks live in the pilot's loadout
  (`pre`; saved loadouts keep them, old ones have none, a mission's own loadout may carry them) under one rule in Rust
  (`gps::pick_ok`); the flight takes them (`flight/fly.gd`), each bomb flies to its own; the F-16 SMS shows the next
  bomb's PP n/N, its target's name and place and the next bomb's target, the Adir's WPN-S each bomb's target by name.
  The rows and clicks are reborn's TSD's, moved to `shared/weapons/pre_pick.gd`. `modern-iaf/tests/test_sim_pre_targets.gd`.
- **The air-to-air missiles' employment flow (2026-11-18, avionics-plan.md slice 8, W1, W4, N7, P12, S13; G26,
  G27):** on the Sufa, the Barak and the Adir: `]` selects, the radar locks, the IR missile's seeker caged on the lock,
  the helmet or the boresight hears the target; Shift + M uncages it to track (the HUD's large diamond), Ctrl + S or
  the F-16 SMS's OSB 2 steps SPOT / SCAN; SHOOT, the launch (the Adir's AIM-120 from its bays); after it the time to
  active (A) and to impact (T) on the HUD, the helmet, the FCR and SRCH, the target's tail and its X for the last 8 s
  ([weapons.md](weapons.md) §8; `modern-iaf/tests/test_sim_missiles.gd`). Not started (outside the plan's rows): the
  pre-launch time of flight, the M-pole / F-pole ranges, the SLAVE / BORE and COOL options.
- **The Adir's radar, sensors and helmet (2026-11-17, avionics-plan.md slice 7 part B, A2–A7, E5, H6–H8, N9, P5):**
  the real FCR's controls on the APG-81's row (`radar.fcr`; the Sufa's keys): SRCH with CRM RWS / TWS / VSR, SAM's
  four bugs, STT, ACM and BORE, the cursor with its altitude coverage; ASR with the ground map as a grey SAR picture
  (GM, EXP, DBS1, DBS2, FZ, SP, CZ, GMT, SEA, AGR); the combat ID (friend green circle, unknown yellow square,
  hostile red diamond) on SRCH, ASR, the TSD and the helmet's lock (`aiff.rs` `combat_id`, inferred); the TWD with the
  range's radar drones; the DAS's MAW on the TWD and in the helmet; the data link's tracks on the TSD; the helmet's
  break X and pull-up cue (the F-16's GAAF rule, inferred). `modern-iaf/tests/test_sim_adir_radar.gd`. Electronic
  attack stays out (§8.5); the SRCH layout stays inferred (G32: no source).
- **The Barak's avionics (2026-11-17, avionics-plan.md slice 6, §3 B1–B11):** today's upgraded F-16D (Barak 2020,
  the Sufa's avionics installed) as data merged over the F-16's definition (`modern-iaf/data/planes/f16.json`): the
  real FCR's controls on the APG-68's row (CRM RWS to 43 NM, SAM with one bug), the colour MFDs with the HSD's map, the
  AIFF, no MAW, the wide-angle HUD (its own HUD since 19 Nov, above). Every Sufa avionics test now flies both jets (`base.gd` `sim_f16s`;
  `IAF_SIM_JET=f16d` runs one). Found and fixed: the Barak had none of the real FCR (its definition had no
  `radar.fcr`); the TACAN started on Ramon's channel on every jet (now the home base's station).
- **The F-16s' 3D-cockpit lamps (2026-11-17, the lights audit, [cockpit.md](cockpit.md) §5.2):** every lamp of the
  model lights, the caution panel's 32 among them; each is wired to the state that lights it (the start-up's lamps on
  the battery, the ELEC panel, JFS RUN, the cautions and MASTER CAUTION with its reset and the ELEC panel's CAUTION
  RESET, the test switches, the threat warning panel's buttons, ECM ENBL), and MAL & IND LTS lights them all. Lamps of
  systems the game lacks (the EPU, TF, the AR system, the marker beacons, the seat, oxygen) light only in that test
  (`modern-iaf/tests/test_cockpit_lamps.gd`).
- **The Sufa's up-front controls, HUD panel, navigation and DGFT (2026-11-17, avionics-plan.md slice 5 part A,
  G2, G17, G18, G28, G29; [ufc.md](ufc.md)):** every DED page the sim can feed with data entry on keys and the 3D
  ICP (STPT editing, markpoints 26–30, BINGO, ALOW, CRUS, TIME, T-ILS with TACAN to the bases, INS, BULL, LASR,
  COM1 / COM2 and the backup UHF); the F-16s' HUD control panel's switches (the Ra'am's work), ALIGN, SIM and the SOI asterisk; no steering
  until the INS navigates; DGFT / MSL OVRD on V / Shift + V; the EHSI's TCN. The break X (G2): steady on a lock inside
  Rmin, flashing at the GAAF advisory from the radar altitude, none with RDR ALT off; the frame is reborn's F-16 Real
  HUD's (`modern-iaf/tests/test_sim_hud.gd`).
- **The F-16s' EW and identification (2026-11-17, avionics-plan.md slice 5 part B, E1, E2, E4, R15, N5, N6; G13,
  G19, G20, G30, G31; [ews.md](ews.md)):** the threat display on the 3D RWR scope after the dash-34 and the ALR-69
  (labels by class, diamond, lock square, launch circle, new-threat flash and tone, PRI / OPEN, UNKNOWN, TGT SEP,
  HANDOFF, SYS TEST, the volume knobs), the range's radar drones heard from every side as "35"; the Sufa's MAW (an
  "M" with the seconds to impact); the CMDS panel, programs 1–4 and the CMS keys (P, Shift + P, Y; Shift + Y MODE,
  Ctrl + Y program) releasing through the game's dispense with the VMS's "Counter" and "Chaff flare low / out"; the
  Sufa's AIFF (O, Shift + O, TMS left in CRM: green circles, yellow squares); the data link on the HSD and the FCR (the
  DL switch); the DED's EWS pages (programs, BINGO, REQCTR / BINGO / FDBK / REQJAM), IFF, DLNK and INTG; the transponder's modes, codes and IFF IDENT (Alt + K or the left eyebrow's IFF IDENT button); the AWACS's contact calls voiced. Fixed the
  same day: the HUD's DED DATA overlapped its right column (now a block of character cells between the columns, the
  roll indicator off meanwhile), the threat symbols piled on the centre (now on rings by lethality, apart), the AIFF's
  circle sat below its FCR contact (now by slant range), the 3D DED showed 3 of its 5 lines and its columns did not
  line up.
- **The Sufa's MFDs (2026-11-17, avionics-plan.md slice 4, G8 DMS, G14–G16, G24, G25;
  [../../docs/mfd.md](../../docs/mfd.md) §9 "Modern MFDs"):** each MFD keeps three formats per master mode (NAV,
  A-A, A-G); the menu adds DTE, FLCS, BLANK and the RESET MENU (since 2026-12-17 the dash-34's whole page: MSMD RESET to the canned formats and sensor modes, PROG DCLT RESET, SBC DAY / NIGHT / DFLT RESET and DAY / NIGHT SET over the displays' SYM, BRT and CON, the STPT step; the SYM rockers on Shift + F10 / F12); the sensor of interest with its box and NOT SOI, DMS on
  Ctrl + Page Up / Down and Ctrl + `[` / `]`, the cursor and TMS keys acting on the SOI; the HSD's DEP / CEN, CPL, EXP,
  FRZ, CNTL page, bullseye and cursor (TMS up on a steerpoint makes it current); the SMS's submode menu and PROF1 /
  PROF2 per weapon; the Litening pod on the chin with the TGP's POINT / AREA / INR tracks, slaving to the radar's
  designation or the steerpoint, LASER ARM (Shift + L, the 3D cockpit's switch) and the laser; the GBU-10, GBU-12
  and GBU-16 on both F-16s ([weapons.md](weapons.md) §7). Checked on the range: a GBU-12 lased by the pod hits a
  hulk (`modern-iaf/tests/test_sim_mfd.gd`). Pods part 1 (2026-11-17): a laser bomb needs the pod (the loadout's
  Fly off with a line saying what to add, the briefing's line, the SMS's NO LASER; weapons.md §7.1) and the pod's
  cockpit steps (power-up, STBY, CZ, the TD box, the laser code, the automatic laser, MASK; §7.2;
  `modern-iaf/tests/test_sim_pod.gd`). Open: the HUD's own SOI mark (no source shows it). The Litening
  drawn with its own model (FlightGear's AN/AAQ-28 at the real 2.20 m by 0.406 m, 2026-11-17,
  [../../docs/aircraft-models.md](../../docs/aircraft-models.md) §5.1); the Hangar and the Loadout screen hang it by its
  top from the chin station, as the flight does, under the model's right chin pylon (FlightGear's, 0.69 m right).
  Pods part 1, step B (2026-11-17): the chin stations 5R (the Litening) and 5L (the engine's 13th station, pylon J),
  the LANTIRN navigation pod (AN/AAQ-13) on the Sufa's 5L and the Pathfinder on the Barak's, carried, drawn (`lantirn.glb`
  and `pathfinder.glb`; the three pods' paint: [aircraft-models.md](../../docs/aircraft-models.md) §5.7), weighed and kept by the jettisons, on the SMS inventory under 5R (weapons.md §7.3;
  `modern-iaf/tests/test_sim_chin_pods.gd`); a load with a laser bomb and no pod is not saved as a preset, and the
  Loadout screen's line is one short line, the front end's Hebrew saying פוד. Pods part 2 (2026-11-19, weapons.md
  §7.4): the navigation pod's FLIR picture on the HUD (both F-16s: warm-up, STBY / OPER, WHOT / BHOT, gain, level,
  snap-look, look-into-turn) and the Sufa's terrain following from the LANTIRN's TFR (the FLIR and TFR formats, SCP,
  ride, manual TF box, ADV MODE automatic TF, fly-ups, the paddle, MANUAL TF FLYUP, the RF switch, TF FAIL and its
  lamp; `modern-iaf/tests/test_sim_nav_pod.gd`). Open: LO TF's meaning and the formats' real layouts (no source).
  Not started (outside pods part 2): laser spot search (P6), Litening page polish (P11).
- **The Sufa's radar, air to ground (2026-11-17, avionics-plan.md slice 3, G9–G12;
  [../../docs/radar.md](../../docs/radar.md) §9.7):** R gives GM, Q steps GMT and SEA; NORM's fan and the EXP, DBS1
  and DBS2 patches (Ctrl + `;`) over a radar picture made from the terrain (slopes, shadows, dark water and runways,
  bright returns); the ground cursor on the cursor keys or the mouse; FZ, SP, CZ and STP / TGT (Alt + `;`, `'`, `/`,
  `.`); TMS up designates the cursor's point or tracks the return under it (FTT), and the GPS bombs, the SPICE in VIS
  and the HUD's TD box take that point; GMT lists the movers on a dimmed map, SEA the ships; AGR ranges a CCIP
  delivery for the FCR and the HUD. Each range has a towed target (GMT) and a barge at sea (SEA). Checked on the range
  (`modern-iaf/tests/test_sim_fcr_ag.gd`). BCN and TF stay parked (avionics-plan.md G12).
- **The Sufa's radar, air to air (2026-11-17, avionics-plan.md slice 2, G1 and G5–G8;
  [../../docs/radar.md](../../docs/radar.md) §9):** the real F-16 FCR on the game's modes: STBY at power-on, no
  radiating with weight on wheels, CRM by itself once airborne; RWS with the A6 / A3 / A1 scans, B4 / B1 / B2 bars and
  the antenna elevation; SAM keeping four bugged tracks while searching; TWS's track files kept 13 s; VSR; ACM's 20,
  60, SLEW and BORE patterns with their HUD cues; the bug centring the scan; EXP (Ctrl + `;`); the CNTL page with
  target history and MTR; NO RAD; the acquisition cursor and the TMS on keys (`/`, `;`, `'` with Shift / Ctrl, Alt +
  Up / Down, Ctrl + arrows), listed on the Keys screen. Checked against the range's drones (`modern-iaf/tests/test_sim_fcr.gd`).
- **A weapons range per jet (2026-11-17, avionics-plan.md slice 1, G3; [training.md](training.md) §3.4):** the
  Training list's third mission for the Sufa, the Barak and the Adir: a cold start, then five drones (the sim's own
  F-16 and F-35 on the shared AI under the sim's own brains: co-altitude, low, a manoeuvring one, a pair whose radars
  the RWR hears; red for the exercise, never shooting) and six ground targets (four retired airframes parked, a fifth
  towed, a target barge at sea); the mission's own load carries the bombs for them (2026-11-18, [training.md](training.md)
  §3.4: until then the load had none and the lesson could not be passed as briefed). The radar finds the
  drones, the gun, missiles and bombs destroy them, and the scorer counts air and ground kills on the debrief
  (`modern-iaf/tests/test_sim_range.gd`).
- **Every F-16 3D-cockpit control is seen to move (2026-11-16, finish list C4, [cockpit.md](cockpit.md) §5.2 "Every
  control"):** the parts FlightGear does not animate are pressed in or tilted; the proof renders every control through
  its positions (`modern-iaf/tests/_controls_shot.gd`). 2026-11-17 (C4b): the M button and the right MFD's GAIN rocker
  move (a row's own property is read from the store); the MFDs' inboard rockers and MAX POWER are seen with the head
  leaned; the proof compares full-size crops and pictures a hidden part from a lean; the EHSI draws the heading bug and
  course arrow its HDG and CRS knobs set; the ADV MODE button shows (the build hides FlightGear's Block 15 panel face
  over it) and its STBY legend lights while selected.
- **The Settings in the r3 layout (2026-11-16, the finish list's F7, [front-end.md](front-end.md) §14):** a search
  across the sections in English or Hebrew, the sections' counts, Graphics' Preset row (Laptop, Balanced, High,
  Everything on, Custom), segmented buttons for every row's choices, a cost chip per graphics row from measurements on
  the Iris Xe laptop (`tools/settings_cost.sh`), the pane on the hovered setting with its Off / On picture (our own
  renders), its description and the frame time measured during the player's last flight; Defaults and Back to the
  hangar in the footer. Devices: Keyboard with no joystick connected; the Joystick screen without axis rows then; the
  Keys and Joystick screens in the Settings' frame.
- **The autopilot's landing circuit lands every jet (2026-11-18, [flight-model.md](flight-model.md) §9.6):** NAV to a
  landing waypoint flies the 1998 circuit with laws of its own on the 6-DoF: the turns bank and pull inside the lift of
  15° α, the gear-down legs fly no slower than the speed of 11° α, the path law is as slow as the jet's g answers, and
  the final starts 7 km out, level, until the 3° path comes down. The Barak, the Sufa, the Adir and the Ra'am land at
  Ramat David from a landing weight to full fuel with 3 t of stores: 128–165 kt, 0.8–2.9 m/s of sink, stopped 0.7–1.1 km
  down the runway (were: 12 of a sweep of 24 flights crashed). Since 2026-11-25 every weight touches under the tail
  strike's 15° (13.2–14.6°): the heavier final flies 12° α and the flare stops pulling at 14.5°. Since 2026-11-19 the
  flare's sum on the 6-DoF allows for the jet's g lag: the 1998 game's Adir with 3 t of stores touches at 1.5 m/s
  (was a balloon to 2.8 m and 4.05 m/s).
- **The autopilot lands softly; the roll starts faster (2026-11-16, finish list: autopilot touchdown, roll onset,
  [flight-model.md](flight-model.md) §9.6, §9.13):** on the 6-DoF the autopilot flies a real final, 3° (inferred) at
  the speed of the F-16 manual's 13° α (about 145 kt), with a flare from about 15 m: touchdowns at 2.0–2.6 m/s (were
  4.3–9.6). The stick's roll command ramps at 688 deg/s² as reborn's Real roll does (its roll channel): 90° in
  0.80 / 0.85 s at 350 kt and 0.65 / 0.68 s at 480 kt (Barak / Sufa, were 0.87 / 0.88 and 0.78 / 0.80); the
  flaperons' sourced 62 deg/s keep it above the command's 0.55 s.
- **The Missions cards and no key caps (2026-11-16, the user, [front-end.md](front-end.md) §2):** a section's card
  shows its number, title and progress (no subtitle or "What it holds"); no button carries a key cap (Back's "Esc"
  gone everywhere, Esc still works).
- **Attributions (2026-11-16, the finish list's F8, [front-end.md](front-end.md) §5):** a footer Back, the list
  scrolls by the arrows and Page Up / Down; the six unused jet photos, their entry and credits deleted.
- **MAIN PWR's BATT, the JFS's START 1 and RDR ALT's STBY (2026-11-16, finish list C3, [cockpit.md](cockpit.md)
  §5.2):** each a position of its own in the flight model with its consequence, clicked or dragged in the 3D cockpit.
- **The crash page in Hebrew (2026-11-16, the finish list's F10, [front-end.md](front-end.md) §11):** the loading
  step by its loading-screen name in the page's language; the log's path one left-to-right run.
- **The F-16s' 3D cockpit switches work their systems (2026-11-16, finish list C2, [cockpit.md](cockpit.md) §5.2
  "Every control"):** MASTER ARM, EMER JETT, the ICP's A-A / A-G, the MFD BRT rockers, ALT FLAPS, STORES CONFIG,
  MPO, HMCS SYM INT (the helmet display's power), MAL & IND LTS (the lamp test) and MASTER CAUTION (its reset) work
  their systems, and their keys move them too. Test: `modern-iaf/tests/test_controls_systems.gd`.
- **The Pilot log, the Pilot screen, the section list (2026-11-16, the finish list's F6, [front-end.md](front-end.md)
  §2, §3):** the log's dates as the debrief's with the time, filters by jet and by mission, rows named, a footer Back;
  the Pilot screen's form in one column (no empty middle column); with every mission passed no Next on the list.
- **The pause menu and the Settings over a flight (2026-11-16, the finish list's F4, [front-end.md](front-end.md)
  §8, §9):** the pause menu names the mission and the jet; the Settings, Keys and Joystick screens over the flight
  have the front end's top bar (crumbs from Paused) and a footer with Back; a row's choices side by side, so Graphics
  fits with VSync whole. The notebook's frame cost and pictures in [training.md](training.md) §11.
- **The debrief (2026-11-15, the front-end finish list's F5, [front-end.md](front-end.md) §13):** the approved
  r3_debrief: the sheet with the goals (target, flown figure, ✓ / !) and "Next time:" from the Rust scorer, the whole
  flight on the map (the track coloured by phase, the planned route, Start / Lift-off / End pins with their times, the
  base inset) and the speed, height and load graphs with the phase band and the marked events (`IafTraining.track`);
  Pilot log, Export flight data, Back to missions, Fly again, Next mission; a record without a recording shows the
  sheet and the right column's empty state; Hebrew dates name the month.
- **The Missions and section screens, each jet's own missions (2026-11-15, the front-end finish list's M2,
  [front-end.md](front-end.md) §2, §12):** a section lists only the Hangar jet's missions (the user: "show only the
  same plane missions"), numbered 1, 2 …, with that jet's statuses, Next and progress (also on the Hangar's card); a
  mission flies in its own jet again and the debrief's Next mission is that jet's next one. The Missions screen's
  cards fill the screen and say what each section holds (Training: the jet's missions and the lessons coming later;
  the others "Coming later" with what they will hold); the section's list has a side panel on the mission under the
  focus (what it is for, base, time allowed, last result, best time); both screens have the footer's Back with Esc.
  The Settings' icon is a gear of our own, crisp at every size (Hangar, pause menu, Settings title). The Hangar's jet
  view shows no white frame while dragged; only the keyboard's focus shows a faint ring.
- **The briefing ready for several flights (2026-11-15, the front-end finish list's N1, [front-end.md](front-end.md)
  §10):** a mission names its flights (Kidon 1, the player's, and Kidon 2..4: callsign, jet, task, route, stores; Rust
  `flights.rs`, compiled into `sim.flights`); the briefing shows a mission of several flights as tabs with the
  player's picked and its line, and the map draws each other flight's route in its own colour. Every mission has one
  flight today and shows no tabs. Multi-flight missions themselves wait for their AI flights' missions.
  `cargo test -p iaf-tools --lib flights briefing sim`, `test_front_end.gd` (the sample mission
  `modern-iaf/tests/data/two_flights.json`).
- **The menu flow (2026-11-15, the front-end finish list's M, [front-end.md](front-end.md) §1, §2):** the Hangar's Fly
  opens a Missions screen with the sections Training, Campaign, Single missions and Scramble (a section without
  missions greyed, no click, no focus; Scramble opens its own screen, below); a section opens its
  list with each mission's last result (Pass with the best time, Fail, Not flown yet) and the next one to fly marked
  and focused; a row opens its briefing (no mission tabs on it any more), whose Back returns to the list; Arming
  returns to the briefing; the debrief has Next mission, Fly again and Back to missions. The list's progression logic
  is shared with reborn (`shared/mission/mission_list.gd`). Single missions waits for its missions; Campaign opens the campaign screens (2026-12-07).
- **Scramble (2026-11-24, [front-end.md](front-end.md) §2.1, [../../docs/ai.md](../../docs/ai.md) §23):** the Scramble
  card (הזנקה) opens a screen of one panel: the flight (alone, pair, four-ship) and the start (in the air, the default;
  on the runway, engines running, lined up in pairs; cold at parking), the home base named, a line naming the Pilot
  screen's enemy skill; Arming and Fly. The Date and time row (25 November), date first: a day and month this year,
  or Random, then the start time in 24-hour military time (HHMM, an hour and five-minute steps) or Random (drawn at Fly
  from the seed, shown on the notebook's DATA page); the flight starts then, Israel time with summer time, so the
  sun's path, the day's length and the moon follow the date (the temperature and the weather stay the same in every
  season). Both start at Random on each opening of the screen (0800 today under it), never stored. Fly draws the
  fight's place (one of six outside Israel's borders, within 155 km of the home base, `iaf_ai::free_combat::area`,
  [../../docs/ai.md](../../docs/ai.md) §23) and the enemy round it
  (`roll`: the task, its target and one to three more threats by the skill, from MiG-29 pairs on CAP and pairs that come late,
  the S-300 network, short-range air
  defence, Shahed-136 drones and a convoy; since 25 November the battery has its own Tor-M1 beside it and the ZSU-23-4s
  go in a pair, as in reality: [research/enemies.md](research/enemies.md) §2.7); the air start puts the flight 60 km from the place at 6,000 m. Every MiG starts in the air, the late pairs far out
  on the enemy's side, away from Israel, and flies away there when out of fuel or missiles; none uses a base (`test_scramble_airborne.gd`). The Area and
  Enemy skill rows went on the user's round-3 word (24 November). The AWACS gives the task by radio once the jet is in
  the air, in English and Hebrew ("Kidon 1, attack the convoy, bearing 040, 25 miles, free to engage"), and every minute
  while the target lives. Not scored. Scramble is a front-end screen. The AWACS has its radio
  menu page, the controller's requests and the Eitam in the sky, which orbits outside the S-300's reach
  ([../../docs/ai.md](../../docs/ai.md) §24.3). An AI fighter holds its gun while a jet of its own side is in the line
  of fire (§18.2). The MiG-29s and the Yak-130 show their R-73s and R-27Rs, on the wing and in flight. The combat logbook
  is its own job.
- **The Loadout screen (2026-11-14, the front-end finish list's F3, [front-end.md](front-end.md) §10.1):** Arming on
  the briefing opens a screen of its own: the jet seen from beneath (the Hangar's live model, the camera under it, the
  F-35I's bays open; the light from beneath per jet, weak on the F-16s' and F-15I's pale belly) with a callout per station (number, place on the wing, store, weight; an empty one dashed) and
  its line to the station on the model; LOADOUTS (the mission's own and the pilot's saved ones, named per jet, saved,
  picked and deleted on the screen; the one on the jet tinted, no side bar); TAKE-OFF WEIGHT (figure, share of the
  maximum, the wings' balance, fuel, gun rounds, chaff / flares) and STORES; Reset to the mission's, Briefing, Fly.
  The editor's rules stay (racks, refusal, drag and drop, keyboard). Since 2026-11-15 (finish list L, the user's
  notes): an edit changes its own station only, "Mirror to the other wing" (off by default) fills the pair; Fly the
  size of its neighbours; every store of a rack drawn in its place on the Loadout screen's, the Hangar's and the
  flown jet (a TER-9/A's three Mk 82, a BRU-57/A's two GBU-38; our own rack models). Real loadouts (2026-11-25): the Sufa's "Air-to-air,
  long range" from an IAF picture, badge Operational ([data-formats.md](data-formats.md) "Real loadouts"); open: the
  Barak's, the Adir's and every strike / SEAD one (listed there). `test_front_end.gd`, `cargo test -p iaf-tools --lib loadout pilot_log`.
- **Weapon physics (2026-11-14, the physics finish list W rows):** the gun's rounds fly a ballistic path (muzzle
  velocity plus the jet's, the M56's drag by air density, gravity) and the EEGS funnel predicts it (W2,
  [weapons.md](weapons.md) §1); the unguided bombs fall by gravity and their own drag through the wind, nothing
  steering them, and CCIP predicts that fall (W5, W6); the GPS bombs miss by their published CEP (W11); a drop tank's own empty weight loads the jet until it is
  jettisoned (370 gal 443 lb, 600 gal 380 lb and 300 gal 360 lb, all sourced; F27). Shared with the original game's Weapon data Real.
- **Release limits, jettisons, bay doors (2026-11-15, W17, W18, W22):** a bomb leaves only at 600 KCAS or less and in
  a dive of 60° or less; Shift+C is the F-16's emergency jettison (every store and rack but the A-A missiles and the pods in one
  press, unarmed, the tanks' fuel with them); the F-16 SMS's S-J and Space jettison the selected store with its racks;
  the F-35I's bay doors open in 0.47 s, shut 0.5 s after the release and add drag while open
  ([../../docs/real-weapons.md](../../docs/real-weapons.md) §1.11). Shared with the original game's Weapon data Real.
  Test: `test_sim_jettison.gd`.
- **Bombs, missiles and the gun in every flight (2026-11-14, the user: "the fact that you can drop weapons"):** on
  the Sufa, the Barak and the F-35I the stores hung on the Loadout screen fly with the mission; after the
  take-off's pass the flight goes on, and Shift+A, `[` and Space release the bombs (the HUD's CCIP cue; the F-35I's
  bay doors open by themselves), which fall and burst on the terrain; `]` and Space launch a missile, Tab fires the
  gun ([weapons.md](weapons.md) §5). The notebook's WEAPONS tab (key H) lists the steps per jet with their switches
  and keys; the SMS pages show the stores, the counts and the master arm. Tests: `test_weapons_flight.gd`; pictures: `_weapons_shot.gd`, flown from the front end.
- **Flight data and settings files (2026-11-14, the front-end finish list's D1, [front-end.md](front-end.md) §2):**
  the debrief's Export flight data copies the flight's recording (greyed and out of the focus without it); the
  Settings footer's Export / Import settings file write or read a `.cfg` by the sim's rules (Hebrew without its font
  in English, the pilot and the jet kept). The file dialog and these rules are reborn's, moved to
  `shared/util/file_export.gd`, which both games call.
- **First run, Hangar, missing data (2026-11-14, the front-end finish list's F1, [front-end.md](front-end.md) §1, §3,
  §12):** "Preferences" is "Settings" on every screen (the Hangar's button, the title, the crumbs, the pause menu);
  Attributions in Hebrew "קרדיטים ורישיונות" (the front end and the setup wizard). Create your pilot shows a head and
  shoulders in the empty 3:4 frame, then the typed name's initials, and no pilot in the top bar yet; Up / Down move
  between Name and Nickname, Up from Name to Choose a picture. The Pilot screen's logbook is a panel down to the bottom
  bar. The Hangar's focus order: Settings, the pilot, the jets, Fly, Attributions; Down from Fly stays. Without the
  sim's data the Hangar and Pick a mission say what is missing and the command `./modern-iaf-setup` (Windows
  `.\modern-iaf-setup.ps1`), Fly greyed and out of the focus, and the Hangar tries no model load without the converted
  descriptor (its still picture instead). Missions and campaign stays greyed.
- **The canopy opens and closes (2026-11-14, canopy round 3):** on the Sufa, the Barak and the F-35I the canopy
  stands up at a cold start (the F-16s' 34°, measured on a photo since 2026-11-25; the F-35I's 30°) and comes down over 10 s at its checklist step (shut at once on a hot or airborne
  start), outside and from the seat alike. Each canopy has an opaque frame round the glass painted as the airframe
  and turns about its own hinge (the F-16s' aft, the F-35I's front); the F-35I's control is a yellow lever on the
  left wall, aft of the throttle ([training.md](training.md) §7.1, [cockpit.md](cockpit.md) §5.2,
  [../../docs/f35i.md](../../docs/f35i.md) §4.1, [../../docs/aircraft-models.md](../../docs/aircraft-models.md)).
  Pictures: `_canopy_shot.gd`. The F-16D model is also reborn's "Models: Detailed" F-16, which shows the new frame.
- **The start-up switches both ways (2026-11-13, the switches audit's M2, first part):** on all three jets every
  start-up switch goes back off by its key or a click and on again, with its consequence: main power off darkens
  everything, the starter off stops a crank, the avionics off darken the displays and lose the INS alignment (a
  warm-up and a new alignment when back on), the INS knob off loses it (since 2026-11-15 the knob turns through all
  six positions both ways, by the mouse and its key: STOR HDG 90 s, NORM 8 min, NAV keeps the alignment, ATT loses
  it; cockpit.md §5.2), the canopy opens; the JFS switch springs back to OFF at 52 %. The flight model holds the
  positions (`start.rs` `Start::on`); the checklist, the card and the debrief read them, so a switch back off undoes its step ([cockpit.md](cockpit.md) §5.2 "Both ways";
  `test_switches_both_ways.gd`). The in-between positions (MAIN PWR BATT, JFS START 1, RDR ALT STBY) work since
  2026-11-16 ([cockpit.md](cockpit.md) §5.2 "The in-between positions").
- **Each power switch its own system (2026-11-13, the switches audit's M2b):** on the Sufa and the Barak the
  generators give the displays' power, and each AVIONIC POWER and SNSR PWR switch powers its own system after a 3 s
  warm-up: MMC the HUD, ST STA store release, MFD the MFDs, UFC the DED, FCR the radar, RDR ALT the HUD's radar
  altitude; the INS needs main power only. Each has its own command (219); Ctrl+A throws the four AVIONIC POWER
  switches, and since 2026-11-17 the FCR and RDR ALT on with them (a keyed start had left the radar held at STBY and
  the HUD without the break X's radar altitude; `test_sim_radar.gd`); after a start by clicks the key powers the FCR
  too, and the switches work after a lesson's pass (`test_radar_cold.gd`); the avionics step is the four on
  ([cockpit.md](cockpit.md) §5.2 "One by one"; `test_switches_both_ways.gd`).
  Open: the real consequences beyond the switches' names (sources). Since 2026-11-25 the CARA ALOW and GAAF voices
  stay silent with RDR ALT off, as the HUD's R row and break X (`gaaf::alow` / `advisory` take the CARA's height).
- **The jet's checklist card (2026-11-17):** one real checklist per jet in every mission, the notebook's CHECKLIST tab:
  the F-16s' after the real F-16C/D normal procedures (68 items, 53 checked by the sim, 15 read and acknowledged since
  2026-11-25), the F-35I's from the public start flow and inferred (38 items, 28 and 10); each checked item ticks from the cockpit's
  state, the current one ringed in a lesson; the start-up lessons ask for its items through BEFORE TAXI; LEFT HDPT and
  RIGHT HDPT power the chin pods ([training.md](training.md) §12; `test_checklist_card.gd`). Since 2026-11-18: the
  F-35I's card holds the items a public US Air Force instruction requires (the survival kit switch, loose items, the
  helmet display's preflight, the ops check, the "gear down" report, the post-flight walk-around, the taxi speeds and
  the fuel calls); both cards name each control as its panel does and state the reaction the cockpit shows; BEFORE
  LANDING opens on the approach (it never did: the rule read a height above the ground the flight's state does not
  hold); `test_card_landing.gd` flies the card home to a cold jet. Since 2026-11-25 the F-16's speed brake items and the F-35I's seat items are checked
  ([cockpit.md](cockpit.md) §5.12); read and acknowledged stay the oxygen, the IFF, the trim (the sim has the roll trim
  only) and the F-16's ejection safety lever (none in its cockpit model); since 2026-12-03 they tick as their section
  opens, so a check ride that lists the whole card can reach 100 % on `checklist_items`. The autopilot's landing circuit
  with the 6-DoF jets, which sank the Sufa into the ground here, lands since 2026-11-18 (the entry above on the
  autopilot's circuit).
- **Every checklist switch by the mouse (2026-11-13, the switches audit's M1):** the throttle takes no mouse since
  2026-11-15 (the user: "shouldn't be able to move the throttle or stick from the mouse"; it took the wheel and drags);
  the landing gear handles (both F-16s, the F-35I) send the G key's
  toggle; the F-16's FCR and RDR ALT switches (FlightGear's own `fcr-switch` / `rdr-alt-switch`, now nodes of `f16.glb`) move on a click
  and power the radar and the radar altimeter since M2b ([cockpit.md](cockpit.md) §5.2). `test_switches_click.gd` checks every switch of each jet's
  start-up, take-off and landing steps resolves to a clickable part, lights and sends its command. The F-35I's
  CANOPY control is a lever on the left wall since 2026-11-14 (the canopy entry above).
- **The pointer comes back after a mouse look (2026-11-13, the user's Mac):** the right drag hides the pointer while
  held; on release, a release the view missed, a lost focus or a pause it shows again where it was
  ([cockpit.md](cockpit.md) §2). `test_sim_look.gd` checks it.
- **The right glove holds the stick (2026-11-13, the user):** looking down in the F-16s the right glove wraps the
  side-stick's grip (it hung 9 cm ahead of it) and the left palm sits on the throttle's head (it lay on the console
  beside it), its fingers closed on the grip (they spread onto the panel beside it), cold and in flight
  ([cockpit.md](cockpit.md) §5.3). `test_cockpit_view.gd` checks both hands.
- **No mission card (2026-11-13, the user):** a flight starts with nothing over it, the flight running; the in-flight
  mission card and its H key are gone (record 118 and H are the Checklist notebook's since). No key hint over the
  flight since 2026-11-15 (the Esc line removed; [front-end.md](front-end.md) §8); only the notebook's help line in
  the pilot's first start-up mission. The goals are in the briefing, the live "To
  complete" line, the completion message and the debrief. `test_flight_ui.gd` checks it.
- **Reborn's code reused (2026-11-14, the reuse audit's R1–R3):** the mission page preloads the ground and models
  with reborn's `TerrainPreload` ([front-end.md](front-end.md) §7); the briefing map's wheel zoom and the notebook's
  wheel take `Settings.zoom_steps` / `wheel_steps`; the Settings' shared rows take their choices and greying from
  `shared/util/pref_choices.gd` (MetalFX named on a Mac).
- **The pilot's checklist notebook, part 1 (2026-11-13, the approved mock-up's look A):** in every flight a paper
  notebook; H raises it at the screen's lower right and stows it. Tabs START-UP, TAXI / T-O, RADIO,
  LANDING, EMERGENCY, DATA; a tab click, the wheel or a trackpad's scroll (`Settings.wheel_steps`, as reborn's
  text windows, 2026-11-14), PgUp / PgDn and the page's own ‹ › with its page count turn it. No
  key hints on it; a help line in the first start-up mission only. It replaces the start-up card: the steps whose
  switches are on ticked (a switch back off unticks its step), the step to take now marked. In a start-up training
  mission an outline of the current step's switch's own shape (and of the F-16's RPM dial for the idle step), a pointer
  at the screen's edge for a part out of view, the board sliding off an outline it would cover. English and Hebrew (mirrored). RADIO's
  frequencies: OurAirports' where published, the rest invented ([training.md](training.md) §11). `test_notebook.gd`.
  Open: the GUIDE tab and the front end's Guides screen (part 2). By the mouse since 2026-11-25: the F-35I's
  ejection handle; the throttle's OFF stays the keys' (the user, 15 Nov), the toe brakes the keys' and the joystick's,
  PARKING BRAKE a click on both jets ([cockpit.md](cockpit.md) §5.12).
- **The F-16's approach speed matches the manual (2026-11-11):** TP-1538's speed-brake tables gave the open speed
  brake lift (+0.25 CL at 13° α); the 6-DoF flies the JSBSim model's speed-brake drag instead, and its flaps' lift
  (+0.122). The 13° α approach is 136–139 kt at the manual's three weights (manual 139–141 kt, was 118–121 kt)
  ([flight-model.md](flight-model.md) §9.17). Since 2026-11-15 the F-16s' speed brake stops at 43° with the main gear down
  (T.O. 1F-16A-1); the Adir's surfaces have no such limit (inferred).
- **The Adir's own flight figures (2026-11-16, finish list F23):** one F-35I set (`data_set::F35I`) that the 6-DoF
  and the original game's F-35I both read: the control law's 50° α limit (Lockheed Martin; a full pull at 150–400 kt
  peaks at 51–52° and holds 50°, a full push recovers in under 6 s), +9 g, the F-16's roll (inferred), a nose-down
  moment at high α and an α-rate lead in the limiter (both inferred), the approach at 152 KCAS and 13° α (USAF
  accident report) and a 134 kt 1 g stall (inferred; 128 kt measured) asserted ([flight-model.md](flight-model.md)
  §9.19, [../../docs/f35i.md](../../docs/f35i.md) §2.1). Open: the F-35's roll rate and climb (no public figure),
  the sustained turn's Mach and altitude (DOT&E gives 4.6 g without them; searched 2026-11-25).
- **The trailing-edge flaps droop with the gear handle (2026-11-11):** on the 6-DoF the F-16s' and the Adir's
  flaperons go 20° down with the gear handle below 240 kt, less to 370 kt, and up with the handle, in the gear's 3.1 s
  (the F-16 flight manual); their lift, drag and nose-down moment are inferred (DATCOM, FM-0's drag); the models'
  flaperons droop with them ([flight-model.md](flight-model.md) §9.16).
- **The cockpit zoom one way per scroll; every jet's view alike (2026-11-11, the Mac play test's P1):** each wheel or
  trackpad step narrows the view (the true size kept between the wide and the narrow view; a step against the scroll
  dropped until it pauses), clamped at both ends; the trackpad zooms too. The Barak, the Sufa and the F-35I open at the
  same wide view, the F-16s at the same eye ([cockpit.md](cockpit.md) §2). Home's Pilot log entry removed: the pilot
  block → the Pilot screen's Pilot log button ([front-end.md](front-end.md) §3). `test_cockpit_view.gd`,
  `test_front_end.gd`. On the Mac at default settings the F-16I and F-16D cockpits have the same horizontal FOV (85°) and eye point
  (only the HUDs differ: the Barak's Block 50 frame against the Sufa's wide-angle glass).
- **Mouse look in the cockpit (2026-11-11, the Mac play test's finding 9):** hold the right button and move the mouse
  to turn the head, double right-click to centre it; the wheel zooms from the wide view through the true size to a
  narrow 20° view for reading the MFDs. The left button stays on the switches. No head lean with the mouse
  ([cockpit.md](cockpit.md) §2). `test_sim_look.gd`.
- **Head yaw limit (2026-12-03):** the mouse, the snap views and the padlock turn the head at most 155° to each side
  (docs/views.md §4.4); the 1998 game's head turns all the way round. `test_head_limit.gd`.
- **Cockpit zoom out to 100° (2026-12-03):** − and the wheel zoom the 3D cockpit out past its opening 85° to 100°
  across the screen (docs/views.md §4.4); the 1998 game keeps its limits.
  `test_cockpit_view.gd`.
- **The HUD stays on its glass (2026-11-11, the Mac play test's finding 10):** looking down or aside at the dash the
  HUD's symbols stay on the combiner glass while any of it is on the screen; the DASH takes over only once the glass
  is out of view ([cockpit.md](cockpit.md) §4, docs/cockpit.md "3D cockpit").
- **The F-16s' canopy switch and yellow lock lever (2026-11-18, the user: "bring it back with the right switch and
  yellow thingy"):** on the left side wall under the canopy sill, modelled after a photo of the real jet and fitted to
  it from the photo's camera. The switch held runs the canopy, the lever down locks it and puts the CANOPY light out;
  Ctrl+K does the whole sequence ([cockpit.md](cockpit.md) §5.6). The grey rod drawn on the sill from 2026-11-11 was
  removed the same day (the user: "remove the f16 cockpit handle. It isn't right for sure"). Open: no marking, the
  jettison T-handle and a two-seater's own wall: no public source found (searched 2026-11-26).
- **The F-16s' DED DATA and DEPR RET switches (2026-11-19, A62):** the HUD remote control
  panel's third and fourth switch move and are clicked as its other four; each a click or its key (Alt + D, Alt + R)
  ([cockpit.md](cockpit.md) §5.11).
- **The hands on the stick and the throttle (2026-11-11, the Mac play test's finding 12):** the left glove holds the
  throttle's grip and follows it over its travel (two shape keys in `f16_pilot.glb`); the right glove holds the stick
  ([cockpit.md](cockpit.md) §5.3).
- **The start-up checklist card, one step at a time (2026-11-11, the Mac play test):** a start-up flight opens with the
  checklist card only; the card is smaller and shows the step to take now with its key, place and wait, and its number
  of the steps ([training.md](training.md) §7.1). Replaced by the pilot's notebook on 2026-11-13
  ([training.md](training.md) §11).
- **The radio lines at subtitle size (2026-11-11, the Mac play test):** 20 px at 1080, was 26
  ([front-end.md](front-end.md) §8). `test_flight_ui.gd`.
- **The F12 info line: the mission and the FPS (2026-11-11, the Mac play test):** the sim's line leaves out the 1998
  game's modes, place, speed and controls (`Settings.info_line_full`, [front-end.md](front-end.md) §8).
  `test_flight_ui.gd`.
- **The black world with TAA or Upscaling (2026-11-12):** with Anti-aliasing TAA, or Upscaling Quality / Balanced,
  the 3D cockpit's own picture lost its alpha and laid black over the whole world (reproduced on Linux, Iris Xe, with
  the player's settings; each of TAA alone, FSR 1 alone and FSR 2 did it). The cockpit's picture is now drawn at full
  size with MSAA 4× whenever the flight uses TAA or an upscaler ([cockpit.md](cockpit.md)).
- **Finding the Mac's black world (2026-11-11):** a flight's start on the Mac ended in a black world under a fine 3D
  cockpit. A bisect switch now turns graphics features off for one run (`IAF_SAFE=all ./start-modern-iaf`, then half
  the names back on per run); after the first 10 frames the log lists every shader in use and whether it compiled,
  and a failed one opens the crash page; the start watch covers those frames too, and a pause no longer counts as a
  hang (a 30 s frame only logs `hang:`: a Mac's first start can compile shaders that long in one frame) ([front-end.md](front-end.md) §11.1). The Levant sky's `acos` of a direction a hair over 1 gave NaN, which Metal carries into the radiance map, the fog
  and the ambient light (`atmosphere.gdshader`, also `normalize` of a zero vector looking straight down and two
  reversed `smoothstep` edges; the same `acos` in `cloud_layer.gd`, an `exp` overflow in `city_glow.gdshaderinc`); and
  the cockpit's picture no longer goes through MetalFX, whose output need not keep its alpha (an opaque cockpit
  picture would lay black over the world; `cockpit_origin.gd`). A Mac flight start at mission 2012 draws the world with no `hang:` and 0 failed shaders (first world frame 3.6 s).
- **A flight's start: no hang, faster, watched (2026-11-10, the Mac's P1 finding):** the mission card opened at the
  start under the loading screen and froze the flight, so the loading never ended on a player's machine (every
  scripted run skipped the card); the card is gone since 2026-11-13. The jet, the 3D cockpit and the pilot's body parse on
  worker threads from the start; the jet, the cockpit and the weapons are each drawn first in their own frame, named
  on the bar. Ramon's take-off from the flight scene: first start (no shader cache) 18.1 s, was 26–48 s; warm 4.4 s,
  was 5.1 s ([front-end.md](front-end.md) §7). A watchdog opens the crash page (§11) when the loading stops; every log
  line starts with its time ([../../docs/logs.md](../../docs/logs.md) §2). `test_start_watch.gd`.
- **The folder `modern-iaf/` (2026-11-10, [plan.md](plan.md#decisions-of-10-november-2026)):** the code folder was `iaf-2026/`; the game
  launcher is `./start-modern-iaf` (+ `.ps1`). Built data in `assets/converted/iaf-2026` moves to `converted/modern-iaf` on the
  first run of a launcher, the wizard or `iaf-sim` ([setup.md](setup.md)).
- **[D3](plan.md#d3-f-15c-baz-at-tel-nof), the F-15C Baz's data and Tel Nof (2026-11-09):** the Baz's unit record
  (`data/db/units/f15c.json`) compiles into the sim's bdb, and Tel Nof (LLEK, from OpenStreetMap and OurAirports) is
  the fifth base `iaf-sim airbases` compiles, with a Baz parking spot and a paved taxi path to 33L
  ([airbases.md](airbases.md)). `sim::tests::every_data_file_compiles_and_loads`,
  `sim_bases::tests::the_departure_is_paved`.
- **The F-15C Baz's 3D cockpit, the model (2026-12-23, [research/f15baz.md](research/f15baz.md) §3.3):** today's
  upgraded front cockpit, ours (`tools/f15c/cockpit3d.py`, `shared/extra/models/cockpit3d/f15c.glb`): real moving
  instruments, both consoles, the HUD on its braced plates, the later F-15C's stick grip, worn paint, pedals, the
  seat's green cushion, the light through the canopy ([cockpit.md](cockpit.md) §5.5). `f15c_status.json` says what each control does;
  `test_f15c_inside.gd` holds every part inside the jet.
- **The F-15C Baz's displays and avionics (2026-12-24, [research/f15baz.md](research/f15baz.md) §11):** the radar scope,
  the round warning scope, the colour display's menu, the up-front control display with its keys, the HUD, the radar
  panel, IFF and interrogator, data link, the EL/L-8222's jammer, INS / GPS, TACAN, ILS and the F-15C's voice set, on
  the Ra'am's code with the Baz's data. The HUD's scales, rows and ladder fit the Baz's own combiner glass in every
  mode. `test_f15c_cockpit.gd` and `test_f15c_avionics.gd` fly it. Open, for want of a source: the display rockers, two keys under the up-front display, the navigation keypad's
  and the built-in test panel's legends, the radar panel's SPL and CONTR, the WPN page, the overload warning system, and
  the NCTR and EWWS.
- **The F-15C Baz's own switches (2026-12-24, [research/f15baz.md](research/f15baz.md) §10):** ATT HOLD and ALT HOLD
  (Ctrl + Shift + H / L) under the F-15C's disengage rules with AUTO PLT, the landing gear warning (the handle's red light
  and a tone, silenced with Ctrl + Shift + W) and the right console's and instruments' light knobs.
  `test_f15c_switches.gd`.
- **The F-15C Baz's course, card and notebook (2026-12-24, [training.md](training.md) §16.14):** the Ra'am's lessons
  flown by the Baz from Tel Nof with TO 1F-15A-1's steps, speeds and limits (all but low level by night and
  the dive bombs), its checklist card, its notebook pages and the instructor in a second Baz.
- **The F-15s' systems by their TOs (2026-12-25; [flight-model.md](flight-model.md) §9.25, §9.27):** the GEN switches give
  no power by themselves (a cold jet is dark until the first engine turns, or on EXT PWR RESET), the JFS switch stays ON
  and the handle starts it, the JFS runs in the air up to 450 kt (TO fig. 3-1), a failed generator can come back when its
  switch is cycled, the emergency gear handle has its RESET, and the radar goes to STBY after landing. The Baz alone: 80 %
  thrust in the secondary engine mode, its INS's 3 and 9½ minutes, and MASTER CAUTION putting out the HYDRAULIC light.
- **The F-15s' inlets, load limits, smoke and fuel balance (2026-12-28; [flight-model.md](flight-model.md) §9.20, §9.29,
  [training.md](training.md) §15):** the inlet ramp switches and the inlet failure, the speed, gear and rolling g limits by
  the load (past the speed limit the airframe shakes before it is damaged), smoke in the cockpit with the vent and the canopy to clear it, the roll of a fuel difference, and in the Ra'am
  RAD ORIDE. The Baz's L INLET and R INLET lamps light with an inlet failure. The idle thrust in the secondary mode is
  twice the normal one with the wheels down, in the F-16s and the F-15s (the F-15s' factor inferred).
- **The F-15s' start faults, computers and headset (2026-12-28; [flight-model.md](flight-model.md) §9.29,
  [training.md](training.md) §15, [../../docs/f15i.md](../../docs/f15i.md) §4.1):** the JFS on its two accumulators, six
  start faults, the central computer's failure with the backup formats and CC RESET, the attitude and air data failures,
  the mode 4 replies with the REPLY light and tone, the refuelling order with the slipway lights; and in the F-15s and the F-16s the
  localizer's and TACAN's Morse identification ([sound.md](sound.md) §1.13). The F-16s' ENG CONT at SEC runs the
  secondary engine mode ([cockpit.md](cockpit.md) §5.12.1). The throttles and the stick are the keys' and the
  joystick's, by the user's word of 15 November 2026.
- **The F-15C Baz's missions and campaign (2026-12-24, [research/f15baz.md](research/f15baz.md) §8.1):** Scramble from Tel Nof (in the air, on 33L, cold in a shelter), 133 and 106 Squadrons' CAP four-ships on the
  campaign's defensive days and strike four-ships on its strike days, a day each (three GBU-31, or GBU-31(V)3 against the
  airbases, with the conformal tanks on every jet of the flight; an Adir four-ship suppresses the target area's
  air defences first; the far strikes refuel on the way home too, by jet; AI wingmen start with their external tanks full; [campaign-plan.md](campaign-plan.md) §7.1), and the calls to the Tel Nof tower.
  `test_sim_baz_missions.gd`,
  `cargo test -p iaf-campaign`.
- **Compact JSON (2026-11-09, [plan.md](plan.md#rules-the-user-3-november-2026) rules):** every JSON file the
  sim writes is on one line ([data-formats.md](data-formats.md) §7).
- **The cockpit sound model (2026-11-09, Approvals A13):** from the cockpit the outside sounds (engine, airframe, weapons, the world) come through the canopy and
  the HGU-55/P's ear cups: a 166 Hz low-pass and a level per class; the radio, Betty and the tones are unchanged; the
  external views hear everything unmuffled. The gun comes through the structure (a 700 Hz low-pass) and sits 5 dB
  over the engine and the wind, as in a cockpit recording (it was 6 dB, unfiltered). The wind stops at its row's level from 450 kt ([sound.md](sound.md) §1.9). The original
  game keeps its buses. `test_mvp.gd`, the original's `test_sounds.gd`.
- **The core sounds against real references (2026-11-09, Approvals A12, branch `wt/iaf-2026-core-sound`):** the
  dry engine plays its idle recording at its own pitch at idle (it was 4.2 semitones up) and rises to 1.3 and 6 dB at
  military; the start plays a JFS whine (its partials measured on an F-16 start), the engine's pitch and level by its
  RPM, a light-off thump and the JFS winding down at the generators; the gun buzzes at 100 rounds a second (it was
  48); the wind follows the dynamic pressure; the canopy closes at its checklist step; the touchdown is an airplane
  tyre skid with a thump, not a bicycle squeal ([sound.md](sound.md) §1.3–§1.8). The original game keeps its rules.
  `test_mvp.gd`, the original's `test_sounds.gd`.
- **The ground as the original game's (2026-11-13, the user's order):** the sim renders the ground with the
  original game's values (one set of terrain shader globals in both projects; Sky Atmospheric, Colour grading
  Original): no gold tint, no detail gain, no Levant haze; the Judean hills' gold speckle is gone. Its 2 m photo is
  levelled per sheet as the original game's (no match to Sentinel-2), its 4 m and 8 m levels built from it, its grey
  hills warmed as that layer's: the ground reads as the original game's photo. A rebuild of the theatre's photo
  (setup's terrain step "will run", nothing to download). Pictures in [terrain.md](terrain.md) §15.
- **Steady taxi lines (2026-11-15, the user: "the yellow marks on taxi way show strange if even a bit far"):** the
  yellow taxiway centreline is one thin line from the cockpit at every distance, fading with it, from the air too;
  before, it broke into dashes and blobs and vanished along the view (the shared shader's line read from a 2 m
  distance field, [rendering.md](../../docs/rendering.md) §7). The original game's Detailed airbases get the same fix.
- **Signs and taxi routes to the runway's start (2026-11-15, awaiting the user's yes on the pictures; the user: "ab
  signs should lead to runway start only, not to the middle of the runway, it's confusing"):** a direction sign's board
  leads only to a runway's start (a way may cross a runway on its way there); a mid-field intersection keeps its
  holding sign with both ends, and no board leads there. The departure the briefing draws and the tower clears keeps
  to the taxiways to the start instead of back-taxiing on the runway (Ramon, Ramat David, Tel Nof), so it agrees with
  the signs. Since 2026-11-16 every sign a departure to any runway end passes names that end with the route's turn
  (Ramon's way to 25R read "25L" alone; now "25L 25R" on the shared parallel taxiway). A rebuild of the airbases step (nothing to download) ([airbases.md](airbases.md) §9,
  [data-formats.md](data-formats.md) §12).
- **The borders (2026-11-15, approved 2026-11-17: "A52 approved"; the user: "the change between israel and other
  country looks bad"):** Sentinel-2 beyond the photo's edge (Lebanon, Syria, Jordan, Egypt, Gaza) toned to the
  photo's colour and brightness along the border, fading out over 10 km, with the bases' colour map per 16 km block
  ([terrain.md](terrain.md) §4). A rebuild of the theatre's border units (setup's terrain step, then the scenery:
  nothing to download). Since 2026-11-25 ("tone7") Sentinel-2 at the photo's edge takes the photo's own colour there
  (a local match over 2 km) and the photo fades onto it over 200 m, at the border and at the sheets' fill inland (the
  user: "the shim between tiles can look better"). Open: Sentinel-2 stays softer (10 m) than the photo (2 m) beside it, and in the 200 m fade its own ground shows where it differs from the 2015 photo (a tan patch beside the road west of Ramon); on a theatre built before, the border units over 10 m tiles not kept on disk
  stay untoned (nothing is fetched for them).
- **Ramon filled (2026-11-19, approved by the user the same day):** 40 hardened shelters (12 with a parked
  Sufa), 10 hangars, 14 buildings, the tower, a sunshade, the fence and ramp vehicles beside the player's spot, placed
  from Sentinel-2 and OpenStreetMap; door lamps and obstruction lights at night ([base-furniture.md](base-furniture.md)).
  Our own simple shapes, no download; GPU +1 ms over the base on the Iris Xe; a rebuild of the terrain and airbases steps (nothing to download).
- **Hatzerim, Nevatim, Ramat David and Tel Nof filled (2026-11-19, the user's order "do it for all air bases"):** the
  same method and shapes as Ramon's: shelters, hangars, sunshades and buildings from OpenStreetMap, Sentinel-2 (the
  2015 photo at Nevatim) and roofs placed by eye; parked Sufas at Hatzerim, F-35Is at Nevatim, Baraks at Ramat David;
  door lamps and obstruction lights; GPU up to +1 ms on the Iris Xe ([base-furniture.md](base-furniture.md) §2.1, §6).
- **The bases' buildings with walls, windows, doors and roofs, parked F-15s (2026-12-28; the user approved the
  buildings the same day, the jets' paint on 2026-12-29):** barracks, offices, workshops, stores and hangars
  chosen from each footprint, drawn with the towns' walls and lit windows; Ra'ams parked at Hatzerim, Bazes at Tel
  Nof, every parked jet in its own paint ([base-furniture.md](base-furniture.md) §2.1, §5). The shelters lean with the
  ground, so their floors run from wall to wall.
  Needs a Rust build and the steps `sim-terrain`, `sim-airbases`,
  `sim-missions` and `sim-models` (nothing to download).
- **Shelters open at the back (2026-11-20, the user's order: "completely open in the back, not like now"):** every
  shelter's back is open, as wide and high as its door, with the same concrete lip ([base-furniture.md](base-furniture.md)
  §5). The shape is built in the game: no rebuild, nothing to download.
- **Shelters as hardened aircraft shelters (2026-12-03, the user's "Fix all" on the start-up short's open points;
  approved):** the shelter is a sand-coloured concrete arch, its back open across the whole arch, a
  headwall over the door with two concrete leaves slid open into their pockets under a track beam, as the IAF's shelters
  at Uvda; inside a ribbed steel liner, two rows of lamps and two lights that reach the floor, a sealed floor with a
  yellow lead-in line, a nose wheel stop bar and wing-tip lane lines, and ground equipment by the walls
  ([base-furniture.md](base-furniture.md) §5, §6). Built in the game: no rebuild, nothing to download.
- **Shelters buried, as the IAF's (2026-12-03, the user's "A150 approved, try to find israeli examples"; approved
  3 Dec, A156):** after the Israeli sources (the U.S. Army Corps of Engineers' history of Ramon and Uvda, photos
  from Uvda, Nevatim and the flight test centre): the arch is buried under earth behind a flat headwall over its full
  width, the liner stands on straight side walls and is dark, the lamps hang on cords, a red and white hatched
  band crosses the floor inside the door, and the back is a concrete wall with the exhaust's opening to one side ([base-furniture.md](base-furniture.md) §5, §6). Built in the game: no
  rebuild, nothing to download.
- **Start in a shelter (2026-11-19, the user's order of 17 Nov: "if there are shelters then start inside one"):** at Ramon,
  Nevatim, Ramat David, Tel Nof and (Sufas) Hatzerim the jets start cold inside shelters, nose to the door, four per unit (Ramon's Sufas in the loop-end
  shelters S2, S3, S1 and S5, the ground power unit and the extinguisher beside the leader's jet). Each parking spot has its own taxi route out of its door along the
  taxiways to the runway and back; the AI, the briefing map's taxi line, the tower's flow and the paved surface follow
  it ([airbases.md](airbases.md) §5). A base names its start shelters in `data/parking.json`. Nevatim's taxi
  is now about 3 km (from 0.3 km). Hatzerim's Sufas since a later change the same day, in S5, S6, S1 and S4 by 28L:
  the sign builder no longer puts a board on a shelter's concrete or an arrow that fits two ways
  ([airbases.md](airbases.md) §9). Hatzerim's Ra'am in S7, S13, S14 and S11, past the sunshade rows' lanes with the
  half span's room ([airbases.md](airbases.md) §5). A rebuild of the airbases and missions
  steps (nothing to download).
- **The airbases from the air (2026-11-14, built, awaiting the user's yes on the pictures):** the bases' Sentinel-2
  fill toned to the photo around (no tan block; one colour map per base from the medians of the ground around, an odd
  Survey sheet left out, Sentinel-2's brighter dry grass brought down to the earth tones around); the painted
  runways, taxiways and aprons out to 28 km, kept at their paved share far away, their asphalt darker so they read
  on that ground. A rebuild of the theatre's base units (setup's terrain step, then the scenery: nothing to
  download) ([terrain.md](terrain.md) §4, [airbases.md](airbases.md) §9). Open: the bases stay softer than the 2 m
  photo (10 m pixels).
  `test_sim_look.gd`, the original's `test_terrain.gd`.
- **Towns in the air photo's colours, the roads to the buildings' range (2026-11-13, look study A20):** each roof in
  its own colour from the air photo with solar heaters, the walls in the palette's colours chosen by the photo around
  each building, ribbon windows, a sun / shade step, grey city pavement (moot since the gold tint went), and every road drawn
  as dark asphalt to 5.5 km (was 1.5 km). Needs the scenery step again (no download) ([scenery.md](scenery.md) §7).
  Open: Scenery Detailed keeps its own near roofs; far shadows and contact shading (the grounding round).
- **The ground against a photo of Makhtesh Ramon (2026-11-11, Approvals A17, causes 1 and 2; dropped 2026-11-13,
  [terrain.md](terrain.md) §15.1):** a golden tint
  on the land at every hour, through Colour grading Natural (the albedo × `terrain_grade_tint` 0.86 / 0.78 / 0.43; the
  sea, inland water and the airbases' pavement keep their colour), and the photo's detail ×4.5 (it was ×2.5). The Ramon view's ground reads
  150 / 118 / 66 against the photo's 149 / 118 / 63 (it was 160 / 134 / 105); its spread 18.4 within the photo's 23.4.
  No GPU cost. Pictures and numbers in [terrain.md](terrain.md) §15.1. `test_sim_look.gd`, the original's
  `test_terrain.gd`.
- **[B4](plan.md#b4-ground-look-parity), the ground as good as the original game's (2026-11-09):** the pale,
  washed-out desert (sand 208 / 192 / 171) now reads tan with its relief (177 / 152 / 120): Colour grading Natural
  takes the photo toward a real ground's reflectance, with a little contrast and saturation after the tone mapper
  (docs/rendering.md §1.9). The close up's patches are back in tone only, the ground textures hold farther out by the
  photo's land cover, a macro tint breaks the photo's repeats, and the sim's setup fetches the ambientCG textures
  itself. Pictures beside the original game's in [terrain.md](terrain.md) §9.1. `test_sim_look.gd`, the original's
  `test_terrain.gd` (its picture unchanged with the rows off).
- **The afterburner sounds like an F-16's (2026-11-09, the Mac play test's finding 27):** measured against an F-16
  hush-house run and take-offs, the burner now rises over 1.5 s with a low thump at light-off, dies away over 1.3 s
  at the cut, sits 6 dB over the dry engine, and is a real RNLAF F-16's roar with no pulse and no pitch shift
  ([sound.md](sound.md) §1.2). The original game keeps its rule. `test_mvp.gd`, the original's `test_sounds.gd`.
- **[B3](plan.md#b3-scenery-roads-and-inland-water), the sea and the shore's ground (2026-11-08):** the sea is one
  surface: Sentinel-2's from the beach out, with no Survey photo (its white no-data patch, its lighter blocks) beyond
  the coastline, and the open sea's fill in the composite's own tone, so its edge no longer shows as steps
  ([terrain.md](terrain.md) §3, §12). Near the camera the ground keeps the close up's grain and relief without its
  colour patches, which had speckled the pale desert orange ([terrain.md](terrain.md) §13). Pictures before and after
  in [scenery.md](scenery.md) §7. `sim_terrain::tests::the_shore_follows_the_coastline`.
- **[B2b](plan.md#b2-the-airbases) / [B3](plan.md#b3-scenery-roads-and-inland-water), the bases' ground and the shore (2026-11-08):** the taxiways and aprons
  are paved for the flight model (no rough-ground crash taxiing out), taxiway signs at the holding points and
  junctions ([airbases.md](airbases.md) §9), the sea follows OpenStreetMap's coastline in the photo and the surface
  flags ([terrain.md](terrain.md) §12), the airbases step downloads the extracts its water needs, and the wizard has
  an optional scenery step ([setup.md](setup.md) §3).
- **The gun (2026-11-08, the Mac play test):** the rounds are the unit record's (Sufa and Barak 511, F-35I 180) and
  run out; our own muzzle flash and tracers; every flight starts with the master arm safe, Shift+A arms
  ([weapons.md](weapons.md)). `test_sim_gun.gd`.
- **The Mac play test's findings (2026-11-08, [plan.md](plan.md#f-the-probe) F):** the mission card (removed 2026-11-13), the radio lines
  in the sim's band wholly in the game's language; the pause menu centred at any size in Hebrew;
  Preferences without an aid or realism row and the aids off; Home on every start;
  clickable breadcrumbs ([front-end.md](front-end.md) §1, §8). `test_flight_ui.gd`, `test_front_end.gd`.
- **Keys and Joystick (P1, 2026-11-08, the Mac run's "keys / joystick mapping"):** Settings → Devices opens a
  Keys screen (every command the sim has, by group; click and press to rebind, Cmd on macOS, conflicts with Swap /
  Use it here, Default, Reset all) and a Joystick screen (the devices, each axis' role with a live bar, Invert and a
  dead zone, the buttons and hat bound by pressing them, Reset all), in English and Hebrew. The keys and
  buttons are `Settings.key_bindings`, the store reborn uses too (2026-11-14; an older `devices.json`'s move there once);
  the axes are in `user://devices.json`, read and written by Rust (`IafDevices`). The Thrustmaster Hotas X has its own default map (`modern-iaf/data/devices/`), and a joystick connecting no
  longer asks for the install's `menu/joy` ([front-end.md](front-end.md) §9). On macOS the keys start from the
  laptop map, no numpad: the rudder on Z / X, the snap views on Alt + 1–9 (§9.1). `test_devices.gd`, the M0 probe
  with a fake joystick.
- **The Mac findings batch, devices and front end (P1, 2026-11-11, [front-end.md](front-end.md) §1, §2, §9):** the
  Joystick screen's bars show each role as the flight reads it (`Joystick.role_value`, one sense for the poller and the
  bars): the throttle forward is a full bar, checked against the 1998 game's events axis by axis (`test_devices.gd`);
  the afterburner detent on Settings → Devices (reborn's Detent = MIL rule, `Joystick.detent_choice`); the hat is
  reborn's POV again (the sim's own four hat buttons dropped the diagonals), its eight directions the snap views; the Keys and Joystick side lists follow the scroll and both
  screens have Back; one head-look key set (the snap views; F2 rear view and the Shift free look are empty slots);
  on macOS the keys say ⌘ and Option; Home has Guides and Training has Missions and campaign, both greyed with
  "Coming in a later version"; Pick a plane picks on a click (no Next, no card picked on entry, the arrows move the
  focus, Enter picks).
- **Devices: a second device's buttons, twin devices (2026-11-25, the gaps list's row 16, [front-end.md](front-end.md)
  §9.2):** a throttle's or pedals' button binds on the Joystick screen by pressing it and works in flight, shown with
  the device's name ("Pedals · Button 3"); two devices with the same name are told apart by the order they were plugged
  in (the second is "<name> #2" and keeps it while the first is out). A device with no SDL mapping gets ours, its
  buttons 12 and up off the hat's indices (`test_joy_hotplug.gd`: a fake one's button 12 raises the gear).
  `test_devices.gd` `second`, `test_joy_hotplug.gd`, the `devices` unit tests.
- **The scenery inside its GPU budget (2026-11-25, the gaps list's row 17, [scenery.md](scenery.md) §6):** on the Iris
  Xe 500 m over Tel Aviv the buildings and trees take 5.6 % of the GPU time (14.8 % before), over Beersheba
  6.9 % (13.0 %); the budget is 7 %. The buildings lit per vertex, their shadows from a copy with no material,
  their far parapets and windows' work left out; Far towns Light (the sim's default) ends the trees at 1.2 km.
  A flash, a landing light or an apron's floodlight lights the buildings within 300 m of it per pixel, so its pool
  on a wall shows as before.
- **Devices: a second device and hot-plug (2026-11-25, the gaps list's row 16, [front-end.md](front-end.md) §9.2):** a
  role's axis may sit on a second device (a throttle, rudder pedals), stored by the device's name; the Joystick screen
  lists every device's axes; a device plugged in mid-flight works from the next frame, one pulled out centres its stick
  and rudder axes and gives their keys back. The hat's diagonals were already one look direction (reborn's POV since
  2026-11-11). `test_devices.gd` `second`, `test_joy_hotplug.gd`, the `devices` unit tests.
- **The play test's polish (2026-11-09):** the Preferences back to the side layout (the sections listed, the picked
  one beside them, no line under an option); a Sound slider plays a sample of its class; Devices → Joystick greyed
  until a stick is plugged in; the Pilot screen (name, nickname shown on every screen, a 3:4 ID photo; records schema
  version 2); the loading bar follows the flight's real loading steps, named under it; the throttle up from OFF is the
  start-up's idle step (Ctrl+I gone); no drag-chute warning per flight ([front-end.md](front-end.md) §1, §4, §7, §9.2;
  [training.md](training.md) §7.1). `test_front_end.gd`, `test_devices.gd`, `test_mvp.gd`, the pilot_log unit tests.
- **The Pilot screen's findings (2026-11-10):** the nickname field editable (a hint in place of the name); Save and
  Back (a discard prompt); the picture opens the file picker; Reset the log after a warning and a second confirm;
  several pilots (a list, New pilot, the active one in `settings.cfg`); the first start makes the profile before Home;
  the logbook per plane on the Pilot screen, Home with the name and nickname only (records schema version 3, the
  sortie's plane) ([front-end.md](front-end.md) §1, §3; [storage.md](storage.md) §5). `test_front_end.gd`, the
  pilot_log unit tests.
- **Home's pilot block and Delete profile (2026-11-10):** Home's nickname, name and picture are one button to the
  Pilot screen; the Pilot screen keeps only the fields' labels and hints; Delete profile removes the pilot, its log
  and its picture after two confirms ([front-end.md](front-end.md) §1, §3). `test_front_end.gd`, the pilot_log unit
  tests.
- **The engine shutdown (2026-11-11):** Throttle OFF (Shift+1) cuts the fuel: the RPM winds down over about a minute,
  the generators drop at 52 % with the displays, the HUD and the avionics, the FTIT falls, the engine loop pitches
  down and fades; the recording's `checklist` step `cutoff` with fault `shutdown` / `no_start` fails a training
  mission; the JFS below 20 % and the throttle up from OFF restart it ([training.md](training.md) §7.2). `test_mvp.gd`
  (shutdown), the start.rs and training.rs unit tests. In the air (2026-11-25, [training.md](training.md) §7.2): the
  engine windmills (20 % at 250 kt), the throttle up from OFF relights it from 12 %, the JFS below 20,000 ft and
  400 kt; the F-16's EPU keeps the displays up while it runs, the F-35I's IPP for good.
- **The HUD's light (2026-11-09, Approvals A10):** the F-16s' HUD in the P43 green, drawn over the scene, bright by day
  and dimmed to a night floor as the sun sets, with a faint halo, the original's thin pen and the combiner glass
  untinted (2026-11-13; a quarter of 14 % before); the 3D cockpit's SYM wheel sets the day level (hover, wheel, drag; kept in the settings file) and Shift + H steps
  it, on the general clickable-control layer `cockpit3d_controls.gd` ([cockpit.md](cockpit.md) §5.1). The F-35I's HMD
  BRT knob turns the same level, its MFD BRT knob the displays' brightness (kept in the settings file too); the F-35I's
  helmet display lights as the HUD does, in P43 at that level. `test_hud.gd`, `test_mvp.gd` `_knob`. The F-16s' DAY / AUTO BRT / NIGHT switch on the right console (2026-11-11):
  clicked or scrolled, DAY keeps the day level at night, NIGHT the night floor by day, AUTO follows the sun; kept in
  the settings file (`test_mvp.gd` `_hud_mode`).
- **The HUD on a 2× display (2026-11-11, the Mac play test):** the HUD keeps its angular size, stroke and text crispness
  at every display scale: the pen's least width and the texts' raster size are physical pixels
  ([real-hud.md](../../docs/real-hud.md#modern-iafs-hud-light) "Display scale"; the rule holds in both games). The
  stroke is the original game's thin pen (0.87 mrad), the halo 0.73 mrad outside it and at least one pixel (an angle
  since 2026-11-13: one pixel at every size before), and the HUD is drawn over the scene instead of
  added (no white core over the sky), so it reads as crisp as the original game's Real HUD. The Mac's pictures matched Linux at scale 1: its "closer view" and
  "twice the size" came from an enlarged crop, and the glass is untinted. The side edge strips beside the
  HUD are removed (2026-11-12). The AoA indexer and AR / NWS bodies beside the posts' feet take the glareshield's
  paint (they drew flat black) and stand 2.5 cm outboard of them, clear of the posts as in the F-16C photo
  (2026-11-13). Their lamps are seen whole from the eye (their hoods aim at it), glow bright enough to read by day and stay
  dark when off (2026-11-16,
  [cockpit.md](../../docs/cockpit.md) "3D cockpit" lamps). The Sufa's combiner is the F-16I's: a flat rectangular plate, green tinted, leaning
  aft 42° between two straight thin side plates (2026-11-18, waiting on the user's approval).
  A 1× monitor beside a Retina screen (the user's Dell): Godot renders it at twice its pixels and the system halves the
  picture. The 14 Nov switch to the monitor's own pixels (hiDPI off) was reverted on 15 Nov at the user's word: with
  Upscaling Quality the cockpit came out soft there. Open again: the HUD's thin stroke on that monitor, two half-lit
  pixels (real-hud.md "A 1× monitor beside a Retina screen").
- **The start-up lesson's lines and waits (2026-11-17, the user: "it needs 2 clicks. the checklist isn't clear
  enough", "I also see align on the hud but no idea how to do that", "it takes to long after finishing the startup to
  get the mission accomplished screen"):** each line says the position and the clicks, the waits say WAIT, the
  notebook and the ring say what the current step still misses, the INS step goes on to NAV after the alignment, the
  alignment's 90 s wait is the INS step with a countdown (it was a silent wait after the last step) and the pass comes
  within a second of NAV, and the take-off lessons ring the start-up's
  switches ([training.md](training.md) §7.1). The radio menu marks no call ("(next)" removed). `test_lesson_steps.gd`.
- **One click sound a click (2026-11-17, the user: "the clicks on the panel are happens twice for every click I
  think"):** an ICP key's click sounded three times and entered once; every control now sounds once a click
  ([cockpit.md](cockpit.md) §5.2). `test_one_click.gd`.
- **The pilot's body off the switches (2026-11-17, the user: "I am unable to click the main power on the second
  traininig"):** Alt + H hides the body while held, Alt + G for the flight; the first lesson hides it while it covers
  the ringed switch; the body never took the click ([cockpit.md](cockpit.md) §5.3). `test_lesson_clicks.gd`.
- **No white cockpit flashes with Upscaling (2026-11-17, the user: "the cockpit goes white, brighter for a sec when
  it jumps for a sec when starting the first training", "also moving the view doing white flashs"):** the sharp
  layer's exposure grey is solid geometry that holds still, so the Mac's temporal upscaler keeps it whole; the cockpit
  is sharp with Upscaling again (2026-11-18, [cockpit.md](cockpit.md) §6.3). `_cockpit_flash_shot.gd` (real render).
- **One lean control and the full MFD view (2026-11-18, the user: "Ok hud is more important. So have a lean button +
  full MFD view", "Why need lean in arrows and also in other keys?"; approved):** Shift + arrows / Page Up / Page Down
  held lean the head (6 cm aside, 10 cm forward and on to 30 cm, the F-35I 2 cm) and the release brings it back
  (records 126–131, command 204); Shift + , / . show the left / right MFD close up with every push button on the
  screen, the F-35I's panoramic display from either key, and the same key or Esc goes back (records 198 / 199,
  command 207). From the seat the F-16s' two top inboard buttons of each MFD and the right MFD's GAIN rocker stay
  behind the ICP's corners, as in the real jet; the lean and the full view show and click them
  ([cockpit.md](cockpit.md) §2, "The MFDs from the seat"). `test_mfd_buttons_seen.gd`, `test_cockpit_view.gd`.
  The views moved from Shift + N / M to Shift + , / . the same day:
  Shift + N is the night-vision goggles' key (`terrain_view.gd` `_own_key`), and the manuals' build now stops when a
  key `_own_key` reads has no row in `modern-iaf/manuals/own_keys.json`. The goggles got their own record on
  2026-11-19 (record 255, command 303; the F-16s' goggles entry above).
- **Zoom toward the pointer and the lean (2026-11-15, the user's Mac play: "can't zoom in to see things under the
  throttle"):** the wheel zooms the 3D cockpit toward the point under the pointer; Shift + arrows / Page Up / Page Down
  lean the head (records 126–131, command 204; held since 2026-11-18, the entry above) short of the cockpit's surfaces,
  the pilot's body hidden while leaning, so the ELEC panel under the left glove, the consoles and the lower pedestal
  show close up; a switch under the pointer leaves the wheel to the zoom ([cockpit.md](cockpit.md) §2).
  `test_cockpit_view.gd`.
- **The start-up lesson's guidance on every step (2026-11-15, the user: "it never shows the avionics panel to turn it
  on"):** the F-16s' avionics step outlines the AVIONIC POWER switches still off (it showed none); `test_mvp.gd`
  checks on every start-up step of the Sufa, the Barak and the F-35I that the guidance names the step's control, that
  it is outlined on the screen once the head is on it, and that it moves on only as switches are done
  ([training.md](training.md) §11).
- **The NOZ POS needle glides (2026-11-16, the user: "in the right, you have 4 gauges. the second move by the
  throttle, but jump"):** the right eyebrow's second gauge is NOZ POS; each AB stage jumped it 50 % in one frame. The
  nozzle now follows with a 0.8 s lag (`iaf_flight::instruments::NozzleLag`); OIL, RPM and FTIT were already smooth
  (measured per frame). The F-35I has no round engine gauges (its engine page is on the panoramic display).
- **Click areas and the training outline by shape (2026-11-15, the user's Mac play):** a 3D cockpit control's hit area
  is its mesh's own surface (the nearest along the pointer's ray: never bigger than the part, never a neighbour's);
  the training highlight outlines the switch's own shape and the RPM dial as the ellipse it
  shows (it had circled the NOZ POS gauge). Every control of the three jets checked at 1,280 x 720 and 2,560 x 1,440
  (`_click_areas_shot.gd`; [cockpit.md](cockpit.md) §5.1, [training.md](training.md) §11). `test_switches_click.gd`.
- **The start-up switches (2026-11-09):** the F-16s' start-up checklist by the mouse in the 3D cockpit: MAIN PWR, the
  JFS switch, the throttle, the AVIONIC POWER switches, the INS knob (their own nodes of `f16.glb`, each turning to its
  on position), each sending its key's command (the canopy its switch and lock lever since 2026-11-18); the card names each switch
  and its
  place ([cockpit.md](cockpit.md) §5.2). The F-35I's the same on its own panels: BATT, IPP, ENG (or START, or the
  throttle) and CANOPY, new nodes of `f35i.glb` at inferred places. `test_mvp.gd` (the Sufa's and the F-35I's
  start-up by clicks). The JFS switch springs back to OFF once the engine sustains itself, and the F-35I's ENG switch
  sits under its red guard, a first click lifting it ([cockpit.md](cockpit.md) §5.2). Open: the INS knob mostly hidden
  by the right sill from the eye.
- **AVIONIC POWER switches one by one, the AoA at rest on the ground (2026-11-11, from the user's Mac):** a click
  throws one AVIONIC POWER switch with its click; the four on take the step; MFD powers the MFDs, UFC the DED
  ([cockpit.md](cockpit.md) §5.2). The AoA gauge, indexer and HUD rest at 0° below 60 kt and follow the flow above it
  through a 0.25 s lag (§5.4). `test_mvp.gd`. FCR and RDR ALT: FlightGear's console has both as own parts; clickable since
  2026-11-13.
- **Town labels: dropped from the sim (2026-11-11, the Mac play test):** the sim draws no town names over the view and
  Settings has no "Town labels" row; the sim's profile fixes the switch off. The 1998 game keeps its own (Extras →
  "Town labels", [../../docs/scenery.md](../../docs/scenery.md) §3.5). [scenery.md](scenery.md) §7. `test_sim_look.gd`,
  `test_front_end.gd`.
- **The moon, the stars and dark nights (2026-11-25, the user: "night should be much darker [...] real dark based on
  the moon phase based on date"; [terrain.md](terrain.md) §17.1):** the moon at its real place and phase for the
  flight's date, hour and place (a mission without a date: today's), drawn lit on its sun side; the night's light in
  lux from the twilight, the moon and the stars drives the ambient and the moon's light (no moon shadows: +3 ms,
  dropped), the Volumetric clouds' night light and the goggles' grain. A moonless night is near black; a full moon a dim
  grey. The stars are the Yale Bright Star Catalogue's 5,080 (public domain, credited) at their real places. The
  1998 game keeps its fixed moon and random stars. `test_night_moon.gd`.
- **Wall shading and long shadows (2026-11-09, the look study's proposal 5):** the buildings' walls away from the sun
  take less sky light, and Settings → Graphics "Long shadows" (on by default) draws the sun's shadows to 2.5 km with
  the near buildings casting them; +0.5 ms on the Iris Xe ([scenery.md](scenery.md) §7). `test_scenery.gd`. Open: at
  the Shoham pose the change is small (the sun behind the camera), so the reference's shaded street sides are still
  apart.
- **The jet's shadow sharp (2026-11-25, the 19–20 Nov look pass's "jet shadow pixelated"):** past 40 m from the
  camera a jet's shadow fell in the sun's second shadow cascade (15 cm a texel with Long shadows) and showed blocky.
  The outside views now fit the first cascade to the followed jet and its shadow on the ground, so from 60 m and at a
  low pass it is about twice as fine; no measurable GPU cost on the Iris Xe
  ([../../docs/rendering.md](../../docs/rendering.md) §3.1 "The first split"). Within 40 m the shadow keeps its 3 cm
  texels: finer needs the 8192 atlas, +1.7 ms on the Iris Xe, over the budget. `_jet_shadow_shot.gd`.
- **The cockpit holds still (2026-11-09, the Mac play test's finding 25):** far from the flight's start the whole
  cockpit jumped against the eye (32-bit floats: 3.1 mm steps 30 km out, 4.4 mm at 60 km). The sim draws the cockpit
  in its own world about the origin and lays it over the flight's view ([cockpit.md](cockpit.md) §6.2): it no longer
  moves against the eye at any distance; about +4 to +5 ms GPU a frame on the Iris Xe. `test_sim_look.gd`.
- **The world holds still far from the start (2026-11-25):** the floating origin keeps what is drawn near the camera
  within 4 km of Godot's origin (the jets near the camera, the effects, the outside views), so 300 km from the start
  nothing rounds to centimetres; the sim's positions, hits and the picture are as before
  ([../../docs/rendering.md](../../docs/rendering.md) §11, `test_floating_origin.gd`).
- **The ILS glide path is 3° (2026-11-28):** every base's ILS centres on a 3° glide path (iaf.ibx `GlidePath`,
  [data-formats.md](data-formats.md) §12): the HUD's ILS lines, the ADI's bars and lesson 3.3's glide slope grade; the
  1998 game keeps its 5°. Lesson 3.3's second fix is 10 NM out at 3,000 ft, under the glide path.
- **The ILS bars glide (2026-11-09, the Mac play test's finding 24):** the HUD's ILS lines sit at the exact
  deviation instead of the original's whole-pixel steps, which jumped about 5.5 screen pixels at a time on the 3D
  HUD glass ([real-hud.md](../../docs/real-hud.md#what-ours-draws-status)). `test_mvp.gd` checks all three jets.
- **The F-16s' loadout (2026-11-08, the Mac play test):** the Sufa and the Barak fly with an AIM-9M on the wingtip
  rails and on stations 2 / 8 and 3 / 7 and a 370 US gal tank on each inboard pylon, so the look back shows the stores
  instead of a bare rail and pylons ([data-formats.md](data-formats.md) §3). The Python and AIM-120 records and the tank's drag are in the weapon
  records (`python-5.json`, `aim-120.json`, `tank-370.json`).
- **The sim's own look (2026-11-08, the Mac run):** the look switches whose 1998 value draws art the sim does not
  have are fixed to ours in `PROFILE`: Detailed airbases (the runways, taxiways and aprons were missing), the
  atmospheric sky, water, night lights, effects, the conformal ladder; the CC0 ground and model textures when setup
  downloaded them ([airbases.md](airbases.md) §9). `test_sim_look.gd`.
- **[E2](plan.md#e2-the-front-end), the front end (2026-11-08):** `./start-modern-iaf` opens Home; Pick a plane, Training, Pick a mission, Fly,
  the flight, its debrief sheet, the Pilot log, Preferences and Attributions, in English and Hebrew (mirrored), in the
  round-3 look ([front-end.md](front-end.md)). Esc over a flight opens the pause menu. `test_front_end.gd`.
- **The mission briefing, map first (2026-11-14, the approved mock r3_briefing; finish list F2):** the map fills the
  screen and opens on the base and the route, the pins numbered as the text's paragraphs; since 2026-11-15 the text card says what
  you will learn and how to fly it in prose, the keys as bound, scrolled by the wheel, the keys and the gamepad (every
  mission's texts in English and Hebrew, mission data `briefing`); the mission card holds the missions as tabs with
  their pass chips, the facts, the objectives, the Arming summary with Edit, Back, Arming (key A) and Fly; the
  map's chips turn the taxi route, the labels and the photo off and zoom. Until 2026-11-25 the whole map showed
  rectangles of other tones: the Survey of Israel sheets' own levels. Since then the sheets are toned to each other
  ([terrain.md](terrain.md) §4). From 2026-11-09: one zoomable map (the theatre's
  ground colour, roads, towns, the route, the whole airbase); from 2026-11-15 it zooms and scrolls over the whole theatre,
  its ground tiles, roads and towns loaded for the view (finish list C); Edit on the Arming summary opens the Loadout screen (until 2026-11-14 an Arming page with
  each jet's front view); the subtitles name the tail number and squadron, no wing; the missions' titles are their kinds ([front-end.md](front-end.md) §10, `IafBriefing`). `test_front_end.gd`, `cargo test -p iaf-tools --lib briefing`.
- **The briefing's switch pictures (2026-11-11, awaiting the user's approval):** a start-up's paragraph in the
  briefing's text shows its switch cut from the jet's 3D cockpit with a ring round it and the state to wait for
  (`modern-iaf/data/switches`, `modern-iaf/tests/_switch_crops.gd`; [front-end.md](front-end.md) §10). `test_front_end.gd`.
- **The loadout editor (2026-11-10, awaiting the user's approval; on the Loadout screen since 2026-11-14):** a store
  drags from the stores onto a station, between stations and back; each station takes only what the unit record's `allowed` lists
  (re-sourced per jet, data-formats.md §3; each store its own record with its weight and size), racks (a TER of three
  Mk 82, two GBU-38, four GBU-39) with a "×n" badge that cycles the count, the stores without a model greyed, an
  amber imbalance warning past the F-16's asymmetric moment limit, a refused drop shakes its station; an edit changes
  its own station, and the mirror station too with Mirror on (until 2026-11-15 a drop filled both unless Shift was
  held); the keyboard path (Enter on a station, Enter on a store); the fuel
  and the take-off weight follow, over the maximum it reads red and Fly is off; the loadout is the pilot's per jet in
  the records database and flies with the mission (mass, drag, tanks' fuel, the stores' models), Reset brings back
  the record's ([front-end.md](front-end.md) §10). Since 2026-11-11 the racks' weight rides in flight too (the
  BRU-57/A's 120.2 kg sourced), and since 2026-11-14 every store's and rack's drag index (inferred from its size, none in the F-35I's bays; [flight-model.md](flight-model.md) §9.18), the bombs, guided bombs and tanks hang by their lugs under the
  F-16's pylons (since 2026-11-25 the lugs' tops on the pylons' bottoms at their middles, every store parallel to its
  sloped wing pylon or rail, no gap; [data-formats.md](data-formats.md) §3), and the Python 5 and SPICE 2000 fly as `modern_weapons.gd` records with their public figures. The
  Delilah is dropped for now (the user, 2026-11-14): no store list offers or carries it, as it needs a powered
  cruise-missile flight class the engine does not have; its record stays. Since 2026-11-20 the 600 US gal tank has its
  model (the user: "It should be high in priority"): FlightGear's tank at IMI's 238.5 in by 32.6 in, painted as the
  370, on 4 / 6 under the inboard pylons, and the Loadout screen offers it. Since 2026-11-20 too, the 300 US gal
  centreline tank (the user: "Do the center tank, and in gray, yes"): the real jet's station 5, the engine's 14th
  station (pylon K; the records' 11, shown as 5), on the Sufa (a Commons photo of a Sufa with it) and the Barak,
  FlightGear's tank at its own size under the model's centreline pylon, 0.086 m above the ground with the gear down,
  its fuel on the FUEL QTY gauge at EXT CTR and burnt before the wing tanks';
  and the three tanks (370, 600, 300) are painted the IAF tanks' medium grey, matched to Commons photos of F-16Is and
  F-16Ds (they were the livery's near-white underside) ([weapons.md](weapons.md) §7.3). Open: a Sufa / Barak station
  chart; the 300 gal tank's size (no published figure found; FlightGear's kept).
- **Inventory counts:** no public source gives the IAF's store counts; the records list none, so the inventory is
  unlimited. `cargo test -p iaf-tools --lib loadout`, `test_front_end.gd`,
  `test_mvp.gd --only loadout`.
- **The records in SQLite (2026-11-09):** the sorties and their debrief records are in `user://modern-iaf.sqlite`
  (`iaf_tools::pilot_log`, `IafPilotLog`, a schema version and migrations); its first open imports the JSON records
  from before it once and leaves them in place; Home, Training, the Debrief and the Pilot log read it
  ([storage.md](storage.md) §5). `cargo test -p iaf-tools --lib pilot_log`, `test_front_end.gd`, `test_mvp.gd`.
- **[A4](plan.md#a4-the-gate), the gates on the original's converted data and install (2026-11-08):** every path under
  `assets/converted` a shared script reads goes through `Settings.converted()`, every path under the install through
  `Settings.install()`; the sim refuses everything but its own converted data and the M0 probe fails on any refusal
  (0 today). The sim's own loading screen in English and Hebrew ([front-end.md](front-end.md) §7).
  The flight shows no message texts until the sim's own messages. The effects draw the sim's own sprites since
  2026-11-14 (`iaf-sim own`, [weapons.md](weapons.md) §2; before: a soft dot, the afterburner a white shaft): flares as bright
  points with thin smoke trails. Since 2026-11-16 a flare sinks away under the jet and burns 4 s, chaff stops in the
  air behind it, so both show from a chase view behind the jet too (weapons.md §2); the F-35I's dispensers sit on its
  lower aft fuselage. Since 2026-11-25 a bomb's hit on land is the sim's own: flash, fireball, thrown earth, a dust
  skirt and a broad brown-grey column ([weapons.md](weapons.md) §2 "Bomb hits"; widened and greyed 2026-11-25 after the
  user's review: it was small, narrow and bluish against the photograph). Since 2026-12-02 (the user: "Redraw game
  effects") the weapon effects are drawn anew ([weapons.md](weapons.md) §2): tracers as streaks along the rounds'
  way, a fixed width on screen (the AI's and the anti-aircraft guns' rounds too); missile smoke laid by the way flown,
  one plume when seen down its length, shaded and breaking up with age; fireballs sized to what burns, with fire
  tongues, dark smoke, sparks and fragments; flares falling in arcs with smoke trails and a white-hot light. Pictures
  wait on the Approvals page. The tracers have no art file: `iaf-sim own` draws none.
- **[A3](plan.md#a3-the-setup-wizard), the setup wizard (2026-11-03):** `./modern-iaf-setup` opens the wizard; it builds the terrain,
  the airbases, the units and weapons, the sounds and voices and the training missions as a step graph with stamps (a
  second run is all up to date), in English and Hebrew ([setup.md](setup.md)). Its look is Godot's default theme until
  the user's next round. Since 2026-11-09 Done's **Start the game** opens the front end in the same process
  (Close quits), and Install shows "this step" in the running row and "all steps" from the durations measured on
  earlier runs, or the step count before any run ([setup.md](setup.md) "Time left").
  Since 2026-11-12 every optional step (Buildings, trees and roads; Ground and model textures) has an Include tick
  with its download and disk sizes: a left-out step is neither downloaded nor built, the choice is remembered, and
  unticking a built one offers to remove its data. Each step has its own Run again tick, and a skipped or failed step
  shows its reason (in Hebrew too) with Retry ([setup.md](setup.md) §3). Since 2026-11-13 a required step has no tick
  at all (an older choice file that left one out is ignored for it), and a long "about … left" wraps inside the
  state column instead of pushing the row aside. Since 2026-11-25 the terrain row's "Nothing to download" and the
  update check's terrain download read the airbases' layouts in the checkout, whatever Godot's working folder.
  Setup always builds the Survey of Israel 2 m photo over all of Israel, with Sentinel-2 beyond (2026-11-26, the
  user: "No choice at all"): the Imagery page states it with its sizes, the data.gov.il pass guidance and "Copy a
  sheet's link"; setup downloads the missing sheets first (step `mapi2015-fetch`); sheets already on disk are not
  downloaded again ([setup.md](setup.md) §2).
- **[B3](plan.md#b3-scenery-roads-and-inland-water), scenery and inland water (2026-11-03):** `iaf-sim scenery` builds the original's buildings, trees, road
  layer and city lights in the sim's UTM theatre from the shared open-data cache ([scenery.md](scenery.md)); the sim
  shows them over its own ground when Scenery is on (Settings → Graphics → "Buildings and trees": Off / On /
  Detailed, On by default, greyed without the step, 2026-11-08); `iaf-sim airbases` flags the Dead Sea, the Sea of
  Galilee, the evaporation pans and the reservoirs as inland water ([terrain.md](terrain.md) §11). Since 2026-11-12
  the sim draws its own road layer (Roads Detailed on by default when the step made it; the probe asked for the
  original game's path before, [scenery.md](scenery.md)). On Masada and the other
  ancient sites the walls of the excavations are no houses ([scenery.md](scenery.md) §4).
- **[E3b](plan.md#e3-the-training-missions), the training missions in the game (2026-11-03):** `./start-modern-iaf -- --mission 2011` (… 2032) flies a start-up or
  take-off mission without the front end: parked cold, the start command (Ctrl+E) runs the jet's start sequence on
  the 6-DoF, the screens and the HUD come alive at the real moments; the radio menu (Ctrl+T) asks the base's
  tower for start-up, taxi, line-up and take-off, since 2026-11-13 listing every ground call on the ground (the next one
  marked) and landing in the air, line-up its own call, a call out of order answered "negative, hold position, request
  … first", each subtitle shown as its voice starts; the pilot's own voice makes the call through the helmet chain, then the English TTS tower answers (since 2026-11-12, item A21, [sound.md](sound.md) §5.2); at the end the flight is scored, the
  sortie and its debrief record stored in the records database ([training.md](training.md) §7–§10).
  `modern-iaf/tests/test_mvp.gd` flies both missions for the Sufa, the Barak and the F-35I to a Pass. Since 2026-11-08
  a crash, any damage or the wheels off the pavement fail a mission at once with that reason first; a pass is kept
  and the flight goes on until the player ends it (since 2026-11-13); the debrief sheet shows only the mission's goals
  ([training.md](training.md) §3.0, §4). A pass pauses the flight under "Mission accomplished" with Continue the flight and
  Debrief (since 2026-11-15); a fail ends the flight 5 s later into the debrief (no banner since 2026-11-25); an ejection ends the sortie: silent, outside view, Fail "ejected" (§9). Since 2026-11-13 (the
  user: "missions should fail if I start without tower permissions") a take-off mission fails at once on a phase
  without the tower's clearance (the engine start, leaving the spot, entering the runway, the roll), the tower saying
  so (the start-up missions since 2026-11-15 too: the engine start and leaving the spot, after the start-up call as
  their first step); lined up on another runway end the tower names it and the roll there fails; airborne, the goal still missing
  is in the debrief (the live "To complete" line went on 2026-11-25: only radio over the flight, [front-end.md](front-end.md) §8) ([training.md](training.md) §3.3, §9). The start-up
  mission is the real start by keys: the F-16's six-step checklist and the F-35I's battery, IPP, engine, canopy, on
  a card in both languages; a step out of order has its consequence (a hot start, no power) and fails (§7.1).
- **[B2b](plan.md#b2-the-airbases), the airbases in the game (2026-11-03):** `iaf-sim airbases` compiles Ramon, Ramat David, Hatzerim and
  Nevatim into the theatre: `airbases.json` and paved masks (Detailed airbases), an own `iaf.ibx` and
  `terraintype.dat` ([airbases.md](airbases.md) §9); the missions start on the bases' parking spots; the M0 probe
  parks each jet on its spot, on the ground, at a base the flight model finds.
- **[B1](plan.md#b1-the-terrain), the terrain (2026-11-03):** `iaf-sim terrain` builds the sim's theatre `converted/terrain/israel/` from open
  data (GLO-30, Sentinel-2, the Survey of Israel), UTM 36N at 1:1 ([terrain.md](terrain.md)); the sim streams it
  (`theatre_dir()`); the M0 probe flies 5 s over it and checks the heights.
  Every download is shared with the original game in `assets/source/` (the WorldCover tiles in
  `source/imagery/sentinel2/`, also read by `iaf-imagery sentinel2`; the DEM in `source/dem/`): a complete cache
  builds with no network; the heights and the colour build at the same time ([terrain.md](terrain.md) §1.1, §4).
  Since 2026-11-09 the setup downloads only the 14 WorldCover tiles under the 8 m nodes (8.28 GB, before 21 tiles,
  10.62 GB) and reads the other 7 at 20 m over the network (offline, the build stops and says so); the DEM fetch is the shared `imagery_run::fetch_dem`
  (resumes a `.part`); the ground textures' files go on from where a cut try stopped, in the same run too; every download logs its MB every 15 s ([terrain.md](terrain.md) §1, §2, §4).
  The Survey sheets' white fill shows Sentinel-2 instead, also where it lies far from the sheets' no-data (since
  2026-11-25: no grey-white blocks west of Ramon; [terrain.md](terrain.md) §4).
  Water the Survey photo covers only in part (the Dead Sea, the evaporation pans at the border) is Sentinel-2's
  whole: from the air the lake is one colour, with no dark stepped block of the photo (since 2026-12-06, "sheets3";
  [terrain.md](terrain.md) §4). The Kinneret, wholly in the photo, keeps the photo.
  Since 2026-11-25 ("sheets2") the Survey sheets are toned to each other: one gain per sheet and band, from a
  least-squares fit of the steps in brightness along their borders, and a seam at each border that takes the step
  the gains leave back over 2 km. Each pixel takes its own sheet's correction, so a sheet much darker in the photo
  than its neighbour (HSV_S at Eilat beside BOR) meets it within 4 %. From the air the sheets meet without rectangles of
  other tones 10 to 25 km wide, also south-west of Ramon. The terrain step redoes
  the theatre's 8 m and 2 m nodes, about 1 h 40. It downloads nothing while the cache holds every 10 m tile
  under them whole ([terrain.md](terrain.md) §4).
- **The jets' limits have consequences (2026-11-19):** on the 6-DoF an over-g or an overspeed is counted, past 1.15 ×
  the g limit (1.1 × the speed limit) the structure is damaged (more drag, "Structural damage", the master caution),
  past 1.5 × the g limit (1.15 × the speed limit, flutter) it fails; the gear lowered past its speed is damaged, main
  tyres past 225 kt of ground speed burst, hot brakes fade, the fuselage fuel moves the c.g., and a category III load
  departs more easily at CAT I and has a rolling g limit ([flight-model.md](flight-model.md) §9.20). Inferred: the
  margins, the F-35I's and the Baz's brake energy, the tank arms and the aft c.g. limit; open: the stores supplement's
  limits. A full push holds about −3 g (the control system's push and negative g limiter, 2026-11-19,
  [flight-model.md](flight-model.md) §9.11; before it a full push or the autopilot's descent broke the airframe at −3.9
  g); a slow push at full throttle still counts an over-g (to −3.41 g), and the Ra'am passes its −2 g there as the real
  F-15 can. The pitch loop's gain continues past the last q̄ of its schedule (2026-11-19, §9.11): low down at high speed
  the jets now fly steadily (before it the Barak's g swung −0.1 to 2.1 g with the stick centred at 400 m/s, 500 m, and a
  full pull reached 11.5 g), a full pull peaks at 9.51 g and a full push at −3.07 g.
- **[C2](plan.md#c2-the-6-dof) stage (c), the 6-DoF flies the sim's jets (2026-11-03):** TP-1538's control system (g command, α limiter, roll
  and yaw), `Fm { Original, SixDof }` behind `IafFlight` chosen by `Model = 6dof` in the own data (the original game's
  data never reaches it, tested), fuel burn, Mach effects (inferred), the validation rows on the 6-DoF, a real Sufa
  flight in mission 311 ([flight-model.md](flight-model.md) §9.11–9.14). Since 2026-11-14 it takes reborn's ground
  effect, gusts, stores moment (a tank's with its fuel), the stores' drag difference, the roll trim, the systems damage and the landing limits (with Easy landing and the autopilot's landing) through the same
  functions and calls (`near_ground`, `set_stores_moment`, `trim_roll`, `landing_limits`; [flight-model.md](flight-model.md) §9.12). A release changes the 6-DoF's mass, drag and roll at once (`test_sim_release.gd`).
  Since 2026-11-14 (finish list F2) the Barak and the Sufa roll at the F-16's sourced 240 deg/s with 62 deg/s
  flaperons, the figure reborn's Real F-16 rows read ([flight-model.md](flight-model.md) §9.11, §9.13). Their 0 → 90°
  time, 0.80 / 0.85 s at 350 kt and 0.65 / 0.68 s at 480 kt, meets MIL-STD-1797's Level 1 for air combat (1.0 s) and
  the F-16XL's measured 0.84–1.0 s at 10,000 ft (§9.13). The validation table's F-16 rows (reborn's Real F-16 and
  F-16I, and the 6-DoF's) take that Level 1 as their roll 0 → 90° reference: at most 1.0 s (NASA/TP-2004-212046).
- **The 6-DoF's control laws (2026-11-15, finish list F3, F7, F15):** 9 g in about 2 s below the α limiter, the
  STORES CONFIG switch (CAT III α limit and roll), the MANUAL PITCH override with deep
  stall recovery by rocking, `stalled` / `spinning` from the motion ([flight-model.md](flight-model.md) §9.11, §9.13).
  The autopilot's touchdowns on the 6-DoF sink under the gear's 10 ft/s (3.05 m/s) at every jet and weight
  `landing_circuit_on_the_sixdof` and `player_autopilot_flies_the_sims_three_jets` fly (§9.6; 1.2–2.6 m/s in a run on
  2026-11-26).
- **[C2](plan.md#c2-the-6-dof) stage (b), engines, gear, the jets' data (2026-11-03):** TP-1538's engine model scaled to the F110-GE-100,
  F100-PW-229 and F135; a three-strut gear with brakes, steering and a braked stand; the four jets' mass, inertia and
  geometry; tests against the ratings, the spool times, a take-off roll and a stop ([flight-model.md](flight-model.md)
  §9.7–9.10). Since 2026-11-15 the take-off roll meets both F-16A SAC rolls within 10 % (2,201 / 3,623 ft against
  2,380 / 3,725 ft, the rotation at 170 kt, §9.13), and since 2026-11-25 the four sim jets' rolls at full fuel
  (1,415–1,914 ft) lie between the F-16A's and the F-15C's SAC rolls, as their thrust to weight does (§9.10); the tyres brake at NASA's antiskid figure with a friction circle,
  a 25 kt crosswind take-off and landing roll stay within 4 m of the centreline, the autopilot's taxi turns run on the
  wheels; a touchdown past 10 ft/s damages the gear, gear damage holds the gear, and the gear's 300 KCAS limit comes
  from the aircraft definition ([flight-model.md](flight-model.md) §9.8; docs/damage.md §5.2). Since 2026-11-16 full
  pedal yaws the jet hard at any speed and never tips it (air-spring strut stiffness), centred pedals let the nose
  wheel castor, and the keyboard's rudder keys ramp the pedals over 1 s. Since 2026-11-17 the nose wheel follows
  centred pedals back to straight below 30 kt (a released ground turn stops), the brakes ramp in over 0.5 s and the
  struts damp their extension four times harder: braking dips the nose 1° and it eases back with no rock
  ([flight-model.md](flight-model.md) §9.8). Since 2026-11-18 the sloping ground stays in place between two frames
  and weight on wheels is a compressed strut: the jet leaves the runway once at lift-off (before, the wheels left a
  sloping runway and fell back on it every frame).
- **[C2](plan.md#c2-the-6-dof) stage (a), the 6-DoF's core (2026-11-03):** `crates/iaf-flight/src/sixdof/`: NASA TP-1538's aerodynamic
  tables checked value by value against the scan, appendix B's coefficient build-up, a quaternion rigid body; the
  trim tests match the report's trims and Stevens & Lewis's ([flight-model.md](flight-model.md) §9). Nothing calls
  it yet.
- **[D2](plan.md#d2-units-and-weapons) drafts (2026-11-03), pending the user's decision:** the threat set's 12 units and 10 weapons as readable
  records in `modern-iaf/data/db/drafts/`, every figure sourced; `iaf-sim db` skips them, and a test compiles them as if
  approved ([threats.md](threats.md#7-the-records-drafts) §7).
- **[A1](plan.md#a1-the-project-skeleton), the project (2026-11-02):** the `modern-iaf/` Godot project with its `shared` link, `sim_settings.gd`, the
  `install_dir()` / `own_dir()` / `keys_file()` calls in the shared code (the original game reads the same files as
  before), the launchers `./start-modern-iaf` and `./modern-iaf-setup` (+ `.ps1`), `tools/test.sh` over `modern-iaf/tests` and
  gdparse on both projects, the M0 probe.
- **Own sources for the flight-model type and the bases (2026-11-03):** the player's jet takes its flight-model type
  from the sim's table (`Settings.fm_section`), not the converted descriptor; `IafBases` reads `own_dir()`'s
  `iaf.ibx`, not the install's ([README.md](../README.md) "How the sim reads its data"). `test_own_sources.gd`.
- **The M0 probe (2026-11-02):** passes the no-install check, the profile, the key and sound tables, and for each jet
  the mission's object database, the aircraft definition, the motion table, the 3D cockpit model and the flight
  model's start from the own `bd.ibx` (item [C1](plan.md#c1-fm-0-data)'s FM-0 data; `NEEDS DATA` without that file). With the terrain built
  ([B1](plan.md#b1-the-terrain), the terrain) it flies 5 s over it and checks the heights. On every flight it makes (the free flight, each jet's start-up) the
  3D-only cockpit check (2026-11-08): the cockpit dir the sim's own, no panel, lamp, HUD glass or ADI art loaded, the
  3D cockpit up ([cockpit.md](cockpit.md)).
- [A2](plan.md#a2-the-iaf-sim-compilers) (the data compilers), [B2a](plan.md#b2-the-airbases) (the airbases' layouts), [E1b](plan.md#e1-cockpit-data-sounds-and-voices) (sounds, voices, keys), [E3a](plan.md#e3-the-training-missions) (the training scoring): see
  their rows in [plan.md](plan.md).
- **[E1a](plan.md#e1-cockpit-data-sounds-and-voices), the HUD and display font (2026-11-08):** Hershey's Roman Simplex stroke font
  on the HUD, the MFDs, the small screens and the F-35I's panoramic display ([cockpit.md](cockpit.md) §5); each jet's
  cockpit by day and at night in [cockpit.md](cockpit.md) §6.
- **The voices (item A5, 2026-11-09, branch wt/iaf-2026-voices, waiting for the user's ear):** every speech clip is
  Kokoro text to speech in American voices, made by `iaf-sim voices` as Ogg: Betty measured against two real
  recordings (pace, pitch, repeat), the tower's calls in one breath, the radio chain with key clicks around each
  call ([sound.md](sound.md) §5).
- The setup wizard's headings use Heebo's weights since 2026-11-08 (the font axis is set by its tag number; a "wght"
  string key had left every weight at the regular).

## Open
- **Epic Fury's days, what is not built yet ([campaign-plan.md](campaign-plan.md) §9.4, §17 phases 5, 7, 8):** only
  the player's four-ship flies live: the package's other flights and the other packages are resolved by numbers (an
  AI-led blue strike flight needs the package lead, [ai-plan.md](ai-plan.md) K1); the
  whole sortie has no time compression of its own beyond the flight's × 2 / × 4 (phase 7); the war holds no stocks
  per base, so the Arming page offers the jet's whole inventory; the sites in the target's area stay silent until the jet is within one and
  a half times their search reach, as the range's.
- **The Epic Fury map's next jobs (2026-12-06, [terrain.md](terrain.md) §18.3):** east of the theatre the GM picture
  shows no ground (its frame is the theatre's); Microsoft's footprints cover only Tehran
  and Hamadan (the rest of the towns lie outside their 2026-02-03 release), elsewhere OpenStreetMap's, 0–33 % of
  a town ([scenery.md](scenery.md) §10), and outside the target areas there are none; Roads Detailed draws the roads
  in the three target areas only (terrain.md §18.2). Not started.
- **More callsigns than Kidon (2026-11-25, the user on Approvals A99, "but later"):** more formation names, one drawn
  at random per mission. Not started.
- **AI for allies and enemies ([ai-plan.md](ai-plan.md)):** the package lead for an AI-led blue strike flight (ai-plan.md
  K1).
- **Missiles (avionics-plan.md §7.2):** step 5 built (25 Nov): the MiG-29A's R-73 and R-27R and the SAM sites' own
  missiles (the S-300's 48N6E2, the Tor's 9M331, each on its own record) fly the physical missile, fitted to
  their published speed and range ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.1; `sim.rs`,
  `sites.rs`, `modern-iaf/tests/test_threat_missiles.gd`). After a pull the db setup step recompiles the R-73's and
  R-27R's records. Open: the AIM-54A (a draft record, with the F-14A).
- **The missile warning, not started (outside the user's words):** an active radar missile's own seeker as an "M" on
  the threat display (the F-15C's ALR-56C shows one, a simulator manual; the dash-34's F-16 list has none;
  [research/missile-warning.md](research/missile-warning.md) §2, §6).
- **The manuals** ([manuals.md](manuals.md)): the game manual's Hebrew edition waits for the user's reading.
- **The process staying alive after Quit on macOS**: reported once, on the user's Mac on 2026-11-15; it did not
  reproduce on Linux (headless or in a hidden real render) and is not being pursued unless it is seen again. The leak
  reported with it is fixed (docs/rendering.md §1.5; `modern-iaf/tests/test_exit.gd`).
- **The canopy, after round 3** (2026-11-14): from the F-35I's seat the frame's sides look wide with the lid open;
  the frames' colours and sizes are estimated from photos. Since 2026-11-25 the F-16s' lid opens 34°, matched to a
  side photo from the same camera (`airframe.json` `canopy_deg`), and the briefing shows the F-35I's canopy lever in
  a picture like every other step.
- **A first start's shader compilation** (2026-11-10; 2026-11-25; 2026-11-26): the front end warms the flight's
  materials while the menus show (`shared/util/shader_warmup.gd`), one material at a time once the menus have settled,
  and the release bundles bake Godot's own shaders, the `.gdshader` files and the warm-up's materials
  ([../../docs/rendering.md](../../docs/rendering.md) §1.6 "The first start"). Cold, mission 2012 after 20 s on the
  mission page, Fly to the first world frame: on the Mac 19.1 s without the warm-up, 7.0 s with it (all its materials
  at once); on the Linux laptop 22.1–23.9 s without, 16.0–23.1 s with (warm: 4.6–4.9 s). The laptop's worst menu frame
  meanwhile is 0.13–0.40 s, the menus' own (the warm-up's frames stay under 0.1 s). The macOS bundles need macOS 14
  (the baker's Metal profile: below 14 the scene shader is not baked, below 13 a baked material's shader fails,
  [../../docs/release.md](../../docs/release.md) "Baked shaders"). Open: the Mac's numbers with one material at a time
  and a timed front-end start of the baked macOS bundle; both need the Mac's screen unlocked (locked, a hidden Godot
  window draws no frame).
- **[D3](plan.md#d3-f-15c-baz-at-tel-nof), the Baz:** it has its own flight model and definition ([flight-model.md](flight-model.md) §9.27,
  [research/f15baz.md](research/f15baz.md) §10 for the flight manual's facts) and its 3D cockpit (§3.3 there), its displays and avionics (§11 there) and its exterior (§6
  there), its course, Scramble start and campaign flights (§8.1 there); an AI-flown Baz flies the F-15I's entry. Its stations,
  loads and ready loads are in ([research/f15baz.md](research/f15baz.md) §2.3; `test_sim_baz_stores.gd`,
  `loadout::tests::baz_*`). The Python 4 and the EL/L-8222 have their own models
  ([../../docs/aircraft-models.md](../../docs/aircraft-models.md) §5.6). Open: the take-off
  run with the conformal tanks is 20 % short of the TO's ([flight-model.md](flight-model.md) §9.27);
  whether the IAF's jets have the overload warning system, their chaff and flare counts, and a first-hand source for
  their F100-PW-220 engines. Tel Nof's
  apron is placed by eye ([airbases.md](airbases.md) §5).
- **The Ra'am in the Hangar:** the FlightGear F-15 made by setup, with 69 Squadron's
  paint (docs/f15i.md §7.1), flyable from the Hangar and its Scramble start at Hatzerim, in the course and in
  Epic Fury (strike, hunt, and the defensive days' CAP turns, [campaign-plan.md](campaign-plan.md) §14). Open: the paint's points listed there.
- **The Ra'am's lights, cabin and handles** (docs/f15i.md §4.1, 2026-12-23): the exterior and interior lighting
  panels, the windshield's fog, the emergency vent and canopy jettison handles, hypoxia on the pilot,
  the hydraulic circuits' leaks, offset points, the cursor on the designated point and BCN. Open: the boarding
  steps (no openly licensed photo shows the built-in ones out, so they are not drawn) and their cockpit indicator, the
  paint's camouflage edges.
- **The core sounds' open points** ([sound.md](sound.md) §1.3–§1.8): the cockpit's idle-to-military step, the
  wind's real spectrum, the gun's spin-up, a real canopy's run time, the gear and flaps clips against a real F-16, the
  F-35I's own IPP.
- **The cockpit sound model's open points** ([sound.md](sound.md) §1.9): the canopy's measured transmission loss, the
  helmet in flight, the air-conditioning hiss, the engine and wind levels by ear.
- **The afterburner's flame** (`shared/aircraft/afterburner.gd` `PLUME_SHADER`): a pale translucent plume about 11 m long
  on the F-16 with a row of shock diamonds, its length and light by the stage; the spacing, lengths and colours measured
  on a photograph of an F-16I's take-off. In the sun it is faint and short (`DAY_GAIN`, `DAY_REACH`), as on photographs of F-16s, F-15s and
  F-35s. Every Modern jet has it; it starts and stops at once with the stage. Open: its GPU time
  measured on an idle Iris Xe.
- **The afterburner's open points** ([sound.md](sound.md) §1.2): the light-off delay after the detent, the level in
  the cockpit, FlightGear's F-16 sounds not compared, the F-35I's own burner.
- **Keys and Joystick's open points** ([front-end.md](front-end.md) §9): maps for more sticks than the Hotas X; the
  Hotas X's button choice is ours, untried on the stick.
- **[B3](plan.md#b3-scenery-roads-and-inland-water)'s open points** ([scenery.md](scenery.md) §9).
- **The 6-DoF's wave drag is a fit ([C2](plan.md#c2-the-6-dof), the 6-DoF):** fit to each jet's published top speeds, not a sourced table; open: a public
  F-16 drag rise, the flaps' sourced aerodynamics and the approach speed
  ([flight-model.md](flight-model.md) §9.6, §9.16).
- **[E2](plan.md#e2-the-front-end)'s open points** ([front-end.md](front-end.md)): the debrief sheet and the pilot log in the original
  game ([shared.md](shared.md)).
- **The airbases' open points** ([airbases.md](airbases.md) §9): the real places of the towers of Hatzerim, Ramat
  David and Tel Nof (drawn at invented places), one taxi hub per base. The temp-root run of item F finds any read of the
  original's data still left.
- **The frame on the Iris Xe** ([rendering.md](../../docs/rendering.md) §1.10): the terrain tiles' texture
  compression in flight and the options that would change the look.
