# The F-16s' wingtip missiles (modern-iaf/docs/data-formats.md §3): on the Barak and the Sufa every missile the record
# allows on stations 1 and 9 rides the outer side of the launcher rail that ends the wing, as on the real jet: its body
# outboard of the rail and within 4 cm of it, its axis level with the rail along the rail's whole length, its hangers
# turned to the rail and between its ends, its nose ahead of the rail's. Measured on the models as the flight and
# the Loadout screen hang them (PlayerWeapons.hang). The F-35I's AIM-9X on stations 1 and 11 hangs under its pylon, its
# hangers on the pylon's foot.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_wingtip_stores.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## The rail: the jet's skin this far out (m), between these stations fore and aft (m, + aft), past its bevelled nose.
const RAIL_X := 4.605
const RAIL_Z := [1.3, 3.5]
## The missile's body: its sides are this near the axis (m; the fins reach further), and the gap allowed.
const BODY_R := 0.0935
const GAP_M := 0.04
## The axis from the middle of the rail's height (m).
const LEVEL_M := 0.03
## The missile's nose ahead of the rail's (m): 0.37 the AIM-9M, 0.81 the Python 5, 0.86 the AIM-120.
const NOSE_M := [0.3, 0.95]

var aircraft_model: GDScript
var stores: GDScript
var player_weapons: GDScript


func run() -> void:
	await require_data()
	aircraft_model = load("res://shared/aircraft/aircraft_model.gd")
	stores = load("res://shared/weapons/stores.gd")
	player_weapons = load("res://shared/weapons/player_weapons.gd")
	for jet in ["f16", "f16i"]:
		settings().set_jet(jet)
		var unit := "f16d" if jet == "f16" else "f16i"
		var allowed: Dictionary = settings().load_json("res://data/db/units/%s.json" % unit).allowed
		var m: Node3D = aircraft_model.create("f16", 100, false)
		root.add_child(m)
		var frame: Node3D = player_weapons.mount(m)
		var skin := _verts(m.find_child("f16", true, false), frame, false)  # the airframe's own mesh: no light, no part
		for real in ["1", "9"]:
			var i := 0 if real == "1" else 8
			var side := -1.0 if i == 0 else 1.0
			var rail: Array = skin.filter(
				func(v): return v.x * side > RAIL_X and v.z > RAIL_Z[0] - 0.2 and v.z < RAIL_Z[1] + 0.1
			)
			var face: float = rail.map(func(v): return v.x * side).max()
			check(face > 4.7 and face < 4.9, "%s station %s: the rail's outer face at %.3f m" % [unit, real, face])
			check(not (allowed[real] as Array).is_empty(), "%s station %s takes missiles" % [unit, real])
			for id in allowed[real]:
				var path := str(settings().load_json("res://data/db/weapons/%s.json" % id).model)
				var at: Vector3 = stores.attach_point(m.desc, i, path, false)
				var st := {"index": i, "w": {"model_path": path}}
				st.merge(stores.place(i, at, 1, false, path, player_weapons._pilon_of(path), false, m.desc))
				var n: Node3D = player_weapons.hang(st, m).nodes[0]
				_measure("%s station %s %s" % [unit, real, id], n, frame, rail, face, side)
				n.free()
		m.free()
	_adir()


## The F-35I's outboard pylons: the AIM-9X's hangers (its highest point amidships) on the pylon's foot, within 1 cm.
func _adir() -> void:
	settings().set_jet("f35i")
	var m: Node3D = aircraft_model.create("f35i", 1000, false)
	root.add_child(m)
	var frame: Node3D = player_weapons.mount(m)
	var path := str(settings().load_json("res://data/db/weapons/aim-9x.json").model)
	for i in [0, 8]:
		var st := {"index": i, "w": {"model_path": path}}
		var at: Vector3 = stores.attach_point(m.desc, i, path, false)
		st.merge(stores.place(i, at, 1, false, path, player_weapons._pilon_of(path), false, m.desc))
		var n: Node3D = player_weapons.hang(st, m).nodes[0]
		var foot: float = _verts(player_weapons.station_pylon(m, i), frame).map(func(v): return v.y).min()
		var amid: Array = _verts(n, n).filter(func(v): return absf(v.x) < 0.03 and absf(v.z) < 0.6)
		var gap: float = foot - n.position.y - amid.map(func(v): return v.y).max()
		check(absf(gap) < 0.01, "f35i station %d aim-9x: its hangers %.1f cm under the pylon" % [i, gap * 100.0])
		n.free()
	m.free()


func _measure(what: String, n: Node3D, frame: Node3D, rail: Array, face: float, side: float) -> void:
	var own := _verts(n, n)
	var to: Transform3D = frame.global_transform.affine_inverse() * n.global_transform
	var body := 0.0  # the body's radius, at its sides: the fins stand at 45°, the hangers on top
	var hanger := 0.0  # the highest point over the axis amidships: the hangers
	for v: Vector3 in own:
		if absf(v.y) < 0.03 and absf(v.x) < BODY_R:
			body = maxf(body, absf(v.x))
		if absf(v.x) < 0.03 and v.z > -0.6 and v.z < 0.6:
			hanger = maxf(hanger, v.y)
	var gap := absf(to.origin.x) - body - face
	check(gap > 0.0 and gap < GAP_M, "%s: its body %.1f cm outboard of the rail" % [what, gap * 100.0])
	for z in RAIL_Z:
		var c := _middle(rail, face, side, z)
		var k: float = (z - to.origin.z) / to.basis.z.z
		var y: float = (to * Vector3(0, 0, k)).y
		check(
			absf(y - c) < LEVEL_M, "%s: its axis %.1f cm off the rail's middle at z %.1f" % [what, (y - c) * 100.0, z]
		)
	var tip: Vector3 = to.basis * Vector3(0, hanger, 0)
	check(tip.x * side < -0.9 * hanger, "%s: its hangers (%.3f m) turned to the rail" % [what, hanger])
	check(absf(to.origin.x) - hanger - face < 0.01, "%s: the hangers reach the rail" % what)
	var ends: Array = rail.map(func(v): return v.z)
	var nose: float = ends.min() - own.map(func(v): return (to * v).z).min()
	check(nose > NOSE_M[0] and nose < NOSE_M[1], "%s: its nose %.2f m ahead of the rail's" % [what, nose])
	var on: Array = own.filter(func(v): return absf(v.x) < 0.03 and absf(v.z) < 1.0 and v.y > body + 0.005)
	on = on.map(func(v): return (to * v).z)
	check(not on.is_empty(), "%s: hangers found" % what)
	check(
		not on.is_empty() and on.min() > ends.min() and on.max() < ends.max(),
		(
			"%s: its hangers from %.2f to %.2f m, the rail from %.2f to %.2f m"
			% [what, on.min(), on.max(), ends.min(), ends.max()]
		)
	)


## The middle of the outer face's height at `z`: the face's upper and lower edges, each a line along the rail.
func _middle(rail: Array, face: float, side: float, z: float) -> float:
	var on: Array = rail.filter(func(v): return v.x * side > face - 0.005)
	var lo := on.reduce(func(a, v): return a if a.z < v.z else v) as Vector3
	var hi := on.reduce(func(a, v): return a if a.z > v.z else v) as Vector3
	var mid := func(at: float) -> float:
		var ys: Array = on.filter(func(v): return absf(v.z - at) < 0.05).map(func(v): return v.y)
		return (ys.min() + ys.max()) * 0.5
	return lerpf(mid.call(lo.z), mid.call(hi.z), (z - lo.z) / (hi.z - lo.z))


## Every vertex of the mesh `n` and, with `below`, of those under it, in `frame`'s frame.
func _verts(n: Node3D, frame: Node3D, below := true) -> Array:
	var out := []
	var inv := frame.global_transform.affine_inverse()
	var meshes: Array = n.find_children("*", "MeshInstance3D", true, false) if below else []
	if n is MeshInstance3D:
		meshes.append(n)
	for g: MeshInstance3D in meshes:
		if g.mesh == null or g.visibility_range_begin > 0.0:
			continue
		var xf := inv * g.global_transform
		for s in g.mesh.get_surface_count():
			for v in g.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(xf * v)
	return out
