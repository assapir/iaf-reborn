# Roadmap notes

This page lists features planned beyond the original game, and the decisions taken on them. What works today, the
current priorities and what is built: [status.md](status.md).

- **Original by default:** every item that changes the 1998 game is an opt-in switch (Preferences → Extras or
  Physics); the original stays the default.
- **Tags:** each heading carries its priority or state: "wishlist", "later", "low priority", "maybe", "after …",
  "post everything", "started", "measured, skipped".
- **Order:** the "Later" list first, then one section per feature.

**Terms:** AAA = anti-aircraft artillery; ASE / ASC = the F-16 HUD's allowable steering error circle / attack steering
cue; BFM = basic fighter manoeuvres; DEM = digital elevation model (terrain heights); EO = electro-optical sensor; FCR
/ SMS / HSD / WPN / TGP = F-16 MFD pages (fire-control radar, stores management, horizontal situation display,
weapon, targeting pod); HUD = head-up display; JHMCS = joint helmet-mounted cueing system; LLM = large language
model; MFD = multi-function display; OSB = option select button (the MFD's edge buttons); PBR = physically based
rendering (modern material maps); RWR = radar warning receiver; SAM = surface-to-air missile; TSD = tactical
situation display (map).

## Later
What Modern IAF builds and each reborn switch it becomes: [shared.md](../modern-iaf/docs/shared.md).

Graphics options (models, cockpit, DEM, water, effects, vegetation, lighting, upscaling), with measured costs and a
ranked order: [graphics-research.md](graphics-research.md).

- **Modern IAF** (decided 2026-11-02): the independent sim, its plan and decisions: ../modern-iaf/docs/plan.md
- **Iran theatre** (wishlist, user 2026-10-20): a second map east of the original's, for modern long-range strikes.
  The 1998 world is one fixed theatre (Israel and its neighbours); Iran is far outside it, so this means new terrain,
  imagery, bases and units (large). Modern IAF has it (`iaf-sim terrain-iran`, ../modern-iaf/docs/terrain.md §18); for
  the 1998 game: wishlist.
- **Fighting in Gaza** (wishlist, user 2026-10-20): missions over Gaza, which lies inside the theatre. The Mission
  Creator (original first, then a freer editor) is the way in.
- **More airbases, pick your base** (wishlist, user 2026-10-20; post everything). The game has ten bases (Israel:
  Ramon, Tel Nof, Ramat David; Refidim / Bir Gifgafa in Sinai; Inshas, Damascus (Mezzeh), Al Qusayr, Bley, Rayak,
  Amman), three of them spawn bases (Tel Nof, Ramat David, Ramon).
  - Wanted: Hatzerim, Hatzor, Nevatim, Ovda, Palmachim, and maybe the civil airports Ben Gurion (LLBG) and Ramon
    Airport (LLER, "Ilan and Asaf Ramon", Timna; not the game's Ramon air base).
  - Each needs a base layout (runways, taxiways, shelters, tower, lineup / taxi / hangar points in iaf.ibx terms),
    its 3D objects and ground art at its real coordinates, and missions that use it (inferred: the Mission Creator
    and the Real 1:1 base move already read bases from data).
  - The player picks the home base in the briefing / Jump In.
- **Mission Creator "Better"** (built): the wind levels (Extras "Mission Creator: Better": WIND / FROM beside the time
  of day, written to misc 0x46a / 0x474; front-end.md §19.4) and the free map editor, a separate tool
  (`./mission-editor`, mission-editor.md: forks and new missions, units, routes, flights, the mission year, win and
  lose, intel, randomness, the sanity check, copy / paste, the Scenario tab, with an AI flight that waits parked until a rule makes it take off).
- **A modern TSD map** (wishlist, user 2026-10-20; "just for fun"): an Extras overlay on the static maps (TSD /
  briefing EMF maps, map texts) with today's borders, names and places, drawn by us; the 1998 maps stay the default.
  User 2026-10-28: modern maps for 2026 for the mission editor and the briefing, including Iran (so they reach the
  Iran theatre's area too). The original map's city dots are off by up to ≈ 37 km (Tel Aviv, Amman, Damascus, Cairo;
  measured against the georeference 2026-10-28); a modern map would place them right.
  Built 2026-10-29 as its first step: Extras "Briefing map" = Modern moves the eight city dots and labels to the
  real cities (front-end.md §8 "Modern map"); 2026-10-29 also today's main roads (setup's road layer of the whole
  theatre, scenery.md §6). Later on the same switch: today's borders, names and places, Iran.
- **Realistic night vision** (built, user 2026-10-21): Graphics → MORE "Night vision", Shift+N puts the goggles on
  (rendering.md §8): the tube by the mission's year (§8.1), cockpit glare and bright-light protection (§8.3), the HUD
  in its brightest green. Future work (later):
  - A gain knob (keys): more gain brightens the picture and grows the halos, as in DCS.
  - The goggles' round view (about 40°) as an option beside full screen, as in Falcon BMS and MSFS.
  - A hold time for the bright-light protection: the picture comes back a moment after the light goes.
  - The P20 phosphor's afterglow (55 ms) on the Gen II and early Gen III tubes: streaks behind moving lights.
  - The cockpit blurred when seen through the goggles (they focus at infinity, as in DCS), for a look-through view.
  - The F-35I's helmet camera with its own look (latency, the visor's green glow).
  - Research: when IAF fighter pilots began to fly with goggles, and which jets had goggle-compatible lighting (§8.2,
    §8.3).
- **Rain** (wishlist, user 2026-10-21): built 2026-10-26 as Graphics → MORE "Rain: Off / Light / Heavy"
  (rendering.md §10). The mission editor's Mission tab sets the weather per mission (mission-editor.md). Open: a darker overcast
  in the clouds' look; `vapour_fx.gd` reading `Weather.humidity()`; rain hiss (no sample in the install).
- **Four-ship flights** (wishlist, user 2026-10-22): a real flight of four (Extras). The original's flight is a pair:
  two member slots in the mission file (formats/mis.md) and a leader / wingman formation in the AI (ai.md §7.2); its
  4-ships are two pairs on one route. Ours would add slots 3 and 4 holding finger-four on the leader, the radio's
  commands to the whole flight, #4 taking over a lost #3, and the mission editor's flights of up to 4 jets. Modern IAF
  has it (`crates/iaf-ai` `flight.rs`, ../modern-iaf/docs/ai-plan.md); for the 1998 game: wishlist.
- **Real weather and atmosphere by date** (wishlist, user 2026-10-29: "real weather/atmosphere based on date").
  Not yet defined: e.g. the sky, sun, haze, clouds, rain and wind, and the air's temperature and density, set from
  the mission's date, either as that season's typical climate or as the recorded weather of that day. Today the
  weather comes from the mission and the Rain setting (rendering.md §10).
- **Multiple screens** (wishlist, user 2026-10-29: "support multiple screens"). Modern IAF has them
  (modern-iaf/docs/cockpit.md §9: the displays, a side view or the main view on each other monitor); the 1998 game draws one
  window on one screen.
- **Multiplayer** (not approved; if it goes ahead, after the single-player game): how the original does it, a plan
  and the discussion so far: [multiplayer.md](multiplayer.md) (§3.5 is discussion, not decisions).
- **Separate joystick / throttle / pedal devices** (e.g. a stick, a throttle quadrant and pedals as three USB
  devices). The original and the port read one device: the first connected joypad (controls.md §5). Later: an Extras
  option to take each role (stick, throttle, rudder, buttons) from its own device.
- **Extra joystick axes**. The original reads four (x, y, throttle, rudder). Built: Devices "Throttle rocker" = Roll
  trim gives the Hotas X's rocker (axis 4 in its 5-axis mode) the roll trim (controls.md §5.2). Later: more roles for
  a spare axis (e.g. zoom, panel slide, head pan), and an axis-mapping row so nobody edits `[devices] joy_axes` by
  hand.
- **Better aircraft graphics** (wishlist; Extras → Models, the 1998 meshes by default): high-detail PBR models in
  place of the 1998 meshes (~800 triangles). The F-16D is built (aircraft-models.md); next the other flyable jets,
  then the AI types. Keep the original dimensions, hinge points (`<part>1/2` helpers), weapon stations, camera eye
  point and IAF markings; fit each model and repaint onto the new UVs.
- **Better weapon / store models** (Graphics → MORE → Models, the 1998 meshes by default): bombs, missiles, tanks and pods to a
  DCS-level bar (FlightGear F-16 shapes, GPLv2+, with our own PBR pass; our own for the gaps), committed to the repo
  and fitted at load time. Design: graphics-research.md §3.13.
- **Modern DEM** (SRTM / Copernicus 30 m) for finer relief.
- **Detailed cockpit-view model:** with the detailed models (graphics-research.md §3.7, §3.13), a detailed
  `<plane>_bc` can follow the original one (views.md §4.3).
- **Realistic 3D cockpit** (wishlist; Extras switch, the original 2D cockpit by default): a modelled cockpit per jet
  (DCS-style: free head look, the real panel layout, clickable switches, the MFDs / HUD / gauges drawn live on it),
  together with the high-detail model of that jet, the F-16 first.
  - **F-16: built** (2026-10-30, Extras "Cockpit": 3D; cockpit.md "3D cockpit"): the FlightGear F-16's front
    cockpit for the Barak (Block 40 panels) and the Sufa (Block 50), live MFDs, the HUD masked to the combiner,
    FlightGear's needles driven, the view at its true size, the lamps, gauges and clickable controls. F-35I: built
    (f35i.md §4.5). Next: head tracking (opentrack), the Sufa's own parts as photos turn up, the rear seat.
  - Licence rule: the repo is GPL-3.0-or-later, so a model can ship only under GPL-2.0-**or-later** or a compatible
    licence. Check each file's copyright first.
  - Open references:

    | jet | source | licence |
    |---|---|---|
    | F-16 | FlightGear `github.com/NikolaiVChr/f16` | GPL-2.0 or later (the Detailed F-16D uses it, credits.md) |
    | F-15C/D | `github.com/Zaretto/fg-aircraft` (model Enrique Laso, cockpit photo textures GeneB) | not stated on the repo page |
    | F-4 | `github.com/Zaretto/F-4X` (early alpha, an F-4S) | GPLv2+ |
    | Mirage 2000 | FlightGear Mirage 2000 / 2000-5 | GPLv2+ |
    | Kfir, Lavi, F-35I | no open model found (only paid ones) | — |

- **Pilot guides: the MFD and radar pages** (after "Real MFDs"): an annotated section per real page, with pictures,
  as the HUD sections have. Started: the F-16 and F-16I guides show the F-16's real MFD formats (guides/f16.md §5
  "The real MFDs"). For the other jets the MFDs are the original pages, which the original manual covers (EN
  4.12–4.24, manual-audit.md); their guides give only the values the realistic options change (e.g. the radar
  ranges, guides/f16.md §5).

## Mission replayer (after the missions work)
Today the blackbox records each flight (`user://flights/*.jsonl` with its mission events and subtitles,
blackbox.schema.json), and `tools/flight_timeline.py` turns a flight into a timeline and summary. Goal: replay any
mission's recorded flights into the mission runtime as regression tests.

## AI debrief (later)
An opt-in debrief after a flight, written by an LLM.
- **Input:** the flight recorder (inputs and the state per frame), the mission (briefing goals, events, kills /
  losses, the crash or landing reason) and the pilot's settings.
- **Output:** a personal debrief — what went wrong and why (e.g. "the approach was flown at idle with the air brakes
  out: dive, pull, balloon, dive; touchdown at 7 m/s against the 4 m/s limit"), with advice.
- **Maybe:** going over the flight together: the debrief points at moments and the replay jumps there (the sink rate,
  the speed and the stick shown).
- **Needs:** an API key setting and the user's consent to send the data.

## "Real weapons" option — started
Extras → Weapon data: Original / Real (real-weapons.md). Built: the missiles (weights, top speed, range, IR seeker
lock ranges and cones), the guns, the seven jets' radar ranges, the gun's hit test and the published lethal radii.
- **Left:** the bombs and rockets keep the 1998 numbers; the real station rules per jet (which stores may go on which
  station, counts per rack, e.g. F-16 stations 1/9 wingtip rails, centreline 5 tank / pod) vs the game's
  CDMEWeaponLoadItem lists; each new weapon type as it comes (g limits need sources).

## "Better AI" option
- **Today:** the original AI brain flies and fights as the exe (ai.md §13–§14).
- **Plan:** smarter behaviour behind its own switches (e.g. energy-aware BFM, realistic missile employment /
  defence, wingman coordination, SAM / AAA radar discipline). The original stays the default.
- **Switches:** separate ones for enemies and wingmen (the original's skill level seems to apply to sides 2 / 3 only;
  wingmen probably have their own command-driven logic), and an option to apply the skill level to both sides.

## Extra sounds (not in the original)
Started (2026-11-11): Extras → "Extra sounds: Off / Modern IAF set" plays Modern IAF's own effect clips for the codes
they cover (sound.md §7). Left, behind the same switch:
- wind / airflow noise vs speed (the original has an unused `SFX_WIND` code; the sim's clip has no caller here);
- canopy, engine start-up / spool-down (the sim's door and engine clips need its own sound rules);
- the shipped-but-unused engine idle loops, `afterburner1/2`, `gearup` / `geardown`, `speedbreak(loop)`;
- the silent Betty rows whose files exist (`cock_bty_pull.wav`, `cock_bty_bingo.wav`, `cock_bty_spin.wav`).

## Low-end profile (low priority) — e.g. Raspberry Pi 5
- A performance pass: draw calls, streaming cost (measured hotspots: graphics-research.md §1–§2).
- A low-end profile: Godot Compatibility renderer (GLES3) with the terrain / detail / afterburner shaders checked
  there; ETC2 texture compression (the Pi's GPU has no S3TC, so BC1 is out); lower terrain detail and resolution.
- Rust / godot-rust already build for ARM64 Linux.

## "Real MFDs" option (wishlist)
Started: the F-35I's panoramic display and the F-16's formats are built (mfd.md §9: the Sufa always, in colour; the
Barak with Extras "MFDs (F-16)" on Real, in green). Left: the other jets' formats behind the same switch (the
original's pages by default); the per-jet reference, the user's decisions (2026-10-21) and the build order are in
[real-mfd.md](real-mfd.md). The F-16's open items: real-mfd.md "F-16C/D Barak" (not built) and "Open questions" 4.
- IFF on the radar formats, as the real jets show it (real-hud.md "IFF"): the F-15C's and F-4E's interrogation
  replies, and the F-35I's track colours and shapes (green circle friend, yellow square unknown, red diamond hostile).
- Pairs with the realistic 3D cockpit (MFDs drawn live on it).

## "Real HUD" and "Real DASH": what is left
Built: every jet's real HUD / sight and the F-16 / F-15 DASH helmet set (real-hud.md "What ours draws", "DASH
helmet"). Left:
- what real-hud.md marks "not drawn";
- the DASH's own horizon symbol and Python-specific symbols if a source appears (the AIM-9X / Python 5 seeker,
  limit, SHOOT and LOAL cues are built, inferred: real-hud.md "DASH helmet"); the RWR symbols and declutter levels. The Lavi / Kurnass 2000 / Kfir keep the original helmet display (their helmets are not
  documented).

## Setup wizard
Built (`./setup`, `iaf-reborn/setup/`, setup.md); its pages are approved. Running setup again is the way to
add an extra or redo a step: `./setup`, the CD launcher's INSTALL, or a release bundle's `--setup`. On each start the
game offers the steps whose stamps no longer hold (setup.md "Running only what changed").

## Exported build (with the setup wizard)
Built (2026-11-23, [release.md](release.md)): the nightly pre-release has both games for Linux, macOS (Apple silicon)
and Windows, the Rust extension bundled, so players need no Godot, Rust or cargo and no terminal; the setup wizard
opens from the game and keeps the data in a per-user folder. Open: macOS signing / notarisation (the bundle is
unsigned). Development keeps running unexported.

## Keyboard stick option (maybe, post game)
The original keyboard stick is full deflection at once (taps > ~0.45 s reach 3 g in the F-16; flight-model.md §8).
Possible Extras option: a key ramp / sensitivity setting for keyboard players, original by default.

## Pilot photo: your own picture (after the work)
The original lets you change it: left click on the Dossier photo cycles the 14 stock photos, right click opens a
file dialog for a custom .bmp (ported, front-end.md §13.4). Later: any image (PNG / JPEG / camera), with a crop to
the photo frame, and an easier way to find it than a right click (e.g. a small "Change" hint).

## Video record key (Extras, future idea; 2026-10-18)
A key in flight starts and stops a video recording, next to the screenshot key. Godot's movie writer
(`--write-movie`) is switched on at launch only, and it steps game time by one frame per rendered frame, which slows
live play while recording at 4K. Two ways:
1. Live capture: each frame copied from the screen to ffmpeg (optional, found at run time) into an mp4. It holds the
   frame rate at 1080p; at 4K the GPU readback is likely to drop it.
2. Record a replay, then render it with the movie writer at any quality (4K, 60 fps). This needs a full replay of
   every unit (the flight recorder holds only the player's jet).

## "Real Betty" option (Extras switch, wishlist; researched 2026-10-19)
- **Built (2026-11-11):** Extras → "Real Betty: Off / Modern IAF voices": each real jet's calls in Modern IAF's English
  TTS voice and its tower at every base (real-betty.md §7, sound.md §7). Left: a voice for the jets whose set is open
  (Lavi, Kurnass 2000), a Hebrew voice (modern-iaf/docs/sound.md §5.4), the AWACS and report phrases in the new voice.
- **Switch:** voice warnings per real aircraft. The default is the game's Betty (sound.md §4). With Real HUD the F-16
  and F-35I already speak their real dive and height warnings (deviations.md §2 "HUD").
- **Per jet:** which jets speak which warnings, with sources: [real-betty.md](real-betty.md) §1.
- **Voice, licences and open questions:** real-betty.md §2–§6.

## Tail numbers per jet (wishlist; user 2026-10-29)
- Each jet in a flight, the wingmen and the other flights, shows its own tail number, not the one painted on the
  model (today every detailed F-16 / F-16I carries the same number). Real numbers of the squadron the jet
  represents, picked per flight so a mission keeps them.
- Built for the F-16I Sufa, the F-16D Barak and the F-35I Adir (2026-11-19; the user, 19 November 2026: "other
  planes shouold have different tale numbers"): the game draws each jet's number, the player's the livery's, every
  other jet (the AI's, the mission's other units, the jets parked at the bases) its own (docs/aircraft-models.md
  §1.6); since the same day only real numbers, by squadron and base, from f-16.net's airframe databases. Not
  started: the detailed F-15C Baz's and F-15I Ra'am's numbers (802 and 269, painted by setup,
  `crates/iaf-tools/src/f15.rs`; neither is parked at a base nor flown in Modern IAF; in the original game every F-15
  shows the same one); they take a tail file the same way.

## F-16I Sufa option (Extras switch, wishlist; decided 2026-10-17, F-16I chosen 2026-10-19)
- **Switch:** "F-16: Barak (F-16D) / Sufa (F-16I)". The default is the game's early-1990s F-16D Barak.
- **Sufa:** the IAF's F-16I (Block 52+ two-seater), in the same cockpit and model slot as the F-16D.
- **What it changes** (each with public sources, as real-aircraft.md and real-hud.md):
  - flight data (F100-PW-229 engine, weights, the conformal fuel tanks);
  - radar (APG-68(V)9) and its modes;
  - AIFF (APX-113 class interrogator; real-hud.md "IFF");
  - helmet (Elbit DASH) and the HUD symbology of its software;
  - weapons (AIM-120C, Python 5, JDAM / SPICE as in "Modern aircraft and weapons");
  - RWR / self-protection suite;
  - how it looks: the Sufa model on the Detailed F-16D (tools/f16/sufa.py over the F-16 base: conformal fuel tanks, the large dorsal
    spine, the IAF Sufa livery and markings), and its cockpit (colour MFDs);
  - its voice warnings ("Real Betty" option above).
- **Steps:** 1. research (done: [f16i.md](f16i.md), with its open questions and build outline); 2. build it behind the
  switch, the 1990s Barak unchanged. Built: the Extras row "F-16 version", the flight data row, the APG-68(V)9 radar
  for the player and the AI, the TSD name, the model and its tail numbers, the arming art, the new weapons (AIM-9X,
  Python 5, JDAMs, GBU-39), the colour MFD formats, the 3D cockpit and its pilot guide (status.md "Flyable jets").
  Open: f16i.md §11's open items (AIFF, the AIM-120C numbers, the SPICE 1000).

## F-15I Ra'am option (Extras switch, wishlist; user 2026-10-28)
- **Switch:** the F-15 the same way as the F-16I Sufa above: the game's F-15 stays the default, and the switch flies
  the IAF's F-15I Ra'am (F-15E-derived two-seater) in the same cockpit and model slot.
- **What it would change** (each with public sources, as for the Sufa): flight data (F100-PW-229 engines, conformal
  fuel tanks), radar (APG-70I), helmet and HUD, weapons, RWR / self-protection, and how it looks: the Ra'am on the
  Detailed F-15 (the Zaretto F-15C model, added 2026-10-28) with conformal tanks, the second seat and the IAF livery.
- **Steps:** 1. research (done 2026-11-02: [f15i.md](f15i.md)). 2. built behind the switch, the 1990s Baz unchanged
  (2026-11-02, today's upgraded F-15I by the user's decision): flight row, radar range, gun, Python 5 and GBU-31(V)3,
  Arming art, names, livery fixes, pilot guide, then the GBU-28, the SPICE 1000 and the F-15E's Real HUD (f15i.md
  §11, status.md "F-15I Ra'am"). 3. open: the F-15E display formats, the missile-approach cue, IFF (status.md).

## Modern aircraft and weapons (post everything)
- Newer aircraft (e.g. modern threats; the F-35I Adir, F-16I Sufa and F-15I Ra'am are built: f35i.md, f16i.md,
  f15i.md) together with
  their weapons (e.g. AIM-120 AMRAAM, AIM-9X, Python 5, JDAM / SPICE / GBU families, Delilah, modern SAMs).
- Follow adding-a-plane.md and the weapon data format from weapons.md; real public data with sources.
- Needs new models and cockpits (the original data has none).

## Imagery sources — decisions (2026-10-01, imagery-sources.md)
- Generic, pluggable imagery layers, picked per region from what was converted; an option is disabled while its data
  is missing (built: imagery.md).
- Left: SPOT 5 (CNES SWH, 5 m) outside Israel, maybe also over Israel if it is smaller.
- Cyprus orthophotos: not used. No inquiry to the Survey of Israel for now.

## Hebrew retail edition ("כוכב כחול" / Blue Star)
Analysed in packs.md. Left: the CD's Hebrew briefing 112 is v1.0 text (v1.1 changed its objective), unused unless
that sentence is corrected.

## Faster mission start: pre-baked terrain, shader warm-up — measured 2026-10-20, skipped then; built later in other forms
Two ideas to shorten a mission start, both measured on 2026-10-20 (Intel Iris Xe, 8 cores, Vulkan) and skipped by
user decision: each saves about half a second of an 8.6–9.1 s start.
- **Pre-baked terrain tiles:** setup would store each colour tile already mipmapped and BC1-compressed, so
  `terrain.gd` `_decode()` would only load it.
  - Per tile today: 9.2 ms for the base terrain (load 4.5, mipmaps 0.8, BC1 3.9), 13.4 ms for the Survey 2015
    imagery; pre-baked: about 1 ms.
  - A start loads about 290 tiles (missions 311, 231) on 6 worker threads: about 2.6 s of work, so about 0.4–0.5 s
    of the start.
  - In flight nothing changes: the tiles already decode off the main thread.
  - Cost: the baked tiles are about 3 times the JPEG size (+0.5 GB for the base terrain, +7–9 GB with the imagery).
- **Shader warm-up during setup:** Godot already keeps its shader cache and Vulkan pipeline cache in the user folder,
  and every real-render run (the game, the guide shots) fills them. Mission 311 with empty caches: 9.1 s to the
  ground; with warm caches: 8.6–8.8 s. The slowest of the first 120 frames was 19 ms in both cases, so the first
  flight does not stutter. A warm-up would save 0.3–0.5 s once, on the first flight after an install or a Godot or
  driver update.
- Both were built later in other forms: setup's `bc1` step pre-compresses the colour tiles (setup.md), and the front
  end warms the flight's materials on a first start, with the release bundles shipping baked shaders (rendering.md
  §1.6 "The first start").
