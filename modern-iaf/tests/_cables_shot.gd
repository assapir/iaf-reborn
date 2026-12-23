# Dev helper (not run by tools/test.sh): a base's arresting cables (docs/f15i.md §4.1, its file's `arresting_gear`)
# in a real render: Hatzerim's from its free flight, base SHOT_ICAO's from a free flight started over it
# (`-- --at <X> <Y> 1500 0 0`, its lineup in airbases.json). Each cable from overhead
# (SHOT_DIR/cable_<runway>_<n>_top.png) and, for each runway's first, at runway level from 30 m along the runway
# (..._level.png). The camera is the chase camera
# placed by us. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_cables_shot.gd
extends "res://../tests/godot/base.gd"


## Puts `cam` at `eye` looking at `at` after everything else each frame.
class Placer:
	extends Node
	var cam: Camera3D
	var eye: Vector3
	var at: Vector3

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		cam.look_at_from_position(eye, at, Vector3.UP if absf((eye - at).normalized().y) < 0.99 else Vector3.FORWARD)


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	settings().show_info = false
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var icao := _env("SHOT_ICAO", "LLHB")
	var tv: Node = await start_mission(sim_mission("hatzerim_free") if icao == "LLHB" else -1)
	if tv.addon != null:
		tv.addon.ui.visible = false
	await fly(tv, 2.0)
	await ground_streamed(tv, 30000, 10)
	var furniture: Node = null
	for i in 600:
		furniture = tv.find_child("BaseFurniture", true, false)
		if furniture != null and furniture.has_meta("done"):
			break
		await process_frame
	check(furniture != null, "the base's furniture built")
	tv.in_cockpit = false
	tv.views.set_orbit(tv.rig, tv.CHASE_OFFS, 1.0, tv.views.CHASE, false)
	var cam: Camera3D = tv.chase
	cam.fov = 50.0
	var o: Vector2 = tv.terrain.world_origin
	var airbases: GDScript = load("res://shared/terrain/airbases.gd")
	var count := 0
	for b: Dictionary in airbases.bases():
		if String(b.get("icao", "")) != icao:
			continue
		var ri := 0
		for r: Dictionary in b.get("runways", []):
			ri += 1
			var a := deg_to_rad(float(r.heading))
			var along := Vector3(sin(a), 0.0, -cos(a))
			var n := 0
			for c: Array in r.get("cables", []):
				var mid := Vector3(
					(float(c[0][0]) + float(c[1][0])) / 2.0 - o.x, 0.0, -((float(c[0][1]) + float(c[1][1])) / 2.0 - o.y)
				)
				var h = tv.terrain.height_at(mid)
				mid.y = float(h) if h != null else 0.0
				var name := "cable_r%d_%03d_%d" % [ri, roundi(float(r.heading)), n]
				await _shoot(tv, cam, mid + along * 6.0 + Vector3.UP * 45.0, mid, dir, name + "_top")
				if n == 0:
					await _shoot(tv, cam, mid - along * 30.0 + Vector3.UP * 1.2, mid, dir, name + "_level")
				n += 1
				count += 1
	check(count > 0, "%s's cables (%d)" % [icao, count])


func _shoot(tv: Node, cam: Camera3D, eye: Vector3, at: Vector3, dir: String, name: String) -> void:
	var place := Placer.new()
	place.cam = cam
	place.eye = eye
	place.at = at
	tv.add_child(place)
	await frames(20)
	await RenderingServer.frame_post_draw
	check(get_root().get_texture().get_image().save_png(dir.path_join(name + ".png")) == OK, "saved " + name)
	place.queue_free()
