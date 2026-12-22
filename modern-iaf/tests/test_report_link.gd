# Settings → General → Report a problem (modern-iaf/docs/front-end.md §11): the row in English and Hebrew, and its
# prefilled GitHub issue (report_url: read, never pressed, which opens the browser): no title, an empty prompt, the
# build, the OS, the GPU, the log's last lines; the home folder reads "~", in the crash page's title too. With SHOT_DIR
# set and a real render it also saves the two pictures:
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_report_link.gd --log-file <temp>
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> --path modern-iaf \
#     --resolution 1920x1080 -s ../modern-iaf/tests/test_report_link.gd
extends "res://../tests/godot/base.gd"


func run() -> void:
	var s := settings()
	var shots := OS.get_environment("SHOT_DIR")
	change_scene_to_file("res://main.tscn")
	await frames(8)
	var fe: Control = current_scene
	fe.close_modal()
	for lang in ["en", "he"]:
		s.language = lang
		fe.pref_group = "general"
		fe.show_page("prefs")
		fe._about("report_problem")
		await frames(8)
		var row: Control = fe.find_child("Pref_report_problem", true, false)
		check(row != null and row.find_child("Control", true, false) is Button, "%s: General has the row" % lang)
		for key in ["report_problem", "report_problem_about"]:
			check(fe.strings.has(key) and fe.s(key) != "", "%s: the string %s" % [lang, key])
		check(fe.find_child("AboutText", true, false).text == fe.s("report_problem_about"), "%s: the pane" % lang)
		if shots != "":
			var path := shots.path_join("general_%s.png" % lang)
			check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
	s.language = "en"
	check(fe.has_method("_act_report_problem"), "the button's action exists")
	check(not s.has_setting("report_problem"), "the row is no setting (the logs, telemetry)")

	var CrashPage: GDScript = load("res://menu/crash_page.gd")
	print("report link probe")
	var url: String = fe.report_url()
	check(url.begins_with(CrashPage.ISSUES + "?title=&body="), "a new issue, its title empty: %s" % url.left(80))
	var body := url.get_slice("&body=", 1).uri_decode()
	check(body.begins_with("**What happened:**\n\n"), "the empty prompt first")
	for field in ["**Build:**", "**OS:** " + OS.get_name(), "**GPU:**", "report link probe"]:
		check(field in body, "the body holds %s" % field)
	check(not "What failed" in body and not "**Step:**" in body, "no failure, no step")

	# The home folder, by either variable and either slash.
	var was := {}
	for k in ["HOME", "USERPROFILE"]:
		was[k] = OS.get_environment(k)
	OS.set_environment("HOME", "/home/dana")
	OS.set_environment("USERPROFILE", "C:\\Users\\Dana")
	var lines: Array[String] = [
		"blackbox: /home/dana/.local/a.jsonl",
		"C:\\Users\\Dana\\b",
		"c:/users/dana/c",
		"assets: /run/media/dana/disk/iaf | x",
		"/media/Dana: full",
		"/x/danas/y",
		'"C:\\\\Users\\\\Dana\\\\d"',
		"C:\\Users\\DANALO~1\\AppData\\e"
	]
	var link: String = CrashPage.issue_link("No file /home/dana/x", "", lines).uri_decode()
	for k in was:
		OS.set_environment(k, was[k])
	check(not "dana" in link.to_lower().replace("/x/danas/y", ""), "no user name in the issue")
	check("/run/media/~/disk/iaf | x" in link and "/x/danas/y" in link, "a drive's folder of that name, no other word")
	check("~\\AppData\\e" in link, "the short form of a Windows home reads ~ too")
	check("title=No file ~/x" in link and "blackbox: ~/.local/a.jsonl" in link, "the home folder reads ~")
