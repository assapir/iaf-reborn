# A test run never sends and a developer's build is `local` (modern-iaf/docs/telemetry-plan.md §4.5, §2.2): this run
# (IAF_DEFAULT_SETTINGS=1 or CI, headless) is a test run; the game opened no folder of its own; a scratch folder with
# both answers Send starts no sender; its events are `local` though the version given is a nightly's (this is the
# editor's binary, not an exported game). Needs no game data (CI runs it on every OS).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_telemetry_quiet.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	check(IafTelemetry.test_run(), "this run is a test run")
	check(IafTelemetry.preview() == "", "the game opened no telemetry folder of its own")
	var dir := OS.get_cache_dir().path_join("iaf-test-telemetry-quiet-%d" % OS.get_process_id())
	var sends: bool = IafTelemetry.open(dir, "0.2.0-nightly.20261214+cfd7ec58")
	check(not sends, "no sender started")
	IafTelemetry.set_consent("usage", true)
	IafTelemetry.campaign("epic_fury", 2, "left")
	var p = JSON.parse_string(IafTelemetry.preview())
	var events := []
	for b in p.get("to_send", []) if p is Dictionary else []:
		events.append_array(b.events)
	check(events.size() == 1, "one event waiting (%d)" % events.size())
	if events.size() == 1:
		check(events[0].channel == "local", "a developer's build is local: %s" % events[0].channel)
	IafTelemetry.set_consent("usage", false)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	quit()
