# Dev helper (not run by tools/test.sh): pictures of Modern IAF's MiG-29A (docs/ai.md §18), or the enemy jet SHOT_UNIT
# (yak130), in flight over the Sufa's range, from a free camera beside it, under its wing and ahead of it; then each of
# its missile types launched, from beside the missile. The dev hook ai_flights.gd `spawn` puts it in the air ahead of
# the player on a straight route. SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_mig29_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node
var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _follow := {}
## The camera off what it follows: right, forward, up (m); its lens (deg).
var _off := Vector3(22.0, -12.0, 6.0)
var _fov := 40.0
var _missile: RefCounted


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		var at: Vector3 = _missile.position(tv.weapons.now) if _missile != null else tv.runtime._world_of(_follow)
		var h := deg_to_rad(float(_follow.heading))
		var fwd := Vector3(sin(h), cos(h), 0)
		var right := Vector3(cos(h), -sin(h), 0)
		var e3: Vector3 = tv.world_to_scene(at + right * _off.x + fwd * _off.y + Vector3(0, 0, _off.z))
		_xf = Transform3D(Basis.looking_at(tv.world_to_scene(at) - e3, Vector3.UP), e3)
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.05, 30000.0)


func run() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	var unit := OS.get_environment("SHOT_UNIT") if OS.has_environment("SHOT_UNIT") else "mig29a"
	await require_data()
	var s := settings()
	s.show_info = false
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-mig29-shot", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	s.invulnerable = true
	tv.addon.ui.visible = false
	var j: Vector3 = tv.player_world()
	var g = tv.mission_ground(j)
	var at := Vector3(j.x, j.y + 3000.0, float(g if g != null else 0.0) + 1500.0)
	var route := [[at.x, at.y + 60000.0, at.z, 3]]
	var ent: Dictionary = tv.ai.spawn(unit, at, 0.0, route)
	if ent.is_empty():
		print("RESULT FAIL: no jet spawned")
		return
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 5.0)
	tv.in_cockpit = false
	_follow = ent
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	for v in [
		["in_flight", Vector3(22.0, -12.0, 6.0), 40.0],
		["under_wing", Vector3(9.0, 7.0, -3.5), 40.0],
		["ahead", Vector3(2.0, 18.0, -1.0), 40.0],
		["side", Vector3(24.0, 0.0, -1.0), 40.0],
	]:
		_off = v[1]
		_fov = v[2]
		await _save(unit + "_" + v[0])
	# Each missile type off its rail, 0.6 s into its flight.
	var u = tv.ai.combat.units.get(ent.key)
	var shot := {}
	for st in u.stations if u != null else []:
		var w: Dictionary = st.w
		if w.is_empty() or not int(w.get("type", 0)) in [570, 580, 600, 610] or shot.has(w.name):
			continue
		shot[w.name] = true
		var h := deg_to_rad(float(ent.heading))
		var fwd := Vector3(sin(h), cos(h), 0.0)
		var from := {"fwd": fwd, "right": Vector3(cos(h), -sin(h), 0.0), "up": Vector3(0, 0, 1), "vel": ent.vel}
		var below: Vector3 = tv.runtime._world_of(ent) - Vector3(0, 0, 8)
		_missile = tv.weapons.launch_homing(w, below, from, "", 1.0, ent, below + fwd * 20000.0)
		_off = Vector3(4.0, 1.5, 1.0)  # beside it, ahead of its middle
		await fly(tv, 0.6)
		await _save("%s_%s_launched" % [unit, w.name], 2)
		_missile = null
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)


func _save(name: String, wait := 40) -> void:
	await frames(wait)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(OS.get_environment("SHOT_DIR").path_join(name + ".png"))
	print("saved ", name)
