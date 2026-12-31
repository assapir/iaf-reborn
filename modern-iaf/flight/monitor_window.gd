# Modern IAF's other monitors (modern-iaf/docs/cockpit.md §9; Preferences → Monitors, a choice per monitor other than
# the game's): a borderless window on one monitor that shows the jet's cockpit displays, as the exported displays of
# other sims (the MFDs, "mfds", or the moving map alone, "map"), or the side view ("outside"): the main view carried on
# beyond its edge, the cockpit and the world. The displays are the pictures the 3D cockpit's screens already draw
# (cockpit3d.gd exported_displays: their SubViewports' textures), so nothing is drawn twice. The side view is a camera
# of its own in the flight's world, turned from the main view by the monitors between them, so the views join at the
# monitors' edges (§9: DCS World's viewports); the cockpit's own world (cockpit_origin.gd) is drawn through the same
# turned eye and laid over it. The window never takes the focus: the keyboard stays with the jet. A click on a display
# works it as a tap in the cockpit (the MFDs' push buttons by their labels, the F-35I's touch areas). The modes and
# monitors are the ones set when the flight starts (a change applies at the next flight).
extends Window

const Look := preload("../menu/look.gd")
const VolumetricClouds := preload("res://shared/terrain/volumetric_clouds.gd")
const Cockpit := preload("res://shared/cockpit/cockpit.gd")
## The gap between two displays side by side (px of the monitor).
const GAP := 24
## The outside views' volumetric clouds' quads: each view on its own layer (VolumetricClouds.VIEW_LAYERS, 8 of them),
## drawn by it alone. VolumetricClouds.LAYER (the main view's clouds and the 3D cockpit's picture) is left out of every
## outside view.
const CLOUD_LAYERS := 8
## The viewport options the outside view takes from the main one (terrain/render_options.gd sets them there).
const VIEWPORT_OPTIONS := ["msaa_3d", "screen_space_aa", "use_taa", "scaling_3d_mode", "scaling_3d_scale"]

var host: Node
var monitor := 0
var view := ""
var _pics: Array = []  # TextureRect per display shown
var _shown: Array = []  # this frame's displays (cockpit3d.gd exported_displays)
var _note: Label  # the one-line notice: the map shown on no display
var _lang := ""
## The outside view: its camera, the flight's outside views (sides: [monitor, x, y, w, h, ...]), the main view's
## rectangle on the desktop, its clouds' layer bit (0: none, past CLOUD_LAYERS views) and the volumetric clouds node it
## is attached to.
var cam: Camera3D
var sides := PackedInt64Array()
var main_rect := Rect2i()
## This frame's IafMonitors.outside: [yaw, tilt, level, height, centre offset].
var turned := PackedFloat64Array()
var _cloud_bit := 0
var _vclouds: Node
## The cockpit seen by this side view (cockpit_origin.gd's world through this view's eye): its viewport, camera and the
## quad that lays its picture over this view (cockpit_composite.gdshader, on this view's layer).
var _ck_vp: SubViewport
var _ck_cam: Camera3D
var _ck_quad: MeshInstance3D
var _ck_mask: MeshInstance3D  # hides this view's world under the cockpit (cockpit_origin.gd mask())


## The monitors' desktop rectangles, in the system's order.
static func screen_rects() -> Array:
	var out := []
	for i in DisplayServer.get_screen_count():
		out.append(Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i)))
	return out


## `rects` (Rect2i) as IafMonitors takes them: [x, y, w, h, ...].
static func flat(rects: Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	for r in rects:
		out.append_array([r.position.x, r.position.y, r.size.x, r.size.y])
	return out


## The flight's plan for the game's monitor `main`, read before the window spreads (IafMonitors.plan, the rule in
## Rust: {rows, open [[monitor, choice]], span, apart, gone}).
static func flight_plan(main: int) -> Dictionary:
	return IafMonitors.plan(
		Settings.monitor_views,
		main,
		DisplayServer.get_screen_count(),
		flat(screen_rects()),
		IafMonitors.separate_spaces()
	)


## The windows a flight with plan `p` (flight_plan) opens: its "open", with native windows only.
static func opened(p: Dictionary) -> Array:
	return p.open if DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS) else []


## The rectangles the game's window spreads over in a flight with plan `p` on monitor `main`: the game's monitor
## first, then its "span" ones; [] with none.
static func span_rects(p: Dictionary, main: int) -> Array:
	if p.span.is_empty() or not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS):
		return []
	var all := screen_rects()
	return ([main] + Array(p.span)).map(func(m): return all[m])


## The game's window over `rects` (IafMonitors.spread_rect), borderless, the 3D cockpit's zoom kept on the game's
## monitor's width.
## Returns what restore gives back at the flight's end ([] with no rects); spread_failed tells whether it took.
static func spread(rects: Array) -> Array:
	if rects.is_empty():
		return []
	var saved := [
		DisplayServer.window_get_mode(),
		DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS),
		DisplayServer.window_get_position(),
		DisplayServer.window_get_size(),
		Settings.fullscreen,
	]
	var at := IafMonitors.spread_rect(flat(rects))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(at.position)
	DisplayServer.window_set_size(at.size)
	Cockpit.view_share = float(rects[0].size.x) / at.size.x
	return saved


## True when the game's window is not where spread put it over `rects` (a system that keeps a window on one display:
## macOS with a Space per display, Wayland): the caller gives it back (restore) and says so.
static func spread_failed(rects: Array) -> bool:
	var at := IafMonitors.spread_rect(flat(rects))
	return DisplayServer.window_get_size() != at.size or DisplayServer.window_get_position() != at.position


## The game's window as it was before spread (`saved` its return); full screen or not as the Full screen setting is
## now, when it was changed during the flight.
static func restore(saved: Array) -> void:
	if saved.is_empty():
		return
	Cockpit.view_share = 1.0
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, saved[1])
	DisplayServer.window_set_size(saved[3])
	DisplayServer.window_set_position(saved[2])
	var full := DisplayServer.WINDOW_MODE_FULLSCREEN if Settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(saved[0] if Settings.fullscreen == saved[4] else full)


## The outside views of `open` (the plan's): [monitor, x, y, w, h, ...] for each "outside" (IafMonitors.outside).
static func outside_of(open: Array) -> PackedInt64Array:
	var all := screen_rects()
	var out := PackedInt64Array()
	for o in open:
		if o[1] == "outside":
			out.append(o[0])
			out.append_array(flat([all[o[0]]]))
	return out


## The log's line on a flight's monitors, for a report of a wrong one: every rectangle, the game's monitor `main` and
## its window now, plan `p`, and the angles of the side views among `wins` (degrees right and up of the main view).
static func log_line(p: Dictionary, main: int, wins: Array) -> String:
	var angles := []
	for w in wins:
		if w.cam != null and w.turned.size() > 1:
			angles.append("%d: %.0f / %.0f" % [w.monitor, rad_to_deg(w.turned[0]), rad_to_deg(w.turned[1])])
	var win := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	return (
		"monitors: %s, separate Spaces %s, game on %d, window %s, windows %s, main view over %s, not over %s, side views %s"
		% [screen_rects(), IafMonitors.separate_spaces(), main, win, p.open, p.span, p.apart, angles]
	)


## Monitor `m` showing `kind` (IafMonitors.modes()); `outside` the flight's outside views (outside_of), this one's
## place among them.
func _init(h: Node, m: int, kind: String, outside := PackedInt64Array()) -> void:
	host = h
	monitor = m
	view = kind
	name = "Monitor%d" % (m + 1)
	title = "Modern IAF"
	# Godot 4.8 refuses force_native on a shown window, and a new Window is shown: hidden around the change.
	visible = false
	force_native = true
	visible = true
	unfocusable = true
	borderless = true
	transient = false
	exclusive = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1  # after the flight moved its camera (terrain_view.gd _apply_view)
	current_screen = m
	position = DisplayServer.screen_get_position(m)
	size = DisplayServer.screen_get_size(m)
	if view == "outside":
		sides = outside
		# The game's monitor, and the others its window was spread over.
		var at := DisplayServer.window_get_current_screen()
		main_rect = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()).merge(
			Rect2i(DisplayServer.screen_get_position(at), DisplayServer.screen_get_size(at))
		)
		var k := -1
		var n := 0
		for i in range(0, outside.size(), 5):
			if int(outside[i]) == m:
				k = n
			n += 1
		_cloud_bit = 1 << (VolumetricClouds.VIEW_LAYER_0 + k) if k >= 0 and k < CLOUD_LAYERS else 0
		cam = Camera3D.new()
		cam.name = "Outside"
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		add_child(cam)
		cam.current = true
		return
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_note = Label.new()
	_note.theme = Look.make()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note.add_theme_color_override("font_color", Look.MUTED)
	add_child(_note)


func _ready() -> void:
	# Its own swap chain without vsync: a vsynced second window waits for that monitor's refresh too, which can halve
	# the flight's frame rate (§9).
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED, get_window_id())


func _process(_delta: float) -> void:
	if cam != null:
		_outside()
		return
	var c3d = host.get("cockpit_3d")
	var shown: Array = c3d.exported_displays(view == "map") if c3d != null else []
	_shown = shown
	while _pics.size() < shown.size():
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var at := AtlasTexture.new()
		at.filter_clip = true  # a cropped portal never samples its neighbour
		t.texture = at
		t.gui_input.connect(_tap.bind(t))
		add_child(t)
		_pics.append(t)
	var area := Vector2(size)
	var n := shown.size()
	var w := (area.x - GAP * maxi(n - 1, 0)) / maxi(n, 1)
	for i in _pics.size():
		var t: TextureRect = _pics[i]
		t.visible = i < n
		if not t.visible:
			continue
		var d: Array = shown[i]
		var at := t.texture as AtlasTexture
		at.atlas = d[0]
		at.region = d[1] if (d[1] as Rect2).size != Vector2.ZERO else Rect2(Vector2.ZERO, d[0].get_size())
		var b := clampf(float(d[2]), 0.0, 1.0)
		t.modulate = Color(b, b, b)
		t.position = Vector2((w + GAP) * i, 0)
		t.size = Vector2(w, area.y)
	if _lang != Settings.language:
		_lang = Settings.language
		_note.text = str(Settings.strings("res://menu/strings").get("monitor_no_map", ""))
	_note.visible = n == 0 and c3d != null


## The outside view each frame: the flight's current camera (the cockpit's or an outside one) turned by this
## monitor's angles (IafMonitors.outside), with the same height of view and vertical offset, the main
## viewport's drawing options, and the volumetric clouds drawn for this view alone.
func _outside() -> void:
	var main := host.get_viewport()
	var c := main.get_camera_3d()
	if c == null:
		return
	# IafMonitors.outside's turns, from the main view's projection and its pitch from the head's level (the camera's
	# parent's up: the jet's, the chase view's world up): about an axis `level` from the camera's vertical, then up or
	# down for a monitor above or below the game's.
	var p := c.get_camera_projection()
	var up: Vector3 = (c.get_parent().global_basis.y if c.get_parent() is Node3D else Vector3.UP).normalized()
	var b := c.global_basis.orthonormalized()
	var v := IafMonitors.outside(
		PackedFloat64Array([p.x.x, p.y.y, p.z.x, p.z.y]), (-b.z).dot(up), main_rect, sides, monitor
	)
	turned = v
	if v.size() < 5:
		return
	cam.set_frustum(v[3] * c.near, Vector2(0, v[4] * c.near), c.near, c.far)
	var axis := b.y.rotated(b.x, -v[2])
	cam.global_transform = Transform3D(Basis(axis, -v[0]) * b * Basis(Vector3.RIGHT, v[1]), c.global_position)
	cam.environment = c.environment
	cam.attributes = c.attributes
	var all := VolumetricClouds.VIEW_LAYERS
	# All but the main view's quads; not the main camera's mask, which holds only them behind the helmet's DAS video.
	cam.cull_mask = (0xFFFFF & ~all & ~VolumetricClouds.LAYER) | _cloud_bit
	# The flight's cameras leave out every side view's layer (its clouds' and its cockpit's quads).
	for fc in [host.get("camera"), host.get("chase")]:
		if fc is Camera3D:
			fc.cull_mask &= ~all
	_cockpit(c.near, c.far, v)
	for o in VIEWPORT_OPTIONS:
		if get(o) != main.get(o):
			set(o, main.get(o))
	# Volumetric clouds (terrain_view.gd vclouds, made and freed with the Clouds setting): a view of their own on this
	# window's layer, which the flight's cameras leave out.
	var vc = host.get("vclouds")
	if vc != _vclouds:
		_vclouds = vc
		if vc != null and _cloud_bit != 0:
			vc.attach([cam] as Array[Camera3D], _cloud_bit, false)


## The cockpit in this side view while the main view shows it (cockpit_origin.gd drawn): the cockpit's world drawn
## through this view's eye (the same place, turn and frustum: `near`, `far`, IafMonitors.outside's `v`), laid over
## this view as the main view's is, so the canopy frame and the consoles run on across the monitors. Past
## CLOUD_LAYERS side views (no layer of its own), none.
func _cockpit(near: float, far: float, v: PackedFloat64Array) -> void:
	var co = host.get("cockpit_origin")
	var on: bool = co != null and _cloud_bit != 0 and co.drawn()
	if on and _ck_vp == null:
		_ck_vp = SubViewport.new()
		_ck_vp.name = "Cockpit"
		_ck_vp.world_3d = co.viewport.world_3d
		_ck_vp.transparent_bg = true
		_ck_vp.use_hdr_2d = true  # linear and unclamped, as the main view's (cockpit_origin.gd)
		_ck_vp.handle_input_locally = false
		_ck_cam = Camera3D.new()
		_ck_vp.add_child(_ck_cam)
		add_child(_ck_vp)
		_ck_cam.current = true
		_ck_quad = co.overlay(_ck_vp.get_texture(), _cloud_bit)
		cam.add_child(_ck_quad)
		_ck_mask = co.mask(_ck_vp.get_texture(), _cloud_bit)
		cam.add_child(_ck_mask)
	if _ck_vp == null:
		return
	_ck_quad.visible = on
	_ck_mask.visible = on and co.masks(cam.get_viewport())
	_ck_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	_ck_vp.size = size
	_ck_cam.set_frustum(v[3] * near, Vector2(0, v[4] * near), near, far)
	_ck_cam.global_transform = co.eye(cam.global_transform)
	for o in ["msaa_3d", "screen_space_aa", "use_debanding"]:
		if _ck_vp.get(o) != co.viewport.get(o):
			_ck_vp.set(o, co.viewport.get(o))


## A left click on display picture `t`: the point in its texture's px (through the centred fit and the map's crop)
## given to the display's own tap (exported_displays); true when it hit.
func _tap(event: InputEvent, t: TextureRect) -> bool:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var i := _pics.find(t)
	if i < 0 or i >= _shown.size():
		return false
	var region: Rect2 = (t.texture as AtlasTexture).region
	var k := minf(t.size.x / region.size.x, t.size.y / region.size.y)
	var f: Vector2 = (event.position - (t.size - region.size * k) / 2.0) / (region.size * k)
	if not (Rect2(0, 0, 1, 1).has_point(f) and _shown[i][3].call(region.position + f * region.size)):
		return false
	t.accept_event()
	return true
