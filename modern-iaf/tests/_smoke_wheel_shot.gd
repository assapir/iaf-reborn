# Dev helper (not run by tools/test.sh): the F-16s' and the F-35I's cockpit in smoke and a wheel on fire after a
# take-off aborted at 180 kt (modern-iaf/docs/flight-model.md §9.29, §9.20) in a real render.
# SHOT_OUT/<jet>_<picture>.png:
#   smoke_0 / _12 / _25     the seat's view at the start, 12 s and 25 s on; smoke_vented: after the steps
#   wheel_fire              from low ahead of the wheels: a wheel burns; wheel_seat: the pilot's view, the ground crew's
#                           line
# SHOT_JET f16i | f16d | f35i and SHOT_ONLY smoke | wheel pick.
#   (run as _jets_cabin_shot.gd)
extends "res://tests/_jets_cabin_shot.gd"

var _cam: Camera3D
var _eye := Vector3(-3.5, -0.4, -6.5)  # the wheels' camera: right, up, back of the main wheels, m


func run() -> void:
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.show_info = false
	s.language = "en"
	for id: String in HOMES:
		if OS.get_environment("SHOT_JET") not in ["", id]:
			continue
		jet = id
		s.sim_jet = id
		if OS.get_environment("SHOT_ONLY") != "wheel":
			await _smoke()
		if OS.get_environment("SHOT_ONLY") != "smoke":
			await _wheel_fire()


func _seat(name: String) -> void:
	await frames(3)
	await save_shot(_dir.path_join("%s_%s.png" % [jet, name]))


func _smoke() -> void:
	settings().invulnerable = true
	await _fly_at(600, "air")
	await ground_streamed(tv, 30000, 10)
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(83.3) / 2.0)
	tv.views.snap = Vector2(0.0, deg_to_rad(-9.0))
	check(tv.addon.start_failure("smoke_oil") == "", "%s: the smoke starts" % jet)
	await _seat("smoke_0")
	await fly(tv, 12.0)
	await _seat("smoke_12")
	await fly(tv, 13.0)
	await _seat("smoke_25")
	var f16 := jet != "f35i"
	tv.flight.set_switch("air_source" if f16 else "cabin_press", 3 if f16 else 0)
	await fly(tv, 25.0)
	check(tv.g_effects.smoke < 0.05, "%s: vented" % jet)
	await _seat("smoke_vented")
	tv.queue_free()
	await frames(5)


func _wheel_fire() -> void:
	settings().invulnerable = false
	await _fly_at(600, "runway")
	await ground_streamed(tv, 30000, 10)
	tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
	tv.brakes = false
	tv.throttle = 1.0
	for k in 600:
		await fly(tv, 0.1)
		if float(tv.flight.state().speed_kt) > 180.0:
			break
	tv.throttle = 0.0
	tv.brakes = true
	tv.addon.ui.visible = true
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_wheels_view)
	for k in 900:
		await fly(tv, 0.1)
		if tv.addon._hot >= 1 and float(tv.flight.state().speed_kt) < 1.0:
			break
	for k in 300:
		await fly(tv, 0.1)
		if tv.addon._hot == 2:
			break
	check(tv.addon._hot == 2, "%s: a wheel burns (%s)" % [jet, tv.flight.state().brake_energy])
	await fly(tv, 4.0)
	await _seat("wheel_fire")
	RenderingServer.frame_pre_draw.disconnect(_wheels_view)
	tv.in_cockpit = true
	await _seat("wheel_seat")
	tv.queue_free()
	await frames(5)


func _wheels_view() -> void:
	var w: PackedVector3Array = tv.flight.main_wheels()
	var at: Vector3 = (w[0] + w[1]) / 2.0 + Vector3.UP
	var b: Basis = tv.rig.global_transform.basis.orthonormalized()
	var eye: Vector3 = at + b * _eye
	_cam.global_transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	RenderingServer.camera_set_transform(_cam.get_camera_rid(), _cam.global_transform)
	_cam.set_perspective(45.0, 0.2, 60000.0)
