# Dev helper (not run by tools/test.sh): pictures of the range's hulks, its bombing circle and strafe row, the towed
# moving target, a convoy's wheels and the campaign's five buildings where they stand in Iran (docs/ai.md §19
# has the convoy; data-formats.md §4, §5.2 the range; campaign-plan.md §16.10 the buildings), each close, from the air
# and as a targeting pod sees it. SHOT_SET names what: range, tow, convoy, campaign (one a run, each its own flight).
# SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_SET=range SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_targets_look_shot.gd
extends "res://tests/_target_models_shot.gd"

const CONVOYS := "res://shared/ai/convoys.gd"
## The campaign's targets (epic_fury.json) in the mission frame: [id, unit record before the split, place].
const BUILDINGS := [
	["irgc_hq", "target_building", Vector3(2174238, 4112015, 0)],
	["af_command", "target_building", Vector3(2171654, 4105669, 0)],
	["drone_plant_tehran", "target_plant", Vector3(2180268, 4120207, 0)],
	["missile_plant_khojir", "target_plant", Vector3(2204580, 4112649, 0)],
	["missile_plant_isfahan", "target_plant", Vector3(2257954, 3775748, 0)],
]


func run() -> void:
	gltf = load("res://shared/util/gltf.gd")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	await require_data()
	var s := settings()
	s.show_info = false
	s.rain = "off"
	var what := OS.get_environment("SHOT_SET")
	var id := sim_mission("f16i_ground_attack_guided" if what == "range" else "ramon_range")
	load(FLY).prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	s.invulnerable = true
	tv.addon.rules = {}
	tv.addon.ui.visible = false
	tv.in_cockpit = false
	# The look, not the hour: the pictures at 10:00.
	tv.runtime.misc["0x460"] = 10.0 * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	await call("_" + what + "_set")
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)


## The jet put 4 km south of `at`, 3,000 m up, the ground there streamed; then the free camera.
func _go(at: Vector3) -> void:
	tv.frozen = false
	var sp: Vector3 = tv.world_to_scene(Vector3(at.x, at.y - 4000.0, 3500.0))
	tv.rig.position = sp
	tv.flight.start(settings().own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	await ground_streamed(tv, 60000, 30)
	await fly(tv, 6.0)  # the units stand again on the finer ground every 5 s
	await ground_streamed(tv, 60000, 20)
	if _cam == null:
		_cam = tv.chase
		RenderingServer.frame_pre_draw.connect(_pre_draw)


func _target(name: String) -> Dictionary:
	for e in tv.runtime.entities.values():
		if String(e.get("name", "")) == name:
			return e
	return {}


## `w` close (`near` m), from the air (`air` m back) and through the pod (`pod` degrees from 5 km).
func _views(name: String, w: Vector3, brg: float, near: float, air: float, pod: float) -> void:
	_fov = 45.0
	_look(w, brg, near, near * 0.35, 1.5)
	await _shot(name + "_close")
	_look(w, brg, air, air * 0.5, 0.0)
	await _shot(name + "_air")
	_fov = pod
	_look(w, brg, 5000.0, 2200.0, 1.0)
	await _shot(name + "_pod")
	_fov = 45.0


func _range_set() -> void:
	var rg: Node = tv.addon.get_node("Range")
	while rg.placed.is_empty():
		await process_frame
	var bull: Vector3 = rg.placed.targets[0].world
	await _go(bull)
	tv.frozen = true
	await _views("hulk_f16", _target("Target 2").world, 200.0, 16.0, 120.0, 0.4)
	await _views("hulk_mig29", _target("Target 1").world, 200.0, 18.0, 120.0, 0.4)
	await _views("bull", bull, 180.0, 60.0, 450.0, 3.0)
	await _views("strafe", (rg.placed.targets[2].world + rg.placed.targets[3].world) / 2.0, 90.0, 60.0, 250.0, 1.6)


func _tow_set() -> void:
	var t: Dictionary = _target("Target 5")
	await _go(t.world)
	tv.frozen = true
	var brg := float(t.heading) - 65.0
	await _views("tow", t.world, brg, 30.0, 200.0, 1.0)
	# The whole tow from its side: the target, the cable and the tractor 55 m ahead.
	var truck: Vector3 = tv.scene_to_world(tv.addon.get_node("RangeMarks").tows[0].truck.position)
	_fov = 45.0
	_look((t.world + truck) / 2.0, brg - 25.0, 62.0, 8.0, 1.0)
	await _shot("tow_train")


func _convoy_set() -> void:
	var j: Vector3 = tv.player_world()
	var ends := [Vector3(j.x, j.y + 20000, 0), Vector3(j.x, j.y + 30000, 0)]
	var ground_roads: GDScript = load("res://shared/terrain/ground_roads.gd")
	if ground_roads.available() and IafRoads.open(ground_roads.dir()):
		for i in 2:
			var n: Dictionary = IafRoads.nearest(Vector2(ends[i].x, ends[i].y), 4)
			if not n.is_empty():
				ends[i] = Vector3(n.point.x, n.point.y, 0)
	var cv: Dictionary = load(CONVOYS).of(tv).spawn(["target_t72", "target_ural"], ends[0], ends[1])
	await _go(ends[0])
	for i in 2:
		var e: Dictionary = cv.ents[i]
		var name: String = ["t72", "ural"][i]
		for k in 3:  # three moments 0.1 s apart: the wheels between them
			tv.frozen = true
			_look(e.world, float(e.heading) + 100.0, 9.0, 1.6, 1.0)
			await frames(20)
			await _save("convoy_%s_%d" % [name, k])
			tv.frozen = false
			await fly(tv, 0.1)
	tv.frozen = true
	await _views("convoy", cv.ents[0].world, float(cv.ents[0].heading) + 60.0, 25.0, 150.0, 0.5)


func _campaign_set() -> void:
	var recs: Dictionary = {}
	for g in settings().load_json("res://data/campaigns/epic_fury.json").groups:
		for t in g.targets:
			recs[t.id] = t.unit
	var ents := []
	load("res://flight/range.gd").clear_ground(
		BUILDINGS.map(func(x): return {"unit": recs[x[0]], "at": [x[2].x, x[2].y], "heading": 0})
	)
	for b in BUILDINGS:
		await _go(b[2])
		var w := Vector3(b[2].x, b[2].y, _ground(b[2]))
		ents.append(load(CONVOYS).vehicle(tv, recs[b[0]], "look:%s" % b[0], -20000 - ents.size(), w, 0.0, 1))
		await _go(b[2])
		tv.frozen = true
		_fov = 45.0
		_look(w, 200.0, 4.0, 420.0, 0.0)
		await _shot(b[0] + "_above")
		_look(w, 200.0, 260.0, 130.0, 5.0)
		await _shot(b[0] + "_near")
		_fov = 3.5
		_look(w, 200.0, 8000.0, 3500.0, 0.0)
		await _shot(b[0] + "_pod")
