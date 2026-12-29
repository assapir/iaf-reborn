# Modern IAF's F-15C Baz from outside (modern-iaf/docs/research/f15baz.md §6), headless: the model setup makes (iaf-sim
# models, crates/iaf-tools/src/raam.rs BAZ) loads with every part its descriptor names, one seat, the conformal tanks a
# node that is off until asked for, the stores' places with and without them, its seat's shell, each jet wearing its own
# squadron's art on the right face and its own name on its left side; an AI Baz takes this model beside a player in any
# F-15, and so do the parked ones.
# The Hangar's row: test_hangar.gd.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_baz_model.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## The kill marks photos show, by jet (research/f15baz.md §2.6); every other jet has none.
const KILLS := {
	"802": 4.0,
	"658": 2.0,
	"663": 1.0,
	"667": 1.0,
	"673": 1.0,
	"678": 2.0,
	"686": 2.0,
	"689": 1.0,
	"692": 1.0,
	"695": 4.0,
	"848": 2.0,
	"832": 0.5,
	"840": 3.5
}


## The flames (afterburner.gd's plume): unseen until lit, by the engine's stage, no part of the jet's bounds, at the
## nozzles, where the contrails start.
func _flames(m: Node3D) -> void:
	var gltf: GDScript = load("res://shared/util/gltf.gd")
	check(m.flames.all(func(f): return not f.visible), "a new jet's flames are out")
	root.add_child(m)
	var box: AABB = gltf.model_aabb(m)
	check(box.size.z < 22.0, "the jet's bounds are its body's (%.1f m long)" % box.size.z)
	m.update({"rpm": 1.0, "afterburner": 2, "twin_ab": PackedInt32Array([1, 2])}, 0.1)
	for f in m.flames:
		f.rebuild()
		var at: Vector3 = f.get_parent().global_transform * f.nozzle
		check(f.visible and f.global_position.distance_to(at) < 0.01, "%s: lit, at its nozzle" % f.name)
	var full: Array = m.flames.map(func(f): return f._material.get_shader_parameter("len"))
	check(full[0] < 0.75 and full[1] > 0.95, "the first stage's flame shorter than the full one's (%s)" % [full])
	m.update({"rpm": 1.0, "afterburner": 2, "ab_damage": [true, false]}, 0.1)
	for f in m.flames:
		f.rebuild()
	check(not m.flames[0].visible and m.flames[1].visible, "a damaged afterburner stays out, the other burns")
	var fx: Node3D = load("res://shared/mission/gpu_fx.gd").new()
	root.add_child(fx)
	m.position.y = fx.CONTRAIL_ALT + 500.0
	fx.contrail(m)
	for i in m.flames.size():
		var f: Node3D = m.flames[i]
		check(fx._contrail_last[[m, i]].distance_to(f.global_position) < 0.01, "%s: its contrail's start" % f.name)
	fx.free()
	m.position = Vector3.ZERO
	m.update({"rpm": 0.5}, 0.1)
	for f in m.flames:
		f.rebuild()
	check(m.flames.all(func(f): return not f.visible), "cut off: out at once")
	await frames(1)
	root.remove_child(m)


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
	if settings().load_json(settings().own_dir().path_join("planes/f15c/f15c.tail.json")) != _spec():
		print("NEEDS DATA: the made tail numbers are older than the repo's (iaf-sim models)")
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
	await _flames(m)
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
	var other: Node3D = AircraftModel.create("f15c", 110, true, _spec().others.find("810") + 1)
	check(_art(other) == ["badge_106", "names", "radome", "stripes_106"], "810 wears 106's art (%s)" % [_art(other)])
	other.free()
	_names(AircraftModel)
	var made: String = AircraftModel.plane_file("f15c", "f15c.glb")
	check(_tanks_hidden(made), "the file marks the tanks not visible: the parked jets leave them out (_jet_surface)")
	# The AI's: by its unit's definition, whatever F-15 the player flies.
	check(BaseFurniture.jet_model("f15c") == made, "parked Baz jets draw it (%s)" % BaseFurniture.jet_model("f15c"))
	for jet in ["f15i", "f16i"]:
		settings().set_jet(jet)
		check(PlayerAircraft.plane_for(110, "f15c") == "f15c", "an AI Baz beside a %s" % jet)


func _spec() -> Dictionary:
	return settings().load_json("res://shared/extra/planes/f15c/f15c.tail.json")


## Every jet listed (docs/aircraft-models.md §1.6, research/f15baz.md §2.6) wears its own name beside its own number, on
## its left side alone, read from there; none comes twice in the list, and each is of one squadron.
func _names(models: GDScript) -> void:
	var spec := _spec()
	var jets: Array = [spec.number] + spec.others
	var numbers := {}
	var names := {}
	var cells := {}
	for k in jets.size():
		var t: String = jets[k]
		numbers[t] = true
		names[spec.jets.get(t, {}).get("name", "")] = true
		check(spec.squadrons.filter(func(sq): return t in sq.tails).size() == 1, "%s is of one squadron" % t)
		var m: Node3D = models.create("f15c", 110, true, k)
		var own := []
		for d in m.root_frame.get_children():
			if d is Decal and str(d.get_meta("art", "")).get_file().begins_with("name"):
				own.append(d)
		var ok: bool = own.size() == 1 and own[0].get_meta("tail") == t
		if ok:
			var d: Decal = own[0]
			# On the left (x < 0), facing out, its picture's left to the nose (z < 0): never mirrored.
			ok = d.position.x < 0 and d.transform.basis.y.x < -0.9 and d.transform.basis.x.z > 0.9
			ok = ok and d.transform.basis.determinant() > 0
			cells[hash(d.texture_albedo.get_image().get_data())] = true
		check(ok, "%s wears its name on the left side alone" % t)
		for art in ["names", "name_802", "kills"]:
			check(_decal(m, art, 1.0) == null, "%s's right side has no %s" % [t, art])
		var kills := 0.0
		for mark: Dictionary in spec.jets[t].marks:
			if mark.art.ends_with("kills.png"):  # a roundel 190 wide, 210 from one to the next; 95 the half
				var w: float = mark.get("region", [0, 0, 820])[2]
				kills += 0.5 if w == 95.0 else (w + 20.0) / 210.0
		check(kills == KILLS.get(t, 0.0), "%s has %s kill marks (%s)" % [t, KILLS.get(t, 0.0), kills])
		m.free()
	check(numbers.size() == jets.size(), "no number twice in the list")
	check(names.size() == jets.size() and not names.has(""), "each number has a name of its own")
	check(cells.size() == jets.size(), "each name is a drawing of its own (%d)" % cells.size())
	check(spec.jets.size() == jets.size() and not "821" in jets, "no name without its jet; 821 was lost in 1991")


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
