# A base that becomes the nearest one in flight comes in over many frames (docs/rendering.md §1.10: at once it froze
# the flight for half a second): each frame adds one kind of its furniture or one parked jet's tail number, and its
# signs take SIGNS_MS of a frame. The mask, the fence, the shelters and the jets are made on worker threads, which
# headless does not use (Gltf.ahead); `modern-iaf/tests/_jet_cost_bench.gd BENCH_SPIKES` shows those in a real render.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_base_arrival.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


## Flat, loaded ground.
class Ground:
	extends Node3D
	var world_origin := Vector2.ZERO

	func shader_origin() -> Vector2:
		return world_origin

	func height_at(_p: Vector3) -> Variant:
		return 0.0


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
	var jets: MultiMeshInstance3D = node.get_node_or_null("f16i")
	check(
		jets != null and jets.get_child_count() == jets.multimesh.instance_count,
		"every parked jet has its tail number (%d)" % (jets.get_child_count() if jets != null else -1)
	)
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


## The kinds in (the shelters of one size are one) and the parked jets with a tail number.
func _parts(node: Node3D) -> int:
	var n := 0
	for c in node.get_children():
		if c.name == "shelter":
			n += c.get_children().filter(func(m): return String(m.name).begins_with("shell")).size()
		else:
			n += 1 + c.get_child_count()
	return n
