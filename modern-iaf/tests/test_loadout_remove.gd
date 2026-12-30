# The Loadout screen's ways to take a store off (modern-iaf/docs/front-end.md §10.1), by real mouse events: a callout
# dragged back onto STORES, dropped on the jet (anywhere off the stations), a right click and a Ctrl + click (the Mac's
# right click), a rack one store at a time, Esc keeping a dragged store; what follows the load: the take-off weight,
# the stored loadout, Reset and the Mission row, the pod line with Fly and Save.
extends "res://../tests/godot/base.gd"

var fe: Control
var db := ""
var unit := ""


func run() -> void:
	await require_data()
	root.size = Vector2i(1920, 1080)  # the front end's canvas 1:1, so the events' positions are the controls'
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	s.sim_jet = "f16i"
	load("res://menu/loadout_screen.gd").mirror = false
	db = s.records_db()
	unit = ProjectSettings.globalize_path("res://data/db/units/f16i.json")
	change_scene_to_file("res://main.tscn")
	await frames(5)
	fe = current_scene
	await _open("")
	check(_held("2") == "aim-9m" and _held("3") == "aim-9m", "the take-off's own load: AIM-9M on 2 and 3")
	await _jet_later()
	var kg0 := _kg()
	# Back onto STORES (the documented way).
	await _drag(_slot("2"), _live("Inventory").get_global_rect().get_center())
	check(_held("2") == "", "dragged back onto STORES: 2 empty")
	check(_kg() < kg0, "the take-off weight down (%s < %s)" % [_kg(), kg0])
	check(_live("TakeoffWeight").get_child(0).text == fe.kg_text(_kg()), "the weight's figure shown")
	check(not _stored().has("2") and _stored().has("3"), "the pilot's loadout stored without 2")
	check(not _live("ArmReset").disabled, "Reset on")
	check(not _live("LoadoutMission").button_pressed, "the Mission row off")
	# Dropped on the jet, off every station.
	await _drag(_slot("3"), _live("Stage").get_global_rect().get_center())
	check(_held("3") == "", "dropped on the jet: 3 empty")
	# Esc during a drag keeps the store.
	await _drag(_slot("7"), _live("Stage").get_global_rect().get_center(), true)
	check(_live("Loadout") != null, "Esc during the drag: the screen stays")
	check(_held("7") == "aim-9m", "Esc during the drag: 7 keeps its AIM-9M")
	# A right click and a Ctrl + click.
	await _click(_slot("1"), MOUSE_BUTTON_RIGHT, false)
	check(_held("1") == "", "a right click: 1 empty")
	await _click(_slot("9"), MOUSE_BUTTON_LEFT, true)
	check(_held("9") == "", "a Ctrl + click: 9 empty")
	check(_held("8") == "aim-9m", "a station not clicked keeps its store")
	# A rack, one store per right click: 3, 2, 1, empty.
	await _open(IafBriefing.put(unit, "", 4, "mk-82", false))
	check(_count("4") == 3, "three Mk 82 on 4 (%d)" % _count("4"))
	for n in [2, 1, 0]:
		await _click(_slot("4"), MOUSE_BUTTON_RIGHT, false)
		check(_count("4") == n, "a right click on the rack: %d left (%d)" % [n, _count("4")])
	# The pod rule: the pod taken off, the line and Fly / Save off; the bomb taken off, all clear.
	await _open(IafBriefing.put(unit, IafBriefing.put(unit, "", 5, "litening", false), 3, "gbu-12", false))
	check(_live("NeedLine") == null and not _live("Fly").disabled, "GBU-12 with the pod: no line, Fly on")
	await _click(_slot("5"), MOUSE_BUTTON_RIGHT, false)
	check(_held("5") == "" and _live("NeedLine") != null, "the pod off: the line says what is missing")
	check(_live("Fly").disabled and _live("SaveLoadout").disabled, "the pod off: Fly and Save off")
	await _drag(_slot("3"), _live("Stage").get_global_rect().get_center())
	check(_held("3") == "" and _live("NeedLine") == null, "the bomb off too: no line")
	check(not _live("Fly").disabled and not _live("SaveLoadout").disabled, "the bomb off too: Fly and Save on")
	IafPilotLog.set_loadout(db, settings().pilot(), "f16i", "")


## The Sufa's take-off on the Loadout screen with loadout `lo` ("" the mission's).
func _open(lo: String) -> void:
	IafPilotLog.set_loadout(db, settings().pilot(), "f16i", lo)
	fe.mission_i = fe.missions.map(func(x): return str(x.get("id", "")).ends_with("_takeoff")).find(true)
	fe.show_page("mission")
	await frames(2)
	fe.show_page("arming")
	await frames(6)


## The jet coming in after the page (Turntable.at_once off, a first start): its still picture and the callouts stand
## from the start where they do when it is there at once.
func _jet_later() -> void:
	var places := _places()
	var Turntable: GDScript = load("res://shared/aircraft/turntable.gd")
	var warm: GDScript = load("res://shared/util/shader_warmup.gd")
	var was := [warm._over, warm._asked]
	warm._over = false
	warm._asked = true  # no finished warm-up on the disk
	Turntable.at_once = false
	await _open("")
	check(not _live("Jet").shown and _held("2") == "aim-9m", "the shaders not made: the callouts there")
	check(_live("Still").texture != null and _places() == places, "the still picture, every callout in its place")
	check(_live("Loadout").points().size() == _live("Loadout").callouts.size(), "a line to every station")
	warm._over = true
	var t0 := Time.get_ticks_msec()
	while not _live("Jet").shown and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await frames(1)
	check(_live("Jet").shown and _places() == places, "the jet in: nothing moved")
	check(_live("Still") == null, "the still picture gone")
	Turntable.at_once = true
	warm._over = was[0]
	warm._asked = was[1]


func _places() -> Dictionary:
	var out := {}
	for st in _live("Loadout").callouts:
		out[st] = _slot(st).position.round()
	return out


func _slot(st: String) -> Control:
	return _live("Loadout").callouts[st]


func _held(st: String) -> String:
	return str(_slot(st).store[0]) if not _slot(st).store.is_empty() else ""


func _count(st: String) -> int:
	return int(_slot(st).store[2]) if not _slot(st).store.is_empty() else 0


func _kg() -> float:
	return float(_live("Loadout").a.get("takeoff_kg", 0.0))


func _stored() -> Dictionary:
	var lo = JSON.parse_string(IafPilotLog.loadout(db, settings().pilot(), "f16i"))
	return lo if lo is Dictionary else {}


## A press on `c`, the pointer moved to `to` with the button held, the release there (Esc before it with `cancel`).
func _drag(c: Control, to: Vector2, cancel := false) -> void:
	var at: Vector2 = c.get_global_rect().get_center()
	root.push_input(_button(MOUSE_BUTTON_LEFT, true, at, false))
	await frames(1)
	for i in 21:
		var mv := InputEventMouseMotion.new()
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		mv.position = at.lerp(to, i / 20.0)
		mv.global_position = mv.position
		mv.relative = (to - at) / 20.0
		root.push_input(mv)
		await frames(1)
	if cancel:
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		k.physical_keycode = KEY_ESCAPE
		k.pressed = true
		root.push_input(k)
		await frames(1)
	root.push_input(_button(MOUSE_BUTTON_LEFT, false, to, false))
	await frames(4)


func _click(c: Control, b: MouseButton, ctrl: bool) -> void:
	var at: Vector2 = c.get_global_rect().get_center()
	root.push_input(_button(b, true, at, ctrl))
	root.push_input(_button(b, false, at, ctrl))
	await frames(4)


func _button(b: MouseButton, down: bool, at: Vector2, ctrl: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.button_mask = (MOUSE_BUTTON_MASK_LEFT if b == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
	e.ctrl_pressed = ctrl
	e.position = at
	e.global_position = at
	return e


## The node named `n` on the page shown (not one of a page being freed).
func _live(n: String) -> Node:
	for x in fe.find_children(n, "", true, false):
		if not x.is_queued_for_deletion():
			return x
	return null
