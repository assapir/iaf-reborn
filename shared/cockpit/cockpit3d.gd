# Ours (Extras "Cockpit": 3D; docs/cockpit.md "3D cockpit"): a jet's real-time 3D cockpit in place of its 2D panel.
# Today the F-16's front cockpit, the Barak's and the Sufa's (extra/models/cockpit3d/f16.glb, tools/f16d/cockpit3d.py
# from the FlightGear F-16, GPL-2.0-or-later), and the F-35I's (f35i.glb, ours: tools/f35i/cockpit3d.py --glb); a jet
# joins with its model in its aircraft definition's `cockpit_3d` (docs/adding-a-plane.md). The model hangs in the jet's
# cockpit-view model (terrain_view.gd own_bc), in its frame, so it sits at the eye and turns, scales and leans with it;
# the view is drawn at its true size (cockpit.gd true_scale_focal). It shows what the 2D panel draws:
#   - the MFD nodes (mfd.gd) draw into a SubViewport per 3D screen: the same pages (the originals, or the real F-16
#     formats on the Sufa / with MFDs Real); the F-35I's panoramic display (pcd.gd) into one on its glass, its
#     standby display into one on its own;
#   - the HUD (hud.gd) draws as on the 2D panel, clipped to the combiner glass's outline seen from the eye
#     (cockpit.hud_clip);
#   - the HUD masked by no glass when the model has none (a helmet display);
#   - the needles the model animates turn with the cockpit state, by the source's value mappings (<model>.json);
#   - a click on an MFD's push button presses it (mfd.gd press), one on the panoramic display taps it (pcd.gd click);
#   - with Settings.cockpit_controls, the knobs and switches of <model>_controls.json answer the mouse
#     (cockpit3d_controls.gd).
extends Node3D

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

const Gltf := preload("res://shared/util/gltf.gd")
const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")
const Mirrors := preload("res://shared/cockpit/cockpit3d_mirrors.gd")
## A 3D cockpit's model (the aircraft definition's `cockpit_3d`) has beside it <model>.json (its animations, its MFD
## push buttons' centres MFD_<side>_<T|B|L|R><n> in the root's frame, its lamps) and optional art. The model's nodes
## the game reads: MFD_L / MFD_R / MFD_M (screens drawn by the MFD of that index), PCD / ESIS (the panoramic display's
## glass and its standby display) and HUD_glass (the combiner; the F-16's HUDs F16_HUDS, picked by the definition's
## `hud_3d`, and their glasses).
const Pcd := preload("res://shared/cockpit/pcd.gd")
const Img := preload("res://shared/util/img.gd")
const Details := preload("res://shared/cockpit/cockpit3d_details.gd")
const Gauges := preload("res://shared/cockpit/gauges.gd")
## The block panel sheet the model's materials carry (FlightGear's Block 50: the Sufa's).
const BLOCK_SHEET := "blck50-panels1"
## The F-16 model's HUDs, one shown by the aircraft definition's `hud_3d` (tools/f16d/cockpit3d.py HUDS).
const F16_HUDS := ["HUD_std", "HUD_wide", "HUD_arch"]
## The F-16 model's own satin parts (tools/f16d/cockpit3d.py: the HUD posts, the wide-angle HUD's box, Modern IAF's
## Barak's grey HUD frame): their roughness kept, a sheen along their rounded edges.
const SATIN := ["hud_black", "hud_frame"]
## Modern IAF's combiner tint, a fraction of the earlier one, on the glass and on the plate's rim and back face: none
## (the user, 2026-11-13: "realistic model ftw, no tint"; a quarter before, and the full 14 % read as a pale pane),
## unless the jet's definition sets its own `hud_tint`.
const SIM_TINT := 0.0
## Each MFD's SubViewport (px square): the Sufa's 484 px displays, rounded up.
const SCREEN_PX := 512
## The panoramic display's SubViewport px per [PCD] panel px (1,496 x 671 px for its 20 x 8 in glass).
const PCD_PX := 3.0
## A click this close to a push button's centre (MFD px) presses it.
const OSB_REACH := 12.0
## The F-35I's screens (_matte): drawn this fraction of their distance nearer the eye. The world's coordinates are
## 32-bit floats about the flight's start, rounded to 7.8 mm steps 100 km out; the standby display stands 0.5 mm over
## its case (0.25 mm at World scale Real 1:1), 0.38 m from the eye at 1:1: 2.5 % (9.6 mm) keeps it ahead to there
## (docs/cockpit.md "3D cockpit").
const SCREEN_PULL := 0.025
const SCREEN_SHADER := "res://shared/cockpit/cockpit3d_screen.gdshader"

var cockpit: Control
var camera: Camera3D
## The key path's command runner (terrain_view.gd _press): the clickable controls send through it.
var command: Callable
## The clickable controls' layer (cockpit3d_controls.gd), null without Settings.cockpit_controls or a table.
var clickable: Node
var details: Details  # Modern IAF's F-16s: screws, wear, fittings, glass (cockpit3d_details.gd)
## The switches' FlightGear values (cockpit3d_controls.gd set_switch: Modern IAF's start-up); a switch of SWITCH_PROPS
## not set stays as modelled.
var switches := {}
const SWITCH_PROPS := [
	"fdm/jsbsim/elec/switches/main-pwr",
	"f16/engine/jfs-start-switch",
	"f16/avionics/power-mmc",
	"f16/avionics/power-st-sta",
	"f16/avionics/power-mfd",
	"f16/avionics/power-ufc",
	"f16/avionics/ins-knob",
	"f16/avionics/power-fcr",
	"f16/avionics/power-rdr-alt",
	"f35i/elec/batt",  # the F-35I's (tools/f35i/cockpit3d.py CONTROL_PROPS)
	"f35i/engine/ipp",
	"f35i/engine/eng",
	"f35i/engine/eng-guard",
	"f35i/canopy",
	"f15i/canopy",  # the F-15I's (tools/f15i/cockpit3d.py)
]
## The stick as the flight model holds it (terrain_view.gd's parts_in: stick_x, stick_y), for the stick's animation.
var controls := {}
## f16.json: the eye (FlightGear's pilot view) and the animated nodes' records.
var meta := {}
## The eye in the parent's frame (the cockpit-view model's: its descriptor's "eye"), set before setup(): the model is
## moved so its own eye (<model>.json "eye") lies there, and so does not depend on the exterior it hangs in. Null: the
## model's frame is the parent's (the F-16's, hung in the detailed F-16's cut model).
var eye_at = null
## The jet's plane folder name (player.plane), set before setup(): where a model's shell is (<model>.json "shell").
var plane := ""
var _anims := []  # [node, rest transform, records (outermost first)]
var _glass: MeshInstance3D
## The combiner glass is tinted (Modern IAF, the definition's hud_tint): its green emitted by day (_lighting).
var _tinted := false
## The pilot body's throttle shape keys (throttle_idle, throttle_full), found once.
var _pilot_keys := [-1, -1]
## The body's stick shape keys (the F-15I's centre stick: stick_<record>_pos / _neg, tools/f16d/pilot.py), one
## [record of `side_stick`, key pos, key neg] each; empty for a body without them.
var _pilot_stick_keys := []
var _dir := ""  # the model's folder
## The combiner glass's outline (its mesh's frame), one loop in order (_outline).
var _glass_pts := PackedVector3Array()
## Per 3D screen: [MFD node, its SubViewport, screen MeshInstance3D, origin, u axis, v axis (screen-local, per UV),
## {osb: centre (MFD px)}].
var _screens := []
## The panoramic display on its glass: [pcd.gd layer 0, its SubViewport, the PCD MeshInstance3D, origin, u, v] (as
## _screens); its standby display's own layer (pcd.gd layer 2).
var _pcd := []
var esis: Control
var _sun: DirectionalLight3D  # _lighting
var _lit_mats := []
var _lit := Color(-1, -1, -1)  # the fill colour set
var _screen_mats := []  # every screen's material (_screen_viewport)
## The screens', the DED's levels, the DED knob's and the threat display's BRT shown (_lighting): unpowered 0, else
## MFD BRT.
var _on_shown := Vector4.ONE
## The F-15I's displays each lit by its own power rocker too (<model>.json "blank_power": {material: the rocker's
## switch}; _blank_screens), and the rockers' positions last shown.
var _blank_power := {}
var _power_shown := []
## The F-15I's displays dark on the emergency generator alone (cockpit.state.emer_gen_only, TO 1F-15E-1 p. 3-23): every
## screen but <model>.json "emer_gen_lit" (_blank_screens' materials here; the MFD nodes' by name in _lighting).
var _emer_dark := {}
var _ded_mat: StandardMaterial3D  # the F-16's DED screen (_attach_display): dark with its UFC switch off
var _pfl_mat: StandardMaterial3D  # the F-16's pilot fault list (_attach_display)
var _rwr_mat: StandardMaterial3D  # the F-16's threat warning azimuth display (_attach_display)
var _rwr_seeded := false  # its BRT knob set to its start (_lighting)
## The pilot's body whose left glove follows the throttle's grip (_pilot_throttle); null without one.
var _pilot: MeshInstance3D
## The pilot's body (its glTF's root), hidden while the head leans off the seat (show_body).
var pilot_body: Node3D
## The body hidden by the pilot (Hide pilot's body: held, or toggled for the flight; command 205) and by a start-up
## lesson while the body covers its ringed control (kneeboard.gd). The body never takes the mouse: the click test
## (cockpit3d_controls.gd at) meets the controls only.
var body_held := false
var body_off := false
var body_cue := false
var _body_tris := []  # [MeshInstance3D, TriangleMesh] of the body as posed (body_covers), made at the first ask
var _body_mix := Vector2(-1, -1)  # the throttle shape keys' weights _body_tris were made at
## Ours, the lean (terrain_view.gd, views.gd lean): the cockpit's surfaces round the eye, [MeshInstance3D, TriangleMesh]
## of every mesh of the cockpit-view model and this cockpit but the body, made at the first lean.
var _room := []
## The lean keeps the eye this far (m) from any surface: the canopy, the sill, the seat, the panel (past the camera's
## 0.1 m near plane).
const LEAN_MARGIN := 0.13


## The 3D cockpit model of a jet of bdb type `type_code` (its aircraft definition's `cockpit_3d`), "" for its 2D
## panel (the switch off, no model).
static func model_for(type_code: int) -> String:
	var path: String = Settings.airframe(type_code).get("cockpit_3d", "")
	var ok := Settings.cockpit_3d == "3d" and path != "" and FileAccess.file_exists(Settings.readable(path))
	return path if ok else ""


## The baked light's image file of 3D cockpit model `path` (<model>.json `light`), "" for none: the front end decodes it
## ahead (terrain_preload.gd), as setup() reads it (≈ 0.1–0.2 s on the Iris Xe laptop).
static func light_file(path: String) -> String:
	var light := String(Settings.load_json(path.get_basename() + ".json").get("light", ""))
	return Settings.readable(path.get_base_dir()).path_join(light) if light != "" else ""


## True when the jet of type `type_code` with the cockpit `cockpit_dir` flies the F-16's 3D cockpit, hung in the
## detailed F-16's cut model in place of the original's cockpit-view model (terrain_view.gd _spawn_player).
static func in_cut_model(type_code: int, cockpit_dir: String) -> bool:
	return model_for(type_code) != "" and Settings.cockpit_folder(cockpit_dir) == "f16"


## The 3D cockpit of a jet of type `type_code` (model_for) under this node; the cockpit's MFDs (or its panoramic
## display) moved onto its screens. False when the model is missing. setup_more() then finishes it.
func setup(c: Control, cam: Camera3D, type_code: int) -> bool:
	var path := model_for(type_code)
	_dir = Settings.readable(path.get_base_dir())
	cockpit = c
	camera = cam
	process_priority = 10  # after the flight scene has placed the camera (terrain_view.gd _apply_view)
	var m = Gltf.open(path)
	if m == null:
		return false
	var n := Gltf.instance(m)
	add_child(n)
	meta = Settings.load_json(path.get_basename() + ".json")
	if eye_at is Vector3 and meta.has("eye"):
		n.position = eye_at - _v3(meta.eye)
	# Ours: the shell the model sits in (<model>.json "shell": the F-15I's tub, seat, walls, windscreen arch and canopy,
	# made at setup from FlightGear's F-15, raam.rs cockpit), from the jet's frame at the model's scale about the eye,
	# under the model, so it is lit as the model is.
	if meta.has("shell") and eye_at is Vector3 and plane != "":
		var sm = Gltf.open(AircraftModel.plane_file(plane, str(meta.shell)))
		if sm != null:
			var shell := Gltf.instance(sm)
			var k := float(meta.get("scale", 1.0))
			shell.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), _v3(meta.eye) - eye_at * k)
			# FlightGear's own texture, not our baked atlas: the night flood without the atlas's gain (_setup_light).
			var photo: Texture2D = null
			# <model>.json "shell_tint": the textured walls' colour factor (FlightGear paints the F-15C's pale blue-grey;
			# the F-15E's tub is black, P2)
			var tint: Array = meta.get("shell_tint", [1.0, 1.0, 1.0])
			for mi: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false):
				var cuts: Array = meta.get("shell_cut", [])
				for i in range(0, cuts.size(), 2):
					_cut_shell(mi, _under(mi, shell), cuts.slice(i, i + 2))
				for si in mi.mesh.get_surface_count():
					var sm_mat := mi.get_active_material(si)
					if sm_mat != null:
						sm_mat.set_meta("shell", true)
						if sm_mat is BaseMaterial3D and (sm_mat as BaseMaterial3D).albedo_texture != null:
							photo = (sm_mat as BaseMaterial3D).albedo_texture
							(sm_mat as BaseMaterial3D).albedo_color = Color(tint[0], tint[1], tint[2])
			# Our model's "fg_photo" faces (the dials it shares with FlightGear's F-15) take that same photo atlas;
			# an "fg_photo_*" one keeps its own colour, which dims the photo (the F-15I's fuel quantity face).
			if photo != null:
				for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
					for si in mi.mesh.get_surface_count():
						var pm := mi.get_active_material(si) as BaseMaterial3D
						if pm != null and pm.resource_name.begins_with("fg_photo"):
							pm.albedo_texture = photo
							if pm.resource_name == "fg_photo":
								pm.albedo_color = Color.WHITE
							pm.set_meta("shell", true)
			n.add_child(shell)
			# Its canopy_frame is the whole canopy, which the flight turns (sim_flight.gd _canopy): no lid on it.
			var frame := shell.find_child("canopy_frame", true, false) as Node3D
			if frame != null:
				frame.set_meta("whole_canopy", true)
				# The canopy-bow items (bow_items, tools/f15i/cockpit3d.py) ride it, where they hang when it is shut.
				var items := n.find_child("bow_items", true, false) as Node3D
				if items != null:
					var at := _under(frame, n).affine_inverse() * _under(items, n)
					items.get_parent().remove_child(items)
					frame.add_child(items)
					items.transform = at
	# The F-35I's canopy rails' front ends (tools/f35i/cockpit3d.py canopy_tips): shown only with the canopy up.
	var tips := n.find_child("canopy_tips", true, false) as Node3D
	if tips != null:
		tips.visible = false
	# The pilot's body (Settings.cockpit_pilot_body_file: the F-16's and the F-35I's, tools/f16d/pilot.py) in the
	# model's frame, lit as the cockpit.
	var body := Settings.cockpit_pilot_body_file(path)
	if body != "":
		var pm = Gltf.open(body)
		if pm != null:
			var pilot := Gltf.instance(pm)
			pilot.name = body.get_file().get_basename()  # which body: f16_pilot, f16_pilot_female…
			n.add_child(pilot)
			pilot_body = pilot
			# Casting, its rounded cloth shadowed itself in blotches (shadow acne at the sun's grazing angles).
			for mi: MeshInstance3D in pilot.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mi.find_blend_shape_by_name("throttle_idle") >= 0:
					_pilot = mi
					_pilot_keys = [
						mi.find_blend_shape_by_name("throttle_idle"), mi.find_blend_shape_by_name("throttle_full")
					]
					for i in meta.get("animations", {}).get("side_stick", []).size():
						var k := [i, mi.find_blend_shape_by_name("stick_%d_pos" % i)]
						k.append(mi.find_blend_shape_by_name("stick_%d_neg" % i))
						if k[1] >= 0 and k[2] >= 0:
							_pilot_stick_keys.append(k)
	for k in meta.get("controls", {}):  # the lighting panel's rests (_knob)
		if meta.controls[k].has("modelled"):
			_rest[meta.controls[k].prop] = float(meta.controls[k].modelled)
	if _rest.has(FQS) and not switches.has(FQS):
		switches[FQS] = 1.0  # FUEL QTY SEL at NORM (the model's own rest is TEST)
	if _rest.has(RF_SW) and not switches.has(RF_SW):
		switches[RF_SW] = 0.0  # the RF switch at NORM (the model's own rest is QUIET; nav_pod.gd)
	if _rest.has(HUD_BRT):  # the F-16's display knobs (DISPLAY_KNOBS)
		for k in DISPLAY_KNOBS:
			_rest[k] = DISPLAY_KNOBS[k][2]
	var mirrors := Mirrors.new()  # the canopy bow's (the F-15I's)
	if mirrors.setup(n, _tv() as Node3D):
		add_child(mirrors)
	else:
		mirrors.free()
	_materials(n, path, Settings.airframe_id(type_code) == "f16")
	if Settings.cockpit_controls():
		_sharp_legends(n, path.get_basename() + "_legends")
	var anims: Dictionary = meta.get("animations", {})
	# The model's controls' properties (<model>.json `controls`): unset, a control shows as modelled.
	meta.controls_props = {}
	for k in meta.get("controls", {}):
		meta.controls_props[meta.controls[k].prop] = true
	for name in anims:
		var node := n.find_child(name, true, false) as Node3D
		if node != null:
			_anims.append([node, node.transform, anims[name]])
	var glass := "HUD_glass"
	var hud: String = Settings.airframe(type_code).get("hud_3d", "")
	if hud != "":
		# The F-16's HUDs (tools/f16d/cockpit3d.py HUDS): the Block 50's (the original game's Barak), the wide-angle one
		# (the Sufa's), Modern IAF's Barak's own.
		for h in F16_HUDS:
			for node in [n.find_child(h, true, false), n.find_child(h + "_glass", true, false)]:
				if node != null:
					node.visible = h == hud
		glass = hud + "_glass"
	_glass = n.find_child(glass, true, false) as MeshInstance3D
	if _glass != null:
		_glass_pts = _outline(_glass.mesh.get_faces())
		if _glass_pts.size() < 3:  # no single outline loop (a double-sided or holed glass): its points, as a hull
			_glass_pts = _hull_loop(_glass.mesh.get_faces())
		var g := StandardMaterial3D.new()
		g.albedo_color = Color(0.55, 0.75, 0.6, 0.07)
		if meta.has("hud_glass"):
			# <model>.json `hud_glass` (rgba): the jet's own combiner as its photos show it (the F-15I's: a neutral grey
			# a few per cent darker than the view behind it), not lit
			var t: Array = meta.hud_glass
			g.albedo_color = Color(t[0], t[1], t[2], t[3])
		elif Settings.hud_daylight():
			# Ours, Modern IAF: the combiner seen from the seat, green as the F-16I photos show it by day (its green
			# emitted: lit by the sun alone it only darkened the view behind it), and a little of the sky in it
			# (docs/real-hud.md "Modern IAF's HUD light").
			var tint := float(Settings.airframe(type_code).get("hud_tint", SIM_TINT))
			g.albedo_color.a = 0.14 * tint
			_tinted = tint > 0.0
			g.emission = Color(g.albedo_color, 1.0)
			g.metallic_specular = 0.8
			_tint_plate(n, tint)
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.roughness = 0.05
		g.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.material_override = g
		_glass.visible = not Settings.safe_off("glass")  # Modern IAF's bisect switch: no combiner glass drawn
	var pcd_glass := n.find_child("PCD", true, false) as MeshInstance3D
	if cockpit.pcd != null and pcd_glass != null:
		_attach_pcd(pcd_glass, n.find_child("ESIS", true, false) as MeshInstance3D)
	else:
		for mfd in cockpit.mfds:
			var screen := n.find_child("MFD_" + "LRM"[mfd.index], true, false) as MeshInstance3D
			if screen == null and mfd.f15 != null:  # the F-15I's (tools/f15i/cockpit3d.py)
				screen = n.find_child(["MPD_L", "MPD_R", "MPCD"][mfd.index], true, false) as MeshInstance3D
			if screen != null:
				_attach(mfd, screen, n)
	_blank_screens(n)
	_attach_ufc(n)
	_attach_emd(n)
	_attach_readouts(n)
	cockpit.hud_clip = PackedVector2Array()
	cockpit.hud_on_glass = _glass != null
	_sight_room.clear()
	_sight_todo.clear()
	if _glass != null:  # the helmet display's cockpit blanking (_sight_in_cockpit): made from the first frame on
		var top: Node3D = get_parent() if get_parent() is Node3D else self
		_sight_todo = top.find_children("*", "MeshInstance3D", true, false)
	_setup_instruments(n)
	_setup_light(n)
	details = null
	if Settings.cockpit_details() and FileAccess.file_exists(Settings.readable(path.get_basename() + "_details.glb")):
		details = Details.new()
		_lit_mats.append_array(details.setup(n, path.get_basename(), _screen_mats))
	_type = type_code
	_cabin = n
	_chart = null
	_compass = null
	_fog_pane = null
	_canopy_off = false
	var table := path.get_basename() + "_controls.json"
	if Settings.cockpit_controls() and FileAccess.file_exists(Settings.readable(table)):
		clickable = Controls.new()
		add_child(clickable)
		_rows = Settings.load_json(table)
		clickable.setup(n, _rows, meta.get("controls", {}))
	_model = n
	return true


## Controls' hit areas made per call of setup_more() (each reads its mesh back from the GPU, docs/rendering.md §1.6).
const CONTROLS_PER_CALL := 32
var _rows := {}  # the cockpit's controls table (setup)
var _model: Node3D  # the model's scene (setup), until setup_more() is done


## The rest of setup(), a part a call (the flight's loading calls it once a frame): the clickable controls' hit areas,
## the controls the model does not move, the legend lamps, the rules. True once done.
func setup_more() -> bool:
	if _model == null:
		return true
	if clickable != null:
		if not clickable.shapes_more(CONTROLS_PER_CALL):
			return false
		for e in clickable._controls:  # a table row's own property (over the model's) shown from the store too
			if e[1].has("prop"):
				meta.controls_props[e[1].prop] = true
		_still_controls(_model)
		_setup_legend_lamps(_model, _rows)
	_setup_rules()
	_model = null
	return true


const F15_PROPS := [
	"f15i/throttle/l",
	"f15i/throttle/r",
	"f15i/compass/sync-meter",
	"f15i/fuel/bingo-index",
	"f15c/hsi/course",
	"f15c/hsi/deviation",
	"f15c/hsi/heading",
	"f15c/hsi/bearing",
	"f15c/hsi/flag",
	"f15/flag/adc",
]


## The cockpit's rules handed to Rust (IafCockpit3d): the animated parts, the scrolled textures, the lamp keys (the
## panel's, then the legend lamps').
func _setup_rules() -> void:
	var props := PackedStringArray(SWITCH_PROPS) + PackedStringArray(meta.controls_props.keys())
	props += PackedStringArray(meta.get("hotas", {}).values().map(func(h): return h.prop))  # the grips' (_hotas)
	props += PackedStringArray(F15_PROPS)  # the F-15I's own moved parts (_f15_levers)
	_rules = ClassDB.class_call_static("IafCockpit3d", "create", props)
	for a in _anims:
		_rules.add_anim(a[1], a[2])
	for s in _scrolls:
		_rules.add_scroll(s[1])
	_lamp_keys = _lamps.keys()
	var keys := PackedStringArray(_lamp_keys + _legend_lamps.map(func(l): return l[1]))
	_rules.set_lamps(keys)
	_rules.set_hyd_light_resets(bool(Settings.airframe(_type).get("hyd_light_resets", false)))
	_needs = {}
	for k in keys:
		_needs[k] = true


## The least move a control's animation makes over its range (m for a slide along its axis, ° for a turn), else it is
## given its own (_still_controls).
const MOVE_MIN_M := 0.0015
const MOVE_MIN_DEG := 3.0
## The moves given (inferred, finish list C4): a push button or a latched one in 2 mm; a rocker 12° either way of its
## middle.
const PRESS_M := 0.002
const ROCK_DEG := 12.0


## The controls whose model has no animation that shows their position (FlightGear's buttons that only light; a
## rocker of factor 0; a 0.5 mm press) given one about the face the eye sees (finish list C4: every control visibly
## moves): a button pressed in, a rocker tilted. A stepping button ("add": the ASI's bug knob) shows its value by the
## part it sets (the ASI's bug).
func _still_controls(n: Node3D) -> void:
	var have := {}
	for a in _anims:
		have[a[0]] = a
	var eye := _v3(meta.get("eye", [0.0, 0.0, 0.0]))
	for e in clickable._controls:
		var mi: MeshInstance3D = e[0]
		var r: Dictionary = e[1]
		if not r.has("mode") or r.mode == "add" or _shown_by_model(r):
			continue
		var to_root := Transform3D.IDENTITY  # the part's parent's frame -> the model's (n)
		var p := mi.get_parent()
		while p is Node3D and p != n:
			to_root = (p as Node3D).transform * to_root
			p = p.get_parent()
		var box := mi.get_aabb()
		var face := _face(mi.mesh.get_faces(), (to_root * mi.transform).affine_inverse() * eye - box.get_center())
		var axis := (mi.transform.basis * face).normalized()  # the parent's frame, toward the eye
		var lo := float(r.get("min", 0.0))
		var hi := float(r.get("max", 1.0))
		var rec := {"prop": r.prop, "centre": [0.0, 0.0, 0.0], "offset": 0.0}
		match r.mode:
			"slide":  # a rocker: tilted across its length
				var long := Vector3.ZERO  # the box's longest side across the face (its own frame)
				for k in 3:
					var d := Vector3.ZERO
					d[k] = 1.0
					if absf(d.dot(face)) < 0.7 and (long == Vector3.ZERO or box.size[k] > absf(box.size.dot(long))):
						long = d
				axis = axis.cross(mi.transform.basis * long).normalized()
				rec.factor = 2.0 * ROCK_DEG / maxf(hi - lo, 1e-6)
				rec.offset = -ROCK_DEG - rec.factor * lo
			_:  # a push button, or one latched in: pressed in, away from the eye
				rec.type = "translate"
				axis = -axis
				var rest := float(r.get("rest", lo))
				var press := float(r.get("press", hi))
				# Signed: a button pressed to -1 goes in too; one sharing its property with a partner pressed the
				# other way (the DED's up / down) stays at rest (min).
				rec.factor = PRESS_M / (press - rest if absf(press - rest) > 1e-6 else 1.0)
				rec.offset = -rec.factor * rest
				rec.min = 0.0
		if rec.get("type", "") != "translate":
			var c: Vector3 = mi.transform.basis * box.get_center()
			rec.centre = [c.x, c.y, c.z]
		rec.axis = [axis.x, axis.y, axis.z]
		if have.has(mi):
			have[mi][2] = [rec]
		else:
			_anims.append([mi, mi.transform, [rec]])


## Whether some part of the model already moves visibly with control `r`'s property (its own animation, or another
## part's: the DED's 4-way knob tilts for its four squares).
func _shown_by_model(r: Dictionary) -> bool:
	for a in _anims:
		if _moves(a[2].filter(func(x): return x.get("prop", "") == r.prop), r):
			return true
	return false


## Whether the animation `recs` of control `r` moves it visibly over its range.
static func _moves(recs: Array, r: Dictionary) -> bool:
	var span := absf(float(r.get("max", r.get("press", 1.0))) - float(r.get("min", r.get("rest", 0.0))))
	for x in recs:
		if x.has("table"):
			return true
		var m := absf(float(x.get("factor", 0.0))) * minf(span, 1e6)
		if m >= (MOVE_MIN_M if x.get("type", "") == "translate" else MOVE_MIN_DEG):
			return true
	return false


## The direction of the face of `faces` (a mesh's triangles, its own frame) with the most area seen from `to_eye`
## (from the part's centre to the eye), turned toward the eye: whatever the triangles' winding, an open cap's too.
static func _face(faces: PackedVector3Array, to_eye: Vector3) -> Vector3:
	var area := {}
	var eye := to_eye.normalized()
	for i in range(0, faces.size(), 3):
		var c := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		var nrm := c.normalized() * signf(c.dot(eye))
		var k := (nrm * 10.0).round()
		area[k] = float(area.get(k, 0.0)) + c.length() * absf(nrm.dot(eye))
	var best := Vector3.ZERO
	for k in area:
		if best == Vector3.ZERO or area[k] > area[best]:
			best = k
	return best.normalized() if best != Vector3.ZERO else to_eye.normalized()


const RealLook := preload("res://shared/util/real_look.gd")
const Controls := preload("res://shared/cockpit/cockpit3d_controls.gd")


## FlightGear's materials made matte (its ALS shading has little specular; ours at 0.5 greys the black parts under a
## bright sky), as the cut model's tub (aircraft_model.gd detailed_cockpit), but for ours of SATIN; the Barak's panel
## sheet (Block 40) in place of the Sufa's (Block 50, the model's: tools/f16d/cockpit3d.py) when `barak_jet`.
func _materials(model: Node3D, path: String, barak_jet: bool) -> void:
	var barak: Texture2D = null
	if barak_jet:  # the Barak (the F-16 base itself)
		var sheet := Img.load_image(path.get_base_dir().path_join("barak_panels.webp"), true)
		if Settings.cockpit_controls():
			# The model's own sheets hold linear values where a texture's are sRGB, so they draw darker than painted; this
			# sheet the same, or its panels stand pale among the others. The 1998 game keeps it as it is.
			sheet.srgb_to_linear()
		barak = ImageTexture.create_from_image(sheet)
	var done := {}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null or done.has(mat):
				continue
			done[mat] = true
			if mat.resource_name in SATIN:  # ours, the moulded parts: a soft sheen shows their shape
				mat.metallic_specular = 0.4
				continue
			mat.roughness = maxf(mat.roughness, 0.8)
			mat.metallic_specular = 0.25
			if barak != null and mat.resource_name.contains(BLOCK_SHEET):
				mat.albedo_texture = barak


## Modern IAF's F-16s: the lamps' legends from a sheet of their own, 10 px a millimetre (tools/f16d/legends.py:
## <model>_legends.webp, and <model>_legends.json with each part's UV scale and move onto it); the 1998 game keeps the
## model's own, 2.5 px a millimetre. The UVs themselves move, so every pass over the part finds its place.
func _sharp_legends(model: Node3D, base: String) -> void:
	if not FileAccess.file_exists(Settings.readable(base + ".json")):
		return
	_legends = Settings.load_json(base + ".json")
	var sheet := Img.load_texture(base + ".webp", true)
	var own := {}  # a material -> the same on the new sheet
	for name: String in _legends:
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi == null:
			continue
		var at: Array = _legends[name]
		var to_sheet := Transform2D(Vector2(at[0], 0.0), Vector2(0.0, at[1]), Vector2(at[2], at[3]))
		var mesh := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			a[Mesh.ARRAY_TEX_UV] = to_sheet * (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if not own.has(mat):
				own[mat] = mat.duplicate()
				own[mat].albedo_texture = sheet
			mesh.surface_set_material(s, own[mat])
		mi.mesh = mesh


## Ours, the cockpit's own light. FlightGear's ALS shades its interior with its own lights; ours took only the scene's
## sky ambient (the sun stays outside the glareshield and the tub), which left the panel dark blue-grey. Each textured
## material glows by its own texture × a colour, a flat fill (no light: an OmniLight3D at the eye cost 1-2 ms on the
## Iris Xe): by day the sun's colour; at the cockpit's night (cockpit.night, the 2D panel's darkening: time_of_day.gd
## cockpit_night) FlightGear's flood (panel-standard.eff lightmap-color) on everything and the panels' backlit labels
## (its implicit lightmap: only the near-white texels glow in its emit-color, _setup_backlight). Until 2026-11-02 the
## backlight's colour was added to the flood over every texel: the whole panel, the gauges' faces and the ADI ball
## turned green.
## The fill by day (× the sun's colour and energy): 1.3 on FlightGear's near-black paint; 1.0 since the sheets' paint
## was lifted (tools/f16d/cockpit3d.py PAINT_FLOOR, 2026-11-02); 1.6 since 2026-11-09 (the user: "very black"): at 1.0
## the panel face under the glareshield came out at sRGB 9-14, black with its labels floating; at 1.6 about 25 and
## the side walls about 55, as a web F-16 and the photos show it (dark grey, its surface and screws seen); at 2.0 the
## keypad's grey keys washed out and the gauges' black faces turned grey. The sun itself lights what it reaches through
## the canopy, its shadows sharp in the cockpit (SPLIT_M).
const FILL := 1.6
## The sun's first shadow split while the cockpit is drawn in the flight's world (m at the model's scale; set by
## terrain_view.gd _shadow_fit): the glareshield's, the HUD's, the stick's and the canopy sills' shadows sharp on the
## panel, the consoles and the floor.
const SPLIT_M := 4.0
const FLOOD := Color(0.45, 0.34, 0.18)
const FLOOD_ENERGY := 0.9
const BACKLIGHT := Color(0.476, 0.9, 0.161)
const BACKLIGHT_ENERGY := 0.7
## Ours, Modern IAF's F-16s: with the lighting panel's NVIS / NORMAL switch at NVIS (nvis_lit) the flood and the backlit
## labels light NVIS Green A, the colour MIL-STD-3009 (Table II) sets for the primary and secondary lighting: u' 0.088,
## v' 0.543 on the 1976 UCS diagram. It lies outside sRGB's gamut: here its hue on the gamut's edge, (0, 1, 0.38) in
## linear light, at FLOOD's (sRGB) and BACKLIGHT's (linear) own luminance.
const NVIS_FLOOD := Color(0.0, 0.414, 0.259)
const NVIS_BACKLIGHT := Color(0.0, 1.019, 0.388)
## The F-16's lighting panel (the lights audit, part B, 2026-11-17; modern-iaf/docs/cockpit.md "Lighting"): its knobs'
## FlightGear properties. FLOOD and BACKLIGHT above are the light at each knob's rest (<model>.json `modelled`, as the
## model shows it); a knob dims its light to none at OFF and raises it to DIMMER_MAX at its full turn, linearly on
## either side of its rest (_dimmer; inferred). PRIMARY CONSOLES and PRIMARY INST PNL light the backlit labels of the
## consoles (CONSOLE_SHEETS) and of the instrument panel and its auxiliary consoles; FLOOD CONSOLES and FLOOD INST PNL
## their flood; DATA ENTRY DISPLAY the DED and the pilot fault list (FlightGear's ded.xml, pfd.xml). They light the
## cockpit's night (cockpit.night); by day the sun's fill outshines them.
const PRI_CONSOLE := "controls/lighting/lighting-panel/console-primary-knob"
const PRI_PANEL := "controls/lighting/lighting-panel/pri-inst-pnl-knob"
const FLOOD_CONSOLE := "controls/lighting/lighting-panel/console-flood-knob"
const FLOOD_PANEL := "controls/lighting/lighting-panel/flood-inst-pnl-knob"
const DED_KNOB := "controls/lighting/lighting-panel/data-entry-display"
## The threat warning azimuth display's BRT knob (FlightGear's rwr-int, its display's contrast: 0.2 to 2, 1 normal;
## modern-iaf/docs/cockpit.md §5.9): the display's light times its position.
const RWR_INT := "f16/ews/rwr-int"
const DIMMER_MAX := 2.5
## The consoles' sheets (material names; not the auxiliary consoles beside the instrument panel).
const CONSOLE_SHEETS := ["_console", "throttle", "rear-left", "temp.zKnob"]
## The ICP's BRT wheel: the HUD's brightness (FlightGear's hud.xml factor-prop), on the HUD's alpha.
const HUD_BRT := "f16/avionics/hud-brt"
## Ours, Modern IAF's F-16s: the display knobs in command 271's p1 order, each [min, max, rest, the key's step]: the
## ICP's CONT wheel (hud.gd contrast), the left and right MFDs' CON rockers (a lifted black, MFD_CON_FLOOR) and GAIN
## rockers (the sensor picture's gain, mfd.gd gain; FlightGear's range, its rest 1.5 the picture as before), and their
## SYM rockers (the symbols' level, mfd.gd sym; the model has no SYM rocker: keys only, CON's range and steps). CON's
## range is the table's (f16_controls.json): full contrast at rest, the rocker turns it down (inferred).
const DISPLAY_KNOBS := {
	"f16/avionics/hud-cont": [0.0, 1.0, 1.0, 0.25],
	"f16/avionics/mfd-l-con": [0.0, 1.0, 1.0, 0.25],
	"f16/avionics/mfd-r-con": [0.0, 1.0, 1.0, 0.25],
	"f16/avionics/mfd-l-gain": [1.0, 2.5, 1.5, 0.25],
	"f16/avionics/mfd-r-gain": [1.0, 2.5, 1.5, 0.25],
	"f16/avionics/mfd-l-sym": [0.0, 1.0, 1.0, 0.25],
	"f16/avionics/mfd-r-sym": [0.0, 1.0, 1.0, 0.25],
}
## The black an MFD shows with its CON rocker fully down (the emission added under the page; inferred).
const MFD_CON_FLOOR := 0.25
var _levels := {}  # side + format -> {the CON, GAIN, SYM props: their values} (_format_levels)
var _levels_of := [null, null]  # each MFD's format whose levels the knobs hold (null: none yet; "": an empty slot)
var _rest := {}  # a control's property -> its rest (<model>.json controls' "modelled")
var _console_mats := {}  # the lit materials of the consoles (CONSOLE_SHEETS)
var _gains := Vector4(-1, -1, -1, -1)  # the dimmers shown: flood panel, flood consoles, primary panel, consoles
## The MFDs' brightness at the cockpit's night (ours, as a pilot turns the BRT rocker down): at full brightness the
## map pages' light grey land (the TSD's, the Sufa's HSD's) glared in the dark cockpit.
const MFD_NIGHT := 0.3
## The materials under a dimmer fill (by their texture in the material's name): the tub's floor, walls and pedal area,
## the air vents, the stick's grip, the pilot's body (tools/f16d/pilot.py): no panel. At the full fill the floor's
## speckle showed (and the flight suit glowed bright green); with none (until 2026-11-02) the footwell under the panel,
## which the sun does not reach, was a black void.
const UNLIT := [
	"floor", "pedaladj", "base-color", "airvent", "rear-left", "marked-iron", "stick-color", "tranbg", "pilot_"
]
const TUB_FILL := 0.4
## The F-35I's colours (its baked atlas and plain colours) by <model>.json: by day each glows by its colour × the sun's
## × `day_fill` (the F-16's fill then, 1.3, made the dark grey paint twice as light as its panel render,
## tools/f35i/cockpit3d.py; the scene's light alone left it dark and sky-blue); at the cockpit's night by its colour
## × `night_flood` (the render's floodlights; the atlas × `night_atlas`), plus `night_glow` (material name -> rgb: the
## backlit labels). The F-16's night colour × each colour turned the whole panel olive (2026-11-01).
var _night_mats := {}  # material -> [its flood at night, its colour (× the day's fill), its backlit glow at night]
## The F-15I's interior lights (the right console's INTERIOR LIGHTS panel, f15i.json): FLOOD dims the floodlights,
## CONSOLE and INST the backlit labels (one label material for both: their mean; inferred), as the F-16's dimmers
## (_dimmer); a cockpit without the knobs keeps its night light whole.
const F15_FLOOD := "f15i/lights/flood"
const F15_LABELS := ["f15i/lights/console", "f15i/lights/inst"]
## The F-15C's further ones (right console, auxiliary and engine instruments), in the same mean where modelled.
const F15C_LABELS := ["f15i/console/baz_lt_console_r", "f15i/console/baz_lt_aux", "f15i/console/baz_lt_eng"]
var _night_gains := Vector2(-1, -1)  # the F-15I's dimmers shown: flood, labels

## Ours, Modern IAF: the light through the canopy. The fill above has no direction: with it at 0.9 of the full sun over
## every face, and the sky's flat ambient, four fifths of a cockpit's light shaped nothing (modern-iaf/docs/cockpit.md
## §5.5 "Light through the canopy"). A share of the fill (<model>.json `canopy_light`: [the share, the fill it is a
## share of]) comes instead from above and behind the pilot as a light of its own: without a shadow map (the baked
## fill shades the panel), on the cockpit's parts only (CANOPY_LAYER), in the cockpit's own world only
## (cockpit_origin.gd). A face turned to the pilot keeps its brightness.
const CANOPY_FROM := Vector3(0.0, 0.72, 0.69)
const CANOPY_LAYER := 1 << 11
## The mean cosine of the panel's and the consoles' faces to CANOPY_FROM.
const CANOPY_FACING := 0.72
var _canopy: DirectionalLight3D
var _canopy_share := 0.0
var _canopy_fill := 0.0
## Modern IAF's daylight look (real_look.gd, its cockpit part), after photographs of real cockpits: a cockpit without a
## `canopy_light` (the F-16s) takes LOOK_CANOPY; the baked shade (cockpit3d_light.gdshader) goes to black where little
## light gets in, the floor over LOOK_DEPTH (m under the eye, all jets), the footwell (LOOK_TUB: its materials) whole;
## the display glass mirrors less of the sky (LOOK_GLASS: specular). The panels keep their brightness.
const LOOK_CANOPY := [0.45, 1.6]
const LOOK_DEPTH := Vector2(0.6, 1.05)
const LOOK_TUB := ["floor", "pedaladj", "base-color", "airvent"]
const LOOK_GLASS := 0.2
var _look := 0.0
var _look_passes: Array[ShaderMaterial] = []


## `baked`: the material whose fill is baked with its shade (<model>.json `baked_fill`): it takes no light from here.
func _setup_canopy_light(model: Node3D, baked: String) -> void:
	var canopy: Array = meta.get("canopy_light", LOOK_CANOPY if Settings.real_look() else [])
	if canopy.is_empty() or not Settings.cockpit_at_origin():
		return
	_canopy_fill = float(canopy[1])
	_canopy_share = float(canopy[0])
	_canopy = DirectionalLight3D.new()
	_canopy.name = "CanopyLight"
	_canopy.light_cull_mask = CANOPY_LAYER
	_canopy.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_canopy.basis = Basis.looking_at(-CANOPY_FROM)
	model.add_child(_canopy)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi.get_active_material(0) if mi.mesh.get_surface_count() == 1 else null
		if m == null or m.resource_name != baked:
			mi.layers |= CANOPY_LAYER


func _setup_light(model: Node3D) -> void:
	var baked := String(meta.get("baked_fill", ""))
	_setup_canopy_light(model, baked)
	for mi: MeshInstance3D in model.find_children("*_flat", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # printed words, screw heads: too thin for one
	# <model>.json `pixel_lit`: every other material's lights per vertex (small parts, many corners to each).
	if meta.has("pixel_lit"):
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for k in mi.mesh.get_surface_count():
				var part := mi.get_active_material(k) as BaseMaterial3D
				if part == null:
					continue
				if part.resource_name in meta.pixel_lit:
					continue
				if part.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
					part.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var lamp_mats := []  # lit by their own lamp (_update_instruments)
	for key in _lamps:
		for l in _lamps[key]:
			lamp_mats.append_array(l[2])
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as BaseMaterial3D  # the AoA tape's own copy too
			if mat == null or mat in _lit_mats or mat in lamp_mats:
				continue
			if mat.resource_name == "gauge_glass":  # the round instruments' glasses: what they reflect, nothing else
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA  # (an adding one wears the cockpit's own alpha)
				mat.albedo_color = Color(0, 0, 0, 0)
				continue
			# The pilot's body (pilot_) takes the dim fill below (TUB_FILL) in every jet: the same suit in each.
			if meta.has("night_flood") and not mat.resource_name.begins_with("pilot_"):
				var own_fill := baked != "" and mat.resource_name == baked and mat.emission_texture != null
				if own_fill or not mat.emission_enabled:  # not the screens
					var f: Array = meta.night_flood
					var g: Array = meta.get("night_glow", {}).get(mat.resource_name, [0, 0, 0])
					mat.emission_enabled = true
					if mat.albedo_texture != null:  # the baked atlas: its texels × the flood
						mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						if not own_fill:
							mat.emission_texture = mat.albedo_texture
					var base := mat.albedo_color  # the atlas's factor (its texels stored lighter)
					var k := (
						float(meta.get("night_atlas", 1.0))
						if mat.albedo_texture != null and not mat.has_meta("shell")
						else 1.0
					)
					# <model>.json `night_fills` (material name -> its own factor in `night_atlas`'s place)
					k = float(meta.get("night_fills", {}).get(mat.resource_name, k))
					# <model>.json `day_fills` (material name -> its own day fill, over `day_fill`)
					var fill := float(meta.get("day_fill", 0.0))
					var dk := (
						float(meta.get("day_fills", {}).get(mat.resource_name, fill)) / fill if fill > 0.0 else 1.0
					)
					dk *= 1.0 if own_fill else 1.0 - _canopy_share
					_night_mats[mat] = [base * Color(f[0], f[1], f[2]) * k, base * dk, Color(g[0], g[1], g[2], 0)]
				continue
			if mat.albedo_texture == null:
				continue
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_texture = mat.albedo_texture
			mat.emission_energy_multiplier = (
				TUB_FILL if UNLIT.any(func(u): return mat.resource_name.contains(u)) else 1.0
			)
			_lit_mats.append(mat)
			var n := mat.resource_name
			if not n.contains("aux") and CONSOLE_SHEETS.any(func(c): return n.contains(c)):
				_console_mats[mat] = true
	_setup_baked_light(model, lamp_mats)
	_setup_backlight()
	var p := get_parent()
	while p != null and _sun == null:
		_sun = p.get_node_or_null("Sun") as DirectionalLight3D
		p = p.get_parent()


## The model's baked light (<model>.json `light`: tools/f16d/cockpit3d.py bake_light, the ambient occlusion on its UV2)
## and its sheets' relief multiplied over each opaque part as drawn (cockpit3d_light.gdshader, a next pass, blend_mul):
## the fill above, the sky and the sun all darken in the corners, under the glareshield and around each switch, and the
## labels, seams and screw heads printed on the sheets stand out of the paint.
const LIGHT_SHADER := "res://shared/cockpit/cockpit3d_light.gdshader"
## The relief of the panels' printed detail (the shader's `relief`): at most this much brighter or darker.
const RELIEF := 0.35


func _setup_baked_light(model: Node3D, skip: Array) -> void:
	var img := Img.load_image(_dir.path_join(meta.light)) if meta.has("light") else null
	var light: Texture2D
	if img != null:
		img.convert(Image.FORMAT_L8)
		img.generate_mipmaps()
		light = ImageTexture.create_from_image(img)
	elif not Settings.real_look():
		return
	var floor_y := Vector2.ONE * float(meta.eye[1]) - LOOK_DEPTH
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override != null:  # the glasses and screens
			continue
		var at := model.global_transform.affine_inverse() * mi.global_transform
		if Settings.real_look():
			var row := Vector4(at.basis.x.y, at.basis.y.y, at.basis.z.y, at.origin.y)
			mi.set_instance_shader_parameter("height_row", row)
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			var uv2: bool = mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0  # not on the baked atlas
			if mat == null or mat in skip or (light != null and not uv2) or mat.next_pass != null:
				continue
			if _translucent(mat):  # nothing to darken
				continue
			# A cockpit with its shade baked in its fill (the F-15s', the Adir's) takes the look's dark footwell alone.
			if light == null and (at * mi.get_aabb()).position.y > floor_y.x:
				continue
			var pass_mat := _pass(LIGHT_SHADER, mat)
			pass_mat.set_shader_parameter("floor_y", floor_y)
			_look_passes.append(pass_mat)
			if light == null:
				mat.next_pass = pass_mat
				continue
			pass_mat.set_shader_parameter("light", light)
			if LOOK_TUB.any(func(n): return mat.resource_name.contains(n)):
				pass_mat.set_shader_parameter("floor_y", Vector2(1e4, 1e3))
			if mat.albedo_texture != null:
				pass_mat.set_shader_parameter("sheet", mat.albedo_texture)
				pass_mat.set_shader_parameter("relief", RELIEF)
				pass_mat.set_shader_parameter("printed", true)
			mat.next_pass = pass_mat


## Alpha-blended (not alpha-scissored): the glasses and the translucent parts.
func _translucent(mat: BaseMaterial3D) -> bool:
	return mat.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]


var _pass_shaders := {}  # "<shader path>:<cull mode>" -> the pass's shader


## A pass over `mat` drawn by the shader at `path`: culled as `mat` (the shader's cull_back becomes its cull mode),
## `clip` keeping an alpha-scissored part's cut-outs.
func _pass(path: String, mat: BaseMaterial3D) -> ShaderMaterial:
	var cull := "cull_disabled" if mat.cull_mode == BaseMaterial3D.CULL_DISABLED else "cull_back"
	var key := path + ":" + cull
	if not _pass_shaders.has(key):
		_pass_shaders[key] = ShaderWarmup.shader((load(path) as Shader).code.replace("cull_back", cull))
	var m := ShaderMaterial.new()
	m.shader = _pass_shaders[key]
	m.set_shader_parameter("clip", mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	return m


## The backlit labels (cockpit3d_backlight.gdshader, a pass added after each lit part's own and its baked light, only
## at night): [the material it hangs from, the pass]. FlightGear's thresholds (panel-standard.eff). On the
## alpha-blended parts (_translucent) by the texels' alpha: their clear near-white texels glowed green.
const BACKLIGHT_SHADER := "res://shared/cockpit/cockpit3d_backlight.gdshader"
## The attitude spheres (their sheets by name: the ADI's ball, the standby ADI's drum): lit by the flood alone, their
## sky and ground dim; their light grey sky would glow green as a label.
const NO_BACKLIGHT := ["adi-sphere", "stdby-adi-drum"]
var _backlights := []
var _glows := {}  # lit material -> its backlight pass (the scrolled ones' offset follows theirs)
var _backlit := false


func _setup_backlight() -> void:
	for mat: BaseMaterial3D in _lit_mats:
		if (NO_BACKLIGHT + UNLIT).any(func(n): return mat.resource_name.contains(n)):  # the tub: no labels
			continue
		var glow := _pass(BACKLIGHT_SHADER, mat)
		glow.set_shader_parameter("blend", _translucent(mat))
		glow.set_shader_parameter("sheet", mat.albedo_texture)
		glow.set_shader_parameter("uv1_scale", mat.uv1_scale)
		glow.set_shader_parameter("uv1_offset", mat.uv1_offset)
		var c := BACKLIGHT * BACKLIGHT_ENERGY
		glow.set_shader_parameter("glow", Vector3(c.r, c.g, c.b))
		_backlights.append([mat.next_pass if mat.next_pass != null else mat, glow])
		_glows[mat] = glow


## The backlit labels' passes hung on (`on`) or off: drawn only at night.
func _backlight_on(on: bool) -> void:
	if on == _backlit:
		return
	_backlit = on
	for b in _backlights:
		b[0].next_pass = b[1] if on else null


func _lighting() -> void:
	if _tinted:  # the plate's own green by day only (cockpit.night is set after setup)
		(_glass.material_override as StandardMaterial3D).emission_enabled = not cockpit.night
	var c := Color.BLACK
	var shown := 0.0 if cockpit.night else RealLook.amount("cockpit")
	var share := _canopy_share if meta.has("canopy_light") else _canopy_share * shown
	_backlight_on(cockpit.night)
	# Unpowered (cockpit.power below 2: Modern IAF's cold jet) every screen is dark, powered at the displays' brightness
	# (Settings.mfd_brightness: the F-35I's MFD BRT knob); written when either changes (the MFDs below, as every
	# frame, with their night level).
	# The F-16's AVIONIC POWER switches (cockpit.up, the flight model's systems): MFD the two MFDs, UFC the DED.
	var on: float = Settings.mfd_brightness if cockpit.power == 2 else 0.0
	var dk := _dimmer(DED_KNOB)
	var ded: float = on * dk if cockpit.up("ufc") else 0.0
	var twd := 1.0
	if _rest.has(RWR_INT) and _ours():  # Modern IAF's F-16s; the 1998 game's 3D F-16 cockpit moves the knob only
		if not _rwr_seeded:  # once: the threat display's BRT at FlightGear's 1 (the model's own rest is its low stop)
			_rwr_seeded = true
			switches[RWR_INT] = 1.0
		twd = _knob(RWR_INT)
	var emer := bool(cockpit.state.get("emer_gen_only", false))
	var power := _blank_power.values().map(_powered) + [emer]
	# The F-15I's UFC light dims the up front control's glass at night.
	var ufc_k := maxf(_dimmer(F15_UFC_LT), UFC_FLOOR) if cockpit.night else 1.0
	power.append(ufc_k)
	if Vector4(on, ded, dk, twd) != _on_shown or power != _power_shown:
		_on_shown = Vector4(on, ded, dk, twd)
		_power_shown = power
		for m: StandardMaterial3D in _screen_mats:
			if m != _emd_mat and not _screens.any(func(e): return e[2].material_override == m):  # EMD: its own
				m.emission_energy_multiplier = (
					ded if m == _ded_mat else (on * dk if m == _pfl_mat else (on * twd if m == _rwr_mat else on))
				)
				if (_blank_power.has(m) and not _powered(_blank_power[m])) or (emer and _emer_dark.has(m)):
					m.emission_energy_multiplier = 0.0
		if not _ufc.is_empty():
			(_ufc[2].material_override as StandardMaterial3D).emission_energy_multiplier *= ufc_k
	# The display knobs (DISPLAY_KNOBS) in Modern IAF's F-16s; the 1998 game's 3D F-16 cockpit moves them only.
	var knobs := _rest.has(HUD_BRT) and _ours()
	if _rest.has(HUD_BRT):
		cockpit.hud.modulate.a = clampf(_knob(HUD_BRT), 0.0, 1.0)
		cockpit.hud.contrast = _knob("f16/avionics/hud-cont") if knobs else 1.0
	var mfd: float = on if cockpit.up("mfd") else 0.0
	if _rest.has(F15_DISPLAY) and _knob(F15_DISPLAY) < 0.5:  # the F-15I's DISPLAY switch at NIGHT
		mfd *= DISPLAY_NIGHT
	_cabin_lamps(on > 0.0)
	for e in _screens:  # the MFDs turned down at night (MFD_NIGHT), their map fill darker (MAP_NIGHT)
		var m := e[2].material_override as StandardMaterial3D
		# the F-15I's: each display's BRT and CONT rockers under its glass (its own props; CONT lifts the black)
		var f15_side: String = {"MPD_L": "l", "MPD_R": "r"}.get(String(e[2].name), "")
		var f15_brt := float(switches.get("f15i/mpd/%s-brt" % f15_side, 1.0))
		m.emission_energy_multiplier = (MFD_NIGHT if cockpit.night else 1.0) * mfd * f15_brt
		for k: Array in F15C_BRT.get(String(e[2].name), []):  # the F-15C's scopes: their own knobs
			if switches.has(k[0]):
				m.emission_energy_multiplier *= lerpf(k[1], k[2], clampf(float(switches[k[0]]), 0.0, 1.0))
		if f15_side != "" and switches.has("f15i/mpd/%s-con" % f15_side):
			m.emission = Color.WHITE * (MFD_CON_FLOOR * (1.0 - float(switches["f15i/mpd/%s-con" % f15_side])))
		# the F-15I's: each display by its own power rocker too (<model>.json blank_power)
		var rocker: String = meta.get("blank_power", {}).get(String(e[2].name), "")
		if rocker != "" and not _powered(rocker):
			m.emission_energy_multiplier = 0.0
		if emer and meta.has("emer_gen_lit") and not String(e[2].name) in meta.emer_gen_lit:
			m.emission_energy_multiplier = 0.0
		e[0].map_dim = Mfd.MAP_NIGHT if cockpit.night else 0.0
		if knobs and e[0].index < 2:  # CON lifts the black (added under the page), GAIN the sensor picture's gain
			var side: String = "lr"[e[0].index]
			m.emission = Color.WHITE * (MFD_CON_FLOOR * (1.0 - _knob("f16/avionics/mfd-%s-con" % side)))
			e[0].gain = _knob("f16/avionics/mfd-%s-gain" % side) / 1.5
			_format_levels(e[0], side)
			e[0].sym = _knob("f16/avionics/mfd-%s-sym" % side)
	var green := nvis_lit()
	if cockpit.night:
		c = (NVIS_FLOOD if green else FLOOD) * FLOOD_ENERGY
	elif _sun != null:
		c = _sun.light_color * (FILL * _sun.light_energy)
	c.a = 1.0
	var g := Vector4(_dimmer(FLOOD_PANEL), _dimmer(FLOOD_CONSOLE), _dimmer(PRI_PANEL), _dimmer(PRI_CONSOLE))
	var labels: Array = F15_LABELS + F15C_LABELS.filter(func(p): return _rest.has(p))
	var lit := 0.0
	for p: String in labels:
		lit += _dimmer(p)
	var n := Vector2(_dimmer(F15_FLOOD), lit / labels.size())
	# Written only when it changed by more than an 8-bit step (the sun's colour moves once a sim second).
	var same := maxf(maxf(absf(c.r - _lit.r), absf(c.g - _lit.g)), absf(c.b - _lit.b)) <= 1.0 / 255.0
	if same and g == _gains and n == _night_gains and shown == _look:
		return
	if shown != _look:
		_look = shown
		for p in _look_passes:
			p.set_shader_parameter("deep", shown)
		for mat: BaseMaterial3D in _screen_mats if meta.has("light") else []:
			mat.metallic_specular = lerpf(0.5, LOOK_GLASS, shown)
	_lit = c
	_gains = g
	_night_gains = n
	if _canopy != null:
		_canopy.visible = not cockpit.night and share > 0.0
		if not cockpit.night and _sun != null:
			_canopy.light_color = _sun.light_color
			_canopy.light_energy = _sun.light_energy * _canopy_fill * share / CANOPY_FACING
	for mat: BaseMaterial3D in _lit_mats:
		mat.emission = c * ((g.y if _console_mats.has(mat) else g.x) if cockpit.night else 1.0 - share)
	for mat: BaseMaterial3D in _glows:
		var b := (NVIS_BACKLIGHT if green else BACKLIGHT) * BACKLIGHT_ENERGY * (g.w if _console_mats.has(mat) else g.z)
		_glows[mat].set_shader_parameter("glow", Vector3(b.r, b.g, b.b))
	var day := c * (float(meta.get("day_fill", 0.0)) / FILL)
	for mat: BaseMaterial3D in _night_mats:
		var e: Array = _night_mats[mat]
		mat.emission = (e[0] * n.x + e[2] * n.y) if cockpit.night else e[1] * day
	if details != null:
		details.light(cockpit.night)


## Ours, the windshield's or canopy's fog (iaf-flight ecs.rs; modern-iaf/docs/cockpit.md §5.14): a soft pane before the
## pilot (airframe.json `ecs.fog_at`, `fog_size`), made at its first use. `fog_shown` holds it for the screenshots (-1:
## the flight model's).
const FOG_SHADER := preload("res://shared/cockpit/windshield_fog.gdshader")
var fog_shown := -1.0
var _fog_pane: MeshInstance3D


func _fog(level: float) -> void:
	if level <= 0.0 and _fog_pane == null:
		return
	if _fog_pane == null:
		if _cabin == null:
			return
		var ecs: Dictionary = Settings.airframe(_type).get("ecs", {})
		if ecs.is_empty():
			return
		var q := QuadMesh.new()
		q.size = Vector2(ecs.fog_size[0], ecs.fog_size[1])
		var m := ShaderMaterial.new()
		m.shader = FOG_SHADER
		_fog_pane = MeshInstance3D.new()
		_fog_pane.name = "WindshieldFog"
		_fog_pane.mesh = q
		_fog_pane.material_override = m
		_fog_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cabin.add_child(_fog_pane)
		_fog_pane.position = Vector3(ecs.fog_at[0], ecs.fog_at[1], ecs.fog_at[2])
	_fog_pane.visible = level > 0.001
	var mat := _fog_pane.material_override as ShaderMaterial
	mat.set_shader_parameter("fog", level * 0.9)
	mat.set_shader_parameter("tint", Color(0.12, 0.13, 0.14) if cockpit.night else Color(0.75, 0.77, 0.8))


## Ours: the canopy jettisoned (the internal handle): its frame and what rides it gone from the view.
func jettison_canopy() -> void:
	_canopy_off = true
	if _cabin != null:
		var frame := _cabin.find_child("canopy_frame", true, false) as Node3D
		if frame != null and frame.visible:
			frame.visible = false


## The F-15I's UFC, DISPLAY, STBY COMP and CHART LT controls (TO 1F-15E-1 p. 1-138; docs/f15i.md §4.1): DISPLAY at
## NIGHT holds the MPDs and the MPCD to DISPLAY_NIGHT of their brightness, the UFC light never takes its glass below
## UFC_FLOOR (both inferred).
const F15_UFC_LT := "f15i/console/lt_ufc"
const F15_DISPLAY := "f15i/console/lt_display"
const F15_STBY := "f15i/console/lt_stby_comp"
const F15_CHART := "f15i/console/lt_chart"
const DISPLAY_NIGHT := 0.5
const UFC_FLOOR := 0.15
const CHART_ENERGY := 0.6
const COMPASS_ENERGY := 0.08
var _chart: SpotLight3D
var _compass: OmniLight3D


## The chart light on the canopy bow (<airframe.json> `chart_light`, the cockpit model's frame) and the standby
## compass's light, each made at its first use and hidden while off.
func _cabin_lamps(powered: bool) -> void:
	var chart := _knob(F15_CHART) if powered and not _canopy_off and _rest.has(F15_CHART) else 0.0  # on the bow
	if chart > 0.0 and _chart == null:
		var d: Dictionary = Settings.airframe(_type).get("chart_light", {})
		var at: Array = d.get("at", [])
		var aim: Array = d.get("aim", [])
		if at.size() == 3 and aim.size() == 3 and _cabin != null:
			_chart = SpotLight3D.new()
			_chart.spot_range = 1.2
			_chart.spot_angle = 24.0
			_chart.light_color = Color(1.0, 0.93, 0.82)
			_cabin.add_child(_chart)
			var from := Vector3(at[0], at[1], at[2])
			# A spot shines along its -Z; `at` and `aim` are in the cabin's frame.
			_chart.transform = Transform3D(Basis.looking_at(Vector3(aim[0], aim[1], aim[2]) - from), from)
	if _chart != null:
		_chart.visible = chart > 0.0
		_chart.light_energy = CHART_ENERGY * chart
	var stby := 0.0
	if powered and _rest.has(F15_STBY) and _knob(F15_STBY) > 0.5:
		stby = _dimmer(F15_LABELS[1])
	if stby > 0.0 and _compass == null and _cabin != null:
		var card := _cabin.find_child("compass_card", true, false) as Node3D
		if card != null:
			_compass = OmniLight3D.new()
			_compass.omni_range = 0.08
			_compass.light_color = Color(1.0, 0.85, 0.6)
			card.get_parent().add_child(_compass)
			_compass.position = card.position + Vector3(0.0, -0.01, 0.025)
	if _compass != null:
		_compass.visible = stby > 0.0
		_compass.light_energy = COMPASS_ENERGY * stby


## The F-16's FUEL QTY SEL knob (its FlightGear property: 0 TEST, 1 NORM, 2 RSVR, 3 INT WING, 4 EXT WING, 5 EXT CTR;
## the flight model's switch "fuel_qty_sel", command 270 p1 3, modern-iaf/docs/cockpit.md §5.7).
const FQS := "controls/fuel/qty-selector"
const RF_SW := "f16/avionics/rf/rf-switch"


## `node`'s transform in its ancestor `top`'s frame (before either is in the tree).
static func _under(node: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = node
	while p != top and p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


## The shell's mesh `mi` (at `xf` in the jet's frame) without the triangles whose centres lie in `box` (<model>.json
## `shell_cut`: [from, to] of each box, m, the jet's frame): where our own parts open FlightGear's, the F-15I's seat pan
## round the stick, both F-15s' safety lever on the seat.
static func _cut_shell(mi: MeshInstance3D, xf: Transform3D, box: Array) -> void:
	var cut := PackedVector3Array([Vector3.ZERO, _v3(box[0]), _v3(box[1])])
	if not (xf * mi.get_aabb()).intersects(AABB(cut[1], cut[2] - cut[1])):
		return
	var mesh := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := Gltf.surface_arrays(mi.mesh, s)
		var idx := PackedInt32Array() if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX] as PackedInt32Array
		var none := PackedVector3Array()
		var r: Array = ClassDB.class_call_static(
			"IafModelPose", "cut_surface", xf, a[Mesh.ARRAY_VERTEX], idx, none, PackedFloat32Array(), cut
		)
		if (r[1] as PackedInt32Array).is_empty():
			continue
		a[Mesh.ARRAY_INDEX] = r[1]  # the vertices stay as they are
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mi.get_active_material(s))
	mi.mesh = mesh


## The fuel quantity indicator at FUEL QTY SEL's position: (FWD pointer, AFT pointer, totalizer), lb
## (IafFlight.fuel_gauge: the 6-DoF's tanks; the 1998 game's model, whose knob moves only, at NORM).
func _fuel_qty() -> Vector3:
	var tv := _tv()
	if tv != null and tv.get("flight") != null:
		var f15: Dictionary = tv.flight.f15_systems() if _needs.has("flap_down") else {}
		if f15.has("fuel_gauge"):  # the F-15I's needle and TOTAL at its selector (BIT 6,000 both)
			var g: PackedFloat32Array = f15.fuel_gauge
			return Vector3(g[0] / 2.0, g[0] / 2.0, g[1])
		return tv.flight.fuel_gauge()
	var s: Dictionary = cockpit.state
	var fuel := float(s.get("fuel_lbs", 0.0))
	var internal := minf(fuel, float(s.get("internal_fuel_kg", 0.0)) / 0.45359)
	return Vector3(internal / 2.0, internal / 2.0, fuel)


## Whether the cockpit flies in Modern IAF (its key table: terrain_view.gd _own_keys_in_table), where the F-16's fuel
## and display knobs work; in the 1998 game's 3D F-16 cockpit they move only.
func _ours() -> bool:
	var tv: Object = command.get_object() if command.is_valid() else null
	return tv != null and tv.get("_own_keys_in_table") == true


## Command 271 (terrain_view.gd): display knob `i` (DISPLAY_KNOBS' order) a step up (`way` 1) or down (-1); `way` 0 a
## step down, from the bottom round to the top (the keys').
func step_knob(i: int, way: int) -> void:
	if not _rest.has(HUD_BRT) or i < 0 or i >= DISPLAY_KNOBS.size():
		return
	var p: String = DISPLAY_KNOBS.keys()[i]
	var k: Array = DISPLAY_KNOBS[p]
	var v: float = _knob(p) + (float(k[3]) if way > 0 else -float(k[3]))
	if way == 0 and v < k[0] - 0.001:
		v = k[1]
	switches[p] = clampf(v, k[0], k[1])


## Each MFD's levels per format (dash-34 fig. 1-26: the rockers' values "remembered independently for each video
## format"): when MFD `mfd`'s primary format changes, its CON, GAIN and SYM are kept for the old one and the new one's
## come back (its rests the first time). The menu and the RESET MENU show over the primary and keep its levels.
func _format_levels(mfd: Node, side: String) -> void:
	if mfd.real == null:
		return
	var st: Dictionary = mfd.real.state()
	var f := String(st.slots[st.primary])
	var i: int = mfd.index
	if f == _levels_of[i]:
		return
	var props := ["con", "gain", "sym"].map(func(k): return "f16/avionics/mfd-%s-%s" % [side, k])
	if _levels_of[i] != null:
		var kept := {}
		for p in props:
			kept[p] = _knob(p)
		_levels[side + _levels_of[i]] = kept
	var got: Dictionary = _levels.get(side + f, {})
	for p in props:
		switches[p] = got.get(p, _rest[p])
	_levels_of[i] = f


## The MFD RESET MENU's SBC entries (cockpit.on_sbc; f16_mfd.gd _reset_press): MFD i's (0 left, 1 right) display
## levels [SYM, BRT, CON] set to `levels` (empty: left as they are), returned. BRT is the MFD BRT rockers' one level
## for both displays (Settings.mfd_brightness, kept in the settings file as command 216 keeps it).
func sbc(i: int, levels: Array) -> Array:
	if not _rest.has(HUD_BRT) or i < 0 or i > 1:
		return []
	var side: String = "lr"[i]
	if levels.size() == 3:
		switches["f16/avionics/mfd-%s-sym" % side] = clampf(levels[0], 0.0, 1.0)
		switches["f16/avionics/mfd-%s-con" % side] = clampf(levels[2], 0.0, 1.0)
		var b := clampf(levels[1], 0.1, 1.0)
		if b != Settings.mfd_brightness:
			Settings.mfd_brightness = b
			Settings.save()
	return [_knob("f16/avionics/mfd-%s-sym" % side), Settings.mfd_brightness, _knob("f16/avionics/mfd-%s-con" % side)]


## Control `prop`'s position: as set, else its rest.
func _knob(prop: String) -> float:
	return float(switches.get(prop, _rest.get(prop, 0.0)))


## A lighting panel dimmer's light: 1 at its rest, 0 at OFF, DIMMER_MAX at its full turn (1 without the knob).
func _dimmer(prop: String) -> float:
	if not _rest.has(prop):
		return 1.0
	var rest: float = _rest[prop]
	var v := _knob(prop)
	if v <= rest:
		return v / rest if rest > 0.0 else 1.0
	return lerpf(1.0, DIMMER_MAX, (v - rest) / (1.0 - rest))


## The exterior lights panel and the gear panel's LANDING / TAXI switch (the lights audit, part B; FlightGear's
## f16.nas sendLightsToMp): what the jet shows outside (aircraft_model.gd panel_lights), {} without the panel (the 2D
## panel, the original game). MASTER feeds them all but the landing and taxi lights, on the generators
## (cockpit.power 2: FlightGear's AC buses): WING / TAIL the wingtips', inlets' and tail's position lights (BRT 1,
## DIM 0.2), steady or flashing (FLASH); with WING / TAIL off the wingtips glow as formation lights. ANTI-COLL the
## fin's strobe; FUSELAGE the white lights on the aft fuselage (BRT 1, DIM 0.4); FORM (a knob) the formation lights;
## AR (a knob) the air refuelling receptacle's light with its door open. LANDING / TAXI: 1 LANDING, -1 TAXI.
## The F-35I's LAND/TAXI LIGHTS switch (LAND_TAXI: 0 OFF, 1 TAXI, 2 LAND) its landing and taxi light, as the
## F-16's, and the throttle's Lights Master (LIGHTS_MASTER, its key: command 302 p1 4) the navigation lights and the
## strobe, on the generators as the F-16's MASTER; it rests off ("land_only": the F-16's other panel lights hidden;
## modern-iaf/docs/cockpit.md §5.5).
const EXT := "controls/lighting/ext-lighting-panel/"
const LAND_TAXI := "f35i/lights/land-taxi"
const LIGHTS_MASTER := "f35i/lights/master"
const FORMATION := "f15i/console/lt_formation"  # the F-15I's own exterior lights panel
const FLOOD_DIM := 0.35  # the tail floods' DIM (inferred)
var _type := 0
var _canopy_off := false
var _cabin: Node3D  # the model's scene, kept
var _ext := {}


## The F-35I's Lights Master pressed: the navigation lights and the strobe on (1) or off (0); -1 on another jet.
func lights_master() -> int:
	if not _rest.has(LAND_TAXI):
		return -1
	# The F-15I's key goes to BRT (its POSITION knob's sixth step).
	var bright := 6.0 if _rest.has(FORMATION) else 1.0
	switches[LIGHTS_MASTER] = 0.0 if _knob(LIGHTS_MASTER) > 0.5 else bright
	return roundi(switches[LIGHTS_MASTER])


func ext_lights() -> Dictionary:
	if clickable != null and Settings.cockpit_controls() and _rest.has(LAND_TAXI):
		var on: bool = cockpit.power >= 2 and _knob(LIGHTS_MASTER) > 0.5
		_ext.land_only = true
		_ext.land = [0, -1, 1][clampi(roundi(_knob(LAND_TAXI)), 0, 2)] if cockpit.power >= 2 else 0
		_ext.wing = 1.0 if on else 0.0
		_ext.strobe = on
		var spots: Dictionary = Settings.airframe(_type).get("exterior_lights", {})
		_ext.spots = spots
		if not _rest.has(FORMATION):  # the F-35I's formation strips with its navigation lights
			_ext.merge({"form": _ext.wing, "flash": false, "anti_coll": false, "flood": 0.0}, true)
		else:  # the F-15I's own panel (TO 1F-15E-1 p. 1-137)
			var powered: bool = cockpit.power >= 2
			# POSITION: 0 OFF, 1-5, 6 BRT, 7 FLASH
			var p := roundi(_knob(LIGHTS_MASTER)) if powered else 0
			_ext.wing = minf(p / 6.0, 1.0)
			_ext.flash = p == 7
			_ext.strobe = false
			_ext.form = clampf(_knob(FORMATION), 0.0, 1.0) if powered else 0.0
			_ext.anti_coll = powered and _knob("f15i/console/lt_anti_coll") > 0.5
			if _ext.anti_coll:  # the position lights go steady and bright, whatever the knob (TO)
				_ext.wing = 1.0
				_ext.flash = false
			var flood := roundi(_knob("f15i/console/lt_tail_flood")) if powered else 0
			_ext.flood = [0.0, FLOOD_DIM, 1.0][clampi(flood, 0, 2)]
		return _ext
	if clickable == null or not Settings.cockpit_controls() or not _rest.has(EXT + "master"):
		return {}  # the 1998 game (its switches not clickable): the lights stay on as before
	var on: bool = cockpit.power >= 2 and _knob(EXT + "master") > 0.5
	var wing := roundi(_knob(EXT + "wing-tail")) if on else 0
	var fuse := roundi(_knob(EXT + "fuselage")) if on else 0
	var form := clampf(_knob(EXT + "form-knob"), 0.0, 1.0) if on else 0.0
	var e := _ext  # one dictionary for every frame
	e.wing = 0.0 if wing == 0 else (1.0 if wing > 0 else 0.2)
	e.flash = _knob(EXT + "pos-lights-flash") > 0.5
	e.form_tips = form if wing == 0 else 0.0
	e.strobe = on and _knob(EXT + "anti-collision") > 0.5
	e.fuselage = 0.0 if fuse == 0 else (1.0 if fuse > 0 else 0.4)
	e.form = form
	e.ar = clampf(_knob(EXT + "ar-knob"), 0.0, 1.0) if on and _knob("systems/refuel/switch") > 0.5 else 0.0
	e.land = roundi(_knob("controls/lighting/landing-light")) if cockpit.power >= 2 else 0
	return e


## The MFD node drawn into a SubViewport shown on `screen` (emissive, under the glass's sheen).
func _attach(mfd: Control, screen: MeshInstance3D, model: Node3D) -> void:
	if mfd.f15 != null:
		_fit_uvs(screen, model.get_child(0) as Node3D)
	var px := Vector2i(SCREEN_PX, SCREEN_PX)
	if mfd.f15 != null and bool(mfd.f15.st().get("fixed", false)):  # a scope of its own shape: its page as wide as high
		var f := _uv_frame(screen)
		px.y = roundi(SCREEN_PX * (f[2] as Vector3).length() / (f[1] as Vector3).length())
		mfd.f15.page_h = Mfd.SIZE * px.y / px.x
	var vp := _screen_viewport(screen, px)
	if mfd.f15 != null:  # matte as its blank glass (_blank_screens): at 0.25 the sky's reflection turned it navy
		var sm := screen.material_override as StandardMaterial3D
		sm.roughness = 0.7
		sm.metallic_specular = float(meta.get("blank_glass", {}).get("specular", 0.12))
	var bg := ColorRect.new()
	# A display of the F-15I's: its blank glow (<model>.json `blank`) under the formats, a format not built lit blank
	var glow: Array = meta.get("blank", {}).get(screen.name, [0, 0, 0])
	bg.color = Color(glow[0], glow[1], glow[2])
	bg.size = Vector2(px)
	vp.add_child(bg)
	mfd.reparent(vp, false)
	mfd.screen_px = SCREEN_PX / Mfd.SIZE
	_glass_edge(vp)
	var entry := [mfd, vp, screen] + _uv_frame(screen) + [{}]
	# The 20 push buttons, numbered as osb_at numbers the 2D bezel's: top 1-5 and bottom 6-10 left to right, left
	# 11-15 and right 16-20 top to bottom.
	var edges := {"T": [], "B": [], "L": [], "R": []}
	var root := model.get_child(0) as Node3D  # the model's root: the buttons' frame (<model>.json)
	var buttons: Dictionary = meta.get("buttons", {})
	for name: String in buttons:
		if name.begins_with(screen.name + "_"):
			edges[name.right(2)[0]].append(_uv(entry, root.global_transform * _v3(buttons[name])) * Mfd.SIZE)
	for side in edges:
		var pts: Array = edges[side]
		var along := 0 if side in ["T", "B"] else 1
		pts.sort_custom(func(x, y): return x[along] < y[along])
		for i in pts.size():
			entry[6][{"T": 1, "B": 6, "L": 11, "R": 16}[side] + i] = pts[i]
	var own_shape: bool = mfd.f15 != null and bool(mfd.f15.st().get("fixed", false))
	# The F-15I's buttons: none in the model, the frame's places; a scope with one format has none.
	if entry[6].is_empty() and mfd.f15 != null and not own_shape:
		entry[6] = mfd.f15.osb_points()
	elif mfd.f15 != null:
		mfd.f15.places = entry[6]
	_screens.append(entry)


## The panoramic display (cockpit.pcd; its sheen left out: the glass has its own) drawn into a SubViewport on its glass
## `screen`, PCD_PX per [PCD] panel px from the glass's corner; its standby display (a layer 2 of its own) on
## `esis_screen`.
func _attach_pcd(screen: MeshInstance3D, esis_screen: MeshInstance3D) -> void:
	var rect: Array = cockpit.layout.PCD.Rect
	var p: Control = cockpit.pcd
	var vp := _screen_viewport(screen, Vector2i(roundi(rect[2] * PCD_PX), roundi(rect[3] * PCD_PX)))
	p.reparent(vp, false)
	p.screen_px = PCD_PX
	p.screen_origin = Vector2(rect[0], rect[1])
	cockpit._pcd_sheen.screen_px = PCD_PX
	_pcd = [p, vp, screen] + _uv_frame(screen)
	_matte(screen)
	if esis_screen != null:
		var r: Array = cockpit.layout.PCD.Esis
		var evp := _screen_viewport(esis_screen, Vector2i(roundi(r[2] * PCD_PX), roundi(r[3] * PCD_PX)))
		_matte(esis_screen)
		esis = Pcd.new()
		esis.setup(cockpit, 2)
		esis.screen_px = PCD_PX
		esis.screen_origin = Vector2(r[0], r[1])
		evp.add_child(esis)


## An F-15I display's power: its rocker `prop` ON and the displays' system (MFD) up.
func _powered(prop: String) -> bool:
	return float(switches.get(prop, 1.0)) > 0.5 and cockpit.up("mfd")


## Ours (the F-15I's MPDs, MPCD, UFC and engine monitor display: tools/f15i/cockpit3d.py): a display whose formats are
## not built yet shows lit and blank, never another jet's pages: <model>.json `blank` {node: its glow's colour}, the
## screen's own glow as a powered screen with nothing drawn, dark without power and at the displays' brightness
## (_lighting, as every screen).
func _blank_screens(model: Node3D) -> void:
	var blank: Dictionary = meta.get("blank", {})
	for name in blank:
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi == null or _screens.any(func(e): return e[2] == mi):  # drawn by its MFD node (_attach)
			continue
		var c: Array = blank[name]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.BLACK
		mat.roughness = 0.7  # matte as the F-35I's screens (_matte): at 0.25 the sky's reflection read as a blue picture
		mat.metallic_specular = 0.12
		mat.emission_enabled = true
		mat.emission = Color(c[0], c[1], c[2])
		# <model>.json "blank_glass" (the F-15I's): dark glass, its face glowing faintly toward the edge, a soft sheen
		var gl: Dictionary = meta.get("blank_glass", {})
		if not gl.is_empty():
			mat.clearcoat_enabled = true
			mat.clearcoat = float(gl.get("clearcoat", 0.5))
			mat.clearcoat_roughness = float(gl.get("clearcoat_roughness", 0.35))
			mat.metallic_specular = float(gl.get("specular", mat.metallic_specular))
			# The gradient scales the glow's colour (the default, ADD, added it whole: a white screen)
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			var g := GradientTexture2D.new()
			g.use_hdr = true  # the edge's gain above 1
			g.fill = GradientTexture2D.FILL_SQUARE
			g.fill_from = Vector2(0.5, 0.5)
			g.fill_to = Vector2(1.0, 0.5)
			g.gradient = Gradient.new()
			g.gradient.set_color(0, Color.WHITE * float(gl.get("centre", 0.6)))
			g.gradient.set_color(1, Color.WHITE * float(gl.get("edge", 1.6)))
			mat.emission_texture = g
		mi.material_override = mat
		_screen_mats.append(mat)
		if meta.get("blank_power", {}).has(name):
			_blank_power[mat] = meta.blank_power[name]
		if meta.has("emer_gen_lit") and not name in meta.emer_gen_lit:
			_emer_dark[mat] = true


## Ours, the F-15I's UFC (cockpit.mpd's jet; docs/f15i.md §4.5): its rows (f15_ufc.gd) drawn over the UFC_LCD glass's
## lit blank (_blank_screens: its power and brightness as every screen's), its keys clickable (_unhandled_input).
## [the drawing, viewport, screen, origin, u, v, {key number: centre in Mfd px}], [] on every other jet.
var _ufc: Array = []

## The F-15C Baz's scopes' picture knobs: [the control, the level at its low and high end]; at rest (half, or CONT on)
## the level is 1.
const F15C_BRT := {
	"MPD_L":
	[
		["f15i/console/baz_vsd_brt", 0.0, 2.0],
		["f15i/console/baz_vsd_sym", 0.5, 1.5],
		["f15i/console/baz_vsd_cont", 0.6, 1.0]
	],
	"MPD_R": [["f15i/console/baz_tews_int", 0.0, 2.0]]
}
const F15_UFC := preload("res://shared/cockpit/f15_ufc.gd")
const F15C_UFCD := preload("res://shared/cockpit/f15c_ufcd.gd")


func _attach_ufc(model: Node3D) -> void:
	_ufc = []
	var screen := model.find_child("UFC_LCD", true, false) as MeshInstance3D
	var mat := screen.material_override as StandardMaterial3D if screen != null else null
	if cockpit.mpd == null or cockpit.ufc == null or mat == null:
		return
	_fit_uvs(screen, model.get_child(0) as Node3D)
	var ufcd := bool(cockpit.displays.get("ufcd", false))  # the F-15C Baz's, higher than wide
	var px := Vector2i(SCREEN_PX, SCREEN_PX)
	if ufcd:
		var f := _uv_frame(screen)
		px.y = roundi(SCREEN_PX * (f[2] as Vector3).length() / (f[1] as Vector3).length())
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE  # again on each change of rows (f15_ufc.gd)
	add_child(vp)
	var bg := ColorRect.new()
	var glow: Array = meta.get("blank", {}).get("UFC_LCD", [0, 0, 0])
	bg.color = Color(glow[0], glow[1], glow[2])
	bg.size = Vector2(px)
	vp.add_child(bg)
	var u: Control = (F15C_UFCD if ufcd else F15_UFC).new()
	u.cockpit = cockpit
	u.size = Vector2(px)
	vp.add_child(u)
	_glass_edge(vp)
	# The glow and the rows from the picture (the blank's gradient replaced; its emission energy stays _lighting's).
	mat.emission = Color.WHITE
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY  # the picture times white: the picture
	mat.emission_texture = vp.get_texture()
	var keys: Dictionary = {} if ufcd else u.points(Mfd.SIZE)
	if meta.has("ufc_keys"):  # another unit's face (the F-15C Baz's): <model>.json key number -> its place on the glass
		keys = {}
		for k in meta.ufc_keys:
			keys[int(k)] = Vector2(meta.ufc_keys[k][0], meta.ufc_keys[k][1]) * Mfd.SIZE
	_ufc = [u, vp, screen] + _uv_frame(screen) + [keys]


## The F-15C Baz's DSPLY switch: its up-front display's picture on or off, the unit working.
func ufcd_lit(on: bool) -> void:
	if not _ufc.is_empty() and _ufc[0].get("lit") != null:
		_ufc[0].lit = on


## Ours, the F-15I's engine monitor display (docs/f15i.md §4.1): its readouts (f15_emd.gd) drawn over the EMD glass's
## glow, which is on with the display's own power (f15_emd.gd), not the displays' system; null on every other jet.
var _emd_mat: StandardMaterial3D
## The EMD's glass and its UV frame ([screen] + _uv_frame), for the training's ring on a readout
## (modern-iaf/flight/kneeboard.gd _emd_ring); [] on every other jet.
var _emd := []

## Ours, the F-15I's counters (<model>.json `readouts`: name -> [where, right, up, face]): the fuel quantity
## indicator's TOTAL, LEFT and RIGHT and the VTRS panel's MIN REMAIN, name -> Label3D.
var _readouts := {}


func _attach_readouts(model: Node3D) -> void:
	_readouts = {}
	var root := model.get_child(0) as Node3D
	# A readout's place and size are the jet's, from the eye; the model is built at meta.scale of that about it.
	var eye := _v3(meta.get("eye", [0.0, 0.0, 0.0]))
	var k := float(meta.get("scale", 1.0))
	for name in meta.get("readouts", {}):
		var r: Array = meta.readouts[name].map(_v3)
		var l := Label3D.new()
		l.transform = Transform3D(Basis(r[1], r[2], r[3]).scaled(Vector3.ONE * k), eye + r[0] * k)
		l.pixel_size = 0.0001
		l.font_size = 56
		l.outline_size = 0
		l.modulate = Color(0.85, 0.87, 0.82)
		root.add_child(l)
		_readouts[name] = l


## The F-15I's own each frame: its two throttle levers (OFF aft of IDLE, MID held apart), the compass panel's sync
## meter, the fuel indicator's bingo index and the counters.
func _f15_levers(tv: Object) -> void:
	var at := float(cockpit.state.get("throttle", 0.0))
	for side in ["l", "r"]:
		var sw := int(tv.flight.switch("throttle_" + side))
		switches["f15i/throttle/" + side] = -0.3 if sw == 0 else (0.4 if sw == 2 else at)
	var f15: Dictionary = tv.flight.f15_systems()
	switches["f15i/compass/sync-meter"] = clampf(float(f15.get("ahrs_sync", 0.0)), -5.0, 5.0)
	switches["f15i/fuel/bingo-index"] = clampf(float(f15.get("bingo_lb", 0.0)), 0.0, 14000.0)
	var g: PackedFloat32Array = f15.get("fuel_gauge", PackedFloat32Array([0, 0, 0, 0]))
	for i in 3:
		var l: Label3D = _readouts.get(["fuel_total", "fuel_left", "fuel_right"][i])
		if l != null:
			l.text = "%05d" % (roundi(g[i + 1] / 10.0) * 10)
	if _readouts.has("vtrs_min") and cockpit.mpd != null:
		_readouts.vtrs_min.text = "%02d" % ceili(float(cockpit.mpd.vtrs().tape_min))
	if not cockpit.displays.is_empty():
		_f15c_hsi()
	# the air data instruments' OFF flags: no power, or what they show not valid
	switches["f15/flag/adc"] = float(cockpit.power < 2 or cockpit.adc_out)


## The F-15C's horizontal situation indicator's hands (tools/f15c/cockpit3d.py hsi_hands) from the cockpit's course,
## command heading and steering source: deg from the lubber line; the deviation bar -1..1, two dots either way;
## the flags (1: no power).
func _f15c_hsi() -> void:
	var v: Dictionary = cockpit.hsi_hands()
	for k in v:
		switches["f15c/hsi/" + k] = v[k]


func _attach_emd(model: Node3D) -> void:
	_emd_mat = null
	_emd = []
	var screen := model.find_child("EMD", true, false) as MeshInstance3D
	var mat := screen.material_override as StandardMaterial3D if screen != null else null
	if mat == null or not meta.get("blank", {}).has("EMD"):
		return
	_fit_uvs(screen, model.get_child(0) as Node3D)
	var vp := SubViewport.new()
	vp.size = Vector2i(SCREEN_PX, roundi(SCREEN_PX * 88.0 / 94.0))  # the glass's 94 x 88 (tools/f15i/cockpit3d.py)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE  # again on each change of readouts (f15_emd.gd)
	add_child(vp)
	var e := preload("res://shared/cockpit/f15_emd.gd").new()
	var glow: Array = meta.blank.EMD
	e.glow = Color(glow[0], glow[1], glow[2])
	e.cockpit = cockpit
	e.mat = mat
	e.size = Vector2(vp.size)
	vp.add_child(e)
	mat.emission = Color.WHITE
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY  # the picture times white: the picture
	mat.emission_texture = vp.get_texture()
	_emd_mat = mat
	_emd = [screen] + _uv_frame(screen)


## The bezel's shadow round a display's glass, over its picture: <model>.json "glass_edge" [its width as a share of the
## glass, its darkness], none without it (the F-15C Baz's has it).
func _glass_edge(vp: SubViewport) -> void:
	if not meta.has("glass_edge"):
		return
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_SQUARE
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0, 0, 0, 0))  # (Color.TRANSPARENT is white)
	g.gradient.set_color(1, Color(0, 0, 0, float(meta.glass_edge[1])))
	g.gradient.set_offset(0, 1.0 - 2.0 * float(meta.glass_edge[0]))
	var t := TextureRect.new()
	t.texture = g
	t.size = Vector2(vp.size)
	vp.add_child(t)


## A SubViewport of `px` drawn on `screen` (emissive, under the glass's sheen), a child of this node.
func _screen_viewport(screen: MeshInstance3D, px: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission_texture = vp.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = mat
	_screen_mats.append(mat)
	return vp


## The displays' pictures for Modern IAF's other monitors (modern-iaf/flight/monitor_window.gd): [[texture, region
## (viewport px, empty = the whole picture), brightness]], the textures the 3D screens already show (no second draw):
## the MFDs left to right, or the panoramic display. `map`: only the display showing the moving map (an MFD on the
## HSD, the panoramic display's TSD portal), [] when none does. The brightness is the screen's own (dark unpowered,
## turned down at night). Each entry ends with its tap, Callable(px in the texture) -> bool, true when it hit: the
## panoramic display's own (pcd.gd click, as a click in the cockpit), on an MFD the push button whose label is there
## (_tap_mfd: the window shows no bezel).
func exported_displays(map: bool) -> Array:
	if not _pcd.is_empty():
		var p: Control = _pcd[0]
		var region := Rect2()
		if map:
			for i in p.main.size():
				if String(p.main[i]).begins_with("TSD") and p.shown(i):
					region = p.portals()[i]
			if region.size == Vector2.ZERO:
				return []
		return [[(_pcd[1] as SubViewport).get_texture(), region, _on_shown.x, p.click]]
	var out := []
	var screens := _screens.duplicate()
	screens.sort_custom(func(a, b): return a[0].index < b[0].index)
	for e in screens:
		if not map or e[0].page == Mfd.TSD:
			var m := e[2].material_override as StandardMaterial3D
			out.append(
				[(e[1] as SubViewport).get_texture(), Rect2(), m.emission_energy_multiplier, _tap_mfd.bind(e[0])]
			)
	return out


## A tap at `px` (the MFD's texture px) in a monitor's window: the push button whose label is under it pressed, as
## the panoramic display's portals take them (mfd.gd touch_osb, the cockpit's numbering); true when one was.
func _tap_mfd(px: Vector2, mfd: Control) -> bool:
	var osb := Mfd.touch_osb(px / mfd.screen_px)
	if osb > 0:
		mfd.press(osb)
	return osb > 0


## The F-35I's displays: a matte anti-reflective glass, black by day (at roughness 0.25 the glass mirrored the sky and
## its black read navy), a faint broad sheen left (cockpit3d_screen.gdshader: roughness 0.7, specular 0.12). Drawn
## SCREEN_PULL of their distance nearer the eye along its ray, so their cases never win the depth test (the shader); no
## shadow: the pull would move it.
func _matte(screen: MeshInstance3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(SCREEN_SHADER)
	mat.set_shader_parameter("screen", (screen.material_override as StandardMaterial3D).emission_texture)
	mat.set_shader_parameter("pull", SCREEN_PULL)
	screen.material_override = mat
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The F-15I's screens (tools/f15i/cockpit3d.py) take their UVs from the panel's atlas, one point for the whole glass:
## UVs 0..1 across the glass as the pilot sees it (the model root's right and up), for the display's picture.
func _fit_uvs(screen: MeshInstance3D, root: Node3D) -> void:
	var a := screen.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var to_root := root.global_transform.affine_inverse() * screen.global_transform
	var q := PackedVector2Array()
	var box := Rect2()
	for i in p.size():
		var r := to_root * p[i]
		q.append(Vector2(r.x, -r.y))
		box = Rect2(q[i], Vector2.ZERO) if i == 0 else box.expand(q[i])
	var t := PackedVector2Array()
	for v in q:
		t.append((v - box.position) / box.size)
	a[Mesh.ARRAY_TEX_UV] = t
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	screen.mesh = m


## The screen's UV frame (its quad: local = origin + u · U + v · V), for the clicks and the buttons' places:
## [origin, u, v].
func _uv_frame(screen: MeshInstance3D) -> Array:
	var a := screen.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var t: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var j := 1
	while j < t.size() - 2 and t[j].is_equal_approx(t[0]):  # a model's repeated corners (the F-15I's)
		j += 1
	var k := j + 1
	for i in range(j + 1, p.size()):
		var d1 := t[j] - t[0]
		var d2 := t[i] - t[0]
		if absf(d1.cross(d2)) > absf((t[j] - t[0]).cross(t[k] - t[0])):
			k = i
	var m := Transform2D(t[j] - t[0], t[k] - t[0], Vector2.ZERO).affine_inverse()
	var e1 := p[j] - p[0]
	var e2 := p[k] - p[0]
	var u := e1 * m.x.x + e2 * m.x.y
	var v := e1 * m.y.x + e2 * m.y.y
	return [p[0] - u * t[0].x - v * t[0].y, u, v]


## A point (global) on a screen's plane -> its UV (0..1 across the screen; entry as _screens').
func _uv(entry: Array, world: Vector3) -> Vector2:
	var screen: MeshInstance3D = entry[2]
	var q: Vector3 = screen.global_transform.affine_inverse() * world - entry[3]
	var u: Vector3 = entry[4]
	var v: Vector3 = entry[5]
	# Solve q = a·u + b·v in the plane (least squares).
	var uu := u.dot(u)
	var uv := u.dot(v)
	var vv := v.dot(v)
	var det := uu * vv - uv * uv
	var a := (q.dot(u) * vv - q.dot(v) * uv) / det
	var b := (q.dot(v) * uu - q.dot(u) * uv) / det
	return Vector2(a, b)


## Ours, the full MFD view (terrain_view.gd _mfd_step): display `i` (0 the left MFD, 1 the right one; the panoramic
## display for both) with its push buttons, in the cockpit-view model's frame (this node's parent's): [centre, normal
## toward the seat, half its width, half its height] (m); [] with no such display.
func display_frame(i: int) -> Array:
	var e := _pcd
	if e.is_empty():
		# By the display's own index (mfd.gd: 0 left, 1 right, 2 the F-15I's centre one), not by its place.
		var at := _screens.filter(func(x): return x[0].index == i)
		if at.is_empty():
			return []
		e = at[0]
	var box := Rect2(0, 0, 1, 1)
	for osb in e[6] if e.size() > 6 else {}:
		box = box.expand(e[6][osb] / Mfd.SIZE)
	box = box.grow(DISPLAY_EDGE)
	var t := _to_top(e[2])
	var u: Vector3 = t.basis * e[4]
	var v: Vector3 = t.basis * e[5]
	var n := u.cross(v).normalized()
	var c := box.get_center()
	return [
		t * (e[3] + e[4] * c.x + e[5] * c.y),
		n if n.z > 0.0 else -n,  # the seat is aft of every display
		u.length() * box.size.x / 2.0,
		v.length() * box.size.y / 2.0
	]


## A display's rim past its outermost push buttons' centres (their caps, the rockers at the corners), of its screen.
const DISPLAY_EDGE := 0.08


func _to_top(n: Node3D) -> Transform3D:
	var top: Node3D = get_parent() if get_parent() is Node3D else self
	return top.global_transform.affine_inverse() * n.global_transform


## The MFD nodes back on the 2D panel (the jet changed): they outlive this node.
func release() -> void:
	for e in _screens:
		if is_instance_valid(e[0]):
			e[0].screen_px = 0.0
			e[0].reparent(cockpit, false)
			cockpit.move_child(e[0], cockpit.hud.get_index())
	_screens.clear()
	if not _pcd.is_empty() and is_instance_valid(_pcd[0]):
		_pcd[0].screen_px = 0.0
		_pcd[0].reparent(cockpit, false)
		cockpit.move_child(_pcd[0], cockpit.hud.get_index())
		if is_instance_valid(cockpit._pcd_sheen):
			cockpit._pcd_sheen.screen_px = 0.0
	_pcd.clear()
	if cockpit != null:
		cockpit.hud_clip = null
		cockpit.hud_on_glass = false
		cockpit.helmet_blanked = false
		cockpit.zoom = clampf(cockpit.zoom, cockpit.ZOOM_MIN, cockpit.ZOOM_MAX)  # past the wide view or true size: 3D only
		cockpit.hud.modulate.a = 1.0  # the BRT wheel's (_lighting)


func _process(delta: float) -> void:
	if cockpit == null:
		return
	if not _sight_todo.is_empty():
		_sight_more()
	if clickable != null:
		clickable.sync()  # the switches wired to a system show its state
		_systems(delta)
	if _rules != null:  # the frame's rules in Rust (IafCockpit3d): the parts that moved, the lamps, the scrolls
		_hotas()
		_in = _inputs()
		if _needs.has("eng_fire_l"):  # the F-15I: its own cautions light MASTER CAUTION (docs/f15i.md §4.1)
			var tv := _tv()
			if tv != null and tv.get("flight") != null:
				jet_cautions = tv.flight.f15_cautions()
				if cockpit.ufc != null and cockpit.ufc.f15_mode4_caution():
					jet_cautions.append("IFF MODE 4")
				if tv.get("f15_auto_plt"):  # the paddle's disengagement (TO 1F-15E-1 p. 1-124)
					jet_cautions.append_array(["AUTO PLT", "FLT CONTR"])
				if cockpit.mpd != null:  # ATDP TEST selected on the ENG format
					var on := bool(
						cockpit.mpd.atdp(tv.flight_state().on_ground, float(cockpit.state.get("ground_kt", 0.0))).on
					)
					if on != (int(tv.flight.switch("atdp_test")) == 1):
						tv.flight.set_switch("atdp_test", int(on))
				_rules.set_jet_cautions(jet_cautions)
				if cockpit.mpd != null:  # the MPD / MPCD cautions (IafMpd; only the MPCD on the emergency generator)
					var p: Dictionary = tv.flight.twin_power()
					var gens: Array = p.get("gen_on", [true, true])
					cockpit.mpd.set_cautions(
						jet_cautions, not gens[0] and not gens[1] and bool(p.get("emer_gen", false))
					)
				_f15_levers(tv)
		_frame = _rules.step(_in, switches, cockpit.pfl_flags(), clickable != null and switches.has(EPU_SW))
		var moved: PackedInt32Array = _frame[0]
		var xfs: Array = _frame[1]
		for i in moved.size():
			_anims[moved[i]][0].transform = xfs[i]
		_update_instruments()
	_pilot_throttle()
	_pilot_stick()
	cockpit.view_shift = _nose_shift()
	if cockpit.view_mode == 0:
		cockpit.position = cockpit.view_shift  # this frame's (cockpit.gd may have run before the camera moved)
	cockpit.hud_clip = _glass_outline()
	cockpit.helmet_blanked = cockpit.dash() and _sight_in_cockpit()
	_lighting()


## Ours, the F-15I's grips' switches (<model>.json `hotas`, docs/f15i.md §4.1): each pressed while a key whose
## command it stands for is held; the thumbwheel turned by the sign of its key's third value. The key records per
## switch are found once, and again when the key table is reloaded.
func _hotas() -> void:
	var tv := _tv()
	if not meta.has("hotas") or tv == null or tv.get("keys") == null:
		return
	if _hotas_keys.is_empty() or _hotas_table != tv.keys:
		_hotas_table = tv.keys
		_hotas_keys.clear()
		for node in meta.hotas:
			var h: Dictionary = meta.hotas[node]
			var recs := []
			for i in tv.keys.records.size():
				var press: Array = tv.keys.records[i].press
				if h.held.any(func(c): return _prefix(c, press)):
					recs.append([i, signf(float(press[2])) if h.turn else 1.0])
			_hotas_keys[h.prop] = recs
	for prop in _hotas_keys:
		var v := 0.0
		for r in _hotas_keys[prop]:
			if tv.keys.held(r[0], Settings.key_bindings):
				v = r[1]
		switches[prop] = v


## A key command `c` ([command] or [command, p1]) that `press` begins with.
static func _prefix(c: Array, press: Array) -> bool:
	if c.size() > press.size():
		return false
	for k in c.size():
		if int(c[k]) != int(press[k]):
			return false
	return true


var _hotas_keys := {}  # the grips' switches' props -> [[key record, value]] (_hotas)
var _hotas_table: RefCounted  # the key table they were found in


## The share (0..1) of the eye's move from `from` to `to` (points in the cockpit-view model's frame, this node's
## parent's) that keeps it clear of the cockpit's surfaces (the cockpit-view model's and this cockpit's meshes within
## ROOM_M of the seat's eye, but the pilot's body): no surface within LEAN_MARGIN of the eye in LEAN_DIRS, and none
## across the way there; the largest such share, halved down to LEAN_STEPS times. The margin is past the camera's near
## plane (0.1 m), which cut into a sill the eye came close to (the first try tested the way only: the eye stopped short
## of nothing beside it and saw the console's sill cut).
func lean_clear(from_l: Vector3, to_l: Vector3) -> float:
	if (to_l - from_l).length() < 0.0001:
		return 1.0
	if from_l.is_equal_approx(_clear_for[0]) and to_l.is_equal_approx(_clear_for[1]):
		return _clear_for[2]  # the head held still: last frame's answer
	var top: Node3D = get_parent() if get_parent() is Node3D else self
	var from := top.global_transform * from_l
	var to := top.global_transform * to_l
	if _room.is_empty():
		for mi: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			var near_eye := mi.global_transform * mi.get_aabb()
			if mi.mesh != null and near_eye.grow(ROOM_M).has_point(from):
				if pilot_body == null or not pilot_body.is_ancestor_of(mi):
					_room.append([mi, mi.mesh.generate_triangle_mesh()])
	# Surfaces already within the margin of the start (the neck's bend looking down) do not hold the lean back: only
	# crossing them does.
	var near_start := _room.filter(func(e): return not _clear_at(from, from, [e]))
	var lo := 1.0 if _clear_at(from, to, [], near_start) else 0.0
	var hi := 1.0
	for i in LEAN_STEPS if lo < 1.0 else 0:
		var t := (lo + hi) / 2.0
		if _clear_at(from, from.lerp(to, t), [], near_start):
			lo = t
		else:
			hi = t
	_clear_for = [from_l, to_l, lo]
	return lo


var _clear_for := [Vector3.INF, Vector3.INF, 1.0]  # lean_clear's last question and answer

## The cockpit's surfaces within this far (m) of the seat's eye are the lean's room.
const ROOM_M := 0.6
const LEAN_STEPS := 6
## The directions the eye keeps LEAN_MARGIN clear in, in the cockpit's frame: the axes and the cube's corners.
const LEAN_DIRS: Array[Vector3] = [
	Vector3.LEFT,
	Vector3.RIGHT,
	Vector3.UP,
	Vector3.DOWN,
	Vector3.FORWARD,
	Vector3.BACK,
	Vector3(1, 1, 1),
	Vector3(1, 1, -1),
	Vector3(1, -1, 1),
	Vector3(1, -1, -1),
	Vector3(-1, 1, 1),
	Vector3(-1, 1, -1),
	Vector3(-1, -1, 1),
	Vector3(-1, -1, -1),
]


## True when the eye at `at` has no surface within LEAN_MARGIN in LEAN_DIRS nor between `from` and it, of `room`
## ([] : the whole room); the meshes of `crossing_only` count only between `from` and `at`.
func _clear_at(from: Vector3, at: Vector3, room := [], crossing_only := []) -> bool:
	var around := []
	for d in LEAN_DIRS:
		around.append([at, at + (global_basis * d).normalized() * LEAN_MARGIN])
	for e in room if not room.is_empty() else _room:
		var mi: MeshInstance3D = e[0]
		if e[1] == null or not mi.is_visible_in_tree():
			continue
		var inv := mi.global_transform.affine_inverse()
		var segs := [[from, at]] if from != at else []
		if not e in crossing_only:
			segs.append_array(around)
		for sg in segs:
			if not e[1].intersect_segment(inv * sg[0], inv * sg[1]).is_empty():
				return false
	return true


## The pilot's body shown (`on`) or hidden: hidden while the head leans off the seat, as the body does not move with it
## and the eye would see from inside it (and so the glove no longer covers the panel under the throttle).
func show_body(on: bool) -> void:
	on = on and not (body_held or body_off or body_cue)
	if pilot_body != null and pilot_body.visible != on:
		pilot_body.visible = on


## True when the pilot's body, as posed (the left glove where the throttle's shape keys hold it), lies between the eye
## and the world point `p` (the F-16s' glove over MAIN PWR at OFF). Remade when a key's weight moves by 0.05.
func body_covers(p: Vector3) -> bool:
	if pilot_body == null or camera == null:
		return false
	var mix := Vector2.ZERO
	if _pilot != null:
		mix = Vector2(_pilot.get_blend_shape_value(_pilot_keys[0]), _pilot.get_blend_shape_value(_pilot_keys[1]))
	var d := (mix - _body_mix).abs()
	if _body_tris.is_empty() or maxf(d.x, d.y) > 0.05:
		_body_mix = mix
		_body_tris.clear()
		for mi: MeshInstance3D in pilot_body.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null:
				var m: Mesh = mi.bake_mesh_from_current_blend_shape_mix() if mi == _pilot else mi.mesh
				_body_tris.append([mi, m.generate_triangle_mesh()])
	var eye := camera.global_position
	for e in _body_tris:
		var inv: Transform3D = e[0].global_transform.affine_inverse()
		if e[1] != null and not e[1].intersect_segment(inv * eye, inv * p).is_empty():
			return true
	return false


## The left glove moved with the throttle's grip: the body's shape keys throttle_idle / throttle_full hold the glove at
## the grip's idle and full places (tools/f16d/pilot.py), weighted by the grip's place from the rest toward that one:
## the F-16's turn (f16.json's THROTTLE, degrees), the F-35I's slide (f35i.json's throttle, metres). The F-15I's OFF
## row is aft of idle: a weight above 1 there.
func _pilot_throttle() -> void:
	if _pilot == null:
		return
	var anims: Dictionary = meta.get("animations", {})
	var rec: Array = anims.get("THROTTLE", anims.get("throttle", []))
	if rec.is_empty():
		return
	var r: Dictionary = rec[0]
	var v := _angle(r)
	var ends := [float(r.get("offset", 0.0)), float(r.get("factor", 0.0)) + float(r.get("offset", 0.0))]
	if r.has("table"):  # its first row from input 0 up: idle
		ends = [r.table.filter(func(row: Array) -> bool: return row[0] >= 0.0)[0][1], r.table[-1][1]]
	for i in 2:
		_pilot.set_blend_shape_value(_pilot_keys[i], maxf(v / ends[i], 0.0) if ends[i] != 0.0 else 0.0)


## The right glove moved with the stick's grip (the F-15I's centre stick): each record of `side_stick` (pitch, roll)
## weights its shape key for that way (tools/f16d/pilot.py STICK) by the record's turn over its full turn.
func _pilot_stick() -> void:
	if _pilot == null or _pilot_stick_keys.is_empty():
		return
	var recs: Array = meta.animations.side_stick
	for k: Array in _pilot_stick_keys:
		var r: Dictionary = recs[k[0]]
		var t := (_angle(r) - float(r.get("offset", 0.0))) / float(r.factor)
		_pilot.set_blend_shape_value(k[1], clampf(t, 0.0, 1.0))
		_pilot.set_blend_shape_value(k[2], clampf(-t, 0.0, 1.0))


## The nose's place on the screen against its place with the head straight ahead (cockpit.view_shift); zero when the
## nose is behind the eye.
func _nose_shift() -> Vector2:
	var nose := camera.global_position - get_parent_node_3d().global_basis.z * 1000.0
	if camera.is_position_behind(nose):
		return Vector2.ZERO
	return camera.unproject_position(nose) - cockpit.boresight()


## The helmet display's cockpit blanking (docs/real-hud.md "DASH helmet"): true while the helmet's line of sight (the
## camera's axis) meets the cockpit's opaque surfaces (the canopy rail, the consoles, the panel, the pilot's body, the
## footwell): the cockpit-view model's within BLANK_M of the eye, this cockpit's own within BLANK_TUB_M, so the symbols
## never draw over the cockpit. Only with a combiner glass: the F-35I's
## helmet display draws everywhere.
func _sight_in_cockpit() -> bool:
	if _glass == null:
		return false
	var eye := camera.global_position
	for e in _sight_room:
		var mi: MeshInstance3D = e[0]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		var inv := mi.global_transform.affine_inverse()
		var a := inv * eye
		var b := inv * (eye - camera.global_basis.z * float(e[3]))
		# The box first: most meshes are nowhere near the line of sight.
		if not (e[2] as AABB).intersects_segment(a, b):
			continue
		if not e[1].intersect_segment(a, b).is_empty():
			return true
	return false


## The helmet's line of sight meets the cockpit-view model this close (m): the rail and the seat, not the wing or
## the nose; this cockpit's own tub within BLANK_TUB_M (its footwell ahead of the seat lies 1.1 m under the eye at
## true size, 2.2 m at World scale Original's ×2). Both in world metres.
const BLANK_M := 1.2
const BLANK_TUB_M := 2.5
## [MeshInstance3D, TriangleMesh, AABB, reach (m)] of the opaque cockpit surfaces (_sight_in_cockpit, setup).
var _sight_room := []
## The meshes _sight_room is still to take, SIGHT_PER_FRAME each frame (_sight_more).
var _sight_todo: Array = []
## Each mesh is read back from the GPU: the frame's first read waits for the GPU to finish its frames (≈ 0.12 s while
## the flight loads on the Iris Xe laptop), each one after about 5 ms. The F-16's cockpit at once took 0.9 s of one
## loading frame; 24 a frame keep each under 0.25 s (docs/rendering.md §1.6).
const SIGHT_PER_FRAME := 24


## The helmet display's blanking has every mesh (the flight's loading waits for it).
func sight_ready() -> bool:
	return _sight_todo.is_empty()


func _sight_more() -> void:
	for i in mini(SIGHT_PER_FRAME, _sight_todo.size()):
		var mi = _sight_todo.pop_back()
		if not is_instance_valid(mi):
			continue
		var tris := _opaque_tris(mi)
		if tris != null:
			_sight_room.append([mi, tris, mi.get_aabb(), BLANK_TUB_M if is_ancestor_of(mi) else BLANK_M])


## `mi`'s opaque surfaces as one TriangleMesh (null for none): no glass, no screen (a material_override).
func _opaque_tris(mi: MeshInstance3D) -> TriangleMesh:
	if mi.mesh == null or mi.material_override != null:
		return null
	var am := ArrayMesh.new()
	for i in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i) as BaseMaterial3D
		if mi.mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or (mat != null and _translucent(mat)):
			continue
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(i))
	return am.generate_triangle_mesh() if am.get_surface_count() > 0 else null


## The combiner glass's outline on the screen (px in the cockpit node); empty when out of sight.
func _glass_outline() -> PackedVector2Array:
	if not is_visible_in_tree() or not camera.current:
		return PackedVector2Array()
	if _glass == null:  # a helmet display only: the whole view
		var r := cockpit.get_viewport_rect()
		return PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)])
	# The glass's outline cut at the camera's near plane: its part in front of the eye (looking down at the dash the
	# glass's top passes behind the eye; dropping the whole outline then took the HUD off its glass, the Mac play
	# test's finding 10). The outline is the glass's own.
	var pts := PackedVector2Array()
	var xf := _glass.global_transform
	var eye := camera.global_transform
	var ahead := -eye.basis.z
	var near := camera.near * 1.01
	for i in _glass_pts.size():
		var a := xf * _glass_pts[i]
		var b := xf * _glass_pts[(i + 1) % _glass_pts.size()]
		var da := ahead.dot(a - eye.origin) - near
		var db := ahead.dot(b - eye.origin) - near
		if da >= 0.0:
			pts.append(camera.unproject_position(a) - cockpit.global_position)
		if (da >= 0.0) != (db >= 0.0):
			var c := a.lerp(b, da / (da - db))
			pts.append(camera.unproject_position(c) - cockpit.global_position)
	return pts if pts.size() >= 3 else PackedVector2Array()


## The combiner plate's own tinted layers (the F-16 model's `hud_edge` rim and `ac_tranbg` back faces) at `tint` of
## their opacity, on copies of their materials.
func _tint_plate(n: Node, tint: float) -> void:
	for mi: MeshInstance3D in n.find_children("HUD_*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m != null and (m.resource_name == "hud_edge" or m.resource_name.begins_with("ac_tranbg")):
				m = m.duplicate()
				m.albedo_color.a *= tint
				mi.set_surface_override_material(i, m)


## The convex hull of a flat mesh's points (`faces`), as one loop in its plane: the outline when _outline finds none.
static func _hull_loop(faces: PackedVector3Array) -> PackedVector3Array:
	if faces.size() < 3:
		return PackedVector3Array()
	var n := (faces[1] - faces[0]).cross(faces[2] - faces[0]).normalized()
	var u := (faces[1] - faces[0]).normalized()
	var v := n.cross(u)
	var flat := PackedVector2Array()
	for p in faces:
		flat.append(Vector2(u.dot(p - faces[0]), v.dot(p - faces[0])))
	var loop := PackedVector3Array()
	for q in Geometry2D.convex_hull(flat):
		loop.append(faces[0] + u * q.x + v * q.y)
	return loop


## The outline of a flat mesh (`faces`: three points per triangle) as one loop of points in order: its edges that
## belong to one triangle only, chained (points within 0.1 mm the same).
static func _outline(faces: PackedVector3Array) -> PackedVector3Array:
	var key := func(p: Vector3) -> Vector3i: return Vector3i((p * 10000.0).round())
	var count := {}
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a: Vector3i = key.call(faces[i + k])
			var b: Vector3i = key.call(faces[i + (k + 1) % 3])
			var e := [a, b] if a < b else [b, a]
			count[e] = count.get(e, 0) + 1
	var next := {}
	var at := {}
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a: Vector3i = key.call(faces[i + k])
			var b: Vector3i = key.call(faces[i + (k + 1) % 3])
			if count[[a, b] if a < b else [b, a]] == 1:
				next[a] = b
				at[a] = faces[i + k]
	var loop := PackedVector3Array()
	if next.is_empty():
		return loop
	var start: Vector3i = next.keys()[0]
	var p := start
	while loop.size() <= next.size():
		loop.append(at[p])
		p = next[p]
		if p == start or not next.has(p):
			break
	return loop


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if camera == null or not camera.current or not is_visible_in_tree():
		return
	var ray := _ray(event.position)
	if not _pcd.is_empty():
		var uv = _hit_uv(_pcd, ray)
		if uv != null and Rect2(0, 0, 1, 1).has_point(uv) and _pcd[0].click(uv * Vector2(_pcd[1].size)):
			get_viewport().set_input_as_handled()
		return
	if not _ufc.is_empty():  # the F-15I's UFC: the key nearest the click, within OSB_REACH
		var hit = _hit_uv(_ufc, ray)
		if hit != null:
			var at: Vector2 = hit * Mfd.SIZE
			var best := -1
			for k in _ufc[6]:
				if (
					at.distance_to(_ufc[6][k]) <= OSB_REACH
					and (best < 0 or at.distance_to(_ufc[6][k]) < at.distance_to(_ufc[6][best]))
				):
					best = k
			if best >= 0:
				command.call([250, best, 0])
				get_viewport().set_input_as_handled()
				return
	for e in _screens:
		var hit = _hit_uv(e, ray)
		if hit == null:
			continue
		var at: Vector2 = hit * Mfd.SIZE
		var buttons: Dictionary = e[6]
		for osb in buttons:
			if at.distance_to(buttons[osb]) <= OSB_REACH:
				e[0].press(osb)
				get_viewport().set_input_as_handled()
				return


## Where the ray (_ray) meets a screen's plane (entry as _screens'), as its UV; null when it runs parallel or away.
func _hit_uv(entry: Array, ray: Array):
	var screen: MeshInstance3D = entry[2]
	var plane := Plane(
		screen.global_transform.basis * (entry[4] as Vector3).cross(entry[5]).normalized(),
		screen.global_transform * (entry[3] as Vector3)
	)
	var hit = plane.intersects_ray(ray[0], ray[1])
	return null if hit == null else _uv(entry, hit)


## The ray (global origin, direction) through a viewport point, by the inverse of the projection unproject_position
## uses (Camera3D.project_ray_normal misses the frustum's offset the cockpit camera has).
func _ray(at: Vector2) -> Array:
	var size := camera.get_viewport().get_visible_rect().size
	var ndc := Vector2(at.x / size.x * 2.0 - 1.0, 1.0 - at.y / size.y * 2.0)
	var inv := camera.get_camera_projection().inverse()
	var pts := []
	for z in [-1.0, 1.0]:
		var h := inv * Vector4(ndc.x, ndc.y, z, 1.0)
		pts.append(camera.global_transform * (Vector3(h.x, h.y, h.z) / h.w))
	return [pts[0], (pts[1] - pts[0]).normalized()]


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## An animation's angle (deg; a translate's distance, m) for the cockpit state (IafCockpit3d.angle: FlightGear's
## table, else factor · value + offset, clamped; 0 with its switch unset).
func _angle(r: Dictionary) -> float:
	return _rules.angle(r, _in if not _in.is_empty() else _inputs(), switches)


## FlightGear's property from our cockpit state (IafCockpit3d.prop; the values the 2D panel's needles show).
func _prop(p: String) -> float:
	return _rules.prop(p, _inputs(), switches)


## The frame's cockpit state for IafCockpit3d, in its input_names' order (cockpit.gd state; the values the 2D panel's
## needles and lamps read). The costlier ones only when a lamp reads them.
func _inputs() -> PackedFloat64Array:
	var s: Dictionary = cockpit.state
	var better: Dictionary = s.get("better", {})
	var ar: Dictionary = s.get("ar", {})
	var ab: PackedFloat32Array = s.get("hyd_ab", PackedFloat32Array([0.0, 0.0]))
	var nozzle: Array = s.get("nozzle_oil", [0.0, 0.0])
	var temps: Array = s.get("engine_temp_c", [0.0])
	var engine_rpm: Array = s.get("engine_rpm", [s.get("rpm", 0.0), s.get("rpm", 0.0)])
	var engine_ff: Array = s.get("engine_ff_pph", [s.get("fuel_flow_pph", 0.0), s.get("fuel_flow_pph", 0.0)])
	var pnp: Vector2 = better.get("pnp_bars", Vector2.ZERO)
	var q := _fuel_qty()
	var legs: Array = cockpit.gear_legs
	var ind: Array = cockpit.indicators
	var twd := _twd()
	var tv := _tv()
	var a = tv.get("aircraft") if tv != null else null
	var st: Dictionary = {}
	if _needs.has("low_alt") and tv != null and tv.get("flight") != null:
		st = tv.flight_state()
	var agl = s.get("agl_ft") if cockpit.up("rdr_alt") else null
	var ecs_air := -1.0
	var av_bit := false
	var lox := _lox
	var oxy_psi := OXY_PSI
	var cabin: Dictionary = {}
	if tv != null and tv.get("flight") != null and tv.flight.has_method("cabin"):
		cabin = tv.flight.cabin()
	if not cabin.is_empty():
		ecs_air = float(bool(cabin.ecs_air))
		lox = float(cabin.lox_shown)
		oxy_psi = float(cabin.oxy_psi)
		_fog(float(cabin.fog) if fog_shown < 0.0 else fog_shown)
	var flaps := 0.0
	var to_trim := false
	var pitch_ratio := 1.0
	var gear_warning := false
	var sby := Vector3.ZERO
	var jfs_run := -1.0
	var vtrs: Dictionary = cockpit.mpd.vtrs() if cockpit.mpd != null else {}
	if _needs.has("flap_down") and tv != null and tv.get("flight") != null:  # the F-15I's cockpit
		var f15: Dictionary = tv.flight.f15_systems()
		av_bit = int(f15.get("bit", 0)) == 3
		flaps = float(f15.get("flaps", 0.0))
		to_trim = bool(f15.get("to_trim_light", false))
		sby = f15.get("sby", sby)
		pitch_ratio = float(f15.get("pitch_ratio", 1.0))
		jfs_run = float(bool(tv.flight.twin_power().get("jfs_ready", false)))
		gear_warning = cockpit.power >= 1 and bool(f15.get("gear_warning", false))
		cockpit.cas_bit = int(f15.get("bit", 0))
		cockpit.ahrs_hdg = float(f15.get("ahrs_heading", 0.0))
	# The F-15I's CHAFF / FLARE / MINIMUM lights: the counts (-1 no dispenser), the CMDS's BINGO, the time since a release.
	var cm := [-1.0, -1.0, 0.0, 0.0, 1e9, 1e9]
	var cm_running := false
	if (
		(_needs.has("cm_chaff") or _needs.has("cm_flare") or _needs.has("cm_minimum") or _needs.has("cm_program"))
		and tv != null
		and tv.get("weapons") != null
	):
		var w = tv.weapons
		for k in 2:
			if w.stores.stations.has(10 + k):
				cm[k] = float(w.stores.displayed(10 + k))
			cm[4 + k] = w.now - float(w.dispensed_at[k])
		if w.ews != null:
			var cs: Dictionary = w.ews.cmds_state()
			var bingo = cs.get("bingo", [0, 0])
			cm[2] = float(bingo[0])
			cm[3] = float(bingo[1])
			cm_running = bool(cs.get("running", false))
	var fuel_low := [false, false]
	if (_needs.has("caution_fwd_fuel_low") or _needs.has("caution_aft_fuel_low")) and tv != null:
		if tv.get("flight") != null:
			fuel_low = tv.flight.fuel_low()
	var stores := false
	if _needs.has("caution_stores_config") and _ours() and tv != null and tv.get("weapons") != null:
		stores = bool(tv.cat3) != (tv.weapons.stores.loading_category() == 3)
	var bit := false
	if _needs.has("flcs_bit_fail"):
		bit = cockpit.mfds.any(func(m): return m.get("real_fmt") != null and m.real_fmt._bit() == "FAIL")
	var launch := false
	if _needs.has("rwr_launch"):
		launch = cockpit.rwr.any(func(e): return e.active and e.launch)
	var phase := ["off", "starter", "running"].find(String(s.get("start_phase", "running")))
	return PackedFloat64Array(
		[
			float(s.get("ias_kt", 0.0)),
			Gauges.altitude(cockpit),
			float(s.get("mach", 0.0)),
			float(s.get("vs_fpm", 0.0)),
			float(s.get("rpm", 0.0)),
			float(temps[0]),
			float(nozzle[0]),
			float(nozzle[1]),
			float(s.get("roll", 0.0)),
			float(s.get("pitch", 0.0)),
			cockpit.true_deg(float(s.get("heading", 0.0))),  # the standby compass reads true
			float(s.get("throttle", 0.0)),
			float(s.get("afterburner", 0)),
			float(s.get("tod", 0.0)),
			float(controls.get("stick_y", 0.0)),
			float(controls.get("stick_x", 0.0)),
			Settings.hud_brightness,
			Settings.mfd_brightness,
			float(Settings.hud_brt_switch),
			float(s.get("yaw_rate_dps", 0.0)),
			float(s.get("lateral_g", 0.0)),
			float(s.get("normal_g", 1.0)),
			float(_ils_live()),
			pnp.x,
			pnp.y,
			ab[0] if ab.size() > 0 else 0.0,
			ab[1] if ab.size() > 1 else 0.0,
			ab[2] if ab.size() > 2 else (ab[0] if ab.size() > 0 else 0.0),
			float(s.get("cabin_alt_ft", 0.0)),
			float(s.get("alt_ft", 0.0)),
			_hydrazine_min,
			lox,
			float(cockpit.gear_handle_down),
			float(s.get("aoa", 0.0)),
			q.x,
			q.y,
			q.z,
			float(s.get("fuel_flow_pph", 0.0)),
			float(cockpit.power),
			float(bool(ind[0])),
			float(bool(ind[1])),
			float(bool(ind[2])),
			float(bool(ind[6])),
			float(bool(better.get("flcs", false))),
			float(bool(better.get("to_ldg_config", false))),
			float(bool(better.get("ar_nws", false))),
			float(better.get("hyd", HYD_LOW)),
			float(int(better.get("aoa_index", 0))),
			float(bool(ar.get("contact", false))),
			float(bool(ar.get("disc", false))),
			float(phase if phase >= 0 else 3),
			float(int(legs[0])),
			float(int(legs[1])),
			float(int(legs[2])),
			float(String(cockpit.nav.get("fly_up", "")) == "TF FAIL"),
			float(bool(cockpit.nav.get("active", false)) and bool(cockpit.nav.get("operating", false))),
			# The F-16's CANOPY light with its canopy jettisoned: not down and locked (the F-15I's stays as it was).
			1.0 if _canopy_off and cockpit.mpd == null else (float(a.get("canopy_open")) if a != null else 0.0),
			float(bit),
			float(cockpit.up("ufc")),
			float(bool(twd.get("open", true))),
			float(bool(twd.get("unknowns", false))),
			float(bool(twd.get("sep", false))),
			float(bool(twd.get("testing", false))),
			float(bool(fuel_low[0])),
			float(bool(fuel_low[1])),
			float(stores),
			float(Time.get_ticks_msec()),
			float(s.get("tas_kt", 0.0)),
			float(launch),
			float(bool(epu.commanded)),
			float(bool(epu.hydrazine)),
			float(bool(epu.run)),
			float(not cockpit.systems.is_empty()),
			float(lamp_test),
			float(cockpit.ufc_state.get("alow_ft", 0.0)) if bool(cockpit.ufc_state.get("law", false)) else -1.0,
			float(agl) if agl != null else -1.0,
			float(not bool(st.get("on_ground", true))),
			float(bool(cockpit.ufc_state.get("emis", false))),
			cm[0],
			cm[1],
			cm[2],
			cm[3],
			cm[4],
			cm[5],
			ecs_air,
			float(av_bit),
			float(bool(ind[3])),
			float(bool(ind[4])),
			float(cm_running),
			float(bool(ar.get("door", false)) and not bool(ar.get("oride", false)) and ar_hydraulics()),  # READY
			float(cockpit.mpd.state(0).master) if cockpit.mpd != null else -1.0,
			float(float(cockpit.radar.get("lock_m", -1.0)) >= 0.0),
			float(bool(cockpit.weapons.get("shoot", false))),
			float(cockpit.up("mmc")),
			float(cockpit.hud.hud_failed()),
			flaps,
			float(cockpit.nav.get("scp_ft", -1.0)) if bool(cockpit.nav.get("operating", false)) else -1.0,
			float(to_trim),
			float(bool(vtrs.get("recording", {}).get("any", false))),
			float(bool(vtrs.get("eot", false))),
			oxy_psi,
			pitch_ratio,
			float(gear_warning),
			jfs_run,
			engine_rpm[0],
			engine_rpm[1],
			float(temps[-1]),
			float(nozzle[-2]),
			float(nozzle[-1]),
			engine_ff[0],
			engine_ff[1],
			float(bool(s.get("engine_sec", false))),
			float(s.get("main_ias_kt", 0.0)),
			float(s.get("main_alt_ft", 0.0)),
			float(bool(cockpit.ins15.get("m4_light", false))),
			float(String(cockpit.nav.get("fly_up", "")) == "OBSTACLE"),
			sby.x,
			sby.y,
			sby.z,
		]
	)


# The lamps, the AoA tape and the canvas displays (docs/cockpit.md "3D cockpit"): <model>.json `lamps` (node ->
# {key, hide, colour}), `textures` (node -> FlightGear's texture scrolls) and the display nodes.
const Display := preload("res://shared/cockpit/cockpit3d_display.gd")
## The displays' SubViewports (px): the RWR scope's and the EHSI's square faces, the DED's 24 x 5 characters, the
## pilot fault list display's (FlightGear's PFD canvas, 256 x 128).
const DISPLAYS := {
	"RWR_scope": [Display.Kind.RWR, Vector2i(256, 256)],
	"EHSI_screen": [Display.Kind.EHSI, Vector2i(256, 256)],
	"DED_screen": [Display.Kind.DED, Vector2i(384, 128)],
	"PFD_screen": [Display.Kind.PFL, Vector2i(256, 128)],
}
## Lamp key -> [[node, hide (shown only when lit), its surfaces' materials]]; what they showed (tests).
var _lamps := {}
## The rules in Rust (IafCockpit3d, _setup_rules), this frame's inputs (_inputs) and results (its step), the panel's
## lamp keys in its order, and the lamp keys this cockpit has.
var _rules: RefCounted
var _in := PackedFloat64Array()
var _frame := []
## The F-15I's own cautions this frame (IafFlight.f15_cautions), shared with its voice warnings (flight_sounds.gd).
var jet_cautions := PackedStringArray()
var _lamp_keys := []
var _needs := {}
## The caution lamps lit: key -> acknowledged (IafCockpit3d; tests).
var _cautions: Dictionary:
	get:
		return _rules.cautions() if _rules != null else {}
var lamps_lit := {}
## The MAL & IND LTS test held (cockpit3d_controls.gd): every lamp lit, with power.
var lamp_test := false
## An always-shown lamp's material drawn lit (FlightGear's sheet paints the F-16's gear lamps lit green, the gear
## handle's light is plain red; the F-15I's and the F-35I's lenses are drawn dark, lit by their emission): material ->
## its lit albedo, darkened by LAMP_OFF while the lamp is off (an unlit lens; inferred).
var _lamp_albedo := {}
const LAMP_OFF := 0.7
## The panels' lamps drawn as their sheet paints them while off (the lights audit, 2026-11-17: the ELEC, EPU, FLCS, AVTR
## and ECM panels' and the threat warning panel's legends, as the cockpit showed them before they became lamps); lit,
## they glow.
const SHEET_KEPT := [
	"main_gen",
	"stby_gen",
	"flcs_pmg",
	"epu_gen",
	"epu_pmg",
	"to_flcs",
	"flcs_rly",
	"flcs_pwr",
	"jfs_run",
	"epu_run",
	"epu_hydrazine",
	"epu_air",
	"flcs_bit_fail",
	"flcs_bit_run",
	"avtr",
	"flcs_fail",
	"stby_gains",
	"ecm_panel",
	"twd_test",
	"twd_handoff"
]
## The AoA indexer's and the AR / NWS lamps lit by day, × their sheet: FlightGear's sheet paints their symbols dim (at
## their brightest, in linear light, the slow chevron's red 0.33, the donut 0.78, the fast chevron 0.9, the AR / NWS
## letters 0.07), so at the sheet's own level a lit one hardly showed against the sunlit glareshield. Each is raised to
## about 3 at its brightest, a lamp read in daylight (inferred); the black lens around the symbol (0.004) stays dark.
## The AR / NWS lamp to about 1: its lens's faint green at × 40 washed the letters' ground pale. At night they glow at
## the sheet's own level (the real units' dimmer; inferred). (The user's "barely visible" of 2026-11-16 was mostly the
## hoods hiding half of each symbol: tools/f16d/cockpit3d.py INDEXER_LIP.)
const INDEXER_GAIN := {"aoa_slow": 9.0, "aoa_on_speed": 4.0, "aoa_fast": 3.5, "ar_nws": 15.0}
## An unlit indexer lamp's sheet darkened this much: its lens dark. LAMP_OFF's 30 % left the unlit donut a clear green,
## as bright as the lit chevron beside it.
const INDEXER_OFF := 0.92
## [node, records, its surfaces' materials] per scrolled texture.
var _scrolls := []
## Display node name -> the Display drawing it.
var displays := {}
## The parts shown only with their key on (<model>.json `shown`: the ADI's ILS bars): [node, key].
var _shown := []


func _setup_instruments(model: Node3D) -> void:
	var lamps: Dictionary = meta.get("lamps", {})
	for name in lamps:
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi == null:
			continue
		var rec: Dictionary = lamps[name]
		var c: Array = rec.colour
		var mats := _own_materials(mi)
		for m in mats:
			m.emission_enabled = true
			# Its texture × its colour (FlightGear's emission). Godot's default adds the two: the colour (white on the
			# AoA indexer) lit the whole face white (until 2026-11-02).
			# A lens without a texture (the F-15I's and the F-35I's) glows by its colour alone: multiplied by the
			# missing texture (black) it stayed dark, the lamp test included.
			if m.albedo_texture != null:
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				m.emission_texture = m.albedo_texture
			m.emission = Color(c[0], c[1], c[2])
			if not rec.hide and m.albedo_color.v > 0.5 and rec.key not in SHEET_KEPT:
				_lamp_albedo[m] = m.albedo_color
		_lamps.get_or_add(rec.key, []).append([mi, bool(rec.hide), mats])
	var textures: Dictionary = meta.get("textures", {})
	for name in textures:
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi != null:
			_scrolls.append([mi, textures[name], _own_materials(mi)])
	for name in DISPLAYS:
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi != null:
			_attach_display(mi, DISPLAYS[name][0], DISPLAYS[name][1])
	var shown: Dictionary = meta.get("shown", {})
	for name in shown:
		var n := model.find_child(name, true, false) as Node3D
		if n != null:
			_shown.append([n, shown[name]])


## Each surface's material copied into the node's own (it then changes alone).
func _own_materials(mi: MeshInstance3D) -> Array:
	var out := []
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		m = m.duplicate() if m is BaseMaterial3D else StandardMaterial3D.new()
		mi.set_surface_override_material(s, m)
		out.append(m)
	return out


## A Display drawn into a SubViewport whose texture lights `screen` (emissive), as the MFDs (_attach). The texture is
## stretched over the part of it the screen's UVs cover on the DED: FlightGear's DED canvas fills only its top two
## thirds (v to 0.673), so the drawing over the whole texture lost lines 4 and 5; stretched, its 384 x 128 px meet the
## screen's 88 x 29 mm with square pixels. The fault list keeps FlightGear's canvas (_pfl lays its lines out in that
## top part); the RWR scope's and EHSI's UVs cover their screens.
func _attach_display(screen: MeshInstance3D, kind: int, px: Vector2i) -> void:
	var d := Display.new(cockpit, kind, px)
	d.switches = switches
	_screen_viewport(screen, px).add_child(d)
	displays[String(screen.name)] = d
	var ext := uv_extent(screen.mesh)
	if kind == Display.Kind.DED and ext.x > 0.0 and ext.y > 0.0:
		(screen.material_override as StandardMaterial3D).uv1_scale = Vector3(1.0 / ext.x, 1.0 / ext.y, 1.0)
	if screen.name == "DED_screen":
		_ded_mat = screen.material_override
	if screen.name == "PFD_screen":
		_pfl_mat = screen.material_override
	if screen.name == "RWR_scope":
		_rwr_mat = screen.material_override


## The largest UV a mesh's surfaces use.
static func uv_extent(mesh: Mesh) -> Vector2:
	var m := Vector2.ZERO
	for s in mesh.get_surface_count():
		for uv: Vector2 in mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]:
			m = m.max(uv)
	return m


## The lamps a control's table row lights ("lamp": its key, "lit_uv": [u, v]): the ADV MODE button's STBY and ACTIVE
## legends; without "lit_uv" the part glows by its own sheet (the threat warning panel's PRI, UNK and SEP buttons, the
## left eyebrow's IFF light). FlightGear's sheet paints each legend lit beside its unlit one (its select shows the lit
## object, which the build leaves out with the lamps off); lit, the part's texture moves by `lit_uv` onto the lit legend
## and glows by it, unlit it stays as drawn under the cockpit's fill. [its own materials, key, the UV offset, their
## light passes].
var _legend_lamps := []
var _legends := {}  # _sharp_legends' table: a part with a lit legend has the way to it last


func _setup_legend_lamps(model: Node3D, rows: Dictionary) -> void:
	for name in rows:
		var r: Dictionary = rows[name]
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if r.has("lamp") and mi != null:
			var mats := _own_materials(mi)
			var at: Array = r.get("lit_uv", [0.0, 0.0])
			if _legends.get(name, []).size() > 4:
				at = _legends[name].slice(4)
			var uv := Vector3(float(at[0]), float(at[1]), 0.0)
			_legend_lamps.append([mats, r.lamp, uv, mats.map(func(m): return m.next_pass)])


## The lamps' brightness (the lights audit, part B): the lighting panel's MAL & IND LTS switch (BRT / DIM, sprung to
## its middle) sets every lamp but the indexers bright or dim and the level stays; DIM takes only with PRIMARY INST PNL
## on, and the lamps go back to bright with BRT, PRIMARY INST PNL off, FLOOD CONSOLES at full or the power off
## (FlightGear's f16.nas, from T.O. 1F-16A-1 page 1-155; its dim level 0.5). Its NVIS / NORMAL switch at NVIS holds
## them dim (inferred: the night vision goggles' cockpit). The INDV LTG CONT knob dims the AoA indexer and the AR / NWS
## light, BRT to DIM (to INDEXER_DIM; inferred).
const MAL_IND := "controls/lighting/lighting-panel/mal-ind-lts-brightness-switch"
const NVIS := "f16/avionics/nvis"
const INDEXER_KNOB := "f16/avionics/indv-ltg-brightness-switch"
const LAMP_DIM := 0.5
const INDEXER_DIM := 0.25
var lamp_level := 1.0


## The NVIS / NORMAL switch at NVIS (the goggles' glare, terrain_view.gd _goggles_frame).
func nvis() -> bool:
	return _knob(NVIS) > 0.5


## The cockpit's light suits the goggles: the NVIS switch at NVIS, or a cockpit without the switch (the F-15I's, lit for
## them throughout: docs/f15i.md §4).
func goggle_light() -> bool:
	return nvis() or not _rest.has(NVIS)


## The cockpit lit NVIS green (NVIS_FLOOD, NVIS_BACKLIGHT): the switch at NVIS in Modern IAF's F-16s; the 1998 game's
## 3D F-16 cockpit keeps its light.
func nvis_lit() -> bool:
	return nvis() and _ours()


func _lamp_level() -> float:
	if not _rest.has(MAL_IND):
		return 1.0
	var s := _knob(MAL_IND)
	var pri := _knob(PRI_PANEL)
	if s < -0.5 and pri > 0.0:
		lamp_level = LAMP_DIM
	if s > 0.5 or pri <= 0.0 or _knob(FLOOD_CONSOLE) >= 1.0 or cockpit.power < 1:
		lamp_level = 1.0
	return minf(lamp_level, LAMP_DIM if nvis() else 1.0)


## The F-15I's WARNING CAUTION knob (IafCockpit3d warn_lights, TO 1F-15E-1): the light of its lamps, MASTER CAUTION and
## the canopy bow's LOCK / SHOOT lights; ONE without the knob.
const F15_WARN := "f15i/console/lt_warn_caut"


func _warn_lights() -> Vector3:
	if not _rest.has(F15_WARN):
		return Vector3.ONE
	return _rules.warn_lights(_knob(F15_WARN), _knob(F15_LABELS[1]), _knob(F15_FLOOD), cockpit.power >= 1)


func _update_instruments() -> void:
	var warn := _lamp_level() * _warn_lights()
	var level := warn.x
	var indexers := lerpf(1.0, INDEXER_DIM, clampf(_knob(INDEXER_KNOB), 0.0, 1.0)) if _rest.has(INDEXER_KNOB) else 1.0
	var lit: PackedByteArray = _frame[2]
	var n := _lamp_keys.size()
	for j in _legend_lamps.size():
		var l: Array = _legend_lamps[j]
		var on: bool = lit[n + j] == 1
		lamps_lit[l[1]] = on
		for i in l[0].size():
			var m: BaseMaterial3D = l[0][i]
			m.uv1_offset = l[2] if on else Vector3.ZERO
			m.next_pass = null if on else l[3][i]  # lit: not shaded by the baked light
			if on or _lit.r >= 0.0:
				m.emission = Color.WHITE * level if on else _lit * (_gains.x if cockpit.night else 1.0)
	for k in n:
		var key: String = _lamp_keys[k]
		var on: bool = lit[k] == 1
		if key.ends_with("_unlit"):  # the caution panel's and ECM ENBL's unlit legends: shown while their lamp is dark
			for l in _lamps[key]:
				l[0].visible = not on
			continue
		lamps_lit[key] = on
		var bright: float = 1.0 if cockpit.night else float(INDEXER_GAIN.get(key, 1.0))
		var off: float = INDEXER_OFF if INDEXER_GAIN.has(key) else LAMP_OFF
		var lit_at := indexers if INDEXER_GAIN.has(key) else level
		match key:
			"master_caution":
				lit_at = warn.y
			"lock_shoot":
				lit_at = warn.z
			"hud_bit":
				lit_at = 1.0  # a magnetic ball, no light
		for l in _lamps[key]:
			if l[1]:
				l[0].visible = on
			for m in l[2]:
				m.emission_energy_multiplier = bright * lit_at if on else 0.0
				if _lamp_albedo.has(m):
					m.albedo_color = _lamp_albedo[m] if on else _lamp_albedo[m].darkened(off)
	var ils := _ils_live()
	for e in _shown:
		e[0].visible = ils if e[1] == "ils" else true
	# FlightGear's textranslate: the texture moved by factor · value + offset along its axis (IafCockpit3d).
	var scrolls: PackedVector3Array = _frame[3]
	for i in _scrolls.size():
		for m in _scrolls[i][2]:
			m.uv1_offset = scrolls[i]
			if _glows.has(m):
				_glows[m].set_shader_parameter("uv1_offset", scrolls[i])


## A lamp lit by the cockpit state the 2D panel's lamps read, the power aside (IafCockpit3d.lamp_on; the rules'
## sources in iaf-avionics cockpit3d.rs).
func _lamp_on(key: String) -> bool:
	return _rules.lamp_on(key, _inputs(), switches, cockpit.pfl_flags())


## Each of `keys` lit by this frame's cockpit state, 1 or 0 (the F-15I's voice warnings, flight_sounds.gd, one call a
## frame); empty before the first frame.
func lamps_now(keys: PackedStringArray) -> PackedByteArray:
	if _rules == null or _in.is_empty():
		return PackedByteArray()
	return _rules.lamps_on(keys, _in, switches, cockpit.pfl_flags())


## The air refuelling door's hydraulics: system B up (the slipway door, T.O. 1F-16A-1 p. 1-79; shared/ai/tanker.gd); the
## F-15I's utility system with its circuit A (TO 1F-15E-1 fig. 3-2; the lesson's second hydraulic failure shuts it).
func ar_hydraulics() -> bool:
	var ab: PackedFloat32Array = cockpit.state.get("hyd_ab", PackedFloat32Array([0.0, 0.0]))
	if ab.size() > 2:
		var utl_a: bool = cockpit.state.get("failures", {}).get("hyd", [true, true])[1]
		return utl_a and HYD_PSI * ab[2] > 1000.0
	return ab.size() > 1 and HYD_PSI * ab[1] > 1000.0


## HYD / OIL PRESS's threshold: 1000 psi in the game's pressure (bar, iaf_flight::instruments::hydraulic_pressure).
const HYD_LOW := 1000.0 / 14.504


## The cockpit's switch at `prop` on (its stored position, else the model's rest: off for every lamp switch).
func _sw(prop: String) -> bool:
	return float(switches.get(prop, 0.0)) > 0.5


## The flight scene (its weapons, aircraft), null without one.
func _tv() -> Object:
	return command.get_object() if command.is_valid() else null


## The engine start's phase (start.rs Phase::name; "running" for the original model).
func _phase() -> String:
	return String(cockpit.state.get("start_phase", "running"))


## The threat warning prime panel's state (ews.gd state "twd": open, unknowns, sep, testing), {} without one.
func _twd() -> Dictionary:
	return cockpit.ews.get("twd", {}) if cockpit.ews != null else {}


## MASTER CAUTION (or, `elec`, the ELEC panel's CAUTION RESET) pushed: the cautions lit acknowledged (IafCockpit3d: a
## new one lights MASTER CAUTION until pushed, FlightGear's failures.nas; ELEC SYS by the ELEC panel's CAUTION RESET
## only).
func acknowledge(elec := false) -> void:
	var tv := _tv()
	if not elec and tv != null and tv.get("f15_auto_plt"):  # MASTER CAUTION resets AUTO PLT
		tv.f15_auto_plt = false
	if _rules != null:
		_rules.acknowledge(elec)


## The ADI's ILS bars show while the HUD shows its ILS (NAV mode, the gear handle down: hud.gd; the ILS knob off its
## OFF stop), as the MiG-23's ПНП bars (gauges.gd pnp_live).
func _ils_live() -> bool:
	return int(cockpit.weapons.get("hud_mode", 0)) == 0 and cockpit.gear_handle_down and ils_power()


## The F-16's normal hydraulic pressure, psi (both systems).
const HYD_PSI := 3000.0
## The EPU fuel (hydrazine) gauge's full tank: FlightGear's 10 min (f16-base.xml hydrazine-minutes), the flight
## manual's "minimum operation of 10 minutes (HYDRAZN light on)" (_epu).
const EPU_FULL_MIN := 10.0
## The liquid oxygen quantity (FlightGear's full 5 L) where the flight model has no oxygen system (the 1998 one): full;
## the OXY QTY test drives the quantity's pointer down (_systems).
const LOX_FULL_L := 5.0
## The oxygen regulator's supply pressure, psi (FlightGear's), where the flight model has no oxygen system.
const OXY_PSI := 75.0

# The F-16s' controls that moved only until 2026-11-19 (modern-iaf/docs/cockpit.md §5.9), read each frame from
# `switches`: the EPU, the OXY QTY test, the LG warning horn and its silencer, the AUDIO panels' knobs, VOICE MESSAGE,
# GND JETT ENABLE. Only a cockpit whose controls hold the EPU switch (the F-16s' table) has them.
const EPU_SW := "fdm/jsbsim/elec/switches/epu"
const OXY_TEST := "controls/test/test-panel/oxy-test"
const HORN_CUTOUT := "controls/gear/gear-horn-cutout"
const VMS_INHIBIT := "f16/avionics/voice-msg-inhibit"
const GND_JETT := "f16/avionics/gnd-jett"
## The F-16's own autopilot (modern-iaf/docs/research/f16-autopilot.md): the PITCH and ROLL switches (FlightGear's
## properties; its model names the two nodes the other way round: `roll-hold-switch` is PITCH), AIR REFUEL.
const AP_PITCH := "f16/fcs/switch-pitch-block20"
const AIR_REFUEL := "systems/refuel/switch"
## The AUDIO panels' knobs with OFF at their stop (COMM 1, ILS, TACAN) and INTERCOM, and the position the model shows
## each at (f16.json `modelled`): there the sound keeps the game's own level (inferred), louder clockwise.
const AUDIO_KNOBS := {
	"comm1": ["instrumentation/comm[0]/volume", 0.36],
	"ils": ["f16/avionics/ils-volume", 0.48],
	"tacan": ["instrumentation/tacan/volume", 0.48],
	"intercom": ["f16/avionics/intercom-volume", 0.48],
}
## The quantity pointer's speed toward 0 while OXY QTY is held, and back after (L/s, inferred).
const LOX_TEST_LPS := 2.0
## Below this rpm the engine's bleed air does not turn the EPU and hydrazine helps it (inferred from the EPU check's
## "advance the throttle to idle rpm plus 10 percent", T.O. GR1F-16CJ-1 p. 2-19).
const EPU_BLEED_RPM := 0.8
## The generators on line from this rpm (start.rs JFS generator_rpm, 52 %).
const EPU_GEN_RPM := 0.52

var _lox := LOX_FULL_L
var _hydrazine_min := EPU_FULL_MIN
## The EPU this frame (_epu): commanded to run, burning hydrazine, running.
var epu := {"commanded": false, "hydrazine": false, "run": false}
var _horn_silenced := false
## The EPU switch at NORM or ON at some time since take-off (on the ground: now): at OFF in flight it then still starts
## with both generators off line (T.O. GR1F-16CJ-1 p. 1-99).
var _epu_armed := true


func _systems(delta: float) -> void:
	if not switches.has(EPU_SW):
		if cockpit.mpd != null and _tv() != null:
			ap_inputs(_tv())  # the F-15I's autopilot, every frame
			_f15c_systems(_tv())
		return
	_lox = move_toward(_lox, 0.0 if _sw(OXY_TEST) else LOX_FULL_L, LOX_TEST_LPS * delta)
	var tv := _tv()
	var st: Dictionary = tv.flight_state() if tv != null and tv.get("flight") != null else {}
	var ground := bool(st.get("on_ground", true))
	_epu(delta, ground)
	_forget_faults()
	# The LG warning horn sounds while TO/LDG CONFIG's gear condition holds; HORN SILENCER quiets it until that ends.
	var warn: bool = cockpit.power >= 1 and bool(cockpit.state.get("better", {}).get("to_ldg_config", false))
	_horn_silenced = warn and (_horn_silenced or _sw(HORN_CUTOUT))
	if tv == null:
		return
	if tv.get("sounds") != null:
		tv.sounds.gear_horn(warn and not _horn_silenced)
		tv.sounds.vms_inhibit = _sw(VMS_INHIBIT)
		tv.sounds.radio_gain = audio_gain("comm1")
	if tv.get("weapons") != null:
		tv.weapons.gnd_jett = _sw(GND_JETT)
		tv.weapons.rwr.intercom = audio_gain("intercom")
	ap_inputs(tv)


## The F-15C's gear warning tone and its holds going off by themselves (AUTO PLT; iaf-flight `SixDof::gear_warning`).
func _f15c_systems(tv: Object) -> void:
	if tv.get("flight") == null:
		return
	if tv.get("sounds") != null:
		tv.sounds.gear_horn(cockpit.power >= 1 and tv.flight.gear_tone())
	if tv.flight.take_ap_drop():
		tv.f15_auto_plt = true


## The autopilot's inputs each frame (IafFlight.set_ap_panel): the paddle and TRIM/AP DISC (the keys, terrain_view.gd),
## AIR REFUEL, the EHSI's heading marker and the steerpoint's bearing (the EHSI's NAV pointer, none until the INS
## navigates); and its FLCS A/P FAIL / DEGR for the fault list (cockpit.gd pfl_flags). `tv` is the command's target
## (_tv): the flight scene, or a test's stand-in without a flight, which leaves the autopilot alone.
func ap_inputs(tv: Object) -> void:
	if tv.get("flight") == null or not tv.has_method("set_ap_switch"):
		return
	if cockpit.mpd != null:
		tv.f15_ap_frame()
		return
	if not tv._ap_switches():
		return
	var steer := -1.0
	var route: Array = cockpit.steer_points() if cockpit.ins_nav() else []
	if not route.is_empty():
		steer = fposmod(float(Display.Hud.nav_cues(cockpit.state, route, cockpit.steer_index()).bearing_deg), 360.0)
	# The heading marker is set on the EHSI's true rose; the autopilot flies the grid's.
	var bug := float(switches.get(Display.HDG_BUG, -1.0))
	if bug >= 0.0:
		bug = fposmod(bug - float(cockpit.state.get("north", 0.0)), 360.0)
	tv.flight.set_ap_panel(tv.ap_paddle, tv.ap_disc, _sw(AIR_REFUEL), bug, steer)
	var ap: Dictionary = tv.flight.ap_state()
	cockpit.ap_faults = [bool(ap.get("fail", false)), bool(ap.get("degr", false))]


## The level of AUDIO_KNOBS `name`'s sound: 0 at OFF, 1 at the model's position (1 too in a cockpit without the knob).
func audio_gain(name: String) -> float:
	var k: Array = AUDIO_KNOBS[name]
	return float(switches.get(k[0], k[1])) / float(k[1])


## The EPU (T.O. GR1F-16CJ-1 p. 1-99): ON commands it to run; NORM, and OFF in flight after NORM since take-off, when
## the main and standby generators are off line in flight (the battery's power with the engine stopped, or both
## failed: damage 21). Below EPU_BLEED_RPM it burns hydrazine, EPU_FULL_MIN of it; with none left it runs only on
## bleed air.
func _epu(delta: float, ground: bool) -> void:
	var pos := roundi(_knob(EPU_SW))  # 0 OFF, 1 NORM, 2 ON
	var flags: Array = cockpit.damage_flags
	# The generators off line: in Modern IAF (per-system power, cockpit.systems) the engine below their 52 % with main
	# power on (start.rs JFS generator_rpm; not the displays' power, which the running EPU itself holds in the air);
	# in the original game the battery's power, as before; or both failed.
	var rpm_low := float(cockpit.state.get("rpm", 0.0)) < EPU_GEN_RPM
	var low: bool = rpm_low if not cockpit.systems.is_empty() else cockpit.power == 1
	# A lesson's failures: both generators off line; the EPU's automatic start may be lost (failures.rs gen_epu).
	var fail: Array = cockpit.failure_flags()
	var gens_out: bool = (
		(cockpit.power >= 1 and low) or (flags.size() > 21 and bool(flags[21])) or (fail[3] and fail[4])
	)
	var auto: bool = bool(cockpit.state.get("failures", {}).get("epu_auto", true))
	_epu_armed = pos >= 1 or (_epu_armed and not ground)
	var cmd: bool = cockpit.power >= 1 and (pos == 2 or (not ground and gens_out and _epu_armed and auto))
	var bleed := _phase() == "running" and float(cockpit.state.get("rpm", 0.0)) >= EPU_BLEED_RPM
	var hyd: bool = cmd and not bleed
	if hyd:
		_hydrazine_min = maxf(_hydrazine_min - delta / 60.0, 0.0)
	epu = {"commanded": cmd, "hydrazine": hyd, "run": cmd and (bleed or _hydrazine_min > 0.0)}
	# The flight model holds the displays' power on the running EPU in the air (IafFlight.set_epu).
	var tv := _tv()
	if tv != null and tv.get("flight") != null and tv.flight.has_method("set_epu"):
		tv.flight.set_epu(bool(epu.run))


## The ILS receiver powered (its AUDIO 2 knob off its OFF stop).
func ils_power() -> bool:
	if cockpit.mpd != null:  # the F-15I: MENU 2's ILS on its UFC (IafUfc state ils_on; docs/f15i.md §4.5)
		return bool(cockpit.ufc_state.get("ils_on", true))
	return audio_gain("ils") > 0.0


## F-ACK pushed (T.O. GR1F-16CJ-1 p. 1-146): the next page (three) of the pilot fault list acknowledged: off the list,
## its FAULT caution lamp out (IafCockpit3d) and MASTER CAUTION reset for those cautions; with none left to
## acknowledge, a fault recall: every active fault listed again, the lamps staying out. A fault no longer reported is
## forgotten (_systems).
func fault_ack() -> void:
	var waiting: Array = Display.pfl_faults(cockpit.pfl_flags()).filter(func(f): return not cockpit.pfl_acked.has(f[2]))
	if waiting.is_empty():
		cockpit.pfl_acked.clear()
		return
	var rows := PackedInt32Array()
	for f in waiting.slice(0, 3):
		cockpit.pfl_acked.append(f[2])
		rows.append(f[3])
	_rules.ack_faults(rows)  # their FAULT lamps out, the FAULT cautions acknowledged
	cockpit.indicators[0] = false  # the game's MASTER CAUTION of a hit


## The acknowledged faults off the list once no longer reported (the FAULT lamps' own: IafCockpit3d.step).
func _forget_faults() -> void:
	var active: Array = Display.pfl_faults(cockpit.pfl_flags()).map(func(f): return f[2])
	cockpit.pfl_acked = cockpit.pfl_acked.filter(func(t): return active.has(t))
