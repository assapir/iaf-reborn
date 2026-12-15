# The shader warm-up's list (shared/util/shader_warmup.gd, docs/rendering.md §1.6 "The first start"): it loads, holds
# only the kinds the warm-up puts in the world or keeps, and no texture (the recorder strips them); the warm-up's node
# has a quad or an emitter per 3D material; poll() counts the settled frames (a slow one starts again) and does nothing
# headless, also once the menus have settled.
extends "res://../tests/godot/base.gd"


func run() -> void:
	var W: GDScript = load("res://shared/util/shader_warmup.gd")
	var mats: Array = W.materials()
	check(mats.size() > 20, "the list holds the flights' materials (%d)" % mats.size())
	var kinds := mats.all(
		func(m):
			return (
				m is ShaderMaterial
				or m is BaseMaterial3D
				or m is ParticleProcessMaterial
				or m is ProceduralSkyMaterial
				or m is PhysicalSkyMaterial
				or m is PanoramaSkyMaterial
			)
	)
	check(kinds, "every entry is a shader, built-in, particle process or sky material")
	# The flight scene's own sky (made at its load whatever the Sky setting): made in the menus before the TAA view.
	check(mats.any(func(m): return m is ProceduralSkyMaterial), "the flight scene's sky material is in the list")
	var textured := mats.filter(
		func(m): return m.get_property_list().any(func(p): return p.type == TYPE_OBJECT and m.get(p.name) is Texture)
	)
	check(textured.is_empty(), "no entry holds a texture (%d do)" % textured.size())
	var n: Node3D = W._instances(mats)
	var spatial := mats.filter(
		func(m):
			return (
				m is BaseMaterial3D
				or m is ParticleProcessMaterial
				or m is ShaderMaterial and m.shader.get_mode() == Shader.MODE_SPATIAL
			)
	)
	check(n.get_child_count() == spatial.size(), "a quad or emitter per 3D material (%d)" % n.get_child_count())
	n.free()
	# shader(): one shader per code, the list's own when it has that code (made from code at run time in the flight).
	var code := "shader_type spatial;\n// t"
	var first: Shader = W.shader(code)
	check(W.shader(code) == first, "one shader per code")
	var coded: Array = mats.filter(func(m): return m is ShaderMaterial and m.shader.resource_path.contains("::"))
	for m in coded:
		W._share(m)
	check(
		not coded.is_empty() and coded.all(func(m): return W.shader(m.shader.code) == m.shader),
		"a code the list holds gives the list's shader (%d)" % coded.size()
	)
	W.poll(self, 1.0)  # a slow frame starts the count again
	check(W._quick == 0, "a slow frame starts the count again")
	for i in W.SETTLED - 1:  # quick frames, not the runner's (a busy CI machine's frames are slow)
		W.poll(self, 0.0)
	check(W._state == W.IDLE, "before the settled frames: still idle (%d)" % W._state)
	W.poll(self, 0.0)
	await frames(1)
	check(W._node == null and W._view == null, "headless: no warm-up node and no view")
	check(W._state == W.DONE, "past the settled frames: the warm-up is done (%d)" % W._state)
