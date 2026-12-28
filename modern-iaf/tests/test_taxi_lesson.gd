# Lesson 1.3 "Taxi and radio" flown to the instructor's word (modern-iaf/docs/training.md §16.4), headless, for each
# jet, the F-16I and the F-15I in Hebrew too:
# - each step only once the instructor has named it: the tower, the start-up by the card's switches, the throttle at
#   the light-off RPM, the taxi light, the tower again, the brake off once cleared, the taxi out and back, the
#   shutdown; it ends in a Pass and the jet never leaves its spot before the clearance;
# - what does not end it (Sufa, Ra'am): switches out of their order, the brake off too early and on again at the
#   instructor's word, a lever that jitters at OFF, a lever left forward by the flight before or forward at the start;
# - what does: a roll that goes on without clearance, an engine turned without one, 5 s after the instructor's warning
#   has been heard out at the earliest, in both languages (`--only fails`: these alone, in every jet); the debrief says
#   how to do it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_taxi_lesson.gd --log-file <temp> [-- --jet f16i] [-- --only word|faults|fails]
extends "res://tests/test_course_lessons.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-taxi-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var jet := args[args.find("--jet") + 1] if args.has("--jet") else ""
	var only := args[args.find("--only") + 1] if args.has("--only") else ""
	for unit in UNITS:
		if jet != "" and unit != jet:
			continue
		if only == "fails":
			await _fails_in_both(unit)
			continue
		if only != "faults":
			settings().language = "en"
			await _to_the_word(unit)
		if not unit in ["f16i", "f15i"]:
			continue
		settings().language = "he"
		if only != "faults":
			await _to_the_word(unit)
		if only != "word":
			await _forgiven(unit)
			await _lever_forward(unit)
			await _fails_in_both(unit)
	Engine.time_scale = 1.0


func _moved(tv: Node, from: Vector3) -> float:
	return Vector2(tv.rig.position.x - from.x, tv.rig.position.z - from.z).length()


func _said(tv: Node, id: String) -> bool:
	return tv.addon.instructor.done.has(id)


## The turn back at the holding point to the right: the way back lies straight behind, where noise would pick the side.
func _drive(tv: Node, err: float, target_ms: float) -> void:
	super(tv, absf(err) if absf(err) > 150.0 else err, target_ms)


## The parking brake by its key (command 270): each jet's, the Baz's too.
func _brake(tv: Node) -> void:
	tv._command([270, 0, -1])


## The start-up asked for once the instructor says so.
func _cleared_to_start(tv: Node, what: String) -> void:
	check(
		await _until(tv, func(): return _said(tv, "startup"), 10.0), "%s: the instructor sends us to the tower" % what
	)
	var kb: Node = tv.addon.kneeboard
	check(kb.call_pending() and kb._marks().is_empty(), "%s: the notebook's first step is the tower's call" % what)
	var a := await _call(tv, "startup")
	check(a == "ACFT_CLEAR_TO_START" and not kb.call_pending(), "%s: start-up -> %s" % [what, a])


func _to_the_word(unit: String) -> void:
	var what := "%s %s" % [unit, settings().language]
	var tv := await _start("%s_ground_taxi" % unit, true)
	var addon: Node = tv.addon
	var from: Vector3 = tv.rig.position
	await _cleared_to_start(tv, what)
	Engine.time_scale = TIME_SCALE
	var f35: bool = unit == "f35i"
	# The card in its order up to the brake, which waits for the tower.
	await _fly_card(tv, func(it): return not it.id in addon.kneeboard.BRAKE_OFF and addon.card.phase_ok())
	if not f35:
		check(_said(tv, "rpm_f15" if unit.begins_with("f15") else "rpm"), "%s: the light-off RPM named" % what)
	var ready := func() -> bool: return _said(tv, "taxi_f35" if f35 else "taxi")
	check(await _until(tv, ready, 60.0), "%s: the instructor has us ready to taxi" % what)
	await fly(tv, 60.0)  # a slow reader: at idle with the brake on the jet stands
	check(_moved(tv, from) < 1.0 and addon.result.is_empty(), "%s: stands with the brake on" % what)
	check(addon.kneeboard._marks().is_empty(), "%s: the brake is not ringed before the clearance" % what)
	var a := await _call(tv, "taxi")
	check(a == "ACFT_TAXI_TO_RUNWAY", "%s: taxi -> %s" % [what, a])
	check(await _until(tv, func(): return _said(tv, "rolling"), 10.0), "%s: brake off and power named" % what)
	_brake(tv)
	await fly(tv, 0.5)
	check(int(tv.flight.switch("parking_brake")) == 0, "%s: the brake off" % what)
	tv.brakes = false
	tv.scripted_stick = Vector2.ZERO
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[tv.radio.runway_base]
	var path: Array = []
	for i in int(s.TaxiWayPtsFrom) - 1:
		path.append(Vector2(float(s["FromTaxiPtX%d" % i]), float(s["FromTaxiPtY%d" % i])))
	var spot: Vector3 = tv.player_world()
	check(await _taxi(tv, path, 0.0, false), "%s: at the holding point (%s)" % [what, addon._why])
	check(await _until(tv, func(): return _said(tv, "hold"), 20.0), "%s: the holding point named" % what)
	path.reverse()
	check(
		await _taxi(tv, path.slice(1) + [Vector2(spot.x, spot.y)], 0.0, false),
		"%s: back on the spot (%s)" % [what, addon._why]
	)
	check(await _until(tv, func(): return _said(tv, "back"), 20.0), "%s: the brake and the shutdown named" % what)
	_brake(tv)
	tv.scripted_stick = null
	tv.scripted_rudder = null
	await work_card(tv, what)
	var done := await _until(tv, func(): return not addon.result.is_empty(), 90.0)
	check(done and bool(addon.result.get("pass", false)), "%s: a Pass (%s)" % [what, addon.result.get("reasons")])
	check(not _said(tv, "rolling_early") and not _said(tv, "early_start"), "%s: no warning on the way" % what)


## To idle by the Throttle idle key's command, the starter turning.
func _idle(tv: Node) -> void:
	await _until(tv, func(): return float(tv.flight.state().rpm) >= float(tv.flight.state().lightoff_rpm), 60.0)
	await fly(tv, 1.0)
	tv._command([5, 0, 0])
	await _until(tv, func(): return tv.flight.state().engine_on, 60.0)


## The power and the starter, by the commands of the start-up keys.
func _turn(tv: Node, unit: String) -> void:
	if unit.begins_with("f15"):
		tv.flight.set_switch("jfs_switch", 1)
	tv._command([210, 1, 0])
	tv._command([211, 0, 0])


func _forgiven(unit: String) -> void:
	var joy: Node = root.get_node("Joystick")
	joy.last_throttle = 41
	var tv := await _start("%s_ground_taxi" % unit, true)
	check(joy.last_throttle == 0, "%s: a lever left forward is read anew at the start" % unit)
	await _cleared_to_start(tv, unit)
	for c in [213, 214]:  # the avionics and the INS before any power
		tv._command([c, 0, 0])
		await fly(tv, 1.0)
	var shown: String = tv.addon._fault_shown
	check(shown != "" and tv.addon.result.is_empty(), "%s: switches out of order do not end it (%s)" % [unit, shown])
	_turn(tv, unit)
	await fly(tv, 5.0)
	for v in [2, 3, 1, 4]:
		tv._joy_event([9, v, 0])
		await fly(tv, 0.3)
	check(
		tv.addon._fault_shown == "",
		"%s: a lever that jitters at OFF starts nothing (%s)" % [unit, tv.addon._fault_shown]
	)
	tv._joy_event([9, 0, 0])
	await _idle(tv)
	var from: Vector3 = tv.rig.position
	Engine.time_scale = 1.0
	_brake(tv)
	check(await _until(tv, func(): return _said(tv, "rolling_early"), 8.0), "%s: warned as it rolls" % unit)
	await fly(tv, 4.0)  # the line heard out, a hand on the switch
	_brake(tv)
	await fly(tv, 8.0)
	var m := _moved(tv, from)
	check(tv.addon.result.is_empty() and tv.addon._why == "", "%s: stopped in %.1f m, no fail" % [unit, m])
	tv.addon.result = {"pass": true}  # not flown on: no sortie logged at the exit


## A lever forward from the first frame starts nothing, however long the starter turns; back to OFF and up again, the
## engine lights.
func _lever_forward(unit: String) -> void:
	var tv := await _start("%s_ground_taxi" % unit, true)
	tv._joy_event([9, 41, 0])
	await _cleared_to_start(tv, unit)
	_turn(tv, unit)
	await _until(tv, func(): return float(tv.flight.state().rpm) >= float(tv.flight.state().lightoff_rpm), 60.0)
	await fly(tv, 10.0)
	check(
		tv.addon.result.is_empty() and tv.addon._why == "" and not tv.flight.state().engine_on,
		"%s: a lever forward at the start: no fail, no light-off (%s)" % [unit, tv.addon._fault_shown]
	)
	tv._joy_event([9, 0, 0])
	await fly(tv, 1.0)
	tv._joy_event([9, 10, 0])
	await _until(tv, func(): return tv.flight.state().engine_on, 60.0)
	check(tv.flight.state().engine_on and tv.addon._why == "", "%s: OFF and up again: the engine lights" % unit)
	tv.addon.result = {"pass": true}  # not flown on: no sortie logged at the exit


func _fails_in_both(unit: String) -> void:
	for lang in ["en", "he"]:
		settings().language = lang
		Engine.time_scale = 1.0
		await _fails(unit)


func _fails(unit: String) -> void:
	var tv := await _start("%s_ground_taxi" % unit, true)
	await fly(tv, 1.0)  # the flight runs: a switch thrown in its first frame can be lost
	_turn(tv, unit)
	if unit == "f35i":  # its engine turns from the ENG step, once the IPP is ready
		await fly(tv, 12.0)
		tv._command([212, 0, 0])
	await _ends(tv, unit, "no_start_clearance", "early_start")
	if unit.begins_with("f15"):  # the JFS alone, the generators off
		tv = await _start("%s_ground_taxi" % unit, true)
		await fly(tv, 1.0)
		tv.flight.set_switch("jfs_switch", 1)
		tv._command([211, 0, 0])
		await _ends(tv, unit, "no_start_clearance", "early_start")
	tv = await _start("%s_ground_taxi" % unit, true)
	await _cleared_to_start(tv, unit)
	_turn(tv, unit)
	await _idle(tv)
	_brake(tv)
	await _ends(tv, unit, "no_taxi_clearance", "rolling_early")


## The lesson ends for `why`, warned before it by the instructor's call `warning`, with its own "Next time".
func _ends(tv: Node, unit: String, why: String, warning: String) -> void:
	await _until(tv, func(): return _said(tv, warning) or tv.addon._why != "", 60.0)
	var t0: float = tv._sim_time
	await _until(tv, func(): return tv.addon._why != "" or not tv.addon.result.is_empty(), 60.0)
	var warned := _said(tv, warning)
	var heard := float(tv.addon.instructor.heard().get(warning, -1.0))
	var lang: String = settings().language
	print("%s %s %s: %.1f s after the warning began, %.1f after its end" % [unit, lang, why, tv._sim_time - t0, heard])
	check(heard > 4.9, "%s %s: %s waits for its warning to be heard" % [unit, lang, why])
	await _until(tv, func(): return not tv.addon.result.is_empty(), 20.0)
	var d: Dictionary = tv.addon.result
	check(warned and d.get("reasons", [""])[0] == why, "%s: %s after its warning (%s)" % [unit, why, d.get("reasons")])
	var tip: String = IafTraining.text("next_" + why.trim_prefix("no_"), settings().language)
	check(tip != "" and d.get("next", {}).get(lang) == tip, "%s: the debrief says how (%s)" % [unit, d.get("next")])
