# Dev helper (not run by tools/test.sh): pictures of the strike target's hardened aircraft shelter model
# (modern-iaf/docs/campaign-plan.md §16.10; tools/enemy_models/targets.py hardened_shelter) loaded through
# shared/util/gltf.gd, on the Sufa's range: Isfahan's row of four (OpenStreetMap), from above north up as the
# Vantor imagery of 22 February 2026 shows them, from the ground at the doors and from behind, then as a strike sees
# them (a 25° dive from 2 km with the HUD's view, and through a targeting pod's narrow view). SHOT_BENCH=1 then
# measures the frame with six shelters drawn and hidden (300 frames each; campaign-plan.md §16.6).
# SHOT_SET=key=value,... sets settings first (all settings on: antialiasing=taa,upscaling=quality,clouds=volumetric).
# SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_target_shelter_shot.gd
extends "res://tests/_target_models_shot.gd"


func run() -> void:
	gltf = load("res://shared/util/gltf.gd")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	await require_data()
	var s := settings()
	s.show_info = false
	for kv in OS.get_environment("SHOT_SET").split(",", false):
		var p := kv.split("=")
		if p.size() == 2:
			var cur = s.get(p[0])
			s.set(p[0], (p[1] == "true") if cur is bool else type_convert(p[1], typeof(cur)))
	var id := sim_mission("ramon_range")
	load(FLY).prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-models", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	s.invulnerable = true
	tv.addon.ui.visible = false
	var j: Vector3 = tv.player_world()
	var at := j + Vector3(0, 30000, 0)
	var sp: Vector3 = tv.world_to_scene(Vector3(j.x, j.y, _ground(j) + 3000.0))
	tv.rig.position = sp
	tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 4.0)
	await ground_streamed(tv, 30000, 20)
	var first := tv.get_child_count()
	# Isfahan's row as OpenStreetMap has it (ways 1198397958-61): four 21.3 m apart along 123°, their doors to 212°,
	# toward the apron and its taxiway stubs; two more along the line for the bench's six
	var row := []
	var along := Vector3(sin(deg_to_rad(123.0)), cos(deg_to_rad(123.0)), 0)
	for k in 6:
		row.append(_put("hardened_shelter", at + along * 21.3 * (k - 1.5), 212.0))
	var mid: Vector3 = (row[1] + row[2]) / 2.0
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	for k in [4, 5]:  # the four of the row in the pictures
		tv.get_child(first + k).visible = false
	_fov = 30.0
	_look(mid, 180.0, 60.0, 400.0, 0.0)  # from high, a little south of the vertical, north up
	await _shot("above_row")
	_fov = 50.0
	_look(row[1], 212.0, 70.0, 1.7, 5.0)  # at the doors, a man's eye
	await _shot("ground_doors")
	_look(row[0], 32.0 + 20.0, 60.0, 1.7, 5.0)  # from behind, the rounded backs
	await _shot("ground_backs")
	_fov = 45.0
	await _strike(mid, 200.0, "row", 6.0)
	if OS.get_environment("SHOT_BENCH") == "1":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # the frame's own time, not the screen's
		s.vsync = false
		var nodes := tv.get_children().slice(first, first + 6)
		for n in nodes:
			n.visible = true
		_look(mid, 200.0, 2500.0, 1200.0, 0.0)
		var on := await _measure()
		for n in nodes:
			n.visible = false
		var off := await _measure()
		print(
			(
				"BENCH shelters (%d): frame %.2f -> %.2f ms, GPU %.2f -> %.2f ms, draw calls %d -> %d"
				% [nodes.size(), off[0], on[0], off[1], on[1], off[2], on[2]]
			)
		)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
