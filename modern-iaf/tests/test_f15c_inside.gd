# The F-15C Baz's 3D cockpit stays inside the jet (docs/research/f15baz.md §3.3), headless: from every part, outward to
# its side, there is the shell or the jet's skin. The canopy bow is the frame itself and is left out.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15c_inside.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const MODEL := "res://shared/extra/models/cockpit3d/f15c"
const FRAME := ["f15e_arch", "bow_seal"]
const CELL := 0.02  # one point, the outermost, per cell of this size (m) seen from the side
const OVER := 0.004  # m


func run() -> void:
	# Loaded here: a preload compiles them before the Settings autoload exists (-s).
	var AircraftModel: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var Gltf: GDScript = load("res://shared/util/gltf.gd")
	var jet: Dictionary = AircraftModel.load_descriptor("f15c")
	if jet.is_empty():
		print("NEEDS DATA: the Baz is made by setup (iaf-sim models)")
		return
	var meta: Dictionary = settings().load_json(MODEL + ".json")
	var hull := []
	for file: String in [meta.shell, jet.model]:
		var n: Node3D = Gltf.instance(Gltf.open(AircraftModel.plane_file("f15c", file)))
		root.add_child(n)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			hull.append([mi.mesh.generate_triangle_mesh(), mi.global_transform.affine_inverse()])
	var n: Node3D = Gltf.instance(Gltf.open(MODEL + ".glb"))
	root.add_child(n)
	var k := 1.0 / float(meta.scale)
	var to_jet := Transform3D(Basis.from_scale(Vector3.ONE * k), _v3(jet.eye) - _v3(meta.eye) * k)
	var outer := {}  # [side, cell] -> [the outermost point, its part]
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat != null and mat.resource_name in FRAME:
				continue
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = to_jet * (mi.global_transform * v)
				if absf(p.x) < 0.25:
					continue
				var key := [p.x > 0.0, roundi(p.y / CELL), roundi(p.z / CELL)]
				if not outer.has(key) or absf(p.x) > absf(outer[key][0].x):
					outer[key] = [p, mi.name]
	check(outer.size() > 500, "%d places looked at" % outer.size())
	var out := {}
	for at: Array in outer.values():
		if not _covered(hull, at[0]):
			out[at[1]] = at[0] - _v3(jet.eye)
	check(out.is_empty(), "every part inside the shell and the skin (outside, from the eye: %s)" % [out])


func _covered(hull: Array, p: Vector3) -> bool:
	var side := Vector3(signf(p.x), 0, 0)
	for h: Array in hull:
		if not h[0].intersect_segment(h[1] * (p - side * OVER), h[1] * (p + side)).is_empty():
			return true
	return false


func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
