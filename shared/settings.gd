# Persistent player preferences (autoload "Settings"), saved to user://settings.cfg.
extends Node

## The HUD DAY / AUTO BRT / NIGHT switch's positions (hud_brt_switch).
enum { HUD_DAY, HUD_AUTO, HUD_NIGHT }
const PATH := "user://settings.cfg"
## The blackbox (terrain_view.gd _record): one file per flight, flight-<date>_<time>-m<mission>.jsonl, the newest
## BLACKBOX_KEEP kept; the debrief screen exports the last one (blackbox_file, this session's).
const BLACKBOX_DIR := "user://flights"
const SCREENSHOT_DIR := "user://screenshots"
const BLACKBOX_KEEP := 10
var blackbox_file := ""
## A scripted real render (a movie take) set this: the window's close request is logged and left unanswered, so the
## take runs to its end.
var ignore_close := false
## "Better physics" (Preferences > Physics), id -> label, in page order: the flight-model options
## (ids of iaf_flight::BetterPhysics::OPTIONS, docs/flight-model.md §10), then fixes of original
## gameplay bugs outside the flight model (docs/damage.md). All off = the original. Stored in the
## [physics] section as bp_<id>.
const BETTER := {
	"flight_path_hold": "Flight-path hold (neutral stick)",
	"force_angles": "Forces at current AoA / sideslip",
	"start_lift": "Air start without jolt",
	"start_rpm": "Air start with engine spooled up",
	"start_alpha": "Air start trimmed",
	"landing_limits": "Real landing limits (sink, tail strike)",
	"spin_fixes": "Realistic spins",
	"fbw_departure": "Fly-by-wire deep stall",
	"lift_rate_floor": "Low-speed lift rate fix",
	"low_speed_roll": "No reversed roll at low speed",
	"no_nose_wheel_lift": "No nose-wheel lift quirk",
	"ground_effect": "Ground effect",
	"ground_idle": "Real idle thrust on the ground (taxi speed)",
	"brake_pitch": "Nose dips under braking",
	"asymmetric_stores": "Unbalanced stores roll the jet",
	"wind": "Wind and turbulence",
	"engine_spool": "Engine spool-up per real engine",
	"fix_fall_heading": "Falling jets keep their heading",
	"fix_skill_damage": "No tougher enemies on easy AI levels",
	"fix_lock_threat": "Locked enemies know who locked them",
	"fix_stores_weight": "Stores weight fix",
	"fix_bomb_burst": "Bombs burst at the ground",
	"fix_ghost_collision": "No collisions with hidden units / wrecks",
}
## "Better cockpit" (Extras page, one switch: Original / Better; docs/cockpit.md "Better cockpit"): id -> label, the
## cockpit improvements it turns on. Each one also has its own flag (cockpit_items, on by default), stored in the
## [cockpit] section as bc_<id>.
const BETTER_COCKPIT := {
	"turning_compass": "Turning panel compass / HSI",
	"aoa_indexer": "AoA indexer lights",
	"standby_instruments": "Live painted instruments",
	"warning_lamps": "Warning lamps for every failure",
	"engine_rpm": "RPM gauge from the engine's real RPM",
	"engine_temp": "Engine temperature gauge",
	"throttle_ab": "Throttle gauge shows the afterburner stages",
	"fuel_total": "Fuel gauge with the drop tanks, live fuel counter",
	"panel_clock": "Panel clock shows the mission time",
	"crisp_mfd": "Crisp MFD pages",
	"dials_by_label": "Gauges on their labelled dials",
	"ar_nws_lights": "AR/NWS lamp shows nose-wheel steering",
	"smooth_needles": "Needles follow with an instrument's lag",
	"metric_gauges": "Metric units on the MiGs' Russian dials",
	"uua": "MiG-29 AoA / g meter",
	"radar_alt": "MiG-29 radar altimeter",
	"rsbn_counter": "MiG-23 range counter shows the waypoint distance",
	"spo15": "MiG-23 SPO-15 warning lamps",
	"pnp_bars": "MiG-23 HSI bars follow the ILS",
	"hyd_gauge": "MiG-23 hydraulic pressure gauge",
}
## Stored preferences by config section: the original pages, then our own options (Extras tab).
const PREFS := {
	"sound": ["mute", "music_volume", "engine_volume", "sfx_volume", "speech_volume"],
	"graphics":
	[
		"terrain_detail",
		"object_detail",
		"visual_effects",
		"smoke_trails",
		"textured_sky",
		"shadows",
		"external_stores",
		"vsync",
		"hud_brightness",
		"hud_brt_switch",
		"mfd_brightness"
	],
	"devices":
	["flight_controls", "rudder", "throttle", "joy_axes", "throttle_detent", "stick_response", "rocker_trim"],
	"gameplay":
	[
		"no_wind",
		"no_blackouts",
		"no_spins",
		"no_stalls",
		"easy_landing",
		"easy_aiming",
		"no_malfunctions",
		"ai_level",
		"invulnerable",
		"no_crashes",
		"unlimited_ammo",
		"unlimited_fuel",
		"flight_data",
		"weapon_data",
		"language",
		"show_info",
		"blackbox",
		"hud_ladder",
		"hud_style",
		"hud_view",
		"bingo_lbs",
		"show_all_keys",
		"fullscreen",
		"monitor_views",
		"imagery_israel",
		"imagery_outside",
		"antialiasing",
		"terrain_closeup",
		"sky",
		"colour_grading",
		"upscaling",
		"night_lights",
		"water",
		"f35i_slot",
		"harm_targets",
		"models",
		"model_detail",
		"rolling_wheels",
		"particle_effects",
		"rain",
		"clouds",
		"airbases",
		"ground_textures",
		"ground_roads",
		"scenery",
		"scenery_far",
		"building_palette",
		"shadow_reach",
		"town_labels",
		"cd_launcher",
		"update_mode",
		"wheel_scroll",
		"better_cockpit",
		"better_mc",
		"rwr_search",
		"briefing_map",
		"night_vision",
		"world_scale",
		"f16_variant",
		"f15_variant",
		"modern_weapons",
		"bomb_release",
		"real_mfds",
		"cockpit_3d",
		"extra_sounds",
		"real_betty",
		"flight_model"
	],
}

## Flight data: "original" (Jane's IAF 1998 numbers) or "real" (corrected real-world data for every flyable jet,
## docs/real-aircraft.md).
var flight_data := "original"
## Weapon data: "original" (the 1998 numbers of the bdb Weapons table and weapons.ibx) or "real"
## (public real-world data per weapon, docs/real-weapons.md). Separate from the flight data.
var weapon_data := "original"
## HARM targets: "original" (the HARM sensor's own scan, docs/mfd.md "HARM (10)") or "rwr" (ours: the RWR's active
## emitters inside its cone, docs/deviations.md).
var harm_targets := "original"
## Briefing language: "en" or "he" (Hebrew only when the Hebrew pack is installed).
var language := "en"

## Ours, the F-15I's display frame (cockpit.gd mpd; docs/f15i.md §4.2): on; off, its displays lit and blank. Not saved.
var mpd_frame := true
## Ours, the F-15I WSO's voice (modern-iaf/flight/wso.gd; modern-iaf/docs/sound.md §3.2): on (approved A202, 21 December
## 2026). Not saved.
var wso_voice := true

## --- Original preferences (docs/front-end.md §12), original defaults (FUN_004f0750) ---------
## Sound page. The master volume is not stored (the original sets the Windows mixer).
var mute := false
var music_volume := 1.0
var engine_volume := 0.8
var sfx_volume := 1.0
var speech_volume := 1.0
## Graphics page: the defaults the original's hardware detection gives a top-tier machine (FUN_00402510 /
## FUN_00402330; docs/deviations.md): TERRAIN DETAIL (det − 1) · 0.25 = 1.0 (the ctor's 0.75 before it).
var terrain_detail := 1.0
## The HUD symbols' day brightness, 0..1 (Modern IAF, hud_daylight): the F-16's SYM wheel (cockpit_controls) and the key
## Change HUD colour set it; stored like a physical knob's position, with no Preferences row. The original game never
## reads it.
var hud_brightness := 1.0
## The F-16's HUD DAY / AUTO BRT / NIGHT switch (Modern IAF, hud_daylight; the HUD remote control panel on the right
## console, cockpit_controls): HUD_DAY the day range at any hour, HUD_AUTO following the sun, HUD_NIGHT the night
## range. Stored like the switch's position, with no Preferences row. The original game never reads it.
var hud_brt_switch := HUD_AUTO
## The 3D cockpit's displays' brightness, 0.1..1 (Modern IAF, cockpit_controls): the F-35I's MFD BRT knob sets it
## (command 216); stored like a physical knob's position, with no Preferences row. The original game never reads it.
var mfd_brightness := 1.0
var object_detail := 1.0
var visual_effects := 1.0
var smoke_trails := true
var textured_sky := true
var shadows := true
var external_stores := true
## Devices page: 1 = joystick / pedals, 0 = keyboard.
var flight_controls := 1
var rudder := 0
var throttle := 0
## Ours (no page; settings.cfg [devices]): the Godot axis numbers of the original's DirectInput lX (stick x),
## lY (stick y), lZ (throttle) and lRz (rudder), docs/controls.md §5.2.
var joy_axes := [0, 1, 2, 3]
## Gameplay page. ai_level: 0 Rookie, 1 Normal, 2 Expert.
var no_wind := false
var no_blackouts := false
var no_spins := false
var no_stalls := false
var easy_landing := true
var easy_aiming := false
var no_malfunctions := false
var ai_level := 1
var invulnerable := false
var no_crashes := false
var unlimited_ammo := false
var unlimited_fuel := false
## Preferences page shown when the screen opens (DAT_0083b8b4: zero = Sound on the first visit,
## then the last page used; not saved).
var pref_page := "Sound"
## "Better physics" (Preferences > Physics): BETTER id -> on.
var better := {}
## Our flight-info line at the bottom left (not in the original); Ctrl+F12 toggles it.
var show_info := true
## Blackbox: the flight recorder user://flights/flight-<date>_<time>-m<mission>.jsonl, the newest BLACKBOX_KEEP kept.
var blackbox := true
## HUD pitch ladder: "original" (v1.1: 12 px/deg hung on the flight path marker, docs/cockpit.md) or
## "conformal" (ours: rungs projected through the camera, on the world's horizon).
var hud_ladder := "original"
## HUD symbology: "original" (the 1998 HUD) or "real" (ours: an F-16 Block 30/40 style HUD from public references,
## iaf_avionics::real_hud; docs/cockpit.md "Real HUD").
var hud_style := "original"
## Real HUD view: "original" (the 50° cockpit view) or "real" (ours: with the Real HUD, the cockpit view widens so
## the HUD glass spans the jet's real HUD field of view; cockpit.gd focal_length, docs/real-hud.md "Real view").
var hud_view := "original"
## Bingo fuel (lb, ours): the Real HUD's FUEL cue below it (the F-16, the Kurnass 2000); the real pilot sets it.
var bingo_lbs := 1500
## Keyboard page: false = the original list (92 records); true (ours) also lists the hidden records
## (stick, rudder, RPM ± 5, pans, cheats, screen capture) so they can be rebound, e.g. on keyboards without a numpad.
var show_all_keys := false
## Window (ours, Extras page): false = a framed window, true = full screen (no window frame).
var fullscreen := false
## Modern IAF's other monitors (Preferences → Monitors, a row per monitor; modern-iaf/docs/cockpit.md §9): {monitor
## (0 the first the system lists): "mfds", "map", "outside" or "span" (IafMonitors.modes)}, a monitor not in it Off
## (modern-iaf/flight/monitor_window.gd). Each row is the setting "monitor_<n>" (_get, _set). Never changed in place:
## _set makes a new one (the defaults keep theirs).
var monitor_views := {}
## VSync (ours, on the Graphics page): frames in step with the display (no tearing, frame rate capped).
var vsync := true
## Terrain imagery per region (ours, Extras page; docs/imagery.md): "original" or a converted layer
## (terrain/imagery_layers.gd), e.g. "sentinel2" / "sentinel2_modern" outside Israel.
var imagery_israel := "original"
var imagery_outside := "original"
## Ours (Devices page): the throttle lever's detent (raw 0..100) that maps to MIL; −1 = off, the original's linear
## lever.
var throttle_detent := -1
## Ours (Devices page "Stick response"): "linear" = the original's stick, "soft" = a 5 % dead zone and an expo curve
## (joystick.gd `stick_curve`).
var stick_response := "linear"
## Ours (Devices page "Throttle rocker"): false = the original's four axes, true = the rocker on a 5th axis trims roll
## (joystick.gd `rocker`).
var rocker_trim := false
## Render options for high resolutions (ours, Extras page; docs/rendering.md, terrain/render_options.gd):
## anti-aliasing "msaa4" (as before) / "msaa4_fxaa" / "taa" (TAA instead of MSAA) / "temporal" (the temporal upscaler
## anti-aliases: FSR 2.2, MetalFX temporal on Metal; at the Upscaling row's scale); the terrain close up (detail
## texture, normal detail, 16× anisotropic filtering); the sky "original" (gradient) or "atmospheric" (physical
## scattering, sun disc) or "levant" (the same, tuned toward a dusty Levant summer).
var antialiasing := "msaa4"
var terrain_closeup := false
var sky := "original"
## Colour grading (ours, Graphics → MORE; docs/rendering.md §1.9, terrain/render_options.gd): "original" (the photo
## lit as it is) or "natural" (the photo's albedo toward a real ground's reflectance, a little contrast and saturation
## after the tone mapper, the auto-exposure taken from the ground).
var colour_grading := "original"
## Upscaling: "off" (native), "quality" (3D at 0.77 of the window) or "balanced" (0.67); MetalFX spatial on Metal, FSR 1
## on other drivers, or the temporal upscaler with anti-aliasing "temporal".
var upscaling := "off"
## Night lights (ours, Extras page; docs/rendering.md §5): "original" (the LT_ light sets as 1-px points) or
## "detailed" (glowing lights, the home airbases lit, the jets' navigation lights and strobes, stars, a moon,
## moonlight).
var night_lights := "original"
## Night vision (ours, Graphics → MORE; docs/rendering.md §8): Shift+N puts on / takes off the goggles (a green
## image-intensified 3D view under the cockpit).
var night_vision := false
## Water (ours, Graphics → MORE; docs/rendering.md §1.3): false = the original flat-shaded water, true = waves, sun
## glint and sky reflection.
var water := false
## Models (ours, Extras page; docs/aircraft-models.md): "original" (the 1998 models) or "detailed" (our detailed
## models where there is one, util/gltf.gd DETAILED: the F-16D; visual only).
var models := "original"
## F-16 (ours, Extras page; docs/f16i.md): "barak" (the game's early-1990s F-16D) or "sufa" (the IAF's F-16I
## Block 52+ with conformal fuel tanks: flight data, radar, model, arming art and weapons). Every F-16 in a mission,
## the player's and the AI's, follows it.
var f16_variant := "barak"
## F-15 (ours, Extras page; docs/f15i.md): "baz" (the game's F-15C) or "raam" (the IAF's F-15I Ra'am with conformal
## fuel tanks: flight data, radar, gun, weapons, arming art and the model setup makes). Every F-15 in a mission, the
## player's and the AI's, follows it.
var f15_variant := "baz"
## Weapons (ours, Extras page; docs/weapons.md §13): false = the original 1998 arming lists; true = the modern weapons
## (shared/weapons/modern_weapons.gd) also on every jet a public source shows carrying them. The F-16I Sufa and the
## F-35I always have theirs.
var modern_weapons := false
## Model detail (ours, Graphics → MORE; docs/rendering.md §9, util/model_detail.gd): "original" or
## "ambientcg" (the original models with fine CC0 surface detail up close: painted metal, rubber, concrete). Read when a
## model loads.
var model_detail := "original"
## Rolling wheels (ours, Graphics → MORE; docs/part-animation.md §2.2): false = the wheels stand still, as on the
## original; true = the wheels of a model with separate wheel frames (the F-35I) roll with the ground speed.
var rolling_wheels := false
## Effects (ours, Graphics → MORE; docs/rendering.md §6, mission/gpu_fx.gd): false = the original
## billboards and ribbons; true = GPU particle explosions, smoke, missile trails, contrails, engine heat haze and
## condensation on the jets (mission/vapour_fx.gd).
var particle_effects := false
## Rain (ours, Graphics → MORE; docs/rendering.md §10, terrain/weather.gd): "off" (the original: no weather, whatever
## the mission says), "light" or "heavy" (falling rain, drops on the canopy, wet ground, a shorter visibility). A
## mission with a weather of its own (flight_weather) rains at that instead; the others at this level.
var rain := "off"
## Clouds (ours, Graphics → MORE; docs/rendering.md §2.1, terrain/volumetric_clouds.gd): "original" (the 1998 flat layer
## of TEXTURED SKY) or "volumetric" (raymarched cumulus, and the rain's deck in the rain; for strong GPUs).
var clouds := "original"
## Airbases (ours, Graphics → MORE; docs/rendering.md §7, terrain/airbases.gd): "original" (the 1998 imagery) or
## "detailed" (near the ground, a procedural runway, taxiway and apron surface with markings; visual only).
var airbases := "original"
## Ground textures (ours, Graphics → MORE; docs/rendering.md §1.4, terrain/ground_textures.gd): "original" (the close
## up's noise, the procedural pavement) or "ambientcg" (CC0 asphalt, concrete, sand, gravel, grass, soil and rock
## textures near the camera; downloaded by setup, else the row's choice is greyed out and the look stays Original).
var ground_textures := "original"
## Roads (ours, Graphics → MORE; docs/rendering.md §1.8, terrain/ground_roads.gd): "original" (the imagery's own) or
## "detailed" (OpenStreetMap's roads drawn on the ground near the camera where the imagery is too coarse to show them,
## and with Night lights Detailed lamps along the lit roads). Needs setup's road layer (docs/scenery.md §6).
var ground_roads := "original"
## Scenery (ours, Graphics → MORE; docs/scenery.md §3, terrain/scenery.gd): "off", "on" (buildings and trees over the
## Survey 2 m photo) or "detailed" (the same with the facades, the streets' occlusion and the roof clutter, §3.3);
## only with setup's scenery and a Survey 2 m layer as the Israel imagery, else it stays off.
var scenery := "off"
## Far towns (ours, Graphics → MORE; docs/scenery.md §3.1): "full" (every building to the scenery's far end) or
## "light" (beyond the near model's 2.5 km a dense town keeps its tall and large buildings only: cheaper, the low
## houses show from 2.5 km in).
var scenery_far := "full"
## Building colours (ours, Graphics → MORE; docs/scenery.md §3.4): false = Photo (the walls fade to the photo's colour
## far away), true = Palette (every wall keeps its own palette colour, warmed toward cream and lit brighter, the light
## flat and gabled roofs lifted out of the photo's grey).
var building_palette := false
## Shadow reach (ours, Graphics → MORE; docs/rendering.md §3.1): "original" (the sun's shadows to 400 m from the
## camera) or "far" (to 2.5 km: the towns' buildings cast shadows on the streets below a flying jet; the first split
## stays 40 m, the cockpit's own 4 m).
var shadow_reach := "original"
## Town labels (ours, Extras page; docs/scenery.md §3.5, terrain/town_labels.gd): the towns' names over the view at
## their places. Needs the places setup's scenery step writes.
var town_labels := false
## Updates on start (ours; Modern IAF's Preferences → Updates, the Extras page; docs/release.md §7): a release
## bundle looks for a newer nightly, and both games, in a bundle and in the checkout, for setup steps to run again.
## "ask" (a dialog with Update / Later), "always" (downloads and runs them without asking) or "never" (no check).
var update_mode := "ask"
## Set by the front end's Update for a setup that changed (shared/util/updater.gd): the wizard runs at once.
var setup_update := false
## CD launcher (ours, Extras page; docs/front-end.md §18.1): the CD's autorun poster (Jauto.exe) before the main menu.
var cd_launcher := false
## Mouse wheel (ours, Extras page; docs/front-end.md §12.9): "regular" (wheel down scrolls down) or "natural"
## (reversed, as on macOS trackpads). The wheel scrolls a list or text by its scroll arrows' step.
var wheel_scroll := "regular"
var _pan_rest := 0.0  # the trackpad pan not yet turned into a step
var _zoom_rest := 0.0  # zoom_steps': the trackpad pan not yet turned into a step
var _zoom_dir := 0  # zoom_steps': the last step's sign
var _zoom_ms := -100000  # zoom_steps': when the last step was taken (ms)
var _airframes := {}  # airframe_def's: id -> the resolved definition
var _airframe_ids := {}  # airframe_id's: type code -> id, for the switches _airframe_ids_for
var _airframe_ids_for := []
## Better cockpit (ours, Extras page): false = the original cockpit; true = the BETTER_COCKPIT items whose own flag
## (cockpit_items: id -> on) is on.
var better_cockpit := false
var cockpit_items := {}
## Mission Creator: Better (ours, Extras page; docs/front-end.md §19.4): false = the original screen; true = its WIND
## and FROM combos, whose wind FLY writes into mission 0x29a.
var better_mc := false
## RWR: Real (ours, Extras page; docs/rwr.md §7): the RWR also shows the SAM / AAA radars searching the jet.
var rwr_search := false
## Briefing map (ours, Extras page; docs/front-end.md "Modern map"): "original" (the 1998 map) or "modern" (the
## cities at their real places on the TSD / briefing / mission editor map, menu/tsd_map.gd; the OpenStreetMap map
## there and on the cockpit's TSD and ground map, `cockpit_extra`).
var briefing_map := "original"
## Bomb release (ours, Extras page; docs/weapons.md §9.10): "original" (one store per ripple tick, FUN_0053b680's
## station order) or "real" (the real stores management: SGL / PAIRS, the quantity in release pulses).
var bomb_release := "original"
## MFDs (ours, Extras page; docs/mfd.md §9): "original" (the 1998 pages) or "real" (the F-16D Barak's real head-down
## formats, in green; with them Modern IAF's RWR symbols and ADI ball, `cockpit_extra`). The F-16I Sufa always draws
## them, in colour (`real_mfd`).
var real_mfds := "original"
## Cockpit (ours, Extras page; docs/cockpit.md "3D cockpit"): "original" (the 1998 2D panel) or "3d" (a 3D cockpit
## with our live displays and HUD, cockpit/cockpit3d.gd): the FlightGear F-16's front cockpit for the Barak and the
## Sufa, ours for the F-35I.
## Read at mission load.
var cockpit_3d := "original"
## Extra sounds (ours, Extras page; docs/sound.md §7): "original" or "modern": Modern IAF's own effect clips
## (sim_sounds) for the effect codes they cover, the original's for the rest. Read when a flight's sound table loads.
var extra_sounds := "original"
## Real Betty (ours, Extras page; docs/real-betty.md §7): "original" or "modern": Modern IAF's voices: Betty's calls per
## real jet (flight_sounds.gd REAL_BETTY) and its tower phrases, keyed, every base's tower talking (radio.gd).
var real_betty := "original"
## Flight model (ours, Physics page; docs/deviations.md §2): "original" or "6dof": the player's modern jet (its
## aircraft definition's `sixdof`) flies Modern IAF's 6-DoF from the sim's own data (sixdof_data). Read at mission load.
var flight_model := "original"
## World scale (ours, Extras page; docs/world-scale.md): "original" (the models at their Present scale, ×2 for
## the jets) or "real" (true size, model_scale). Read at mission load.
var world_scale := "original"
## Key bindings changed on the Controls page (docs/controls.md): {record index: [key, joystick
## button]}, key = DIK | modifier << 16; records not listed keep the original default. Stored in the
## [keys] section as r<index> = [key, button].
var key_bindings := {}
## Mission picked in the front end (briefing id, e.g. 311), -1 = free flight.
var mission_id := -1
## Aircraft picked on the Jet list (original ids, FUN_00509d60): 0 F-15, 1 F-16, 2 F-4E,
## 3 F-4 2000, 4 Lavi, 5 Kfir, 6 Mirage; -1 = the mission's own jet (missions not started from the Jet list).
var jet_id := -1
## Ours (Extras): the Jet list id whose button flies the F-35I instead (docs/f35i.md); -1 = off (the original's list).
var f35i_slot := -1
## The player's route as set on the TSD ([Vector2 world]); empty = the mission's own.
var route_override: Array = []
## The Mission Creator's state (the exe's global record DAT_0083ca10, docs/formats/mcr.md; IafMcr's Dictionary):
## zeroed when the MC screen opens, read by the mission 0x29a it builds (Replay builds it again).
var mc := {}
## Mission 0x29a as FLY built it from `mc` ([{name, data}], IafMcr.build); MissionRuntime.mission_files(0x29a) reads it.
var mc_files: Array = []
## The mission editor's Fly (fly_edited, docs/mission-editor.md), run time only: the edited mission's files ([{name,
## data}], the main file first, then its base missions), which MissionRuntime.mission_files gives for any id while set;
## its briefing ({en, he} plain text, the TSD's), the flight to select on the TSD (1..4, 0 the default), and the user://
## file the editor reopens after.
var mission_files_override: Array = []
var briefing_override := {}
var return_to_editor := false
var editor_flight := 0
var editor_file := ""
## The edited mission's year while it flies (0 = none; mission-editor.md §12).
var editor_year := 0.0


## The year the flight is set in: the edited mission's own, else the original's by its id (mission_year.rs
## default_year: 1967, 1973, 1982 or 1998).
func mission_year() -> float:
	if return_to_editor and editor_year > 0.0:
		return editor_year
	if not ClassDB.class_exists("IafMissionEdit"):
		return 1998.0
	return float(ClassDB.class_call_static("IafMissionEdit", "default_year", mission_id))


## Flight picked on the TSD (1..4 = Alpha..Delta; Fly / double-click makes its leader the player);
## 0 = the mission's default flight (mission_runtime.gd player_flight()).
var player_flight := 0
## Pylon loads the Arming screen put on the aircraft of each flight (docs/front-end.md §15):
## {Arming table slot 1..10 (MissionRuntime.flight_slots): [[weapon id, count] × 9]}; a flight not listed keeps the
## mission's own. Cleared when a mission loads.
var arm_loadouts := {}
## Ours, Modern IAF: the player's loadout hangs the conformal tanks (the F-15C's station 0).
var arm_cft := false
## Ours (docs/weapons.md §13.2): the GPS bombs' pre-planned targets set on the briefing TSD, {flight number: {station
## 0..8: [world x, world y]}}; a station not listed takes the route's target waypoint. Cleared when a mission loads.
var gps_targets := {}
## Result of the last flight for the debrief screen: {passed, headline, notes} and what the pilot records
## keep {result, bonus, kills, losses} (mission_runtime.gd debrief_text()); empty = none.
var debrief := {}
## The pilot logged in on the Pilot Records screen (FUN_0051d940, not saved): id (DAT_0083b814, -1 none),
## name (DAT_0083b834), callsign (DAT_0083b848) and rank (DAT_0083b820, from the pilot's score).
var pilot_id := -1
var pilot_name := ""
var pilot_callsign := ""
var pilot_rank := ""


## Tests and captures run with IAF_DEFAULT_SETTINGS=1: defaults only, the player's settings file
## is neither read nor written.
func isolated() -> bool:
	# Spaces and quotes dropped: cmd's `set IAF_DEFAULT_SETTINGS=1 && …` keeps the space before `&&`.
	return OS.get_environment("IAF_DEFAULT_SETTINGS").strip_edges().lstrip("\"'").rstrip("\"'") == "1"


func _init() -> void:
	_install_log()
	_use_bundled_tools()
	for id in BETTER:
		better[id] = false
	for id in BETTER_COCKPIT:
		cockpit_items[id] = true


func _ready() -> void:
	load("res://shared/util/gltf.gd").read_airframe_models()  # on the main thread (gltf.gd says why)
	add_child(preload("res://shared/audio/sound_device.gd").new())
	# The original defaults, for the DEFAULT button (§12.2).
	for section in PREFS:
		for key in PREFS[section]:
			_defaults[key] = get(key)
	if isolated():
		# Test windows must never take the player's keyboard focus.
		get_window().unfocusable = true
		_log_startup()
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		read_config(cfg)
	if language == "he" and not hebrew_available():
		language = "en"
	if _drop_hidpi_override():
		return
	_log_startup()
	apply_display()
	_update_splash()
	_set_icon()


## The original icon (setup: iaf-convert icon) for compositors / desktops that take the window icon.
func _set_icon() -> void:
	var icon := converted("icon.png")
	if FileAccess.file_exists(icon):
		DisplayServer.set_icon(Image.load_from_file(icon))


## The game log's first lines (docs/logs.md): the build, the machine, this log file and the settings changed from the
## defaults, so a log sent in names everything needed to reproduce it.
func _log_startup() -> void:
	var info = ClassDB.instantiate("IafInfo") if ClassDB.class_exists("IafInfo") else null
	var mem: Dictionary = OS.get_memory_info()
	var win := get_window()
	print(
		(
			"%s %s | Godot %s | %s %s, %s, %d cores, %d GB RAM"
			% [
				ProjectSettings.get_setting("application/config/name"),
				info.commit() if info != null else "(no extension)",
				Engine.get_version_info().string,
				OS.get_name(),
				OS.get_version_alias() if OS.get_version_alias() != "" else OS.get_version(),
				OS.get_processor_name(),
				OS.get_processor_count(),
				int(mem.get("physical", 0) / 1073741824.0 + 0.5)
			]
		)
	)
	print(
		(
			"gpu: %s (%s), %s %s | window %s, scale %.2f, dpi %d"
			% [
				RenderingServer.get_video_adapter_name(),
				RenderingServer.get_video_adapter_vendor(),
				RenderingServer.get_current_rendering_method(),
				RenderingServer.get_video_adapter_api_version(),
				win.size,
				win.content_scale_factor,
				DisplayServer.screen_get_dpi(win.current_screen)
			]
		)
	)
	# "Dummy" on a player's computer: no sound device at the start, and Godot looks for one at a start only.
	print("sound driver: %s" % AudioServer.get_driver_name())
	var log_path: String = ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log")
	# The game's own log (a --log-file run writes elsewhere; Godot does not show scripts that argument).
	print(
		"game log: %s | assets: %s | version %s" % [ProjectSettings.globalize_path(log_path), assets_dir(), version()]
	)
	print("settings changed from the defaults: %s" % [changed_settings()])


## The preferences that differ from the defaults, {key: value}, plus the Physics switches on (`physics`) and the
## Better cockpit items off (`cockpit_off`); only the settings the game has (has_setting).
func changed_settings() -> Dictionary:
	var out := {}
	for key in _defaults:
		if get(key) != _defaults[key] and has_setting(key):
			out[key] = get(key)
	var on := better.keys().filter(func(id): return better[id])
	if not on.is_empty() and has_setting("better"):
		out["physics"] = on
	var off := cockpit_items.keys().filter(func(id): return not cockpit_items[id])
	if not off.is_empty() and has_setting("cockpit_items"):
		out["cockpit_off"] = off
	return out


## True for a setting this game has: the logs (changed_settings, the recorder) print only those. The original game:
## every one; Modern IAF answers for its own (sim_settings.gd).
func has_setting(_key: String) -> bool:
	return true


## {key: value} of `keys` this game has (has_setting).
func settings_of(keys: Array) -> Dictionary:
	var out := {}
	for k in keys:
		if has_setting(k):
			out[k] = get(k)
	return out


var _applied_fullscreen := false
var _applied_vsync = null  # null: not applied yet


## The boot splash (project.godot: the English back0) follows the language: Godot reads override.cfg
## next to project.godot before drawing it, so in Hebrew it points at the Hebrew CD's back0 (setup
## --hebrew-iso; the Hebrew v1.1 patch itself put the English one back, docs/packs.md). A release bundle has no
## splash from the CDs (project.godot's .template line) and a folder it does not write.
func _update_splash() -> void:
	if isolated() or bundled():
		return
	var he_splash := "res://../assets/converted/menu_he/img/back0.png"
	var he := language == "he" and FileAccess.file_exists(ProjectSettings.globalize_path(he_splash))
	_set_override("application", "boot_splash/image", he_splash if he else null)


## Sets `key` of res://override.cfg (null: removes it; no key left: no file). Godot reads the file next to
## project.godot at start-up, before the window opens.
func _set_override(section: String, key: String, value: Variant) -> void:
	var path := ProjectSettings.globalize_path("res://override.cfg")
	var cfg := ConfigFile.new()
	cfg.load(path)
	if value != null:
		cfg.set_value(section, key, value)
	elif cfg.has_section_key(section, key):
		cfg.erase_section_key(section, key)
		if cfg.has_section(section) and cfg.get_section_keys(section).is_empty():
			cfg.erase_section(section)
	if not cfg.get_sections().is_empty():
		cfg.save(path)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Clean-up, 2026-11-15 (delete after 2026-12-31, once every Mac that ran the 14 Nov build has started once): from
## 14 to 15 Nov (eec79eaf) the game turned hiDPI off on a Mac's 1× monitor beside a Retina screen, writing
## display/window/dpi/allow_hidpi=false into res://override.cfg; the cockpit came out soft there (the 3D view at the
## upscaler's 0.77 of the monitor's pixels, no longer of twice them), and the user chose the earlier look (hiDPI on: the
## game renders at the Retina scale and macOS halves it). A start-up that finds that line removes it, the rest of the
## file kept, and restarts once (Godot read the file before the window opened). True: restarting.
func _drop_hidpi_override() -> bool:
	var args := OS.get_cmdline_args()
	if (
		DisplayServer.get_name() == "headless"
		or "-s" in args
		or "--script" in args
		or "--guide-shots" in OS.get_cmdline_user_args()
		or bundled()
	):
		return false
	if not drop_hidpi_line(ProjectSettings.globalize_path("res://override.cfg")):
		return false
	var user := OS.get_cmdline_user_args()
	if "--hidpi-restart" in user:  # once
		return false
	print("display: the hiDPI-off line removed from override.cfg, restarting")
	# Godot keeps --path out of get_cmdline_args (it changes to that folder), so it is given again.
	var again := PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + args
	OS.set_restart_on_exit(true, again + PackedStringArray(["--"]) + user + PackedStringArray(["--hidpi-restart"]))
	restarting = true
	get_tree().quit()
	return true


## True while the game quits to restart without the hiDPI-off line (_drop_hidpi_override): the rest of the start-up
## is skipped.
var restarting := false


## Removes the line display/window/dpi/allow_hidpi=false from the override file at `path` (no key left: no file); true
## when it was there.
static func drop_hidpi_line(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or cfg.get_value("display", "window/dpi/allow_hidpi", true) != false:
		return false
	cfg.erase_section_key("display", "window/dpi/allow_hidpi")
	if cfg.get_section_keys("display").is_empty():
		cfg.erase_section("display")
	if cfg.get_sections().is_empty():
		DirAccess.remove_absolute(path)
	else:
		cfg.save(path)
	return true


## The command that starts the setup wizard: ./setup, on Windows .\setup.ps1 (tools/windows/launch.ps1); in a
## release bundle the game started with --setup (setup_asked).
static func setup_command() -> String:
	if bundled():
		match OS.get_name():
			"macOS":
				return (
					'open -a "%s" --args --setup'
					% OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
				)
			"Windows":
				return "Setup.cmd"
			_:
				return "./setup"
	return ".\\setup.ps1" if OS.get_name() == "Windows" else "./setup"


## True when the game was started with --setup: its setup wizard opens (a release bundle's way to run setup again).
static func setup_asked() -> bool:
	return "--setup" in OS.get_cmdline_args() or "--setup" in OS.get_cmdline_user_args()


## Display settings that act at once (VSync, full screen).
func apply_display() -> void:
	# Only on a change, so a window made full screen by hand (macOS green button) is left alone. Deferred:
	# save() runs inside a click handler (the "Save changes?" box), and macOS resizes the window at once,
	# which freed the box mid-signal and crashed.
	if fullscreen != _applied_fullscreen:
		_applied_fullscreen = fullscreen
		DisplayServer.window_set_mode.call_deferred(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		)
	# Off = uncapped: Mailbox (no tearing) where the platform offers it (Wayland has no Disabled mode),
	# else Disabled. Only on a change too: setting the mode rebuilds the swapchain, and save() runs in flight
	# (the SYM wheel's every step, Ctrl+F12).
	if vsync == _applied_vsync:
		return
	_applied_vsync = vsync
	if vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	elif DisplayServer.get_name() == "Wayland":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


## A monitor's row (Preferences → Monitors, modern-iaf/flight/monitor_window.gd): "monitor_<n>" the mode of monitor n
## in monitor_views, "off" when not in it.
func _get(property: StringName) -> Variant:
	var m := monitor_of(property)
	return null if m < 0 else monitor_views.get(m, "off")


func _set(property: StringName, value: Variant) -> bool:
	var m := monitor_of(property)
	if m < 0:
		return false
	var views := monitor_views.duplicate()
	views.erase(m)
	if value is String and value in IafMonitors.modes():
		views[m] = value
	monitor_views = views
	return true


## The monitors' choices read from `cfg` (`views` its monitor_views): IafMonitors.migrate, the valid ones; with none,
## the earlier single "Second screen" and its "Monitor" (-1: the first monitor other than the primary one, `primary`).
static func views_of(cfg: ConfigFile, views: Dictionary, primary: int) -> Dictionary:
	var old = cfg.get_value("gameplay", "second_screen", "off")
	var at = cfg.get_value("gameplay", "second_screen_monitor", -1)
	return IafMonitors.migrate(views, str(old), at if at is int else -1, primary)


static func monitor_of(property: StringName) -> int:
	var p := String(property)
	return int(p.substr(8)) if p.begins_with("monitor_") and p.substr(8).is_valid_int() else -1


func save() -> void:
	apply_display()
	if isolated():
		return
	_update_splash()
	write_config().save(PATH)


## The stored preferences as settings.cfg holds them; `values` (the Preferences working copy, for Export) overrides
## them.
func write_config(values := {}) -> ConfigFile:
	var cfg := ConfigFile.new()
	for section in PREFS:
		for key in PREFS[section]:
			cfg.set_value(section, key, values.get(key, get(key)))
	var bp: Dictionary = values.get("better", better)
	for id in BETTER:
		cfg.set_value("physics", "bp_" + id, bp[id])
	for id in BETTER_COCKPIT:
		cfg.set_value("cockpit", "bc_" + id, cockpit_items[id])
	var keys: Dictionary = values.get("key_bindings", key_bindings)
	for i in keys:
		cfg.set_value("keys", "r%d" % i, keys[i])
	return cfg


## Takes the stored preferences from a settings.cfg (values of the wrong type are ignored).
func read_config(cfg: ConfigFile) -> void:
	for section in PREFS:
		for key in PREFS[section]:
			var value = cfg.get_value(section, key, get(key))
			if typeof(value) == typeof(get(key)):
				set(key, value)
	for id in BETTER:
		var on = cfg.get_value("physics", "bp_" + id, false)
		if on is bool:
			better[id] = on
	for id in BETTER_COCKPIT:
		var on = cfg.get_value("cockpit", "bc_" + id, true)
		if on is bool:
			cockpit_items[id] = on
	key_bindings = {}
	if cfg.has_section("keys"):
		for k in cfg.get_section_keys("keys"):
			var v = cfg.get_value("keys", k)
			if k.begins_with("r") and k.substr(1).is_valid_int() and v is Array and v.size() == 2:
				key_bindings[int(k.substr(1))] = [
					null if v[0] == null else int(v[0]), null if v[1] == null else int(v[1])
				]
	monitor_views = views_of(cfg, monitor_views, DisplayServer.get_primary_screen())
	# The earlier on / off switch: Off is Never.
	if cfg.get_value("gameplay", "update_check", true) == false and not cfg.has_section_key("gameplay", "update_mode"):
		update_mode = "never"
	if update_mode not in ["ask", "always", "never"]:
		update_mode = "ask"
	# Ground textures and Model detail only with setup's download (docs/rendering.md §1.4, §9): a saved "ambientcg"
	# without it is Original.
	if ground_textures == "ambientcg" and not load("res://shared/terrain/ground_textures.gd").available():
		ground_textures = "original"
	if model_detail == "ambientcg" and not load("res://shared/util/model_detail.gd").available():
		model_detail = "original"
	# Scenery only with setup's files over a Survey 2 m layer (docs/scenery.md §3).
	var survey := imagery_israel in ["mapi2015", "mapi2015_modern"]
	if scenery not in ["off", "on", "detailed"]:
		scenery = "off"
	if scenery_far not in ["full", "light"]:
		scenery_far = "full"
	if (
		scenery != "off"
		and not ((survey or scenery_everywhere()) and load("res://shared/terrain/scenery.gd").available())
	):
		scenery = "off"


## The original default of a stored preference (the DEFAULT button, §12.2).
func default_value(key: String) -> Variant:
	return _defaults.get(key)


var _defaults := {}


## True when the "Better cockpit" switch and its item `id` (a BETTER_COCKPIT id) are both on.
func better_cockpit_on(id: String) -> bool:
	return better_cockpit and cockpit_items.get(id, false)


## The drawn scale of a model whose Present scale (bdb 0x65e) is `present` (docs/world-scale.md §3.2): `present`
## in Original; in Real 1:1 the true size 1, except a model that `keeps_present` (`keep`).
func model_scale(present: float, keep := false) -> float:
	return present if keep or world_scale != "real" else 1.0


## The multi-part layouts spread over a base or site: the bases' sign groups and the SA-5 site's cables.
const KEPT_LAYOUTS := ["signtlnf", "signrmon", "signrfid", "signdvid", "cabels"]


## A model that keeps its Present scale in Real 1:1 (docs/world-scale.md §3.2, §5): the ground layouts drawn on the
## base's ×2 picture (a light set LT_, a flat underlay: its Original height under `flat` m, KEPT_LAYOUTS), the
## effects (the cloud ×8, the crater ×7) and any ship not in SHIP_LENGTHS (bdb class 15, 16). Buildings, shelters and
## hangars are objects: true size.
static func keeps_present(path: String, raw_box: AABB, present: float, klass: int, flat: float) -> bool:
	var f := path.get_file().to_lower()
	return (
		f.begins_with("lt_")
		or f.get_basename() in KEPT_LAYOUTS
		or raw_box.size.y * present < flat
		or present >= 7.0
		or klass in [15, 16]
	)


## World scale Real 1:1: the ships' real hull lengths (m) by model (docs/world-scale.md §1.1): the Osa ("osa", and its
## light set LT_OSSA) 38.6 m, the small Osa ("smallosa", inferred: a Komar) 25.5 m, the Israeli missile boat ("satil",
## inferred: a Sa'ar 4.5) 61.7 m. Each model's hull runs its whole box.
const SHIP_LENGTHS := {"enmysp_h": 38.6, "lt_ossa": 38.6, "boat_h": 25.5, "isrlsp_h": 61.7}


## A ship's drawn scale in Real 1:1: its box's length to the real hull's; 0 for any other model or in Original.
func ship_scale(path: String, raw_box: AABB) -> float:
	var l: float = SHIP_LENGTHS.get(path.get_file().get_basename().to_lower(), 0.0)
	return l / maxf(raw_box.size.x, raw_box.size.z) if l > 0.0 and world_scale == "real" else 0.0


## Better physics "Wind and turbulence": the flight's tower wind [knots, from deg] (pick_wind), picked once per
## flight so the start, the AI, the tower and the taxi signs share the runway into the wind (docs/autopilot.md §2.4);
## [] with the switch off (the radio then picks at its start, as the original). terrain_view clears it at the end.
var flight_wind: Array = []
var _flight_wind_id := -1
## The training missions (basic 311–315, combat 321–326): the tower keeps their runway (their instructor markers and
## circuits are laid out for it); every one has a calm wind (misc 0x46a = 0), so they fly calm.
const TRAINING_MISSIONS := [311, 312, 313, 314, 315, 321, 322, 323, 324, 325, 326]


## FUN_00551320: the mission's wind [knots, from deg] from its misc: 0x46a of 0, 10, 15 or 20 kt as is, any other
## value a random one of those (rand() % 4); from: misc 0x474, or 0x46a itself above 60 (the pair stored swapped).
static func pick_wind(misc: Dictionary) -> Array:
	var w := int(misc.get("0x46a", 0))
	return [w if w in [0, 10, 15, 20] else [0, 10, 15, 20][randi() % 4], w if w > 60 else int(misc.get("0x474", 0))]


## Mission `id`'s tower wind with Better physics "Wind and turbulence" (`flight_wind`, picked from `misc` once per
## flight), and the bases the tower turns into it (IafBases.set_wind; none with the switch off, NO WIND, a calm or a
## training mission). Call after sync_bases.
func runway_wind(id: int, misc: Dictionary) -> Array:
	if not (better.get("wind", false) or OS.get_cmdline_user_args().has("--better")):
		flight_wind = []
	elif id != _flight_wind_id or flight_wind.is_empty():
		flight_wind = pick_wind(misc)
	_flight_wind_id = id
	var kt := 0.0 if flight_wind.is_empty() or no_wind or id in TRAINING_MISSIONS else float(flight_wind[0])
	if ClassDB.class_exists("IafBases"):
		IafBases.set_wind(kt, float(flight_wind[1]) if kt > 0.0 else 0.0, airbases_file(), own_dir())
	return flight_wind


## The flight's weather (ours, docs/rendering.md §10): "clear", "light" or "heavy" from the main file's misc `weather`
## (docs/formats/mis.md; the mission editor's and the Mission Creator's), "" for a mission without one (the originals:
## the Rain switch's level). "random" picks one of the three once per flight. terrain_view clears it at the end.
var flight_weather := ""
var _flight_weather_for := ""


## Mission `id`'s weather into `flight_weather` (MissionRuntime.mission_files, for the main file).
func mission_weather(id: int, misc: Dictionary) -> void:
	var w := String(misc.get("weather", ""))
	if w == "random":
		if _flight_weather_for != "%d random" % id:
			flight_weather = ["clear", "light", "heavy"][randi() % 3]
	else:
		flight_weather = w if w in ["clear", "light", "heavy"] else ""
	_flight_weather_for = "%d %s" % [id, w]


## The flight ended: the next one picks its wind and weather again, and no base stays turned.
func clear_runway_wind() -> void:
	flight_wind = []
	_flight_wind_id = -1
	flight_weather = ""
	_flight_weather_for = ""
	if ClassDB.class_exists("IafBases"):
		IafBases.set_wind(0.0, 0.0, airbases_file(), own_dir())


## World scale Real: every airbase at its real place (docs/world-scale.md §3.3). Sets up the extension's base moves
## for the current `world_scale` (once per change; the terrain, the mission data and the flight model read them) and
## returns true when the bases move.
var _bases_for := ""


func sync_bases() -> bool:
	if not ClassDB.class_exists("IafBases"):
		return false
	if _bases_for != world_scale:
		_bases_for = world_scale
		if not IafBases.setup(world_scale == "real", assets_dir(), own_dir()):
			push_warning("world scale real: the base data is missing (iaf.ibx, airbases.json): the bases stay")
	return IafBases.active()


## A world point (engine X, Y) moved with its base in World scale Real: [x, y, turn (deg, clockwise), scale, dz], or
## [] when it stays (Original, or away from every base).
func base_moved(x: float, y: float) -> PackedFloat64Array:
	return IafBases.map(x, y) if sync_bases() else PackedFloat64Array()


func real_data() -> bool:
	return flight_data == "real"


func real_weapons() -> bool:
	return weapon_data == "real"


## Ours: the aircraft definition (shared/extra/planes/<id>/airframe.json, docs/adding-a-plane.md "Modern planes") a jet
## of bdb type `type_code` flies as with the Extras switches; {} for a 1998 jet without one (its tables decide).
## Shared and read-only.
func airframe(type_code: int) -> Dictionary:
	return airframe_def(airframe_id(type_code))


## The definition id a jet of bdb type `type_code` flies as (the adapter, IafAirframe.id_for), "" for none.
func airframe_id(type_code: int) -> String:
	if _airframe_ids_for != [f16_variant, f15_variant]:
		_airframe_ids.clear()
		_airframe_ids_for = [f16_variant, f15_variant]
	if not _airframe_ids.has(type_code):
		_airframe_ids[type_code] = ClassDB.class_call_static(
			"IafAirframe", "id_for", type_code, f16_variant, f15_variant
		)
	return _airframe_ids[type_code]


## The resolved definition `id` (IafAirframe.definition: its base merged in), {} for none; read once.
func airframe_def(id: String) -> Dictionary:
	if id == "":
		return {}
	if not _airframes.has(id):
		var d: Dictionary = ClassDB.class_call_static("IafAirframe", "definition", id)
		d.make_read_only()
		_airframes[id] = d
	return _airframes[id]


## The name the cockpit tables key a cockpit dir (or a Real HUD key) on: the F-16's "f16", the F-4E's "phantom" … (the
## HUD's, MFD's and gauges' tables, the 3D cockpit's F-16 check): the dir's own name. Modern IAF's Settings map its own
## dirs to the family's (modern-iaf/docs/cockpit.md §4).
func cockpit_folder(dir: String) -> String:
	return dir.get_file()


## The F-16's real MFD formats (docs/mfd.md §9): its aircraft definition's mfd ("colour" on the Sufa, always), "green"
## on the Barak with MFDs on Real, "" the original pages. `cockpit` is the cockpit's directory name (the F-16's is
## "f16").
func real_mfd(cockpit: String) -> String:
	if cockpit != "f16":
		return ""
	var own: String = airframe(100).get("mfd", "")
	if own != "":
		return own
	return "green" if real_mfds == "real" else ""


## Ours: the original game's Extras copy of a cockpit file (converted/extras/cockpit, made by setup's extras step from
## Modern IAF's display data; docs/deviations.md), in place of the cockpit `folder`'s own `name`; "" = its own. Briefing
## map on Modern: the OpenStreetMap TSD map and its ground-map picture (map.json, isr.png) on every jet, and the
## front-end TSD's (tsd.json, menu/tsd.gd). The F-16's
## real MFDs (`real_mfd`): its RWR symbols (rwrsymb.png) and ADI ball (f16adi.png, the [LENHORIZON] ball).
func cockpit_extra(folder: String, name: String) -> String:
	var own := ""
	if name in ["map.json", "tsd.json", "isr.png"] and briefing_map == "modern":
		own = name
	elif name in ["rwrsymb.png", "f16adi.png"] and real_mfd(folder) != "":
		own = "adi.png" if name == "f16adi.png" else name
	if own == "":
		return ""
	var path := converted("extras/cockpit").path_join(own)
	return path if FileAccess.file_exists(path) else ""


## Scroll steps for a wheel or trackpad pan event (ours, the original has no wheel): +1 = one step down, -1 = up,
## 0 = none; "natural" reverses them. A pan adds up its delta.y (+ = down, as Godot's ScrollContainer reads it) and
## steps once per whole unit.
func wheel_steps(event: InputEvent) -> int:
	var n := 0
	if event is InputEventMouseButton and event.pressed:
		n = {MOUSE_BUTTON_WHEEL_DOWN: 1, MOUSE_BUTTON_WHEEL_UP: -1}.get(event.button_index, 0)
	elif event is InputEventPanGesture:
		_pan_rest += event.delta.y
		n = int(_pan_rest)  # ponytail: one step per pan unit; scale it if trackpads feel slow / fast
		_pan_rest -= n
	return -n if wheel_scroll == "natural" else n


## Ours: the gap (ms) that ends one scroll (zoom_steps).
const ZOOM_SETTLE_MS := 250


## Zoom steps for a wheel or trackpad event (ours; the cockpit's zoom and the orbit's distance in both games): +1 = in
## (the wheel up, in the system's scroll direction; a trackpad's pan the same way), -1 = out, 0 = none. A pan adds up
## its delta.y, one step per unit. One scroll zooms one way: a step against the last one taken less than
## ZOOM_SETTLE_MS before is dropped (the end of a scroll on macOS, its momentum and a wheel's bounce bring events of the
## other sign: the zoom turned back while the user kept scrolling one way, the Mac play test's P1 of 2026-11-11). The
## clamp at either end is the caller's.
func zoom_steps(event: InputEvent) -> int:
	var n := 0
	if event is InputEventMouseButton and event.pressed:
		n = {MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_DOWN: -1}.get(event.button_index, 0)
	elif event is InputEventPanGesture:
		_zoom_rest -= event.delta.y
		n = int(_zoom_rest)
		_zoom_rest -= n
	else:
		return 0
	if n == 0:
		return 0
	var now := Time.get_ticks_msec()
	if now - _zoom_ms < ZOOM_SETTLE_MS and signi(n) != _zoom_dir:
		_zoom_rest = 0.0
		return 0
	_zoom_ms = now  # a step taken: only these hold the direction, so a deliberate turn back zooms after ZOOM_SETTLE_MS
	_zoom_dir = signi(n)
	return n


## A scroll is zooming (zoom_steps' last step under ZOOM_SETTLE_MS ago): the cockpit's knobs leave the wheel to it.
func zoom_scrolling() -> bool:
	return Time.get_ticks_msec() - _zoom_ms < ZOOM_SETTLE_MS


## True when the Hebrew packs are installed and converted (menus: assets/converted/menu_he;
## see docs/packs.md).
func hebrew_available() -> bool:
	return DirAccess.dir_exists_absolute(converted("menu_he"))


## The file of the HUD's and displays' raster font `name` ("hud", "mfd", "key"; hud.gd load_original_font): the
## original's, converted by `iaf-convert fonts`. Modern IAF's Settings return its own (modern-iaf/docs/cockpit.md §5).
func hud_font_path(name: String) -> String:
	return converted("fonts/%s.fnt" % name)


## The shaped strings a display font keeps (Font.set_cache_capacity). Godot's default of 64 is fewer than the F-15I's
## three displays draw in one frame: past it every string is shaped again every frame (modern-iaf/docs/cockpit.md §5).
const FONT_STRINGS := 1024


## The vector font of the real display formats' text: "mono" the F-16's MFD formats and its 3D cockpit's small screens
## (f16_mfd.gd, cockpit3d_display.gd), "narrow" the F-35I's panoramic and standby displays (pcd.gd), "hud" the Real
## HUD's texts (hud.gd _gdi), "ui" the lettering over the world (town_labels.gd). Here the installed system fonts,
## bold (the Real HUD's: the GDI's Arial); Modern IAF's Settings return its own (modern-iaf/docs/cockpit.md §5).
func display_font(style: String) -> Font:
	if style == "hud":
		return load("res://shared/util/img.gd").arial()
	var f := SystemFont.new()
	f.font_names = (
		PackedStringArray(
			["Arial Narrow", "Liberation Sans Narrow", "DejaVu Sans Condensed", "Arial", "Liberation Sans"]
		)
		if style == "narrow"
		else (
			PackedStringArray(["Arial", "Liberation Sans", "DejaVu Sans", "Helvetica"])
			if style == "ui"
			else PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "Menlo", "Consolas", "Courier New"])
		)
	)
	f.font_weight = 600
	f.set_cache_capacity(FONT_STRINGS, 16)
	return f


## The assets folder: $IAF_ASSETS_DIR (tests: the setup wizard on a scratch folder); in the checkout <repo>/assets;
## in a release bundle the per-user data folder (data_folder()).
func assets_dir() -> String:
	if OS.get_environment("IAF_ASSETS_DIR") != "":
		return OS.get_environment("IAF_ASSETS_DIR")
	return data_folder() if bundled() else app_root().path_join("assets")


## True in a release bundle (an exported game, docs/release.md); false when run from the repo checkout.
static func bundled() -> bool:
	return OS.has_feature("template")


## True in a release bundle that ships setup's GDAL and curl (its tools/bin, tools/release/tools_env.sh): the setup
## wizards neither check nor list them (docs/release.md "The setup tools").
static func ships_tools() -> bool:
	return bundled() and DirAccess.dir_exists_absolute(app_root().path_join("tools/bin"))


## A release bundle's setup tools (GDAL, curl: tools/release/tools_env.sh) for the programs setup starts: their bin/
## first on the PATH, their data folders and CA bundle in the environment. Before any setup thread starts.
static func _use_bundled_tools() -> void:
	if not ships_tools():
		return
	var tools := app_root().path_join("tools")
	if OS.get_name() == "macOS":
		# A quarantined download (approved by right-click, Open) keeps the flag on the programs inside, which
		# Gatekeeper then stops when setup starts them: cleared on the app's own tools folder.
		OS.execute("xattr", ["-dr", "com.apple.quarantine", tools])
	var sep := ";" if OS.get_name() == "Windows" else ":"
	OS.set_environment("PATH", tools.path_join("bin") + sep + OS.get_environment("PATH"))
	OS.set_environment("GDAL_DATA", tools.path_join("share/gdal"))
	OS.set_environment("PROJ_DATA", tools.path_join("share/proj"))
	OS.set_environment("PROJ_LIB", tools.path_join("share/proj"))
	var cert := tools.path_join("ssl/cacert.pem")
	if FileAccess.file_exists(cert):
		OS.set_environment("CURL_CA_BUNDLE", cert)
		OS.set_environment("SSL_CERT_FILE", cert)


## The repo checkout's root; in a release bundle the folder that holds the same layout for the files read by path
## (setup, the Rust side: modern-iaf/data, shared/extra…): the game's own folder, Contents/Resources in the macOS app.
static func app_root() -> String:
	if not bundled():
		return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var exe := OS.get_executable_path().get_base_dir()
	return exe.path_join("../Resources").simplify_path() if OS.get_name() == "macOS" else exe


## The path on disk of `path` (res://, user:// or absolute), for the readers that open it by path (Rust, fonts,
## images): globalize_path, except a project file (res://) in a release bundle: the project's files are in the .pck,
## which globalize_path does not reach, so their copy under app_root() (docs/release.md).
static func disk_path(path: String) -> String:
	if not bundled() or not path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	if path.begins_with("res://shared/"):  # the shared/ link: beside the project, as in the checkout
		return app_root().path_join(path.trim_prefix("res://"))
	return app_root().path_join(project_folder()).path_join(path.trim_prefix("res://"))


## The project's folders that a release bundle's .pck leaves out (each holds a .gdignore, so Godot never imports
## them): the bundle has their copy on disk (tools/release/bundle.sh), which readable() reaches.
const LOOSE := ["res://data/", "res://branding/", "res://manuals/", "res://shared/extra/"]


## Opens a web address or a file in the system's program for it (every link and manual of both games). On Windows that
## program starts outside the game's folder, and a file of the game is opened as a copy, so it cannot keep a later
## update from replacing the folder (update::open_outside).
static func open_outside(target: String) -> void:
	var app: String = IafSetup.update_app_dir(OS.get_executable_path(), OS.get_name())
	if not IafSetup.update_open_outside(target, app):
		OS.shell_open(target)


## `path` as FileAccess, DirAccess, Image and the glTF reader open it: in a release bundle a file of the LOOSE folders
## is its copy on disk (disk_path); anything else is `path` itself. Every reader of those folders opens through here.
static func readable(path: String) -> String:
	if bundled():
		for loose in LOOSE:
			if path.begins_with(loose):
				return disk_path(path)
	return path


## The project's folder in the checkout: modern-iaf or iaf-reborn (static: the image decoders' worker threads ask).
static func project_folder() -> String:
	return "modern-iaf" if ProjectSettings.get_setting("application/config/name") == "Modern IAF" else "iaf-reborn"


## The per-user folder of a release bundle's data: ~/.local/share/IAF (or $XDG_DATA_HOME/IAF), ~/Library/Application
## Support/IAF, %LOCALAPPDATA%\IAF. It holds the default data folder (assets) and the player's choice (data-folder.txt).
static func data_home() -> String:
	if OS.get_environment("IAF_DATA_HOME") != "":  # tests, on every system
		return OS.get_environment("IAF_DATA_HOME")
	var local := OS.get_environment("LOCALAPPDATA") if OS.get_name() == "Windows" else ""
	return (local if local != "" else OS.get_data_dir()).path_join("IAF")


## A release bundle's data folder, shared by both games (as assets/ in the checkout): the one the player chose in
## setup (set_data_folder), else data_home()/assets. An update replaces the game's folder and keeps this one.
static func data_folder() -> String:
	var chosen := FileAccess.get_file_as_string(data_home().path_join("data-folder.txt")).strip_edges()
	return chosen if chosen != "" else data_home().path_join("assets")


## The game's own folder, which an update replaces (the .app on macOS): a release bundle's, "" in the checkout, whose
## data is in its assets/. $IAF_GAME_DIR (tests) names one.
static func game_folder() -> String:
	if OS.get_environment("IAF_GAME_DIR") != "":
		return OS.get_environment("IAF_GAME_DIR")
	return IafSetup.update_app_dir(OS.get_executable_path(), OS.get_name()) if bundled() else ""


## True when `path` is the game's own folder (game_folder) or inside it: an update or a new install replaces that
## folder, so it cannot hold the data (update::inside).
static func inside_game(path: String) -> bool:
	var game := game_folder()
	return game != "" and IafSetup.update_inside(path, game, OS.get_name())


## Makes `path` the data folder (setup's Change button); false when it is inside the game's folder or could not be
## saved.
static func set_data_folder(path: String) -> bool:
	if inside_game(path):
		return false
	DirAccess.make_dir_recursive_absolute(data_home())
	var f := FileAccess.open(data_home().path_join("data-folder.txt"), FileAccess.WRITE)
	return f != null and f.store_line(path)


## The version the front ends show (application/config/version): the tag in a release (v0.3.1), nightly-<date>-<hash>
## in a nightly (tools/release/bundle.sh writes it), "dev" in the checkout.
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


## The path of `rel` under assets/converted: every shared reader of converted data asks here, so Modern IAF's answer
## (modern-iaf/sim_settings.gd) lets through only its own data. A leading "converted/" is taken off (the data's own
## assets-relative paths, e.g. an aircraft definition's "cockpit"). The original game: assets/converted/<rel>.
func converted(rel: String) -> String:
	return assets_dir().path_join("converted").path_join(rel.trim_prefix("converted/"))


## True when the file `rel` under assets/converted exists: the availability probes ask here (ground_roads.gd), so
## Modern IAF's answer for the original's data is a quiet false, never a refused read.
func has_converted(rel: String) -> bool:
	return FileAccess.file_exists(converted(rel))


## True where the 1998 game's effects art is there to draw (the flares', chaff's, trails', afterburner's and gun's
## muzzle-flash sprites): the original game. Modern IAF draws its own (effect_art).
func original_art() -> bool:
	return true


## The effect sprite `rel` (a path under assets/converted: "planes/afterburn.png", "objects/missflr.png"): the
## converted original's where original_art(), else the resource layout's own, own_dir()/resource/3dobjects/<file>
## (Modern IAF's, drawn by `iaf-sim own`).
func effect_art(rel: String) -> String:
	if original_art():
		return converted(rel)
	return own_dir().path_join("resource/3dobjects").path_join(rel.get_file())


## True where the object database's counts are the real ones already (Modern IAF's, from its unit records): Weapon
## data Real keeps them rather than its per-type tables (real_weapons.gd gun_rounds). The original's bdb: false.
func real_bdb() -> bool:
	return false


## True where the player's jet starts with its master arm safe (player_weapons.gd master_arm; Modern IAF). The original
## has no master arm: false.
func starts_safe() -> bool:
	return false


## Ours: the radar's modern rules (docs/radar.md §9): STBY at power-on, no radiating with weight on wheels, an aircraft
## definition's radar.fcr (the real F-16 FCR and its keys). The 1998 game keeps the original's radar; Modern IAF says
## yes.
func modern_radar() -> bool:
	return false


## Ours: the F-16's modern MFDs (docs/mfd.md §9.6): the formats kept per master mode, the DMS and the sensor of
## interest, the formats with no game page (DTE, FLCS, BLANK, RESET), the HSD's settings, the SMS profiles, the
## targeting pod's track modes and the LASER ARM switch. The 1998 game keeps its Real MFDs as they are; Modern IAF says
## yes.
func modern_mfds() -> bool:
	return false


## Ours: the player's flight's AI wingmen fly under Modern IAF's AI (IafAi, crates/iaf-ai; modern-iaf/docs/ai-plan.md
## §6): taxi in order, the slots, the radio's commands, the landing in turn. The 1998 game keeps its brain (brain.gd);
## Modern IAF says yes.
func new_ai() -> bool:
	return false


## Ours: Modern IAF's countermeasures (modern-iaf/docs/ai-plan.md K8, K9): each seeker's own decoy chance
## (docs/real-weapons.md §2.3) and the jammers' burn-through on the radars (docs/ai.md §15.6). The 1998 game keeps its
## decoy rule and its jammer (docs/weapons.md §10); Modern IAF says yes.
func modern_ew() -> bool:
	return false


## Ours: the box that passes a waypoint has its northern edge too (docs/autopilot.md §2.2). The 1998 game's has none, so
## a take-off north of the first waypoint, flown away from it, passes it at any distance; Modern IAF says yes.
func closed_nav_box() -> bool:
	return false


## Ours: Modern IAF's proximity fuzes (docs/real-weapons.md §2.5): a physical missile bursts within its warhead's
## radius and is a dud before it arms. The 1998 game (and its Extras' physical missiles) keeps the burst at the closest
## pass; Modern IAF says yes.
func modern_fuzes() -> bool:
	return false


## The folders under assets/converted holding the aircraft descriptors (aircraft_model.gd: `<plane>/aircraft.json` and
## the index `aircraft.json`) and the menu missions (mission_runtime.gd: `missionlist.json` and the missions): the
## original's converted ones; Modern IAF's own (sim_settings.gd).
func planes_folder() -> String:
	return "planes"


func missions_folder() -> String:
	return "missions"


## The object database a mission without its own falls back on (the player type's default load and model scale):
## the original's default6_1.bdb; Modern IAF's sim.bdb.
func default_bdb() -> String:
	return "default6_1.bdb"


## The script of the flight's loading screen (terrain_view.gd; a Control with `progress` 0..1 and a static
## prefetch()): the original's menu art; Modern IAF's own (modern-iaf/flight/loading_screen.gd).
func loading_screen_scene() -> String:
	return "res://shared/terrain/loading_screen.gd"


## The original game's install (the ISO's files, setup's extract step): assets/install.
func install_dir() -> String:
	return assets_dir().path_join("install")


## The path of `rel` under the install: every shared reader of the install asks here, so Modern IAF's answer
## (modern-iaf/sim_settings.gd) refuses it. The original game: assets/install/<rel>.
func install(rel: String) -> String:
	return install_dir().path_join(rel)


## The root of the resource layout the flight model, the sounds, the weapons' motion, iaf.ibx, terraintype.dat, the
## time of day's colours (defcolorset.tcs) and the missions' score file are read from (resource/md,
## resource/soundfiles, resource/weaponsmotion, resource/missions/scores.ibx…): the install here; Modern IAF's own
## copy of that layout in its project (modern-iaf/sim_settings.gd).
func own_dir() -> String:
	return install_dir()


## The folder IafFlight.start loads a modern jet's 6-DoF from (Physics "Flight model" on 6-DoF): Modern IAF's own
## data (`iaf-sim fm`, assets/converted/own); "" with the row on Original, or when setup has not built that data (the
## original model flies, with a log line). IafFlight picks the jets (data_set::sixdof).
func sixdof_data() -> String:
	if flight_model != "6dof":
		return ""
	if not sixdof_built():
		print("Flight model 6-DoF: Modern IAF's data is not built (./modern-iaf-setup): the original model flies")
		return ""
	return converted("own")


## Physics "Flight model" can choose 6-DoF: Modern IAF's own flight data is built.
func sixdof_built() -> bool:
	return has_converted("own/resource/md/bd.ibx")


## Extras "Extra sounds" / "Real Betty": the folder of Modern IAF's own sound set (`iaf-sim own`,
## assets/converted/own/resource/soundfiles) when its file `file` is built, else "" (the rows read "Not built" and the
## game plays the original's). Modern IAF itself reads that set as its own (own_dir): "" there.
func sim_sounds(file := "soundprop.trx") -> String:
	var rel := "own/resource/soundfiles"
	if own_dir() == converted("own") or not has_converted(rel.path_join(file)):
		return ""
	return converted(rel)


## The flight-model name the player's jet `type` flies (PlayerAircraft.profile, IafFlight.start's section); "" = the
## converted aircraft descriptor's `fm_section` (the original game). Modern IAF answers from its own data
## (modern-iaf/sim_settings.gd).
func fm_section(_type: int) -> String:
	return ""


## Now as a file name's stamp: YYYY-MM-DD_HH-MM-SS, local (the recordings, the screenshots, Modern IAF's debriefs).
func file_stamp() -> String:
	return Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")


## The project's own node in the flight scene (terrain_view.gd `addon`, its child): null in the original game. IAF
## 2026's runs its training missions and its radio menu (modern-iaf/sim_settings.gd). `host` is the flight scene.
func flight_addon(_host: Node) -> Node:
	return null


## The flight addon's script, "" for none: TerrainPreload.prefetch_flight loads it on a loader thread (load_ahead), so
## its scripts compile there, not in a loading frame (0.3–1.4 s on the Iris Xe laptop, docs/rendering.md §1.6).
func flight_addon_script() -> String:
	return ""


## Starts loading `path` on a loader thread, once; loaded() takes it.
func load_ahead(path: String) -> void:
	if path != "" and not _ahead.has(path):
		ResourceLoader.load_threaded_request(path)
		_ahead.append(path)


## `path` loaded: load_ahead()'s load (waited for if still running), else loaded now.
func loaded(path: String) -> Resource:
	if _ahead.has(path):
		_ahead.erase(path)
		return ResourceLoader.load_threaded_get(path)
	return load(path)


var _ahead: Array[String] = []


## The enemy's skill (docs/ai.md §17): 0 low, 1 medium, 2 high; Modern IAF's is the active pilot's (sim_settings.gd).
func enemy_skill() -> int:
	return 1


## The player's own radio voice (modern-iaf/docs/sound.md §3.2): 0 a man's, 1 a woman's; Modern IAF's is the active
## pilot's (sim_settings.gd).
func radio_voice() -> int:
	return 0


## The flight recorder's format (docs/blackbox.schema.json `blackbox`): 1 here; Modern IAF's 2 adds the RPM and avionics
## columns (terrain_view.gd blackbox_columns).
func blackbox_version() -> int:
	return 1


## Any throttle command starts the engine (the original's rule, FUN_0059f7d0); Modern IAF's start is its own command.
func throttle_starts_engine() -> bool:
	return true


## A real flight's net (docs/radio.md §5): a wingman's "break" is said right after the line being said, and once the
## player's jet is destroyed the flight's net is no longer heard (Modern IAF's, sim_settings.gd). The original game
## plays its phrase queue in order.
func real_radio_net() -> bool:
	return false


## An ejection ends the sortie at once: every sound and the radio stop, the view stays outside, an `eject` event is
## recorded (IAF 2026, modern-iaf/docs/training.md §3.0); the original game's ejection sequence runs as it is.
func eject_ends_sortie() -> bool:
	return false


## The A-G pipper's freeze (Space held) ends at the ripple's end and when the HUD leaves the bomb modes. The original
## keeps it until Space is let go in a bomb mode (FUN_00456100): Modern IAF's (sim_settings.gd) only.
func ag_freeze_ends() -> bool:
	return false


## The talking towers' iaf.ibx sections (radio.gd), from the file's `sections`: [] for the original game's ten bases
## (radio.gd BASES, the first four talking). Modern IAF's: every base of its own iaf.ibx.
func tower_bases(_sections: Dictionary) -> Array:
	return []


## The theatre terrain.gd streams, under assets/: the original's map.ptt converted (`iaf-terrain theatre`). The
## environment variable IAF_THEATRE=<name> takes converted/terrain/<name> instead, e.g. Modern IAF's UTM theatre
## "israel" in the original game (modern-iaf/docs/terrain.md §6); the sim's own in its project (sim_settings.gd).
func theatre_dir() -> String:
	var t := OS.get_environment("IAF_THEATRE")
	return "converted/terrain".path_join(t if t != "" else "theatre")


## The scenery's folder under assets/converted (terrain/scenery.gd, docs/scenery.md): the original's; Modern IAF's
## beside its theatre, in its frame (modern-iaf/docs/scenery.md).
func scenery_dir() -> String:
	return "scenery"


## The road layer's folder under assets/converted (terrain/ground_roads.gd, docs/scenery.md §6).
func roads_dir() -> String:
	return "roads"


## The trees streamed beside the theatre in its frame (terrain.gd `extra`), under assets/: none in the original game.
func extra_theatres() -> Array:
	return []


## The road layers beside roads_dir(), in its frame, as converted() takes them (ground_roads.gd, IafRoads.add_dir).
func extra_road_dirs() -> Array:
	return []


## The scenery folders beside scenery_dir(), in its frame and keys, as converted() takes them (terrain/scenery.gd):
## none in the original game.
func extra_scenery_dirs() -> Array:
	return []


## The theatre's own 2 m photo is the Survey of Israel's levelled per sheet, the same pixel as the Imagery Israel
## layer Survey 2 m modern (render_options.gd warms its pale grey hills as for that layer): Modern IAF's theatre
## (modern-iaf/docs/terrain.md §4). The original game's own theatre has none.
func own_survey_photo() -> bool:
	return false


## The scenery stands wherever it has cells, whatever the imagery shown: Modern IAF (its theatre's ground is its own
## photo). The original game shows it over a Survey 2 m layer only (docs/scenery.md §3).
func scenery_everywhere() -> bool:
	return false


## Modern IAF's town look (look study A20, modern-iaf/docs/scenery.md §7): the buildings' roofs in the air photo's
## own colour and the walls by the photo around them (terrain/scenery.gd: the shaders with SCENERY_ORTHO; its data
## carries the ring colour on the walls: IafScenery.prepare colours 2, iaf_avionics::scenery::Colours::Ring), the road
## layer to terrain.gdshader's FAR_ROADS m on a coarser mask (ground_roads.gd). The original game: its own look.
func scenery_ortho() -> bool:
	return false


## The cockpit-view model drawn in its own world about the origin (cockpit_origin.gd): Modern IAF, whose flights go
## hundreds of km from their start, where the flight's float32 world rounds the cockpit to millimetres against the eye.
## The original game draws it in the flight's world (its jet stays within the 1998 theatre's few tens of km).
func cockpit_at_origin() -> bool:
	return false


## Ours, Modern IAF's bisect switch (sim_settings.gd SAFE, IAF_SAFE / `--safe`): true when the graphics feature `what`
## ("cockpit_origin", "glass", "hudglow", ...) is off for this run whatever the settings say. The original game: never.
func safe_off(_what: String) -> bool:
	return false


## Ours, Modern IAF: called once the flight's first frames are drawn (terrain_view.gd), with the flight scene; the sim
## checks the shaders in use (sim_settings.gd check_shaders). The original game: nothing.
func flight_drawn(_view: Node) -> void:
	pass


## The HUD's moving lines at sub-pixel positions: Modern IAF (whole-pixel steps jump on its wide 3D HUD glass). The
## original game draws the ILS lines at whole HUD pixels, 1/12° steps (hud.gd ils_lines, FUN_005309a0).
func hud_subpixel() -> bool:
	return false


## The HUD lit like a combiner (docs/real-hud.md "Modern IAF's HUD light"): the P43 phosphor's green at
## hud_brightness by day down to a night floor as the sun sets, drawn over the scene with a faint halo in the
## original's pen, the combiner glass at 14 % with a cool tint; the HUD key steps the brightness. Modern IAF. The
## original game keeps its eleven colours from the darkest green (the global 0x82f4c4), no halo, and its 7 % glass.
func hud_daylight() -> bool:
	return false


## The 3D cockpit's controls answer the mouse (shared/cockpit/cockpit3d_controls.gd, modern-iaf/docs/cockpit.md §5.1):
## hovering one lights it, a click, a drag or the wheel works it through the key commands. Modern IAF. The original
## game's 3D cockpit takes clicks on its MFD push buttons only.
func cockpit_controls() -> bool:
	return false


## The mouse looks about the 3D cockpit (terrain_view.gd _unhandled_input, modern-iaf/docs/cockpit.md §2): a right drag
## turns the head, a double right-click centres it, the wheel zooms from the wide view down to a narrow one (cockpit.gd
## VIEW_3D_NARROW_DEG). Modern IAF. The original game's right drag turns the external orbit only; its wheel zooms the
## cockpit between the wide view and the true size.
func cockpit_mouse_look() -> bool:
	return false


## The cockpit head's yaw limit each side (rad, views.gd yaw_max): INF, the original's free look turns all the way round
## (FUN_00582370 has no yaw limit). Modern IAF stops it where a strapped pilot can look (docs/views.md §4.4).
func head_yaw_max() -> float:
	return INF


## The 3D cockpit's widest zoomed-out view (degrees across the viewport, cockpit.gd view_3d_focal): 85°, the wide view
## it opens at, so the original game's wheel and keys zoom no wider. Modern IAF zooms out further (docs/views.md §4.4).
func cockpit_widest_deg() -> float:
	return 85.0


## The pilot's body in the 3D cockpit (shared/cockpit/cockpit3d.gd, <model>_pilot.glb): looking down shows the legs on
## the rudder pedals and the hands on the stick and throttle (modern-iaf/docs/cockpit.md §5.3). Modern IAF. The original
## game's 3D cockpit shows no body: looking down sees the seat and the floor.
func cockpit_pilot_body() -> bool:
	return false


## Looking down in the 3D cockpit the head bends forward on the neck (terrain_view.gd LOOK_DOWN_LEAN): Modern IAF.
func cockpit_neck_bend() -> bool:
	return false


## The pilot's body beside the 3D cockpit's model `model` (tools/f16d/pilot.py), "" without one: the woman's
## (<model>_pilot_female.glb) when the active pilot's Gender on the Pilot screen is Woman (radio_voice), else
## the man's (<model>_pilot.glb; modern-iaf/docs/cockpit.md §5.3).
func cockpit_pilot_body_file(model: String) -> String:
	if not cockpit_pilot_body():
		return ""
	var base := model.get_basename() + "_pilot"
	for f in ([base + "_female.glb"] if radio_voice() == 1 else []) + [base + ".glb"]:
		if FileAccess.file_exists(readable(f)):
			return f
	return ""


## The afterburner lights and cuts like the real F-16's (modern-iaf/docs/sound.md §1.2): Modern IAF. The original game
## swaps the engine loop at once (flight_sounds.gd _update_engine, FUN_004c3e00).
func ab_sound_real() -> bool:
	return false


## The engine by its RPM, the JFS whine of the start and the wind (modern-iaf/docs/sound.md §1.3–§1.6): Modern IAF. The
## original game pitches its one engine loop by the RPM at a fixed level and plays no starter or wind
## (flight_sounds.gd _update_engine, FUN_004c3e00).
func core_sound_real() -> bool:
	return false


## The cockpit sound model (modern-iaf/docs/sound.md §1.9): from the cockpit the outside sounds (engine, airframe,
## weapons, the world) come through the canopy and the helmet, a low-pass and a level per class; the external views hear
## them unmuffled. Modern IAF. The original game plays each row at its table's inside volume (sound_buses.gd bus_for).
func cockpit_sound_model() -> bool:
	return false


## The grid's turn from true north (°, clockwise) at world point `at` (X east, Y north): what the instruments add to
## a heading or bearing so it reads true (Modern IAF's UTM grid, IafUfc.north). The 1998 game's world is its map's own
## north: 0.
func north(_at: Vector2) -> float:
	return 0.0


## The scene frame's origin follows the jet (terrain_view.gd `_move_origin`, docs/rendering.md §11): Modern IAF's
## flights cross 1,600 km. The 1998 game's theatre is small: its origin stays at the flight's start.
func origin_moves() -> bool:
	return false


## The time of day by the sun's real place over the camera and our own sky colours (shared/terrain/time_of_day.gd,
## modern-iaf/docs/terrain.md §17): Modern IAF. The 1998 game keeps the original's sun and its colour table.
func real_sun() -> bool:
	return false


## Ours, Modern IAF's daylight look (shared/util/real_look.gd). The 1998 game: never.
func real_look() -> bool:
	return false


## The F12 info line in full (the modes, the place, the speed, the controls, the FPS): the original game. Modern IAF
## shows the mission and the FPS only (modern-iaf/docs/front-end.md §8).
func info_line_full() -> bool:
	return true


## A line that is not radio (a switch's new state, a refusal, damage, a cheat) also shows as a console line ("Master
## arm", "Structural damage"): the original game. Modern IAF's band keeps the radio lines only (terrain_view.gd
## _cockpit_note; modern-iaf/docs/front-end.md §8).
func cockpit_notes() -> bool:
	return true


## A radio call is keyed: key_on.ogg before its clips and key_off.ogg after them (modern-iaf/docs/sound.md §5.2): Modern
## IAF, and the original game with Extras "Real Betty" (its tower's clips carry only the hiss). The original game plays
## a phrase's particles alone (radio.gd say, FUN_004c5750).
func radio_key_clicks() -> bool:
	return real_betty == "modern" and sim_sounds("key_on.ogg") != ""


## The airbases' runways, taxi lines and paved masks (airbases.gd, the tower's wind turn): the theatre's own
## `airbases.json` when it has one (Modern IAF's, `iaf-sim airbases`), else the original's converted one.
func airbases_file() -> String:
	var own := converted(theatre_dir().path_join("airbases.json"))
	return own if FileAccess.file_exists(own) else converted("terrain/airbases.json")


## The key table (key_table.gd): assets/converted/keys.json, converted from the exe by `iaf-convert keys`.
func keys_file() -> String:
	return converted("keys.json")


## The folder of the joystick maps (joystick.gd _load_joy_map, the original's menu/joy/*.joy).
func joy_maps_dir() -> String:
	return install("resource/menu/joy")


## A joystick named `name` connected (joystick.gd _connected): nothing here; Modern IAF picks its device map.
func joystick_connected(_name: String) -> void:
	pass


## txt/msgs.trx lines for the current language. In Hebrew, a line the Hebrew pack leaves in English (the
## preflight.us menu pack keeps all of msgs.trx English) takes our Hebrew (iaf-reborn/menu/strings_he.json "msgs").
func msgs() -> PackedStringArray:
	var he := language == "he"
	var dir := converted("menu_he" if he else "menu")
	var lines: PackedStringArray = String(load_json(dir.path_join("strings.json")).get("msgs", "")).split("\n")
	if he:
		var tr: Dictionary = strings("res://menu/strings", "he").get("msgs", {})
		for i in lines.size():
			lines[i] = tr.get(lines[i].strip_edges(), lines[i])
	return lines


## A JSON file's top-level object; {} when the file is missing or holds something else.
func load_json(path: String) -> Dictionary:
	path = readable(path)
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## The strings table `<stem>_<lang>.json` in the game's language (`lang`: "he" Hebrew, else "en"), e.g.
## strings("res://menu/strings"): both games' texts load here (reborn's Hebrew labels, the sim's tables); {} when
## missing. Not Godot's tr(): the tables hold lists as well as texts, reborn's Hebrew is keyed by its English label in
## groups ("labels", "msgs") and has no English table, and auto-translated controls would also translate the texts
## kept in English (licences, paths, the 1998 wizard); the right-to-left layout is the screens' own either way.
func strings(stem: String, lang := language) -> Dictionary:
	return load_json("%s_%s.json" % [stem, "he" if lang == "he" else "en"])


## An original .ibx (INI) file: {section: {key: value}}, the values unquoted strings, ';' starting a
## comment, keys before any section under "". ConfigFile can't read the unquoted values. {} when missing.
func load_ibx(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var cur := {}
	var sections := {"": cur}
	for raw in FileAccess.get_file_as_string(path).split("\n"):
		var l := raw.get_slice(";", 0).strip_edges()
		if l.begins_with("["):
			cur = {}
			sections[l.substr(1, l.find("]") - 1)] = cur
		elif "=" in l:
			var eq := l.find("=")
			cur[l.substr(0, eq).strip_edges()] = l.substr(eq + 1).strip_edges()
	return sections


## Quits the game (also the window's close button). Every audio player is freed first and the audio thread gets
## QUIT_AUDIO_S to drop their playbacks on its next mix (~0.1 s measured): a player that ever played still holds its
## playback when the audio server shuts down before the scene, reported as leaked at exit.
const QUIT_AUDIO_S := 0.15
## True from the quit's start (the window closed, the menu's Quit): the tree's pause that follows is the quit's, not a
## hang (modern-iaf/flight/loading_screen.gd's watchdog).
var quitting := false


func quit() -> void:
	quitting = true
	await wait_for_loads()
	_free_sounds()
	get_tree().paused = true
	await get_tree().create_timer(QUIT_AUDIO_S, true, false, true).timeout
	get_tree().quit()


## Waits while the flight scene still loads on its thread (terrain_preload.gd preload_scene): quitting under it
## aborts the load with parse errors. LOAD_WAIT_S at most: a load that never ends must not keep the game from quitting.
func wait_for_loads() -> void:
	var scene: String = load("res://shared/terrain/terrain_preload.gd").SCENE
	var end := Time.get_ticks_msec() + int(LOAD_WAIT_S * 1000.0)
	while (
		ResourceLoader.load_threaded_get_status(scene) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		and Time.get_ticks_msec() < end
	):
		await get_tree().process_frame


## The quit's wait for the flight scene's load at most, s (it takes about 1 s; inferred margin).
const LOAD_WAIT_S := 15.0

## The timed game log (util/timed_log.gd, docs/logs.md §2): installed when the project turns Godot's file log off
## (Modern IAF); null otherwise (the original game's log is Godot's own).
var timed_log: Logger
## The flight's loading step under way ("step / sub-step", terrain_view.gd), "" outside a flight's start: the hang
## line names it, and an error while it is set is a crash (crash()).
var loading_step := "":
	set(v):
		loading_step = v
		if timed_log != null:
			timed_log.step = v

## Once per run: a test's own Settings.new() installs none.
static var _log_installed := false


func _install_log() -> void:
	if _log_installed or ProjectSettings.get_setting_with_override("debug/file_logging/enable_file_logging"):
		return
	_log_installed = true
	timed_log = preload("res://shared/util/timed_log.gd").new()
	# Scripted runs (IAF_DEFAULT_SETTINGS, always with --log-file, which Godot writes itself) leave the player's logs.
	if not isolated():
		timed_log.open(
			ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"),
			ProjectSettings.get_setting("debug/file_logging/max_log_files", 5)
		)
	timed_log.on_error = _on_logged_error
	OS.add_logger(timed_log)
	timed_log.start_watch()


func _on_logged_error(what: String, source: String) -> void:
	if loading_step != "":
		crash(what, loading_step, source)


## The settings by name for telemetry (Modern IAF's, sim_settings.gd); the original game sends none.
func telemetry_settings() -> Dictionary:
	return {}


## A failure the game cannot go on from (`what` in one line, `step` the loading step it happened in, `source` the
## `file:line` a logged error came from). The original game: the error in the log is all (unchanged); Modern IAF shows
## its crash page (sim_settings.gd).
func crash(_what: String, _step := "", _source := "") -> void:
	pass


## A stall in the game log (docs/logs.md): a frame longer than STALL_MS gets a line with its length, the scene (the
## front end's screen), its split (script, draw), the pipelines Godot compiled in it, what the menus did in it (ran())
## and the last mouse click, so a freeze reported from play shows what led to it.
const STALL_MS := 250
const STALL_PIPELINES := [
	Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
	Performance.PIPELINE_COMPILATIONS_SURFACE
]
var _frame_at := 0
var _draw_at := 0
var _draw_ms := 0
var _frame_pipes := [0, 0, 0]
var _ran := PackedStringArray()
var _last_click := "none"
var _click_at := 0


## Notes work done in this frame (the shader warm-up's step, a page built) for its stall line and the hang line; since
## `since` (Time.get_ticks_msec), when given, with its time. No paths: a player posts the log.
func ran(what: String, since := -1) -> void:
	if since >= 0:
		what += " %d ms" % (Time.get_ticks_msec() - since)
	if what not in _ran:
		_ran.append(what)
	if timed_log != null:
		timed_log.ran = what


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_click_at = Time.get_ticks_msec()
		_last_click = (
			"button %d%s at %s"
			% [event.button_index, " (double)" if event.double_click else "", Vector2i(event.position)]
		)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var pipes := STALL_PIPELINES.map(func(m): return int(Performance.get_monitor(m)))
	if _frame_at > 0 and now - _frame_at > STALL_MS:
		var sc := get_tree().current_scene
		var where := String(sc.name) if sc != null else "?"
		for key in ["screen", "page"]:  # the original's front end, Modern IAF's
			if sc != null and str(sc.get(key)) not in ["", "<null>"]:
				where += " / " + str(sc.get(key))
				break
		print(
			(
				(
					"stall: %d ms in %s: script %d ms, draw %d ms; pipelines draw %d, specialization %d, surface %d; "
					+ "ran %s; last click %s, %d ms before"
				)
				% [
					now - _frame_at,
					where,
					now - _frame_at - _draw_ms,
					_draw_ms,
					pipes[0] - _frame_pipes[0],
					pipes[1] - _frame_pipes[1],
					pipes[2] - _frame_pipes[2],
					", ".join(_ran) if not _ran.is_empty() else "nothing noted",
					_last_click,
					now - _click_at
				]
			)
		)
	_frame_at = now
	_frame_pipes = pipes
	_draw_ms = 0
	_ran.clear()
	if timed_log != null:
		timed_log.ran = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		get_tree().auto_accept_quit = false
		RenderingServer.frame_pre_draw.connect(func(): _draw_at = Time.get_ticks_msec())
		RenderingServer.frame_post_draw.connect(func(): _draw_ms = Time.get_ticks_msec() - _draw_at)
		# The hang watch's frame stamp on every frame, paused or not (a pause is no hang: the player's).
		if timed_log != null:
			get_tree().process_frame.connect(func(): timed_log.frame_at = Time.get_ticks_msec())
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if ignore_close:
			print("close request ignored (Settings.ignore_close)")
			return
		print("quit: the window's close request")
		quit()


## Pool tasks a screen left before they ended: behind a first start's shader compiles, waiting for them held the page
## change for seconds. The ended ones go at the next call, the rest are waited for at exit.
var _left_tasks: Array = []


func leave_tasks(ids: Array) -> void:
	_left_tasks.append_array(ids)
	for id in _left_tasks.filter(WorkerThreadPool.is_task_completed):
		WorkerThreadPool.wait_for_task_completion(id)
		_left_tasks.erase(id)


func _exit_tree() -> void:
	for id in _left_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	# No pool task left behind at exit (Gltf.finish_ahead says why).
	for f in [
		["res://shared/util/gltf.gd", "finish_ahead"],
		["res://shared/util/img.gd", "finish_prefetch"],
		["res://shared/util/model_detail.gd", "finish_packs"],
		["res://shared/terrain/ground_textures.gd", "finish_preload"],
		["res://shared/terrain/terrain_preload.gd", "finish_prepare"],
		["res://shared/util/shader_warmup.gd", "finish"],
		["res://shared/terrain/volumetric_clouds.gd", "finish_prepare"],
		["res://shared/terrain/ground_roads.gd", "finish_open"],
		["res://shared/terrain/base_furniture.gd", "finish_jets"],
		["res://shared/terrain/airbases.gd", "finish_mask"],
	]:
		load(f[0]).call(f[1])
	for p in _ahead:
		ResourceLoader.load_threaded_get(p)
	# Godot's own low-priority tasks too, the pipelines a mesh's first frame queued: they run in order, so when this one
	# has run none is left waiting (docs/rendering.md §1.5 "Pool tasks at exit").
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func(): pass, false, "none queued"))
	if timed_log != null:
		timed_log.stop_watch()  # its thread joined before the quit
		OS.remove_logger(timed_log)


func _free_sounds() -> void:
	for p in get_tree().root.find_children("*", "", true, false):
		if p is AudioStreamPlayer or p is AudioStreamPlayer2D or p is AudioStreamPlayer3D:
			p.stop()
			p.queue_free()


## The mission editor's Fly: mission `id` (the source mission: its bdb, bases and rules) with the edited `files` and
## The tower's taxi greeting at `hour` of the mission's clock: the original's table (radio.gd code 0, docs/radio.md
## §2): MORNING before 12:00 and from 22:00, AFTERNOON 12–17, EVENING 17–22. Modern IAF overrides it.
func tower_greeting(hour: int) -> String:
	if hour >= 12 and hour < 17:
		return "AFTERNOON"
	if hour >= 17 and hour < 22:
		return "EVENING"
	return "MORNING"


## The front end's scene (the original game's menus), where a flight ends. A project with its own front end
## overrides this and front_end_overlay().
func front_end_scene() -> String:
	return "res://menu/front_end.tscn"


## The front end drawn over the frozen flight (the FlyTSD, the in-flight Preferences); terrain_view.gd sets its
## `flight` and `screen`.
func front_end_overlay() -> Control:
	return load("res://menu/front_end.gd").new()


## `briefing`, opened on its TSD with `flight` selected; the debrief and the TSD's BACK come back to the editor.
func fly_edited(id: int, files: Array, briefing: Dictionary, flight: int, file: String, year := 0.0) -> void:
	editor_year = year
	mission_files_override = files.duplicate(true)
	briefing_override = briefing.duplicate()
	return_to_editor = true
	editor_flight = flight
	editor_file = file
	mission_id = id
	jet_id = -1
	debrief = {}
	(Engine.get_main_loop() as SceneTree).change_scene_to_file(front_end_scene())


## Back to the mission editor from the TSD or the debrief: the Fly state cleared (editor_file kept for it to reopen).
func back_to_editor() -> void:
	mission_files_override = []
	briefing_override = {}
	return_to_editor = false
	editor_flight = 0
	debrief = {}
	(Engine.get_main_loop() as SceneTree).change_scene_to_file("res://editor/mission_editor.tscn")
