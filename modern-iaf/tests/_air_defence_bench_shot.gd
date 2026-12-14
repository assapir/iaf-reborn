# Dev helper (not run by tools/test.sh): the air-defence picture's cost in a real render (modern-iaf/docs/
# campaign-plan.md §16.6; docs/ai.md §27). Mission ramon_range at SHOT_HOUR (default 22), the jet 15 km south of a
# defended point, 3 km up, looking north at it from the cockpit. The frame and GPU time over 600 frames (vsync off)
# with nothing placed, then with §16.6's busiest minute: five batteries, 20 Shahed-136s and 8 Emads in the air
# (BENCH_DRONES: Shaheds in each of the four salvos, 5; BENCH_EMADS, 8: 23 and 21 lie above the prologue's peak),
# measured while the interceptors fly; prints both, the difference, the interceptors and smoke trails alive, and the
# sites', missiles' and smoke's own CPU time; a third window with them all hidden splits drawing from logic.
# BENCH_FX=off measures without the Detailed effects (default on). BENCH_OUTCOME=<s> measures nothing: it flies the
# threats for that many seconds of the mission's clock and prints how many were brought down, landed or still fly (run
# it headless with --fixed-fps and a seed in BENCH_SEED: two builds compared on the same outcome). SHOT_OUT=<dir> saves
# a picture of each. Run under --remote-debug with tools/gd_profile.py, it profiles the second window (SHOT_PROFILE=off:
# the first).
#   flock -o ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <temp> \
#       --path modern-iaf --resolution 1920x1080 -s ../modern-iaf/tests/_air_defence_bench_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node
var aim: Vector3
## The most interceptors alive in the last window measured.
var _most := 0


func run() -> void:
	var id := sim_mission("ramon_range")
	if id < 0:
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	seed(int(_env("BENCH_SEED", "1")))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	settings().vsync = false
	settings().invulnerable = true
	# BENCH_FX=off: without the Detailed effects (the flames, glows and intercept bursts are drawn only with them).
	settings().particle_effects = _env("BENCH_FX", "on") != "off"
	check(load("res://flight/fly.gd").prepare(id), "mission %d prepared" % id)
	tv = await start_mission(id)
	settings().mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-ad-bench", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	tv.runtime.misc["0x460"] = float(_env("SHOT_HOUR", "22")) * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	var j: Vector3 = tv.player_world()
	var g = tv.mission_ground(j)
	aim = Vector3(j.x, j.y, float(g if g != null else j.z))
	_pose()
	await ground_streamed(tv, 30000, 20)
	var outcome := _env("BENCH_OUTCOME", "") != ""
	var off := []
	if not outcome:
		_profile(true, "off")
		off = await _measure("off")
		_profile(false, "off")
		_shot("off")

	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	var areas := [[aim, 10000.0]]
	ad.spawn_battery("arrow3", aim + Vector3(-60000, 90000, 0), areas, 90.0)
	ad.spawn_battery("arrow2", aim + Vector3(-58000, 92000, 0), areas, 90.0)
	ad.spawn_battery("davids_sling", aim + Vector3(0, 30000, 0), areas, 90.0)
	ad.spawn_battery("iron_dome", aim + Vector3(3000, 3000, 0), areas, 90.0)
	ad.spawn_battery("iron_dome", aim + Vector3(-4000, -2000, 0), areas, 90.0)
	var dr: Node = load("res://shared/ai/drones.gd").of(tv)
	for k in 4:
		var from := aim + Vector3(7000 + 1500 * k, 3000 * (k - 1.5), 0)
		dr.spawn([from, aim + Vector3(500 * (k - 1.5), 0, 0)], int(_env("BENCH_DRONES", "5")), 0.0, 3.0)
	var bal: Node = load("res://shared/ai/ballistic.gd").of(tv)
	var flight: float = IafBallistic.create("EMAD", aim, 90.0).flight()
	for k in int(_env("BENCH_EMADS", "8")):
		bal.spawn(
			"EMAD",
			aim + Vector3(-3000 + 900 * (k % 8), 2000 * (k % 3 - 1), 0),
			70.0 + 6.0 * (k % 10),
			flight - 60.0 - 8.0 * (k % 8) - 2.0 * floorf(k / 8.0)
		)
	if outcome:
		await _outcome(dr, bal, float(_env("BENCH_OUTCOME", "")))
		return
	# The busiest minute: wait for the interceptors to fill the sky (at most 120 s).
	var t0 := Time.get_ticks_msec()
	while _interceptors() < 10 and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	_pose()
	await ground_streamed(tv, 30000, 20)
	ad.cost_us = 0
	bal.cost_us = 0
	dr.cost_us = 0
	var smoke = tv.trails.gpu.missiles if tv.trails != null and tv.trails.gpu != null else null
	if smoke != null and not "cost_us" in smoke:
		smoke = null  # (a build whose smoke is laid inside the weapons' update)
	if smoke != null:
		smoke.cost_us = 0
	_profile(true, "on")
	var on := await _measure("on")
	var most := _most
	_profile(false, "on")
	# The smoke's points are laid and uploaded at the frame's end (missile_fx.gd _flush), outside the weapons' update.
	var cpu: float = (ad.cost_us + bal.cost_us + dr.cost_us + (smoke.cost_us if smoke != null else 0)) / 1000.0 / 600.0
	var each := [ad.cost_us, bal.cost_us, dr.cost_us, smoke.cost_us if smoke != null else 0].map(
		func(us): return us / 1000.0 / 600.0
	)
	print("BENCH hosts: sites %.3f, ballistic %.3f, drones %.3f, smoke %.3f ms/frame" % each)
	_shot("on")
	# The same again with every threat, battery and interceptor hidden: what is left is their logic's cost.
	var hide := func():
		for e in tv.runtime.entities.values():
			if String(e.key).begins_with("drone:") or String(e.key).begins_with("ballistic:"):
				if e.get("node") != null:
					e.node.visible = false
		for st in ad.sites:
			for e in st.ents:
				e.node.visible = false
		for m in tv.weapons.missiles:
			if m.get_meta("node", null) != null:
				m.get_meta("node").visible = false
	tv.get_tree().process_frame.connect(hide)
	var hidden := await _measure("on, hidden")
	tv.get_tree().process_frame.disconnect(hide)
	print(
		(
			"BENCH air defence: frame +%.2f ms, GPU +%.2f ms, process +%.2f ms, draw calls +%d; its scripts %.3f ms/frame"
			% [on[0] - off[0], on[1] - off[1], on[2] - off[2], on[3] - off[3], cpu]
		)
	)
	print("BENCH drawing them: frame %.2f ms, GPU %.2f ms" % [on[0] - hidden[0], on[1] - hidden[1]])
	# The picture's CPU: its hosts' own time and what it adds to the player's weapons' update (the smoke included).
	print(
		"BENCH air defence CPU: %.3f ms/frame (hosts %.3f, weapons +%.3f)" % [cpu + on[4] - off[4], cpu, on[4] - off[4]]
	)
	check(most > 0, "interceptors in the air while measured (%d at most)" % most)


## The threats flown for `secs` s of the mission's clock: brought down, landed (its node freed at its impact) and
## still flying, the drones and the ballistic missiles apart.
func _outcome(dr: Node, bal: Node, secs: float) -> void:
	var end: float = tv.runtime.now + secs
	while tv.runtime.now < end:
		await process_frame
	var ents := []
	for s in dr.salvos:
		ents.append(s.ents.filter(func(e): return e != null))
	var count := func(list: Array) -> Array:
		var n := [0, 0, 0]
		for e in list:
			n[1 if e.node == null else (0 if int(e.state) >= 3 else 2)] += 1
		return n
	var d := [0, 0, 0]
	for list in ents:
		var c: Array = count.call(list)
		for k in 3:
			d[k] += c[k]
	var b: Array = count.call(bal.bodies.map(func(x): return x.ent))
	print("OUTCOME drones down %d landed %d flying %d; ballistic down %d landed %d flying %d" % (d + b))
	check(d[0] + b[0] > 0, "threats brought down")


## The jet 15 km south of the defended point, 3 km up, flying north (the same view for both measurements).
func _pose() -> void:
	var sp: Vector3 = tv.world_to_scene(aim + Vector3(0, -15000, 3000))
	tv.rig.position = sp
	var v: Vector3 = tv.weapons.Terrain.dir_to_scene(Vector3(0, 1, 0)) * 150.0
	tv.flight.start(settings().own_dir(), tv.player.fm_section, sp, Vector3.ZERO, v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85


## Under --remote-debug (tools/gd_profile.py), the window SHOT_PROFILE names ("on" by default, or "off") profiled.
func _profile(on: bool, what: String) -> void:
	if EngineDebugger.is_active() and _env("SHOT_PROFILE", "on") == what:
		for p in ["servers", "scripts"]:
			if on:
				EngineDebugger.profiler_enable(p, true, [1000, true])
			else:
				EngineDebugger.profiler_enable(p, false)


func _interceptors() -> int:
	return tv.weapons.missiles.filter(func(m): return m.get_meta("owner", {}).get("vertical", false)).size()


## The Detailed effects' smoke ribbons, points and lit flames (missile_fx.gd `counts`).
func _fx() -> Dictionary:
	var g = tv.trails.gpu if tv.trails != null else null
	return g.missiles.counts() if g != null and g.missiles.has_method("counts") else {}


func _trails() -> int:
	var t = tv.trails.get("_trails") if tv.trails != null else null
	return t.size() if t != null else -1


## [frame ms, GPU ms, process ms (the scripts' and nodes' frame), draw calls, the weapons' update ms] averaged over 600
## frames after 60 to settle; the interceptors (fewest, most, mean: compare runs at the same load) and trails alive
## printed.
func _measure(what: String) -> Array:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await frames(60)
	var sum := [0.0, 0.0, 0.0, 0.0, 0.0]
	var seen := [1 << 30, 0]
	var alive := 0
	tv.weapons.cost_us = 0
	for i in 600:
		var t := Time.get_ticks_usec()
		await process_frame
		sum[0] += (Time.get_ticks_usec() - t) / 1000.0
		sum[1] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sum[2] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum[3] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var k := _interceptors()
		seen = [mini(seen[0], k), maxi(seen[1], k)]
		alive += k
	sum[4] = tv.weapons.cost_us / 1000.0
	_most = seen[1]
	var avg := sum.map(func(x): return x / 600.0)
	print(
		(
			(
				"BENCH %s: frame %.2f ms, GPU %.2f, process %.2f, %d draw calls, weapons %.3f ms (%d-%d interceptors, mean %.1f,"
				+ " %d trails, %s)"
			)
			% [what, avg[0], avg[1], avg[2], avg[3], avg[4], seen[0], seen[1], alive / 600.0, _trails(), _fx()]
		)
	)
	return avg


func _shot(what: String) -> void:
	var dir := _env("SHOT_OUT", "")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		get_root().get_texture().get_image().save_jpg(dir.path_join("air_defence_%s.jpg" % what), 0.9)
