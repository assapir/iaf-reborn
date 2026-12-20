# The F-15I Ra'am's stores in flight (modern-iaf/docs/weapons.md §10), headless: its Scramble mission (Hatzerim) set
# up as the front end's Fly does with a stored load, put in the air 1,500 m above the ground, armed.
# - the load hangs on the engine's pylons as the unit record says: two Python 5 on each wing pylon's rails (A / I),
#   a GBU-31(V)3 on each wing pylon and each CFT's front and rear station (B, C, D, F, G, H), the 610 US gal tank on
#   the centreline (E) with its fuel in the flight model; the gun's 500 rounds;
# - the release sequence (the definition's weapons.release_order, TO 1F-15E-1 fig. 5-9): Bomb release Real's pulses in
#   PAIRS take the CFTs' rear stations, then their front ones, then the wings (C / G, D / F, B / H);
# - a GBU-31(V)3 may leave level at 200 m/s (the shared release limits);
# - the air-to-air cycle selects the Python 5;
# - the ARMT format on the display frame (Settings.mpd_frame on, as the frame's test): drawn on the left MPD, its top
#   PB15 (the right wing pylon's rails) selects station 9's Python 5.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_raam_stores.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const LOAD := (
	'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "2": "gbu-31v3", "3": "gbu-31v3",'
	+ ' "4": "gbu-31v3", "6": "gbu-31v3", "7": "gbu-31v3", "8": "gbu-31v3", "5": "tank-610"}'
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
	s.mpd_frame = true
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	var st0: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st0.position)
	var pos: Vector3 = st0.position + Vector3(0, 1500.0 + float(g if g != null else 0.0) - st0.position.y, 0)
	tv.rig.position = pos
	var vel: Vector3 = (st0.forward * Vector3(1, 0, 1)).normalized() * 200.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), vel, airborne_flags())
	tv.flight.set_fuel_capacity(tv.weapons.stores.tank_fuel, tv.weapons.stores.tank_fuel_centre)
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
	var got: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8].map(held)
	check(
		(
			got
			== [
				"PYTH-5×2",
				"BLU109×1",
				"BLU109×1",
				"BLU109×1",
				"4073LB×1",
				"BLU109×1",
				"BLU109×1",
				"BLU109×1",
				"PYTH-5×2"
			]
		),
		"the load on A..I: %s" % [got]
	)
	check(
		absf(w.stores.tank_fuel_centre - 1847.0) < 30.0,
		"the centreline tank's fuel (%.0f kg)" % w.stores.tank_fuel_centre
	)
	check(int(w.stores.displayed(9)) == 500, "the gun's 500 rounds (%d)" % w.stores.displayed(9))
	# The bombs selected, then the release sequence in PAIRS (as stores.real_pulse runs it, without the drop).
	_press(tv, KEY_BRACKETLEFT)
	await frames(3)
	check(w.stores.name_of(w.stores.cur) == "BLU109", "'[' selects the penetrators (station %d)" % w.stores.cur)
	check(w.release_allowed(w.stores.type_of(w.stores.cur)), "level at 200 m/s, 1,500 m: a GBU-31(V)3 may leave")
	var pulses := []
	for k in 3:
		var p: PackedInt32Array = w.stores.real_pulse(true)
		pulses.append(Array(p))
		for i in p:
			w.stores.fired(i)
	check(pulses == [[2, 6], [3, 5], [1, 7]], "PAIRS: the CFTs' rear, front, then the wings (%s)" % [pulses])
	_press(tv, KEY_BRACKETRIGHT)
	await frames(3)
	check(w.stores.name_of(w.stores.cur) == "PYTH-5", "']' selects the Python 5 (%s)" % w.stores.name_of(w.stores.cur))
	# The ARMT format: the displays powered (the developer's start), the left MPD shows it, PB15 (mfd.gd's button 16)
	# picks the right rails' Python 5 (the bombs are gone).
	var c: Control = tv.cockpit
	if c.mpd != null:
		tv._command([200, 0, 0])
		for k in 60:
			if c.up("mfd"):
				break
			await fly(tv, 1.0)
		c.mpd.show(0, "ARMT")
		var l = c.mfds[0]
		l.trace = []
		l.queue_redraw()
		await frames(2)
		check(l.trace.any(func(op): return op[0] == "f15" and op[1] == "ARMT"), "the left MPD draws ARMT")
		l.trace = null
		l.press(16)
		await frames(2)
		check(w.stores.cur == 8, "ARMT's PB15: the right rails selected (%d)" % w.stores.cur)
	else:
		check(false, "the Ra'am's display frame")
	s.mpd_frame = false
	tv.queue_free()
	await frames(5)
