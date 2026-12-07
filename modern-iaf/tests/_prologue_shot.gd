# Dev helper (not run by tools/test.sh): real-render pictures of the prologue (The Great Drone Night, docs/ai.md §28)
# as the Campaign card's Start flies it: the scramble (Kidon 1 on Nevatim's runway at 00:00, the cockpit and outside),
# the patrol (on the station east of the Dead Sea at 18,000 ft), a wave intercepted (two Shahed-238s from the border to
# Nevatim, Iron Dome's Tamirs at them, the jet 8 km off: a picture each second while an interceptor flies, from the
# weapon view on it), then the flow's end and the debrief in English and Hebrew. SHOT_DIR names the folder;
# SHOT_SET=key=value,... sets settings first. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_prologue_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node
var raid: Node
var _dir := ""


func run() -> void:
	_dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(_dir)
	await require_data()
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	s.show_info = false
	s.invulnerable = true
	# SHOT_SET=key=value,... sets settings first (all settings on, as _night_sky_shot.gd).
	for kv in OS.get_environment("SHOT_SET").split(",", false):
		var p := kv.split("=")
		if p.size() != 2:
			continue
		var cur = s.get(p[0])
		s.set(p[0], (p[1] == "true") if cur is bool else type_convert(p[1], typeof(cur)))
	var id := sim_mission("great_drone_night")
	check(load("res://flight/fly.gd").prepare(id), "the prologue prepared")
	var m: Dictionary = s.mission_files_override[0].data
	var full: Dictionary = m.sim.raid
	var home := Vector3(full.home[0], full.home[1], 0)
	# The night's waves after a wave of two Shahed-238s from 6 km east of Nevatim at 60 s (the interception picture).
	var short := full.duplicate(true)
	short.waves = (
		[
			{
				"id": "shot",
				"at_s": 60,
				"unit": "SHAHED-238",
				"count": 2,
				"interval_s": 4,
				"route": [[home.x + 9000.0, home.y + 1000.0, 0], [home.x, home.y, 0]],
				"call": ["AWX_LOW_FAST", "AWX_JET_DRONES"],
				"target": "nevatim",
				"layer": "iron_dome",
			}
		]
		+ full.waves
	)
	m.sim.raid = short
	s.mission_files_override = [{"name": s.mission_files_override[0].name, "data": m}]
	tv = await start_mission(id)
	# The flight recorded (a test writes none of the player's): the debrief's map and flight panels.
	tv.blackbox_path = OS.get_temp_dir().path_join("prologue_shot_%d.jsonl" % OS.get_process_id())
	raid = tv.addon.get_node_or_null("Raid")
	await ground_streamed(tv, 30000, 10)
	await fly(tv, 2.0)
	await _shot("scramble_cockpit")
	tv.in_cockpit = false
	await _shot("scramble_outside")
	tv.in_cockpit = true
	# The patrol: on the station, 18,000 ft, heading east.
	var w = tv.weapons
	_put(Vector3(full.station[0], full.station[1], 5500.0), 90.0, 200.0)
	await ground_streamed(tv, 30000, 10)
	await fly(tv, 3.0)
	await _shot("patrol_cockpit")
	tv.in_cockpit = false
	await _shot("patrol_outside")
	# The interception: the jet 8 km north of the drones' line, 1.5 km up, looking south.
	_put(home + Vector3(5000.0, 8000.0, 1500.0), 180.0, 150.0)
	tv.in_cockpit = true
	await ground_streamed(tv, 30000, 10)
	var n := 0
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 150.0 and n < 8:
		await fly(tv, 1.0)
		var up: Array = w.missiles.filter(
			func(mi): return is_instance_valid(mi) and mi.get_meta("owner", {}).get("vertical", false)
		)
		if not up.is_empty():
			# The weapon view (F11's fly-by) on the newest interceptor flying.
			var node = up[-1].get_meta("node") if up[-1].has_meta("node") else null
			if node is Node3D and tv.views.target != node:
				tv.views.set_orbit(node, [300.0, 700.0, 300.0, 0.1745329, 0.0, 0.1745329], 6.0, tv.Views.FLYBY, false)
			n += 1
			await _shot("intercept_%d" % n)
	check(n > 0, "an interception seen (%d pictures)" % n)
	# The end and the debrief.
	raid.flow.end_now()
	raid.finish()
	var fe: Node = null
	for k in 600:
		await process_frame
		fe = current_scene
		if fe != null and fe.get("page") == "debrief":
			break
	check(fe != null and fe.get("page") == "debrief", "the debrief")
	for lang in ["en", "he"]:
		s.language = lang
		fe.show_page("debrief")
		await _shot("debrief_" + lang)
	DirAccess.remove_absolute(tv.blackbox_path)
	print("RESULT PASS" if failures == 0 else "RESULT FAIL")


## The jet at `at` (world), flying `heading` at `speed` m/s.
func _put(at: Vector3, heading: float, speed: float) -> void:
	var s := settings()
	var h := deg_to_rad(heading)
	tv.rig.position = tv.world_to_scene(at)
	var v: Vector3 = tv.weapons.Terrain.dir_to_scene(Vector3(sin(h), cos(h), 0)) * speed
	tv.flight.start(s.own_dir(), tv.player.fm_section, tv.rig.position, Vector3(0, 0, heading), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8


func _shot(name: String) -> void:
	await frames(30)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(_dir.path_join(name + ".png"))
	print("saved " + name)
