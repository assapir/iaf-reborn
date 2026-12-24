# Lesson 8.3 (Strike a SAM site, modern-iaf/docs/training.md §16.13) flown by a script for each jet, headless: the
# lesson's mission with its fixed load and Site 2 (the Tor-M1) up, the jet put level at steerpoint 1 (the run-in) at
# the route's height, heading for steerpoint 2 on the site; master mode A-G, the GBU-31 selected (PRE), MASTER ARM ARM;
# the bombs released the moment the GPS LAR says in range, then the turn away. Checks: the release outside the Tor's
# launch range, no missile launched at the jet, the site destroyed, and the lesson's items (`sam_site_destroyed`,
# `sam_hits`, `inside_sam_reach`) at least Average.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_strike_sam_flown.gd --log-file <temp> [-- --jet f16i]
extends "res://tests/test_course_lessons.gd"

## The Tor's launch range for a Medium crew (crates/iaf-ai/src/site.rs: 1.5 + 10.5 × 0.9 km).
const TOR_LAUNCH_M := 10950.0
const SPEED := 250.0


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-sam-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--jet") + 1] if args.has("--jet") else ""
	for unit in UNITS:
		if only == "" or unit == only:
			if unit == "f15c":
				Baz.register(settings())
			await _strike(unit)
	Engine.time_scale = 1.0


## Level at `at` (world, m), heading for `to` (or away from it), at SPEED.
func _put(tv: Node, at: Vector3, to: Vector3, away := false) -> void:
	var d := Vector2(to.x - at.x, to.y - at.y).normalized() * (-1.0 if away else 1.0)
	var hdg := rad_to_deg(atan2(d.x, d.y))
	var cfg := settings()
	var flags := {
		"airborne": true,
		"engine_on": true,
		"real_data": tv.real_data,
		"f16_variant": cfg.f16_variant,
		"f15_variant": cfg.f15_variant,
		"sixdof_data": cfg.sixdof_data()
	}
	tv.rig.position = tv.world_to_scene(at)
	var v := Vector3(d.x, 0.0, -d.y) * SPEED  # the scene's frame: X east, Z south
	tv.flight.start(cfg.own_dir(), tv.player.fm_section, tv.rig.position, Vector3(0, 0, hdg), v, flags)
	tv.gear_down = false


func _tap(tv: Node, k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		tv._unhandled_input(e)


func _strike(unit: String) -> void:
	var what := "%s strike_sam flown" % unit
	var tv := await _start("%s_threats_strike_sam" % unit, true)
	Engine.time_scale = 4.0
	var addon: Node = tv.addon
	addon.answers = ["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY", "ACFT_CLEAR_TO_TAKEOFF"]
	var rg: Node = addon.get_node_or_null("Range")
	check(rg != null, "%s: the range in the flight" % what)
	if rg == null:
		return
	var w = tv.weapons
	var route: Array = w._route()
	check(route.size() == 2, "%s: the run-in and the site's steerpoint" % what)
	if route.size() != 2:
		return
	var wp: Vector2 = route[0].world
	var run_in := Vector3(wp.x, wp.y, float(route[0].alt))
	var wp2: Vector2 = route[1].world
	# Held at the run-in (put back each second) until the site stands on its loaded ground.
	var t_wait: float = tv._sim_time
	# At least 3 s: the flight's first frames still move the jet from its parking spot.
	while (rg.placed.get("sites", []).is_empty() or tv._sim_time - t_wait < 3.0) and tv._sim_time - t_wait < 60.0:
		_put(tv, run_in, Vector3(wp2.x, wp2.y, 0.0))
		await fly(tv, 1.0)
	check(not rg.placed.get("sites", []).is_empty(), "%s: Site 2 up" % what)
	if rg.placed.get("sites", []).is_empty():
		return
	var site: Dictionary = rg.placed.sites[0]
	var me: Vector3 = tv.player_world()
	print(
		(
			"%s: Site 2 placed %.1f km from the jet"
			% [unit, Vector2(me.x - site.ents[0].world.x, me.y - site.ents[0].world.y).length() / 1000.0]
		)
	)
	var at: Vector3 = site.ents[0].world
	print(
		(
			"%s: run-in %.0f m, %.1f km from the site; the site's ground %.0f m"
			% [unit, run_in.z, Vector2(run_in.x - at.x, run_in.y - at.y).length() / 1000.0, at.z]
		)
	)
	w.select_ag()
	for i in 12:
		if String(w.stores.current_name()).to_lower().contains("gbu-31"):
			break
		_tap(tv, KEY_BRACKETLEFT)
		await frames(2)
	check(String(w.stores.current_name()).to_lower().contains("gbu-31"), "%s: the GBU-31 selected" % what)
	w.master_arm = true
	var launched := false
	var released := -1.0
	var t0: float = tv._sim_time
	# The run-in, held level: put again each second where the jet is, at the run-in's height.
	while tv._sim_time - t0 < 150.0 and released < 0.0:
		await fly(tv, 1.0)
		launched = launched or not site.flying.is_empty()
		var p: Vector3 = tv.player_world()
		_put(tv, Vector3(p.x, p.y, run_in.z), at)
		await frames(2)
		var g: Dictionary = w.ag.get("gps", {})
		if g.get("in_range", false):
			released = Vector2(p.x - at.x, p.y - at.y).length()
			for n in 2:
				w.fire_selected()
				await fly(tv, 0.5)
				w.release_selected()
				await fly(tv, 0.5)
	check(released > 0.0, "%s: IN RNG on the run-in" % what)
	print("%s: released %.1f km from the site" % [unit, released / 1000.0])
	check(released > TOR_LAUNCH_M, "%s: the release outside the Tor's launch range" % what)
	# The turn away, then the bombs' fall.
	var p2: Vector3 = tv.player_world()
	_put(tv, Vector3(p2.x, p2.y, run_in.z), at, true)
	var gone := func(): return site.ents.any(func(e): return int(e.state) >= 3)
	await _until(tv, func(): return gone.call() or not site.flying.is_empty(), 90.0)
	launched = launched or not site.flying.is_empty()
	check(gone.call(), "%s: the site destroyed" % what)
	check(not launched, "%s: no missile launched at the jet" % what)
	await fly(tv, 2.0)
	var d: Dictionary = addon.score()
	var graded: Dictionary = {}
	for x in d.get("graded", []):
		graded[String(x.id)] = x
	for id in ["sam_site_destroyed", "sam_hits", "inside_sam_reach"]:
		var x: Dictionary = graded.get(id, {})
		check(String(x.get("grade", "")) in GOOD, "%s: %s %s (%s)" % [what, id, x.get("grade"), x.get("flown")])
	addon.result = {"pass": true}  # not flown on: no sortie logged at the exit
	Engine.time_scale = 1.0
