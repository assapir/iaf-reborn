# Dev helper (not run by tools/test.sh): the taxiway signs a pilot sees leaving the start spot (airbases.md §9), a
# start-up mission (SHOT_MISSION, default 2031 the Adir at Nevatim), the lesson's boxes hidden.
# SHOT_POSES "name:x,y,hdg;…": a free camera at world (UTM 36N) x, y, at the eye's height (3 m over the jet's ground),
# looking along grid heading hdg; SHOT_DIR/<SHOT_NAME>_<name>.jpg each. The pilot's view from the spot:
# <SHOT_NAME>_cockpit.
# A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> SHOT_NAME=<n> \
#     SHOT_POSES="door:691061.3,3454011.8,191" -- --log-file <temp> --resolution 1600x900 --path modern-iaf \
#     -s ../modern-iaf/tests/_taxi_signs_shot.gd
extends "res://../tests/godot/base.gd"

var _cam: Camera3D
var _xf := Transform3D.IDENTITY


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(70.0, 0.05, 30000.0)


func _save(path: String) -> void:
	await frames(60)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.9)


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var stem := OS.get_environment("SHOT_NAME")
	DirAccess.make_dir_recursive_absolute(dir)
	settings().show_info = false
	var mission := OS.get_environment("SHOT_MISSION")
	load("res://flight/fly.gd").start(int(mission) if mission != "" else 2031)
	var tv: Node = null
	await process_frame
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	await ground_streamed(tv, 30000, 20)
	await create_timer(3.0).timeout
	tv.addon.ui.visible = false
	tv.in_cockpit = true
	await _save(dir.path_join(stem + "_cockpit.jpg"))
	var z: float = tv.player_world().z + 1.0
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	for pose in OS.get_environment("SHOT_POSES").split(";", false):
		var nv := pose.split(":")
		var v := nv[1].split_floats(",")
		var h := deg_to_rad(v[2])
		# SHOT_GROUND=1 (a base away from the jet, `-- --at` over it): the eye 3 m over the terrain at the pose.
		if OS.get_environment("SHOT_GROUND") == "1":
			var g: Variant = tv.terrain.height_at(tv.world_to_scene(Vector3(v[0], v[1], 0.0)))
			z = (0.0 if g == null else float(g)) + 3.0
		var pos: Vector3 = tv.world_to_scene(Vector3(v[0], v[1], z))
		var at: Vector3 = tv.world_to_scene(Vector3(v[0] + sin(h) * 50.0, v[1] + cos(h) * 50.0, z - 2.0))
		_xf = Transform3D(Basis.looking_at(at - pos, Vector3.UP), pos)
		await _save(dir.path_join("%s_%s.jpg" % [stem, nv[0]]))
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
