# Dev helper (not run by tools/test.sh): the airfield's lamps and the jet's navigation lights (docs/rendering.md
# §5 items 3 and 6), real renders. Lesson 1.4's jet (SHOT_MISSION, default 3142: the Sufa at Ramon, 21:00) on the
# taxiway by its spot. SHOT_OUT/<view>_<after|before>.png, `before` with the glow alone (the 1998 game's look): spot
# (the cockpit on the parking spot), taxi (the cockpit on the taxiway), lamp10 and lamp50 (a camera 2 m up, that far
# from a taxiway lamp), runway (the same 25 m before a runway edge lamp), air500 and air3000 (from that height),
# goggles. "GPU <view>": the frame's GPU ms with and without. SHOT_ROLL=1: also roll_<n>.png, the cockpit rolling 0.2 m
# a picture. SHOT_ONLY=nav: instead the jet's navigation lights on (nav_<metres>_<front|rear>.png, a camera that far on
# its left; nav_seat_<left|right>: its own from its seat). SHOT_ONLY=flare: a descent over the lights from 90 to 5 m.
#   flock -o ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> \
#     -- --log-file <t> --audio-driver Dummy --resolution 1920x1080 --path modern-iaf \
#     -s ../modern-iaf/tests/_taxi_lights_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node
var _cam: Camera3D
var _xf := Transform3D()
var _out := OS.get_environment("SHOT_OUT")


func run() -> void:
	settings().show_info = false
	var id := OS.get_environment("SHOT_MISSION")
	load("res://flight/fly.gd").start(int(id) if id != "" else 3142)
	await process_frame
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground or tv.get("cockpit_3d") == null:
		await process_frame
		tv = current_scene
	await ground_streamed(tv, 60000, 20)
	await create_timer(4.0).timeout
	tv.addon.ui.visible = false
	tv.addon.rules = {}  # the lesson's own end would close the flight
	tv.in_cockpit = true
	var nav := OS.get_environment("SHOT_ONLY") == "nav"
	tv.fm_stopped = true
	if not nav:
		await _pair("spot")
	var eye: Vector3 = tv.rig.global_position
	var ends := _taxiway(eye)
	var dir: Vector3 = (ends[1] - ends[0]).normalized()
	var clear: float = tv.rig.position.y - float(tv.terrain.height_at(tv.rig.position))
	var place := func(m: float) -> void:
		var q: Vector3 = ends[0] + dir * m
		q.y = float(tv.terrain.height_at(q)) + clear
		tv.rig.position = q
	tv.rig.basis = Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	place.call(10.0)
	await ground_streamed(tv, 60000, 30)
	await create_timer(2.0).timeout
	_cam = tv.chase
	if nav:
		await _nav(dir)
		return
	if OS.get_environment("SHOT_ONLY") == "flare":
		await _flare(eye)
		return
	await _pair("taxi")
	if OS.get_environment("SHOT_ROLL") != "":
		for i in 300:
			place.call(10.0 + i * 0.2)
			await _shot("roll_%03d" % i, 0)
	place.call(10.0)
	tv._command([303, 0, 0])
	await _pair("goggles")
	tv._command([303, 0, 0])
	tv.in_cockpit = false
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	var taxi := _lamp(func(c: Color): return c.b > 0.9 and c.r < 0.3, eye)
	var white := _lamp(func(c: Color): return c.g > 0.9 and c.r > 0.9 and c.a < 0.995, eye)
	for v in [["lamp10", taxi, 10.0], ["lamp50", taxi, 50.0], ["runway", white, 25.0]]:
		_look(v[1] - dir * v[2] + Vector3(0, 2, 0), v[1] + Vector3(0, 0.2, 0))
		await _pair(v[0])
	for h in [500.0, 3000.0]:
		_look(taxi + Vector3(-1.5 * h, h, 0.0), taxi)
		await _pair("air%d" % h)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)


func _nav(dir: Vector3) -> void:
	# The lights shown whatever the switches and the power: this is their look.
	RenderingServer.frame_pre_draw.connect(func(): tv.aircraft._lights.map(func(n): n.visible = n.name == "NavLights"))
	for n: Node3D in tv.aircraft._lights:
		print("LIGHT %s at %s" % [n.name, n.mesh.surface_get_arrays(0)[0]])
	for v in [["left", -1.35], ["right", 1.35]]:
		tv.views.snap = Vector2(v[1], -0.1)
		await _shot("nav_seat_" + v[0], 30)
	tv.views.snap = null
	tv.in_cockpit = false
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	var p: Vector3 = tv.rig.global_position
	var left := -dir.cross(Vector3.UP)
	for d in [10.0, 30.0, 100.0]:
		for v in [["front", 0.75], ["rear", -0.75]]:
			_look(p + (left * 0.66 + dir * v[1]) * d + Vector3(0, 0.6, 0), p)
			await _shot("nav_%d_%s" % [d, v[0]], 20)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)


## Down from 90 m to 5 m over 150 pictures along the lights, 7 m ahead a picture (flare_<n>.png): the glow of the air
## turning into the lamps of the ground.
func _flare(eye: Vector3) -> void:
	tv.in_cockpit = false
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	var white := _lamp(func(c: Color): return c.g > 0.9 and c.r > 0.9 and c.a < 0.995, eye)
	var ahead := (white - eye).normalized() * Vector3(1, 0, 1)
	for i in 150:
		var from := white + ahead * (7.0 * i - 1200.0) + Vector3(0, lerpf(90.0, 5.0, i / 149.0), 0)
		_look(from, from + ahead * 1000.0 + Vector3(0, -60, 0))
		await _shot("flare_%03d" % i, 0 if i > 0 else 60)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)


func _look(from: Vector3, at: Vector3) -> void:
	_xf = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)


func _pre_draw() -> void:
	_cam.global_transform = _xf
	RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
	_cam.set_perspective(50.0, 0.05, 60000.0)


## The base's lamp of the colour `is_it` takes nearest `eye`, past 15 m, on the ground (world).
func _lamp(is_it: Callable, eye: Vector3) -> Vector3:
	var best := Vector3.INF
	for mi in tv._airbase_lights.get_children():
		if not mi is MeshInstance3D or mi.mesh == null:
			continue
		var a: Array = mi.mesh.surface_get_arrays(0)
		for i in a[0].size():
			var p: Vector3 = mi.global_transform * a[0][i]
			var d := p.distance_to(eye)
			if is_it.call(a[Mesh.ARRAY_COLOR][i]) and d > 15.0 and d < best.distance_to(eye):
				best = p
	return best


## The taxi path's segment of 80 m or more nearest `eye`: its two ends (the scene's frame).
func _taxiway(eye: Vector3) -> Array:
	var al: GDScript = load("res://shared/terrain/airbase_lights.gd")
	var o: Vector2 = tv.terrain.world_origin
	var here := Vector3(eye.x, 0, eye.z)
	var best := [INF]
	for b: Dictionary in load("res://shared/terrain/airbases.gd").bases():
		for path: Array in b.get("taxi", []):
			for k in path.size() - 1:
				var a: Vector3 = al._scene(al._from_game(b, Vector2(path[k][0], path[k][1])), o)
				var z: Vector3 = al._scene(al._from_game(b, Vector2(path[k + 1][0], path[k + 1][1])), o)
				var d := ((a + z) / 2.0).distance_to(here)
				if a.distance_to(z) >= 80.0 and d < best[0]:
					best = [d, a, z]
	return best.slice(1)


## The new look on or off: the glow's `lamps`, the posts and pools.
func _lamps(on: bool) -> void:
	load("res://shared/terrain/night_lights.gd").glow().set_shader_parameter("lamps", on)
	tv._airbase_lights.set_process(on)  # it hides them from high up, and would show them again
	for n in tv._airbase_lights.find_children("*", "MultiMeshInstance3D", true, false):
		n.visible = on


func _pair(view: String) -> void:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ms := {true: [], false: []}
	for turn in 6:
		var on := turn % 2 == 1
		_lamps(on)
		if turn < 2:
			await _shot("%s_%s" % [view, "after" if on else "before"], 40)
		await frames(5)
		for i in 25:
			await RenderingServer.frame_post_draw
			ms[on].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for on in ms:
		ms[on].sort()
	print("GPU %s: before %.2f ms, after %.2f ms" % [view, ms[false][37], ms[true][37]])


func _shot(name: String, settle: int) -> void:
	await frames(settle)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
