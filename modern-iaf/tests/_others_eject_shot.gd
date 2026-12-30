# Dev helper (not run by tools/test.sh): an AI jet's crew ejects (docs/ai.md §30) in a real render. A wingman (a Sufa)
# and an enemy (a MiG-29A) are shot down ahead of the player's Barak; for each, SHOT_OUT/<who>_<view>_<t>.png at SHOTS'
# times after the hit (s): `jet` from over the player's own jet, `near` from outside. SHOT_BEFORE=1: the same moments
# without an ejection (nobody lives through the hit), named <who>_before_... SHOT_BENCH=1: the frame's cost instead,
# without and with CAP parachutes.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- \
#     --log-file <t> --resolution 1920x1080 --path modern-iaf --fixed-fps 60 \
#     -s ../modern-iaf/tests/_others_eject_shot.gd
extends "res://../tests/godot/base.gd"

const WHO := {"wingman": "f16i", "enemy": "mig29a"}
const SHOTS := [0.3, 1.4, 3.3, 3.8, 5.6, 9.0, 14.0]
const BENCH_S := 10.0

var tv: Node
var cam: Camera3D
var target: Dictionary
var last := Vector3.ZERO


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	tv = await load("res://tests/test_eject_own.gd").air_start(self, "f16d")
	if OS.get_environment("SHOT_BENCH") == "1":
		await _bench()
		return
	var before := OS.get_environment("SHOT_BEFORE") == "1"
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	cam = Camera3D.new()
	tv.add_child(cam)
	RenderingServer.frame_pre_draw.connect(_aim)
	for who: String in WHO:
		for view: String in ["jet", "near"]:
			target = _spawn(WHO[who], who == "wingman", 900.0 if view == "jet" else 500.0)
			cam.set_meta("view", view)
			await fly(tv, 0.5)
			_shoot(target, not before)
			var t0: float = tv._sim_time
			for t: float in SHOTS:
				while tv._sim_time - t0 < t:
					await process_frame
				await RenderingServer.frame_post_draw
				var name := "%s_%s%s_%.1f.png" % [who, "before_" if before else "", view, t]
				root.get_texture().get_image().save_png(dir.path_join(name))
			print("SHOT ", who, " ", view, " crew ", tv.crew_out.crew.size())
			for c in tv.crew_out.crew.duplicate():
				tv.crew_out._remove(c)
	RenderingServer.frame_pre_draw.disconnect(_aim)
	check(true, "drawn")


## A jet of ours or theirs `ahead` m ahead of the player, a little to the right and below, flying the player's way.
func _spawn(unit: String, ours: bool, ahead: float) -> Dictionary:
	var st: Dictionary = tv.flight.state()
	var h := deg_to_rad(float(st.heading))
	var fwd := Vector3(sin(h), cos(h), 0)
	var right := Vector3(cos(h), -sin(h), 0)
	var at: Vector3 = tv.player_world() + fwd * ahead + right * 60.0 + Vector3(0, 0, -20)
	var mine := int(tv.runtime.player_entity().side)
	var side := mine if ours else 3 - mine
	return tv.ai.spawn(unit, at, float(st.heading), [], side, {}, Vector3(st.velocity).length())


func _shoot(ent: Dictionary, lives: bool) -> void:
	var r := RandomNumberGenerator.new()
	for s in 100000:
		r.seed = s
		if range(8).all(func(_k): return (r.randf() < 0.55) if lives else (r.randf() > 0.65)):
			tv.crew_out.rng.seed = s
			break
	ent.killer = tv.runtime.player_entity()
	tv.runtime.set_damage_level(ent, 5, ent.killer, "missile")


## The camera on the first crew member out, else on the jet (where it was last seen, once gone).
func _aim() -> void:
	if target.is_empty() or not is_instance_valid(cam):
		return
	var crew: Array = tv.crew_out.crew
	if not crew.is_empty():
		last = crew[0].node.position
	elif target.node.visible:
		last = target.node.position
	if cam.get_meta("view") == "jet":
		cam.fov = 40.0
		var b: Basis = tv.rig.basis.orthonormalized()
		cam.position = tv.rig.position + b * Vector3(-6.0, 5.0, 22.0)
		cam.look_at(tv.to_global(last))
	else:
		cam.fov = 50.0
		cam.position = last + (Vector3(14, 3, 18) if not crew.is_empty() else Vector3(25, 6, 30))
		cam.look_at(tv.to_global(last + (Vector3(0, 3, 0) if not crew.is_empty() else Vector3.ZERO)))
	cam.make_current()


## The mean frame, GPU and own CPU time over BENCH_S (ms): no parachute, then CAP of them round the player's way.
func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for n in [0, 4]:
		for k in n:
			_shoot(_spawn("yak130", false, 1500.0 + 150.0 * k), true)
		if n > 0:
			await fly(tv, 5.5)
		tv.crew_out.cost_us = 0
		var t0 := Time.get_ticks_usec()
		var f := 0
		var gpu := 0.0
		while Time.get_ticks_usec() - t0 < BENCH_S * 1.0e6:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			f += 1
		var frame := (Time.get_ticks_usec() - t0) / 1000.0 / f
		var own: float = tv.crew_out.cost_us / 1000.0 / f
		var line := "BENCH crew out %d: frame %.2f ms, gpu %.2f ms, own cpu %.3f ms"
		print(line % [tv.crew_out.crew.size(), frame, gpu / f, own])
	check(true, "measured")
