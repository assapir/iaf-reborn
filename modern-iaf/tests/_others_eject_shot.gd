# Dev helper (not run by tools/test.sh): an AI jet's crew ejects (docs/ai.md §30) in a real render. A wingman (a Sufa)
# and an enemy (a MiG-29A) are shot down ahead of the player's Barak; for each, SHOT_OUT/<who>_<view>_<t>.png at SHOTS'
# times after the hit (s): `jet` from the player's cockpit, zoomed; `near` from outside. ONLY=<who>_<view>: that one.
# SHOT_BEFORE=1: the same moments without an ejection (nobody lives through the hit), named <who>_before_...
# SHOT_CLIP=1: every second frame of CLIP_S seconds instead (`near`, 30 a second), <who>_<n>.jpg; `roll` is a Barak
# that rolls 180 degrees a second, `yak` a Yak-130; the others roll by a fixed draw.
# SHOT_BENCH=1: the frame's cost instead, without and with CAP parachutes, and the longest frame of their ejections
# (with SHOT_BEFORE=1: of the same losses without an ejection).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- \
#     --log-file <t> --resolution 1920x1080 --path modern-iaf --fixed-fps 60 \
#     -s ../modern-iaf/tests/_others_eject_shot.gd
extends "res://../tests/godot/base.gd"

const WHO := {"wingman": "f16i", "enemy": "mig29a", "roll": "f16d", "yak": "yak130"}
const SHOTS := {"jet": [0.3, 1.1, 1.8, 2.6, 4.5, 7.0], "near": [0.3, 1.1, 1.5, 1.8, 2.2, 3.0, 4.5, 7.0]}
const CLIP_S := 10.0
const BENCH_S := 10.0

var tv: Node
var vp: SubViewport
var cam: Camera3D
var target: Dictionary
var view := ""
var last := Vector3.ZERO
var _roll := 0.0
var _far := 0.0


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
	var clip := OS.get_environment("SHOT_CLIP") == "1"
	var only := OS.get_environment("ONLY")
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	tv.in_cockpit = false
	_make_view(Vector2i(1280, 720) if clip else Vector2i(1600, 900))
	RenderingServer.frame_pre_draw.connect(_aim)
	for who: String in WHO:
		for v: String in ["near"] if clip else ["jet", "near"]:
			if only != "" and only != "%s_%s" % [who, v]:
				continue
			target = _spawn(WHO[who], who == "wingman", 1500.0 if v == "jet" else 300.0)
			view = v
			await fly(tv, 0.5)
			_roll = 1.0 if who == "roll" else -0.25
			var t0: float = tv._sim_time
			if clip:
				for f in int((CLIP_S + 1.0) * 30.0):
					if f == 30:
						_shoot(target, not before)
					await process_frame
					await process_frame
					await _save(dir.path_join("%s_%04d.jpg" % [who, f]))
			else:
				_shoot(target, not before)
				for t: float in SHOTS[v]:
					while tv._sim_time - t0 < t:
						await process_frame
					await _save(dir.path_join("%s_%s%s_%04.1f.png" % [who, "before_" if before else "", v, t]))
			print("SHOT ", who, " ", v, " crew ", tv.crew_out.crew.size())
			for c in tv.crew_out.crew.duplicate():
				tv.crew_out._remove(c)
	RenderingServer.frame_pre_draw.disconnect(_aim)
	check(true, "drawn")


## A view of its own size, whatever the window's.
func _make_view(size: Vector2i) -> void:
	vp = SubViewport.new()
	vp.world_3d = root.world_3d
	vp.size = size
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cam = Camera3D.new()
	cam.cull_mask = tv.chase.cull_mask
	cam.environment = tv.chase.environment
	cam.attributes = tv.chase.attributes
	vp.add_child(cam)
	tv.add_child(vp)
	cam.current = true


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if path.ends_with(".jpg"):
		img.save_jpg(path, 0.92)
	else:
		img.save_png(path)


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
		if (r.randf() < 0.55) if lives else (r.randf() > 0.65):
			tv.crew_out.rng.seed = s
			break
	ent.killer = tv.runtime.player_entity()
	tv.runtime.set_damage_level(ent, 5, ent.killer, "missile")
	for l in tv.crew_out.losses:
		if is_same(l.ent, ent):
			l.fall.s = _roll  # the seats' times stay: they hang on the speed


## The camera on the crew out (their middle, farther back as they part), else on the jet (where it was last seen).
func _aim() -> void:
	if target.is_empty() or not is_instance_valid(cam):
		return
	var crew: Array = tv.crew_out.crew
	var wide := 0.0
	if not crew.is_empty():
		var box := AABB(crew[0].node.position, Vector3.ZERO)
		for c in crew:
			box = box.expand(c.node.position)
		last = box.get_center()
		wide = box.size.length()
	elif target.node.visible:
		last = target.node.position
	_far = lerpf(_far, wide, 0.05)
	var b: Basis = tv.rig.basis.orthonormalized()
	var eye := last + Basis(Vector3.UP, b.get_euler().y) * Vector3(12, 3, 22) * (1.0 + _far / 25.0)
	var to := last
	if view == "jet":
		eye = tv.rig.position + b * Vector3(0.0, 1.5, -9.0)
	elif not crew.is_empty():
		to += Vector3(0, 3, 0)
	var xf: Transform3D = tv.global_transform * Transform3D(Basis.looking_at(to - eye, Vector3.UP), eye)
	cam.set_perspective(9.0 if view == "jet" else 50.0, 0.1, 60000.0)
	cam.global_transform = xf
	RenderingServer.camera_set_transform(cam.get_camera_rid(), xf)


## The mean frame, GPU and own CPU time over BENCH_S (ms): no parachute, then CAP of them round the player's way.
func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for n in [0, 4]:
		var jets := range(n).map(func(k): return _spawn("yak130", false, 600.0 + 150.0 * k))
		await fly(tv, 0.5)
		var was := Time.get_ticks_usec()
		for j in jets:
			_shoot(j, OS.get_environment("SHOT_BEFORE") != "1")
		if n > 0:
			var worst := 0
			var t1: float = tv._sim_time
			while tv._sim_time - t1 < 5.5:
				await process_frame
				worst = maxi(worst, Time.get_ticks_usec() - was)
				was = Time.get_ticks_usec()
			print("BENCH longest frame of the ejections: %.1f ms" % (worst / 1000.0))
			while not tv.crew_out.losses.is_empty():  # the empty jets' own explosions on the ground are not counted
				await process_frame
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
