# Dev helper (not run by tools/test.sh): a base's buildings and parked jets (modern-iaf/docs/base-furniture.md §5, §6),
# from cameras placed in the world. SHOT_MISSION a start-up mission at the base, SHOT_BASE its ICAO; SHOT_VIEWS:
# "name:x,y,above the ground,x,y,above the ground,fov;..." (UTM 36N: the eye, then what it looks at), or
# "name:S9,ahead,right,up,fov": the shelter of that ref in the base's furniture file from metres ahead of and beside
# its door. SHOT_DIR/<SHOT_NAME>_<view>.jpg; each also prints the frame's draw calls and triangles.
# SHOT_ROWS=1: the base's parked jets and tags from modern-iaf/data/furniture (before `iaf-sim airbases` compiled them).
# SHOT_FLYING=1: the flying model on its wheels in place of the shelter's parked jet, to compare the two.
# SHOT_COST=1: the GPU time of each view with the buildings shown and hidden, 8 pairs of 60 frames, the median.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> SHOT_NAME=<n> \
#     SHOT_MISSION=2021 SHOT_BASE=LLRD SHOT_VIEWS=... -- --log-file <temp> --resolution 1600x900 \
#     --path modern-iaf -s ../modern-iaf/tests/_base_buildings_shot.gd [-- --hour 22]
extends "res://../tests/godot/base.gd"

var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 60.0


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.3, 30000.0)


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var stem := OS.get_environment("SHOT_NAME")
	DirAccess.make_dir_recursive_absolute(dir)
	settings().show_info = false
	var icao := OS.get_environment("SHOT_BASE")
	var airbases: GDScript = load("res://shared/terrain/airbases.gd")
	var b: Dictionary = airbases.bases().filter(func(x): return x.get("icao", "") == icao)[0]
	var file := ProjectSettings.globalize_path("res://").path_join("data/furniture/%s.json" % icao.to_lower())
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(file)).rows
	var kind := func(list: Array, k: String) -> Array: return list.filter(func(r): return r.kind == k)
	var refs: Array = kind.call(rows, "shelter").map(func(r): return r.ref)
	var shelters: Array = kind.call(b.furniture, "shelter")
	if OS.get_environment("SHOT_ROWS") != "":
		var raw: Array = kind.call(rows, "building")
		var made: Array = kind.call(b.furniture, "building")
		check(raw.size() == made.size(), "the compiled buildings are the file's")
		for i in made.size():
			if raw[i].has("tag"):
				made[i].tag = raw[i].tag
		b.furniture = b.furniture.filter(func(f): return not String(f.kind).begins_with("f") or f.kind.length() > 4)
		for r: Dictionary in rows:
			var in_shelter: int = refs.find(
				String(r.note).get_slice("the shelter ", 1).get_slice(",", 0).get_slice(" ", 0)
			)
			if String(r.ref).begins_with("J") and in_shelter >= 0:
				var s: Dictionary = shelters[in_shelter]
				var at := Vector2(s.at[0], s.at[1])
				if not b.parking.any(func(p): return at.distance_to(Vector2(p.at[0], p.at[1])) < 5.0):
					b.furniture.append({"kind": r.kind, "at": s.at, "heading": s.heading})
	load("res://flight/fly.gd").start(int(OS.get_environment("SHOT_MISSION")))
	var tv: Node = null
	await process_frame
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	await ground_streamed(tv, 30000, 20)
	tv.addon.ui.visible = false
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for v: String in OS.get_environment("SHOT_VIEWS").split(";", false):
		var p := v.get_slice(":", 1).split(",")
		var eye: Vector3
		var at: Vector3
		if p[0].begins_with("S"):
			var s: Dictionary = shelters[refs.find(p[0])]
			var h := deg_to_rad(float(s.heading))
			var m := Vector3(s.at[0], s.at[1], 2.0)
			at = m
			eye = m + Vector3(sin(h), cos(h), 0) * float(p[1]) + Vector3(cos(h), -sin(h), 0) * float(p[2])
			eye.z = float(p[3])
		else:
			eye = Vector3(float(p[0]), float(p[1]), float(p[2]))
			at = Vector3(float(p[3]), float(p[4]), float(p[5]))
		var ground := func(w: Vector3) -> Vector3:
			var q: Vector3 = tv.world_to_scene(Vector3(w.x, w.y, 0.0))
			var z = tv.terrain.height_at(q)
			return Vector3(q.x, w.z + (float(z) if z != null else 0.0), q.z)
		var e: Vector3 = ground.call(eye)
		if OS.get_environment("SHOT_FLYING") != "" and p[0].begins_with("S"):
			while not airbases._furniture.has_meta("done"):
				await process_frame
			_fly_in(airbases._furniture, ground.call(at))
		_fov = float(p[-1])
		_xf = Transform3D(Basis.looking_at(ground.call(at) - e, Vector3.UP), e)
		await frames(100)
		_light_shelters(airbases._furniture)
		await frames(200)
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(dir.path_join("%s_%s.jpg" % [stem, v.get_slice(":", 0)]), 0.92)
		print(
			(
				"SHOT %s %s: %d draw calls, %d triangles"
				% [
					stem,
					v.get_slice(":", 0),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				]
			)
		)
		if OS.get_environment("SHOT_COST") != "":
			await _cost(v.get_slice(":", 0), airbases._furniture)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)


## The shelters' light (base_furniture.gd light_insides) by this view's camera: the game places it by the chase camera
## before _pre_draw moves that, so the group is renamed, out of its sight.
func _light_shelters(furniture: Node3D) -> void:
	var group := furniture.get_node_or_null("shelter")
	group = group if group != null else furniture.get_node_or_null("lit")
	if group != null:
		group.name = "shelter"
		_pre_draw()
		_furniture_script().light_insides(furniture)
		group.name = "lit"


## The flying model (AircraftModel) stands in for the parked jet nearest `at`.
func _fly_in(furniture: Node3D, at: Vector3) -> void:
	var near: MeshInstance3D = null
	for j: MeshInstance3D in furniture.find_children("*", "MeshInstance3D", true, false):
		if j.get_parent().name.begins_with("f") and j.get_parent() != furniture:
			if near == null or j.global_position.distance_to(at) < near.global_position.distance_to(at):
				near = j
	var kind := String(near.get_parent().name)
	var model_script: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var gltf: GDScript = load("res://shared/util/gltf.gd")
	var path: String = _furniture_script().jet_model(kind)
	var node: Node3D = gltf.instance(gltf.model(path))
	var m: Node3D = model_script.new()
	var d: Dictionary = model_script.load_descriptor("f16" if kind == "f16i" else kind)
	m.setup(node, model_script.detailed_descriptor(d, node), -1, true)
	near.get_parent().add_child(m)
	m.global_transform = Transform3D(near.global_basis.orthonormalized(), near.global_position)
	var low := INF
	for w: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if w.is_visible_in_tree():
			low = minf(low, (w.global_transform * w.get_aabb()).position.y)
	m.global_position.y += at.y - 2.0 - low
	print(
		"FLYING %s: parked origin %.2f m over the floor, flying %.2f" % [kind, near.position.y - at.y + 2, at.y - low]
	)
	near.visible = false


## The view's GPU time with the buildings and hangars shown less hidden: the median of the pairs.
func _cost(view: String, furniture: Node3D) -> void:
	var nodes: Array = ["buildings", "building", "hangar"].map(furniture.get_node_or_null).filter(
		func(n): return n != null
	)
	var diffs: Array[float] = []
	var shown: Array[float] = []
	for pair in 8:
		var ms := [0.0, 0.0]
		for on in [1, 0]:
			for n: Node3D in nodes:
				n.visible = on == 1
			await frames(10)
			for f in 60:
				await process_frame
				ms[on] += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()) / 60.0
		diffs.append(ms[1] - ms[0])
		shown.append(ms[1])
	for n: Node3D in nodes:
		n.visible = true
	diffs.sort()
	shown.sort()
	print("COST %s: %+.2f ms (quartiles %+.2f / %+.2f) of %.1f ms" % [view, diffs[4], diffs[2], diffs[6], shown[4]])


func _furniture_script() -> GDScript:
	return load("res://shared/terrain/base_furniture.gd")
