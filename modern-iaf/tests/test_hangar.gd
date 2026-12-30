# Modern IAF's Hangar (modern-iaf/docs/front-end.md §12), headless, in English and Hebrew: the first screen; the jets'
# full names, the jet flown last picked (else the first), a click picking another
# (Settings.sim_jet, the F-16 switch) with its card and its model; the card's facts and training; the Settings in the
# top bar; the focus order by Tab and the arrows; the mirrored layout in Hebrew; Fly opening the Missions screen with
# the Hangar crumb back; Esc on the Hangar asking to quit; the jet's view standing still
# when left alone, a drag orbiting it within the limits, the wheel and keys zooming within theirs, the arrows orbiting
# with the focus, a double click resetting it; the turntable rendering only while shown; a fresh install (an empty
# assets folder): what is missing and the setup command, Fly dim and out of the focus, the still picture with no model
# load tried.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_hangar.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const TURNTABLE := "res://shared/aircraft/turntable.gd"


func run() -> void:
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Noa Golan"
	s.sim_jet = ""
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	check(fe.page == "hangar", "the first screen is the Hangar")
	_tails_painted()
	check(s.sim_jet == "f16i", "no jet picked yet: the first, the Sufa, picked")
	for lang in ["en", "he"]:
		s.language = lang
		await walk(fe, lang)
	s.language = "en"
	s.sim_jet = "f35i"
	fe.show_page("hangar")
	await frames(2)
	check((fe.find_child("adir", true, false) as Button).button_pressed, "the jet picked last is picked on entry")
	key(fe, KEY_ESCAPE)
	await frames(2)
	var q := fe.find_child("Modal", true, false)
	check(fe.page == "hangar" and q != null and _has(q, "Quit the sim?"), "Esc on the Hangar asks to quit")
	fe.close_modal()
	await frames(1)
	var tt: TextureRect = fe.find_child("Turntable", true, false)
	# Headless, the window reports itself minimised: the turntable is told to render anyway, as in a real window.
	tt.ignore_minimised = true
	tt._update_mode()
	check(
		tt.vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS and tt.is_processing(),
		"the turntable renders while it can be seen"
	)
	await orbit(fe, tt)
	tt.ignore_minimised = false
	tt._update_mode()
	check(tt.vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "minimised, the turntable renders nothing")
	await _comes_in(fe)
	_stills(fe)
	tt = fe.find_child("Turntable", true, false)
	tt.ignore_minimised = true
	tt.hide()
	check(
		tt.vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and not tt.is_processing(),
		"hidden, the turntable renders nothing"
	)
	tt.ignore_minimised = false
	await no_data(fe)
	s.pilot_name = ""


func walk(fe: Control, lang: String) -> void:
	var he := lang == "he"
	var s := settings()
	s.sim_jet = "f16i"
	fe.show_page("hangar")
	await frames(3)
	check(fe.layout_direction == (Control.LAYOUT_DIRECTION_RTL if he else Control.LAYOUT_DIRECTION_LTR), lang + ": dir")
	check(_has(fe, 'דת"ק' if he else "Hangar"), "%s: the crumb is the Hangar" % lang)
	var names := ["F-16I סופה", "F-16D ברק", "F-35I אדיר", "F-15I רעם", "F-15C בז"]
	if not he:
		names = ["F-16I Sufa", "F-16D Barak", "F-35I Adir", "F-15I Ra'am", "F-15C Baz"]
	var rows: Array = fe.find_child("Jets", true, false).get_children().filter(func(c): return c is Button)
	check(rows.size() == 5, "%s: five jets in the list" % lang)
	for i in rows.size():
		check(_has(rows[i], names[i]), "%s: row %d is %s" % [lang, i, names[i]])
		check(not rows[i].disabled and rows[i].focus_mode == Control.FOCUS_ALL, "%s: %s flyable" % [lang, names[i]])
	check(rows[0].button_pressed and not rows[1].button_pressed, "%s: the Sufa picked" % lang)
	var card: Control = fe.find_child("JetCard", true, false)
	check(_has(card, names[0]), "%s: the card names the Sufa" % lang)
	# The same three facts of this jet for every jet: squadron, base, tail number; no type facts.
	var fact_labels := ["טייסת", "בסיס", "מספר זנב"] if he else ["Squadron", "Base", "Tail number"]
	check(_facts(card) == fact_labels, "%s: the facts %s" % [lang, _facts(card)])
	check(_has(card, "201 האחת" if he else "201 The One") and _has(card, "רמון" if he else "Ramon"), lang + ": Sufa's")
	check(_has(card, "846"), "%s: the Sufa's tail number as painted" % lang)
	for t in ["23,582", "511", "104", "Gun rounds", "Radar range", "Maximum weight"]:
		check(not _has_part(card, t), "%s: no %s on the card" % [lang, t])
	if he:
		await _code_first(fe, "the Hangar")
	# The course's progress is in the Pilot screen's logbook only (Approvals A135).
	check(not _has_part(card, "מתוך" if he else " passed"), "%s: no training progress on the card" % lang)
	check(fe.find_child("LastFlight", true, false) == null, "%s: no last-flight line on the card" % lang)
	check(fe.find_child("Campaign", true, false) == null, lang + ": no campaign button (the Missions screen has it)")
	var gear: Button = fe.find_child("Settings", true, false)
	check(gear != null and gear.text == ("הגדרות" if he else "Settings"), "%s: the Settings in the top bar" % lang)
	check(
		gear.icon != null and gear.icon.get_width() == 88 and gear.get_theme_constant("icon_max_width") == 22,
		"%s: the Settings' gear, drawn at 4 × and shown at 22 px" % lang
	)
	check(_has(fe, "קרדיטים ורישיונות" if he else "Attributions"), "%s: Attributions at the foot" % lang)
	check(fe.find_child("PilotBlock", true, false) is Button, "%s: the pilot in the top bar" % lang)
	check(fe.find_child("pilot_log", true, false) == null, "%s: no Pilot log entry" % lang)
	var fly: Button = fe.find_child("Fly", true, false)
	check(fe.get_viewport().gui_get_focus_owner() == fly, "%s: Fly focused" % lang)
	await _focus_order(fe, lang)
	# Hebrew mirrors: the list at the right, the card at the left.
	var list_x: float = fe.find_child("Jets", true, false).get_global_rect().get_center().x
	check((list_x > card.get_global_rect().get_center().x) == he, "%s: the list at the inline start" % lang)
	# A click on the Barak picks it: the F-16 switch, its card, its model; so does one on the Baz (133 Squadron, 802).
	rows[4].pressed.emit()
	await frames(2)
	check(s.sim_jet == "f15c" and _has(fe.find_child("JetCard", true, false), "802"), "%s: the Baz picked" % lang)
	fe.find_child("barak", true, false).pressed.emit()
	await frames(2)
	check(s.sim_jet == "f16d" and s.f16_variant == "barak", "%s: the Barak picked (the F-16 switch)" % lang)
	card = fe.find_child("JetCard", true, false)
	check(_has(card, names[1]) and _has(card, "034"), "%s: the Barak's card" % lang)
	check(_facts(card) == fact_labels, "%s: the Barak's facts the same" % lang)
	if he:
		await _code_first(fe, "the Barak")
	check((fe.find_child("barak", true, false) as Button).button_pressed, "%s: its row lit" % lang)
	var tt: TextureRect = fe.find_child("Turntable", true, false)
	check(tt != null and not tt.failed, "%s: the Barak's model loaded" % lang)
	(fe.find_child("adir", true, false) as Button).pressed.emit()
	await frames(2)
	tt = fe.find_child("Turntable", true, false)
	check(s.sim_jet == "f35i" and tt != null and not tt.failed, "%s: the Adir picked, its model loaded" % lang)
	check(_facts(fe.find_child("JetCard", true, false)) == fact_labels, "%s: the Adir's facts the same" % lang)
	if he:
		await _code_first(fe, "the Adir")
	# Fly: the Missions screen; its Hangar crumb back.
	s.sim_jet = "f16i"
	fe.show_page("hangar")
	await frames(1)
	(fe.find_child("Fly", true, false) as Button).pressed.emit()
	await frames(2)
	check(fe.page == "missions" and fe.find_child("Section_training", true, false) != null, "%s: Fly: Missions" % lang)
	check(_has(fe, names[0]), "%s: the crumbs name the jet" % lang)
	if he:
		await _code_first(fe, "the missions")
	(fe.find_child("Crumb_hangar", true, false) as Button).pressed.emit()
	await frames(2)
	check(fe.page == "hangar", "%s: the Hangar crumb goes back" % lang)
	fe.show_page("missions")
	key(fe, KEY_ESCAPE)
	await frames(2)
	check(fe.page == "hangar", "%s: Esc on the Missions screen: the Hangar" % lang)
	# Quit asks first (the user, 2026-11-17: "we don't have a quit button").
	(fe.find_child("quit", true, false) as Button).pressed.emit()
	await frames(2)
	check(fe.find_child("ModalOk", true, false) != null, "%s: Quit asks before it quits" % lang)
	fe.close_modal()
	await frames(2)


## The focus order (F1): Tab from Fly through Attributions, Manuals, Quit, Settings, the pilot, the five jets
## and back to Fly; Down from Fly stays; Up from Fly to Settings, Down from there to the picked jet; toward the inline
## end from a jet: Fly; Down from the last jet: Attributions.
func _focus_order(fe: Control, lang: String) -> void:
	var order := [
		"credits",
		"manuals",
		"quit",
		"Settings",
		"PilotBlock",
		"sufa",
		"barak",
		"adir",
		"raam",
		"baz",
		"Turntable",
		"Fly"
	]
	var walked := []
	for n in order:
		walked.append(await _press(fe, KEY_TAB))
	check(walked == order, "%s: Tab order %s" % [lang, walked])
	var to_end := KEY_LEFT if lang == "he" else KEY_RIGHT
	var steps := [[KEY_DOWN, "Fly"], [KEY_UP, "Settings"], [KEY_DOWN, "sufa"], [to_end, "Fly"]]
	for st in steps:
		var at := await _press(fe, st[0])
		check(at == st[1], "%s: %s → %s (%s)" % [lang, OS.get_keycode_string(st[0]), st[1], at])
	(fe.find_child("baz", true, false) as Control).grab_focus()
	check(await _press(fe, KEY_DOWN) == "credits", "%s: Down from the last jet: Attributions" % lang)
	(fe.find_child("Fly", true, false) as Control).grab_focus()


## The jet's view (shared/aircraft/turntable.gd): still when left alone; a drag orbits it (yaw all round, pitch within
## its limits: the camera above, then below the jet), the wheel and + / − zoom within the limits, the arrows orbit with
## the focus (which stays on it), a double click goes back to the start view.
func orbit(fe: Control, tt: TextureRect) -> void:
	var tts: GDScript = tt.get_script()
	tt.reset_view()
	check(is_equal_approx(tts.yaw, tts.START) and tts.pitch == tts.PITCH_START and tts.zoom == 1.0, "the start view")
	await frames(20)
	check(is_equal_approx(tts.yaw, tts.START) and tts.pitch == tts.PITCH_START, "left alone, the jet does not turn")
	tt._gui_input(_drag(Vector2(100, 40)))
	check(
		(
			is_equal_approx(tts.yaw, tts.START + 100 * tts.DRAG)
			and is_equal_approx(tts.pitch, tts.PITCH_START + 40 * tts.DRAG)
		),
		"a drag turns the jet and raises the camera (%.1f, %.1f)" % [tts.yaw, tts.pitch]
	)
	tt._gui_input(_drag(Vector2(2000, 0)))
	check(tts.yaw > -360.0 and tts.yaw < 360.0, "the turn goes all the way round (%.1f)" % tts.yaw)
	tt._gui_input(_drag(Vector2(0, 5000)))
	check(tts.pitch == tts.PITCH_MAX and tt._cam.position.y > 0.0, "dragged far down: the camera at its top limit")
	tt._gui_input(_drag(Vector2(0, -5000)))
	check(
		tts.pitch == tts.PITCH_MIN and tt._cam.position.y < 0.0,
		"dragged far up: the camera under the jet, at its limit"
	)
	var far: float = tt._cam.position.length()
	for i in 30:
		var w := InputEventMouseButton.new()
		w.button_index = MOUSE_BUTTON_WHEEL_UP
		w.pressed = true
		tt._gui_input(w)
	check(tts.zoom == tts.ZOOM_MIN and tt._cam.position.length() < far, "the wheel zooms in, to its limit")
	tt.grab_focus()
	for i in 30:
		await _press(fe, KEY_MINUS)
	check(tts.zoom == tts.ZOOM_MAX, "− zooms out, to its limit")
	var y0: float = tts.yaw
	check(await _press(fe, KEY_LEFT) == "Turntable" and not is_equal_approx(tts.yaw, y0), "with the focus, Left orbits")
	var p0: float = tts.pitch
	check(await _press(fe, KEY_UP) == "Turntable" and tts.pitch > p0, "with the focus, Up raises the camera")
	var dbl := InputEventMouseButton.new()
	dbl.button_index = MOUSE_BUTTON_LEFT
	dbl.pressed = true
	dbl.double_click = true
	tt._gui_input(dbl)
	check(
		is_equal_approx(tts.yaw, tts.START) and tts.pitch == tts.PITCH_START and tts.zoom == 1.0,
		"a double click: the start view"
	)
	# The white border (the user, 15 Nov): a click takes the focus without its ring; the keyboard's focus shows the
	# theme's quiet one (never Godot's default white frame).
	check(tt.has_focus() and not tt.has_focus(true), "a click focuses the view without a ring")
	(fe.find_child("baz", true, false) as Control).grab_focus()
	check(await _press(fe, KEY_TAB) == "Turntable" and tt.has_focus(true), "Tab focuses the view with its ring")
	var ring: StyleBox = tt.get_theme_stylebox("focus", "Turntable")
	check(
		tt.has_theme_stylebox("focus", "Turntable") and ring is StyleBoxFlat and ring.border_color.a < 0.5,
		"the view's ring is the theme's faint one"
	)
	tt._gui_input(_drag(Vector2(50, 20)))
	await _press(fe, KEY_HOME)
	check(is_equal_approx(tts.yaw, tts.START) and tts.pitch == tts.PITCH_START, "Home: the start view")


## A mouse drag by `rel` with the left button held.
func _drag(rel: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.relative = rel
	return e


## Key `k` through the viewport, as a player presses it: the focus owner's name after it.
func _press(fe: Control, k: Key) -> String:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		fe.get_viewport().push_input(e, true)
	await frames(1)
	var f := fe.get_viewport().gui_get_focus_owner()
	return str(f.name) if f != null else ""


## A fresh install: an empty assets folder (IAF_ASSETS_DIR). The Hangar says what is missing and the command that
## builds it, Fly dim and out of the focus (the picked jet has it), the F-16's still picture with no model load tried
## (its converted descriptor is missing); the mission screen says the same, the Hangar crumb focused.
func no_data(fe: Control) -> void:
	var s := settings()
	var was := OS.get_environment("IAF_ASSETS_DIR")
	var empty := OS.get_temp_dir().path_join("iaf2026-no-data-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(empty)
	OS.set_environment("IAF_ASSETS_DIR", empty)
	for lang in ["en", "he"]:
		var he: bool = lang == "he"
		s.language = lang
		s.sim_jet = "f16i"
		fe.show_page("hangar")
		await frames(3)
		var note: Control = fe.find_child("NoMissions", true, false)
		check(
			(
				note != null
				and _has(note, ".\\modern-iaf-setup.ps1" if OS.get_name() == "Windows" else "./modern-iaf-setup")
				and _has_part(note, "אין משימות" if he else "No training")
			),
			"%s, no data: the Hangar says what is missing and the command" % lang
		)
		var fly: Button = fe.find_child("Fly", true, false)
		check(
			fly.disabled and fly.focus_mode == Control.FOCUS_NONE and fly.modulate.a < 0.6,
			"%s, no data: Fly dim and out of the focus" % lang
		)
		var fo := fe.get_viewport().gui_get_focus_owner()
		check(fo != null and fo.name == "sufa", "%s, no data: the picked jet focused (%s)" % [lang, fo])
		check(
			fe.find_child("Turntable", true, false) == null and fe.find_child("Still", true, false) != null,
			"%s, no data: the still picture, no model load" % lang
		)
		fe.show_page("mission")
		await frames(2)
		fo = fe.get_viewport().gui_get_focus_owner()
		check(
			fe.find_child("NoMissions", true, false) != null and fo != null and fo.name == "Back",
			"%s, no data: the mission screen says so, its Back focused" % lang
		)
	if was != "":
		OS.set_environment("IAF_ASSETS_DIR", was)
	else:
		OS.unset_environment("IAF_ASSETS_DIR")
	DirAccess.remove_absolute(empty)
	s.language = "en"
	s.sim_jet = "f16i"


## As the player sees it (Turntable.at_once off): on a first start the still picture stands while the shaders compile,
## then the jet takes its place; a page left meanwhile brings nothing in.
func _comes_in(fe: Control) -> void:
	var Turntable: GDScript = load(TURNTABLE)
	var warm: GDScript = load("res://shared/util/shader_warmup.gd")
	var was := [warm._over, warm._asked]
	warm._over = false
	warm._asked = true  # no finished warm-up on the disk
	Turntable.at_once = false
	fe.show_page("hangar")
	var left: Node = fe.find_child("Turntable", true, false)
	fe.show_page("hangar")
	var tt: Node = fe.find_child("Turntable", true, false)
	var still: Control = fe.find_child("Still", true, false)
	var why: Label = fe.find_child("Slow", true, false)
	await frames(2)
	check(not is_instance_valid(left) and not tt.shown and still.visible, "the shaders not made: the still picture")
	check(why != null and why.text.begins_with("A first start after an update"), "the line says why")
	check(still.get_rect() == tt.get_rect(), "the still picture in the turntable's place")
	warm._over = true
	for i in 600:
		if tt.shown:
			break
		await process_frame
	check(tt.shown and not still.visible, "the shaders made: the jet in its place")
	await frames(1)
	check(fe.find_child("Slow", true, false) == null, "the line gone with the jet in")
	check(tt._pivot.get_child_count() == 1 and tt._cam.cull_mask != 0, "one jet, in the camera's sight")
	Turntable.at_once = true
	warm._over = was[0]
	warm._asked = was[1]


## Every jet's still pictures (data/hangar/) are of its model and paint as they are now, and note its stations where the
## turntable has them from beneath, whatever hangs there.
func _stills(fe: Control) -> void:
	var s := settings()
	var shot: GDScript = load("res://tests/_hangar_shot.gd")
	var Turntable: GDScript = load(TURNTABLE)
	var Loadout: GDScript = load("res://menu/loadout_screen.gd")
	for j in fe.JETS:
		s.set_jet(j.airframe)
		var plane: String = shot.plane_of(j)
		var stores: Dictionary = fe.jet_stores(j, "")
		check(
			(
				s.load_json(Loadout.STILLS).get(j.unit, {}).get("made_from")
				== shot.made_from(Turntable.files_of(plane, stores))
			),
			"%s: its still pictures are of its paint now (else make them again: _hangar_shot.gd STILLS=1)" % j.unit
		)
		for view in ["", "_rtl", "_below", "_below_bare"]:
			var still: TextureRect = fe.jet_still(j.unit, view)
			check(still.texture != null, "%s%s: a still picture" % [j.unit, view])
			still.free()
		var tt: TextureRect = Turntable.new()
		tt.below = true
		tt.size = Vector2(760, 850)
		root.add_child(tt)
		for load_now in [stores, {}]:
			tt.show_jet(plane, load_now)
			var at: Dictionary = tt.points()
			var noted: Dictionary = Loadout.still_points(j.unit, tt.size)
			check(
				(
					not at.is_empty()
					and at.size() == noted.size()
					and at.keys().all(func(i): return at[i].distance_to(noted.get(i, Vector2.INF)) < 1.0)
				),
				"%s with %d stores: its stations where the still picture has them" % [j.unit, load_now.size()]
			)
		tt.queue_free()
	s.set_jet("f16i")


## The texts as read: without the isolates that keep Latin codes left to right in a Hebrew line.
func _texts(root: Node) -> Array:
	return (
		root
		. find_children("*", "", true, false)
		. filter(func(c): return c is Label or c is Button)
		. map(func(c): return c.text.replace("\u2066", "").replace("\u2069", "").replace("\u200f", ""))
	)


## The card's fact labels in order.
func _facts(card: Control) -> Array:
	return (
		card
		. find_child("Facts", true, false)
		. find_children("*", "Label", true, false)
		. filter(func(l): return l.theme_type_variation == "Small")
		. map(func(l): return l.text)
	)


## In Hebrew every label naming a jet ("F-16I סופה") reads its code first: the code at the label's right (the user,
## A31: it showed "סופה F-16I", the code read last). The list, the card, the faint name, the crumbs, the pilot line.
func _code_first(fe: Control, where: String) -> void:
	await frames(1)
	var n := 0
	for l: Label in fe.find_children("*", "Label", true, false):
		var t := l.text.replace("\u200f", "")
		for code in ["F-16I", "F-16D", "F-35I", "F-15I", "F-15C"]:
			var i := t.find(code + " ")
			if i < 0 or not l.is_visible_in_tree():
				continue
			var at := l.text.find(code)
			var heb := l.text.find(" ", at) + 1
			n += 1
			check(
				l.get_character_bounds(at).position.x > l.get_character_bounds(heb).position.x,
				'he, %s: "%s" reads its code first' % [where, t]
			)
	check(n >= 1, "he, %s: jet names found (%d)" % [where, n])


## Each jet's unit record's tail number is the number the game draws on the player's jet (its model's tail file,
## docs/aircraft-models.md §1.6; the user, A31), and its squadron (its base file's `squadrons`) the one whose art the
## jet wears (the user, 2026-11-13: "change the string"): the art the game draws by the number (the tail file's
## `squadrons`: the Barak's, the user, 19 Nov 2026), else the art on the model, as its sources record it.
func _tails_painted() -> void:
	var srcs := {
		"f16i": ["res://shared/extra/models/f16/SOURCES.md", "models/f16/f16i", "llrm", "%d Squadron's art"],
		"f16d": ["", "models/f16/f16d", "llrd", ""],
		"f35i": ["res://../docs/f35i.md", "planes/f35i/f35i", "llnv", "%d Sqn badge"],
	}
	for u in srcs:
		var tail := str(settings().load_json("res://data/db/units/%s.json" % u).get("tail", ""))
		var spec: Dictionary = settings().load_json("res://shared/extra/%s.tail.json" % srcs[u][1])
		var drawn := str(spec.get("number", ""))
		check(
			tail != "" and tail == drawn, "%s: tail %s is the number drawn on the player's jet (%s)" % [u, tail, drawn]
		)
		var sq: Array = settings().load_json("res://data/airbases/%s.json" % srcs[u][2]).get("squadrons", [])
		sq = sq.filter(func(q): return q.unit == u)
		var n := int(sq[0].number) if sq.size() == 1 else 0
		var art: Array = spec.get("squadrons", []).filter(func(q): return drawn in q.tails)
		var painted := (
			int(art[0].squadron) == n
			if art.size() == 1
			else FileAccess.get_file_as_string(srcs[u][0]).contains(srcs[u][3] % n)
		)
		check(n > 0 and painted, "%s: squadron %d is the one whose art the jet wears" % [u, n])


func _has(root: Node, t: String) -> bool:
	return t in _texts(root)


func _has_part(root: Node, t: String) -> bool:
	return _texts(root).any(func(x): return t in x)
