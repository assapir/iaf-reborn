# The pilot's checklist notebook in the flight (modern-iaf/docs/training.md §11), a child of sim_flight.gd:
# - the notebook (notebook.gd) with CHECKLIST (the jet's checklist card, card.gd, in every flight: its sections, the
#   items ticked, the current one marked, a fault in red; a start-up lesson's tower call above it), TAXI / T-O (the
#   base's take-off mission's steps), RADIO (the base's frequencies, the calls and the tower's answers), LANDING,
#   WEAPONS (with each step's key), EMERGENCY (data/notebook.json) and DATA (the mission's figures, its start time
#   the flight's: a Scramble's set or drawn time, and a Scramble's date);
# - stowed: a board on the pilot's right thigh in the 3D cockpit (the notebook drawn into a texture when it changes);
#   raised by the Checklist notebook key (H, keys.json record 118): a panel at the screen's lower right (in Hebrew
#   too: the thigh's side), never its centre; a start-up mission starts with it raised;
# - in a Training lesson that starts cold an outline round the current item's controls (and the gauge it watches): the
#   part's own shape seen from the eye (the hull of its mesh's points, the gauge's dial as the ellipse it shows),
#   through the camera every frame; a part out of the view gets a pointer at the screen's edge; the raised board
#   slides along its side off an outline it would cover;
# - a help line over the board in the pilot's first start-up mission only (Settings.notebook_help_seen).
extends Node

const RadioScript := preload("res://shared/audio/radio.gd")

const Notebook := preload("notebook.gd")
const Look := preload("../menu/look.gd")
const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const Diagram := preload("../menu/diagram.gd")
## A lesson diagram's height on the paper (px).
const DIAGRAM_H := 290
## The sim's key records of the Checklist notebook (modern-iaf/data/keys.json, command 203): raise / stow, the previous
## and the next page.
const KEY := 118
const KEY_PREV := 222
const KEY_NEXT := 223
const DATA := "res://data/notebook.json"
## The raised board's inset from the screen's inline-end and bottom edges (px at the 1080-high canvas).
const MARGIN := Vector2(26, 18)
## An outline: this far (px) outside the part's shape on the screen; the board keeps GAP px off it. (Until 2026-11-15 a
## circle round the part's box, 6 px out with a 14 px glow: the user found it too big to show the part.)
const RING_PAD := 3.0
## A gauge's dial outline: this many points round it.
const DIAL_POINTS := 32
const GAP := 18.0
## The least of the slid board left on the screen (px).
const MIN_SHOWN := 220.0
const RING := Color("6699ff")
const NAVY := Color(0, 0, 0.333, 0.85)
const JETS := {"f16i": "F-16I", "f16d": "F-16D", "f35i": "F-35I", "f15i": "F-15I", "f15c": "F-15C"}

var flight: Node  # sim_flight.gd
var board: Notebook
var raised := false
var data := {}
## The ringed control is covered by the pilot's body from the eye this frame (_marks): the body hidden (cockpit3d.gd
## body_cue).
var _covered := false


## What the current item still misses, one short line (the user, 17 Nov: the main power needs two clicks and the card
## did not say so): MAIN PWR at BATT, the RPM still under 20 %, a throttle not at OFF, the AVIONIC POWER switches still
## off, the INS's alignment and NAV, the F-35I's self test. "" when the item needs nothing more.
func hint() -> String:
	var f = flight.host.flight
	var it: Dictionary = flight.card.current()
	if f == null or it.is_empty():
		return ""
	var st: Dictionary = flight.host.flight_state()
	var facts := {
		"id": String(it.id),
		"plane": flight.plane,
		"main_power": f.start_position("main_power"),
		"starter": "starter" in flight.done,
		"rpm": float(st.get("rpm", 0.0)),
		"lightoff": float(st.get("lightoff_rpm", 0.2)),
		"throttle": float(flight.host.throttle),
		"throttle_off": flight.THROTTLE_OFF,
		"avionics_all": flight.AVIONIC_POWER.size(),
		"avionics": bool(st.get("avionics", true)),
		"ins_norm": flight.INS_NORM,
		"ins_nav": flight.INS_NAV,
	}
	if facts.id == "avionics":
		var off: Array = flight.AVIONIC_POWER.filter(func(n): return not f.start_on(n))
		facts.avionics_off = off.map(func(n): return String(n).to_upper().replace("_", " "))
	if facts.id == "ins":
		facts.ins_knob = f.ins_knob()
		facts.ins_status = f.ins_status()
	var h: Array = IafNotebook.hint(JSON.stringify(facts, "", true, true))
	var out := "" if String(h[0]) == "" else (s(h[0]) if h[1] == null else s(h[0]) % h[1])
	return out


## The outlines and pointers of this frame: [{rect: canvas Rect2 round the outlines or null (a pointer), polys: the
## outlines (canvas PackedVector2Array each), at: Vector2 (a pointer's place), text, dir: Vector2, parts: the parts'
## node names}].
var marks: Array = []
var _holder: Control  # the raised board's place on the flight's text layer
var _overlay: Control  # the outlines, the pointers, the help line
var _help: PanelContainer
var _vp: SubViewport
var _quad: MeshInstance3D
var _y := -1.0  # the raised board's top (canvas px), sliding
var _points := {}  # Mesh -> its distinct vertices (the mesh's frame), for its outline
var _missions := {}  # data/missions/*.json, by name
var _cur_block := 0  # the CHECKLIST page's block of the item to do now (or the lesson's tower call)
var _lesson = null  # the course lesson the flight flies (IafTraining.course's, its key added), {} for none; once
var _diagrams := {}  # a lesson diagram's paper drawing by id: its SubViewport
## IAF_AI_CHECK=1 (tests): the old GDScript pages (tests/godot/oracle_b.gd OldKneeboard) beside IafNotebook's.
var _oracle = load("res://../tests/godot/oracle_b.gd") if OS.get_environment("IAF_AI_CHECK") == "1" else null


func _init(f: Node) -> void:
	flight = f
	name = "Kneeboard"


func _ready() -> void:
	data = Settings.load_json(DATA)
	for f in DirAccess.get_files_at(Settings.readable("res://data/missions")):
		if f.ends_with(".json"):
			_missions[f.get_basename()] = Settings.load_json("res://data/missions/" + f)
	# A campaign day's mission is written beside the records (Settings.readable_mission).
	var day: String = Settings.readable_mission(Settings.CAMPAIGN_DAY)
	if FileAccess.file_exists(day):
		_missions[Settings.CAMPAIGN_DAY] = Settings.load_json(day)
	board = Notebook.new()
	_holder = Control.new()
	_holder.name = "Checklist"
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flight.ui.add_child(_holder)
	_overlay = Control.new()
	_overlay.name = "Marks"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_marks)
	flight.ui.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(Notebook.W), int(Notebook.H))
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	board.turned.connect(_changed)
	flight.ui.language_changed.connect(refresh)
	set_raised(is_startup())  # in the tree before its pages are measured
	refresh()
	if is_startup() and not Settings.notebook_help_seen:
		Settings.notebook_help_seen = true
		Settings.save()
		_help_line()


func he() -> bool:
	return Settings.language == "he"


func lang() -> String:
	return "he" if he() else "en"


## A start-up mission: the notebook opens raised at its START-UP page and replaces the old step card.
func is_startup() -> bool:
	return not flight.checklist.is_empty()


func toggle() -> void:
	set_raised(not raised)


func set_raised(on: bool) -> void:
	raised = on
	var parent: Node = _holder if on else _vp
	if board.get_parent() != parent:
		if board.get_parent() != null:
			board.get_parent().remove_child(board)
		parent.add_child(board)
		board.position = Vector2.ZERO
	_holder.visible = on
	_y = -1.0
	_changed()


## The pages again from the flight's state (a step taken, a fault, the language).
func refresh() -> void:
	var first := board.sections.is_empty()
	board.set_sections(_sections(), he())
	# A start-up opens on its CHECKLIST page (a lesson's LESSON tab before it), at the item to do now.
	if board.current_id() == "startup" or (first and is_startup()):
		board.open("startup", _cur_block)  # the page holding the item to do now (the lesson's tower call first)
	if _help != null:
		_help.queue_free()
		_help = null
		_help_line()


## The previous (`way` -1) or next (1) page of the raised notebook (its keys, records 222 / 223 on Page Up / Page Down).
func turn(way: int) -> void:
	if raised:
		board.turn(way)


func _changed() -> void:
	if not raised:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# --- the pages --------------------------------------------------------------------------------------------------------


func s(key: String) -> String:
	return flight.ui.s(key)


func _jet() -> String:
	return JETS.get(flight.plane, flight.plane.to_upper())


func _family() -> String:
	return flight.plane if data.get("pages", {}).has(flight.plane) else "f16"


func _readable() -> Dictionary:
	return _missions.get(flight.mission_name, _missions.get(_mission_file(), {}))


## The flight's readable mission file's name (sim_flight's mission_name is set for training missions only).
func _mission_file() -> String:
	var files: Array = flight.MissionRuntime.mission_files(flight.host.mission_id)
	return String(files[0].name) if not files.is_empty() else ""


func _base() -> String:
	return String(_readable().get("start", {}).get("base", ""))


## The training mission of `kind` for the flight's base (else its jet), the first by menu id (Ramon's Take-off lesson,
## not its four-ship): its readable data, {} when none.
func _mission_of(kind: String) -> Dictionary:
	var mine := _readable()
	if String(mine.get("training", {}).get("kind", "")) == kind:
		return mine
	var by_jet := {}
	var list := _missions.values()
	list.sort_custom(func(a, b): return int(a.get("menu_id", 0)) < int(b.get("menu_id", 0)))
	for m in list:
		if String(m.get("training", {}).get("kind", "")) != kind:
			continue
		if String(m.get("start", {}).get("base", "")) == _base():
			return m
		if String(m.get("start", {}).get("unit", "")) == flight.plane:
			by_jet = m
	return by_jet


## The jet's checklist card's items in order (card.gd), the same in every flight.
func checklist() -> Array:
	return flight.card.flat


## A start-up lesson's tower call before its checklist (the rules' `steps`, training.md §3.3): first on the START-UP
## page; [] in any other flight.
func calls() -> Array:
	return flight.rules.get("steps", []) if is_startup() else []


## The start-up call still to make: the tower has not cleared the start (its answer ACFT_CLEAR_TO_START).
func call_pending() -> bool:
	return not calls().is_empty() and not "ACFT_CLEAR_TO_START" in flight.answers


## The card's item to do now (its index in checklist(); the list's size when none is open).
func _current() -> int:
	var it: Dictionary = flight.card.current()
	return checklist().find(it) if not it.is_empty() else checklist().size()


## The course lesson the flight flies (its readable mission's `lesson`): IafTraining.course's lesson of the flight's jet
## with its number ("1.2"); {} outside the course.
func lesson() -> Dictionary:
	if _lesson != null:
		return _lesson
	_lesson = {}
	var id := str(_readable().get("id", ""))
	var course = JSON.parse_string(IafTraining.course(flight.plane)) if _readable().has("lesson") else null
	if course is Dictionary:
		for i in course.phases.size():
			for k in course.phases[i].lessons.size():
				var le: Dictionary = course.phases[i].lessons[k]
				if str(le.get("mission", "")) == id:
					le.n = "%d.%d" % [i + 1, k + 1]
					_lesson = le
	return _lesson


## Diagram `id` (`def`, the lesson's) drawn in the notebook's ink at the paper's width (diagram.gd), in the screen's
## language: its texture.
func _diagram(id: String, def: Dictionary) -> Texture2D:
	var vp: SubViewport = _diagrams.get(id)
	if vp == null:
		vp = SubViewport.new()
		vp.transparent_bg = true
		add_child(vp)
		var d := Diagram.new()
		d.paper = true
		vp.add_child(d)
		_diagrams[id] = vp
	if board._fonts.is_empty() or board.rtl != he():  # the paper's fonts before set_sections lays the pages out
		board.rtl = he()
		board._set_fonts()
	var w := int(board.paper_rect().size.x - 2 * Notebook.PAD)
	vp.size = Vector2i(w, DIAGRAM_H)
	var dia: Control = vp.get_child(0)
	dia.size = Vector2(vp.size)
	dia.font = board._fonts.get("normal")
	dia.bold = board._fonts.get("bold")
	dia.runway = flight.runway_in_use()
	dia.right = _pattern_words()[2] == "R"
	dia.use(def, lang(), s)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return vp.get_texture()


## The notebook's sections (IafNotebook.sections, notebook.rs: LESSON, CHECKLIST, TAXI / T-O, RADIO, LANDING,
## WEAPONS, AIR REFUEL, EMERGENCY, DATA) from the flight's facts (_ctx); a lesson diagram's block drawn here.
func _sections() -> Array:
	var r: Dictionary = IafNotebook.sections(JSON.stringify(_ctx(), "", true, true))
	var secs: Array = r.sections
	_cur_block = int(r.cur_block)
	var le := lesson()
	for sec: Dictionary in secs:
		for k in sec.blocks.size():
			if sec.blocks[k] is Dictionary:
				var id := String(sec.blocks[k].diagram)
				sec.blocks[k] = _diagram(id, le.diagrams[id])
	if _oracle != null:
		var old = _oracle.OldKneeboard.new(self)
		var o: Array = old._sections()
		_oracle.count("notebook", o == secs and old._cur_block == _cur_block, "sections")
	return secs


## hint(), checked against the old GDScript's with IAF_AI_CHECK=1 (at each page refresh, not each frame).
func _checked_hint() -> String:
	var h := hint()
	if _oracle != null:
		_oracle.count("notebook", h == _oracle.OldKneeboard.new(self).hint(), "hint")
	return h


## The facts the notebook's pages are made of: the screen's strings and language, the lesson (its items' standards
## as the front end words them, Look.standard), the card and the start-up call, the take-off mission, the runway,
## the base, the radio, the pages of data/notebook.json (each weapons step's key as bound), the refuelling card with
## a tanker on the flight, the mission's figures, the start time and a Scramble's date.
func _ctx() -> Dictionary:
	var le := lesson().duplicate(true)
	for it in le.get("items", []):
		it.standard_text = Look.standard(it.standard, s)
	var runway: String = flight.runway_in_use()
	var to := _mission_of("takeoff")
	if runway == "":
		runway = String(to.get("runway", ""))
	var pages: Dictionary = data.get("pages", {}).get(_family(), {}).duplicate(true)
	for part in pages.get("weapons", []):
		for st in part.steps:
			if st.has("key"):
				st.key_name = flight.host.keys.record_key_name(int(st.key), Settings.key_bindings)
	var rc: Node = flight.refuel_card
	var refuel := {}
	if flight.host.tanker != null and not rc.sections.is_empty():
		refuel = {"sections": rc.sections, "done": rc.done.keys(), "current": rc._card.current()}
	var it: Dictionary = flight.card.current()
	var fault := ""
	if flight._fault_shown != "" and flight.trainer != null:
		fault = String(flight.trainer.text(flight._fault_shown, lang()))
	var date := ""
	if TimeOfDay.year > 0:  # a Scramble's date (set or drawn): "25 November 2026"
		var md: Vector2i = IafFreeCombat.month_day(TimeOfDay.year, TimeOfDay.day)
		date = s("fc_date_fmt") % [md.y, s("month_%d" % md.x)] + " %d" % TimeOfDay.year
	var m := _readable()
	return {
		"he": he(),
		"s": flight.ui.strings,
		"jet": _jet(),
		"lesson": le,
		"runway_in_use": flight.runway_in_use(),
		"pattern": _pattern_words() if not le.is_empty() else [],
		"calls": calls(),
		"call_pending": call_pending(),
		"current": _current(),
		"card": {"sections": flight.card.sections, "flat": checklist(), "done": flight.card.done.keys()},
		"fault": fault if not it.is_empty() else "",
		"hint": _checked_hint(),
		"takeoff": to,
		"runway": runway,
		"rwy": _runway(runway),
		"base_name": _base_name(),
		"callsign":
		RadioScript.kidon(
			flight.host.radio.formation_name(flight.host.radio._player_ent()) if flight.host.radio else "Alpha"
		),
		"freqs": data.get("radio", {}).get(_base(), []),
		"radio_calls": data.get("calls", []),
		"items": flight.ITEMS,
		"pages": pages,
		"refuel": refuel,
		"mission": m,
		"start_time": _start_time(String(m.get("time", ""))),
		"date": date,
	}


## The flight's start time, HH:MM: the runtime's (misc 0x460: a Scramble's set or drawn time), else the file's `time`.
func _start_time(fallback: String) -> String:
	var rt = flight.host.get("runtime")
	if rt == null or not rt.misc.has("0x460"):
		return fallback
	var m := int(float(rt.misc["0x460"]) / 60.0)
	return "%02d:%02d" % [m / 60 % 24, m % 60]


func _sec(id: String, tab_key: String, title: String, blocks: Array) -> Dictionary:
	return {"id": id, "tab": s(tab_key), "title": title, "blocks": blocks}


func _base_name() -> String:
	var n: Array = flight.BASE_NAMES.values().filter(func(b): return b[0] == _base())
	return String(n[0][1 if he() else 0]) if not n.is_empty() else _base()


## The runway end `designator` of the flight's base (IafNotebook.runway): {text: "25R · 246° · 2,700 m · 2,080 ft",
## icao}; {} without. The heading is the one the HUD and the compass read on the runway (IafBriefing.runway_heading,
## the briefing's: true, from the runway's surveyed ends).
func _runway(designator: String) -> Dictionary:
	var dir := Settings.disk_path("res://data/airbases")
	var grid := IafBriefing.runway_heading(dir, _base(), designator) if _base() != "" else -1.0
	return IafNotebook.runway(dir, _base(), designator, grid, he())


## The runway in use's traffic circuit words in the screen's language: [{turn}, {circuit}, "R" / "L"]
## (IafBriefing.pattern_words, the briefing's).
func _pattern_words() -> PackedStringArray:
	return IafBriefing.pattern_words(Settings.disk_path("res://data/airbases"), _base(), flight.runway_in_use(), he())


# --- the help line ----------------------------------------------------------------------------------------------------


func _help_line() -> void:
	_help = PanelContainer.new()
	_help.name = "Help"
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_theme_stylebox_override("panel", Look.box(Color(Look.BG, 0.88), Look.LINE, 1, 6, Vector2(8, 4)))
	var l := Label.new()
	var key_name := func(rec: int) -> String: return flight.host.keys.record_key_name(rec, Settings.key_bindings)
	l.text = s("nb_help") % [key_name.call(KEY), key_name.call(KEY_PREV), key_name.call(KEY_NEXT)]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Look.MUTED)
	l.text_direction = Control.TEXT_DIRECTION_RTL if he() else Control.TEXT_DIRECTION_LTR
	_help.add_child(l)
	_holder.add_child(_help)
	_help.custom_minimum_size.x = Notebook.W
	_help.position = Vector2(0, -36)


# --- every frame: the raised board's place, the 3D board, the outlines ------------------------------------------


func _process(delta: float) -> void:
	_stowed_board()
	_covered = false
	marks = _marks()
	var c3d = flight.host.get("cockpit_3d")
	if is_instance_valid(c3d):
		c3d.body_cue = _covered
	_overlay.queue_redraw()
	if not raised:
		return
	var view: Vector2 = flight.ui.size
	var x: float = view.x - Notebook.W - MARGIN.x  # the right side in both languages: the thigh's side (the mock-up)
	var home: float = view.y - Notebook.H - MARGIN.y
	var want := home
	var r := Rect2(x, home, Notebook.W, Notebook.H)
	for m in marks:
		if m.rect != null and r.grow(GAP).intersects(m.rect):
			# Below the outline when enough of the board stays on the screen there, else above it.
			want = (
				m.rect.end.y + GAP
				if view.y - (m.rect.end.y + GAP) >= MIN_SHOWN
				else m.rect.position.y - GAP - Notebook.H
			)
	_y = want if _y < 0.0 else lerpf(_y, want, minf(1.0, delta * 10.0))
	_holder.position = Vector2(x, _y)


## The 3D board on the right thigh: made once the 3D cockpit is up (its place in data/notebook.json "stowed"), shown
## while the notebook is stowed.
func _stowed_board() -> void:
	var c3d = flight.host.get("cockpit_3d")
	if not is_instance_valid(_quad) and is_instance_valid(c3d):
		var model: String = c3d.model_for(flight.host.player.type).get_file().get_basename()
		var at: Dictionary = data.get("stowed", {}).get(model, {})
		if at.is_empty():
			return
		var w := float(at.width_m)
		var q := QuadMesh.new()
		q.size = Vector2(w, w * Notebook.H / Notebook.W)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _vp.get_texture()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.62, 0.62, 0.62)  # in the cockpit's shade (inferred, matched by eye to the mock-up)
		_quad = MeshInstance3D.new()
		_quad.name = "Kneeboard"
		_quad.mesh = q
		_quad.material_override = mat
		_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Array = at.position
		var rot: Array = at.rotation_deg
		_quad.position = Vector3(p[0], p[1], p[2])
		_quad.rotation_degrees = Vector3(rot[0], rot[1], rot[2])
		_quad.scale = Vector3.ONE * float(at.get("scale", 1.0))  # half in a cockpit at half size about the eye
		c3d.add_child(_quad)
		# With the pilot's body drawn: on its kneeboard's plate (tools/f16d/pilot.py's node `kneeboard`, the card's place on
		# the thigh of the body shown, in real metres).
		var mark: Node3D = c3d.pilot_body.find_child("kneeboard", true, false) if c3d.pilot_body != null else null
		if mark != null:
			_quad.transform = c3d.global_transform.affine_inverse() * mark.global_transform
	if is_instance_valid(_quad):
		_quad.visible = not raised


## The outlines and pointers of this frame: the card's current item's controls (its "control" nodes; those its check
## wants at a value already there left out, and of the F-16's AVIONIC POWER switches those already on), in a Training
## lesson that starts cold.
func _marks() -> Array:
	var out := []
	var c3d = flight.host.get("cockpit_3d")
	var list := checklist()
	var i := _current()
	# Every Training lesson that starts cold rings the card's current item (until 17 Nov the start-up lesson alone: the
	# take-off lessons rang nothing, and the user could not find MAIN PWR under the glove).
	# A lesson that asks for no start-up call (1.1: no engine) rings from its start; a check ride rings nothing
	# (training.md §18.2.5).
	var lesson: bool = String(flight.rules.get("kind", "")) == "lesson"
	var asks_start: bool = not lesson or "startup" in flight.rules.get("calls", [])
	var waits: bool = (
		"startup" in flight.rules.get("clearances", []) and asks_start and not "ACFT_CLEAR_TO_START" in flight.answers
	)
	if flight.check_ride:
		return out
	if flight.rules.is_empty() or i >= list.size() or not is_instance_valid(c3d) or waits or not flight.card.phase_ok():
		return out  # no switch ringed before the tower's clearance
	if c3d.camera == null or not c3d.camera.current or c3d.clickable == null:
		return out
	var it: Dictionary = list[i]
	var id := String(it.id)
	var check: Dictionary = it.get("check", {})
	var parts := []
	for node in it.get("control", []):
		var e: Array = _part(c3d, String(node))
		if e.is_empty():
			continue
		var want = check.get("set", {}).get(node)
		if want != null and flight.card.at(node, want):
			continue
		if check.get("test", {}).has(node) and flight.card.seen(node, float(check.test[node])):
			continue
		var click: Array = e[1].get("click", [-1, 0, 0])
		if id == "avionics" and int(click[0]) == 219 and not _avionic_off(int(click[2])):
			continue  # the F-16's AVIONIC POWER switches: those still off
		parts.append(e)
	if not parts.is_empty():
		var h := hint()
		out.append(_mark(parts, h if h != "" else String(it[lang()]), c3d.camera))
		# The pilot's body hidden while it covers the ringed control in view from the eye (the user, 17 Nov: "I am unable to
		# click the main power on the second traininig": the left glove over the ELEC panel).
		_covered = (
			out[-1].rect != null
			and parts.any(func(e): return c3d.body_covers(e[0].global_transform * e[0].get_aabb().get_center()))
		)
	var g: Dictionary = data.get("gauges", {}).get(_family(), {}).get(id, {})
	var gauge := _gauge(c3d, String(g.get("prop", "")))
	var dial := _dial(c3d, gauge, float(g.radius_m)) if gauge != null else {}
	if g.has("pcd") and not c3d._pcd.is_empty():  # a readout on the panoramic display: its circle on the glass
		out.append(_mark([[c3d._pcd[2], _pcd_dial(c3d, g)]], String(g.label[lang()]), c3d.camera))
	elif g.has("emd") and not c3d._emd.is_empty():  # the F-15I's engine monitor: both engines' readouts on the glass
		var at: Array = g.emd
		var dials := at.map(func(xy): return [c3d._emd[0], _emd_ring(c3d, xy, float(g.radius))])
		out.append(_mark(dials, String(g.label[lang()]), c3d.camera))
	elif not dial.is_empty():
		out.append(_mark([[gauge, dial]], String(g.label[lang()]), c3d.camera))
	return out


## Control `node` of the 3D cockpit: [its mesh, its record], a mesh not clickable (the throttle's grip) with {}; [] when
## the model has no such part.
static func _part(c3d: Node, node: String) -> Array:
	for e in c3d.clickable._controls:
		if String(e[0].name) == node:
			return e
	var mi := c3d.find_child(node, true, false) as MeshInstance3D
	return [mi, {}] if mi != null else []


## True for the F-16's AVIONIC POWER switch `i` (sim_flight.gd SYSTEMS, command 219's p2) while it is off: the
## avionics step's targets, one fewer at each switch thrown (until 2026-11-15 the step showed none: its parts were
## sought by the step's key command, 213, which these switches never send; the user: "it never shows the avionics
## panel to turn it on").
func _avionic_off(i: int) -> bool:
	if i < 0 or i >= flight.SYSTEMS.size() or not flight.SYSTEMS[i] in flight.AVIONIC_POWER:
		return false
	return flight.host.flight == null or not flight.host.flight.start_on(flight.SYSTEMS[i])


## A gauge's dial for _mark: its needle `node`'s turning centre and axis (the model's animation, <model>.json) and the
## dial's radius (m); {} without an animation.
static func _dial(c3d: Node, node: Node3D, radius: float) -> Dictionary:
	for a in c3d._anims:
		if a[0] == node and radius > 0.0 and node.get_parent() is Node3D:
			var r: Dictionary = a[2][0]
			var parent: Transform3D = node.get_parent().global_transform
			var c: Vector3 = parent * (a[1].origin + Vector3(r.centre[0], r.centre[1], r.centre[2]))
			var axis: Vector3 = (parent.basis * Vector3(r.axis[0], r.axis[1], r.axis[2])).normalized()
			return {"ring": radius, "centre": c, "axis": axis}
	return {}


## The 3D cockpit's needle that reads property `prop` (its animation, <model>.json), null for none. By the property, as
## the model's node names change when it is rebuilt; by the needle's name where two dials read one
## property (the F-15C's).
static func _gauge(c3d: Node, prop: String) -> Node3D:
	for a in c3d._anims:
		if prop != "" and prop in [String(a[2][0].get("prop", "")), String(a[0].name)]:
			return a[0]
	return null


## A readout on the panoramic display for _mark, as a dial: gauge record `g`'s `pcd` [x, y] (panel px from the glass's
## corner, the strip's x as unswapped) and `radius_px`, on the glass's plane (cockpit3d.gd _pcd, its UV frame).
static func _pcd_dial(c3d: Node, g: Dictionary) -> Dictionary:
	var e: Array = c3d._pcd
	var screen: MeshInstance3D = e[2]
	var rect: Array = c3d.cockpit.layout.PCD.Rect
	var x: float = e[0].strip_x(float(g.pcd[0]))
	var r: float = e[0].strip_x(float(g.pcd[0]) + float(g.radius_px)) - x  # narrowed with the strip's group
	var at := Vector2(x / float(rect[2]), float(g.pcd[1]) / float(rect[3]))
	return _glass_dial(screen, e.slice(3, 6), at, r / float(rect[2]))


## A readout on the F-15I's engine monitor display for _mark: its centre `xy` and radius `r` as fractions of the
## glass's width and height (f15_emd.gd's frame; cockpit3d.gd _emd).
static func _emd_ring(c3d: Node, xy: Array, r: float) -> Dictionary:
	return _glass_dial(c3d._emd[0], c3d._emd.slice(1, 4), Vector2(float(xy[0]), float(xy[1])), r)


## A circle on a screen's glass for _mark, as a dial: at `at` (fractions of the glass's width and height) in its UV
## frame `frame` ([origin, u, v], cockpit3d.gd _uv_frame), of radius `r` (a fraction of the glass's width).
static func _glass_dial(screen: MeshInstance3D, frame: Array, at: Vector2, r: float) -> Dictionary:
	var t := screen.global_transform
	return {
		"ring": r * (t.basis * frame[1]).length(),
		"centre": t * (frame[0] + frame[1] * at.x + frame[2] * at.y),
		"axis": (t.basis * frame[1].cross(frame[2])).normalized(),
	}


## One mark round parts `parts` ([mesh, its record]): each part's outline on the screen (canvas px), or a pointer at the
## screen's edge toward them when out of the view.
func _mark(parts: Array, text: String, cam: Camera3D) -> Dictionary:
	var k: float = flight.ui.scale.x
	var vp_size := cam.get_viewport().get_visible_rect().size
	var to_canvas := func(p: Vector3) -> Vector2:
		return cam.unproject_position(p) / vp_size * flight.get_viewport().get_visible_rect().size / k
	var lo := Vector2(INF, INF)
	var hi := -lo
	var behind := false
	var centre := Vector3.ZERO
	var polys := []
	var names := parts.map(func(e): return String(e[0].name))
	for e in parts:
		var pts := PackedVector3Array()
		if e[1].has("centre"):  # a dial: the circle round its needle's centre, in the dial's plane
			var n: Vector3 = e[1].axis
			var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized() * float(e[1].ring)
			var v := n.cross(u)
			for j in DIAL_POINTS:
				var t := TAU * j / DIAL_POINTS
				pts.append(e[1].centre + u * cos(t) + v * sin(t))
		else:
			var mi: MeshInstance3D = e[0]
			if not _points.has(mi.mesh):
				var seen := {}
				for p in mi.mesh.get_faces():
					seen[p] = true
				_points[mi.mesh] = PackedVector3Array(seen.keys())
			for p in _points[mi.mesh]:
				pts.append(mi.global_transform * p)
		var flat := PackedVector2Array()
		var c := Vector3.ZERO
		for p in pts:
			c += p / pts.size()
			behind = behind or cam.is_position_behind(p)
			var sp: Vector2 = to_canvas.call(p)
			flat.append(sp)
			lo = lo.min(sp)
			hi = hi.max(sp)
		centre += c / parts.size()
		var hull := Geometry2D.convex_hull(flat)
		var grown := Geometry2D.offset_polygon(hull, RING_PAD, Geometry2D.JOIN_ROUND)
		var poly: PackedVector2Array = grown[0] if not grown.is_empty() else hull
		if poly.size() >= 3:  # a degenerate mesh draws no outline
			polys.append(poly)
	var view: Vector2 = flight.ui.size
	var mid := (lo + hi) / 2.0
	if not behind and Rect2(Vector2.ZERO, view).has_point(mid):
		var pad := Vector2(RING_PAD, RING_PAD)
		return {"rect": Rect2(lo - pad, hi - lo + pad * 2.0), "polys": polys, "text": text, "at": mid, "parts": names}
	# Out of the view: toward the part as the eye sees it (its bearing in the camera's frame, which holds behind the
	# eye too), held at the screen's edge.
	var local: Vector3 = cam.global_transform.affine_inverse() * centre
	var d := Vector2(local.x, -local.y)
	d = d.normalized() if d.length() > 0.0001 else Vector2.DOWN
	var half := view / 2.0 - Vector2(150, 40)
	var t := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
	return {"rect": null, "text": text, "at": view / 2.0 + d * t, "dir": d, "parts": names}


func _draw_marks() -> void:
	var font: Font = flight.ui.get_theme_default_font()
	var taken := []  # the pointers' chips drawn: a later one steps clear of them
	for m in marks:
		if m.rect != null:
			var r: Rect2 = m.rect
			var c := r.get_center()
			for poly: PackedVector2Array in m.polys:
				var loop := poly.duplicate()
				loop.append(poly[0])
				_overlay.draw_polyline(loop, Color(NAVY, 0.7), 4.5, true)  # a dark edge: the line shows on a pale part
				_overlay.draw_polyline(loop, RING, 2.0, true)
			if String(m.text) != "" and m.text != _step_text():
				_tag(font, Vector2(r.position.x - 10, c.y) if not he() else Vector2(r.end.x + 10, c.y), m.text, true)
		else:
			var d: Vector2 = m.dir
			var arrow: String = (
				"▼"
				if absf(d.y) >= absf(d.x) and d.y > 0
				else "▲" if absf(d.y) >= absf(d.x) else "▶" if d.x > 0 else "◀"
			)
			var at: Vector2 = m.at
			var step := Vector2(0, 32 if at.y < _overlay.size.y / 2.0 else -32)
			while taken.any(func(t): return absf(t.y - at.y) < 30.0 and absf(t.x - at.x) < 300.0):
				at += step
			taken.append(at)
			_tag(font, at, "%s %s" % [arrow, m.text], false)


func _step_text() -> String:
	var list := checklist()
	var i := _current()
	return String(list[i][lang()]) if i < list.size() else ""


## A label on the navy chip: beside a ring (`beside`: ending at `at`, inline-start of it), or centred at `at`.
func _tag(font: Font, at: Vector2, text: String, beside: bool) -> void:
	var px := 16
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16.0
	var h := 26.0
	var x := at.x - w / 2.0
	if beside:
		x = at.x - w if not he() else at.x
	var r := Rect2(x, at.y - h / 2.0, w, h)
	var box := StyleBoxFlat.new()
	box.bg_color = NAVY
	box.border_color = RING
	box.set_border_width_all(2 if not beside else 1)
	box.set_corner_radius_all(5)
	_overlay.draw_style_box(box, r)
	_overlay.draw_string(
		font, Vector2(r.position.x + 8, r.position.y + 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Look.TEXT
	)
