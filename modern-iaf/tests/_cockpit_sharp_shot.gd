# Dev helper (not run by tools/test.sh): the 3D cockpit's sharpness with Upscaling (docs/cockpit.md "Cockpit at the
# origin", cockpit_sharp.gdshader), a real render on the runway of SHOT_MISSION (default 2012: the Sufa at Ramon; 2032:
# the F-35I at Nevatim; `-- --at x y alt heading pitch` places the jet in the air, as _cockpit_look_shot.gd), the head
# ahead, after 6 s, the flight then frozen: SHOT_OUT/SHOT_NAME.png. SHOT_SET=key=value,... sets settings
# first (e.g. upscaling=quality); SHOT_HOUR=h the clock (22: night); SHOT_SOFT=1 leaves the sharp layer out (the
# cockpit as before it); SHOT_UNIT=n the player's jet made unit n (5: the Ra'am), the same ground and view for
# another cockpit; SHOT_BENCH=s then prints the mean frame time and the main view's median GPU time over s seconds, the
# draw calls, primitives and texture memory, and the cockpit's own viewport's median GPU time (cockpit_origin.gd);
# SHOT_HIDE=name,... hides those nodes (a knock-out: "cockpit_cut" the Ra'am's own exterior from the seat).
#   flock -o ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> SHOT_NAME=sufa \
#     SHOT_SET=upscaling=quality -- --log-file <t> --resolution 1920x1080 --path modern-iaf \
#     -s ../modern-iaf/tests/_cockpit_sharp_shot.gd
extends "res://../tests/godot/base.gd"


func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	settings().show_info = false
	for kv in OS.get_environment("SHOT_SET").split(",", false):
		var p := kv.split("=")
		var cur = settings().get(p[0])
		settings().set(p[0], (p[1] == "true") if cur is bool else p[1])
	var mission := OS.get_environment("SHOT_MISSION")
	var fly_gd = load("res://flight/fly.gd")
	fly_gd.start(int(mission) if mission != "" else 2012)
	if OS.get_environment("SHOT_UNIT") != "":  # the player's jet made that unit (its record's number; the scene waits)
		var m: Dictionary = settings().mission_files_override[0].data
		for e in m.entities.items:
			if String(e.get("0x2bc", "")) == "Player1":
				e["0x2c6"] = int(OS.get_environment("SHOT_UNIT"))
		fly_gd.set_jet(m)
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	await create_timer(4.0).timeout
	tv = current_scene  # --at starts the flight again in the air
	if OS.get_environment("SHOT_HOUR") != "":
		tv.runtime.misc["0x460"] = float(OS.get_environment("SHOT_HOUR")) * 3600.0 - tv.runtime.now
		tv._tod_t = -INF
		tv.cockpit.night = preload("res://shared/terrain/time_of_day.gd").cockpit_night(tv.time_of_day())
	if OS.get_environment("SHOT_SOFT") == "1" and tv.cockpit_origin != null:
		tv.cockpit_origin._sharp.get_child(1).visible = false  # the sharp layer and its probe left out
		tv.cockpit_origin._quad.material_override.set_shader_parameter("probe", false)
		tv.cockpit_origin._probe.visible = false
	for name in OS.get_environment("SHOT_HIDE").split(",", false):
		for nd: Node in tv.find_children(name, "Node3D", true, false):
			nd.visible = false
			print("hidden ", nd.get_path())
	await create_timer(2.0).timeout
	tv.frozen = true  # the same picture and load in every run
	tv.fm_stopped = true
	await frames(10)
	print("scale ", get_root().scaling_3d_scale, " origin ", tv.cockpit_origin != null)
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	get_root().get_texture().get_image().save_png(dir.path_join(OS.get_environment("SHOT_NAME") + ".png"))
	var secs := float(OS.get_environment("SHOT_BENCH"))
	if secs <= 0.0:
		return
	var vp := get_root().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	# The cockpit's own world (cockpit_origin.gd) is a SubViewport: its GPU time is not in the main view's.
	var cvp: RID = tv.cockpit_origin.viewport.get_viewport_rid() if tv.cockpit_origin != null else RID()
	if cvp.is_valid():
		RenderingServer.viewport_set_measure_render_time(cvp, true)
	await frames(30)
	var n := 0
	var gpu := PackedFloat64Array()
	var cgpu := PackedFloat64Array()
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		if cvp.is_valid():
			cgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(cvp))
		n += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	gpu.sort()  # the median: one sample of the GPU timer can be garbage (1e10 ms)
	cgpu.sort()
	if not cgpu.is_empty():
		print("BENCH cockpit viewport gpu median %.2f ms" % cgpu[cgpu.size() / 2])
	var info := [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) >> 20,
	]
	print("BENCH frames %d frame %.2f ms gpu median %.2f ms draws %d prims %d tex %d MB" % ([n, ms, gpu[n / 2]] + info))
