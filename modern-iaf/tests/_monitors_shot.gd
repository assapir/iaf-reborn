# Dev helper (not run by tools/test.sh): the other monitors' windows (modern-iaf/docs/cockpit.md §9) on three virtual
# monitors, the Sufa on the Ramon range, airborne in the cockpit view:
# - displays_main.png, displays_m2.png, displays_m3.png: the game's monitor, the MFDs on monitor 2 and the map on
#   monitor 3; nomap_<lang>.png: the map with no MFD on the HSD (its notice);
# - outside_main.png, outside_m2.png, outside_m3.png: the side view on monitors 2 and 3 beside the main view, level;
#   bank_*.png the same in a 30° bank (the horizon across the joins);
# - the frame time with none, with the displays, and with the side views (vsync off), and each window's GPU time,
#   printed as "COST ...".
# With two monitors (GODOT_WINDOW_SCREENS=2) the two wide views of a pair of 1,920 × 1,080 monitors instead:
# - span.png (3,840 × 1,080): the main view spread over both (the view centred on the join); its frame time against
#   the window on one monitor, "COST span";
# - beside_main.png, beside_m2.png: the main view on the game's monitor, the side view on the other.
# SHOT_HEADS=1: only the side views on two monitors with the head straight, turned, down and up, zoomed, leaning, and in
# the F2 view: head_<name>_main.png and _m<n>.png; the game's window on monitor SHOT_GAME (0 without). With one monitor
# the two are taken as left and right of it (their windows lie over each other; the pictures are the same).
# SHOT_PRESET=<name> applies that Graphics preset first (front-end.md §14: "everything" for the all-settings-on set).
#   GODOT_WINDOW_SCREENS=3 tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_monitors_shot.gd
extends "res://../tests/godot/base.gd"

## Frames each frame-time sample averages.
const N := 300

var dir := ""
var win_gd: GDScript


## The mean frame time (ms, wall clock) and the GPU time (ms) of the main viewport, then of each window, over N
## frames.
func _measure(tv: Node, wins: Array) -> Array:
	var vps := [root.get_viewport_rid()] + wins.map(func(w): return w.get_viewport_rid())
	for v in vps:
		RenderingServer.viewport_set_measure_render_time(v, true)
	await fly(tv, 1.0)
	var gpu := []
	gpu.resize(vps.size())
	gpu.fill(0.0)
	var t0 := Time.get_ticks_usec()
	for i in N:
		await process_frame
		for k in vps.size():
			gpu[k] += RenderingServer.viewport_get_measured_render_time_gpu(vps[k])
	return [(Time.get_ticks_usec() - t0) / 1000.0 / N] + gpu.map(func(g): return g / N)


func _print(what: String, m: Array, off: float) -> void:
	var g := "  ".join(m.slice(1).map(func(x): return "%.2f" % x))
	print("COST %s frame %.2f ms (+%.2f) gpu main, windows: %s ms" % [what, m[0], m[0] - off, g])


func _save_one(vp: Viewport, name: String) -> void:
	await _save_all([vp], [name])


## The pictures of `vps` from one frame (the views across the monitors' joins).
func _save_all(vps: Array, names: Array) -> void:
	await RenderingServer.frame_post_draw
	for i in vps.size():
		vps[i].get_texture().get_image().save_png(dir.path_join(names[i] + ".png"))


## The windows for `views` {monitor: mode}, as the flight opens them.
func _open(tv: Node, views: Dictionary) -> Array:
	var s := settings()
	s.monitor_views = views
	var open: Array = win_gd.flight_plan(DisplayServer.window_get_current_screen()).open
	var wins := []
	for o in open:
		var w: Window = win_gd.new(tv, o[0], o[1], win_gd.outside_of(open))
		tv.addon.add_child(w)
		wins.append(w)
	return wins


func _close(wins: Array) -> void:
	for w in wins:
		w.queue_free()
	await frames(2)


func _start(roll: float) -> Node:
	var s := settings()
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("modern-iaf-monitors-shot-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	var pos: Vector3 = tv.rig.position + Vector3(0, 1500, 0)
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, roll, 0), Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await fly(tv, 3.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	return tv


func run() -> void:
	win_gd = load("res://flight/monitor_window.gd")
	if OS.get_environment("SHOT_HEADS") != "" and DisplayServer.get_name() != "headless":
		await _heads()
		return
	if DisplayServer.get_name() == "headless" or DisplayServer.get_screen_count() < 2:
		check(false, "needs a window and two or three monitors (GODOT_WINDOW_SCREENS=2 or 3)")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	if DisplayServer.get_screen_count() == 2:
		await _two()
		return
	var s := settings()
	var preset := OS.get_environment("SHOT_PRESET")
	if preset != "":
		var p: Dictionary = load("res://shared/util/pref_choices.gd").preset(preset)
		for k in p:
			s.set(k, p[k])
		s.apply_display()
	var main := DisplayServer.window_get_current_screen()
	var others := range(DisplayServer.get_screen_count()).filter(func(i): return i != main)
	var tv := await _start(0.0)
	var off: Array = await _measure(tv, [])
	_print("off", off, off[0])
	var wins := await _open(tv, {others[0]: "mfds", others[1]: "map"})
	_print("mfds+map", await _measure(tv, wins), off[0])
	await _save_all([root] + wins, ["displays_main"] + wins.map(func(w): return "displays_m%d" % (w.monitor + 1)))
	await _close(wins)
	# No MFD on the HSD: the map's notice, in both languages.
	var pages := []
	for m in tv.cockpit.mfds:
		pages.append(m.page)
		m.page = 1  # mfd.gd STORES: the SMS format
	wins = await _open(tv, {others[1]: "map"})
	for lang in ["en", "he"]:
		s.language = lang
		await fly(tv, 0.5)
		await _save_one(wins[0], "nomap_" + lang)
	s.language = "en"
	await _close(wins)
	for i in pages.size():
		tv.cockpit.mfds[i].page = pages[i]
	wins = await _open(tv, {others[0]: "outside"})
	_print("outside x1", await _measure(tv, wins), off[0])
	await _close(wins)
	wins = await _open(tv, {others[0]: "outside", others[1]: "outside"})
	_print("outside x2", await _measure(tv, wins), off[0])
	for w in wins:
		check(w.cam != null and w.cam.current, "side view on monitor %d" % (w.monitor + 1))
	await _save_all([root] + wins, ["outside_main"] + wins.map(func(w): return "outside_m%d" % (w.monitor + 1)))
	await _close(wins)
	s.monitor_views = {}
	tv.queue_free()
	await frames(5)
	tv = await _start(30.0)
	wins = await _open(tv, {others[0]: "outside", others[1]: "outside"})
	await fly(tv, 0.5)
	await _save_all([root] + wins, ["bank_main"] + wins.map(func(w): return "bank_m%d" % (w.monitor + 1)))
	await _close(wins)
	s.monitor_views = {}
	tv.queue_free()
	await frames(5)


## The side views at the head's positions (SHOT_HEADS).
func _heads() -> void:
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var tv := await _start(0.0)
	var wins := []
	if DisplayServer.get_screen_count() > 2:
		var game := int(OS.get_environment("SHOT_GAME"))
		DisplayServer.window_set_position(DisplayServer.screen_get_position(game))
		await frames(10)
		var views := {0: "outside", 1: "outside", 2: "outside"}
		views.erase(DisplayServer.window_get_current_screen())
		wins = await _open(tv, views)
	else:
		var at := Rect2i(DisplayServer.screen_get_position(0), DisplayServer.screen_get_size(0))
		var sides := PackedInt64Array()
		for k in [-1, 1]:
			sides.append_array([k + 2, at.position.x + k * at.size.x, at.position.y, at.size.x, at.size.y])
		for m in [1, 3]:
			var w: Window = win_gd.new(tv, m, "outside", sides)
			w.current_screen = 0
			tv.addon.add_child(w)
			w.size = root.size
			wins.append(w)
	var v = tv.views
	v.type = v.FREE_LOOK
	for h in [
		["straight", 0, 0, 0.0],
		["left30", -30, 0, 0.0],
		["right60", 60, 0, 0.0],
		["right90", 90, 0, 0.0],
		["left120", -120, 0, 0.0],
		["down30", 0, -30, 0.0],
		["down60", 0, -60, 0.0],
		["right60_down45", 60, -45, 0.0],
		["up60", 0, 60, 0.0],
		["zoom", 0, -30, 0.5],
		["lean", 0, -30, 0.0],
	]:
		v.look_by(Vector2(deg_to_rad(h[1]), deg_to_rad(h[2])) - v.head)
		tv.cockpit.zoom = h[3] if h[3] > 0.0 else tv.cockpit.ZOOM_MIN
		v.lean_to = Vector3(0.06, 0.05, -0.1) if h[0] == "lean" else null
		await _head(tv, wins, h[0])
	v.lean_to = null
	v.look_by(-v.head)
	v.set_orbit(tv.rig, [300.0, 700.0, 300.0, 0.0, 0.0, 0.0], 1.0, v.CHASE, false)
	v.orbit_pitch = deg_to_rad(50.0)
	await _head(tv, wins, "outside")
	for w in wins:
		w.queue_free()
	settings().monitor_views = {}
	tv.queue_free()
	await frames(5)


func _head(tv: Node, wins: Array, name: String) -> void:
	await fly(tv, 0.3)
	var c := tv.get_viewport().get_camera_3d()
	for w in wins:
		var apart := rad_to_deg(w.cam.global_basis.z.angle_to(c.global_basis.z))
		print("HEAD %s monitor %d: %.1f degrees from the main view" % [name, w.monitor + 1, apart])
	await _save_all(
		[root] + wins, ["head_%s_main" % name] + wins.map(func(w): return "head_%s_m%d" % [name, w.monitor + 1])
	)


## The two wide views with two monitors: the main view across the pair (the game's window spread over two 1,920 ×
## 1,080 monitors side by side, as monitor_window.gd spread does in a flight), then the side view beside it.
func _two() -> void:
	var tv := await _start(0.0)
	var off: Array = await _measure(tv, [])
	_print("one monitor", off, off[0])
	var saved: Array = win_gd.spread([Rect2i(0, 0, 1920, 1080), Rect2i(1920, 0, 1920, 1080)])
	await frames(10)
	_print("span %s" % DisplayServer.window_get_size(), await _measure(tv, []), off[0])
	await _save_one(root, "span")
	win_gd.restore(saved)
	await frames(10)
	var main := DisplayServer.window_get_current_screen()
	var wins := await _open(tv, {1 - main: "outside"})
	await fly(tv, 1.0)
	await _save_all([root] + wins, ["beside_main", "beside_m2"])
	await _close(wins)
	settings().monitor_views = {}
	tv.queue_free()
	await frames(5)
