# The other monitors' windows (modern-iaf/docs/cockpit.md §9), headless (the window embedded, its size set by hand):
# - the calls to the monitors' rule and maths in Rust (IafMonitors: the plan, the spread, the old setting carried
#   over; their cases in iaf_avionics::monitors' tests);
# - the Sufa on ramon_range: a click on an MFD's bottom label (real OSB 12, 14) through the window's picture presses
#   that push button (the format or its menu changes); a click on the page's middle presses none; a side view's
#   camera turned from the cockpit's by its yaw, the 3D cockpit's and the main clouds' layer left out;
# - the F-35I on nevatim_range: a click on a touch area of the panoramic display taps it, in the MFDs mode and in the
#   Map mode's TSD crop; a click on the black beside the picture does nothing.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_monitors.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## monitor_window.gd and mfd.gd, loaded in run (they need the Settings autoload, which a preload here comes before).
var screen2: GDScript
var mfd_gd: GDScript


func run() -> void:
	screen2 = load("res://flight/monitor_window.gd")
	mfd_gd = load("res://shared/cockpit/mfd.gd")
	_rule()
	await require_data()
	await _sufa()
	await _adir()


## The rules are Rust's (iaf_avionics::monitors, its tests); here the calls through IafMonitors.
func _rule() -> void:
	var row := [Rect2i(0, 0, 1920, 1080), Rect2i(1920, 0, 1920, 1080), Rect2i(3840, 0, 1920, 1080)]
	var p: Dictionary = IafMonitors.plan({0: "span", 2: "mfds", 5: "map"}, 1, 3, screen2.flat(row), false)
	check(
		(
			Array(p.rows) == [0, 2, 5]
			and Array(p.span) == [0]
			and p.open == [[2, "mfds"]]
			and Array(p.gone) == [5]
			and Array(p.apart).is_empty()
		),
		"rule: the plan through IafMonitors (%s)" % [p]
	)
	check(IafMonitors.spread_rect(screen2.flat([row[0], row[1]])) == Rect2i(0, 0, 3840, 1080), "rule: the spread")
	check(IafMonitors.migrate({}, "map", -1, 0) == {1: "map"}, "rule: the old Second screen")
	# macOS asks AppKit, whatever its setting; every other system says no.
	var one: bool = IafMonitors.separate_spaces()
	check(OS.get_name() == "macOS" or not one, "rule: separate Spaces on %s: %s" % [OS.get_name(), one])
	# Two monitors' choices through the settings file.
	var s := settings()
	s.monitor_0 = "outside"
	s.monitor_2 = "span"
	var cfg: ConfigFile = s.write_config()
	s.monitor_views = {}
	s.read_config(cfg)
	check(s.monitor_views == {0: "outside", 2: "span"}, "rule: the choices saved and read (%s)" % s.monitor_views)
	s.monitor_views = {}


## Starts `mission` airborne in the cockpit view, with a monitor's window in `mode` added (1920 × 1080).
func _start(mission: String, mode: String) -> Array:
	var s := settings()
	var id := sim_mission(mission)
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-monitors", false).get_current_dir()
	tv.addon.result = {"pass": true}
	var pos: Vector3 = tv.rig.position + Vector3(0, 1500, 0)
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(0, 200, 0), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await fly(tv, 2.0)
	var win: Window = screen2.new(tv, 0, mode)
	check(win.force_native, "%s: a native window (Godot 4.8 refuses force_native on a shown window)" % mode)
	tv.addon.add_child(win)
	win.size = Vector2i(1920, 1080)
	await frames(3)
	return [tv, win]


## A left click at texture px `px` of display `i`'s picture, through the window's own handler: true when it hit.
func _click(win: Window, i: int, px: Vector2) -> bool:
	var t: TextureRect = win._pics[i]
	var r: Rect2 = (t.texture as AtlasTexture).region
	var k := minf(t.size.x / r.size.x, t.size.y / r.size.y)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = (t.size - r.size * k) / 2.0 + (px - r.position) * k
	var hit: bool = win._tap(e, t)
	await frames(2)
	return hit


func _sufa() -> void:
	var a := await _start("ramon_range", "mfds")
	var tv: Node = a[0]
	var win: Window = a[1]
	var mfd: Control = tv.cockpit.mfds[0]
	check(win._shown.size() == 2, "sufa: two MFDs on the window (%d)" % win._shown.size())
	var state := func() -> Dictionary: return mfd.real.state()
	var before: Dictionary = state.call()
	var mid: Vector2 = Vector2.ONE * 66.0 * mfd.screen_px
	check(not await _click(win, 0, mid) and state.call() == before, "sufa: a click on the page presses no button")
	# Real OSBs 12 and 14 (the bottom row's TEST and FCR labels on the range) are the game's 9 and 7 (test_sim_mfd.gd
	# gid); each picks its format.
	var moved := 0
	for osb in [9, 7]:
		before = state.call()
		var hit: bool = await _click(win, 0, mfd_gd.touch_rect(osb).get_center() * mfd.screen_px)
		if hit and state.call() != before:
			moved += 1
	check(moved == 2, "sufa: a click on a bottom label presses its button (%d of 2)" % moved)
	win.queue_free()
	# A side view on a monitor right of the game's: turned about the jet's up (the cockpit camera's parent), so it
	# keeps the main view's look down; its view's left edge meets the main view's right edge at the horizon's height
	# (each monitor is its own flat view, so above and below it the scale differs at the join, as in DCS's
	# viewports); without the main view's cockpit layer, but with the cockpit drawn through its own eye.
	var out: Window = screen2.new(tv, 0, "outside", PackedInt64Array([0, 1920, 0, 1920, 1080]))
	out.main_rect = Rect2i(0, 0, 1920, 1080)
	tv.addon.add_child(out)
	out.size = Vector2i(1920, 1080)
	await frames(3)
	var c: Camera3D = tv.get_viewport().get_camera_3d()
	var up: Vector3 = (c.get_parent() as Node3D).global_basis.y.normalized()
	var fwd: Vector3 = -out.cam.global_basis.z
	var main_fwd: Vector3 = -c.global_basis.z
	var flat := func(v: Vector3) -> Vector3: return (v - up * v.dot(up)).normalized()
	var main_px: Vector2 = tv.get_viewport().get_visible_rect().size
	var ra: Vector3 = _level(c, main_px.x, main_px.y, up)
	var rb: Vector3 = _level(out.cam, 0.0, 1080.0, up)
	var seam: float = flat.call(ra).dot(flat.call(rb))
	check(
		(
			seam > 0.99999
			and absf(fwd.dot(up) - main_fwd.dot(up)) < 1e-4
			and fwd.dot(c.global_basis.x) > 0.0
			and out.cam.cull_mask & screen2.VolumetricClouds.LAYER == 0
		),
		"sufa: the side view turned about the jet's up, beside the main view's right edge (%.5f)" % seam
	)
	# The same monitor above the game's, then below: joined at the main view's top and bottom edge.
	for k in [-1, 1]:
		out.sides = PackedInt64Array([0, 0, 1080 * k, 1920, 1080])
		out._outside()
		var here: Vector3 = c.project_ray_normal(Vector2(main_px.x / 2.0, main_px.y if k > 0 else 0.0))
		var there: Vector3 = out.cam.project_ray_normal(Vector2(960.0, 0.0 if k > 0 else 1080.0))
		check(
			here.dot(there) > 0.99999,
			"sufa: the view %s joins (%.5f)" % ["below" if k > 0 else "above", here.dot(there)]
		)
	out.sides = PackedInt64Array([0, 1920, 0, 1920, 1080])
	out._outside()
	# The head down at the seat, up and turned: the side view keeps its place beside the main one (never the same view).
	var rest: float = fwd.angle_to(main_fwd)
	tv.views.type = tv.views.FREE_LOOK
	for h in [Vector2(0, -60), Vector2(60, -45), Vector2(-120, 0), Vector2(0, 60)]:
		tv.views.look_by(Vector2(deg_to_rad(h.x), deg_to_rad(h.y)) - tv.views.head)
		tv._apply_view()
		out._outside()
		var a2: float = out.cam.global_basis.z.angle_to(c.global_basis.z)
		check(
			a2 > rest - 0.05 and a2 < rest + 0.15,
			"sufa: the head at %s: the side view %.0f° aside" % [h, rad_to_deg(a2)]
		)
	tv.views.look_by(-tv.views.head)
	await frames(2)
	var words: Dictionary = settings().telemetry_settings()
	check(words.monitor_views is Array, "telemetry: the monitors' choices as a list of words")
	# Behind the F-35I helmet's DAS video the main camera draws only the cockpit: the side view keeps the world.
	var mask: int = c.cull_mask
	c.cull_mask = screen2.VolumetricClouds.LAYER
	out._outside()
	check(out.cam.cull_mask & 1 != 0, "the side view keeps the world behind the helmet's DAS video")
	c.cull_mask = mask
	# The cockpit in the side view (cockpit_origin.gd eye): the main camera through eye is the cockpit world's own
	# camera; the side view's cockpit camera is its own camera through eye, its picture on the view's own layer.
	var co = tv.cockpit_origin
	var near := func(a: Transform3D, b: Transform3D) -> bool:
		return (
			a.origin.distance_to(b.origin) < 1e-3
			and (a.basis.x - b.basis.x).length() + (a.basis.z - b.basis.z).length() < 1e-3
		)
	check(
		(
			co != null
			and near.call(co.eye(c.global_transform), co.camera.global_transform)
			and out._ck_cam != null
			and near.call(out._ck_cam.global_transform, co.eye(out.cam.global_transform))
			and out._ck_quad.layers == out._cloud_bit
			and out._ck_quad.layers & c.cull_mask == 0
		),
		"sufa: the side view draws the cockpit through its own eye, on its own layer"
	)
	tv.queue_free()
	await frames(5)


## The ray of camera `cam` through the column at x px (of `rows` rows) nearest the head's level (no part along `up`).
func _level(cam: Camera3D, x: float, rows: float, up: Vector3) -> Vector3:
	var lo := 0.0
	var hi := rows
	for i in 40:  # the rays go down the column as y grows
		var mid := (lo + hi) / 2.0
		if cam.project_ray_normal(Vector2(x, mid)).dot(up) > 0.0:
			lo = mid
		else:
			hi = mid
	return cam.project_ray_normal(Vector2(x, lo))


## A touch area of the panoramic display inside `region` (texture px), its centre; Vector2.INF without one.
func _touch(pcd: Control, region: Rect2) -> Vector2:
	for h in pcd._hits:
		var c: Vector2 = (h[0] as Rect2).get_center()
		if region.has_point(c):
			return c
	return Vector2.INF


func _adir() -> void:
	for mode in ["mfds", "map"]:
		var a := await _start("nevatim_range", mode)
		var tv: Node = a[0]
		var win: Window = a[1]
		var pcd: Control = tv.cockpit.pcd
		check(win._shown.size() == 1, "adir %s: one picture (%d)" % [mode, win._shown.size()])
		if win._shown.size() == 1:
			var r: Rect2 = (win._pics[0].texture as AtlasTexture).region
			var at := _touch(pcd, r)
			check(
				at != Vector2.INF and await _click(win, 0, at), "adir %s: a touch area tapped through the window" % mode
			)
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = true
			e.position = Vector2(1, 1)  # the black above or beside the picture
			check(not win._tap(e, win._pics[0]), "adir %s: a click off the picture does nothing" % mode)
		tv.queue_free()
		await frames(5)
