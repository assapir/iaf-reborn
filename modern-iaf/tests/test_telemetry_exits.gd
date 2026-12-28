# A lesson left or failed, as telemetry counts it, and the running mark (modern-iaf/docs/telemetry-plan.md §2.3, §2.7),
# on a scratch telemetry folder; nothing is sent (a test run never sends):
# - lesson 1.1 left by the player before its end: "quit", why "left"; left after a rule failed it: "fail", why that
#   rule;
# - the Main power key with MAIN PWR at BATT goes on to MAIN PWR (at OFF the lesson would end, failed);
# - the running mark: a sign of life outside a flight, gone once the quit begins and not made again.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_telemetry_exits.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-exits-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var dir := out.path_join("telemetry")
	IafTelemetry.open(dir, "dev")
	IafTelemetry.set_consent("usage", true)
	await _leave("")
	check(_results() == ["quit"], "a lesson the player leaves: quit (%s)" % [_results()])
	check(_whys() == ["left"], "why: left (%s)" % [_whys()])
	await _leave("hot_start")
	check(_results() == ["quit", "fail"], "a lesson left after a fail: fail (%s)" % [_results()])
	check(_whys() == ["left", "hot_start"], "why: the rule that failed it (%s)" % [_whys()])
	var mark := dir.path_join("running.json")
	var m: Dictionary = settings().load_json(mark)
	check(int(m.get("pid", 0)) == OS.get_process_id(), "the running mark is this run's")
	await create_timer(1.1, true, false, true).timeout
	IafTelemetry.alive()
	check(int(settings().load_json(mark).get("alive", 0)) > int(m.alive), "a sign of life outside a flight")
	IafTelemetry.quitting()
	IafTelemetry.alive()
	check(not FileAccess.file_exists(mark), "the quit begun: no mark, none made again")


## Lesson 1.1 flown for a moment, `fault` a start-up step's fault then ("" none), then left for the front end.
func _leave(fault: String) -> void:
	var tv := await _start("f16i_ground_cockpit", true)
	await fly(tv, 1.0)
	tv.addon._set_switch("main_power", 2, "main_power")
	var at_batt: int = tv.flight.start_position("main_power")
	tv._command([210, 0, 0])
	check(at_batt == 1 and tv.flight.start_position("main_power") == 2, "Ctrl+B at BATT: on to MAIN PWR")
	if fault != "":
		tv.addon._fault = fault
		await frames(3)
	change_scene_to_file("res://main.tscn")
	await frames(5)
	Engine.time_scale = 1.0


## The results of the flights in the spool, in order.
func _results() -> Array:
	return _sent("result")


func _whys() -> Array:
	return _sent("why")


func _sent(field: String) -> Array:
	var text := JSON.stringify(JSON.parse_string(IafTelemetry.preview()))
	var re := RegEx.create_from_string('"%s":"(\\w+)"' % field)
	return re.search_all(text).map(func(r): return r.get_string(1))
