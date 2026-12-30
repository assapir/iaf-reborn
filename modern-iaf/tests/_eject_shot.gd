# Dev helper (not run by tools/test.sh): an ejection in a real render (docs/f15i.md §4.7), from a Scramble air start.
# SHOT_JET: f15i (without), f16i, f16d or f35i. SHOT_OUT/<jet>_<t>.png at each of SHOTS' times after the pull (s): the
# fly-by view, on the jet, from 5 s on the player's parachute. At CLOSE_AT also <jet>_<view>.png of CLOSE: the parachute
# from close by, the pilot, and the pilot's own views: up, down, 45 degrees down, to each side.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_JET=f15i SHOT_OUT=<dir> -- \
#     --log-file <t> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_eject_shot.gd
extends "res://../tests/godot/base.gd"

## The view moves at 5 s; the flight ends at 9.1 s, the F-35I's at 8.7 (terrain_view.gd _eject_seen).
const SHOTS := [2.8, 4.5, 5.1, 7.0, 8.0, 8.6, 9.0]
const CLOSE_AT := 7.0
## View -> the eye, what it looks at (m, from the parachuter's hips: right, up, back), the field of view (degrees).
const CLOSE := {
	"outside": [Vector3(9, 1.0, -13), Vector3(0, 4.0, 0), 45.0],
	"above": [Vector3(-9, 15, -11), Vector3(0, 5.0, 0), 45.0],
	"body": [Vector3(1.6, 0.6, -2.6), Vector3(0, 0.15, 0), 45.0],
	"up": [Vector3(0, 0.78, -0.12), Vector3(0, 9.0, -1.5), 85.0],
	"down": [Vector3(0, 0.72, -0.33), Vector3(0, -3.2, -0.37), 65.0],
	"down45": [Vector3(0, 0.74, -0.18), Vector3(0, -3.26, -4.18), 85.0],
	"left": [Vector3(0, 0.74, -0.18), Vector3(-4, -1.8, -1.6), 85.0],
	"right": [Vector3(0, 0.74, -0.18), Vector3(4, -1.8, -1.6), 85.0],
}


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	settings().show_info = false
	var jet := OS.get_environment("SHOT_JET") if OS.has_environment("SHOT_JET") else "f15i"
	var tv: Node = await load("res://tests/test_eject_own.gd").air_start(self, jet, false)
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	tv._eject()
	var t0: float = tv._sim_time
	for t: float in SHOTS:
		while is_instance_valid(tv) and tv._sim_time - t0 < t:
			await process_frame
		if not is_instance_valid(tv) or current_scene != tv:
			print("the flight ended before %.1f s" % t)
			return
		await _save(dir.path_join("%s_%.1f.png" % [jet, t]))
		if t == CLOSE_AT and tv._chute != null:
			await _close(tv, dir.path_join(jet))
		print("SHOT ", jet, " ", t, " seats ", tv._seats.size(), " parachuters ", tv._parachuters.size())
	check(tv._chute != null, "%s: the player's parachute" % jet)


func _close(tv: Node, name: String) -> void:
	var before := root.get_camera_3d()
	tv.process_mode = Node.PROCESS_MODE_DISABLED  # it takes the view back each frame
	var cam := Camera3D.new()
	cam.environment = before.environment
	cam.attributes = before.attributes
	cam.cull_mask = before.cull_mask
	cam.near = 0.05
	cam.far = before.far
	tv._chute.add_child(cam)
	for view: String in CLOSE:
		var v: Array = CLOSE[view]
		cam.fov = v[2]
		cam.position = v[0]
		cam.look_at(tv._chute.to_global(v[1]))
		cam.make_current()
		await frames(3)
		await _save("%s_%s.png" % [name, view])
	before.make_current()
	tv.process_mode = Node.PROCESS_MODE_INHERIT
	cam.free()


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
