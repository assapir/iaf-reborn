# Dev helper (not run by tools/test.sh; needs a real renderer): records the materials a flight draws into
# shared/util/flight_materials/ (a file per material), the list the front end warms up (docs/rendering.md §1.6
# "The first start"). Flies mission FM_MISSION (a number or a Modern IAF mission's name; default: Modern IAF 2012,
# Jane's IAF reborn 311; Modern IAF's prepared as its front end does) to its tenth frame, collects every distinct
# shader of the scene (meshes, multimeshes, particles, the sky, the canvas items) and of the loading's warm-up scenes as
# a material without its textures, and merges them into the list (FM_RESET=1 starts it anew). Run it for each project
# after a change that adds or changes a flight's shader or material, in each project:
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 FM_RESET=1 -- --log-file /tmp/fm.log --path modern-iaf \
#     -s ../tests/godot/_flight_materials.gd
# FM_PREFS="sky=atmospheric,water=true,…": settings fields set first (as _preload_bench.gd's PB_PREFS). The flight
# scene's own sky material (made at its load, whatever the Sky setting) is in the list from a recording with
# FM_PREFS=sky=original.
extends "res://../tests/godot/base.gd"

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")


func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NEEDS A RENDERER: run it with tools/godot_window.sh")
		return
	var modern: bool = ProjectSettings.get_setting("application/config/name") == "Modern IAF"
	var fm := OS.get_environment("FM_MISSION")
	var id := int(fm) if fm.is_valid_int() else sim_mission(fm) if fm != "" else (2012 if modern else 311)
	for kv in OS.get_environment("FM_PREFS").split(",", false):
		var p := kv.split("=")
		settings().set(
			p[0], p[1] == "true" if p[1] in ["true", "false"] else int(p[1]) if p[1].is_valid_int() else p[1]
		)
	# As the front end starts it (Modern IAF's Fly.prepare: the mission's jet, loads, hour and date), so the list holds
	# what the flight the player starts draws.
	if modern:
		await require_data()
		load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	if tv == null:
		return
	await frames(10)
	var found := {}
	_collect(root, found)
	# The loading's warm-up scenes (terrain_view.gd _ready), freed by now: every model detail and scenery material, the
	# debris'.
	for n in [
		load("res://shared/util/model_detail.gd").warm_up(tv.camera),
		load("res://shared/terrain/scenery.gd").warm_up(tv.camera, tv.terrain.layers),
		tv.effects.warm_up(tv.camera),
	]:
		if n != null:
			_collect(n, found)
			n.queue_free()
	var list: Array = []
	if OS.get_environment("FM_RESET") != "1":
		list = ShaderWarmup.materials()
	var keys := {}
	var kept: Array = []
	for m in list:  # once each (a list saved with the same material twice keeps the first, with both's marks)
		var k := _key(m)
		if keys.has(k):
			_merge(keys[k], m)
			continue
		keys[k] = m
		kept.append(m)
	list = kept
	var added := 0
	for k in found:
		if not keys.has(k):
			list.append(found[k])
			keys[k] = found[k]
			added += 1
		else:
			_merge(keys[k], found[k])
	for m in list:  # Model detail's key holds the model's absolute path: a key of this machine only, not saved
		if m.has_meta("model_key"):
			m.remove_meta("model_key")
	var dir := ProjectSettings.globalize_path(ShaderWarmup.DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for i in list.size():
		check(ResourceSaver.save(list[i], ShaderWarmup.file(i)) == OK, "saved %s" % ShaderWarmup.file(i))
	print("FM mission %d: %d materials in the flight, %d new, %d in the list" % [id, found.size(), added, list.size()])


## Every material of `n` and its children, keyed by what makes its shader (_key): a copy without textures; one drawn in
## a view with MSAA 4× (the 3D cockpit's, cockpit_origin.gd) is marked (ShaderWarmup.MSAA_4X).
func _collect(n: Node, found: Dictionary, msaa := false) -> void:
	msaa = msaa or n is SubViewport and n.msaa_3d == Viewport.MSAA_4X
	var mats: Array = []
	if n is GeometryInstance3D:
		mats.append_array([n.material_override, n.material_overlay])
	if n is MeshInstance3D and n.mesh != null:
		for i in n.mesh.get_surface_count():
			mats.append_array([n.get_surface_override_material(i), n.mesh.surface_get_material(i)])
	if n is MultiMeshInstance3D and n.multimesh != null and n.multimesh.mesh != null:
		for i in n.multimesh.mesh.get_surface_count():
			mats.append(n.multimesh.mesh.surface_get_material(i))
	if n is GPUParticles3D:
		mats.append(n.process_material)
		for i in n.draw_passes:
			var m: Mesh = n.get_draw_pass_mesh(i)
			if m != null:
				for s in m.get_surface_count():
					mats.append(m.surface_get_material(s))
	if n is CanvasItem:
		mats.append(n.material)
	if n is WorldEnvironment and n.environment != null and n.environment.sky != null:
		mats.append(n.environment.sky.sky_material)
	if n is Camera3D and n.environment != null and n.environment.sky != null:
		mats.append(n.environment.sky.sky_material)
	for m in mats:
		if m is ShaderMaterial and m.shader != null or m is BaseMaterial3D or m is ParticleProcessMaterial or _sky(m):
			var k := _key(m)
			if k != "" and not found.has(k):
				found[k] = _bare(m)
			if k != "" and msaa:
				found[k].set_meta(ShaderWarmup.MSAA_4X, true)
	for c in n.get_children():
		_collect(c, found, msaa)


## A built-in sky material (the flight scene's own ProceduralSkyMaterial): made after the warm-up's TAA view, its
## shader held a menu frame for 1–2.5 s (the flight scene's load).
static func _sky(m) -> bool:
	return m is ProceduralSkyMaterial or m is PhysicalSkyMaterial or m is PanoramaSkyMaterial


## Material `from`'s mark (MSAA_4X) added to `to`'s.
static func _merge(to: Material, from: Material) -> void:
	if from.has_meta(ShaderWarmup.MSAA_4X):
		to.set_meta(ShaderWarmup.MSAA_4X, true)


## What makes the material's shader: a ShaderMaterial's code as the renderer compiles it; a built-in material's
## switches (its bool and int properties: flags, features, modes), which Godot builds its shader from (its colours,
## numbers and textures are the shader's parameters).
func _key(m: Material) -> String:
	if m is ShaderMaterial:
		return RenderingServer.shader_get_code(m.shader.get_rid()).sha256_text()
	var k := m.get_class()
	for p in m.get_property_list():
		# Not its metadata (a saved copy's MSAA_4X: the same material read back from the list kept its own key).
		if p.usage & PROPERTY_USAGE_STORAGE and p.type in [TYPE_BOOL, TYPE_INT] and not p.name.begins_with("metadata/"):
			k += "|%s=%s" % [p.name, m.get(p.name)]
	return k.sha256_text()


## `m` without its textures: a ShaderMaterial as a new one of the same shader (no parameters), a built-in material as
## a copy with every texture slot empty; its next pass likewise.
func _bare(m: Material) -> Material:
	var c: Material
	if m is ShaderMaterial:
		c = ShaderMaterial.new()
		c.shader = m.shader
	else:
		c = m.duplicate()
		for p in c.get_property_list():
			if p.type == TYPE_OBJECT and c.get(p.name) is Texture:
				c.set(p.name, null)
	if m.next_pass != null:
		c.next_pass = _bare(m.next_pass)
	return c
