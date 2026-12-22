# A model's arrays in memory (shared/util/gltf.gd surface_arrays) outlive a flight: every jet's model and its cut for
# the cockpit view (aircraft_model.gd cockpit_cut, detailed_cockpit), made twice in one run as two missions make them,
# are the same both times, and a caller that writes into the arrays it got leaves the model's own as they were.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_model_arrays.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Each jet: [plane folder, type, F-16 switch] (the F-16s share a folder and a type, Settings.f16_variant tells them).
const JETS := {
	"f15i": ["f15i", 110, ""], "f16i": ["f16", 100, "sufa"], "f16d": ["f16", 100, "barak"], "f35i": ["f35i", 1000, ""]
}

var gltf: GDScript
var aircraft_model: GDScript


func run() -> void:
	await require_data()
	gltf = load("res://shared/util/gltf.gd")
	aircraft_model = load("res://shared/aircraft/aircraft_model.gd")
	for jet: String in JETS:
		if JETS[jet][2] != "":
			settings().f16_variant = JETS[jet][2]
		var first := await _mission(jet)
		if first.is_empty():
			print("NEEDS DATA: %s's model is made by setup (iaf-sim models)" % jet)
			continue
		var second := await _mission(jet)
		check(
			first.model[0] > 0 and first.model == second.model,
			"%s: the model %s" % [jet, _both(first, second, "model")]
		)
		check(
			first.cut == second.cut and first.cut.is_empty() == (jet == "f35i"),
			"%s: the cockpit's cut %s" % [jet, _both(first, second, "cut")]
		)
	_written()


## One mission's use of a jet's model: [vertices, indices, bounds, hash] of the model's arrays as the mission finds
## them ("model") and of its cut for the cockpit view ("cut", empty for the F-35I: its cockpit view is a model of its
## own).
func _mission(jet: String) -> Dictionary:
	var m: Node3D = aircraft_model.create(JETS[jet][0], JETS[jet][1], true)
	if m == null:
		return {}
	root.add_child(m)
	await frames(2)  # the flames' heat haze joins the model a frame later, so it is freed with it
	var out := {"model": _sum(m.root_frame, gltf.surface_arrays)}
	var cut: Node3D = m.cockpit_cut()
	if cut == null and jet.begins_with("f16"):
		cut = aircraft_model.detailed_cockpit(gltf.detailed(str(m.desc.model)), true)[0]
	out.cut = _sum(cut, func(mesh: Mesh, s: int) -> Array: return mesh.surface_get_arrays(s)) if cut != null else []
	if cut != null:
		cut.free()
	m.free()
	return out


func _sum(node: Node3D, arrays: Callable) -> Array:
	var verts := 0
	var indices := 0
	var box := AABB()
	var h := 0
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.push_front(node)  # the airframe
	for mi: MeshInstance3D in meshes:
		for s in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var a: Array = arrays.call(mi.mesh, s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			verts += v.size()
			indices += a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else 0
			for p in v:
				box = box.expand(p)
			h = hash([h, a])
	return [verts, indices, box, h]


func _both(first: Dictionary, second: Dictionary, what: String) -> String:
	return "is the same in the second mission (%s, then %s)" % [first[what], second[what]]


## The arrays written in place and replaced: the next caller still gets the model's.
func _written() -> void:
	var node: Node3D = gltf.instance(gltf.model(gltf.DETAILED["f16_h.gltf"]))
	var mi: MeshInstance3D = node.find_children("*", "MeshInstance3D", true, false)[0]
	var before := hash(gltf.surface_arrays(mi.mesh, 0))
	check(mi.mesh.has_meta(gltf.IMPORTED), "the arrays come from the parse in memory")
	var a: Array = gltf.surface_arrays(mi.mesh, 0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	v[0] += Vector3.ONE
	check(hash(gltf.surface_arrays(mi.mesh, 0)) == before, "a vertex written in place stays the caller's")
	a[Mesh.ARRAY_INDEX] = PackedInt32Array()
	check(hash(gltf.surface_arrays(mi.mesh, 0)) == before, "an array replaced stays the caller's")
	node.free()
