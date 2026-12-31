# Changes from the original

This page lists every place where we knowingly differ from the original game (v1.1 logic), so all differences can be
reviewed in one spot. The rule is to follow the original exactly; each entry here is a decided exception.

- **§1 Always-on changes:** active for every player, with no switch. Each row gives the original's behaviour, ours,
  and why.
- **§2 Opt-in switches:** off by default, so the game plays as the original until the player turns them on.
- **§3 Original quirks we keep on purpose.**

Keep this page updated whenever a change is made or removed.

**Terms:** AA = air-to-air; AB = afterburner; AGL = height above ground level; AI = computer-controlled units; AWACS =
airborne early warning aircraft; EEGS = enhanced envelope gun sight (F-16 HUD gun cue); EO = electro-optical (FLIR /
TV) sensor; FLIR = forward-looking infrared; FF = force feedback; FM = flight model; HARM = anti-radiation missile;
HUD = head-up display; IR = infrared; LCOS = lead-computing optical sight (gun sight); LOD = level of detail; MFD =
multi-function display; MIL = military power (full throttle without afterburner); MSAA / FXAA / TAA = anti-aliasing
methods; NAV = navigate mode; NM = nautical miles; RPM = engine revolutions (%); RWR = radar warning receiver; SDL =
the input library under Godot's joypad API; TSD = tactical situation display (map); UAV = unmanned aerial vehicle (the
camera drone of the TSD target window); UNCERTAIN = the original's code did not settle this.

## 1. Always-on changes (no switch)
Each row: Original = the 1998 game; Ours = this port, for everyone.

| area | original | ours | why | where |
|---|---|---|---|---|
| Ground height (physics) | 5-tap smoothed sample of the finest decoded tile, 1.24 m height steps (`FUN_004047a0`) | the triangle-interpolated surface that is drawn (level 6 heights) | wheels sit on what you see; < 1 m on runways, can differ more over hills | formats/ptt.md, terrain.gd `height_at` |
| Terrain rendering | software renderer, row by row, nearest-pixel level by distance | GPU mesh quadtree with LOD and skirts | modern renderer; same data and level choice | formats/ptt.md |
| View distance | `min(100 km, (AGL·1e-4 + 0.7) × base)` ≈ 21 km on the ground, 30 km at 3 km AGL | drawn to 200 km with fog | better visibility (rendering) | terrain.gd |
| Keyboard stick edges | a DirectInput key event per press / release | Godot key state polled once per frame for edges | a press + release within one frame is lost; a modifier pressed while an arrow is held counts as its release | terrain_view.gd `_read_controls` |
| g readout on the ground | not traced | 1.0 | display only | flight.rs |
| Envelope math | float32 / x87 | f64 | last-digit rounding only | flight-model.md §15.9 |
| Updates on start | none | a dialog over the start-up and menu: a newer nightly (a release bundle) or setup steps to run again, with Update / Later and Don't ask me again; Extras → "Updates on start": Ask / Always download / Never | the user, 24 Nov 2026: auto update on start, "same for setup"; outside the game itself | release.md §7 |
| Flight channels | sampled with the X-axis time; angles fmod 2π | each channel's own base time (re-based together); angles wrapped ±180° | negligible difference | flight-model.md §15.11 |
| Lift-ramp / β slopes | globals from the **last aircraft type set up** (leak between types) | each aircraft keeps its own | only matters with several flight-model types | flight-model.md §10 |
| Parachuter | freezes at "land − 10 s" (factor 4) | descends to 20 m AGL | original bug; flight has ended by then in single player | part-animation.md |
| Frame-rate-dependent effects | canopy spin 10°/frame, smoke puffs once per frame, flame flicker per frame | time-based (smoke 30 Hz) except the flame flicker | same look at any frame rate | damage.md, aircraft.md |
| Explosions, smoke, afterburner flame | 1998 sprites / blend modes (partly not decoded) | our soft billboards / additive glow, original sizes and timings | rendering | damage.md §6, aircraft.md |
| Shadows | the original's shadow method | Godot sun shadows (4096 atlas, 4 cascades to 400 m, soft filter; in the outside views the first cascade fitted to the followed object and its shadow, rendering.md §3.1 "The first split"); Graphics SHADOWS turns them off | rendering | terrain_view.tscn |
| Shatter pieces (flag 0x2) | one per model polygon; > 6 vertices = large | one per triangle of our model (max 600, else neighbours together); largest 10 % = large; a flared piece stays drawn | our models are triangulated / subdivided | damage_effects.gd `_shatter_model` |
| Resting debris (explosion flag 0x1000) | pieces stop at the explosion altitude − 0.5 m | on the terrain under each piece | a low explosion (up to 10.5 m above ground) or a slope left pieces hanging in the air | damage_effects.gd `_update_pieces` |
| Hit shake | flight-model side not traced | 2° camera shake for 0.5 s | stand-in | damage.md |
| Engine-off sound | landing.wav (86 samples of near-silence) looped | not played (silence) | the short loop beeps as a tone | flight_sounds.gd |
| Sounds | DirectSound 3-D | Godot 3-D audio with the DirectSound distance rule; a busy voice channel queues | queue vs replace not traced | sound.md |
| A lost sound device | not traced | while nothing is mixed, a clip ends when its length has passed, so the radio's queue goes on; the loops and the music wait for the device | Godot mixes nothing without a device, and a clip would never end | [modern-iaf/docs/sound.md](../modern-iaf/docs/sound.md) §1.14 |
| Text and art | GDI text, 8-bit art | smooth text, 4× Lanczos art (never AI upscaling) | rendering (user decision) | — |
| In-flight GDI menu and boxes (On-The-Fly menu, render message box, "II  PAUSE"; front-end.md §16) | GDI pixels on the 640×480 surface: Arial without smoothing at 11 / 12 / 58 px em, glyphs hinted by Windows | the same geometry, colours, pens and positions (Arial's own `hdmx` widths and `VDMX` cells) in 640×480 units scaled to the window height; at scale s, Arial at round(px·s) em with that size's widths and FreeType's bilevel glyphs (shapes can differ by one pixel); on a window wider than 4:3 the box centres on the window and the wash covers it all | windows larger than 640×480; Godot draws glyphs with FreeType, not GDI | flight_overlay.gd, render_box.gd, util/gdi.gd |
| HUD sprite font | the 5×5 pixel font drawn as pixels (FUN_00525890) | each glyph's lit pixels joined by antialiased strokes at screen resolution (same shapes) | at a non-integer scale the pixels came out uneven | hud.gd `_sprite` |
| Airbase underlay models (ul_rw*: runways, taxiways, aprons) | drawn over the terrain as pre-lit decals: file name `UL_`, depth write off, vertex colour 0xFFDCDCDC by day and 0xFF1E1E41 at night (`FUN_0041ee60`, `FUN_0041ac40`, `FUN_0041d0c0`; rendering.md §4) | not drawn (the units stay for the mission logic) | the terrain's inset imagery already shows the airbase; drawn, they z-fought with it and did not register with it before the Present scale (0x65e, ×2) was ported; at that scale they do — user decision, **to revisit** | terrain_view.gd `_spawn_mission_objects` |
| Model textures | 8-bit textures as the 1998 renderer sampled them | mipmaps + anisotropic filtering on every runtime-loaded model texture | without mipmaps distant models shimmer | util/gltf.gd `open` |
| Ground preload | the mission loads behind the progress bar after Fly | the ground around the chosen flight leader's start loads, and the mission's unit and AI jet models parse, in the background while the TSD / briefing / Arming screens are open | Fly starts almost at once | terrain_preload.gd, front_end.gd |
| OBJECT DETAIL LOD | `_h` / `_m` / `_l` by the projected size on the view depth (F = 640 px / tan(fov/2)), every root object | the same switch distances on the camera distance (visibility ranges), for the mission units; jets keep `_h` | Godot LOD by distance; jets' switching not traced | terrain_view.gd `_add_lods` |
| Terrain detail render resolution | levels 1–3 draw the terrain at 0.7 / 0.8 / 0.9 of the viewport | full resolution | a 1998 performance measure | front-end.md §12.4 |
| Cloud layer | drawn against the current far plane (0x6284cc), cut at +0x1098 (`407c70`), over a plain clear colour / time-of-day table | far = 30000 (the static value); drawn at the far plane behind all terrain (no cut), over our gradient sky (with the layer off too) | same result as the cut at the terrain's horizon (our terrain reaches 200 km); the per-frame far is not traced; our sky is ours | cloud_layer.gd |
| Credits roll (§4.1 front-end.md) | credits.trx only; scroll step `__ftol(0.5 + dt/16)` px and palette steps of ≥ 8 ms per loop pass (so the speed followed the loop / flip rate) | our lines (project, author, source, licence) and the converted imagery layers' credits roll before the original's (shared/credits.json, docs/credits.md); scroll a steady 1 px per 16 ms, fades a steady 400 ms | crediting the port and the CC BY imagery; smooth rendering | credits_roll.gd |
| Trail blending | global blend state (UNCERTAIN) | alpha blend, crossed quads as the original | rendering | trails.gd |
| Damaged stick (hydraulics 18 / flight control 24) | scaled in the stick motion, so it applies at the next stick event (a keyboard: the next key change) | the host sends the stick every frame, so it applies at the next frame | per-frame input (same as the keyboard-edge row) | aircraft.rs `set_controls` |
| Runway numbers | two mirrored "33" at Ramat David | re-flipped at conversion | 1998 art error | formats/ptt.md |
| In-flight subtitles in Hebrew mode | — (no Hebrew exists) | English | user decision | — |
| Autopilot leaving NAV | throttle re-sync (`FUN_005a29d0`) gated on a vehicle getter == 0x1e (not traced) | re-sync (0.74 airborne, no throttle axis) on every exit from NAV | gate not traced | autopilot.md §1, controls/autopilot.gd |
| Joystick input | DirectInput: the first joystick found at startup, named axes lX / lY / lZ / lRz (slider 0 or lRz decides "has a rudder"), DirectInput's ranges and 25 % dead zone, buffered buttons | Godot's joypad API (SDL): the first connected joypad, hot-plug; axes by number (`[devices] joy_axes`, default 0 / 1 / 2 / 3); the 25 % dead zone computed by us; a device counts as having all four axes; the hat from Godot's D-pad buttons 11–14; `.joy` files matched against SDL's device name; in menus the D-pad / hat moves the focus and an axis never does (Godot's `ui_*` defaults without their axis events) | DirectInput is Windows-only; Godot does not name the axes | controls.md §5.2, controls/joystick.gd |
| Joystick force feedback | `iaforce.ifr` effects on FF sticks | none | not ported | controls.md §5.1 |
| Autopilot level mode, ground watch | KeepOrientation posts an uninitialised throttle slot when the ground watch takes over | that slot starts at 0 (the watch's 250 m/s law applies) | undefined value in the original | autopilot.md §2.1 |
| Weapon HUD geometry | the HUD projector (not traced) | seeker / circle angles at 12 px/deg from the camera ray through the HUD centre | projector untraced | weapons.md §5.1 |
| Helmet sight in snap views | the seeker's helmet branch tests the view type (free look 0x12 / padlock 0x16); the snap views' slot-2 type is not traced | snap views (numpad / F2) stay on the nose case | type UNCERTAIN | weapons.md §5.4 |
| AA gun LCOS start | rate filters from untraced first values | start from the attitude at mode entry | avoids a 1 s pipper jump | weapons.md §3.7 |
| Gun candidate list order | the spatial query's order | nearest first | order untraced | weapons.md §3.3 |
| Weapon targets | every object in the spatial database | units with a model (sensors / logic nodes left out) | UNCERTAIN whether they are in it | player_weapons.gd |
| Weapon effects look | muzzle flash scale / blend, missile explosion (partly not decoded) | muzzle flash 1 m additive, fireball + puff | rendering | weapons.md §3.5–3.6 |
| Bomb HUD terrain ray (cockpit views) | the pick of the rendered picture at the impact's screen point (`FUN_0045ed40` → TgenAPI slot 0x2c) | the first terrain on the line of sight from the jet to the impact, from the terrain heights (1 % steps, bisection); a point off the screen is not special-cased | the pick is a renderer read-back | weapons.md §9.4 |
| AI ripple before a weapon-change action | W+0xe8..0xf0 not set by the handler's constructor (`FUN_00453ab0`): an uninitialised quantity until 350 / 360 / 380 | 1 store, 10 m, 0.1 s | UNCERTAIN initial value | combat.gd `_setup_aircraft`, weapons.md §9.9 |
| AI bomb / rocket aim | T + V·t + ½A·t² (t = \|T − own\| / own speed) | T + V·t (no target acceleration kept) | ours | combat.gd `_ripple_tick` |
| AI rockets' pool | each jet's handler has its own ring pool of the rocket station | the AI jets' rockets share the player's rocket pool (`player_weapons._rockets`) | enough rounds for the missions' few | player_weapons.gd `release_store` |
| Stores on a model without `Station*` helpers | the attach point without the helper (not traced) | not drawn (weight / drag still count) | UNCERTAIN | stores.gd `setup`, weapons.md §2.2 |
| Mode-5 HUD rectangle | PtInRect on the HUD clip R+0x2770 in cockpit views | our HUD symbology field (the HUD Control) when the HUD is shown; the target ray through the clipped point from our camera | same geometry, our projector | weapons.md §9.4 |
| Bomb time-to-go speed | the speed of the entity's selector 6 (not decoded) | the ground speed | UNCERTAIN which speed | weapons.md §9.4 |
| Rocket flight (560) | `FUN_0047a491` with a positive acceleration (branch not traced) | the gun rounds' formula with +100 m/s² up to _limitVel; aim = the ripple point | UNCERTAIN | weapons.md §9.7 |
| Cluster opening (510) | the canister opens 1000 m above the terrain (`FUN_00463ec0`, a model change) | not drawn | visual only | weapons.md §9.5 |
| Rocket box | drawn per FUN_0053e430 (empty box behaviour not traced) | one LAU-61 box per rocket pylon, kept when empty | UNCERTAIN | weapons.md §9.7 |
| HUD lines and text | GDI 1 px pen, Arial h10 w5, the 5x5 sprite font, at 640x480 | the same geometry ×ui scale: lines max(1, 0.6·scale) px, Arial squeezed to the 5 px average width, sprite glyph pixels as scale-sized squares | crisp at screen resolution | cockpit.md "HUD symbology", hud.gd |
| Screen capture (SysRQ) | the frame as `IafJets%03d.bmp` in the game folder, numbered from 0 each run (old captures overwritten; `FUN_004dc8d0`) | the frame as `IafJets-<date>_<time>.png` in the user folder's `screenshots` (a `-2`, `-3` … suffix within the same second) | the game folder is read-only data here; PNG and timestamps keep every capture (decided, docs/status.md "Decisions") | controls.md §4, terrain_view.gd `screenshot` |
| Mission Creator LOAD | an old-style Windows file dialog listing `<exe dir>\MCR\` (`FUN_004facb0`), files without an extension | the system's file dialog on `user://mcr` | the game folder is read-only data here; a native dialog on every platform | front-end.md §19.4, formats/mcr.md |
| Graphics defaults (hardware detection) | the 3D engine rates the machine at start (`FUN_00402510`, `FUN_00402330`): the TERRAIN / OBJECT DETAIL / VISUAL EFFECTS levels, the TEXTURED SKY / SHADOWS / EXTERNAL STORES checks and the mission list (`lowmissionlist.ibx` on a weak machine) | no probe: a top-tier machine's result, every slider at its top (TERRAIN DETAIL 1.0, the ctor's 0.75 before detection), the checks on, `missionlist.ibx` | any current PC rates top tier (inferred; the engine's rating is untraced); 1998 hardware tiers have no meaning here (decided 2026-10-20) | front-end.md §12.2, settings.gd |
| HUD waypoint marker behind the eye | the projection's result (`FUN_00402000`, untraced for points behind) | held on the field's edge toward the point's direction | untraced | hud.gd `_draw_waypoint_marker` |
| HUD NAV cues rate | S+0x58 / 0x5c / 0x60 / 0x324 refreshed when the waypoint object runs (`FUN_00452e60`, state 5; rate UNCERTAIN) | every frame | UNCERTAIN rate | hud.gd `nav_cues` |
| Esc on the Arming screen | not traced | acts as BACK (checks, "Use weapon load?", TSD) | the generic Esc went to Main without the question | front_end.gd |
| AI watch-ground line of sight | terrain ray `0x4020d0` | 8 terrain samples along the segment | ray not decoded | ai.md §8.4 |
| AI landing pattern height | terrain height at the lineup point | the lineup point's iaf.ibx altitude | the loop runs without terrain access (they agree to a few m) | ai.md §8.3 |
| FM data per type, Flight data = Real | Kfir and Mirage share one parameter block, loaded once per game session: the second type flies on the first's data | Real: each jet its own section (Original: shared, as the original) | original bug, fixed with the Real set (user decision) | flight-model.md §1 |
| Mission voices and radio phrases | one phrase channel: the mission voices (`FUN_004c5470(wav, 0, 1)`) queue with the radio's word wavs | the radio queues on the phrase channel; the mission voices keep their own player (a new one replaces the old) and can overlap a radio phrase | the voice player predates the radio; the channel policy is UNCERTAIN | radio.md §1, sound.md §2 |
| Tower: hangar −1 | `5521c0` returns −1 beyond 1000 m and the "at the hangar" test reads the entry before the table (uninitialised) | no hangar | undefined memory | radio.md §2 |
| Decoy look | missFLR sprite (blend state not traced); chaff bursts and flare smoke once per rendered frame | the flare additive; bursts and smoke at a fixed 30 Hz | rendering; same density at any frame rate | decoy_fx.gd, weapons.md §10 |
| Missile chasing a decoy that ended | it keeps chasing the decoy's pool object (which a later decoy of the ring reuses: UNCERTAIN) | the decoy's end point | pool reuse not traced | player_weapons.gd `target_state` |
| Radar MAP picture | isr.bmp sampled per pixel, nearest, the centre truncated to whole isr pixels (`FUN_0053b0a0`) | the 4× isr art as a textured polygon (smooth scrolling and turning), same window, scale, centre and green channel | rendering | mfd.gd `map_picture`, mfd.md §4 |
| EO (FLIR / TV) picture | the 3D engine's viewport 1 at the MFD's 112 × 112 screen px, colour | a SubViewport camera of the same world at the display's on-screen size (same 50° / zoom, eye, attitude, roll 0), only while page 5 / 6 shows with the cockpit drawn | rendering | mfd.md "FLIR (6), TV (5)", terrain_view.gd `_update_eo_view` |
| Full-screen weapon MFD (Z, v1.1) | the GDI full-screen renderer (`FullScreenRender.cpp`, loader `FUN_00522250`) in the stock ANSI_VAR_FONT | the same layers and art (`fs_mfd.gd`); the mouse cursor stays visible over the picture; ANSI_VAR_FONT drawn as Arial 13 px; the whole frame redrawn every frame | Godot has no GDI stock font; per-frame drawing | mfd.md "Full-screen weapon MFD" |
| EO camera eye | the store's pylon position | the jet's position | pylon offsets are metres | player_weapons.gd `_eo_from` |
| EO centre point | the depth pick of the picture's centre pixel (terrain, buildings, units: what is drawn there) | the nearer of the terrain under the line of sight (ray-marched, 2 % steps, 8 halvings, 100 km) and the shown units' drawn model bounds (world-axis boxes, ray-tested) | the pick is a renderer read-back | player_weapons.gd `_eo_update`, eo.rs `unit_pick` |
| NAV page distance | 3-D to the waypoint | horizontal (our route has no waypoint heights) | data | mfd.gd `_draw_nav` |
| MAP / GMT cross-hair | drawn while the MFD owns the cursor (a click inside it first) | while the mouse is over the display | no cursor ownership in ours | mfd.gd `_cross_hair` |
| Terrain line of sight (radar, HARM, ground units' sensors and fire) | `FUN_004020d0` (sampling not traced) | stepped by the clearance (at most 1.5 rise per metre assumed), at least every 20 m: no ridge is stepped over | UNCERTAIN original sampling | radar.rs `line_of_sight`, radar.md §8 |
| Decoy / rocket aim cut at the terrain | `FUN_004020d0` (sampling not traced) | steps of 2 % of the distance (at least 25 m), then 8 halvings | UNCERTAIN original sampling | gun.rs `terrain_cut`, weapons.md §10 |
| Pilot records storage | `Pilots.dat` + `Pilots\<id>.mis` / `.bmp` next to the exe | the same data in SQLite through Modern IAF's store (`IafPilotLog`, `user://iaf-reborn.sqlite`; custom photo in `pictures/`); our JSON records of before (`user://pilots`) are imported once and left in place; original files are not imported | user decision; one store for both games (2026-11-14) | front-end.md §13.13 |
| Pilot list box during panel slides | a frame child created after the slide-in (destroy order on leaving not traced) | drawn only while the left panel is fully in | order untraced | pilot_records.gd |
| Pilot list / Dossier details | the scrollbar's track click page step not traced; an empty pilot list never occurs | track click pages 11 rows (as Arming / Controls); the last pilot is kept when the list is written even if blank | untraced / edge case | pilot_records.gd, pilots.gd |
| Our keys Ctrl+F1 / F2 / F12 | — (no table record uses them) | quit box / cockpit ↔ external / info line | user decision | controls.md |
| FlyTSD Visit | sets the visual-record flag +8 of the unit and of the player's jet and clears the cockpit part's (UNCERTAIN: "drawn from outside") | no such flags: every model is drawn | no visual records in ours | views.md §1 |
| Views: unknown conventions | — | fly-by offset axes (x right, y forward, z up), orbit signs, object size = largest scaled-model dimension, visual lock at the screen centre | UNCERTAIN in the trace | views.md §4.4 |
| HUD-only view (F1 twice) | viewport grows to 480 rows (projection centre moves); the HUD drawn at scale 2 around (320, 240) (`FUN_00530b70` case 5) | the cockpit projection kept, no panel / MFDs drawn, the HUD at the cockpit scale and place | keeps the HUD registered | views.md §4.4 |
| Looking down with the panel raised | the panel pans by vpan ≥ 480 − MainOffsetY − PanelHeight (`FUN_0051f610`); the camera pitch max(head pitch − 5.5°, 0.1·(\|yaw\| − 90°)) (`FUN_00585270`) | with our raised panel (V / PgUp, `panel_shift`) also vpan ≥ −MainOffsetY · (1 − panel_shift), and the camera takes the head pitch that pans the panel that far; the original's whenever its own bound holds | the strip stays on the screen's bottom, the HUD on the world | cockpit.md "Pans" |
| Cockpit zoom keys | 20 / 21 enter free look with no motion (the zoom only sets culling) | our cockpit art zoom, one step per press | ours (kept) | views.md §4.4 |
| Wreck circle | circles the attacker when it is within 1000 m | always the wreck | no attacker field yet | views.md §4.4 |
| Briefing links of type 0 naming a model / bitmap | two .brl records (`/3dobjects/groundforces/sa6lcr/sa6lcr_h.x`, `/brief/bmp/interc.bmp`) are type 0: streamed as RTF (no useful window) | opened as the 3D-model / picture window | the link works | front-end.md §6, tsd.gd |
| TSD target window | a still image of the live mission world, rendered on paint; the UAV orbit UNCERTAIN | rendered every frame; the mission at its start (units at their placed positions); UAV 300 m up and 300 m south, 45° down | engine / untraced | front-end.md §10, model_view.gd |
| TSD 3D-model window | the engine renders the model (lighting: engine defaults, UNCERTAIN) | a Godot SubViewport: one sun, grey ambient, MSAA 4×, Camera3D fov 50° across | engine | front-end.md §11, model_view.gd |
| Pause / menu sim freeze | the sim clock stops | the scene tree pauses (sim nodes stop); sounds paused by `stream_paused` | engine mechanism | views.md §1 |
| Script Path movers | `initialDeltaYaw` turns the unit onto its path (`FUN_0047c4cf`, rate not traced); the mover's terrain handling not traced | the unit faces along its leg at once; a flyer (classes 2, 3, 0x1c) holds the points' z above the ground | untraced turn rate; the data's z are heights (0 on runways, 100–1000 m over 700–2,800 m terrain) | mission-runtime.md §4, mission_runtime.gd `_move_on_path` |
| Intro videos | `janes.avi` then `intro.avi` (Indeo 5) play at every start, before the main menu (`FUN_004e2130` / `FUN_004e2960`) | the start-up goes straight to the main menu; the files stay in `assets/install/resource/avi/` to watch with VLC or `ffplay` (README "Intro videos") | Godot plays only Ogg Theora video, and the project keeps no Indeo 5 decoder | front-end.md §18.2, menu/startup.gd |

## 2. Opt-in switches (original by default)
Each entry names the switch and where it lives, then the difference: "Original: X. Ours, with the switch: Y."

**Preferences → Physics**
- **"Better physics"** (17 flight-model options, `Settings.BETTER`): each option's original and ours are in
  flight-model.md §10 (engine spool: §10.2). Among them: ground effect (the flare floats), nose dips under braking,
  unbalanced stores roll the jet, wind and turbulence (the tower's wind moves the air mass, the AI jets and the bombs
  too, weapons.md §9.5; NO WIND calms it; the tower turns a base whose main runway has the wind from behind to its other
  end, training missions keep theirs, autopilot.md §2.4), engine spool-up per real engine.
- **Original-bug fixes:** falling jets keep their heading and no tougher enemies on easy AI levels (damage.md), and the four below.
- **"Locked enemies know who locked them"** (`fix_lock_threat`). Original: the player's radar lock writes the target
  itself into the AI target's threat (brain+0x7c). Ours, with the switch: the lock makes the player the target's
  threat — rwr.md §2.
- **"Bombs burst at the ground"** (`fix_bomb_burst`). Original: a falling bomb is checked only every 0.5 s and bursts
  at the first check point at or below terrain + 1 m, up to ~0.5·|vz| (70 m) under the ground, where the blast's
  height term weakens or cancels the damage. Ours, with the switch: the burst moves up to where the bomb met the
  terrain — weapons.md §9.5.
- **"No collisions with hidden units / wrecks"** (`fix_ghost_collision`). Original: the collider stays for a hidden
  unit (e.g. the invisible houses used as audio markers) and for a destroyed building or vehicle whose model
  vanished, so the jet can die on an invisible obstacle. Ours, with the switch: those colliders are skipped —
  damage.md §7.
- **"Stores weight fix"** (`fix_stores_weight`). Original: one store per station, pounds in the kg field, tank fuel = the pounds number as
  kg. Ours, with the switch: every store counts in the stores weight, in kg, and the fuel tanks' fuel in kg, on the
  player's and the AI jets —
  weapons.md §2.5–2.6.
- **Flight model (modern jets) (Original / 6-DoF (TP-1538))** (the page's top row, `Settings.flight_model`; Modern
  IAF's item C2, [modern-iaf/docs/shared.md](../modern-iaf/docs/shared.md)). Original: every jet flies the 1998 flight
  model. Ours, with 6-DoF: the player's modern jet (an aircraft definition with `"sixdof": true`: the F-16I Sufa, the
  F-15I Ra'am, the F-35I; `iaf_flight::data_set::sixdof`) flies Modern IAF's own 6-DoF (NASA TP-1538's aerodynamics
  and control system, modern-iaf/docs/flight-model.md §9, with the jets' structural, gear, tyre, brake and c.g. limits
  of §9.20) from the sim's data
  (`assets/converted/own/resource/md/bd.ibx`, whose sections say `Model = 6dof`; `Settings.sixdof_data`). The 1998
  jets, the AI's jets and the autopilot's bases keep the original game's data. On the 6-DoF a store's drag grows
  with Mach (modern-iaf/docs/flight-model.md §9.18); on the original model a drag index holds at every Mach. A tank on station E (the centreline)
  burns before the wing tanks and shows at FUEL QTY SEL's EXT CTR (since 2026-11-20). On the 6-DoF these jets also
  have a cabin (modern-iaf/docs/cockpit.md §5.14): pressure, temperature, the pilot's oxygen, canopy fog. Without the sim's data (built by
  `./modern-iaf-setup`) the 6-DoF choice reads "Not built", greyed; a saved 6-DoF choice then flies the original model
  and logs "Flight model 6-DoF: Modern IAF's data is not built". Each flight logs "Flight model: original|6dof".
  The autopilot's landing circuit flies its legs with laws of their own on the 6-DoF and lands it (2026-11-18,
  modern-iaf/docs/flight-model.md §9.6); on the original model the
  circuit is the original's. Since 2026-11-25 its heavier final flies 12° α and its flare stops at 14.5° of pitch,
  under the tail strike (§9.6 there).
  On the 6-DoF the engine windmills in the air after a shutdown or flame-out and the throttle up from OFF relights
  it; the F-16's running EPU keeps the displays up (2026-11-25, modern-iaf/docs/training.md §7.2).
  On the 6-DoF the rudder keys ramp the pedals to full over 1 s instead of jumping and spring back over 0.25 s
  (docs/controls.md §2); the original model keeps the jump.
  On the 6-DoF with the F-16's 3D cockpit, the AIR REFUEL switch (Shift + F1) at OPEN keeps the external tanks from
  feeding, as on the real jet (2026-11-25, modern-iaf/docs/research/air-refuelling.md §8.2); the 1998 game has no
  tanker, so the switch has no other effect there.

**Flight data = Real**
- **F-16 roll** (finish list F2). Original: the 1998 F-16 rolls at MaxRollRate 200 deg/s, RollAccel 270 deg/s².
  Ours, with the switch: the F-16 (and the F-16I Sufa, which takes its row always) rolls at the real jet's 240 deg/s
  clean, starting and stopping at 688 deg/s² (12 rad/s²), the figure Modern IAF's 6-DoF Barak and Sufa also fly
  (`data_set::F16_ROLL`; sources and results: real-aircraft.md §8.2).
- **Gear overspeed limit.** Original: the gear is damaged above 450 kt true airspeed with the gear down. Ours, with
  the switch: the jet's aircraft definition's `gear_limit` in calibrated airspeed and Mach (the F-16's 300 KCAS /
  Mach 0.65, T.O. 1F-16A-1; the F-35I's and the F-15I's the same, inferred); a jet without one keeps 450 kt true — damage.md
  §5.2.
- **F-35I flight figures** (finish list F23; our jet, always on its Real row). The F-35I reads the one F-35I set
  Modern IAF's 6-DoF Adir also reads (`data_set::F35I`; sources: f35i.md §2.1): +9 / −3 g, the F-16's roll (240
  deg/s at 688 deg/s², inferred) and a 134 kt minimum-speed floor (inferred from the approach).
- **RWR display.** Original: the display copies the first `count` slots without compacting, so an entry can vanish
  after a removal. Ours, with the switch: it lists every used slot — rwr.md §1.
- **Autopilot landing gear.** Original: the NAV landing lowers the gear once, at step 7, and the lever refuses it
  above 300 kt, so a jet still faster there lands on its belly. Ours, with the switch (and always on the F-35I): the
  step before (LW2) holds wings level at idle with the speed brake out until 292 kt, so the gear comes down —
  autopilot.md §2.3.
- **Autopilot landing flare** (also on with World scale Real or any Better physics switch, and always on the F-35I
  and the Sufa). Original: the player's StopPlane holds the flight path level at idle from about 12 m up; the jet floats
  until it stalls and drops onto the runway (9–15 m/s; the F-4 13–25° nose down, a crash every time; the F-15 and the
  Lavi 5–6° down, a crash with Easy landing off). Ours, with any of these: a flare onto the runway, the sink the
  wheels' height / 2 s + 1.5 m/s (after a bounce 1.5 m/s), flown with its own stick for the g that sinks so (the
  lift the flight model adds for the flaps and ground effect taken out; original: the pitch law), begun once the
  wheels are below that profile's height for the jet's sink (original: about 12 m up for every jet), "rolling" once
  the wheels touch, with the ground law's stick on every tick (original: only off the runway heading). All Original keeps the float; the AI always does — autopilot.md §2.3. With the same switches the player's
  circuit also: ends a ChangeHeading2PtAcu leg rolled out within 1° (original: a signed 0.2°) or once past its
  point (original: never), and on final, below the 6° path, keeps the speed law's throttle (original: at most 0.5,
  so a heavy jet lands short).

**Preferences → Extras**
- **Weapon data (Original / Real).** Original: the 1998 weapon data. Ours, with Real: public missile weights, top
  speed, range, IR seeker lock ranges by aspect and afterburner (real-weapons.md §1.2), seeker cones, the AIM-9D's 12 g, the radar
  ranges of the seven jets and gun rounds / rate / muzzle velocity — real-weapons.md. The launch zone's maximum then
  comes from the distance the missile really flies, not the original's formula (real-weapons.md §2). The gun hits
  when the round's path passes within the target's drawn half-span + 0.004 · range (×2 with Easy aiming), not the
  original's 25 m sphere at each 0.1 s check; the missiles and SAMs with a published lethal radius get a blast
  radius from it (real-weapons.md §1.4). The gun's rounds fly a ballistic path (the jet's velocity plus the muzzle
  velocity, the M56's drag, gravity) in place of the original's straight line, and the A-G gun pipper shows where the
  round is after `_limitDist` (real-weapons.md §1.4). The player's unguided bombs fall by gravity and their own drag
  through the wind, nothing steering them onto the aim, and CCIP predicts that fall (real-weapons.md §1.10). The GPS bombs miss by a random draw of their published CEP (real-weapons.md §1.6). The Real HUD's EEGS funnel takes the same round's time of
  flight with either Weapon data (2026-11-14). With Real (2026-11-15, real-weapons.md §1.11): a bomb leaves only at
  600 KCAS or less and in a dive of 60° or less, an AGM-65 only within Mach 1.2, 30° of bank and 60° of dive (the
  original: load factor ≥ 0 and bank ≤ 90°); Shift+C is the F-16's emergency jettison (every store and rack but the
  A-A missiles and the pods in one press, unarmed, the tanks' fuel with them; the original: the tanks on the first press, the bombs
  on the next, armed); the F-16 SMS's S-J turns the selective jettison on (Space jettisons the selected store's
  stations with their racks; the original: S-J does nothing); the F-35I's bay doors shut 0.5 s after a release (the
  F-35I with Original weapon data: 2 s) and add drag while open; the jettisons keep the A-A missiles and the pods.
- **RWR (Original / Real).** Original: the RWR shows a ground site only once it locks the jet or launches at it.
  Ours, with Real (`rwr_search`): it also shows the hostile SAM / AAA radars searching the jet, within their radar's
  range and in terrain line of sight, as steady symbols with WRN_NEW_GUY when a new one appears; terrain masking
  drops them (rwr.md §7).
- **Bomb release (Original / Real).** Original: one bomb per ripple tick from `FUN_0053b680`'s station (the farthest
  same weapon from the last), the ripple quantity counting stores, so a symmetric pair leaves 0.1–0.3 s apart with
  the jet lopsided in between. Ours, with Real (`bomb_release`): the real stores management: stores page OSB 7
  toggles PAIRS / SGL ("1 PAIR" / "1 SGL" in the quantity's place); PAIRS releases both stores of a symmetric pair
  at the same instant; the quantity counts release pulses, starting at RP 1 (the F-4E / Kurnass 2000: one pair per
  press); SGL alternates wings, left first (weapons.md §9.10). Rockets and the AI keep the original.
- **MFDs (F-16) (Original (1998) / Real).** Original: the F-16D Barak's MFDs draw the 1998 pages. Ours, with Real
  (`real_mfds`): the real F-16's head-down formats in green (FCR, SMS, HSD, WPN, TGP, TEST and the format menu), the
  OSBs as on the real jet (SWAP, three formats per MFD, DCLT); NAV, RWR and ADI are not offered and show the HSD. The
  F-16I Sufa draws them always, in colour; at the cockpit's night its HSD map is darkened by 0.82 on the 2D panel and
  by 0.65 in the 3D cockpit, whose screens are also turned down (0.62 by day). Other jets keep the original pages (mfd.md §9), drawn as by day at night as in
  the original (`FUN_0052df40` darkens only the panel, its lights and the HUD glass).
- **Cockpit (Original 2D / 3D).** Original: the jets' 1998 2D panel art and the original's projection (50° across
  640 px). Ours, with 3D (`cockpit_3d`, read at mission load): the F-16 (Barak and Sufa) flies with a real-time 3D
  front cockpit built from the FlightGear F-16's (cockpit.md "3D cockpit"): an 85° view looking 12° down (hat down / Numpad 2 look down at the panel, F2 still back) that the zoom narrows to its true size (the screen's
  size and a 0.6 m viewing distance) from the same eye; free look down to 60° (the original's 12°); the MFDs show the
  same pages on the 3D screens; the HUD draws as before, cut to the combiner glass's outline; the needles FlightGear
  animates move with the cockpit state, its lamps light from it, the RWR scope, EHSI, DED and pilot fault list draw
  from it; a click on an MFD push button presses it. The detailed F-16's cockpit model stands behind it, with Models
  on Original too. In its views the sun's first shadow split ends at 4 m (40 m otherwise), so the cockpit's own
  shadows fall sharp on the panel. At the cockpit's night the MFD screens are turned down to 0.3 of their brightness.
  The F-35I flies with ours (f35i.md §4.5):
  its panoramic display on the 3D glass, a tap on it as on the 2D panel, the helmet HUD over the whole view. Other
  jets keep their 2D panels.
- **Extra sounds (Off / Modern IAF set)** (`extra_sounds`; sound.md §7). Original: the 1998 sound table and clips.
  Ours, with Modern IAF set: Modern IAF's own effect clips (CC0 recordings and computed tones,
  [modern-iaf/docs/sound.md](../modern-iaf/docs/sound.md) §1) for every effect code its table covers, including codes
  whose original file was never shipped (the master caution tone); the original's clip for the rest and for the engine
  loops (the sim's are made for its own pitch rules). The voices stay the original's. Without the sim's sound set
  (`./modern-iaf-setup`) the choice reads "Not built".
- **Real Betty (Off / Modern IAF voices)** (`real_betty`; real-betty.md §7, sound.md §7). Original: the game's Betty on
  the five jets that have her, the Over-G and Fuel calls on every jet, four talking towers, phrases without key clicks.
  Ours, with Modern IAF voices: Betty speaks each real jet's calls with Modern IAF's English TTS clips (the F-16 VMS
  set on the Barak, the Sufa and the F-35I; the F-15's smaller set on the Baz and the Ra'am; no voice on the F-4E, Kfir
  and Mirage; the game's Betty on the Kurnass 2000 and the Lavi), and the dive and height calls follow the real jet as
  with the Real HUD. The tower speaks Modern IAF's phrases and every base's tower talks; every radio call is keyed
  (`key_on` / `key_off`, the sim's radio chain, modern-iaf/docs/sound.md §5.2). The other radio phrases (AWACS,
  wingman, reports) keep the original's words. Without the sim's Betty or tower clips the choice reads "Not built".
- **Briefing map (Original (1998) / Modern).** Original: text.emf's city dots where the 1998 map put them, up to
  ≈ 37 km from the real cities. Ours, with Modern (`briefing_map`): the eight labelled cities' dots and labels at
  their real places on the TSD / briefing / mission editor map, and today's motorways, trunk, primary and secondary
  roads from OpenStreetMap by zoom (setup's road layer, scenery.md §6; front-end.md §8 "Modern map").
- **Briefing map Modern: the OpenStreetMap map.** Original: the 1998 map (`82.emf`) on the TSD, briefing and
  mission editor map and in the cockpit's TSD / HSD map, and the original `isr.bmp` as the radar's ground-map picture.
  Ours, with Modern (`briefing_map`): Modern IAF's OpenStreetMap map in their place, compiled into the 1998 frame by
  setup's `extras` step (`assets/converted/extras/cockpit/`: `tsd.json` for the front end, `map.json` and `isr.png` for the cockpit): every land, Israel with the Golan to
  the 1974 line, the West Bank's Area C apart from the Palestinian Authority's Areas A and B, Gaza in the PA's grey,
  the large lakes, in the original's colours; the ground-map picture with OpenStreetMap's coast and lakes over the
  original `isr.bmp`'s terrain (each land pixel the original's brightness, the water dark); the 1967 / 1973 maps stay (front-end.md §8 "Modern map",
  modern-iaf/docs/cockpit.md §8 "TSD map").
- **MFDs (F-16) Real: Modern IAF's RWR symbols.** Original: the F-16's RWR scope draws the original `rwrsymb.bmp`
  glyphs. Ours, with Real (`real_mfds`; the Sufa always): Modern IAF's RWR glyph sheet
  (`assets/converted/extras/cockpit/rwrsymb.png`, our own drawing: green stroke glyphs, the SAMs as their numbers, the
  fighters' numbers under the hat; modern-iaf/docs/cockpit.md §8 "RWR symbols") on the panel's RWR scope (mfd.md §9
  "Modern IAF's RWR symbols and ADI ball"). Other jets keep the original.
- **MFDs (F-16) Real: Modern IAF's ADI ball.** Original: the F-16's attitude ball ([LENHORIZON]) is the original
  `F16adi.bmp` (blue sky, brown ground). Ours, with Real (`real_mfds`; the Sufa always): Modern IAF's ball
  (`assets/converted/extras/cockpit/adi.png`, our own drawing: grey sky over black ground, a pitch line every 10°,
  numbered every 30°; modern-iaf/docs/cockpit.md §8 "ADI ball"; mfd.md §9). Other jets keep the original.
- **HARM targets (Original / Real).** Original: the HARM page lists its sensor's own scan (the radar classes within
  20 NM in the ±15° cone, emitting or not, friendlies too, best 15). Ours, with Real (saved value "rwr"): the page lists the RWR's active
  emitters inside that cone and the hostile scanned sites without a brain (never on the RWR: they never lock; counted
  as searching, inferred, so mission 322's dummy SA-2 stays a HARM target), the nearest 5, the nearest preselected,
  recaptured with the RWR's 2 s refresh and on a click (harm.rs `Source::Rwr`, mfd.md "HARM (10)"). Ctrl+Return
  steps either list.
- **Flight data (Original / Real aircraft).** The Real rows are listed under "Flight data = Real" above.
- **HUD pitch ladder.** Original: a linear 12 px/deg ladder, a few px off away from the marker. Ours, with the
  switch: conformal, each rung projected through the camera.
- **"All keys on the Keyboard page".** Original: the page lists 92 of the 117 key records. Ours, with the switch: it
  lists all 115 labelled ones, so the stick, rudder, RPM ± 5 and pans can be rebound — controls.md §3.
- **Mouse wheel (Regular / Natural)** (front-end.md §12.9). Original: the game reads no mouse wheel (1998). Ours: the
  wheel and a trackpad pan scroll the Preferences lists (Keyboard, Extras, Graphics → MORE, Physics) by one row and
  the briefing and Reference texts by one line, the step of their scroll arrows. Regular: wheel down scrolls down.
  Natural: the direction is reversed, as on macOS trackpads.
- **CD launcher (Off / On)** (front-end.md §18.1, formats/autorun.md). Original: the CD's `Jauto.exe` poster is a
  separate program that runs when the CD is inserted; the game starts without it. Ours, with On: the poster shows
  at start-up, before the main menu, centred in the 640×480 frame on black (the exe centres it on the desktop).
  PLAY opens the main menu, QUIT and Esc quit. INSTALL opens our setup wizard (the exe runs `SETUP.EXE`), UNINSTALL
  asks and removes the setup's data (the exe runs the uninstaller; setup.md "Uninstall"). The buttons that start
  other Windows programs or files show their disabled art: HELP and PREVIEWS (WinHelp `.hlp` files), REGISTER
  ONLINE (`ERegIP.EXE`) and JANE'S ONLINE (a web page that no longer exists). In the exe only PLAY and
  UNINSTALL are disabled, and only while the game is not installed. The art is the English set always (the exe picks
  English, French or German from the Windows locale).
- **Mission Creator (Original / Better)** (front-end.md §19.4, formats/mcr.md). Original: the Mission Creator's
  mission flies the template's wind (10 kt from 270) whatever the choices. Better: WIND (Calm / 10 / 15 / 20 kt) and
  FROM (8 compass points) combos under Bravo and WEATHER (Default / Clear / Light rain / Heavy rain / Random,
  rendering.md §10); FLY writes them into misc 0x46a / 0x474 / `weather`, SAVE adds them as a trailer after the
  original's 0x5ac bytes, RANDOM draws them too.
- **Better cockpit (Original / Better)** (cockpit.md "Better cockpit"). One switch for our cockpit improvements
  (`Settings.BETTER_COCKPIT`); each item also has its own flag, on by default (settings.cfg `[cockpit] bc_<id>`).
  Visual only. Items:
  - **Turning panel compass / HSI** (`turning_compass`). Original: every panel compass is static art; the heading
    shows only on the HUD tape and the MFD pages. Better: the compass card turns with the heading on the Kfir, F-4E,
    Mirage and MiG-23 panels, cut from the panel art. On the Mirage's dial the painted pointers are replaced by new ones: the
    bearing pointer to the current waypoint and the course pointer of the route leg.
  - **AoA indexer** (`aoa_indexer`). Original: the F-16's indexer on the HUD frame is art painted lit. Better: only
    the symbol for the AoA lights (slow above 14°, on speed 12°–14°, fast below 12°), gear up or down.
  - **Live painted instruments** (`standby_instruments`). Original: the Mirage's VVI is art without a needle. Better:
    a needle shows the vertical speed.
  - **Warning lamps** (`warning_lamps`). Original: the F-16's FLCS and TO/LDG CONFIG lamps never light. Better: FLCS
    lights with hydraulics or flight-control damage (18 / 24), TO/LDG CONFIG on an approach with the gear not down.
  - **RPM gauge** (`engine_rpm`). Original: clamp(rpm, 0.6, 0.97). Better: the FM's RPM itself (0 with the engine off,
    60 % idle, 100 % military; the 15 %/s ramp, or the real engine's spool with Physics `engine_spool`).
  - **Engine temperature gauge** (`engine_temp`). Original: clamp(rpm, 0.5, 0.8). Better: a first-order temperature
    model per engine (°C / 1000; constants inferred), hotter with the throttle and the AB, cooling with time.
  - **Throttle gauge** (`throttle_ab`). Original: rpm, so military and AB both read 100 %. Better: 1.1 / 1.2 in AB 1 /
    2, on a dial scale of at least 1.25 per turn.
  - **Fuel gauge** (`fuel_total`). Original: total / internal fuel, capped at 1 (full while tank fuel burns). Better:
    total / the load with the tanks; the F-15's painted "TOTAL LBS" counter shows the live total.
  - **Panel clock** (`panel_clock`). Original: the Lavi and Mirage clocks are static art. Better: hands at the time of
    day of the mission.
  - **Crisp MFD pages** (`crisp_mfd`). Original: each MFD page is a 132 × 132 px picture scaled to the screen. Better:
    the same pages drawn at the screen's resolution, the vectors antialiased, the pixel art as smooth strokes through
    its original pixels (mfd.md §8). Its strokes sit on the pixels the original lights, half a pixel right and down
    of Original's.
  - **Gauges on their labelled dials** (`dials_by_label`). Original: the F-16 draws THROTTLE on the dial marked OIL,
    RPM on NOZ POS and TEMP on RPM, the FTIT dial static; the Kfir draws TEMP on its FUEL FLOW dial and THROTTLE on an
    unlabelled one, its EXH TEMP dial static. Better: each needle on the dial its label names (F-16: OIL pressure,
    NOZ POS, RPM, FTIT; Kfir: FUEL FLOW from the throttle, EXH TEMP), the F-16's oil pressure and nozzle from the RPM,
    the AB stage and the gear (constants inferred), the nozzle's needle (here and in the 3D cockpit, `cockpit_3d`)
    following its value with a 0.8 s lag (inferred), with no jump at each AB stage; the F-16's
    throttle needle goes (the real jet has no throttle dial). MiG-23: the airspeed on the Mach meter, RPM on the litre
    gauge, fuel on the EGT face, TEMP on the hydraulic gauge, THROTTLE on the wing-sweep indicator, the VVI off its
    marks; Better: the Mach number, the fuel in litres (0.78 kg/l, inferred), TEMP on the EGT face, the VVI on its
    marks, RPM / THROTTLE / the hydraulic needle gone. MiG-29: the rpm from 12 o'clock on the tachometers, the
    airspeed on the radar altimeter, the vertical speed
    on the AoA / g meter; Better: each engine's RPM on its tachometer's scale, the other two faces empty unless their
    own items are on. Other jets unchanged (cockpit.md "Panel instruments per jet").
  - **MiG-29 radar altimeter** (`radar_alt`). Original: the airspeed needle on it, its red flag painted in view.
    Better: the height above the ground in metres on the face; the flag hides while the height is valid (at most
    1500 m and 60° of bank, inferred). Below the painted danger-height index (70 m, inferred) an amber lamp drawn on
    the face lights, and with the gear handle up Betty "altitude" plays every 4 s in place of the original's 100 ft
    rule (also with the Real HUD, where the MiG-29 otherwise has no voice calls).
  - **MiG-29 AoA / g meter** (`uua`). Original: the vertical speed needle on it. Better: AoA and g needles on its two
    scales, and a max-g memory needle (inferred) that resets on the ground.
  - **Metric units** (`metric_gauges`). Original: the MiGs' metric altimeters read feet. Better: metres; the
    MiG-23's VVI (with `dials_by_label`) × 10 m/s (unit inferred).
  - **MiG-23 range counter** (`rsbn_counter`). Original: the "КМ" drum is static art. Better: the distance to the
    current waypoint in km (the game has no RSBN beacons).
  - **MiG-23 SPO-15** (`spo15`). Original: the SPO-15 indicator is static art; only its ML / AI boxes light.
    Better: its sector lamps toward each emitter the RWR lists, the power ring for the nearest, the red centre lamp
    steady on a lock and flashing on a launch, the П / З / Х / Н type lamps; unlit lamps dimmed (docs/cockpit.md
    "MiG gauges").
  - **MiG-23 ПНП bars** (`pnp_bars`). Original: the HSI's К / Г bars and flags are static art. Better: while the HUD
    shows its ILS (gear handle down) the bars follow the ILS deviation and the flags are hidden.
  - **MiG-23 hydraulic gauge** (`hyd_gauge`). Original: the TEMP needle on it. Better: both needles at 210 kgf/cm²
    (inferred), 0 with the hydraulics damage.
  - **AR/NWS lamp** (`ar_nws_lights`). Original: the F-16's AR status indicator right of the HUD is static art.
    Better: its green AR/NWS legend lights on the ground (nose-wheel steering engaged); RDY and DISC stay dark.
  - **Smooth needles** (`smooth_needles`). Original: each panel needle shows its value of the frame, so it starts and
    stops at once (the RPM ramp's corners) and jumps with a value that jumps (Better's throttle AB stages, the F-16's
    nozzle). Better: each needle follows its value as a first-order lag with a 0.3 s time constant (inferred).
- **World scale (Original / Real 1:1)** (world-scale.md; Extras → World scale). Original: every model at its bdb Present
  scale (0x65e: ×2 jets and buildings, ×3–4 vehicles and SAMs). Real 1:1 (`Settings.world_scale = "real"`): the
  models at true size (`Settings.model_scale`): mission units, the player's and the AI jets with their cockpit model,
  gear clearance (F-16 3.38 → 1.69 m), eye and gun, the weapons, stores and rounds. The flat base underlays, the
  light sets, the bases' sign groups, the SA-5 cables, the cloud and the crater keep their scale, the ships take their real hull length (on a
  moved base × its k). Every airbase moves to its real place (world-scale.md §3.3): one transform per base puts the
  game's main runway on the real one (OpenStreetMap, ODbL) at its real length, heading and width; iaf.ibx's points,
  the runway surface, the base's mission units, markers and routes move with it; the new site is flattened and drawn
  with the Detailed airbases surface (on in Real whatever the Graphics setting), the old site's paved surface is
  painted over. The AI's final approach holds the real runway's centreline (world-scale.md §4.3). The runway numbers (painted, the tower's, the taxi signs) are the real designators, with a parallel runway's letter painted and on the signs (the signs re-lettered in the install's menu font); the taxi lines are 1 m wide. The flight model's runway surface and the drawn pavement are the real runway's width plus 5 m; the 1998 runway's wider part is ground, except where a taxiway or apron joins (world-scale.md §4.3). Hit spheres, blast radii and every sensor range stay the original's.
  The tower then says the real runway number (`b.rwy`); the numbers the install has no clip for (all but 03, 05,
  09, 15, 18, 21, 23, 27, 33) come from our TTS clips in `shared/extra/tower_numbers/` (radio.md §1). Original:
  the missing `NumNNN` is silent. The original bases' runways all have install clips, so Original never plays ours.
- **Additions the original does not have:** flight info line (ORIGINAL, or a short tag per switch not at its original setting — FLT, WPN, HUD:<style>, 1:1, CKPT+, PHYS+ — SUFA, RAAM, MODWPN — then the position, speed, G, throttle, the roll trim when set, fps), blackbox, language, Window (framed / full screen; Graphics → MORE),
  "F-35I replaces" (the F-35I flies from a Jet list button, docs/f35i.md), "F-16 version" and "Weapons" (below), Settings file (export / import the
  preferences, front_end.gd `_settings_file`).
  - The F-35I's stations are the real F-35A's (docs/f35i.md §3.1). It carries the modern weapons whatever the
    "Weapons" switch: the AIM-9X on its outboard wing pylons (stations 1 / 11), the GBU-31, GBU-32 and GBU-39 in its
    bays (a GBU-31 in each by default) and the GBU-31 / GBU-32 on its heavy pylons (weapons.md §13).
  - The F-35I's radar has no switch: it comes up in STBY, does not radiate with weight on wheels and searches by itself
    once airborne (radar.md §9.1). Original: every radar starts OFF until Q or R. Return / Shift + Return take a single
    contact too; original: the walk needs two (`FUN_004aefd0`).
  - The F-35I's helmet (HUD Real) draws the F-16's break X and pull-up cue (real-hud.md "Pull-up and break marks").
- **"F-16 version" (Barak (F-16D) / Sufa (F-16I))** (ours, Extras; [f16i.md](f16i.md)). Original: the game's F-16D
  Barak. Ours, with Sufa: every F-16 (type 100: the player's, the AI's and the parked ones) is the IAF's F-16I Block
  52+ with conformal fuel tanks:
  - flight data: the "F-16I" row whatever the Flight data setting says (real-aircraft.md §8.1);
  - radar: the AN/APG-68(V)9 row, LRS 45 → 58 NM and TWS 35 → 45 NM (radar.md §1); with Weapon data Real, LRS 104 km;
    the AI's F-16s see 52 NM instead of the 40 NM every AI jet has;
  - the TSD calls the selected F-16 "F-16I"; the info line shows SUFA;
  - weapons: the Arming screen also lists the AIM-9X, Python 5, GBU-31, GBU-31(V)3, GBU-32, GBU-38 and GBU-39 (our
    records from public data, with either Weapon data): high off-boresight IR missiles through the helmet with lock-on
    after launch, and GPS bombs that fly to pre-planned or designated coordinates, with their LAR on the HUD (weapons.md §13). The
    Barak's list is the original's;
  - its look: every F-16 is drawn with our F-16I model (`f16i.glb`: conformal fuel tanks, P&W nozzle, the Sufa's
    colours, 107 Squadron's orange fin band; aircraft-models.md §1.3), also with Models on Original;
  - the Arming screen shows our F-16I front-view art with the Sufa's weights (base 32,050 lb, max 52,000 lb);
  - the Jet list's F16 button reads F-16I (Hebrew סופה) and its row describes the F-16I, as the F-35I's slot (f35i.md); the
    F-35I wins when it replaces the F-16.
- **"Weapons" (Original (1998) / Modern)** (ours, Extras; [weapons.md](weapons.md) §13). Original: the 1998 Arming
  lists. Ours, with Modern: the Arming screen also lists our modern weapons (AIM-9X, Python 5, GBU-31, GBU-31(V)3,
  GBU-32, GBU-38, GBU-39, SPICE 1000) on every jet a public source shows carrying them (real-weapons.md §1.7): the
  Barak the AIM-9X, Python 5, GBU-31, GBU-38 and GBU-39; the F-15 the AIM-9X, GBU-31 and SPICE 1000; the other jets
  none. The F-16I Sufa and the
  F-35I have theirs with either setting. The AI's loads stay the original's. The info line shows MODWPN. The
  AIM-9X and Python 5 also need Weapon data on Real, on every jet; they fly the physical missile (motor, drag,
  gravity, proportional navigation; real-weapons.md §2.1) in place of the original's chase motion (since 2026-11-19).
  - GPS bombs (with the Sufa, the F-35I or Weapons on Modern; weapons.md §13.2–§13.3): they fly to coordinates in
    two modes, PRE (each station's target, or each bomb's on a GBU-39 rack, set on the briefing TSD: a GPS panel in the map's lower-right corner and a box
    on each target, front-end.md §8.2; by default the route's target waypoint) and VIS (the pod's or the radar's
    designated point); key K switches the mode, Shift+K steps the PRE target (controls.md "Own keys"). The original's
    TSD looks as before when the selected flight carries no GPS bomb. With HUD Real the F-16, F-15 and F-35I draw the
    JDAM cues (TD box, steering line, LAR staple, TMR / IN RNG; real-hud.md "GPS bombs").
- **HUD (Original (1998) / Real)** (references: [real-hud.md](real-hud.md)). Original: the 1998 HUD on every jet.
  Ours, with Real: each jet's real display:
  - the F-16C/D dash-34 HUD;
  - the Lavi's, Kurnass 2000's and Kfir's own HUDs (reconstructions: their symbology is not public);
  - the F-15A/C HUD;
  - the F-4E's and the Mirage's optical gunsights;
  - the F-35I's helmet display;
  - the MiG-23ML's АСП-17МЛ sight (a reconstruction: no flight data, the radar target and range scale on the sight)
    and the MiG-29's ИЛС-31 HUD with its Щель-3УМ helmet sight (from simulator manuals), Cyrillic legends, metric
    units.

  Looking aside, the helmet sights show where the pilot looks, as the original's helmet display (dash repeater) does:
  the DASH (F-16, F-15), the Щель-3УМ (MiG-29), the F-35I's helmet. The MiG-23ML has no helmet sight and shows nothing
  there (the original draws its helmet display).

  "Real HUD view" (ours, with HUD Real): Original keeps the 50° view; Real field of view widens the cockpit view so
  that the jet's real HUD field fits its glass, with the head forward; looking around, the view is the original's
  (real-hud.md "Real view"). At the cockpit's night its greens are no darker than the fifth HUD colour (the run's
  first, the darkest, all but vanished against the night sky; real-hud.md).

  Ours where the sources stop: the EEGS wingspan (35 ft), the sights' bombing depression set automatically, the
  F-35's gun / A-G graphics (the F-16's), the F-16's pull-up anticipation cue's scale and size, the MiGs' range-scale
  steps, gun range bars and bank-scale spacing, the F-15's ILS bar scale and glide-slope capture (real-hud.md "What
  ours draws"), the Lavi's bank scale and ILS needles.

  The MRM shoot cue tests the steering dot against the launch circle the Real HUD draws (the F-16's ASEC 6° under
  the gun cross, the F-35I's 4° under the boresight, the F-15's, Lavi's and Kurnass 2000's on the HUD centre), not
  the original's circle on the HUD centre, so SHOOT agrees with the picture (since 2026-11-02; `real_hud::mrm_circle`,
  `hud.gd` `real_mrm_inside`). The MiG-29's display draws no fixed circle and keeps the original's test.

  The bingo (the F-16's and the Kurnass 2000's FUEL cue) is the player's, as in the real jet: Extras "Real HUD bingo",
  500–5,000 lb in 500 lb steps, 1,500 lb by default (`Settings.bingo_lbs`).

  With Real the dive and height warnings follow the real jet too: the F-16's break X and its "PULL UP" / "ALTITUDE"
  voice (GAAF and CARA ALOW), the F-35I's "PULL UP", no voice for these on the F-15C; the Kurnass 2000 and the Lavi
  keep the game's Betty, and the original HUD's break X is not drawn (real-hud.md "Pull-up and break marks",
  real-betty.md).
- **Anti-aliasing / Terrain close up / Sky** (ours, Graphics → MORE, docs/rendering.md). Rendering only; the first choice of each is
  the look before.
  - Anti-aliasing: MSAA 4× (as before) / + FXAA / TAA (replaces MSAA) / FSR 2 (the temporal upscaler anti-aliases:
    FSR 2.2, MetalFX temporal on Metal; replaces MSAA and TAA).
  - Terrain close up: detail that follows the imagery within 1.5 km (coloured ground: patches toward a deeper /
    drier version of the photo's colour, grain and normal detail; grey pavement: a faint grain; water from
    terraintype.dat: none; centred noise, so colours from afar are the imagery's) and 16× anisotropic filtering.
  - Sky: Atmospheric = a clear-day sky (tuned single scattering plus a fitted multiple-scattering term: deep blue
    zenith, pale horizon, darker with altitude, golden to orange with a low sun, crisp sun disc with a narrow
    glare), the ambient light from a share of that sky and the sunlit ground's warm bounce in place of the
    original's ambient factor, an auto-exposure bounded to 1.25× either way (rendering.md §1.2), the haze over the
    ground in the horizon's colour (aerial perspective), thinner with the camera's altitude (0.3× the fog density
    at 5000 m), the sky grey in the rain, and the cloud layer's alpha stretched (0.3–0.9 → 0–1) so its clouds stand apart
    with clear sky between them (without the stretch: a grey veil), smoothed, and lit by the sun by day (warm toward
    a low sun, darker where thick; rendering.md §2), dark blue-grey at night. The original's cloud texture choice (one of six per
    mission, Cloud256_5 nearly overcast) is kept. The sky follows the time of day's sun (rendering.md §4); at night
    the gradient sky is drawn.
    Sky: Levant (2026-11-09, the look study's proposal 4) = the Atmospheric sky tuned
    toward a dusty Levant summer, as in the study's Epic Fury reference: a slightly deeper blue up high, the haze in
    a thinner layer (scale height 800 m) with its own long path near the horizon and a warm dust term, so a pale
    warm band lies low on the horizon, and the haze over the far land warm brown-grey (most of the fog's colour
    from the ground's bounce in place of the original's blue fog colours). Constants only, no frame cost
    (rendering.md §1.2 "Sky Levant").
- **Upscaling** (ours, Graphics → MORE, docs/rendering.md). Rendering only; the default is Native (the 3D scene at the window's
  resolution).
  - Quality renders the 3D scene at 0.77 of the window, Balanced at 0.67. MetalFX spatial scales it up (FSR 1 on
    other drivers); with Anti-aliasing FSR 2 the temporal upscaler does, and at Native it only anti-aliases.
  - The cockpit, HUD and MFDs stay at the window's resolution.
  - It frees GPU time for heavier effects. Balanced turns one-pixel 3D lines into dots.
- **Night lights** (ours, Graphics → MORE, docs/rendering.md §5). Rendering only; the default is Original.
  - Original: the original's light points, the `LT_` light sets drawn as one-pixel points (rendering.md §4).
  - Detailed: the light points glow. The home airbases (Ramat David, Ramon, Tel Nof) get their original light set at
    a night start. Every airbase has runway edge, threshold and end, approach, PAPI and blue taxiway lights, and sodium
    floodlights whose pools light its aprons and the jets on them (rendering.md §5 item 6; in Modern IAF a light near the
    eye is a small lamp on the ground). The towns have street
    lamps, lit windows and red obstruction lights on their towers, placed from setup's scenery buildings (rendering.md
    §5.1; the original lights only Damascus, by its `LT_` sets). Every jet carries red / green / white navigation lights and a white strobe (off once it is hit;
    on the cockpit-view model too), each a point as bright as its lamp at the distance (rendering.md §5 item 3). The night sky has
    stars and a moon.
  - The towns light the clouds from below (light pollution: the 7000 m layer and Clouds Volumetric glow dim orange
    over them), and seen from above the 7000 m layer opens into broken cloud (alpha range 0.6–1) so the lit towns
    show through its gaps (rendering.md §2).
  - Detailed moonlight: colour (0.24, 0.27, 0.34) from azimuth 140°, elevation 38°, ambient 0.3. The original's
    night light is (20, 20, 60) / 255 straight down with ambient 0.2.
- **Night vision** (ours, Graphics → MORE, docs/rendering.md §8). Rendering only; the default is Off.
  - Off: the original has no night vision.
  - Goggles: Shift+N in flight puts the goggles on and off: the 3D view turns green and image-intensified (automatic
    gain, halos around lights, grain), the HUD shows in its brightest green, the panel stays as it is. The tube follows
    the mission's year: none before 1972, Gen II, early Gen III from 1982, late Gen III from 1996 (rendering.md §8.1). A
    cockpit whose lighting does not suit goggles veils the picture; a view full of light washes it out bright and soft
    (§8.3).
- **Models** (ours, Graphics → MORE, [aircraft-models.md](aircraft-models.md)). Visual only; the default is Original.
  - Original: the 1998 aircraft models.
  - Detailed: our F-16D (built from the FlightGear F-16, GPL) for every F-16: the player's, the AI's, parked ones and
    the Reference viewer; and the FlightGear F-16's stores in place of 16 original stores on every jet, on the pylons
    and in flight, and the FlightGear MiG-21bis's and MiG-29 9-12's AA-2, AA-8, AA-10, AA-11 and MiG-29 tank
    (aircraft-models.md §5). The laser bombs are 41–47 % longer than the original's (the real
    proportions); the other stores have the original's length and axis. The F-16's 370 and 300 gal tanks are the IAF
    tanks' medium grey (aircraft-models.md §5).
    The F-15 becomes the FlightGear F-15C (GPL-2.0-only) where setup could download and convert it
    (aircraft-models.md §6): grey with IAF roundels, its speed brake and hook shown also shut.
    Every MiG-29 becomes the FlightGear MiG-29 9-12 (GPL-3.0; aircraft-models.md §7), repainted as a Syrian jet
    (two-tone grey, the Syrian roundel and fin flag), our pylons on the original's stations.
- **"F-15 version" (Baz (F-15C) / Ra'am (F-15I))** (ours, Extras; [f15i.md](f15i.md), aircraft-models.md §6.7).
  The default is Baz. With Ra'am every F-15 (the player's, the AI's, parked ones) is drawn as the F-15I setup made
  from the FlightGear F-15 (two seats, conformal tanks, 69 Squadron's desert camouflage), also with Models on
  Original, and flies as today's F-15I (the user's choice of 2026-11-02). Where the F-15I has no public figure the
  F-15E's is used, labelled F-15E in f15i.md and the data comments (the user's decision 2). Without the model file
  (setup offline) the look stays the F-15C's; the rest applies.
  - flight data: the "F-15I" row whatever the Flight data setting says (real-aircraft.md §3.1): 2 × F100-PW-229
    (58,320 lbf), 37,000 lb with the CFTs (F-15E), 22,665 lb of fuel (F-15E), 81,000 lb maximum (F-15E), ceiling
    60,000 ft (F-15E); the CFTs' drag, the stall speed and g +8.1 / −2.0 from the F-15E flight manual; the wave drag
    fitted to the F-15E's Mach 2.0 at altitude with the CFTs;
  - radar: with Weapon data Real 104 km (the APG-70I), not the Baz's 135 km; the AI's F-15s see 30.8 NM instead of
    the 40 NM every AI jet has; the mode table stays the F-15's;
  - gun: 500 rounds with Weapon data Real (F-15E), not 940;
  - weapons: the Arming screen also lists the Python 5 (two per wing pylon; Weapon data Real), the GBU-31(V)3
    (`BLU109`) and the GBU-31 (Mk 84), each on seven stations 2–8 (wing pylons, the CFT stations and the centreline),
    the GBU-28 (2 / 5 / 8), the GBU-39 (four to a rack on 2, 4, 5, 6, 8) and the SPICE 1000 (`SPICE1`, wing pylons
    2 / 8), whatever Extras "Weapons" says; the original's items stay;
  - targeting pod: a built-in one (the Sharpshooter Israel bought for its F-15Is; f15i.md §3), so a laser bomb brings
    up the FLIR page and the laser guides the GBU-28; the original's F-15 has no pod;
  - engine: with Better physics' engine spool, the -229's own times (under 4 s idle to maximum afterburner), not the
    -220's;
  - the Arming screen shows its own front-view art with the conformal tanks (the front view of the Ra'am setup's
    `models` step makes for Modern IAF, `assets/converted/own/planes/f15i/arm_front.png`, f15i.md §7.1) and the Ra'am's weights
    (base 59,734 lb, max 81,000 lb);
  - the TSD calls the selected F-15 "F-15I"; the info line shows RAAM; the Jet list's F15 button reads F-15I (Hebrew
    רעם); the Reference screen's F-15 guide is guides/f15i.md;
  - the Real HUD (Extras HUD on Real) is the F-15E's, not the F-15A/C's (TO 1F-15E-1, labelled F-15E: the F-15I's
    own HUD software is open; real-hud.md "F-15E (F-15I Ra'am)"), its allowable-g window showing the jet's +8.1, and
    the Real view fits its 28° × 21° field;
  - the livery: the inner fins' black bands painted out and the nose numbers blue, as the photos show, and the
    camouflage in flat paint (FS 3xxxx colours; f15i.md §7).
  - Stores, gun, wingtips, eye and wheel height come from the original's helpers. The detailed model brings its own
    hinge lines, its afterburner position at its nozzle's exit, and closed gear doors shown while the gear is up.
  - The detailed F-16s sit 3.0° nose up on their wheels, as the real jet does (its nose oleo at its static
    compression); the flight model holds the jet level on the ground, so only the drawn model turns, about the main
    wheels, easing back to level in 0.6 s after lift-off (aircraft-models.md §1.1).
- **Rolling wheels** (ours, Graphics → MORE; [part-animation.md](part-animation.md) §2.2). Visual only; the default
  is Original.
  - Original: the wheels of a flown aircraft never turn. The flight model's part callback hides the wheel frames
    (ids 0x21–0x26), and the shipped aircraft models have none: each wheel is part of its gear leg's mesh.
  - Rolling: on the ground, the wheels of a model with separate wheel frames turn at the ground speed over their
    radius; in the air they hold their angle. Only the F-35I has such frames (WheelsA–C); the original models and the
    detailed F-16D carry their wheels in the leg meshes, so their wheels stand still.
- **Terrain imagery** (ours, Graphics → MORE, docs/imagery.md): one row per region (Israel / outside Israel), default "Original".
  - Original: the 1998 ground texture everywhere.
  - Ours, with a converted modern layer (Sentinel-2 10 m outside Israel, Survey of Israel 2015 2 m in Israel at
    2.5 m per pixel, each in 1998 or modern colours; later SPOT 5): the layer replaces the original's ground texture
    only on land in its region. It never covers water, the game's airbases (their footprint: runways, taxiways,
    aprons, shelters and building clusters plus 150 m; imagery.md §3) or the original's target insets (level 0–2). The Israel layer does replace the original's level-3 (9.9 m) cover of Israel.
  - Heights, terrain types and missions stay the original's. The converted layers' credits (CC BY) roll with the
    credits on Quit (docs/credits.md).
  - Data only via `tools/setup-cli.sh --imagery …` (off by default).

- **Water** (ours, Graphics → MORE, docs/rendering.md §1.3). Rendering only; the default is Original (the photo's water, shaded flat).
  - Detailed: the sea and lakes get moving waves, ripples and wind patches, the sun's glint (a sparkling glitter path)
    and the sky's reflection with Fresnel.
  - Water is the generated open sea plus the photo's blue-green pixels inside terraintype.dat's water within ≈ 12 km
    of the camera.
- **Ground textures** (ours, Graphics → MORE, docs/rendering.md §1.4). Rendering only; the default is Original (the imagery, with the
  close up's noise when that is on).
  - ambientCG: within 300 m of the camera, CC0 photo textures (asphalt, concrete, sand, gravel, grass, soil, rock)
    modulate the imagery's colour, with their normal and roughness. The imagery's colour picks the texture per pixel.
  - Since 2026-11-09 also, with ambientCG: the same texture at 8 times its size farther out (colour only, to a
    0.6–1.5 m pixel footprint), and a macro tint of ±8 % over ≈ 300 m and 1.2 km on all the ground (rendering.md
    §1.4).
  - New content: the textures are third-party (ambientCG, CC0), downloaded by setup, not part of the 1998 game.
- **Colour grading** (ours, Graphics → MORE, docs/rendering.md §1.9; 2026-11-09). Rendering only; the default is
  Original (the photo lit as it is). Natural: the imagery's albedo toward a real ground's reflectance (bright ground
  darkened most), a little contrast and saturation after the tone mapper, and with the Atmospheric sky an exposure
  target for the darker ground. Modern IAF keeps Original.
- **Roads** (ours, Graphics → MORE, docs/rendering.md §1.8). Rendering only; the default is Original (the imagery's own roads).
  - Detailed: within 1.5 km of the camera, OpenStreetMap's roads drawn on the ground (asphalt or dirt, at the road's
    width) where the imagery is too coarse to show them; over the Survey 2 m photo only the narrow streets and tracks.
    Up close the lane markings (white dashes, yellow edges, a dual carriageway's white median lines; a narrow median
    paved) and the railways (a ballast bed, sleepers and rails).
  - Detailed with Night lights Detailed: lamps along the roads tagged lit and the main roads in towns (§5.1 there),
    outside Israel the streets of towns too; switched in flight, they come or go at once.
  - New content: the road layer is third-party (OpenStreetMap, ODbL), made by setup, credited as the map's roads.
- **Scenery** (ours, Graphics → MORE, docs/scenery.md). The default is Off (the flat photo, as the original: it has no generic
  buildings or trees).
  - On (or Detailed: the same with richer facades and roof clutter, scenery.md §3.3): buildings and trees generated
    by setup from open data (OpenStreetMap, Microsoft building footprints, building heights, tree canopy) stand on
    the Survey of Israel 2 m photo, only where that photo is shown. They are solid: the jet, rounds, bombs, missiles
    and sensors meet roofs and treetops. A jet (the AI's too) meeting a roof or a tree top crashes at any speed;
    bombs, missiles and rockets damage the building they hit (scenery.md §4).
  - No scenery stands on an original place (mission units, airbases). A mission can make a building a target; it
    stays, only its damage shows.
  - New content: the data and the wall textures (ambientCG, CC0) are third-party, downloaded by setup; the tree
    models, the facades (wall colours, windows, shutters, loggias, AC units) and the roof clutter (solar water
    heaters, tanks, stair heads) are our own.
  - Far towns (Graphics → MORE, under Scenery; default Full, every building to the scenery's 4.5 km): Light draws a
    dense town's buildings beyond the near model's 2.5 km only when they are 15 m tall or 1000 m² and up, and
    ends the trees at 1.2 km instead of 2 km, for less GPU time over large towns (scenery.md §3.1). A Modern IAF
    enhancement (modern-iaf/docs/shared.md).
  - Building colours (Graphics → MORE, under Far towns; default Photo, 2026-11-09, the look study's proposal 2;
    Modern IAF's profile picks Palette): Palette keeps every wall in its own palette colour (Jerusalem stone, white
    and beige plaster, grey concrete) at any distance, where Photo gives On's walls the photo's colour and fades
    Detailed's to it from 700 m. It warms the walls toward cream and lights them brighter (gain 0.7, cap 0.7 for 0.5
    and 0.45), so a low sun lights them cream; it gives On the same palette as Detailed; and it lifts the light flat
    roofs (the white coating) and the gabled roofs (clay) out of the photo's grey far away (scenery.md §3.4).
  - Town labels (Extras; default Off, 2026-11-09, the look study's proposal 3; Modern IAF's Graphics row, On by
    default): each city's and town's name over the view at its place within 25 km, from OpenStreetMap's places, in the
    game's language, under the HUD and the panel (scenery.md §3.5). The original draws no place names in the view.
  - Wall shading (2026-11-09, the look study's proposal 5; always with Scenery): a wall turned away from the sun takes
    less of the sky's light, so a block's sunlit and shaded walls differ (scenery.md §3.4).
  - Shadow reach (Graphics → MORE; default Original, 2026-11-09, the look study's proposal 5; Modern IAF's Graphics
    row "Long shadows", on by default): Far draws the sun's shadows to 2.5 km instead of 400 m and lets the near
    buildings cast them, so a town's blocks shade their streets (rendering.md §3.1). The original's shadow method
    is not used either way; Original keeps our renderer's 400 m.
- **Particle effects** (ours, Graphics → MORE, docs/rendering.md §6). Rendering only; the default is Original (the soft billboards and the
  trail ribbons).
  - Detailed: explosions, smoke and missile trails are GPU particles. Each original spawn keeps its time, place,
    speed, width and life; a fireball becomes rolling fire, sparks and dark smoke within the same spot and life.
  - Detailed: a missile or rocket trail becomes one continuous smoke trail that widens, drifts and fades over 20 s
    (the original's lasts 3.5 s; up close a real motor's width and translucency, at range the original's width), with a white-hot motor flame and a small light in place of the glow sprite. Both
    stop at the real motor's burnout (the original draws them for the whole flight); the flight itself is unchanged.
  - New content with Detailed: contrails above 9000 m, a heat haze behind each engine, and condensation on the jets
    (wingtip streamers and the LEX sheet in high-G turns, the vapour cone near Mach 1 low down, wing vapour;
    docs/rendering.md §6). These replace the original wingtip vortex ribbons.
- **Rain** (ours, Graphics → MORE, docs/rendering.md §10). Rendering only; the default is Off (the original has no
  weather).
  - Light / Heavy: falling rain around the camera, drops on the canopy in the cockpit views that the airflow drives up
    the glass, wet darker ground with puddles on the Detailed airbases' pavement, a shorter visibility (about 15 km /
    6 km) under a grey overcast and a dimmer sun.
  - The rain falls from a cloud deck with a base and a top (Light 800–3000 m, Heavy 450–5500 m above the ground,
    rendering.md §10.1): inside it dense fog (150 m) and no falling rain; above it a clear sky, full sun and the deck
    as a white floor to the horizon that hides the ground (with Clouds Volumetric, the raymarched deck). Under the
    overcast the original's 7000 m cloud layer is hidden.
  - The flight, the sensors and the AI are unchanged: the fog hides the ground, not the radar or HUD targets.
  - A mission's own weather (ours: misc `weather`, set in the mission editor or Mission Creator Better: Clear / Light
    rain / Heavy rain / Random) wins over Light / Heavy; Off keeps every flight dry. The originals have no weather,
    so they rain at the switch's level (rendering.md §10).
- **Clouds** (ours, Graphics → MORE, docs/rendering.md §2.1). Rendering only; the default is Original (the 1998 flat
  cloud layer of Graphics TEXTURED SKY, unchanged).
  - Volumetric: raymarched clouds in place of the flat layer, lit by the sun and the sky by the time of day: scattered
    fair-weather cumulus (base 1200 m, top 2500 m above the ground) when dry, the rain's deck in the rain; the jet can
    fly through them; the towns light them from below at night (Night lights Detailed). For strong GPUs (5–8 ms on an
    Iris Xe at 1080p; rendering.md §2.2); greyed out without a
    RenderingDevice (the Compatibility renderer).
- **Airbases** (ours, Graphics → MORE, docs/rendering.md §7). Rendering only; the default is Original (the 1998 imagery's painted
  runways).
  - Detailed: within 28 km of the camera (faded from 20 km),
    the nearest base's
    runways, taxiways and aprons get a procedural asphalt / concrete surface with ICAO markings sized to each runway:
    threshold stripes, designation numbers, centreline, touchdown zone and aiming point marks, edge lines, yellow
    chevrons before a displaced threshold, yellow taxi lines on the AI's taxi paths, tyre rubber, paving lanes and
    repairs, apron slabs.
  - Far away (2026-11-14) each runway's and taxiway's share of a pixel draws, so they stay visible to the fade's
    end; the runway asphalt is darker (80 % toward the dark tone), as the real runways read from the air.
  - The runway geometry comes from the 1998 art and iaf.ibx (`iaf-terrain airbases`); the flight model's runway
    surface stays terraintype.dat's.
  - Designation numbers: the runway's own heading over ten (Ramat David 03/21, 09/27, 15/33; Ramon 05/23). The 1998
    art paints a template (09/27, 15/33) whatever the heading (formats/ptt.md "Runway number fix"); Detailed covers it.
  - Bases the art shows only in the coarse imagery (Inshas, Ryak, Aman) get the AI's runway: 3000 × 45 m from 150 m
    behind the lineup point on RunwayNumber.

- **Model detail** (ours, Graphics → MORE, docs/rendering.md §9). Rendering only; the default is Original (the 1998
  textures alone).
  - ambientCG: up close (fading out from 40 to 120 m), the original models get CC0 surface detail over their own
    textures: painted metal on the stores and jets, worn steel on the vehicles, ships and hangar shells, concrete on the
    buildings, rubber on the tyres. Glass, the pilots and the airbases' flat pieces keep their
    look. Needs setup's download; without it the switch has no effect.

**Preferences → Devices**
- **Detent = MIL** (ours, under THROTTLE, off by default). Original: the throttle lever maps linearly. Ours, with the
  switch: "Set at lever" stores the lever position in its detent; the lever then maps piecewise so the detent is MIL
  (74), the next 3 points stay MIL, and the travel past them is afterburner from AB 1 (78) — joystick.gd
  `detent_map`, docs/controls.md §5.
- **Stick response** (ours, under FLIGHT CONTROLS, Linear by default). Original: the stick has a 25 % dead zone, then
  maps linearly to ±100. Ours, with "Soft centre": a 5 % dead zone on stick x / y and the rudder, then an expo curve
  0.4·in + 0.6·in³ on stick x / y; full deflection unchanged — joystick.gd `stick_curve`, docs/controls.md §5.
- **Throttle rocker** (ours, under RUDDER, Off by default). Original: four axes and no trim. Ours, with "Roll trim":
  a spring-centred 5th axis (Godot axis 4) moves a roll trim while held, 0.1 stick per second at full rocker (squared response); the
  flight model adds it to the stick in the roll command, up to the jet's trim authority (F-16 / F-16I 22 %, F-15 25 %,
  else full stick) — joystick.gd `rocker`, `Aircraft::trim_roll`, docs/controls.md §5.2.
  The row shows only when the joystick's HID descriptor lists a 5th axis (unknown on Windows: shown).
- **Alt + Left / Right** (ours, always on): the same roll trim from the keyboard. Both keys
  are free in the original table. The flight-info line shows the trim ("TRIM L 2.4%") and the external model's
  ailerons show it.

**Preferences → Graphics**
- **VSYNC** (ours): a check in the empty strip left of DEFAULT, default on.

**Pilot guides** (shown only for a record that has a guide, `docs/guides/<dir>.md`; no Extras row): the Reference
screen gets a **PILOT GUIDE** button and view, with an Open PDF link when the guide's PDF was made — front-end.md
§14, reference.gd.

**Modern IAF's theatre in the original game** (ours, a developer switch: the environment variable
`IAF_THEATRE=<name>`; no Extras row): `Settings.theatre_dir()` streams `converted/terrain/<name>` instead of the
converted map.ptt. Original: the 1998 theatre. Ours, with the switch: e.g. Modern IAF's UTM theatre `israel` (built by
`iaf-sim terrain`), for screenshots and checks of the sim's terrain; a theatre with its own frame (`crs` in its
`meta.json`) turns off the imagery layers, `terraintype.dat` (all ground is land) and World scale Real's base move,
and missions still start at their 1998 positions, so it is flown free with `--at` — modern-iaf/docs/terrain.md §6. Such a
theatre's own `airbases.json` (`Settings.airbases_file()`) is what Detailed airbases then draws: Modern IAF's real
bases.

**Mission editor** (ours, a separate tool: `./mission-editor`; no Extras row): forks an original mission into
`user://missions/`, edits its units, routes, flights, wind, time and briefing, and flies it from the editor; the
debrief returns to the editor — mission-editor.md. The original has only the Mission Creator (front-end.md §19).
- **A flight that takes off on a rule** (ours, missions flown from the editor only): the Scenario tab's "Flight takes
  off" writes trigger op 40, which the exe does not have, on the flight's leader. The game runs op 40 only while
  `Settings.mission_files_override` is set (the editor's Fly); then the flight's take-off, held by its take-off
  waypoint's planned time of 1e7 s, starts at once (`Autopilot::release_takeoff`). No original holds op 40 or such a
  time (Rust test `originals_round_trip`), so the originals fly as before — mission-editor.md §18.6.

## 3. Original quirks we keep on purpose (decided)
Original and ours behave the same in each of these.
- **Sea west of Suez:** the sea west of Suez (and the Nile delta / Western desert) is one flat plane at −557 m in
  map.ptt; ships there sit at −557 m. Kept as the original for now — **to revisit** (docs/status.md).
- **Sounds:** the touchdown, screech and extinguisher play at the speech volume (sound.md §2).
- **Cyprus:** marked as water in terraintype.dat, so landing there destroys the jet (kept: it lies outside the area
  you fly in).
- **Runway numbers:** upright but wrong numbers (template 09/27, copies of 15/33).
- **In-flight menu and boxes** (front-end.md §16):
  - while a message box hides the On-The-Fly menu, a press where a menu item lies still acts on that item;
  - the Yes / No / Cancel render box labels its third button NO;
  - the in-flight boxes freeze the flight in single player, the mission-end boxes too.
- **Mission 223 "Tumble Down", the T-72 column (t720–t724):** event 18 (the player within 30 km of t722) jumps each
  tank to its motion entry 2, a 10 s Hover whose next entry is itself, so the column never takes its paths (entry 3,
  "second1".."second5") and stands still while it fires. The exe keys and follows the entries the same way
  (`FUN_004c3a10` → `FUN_004a5250`, the end timer `FUN_004a58a0`; docs/mission-runtime.md §3.4).
- **F-16 / Lavi spin:** they never spin in the original (the deep stall is a Physics option).
- **The F-15s on the 6-DoF flight model** (Physics option) buffet, depart, spin and recover by their flight manuals
  (modern-iaf/docs/flight-model.md §9.28).
- **Flight model:** everything listed as "not changed by better physics" in flight-model.md §10.
- **Weapons** (weapons.md):
  - Shift+[ / Shift+] cycle forward like [ / ];
  - the IR seeker and the gun rounds take friendly units too;
  - the gun rounds can step over the 25 m hit sphere;
  - the limited-heat (580) gate is a ±60° bearing test (tail aspect plays no part);
  - the LCOS integrates with dt 0.15 at a 0.05 s gate;
  - with the gear handle down, Tab needs Safety off;
  - running out of ammo gives no message or sound;
  - radar damage leaves the semi-active (610) missiles' guidance on (`FUN_004adb20` never calls `FUN_00458130`),
    while every track change drops it (weapons.md §11.4).
- **EO camera** (mfd.md):
  - zooming during a slew jumps the picture (the rates change, the slew start is kept);
  - the FLIR gimbal marker is mirrored left / right (x = 66 − 56u as the code);
  - I does not toggle;
  - a TV weapon before launch never locks on the key release.
