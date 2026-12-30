# Dev helper (not run by tools/test.sh): the F-15I's central computer failure and its refuelling lights in a real
# render, its Scramble in the air. SHOT_OUT/<name>.png:
#   seat_normal / seat_backup           the front from the seat, before and after the central computer fails
#   hud_normal / hud_backup             the cockpit's own view, with the HUD
#   lmpd / mpcd / rmpd _normal, _backup each display's own picture (the MPCD's is the backup ADI)
#   slipway_boom_off / _on              22:00, from the boom's place behind and above, the lights hidden and shown
#   slipway_side_off / _on              the same from beside the left intake
#   slipway_far_on                      the whole jet from outside
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_failures_shot.gd
extends "res://../tests/godot/base.gd"

## The outside views: the camera's place (right, up, back m) from the receptacle, its vertical field of view (deg).
const VIEWS := {"boom": [Vector3(1.0, 4.0, 5.0), 40.0], "side": [Vector3(-4.0, 1.6, 0.6), 40.0]}
const FAR := [Vector3(-13.0, 6.0, 10.0), 45.0]

var tv: Node
var _dir := ""
var _cam: Camera3D
var _view: Array = []


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.sim_jet = "f15i"
	s.language = "en"
	s.show_info = false
	s.invulnerable = true
	s.mpd_frame = true
	await _start(600)
	await _displays("normal")
	tv.addon.start_failure("central_computer")
	await fly(tv, 2.0)
	check(tv.cockpit.cc_failed, "the central computer failed")
	await _displays("backup")
	tv.queue_free()
	await frames(5)
	await _start(1320)
	await _slipway()
	s.mpd_frame = false


func _start(start_min: int) -> void:
	var s := settings()
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": start_min, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.ui.visible = false
	await fly(tv, 3.0)
	await ground_streamed(tv, 30000, 10)


func _displays(when: String) -> void:
	var c: Control = tv.cockpit
	var focal: float = c.focal_3d
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(83.3) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(-1.98), deg_to_rad(-4.41))
	await fly(tv, 0.6)
	await save_shot(_dir.path_join("seat_%s.png" % when))
	c.focal_3d = focal
	tv.views.snap = null  # the cockpit's own view, with the HUD
	await fly(tv, 0.6)
	await save_shot(_dir.path_join("hud_%s.png" % when))
	for u in 3:
		var img: Image = c.mfds[u].get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("%s_%s.png" % [["lmpd", "rmpd", "mpcd"][u], when]))


func _pre_draw() -> void:
	if _view.is_empty():
		return
	var rc: Vector3 = tv.receptacle()  # forward, right, up
	var at: Vector3 = tv.rig.global_transform * Vector3(rc.y, rc.z, -rc.x)
	var b: Basis = tv.rig.global_transform.basis.orthonormalized()
	var eye: Vector3 = at + b * _view[0]
	_cam.global_transform = Transform3D(Basis.looking_at(at - eye, b.y), eye)
	RenderingServer.camera_set_transform(_cam.get_camera_rid(), _cam.global_transform)
	_cam.set_perspective(float(_view[1]), 0.2, 60000.0)


func _slipway() -> void:
	tv._command([296, 1, 0])  # the slipway door open
	await fly(tv, 2.0)
	var lights: Node3D = tv.find_child("ArDoor", true, false).get_node("Lights")
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	for name in VIEWS:
		_view = VIEWS[name]
		for on in [false, true]:
			lights.visible = on
			await frames(20)
			await save_shot(_dir.path_join("slipway_%s_%s.png" % [name, "on" if on else "off"]))
	_view = FAR
	await frames(20)
	await save_shot(_dir.path_join("slipway_far_on.png"))
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
