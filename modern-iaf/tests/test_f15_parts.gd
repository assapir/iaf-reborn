# The F-15s' cockpit parts (docs/f15i.md §4.1, docs/research/f15baz.md §3.3), headless, on the Baz and the Ra'am from a
# cold jet: the instruments' OFF flags (no power, power, the air data computer failed), the seat's safety lever and
# the standby attitude's knob moved by a click and by their keys, the ejection handles held by the lever, the Ra'am's
# tone silence button.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15_parts.gd --log-file <temp>
extends "res://tests/test_f15c_switches.gd"  # its _air, _throw, _key and _sink

const ADC := {"f15c": ["ASI_FLAG", "MACH_FLAG", "ALT_FLAG", "VVI_FLAG"], "f15i": ["AOA_FLAG", "VVI_FLAG"]}
const POWER := {"f15c": ["AOA_FLAG", "SBY_ADI_FLAG"], "f15i": ["SBY_ADI_FLAG"]}


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15-parts-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	for jet: String in ["f15c", "f15i"]:
		var tv: Node
		if jet == "f15c":
			tv = await _start_baz("f15i_ground_check")
		else:
			tv = await _start_raam("f15i_ground_check")
		tv.addon.rules = {}
		await fly(tv, 1.0)
		await _parts(tv, jet)
		tv.addon.result = {"pass": true}


func _start_raam(name: String) -> Node:
	var s := settings()
	var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(name + ".json"))
	fly_gd.set_jet(m)
	s.arm_loadouts = {}
	Engine.time_scale = 1.0
	var tv: Node = await start_mission(int(m.sim.menu_id))
	tv.addon.out_dir = out
	Engine.time_scale = TIME_SCALE
	return tv


## How far the node `n` stands from its place in the model (model units, about half the real size).
func _off(tv: Node, n: String) -> float:
	for e: Array in tv.cockpit_3d._anims:
		if e[0].name == n:
			return e[0].position.distance_to(e[1].origin)
	check(false, "%s: in the model" % n)
	return 0.0


## The flags `names` in view (at their place in the model, over the face) or all behind their faces.
func _flags(tv: Node, names: Array, shown: bool, when: String) -> void:
	for n: String in names:
		check((_off(tv, n) < 0.0005) == shown, "%s, %s: %s" % [when, n, "in view" if shown else "behind the face"])


func _click_part(tv: Node, n: String) -> void:
	tv.cockpit_3d.clickable.press(_rule(tv, n))
	tv.cockpit_3d.clickable.release()
	await fly(tv, 0.3)


func _parts(tv: Node, jet: String) -> void:
	var c3d = tv.cockpit_3d
	_flags(tv, ADC[jet] + POWER[jet], true, "%s without power" % jet)
	# The lever: LOCKED on the cold jet, a click and the key each move it.
	var lever: Node3D = c3d.find_child("SEAT_SAFETY", true, false)
	var locked := lever.basis
	check(tv.flight.switch("seat_arm") == 0, "%s cold: the lever at LOCKED" % jet)
	for k in 3:
		tv.cockpit_3d.clickable.press(_rule(tv, "EJECT_HANDLE"))
		tv.cockpit_3d.clickable.release()
	check(not tv.ejected, "%s: at LOCKED three pulls of the handles do nothing" % jet)
	await _click_part(tv, "SEAT_SAFETY")
	check(tv.flight.switch("seat_arm") == 1, "%s: a click arms the seat" % jet)
	var turned := rad_to_deg((lever.basis * locked.inverse()).get_rotation_quaternion().get_angle())
	check(absf(turned - 115.4) < 1.0, "%s: the lever lies aft and down (%.1f deg)" % [jet, turned])
	await _key(tv, KEY_E)
	check(tv.flight.switch("seat_arm") == 0 and lever.basis.is_equal_approx(locked), "%s: its key locks it again" % jet)
	await _key(tv, KEY_E)
	# The knob: held, it cages.
	tv._command([200, 0, 0])
	for k in 90:
		if tv.cockpit.power >= 2:
			break
		await fly(tv, 1.0)
	await fly(tv, 0.5)
	_flags(tv, ADC[jet] + POWER[jet], false, "%s with power" % jet)
	c3d.clickable.press(_rule(tv, "SBY_CAGE"))
	await fly(tv, 0.3)
	check(tv.flight.switch("sby_cage") == 1 and _off(tv, "SBY_CAGE") > 0.004, "%s: the knob held out cages" % jet)
	_flags(tv, ["SBY_ADI_FLAG"], true, "%s caged" % jet)
	c3d.clickable.release()
	await fly(tv, 0.3)
	check(tv.flight.switch("sby_cage") == 0 and _off(tv, "SBY_CAGE") < 0.0005, "%s: let go it is free" % jet)
	_flags(tv, ["SBY_ADI_FLAG"], false, "%s let go" % jet)
	if jet == "f15c":
		await _air(tv, Vector3(0, 0, -200))
	else:
		await _air_raam(tv, Vector3(0, 0, -200))
	check(tv.addon.start_failure("air_data") == "", "%s: the air data computer fails" % jet)
	await fly(tv, 0.5)
	_flags(tv, ADC[jet], true, "%s without air data" % jet)
	_flags(tv, POWER[jet], false, "%s without air data" % jet)
	if jet == "f15i":
		await fly(tv, 1.0)
		check(tv.flight.gear_tone(), "f15i: the tone sounds without air data")
		await _click_part(tv, "TONE_SIL")
		check(not tv.flight.gear_tone(), "f15i: the button silences it")
	for k in 3:
		tv.cockpit_3d.clickable.press(_rule(tv, "EJECT_HANDLE"))
		tv.cockpit_3d.clickable.release()
	check(tv.ejected, "%s: at ARMED three pulls eject" % jet)


func _air_raam(tv: Node, v: Vector3) -> void:
	var pos := Vector3(tv.rig.position.x, 1500.0, tv.rig.position.z)
	tv.rig.position = pos
	var err: String = tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3.ZERO, v, airborne_flags(true)
	)
	check(err == "", "the Ra'am flies (%s)" % err)
	tv.gear_down = false
	tv.throttle = 0.6
	await fly(tv, 1.0)
