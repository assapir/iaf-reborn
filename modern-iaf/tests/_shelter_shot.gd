# Dev helper (not run by tools/test.sh): the player's jet at its start spot (airbases.md §5: in a shelter where the
# base has them), a start-up mission (SHOT_MISSION, default 2011 the Sufa at Ramon; 2031 the Adir at Nevatim), the
# lesson's boxes hidden.
# SHOT_DIR/<SHOT_NAME>_<view>.jpg: cockpit (the pilot's view), outside (from 45 m ahead of the nose, 3 m up, looking
# back at the jet), front (75 m ahead, 4 m up: the shelter on its apron), behind (45 m behind it, 3 m up: the
# shelter's back), inside, aft (inside, from by the door, looking at the back wall) and above (90 m up, 60 m behind,
# looking down the nose's way: the way out). The site's base
# pictures (site/full/bases_ramon_shelter_*) are inside (day) and outside (`--hour 22`), with the Graphics
# "everything" preset. The same script
# runs on main (before pictures). Night: `-- --hour 22`. SHOT_COST=1: also the GPU ms of the shade under the jet.
# A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> SHOT_NAME=<n> \
#     -- --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_shelter_shot.gd \
#     [-- --hour 22]
extends "res://../tests/godot/base.gd"

var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 60.0


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.05, 30000.0)


func _save(path: String) -> void:
	await frames(60)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.9)


## The frame's GPU ms with and without the shade under the jet, in turn (the `inside` view).
func _cost(tv: Node) -> void:
	var shade: MeshInstance3D = tv.rig.get_node("shade")
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var sums := {true: [], false: []}
	for turn in 16:
		var on := turn % 2 == 0
		shade.layers = 1 << 18 if on else 0
		await frames(10)
		var ms := []
		for i in 60:
			await RenderingServer.frame_post_draw
			ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		ms.sort()
		sums[on].append(ms[30])
	for on in sums:
		sums[on].sort()
		print("COST shade %s: median %.3f ms of %s" % [on, (sums[on][3] + sums[on][4]) / 2.0, sums[on]])


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var stem := OS.get_environment("SHOT_NAME")
	DirAccess.make_dir_recursive_absolute(dir)
	settings().show_info = false
	var mission := OS.get_environment("SHOT_MISSION")
	load("res://flight/fly.gd").start(int(mission) if mission != "" else 2011)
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
	# The free camera, placed in the world's frame round the jet: [name, its place and the point it looks at (metres
	# ahead, right and up of the jet), the vertical field of view (deg)].
	var w: Vector3 = tv.player_world()
	var h := deg_to_rad(float(tv.flight.state().heading))
	var fwd := Vector3(sin(h), cos(h), 0)
	var right := Vector3(cos(h), -sin(h), 0)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	var views := [
		["outside", Vector3(45, 0, 3), Vector3.ZERO, 60.0],
		["front", Vector3(75, 0, 4), Vector3.ZERO, 60.0],
		["behind", Vector3(-45, 0, 3), Vector3.ZERO, 60.0],
		["above", Vector3(-60, 0, 90), Vector3(40, 0, 0), 60.0],
		["inside", Vector3(-9, -7, 2.5), Vector3(8, 0, 2), 60.0],
		["aft", Vector3(10, 6, 2.5), Vector3(-15, 0, 3), 60.0],
	]
	if OS.get_environment("SHOT_FILM") != "":
		# The start-up short's cameras (_startup_movie.gd): the opening, the nose from low, the flight controls' check,
		# the canopy, the jet at idle in the shelter's mouth. A portrait window (--resolution 608x1080) frames them.
		views = [
			["film_open", Vector3(40, -9, 1.2), Vector3(2, 0, 1.9), 24.0],
			["film_nose", Vector3(12, 7, 0.8), Vector3(1, 0, 2.2), 38.0],
			["film_controls", Vector3(30, 6, 2.4), Vector3(-2, 0, 1.5), 30.0],
			["film_canopy", Vector3(13, -2.5, 3.6), Vector3(4, 0, 2), 34.0],
			["film_mouth", Vector3(30, -13, 1.0), Vector3(2, 0, 1.8), 30.0],
		]
	for v in views:
		var e: Vector3 = v[1]
		var l: Vector3 = v[2]
		var pos: Vector3 = tv.world_to_scene(w + fwd * e.x + right * e.y + Vector3(0, 0, e.z))
		var at: Vector3 = tv.world_to_scene(w + fwd * l.x + right * l.y + Vector3(0, 0, l.z))
		_fov = v[3]
		_xf = Transform3D(Basis.looking_at(at - pos, Vector3.UP), pos)
		await _save(dir.path_join("%s_%s.jpg" % [stem, v[0]]))
	if OS.get_environment("SHOT_COST") != "":
		await _cost(tv)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
