# Modern IAF's F-15I Ra'am (docs/f15i.md §7, §11), headless: the jet flies its own plane folder (the definition's
# `plane`, modern-iaf/data/planes/f15i.json): PlayerAircraft.plane_for(110) gives f15i, its descriptor and the model
# setup makes (iaf-sim models, crates/iaf-tools/src/raam.rs) load with every part the descriptor names, the parked
# jets draw it; the Hangar lists the Ra'am as flyable, a click
# picks it (Settings.sim_jet) and its turntable shows our model; its Scramble start is Hatzerim's.
# Its Scramble screen has Fly on and a free flight starts in the Ra'am, its own jet cut for the seat.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_raam.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	var s := settings()
	# Loaded here: a preload compiles them before the Settings autoload exists (-s).
	var PlayerAircraft: GDScript = load("res://shared/aircraft/player_aircraft.gd")
	var AircraftModel: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var BaseFurniture: GDScript = load("res://shared/terrain/base_furniture.gd")
	check(
		PlayerAircraft.plane_for(110) == "f15i",
		"type 110 flies the f15i plane folder (%s)" % PlayerAircraft.plane_for(110)
	)
	var d: Dictionary = AircraftModel.load_descriptor("f15i")
	if d.is_empty():
		print("NEEDS DATA: the Ra'am is made by setup (iaf-sim models)")
		return
	check(str(d.get("model", "")) == "f15i.glb" and int(d.get("type", 0)) == 110, "its descriptor: its model, type 110")
	check(d.get("types", [1]).is_empty(), "its descriptor claims no type (reborn's 110 stays the converted F-15)")
	var m: Node3D = AircraftModel.create("f15i", 110, true)
	check(m != null, "the F-15I model loads")
	if m != null:
		for p in d.parts:
			check(
				m.root_frame.get_node_or_null(NodePath(p)) != null or p.begins_with("Engine"),
				"part %s in the model" % p
			)
		check(m.flames.size() == 2, "two afterburner flames")
		# The cockpit view's own jet (aircraft_model.gd cockpit_cut): the wings to their tips and the tails, the WSO;
		# not the front crew, the canopy or the gear.
		var cut: Node3D = m.cockpit_cut()
		check(cut != null, "the cockpit view's cut of our model")
		if cut != null:
			var box := AABB()
			for mi: MeshInstance3D in cut.get_children():
				box = mi.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.get_aabb())
			var names: Array = cut.get_children().map(func(n): return str(n.name))
			var tip: float = d.end_wing.right[0]
			check(box.position.x < 0.9 - tip and box.end.x > tip - 0.9, "the cut spans the wings (%s)" % box)
			check(box.end.z > 7.0, "the cut keeps the tails (%s)" % box)
			check(names.has("pilotB"), "the cut keeps the WSO")
			var c: Dictionary = d.cockpit_cut
			var eye := Vector3(d.eye[0], d.eye[1], d.eye[2])
			var lo := Vector3(-c.half, -c.below, -c.ahead)
			var hi := Vector3(c.half, INF, c.aft)
			var inside := 0
			for mi: MeshInstance3D in cut.get_children():
				for k in mi.mesh.get_surface_count():
					var a := mi.mesh.surface_get_arrays(k)
					var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
					var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
					for t in range(0, idx.size(), 3):
						var p := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0 - eye
						inside += int(p == p.clamp(lo, hi))
			check(inside == 0, "the front cockpit's box round the eye is clear (%d triangles in it)" % inside)
			check(
				not names.any(func(n): return n in ["pilot", "canopy", "LdgF", "LdgL", "LdgR", "cockpit"]),
				"the cut drops the front crew, canopy, gear and front cockpit (%s)" % [names]
			)
			cut.free()
		m.free()
	var made: String = AircraftModel.plane_file("f15i", "f15i.glb")
	check(
		BaseFurniture.jet_model("f15i") == made and made.ends_with("converted/own/planes/f15i/f15i.glb"),
		"parked Ra'ams draw the model setup made (%s)" % BaseFurniture.jet_model("f15i")
	)
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: the Hangar part reads the sim's compiled missions (./modern-iaf-setup)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Noa Golan"
	s.sim_jet = "f16i"
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	var row: Button = fe.find_child("raam", true, false)
	check(row != null and not row.disabled, "the Ra'am's row is flyable")
	if row == null:
		return
	row.pressed.emit()
	await frames(3)
	check(s.sim_jet == "f15i", "a click picks the Ra'am (%s)" % s.sim_jet)
	var tt = fe.find_child("Turntable", true, false)
	check(tt != null, "the Ra'am turns on the turntable")
	check(str(fe.jet().get("base", "")) == "hatzerim", "its home base Hatzerim")
	# Scramble: its screen with Fly on, then a free flight from Hatzerim in the Ra'am (fly_free's steps, a fixed seed
	# and a day start), its own jet cut for the seat (aircraft_model.gd cockpit_cut, IafModelPose.cut_surface).
	fe.show_page("missions")
	await frames(2)
	var sec: Button = fe.find_child("Section_fly_now", true, false)
	check(sec != null and not sec.disabled, "the Ra'am's Scramble section")
	if sec == null:
		return
	sec.pressed.emit()
	await frames(2)
	var fly: Button = fe.find_child("Fly", true, false)
	check(fe.page == "free" and fly != null and not fly.disabled, "Scramble: its screen, Fly on (%s)" % fe.page)
	var id := sim_mission("hatzerim_free")
	var fly_gd: GDScript = load("res://flight/fly.gd")
	var fc: Dictionary = load("res://menu/free_combat_page.gd").picks(fe)
	fc.merge({"start": "runway", "seed": 7, "start_min": 10 * 60, "year": 2026, "start_day": 172}, true)
	fc.area = fly_gd.free_area(fc.home, fc.seed)
	check(id >= 0 and fly_gd.prepare_free(id, fc), "Scramble: the Ra'am's start (%d)" % id)
	s.free_combat = fc
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	check(str(tv.player.get("plane", "")) == "f15i", "the free flight flies the Ra'am (%s)" % tv.player.get("plane"))
	var own_cut: Node = tv.own_bc.find_child("cockpit_cut", false, false) if tv.own_bc != null else null
	check(own_cut != null and own_cut.get_child_count() > 0, "the seat sees its own jet (cockpit_cut)")
	# Its control surfaces move as the jet's (aircraft_model.gd _follow_cut): the stick full left, in one frame.
	if own_cut != null:
		var moved := {}
		for c: Node3D in own_cut.get_children():
			moved[c] = c.transform
		for i in 8:
			tv.aircraft.update({"stick_x": -1.0, "stick_y": 1.0, "on_ground": false}, 0.25)
		var turned: Array = (
			moved.keys().filter(func(c): return c.transform != moved[c]).map(func(c): return str(c.name))
		)
		check(
			turned.any(func(n): return n.begins_with("Ailer")) and turned.any(func(n): return n.begins_with("Eleva")),
			"the cut's ailerons and stabilators move with the stick (%s)" % [turned]
		)
		check(not turned.has("pilotB"), "the rest of the cut stays")
