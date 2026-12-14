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
	if DisplayServer.get_name() == "headless" or DisplayServer.get_screen_count() < 2:
		check(false, "needs a window and two or three monitors (GODOT_WINDOW_SCREENS=2 or 3)")
		return
	await require_data()
	win_gd = load("res://flight/monitor_window.gd")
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
