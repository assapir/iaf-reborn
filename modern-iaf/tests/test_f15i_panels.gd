# The Ra'am's console and panel controls at work (docs/f15i.md §4.8): from the cold jet of its check ride
# (f15i_ground_check), each control moved in the cockpit and its effect checked: the VTRS panel and the trigger's first
# detent, the intercom panel's secure radio, IFF and volume controls, the fuel panel and its indicator, the flight
# control, compass and ENG format tests, the throttle levers apart, the display rockers, the pinky's countermeasure
# program; then, placed airborne, the autopilot's own modes and the paddle.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_panels.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-panels-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("f15i_ground_check", true)
	tv.addon.rules = {}
	await fly(tv, 1.0)
	tv.flight.set_switch("ext_pwr", 2)  # external power
	await fly(tv, 3.0)
	_no_f16_keys(tv)
	await _vtrs(tv)
	await _intercom(tv)
	await _fuel(tv)
	await _jfs(tv)
	await _flight_and_compass(tv)
	await _cockpit_parts(tv)
	await _autopilot(tv)
	await _emergency_ar(tv)  # last: the door open holds the autopilot off
	tv.addon.result = {"pass": true}


func _vtrs(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	var mpd = tv.cockpit.mpd
	_put(tv, "VTRS_MODE", 0.0)
	check(not mpd.vtrs_enabled(), "RECORD at UNTHREAD: the recorder off")
	_put(tv, "VTRS_MODE", 1.0)
	check(mpd.vtrs_enabled(), "RECORD at ENABLE")
	tv._press([305, 14, 1])
	await fly(tv, 90.0)
	check(bool(mpd.vtrs().recording.hud), "the trigger's first detent records the HUD")
	check(bool(c3.lamps_lit.get("vtrs_rec", false)), "the RCD light lit while it records")
	check(tv.cockpit.hud_panel_input().has("rec_s"), "the HUD shows the recording's clock time")
	tv._press([305, 15, 0])
	await fly(tv, 1.0)
	check(not bool(mpd.vtrs().recording.hud), "the trigger let go: the HUD's recording stops")
	var left := float(mpd.vtrs().tape_min)
	_put(tv, "VTRS_RESET", 1.0)
	check(float(mpd.vtrs().tape_min) > left, "RESET: the minutes counter back to a full tape")
	_put(tv, "VTRS_RESET", 0.0)


func _intercom(tv: Node) -> void:
	var ufc = tv.cockpit.ufc
	_put(tv, "RIC_CIPHER", 1.0)
	check(bool(ufc.comms_state().only), "CIPHER TEXT ONLY")
	_put(tv, "RIC_CIPHER", 0.0)
	check(not bool(ufc.comms_state().only), "CIPHER TEXT NORM")
	var line := func() -> float: return float(ufc.hear("PILOT_CALL", [], "", false).get("gain", 0.0))
	_put(tv, "RIC_MIC", 1.0)
	var on: float = line.call()
	_put(tv, "RIC_MIC", 2.0)
	check(
		int(ufc.comms_state().mic) == 2 and line.call() < 0.5 * on, "MIC at its top, RAD ORIDE: the radios turned down"
	)
	check(float(ufc.comms_state().ics) == 1.0, "MIC RAD ORIDE: the intercom as loud as it was")
	_put(tv, "RIC_MIC", 1.0)
	check(line.call() == on, "MIC ON: the radios back")
	_put(tv, "IFF_MASTER", 0.0)
	check(ufc.f15_iff_state("master") == 2, "IFF MASTER at its bottom: EMERG")
	_put(tv, "IFF_MASTER", 1.0)
	_put(tv, "IFF_ANT_SEL", 2.0)
	check(ufc.f15_iff_state("antenna") == 0, "IFF antenna at its top: UPPER")
	_put(tv, "IFF_M4_LIGHT", 0.0)
	check(ufc.f15_iff_state("reply") == 0, "the mode 4 reply switch OFF")
	_put(tv, "IFF_MODE4", 2.0)
	check(ufc.f15_iff_state("m4") == 2, "MODE 4 B")
	_put(tv, "RIC_CRYPTO", 0.0)  # its bottom: ZERO
	await fly(tv, 0.3)
	check("IFF MODE 4" in tv.cockpit_3d.jet_cautions, "the codes zeroized with mode 4 on: IFF MODE 4")
	_put(tv, "IFF_MODE4", 0.0)
	await fly(tv, 0.3)
	check(not "IFF MODE 4" in tv.cockpit_3d.jet_cautions, "MODE 4 OUT: the caution out")
	for k in [["RIC_ICS", "ics"], ["RIC_WPN", "wpn"], ["RIC_ILS", "ils"], ["RIC_TACAN", "tacan"]]:
		_put(tv, k[0], 0.2)
		check(is_equal_approx(float(ufc.comms_state()[k[1]]), 0.2), "%s turned: the %s volume" % [k[0], k[1]])
	_put(tv, "TEWS_LAUNCH_VOL", 0.3)
	check(is_equal_approx(tv.weapons.rwr.launch_volume, 0.3), "the TEWS knob's outer ring: the launch tone")


func _fuel(tv: Node) -> void:
	var fm = tv.flight
	for n in ["FUEL_CFT", "FUEL_EXT_WING", "FUEL_EXT_CTR"]:
		var sw: String = {"FUEL_CFT": "fuel_cft", "FUEL_EXT_WING": "fuel_wing", "FUEL_EXT_CTR": "fuel_ctr"}[n]
		for pos in [0, 2, 1]:
			_put(tv, n, float(pos))
			check(int(fm.switch(sw)) == pos, "%s at %d" % [n, pos])
	_put(tv, "FUEL_QTY_SEL", 0.0)
	await fly(tv, 0.3)
	var total: Label3D = tv.cockpit_3d._readouts.get("fuel_total")
	check(total != null and total.text == "06000", "the selector at BIT: TOTAL 6,000")
	var dial := tv.cockpit_3d.find_child("FUEL_QTY", true, false) as Node3D
	check(
		total.global_position.distance_to(dial.global_position) < 0.03, "the TOTAL counter stands under the fuel dial"
	)
	_put(tv, "FUEL_QTY_SEL", 1.0)
	await fly(tv, 0.3)
	check(total.text != "06000", "at FEED: the jet's total (%s)" % total.text)
	var bingo := float(fm.f15_systems().bingo_lb)
	tv.cockpit_3d.clickable.press(_row(tv, "FUEL_BINGO_SET"))
	tv.cockpit_3d.clickable.release()
	await fly(tv, 0.3)
	check(float(fm.f15_systems().bingo_lb) > bingo, "the bingo knob: the index up 100 lb")
	_put(tv, "SLIPWAY", 2.0)
	await fly(tv, 0.3)
	check(int(fm.switch("ar_oride")) == 1 and tv.refuel_door, "the slipway at ORIDE: the door open, no disconnect")
	_put(tv, "SLIPWAY", 0.0)
	await fly(tv, 0.3)
	check(int(fm.switch("ar_oride")) == 0 and not tv.refuel_door, "the slipway closed")
	check(tv.addon.start_failure("xfer_pump") == "", "a transfer pump failure can be flown")
	await fly(tv, 0.5)
	check(bool(fm.f15_systems().xfer_pump), "XFER PUMP")


## A JFS that does not start (TO 1F-15E-1 p. 3-2A): the handle again after 30 s with its switch at OFF; the running
## engines' hydraulics keep its accumulators full (JFS LOW out), and a JFS with its READY light failed runs with the
## light dark.
func _jfs(tv: Node) -> void:
	var fm = tv.flight
	var runs := func() -> bool: return bool(fm.twin_power().get("jfs_gen", false))
	var ready := func() -> bool: return bool(tv.cockpit_3d.lamps_lit.get("jfs_run", false))
	check(tv.addon.start_failure("jfs_no_start") == "", "a start fault can be flown")
	fm.set_switch("eng_master_r", 1)
	fm.set_switch("jfs_switch", 1)
	check(fm.start_step("starter_r") == "", "the handle pulled")
	await fly(tv, 5.0)
	check(not runs.call(), "the JFS does not start")
	check(not "JFS LOW" in fm.f15_cautions(), "JFS LOW out: the utility system charges the accumulators")
	fm.set_switch("jfs_switch", 0)
	await fly(tv, 32.0)
	check(tv.addon.start_failure("jfs_ready") == "", "the READY light failed")
	fm.set_switch("jfs_switch", 1)
	fm.start_step("starter_r")
	await fly(tv, 5.0)
	check(runs.call() and not ready.call(), "the second start runs, READY dark")
	fm.set_switch("jfs_switch", 0)
	await fly(tv, 5.0)
	check(not runs.call(), "the JFS off")


func _emergency_ar(tv: Node) -> void:
	var fm = tv.flight
	_put(tv, "EMER_AR_GUARD", 1.0)
	_put(tv, "EMER_AR", 1.0)
	await fly(tv, 0.3)
	check(int(fm.switch("emer_ar")) == 1 and tv.refuel_door, "EMERGENCY AIR REFUELING: the door blown open")
	check(tv.aircraft.has_node("ArDoor/Lights"), "the slipway lights and the receptacle's floodlight")
	tv._press([296, -1, 0])
	check(tv.refuel_door, "and it stays open")
	_put(tv, "SLIPWAY", 2.0)
	await fly(tv, 0.3)
	check(
		bool(tv.cockpit.state.ar.oride) and not bool(tv.cockpit_3d.lamps_lit.get("ar_rdy", false)), "ORIDE: READY out"
	)
	_put(tv, "SLIPWAY", 1.0)


func _flight_and_compass(tv: Node) -> void:
	var fm = tv.flight
	var c3 = tv.cockpit_3d
	_put(tv, "RUD_TRIM", 1.0)
	check(int(fm.switch("rud_trim")) == 20, "RUD TRIM full right")
	_put(tv, "TO_TRIM", 1.0)
	await fly(tv, 3.0)
	check(int(fm.switch("rud_trim")) == 10, "T/O TRIM centres the rudder trim")
	check(bool(c3.lamps_lit.get("to_trim_light", false)), "the T/O TRIM light")
	_put(tv, "TO_TRIM", 0.0)
	# The CAS BIT: in test on the BIT format, INCOMPLETE on the paddle.
	fm.set_switch("parking_brake", 1)
	_put(tv, "CAS_BIT", 1.0)
	await fly(tv, 1.0)
	check(tv.cockpit.cas_bit == 1, "the CAS BIT in test")
	tv.ap_paddle = true
	await fly(tv, 0.3)
	tv.ap_paddle = false
	await fly(tv, 0.3)
	check(tv.cockpit.cas_bit == 4, "the paddle: the BIT incomplete")
	_put(tv, "CAS_BIT", 0.0)


func _cockpit_parts(tv: Node) -> void:
	var fm = tv.flight
	var c3 = tv.cockpit_3d
	var left := c3.find_child("throttle_l", true, false) as Node3D
	var right := c3.find_child("throttle", true, false) as Node3D
	check(left != null and right != null, "two throttle levers")
	fm.set_switch("throttle_l", 0)
	await fly(tv, 0.5)
	check(float(c3.switches["f15i/throttle/l"]) < 0.0, "the left lever at OFF, aft of IDLE")
	# ATDP TEST on the ENG format: one ENG CONTR off puts both engines in their secondary mode.
	var ground: bool = tv.flight_state().on_ground
	tv.cockpit.mpd.atdp_press(ground, 0.0)
	await fly(tv, 0.3)
	check(int(fm.switch("atdp_test")) == 1, "ATDP TEST selected")
	# The pinky switch's program.
	tv.weapons.ews.cmds_mode(2)  # MAN
	tv._press([261, 3, 0])
	check(bool(tv.weapons.ews.cmds_state().running), "the trim switch pressed: countermeasures program 1")


# The left MPD's BRT and CONT rockers, on the engines' generators.
func _rockers(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	var screen := c3.find_child("MPD_L", true, false) as MeshInstance3D
	var mat := screen.material_override as StandardMaterial3D
	_put(tv, "PWR_MPD_L", 1.0)
	await fly(tv, 0.3)
	var lit := mat.emission_energy_multiplier
	check(lit > 0.0, "the left MPD lit (%.2f, power %d)" % [lit, tv.cockpit.power])
	_put(tv, "MPD_L_BRT", 0.25)
	await fly(tv, 0.3)
	check(mat.emission_energy_multiplier < lit * 0.5, "the left MPD's BRT rocker dims it")
	_put(tv, "MPD_L_BRT", 1.0)
	_put(tv, "MPD_L_CON", 0.25)
	await fly(tv, 0.3)
	check(mat.emission.r > 0.0, "the CONT rocker lifts the black")
	_put(tv, "MPD_L_CON", 1.0)


# Airborne at 10,000 ft, 180 m/s: coupled ground track, the radar altitude's heading hold, a steer mode that does not
# couple and the paddle.
func _autopilot(tv: Node) -> void:
	var f = tv.flight
	var pos := Vector3(tv.rig.position.x, 3048.0, tv.rig.position.z)
	tv.rig.position = pos
	f.start(settings().own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(0, 0, -180.0), airborne_flags())
	tv.gear_down = false
	tv.flaps = 0.0
	tv.brakes = false
	tv.throttle = 0.7
	await fly(tv, 3.0)
	await _rockers(tv)
	tv.cockpit.hsi_mode = 2  # GT
	tv.cockpit.hsi_crs = 90.0
	tv._on_autopilot(2)
	check(f.f15_ap_on() and tv.f15_coupled, "GT coupled")
	await fly(tv, 150.0)
	var st: Dictionary = f.state()
	var course := fposmod(90.0 - float(tv.cockpit.state.get("north", 0.0)), 360.0)  # the flight's grid
	check(
		absf(angle_difference(deg_to_rad(float(st.heading)), deg_to_rad(course))) < 0.1,
		"GT: heading %.1f on the course %.1f, bank %.1f" % [st.heading, course, st.roll]
	)
	tv.f15_ap_radar(0.0)
	check(f.f15_ap_ralt() and not tv.f15_coupled, "RDR altitude held, uncoupled")
	var hdg := float(f.state().heading)
	await fly(tv, 20.0)
	check(
		absf(float(f.state().heading) - hdg) < 3.0,
		"the heading held (%.0f, was %.0f, bank %.0f)" % [f.state().heading, hdg, f.state().roll]
	)
	tv.cockpit.hsi_mode = 2
	tv._on_autopilot(2)
	tv.cockpit.hsi_mode = 3  # ILS: not coupled
	await fly(tv, 0.5)
	check(f.f15_ap_on() and not tv.f15_coupled, "ILS: heading hold")
	var throttle: float = tv.throttle
	tv.ap_paddle = true
	await fly(tv, 0.3)
	tv.ap_paddle = false
	check(not f.f15_ap_on() and tv.autopilot.mode == 0 and tv.f15_auto_plt, "the paddle: off, AUTO PLT")
	check(is_equal_approx(tv.throttle, throttle), "the throttle left where it was")


func _put(tv: Node, n: String, v: float) -> void:
	tv.cockpit_3d.clickable.put(_row(tv, n), v)


## The clickable control row of node `n`.
func _row(tv: Node, n: String) -> Dictionary:
	for e in tv.cockpit_3d.clickable._controls:
		if String(e[0].name) == n:
			return e[1]
	check(false, "%s: a control" % n)
	return {}
