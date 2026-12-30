## Modern IAF's wrecks and craters (modern-iaf/docs/weapons.md §2.1): a destroyed ground target leaves its own model
## burnt out and broken, on fire at first, and a bomb a crater. The Rust object (IafWreck, crates/iaf-avionics/src/
## wreck.rs) breaks the model, runs the fires, the cooling and the caps and lays the craters on the ground; this node
## draws them. The unit itself stays as it was: its node hidden, its state the damage model's. The 1998 game has none.
extends Node

const Gltf := preload("res://shared/util/gltf.gd")
const GpuFx := preload("res://shared/mission/gpu_fx.gd")
const ModelDetail := preload("res://shared/util/model_detail.gd")
const NightLights := preload("res://shared/terrain/night_lights.gd")
const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const WRECK := preload("res://shared/mission/wreck.gdshader")
const MARKS := preload("res://shared/mission/crater.gdshader")

## The classes that leave a wreck where they stand, and the aircraft's: only one on the ground does.
const GROUND := [5, 6, 8, 9, 10, 11, 12, 13, 29]
const SHIPS := [15, 16]
const AIR := [1, 2, 3, 28]
## A jet slower than this (m/s) this near the ground (m) is parked or taxiing.
const TAXI_MS := 30.0
const PARKED_M := 3.0
## The linear colour that stands for a textured surface's paint.
const PAINT := Color(0.2, 0.19, 0.15)
## The parts no wreck keeps: the crew (no bodies are shown), the glass.
const GONE := ["pilot", "parach", "canopy"]
const MARKS_FORMAT := (
	Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	| Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
)

var host: Node3D  # terrain_view.gd
var field := IafWreck.new()
## Each wreck by its id: {node, ent, height, light, kind (Kind::named; none for a team)}.
var wrecks := {}
## The time the last wreck's making took (µs; tests).
var cost_us := 0
var _n := 0
var _mat := _material(WRECK)
var _marks_mat := _material(MARKS)
var _marks: MeshInstance3D


static func _material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise", GpuFx.noise_texture())
	return m


## Both materials drawn once behind the loading screen (as damage_effects.gd warm_up), so the first wreck compiles
## nothing.
func warm_up(camera: Camera3D) -> Node3D:
	var n := Node3D.new()
	_marks_mat.render_priority = -10  # under every smoke
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.001, 0, 0), Vector3(0, 0.001, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var ground := arr.duplicate()
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK])
	ground[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	ground[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([1, 1, 2, 0, 1, 1, 2, 0, 1, 1, 2, 0])
	ground[Mesh.ARRAY_CUSTOM1] = PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for a in [[arr, 0, _mat], [ground, MARKS_FORMAT, _marks_mat]]:
		var m := MeshInstance3D.new()
		m.mesh = ArrayMesh.new()
		m.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[0], [], {}, a[1])
		m.material_override = a[2]
		m.position = Vector3(0.0, 0.0, -0.5)
		n.add_child(m)
	camera.add_child(n)
	return n


## Whether unit `ent`, hit fatally or destroyed now, leaves a wreck. A jet's answer holds from its fatal hit on.
func leaves(ent: Dictionary) -> bool:
	if ent.player or not ent.get("node") is Node3D or ent.has("scenery") or not ent.get("drawn", true):
		return false
	var k := int(ent.klass)
	if k in GROUND or k in SHIPS:
		return true
	if not k in AIR:
		return false
	if not ent.has("parked"):
		var g = host.scene_ground(ent.node.position)
		ent.parked = (g != null and ent.node.position.y < g + PARKED_M and ent.vel.length() < TAXI_MS)
	return ent.parked


## Unit `ent` becomes a wreck: its model hidden, the burnt one in its place. Once per unit.
func wreck(ent: Dictionary) -> void:
	if ent.has("wreck"):
		return
	var t0 := Time.get_ticks_usec()
	_n += 1
	ent.wreck = _n
	var src: Node3D = ent.node
	src.visible = false
	ent.visible = false  # no sensor takes a wreck for a live unit; the damage and the scoring go on as before
	var water: bool = (host.terrain.surface_at(src.position) & host.terrain.SURFACE_WATER) != 0
	if ent.get("shoulder", false):
		_team(ent, src)
		return
	# By what the unit is, never by its size: its class, else its record's word; a site's parts are vehicles.
	var rec: Dictionary = Settings.load_json("res://data/db/units/%s.json" % ent.get("unit", ""))
	var kind := String(rec.get("wreck", "vehicle"))
	if int(ent.klass) in SHIPS or water:
		kind = "ship"
	elif int(ent.klass) in AIR:
		kind = "aircraft"
	var made: Dictionary = field.build(_surfaces(src), kind, hash(ent.key))
	if made.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made.arrays, [], made.lods)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat
	node.set_instance_shader_parameter("masonry", 1.0 if made.building else 0.0)
	host.add_child(node)
	node.transform = _frame(src)
	if int(ent.klass) in AIR:  # its fall's attitude goes: it stands on the ground
		node.basis = Basis(Vector3.UP, src.basis.get_euler().y)
	var lift := 0.0
	if not water and not made.building:
		lift = _lay(node, made.radius)
	var w := {"node": node, "ent": ent, "height": mesh.get_aabb().size.y, "basis": node.basis, "water": water}
	w["lift"] = lift
	w["kind"] = kind
	var burns: bool = not made.fires.is_empty()  # a strafe panel only falls
	w["light"] = OmniLight3D.new() if burns else null
	if burns:
		w.light.layers = NightLights.LAYER
		w.light.light_color = Color(1.0, 0.55, 0.2)
		w.light.omni_range = 12.0 + 3.0 * made.radius
		w.light.position.y = w.height + 1.0
		w.light.visible = false
		node.add_child(w.light)
	wrecks[_n] = w
	for id in field.add(_n, host.runtime.now, water, made.radius, made.fires):
		_remove(id)
	if not water:
		mark(node.position, 0.0, made.radius * (1.25 if made.building else 1.1) + 2.0, burns)
	cost_us = Time.get_ticks_usec() - t0


## Lays the wreck `node`, `radius` m its half length, along the slope under it; how far (m) it moved up.
func _lay(node: Node3D, radius: float) -> float:
	var yaw := Basis(Vector3.UP, node.basis.get_euler().y)
	var h := []
	for d: Vector3 in [yaw.x * 1.2, -yaw.x * 1.2, yaw.z * radius * 0.7, -yaw.z * radius * 0.7]:
		var g = host.scene_ground(node.position + d)
		if g == null:
			return 0.0
		h.append(float(g))
	var x := (yaw.x * 2.4 + Vector3(0, h[0] - h[1], 0)).normalized()
	var y := (yaw.z * radius * 1.4 + Vector3(0, h[2] - h[3], 0)).cross(x).normalized()
	node.basis = Basis(x, y, x.cross(y))
	var lift: float = (h[0] + h[1] + h[2] + h[3]) / 4.0 - node.position.y
	node.position.y += lift
	return lift


## A bomb of `kg` of explosive burst at `p` (the scene, on land): its crater, on a roof only soot.
func crater(p: Vector3, kg: float) -> void:
	mark(p, kg, 0.0)


## A mark on the ground at `p`: `kg`'s crater, or earth burnt `scorch` m round (without `burns` only covered by a wreck:
## nothing drawn, a crater there filled).
func mark(p: Vector3, kg: float, scorch: float, burns := true) -> void:
	var kind := 1 if (host.terrain.surface_at(p) & host.terrain.SURFACE_ANY_RUNWAY) != 0 else 0
	var g = host.scene_ground(p)
	if g != null:
		p.y = g
	if IafScenery.top(host.scene_to_world(p)) > 0.5:
		kind = 2
	if not burns:
		kind = 3
	field.mark(p, host.terrain.world_origin, kg, scorch, kind, host.runtime.now)
	var arrays: Array = field.marks_mesh(p, host.terrain.world_origin)
	if arrays[Mesh.ARRAY_VERTEX].is_empty():
		return
	if _marks == null:
		_marks = MeshInstance3D.new()
		_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_marks.material_override = _marks_mat
		host.add_child(_marks)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, MARKS_FORMAT)
	_marks.mesh = mesh
	_marks.position = p


## The wrecks, those burning and the ground's marks now (tests).
func counts() -> Vector3i:
	return field.counts(host.runtime.now)


## A shoulder-fired team: only the launcher is left, on scorched ground.
func _team(ent: Dictionary, src: Node3D) -> void:
	var tube: Node3D = src.find_child("launcher", true, false)
	if tube == null:  # the stand-in shape's
		tube = src.find_children("*", "MeshInstance3D", true, false).back()
	mark(src.position, 0.0, 2.5)
	if tube == null:
		return
	var node := tube.duplicate(0) as Node3D
	for c in node.get_children():
		c.free()  # the missile in the tube's mouth
	var frame := Node3D.new()
	host.add_child(frame)
	frame.transform = _frame(src)
	frame.add_child(node)
	# Level on the ground, a step from where the gunner knelt.
	node.transform = Transform3D(Basis(Vector3.UP, 0.9), Vector3.ZERO)
	var box := Gltf.model_aabb(frame)
	node.position = Vector3(0.6, 0.02, 0.4) - Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for m in frame.find_children("*", "MeshInstance3D", true, false):
		m.material_override = _mat
	wrecks[_n] = {
		"node": frame, "ent": ent, "height": 0.2, "basis": frame.basis, "water": false, "light": null, "lift": 0.0
	}
	for id in field.add(_n, host.runtime.now, false, 0.3, PackedVector3Array()):
		_remove(id)


## `n`'s place and heading without its scale.
static func _frame(n: Node3D) -> Transform3D:
	return Transform3D(n.basis.orthonormalized(), n.position)


## The drawn surfaces of `src` for IafWreck.build, in its unscaled frame, from the model's parse in memory (Gltf
## IMPORTED), which also holds the coarser triangle sets.
func _surfaces(src: Node3D) -> Array:
	var inv := (host.global_transform * _frame(src)).affine_inverse()
	var out := []
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh or mi.has_meta("plume") or not _kept(mi, src):
			continue
		var im = mi.mesh.get_meta(Gltf.IMPORTED).get_ref() if mi.mesh.has_meta(Gltf.IMPORTED) else null
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var a: Array = im.get_surface_arrays(s) if im is ImporterMesh else mi.mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			var lods := [ix if ix != null else PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))]
			if im is ImporterMesh:
				for k in im.get_surface_lod_count(s):
					lods.append(im.get_surface_lod_indices(s, k))
			var d := {"v": a[Mesh.ARRAY_VERTEX], "xf": inv * mi.global_transform, "lods": lods}
			if a[Mesh.ARRAY_NORMAL] != null:
				d.n = a[Mesh.ARRAY_NORMAL]
			var mat := ModelDetail.base_material(mi.get_active_material(s))
			d.colour = PAINT
			if mat is BaseMaterial3D and mat.albedo_texture == null:
				if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a < 0.9:
					continue  # glass
				d.colour = mat.albedo_color.srgb_to_linear()
			elif mat is BaseMaterial3D and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				d.net = true
			out.append(d)
	return out


## Whether `mi` is drawn as part of `src` (its own and its parents' visibility below it) and not of the crew or glass.
static func _kept(mi: Node, src: Node3D) -> bool:
	var n := mi
	while n != null and n != src:
		var name := String(n.name).to_lower()
		if n is Node3D and not n.visible or GONE.any(func(g): return name.begins_with(g)):
			return false
		n = n.get_parent()
	return true


func _remove(id: int) -> void:
	if wrecks.has(id):
		wrecks[id].node.queue_free()
		wrecks.erase(id)
	field.remove(id)


func _process(_delta: float) -> void:
	if host.runtime == null:
		return
	var now: float = host.runtime.now
	_marks_mat.set_shader_parameter("now", now)
	if wrecks.is_empty() or host.frozen:
		return
	var st: Dictionary = field.step(now)
	var night: bool = TimeOfDay.sun(host.time_of_day()).night
	for i in st.ids.size():
		var w: Dictionary = wrecks[st.ids[i]]
		var l: PackedFloat32Array = st.looks.slice(i * 6, i * 6 + 6)  # flames, smoke, heat, glow, sunk, list
		var node: Node3D = w.node
		if l[4] >= 1.0:
			_remove(st.ids[i])
			continue
		if is_instance_valid(w.ent.node):  # stood again as the finer ground loads
			node.position = w.ent.node.position + Vector3(0.0, w.lift - l[4] * w.height * 1.3, 0.0)
		if w.water:
			node.basis = w.basis * Basis(Vector3.BACK, l[5])
		if node is MeshInstance3D:
			node.set_instance_shader_parameter("heat", l[2])
			node.set_instance_shader_parameter("glow", l[3])
		if w.light != null:
			w.light.visible = night and l[0] > 0.0
			w.light.light_energy = 5.0 * l[3]
	for i in st.of.size():
		var id: int = st.of[i]
		if wrecks.has(id):
			var s: PackedFloat32Array = st.shape.slice(i * 6, i * 6 + 6)  # life, widths, grey, alpha, flame
			var at: Vector3 = wrecks[id].node.transform * st.at[i]
			host.effects.burn(at, st.vel[i], s[0], s[1], s[2], s[3], s[4], s[5] > 0.5)
