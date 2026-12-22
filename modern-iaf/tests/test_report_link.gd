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

	# The home folder and the user name, whole lines: a check that a name is absent misses a part of it ("~LO~1").
	var keys := ["HOME", "USERPROFILE", "USERNAME", "USER", "LOGNAME", "COMPUTERNAME", "HOSTNAME"]
	var was := {}
	for k in keys:
		was[k] = OS.get_environment(k)
		OS.set_environment(k, "")
	# [HOME, USERPROFILE, USERNAME, the line, the line in the issue]
	var win := "C:\\Users\\Dana"
	for c in [
		["/home/dana", win, "", "blackbox: /home/dana/.local/a.jsonl", "blackbox: ~/.local/a.jsonl"],
		["/home/dana", win, "", "C:\\Users\\Dana\\b", "~\\b"],
		["/home/dana", win, "", "c:/users/dana/c", "~/c"],
		["/home/dana", win, "", "c:\\users/dana\\c", "~\\c"],
		["/home/dana", win, "", '"C:\\\\Users\\\\Dana\\\\d"', '"~\\\\d"'],
		["/home/dana", win, "", "/home/dana is full, /home/dana.", "~ is full, ~."],
		["/home/dana", win, "", "assets: /run/media/dana/disk/iaf | x", "assets: /run/media/~/disk/iaf | x"],
		["/home/dana", win, "", "/media/Dana: full", "/media/~: full"],
		["/home/dana", win, "", "/x/danas/y", "/x/danas/y"],
		["/home/dana", win, "", "dana@box, owner 'dana', /x/dana_old", "~@box, owner '~', /x/~"],
		# A longer name that starts like the home's: hidden whole.
		["/home/dana", win, "", "C:\\Users\\DANALO~1\\AppData\\e", "~\\AppData\\e"],
		["/home/dana", win, "", "C:\\Users\\Dana.CORP\\e", "~\\e"],
		["/home/dana", win, "", "C:\\Users\\Dana Lowe\\e", "~\\e"],
		["/home/dana", win, "", "/home/danalowe/x", "~/x"],
		["", "D:\\Profiles\\Dana", "", "D:\\Profiles\\DANALO~1\\x", "D:\\Profiles\\~\\x"],
		# Short names anywhere, at a line's end too.
		["", win, "", 'E:\\Temp\\DANALO~1\\x | "E:/T/DANA~1.LOW"', 'E:\\Temp\\~\\x | "E:/T/~"'],
		["", win, "", "TEMP=C:\\Users\\JOHNSM~1", "TEMP=~"],
		# Spaces, an apostrophe, Hebrew, regex characters, two letters.
		["", "D:\\Dana Lowe", "", "D:\\Dana Lowe\\x D:/dana%20lowe/y /z/Dana+Lowe/", "~\\x ~/y /z/~/"],
		["", "C:\\Users\\O'Dana", "", "'C:\\Users\\O'Dana\\x' C:\\Users\\O'Dana", "'~\\x' ~"],
		["/home/דנה", "", "", "/home/דנה/x /y/דנה/z /y/דנהל", "~/x /y/~/z /y/דנהל"],
		["/srv/דנה", "", "", "file:///srv/%D7%93%D7%A0%D7%94/x /q/%d7%93%d7%a0%d7%94", "file:~/x /q/~"],
		["/srv/דנה", "", "", '"/srv/\\u05d3\\u05e0\\u05d4/x"', '"~/x"'],
		["/srv/d.(a)+[n]$a", "", "", "/srv/d.(a)+[n]$a/x /srv/dxa/y", "~/x /srv/dxa/y"],
		["/home/dl", "", "", "/home/dl/x /y/dl/z a dl b", "~/x /y/~/z a dl b"],
		# URL-encoded, once and twice.
		["/home/dana", "", "", "file:///home/dana/x ?p=%2Fhome%2Fdana%2Fx", "file:~/x ?p=~%2Fx"],
		["/srv/dana", "", "", '"\\/srv\\/dana\\/x"', '"~\\/x"'],
		["", win, "", "C%3A%5CUsers%5CDana%5Cx C%253A%255CUsers%255CDana%255Cx", "~%5Cx ~%255Cx"],
		["/srv/dana", "", "", "?p=%2Fdisk%2Fdana%2Fx", "?p=%2Fdisk%2F~%2Fx"],
		# Letters beyond ASCII in either case; brackets that would make the pattern give up and lose the line.
		["", "C:\\Users\\José", "", "D:\\JOSÉ\\x \\\\דנה-PC\\iaf", "D:\\~\\x \\\\~\\iaf"],
		["", win, "", "C:\\Users\\D'Élan\\x", "~\\x"],
		["/home/dana", "", "", "/home/bob" + " (a)".repeat(20), "~"],
		# The name starting a longer folder's, an address, a shell's space.
		["", "", "dana", "D:\\Dana Lowe\\x dana.lowe@example.com", "D:\\~\\x ~"],
		["", "", "dana", "D:\\Dana.Lowe\\x /d/dana%20lowe/x", "D:\\~\\x /d/~/x"],
		["", "", "dana", "gdalwarp /disk/dana -r cubic out/a.tif", "gdalwarp /disk/~ -r cubic out/a.tif"],
		["", "", "godot", "ERROR: godot failed to load assets/x.png", "ERROR: ~ failed to load assets/x.png"],
		["/Users/dana lowe", "", "", "cp /Users/dana\\ lowe/x", "cp ~/x"],
		# Network paths.
		["", win, "", "\\\\nas\\Users\\Dana\\x", "\\\\~~\\x"],
		["", win, "", "open \\\\DANA-PC\\iaf\\x, \\\\?\\UNC\\nas\\iaf", "open \\\\~\\iaf\\x, \\\\?\\UNC\\~\\iaf"],
		["", win, "", "\\\\nas\\dana$\\x CORP\\dana", "\\\\~\\~$\\x CORP\\~"],
		["", win, "", "\\\\?\\C:\\Users\\Dana\\x", "\\\\?\\~\\x"],
		["", win, "", "C:\\\\iaf\\\\x https://site.org/iaf/x", "C:\\\\iaf\\\\x https://site.org/iaf/x"],
		# No HOME: the place alone, or the user name.
		["", "", "", "/home/dana/x /Users/Dana Lowe/y C:\\Users\\Dana\\z", "~/x ~/y ~\\z"],
		["", "", "", "/run/media/dana/disk: full", "/run/media/~/disk: full"],
		["", "", "dana", "/disk/dana/x", "/disk/~/x"],
		["/", "C:\\", "", "/iaf/x C:\\iaf\\x", "/iaf/x C:\\iaf\\x"],
		# A name that is a common word takes whole words only.
		["/home/user", "", "", "/home/user/x user://logs/a users.txt", "~/x ~://logs/a users.txt"],
		["/home/home", "", "", "/home/home/x /home/dana/y", "~/x ~/y"],
	]:
		for i in 3:
			OS.set_environment(keys[i], c[i])
		var got: String = CrashPage.hide_home(c[3])
		check(got == c[4], "hidden: %s -> %s%s" % [c[3], got, "" if got == c[4] else ", not " + c[4]])
	OS.set_environment("HOME", "/home/dana")
	var lines: Array[String] = ["blackbox: /home/dana/.local/a.jsonl"]
	var link: String = CrashPage.issue_link("No file /home/dana/x", "step /home/dana/y", lines).uri_decode()
	for k in keys:
		OS.set_environment(k, was[k])
	for held in [
		"title=No file ~/x", "**What failed:** No file ~/x", "**Step:** step ~/y", "blackbox: ~/.local/a.jsonl"
	]:
		check(held in link, "the issue holds " + held)
	check(not "dana" in link.to_lower(), "no user name in the issue")
