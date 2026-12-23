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
		["displays", 0.0, -14.0, 50.0],
		["low", 0.0, -36.0, 60.0],
		["fuel", 18.0, -20.0, 25.0],
		["gear", -30.0, -28.0, 30.0],
		["side_l", -62.0, -6.0, 100.0],  # its own jet from the seat: the sill and the intake, then the wing
		["wing_l", -135.0, -14.0, 80.0],
		["wing_r", 135.0, -14.0, 80.0],
		["museum", 0.0, 6.5, 98.0, Vector3(0.0, -0.31, 0.03) * 0.5],  # the camera of USAF photo 150817-F-IO108-010
	]
	borrow_raam(settings())
	await super()


## The Ra'am flown with the Baz's cockpit model and exterior: the Baz is not a plane a player can pick until its
## displays and weapons are in (docs/research/f15baz.md §3.3),
## its cockpit is seen on the jet it shares its systems with.
static func borrow_raam(s: Node) -> void:
	var d: Dictionary = s.airframe_def("f15i").duplicate(true)
	d.cockpit_3d = "res://shared/extra/models/cockpit3d/f15c.glb"
	d.plane = "f15c"  # its own outside round the seat
	d.make_read_only()
	s._sim_airframes["f15i"] = d
