# Dev helper (not run by tools/test.sh): one flyable jet's frame cost in the cockpit (modern-iaf/docs/cockpit.md §5 "The
# text's cost"). Every jet flies the same route (the Ra'am's lesson 3.1, on the NAV autopilot from before
# steerpoint 1 at 15,000 ft), its displays as the flight opens them, or each set of BENCH_FORMATS
# in turn on an F-15's displays ("ARMT,TSD,HUD;ENG,ADI,HSI"), BENCH_S seconds a set (default 15), at BENCH_SCALE times
# the real time (default 1). Prints, a frame: the wall time, the scripts' time (process_frame to the draw: every
# _process and the canvas items' _draw), the render thread's setup and viewport CPU, the GPU, the process's CPU.
# BENCH_PROF=1 with --remote-debug turns the script profiler on for the same seconds (tools/gd_profile.py).
# BENCH_SHOT=<dir> saves the view and an MFD jet's display pictures, the flight frozen first.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 BENCH_JET=f15i -- --log-file <t> \
#     --audio-driver Dummy --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_jet_cost_bench.gd
extends "res://../tests/godot/base.gd"

const MISSION := "f15i_navigation_steerpoints"
## The unit records' numbers (modern-iaf/data/db/units).
const UNITS := {"f16i": 1, "f16d": 2, "f35i": 3, "f15c": 4, "f15i": 5}

var _t0 := 0
var _scripts := 0.0
var _worst := 0.0


func run() -> void:
	await require_data()
	var s := settings()
	var jet := _env("BENCH_JET", "f15i")
	s.invulnerable = true
	s.language = "en"
	var id := sim_mission(MISSION)
	check(load("res://flight/fly.gd").prepare(id), "the mission")
	for e in s.mission_files_override[0].data.entities.items:
		if String(e.get("0x2bc", "")) == "Player1":
			e["0x2c6"] = UNITS[jet]
	s.set_jet(jet)
	s.sim_jet = jet
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	check(
		s.airframe_id(tv.player.type) == ("f16" if jet == "f16d" else jet),
		"in the %s (%s)" % [jet, s.airframe_id(tv.player.type)]
	)
	tv.addon.rules = {}  # unscored
	# In the air 6 km before steerpoint 1 at 15,000 ft and 420 kt, on the route (test_lessons_navigation.gd _route).
	var sp1: Vector2 = tv.route[0].world
	var fwd: Vector2 = (sp1 - tv.route[-1].world).normalized()
	var pos: Vector3 = tv.world_to_scene(Vector3(sp1.x - fwd.x * 6000.0, sp1.y - fwd.y * 6000.0, 4572.0))
	var hdg := rad_to_deg(atan2(fwd.x, fwd.y))
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), Vector3(216.1, 0, 0), airborne_flags())
	tv.gear_down = false
	tv.flaps = 0.0
	tv.brakes = false
	tv.throttle = 0.8
	await frames(2)
	tv.flight.ap_set_route(tv._route_points())
	tv.flight.ap_engage(2, 0)
	var c: Control = tv.cockpit
	await ground_streamed(tv, 60000, 60)
	await fly(tv, 5.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vps := {"main": root.get_viewport_rid()}
	for v: SubViewport in root.find_children("*", "SubViewport", true, false):
		vps[str(v.get_path())] = v.get_viewport_rid()
	for v in vps.values():
		RenderingServer.viewport_set_measure_render_time(v, true)
	process_frame.connect(func(): _t0 = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	Engine.time_scale = float(_env("BENCH_SCALE", "1"))
	for shown in _env("BENCH_FORMATS", "").split(";"):
		var list := shown.split(",", false)
		for u in list.size():
			c.mpd.show(u, list[u])
		await _measure(jet, shown, vps)
		if c.mpd != null:
			print("SHOWN ", range(3).map(func(u): return str(c.mpd.state(u).shown)))
	Engine.time_scale = 1.0
	check(tv.get("crashed") != true, "measured")
	var dir := _env("BENCH_SHOT", "")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		tv.frozen = true
		tv.fm_stopped = true
		await frames(5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("%s_view.png" % jet))
		for u in c.mfds.size():
			var vp: Viewport = c.mfds[u].get_viewport()
			if vp != root:
				vp.get_texture().get_image().save_png(dir.path_join("%s_display%d.png" % [jet, u]))


## Measures BENCH_S seconds and prints them as `jet` `what`; `vps`: every viewport's RID.
func _measure(jet: String, what: String, vps: Dictionary) -> void:
	await frames(5)
	var prof := _env("BENCH_PROF", "") == "1"
	if prof:
		for p in ["servers", "scripts"]:
			EngineDebugger.profiler_enable(p, true, [1000, true])
	_scripts = 0.0
	_worst = 0.0
	var cpu0 := _cpu_ms()
	var render := 0.0
	var gpu := 0.0
	var n := 0
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < float(_env("BENCH_S", "15")) * 1e6:
		await process_frame
		render += RenderingServer.get_frame_setup_time_cpu()
		for v in vps.values():
			render += RenderingServer.viewport_get_measured_render_time_cpu(v)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(v)
		n += 1
	var wall := (Time.get_ticks_usec() - start) / 1000.0
	var cpu := _cpu_ms() - cpu0
	if prof:
		for p in ["servers", "scripts"]:
			EngineDebugger.profiler_enable(p, false)
	print(
		(
			"BENCH %s %s frames %d wall %.2f scripts %.2f (worst %.1f) render %.2f gpu %.2f cpu %.2f ms a frame"
			% [jet, what, n, wall / n, _scripts / n, _worst, render / n, gpu / n, cpu / n]
		)
	)


func _pre_draw() -> void:
	var ms := (Time.get_ticks_usec() - _t0) / 1000.0
	_scripts += ms
	_worst = maxf(_worst, ms)


## The process's CPU time so far, every thread (ms; 0 where the system has no /proc).
func _cpu_ms() -> float:
	var fa := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if fa == null:
		return 0.0
	var t := fa.get_line()
	var f := t.substr(t.rfind(")") + 2).split(" ")
	return (float(f[11]) + float(f[12])) * 10.0


func _env(key: String, other: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else other
