# Dev helper (not run by tools/test.sh): pictures of Scramble's places (docs/ai.md §23): for each, the jet put 12 km
# short of the fight's centre on the way from its base, 1,000 m over the ground, the view ahead from the cockpit
# (<place>_cockpit); then a still view from the air over the convoy's road, the sites beyond (<place>_air).
# SHOT_DIR names the folder; PLACES the places (comma-separated; all six if unset). A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_scramble_places_shot.gd
extends "res://../tests/godot/base.gd"

## Each place's base, its Scramble start, its jet.
const FROM := {
	"coast": ["Ramon", "ramon_free", "f16i"],
	"desert": ["Hatzerim", "hatzerim_free", "f15i"],
	"mountains": ["Nevatim", "nevatim_free", "f35i"],
	"steppe": ["TelNof", "tel_nof_free", "f15c"],
	"plain": ["David", "ramat_david_free", "f16d"],
	"lava": ["David", "ramat_david_free", "f16d"],
}

var tv: Node
var _cam: Camera3D
## The still view (world): the eye, the point it looks at, and the terrain's focus under it. Placed each frame: the
## scene's origin moves with the focus.
var _eye := Vector3.ZERO
var _to := Vector3.ZERO
var _spot: Node3D


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		var e3: Vector3 = tv.world_to_global(_eye)
		_spot.global_position = e3
		var xf := Transform3D(Basis.looking_at(tv.world_to_global(_to) - e3, Vector3.UP), e3)
		_cam.global_transform = xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), xf)
		_cam.set_perspective(55.0, 0.05, 60000.0)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(OS.get_environment("SHOT_DIR").path_join(name + ".png"))
	print("saved ", name)


func run() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	await require_data()
	var s := settings()
	s.show_info = false
	s.invulnerable = true
	var pc: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in pc:
		s.set(k, pc[k])
	var places := OS.get_environment("PLACES")
	for place in places.split(",") if places != "" else PackedStringArray(FROM.keys()):
		await _shoot(place)
	print("RESULT PASS")


func _shoot(place: String) -> void:
	var s := settings()
	var fly_gd: GDScript = load("res://flight/fly.gd")
	var from: Array = FROM[place]
	s.sim_jet = from[2]
	var id := sim_mission(from[1])
	# The first seed whose task is the convoy, with a network: every kind of ground unit.
	var seed := 0
	while true:
		var r: Dictionary = IafFreeCombat.roll(seed, 1)
		if r.task == "convoy" and r.sam_net:
			break
		seed += 1
	var fc := {"flight": 1, "area": place, "home": from[0], "seed": seed, "start": "air", "start_min": 600}
	fc.merge({"year": 2026, "start_day": 160})
	fly_gd.prepare_free(id, fc)
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	var node: Node = tv.addon.get_node("FreeCombat")
	while node.placed.is_empty():
		await process_frame
	var at: Vector3 = IafFreeCombat.place(place).at
	var home: Vector3 = fly_gd._lineup(fly_gd._ibx(), from[0])
	var u := Vector3(at.x - home.x, at.y - home.y, 0.0).normalized()
	var pos := at - u * 12000.0 + Vector3(0.0, 0.0, 1000.0)
	var p3: Vector3 = tv.world_to_scene(pos)
	tv.rig.position = p3
	var hdg := fposmod(rad_to_deg(atan2(u.x, u.y)), 360.0)
	var vel := Vector3(u.x, 0.0, -u.y) * 220.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, p3, Vector3(0, 0, hdg), vel, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.7
	tv._command([292, 0, 1])  # PITCH: ATT HOLD, then ALT HOLD
	tv._command([292, 0, 1])
	await ground_streamed(tv, 60000, 20)
	await fly(tv, 1.5)
	tv.addon.ui.visible = false
	await frames(5)
	await _save(place + "_cockpit")
	# From the air, over the convoy's road.
	var road: Vector3 = at
	for spawn in IafFreeCombat.plan(node.placed.setup, home, place):
		if spawn.kind == "convoy":
			road = spawn.from.lerp(spawn.to, 0.15)
			road.z = float(tv.mission_ground(road)) if tv.mission_ground(road) != null else at.z
	_eye = road - u * 900.0 + Vector3(u.y, -u.x, 0.0) * 400.0 + Vector3(0.0, 0.0, 350.0)
	_to = road.lerp(at, 0.12)
	print("%s: the road at %s, the centre %s" % [place, road, at])
	tv.in_cockpit = false
	_cam = tv.chase
	_spot = Node3D.new()
	tv.add_child(_spot)
	_spot.global_position = tv.world_to_global(_eye)
	tv.terrain.focus = _spot
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	await ground_streamed(tv, 60000, 30)
	await frames(20)
	await _save(place + "_air")
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	_cam = null
	tv.queue_free()
	await frames(3)
