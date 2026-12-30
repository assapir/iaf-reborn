# A flight's start never hangs unseen (modern-iaf/docs/front-end.md §7 and §11): the loading finishes and the views
# warm up; a pause under the loading screen opens the crash page; a mission missing from
# the compiled list opens the crash page, whose GitHub issue link holds the failure, the step, the build, the OS, the
# GPU and the log's last lines; the timed log puts the time at the start of every line.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_start_watch.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var _fly: GDScript


func run() -> void:
	_fly = load("res://flight/fly.gd")
	var CrashPage: GDScript = load("res://menu/crash_page.gd")  # it reads the autoload: loaded once they are up
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	var tv := await _start(2012)
	check(tv != null and not tv.waiting_for_ground, "the loading finishes")
	check(s.loading_step == "first frames", "the first frames after the loading are still the start")
	await frames(3)
	check(not paused and tv._loading == null, "the flight runs, the loading screen gone")
	check(not s.crashed, "no crash page")
	check(tv != null and tv._views_warmed == 2, "the views warmed (the external view drawn, then the cockpit)")
	await frames(tv.FIRST_FRAMES)
	check(s.loading_step == "", "after %d frames the start is over (paused or not)" % tv.FIRST_FRAMES)
	var lines := "\n".join(s.timed_log.tail())
	check("loading: first world frame drawn at" in lines, "the first world frame's time logged")
	check(
		RegEx.create_from_string("shaders: [1-9]\\d* in use, 0 failed, 0 shader errors").search(lines) != null,
		"the shaders in use checked after the first frames, none failed"
	)

	# The sim bench's BENCH_BEST (2026-11-11: the original's cloud art and imagery it set were refused, the refusal
	# opened the crash page at the start, read as a loading hung after "frame"): the sim's own values, a start to the
	# loading's end with the views warmed.
	var best: Dictionary = load("res://tests/_flight_bench.gd").best()
	check(not best.is_empty(), "BENCH_BEST in the sim: %s" % best)
	check(not best.has("textured_sky") and not best.has("imagery_israel"), "BENCH_BEST asks for no original data")
	var keep := {}
	for k in best:
		keep[k] = s.get(k)
		s.set(k, best[k])
	tv = await _start(2012)
	check(tv != null and not tv.waiting_for_ground and not s.crashed, "BENCH_BEST: the loading done, no crash page")
	check(tv != null and tv._views_warmed == 2, "BENCH_BEST: the views warmed")
	for k in keep:
		s.set(k, keep[k])

	# A shader that does not compile, after the first frames: the check names it and opens the crash page.
	var bad := ShaderMaterial.new()
	bad.shader = Shader.new()
	bad.shader.code = "shader_type spatial;\nuniform float a;\nvoid fragment() { ALBEDO = vec3(a) + nope; }"
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = bad
	tv.add_child(mi)
	s.flight_drawn(tv)
	await frames(1)
	check(s.crashed and "Shaders failed" in root.get_node("Crash").get_child(0).what, "a failed shader is a crash")
	mi.free()
	s.timed_log.shader_errors.clear()
	_dismiss()

	# A pause under the loading screen: the watchdog opens the crash page.
	_fly.start(2012)
	tv = null
	while tv == null or tv.get("_loading") == null or tv.get("flight") == null:
		await process_frame
		tv = current_scene
	paused = true
	await frames(3)
	check(s.crashed and root.has_node("Crash"), "a pause under the loading screen opens the crash page")
	var page: Control = root.get_node("Crash").get_child(0) if root.has_node("Crash") else null
	check(page != null and "loading stopped" in page.what, "the page names the stopped loading (%s)" % page.what)
	check(page != null and page.step != "", "the page names the step (%s)" % page.step)
	var shown: Label = page.find_child("Step", true, false) if page != null else null
	check(
		(
			shown != null
			and shown.text.ends_with(CrashPage.step_text(page.step, s.strings("res://menu/strings")))
			and not shown.text.ends_with(page.step)
		),
		"the step by its loading-screen name (%s)" % (shown.text if shown != null else "")
	)
	var he_s: Dictionary = s.strings("res://menu/strings", "he")
	check(CrashPage.step_text("terrain, after tiles", he_s) == he_s.loading_terrain, "a sub-step by its step, Hebrew")
	check(CrashPage.step_text("first frames", he_s) == he_s.loading_first_frames, "the first frames, Hebrew")
	check(CrashPage.step_text("odd", he_s) == "odd", "an unknown step as logged")
	_dismiss()

	# A quit under the loading screen (the window's close request, Settings.quit: quitting, then the tree paused): the
	# quit's pause, not a hang (2026-12-03: renders closed on the desktop read as Nevatim's loading hung).
	_fly.start(2012)
	tv = null
	while tv == null or tv.get("_loading") == null or tv.get("flight") == null:
		await process_frame
		tv = current_scene
	s.quitting = true
	paused = true
	await frames(3)
	check(not s.crashed and not root.has_node("Crash"), "a quit under the loading screen opens no crash page")
	s.quitting = false
	_dismiss()

	# An error logged during the loading (the Mac's cloud textures, 2026-11-11): the crash page once, over the loading,
	# which stops under it (the tree paused); a second error opens no second page.
	_fly.start(2012)
	tv = null
	while tv == null or tv.get("_loading") == null or tv.get("flight") == null:
		await process_frame
		tv = current_scene
	push_error("a test error while loading")
	await frames(3)
	push_error("a second test error")
	await frames(3)
	var pages := root.get_children().filter(func(n): return n.name.begins_with("Crash"))
	check(s.crashed and pages.size() == 1, "an error during the loading opens one crash page (%d)" % pages.size())
	page = pages[0].get_child(0) if pages.size() == 1 else null
	check(page != null and "a test error while loading" in page.what, "the page names the error")
	check(paused and tv.waiting_for_ground, "the loading stopped under the page")
	_dismiss()

	# The sound device goes away during the loading (Godot's driver logs it from its own thread, then opens the device
	# again): the flight loads on.
	_fly.start(2012)
	tv = null
	while tv == null or tv.get("_loading") == null or tv.get("flight") == null:
		await process_frame
		tv = current_scene
	var none: Array[ScriptBacktrace] = []
	var driver := "drivers/wasapi/audio_driver_wasapi.cpp"
	var t := Thread.new()
	t.start(
		func(): s.timed_log._log_error("thread_func", driver, 778, "", "WASAPI: GetBufferSize error", false, 0, none)
	)
	t.wait_to_finish()
	var by := Time.get_ticks_msec() + 120000
	while tv.waiting_for_ground and not s.crashed and Time.get_ticks_msec() < by:
		await process_frame
	check(not s.crashed and not tv.waiting_for_ground, "a lost sound device during the loading: the flight loads on")

	# A mission the compiled list lacks.
	_fly.start(99999)
	await frames(2)
	check(s.crashed and root.has_node("Crash"), "a missing mission opens the crash page")
	page = root.get_node("Crash").get_child(0) if root.has_node("Crash") else null
	var url: String = page.issue_url() if page != null else ""
	check(
		url.begins_with(CrashPage.ISSUES + "?title=No%20Modern%20IAF%20mission%2099999"),
		"the issue's title: %s" % url.left(120)
	)
	for field in ["What%20failed", "Build", "Godot", OS.get_name().uri_encode(), "GPU", "last"]:
		check(field in url, "the issue's body holds %s" % field)
	check(url.length() <= CrashPage.URL_MAX, "the link within %d characters (%d)" % [CrashPage.URL_MAX, url.length()])
	check(
		page.find_child("Report", true, false) != null and page.find_child("Quit", true, false) != null,
		"Report and Quit"
	)
	var long: Array[String] = []
	for i in 400:
		long.append("%03d a long log line to cut %s" % [i, "x".repeat(60)])
	var cut: String = CrashPage.issue_link("x", "", long)
	check(cut.length() <= CrashPage.URL_MAX and "399%20a%20long" in cut, "a long log cut from its oldest lines")
	_dismiss()
	# In Hebrew the log's path is one left-to-right run (an isolate) inside the line.
	s.language = "he"
	var hp: Control = CrashPage.new()
	hp.log_path = "/home/x/logs/godot.log"
	root.add_child(hp)
	await frames(1)
	var log_line: Label = hp.find_child("Log", true, false)
	check(log_line != null and "\u2066/home/x/logs/godot.log\u2069" in log_line.text, "Hebrew: the log path isolated")
	hp.free()
	s.language = "en"

	# The bisect switch (IAF_SAFE / --safe, front-end.md §11.1): each name turns its feature off.
	OS.set_environment("IAF_SAFE", "sky, water,nothing")
	check(s.parse_safe() == PackedStringArray(["sky", "water"]), "IAF_SAFE read, an unknown name left out")
	OS.set_environment("IAF_SAFE", "all")
	check(s.parse_safe().size() == s.SAFE.size(), "all = every name")
	OS.set_environment("IAF_SAFE", "")
	s.antialiasing = "temporal"
	s.upscaling = "quality"
	s.safe = s.parse_safe()
	s._apply_profile()
	check(s.sky == "atmospheric" and s.cockpit_at_origin() and s.hud_daylight(), "no IAF_SAFE: the features on")
	s.safe = PackedStringArray(s.SAFE.keys())
	s._apply_profile()
	for n in s.SAFE:
		for key in s.SAFE[n]:
			check(s.get(key) == s.SAFE[n][key], "%s: %s is %s" % [n, key, s.SAFE[n][key]])
	check(not s.cockpit_at_origin(), "cockpit_origin: the cockpit in the flight's world")
	check(not s.hud_daylight(), "hudglow: the HUD drawn over the scene, not added")
	check(s.safe_off("glass"), "glass off")
	# The headless renderer keeps no shader globals: the value checked where one draws.
	var patches = RenderingServer.global_shader_parameter_get("terrain_patches")
	check(
		patches == 0.0 or (patches == null and DisplayServer.get_name() == "headless"),
		"patches: the colour patches off"
	)
	var cfg: ConfigFile = s.write_config()
	var section: String = s.PREFS.keys().filter(func(k): return "antialiasing" in s.PREFS[k])[0]
	check(cfg.get_value(section, "antialiasing", "") == "temporal", "the settings file keeps the player's values")
	s.antialiasing = "fxaa"  # changed in Preferences during the run: the player's
	cfg = s.write_config()
	check(cfg.get_value(section, "antialiasing", "") == "fxaa", "a setting changed during the run saved as changed")
	s.antialiasing = "msaa4"
	tv = await _start(2012)
	check(tv != null and tv.cockpit_origin == null, "all safe: a flight starts, its cockpit in the flight's world")
	var c3d: Node = tv.cockpit_3d if tv != null else null
	check(c3d == null or c3d._glass == null or not c3d._glass.visible, "all safe: no combiner glass")
	check(tv != null and tv.cockpit.hud.material == null, "all safe: the HUD drawn plain")
	await frames(tv.FIRST_FRAMES if tv != null else 1)
	check(not s.crashed, "all safe: no crash page")
	s.safe = PackedStringArray()

	# The timed log: the time at the start of every line kept.
	var tail: Array[String] = s.timed_log.tail()
	var rx := RegEx.create_from_string("^\\d\\d:\\d\\d:\\d\\d\\.\\d\\d\\d ")
	check(not tail.is_empty() and tail.all(func(l): return rx.search(l) != null), "every log line starts with its time")


func _start(id: int) -> Node:
	_fly.start(id)
	var tv: Node = null
	var t0 := Time.get_ticks_msec()
	await process_frame
	while (tv == null or tv.get("flight") == null or tv.waiting_for_ground) and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
		tv = current_scene
	return tv


func _dismiss() -> void:
	var s := settings()
	if root.has_node("Crash"):
		root.get_node("Crash").free()
	s.crashed = false
	paused = false
	await frames(1)
