# Dev helper (not run by tools/test.sh): the 3D cockpit at its opening 85° and at its widest zoom
# (Settings.cockpit_widest_deg, docs/views.md §4.4), the same head, frozen 3 s after an --at start:
# SHOT_OUT/<SHOT_NAME>_85.png and _widest.png, and the frame's measured render time (CPU + GPU, ms, 60 frames' mean).
#   flock -o ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> SHOT_NAME=f16i \
#     SHOT_MISSION=2011 -- --log-file <t> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_fov_shot.gd \
#     -- --at 672750 3537452 240 100 0
extends "res://../tests/godot/base.gd"


func run() -> void:
	settings().show_info = false
	load("res://flight/fly.gd").start(int(_env("SHOT_MISSION", "2011")))
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
		if tv != null and tv.get("addon") != null and tv.addon.result.is_empty():
			tv.addon.result = {"pass": true}
	await create_timer(3.0).timeout
	Engine.time_scale = 0.0
	var c: Node = tv.cockpit
	var vp := get_root().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	for z in [[c.ZOOM_MIN, "85"], [c.zoom_floor(), "widest"]]:
		c.zoom = z[0]
		await frames(30)
		var ms := 0.0
		for i in 60:
			await RenderingServer.frame_post_draw
			ms += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var w: float = c.get_viewport_rect().size.x
		print("FOV %s %.1f° frame %.2f ms" % [z[1], rad_to_deg(2.0 * atan(w / 2.0 / c.focal_length())), ms / 60.0])
		get_root().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [_env("SHOT_NAME", "jet"), z[1]]))
	Engine.time_scale = 1.0
	check(true, "shot")
