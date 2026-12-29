# Modern IAF's setup wizard (modern-iaf/docs/setup.md): builds the sim's data under assets/ through IafSetup's sim_start
# (crates/iaf-godot/src/setup.rs, iaf_setup::sim_run: the iaf-sim steps with their stamps). Pages: the first-run
# question (telemetry, only while unanswered) → Welcome (language, what it builds, sizes, the requirements, the
# Attributions button) → Imagery → Install → Done; the Attributions open as a modal dialog over the page. English and
# Hebrew (strings_<lang>.json, Settings.language); in Hebrew every control is mirrored (layout_direction RTL). The look
# is wizard_theme.gd alone (Godot's default dark theme with Heebo). Opened by ./modern-iaf-setup and by
# ./start-modern-iaf without the sim's data.
extends "res://shared/util/setup_wizard.gd"

const WizardTheme := preload("res://setup/wizard_theme.gd")
const Img := preload("res://shared/util/img.gd")

const TITLE := "Modern IAF"
## The logo's height in the top bar (px at a UI scale of 1).
const LOGO_H := 52.0
const PAGES := ["welcome", "imagery", "install", "done"]
## The Sentinel-2 / WorldCover tiles under the 8 m nodes (14 of the theatre's 21), downloaded once into
## assets/source/imagery/sentinel2; the other 7 are cut once into kept 20 m extracts (modern-iaf/docs/terrain.md §1.1).
const S2_GB := 8.28
## The free space the tiles' download leaves (iaf_tools::imagery_run::S2_KEEP_FREE): a tile past it is read online.
const KEEP_FREE_GB := 5.0
const THEATRE_SURVEY_GB := 3.57
const TIME_SURVEY_MIN := 102
## The Survey of Israel's sheet ZIPs (tools/imagery/mapi2015_sheets.tsv; kept in assets/source/imagery/mapi2015): all
## of Israel, sizes from data.gov.il. Setup always downloads the missing ones (step mapi2015-fetch).
const SURVEY_SHEETS := 79
const SURVEY_ALL_GB := 17.27
## The imagery as Rust takes it (SimInputs::with_survey): the Survey over all of Israel, with Sentinel-2 elsewhere.
const SURVEY_ID := "mapi2015"
const CrashPage := preload("res://menu/crash_page.gd")
var strings := {}
var sheets := 0
## The GB of the sim's Sentinel-2 tiles already in the cache (IafSetup.sim_s2_cached).
var s2_cached := 0.0
## Where the ground comes from (IafSetup.sim_ground): from "here" (built), "package" (ready-made, `download` and `disk`
## bytes) or "local" (built here: `sheets` still to download). Only "local" asks for the Survey's sheets.
var ground := {}
## Welcome's figures (_show_facts).
var dl_label: Label
var disk_label: Label
var dl_note: Label
var free_note: Label
var online_note: Label
## The optional steps the player left out (unticked Include; remembered by IafSetup.sim_save_excluded).
var excluded: Array = []
## The optional steps' sizes by id (IafSetup.sim_optional: built, download, disk, sources, shared).
var optional := {}
## The remove-its-data question after unticking a built step, its "also the downloads" tick, the step it asks about.
var remove_dialog: ConfirmationDialog
var remove_text: Label
var remove_downloads: CheckBox
var remove_id := ""
## The last run's steps as IafSetup.poll gave them at its end.
var last_steps := []
var page_label: Label
## The Done page's second button (Start the game is next_button).
var close_button: Button
var lang_pick: OptionButton
var req_ok := false
## The Imagery page's free-space line, and whether the imagery fits (Next waits while it does not).
var space_note: Label
var space_ok := true
## Whether the included steps fit (_check_room); Install is off while they do not.
var room_ok := true
## The whole run's time left, under the status line while it runs ("all steps", or the step count unmeasured).
var total_label: Label
## The Attributions, a modal dialog opened from Welcome (Esc or Close closes it).
var credits_dialog: AcceptDialog
var rows_box: VBoxContainer
var done_label: Label
## The Done page's "Add Modern IAF to the applications menu" tick (Settings.menu_entry) and its notice line.
var menu_check: CheckBox
var menu_note: Label
## The first-run question is asked here, on a page before Welcome (telemetry-plan.md §4.7; approved A174, one panel):
## only while an answer is missing, and never in a test run (Settings.telemetry_ask).
var asks_consent := false
## Its card, holding the Send / Don't send buttons (named <group>_<choice>).
var consent_box: VBoxContainer


func _ready() -> void:
	# The window: 1100×720 times the UI scale, centred (./modern-iaf-setup starts it at 1100×720).
	asks_consent = Settings.telemetry_ask()
	_start_wizard((["consent"] if asks_consent else []) + PAGES, Vector2i(1100, 720))
	get_window().title = "%s — %s" % [TITLE, "Setup"]
	log_name = "modern-iaf-setup"
	sheets = IafSetup.survey_sheets(assets)
	s2_cached = IafSetup.sim_s2_cached(assets) / 1e9
	excluded = Array(IafSetup.sim_excluded(assets))
	_load_ground()
	_load_optional()
	# The Imagery page is about the Survey's sheets: only for a ground built here.
	if ground.from != "local":
		ids.erase("imagery")
	_build()
	show_page(0)
	_install_unattended()


## The logo (modern-iaf/branding/, tools/modern-iaf/logo.py): the horizontal lockup for a dark background, the mark
## on the leading side of the name in language `lang` ("en": MODERN IAF, "he": הזרוע הארוכה), `h` px tall,
## mipmapped so it stays smooth at every window size, `name` its accessible name. The wizard's top bar and the front
## end's (front_end.gd _mark: its top bar, the pause menu, the Mission accomplished panel) show it.
static func logo(lang: String, h: float, name: String) -> TextureRect:
	var t := TextureRect.new()
	t.name = "Logo"
	t.texture = Img.load_texture(Settings.disk_path("res://branding/bar_%s_dark.png" % lang), true)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = Vector2(h * t.texture.get_width() / t.texture.get_height(), h)
	t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.accessibility_name = name
	return t


## The current language's string `key` (English when the Hebrew table lacks it).
func s(key: String) -> String:
	return strings.get(key, key)


# --- layout ---


## Builds every page in the current language; called again when the language changes.
func _build() -> void:
	strings = Settings.strings("res://setup/strings")
	for c in get_children():
		remove_child(c)
		c.queue_free()
	pages.clear()
	rows.clear()
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Settings.language == "he" else Control.LAYOUT_DIRECTION_LTR
	theme = WizardTheme.make()
	# The theme's own background (a Panel fills the window).
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	# The top bar: the logo in the wizard's language, "Setup", the language (first page).
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	v.add_child(top)
	top.add_child(logo(Settings.language, LOGO_H, s("name")))
	_label(top, s("setup"), "Muted")
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	# The language, on the first page (the sim's Settings.language).
	var lang := HBoxContainer.new()
	lang.name = "LanguageRow"
	lang.add_theme_constant_override("separation", 10)
	top.add_child(lang)
	_label(lang, s("language"), "Muted")
	lang_pick = OptionButton.new()
	lang_pick.name = "Language"
	lang_pick.add_item("English")
	lang_pick.add_item("עברית")
	lang_pick.selected = 1 if Settings.language == "he" else 0
	lang_pick.item_selected.connect(func(i): set_language("he" if i == 1 else "en"))
	lang.add_child(lang_pick)
	v.add_child(HSeparator.new())
	title_label = _label(v, "", "Heading")
	var body := MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var makers := [_page_welcome, _page_imagery, _page_install, _page_done]
	if not "imagery" in ids:
		makers.erase(_page_imagery)
	_add_pages(body, ([_page_consent] if asks_consent else []) + makers)
	v.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	back_button = _button(foot, "", _on_back)
	page_label = _label(foot, "", "Muted")
	page_label.text_direction = Control.TEXT_DIRECTION_LTR
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fill)
	log_button = _button(foot, s("show_log"), func(): _show_log(not log_view.visible))
	close_button = _button(foot, s("close"), func(): get_tree().quit())
	close_button.name = "Close"
	next_button = _button(foot, "", _on_next)
	next_button.name = "Next"
	credits_dialog = _credits_dialog()
	remove_dialog = _remove_dialog()
	add_child(remove_dialog)


## A label in one of the theme's text kinds (wizard_theme.gd: "", "Heading", "Muted", "Note", "Readout").
func _label(parent: Control, t: String, kind := "") -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = kind
	if parent != null:
		parent.add_child(l)
	return l


## A wrapping text line.
func _text(parent: Control, t: String, kind := "") -> Label:
	var l := _label(parent, t, kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(parent: Control, t: String, on: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.x = 130
	b.pressed.connect(on)
	parent.add_child(b)
	return b


## A card (the theme's "Card" panel) holding `inner`.
func _card(parent: Control, inner: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.add_child(inner)
	parent.add_child(p)
	return p


# --- pages ---


func _page_consent() -> Control:
	var fe := Settings.strings("res://menu/strings")
	var v := _vbox(14)
	_label(v, fe.get("telemetry_intro", ""), "Muted")
	consent_box = _vbox(12)
	_label(consent_box, fe.get("telemetry_title", "%s") % s("name"), "Heading")
	for g in ["usage", "crash"]:
		_text(consent_box, fe.get("telemetry_q_" + g, ""))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		consent_box.add_child(h)
		for c in ["send", "dont"]:
			_button(h, fe.get("telemetry_" + c, c), _consent.bind(g, c)).name = "%s_%s" % [g, c]
	_text(consent_box, fe.get("telemetry_change", ""), "Note")
	var privacy := _link(fe.get("privacy", ""), Settings.privacy_url())
	privacy.name = "Privacy"
	privacy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	consent_box.add_child(privacy)
	_card(v, consent_box)
	_show_consent()
	return v


## An answer: stored at once (Settings.telemetry_<group>, kept by IafTelemetry), the picked button filled.
func _consent(group: String, choice: String) -> void:
	Settings.set("telemetry_" + group, choice)
	_show_consent()
	_update()


func _show_consent() -> void:
	for g in ["usage", "crash"]:
		for c in ["send", "dont"]:
			var b := consent_box.find_child("%s_%s" % [g, c], true, false) as Button
			b.theme_type_variation = "Primary" if Settings.get("telemetry_" + g) == c else ""


func _page_welcome() -> Control:
	var v := _vbox(8)
	_label(v, s("builds"), "Muted")
	for k in ["item_terrain", "item_bases", "item_models", "item_sounds", "item_missions"]:
		_card(v, _label(null, s(k)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	# Their figures come from _show_facts: they follow the Include ticks and what is on the disk.
	var local: bool = ground.from == "local"
	var facts := [[s("download"), ""], [s("disk"), s("disk_note")]]
	if local:
		# The time is the connection's for a ready-made ground: no figure.
		facts.append([s("time"), s("time_note")])
	var values: Array[Label] = []
	var notes: Array[Label] = []
	for box in facts:
		var c := _vbox(4)
		_label(c, box[0], "Muted")
		values.append(_label(c, _duration(TIME_SURVEY_MIN * 60) if box[0] == s("time") else "", "Readout"))
		notes.append(_text(c, box[1], "Note"))
		_card(row, c).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dl_label = values[0]
	dl_note = notes[0]
	disk_label = values[1]
	# What this computer needs: GDAL and curl (a bundle ships them: not listed) and the space.
	var req := _vbox(4)
	req.name = "Requirements"
	_label(req, s("needs"), "Muted")
	_card(row, req).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hint := s(by_os("hint_linux", "hint_mac", "hint_windows"))
	req_ok = true
	for t in [] if Settings.ships_tools() else [["gdal", "GDAL"], ["curl", "curl"]]:
		var here: bool = tools.get(t[0], false)
		req_ok = req_ok and here
		_text(req, "%s: %s" % [t[1], s("found") if here else s("missing")], "Note")
	if not req_ok:
		_text(req, hint, "Note")
	var credits_row := HBoxContainer.new()
	credits_row.add_theme_constant_override("separation", 14)
	v.add_child(credits_row)
	_button(credits_row, s("credits"), func(): credits_dialog.popup_centered(Vector2i(900, 560))).name = "Credits"
	free_note = _text(req, "", "Note")
	online_note = _text(credits_row, "", "Note")
	online_note.name = "Online"
	_show_facts()
	_data_folder_row(v)
	return v


## Welcome's download, disk use and free space, for the steps included now (IafSetup.sim_sizes); Next waits while
## GDAL, curl or the required steps' space is missing.
func _show_facts() -> void:
	var z := _sizes()
	dl_label.text = s("dl_none") if z.download == 0 else _gb(z.download / 1e9)
	if ground.from == "local":
		dl_note.text = s("download_note") % [_gb(z.dem / 1e9), _gb(z.s2 / 1e9), _gb(z.sheets / 1e9)]
	else:
		dl_note.text = s("ground_package" if ground.from == "package" else "ground_here")
	disk_label.text = _gb(z.disk / 1e9)
	# The space the run needs, and the Sentinel-2 tiles still to download; tiles with no room are read online
	# (docs/imagery.md §2).
	var free := free_gb(assets)
	var need: float = z.need / 1e9
	var tiles := maxf(S2_GB - s2_cached, 0.0) if ground.from == "local" else 0.0
	var fits: bool = free < 0 or free >= z.need_required / 1e9
	req_ok = fits and (Settings.ships_tools() or (tools.get("gdal", false) and tools.get("curl", false)))
	free_note.visible = free >= 0
	free_note.text = (s("free") % _gb(free)) if free >= need else (s("free_low") % [_gb(free), _gb(need + tiles)])
	online_note.visible = free >= need and tiles > 0 and free < need + tiles + KEEP_FREE_GB
	online_note.text = (
		s("free_online") % _gb(minf(need + tiles + KEEP_FREE_GB - free, tiles)) if online_note.visible else ""
	)


## IafSetup.sim_sizes for the steps included now. With everything built its estimate leaves a few MB: below 50 MB
## nothing is needed, so that a full disk does not stop a finished setup.
func _sizes() -> Dictionary:
	var z := IafSetup.sim_sizes(assets, repo, SURVEY_ID, PackedStringArray(excluded))
	for k in ["need", "need_required"]:
		z[k] = 0 if z[k] < 50_000_000 else z[k]
	return z


## What setup downloads for the imagery, in a card: the Survey of Israel over Israel, Sentinel-2 elsewhere, its sizes,
## the sheets already there, the data.gov.il pass guidance and "Copy a sheet's link" (_survey_pass).
func _page_imagery() -> Control:
	var v := _vbox(8)
	var box := _vbox(2)
	_text(box, s("survey"))
	var note: String = (
		s("survey_note") % [_gb(SURVEY_ALL_GB), _gb(SURVEY_ALL_GB + THEATRE_SURVEY_GB), _duration(TIME_SURVEY_MIN * 60)]
	)
	if sheets > 0:
		# The real data folder (a release bundle's is not assets/), left to right in a Hebrew line.
		var dir := "\u2066" + assets.path_join("source/imagery/mapi2015") + "\u2069"
		note += " " + s("survey_found") % [sheets, dir]
	_text(box, note, "Note")
	_survey_pass(box)
	_card(v, box)
	space_note = _text(v, "", "Note")
	space_note.name = "SpaceNote"
	space_note.visible = false
	return v


## A note line in the theme's Note look (the Survey's pass guidance).
func _hint(parent: Control, t: String) -> Label:
	return _text(parent, t, "Note")


## The free space the run needs (GB); `required`: without the optional steps.
func need_gb(required := false) -> float:
	var z := _sizes()
	return (z.need_required if required else z.need) / 1e9


## The Install page's line when the steps included do not fit in `free` GB (below 0: not known); "" when they do.
func room_low(free: float) -> String:
	var need := need_gb()
	return "" if free < 0 or free >= need else s("room_low") % [_gb(free), _gb(need)]


## The Install page's room_low line for `free` GB, and Install off with it. Not for a run nobody chose the steps of
## here (--install, the front end's Update): each step checks its own room.
func _check_room(free := free_gb(assets)) -> void:
	var low := "" if unattended or then_front else room_low(free)
	room_ok = low == ""
	_note(low)
	_update()


## Space freed outside the wizard: back in its window, Install is checked again. A line about something else stays.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and at() == "install" and not running and not finished:
		var was := install_note.text if room_ok else ""
		_check_room()
		if room_ok:
			_note(was)


## The Imagery page checks the free space (Welcome's free_low line; Next waits while short).
func _check_space() -> void:
	var free := free_gb(assets)
	var need := need_gb(true)
	space_ok = free < 0 or free >= need
	space_note.text = "" if space_ok else s("free_low") % [_gb(free), _gb(need)]
	space_note.visible = not space_ok
	_update()


## Every source the sim is built from and every tool it is made with, with its licence lines: shared/credits.json
## "sim", then "made_with" (both games' credits, docs/credits.md "Modern IAF data" and "Modern IAF's tools"), each
## {name, use (the strings key of its use), lines}. The game manual's Attributions appendix lists the same records.
static func credits() -> Array:
	var all: Dictionary = Settings.load_json("res://shared/credits.json")
	return all.get("sim", []) + all.get("made_with", [])


## The Attributions dialog: every source and its licence lines, scrolling; mirrored in Hebrew.
func _credits_dialog() -> AcceptDialog:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var d := _attributions(scroll)
	d.ok_button_text = s("close")
	var v := _vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	for c in credits():
		var box := _vbox(2)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		box.add_child(head)
		var name := _label(head, c.name, "Heading")
		name.text_direction = Control.TEXT_DIRECTION_LTR
		_label(head, s(c.use), "Muted")
		for line in c.lines:
			# The licence lines stay as their licences word them: English, left to right.
			var l := _text(box, line, "Note")
			l.text_direction = Control.TEXT_DIRECTION_LTR
		_card(v, box)
	return d


func _page_install() -> Control:
	var v := _vbox(10)
	v.name = "Install"
	install_note = _text(v, "")
	total_label = _text(v, "", "Muted")
	total_label.name = "Total"
	total_label.visible = false
	redo_check = CheckBox.new()
	redo_check.text = s("redo")
	v.add_child(redo_check)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	rows_box = _vbox(6)
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows_box)
	log_view = TextEdit.new()
	log_view.editable = false
	log_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	log_view.custom_minimum_size.y = 200
	log_view.text_direction = Control.TEXT_DIRECTION_LTR
	log_view.visible = false
	v.add_child(log_view)
	return v


func _page_done() -> Control:
	var v := _vbox(8)
	done_label = _text(v, "", "Heading")
	menu_check = CheckBox.new()
	menu_check.name = "MenuEntry"
	menu_check.text = s(by_os("menu_linux", "menu_mac", "menu_windows"))
	menu_check.button_pressed = Settings.menu_entry
	menu_check.toggled.connect(set_menu_entry)
	menu_check.visible = not Settings.bundled()  # a release bundle is its own app (docs/release.md)
	v.add_child(menu_check)
	menu_note = _text(v, "", "Note")
	menu_note.name = "MenuNote"
	return v


# --- flow ---


## Switches the wizard's language (the sim's Settings.language, saved) and builds the pages again.
func set_language(lang: String) -> void:
	if lang == Settings.language:
		return
	Settings.language = lang
	Settings.save()
	var was := page
	_build()
	# Every step's row, the left-out ones too (a run's steps hold only the included ones).
	if running or finished:
		_plan_rows()
	if finished:
		_show_result()
	show_page(was)


func _on_page(id: String) -> void:
	title_label.text = s("page_" + ("welcome" if id == "consent" else id))
	page_label.text = "%d / %d" % [page + 1, ids.size()]
	lang_pick.get_parent().visible = page == 0
	if id == "welcome":
		_show_facts()  # the ticks on Install may have changed
	if id == "imagery":
		_check_space()
	if id == "install" and not running and not finished:
		_plan_rows()
		_check_room()
		_preview_sim()
	if id == "done" and Settings.menu_entry and not Settings.bundled():
		await get_tree().process_frame  # the page first: the script takes a moment
		add_to_menu(true)


func _update() -> void:
	super()
	var pg := at()
	close_button.visible = pg == "done"
	total_label.visible = running
	match pg:
		"consent":
			next_button.disabled = not Settings.telemetry_answered()
		"welcome":
			next_button.disabled = not req_ok
		"imagery":
			next_button.disabled = not space_ok
		"install":
			next_button.text = s("next") if finished and failed == "" else s("install")
			next_button.disabled = running or not (room_ok or (finished and failed == ""))
			for id in rows:
				rows[id].redo.disabled = running or id in excluded
				rows[id].retry.disabled = running
				if rows[id].include:
					rows[id].include.disabled = running
		"done":
			next_button.text = s("start_game")
	next_button.theme_type_variation = "Primary" if pg == "done" else ""


func _finish() -> void:
	start_game()


## The Done page's tick: remembered at once (Settings.menu_entry), the menu entries added or removed.
func set_menu_entry(on: bool) -> void:
	Settings.menu_entry = on
	Settings.save()
	add_to_menu(on)


## Adds Modern IAF and its setup to the system's applications menu with the app icon, or with `on` false removes them
## (tools/install-launcher.sh modern-iaf: the .desktop files and the hicolor icon on Linux, the app bundles in
## ~/Applications on macOS; tools/windows/install-launcher.ps1 -Game modern-iaf: Start Menu shortcuts). A failure
## shows one line under the tick. A scripted run (Settings.isolated()) changes only the folder IAF_LAUNCHER_ROOT names,
## never the player's menu: without one it changes nothing.
func add_to_menu(on: bool) -> void:
	if Settings.isolated() and OS.get_environment("IAF_LAUNCHER_ROOT") == "":
		return
	var cmd := repo.path_join("tools/install-launcher.sh")
	var args := ["modern-iaf"] + ([] if on else ["--remove"])
	if OS.get_name() == "Windows":
		cmd = "powershell"
		var ps1 := repo.path_join("tools/windows/install-launcher.ps1").replace("/", "\\")
		args = ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps1, "-Game", "modern-iaf"]
		args += [] if on else ["-Remove"]
	var out := []
	# ponytail: blocks the page while the script runs (PowerShell's start takes about a second); a pipe to poll if
	# that ever shows.
	var code := OS.execute(cmd, PackedStringArray(args), out, true)
	var text := "".join(out).strip_edges()
	print("setup: menu entry %s: exit %d\n%s" % ["added" if on else "removed", code, text])
	var last: String = text.split("\n")[-1] if text != "" else "exit %d" % code
	menu_note.text = "" if code == 0 else s("menu_failed") % last


## Opens the sim's front end in this process, as ./start-modern-iaf starts it: the project's own window (not the
## wizard's 1100×720 at the UI scale), the player's display mode, the devices read from the keys setup just built.
func start_game() -> void:
	var win := get_window()
	win.content_scale_factor = 1.0
	if DisplayServer.get_name() != "headless":
		win.mode = Window.MODE_FULLSCREEN if Settings.fullscreen else Window.MODE_MAXIMIZED
	Settings.apply_devices()
	get_tree().change_scene_to_file(Settings.front_end_scene())


## The whole run's time left from IafSetup.poll: "all steps" from the measured durations, else the step count.
## Never less than a running row's own time left (the rows estimate from this run's pace, poll from earlier runs');
## under a second (nothing measured left to run) it shows nothing rather than "about 0 s".
func total_text(p: Dictionary) -> String:
	if p.left < 0.0:
		return s("step_of") % [p.step, p.of]
	var left: float = p.left
	for id in rows:
		left = maxf(left, rows[id].get("left", -1.0))
	return s("all_left") % _duration(left) if left >= 1.0 else ""


## The step rows: the name, its own "Run again" tick (that step only, though it is up to date), the bar, the state;
## under a skipped or failed step its reason and Retry (runs setup again: the step has no stamp, so it runs, and goes on
## from the units it finished; a redo would drop them).
func _fill_rows(steps: Array) -> void:
	for st in steps:
		var r: Dictionary = rows.get(st.id, {})
		if r.is_empty():
			var box := _vbox(2)
			box.name = "Row_" + st.id
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			box.add_child(h)
			var id: String = st.id
			# Include: an optional step can be left out (neither downloaded nor built). A required one (the plan's
			# `required`) has no tick: an empty slot as wide as one keeps the names in line.
			var include := CheckBox.new()
			include.name = "Include"
			h.add_child(include)
			rows_box.add_child(box)
			if st.get("required", false):
				var slot := Control.new()
				slot.name = "Required"
				slot.custom_minimum_size = include.get_combined_minimum_size()
				h.remove_child(include)
				include.free()
				include = null
				h.add_child(slot)
			else:
				include.tooltip_text = s("include")
				include.button_pressed = not id in excluded
				include.toggled.connect(func(on): _on_include(id, on))
			var names := _vbox(0)
			names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(names)
			var title := Label.new()
			title.text = s("step_" + st.id)
			title.tooltip_text = st.title
			names.add_child(title)
			var sizes := _label(names, "", "Note")
			sizes.name = "Sizes"
			var redo := CheckBox.new()
			redo.name = "RunAgain"
			redo.text = s("row_redo")
			redo.toggled.connect(func(_on): _forget_run())
			h.add_child(redo)
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(220, 10)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.max_value = 1.0
			bar.show_percentage = false
			h.add_child(bar)
			# A fixed column as wide as the longest state ("running · this step: about 2 h 00 min left"): the time left
			# never pushes the name, sizes and bar aside; a longer text wraps to a second line.
			var state := Label.new()
			state.custom_minimum_size.x = 300
			state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.add_child(state)
			var why_row := HBoxContainer.new()
			why_row.add_theme_constant_override("separation", 12)
			box.add_child(why_row)
			var why := _text(why_row, "", "Note")
			why.name = "Reason"
			var retry := _button(why_row, s("retry"), start_install)
			retry.name = "Retry"
			var report := _button(why_row, s("report_problem"), func(): Settings.open_outside(report_url(id)))
			report.name = "Report"
			# The Survey's expired pass: the failure names a data.gov.il link to open in Firefox.
			var copy := _link("", "")
			copy.name = "CopyLink"
			copy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			box.add_child(copy)
			why_row.visible = false
			r = {
				"bar": bar,
				"state": state,
				"redo": redo,
				"why": why_row,
				"reason": why,
				"retry": retry,
				"report": report,
				"include": include,
				"sizes": sizes,
				"title": title,
				"copy": copy,
				"box": box,
				"required": st.get("required", false),
			}
			rows[st.id] = r
			_show_sizes(id)
		var name: String = st.get("state", "waiting")
		if st.id in excluded:
			name = "excluded"
		r.state.text = s("state_" + name)
		# Built without some optional files: done, and a line says that a later run adds them.
		var later := ""
		if st.id == "sim-scenery" and not running and name in ["done", "up_to_date"]:
			later = IafSetup.sim_scenery_missing(assets)
		# A running step's line for the player (Events::notice).
		var told: bool = name == "running" and st.get("detail", "") != ""
		if told and st.id == "mapi2015-fetch" and ground.from == "package":
			_ground_built_here()
		r.why.visible = later != "" or told or (name in ["skipped", "failed"] and not running)
		r.retry.visible = later == "" and not told
		r.report.visible = name == "failed"
		var detail: String = st.get("detail", "")
		r.reason.text = failure(detail) if name == "failed" else reason(detail)
		# The ground textures not downloaded: the game does without them.
		if st.id == "sim-textures" and r.reason.text in [s("fail_download"), s("why_offline")]:
			r.reason.text = s("why_textures")
		if later != "":
			r.reason.text = s("why_" + later)
		# iaf-setup's own wording is English: left to right; ours follows the page.
		var raw: bool = r.reason.text == detail
		r.reason.text_direction = Control.TEXT_DIRECTION_LTR if raw else Control.TEXT_DIRECTION_INHERITED
		var url := gov_link(detail) if name == "failed" and not running else ""
		r.copy.visible = url != ""
		if url != "":
			r.copy.text = s("survey_link_copy")
			_copy_on_press(r.copy, url, s("survey_copied"))
		var f: float = st.get("fraction", 0.0)
		r.left = -1.0
		if name == "running":
			r.left = time_left(r, f)
			if r.left >= 0.0:
				r.state.text = s("left") % [r.state.text, _duration(r.left)]
		r.state.tooltip_text = st.get("detail", "")
		r.bar.value = f
		r.bar.modulate.a = 1.0 if name in ["running", "done", "up_to_date"] else 0.35


## The step rows for the plan, made anew when the plan changed; every row's sizes line read again (the sheets and
## tiles on disk may have changed since the page last showed).
func _plan_rows() -> void:
	var plan: Array = IafSetup.sim_plan(SURVEY_ID)
	if plan.map(func(st): return st.id) != rows.keys():
		for id in rows:
			rows_box.remove_child(rows[id].box)
			rows[id].box.queue_free()
		rows.clear()
	_fill_rows(plan)
	_load_ground()
	for id in rows:
		_show_sizes(id)


## Which steps are up to date already, checked in the background; the rows show it until Install.
func _preview_sim() -> void:
	_preview(
		"sim_preview",
		[assets, repo, SURVEY_ID] + excluded,
		func(up: Dictionary):
			for id in rows:
				var u: bool = up.get(id, false)
				rows[id].state.text = s("state_up_to_date") if u else s("state_will_run")
				if id in excluded:
					rows[id].state.text = s("state_excluded")
	)


func _load_ground() -> void:
	ground = IafSetup.sim_ground(assets, repo, SURVEY_ID)


## The package's server is away: the ground is built here in this run, from the sheets still to download.
func _ground_built_here() -> void:
	ground = {"from": "local", "download": 0, "disk": 0, "sheets": SURVEY_SHEETS - IafSetup.survey_sheets(assets)}
	for id in ["mapi2015-fetch", "sim-terrain"]:
		if id in rows:
			_show_sizes(id)


## The optional steps' sizes, read again (after a run or a removal).
func _load_optional() -> void:
	optional.clear()
	for o in IafSetup.sim_optional(assets, repo):
		optional[o.id] = o


## An optional row's sizes line: what it downloads (none when assets/source holds it) and what it takes on disk; the
## terrain's row: "Nothing to download" when its run would read only local files.
func _show_sizes(id: String) -> void:
	var r: Dictionary = rows[id]
	var o: Dictionary = optional.get(id, {})
	if id == "sim-terrain":
		# A built theatre rebuilt for a code change reads only the caches: said on its row (the user, 2026-11-13).
		r.sizes.visible = ground.from != "local" or IafSetup.sim_terrain_fetch(assets, repo, true).is_empty()
		r.sizes.text = s("dl_none")
		return
	if id == "mapi2015-fetch":
		r.title.text = s("step_" + id if ground.from == "local" else "step_ground")
		# The sheets still missing (an estimate from the sheets' mean size).
		var n: int = ground.sheets
		r.sizes.text = s("dl_none") if n == 0 else s("dl") % _gb(n * SURVEY_ALL_GB / SURVEY_SHEETS)
		if ground.from == "package":
			var parts := [s("dl") % _gb(ground.download / 1e9), s("disk_will") % _gb(ground.disk / 1e9)]
			r.sizes.text = "%s · %s" % parts
		return
	r.sizes.visible = not o.is_empty()
	if o.is_empty():
		return
	var dl: String = s("dl_none") if o.download == 0 else s("dl") % _gb(o.download / 1e9)
	r.sizes.text = "%s · %s" % [dl, (s("disk_built") if o.built else s("disk_will")) % _gb(o.disk / 1e9)]


## A failed step's line: what went wrong and what to do, by the error's class; the log and the state's tooltip keep the
## error itself. The Survey's expired pass keeps its own text, which names the link to open.
func failure(detail: String) -> String:
	if "ready-made data unavailable: free " in detail:
		return s("fail_no_room") % _gb(detail.get_slice(": free ", 1).to_float())
	return detail if gov_link(detail) != "" else s("fail_" + IafSetup.error_class(detail))


## The step's skip reason in the UI language where the text is ours, else as iaf-setup wrote it.
func reason(detail: String) -> String:
	if detail == "ready-made data unavailable":
		return s("why_ready_made")
	if detail.begins_with("GDAL is needed"):
		return s("why_gdal")
	if "cannot be reached (offline?)" in detail:
		return s("why_offline")
	return detail


## Include ticked or unticked: remembered at once; unticking a built step asks whether to remove its data.
func _on_include(id: String, on: bool) -> void:
	if on:
		excluded.erase(id)
	elif not id in excluded:
		excluded.append(id)
	IafSetup.sim_save_excluded(assets, PackedStringArray(excluded))
	_forget_run()
	_check_room()
	rows[id].state.text = s("state_will_run") if on else s("state_excluded")
	_update()
	if not on and optional.get(id, {}).get("built", false):
		ask_remove(id)


## The remove-its-data question for the built step `id`: the space it frees; the downloads only when ticked, never
## when another setup in this folder shares them.
func ask_remove(id: String) -> void:
	var o: Dictionary = optional[id]
	var locked: bool = o.shared and id == "sim-textures"
	remove_id = id
	remove_text.text = s("remove_q") % [s("step_" + id), _gb(o.disk / 1e9)]
	if locked:
		remove_text.text = s("remove_kept") % s("step_" + id)
	remove_downloads.button_pressed = false
	remove_downloads.disabled = o.shared or o.sources == 0
	remove_downloads.text = s("remove_shared") if o.shared else s("remove_downloads") % _gb(o.sources / 1e9)
	remove_dialog.get_ok_button().disabled = locked
	remove_dialog.popup_centered(Vector2i(660, 0))


func _remove_dialog() -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.name = "Remove"
	d.title = s("remove_title")
	d.ok_button_text = s("remove")
	d.cancel_button_text = s("keep")
	d.exclusive = true
	d.set_layout_direction(Window.LAYOUT_DIRECTION_RTL if Settings.language == "he" else Window.LAYOUT_DIRECTION_LTR)
	var v := _vbox(10)
	d.add_child(v)
	remove_text = _text(v, "")
	remove_text.custom_minimum_size.x = 620
	remove_downloads = CheckBox.new()
	remove_downloads.name = "AlsoDownloads"
	v.add_child(remove_downloads)
	d.confirmed.connect(func(): remove_data(remove_id, remove_downloads.button_pressed))
	return d


## Removes a left-out step's data (and its downloads when asked); the status line says what it freed.
func remove_data(id: String, downloads: bool) -> void:
	var res: Dictionary = IafSetup.sim_remove(assets, id, downloads)
	var ok: bool = res.error == ""
	_load_optional()
	_show_sizes(id)
	# What it freed may be enough for the other steps.
	_check_room()
	var line: String = s("removed") % [s("step_" + id), _gb(res.freed / 1e9)] if ok else s("not_removed") % res.error
	_note(line if room_ok else line + "\n" + install_note.text)


## A ticked "Run again" makes a finished run installable again (the Install button comes back).
func _forget_run() -> void:
	if finished and not running:
		run = Run.IDLE
		failed = ""
		_check_room()


## A failed step's "Report a problem": the crash page's prefilled GitHub issue (menu/crash_page.gd issue_link, the
## home folder as "~") with the step, its error as setup wrote it and the end of this run's log.
func report_url(id: String) -> String:
	var lines: Array[String] = []
	lines.assign(FileAccess.get_file_as_string(log_file).strip_edges().split("\n").slice(-60))
	# A GDAL error holds its whole command: cut, so the log's end fits too (the home folder hidden before the cut).
	return CrashPage.issue_link(CrashPage.hide_home(rows[id].state.tooltip_text).left(1200), id, lines)


func _run(redo: PackedStringArray) -> String:
	_check_room()
	if not room_ok:
		return install_note.text
	# A run asks the package's server first again, also after one that went on to the sheets.
	_load_ground()
	for id in rows:
		_show_sizes(id)
	return setup.sim_start(assets, repo, SURVEY_ID, redo, PackedStringArray(excluded), log_file)


func _polled(p: Dictionary) -> void:
	_fill_rows(p.steps)
	total_label.text = total_text(p)


func _finished(p: Dictionary) -> void:
	super._finished(p)
	last_steps = p.steps
	if failed != "" and not unattended and only_optional_failed(last_steps):
		failed = ""
		run = Run.OK
		then_front = false  # the front end's Update stays here, on the failed row's reason and Retry
	_load_optional()
	for id in optional:
		if rows.has(id):
			_show_sizes(id)
	_show_result()


## Every step ended and only optional ones failed: the sim is set up without them, so the run counts as finished; their
## rows keep the reason and Retry.
static func only_optional_failed(steps: Array) -> bool:
	return steps.all(
		func(st):
			return (
				st.state in ["done", "up_to_date", "skipped"]
				or (not st.get("required", true) and st.state in ["failed", "blocked"])
			)
	)


## The finished run on the Install and Done pages (again after the pages are built anew in another language).
func _show_result() -> void:
	_fill_rows(last_steps)
	var up: int = last_steps.filter(func(st): return st.state == "up_to_date").size()
	var skipped: int = last_steps.filter(func(st): return st.state in ["skipped", "failed", "blocked"]).size()
	var done := (
		s("finished") % [last_steps.size() - up - skipped, up]
		if skipped == 0
		else s("finished_skipped") % [last_steps.size() - up - skipped, up, skipped]
	)
	_note((s("stopped") % [failed, log_file]) if failed != "" else done)
	done_label.text = s("set_up") if failed == "" else s("not_set_up") % failed
	if failed != "":
		_show_log(true)


## "1.1 GB" / "620 MB": one left-to-right piece (a Unicode isolate, a no-break space), so a Hebrew line keeps the number
## before its unit and on one line.
static func _gb(x: float) -> String:
	var t := ("%.0f\u00a0MB" % (x * 1000)) if x < 1.0 else ("%.1f\u00a0GB" % x)
	return "\u2066" + t + "\u2069"


## A duration in the wizard's language.
func _duration(sec: float) -> String:
	return duration(sec, Settings.language == "he")
