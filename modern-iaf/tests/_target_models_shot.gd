# Dev helper (not run by tools/test.sh): pictures of the campaign's strike targets (modern-iaf/docs/campaign-plan.md
# §16.10; tools/enemy_models/targets.py) loaded through shared/util/gltf.gd as the game loads a unit's model, on the
# Sufa's range: each from its reference photograph's camera, then as a strike sees it (a 25° dive from 2 km with the
# HUD's view, and the same through a targeting pod's narrow view). With SHOT_PLACE=campaign: Epic Fury's day 1 flown
# (as test_campaign_day.gd) and the strike views of its launchers where the range stands them near Kermanshah, the
# other three models put beside them on that ground; SHOT_BENCH=1 then measures the frame with all of them drawn and
# hidden (300 frames each, the HUD's view of the area; campaign-plan.md §16.6). SHOT_DIR names the folder. A real
# render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_target_models_shot.gd
extends "res://tests/_enemy_models_shot.gd"

const DIR := "res://shared/extra/models/"
const FLY := "res://flight/fly.gd"

var _fov := 45.0


func _pre_draw() -> void:
	super()
	if is_instance_valid(_cam):
		_cam.set_perspective(_fov, 0.05, 30000.0)


## _look in the global frame: far from the range the floating origin moves the scene (terrain_view.gd _rebase).
func _look(at: Vector3, brg: float, back: float, up: float, aim := 2.0, airborne := false) -> void:
	super(at, brg, back, up, aim, airborne)
	_xf = tv.global_transform * _xf


func _put(id: String, at: Vector3, heading: float) -> Vector3:
	return _put_model(DIR + id + "/" + id + ".glb", at, heading)


## The strike's two views of `w`: the HUD's (45°) and a pod's (3°), from bearing `brg`.
func _strike(w: Vector3, brg: float, name: String, pod := 3.0) -> void:
	_fov = 45.0
	_look(w, brg, 1800.0, 850.0, 0.0)
	await _shot("strike_" + name)
	_fov = pod
	await _shot("pod_" + name)
	_fov = 45.0


func run() -> void:
	gltf = load("res://shared/util/gltf.gd")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	await require_data()
	var s := settings()
	s.show_info = false
	if OS.get_environment("SHOT_PLACE") == "campaign":
		await _campaign(s)
		return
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
	var tel := _put("emad_tel", at, 90.0)
	var tel_node: Node3D = tv.get_child(tv.get_child_count() - 1)
	var rad := _put("matla_ul_fajr", at + Vector3(600, 0, 0), 90.0)
	var hq := _put("thar_allah_hq", at + Vector3(0, 900, 0), 0.0)
	var pl := _put("qods_plant", at + Vector3(900, 1200, 0), 0.0)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	# The reference photographs' cameras (campaign-plan.md §16.10).
	# The parade photographs' cameras, solved by overlaying each on its photograph (Blender, the same model and field
	# of view): the side view 23 m off the left side abreast the cab, the oblique 22 m off the left front.
	_fov = 50.0
	_look(tel + Vector3(-1.5, -1, 0), 24.5, 25.3, 1.5, 7.5)
	await _shot("photo_tel_side")
	_fov = 53.0
	_look(tel + Vector3(0, -1, 0), 57.7, 22.5, 1.5, 3.2)
	await _shot("photo_tel_oblique")
	_fov = 45.0
	_look(tel + Vector3(4, 0, 0), 90.0 - 30.0, 22.0, 13.0, 2.5)
	await _shot("photo_tel_above")
	await _erector(tel, tel_node)
	_look(rad + Vector3(-4.8, 0, 0), 330.0, 21.0, 1.5, 7.5)  # Kermanshah 2023: from the left, behind the mast
	await _shot("photo_radar_oblique")
	_look(rad + Vector3(8.0, 0, 0), 125.0, 13.0, 1.2, 3.5)  # Tehran 2020: from the gooseneck's right
	await _shot("photo_radar_trailer")
	_look(hq, 180.0, 4.0, 500.0, 0.0)
	await _shot("photo_hq_above")
	_look(hq, 200.0, 220.0, 160.0, 5.0)
	await _shot("photo_hq_oblique")
	_look(pl, 180.0, 4.0, 900.0, 0.0)
	await _shot("photo_plant_above")
	_look(pl, 200.0, 420.0, 260.0, 5.0)
	await _shot("photo_plant_oblique")
	await _strike(tel, 200.0, "tel")
	await _strike(rad, 200.0, "radar")
	await _strike(hq, 200.0, "hq", 8.0)
	await _strike(pl, 200.0, "plant", 14.0)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)


## The launcher's set-up (flight/range.gd pose_tel, IafTel's angles) from the cameras of the 2015 test's photographs
## (campaign-plan.md §16.10): half raised from its left; raised; the missile alone on its stand from behind, as the
## Tasnim photograph, and from the right front, as the Fars one of a Shahab-3's launch; the stand folded after it.
## SHOT_NO_POSE=1: the model left as the game drew it before the set-up moved it (the before pictures).
func _erector(tel: Vector3, node: Node3D) -> void:
	var pose := func(e: float, s: float, loaded: bool) -> void:
		if OS.get_environment("SHOT_NO_POSE") != "1":
			load("res://flight/range.gd").pose_tel(node, {"erector": e, "stand": s, "loaded": loaded})
	var stand := tel + Vector3(-13.1, 0, 0)  # the standing missile (launcher.rs LAUNCH_BACK_M; the nose east)
	pose.call(45.0, 45.0, true)
	_fov = 45.0
	_look(tel + Vector3(-4, 0, 0), 10.0, 45.0, 1.6, 6.0)
	await _shot("tel_raising_left")
	pose.call(90.0, 90.0, true)
	await _shot("tel_raised_left")
	pose.call(0.0, 90.0, true)
	_fov = 22.0
	_look(stand, 270.0, 60.0, 1.6, 9.0)
	await _shot("tel_ready_behind")
	_fov = 30.0
	_look(tel + Vector3(-3, 0, 0), 150.0, 75.0, 2.0, 7.0)
	await _shot("tel_ready_right_front")
	pose.call(0.0, 0.0, false)
	_fov = 45.0
	_look(tel + Vector3(-4, 0, 0), 10.0, 45.0, 1.6, 4.0)
	await _shot("tel_stowed_left")


## Day 1's launchers at their place on the Iran map (test_campaign_day.gd's set-up), and the other models beside them.
func _campaign(s: Node) -> void:
	load("res://tests/test_front_end.gd").fixture(s)
	var db: String = s.records_db()
	var pilot: int = s.pilot()
	IafCampaign.forget(db, pilot, "epic_fury")
	IafCampaign.start(db, pilot, "epic_fury")
	IafCampaign.prologue_flown(db, pilot, "epic_fury")
	var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, "epic_fury"))
	for t in war.targets:
		for k in ["tor_", "s300_", "zsu_", "radar_"]:
			if String(t).begins_with(k):
				war.targets[t].left = 0
	IafCampaign.set_state(db, pilot, "epic_fury", JSON.stringify(war))
	var terrain: String = s.converted("terrain/israel").get_base_dir()
	IafCampaign.day(db, pilot, "epic_fury", "f16i", terrain)
	IafCampaign.mission(db, pilot, "epic_fury", s.disk_path("res://data"), terrain, s.campaign_dir())
	load(FLY).prepare(s.CAMPAIGN_MENU_ID)
	s.rain = "off"  # dry: a cloudy day's deck would hide the ground from the strike's height
	tv = await start_mission(s.CAMPAIGN_MENU_ID)
	s.invulnerable = true
	var rg: Node = tv.find_child("Range", true, false)
	await frames(20)
	var placed: Array = rg.placed.get("targets", [])
	check(not placed.is_empty(), "day 1's launchers placed")
	if placed.is_empty():
		return
	var w: Vector3 = placed[0].world
	var sp: Vector3 = tv.world_to_scene(Vector3(w.x, w.y - 6000.0, w.z + 3000.0))
	tv.rig.position = sp
	tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	await ground_streamed(tv, 30000, 30)
	await fly(tv, 6.0)  # the range stands its units on the finer ground every 5 s
	await ground_streamed(tv, 30000, 20)
	w = placed[0].world
	var first := tv.get_child_count()  # the three models put next: the bench hides them
	var rad := _put("matla_ul_fajr", w + Vector3(-500, 300, 0), 120.0)
	var hq := _put("thar_allah_hq", w + Vector3(700, 600, 0), 20.0)
	var pl := _put("qods_plant", w + Vector3(-900, -700, 0), 20.0)
	# Day 1's take-off is at night: the pictures at 11:00 (the mission's clock, as _promo_movie.gd's _hour).
	tv.runtime.misc["0x460"] = 11.0 * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	await frames(10)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	await _strike(w, 200.0, "iran_tel")
	_look(w, 200.0, 120.0, 45.0, 2.0)
	await _shot("near_iran_tel")
	await _strike(rad, 200.0, "iran_radar")
	await _strike(hq, 200.0, "iran_hq", 8.0)
	await _strike(pl, 200.0, "iran_plant", 14.0)
	if OS.get_environment("SHOT_BENCH") == "1":
		var nodes: Array = placed.map(func(e): return e.node)
		nodes.append_array(tv.get_children().slice(first, first + 3))
		_look(w, 200.0, 2500.0, 1200.0, 0.0)
		var on := await _measure()
		for n in nodes:
			n.visible = false
		var off := await _measure()
		print(
			(
				"BENCH targets (%d models): frame %.2f -> %.2f ms, GPU %.2f -> %.2f ms, draw calls %d -> %d"
				% [nodes.size(), off[0], on[0], off[1], on[1], off[2], on[2]]
			)
		)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)


## [frame ms, GPU ms, draw calls] averaged over 300 frames after 60 to settle.
func _measure() -> Array:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await frames(60)
	var sum := [0.0, 0.0, 0.0]
	for i in 300:
		var t := Time.get_ticks_usec()
		await process_frame
		sum[0] += (Time.get_ticks_usec() - t) / 1000.0
		sum[1] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sum[2] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	return sum.map(func(x): return x / 300.0)
