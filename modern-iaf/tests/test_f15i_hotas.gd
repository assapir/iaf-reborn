# The Ra'am's grips' switches and consoles' controls on its 3D cockpit (docs/f15i.md §4.1): from the cold jet of its
# check ride (f15i_ground_check), the speed brake key (B) held presses the throttle's speed brake switch (its node
# moved off its rest) and let go returns it; the antenna elevation key turns the thumbwheel; every console and wall
# control consoles.json names is a clickable control of the cockpit and has a status row.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_hotas.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-hotas-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("f15i_ground_check", true)
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var c3 = tv.cockpit_3d
	check(c3.meta.get("hotas", {}).size() == 16, "16 grip switches")
	var node: Node3D = c3.find_child("hotas_spdbrk", true, false)
	check(node != null and node.get_parent().name == "throttle_l", "the speed brake switch rides on the left throttle")
	if node == null:
		return
	var rest := node.transform
	_check_bosses_on_grips(c3)
	await _key(KEY_B, true)
	check(float(c3.switches.get("f15i/hotas/spdbrk", 0.0)) == 1.0, "B held: the switch pressed")
	check(not node.transform.is_equal_approx(rest), "B held: the switch moved")
	await _key(KEY_B, false)
	check(node.transform.is_equal_approx(rest), "B let go: the switch back at rest")
	var wheel: Node3D = c3.find_child("hotas_ant_elev", true, false)
	var w0 := wheel.transform
	await _key(KEY_UP, true, true)
	check(float(c3.switches.get("f15i/hotas/ant_elev", 0.0)) == 1.0, "Alt + Up: the thumbwheel turned up")
	check(not wheel.transform.is_equal_approx(w0), "Alt + Up: the wheel moved")
	await _key(KEY_UP, false, true)
	var names := []
	var cons: Dictionary = settings().load_json("res://../tools/f15i/panel/consoles.json")
	for side in ["left", "right"]:
		for k in cons[side].controls + cons[side].get("wall_controls", []):
			if str(k[3]) not in ["", "SYNC_METER", "lox_needle"] and not str(k[3]).begins_with("lamp_"):  # gauges, lamps
				names.append(str(k[3]))
	var clickable: Array = c3.clickable._controls.map(func(x): return String(x[0].name))
	var status: Dictionary = settings().load_json("res://shared/extra/models/cockpit3d/f15i_status.json").controls
	for n in names:
		check(n in clickable, "%s: clickable" % n)
		check(status.has(n), "%s: a status row" % n)
	tv.addon.result = {"pass": true}


## Each throttle hat's boss is part of its grip's mesh, so it slides with the grip (the left throttle's once stayed on
## the console and floated clear at idle).
func _check_bosses_on_grips(c3: Node) -> void:
	for n: String in ["hotas_mic", "hotas_spdbrk", "hotas_tdc", "hotas_laser"]:
		var cap: MeshInstance3D = c3.find_child(n, true, false)
		var grip: MeshInstance3D = cap.get_parent()
		var near := (cap.global_transform * cap.mesh.get_aabb()).grow(0.0015)
		var found := false
		for i in grip.mesh.get_surface_count():
			if grip.mesh.surface_get_material(i).resource_name != "knob":  # a boss's; the grip's own skin is near too
				continue
			for v: Vector3 in grip.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				found = found or near.has_point(grip.global_transform * v)
		check(found, "%s: its boss on the %s" % [n, grip.name])


## Key `k` pressed or let go (with Alt), then a few frames.
func _key(k: Key, down: bool, alt := false) -> void:
	if alt:
		var a := InputEventKey.new()
		a.keycode = KEY_ALT
		a.physical_keycode = KEY_ALT
		a.pressed = down
		Input.parse_input_event(a)
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.alt_pressed = alt
	e.pressed = down
	Input.parse_input_event(e)
	for i in 5:
		await process_frame
