# Dev helper (not run by tools/test.sh): the F-16s' and the F-35I's canopy fog, canopy jettison, DEFOG lever,
# T-handle and formation strips (modern-iaf/docs/cockpit.md §5.14) in a real render, each picture without and with
# (_before, _after) from one camera: SHOT_OUT/<jet>_<name>_<before|after>_<day|night>.png. SHOT_JET f16i | f16d | f35i
# and SHOT_WHEN pick.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1600x1000 --path modern-iaf -s ../modern-iaf/tests/_jets_cabin_shot.gd
extends "res://tests/_f15i_cabin_shot.gd"

const HOMES := {"f16i": ["Ramon", "ramon"], "f16d": ["David", "ramat_david"], "f35i": ["Nevatim", "nevatim"]}
const NEW := ["DEFOG", "CANOPY_JETT", "SIDE_PLATES"]  # the F-16 cockpit's parts
const FRONT := [0.0, 6.0, 80.0]
const SILL := [-75.0, -12.0, 90.0]
const SIDE := [-105.0, -38.0, 45.0]
## The camera of the F-35A's night photo the strips are measured on (docs/f35i.md §5.1).
const LAKENHEATH := [37.0, -7.5, 0.5]

var jet := ""


func run() -> void:
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.show_info = false
	s.invulnerable = true
	for id: String in HOMES:
		if OS.get_environment("SHOT_JET") not in ["", id]:
			continue
		jet = id
		s.sim_jet = id
		for hour in [600, 1320]:
			_when = "day" if hour == 600 else "night"
			if OS.get_environment("SHOT_WHEN") in ["", _when]:
				await _flight(hour)


func _fly_at(start_min: int, at: String) -> void:
	var s := settings()
	var home: Array = HOMES[jet]
	var id := sim_mission(home[1] + "_free")
	var fc := {"flight": 1, "area": "Hatzerim", "home": home[0], "seed": 7, "start_min": start_min, "start": at}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	await fly(tv, 3.0)
	c3d = tv.cockpit_3d
	c = tv.cockpit


func _show(names: Array, on: bool) -> void:
	for n: String in names:
		var node := c3d.find_child(n, true, false) as Node3D
		if node != null:
			node.visible = on


func _pair(v: Array, name: String, before: Callable, after: Callable) -> void:
	before.call()
	await _shoot(v, "%s_%s_before" % [jet, name])
	after.call()
	await _shoot(v, "%s_%s_after" % [jet, name])


func _flight(start_min: int) -> void:
	await _fly_at(start_min, "air")
	await _pair(FRONT, "fog", func(): c3d.fog_shown = -1.0, func(): c3d.fog_shown = float(_env("SHOT_FOG", "0.8")))
	c3d.fog_shown = -1.0
	if jet == "f35i":
		c3d.lights_master()
		await fly(tv, 1.0)
		var form := tv.aircraft.root_frame.get_node_or_null("Panel_formation") as Node3D
		for name: String in ["photo", "side_close", "lakenheath"]:
			for on in [false, true]:
				form.transparency = 0.0 if on else 1.0
				await _orbit(OUT.get(name, LAKENHEATH), "%s_strips_%s_%s" % [jet, name, "after" if on else "before"])
		return
	c3d.body_off = true  # the arm lies before the panel
	await _pair(SIDE, "side_panel", _show.bind(NEW, false), _show.bind(NEW, true))
	c3d.body_off = false
	await _shoot(SILL, jet + "_canopy_before")
	await _orbit([-60.0, 14.0, 0.45], jet + "_canopy_outside_before")
	tv.views.set_cockpit(tv.views.COCKPIT)
	c3d.switches["f16/canopy/jettison"] = 1.0
	tv.flight.set_switch("canopy_jett", 1)
	await fly(tv, 4.0)
	await _shoot(SILL, jet + "_canopy_after")
	await _shoot(FRONT, jet + "_canopy_front_after")
	await _orbit([-60.0, 14.0, 0.45], jet + "_canopy_outside_after")


func _env(key: String, other: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else other


func _orbit(v: Array, name: String) -> void:
	tv.views.snap = null
	tv.views.lean_to = null
	tv.views.set_orbit(tv.rig, tv.CHASE_OFFS, 1.0, tv.views.CHASE, false)
	tv.views.orbit_heading = deg_to_rad(v[0]) - PI
	tv.views.orbit_pitch = -deg_to_rad(v[1])
	tv.views.dist = tv.views.dmin * v[2] * 1.8
	await fly(tv, 0.8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [name, _when]))
	print("SHOT ", name, " ", _when)
