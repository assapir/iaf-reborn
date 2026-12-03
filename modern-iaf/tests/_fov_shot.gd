# Dev helper (not run by tools/test.sh): the 3D cockpit at its opening 85° and at its widest zoom
# (Settings.cockpit_widest_deg, docs/views.md §4.4), the same head, frozen 3 s after an --at start:
# SHOT_OUT/<SHOT_NAME>_85.png and _widest.png, and the frame's measured render time (CPU + GPU, ms, 60 frames' mean).
# SHOT_DOWN=<deg>: the same again with the head that far down (_down_85.png, _down_widest.png); SHOT_LOOK=<name>:<yaw>:
# <pitch> (deg, + right, + up): the same at that head (_<name>_85.png, _<name>_widest.png); SHOT_BODY=0: the pilot's
# body hidden (cockpit3d.gd body_off); SHOT_VOICE=1: the pilot's Gender a woman (the woman's body). The notebook
# is stowed.
#   flock -o ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> SHOT_NAME=f16i \
#     SHOT_MISSION=2011 -- --log-file <t> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_fov_shot.gd \
#     -- --at 672750 3537452 240 100 0
extends "res://../tests/godot/base.gd"


func run() -> void:
	settings().show_info = false
	if _env("SHOT_VOICE", "") != "":
		IafPilotLog.set_voice(settings().records_db(), settings().pilot(), int(_env("SHOT_VOICE", "0")))
	load("res://flight/fly.gd").start(int(_env("SHOT_MISSION", "2011")))
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
		if tv != null and tv.get("addon") != null and tv.addon.result.is_empty():
			tv.addon.result = {"pass": true}
	await create_timer(3.0).timeout
	Engine.time_scale = 0.0
	var kb = tv.addon.get("kneeboard") if tv.get("addon") != null else null
	if kb != null and kb.raised:
		kb.set_raised(false)
	if tv.cockpit_3d != null and _env("SHOT_BODY", "1") == "0":
		tv.cockpit_3d.body_off = true
	var c: Node = tv.cockpit
	var vp := get_root().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var heads := [["", 0.0, 0.0]]  # [name, yaw, pitch]
	if _env("SHOT_DOWN", "") != "":
		heads.append(["down_", 0.0, -float(_env("SHOT_DOWN", "0"))])
	if _env("SHOT_LOOK", "") != "":
		var p := _env("SHOT_LOOK", "").split(":")
		heads.append([p[0] + "_", float(p[1]), float(p[2])])
	var shots := []  # [yaw, pitch, zoom, name]
	for h in heads:
		shots += [[h[1], h[2], c.ZOOM_MIN, h[0] + "85"], [h[1], h[2], c.zoom_floor(), h[0] + "widest"]]
	for z in shots:
		tv.views.snap = Vector2(deg_to_rad(z[0]), deg_to_rad(z[1]))
		c.zoom = z[2]
		await frames(30)
		var ms := 0.0
		for i in 60:
			await RenderingServer.frame_post_draw
			ms += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var w: float = c.get_viewport_rect().size.x
		print("FOV %s %.1f° frame %.2f ms" % [z[3], rad_to_deg(2.0 * atan(w / 2.0 / c.focal_length())), ms / 60.0])
		get_root().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [_env("SHOT_NAME", "jet"), z[3]]))
	Engine.time_scale = 1.0
	check(true, "shot")
