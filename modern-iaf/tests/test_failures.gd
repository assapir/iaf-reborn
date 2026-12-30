# The failures a lesson starts (modern-iaf/docs/training.md §15), one case per failure, each started through the dev
# hook (sim_flight.gd start_failure) on a jet placed airborne over its take-off mission's base (10,000 ft, heading
# north), with its real indications and its recovery by the checklist's steps:
#   - engine_fire: ENG FIRE, OVERHEAT, MASTER CAUTION, FIRE on the fault list; the throttle to minimum puts it out;
#   - flameout: the engine runs down, ENGINE lights, the EPU starts; the throttle to OFF and up again relights it;
#   - hyd_a / hyd_b: HYD/OIL PRESS, the system's gauge at zero, ISA ALL FAIL; with B the lever leaves the gear up and
#     ALT GEAR lowers it;
#   - gen_main: MAIN GEN and ELEC SYS, the displays stay up; gen_both: MAIN GEN and STBY GEN, the EPU starts by itself
#     and holds the displays; gen_epu: the EPU does not start until its switch goes to ON;
#   - the F-15I's gen_both: the engine monitor display keeps RPM and TEMP only (every value before it);
#   - standby_gains: STBY GAINS, the FLCS light, STBY GAIN on the fault list;
#   - the F-35I: the fire on its ENG FIRE light and the ICAWS, its generator on the IPP, the gear fault (GEAR FAIL,
#     the gear stays down), and the F-16-only failures
#     refused with their reason;
#   - the F-15I in its own terms (TO 1F-15E-1 pp. 3-23, 3-32): both generators on the emergency generator, its AUTO
#     failed until EMER GEN at MAN, PC1 at zero, UTL A with the emergency gear handle; a CAS axis dropped with its
#     cautions and reset, a failed pitch ratio locked by EMERG, no standby gains; the buffet at high angle of attack;
#     the AMAD fire put out by its push-light and the extinguisher's key, the burn-through at IDLE, one leg jammed up
#     until the emergency handle, and the radar failed without cooling (pp. 3-19, 3-20A, 3-32); the central computer's
#     backup formats and CC RESET, the attitude and the air data computer (pp. 3-26 to 3-28B).
# - a tanker's wake on the jet behind it (flight-model.md §9.30).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_failures.gd --log-file <temp> [-- --barak]
extends "res://tests/test_mvp.gd"

const ALT_M := 3048.0


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-failures-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("ramat_david_takeoff")
	tv.addon.rules = {}  # unscored
	await frames(5)
	check(tv.cockpit_3d != null, "the Barak's 3D cockpit")
	if tv.cockpit_3d == null:
		return
	await engine_fire(tv)
	await flameout(tv)
	await hydraulics(tv)
	await generators(tv)
	await standby_gains(tv)
	await wake(tv)
	if OS.get_cmdline_user_args().has("--barak"):
		return
	var f35 := await _start("nevatim_takeoff")
	f35.addon.rules = {}
	await frames(5)
	await adir(f35)
	var raam_tv := await _start("hatzerim_free")
	raam_tv.addon.rules = {}
	await frames(5)
	await raam(raam_tv)


## The jet placed airborne again (a new flight: no failures), the throttle at `throttle`.
func _air(tv: Node, throttle := 0.7) -> void:
	var pos := Vector3(tv.rig.position.x, ALT_M, tv.rig.position.z)
	tv.rig.position = pos
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(0, 0, -180.0), airborne_flags()
	)
	tv.gear_down = false
	tv.gear_legs = [0, 0, 0]
	tv.flaps = 0.0
	tv.brakes = false
	tv.throttle = throttle
	tv.cockpit.indicators[0] = false
	tv.addon._failures_seen = []
	tv.player_damage.flags.fill(false)  # a case's gear lowered fast leaves no damage for the next
	Engine.time_scale = 2.0
	await fly(tv, 2.0)


func _lamp(tv: Node, key: String) -> bool:
	return tv.cockpit_3d._lamp_on(key)


func _pfl(tv: Node) -> Array:
	return tv.cockpit_3d.Display.pfl_faults(tv.cockpit.pfl_flags()).map(func(f): return String(f[2]).strip_edges())


## Starts `id` by the dev hook and lets two frames pass: its start announced (MASTER CAUTION, the recording).
func _fail(tv: Node, id: String) -> void:
	var e: String = tv.addon.start_failure(id)
	check(e == "", "%s: started by the dev hook (%s)" % [id, e])
	await frames(3)
	check(tv.cockpit.indicators[0] and tv.addon._failures_seen.has(id), "%s: MASTER CAUTION and the voice" % id)


func engine_fire(tv: Node) -> void:
	await _air(tv, 0.74)
	await _fail(tv, "engine_fire")
	check(_lamp(tv, "eng_fire") and _lamp(tv, "caution_overheat"), "engine_fire: ENG FIRE and OVERHEAT lit")
	check(_pfl(tv).has(">FIRE          <"), "engine_fire: FIRE on the fault list (%s)" % [_pfl(tv)])
	tv.throttle = 0.2  # THROTTLE - MINIMUM PRACTICAL
	await fly(tv, 17.0)
	check(not _lamp(tv, "eng_fire"), "engine_fire: out at minimum thrust")
	check(String(tv.flight.state().get("start_phase", "")) == "running", "engine_fire: the engine still runs")


func flameout(tv: Node) -> void:
	await _air(tv, 0.6)
	await _fail(tv, "flameout")
	await fly(tv, 20.0)
	var st: Dictionary = tv.flight.state()
	check(float(st.rpm) < 0.52 and _lamp(tv, "engine"), "flameout: run down (%.0f %%), ENGINE lit" % (100.0 * st.rpm))
	check(_lamp(tv, "main_gen") and _lamp(tv, "epu_run"), "flameout: MAIN GEN lit, the EPU runs by itself")
	tv.addon.throttle_off()  # THROTTLE - OFF, then midrange
	await frames(3)
	tv.throttle = 0.4
	var lit := await _until(tv, func(): return String(tv.flight.state().get("start_phase", "")) == "running", 60.0)
	check(lit, "flameout: the air start relit it (%s)" % tv.flight.state().get("start_phase", ""))


func hydraulics(tv: Node) -> void:
	await _air(tv)
	await _fail(tv, "hyd_a")
	await frames(3)
	var ab: PackedFloat32Array = tv.cockpit.state.get("hyd_ab", PackedFloat32Array([1.0, 1.0]))
	check(_lamp(tv, "hyd_oil_press") and ab[0] == 0.0 and ab[1] > 0.9, "hyd_a: HYD/OIL PRESS, gauge A at 0 (%s)" % ab)
	check(_pfl(tv).has("ISA  ALL  FAIL") and _lamp(tv, "caution_flt_cont_sys"), "hyd_a: ISA ALL FAIL, FLCS FAULT")

	await _air(tv, 0.6)
	await _fail(tv, "hyd_b")
	tv.throttle = 0.0  # slow to the ALT GEAR's 190 kt first
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 200.0, 120.0)
	tv.brakes = false
	tv.throttle = 0.6
	tv._press([14, 0, 0])  # the gear handle down: nothing moves
	await fly(tv, 8.0)
	check(not tv.cockpit.gear_legs.any(func(v): return int(v) == 2), "hyd_b: the gear handle alone leaves it up")
	tv.cockpit_3d.clickable._system_put("alt_gear", 1.0)  # ALT GEAR handle - PULL
	await fly(tv, 8.0)
	var st: Dictionary = tv.flight.state()
	check(
		tv.cockpit.gear_legs.all(func(v): return int(v) == 2),
		(
			"hyd_b: ALT GEAR lowers it (%s; gear %.2f, %.0f kt, gear damage %s)"
			% [tv.cockpit.gear_legs, st.gear, st.cas_kt, tv.player_damage.flags[7]]
		)
	)
	tv.cockpit_3d.clickable._system_put("alt_gear", 0.0)


func generators(tv: Node) -> void:
	await _air(tv)
	await _fail(tv, "gen_main")
	await fly(tv, 2.0)
	check(
		_lamp(tv, "main_gen") and not _lamp(tv, "stby_gen") and _lamp(tv, "caution_elec_sys"),
		"gen_main: MAIN GEN, ELEC SYS"
	)
	check(int(tv.flight.state().get("power", 0)) == 2, "gen_main: the standby generator holds the displays")

	await _air(tv)
	await _fail(tv, "gen_both")
	await fly(tv, 6.0)
	check(_lamp(tv, "main_gen") and _lamp(tv, "stby_gen") and _lamp(tv, "epu_run"), "gen_both: both lit, EPU run")
	check(
		int(tv.flight.state().get("power", 0)) == 2,
		"gen_both: the EPU holds the displays (%d)" % tv.flight.state().get("power", 0)
	)

	await _air(tv)
	await _fail(tv, "gen_epu")
	await fly(tv, 6.0)
	check(
		not _lamp(tv, "epu_run") and int(tv.flight.state().get("power", 0)) == 1,
		"gen_epu: no automatic EPU start, the displays dark"
	)
	tv.cockpit_3d.switches[tv.cockpit_3d.EPU_SW] = 2.0  # EPU - ON
	await fly(tv, 6.0)
	check(
		_lamp(tv, "epu_run") and int(tv.flight.state().get("power", 0)) == 2,
		"gen_epu: EPU at ON runs it and the displays come back"
	)
	tv.cockpit_3d.switches[tv.cockpit_3d.EPU_SW] = 1.0


func standby_gains(tv: Node) -> void:
	await _air(tv)
	await _fail(tv, "standby_gains")
	check(_lamp(tv, "stby_gains") and _lamp(tv, "flcs"), "standby_gains: STBY GAINS and FLCS lit")
	check(_pfl(tv).has(">STBY GAIN     <"), "standby_gains: STBY GAIN on the fault list (%s)" % [_pfl(tv)])
	var z0: float = tv.flight.state().alt_ft
	await fly(tv, 10.0)
	check(absf(float(tv.flight.state().alt_ft) - z0) < 500.0, "standby_gains: the jet flies on its fixed gains")


func adir(tv: Node) -> void:
	await _air(tv, 0.74)
	for id in ["hyd_a", "hyd_b", "gen_both", "gen_epu"]:
		var e: String = tv.addon.start_failure(id)
		check(e != "", "F-35I: %s refused (%s)" % [id, e])
	await _fail(tv, "engine_fire")
	check(_lamp(tv, "eng_fire"), "F-35I engine_fire: ENG FIRE lit")
	var pcd = tv.cockpit.pcd
	check(pcd != null and pcd.cautions().any(func(c): return c[0] == "ENG FIRE"), "F-35I engine_fire: ICAWS ENG FIRE")
	await _air(tv)
	await _fail(tv, "gen_main")
	await fly(tv, 3.0)
	var lines: Array = pcd.fmt.icaws_lines(pcd.cautions()) if pcd != null else []
	check(lines.any(func(c): return c[0] == "ELEC FAIL"), "F-35I gen_main: ICAWS ELEC FAIL (%s)" % [lines])
	check(int(tv.flight.state().get("power", 0)) == 2, "F-35I gen_main: the IPP holds the displays")
	# The gear fault (the Eielson crash): the gear lowered, then it does not come up.
	await _air(tv)
	tv.throttle = 0.0
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 250.0, 120.0)
	tv.brakes = false
	tv.throttle = 0.6
	tv._press([14, 0, 0])  # gear down
	await _until(tv, func(): return tv.cockpit.gear_legs.all(func(v): return int(v) == 2), 30.0)
	await _fail(tv, "gear_fault")
	tv._press([14, 0, 0])  # gear up: it stays down
	await fly(tv, 8.0)
	lines = pcd.fmt.icaws_lines(pcd.cautions()) if pcd != null else []
	check(
		tv.cockpit.gear_legs.all(func(v): return int(v) == 2) and bool(tv.flight.failures().gear_held),
		"F-35I gear_fault: the gear stays down with the handle up (%s)" % [tv.cockpit.gear_legs]
	)
	check(lines.any(func(c): return c[0] == "GEAR FAIL"), "F-35I gear_fault: ICAWS GEAR FAIL (%s)" % [lines])


func raam(tv: Node) -> void:
	var power := func() -> int: return int(tv.flight.state().get("power", 0))
	# Parked with the gear handle UP (as after a landing on the emergency handle): RESET never raises the gear.
	check(bool(tv.flight.state().on_ground), "F-15I: parked")
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)
	tv.gear_down = false
	await fly(tv, 1.0)
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)
	await fly(tv, 6.0)
	var parked: Dictionary = tv.flight.state()
	check(
		(
			int(tv.flight.switch("alt_gear")) == 0
			and bool(parked.on_ground)
			and float(parked.gear) == 0.0
			and tv.cockpit.gear_legs.all(func(v): return int(v) == 2)
		),
		"F-15I: RESET on the ground leaves the gear down (%s, gear %.2f)" % [tv.cockpit.gear_legs, parked.gear]
	)
	await _air(tv)
	var emd := func() -> Array: return tv.flight.instruments([]).get("emd", [])
	var full: Array = emd.call()
	check(
		full.size() == 2 and full.all(func(e): return not "" in e[0] and float(e[1]) >= 0.0),
		"F-15I: the engine monitor display shows every value with a generator on line (%s)" % [full]
	)
	await _fail(tv, "gen_both")
	await fly(tv, 3.0)
	var p: Dictionary = tv.flight.twin_power()
	var part: Array = emd.call()
	check(
		(
			part.size() == 2
			and part.all(func(e): return e[0][0] != "" and e[0][1] != "" and e[0][2] == "" and float(e[1]) < 0.0)
		),
		"F-15I gen_both: the engine monitor display keeps RPM and TEMP only (TO p. 1-13) (%s)" % [part]
	)
	check(
		bool(p.emer_gen) and not bool(p.main) and power.call() == 2,
		"F-15I gen_both: the emergency generator holds the displays (%s, %d)" % [p, power.call()]
	)
	check(
		bool(tv.cockpit.state.get("emer_gen_only", false)) and not tv.cockpit.hud.visible,
		"F-15I gen_both: only the front MPCD lit, the HUD dark (TO p. 3-23)"
	)
	var lit := {}
	var adi := {}
	for e in tv.cockpit_3d._screens:
		lit[String(e[2].name)] = (e[2].material_override as StandardMaterial3D).emission_energy_multiplier
		adi[String(e[2].name)] = e[0].f15 != null and e[0].f15._emer_adi()
	check(
		lit.get("MPD_L", 1.0) == 0.0 and lit.get("MPD_R", 1.0) == 0.0 and lit.get("MPCD", 0.0) > 0.0,
		"F-15I gen_both: the MPDs dark, the MPCD lit (%s)" % lit
	)
	check(
		adi.get("MPCD", false) and not adi.get("MPD_L", true), "F-15I gen_both: the MPCD in the ADI format (%s)" % adi
	)
	await _air(tv)
	await fly(tv, 1.0)
	check(
		not bool(tv.cockpit.state.get("emer_gen_only", true)) and tv.cockpit.hud.visible,
		"F-15I main generators back: the displays and the HUD lit again"
	)
	await _fail(tv, "gen_epu")
	await fly(tv, 3.0)
	check(
		not bool(tv.flight.twin_power().emer_gen) and power.call() == 0,
		"F-15I gen_epu: AUTO does not bring the emergency generator, the displays dark"
	)
	tv.cockpit_3d.clickable._system_put("emer_gen", 1.0)  # EMER GEN - MAN
	await fly(tv, 6.0)
	check(
		bool(tv.flight.twin_power().emer_gen) and power.call() == 2,
		"F-15I gen_epu: EMER GEN at MAN brings it and the displays (%d)" % power.call()
	)
	await _cas(tv)
	await _computers(tv)
	await _emergencies(tv)
	await _air(tv)
	await _fail(tv, "hyd_a")
	var h: Dictionary = tv.flight.hydraulics()
	check(float(h.pc1) == 0.0 and float(h.pc2) > 2000.0, "F-15I hyd_a: PC1 at zero, PC2 up (%s)" % h)
	await _air(tv, 0.6)
	await _fail(tv, "hyd_b")
	tv.throttle = 0.0
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 220.0, 120.0)
	tv.brakes = false
	tv.throttle = 0.6
	tv._press([14, 0, 0])  # the gear handle down: nothing moves
	await fly(tv, 8.0)
	check(not tv.cockpit.gear_legs.any(func(v): return int(v) == 2), "F-15I hyd_b: the gear handle alone leaves it up")
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)  # the emergency gear handle - PULL
	await fly(tv, 8.0)
	check(
		tv.cockpit.gear_legs.all(func(v): return int(v) == 2),
		"F-15I hyd_b: the emergency gear handle lowers it (%s)" % [tv.cockpit.gear_legs]
	)
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)  # RESET: with circuit A lost the gear stays down
	await fly(tv, 3.0)
	check(int(tv.flight.switch("alt_gear")) == 0, "F-15I hyd_b: the emergency gear handle at RESET")
	check(tv.cockpit.gear_legs.all(func(v): return int(v) == 2), "F-15I hyd_b: RESET leaves the gear down")
	# With the hydraulics up: the handle lowers a gear whose handle is UP, and RESET gives it back to the gear handle.
	await _air(tv, 0.6)
	tv.throttle = 0.0
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 220.0, 120.0)
	tv.brakes = false
	tv.throttle = 0.6
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)
	await fly(tv, 8.0)
	check(tv.cockpit.gear_legs.all(func(v): return int(v) == 2), "F-15I: the emergency handle lowers the gear, UP")
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)
	await fly(tv, 10.0)
	check(tv.cockpit.gear_legs.all(func(v): return int(v) == 0), "F-15I: RESET, the gear back up by its handle")


## 1 km behind a tanker the air goes down; in the clean air beside it nothing.
func wake(tv: Node) -> void:
	await _air(tv)
	Engine.time_scale = 1.0
	check(tv.flight.state().wake == Vector2.ZERO, "wake: none alone")
	var most := 0.0
	for i in 100:
		var st: Dictionary = tv.flight.state()
		var v: Vector3 = st.forward * float(st.speed)
		tv.flight.wake_at(
			-1, st.position + st.forward * 1000.0, v, v.cross(Vector3.UP).normalized(), Vector2(135e3, 47.6)
		)
		await fly(tv, 0.1)
		most = maxf(most, tv.flight.state().wake.x)
	check(most > 1.0, "wake: %.1f m/s behind a tanker" % most)
	Engine.time_scale = 2.0


## The F-15s' own emergencies (flight-model.md §9.29) through the cockpit's controls, their lamps and the recording.
func _emergencies(tv: Node) -> void:
	await _air(tv)
	await _fail(tv, "amad_fire")
	check(_lamp(tv, "amad_fire") and not _lamp(tv, "burn_thru_l"), "F-15I amad_fire: AMAD FIRE lit")
	tv.cockpit_3d.clickable._system_put("sys:amad_push!", 1.0)
	tv._press([73, 0, 0])  # the extinguisher's key
	await fly(tv, 5.0)
	check(not _lamp(tv, "amad_fire"), "F-15I amad_fire: out by its push-light and the extinguisher")
	check(not tv.addon._failures_now.has("amad_fire"), "F-15I amad_fire: over for the recording")
	await _air(tv)
	await _fail(tv, "burn_through_l")
	check(_lamp(tv, "burn_thru_l") and not _lamp(tv, "burn_thru_r"), "F-15I burn_through_l: L BURN THRU lit")
	tv.throttle = 0.0
	await fly(tv, 33.0)
	check(not _lamp(tv, "burn_thru_l"), "F-15I burn_through_l: out at IDLE")
	await _air(tv, 0.4)
	check(tv.addon.start_failure("leg_left") == "", "F-15I leg_left: started")
	await frames(3)
	check(not tv.cockpit.indicators[0], "F-15I leg_left: no caution before the gear moves")
	tv.throttle = 0.0
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 190.0, 120.0)
	tv._press([14, 0, 0])
	tv.brakes = false
	tv.throttle = 0.4
	await fly(tv, 8.0)
	var legs: Array = tv.cockpit.gear_legs.duplicate()
	check(int(legs[0]) == 2 and int(legs[1]) != 2 and int(legs[2]) == 2, "F-15I leg_left: two legs down (%s)" % [legs])
	tv.throttle = 0.0  # the handle frees the leg under 200 kt, held for 5 s
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().cas_kt) < 190.0, 120.0)
	tv.brakes = false
	tv.throttle = 0.3
	tv.cockpit_3d.clickable._system_put("sys:alt_gear!", 1.0)
	await fly(tv, 6.0)
	tv.throttle = 0.5
	await fly(tv, 8.0)
	legs = tv.cockpit.gear_legs.duplicate()
	var kt: float = tv.flight.state().cas_kt
	check(
		legs.all(func(v): return int(v) == 2), "F-15I leg_left: down by the emergency handle (%s, %.0f kt)" % [legs, kt]
	)
	await _inlet_smoke(tv)
	await _air(tv)
	await _fail(tv, "cooling")
	await fly(tv, 1.0)
	check("ECS" in tv.flight.f15_cautions() and not tv.weapons.radar.damaged, "F-15I cooling: ECS, the radar still up")


## An inlet's controller and the smoke in the cockpit (TO 1F-15E-1 pp. 3-17, 3-19), and the load's gear limit.
func _inlet_smoke(tv: Node) -> void:
	await _air(tv)
	check(tv.addon.start_failure("inlet_l") == "", "F-15I inlet_l: started")
	await fly(tv, 0.5)
	var on: PackedStringArray = tv.flight.f15_cautions()
	check("L INLET" in on and "ENGINE" in on and tv.cockpit.indicators[0], "F-15I inlet_l: L INLET (%s)" % [on])
	_turn(tv, "RAMP_L", 1.0)
	await fly(tv, 0.5)
	check(not "L INLET" in tv.flight.f15_cautions(), "F-15I inlet_l: out with its ramp switch at EMERG")
	_turn(tv, "RAMP_L", 0.0)
	await _air(tv)
	check(tv.addon.start_failure("smoke_oil") == "", "F-15I smoke_oil: started")
	await fly(tv, 20.0)
	var pane: Control = tv.g_effects._smoke_pane
	check(pane != null and pane.visible and tv.g_effects.smoke > 0.6, "F-15I smoke_oil: a haze over the cockpit")
	tv.views.set_circle(tv.aircraft, 600.0, tv.views.CIRCLE)
	await frames(5)
	check(not tv.views.cockpit_like() and not pane.visible, "F-15I smoke_oil: none in an outside view")
	tv.views.set_cockpit(tv.views.COCKPIT)
	await frames(5)
	_turn(tv, "EMER_VENT", 1.0)
	await fly(tv, 18.0)
	check(tv.g_effects.smoke == 0.0 and not pane.visible, "F-15I smoke_oil: the emergency vent clears it")
	check(not tv.addon._failures_now.has("smoke_oil"), "F-15I smoke_oil: over for the recording")
	_turn(tv, "EMER_VENT", 0.0)


## The cockpit's control `node` put at `v`, as a click does.
func _turn(tv: Node, node: String, v: float) -> void:
	for e in tv.cockpit_3d.clickable._controls:
		if String(e[0].name) == node:
			tv.cockpit_3d.clickable.put(e[1], v)
			return
	check(false, "%s: a control" % node)


## The central computer, the attitude source and the air data computer (TO 1F-15E-1 pp. 3-26 to 3-28B).
func _computers(tv: Node) -> void:
	var c = tv.cockpit
	await _air(tv)
	check(tv.addon.start_failure("central_computer") == "", "F-15I central_computer: started")
	await fly(tv, 1.0)
	var up := func() -> Array: return [0, 2, 1].map(func(u: int) -> String: return c.mpd.state(u).shown)
	check(up.call() == ["AA_RDR", "ADI", "TEWS"], "F-15I central_computer: the backup formats (%s)" % [up.call()])
	check(c.hud_panel_input().get("backup", false), "F-15I central_computer: the back-up HUD")
	await fly(tv, 31.0)
	tv.cockpit_3d.clickable._system_put("sys:cc_reset!", 1.0)
	await fly(tv, 0.5)
	check(not c.cc_failed and up.call() != ["AA_RDR", "ADI", "TEWS"], "F-15I central_computer: back by CC RESET")
	await _air(tv)
	check(tv.addon.start_failure("attitude") == "", "F-15I attitude: started")
	await fly(tv, 1.0)
	check("ATTITUDE" in tv.flight.f15_cautions() and c.ins_out, "F-15I attitude: ATTITUDE, no INS")
	check(tv.addon.start_failure("central_computer") == "", "F-15I attitude and central_computer: started")
	await fly(tv, 1.0)
	var hud: Array = c.hud.real_hud_prims().get("outer", []).filter(func(p): return p.k == "text")
	var texts := hud.map(func(p) -> String: return String(p.text))
	check(
		texts.size() == 2 and texts.all(func(t: String) -> bool: return t.begins_with("R ") or t.ends_with("G")),
		"F-15I attitude and central_computer: the back-up HUD keeps the radar altitude and g (%s)" % [texts]
	)
	await _air(tv)
	check(tv.addon.start_failure("air_data") == "", "F-15I air_data: started")
	await fly(tv, 1.0)
	var alt := float(c.state.main_alt_ft)
	tv.stick = Vector2(0.0, 0.3)
	for i in 50:
		tv.stick = Vector2(0.0, 0.3)
		await fly(tv, 0.1)
	tv.stick = Vector2.ZERO
	check(c.adc_out and float(c.state.main_alt_ft) == alt, "F-15I air_data: the main altimeter stands still")
	check(absf(float(tv.flight.state().alt_ft) - alt) > 100.0, "F-15I air_data: while the jet climbs")


## The F-15s' flight control failures (TO 1F-15E-1 pp. 3-24, 3-25) through the cockpit's switches.
func _cas(tv: Node) -> void:
	await _air(tv)
	check(tv.flight.start_failure("standby_gains") == "no_standby_gains", "F-15I: no standby gains, a CAS")
	await _fail(tv, "cas_pitch")
	await fly(tv, 0.5)
	var on: PackedStringArray = tv.flight.f15_cautions()
	check(
		"CAS PITCH" in on and "CAS ROLL" in on and "FLT CONTR" in on and not "CAS YAW" in on,
		"F-15I cas_pitch: the pitch axis off, roll with it (%s)" % [on]
	)
	await fly(tv, 31.0)
	for axis in ["sys:cas_pitch", "sys:cas_roll"]:
		for v in [0.0, 1.0]:
			tv.cockpit_3d.clickable._system_put(axis, v)
			await fly(tv, 0.1)
	on = tv.flight.f15_cautions()
	check(not "CAS PITCH" in on and not "CAS ROLL" in on, "F-15I cas_pitch: the fault over, both reset (%s)" % [on])
	await _air(tv)
	await _fail(tv, "pitch_ratio")
	await fly(tv, 0.5)
	check("PITCH RATIO" in tv.flight.f15_cautions(), "F-15I pitch_ratio: PITCH RATIO")
	# Full aft stick: the buffet shakes the cockpit's view.
	await _air(tv, 0.3)
	var level: float = tv.flight.state().buffet_level
	check(level < 0.3, "F-15I: little or no buffet before the pull (%.2f)" % level)
	tv.stick = Vector2(0.0, 1.0)
	var most := 0.0
	for i in 40:
		tv.stick = Vector2(0.0, 1.0)
		await fly(tv, 0.1)
		most = maxf(most, float(tv.flight.state().buffet_level))
	check(most > 0.5, "F-15I: a full pull buffets (%.2f)" % most)
	tv.stick = Vector2.ZERO
