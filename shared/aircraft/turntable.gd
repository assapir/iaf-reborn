# A jet on show in the menus (Modern IAF's Hangar, modern-iaf/docs/front-end.md §12): the flight's own model
# (AircraftModel.create: the same file, descriptor and gear-down ground pose) with its stores hung as the flight hangs
# them (PlayerWeapons' store models, IafStores' slots, the lugged stores by their top), lit in a world of its own. It
# stands still; the player looks at it from any side: a mouse drag orbits the camera (all the way round, and from above
# and below within PITCH_MIN..PITCH_MAX), the wheel, a trackpad's scroll or pinch zoom (ZOOM_MIN..ZOOM_MAX), a gamepad's
# right stick orbits and its triggers zoom; with the focus the arrows (and the D-pad) orbit, + / − zoom; a double click,
# 0, Home or the right stick's click go back to the start view. A caller sets the start view through the static `yaw`,
# `pitch` and `zoom` before show_jet() (they carry over between pages, so the next jet is seen as the last one was).
#
# The SubViewport renders at the window's pixel size of this control (the front end lays out on a 1080-high canvas
# scaled to the window, so a SubViewportContainer would render at the canvas size and blur on a large screen), and only
# while this control is visible in the tree and the window is not minimised: hidden, freed or minimised, it draws
# nothing. `failed` after show_jet() when the model would not load: the caller shows a still picture instead.
#
# The jet comes in without holding a menu frame (_bring_in): its models parse on worker threads and its shaders and
# pipelines compile before it is drawn; `shown` and the signal `appeared` tell when, and the caller shows its still
# picture until then. On a first start it waits for the shader warm-up (docs/rendering.md §1.6 "The Hangar's jet").
#
# `below` (Modern IAF's Loadout screen, front-end.md §10.1): the jet seen straight from beneath, the nose up the
# screen, fixed (no orbit, no focus), lit from below, its weapon bays open with their stores in view; `points()` gives
# each station's place on the control.
extends TextureRect

const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")
const PlayerWeapons := preload("res://shared/weapons/player_weapons.gd")
const Stores := preload("res://shared/weapons/stores.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const TerrainPreload := preload("res://shared/terrain/terrain_preload.gd")
const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")
const RenderOptions := preload("res://shared/terrain/render_options.gd")

## The jet is drawn (or `failed`: its model would not load).
signal appeared

## The longest wait for the shader warm-up, seconds (90-115 s cold on the Iris Xe laptop; a machine too slow for its
## quick frames never starts it): then the jet comes in beside it.
const WARM_S := 240.0
## A menu frame's share for making materials, ms.
const FRAME_MS := 6

## The orbit by hand: degrees per pixel dragged, per arrow key press, and a second at the gamepad stick's full push.
const DRAG := 0.35
const KEY_STEP := 6.0
const STICK_SPEED := 120.0
const STICK_DEAD := 0.2
## The camera: its field of view and its direction from the jet's centre (a three-quarter view from the front, a
## little above), the distance in the jet's half-diagonals. SUN: the sun's energy.
const FOV := 28.0
const VIEW := Vector3(-1.0, 0.42, -1.05)
const DISTANCE := 3.0
const SUN := 1.6
## The camera's height over the jet's level, degrees: the start view's (VIEW's), and the limits (from beneath the
## belly to almost straight down on the jet; the camera's up never flips).
const PITCH_START := 16.15
const PITCH_MIN := -45.0
const PITCH_MAX := 80.0
## The distance's factor: the limits (the jet filling the view to well inside the frame; at ZOOM_MIN the camera stays
## out of the jet's bounding sphere), a wheel step's factor, and a second's at a full trigger.
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.6
const ZOOM_STEP := 1.1
const ZOOM_SPEED := 1.5
## The turn a first showing starts at: the nose toward the screen's left and a little toward the viewer (the menus'
## mock-ups: toward the jets' list), and in a right-to-left layout toward the right.
const START := -20.0
const START_RTL := 107.0

## The view now: the jet's turn and the camera's height (degrees), the distance's factor. Kept between pages, so a jet
## picked next is seen as the last one was (yaw NAN: not shown yet, the start view on the first showing).
static var yaw := NAN
static var pitch := PITCH_START
static var zoom := 1.0
## The layout `yaw` was set in: a switch of language turns the jet to the new layout's start (its nose toward the list).
static var _yaw_rtl := false

## Shows the jet in show_jet itself: the tests and pictures, which look at it at once.
static var at_once: bool = DisplayServer.get_name() == "headless" or Settings.isolated()

## When the run stops waiting for the warm-up (ticks, ms; 0 before the first wait): one wait of WARM_S, not one a jet.
static var _warm_end := 0
## The jets (their model files) this run compiled for the menus' view: they show at once.
static var _compiled := {}

var failed := false
## The view's picture is on the screen only then: one never drawn holds old video memory (coloured noise).
var shown := false:
	set(v):
		shown = v
		texture = vp.get_texture() if v else null
## Seen from beneath, fixed, the bays open (set before show_jet).
var below := false
## The light's energy from beneath when `below` (the aircraft definition's `below_light`; the sun's without).
var below_light := SUN
## Renders in a minimised window too (tests).
var ignore_minimised := false
var vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
## The jet's half-diagonal, metres (the camera's distance unit).
var _radius := 1.0
## The model shown, the sun and the stations' attach points (pylon 0..8 → model metres).
var _model: Node3D
var _sun: DirectionalLight3D
var _stations := {}


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	_sun = DirectionalLight3D.new()
	var sun := _sun
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = SUN
	sun.shadow_enabled = true
	vp.add_child(sun)
	_pivot = Node3D.new()
	vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = FOV
	vp.add_child(_cam)
	resized.connect(fit)
	visibility_changed.connect(_update_mode)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _ready() -> void:
	# The window's size (a resize keeps the canvas size under its scaling, so `resized` stays quiet) and minimising.
	get_viewport().size_changed.connect(fit)
	get_viewport().size_changed.connect(_update_mode)
	fit()
	_update_mode()


## The key of `show_jet`'s stores that puts the conformal tanks on.
const CFT := -1


## Shows plane folder `plane` (AircraftModel.plane_file's) with `stores`: {pylon 0..8 (A..I): {path (the weapon record's
## model), count, lugged (a bomb, tank or pod, hung by its top from the station's lugs), bomb (a bomb's rack layout),
## racked (on a rack: Stores.place)}}. The stores of the descriptor's `internal_stations` stay out of sight, in the
## shut bays, as in flight. False (and `failed`) when the model would not load; known only at `appeared` when the jet
## comes in over the next frames (not at_once).
func show_jet(plane: String, stores: Dictionary) -> bool:
	for c in _pivot.get_children():
		c.queue_free()
	shown = false
	if not at_once and not _compiled.has(_file(plane)):
		_bring_in(plane, stores)
		return true
	_build(plane, stores)
	shown = not failed
	return shown


## The jet over frames, each step off the main thread but for its own small part: the models parsed; their materials
## shaders compiled, FRAME_MS a frame; the jet built and in the world but out of the camera's and the sun's sight, so
## that Godot compiles its pipelines on its worker threads, for this view's sample count (PIPELINE_MSAA is the flight's
## otherwise: they compiled while drawing, one after the other); then in sight.
func _bring_in(plane: String, stores: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _warm_end == 0:
		_warm_end = Time.get_ticks_msec() + int(WARM_S * 1000.0)
	while not ShaderWarmup.ready() and Time.get_ticks_msec() < _warm_end:
		await tree.process_frame
	var files := files_of(plane, stores)
	Gltf.parse_ahead(files)
	while not files.all(Gltf.parsed_ahead):
		await tree.process_frame
	var made := {}
	var twins := []
	var began := Time.get_ticks_msec()
	for f in files:
		var model = Gltf.model(f)
		for m: Material in model[1].get_materials() if model != null else []:
			if m != null and not made.has(m):
				made[m] = true
				Settings.ran("jet material")
				twins.append_array(ShaderWarmup.compile_ahead(m))
				if Time.get_ticks_msec() - began >= FRAME_MS:
					await tree.process_frame
					began = Time.get_ticks_msec()
	await _settle(tree)
	ProjectSettings.set_setting(RenderOptions.PIPELINE_MSAA, vp.msaa_3d)
	_in_sight(false)
	_build(plane, stores)
	for i in 2:  # the frame that draws the empty view queues the compiles
		await tree.process_frame
	await _settle(tree)
	RenderOptions.sync_pipeline_samples()
	_in_sight(true)
	shown = not failed
	_compiled[files[0]] = true
	appeared.emit()


## The model files of plane folder `plane` with `stores` (show_jet's), the jet's first.
static func files_of(plane: String, stores: Dictionary) -> Array:
	var files := [_file(plane)]
	for i in stores:
		if i != CFT:
			var p := str(stores[i].path)
			files.append(Gltf.detailed(p) if Gltf.detailed(p) != "" else Gltf.objects_path(p))
	return files


static func _file(plane: String) -> String:
	return TerrainPreload._jet_model(plane, AircraftModel.load_descriptor(plane))


func _settle(tree: SceneTree) -> void:
	var seen := {}
	while not ShaderWarmup.settled(seen):
		await tree.process_frame


## The jet drawn, or in the world for its compiles only.
func _in_sight(on: bool) -> void:
	_cam.cull_mask = 0xFFFFF if on else 0
	_sun.shadow_caster_mask = 0xFFFFFFFF if on else 0


func _exit_tree() -> void:
	if not shown and not at_once:
		RenderOptions.sync_pipeline_samples()  # left while coming in


## The jet built and framed; false when its model would not load.
func _build(plane: String, stores: Dictionary) -> bool:
	var began := Time.get_ticks_msec()
	var m := AircraftModel.create(plane, -1, true)
	Settings.ran("jet model " + plane, began)
	failed = m == null
	if failed:
		_update_mode()
		return false
	_pivot.add_child(m)
	var desc := Stores.with_cft(m.desc, stores.has(CFT))
	if m.has_method("show_conformal_tanks"):
		m.show_conformal_tanks(stores.has(CFT))
	var internal := "" if below else str(desc.get("internal_stations", ""))
	_model = m
	_stations.clear()
	for i in Stores.PYLONS:
		var at = desc.get("stations", {}).get(Stores.FRAMES[i])
		if at is Array:
			_stations[i] = Vector3(at[0], at[1], at[2])
	if below and m.has_method("update"):
		# The weapon bays open (their doors' ramp at its end), as the flight opens them to release.
		m.update({"bay_open": true, "on_ground": true}, 0.0)
		m.settle()
	# The camera frames the jet alone, centred on the turn's axis: another load, and the still picture made with the unit
	# record's, stand in the same place at the same size.
	var box := Gltf.model_aabb(m)
	for i in stores:
		if i == CFT or Stores.LETTERS[i] in internal:
			continue
		var st: Dictionary = stores[i]
		var path := str(st.path)
		var p = desc.get("stations", {}).get(Stores.FRAMES[i])
		if not p is Array:
			continue
		var attach := Stores.attach_point(desc, i, path, st.lugged)
		var n := int(st.count)
		var at := {"index": i, "w": {"model_path": path}}
		at.merge(
			Stores.place(i, attach, n, st.bomb, path, PlayerWeapons._pilon_of(path), st.get("racked", false), desc)
		)
		var nodes: Array = PlayerWeapons.hang(at, m).nodes
		for k in nodes.size():
			nodes[k].visible = k < n  # as the flight shows them (PlayerWeapons._update_store_nodes)
		# A model's own pylon for the station shows while the station is loaded.
		var pylon := PlayerWeapons.station_pylon(m, i)
		if pylon != null:
			pylon.visible = true
	# The navigation lights and strobe (Night lights Detailed: billboards made for a sky behind them) would draw as dark
	# squares on the clear ground: off, as on a parked jet.
	for n in m._lights:
		n.visible = false
	m.position = -Vector3(box.get_center().x, box.get_center().y, box.get_center().z)
	_radius = box.size.length() * 0.5
	if below:
		# Straight up from beneath, the nose (−Z) up the screen, the jet filling the frame: the left wing shows on the
		# right, as seen from under it. The shared view (yaw, pitch, zoom) stays the Hangar's.
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pivot.rotation_degrees.y = 0.0
		_sun.rotation_degrees = Vector3(60, 25, 0)  # the light from beneath, on the side seen
		_sun.light_energy = below_light
		var span := maxf(box.size.x, box.size.z)
		_cam.position = Vector3(0, -span * 0.5 / tan(deg_to_rad(FOV) * 0.5) - box.size.y * 0.5, 0)
		_cam.look_at(Vector3.ZERO, Vector3.FORWARD)
		_update_mode()
		return true
	if is_nan(yaw) or _yaw_rtl != is_layout_rtl():
		yaw = START_RTL if is_layout_rtl() else START  # a caller's pitch and zoom kept
	_yaw_rtl = is_layout_rtl()
	_apply()
	_update_mode()
	return true


## Each station's place on this control (pylon 0..8 → px), from the camera; {} before a model shows.
func points() -> Dictionary:
	var out := {}
	if _model == null or not _cam.is_inside_tree():
		return out
	var k := size / Vector2(vp.size)
	for i in _stations:
		# The stores' frame: they sit on the oleos with the airframe (PlayerWeapons.mount).
		var w: Vector3 = _pivot.transform * (_model.transform * (PlayerWeapons.mount(_model).transform * _stations[i]))
		out[i] = _cam.unproject_position(w) * k
	return out


## Back to the start view: the nose toward the inline start (START, START_RTL), PITCH_START, the jet's own distance.
func reset_view() -> void:
	yaw = START_RTL if is_layout_rtl() else START
	pitch = PITCH_START
	zoom = 1.0
	_apply()


## Orbits by `d_yaw` / `d_pitch` degrees and zooms by `factor` (above 1 farther), within the limits.
func orbit(d_yaw: float, d_pitch: float, factor := 1.0) -> void:
	yaw = fmod((0.0 if is_nan(yaw) else yaw) + d_yaw, 360.0)
	pitch += d_pitch
	zoom *= factor
	_apply()


## The view's statics on the scene: the jet turned by `yaw`, the camera at `pitch` over its level in VIEW's direction.
func _apply() -> void:
	pitch = clampf(pitch, PITCH_MIN, PITCH_MAX)
	zoom = clampf(zoom, ZOOM_MIN, ZOOM_MAX)
	if not is_nan(yaw):
		_pivot.rotation_degrees.y = yaw
	var flat := Vector3(VIEW.x, 0.0, VIEW.z).normalized()
	var p := deg_to_rad(pitch)
	_cam.position = (flat * cos(p) + Vector3.UP * sin(p)) * _radius * DISTANCE * zoom
	_cam.look_at_from_position(_cam.position, Vector3.ZERO)


## A gamepad (the first known one: a flight stick's axes 2 / 3 are often a throttle or rudder resting off centre,
## f331da69): its right stick orbits, its triggers zoom (right in, left out). Tests (Settings.isolated()) read none.
func _process(delta: float) -> void:
	if below:
		return
	var pads := [] if Settings.isolated() else Input.get_connected_joypads().filter(Input.is_joy_known)
	if pads.is_empty():
		return
	var d: int = pads[0]
	var sx := Input.get_joy_axis(d, JOY_AXIS_RIGHT_X)
	var sy := Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y)
	var tz := Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT)
	sx = sx if absf(sx) > STICK_DEAD else 0.0
	sy = sy if absf(sy) > STICK_DEAD else 0.0
	tz = tz if absf(tz) > STICK_DEAD else 0.0
	if sx != 0.0 or sy != 0.0 or tz != 0.0:
		orbit(sx * STICK_SPEED * delta, sy * STICK_SPEED * delta, pow(ZOOM_SPEED, tz * delta))


func _gui_input(event: InputEvent) -> void:
	if below:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		# Dragging down raises the camera: the jet's top turns toward the viewer, as if held and tilted.
		orbit(event.relative.x * DRAG, event.relative.y * DRAG)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus(true)  # its keys orbit now; no ring under the pointer (the user, 15 Nov: no border while dragging)
		if event.double_click:
			reset_view()
	elif event is InputEventMouseButton or event is InputEventPanGesture:
		# The wheel and a trackpad's two-finger scroll, one way per scroll (Settings.zoom_steps: a Mac's bounce dropped).
		var n: int = Settings.zoom_steps(event)
		if n == 0 and not (event is InputEventPanGesture):
			return
		orbit(0.0, 0.0, pow(ZOOM_STEP, -n))
	elif event is InputEventMagnifyGesture:
		orbit(0.0, 0.0, 1.0 / event.factor)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_STICK:
		reset_view()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_0, KEY_KP_0, KEY_HOME]:
		reset_view()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		orbit(0.0, 0.0, 1.0 / ZOOM_STEP)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		orbit(0.0, 0.0, ZOOM_STEP)
	elif event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		orbit(KEY_STEP * (1.0 if event.is_action("ui_left") else -1.0), 0.0)
	elif event.is_action_pressed("ui_up", true) or event.is_action_pressed("ui_down", true):
		orbit(0.0, KEY_STEP * (1.0 if event.is_action("ui_up") else -1.0))
	else:
		return
	accept_event()


## The focus ring round the view while it holds the focus from the keyboard or a gamepad (a click's focus is hidden):
## the theme's "Turntable" focus box, none when the theme has no such box (Godot's default would draw a white frame).
func _draw() -> void:
	if has_focus(true) and has_theme_stylebox("focus", "Turntable"):
		draw_style_box(get_theme_stylebox("focus", "Turntable"), Rect2(Vector2.ZERO, size))


## The SubViewport at this control's size in window pixels.
func fit() -> void:
	if not is_inside_tree():
		return
	var k := get_viewport().get_final_transform().get_scale().y if get_viewport() != null else 1.0
	vp.size = Vector2i(maxi(int(size.x * k), 2), maxi(int(size.y * k), 2))


## Renders only while it can be seen: in the tree, visible, a model shown, the window not minimised (unless
## `ignore_minimised`: a headless test's window reports itself minimised).
func _update_mode() -> void:
	var on := (
		is_inside_tree()
		and is_visible_in_tree()
		and not failed
		and _pivot.get_child_count() > 0
		and (ignore_minimised or get_window().mode != Window.MODE_MINIMIZED)
	)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)
