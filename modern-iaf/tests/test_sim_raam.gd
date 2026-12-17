# Modern IAF's F-15I Ra'am exterior (docs/f15i.md §7.1), headless: the jet's own plane folder (the definition's
# `plane`, modern-iaf/data/planes/f15i.json): PlayerAircraft.plane_for(110) gives f15i, its descriptor and the model
# setup makes (iaf-sim models, crates/iaf-tools/src/raam.rs) load with every part the descriptor names, the parked
# jets draw it; the Hangar keeps the Ra'am greyed until its 3D cockpit is approved.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_raam.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	# Loaded here: a preload compiles them before the Settings autoload exists (-s).
	var PlayerAircraft: GDScript = load("res://shared/aircraft/player_aircraft.gd")
	var AircraftModel: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var BaseFurniture: GDScript = load("res://shared/terrain/base_furniture.gd")
	check(
		PlayerAircraft.plane_for(110) == "f15i",
		"type 110 flies the f15i plane folder (%s)" % PlayerAircraft.plane_for(110)
	)
	# Not flyable until its 3D cockpit is approved (A193): the Hangar keeps its row greyed (front_end.gd SOON).
	var fe_script: GDScript = load("res://menu/front_end.gd")
	check(fe_script.SOON.any(func(r): return r.unit == "f15i"), "the Hangar lists the Ra'am greyed")
	check(not fe_script.JETS.any(func(r): return r.unit == "f15i"), "the Ra'am is not among the flyable jets")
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
		m.free()
	var made: String = AircraftModel.plane_file("f15i", "f15i.glb")
	check(
		BaseFurniture.jet_model("f15i") == made and made.ends_with("converted/own/planes/f15i/f15i.glb"),
		"parked Ra'ams draw the model setup made (%s)" % BaseFurniture.jet_model("f15i")
	)
