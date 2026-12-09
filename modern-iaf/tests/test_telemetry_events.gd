# Telemetry's events (modern-iaf/docs/telemetry-plan.md §2), on a scratch telemetry folder with both answers Send (a
# test run opens none of its own, and nothing is sent: no endpoint): the start event with the computer's facts; a
# flight (mission 2012) flown a few frames and ended, its event with the frame times, the jet and the settings
# snapshot; a campaign day left; the crash page's and the watchdog's crashes, the crash page's line never in them.
# Each event passed the schema, or it would not be in the spool.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_telemetry_events.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	var dir := OS.get_cache_dir().path_join("iaf-test-telemetry-events-%d" % OS.get_process_id())
	IafTelemetry.open(dir, "dev")
	IafTelemetry.set_consent("usage", true)
	IafTelemetry.set_consent("crash", true)
	IafTelemetry.record_start("he", 1.0)
	IafTelemetry.record_start("he", 1.0)  # once per run
	var starts := _events("start")
	check(starts.size() == 1, "one start event (%d)" % starts.size())
	if starts.size() == 1:
		var e: Dictionary = starts[0]
		check(e.lang == "he" and e.os != "" and int(e.cpu_cores) > 0 and not e.mon.is_empty(), "its fields: %s" % e)
	var tv: Node = await start_mission(2012)
	await frames(30)
	tv._end_flight(false)
	await frames(5)
	var flights := _events("flight")
	check(flights.size() == 1, "one flight event (%d)" % flights.size())
	if flights.size() == 1:
		var f: Dictionary = flights[0]
		# A lesson left before its end is scored as it stands (sim_flight.gd _exit_tree): a fail.
		check(
			int(f.mission) == 2012 and f.result == "fail" and f.jet == "f16i", "the flight: %s %s" % [f.result, f.jet]
		)
		check(float(f.ft_ms.p50) > 0.0 and float(f.fps) > 0.0 and f.phase.has("start"), "its frame times")
		check(f.settings.has("preset") and f.settings.has("antialiasing"), "its settings snapshot")
	IafTelemetry.campaign("epic_fury", 2, "left")
	IafTelemetry.campaign("epic_fury", 0, "left")  # the prologue: no day
	check(_events("campaign").size() == 1, "a campaign day left")
	IafTelemetry.crash("crash_page", "Shaders failed: /home/someone/x.gdshader", "first frames")
	IafTelemetry.crash("hang", "no_frame", "")
	var crashes := _events("crash")
	check(crashes.size() == 2, "two crash events")
	if crashes.size() == 2:
		check(crashes[0].get("where") == "shaders" and crashes[0].get("step") == "first_frames", "the crash page's")
		check(crashes[1].kind == "hang" and crashes[1].get("where") == "no_frame", "the hang's")
	check(not IafTelemetry.preview().contains("someone"), "no line of the crash page sent")
	# Nothing more written at the game's end (IafTelemetry's close: the screens).
	IafTelemetry.set_consent("usage", false)
	IafTelemetry.set_consent("crash", false)
	_remove(dir)
	quit()


## The events of type `t` waiting to be sent.
func _events(t: String) -> Array:
	var p = JSON.parse_string(IafTelemetry.preview())
	var out := []
	for b in p.get("to_send", []) if p is Dictionary else []:
		out.append_array(b.events.filter(func(e): return e.t == t))
	return out


func _remove(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
