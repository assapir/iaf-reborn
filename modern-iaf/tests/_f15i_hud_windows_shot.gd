# Dev helper (not run by tools/test.sh): the F-15I's HUD windows (docs/real-hud.md "F-15E"), in a real render, the
# Ra'am's Scramble air start with a GBU-28. Pictures (SHOT_OUT), the cockpit's own view: a15_carets.png (the TF bank
# limit carets), a15_tf.png (among hills, where a turn obstacle shows), a16_in_cmd.png (the HUD in command, ground
# speed selected), a17_caged.png (the velocity vector caged in a crosswind, with its ghost), a23_laser.png (A-G, a
# point designated and the laser firing), a15_flyup.png (manual TF's fly-up legend), a15_right.png (window 15: the
# right turn's OBST), a15_auto.png (automatic TF's pitch command bar),
# a15_limit.png (LIMIT / NO TER at a high angle of attack), a16_ins.png (window 16: the INS aligning in flight).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1485x1041 --path modern-iaf -s ../modern-iaf/tests/_f15i_hud_windows_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node


## The F-15I's jet, level at `agl` m over the ground, heading `heading` (deg), at `at` (Godot frame), at `speed` m/s.
func _put(at: Vector3, heading: float, agl: float, speed := 247.0) -> void:
	var m: Vector3 = tv.weapons.to_world(at)
	var g = tv.mission_ground(Vector3(m.x, m.y, 0.0))
	var pos := at + Vector3(0, float(g if g != null else 0.0) + agl - m.z, 0)
	var h := deg_to_rad(heading)
	var vel := Vector3(sin(h), 0, -cos(h)) * speed
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, heading), vel, airborne_flags())
	tv.gear_down = false
	tv.flight.set_no_crashes(true)  # flight.start makes a new aircraft


## `_put` at a world position (east, north).
func _put_w(at: Vector3, heading: float, agl: float, speed := 247.0) -> void:
	_put(tv.world_to_scene(Vector3(at.x, at.y, 0.0)), heading, agl, speed)


func run() -> void:
	await require_data()
	var s := settings()
	s.show_info = false
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.no_crashes = true  # the obstacle search puts the jet among hills
	s.mpd_frame = true
	s.language = "en"
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", '{"5": "gbu-28"}')
	var id := sim_mission("hatzerim_free")
	var fc := {
		"flight": 2,
		"area": "desert",
		"home": "Hatzerim",
		"seed": 7,
		"start_min": 600,
		"year": 2026,
		"start_day": 300,
		"start": "air"
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	var c: Control = tv.cockpit
	var w = tv.weapons
	var start: Dictionary = tv.flight.state()
	_put(start.position, start.heading, 1500.0)
	await ground_streamed(tv, 30000, 10)
	var home: Vector3 = w.to_world(start.position)

	# A16: the HUD in command (castle pressed, then forward), DATA 1 PB4: the ground speed.
	c.dms(4)
	c.dms(0)
	await frames(2)
	if String(c.ufc.state().f15_page) != "DATA 1":
		tv._command([250, 18, 0])  # DATA
	tv._command([250, 34, 0])  # PB4
	await fly(tv, 1.5)
	check(int(c.ufc_state.get("f15_speed", 0)) == 2 and c.hud_panel_input().get("in_cmd", false), "A16: G, IN CMD")
	print("A16 ", c.hud_panel_input(), " speed ", c.ufc_state.get("f15_speed"))
	await _shot(dir, "a16_in_cmd")

	# A17: a 22 kt crosswind, the laser key cages the velocity vector.
	_put(start.position, start.heading, 1500.0)
	tv.flight.set_wind(22.0, fposmod(float(start.heading) + 90.0, 360.0))
	tv._command([98, 0, 0])
	await fly(tv, 0.2)
	w.laser_button()
	await fly(tv, 3.0)
	var st: Dictionary = tv.flight.state()
	var track := rad_to_deg(atan2(st.velocity.x, -st.velocity.z))
	print("A17 drift ", angle_difference(deg_to_rad(st.heading), deg_to_rad(track)) * 180.0 / PI)
	check(w.hud_mode == 0 and c.vv_caged and not w.eo.laser, "A17: caged in NAV")
	print("A17 caged ", c.vv_caged, " laser ", w.eo.laser)
	await _shot(dir, "a17_caged", func(): return fmod(float(c.state.get("time", 0.0)) * 4.0, 2.0) < 1.0)
	w.laser_button()
	tv.flight.set_wind(0.0, 0.0)

	# A23: A-G, the GBU-28, the pod's FLIR on a point designated ahead and the laser fired.
	_put(start.position, start.heading, 22.0)
	await fly(tv, 0.5)
	for k in 6:
		if w.hud_mode >= 4 and w.stores.current_type() == 650:
			break
		w.select_ag()
		await fly(tv, 0.2)
	var o: Dictionary = w.own()
	var ahead := Vector3(o.fwd.x, o.fwd.y, 0.0).normalized()
	var p: Vector3 = o.pos + ahead * 5000.0
	var g = tv.mission_ground(Vector3(p.x, p.y, 0.0))
	p.z = float(g if g != null else 0.0)
	w.radar.designate(p.x, p.y, p.z, w.now)
	w._eo_start(2)
	await fly(tv, 0.3)
	w.eo.start(2, true, p, w.now)  # the pod on the point
	await fly(tv, 0.3)
	w.mfd_event(0x6a)
	await fly(tv, 0.3)
	print(
		"A23 mode ", w.hud_mode, " store ", w.stores.current_name(), " pipper ", c.weapons.get("ag", {}).get("pipper")
	)
	check(w.hud_mode >= 4 and w.stores.current_type() == 650 and w.eo.laser, "A23: GBU-28, A-G, lasing")
	await _shot(dir, "a23_laser")
	w.mfd_event(0x6a)

	# A15: terrain following, manual: the first place and heading where a turn obstacle shows.
	tv._command([98, 0, 0])
	var ctl = tv.cockpit_3d.clickable
	ctl._system_put("nav_flir", 2.0, 0.0)
	w.nav.power_at = -1.0e6
	tv.cockpit_3d.switches[w.nav.TF_RDR] = 2.0
	w.nav.next_setting(2)  # the next ride, so less terrain is more than it clears
	# By day the FLIR picture turned down, so that the legends read over it: the NAV FLIR GAIN knob at its lowest and
	# the FLIR format's level all the way up.
	ctl._system_put("nav_flir_gain", 0.0, 0.0)
	for k in 5:
		w.nav.osb("level_up")
	# The bank limit carets over the level desert, apart either side.
	_put(start.position, start.heading, 320.0)
	await fly(tv, 1.5)
	var level = c.hud_panel_input().get("tf")
	print("A15 level ", level)
	check(level != null and float(level.get("bank_limit_deg", 0.0)) > 20.0, "A15: the carets apart")
	await _shot(dir, "a15_carets")

	# Among the Dead Sea's western cliffs (world x east, y north), low: walls ahead and to a side.
	var found: Array = []
	for north in range(3462000, 3500000, 4000):
		for east in [736000, 733000, 730000, 727000]:
			if found.size() >= 6:
				break
			# World positions: the scene's origin moves with the jet.
			var at := Vector3(east, north, 0)
			_put_w(at, 0.0, 180.0)
			await ground_streamed(tv, 30000, 10)
			for h in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
				_put_w(at, h, 180.0)
				await fly(tv, 0.2)
				if _obst(c) > 0:
					found.append([_obst(c), at, h])
					break
	found.sort_custom(func(x, y): return x[0] > y[0])
	print("A15 candidates ", found.size())
	# The shot is taken in the frame the obstacle is verified in (the cue moves with the jet).
	var shot := false
	for f in found:
		_put_w(f[1], f[2], 180.0)
		await ground_streamed(tv, 30000, 10)
		_put_w(f[1], f[2], 180.0)
		c.focal_3d = 0.0
		tv.views.snap = Vector2.ZERO
		for n in 20:
			await fly(tv, 0.05)
			if _obst(c) > 0:
				break
		if _obst(c) == 0:
			continue
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("a15_tf.png"))
		print("SHOT a15_tf ", c.hud_panel_input().get("tf"))
		shot = _obst(c) > 0
		if shot:
			break
	check(w.hud_mode == 0 and shot, "A15: OBST")

	# A15: window 15, the right turn's obstacle.
	var right := func(t) -> bool: return bool(t.get("obst_right", false)) and String(t.get("fly_up", "")) == ""
	check(await _find_tf(found, right), "A15: the right turn's OBST")
	await _grab(dir, "a15_right")

	# A15: window 8, the manual fly-up's legend (FLYUP ENABLE), low among the same hills.
	w.nav.man_flyup = true
	var up := func(t) -> bool: return String(t.get("fly_up", "")) != ""
	check(await _find_tf(found, up), "A15: the fly-up")
	await _grab(dir, "a15_flyup", func(): return fmod(float(c.state.get("time", 0.0)) * 4.0, 2.0) < 1.0)
	w.nav.man_flyup = false

	# A15: window 9 at a high angle of attack, where LIMIT / NO TER are held on the field.
	# Slow and low toward a cliff on the smooth ride: the angle of attack is high and the climb past the ride.
	w.nav.next_setting(2)
	var held := false
	for f in found:
		for k in [0, -30, 30, -60, 60]:
			for v in [150.0, 170.0]:
				_put_w(f[1], fposmod(f[2] + k, 360.0), 200.0, v)
				await ground_streamed(tv, 30000, 10)
				_put_w(f[1], fposmod(f[2] + k, 360.0), 200.0, v)
				await fly(tv, 2.0)
				var t = c.hud_panel_input().get("tf")
				var aoa := float(tv.flight.state().get("aoa", 0.0))
				held = aoa > 5.0 and aoa < 6.5 and t != null and bool(t.get("limit", false))
				if held:
					break
			if held:
				break
		if held:
			break
	check(held, "A15: LIMIT / NO TER at a high AoA")
	print("A15 high aoa ", tv.flight.state().get("aoa"))
	await _grab(dir, "a15_limit")

	# A15: automatic TF (TF COUPLE): the pitch command bar in the box's place, toward a cliff.
	tv.cockpit_3d.switches[w.nav.TF_COUPLE] = 1.0
	# Between the ladder's rungs (every 5°), so the bar reads apart from them; no fly-up's legend.
	var up_bar := func(t) -> bool:
		var a := float(t.get("above_deg", 0.0))
		var between := (a > 2.0 and a < 3.8) or (a > 6.2 and a < 8.8)
		return bool(t.get("auto", false)) and between and String(t.get("fly_up", "")) == ""
	check(await _find_tf(found, up_bar), "A15: automatic TF's bar over the velocity vector")
	await _grab(dir, "a15_auto")
	tv.cockpit_3d.switches[w.nav.TF_COUPLE] = 0.0

	# A16: window 16, the INS aligning in flight (the knob OFF, then IN FLT ALIGN).
	tv.cockpit_3d.switches[w.nav.TF_RDR] = 0.0  # terrain following off: its command box has no place in this one
	_put_w(home, start.heading, 1500.0, 195.0)  # nose up a little: the horizon under window 16
	await ground_streamed(tv, 30000, 10)
	for d in [-1, -1, -1, 1, 1, 1, 1]:
		tv._command([214, d, 0])
		await frames(2)
	await fly(tv, 12.0)
	print("A16 ins ", c.ins15.get("title"), " knob ", tv.flight.ins_knob())
	check(String(c.ins15.get("title", "")) != "", "A16: the INS titling")
	check(c.hud_panel_input().get("tf") == null, "A16: terrain following off")
	await _shot(dir, "a16_ins")
	s.mpd_frame = false


## Puts the jet at the obstacle places, a heading at a time, until the TF cue passes `want`.
func _find_tf(found: Array, want: Callable) -> bool:
	for f in found:
		for h in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
			_put_w(f[1], fposmod(f[2] + h, 360.0), 180.0)
			await ground_streamed(tv, 30000, 10)
			_put_w(f[1], fposmod(f[2] + h, 360.0), 180.0)
			for n in 20:
				await fly(tv, 0.05)
				var t = tv.cockpit.hud_panel_input().get("tf")
				if t != null and want.call(t):
					return true
	return false


## The frame now, without flying on (the cue moves with the jet); `lit` waits for a flashing legend.
func _grab(dir: String, tag: String, lit := Callable()) -> void:
	if DisplayServer.get_name() == "headless":
		return
	tv.cockpit.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	for k in 60:
		if not lit.is_valid() or lit.call():
			break
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag + ".png"))
	print("SHOT ", tag, " ", tv.cockpit.hud_panel_input().get("tf"))


## The turn obstacles showing, weighted: left 2, right 1, and 4 more with a LIMIT; 0 during a fly-up.
func _obst(c: Control) -> int:
	var t = c.hud_panel_input().get("tf")
	if t == null or String(t.get("fly_up", "")) != "":
		return 0
	var n := 2 * int(t.get("obst_left", false)) + int(t.get("obst_right", false))
	return n + 4 * int(n > 0 and t.get("limit", false))


func _shot(dir: String, tag: String, lit := Callable()) -> void:
	if DisplayServer.get_name() == "headless":
		return
	tv.cockpit.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.3)
	for k in 60:
		if not lit.is_valid() or lit.call():
			break
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag + ".png"))
	print("SHOT ", tag, " mode ", tv.weapons.hud_mode, " glass ", tv.cockpit.hud_on_glass)
