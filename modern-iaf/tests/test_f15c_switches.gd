# The F-15C Baz's own switches (docs/research/f15baz.md §10), headless, on the Baz's flight model with its cockpit:
# each is thrown and its effect checked. ATT HOLD and ALT HOLD (click and Ctrl + Shift + H / L), the gear warning with
# its tone silence button, the right console's and instruments' light knobs.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15c_switches.gd --log-file <temp>
extends "res://tests/test_f15c_cockpit.gd"  # its Baz and _start_baz


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15c-switches-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start_baz("f15i_ground_check")
	tv.addon.rules = {}
	await fly(tv, 1.0)
	tv._command([200, 0, 0])  # the start
	for k in 90:
		if tv.cockpit.power >= 2:
			break
		await fly(tv, 1.0)
	_no_f16_keys(tv)
	await _holds(tv)
	await _gear_warning(tv)
	await _lights(tv)
	await _inlets(tv)
	tv.addon.result = {"pass": true}


## The Baz in the air at 1500 m with the gear up, at `v` m/s (Godot's frame).
func _air(tv: Node, v: Vector3) -> void:
	var pos := Vector3(tv.rig.position.x, 1500.0, tv.rig.position.z)
	tv.rig.position = pos
	var flags := airborne_flags(true)
	flags.f15_variant = "f15c"  # the Baz, as its flight sets it
	flags.sixdof_data = settings().sixdof_data()
	var err: String = tv.flight.start(settings().own_dir(), "F-15C", pos, Vector3.ZERO, v, flags)
	check(err == "" and tv.flight.switch("att_hold") >= 0, "the Baz flies (%s)" % err)
	tv.gear_down = false
	tv.throttle = 0.6
	await fly(tv, 1.0)


func _rule(tv: Node, n: String) -> Dictionary:
	for e in tv.cockpit_3d.clickable._controls:
		if e[0].name == n:
			return e[1]
	check(false, "%s: clickable" % n)
	return {}


## A failed inlet lights its own lamp on the caution panel and MASTER CAUTION; its ramp switch at EMERG puts it out.
func _inlets(tv: Node) -> void:
	var c3d = tv.cockpit_3d
	for side: String in ["l", "r"]:
		var other := "r" if side == "l" else "l"
		await _air(tv, Vector3(0, 0, -200))
		check(tv.addon.start_failure("inlet_" + side) == "", "inlet_%s: started" % side)
		await fly(tv, 0.5)
		check(
			(
				c3d._lamp_on("jet_%s_inlet" % side)
				and not c3d._lamp_on("jet_%s_inlet" % other)
				and tv.cockpit.indicators[0]
			),
			"inlet_%s: its INLET lamp alone, MASTER CAUTION" % side
		)
		await _throw(tv, "RAMP_" + side.to_upper(), 1.0)
		check(not c3d._lamp_on("jet_%s_inlet" % side), "inlet_%s: out with its ramp switch at EMERG" % side)
		await _throw(tv, "RAMP_" + side.to_upper(), 0.0)
	var node: Dictionary = c3d.meta.lamps
	for n: String in ["caution_0_5", "caution_1_3"]:
		check(node.has(n) and c3d.find_child(n, true, false) != null, "%s: a lamp of the model" % n)


func _throw(tv: Node, n: String, to: float) -> void:
	tv.cockpit_3d.clickable.put(_rule(tv, n), to)
	await fly(tv, 0.3)


func _key(tv: Node, k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.ctrl_pressed = true
	e.shift_pressed = true
	e.pressed = true
	tv._unhandled_input(e)
	await fly(tv, 0.3)


func _holds(tv: Node) -> void:
	await _air(tv, Vector3(0, 0, -220.0))
	await _throw(tv, "BAZ_ALT_HOLD", 1.0)
	check(tv.flight.switch("alt_hold") == 0, "ALT HOLD without ATT HOLD stays off")
	await _throw(tv, "BAZ_ALT_HOLD", 0.0)
	await _throw(tv, "BAZ_ATT_HOLD", 1.0)
	check(tv.flight.switch("att_hold") == 1, "ATT HOLD on")
	await _throw(tv, "BAZ_ALT_HOLD", 1.0)
	check(tv.flight.switch("alt_hold") == 1, "ALT HOLD on")
	await _key(tv, KEY_L)
	check(tv.flight.switch("alt_hold") == 0 and tv.flight.switch("att_hold") == 1, "Ctrl + Shift + L: ALT HOLD off")
	await _key(tv, KEY_H)
	check(tv.flight.switch("att_hold") == 0, "Ctrl + Shift + H: ATT HOLD off")
	await _key(tv, KEY_H)
	check(tv.flight.switch("att_hold") == 1, "and on again")
	# A CAS axis off: the holds drop, the switch goes back and AUTO PLT lights.
	tv.flight.set_switch("cas_yaw", 0)
	await fly(tv, 0.5)
	check(tv.flight.switch("att_hold") == 0 and tv.f15_auto_plt, "a CAS axis off: ATT HOLD off, AUTO PLT")
	check(tv.cockpit_3d.clickable.value(_rule(tv, "BAZ_ATT_HOLD")) < 0.5, "its switch back")
	tv.flight.set_switch("cas_yaw", 1)


## Low, slow and gear up: trimmed level, the throttles back let it sink until the gear warning.
func _sink(tv: Node) -> void:
	await _air(tv, Vector3(0, 0, -90.0))
	tv.throttle = 0.0
	for k in 60:
		if tv.flight.f15_systems().gear_warning:
			break
		await fly(tv, 0.25)


func _gear_warning(tv: Node) -> void:
	await _air(tv, Vector3(0, 0, -200.0))
	check(not tv.flight.f15_systems().gear_warning and not tv.flight.gear_tone(), "no warning in level fast flight")
	await _sink(tv)
	check(tv.flight.f15_systems().gear_warning and tv.flight.gear_tone(), "low, slow, descending, gear up")
	check(tv.sounds._horn != null, "the tone sounds")
	await _key(tv, KEY_W)
	check(tv.flight.f15_systems().gear_warning and not tv.flight.gear_tone(), "silenced, the light stays")
	check(tv.sounds._horn == null, "Ctrl + Shift + W: the tone stops")
	# The button clicked: the tone brought on again.
	await _sink(tv)
	check(tv.flight.gear_tone(), "the tone again in a new sink")
	await _throw(tv, "BAZ_TONE_SIL", 1.0)
	check(not tv.flight.gear_tone(), "the button's click silences it")


func _lights(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	for n: String in ["BAZ_LT_CONSOLE_R", "BAZ_LT_AUX", "BAZ_LT_ENG"]:
		var before: float = c3._night_gains.y
		await _throw(tv, n, 0.0)
		check(c3._night_gains.y < before, "%s down: the labels dimmer (%.2f to %.2f)" % [n, before, c3._night_gains.y])
