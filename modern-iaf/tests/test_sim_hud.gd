# The F-16s' Real HUD in the sim against reborn's (avionics-plan.md G2; the user, 17 Nov: "no x on pull up?!"), on the
# weapons range (the Sufa's, then the Barak's: base.gd sim_f16s), powered by the avionics key:
#   - an A-A missile's lock on Drone 1 inside Rmin: the break X steady; back inside the DLZ: none;
#   - a 45° dive from 6,000 ft over the ground: the GAAF break X (flashing) from the radar altitude;
#   - the same dive with RDR ALT off: no radar altitude, no break X;
#   - every state: the sim's frame is reborn's F-16 Real HUD (real_hud/f16.rs) from the same inputs with the HUD panel
#     at its default (cockpit.gd hud_panel; the panel adds only its switches' and the UFC's cues).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_hud.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## reborn's F-16 cockpit, the key of its Real HUD (Settings.cockpit_folder "f16").
const REBORN_F16 := "converted/cockpits/f16"

var tv: Node
var w
var hud


func run() -> void:
	await require_data()
	for unit in sim_f16s():
		print("-- %s" % unit)
		await _jet(unit, sim_f16s()[unit])


func _jet(unit: String, base: String) -> void:
	var s := settings()
	var id := sim_mission(base + "_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-hud", false).get_current_dir()
	tv.addon.result = {"pass": true}
	w = tv.weapons
	hud = tv.cockpit.hud
	check(s.hud_style == "real", "%s: the Real HUD" % unit)
	tv._command([200, 0, 0])  # Start engine
	for i in 120:
		if int(tv.cockpit.power) == 2:
			break
		await fly(tv, 1.0)
	tv._command([213, 0, 0])  # the avionics key: the FCR and RDR ALT with the four AVIONIC POWER switches
	await fly(tv, 4.0)
	check(tv.cockpit.up("fcr") and tv.cockpit.up("rdr_alt"), "%s: FCR and RDR ALT powered" % unit)
	await _rmin(unit)
	await _dive(unit, true)
	await _dive(unit, false)
	tv.queue_free()
	await frames(5)


## The jet restarted airborne at scene `pos` with scene velocity `vel`, heading `hdg`.
func _put(pos: Vector3, vel: Vector3, hdg: float) -> void:
	tv.rig.position = pos
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), vel, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85


## `dist` m behind the drone at its speed and heading.
func _behind(d, dist: float) -> void:
	var st: Dictionary = d.state()
	_put(st.position - st.velocity.normalized() * dist, st.velocity, float(st.heading))


## This frame's Real HUD.
func _frame() -> Dictionary:
	hud._real_frame = -1
	return hud.real_hud_prims()


## The break X's two diagonals in `fr`'s field: lines across 0.4 of the field's smaller side both ways (the X is 0.6).
func _x(fr: Dictionary) -> bool:
	var f: Rect2 = hud._field()
	var m := 0.4 * minf(f.size.x, f.size.y)
	var n := 0
	for p in fr.get("field", []):
		if p.get("k", "") == "line" and absf(p.a.x - p.b.x) > m and absf(p.a.y - p.b.y) > m:
			n += 1
	return n >= 2


## This frame of the sim's is reborn's from the same inputs with the HUD panel at its default.
func _same_as_reborn(what: String) -> void:
	var fr := _frame()
	var i: Dictionary = hud._real_in.duplicate(true)
	i.cockpit = REBORN_F16
	i.panel = {}
	var r: Dictionary = hud.real_frame(hud._field(), i)
	check(
		str(r.get("field")) == str(fr.get("field")) and str(r.get("outer")) == str(fr.get("outer")),
		(
			"%s: the frame is reborn's F-16 Real HUD's (%d / %d field, %d / %d outer)"
			% [
				what,
				fr.get("field", []).size(),
				r.get("field", []).size(),
				fr.get("outer", []).size(),
				r.get("outer", []).size()
			]
		)
	)


func _rmin(unit: String) -> void:
	var d1 = tv.ai.pilots.filter(func(p): return String(p.ent.name).begins_with("Drone 1"))[0]
	_behind(d1, 6000.0)
	await fly(tv, 1.0)
	w.radar.lock_key(String(d1.ent.key))
	w.radar.lock_key(String(d1.ent.key))
	for i in 8:  # the A-A key round to a missile (the range's loading: AIM-9s and the gun)
		if w.hud_mode in [1, 2]:
			break
		tv._press([62, 0, 0])
		await frames(1)
	await fly(tv, 1.5)
	var dlz: Array = tv.cockpit.radar.get("dlz", [])
	check(
		w.radar.has_lock() and w.hud_mode in [1, 2] and dlz.size() == 2,
		"%s: Drone 1 locked, an A-A missile (mode %d, DLZ %s)" % [unit, w.hud_mode, dlz]
	)
	if dlz.size() != 2:
		return
	_behind(d1, float(dlz[1]) * 0.5)
	await fly(tv, 0.5)
	var fr := _frame()
	await fly(tv, 0.25)  # a flashing X would be off in one of the two frames
	check(
		w.radar.has_lock() and _x(fr) and _x(_frame()),
		"%s: the lock inside Rmin (%.0f m): the break X, steady" % [unit, dlz[1]]
	)
	_same_as_reborn("%s inside Rmin" % unit)
	_behind(d1, (float(dlz[0]) + float(dlz[1])) * 0.5)
	await fly(tv, 0.5)
	fr = _frame()
	check(w.radar.has_lock() and not _x(fr), "%s: the lock inside the DLZ: no break X" % unit)
	_same_as_reborn("%s inside the DLZ" % unit)
	w.nav_key(0)  # NAV (no Rmin outside the A-A missile modes) and the lock dropped: the dives' X is the GAAF's
	w.radar_event(0x31)


## A 45° dive from 6,000 ft over the ground, held by the scripted stick, to 600 ft: the GAAF break X with the radar
## altitude (`rdr_alt`), none without it.
func _dive(unit: String, rdr_alt: bool) -> void:
	var o: Dictionary = w.own()
	var g = tv.mission_ground(o.pos)
	var ground := float(g if g != null else 0.0)
	_put(tv.world_to_scene(Vector3(o.pos.x, o.pos.y, ground + 1830.0)), Vector3(0, 0, -215), 0.0)
	tv.throttle = 0.6
	if not rdr_alt:
		tv._command([219, -1, 5])  # SNSR PWR's RDR ALT off (after the restart, which starts the jet hot)
		await frames(2)
		check(not tv.cockpit.up("rdr_alt"), "%s: RDR ALT off" % unit)
	var seen := false
	var agl_in := false
	var compared := false
	var low := 1e9
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 40.0:
		var st: Dictionary = tv.flight.state()
		tv.scripted_stick = Vector2(0.0, clampf((-45.0 - float(st.pitch)) * 0.05, -0.4, 0.5))
		await process_frame
		var fr := _frame()
		agl_in = agl_in or hud._real_in.get("agl_ft") != null
		var h: float = (w.own().pos.z - ground) / 0.3048
		low = minf(low, h)
		if _x(fr):
			seen = true
			if not compared:
				compared = true
				_same_as_reborn("%s in the dive" % unit)
		if h < 600.0 or (rdr_alt and seen):
			break
	tv.scripted_stick = null
	if rdr_alt:
		check(agl_in and seen, "%s: a 45° dive with RDR ALT on: the GAAF break X (down to %.0f ft)" % [unit, low])
	else:
		check(not agl_in and not seen, "%s: RDR ALT off: no radar altitude, no break X (down to %.0f ft)" % [unit, low])
		_same_as_reborn("%s, RDR ALT off" % unit)
	# Level again, high, for what follows.
	_put(tv.world_to_scene(Vector3(o.pos.x, o.pos.y, ground + 3000.0)), Vector3(0, 0, -215), 0.0)
	await fly(tv, 0.5)
