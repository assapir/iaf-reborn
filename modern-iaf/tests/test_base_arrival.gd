# A base that becomes the nearest one in flight comes in over many frames (docs/rendering.md §1.10: at once it froze
# the flight for half a second): each frame adds one kind of its furniture or one parked jet's tail number, and its
# signs take SIGNS_MS of a frame. The mask, the fence, the shelters and the jets are made on worker threads, which
# headless does not use (Gltf.ahead); `modern-iaf/tests/_jet_cost_bench.gd BENCH_SPIKES` shows those in a real render.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_base_arrival.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


## Loaded ground on a slope of about 2 %, as the steepest under Ramon's shelters.
class Ground:
	extends Node3D
	var world_origin := Vector2.ZERO

	func shader_origin() -> Vector2:
		return world_origin

	func height_at(p: Vector3) -> Variant:
		return 0.01 * p.x - 0.018 * p.z


func run() -> void:
	await require_data()
	var airbases: GDScript = load("res://shared/terrain/airbases.gd")
	var furniture: GDScript = load("res://shared/terrain/base_furniture.gd")
	var ramon: Array = airbases.bases().filter(func(b): return b.get("icao", "") == "LLRM")
	check(ramon.size() == 1, "Ramon is compiled")
	if ramon.is_empty():
		return
	var ground := Ground.new()
	ground.world_origin = airbases.centre(ramon[0])
	root.add_child(ground)
	var items: Array = ramon[0].furniture
	var node: Node3D = furniture.build(items, ground.world_origin, ground, "LLRM")
	var calls := 0
	var most := 0
	var before := 0
	while not node.has_meta(furniture.DONE) and calls < 500:
		furniture.build(items, ground.world_origin, ground, "LLRM", node)
		var now := _parts(node)
		most = maxi(most, now - before)
		before = now
		calls += 1
	check(node.has_meta(furniture.DONE), "the furniture is in after %d frames" % calls)
	check(most == 1, "one part a frame at most (%d)" % most)
	var jets: Node3D = node.get_node_or_null("f16i")
	check(
		jets != null and jets.get_children().all(func(j): return j.has_node("tail_number_0L")),
		"every parked jet has its tail number (%d)" % (jets.get_child_count() if jets != null else -1)
	)
	# The shelters' floors and the jets on them lean with the ground: no edge where it comes through a floor.
	var off := 0.0
	var shelters: Array = node.get_node("shelter").get_meta(furniture.INSIDES, [])
	for sh: Array in shelters:
		for e in [
			Vector3(0, 0, sh[1] / 2), Vector3(0, 0, -sh[1] / 2), Vector3(sh[2] / 2, 0, 0), Vector3(-sh[2] / 2, 0, 0)
		]:
			var p: Vector3 = sh[0] * (e + Vector3.UP * furniture.FLOOR_UP)
			off = maxf(off, absf(p.y - furniture.FLOOR_CLEAR - ground.height_at(p)))
	check(shelters.size() == 40 and off < 0.001, "every shelter lies on the sloping ground (%.3f m off)" % off)
	var clouds: GDScript = load("res://shared/terrain/volumetric_clouds.gd")
	check(
		furniture.INSIDE_LAYER & 0xFFFFF & ~(clouds.LAYER | clouds.VIEW_LAYERS | furniture.NightLights.LAYER) != 0,
		"the sensors' and the outside views' cameras see the shelters' insides"
	)
	var lean := 0.0
	for j: Node3D in jets.get_children() if jets != null else []:
		var up: Vector3 = (j.transform * furniture._jet_frames["f16i"].affine_inverse()).basis.y
		lean = maxf(lean, up.angle_to(Vector3(-0.01, 1, 0.018)))
	check(jets != null and lean < 0.001, "the parked jets lean with their shelters (%.4f rad off)" % lean)
	for kind in ["f15c", "f15i", "f16", "f16i", "f35i"]:
		_wheels(furniture, kind)
	var sizes := {}
	for b in airbases.bases():
		for f in b.get("furniture", []):
			if f.get("kind") == "shelter":
				sizes[furniture._shelter_kind(f.size)] = true
	check(sizes.size() > 1, "the shelters' sizes: %s" % [sizes.keys()])
	for kind in sizes:
		_closed(furniture, kind)
	node.free()
	var tex: ImageTexture = null
	if airbases._mask_ready(ramon[0], true):
		tex = airbases._mask_made[airbases._mask_file(ramon[0])]
	var img := tex.get_image() if tex != null else null
	check(
		img != null and img.has_mipmaps() and img.get_format() == Image.FORMAT_RGBA8,
		"the mask is made with its mipmaps, in the GPU's own format"
	)
	ground.free()


## The back wall of shelter `kind` reaches its liner all the way across: no sky between them.
func _closed(furniture: GDScript, kind: String) -> void:
	var lw := kind.split(" ")
	var zb := -float(lw[1]) / 2.0
	var meshes: Array = furniture._shelter(float(lw[1]), float(lw[2]))
	var wall := {}  # the wall's top edge: x (mm) -> its height
	var liner := {}
	for p: Vector3 in meshes[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(p.z - zb) < 0.001:
			wall[roundi(p.x * 1000.0)] = maxf(p.y, wall.get(roundi(p.x * 1000.0), -INF))
	for p: Vector3 in meshes[1].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(p.z - zb) < 0.001:
			liner[roundi(p.x * 1000.0)] = maxf(p.y, liner.get(roundi(p.x * 1000.0), -INF))
	var gap := -INF
	for x in range(liner.keys().min(), liner.keys().max() + 1, 5):
		gap = maxf(gap, _height(liner, x) - _height(wall, x))
	check(gap <= 0.0, "%s: the back wall closes on the liner (%.3f m open)" % [kind, gap])


## The height at `x` of the edge through `points` (x -> height).
static func _height(points: Dictionary, x: int) -> float:
	var xs: Array = points.keys()
	xs.sort()
	var i := clampi(xs.bsearch(x), 1, xs.size() - 1)
	return remap(x, xs[i - 1], xs[i], points[xs[i - 1]], points[xs[i]])


## The kinds in (the shelters of one size are one) and the parked jets with a tail number.
func _parts(node: Node3D) -> int:
	var n := 0
	for c in node.get_children():
		if c.name == "shelter":
			n += c.get_children().filter(func(m): return String(m.name).begins_with("shell")).size()
		elif c.name == "buildings":
			n += 1  # its child, the shadow, is the same mesh
		elif String(c.name) in ["gpu", "fuel_truck", "extinguisher", "tug"]:
			n += 1  # its pieces share the ground equipment's meshes
		else:
			n += 1 + c.get_child_count()
	return n


## The near and the far copy of a parked jet have all three wheels, on the floor.
func _wheels(furniture: GDScript, kind: String) -> void:
	var path: String = furniture.jet_model(kind)
	var made: Array = furniture._jet_surface(settings().readable(path), path.get_base_dir())
	var stood: PackedVector3Array = made[2] * (made[0][Mesh.ARRAY_VERTEX] as PackedVector3Array)
	for copy: PackedInt32Array in [made[0][Mesh.ARRAY_INDEX], made[1].values()[0]]:
		var on := {}  # nose, left, right
		for i in copy:
			if i < stood.size() and stood[i].y < 0.05:
				on["nose" if absf(stood[i].x) < 0.5 else "left" if stood[i].x > 0 else "right"] = true
		check(on.size() == 3, "%s: %d triangles, on its wheels (%s)" % [kind, copy.size() / 3, on.keys()])
