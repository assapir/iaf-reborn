# The modern weapons (ours; docs/weapons.md §13): the Arming lists per jet. Extras "Weapons" on Original: the Barak's
# and the F-15's lists are the original's, the Sufa has all seven, the F-35I its AIM-9X, GBU-31, GBU-31(V)3 (BLU109),
# GBU-32, GBU-39 with a GBU-31 in each bay by default. On Modern: the jets a source shows carrying them list them
# (modern_weapons.gd LOADS), the others none. Mission 231 flown in the F-15, frozen 3000 m up: an AIM-9X locks a MiG
# 70° off the nose through the helmet (padlock view), the DASH draws its seeker diamond on the MiG and SHOOT, launches
# and kills it, and a second round fired without a lock leaves lock-on after launch with the LOAL cue on; a GBU-31 in
# VIS released at a radar-designated ground unit 6 km ahead, inside its launch acceptability region, flies to the point
# and destroys it.
# PRE (docs/weapons.md §13.2): a target
# clicked for station 5 on the briefing TSD is stored; in flight the unit stands there, 50° off the nose with the
# radar designating elsewhere: 20 km out the HUD shows the time to max range, 6 km out IN RNG, and the bomb flies to
# the briefing's point and destroys the unit. With Bomb release Real a pair leaves at once, each bomb to its own
# station's target. Four GBU-39s on station 3: the panel's rack row opens into bombs 3-1 .. 3-4; the station takes
# target A, bombs 3-3 and 3-4 their own B; released one by one in flight, bombs 1-2 burst on A and 3-4 on B.
extends "res://../tests/godot/base.gd"

const EoSensor := preload("res://shared/weapons/eo_sensor.gd")

const AIM9X := 1001
const GBU31 := 1003
const GBU39 := 1007
const SUFA := ["AIM-9X", "PYTH-5", "GBU-31", "BLU109", "GBU-32", "GBU-38", "GBU-39"]
const MODERN := SUFA + ["SPICE1"]
## [Jet list id, F-35I slot, F-16 version, type, the modern weapons listed with Weapons on Modern].
const JETS := [
	[-1, -1, "barak", 100, ["AIM-9X", "PYTH-5", "GBU-31", "GBU-38", "GBU-39"]],
	[-1, -1, "sufa", 100, SUFA],
	[0, -1, "barak", 110, ["AIM-9X", "GBU-31", "SPICE1"]],
	[2, -1, "barak", 120, []],
	[3, -1, "barak", 200, []],
	[4, -1, "barak", 140, []],
	[5, -1, "barak", 130, []],
	[6, -1, "barak", 190, []],
	[4, 4, "barak", 1000, ["AIM-9X", "GBU-31", "BLU109", "GBU-32", "GBU-39"]],
]

## Weapon data Real moves each GPS bomb's aim by a random miss of its CEP (JDAM 5 m, docs/real-weapons.md §1.6): an
## aim within 5 CEPs (25 m; odds of a miss beyond it 3e-8) is the target it took.
const CEP_TOL := 25.0


func run() -> void:
	await require_data()
	# The AIM-9X and Python 5 only with Weapon data on Real (modern_weapons.gd REAL_ONLY).
	settings().weapon_data = "original"
	settings().f16_variant = "sufa"
	var orig := _arming(100)
	check(
		(
			not orig.is_empty()
			and not orig.names.has("AIM-9X")
			and not orig.names.has("PYTH-5")
			and orig.names.has("GBU-31")
		),
		"Weapon data Original: the Sufa lists no AIM-9X / Python 5, the JDAMs stay"
	)
	settings().weapon_data = "real"
	for c in JETS:
		settings().jet_id = c[0]
		settings().f35i_slot = c[1]
		settings().f16_variant = c[2]
		for modern in [false, true]:
			settings().modern_weapons = modern
			var mw := _arming(c[3])
			var have: Array = MODERN.filter(func(n): return mw.names.has(n))
			# The Sufa and the F-35I keep theirs with the switch off; every other jet lists none.
			var want: Array = c[4] if modern or c[2] == "sufa" or c[3] == 1000 else []
			check(
				not mw.is_empty() and have == want,
				"type %d (%s), Weapons %s: modern %s (want %s)" % [c[3], c[2], modern, have, want]
			)
			if c[3] == 1000 and not mw.is_empty():
				var d: Array = mw.defaults
				check(
					int(d[2][0]) == GBU31 and int(d[6][0]) == GBU31 and not mw.names.has("MK-84L"),
					"F-35I: a GBU-31 in each bay by default, no MK-84L stand-in (%s)" % [d]
				)
	settings().modern_weapons = false
	settings().f35i_slot = -1
	settings().f16_variant = "barak"

	var n: int = await _briefing_target()
	settings().jet_id = 0
	var tv = await start_mission(231)
	await frames(3)
	check(tv.player.type == 110, "the F-15 flies mission 231")
	var w = airborne_case(tv, [AIM9X, 2, 0, 0, 0, 0, 0, 0, GBU31, 1, 0, 0, 0, 0, 0, 0, 0, 0, 25, 235, 33, 120, 34, 60])
	await _aim9x(tv, w)
	await _jdam(tv, w, 4)
	await _jdam_pre(tv, n)
	_pair(tv, n)
	settings().bomb_release = "original"
	await _rack(tv, n)
	settings().jet_id = -1
	settings().bomb_release = "original"


## The player's flight of mission 231 flying jet `type`: {names (AA + AG lists), defaults}; {} when none.
func _arming(type: int) -> Dictionary:
	var mw = load("res://shared/weapons/mission_weapons.gd").create(231)
	for n in mw.flights:
		if int(mw.flights[n].type) == type:
			mw.reset(n)
			var names := []
			for t in [0, 1]:
				names.append_array(mw.tab_list(t).map(func(x): return x.name))
			return {"names": names, "defaults": mw.defaults[n]}
	return {}


func _aim9x(tv, w) -> void:
	var mig := {}
	for e in tv.runtime.entities.values():
		if not e.player and e.has("pilot") and e.node != null and mig.is_empty():
			mig = e
		elif not e.player:
			e.visible = false
	check(not mig.is_empty(), "an AI jet")
	if mig.is_empty():
		return
	var o: Dictionary = w.own()
	var flat := Vector3(o.fwd.x, o.fwd.y, 0).normalized()
	var dir := flat.rotated(Vector3(0, 0, 1), deg_to_rad(-70.0))  # 70° right
	var p: Vector3 = o.pos + dir * 3000.0
	mig.world = p
	mig.alt = p.z
	mig.vel = Vector3.ZERO
	mig.visible = true
	tv.runtime.unit_serial += 1  # units shown / hidden: the store (IafEntities) reads them again
	tv.mission_entity_moved(mig)
	var t := 1.0
	w.nav_key(0)
	w.stores.cur = 0
	w.select_aa()
	w.update(t)
	check(w.hud_mode == 1 and w.stores.current_name() == "AIM-9X", "AIM-9X selected: SRM HUD")
	tv.views.set_padlock(mig.node)
	# The padlock turns the head toward the MiG at its own rate (views.gd).
	for i in 1200:
		await process_frame
		t += 0.05
		w.update(t)
		if w.seeker.lock:
			break
	var off := rad_to_deg(flat.angle_to(Vector3(p.x - o.pos.x, p.y - o.pos.y, 0)))
	check(
		w.own().get("helmet", false) and w.seeker.lock and w.seeker.target_key == String(mig.key),
		(
			"padlock: the helmet cues the seeker onto the MiG %.0f° off the nose (helmet %s, lock %s, target %s)"
			% [off, w.own().get("helmet", false), w.seeker.lock, w.seeker.target_key]
		)
	)
	await _dash_hobs(tv, mig)
	w.fire_selected()
	w.update(t + 0.01)
	w.release_selected()
	check(
		w.missiles.size() == 1 and w.missiles[0].target_key == String(mig.key),
		"the AIM-9X leaves at the MiG off boresight"
	)
	for i in 600:
		t += 0.05
		w.update(t)
		if w.missiles.is_empty():
			break
	check(int(mig.state) != 1, "the AIM-9X turned and killed the MiG (state %d)" % int(mig.state))
	tv.views.set_cockpit(tv.views.COCKPIT)
	await frames(2)
	# The second round without a lock (nothing ahead): it leaves lock-on after launch and the helmet's LOAL cue is on
	# while it searches.
	w.fire_selected()
	w.update(t + 0.1)
	w.release_selected()
	w.update(t + 0.2)
	check(
		w.missiles.size() == 1 and not w.missiles[0].has_target and w.hobs_cue().get("loal", false),
		"no lock: the AIM-9X leaves LOAL, the helmet's LOAL cue on (%s)" % [w.hobs_cue()]
	)
	w.missiles.clear()


## The F-15's DASH (Real HUD) looking at the locked MiG 70° off the nose: the AIM-9X's seeker diamond on the MiG and
## SHOOT (docs/real-hud.md "DASH helmet").
func _dash_hobs(tv, mig: Dictionary) -> void:
	settings().hud_style = "real"
	await frames(2)
	var hud = tv.cockpit.hud
	var real: Dictionary = hud.real_hud_prims()
	var inp: Dictionary = hud._real_in
	var at = hud._hud_point(mig.world, false)
	var hobs: Dictionary = inp.get("weapons", {}).get("hobs", {})
	var texts := []
	var diamond = null
	for q in real.get("outer", []):
		if q.k == "text":
			texts.append(String(q.text))
		# A diamond's first stroke: from its top (x, y − h) to its right (x + h, y).
		elif q.k == "line" and q.a.x < q.b.x and q.a.y < q.b.y and is_equal_approx(q.b.x - q.a.x, q.b.y - q.a.y):
			var c := Vector2(q.a.x, q.b.y)
			if at != null and (diamond == null or c.distance_to(at) < diamond.distance_to(at)):
				diamond = c
	check(
		inp.get("off_boresight", false) and hobs.get("at") != null and float(hobs.get("cone", 0)) == 90.0,
		"the DASH with the AIM-9X's cues (%s, %s)" % [inp.get("off_boresight"), hobs]
	)
	check(
		at != null and diamond != null and diamond.distance_to(at) < 8.0,
		"the seeker diamond on the MiG (%s at %s)" % [diamond, at]
	)
	check(texts.has("SHOOT"), "locked in range: SHOOT on the DASH (%s)" % [texts])
	settings().hud_style = "original"


func _jdam(tv, w, station: int) -> void:
	var site := _ground_unit(tv)
	check(not site.is_empty(), "a ground unit")
	if site.is_empty():
		return
	var o: Dictionary = w.own()
	var p := _place(tv, w, site, o, 6000.0)
	var t := 40.0
	w.update(t)
	w.nav_key(0)
	w.stores.cur = station
	w.flir_pod = true  # as a jet with the pod: a GPS bomb still opens no FLIR (it needs no pod)
	w.select_ag()
	check(w.eo.mode == EoSensor.NONE, "GBU-31 selected with a pod aboard: the FLIR does not start")
	w.flir_pod = false
	w.radar.designate(p.x, p.y, p.z, t)
	w.gps_modes["GBU-31"] = true  # VIS: the sensors' point
	t += 0.05
	w.update(t)
	var gps: Dictionary = w.ag.get("gps", {})
	check(
		w.hud_mode in [5, 6] and not gps.is_empty() and gps.designated and gps.aim.distance_to(p) < 1.0,
		"GBU-31 selected: the aim is the TD point"
	)
	check(gps.get("in_range", false), "6 km out from 3000 m: in range (the HUD's IN RNG)")
	var far: bool = ClassDB.class_call_static(
		"IafGpsBomb", "in_range", w.stores.station(station).w.gps, o.pos, o.vel, p + (p - o.pos) * 3.0
	)
	check(not far, "four times as far: out of range")
	w.fire_selected()
	w.update(t + 0.01)
	w.release_selected()
	check(w.gps_bombs.size() == 1 and w.gps_bombs[0].g.aim().distance_to(p) < CEP_TOL, "the GBU-31 flies to the point")
	# The HUD's TTI (docs/weapons.md §13.3): the bomb's time to impact, counting down with the clock, gone at the burst.
	var t_rel := t
	t += 0.02
	w.update(t)
	var tti0 = tv.cockpit.weapons.get("gps_tti")
	var tti2 = null
	for i in 2400:
		t += 0.05
		w.update(t)
		if tti2 == null and t >= t_rel + 2.0:
			tti2 = tv.cockpit.weapons.get("gps_tti")
		if w.gps_bombs.is_empty():
			break
	var flown := t - t_rel - 0.02
	check(tti0 != null and absf(float(tti0) - flown) < 1.0, "TTI at the release %s, flown %.1f s" % [tti0, flown])
	check(tti2 != null and absf(float(tti0) - float(tti2) - 2.0) < 0.5, "TTI counts down: %s -> %s" % [tti0, tti2])
	check(w.gps_bombs.is_empty() and int(site.state) != 1, "the GBU-31 destroyed the unit (state %d)" % int(site.state))
	check(tv.cockpit.weapons.get("gps_tti") == null, "no TTI after the burst")


## The briefing TSD of mission 231 (the F-15 with a GBU-31 on stations 2, 5, 8): a click on station 5's row of the GPS
## panel, then on the map, stores that point as its PRE target. Returns the flight number.
func _briefing_target() -> int:
	var fe = load("res://menu/front_end.tscn").instantiate()
	root.add_child(fe)
	await frames(3)
	settings().mission_id = 231
	fe._reset_tsd_checks()
	fe.screen = "tsd"
	fe._enter_screen()
	await frames(3)
	var tsd = fe.tsd
	var n: int = tsd.default_flight()
	var load := []
	for i in 9:
		load.append([GBU31, 1] if i in [1, 4, 7] else [0, 0])
	settings().arm_loadouts[n] = load
	var rows: Array = tsd.gps._rows(tsd.gps.stations())
	check(rows.size() == 4, "the GPS panel lists stations 2, 5, 8 (%d rows)" % rows.size())
	var row: Rect2 = rows[2][0]
	var click: Vector2 = tsd.area.size * Vector2(0.6, 0.4)
	for c in [row.get_center(), click]:
		tsd._gui_input(mouse_button(fe._to_screen(tsd.area.position + c), true))
		tsd._gui_input(mouse_button(fe._to_screen(tsd.area.position + c), false))
	var xy = settings().gps_targets.get(n, {}).get(4)
	var want: Vector2 = tsd.map_to_world(Vector2(int(click.x), int(click.y)) / tsd.zoom + tsd.scroll)
	check(
		xy != null and Vector2(xy[0], xy[1]).distance_to(want) < 3700.0 and tsd.gps.target(4).set,
		"station 5's PRE target is the clicked point, within two map units (%s, want %s)" % [xy, want]
	)
	_rack_targets(tsd, n)
	settings().arm_loadouts = {}  # the flight takes the test's own loads (airborne_case)
	fe.queue_free()
	await frames(2)
	return n


## The GPS panel with four GBU-39s on station 3: a click on the rack's row opens a row per bomb; the station's row then
## the map at A sets all four, bomb rows 3-3 and 3-4 then the map at B those two.
var rack := {}


func _rack_targets(tsd, n: int) -> void:
	var load := []
	for i in 9:
		load.append([GBU39, 4] if i == 2 else [0, 0])
	settings().arm_loadouts[n] = load
	var click := func(c: Vector2):
		tsd._gui_input(mouse_button(tsd.fe._to_screen(tsd.area.position + c), true))
		tsd._gui_input(mouse_button(tsd.fe._to_screen(tsd.area.position + c), false))
	var rows: Array = tsd.gps._rows(tsd.gps.stations())
	check(rows.size() == 2, "the rack: one station row (%d rows)" % rows.size())
	click.call(rows[1][0].get_center())
	rows = tsd.gps._rows(tsd.gps.stations())
	check(
		rows.map(func(r): return r[2]) == [-1, -1, 0, 1, 2, 3], "the station's row opens bombs 3-1 .. 3-4 (%s)" % [rows]
	)
	var a: Vector2 = tsd.area.size * Vector2(0.45, 0.35)
	var b: Vector2 = a + Vector2(3, 0)  # about 5 km east at this zoom
	click.call(a)
	for k in [4, 5]:
		click.call(tsd.gps._rows(tsd.gps.stations())[k][0].get_center())
		click.call(b)
	var t: Dictionary = settings().gps_targets.get(n, {})
	var pa: Vector2 = tsd.map_to_world(tsd.gps.target(2, 0).map)
	var pb: Vector2 = tsd.map_to_world(tsd.gps.target(2, 3).map)
	check(
		(
			t.has(2)
			and not t.has(Vector2i(2, 0))
			and not t.has(Vector2i(2, 1))
			and t.has(Vector2i(2, 2))
			and t.has(Vector2i(2, 3))
			and tsd.gps.target(2, 1).map == tsd.gps.target(2, 0).map
			and tsd.gps.target(2, 2).map == tsd.gps.target(2, 3).map
			and pa.distance_to(pb) > 2000.0
		),
		"bombs 3-1, 3-2 on the station's A, 3-3, 3-4 on their own B (%s)" % [t]
	)
	rack = t.duplicate()


## PRE: the briefing's point, out of the radar's and the pod's view, is the aim; the LAR cues as the jet closes.
func _jdam_pre(tv, n: int) -> void:
	var w = airborne_case(tv, [0, 0, 0, 0, 0, 0, 0, 0, GBU31, 1, 0, 0, 0, 0, 0, 0, 0, 0, 25, 235, 33, 120, 34, 60])
	check(tv.player_flight_number == n, "in flight the TSD's flight (%d, %d)" % [tv.player_flight_number, n])
	var xy = settings().gps_targets.get(n, {}).get(4)
	var site := _ground_unit(tv)
	if xy == null or site.is_empty():
		check(false, "a PRE target and a ground unit")
		return
	var p: Vector3 = w._on_ground(Vector2(xy[0], xy[1]))
	site.world = p
	site.alt = p.z
	tv.mission_entity_moved(site)
	var t := 80.0
	w.gps_modes.erase("GBU-31")  # PRE, the default
	var off := Vector3(0, 1, 0).rotated(Vector3(0, 0, 1), deg_to_rad(50.0))  # the track 50° left of the target
	var lars := []
	for d in [20000.0, 6000.0]:
		start_over(
			tv,
			w,
			p - Vector3(0, d, 0),
			tv.world_to_scene(off * 250.0) - tv.world_to_scene(Vector3.ZERO),
			tv.player.fm_section,
			3000.0
		)
		t += 0.05
		w.update(t)
		w.nav_key(0)
		w.stores.cur = 4
		w.select_ag()
		w.radar.designate(p.x + 3000.0, p.y, p.z, t)  # VIS would go here
		t += 0.05
		w.update(t)
		lars.append(w.ag.get("gps", {}))
	var far: Dictionary = lars[0]
	var near: Dictionary = lars[1]
	check(
		far.get("pre", false) and far.get("designated", false) and far.aim.distance_to(p) < 1.0,
		"PRE: the aim is the briefing's point, not the TD point (%s)" % far.get("aim")
	)
	check(
		not far.lar.in_range and far.lar.tmr != null and far.lar.tmr > 0.0,
		"20 km out: out of range, TMR %s s" % far.lar.get("tmr")
	)
	check(near.lar.in_range and near.lar.tmr == null, "6 km out: IN RNG (%s)" % near.lar)
	var real: Dictionary = tv.cockpit.hud.real_hud_prims()
	check(
		real.is_empty() or real.outer.any(func(q): return q.k == "text" and q.text == "IN RNG"), "the Real HUD's IN RNG"
	)
	w.fire_selected()
	w.update(t + 0.01)
	w.release_selected()
	check(w.gps_bombs.size() == 1 and w.gps_bombs[0].g.aim().distance_to(p) < CEP_TOL, "the bomb takes the PRE point")
	for i in 2400:
		t += 0.05
		w.update(t)
		if w.gps_bombs.is_empty():
			break
	check(
		w.gps_bombs.is_empty() and int(site.state) != 1,
		"PRE: the GBU-31 destroyed the unit (state %d)" % int(site.state)
	)


## Bomb release Real, PAIRS: stations 2 and 8 leave together, each bomb to its own station's PRE target.
func _pair(tv, n: int) -> void:
	settings().bomb_release = "real"
	var w = airborne_case(tv, [0, 0, GBU31, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, GBU31, 1, 0, 0, 25, 235, 33, 120, 34, 60])
	var o: Dictionary = w.own()
	var a: Vector3 = w._on_ground(Vector2(o.pos.x + 1500.0, o.pos.y + 5000.0))
	var b: Vector3 = w._on_ground(Vector2(o.pos.x - 1500.0, o.pos.y + 5000.0))
	settings().gps_targets[n] = {1: [a.x, a.y, "A"], 7: [b.x, b.y, "B"]}
	w.release_pairs = true
	w.stores.cur = 1
	w.select_ag()
	w.update(200.0)
	w.fire_selected()
	w.update(200.01)
	w.release_selected()
	var aims: Array = w.gps_bombs.map(func(bm): return bm.g.aim())
	check(
		(
			aims.size() == 2
			and aims.any(func(q): return q.distance_to(a) < CEP_TOL)
			and aims.any(func(q): return q.distance_to(b) < CEP_TOL)
		),
		"a pair: each bomb to its own station's target (%s)" % [aims]
	)


## Four GBU-39s on station 3 in PRE with the panel's targets (_rack_targets), released one by one 8 km short of the
## targets 3000 m up: bombs 1-2 fly to A, 3-4 to B and burst there.
func _rack(tv, n: int) -> void:
	var w = airborne_case(tv, [0, 0, 0, 0, GBU39, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 25, 235, 33, 120, 34, 60])
	var t := rack
	settings().gps_targets[n] = t
	if not t.has(2) or not t.has(Vector2i(2, 2)):
		check(false, "the panel's rack targets")
		return
	var a: Vector3 = w._on_ground(Vector2(t[2][0], t[2][1]))
	var b: Vector3 = w._on_ground(Vector2(t[Vector2i(2, 2)][0], t[Vector2i(2, 2)][1]))
	var mid := (a + b) / 2.0
	start_over(
		tv,
		w,
		mid - Vector3(0, 8000, 0),
		tv.world_to_scene(Vector3(0, 250, 0)) - tv.world_to_scene(Vector3.ZERO),
		tv.player.fm_section,
		3000.0
	)
	w.gps_modes.erase("GBU-39")
	w.nav_key(0)
	w.stores.cur = 2
	w.select_ag()
	var time := 300.0
	var bursts := {}  # bomb -> [aim, last position]
	for k in 4:
		time += 0.5
		w.update(time)
		w.fire_selected()
		w.update(time + 0.01)
		w.release_selected()
		var bm: Dictionary = w.gps_bombs[-1] if w.gps_bombs.size() == k + 1 else {}
		bursts[k] = bm
	var aims: Array = range(4).map(func(k): return bursts[k].g.aim() if not bursts[k].is_empty() else Vector3.INF)
	check(
		(
			aims[0].distance_to(a) < CEP_TOL
			and aims[1].distance_to(a) < CEP_TOL
			and aims[2].distance_to(b) < CEP_TOL
			and aims[3].distance_to(b) < CEP_TOL
		),
		"bombs 1-2 take A, 3-4 take B (%s; A %s, B %s)" % [aims, a, b]
	)
	for i in 2400:
		time += 0.05
		w.update(time)
		if w.gps_bombs.is_empty():
			break
	var hits: Array = range(4).map(
		func(k): return bursts[k].g.position().distance_to(aims[k]) if not bursts[k].is_empty() else INF
	)
	check(
		w.gps_bombs.is_empty() and hits.all(func(d): return d < 10.0),
		"each pair burst on its own target (misses %s m)" % [hits]
	)
