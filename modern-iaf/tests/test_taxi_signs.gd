# Modern IAF: the taxiway signs a pilot reads leaving each parking spot (airbases.md §9). For every base and spot, the
# taxi to the take-off end (iaf.ibx FromHangar<i>Pt) and the signs as airbases.gd stands them (sign_node: the face, the
# boards' arrows as drawn): every direction board naming that end on a sign beside the taxi and facing the jet is
# readable from it (15–150 m ahead, within 45° of the nose, its face toward the jet, no shelter wall between) and its
# arrow points along the taxi; each spot's taxi passes at least one. (2026-12-03, the user at Nevatim: "the signs are in
# wrong place / direction": the way-out board stood level with the parked jet, beside its shelter.)
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_taxi_signs.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## A sign belongs to the taxi when it stands this near it (m; airbases.md §9: 12–30 m past the taxiway's edge).
const BESIDE_M := 45.0
const READ_M := Vector2(15.0, 150.0)
## How far past a sign its arrow's turn may come (m): a direction sign's junction is 20–60 m on; a holding sign's array
## carries the boards of a junction up to HOLD_M + 60 m on (sim_bases.rs signs()), plus the sign's offset.
const TURN_M := 80.0
const HOLD_TURN_M := 180.0


func run() -> void:
	await require_data()
	var airbases: GDScript = load("res://shared/terrain/airbases.gd")
	var s := settings()
	var ibx: Dictionary = s.load_ibx(s.own_dir().path_join("iaf.ibx"))
	var bases: Array = airbases.bases()
	check(bases.size() >= 5, "%d bases" % bases.size())
	for b: Dictionary in bases:
		var sec: Dictionary = ibx.get(String(b.name), {})
		var end := String(sec.get("RunwayDesignator", ""))
		var o: Vector2 = airbases.centre(b)
		var signs := []
		for sg: Dictionary in b.get("signs", []):
			var n: Node3D = airbases.sign_node(sg, o, 0.0)
			signs.append(n)
		var walls := _walls(b, o, airbases)
		for i in b.parking.size():
			var route := [airbases._godot(b.parking[i].at, o)]
			for k in int(sec.get("HangarPtsFrom%d" % i, "0")):
				var x := float(sec["FromHangar%dPtX%d" % [i, k]])
				var y := float(sec["FromHangar%dPtY%d" % [i, k]])
				route.append(airbases._godot([x, y], o))
			_check_route("%s spot %d to %s" % [b.name, i, end], route, signs, walls, end)
		for n: Node3D in signs:
			n.free()


## The taxi `route` (Godot XZ) past the signs: see the file's head.
func _check_route(what: String, route: Array, signs: Array, walls: Array, end: String) -> void:
	var read := 0
	var bad := []
	for n: Node3D in signs:
		var at := Vector2(n.position.x, n.position.z)
		var face := Vector2(n.basis.z.x, n.basis.z.z).normalized()
		var arrows := _arrows(n, end)
		if arrows.is_empty():
			continue
		# Beside the taxi and facing a jet on a leg near it: the nearest such leg, and the metres along it to the sign.
		var on := -1
		var gap := INF
		var along := 0.0
		for k in route.size() - 1:
			var t: Vector2 = (route[k + 1] - route[k]).normalized()
			# Well behind the spot: another spot's sign.
			if k == 0 and (at - route[0]).dot(t) < -10.0:
				continue
			var near := Geometry2D.get_closest_point_to_segment(at, route[k], route[k + 1])
			if at.distance_to(near) < minf(BESIDE_M, gap) and face.dot(-t) > cos(deg_to_rad(45.0)):
				on = k
				gap = at.distance_to(near)
				along = near.distance_to(route[k])
		if on < 0:
			continue
		# The first place on the taxi it reads from.
		var from := _reader(route, at, face, walls)
		if from.is_empty():
			bad.append("%s unreadable at %s" % [_texts(n), _world(at)])
			continue
		read += 1
		# The arrows turn from the way the sign's reader taxis: against its face.
		var t := -face
		var right := Vector2(-t.y, t.x)
		var held := _held(n, end)
		for a: float in arrows:
			var want := t * cos(a) + right * sin(a)
			# The taxi on from the leg the sign faces, to TURN_M (a holding array: HOLD_TURN_M) past it.
			if not _goes(route, on, along + (HOLD_TURN_M if held else TURN_M), want):
				bad.append(
					"%s at %s: its %s arrow (%+.0f°) points off the taxi" % [_texts(n), _world(at), end, rad_to_deg(a)]
				)
	check(
		bad.is_empty() and read > 0,
		"%s: %d boards read%s" % [what, read, "" if bad.is_empty() else ": " + "; ".join(bad)]
	)


## [the point, the leg index] of the first place on `route` (every 5 m) a jet reads the sign at
## `at` facing `face` from; [] for none.
func _reader(route: Array, at: Vector2, face: Vector2, walls: Array) -> Array:
	for k in route.size() - 1:
		var a: Vector2 = route[k]
		var leg: Vector2 = route[k + 1] - a
		var t := leg.normalized()
		for m in range(0, int(leg.length()) + 1, 5):
			var p := a + t * float(m)
			var v := at - p
			var ahead := v.dot(t)
			if ahead < READ_M.x or ahead > READ_M.y or v.normalized().dot(t) < cos(deg_to_rad(45.0)):
				continue
			if face.dot(-v.normalized()) < 0.5:
				continue
			if walls.any(func(w): return Geometry2D.segment_intersects_segment(p, at, w[0], w[1]) != null):
				continue
			return [p, k]
	return []


## Whether the taxi from the start of leg `k` on, within `m` metres, runs within 30° of the unit way `want`.
func _goes(route: Array, k: int, m: float, want: Vector2) -> bool:
	var left := m
	for j in range(k, route.size() - 1):
		var leg: Vector2 = route[j + 1] - route[j]
		if leg.length() > 1.0 and leg.normalized().dot(want) > cos(deg_to_rad(30.0)):
			return true
		left -= leg.length()
		if left < 0.0:
			break
	return false


## The turns (rad, positive right, as the reader sees them) of the arrows on the sign's direction boards naming `end`:
## each board is its face, its arrow mesh, then its legend (sign_boards.gd board()).
func _arrows(n: Node3D, end: String) -> Array:
	var out := []
	var arrow: MeshInstance3D = null
	for c in n.get_children():
		if c is MeshInstance3D and c.mesh is ArrayMesh:
			arrow = c
		elif c is Label3D:
			if arrow != null and c.text == end:
				# The mesh points up (+Y) on a face looking along +Z: turned by rotation.z, the reader sees it −z right.
				out.append(-arrow.rotation.z)
			arrow = null
	return out


## Whether the sign holds for `end` (a legend with no arrow before it: a mandatory board, sign_boards.gd board()).
func _held(n: Node3D, end: String) -> bool:
	var arrow := false
	for c in n.get_children():
		if c is MeshInstance3D and c.mesh is ArrayMesh:
			arrow = true
		elif c is Label3D:
			if not arrow and c.text == end:
				return true
			arrow = false
	return false


func _texts(n: Node3D) -> String:
	return " ".join(n.get_children().filter(func(c): return c is Label3D).map(func(c): return c.text))


func _world(p: Vector2) -> String:
	return "(%.0f, %.0f)" % [p.x, p.y]


## The shelters' walls (Godot XZ segments): the back and both sides; the door end is open.
func _walls(b: Dictionary, o: Vector2, airbases: GDScript) -> Array:
	var out := []
	for f: Dictionary in b.get("furniture", []):
		if f.get("kind") != "shelter":
			continue
		var c: Vector2 = airbases._godot(f.at, o)
		var h := deg_to_rad(float(f.heading))
		var fwd := Vector2(sin(h), -cos(h))
		var side := Vector2(-fwd.y, fwd.x)
		var l := float(f.size[0]) * 0.5
		var w := float(f.size[1]) * 0.5
		var bl := c - fwd * l - side * w
		var br := c - fwd * l + side * w
		out.append([bl, br])
		out.append([bl, bl + fwd * 2.0 * l])
		out.append([br, br + fwd * 2.0 * l])
	return out
