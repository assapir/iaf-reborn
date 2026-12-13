# Dev helper (not run by tools/test.sh): pictures of the Yak-130 model (modern-iaf/docs/campaign-plan.md §16.2; the
# FlightGear Yak-130, iaf-convert yak130-detailed) loaded through shared/util/gltf.gd, on the Sufa's range: parked,
# from the cameras of its reference photographs (the RIAT 2012 side view, the IRIAF's apron picture of 7-9701); in the
# air with the gear up, from a chase camera and as a fighter sees it from behind (the HUD's 45° at 150 m, 300 m and
# 1 km); a parked pair as a strike sees it. SHOT_BENCH=1 then measures the frame, vsync off, with a pair in the air
# 400 m ahead drawn and hidden (300 frames each; campaign-plan.md §16.6). SHOT_SET=key=value,... sets settings first
# (all settings on: antialiasing=taa,upscaling=quality,clouds=volumetric). SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_yak130_shot.gd
extends "res://tests/_target_models_shot.gd"

## The model's origin over the ground with the gear down (crates/iaf-tools/src/yak130.rs AXIS_H).
const AXIS_H := 1.35


## The gear shown down (parked) or up (in the air: the legs and open doors hidden, the shut doors shown).
func _gear(at: Vector3, down: bool) -> void:
	var n: Node = tv.get_child(tv.get_child_count() - 1)
	for name in ["LdgF", "LdgL", "LdgR", "LdgDr"]:
		var p := n.find_child(name, true, false) as Node3D
		if p != null:
			p.visible = down
	var up := n.find_child("LdgDrUp", true, false) as Node3D
	if up != null:
		up.visible = not down
	check(n.find_child("LdgF", true, false) != null, "the gear's nodes at %s" % at)


func _yak(at: Vector3, heading: float, alt := 0.0) -> Vector3:
	var w := _put_model(DIR + "yak130/yak130.glb", at, heading, AXIS_H if alt == 0.0 else alt)
	_gear(w, alt == 0.0)
	return w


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
	# parked, its nose east: the left side faces north
	var yak := _yak(at, 90.0)
	var pair := [_yak(at + Vector3(400, 0, 0), 200.0), _yak(at + Vector3(415, -12, 0), 200.0)]
	var air := [_yak(at + Vector3(0, 3000, 0), 0.0, 1500.0), _yak(at + Vector3(-18, 2988, 0), 0.0, 1500.0)]
	var air_nodes := tv.get_children().slice(tv.get_child_count() - 2)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	# The RIAT 2012 side view (Wikimedia Commons), solved in Blender from its overlay: an orthographic-like view of the
	# left side from 60 m, the picture's middle 0.41 m behind the model's origin and 1.885 m up; 12.5 m across.
	_fov = 6.70  # vertical, at 1600 x 900: the picture's 12.5 m across
	_look(yak + Vector3(-0.41, 0, 0), 0.0, 60.0, 1.885, 1.885)
	await _shot("photo_riat_side")
	# The IRIAF's apron picture of 7-9701 (2023): from the right front, 20.9 m off, 2.25 m up (Blender's fit).
	_fov = 22.9
	_look(yak + Vector3(-0.9, 0, 0), 140.05, 20.87, 2.25, 1.75)
	await _shot("photo_iriaf_apron")
	_fov = 45.0
	_look(yak, 220.0, 16.0, 4.0, 1.5)
	await _shot("parked_left_rear")
	# In the air: the chase view, then a fighter's HUD view from behind (300 m, 1 km) and from the side at 2 km.
	_look(air[0], 200.0, 22.0, 4.0, 0.0, true)
	await _shot("air_chase")
	_look(air[0] + Vector3(-9, -6, 0), 185.0, 150.0, 12.0, 0.0, true)
	await _shot("fighter_150m")
	_look(air[0] + Vector3(-9, -6, 0), 180.0, 300.0, 30.0, 0.0, true)
	await _shot("fighter_300m")
	_look(air[0] + Vector3(-9, -6, 0), 180.0, 1000.0, 80.0, 0.0, true)
	await _shot("fighter_1km")
	_fov = 3.0
	_look(air[0] + Vector3(-9, -6, 0), 180.0, 4000.0, 300.0, 0.0, true)
	await _shot("fighter_4km_pod")
	_fov = 45.0
	await _strike(pair[0], 200.0, "pair_parked")
	if OS.get_environment("SHOT_BENCH") == "1":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # the frame's own time, not the screen's
		s.vsync = false
		_look(air[0] + Vector3(-9, -6, 0), 180.0, 400.0, 20.0, 0.0, true)
		var on := await _measure()
		for n in air_nodes:
			n.visible = false
		var off := await _measure()
		print(
			(
				"BENCH yak130 pair: frame %.2f -> %.2f ms, GPU %.2f -> %.2f ms, draw calls %d -> %d"
				% [off[0], on[0], off[1], on[1], off[2], on[2]]
			)
		)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
