# Modern IAF's text over the flight (flight/flight_ui.gd, modern-iaf/docs/front-end.md §8) in English and Hebrew: a
# clean start (no pause menu, the flight running; H opens nothing), the radio lines in the sim's band (not the
# original's console) and nothing else there, entirely in the game's language but for callsigns and runway designators,
# and no key hint over the flight at any time (the user, 2026-11-15: "we said to remove it completely").
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_flight_ui.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	for lang in ["en", "he"]:
		s.language = lang
		var tv := await _start(2012)
		var sim_flight: Node = tv.addon
		var ui: Control = sim_flight.ui
		check(_no_key_hint(tv), "%s: no key hint at the start" % lang)
		check(tv.fe_overlay == null and not paused, "%s: a clean start: no pause menu, the flight runs" % lang)
		await _layout(sim_flight, lang + " start")
		if lang == "en":
			s.language = "he"  # as the pause menu's Preferences switch it over the flight
			await frames(2)
			check(_no_key_hint(tv), "en → he over the flight: no key hint")
			await _layout(sim_flight, "en → he")
			s.language = "en"
			await frames(2)
			await _layout(sim_flight, "he → en")
		var h := InputEventKey.new()
		h.keycode = KEY_H
		h.physical_keycode = KEY_H
		h.pressed = true
		var raised: bool = sim_flight.kneeboard.raised
		tv._unhandled_input(h)
		await frames(1)
		check(sim_flight.kneeboard.raised != raised and not paused, "%s: H the notebook, the flight runs" % lang)
		tv._unhandled_input(h)
		await frames(1)
		check(sim_flight.kneeboard.raised == raised, "%s: H again puts it back" % lang)
		await fly(tv, 2.0)
		check(_no_key_hint(tv), "%s: no key hint later" % lang)
		# The tower's answer and the pilot's call: in the band, in the game's language, each as its voice starts.
		sim_flight.pick("startup")
		# Each line stays only while its voice plays (A141) and the radio net says one at a time, so the band is polled.
		var said: Array = []  # each line the band showed, in order
		var sizes: Array = []
		var inside := true
		for i in 200:  # 20 s real time at most
			for line in ui.band_texts():
				if line in said:
					continue
				said.append(line)
				await frames(1)  # laid out
				inside = inside and Rect2(Vector2.ZERO, ui.size).encloses(ui.find_child("Band", true, false).get_rect())
				sizes.append_array(ui._lines.map(func(x): return x[0].get_child(0).get_theme_font_size("font_size")))
				# The lines said in English show in Hebrew after a switch (the Mac's take-off, 2026-11-13).
				if lang == "en" and said.size() == 1:
					s.language = "he"
					await frames(2)
					var shown: Array = ui.band_texts()
					check(shown.any(func(t): return "מגדל" in t), "en → he: the band in Hebrew (%s)" % [shown])
					_no_english("en → he", shown)
					s.language = "en"
					await frames(2)
					shown = ui.band_texts()
					check(shown.any(func(t): return "tower" in t), "he → en: the band back in English (%s)" % [shown])
			if said.size() >= 2:
				break
			await create_timer(0.1, true, false, true).timeout
		check(said.size() >= 2, "%s: the radio lines in the band (%s)" % [lang, said])
		check(tv.cockpit.subtitles.is_empty(), "%s: nothing in the original's console" % lang)
		# Only radio over the flight (the user, 25 Nov 2026): damage, a refusal, a cheat put no line anywhere.
		tv.damage_console("Structural damage")
		tv._cockpit_note("Cheat: Reload Weapons")
		await frames(1)
		var notes: Array = ui.band_texts().filter(func(t): return "damage" in t or "Cheat" in t)
		check(notes.is_empty() and tv.cockpit.subtitles.is_empty(), "%s: no non-radio line (%s)" % [lang, notes])
		var radio: Node = tv.radio
		var missing := Array(radio.phrases.missing_hebrew())
		check(missing.is_empty(), "he: every phrase particle has its Hebrew text (%s)" % [missing])
		if lang == "he":
			_no_english(lang, said)
		check(inside, "%s: the band inside the view" % lang)
		check(
			not sizes.is_empty() and sizes.all(func(z): return z == ui.SUBTITLE_PX),
			"%s: the band's lines at subtitle size (%s)" % [lang, sizes]
		)
		await _nothing_through(tv)
	s.language = "en"
	# The start-up mission opens with the notebook raised at its START-UP page (training.md §11).
	var tv := await _start(2011)
	await frames(3)
	var ui: Control = tv.addon.ui
	var side: Control = ui.find_child("Checklist", true, false)
	var kb: Node = tv.addon.kneeboard
	check(not paused, "start-up: the flight runs")
	check(side != null and side.visible and kb.raised, "start-up: the notebook is raised")
	check(
		kb.board.current_id() == "startup" and String(tv.addon.card.current().get("id")) == "batt",
		"start-up: its CHECKLIST page, BATT the first open item"
	)
	check(
		side.position.x > ui.size.x / 2.0,
		"start-up: the notebook at the side (x %d of %d)" % [side.position.x, ui.size.x]
	)
	var info: String = tv.hud_label.text
	check(
		info.begins_with("mission: ramon_startup") and info.ends_with("fps"),
		"the F12 line: mission and FPS (%s)" % info
	)


## Hebrew radio lines: no English word but the runway designators' letters.
func _no_english(what: String, lines: Array) -> void:
	var rx := RegEx.create_from_string("[A-Za-z]+")
	for line in lines:
		var latin := rx.search_all(line).map(func(m): return m.get_string())
		var stray := latin.filter(func(w): return not w in ["L", "R", "C"])
		check(stray.is_empty(), '%s: no English word in "%s" (%s)' % [what, line, stray])


## Every overlay laid out for the game's language (the Mac's Hebrew radio menu at the left, 2026-11-13): the panel
## (the radio menu) at the inline-start top, its text in the language; the band and the hint centred; the notebook's
## pages mirrored in Hebrew.
func _layout(sim_flight: Node, what: String) -> void:
	var ui: Control = sim_flight.ui
	var he: bool = settings().language == "he"
	sim_flight.set_open(true)
	await frames(2)
	var r: Rect2 = ui.panel.get_rect()
	var right := r.get_center().x > ui.size.x / 2.0
	check(ui.panel.visible and right == he, "%s: the radio menu at the %s (%s)" % [what, "right" if he else "left", r])
	var menu := "\n".join(ui.menu_texts())
	check(("מגדל" in menu) == he, "%s: the menu in the language (%s)" % [what, menu])
	check(ui.menu_box.is_layout_rtl() == he, "%s: the panel's text direction" % what)
	# Not in use, the menu closes by itself MENU_S after it opened (training.md §8); a held modifier keeps it open.
	sim_flight._menu_at -= int((sim_flight.MENU_S - 1.0) * 1000.0)
	var ctrl := InputEventKey.new()
	ctrl.keycode = KEY_CTRL
	ctrl.pressed = true
	sim_flight.key(ctrl)
	await frames(2)
	check(sim_flight.open and ui.panel.visible, "%s: the radio menu stays open while in use" % what)
	sim_flight._menu_at -= int((sim_flight.MENU_S + 0.5) * 1000.0)
	await frames(2)
	check(not sim_flight.open and not ui.panel.visible, "%s: the radio menu closes by itself" % what)
	sim_flight.set_open(false)
	var c: Control = ui.find_child("Band", true, false)
	var mid := c.get_rect().get_center().x
	check(absf(mid - ui.size.x / 2.0) < 2.0 or c.size.x == 0.0, "%s: the band centred (%d)" % [what, mid])
	check(sim_flight.kneeboard.board.rtl == he, "%s: the notebook's pages in the language" % what)


## Nothing of the flight's 2D layers (the radio band, messages, the cockpit's text) shows through the front end over
## the flight: the pause menu, its Settings, Keys and Joystick screens. Closing it brings them back.
func _nothing_through(tv: Node) -> void:
	var before: Array = tv.find_children("*", "CanvasLayer", true, false).filter(
		func(l): return l.visible and l.layer >= 0
	)
	tv._esc_key()
	await frames(2)
	var fe_layer: Node = tv.fe_overlay.get_parent()
	for page in ["", "prefs", "keys", "joystick"]:
		if page != "":
			tv.fe_overlay.show_page(page)
			await frames(2)
		var through: Array = tv.find_children("*", "CanvasLayer", true, false).filter(
			func(l): return l != fe_layer and l.visible and l.layer >= 0
		)
		check(through.is_empty(), "pause %s: no flight layer over the 3D view (%s)" % [page, through])
	tv.close_front_end()
	await frames(2)
	check(before.all(func(l): return l.visible), "the flight's layers back after the front end closes")
	check(not paused, "the flight runs again")
	tv._quit_key()
	await frames(2)
	check(tv._msgbox == null and tv.fe_overlay != null, "Leave mission (Ctrl + Q) opens the pause menu")
	tv.close_front_end()
	await frames(2)


## No key hint over the flight: no text naming Esc or the pause menu in the flight's own overlay (flight_ui.gd and the
## add-on), and no node of the old hint.
func _no_key_hint(tv: Node) -> bool:
	var ui: Control = tv.addon.ui
	if ui.find_child("Hint", true, false) != null:
		return false
	for l in tv.addon.find_children("*", "Label", true, false) + ui.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and (l.text == "Esc" or "Pause menu" in l.text or "תפריט השהיה" in l.text):
			return false
	return true


func _start(id: int) -> Node:
	load("res://flight/fly.gd").start(id)
	var tv: Node = null
	await process_frame
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground or tv.get("addon") == null:
		await process_frame
		tv = current_scene
	await frames(2)
	return tv
