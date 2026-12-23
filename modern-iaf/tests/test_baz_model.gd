# Modern IAF's F-15C Baz from outside (modern-iaf/docs/research/f15baz.md §6), headless: the model setup makes (iaf-sim
# models, crates/iaf-tools/src/raam.rs BAZ) loads with every part its descriptor names, one seat, the conformal tanks a
# node that is off until asked for, the stores' places with and without them, its seat's shell, each jet wearing its own
# squadron's art on the right face; an AI Baz takes this model beside a player in any F-15, and so do the parked ones.
# The Hangar's SOON row: test_hangar.gd.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_baz_model.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	# Loaded here: a preload compiles them before the Settings autoload exists (-s).
	var AircraftModel: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var PlayerAircraft: GDScript = load("res://shared/aircraft/player_aircraft.gd")
	var BaseFurniture: GDScript = load("res://shared/terrain/base_furniture.gd")
	settings().set_jet("f15i")
	check(PlayerAircraft.plane_for(110, "none") == "f15i", "no model of its own: the type's, not an F-16")
	var d: Dictionary = AircraftModel.load_descriptor("f15c")
	if d.is_empty():
		print("NEEDS DATA: the Baz is made by setup (iaf-sim models)")
		return
	check(d.model == "f15c.glb" and d.get("types", [1]).is_empty(), "its descriptor: its model, no type claimed")
	var m: Node3D = AircraftModel.create("f15c", 110, true, 0)
	check(m != null, "the F-15C model loads")
	if m == null:
		return
	for p in d.parts:
		check(m.root_frame.get_node_or_null(NodePath(p)) != null or p.begins_with("Engine"), "part %s" % p)
	check(m.root_frame.get_node_or_null("pilotB") == null, "one seat")
	check(m.flames.size() == 2, "two afterburner flames")
	var tanks: Node3D = m.root_frame.get_node_or_null("conformal_tanks")
	check(tanks != null and not tanks.visible, "the conformal tanks are off")
	m.show_conformal_tanks(true)
	check(tanks != null and tanks.visible, "and on when asked for")
	check(_art(m) == ["badge_133", "band_133", "kills", "name_802"], "802 wears 133's art and its own (%s)" % [_art(m)])
	# The band is on the fins' inner faces: the left fin's (x < 0) projects from the right.
	var outer: Decal = _decal(m, "badge_133", -1.0)
	var inner: Decal = _decal(m, "band_133", -1.0)
	check(outer != null and outer.transform.basis.y.x < -0.9, "the badge faces out")
	check(inner != null and inner.transform.basis.y.x > 0.9, "the band faces in")
	m.free()
	# The seat view: its cockpit-view frame and its own shell (terrain_view.gd, cockpit3d.gd).
	var c3d: Dictionary = settings().load_json("res://shared/extra/models/cockpit3d/f15c.json")
	check(FileAccess.file_exists(AircraftModel.plane_file("f15c", str(c3d.shell))), "the 3D cockpit's shell is made")
	check(FileAccess.file_exists("res://shared/extra/planes/f15c/f15c_bc.gltf"), "its cockpit-view frame")
	# With the tanks on, the fuselage missiles and the pod's lugs move out onto them; without them nothing moves.
	var Stores: GDScript = load("res://shared/weapons/stores.gd")
	var on: Dictionary = Stores.with_cft(d, true)
	for st in d.stations_cft:
		check(absf(on.stations[st][0]) > absf(d.stations[st][0]) + 0.3, "%s on the tank" % st)
	check(on.lugs.StationD == d.lugs_cft.StationD and d.lugs.StationD != on.lugs.StationD, "the pod under the tank")
	check(Stores.with_cft(d, false) == d, "no tanks: the bare fuselage's places")
	var other: Node3D = AircraftModel.create("f15c", 110, true, 1)
	check(_art(other) == ["badge_106", "radome", "stripes_106"], "810 wears 106's art (%s)" % [_art(other)])
	other.free()
	var made: String = AircraftModel.plane_file("f15c", "f15c.glb")
	check(_tanks_hidden(made), "the file marks the tanks not visible: the parked jets leave them out (_jet_surface)")
	# The AI's: by its unit's definition, whatever F-15 the player flies.
	check(BaseFurniture.jet_model("f15c") == made, "parked Baz jets draw it (%s)" % BaseFurniture.jet_model("f15c"))
	for jet in ["f15i", "f16i"]:
		settings().set_jet(jet)
		check(PlayerAircraft.plane_for(110, "f15c") == "f15c", "an AI Baz beside a %s" % jet)


## The names of the art decals on `m`, each once.
func _art(m: Node3D) -> Array:
	var out := {}
	for d in m.root_frame.get_children():
		if d is Decal and d.has_meta("art"):
			out[str(d.get_meta("art")).get_file().get_basename()] = true
	var names := out.keys()
	names.sort()
	return names


func _decal(m: Node3D, art: String, side: float) -> Decal:
	for d in m.root_frame.get_children():
		if d is Decal and str(d.get_meta("art", "")).get_file().get_basename() == art and d.position.x * side > 0:
			return d
	return null


## Godot's reader gives the tanks' node as not visible (KHR_node_visibility), which _jet_surface leaves out.
func _tanks_hidden(file: String) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	doc.append_from_file(file, state)
	for n: GLTFNode in state.get_nodes():
		if n.resource_name == "conformal_tanks":
			return not n.visible
	return false
