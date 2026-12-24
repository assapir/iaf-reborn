# Dev helper (not run by tools/test.sh): the F-16s' ejection seat, pedals, throttle and floor from the pilot's eye
# (modern-iaf/docs/cockpit.md §5.15): SHOT_OUT/<jet>_<view>[_night].png, the engine running, no lesson on the screen.
# SHOT_JETS=f16i and SHOT_ONLY=down,back,... pick; SHOT_COST=1 prints each view's GPU time instead.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f16_seat_shot.gd [-- --hour 22]
extends "res://tests/test_mvp.gd"

const FREE := {"f16d": "ramat_david_free", "f16i": "ramon_free"}
## name, yaw, pitch, the horizontal field of view (deg; 0 the game's own), the head's lean
const VIEWS := [
	["down", 0.0, -62.0, 100.0],
	["back", 165.0, -28.0, 100.0],
	["ahead", 0.0, -12.0, 90.0],
	["pedals", 0.0, -42.0, 60.0],
	["throttle", -58.0, -40.0, 60.0],
	["over", 30.0, -58.0, 100.0, Vector3(-0.09, 0.04, 0.0)],
]


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	settings().show_info = false
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var night := "_night" if "--hour" in OS.get_cmdline_user_args() else ""
	var jets := OS.get_environment("SHOT_JETS").split(",", false)
	var only := OS.get_environment("SHOT_ONLY").split(",", false)
	for jet: String in FREE:
		if not jets.is_empty() and not jet in jets:
			continue
		var s := settings()
		var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(FREE[jet] + ".json"))
		fly_gd.set_jet(m)
		s.mission_files_override = [{"name": FREE[jet], "data": m}]
		var tv: Node = await start_mission(int(m.sim.menu_id))
		s.mission_files_override = []
		tv.addon.kneeboard.set_raised(false)
		tv._press([200, 0, 0])  # Start engine
		Engine.time_scale = 8.0
		await fly(tv, 90.0)
		Engine.time_scale = 1.0
		for v: Array in VIEWS:
			if not only.is_empty() and not v[0] in only:
				continue
			tv.views.lean_to = v[4] if v.size() > 4 else null
			var cp = tv.cockpit
			cp.focal_3d = cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[3]) / 2.0) if v[3] > 0.0 else 0.0
			tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
			await fly(tv, 0.8)
			if OS.get_environment("SHOT_COST") != "":
				await _cost(tv, "%s %s" % [jet, v[0]])
				continue
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("%s_%s%s.png" % [jet, v[0], night]))
	check(true, "shots in %s" % dir)


## The render time (ms, the median of 240 frames), each viewport's.
func _cost(tv: Node, what: String) -> void:
	var vps: Array[RID] = [root.get_viewport_rid()]
	if tv.cockpit_origin != null:
		vps.append(tv.cockpit_origin.viewport.get_viewport_rid())
	var gpu := []
	var cpu := []
	for vp in vps:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 270:
		await process_frame
		if i < 30:
			continue
		var g := 0.0
		var c := 0.0
		for vp in vps:
			g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			c += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu.append(g)
		cpu.append(c)
	gpu.sort()
	cpu.sort()
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("COST %s gpu %.2f ms cpu %.2f ms draws %d" % [what, gpu[120], cpu[120], draws])
