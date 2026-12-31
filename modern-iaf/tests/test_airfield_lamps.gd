# Modern IAF's airfield lamps (docs/rendering.md §5 item 6): each light's height over the ground and brightness
# (airbase_lights.gd LAMP_*) in the mesh the glow shader draws, the posts and pools under the low ones, on lesson 1.4's
# base.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_airfield_lamps.gd
extends "res://../tests/godot/base.gd"

const TAXI_M := 0.35  # the most an elevated taxiway light's top stands over the ground (FAA AC 150/5340-30F, 14 in)


func run() -> void:
	load("res://flight/fly.gd").start(sim_mission("f16i_ground_night"))
	var tv: Node = null
	for i in 6000:
		await process_frame
		tv = current_scene
		if tv != null and tv.get("_airbase_lights") != null and _built(tv) != null:
			break
	var mi := _built(tv)
	check(mi != null, "the base's lights are built")
	if mi == null:
		return
	var a: Array = mi.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	check(uv.size() == a[Mesh.ARRAY_VERTEX].size(), "every light has its height and brightness")
	var blue := 0
	var high := 0
	var low := 0
	for i in uv.size():
		var c: Color = a[Mesh.ARRAY_COLOR][i]
		low += int(uv[i].x >= 0.0 and uv[i].x < 0.5)
		if c.b > 0.9 and c.r < 0.3:
			blue += 1
			high += int(uv[i].x > TAXI_M + 1e-4 or uv[i].x < 0.0)
	check(blue > 50 and high == 0, "the taxiway's lights at most %.2f m high (%d, %d higher)" % [TAXI_M, blue, high])
	var pools: MultiMesh = mi.get_node("pools").multimesh
	var posts: MultiMesh = mi.get_node("posts").multimesh
	check(pools.instance_count == low, "a pool of light under each low lamp (%d)" % low)
	check(posts.instance_count >= blue and posts.instance_count <= low, "a post under each raised one")
	var glow: ShaderMaterial = load("res://shared/terrain/night_lights.gd").glow()
	check(glow.get_shader_parameter("lamps") == true, "the glow draws them as lamps near the ground")


func _built(tv: Node) -> MeshInstance3D:
	for n in tv._airbase_lights.get_children():
		if n is MeshInstance3D and n.mesh != null and n.has_node("pools"):
			return n
	return null
