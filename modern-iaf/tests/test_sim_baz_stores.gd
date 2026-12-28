# The F-15C Baz's stores in flight (modern-iaf/docs/research/f15baz.md §2.3), headless: the Baz's strike preset on the
# Ra'am's Scramble jet (the Baz has no 3D cockpit yet, so no mission flies it; the stores' code is the same), put in
# the air.
# - the load hangs on the engine's pylons as the Baz's record says;
# - the release sequence drops each GBU-31, the jet lighter by them;
# - the emergency jettison ejects the AIM-7Ms and keeps the Python 5s, the AIM-120 and the pod;
# - the gear lowered at 280 kt is damaged with bombs aboard and sound with missiles alone (IafFlight.set_load).
# The Baz's own gun rounds, tanks and AIM-7 waiver: loadout::tests::baz_* and test_sim_baz.gd (the Rust rule and the
# flight model), test_f15c_avionics.gd (in the Baz itself).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_baz_stores.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	await require_data()
	var s := settings()
	var unit: String = s.disk_path("res://data/db/units/f15c.json")
	var weapons: String = s.disk_path("res://data/db/weapons")
	var lo := ""
	for p in s.load_json("res://data/db/units/f15c.json").real_loadouts:
		if p.id == "strike":
			lo = JSON.stringify(p.stations)
	var a: Dictionary = JSON.parse_string(IafBriefing.arming(unit, weapons, lo, ""))
	check(not a.blocked and a.unmet.is_empty(), "the strike preset flies (%s)" % [a.unmet])
	var id := sim_mission("hatzerim_free")
	var db: String = s.records_db()
	# Any stored load of the Ra'am's, so the mission's player flight has one to replace.
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", '{"5": "tank-610"}')
	check(load("res://flight/fly.gd").prepare(id), "hatzerim_free prepared as the front end's Fly")
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	var flight: int = s.arm_loadouts.keys()[0]
	s.arm_loadouts = {flight: JSON.parse_string(IafBriefing.sim_load(unit, weapons, lo))}
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	var st0: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st0.position)
	var pos: Vector3 = st0.position + Vector3(0, 1500.0 + float(g if g != null else 0.0) - st0.position.y, 0)
	tv.rig.position = pos
	var vel: Vector3 = (st0.forward * Vector3(1, 0, 1)).normalized() * 200.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), vel, airborne_flags())
	await frames(10)
	var w = tv.weapons
	w._push_stores()
	var counts := func() -> Array: return range(9).map(func(i): return w.stores.displayed(i))
	var names: Array = range(9).map(func(i): return w.stores.name_of(i))
	check(
		names == ["PYTH-5", "GBU-31", "AIM-7M", "ECM", "GBU-31", "AIM-120", "AIM-7M", "GBU-31", "PYTH-5"],
		"the load on A..I: %s" % [names]
	)
	check(counts.call() == [2, 1, 1, 1, 1, 1, 1, 1, 2], "their counts (%s)" % [counts.call()])
	var mass: float = float(tv.flight.state().mass_kg)
	for k in 9:
		if w.stores.name_of(w.stores.cur) == "GBU-31":
			break
		tv._unhandled_input(_key(KEY_BRACKETLEFT))
		await frames(3)
	var bomb: Dictionary = w.stores.stations[1].duplicate()
	var gone := []
	for k in 3:
		for i in w.stores.real_pulse(false):
			w.stores.fired(i)
			gone.append(i)
	gone.sort()
	check(gone == [1, 4, 7], "singles: each GBU-31 leaves its station once (%s)" % [gone])
	w._push_stores()
	await frames(3)
	var less: float = mass - float(tv.flight.state().mass_kg)
	check(less > 2700.0 and less < 2900.0, "three bombs lighter (%.0f kg)" % less)
	w.emergency_jettison()
	check(
		counts.call() == [2, 0, 0, 1, 0, 1, 0, 0, 2],
		"emergency jettison keeps Python, AIM-120, pod (%s)" % [counts.call()]
	)
	check(Array(w.stores.types()).max() == 660, "the pod counts as a store (%s)" % [w.stores.types()])
	w.stores.stations.erase(3)
	check(not await _gear_hurt(tv, pos), "missiles alone: the gear down at 280 kt is sound")
	bomb.count = 1.0
	w.stores.stations[1] = bomb
	check(await _gear_hurt(tv, pos), "a bomb aboard: 280 kt is past the gear's 250")
	await _speed(tv, pos, 640.0)
	check(tv.flight.state().buffet_level < 0.5, "a bomb aboard, 640 kt: no shake")
	await _speed(tv, pos, 740.0)
	var st: Dictionary = tv.flight.state()
	check(
		st.buffet_level >= 1.0 and st.structure < 2,
		"740 kt, about 694 KCAS, past the Ra'am's 660: the airframe shakes, unhurt"
	)
	w.stores.stations.erase(1)
	tv.queue_free()
	await frames(5)


## The gear lowered at 280 kt true low down, held a few frames: over its load's limit.
func _gear_hurt(tv: Node, pos: Vector3) -> bool:
	await _speed(tv, pos, 280.0)
	tv.gear_down = true
	await frames(10)
	var hurt := bool(tv.flight.state().gear_overspeed)
	tv.gear_down = false
	tv.player_damage.flags.fill(false)
	await frames(3)
	return hurt


## The jet at `pos` flying at `kt` true, a few frames on.
func _speed(tv: Node, pos: Vector3, kt: float) -> void:
	var fwd: Vector3 = tv.flight.state().forward
	var vel: Vector3 = (fwd * Vector3(1, 0, 1)).normalized() * kt * 0.514444
	var own: String = tv.get_node("/root/Settings").own_dir()
	tv.flight.start(own, tv.player.fm_section, pos, Vector3.ZERO, vel, airborne_flags())
	await frames(3)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	return e
