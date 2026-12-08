# The AI jets' frame cost in the big fight (docs/ai.md §22; not a test, tools/test.sh skips it): the scenario of
# big_fight.gd spawned, the sort given, then MEAS_S seconds measured with vsync off: the frame, the process and GPU
# times, and the AI nodes' own `cost_us` (ai_flights.gd, combat.gd, player_weapons.gd). PROBE_ALONE=1: nothing
# spawned (our four-ship alone). A real render, one at a time:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <temp> \
#     --audio-driver Dummy --path modern-iaf --resolution 1920x1080 -s ../modern-iaf/tests/_ai_fight_bench_shot.gd
extends "res://../tests/godot/base.gd"

const MEAS_S := 20.0

var sc


func run() -> void:
	sc = load("res://../modern-iaf/tests/big_fight.gd").new()
	if not await sc.start(self):
		return
	var tv: Node = sc.tv
	await fly(tv, 3.0)
	var alone := OS.get_environment("PROBE_ALONE") == "1"
	if not alone:
		sc.spawn(self)
		var t0: float = tv._sim_time
		while not "sort" in sc.orders and tv._sim_time - t0 < 120.0:
			sc.step()
			await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var nodes := {"ai": tv.ai, "combat": tv.ai.combat, "player_weapons": tv.weapons}
	for k in nodes:
		nodes[k].cost_us = 0
	var n := 0
	var proc := 0.0
	var gpu := 0.0
	var ft := 0.0
	var t1: float = tv._sim_time
	var last := Time.get_ticks_usec()
	while tv._sim_time - t1 < MEAS_S:
		if sc.spawned:
			sc.step()
		await process_frame
		var now := Time.get_ticks_usec()
		ft += (now - last) / 1000.0
		last = now
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	print("BENCH alone=%s frames=%d frame %.2f ms process %.2f ms gpu %.2f ms" % [alone, n, ft / n, proc / n, gpu / n])
	for k in nodes:
		print("BENCH cost %s %.3f ms/frame" % [k, nodes[k].cost_us / 1000.0 / n])
	sc = null
	check(n > 0, "measured")
