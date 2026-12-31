# The jet can be armed in every lesson (modern-iaf/docs/front-end.md §10): a lesson starts with its own load, what is
# picked holds for that lesson only and never reaches the pilot's stored load, the flight hangs it; a click picks a
# callout and hangs a store.
extends "res://../tests/godot/base.gd"

var fe: Control


func run() -> void:
	await require_data()
	root.size = Vector2i(1920, 1080)
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	s.sim_jet = "f16i"
	load("res://menu/loadout_screen.gd").mirror = false
	change_scene_to_file("res://main.tscn")
	await frames(5)
	fe = current_scene
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f16i", '{"2": "aim-9m"}')
	var taxi: Dictionary = fe.mission_by_name("f16i_ground_taxi")
	var ccip: Dictionary = fe.mission_by_name("f16i_ground_attack_ccip")
	await _open(taxi)
	check(_held("2") == "" and _held("3") == "", "a ground lesson starts clean, whatever the pilot stored")
	await _click(_slot("2"))
	check(_live("Loadout").pick == "2", "a click picks the callout")
	await _click(_live("Itemaim-9m"))
	check(_held("2") == "aim-9m", "a click on a store hangs it")
	check(JSON.parse_string(_stored()) == {"2": "aim-9m"}, "the pilot's load kept")
	await _open(ccip)
	check(_held("3") == "mk-82", "a weapon lesson starts with its own bombs")
	await _click(_slot("3"), MOUSE_BUTTON_RIGHT)
	await _click(_slot("3"), MOUSE_BUTTON_RIGHT)
	await _click(_slot("3"), MOUSE_BUTTON_RIGHT)
	check(_held("3") == "", "and its bombs can be taken off")
	check(not _live("Fly").disabled, "Fly stays on")
	check(JSON.parse_string(_stored()) == {"2": "aim-9m"}, "the pilot's load still as it was")
	await _open(taxi)
	check(_held("2") == "aim-9m" and _held("3") == "", "the taxi lesson keeps its own pick only")
	var fly: GDScript = load("res://flight/fly.gd")
	check(JSON.parse_string(fly.picked_load(taxi, "f16i")).has("2"), "the flight takes the pick")
	await _open(ccip)
	_live("ArmReset").pressed.emit()
	await frames(6)
	check(_held("3") == "mk-82", "Reset brings the lesson's own load back")


func _open(m: Dictionary) -> void:
	fe.missions = [m]
	fe.mission_i = 0
	fe.show_page("mission")
	await frames(2)
	fe.show_page("arming")
	await frames(6)


func _stored() -> String:
	return IafPilotLog.loadout(settings().records_db(), settings().pilot(), "f16i")


func _slot(st: String) -> Control:
	return _live("Loadout").callouts[st]


func _held(st: String) -> String:
	return str(_slot(st).store[0]) if not _slot(st).store.is_empty() else ""


func _click(c: Control, b := MOUSE_BUTTON_LEFT) -> void:
	var at: Vector2 = c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e)
		await frames(1)
	await frames(4)


func _live(n: String) -> Node:
	for x in fe.find_children(n, "", true, false):
		if not x.is_queued_for_deletion():
			return x
	return null
