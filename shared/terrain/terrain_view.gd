# Terrain fly-over with the original 2D F-16 cockpit and an external view of your jet.
#   Keys: the original key table with the player's rebinds (docs/controls.md): arrows stick (sprung),
#   Numpad 0/. rudder, 1..8 throttle presets (1 also starts the engine), 0/9 throttle +/- 5 %, G gear,
#   F flaps, B brakes, E x3 eject, F1 cockpit, F10 chase, Ctrl+P pause, Ctrl+O menu, Esc FlyTSD, C time
#   compression; ours: Ctrl+F1 quit box, Ctrl+F2 views, V / PgUp / PgDn panel, Ctrl+F12 info, +/- or wheel zoom,
#   Alt+Left / Right roll trim.
#   External: RMB-drag orbits the camera, wheel zooms.
#   `godot --path iaf-reborn res://shared/terrain/terrain_view.tscn -- [--mission 311] [--real] [--screenshot out.png]
#        [--at X Y alt heading pitch [roll]] [--external] [--shots N [--orbit-step deg]]`
#   --mission: start where the mission puts the player (menu choice by default; the leader of the
#   TSD-picked or default flight of the mission's main .mis file). --at: engine world metres
#   (X east, Y north), degrees; it overrides the mission's start (the mission's units still spawn).
#   --real: fly the corrected real-world data (docs/real-aircraft.md) instead of the original 1998 numbers.
# The aircraft is the original IAF F-16 flight model (Rust, crates/iaf-flight) via the IafFlight class.
extends Node3D

## The floating origin moved the scene by −delta (_rebase): parts that keep global positions move theirs.
signal rebased(delta: Vector3)
## The scene frame's origin moved by `delta` (_move_origin): every kept position is less `delta`.
signal origin_moved(delta: Vector3)

## Screenshot runs give up waiting for terrain after this long.
const Bombs := preload("res://shared/weapons/bombs.gd")
const RealLook := preload("res://shared/util/real_look.gd")
const GpuFx := preload("res://shared/mission/gpu_fx.gd")
const TerrainPreload := preload("res://shared/terrain/terrain_preload.gd")
const SCREENSHOT_TIMEOUT_MS := 20000

@onready var terrain: Node3D = $Terrain
@onready var rig: Node3D = $Rig
@onready var camera: Camera3D = $Rig/Camera
@onready var hud_label: Label = $InfoLayer/HUD
@onready var cockpit: Control = $CockpitLayer/Cockpit
@onready var chase: Camera3D = $Chase

## Ours, the floating origin (docs/rendering.md §11): Godot draws in 32-bit floats, so far from the flight's start a
## model's vertices round to centimetres. The scene frame (every position the sim keeps, `position` of this node's
## children) stays about the flight's start; this node itself is moved by −render_shift, a multiple of REBASE_M on X
## and Z kept within REBASE_M of the camera, so what is drawn near the camera is drawn near Godot's origin. A global
## position is the scene position − render_shift: to_local() / to_global() convert. The shaders that anchor a pattern
## to the ground read the global shader parameter `world_shift` (= origin_shift + render_shift).
const REBASE_M := 4096.0
## The modern jets' system switches by command 326's p1 (iaf-flight `sixdof::ecs`: `F15Systems`, docs/f15i.md §4.1, and
## the cabin's `Ecs`, modern-iaf/docs/cockpit.md §5.14): the
## flight model's name, the cockpit note's words and its positions' words (none: no note, a push button).
const JET_SWITCHES := [
	["fuel_dump", "Fuel dump ", ["NORM", "DUMP"]],
	["cft_emerg", "CFT emergency transfer ", ["NORM", "L", "R"]],
	["bingo", "Bingo ", []],
	["anti_skid", "Anti-skid ", ["OFF", "PULSER", "NORM"]],
	["emer_brake", "Emergency brake ", ["reset", "pulled"]],
	["hook", "Arresting hook ", ["UP", "DOWN"]],
	["cas_pitch", "Pitch CAS ", ["OFF", "ON"]],
	["cas_roll", "Roll CAS ", ["OFF", "ON"]],
	["cas_yaw", "Yaw CAS ", ["OFF", "ON"]],
	["oxy_100", "Oxygen ", ["NORMAL", "100 %"]],
	["oxy_emerg", "Oxygen emergency lever ", ["EMERGENCY", "NORMAL", "TEST MASK"]],
	["compass_sync", "", []],
	["nws_high", "Nose-wheel steering: ", ["normal range", "manoeuvring range"]],
	["fuel_cft", "CONF TANK ", ["STOP REFUEL", "NORM", "STOP TRANS"]],
	["fuel_wing", "WING tanks ", ["STOP REFUEL", "NORM", "STOP TRANS"]],
	["fuel_ctr", "CTR tank ", ["STOP REFUEL", "NORM", "STOP TRANS"]],
	["ext_trans", "EXT TRANS ", ["WING/CTR", "CONF TANK"]],
	["fuel_qty15", "Fuel quantity ", ["BIT", "FEED", "INT WING", "TANK 1", "EXT WING", "EXT CTR", "CONF TANK"]],
	["pitch_ratio", "PITCH RATIO ", ["EMERG", "AUTO"]],
	["roll_ratio", "ROLL RATIO ", ["AUTO", "EMERG"]],
	["to_trim", "", []],
	["cas_bit", "", []],
	["oxy_supply", "Oxygen supply ", ["OFF", "ON", "PBG"]],
	["lox_test", "", []],
	["air_source", "AIR SOURCE ", ["air_source"]],  # its words the definition's (airframe.json `ecs.air_source`)
	["temp_mode", "Cockpit temperature ", ["AUTO", "MAN", "OFF"]],
	["temp_knob", "", []],
	["anti_fog", "Anti-fog ", ["COLD", "NORMAL", "HOT"]],
	["anti_g_test", "", []],
	["compass_slave", "Compass ", ["COMP", "DG", "SLAVED"]],
	["compass_ns", "Compass hemisphere ", ["N", "S"]],
	["compass_lat", "", []],
	["fire_push_l", "L ENG FIRE push-light ", ["out", "pressed: fuel and bleed air off"]],
	["fire_push_r", "R ENG FIRE push-light ", ["out", "pressed: fuel and bleed air off"]],
	["emer_ar", "Emergency air refuelling ", ["NORM", "OPEN"]],
	["rud_trim", "", []],
	["emer_vent", "Emergency vent ", ["IN", "pulled"]],
	["canopy_jett", "Canopy ", ["on", "jettisoned"]],
	["defog", "", []],
	["cabin_press", "CABIN PRESSURE ", ["air_source"]],
	["att_hold", "ATT HOLD ", ["OFF", "ON"]],  # the F-15C's CAS panel
	["alt_hold", "ALT HOLD ", ["OFF", "ON"]],
	["tone_sil", "", []],  # its gear warning tone silence
	["alt_gear", "Emergency landing gear handle ", ["reset", "pulled"]],  # the F-15s'
	["amad_push", "AMAD FIRE push-light ", ["out", "pressed: the extinguisher armed"]],
	["eng_cont", "ENG CONT ", ["PRI", "SEC"]],  # the F-16s'
	["cc_reset", "", []],  # the F-15s' central computer
	["ramp_l", "L INLET RAMP ", ["AUTO", "EMERG"]],
	["ramp_r", "R INLET RAMP ", ["AUTO", "EMERG"]],
	["seat_arm", "Seat safety lever ", ["LOCKED", "ARMED"]],  # the F-15s' (SEAT_SAFETY)
	["sby_cage", "", []],  # their standby attitude's knob, held out (SBY_CAGE)
]
## Modern IAF (Settings.origin_moves): when the shift reaches ORIGIN_M on X or Z, the scene frame's origin moves by it
## (_move_origin): every kept position less the shift, so the sim's positions stay within ORIGIN_M + REBASE_M of the
## origin (a 32-bit step of 8 mm) all the way to Iran.
const ORIGIN_M := 65536.0
## The group of top-level nodes in the scene frame (their parent's move does not move them): _rebase moves them.
const TOP_LEVEL := &"scene_top_level"
var render_shift := Vector3.ZERO
## The origin's moves so far (scene frame, multiples of REBASE_M): the shaders' frame stays the flight's start.
var origin_shift := Vector3.ZERO
## `_move_origin`'s cost the last time (µs), for the frame budget.
var origin_move_us := 0

## The right button held: the view turns with the mouse, the pointer captured (hidden); _look.
var looking := false
var _look_from := Vector2.ZERO
## The original key table with the player's rebinds (docs/controls.md) and its held records
## (press command 2 roll / 3 pitch / 10 rudder), polled every frame.
const KeyTable := preload("res://shared/controls/key_table.gd")
const SoundTable := preload("res://shared/audio/sound_table.gd")
var keys: RefCounted = KeyTable.load_table()
var _held_records: Array = []
var _cap_was_down: Dictionary = {}
## Joystick buttons down (the poller's held list, FUN_004e0a60 releases them): button → true.
var _held_buttons := {}
var _dishes: Array = []  # the units with a Radar part or rotors (vehicle_parts.gd step_radar / step_rotors)
var flight = null  # IafFlight
## The player's flight state (IafFlight.state(), read-only), the flight and the frame it is of: flight_state().
var _fs := {}
var _fs_of = null
var _fs_frame := -1
var real_data := false
var stick := Vector2.ZERO  # x roll right+, y pull+
var rudder := 0.0
## The 6-DoF flies (IafFlight's model): the rudder keys move the pedals over PEDAL_RAMP_S toward `_pedal_key`.
var _sixdof := false
## The ground's rise per metre east and north under the jet (_ground_gradient), as the flight model last had it.
var _slope := Vector2.ZERO
var _pedal_key = null
## Ours, the 6-DoF: a rudder key moves the pedals from centre to full in this time (s; inferred: a pilot's push on
## the pedals) instead of at once, so a tap gives a little rudder and nose-wheel steering; an axis stays direct.
const PEDAL_RAMP_S := 1.0
## Released, the rudder keys let the pedals spring back to centre in this time (s; inferred: a centring spring), so
## the nose wheel is straight within a quarter second (the user, 2026-11-17: the turn ran on after the keys).
const PEDAL_CENTRE_S := 0.25
var throttle := 0.74
var flaps := 0.0
var gear_down := false
var brakes := false
## The cameras (shared/terrain/views.gd, docs/views.md §4). `in_cockpit`: a cockpit-like view (cockpit, HUD
## only, free look, padlock, snaps); setting it picks the cockpit (F1's choice) or the chase view (F10).
const Views := preload("res://shared/terrain/views.gd")
const RenderOptions := preload("res://shared/terrain/render_options.gd")
const Airbases := preload("res://shared/terrain/airbases.gd")
const GroundRoads := preload("res://shared/terrain/ground_roads.gd")
const Afterburner := preload("res://shared/aircraft/afterburner.gd")
const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const Weather := preload("res://shared/terrain/weather.gd")
const VolumetricClouds := preload("res://shared/terrain/volumetric_clouds.gd")
const VehicleParts := preload("res://shared/mission/vehicle_parts.gd")
var views: RefCounted = Views.new()
var in_cockpit: bool:
	get:
		return views.cockpit_like()
	set(v):
		if v:
			views.set_cockpit(Views.HUD_ONLY if views.hud_pref else Views.COCKPIT)
		elif rig != null:
			views.snap = null
			views.set_orbit(rig, CHASE_OFFS, 1.0, Views.CHASE, true)
var aircraft: Node3D
## The jet's exterior as seen from its own cockpit (`<plane>_bc`, bdb Objects 0x546: wings, tail, seat back), drawn
## in the cockpit views instead of the jet model; null for a jet without one (docs/views.md §4.3).
var own_bc: Node3D
## Ours, the 3D cockpit (cockpit3d.gd) in own_bc; null with the 2D panel.
var cockpit_3d: Node3D
## Ours, the town labels over the view (town_labels.gd); null with Settings.town_labels off.
var town_labels: Control
## Ours (Modern IAF, Settings.cockpit_at_origin()): own_bc's world about the origin (cockpit_origin.gd); null otherwise.
var cockpit_origin: CockpitOrigin
## Ours: the detailed cockpit model's eye (its front seat's, AircraftModel.detailed_cockpit), null with the original's.
var _own_eye = null
## Ours: the cockpit-view model's place with the eye at the seat (_spawn_cockpit), the lean's start where the model
## has no detailed cut (_own_eye null: the F-35I's).
var _bc_rest := Vector3.ZERO
## Ours, the 3D cockpit's seat adjust switch (a control of system "seat_adjust": 0 DN, 1 off, 2 UP; the F-15I's, TO
## 1F-15E-1 "Seat Adjust Switch"): the seat's height (m) from the middle of its travel, the eye with it.
var seat_h := 0.0
## The seat's whole vertical travel (TO: 5 inches) and its speed (inferred: the TO gives none).
const SEAT_TRAVEL := 0.127
const SEAT_RATE := 0.025
## Ours, detailed cockpit model: looking back the head rises and leans forward by up to this (m: +y up, −z forward),
## as a pilot checking six looks over the headrest, not into it; blended in from 90° to 150° of head yaw. A cockpit of
## ours whose headrest stands close behind the eye has its own (<model>.json "look_back": aside, to the side looked to,
## up and forward, m; the F-15s').
const LOOK_BACK_LEAN := Vector3(0, 0.1, -0.1)
## Ours, the F-15I: command 320's switches (p1; cockpit3d_controls.gd TWIN_SWITCHES): the flight model's name, the
## note's label, its positions (TO 1F-15E-1 section I, "Engine"; p. 1-18A).
const TWIN_SWITCHES := [
	["throttle_l", "Left throttle", ["OFF", "IDLE", "MID RANGE"]],
	["throttle_r", "Right throttle", ["OFF", "IDLE", "MID RANGE"]],
	["eng_master_l", "L ENG MASTER", ["OFF", "ON"]],
	["eng_master_r", "R ENG MASTER", ["OFF", "ON"]],
	["eng_contr_l", "L ENG CONTR", ["OFF", "ON"]],
	["eng_contr_r", "R ENG CONTR", ["OFF", "ON"]],
	["gen_l", "L GEN", ["OFF", "ON"]],
	["gen_r", "R GEN", ["OFF", "ON"]],
	["emer_gen", "EMER GEN", ["AUTO", "MAN", "ISOLATE"]],
	["ext_pwr", "EXT PWR", ["OFF", "NORM", "RESET"]],
	["gnd_pwr_1", "GND PWR 1", ["AUTO", "ON", "OFF"]],
	["gnd_pwr_2", "GND PWR 2", ["AUTO", "ON"]],
	["gnd_pwr_3", "GND PWR 3", ["AUTO", "ON"]],
	["gnd_pwr_4", "GND PWR 4", ["AUTO", "ON"]],
	["gnd_pwr_cc", "GND PWR CC", ["AUTO", "ON", "OFF"]],
	["gnd_pwr_pacs", "GND PWR PACS", ["AUTO", "ON", "OFF"]],
	["gnd_pwr_mpdp", "GND PWR MPDP/AIU 1", ["AUTO", "ON", "OFF"]],
	["throttle_mid_l", "Left throttle", ["OFF", "IDLE", "MID RANGE"]],
	["throttle_mid_r", "Right throttle", ["OFF", "IDLE", "MID RANGE"]],
	["jfs_switch", "JFS switch", ["OFF", "ON"]],
]
## Ours (Settings.cockpit_neck_bend, Modern IAF): looking down in the 3D cockpit the head bends
## forward on the neck, so the eye moves forward (toward the head's yaw, never aft) and down by up to this, blended in
## from 25° to 60° of head pitch. The eye then sees the chest and harness from above; turning about the eye alone, at
## 60° down it looked into the body through its neck opening (the coordinator's review, 2026-11-09). 0.15 m left a
## sliver of it, 0.2 m none (a Blender render from the eye).
## Every jet, in its cockpit's scale about the eye (<model>.json `scale`).
const LOOK_DOWN_LEAN := Vector3(0, -0.06, -0.2)
## FUN_0057f2a0 case 6 / 0x13 (F10 chase, F9 fly-by): {300, 700, 300, pitch 10°, ·, heading 2°}, scale 1.
const CHASE_OFFS := [300.0, 700.0, 300.0, 0.1745329, 0.0, 0.0349066]
## The padlock target kept for F3 (ctl+0x804).
var padlock_target: Node3D
## I-mode (F12, ctl+0x60; docs/cockpit.md "I-mode"): off at every flight start (FUN_00448120). The cockpit draws
## `cockpit.imode_entries`, which the gather refills on the 0.25 s timer while it is on.
var imode := false
var _imode_tick := -1
## Hold the simulation until the terrain under the aircraft has loaded (terrain.ground_ready()),
## showing the loading screen.
var waiting_for_ground := true
## The warm-up draws (model detail, scenery, debris: their warm_up), freed with the loading screen.
var _warm_up: Array = []
## The external view's warm-up behind the loading screen (_warm_views): 0 not yet, 1 drawn this frame, 2 done.
var _views_warmed := 0
var _loading: CanvasLayer
## The frame rate while the loading screen is up (docs/rendering.md §1.5): the 3D view renders unseen behind it, and
## its frames hold up the GPU that compresses the terrain's colour nodes (Image.compress uses Godot's GPU BC1 encoder
## in a window): uncapped at 2560×1440 on an Iris Xe the ground took ~45 s, at 30 fps ~5 s. The setting before it.
const LOADING_FPS := 30
var _fps_before := 0
## Mission models (paths for Gltf.object) parsed ahead on worker threads while the loading screen is up and finished
## here (_parse_ahead), so the spawn after it finds them ready; null until the first frame starts them.
var _parse_queue = null
var _parse_total := 0
## The menu mission flown (--mission, else the one picked in the menus); -1 = free flight.
var mission_id := -1
var mission_name := ""
## The player's waypoints: [{name, world}] (mission world coordinates).
var route: Array = []
var g_effects: Control
## Blackbox (Extras, on by default): each flight in Settings.BLACKBOX_DIR (JSON lines, docs/blackbox.schema.json) for
## debriefs and diagnosing glitches reported from play: a header object (mission, flight, jet, pilot, loadouts, route,
## every setting, the column names), then a row array ten times a second, and an event object the moment one happens
## (touchdown with its sink rate, lift-off, crash with its reason, autopilot changes, mission events and messages,
## and the engagement: a sensor locking / unlocking the jet, launches at it, hits with the system broken, the player's
## kills, a site's terrain line of sight gained / lost, master mode / weapon changes). The debrief screen exports it;
## tools/flight_timeline.py reads it.
const BLACKBOX_COLUMNS := [
	"t",
	"x",
	"z",
	"alt_m",
	"agl_m",
	"vs_ms",
	"speed_kt",
	"mach",
	"aoa",
	"g",
	"heading",
	"pitch",
	"roll",
	"on_ground",
	"engine",
	"throttle",
	"air_brakes",
	"gear",
	"flaps",
	"stick_x",
	"stick_y",
	"rudder",
	"fuel_kg",
	"ap_mode",
	"ap_stage",
	"fps"
]
## Version 2 of the recorder (Modern IAF, Settings.blackbox_version) adds these columns: the RPM, the avionics and the
## electrical power (0 none, 1 the battery, 2 the displays up).
const BLACKBOX_V2 := ["rpm", "avionics", "power"]
var _log: FileAccess
var _log_version := 1  # Settings.blackbox_version(), read when the log opens
var _log_next := 0.0
var _log_t := 0.0
var _log_air := false
var _log_vs := 0.0
var _log_ap := 0
var _log_st := {}
var _log_weapon := ""
var _log_los := {}  # unit key -> terrain line of sight to the jet, last seen
var _log_los_next := 0.0
var _log_dead := {}  # unit keys already logged down
## Tests: record to this path even in isolated runs (the player's flights folder is never touched).
var blackbox_path := ""
## Highest true airspeed at which the gear may be lowered (player controller case 0xe, docs/flight-model.md §12).
const GEAR_DOWN_MAX_KT := 300.0
## Gear leg travel and flaps step times (s).
const GEAR_LEG_TIME := 2.0
const FLAPS_STEP_TIME := 2.0
## Gear legs (0 up, 1 moving, 2 down & locked) and flaps state (0 up, 1 moving, 2 down).
var gear_legs := [2, 2, 2]
var leg_timers := [0.0, 0.0, 0.0]
var flaps_state := 0
var flaps_timer := 0.0
## Start (FUN_005a5820, docs/flight-model.md §15.6.4): airborne or on the ground, engine running.
var start_airborne := true
var start_engine_on := true
var start_pitch := 0.0
var start_roll := 0.0
## Airborne start speed (m/s): the activation (FUN_004a9100, brain and player alike) starts the flight model with
## the velocity (200, 200, 0), re-aimed along the heading: 282.84 m/s (docs/ai.md §7.1).
const AIR_START_SPEED := 282.842712
## Airbases known from the exe (hard-coded spawn points, docs/formats/mis.md §5: X, Y, Z). The start
## rules test the nearest airbase (5 km / 15 m) and its runway start point (engine on within 100 m);
## the full airbase table (551280) is not decoded, so these three stand in (UNCERTAIN).
## Ejection (docs/part-animation.md "Ejection", docs/mission-runtime.md §5.4): the pilot left the jet.
var ejected := false
## "Eject (x3)" (FUN_00548330): presses less than EjectKeyTimeDistance apart count (sim time).
const EJECT_KEY_WINDOW := 1.0
var _eject_count := 0
var _eject_last := 0.0
## The throw (throwers FUN_0053f230 / FUN_0053fb00, tick FUN_0053f460): every 0.05 s canopy and seat
## rise Eject/Speed (3 m) straight up, with no aft drift (v1.1; v1.0 also moved them 0.5·Speed aft),
## until 100 m; the seat starts after Eject/Interval (2 s) and then becomes the parachuter. The jet
## flies on with the engine off and the stick at (0.1, push 0.2).
const EJECT_TICK := 0.05
const EJECT_STEP := Vector3(0, 3.0, 0)
const EJECT_TOP := 100.0
const EJECT_SEAT_DELAY := 2.0
const EJECT_RADIO := 4.5
## ParachuterFlyBy (0x661354): the fly-by moves to the parachuter.
const EJECT_CHUTE_VIEW := 5.0
var _chute_view_done := false
const EJECT_STICK := Vector2(0.1, -0.2)
## Short ejection: AGL < 50 m, or < 200 m while |roll| > 90° (UNCERTAIN: attitude angle 1 = roll).
const EJECT_LOW := 50.0
const EJECT_LOW_INVERTED := 200.0
## Parachuter (ejectb): p0 + v0·t + a·t²/2 in world axes (X east, Y north, Z up), until 20 m AGL.
const CHUTE_V0 := Vector3(25, 30, -5)
const CHUTE_ACCEL := Vector3(0, 0, -3)
const CHUTE_STOP_AGL := 20.0
## Its swing: the set-up attitude (pitch 30°, roll 20°, heading 0; FUN_00549700), the 0.2 s tick (0x60c968) and
## the largest gap between two ticks that keeps the swing going (0.4 s, 0x60c980).
const CHUTE_ANGLES := Vector3(30, 20, 0)
const CHUTE_TICK := 0.2
const CHUTE_SWING_GAP := 0.4
var eject_short := false
var _eject_t0 := 0.0
var _eject_ticks := 0.0
var _eject_radio_done := false
## The thrown seats, one per crew part of the model (pilot, and pilotB on two-seaters: FUN_0053ee90 adds the
## second record only when the model has a pilotB): {node, part, offset}; and the parachuters they become:
## {node, p0, t0}. _chute is the player's own, the front seat's (the fly-by view follows it). _seats_thrown: the crew
## parts whose seat has left.
var _seats: Array = []
var _seats_thrown: Array[String] = []
var _parachuters: Array = []
var _chute: Node3D
## Modern IAF: the AI jets' crews that eject (shared/aircraft/crew_ejections.gd); null in the original game.
var crew_out: Node
## The ejected old jet after a Fly (_leave_downed): {ent, flight}; empty = none.
var _derelict := {}
## Ours, Modern IAF: the mission is over but the flight stays until the parachute was seen (mission_over); the end's
## `debrief`.
var _over_waits := false
var _over_debrief := true
## Landings the flight model has reported (its `landings` counter; the landed handler runs on each new one).
var _landings := 0
var _hard_landings := 0
## EndWorld.wav plays the flight model has reported (its `end_worlds` counter, the map edge).
var _end_worlds := 0
## The crash was handled (flight ends like the original's player death).
var crashed := false
const MissionRuntime := preload("res://shared/mission/mission_runtime.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")
const NightLights := preload("res://shared/terrain/night_lights.gd")
const AirbaseLights := preload("res://shared/terrain/airbase_lights.gd")
const CityLights := preload("res://shared/terrain/city_lights.gd")
const Scenery := preload("res://shared/terrain/scenery.gd")
const Terrain := preload("res://shared/terrain/terrain.gd")
## Models flatter than this (m) are ground underlays (not drawn, _spawn_mission_objects).
const UNDERLAY_MAX_HEIGHT := 0.05
const DamageModel := preload("res://shared/mission/damage_model.gd")
const Wrecks := preload("res://shared/mission/wrecks.gd")
const CrewEjections := preload("res://shared/aircraft/crew_ejections.gd")
const PlayerAircraft := preload("res://shared/aircraft/player_aircraft.gd")
const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")
const ArDoor := preload("res://shared/aircraft/ar_door.gd")
const Cockpit3d := preload("res://shared/cockpit/cockpit3d.gd")
const TownLabels := preload("res://shared/terrain/town_labels.gd")
const Hud := preload("res://shared/cockpit/hud.gd")
const CockpitOrigin := preload("res://shared/cockpit/cockpit_origin.gd")
const FlightSounds := preload("res://shared/audio/flight_sounds.gd")
const SoundBuses := preload("res://shared/audio/sound_buses.gd")
const PlayerDamage := preload("res://shared/mission/player_damage.gd")
## The player's aircraft (player_aircraft.gd): type, plane folder, flight-model section, cockpit, twin engines.
## Chosen after the start (_choose_start): the Jet list's pick, else the mission's jet; an unflyable type flies
## as the F-16.
var player := {}
## The mission entity the player flies (0x1e of the main file) and its flight (1..4); -1 / 0 = none.
var player_entity_id := -1
## The player's mission entity and its bdb object / database (the loadout, docs/weapons.md §2).
var mission_entity := {}
var mission_object := {}
var mission_bdb := {}
## The player's weapons (shared/weapons/player_weapons.gd).
var weapons: Node
var player_flight_number := 0
## The flight-sounds node (shared/audio/flight_sounds.gd), the damage effects layer and the player's
## systems damage (docs/damage.md).
var sounds: Node
## The radio (shared/audio/radio.gd, docs/radio.md).
var radio: Node
## The project's own part of the flight (Settings.flight_addon: Modern IAF's training run, its radio menu); null in the
## original game.
var addon: Node
## Modern IAF's wrecks and craters (wrecks.gd), null in the 1998 game.
var wrecks: Node
var effects: Node3D
var player_damage: RefCounted
## The cloud layer (shared/terrain/cloud_layer.gd); null with Graphics TEXTURED SKY off.
var clouds: Node3D
## Clouds Volumetric (ours, terrain/volumetric_clouds.gd): the raymarched clouds, else null.
var vclouds: Node3D
## The time of day's state (docs/rendering.md §4): the last applied sim time, the sun, the table colours.
var _tod_t := -INF
var _tod_sun := {}
var _tod_colors := {}
var _tod_cockpit_set := false
var _tod_atmo = null  # the sky RenderOptions applied (atmospheric or not), null = not yet
var _levant_fog := Color(0, 0, 0, 0)  # Sky Levant by day: the haze's own colour (RenderOptions.levant_fog); a = 0: none
## The smoke trails (shared/mission/trails.gd); null with Graphics SMOKE TRAILS off.
var trails: Node3D
## The player's jet was fatally hit (unit state 3, FUN_004a8100): controls gone, going down.
var fatal_hit := false
## The player's jet exploded in the air (not a crash): it is no longer drawn.
var jet_gone := false
## The flight model no longer moves the jet (fatal hit: the destruction motion; exploded).
var fm_stopped := false
## Camera shake of a hit (FM motion 0xd): amplitude, decays (ours: the FM shake is not traced).
var _shake := 0.0
## The full buffet's shake of the view, deg (inferred).
const BUFFET_DEG := 0.12
## The player's autopilot and waypoint sequencing (shared/controls/autopilot.gd, docs/autopilot.md).
var autopilot: RefCounted
## Pause (Ctrl+P, DAT_0083afdc), the On-The-Fly menu (Ctrl+O, menu object 0x833808 +0) and the FlyTSD /
## in-flight Preferences (front_end.gd over the flight): the sim is frozen by pausing the scene tree
## (game event 0x75; the overlays run while paused). docs/front-end.md §16, docs/views.md §1.
var paused := false
var menu_open := false
var overlay: Control
var fe_overlay: Control
## The flight's own 2D layers (cockpit, HUD text, captions, messages) hidden while the front end is over the flight.
var _fe_hidden: Array = []
## Who holds the sim frozen (game event 0x75 until the last one lets go, 0x76): PAUSE (Ctrl+P), MENU (the On-The-Fly
## menu), BOX (a message box), FE (the FlyTSD). PAUSE and BOX hold it only when they froze a running sim (the flight
## window's +0x40, FUN_004e3fd0), so closing them over another owner leaves the sim frozen.
enum Freeze { PAUSE, MENU, BOX, FE }
var _frozen_by := {}
var _frozen_sounds: Array = []
## Time compression (C, game event 0x77; Ctrl+C 0x78): the sim clock's rate (clock +0x48), 1 → 2 → 4 → 1.
## The sim clock runs at rate × real time (FUN_004cfa50), so every sim system gets rate × the frame time:
## Engine.time_scale. docs/views.md §2.
var time_factor := 1


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("world_shift", Vector3.ZERO)
	Bombs.wind = Vector3.ZERO  # apply_wind sets it for this mission
	AircraftModel.TailNumber.reset()  # the other jets' tail numbers start again (docs/aircraft-models.md §1.6)
	Scenery.night = false  # _night_detailed sets it at night
	GpuFx.wind = Vector3.ZERO
	Joystick.consumer = self
	Joystick.rocker_first = NAN  # the rocker counts once it moves (its axis reads −1 until its first event)
	Joystick.rocker_moved = false
	# Graphics page SHADOWS (our renderer's sun shadows; the original's shadow method is not used).
	($Sun as DirectionalLight3D).shadow_enabled = Settings.shadows
	_shadow_reach()
	_split_1 = ($Sun as DirectionalLight3D).directional_shadow_split_1
	for i in keys.size():
		var c := int(keys.records[i].press[0])
		# Our switch keys count as held where the record has a release (the SPD BRK switch's close key has none; the
		# wheel brakes' in Modern IAF's table, held on W, where the 1998 game's key flips them).
		if c in [2, 3, 10, 139, 140] or (c in [17, 206, 230, 231, 293] and int(keys.records[i].release[0]) == c):
			_held_records.append(i)
		_own_keys_in_table = _own_keys_in_table or c == 206
	terrain.focus = rig
	terrain.view_range = camera.far
	_loading = CanvasLayer.new()
	_loading.layer = 20
	_loading.add_child(load(Settings.loading_screen_scene()).new())
	add_child(_loading)
	_fps_before = Engine.max_fps
	if _fps_before == 0 or _fps_before > LOADING_FPS:
		Engine.max_fps = LOADING_FPS
	_loading_step("cockpit")
	# The flight's anti-aliasing from the first loading frame: with TAA the motion-vector shaders and pipelines compile
	# over the loading's frames, as each thing is made, not all in the frame apply_render_options would switch it on.
	RenderOptions.apply_aa(get_viewport())
	RenderingServer.frame_pre_draw.connect(_frame_pre_draw)
	RenderingServer.frame_post_draw.connect(_frame_post_draw)
	IafTelemetry.loading_begin(Settings.telemetry_settings(), DisplayServer.window_get_size())  # a hang's details
	# The loading screen's first frame before the start is chosen (with the scene's change, the start's choice and the
	# ground's hand-over made one frame of 0.3–0.65 s on the Iris Xe laptop): nothing of the scene runs meanwhile.
	process_mode = Node.PROCESS_MODE_DISABLED
	terrain.process_mode = Node.PROCESS_MODE_DISABLED
	_loading.process_mode = Node.PROCESS_MODE_ALWAYS
	$CockpitLayer.visible = false
	if not await _next_frame(true):
		return
	chase.fov = 60.0
	var args := OS.get_cmdline_user_args()
	_choose_start(args)
	_lap("start")
	_choose_player()
	_lap("player")
	# The jet's, its cockpit's and the mission's models parsed on worker threads meanwhile (done already when the front
	# end preloaded this flight).
	TerrainPreload.prefetch_flight(mission_id, Settings.player_flight)
	_lap("prefetch")
	# The ground the front end preloaded around the start (briefing / TSD time).
	TerrainPreload.hand_over(terrain)
	_lap("ground hand-over")
	_parse_ahead()  # the mission's models: those the mission screens did not parse start now, during the build
	_lap("models queued")
	# The rest of the flight is built over the next five frames, so the loading screen shows first and no frame is long
	# (~0.85 s in one otherwise). Meanwhile only the terrain and the loading screen run (_hold).
	_hold(true)
	_loading_step("scenery")
	if not await _next_frame():
		return
	_lap("frame")
	# Model detail (docs/rendering.md §9): its textures (preloaded by the front end) and shaders drawn once behind the
	# loading screen.
	Gltf.ModelDetail.preload_packs()
	while not Gltf.ModelDetail.packs_ready():  # a start without the front end's preload: read on worker threads
		if not await _next_frame():
			return
	_lap("detail packs")
	for cam in [camera, chase]:
		var w = Gltf.ModelDetail.warm_up(cam)
		if w != null:
			_warm_up.append(w)
			if not await _next_frame():
				return
		# Scenery (docs/scenery.md §3): the building and tree materials, likewise.
		var sw = Scenery.warm_up(cam, terrain.layers)
		if sw != null:
			_warm_up.append(sw)
			if not await _next_frame():
				return
	_lap("warm-up scenes")
	if args.has("--external"):
		_start_external = true
	# Test poses: --orbit yaw pitch dist (degrees, metres), --gear.
	_orbit_arg = args.find("--orbit")
	# Test flags only override the start state (a mission starts with gear, flaps and brakes).
	if args.has("--gear"):
		gear_down = true
	frozen = args.has("--freeze")
	gear_legs = [2, 2, 2] if gear_down else [0, 0, 0]
	flaps_state = 2 if flaps > 0.0 else 0
	cockpit.hud.camera = camera
	g_effects = preload("res://shared/cockpit/g_effects.gd").new()
	g_effects.disabled = Settings.no_blackouts
	$CockpitLayer.add_child(g_effects)
	_lap("g effects")
	# In-flight sounds of your jet (shared/audio/flight_sounds.gd, docs/sound.md); polls this node.
	sounds = FlightSounds.create(self, player.type)
	add_child(sounds)
	_lap("sounds")
	if not await _next_frame():
		return
	# The radio (docs/radio.md): tower, wingman commands, waypoint / eject reports.
	radio = preload("res://shared/audio/radio.gd").new()
	radio.host = self
	add_child(radio)
	_lap("radio")
	if not await _next_frame():
		return
	# The project's own part of the flight (Modern IAF's training run and radio menu); none in the original game.
	addon = Settings.flight_addon(self)
	_lap("addon made")
	if addon != null:
		if not await _next_frame():
			return
		add_child(addon)
		_lap("addon")
		if not await _next_frame():  # the addon's own frame after its start (Modern IAF's kneeboard, sim_flight.gd)
			return
		_lap("addon's frame")
	_loading_step("effects")
	if not await _next_frame():
		return
	_lap("frame")
	# OBJECT DETAIL (docs/front-end.md §12.4): the level the model loader and the LOD switch use.
	Gltf.object_level = Gltf.detail_level(float(Settings.object_detail))
	# Explosions, debris and smoke (docs/damage.md §6) and the player's systems damage (§5).
	apply_render_options()
	_lap("render options")
	if not await _next_frame():
		return
	# SMOKE TRAILS (pref +0x48, FUN_004da090): missile / rocket trails with the motor glow, wingtip vortices.
	if Settings.smoke_trails:
		trails = preload("res://shared/mission/trails.gd").new()
		add_child(trails)
	effects = preload("res://shared/mission/damage_effects.gd").new()
	effects.ground_at = scene_ground
	add_child(effects)
	_warm_up.append(effects.warm_up(camera))
	if not Settings.original_art():
		wrecks = Wrecks.new()
		wrecks.host = self
		add_child(wrecks)
		_warm_up.append(wrecks.warm_up(camera))
	_lap("effects")
	if trails != null:
		trails.gpu = effects.gpu
	player_damage = PlayerDamage.new()
	player_damage.host = self
	player_damage.betty = FlightSounds.has_betty(player.type)
	player_damage.twin = player.twin
	cockpit.damage_flags = player_damage.flags
	cockpit.waypoints = route
	_loading_step("flight_model")
	if not await _next_frame():
		return
	_lap("frame")
	var ol := CanvasLayer.new()
	ol.layer = 15
	ol.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ol)
	overlay = preload("res://shared/terrain/flight_overlay.gd").new()
	overlay.host = self
	ol.add_child(overlay)
	# Ours (Settings.town_labels): the towns' names over the world, under the cockpit's layer (1) and its HUD.
	if Settings.town_labels and TownLabels.available():
		var tl := CanvasLayer.new()
		tl.layer = 0
		add_child(tl)
		town_labels = TownLabels.new()
		town_labels.host = self
		tl.add_child(town_labels)
	_lap("overlay")
	_start_flight()
	_lap("flight model")
	_apply_view()
	_lap("view")
	_loading_step("jet")
	if not await _next_frame():
		return
	_lap("frame")
	# The jet, its cockpit and its weapons each in a frame of its own: a first start compiles each one's shaders as it is
	# first drawn (behind the loading screen), so the bar moves between them and names the one under way.
	_spawn_player()
	_loading_step("jet_cockpit")
	if not await _next_frame():
		return
	_lap("frame")
	if not await _spawn_cockpit(true):
		return
	_lap("jet and cockpit")
	_loading_step("jet_weapons")
	if not await _next_frame():
		return
	_lap("frame")
	_setup_views(args)
	_setup_weapons()
	_lap("weapons")
	# The stores as loaded, per station (the line above names only the Arming screen's own picks).
	var st: Dictionary = weapons.stores.stations
	print("stores: %s" % ", ".join(st.keys().map(func(i): return "%d %s x%d" % [i, st[i].w.name, st[i].count])))
	if flight != null and aircraft != null:
		_fit_model_to_flight()
	if not await _next_frame():
		return
	_lap("frame")
	# The nearest base's and the roads' first update (its mask, its signs; _process's from the next frame on), a frame
	# each before the first frame that runs every node (they took 0.2–0.7 s of it on the Iris Xe laptop; together
	# 0.21 s of one frame, warm).
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		Airbases.update_view(to_local(cam.global_position) + origin_shift, terrain)
	_lap("bases")
	if not await _next_frame():
		return
	cam = get_viewport().get_camera_3d()
	if cam != null:
		GroundRoads.update_view(to_local(cam.global_position) + origin_shift, terrain)
	_lap("roads")
	if not await _next_frame():
		return
	_lap("frame")
	_hold(false)
	var shot := args.find("--screenshot")
	if shot >= 0:
		# Captures ignore stray keyboard / mouse input (the window may receive the user's typing).
		set_process_unhandled_input(false)
		var n := args.find("--shots")
		var step := args.find("--orbit-step")
		_screenshot(
			args[shot + 1], int(args[n + 1]) if n >= 0 else 1, deg_to_rad(float(args[step + 1])) if step >= 0 else 0.0
		)


var _start_external := false
var _orbit_arg := -1


## The loading's sub-steps logged with their time (`loading:   jet and cockpit 812 ms`), the long ones found; the
## watchdog's hang line (Settings.loading_step) names the last one done.
func _lap(what: String) -> void:
	if _loading == null:
		return  # a jet switch in flight (_take_over)
	var now := Time.get_ticks_msec()
	print("loading:   %s %d ms" % [what, now - _lap_at])
	_lap_at = now
	Settings.loading_step = "%s, after %s" % [_step_name, what.strip_edges()]


## Modern IAF (its timed log): the frames drawn after the loading that still count as the start (_first_frames).
const FIRST_FRAMES := 10
var _drawn_after := 0


## Modern IAF: the first frames after the loading (on a first start the world's shaders compile while the first is
## drawn) are still the flight's start, paused or not: a hang or an error then is a crash (Settings.loading_step
## "first frames"). The time the first world frame was drawn (at the second frame's start) and the tenth's start are
## logged, the first also as the time since launch (a first start's length, docs/rendering.md §1.6); then the shaders in
## use are checked (Settings.flight_drawn).
func _first_frames() -> void:
	_drawn_after += 1
	if _drawn_after == 2 or _drawn_after == FIRST_FRAMES:
		var what := "first world frame drawn" if _drawn_after == 2 else "frame %d" % _drawn_after
		var now := Time.get_ticks_msec()
		print("loading: %s at %d ms (%.1f s after launch)" % [what, now - _build_at, now / 1000.0])
	if _drawn_after == FIRST_FRAMES:
		get_tree().process_frame.disconnect(_first_frames)
		_frames_log_end()
		Settings.loading_step = ""
		Settings.flight_drawn(self)


## The loading's long frames (over LONG_FRAME_MS) logged with their split and the pipelines Godot compiled in them
## (`loading: frame 2135 ms in scenery: script 1984 ms, draw 151 ms; pipelines draw 0, specialization 14, surface 20`):
## the step whose work the frame did (the sub-steps' lines above it name the parts), script the main loop's work up to
## the draw (this build's steps, every node's process), draw the rendering of the frame (a pipeline Godot compiles
## while drawing makes it wait; specialization and surface ones compile on its worker threads). Until the first frames
## after the loading are drawn. docs/logs.md.
const LONG_FRAME_MS := 100
var _pre_us := 0
var _post_us := Time.get_ticks_usec()
var _pipes: Array[int] = [0, 0, 0]
var _frame_step := "start"


func _frame_pre_draw() -> void:
	_pre_us = Time.get_ticks_usec()


func _frame_post_draw() -> void:
	var now := Time.get_ticks_usec()
	var c: Array[int] = []
	for m in [
		Performance.PIPELINE_COMPILATIONS_DRAW,
		Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
		Performance.PIPELINE_COMPILATIONS_SURFACE
	]:
		c.append(int(Performance.get_monitor(m)))
	if (now - _post_us) / 1000 > LONG_FRAME_MS and _pre_us > _post_us:
		var pipes := PackedInt32Array([c[0] - _pipes[0], c[1] - _pipes[1], c[2] - _pipes[2]])
		IafTelemetry.loading_frame(
			_frame_step, (now - _post_us) / 1000, (_pre_us - _post_us) / 1000, (now - _pre_us) / 1000, pipes
		)
		print(
			(
				"loading: frame %d ms in %s: script %d ms, draw %d ms; pipelines draw %d, specialization %d, surface %d"
				% [
					(now - _post_us) / 1000,
					_frame_step,
					(_pre_us - _post_us) / 1000,
					(now - _pre_us) / 1000,
					c[0] - _pipes[0],
					c[1] - _pipes[1],
					c[2] - _pipes[2]
				]
			)
		)
	_pipes = c
	_post_us = now
	_frame_step = _step_name if Settings.loading_step != "first frames" else "first frames"


func _frames_log_end() -> void:
	if RenderingServer.frame_post_draw.is_connected(_frame_post_draw):
		RenderingServer.frame_pre_draw.disconnect(_frame_pre_draw)
		RenderingServer.frame_post_draw.disconnect(_frame_post_draw)


var _lap_at := Time.get_ticks_msec()
var _build_at := Time.get_ticks_msec()
var _step_name := ""


## What the flight's start still waits for, for the loading watchdog's log line (modern-iaf/flight/loading_screen.gd).
func loading_waits() -> String:
	var g = terrain.height_at(rig.position)
	return (
		(
			"tree paused %s, flight model %s, ground %.0f %% (%d near nodes blocked, height under the jet %s, scenery %s), "
			% [
				get_tree().paused,
				flight != null,
				100.0 * terrain.ground_progress(),
				terrain._blocked_near,
				"none" if g == null else "%.1f m" % g,
				"none" if terrain.scenery == null else str(terrain.scenery.ground_ready()),
			]
		)
		+ ("models to parse %d, views warmed %d" % [_parse_queue.size() if _parse_queue != null else -1, _views_warmed])
	)


## The loading phase now under way, for a loading screen that names its steps (Modern IAF's,
## modern-iaf/docs/front-end.md §7: `step(name, done 0..1)`); the original's screen shows the ground's progress alone.
func _loading_step(step: String, done := 0.0) -> void:
	if step != _step_name and _loading != null:
		_step_name = step
		Settings.loading_step = step
	if _loading != null and _loading.get_child(0).has_method("step"):
		_loading.get_child(0).step(step, done)


## While _ready builds the flight over frames: this node and its children wait (the cockpit hidden), but for the
## terrain (the start area loading) and the loading screen.
func _hold(on: bool) -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	terrain.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT
	_loading.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT
	$CockpitLayer.visible = not on


## Waits for the next frame. `in_ready`: called from _ready, where a scene change's process_frame still fires in this
## frame. (Not frame_post_draw: headless runs never draw.)
## False when the scene left the tree meanwhile or a crash page came up (Modern IAF's Settings.crash: the build stops
## there, its last line names the crash, so the log never reads as a loading that hangs after its steps).
func _next_frame(in_ready := false) -> bool:
	var tree := get_tree()
	if in_ready:
		await tree.process_frame
	await tree.process_frame
	if Settings.get("crashed") == true:
		print("loading: stopped at %s by the crash page (the crash: line above)" % _step_name)
		return false
	return is_inside_tree()


## The render preferences that can change during a flight: Graphics TEXTURED SKY (renderer +4 → 0x7d1944:
## the cloud layer at 7000 m and its whiteout) and our render options (docs/rendering.md).
func apply_render_options() -> void:
	# Clouds Volumetric takes the original layer's place (docs/rendering.md §2.1).
	var vol := Settings.clouds == "volumetric" and VolumetricClouds.supported()
	var layer := Settings.textured_sky and not vol
	if layer and clouds == null:
		clouds = preload("res://shared/terrain/cloud_layer.gd").new()
		clouds.fog_color = ($WorldEnvironment as WorldEnvironment).environment.fog_light_color
		add_child(clouds)
	elif not layer and clouds != null:
		clouds.free()
		clouds = null
	if vol and vclouds == null:
		vclouds = VolumetricClouds.new()
		add_child(vclouds)
		vclouds.attach([camera, chase] as Array[Camera3D])
	elif not vol and vclouds != null:
		vclouds.free()
		vclouds = null
	RenderOptions.apply(get_viewport(), ($WorldEnvironment as WorldEnvironment).environment)
	# Rain (ours, docs/rendering.md §10): the fog, sun and wetness; the drops while it rains.
	Weather.apply_env(($WorldEnvironment as WorldEnvironment).environment, $Sun)
	if Weather.level().is_empty() and weather != null:
		weather.free()
		weather = null
	elif not Weather.level().is_empty():
		if weather == null:
			weather = Weather.new()
			add_child(weather)
		weather.set_level()
	Airbases.apply()
	GroundRoads.apply()
	if clouds != null:
		clouds.set_atmospheric(Settings.sky != "original")
	_tod_t = -INF
	_tod_atmo = Settings.sky != "original"


## The time of day (s since midnight): the mission's start time (misc 0x460) + the mission clock; without a mission
## 11:00 (the briefing preview's fixed time, FUN_00405070).
func time_of_day() -> float:
	if runtime != null:
		return float(runtime.misc.get("0x460", 39600.0)) + runtime.now
	return 39600.0 + _sim_time


## The scene's first shadow split (after _shadow_reach) and the external views' fit of it (_shadow_fit): m beyond the
## followed object or its shadow (about half a jet's length), rounded up to a power of SHADOW_FIT_STEP, at least
## SHADOW_FIT_MIN m, at most SHADOW_FIT_CAP of the second split.
var _split_1 := 0.0
const SHADOW_FIT_M := 10.0
const SHADOW_FIT_MIN := 20.0
const SHADOW_FIT_CAP := 0.8
const SHADOW_FIT_STEP := 1.1


## Shadow reach Far (Settings.shadow_reach): the sun's shadows to 2.5 km, the splits at 40 m (the scene's first; the
## views fit it: _shadow_fit), 200 m and 750 m. Original keeps the scene's 400 m.
func _shadow_reach() -> void:
	if Settings.shadow_reach != "far":
		return
	var sun := $Sun as DirectionalLight3D
	sun.directional_shadow_max_distance = 2500.0
	sun.directional_shadow_split_1 = 40.0 / 2500.0
	sun.directional_shadow_split_2 = 200.0 / 2500.0
	sun.directional_shadow_split_3 = 750.0 / 2500.0


## The original's day / night (FUN_00407920, docs/rendering.md §4), refreshed once a sim second (the stream path
## refreshes after 60 s): the sun's direction and colour (no sun disc at night), the ambient factor, the gradient
## sky's colours from defcolorset.tcs, SHADOWS only 08:00–17:00; at night the atmospheric sky (Extras) gives way to
## the gradient one. The fog colour follows the view's heading every frame (horizon B toward the sun → C → D).
func _update_time_of_day(cam: Camera3D) -> void:
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	var t := time_of_day()
	if Settings.real_sun() and cam != null:  # Modern IAF: the sky over the camera (TimeOfDay.place_at)
		var cp := to_local(cam.global_position)
		TimeOfDay.place_at(Vector2(terrain.world_origin.x + cp.x, terrain.world_origin.y - cp.z))
	if not _tod_cockpit_set and (runtime != null or mission_id < 0):
		# The cockpit's night, once at the start (FUN_004d8eb0 at load: the mission's start time).
		_tod_cockpit_set = true
		cockpit.night = TimeOfDay.cockpit_night(t)
	if absf(t - _tod_t) >= 1.0:
		_tod_t = t
		_tod_sun = TimeOfDay.sun(t)
		if Settings.real_sun():
			_light = TimeOfDay.scene_light(t)
			scene_lux = _light.lux
			RealLook.sun_at(float(_light.sun_el))
			Afterburner.scene_lux = scene_lux
			if _goggles != null and _helmet_mode == 1:  # the goggles' or the night camera's tubes, not the DAS's infrared
				_goggles.get_child(0).material.set_shader_parameter("lux", scene_lux)
		cockpit.daylight = Hud.daylight(_tod_sun)
		_tod_colors = TimeOfDay.colors(fposmod(t, 86400.0) / 60.0)
		var sun := $Sun as DirectionalLight3D
		var d: Vector3 = _tod_sun.dir
		var sd := Vector3(d.x, d.z, -d.y)
		if _sun_moved(sun, sd, _tod_sun.color):
			sun.basis = Basis.looking_at(sd, Vector3.UP if absf(sd.y) < 0.99 else Vector3.FORWARD)
			sun.light_color = _tod_sun.color
		# The scenery's walls away from the sun darker (scenery_palette.gdshaderinc wall_shade): toward the sun, level.
		RenderingServer.global_shader_parameter_set(
			"scenery_sun", Vector3.ZERO if _tod_sun.night else Vector3(-sd.x, 0.0, -sd.z)
		)
		sun.sky_mode = (
			DirectionalLight3D.SKY_MODE_LIGHT_ONLY if _tod_sun.night else DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
		)
		sun.shadow_enabled = Settings.shadows and _tod_sun.shadows
		sun.shadow_opacity = 1.0
		var atmo: bool = Settings.sky != "original" and not _tod_sun.night
		# Atmospheric: the ambient from that sky and the ground's bounce (render_options.gd); else the original's factor.
		env.ambient_light_energy = RenderOptions.SKY_AMBIENT if atmo else float(_tod_sun.ambient) / 0.6
		# Not through the goggles or the helmet's night camera: the glow spreads a base's lamps far wider than a tube's
		# halo, and the gain lifts it over the runway (the sensors' pictures have none either, _sensor_env). An outside
		# view with the goggles down is the naked eye's (_goggles_frame).
		var bare_eye: bool = _goggles == null or not _goggles.visible or not _goggles.get_child(0).visible
		RenderOptions.night_glow(
			env, bare_eye and _tod_sun.night and Settings.particle_effects and not Settings.original_art()
		)
		if NightLights.detailed():
			_night_detailed(sun, env, _tod_sun.night)
		elif _city_lights != null:
			_city_lights.visible = false  # Night lights switched to Original during the flight
		if clouds != null:
			clouds.set_tint(TimeOfDay.NIGHT_LIGHT if _tod_sun.night else Color.WHITE)
		if atmo != _tod_atmo:
			_tod_atmo = atmo
			RenderOptions._apply_sky(env, Settings.sky if atmo else "original", get_world_3d().camera_attributes)
			Weather.apply_env(env, sun)
		RealLook.grade(env)
		_levant_fog = Color(0, 0, 0, 0)
		if atmo:
			var b := RenderOptions.bounce(sun.light_color, float(sun.get_meta("dry_energy", sun.light_energy)), -d.z)
			if Settings.real_sun():
				# The low sun's sky lights the ground too: up to the twilight glow's light on level ground at the horizon,
				# so the ground dims through sunset and does not go dark before it.
				var low := 1.0 - smoothstep(0.0, LOW_SUN_DEG, float(_light.sun_el))
				b += TWILIGHT_GLOW * (low * sun.light_energy * sin(deg_to_rad(TWILIGHT_GLOW_DEG)))
				b.a = 1.0
			b *= lerpf(1.0, RealLook.AMBIENT, RealLook.amount("light"))
			b.a = 1.0
			Weather.set_dry_ambient(env, b)
			if Settings.sky == "levant":
				_levant_fog = RenderOptions.levant_fog(b)
		var mat = env.sky.sky_material if env.sky != null else null
		if mat is ProceduralSkyMaterial and not _tod_colors.is_empty():
			mat.sky_top_color = Weather.fog_tint(_tod_colors.sky)  # the overcast in the rain
	if cam == null or _tod_sun.is_empty():
		return
	var f: Vector3 = -cam.global_basis.z
	var fog := _levant_fog
	if fog.a == 0.0:
		fog = TimeOfDay.fog(_tod_colors, rad_to_deg(atan2(f.x, -f.z)), float(_tod_sun.sun_az))
	fog = Weather.fog_tint(fog)
	if RenderOptions.colour_step(env.fog_light_color, fog):  # each write re-renders the sky's radiance too (Godot 4.8)
		env.fog_light_color = fog
	# Writing the sky material re-renders the sky's radiance (the ambient light) that frame: ≈ 1–4 ms on an Iris Xe,
	# so only when the colour changed by more than an 8-bit step (turning), not every frame.
	var mat2 = env.sky.sky_material if env.sky != null else null
	if mat2 is ProceduralSkyMaterial and RenderOptions.colour_step(mat2.sky_horizon_color, fog):
		mat2.sky_horizon_color = fog
		mat2.ground_horizon_color = fog
		mat2.ground_bottom_color = fog


## Whether the sun goes to direction `dir` in `color`: each move re-renders the radiance of the flight's and the
## cockpit's sky over the next frames (2 × 2–3 ms of the GPU on an Iris Xe; docs/rendering.md §1.10), so in steps too
## small to see: SUN_STEP (12 s of the real sun) or a step of its colour.
const SUN_STEP := deg_to_rad(0.05)


func _sun_moved(sun: DirectionalLight3D, dir: Vector3, color: Color) -> bool:
	return (-sun.basis.z).angle_to(dir) > SUN_STEP or RenderOptions.colour_step(sun.light_color, color, 0.5 / 255.0)


## Detailed night lights at night: the moon lights the ground from its spot in the sky, the stars and the moon show,
## the light points glow at full strength, every airbase and town has its lights.
func _night_detailed(sun: DirectionalLight3D, env: Environment, night: bool) -> void:
	# The 3D scene renders at the upscaling's scale (Quality / Balanced): the glows' pixel sizes are its rows.
	var rows := get_viewport().get_visible_rect().size.y * get_viewport().scaling_3d_scale
	NightLights.set_gain(night, env.fog_density, rows)
	Scenery.night = night  # the scenery's lit windows
	Airbases.BaseFurniture.set_night(night)
	if _night_sky == null:
		_night_sky = NightLights.sky(Settings.real_sun())
		add_child(_night_sky)
	_night_sky.visible = night
	if night and _airbase_lights == null:
		_airbase_lights = AirbaseLights.new()
		_airbase_lights.setup(self)
		add_child(_airbase_lights)
	if _airbase_lights != null:
		_airbase_lights.visible = night
	if night and _city_lights == null and CityLights.available():
		_city_lights = CityLights.new()
		_city_lights.setup(self)
		add_child(_city_lights)
	if _city_lights != null:
		_city_lights.visible = night
		_city_lights.set_view(env.fog_density, rows)
	for m: MeshInstance3D in _night_sky.get_children():
		m.material_override.set_shader_parameter("vp_h", rows)
	if night and Settings.real_sun():
		_real_night(sun, env)
	elif night:
		sun.basis = Basis.looking_at(-NightLights.moon_dir(), Vector3.UP)
		sun.light_color = NightLights.MOON_LIGHT
		env.ambient_light_energy = NightLights.MOON_AMBIENT / 0.6


## Modern IAF's night (modern-iaf/docs/terrain.md §17.1) by its light, TimeOfDay.scene_light (lux), as the eye adapted
## to the dark sees it: a level (lux / FULL_MOON_LUX)^NIGHT_CURVE (1 under a full moon at the zenith; inferred). The
## ambient NIGHT_AMBIENT × the level (at most the sunset's, the original's 0.2), the moon's own light from its place
## by its own level (no shadows), the moon at its place and phase, the stars at theirs, fading in through the
## nautical twilight and under a bright moon; the Volumetric clouds' night light by the level (dark on a moonless
## night).
const NIGHT_CURVE := 0.4
const NIGHT_AMBIENT := 0.12
## The twilight glow's middle over the horizon (°) and its light with the sun on the horizon (inferred from twilight
## photographs: the sand and the walls that face it are about as bright as the sky opposite).
const TWILIGHT_GLOW_DEG := 50.0
const TWILIGHT_SHADOW := 0.85  # its shadows' depth: a wide light's are soft
const TWILIGHT_GLOW := Color(0.46, 0.34, 0.26)
const TWILIGHT_FALL := 1.6  # its light's power of the share of civil twilight left (1 at sunset, 0 at 6° down)
const LOW_SUN_DEG := 8.0  # by day the glow's light comes in from this height of the sun (°) down
## Modern IAF: the scene's light (TimeOfDay.scene_light, refreshed once a sim second), the one value the night's
## look and the night-vision goggles' picture follow (lux; -1: the 1998 game, none).
var scene_lux := -1.0
var _light := {}


func _real_night(sun: DirectionalLight3D, env: Environment) -> void:
	var nl := _light
	var m: Dictionary = nl.moon
	var g := func(v: Vector3) -> Vector3: return Vector3(v.x, v.z, -v.y)  # ENU to Godot
	var md: Vector3 = g.call(m.dir)
	var level := pow(nl.lux / TimeOfDay.FULL_MOON_LUX, NIGHT_CURVE)
	env.ambient_light_energy = minf(NIGHT_AMBIENT * level, 0.2 / 0.6)
	sun.basis = Basis.looking_at(-md, Vector3.UP if absf(md.y) < 0.99 else Vector3.FORWARD)
	sun.light_color = NightLights.MOON_LIGHT * pow(nl.moon_lux / TimeOfDay.FULL_MOON_LUX, NIGHT_CURVE)
	# Civil twilight: the glow over the place the sun is under lights what faces it, warm, more than the moon does.
	var glow := pow(smoothstep(-6.0, 0.0, float(nl.sun_el)), TWILIGHT_FALL)
	if glow > 0.0:
		var az := deg_to_rad(float(_tod_sun.sun_az))
		var el := deg_to_rad(TWILIGHT_GLOW_DEG)
		sun.basis = Basis.looking_at(-Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)), Vector3.UP)
		sun.light_color = sun.light_color.lerp(TWILIGHT_GLOW, glow)
	# The glow's shadows, fading out with it; no moon shadows: their cost is the day's, beyond the night's budget
	# (terrain.md §17.1).
	sun.shadow_enabled = Settings.shadows and glow > 0.3
	sun.shadow_opacity = smoothstep(0.3, 1.0, glow) * TWILIGHT_SHADOW
	var stars: float = smoothstep(-4.0, -12.0, float(nl.sun_el)) / (1.0 + float(nl.moon_lux) / 0.1)
	NightLights.sky_at(
		_night_sky, TimeOfDay.sidereal(TimeOfDay.j2000_days(time_of_day())), md, g.call(m.sun), float(m.phase), stars
	)
	VolumetricClouds.night_level = clampf(level, 0.05, 1.5)


var _night_sky: Node3D
## Detailed night lights: every airbase's runway, approach, taxiway and apron lights (airbase_lights.gd).
var _airbase_lights: Node3D
## Detailed night lights: the towns' lights from the scenery's buildings (city_lights.gd).
var _city_lights: Node3D
## Rain (ours, terrain/weather.gd): the drops while Settings.rain is not "off", else null.
var weather: Node3D


## The cameras start in the cockpit (`--external`: chase; `--orbit yaw pitch dist`: the chase camera's orbit
## heading (ours: 180 = behind) / pitch (ours: negative = above) / distance for test poses).
func _setup_views(args: PackedStringArray) -> void:
	views.player = rig
	views.ground_at = scene_ground
	views.frame = self
	chase.keep_aspect = Camera3D.KEEP_HEIGHT
	# One 50° horizontal field across the original 640×480 for every view (docs/views.md §4): the
	# cockpit's 686.2 px focal length over 480 rows.
	chase.fov = rad_to_deg(2.0 * atan(240.0 / (320.0 / tan(deg_to_rad(25.0)))))
	if _start_external or _orbit_arg >= 0:
		in_cockpit = false
	if _orbit_arg >= 0:
		views.orbit_heading = deg_to_rad(float(args[_orbit_arg + 1])) - PI
		views.orbit_pitch = -deg_to_rad(float(args[_orbit_arg + 2]))
		views.dist = float(args[_orbit_arg + 3])
		views.dmin = minf(views.dmin, views.dist)


## The player's stores and weapons: the mission entity's loadout when it is the player's type, else the type's
## default load (its object in the mission's, or the default, object database).
func _setup_weapons() -> void:
	var bdb := mission_bdb
	if bdb.is_empty():
		bdb = Settings.load_json(Settings.converted("missions/%s.json" % Settings.default_bdb()))
	var obj := mission_object
	if obj.is_empty() or int(obj.get("0x5b4", -1)) != player.type:
		# Another jet picked on the Jet list (or an unflyable mission jet): the player's type and its load.
		obj = _player_object(bdb)
	var ent := mission_entity if int(mission_object.get("0x5b4", -1)) == player.type else {}
	weapons = preload("res://shared/weapons/player_weapons.gd").new()
	weapons.lock_threat_fix = _all_better or Settings.better.get("fix_lock_threat", false)
	add_child(weapons)
	weapons.setup(self, ent, obj, bdb, AircraftModel.load_descriptor(player.plane))
	cockpit.hud.host_world_to_scene = world_to_global  # projected through the camera: the global frame
	cockpit.hud.host_ground = func(x: float, y: float):
		var g = terrain.height_at(world_to_scene(Vector3(x, y, 0.0)))
		return g
	cockpit.on_station_select = weapons.select_station
	# Ours, Modern IAF's F-16 up-front controls (cockpit.gd ufc_press): the steerpoint through the autopilot, an edited
	# route to the flight model's autopilot, the MODE page's master mode, the MARK page's sensor points.
	cockpit.on_steer = func(i: int):
		if autopilot != null:
			autopilot.set_waypoint(i)
		else:
			cockpit.current_waypoint = i
	cockpit.on_route_changed = func():
		if flight != null:
			flight.ap_set_route(_route_points())
	cockpit.on_ins_pp = func():
		if flight != null:
			flight.ins_new_pp()
	cockpit.on_dlvry = func(): weapons.release_mode_changed()
	cockpit.on_master = func(aa: bool):
		if aa:
			weapons.select_aa()
		else:
			weapons.select_ag()
	# The F-15I's A/P key and autopilot submenu: the A key's cycle (off, level, NAV) stepped to the mode asked for.
	cockpit.on_autopilot = _on_autopilot
	cockpit.mark_points = mark_points
	cockpit.on_ripple_event = weapons.ripple_event
	weapons.bomb_burst_fix = Settings.better.get("fix_bomb_burst", false)
	weapons.hud_clip = cockpit.hud.ccip_clip
	cockpit.on_radar_event = weapons.radar_event
	cockpit.on_mfd_event = weapons.mfd_event
	cockpit.on_flir = weapons.flir_on


## The EO picture (docs/mfd.md: view slot 1, type 0xb, rendered as viewport 1 into the MFD's video rect): a
## camera in a SubViewport of the same world at the jet (or the launched TV weapon it rides), heading / pitch = the
## jet's (or the frozen base) + az / el, roll 0, 50° / zoom across its width; rendered only while an MFD shows page 5 or
## 6 with the cockpit drawn.
var eo_viewport: SubViewport
var eo_camera: Camera3D
## Ours, Modern IAF's targeting pods (modern-iaf/docs/research/pods.md §3.1): the EO picture as the pod's monochrome
## video (pod_video.gdshader, in the TGP's mode cockpit.eo.video), a pass every pod format draws (cockpit.eo_video).
var eo_video: SubViewport
## The full-screen weapon MFD (Z, docs/mfd.md §3): the overlay (shared/cockpit/fs_mfd.gd) while weapons.full_screen.
var fs_mfd: Control


## Z (event 0x1f, FUN_004cd630 case 0x1f): the full-screen weapon MFD on / off (player_weapons.full_screen_key), then
## always the cockpit or the HUD-only view, the last F1 choice (DAT_0083370c); the head back to straight ahead.
func _full_screen_key() -> void:
	if weapons == null or fatal_hit or ejected:
		return
	weapons.full_screen_key()
	views.set_cockpit(Views.HUD_ONLY if views.hud_pref else Views.COCKPIT)


## The flying TV weapon destroyed in the full-screen MFD (event 0x4d): a fly-by of the impact (FUN_005808c0: {300,
## 700, 300} m, two random angles in ±π, 6.0, type 0x13; the angle slots UNCERTAIN).
func full_screen_impact(world: Vector3) -> void:
	var at := Node3D.new()
	add_child(at)
	at.position = world_to_scene(world)
	get_tree().create_timer(30.0, false).timeout.connect(at.queue_free)
	views.set_orbit(at, [300.0, 700.0, 300.0, randf_range(-PI, PI), 0.0, randf_range(-PI, PI)], 6.0, Views.FLYBY, true)


## Per frame: the overlay replaces the world view, panel, HUD, MFDs and console (view mode 0xb, FUN_00520980 skips
## viewport 0); it opens on the last MFD showing page 5 / 6, else the first (FUN_0051f610).
func _update_full_screen() -> void:
	var on: bool = weapons != null and weapons.full_screen
	if on and fs_mfd == null:
		# Below the flight overlay (15): the message boxes, PAUSE and the On-The-Fly menu are drawn over it.
		var layer := CanvasLayer.new()
		layer.layer = 14
		add_child(layer)
		fs_mfd = preload("res://shared/cockpit/fs_mfd.gd").new()
		fs_mfd.cockpit = cockpit
		layer.add_child(fs_mfd)
		fs_mfd.mfd_index = 0
		for i in cockpit.mfds.size():
			if cockpit.mfds[i].page in [5, 6]:
				fs_mfd.mfd_index = i
	elif not on and fs_mfd != null:
		fs_mfd.get_parent().queue_free()
		fs_mfd = null
	cockpit.visible = not on
	get_viewport().disable_3d = on
	if on:
		fs_mfd.picture = eo_viewport.get_texture() if eo_viewport != null else null
		if eo_video != null and weapons.eo.mode == weapons.eo.FLIR:
			fs_mfd.picture = eo_video.get_texture()  # Modern IAF: the pod's monochrome video
		fs_mfd.waypoint_at = null
		if eo_camera != null and cockpit.current_waypoint < route.size():
			var w: Vector2 = route[cockpit.current_waypoint].world
			var g = terrain.height_at(world_to_scene(Vector3(w.x, w.y, 0.0)))
			var sp := to_global(world_to_scene(Vector3(w.x, w.y, g if g != null else 0.0)))
			if not eo_camera.is_position_behind(sp):
				var px: Vector2 = eo_camera.unproject_position(sp) / fs_mfd._s()
				fs_mfd.waypoint_at = fs_mfd.render_rect.position + px
				fs_mfd.waypoint_label = (
					"T"
					if int(route[cockpit.current_waypoint].get("action", 0)) == 5
					else str(cockpit.current_waypoint + 1)
				)


## A view narrower than this (degrees, vertical) at this window's height is zoomed (_update_looks); one under
## LOOK_MIN_ZOOM times finer is not.
const LOOK_FOV_DEG := 60.0
const LOOK_MIN_ZOOM := 1.3
## A camera this far from the jet (m) gets the ground around it at full detail too.
const LOOK_AWAY_M := 1000.0


## Ours, the F-15I's display frame (f15_mpd.gd): display `m` shows a format with the pod's or a weapon's video.
func _f15_video(m) -> bool:
	return m.f15 != null and String(cockpit.mpd.state(m.index).shown) in ["TGT_IR", "WPN1", "WPN2"]


func _update_eo_view() -> void:
	var full: bool = weapons != null and weapons.full_screen
	var show: bool = (
		weapons != null
		and weapons.eo.camera
		and (full or views.cockpit_drawn() and cockpit.mfds.any(func(m): return m.page in [5, 6] or _f15_video(m)))
	)
	if eo_viewport == null:
		if not show:
			return
		eo_viewport = SubViewport.new()
		eo_viewport.world_3d = get_viewport().world_3d
		eo_camera = Camera3D.new()
		eo_camera.keep_aspect = Camera3D.KEEP_WIDTH
		eo_camera.cull_mask &= ~(1 << (weapons.eo.SELF_LAYER - 1))  # not the flying TV weapon it rides in
		eo_camera.cull_mask &= ~(VolumetricClouds.LAYER | VolumetricClouds.VIEW_LAYERS)  # the views' clouds' quads
		eo_viewport.add_child(eo_camera)
		add_child(eo_viewport)
		cockpit.eo_texture = eo_viewport.get_texture()
	eo_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if eo_video != null:
		eo_video.render_target_update_mode = eo_viewport.render_target_update_mode
	if not show:
		return
	# The MFD's 112 px video rect, or the full-screen RENDER_RECT 385×382 (the window height over 480).
	var px := maxi(int(round(112.0 * cockpit.ui_scale())), 16)
	var s := get_viewport().get_visible_rect().size.y / 480.0
	eo_viewport.size = Vector2i(int(385 * s), int(382 * s)) if full else Vector2i(px, px)
	_update_eo_video()
	eo_camera.near = camera.near
	eo_camera.far = camera.far
	eo_camera.fov = weapons.eo.FOV_DEG / weapons.eo.zoom
	_sensor_look(eo_camera, Settings.modern_mfds() and weapons.eo.mode == weapons.eo.FLIR and _pod_video() != 2)
	var eye: Vector3 = rig.position if weapons.eo_eye == null else world_to_scene(weapons.eo_eye)
	var w: Vector3 = scene_to_world(eye)
	var ahead: Vector3 = world_to_scene(w + weapons.eo_dir * 1000.0)
	eo_camera.current = true
	eo_camera.look_at_from_position(to_global(eye), to_global(ahead), Vector3.UP)  # its own viewport: global


## A sensor picture's environment (the pod's / weapon's, the DAS's): the world's (null) unless the night glow is on
## (RenderOptions.night_glow), then a copy of it this frame without the glow. The city lights keep their least size in
## pixels, so in a picture this small they overlap, pass the glow's threshold and bloom over all of it (a grey picture).
func _sensor_env() -> Environment:
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	if not env.glow_enabled:
		return null
	env = env.duplicate()
	env.glow_enabled = false
	return env


## The pass of a pod's and the DAS's video.
const POD_VIDEO := preload("res://shared/cockpit/pod_video.gdshader")


## The pod's picture mode (iaf_avionics::eo::VIDEO): 0 white-hot, 1 black-hot, 2 the television.
func _pod_video() -> int:
	return int(cockpit.eo.get("video", 0))


## An infrared picture's environment (docs/rendering.md §8.4): no light but a flat one that shows the colour of what has
## no heat of its own (cockpit/ir_heat.gdshaderinc), a cold black sky, and the air's warmth at the horizon and over the
## far ground.
var _ir_env: Environment
## An infrared camera's attributes: the world's auto-exposure off.
var _ir_attributes: CameraAttributesPractical
## The air's heat (heat.gdshaderinc's R, G), which the sky has at the horizon (ir_sky.gdshader) and the far ground fades
## into: from IR_RANGE.x to IR_RANGE.y m (inferred), before the terrain's data ends in most of the theatre; in thick
## weather nearer, by IR_HAZE, the infrared's share of the scene's haze (inferred: infrared light passes haze better).
const IR_AIR := Color(0.38, 0.38, 0.0)
const IR_HAZE := 0.12
const IR_RANGE := Vector2(10000.0, 90000.0)


## Sensor camera `cam`'s look: an infrared picture (heat.gdshaderinc), else the lit scene's.
func _sensor_look(cam: Camera3D, infrared: bool) -> void:
	# Softens the hard one-pixel steps of far edges (a coast) in these small pictures.
	var vp := cam.get_viewport()
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if infrared else Viewport.SCREEN_SPACE_AA_DISABLED
	if not infrared:
		cam.cull_mask |= NightLights.LAYER
		cam.environment = _sensor_env()
		cam.attributes = null
		return
	if _ir_env == null:
		_ir_env = Environment.new()
		var sky := ShaderMaterial.new()
		sky.shader = preload("res://shared/terrain/ir_sky.gdshader")
		sky.set_shader_parameter("air", Vector2(IR_AIR.r, IR_AIR.g))
		_ir_env.background_mode = Environment.BG_SKY
		_ir_env.sky = Sky.new()
		_ir_env.sky.radiance_size = Sky.RADIANCE_SIZE_32
		_ir_env.sky.sky_material = sky
		_ir_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_ir_env.ambient_light_color = Color.WHITE
		_ir_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		_ir_env.fog_enabled = true
		_ir_env.fog_mode = Environment.FOG_MODE_DEPTH
		_ir_env.fog_density = 1.0
		_ir_env.fog_depth_curve = 1.0
		_ir_env.fog_light_color = IR_AIR.linear_to_srgb()
		_ir_env.fog_sky_affect = 0.0
		_ir_attributes = CameraAttributesPractical.new()
		$Sun.layers = NightLights.LAYER
	var haze := ($WorldEnvironment as WorldEnvironment).environment.fog_density * IR_HAZE
	var near := minf(1.0, 3.0 / maxf(haze * IR_RANGE.y, 1e-6))  # 3 / haze: where 5 % comes through
	_ir_env.fog_depth_begin = IR_RANGE.x * near
	_ir_env.fog_depth_end = IR_RANGE.y * near
	RenderOptions.ir_drawn = true
	if vclouds != null:
		vclouds.ir_mat.set_shader_parameter("haze", IR_RANGE * near)
	cam.cull_mask &= ~NightLights.LAYER
	cam.environment = _ir_env
	cam.attributes = _ir_attributes


## The infrared picture of the main view itself: the F-35I helmet's DAS video (all of it) or the navigation pod's
## picture on the HUD (nav_pod.gd `region`, the HUD's part of the view): the main camera's place and projection, at
## IR_SCALE of its pixels; rendered only while one of them shows.
var ir_viewport: SubViewport
var ir_camera: Camera3D
const IR_SCALE := 0.5


func _update_ir_view() -> void:
	var region := Rect2()  # in the view's UV
	var helmet: bool = _helmet_mode == 2 and _goggles != null and _goggles.visible
	# The helmet's video covers the world: the main camera draws only the cockpit's picture (cockpit_origin.gd), which
	# the video leaves clear.
	var cockpit_on: bool = helmet and cockpit_origin != null and cockpit_origin.drawn()
	if cockpit_on != (camera.cull_mask == VolumetricClouds.LAYER):
		camera.cull_mask = VolumetricClouds.LAYER if cockpit_on else 0xFFFFF & ~VolumetricClouds.VIEW_LAYERS
	if helmet:
		region = Rect2(0.0, 0.0, 1.0, 1.0)
	elif weapons != null and weapons.nav != null and weapons.nav.picture_on() and views.cockpit_like():
		region = weapons.nav.region
	var main := get_viewport().get_camera_3d()
	var show := region.has_area() and main != null
	if ir_viewport == null:
		if not show:
			return
		ir_viewport = SubViewport.new()
		ir_viewport.world_3d = get_viewport().world_3d
		ir_camera = Camera3D.new()
		ir_camera.cull_mask &= ~(VolumetricClouds.LAYER | VolumetricClouds.VIEW_LAYERS)  # the views' clouds' quads
		ir_viewport.add_child(ir_camera)
		add_child(ir_viewport)
	ir_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if not show:
		return
	ir_viewport.size = Vector2i((get_viewport().get_visible_rect().size * region.size * IR_SCALE).round()).maxi(16)
	# The region's part of the main camera's near plane: x = (ndc + p.z.x) · near / p.x.x, y likewise.
	var p := main.get_camera_projection()
	var c := region.get_center() * 2.0 - Vector2.ONE
	var k := Vector2(main.near / p.x.x, main.near / p.y.y)
	var at := Vector2((c.x + p.z.x) * k.x, (-c.y + p.z.y) * k.y)
	ir_camera.set_frustum(2.0 * region.size.y * k.y, at, main.near, main.far)
	_sensor_look(ir_camera, true)
	ir_camera.current = true
	ir_camera.global_transform = main.global_transform
	var mat: ShaderMaterial
	if helmet:
		(_goggles.get_child(1) as TextureRect).texture = ir_viewport.get_texture()
		mat = _goggles.get_child(1).material
		mat.set_shader_parameter("cockpit", cockpit_origin.viewport.get_texture() if cockpit_on else null)
	else:
		mat = weapons.nav.picture_material()
		mat.set_shader_parameter("picture", ir_viewport.get_texture())
	mat.set_shader_parameter("day", TimeOfDay.heat_day(time_of_day()))


## The pod's video pass (eo_video), Modern IAF only: the 1998 game's pages keep the view's colours.
func _update_eo_video() -> void:
	if not Settings.modern_mfds():
		return
	if eo_video == null:
		eo_video = SubViewport.new()
		eo_video.disable_3d = true
		var r := TextureRect.new()
		r.texture = eo_viewport.get_texture()
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat := ShaderMaterial.new()
		mat.shader = POD_VIDEO
		r.material = mat
		eo_video.add_child(r)
		add_child(eo_video)
		cockpit.eo_video = eo_video.get_texture()
	eo_video.size = eo_viewport.size
	eo_video.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var video: ShaderMaterial = eo_video.get_child(0).material
	video.set_shader_parameter("video", _pod_video())
	video.set_shader_parameter("day", TimeOfDay.heat_day(time_of_day()))


## The views the terrain refines for besides the jet (terrain.gd `looks`): the active camera when its field of view is
## narrower than LOOK_FOV_DEG or it is over LOOK_AWAY_M from the jet (an F-key view on a far unit: the ground all
## around it at the jet's detail), and the TV / EO picture while shown. A view's zoom compares its pixel's angle with a
## LOOK_FOV_DEG view's on this window, so the 112 px MFD picture counts less than the full-screen one.
func _update_looks() -> void:
	var looks := []
	var h := maxf(1.0, get_viewport().get_visible_rect().size.y)
	var ref := deg_to_rad(LOOK_FOV_DEG) / h
	for cam in [get_viewport().get_camera_3d(), eo_camera]:
		if cam == null or not is_instance_valid(cam):
			continue
		if (
			cam == eo_camera
			and (eo_viewport == null or eo_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		):
			continue
		var at: Vector3 = to_local(cam.global_position)
		var g = terrain.height_at(at)
		var above := maxf(0.0, at.y - (g if g != null else 0.0))
		if cam != eo_camera and at.distance_to(rig.position) > LOOK_AWAY_M:
			looks.append([at, Vector3.FORWARD, -1.0, 1.0, above])
		var px := float(eo_viewport.size.y) if cam == eo_camera else h
		var zoom := ref / (deg_to_rad(cam.fov) / px)
		if zoom > LOOK_MIN_ZOOM:
			var half := deg_to_rad(cam.fov) * 0.5 * maxf(1.0, cam.get_viewport().get_visible_rect().size.aspect())
			looks.append([at, -cam.global_transform.basis.z, cos(half), zoom, above])
	terrain.looks = looks


## Waits for the terrain in range (bounded), measures fps, saves a PNG and quits. `--shots N` saves N
## consecutive frames (path_00.png ..), turning the external camera `--orbit-step` degrees per frame
## (flicker / popping checks).
func _screenshot(path: String, shots := 1, orbit_step := 0.0) -> void:
	var t0 := Time.get_ticks_msec()
	while terrain.missing_after_frame() and Time.get_ticks_msec() - t0 < SCREENSHOT_TIMEOUT_MS:
		await get_tree().process_frame
	print("terrain loaded in %d ms" % (Time.get_ticks_msec() - t0))
	_keep_above_ground()
	var f0 := Engine.get_frames_drawn()
	var m0 := Time.get_ticks_msec()
	for i in 120:
		await get_tree().process_frame
	print(
		"average %.1f fps over 120 frames" % (1000.0 * (Engine.get_frames_drawn() - f0) / (Time.get_ticks_msec() - m0))
	)
	if shots > 1:
		for i in shots:
			views.orbit_heading += orbit_step
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(path.get_basename() + "_%02d.png" % i)
		get_tree().quit()
		return
	preload("res://shared/util/img.gd").screenshot_and_quit(self, path)


## Where the flight starts: the chosen mission's player aircraft (on the ground, like the original's
## ground start: gear down, flaps down, brakes on, idle), `--at`, or free flight over the terrain.
func _choose_start(args: PackedStringArray) -> void:
	mission_id = Settings.mission_id
	var m := args.find("--mission")
	if m >= 0:
		mission_id = int(args[m + 1])
	var player := _mission_player() if mission_id >= 0 else {}
	var at := args.find("--at")
	var origin: Vector2
	var alt := 2500.0
	var heading := 0.0
	var pitch := 0.0
	var roll := 0.0
	if at >= 0:
		origin = Vector2(float(args[at + 1]), float(args[at + 2]))
		alt = float(args[at + 3])
		heading = float(args[at + 4])
		pitch = float(args[at + 5])
		roll = float(args[at + 6]) if args.size() > at + 6 and args[at + 6].is_valid_float() else 0.0
	elif not player.is_empty():
		origin = Vector2(player["0x2e4"], player["0x2ee"])
		alt = float(player["0x2f8"])
		heading = float(player["0x302"])
		# FUN_005a5820: airborne above 800 m unless at a base (the base with the nearest lineup point:
		# within 5 km / 15 m of its tower); a ground start has gear down, full flaps, brakes on, throttle 0,
		# and the engine runs only within 100 m of the lineup point (docs/ai.md §7.1).
		var rule: Vector2i = (
			ClassDB.class_call_static("IafFlight", "start_rule", Settings.own_dir(), origin.x, origin.y, alt)
			if ClassDB.class_exists("IafFlight")
			else Vector2i.ZERO
		)
		var near_base := rule.x != 0
		start_engine_on = rule.y != 0
		start_airborne = alt > 800.0 and not near_base
		if not start_airborne:
			gear_down = true
			flaps = 1.0
			brakes = true
			throttle = 0.0
	else:
		origin = terrain.centre_world()
	start_pitch = pitch
	start_roll = roll
	terrain.world_origin = origin
	rig.position = Vector3(0, alt, 0)
	# Heading is clockwise from north (-Z); Godot's yaw is counter-clockwise.
	rig.basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(-heading), deg_to_rad(-roll)), EULER_ORDER_YXZ)


## The player's aircraft entity from a mission (menu id -> missionlist -> main .mis): the leader of
## the flight picked on the TSD, else of flight 1, 2, 3, 4 (mission_runtime.gd player_flight(),
## FUN_004bb439). It starts at that entity's position, altitude and heading (start rules in
## _choose_start). Only the F-16 flies today: another jet type is logged and flown as the F-16.
func _mission_player() -> Dictionary:
	var files := MissionRuntime.mission_files(mission_id)
	if files.is_empty():
		push_error("mission %d not found — run tools/setup-cli.sh" % mission_id)
		return {}
	mission_name = files[0].name
	_start_files = files
	var mission: Dictionary = files[0].data
	if mission.is_empty():
		return {}
	var pf: Dictionary = MissionRuntime.player_flight(mission, Settings.player_flight)
	if pf.is_empty():
		print("mission %d has no flight 1..4: free flight" % mission_id)
		return {}
	var e: Dictionary = pf.entity
	player_entity_id = int(e["0x1e"])
	player_flight_number = int(pf.flight)
	mission_bdb = MissionRuntime.load_bdb(mission)
	var obj: Dictionary = MissionRuntime.bdb_objects(mission_bdb).get(int(e.get("0x2c6", -1)), {})
	mission_entity = e
	mission_object = obj
	print(
		(
			'mission %d "%s": player %s (flight %d, type %d)'
			% [mission_id, mission_name, e.get("0x2bc", ""), player_flight_number, int(obj.get("0x5b4", -1))]
		)
	)
	_load_route(mission, player_entity_id)
	return e


## Drag chute (Shift+B, event 0x17 FUN_005a2500, docs/part-animation.md): 0 → 1 (armed) in the air, 0 → 2
## (deployed) on the ground, 2 → 3 (jettisoned); armed deploys at touchdown. Only the jets with a chute
## (the model's Parach part). The original's is visual only (no drag reads it, docs/flight-model.md); the Real
## flight data set gives it its drag (Params::chute_cd, docs/real-aircraft.md §2.2).
var drag_chute := 0


func _chute_key() -> void:
	if aircraft == null or aircraft.part_node("Parach") == null:
		return
	var ground: bool = flight != null and flight.state().on_ground
	if drag_chute == 0:
		drag_chute = 2 if ground else 1
	elif drag_chute == 2:
		drag_chute = 3


## The player's aircraft: the Jet list's pick (training missions, Settings.jet_id ≥ 0), else the mission's jet
## (free flight: the F-16). Its cockpit replaces the scene's default one before anything reads it.
func _choose_player() -> void:
	var jet := int(mission_object.get("0x5b4", PlayerAircraft.FALLBACK))
	if Settings.jet_id >= 0:
		jet = PlayerAircraft.jet_type(Settings.jet_id) if PlayerAircraft.jet_type(Settings.jet_id) >= 0 else jet
	player = PlayerAircraft.profile(jet)
	if player.type != jet:
		print("jet type %d is AI-only (as in the original): flying the %s" % [jet, player.fm_section])
	print(
		(
			"jet: %s (type %d, model %s, cockpit %s), Arming picks %s"
			% [player.fm_section, player.type, player.plane, player.cockpit_dir, Settings.arm_loadouts]
		)
	)
	if cockpit.cockpit_dir != player.cockpit_dir:
		cockpit.load_cockpit(player.cockpit_dir)
	cockpit.hud_key = Settings.airframe(player.type).get("hud", "")
	cockpit.fit_ins(float(Settings.airframe(player.type).get("ins", {}).get("drift_nm_h", 0.0)))
	cockpit.fit_displays(Settings.airframe(player.type).get("displays", {}))
	cockpit.twin_engines = player.twin


## The mission and its base missions (missionlist) run by the mission runtime
## (shared/mission/mission_runtime.gd, docs/mission-runtime.md). Every placed entity with a model is
## drawn (entity type 0x2c6 -> bdb object -> Present record 0x53c -> converted model); scripts
## hide / show / move them. Ground objects sit on the terrain (UNCERTAIN whether the original
## snaps them or uses the entity altitude, which matches here).
var runtime: Node
## AI aircraft (shared/ai/ai_flights.gd); `ai.contacts()` for radar / RWR.
var ai: Node
var _voice: AudioStreamPlayer
## The console (docs/mission-runtime.md §3.3): 40 slots, every push moves the lines back one slot;
## an empty line is pushed every 3 s of sim time (also on the first frame), so a line lasts ~39-42 s.
const CONSOLE_SLOTS := 40
## The map edge's console line (the default of [Localization] EndWorld, FUN_005ba940).
const END_WORLD_TEXT := "You are about to enter a storm. Strong winds and turbulence are ahead of you. Turn back now!"
var _console: Array[String] = []
var _console_tick := -1.0
## DAT_0062f064 (Shift+D): the console takes messages; off skips every one (the 3 s ticker still runs).
var text_messages := true
var _sim_time := 0.0
var _msgbox: Control

## The mission's files as _mission_player read them (read only: the model list of _parse_ahead).
var _start_files := []

## Parses the mission's models while the ground loads (Gltf.parse_ahead on worker threads, already started on the
## mission screens by terrain_preload.gd; Gltf.model here once a file is parsed, for up to PARSE_FINISH_MS a frame):
## every model _spawn_mission_objects and the AI's jets draw (TerrainPreload.mission_models). The flight waits for
## them too (a hitch at the start otherwise).
const PARSE_FINISH_MS := 12


func _parse_ahead() -> void:
	if _parse_queue == null:
		_parse_queue = TerrainPreload.mission_models(_start_files, mission_bdb)
		if not Settings.original_art():
			_parse_queue.append(CHUTE_MODEL)
		_parse_total = _parse_queue.size()
		Gltf.parse_ahead(_parse_queue)
	var t0 := Time.get_ticks_msec()
	for p in _parse_queue.filter(func(q): return Gltf.parsed_ahead(q)):
		if Time.get_ticks_msec() - t0 >= PARSE_FINISH_MS:
			break
		Gltf.model(p)
		_parse_queue.erase(p)


func _spawn_mission_objects() -> void:
	if mission_id < 0:
		return
	var files: Array = (
		MissionRuntime.mission_files(mission_id).map(func(f): return f.data).filter(func(m): return not m.is_empty())
	)
	if files.is_empty():
		return
	var bdb := MissionRuntime.load_bdb(files[0])
	var objs := MissionRuntime.bdb_objects(bdb)
	var paths: Dictionary = Settings.load_json(Settings.converted("objects/objects.json")).get(
		String(files[0].bdb).to_lower(), {}
	)
	# Present record 0x65e: the model's uniform scale (FUN_00593b60, default 10.0 before version 5), applied by
	# the original's mesh loader (FUN_0041bb00 → IDirect3DRMMeshBuilder::Scale) about the model origin.
	var scales := {}
	for pr in bdb.get("present", {}).get("items", []):
		scales[int(pr.get("0x1e", -1))] = float(pr.get("0x65e", 10.0))
	runtime = MissionRuntime.new()
	add_child(runtime)
	runtime.setup(self, files, bdb, player_entity_id)
	# Test pose: --hour H starts the mission at H o'clock (the start time misc 0x460).
	var hour := OS.get_cmdline_user_args().find("--hour")
	if hour >= 0:
		runtime.misc["0x460"] = float(OS.get_cmdline_user_args()[hour + 1]) * 3600.0
	# AI aircraft (docs/ai.md): brain-controlled jets fly the flight model under their autopilot.
	if ClassDB.class_exists("IafFlight"):
		ClassDB.class_call_static("IafFlight", "ap_reset_hangars")
		ai = preload("res://shared/ai/ai_flights.gd").new()
		add_child(ai)
		ai.setup(self, runtime, bdb, files)
		if not Settings.original_art():
			crew_out = CrewEjections.new()
			crew_out.host = self
			add_child(crew_out)
	runtime.subtitle.connect(_on_subtitle)
	runtime.event_fired.connect(func(id, name): _log_event(_log_st, {"event": "mission", "id": id, "name": name}))
	runtime.message_box.connect(_on_mission_box)
	runtime.end_flight.connect(mission_over)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "IafSpeech"  # speech volume (docs/sound.md §2)
	add_child(_voice)
	var underlays := []
	var release := String(files[0].get("scenery_release", ""))
	for ent in runtime.entities.values():
		if ent.player or ent.has("pilot"):
			continue
		var obj: Dictionary = objs.get(ent.type, {})
		var path: String = paths.get(str(int(obj.get("0x53c", -1))), "")
		# A scenery target (docs/scenery.md §5): its building stands in the scenery; without it an original model.
		if ent.has("scenery"):
			var why := Scenery.target_reason(ent, release)
			if why == "":
				continue
			path = Scenery.STAND_INS[Scenery.stand_in(ent)]
			ent["stand_in"] = why
		# Classes 0x11, 0x12 (fire sensors), 0x1b are never drawn (FUN_004b7c4d).
		if path == "" or ent.klass in [0x11, 0x12, 0x1b]:
			continue
		var model = Gltf.object(path)
		if model == null:
			continue
		var node: Node3D = Gltf.instance(model)
		var hd := Gltf.detailed(path)
		if hd != "":  # a jet of ours draws the next of the flight's tail numbers (docs/aircraft-models.md §1.6)
			AircraftModel.TailNumber.mark(node, hd, AircraftModel.TailNumber.next(hd))
		ent.node = node
		_real_sign(node, path, ent)
		ent["airborne_class"] = int(obj.get("0x5aa", -1)) in [2, 3, 0x1c]
		add_child(node)
		node.rotation.y = -deg_to_rad(float(_entity_heading(files, ent)))
		var present := float(scales.get(int(obj.get("0x53c", -1)), 1.0))
		var raw := Gltf.model_aabb(node)  # the local box is unscaled
		# World scale Real 1:1: true size, the ground models kept with their base (docs/world-scale.md §3.2).
		var keep := Settings.keeps_present(path, raw, present, ent.klass, UNDERLAY_MAX_HEIGHT)
		# A kept layout on a moved base shrinks or grows with it (docs/world-scale.md §3.2).
		node.scale = Vector3.ONE * Settings.model_scale(present, keep) * (float(ent.base_scale) if keep else 1.0)
		var ship := Settings.ship_scale(path, raw)  # Real 1:1: a ship at its real hull length
		if ship > 0.0:
			node.scale = Vector3.ONE * ship
		# Collision radius (FUN_0043b1c0): 0.25 · (dx + dy + dz) of the scaled model's full extents
		# (object +0x268..0x270, FUN_0041bb00).
		var box := AABB(raw.position * node.scale.x, raw.size * node.scale.x)
		# Flat ground models (the airbases' runway / taxiway / apron underlays, ul_rw*.x) are not
		# drawn: the terrain's inset imagery already shows the airbase (user decision, docs/deviations.md).
		# At the Present scale they register with it. The unit stays for the mission logic.
		# LT_ models are light sets (FUN_0041ee60 flag 0x4): points at every hour (FUN_0041ac40), flat ones included.
		if NightLights.is_light_set(path):
			NightLights.dress(node, get_viewport().get_visible_rect().size.y)
			ent["light_set"] = true
		elif raw.size.y * present < UNDERLAY_MAX_HEIGHT:  # the Original height: the same units hide in both modes
			ent["drawn"] = false
			node.visible = false
		ent["coll_radius"] = 0.25 * (box.size.x + box.size.y + box.size.z)
		ent["max_extent"] = maxf(box.size.x, maxf(box.size.y, box.size.z))
		if path.ends_with("_h.gltf"):
			# A level the install lacks is none (Modern IAF's range targets: our model only, no _m / _l).
			var lod := func(p: String):
				return Gltf.object(p) if Gltf.detailed(p) != "" or Gltf.has_original(p) else null
			_add_lods(
				node,
				lod.call(path.trim_suffix("_h.gltf") + "_m.gltf"),
				lod.call(path.trim_suffix("_h.gltf") + "_l.gltf"),
				ent.max_extent
			)
		ent["rig"] = VehicleParts.rig(node)
		if VehicleParts.has_radar(ent.rig) or VehicleParts.rotor_count(ent.rig) > 0:
			_dishes.append(ent)
		mission_entity_moved(ent)
		if not ent.get("drawn", true):
			underlays.append([node, path, ent])
	for u in underlays:
		_add_base_lights(u[0], u[1], u[2])
	Gltf.drop_ahead()  # parsed ahead and not drawn (a choice changed after the mission screens' prefetch)
	runtime.start()


## World scale Real (docs/world-scale.md §4.3): a taxi sign on a moved base shows the real designation. The sign
## models bake their number in parts.png's boards (09, 23, 27; the groups SIGNDVID 27, SIGNRFID 27, SIGNRMON 23,
## SIGNTLNF 09, the single signs sign<NN><l|r>); a sign whose real designation differs is re-lettered (SignBoards).
const SIGN_GROUPS := {"signdvid": 27, "signrfid": 27, "signrmon": 23, "signtlnf": 9}
const SignBoards := preload("res://shared/terrain/sign_boards.gd")


## The runway number a sign model shows (its board), 0 when it is not a sign.
static func _sign_number(path: String) -> int:
	var f := path.get_file().get_basename().to_lower()
	if not f.begins_with("sign"):
		return 0
	if f.length() == 7 and f.substr(4, 2).is_valid_int():
		return int(f.substr(4, 2))
	return int(SIGN_GROUPS.get(f, 0))


## The label a sign at `path` on `ent` must show ("25L"), "" when it keeps its own (not a sign, or agreeing): World
## scale Real's real designation, and Better physics "Wind and turbulence"'s runway end into the wind
## (IafBases.sign_label, docs/autopilot.md §2.4).
static func _real_sign_label(path: String, ent: Dictionary) -> String:
	var n := _sign_number(path)
	if n == 0 or not ClassDB.class_exists("IafBases"):
		return ""
	Settings.sync_bases()
	return IafBases.sign_label(ent.world.x, ent.world.y, n)


## Re-letters the sign `node` (World scale Real, the runway into the wind); one that cannot be keeps its number, with a
## warning.
static func _real_sign(node: Node3D, path: String, ent: Dictionary) -> void:
	var label := _real_sign_label(path, ent)
	if label == "":
		return
	if SignBoards.reletter(node, _sign_number(path), label):
		ent["sign_label"] = label
	else:
		push_warning("taxi sign %s keeps its number (no board for %s)" % [path.get_file(), label])


## Detailed night lights: a home airbase's runway model gets its light set at night (NightLights.BASE_LIGHTS), on
## the same spot, heading and scale, when the mission places none there (214 places lt_dvd_h itself).
func _add_base_lights(underlay: Node3D, path: String, ent: Dictionary) -> void:
	var b = NightLights.BASE_LIGHTS.get(path.get_file())
	if b != null:
		var mv := Settings.base_moved(b[1].x, b[1].y)  # World scale Real: the spot on the moved base
		if not mv.is_empty():
			b = [b[0], Vector2(mv[0], mv[1])]
	var spot := Vector2(ent.world.x, ent.world.y)
	if (
		b == null
		or not NightLights.detailed()
		or not TimeOfDay.sun(time_of_day()).night
		or spot.distance_to(b[1]) > 200.0
		or runtime.entities.values().any(
			func(e): return e.get("light_set", false) and Vector2(e.world.x, e.world.y).distance_to(spot) < 200.0
		)
	):
		return
	var model = Gltf.object(b[0])
	if model == null:
		return
	var lights: Node3D = Gltf.instance(model)
	lights.name = "BaseLights"
	NightLights.dress(lights, get_viewport().get_visible_rect().size.y)
	underlay.add_sibling(lights)
	lights.transform = underlay.transform


## OBJECT DETAIL's LOD switch (FUN_0040bd20 thresholds, FUN_00412c60 @412de1): the model's size on screen
## m = F · extent · 0.7 / depth (F = 640 / tan(25°), the original's viewport width over tan(fov/2)); m < A → the
## `_l` model, m < B → `_m`, else `_h`; a missing `_l` falls back to `_m`, a missing `_m` to `_h` (FUN_0041c120).
## A / B px by level: 1: 65 / 110, 2: 45 / 70, 3: 25 / 40. Ours: the same switch distances on the camera
## distance (Godot visibility ranges) instead of the view depth.
const LOD_PX := {1: [65.0, 110.0], 2: [45.0, 70.0], 3: [25.0, 40.0]}
const LOD_F := 640.0 / 0.46630765815  # tan(25°)


static func lod_distances(level: int, extent: float) -> Vector2:
	var t: Array = LOD_PX[level]
	return Vector2(LOD_F * extent * 0.7 / t[1], LOD_F * extent * 0.7 / t[0])  # (to _m, to _l)


func _add_lods(node: Node3D, m_model, l_model, extent: float) -> void:
	if m_model == null and l_model == null:
		return
	var d := lod_distances(Gltf.object_level, extent)
	var bands := [[node, 0.0, d.x]]
	var m_node: Node3D = Gltf.instance(m_model) if m_model != null else null
	var l_node: Node3D = Gltf.instance(l_model) if l_model != null else null
	if m_node != null:
		bands.append([m_node, d.x, d.y if l_node != null else 0.0])
	else:
		bands[0][2] = d.y  # no _m: _h until _l takes over
	if l_node != null:
		bands.append([l_node, d.y, 0.0])
	# The `_h` meshes first, before the copies become its children.
	for b in bands:
		for g in (b[0] as Node3D).find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_begin = b[1]
			g.visibility_range_end = b[2]
		if b[0] != node:
			b[0].set_meta("lod", true)
			node.add_child(b[0])


## A unit leaves its normal model (fatally hit / destroyed): the LOD copies go, the `_h` model is drawn at
## every distance (the damaged / burned / shattered model is made from it).
static func _drop_lods(node: Node3D) -> void:
	if node == null:
		return
	for c in node.get_children():
		if c.has_meta("lod"):
			node.remove_child(c)
			c.queue_free()
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_begin = 0.0
		g.visibility_range_end = 0.0


static func _entity_heading(files: Array, ent: Dictionary) -> float:
	for e in files[ent.file].entities.items:
		if e is Dictionary and int(e.get("0x1e", -1)) == ent.id:
			return float(e.get("0x302", 0))
	return 0.0


# --- mission runtime host -----------------------------------------------------------------------

## Player position in mission world coordinates (X east, Y north, altitude m).
## Tests may place the player directly (mission logic checks without flying the route).
var player_world_override = null


func player_world() -> Vector3:
	if player_world_override != null:
		return player_world_override
	return scene_to_world(rig.position)


func mission_entity_moved(ent: Dictionary) -> void:
	var node: Node3D = ent.node
	if node == null:
		runtime.moved(ent)
		return
	var w: Vector3 = ent.world
	var pos := world_to_scene(w)
	# Modern IAF's threats in the air (drones.gd, ballistic.gd `field_ground`): the same height, from the Rust field
	# (IafHeights).
	var ground = IafHeights.height(w) if ent.get("field_ground", false) else terrain.height_at(pos)
	if ground != null and not (ent.get("airborne_class", false) and pos.y > ground + 10.0):
		pos.y = ground
	node.position = pos
	ent["alt"] = pos.y  # the altitude the unit stands at (blast distances, reached checks)
	runtime.moved(ent)
	if ent.get("path") != null:
		node.rotation.y = -deg_to_rad(float(ent.heading))  # along its path (mission_runtime.gd _move_on_path)
	if ent.has("angles"):
		var a: Vector3 = ent.angles  # destruction motion attitude (pitch, roll, heading)
		node.basis = (
			Basis
			. from_euler(Vector3(deg_to_rad(a.x), deg_to_rad(-a.z), deg_to_rad(-a.y)), EULER_ORDER_YXZ)
			. scaled(node.scale)
		)  # keeps the Present scale


## A unit's moving parts and heading changed (script motion op 11, shared/mission/vehicle_parts.gd).
func mission_entity_parts(ent: Dictionary) -> void:
	var node: Node3D = ent.node
	if node == null:
		return
	if not ent.has("rig"):
		ent["rig"] = VehicleParts.rig(node)
	VehicleParts.apply(ent.rig, ent.get("parts", {}))
	node.rotation.y = -deg_to_rad(float(ent.heading))


func mission_entity_visible(ent: Dictionary) -> void:
	if ent.node != null:
		ent.node.visible = ent.visible and ent.get("drawn", true) and not ent.has("wreck")


# --- damage and destruction host (docs/damage.md) -------------------------------------------------


## A gameplay preference the damage rules read (Preferences > Gameplay): "invulnerable", "ai_level".
func mission_pref(name: String) -> Variant:
	var v = Settings.get(name)
	if name == "ai_level":
		return 1 if v == null else int(v)
	return false if v == null else bool(v)


## Scene position of a unit (the player: the jet).
func _entity_scene_pos(ent: Dictionary) -> Vector3:
	if ent.player:
		return rig.position
	if ent.node != null:
		return ent.node.position
	return world_to_scene(ent.world)


## The floating origin's step (REBASE_M): when the camera's scene position is more than REBASE_M from render_shift on
## X or Z, the shift moves to the multiple of REBASE_M nearest it. The scene moves by the step and the camera with it,
## so the picture does not change; `rebased` tells the parts that keep global positions.
func _rebase() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := to_local(cam.global_position)
	if maxf(absf(p.x - render_shift.x), absf(p.z - render_shift.z)) <= REBASE_M:
		return
	var s := Vector3(roundf(p.x / REBASE_M) * REBASE_M, 0.0, roundf(p.z / REBASE_M) * REBASE_M)
	var d := s - render_shift
	render_shift = s
	position = -s
	RenderingServer.global_shader_parameter_set("world_shift", origin_shift + s)
	for n in get_tree().get_nodes_in_group(TOP_LEVEL):
		(n as Node3D).global_position -= d
	# The EO and DAS cameras, in viewports of their own, were placed this frame before the step.
	for c in [eo_camera, das_camera]:
		if c != null:
			c.global_position -= d
	if vclouds != null:
		vclouds.rebase(origin_shift + s, d)
	rebased.emit(d)
	if Settings.origin_moves() and maxf(absf(s.x), absf(s.z)) >= ORIGIN_M:
		_move_origin(s)


## The scene frame's origin moved by `s` (a multiple of REBASE_M on X and Z): every position kept in the scene frame
## less `s` at one instant, so nothing drawn moves (the scene node moves by `s` the other way): this node's children
## (Terrain.shift_scene_children), the player's flight model, and through `move_origin(s)` every part that keeps scene
## points (the terrain's world origin, the AI's flights, the tanker, the smoke, the clouds' drift). The shaders' frame
## stays the flight's start (world_shift = origin_shift + render_shift).
func _move_origin(s: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	Terrain.shift_scene_children(self, s)
	if flight != null:
		flight.rebase_origin(Vector2(s.x, -s.z))
	forget_flight_state()  # read again in the new frame by the parts that run after this one this frame
	views.move_origin(s)
	origin_shift += s
	render_shift -= s
	position = -render_shift
	propagate_call("move_origin", [s])
	origin_moved.emit(s)
	origin_move_us = Time.get_ticks_usec() - t0


## World (X east, Y north, alt) ↔ scene position.
func world_to_scene(w: Vector3) -> Vector3:
	return Vector3(w.x - terrain.world_origin.x, w.z, -(w.y - terrain.world_origin.y))


## World → the global frame (the scene frame moved by the floating origin, _rebase): for the cameras' projections.
func world_to_global(w: Vector3) -> Vector3:
	return to_global(world_to_scene(w))


func scene_to_world(p: Vector3) -> Vector3:
	return Vector3(terrain.world_origin.x + p.x, terrain.world_origin.y - p.z, p.y)


## Not on the player's side (FUN_004a4cf0; no player: sides 2 / 3).
func enemy_of_player(ent: Dictionary) -> bool:
	return runtime != null and runtime._enemy_of_player(ent)


## Trigger op 1 Launch at location (docs/ai.md §14).
func mission_launch_at(ent: Dictionary, at: Vector3) -> void:
	if ai != null:
		ai.combat.script_fire_at(ent, at)


## Trigger op 2 Launch at target (docs/ai.md §14); `kill`: a kill shot, else a miss for show.
func mission_launch(ent: Dictionary, target: Dictionary, kill := false) -> void:
	if ai != null:
		ai.combat.script_fire(ent, target, kill)


## Trigger ops 21 / 22 for AI units (docs/ai.md §6).
func mission_combat(ent: Dictionary, on: bool) -> void:
	if ai != null:
		ai.set_combat(ent, on)


## The mission editor's "takes off" rule (mission_runtime.gd OP_TAKEOFF).
func mission_takeoff(ent: Dictionary) -> void:
	if ai != null:
		ai.take_off(ent)


## Ground height (m) under a world position (X, Y, alt): the terrain plus the scenery's roofs and trees standing
## there (IafScenery.top, 0 with Scenery off); null where the terrain is not loaded. world.rs terrain() answers the
## same from Rust.
func mission_ground(w: Vector3) -> Variant:
	var h: Variant = terrain.height_at(world_to_scene(Vector3(w.x, w.y, 0)))
	return null if h == null else h + IafScenery.top(w)


## mission_ground under a scene position.
func scene_ground(p: Vector3) -> Variant:
	if terrain._oracle != null or terrain.meta.is_empty():
		var h: Variant = terrain.height_at(p)
		return null if h == null else h + IafScenery.top(scene_to_world(p))
	return IafHeights.ground_scene(p, terrain.world_origin, terrain.holders)


## A flight model's ground under scene position `p`: the terrain plus the scenery's roofs and trees, which are an
## obstacle (meeting one is a crash, docs/scenery.md §4); −1e9 where the terrain is not loaded. The height fed, null
## for the −1e9.
func feed_ground(f: Object, p: Vector3) -> Variant:
	var g = terrain.height_at(p)
	var top: float = IafScenery.top(scene_to_world(p)) if g != null else 0.0
	f.set_ground_height(g + top if g != null else -1.0e9)
	f.set_ground_obstacle(top > 0.0)
	return g + top if g != null else null


## A unit's attitude (pitch, roll, heading, degrees) and world velocity (X east, Y north, up m/s)
## when its destruction motion starts.
func mission_unit_motion(ent: Dictionary) -> Array:
	if ent.player and flight != null:
		var st: Dictionary = flight.state()
		var v: Vector3 = st.velocity
		return [Vector3(st.pitch, st.roll, st.heading), Terrain.dir_to_world(v)]
	if ent.has("pilot"):
		var ps: Dictionary = ent.pilot.state()
		return [Vector3(ps.pitch, ps.roll, ps.heading), ent.vel]
	return [Vector3(0, 0, ent.heading), ent.vel]


## The player's jet on its destruction motion: world position and attitude (degrees).
func mission_player_fall(p: Vector3, a: Vector3) -> void:
	rig.position = world_to_scene(p)
	rig.basis = Basis.from_euler(Vector3(deg_to_rad(a.x), deg_to_rad(-a.z), deg_to_rad(-a.y)), EULER_ORDER_YXZ)


## The player's jet was hit and is still alive (FUN_0044d590 via the runtime).
func mission_player_hit(ent: Dictionary, source: Dictionary, kind: String) -> void:
	var sys: int = player_damage.hit(ent.damage, kind, _sim_time)
	if sys != 0:
		blackbox_event(
			{
				"event": "system",
				"key": String(source.get("key", "")),
				"system": sys,
				"text": String(DamageModel.SYSTEMS.get(sys, {}).get("text", ""))
			}
		)


## A voice row of the sound table (FUN_004c4ea0 with a VOC code, e.g. the friendly-hit voice).
func mission_voice(code: String, by := {}) -> void:
	# Ours: the voice of the unit saying it (sound_table.gd cast_voice), its own for the whole mission.
	if not by.is_empty() and sounds.get("table") != null and ai != null and ai.has_method("member_number"):
		sounds.table.speaker = ai.member_number(by)
	sounds.play(code)


## Damage smoke on / off (FUN_004d1f90 / FUN_004d1ff0).
func mission_entity_smoke(ent: Dictionary, on: bool) -> void:
	effects.set_smoke(rig if ent.player else ent.node, on)


## How jet `ent` was lost (the combat logbook): "fighter" by an aircraft, "sam" by a ground unit's missile, "aaa" by its
## gun or rockets, "crashed" with no enemy's hit (a friendly's included).
func _loss_cause(ent: Dictionary) -> String:
	var killer: Dictionary = ent.get("killer", {})
	if killer.is_empty() or killer.get("player", false) or not enemy_of_player(killer):
		return "crashed"
	if killer.get("airborne_class", false):
		return "fighter"
	return "sam" if String(ent.get("hit_kind", "")) == "missile" else "aaa"


## A unit changed state (FUN_004a8100 at 3, FUN_004a86b0 at 4 / 5).
func mission_entity_state(ent: Dictionary) -> void:
	# Ours (Night lights = Detailed): a hit (falling), destroyed or exploded jet's lights go out.
	if int(ent.state) >= 3:
		var n = aircraft if ent.player else ent.get("node")
		if n != null and n.has_method("lights_off"):
			n.lights_off()
	if int(ent.state) >= 3 and not _log_dead.has(ent.key):
		_log_dead[ent.key] = true
		var killer: Dictionary = ent.get("killer", {})
		var air := bool(ent.get("airborne_class", false))
		# The combat logbook (modern-iaf/docs/storage.md §5): a kill is shared when another side's unit hit it too; a
		# friendly's kill of a unit the player hit is the player's shared kill.
		var me := String(runtime.player_entity().get("key", "")) if runtime != null else ""
		var others: bool = ent.get("hit_by", {}).keys().any(
			func(k): return k != me and runtime.entities.has(k) and not enemy_of_player(runtime.entities[k])
		)
		if ent.player:
			blackbox_event({"event": "shot_down", "key": String(killer.get("key", "")), "by": _loss_cause(ent)})
		elif not killer.is_empty() and killer.get("player", false) and enemy_of_player(ent):
			blackbox_event(
				{"event": "kill", "key": String(ent.key), "air": air, "record": ent.get("unit", ""), "shared": others}
			)
		elif (
			not killer.is_empty()
			and ent.get("hit_by", {}).has(me)
			and enemy_of_player(ent)
			and not enemy_of_player(killer)
		):
			blackbox_event(
				{
					"event": "kill",
					"key": String(ent.key),
					"air": air,
					"record": ent.get("unit", ""),
					"shared": true,
					"assist": true
				}
			)
		elif ai != null and ai.has_method("wingman") and ai.wingman(ent):
			blackbox_event({"event": "lost", "key": String(ent.key), "by": _loss_cause(ent)})
	if crew_out != null and int(ent.state) >= 3:
		crew_out.lost(ent)
	match ent.state:
		3:
			_fatal_hit_effect(ent)
			if ent.player:
				_player_fatally_hit()
			else:
				_entity_fatally_hit(ent)
		4, 5:
			_entity_final(ent)


## Effect 0x18 at 1 -> 3: the destruction motion's start (DestructionMotion vtable 0x602520 slot 2,
## FUN_0046b2b0) sends effect 0x18 at the unit's position (FUN_0059ddb0 -> FUN_0059dad0 -> FUN_0057da50): a
## fireball (Tgen flags 0x10) with an event time of 0.8 s (0x843cc0), so 0.8 s of its 1.2 s, and no sound (key
## 0). Within 10.5 m of the ground it also asks for a crater (FUN_0054a980); the crater pool is empty in the
## shipped data.
func _fatal_hit_effect(ent: Dictionary) -> void:
	var pos := _entity_scene_pos(ent)
	var ground = scene_ground(pos)
	effects.explosion(pos, effects.F_FIREBALL, 4.0, 0.8, ground if ground != null else pos.y, maxf(ent.size, 3.0))


## The crash motion's ground contact (FUN_00496c12, ≤ 2 m above the ground): the class explosion
## (FUN_0059df20) at the wreck, before the final status makes the second one (docs/damage.md §3.3).
func mission_entity_impact(ent: Dictionary) -> void:
	_class_explosion(ent)


## State 3 of a unit: the damaged model where the data has one (Present display 2), and an
## aircraft goes down (crash motion 0x14).
func _entity_fatally_hit(ent: Dictionary) -> void:
	_drop_lods(ent.node)
	_intercepted(ent)
	# Buildings (classes 0xc, 0xd, 0x1d) get a burned copy (FUN_0053e2a0(1, 0.25)); the other
	# classes' damaged model is their normal one.
	if wrecks != null and wrecks.leaves(ent):
		if not ent.klass in Wrecks.AIR:  # a parked jet's final state comes 0.5 s later (its destruction motion)
			wrecks.wreck(ent)
	elif ent.node != null and ent.klass in [0xc, 0xd, 0x1d]:
		_burned_copy(ent.node, 0.25, ent.get("max_extent", 10.0))


## Modern IAF: a threat (a drone, a cruise missile, a ballistic warhead; docs/ai.md §16, §27) brought down in the air
## bursts where it was hit (damage_effects.gd `intercept`), and its boom reaches the camera at the speed of sound
## (FlightSounds `far_boom`, IafFx.boom: later, fainter and duller with the distance; campaign-plan.md §16.5). Its wreck
## still falls and explodes on the ground as any unit's. Once per threat: an interceptor's hit takes it straight to its
## final state (no state 3), a lesser hit through state 3 and its wreck's final state.
func _intercepted(ent: Dictionary) -> void:
	var key := String(ent.key)
	if (
		Settings.original_art()
		or ent.has("intercepted")
		or not (key.begins_with("drone:") or key.begins_with("ballistic:"))
	):
		return
	ent.intercepted = true
	var pos := _entity_scene_pos(ent)
	var name := String(ent.get("name", ""))
	effects.intercept(pos, name)
	var cam := get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(to_global(pos)) if cam != null else 0.0
	var b: Vector3 = IafFx.boom(dist, name)
	sounds.far_boom("SFX_AIRCRAFT_EXPLODED", to_global(pos), b.x, b.y, b.z)


## State 3 of the player (FUN_004a8100): control mode 0 (the keys no longer fly the jet; Eject still
## works, FUN_005485a0 accepts state 3), "Eject! Eject!" (VOC_WINGMAN / WINGMAN_EJECT_EJECT) and the
## outside view on the jet (view 0x10; canopy and pilot are drawn from outside anyway).
func _player_fatally_hit() -> void:
	fatal_hit = true
	fm_stopped = true
	sounds.play_eject()
	# FUN_0057f2a0(0x10, player): circle the jet, r 600 m, +600 m (not when following the parachuter).
	if not (ejected and views.target == _chute and _chute != null):
		views.set_circle(rig, 600.0, Views.CIRCLE)


## The final status (FUN_004a86b0): the explosion of the unit's class at its position (FUN_0059df20)
## with SFX_AIRCRAFT_EXPLODED (the player's crash explosion is played by FlightSounds), the smoke
## stops, and the unit is gone (its destroyed model where the data has one).
func _entity_final(ent: Dictionary) -> void:
	if not ent.player:
		_drop_lods(ent.node)
	_intercepted(ent)
	_class_explosion(ent)
	effects.set_smoke(rig if ent.player else ent.node, false)
	# Event 0x4d: the external view following this object circles its wreck, then the cockpit (6 s).
	if (
		not ent.player
		and ent.node != null
		and views.snap == null
		and views.type in [Views.CHASE, Views.FOLLOW]
		and views.target == ent.node
	):
		views._circle_centre = to_local(ent.node.global_position)
		_followed_destroyed()
	if ent.player:
		_player_final()
	elif ent.node != null:
		# The destroyed model: buildings of types 400 / 410 stay as a burned copy (FUN_0053e2a0(0,
		# 0.5)); every other unit's destroyed model is the empty dummy, so it vanishes.
		if wrecks != null and wrecks.leaves(ent):
			wrecks.wreck(ent)
		elif ent.klass in [0xc, 0xd, 0x1d] and ent.type_code in [400, 410]:
			_burned_copy(ent.node, 0.5, ent.get("max_extent", 10.0))
		elif crew_out == null or not crew_out.lost(ent):  # else it falls on while its crew gets out
			ent.node.visible = false


## The explosion of the unit's class at its position (FUN_0059df20) with SFX_AIRCRAFT_EXPLODED (the player's
## crash explosion is played by FlightSounds). Returns the position.
func _class_explosion(ent: Dictionary) -> Vector3:
	var pos := _entity_scene_pos(ent)
	var ground = scene_ground(pos)
	var g: float = ground if ground != null else pos.y
	# Water: terraintype.dat inland water / sea under the unit (FUN_0059df20 terrain type 1 / 2).
	var water: bool = (terrain.surface_at(pos) & terrain.SURFACE_WATER) != 0
	var e: Dictionary = effects.explosion_for(ent.klass, ent.type_code, pos.y < g + 10.5, water)
	if not e.is_empty():
		if wrecks != null and wrecks.leaves(ent):  # its wreck stays, with a fire's smoke of its own
			e.flags &= ~(effects.F_SHATTER | effects.F_COLUMN)
		if crew_out != null and crew_out.lost(ent):
			e.flags &= ~effects.F_SHATTER  # the jet stays whole while its crew gets out
		effects.explosion(
			pos, e.flags, e.scale, e.duration, g, maxf(ent.size, 3.0), aircraft if ent.player else ent.node
		)
		if not Settings.original_art():
			# Modern IAF: heard as late and faint as it is far; an intercept has its own boom (_intercepted).
			if not (ent.player and crashed) and not ent.has("intercepted"):
				sounds.heard("SFX_AIRCRAFT_EXPLODED", "None", to_global(pos))
		elif not (ent.player and crashed):
			var p = sounds.play("SFX_AIRCRAFT_EXPLODED")
			if p is Node3D:
				p.top_level = true
				p.add_to_group(TOP_LEVEL)
				p.global_position = to_global(pos)
	return pos


## The player's jet exploded (crash or shot down): its destroyed model is the empty dummy (class 0x1c,
## FUN_004b7c4d), so it is gone; the outside view (0x10) stays on the spot and the flight ends 5 s
## later (rule 1, event 0x82).
func _player_final() -> void:
	fm_stopped = true
	jet_gone = true
	if views.cockpit_like():
		views.set_circle(rig, 600.0, Views.CIRCLE)


## createBurnedCopy (FUN_0041f980): each vertex, with probability `p`, moves by
## (rand%200 - 100) · max extent · 1e-4 per axis and turns dark (diffuse 0xFF141414); the others keep
## their colour. Applied to the unit's model in place (vertex colours on duplicated materials).
func _burned_copy(node: Node3D, p: float, max_extent: float) -> void:
	var rng := RandomNumberGenerator.new()
	var dark := Color8(0x14, 0x14, 0x14)
	max_extent /= maxf(node.scale.x, 1e-6)  # the scaled mesh moves by that much: local units
	RealLook.undress(node)  # the dark goes on the jet's own paint
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.mesh is ArrayMesh:  # none, or a flame's or a lamp's simple shape
			continue
		var out := ArrayMesh.new()
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cols := PackedColorArray()
			cols.resize(verts.size())
			for i in verts.size():
				if rng.randf() < p:
					verts[i] += (
						Vector3(rng.randi() % 200 - 100, rng.randi() % 200 - 100, rng.randi() % 200 - 100)
						* max_extent
						* 1e-4
					)
					cols[i] = dark
				else:
					cols[i] = Color.WHITE
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_COLOR] = cols
			out.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(si), arr)
			var mat = mi.get_active_material(si)
			if mat is BaseMaterial3D:
				mat = mat.duplicate()
				mat.vertex_color_use_as_albedo = true
			out.surface_set_material(si, mat)
		mi.mesh = out


## Collisions of the player's jet with units (FUN_0043c140 -> FUN_0043b340, docs/damage.md §7), every
## frame. The jet is the only active collider a unit can meet (weapons aside): every other unit is
## registered passive at its spawn (FUN_004b8118) — and only when its bdb Objects 0x58c ("collides") is
## set: shelters, hangars, revetments, airbase runways / lights and sensors have 0x58c = 0, so the jet
## can start inside a shelter (mission 315) and taxi out. A unit collides when its group is in the jet's
## mask (0x1b: sites and buildings, aircraft, vehicles, boats) and the centres are closer (3D) than the
## unit's radius. The jet is destroyed unless Invulnerable or shielded, every unit it touches unless
## shielded. Hidden units keep their collider (op 14 changes only the model), and so do wrecks, except
## aircraft (FUN_004a86b0 unregisters them at state 5); Physics "fix_ghost_collision" (ours) skips
## hidden units and vanished wrecks.
func _check_collisions() -> void:
	if runtime == null:
		return
	var me: Dictionary = runtime.player_entity()
	if me.is_empty() or not me.state in [1, 3]:
		return
	var ghost_fix: bool = Settings.better.get("fix_ghost_collision", false)
	var hit := false
	var names: PackedStringArray = []
	for ent in runtime.entities.values():
		if ent.player or ent.node == null or not ent.get("collidable", false) or not ent.has("coll_radius"):
			continue
		if ent.state == 5 and ent.klass in [1, 2, 3, 0x1c]:
			continue
		if ghost_fix and (not ent.visible or (ent.state == 5 and not ent.node.visible)):
			continue
		var c: Array = DamageModel.collider(ent.klass, ent.type_code)
		if c.is_empty() or (c[0] & 0x1b) == 0:
			continue
		var r: float = ent.coll_radius
		if rig.position.distance_squared_to(ent.node.position) >= r * r:
			continue
		hit = true
		names.append(String(ent.name))
		if not ent.shield:
			runtime.set_damage_level(ent, 5)
	if hit and not me.shield and not mission_pref("invulnerable"):
		_crash_report("collision with " + ", ".join(names))
		runtime.set_damage_level(me, 5)


# The player's systems damage callbacks (shared/mission/player_damage.gd).
func damage_console(text: String) -> void:
	_cockpit_note(text)


func damage_sound(code: String, sub1: String) -> void:
	sounds.play(code, sub1)


func damage_light(i: int, on: bool) -> void:
	cockpit.indicators[i] = on


## RWR damage (14) and the generator failures (19, 21): the RWR list cleared (FUN_00451b90).
func damage_rwr() -> void:
	if weapons != null:
		weapons.rwr.clear()


## Autopilot damage (system 6): lamp off, the loop stopped (shared/controls/autopilot.gd).
func damage_autopilot() -> void:
	if autopilot != null:
		autopilot.damaged()
	else:
		cockpit.indicators[8] = false


## Gear damage (7): all three legs show "in transit" for good and the lever no longer moves them.
func damage_gear() -> void:
	gear_legs = [1, 1, 1]


func damage_shake(amount: float) -> void:
	_shake = maxf(_shake, absf(amount))


## Speech channel: the bdb Audio wav from resource/soundfiles (matched case-insensitively).
func mission_play_wav(wav: String) -> void:
	var name := wav.to_lower()
	if not "." in name:
		name += ".wav"
	var stream: AudioStream = SoundTable.open(Settings.own_dir().path_join("resource/soundfiles").path_join(name))
	if stream != null:
		_voice.stream = stream
		_voice.play()


## A line that is not a radio call (a switch's, a key's or a display's new state, a refusal, damage, a cheat): the
## original game's console line. Modern IAF shows only radio lines over the flight (the user, 25 Nov 2026: "remove
## this functionality completely for nothing which isn't radio"), so there it is no line, only the recorded flight's
## (Settings.cockpit_notes; modern-iaf/docs/front-end.md §8). Radio lines go to _on_subtitle.
## The F-15I's weapon mode select switch to `to` (0 MRM, 1 SRM, 2 GUN), its note: the store selected, none loaded,
## or nothing while a release or the gun runs.
func _f15_weapon_mode(to: int) -> void:
	if weapons.releasing or weapons.firing:
		return
	var at: String = weapons.weapon_mode(to)
	_cockpit_note(at if at != "" else "No %s loaded" % ["MRM", "SRM", "gun"][to])


func _cockpit_note(text: String) -> void:
	if Settings.cockpit_notes():
		_on_subtitle(text)
	elif text != "":
		_log_event(_log_st, {"event": "message", "text": text})  # the recorded flight keeps it


## Subtitle console (FUN_0044a060): wrapped at the last space before 40 characters, first letter
## upper-cased; the newest 14 lines are shown (drawn by the cockpit HUD layer). `until`: the line's last clip (ours,
## Modern IAF's band shows the line while it plays; radio.gd cue_subtitle). Untyped: a queued line's last clip can be
## freed before its first starts (a typed Node argument fails on the freed instance); then the band's own time.
func _on_subtitle(text: String, until = null) -> void:
	if not is_instance_valid(until):
		until = null
	# FUN_0044a060: first letter upper-cased, wrapped at the last space before 40 characters.
	var t := text
	if t == "" or not text_messages:
		return
	_log_event(_log_st, {"event": "message", "text": t})
	t = t[0].to_upper() + t.substr(1)
	if addon != null and addon.has_method("subtitle"):
		addon.subtitle(t, until)  # the project's own text over the flight (IAF 2026's band, Settings.flight_addon)
		return
	while t.length() >= 40:
		var cut := t.substr(0, 40).rfind(" ")
		if cut <= 0:
			cut = 39
		_console_push(t.substr(0, cut))
		t = t.substr(cut + 1)
	_console_push(t)


func _console_push(line: String) -> void:
	if _console.is_empty():
		_console.resize(CONSOLE_SLOTS)
		_console.fill("")
	_console.pop_front()
	_console.append(line)
	# Drawn: the non-empty lines among the newest 14 slots, oldest on top (FUN_005201b0).
	var shown: Array[String] = []
	for l in _console.slice(CONSOLE_SLOTS - 14):
		if l != "":
			shown.append(l)
	cockpit.subtitles = shown


## The 3 s ticker (0x4d95e0): pushes the empty string; fires on the first frame, then every 3 s.
func _console_update(sim_time: float) -> void:
	if _console_tick < 0.0 or sim_time >= _console_tick:
		_console_tick = sim_time + 3.0
		_console_push("")


func _on_mission_box(msg: int, buttons: Array, on_choice := Callable()) -> void:
	if _over_waits:
		return  # the mission is over: nothing over the parachute's view
	if _msgbox != null:
		_msgbox.queue_free()
	# In flight the box is CIAFRenderMsgBoxDlg, drawn into the flight's surface (docs/front-end.md §16.4).
	_msgbox = preload("res://shared/mission/render_box.gd").new()
	_msgbox.process_mode = Node.PROCESS_MODE_ALWAYS  # also over the paused On-The-Fly menu
	overlay.add_child(_msgbox)
	_msgbox.setup(msg, buttons)
	_msgbox.mouse = overlay.mouse
	_msgbox.chosen.connect(_on_box_choice.bind(on_choice))
	# Single player: a box opened while the sim runs releases the held keys and freezes the sim and its sounds
	# (FUN_004e3fd0: FUN_004e0a60(1), event 0x75(0)); closing it resumes them unless paused (FUN_004e4150: 0x76).
	if _frozen_by.is_empty():
		_release_held_keys()
		_freeze_hold(Freeze.BOX, true)


## DEBRIEF: end the flight and show the debrief; CONTINUE: keep flying; EXIT: back to the menus.
## A box with its own action (the On-The-Fly menu's) runs it on YES; NO just closes the box.
func _on_box_choice(choice: String, on_choice: Callable) -> void:
	_msgbox.queue_free()
	_msgbox = null
	_freeze_let_go(Freeze.BOX)
	if on_choice.is_valid():
		if choice == "yes":
			on_choice.call()
		return
	match choice:
		"deb", "yes":
			_end_flight(true)
		"exit":
			_end_flight(false)


## The mission's own end (rule 1, a training run's, a raid's, a campaign day's), not the player's: the flight ends now;
## in Modern IAF after an ejection, once the parachute was seen (_eject_seen). The addon closes the mission's records
## first, so the wait changes nothing in them; the player's End flight never waits.
func mission_over(debrief: bool) -> void:
	_close_records()
	if _eject_seen():
		_end_flight(debrief)
	else:
		_over_waits = true
		_over_debrief = debrief


func _close_records() -> void:
	if addon != null and addon.has_method("close_records"):
		addon.close_records()


## The player's jet is lost: crashed, left or fatally hit.
func jet_lost() -> bool:
	return crashed or ejected or jet_gone or fatal_hit


## The player leaves the flight (End flight, a quit): a jet lost before the mission's end counts.
func close_if_lost() -> void:
	if jet_lost():
		_close_records()


## `auto`: the debrief's button the front end presses itself (On-The-Fly Restart / New mission).
func _end_flight(debrief: bool, auto := "") -> void:
	close_if_lost()
	print(
		(
			"flight end: mission %d, %s after %.0f s sim%s"
			% [mission_id, "debrief" if debrief else "exit", _sim_time, (", auto " + auto) if auto != "" else ""]
		)
	)
	Settings.debrief = runtime.debrief_text(Settings.mission_id) if debrief and runtime != null else {}
	if auto != "":
		Settings.debrief["auto"] = auto
	get_tree().paused = false
	get_tree().change_scene_to_file(Settings.front_end_scene())


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("world_shift", Vector3.ZERO)
	Settings.loading_step = ""
	if get_tree() != null and get_tree().process_frame.is_connected(_first_frames):
		get_tree().process_frame.disconnect(_first_frames)
	_frames_log_end()
	if Joystick.consumer == self:
		Joystick.consumer = null
	Settings.clear_runway_wind()  # the next flight picks its wind and runways again
	if waiting_for_ground:
		Engine.max_fps = _fps_before
	# The sim clock and its rate belong to this flight.
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


## The route of the formation holding the player (its waypoints and their names) for the MFDs; `override` = the
## waypoints moved on the TSD.
func _load_route(mission: Dictionary, player_id: int, override: Array = Settings.route_override) -> void:
	route = []
	for f in mission.formations.items:
		var members: Array = f.get("members", []).map(func(m): return int(m.get("0x41a", -1)))
		if not player_id in members:
			continue
		var names := {}
		for n in f.get("names", []):
			names[int(n[0])] = n[1]
		var pts: Array = f.get("points", [])
		for i in pts.size():
			var p: Array = pts[i]
			var w := Vector2(p[1], p[2])
			# Waypoints moved on the TSD replace the mission's positions.
			if i < override.size():
				w = override[i]
			route.append(
				{
					"name": names.get(int(p[0]), ""),
					"world": w,
					"alt": float(p[3]),
					"t": float(p[4]),
					"action": int(p[5])
				}
			)
		return


func _start_flight() -> void:
	if not ClassDB.class_exists("IafFlight"):
		push_error("IafFlight missing: build the extension (cargo build -p iaf-godot)")
		return
	flight = ClassDB.instantiate("IafFlight")
	var install := Settings.own_dir()
	var fwd := -rig.global_basis.z
	var heading := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	real_data = Settings.real_data() or OS.get_cmdline_user_args().has("--real")
	var h := deg_to_rad(heading)
	# In the air the flight model takes the pitch from the velocity (0 for mission starts; `--at` pitch).
	var p := deg_to_rad(start_pitch)
	var velocity := Vector3(sin(h) * cos(p), sin(p), -cos(h) * cos(p)) * (AIR_START_SPEED if start_airborne else 0.0)
	var err: String = flight.start(
		install,
		player.fm_section,
		rig.position,
		Vector3(start_pitch, start_roll, heading),
		velocity,
		{
			"airborne": start_airborne,
			"engine_on": start_engine_on,
			"real_data": real_data,
			"f16_variant": Settings.f16_variant,
			"f15_variant": Settings.f15_variant,
			"cft": Settings.arm_cft,
			"sixdof_data": Settings.sixdof_data()
		}
	)
	if err != "":
		push_error("flight model: " + err)
		flight = null
		return
	_sixdof = flight.state().get("model", "") == "6dof"
	if _sixdof and not start_airborne:
		flaps = float(flight.state().flaps)  # the F-16's ALT FLAPS at NORM, the F-15s' flap switch down
		flaps_state = 2 if flaps > 0.0 else 0
	# Ours, Modern IAF: a ground start is held by the parking brake (IafFlight.set_switch), the wheel brakes' key free
	# (modern-iaf/docs/cockpit.md §5.7); the 1998 game's keeps its brakes on until the key.
	if _sixdof and _own_keys_in_table and not start_airborne and flight.set_switch("parking_brake", 1):
		brakes = false
	print("Flight model: %s (%s)" % [flight.state().get("model", ""), player.fm_section])
	_apply_player_prefs()
	_setup_autopilot(install)
	# The runways' arresting cables (airbases.json `cables`), in the scene frame, for the 6-DoF's hook.
	var cables := PackedFloat64Array()
	for b: Dictionary in Airbases.bases():
		for r: Dictionary in b.get("runways", []):
			for c: Array in r.get("cables", []):
				for pt: Array in c:
					cables.append_array([float(pt[0]) - terrain.world_origin.x, float(pt[1]) - terrain.world_origin.y])
	flight.set_cables(cables)


## The player's options on the player's flight model: the "Better physics" set and the Gameplay preferences.
func _apply_player_prefs() -> void:
	# "Better physics" options (Preferences > Physics); --better turns them all on.
	if _all_better:
		flight.set_better_physics(true)
	else:
		# The fixes outside the flight model are unknown to it (set_better_option ignores them).
		for id in Settings.BETTER:
			flight.set_better_option(id, Settings.better.get(id, false))
	DamageModel.fall_keep_heading = _all_better or Settings.better.fix_fall_heading
	DamageModel.no_skill_scale = _all_better or Settings.better.fix_skill_damage
	# Gameplay preferences (docs/flight-model.md §15.7); Easy landing is on by default.
	flight.set_no_stalls(Settings.no_stalls)
	flight.set_no_spins(Settings.no_spins)
	flight.set_easy_landing(Settings.easy_landing)
	flight.set_invulnerable(Settings.invulnerable)
	flight.set_no_crashes(Settings.no_crashes)
	var gear_limit: Dictionary = Settings.airframe(player.type).get("gear_limit", {})
	if not gear_limit.is_empty():
		flight.set_gear_limit(float(gear_limit.kcas), float(gear_limit.get("mach", INF)))
	flight.set_unlimited_fuel(Settings.unlimited_fuel)
	apply_wind()


## Better physics "Wind and turbulence": the tower's wind (radio.gd, picked at the radio's start) moves the air mass
## for the player, the AI jets (only this option of the set) and the bombs; NO WIND calms it (docs/flight-model.md
## §10).
func apply_wind() -> void:
	if flight == null or radio == null:
		return
	wind_kt = 0.0 if Settings.no_wind else float(radio.wind)
	# The tower's wind is true; the air moves in the world's grid (Settings.north at the jet; 0 in the 1998 game).
	wind_from = float(radio.wind_from)
	if Settings.real_sun():  # Modern IAF's grid (the 1998 game's world has none)
		var at := player_world()
		wind_from = fposmod(wind_from - Settings.north(Vector2(at.x, at.y)), 360.0)
	flight.set_wind(wind_kt, wind_from)
	var on: bool = _all_better or Settings.better.get("wind", false)
	var from := deg_to_rad(wind_from)
	Bombs.wind = Vector3(-sin(from), -cos(from), 0.0) * wind_kt * 1852.0 / 3600.0 if on else Vector3.ZERO
	GpuFx.wind = Vector3(Bombs.wind.x, 0.0, -Bombs.wind.y)  # scene: X east, Y up, Z south
	if ai != null:
		for p in ai.pilots:
			ai_wind(p.flight)


## The AI jets' share of Better physics: the wind only.
func ai_wind(f) -> void:
	f.set_better_option("wind", _all_better or Settings.better.get("wind", false))
	f.set_wind(wind_kt, wind_from)


## The player's autopilot runs the AI's control loops on this jet: [Autopilot] of bd.ibx, the airbases, the
## terrain and the player's route ([X, Y, alt, T, action] per waypoint).
func _setup_autopilot(install: String) -> void:
	flight.ap_setup(install, terrain.world_origin.x, terrain.world_origin.y)
	# The player's landing flare (docs/autopilot.md §2.3): off the original only (World scale Real, Real flight data,
	# a jet that always flies its Real row: the F-35I, a definition's `fm`; or a Better physics switch); all Original
	# keeps StopPlane's float.
	var type := int(player.get("type", 0))
	flight.ap_set_flare(
		(
			Settings.world_scale == "real"
			or Settings.flight_data == "real"
			or type == PlayerAircraft.F35I
			or Settings.airframe(type).has("fm")
			or true in Settings.better.values()
		)
	)
	flight.ap_set_ground_field(terrain.holders, terrain._oracle.ground(self) if terrain._oracle != null else Callable())
	_start_autopilot(start_airborne)


## The route as the flight model's autopilot takes it: [X, Y, alt, T, action] per waypoint.
func _route_points() -> PackedFloat64Array:
	var pts := PackedFloat64Array()
	# The F-15I flies its route where its INS puts the jet (cockpit.ins_offset; zero on every other jet).
	var o: Vector2 = cockpit.ins_offset() if cockpit != null else Vector2.ZERO
	_route_offset = o
	for w in route:
		var p: Vector2 = w.world - o
		pts.append_array([p.x, p.y, w.get("alt", 0.0), w.get("t", 0.0), w.get("action", 0)])
	return pts


## The INS offset the flight model's route was last given (_route_points).
var _route_offset := Vector2.ZERO


## Ours, the DED's MARK page (cockpit.gd ufc_nav): the sensors' points in the mission world (x east, y north,
## elevation ft): the FCR's designated ground point, the targeting pod's point on the ground, the HUD's: the ground
## along the flight path within 10 NM (inferred: the HUD mark cue starts on the flight path marker). Also the airborne
## UHF transmitters the F-15I's ADF points at (IafUfc.adf, docs/f15i.md §4.4): the Eitam and the tanker, while flying.
func mark_points() -> Dictionary:
	var out := {"fcr_at": null, "tgp_at": null, "hud_at": null, "awacs_at": null, "tanker_at": null, "mate_at": null}
	var to_ft := func(w: Vector3) -> Vector3: return Vector3(w.x, w.y, w.z / 0.3048)
	var eitam: Node = ai.get_node_or_null("Eitam") if ai != null else null
	if eitam != null and eitam.ent.get("world") is Vector3 and int(eitam.ent.get("state", 0)) < 3:
		out.awacs_at = to_ft.call(eitam.ent.world)
	if tanker != null and tanker.ent.get("world") is Vector3 and int(tanker.ent.get("state", 0)) < 3:
		out.tanker_at = to_ft.call(tanker.ent.world)
	# The nearest other jet of the flight: its TACAN's distance in A/A.
	var here: Vector2 = cockpit.state.world
	for m in ai.flight_members() if ai != null else []:
		var e: Dictionary = m[1]
		if e.get("world") is Vector3 and int(e.get("state", 0)) < 3 and not is_same(e, runtime.player_entity()):
			var w: Vector3 = to_ft.call(e.world)
			var was = out.mate_at
			if was == null or here.distance_to(Vector2(w.x, w.y)) < here.distance_to(Vector2(was.x, was.y)):
				out.mate_at = w
	var rd: Dictionary = cockpit.radar
	if rd.get("designated", false) and rd.get("desig") is Vector3:
		out.fcr_at = to_ft.call(rd.desig)
	if weapons != null and weapons.flir_pod and weapons.eo.mode != 0:
		var p: Vector3 = weapons.eo_centre
		if p.distance_to(scene_to_world(rig.position)) < 1.0e5:
			out.tgp_at = to_ft.call(p)
	# The HUD's point only on the MARK and FIX pages (a ray march: the DED reads this every frame).
	var page := String(cockpit.ufc.state().page) if cockpit.ufc != null else ""
	var v = cockpit.hud.velocity_dir if page in ["MARK", "FIX"] else null
	if v != null and rig != null:
		var d: Vector3 = v
		for k in range(1, 186):
			var q: Vector3 = rig.position + d * 100.0 * k
			var g = terrain.height_at(q)
			if g != null and q.y <= float(g):
				out.hud_at = to_ft.call(scene_to_world(Vector3(q.x, float(g), q.z)))
				break
	return out


## The player's route on the flight model's autopilot, and the controller's autopilot (on in level mode after an
## airborne start, @4483d7).
func _start_autopilot(airborne: bool) -> void:
	flight.ap_set_route(_route_points())
	autopilot = preload("res://shared/controls/autopilot.gd").new(self)
	autopilot.start(airborne)


## The player's jet was destroyed (landing check, water): like the original's player death, the
## mission runtime runs the destroy event and role rules and ends the flight after 5 s (event 0x82,
## docs/mission-runtime.md §5.2); without a mission the flight just ends after 5 s.
func _on_crashed(reason: String) -> void:
	crashed = true
	if aircraft != null:
		aircraft.lights_off()
	_crash_report(reason)
	# The crash is a level-5 destruction of the player's unit (FUN_005bb9f0 -> FUN_004a8ae0(0, 5)):
	# destroy event, explosion, role rules (after an ejection they were already settled).
	if runtime != null and not runtime.player_entity().is_empty():
		runtime.player_destroyed()
		return
	_entity_final({"player": true, "klass": 0x1c, "type_code": player.type, "size": 2.5, "node": null})
	if not ejected:
		get_tree().create_timer(5.0, false).timeout.connect(func(): _end_flight(false))


## The player's crash in the log and the blackbox: the reason with the jet's state at that moment and the settings
## that change a landing, so one log line from a player tells what hit and how (docs/blackbox.schema.json "crash").
func _crash_report(reason: String) -> void:
	var st: Dictionary = flight.state() if flight != null else {}
	var e := {"event": "crash", "reason": reason}
	if not st.is_empty():
		var ground = scene_ground(st.position)
		# The game's own settings only (has_setting: IAF 2026 has no easy landing, no Better physics).
		var logged: Dictionary = Settings.settings_of(
			["flight_data", "world_scale", "easy_landing", "f16_variant", "f15_variant", "airbases", "scenery"]
		)
		if Settings.has_setting("better"):
			logged["better"] = Settings.better.keys().filter(func(k): return Settings.better[k])
		(
			e
			. merge(
				{
					"type": int(player.get("type", 0)),
					"vs_ms": snappedf(st.vs_fpm / 196.85, 0.1),
					"roll": snappedf(st.roll, 0.1),
					"aoa": snappedf(st.aoa, 0.1),
					"on_ground": st.on_ground,
					"gear": snappedf(st.gear, 0.01),
					"flaps": snappedf(st.flaps, 0.01),
					"brakes": st.brakes,
					"throttle": snappedf(st.throttle, 0.01),
					"surface": terrain.surface_at(st.position),
					"slope_nz": snappedf(_ground_normal_z(st.position), 0.001),
					"ap_mode": autopilot.mode if autopilot != null else 0,
					"ap_stage": String(flight.ap_stage()),
					"settings": logged,
				}
			)
		)
		if ground != null:
			e["agl_m"] = snappedf(st.position.y - ground, 0.1)
		e["speed_kt"] = snappedf(st.speed_kt, 0.1)
		e["pitch"] = snappedf(st.pitch, 0.1)
	if not _log_st.is_empty():
		_log_event(_log_st, e.duplicate(true))
	var bb := ProjectSettings.globalize_path(Settings.blackbox_file) if Settings.blackbox_file != "" else "off"
	print("player crashed: %s %s (blackbox: %s)" % [reason, JSON.stringify(e), bb])


## Terrain slope under the aircraft: the vertical share of the surface normal (1 = flat), from
## height samples 3 m either side (the surface type comes from terraintype.dat, terrain.surface_at).
func _ground_normal_z(p: Vector3) -> float:
	var g := _ground_gradient(p)
	return Vector3(-g.x, 1.0, g.y).normalized().y


## The 6-DoF's pitch over the ground under it (rad): its pitch less the ground's rise along the nose (_slope).
func _ground_pitch(fs: Dictionary) -> float:
	var f: Vector3 = fs.forward
	var flat := Vector2(f.x, -f.z).normalized()  # east, north
	return deg_to_rad(float(fs.pitch)) - atan(_slope.dot(flat))


## The terrain's slope at scene position `p`: its height's rise per metre east (x) and per metre north (y), from the
## heights 3 m to each side; zero where the terrain is not loaded.
func _ground_gradient(p: Vector3) -> Vector2:
	const D := 3.0
	var hx0 = terrain.height_at(p - Vector3(D, 0, 0))
	var hx1 = terrain.height_at(p + Vector3(D, 0, 0))
	var hz0 = terrain.height_at(p - Vector3(0, 0, D))
	var hz1 = terrain.height_at(p + Vector3(0, 0, D))
	if hx0 == null or hx1 == null or hz0 == null or hz1 == null:
		return Vector2.ZERO
	return Vector2((hx1 - hx0) / (2.0 * D), -(hz1 - hz0) / (2.0 * D))  # Godot's z runs south


func _spawn_player() -> void:
	# Generic aircraft model (docs/aircraft.md): the player's plane and type; ground-start ramps on the ground.
	# Its tail number: the livery's, or after the FlyTSD's Fly the number of the jet taken over (ai_flights.gd).
	var me: Dictionary = runtime.player_entity() if runtime != null else {}
	aircraft = AircraftModel.create(player.plane, player.type, not start_airborne, int(me.get("tail", 0)))
	_lap("jet model")
	if aircraft == null:
		return
	# The original draws every model at its Present-record scale (0x65e, ×2 for the F-16), the player's jet
	# too (docs/ai.md: AI jets and mission models already use it).
	aircraft.scale = Vector3.ONE * Settings.model_scale(_player_model_scale())  # true size in Real 1:1
	# Your own jet rides on the rig; converted models face -Z like Godot, so no rotation needed.
	rig.add_child(aircraft)
	ArDoor.set_open(aircraft, Settings.airframe(player.get("type", 0)), refuel_door)  # a new jet: the door as it was


## The flight model stands its gear at the model's `height` helper (how far the wheels reach below the aircraft origin).
## The 6-DoF's c.g. lies its airframe definition's `cg_aft_m` behind the model's origin: the model is drawn that far
## ahead of the rig, so its main wheels are where the 6-DoF's touch and the jet turns about them on the runway
## (docs/aircraft-models.md §1.1). The 1998 flight model keeps the model at the rig.
func _fit_model_to_flight() -> void:
	var h := aircraft.find_child("height", true, false) as Node3D
	flight.set_gear_clearance(-h.position.y * aircraft.scale.y if h != null else 0.0)
	flight.set_true_gear_clearance(-h.position.y if h != null else 0.0)
	var aft := float(Settings.airframe(player.get("type", 0)).get("cg_aft_m", 0.0)) if _sixdof else 0.0
	aircraft.position = Vector3(0, 0, -aft * aircraft.scale.z)


## The cockpit seen from inside the player's jet (_spawn_player's aircraft): the cockpit-view model, the 3D cockpit.
## `loading`: the flight's build, where its parts take a frame each (_next_frame); a jet switch in flight makes them
## at once. False when the build stopped (_next_frame).
func _spawn_cockpit(loading := false) -> bool:
	views.yaw_max = Settings.head_yaw_max()  # the head's yaw limit (views.gd head_yaw), with or without a jet model
	if aircraft == null:
		return true
	# Seen from the cockpit (FUN_004d9d70 → FUN_004da060: display slot 4 = model [8], the *_BC.X, with the crew's
	# cockpit flag set so pilot and canopy stay hidden): same frame and Present scale as the jet model.
	# Ours, the 3D cockpit (Extras "Cockpit": 3D): the F-16's hung in the detailed F-16's cut model, Models Original
	# too; that model's own tub ahead of the seat makes way for it. The original's model is then not loaded (Modern IAF
	# has none).
	var c3d_model: String = Cockpit3d.model_for(player.type)
	var three_d: bool = Cockpit3d.in_cut_model(player.type, player.cockpit_dir)
	# Ours first: an extra plane's (the F-35I's, tools/f35i/bc.py), which no install has.
	var extra: String = Settings.readable(AircraftModel.EXTRA_DIR).path_join(player.plane).path_join(
		player.plane + "_bc.gltf"
	)
	var own := not three_d and FileAccess.file_exists(extra)
	var bc = null if three_d or own else Gltf.object("controllableplanes/%s/%s_bc.gltf" % [player.plane, player.plane])
	if own:
		bc = Gltf.open(extra)
		# Its seat head box and canopy frame sit closer to the eye than the originals' parts: a nearer near plane.
		camera.near = 0.1
	# Ours: the detailed F-16 (Models: Detailed, or the Sufa) gives its own seat, tub and canopy, cut at its seat's eye.
	var hd := Gltf.detailed(str(aircraft.desc.get("model", "")))
	if three_d and hd == "":
		hd = Gltf.DETAILED["f16_h.gltf"]
	if hd != "" and hd in [Gltf.DETAILED["f16_h.gltf"], Gltf.variant_model("f16_h.gltf")]:
		var cut: Array = AircraftModel.detailed_cockpit(hd, three_d)
		_lap("cockpit cut")
		if loading and not await _next_frame():
			cut[0].free()  # not in the tree yet
			return false
		own_bc = cut[0]
		own_bc.scale = aircraft.scale
		_own_eye = cut[1]
		own_bc.position = -cut[1] * aircraft.scale
		camera.near = 0.1  # the seat's sides and headrest are 0.2-0.4 m from the eye (at 1:1)
	elif bc != null:
		own_bc = Gltf.instance(bc)
		own_bc.scale = aircraft.scale
		# Moved by the eye offset (FUN_00444da0 before the draw), so the eye is at the camera (the jet's origin);
		# the model is cut just behind the eye, so the nose stays out of the view.
		var e = AircraftModel.load_descriptor(player.plane).get("eye")
		if e is Array:
			own_bc.position = -Vector3(e[0], e[1], e[2]) * aircraft.scale
		# Ours: a jet whose descriptor names a cockpit cut (the Ra'am's) sees its own exterior's wings, intakes and
		# tails from the seat, cut from the model it flies (AircraftModel.cockpit_cut), in the same frame.
		var cut: Node3D = aircraft.cockpit_cut() if own else null
		if cut != null:
			own_bc.add_child(cut)
			_lap("cockpit cut")
			if loading and not await _next_frame():
				own_bc.free()  # not in the tree yet
				own_bc = null
				return false
	if own_bc != null:
		own_bc.visible = false
		_bc_rest = own_bc.position
		# Modern IAF: the cockpit drawn in its own world about the origin (cockpit_origin.gd), steady far from the start.
		# The original game's 3D cockpit too while the 3D view is upscaled: its picture is what keeps it sharp then.
		var sharp: bool = (
			CockpitOrigin.SHARP and c3d_model != "" and RenderOptions.UPSCALE.get(Settings.upscaling, 1.0) < 1.0
		)
		if (Settings.cockpit_at_origin() or sharp) and cockpit_origin == null:
			cockpit_origin = CockpitOrigin.new()
			cockpit_origin.setup(camera, rig, $Sun, $WorldEnvironment)
			add_child(cockpit_origin)
		(cockpit_origin.rig if cockpit_origin != null else rig).add_child(own_bc)
		if cockpit_origin != null:
			cockpit_origin.show_with(own_bc)
		_lap("cockpit world")
		# Ours (Night lights = Detailed): the wingtip / tail lights and the strobe on it too, at its own tips and fin top
		# (found from its meshes before the 3D cockpit's go in: NightLights.add_lights_on reads every mesh's vertices).
		aircraft.attach_nav_lights(own_bc)
		_lap("nav lights")
		if loading and not await _next_frame():
			return false
		if c3d_model != "":
			cockpit_3d = Cockpit3d.new()
			cockpit_3d.command = _press
			if own:  # placed by the cockpit-view model's eye (its descriptor's), whatever eye the model was made at
				var de = AircraftModel.load_descriptor(player.plane).get("eye")
				cockpit_3d.eye_at = Vector3(de[0], de[1], de[2]) if de is Array else null
				cockpit_3d.plane = player.plane
			own_bc.add_child(cockpit_3d)
			if not cockpit_3d.setup(cockpit, cockpit_origin.camera if cockpit_origin != null else camera, player.type):
				cockpit_3d.queue_free()
				cockpit_3d = null
			else:
				cockpit.on_sbc = cockpit_3d.sbc  # the MFD RESET MENU's SBC entries (f16_mfd.gd)
				# Surfaces 5 cm off the eye: the headrest, and at half scale the seat by the shoulders.
				if cockpit_3d.meta.has("look_back") or (cockpit_3d.meta.has("scale") and Settings.cockpit_neck_bend()):
					camera.near = 0.05 * float(cockpit_3d.meta.get("scale", 1.0))
			_lap("3D cockpit model")
			if loading and not await _next_frame():
				return false
			while cockpit_3d != null and not cockpit_3d.setup_more():  # its controls a part a loading frame
				if loading and not await _next_frame():
					return false
			_lap("3D cockpit controls")
		# Ours: a cockpit-view model's canopy frame (`*_bc_frame`, the F-35I's bc.py) goes when the 3D cockpit draws its
		# own (cockpit3d.py).
		for frame: Node3D in own_bc.find_children("*_bc_frame", "Node3D", true, false):
			frame.visible = cockpit_3d == null
		_lap("3D cockpit")
	# The 3D cockpit's free look reaches down to its panel (views.gd pitch_min).
	views.pitch_min = Views.HEAD_PITCH_MIN_3D if cockpit_3d != null else Views.HEAD_PITCH_MIN
	return true


## The player's flight state (IafFlight.state(), about 40 µs a read) as of this frame's step, read-only: the frame's
## readers share one read. _process reads it again right after the step; a new flight or frame reads it here. A script
## that restarts the flight (IafFlight.start) calls forget_flight_state() before reading it in the same frame.
func flight_state() -> Dictionary:
	if _fs_of != flight or _fs_frame != Engine.get_process_frames() or _fs.is_empty():
		_fs_read()
	return _fs


func forget_flight_state() -> void:
	_fs = {}


func _fs_read() -> void:
	_fs = flight.state() if flight != null else {}
	_fs.make_read_only()
	_fs_of = flight
	_fs_frame = Engine.get_process_frames()


## The player's flight state for vapour_fx.gd: in the cockpit views with "frame", the drawn cockpit model (own_bc,
## larger than the jet model and placed by the eye), so the condensation leaves the wingtips seen.
func vapour_state(st: Dictionary) -> Dictionary:
	if own_bc == null or not own_bc.visible:
		return st
	if cockpit_origin == null:
		return st.merged({"frame": own_bc})
	# In its own world (cockpit_origin.gd) the cockpit's place in the flight's world is the rig's times its own.
	return st.merged({"frame": own_bc, "frame_xf": rig.global_transform * own_bc.transform})


## Present scale (0x65e) of the player's type's bdb object in the mission's database (default6_1 otherwise).
func _player_model_scale() -> float:
	var files: Array = (
		MissionRuntime.mission_files(mission_id).map(func(f): return f.data).filter(func(m): return not m.is_empty())
	)
	var bdb: Dictionary = (
		MissionRuntime.load_bdb(files[0])
		if not files.is_empty()
		else Settings.load_json(Settings.converted("missions/%s.json" % Settings.default_bdb()))
	)
	for db in [bdb, Settings.load_json(Settings.converted("missions/%s.json" % Settings.default_bdb()))]:
		var o := _player_object(db, false)
		if o.is_empty():
			continue
		for pr in db.get("present", {}).get("items", []):
			if int(pr.get("0x1e", -1)) == int(o.get("0x53c", -1)):
				return float(pr.get("0x65e", 1.0))
	return 1.0


## The player's type's jet object (class 0x1c) in `bdb`, else (`fallback`) in the default object database
## ({} if neither).
func _player_object(bdb: Dictionary, fallback := true) -> Dictionary:
	return PlayerAircraft.object_for(player.type, bdb, fallback)


## Lift the rig (and the parked F-16) if the terrain under it is too close.
func _keep_above_ground() -> void:
	var ground = terrain.height_at(rig.position)
	if ground != null and rig.position.y < ground + 150.0:
		var lift: float = ground + 150.0 - rig.position.y
		rig.position.y += lift


func _apply_view() -> void:
	var dt := get_process_delta_time()
	var inside: bool = views.cockpit_like()
	var pose: Array = [] if inside else views.external_pose(dt)
	if not inside and pose.is_empty():
		# The followed object is gone (destroyed, a missile burst): events 0x4d / 0x4e circle its last
		# position (type 0x15, +600 m) and go back to the cockpit 6 s later.
		_followed_destroyed()
		pose = views.external_pose(dt)
	_mfd_step(dt / Engine.time_scale if Engine.time_scale > 0.0 else 0.0)  # in real time, as the lean
	cockpit.view_mode = 0 if views.cockpit_drawn() else (1 if views.hud_only() else 2)
	cockpit.head = views.head_angles() if views.cockpit_drawn() else Vector2.ZERO
	cockpit.visible = fs_mfd == null
	if aircraft != null:
		aircraft.visible = not inside and not jet_gone
	if own_bc != null:
		# FUN_0045e290: the cockpit, free look and padlock views (1, 0x12, 0x16), not HUD only (5). Snap views
		# taken as the cockpit's (UNCERTAIN: the slot-2 camera's type).
		own_bc.visible = views.cockpit_drawn() and not jet_gone
		var bend := Vector3.ZERO  # toward where the head looks
		if cockpit_3d != null and Settings.cockpit_neck_bend():
			var hd: Vector2 = views.head_angles()
			bend = LOOK_DOWN_LEAN.rotated(Vector3.UP, -hd.x) * smoothstep(deg_to_rad(25.0), deg_to_rad(60.0), -hd.y)
			bend.z = minf(bend.z, 0.0)  # forward and aside only: looking back and down it undid LOOK_BACK_LEAN
			bend *= float(cockpit_3d.meta.get("scale", 1.0))  # the F-35I's cockpit at half size about the eye
		if cockpit_3d != null and cockpit_3d.clickable != null:
			var sa: float = cockpit_3d.clickable.system_value("seat_adjust")
			if not is_nan(sa):
				var h := SEAT_TRAVEL / 2.0
				seat_h = clampf(seat_h + (sa - 1.0) * SEAT_RATE * dt, -h, h)  # a motor: sim time
				bend.y += seat_h * float(cockpit_3d.meta.get("scale", 1.0))
		var yaw: float = views.head_angles().x
		var lean := smoothstep(PI / 2.0, PI * 5.0 / 6.0, absf(yaw))
		if _own_eye != null:
			var at: Vector3 = _own_eye + LOOK_BACK_LEAN * lean + bend
			own_bc.position = -(at + _lean_off(at)) * aircraft.scale
		elif cockpit_3d != null:
			var back: Array = cockpit_3d.meta.get("look_back", [0.0, 0.0, 0.0])
			bend += Vector3(back[0] * signf(yaw), back[1], back[2]) * lean * float(cockpit_3d.meta.get("scale", 1.0))
			var at: Vector3 = -_bc_rest / aircraft.scale.x + bend
			own_bc.position = _bc_rest - (bend + _lean_off(at)) * aircraft.scale
	camera.current = inside
	chase.current = not inside
	# The original cockpit projection (docs/cockpit.md "3D view"): its focal length and projection
	# centre, scaled and placed like the 2D art; the head yaw / pitch with FUN_00585270:
	# pitch = max(head pitch − 5.5°, 0.1·(|yaw| − 90°)), the jet's roll kept.
	var f: float = cockpit.focal_length()
	var dy: float = cockpit.projection_centre().y - cockpit.size.y / 2.0
	camera.set_frustum(camera.near * cockpit.size.y / f, Vector2(0, dy * camera.near / f), camera.near, camera.far)
	var h: Vector2 = views.head_angles()
	var pitch: float = cockpit.view_pitch(h)
	views.padlock_raise = deg_to_rad(cockpit.VIEW_3D_LOOK_DOWN_DEG) if cockpit.three_d() else 0.0
	if cockpit.three_d():  # ours, the 3D cockpit: the head looks down at its panel (free look's pitch_min)
		pitch = h.y - views.padlock_raise
	camera.rotation = Vector3(pitch, -h.x, 0)
	# Cockpit eye ≥ 1 m above the terrain (0x610e14).
	var g = scene_ground(rig.position)
	camera.position = Vector3.ZERO
	if g != null and rig.position.y < g + 1.0:
		camera.global_position.y = g + 1.0
	# A hit shakes the view (FM motion 0xd, amplitude 0..1; our rendering: up to 2° decaying in 0.5 s).
	if _shake > 0.0:
		_shake = maxf(_shake - dt * 2.0, 0.0)
		camera.rotation += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * deg_to_rad(2.0) * _shake
	# The F-15s' buffet at high angle of attack (iaf-flight high_alpha.rs) and past their speed limit (limits.rs
	# overspeed_shake), in the cockpit's view.
	var buffet := float(flight_state().get("buffet_level", 0.0))
	if buffet > 0.0:
		camera.rotation += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * deg_to_rad(BUFFET_DEG) * buffet
	# External views look at their target with roll 0.
	if not pose.is_empty():
		chase.position = pose[0]  # the pose is in the scene frame (views.gd), look_at takes a global point
		if (pose[1] - pose[0]).length() > 0.01:
			var up := Vector3.UP if absf((pose[1] - pose[0]).normalized().y) < 0.999 else Vector3.FORWARD
			chase.look_at(to_global(pose[1]), up)
	_shadow_fit(inside, pose)


## The sun's first shadow split (ours, docs/rendering.md §3.1 "The first split"), set each frame. In an external view:
## SHADOW_FIT_M past the followed object's shadow on the ground, or past the object itself when the shadow lies beyond
## SHADOW_FIT_CAP of the second split; the scene's when the object too lies beyond it (a far view gains nothing from a
## larger first cascade). The jet's shadow so takes the first cascade's fine texels at the chase distances. In the 3D
## cockpit drawn in the flight's world: Cockpit3d.SPLIT_M (its shadows sharp on the panel). Else the scene's (_split_1).
func _shadow_fit(inside: bool, pose: Array) -> void:
	var sun := $Sun as DirectionalLight3D
	var split := _split_1
	if not inside and not pose.is_empty():
		var top := sun.directional_shadow_split_2 * sun.directional_shadow_max_distance * SHADOW_FIT_CAP
		var near := (pose[1] - pose[0]).length() as float + SHADOW_FIT_M
		var far := near
		var dir := -sun.global_basis.z  # the light's travel
		var g = scene_ground(pose[1])
		if g != null and dir.y < -0.05 and pose[1].y > g:
			far = maxf(near, (pose[1] + dir * ((pose[1].y - g) / -dir.y) - pose[0]).length() + SHADOW_FIT_M)
		var d := far if far <= top else near
		if d <= top:
			# Whole SHADOW_FIT_STEP steps: a split moving each frame would resize the cascade and its edges would crawl.
			var m := pow(SHADOW_FIT_STEP, ceilf(log(d) / log(SHADOW_FIT_STEP)))
			split = clampf(m, SHADOW_FIT_MIN, top) / sun.directional_shadow_max_distance
	elif inside and cockpit_3d != null and cockpit_origin == null and cockpit_3d.is_visible_in_tree():
		split = Cockpit3d.SPLIT_M * cockpit_3d.global_basis.get_scale().x / sun.directional_shadow_max_distance
	sun.directional_shadow_split_1 = split


## The followed object of an external view is gone: circle its last position, cockpit after 6 s
## (FUN_00581390(t, entity, 600) + "Change Camera Mode Event" at now + 6 s; no attacker is known here, so
## the "attacker within 1000 m" branch never runs).
func _followed_destroyed() -> void:
	views.set_circle(null, 600.0, Views.WRECK)
	var since: float = views.now
	get_tree().create_timer(6.0, false).timeout.connect(
		func():
			if views.type == Views.WRECK and views._circle_t0 == since:
				views.set_cockpit(Views.HUD_ONLY if views.hud_pref else Views.COCKPIT)
	)


## The gear was held at the last indicator update (_update_indicators: its legs start once released).
var _gear_was_held := false
## The way the legs were last to go (_gear_way), for its change by the F-15's emergency handle.
var _gear_was_down := true


## The gear held where it is: gear damage (7, docs/damage.md §5.2), or Modern IAF's hydraulic system B lost with the
## ALT GEAR handle in (IafFlight.failures `gear_held`, modern-iaf/docs/training.md §15). Never on the original model.
func _gear_held() -> bool:
	if player_damage.flags[7]:
		return true
	var f: Dictionary = flight.failures() if flight != null and flight.has_method("failures") else {}
	return bool(f.get("gear_held", false))


## The way the gear goes: the lever's, or down on an F-15 with its emergency handle pulled or weight on the gear.
func _gear_way() -> bool:
	return gear_down or (flight != null and flight.has_method("gear_kept_down") and flight.gear_kept_down())


## The leg jammed up (IafFlight.failures `leg_up`: 0 nose, 1 left, 2 right; the F-15s' one leg up), -1 none.
func _leg_up() -> int:
	return int(flight.failures().get("leg_up", -1)) if flight != null and flight.has_method("failures") else -1


## Gear legs / flaps lamps and the panel indicators the cockpit shows.
func _update_indicators(delta: float) -> void:
	var held := _gear_held()
	var down := _gear_way()
	var released := not held and (_gear_was_held or down != _gear_was_down)
	_gear_was_held = held
	_gear_was_down = down
	var jammed := _leg_up()
	for i in 3:
		if i == jammed:
			if down and gear_legs[i] == 0:
				gear_legs[i] = 1  # in transit: its light out, the handle's lit
				leg_timers[i] = GEAR_LEG_TIME
			continue
		# A gear held at the handle's move (hydraulic system B lost) starts once released (ALT GEAR pulled), one the
		# F-15's emergency handle turns at its pull or RESET.
		if released and gear_legs[i] == (0 if down else 2):
			gear_legs[i] = 1
			leg_timers[i] = GEAR_LEG_TIME
		if gear_legs[i] == 1 and not held:
			leg_timers[i] -= delta
			if leg_timers[i] <= 0.0:
				gear_legs[i] = 2 if down else 0
	# With both main legs up the nose leg reads up (FUN_0045b150).
	if gear_legs[1] == 0 and gear_legs[2] == 0:
		gear_legs[0] = 0
	if flaps_state == 1:
		flaps_timer -= delta
		if flaps_timer <= 0.0:
			flaps_state = 2 if flaps > 0.0 else 0
	cockpit.gear_legs = gear_legs
	# A leg down and locked whose light says it is not (IafFlight.failures `unsafe_leg`).
	var bad := int(flight.failures().get("unsafe_leg", -1)) if flight != null and flight.has_method("failures") else -1
	if bad >= 0 and gear_legs[bad] == 2:
		cockpit.gear_legs = gear_legs.duplicate()
		cockpit.gear_legs[bad] = 1
	cockpit.flaps_state = flaps_state
	cockpit.gear_handle_down = gear_down
	cockpit.indicators[5] = speed_brake_out()  # the air brake light


## The screen capture (SysRQ, command 0x88 → FUN_004dc8d0: the frame as IafJets%03d.bmp in the game folder, the
## counter from 0 each run, no message). Ours: the frame as PNG in Settings.SCREENSHOT_DIR (or `screenshot_dir`),
## named by the date and time (docs/deviations.md). Returns the file's path, "" when nothing was written.
var screenshot_dir := ""


func screenshot() -> String:
	var dir := screenshot_dir
	if dir == "":
		if Settings.isolated():
			return ""  # tests never write into the player's data
		dir = Settings.SCREENSHOT_DIR
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(dir)
	var stem := "IafJets-%s" % Settings.file_stamp()
	var path := dir.path_join(stem + ".png")
	var n := 1
	while FileAccess.file_exists(path):
		n += 1
		path = dir.path_join("%s-%d.png" % [stem, n])
	return path if img.save_png(path) == OK else ""


func _record(st: Dictionary, delta: float) -> void:
	_log_t += delta
	if (Settings.isolated() and blackbox_path == "") or not Settings.blackbox:
		return  # tests never write into the player's data
	if _log == null:
		var path := blackbox_path
		if path == "":
			DirAccess.make_dir_recursive_absolute(Settings.BLACKBOX_DIR)
			var old := Array(DirAccess.get_files_at(Settings.BLACKBOX_DIR)).filter(
				func(f): return f.begins_with("flight-") and f.ends_with(".jsonl")
			)
			old.sort()  # the names sort by time
			for f in old.slice(0, maxi(0, old.size() - Settings.BLACKBOX_KEEP + 1)):
				DirAccess.remove_absolute(Settings.BLACKBOX_DIR.path_join(f))
			path = Settings.BLACKBOX_DIR.path_join("flight-%s-m%d.jsonl" % [Settings.file_stamp(), mission_id])
		_log = FileAccess.open(path, FileAccess.WRITE)
		_log_version = Settings.blackbox_version()
		if _log == null:
			return
		if blackbox_path == "":
			Settings.blackbox_file = path
		print("blackbox: %s" % ProjectSettings.globalize_path(path))
		var cfg: ConfigFile = Settings.write_config()
		var settings := {}
		for section in cfg.get_sections():
			settings[section] = {}
			for k in cfg.get_section_keys(section):
				if section == "sim" or Settings.has_setting(k):  # the game's own settings only (IAF 2026's)
					settings[section][k] = cfg.get_value(section, k)
		var head := {
			"blackbox": _log_version,
			"date": Time.get_datetime_string_from_system(),
			"mission": mission_id,
			"flight": Settings.player_flight,
			"type": int(player.get("type", -1)),
			"jet": player.get("fm_section", ""),
			"pilot": Settings.pilot_callsign,
			"loadouts": Settings.arm_loadouts,
			"route": route.map(func(w): return {"name": w.name, "x": w.world.x, "y": w.world.y}),
			"threats": _log_threats(),
			"origin": [terrain.world_origin.x, terrain.world_origin.y],
			"settings": settings,
			"columns": BLACKBOX_COLUMNS + (BLACKBOX_V2 if _log_version >= 2 else [])
		}
		if _log_version >= 2:
			head["name"] = String(Settings.airframe(int(player.get("type", -1))).get("name", ""))  # e.g. "F-16I Sufa"
		_log.store_line(JSON.stringify(head))
	_log_st = st
	var air := not bool(st.on_ground)
	if air != _log_air:
		_log_air = air
		var e := {"event": "lift-off"} if air else {"event": "touchdown", "sink_ms": snappedf(-_log_vs, 0.01)}
		if air and st.has("mass_kg"):
			e["mass_kg"] = snappedf(float(st.mass_kg), 1.0)  # the course's lift-off reference by weight (training.rs)
		_log_event(st, e)
	if air:
		_log_vs = float(st.get("vs_fpm", 0.0)) * 0.3048 / 60.0
	var ap: int = autopilot.mode if autopilot != null else 0
	if cockpit.mpd != null and flight != null and flight.f15_ap_on():
		ap = 3  # the F-15I's own modes
	if ap != _log_ap:
		_log_ap = ap
		_log_event(st, {"event": "autopilot", "mode": ["off", "level", "nav", "f15"][clampi(ap, 0, 3)]})
	if weapons != null and weapons.stores != null:
		var wpn := "%d %s" % [weapons.master, weapons.stores.current_name()]
		if wpn != _log_weapon:
			_log_weapon = wpn
			_log_event(st, {"event": "weapon", "master": weapons.master, "store": weapons.stores.current_name()})
	if _log_t >= _log_los_next:
		_log_los_next = _log_t + 1.0
		_log_masking()
	if _log_t < _log_next:
		return
	_log_next = _log_t + 0.1
	var ground = terrain.height_at(rig.position)
	_log.store_line(
		JSON.stringify(
			(
				[
					_r(_log_t, 0.01),
					_r(rig.position.x + origin_shift.x, 0.1),  # about the header's origin, the flight's start
					_r(rig.position.z + origin_shift.z, 0.1),
					_r(rig.position.y, 0.1),
					_r(rig.position.y - ground, 0.1) if ground != null else null,
					_r(float(st.get("vs_fpm", 0.0)) * 0.3048 / 60.0, 0.01),
					_r(st.speed_kt, 0.1),
					_r(st.get("mach", 0.0), 0.01),
					_r(st.get("aoa", 0.0), 0.1),
					_r(st.get("g", 1.0), 0.01),
					_r(st.heading, 0.1),
					_r(st.pitch, 0.1),
					_r(st.roll, 0.1),
					st.on_ground,
					st.get("engine_on", true),
					_r(throttle, 0.01),
					brakes,
					gear_down,
					_r(flaps, 0.01),
					_r(stick.x, 0.01),
					_r(stick.y, 0.01),
					_r(rudder, 0.01),
					_r(st.get("internal_fuel_kg", 0.0), 1.0),
					_log_ap,
					String(flight.ap_stage()),
					Engine.get_frames_per_second()
				]
				+ (
					[
						_r(float(st.get("rpm", 0.0)) * 100.0, 0.1),
						bool(st.get("avionics", true)),
						int(st.get("power", 2))
					]
					if _log_version >= 2
					else []
				)
			)
		)
	)
	_log.flush()


static func _r(v, step: float) -> float:
	return snappedf(float(v), step)


## A blackbox event line: {"t", "event", ...} with the height and speed of that moment.
func _log_event(st: Dictionary, e: Dictionary) -> void:
	if _log == null or st.is_empty():
		return
	var ground = terrain.height_at(rig.position)
	e.merge(
		{
			"t": snappedf(_log_t, 0.01),
			"agl_m": snappedf(rig.position.y - ground, 0.1) if ground != null else null,
			"speed_kt": snappedf(float(st.speed_kt), 0.1),
			"pitch": snappedf(float(st.pitch), 0.1)
		}
	)
	_log.store_line(JSON.stringify(e))
	_log.flush()


## The armed ground / AI units for the header: [{key, name, type, x, y}] (mission world).
func _log_threats() -> Array:
	if ai == null or ai.get("combat") == null:
		return []
	var out := []
	for u in ai.combat.units.values():
		var w: Vector3 = runtime._world_of(u.ent)
		out.append(
			{
				"key": String(u.ent.key),
				"name": String(u.ent.name),
				"type": int(u.w.get("type", 0)),
				"weapon": String(u.w.get("name", "")),
				"x": snappedf(w.x, 1.0),
				"y": snappedf(w.y, 1.0)
			}
		)
	return out


## Each armed enemy within its engage / sensor range: its terrain line of sight to the jet gained or lost (once a
## second; the sites' own check, IafRadar.line_of_sight through combat.gd); the jet leaving the reach in sight, or the
## unit destroyed: lost.
func _log_masking() -> void:
	if ai == null or ai.get("combat") == null or runtime == null:
		return
	var me := player_world()
	for u in ai.combat.units.values():
		if u.air or not enemy_of_player(u.ent):
			continue
		var at: Vector3 = runtime._world_of(u.ent)
		var reach := maxf(u.sensor_r, u.range_m)
		var key := String(u.ent.key)
		if int(u.ent.state) >= 3 or reach <= 0.0 or at.distance_to(me) > reach:
			if _log_los.get(key, false):
				blackbox_event({"event": "masked", "key": key})
			_log_los.erase(key)
			continue
		var seen: bool = ai.combat.line_of_sight(at, me)
		if _log_los.get(key, not seen) != seen:
			blackbox_event({"event": "in_sight" if seen else "masked", "key": key})
		_log_los[key] = seen


## The player's countermeasure key (chaff, flare; the CMS forward "program" or right "consent"), pressed: the
## recorder's `countermeasure` event, whether or not a decoy leaves (training.md §16.13 `countermeasure_time`).
func _log_countermeasure(input: String) -> void:
	_log_event(_log_st, {"event": "countermeasure", "input": input})


## An event from another system (weapons, combat, runtime): a unit `key` gets its name, weapon and range to the jet.
func blackbox_event(e: Dictionary) -> void:
	if _log == null:
		return
	var key := String(e.get("key", ""))
	var ent: Dictionary = runtime.entities.get(key, {}) if runtime != null and key != "" else {}
	if not ent.is_empty():
		e["unit"] = String(ent.name)
		e["dist_m"] = snappedf(runtime._world_of(ent).distance_to(player_world()), 1.0)
		var u = ai.combat.units.get(key) if ai != null and ai.get("combat") != null else null
		if u != null and not e.has("weapon"):
			e["weapon"] = String(u.w.get("name", ""))
	_log_event(_log_st, e)


## Any throttle command starts the engine (FUN_0059f7d0 sets S+0x1d0), even at idle; not in Modern IAF, whose start is
## its own command (Settings.throttle_starts_engine, modern-iaf/docs/training.md §7).
func _throttle_event() -> void:
	if flight != null:
		if Settings.throttle_starts_engine():
			flight.set_engine_on(true)
		# The event reaches the flight model at once (several keys in one frame add up, §15.8).
		flight.set_controls(stick, rudder, throttle, flaps, gear_down, brakes)


## The flaps lever (GEV 0xc): refused while the flaps are damaged; 2 s per step.
func _flaps_lever() -> void:
	if player_damage.flags[4]:
		return
	flaps = 0.0 if flaps > 0.0 else 1.0
	if flaps_state != 1:
		flaps_state = 1
		flaps_timer = FLAPS_STEP_TIME


## The gear lever (docs/flight-model.md §12): raising it is ignored on the ground, lowering it
## is refused above 300 kt true airspeed; both silently.
func _toggle_gear() -> void:
	if player_damage.flags[7]:
		return  # gear damage: no leg can move, the command is ignored (FUN_0044f970)
	if flight == null:
		gear_down = not gear_down
		return
	var st: Dictionary = flight.state()
	if gear_down and st.on_ground:
		return
	if not gear_down and st.speed_kt > GEAR_DOWN_MAX_KT:
		return
	gear_down = not gear_down
	# Each leg only starts moving from locked (flight-model.md §12): 2 -> 1 -> 0 or 0 -> 1 -> 2; a held gear does not.
	for i in 3:
		if gear_legs[i] == (0 if _gear_way() else 2) and not _gear_held():
			gear_legs[i] = 1
			leg_timers[i] = GEAR_LEG_TIME


## Ours, the 3D cockpit: the lean (views.gd lean, m in the jet's frame) from the eye at `eye` (the cockpit-view model's
## frame), cut short of the cockpit's surfaces (cockpit3d.gd lean_clear), then the way to the full MFD view's eye
## (_mfd_step); the pilot's body hidden while the eye is off the seat.
func _lean_off(eye: Vector3) -> Vector3:
	if cockpit_3d == null:
		return Vector3.ZERO
	var fwd: Array = cockpit_3d.meta.get("lean_forward", [])
	views.lean_forward = Vector2(fwd[0], fwd[1]) if fwd.size() == 2 else views.LEAN_FORWARD
	# A lean key let go after its Shift reads as another key's release (or none): an axis whose keys are all up stops.
	for axis in 3 if not _lean_keys.is_empty() else 0:  # no lean records: the command alone moves it (a test)
		if views.lean_moving(axis) and not _lean_keys.any(func(i): return _lean_axis(i) == axis and _held_key(i)):
			views.lean_key(axis, 0)
	var off: Vector3 = views.lean
	if off != Vector3.ZERO:
		off *= cockpit_3d.lean_clear(eye, eye + off)
	if _mfd_t > 0.0:
		off = off.lerp(_mfd_pose[0] - eye, smoothstep(0.0, 1.0, _mfd_t))
	cockpit_3d.show_body(off.length() < 0.01)
	return off


## Ours, the full MFD view (Modern IAF's keys.json, command 207: Shift + , the left display, Shift + . the right one;
## the user, 2026-11-18: "have a lean button + full MFD view"): the eye MFD_VIEW_M out on display `mfd_view`'s normal
## (cockpit3d.gd display_frame), looking at its centre, the focal length such that the display with its push buttons
## fills MFD_VIEW_FILL of the screen's width or height; eased there and back in MFD_VIEW_S. The same key, Esc or a
## view that leaves the cockpit ends it. The jet flies on and every other key works as from the seat.
const MFD_VIEW_M := 0.4
const MFD_VIEW_FILL := 0.9
const MFD_VIEW_S := 0.25
var mfd_view := -1  # the display seen close up: 0 left, 1 right
var _mfd_t := 0.0  # 0 the seat .. 1 the close-up
var _mfd_pose := []  # [eye (the cockpit-view model's frame), head (views.gd head), focal length (px)]
var _mfd_head := Vector2.ZERO  # the head to go back to


## Command 207: display `i` close up, or back to the seat from it.
func mfd_view_key(i: int) -> void:
	var d: Array = cockpit_3d.display_frame(i) if cockpit_3d != null and views.cockpit_drawn() else []
	if d.is_empty() or mfd_view == i:
		mfd_view = -1
		return
	var focal: float = MFD_VIEW_FILL * MFD_VIEW_M * minf(cockpit.size.x / d[2], cockpit.size.y / d[3]) / 2.0
	var n: Vector3 = d[1]
	# The view's axis meets the screen at the projection's centre (_apply_view): the head aims that far off the
	# display's centre, so the display sits in the screen's middle.
	var dy: float = cockpit.projection_centre().y - cockpit.size.y / 2.0
	var pitch := asin(-n.y) + deg_to_rad(cockpit.VIEW_3D_LOOK_DOWN_DEG) - atan(dy / focal)
	if mfd_view < 0 and _mfd_t == 0.0:
		_mfd_head = views.head_goal()
	# ponytail: from one display straight to the other the view cuts; ease between the two if that reads badly.
	_mfd_pose = [d[0] + n * MFD_VIEW_M, Vector2(atan2(-n.x, n.z), pitch), focal]
	mfd_view = i


## The full MFD view's step: the head and the focal length on their way (the eye's: _lean_off).
func _mfd_step(dt: float) -> void:
	if _mfd_t == 0.0 and mfd_view < 0:
		return
	var inside: bool = cockpit_3d != null and views.cockpit_drawn()
	if not inside:
		mfd_view = -1
	_mfd_t = move_toward(_mfd_t, 1.0 if mfd_view >= 0 else 0.0, dt / MFD_VIEW_S) if inside else 0.0
	var s := smoothstep(0.0, 1.0, _mfd_t)
	var seat: float = cockpit.view_3d_focal(true)
	if _mfd_t > 0.0:
		views.head = _mfd_head.lerp(_mfd_pose[1], s)
	else:
		views.set_head(_mfd_head)  # a mouse look made in the close-up is dropped with it
	cockpit.focal_3d = seat * pow(_mfd_pose[2] / seat, s) if _mfd_t > 0.0 else 0.0


## The key table's lean records (command 204), found once.
var _lean_keys: Array:
	get:
		if _lean_rec.is_empty() and keys != null:
			_lean_rec = range(keys.size()).filter(func(i): return int(keys.records[i].press[0]) == 204)
		return _lean_rec
var _lean_rec := []


func _lean_axis(i: int) -> int:
	return int(keys.records[i].press[1])


func _held_key(i: int) -> bool:
	return keys.held(i, Settings.key_bindings)


## The cockpit's zoom by `step`; ours, the 3D cockpit with the mouse look: the wheel's zoom keeps the point under the
## pointer `at` (viewport px) under it, the head turning toward it as the view narrows (the user, 2026-11-15: "can't
## zoom in to see things under the throttle"), as an image viewer zooms; the keys zoom about the view's centre.
func _zoom_cockpit(step: float, at = null) -> void:
	if mfd_view >= 0 or _mfd_t > 0.0:
		return  # the full MFD view has its own focal length; the seat's zoom is kept for the way back
	var ray := Vector3.ZERO
	if (
		at != null
		and cockpit.three_d()
		and Settings.cockpit_mouse_look()
		and views.cockpit_drawn()
		and views.snap == null
	):
		ray = camera.project_local_ray_normal(at)
	var f0: float = cockpit.focal_length()
	cockpit.zoom = clamp(cockpit.zoom + step, cockpit.zoom_floor(), cockpit.zoom_limit())
	if ray.z >= 0.0:
		return
	# The pointer's offset from the projection centre is f · tan(angle): at the new focal length the same offset is the
	# camera's ray `after`. The head turns until that ray looks where the old one did (bearing and elevation in the jet's
	# frame, a few rounds: the head's pitch turns an off-centre ray's bearing too; the camera's turn as _apply_view's).
	var k: float = f0 / cockpit.focal_length()
	var want: Vector3 = camera.transform.basis * ray
	var after := Vector3(ray.x * k, ray.y * k, ray.z).normalized()
	var bearing := func(v: Vector3) -> float: return atan2(v.x, -v.z)
	var elevation := func(v: Vector3) -> float: return atan2(v.y, Vector2(v.x, v.z).length())
	var h0: Vector2 = views.head_angles()
	var h := h0
	for i in 4:
		var now: Vector3 = Basis.from_euler(Vector3(h.y - deg_to_rad(cockpit.VIEW_3D_LOOK_DOWN_DEG), -h.x, 0)) * after
		h += Vector2(wrapf(bearing.call(want) - bearing.call(now), -PI, PI), elevation.call(want) - elevation.call(now))
	views.look_by(h - h0)


## Ours (Settings.cockpit_mouse_look, Modern IAF): the right drag turns the head in the cockpit, twice the pointer's
## angle on the screen (85° across the wide view: a 180° turn in about one screen's width of drags).
const MOUSE_LOOK_GAIN := 2.0


## The right button's look on (held) or off: the pointer captured while on, then shown again where it was (a captured
## pointer is moved to the window's centre). Off also when the button came up unseen (a Control took the release, the
## window lost the focus: _process) or a pause or menu froze the flight (_freeze), so the pointer never stays hidden.
func _look(on: bool) -> void:
	if on and not looking:
		_look_from = get_viewport().get_mouse_position()
	var was := looking
	looking = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if was and not on:
		get_viewport().warp_mouse(_look_from)


func _unhandled_input(event: InputEvent) -> void:
	var mouse_look: bool = Settings.cockpit_mouse_look() and views.cockpit_drawn() and views.snap == null
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_look(event.pressed)
		if mouse_look and event.pressed and event.double_click:
			views.set_cockpit(Views.COCKPIT)  # the head back to straight ahead at the pan rate
	elif event is InputEventMouseMotion and looking and mouse_look:
		views.look_by(Vector2(event.relative.x, -event.relative.y) * MOUSE_LOOK_GAIN / cockpit.focal_length())
	elif (
		event is InputEventPanGesture
		or (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		)
	):
		# Ours: the wheel or the trackpad, one way per scroll (Settings.zoom_steps).
		var n := Settings.zoom_steps(event)
		if n != 0 and in_cockpit:
			_zoom_cockpit(0.05 * n, event.position)
		elif n != 0 and views.pos_mode == Views.Pos.ORBIT:
			# Ours: the wheel steps the orbit distance within the original's limits.
			views.dist = clampf(views.dist * pow(0.9 if n > 0 else 1.1, absi(n)), views.dmin, views.dmax)
	elif event is InputEventMouseMotion and looking and views.pos_mode == Views.Pos.ORBIT:
		# Ours: RMB drag turns the orbit (heading / pitch, as the pan keys).
		views.orbit_heading += event.relative.x * 0.005
		views.orbit_pitch += event.relative.y * 0.005
	elif event is InputEventJoypadButton and Joystick.button_of(event) >= 0:
		_joy_button(event)
	elif event is InputEventKey and not event.pressed:
		if event.keycode == KEY_V:
			cockpit.release_panel()  # ours: a held V glances (cockpit.gd toggle_panel)
		# Release commands of the table (Space up 0x41, Tab up 0x43).
		var rel: int = keys.find_key(keys.key_of_event(event), Settings.key_bindings)
		if rel >= 0 and not rel in _held_records:  # a held record's release is _read_controls' (its exact modifier)
			_release_command(keys.records[rel].release)
	elif event is InputEventKey and event.pressed and addon != null and addon.key(event):
		return  # the project's flight add-on took it (Modern IAF's radio menu, Settings.flight_addon)
	elif event is InputEventKey and event.pressed:
		if event.echo:
			# Held PgUp / PgDn keep sliding the panel (our keys); other repeats do nothing.
			# Shift: the head's lean; Ctrl: the modern MFDs' DMS up / down (Modern IAF's keys.json).
			if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN] and not event.shift_pressed and not event.ctrl_pressed:
				_own_key(event)
			return
		# The original key table first (docs/controls.md, with the player's rebinds); our own keys
		# only where the table has no command we implement for that key.
		var rec: int = keys.find_key(keys.key_of_event(event), Settings.key_bindings)
		if rec >= 0 and Joystick.drops_key(int(keys.records[rec].press[0])):
			return  # RPM ± 5 / throttle presets while the throttle axis is used (FUN_004e0b80)
		if rec in _held_records:
			return  # polled in _read_controls, its press and its release (a tap within one frame is no press)
		if rec >= 0 and _hand_press(keys.records[rec].press):
			return
		_own_key(event)


## A record's press command from a key or a joystick button; false for the commands not implemented yet.
func _press(cmd: Array) -> bool:
	# The flight window's own commands (CFlightWnd::OnGameEvent 0x4dc280): Esc, Ctrl+P, Ctrl+O.
	if int(cmd[0]) == 122 and mfd_view >= 0 and not paused and not menu_open and _msgbox == null:
		mfd_view = -1  # Esc: back from the full MFD view to the seat
		return true
	if window_key(int(cmd[0])):
		return true
	if (ejected or fatal_hit) and not int(cmd[0]) in [18, 20, 21, 28, 134, 272, 273]:
		return true  # control mode 0: the jet no longer takes the player's commands
	return _command(cmd)


## A joystick button (FUN_004e0dc0): the first record with that button (+0x1c) sends its press / release
## command as it is — no drops and no roll / pitch rewrite, so a button on Roll / Pitch does nothing (the
## controller has no case for events 2 / 3), one on Rudder moves the rudder. A release counts only after its
## press (the poller's held list).
## A second device's button (Modern IAF: a throttle's) is its own binding (Joystick.button_of).
func _joy_button(event: InputEventJoypadButton) -> void:
	var b := Joystick.button_of(event)
	if b < 0:
		return  # the hat (the POV snap views, Joystick.poll)
	if event.pressed:
		if _held_buttons.has(b):
			return
		_held_buttons[b] = true
	elif not _held_buttons.erase(b):
		return
	var rec: int = keys.find_joystick(b, Settings.key_bindings)
	if rec < 0:
		return
	var cmd: Array = keys.records[rec].press if event.pressed else keys.records[rec].release
	if int(cmd[0]) == 10:
		if not (ejected or fatal_hit):
			_apply_held(rec, cmd)
	elif event.pressed:
		_hand_press(cmd)
	else:
		_release_command(cmd)


## A key's or a joystick button's press (_press), with its cockpit control's click (switch_click). The 3D cockpit's
## controls click in cockpit3d_controls.gd (put, _send).
func _hand_press(cmd: Array) -> bool:
	var n: int = sounds.played.size() if sounds != null else 0
	var done := _press(cmd)
	if not (ejected or fatal_hit):  # the jet takes no command then (_press): no switch moved
		switch_click(cmd, n)
	return done


## The click of command `cmd`'s cockpit control (IafCockpitSound.switch_sound: Modern IAF's switches, knobs and
## buttons; none for the 1998 game's commands) unless a click has played since the `n`th sound.
func switch_click(cmd: Array, n: int) -> void:
	if sounds == null or sounds.played.slice(n).has("SFX_BUTTON/None"):
		return
	var code := String(ClassDB.class_call_static("IafCockpitSound", "switch_sound", int(cmd[0])))
	if code != "":
		sounds.play(code)


## Runs a key-table command [id, p1, p2] (docs/controls.md: the ids reach the game as WM 0x532);
## false for the commands not implemented yet.
func _command(cmd: Array) -> bool:
	var p1 := int(cmd[1])
	if _no_such_switch(cmd):
		return true
	match int(cmd[0]):
		2, 3, 10, 139, 140:
			return true  # roll / pitch / rudder / EO pan: held keys, polled in _read_controls
		9:
			# Throttle presets 1-8: GEV 9 -> motion 2 with p1 * 0.01 (FUN_0044e470); dropped in AP NAV.
			if autopilot != null and not autopilot.throttle_allowed():
				return true
			throttle = p1 * 0.01
			_throttle_event()
		5:
			# "RPM + 5": throttle +0.0925 only if it stays <= 1 (events 3/4, docs/flight-model.md §8).
			if autopilot != null and not autopilot.throttle_allowed():
				return true
			var cur: float = flight.state().throttle if flight != null else throttle
			if cur + 0.0925 <= 1.0:
				throttle = cur + 0.0925
			_throttle_event()
		6:
			if autopilot != null and not autopilot.throttle_allowed():
				return true
			var cur: float = flight.state().throttle if flight != null else throttle
			throttle = maxf(cur - 0.0925, 0.0)
			_throttle_event()
		12:
			_flaps_lever()
		16:
			# Autopilot level / navigation / off (GEV 0x10).
			if autopilot != null:
				autopilot.key()
		14:
			_toggle_gear()
		17:
			# GEV 0x11: refused while the air brakes are damaged (flag 5, @44c821).
			# Ours: p1 1 on / -1 off, the key held (Modern IAF's keys.json, record 22); the original's p1 0 flips them.
			if p1 < 0:
				brakes = false
			elif not player_damage.flags[5]:
				brakes = p1 > 0 or not brakes
		73:
			player_damage.extinguish()  # GEV 0x49, fire extinguisher (X)
			if flight != null and flight.has_method("set_switch") and flight.set_switch("discharge", 1):
				# The F-15s' FIRE EXT at DISCHARGE, springing back: their bottle (sixdof/emergencies.rs)
				get_tree().create_timer(0.5).timeout.connect(func(): flight.set_switch("discharge", 0))
		31:
			_full_screen_key()
		70:
			if weapons != null:
				weapons.ecm_key()  # GEV 0x46, ECM Jammer on/off (J)
		51:
			if weapons != null:
				weapons.harm_next()  # controller case 0x33, the next HARM target (Ctrl+Return)
		18:
			_eject_key()
		19:
			_chute_key()
		206, 230, 231, 293:
			_switch_key(cmd)
		232:
			cat3 = not cat3  # ours, the STORES CONFIG switch (Modern IAF's keys.json, record 205)
		233, 234:
			_gps_key(int(cmd[0]) == 234)  # ours, the GPS bomb's keys (Modern IAF's keys.json, records 206 / 207)
		290:
			# Ours, the bombs' release submode, fuze and arming delay (Modern IAF's keys.json, records 226-228;
			# modern-iaf/docs/weapons.md §9): the new setting as a subtitle.
			if weapons != null:
				var t: String = weapons.delivery_key(p1)
				if t != "":
					_cockpit_note(t)  # the SMS's A-G page
		291:
			# Ours, the RET DEPR wheel (records 229 / 230): the reticle 5 mr down (p1 1) or up, over the wheel's travel
			# (cockpit3d_controls.gd DEPR_MAX_MR, 260 mr).
			cockpit.depr_mr = clampf(float(cockpit.depr_mr) + 5.0 * p1, 0.0, 260.0)
		292:
			# Ours, Modern IAF's F-16s: the autopilot's PITCH (p1 0) or ROLL (p1 1) switch a step up (p2 1) or down (-1)
			# (keys.json records 231-234; modern-iaf/docs/research/f16-autopilot.md).
			if _ap_switches():
				set_ap_switch(p1, int(flight.ap_state().get(["pitch", "roll"][clampi(p1, 0, 1)], 0)) + int(cmd[2]))
		294:
			if _ap_switches():  # TRIM/AP DISC (record 236)
				ap_disc = not ap_disc
				_cockpit_note("TRIM/AP DISC " + ("DISC" if ap_disc else "NORM"))  # the PITCH switch drops
		295:
			if _ap_switches():  # FLCS RESET (record 237)
				flight.flcs_reset()
				_cockpit_note("FLCS RESET")  # the FLCS FAULT caution goes out
		20, 21:
			# Zoom (events 0x14 / 0x15, held): the orbit distance ±60 m/s in the external orbit views; in the
			# cockpit our art zoom, one step per press (the original's z only sets the culling angle).
			if views.cockpit_like():
				_zoom_cockpit(0.05 if int(cmd[0]) == 20 else -0.05)
			else:
				views.pan(int(cmd[0]), true)
		22:
			_snap_command(p1, int(cmd[2]))
		23, 24, 26, 27:
			views.pan(int(cmd[0]), true)
		28:
			_view_command(p1)
		103:
			_visual_lock()
		124:
			# I-mode (controller case 0x7c): toggles ctl+0x60 and the cockpit's copy S+0xe68 (FUN_004467b0).
			imode = not imode
			cockpit.imode = imode
		33, 34, 36, 38, 39, 44, 45, 49:
			# Radar events (docs/radar.md): the radar page goes on an MFD first if none shows it.
			cockpit.radar_mfd()
			weapons.radar_event(int(cmd[0]))
		43:
			# R (event 0x2b): shows the radar page if no display shows it, else A-A / A-G (and on).
			if cockpit.radar_shown():
				weapons.radar_event(0x2b)
			else:
				cockpit.radar_mfd()
		90:
			# SET_MFD_SCREEN(page) (FUN_0044a240 case 0x5a, docs/mfd.md §5): 3 TSD (T), 4 damage (D), 6 FLIR (I: with
			# the pod), 7 RWR (U); a placed page clicks (SFX_BUTTON @44d269), a refused one is silent.
			if p1 in [3, 4, 7]:
				if cockpit.show_mfd_page(p1) != null:
					sounds.play("SFX_BUTTON")
			elif p1 == 6:
				# Ours: the F-35I's panoramic display starts a TFLIR it already shows (pcd.gd flir_key).
				if weapons != null and ((cockpit.pcd != null and cockpit.pcd.flir_key()) or weapons.flir_on()):
					sounds.play("SFX_BUTTON")
				if Settings.modern_mfds():
					cockpit.command_pod()
			else:
				return false
		106:
			# L (event 0x6a): the laser, with the FLIR pod.
			if weapons != null:
				weapons.laser_button()
		60:
			weapons.select_ag()
		62:
			weapons.select_aa()
		64:
			weapons.fire_selected()
		66:
			weapons.gun_key()
		72:
			weapons.jettison()
		68:
			_log_countermeasure("chaff")
			weapons.dispense(540)  # chaff (event 0x44)
		69:
			_log_countermeasure("flare")
			weapons.dispense(550)  # flare (event 0x45)
		98:
			weapons.nav_key(p1)
			if p1 == 0 and cockpit.mpd != null:  # the F-15I's NAV master mode button: out of INST too
				cockpit.master_button(0)
		99:
			weapons.master_key()
		107:
			radio.contact_tower()  # Contact tower (Ctrl+T, FUN_0054fb40)
		108:
			radio.wingman_command(p1)  # Wingman commands (Alt+P/B/E/W/T/C, FUN_0043f8d0)
		110:
			_cheat(p1)
		101, 102:
			var i: int = cockpit.current_waypoint + (1 if int(cmd[0]) == 101 else -1)
			if autopilot != null:
				autopilot.set_waypoint(i)
			else:
				cockpit.current_waypoint = posmod(i, maxi(cockpit.waypoints.size(), 1))
		136:
			screenshot()  # SysRQ (command 0x88, FUN_004dc8d0)
		119:
			_time_compress()
		120:
			_set_time_factor(1)  # Normal time (event 0x78): clock vfunc +4
		135:
			# Mute sound toggle (0x4e3442): flips the Sound page's MUTE (shared/audio/sound_buses.gd).
			SoundBuses.toggle_mute()
		123:
			# Change HUD color (event 0x7b): next of the 11 table colours. Modern IAF (Settings.hud_daylight): the next
			# eighth of the HUD's brightness, from the brightest to the dimmest; ours, the 3D cockpit's SYM wheel
			# (cockpit3d_controls.gd): p1 thousandths up or down. Kept in the settings file, as a knob stays turned.
			if Settings.hud_daylight():
				var b := Settings.hud_brightness
				b = (
					(fposmod(roundf(b * 8.0), 8.0) + 1.0) / 8.0
					if p1 == 0
					else clampf(b + p1 / 1000.0, Hud.MIN_LEVEL, 1.0)
				)
				if b != Settings.hud_brightness:
					Settings.hud_brightness = b
					Settings.save()
			else:
				cockpit.hud_colour_index = (cockpit.hud_colour_index + 1) % 11
		134:
			_quit_key()
		200:
			# Modern IAF's "start engine" (its own keys.json; no original record sends it): the 6-DoF's start sequence
			# (modern-iaf/docs/training.md §7). The original model ignores it.
			if flight != null:
				flight.start_engine()
		202:
			# Modern IAF's "master arm" (its own keys.json; no original record sends it): safe <-> armed
			# (player_weapons.gd master_arm, modern-iaf/docs/weapons.md §3; from SIMULATE: armed).
			if weapons != null:
				weapons.master_arm = not weapons.master_arm
				_cockpit_note("Master arm" if weapons.master_arm else "Master safe")
		210, 211, 212, 213, 214, 215:
			# Modern IAF's start-up checklist steps (its own keys.json; modern-iaf/docs/training.md §7.1): the flight add-on
			# passes them to the flight model and ticks its card.
			if addon != null and addon.has_method("start_step"):
				addon.start_step(int(cmd[0]) - 210, int(cmd[1]))  # p1: 1 on, -1 off, 0 the other way
		205:
			# Ours, Hide pilot's body (Modern IAF's keys.json, records 192 / 193; modern-iaf/docs/cockpit.md §5.3): p1 1
			# hidden while held (the release shows it), 2 hidden or shown for the flight.
			if cockpit_3d != null:
				if p1 == 2:
					cockpit_3d.body_off = not cockpit_3d.body_off
				else:
					cockpit_3d.body_held = true
		204:
			# Ours, the 3D cockpit's lean (Modern IAF's keys.json, Shift + arrows / Page Up / Page Down): p1 the axis
			# (0 right, 1 up, 2 aft), p2 the way (views.gd lean_key); the release brings the head back (_release_command).
			views.lean_key(p1, int(cmd[2]))
		207:
			# Ours, the full MFD view (Shift + , / .): p1 the display, 0 left, 1 right (mfd_view_key).
			mfd_view_key(p1)
		221, 222, 223, 224, 225, 226, 227:
			# Ours, the real F-16 FCR's keys (Modern IAF's keys.json; docs/radar.md §9.4): 221 the TMS (p1 0 up, 1 down,
			# 2 right, 3 left), 222 OSB 2's submode, 223 / 224 the azimuth scan / bars, 225 the antenna elevation (p2 the
			# way while held; its release stops it, _release_command), 226 OVRD, 227 EXP (the pinky switch). The FCR goes
			# on an MFD first if none shows it, as for the 1998 radar keys.
			# Ours, the modern MFDs: TMS acts on the sensor of interest: the TGP's track modes, the HSD's steerpoint
			# pick (TMS up); with the FCR or the HUD the SOI the radar's as before.
			var soi: String = cockpit.soi_format() if Settings.modern_mfds() and int(cmd[0]) == 221 else ""
			if soi in ["TGP", "WPN"] and weapons != null:
				weapons.tgp_tms(p1)
			elif soi == "" and int(cmd[0]) == 221 and weapons != null and weapons.dtos_tms(p1):
				pass  # ours: DTOS's TMS up / down with the HUD the SOI (modern-iaf/docs/weapons.md §9)
			elif soi == "HSD":
				var i: int = cockpit.mfds[cockpit.soi].real_fmt.hsd_pick() if p1 == 0 else -1
				if i >= 0:
					if autopilot != null:
						autopilot.set_waypoint(i)
					else:
						cockpit.current_waypoint = i
			elif (
				int(cmd[0]) == 221
				and p1 == 3
				and weapons != null
				and weapons.ews != null
				and weapons.ews.aiff
				and int(weapons.radar.mode) in [2, 4, 5]
			):
				weapons.ews.interrogate(false)  # TMS left in CRM / STT: the AIFF's SCAN (ews.gd)
			elif weapons != null and not weapons.radar.real.is_empty():
				cockpit.radar_mfd()
				var ev: int = [
					weapons.RADAR_TMS,
					weapons.RADAR_SUBMODE,
					weapons.RADAR_AZIMUTH,
					weapons.RADAR_BARS,
					weapons.RADAR_ELEVATION,
					weapons.RADAR_OVRD,
					0x30
				][int(cmd[0]) - 221]
				weapons.radar_event(ev, p1 if int(cmd[0]) == 221 else float(cmd[2]))
		228:
			# Ours, the real F-16 FCR's GM format OSBs on keys (Modern IAF's keys.json; docs/radar.md §9.7): p1 the OSB,
			# 7 FZ, 8 SP, 9 CZ, 10 STP / TGT. The FCR goes on an MFD first, as for the other radar keys.
			if weapons != null and not weapons.radar.real.is_empty():
				cockpit.radar_mfd()
				weapons.radar_event(weapons.RADAR_AG_OSB, p1)
		250:
			# Ours, Modern IAF's F-16 ICP (its keys.json Alt + digits and the rest, the 3D cockpit's ICP buttons): p1 the
			# key (IafUfc.press's numbers; modern-iaf/docs/ufc.md).
			# The F-15I's UFC takes the same numbers (IafUfc.f15_press; docs/f15i.md §4.5).
			# The F-15I's ENTR also stores the combat jettison program being entered on the ARMT format.
			if p1 == 10 and cockpit.mpd != null:
				cockpit.mpd.jett_enter()
			if cockpit.ufc != null:
				# The F-15I's TOD taken from the net: its tones in the headset (TO 1F-15E-1 p. 1-121).
				if cockpit.ufc_press(p1) == "tod" and radio != null:
					radio.play_wav("tod.ogg")
				sounds.play("SFX_BUTTON")
		251:
			# Ours, the throttle's DGFT / MSL OVRD switch (V / Shift + V): p1 1 DGFT, 2 MSL OVRD; the same again centres it
			# (player_weapons.gd override_key).
			if weapons != null and weapons.modern_f16:
				var at: int = weapons.override_key(p1)
				_cockpit_note(["Dogfight / missile override off", "Dogfight", "Missile override"][at])
			elif weapons != null and cockpit.mpd != null and p1 in [1, 2]:
				# the F-15I: V / Shift + V the weapon mode select switch's SRM / MRM (player_weapons.gd weapon_mode)
				_f15_weapon_mode(2 - p1)
		252:
			# Ours, the F-16's HUD control panel (the 3D cockpit's switches, Alt + D DED DATA, Alt + R DEPR RET): p1 the
			# switch (cockpit.gd HUD_PANEL), p2 its position, -1 the next one round. The ICP's DRIFT C/O switch (Shift + J
			# DRIFT C/O and NORM, Ctrl + R WARN RESET): -1 flips NORM and DRIFT C/O; 0, WARN RESET, puts the HUD's FUEL
			# cue out (IafRealHud.warn_reset) and the repeating "Altitude" call (flight_sounds.gd), and leaves the switch
			# at NORM (modern-iaf/docs/cockpit.md §5.8).
			if cockpit.ufc != null and cockpit.mpd == null and p1 >= 0 and p1 < cockpit.HUD_PANEL.size():
				var k: String = cockpit.HUD_PANEL[p1]
				var to := int(cmd[2])
				if k == "drift":
					if to == 0:
						cockpit.hud.real_warn_reset()
					if to == 0 and sounds != null:
						sounds.warn_reset()
					cockpit.hud_panel.drift = (3 - int(cockpit.hud_panel.drift)) if to < 0 else clampi(to, 1, 2)
				else:
					cockpit.hud_panel[k] = (int(cockpit.hud_panel[k]) + 1) % 3 if to < 0 else clampi(to, 0, 2)
		253:
			# Ours, the EHSI's M button (Alt + N, the 3D cockpit's button): NAV / TCN.
			if cockpit.ufc != null and cockpit.mpd == null:
				cockpit.ehsi_tcn = not cockpit.ehsi_tcn
		254:
			# Ours, the backup UHF panel's channel knob (Alt + U): one channel on, the UHF on BACKUP. The F-15I's: its
			# UFC's UHF 2 channel knob, p1 -1 down (Shift + Alt + U), else up (docs/f15i.md §4.5).
			if cockpit.ufc != null and cockpit.mpd == null:
				cockpit.ufc.backup_channel()
			elif cockpit.ufc != null:
				cockpit.ufc_press(49 if p1 < 0 else 48)
				sounds.play("SFX_BUTTON")
		306:
			# Ours, the F-15I's microphone switch (records 280 / 281, a key or a joystick button): p1 0 forward, UHF 1
			# transmits, 1 aft, UHF 2; the radio menu opens (sim_flight.gd takes the keys the same way).
			if radio != null and radio.radios() != null:
				radio.radios().comm_switch(p1)
				if addon != null and addon.has_method("set_open"):
					addon.set_open(true)
		307:
			# Ours, the F-15I's voice warning silence pushbutton (Ctrl + Alt + Q; TO 1F-15E-1 p. 1-116): the voice
			# warnings and tones silenced for a minute (flight_sounds.gd vms_inhibit, cockpit.gd radios_frame); the voice
			# speaking now stops (flight_sounds.gd vw_silence, iaf_flight::ows).
			if sounds != null:
				sounds.vw_silence = true
			if radio != null and radio.radios() != null:
				cockpit.ufc.silence(float(cockpit.state.get("tod", 0.0)))
		255:
			# Ours, the IFF IDENT button (Alt + K): the transponder's IDENT for 18 s (modern-iaf/docs/ews.md §8).
			if cockpit.ufc != null and weapons != null and (weapons.ews != null or cockpit.pcd != null):
				cockpit.ufc.ident(float(cockpit.state.get("tod", 0.0)))
				_cockpit_note("IFF IDENT")
		240:
			# Ours, the modern MFDs' DMS (Modern IAF's keys.json): p1 0 up, 1 down, 2 left, 3 right (cockpit.gd dms); the
			# F-35I's moves the sensor of interest between the helmet and the panoramic display's portals (pcd.gd dms).
			# p1 4, the F-15I's castle press, acts on its frame only.
			if not Settings.modern_mfds() or (p1 == 4 and cockpit.mpd == null):
				pass
			elif cockpit.pcd != null:
				cockpit.pcd.dms(p1)
			else:
				cockpit.dms(p1)
		305:
			# p1 14 / 15: the gun trigger's first detent pulled / let go, the HUD's recording (TO 1F-15E-1 p. 1-133).
			if p1 in [14, 15] and cockpit.mpd != null:
				cockpit.mpd.vtrs_trigger(p1 == 14)
				return true
			# Ours, the F-15I's HOTAS switches with no other key (Modern IAF's keys.json, docs/f15i.md §4.3): p1 0 / 1 / 2
			# the weapon mode select switch's MRM / SRM / GUN.
			if weapons != null and cockpit.mpd != null and p1 in [0, 1, 2]:
				_f15_weapon_mode(p1)
			# p1 3 the auto acquisition switch forward (TO 1F-15E-1 fig. 1-13): TWS's HDR, RWS's RAM, ACM's SS / BST.
			elif p1 == 3 and weapons != null and not weapons.radar.real.is_empty():
				cockpit.radar_mfd()
				weapons.radar_event(weapons.RADAR_TMS, 4)
			# p1 4 the COOLIE switch inboard: the NCTR and the EWWS on or off (TO fig. 1-17 sheet 1).
			# The F-15C Baz's photos show no NCTR or EWWS enable switch, so it has neither (f15baz.md §11.6).
			elif p1 == 4 and weapons != null and cockpit.f15e():
				_cockpit_note(weapons.ewws_nctr_activate())
			# The HUD control panel (TO fig. 1-21): p1 5 its INST master mode button; 6 the SYM switch, 7 VID CONT and 8
			# VID BRT to their next step (p2 over 0: to step p2 - 1, the 3D cockpit's knobs), 9 the test button held, 10 let go
			# (IafMpd hud_press, hud_knob). Its NAV button is the N key, A/A and A/G the ']' and '[' keys.
			elif p1 == 5 and weapons != null and cockpit.mpd != null:
				weapons.nav_key(0)
				cockpit.master_button(3)
			elif p1 in [7, 8] and int(cmd[2]) > 0 and cockpit.mpd != null:
				cockpit.mpd.hud_knob(p1 - 6, int(cmd[2]) - 1)
			elif p1 >= 6 and p1 <= 10 and cockpit.mpd != null:
				cockpit.mpd.hud_press(p1 - 6)
			# The SELECT JETT knob (TO figs. 1-55 to 1-57): p1 11 / 12 turned clockwise / back, 13 its JETT button.
			elif p1 in [11, 12] and cockpit.mpd != null:
				cockpit.mpd.jett_turn(1 if p1 == 11 else -1)
			elif p1 == 13 and weapons != null and cockpit.mpd != null:
				weapons.jett_button()
		300:
			# Ours, the F-35I's panoramic display keys (Modern IAF's keys.json; pcd.gd key): p1 0 MENU, 1 / 2 its cursor,
			# 3 select, 4 the next window, 5 widen, 6 enlarge, 7 SWAP, 8 the next preset.
			if Settings.modern_mfds() and cockpit.pcd != null:
				cockpit.pcd.key(p1)
		301:
			# Ours, the F-35I's SMS DOORS (Modern IAF's keys.json, the SMS's DOORS): the bay doors held open or shut.
			if weapons != null and cockpit.pcd != null and Settings.modern_mfds():
				weapons.mfd_event(cockpit.pcd.DOORS_EVENT)
				_cockpit_note("Bay doors open" if weapons.bay_doors_manual else "Bay doors closed")
		302:
			# Ours, the F-35I's FLC on the throttle (Modern IAF's keys.json; pcd.gd flc): p1 0 / 1 turned on / back, 2
			# pushed; 3 the helmet's picture (_helmet_video_step); 4 the throttle's Lights Master (cockpit3d.gd).
			if p1 == 4:
				if cockpit_3d != null:
					cockpit_3d.lights_master()
			elif Settings.modern_mfds() and cockpit.pcd != null:
				if p1 == 3:
					_helmet_video_step()
				elif not cockpit.pcd.flc(p1):
					_cockpit_note("FLC: no layers on this format")
		303:
			# Ours, Modern IAF's F-16s: the night-vision goggles flipped down / up (Shift + N; _goggles_key).
			_goggles_key()
		304:
			# Ours, Modern IAF's training fight (Shift + F4; shared/ai/aggressor.gd, docs/ai.md §26): the player's "knock
			# it off" ends the engagement, the next set-up follows.
			var agg = get_node_or_null("Aggressor")
			if agg != null:
				agg.knock_it_off()
		296:
			# Ours, Modern IAF's jets: the air refuelling door (keys.json record 259; the F-16's AIR REFUEL switch, the
			# F-35I's door on the PCD's fuel portal; modern-iaf/docs/research/air-refuelling.md §8.2): p1 1 open, -1
			# close, 0 the other way.
			if receptacle() != Vector3.INF:
				refuel_door = p1 > 0 or (p1 == 0 and not refuel_door)
				if flight != null and flight.switch("emer_ar") == 1:
					refuel_door = true  # blown open for good (the F-15I, TO 1F-15E-1 p. 1-18)
				if flight != null and not refuel_door and flight.switch("ar_oride") == 1:
					flight.set_switch("ar_oride", 0)  # the slipway switch is at CLOSE
				ArDoor.set_open(aircraft, Settings.airframe(player.get("type", 0)), refuel_door)
				_cockpit_note("Air refuel door " + ("open" if refuel_door else "closed"))
		297:
			# Ours, Modern IAF's jets: the stick's A/R disconnect (the F-16's NWS A/R DISC MSL STEP button; record 260):
			# the tanker's boom unlatched at its next frame (shared/ai/tanker.gd).
			ar_disconnect = true
		241:
			# Ours, the modern MFDs' LASER ARM switch (key Shift + L, the 3D cockpit's switch): the laser fires only
			# armed; disarming stops it (player_weapons.gd laser_arm).
			if weapons != null and weapons.modern_f16:
				weapons.laser_arm = not weapons.laser_arm
				if not weapons.laser_arm:
					weapons.laser_fire = false
					weapons.eo.laser = false
				_cockpit_note("Laser armed" if weapons.laser_arm else "Laser safe")
		242:
			# Ours, Modern IAF's F-16s: the navigation pod's TFR switches (nav_pod.gd; modern-iaf/docs/weapons.md §7.4):
			# p1 0 ADV MODE, 1 MANUAL TF FLYUP (the paddle is command 293's).
			var nav = weapons.nav if weapons != null else null
			if nav == null or not nav.tfr():
				return true
			match p1:
				0:
					nav.adv_key()
					var sw_name := "TF COUPLE" if nav.built_in else "ADV MODE"  # the Ra'am's switch (nav_pod.gd)
					_cockpit_note(sw_name + (" on" if nav.adv_on() else " off"))
				1:
					nav.man_flyup = not nav.man_flyup
					_cockpit_note("Manual TF fly-up " + ("enabled" if nav.man_flyup else "disabled"))
		260, 261, 262, 263, 264, 265:
			# Ours, the modern F-16s' EW and identification keys (Modern IAF's keys.json; modern-iaf/docs/ews.md): 260
			# the AIFF (p1 0 SCAN, 1 LOS); 261 the CMS (p1 0 forward, 1 aft, 2 right; 3 / 4 the F-15I's
			# manual program 1 / 2); 262 the CMDS MODE knob, the next
			# position; 263 the CMDS's next manual program; 264 the threat warning prime panel (p1 0 HANDOFF, 1 MODE PRI /
			# OPEN, 2 UNKNOWN, 3 TGT SEP while held, 4 SYS TEST); 265 the DL switch.
			if weapons == null or weapons.ews == null:
				return true
			var e: RefCounted = weapons.ews
			match int(cmd[0]):
				260:
					e.interrogate(p1 == 1)
				261:
					if p1 >= 3 and cockpit.mpd == null:
						return true  # the F-15I's pinky and trim press
					if p1 != 1:
						_log_countermeasure("consent" if p1 == 2 else "program")
					e.cms(p1)
				262:
					e.cmds_mode()
					_cockpit_note("CMDS " + String(e.cmds_state().mode_name))
				263:
					e.cmds_next_program()
					_cockpit_note("CMDS program %d" % int(e.cmds_state().program))
				264:
					e.twd_button(p1, true)
				265:
					e.link_power(not e.link_on())
					_cockpit_note("Data link on" if e.link_on() else "Data link off")
		270:
			# Ours, Modern IAF: the fuel and brake switches (keys Shift + G, Ctrl + F, Shift + E / U; the 3D cockpit's switches;
			# modern-iaf/docs/cockpit.md §5.7): p1 0 PARKING BRAKE, 1 MASTER FUEL, 2 ENG FEED, 3 FUEL QTY SEL (the flight
			# model's, IafFlight.set_switch); p2 the position, -1 the next one round.
			var to := int(cmd[2])
			if not _own_keys_in_table:  # the 1998 game's 3D F-16 cockpit: its switches move only
				return true
			if p1 >= 0 and p1 < 4 and flight != null:
				var sw: String = ["parking_brake", "master_fuel", "eng_feed", "fuel_qty_sel"][p1]  # FUEL_SWITCHES
				if not flight.set_switch(sw, to):
					pass
				elif p1 == 3 and flight.switch("fuel_qty15") >= 0:  # the F-15I's selector
					_cockpit_note("Fuel quantity " + JET_SWITCHES[17][2][flight.switch("fuel_qty15")])
				else:
					var shown: Array = [
						["off", "set"],
						["OFF", "MASTER"],
						["OFF", "NORM", "AFT", "FWD"],
						["TEST", "NORM", "RSVR", "INT WING", "EXT WING", "EXT CTR"],
					][p1]
					var label: String = ["Parking brake ", "Master fuel ", "Engine feed ", "Fuel quantity "][p1]
					_cockpit_note(label + shown[flight.switch(sw)])
		320:
			# Ours, the F-15I's engine and power switches (keys.json records 298-303, the 3D cockpit's switches; docs/f15i.md
			# §4.1): p1 the switch in TWIN_SWITCHES (the flight model's, IafFlight.set_switch), p2 its position, -1 the next
			# one round.
			if flight != null and p1 >= 0 and p1 < TWIN_SWITCHES.size():
				var tw: Array = TWIN_SWITCHES[p1]
				if flight.set_switch(tw[0], int(cmd[2])):
					_cockpit_note("%s %s" % [tw[1], tw[2][clampi(flight.switch(tw[0]), 0, tw[2].size() - 1)]])
		327:
			# Ours, Modern IAF: MASTER CAUTION held (keys.json record 319, Ctrl + Alt + A; p1 1 pressed, 0 let go): the
			# lamp out until the next caution, as the 3D cockpit's push-light; the F-15I's castle switch moves the MPD
			# cautions while it is held (IafMpd, docs/f15i.md §4.2).
			if cockpit.mpd != null:
				cockpit.mpd.set_mc_held(p1 == 1)
			if p1 == 1:
				cockpit.indicators[0] = false
				if cockpit_3d != null:
					cockpit_3d.acknowledge()
		326:
			# Ours, Modern IAF: a jet system's switch, on a jet that has it (keys.json 306-318, 320-322; the
			# 3D cockpit's switches, cockpit3d_controls.gd): p1 its index in JET_SWITCHES, p2 its position (-1 the next one
			# round); the bingo (p1 2) steps Settings.bingo_lbs by p2 × 100 lb.
			if flight != null and p1 >= 0 and p1 < JET_SWITCHES.size() and flight.switch(JET_SWITCHES[p1][0]) >= 0:
				var e: Array = JET_SWITCHES[p1]
				var to := int(cmd[2])
				if e[0] == "bingo":
					Settings.bingo_lbs = clampi(Settings.bingo_lbs + 100 * to, 0, 12700)
					to = int(Settings.bingo_lbs / 100.0)
					_cockpit_note("Bingo %d lb" % Settings.bingo_lbs)
				if e[0] == "anti_g_test" and to > 0 and flight.set_switch(e[0], to):
					if flight.f15_systems().get("bleed", false):
						_cockpit_note("The anti-g suit inflates")
				elif flight.set_switch(e[0], to) and not e[2].is_empty() and e[0] != "bingo":
					var words: Array = e[2]
					if words[0] == "air_source":
						words = Settings.airframe(player.type).ecs.air_source.map(func(a): return a.name)
					_cockpit_note(e[1] + words[clampi(flight.switch(e[0]), 0, words.size() - 1)])
				if e[0] == "emer_ar" and flight.switch("emer_ar") == 1 and not refuel_door:
					_press([296, 1, 0])
		271:
			# Ours, Modern IAF's F-16s: the display knobs (keys Ctrl + H, Shift + 7 / 8 / 9 / 0, Shift + F10 / F12; the
			# 3D cockpit's own CONT wheel and CON / GAIN rockers set them directly): p1 cockpit3d.gd DISPLAY_KNOBS'
			# index (0 the ICP's CONT, 1 / 2 the left / right MFD's CON, 3 / 4 their GAIN, 5 / 6 their SYM), p2 1 / -1
			# a step up / down, 0 a step down, from the bottom round to the top (modern-iaf/docs/cockpit.md §5.8).
			if _own_keys_in_table and cockpit_3d != null:
				cockpit_3d.step_knob(p1, int(cmd[2]))
		280:
			# Ours, Modern IAF's jets: the SRM seeker head (keys.json records 224 Shift + M, 225 Ctrl + S; the F-16 SMS's
			# OSB 2; modern-iaf/docs/weapons.md §8.1): p1 0 the uncage button, 1 SPOT / SCAN.
			# The F-15I's button is the nose gear steering / weapons button: on the ground its steering's manoeuvring
			# range (TO 1F-15E-1 p. 1-21).
			if p1 == 0 and flight != null and flight.switch("nws_high") >= 0 and flight.state().on_ground:
				_press([326, 12, -1])
			elif weapons != null:
				var said: String = weapons.seeker_key(p1)
				if said != "" and p1 == 1:
					_cockpit_note(said)  # SPOT / SCAN: the SMS's OSB 2
				elif said != "":
					_cockpit_note(said)  # UNCAGE / CAGE: the HUD's diamond grows only with a track
		272:
			in_cockpit = not in_cockpit  # ours, Modern IAF's Ctrl + F2 (keys.json record 220; _own_key in the 1998 game)
		273:
			# Ours, Modern IAF's Ctrl + F12 (keys.json record 221; _own_key in the 1998 game): the flight-info line.
			Settings.show_info = not Settings.show_info
			Settings.save()
		219:
			# Ours, Modern IAF: one F-16 power switch (the 3D cockpit's AVIONIC POWER and SNSR PWR switches; no key sends
			# it): p2 its index in sim_flight.gd SYSTEMS, p1 as 210-215's (modern-iaf/docs/cockpit.md §5.2).
			if addon != null and addon.has_method("system_switch"):
				addon.system_switch(int(cmd[2]), int(cmd[1]))
		218:
			# Modern IAF's Throttle OFF (its own keys.json record 121; modern-iaf/docs/training.md §7.2): the fuel cut, the
			# engine winds down. The flight add-on passes it to the flight model and records it.
			if addon != null and addon.has_method("throttle_off"):
				addon.throttle_off()
		217:
			# Ours, Modern IAF: the HUD's DAY / AUTO BRT / NIGHT switch (cockpit3d_controls.gd; record 269 steps it):
			# p1 0 the next position down, NIGHT back to DAY (a click); p1 > 0 one up toward DAY, < 0 one down toward
			# NIGHT (the wheel). Kept in the settings file as a switch stays thrown.
			var m := (
				(Settings.hud_brt_switch + 1) % 3
				if p1 == 0
				else clampi(Settings.hud_brt_switch - signi(p1), Settings.HUD_DAY, Settings.HUD_NIGHT)
			)
			if m != Settings.hud_brt_switch:
				Settings.hud_brt_switch = m
				Settings.save()
		216:
			# Ours, Modern IAF: the 3D cockpit's displays' brightness (the F-35I's MFD BRT knob, cockpit3d_controls.gd;
			# no key sends it): p1 thousandths up or down, kept in the settings file as the HUD's (123).
			var m := clampf(Settings.mfd_brightness + p1 / 1000.0, 0.1, 1.0)
			if m != Settings.mfd_brightness:
				Settings.mfd_brightness = m
				Settings.save()
		_:
			return false
	return true


## The cheats (command 0x6e -> FUN_004d19d0 -> FUN_00450780 on the player controller, docs/controls.md §4): only
## while the player flies the jet. Ctrl+W (26) re-reads Weapons.ibx, which changes nothing with the shipped file;
## Shift+T (25) calls an empty function.
func _cheat(p1: int) -> void:
	if fatal_hit or ejected:
		return
	match p1:
		4:
			# Shift+R: the stores reload, behind its key combination (player_weapons.gd cheat_reload).
			if weapons != null and weapons.cheat_reload():
				_cockpit_note("Cheat: Reload Weapons")
		12:
			_cheat_refuel()
		27:
			# Shift+S: ctl+0x970, firing with the gear handle down ([DamageLocalization] SafetyOff / SafetyOn defaults).
			if weapons != null:
				weapons.safety_off = not weapons.safety_off
				_cockpit_note("Safety Off" if weapons.safety_off else "Safety On")
		28:
			# Shift+D: DAT_0062f064, the console on / off; each message goes through the console, so "off" shows first.
			if text_messages:
				_cockpit_note("Cheat: Text messages off")
				text_messages = false
			else:
				text_messages = true
				_cockpit_note("Cheat: Text messages on")


## Shift+F "Cheat: Refuel internal tank" (FUN_0044e250): only while the release permission fails (FUN_0045ee10 = 0:
## a negative load factor or more than 90° of roll, as coded). Below the internal capacity, the fuel and its maximum
## become that capacity (motion 0x18). The message shows even when the tank is already full.
func _cheat_refuel() -> void:
	if flight == null:
		return
	var st: Dictionary = flight.state()
	if ClassDB.class_call_static("IafRelease", "release_allowed", float(st.g), float(st.roll)):
		return
	if float(st.fuel_lbs) < float(st.internal_fuel_kg) * 2.2046:
		flight.set_fuel(float(st.internal_fuel_kg))
	_cockpit_note("Cheat: Refuel internal tank")


## Ctrl+Q: "Are you sure you want to quit the mission?" with DEBRIEF / CONTINUE / EXIT; outside a mission: the menus.
## Modern IAF has none of the original's box labels (its `msgs()` is empty): its pause menu opens, which ends the
## flight.
func _quit_key() -> void:
	if runtime != null and Settings.msgs().is_empty():
		if fe_overlay == null and _msgbox == null:
			if paused:
				_pause_key()
			_esc_key()
	elif runtime != null:
		_on_mission_box(8, ["deb", "fly", "exit"])  # FUN_004e2fa0: msg 8, type 0x20000
	else:
		get_tree().change_scene_to_file(Settings.front_end_scene())


# --- views (docs/views.md §4) ----------------------------------------------------------------------


## Event 0x1c "set view" (FUN_004cd630 @4cdb..): only while the player flies the jet (control mode 3) and
## no snap key is held. A view whose object is missing (no radar target, threat, wingman, weapon) does
## nothing. DAT_00833704 = the id (not for padlock).
func _view_command(id: int) -> void:
	if fatal_hit or ejected or views.snap != null:
		return
	if weapons != null:
		weapons.full_screen = false  # any view key ends the full-screen weapon MFD (FUN_00450440)
	var is_new: bool = views.last_id != id
	match id:
		1:
			# F1: cockpit ↔ HUD only; from an external view the last of the two (DAT_0083370c).
			if views.type == Views.COCKPIT or (not views.type in [Views.COCKPIT, Views.HUD_ONLY] and views.hud_pref):
				views.set_cockpit(Views.HUD_ONLY)
				views.hud_pref = true
			else:
				views.set_cockpit(Views.COCKPIT)
				views.hud_pref = false
		6, Views.FLYBY:
			views.set_orbit(rig, CHASE_OFFS, 1.0, id, true)
		9:
			var t := radar_target()
			if t != null:
				_follow_radar_target(t)
		0x16:
			var t := radar_target()
			if t != null:
				padlock_target = t
			if is_instance_valid(padlock_target):
				views.set_padlock(padlock_target)
		0x17, 0x18:
			# F5 the threat (the RWR's nearest emitter, FUN_00451f70), F6 the wingman (FUN_005bcb90 / 5bcc20).
			# A new key: the two-object view; again: padlock it; again: back.
			var o: Node3D = threat() if id == 0x17 else wingman()
			if o != null:
				if is_new or views.type == Views.PADLOCK:
					views.set_two(rig, o)
				else:
					views.set_padlock(o)
					if id == 0x17:
						padlock_target = o
		0x19, 0x1a:
			var t := radar_target()
			if t != null:
				if id == 0x19:
					views.set_two(rig, t)
				else:
					views.set_two(t, rig)
		0x1b:
			# F11: the last released weapon still flying (not chaff / flares / gun rounds): fly-by
			# {300, 700, 300, 10°, ·, 10°}, scale 6, random.
			var w := last_weapon()
			if w != null:
				views.set_orbit(w, [300.0, 700.0, 300.0, 0.1745329, 0.0, 0.1745329], 6.0, Views.FLYBY, true)
	if id != 0x16:
		views.last_id = id


## FUN_00580f50: the radar-target view: an aircraft {300, 700, 300, 10°, ·, 2°} scale 1, anything else
## {500, 900, 500, 30°, ·, 120°} scale 3; the swoop without randomness; type 9.
func _follow_radar_target(t: Node3D) -> void:
	var ent := _entity_of_node(t)
	if t == rig or ent.get("airborne_class", false) or ent.has("pilot"):
		views.set_orbit(t, CHASE_OFFS, 1.0, Views.FLYBY, false)
	else:
		views.set_orbit(t, [500.0, 900.0, 500.0, 0.5235988, 0.0, 2.0943951], 3.0, Views.FLYBY, false)


## The FlyTSD's Visit (FUN_005046b0 → FUN_004d3450): the camera follows unit `key` (enemy too) in the radar-target
## view (FUN_00580f50, type 9). The player keeps flying the own jet; the view keys and Esc (the FlyTSD) end it.
func visit_unit(key: String) -> void:
	var ent: Dictionary = runtime.entities.get(key, {}) if runtime != null else {}
	if ent.is_empty():
		return
	var n = rig if ent.player else ent.get("node")
	if n is Node3D and is_instance_valid(n):
		_follow_radar_target(n)


## The FlyTSD's Fly (FUN_005045b0 → FUN_004d31f0 → FUN_004d3250) with the selected flight's current leader, unit
## `key`: a brain-controlled jet (control 1) becomes the player's (FUN_004a8e70(3)) and the player's old jet, while
## alive and not the same, goes to its brain (FUN_004a8e70(1)); then the cockpit view on the player's jet
## (FUN_0057f2a0(…, 1, player)). With the own jet down (falling, destroyed or ejected: state 3 / 4 / 5 or control 0)
## the old jet is not kept: it stays as it is (_leave_downed).
func fly_unit(key: String) -> void:
	var target: Dictionary = runtime.entities.get(key, {}) if runtime != null else {}
	if target.is_empty() or int(target.state) in [4, 5] or int(target.control) == 0:
		return
	var old: Dictionary = runtime.player_entity()
	if int(target.control) == 1 and target.get("pilot") != null and ai != null:
		var keep_old: bool = (
			not old.is_empty() and old != target and not int(old.state) in [4, 5] and not int(old.control) in [0, 1]
		)
		if not keep_old and not old.is_empty() and old != target:
			_leave_downed(old)
		_take_over(target, old if keep_old else {})
	views.set_cockpit(Views.COCKPIT)


## Fly with the own jet down (FUN_004d3250 gives no brain to an old jet in state 3 / 4 / 5 or control 0): the old jet
## stays as it is. A falling one keeps its destruction motion, with its model and smoke; an ejected one flies on empty
## with its own flight model until it crashes (_derelict); a destroyed one is gone. The player's state starts over
## with the new jet. Rule 1 already ran at the death or the ejection, so the flight still ends 5 s after it
## (docs/mission-runtime.md §5.1); a jet still falling has not run it yet, and at its final status it is no longer
## the player's.
func _leave_downed(old: Dictionary) -> void:
	old.player = false
	runtime.unit_serial += 1  # the weapons' unit list changes (player_weapons.gd _units)
	effects.set_smoke(rig, false)
	if aircraft != null and int(old.state) < 4 and not jet_gone:
		var t := aircraft.global_transform
		rig.remove_child(aircraft)
		add_child(aircraft)
		aircraft.global_transform = t
		old.node = aircraft
		old["airborne_class"] = true
		if old.get("smoke", false):
			effects.set_smoke(aircraft, true)
		if int(old.state) < 3:
			_derelict = {"ent": old, "flight": flight}
		aircraft = null
	for seat in _seats:
		seat.node.queue_free()
	_seats.clear()
	if ejected and not eject_short and not _eject_radio_done:
		_eject_radio_done = true
		get_tree().create_timer(maxf(EJECT_RADIO - (_sim_time - _eject_t0), 0.0), false).timeout.connect(
			func(): radio.ejected(old)
		)  # EjectReport for the old jet (docs/radio.md §4)
	fatal_hit = false
	ejected = false
	eject_short = false
	crashed = false
	jet_gone = false
	fm_stopped = false
	# The next ejection is the new jet's own: its seats, chute view and EjectReport (the old parachuters fly on).
	_seats_thrown.clear()
	_chute_view_done = false
	_eject_radio_done = false
	_chute = null
	_eject_ticks = 0.0
	_eject_count = 0
	_eject_last = 0.0


## The ejected old jet after Fly (FUN_005485a0: engine off, stick fixed): its flight model flies it on until it crashes
## (level 5) or a hit takes it over.
func _derelict_update(delta: float) -> void:
	var ent: Dictionary = _derelict.ent
	var f = _derelict.flight
	if int(ent.state) >= 3 or ent.node == null:
		_derelict = {}
		return
	feed_ground(f, ent.node.position)
	f.step(delta)
	var st: Dictionary = f.state()
	ent.node.position = st.position
	ent.node.basis = Basis(st.right, st.up, -st.forward).scaled(ent.node.scale)
	ent.world = scene_to_world(st.position)
	ent.alt = ent.world.z
	ent.heading = float(st.heading)
	ent.vel = Terrain.dir_to_world(st.velocity)
	runtime.moved(ent)
	if st.crashed:
		_derelict = {}
		runtime.set_damage_level(ent, DamageModel.EXPLODED)


## The swap: the target's flight model, stores and systems become the player's jet (the cockpit, sounds, model,
## weapons, route and autopilot of its type); the old jet keeps flying under its brain with the stores it had left.
func _take_over(target: Dictionary, old: Dictionary) -> void:
	var p = target.pilot
	var new_flight = p.flight
	var systems: Array = p.systems.duplicate()
	var airborne_start: bool = p.airborne_start
	var new_load: Array = ai.release(target)
	var old_flight = flight
	var old_plane: String = player.plane
	var old_scale := aircraft.scale.x if aircraft != null else 1.0
	var old_systems: Array = player_damage.flags.duplicate()
	var old_load: Array = weapons.loadout() if weapons != null else []
	# The new player (FUN_004a8e70(3)).
	target.player = true
	target.control = 3
	runtime.unit_serial += 1  # the weapons' unit list changes (player_weapons.gd _units)
	var files := MissionRuntime.mission_files(mission_id)
	var mission: Dictionary = files[0].data
	for e in files[int(target.file)].data.entities.items:
		if e is Dictionary and int(e.get("0x1e", -1)) == int(target.id):
			mission_entity = e
	mission_object = MissionRuntime.bdb_objects(mission_bdb).get(int(target.type), {})
	player_entity_id = int(target.id)
	var f: Dictionary = ai._formation_of(target)
	player_flight_number = int(f.get("kind", 0))
	_load_route(
		mission, player_entity_id, Settings.route_override if player_flight_number == Settings.player_flight else []
	)
	cockpit.waypoints = route
	cockpit.current_waypoint = clampi(new_flight.ap_waypoint_index(), 0, maxi(route.size() - 1, 0))
	# The old jet goes to its brain (FUN_004a8e70(1)); "not on the player's side" is now about the new jet.
	if not old.is_empty():
		old.player = false
		old.control = 1
		old_flight.set_better_physics(false)
		old_flight.set_no_stalls(false)
		old_flight.set_no_spins(false)
		old_flight.set_easy_landing(true)
		old_flight.set_invulnerable(false)
		old_flight.set_no_crashes(false)
		old_flight.set_unlimited_fuel(false)
		old_flight.ap_player_mode(0, 0)  # the player's autopilot loop ends; the brain sets the modes now
		old["tail"] = int(old.get("tail", 0))  # it keeps its tail number (the first jet: the livery's)
		ai.adopt(old, old_flight, old_plane, old_scale, old_systems, old_load, start_airborne)
	# The new jet's type: cockpit, sounds, systems, model and weapons. Its brain's autopilot mode ends (FM mode 0:
	# the flight model's AI rules no longer apply), its AI settings back to a player's.
	flight = new_flight
	_sixdof = flight.state().get("model", "") == "6dof"
	_pedal_key = null
	flight.ap_set_mode(0, runtime.now)
	flight.set_ai(false, 2)
	flight.set_ai_damage(true)
	var st: Dictionary = flight.state()
	_landings = int(st.get("landings", 0))  # the new jet's own landings are not new ones
	_hard_landings = int(st.get("hard_landings", 0))
	player = PlayerAircraft.profile(int(target.type_code))  # before the prefs: the gear limit is the new jet's
	_apply_player_prefs()
	start_airborne = airborne_start
	if cockpit.cockpit_dir != player.cockpit_dir:
		cockpit.load_cockpit(player.cockpit_dir)
	cockpit.hud_key = Settings.airframe(player.type).get("hud", "")
	cockpit.fit_ins(float(Settings.airframe(player.type).get("ins", {}).get("drift_nm_h", 0.0)))
	cockpit.fit_displays(Settings.airframe(player.type).get("displays", {}))
	cockpit.twin_engines = player.twin
	sounds.queue_free()
	sounds = FlightSounds.create(self, player.type)
	add_child(sounds)
	player_damage = PlayerDamage.new()
	player_damage.host = self
	player_damage.betty = FlightSounds.has_betty(player.type)
	player_damage.twin = player.twin
	for i in mini(systems.size(), player_damage.flags.size()):
		player_damage.flags[i] = systems[i]
	cockpit.damage_flags = player_damage.flags
	if cockpit_3d != null:
		cockpit_3d.release()
		cockpit_3d = null
	for n in [aircraft, own_bc]:
		if n != null:
			n.queue_free()
	aircraft = null
	own_bc = null
	_own_eye = null
	_spawn_player()
	_spawn_cockpit()
	if aircraft != null:
		_fit_model_to_flight()
	# The levers follow the new jet; the stick and throttle stay the player's (FUN_005a28c0: the input devices'
	# current values go to the new jet).
	gear_down = bool(st.gear_down)
	flaps = float(st.flaps)
	brakes = bool(st.brakes)
	gear_legs = [2, 2, 2] if gear_down else [0, 0, 0]
	flaps_state = 2 if flaps > 0.0 else 0
	drag_chute = 0
	speed_brake_sw = 0
	rig.position = st.position
	rig.basis = Basis(st.right, st.up, -st.forward)
	weapons.rearm(target, mission_object, mission_bdb, AircraftModel.load_descriptor(player.plane), new_load)
	# The panel lights are the new jet's controller's (FUN_004a8e70(3)): none of the old jet's fire, caution, RWR or
	# ECM lamps; the autopilot's comes back with it.
	cockpit.indicators.fill(false)
	_start_autopilot(airborne_start)
	padlock_target = null
	print("player: now %s (flight %d, type %d)" % [target.name, player_flight_number, player.type])


## Event 22: in the external views the Numpad snap keys turn the orbit (p2 8 / 2 pitch, 6 / 4 heading;
## p2 0 (F2), 1, 3, 7, 9 do nothing there); in the cockpit-like views p1 = the snap angle while held (slot 2),
## a release (p1 = −1) returns to the view underneath.
func _snap_command(p1: int, p2: int) -> void:
	if views.cockpit_like() or views.snap != null:
		if fatal_hit or ejected:
			return
		views.snap_key(p1, p2)
		return
	var cmd: int = {8: 26, 2: 27, 6: 23, 4: 24}.get(absi(p2), 0)
	if cmd != 0:
		views.pan(cmd, p2 > 0)


## The radar's locked target (FUN_004503b0: the A-A lock / TWS selection) as a scene node; null = none.
func radar_target() -> Node3D:
	if weapons == null or weapons.radar == null or runtime == null:
		return null
	var key := String(weapons.radar.locked().get("key", ""))
	var ent: Dictionary = runtime.entities.get(key, {})
	var n = ent.get("node")
	return n if n is Node3D and is_instance_valid(n) and n.visible else null


## F5's threat (@4cdffd: ctl+0x5b0 FUN_00451f70): the RWR's nearest listed emitter within 370.8 km, after a
## refresh, as a scene node; null = none.
func threat() -> Node3D:
	if weapons == null or runtime == null:
		return null
	var ent: Dictionary = runtime.entities.get(weapons.rwr.nearest(), {})
	var n = ent.get("node")
	return n if n is Node3D and is_instance_valid(n) and n.visible else null


## The player's wingman (FUN_005bcb90: the next member of the player's formation, FUN_005bcc20: else the
## leader), alive and not the player.
func wingman() -> Node3D:
	if ai == null or runtime == null:
		return null
	var me: Dictionary = runtime.player_entity()
	var f: Dictionary = ai._formation_of(me)
	if f.is_empty():
		return null
	var members: Array = f.members
	var i := members.find(me)
	for o in ([members[i + 1]] if i >= 0 and i + 1 < members.size() else []) + [members[0]]:
		if o != me and not int(o.get("state", 4)) in [4, 5] and o.get("node") is Node3D and is_instance_valid(o.node):
			return o.node
	return null


## FUN_00450a80: the last released weapon still in flight (our IR missiles, falling bombs and GPS bombs; chaff /
## flares / gun rounds / rockets are never it).
func last_weapon() -> Node3D:
	if weapons == null:
		return null
	var best: Node3D = null
	var t0 := -INF
	for m in weapons.missiles:
		var n = m.get_meta("node") if m.has_meta("node") else null
		if n is Node3D and is_instance_valid(n) and float(m.t0) >= t0:
			best = n
			t0 = float(m.t0)
	for b in weapons.bombs:
		if b.node is Node3D and is_instance_valid(b.node) and float(b.t0) >= t0:
			best = b.node
			t0 = float(b.t0)
	for b in weapons.gps_bombs:  # ours: the GPS bombs (docs/weapons.md §13.2) as falling bombs
		if b.node is Node3D and is_instance_valid(b.node) and float(b.t0) >= t0:
			best = b.node
			t0 = float(b.t0)
	return best


func _entity_of_node(n: Node3D) -> Dictionary:
	if runtime != null:
		for ent in runtime.entities.values():
			if ent.get("node") == n:
				return ent
	return {}


## Shift+F3 "Visual lock on target close" (event 0x67 → FUN_0045de60): only in the cockpit-like views; the
## object on screen nearest the screen centre (UNCERTAIN: centre vs boresight) inside the sphere of radius
## 4635 m (5 NM · 0.5) centred 4635 m ahead of the eye; padlocks it (not stored for F3).
func _visual_lock() -> void:
	if not views.cockpit_like() or runtime == null:
		return
	const R := 0.5 * 5.0 * 1854.0
	var eye := camera.global_position
	var centre := eye - camera.global_basis.z * R
	var screen := get_viewport().get_visible_rect().size / 2.0
	var best: Node3D = null
	var best_d := INF
	for ent in runtime.entities.values():
		var n = ent.get("node")
		if ent.player or not (n is Node3D) or not is_instance_valid(n) or not n.visible or int(ent.state) == 5:
			continue
		if n.global_position.distance_to(centre) > R or camera.is_position_behind(n.global_position):
			continue
		var sp := camera.unproject_position(n.global_position)
		if not get_viewport().get_visible_rect().has_point(sp):
			continue
		var d := sp.distance_squared_to(screen)
		if d < best_d:
			best_d = d
			best = n
	if best != null:
		views.set_padlock(best)


## I-mode's gather (FUN_0045c530): armed by the controller's 0.25 s timer (`0x82f3f8`, FUN_0044a180) while I-mode is on,
## run in the next frame through the camera that draws the world. The aircraft: classes 1, 2, 3, 0x1c not destroyed
## (FUN_00462810), drawn (entity+4 → +0xc, UNCERTAIN: taken as the node's visibility), not the player's own.
func _imode_update() -> void:
	var tick := int(_sim_time / 0.25)
	if tick == _imode_tick:
		return
	_imode_tick = tick
	var cam := get_viewport().get_camera_3d()
	if not imode or runtime == null or cam == null:
		return
	var me: Dictionary = runtime.player_entity()
	var list := []
	# The aircraft from the runtime's store (IafEntities): of class 1, 2, 3, 0x1c, not exploded, not the player's.
	for a in runtime.store.aircraft():
		var n = a.node
		if not (n is Node3D) or not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		list.append(
			{"pos": n.global_position, "radius": a.radius, "friend": not me.is_empty() and a.side == int(me.side)}
		)
	var b := cam.global_basis
	var view := {
		"eye": cam.global_position,
		"right": b.x,
		"up": b.y,
		"forward": -b.z,
		"focal": cockpit.focal_length() / cockpit.ui_scale()
	}
	cockpit.imode_entries = IafImode.scan(rig.global_position, list, view, int(cockpit.view_bottom()))


# --- pause, On-The-Fly menu, FlyTSD, time compression (docs/front-end.md §16, docs/views.md) --------


## The flight window's commands (FUN_004dc280); true when `id` is one of them. Single player only. While
## paused the key manager passes only Ctrl+P (FUN_004df500(-1), @4e0cd7); while the menu is open the sim
## clock is stopped, so the other commands are dropped (FUN_004cd3b0).
func window_key(id: int) -> bool:
	# A message box disables the key manager (FUN_004e3fd0: FUN_004df500(-1)); Ctrl+P is ignored with a box up.
	if _msgbox != null:
		return true
	if paused and id != 132:
		return true
	match id:
		122:
			_esc_key()
		132:
			_pause_key()
		133:
			_menu_key()
		_:
			return menu_open
	return true


## Ctrl+P (0x4dc41f): only with no message box and the menu closed. Pause (FUN_004dbf00): held keys get
## their release commands, the sim and sounds freeze if the clock runs (event 0x75(0)); unpause
## (FUN_004dbf90) resumes them if the pause froze them (event 0x76).
func _pause_key() -> void:
	if _msgbox != null or menu_open or fe_overlay != null:
		return
	if not paused:
		_release_held_keys()
		if _frozen_by.is_empty():
			_freeze_hold(Freeze.PAUSE, true)
		paused = true
	else:
		_freeze_let_go(Freeze.PAUSE)
		paused = false


## Ctrl+O (0x4dc479): only when not paused; opens (FUN_004dbff0: held keys released, event 0x75(0)) or
## closes (FUN_004dc070: event 0x76) the On-The-Fly menu. Its items are the install's own texts: none in Modern IAF,
## whose pause menu (Esc) has them.
func _menu_key() -> void:
	if paused or Settings.msgs().is_empty():
		return
	if menu_open:
		menu_open = false
		_freeze_let_go(Freeze.MENU)
	else:
		_release_held_keys()
		menu_open = true
		_freeze_hold(Freeze.MENU, true)


## Esc, "TSD and cockpit toggle" (0x4dc315): unpauses if paused, else closes the menu if open, else
## leaves the flight for the FlyTSD (screen 0x20; event 0x75(1): the sim freezes, the sounds go on).
func _esc_key() -> void:
	if paused:
		_pause_key()
	elif menu_open:
		_menu_key()
	elif _msgbox == null:
		_open_front_end("flytsd")


## `why` freezes the sim (`sounds`: as _freeze's), if it runs.
func _freeze_hold(why: Freeze, sounds: bool) -> void:
	if _frozen_by.is_empty():
		_freeze(true, sounds)
	_frozen_by[why] = true


## `why` lets go of the sim; the last owner to let go resumes it.
func _freeze_let_go(why: Freeze) -> void:
	if _frozen_by.erase(why) and _frozen_by.is_empty():
		_freeze(false, false)


## Game events 0x75 / 0x76: the sim clock stops / runs (here the scene tree's pause; the overlays,
## message boxes and the front end over the flight run while paused). `sounds`: param 0 also pauses
## every sound channel where it is (FUN_004c58e0) and 0x76 resumes them (FUN_004c58f0).
func _freeze(on: bool, sounds: bool) -> void:
	get_tree().paused = on
	if on and looking:
		_look(false)
	if on and sounds:
		_frozen_sounds.clear()
		for n in (
			find_children("*", "AudioStreamPlayer", true, false)
			+ find_children("*", "AudioStreamPlayer3D", true, false)
		):
			if n.playing and not n.stream_paused:
				n.stream_paused = true
				_frozen_sounds.append(n)
	elif not on:
		for n in _frozen_sounds:
			if is_instance_valid(n):
				n.stream_paused = false
		_frozen_sounds.clear()


## FUN_004e0a60(1): every held key sends its release command (stick / rudder centre, gun and weapon
## release, boresight up); a key still down does not press again until it is pressed again.
func _release_held_keys() -> void:
	for i in _held_records:
		if _key_was_held.get(i, false):
			_apply_held(i, keys.records[i].release)
	for i in keys.size():
		if keys.held(i, Settings.key_bindings) and not i in _held_records:  # those: the loop above
			_release_command(keys.records[i].release)
	for b in _held_buttons:
		var rec: int = keys.find_joystick(int(b), Settings.key_bindings)
		if rec >= 0:
			var cmd: Array = keys.records[rec].release
			if int(cmd[0]) == 10:
				_apply_held(rec, cmd)
			else:
				_release_command(cmd)
	_held_buttons.clear()
	_joy_event(Joystick.flush())


## A key's release command (Space up 0x41, Tab up 0x43, boresight up 0x2e, the view keys).
func _release_command(cmd: Array) -> void:
	match int(cmd[0]):
		65:
			if weapons != null:
				weapons.release_selected()
		67:
			if weapons != null:
				weapons.gun_stop()
		46:
			if weapons != null:
				weapons.radar_event(0x2e)  # boresight up
		22:
			_snap_command(int(cmd[1]), int(cmd[2]))
		204:
			views.lean_key(int(cmd[1]), 0)
		205:
			if cockpit_3d != null:
				cockpit_3d.body_held = false
		17, 305:  # 305 10: the F-15I's HUD test button let go
			_command(cmd)  # ours: the held wheel brakes let go (a joystick button; a key's is _apply_held)
		206, 230, 231, 293:
			_switch_key(cmd)
		225:
			if weapons != null:
				weapons.radar_event(weapons.RADAR_ELEVATION, 0.0)
		264:
			if weapons != null and weapons.ews != null and int(cmd[1]) == 3:
				weapons.ews.twd_button(3, false)  # TGT SEP let go
		20, 21, 23, 24, 26, 27:
			views.pan(int(cmd[0]), false)
			# The zoom keys' release (p1 0) zooms the EO camera (FUN_004cd630 cases 0x14 / 0x15, slot 1 type 0xb).
			if int(cmd[0]) in [20, 21] and weapons != null and weapons.eo.camera:
				weapons.mfd_event(0x14 if int(cmd[0]) == 20 else 0x15)


## On-The-Fly menu items (FUN_004dc0d0). The boxes are Yes / No; NO closes the box and the menu stays.
func menu_choice(action: String) -> void:
	match action:
		"resume":
			_menu_key()
		"end":
			_on_mission_box(8, ["yes", "no"], func(): _end_flight(true))
		"restart":
			_on_mission_box(9, ["yes", "no"], func(): _end_flight(true, "replaymission"))
		"new":
			_on_mission_box(10, ["yes", "no"], func(): _end_flight(true, "newmission"))
		"prefs":
			_open_front_end("pref")
		"quit":
			_on_mission_box(7, ["yes", "no"], func(): Settings.quit())


## The front end over the frozen flight: the FlyTSD (Esc), the in-flight Preferences (menu item, already frozen) or
## a screen of the game's own (Modern IAF's "done": a training mission accomplished, flight/sim_flight.gd).
func _open_front_end(to: String) -> void:
	if to != "pref":
		_release_held_keys()
		_freeze_hold(Freeze.FE, false)
	# Nothing of the flight's 2D layers shows through the front end's translucent bars and dim: only the 3D view
	# stays behind it (the weather's layers below 0 belong to that view).
	_fe_hidden = find_children("*", "CanvasLayer", true, false).filter(func(l): return l.visible and l.layer >= 0)
	for l in _fe_hidden:
		l.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 16
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	fe_overlay = Settings.front_end_overlay()
	fe_overlay.flight = self
	fe_overlay.screen = to
	layer.add_child(fe_overlay)


## Leaving the FlyTSD (exit 4: the flight resumes, event 0x76) or the in-flight Preferences (exit 5: the
## flight window is recreated and the menu reopens, still paused). Changed preferences apply now.
func close_front_end() -> void:
	if fe_overlay == null:
		return
	var was: String = fe_overlay.screen
	fe_overlay.get_parent().queue_free()
	fe_overlay = null
	for l in _fe_hidden:
		if is_instance_valid(l):
			l.visible = true
	_fe_hidden = []
	if was == "pref":
		_apply_preferences()
	else:
		_freeze_let_go(Freeze.FE)


## Preferences the flight reads while flying (the in-flight page has no Gameplay tab).
func _apply_preferences() -> void:
	keys = KeyTable.load_table()  # the Keys / Joystick screens' changes (Modern IAF; the original's table is the same)
	SoundBuses.apply()
	apply_render_options()
	_tod_t = -INF  # the sun, sky and SHADOWS again
	g_effects.disabled = Settings.no_blackouts


## C, "Time compress toggle x2 x4 x1" (event 0x77): rate = clock vfunc +0x20 (ftol of +0x48); below 4.0
## (0x604ba8) vfunc 0 adds the rate to itself (kept only while < 16.0, +0x58), else vfunc +4 sets 1.0.
## No other rule: not refused near enemies or on the ground, never reset by the game (single player clock
## vtable 0x604c50; no other caller of its rate functions).
func _time_compress() -> void:
	_set_time_factor(time_factor * 2 if time_factor < 4 else 1)


func _set_time_factor(f: int) -> void:
	time_factor = f
	Engine.time_scale = f
	cockpit.time_factor = f


## Our own keys (not in the original table; docs/controls.md "Own keys"). The ones that sat on original
## keys moved to Ctrl + F-keys when those commands were built (user decision): Ctrl+F1 the quit box
## (was Esc), Ctrl+F2 cockpit / external (was C and F2), Ctrl+F12 the flight-info line (was F12). Modern IAF's key
## table has the three (records 219–221, commands 134, 272, 273), so there only the keys bound on the Keys screen work
## them.
func _own_key(event: InputEventKey) -> void:
	if KeyTable.ctrl(event):
		if _own_keys_in_table:
			return
		match event.keycode:
			KEY_F1:
				_quit_key()
			KEY_F2:
				in_cockpit = not in_cockpit
			KEY_F12:
				Settings.show_info = not Settings.show_info
				Settings.save()
		return
	match event.keycode:
		KEY_F1:
			in_cockpit = true
		KEY_PAGEUP:
			cockpit.slide_panel(-1)  # look up: the panel slides away
		KEY_PAGEDOWN:
			cockpit.slide_panel(1)  # look down at more of the panel
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom_cockpit(0.05)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_cockpit(-0.05)
		KEY_V:
			cockpit.toggle_panel()
		KEY_K:
			# Ours (docs/weapons.md §13.2): K the GPS bomb's PRE / VIS, Shift+K the next PRE target. Modern IAF's key
			# table has both (commands 233 / 234), so there only the keys bound on the Keys screen work them.
			if not _own_keys_in_table:
				_gps_key(event.shift_pressed)
		KEY_N:
			if event.shift_pressed and Settings.night_vision:
				if goggles_tube().is_empty():
					_cockpit_note("no night-vision goggles in %d" % int(Settings.mission_year()))
				else:
					_toggle_goggles()


## Ours (docs/weapons.md §13.2): the GPS bomb's PRE / VIS, or with `step` its next PRE target.
func _gps_key(step: bool) -> void:
	if step:
		var t: String = weapons.gps_step_key()
		if t != "":
			_cockpit_note(t)
	elif weapons.gps_mode_key():
		_cockpit_note("VIS" if weapons.gps_vis(weapons.gps_station()) else "PRE")


## Ours (Graphics → MORE "Night vision", docs/rendering.md §8): the goggles on / off, a screen shader over the 3D
## view and under the cockpit (canvas layer -1, after the cloud layer's); the HUD in its brightest green.
func _toggle_goggles() -> void:
	if _goggles == null:
		var rect := _video_rect(goggles_tube())
		rect.material.set_shader_parameter(
			"glare", 0.0 if goggles_lit(player.get("type", 0), Settings.mission_year()) else 0.15
		)
		_goggles = CanvasLayer.new()
		_goggles.layer = -1
		_goggles.visible = false
		_goggles.add_child(rect)
		add_child(_goggles)
	_goggles.visible = not _goggles.visible
	_tod_t = -INF  # the night glow with them (_update_time_of_day)
	if _goggles.visible:
		_goggles.get_child(0).material.set_shader_parameter("lux", scene_lux)  # now, not at the next second's tick
		_helmet_mode = 1
	# The HUD's light is far stronger than the night outside: through the tubes it shows as the brightest green (index 7
	# of the H key's levels; inferred), the player's level back when the goggles come off.
	if _goggles.visible:
		_hud_level = cockpit.hud_colour_index
		cockpit.hud_colour_index = 7
	else:
		cockpit.hud_colour_index = _hud_level


var _goggles: CanvasLayer
var _hud_level := 0


## Ours, Modern IAF's F-16s (their definition's `nvg`; modern-iaf/docs/cockpit.md §5.5): the night-vision goggles
## flipped down or up at any height (cockpit.goggles, IafGoggles); down, the tubes' round field (_toggle_goggles,
## _goggles_frame) with the cockpit's glare by the NVIS / NORMAL switch. The F-35I, the sim's one other jet, has none:
## its helmet has a night camera.
func _goggles_key() -> void:
	if not Settings.airframe(player.get("type", 0)).get("nvg", false):
		_cockpit_note("No goggles: use the helmet's night camera")
		return
	if cockpit.goggles == null:
		cockpit.goggles = ClassDB.instantiate("IafGoggles")
	var down: bool = cockpit.goggles.flip()
	if down != (_goggles != null and _goggles.visible):
		_toggle_goggles()
	_goggles_frame()
	_cockpit_note("Goggles down" if down else "Goggles up")


## The F-16s' goggles while down, every frame: the cockpit's glare in the tubes (IafGoggles.glare) by the lighting
## panel's NVIS / NORMAL switch, and their round field (IafGoggles.field_deg) on the head's forward line, which the
## 3D cockpit's eye looks cockpit.VIEW_3D_LOOK_DOWN_DEG below: the field turns with the head and sits in the view's
## upper part; below it the pilot sees the panel with the naked eye. Drawn in the pilot's own view only
## (IafGoggles.drawn).
func _goggles_frame() -> void:
	if _goggles == null or not _goggles.visible:
		return
	var rect: ColorRect = _goggles.get_child(0)
	var mat: ShaderMaterial = rect.material
	mat.set_shader_parameter("field_focal", cockpit.focal_length() / cockpit.size.y)  # the halo's size, the helmet's too
	if cockpit.goggles == null:
		return
	var drawn: bool = cockpit.goggles.drawn(views.cockpit_like())
	if rect.visible != drawn:
		rect.visible = drawn
		_tod_t = -INF  # the night glow with them, as _toggle_goggles
	mat.set_shader_parameter("glare", cockpit.goggles.glare(cockpit_3d != null and cockpit_3d.goggle_light()))
	var up := deg_to_rad(cockpit.VIEW_3D_LOOK_DOWN_DEG)
	mat.set_shader_parameter("field", deg_to_rad(cockpit.goggles.field_deg() / 2.0))
	mat.set_shader_parameter("field_axis", Vector3(0.0, sin(up), -cos(up)))
	mat.set_shader_parameter("field_centre", cockpit.projection_centre() / cockpit.size)


## A full-view rect drawing the screen through the night-vision shader with `params` (its uniforms).
static func _video_rect(params: Dictionary) -> ColorRect:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shared/terrain/night_vision.gdshader")
	for k in params:
		mat.set_shader_parameter(k, params[k])
	return _full_rect(ColorRect.new(), mat)


static func _full_rect(rect: Control, mat: ShaderMaterial) -> Control:
	rect.material = mat
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## The F-35I's DAS video (modern-iaf/docs/avionics-plan.md P9, G35): the infrared pictures' pass, white-hot in a cool
## grey.
static func _ir_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = POD_VIDEO
	mat.set_shader_parameter("tint", Vector3(0.92, 0.94, 0.96))
	return mat


## The night camera's own brightness curve (night_vision.gdshader `curve`), VIDEO CONT's rest.
const NVC_CURVE := 0.5
## The helmet's picture (command 302, p1 3): 0 none, 1 the night camera (the goggles, goggles_tube), 2 the DAS video.
var _helmet_mode := 0


## The F-35I helmet's picture source, one step: off, the night vision camera, the DAS's video ("the pilot picks
## 360-degree DAS infrared video or the near-infrared Night Vision Camera", AFI 11-2F-35 vol. 3 §3.19.1.1).
func _helmet_video_step() -> void:
	var on := _goggles != null and _goggles.visible
	_helmet_mode = ((_helmet_mode if on else 0) + 1) % 3
	if on != (_helmet_mode > 0):
		_toggle_goggles()
	if _helmet_mode > 0:
		if _goggles.get_child_count() < 2:
			_goggles.add_child(_full_rect(TextureRect.new(), _ir_material()))
		_goggles.get_child(0).visible = _helmet_mode == 1
		_goggles.get_child(1).visible = _helmet_mode == 2
		_goggles.get_child(0).material.set_shader_parameter("lux", scene_lux)
		_helmet_video_look()
	_cockpit_note(["Helmet video off", "Helmet night camera", "Helmet DAS video"][_helmet_mode])


## The F-35I's VIDEO BRT and VIDEO CONT rockers (its 3D cockpit's, cockpit3d_controls.gd "video_brt" / "video_cont"):
## the helmet picture's level a step up or down, VIDEO_STEPS each way from the look's own: brightness the level the
## picture's gain aims at (the shader's `target`, VIDEO_BRT_STEP a step), contrast its curve (× VIDEO_CONT_STEP a step;
## the steps inferred). They hold for the night camera and the DAS video alike.
const VIDEO_STEPS := 5
const VIDEO_TARGET := 0.55
const VIDEO_BRT_STEP := 0.05
const VIDEO_CONT_STEP := 1.2
var _video_steps := Vector2i.ZERO  # x brightness, y contrast


func helmet_video_adjust(contrast: bool, way: int) -> void:
	if contrast:
		_video_steps.y = clampi(_video_steps.y + way, -VIDEO_STEPS, VIDEO_STEPS)
	else:
		_video_steps.x = clampi(_video_steps.x + way, -VIDEO_STEPS, VIDEO_STEPS)
	_helmet_video_look()


func _helmet_video_look() -> void:
	if _goggles == null or not _goggles.visible or _helmet_mode == 0:
		return
	var brt := VIDEO_BRT_STEP * _video_steps.x
	var cont := pow(VIDEO_CONT_STEP, _video_steps.y)
	var mat: ShaderMaterial = _goggles.get_child(_helmet_mode - 1).material
	if _helmet_mode == 2:
		mat.set_shader_parameter("level", brt)
		mat.set_shader_parameter("contrast", cont)
	else:
		mat.set_shader_parameter("target", VIDEO_TARGET + brt)
		mat.set_shader_parameter("curve", NVC_CURVE * cont)


## Ours (Modern IAF, the F-35I's DAS format; avionics-plan.md P9): the forward aperture's picture, a camera on the jet
## along its nose DAS_FOV_DEG across (inferred: one of the six apertures, the forward one, as a simulator shows it),
## an infrared picture (_sensor_look), DAS_PX wide; rendered only while the panoramic display draws the format
## (cockpit.das_drawn_ms).
const DAS_PX := 320
const DAS_FOV_DEG := 90.0
var das_viewport: SubViewport
var das_camera: Camera3D
var _das_mat: ShaderMaterial


func _update_das_view() -> void:
	var show: bool = (
		Settings.modern_mfds()
		and cockpit.pcd != null
		and Time.get_ticks_msec() - cockpit.das_drawn_ms < 500
		and views.cockpit_drawn()
	)
	if das_viewport == null:
		if not show:
			return
		das_viewport = SubViewport.new()
		das_viewport.world_3d = get_viewport().world_3d
		das_camera = Camera3D.new()
		das_camera.keep_aspect = Camera3D.KEEP_WIDTH
		das_camera.cull_mask &= ~(VolumetricClouds.LAYER | VolumetricClouds.VIEW_LAYERS)  # the views' clouds' quads
		das_viewport.add_child(das_camera)
		var video := CanvasLayer.new()
		_das_mat = _ir_material()
		_das_mat.set_shader_parameter("from_screen", true)
		video.add_child(_full_rect(ColorRect.new(), _das_mat))
		das_viewport.add_child(video)
		add_child(das_viewport)
		cockpit.das_texture = das_viewport.get_texture()
	das_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if not show:
		return
	das_viewport.size = Vector2i(DAS_PX, int(DAS_PX / clampf(cockpit.das_aspect, 0.5, 4.0)))
	das_camera.near = camera.near
	das_camera.far = camera.far
	das_camera.fov = DAS_FOV_DEG
	_sensor_look(das_camera, true)
	_das_mat.set_shader_parameter("day", TimeOfDay.heat_day(time_of_day()))
	das_camera.current = true
	das_camera.global_transform = rig.global_transform


## The image tubes by generation (rendering.md §8.1): the photocathode's colour weights, the grain at ×2 gain, the
## blur (screen mip level), the halo's strength and the top gain. Gen II: AN/PVS-5 (1972); Gen III: ANVIS-6, Omnibus
## I–III (1982); late Gen III: ANVIS-9, Omnibus IV on (1996).
const TUBES := {
	"gen2": {"cathode": Vector3(0.45, 0.4, 0.15), "grain": 0.29, "blur": 1.2, "halo": 0.25, "max_gain": 5.0},
	"gen3": {"cathode": Vector3(0.6, 0.4, 0.0), "grain": 0.07, "blur": 0.7, "halo": 0.6, "max_gain": 8.0},
	"gen3_late": {"cathode": Vector3(0.6, 0.4, 0.0), "grain": 0.047, "blur": 0.0, "halo": 0.4, "max_gain": 8.0},
}


## The goggles of the flight's year and jet ({} = none): the best tube of the mission's year; the MiGs a Gen II at
## most (the Soviet ONV-1), a definition's `goggles` whatever the year (the F-35I's helmet camera).
func goggles_tube() -> Dictionary:
	var year := Settings.mission_year()
	var own: String = Settings.airframe(player.get("type", 0)).get("goggles", "")
	if own:
		return TUBES[own]
	if year < 1972.0:
		return {}
	if player.get("type", 0) in [160, 180] or year < 1982.0:
		return TUBES.gen2
	return TUBES.gen3 if year < 1996.0 else TUBES.gen3_late


## Whether the jet's cockpit lighting suits the goggles (rendering.md §8.3): the F-15 and F-16 from 1996 (inferred
## from the USAF's F-16 retrofit and the F-15I), a definition with its own `goggles` (the F-35I); every other jet's
## panel glow washes out the picture's lower part (the shader's `glare`).
static func goggles_lit(type: int, year: float) -> bool:
	return Settings.airframe(type).has("goggles") or (type in [100, 110] and year >= 1996.0)


## A cockpit start draws one frame of the external view behind the loading screen, then returns to the cockpit:
## the jet's exterior and the chase view compile their shaders and pipelines there, not at the first F2 (≈ 4.9 s
## on a cold shader cache; docs/rendering.md §1.6).
func _warm_views() -> void:
	if _views_warmed == 0 and in_cockpit:
		in_cockpit = false
		_views_warmed = 1
	elif _views_warmed == 1:
		in_cockpit = true
		_views_warmed = 2


## Ours, Modern IAF: the ground far from the start loads as the jet nears, its finer heights later still, so every 5 s
## the static ground units are stood on it again. A hulk left at altitude 0 takes no blast and the pod's line passes it.
var _stand_next := 0.0


func _stand_ground_units() -> void:
	if not Settings.modern_mfds() or runtime == null or float(runtime.now) < _stand_next:
		return
	_stand_next = float(runtime.now) + 5.0
	for ent in runtime.entities.values():
		# In the air or moving: their movers place them. A TEL stands on its own ground (range.gd _step_tels).
		if ent.player or ent.get("node") == null or ent.get("path") != null:
			continue
		if int(ent.state) >= DamageModel.EXPLODED and not ent.has("wreck"):
			continue
		# A height of its own (not the data's 0, not the last stand's): a jet on a runway, a unit its script placed.
		if ent.has("tel") or ent.get("field_ground", false) or not ent.world.z in [0.0, ent.get("stood_z", 0.0)]:
			continue
		var g = terrain.height_at(world_to_scene(ent.world))
		if g != null and absf(float(ent.get("alt", 0.0)) - g) > 0.1:  # no ground loaded there: the last height stands
			ent.world.z = float(g)
			ent["stood_z"] = ent.world.z
			mission_entity_moved(ent)


func _process(delta: float) -> void:
	_stand_ground_units()
	if looking and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and get_window().has_focus()):
		_look(false)
	views.update(delta)
	# The units' Radar dishes and rotors (FUN_005c5460 cases 0x19, 0x1d–0x20: stepped while drawn).
	for ent in _dishes:
		if ent.has("angles"):
			continue  # falling in its destruction motion (mission_entity_moved poses it)
		if not ent.has("parts"):
			ent["parts"] = {}
		var rotors := VehicleParts.rotor_count(ent.rig)
		if rotors > 0 and ent.node != null and ent.node.visible:
			VehicleParts.step_rotors(ent.parts, rotors)
		if VehicleParts.step_radar(ent.parts, runtime.now) or rotors > 0:
			mission_entity_parts(ent)
	_read_controls(delta)
	_update_indicators(delta)
	if flight != null:
		feed_ground(flight, rig.position)
		# The terraintype.dat flags (FUN_005bb9f0: water, runway, rough ground, map edge).
		var surface: int = terrain.surface_at(rig.position)
		flight.set_ground_surface(_ground_normal_z(rig.position), surface)
		_slope = _ground_gradient(rig.position)  # each wheel on the ground under itself (the 6-DoF)
		flight.set_ground_slope(_slope.x, _slope.y)
		sounds.on_runway = (surface & terrain.SURFACE_ANY_RUNWAY) != 0  # the belly screech (f & 0x30)
		# The systems damage the flight model reads (docs/damage.md §5.3): thrust, stick, spin.
		flight.set_damage(player_damage.flags, player_damage.twin)
		var s := stick
		if weapons != null and weapons.nav != null:
			s = weapons.nav.fly(stick, delta, float(flight.state().get("g", 1.0)))  # the TFR's pitch (nav_pod.gd)
		flight.set_controls(s, rudder, throttle, flaps, gear_down, brakes)
		# The flight starts once the ground around the jet is loaded at full detail (behind the
		# loading screen).
		if _loading != null:
			_loading.get_child(0).progress = terrain.ground_progress()
			if not terrain.ground_ready():
				_loading_step("terrain", terrain.ground_progress())
			elif _parse_queue != null and not _parse_queue.is_empty():
				_loading_step("models", 1.0 - _parse_queue.size() / float(maxi(_parse_total, 1)))
			else:
				_loading_step("views", 0.5)
		if waiting_for_ground:
			_parse_ahead()
			_warm_views()
		if (
			waiting_for_ground
			and terrain.ground_ready()
			and _parse_queue != null
			and _parse_queue.is_empty()
			and _views_warmed != 1
			and (cockpit_3d == null or cockpit_3d.sight_ready())
		):
			waiting_for_ground = false
			Engine.max_fps = _fps_before
			if _loading != null:
				_loading.queue_free()
				_loading = null
			print("loading: done at %d ms" % (Time.get_ticks_msec() - _build_at))
			Settings.loading_step = ""
			if Settings.timed_log != null:
				Settings.loading_step = "first frames"
				get_tree().process_frame.connect(_first_frames)
			else:
				_frames_log_end()
			for w in _warm_up:
				w.queue_free()
			_warm_up.clear()
			ShaderWarmup.stop()  # the front end's (its shaders are the flight's own now)
			_spawn_mission_objects()
		# A fatally hit jet leaves the flight model (frozen by FUN_005a6510) for the destruction
		# motion, which the mission runtime drives (mission_player_fall).
		if not frozen and not waiting_for_ground and not fm_stopped:
			if autopilot != null and not ejected and not fatal_hit:
				autopilot.update(
					Vector2(terrain.world_origin.x + rig.position.x, terrain.world_origin.y - rig.position.z)
				)
			# The 1998 autopilot's touchdown exceeds Physics "Real landing limits": its landings use the original's.
			flight.set_ap_landing(
				autopilot != null and autopilot.mode == 2 and String(flight.ap_stage()).begins_with("landing")
			)
			# Time compression: the frame's sim time is rate × the real frame time (Engine.time_scale); the
			# flight model takes it in `time_factor` equal steps (its 1 Hz / 5 Hz updates fall on fixed sim
			# times, so this is the same as one step of the whole time, docs/views.md §2).
			for i in time_factor:
				flight.step(delta / time_factor)
		_fs_read()
		var st: Dictionary = _fs
		if ejected:
			_eject_update(delta)
		_chutes_update()
		if _over_waits and _eject_seen():
			_over_waits = false
			_end_flight.call_deferred(_over_debrief)  # the scene leaves the tree at once: not amid this frame
		if not _derelict.is_empty() and not frozen and not waiting_for_ground:
			_derelict_update(delta)
		if st.crashed and not crashed:
			_on_crashed(st.crash_reason)
		# A hard landing (past the gear's design sink speed, real landing limits only) damages the gear (7).
		if int(st.get("hard_landings", 0)) > _hard_landings:
			_hard_landings = int(st.hard_landings)
			if not player_damage.flags[7] and not mission_pref("invulnerable"):
				player_damage.system_damage(7)
		# The 6-DoF's limits (modern-iaf/docs/flight-model.md §9.20): a damaged structure, the gear past its speed.
		if not mission_pref("invulnerable"):
			if int(st.get("structure", 0)) >= 2 and not player_damage.structure:
				player_damage.structure_damage()
			if st.get("gear_overspeed", false) and not player_damage.flags[7]:
				player_damage.system_damage(7)
		if int(st.get("landings", 0)) > _landings:
			_landings = int(st.landings)
			_on_landed()
		# The inner map-edge frame (terrain flag 0x300, FUN_005bb9f0): EndWorld.wav on the phrase channel and the
		# console line (FUN_0044a060 of [Localization] EndWorld, FUN_005ba940; IAF.ibx has no such section).
		if int(st.get("end_worlds", 0)) > _end_worlds:
			_end_worlds = int(st.end_worlds)
			sounds.play_phrase_wav("EndWorld.wav")
			_cockpit_note(END_WORLD_TEXT)
		if not fm_stopped:
			rig.position = st.position
			rig.basis = Basis(st.right, st.up, -st.forward)
		if not waiting_for_ground:
			_check_collisions()
		if not (frozen or waiting_for_ground or fm_stopped or crashed):
			var gear_limit: Dictionary = (
				Settings.airframe(player.type).get("gear_limit", {}) if Settings.real_data() else {}
			)
			player_damage.gear_overspeed(st, gear_limit, _gear_way(), gear_legs[1], mission_pref("invulnerable"))
		for k in [
			"speed_kt",
			"mach",
			"alt_ft",
			"vs_fpm",
			"pitch",
			"roll",
			"heading",
			"aoa",
			"g",
			"g_limit",
			"rpm",
			"throttle",
			"fuel_lbs",
			"internal_fuel_kg",
			"time",
			"afterburner"
		]:
			cockpit.state[k] = st[k]
		cockpit.state["tef"] = st.get("tef")  # ours, the 6-DoF's flaps (pcd_formats.gd flaps_shown)
		# The time of day (clock+0x38 + clock+0x18, FUN_004cf8c0): the mission start time 0x460 + the mission clock.
		cockpit.state["tod"] = (
			float(runtime.misc.get("0x460", 0.0)) + runtime.now if runtime != null else float(st.time)
		)
		# The HUD ILS deviations (NAV HUD mode update 460130, docs/cockpit.md "ILS").
		if cockpit_3d == null or cockpit_3d.ils_power():  # the F-16's ILS knob at OFF: no ILS reading
			cockpit.state["ils"] = flight.ils()
		else:
			cockpit.state.erase("ils")
		# The cockpit state's instrument values (iaf_flight::instruments, docs/cockpit.md).
		var ins: Dictionary = flight.instruments(player_damage.flags if player_damage != null else [])
		for k in ins:
			cockpit.state[k] = ins[k]
		cockpit.state["better"] = flight.better_instruments(player_damage.flags if player_damage != null else [])
		# The air refuelling door and the boom (the F-16's AR status lamps, the F-35I's PCD; shared/ai/tanker.gd).
		cockpit.state["ar"] = {
			"door": refuel_door,
			"oride": flight != null and flight.switch("ar_oride") == 1,
			"contact": tanker != null and tanker.in_contact(),
			"disc": tanker != null and tanker.disc_lit(),
		}
		if cockpit.ufc != null:
			# Ours, the DED's CRUS and INS pages (cockpit.gd ufc_nav): the fuel flow (kg/s to lb/h), the INS alignment
			# ([knob, seconds run, its length, done]), the mission's wind (from, kt).
			cockpit.state["fuel_pph"] = flight.fuel_flow() * 3600.0 / 0.45359237
			cockpit.state["ins"] = [flight.ins_knob()] + Array(flight.ins_status())
			# The F-15I's INS (IafUfc.f15_step): held / GC (IafFlight.ins_mode), off the ground.
			cockpit.state["ins_mode"] = flight.ins_mode()
			cockpit.state["airborne"] = not bool(st.on_ground)
			cockpit.state["wind"] = Vector2(wind_from, wind_kt)
			cockpit.ufc_state = cockpit.ufc.state()
			cockpit.state["alow_ft"] = float(cockpit.ufc_state.alow_ft)
		if Settings.airframe(player.type).get("ows", false):
			# Ours, the F-15I's OWS (iaf_flight::ows): the allowable g by the gross weight, Mach and the stores on the
			# nine pylons (each its store's weapon type, 0 none; IafFlightSounds.allowable_g_stores).
			var loads := PackedInt32Array()
			if weapons != null and weapons.stores != null:
				loads = weapons.stores.types(range(9))
				loads.resize(9)
			var lb := float(st.get("mass_kg", 0.0)) / 0.45359237
			if cockpit.mpd != null:  # the display frame's OWS matrix takes the load too (IafMpd ows_step, fig. 1-10)
				var g := float(cockpit.state.get("normal_g", 1.0))
				cockpit.ows_g = cockpit.mpd.ows_step(lb, float(st.get("mach", 0.0)), loads, g)
			else:
				cockpit.ows_g = ClassDB.class_call_static(
					"IafFlightSounds", "allowable_g_stores", lb, float(st.get("mach", 0.0)), loads
				)
		cockpit.power = int(st.get("power", 2))  # the 6-DoF's ground start (Modern IAF); always 2 in the original game
		cockpit.systems = st.get("systems", {})
		# Ours, the F-15s: the CC failed, or the GND PWR panel's CC switch at OFF: the HUD's back-up mode and the backup
		# formats; the air data computer or the INS failed.
		cockpit.cc_failed = bool(cockpit.state.get("cc_failed", false))
		cockpit.adc_out = bool(cockpit.state.get("adc_out", false))
		cockpit.ins_out = bool(cockpit.state.get("ins_out", false))
		if cockpit.mpd != null:
			cockpit.mpd.set_backup(cockpit.cc_failed)
		# The F-15I in the air on its emergency generator alone (both main generators off line): only the front MPCD
		# is lit, in the ADI format with the cautions (TO 1F-15E-1 p. 3-23; cockpit3d.gd, f15_mpd.gd).
		# The jet's model JSON lists what stays lit (emer_gen_lit); a jet without the list keeps everything lit.
		var lit = cockpit_3d.meta.get("emer_gen_lit") if cockpit_3d != null else null
		cockpit.state["emer_gen_only"] = lit != null and bool(st.get("emer_gen_only", false))
		cockpit.state["emer_gen_hud"] = lit == null or "HUD" in lit
		cockpit.state["start_phase"] = String(st.get("start_phase", "running"))  # the 3D cockpit's ENGINE, ELEC lamps
		_record(st, delta)
		if not frozen and not waiting_for_ground:
			_sim_time += delta
			_console_update(_sim_time)
			radio.update(_sim_time)
			if weapons != null:
				weapons.update(_sim_time)
		_update_eo_view()
		_update_das_view()
		_goggles_frame()
		_update_looks()
		_update_full_screen()
		g_effects.g = st.g
		_cabin_air(delta)
		# Real Betty: the real jets have no Over-G voice (FlightSounds.betty_call).
		g_effects.over_g = st.over_g and (sounds == null or sounds.betty_call("BTY_OVER_G") != "")
		cockpit.state["ap_mode"] = autopilot.mode if autopilot != null and cockpit.indicators[8] else 0
		cockpit.state["ap_ralt"] = flight.f15_ap_ralt()
		if cockpit.mpd != null and flight.f15_ap_on():  # the F-15I's own modes
			cockpit.state["ap_mode"] = 2 if f15_coupled else 1
		cockpit.state["world"] = Vector2(
			terrain.world_origin.x + rig.position.x, terrain.world_origin.y - rig.position.z
		)
		cockpit.state["north"] = Settings.north(cockpit.state.world)
		cockpit.home_tacan()
		if flight != null and cockpit.ins_offset().distance_to(_route_offset) > 50.0:
			flight.ap_set_route(_route_points())  # the F-15I's INS drifted on: the route where it now puts the jet
		if radio != null and radio.radios() != null:
			# The F-15I's radios (docs/f15i.md §4.5): the VW silence pushbutton's minute, the WPN knob on the tones.
			if sounds != null:
				sounds.vms_inhibit = cockpit.ufc.silenced(float(cockpit.state.get("tod", 0.0)))
			if weapons != null:
				weapons.tone_volume = float(cockpit.ufc.comms_state().wpn)
		cockpit.hud.velocity_dir = st.velocity.normalized() if st.velocity.length() > 1.0 else null
		# The velocity's angle off the nose, sideways (deg, right positive): the F-15I ADI's flight path symbol.
		cockpit.state["drift"] = (
			rad_to_deg(atan2(st.velocity.dot(st.right), st.velocity.dot(st.forward)))
			if st.velocity.length() > 1.0
			else 0.0
		)
	if aircraft != null:
		var parts_in := {
			"stick_x": stick.x,
			"stick_y": stick.y,
			"rudder": rudder,
			"flaps": flaps,
			"gear_down": gear_down,
			"brakes": speed_brake_out(),
			"chute": drag_chute,
			"ab_damage": [player_damage.flags[8], player_damage.flags[9]],
			"bay_open": weapons != null and weapons.bay_open()
		}
		if _own_keys_in_table and _sixdof:
			parts_in["speed_brake_open"] = clampf(_speed_brake_deg / SPEED_BRAKE_FULL_DEG, 0.0, 1.0)  # as they are
		if flight != null:
			var fs: Dictionary = flight_state()
			if drag_chute == 1 and fs.on_ground:
				drag_chute = 2
			# A jet whose definition has no chute (every F-16 and F-35) never asks the flight model for one.
			if Settings.airframe(player.type).get("drag_chute", true):
				flight.set_drag_chute(drag_chute == 2)
			# The stick as the flight model took it (hydraulics / flight control damage scale it, 59f3d0).
			for k in ["gear", "on_ground", "afterburner", "rpm", "stick_x", "stick_y"]:
				parts_in[k] = fs[k]
			if fs.has("twin_ab"):
				parts_in["twin_ab"] = fs.twin_ab
			parts_in["stick_x"] = fs.roll_stick  # ours: the ailerons show the roll trim too
			if _sixdof:
				parts_in["ground_pitch"] = _ground_pitch(fs)
			if fs.has("tef"):
				parts_in["tef"] = fs.tef  # the 6-DoF's trailing-edge flaps (modern-iaf/docs/flight-model.md §9.16)
			parts_in["ground_speed"] = Vector2(fs.velocity.x, fs.velocity.z).length()  # the rolling wheels (ours)
		if cockpit_3d != null:
			parts_in["ext_lights"] = cockpit_3d.ext_lights()  # the F-16's exterior lights panel
		aircraft.update(parts_in, delta)
		if cockpit_3d != null:
			cockpit_3d.controls = parts_in
		# Wingtip vortices (FUN_004da090): while the flight model's S+0x420 is set, one trail per EndWing helper
		# (Detailed effects draw their own condensation instead, vapour_fx.gd).
		if (
			trails != null
			and effects.gpu == null
			and flight != null
			and bool(flight_state().get("vortex", false))
			and not fm_stopped
		):
			var tips: Array = aircraft.wingtips()
			for i in tips.size():
				trails.emit(["wingtip", i], to_local(tips[i]), trails.WINGTIP)
		if effects.gpu != null and not fm_stopped:
			effects.gpu.contrail(aircraft, vapour_state(flight_state()))
	_apply_view()
	_rebase()
	_update_ir_view()  # after both: the main camera's place this frame
	_imode_update()
	if clouds != null and get_viewport().get_camera_3d() != null:
		clouds.update_view(to_local(get_viewport().get_camera_3d().global_position), delta)
	if get_viewport().get_camera_3d() != null:
		var cp := to_local(get_viewport().get_camera_3d().global_position)
		Weather.track_ground(terrain.height_at(cp), delta)
	_update_time_of_day(get_viewport().get_camera_3d())
	if weather != null:
		weather.update(
			get_viewport().get_camera_3d(),
			in_cockpit,
			GpuFx.wind,
			($WorldEnvironment as WorldEnvironment).environment.fog_light_color,
			delta
		)
	if clouds != null:
		clouds.set_fade(1.0 - Weather.grey())  # under the rain's overcast the high layer is hidden
	if vclouds != null:
		var night: bool = _tod_sun.get("night", false)
		if not vclouds.update(($WorldEnvironment as WorldEnvironment).environment, $Sun, GpuFx.wind, delta, night):
			apply_render_options()  # this GPU cannot make the cloud textures: the original layer instead
	if get_viewport().get_camera_3d() != null:
		# In the shaders' frame, the flight's start (origin_shift): the surface raster's and the masks' places.
		var cam_at := to_local(get_viewport().get_camera_3d().global_position) + origin_shift
		RenderOptions.update_view(($WorldEnvironment as WorldEnvironment).environment, cam_at, terrain)
		Airbases.update_view(cam_at, terrain)
		if runtime != null:
			Airbases.shade_jets(rig, runtime.entities)
		GroundRoads.update_view(cam_at, terrain)
	hud_label.visible = Settings.show_info
	if not Settings.info_line_full():  # Modern IAF: the mission and the FPS
		hud_label.text = "mission: %s   %d fps" % [mission_name, Engine.get_frames_per_second()]
		return
	var p := rig.position
	var ground_h = scene_ground(p)  # roofs and tree tops count (docs/scenery.md §4)
	var agl := "" if ground_h == null else "  (%.0f m above ground)" % (p.y - ground_h)
	var st2: Dictionary = cockpit.state
	hud_label.text = (
		"%s%s   x %.1f km  y %.1f km  alt %.0f m%s   %d kt  %.1f g  thr %d%%%s%s%s%s   %d fps"
		% [
			_modes_text(),
			("   mission: " + mission_name) if mission_name != "" else "",
			p.x / 1000.0,
			p.z / 1000.0,
			p.y,
			agl,
			st2.speed_kt,
			st2.g,
			int(throttle * 100),
			"  GEAR" if gear_down else "",
			"  FLAPS" if flaps > 0 else "",
			"  BRAKE" if brakes else "",
			_trim_text(),
			Engine.get_frames_per_second()
		]
	)


## The info line's first field: ORIGINAL, or a short tag per switch not at its original setting (FLT real flight
## data, WPN real weapons, HUD:<style>, 1:1 world scale, CKPT+ better cockpit, PHYS+ better physics, SUFA the F-16I,
## RAAM the F-15I, MODWPN the modern weapons).
func _modes_text() -> String:
	var t := []
	if real_data:
		t.append("FLT")
	if Settings.weapon_data == "real":
		t.append("WPN")
	if Settings.hud_style != "original":
		t.append("HUD:" + Settings.hud_style)
	if Settings.world_scale == "real":
		t.append("1:1")
	if Settings.better_cockpit:
		t.append("CKPT+")
	if Settings.better.values().has(true) or _all_better:
		t.append("PHYS+")
	for type in [100, 110]:  # the F-16 and F-15 versions' (the Sufa's "SUFA", the Ra'am's "RAAM")
		if Settings.airframe(type).has("info_tag"):
			t.append(Settings.airframe(type).info_tag)
	if Settings.modern_weapons:
		t.append("MODWPN")
	return "ORIGINAL" if t.is_empty() else " ".join(t)


## Ours: the trims on the info line while they are off centre, e.g. "  TRIM L 20.0% UP 3.0%".
func _trim_text() -> String:
	if flight == null:
		return ""
	var out := ""
	for t in [[flight.roll_trim(), "R", "L"], [flight.pitch_trim(), "UP", "DN"]]:
		if absf(t[0]) >= 0.0005:
			out += " %s %.1f%%" % [t[1] if t[0] > 0.0 else t[2], absf(t[0]) * 100.0]
	return "" if out == "" else "  TRIM" + out


## Scripted stick / rudder for tests (held until changed).
var scripted_stick = null
var scripted_rudder = null
## --better: every "better physics" option on.
var _all_better := OS.get_cmdline_user_args().has("--better")
## The mission's wind as the radio picked it (apply_wind), its direction in the world's grid (the DED adds the grid's
## turn back: true at the jet).
var wind_kt := 0.0
var wind_from := 0.0
## --freeze: don't advance the flight model (for posed test captures).
var frozen := false

## Keyboard stick, the original's law (FUN_004e0b80 → GEV 1 → FUN_0059f3d0, docs/controls.md): each key
## press or release sets its axis at once to the record's value (±1 or 0), the last event wins (Up held +
## Down pressed = pull; releasing either centres). No ramp, curve or spring: the flight model's lift ramp
## (G_Rate, docs/flight-model.md §4) is the only smoothing.
var _key_was_held := {}
## The STORES CONFIG switch at CAT III (the 6-DoF; Alt + S) and whether Alt + S was down last frame.
var cat3 := false
var _cat3_key := false
## The MANUAL PITCH override held by the 3D cockpit's MPO switch (cockpit3d_controls.gd), and the override as the flight
## model has it this frame (that switch or Alt + M).
var mpo := false
var mpo_on := false
## Ours: the key table holds the switch keys (Modern IAF's keys.json, records 200–207: the SPD BRK switch, the roll
## trim, MPO, STORES CONFIG, the GPS bomb's two), so the Keys screen lists and rebinds them. Without them (the 1998
## game's table) the flight scene reads Alt + Left / Right / M / S and K itself (docs/controls.md "Own keys"), and the
## brake key is the speed brakes too.
var _own_keys_in_table := false
## The SPD BRK switch (the 6-DoF, IafFlight.set_speed_brake_switch): 1 held aft, the speed brakes open while it is
## held and stay where it is let go; 0 centred; -1 forward, a detent: closed. And their opening, deg.
var speed_brake_sw := 0
var _speed_brake_deg := 0.0
## The 6-DoF speedbrakes' full opening, deg (crates/iaf-flight sixdof/fcs.rs: 0 to 60): the drawn model's full opening.
const SPEED_BRAKE_FULL_DEG := 60.0
## The trim keys' way (roll -1 left, 1 right; pitch -1 nose down, 1 up) and the MPO key held (commands 230 / 231).
var _trim_key := 0.0
var _pitch_trim_key := 0.0
var _mpo_key := false

## Ours, Modern IAF: the cockpit control a switch key works, by its "system" (cockpit3d_controls.gd has_system), as
## "command" or "command/p1". The key does nothing in a jet whose cockpit has none of them.
const SWITCH_KEYS := {
	"12": ["alt_flaps"],  # the F-16's ALT FLAPS, the F-15s' flap switch
	"231": ["mpo"],
	"232": ["stores_config"],
	"270/1": ["master_fuel"],
	"270/2": ["eng_feed"],
	"270/3": ["fuel_qty_sel", "sys:fuel_qty15"],
}


## The player's cockpit has no control for the switch key `cmd` (SWITCH_KEYS). The backup UHF's channel (254) and the
## RET DEPR wheel (291) are the F-16's panels and the F-15s' up-front controls, and the voice silence (307) works in
## both: the F-35I's display has none of them.
func _no_such_switch(cmd: Array) -> bool:
	if not _own_keys_in_table or cockpit_3d == null or cockpit_3d.clickable == null:
		return false
	if int(cmd[0]) in [254, 291, 307]:
		return cockpit.pcd != null
	var systems: Array = SWITCH_KEYS.get(str(int(cmd[0])), SWITCH_KEYS.get("%d/%d" % [cmd[0], cmd[1]], []))
	return not systems.is_empty() and not systems.any(cockpit_3d.clickable.has_system)


## Ours (Modern IAF's keys.json): a switch key pressed or let go, from a key (_read_controls polls it, so letting go
## of the modifier first lets go of the switch) or a joystick button.
func _switch_key(cmd: Array) -> void:
	var p1 := int(cmd[1])
	if _no_such_switch(cmd):
		return
	match int(cmd[0]):
		206:
			if p1 != 0 or speed_brake_sw > 0:  # forward is a detent: only "aft" springs back to the centre
				speed_brake_sw = p1
		230:
			_trim_key = p1
			_pitch_trim_key = float(cmd[2])
		231:
			_mpo_key = p1 != 0
		293:
			ap_paddle = p1 != 0


## The F-16's own autopilot (modern-iaf/docs/research/f16-autopilot.md): the stick's paddle switch held, TRIM/AP DISC at
## DISC (keys.json records 235 / 236; the 3D cockpit's _systems hands them to the flight model each frame).
var ap_paddle := false
var ap_disc := false

## Ours, the F-15I's autopilot (docs/f15i.md §4.5): level and NAV are the 1998 loops; TACAN and ground track steering,
## the engagement in a bank and the radar altitude modes are the flight model's (IafFlight.f15_ap). The paddle
## disengages either and lights AUTO PLT until MASTER CAUTION (TO 1F-15E-1 p. 1-124), as an engagement refused does.
var f15_coupled := false
var f15_auto_plt := false
var _f15_steer := 4  # the HSI's steer mode last frame


func _on_autopilot(m: int) -> void:
	if cockpit.mpd != null and _sixdof and flight != null:
		if flight.state().on_ground:
			m = 0  # as the A key: no engagement on the ground
		# TCN, GT; not on a jet whose autopilot has no coupled steering (its definition's `autopilot.coupled`).
		var couples := bool(Settings.airframe(player.type).get("autopilot", {}).get("coupled", true))
		var coupled: bool = m == 2 and couples and cockpit.hsi_mode in [0, 2]
		var bank := absf(float(cockpit.state.get("roll", 0.0)))
		var banked := m == 1 and bank > 7.0 and bank <= 60.0
		f15_coupled = coupled
		if coupled or banked:
			_ap_1998_to(0)
			flight.f15_ap(2 if coupled else 1, 0.0)
			f15_auto_plt = not flight.f15_ap_on()
			return
		flight.f15_ap(0, 0.0)
	_ap_1998_to(m)


## ALT HOLD on the radar altimeter (IafUfc "ap_radar"): 0 the height held, over 0 the altitude selected, -1 back to the
## barometric level. Refused (below 400 ft), the autopilot lets go and lights AUTO PLT.
func f15_ap_radar(ft: float) -> void:
	if not _sixdof or flight == null:
		return
	f15_coupled = false
	if ft < 0.0:
		flight.f15_ap(0, 0.0)
		_ap_1998_to(1)
		return
	_ap_1998_to(0)
	if not flight.f15_ap(3 if ft == 0.0 else 4, ft):
		flight.f15_ap(0, 0.0)
		f15_auto_plt = true
	else:
		f15_auto_plt = false


## The player's autopilot set to `m` (off, level, NAV) with no A key cycle, which would pass through NAV and move the
## throttle; only leaving NAV gives the throttle back.
func _ap_1998_to(m: int) -> void:
	if autopilot == null or autopilot.mode == m or player_damage.flags[6] or (m != 0 and flight.state().on_ground):
		return
	var nav: bool = autopilot.mode == 2
	autopilot._engage(m)
	if nav:
		autopilot._resync_throttle()


## Each frame on the F-15I (cockpit3d.gd ap_inputs): the paddle, a steer mode changed while coupled, and the coupled
## steering to the HSI's course. A mode that does not couple (ILS), or a TACAN lost, leaves heading hold (inferred).
func f15_ap_frame() -> void:
	var on: bool = flight.f15_ap_on()
	var old: bool = autopilot != null and autopilot.mode != 0
	if on and old:  # the A key's: the 1998 loops take over
		flight.f15_ap(0, 0.0)
		on = false
	if ap_paddle and (on or old):
		flight.f15_ap(0, 0.0)
		_ap_1998_to(0)
		on = false
		old = false
		f15_auto_plt = true
	f15_coupled = f15_coupled and on
	flight.set_ap_panel(ap_paddle, ap_disc, refuel_door, -1.0, -1.0)
	var steer: int = cockpit.hsi_mode  # 0 TCN, 2 GT, 4 NAV, else ILS
	# TCN or GT picked while the NAV mode flies couples it; the A key's own cycle and a NAV approach are left alone.
	var picked := steer != _f15_steer and steer in [0, 2]
	_f15_steer = steer
	if picked and old and autopilot.mode == 2:
		_on_autopilot(2)
		return
	if not f15_coupled:
		return
	if steer == 4:
		_on_autopilot(2)
		return
	var north := float(cockpit.state.get("north", 0.0))
	var bearing := -1.0
	var lost := steer != 0 and steer != 2
	if steer == 0 and cockpit.ufc != null:
		var tcn: Dictionary = cockpit.ufc.tacan(cockpit.ufc_nav())
		lost = tcn.is_empty() or bool(tcn.get("aa", false))
		if not lost:
			bearing = fposmod(float(tcn.bearing) - north, 360.0)
	if lost:
		f15_coupled = false
		flight.f15_ap(1, 0.0)
		return
	flight.f15_ap_steer(fposmod(cockpit.hsi_crs - north, 360.0), bearing)


## Ours, Modern IAF's air refuelling (modern-iaf/docs/research/air-refuelling.md §8): the player's refuelling door
## open (command 296: the F-16's AIR REFUEL switch, the F-35I's door), the A/R disconnect pressed since the tanker's
## last frame (command 297), and the flight's tanker (shared/ai/tanker.gd; null: none on this flight).
var refuel_door := false
var ar_disconnect := false
var tanker: Node = null


## The player's jet's receptacle (forward, right, up m from its centre: its aircraft definition's `receptacle`), INF
## for a jet without one.
func receptacle() -> Vector3:
	var r: Array = Settings.airframe(player.get("type", 0)).get("receptacle", []) if not player.is_empty() else []
	if r.size() != 3:
		return Vector3.INF
	# Read off the model: from the flight model's c.g. it lies as far further forward as the model is drawn ahead.
	var ahead: float = -aircraft.position.z if aircraft != null else 0.0
	return Vector3(float(r[0]) + ahead, float(r[1]), float(r[2]))


## The jet has the F-16's autopilot switches: the 6-DoF and the F-16's 3D cockpit (the original model's F-16 cockpit
## keeps its switches as moving parts).
func _ap_switches() -> bool:
	return _sixdof and flight != null and cockpit_3d != null and cockpit_3d.switches.has(cockpit_3d.AP_PITCH)


## The autopilot's PITCH (`axis` 0) or ROLL (1) switch moved to `pos` (IafFlight.set_ap_switch); a PITCH switch that
## will not stay engaged drops back to A/P OFF (the 1998 game's console line says why; Modern IAF shows only
## the switch, Settings.cockpit_notes).
func set_ap_switch(axis: int, pos: int) -> void:
	if not _ap_switches():
		return
	cockpit_3d.ap_inputs(self)  # a key's TRIM/AP DISC or paddle this frame counts
	var why: String = flight.set_ap_switch(axis, clampi(pos, -1, 1))
	var at := int(flight.ap_state().get(["pitch", "roll"][clampi(axis, 0, 1)], 0))
	var names: Array = [["ATT HOLD", "A/P OFF", "ALT HOLD"], ["STRG SEL", "ATT HOLD", "HDG SEL"]][clampi(axis, 0, 1)]
	if why != "":
		_cockpit_note("A/P OFF: " + why)  # the switch springs back
	else:
		_cockpit_note(["PITCH ", "ROLL "][clampi(axis, 0, 1)] + names[at + 1])


## The speed brakes are out: the 6-DoF's with the SPD BRK switch; else the brake key's (the original model and the
## 1998 game's table: one control).
func speed_brake_out() -> bool:
	return _speed_brake_deg > 1.0 if _own_keys_in_table and _sixdof else brakes


var _eo_pan := Vector2i.ZERO


func _read_controls(delta: float) -> void:
	if ejected:
		stick = EJECT_STICK
		rudder = 0.0
		return
	if fatal_hit:
		return  # control mode 0: the keys no longer move the stick
	# Table records: roll GEV 2 x = p1, pitch GEV 3 y = p2, rudder GEV 10 x = p1, all ±100; the release
	# records send 0. Original y +100 (Up arrow, "Pitch up") = our stick forward (−1).
	for i in _held_records:
		var now_held: bool = keys.held(i, Settings.key_bindings)
		# Ours: a switch on a plain key starts by its own key going down, never by a modifier let go over it
		# (Shift + B, the speed brakes' close, let go Shift first must not open them on B; Shift + W and the brakes).
		if (
			(int(keys.records[i].press[0]) == 17 or int(keys.records[i].press[0]) >= 206)
			and (keys.key_of(i, Settings.key_bindings) >> 16) & 0xff == 0
		):
			var cap: bool = keys.cap_down(i, Settings.key_bindings)
			if now_held and not _key_was_held.get(i, false) and _cap_was_down.get(i, false):
				now_held = false
			_cap_was_down[i] = cap
		if now_held == _key_was_held.get(i, false):
			continue
		_key_was_held[i] = now_held
		var cmd: Array = keys.records[i].press if now_held else keys.records[i].release
		if not Joystick.drops_key(int(cmd[0])):  # the stick / rudder keys while that axis is used
			_apply_held(i, cmd)
	for e in Joystick.poll():
		_joy_event(e)
	if _pedal_key != null:
		rudder = move_toward(rudder, _pedal_key, delta / (PEDAL_CENTRE_S if _pedal_key == 0.0 else PEDAL_RAMP_S))
		if rudder == _pedal_key:
			_pedal_key = null
	if scripted_stick != null:
		# A held test stick acts like a joystick: within ±51 % the autopilot keeps the stick. It takes the stick and
		# the rudder only: the switches below are read as in any flight (until 3 Dec 2026 it returned here, and the
		# start-up film's SPD BRK switch went unread).
		if autopilot == null or autopilot.stick_event(scripted_stick):
			stick = scripted_stick
		if scripted_rudder != null:
			rudder = scripted_rudder
	# Ours: the roll trim, from the throttle rocker (Devices page) and Alt + Left / Right (docs/controls.md); held
	# still while the autopilot flies (it ignores the trim, so a change would land all at once when it lets go).
	var trim := Joystick.rocker()
	var alt := (
		Input.is_key_pressed(KEY_ALT) and not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_SHIFT)
	)
	if _own_keys_in_table:
		trim += _trim_key
	elif alt:
		trim += float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var ap_on: bool = autopilot != null and autopilot.mode != 0
	if trim != 0.0 and flight != null and not ap_on:
		flight.trim_roll(trim, delta)
	if _pitch_trim_key != 0.0 and flight != null and not ap_on:
		flight.trim_pitch(_pitch_trim_key, delta)
	# Ours, the 6-DoF only (the original model has neither; modern-iaf/docs/flight-model.md §9.11): Alt + M held is the
	# MANUAL PITCH override, Alt + S flips the STORES CONFIG switch CAT I / CAT III. With the keys in the table
	# (_own_keys_in_table) their records' keys do it, and the SPD BRK switch works the speed brakes (not while they
	# are damaged, flag 5: they stay where they are).
	if flight == null:
		return
	if _own_keys_in_table:
		mpo_on = mpo or _mpo_key
		if _sixdof:
			_speed_brake_deg = flight.set_speed_brake_switch(0 if player_damage.flags[5] else speed_brake_sw)
	else:
		var s_down := alt and Input.is_key_pressed(KEY_S)
		if s_down and not _cat3_key:
			cat3 = not cat3
		_cat3_key = s_down
		mpo_on = mpo or (alt and Input.is_key_pressed(KEY_M))
	flight.set_fcs_switches(mpo_on, cat3)
	if _sixdof and weapons != null and weapons.stores != null:
		flight.set_load_category(weapons.stores.loading_category())
		flight.set_load(weapons.stores.types())


## One event of the joystick poller (FUN_004df560): GEV 1 stick (x, y ±100; unrounded in Modern IAF),
## 9 throttle (0..100), 10 rudder, 22 the hat's snap views. Original y +100 (stick pushed) = our stick forward (−1).
func _joy_event(e: Array) -> void:
	match int(e[0]):
		1:
			var v := Vector2(e[1], -e[2]) * 0.01
			if Joystick.stick_mixed():  # the axis with no role keeps its keys' value
				var kb: Vector2 = autopilot.kb_stick if autopilot != null else stick
				if Joystick.stick_axis_used(0):
					v.y = kb.y
				else:
					v.x = kb.x
			if autopilot == null or autopilot.stick_event(v, false):
				stick = v
		9:
			_command(e)
		10:
			_apply_held(-1, e)
		22:
			_snap_command(int(e[1]), int(e[2]))


## One stick / rudder key event. The keys rewrite roll / pitch into one stick event with the other axis's
## last value; the autopilot may drop it or go off (shared/controls/autopilot.gd).
func _apply_held(i: int, cmd: Array) -> void:
	var kb: Vector2 = autopilot.kb_stick if autopilot != null else stick
	match int(cmd[0]):
		206, 230, 231, 293:
			_switch_key(cmd)  # ours: the SPD BRK switch, the roll trim, MPO, the paddle (Modern IAF's keys.json)
			if int(cmd[1]) != 0 and sounds != null:
				switch_click(cmd, sounds.played.size())  # on the press: MPO's (switch_sound)
			return
		17:
			_command(cmd)  # ours: the wheel brakes held (Modern IAF's keys.json)
			return
		139, 140:
			# EO pan (FUN_004e0b80): 0x8b x / 0x8c y become 0x8a(x, y) with the other axis's last value
			# (their own store DAT_008338f8 / 0x8338fc).
			if int(cmd[0]) == 139:
				_eo_pan.x = int(cmd[1])
			else:
				_eo_pan.y = int(cmd[2])
			if weapons != null:
				weapons.eo_pan(_eo_pan.x, _eo_pan.y)
			return
		2:
			kb.x = clampf(cmd[1] * 0.01, -1.0, 1.0)
		3:
			kb.y = clampf(-cmd[2] * 0.01, -1.0, 1.0)
		10:
			var r := clampf(cmd[1] * 0.01, -1.0, 1.0)
			_pedal_key = r if _sixdof and i >= 0 else null
			if _pedal_key == null:
				rudder = r
			if autopilot != null:
				autopilot.rudder_event(r)
			return
	if int(cmd[0]) in [2, 3] and Joystick.stick_mixed():  # the other axis stays the joystick's
		if Joystick.stick_axis_used(0):
			kb.x = Joystick.last_x * 0.01
		else:
			kb.y = -Joystick.last_y * 0.01
	if autopilot == null or autopilot.stick_event(kb):
		stick = kb


## The mission's landed handler (FUN_00440f90, called by the flight model at each gear-down touchdown that
## passes the landing check; v1.1 re-arms it at lift-off, so every landing counts, docs/flight-model.md
## §15.6.2): the player's wingman (getWingman FUN_005bcb90) goes to the route's last waypoint
## (FUN_00440e90 on the wingman's brain, docs/ai.md §7.2); the player's own NAV is not touched.
## WayptReport (docs/radio.md §4): the player's waypoint sequencing moved on to waypoint `wp`.
func waypoint_passed(wp: int) -> void:
	if runtime != null:
		radio.waypoint_passed(runtime.player_entity(), wp)


func _on_landed() -> void:
	radio.landed = true  # brain +0xe0 (the tower's "landed" test)
	if ai != null and runtime != null:
		ai.landed_handler(runtime.player_entity())


# --- ejection -----------------------------------------------------------------------------------


## "Eject (x3)" (command 18, FUN_00548330): three presses, each less than 1 s after the previous one.
## Nothing is shown or said per press.
func _eject_key() -> void:
	if ejected or crashed or not _can_eject():
		return
	if flight != null and flight.switch("seat_arm") == 0:
		var key: String = keys.record_key_name(325, Settings.key_bindings)
		_cockpit_note("The seat's safety lever is LOCKED (%s)" % key)
		return
	var now := _sim_time
	if now - _eject_last >= EJECT_KEY_WINDOW:
		_eject_count = 1
		_eject_last = now
	else:
		_eject_count += 1
		if _eject_count >= 3:
			_eject_count = 0
			_eject_last = 0.0
			_eject()
		else:
			_eject_last = now


## FUN_005485a0's first test: the player still flies the jet (control mode 3) or it is fatally hit (state 3); never
## after it exploded in the air (state 4 / 5, control 0). Without a mission: not after the jet is gone.
func _can_eject() -> bool:
	var p: Dictionary = runtime.player_entity() if runtime != null else {}
	if p.is_empty():
		return not jet_gone
	return int(p.state) == 3 or int(p.control) == 3


## FUN_005485a0: engine off, stick fixed, controls ignored; the jet flies on until it crashes. The
## mission counts the player as lost at once (debrief 5 s later; Modern IAF: _eject_seen). Low (short ejection): no seat
## flight or camera, straight to the end (the original jumps to its in-flight TSD, not built here).
func _eject() -> void:
	ejected = true
	if cockpit.mpd != null and cockpit.ufc != null:  # ours: the F-15I's IFF zeroized, EMERG with a mode on (TO p. 1-122)
		cockpit.ufc.f15_iff_switch("eject", 1)
	if flight != null:
		flight.ap_player_mode(0, 0)  # FM motion 0xf (0): the autopilot loop stops (the lamp is not touched)
	_eject_t0 = _sim_time
	print("player ejected")
	var st: Dictionary = flight.state() if flight != null else {}
	if flight != null:
		flight.set_engine_on(false)
	var ground = scene_ground(rig.position)
	var agl: float = rig.position.y - ground if ground != null else 1.0e9
	var roll: float = absf(float(st.get("roll", 0.0)))
	eject_short = agl < EJECT_LOW or (agl < EJECT_LOW_INVERTED and roll > 90.0)
	if aircraft != null:
		aircraft.ejected = true
	if runtime != null:
		runtime.player_ejected()
	if Settings.eject_ends_sortie():
		# IAF 2026: the sortie ends here; the training run (Settings.flight_addon) ends the mission on the event.
		sounds.silence()
		_log_event(_log_st, {"event": "eject", "short": eject_short})
		eject_short = false  # the view stays outside on the seat and the jet (no FlyTSD)
	if eject_short:
		if aircraft != null:
			aircraft.canopy_gone = true
		# Game event 0x7f at t0 (docs/mission-runtime.md §5.4): the flight view closes into the FlyTSD (the sim
		# freezes, event 0x75); rule 1's event 0x82 (the debrief) comes 5 s of sim time later, i.e. after the
		# player leaves the FlyTSD (UNCERTAIN: how the two interact in the original). Without a mission: the end.
		if runtime != null:
			_open_front_end("flytsd")
		else:
			_end_flight(false)
		return
	# Fly-by view on the jet (docs/mission-runtime.md §5.4): {1500, 900, −200, −10°, ·, 120°}, scale 2,
	# RandomFlyby; the parachuter's at t0 + ParachuterFlyBy (5 s) in _eject_update.
	views.snap = null
	views.set_orbit(rig, [1500.0, 900.0, -200.0, deg_to_rad(-10.0), 0.0, deg_to_rad(120.0)], 2.0, Views.FLYBY, true)
	if runtime == null:
		get_tree().create_timer(5.0, false).timeout.connect(func(): mission_over(false))


## Ours, Modern IAF: nothing of an ejection is left to see: the player's parachute opened, its kit came down and the
## pilot hung under it (IafMissionRules.eject_end). Always true without an ejection and in the original game.
func _eject_seen() -> bool:
	if not ejected or not Settings.eject_ends_sortie():
		return true
	var open := -1.0
	for pc in _parachuters:
		if pc.node == _chute:
			open = pc.t0 - _eject_t0
	return _sim_time - _eject_t0 >= IafMissionRules.eject_end(open, KIT_WAIT + KIT_FALL)


## The canopy `ticks` throw ticks further up, gone past the top.
func _throw_canopy(ticks: float) -> void:
	if aircraft != null and not aircraft.canopy_gone:
		aircraft.canopy_offset += EJECT_STEP * ticks
		aircraft.canopy_gone = aircraft.canopy_offset.y > EJECT_TOP


## Per frame after a full ejection: the 0.05 s throw ticks, the seat, the parachuter and the radio.
func _eject_update(delta: float) -> void:
	if eject_short:
		return
	var t := _sim_time - _eject_t0
	_eject_ticks += delta
	while _eject_ticks >= EJECT_TICK:
		_eject_ticks -= EJECT_TICK
		_throw_canopy(1.0)
		for seat in _seats.duplicate():
			seat.offset += EJECT_STEP
			if seat.offset.y > EJECT_TOP:
				_spawn_parachuter(to_local(seat.node.global_position), seat.part)
				seat.node.queue_free()
				_seats.erase(seat)
	for part: String in ["pilot", "pilotB"]:
		if part in _seats_thrown or t < EJECT_SEAT_DELAY + (_front_seat_delay() if part == "pilot" else 0.0):
			continue
		_seats_thrown.append(part)
		if aircraft != null and aircraft.part_node(part) == null and part == "pilotB":
			continue
		var node := _load_eject_model("ejecta", part)
		if node != null:
			_seats.append({"node": node, "part": part, "offset": Vector3.ZERO})
	for seat in _seats:
		var pilot: Node3D = aircraft.part_node(seat.part) if aircraft != null else null
		var base: Vector3 = pilot.global_position if pilot != null else rig.global_position
		seat.node.global_transform = Transform3D(
			rig.global_basis.orthonormalized(), base + rig.global_basis.orthonormalized() * seat.offset
		)
	if t >= EJECT_CHUTE_VIEW and not _chute_view_done and _chute != null:
		_chute_view_done = true
		views.set_orbit(_chute, [1000.0, 600.0, 200.0, 4.014257, 0.0, 2.792527], 2.0, Views.FLYBY, true)
	if t >= EJECT_RADIO and not _eject_radio_done:
		_eject_radio_done = true
		if runtime != null:
			radio.ejected(runtime.player_entity())  # EjectReport: "<callsign> ejected" (docs/radio.md §4)


## Ours, Modern IAF: the front seat's delay after the rear's in a dual ejection (s; the definition's
## `front_seat_delay`). 0 in the original game, whose seats leave together.
func _front_seat_delay() -> float:
	return 0.0 if Settings.original_art() else float(Settings.airframe(player.type).get("front_seat_delay", 0.0))


## The cabin's air on the crew (IafFlight.cabin, modern-iaf/docs/cockpit.md §5.14; nothing on a jet without it): hypoxia
## darkens the view, the jettisoned canopy goes up as an ejection's, and what the crew would feel is said in one line.
var _cabin_said := ""


func _cabin_air(delta: float) -> void:
	var s: Dictionary = flight.cabin() if flight != null else {}
	g_effects.hypoxia = float(s.get("hypoxia", 0.0))  # 0 on a jet without it: a Fly into another jet resets it
	g_effects.smoke = float(s.get("smoke", 0.0)) if cockpit_3d != null and views.cockpit_like() else 0.0
	g_effects.night = cockpit.night
	if bool(s.get("canopy_off", false)):
		if aircraft != null and not ejected:
			aircraft.canopy_off = true
			_throw_canopy(delta / EJECT_TICK)
		if cockpit_3d != null:
			cockpit_3d.jettison_canopy()
		var frame := own_bc.find_child("Canopy", true, false) as Node3D if is_instance_valid(own_bc) else null
		if frame != null:  # the F-16's cut model's
			frame.visible = false
	var felt := String(s.get("cabin_felt", ""))
	if felt != _cabin_said:
		_cabin_said = felt
		if felt != "":
			_cockpit_note("The cockpit is " + felt)


## The parachuters fall on, also after a Fly into another jet.
func _chutes_update() -> void:
	for pc in _parachuters:
		var ct: float = _sim_time - pc.t0
		var w: Vector3 = pc.p0 + CHUTE_V0 * ct + 0.5 * CHUTE_ACCEL * ct * ct
		var pos := world_to_scene(w)
		var g = scene_ground(pos)
		if g == null or pos.y - g > CHUTE_STOP_AGL:
			pc.node.position = pos
			pc.node.basis = chute_turn(pc, _sim_time)


## A parachuter's attitude at `now`, its swing's ticks run (`pc`: chute_start's fields).
static func chute_turn(pc: Dictionary, now: float) -> Basis:
	while now >= pc.next:
		chute_swing(pc, pc.next)
		pc.next += CHUTE_TICK
	var a: Vector3 = pc.ang + pc.omega * (now - pc.tb)
	return Basis.from_euler(Vector3(deg_to_rad(a.x), deg_to_rad(-a.z), deg_to_rad(-a.y)), EULER_ORDER_YXZ)


## The swing of a parachute that opens at `now` (FUN_00549700 / FUN_0054a250): attitude (pitch, roll, heading) in
## degrees, its rate, the time it was re-based, the next tick (now + 0.2 s) and the previous tick (+0xbc, 0 at the
## set-up FUN_005493d0).
static func chute_start(now: float) -> Dictionary:
	return {"ang": CHUTE_ANGLES, "omega": Vector3.ZERO, "tb": now, "next": now + CHUTE_TICK, "last": 0.0}


func _spawn_parachuter(at: Vector3, part: String) -> void:
	var node := _load_eject_model("ejectb", part)
	if node == null:
		return
	node.position = at
	var pc := {"node": node, "t0": _sim_time, "p0": scene_to_world(at)}
	pc.merge(chute_start(_sim_time))
	_parachuters.append(pc)
	if _chute == null and part == "pilot":
		_chute = node


## Ours, Modern IAF's thrown seat: a copy of the jet's crew `part` (its exterior's, at the jet's scale); under the
## parachute (`chute`) the pilot hanging in the harness, the canopy of the jet's seat (its definition's `parachute`,
## else the ACES II's C-9) with its lines and risers, and the survival kit let down on its line (TO 1F-15E-1: the kit
## drops after the parachute opens; KIT_DROP inferred), all of CHUTE_MODEL (tools/ground_kit/parachute.py). Null when
## the jet has no such part.
const CHUTE_MODEL := "res://shared/extra/models/parachute/parachute.glb"
const CANOPIES := ["c9", "igq6000"]
const KIT_DROP := 4.0
## The kit leaves this long after the parachute opens and falls this long (s).
const KIT_WAIT := 1.0
const KIT_FALL := 1.0
## The daylight a canopy's cloth lets through, seen from under it (inferred).
const CLOTH_GLOW := Color(0.45, 0.45, 0.45)
## The hanging pilot's head, helmet and mask are not drawn for a camera this near (m), one at the pilot's own eyes.
const HEAD_NEAR := 0.5


## `jet` is the model thrown from, of type `type`: the player's, or an AI jet's (crew_ejections.gd).
func _own_seat(chute: bool, part: String, jet: Node3D, type: int) -> Node3D:
	var crew: Node3D = jet.part_node(part) if jet != null else null
	if crew == null:
		return null
	var node := Node3D.new()
	node.name = "ejectb" if chute else "ejecta"
	if chute:
		var own: Node3D = Gltf.instance(Gltf.model(CHUTE_MODEL))
		node.add_child(own)
		var canopy := String(Settings.airframe(type).get("parachute", CANOPIES[0]))
		for c: String in CANOPIES:
			var cloth: MeshInstance3D = own.find_child(c, true, false)
			cloth.visible = c == canopy
			var m: StandardMaterial3D = cloth.mesh.surface_get_material(0)
			m.backlight_enabled = true
			m.backlight = CLOTH_GLOW
		var head: GeometryInstance3D = own.find_child("pilot_head", true, false)
		head.visibility_range_begin = HEAD_NEAR
		var kit: Node3D = own.find_child("survival_kit", true, false)
		var line: Node3D = own.find_child("kit_line", true, false)
		line.scale.y = 0.01
		var tw := node.create_tween()
		tw.tween_interval(KIT_WAIT)
		tw.tween_property(kit, "position:y", -KIT_DROP, KIT_FALL)
		tw.parallel().tween_property(line, "scale:y", KIT_DROP, KIT_FALL)
	else:
		var copy := crew.duplicate() as Node3D
		copy.transform = Transform3D(crew.global_basis.orthonormalized().inverse() * crew.global_basis, Vector3.ZERO)
		copy.visible = true
		node.add_child(copy)
	add_child(node)
	return node


## CMParachuteUpdateEvent (FUN_0054a250) at tick time `t`: the attitude is re-based at t, then it turns at
## (−20·sin pitch, −40·sin roll, 0) °/s (0x60c978, 0x60c974) until the next tick, or not at all when the previous
## tick is more than 0.4 s back (0x60c980; so the first tick, after +0xbc = 0, keeps it still). Each angle settles
## back to level (dθ/dt = −k·sin θ); the 0.2 s steps are the original's.
static func chute_swing(pc: Dictionary, t: float) -> void:
	pc.ang += pc.omega * (t - pc.tb)
	pc.tb = t
	var rate := Vector3(-20.0 * sin(deg_to_rad(pc.ang.x)), -40.0 * sin(deg_to_rad(pc.ang.y)), 0.0)
	pc.omega = rate if t - pc.last <= CHUTE_SWING_GAP else Vector3.ZERO
	pc.last = t


## The seat (pilot on chair) and the parachuter models from the converted objects (Pilot\ejectA, ejectB). Ours,
## Modern IAF (none of the original's objects): the jet's own crew `part` (_own_seat).
func _load_eject_model(name: String, part: String) -> Node3D:
	if not Settings.original_art():
		return _own_seat(name == "ejectb", part, aircraft, player.type)
	var model = Gltf.open(Settings.converted("objects/pilot/%s/%s.gltf" % [name, name]))
	if model == null:
		return null
	var node: Node3D = Gltf.instance(model)
	node.name = name
	add_child(node)
	return node
