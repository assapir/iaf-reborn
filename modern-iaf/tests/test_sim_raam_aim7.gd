# The F-15I Ra'am's AIM-7M in flight (modern-iaf/docs/weapons.md §10), headless: its Scramble mission (Hatzerim) set
# up as the front end's Fly does with a stored load, put in the air 1,500 m above the ground, armed.
# - the load hangs as the unit record says: an AIM-7M on each CFT's LAU-106 (C, D, F, G), two Python 5 on each wing
#   pylon's rails (A / I); the air-to-air cycle reaches the AIM-7M, a semi-active (610) missile with no unmet need;
# - FLOOD (TO 1F-15E-1 HUD window 19, "Flood Launch"): with no lock the AIM-7M goes for the flood beam's nearest
#   aircraft, without a lock, and loses its guidance once the beam no longer holds it;
# - the emergency jettison ejects the AIM-7Ms ("all AIM-7 missiles") and keeps the Python 5s.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_raam_aim7.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const LOAD := (
	'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "3": "aim-7m", "4": "aim-7m",'
	+ ' "6": "aim-7m", "7": "aim-7m"}'
)


func _press(tv: Node, k: Key, down := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.pressed = down
	tv._unhandled_input(e)


func run() -> void:
	await require_data()
	var s := settings()
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", LOAD)
	var list: Dictionary = s.load_json(s.converted(s.missions_folder().path_join("missionlist.json")))
	var id := -1
	for k in list:
		if str(list[k][0]) == "hatzerim_free":
			id = int(k)
	check(load("res://flight/fly.gd").prepare(id), "hatzerim_free prepared as the front end's Fly")
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	var st0: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st0.position)
	var pos: Vector3 = st0.position + Vector3(0, 1500.0 + float(g if g != null else 0.0) - st0.position.y, 0)
	tv.rig.position = pos
	var vel: Vector3 = (st0.forward * Vector3(1, 0, 1)).normalized() * 200.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), vel, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)
	await frames(10)
	var w = tv.weapons
	w._push_stores()
	_press(tv, KEY_A, true, true)  # master arm
	await frames(3)
	var held := func(i: int) -> String: return "%s×%d" % [w.stores.name_of(i), w.stores.displayed(i)]
	var got: Array = [0, 2, 3, 5, 6, 8].map(held)
	check(
		got == ["PYTH-5×2", "AIM-7M×1", "AIM-7M×1", "AIM-7M×1", "AIM-7M×1", "PYTH-5×2"],
		"the load on A, C, D, F, G, I: %s" % [got]
	)
	for k in 4:
		if w.stores.current_type() == 610:
			break
		_press(tv, KEY_BRACKETRIGHT)
		await frames(3)
	check(w.stores.current_type() == 610, "']' reaches the AIM-7M (%s)" % w.stores.current_name())
	check(w.unmet_need() == "", "no tank aboard: the AIM-7M may be fired ('%s')" % w.unmet_need())
	check(w.need_legend("!tank") == "TANK" and w.need_legend("laser") == "NO LASER", "the SMS words for unmet needs")
	# FLOOD: the beam's nearest aircraft (as radar.rs Apg70 reports it) is the launch target, without a lock.
	var other := {}
	for u in w._units():
		if not u.get("player", false) and String(u.get("key", "")) != "":
			other = u
			break
	if other.is_empty():
		check(false, "an aircraft for the flood beam")
	else:
		w.hud_mode = 2
		var key := String(other.key)
		var ap: Dictionary = w.radar.real.get("apg70", {})
		ap["flood_key"] = key
		w.radar.real["apg70"] = ap
		check(w._flood_key() == key, "the flood beam's aircraft")
		var tq: Array = w._launch_target(w.own())
		check(String(tq[0].get("key", "")) == key, "FLOOD: the AIM-7M goes for the beam's aircraft")
		var n: int = w.missiles.size()
		w._release_missile()
		check(w.missiles.size() == n + 1 and w.flood_guided.size() == 1, "a flood launch, guided by the beam")
		check(w.semi_active.is_empty() and w.radar.locked().is_empty(), "no lock taken")
		ap["flood_key"] = ""
		w._flood_illumination()
		check(w.flood_guided.is_empty() and w.missiles[-1].guidance_off, "the beam lost: no guidance")
	# The emergency jettison: the AIM-7Ms go, the Python 5s stay.
	w.emergency_jettison()
	got = [0, 2, 3, 5, 6, 8].map(func(i): return w.stores.displayed(i))
	check(
		got.slice(1, 5).max() == 0 and got[0] == 2 and got[5] == 2, "emergency jettison: the AIM-7s only (%s)" % [got]
	)
	tv.queue_free()
	await frames(5)
