# The Ra'am's left wall switches at work (docs/f15i.md §4.1): from the cold jet of its check ride (f15i_ground_check),
# FLYUP ENABLE sets the TF's manual flyup; the armament safety switch's OVERRIDE holds the safety off with the gear
# handle down and drops to SAFE when the handle goes up (release.rs armt_override_held); SEAT ADJUST held UP raises the
# eye, and stops at the top of its travel; the standby compass rides the canopy.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_wall.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-wall-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("f15i_ground_check", true)
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var cl = tv.cockpit_3d.clickable
	# The standby compass on the canopy's front frame (tools/f15i/arch.py): it rises with the canopy, its card turns.
	var card := tv.cockpit_3d.find_child("compass_card", true, false) as Node3D
	check(card != null, "the standby compass has its card")
	if card != null:
		check(card.get_parent().get_parent().name == "canopy_frame", "the compass hangs on the canopy's frame")
		var nose: Vector3 = -tv.aircraft.global_transform.basis.z
		var off := rad_to_deg(angle_difference(card.transform.basis.get_euler().y, atan2(nose.x, -nose.z)))
		check(absf(off) < 8.0, "the card shows the jet's heading (%.1f deg off, the variation in it)" % off)
	var nav = tv.weapons.nav
	check(nav != null, "the Ra'am has its navigation pod")
	if nav != null:
		cl.put(_row(cl, "FLYUP_ENABLE"), 1.0)
		check(nav.man_flyup, "FLYUP ENABLE on: the manual flyup armed")
		cl.put(_row(cl, "FLYUP_ENABLE"), 0.0)
		check(not nav.man_flyup, "FLYUP ENABLE off: disarmed")
	# NCTR ENABLE and EWWS ENABLE (A3): the COOLIE inboard activates each only after its switch; the Ra'am's jammer
	# (the J key) needs the EWWS active.
	var w = tv.weapons
	check(w.ews != null and w.ecm_fitted, "the Ra'am has the EW set and the jammer")
	check(w.ewws_blocks_jammer(), "the jammer is refused with the EWWS off")
	check(w.ewws_nctr_activate().begins_with("NCTR / EWWS not"), "COOLIE inboard: nothing enabled, nothing happens")
	cl.put(_row(cl, "NCTR_ENABLE"), 1.0)
	cl.put(_row(cl, "EWWS_ENABLE_GUARD"), 1.0)
	cl.put(_row(cl, "EWWS_ENABLE"), 1.0)
	check(bool(w.ews.ewws_state().enable), "EWWS ENABLE on")
	var said: String = w.ewws_nctr_activate()
	check(said.contains("EWWS ON") and said.contains("NCTR ON"), "COOLIE inboard activates both (%s)" % said)
	check(w.ewws_active() and not w.ewws_blocks_jammer(), "the EWWS active: the jammer may go on")
	check(w.ewws_nctr_activate().contains("EWWS OFF") and not w.ewws_active(), "COOLIE inboard again: off")
	w.ewws_nctr_activate()
	cl.put(_row(cl, "EWWS_ENABLE_GUARD"), 0.0)
	check(not bool(w.ews.ewws_state().enable) and not w.ewws_active(), "the guard down: ENABLE off, EWWS off")
	cl.put(_row(cl, "NCTR_ENABLE"), 0.0)
	tv.flight.set_switch("ext_pwr", 2)  # external power, for the solenoid
	await fly(tv, 0.5)
	check(tv.gear_down, "on the ground the gear handle is down")
	cl.put(_row(cl, "ARMT_SAFETY_ORIDE"), 1.0)
	await fly(tv, 0.3)
	check(tv.weapons.safety_off, "OVERRIDE with the gear handle down: held")
	check(tv.weapons.armt_switch, "the jet has the armament safety switch")
	tv.gear_down = false
	await fly(tv, 0.3)
	check(not tv.weapons.safety_off, "the gear handle up: the switch drops to SAFE")
	check(cl.system_value("armt_oride") == 0.0, "the switch shown at SAFE")
	tv.gear_down = true
	var h0: float = tv.seat_h
	tv.cockpit_3d.switches[_row(cl, "SEAT_ADJUST").prop] = 2.0
	await fly(tv, 1.0)
	check(tv.seat_h > h0 + 0.01, "SEAT ADJUST held UP: the seat rises (%.3f m)" % tv.seat_h)
	await fly(tv, 5.0)
	check(is_equal_approx(tv.seat_h, tv.SEAT_TRAVEL / 2.0), "the seat stops at the top of its travel")
	tv.cockpit_3d.switches[_row(cl, "SEAT_ADJUST").prop] = 1.0
	tv.addon.result = {"pass": true}


## The clickable control row of node `n`.
func _row(cl, n: String) -> Dictionary:
	for e in cl._controls:
		if String(e[0].name) == n:
			return e[1]
	check(false, "%s: a control" % n)
	return {}
