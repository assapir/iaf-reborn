# Dev helper (not run by tools/test.sh): the F-15C Baz's model (modern-iaf/docs/research/f15baz.md §6) or any other
# plane's, alone under a sky, from given cameras, in a real render. SHOTS: a JSON file [{name, eye: [x, y, z], at:
# [x, y, z], up: [x, y, z], fov (vertical, deg), offset: [x, y] (the frame moved, in half heights), size: [w, h],
# sun: [pitch, yaw], tail (0 the player's jet), tanks, gear, brake, canopy (0 to 1), gone (the canopy), ejected,
# ground, sun_e (the sun's energy), night, dark (the night's ambient light), sky: [r, g, b], lod (the reduced meshes'
# allowed error in pixels, 1 as in the game; more draws a far jet's meshes near), bias {part: its lod_bias}, load (a
# ready-made load's id of the plane's unit: its stores, hung as the Hangar's jet hangs them, tanks with them), more:
# [[tail, x, y, z]] (other jets beside it, bare)}] in the model's frame (glTF: x right, y up, z aft; m). Writes
# SHOT_DIR/<name>.png. BENCH=<plane,plane>: instead, each plane's frame time (ms, GPU) for 1 and 8 jets, its video
# memory and its primitives.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOTS=<json> SHOT_DIR=<dir> -- \
#     --log-file <temp> --path modern-iaf -s ../modern-iaf/tests/_baz_shot.gd
extends "res://../tests/godot/base.gd"

var _model_script: GDScript  # aircraft_model.gd, loaded in run: a preload compiles it before the autoloads exist


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	_model_script = load("res://shared/aircraft/aircraft_model.gd")
	if OS.has_environment("BENCH"):
		for plane in OS.get_environment("BENCH").split(","):
			for n in [1, 8]:
				await _bench(plane, n)
		return
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SHOTS"))):
		await _shot(s, dir)


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## A viewport with a sky-lit world; `sky` its colour, `night` with no sun.
func _world(size: Vector2i, sky: Color, sun_deg: Array, night: bool, sun_e := 1.0, dark := 0.05) -> SubViewport:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = size
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.012) if night else sky
	if night:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.3, 0.36, 0.5)
		env.ambient_light_energy = dark
	else:  # the light of a clear sky over dry ground, behind the plain background
		var pm := ProceduralSkyMaterial.new()
		pm.sky_top_color = Color(0.45, 0.54, 0.66)
		pm.sky_horizon_color = Color(0.72, 0.78, 0.84)
		pm.ground_horizon_color = Color(0.6, 0.58, 0.55)
		pm.ground_bottom_color = Color(0.56, 0.54, 0.51)
		env.sky = Sky.new()
		env.sky.sky_material = pm
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.ambient_light_energy = 0.8
		env.ssao_enabled = true
		env.ssao_radius = 1.2
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	if not night:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(sun_deg[0], sun_deg[1], 0)
		sun.light_energy = sun_e
		sun.light_color = Color(1.0, 0.97, 0.92)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 120.0
		vp.add_child(sun)
	root.add_child(vp)
	return vp


func _shot(s: Dictionary, dir: String) -> void:
	var c: Array = s.get("sky", [0.36, 0.55, 0.78])
	var night: bool = s.get("night", false)
	var size := Vector2i(int(s.size[0]), int(s.size[1]))
	var vp := _world(
		size, Color(c[0], c[1], c[2]), s.get("sun", [-50, 35]), night, s.get("sun_e", 1.0), s.get("dark", 0.05)
	)
	var m: Node3D
	if s.has("load"):
		m = await _loaded(s.get("plane", "f15c"), s.load)
	else:
		m = _model_script.create(s.get("plane", "f15c"), 110, s.get("gear", false), int(s.get("tail", 0)))
	vp.add_child(m)
	vp.mesh_lod_threshold = float(s.get("lod", 1.0))
	for part: String in s.get("bias", {}):
		(m.root_frame.get_node(part) as GeometryInstance3D).lod_bias = float(s.bias[part])
	if not s.has("load"):
		m.show_conformal_tanks(s.get("tanks", false))
	var input := {
		"gear_down": s.get("gear", false),
		"on_ground": s.get("ground", false),
		"speed_brake_open": float(s.get("brake", 0.0)),
		"stick_x": float(s.get("roll", 0.0)),
		"stick_y": float(s.get("pitch", 0.0)),
		"rpm": 0.7,
		"afterburner": int(s.get("burner", 0)),
	}
	if night:
		var spots: Dictionary = settings().airframe_def(s.get("plane", "f15c")).get("exterior_lights", {})
		input["ext_lights"] = {
			"land_only": true,
			"wing": 1.0,
			"flash": false,
			"anti_coll": true,
			"form": 1.0,
			"flood": 1.0,
			"land": 0,
			"spots": spots
		}
	m.canopy_open = float(s.get("canopy", 0.0))
	m.canopy_gone = s.get("gone", false)
	m.ejected = s.get("ejected", false)
	for i in int(s.get("steps", 200)):
		m.update(input, 0.05)
	for o: Array in s.get("more", []):
		var other: Node3D = _model_script.create(s.get("plane", "f15c"), 110, s.get("gear", false), int(o[0]))
		vp.add_child(other)
		other.position = Vector3(o[1], o[2], o[3])
		other.show_conformal_tanks(s.get("tanks", false))
		for i in int(s.get("steps", 200)):
			other.update(input, 0.05)
	if night:  # the strobe in its flash
		m._strobe_phase = -m._time
		m.update(input, 0.0)
	if s.get("ground", false):
		var g := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(400, 400)
		g.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.29, 0.28)
		g.material_override = mat
		g.position.y = (m.find_child("height", true, false) as Node3D).position.y
		vp.add_child(g)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(_v(s.eye), _v(s.at), _v(s.get("up", [0, 1, 0])))
	cam.near = 0.5
	cam.far = 2000.0
	var o: Array = s.get("offset", [0.0, 0.0])
	var h := 2.0 * cam.near * tan(deg_to_rad(float(s.fov)) / 2.0)
	cam.set_frustum(h, Vector2(o[0], o[1]) * h / 2.0, cam.near, cam.far)
	cam.current = true
	await frames(12)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(dir.path_join(str(s.name) + ".png"))
	print("saved ", s.name)
	vp.queue_free()
	await frames(2)


## The Hangar's jet (turntable.gd) of unit `unit` with its ready-made load `id`, taken off the turntable.
func _loaded(unit: String, id: String) -> Node3D:
	if current_scene == null:
		change_scene_to_file("res://main.tscn")
		await frames(5)
	var lo := {}
	for p in settings().load_json("res://data/db/units/%s.json" % unit).real_loadouts:
		if p.id == id:
			lo = p.stations
	check(not lo.is_empty(), "load %s" % id)
	var tt: Control = load("res://shared/aircraft/turntable.gd").new()
	check(tt.show_jet(unit, current_scene.jet_stores({"unit": unit}, JSON.stringify(lo))), "%s on the turntable" % id)
	var m: Node3D = tt._model
	m.get_parent().remove_child(m)
	m.position = Vector3.ZERO
	tt.free()
	return m


func _bench(plane: String, n: int) -> void:
	var before := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var vp := _world(Vector2i(1920, 1080), Color(0.36, 0.55, 0.78), [-50, 35], false)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for i in n:
		var m: Node3D = _model_script.create(plane, 110, false, i)
		vp.add_child(m)
		m.position = Vector3((i % 4) * 16.0 - (24.0 if n > 1 else 0.0), 0, (i / 4) * 24.0)
		m.update({"rpm": 0.7}, 0.05)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(20, 14, -30) * (1.0 if n == 1 else 1.8), Vector3.ZERO)
	cam.current = true
	await frames(60)
	var gpu := 0.0
	var cpu := 0.0
	for i in 120:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()) / 120.0
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid()) / 120.0
	var prims := RenderingServer.viewport_get_render_info(
		vp.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var mem := (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) - before) / 1048576.0
	print(
		"BENCH %s x%d gpu %.3f ms cpu %.3f ms, %d primitives, video memory +%.1f MB" % [plane, n, gpu, cpu, prims, mem]
	)
	vp.queue_free()
	await frames(5)
