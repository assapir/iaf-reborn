# The F-15C Baz's 3D cockpit (docs/research/f15baz.md §3.3, §11), headless, in the Baz itself. Every
# node of its control table and every control is in the model and in the status file, every control answers, the
# instruments turn, a click on its own displays' keys works the format or the page.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15c_cockpit.gd --log-file <temp>
extends "res://tests/test_mvp.gd"

const MODEL := "res://shared/extra/models/cockpit3d/f15c"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15c-cockpit-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start_baz("f15i_ground_check")
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var c3 = tv.cockpit_3d
	check(c3 != null and c3.find_child("ACC", true, false) != null, "the Baz's cockpit hangs in the jet")
	check(c3.pilot_body == null, "no pilot's body in the Baz")
	_nodes(c3)
	_controls(c3)
	tv._command([200, 0, 0])  # the start
	for k in 90:
		if tv.cockpit.power >= 2:
			break
		await fly(tv, 1.0)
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


func _start_baz(name: String) -> Node:
	var s := settings()
	var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(name + ".json"))
	Baz.rebadge(m)
	fly_gd.set_jet(m)
	s.arm_loadouts = {}
	s.mission_files_override = [{"name": name, "data": m}]
	Engine.time_scale = 1.0
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	tv.addon.out_dir = out
	Engine.time_scale = TIME_SCALE
	return tv


func _displays(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	var c = tv.cockpit
	var shown := func(u: int) -> String: return String(c.mpd.state(u).shown)
	check(not c.f15e() and [shown.call(0), shown.call(1)] == ["VSD", "RWR"], "the scopes' own formats")
	var scope: Array = c3._screens.filter(func(e): return e[2].name == "MPD_L")[0]
	check(
		scope[1].size.x > scope[1].size.y and scope[6].is_empty(),
		"the radar scope wider than high, no buttons: %s" % [scope]
	)
	var keys: Dictionary = c3._ufc[6]
	check(range(0, 10).all(func(k): return keys.has(k)) and keys.has(12), "the up-front display's keypad to click")
	check(Vector2(keys[1]).x < 0.0 and Vector2(keys[31]).x < 0.0, "its keypad left of its glass")
	var lower: Array = c3._screens.filter(func(e): return e[2].name == "MPCD")[0]
	check(lower[6].size() == 20, "the lower left display's twenty keys")
	check(absf(Vector2(lower[6][1]).x - 14.0) < 3.0, "its first key over the glass at its own place: %s" % lower[6][1])
	check(Vector2(lower[6][1]).y < 0.0 and Vector2(lower[6][6]).y > 132.0, "its top and bottom rows")
	for f in ["ADI", "ARMT", "HSI", "TSD", "BIT", "DTM"]:
		c.mpd.show(2, f)
		await frames(3)
		check(shown.call(2) == f and c.mfds[2].f15._fmt(f) != null, "%s on the colour display" % f)
	for f in ["TF", "TGT_IR", "ENG", "TEWS", "OWS"]:
		c.mpd.show(2, f)
		check(shown.call(2) != f, "no %s" % f)
	tv._command([250, 12, 0])
	check(bool(c.ufcd_page().tabs[2][1]), "MENU changes the up-front display's page: MENU 1")
	tv._command([250, 62, 0])
	check(bool(c.ufcd_page().tabs[1][1]), "COM: UHF 1's page")
	for k in range(65, 70) + [61, 62, 18, 12, 12]:
		tv._command([250, k, 0])
		await frames(1)
		var p: Dictionary = c.ufcd_page()
		var all := " ".join((p.left + p.right).map(func(x): return String(x[0])))
		check(["A/P", "JVC", "TF ", "WSO", "REAR"].all(func(t): return not t in all), "key %d's page: %s" % [k, all])
	tv._command([250, 18, 0])
	await frames(3)


## A click on each of the up-front display's own keys presses it; the ones with a page or an option work.
func _clicks(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	tv.views.snap = Vector2(0.0, deg_to_rad(-14.0))
	await fly(tv, 0.6)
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
		var before := str(tv.cockpit.ufcd_page())
		c3.get_viewport().push_input(click, true)
		var moved: bool = c3.clickable.value(e[1]) > 0.5
		if mi.name == "BAZ_UFCD_COM":
			check(str(tv.cockpit.ufcd_page()) != before, "COM: another page")
		click = click.duplicate()
		click.pressed = false
		c3.get_viewport().push_input(click, true)
		check(moved, "%s: a click presses it" % mi.name)
	check(keys == 18, "%d keys of the display's own" % keys)
	await _panels(tv)


## Every wired control of the Baz's own put to each end: the system behind it takes it and shows it back.
func _panels(tv: Node) -> void:
	var c3 = tv.cockpit_3d
	var cl = c3.clickable
	var n := 0
	for e in cl._controls:
		var r: Dictionary = e[1]
		var sys := String(r.get("system", ""))
		if not sys.begins_with("f15c_") or r.get("mode", "") == "push" or sys in ["f15c_dsply"]:
			continue
		if sys.begins_with("f15c_rdr_") or sys == "f15c_uhf_f1":  # the radar's are in test_f15c_avionics.gd
			continue
		n += 1
		for to in [0.5 if sys.begins_with("f15c_hsi_") else float(r.max), float(r.min)]:  # (360° is 0°)
			cl.put(r, to)
			await frames(2)
			check(absf(cl.value(r) - to) < 0.03, "%s at %s (%s)" % [e[0].name, to, cl.value(r)])
	check(n > 20, "%d controls work their systems" % n)
	cl.put(_row(cl, "BAZ_STEER_MODE"), 0.0)


func _row(cl: Object, node: String) -> Dictionary:
	return cl._controls.filter(func(e): return e[0].name == node)[0][1]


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
	# The left engine off, the right in full afterburner: each dial, burner and flame its own engine's.
	tv.throttle = 1.0
	await fly(tv, 6.0)
	var dials := ["RPM", "FTIT", "FF", "NOZ", "OIL"]
	var pose := func(n: String) -> Basis: return tv.cockpit_3d.find_child(n, true, false).transform.basis
	var left := dials.map(func(n): return pose.call(n + "_L"))
	var right := dials.map(func(n): return pose.call(n + "_R"))
	tv.flight.set_switch("throttle_l", -1)
	await fly(tv, 8.0)
	for i in dials.size():
		check(not pose.call(dials[i] + "_L").is_equal_approx(left[i]), "left engine off: %s_L falls" % dials[i])
		var moved: float = pose.call(dials[i] + "_R").get_rotation_quaternion().angle_to(
			right[i].get_rotation_quaternion()
		)
		check(moved < 0.2, "left engine off: %s_R stays (%.2f rad)" % [dials[i], moved])
	var st: Dictionary = tv.flight.state()
	check(Array(st.twin_ab) == [0, 2], "left engine off: the right's burner alone (%s)" % st.twin_ab)
	var ff: PackedFloat32Array = tv.cockpit.state.engine_ff_pph
	check(ff[0] < 1.0 and ff[1] > 10000.0, "left engine off: no flow to it (%s)" % ff)
