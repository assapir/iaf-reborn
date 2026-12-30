# Dev helper (not run by tools/test.sh): the front end's long frames (docs/rendering.md §1.6 "The Hangar's jet"). Opens
# the front end on the Hangar as a start does, stays MB_WAIT seconds (default 40), then picks each jet of MB_JETS
# (default "f35i,f15c,f16i") and opens the Loadout screen, MB_STAY seconds each (default 12), then stays MB_END seconds
# (default 10). Prints every frame over 100 ms with what the page was and Godot's pipeline compiles in it (canvas, mesh,
# surface, draw, specialization: "draw" ones hold the frame), each part's worst frame and when its jet showed, and every
# 10 s the memory (resident, graphics). MB_PREFS="antialiasing=temporal,upscaling=quality,…": settings set first (as
# _preload_bench.gd's PB_PREFS). MB_WARMUP=0: no shader warm-up. MB_FLY=1: flies from
# the mission page (Fly to the first flying frame) and ends; "arming": from Arming just opened. Cold: fresh
# XDG_DATA_HOME, XDG_CACHE_HOME, XDG_CONFIG_HOME and
# MESA_SHADER_CACHE_DIR.
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 MB_PREFS=antialiasing=temporal -- --log-file /tmp/m.log \
#     --path modern-iaf --audio-driver Dummy -s ../modern-iaf/tests/_menu_stall_bench.gd
extends "res://../tests/godot/base.gd"

const COUNTERS := [
	Performance.PIPELINE_COMPILATIONS_CANVAS,
	Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION
]

var _part := "start"
var _last := 0
var _was: Array = [0, 0, 0, 0, 0]
var _mem_at := 0


func _env(key: String, other: String) -> String:
	return OS.get_environment(key) if OS.get_environment(key) != "" else other


func _pipes() -> Array:
	return COUNTERS.map(func(m): return int(Performance.get_monitor(m)))


## The memory line: resident (Linux) and the renderer's own count, MB.
func _memory() -> void:
	var rss := 0
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			rss = int(line.trim_prefix("VmRSS:").strip_edges().split(" ")[0]) >> 10
	var gpu := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) >> 20
	var tasks := "objects %d" % int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("MB memory at %.0f s: resident %d MB, graphics %d MB, %s" % [Time.get_ticks_msec() / 1e3, rss, gpu, tasks])


## Draws `seconds` of the part `part`; true when its jet's 3D view drew at some time.
func _stay(part: String, seconds: float) -> void:
	_part = part
	print("MB begins %s at %d ms" % [part, Time.get_ticks_msec()])
	var t0 := Time.get_ticks_msec()
	var worst := 0
	var long := 0
	var shown := -1
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await process_frame
		var now := Time.get_ticks_msec()
		var dt := now - _last
		_last = now
		var c := _pipes()
		if dt > 100:
			long += 1
			var d := range(5).map(func(i): return c[i] - _was[i])
			print("MB %s: frame %d ms at %.1f s, compiles %s" % [part, dt, (now - t0) / 1000.0, d])
		_was = c
		worst = maxi(worst, dt)
		if shown < 0:
			for n in ["Turntable", "Jet"]:
				var tt: Node = current_scene.find_child(n, true, false) if current_scene != null else null
				if tt != null and tt.get("vp") != null and tt.shown:
					shown = now - t0
		if now - _mem_at > 10000:
			_mem_at = now
			_memory()
	print("MB part %s: worst %d ms, over 100 ms: %d, the jet shown at %d ms" % [part, worst, long, shown])


func run() -> void:
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Noa Golan"  # else the Pilot screen opens first
	s.sim_jet = "f16i"
	for kv in OS.get_environment("MB_PREFS").split(",", false):
		var p := kv.split("=")
		s.set(p[0], p[1] == "true" if p[1] in ["true", "false"] else int(p[1]) if p[1].is_valid_int() else p[1])
	if OS.get_environment("MB_WARMUP") == "0":
		var warm: GDScript = load("res://shared/util/shader_warmup.gd")
		warm._state = warm.DONE
	load("res://shared/aircraft/turntable.gd").at_once = false  # as the player's
	_last = Time.get_ticks_msec()
	change_scene_to_file("res://main.tscn")
	var stay := float(_env("MB_STAY", "12"))
	await _stay("hangar", float(_env("MB_WAIT", "40")))
	var fe: Node = current_scene
	for unit in _env("MB_JETS", "f35i,f15c,f16i").split(","):
		for j in fe.JETS:
			if j.unit == unit:
				fe._hangar_pick(j)
		await _stay("hangar " + unit, stay)
	fe.show_page("mission")
	await _stay("mission", stay)
	if OS.get_environment("MB_FLY") != "":
		if OS.get_environment("MB_FLY") == "arming":
			fe.show_page("arming")
			await _stay("arming", 0.3)
		var t0 := Time.get_ticks_msec()
		fe.fly_mission(fe.missions[fe.mission_i])
		while (
			(current_scene == null or current_scene.get("flight") == null or current_scene.waiting_for_ground)
			and Time.get_ticks_msec() - t0 < 180000
		):
			await process_frame
		print("MB Fly to flying %d ms" % (Time.get_ticks_msec() - t0))
		_last = Time.get_ticks_msec()
		await _stay("flying", 10.0)
		print("RESULT PASS")
		quit()
		return
	fe.show_page("arming")
	await _stay("arming", stay)
	fe.show_page("hangar")
	await _stay("end", float(_env("MB_END", "10")))
	_memory()
