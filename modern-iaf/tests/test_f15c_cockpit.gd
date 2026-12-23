# The F-15C Baz's 3D cockpit (docs/research/f15baz.md §3.3), headless: flown on the Ra'am, whose systems it shares
# (_f15c_cockpit_shot.gd borrow_raam). Every node of its control table and every control is in the model and in the
# status file, every control answers, the instruments turn, a click on its own displays' keys works the format or the
# page, and no jet a player can pick has this cockpit yet.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15c_cockpit.gd --log-file <temp>
extends "res://tests/test_mvp.gd"

const MODEL := "res://shared/extra/models/cockpit3d/f15c"
const Shot := preload("res://tests/_f15c_cockpit_shot.gd")


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15c-cockpit-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	check(not settings()._planes().has("f15c"), "the Baz is not a plane to pick yet")
	Shot.borrow_raam(settings())
	var tv := await _start("f15i_ground_check", true)
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var c3 = tv.cockpit_3d
	check(c3 != null and c3.find_child("ACC", true, false) != null, "the Baz's cockpit hangs in the jet")
	_nodes(c3)
	_controls(c3)
	tv._command([200, 0, 0])  # the start
	for k in 90:
		if tv.cockpit.power >= 2:
			break
		await fly(tv, 1.0)
	if String(tv.cockpit.ufc.state().f15_page) != "DATA 1":
		tv._command([250, 18, 0])
	await _displays(tv)
	await _clicks(tv)
	await _instruments(tv)
	tv.addon.result = {"pass": true}


func _nodes(c3: Node) -> void:
	var status: Dictionary = settings().load_json(MODEL + "_status.json").controls
	for n: String in settings().load_json(MODEL + "_controls.json"):
		check(c3.find_child(n, true, false) != null, "%s: a wired control in the model" % n)
	for n: String in c3.meta.controls:
		check(c3.find_child(n, true, false) != null and status.has(n), "%s: in the model, its state written" % n)


## Every control the F-15I has too keeps that jet's positions (its systems read them); every control of the Baz's own
## put to its far end and back: the switch keeps it.
func _controls(c3: Node) -> void:
	var raam: Dictionary = settings().load_json("res://shared/extra/models/cockpit3d/f15i.json").controls
	var same := 0
	for n: String in c3.meta.controls:
		if raam.has(n):
			var a: Dictionary = c3.meta.controls[n]
			same += 1
			for k in ["prop", "mode", "min", "max", "modelled"]:
				check(a.get(k) == raam[n].get(k), "%s: %s as the F-15I's (%s)" % [n, k, a.get(k)])
	check(same > 80, "%d controls shared with the F-15I" % same)
	for e in c3.clickable._controls:
		if not String(e[0].name).begins_with("BAZ_") or e[1].has("system") or not e[1].has("max"):
			continue
		var r: Dictionary = e[1]
		var was: float = c3.clickable.value(r)
		var to := float(r.max) if was != float(r.max) else float(r.min)
		c3.clickable.put(r, to)
		check(is_equal_approx(c3.clickable.value(r), to), "%s moves" % e[0].name)
		c3.clickable.put(r, was)


func _displays(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	var keys: Dictionary = c3._ufc[6]
	check(range(0, 10).all(func(k): return keys.has(k)) and keys.has(12), "the up-front display's keypad to click")
	check(Vector2(keys[1]).x < 0.0 and Vector2(keys[31]).x < 0.0, "its keypad left of its glass")
	var lower: Array = c3._screens.filter(func(e): return e[2].name == "MPCD")[0]
	check(lower[6].size() == 20, "the lower left display's twenty keys")
	check(absf(Vector2(lower[6][1]).x - 14.0) < 3.0, "its first key over the glass at its own place: %s" % lower[6][1])
	check(Vector2(lower[6][1]).y < 0.0 and Vector2(lower[6][6]).y > 132.0, "its top and bottom rows")
	var was: String = tv.cockpit.ufc15_lines()[0]
	tv._command([250, 12, 0])
	await frames(2)
	check(tv.cockpit.ufc15_lines()[0] != was, "MENU changes the up-front display's page")


## A click on each key of the up-front display the sim has no function for moves that key and works no other.
func _clicks(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	tv.views.snap = Vector2(0.0, deg_to_rad(-14.0))
	await fly(tv, 0.6)
	var page: Array = Array(tv.cockpit.ufc15_lines())
	var keys := 0
	for e in c3.clickable._controls:
		if not String(e[0].name).begins_with("BAZ_UFCD_") or e[1].get("mode", "") != "push":
			continue
		keys += 1
		var mi: MeshInstance3D = e[0]
		var pos: Vector2 = c3.camera.unproject_position(mi.global_transform * mi.get_aabb().get_center())
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = pos
		click.pressed = true
		c3.get_viewport().push_input(click, true)
		var moved: bool = c3.clickable.value(e[1]) > 0.5
		click = click.duplicate()
		click.pressed = false
		c3.get_viewport().push_input(click, true)
		check(moved, "%s: a click presses it" % mi.name)
	check(keys == 18, "%d keys of the display's own" % keys)
	await frames(2)
	check(Array(tv.cockpit.ufc15_lines()) == page, "none of them works the up-front controller")


func _instruments(tv: Node) -> void:
	var pos := Vector3(tv.rig.position.x, 3048.0, tv.rig.position.z)
	var at := {}
	for n in ["ALT", "ASI", "SBY_ALT", "SBY_ASI", "RPM_L", "RPM_R", "PRATIO"]:
		at[n] = tv.cockpit_3d.find_child(n, true, false).transform.basis
	tv.rig.position = pos
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(0, 0, -180.0), airborne_flags()
	)
	tv.gear_down = false
	tv.throttle = 0.7
	await fly(tv, 3.0)
	for n in at:
		check(not tv.cockpit_3d.find_child(n, true, false).transform.basis.is_equal_approx(at[n]), "%s turns" % n)
