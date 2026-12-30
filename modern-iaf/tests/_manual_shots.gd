# Dev helper (not run by tools/test.sh): the manuals' cockpit pictures (modern-iaf/docs/manuals.md §4). For each cockpit
# of
# modern-iaf/manuals/shots.json (its cold start-up mission, 2 s after the start, the pilot's body and the game's
# overlays hidden) and each shot, the head turns to the shot's controls, as close as shows them all inside the
# picture's middle (a procedure's pictures, the stick's, the throttle's; the stick and the throttle hidden in the
# others'). A panel's picture (p_<panel>) is taken square
# from in front of the panel instead, what stands before the panel cut away, the battery on and every lamp lit (the
# lamp test), so every control and legend shows. The marks are projected through the camera that took the picture.
# pictures/<cockpit>/<shot>.jpg, and pictures/<cockpit>/marks.json: each control's box in its picture
# ([x0, y0, x1, y1], parts of the picture's width and height). The Typst build draws the numbers and arrows from the
# boxes. Chapter 1's pictures come from the cockpit's systems.json: p_<panel> with a box for every row, overview_<area>
# with a box for every panel. SHOT_JETS: only these jets (comma-separated). SHOT_ONLY: only the shots whose name
# starts with one of these (p_,overview). SHOT_OUT: another folder than modern-iaf/manuals/pictures.
# SHOT_NO_EXTERIOR=1 (the F-16's pictures): the own jet's exterior model (the cut model seen past the cockpit,
# `own_bc`) hidden, so a picture holds only our 3D cockpit, the sky and the terrain.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <t> \
#     --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_manual_shots.gd
extends "res://tests/_switch_shot.gd"

## The zooms tried, closest first (cockpit.gd view_3d_focal: 1 the true size, 2 the narrow view, 0.6 the wide one).
const ZOOMS := [1.3, 1.0, 0.8, 0.6]
## The part of the picture the controls may span at a zoom.
const SPAN := 0.6
## The saved picture's width (px).
const WIDTH := 1600
## Its own: a picture the build prints a small part of (run with a window as wide: --resolution 1500x1760 for the
## F-15C's and the F-35I's, 2560x1440 for the F-15I's).
const WIDTH_OF := {
	"f16/overview_all": 2560,
	"f16/p_hud": 2560,
	"f15c/overview_all": 1500,
	"f15i/overview_all": 2560,
	"f35i/overview_all": 1500
}
## A shot's head off the seat's eye (views.gd lean: m, x right, y up, z aft; "<cockpit>/<shot>": one cockpit's): the
## stick from its side, the whole cockpit from as high and far back as the head goes.
const LEAN := {
	"f35i/p_lights": Vector3(-0.12, 0.0, 0.0),  # past the right front panel, which hides ENG FIRE's end
	"f15c/p_stick": Vector3(-0.26, -0.06, -0.04),  # from the left: the trigger and the paddle ahead of the stem
	"f15i/p_stick": Vector3(-0.26, -0.06, -0.04),
	"p_stick": Vector3(-0.15, 0.1, 0.1),
	"f35i/p_stick": Vector3(-0.07, 0.17, 0.14),  # from above: the STICK ACTIVE lever clear of the grip's shelf
	"overview_all": Vector3(0.0, 0.1, 0.1),
}
## The whole cockpit's picture (overview_all): the view's height (degrees), wider than the game's widest view.
const ALL_FOV := 110.0
## The whole cockpit's picture looks this far (rad) above the panels' middle, so the front panel's top is in it.
const ALL_UP := 0.25
## The shots taken with a lamp at the eye: the stick's grip is the cockpit's one dark part that takes light (the
## panels glow by themselves, cockpit3d.gd _lighting).
const LAMP := ["p_stick"]

## The panels' pictures taken from the pilot's eye: parts that are no flat panel.
const EYE := [
	"p_stick",
	"p_throttle",
	"p_hud",
	"p_ded",
	"p_canopy",
	"f15c/p_radar_scope",
	"f15c/p_warning_scope",
	"f15c/p_standby",
	"f15c/p_starter",
	"f15c/p_gear",
	"f15c/p_canopy_jett",
	"f15i/p_gear",
	"f15i/canopy",
	"f35i/canopy",
	"f35i/p_lights",
	"f15i/p_canopy_jett",
	"f15i/p_emer_vent",
	"f15i/p_left_wall",
	"f15i/p_left_wall_aft",
]
## The jets whose procedures' pictures are square too, their marks made as the F-15I's (_clear_legends, MARK_ON).
const SQUARE_JETS := ["f15i", "f35i", "f16"]
## Rows of several parts pointed at on their first part: the middle of them all is bare panel.
const FIRST_PART := ["AERP_1", "HUD_AA"]
## The pictures taken with the jet running (the developer's start), so its displays and gauges show what they show in
## flight; the others show the cold jet of the procedures.
const RUNNING := [
	"f16/overview_all",
	"f16/p_twp",
	"f16/p_ded",
	"f16/p_mfd_left",
	"f16/p_mfd_right",
	"f16/p_flight_inst",
	"f16/p_engine_inst",
	"f16/p_right_aux",
	"f16/p_misc",
	"f16/p_hud",
	"f16/p_icp",
	"f16/p_eyebrow_left",
	"f16/p_eyebrow_right",
	"f16/master_arm",
	"f16/master_caution",
	"f16/sym",
	"f15c/overview_all",
	"f15c/p_radar_scope",
	"f15c/p_warning_scope",
	"f15c/p_mpcd",
	"f15c/p_ufcd",
	"f15i/avionics",
	"f15i/overview_all",
	"f15i/p_displays",
	"f15i/p_standby",
	"f15i/p_right_instruments",
	"f35i/overview_all",
	"f35i/p_display",
	"f35i/p_front",
]
## A picture from a place of its own, no head's: [the camera in the cockpit model (its units), its pitch, its view
## (degrees), how near it draws (model units)]. The whole F-15 cockpit from over the seat's back, which is cut away, so
## the canopy bow and the consoles' aft ends are in it too.
const PLACE := {
	"f16/overview_all": [Vector3(0.0, 1.45, -2.9), -70.0, 66.0, 0.45],
	"f15c/overview_all": [Vector3(0.0, 1.39, -5.16), -48.0, 73.0, 0.45],
	"f15i/overview_all": [Vector3(0.0, 1.47, -4.98), -45.0, 60.0, 0.47],
	"f35i/overview_all": [Vector3(0.0, 1.3, -4.93), -52.0, 62.0, 0.35],
	"f15i/p_throttle": [Vector3(-0.15, 1.06, -5.2), -41.0, 32.0, 0.03],
	"f15c/p_seat": [Vector3(-0.08, 1.127, -5.381), -62.0, 40.0, 0.04],  # both handles, the safety lever behind the left
	"f15i/p_seat": [Vector3(-0.08, 1.127, -5.381), -62.0, 40.0, 0.04],
	"f35i/start_panel": [Vector3(-0.17, 1.04, -4.95), -69.0, 40.0, 0.06],
	"f35i/p_start_panel": [Vector3(-0.17, 1.04, -4.95), -69.0, 40.0, 0.06],
	"f35i/engine": [Vector3(-0.17, 1.02, -5.04), -68.0, 40.0, 0.04],
	"f35i/p_engine_panel": [Vector3(-0.17, 1.04, -5.03), -66.0, 42.0, 0.04],
	"f35i/fcs_reset": [Vector3(-0.18, 1.0, -5.23), -60.0, 40.0, 0.04],
	"f35i/p_fcs_reset": [Vector3(-0.18, 1.0, -5.23), -60.0, 40.0, 0.04],
	"f35i/seat": [Vector3(-0.09, 0.96, -5.14), -62.0, 40.0, 0.04],
	"f35i/p_mdc": [Vector3(0.19, 1.04, -5.0), -64.0, 40.0, 0.04],
}
## The control an overview's arrow points at, where the one nearest to the panel's middle is not the plainest to see.
const TIP := {
	"f16/lamp_stby_gains_0": "lamp_stby_gains_2",
	"f16/lamp_ecm_panel_9": "lamp_ecm_panel_9",
	"f16/lamp_eyebrow_blank_1": "lamp_eyebrow_blank_1",
	"f16/lamp_avtr_0": "lamp_avtr_1",
	"f16/ASI_bug-left": "ASI_bug-left",
	"f15c/warning_scope": "MPD_R",
	"f15c/flight_instruments": "HSI_CARD",
	"f15c/caution": "caution_1_6",
	"f15c/compass": "BAZ_COMPASS_SW",
	"f15c/right_blank": "BAZ_BLANK_KNOB",
}
## What such a picture cuts out of the cockpit's shell (cockpit3d.gd _cut_shell: [from, to], m, the jet's frame): the
## F-15I's seat above its cushion, which would stand before the stick, the throttles and the consoles.
const SHELL_CUT := {"f15i/overview_all": [[-0.3, 0.12, -5.42], [0.3, 1.5, -4.9]]}
## A panel marked in the whole cockpit's picture on these controls: the middle of all of them is a bare place.
const OVERVIEW_ON := {
	"f15c": {"seat": ["SEAT_SAFETY"]},
	"f15i": {"bow": ["lamp_ar_ready"], "fittings": ["AERP_KNOB"], "seat": ["SEAT_SAFETY"]}
}
## A square picture's view (degrees): narrow, so a panel's far rows are seen as square as its near ones.
const SQUARE_FOV := 30.0
## A square picture cuts away what is nearer to the camera than this (m) before the panel's nearest marked part.
const CLEAR := 0.04
## Its own: a panel with another part of the cockpit close over it.
const CLEAR_OF := {"f15c/p_caution": 0.028, "f15i/master_arm": 0.12}
## The panels taken from the eye with their surroundings: a display fills the picture any closer.
const WIDE := [
	"f16/p_canopy",
	"f35i/p_throttle",
	"f15c/p_radar_scope",
	"f15c/p_warning_scope",
	"f15i/p_canopy",
	"f15i/p_canopy_jett"
]
## The least half height (m) a square picture shows: a panel of one switch keeps its surroundings.
const LEAST := 0.07
## Its own least half height: a panel of small controls close together, taken nearer. A jet's name: all its panels.
const LEAST_OF := {"p_hud_panel": 0.02, "f15c/p_caution": 0.028, "f15i": 0.035, "f15i/hud_brt": 0.03}
## The panel whose plane a square picture is taken on: its own marks are one control or one row, which gives none.
const PLANE_OF := {
	"f16/jfs": "p_audio",
	"f16/mpo": "p_audio",
	"f16/p_jfs": "p_audio",
	"f16/p_manual_trim": "p_flt_control",
	"f16/snsr_pwr": "p_hud_remote",
	"f16/p_snsr_pwr": "p_hud_remote",
	"f16/air_source": "p_lighting",
	"f16/p_air_cond": "p_lighting",
	"f16/p_nuclear": "p_lighting",
	"f16/p_ant_sel": "p_avionic_power",
	"f16/master_arm": "p_misc",
	"f16/gear": "p_gear",
	"f16/p_gear": "p_gear",
	"f16/p_test": "p_flt_control",
	"f16/p_flt_control": "p_flt_control",
	"f16/p_fuel": "p_flt_control",
	"f16/p_ext_lights": "p_flt_control",
	"f16/sym": "p_icp",
	"f16/p_right_aux": "p_caution",
}
## The consoles' panels whose legends read toward the nose: their picture's top is the nose.
const NOSE_UP := ["f16/p_elec", "f16/p_epu", "f16/p_avtr"]
## The part of a square picture its marks fill, and its own: a panel whose legends stand far outside its controls.
const FILL := 0.8
const FILL_OF := {
	"f16/flt_control": 0.72,  # ALT FLAPS' words above its switch
	"f16/gear": 0.5,
	"f15i/p_cas": 0.5,
	"f15i/p_misc": 0.45,
	"f15i/p_fuel": 0.5,
	"f15i/p_ext_lights": 0.45,
	"f15i/p_sensor": 0.5,
}
## The most a picture is brightened, where 2 whitens the lit legends. A jet's name: its
## procedures' pictures; "<jet>/p_": its panels'.
const GAIN := {
	"f35i": 2.0,
	"f35i/canopy": 2.5,
	"f35i/engine": 3.0,
	"f35i/overview_all": 1.6,
	"f35i/p_front": 1.4,
	"f35i/p_gear_panel": 2.8,
	"f35i/p_lights": 1.0,
	"f35i/p_mdc": 2.5,
	"f16": 1.3,
	"f16/p_": 1.3,
	"f16/p_canopy": 2.5,
	"f15i": 3.0,
	"f15i/avionics": 1.2,
	"f15i/lower_right": 1.8,
	"f15i/master_caution": 1.5,
	"f15i/hud_brt": 1.6,
	"f15i/fire_test": 1.8,
	"f15i/lamp_test": 1.6,
	"f15i/p_throttle": 1.3,
	"f15i/p_fire": 1.0,
	"f15i/p_cas": 3.0,
	"f15i/p_misc": 3.0,
	"f15i/p_fuel": 3.0,
	"f15i/p_ext_lights": 3.0,
	"f15i/p_sensor": 1.5,
	"f15i/p_ecs": 1.5,
	"f15i/p_compass": 1.5,
	"f15i/p_caution": 1.0,
	"f15i/p_displays": 1.2,
	"f15i/overview_all": 1.5,
}
## The mean brightness of a jet's procedures' pictures (the F-35I's panels' too), where not 0.3.
const MEAN_OF := {"f15i": 0.4, "f35i": 0.36}
## The part of its box ([left, top, right, bottom], parts of it) a control is marked on in its panel's picture, where a
## pointer to its middle would lie over a word or over its neighbour.
const MARK_ON := {
	"f16/p_icp": {"com1": [0.0, 0.0, 1.0, 1.0, 0.05, 0.5], "a-g": [0.9, 0.3, 1.0, 0.7], "4": [0.0, 0.3, 0.1, 0.7]},
	"f16/cmds": {"CH_50_switch": [0.0, 0.55, 1.0, 1.0]},
	"f16/p_eyebrow_left": {"master_reset": [0.76, 0.36, 0.86, 0.46]},
	"f16/p_canopy": {"CANOPY_SPIDER": [0.6, 0.4, 0.95, 0.75]},
	"f16/p_side_panel": {"CANOPY_JETT": [0.8, 0.2, 1.0, 0.8]},
	"f35i/p_lights": {"lamp_eng_fire_0": [-1.4, 0.0, -0.4, 1.0]},
	"f35i/p_throttle": {"throttle": [-0.6, -0.4, 1.4, 1.5, 0.1, 0.57]},
	"f35i/p_stick": {"side_stick": [0.0, -0.6, 1.03, 1.35, 0.7, 0.52]},  # the grip (under 0.3 wide: manual.typ)
	"f35i/p_canopy": {"DEFOG": [0.0, 0.0, 1.6, 1.0]},  # and its scale's MAX, and AUTO REC's name, whole in the picture
	"f35i/p_right_strips": {"AUTO_RECOVERY": [0.0, -0.6, 1.0, 1.0]},
	"f15c/p_stick":  # the stem, and the parts of the trigger and the paddle that show below the head and the button
	{"side_stick": [0.6, 0.6, 0.9, 0.8], "hotas_trigger": [0.0, 0.5, 0.5, 1.0], "hotas_paddle": [0.0, 0.55, 0.6, 1.0]},
	"f15i/p_stick": {"side_stick": [0.0, 0.0, 1.0, 1.0, 0.76, 0.7]},
	"f15i/p_displays": {"emis_lmt": [0.0, 0.0, 0.1, 1.0], "lamp_master_caution_0": [1.0, 0.6, 3.0, 1.0]},
	"f15i/p_right_instruments": {"FUEL_QTY_SEL": [0.0, 0.0, 1.0, 0.6]},
	"f15i/p_gear":  # the wheel beside its light's band; the NOSE light's top, over the LEFT one
	{"gear_handle": [0.05, 0.2, 0.4, 0.5, 0.07, 0.35], "lamp_gear_nose_0": [0.0, 0.0, 1.0, 1.0, 0.6, 0.15]},
	"f15i/p_canopy": {"CANOPY": [0.0, 0.0, 1.0, 1.0, 0.13, 0.9]},
	"f15i/p_jfs_panel": {"JFS_HANDLE": [0.0, 0.0, 0.4, 0.3]},
	"f15i/p_pedestal": {"EMER_BRAKE": [0.0, 0.0, 0.2, 1.0], "PEDAL_ADJ": [0.8, 0.0, 1.0, 1.0]},
	"f15i/p_sensor": {"NAV_FLIR_GAIN": [0.2, 0.0, 0.8, 0.44]},
}
## The panels whose lights stand slanted in the picture: the part of a light's box its mark is on, the light's end.
const SLANT := {
	"f16/p_eyebrow_left": [0.18, 0.72, 0.32, 0.86],
	"f16/p_eyebrow_right": [0.18, 0.14, 0.32, 0.28],
}
## The front panels that lean back so far that they would count as a console: their picture's top is the jet's up.
const FRONT := ["p_hud_panel", "p_bow", "f15i/p_pedestal"]
## The consoles' panels whose legends read toward the jet's side: their picture's top is the left.
const SIDE_UP := ["f15i/p_ground_power"]

## The throttle and the stick of the two cockpits (control-table nodes), hidden in every picture but their own, the
## whole cockpit's and one that marks them.
const HIDE := ["THROTTLE", "anim000", "throttle", "throttle_l", "side_stick"]
## A picture's own hidden parts: what stands before its marks from the seat (the canopy jettison handle before HOOK).
const HIDE_OF := {
	"f15c/p_gear": ["CANOPY_JETT"],
	"f15c/lower_left": ["CANOPY_JETT"],
	"f15c/p_right_blank": ["CANOPY"],
	"f15i/p_gear": ["CANOPY_JETT"],
	"f15i/lower_left": ["CANOPY_JETT"],
	"f15i/p_engine_control": ["CANOPY"],
	"f15i/engine_panel": ["CANOPY"],
	"f15i/anti_ice": ["CANOPY"]
}
## The panels that stand turned about their own normal to the jet's axes (the caution light panel, about 15°): the
## picture's top follows the grid of their marks, so their rows lie level in the picture.
const GRID := ["p_caution"]
## Added to that turn (degrees): a grid of columns of unlike lengths, whose spread leans.
const TILT := {"f15c/p_caution": -11.0, "f15i/p_caution": 13.0}
## The panels whose far rows the model's own side wall hides from the square view (the landing gear panel's GND JETT and
## EMER JETT, the F-15I's intercom panel's outboard column, its left wall's switches, the CONF TANK EMERG TRANS
## switch): the camera turns about the picture's top by these degrees, to look past it.
const TURN := {
	"f15c/p_fuel": 0.0,
	"f16/p_fuel": 0.0,
	"f16/p_gear": 0.0,
	"f15c/p_ext_lights": 30.0,
	"f15c/p_iff": 25.0,
	"f15c/p_right_blank": -55.0,
	"f15i/fuel": 25.0,
	"p_fuel": 25.0,
	"p_gear": 25.0,
	"p_left_wall": 40.0,
	"p_intercom": 20.0
}

var _turn := 0.0  # the next square picture's camera is turned about its top by this many degrees (TURN)
var _side_up := false  # the next square picture's top is the jet's left (SIDE_UP)
var _front := false  # the next square picture's top is the jet's up (FRONT)
var _fill := FILL  # the part of the next square picture its marks fill (FILL_OF)
var _least := LEAST  # the next square picture's least half height (LEAST_OF)
var _clear := CLEAR  # what the next square picture cuts away before its marks (CLEAR_OF)
var _nose_up := false  # the next square picture's top is the nose (NOSE_UP)
var _tilt := 0.0  # and this much more (TILT, rad)
var _grid := false  # the next square picture's top follows its marks' grid (GRID)
var _pose = null  # a square picture's camera, [Transform3D, the near plane (m)]; null the game's
var _width := WIDTH  # the next picture's width (WIDTH_OF)
var _pose_fov := SQUARE_FOV  # and its view (PLACE)
var _near := 0.05  # the game's near plane
var _fwd := Vector3.FORWARD  # the jet's nose and up, from the head at rest (a lesson starts with the head turned)
var _up := Vector3.UP
var _eye := Vector3.ZERO
var _sides := true  # a console's picture may have a side of the jet as its top
var _fov := 0.0  # the camera's view for the next pictures (_pre_draw), 0 the game's
var _cam: Camera3D
var _places := {}  # shots.json: the cockpit's marks with a place of their own
var _far := false  # the next picture starts at the zooms' true size (WIDE)
var _gain := 2.0  # the most the next picture is brightened (GAIN)
var _want := 0.3  # the mean brightness the next picture is brightened to (MEAN_OF)


func run() -> void:
	settings().show_info = false
	var kneeboard: GDScript = load("res://flight/kneeboard.gd")  # it names Settings: loaded here (base.gd)
	var dir := ProjectSettings.globalize_path("res://manuals")
	var spec: Dictionary = settings().load_json(dir.path_join("shots.json"))
	var out := OS.get_environment("SHOT_OUT")
	if out == "":
		out = dir.path_join("pictures")
	var only := OS.get_environment("SHOT_JETS").split(",", false)
	for jet in spec.jets:
		if not only.is_empty() and not jet in only:
			continue
		load("res://flight/fly.gd").start(int(spec.jets[jet].mission))
		var tv: Node = null
		await process_frame
		while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
			await process_frame
			tv = current_scene
		await create_timer(2.0).timeout
		tv.addon.ui.visible = false
		if tv.addon.kneeboard != null:
			tv.addon.kneeboard.set_raised(true)  # hidden with the overlays
		var c3d = tv.cockpit_3d
		c3d.body_off = true  # the body covers the consoles
		if OS.get_environment("SHOT_NO_EXTERIOR") != "":
			var exterior: Variant = tv.get("own_bc")  # the exterior past the cockpit; the 3D cockpit's parent
			if exterior is Node3D:
				for part in exterior.get_children():  # own_bc.visible is reset every frame: hide its children
					if part != c3d and part is Node3D:
						part.visible = false
		_cam = c3d.camera
		_pose = null
		_sides = spec.jets[jet].get("legends", "") != "nose"
		_near = _cam.near
		if not RenderingServer.frame_pre_draw.is_connected(_pre_draw):
			RenderingServer.frame_pre_draw.connect(_pre_draw)
		var marks := {}
		var marks_file := out.path_join(jet).path_join("marks.json")
		var only_shots := OS.get_environment("SHOT_ONLY")
		if only_shots != "":  # only the shots whose name starts so: the others keep their pictures and marks
			marks = settings().load_json(marks_file)
		var cockpit := String(spec.jets[jet].shots)
		var shots: Dictionary = spec.shots[cockpit].duplicate()
		# Chapter 1's pictures: one of each panel of the cockpit's systems.json with every row's parts ("p_<panel>"),
		# and one of each area with its panels ("overview_<area>": the marks are the panels' boxes).
		var systems: Dictionary = settings().load_json(dir.path_join("text/en/%s/systems.json" % cockpit))
		var areas := {}
		for p in systems.panels:
			var rows := []
			for c in p.controls:
				rows.append([c.node] if c.node in FIRST_PART else c.get("nodes", [c.node]))
			shots["p_" + p.id] = rows
			var on: Dictionary = OVERVIEW_ON.get(cockpit, {})
			areas.get_or_add("overview_all", {})[p.id] = [on[p.id]] if p.id in on else rows
		shots.merge(areas)
		var buttons: Dictionary = c3d.meta.get("buttons", {})
		_places = spec.jets[jet].get("places", {})
		var order: Array = shots.keys().filter(func(k): return not cockpit + "/" + k in RUNNING)
		order.append_array(shots.keys().filter(func(k): return cockpit + "/" + k in RUNNING))
		for shot in order:
			if only_shots != "" and not Array(only_shots.split(",")).any(func(o): return String(shot).begins_with(o)):
				continue
			if spec.jets[jet].has("only") and not shot in spec.jets[jet].only:
				continue
			var overview: bool = shots[shot] is Dictionary
			var parts := []
			var names := []
			var list: Array = shots[shot].keys() if overview else shots[shot]
			for item in list:
				# A mark's parts: a row's nodes (a panel's shot), every node of a panel (an overview).
				var nodes := []
				if overview:
					for row in shots[shot][item]:
						nodes.append_array(row)
				else:
					nodes = item if item is Array else [item]
				var found := []
				for node in nodes:
					var got := _parts(kneeboard, c3d, buttons, String(node))
					check(not got.is_empty(), "%s %s: the cockpit has %s" % [jet, shot, node])
					found.append_array(got)
				if not found.is_empty():
					parts.append(found)
					names.append(String(item if overview or not item is Array else item[0]))
			if parts.is_empty():
				continue
			var file := out.path_join(jet).path_join(String(shot) + ".jpg")
			if cockpit + "/" + shot in RUNNING and not tv.cockpit.up("mfd"):
				tv.addon.rules = {}  # a lesson would end at a start it did not ask for
				tv.addon.result = {"pass": true}
				tv._command([200, 0, 0])
				for i in 90:
					if tv.cockpit.up("mfd"):
						break
					await fly(tv, 1.0)
				if cockpit == "f15i":
					tv.cockpit.mpd.show(0, "ARMT")
					tv.cockpit.mpd.show(1, "ADI")
					tv.cockpit.mpd.show(2, "TSD")
				await fly(tv, 3.0)
			for n in [tv.cockpit.hud, tv.cockpit.hud.outer]:  # the HUD's symbols would lie over the other panels
				RenderingServer.canvas_item_set_visible(n.get_canvas_item(), shot == "p_hud")
			if cockpit + "/" + shot == "f16/p_right_aux":
				tv.addon.start_failure("hyd_a")  # the pilot fault list has a fault to show
				await fly(tv, 1.0)
			var canopy: float = tv.aircraft.canopy_open
			# Part of its marks hang on the canopy's frame: closed.
			if shot == "p_bow" or cockpit + "/" + shot in PLACE:
				tv.aircraft.canopy_open = 0.0
				await frames(10)
			# The throttle and the stick hidden: from the seat they stand before the panels beside them, and a marked
			# control behind one would not show (their own pictures and the whole cockpit's keep them).
			var panel := String(shot).begins_with("p_")
			var hidden := []
			var own := []  # the shot's own nodes: a picture never hides what it marks (the Adir's seat panel, its stick)
			for item in [] if overview else shots[shot]:
				own.append_array(item if item is Array else [item])
			var before: Array = HIDE if not overview and not shot in ["p_throttle", "p_stick"] else []
			for node in before + HIDE_OF.get(cockpit + "/" + shot, []):
				if node in own:
					continue
				var e: Array = kneeboard._part(c3d, node)
				var n3: Node3D = e[0] as Node3D if not e.is_empty() else c3d.find_child(node, true, false) as Node3D
				if n3 != null and n3.visible:
					n3.visible = false
					hidden.append(n3)
			# held: no lean key pulls it back to the seat (views.gd)
			tv.views.lean_to = LEAN.get(cockpit + "/" + shot, LEAN.get(shot, Vector3.ZERO))
			_fov = ALL_FOV if shot == "overview_all" else 0.0
			if not panel and not overview:  # a procedure's picture shows the lamps as the jet has them
				c3d.lamp_test = false
				await frames(10)
			if panel and not c3d.lamp_test:  # the panels' pictures: the battery on, every lamp lit
				tv._command([210, 1, 0])
				if cockpit in ["f15c", "f15i"]:
					tv.flight.set_switch("ext_pwr", 2)  # its battery is the ground power unit
				c3d.lamp_test = true
				await frames(10)
			# The F-15I's procedures' pictures are square too: a few controls of one panel, close.
			var square := panel or cockpit in SQUARE_JETS and not overview
			if square and not (shot in EYE or cockpit + "/" + shot in EYE):
				# The head back at the seat's eye and at rest first: the cockpit is placed about the head.
				tv.views.snap = Vector2.ZERO
				var was := Vector3.INF
				for i in 120:
					if tv.views.lean.is_equal_approx(was):
						break
					was = tv.views.lean
					await frames(2)
				await frames(4)
				_fwd = -_cam.global_basis.z  # the head at rest looks along the nose
				_up = _cam.global_basis.y
				_eye = _cam.global_position
				_grid = shot in GRID
				_tilt = deg_to_rad(TILT.get(cockpit + "/" + shot, 0.0))
				_turn = TURN.get(cockpit + "/" + shot, TURN.get(shot, 0.0))
				_front = shot in FRONT or cockpit + "/" + shot in FRONT
				_side_up = cockpit + "/" + shot in SIDE_UP
				_least = LEAST_OF.get(
					cockpit + "/" + shot, LEAST_OF.get(shot, LEAST_OF.get(cockpit, LEAST) if panel else 0.045)
				)
				_fill = FILL_OF.get(cockpit + "/" + shot, FILL)
				_clear = CLEAR_OF.get(cockpit + "/" + shot, CLEAR)
				_nose_up = cockpit + "/" + shot in NOSE_UP
				var plane := []
				for row in shots.get(PLANE_OF.get(cockpit + "/" + shot), []):
					for node in row:
						plane.append(_parts(kneeboard, c3d, buttons, String(node)))
				_pose = _square(parts, plane)
			_width = WIDTH_OF.get(cockpit + "/" + shot, WIDTH)
			_pose_fov = SQUARE_FOV
			if cockpit + "/" + shot in PLACE:
				var v: Array = PLACE[cockpit + "/" + shot]
				var m: Transform3D = (c3d.find_child("*_cockpit3d", true, false) as Node3D).global_transform
				var b := m.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(v[1]))
				_pose = [Transform3D(b, m * (v[0] as Vector3)), v[3] * m.basis.get_scale().x]
				_pose_fov = v[2]
			var shell := c3d.find_child("shell", true, false) as MeshInstance3D
			var whole: Mesh = shell.mesh if shell != null else null
			if cockpit + "/" + shot in SHELL_CUT:
				c3d._cut_shell(shell, shell.transform, SHELL_CUT[cockpit + "/" + shot])
			_far = cockpit + "/" + shot in WIDE
			_gain = GAIN.get(cockpit + "/" + shot, GAIN.get(cockpit + ("/p_" if panel else ""), 2.0))
			_want = 0.3 if panel and cockpit != "f35i" else MEAN_OF.get(cockpit, 0.3)
			marks[shot] = await _shot(tv, parts, names, file, overview or panel)
			for item in list:
				# An arrow ends on a control, not on the metal between two: one of the panel's or the row's own
				# (the F-15I's by OVERVIEW_ON and MARK_ON).
				var each := []
				for row in shots[shot][item] if overview else [item]:
					each.append_array(row if row is Array else [row])
				var name := String(item if overview or not item is Array else item[0])
				if (
					(not cockpit in SQUARE_JETS or cockpit + "/" + name in TIP)
					and (overview or panel and each.size() > 1)
					and name in marks[shot]
				):
					var rows := each.map(func(node): return _parts(kneeboard, c3d, buttons, String(node)))
					var n := each.find(TIP.get(cockpit + "/" + name))
					marks[shot][name].append_array(_tip(marks[shot][name], rows, n))
			if panel and cockpit in SQUARE_JETS:
				if not cockpit + "/" + shot in SLANT:
					_clear_legends(marks[shot])
			var on: Dictionary = MARK_ON.get(cockpit + "/" + shot, {}).duplicate()
			if cockpit + "/" + shot in SLANT:
				for n: String in marks[shot]:
					if n.begins_with("lamp_"):
						on[n] = SLANT[cockpit + "/" + shot]
			for n: String in on:
				var b: Array = marks[shot][n].duplicate()
				marks[shot][n] = range(on[n].size()).map(
					func(k: int) -> float: return snappedf(lerpf(b[k % 2], b[k % 2 + 2], on[n][k]), 0.0001)
				)
			_pose = null
			if shell != null:
				shell.mesh = whole
			tv.aircraft.canopy_open = canopy
			for n3 in hidden:
				n3.visible = true
		tv.views.lean_to = null
		_fov = 0.0
		var f := FileAccess.open(marks_file, FileAccess.WRITE)
		f.store_string(JSON.stringify(marks, "", false) + "\n")
		f.close()


## The mark of a light and of the HUD's mode buttons is its outer end, so that the pointer to it stays clear of the
## words on it; a switch guard's too, whose middle is the switch.
func _clear_legends(boxes: Dictionary) -> void:
	for n: String in boxes:
		if n == "HUD_AA" or n.get_slice("_", 0) in ["lamp", "caution", "wca"] or n.ends_with("_GUARD"):
			var b: Array = boxes[n]
			var cut := snappedf((b[2] - b[0]) * 0.85, 0.0001)
			if b[0] + b[2] < 1.0:
				b[2] -= cut
			else:
				b[0] += cut


## The parts of `node` to box: its place in shots.json, its mesh (a control's, a lamp's, a display's), the meshes under
## it (a gauge's needle), else its place (a part without a mesh), or a bezel button's place of the cockpit's `buttons`.
func _parts(kneeboard: GDScript, c3d: Node, buttons: Dictionary, node: String) -> Array:
	if node in _places:
		var at: Array = _places[node]
		var model: Node3D = c3d.find_child("*_cockpit3d", true, false)
		var spot := Node3D.new()  # it goes with the cockpit, which is placed about the head
		model.add_child(spot)
		spot.position = Vector3(at[0], at[1], at[2])
		# Half its size (m): a word on a panel, smaller than a key, or the place's own fourth number.
		spot.set_meta("half", float(at[3] if at.size() > 3 else 0.0015))
		return [spot]
	var e: Array = kneeboard._part(c3d, node)
	if not e.is_empty() and e[0] is MeshInstance3D:
		return [e[0]]
	var n: Node = c3d.find_child(node, true, false)
	if n != null:
		var meshes := n.find_children("*", "MeshInstance3D", true, false)
		return meshes if not meshes.is_empty() else ([n] if n is Node3D else [])
	if buttons.has(node):
		var b: Array = buttons[node]
		var root: Node3D = c3d.find_child("*_cockpit3d", true, false)
		return [root.global_transform * Vector3(b[0], b[1], b[2])] if root != null else []
	return []


## The world box of one of _parts' parts: a mesh's, else 12 mm (a place's own size) about a place.
func _box(part) -> AABB:
	if part is MeshInstance3D:
		return part.global_transform * part.get_aabb()
	var at: Vector3 = part.global_position if part is Node3D else part
	var half: float = part.get_meta("half", 0.006) if part is Node3D else 0.006
	return AABB(at - Vector3.ONE * half, Vector3.ONE * half * 2.0)


## The camera square in front of `parts` (per mark its parts): on the normal of the plane through the parts' middles,
## on the pilot's side, as far as shows them all in _fill of the picture; [its transform, its near plane]. The near
## plane is CLEAR before the nearest part, so the stick, a neighbour panel's edge or the sill is not drawn over them.
## `plane`: the parts that give the plane, where not the marks' own (PLANE_OF).
func _square(parts: Array, plane := []) -> Array:
	var mids := PackedVector3Array()
	var corners := PackedVector3Array()
	for mark in parts:
		for part in mark:
			corners.append_array(_points(part))
	for mark in parts if plane.is_empty() else plane:
		for part in mark:
			mids.append(_box(part).get_center())
	var c := Vector3.ZERO
	for m in mids:
		c += m / mids.size()
	# The plane's normal: the pairs' cross products, each turned to the largest one's side.
	var ref := Vector3.ZERO
	for i in mids.size():
		for j in i:
			var x := (mids[i] - c).cross(mids[j] - c)
			if x.length_squared() > ref.length_squared():
				ref = x
	var n := Vector3.ZERO
	for i in mids.size():
		for j in i:
			var x := (mids[i] - c).cross(mids[j] - c)
			n += x * signf(x.dot(ref))
	var to_eye := (_eye - c).normalized()
	var reach := 0.0
	var far := Vector3.ZERO  # the middle farthest from the centre: the line's direction when the marks span no plane
	for m in mids:
		if (m - c).length() > reach:
			reach = (m - c).length()
			far = m - c
	if ref.length() < 0.15 * reach * reach or reach < 1e-4:
		# Marks on one line (a row of switches) or one mark: across the line, on the eye's side.
		var along := far.normalized() if reach >= 1e-4 else Vector3.ZERO
		n = (to_eye - along * to_eye.dot(along)).normalized()
	else:
		n = n.normalized() * (1.0 if n.dot(to_eye) >= 0.0 else -1.0)
	# The picture's top is the pilot's own: of the jet's up, nose and two sides, the one nearest to the top of the
	# pilot's view of the panel from the seat (up on the front panels, the nose on a console ahead of the seat,
	# outboard on one beside it), as the F-16's consoles' legends are turned. A cockpit whose consoles' legends all
	# read toward the nose says so in shots.json ("legends": "nose").
	var seen := _up - to_eye * to_eye.dot(_up)
	seen -= n * n.dot(seen)
	var top := _up
	if not _sides:
		top = _fwd if absf(n.dot(_up)) >= 0.5 and not _front else _up
	else:
		for axis in [_fwd, _fwd.cross(_up), _up.cross(_fwd)]:
			if axis.dot(seen) > top.dot(seen):
				top = axis
	if _side_up:
		top = _up.cross(_fwd)
	if _nose_up:
		top = _fwd
	if not plane.is_empty():  # the marks' own middle on that plane's normal
		var span := AABB(corners[0], Vector3.ZERO)
		for p in corners:
			span = span.expand(p)
		c = span.get_center()
	n = n.rotated(top, deg_to_rad(_turn))  # the jet's own structure hides a panel's far rows from the square view (TURN)
	var basis := Basis.looking_at(-n, top)
	if _grid:
		# The marks' main axis in the picture (the grid's rows or columns), from their middles' spread; the picture is
		# turned by its angle to the nearer of the picture's two axes (under 45°).
		var sxx := 0.0
		var syy := 0.0
		var sxy := 0.0
		for m in mids:
			var d := (m - c) * basis
			sxx += d.x * d.x
			syy += d.y * d.y
			sxy += d.x * d.y
		var turn := wrapf(0.5 * atan2(2.0 * sxy, sxx - syy), -PI / 4.0, PI / 4.0)
		basis = Basis.looking_at(-n, top.rotated(n, turn + _tilt))
	var half := Vector2(_least, _least)
	var front := 0.0
	for p in corners:
		var d := (p - c) * basis  # in the camera's axes: x right, y up, z toward the camera
		half = half.max(Vector2(absf(d.x), absf(d.y)))
		front = maxf(front, d.z)
	var screen: Vector2 = _cam.get_viewport().get_visible_rect().size
	var dist := maxf(half.y, half.x * screen.y / screen.x) / (_fill * tan(deg_to_rad(SQUARE_FOV / 2.0)))
	dist = maxf(dist, front + _clear + 0.02)
	return [Transform3D(basis, c + n * dist), dist - front - _clear]


## The world points that bound one of _parts' parts in a picture: a mesh's own vertices, so a turned lever's box is
## its outline's, not its turned bounding box's (that reached over the neighbour row: the ATT/FPM switch, 19 Nov
## 2026); else its box's corners.
func _points(part) -> PackedVector3Array:
	var out := PackedVector3Array()
	if part is MeshInstance3D and part.mesh != null:
		var xf: Transform3D = part.global_transform
		for v in part.mesh.get_faces():
			out.append(xf * v)
	if out.is_empty():
		var b := _box(part)
		for k in 8:
			out.append(b.get_endpoint(k))
	return out


## Each mark's box in the picture the camera now takes: {name: [x0, y0, x1, y1]}, parts of the picture.
func _boxes(parts: Array, names: Array) -> Dictionary:
	var screen: Vector2 = _cam.get_viewport().get_visible_rect().size
	var boxes := {}
	for j in parts.size():
		var ahead: Array = parts[j].filter(func(part): return not _cam.is_position_behind(_points(part)[0]))
		if ahead.is_empty():
			ahead = parts[j]
		var r := Rect2(_cam.unproject_position(_points(ahead[0])[0]), Vector2.ZERO)
		for part in parts[j]:
			for p in _points(part):
				if _cam.is_position_behind(p):  # it projects to a mirrored place
					continue
				r = r.expand(_cam.unproject_position(p))
		boxes[names[j]] = [
			snappedf(r.position.x / screen.x, 0.0001),
			snappedf(r.position.y / screen.y, 0.0001),
			snappedf(r.end.x / screen.x, 0.0001),
			snappedf(r.end.y / screen.y, 0.0001)
		]
	return boxes


## The picture of `parts` (per name its parts, _parts) saved to `file`; {name: its box in the picture}. `wide`: the
## zooms start closer and the parts may span more of the picture (chapter 1's pictures, which the build crops).
func _shot(tv: Node, parts: Array, names: Array, file: String, wide := false) -> Dictionary:
	var c3d = tv.cockpit_3d
	var cam: Camera3D = c3d.camera
	for zoom in (ZOOMS.slice(1) if _far else [2.0] + ZOOMS if wide else ZOOMS) if _pose == null else [1.0]:
		tv.cockpit.zoom = zoom
		if _pose != null:
			await frames(4)
			break
		var world := func() -> Vector3:
			var box := AABB()
			for j in parts.size():
				for part in parts[j]:
					box = (
						_box(part)
						if box.size == Vector3.ZERO and box.position == Vector3.ZERO
						else box.merge(_box(part))
					)
			return box.get_center()
		# A lean is cut short of the cockpit's surfaces a little each frame (terrain_view.gd _lean_off): the head is
		# aimed once it rests, and again from where it rests.
		for pass_no in 2:
			await _aim(tv, world, ALL_UP if _fov > 0.0 else 0.0)
			var was := Vector3.INF
			for i in 60:
				if tv.views.lean.is_equal_approx(was):
					break
				was = tv.views.lean
				await frames(2)
		await frames(2)
		var all := Rect2()
		for b in _boxes(parts, names).values():
			var r := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
			all = r if all.size == Vector2.ZERO else all.merge(r)
		var span := 0.8 if wide else SPAN
		if all.size.x < span and all.size.y < span:
			break
	var lamp: OmniLight3D = null
	if file.get_file().get_basename() in LAMP:
		lamp = OmniLight3D.new()
		lamp.omni_range = 3.0
		lamp.light_energy = 3.0
		cam.add_child(lamp)
		await frames(3)
	var img := await _grab()
	# The marks through the camera that drew this picture: no frame has moved it since.
	var boxes := _boxes(parts, names)
	if lamp != null:
		lamp.queue_free()
	# A panel's picture: its marks' part, whatever the outside behind the panel.
	var mean := img.duplicate() as Image
	if wide:
		var part := Rect2()
		for b in boxes.values():
			var box := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
			part = box if part.size == Vector2.ZERO else part.merge(box)
		var size := Vector2(img.get_size())
		var cut := Rect2i(Rect2(part.position * size, part.size * size)).intersection(
			Rect2i(Vector2i.ZERO, img.get_size())
		)
		if cut.has_area():
			mean = img.get_region(cut)
	elif _pose != null:  # a few controls square in front: their panel is the picture's middle
		var size := img.get_size()
		mean = img.get_region(Rect2i(size / 4, size / 2))
	# A dark cockpit brightened toward a mean of 0.3 (MEAN_OF), by at most 2 (GAIN; more whitens the sky).
	mean.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	img.adjust_bcs(clampf(_want / maxf(mean.get_pixel(0, 0).get_luminance(), 0.01), 1.0, _gain), 1.0, 1.0)
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	check(_jpeg(img, file), "saved " + file)
	return boxes


## `img` as a JPEG with its colours at full size (4:4:4, ImageMagick): Godot's own halves them, which smears thin
## coloured lines and legends. Quality 92, but the F-16s' (whose figures are printed whole, `wide_figures`) are no
## bigger than their print shows: quality 82 but for the HUD's thin lines, a step's picture (no `p_`) 1120 px wide. The
## F-15I's, whose worn paint takes more bytes, quality 82 too.
func _jpeg(img: Image, file: String) -> bool:
	var png := OS.get_temp_dir().path_join("manual_shot_%d.png" % OS.get_process_id())
	img.save_png(png)
	var shot := file.get_file().get_basename()
	var jet := file.get_base_dir().get_file()
	var small := jet in ["f16", "f16d"] and shot != "p_hud"
	var args := [png, "-strip", "-sampling-factor", "4:4:4", "-quality", "82" if small or jet == "f15i" else "92"]
	if small and not shot.begins_with("p_") and not shot.begins_with("overview"):
		args += ["-resize", "1120x>"]
	args.append(file)
	var done := OS.execute("magick", args) == 0
	DirAccess.remove_absolute(png)
	return done


## Where the arrow to the box `b` of `rows` ends: the middle of the row nearest to the box's middle, or of row `n`.
func _tip(b: Array, rows: Array, n: int) -> Array:
	var boxes := _boxes(rows, range(rows.size())).values()
	var mids := boxes.map(func(r): return Vector2(r[0] + r[2], r[1] + r[3]) / 2.0)
	var c := Vector2(b[0] + b[2], b[1] + b[3]) / 2.0
	var best: Vector2 = mids[maxi(n, 0)]
	for m in mids if n < 0 else []:
		if m.distance_squared_to(c) < best.distance_squared_to(c):
			best = m
	return [snappedf(best.x, 0.0001), snappedf(best.y, 0.0001)]


## The picture on the screen, _width wide.
func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(_width, _width * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
	return img


## Before each frame is drawn, after the flight scene set the camera: a square picture's camera (_pose), the whole
## cockpit's wider view (_fov).
func _pre_draw() -> void:
	if not is_instance_valid(_cam):
		return
	if _pose != null:
		_cam.global_transform = _pose[0]
		_cam.force_update_transform()
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _pose[0])
		_cam.set_perspective(_pose_fov, _pose[1], _cam.far)
	elif _fov > 0.0:
		_cam.set_perspective(_fov, _near, _cam.far)
	else:
		_cam.near = _near
