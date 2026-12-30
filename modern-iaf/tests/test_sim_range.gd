# The weapons range (avionics-plan.md §6 slice 1, G3; modern-iaf/docs/training.md §3.4), headless, per jet: its range
# mission set up as the front end's Fly does (fly.gd prepare), then
# - the mission's own load is on the jet, with bombs for its ground kills;
# - the range's drones fly: the sim's own jets as red AI flights under IafTargetDrone (docs/ai.md §21), each of the
#   kind its record's brain names, airborne and moving, none armed; Drone 3 breaks or runs from a jet 5 km behind it;
#   its ground targets stand on the ground, drawn;
# - the radar finds them: the jet put 12 km behind a drone at its height, Q in the air (CRM) lists it as a contact;
# - a gun kill is scored: the jet put 200 m behind the drone at its speed, Shift+A and the trigger shoot it down; the
#   recorder's kill event says "air", and the range's scorer (IafTraining) counts it on the debrief's goal row.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_range.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## The range mission, its jet and the bombs of its own load (six Mk 82, two GBU-31).
const JETS := [["ramon_range", "f16i", 6], ["ramat_david_range", "f16d", 6], ["nevatim_range", "f35i", 2]]

var out := ""


func _press(tv: Node, k: Key, down := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.pressed = down
	tv._unhandled_input(e)


func run() -> void:
	await require_data()
	out = DirAccess.create_temp("modern-iaf-range", false).get_current_dir()
	for j in JETS:
		await jet(j[0], j[1], j[2])


## The jet's flight model restarted airborne at scene `pos` with scene velocity `vel`, heading `hdg`.
func _put(tv: Node, pos: Vector3, vel: Vector3, hdg: float) -> void:
	tv.rig.position = pos
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), vel, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85


func jet(mission: String, unit: String, load: int) -> void:
	var s := settings()
	var list: Dictionary = s.load_json(s.converted(s.missions_folder().path_join("missionlist.json")))
	var id := -1
	for k in list:
		if str(list[k][0]) == mission:
			id = int(k)
	check(load("res://flight/fly.gd").prepare(id), "%s: mission %d prepared as the front end's Fly" % [unit, id])
	# The mission's own load (its "loadout") is on the jet: bombs for the two ground kills it asks for (the Mk 82 is
	# weapon record 4, the GBU-31 flies as 1003).
	var bombs := 0
	for p in s.arm_loadouts.values()[0] if s.arm_loadouts.size() == 1 else []:
		if int(p[0]) in [4, 1003]:
			bombs += int(p[1])
	check(bombs == load, "%s: the range's own load carries its %d bombs (%d)" % [unit, load, bombs])
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	var held := 0
	var stores = tv.weapons.stores
	for st in stores.stations.values():
		if int(st.w.type) in stores.BOMBS or st.w.has("gps"):
			held += int(st.count)
	check(held == bombs, "%s: the stores hold the %d bombs (%d)" % [unit, bombs, held])
	tv.addon.out_dir = out
	# The live check off (the jet is put in the air without the tower's clearances); the scorer stays.
	tv.addon.result = {"pass": true}
	await fly(tv, 3.0)
	# The drones: red AI flights, airborne, flying.
	var drones: Array = tv.ai.pilots.filter(func(p): return int(p.ent.side) == 2)
	var readable: Dictionary = s.load_json("res://data/missions/%s.json" % mission)
	var want := 0
	for d in readable.drones:
		want += int(d.get("count", 1))
	check(drones.size() == want, "%s: %d of the range's %d drones fly" % [unit, drones.size(), want])
	check(
		drones.all(
			func(p): return p.node != null and not bool(p._state.on_ground) and p._state.velocity.length() > 100.0
		),
		(
			"%s: every drone airborne above 100 m/s (%s)"
			% [unit, drones.map(func(p): return "%s %.0f" % [p.ent.name, p._state.velocity.length()])]
		)
	)
	check(drones.all(func(p): return p.mode == 7), "%s: every drone flies its route (WayPtSet)" % unit)
	var kinds := {"drone": "route", "drone_radar": "radar", "drone_evade": "evade"}
	var wrong := []
	for p in drones:
		var rec: Array = readable.drones.filter(func(d): return String(p.ent.name).begins_with(String(d.name)))
		if p.drone == null or rec.is_empty() or p.drone.kind() != kinds.get(String(rec[0].brain)):
			wrong.append(p.ent.name)
	check(
		wrong.is_empty(), "%s: every drone flies under IafTargetDrone of its brain's kind (wrong: %s)" % [unit, wrong]
	)
	# The hulks (class 6, a vehicle; one towed) and the barge (class 15, a ship).
	var ground: Array = tv.runtime.entities.values().filter(
		func(e): return int(e.klass) in [6, 15] and int(e.side) == 2
	)
	check(
		ground.size() == readable.targets.size() and ground.all(func(e): return e.node != null and e.node.visible),
		"%s: the %d ground targets drawn" % [unit, ground.size()]
	)
	check(
		ground.any(func(e): return int(e.klass) == 15 and e.node.find_child("target_barge", true, false) != null),
		"%s: the barge drawn as its model" % unit
	)
	# A 500 lb bomb at the barge's middle, bow and stern counts as a hit that sinks it, 60 m off it does not.
	var barge: Dictionary = ground.filter(func(e): return int(e.klass) == 15)[0]
	var bow := Vector3(sin(deg_to_rad(barge.heading)), cos(deg_to_rad(barge.heading)), 0.0)
	var bomb: Dictionary = s.load_json("res://data/db/weapons/mk-82.json")
	var share := func(m: float) -> float:
		return (
			load("res://shared/mission/damage_model.gd").blast(
				barge.world, barge.size, barge.world + bow * m, float(bomb.power), float(bomb.blast_m)
			)
			/ barge.strength
		)
	var shares := [0.0, 14.5, -14.5, 60.0].map(share)
	check(
		shares.slice(0, 3).all(func(d): return d >= 1.0) and shares[3] < 0.1,
		"%s: the barge is hit over its length (size %.1f, %s)" % [unit, barge.size, shares]
	)
	# Drone 3 (drone_evade): a jet 5 km behind it, at its speed: inside 9 km it breaks (0x13) or runs (0x12) at its next
	# decision (every 3 s).
	var d3 = drones.filter(func(p): return String(p.ent.name).begins_with("Drone 3"))[0]
	var s3: Dictionary = d3.state()
	_put(tv, s3.position - s3.velocity.normalized() * 5000.0, s3.velocity, float(s3.heading))
	var evaded := false
	for i in 16:
		await fly(tv, 0.5)
		evaded = evaded or d3.mode in [0x12, 0x13]
	check(evaded, "%s: Drone 3 breaks or runs from a jet 5 km behind it (mode %d)" % [unit, d3.mode])
	# The radar: 12 km behind Drone 1 at its height, Q in the air: CRM finds it.
	var d1 = drones.filter(func(p): return String(p.ent.name).begins_with("Drone 1"))[0]
	var st: Dictionary = d1.state()
	var fwd: Vector3 = st.velocity.normalized()
	_put(tv, st.position - fwd * 12000.0, st.velocity, float(st.heading))
	var w = tv.weapons
	await frames(3)
	_press(tv, KEY_Q)
	_press(tv, KEY_Q, false)
	await fly(tv, 4.0)
	var seen: bool = w.radar.contacts.any(func(c): return String(c.get("key", "")) == String(d1.ent.key))
	check(int(w.radar.mode) >= 2 and seen, "%s: the radar (mode %d) finds Drone 1" % [unit, w.radar.mode])
	# The gun: 200 m behind, at its speed, nose on.
	_press(tv, KEY_A, true, true)
	_press(tv, KEY_A, false, true)
	check(w.master_arm, "%s: Shift+A arms" % unit)
	w.safety_off = true
	var killed := false
	for attempt in 3:
		# At its speed, then moved so that the gun's shot line (shot_line) runs through the drone 200 m out.
		st = d1.state()
		_put(tv, st.position - st.velocity.normalized() * 200.0, st.velocity, float(st.heading))
		await frames(1)
		var o: Dictionary = w.own()
		var aim: Vector3 = w.shot_line(o)
		var at: Vector3 = d1.ent.world - aim * 200.0
		_put(tv, tv.world_to_scene(at), d1.state().velocity, float(st.heading))
		_press(tv, KEY_TAB)
		await fly(tv, 0.6)
		_press(tv, KEY_TAB, false)
		await fly(tv, 1.5)
		killed = int(d1.ent.state) >= 3
		if killed:
			break
	check(killed, "%s: the gun shoots Drone 1 down (state %d)" % [unit, d1.ent.state])
	await fly(tv, 1.0)
	var d: Dictionary = tv.addon.score()
	var row: Array = d.get("checks", []).filter(func(c): return c.id == "goal_air_kills")
	check(
		not row.is_empty() and float(row[0].flown.value) == 1.0 and String(d.kind) == "range",
		"%s: the range's scorer counts the kill (%s)" % [unit, row]
	)
	tv.queue_free()
	await frames(5)
