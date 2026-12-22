# When a flight ends after an ejection (docs/f15i.md §4.7), Modern IAF: once the parachute opened, its kit came down
# and the pilot hung under it (IafMissionRules.eject_end), in the air, on the ground, in a training mission and in a
# raid; the loss is written before that wait, once. End flight does not wait. A crash still ends the flight after 5 s,
# a raid's with its record.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_eject_end.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## The flight's end after the pull (s): the seat at 2 s, 1.7 s up, the kit 2 s, 3 s of hanging; a two-seat jet's
## front seat 0.4 s later.
const END_ONE_SEAT := 8.7
const END := 9.1


func run() -> void:
	await require_data()
	load("res://tests/test_front_end.gd").fixture(settings())
	var air: GDScript = load("res://tests/test_eject_own.gd")

	var tv: Node
	for jet: String in ["f15i", "f35i"]:
		tv = await air.air_start(self, jet, false)
		tv._eject()
		_ends(jet + " in the air", await _flight(tv), END if jet == "f15i" else END_ONE_SEAT)

	tv = await air.air_start(self, "f16i", false)
	tv._eject()
	await fly(tv, 6.0)
	check(tv._over_waits, "f16i: the mission is over, the flight waits for the parachute")
	tv._end_flight(true)  # the pause menu's End flight
	_ends("End flight pressed at 6 s", 6.0 + await _flight(tv), 6.0)

	# On the ground, cold, in a training mission: failed at the ejection.
	var n := _sorties().size()
	tv = await _mission("ramon_takeoff")
	tv._eject()
	await fly(tv, 1.0)
	var rec: Dictionary = tv.addon.result
	check(
		rec.get("reasons", []) == ["ejected", "no_liftoff"],
		"the lesson failed at the ejection: %s" % [rec.get("reasons")]
	)
	_ends("on the ground", 1.0 + await _flight(tv), END)
	check(_sorties().size() == n + 1, "the lesson logged once")

	# A raid, in the F-35I: the ways its flight ends, [the flight's end (s), its record logged].
	var ways := {
		"ejection": [END_ONE_SEAT, true],
		"ejection from a falling jet": [END_ONE_SEAT, true],
		"crash": [5.0, true],
		"shoot-down": [5.0, true],
		"End flight after the ejection": [1.0, true],
		"End flight with the jet whole": [1.0, false],
	}
	for how: String in ways:
		n = _sorties().size()
		tv = await _mission("great_drone_night")
		var raid: Node = tv.addon.get_node("Raid")
		while raid.flow == null:
			await process_frame
		var last := {}
		raid.tree_exiting.connect(func(): last.merge(raid.result))
		var was := 0.0
		if how == "crash":
			tv._on_crashed("test")
		elif how == "shoot-down":
			tv.runtime.set_damage_level(tv.runtime.player_entity(), 5)
			check(not tv.crashed and not tv.ejected, "shot down: neither crashed nor ejected")
		elif not how.ends_with("whole"):
			if how.ends_with("falling jet"):
				tv.rig.position.y += 4000.0  # the mission starts on the runway
				tv.runtime.set_damage_level(tv.runtime.player_entity(), 3)
				var up: float = tv.rig.position.y - tv.scene_ground(tv.rig.position)
				check(up > 1500.0, "hit %d m up: the wreck falls for longer than the wait" % up)
			tv._eject()
		if how.begins_with("End flight"):
			await fly(tv, 1.0)
			was = 1.0
			tv._end_flight(true)
		_ends("a raid's " + how, was + await _flight(tv), ways[how][0])
		var logged: int = _sorties().size() - n
		check(logged == int(ways[how][1]), "%s: %d sorties logged" % [how, logged])
		check(last.get("lost", false) == ways[how][1], "%s: a loss: %s" % [how, last.get("lost")])


func _mission(name: String) -> Node:
	var id := sim_mission(name)
	check(load("res://flight/fly.gd").prepare(id), name)
	return await start_mission(id)


## Runs the flight to its end: its sim time from now (s).
func _flight(tv: Node) -> float:
	var t0: float = tv._sim_time
	var t := t0
	while is_instance_valid(tv) and current_scene == tv and t - t0 < 20.0:
		t = tv._sim_time
		await process_frame
	return t - t0


func _ends(what: String, at: float, want: float) -> void:
	check(absf(at - want) < 0.2, "%s: the flight ends at %.2f s (%.1f)" % [what, at, want])


func _sorties() -> Array:
	return JSON.parse_string(String(IafPilotLog.sorties(settings().records_db(), settings().pilot())))
