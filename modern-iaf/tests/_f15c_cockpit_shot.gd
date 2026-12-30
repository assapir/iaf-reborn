# Dev helper (not run by tools/test.sh): the F-15C Baz's 3D cockpit (modern-iaf/docs/research/f15baz.md §3.3) in a
# real render: SHOT_OUT/f15c_<view>[_night].png, with the same switches as _f15i_cockpit_shot.gd (SHOT_ONLY, --hour 22,
# SHOT_FIRE_TEST, SHOT_HIDE ...).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1920 --path modern-iaf -s ../modern-iaf/tests/_f15c_cockpit_shot.gd [-- --hour 22]
extends "res://tests/_f15i_cockpit_shot.gd"


func run() -> void:
	tag = "f15c"
	views = [
		["ahead", 0.0, -12.0, 80.0],
		["left", -50.0, -36.0, 80.0],
		["right", 50.0, -36.0, 80.0],
		["up", 0.0, 12.0, 80.0],
		["hud", 0.0, -4.0, 0.0],  # the game's own lens: the HUD draws in no other
		["hsi", 0.0, -30.0, 18.0],
		["displays", 0.0, -14.0, 50.0],
		["low", 0.0, -36.0, 60.0],
		["vsd", -13.0, -10.0, 22.0],
		["rwr", 14.0, -10.0, 22.0],
		["mpcd", -18.5, -24.0, 22.0],
		["ufcd", 0.0, -14.0, 24.0],
		["fuel", 18.0, -20.0, 25.0],
		["gear", -30.0, -28.0, 30.0],
		["seat", -36.0, -56.0, 34.0],
		["standby", 0.0, -36.0, 20.0],
		["dials", 0.0, -26.0, 42.0],
		["side_l", -62.0, -6.0, 100.0],  # its own jet from the seat: the sill and the intake, then the wing
		["wing_l", -135.0, -14.0, 80.0],
		["wing_r", 135.0, -14.0, 80.0],
		["museum", 0.0, 6.5, 98.0, Vector3(0.0, -0.31, 0.03) * 0.5],  # the camera of USAF photo 150817-F-IO108-010
		["jan2024", 0.0, 0.0, 0.0],
	]
	unit = Baz.UNIT
	await super()


## Outside, left and aft and a little below, 12 m off: the camera of the January 2024 photo of jet 692, solved on 17 of
## its up-front display's keys and knobs (f15baz.md §3.3; 0.8 px rms of 1600): the place about the eye (m; x right,
## y up, z aft), yaw right, pitch up, roll (deg) and the view across the square picture (deg).
const JAN_2024 := [Vector3(-8.36, -2.39, 7.78), 45.1, 10.4, 0.0, 5.0]


func _shot(tv: Node, v: Array, dir: String, night: String) -> void:
	if v[0] != "jan2024":
		await super(tv, v, dir, night)
		return
	await fly(tv, 0.6)
	tv.set_process(false)  # (_apply_view and lean_clear hold the eye inside)
	tv.cockpit_3d.show_body(true)
	tv.own_bc.position = tv._bc_rest - JAN_2024[0] * 0.5 * tv.aircraft.scale
	var cam: Camera3D = tv.camera
	cam.set_perspective(JAN_2024[4], cam.near, cam.far)
	cam.basis = Basis.from_euler(Vector3(deg_to_rad(JAN_2024[2]), -deg_to_rad(JAN_2024[1]), deg_to_rad(JAN_2024[3])))
	for _i in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("%s_jan2024%s.png" % [tag, night]))
	print("SHOT jan2024")
	tv.set_process(true)
