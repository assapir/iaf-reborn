# The F-15C Baz flown through a whole mission by the player's controls, with a picture of each phase (not a test):
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 BAZ_RUN=mission SHOT_DIR=<dir> -- --log-file <log> --path modern-iaf \
#     --resolution 1920x1080 --audio-driver Dummy -s ../modern-iaf/tests/_baz_mission_shot.gd
# BAZ_RUN=mission: from the Hangar to Training 7.1, two live drones:
#   the cold start by the card's switches, the tower by the radio menu, taxi, take-off, the A key's autopilot to the
#   area, the Eitam's bogey dope, an AIM-120 at the first drone, the gun and a Python 5 at the second, home, the ILS by
#   hand, the shelter, the shutdown, the debrief.
# BAZ_RUN=other: the same lesson with the Start engine key, the right engine off and lit again in the air, the gear by
#   its emergency handle, the hook into the cable, the pause menu, the debrief, the Hangar; then Scramble in the air
#   and out by the pause menu.
# Keys go through Input as the key table has them, switches by clicks, the stick, pedals and throttle as an axis moves
# them; time compression is the game's highest (×4) at most. Headless it flies the same without pictures (SHOT_DIR
# unset). SWEEP_KEEP: a folder the flight's recording is copied to.
extends "res://tests/_training_sweep.gd"

const JET := "f15c"
const APPROACH_KT := 240.0

var shot_dir := ""
var _n := 0
var _seen := {}  # the pictures _film took
var _next_note := 0.0
var _heard := 0  # radio.said's and sounds.played's entries printed
var _played := 0
var _chase_said := 0.0
var _base := -1  # the home base in the radio's list


func run() -> void:
	await require_data()
	var s := settings()
	fly_gd = load("res://flight/fly.gd")
	out = ""
	rotate_stick = 1.0
	shot_dir = OS.get_environment("SHOT_DIR")
	if shot_dir != "":
		DirAccess.make_dir_recursive_absolute(shot_dir)
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Kidon 1"
	s.language = "en"
	s.sim_jet = "f16i"
	process_frame.connect(_guard)
	if OS.get_environment("BAZ_RUN") == "other":
		await _other()
	else:
		await _mission()
	Engine.time_scale = 1.0


# --- the player's hands ---------------------------------------------------------------------------------------------


## Key-table record `i`'s key, pressed for `held` frames.
func _k(tv: Node, i: int, held := 2) -> void:
	Input.parse_input_event(record_key(tv.keys, i))
	Input.flush_buffered_events()
	await frames(held)
	Input.parse_input_event(record_key(tv.keys, i, false))
	Input.flush_buffered_events()
	await frames(1)


## A picture of the window with the head at `snap` (rad right, up; null: ahead).
func _pic(tv: Node, name: String, snap = null) -> void:
	if shot_dir == "" or DisplayServer.get_name() == "headless":
		return
	_n += 1
	var file := shot_dir.path_join("%02d_%s.png" % [_n, name])
	if tv == null:
		await frames(20)
		await save_shot(file)
		return
	var scale := Engine.time_scale
	Engine.time_scale = 1.0
	if snap != null or tv.views.snap != null:  # a switch's click leaves the head on it
		tv.views.snap = snap
		await frames(6)
	await save_shot(file)
	tv.views.snap = null
	Engine.time_scale = scale


## The cockpit all round, as a pilot looks: ahead, the panel, the consoles.
func _look(tv: Node, name: String) -> void:
	await _pic(tv, name + "_ahead")
	await _pic(tv, name + "_panel", Vector2(0.0, -0.45))
	await _pic(tv, name + "_left", Vector2(-0.9, -0.75))
	await _pic(tv, name + "_right", Vector2(0.9, -0.75))


func _outside(tv: Node, name: String) -> void:
	tv.views.snap = null
	await _k(tv, 83)  # F10
	await frames(20)
	await _pic(tv, name)
	await _k(tv, 73)  # F1


func _note(tv: Node, what: String) -> void:
	var st: Dictionary = tv.flight.state()
	print(
		(
			"BAZ %6.0f %s | %.0f ft %.0f kt hdg %.0f fuel %s"
			% [tv._sim_time, what, float(st.alt_ft), float(st.cas_kt), float(st.heading), st.get("fuel_lb", "?")]
		)
	)


func _said(tv: Node) -> void:
	if tv.addon.instructor != null:
		tv.addon.instructor.said.connect(func(c): print("BAZ %6.0f INSTRUCTOR %s" % [tv._sim_time, c]))


## No call but the pilot's own: the sweep's automatic ones off, its landing call by the menu.
func _radio(tv: Node) -> void:
	if _made.has("landing") or not _seen.has("home") or tv.radio.base_at(tv.radio._pos()) != _base:
		return  # home: its tower answers within its range
	if tv.addon.next_call() == "landing":
		_made["landing"] = tv._sim_time
		_press(tv, KEY_T, true)  # Ctrl + T, 1, its line (test_mvp.gd _call wants no bracket in the menu: this line has one)
		_press(tv, KEY_1)
		_press(tv, KEY_1 + tv.addon.shown.find("landing"))
		await _pic(tv, "tower_landing")
		await fly(tv, 0.5)
		_note(tv, "landing call: %s" % tv.radio.said[-2].template)


func _continue_panel(_tv: Node) -> void:
	pass


## Each frame: the time compression within the game's, the pictures of the moments that pass by themselves.
func _guard() -> void:
	Engine.time_scale = minf(Engine.time_scale, MAX_TIME_SCALE)
	var tv := _tv
	if tv == null or not is_instance_valid(tv) or tv.get("addon") == null or tv.flight == null:
		return
	if tv._sim_time > _next_note:
		_next_note = tv._sim_time + 60.0
		_note(tv, "-")
	if (tv.crashed or tv.fatal_hit) and not _seen.has("lost"):
		_seen["lost"] = true
		_note(tv, "LOST crashed %s hit %s" % [tv.crashed, tv.fatal_hit])
	while _heard < tv.radio.said.size():
		print("BAZ %6.0f SAID %s" % [tv._sim_time, String(tv.radio.said[_heard].get("text", ""))])
		_heard += 1
	while _played < tv.sounds.played.size():  # the voice warnings and tones, no clicks
		var snd := String(tv.sounds.played[_played])
		if not ("BUTTON" in snd or "key_o" in snd or "switch" in snd):
			print("BAZ %6.0f SOUND %s" % [tv._sim_time, snd])
		_played += 1
	var st: Dictionary = tv.flight.state()
	if st.on_ground and float(st.speed_kt) > 100.0 and not _seen.has("air"):
		_once(tv, "roll")
	if not st.on_ground and float(st.agl_ft if st.has("agl_ft") else 100.0) > 60.0 and not _seen.has("air"):
		_once(tv, "air")
	if _seen.has("final"):
		var at := _on_line(tv)
		if at.x < 1200.0:
			_once(tv, "short_final")
		if st.on_ground and float(st.speed_kt) < 110.0:
			_once(tv, "rollout")


func _once(tv: Node, name: String) -> void:
	if not _seen.has(name):
		_seen[name] = true
		_note(tv, name)
		_pic(tv, name)


## The autopilot off by its key.
func _take(tv: Node) -> void:
	for i in 3:
		if tv.autopilot.mode != 0:
			await _k(tv, 18)
	super(tv)


func _ap(tv: Node, mode: int) -> void:
	tv.scripted_stick = null
	tv.scripted_rudder = null
	for i in 3:
		if tv.autopilot.mode != mode:
			await _k(tv, 18)
	check(tv.autopilot.mode == mode, "the A key: the autopilot's mode %d" % mode)


# --- the front end --------------------------------------------------------------------------------------------------


func _fe() -> Node:
	change_scene_to_file("res://main.tscn")
	await frames(10)
	return current_scene


func _click_b(name: String) -> bool:
	var b: Button = current_scene.find_child(name, true, false)
	check(b != null and not b.disabled, "the front end's %s" % name)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await frames(5)
	return true


func _wait_flight() -> Node:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 240000:
		var tv: Node = current_scene
		if tv != null and tv.name == "TerrainView" and tv.get("flight") != null and not tv.waiting_for_ground:
			if tv.get("addon") != null and tv.addon.kneeboard != null:
				await frames(60)
				return tv
		await process_frame
	check(false, "the flight loaded")
	return null


## Out of the flight's end into the front end's debrief.
func _debrief(name: String, page := "debrief") -> void:
	_tv = null
	var t0 := Time.get_ticks_msec()
	while current_scene == null or current_scene.get("page") == null:
		if Time.get_ticks_msec() - t0 > 60000:
			check(false, "%s: the front end after the flight" % name)
			return
		await process_frame
	await frames(20)
	check(current_scene.page == page, "%s: back to the %s (%s)" % [name, page, current_scene.page])
	await _pic(null, name + "_debrief")


# --- the ground -----------------------------------------------------------------------------------------------------


func _parking_brake_off(tv: Node) -> void:
	if tv.flight.switch("parking_brake") != 0:
		await _k(tv, 208)
	check(tv.flight.switch("parking_brake") == 0, "the Parking brake key lets the jet go")


## From the spot to the climb: the taxi call, the taxi, BEFORE TAKEOFF at the hold, the line-up, the take-off.
func _out(tv: Node, card: bool) -> void:
	_note(tv, "taxi call: %s" % await _call(tv, "taxi"))
	if card:
		await _card_to(tv, ["before_taxi"])
	await _parking_brake_off(tv)
	var path := _taxi_path(JET, "From")
	_line_from(JET, path[-1])
	var hdg := _rwy.z
	tv.scripted_stick = Vector2.ZERO
	tv.brakes = false
	await _outside(tv, "taxi_outside")
	check(await _taxi(tv, path.slice(0, -1), hdg, false), "taxied to the holding point")
	await _pic(tv, "hold")
	if card:
		await _card_to(tv, ["before_takeoff"])
	elif tv.aircraft.canopy_open > 0.0:
		await _k(tv, 124)
		await fly(tv, 10.0)
	_note(tv, "line-up call: %s" % await _call(tv, "lineup"))
	check(await _taxi(tv, [path[-1]], hdg), "lined up")
	_note(tv, "take-off call: %s" % await _call(tv, "takeoff"))
	if tv.flaps == 0.0:
		await _k(tv, 19)
	await _look(tv, "lined_up")
	_note(tv, "rotate at %.0f kt" % _takeoff_technique(tv, JET))
	Engine.time_scale = 1.0
	await _climb_out(tv, path[-1], hdg)


## The roll and the climb (test_mvp.gd _roll without its take-off mission's end): gear and flaps by their keys.
func _climb_out(tv: Node, lineup: Vector2, hdg: float) -> void:
	var dir := Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)))
	tv.brakes = false
	tv.throttle = takeoff_throttle
	tv._throttle_event()
	var t0: float = tv._sim_time
	var up_at := INF
	var last := 0.0
	while tv._sim_time - t0 < 150.0 and not tv.crashed:
		var st: Dictionary = tv.flight.state()
		var w: Vector3 = tv.player_world()
		if st.on_ground:
			_drive_roll(tv, _bearing_err(tv, lineup + dir * ((Vector2(w.x, w.y) - lineup).dot(dir) + 300.0)))
			var rate := (float(st.pitch) - last) / maxf(tv.get_process_delta_time(), 0.001)
			var ease := clampf((ROTATE_PITCH - float(st.pitch) - rate * ROTATE_LEAD) / ROTATE_EASE_DEG, -0.5, 1.0)
			tv.scripted_stick = Vector2(0, ease if float(st.speed_kt) > rotate_kt else 0.0)
		else:
			if up_at == INF:
				up_at = tv._sim_time
				_note(tv, "airborne")
			tv.scripted_rudder = 0.0
			var pitch := clampf((ROTATE_PITCH - float(st.pitch)) * 0.1, -0.3, 0.5)
			tv.scripted_stick = Vector2(clampf(-float(st.roll) * 0.03, -0.5, 0.5), pitch)
			if tv._sim_time - up_at > 2.0 and tv.gear_down:
				await _k(tv, 20)
			if tv._sim_time - up_at > 6.0 and tv.flaps > 0.0:
				await _k(tv, 19)
			if tv._sim_time - up_at > 10.0:
				break
		last = float(st.pitch)
		await process_frame
	check(up_at < INF and not tv.crashed, "airborne")
	await _outside(tv, "climb_outside")


# --- the fight ------------------------------------------------------------------------------------------------------


## The drones alive, nearest first.
func _targets(tv: Node) -> Array:
	var me: Vector3 = tv.player_world()
	var l: Array = (
		tv
		. ai
		. pilots
		. map(func(p): return p.ent)
		. filter(func(e): return int(e.state) < 3 and String(e.name).begins_with("Drone"))
	)
	l.sort_custom(func(a, b): return me.distance_to(tv.ai.world_of(a)) < me.distance_to(tv.ai.world_of(b)))
	return l


## The Eitam on UHF 1 by the up-front keys, the microphone switch, and `id` picked on the menu's AWACS page.
func _eitam(tv: Node, id: String) -> void:
	await _k(tv, 157)  # Ctrl + 6
	await _k(tv, 165)  # UHF 1
	await _k(tv, 280)  # the microphone switch forward: the menu
	check(tv.addon.open, "the microphone switch opens the radio menu")
	tv.addon.key(_digit(tv.addon.shown.find("m:awacs") + 1))
	await frames(3)
	if not _seen.has("menu"):
		_seen["menu"] = true
		await _pic(tv, "awacs_menu")
	var i: int = tv.addon.shown.find(id)
	check(i >= 0, "the AWACS page lists %s (%s)" % [id, tv.addon.shown])
	tv.addon.key(_digit(i + 1))
	await frames(3)
	check("awacs:" + id in tv.addon.called, "the Eitam called: %s" % id)


func _digit(n: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = (KEY_0 + n) as Key
	e.physical_keycode = e.keycode
	e.pressed = true
	return e


## One frame of flying at world point `p`, `kt` calibrated; the nose, not the path, on it when `nose`.
func _at(tv: Node, p: Vector3, kt: float, nose := false) -> void:
	var w: Vector3 = tv.player_world()
	var flat := Vector2(p.x - w.x, p.y - w.y)
	var hdg := rad_to_deg(atan2(flat.x, flat.y))
	var el := atan2(p.z - w.z, flat.length())
	var st: Dictionary = tv.flight.state()
	var cas := float(st.cas_kt)
	var up := p.z - w.z > 200.0 and cas > 380.0  # climbs on the burners at the speed it has
	_hand(tv, hdg, clampf(sin(el) * float(st.speed), -60.0, 60.0), minf(kt, cas) if up else kt, 60.0)
	if kt - cas > 25.0:
		tv.throttle = 1.0  # the afterburners, to catch it
	if nose:
		var off := wrapf(hdg - float(st.heading), -180.0, 180.0)
		tv.scripted_stick.x = clampf((clampf(off * 15.0, -70.0, 70.0) - float(st.roll)) * 0.03, -0.5, 0.5)
		tv.scripted_stick.y = clampf((rad_to_deg(el) - float(st.pitch)) * 0.15 + 0.02, -0.3, 0.4)


## Locks drone `e` as the pilot does: Enter steps the target, "/" locks it; flying at it meanwhile. `kt` 0: behind it,
## by the radar's ACM scan.
func _lock(tv: Node, e: Dictionary, kt: float, limit: float, at: Callable) -> bool:
	var r = tv.weapons.radar
	var t0: float = tv._sim_time
	var next := t0
	while tv._sim_time - t0 < limit and not tv.crashed:
		var on := String(r.locked().get("key", "")) if r.has_lock() else ""
		if on == String(e.key):
			return true
		if tv._sim_time > next:
			next = tv._sim_time + 2.0
			if kt <= 0.0 and on == "":  # close behind it: Q to the ACM scan, which locks by itself
				if r.mode != r.ACM:
					await _k(tv, 56)
			elif on != "":
				_k(tv, 133)
			else:
				_k(tv, 58)
				await frames(8)
				_k(tv, 132)
		if kt > 0.0:
			_at(tv, at.call(), kt)
		else:
			_chase(tv, e, 1500.0)
		await process_frame
	return false


## One frame of pure pursuit of drone `e`: at it, its speed and a little more until `gap` metres are left.
func _chase(tv: Node, e: Dictionary, gap: float) -> void:
	var p: Vector3 = tv.ai.world_of(e)
	var d: float = tv.player_world().distance_to(p)
	_at(tv, p, _pace(tv, e, gap))
	if tv._sim_time > _chase_said:
		_chase_said = tv._sim_time + 15.0
		_note(
			tv,
			(
				"chase %.0f m, radar %d, it is %.0f m above, going %.0f"
				% [d, tv.weapons.radar.mode, p.z - tv.player_world().z, _vel(tv, e).length()]
			)
		)


## The calibrated speed that closes to `gap` metres behind drone `e` and stays there.
func _pace(tv: Node, e: Dictionary, gap: float) -> float:
	var st: Dictionary = tv.flight.state()
	var d: float = tv.player_world().distance_to(tv.ai.world_of(e))
	var ms := _vel(tv, e).length() + clampf((d - gap) * 0.05, -30.0, 90.0)
	return ms * float(st.cas_kt) / maxf(float(st.speed), 1.0)


## Whether the jet is within `m` metres of drone `e`, behind it with it ahead.
func _behind(tv: Node, e: Dictionary, m: float) -> bool:
	var to: Vector3 = tv.ai.world_of(e) - tv.player_world()
	return to.length() < m and (tv.weapons.own().fwd as Vector3).angle_to(to) < 0.3 and _vel(tv, e).angle_to(to) < 0.6


func _fight(tv: Node) -> void:
	var w = tv.weapons
	var r = w.radar
	tv.views.snap = null  # the eyes ahead: the last switch's click left the head on it
	await _k(tv, 125)  # Shift + A
	check(w.master_arm, "MASTER ARM at ARM")
	# The first drone: the AIM-120.
	await _k(tv, 178)  # Shift + V
	await _eitam(tv, "bogey_dope")
	await _take(tv)
	var e: Dictionary = _targets(tv)[0]
	var pos := func() -> Vector3: return tv.ai.world_of(e)
	_note(
		tv,
		(
			"drone 1 at %.0f km; %s, radar mode %s"
			% [tv.player_world().distance_to(pos.call()) / 1000.0, w.stores.current_name(), r.mode]
		)
	)
	if int(r.mode) < 2:
		await _k(tv, 56)
	check(w.stores.current_name() == "AIM-120", "the weapon switch forward: AIM-120 (%s)" % w.stores.current_name())
	check(await _lock(tv, e, 420.0, 400.0, pos), "the first drone locked")
	Engine.time_scale = 2.0
	_note(tv, "locked at %.0f km" % (float(r.locked().get("dist", 0.0)) / 1000.0))
	await _pic(tv, "amraam_lock")
	await _pic(tv, "amraam_lock_panel", Vector2(0.0, -0.45))
	check(await _shoot(tv, e, pos, 420.0, 900.0), "SHOOT: the AIM-120 away")
	await _pic(tv, "amraam_away")
	if not await _dead(tv, e, pos, 420.0, 60.0):
		check(await _shoot(tv, e, pos, 420.0, 300.0), "SHOOT: a second AIM-120 away")
		await _dead(tv, e, pos, 420.0, 60.0)
	check(int(e.state) >= 3, "the first drone down")
	# The second: the gun, then the Python 5.
	await _pic(tv, "splash_one")
	if _targets(tv).is_empty():
		return
	await _eitam(tv, "bogey_dope")
	e = _targets(tv)[0]
	pos = func() -> Vector3: return tv.ai.world_of(e)  # a lambda holds the drone it was made with
	_note(tv, "drone 2 at %.0f km" % (tv.player_world().distance_to(pos.call()) / 1000.0))
	Engine.time_scale = 2.0
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 600.0 and not tv.crashed:
		_chase(tv, e, 1500.0)
		if _behind(tv, e, 2500.0):
			break
		await _tick(tv)
	_note(tv, "close to drone 2, it flies %.0f m/s" % _vel(tv, e).length())
	Engine.time_scale = 1.0
	await _k(tv, 265)  # Alt + F1
	check(await _lock(tv, e, 0.0, 120.0, pos), "the second drone locked")
	await _gun(tv, e)
	if int(e.state) >= 3:
		return
	await _k(tv, 177)  # V
	check(
		w.stores.current_name() == "PYTH-5", "the weapon switch to the centre: Python 5 (%s)" % w.stores.current_name()
	)
	if not r.has_lock():
		await _lock(tv, e, 0.0, 60.0, pos)
	await _k(tv, 224)  # uncage
	await _pic(tv, "python_lock")
	check(await _shoot(tv, e, pos, 380.0, 240.0), "SHOOT: the Python 5 away")
	await _pic(tv, "python_away")
	check(await _dead(tv, e, pos, 380.0, 40.0), "the second drone down")
	await _pic(tv, "splash_two")


func _vel(_tv: Node, e: Dictionary) -> Vector3:
	var v = e.get("vel")
	return v if v is Vector3 and v.length() > 1.0 else Vector3(0, 1, 0)


## Closes on the locked drone until the HUD's shoot cue, then Space; the radar missile's steering dot flown into its
## circle.
func _shoot(tv: Node, e: Dictionary, pos: Callable, kt: float, limit: float) -> bool:
	var w = tv.weapons
	var t0: float = tv._sim_time
	var held := 0.0
	var said := 0.0
	while tv._sim_time - t0 < limit and not tv.crashed and int(e.state) < 3:
		var wp: Dictionary = tv.cockpit.weapons
		var mrm: bool = wp.get("mrm_point") is Vector3
		var p: Vector3 = wp.mrm_point if mrm else pos.call()
		var dist := float(w.radar.locked().get("dist", INF))
		var dlz: Array = tv.cockpit.radar.get("dlz", [0.0])
		var away: float = tv.player_world().distance_to(pos.call())
		# Well inside the range the HUD allows: a drone turns away; the Python not so close that its burst is ours.
		var near: bool = away > 1300.0
		if mrm:
			near = dist < minf(0.8 * float(dlz[0] if not dlz.is_empty() else 0.0), 18000.0)
			var los: Vector3 = (pos.call() - tv.player_world()).normalized()
			kt = 480.0 if away > 8000.0 and _vel(tv, e).dot(los) > 0.0 else 420.0  # it flies away: after it
			if not tv.cockpit.hud.real_mrm_inside():
				p = pos.call()
		if DisplayServer.get_name() == "headless":  # no frame drawn: the HUD laid out, as SHOOT reads its circle
			tv.cockpit.hud._real_frame = -1
			tv.cockpit.hud.real_hud_prims()
		if mrm:
			_at(tv, p, kt, near)  # in range: the nose on it, the dot in the circle
		else:
			_chase(tv, e, 2200.0)
		if not mrm and String(w.stores.current_name()) == "AIM-120" and not w.radar.has_lock():
			await _lock(tv, e, kt if away > 15000.0 else 0.0, 60.0, pos)
		held = held + tv.get_process_delta_time() if near and bool(wp.get("shoot", false)) else 0.0
		if tv._sim_time > said:
			said = tv._sim_time + 10.0
			_note(
				tv,
				(
					"closing %.1f km dlz %s shoot %s inside %s aa %s off %s hudmode %s"
					% [
						dist / 1000.0,
						dlz,
						wp.get("shoot"),
						tv.cockpit.hud.real_mrm_inside(),
						w.radar.aa,
						w.IrSeeker.screen_offset(w.own(), p),
						w.hud_mode
					]
				)
			)
		if held > 1.0:
			var n: int = w.missiles.size()
			await _pic(tv, "shoot_%s" % String(w.stores.current_name()).to_lower())
			await _k(tv, 69, 6)
			for i in 60:
				if w.missiles.size() > n:
					_note(tv, "fired at %.1f km" % (tv.player_world().distance_to(pos.call()) / 1000.0))
					return true
				_at(tv, p, kt)
				await process_frame
			held = 0.0
		await process_frame
	return false


func _dead(tv: Node, e: Dictionary, pos: Callable, kt: float, limit: float) -> bool:
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < limit and int(e.state) < 3 and not tv.crashed:
		_at(tv, pos.call(), kt)
		await process_frame
	_note(tv, "target state %d" % int(e.state))
	return int(e.state) >= 3


## The gun on the drone ahead: from 2 km in to 700 m on its tail, a burst of a second with the pipper on it.
func _gun(tv: Node, e: Dictionary) -> void:
	var w = tv.weapons
	var t0: float = tv._sim_time
	var rounds: int = w.stores.displayed(9)
	var on := 0.0
	while tv._sim_time - t0 < 300.0 and not tv.crashed and int(e.state) < 3:
		var p: Vector3 = tv.ai.world_of(e)
		var v := _vel(tv, e)
		var me: Vector3 = tv.player_world()
		var d := me.distance_to(p)
		var lead: Vector3 = w.gun.lead_point(me, w.own().vel, p, v) if d < 1300.0 else p
		_chase(tv, e, 650.0)
		if d < 1300.0:
			_at(tv, lead, _pace(tv, e, 650.0), true)
		var off := rad_to_deg((w.own().fwd as Vector3).angle_to(lead - me))
		on = on + tv.get_process_delta_time() if d < 900.0 and off < 0.9 else 0.0
		if tv._sim_time - t0 > 200.0 and d < 1500.0 and off < 5.0 or on > 0.4:
			await _pic(tv, "gun")
			await _k(tv, 64, 30)
			await fly(tv, 1.0)
			_note(
				tv,
				(
					"gun: %d rounds at %.0f m, %.1f deg off, state %d"
					% [rounds - w.stores.displayed(9), d, off, int(e.state)]
				)
			)
			break
		await process_frame
	check(w.stores.displayed(9) < rounds, "the gun fires")


# --- home -----------------------------------------------------------------------------------------------------------


## The ILS flown by hand to a stop, from the autopilot's way home.
func _home_ils(tv: Node, route := true) -> void:
	if route:
		await _route_by_hand(tv)
		var t0: float = tv._sim_time
		while not tv.addon.card.phase_ok() and tv._sim_time - t0 < 150.0:  # the card's approach: below 3,000 ft
			_hand(tv, _rwy.z, -12.0, 240.0)
			await _tick(tv)
		await _ap(tv, 1)  # the gear and the flaps come on the ILS
		check(tv.addon.card.phase_ok(), "the card at BEFORE LANDING")
		if tv.addon.card.phase_ok():
			await _fly_card(tv, func(it): return not it.id in ["gear_down_ldg", "flaps_ldg"])
		await _take(tv)
	else:
		await _to_final(tv)
	Engine.time_scale = 1.0
	_seen["final"] = true
	await _pic(tv, "ils_start")
	await _ils(tv)
	check(not tv.crashed and tv.flight.state().on_ground, "landed and stopped")
	_note(tv, "stopped, %.0f m past the line-up" % -_on_line(tv).x)


## From the downwind straight to 18 km before the runway on its line, at 3,000 ft.
func _to_final(tv: Node) -> void:
	await _take(tv)
	Engine.time_scale = TIME_SCALE
	var dir := Vector2(sin(deg_to_rad(_rwy.z)), cos(deg_to_rad(_rwy.z)))
	var gate := Vector2(_rwy.x, _rwy.y) - dir * 18000.0
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 600.0 and not tv.crashed:
		var w: Vector3 = tv.player_world()
		if gate.distance_to(Vector2(w.x, w.y)) < 2000.0:
			return
		_hand(tv, rad_to_deg(atan2(gate.x - w.x, gate.y - w.y)), clampf((_elev + 900.0 - w.z) * 0.1, -8.0, 8.0), 220.0)
		await _tick(tv)


func _route_by_hand(tv: Node, how := "") -> void:
	await _take(tv)
	await super(tv, how)


## Training 7.1 from the Hangar, by the front end's buttons.
func _lesson() -> Node:
	current_scene.show_page("missions")
	await frames(5)
	for b in ["Section_training", "Phase7", "Lesson1"]:
		if not await _click_b(b):
			return null
	await _pic(null, "briefing")
	if not await _click_b("Fly"):
		return null
	var tv := await _wait_flight()
	if tv != null:
		_tv = tv
		_key = "air_to_air.drone"
		_said(tv)
	return tv


func _mission() -> void:
	await _fe()
	await _click_b("baz")
	await _pic(null, "hangar")
	var tv := await _lesson()
	if tv == null:
		return
	var spot: Vector3 = tv.player_world()
	check(String(tv.player.get("plane", "")) == JET, "in the Baz")
	await _look(tv, "cold")
	await _outside(tv, "cold_outside")
	await _k(tv, 118)
	await frames(40)
	await _pic(tv, "kneeboard")
	await _k(tv, 118)
	Engine.time_scale = TIME_SCALE
	_note(tv, "start-up call: %s" % await _call(tv, "startup"))
	_base = tv.radio.base_at(tv.radio._pos())
	check(_base >= 0, "the home tower in range on the ground")
	await _card_to(tv, ["before_start"])
	await _look(tv, "before_start")
	await _card_to(tv, ["start"])
	await _look(tv, "engines_on")
	await _card_to(tv, ["after_start"])
	await _until(tv, func(): return tv.flight.state().engine_on and tv.flight.state().avionics, 300.0)
	await _look(tv, "after_start")
	await _out(tv, true)
	await _ap(tv, 2)
	Engine.time_scale = MAX_TIME_SCALE
	await _card_to(tv, ["after_takeoff"])
	await _look(tv, "cruise")
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 1500.0 and not tv.crashed:
		var l := _targets(tv)
		if tv.cockpit.current_waypoint >= 1 and tv.player_world().distance_to(tv.ai.world_of(l[0])) < 75000.0:
			break
		await _tick(tv)
	await _fight(tv)
	if tv.crashed:
		return
	await _k(tv, 125)
	check(not tv.weapons.master_arm, "MASTER ARM at SAFE")
	await _k(tv, 156)  # UHF 1 back on the tower, 5
	await _k(tv, 165)
	_seen["home"] = true
	while tv.cockpit.current_waypoint < tv.route.size() - 1:
		await _k(tv, 39)
	await _ap(tv, 2)
	Engine.time_scale = MAX_TIME_SCALE
	for i in 3:
		if tv.cockpit.steering() == "ILS-N":
			break
		await _click_control(tv, "BAZ_STEER_MODE")
	check(tv.cockpit.steering() == "ILS-N", "the steering knob at ILS/NAV")
	await _pic(tv, "way_home")
	var last: Vector2 = tv.route[-1].world
	t0 = tv._sim_time
	while tv._sim_time - t0 < 1500.0 and not tv.crashed:
		var p: Vector3 = tv.player_world()
		if Vector2(p.x, p.y).distance_to(last) < 4000.0:
			break
		await _tick(tv)
	await _home_ils(tv)
	if tv.crashed or not tv.flight.state().on_ground:
		return
	await _look(tv, "landed")
	Engine.time_scale = TIME_SCALE
	await _park(tv, _taxi_path(JET, "To"), Vector2(spot.x, spot.y), "f15c")
	_note(tv, "result %s" % [tv.addon.result])
	check(bool(tv.addon.result.get("pass", false)), "the lesson passed %s" % [tv.addon.result.get("reasons")])
	_keep(tv)
	t0 = Time.get_ticks_msec()
	while tv.fe_overlay == null and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	await _pic(null, "accomplished")
	if tv.fe_overlay == null:
		check(false, "the accomplished panel")
		return
	tv.fe_overlay.find_child("Continue", true, false).pressed.emit()
	await frames(10)
	await _look(tv, "shut_down")
	await _end_by_pause(tv, "mission")


func _keep(tv: Node) -> void:
	print("BAZ grades %s" % _graded(tv, "f15c_" + _key))


# --- in another order -----------------------------------------------------------------------------------------------


func _esc() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(5)


func _scramble(start: String) -> Node:
	seed(7)
	current_scene.show_page("hangar")
	await frames(5)
	await _click_b("baz")
	current_scene.show_page("missions")
	await frames(5)
	await _click_b("Section_fly_now")
	var fc: Dictionary = settings().free_combat
	fc.flight = 1
	fc.start = start
	settings().free_combat = fc
	current_scene.show_page("free")
	await _pic(null, "scramble_" + start)
	await _click_b("Fly")
	var tv := await _wait_flight()
	_tv = tv
	_heard = 0
	_played = 0
	_next_note = 0.0
	_key = "scramble_" + start
	if tv != null:
		_said(tv)
	return tv


## The pause menu by Leave mission, then by Esc with a picture, then End the flight.
func _end_by_pause(tv: Node, name: String, page := "debrief") -> void:
	await _k(tv, 1)
	await frames(5)
	check(tv.fe_overlay != null and paused, "%s: Leave mission opens the pause menu" % name)
	tv.fe_overlay.find_child("Resume", true, false).pressed.emit()
	await frames(5)
	await _esc()
	check(tv.fe_overlay != null and paused, "%s: Esc opens the pause menu" % name)
	await _pic(null, name + "_pause")
	if tv.fe_overlay == null:
		return
	tv.fe_overlay.find_child("Resume", true, false).pressed.emit()
	await frames(5)
	check(tv.fe_overlay == null and not paused, "%s: Resume" % name)
	await _esc()
	tv.fe_overlay.find_child("EndFlight", true, false).pressed.emit()
	await _debrief(name, page)


func _other() -> void:
	await _fe()
	await _click_b("baz")
	var tv := await _lesson()
	if tv == null:
		return
	Engine.time_scale = TIME_SCALE
	_note(tv, "start-up call: %s" % await _call(tv, "startup"))
	_base = tv.radio.base_at(tv.radio._pos())
	check(_base >= 0, "the home tower in range on the ground")
	await _k(tv, 117)  # Ctrl + E
	check(
		await _until(tv, func(): return tv.flight.state().engine_on and tv.flight.state().avionics, 400.0),
		"the Start engine key: the engines and the avionics"
	)
	await _look(tv, "auto_start")
	await _out(tv, false)
	if tv.crashed:
		return
	# The right engine off in the air and lit again, on the autopilot's level mode.
	await _take(tv)
	var hdg := float(tv.flight.state().heading)
	while _on_line(tv).z < 1500.0 and not tv.crashed:
		_hand(tv, hdg, 15.0, 300.0)
		await process_frame
	await _ap(tv, 1)
	Engine.time_scale = 1.0
	await _k(tv, 301)
	await fly(tv, 5.0)
	if tv.flight.switch("throttle_r") != 0:  # after the Start engine key the first press does nothing (start.rs fuel_on)
		print("BAZ FAULT the right throttle key took two presses")
		await _k(tv, 301)
	_note(
		tv,
		(
			"throttles %s %s, rpm %.2f, engines %s, phase %s"
			% [
				tv.flight.switch("throttle_l"),
				tv.flight.switch("throttle_r"),
				float(tv.flight.state().rpm),
				tv.flight.state().get("engines"),
				tv.flight.state().get("start_phase")
			]
		)
	)
	check(await _until(tv, func(): return float(tv.flight.state().rpm) < 0.45, 60.0), "the right engine off")
	await _pic(tv, "engine_off_panel", Vector2(0.0, -0.45))
	await _k(tv, 299)
	check(
		await _until(tv, func(): return String(tv.flight.state().get("start_phase", "")) == "running", 120.0),
		"the right engine lit in the air (%s)" % tv.flight.state().get("start_phase")
	)
	await _k(tv, 299)
	_note(tv, "relit")
	await _take(tv)
	var t0: float = tv._sim_time
	Engine.time_scale = TIME_SCALE
	while tv._sim_time - t0 < 900.0 and not tv.crashed:  # the downwind
		var at := _on_line(tv)
		if at.x > 9000.0:
			break
		var h := _rwy.z + 180.0 + clampf((at.y + 5500.0) * 0.02, -90.0, 90.0)
		_hand(tv, h, clampf((700.0 - at.z) * 0.1, -10.0, 8.0), 230.0)
		await _tick(tv)
	Engine.time_scale = 1.0
	_seen["home"] = true
	await _ap(tv, 1)  # the emergency handle and the hook by clicks, the autopilot level
	await _click_control(tv, "ALT_GEAR", false)
	check(
		await _until(tv, func(): return float(tv.flight.state().gear) < 0.01, 30.0),
		"the emergency handle lowers the gear"
	)
	await _click_control(tv, "HOOK")
	await fly(tv, 10.0)
	await _look(tv, "emergency_gear")
	await _outside(tv, "hook_outside")
	await _home_ils(tv, false)
	await _look(tv, "in_the_cable")
	await _outside(tv, "cable_outside")
	_keep(tv)
	await _end_by_pause(tv, "other")
	current_scene.show_page("hangar")
	await _pic(null, "back_in_hangar")
	tv = await _scramble("air")
	if tv == null:
		return
	await fly(tv, 20.0)
	await _look(tv, "air_start")
	await _end_by_pause(tv, "air", "hangar")  # a Scramble has no debrief
	current_scene.show_page("hangar")
	await frames(10)
	check(current_scene.page == "hangar", "back in the Hangar")
