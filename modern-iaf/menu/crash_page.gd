# Modern IAF's crash page (modern-iaf/docs/front-end.md §11): every failure the sim cannot go on from (Settings.crash:
# its own checks, an error while a flight starts, a loading step that stops) ends here, never in an empty world. It
# names what failed in one line, shows the log file's path, and offers a prefilled GitHub issue and Quit. In the front
# end's look, mirrored in Hebrew; over everything, the game paused under it.
extends Control

const Look := preload("look.gd")
const ISSUES := "https://github.com/assapir/iaf-reborn/issues/new"
## The longest issue link the browsers and GitHub take: the log's oldest lines go first to fit.
const URL_MAX := 8000
## hide_home's patterns: a path's separator (either slash, doubled, URL-encoded once or more) and one folder's name, to
## the next separator, or without one to the end of the phrase (a name can hold spaces).
const SEP := "(?:[/\\\\]|%(?:25)*(?:2F|5C))+"
const LETTER := "\\([^()/\\\\\"\\n]*\\)|'(?=\\w)|[^/\\\\%\"'\\n\\t:|<>*?,;()]"
const ENCODED := "%(?!(?:25)*(?:2F|5C|22|0A|3A))|\\\\u[0-9a-f]{4}"
const ANY := LETTER + "|" + ENCODED
const FOLDER := "(?:(?>(?:" + ANY + "|[,;()])+)(?=" + SEP + ")|(?>(?:" + ANY + ")+))"

## What failed (one line), the loading step it happened in ("" outside a flight's start), the log's path and its last
## lines (util/timed_log.gd tail), set before the page enters the tree.
var what := ""
var step := ""
var log_path := ""
var log_lines: Array[String] = []
var _page: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var he := Settings.language == "he"
	var s := Settings.strings("res://menu/strings")
	var back := ColorRect.new()
	back.color = Look.BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_page = Control.new()
	_page.theme = Look.make()
	add_child(_page)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 18)
	box.layout_direction = Control.LAYOUT_DIRECTION_RTL if he else Control.LAYOUT_DIRECTION_LTR
	box.custom_minimum_size.x = 1100
	_page.add_child(box)
	_label(box, "H1", str(s.get("crash_title", "")))
	_label(box, "Big", what).name = "What"
	if step != "":
		_label(box, "Muted", str(s.get("crash_step", "%s")) % step_text(step, s)).name = "Step"
	# The path stays one left-to-right run inside a Hebrew line (an isolate: its slashes keep their order).
	var path := "\u2066%s\u2069" % log_path if he else log_path
	_label(box, "Muted", str(s.get("crash_log", "%s")) % path).name = "Log"
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var report := _button(row, "Primary", str(s.get("crash_report", "")))
	report.name = "Report"
	report.pressed.connect(func(): Settings.open_outside(issue_url()))
	var quit := _button(row, "Secondary", str(s.get("crash_quit", "")))
	quit.name = "Quit"
	quit.pressed.connect(func(): get_tree().quit(1))
	report.grab_focus.call_deferred()
	_fit()
	get_viewport().size_changed.connect(_fit)


## The loading step `at_step` in the page's language (`s`: the menu strings): its name as the loading screen shows it
## (strings loading_<name>; "terrain, after tiles" by its "terrain"), else as logged. The issue keeps the logged step.
static func step_text(at_step: String, s: Dictionary) -> String:
	var key := "loading_" + at_step.get_slice(",", 0).strip_edges().replace(" ", "_")
	return str(s.get(key, at_step))


## The prefilled issue: the title the failure's line, the body the step, the build, the OS and GPU, the log's tail.
func issue_url() -> String:
	return issue_link(what, step, log_lines)


## The same for Settings → General → Report a problem (front_end.gd report_url), `failed` "": no title, and an empty
## prompt for the player's own words in place of the failure and the step. The issue is public, so the home folder
## (it holds the player's user name) reads "~" everywhere.
static func issue_link(failed: String, at_step: String, lines: Array[String]) -> String:
	failed = hide_home(failed)
	at_step = hide_home(at_step)
	var info = ClassDB.instantiate("IafInfo") if ClassDB.class_exists("IafInfo") else null
	var head := (
		"%s**Build:** %s, Godot %s\n**OS:** %s %s\n**GPU:** %s (%s), %s %s\n\n"
		% [
			(
				"**What failed:** %s\n**Step:** %s\n" % [failed, at_step if at_step != "" else "-"]
				if failed != ""
				else "**What happened:**\n\n\n"
			),
			info.commit() if info != null else "(no extension)",
			Engine.get_version_info().string,
			OS.get_name(),
			OS.get_version(),
			RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_current_rendering_method(),
			RenderingServer.get_video_adapter_api_version(),
		]
	)
	var tail := lines.map(hide_home)
	while true:
		var body := head + "The log's last %d lines:\n```\n%s\n```\n" % [tail.size(), "\n".join(tail)]
		var url := "%s?title=%s&body=%s" % [ISSUES, failed.left(200).uri_encode(), body.uri_encode()]
		if url.length() <= URL_MAX or tail.is_empty():
			return url.left(URL_MAX)
		tail.pop_front()
	return ""


## `text` for the public issue: a home folder (this player's, or anyone's under Users or home), Windows' short names
## (DANALO~1) and a network computer's name read "~", and so does the player's own user name as a whole word. Paths come
## with either slash, doubled, or URL-encoded. In doubt it hides too much: a folder whose name only starts like the
## home's (C:\Users\Dana.CORP) is hidden whole, never cut to its rest.
static func hide_home(text: String) -> String:
	var names := {}
	for key in ["HOME", "USERPROFILE"]:
		var parts := OS.get_environment(key).replace("\\", "/").split("/", false)
		if parts.is_empty() or parts[-1].ends_with(":"):
			continue
		names[parts[-1]] = true
		# The home itself: not where a longer name goes on (dana.old, Dana Lowe\), which the rules below hide whole.
		var home := SEP.join(Array(parts).map(_spelled))
		if not parts[0].ends_with(":"):
			home = SEP + home
		var goes_on := "(?![._@-]*[\\p{L}\\p{N}\\p{M}]|\\$| [^\\s/\\\\:\"'|]+[/\\\\])"
		text = _sub(text, "(?<![\\p{L}\\p{N}\\p{M}_.~-])%s%s" % [home, goes_on], "~")
	# A network path's computer (\\DANA-PC\share, \\?\UNC\DANA-PC\share), but not C:\\folder or https://site.
	var unc := "((?<![\\p{L}\\p{N}/\\\\~.%])(?<!\\b[a-z]:)"
	unc += "(?:\\\\{2,4}|(?<!:)//|(?:%(?:25)*5C){2})(?:[?.]\\\\{1,2}UNC\\\\{1,2})?)"
	text = _sub(text, unc + "(?!(?:users|homes?|run|media|var)[/\\\\%])(?=[\\w.-]*\\w)[\\w.-]+(?=[/\\\\%])", "$1~")
	# Windows' short names (DANALO~1), as TEMP can hold them.
	text = _sub(text, "(%s)[^\\s/\\\\:|<>*?\"'~%%]{1,8}(?:~|%%7E)\\d+(?:\\.\\w{1,3})?(?![\\p{L}\\p{N}])" % SEP, "$1~")
	text = _sub(text, "(?<![\\w.+-])[\\w.+-]++(?:@|%40)[\\w-]+(?:\\.[\\w-]+)+", "~")  # an e-mail address
	# The player's name anywhere else: /run/media/<name>/, D:\<name>\, <name>@host; the longest first (Dana Lowe before
	# Dana). One or two letters only as a folder; "home" or "users" is no one's name, and the rules below look for it.
	for key in ["USER", "USERNAME", "LOGNAME", "COMPUTERNAME", "HOSTNAME"]:
		names[OS.get_environment(key)] = true
	var longest := names.keys()
	longest.sort_custom(func(a: String, b: String): return a.length() > b.length())
	for n: String in longest:
		if n.to_lower() in ["", "home", "homes", "users", "run", "media"]:
			continue
		if n.length() < 3:
			text = _sub(text, "(%s)%s(?=%s|$)" % [SEP, _spelled(n), SEP], "$1~")
		else:
			# A longer folder it starts, whole: Dana Lowe\, dana.lowe, dana%20lowe.
			var rest := "(?:(?:(?:[._+-]|%(?:25)*20)[^\\s/\\\\:\"'|%]*+)+|(?: (?!-)[^\\s/\\\\:\"'|%]+)+(?=[/\\\\]))"
			text = _sub(text, "(?:(?<=[/\\\\])|(?<=%2F|%5C))" + _spelled(n) + rest, "~")
			var word := "(?:(?<![\\p{L}\\p{N}\\p{M}])|(?<=%%[0-9a-f]{2})|(?<=%%25[0-9a-f]{2}))"
			word += "%s(?![\\p{L}\\p{N}\\p{M}])"
			text = _sub(text, word % _spelled(n), "~")
	# Anyone's home, by where it is: known without HOME, on any drive or server.
	# ponytail: a name with a comma that ends the path shows its rest when no variable gives the name.
	var drive := "(?:(?<![\\p{L}\\p{N}])[a-z](?::|%(?:25)*3A))?"
	text = _sub(text, drive + SEP + "(?:users|homes?|documents and settings)" + SEP + FOLDER, "~")
	text = _sub(text, "(?<![\\p{L}\\p{N}_.~-])((?:%srun)?%smedia%s)" % [SEP, SEP, SEP] + FOLDER, "$1~")
	return text


## A pattern for `part` of a path as written, URL-encoded (once, twice, a space as "+"), with a shell's "\ " or with
## JSON's \uXXXX.
static func _spelled(part: String) -> String:
	var json := ""
	for c in part:
		json += c if c.unicode_at(0) < 128 else "\\u%04x" % c.unicode_at(0)
	var forms := {}
	var url := part.uri_encode()
	for f: String in [part, part.replace(" ", "\\ "), url, url.uri_encode(), url.replace("%20", "+")]:
		forms["\\Q%s\\E" % f] = true
	forms["\\Q%s\\E" % json.replace("\\", "\\E\\\\\\Q")] = true
	return "(?:%s)" % "|".join(forms.keys())


static func _sub(text: String, pattern: String, to: String) -> String:
	return RegEx.create_from_string("(*UCP)(?i)" + pattern).sub(text, to, true)


func _fit() -> void:
	if is_inside_tree():  # not at the quit: the front end's exit resizes the canvas
		Look.fit(_page, get_viewport_rect().size)


func _label(box: Control, variation: String, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l


func _button(row: Control, variation: String, text: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.text = text
	row.add_child(b)
	return b
