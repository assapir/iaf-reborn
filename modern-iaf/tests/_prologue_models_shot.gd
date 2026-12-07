# Dev helper (not run by tools/test.sh): pictures of the prologue's own models (modern-iaf/docs/campaign-plan.md
# §16.9; tools/enemy_models/missiles.py) loaded through shared/util/gltf.gd as the game loads a unit's model, on the
# Sufa's range: the Kheibar Shekan and the Shahed-238 in level flight, Arrow 2, Arrow 3 and the Stunner climbing, and
# the David's Sling launcher on the ground. SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_prologue_models_shot.gd
extends "res://tests/_enemy_models_shot.gd"

const DIR := "res://shared/extra/models/"


## The model `id` placed (_put_model).
func _put(id: String, at: Vector3, heading: float, up := 0.0, pitch := 0.0) -> Vector3:
	return _put_model(DIR + id + "/" + id + ".glb", at, heading, up, pitch)


func run() -> void:
	gltf = load("res://shared/util/gltf.gd")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	await require_data()
	var s := settings()
	s.show_info = false
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-models", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	s.invulnerable = true
	tv.addon.ui.visible = false
	var j: Vector3 = tv.player_world()
	var at := j + Vector3(0, 30000, 0)
	var ks := _put("kheibar_shekan", at, 250.0, 60.0, -20.0)
	var sh := _put("shahed238", at + Vector3(200, 0, 0), 250.0, 40.0)
	var a2 := _put("arrow2", at + Vector3(400, 0, 0), 0.0, 30.0, 75.0)
	var a3 := _put("arrow3", at + Vector3(600, 0, 0), 0.0, 30.0, 80.0)
	var st := _put("stunner", at + Vector3(800, 0, 0), 0.0, 20.0, 70.0)
	var ds := _put("davids_sling_launcher", at + Vector3(300, -900, 0), 30.0)
	var sp: Vector3 = tv.world_to_scene(Vector3(j.x, j.y, _ground(j) + 3000.0))
	tv.rig.position = sp
	tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 4.0)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	_look(ks, 160.0, 22.0, 2.0, 0.0, true)
	await _shot("show_kheibar_shekan")
	_look(sh, 140.0, 7.5, 1.5, 0.0, true)
	await _shot("show_shahed238")
	_look(a2, 120.0, 14.0, -3.0, 0.0, true)
	await _shot("show_arrow2")
	_look(a3, 120.0, 11.0, -3.0, 0.0, true)
	await _shot("show_arrow3")
	_look(st, 120.0, 9.0, -2.0, 0.0, true)
	await _shot("show_stunner")
	_look(ds, 300.0, 22.0, 5.0, 3.0)
	await _shot("show_davids_sling_launcher")
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
