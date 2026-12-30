# Israel's batteries against the prologue's threats (docs/ai.md §27; shared/ai/air_defence.gd spawn_battery,
# shared/ai/ballistic.gd and drones.gd over the Rust sites in crates/iaf-ai/src/site.rs), headless on the Sufa's
# weapons range: the four layers (Arrow 3, Arrow 2, David's Sling, Iron Dome) defend an area round a point near the
# jet. An Emad aimed into it is brought down by an interceptor launched straight up through combat.gd's release and
# flown on the physical missile (the existing damage path); a Shahed-136 aimed into it is brought down by Iron Dome;
# an Emad aimed 40 km outside it lands, never engaged; no interceptor flies at the jet.
# It prints every launch's time and target: two runs with --fixed-fps print the same (the sites' ticks run on a thread
# and are applied a frame later, campaign-plan.md §16.6).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_batteries.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Seconds before its landing each Emad shows (from the top of its arc it flies some minutes).
const LEFT := 200.0

var tv: Node
var w


func _until(f: Callable, s: float) -> bool:
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < s and not f.call():
		await fly(tv, 0.1)
	return f.call()


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_range")
	check(load("res://flight/fly.gd").prepare(id), "mission %d prepared as the front end's Fly" % id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-batteries", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	s.invulnerable = true
	w = tv.weapons
	var rt: Node = tv.runtime
	var j: Vector3 = tv.player_world()
	# The jet 20 km south of the defended point, 3 km up, flying south (away from the fight).
	var g = tv.mission_ground(j)
	var aim := Vector3(j.x, j.y, float(g if g != null else j.z))
	var h := deg_to_rad(180.0)
	var sp: Vector3 = tv.world_to_scene(aim + Vector3(0, -20000, 3000))
	tv.rig.position = sp
	var v: Vector3 = w.Terrain.dir_to_scene(Vector3(sin(h), cos(h), 0)) * 150.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3(0, 0, 180.0), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85

	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	var areas := [[aim, 10000.0]]
	# The layers' places (inferred, as crates/iaf-ai/tests/batteries.rs): Arrow 60 km west and 90 km north, David's
	# Sling 30 km north, Iron Dome 3 km north-east.
	var places := {
		"arrow3": Vector3(-60000, 90000, 0),
		"arrow2": Vector3(-58000, 92000, 0),
		"davids_sling": Vector3(0, 30000, 0),
		"iron_dome": Vector3(3000, 3000, 0),
	}
	var parts := {}
	for k in places:
		parts[k] = ad.spawn_battery(k, aim + places[k], areas, 90.0)
		check(not parts[k].is_empty(), "%s: %d parts placed" % [k, parts[k].size()])
	check(ad.spawn_battery("iron_dome", aim, []).is_empty(), "a battery with no area refused")
	var friendly: Array = ad.sites.filter(func(x): return x.friendly)
	check(friendly.size() == 4, "four batteries")
	check(
		friendly.all(func(x): return x.ents.all(func(e): return e.node is Node3D and e.node.is_inside_tree())),
		"each part drawn"
	)
	var radars := {"arrow3": "green_pine", "davids_sling": "mmr_davids_sling", "iron_dome": "mmr_iron_dome"}
	for k in radars:
		check(
			parts[k].any(func(e): return e.node.find_child(radars[k], true, false) != null),
			"%s's radar drawn as its model" % k
		)

	var bal: Node = load("res://shared/ai/ballistic.gd").of(tv)
	var flight: float = IafBallistic.create("EMAD", aim, 90.0).flight()
	check(flight > LEFT, "an Emad's arc from its top: %.0f s" % flight)
	var hit: Dictionary = bal.spawn("EMAD", aim, 90.0, flight - LEFT)
	var away: Dictionary = bal.spawn("EMAD", aim + Vector3(0, -40000, 0), 90.0, flight - LEFT)
	check(not hit.is_empty() and not away.is_empty(), "two Emads placed")
	var e0: Dictionary = hit.ent
	var e1: Dictionary = away.ent
	check(rt.entities.has(e0.key) and e0.node.is_inside_tree(), "each a mission entity with its model")
	print(
		(
			"the Emad shows %.0f km up, %.0f km out"
			% [e0.world.z / 1000.0, Vector2(e0.world.x - aim.x, e0.world.y - aim.y).length() / 1000.0]
		)
	)
	# A Shahed-136 from 6 km east to the defended point.
	var dr: Node = load("res://shared/ai/drones.gd").of(tv)
	var salvo: Dictionary = dr.spawn([aim + Vector3(6000, 0, 0), aim], 1)
	check(not salvo.is_empty(), "a Shahed-136 placed")

	# Every interceptor launched: its first look (straight up) and its target.
	var seen := {}
	var ups := []
	var targets := {}
	var launches := []
	var me := String(rt.player_entity().key)
	var watch := func():
		for m in w.missiles:
			var o: Dictionary = m.get_meta("owner", {})
			if not o.get("vertical", false) or seen.has(m):
				continue
			seen[m] = true
			targets[String(m.target_key)] = true
			launches.append("%.3f %s" % [m.t0, m.target_key])
			ups.append(Vector3(m.velocity(m.t0 + 0.3)).normalized().z)
		var d = salvo.ents[0]
		var drone_done: bool = d != null and (int(d.state) >= 3 or not rt.entities.has(d.key))
		return drone_done and int(e0.state) >= 3 and (int(e1.state) >= 3 or not rt.entities.has(e1.key))
	var t0: float = tv._sim_time
	var cost0: int = ad.cost_us + bal.cost_us
	await _until(watch, LEFT + 30.0)
	var secs: float = tv._sim_time - t0
	print(
		(
			"BATTERIES %d interceptors in %.0f s; CPU %.3f ms/s (sites + ballistic)"
			% [seen.size(), secs, (ad.cost_us + bal.cost_us - cost0) / 1000.0 / maxf(secs, 1.0)]
		)
	)
	launches.sort()
	print("BATTERIES launches: %s" % ", ".join(launches))
	check(seen.size() >= 2, "interceptors launched: %d" % seen.size())
	check(ups.all(func(z): return z > 0.9), "each straight up at launch (%s)" % [ups])
	check(not targets.has(me), "none at the jet (%s)" % [targets.keys()])
	check(
		int(e0.state) >= 3 and rt.entities.has(e0.key), "the Emad aimed at the area brought down (state %d)" % e0.state
	)
	check(targets.has(String(e0.key)), "an interceptor flew at it")
	var d0 = salvo.ents[0]
	check(d0 != null and int(d0.state) >= 3 and rt.entities.has(d0.key), "the Shahed brought down")
	check(not rt.entities.has(e1.key), "the Emad aimed outside landed")
	check(not targets.has(String(e1.key)), "no interceptor at the one aimed outside")
