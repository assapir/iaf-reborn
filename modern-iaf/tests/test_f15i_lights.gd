# The Ra'am's canopy bow lights and HUD control panel (docs/f15i.md §4.1), headless, on its Scramble air start with a
# pair: every control of the panel worked by the mouse on the 3D cockpit (the toggles, the VID knobs, the held test
# button, the four master mode buttons), its command's effect and its light read; READY with the refuelling door, its
# switch and its hydraulics; LOCK / SHOOT dark, steady with the radar locked on the wingman in A/A, flashing with the
# shoot cue; the WARNING CAUTION knob's day and night modes; LT TEST; the BIT
# indicator with the HUD failed; READY out with the utility system's circuit A lost; LOW ALT by the LAW height, CAN
# UNLKD, AMAD FIRE and BURN THRU by FIRE EXT's TEST, the FLAP lights by the flaps; the oxygen gauge and OXY LOW;
# the canopy bow's mirrors; the painted parts' own baked light and the round gauges' glass.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_lights.gd --log-file <temp>
extends "res://tests/test_mvp.gd"

const MODES := {"HUD_NAV": 0, "HUD_AA": 1, "HUD_AG": 2, "HUD_INST": 3}

var tv: Node
var c: Control
var c3d: Node
var w


func run() -> void:
	await require_data()
	var s := settings()
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.mpd_frame = true
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 600, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	await fly(tv, 2.0)
	c = tv.cockpit
	c3d = tv.cockpit_3d
	w = tv.weapons
	check(c.mpd != null and c3d != null and c.power == 2, "the 3D cockpit, powered, with its displays")
	if c.mpd != null and c3d != null:
		_finish()
		_bow_mirrors()
		await _panel()
		await _ready_light()
		await _lock_shoot()
		await _dimming()
		await _warnings()
		await _flaps()
		await _oxygen()
		await _failures()
	s.mpd_frame = false


## The finish (docs/f15i.md §4.1): the painted parts take their baked light and not the canopy's; the gauges' glasses.
func _finish() -> void:
	var glasses := 0
	var painted := 0
	for mi: MeshInstance3D in c3d.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(k) as BaseMaterial3D
			if mat != null and mat.resource_name == "cockpit_baked":
				painted += 1
				check(mi.layers & c3d.CANOPY_LAYER == 0, "%s: no canopy light on the baked paint" % mi.name)
				check(mat.emission_texture != mat.albedo_texture, "%s: its fill is its own picture" % mi.name)
			elif mat != null and mat.resource_name == "gauge_glass":
				glasses += mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX].size() / 3 / 120
	check(painted > 5 and glasses == 12, "%d painted parts, %d gauge glasses" % [painted, glasses])


## The bow's mirrors: the jet's picture taken from the middle mirror looks aft (the head behind it in the picture, its
## right side at the picture's left), the ground's photo lies under the jet, the height is the jet's over the ground.
func _bow_mirrors() -> void:
	var found := c3d.get_children().filter(func(n): return n.has_method("_take_jet"))
	check(found.size() == 1, "the bow's mirrors")
	if found.is_empty():
		return
	var mat: ShaderMaterial = found[0]._mat
	var to_mesh: Transform3D = found[0]._glass.global_transform.affine_inverse()
	var cam: Transform3D = c3d.camera.global_transform
	var to_jet: Projection = mat.get_shader_parameter("to_jet")
	var head := to_jet * _point(to_mesh * cam.origin)
	var right := to_jet * _point(to_mesh * (cam * Vector3(0.2, 0.0, 0.0)))
	check(head.w > 0.0 and absf(head.x) < head.w and absf(head.y) < head.w, "the picture holds the head: %s" % head)
	check(right.x / right.w < head.x / head.w, "the picture looks aft")
	var r: Vector4 = mat.get_shader_parameter("ground_rect")
	var here := Vector2(-r.x * r.z, -r.y * r.w)
	check(Rect2(0, 0, 1, 1).has_point(here) and here != Vector2.ZERO, "the photo under the jet: %s" % here)
	check(float(mat.get_shader_parameter("height")) > 100.0, "the height over the ground")
	var valid: Vector2 = mat.get_shader_parameter("ground_valid")
	check(here.x < valid.x and here.y < valid.y and valid.x < 1.0, "the photo's part in the theatre: %s" % valid)
	var sun: DirectionalLight3D = tv.cockpit_origin.viewport.get_node("CockpitWorld/Sun")
	check(sun.layers & found[0]._camera.cull_mask != 0, "the sun lights the jet's picture")
	# Rolled over, the picture is retaken for its new light.
	found[0]._sun_at = -found[0]._sun_in_jet()
	found[0]._t = 1.0
	found[0]._process(0.0)
	check(found[0]._t > 1.0, "the picture retaken as the sun moves round the jet")


func _point(v: Vector3) -> Vector4:
	return Vector4(v.x, v.y, v.z, 1.0)


## The light at `node`: lit (its lamp's state) and shining (its lens's emission).
func _light(node: String) -> Array:
	var mi := c3d.find_child(node, true, false) as MeshInstance3D
	check(mi != null, "the model's light %s" % node)
	if mi == null:
		return [false, 0.0]
	var m := mi.get_active_material(0) as BaseMaterial3D
	return [bool(c3d.lamps_lit.get(String(c3d.meta.lamps[node].key), false)), m.emission_energy_multiplier]


func _lit(node: String, on: bool, what: String) -> void:
	var l := _light(node)
	check(l[0] == on and (l[1] > 0.0) == on, "%s: %s %s" % [what, node, l])


func _panel() -> void:
	var s := settings()
	var ctl := func() -> Dictionary: return c.mpd.hud_ctl()
	# SYM: a click a step on, from NORM round to REJ 2, REJ 1, NORM.
	for want in [[0.0, true], [1.0, true], [2.0, false]]:
		await _click_control(tv, "HUD_SYM")
		await frames(2)
		var at: float = c3d.clickable.system_value("hud_sym")
		check(at == want[0] and ctl.call().rej == want[1], "SYM at %s: REJ %s" % [at, ctl.call().rej])
	tv._press([305, 6, 0])  # the key moves the switch too
	await frames(3)
	check(c3d.clickable.system_value("hud_sym") == 1.0, "the SYM key: the switch at REJ 1")
	tv._press([305, 6, 0])
	var day: int = s.hud_brt_switch
	for k in 3:
		await _click_control(tv, "HUD_DAY")
		check(s.hud_brt_switch == (day + k + 1) % 3, "DAY / AUTO / NIGHT: %d" % s.hud_brt_switch)
	# The knobs: a click and a wheel notch, VID CONT round to its OFF.
	for r in [["HUD_VID_BRT", "brt_at", 5], ["HUD_VID_CONT", "cont_at", 4]]:
		var from: int = ctl.call()[r[1]]
		await _click_control(tv, r[0])
		check(int(ctl.call()[r[1]]) == (from + 1) % r[2], "%s clicked: step %s" % [r[0], ctl.call()[r[1]]])
		await _click_control(tv, r[0], true, MOUSE_BUTTON_WHEEL_UP)
		check(int(ctl.call()[r[1]]) == (from + 2) % r[2], "%s, the wheel up: step %s" % [r[0], ctl.call()[r[1]]])
		tv._press([305, 7 if r[0] == "HUD_VID_CONT" else 8, from + 1])
		await frames(3)
		check(
			int(ctl.call()[r[1]]) == from and c3d.clickable.system_value(r[0].to_lower()) == float(from),
			"%s back" % r[0]
		)
	await _hold_control(tv, "HUD_TEST", func(): return ctl.call().test, 1.0)
	check(not ctl.call().test, "the test button let go: no test pattern")
	# The master modes: each button takes its mode and lights alone; pressed again it stays.
	for node in ["HUD_AA", "HUD_AG", "HUD_INST", "HUD_NAV", "HUD_AA", "HUD_AA"]:
		await _click_control(tv, node, false)
		await frames(3)
		check(int(c.mpd.state(0).master) == MODES[node], "%s: master mode %s" % [node, c.mpd.state(0).master])
		for n in MODES:
			_lit("lamp_mode_" + n.trim_prefix("HUD_").to_lower(), n == node, node)
	# Pressed again in its mode it leaves the store alone (the key steps it).
	tv._press([62, 0, 0])
	await frames(2)
	var store: int = w.stores.cur
	await _click_control(tv, "HUD_AA", false)
	await frames(2)
	check(w.stores.cur == store, "A/A pressed again: the store stays (%d, %d)" % [store, w.stores.cur])
	await _click_control(tv, "HUD_NAV", false)


func _ready_light() -> void:
	await frames(2)
	_lit("lamp_ar_ready", false, "the door shut")
	await _click_control(tv, "SLIPWAY")
	await frames(10)
	check(tv.refuel_door, "SLIPWAY at OPEN: the door")
	_lit("lamp_ar_ready", true, "the door open")
	await _click_control(tv, "SLIPWAY")
	await frames(10)
	check(tv.refuel_door, "SLIPWAY at ORIDE: the door stays open")
	_lit("lamp_ar_ready", false, "ORIDE")
	await _click_control(tv, "SLIPWAY")
	await frames(10)
	check(not tv.refuel_door, "SLIPWAY at CLOSE")
	_lit("lamp_ar_ready", false, "the door shut again")


## The radar locked on the wingman 6 km ahead, as test_f15i_radar.gd's.
func _lock() -> void:
	c.mpd.show(0, "AA_RDR")
	for k in 6:
		_behind_wingman(6000.0)
		await fly(tv, 3.0)
		if not w.radar.contacts.is_empty():
			break
	check(not w.radar.contacts.is_empty(), "the radar shows the wingman")
	if w.radar.contacts.is_empty():
		return
	c.dms(4)
	c.dms(2)
	c.on_radar_event.call(w.RADAR_CURSOR, w.radar.contacts[0].get("scope", Vector2(0.5, 0.3)))
	for k in 2:
		tv._press([221, 0, 0])
		await fly(tv, 0.5)
	check(float(c.radar.get("lock_m", -1.0)) > 0.0, "the wingman locked (%s)" % c.radar.get("lock_m"))


## The player's jet `dist` behind its wingman, on its heading (test_f15i_radar.gd's).
func _behind_wingman(dist: float) -> void:
	var me: Vector3 = tv.flight.state().position
	var wing = null
	for p in tv.ai.pilots:
		var d: float = p.state().position.distance_to(me)
		if d > 30.0 and (wing == null or d < wing.state().position.distance_to(me)):
			wing = p
	if wing == null:
		return
	var st: Dictionary = wing.state()
	var pos: Vector3 = st.position - st.velocity.normalized() * dist
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, float(st.heading)), st.velocity, airborne_flags()
	)
	tv.gear_down = false


func _lock_shoot() -> void:
	await _click_control(tv, "HUD_AA", false)
	await frames(3)
	_both(false, "A/A, no lock")
	await _lock()
	# The cue held off, then on: the HUD's own (cockpit.weapons), read by the lights in the same frame.
	var seen := {}
	for shoot in [false, true]:
		seen[shoot] = {}
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 1500:
			c.weapons["shoot"] = shoot
			c3d._in = c3d._inputs()
			seen[shoot][c3d._rules.lamps_on(PackedStringArray(["lock_shoot"]), c3d._in, c3d.switches, c.pfl_flags())[0]] = 1
			await frames(1)
	check(seen[false].keys() == [1], "LOCK / SHOOT steady with the lock (%s)" % seen[false])
	check(seen[true].size() == 2, "LOCK / SHOOT flashes with the shoot cue (%s)" % seen[true])
	# The lenses by the radar's own lock and the game's own cue.
	var lens := {false: {}, true: {}}
	for k in 240:
		if k % 60 == 0:
			_behind_wingman(4000.0)
		await frames(1)
		if float(c.radar.get("lock_m", -1.0)) > 0.0:
			lens[bool(c.weapons.get("shoot", false))][_light("lamp_lock_shoot_l")[1] > 0.0] = true
	print("the lenses by the cue: ", lens)
	check(lens[false].has(true) or lens[true].has(true), "the lens lit with the lock")
	await _click_control(tv, "HUD_NAV", false)
	await frames(3)
	_both(false, "NAV")


func _both(on: bool, what: String) -> void:
	for n in ["lamp_lock_shoot_l", "lamp_lock_shoot_r"]:
		_lit(n, on, what)


## The WARNING CAUTION knob by LT TEST: day (all bright, the knob varying LOCK / SHOOT), RESET at its top into the night
## mode (dimmed, LOCK / SHOOT disabled), INST PNL to OFF back to day.
func _dimming() -> void:
	var sw: Dictionary = c3d.switches
	const KNOB := "f15i/console/lt_warn_caut"
	const INST := "f15i/lights/inst"
	var level := func(node: String) -> float: return _light(node)[1]
	c3d.lamp_test = true
	await frames(2)
	_both(true, "LT TEST by day")
	_lit("lamp_ar_ready", true, "LT TEST by day")
	var day: float = level.call("lamp_ar_ready")
	var lock: float = level.call("lamp_lock_shoot_l")
	await _click_control(tv, "LT_WARN_CAUT", true, MOUSE_BUTTON_WHEEL_DOWN)
	await frames(2)
	check(level.call("lamp_lock_shoot_l") < lock and level.call("lamp_ar_ready") == day, "day: LOCK / SHOOT alone dims")
	sw[KNOB] = 1.0
	await frames(2)
	check(level.call("lamp_lock_shoot_l") == 0.0, "RESET: the night mode, LOCK / SHOOT disabled")
	check(level.call("lamp_ar_ready") < day and level.call("lamp_ar_ready") > 0.0, "the night mode: READY dimmed")
	var top: float = level.call("lamp_ar_ready")
	var master: float = level.call("lamp_master_caution_0")
	sw[KNOB] = 0.4
	await frames(2)
	check(level.call("lamp_ar_ready") < top, "the knob varies them")
	check(level.call("lamp_master_caution_0") == master and master < 1.0, "MASTER CAUTION dimmed, not varied")
	var was: float = sw.get(INST, 0.5)
	sw[INST] = 0.0
	await frames(2)
	check(level.call("lamp_ar_ready") == day, "INST PNL at OFF: bright again")
	sw[INST] = was
	sw[KNOB] = 0.5
	c3d.lamp_test = false
	await frames(2)


## The red lights: LOW ALT from the way down through the LAW height until above it, CAN UNLKD with the canopy, AMAD FIRE
## and BURN THRU at FIRE EXT's TEST, OBST at LT TEST alone.
func _warnings() -> void:
	const RED := ["wca_1", "wca_2", "wca_4", "lamp_amad_fire", "lamp_burn_thru_l", "lamp_burn_thru_r"]
	for n: String in RED:
		_lit(n, false, "no warning")
	c3d.lamp_test = true
	await frames(2)
	for n: String in RED:
		_lit(n, true, "LT TEST")
	c3d.lamp_test = false
	var agl := float(c.state.agl_ft)
	await _law(agl * 0.5)
	tv._command([250, 31, 0])  # LAW enabled
	await frames(3)
	check(bool(c.ufc_state.law), "MENU 1's PB1: LAW on")
	_lit("wca_1", false, "above the LAW height")
	await _law(agl * 1.5)
	_lit("wca_1", true, "below it")
	await _law(agl * 0.5)
	_lit("wca_1", false, "above it again")
	await _click_control(tv, "RDR_ALT")
	check(await _until(tv, func(): return not c.up("rdr_alt"), 2.0), "RDR ALT off ON")
	await frames(3)
	_lit("wca_1", true, "LAW on, no radar height")
	tv._command([250, 31, 0])
	await frames(3)
	_lit("wca_1", false, "LAW off")
	for k in 3:
		if roundi(c3d.clickable.system_value("rdr_alt15")) != 1:
			await _click_control(tv, "RDR_ALT")
			await frames(2)
	check(await _until(tv, func(): return c.up("rdr_alt"), 60.0), "RDR ALT at ON again")
	# The terrain following's set clearance: the navigation pod's state read by the light in the same frame.
	for t in [[true, 1.5, 1], [true, 1.2, 0], [false, 1.5, 0]]:
		c.nav = {"operating": t[0], "scp_ft": float(c.state.agl_ft) * t[1]}
		c3d._in = c3d._inputs()
		var on: int = c3d._rules.lamps_on(PackedStringArray(["low_alt"]), c3d._in, c3d.switches, c.pfl_flags())[0]
		check(on == t[2], "LOW ALT by the set clearance %s: %d" % [t, on])
	tv.aircraft.canopy_open = 0.5
	await frames(3)
	_lit("wca_4", true, "the canopy open")
	tv.aircraft.canopy_open = 0.0
	await frames(3)
	_lit("wca_4", false, "the canopy closed")
	var held := func() -> bool: return bool(c3d.lamps_lit.get("amad_fire", false))
	var ext: Dictionary = c3d.clickable._controls.filter(func(e): return e[0].name == "FIRE_EXT")[0][1]
	c3d.clickable.press(ext)
	check(await _until(tv, held, 1.0), "FIRE EXT held at TEST")
	for n: String in RED.slice(3):
		_lit(n, true, "FIRE EXT at TEST")
	c3d.clickable.release()
	await frames(3)
	for n: String in RED.slice(3):
		_lit(n, false, "FIRE EXT at OFF")


## The LAW height typed on the UFC's MENU 1.
func _law(ft: float) -> void:
	if not c.ufc15_lines()[0].contains("LAW"):
		tv._command([250, 12, 0])
	for d in str(int(ft)):
		tv._command([250, int(d), 0])
	tv._command([250, 31, 0])
	await frames(3)


## The FLAP lights follow the flaps, not their switch: dark up, yellow in transit, green down; dark with the switch down
## above the speed that keeps the flaps up.
func _flaps() -> void:
	_at_speed(130.0)
	await fly(tv, 0.5)
	_flap_lights(false, false, "up")
	tv._press([12, 0, 0])
	var at := func(key: String) -> bool: return bool(c3d.lamps_lit.get(key, false))
	check(await _until(tv, at.bind("flap_transit"), 2.0), "the flaps on their way")
	_flap_lights(true, false, "in transit")
	check(await _until(tv, at.bind("flap_down"), 15.0), "the flaps down (%s)" % tv.flight.f15_systems().flaps)
	_flap_lights(false, true, "down")
	for k in 8:
		_at_speed(260.0)
		await fly(tv, 1.0)
	_flap_lights(false, false, "the switch down, blown up")
	tv._press([12, 0, 0])
	await frames(3)


func _flap_lights(transit: bool, down: bool, what: String) -> void:
	_lit("lamp_flap_transit", transit, what)
	_lit("lamp_flap_down", down, what)


## The player's jet at `mps`, its place and heading kept.
func _at_speed(mps: float) -> void:
	var st: Dictionary = tv.flight.state()
	var v := Vector3(st.velocity.x, st.velocity.y, 0.0).normalized() * mps
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, st.position, Vector3(0, 0, float(st.heading)), v, airborne_flags()
	)
	tv.gear_down = false


## The liquid oxygen gauge: the quantity left; OXY TEST held runs it down through 4 l, OXY LOW and MASTER CAUTION with
## it, and let go it comes back.
func _oxygen() -> void:
	var needle := c3d.find_child("lox_needle", true, false) as Node3D
	check(needle != null, "the oxygen gauge's needle")
	if needle == null:
		return
	var sys := func() -> Dictionary: return tv.flight.f15_systems()
	var low := func() -> bool: return Array(tv.flight.f15_cautions()).has("OXY LOW")
	await fly(tv, 6.0)
	var full: float = sys.call().lox_l
	var rest := needle.transform
	check(full > 9.0 and full < 10.0 and not low.call(), "the oxygen used since the start: %.4f l" % full)
	var r: Dictionary = c3d.clickable._controls.filter(func(e): return e[0].name == "LOX_TEST")[0][1]
	c3d.clickable.press(r)
	check(await _until(tv, low, 6.0), "OXY TEST held: OXY LOW")
	await frames(3)
	var turned := rad_to_deg(rest.basis.get_rotation_quaternion().angle_to(needle.basis.get_rotation_quaternion()))
	check(sys.call().lox_shown < 4.0 and turned > 100.0, "the needle below 4 l, %.0f deg on" % turned)
	check(c3d.lamps_lit.get("master_caution", false), "OXY LOW lights MASTER CAUTION")
	c3d.clickable.release()
	check(await _until(tv, func(): return not low.call(), 6.0), "let go: OXY LOW out")
	await fly(tv, 4.0)
	check(absf(sys.call().lox_shown - sys.call().lox_l) < 0.01, "the needle at the quantity again")


func _failures() -> void:
	var ball := c3d.find_child("hud_bit_white", true, false) as MeshInstance3D
	check(ball != null and not ball.visible, "the BIT indicator black")
	c3d.lamp_test = true
	await frames(2)
	check(not ball.visible, "LT TEST leaves it black")
	c3d.lamp_test = false
	tv.player_damage.flags[12] = true
	await frames(3)
	check(ball.visible, "the HUD failed: the BIT indicator white")
	tv.player_damage.flags[12] = false
	await _click_control(tv, "SLIPWAY")
	await frames(3)
	_lit("lamp_ar_ready", true, "the door open")
	tv.flight.start_failure("hyd_b")  # UTL A (iaf-flight failures.rs)
	await fly(tv, 1.0)
	_lit("lamp_ar_ready", false, "UTL A lost")
