# Modern IAF's setup wizard (modern-iaf/setup/wizard.gd, modern-iaf/docs/setup.md) on an empty scratch assets folder:
#   IAF_ASSETS_DIR=<empty dir> IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_setup_wizard.gd --log-file <temp>
# The four pages in order, in English and in Hebrew (mirrored); the Imagery page with no choice (the Survey of Israel
# always, its pass guidance and sheet link), its download step first with the missing sheets' size, the sheets on
# disk counted and not downloaded again (fake sheets); the
# Attributions dialog from Welcome (opens, mirrored, the exact Copernicus lines, closes with Esc and with Close); the
# Install page's rows from the sim's plan and their preview; no other game named on any page; abandoned preview
# checks are fetched; a finished run survives a language change, and Back from Install forgets it; the time left's two
# forms; Done's menu tick adds and removes the launchers (in a scratch IAF_LAUNCHER_ROOT); Done's Start the game opens
# the front end in the same process. It runs no step
# (the real run: modern-iaf/docs/setup.md "Checks"). It needs IAF_ASSETS_DIR (tools/test.sh gives it a scratch
# folder): without it the first check fails and nothing else runs.
# A data folder inside the game's folder ($IAF_GAME_DIR, a scratch one) is refused by Settings and by Change….
extends "res://../tests/godot/base.gd"

## The Copernicus WorldDEM-30 licence's lines (b) and (c), word for word (modern-iaf/docs/terrain.md §5).
const LINE_B := (
	"produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 "
	+ "provided under COPERNICUS by the European Union and ESA; all rights reserved"
)
const LINE_C := (
	"The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for "
	+ "any use of the Copernicus WorldDEM-30"
)


func run() -> void:
	var assets := OS.get_environment("IAF_ASSETS_DIR")
	check(assets != "", "IAF_ASSETS_DIR is set (a scratch folder)")
	if assets == "":
		return
	# The test removes built data and downloads: never in a folder that holds any.
	var bare := DirAccess.get_files_at(assets).is_empty() and DirAccess.get_directories_at(assets).is_empty()
	check(bare, "IAF_ASSETS_DIR is an empty folder")
	if not bare:
		return
	# Done's menu tick writes here, never into the player's menu.
	OS.set_environment("IAF_LAUNCHER_ROOT", assets.path_join("xdg"))
	# The ground built here, with its sheets; ready-made: _ready_made.
	OS.set_environment("IAF_GROUND_URL", "off")
	# A fresh choice: nothing left out (an earlier run's choice file goes).
	DirAccess.remove_absolute(assets.path_join("converted/modern-iaf/setup.json"))
	# The window takes the focus before the wizard's _ready: no page yet, no script error (base.gd counts them).
	var early: Control = load("res://setup/wizard.tscn").instantiate()
	early.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(early.at() == "", "the focus before the pages exist does nothing")
	early.free()
	change_scene_to_file("res://setup/wizard.tscn")
	await frames(5)
	var w: Control = current_scene
	check(w != null and w.PAGES[w.page] == "welcome", "the wizard opens on Welcome")
	check(get_root().title == "Modern IAF — Setup", "the window title")
	_data_folder_rule(w, assets + "-folders")
	var tools: Dictionary = IafSetup.tools()
	var room: bool = w.free_gb(assets) < 0 or w.free_gb(assets) >= w.need_gb(true)
	check(w.req_ok == (tools.gdal and tools.curl and room), "Next waits for GDAL, curl and the space (%s)" % tools)
	check(w.next_button.disabled != w.req_ok, "Next follows the requirements")
	check(w.find_child("Requirements", true, false) != null, "the requirements box")
	for lang in ["en", "he"]:
		w.show_page(0)
		w.set_language(lang)
		await frames(2)
		check(
			w.layout_direction == (Control.LAYOUT_DIRECTION_RTL if lang == "he" else Control.LAYOUT_DIRECTION_LTR),
			"%s: the layout's direction" % lang
		)
		check(
			w.page == 0 and w.lang_pick.selected == (1 if lang == "he" else 0),
			"%s: stays on Welcome, the picker shows it" % lang
		)
		check(w.next_button.text == ("הבא" if lang == "he" else "Next"), "%s: Next's label" % lang)
		var logo := w.find_child("Logo", true, false) as TextureRect
		check(
			logo != null and logo.texture != null and logo.accessibility_name == w.s("name"),
			"%s: the logo in the top bar" % lang
		)
		check(w.PAGES.size() == 4, "%s: four pages" % lang)
		var all_text := ""
		for p in w.PAGES.size():
			w.show_page(p)
			await frames(1)
			all_text += _texts(w)
		for banned in ["Jane", "1998", "iafjets", "reborn"]:
			check(not banned.to_lower() in all_text.to_lower(), "%s: no page names %s" % [lang, banned])
		# The Attributions: a modal dialog from Welcome's button.
		w.show_page(0)
		var d: AcceptDialog = w.credits_dialog
		check(not d.visible, "%s: the Attributions are closed at first" % lang)
		var b: Button = w.find_child("Credits", true, false)
		check(
			b != null and b.text == ("קרדיטים ורישיונות" if lang == "he" else "Attributions"), "%s: the button" % lang
		)
		b.pressed.emit()
		await frames(2)
		check(d.visible and d.exclusive, "%s: the button opens the modal" % lang)
		check(d.is_layout_rtl() == (lang == "he"), "%s: the modal's direction" % lang)
		var credits := _texts(d)
		check(LINE_B in credits, "%s: Copernicus line (b) verbatim" % lang)
		check(LINE_C in credits, "%s: Copernicus line (c) verbatim" % lang)
		for name in [
			"OpenStreetMap",
			"Sentinel",
			"Survey of Israel",
			"Kokoro",
			"BlueTTS",
			"FlightGear",
			"TP-1538",
			"Heebo",
			"ikbenraar",
			"Godot Engine",
			"Typst",
			"Yale Bright Star Catalogue"
		]:
			check(name in credits, "%s: the attributions name %s" % [lang, name])
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.physical_keycode = KEY_ESCAPE
		esc.pressed = true
		get_root().push_input(esc)
		await frames(2)
		check(not d.visible, "%s: Esc closes the modal" % lang)
		b.pressed.emit()
		await frames(2)
		d.get_ok_button().pressed.emit()
		await frames(2)
		check(not d.visible and d.get_ok_button().text == ("סגירה" if lang == "he" else "Close"), "%s: Close" % lang)
		if lang == "he":
			for word in ["התקנה", "הקודם", "סיום", "תצלומי לוויין"]:
				check(word in all_text, "he: the approved wording %s" % word)
	check((w.theme.default_font as FontVariation).base_font.get_font_name() == "Heebo", "the Heebo font is loaded")
	w.show_page(1)
	await _survey(w, assets)
	await _ready_made(w)
	w._on_back()
	check(w.page == 0, "Back goes to Welcome")
	w.show_page(2)
	# Install is off while the steps do not fit the scratch folder's disk.
	var fits: bool = w.room_low(w.free_gb(assets)) == ""
	check(w.next_button.text == "התקנה" and w.next_button.disabled != fits, "Install waits for the button")
	check(
		(
			w.rows.keys()
			== [
				"mapi2015-fetch",
				"sim-terrain",
				"sim-db",
				"sim-fm",
				"sim-own",
				"sim-models",
				"sim-airbases",
				"sim-missions",
				"sim-scenery",
				"sim-textures",
				"sim-terrain-iran"
			]
		),
		"the sim's steps in order"
	)
	var t := Time.get_ticks_msec()
	while not w.jobs.is_empty() and Time.get_ticks_msec() - t < 30000:
		await process_frame
	check(w.rows["sim-terrain"].state.text == "ירוץ", "an empty root: the terrain will run (the preview)")
	await _include(w, assets)
	_room(w)
	# Two checks at once: the first is abandoned, and both answers are fetched (IafSetup keeps no stale job).
	w._preview_sim()
	w._preview_sim()
	t = Time.get_ticks_msec()
	while not w.jobs.is_empty() and Time.get_ticks_msec() - t < 30000:
		await process_frame
	check(w.jobs.is_empty(), "an abandoned preview check is fetched and dropped")
	# A finished run (as IafSetup.poll ends one), then the language changes: Install and Done still show it.
	w.finished = true
	w.failed = ""
	w.last_steps = IafSetup.sim_plan(w.SURVEY_ID).map(
		func(st): return {"id": st.id, "title": st.title, "state": "done", "fraction": 1.0}
	)
	w._show_result()
	w.set_language("en")
	check(
		w.page == 2 and w.rows["sim-missions"].state.text == "done" and w.next_button.text == "Next",
		"a finished run survives the language change"
	)
	check(w.done_label.text == "Modern IAF is set up.", "Done says so")
	# A skipped optional step: its reason and Retry under it, the note counts it; a ticked Run again brings Install.
	var why := "GDAL is needed (gdalwarp, ogr2ogr)"
	w.last_steps = IafSetup.sim_plan(w.SURVEY_ID).map(
		func(st):
			var sk: bool = st.id == "sim-scenery"
			return {
				"id": st.id,
				"title": st.title,
				"state": "skipped" if sk else "up_to_date",
				"detail": why if sk else "",
				"fraction": 1.0
			}
	)
	w._show_result()
	var sc: Dictionary = w.rows["sim-scenery"]
	check(
		(
			sc.state.text == "skipped"
			and sc.why.visible
			and sc.reason.text == w.s("why_gdal")
			and sc.retry.text == "Retry"
		),
		"a skipped step shows its reason and Retry"
	)
	check(sc.retry.pressed.is_connected(w.start_install), "Retry runs setup again, with no redo of its own")
	check(not w.rows["sim-db"].why.visible, "an up-to-date step shows no reason")
	check("1 skipped" in w.install_note.text and w.next_button.text == "Next", "the note counts the skipped step")
	# A scenery built without its building heights: done, one line in the page's language, nothing to press.
	var made: String = w.assets.path_join("converted/terrain/israel/scenery")
	DirAccess.make_dir_recursive_absolute(made)
	FileAccess.open(made.path_join("manifest.json"), FileAccess.WRITE).store_string('{"missing": ["GHS_x.zip"]}')
	for lang in ["he", "en"]:
		w.set_language(lang)
		sc = w.rows["sim-scenery"]
		w._fill_rows([{"id": "sim-scenery", "title": "", "state": "done", "detail": ""}])
		check(
			(
				sc.why.visible
				and sc.reason.text == w.s("why_heights")
				and not sc.retry.visible
				and not sc.report.visible
				and sc.state.text == w.s("state_done")
			),
			"no building heights yet: done, and the row says so (%s)" % lang
		)
	FileAccess.open(made.path_join("manifest.json"), FileAccess.WRITE).store_string(
		'{"missing": ["GHS_x.zip", "ms-Syria-1.csv.gz"]}'
	)
	w._fill_rows([{"id": "sim-scenery", "title": "", "state": "done", "detail": ""}])
	check(sc.why.visible and sc.reason.text == w.s("why_areas"), "more than heights missing: the areas' line")
	FileAccess.open(made.path_join("manifest.json"), FileAccess.WRITE).store_string('{"missing": []}')
	w._fill_rows([{"id": "sim-scenery", "title": "", "state": "done", "detail": ""}])
	check(not sc.why.visible, "the heights there: no line")
	DirAccess.remove_absolute(made.path_join("manifest.json"))
	DirAccess.remove_absolute(made)
	# A failed step says what to do in the page's language, by the error's class; the tooltip keeps the error.
	for c in [
		["a.tif: download failed (the server sent nothing); run setup again later", "download"],
		["a.tif: checksum mismatch (got 1, pinned 2): the file at https://x changed", "checksum"],
		["a.tif.part: in use (os error 32)", "no_write"],
		["writing a: No space left on device (os error 28)", "disk_full"],
		["gdalwarp failed (exit code: 1)", "converter"]
	]:
		w._fill_rows([{"id": "sim-scenery", "title": "", "state": "failed", "detail": c[0]}])
		check(
			sc.reason.text == w.s("fail_" + c[1]) and sc.why.visible and sc.state.tooltip_text == c[0],
			"a failed step's line: " + c[1]
		)
	# The ground textures not downloaded, refused or offline: one line says that the game works without them.
	var tex: Dictionary = w.rows["sim-textures"]
	for c in [
		["failed", "a.zip: download failed (the connection was lost); run setup again to resume it", "why_textures"],
		["skipped", "ambientcg.com cannot be reached (offline?): run setup again online", "why_textures"],
		["failed", "a: No space left on device (os error 28)", "fail_disk_full"],
		["failed", "a.zip: download failed (disk full: curl could not write, curl exit code 23)", "fail_disk_full"]
	]:
		w._fill_rows([{"id": "sim-textures", "title": "", "state": c[0], "detail": c[1]}])
		check(tex.reason.text == w.s(c[2]) and tex.retry.visible, "the ground textures %s: %s" % [c[0], c[2]])
	var no_room := "disk full: ready-made data unavailable: free 11.9 GB more"
	check(w.failure(no_room) == w.s("fail_no_room") % w._gb(11.9), "no room to build here: the space to free")
	# Its Report a problem: the step, the raw error and the log's end, the home folder as "~"; on a failed step only.
	check(sc.report.visible, "a failed step offers the report")
	var home := OS.get_environment("USERPROFILE" if OS.get_name() == "Windows" else "HOME")
	var log_was: String = w.log_file
	w.log_file = OS.get_cache_dir().path_join("iaf-setup-report-%d.log" % OS.get_process_id())
	FileAccess.open(w.log_file, FileAccess.WRITE).store_string("first\nassets: %s/iaf\nlast line\n" % home)
	w._fill_rows([{"id": "sim-scenery", "title": "", "state": "failed", "detail": "gdalwarp: %s/a.tif" % home}])
	var link: String = w.report_url("sim-scenery").uri_decode()
	for held in ["**Step:** sim-scenery", "**What failed:** gdalwarp: ~/a.tif", "assets: ~/iaf", "last line"]:
		check(held in link, "the report holds " + held)
	check(not home in link, "the report hides the home folder")
	DirAccess.remove_absolute(w.log_file)
	w.log_file = log_was
	w._fill_rows([{"id": "sim-scenery", "title": "", "state": "skipped", "detail": "x"}])
	check(
		sc.retry.is_visible_in_tree() == sc.why.is_visible_in_tree() and not sc.report.visible, "a skipped step: none"
	)
	var pass_gone := "data.gov.il: the pass expired: https://data.gov.il/x"
	check(w.failure(pass_gone) == pass_gone, "the expired pass keeps its text with the link")
	# A failed optional step does not hold the player on Install; a required one, or a cancelled run, does.
	for c in [
		["sim-scenery", "failed", "Next"], ["sim-db", "failed", "Install"], ["sim-scenery", "cancelled", "Install"]
	]:
		var steps: Array = IafSetup.sim_plan(w.SURVEY_ID).map(
			func(st):
				return {
					"id": st.id,
					"title": st.title,
					"required": st.required,
					"state": c[1] if st.id == c[0] else "done",
					"detail": "why" if st.id == c[0] else "",
					"fraction": 1.0
				}
		)
		w.failed = "%s: %s" % [c[0], c[1]]
		w.finished = true
		w.redo_check.button_pressed = true
		w.rows["sim-terrain"].redo.set_pressed_no_signal(true)
		check(w.redo_ids() == PackedStringArray(["*"]), "Redo every step is asked for")
		w._finished({"steps": steps})
		check(w.redo_ids().is_empty(), "%s %s: Install and Retry go on, no finished step is built again" % [c[0], c[1]])
		w._update()
		check(w.next_button.text == c[2], "%s %s: the button says %s" % c)
		if c[2] == "Next":
			check(
				sc.why.visible and "1 skipped" in w.install_note.text, "its reason and Retry stay, the note counts it"
			)
	w.failed = ""
	w.finished = true
	w.last_steps = w.last_steps.map(
		func(st): return st.merged({"state": "skipped" if st.id == "sim-scenery" else "up_to_date"}, true)
	)
	w._show_result()
	sc.redo.button_pressed = true
	check(not w.finished and w.next_button.text == "Install", "a ticked Run again brings Install back")
	sc.redo.button_pressed = false
	w.finished = true
	w._show_result()
	w._on_back()
	check(w.page == 1 and not w.finished, "Back from Install forgets the run")
	w.show_page(2)
	check(
		w.next_button.text == "Install" and w.rows["sim-missions"].state.text != "done",
		"changed choices can be installed"
	)
	# The whole run's time left (IafSetup.poll's left / step / of): unmeasured, the step count; measured, "all steps".
	check(w.total_text({"left": -1.0, "step": 4, "of": 7}) == "All steps: step 4 of 7", "no measurement: step N of M")
	check(w.total_text({"left": 600.0, "step": 0, "of": 0}) == "All steps: about 10 min left", "measured: all steps")
	check(w.total_text({"left": 0.0, "step": 0, "of": 0}) == "", 'nothing left measured: no "about 0 s"')
	w.rows["sim-terrain"].left = 7200.0
	check(
		w.total_text({"left": 600.0, "step": 0, "of": 0}) == "All steps: about 2 h 00 min left",
		"never less than a running step's own time left"
	)
	w.rows["sim-terrain"].left = -1.0
	await _menu_entry(w, assets.path_join("xdg"))
	# Done: Start the game (primary) and Close; no instructions; Start opens the sim's front end in this process.
	w.show_page(3)
	for lang in ["he", "en"]:
		w.set_language(lang)
		await frames(1)
		check(
			w.next_button.text == ("להתחיל לשחק" if lang == "he" else "Start the game") and w.close_button.visible,
			"%s: Done has Start the game and Close" % lang
		)
		check(w.close_button.text == ("סגירה" if lang == "he" else "Close"), "%s: Close's label" % lang)
		check(
			w.next_button.theme_type_variation == "Primary" and w.close_button.theme_type_variation == "",
			"%s: Start the game is the primary button" % lang
		)
		# The launcher commands only: the credits name the tools folder tools/modern-iaf.
		var texts := _texts(w)
		check(
			not (
				"start-modern-iaf" in texts
				or "./modern-iaf" in texts
				or "modern-iaf.ps1" in texts
				or "modern-iaf-setup" in texts
			),
			"%s: no instructions to start it" % lang
		)
	w.next_button.pressed.emit()
	await frames(5)
	check(
		current_scene != null and current_scene.scene_file_path == get_root().get_node("Settings").front_end_scene(),
		"Start opens the front end"
	)


## The Imagery page (no choice): the Survey of Israel always, with the pass guidance and the sheet link, and no
## scope pick or choice button; its download step comes first on Install with the missing sheets' size, fewer with
## 10 on disk, and with all 79 on disk (fake, removed after) nothing to download, read again each time Install
## shows. Nothing runs.
func _survey(w: Control, assets: String) -> void:
	check(w.sheets == 0 and w.SURVEY_ID == "mapi2015", "no sheets: the Survey over all of Israel is set up")
	check(w.find_child("CopySheetLink", true, false) != null, "the Survey's sheet link")
	check(w.find_child("SurveyScope", true, false) == null, "no scope pick")
	check(w.pages[1].find_children("*", "BaseButton", true, false).size() == 1, "no choice: the sheet link alone")
	var free: float = w.free_gb(assets)
	check(
		w.space_ok == (free < 0 or free >= w.need_gb(true)) and w.space_note.visible != w.space_ok,
		"the Imagery page checks the free space (%.1f GB free, %.1f needed)" % [free, w.need_gb(true)]
	)
	check(w.need_gb() > w.SURVEY_ALL_GB, "the space counts the whole Survey")
	w.space_ok = false
	w._update()
	check(w.next_button.disabled, "Next waits while the build does not fit")
	w._check_space()
	w.show_page(2)
	check(w.rows.keys()[0] == "mapi2015-fetch", "the Survey's download step comes first")
	var sizes: Label = w.rows["mapi2015-fetch"].sizes
	check(sizes.visible and sizes.text == w.s("dl") % w._gb(w.SURVEY_ALL_GB), "its download: %s" % sizes.text)
	var dir := assets.path_join("source/imagery/mapi2015")
	DirAccess.make_dir_recursive_absolute(dir)
	for n in ["nzr", "gdr", "rsh", "bsv", "zlm", "tmt", "hmr", "mzr", "sdb", "svt"]:
		FileAccess.open(dir.path_join(n + ".zip"), FileAccess.WRITE).store_string("z")
	check(
		IafSetup.sim_ground(assets, w.repo, w.SURVEY_ID).sheets == 69,
		"some sheets on disk: only the missing ones download"
	)
	# Back to Imagery and Install again: the row reads the sheets on disk anew.
	w.show_page(1)
	w.show_page(2)
	check(sizes.text == w.s("dl") % w._gb(69 * w.SURVEY_ALL_GB / 79), "the missing sheets' download: %s" % sizes.text)
	# Every sheet of tools/imagery/mapi2015_sheets.tsv on disk: nothing to download (strip_edges: a CRLF checkout).
	var tsv := FileAccess.get_file_as_string(w.repo.path_join("tools/imagery/mapi2015_sheets.tsv"))
	for line in tsv.split("\n", false):
		FileAccess.open(dir.path_join(line.strip_edges().get_file()), FileAccess.WRITE).store_string("z")
	check(IafSetup.sim_ground(assets, w.repo, w.SURVEY_ID).sheets == 0, "all 79 sheets on disk: none missing")
	w.show_page(1)
	w.show_page(2)
	check(sizes.text == w.s("dl_none"), "all sheets on disk: nothing to download")
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	var t := Time.get_ticks_msec()
	while not w.jobs.is_empty() and Time.get_ticks_msec() - t < 30000:
		await process_frame
	w.show_page(1)


## A ready-made ground: its size on Welcome and on its row, no word about sheets, and the line while setup builds here
## because the server does not answer. The wizard's `ground` stands in for the package; nothing runs.
func _ready_made(w: Control) -> void:
	var was: Dictionary = w.ground
	w.ground = {"from": "package", "download": 3_700_000_000, "disk": 3_760_000_000, "sheets": 0}
	# The sizes come from this version's packages: nothing runs, so nothing is asked of their server.
	OS.unset_environment("IAF_GROUND_URL")
	var all: Dictionary = w._sizes()
	check(all.download > 4.5e9 and all.download < 5.0e9, "a new player's download: %d" % all.download)
	check(all.need > all.disk and all.need < 7.5e9 and all.need_required < all.need, "its space: %s" % all)
	w._show_facts()
	var text := " ".join(w.pages[0].find_children("*", "Label", true, false).map(func(l): return l.text))
	check(w._gb(all.download / 1e9) in text and w.s("ground_package") in text, "Welcome shows the whole download")
	check(not w._gb(w.S2_GB) in text, "and no Sentinel-2 download")
	check(w._gb(all.need / 1e9) in w.room_low(6.0), "6 GB free: Install names the space: %s" % w.room_low(6.0))
	check(w.room_low(all.need / 1e9) == "" and w.room_low(-1.0) == "", "enough, or not known: no line")
	# A run that stopped: what it left on the disk is not asked for again.
	for f in [
		"converted/terrain/israel/.package_israel/part",
		"converted/terrain/israel/.package_scenery/part",
		"thirdparty/ambientcg/part"
	]:
		var left: float = all.need / 1e9 - _need_with(w, f, 100_000_000)
		check(is_equal_approx(left, 0.1), "0.1 GB there already in %s: %.2f GB less" % [f, left])
	var was_out: Array = w.excluded
	w.excluded = was_out + ["sim-scenery", "sim-textures"]
	w._show_facts()
	check(w.room_low(6.0) == "", "6 GB free is enough without the optional steps")
	var less: Dictionary = w._sizes()
	check(all.download - less.download > 8e8 and w.dl_label.text == w._gb(less.download / 1e9), "unticked: %s" % less)
	w.excluded = was_out
	OS.set_environment("IAF_GROUND_URL", "off")
	for id in w.rows:
		w.rows_box.remove_child(w.rows[id].box)
		w.rows[id].box.queue_free()
	w.rows.clear()
	var step := {"id": "mapi2015-fetch", "title": "", "state": "running", "fraction": 0.0, "required": true}
	w._fill_rows([step])
	var r: Dictionary = w.rows["mapi2015-fetch"]
	check(w._gb(3.7) in r.sizes.text and not r.why.visible, "its row: %s" % r.sizes.text)
	step.detail = "ready-made data unavailable"
	w._fill_rows([step])
	check(r.why.visible and r.reason.text == w.s("why_ready_made") and not r.retry.visible, "the fallback's line")
	check(r.title.text == w.s("step_mapi2015-fetch") and "17.3" in r.sizes.text, "then the sheets' name and size")
	w.ground = was
	w.show_page(1)


## Install is off only while the ticked steps do not fit: on with the space not known, for the front end's Update and
## after a finished run; the window's focus checks again and keeps a line about something else and a run's end.
func _room(w: Control) -> void:
	var need: float = w.need_gb()
	w._check_room(need - 0.1)
	check(w.next_button.disabled and w.install_note.text == w.room_low(need - 0.1), "too little space: Install off")
	for free in [need, -1.0]:
		w._check_room(free)
		check(not w.next_button.disabled and w.install_note.text == "", "%.1f GB free: Install on" % free)
	w.then_front = true
	w._check_room(0.0)
	check(not w.next_button.disabled, "the front end's Update: no check here, also after it failed")
	w.then_front = false
	var fits: bool = w.room_low(w.free_gb(w.assets)) == ""
	var on: Array = w.rows.keys().filter(func(id): return w.rows[id].include and w.rows[id].include.button_pressed)
	w.log_view.text = "log"
	w._check_room(0.0)
	w.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(w.next_button.disabled != fits and (w.install_note.text == "") == fits, "focus: Install is checked again")
	w._check_room(-1.0)
	w._note("another line")
	w.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(w.install_note.text == ("another line" if fits else w.room_low(w.free_gb(w.assets))), "focus: the line")
	w._check_room(-1.0)
	for why in ["", "sim-db: failed"]:
		w.failed = why
		w.finished = true
		w._note("the run's end")
		w.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		check(w.finished and w.install_note.text == "the run's end", "focus: a run's end stays (%s)" % why)
		check(not w.next_button.disabled, "a run's end: the button is on (%s)" % why)
	w.failed = ""
	w.finished = true
	w.room_ok = false
	w._update()
	check(not w.next_button.disabled, "a finished run: Next is on without space")
	w.finished = false
	check(
		(
			w.log_view.text == "log"
			and on == w.rows.keys().filter(func(id): return w.rows[id].include and w.rows[id].include.button_pressed)
		),
		"focus: the log and the ticks stay"
	)
	w.log_view.text = ""
	w._check_room()


## `path` under the scratch assets as a file of `size` bytes (sparse), the need without it, and the file gone again.
func _need_with(w: Control, path: String, size: int) -> float:
	var file: String = w.assets.path_join(path)
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	FileAccess.open(file, FileAccess.WRITE).resize(size)
	var need: float = w.need_gb()
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(file.get_base_dir())
	return need


## The Include ticks: a required row has none (an empty slot keeps the names in line), optional ones are on by default
## with their sizes, the Epic Fury map off until ticked; unticking one leaves it out (remembered, "left out", never
## run); unticking a built one asks to remove its data, which Remove frees. A required step left out by an older choice
## file runs.
func _include(w: Control, assets: String) -> void:
	await frames(2)
	var name_x: float = w.rows["sim-scenery"].sizes.get_parent().global_position.x
	for id in w.rows:
		var r: Dictionary = w.rows[id]
		var opt: bool = id in ["sim-scenery", "sim-textures", "sim-terrain-iran"]
		if opt:
			var on: bool = id != "sim-terrain-iran"
			check(r.include.button_pressed == on and not r.include.disabled, "%s: Include free, ticked %s" % [id, on])
		else:
			check(r.include == null and r.bar.get_parent().get_node_or_null("Include") == null, "%s: no tick" % id)
		check(r.sizes.visible == (opt or id == "mapi2015-fetch"), "%s: sizes on an optional row and the Survey's" % id)
		var x: float = r.sizes.get_parent().global_position.x
		check(is_equal_approx(x, name_x), "%s: the name in line with the ticked rows (%.1f, %.1f)" % [id, x, name_x])
	var fetch: PackedStringArray = IafSetup.sim_terrain_fetch(assets, w.repo, true)
	check(not fetch.has("?") and fetch.has("sentinel-2"), "an empty root: the terrain lists its downloads (%s)" % fetch)
	IafSetup.sim_save_excluded(assets, PackedStringArray(["sim-missions", "sim-terrain", "sim-textures"]))
	check(Array(IafSetup.sim_excluded(assets)) == ["sim-textures"], "a required step cannot be left out: it runs")
	IafSetup.sim_save_excluded(assets, PackedStringArray(w.excluded))
	check(w.excluded == ["sim-terrain-iran"], "the Epic Fury map left out until ticked")
	check(w.optional["sim-terrain-iran"].download > 9e9, "its download, about 9 GB, on its row")
	w.rows["sim-terrain-iran"].include.button_pressed = true
	check(w.excluded.is_empty() and IafSetup.sim_excluded(assets).is_empty(), "ticked: included, remembered")
	check(w.optional["sim-scenery"].download > 0, "an empty root: the scenery has a download")
	check(
		"בערך" in w.rows["sim-scenery"].sizes.text,
		"not built: its disk size is an estimate (%s)" % w.rows["sim-scenery"].sizes.text
	)
	w.rows["sim-textures"].include.button_pressed = false
	check(w.excluded == ["sim-textures"], "unticked: left out")
	check(Array(IafSetup.sim_excluded(assets)) == ["sim-textures"], "the choice is remembered at once")
	check(w.rows["sim-textures"].state.text == "לא נכלל" and not w.remove_dialog.visible, "not built: no removal asked")
	w.rows["sim-textures"].include.button_pressed = true
	check(w.excluded.is_empty() and IafSetup.sim_excluded(assets).is_empty(), "ticked again: included")
	# A built scenery: unticking asks, Remove frees it and keeps assets/source.
	var made := ["converted/terrain/israel/scenery/manifest.json", "converted/terrain/israel/roads/main.bin"]
	for f in made:
		DirAccess.make_dir_recursive_absolute(assets.path_join(f).get_base_dir())
		FileAccess.open(assets.path_join(f), FileAccess.WRITE).store_string("x")
	w._load_optional()
	w.rows["sim-scenery"].include.button_pressed = false
	await frames(2)
	check(w.remove_dialog.visible and w.remove_id == "sim-scenery", "a built step left out: remove its data?")
	check(not w.remove_downloads.button_pressed, "the downloads stay unless ticked")
	w.remove_dialog.get_ok_button().pressed.emit()
	await frames(2)
	check(made.all(func(f): return not FileAccess.file_exists(assets.path_join(f))), "Remove deletes its data")
	check(not w.optional["sim-scenery"].built and "התפנו" in w.install_note.text, "the note says what it freed")
	w.rows["sim-scenery"].include.button_pressed = true
	check(IafSetup.sim_excluded(assets).is_empty(), "everything included again")


## Done's menu tick, on by default: showing the page adds the launchers with the icon (here in a scratch
## IAF_LAUNCHER_ROOT, never the player's menu), unticking removes them and is remembered, ticking adds them again.
func _menu_entry(w: Control, xdg: String) -> void:
	var files: Array = (
		{
			"macOS":
			["Applications/Modern IAF.app/Contents/Resources/icon.icns", "Applications/Modern IAF — Setup.app"],
			"Windows": ["Start Menu/Modern IAF/Modern IAF.lnk", "Start Menu/Modern IAF/Modern IAF — Setup.lnk"],
		}
		. get(
			OS.get_name(),
			[
				"applications/modern-iaf.desktop",
				"applications/modern-iaf-setup.desktop",
				"icons/hicolor/scalable/apps/modern-iaf.svg",
				"icons/hicolor/48x48/apps/modern-iaf.png"
			]
		)
	)
	files = files.map(func(f): return xdg.path_join(f))
	var there := func():
		return files.filter(func(f): return FileAccess.file_exists(f) or DirAccess.dir_exists_absolute(f)).size()
	var settings := get_root().get_node("Settings")
	w.show_page(3)
	await frames(3)
	var tick: CheckBox = w.find_child("MenuEntry", true, false)
	check(tick != null and tick.button_pressed and tick.is_visible_in_tree(), "Done: the menu tick, on by default")
	check(tick.text == w.s(w.by_os("menu_linux", "menu_mac", "menu_windows")), "the tick names this system's menu")
	check(there.call() == files.size(), "Done adds the launchers and the icon (%s)" % xdg)
	check(w.menu_note.text == "", "no notice when it worked")
	if OS.get_name() == "Linux":
		var d := FileAccess.get_file_as_string(files[0])
		for line in [
			"Name=Modern IAF",
			"Name[he]=הזרוע הארוכה",
			'Exec="%s"' % w.repo.path_join("start-modern-iaf"),
			"Icon=modern-iaf",
			"Categories=Game;Simulation;",
			"StartupWMClass=Modern IAF"
		]:
			check(line in d.split("\n"), "the game's .desktop: %s" % line)
	tick.button_pressed = false
	check(there.call() == 0 and not settings.menu_entry, "unticked: removed, remembered")
	w.show_page(3)
	await frames(3)
	check(there.call() == 0 and not w.menu_check.button_pressed, "an unticked choice stays off on the page")
	w.menu_check.button_pressed = true
	check(there.call() == files.size() and settings.menu_entry, "ticked again: added again")


## Every visible text under `n` (labels, buttons, check boxes), one per line.
func _texts(n: Node) -> String:
	var out := ""
	if n is Label or n is Button:
		out += n.text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out


## Settings.inside_game, set_data_folder and Change… on a scratch game folder, the saved choice in a scratch per-user
## folder (never the player's).
func _data_folder_rule(w: Control, tmp: String) -> void:
	var inside := tmp.path_join("game/data")
	DirAccess.make_dir_recursive_absolute(inside)
	check(not settings().inside_game(inside), "the checkout has no game folder to keep clear")
	var was := OS.get_environment("IAF_DATA_HOME")
	OS.set_environment("IAF_DATA_HOME", tmp.path_join("home"))
	OS.set_environment("IAF_GAME_DIR", tmp.path_join("game"))
	check(settings().inside_game(inside) and not settings().inside_game(tmp.path_join("game data")), "inside_game")
	var home: String = settings().data_home()
	check(home.begins_with(tmp), "a scratch per-user folder: " + home)
	if home.begins_with(tmp):
		check(not settings().set_data_folder(inside), "a folder inside the game's is not saved")
		var line := Label.new()
		w.choose_data_folder(inside, line)
		check(line.text.ends_with("\n" + w.s("data_inside")), "Change… names why: " + line.text)
		check(not FileAccess.file_exists(home.path_join("data-folder.txt")), "nothing saved")
		line.free()
	OS.unset_environment("IAF_GAME_DIR")
	if was == "":
		OS.unset_environment("IAF_DATA_HOME")
	else:
		OS.set_environment("IAF_DATA_HOME", was)
	OS.execute("rm", ["-rf", tmp])
