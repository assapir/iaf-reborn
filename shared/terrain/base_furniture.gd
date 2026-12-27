# What stands on the nearest base (Modern IAF's airbases.json `furniture`, iaf-sim airbases from
# modern-iaf/data/furniture/<icao>.json; modern-iaf/docs/base-furniture.md): hardened aircraft shelters, hangars,
# buildings, the tower, a sunshade, the fence, ramp vehicles and parked jets. Our own simple shapes in vertex colours
# (no model download), one MultiMesh per kind so the whole base is a dozen draw calls; the parked jets are the flying
# jet's model merged into one surface. Rendering only: the flight model does not collide with them.
extends RefCounted

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

const Gltf := preload("res://shared/util/gltf.gd")
const TailNumber := preload("res://shared/aircraft/tail_number.gd")

## A shelter's arch: its height over its width (a TAB-VEE: 22 m wide, about 8.5 m high; inferred for the IAF's).
const ARCH_RISE := 0.4
const ARCH_STEPS := 24
## The liner's straight side walls under its arch: their height over the width (Ramon's and Uvda's shelters: precast
## wall panels under a cast arch, modern-iaf/docs/base-furniture.md section 5).
const WALL_RISE := 0.15
## The earth over a shelter (m): over its crown (a buried shell, as Ramon's and Uvda's); at the ground it ends at the
## footprint's sides, so shelters standing side by side keep their earth out of each other.
const COVER := 1.5
## The back wall's thickness and its exhaust opening, to one side (m, inferred from the photos).
const BACK := 1.0
## The earth's slope behind the back wall: metres back per metre down.
const SLOPE := 0.8
const EXHAUST_W := 3.5
const EXHAUST_H := 4.0
## The red and white hatched band across the floor inside the door: its depth and a stripe's width (m, inferred).
const HATCH := 3.0
const STRIPE := 0.5
## A shelter (m, inferred): the liner's inset from the footprint's sides, the headwall's thickness, the door's opening
## as a share of the width, a door leaf's thickness, the liner's rib, a lamp row's spacing.
const SHELL := 0.9
const HEADWALL := 1.2
const DOOR_W := 0.64
const LEAF_T := 1.4
const RIB := 0.6
const LAMP_EVERY := 5.0
## The floor's markings (m, inferred): the lead-in line past the door, the nose wheel's stop bar ahead of the middle.
const LEAD_OUT := 12.0
const NOSE_STOP := 4.5
## The equipment by the walls: the arch's height it needs (m) and its least distance from the middle (the wing tips).
const KIT_ROOM := 2.6
const KIT_CLEAR := 5.3
## The door: its least half width (an F-15I's wing tip, 6.5 m, inside the liner allows), the least height under its
## head (an F-16's or F-35's fin, about 5.1 m, with room); a door lower than that has no head: it follows the arch.
const DOOR_HALF_MIN := 6.9
const DOOR_HEAD_MIN := 5.8
## The inside drawn out to (m, from the middle of all the shelters of its size: a start shelter is up to 2.3 km
## from it); its lights, two under each roof, drawn within LAMP_FADE of the camera (m).
const INSIDE_FAR := NEAR
const LAMP_FADE := 90.0
const LAMP_ENERGY := 2.0
## Heights (m, inferred): a hangar's eaves and ridge, a building's roof, the sunshade's roof, the fence.
const HANGAR_EAVES := 10.0
const HANGAR_RIDGE := 13.0
const BUILDING_H := 6.0
const SHADE_H := 5.5
const SHADE_BAY := 15.0
const FENCE_H := 2.4
const FENCE_POST := 6.0
## Drawn out to (m): the buildings from the air, the jets and vehicles near the ground, the fence close by.
const FAR := 15000.0
const NEAR := 4000.0
const FENCE_FAR := 2500.0
## The ramp vehicles.
const SMALL := ["gpu", "fuel_truck", "extinguisher", "tug"]
## A parked jet's kind is its aircraft definition's id (shared/extra/planes/<kind>/airframe.json).
const PLANES := "res://shared/extra/planes/%s/"
## The tower's roof over the cab (m, inferred).
const TOWER_TOP := 20.6
## A parked jet's triangles at most (about; the simplified model's).
const JET_TRIS := 6000

const CONCRETE := Color(0.72, 0.69, 0.63)
## The shelters' concrete, sand-coloured (as Uvda's: modern-iaf/docs/base-furniture.md section 5).
const SAND := Color(0.8, 0.72, 0.6)
## The earth over the shelters (as the desert ground round them).
const EARTH := Color(0.5, 0.36, 0.2)
const SHADOW := Color(0.16, 0.15, 0.14)
const WALL := Color(0.83, 0.79, 0.70)
const ROOF := Color(0.62, 0.62, 0.60)
const DOOR := Color(0.42, 0.44, 0.45)
const GLASS := Color(0.12, 0.18, 0.22)
const STEEL := Color(0.55, 0.56, 0.55)
## An arresting cable's diameter and its middle's height over the runway (m, inferred: a 1.25 in pendant on rubber
## supports).
const CABLE_D := 0.032
const CABLE_UP := 0.05
const CABLE_STEP := 2.0  # the longest piece of a drawn cable (m): each follows the ground (cable_pieces)
const OLIVE := Color(0.33, 0.36, 0.24)
const YELLOW := Color(0.78, 0.62, 0.12)
const RED := Color(0.62, 0.08, 0.06)
## The liner: dark steel (Uvda's, Nevatim's: modern-iaf/docs/base-furniture.md section 5).
const LINER := Color(0.09, 0.09, 0.085)
const FLOOR := Color(0.6, 0.6, 0.58)
const WHITE := Color(0.86, 0.86, 0.83)
## A lit surface (_shelter_material: an alpha under 0.25 is emissive).
const LAMP := Color(1.0, 0.96, 0.86, 0.0)
const SHELTER_SHADER := """
shader_type spatial;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	EMISSION = COLOR.a < 0.25 ? COLOR.rgb * 3.0 : vec3(0.0);
}
"""

static var _jet_meshes := {}
static var _jet_frames := {}  # kind -> the flying model's frame in its parked mesh's (_jet)
static var _shelter_meshes := {}  # _shelter_kind() -> [shell, inside] (_shelter)
static var _shelter_mat: ShaderMaterial


## The runways' arresting cables of base `b` (airbases.json runways' `cables`) as furniture rows: each its middle and
## its two `ends`, at the runway's edges.
static func cables(b: Dictionary) -> Array:
	var out := []
	for r: Dictionary in b.get("runways", []):
		for c: Array in r.get("cables", []):
			var mid := [(float(c[0][0]) + float(c[1][0])) / 2.0, (float(c[0][1]) + float(c[1][1])) / 2.0]
			out.append({"kind": "arresting_cable", "at": mid, "ends": c})
	return out


## The cable between `ends` (engine points) as transforms of its unit mesh, end to end along the ground `terrain`
## answers (height_at()), CABLE_STEP long at most; null while the ground under any of it is loading.
static func cable_pieces(ends: Array, o: Vector2, terrain: Object) -> Variant:
	var a := _scene(ends[0], o)
	var b := _scene(ends[1], o)
	var n := ceili(a.distance_to(b) / CABLE_STEP)
	var pts := PackedVector3Array()
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var h = terrain.height_at(p)
		if h == null:
			return null
		pts.append(Vector3(p.x, float(h), p.z))
	var out := []
	for i in n:
		var x := pts[i + 1] - pts[i]
		out.append(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized()), (pts[i] + pts[i + 1]) / 2.0))
	return out


## The base's furniture but the fence (fence()) under one node, or null while the ground under any of it is still
## loading. `o`: the world origin (engine metres), `terrain` answers height_at(), `base` the base's ICAO (the parked
## jets' tail numbers). One kind a call, added to `root` (the node of the call before, null at first): the whole base
## at once took 1.3 s of one frame on the Iris Xe laptop (docs/rendering.md §1.6); the node has the meta DONE once all
## are in.
static func build(items: Array, o: Vector2, terrain: Node, base := "", root: Node3D = null) -> Node3D:
	var tails: Array = root.get_meta(TAILS, []) if root != null else []
	if not tails.is_empty():
		_tail_number.callv(tails.pop_front())
		return root
	var placed := {}
	for f: Dictionary in items:
		if f.has("line"):
			continue
		if _is_jet(String(f.kind)):
			_jet_ready(String(f.kind))  # made on a worker thread meanwhile (make_ahead's start)
		var at := _scene(f.at, o)
		var h = terrain.height_at(at)
		if h == null:
			return null
		var kind := String(f.kind)
		if kind == "arresting_cable":
			var pieces = cable_pieces(f.ends, o, terrain)
			if pieces == null:
				return null
			placed[kind] = placed.get(kind, []) + pieces
			continue
		var a := deg_to_rad(float(f.heading))
		var s: Array = f.get("size", [1.0, 1.0])
		var size := Vector3(float(s[1]), 1.0, float(s[0]))  # across, up, along the heading
		match kind:
			"shelter":
				# Built at its size in metres (_shelter), one mesh per size: the doors, lamps and markings unstretched.
				kind = _shelter_kind(s)
				size = Vector3.ONE
			"hangar", "building", "tower", "sunshade":
				pass
			_:
				size = Vector3.ONE
		# Local +Z along the grid heading: Godot (sin, 0, −cos) (as the taxiway signs).
		var b := Basis.from_euler(Vector3(0, atan2(sin(a), -cos(a)), 0)) * Basis.from_scale(size)
		if not placed.has(kind):
			placed[kind] = []
		placed[kind].append(Transform3D(b, Vector3(at.x, float(h), at.z)))
	if root == null:
		root = Node3D.new()
		root.name = "BaseFurniture"
		return root
	var built: Dictionary = root.get_meta(BUILT, {})
	root.set_meta(BUILT, built)
	var later := false
	for kind: String in placed:
		if built.has(kind):
			continue
		if _is_jet(kind) and not _jet_ready(kind):
			later = true  # built in a later call
			continue
		if kind.begins_with("shelter ") and not _shelter_ready(kind):
			later = true
			continue
		built[kind] = true
		if kind.begins_with("shelter "):
			_shelters(root, kind, placed[kind])
			return root
		var mesh := _mesh(kind)
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = placed[kind].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, placed[kind][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = kind
		mmi.multimesh = mm
		mmi.material_override = _material()
		mmi.visibility_range_end = NEAR if _is_jet(kind) or kind in SMALL else FAR
		if _is_jet(kind):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # in the shelters' shade
			root.set_meta(TAILS, placed[kind].map(func(xf): return [mmi, kind, xf, o, base]))
		root.add_child(mmi)
		return root
	if not later:
		root.set_meta(DONE, true)
	return root


const DONE := "done"
const BUILT := "built"  # the kinds in
const TAILS := "tails"  # the parked jets still without their tail number, one a call (_tail_number's arguments)


## The fence along `line` (a furniture row's engine points), or null while the ground under any point is loading and
## while a worker thread makes its mesh (0.25 s for Ramon's 5,000 posts; headless at once: Gltf.ahead says why).
static func fence(line: Array, o: Vector2, terrain: Node) -> MeshInstance3D:
	if _fence_task >= 0:
		if not WorkerThreadPool.is_task_completed(_fence_task):
			return null
		_finish_fence()
		var mesh := _fence_made
		_fence_made = null
		if _fence_for == [line, o]:
			return _fence_node(mesh)
	var pts := PackedVector3Array()
	for p in line:
		var q := _scene(p, o)
		var h = terrain.height_at(q)
		if h == null:
			return null
		pts.append(Vector3(q.x, float(h), q.z))
	if pts.size() < 2:
		return null
	if not Gltf.ahead:
		return _fence_node(_fence(pts))
	_fence_for = [line, o]
	_fence_task = WorkerThreadPool.add_task(func(): _fence_made = _fence(pts), false, "fence")
	return null


## fence()'s task (-1: none), the line and origin it is for, and its mesh.
static var _fence_task := -1
static var _fence_for := []
static var _fence_made: ArrayMesh


static func _finish_fence() -> void:
	if _fence_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_fence_task)
		_fence_task = -1


## A parked jet's own tail number (TailNumber, docs/aircraft-models.md §1.6): the next of the flight's (or of the
## base's own list), so no two on the base and none of the flying jets show the same; kept by its place (`o` the world
## origin) when the base's furniture is built again.
static func _tail_number(parent: Node3D, kind: String, xf: Transform3D, o: Vector2, base: String) -> void:
	var model := jet_model(kind)
	var jet := Node3D.new()
	jet.transform = xf * _jet_frames[kind]
	var id := "%.0f %.0f" % [xf.origin.x + o.x, o.y - xf.origin.z]
	TailNumber.mark(jet, model, TailNumber.next(model, id, base))
	if jet.get_child_count() > 0:
		parent.add_child(jet)
	else:
		jet.free()


static func _is_jet(kind: String) -> bool:
	if not _jets.has(kind):
		_jets[kind] = FileAccess.file_exists(Settings.readable(PLANES % kind + "airframe.json"))
	return _jets[kind]


static var _jets := {}  # kind -> whether it is a jet (_is_jet)


## Starts making the parked jets and the shelters among `items` (a base's furniture) on worker threads: the flight's
## start, chosen in the mission screens (terrain_preload.gd), so the build finds them made.
static func make_ahead(items: Array) -> void:
	for f: Dictionary in items:
		if f.has("kind") and _is_jet(String(f.kind)):
			_jet_ready(String(f.kind))
		elif f.get("kind") == "shelter":
			_shelter_ready(_shelter_kind(f.size))


## The furniture kind of a shelter of `size` [length, width] (m): one mesh per size.
static func _shelter_kind(size: Array) -> String:
	return "shelter %d %d" % [roundi(float(size[0])), roundi(float(size[1]))]


## Whether the meshes of shelter `kind` (_shelter_kind()) are made; starts making them on a worker thread the first time
## (50 ms of a frame each on the Iris Xe laptop; headless at once: Gltf.ahead says why).
static func _shelter_ready(kind: String) -> bool:
	if _shelter_meshes.has(kind):
		return true
	if not _shelter_jobs.has(kind):
		var lw := kind.split(" ")
		var out := []
		var task := func(): out.append_array(_shelter(float(lw[1]), float(lw[2])))
		if not Gltf.ahead:
			task.call()
			_shelter_meshes[kind] = out
			return true
		_shelter_jobs[kind] = [WorkerThreadPool.add_task(task, false, "shelter"), out]
	var job: Array = _shelter_jobs[kind]
	if not WorkerThreadPool.is_task_completed(job[0]):
		return false
	WorkerThreadPool.wait_for_task_completion(job[0])
	_shelter_meshes[kind] = job[1]
	_shelter_jobs.erase(kind)
	return true


static var _shelter_jobs := {}  # _shelter_kind() -> [task id, its meshes once done]


## The night lights the furniture carries (airbase_lights.gd): [engine point, metres above the ground, colour]. A
## lamp over each shelter's door, a red obstruction light on the tower and on each hangar's ridge (inferred).
static func lights(b: Dictionary) -> Array:
	var out := []
	for f: Dictionary in b.get("furniture", []):
		if not f.has("size"):
			continue
		var a := deg_to_rad(float(f.heading))
		var d := Vector2(sin(a), cos(a))
		var at := Vector2(f.at[0], f.at[1])
		match String(f.kind):
			"shelter":
				var w := float(f.size[1])
				out.append([at + d * float(f.size[0]) * 0.5, w * ARCH_RISE + 0.5, Color(1.0, 0.66, 0.32)])
			"hangar":
				out.append([at, HANGAR_RIDGE + 0.5, Color(1.0, 0.12, 0.06)])
			"tower":
				out.append([at, TOWER_TOP + 0.5, Color(1.0, 0.12, 0.06)])
	return out


## The shelters of one size (`key` "shelter <length> <width>") at transforms `at`: their shells and their insides as
## a MultiMesh each under the node "shelter", the inside's two lamps each.
static func _shelters(root: Node3D, key: String, at: Array) -> void:
	var lw := key.split(" ")
	var l := float(lw[1])
	var w := float(lw[2])
	var group := root.get_node_or_null("shelter")
	if group == null:
		group = Node3D.new()
		group.name = "shelter"
		root.add_child(group)
	var meshes: Array = _shelter_meshes[key]
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = at.size()
		for i in at.size():
			mm.set_instance_transform(i, at[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s %d %d" % [["shell", "inside"][k], l, w]
		mmi.multimesh = mm
		mmi.material_override = _shelter_material()
		mmi.visibility_range_end = FAR if k == 0 else INSIDE_FAR
		if k == 1:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(mmi)
	# Shadowless, so each lamp's reach stays inside the shell (none reaches the ground beside the walls).
	for xf: Transform3D in at:
		for dz in [-0.25, 0.25]:
			var lamp := OmniLight3D.new()
			lamp.layers = preload("res://shared/terrain/night_lights.gd").LAYER
			lamp.position = xf * Vector3(0, w * ARCH_RISE * 0.75, l * dz)
			lamp.omni_range = w * 0.55
			lamp.light_energy = LAMP_ENERGY
			lamp.light_color = Color(1.0, 0.95, 0.86)
			lamp.light_specular = 0.2
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = LAMP_FADE
			lamp.distance_fade_length = 20.0
			group.add_child(lamp)


static func _shelter_material() -> ShaderMaterial:
	if _shelter_mat == null:
		_shelter_mat = ShaderMaterial.new()
		_shelter_mat.shader = ShaderWarmup.shader(SHELTER_SHADER)
	return _shelter_mat


static func _scene(p: Array, o: Vector2) -> Vector3:
	return Vector3(float(p[0]) - o.x, 0.0, -(float(p[1]) - o.y))


static func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	return m


## Kind → its mesh: unit shapes scaled by each row's footprint, the tower, the sunshade and the vehicles at size.
static func _mesh(kind: String) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"hangar":
			# Unit footprint: 1 × 1, walls to the eaves, a low gable along the length, doors in the +Z end.
			_box(st, Vector3(0, HANGAR_EAVES / 2 - 0.5, 0), Vector3(1, HANGAR_EAVES + 1, 1), WALL)
			_gable(st, HANGAR_EAVES, HANGAR_RIDGE)
			_box(st, Vector3(0, HANGAR_EAVES * 0.4, 0.5), Vector3(0.8, HANGAR_EAVES * 0.8, 0.02), DOOR)
		"building":
			_box(st, Vector3(0, BUILDING_H / 2 - 0.5, 0), Vector3(1, BUILDING_H + 1, 1), WALL)
			_box(st, Vector3(0, BUILDING_H + 0.15, 0), Vector3(1.02, 0.3, 1.02), ROOF)
		"tower":
			# On a unit footprint (the row's 20 × 12 m): the low building, the shaft and the glass cab (inferred).
			_box(st, Vector3(0, 3.5, 0), Vector3(1, 8, 1), WALL)
			_box(st, Vector3(0, 12, 0.2), Vector3(0.25, 10, 0.35), WALL)
			_box(st, Vector3(0, 18.5, 0.2), Vector3(0.36, 3, 0.6), GLASS)
			_box(st, Vector3(0, TOWER_TOP - 0.3, 0.2), Vector3(0.4, 0.6, 0.66), ROOF)
		"sunshade":
			# A unit length of roof on posts: a post pair every SHADE_BAY m along it (the row is about 25 bays).
			_box(st, Vector3(0, SHADE_H, 0), Vector3(1, 0.4, 1), ROOF)
			var n := 25
			for i in n + 1:
				for x in [-0.45, 0.45]:
					_box(st, Vector3(x, SHADE_H / 2, -0.5 + float(i) / n), Vector3(0.02, SHADE_H, 0.01), STEEL)
		"arresting_cable":
			# A unit length of it (cable_pieces), the pendant lifted off the runway on its rubber supports (inferred: a
			# 1.25 in steel cable about 5 cm up).
			_box(st, Vector3(0, CABLE_UP, 0), Vector3(1, CABLE_D, CABLE_D), SHADOW)
		"gpu":
			_box(st, Vector3(0, 0.75, 0), Vector3(1.4, 1.1, 2.4), YELLOW)
			_wheels(st, 1.4, 2.4)
		"fuel_truck":
			_box(st, Vector3(0, 1.6, 2.6), Vector3(2.4, 2.4, 2.0), OLIVE)
			_box(st, Vector3(0, 0.85, 2.0), Vector3(2.4, 0.9, 3.2), OLIVE)
			_box(st, Vector3(0, 2.2, 3.55), Vector3(2.2, 0.7, 0.05), GLASS)
			_box(st, Vector3(0, 1.9, -1.4), Vector3(2.4, 2.2, 6.0), OLIVE)
			_box(st, Vector3(0, 0.6, 0), Vector3(2.3, 0.4, 8.8), SHADOW)
			_wheels(st, 2.3, 7.0)
		"extinguisher":
			_box(st, Vector3(0, 0.75, 0), Vector3(0.6, 1.1, 0.9), RED)
			_wheels(st, 0.6, 0.6)
		"tug":
			_box(st, Vector3(0, 0.7, 0), Vector3(2.0, 0.9, 3.6), YELLOW)
			_box(st, Vector3(0, 1.6, -0.9), Vector3(1.2, 1.0, 1.2), GLASS)
			_wheels(st, 2.0, 2.6)
		_:
			if _is_jet(kind):
				return _jet(kind)
			return null
	return st.commit()


## A shelter of length `l` and width `w` (m) as [the shell, the inside]: the shell (seen from the air) is the earth
## over a buried arch, a flat headwall across the front with the door's opening, its two concrete leaves slid open to
## the sides on their rails under a track beam, a lamp over the door, and a back wall with an exhaust opening to one
## side (Ramon's and Uvda's shelters: modern-iaf/docs/base-furniture.md section 5); the inside (seen near) is the
## ribbed steel liner on its straight side walls, its hanging lamps, the floor, its markings and the ground equipment
## by the walls. On a worker thread (_shelter_ready).
static func _shelter(l: float, w: float) -> Array:
	var h := w * ARCH_RISE
	var ai := w / 2 - SHELL
	var hi := h - SHELL
	var wi := w * WALL_RISE  # the liner's side walls' height
	var ea := w / 2  # the earth's half width at the ground
	var eh := h + COVER  # its crown
	var zb := -l / 2  # the back wall's inner face
	var zr := zb - BACK  # its outer face
	var zf := l / 2  # the headwall's face
	var zw := zf - HEADWALL  # the headwall's inner face
	var d := HEADWALL / 2
	# The door: as wide as DOOR_W of the shelter, as high as the liner allows at its sides.
	var ow := minf(maxf(w * DOOR_W / 2, DOOR_HALF_MIN), ai - 0.4)  # half the opening
	var jh := _arch(ow, ai, hi, wi)  # the liner's height at the opening's sides
	var head := jh - 0.3 >= DOOR_HEAD_MIN
	var oh := jh - 0.3 if head else jh  # the opening's sides' height
	var lw := ow + 0.6  # a leaf's width
	var reach := ow + lw
	var fa := maxf(ea, reach + 0.35)  # the headwall's half width, over both leaves' pockets
	var ft := eh + 0.3  # its flat top
	# The exhaust opening through the back wall, right of the middle as seen from the door.
	var ex0 := ai * 0.2
	var ex1 := minf(ex0 + EXHAUST_W, ai - 0.8)
	var exh := minf(EXHAUST_H, _arch(ex1, ai, hi, wi) - 0.4)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The earth: from a metre under the ground (the pad's edge) over the crown, from the back wall to the headwall.
	for i in ARCH_STEPS:
		var t0 := PI * i / ARCH_STEPS
		var t1 := PI * (i + 1) / ARCH_STEPS
		var p0 := Vector3(ea * cos(t0), _earth(ea * cos(t0), ea, eh), 0)
		var p1 := Vector3(ea * cos(t1), _earth(ea * cos(t1), ea, eh), 0)
		var n0 := _earth_normal(ea * cos(t0), ea, eh)
		var n1 := _earth_normal(ea * cos(t1), ea, eh)
		var c0 := EARTH * (0.9 + 0.1 * sin(t0))
		var c1 := EARTH * (0.9 + 0.1 * sin(t1))
		_quad4(
			st,
			[p0 + Vector3(0, 0, zr), p1 + Vector3(0, 0, zr), p1 + Vector3(0, 0, zw), p0 + Vector3(0, 0, zw)],
			[n0, n1, n1, n0],
			[c0, c1, c1, c0]
		)
	# The back: the earth sloping down to the ground behind, cut by the exhaust's outlet: a concrete face between two
	# wing walls; the back wall's inner face to the liner, the exhaust opening's sides and head.
	var px0 := ex0 - 1.0
	var px1 := ex1 + 1.0
	var xb := []
	for k in ARCH_STEPS * 2 + 1:
		xb.append(-ea + 2 * ea * k / (ARCH_STEPS * 2))
	xb.append_array([-ai, ai, ex0, ex1, px0, px1])
	xb.sort()
	for k in xb.size() - 1:
		var x0: float = xb[k]
		var x1: float = xb[k + 1]
		if x1 - x0 < 0.01:
			continue
		var y := exh if x0 >= ex0 - 0.001 and x1 <= ex1 + 0.001 else -1.0
		var t0 := _earth(x0, ea, eh)
		var t1 := _earth(x1, ea, eh)
		var e0 := Vector3(x0, t0, zr)
		var e1 := Vector3(x1, t1, zr)
		if x0 >= px0 - 0.001 and x1 <= px1 + 0.001:
			_quad(st, Vector3(x1, y, zr), Vector3(x0, y, zr), e0, e1, Vector3.FORWARD, SAND * 0.9)
		else:
			var g0 := Vector3(x0, -1.0, zr - SLOPE * (t0 + 1.0))
			var g1 := Vector3(x1, -1.0, zr - SLOPE * (t1 + 1.0))
			var n := (e1 - g0).cross(g1 - e0).normalized()
			_quad(st, g1, g0, e0, e1, n if n.y > 0 else -n, EARTH * 0.85)
		if x0 >= -ai - 0.001 and x1 <= ai + 0.001:
			var y0 := maxf(y, 0.0)
			var u0 := _arch(x0, ai, hi, wi)
			var u1 := _arch(x1, ai, hi, wi)
			_quad(
				st,
				Vector3(x0, y0, zb),
				Vector3(x1, y0, zb),
				Vector3(x1, u1, zb),
				Vector3(x0, u0, zb),
				Vector3.BACK,
				SAND * 0.72
			)
	for px in [px0, px1]:
		var top := _earth(px, ea, eh)
		var lo := Vector3(px, -1.0, zr)
		var peak := Vector3(px, top, zr)
		var foot := Vector3(px, -1.0, zr - SLOPE * (top + 1.0))
		if px == px0:
			_tri(st, foot, peak, lo, Vector3.RIGHT, SAND * 0.8)
		else:
			_tri(st, lo, peak, foot, Vector3.LEFT, SAND * 0.8)
	var b := BACK / 2
	_face(st, Vector3(ex0, exh / 2, zb - b), Vector3(0, exh / 2, 0), Vector3(0, 0, b), SAND * 0.6)
	_face(st, Vector3(ex1, exh / 2, zb - b), Vector3(0, 0, b), Vector3(0, exh / 2, 0), SAND * 0.6)
	_face(st, Vector3((ex0 + ex1) / 2, exh, zb - b), Vector3((ex1 - ex0) / 2, 0, 0), Vector3(0, 0, b), SAND * 0.5)
	# The headwall: flat, from the ground to its top, over the earth and both leaves' pockets; its faces beside the
	# opening and over it (the inner one the liner's colour where it shows inside), its ends, its coping, the opening's
	# sides and head.
	var xs := []
	for k in ARCH_STEPS * 2 + 1:
		xs.append(-fa + 2 * fa * k / (ARCH_STEPS * 2))
	xs.append_array([-ow, ow, -ai, ai])
	xs.sort()
	for k in xs.size() - 1:
		var x0: float = xs[k]
		var x1: float = xs[k + 1]
		if x1 - x0 < 0.01:
			continue
		var door := x0 >= -ow - 0.001 and x1 <= ow + 0.001
		var y0 := oh if door else 0.0
		var y1 := y0
		if door and not head:
			y0 = _arch(x0, ai, hi, wi)
			y1 = _arch(x1, ai, hi, wi)
		_quad(
			st, Vector3(x0, y0, zf), Vector3(x1, y1, zf), Vector3(x1, ft, zf), Vector3(x0, ft, zf), Vector3.BACK, SAND
		)
		var col := LINER if x0 >= -ai - 0.001 and x1 <= ai + 0.001 else SAND * 0.85
		_quad(
			st, Vector3(x1, y1, zw), Vector3(x0, y0, zw), Vector3(x0, ft, zw), Vector3(x1, ft, zw), Vector3.FORWARD, col
		)
	_face(st, Vector3(fa, ft / 2, zf - d), Vector3(0, ft / 2, 0), Vector3(0, 0, d), SAND * 0.85)
	_face(st, Vector3(-fa, ft / 2, zf - d), Vector3(0, 0, d), Vector3(0, ft / 2, 0), SAND * 0.85)
	_box(st, Vector3(0, ft + 0.2, zf - d + 0.1), Vector3(fa * 2 + 0.3, 0.4, HEADWALL + 0.5), SAND * 0.8)
	_face(st, Vector3(ow, oh / 2, zf - d), Vector3(0, 0, d), Vector3(0, oh / 2, 0), SAND * 0.8)
	_face(st, Vector3(-ow, oh / 2, zf - d), Vector3(0, oh / 2, 0), Vector3(0, 0, d), SAND * 0.8)
	if head:
		_face(st, Vector3(0, oh, zf - d), Vector3(ow, 0, 0), Vector3(0, 0, d), SAND * 0.7)
	# The two concrete leaves slid open beside the opening, each before its pocket in the headwall, the track beam over
	# both, the rails in the ground (as Uvda's shelters: modern-iaf/docs/base-furniture.md section 5).
	var lz := zf + 0.2 + LEAF_T / 2
	for sx in [-1.0, 1.0]:
		var cx: float = sx * (ow + lw / 2)
		_box(st, Vector3(cx, (oh + 0.5) / 2, lz), Vector3(lw, oh + 0.5, LEAF_T), SAND * 0.93)
		_box(st, Vector3(cx, (oh + 0.5) / 2, lz + LEAF_T / 2 + 0.03), Vector3(0.12, oh + 0.5, 0.06), SAND * 0.7)
		if not head:  # the beam over the leaf only: the opening's top is the arch
			_box(st, Vector3(cx, oh + 0.9, lz), Vector3(lw + 0.7, 0.8, LEAF_T + 0.2), SAND * 0.85)
	if head:
		_box(st, Vector3(0, oh + 0.9, lz), Vector3(reach * 2 + 0.7, 0.8, LEAF_T + 0.2), SAND * 0.85)
		_box(st, Vector3(0, oh + 0.45, lz), Vector3(reach * 2 + 0.7, 0.1, 0.3), STEEL * 0.5)
	for dz in [-0.35, 0.35]:
		_box(st, Vector3(0, 0.02, lz + dz), Vector3(reach * 2 + 0.7, 0.04, 0.1), STEEL * 0.5)
	# The lamp over the door (lit at night: lights()).
	_box(st, Vector3(0, h + 0.5, zf + 0.2), Vector3(0.9, 0.3, 0.4), LAMP)
	var shell := st.commit()
	# The inside: the liner's ribs over its walls and arch (each other one turned a little, as corrugated steel), the
	# floor, the markings.
	var ins := SurfaceTool.new()
	ins.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[Vector3(ai, 0, 0), Vector3.LEFT]]  # the liner's section: [point, its normal (inward)]
	for i in ARCH_STEPS + 1:
		var t := PI * i / ARCH_STEPS
		prof.append(
			[
				Vector3(ai * cos(t), _arch(ai * cos(t), ai, hi, wi), 0),
				-Vector3(cos(t) / ai, sin(t) / (hi - wi), 0).normalized()
			]
		)
	prof.append([Vector3(-ai, 0, 0), Vector3.RIGHT])
	var zl := zw if head else zf  # a door with no head: the liner runs on under the headwall's arch
	var ribs := maxi(1, roundi((zl - zb) / RIB))
	for j in ribs:
		var z0 := zb + (zl - zb) * j / ribs
		var z1 := zb + (zl - zb) * (j + 1) / ribs
		var tilt := Vector3(0, 0, 0.35 if j % 2 == 0 else -0.35)
		var c := LINER * (1.0 if j % 2 == 0 else 0.9)
		for i in prof.size() - 1:
			var p0: Vector3 = prof[i][0]
			var p1: Vector3 = prof[i + 1][0]
			var n0: Vector3 = (prof[i][1] + tilt).normalized()
			var n1: Vector3 = (prof[i + 1][1] + tilt).normalized()
			_quad4(
				ins,
				[p1 + Vector3(0, 0, z0), p0 + Vector3(0, 0, z0), p0 + Vector3(0, 0, z1), p1 + Vector3(0, 0, z1)],
				[n1, n0, n0, n1],
				[c, c, c, c]
			)
	_face(ins, Vector3(0, 0.04, (zb + zw) / 2), Vector3(0, 0, (zw - zb) / 2), Vector3(ai, 0, 0), FLOOR)
	_face(ins, Vector3(0, 0.04, zf - d), Vector3(0, 0, d), Vector3(ow, 0, 0), FLOOR)
	# The red and white hatched band inside the door, the lead-in line from the back out over the door's apron, the
	# nose wheel's stop bar, the wing tips' lane.
	var hb := ai - 0.3
	var hz := zw - 0.5 - HATCH
	_face(ins, Vector3(0, 0.05, hz + HATCH / 2), Vector3(0, 0, HATCH / 2), Vector3(hb, 0, 0), WHITE)
	var sx0 := -hb
	while sx0 + HATCH + STRIPE <= hb:
		var p := Vector3(sx0, 0.06, hz)
		var q := Vector3(sx0 + HATCH, 0.06, hz + HATCH)
		_quad(ins, p, q, q + Vector3(STRIPE, 0, 0), p + Vector3(STRIPE, 0, 0), Vector3.UP, RED)
		sx0 += STRIPE * 2
	var lead := (zb + 1.5 + zf + LEAD_OUT) / 2
	_face(ins, Vector3(0, 0.07, lead), Vector3(0, 0, (zf + LEAD_OUT - zb - 1.5) / 2), Vector3(0.08, 0, 0), YELLOW)
	_face(ins, Vector3(0, 0.07, NOSE_STOP), Vector3(0, 0, 0.15), Vector3(1.0, 0, 0), YELLOW)
	for sx in [-1.0, 1.0]:
		_face(
			ins,
			Vector3(sx * ow, 0.07, (zb + 1.0 + hz) / 2),
			Vector3(0, 0, (hz - zb - 1.0) / 2),
			Vector3(0.06, 0, 0),
			WHITE
		)
	# The lamps: two rows hanging under the roof, each a shade on its cord, lit beneath.
	var z := zb + 3.0
	while z < zw - 2.0:
		for t in [PI / 3, PI * 2 / 3]:
			var x := ai * cos(t) * 0.97
			var y := _arch(ai * cos(t), ai, hi, wi)
			_box(ins, Vector3(x, y - 0.5, z), Vector3(0.04, 1.0, 0.04), SHADOW)
			_box(ins, Vector3(x, y - 1.15, z), Vector3(0.6, 0.3, 0.6), STEEL * 0.6)
			_box(ins, Vector3(x, y - 1.32, z), Vector3(0.5, 0.04, 0.5), LAMP)
		z += LAMP_EVERY
	_kit(ins, ai, hi, wi, zb, zw, ow)
	var inside := ins.commit()
	return [shell, inside]


## The earth's height at `x` over a shelter of half width `a`, its crown `h`: from a metre under the ground at the
## footprint's sides, steep there and full over the liner (a cube superellipse).
static func _earth(x: float, a: float, h: float) -> float:
	return -1.0 + (h + 1.0) * pow(maxf(0.0, 1.0 - pow(absf(x) / a, 3)), 1.0 / 3.0)


## The earth's outward normal at `x` (from its slope over a few centimetres; level at the crown).
static func _earth_normal(x: float, a: float, h: float) -> Vector3:
	var x0 := clampf(x - 0.05, -a, a)
	var x1 := clampf(x + 0.05, -a, a)
	var t := Vector3(x1 - x0, _earth(x1, a, h) - _earth(x0, a, h), 0)
	return Vector3(-t.y, t.x, 0).normalized()


## The height at `x` of an arch of half width `a` and crown `h` on straight sides `wall` high.
static func _arch(x: float, a: float, h: float, wall: float) -> float:
	return wall + (h - wall) * sqrt(maxf(0.0, 1.0 - pow(x / a, 2)))


## The ground equipment by the walls (inferred, as a maintenance shelter): a tool cabinet, a work bench, an
## extinguisher trolley on the left; the ground power cart, the nitrogen cart and a maintenance stand on the right; a
## fire-hose box each side on the headwall. Left out where the arch is too low beside the jet's wing tips.
static func _kit(st: SurfaceTool, ai: float, hi: float, wi: float, zb: float, zw: float, ow: float) -> void:
	for sx in [-1.0, 1.0]:
		_box(st, Vector3(sx * (ow + 1.4), 1.3, zw - 0.15), Vector3(0.8, 0.8, 0.3), RED)
	if hi < KIT_ROOM:
		return
	var x := ai * sqrt(1.0 - pow(maxf(0.0, KIT_ROOM - wi) / (hi - wi), 2)) - 0.6
	if x - 0.6 < KIT_CLEAR:  # the widest item's inner side
		return
	# [kind, side, metres from the back, size, colour]
	var items := [
		["cart", -1.0, 2.5, Vector3(0.6, 1.1, 1.0), RED],
		["bench", -1.0, 5.0, Vector3(0.8, 0.9, 2.2), STEEL],
		["cart", -1.0, 7.5, Vector3(0.5, 1.0, 0.5), RED],
		["cart", 1.0, 3.0, Vector3(1.0, 1.0, 1.6), YELLOW],
		["bottles", 1.0, 6.0, Vector3(0.8, 0.25, 1.3), OLIVE],
		["stand", 1.0, 9.0, Vector3(1.2, 1.6, 2.0), STEEL],
	]
	for it: Array in items:
		var z: float = zb + it[2]
		var s: Vector3 = it[3]
		if z + s.z / 2 > zw - 3.0:
			continue
		var cx: float = it[1] * (x - s.x / 2 + 0.6)
		match it[0]:
			"bottles":  # the nitrogen cart: its bottles on a low frame
				_box(st, Vector3(cx, 0.35, z), s, SHADOW)
				for dz in [-0.3, 0.3]:
					_box(st, Vector3(cx, 1.25, z + dz), Vector3(0.35, 1.6, 0.35), OLIVE)
			"stand":  # the maintenance stand: a platform on four legs
				_box(st, Vector3(cx, s.y, z), Vector3(s.x, 0.1, s.z), YELLOW)
				for lx in [-0.5, 0.5]:
					for lz in [-0.9, 0.9]:
						_box(st, Vector3(cx + lx * s.x, s.y / 2, z + lz * s.z / 2), Vector3(0.08, s.y, 0.08), STEEL)
			_:
				_box(st, Vector3(cx, s.y / 2 + 0.15, z), s, it[4])
				if it[0] == "cart":
					for wx in [-0.45, 0.45]:
						for wz in [-0.4, 0.4]:
							_box(st, Vector3(cx + wx * s.x, 0.15, z + wz * s.z), Vector3(0.12, 0.3, 0.3), SHADOW)


## A gable roof over a unit footprint, eaves to ridge along Z.
static func _gable(st: SurfaceTool, eaves: float, ridge: float) -> void:
	var l := Vector3(-0.5, eaves, 0)
	var r := Vector3(0.5, eaves, 0)
	var t := Vector3(0, ridge, 0)
	# Stored for the instance's scale (a MultiMesh scales normals by the instance's basis, not its inverse transpose),
	# for a typical 22 m wide hangar.
	var nl := Vector3(-(ridge - eaves) / 22.0, 11.0, 0).normalized()
	var nr := Vector3((ridge - eaves) / 22.0, 11.0, 0).normalized()
	var z := Vector3(0, 0, 0.5)
	_quad(st, l + z, t + z, t - z, l - z, nl, ROOF)
	_quad(st, t + z, r + z, r - z, t - z, nr, ROOF)
	_tri(st, l + z, r + z, t + z, Vector3.BACK, WALL)
	_tri(st, r - z, l - z, t - z, Vector3.FORWARD, WALL)


static func _wheels(st: SurfaceTool, w: float, l: float) -> void:
	for x in [-w / 2, w / 2]:
		for z in [-l / 3, l / 3]:
			_box(st, Vector3(x, 0.3, z), Vector3(0.3, 0.6, 0.6), SHADOW)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s / 2
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var f := c + n * h[ax]
			if sg > 0:
				_quad(st, f - u - v, f + u - v, f + u + v, f - u + v, n, col)
			else:
				_quad(st, f - u - v, f - u + v, f + u + v, f + u - v, n, col)


## Quad `p` (4 points, counter-clockwise seen from the front), a normal and a colour at each point.
static func _quad4(st: SurfaceTool, p: Array, n: Array, c: Array) -> void:
	for k in [0, 2, 1, 0, 3, 2]:  # Godot's front faces wind clockwise
		st.set_color(c[k])
		st.set_normal(n[k])
		st.add_vertex(p[k])


## A rectangle centred at `c` with half sides `u` and `v`, facing u × v.
static func _face(st: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, col: Color) -> void:
	_quad(st, c - u - v, c + u - v, c + u + v, c - u + v, u.cross(v).normalized(), col)


## Quad abcd, counter-clockwise seen from its normal's side.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(st, a, b, c, n, col)
	_tri(st, a, c, d, n, col)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(n)
	# Godot's front faces wind clockwise.
	for p in [a, c, b]:
		st.add_vertex(p)


## The fence along the base's outline: posts every FENCE_POST m and a grey mesh between them, as one mesh.
static func _fence(line: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var n := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
		var up := Vector3(0, FENCE_H, 0)
		_quad(st, a, b, b + up, a + up, n, STEEL)
		_quad(st, b, a, a + up, b + up, -n, STEEL)
		var steps := maxi(1, int(a.distance_to(b) / FENCE_POST))
		for k in steps:
			_box(st, a.lerp(b, float(k) / steps) + Vector3(0, FENCE_H / 2, 0), Vector3(0.1, FENCE_H, 0.1), SHADOW)
	return st.commit()


static func _fence_node(mesh: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "fence"
	mi.mesh = mesh
	var m := _material()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.albedo_color = Color(1, 1, 1, 0.45)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = FENCE_FAR
	return mi


## The model a jet of aircraft definition `kind` flies with: its own plane folder's (the definition's `plane`: its
## descriptor's model, AircraftModel.plane_file: the Ra'am's setup made under assets/), else the definition's
## "model", else the detailed model of its original model file (Gltf.DETAILED), else <kind>.gltf in the definition's
## folder (the F-35I's); a res:// path or one under assets/converted.
static func jet_model(kind: String) -> String:
	var own := String(Settings.airframe_def(kind).get("plane", ""))  # the definition's own plane folder (plane_for)
	if own != "":
		var am: GDScript = load("res://shared/aircraft/aircraft_model.gd")
		return am.plane_file(own, String(am.load_descriptor(own).get("model", own + ".glb")))
	var def := Settings.load_json(PLANES % kind + "airframe.json")
	var f := String(def.get("model", Gltf.DETAILED.get(String(def.get("original_model", "")), "")))
	if f == "":
		f = PLANES % kind + kind + ".gltf"
	return f if f.begins_with("res://") else Settings.converted(f)


## A parked jet: the flying jet's model on its gear, every surface merged into one in its material's colour (the
## texture's average), nose along +Z, wheels at y 0. Kept for the flight; null while _jet_ready() is false.
static func _jet(kind: String) -> Mesh:
	if _jet_meshes.has(kind):
		return _jet_meshes[kind]
	if not _jet_ready(kind):
		return null
	_jet_lock.lock()
	var made: Array = _jet_made.get(kind, [])
	_jet_made.erase(kind)
	_jet_lock.unlock()
	if made.is_empty():
		return null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0])
	_jet_frames[kind] = made[1]
	_jet_meshes[kind] = am
	return am


## The parked jets' surfaces made on worker threads (kind -> [arrays, frame], [] for no model) and their tasks (kind
## -> task id, -1 once taken). Made on the main thread from the model's instance, read back from the GPU, one took
## 1.2-1.6 s of a frame on the Iris Xe laptop (docs/rendering.md section 1.6).
static var _jet_made := {}
static var _jet_tasks := {}
static var _jet_lock := Mutex.new()


## Whether the parked jet of `kind` is made; starts making it on a worker thread the first time (headless at once:
## Gltf.ahead says why).
static func _jet_ready(kind: String) -> bool:
	if _jet_meshes.has(kind):
		return true
	if not _jet_tasks.has(kind):
		var path := jet_model(kind)
		var cls := Gltf.ModelDetail.model_class(path) if Gltf.ModelDetail.enabled() else ""
		# Model detail draws its look over the materials it takes (not at OBJECT DETAIL 1: point-sampled).
		var detail := Gltf.ModelDetail.LOOKS.has(cls) and Gltf.detail_level(float(Settings.object_detail)) > 1
		var task := _jet_task.bind(kind, Settings.readable(path), path.get_base_dir(), detail)
		if Gltf.ahead:
			_jet_tasks[kind] = WorkerThreadPool.add_task(task, false, "parked jet")
		else:
			task.call()
			_jet_tasks[kind] = -1
	var t: int = _jet_tasks[kind]
	if t >= 0:
		if not WorkerThreadPool.is_task_completed(t):
			return false
		WorkerThreadPool.wait_for_task_completion(t)
		_jet_tasks[kind] = -1
	return true


## Waits for the parked jets, the shelters and the fence still being made (at exit, see Gltf.finish_ahead).
static func finish_jets() -> void:
	_finish_fence()
	for kind in _shelter_jobs:
		WorkerThreadPool.wait_for_task_completion(_shelter_jobs[kind][0])
	_shelter_jobs.clear()
	for kind in _jet_tasks:
		if _jet_tasks[kind] >= 0:
			WorkerThreadPool.wait_for_task_completion(_jet_tasks[kind])
			_jet_tasks[kind] = -1


static func _jet_task(kind: String, file: String, dir: String, detail: bool) -> void:
	var r := _jet_surface(file, dir, detail)
	_jet_lock.lock()
	_jet_made[kind] = r
	_jet_lock.unlock()


## The parked jet's surface arrays and the flying model's frame in it ([] without the model), from the glTF file's own
## data (no scene, no GPU read; on a worker thread): every shown mesh (but the gear-up door, as Gltf.instance) in its
## material's colour; with `detail` (Model detail draws the model, ModelDetail.apply) CONCRETE for each material it
## takes, which then is no BaseMaterial3D to average.
static func _jet_surface(file: String, dir: String, detail: bool) -> Array:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	if not FileAccess.file_exists(file) or doc.append_from_file(file, state) != OK:
		return []
	var mats := state.get_materials()
	var nodes := state.get_nodes()
	var meshes := state.get_meshes()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in nodes.size():
		var gn: GLTFNode = nodes[i]
		if gn.mesh < 0:
			continue
		# Its frame in the model's, whether it is shown, whether under the pilot's frames (Model detail skips them).
		var xf := Transform3D.IDENTITY
		var shown := true
		var pilot := false
		var k := i
		while k >= 0:
			var g: GLTFNode = nodes[k]
			xf = g.xform * xf
			shown = shown and g.visible and g.resource_name != "LdgDrUp"
			pilot = pilot or g.resource_name in Gltf.ModelDetail.PILOT_FRAMES
			k = g.parent
		if not shown:
			continue
		var gm: GLTFMesh = meshes[gn.mesh]
		var im: ImporterMesh = gm.mesh
		for s in im.get_surface_count():
			var m: Material = (
				gm.instance_materials[s]
				if s < gm.instance_materials.size() and gm.instance_materials[s] != null
				else im.get_surface_material(s)
			)
			var col := CONCRETE
			var bm := m as BaseMaterial3D
			if bm != null and not (detail and not pilot and not Gltf.ModelDetail.keeps_look(bm)):
				col = _colour(state, mats.find(bm), bm, dir)
			var arr := im.get_surface_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = (
				arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order := idx if not idx.is_empty() else PackedInt32Array(range(v.size()))
			for j in order:
				st.set_color(col)
				st.set_normal((xf.basis * nn[j]).normalized() if nn.size() > j else Vector3.UP)
				st.add_vertex(xf * v[j])
	st.index()  # the LODs need an indexed mesh
	var arrays := st.commit_to_arrays()
	var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if pv.is_empty():
		return []
	# The model's nose is along -Z (the flying jet stands on Basis(right, up, -forward)): turned to +Z, the wheels'
	# bottom at 0.
	var low := INF
	for p in pv:
		low = minf(low, p.y)
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3(0, -low, 0))
	arrays[Mesh.ARRAY_VERTEX] = turn * pv
	arrays[Mesh.ARRAY_NORMAL] = (
		Transform3D(turn.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	)
	# A parked jet is seen from 20 m and more: the simplified copy nearest JET_TRIS triangles (the importer's LODs;
	# the full model, 62k triangles, cost 11 ms of GPU for 12 jets with their shadows on the Iris Xe).
	var lods := ImporterMesh.new()
	lods.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	lods.generate_lods(25.0, 60.0, [])
	var best := -1
	for k in lods.get_surface_lod_count(0):
		if lods.get_surface_lod_indices(0, k).size() / 3 >= JET_TRIS:
			best = k
	if best >= 0:
		arrays[Mesh.ARRAY_INDEX] = lods.get_surface_lod_indices(0, best)
	return [arrays, turn]


## Material `bm` (index `i` of the glTF's materials)'s colour: its albedo times its base colour image's average (the
## image read from the file in `dir`, or the .glb's buffer, as Gltf's parse reads it).
static func _colour(state: GLTFState, i: int, bm: BaseMaterial3D, dir: String) -> Color:
	var c: Color = bm.albedo_color
	var json_mats: Array = state.json.get("materials", [])
	var ti = (
		json_mats[i].get("pbrMetallicRoughness", {}).get("baseColorTexture", {}).get("index")
		if i >= 0 and i < json_mats.size()
		else null
	)
	var src := Gltf.texture_source(state, int(ti)) if ti != null else -1
	var images: Array = state.json.get("images", [])
	var img: Image = Gltf._image(state, images[src], dir) if src >= 0 and src < images.size() else null
	if img != null:
		if img.is_compressed():
			img.decompress()
		img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
		c *= img.get_pixel(0, 0)
	return Color(c.r, c.g, c.b)
