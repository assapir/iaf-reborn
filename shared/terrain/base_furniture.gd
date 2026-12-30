# What stands on the nearest base (Modern IAF's airbases.json `furniture`, iaf-sim airbases from
# modern-iaf/data/furniture/<icao>.json; modern-iaf/docs/base-furniture.md): hardened aircraft shelters, hangars,
# buildings (made in Rust, in the towns' look), the tower, a sunshade, the fence, ramp vehicles and parked jets. Our own
# shapes (no model download), one MultiMesh per kind: a few dozen draw calls; the ground equipment is one model file
# (tools/ground_kit/equipment.py), a node each; the parked jets are the
# flying jet's model merged into one surface. Rendering only: the flight model does not collide with them.
extends RefCounted

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")
const Scenery := preload("res://shared/terrain/scenery.gd")
const NightLights := preload("res://shared/terrain/night_lights.gd")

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
## A wall's overlap with the liner it ends on (m): no sky shows along the joint.
const LAP := 0.03
const LAMP_EVERY := 5.0
## The floor's markings (m, inferred): the lead-in line past the door, the nose wheel's stop bar ahead of the middle.
const LEAD_OUT := 12.0
const NOSE_STOP := 4.5
## The ground equipment's models (tools/ground_kit/equipment.py): a node a piece and its simpler `_far` one, which takes
## over KIT_NEAR from the camera (m); a shelter's equipment is drawn to KIT_FAR.
const KIT_MODEL := "res://shared/extra/models/ground_kit/ground_kit.glb"
const KIT_NEAR := 45.0
const KIT_FAR := 300.0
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
## A shelter's floor over its place, and over the highest ground under it (m).
const FLOOR_UP := 0.04
const FLOOR_CLEAR := 0.015
## The sheet of a jet's shade over the floor (m).
const SHADE_UP := 0.02
## The length and width a jet outside a shelter stands on (m, about its wheels').
const JET_STANCE := [12.0, 6.0]
## The light in a shelter (light_insides): its walls and floor by INSIDE_SHADER; for the jet in it a probe in each of
## the INDOORS nearest shelters (as many as the project's reflection atlas holds) within INDOORS_FAR of the camera (m).
## In its box the outside's ambient light, blue from the open sky, gives way to the daylight off the floor and walls:
## INDOOR_WARM of the ground's bounce colour in a grey, INDOOR_LIGHT times as bright; what shines there mirrors the
## inside and, DOOR_LIGHT times that bright, the doorway.
const INDOORS := 6
const INDOORS_FAR := 400.0
const INDOOR_WARM := 0.15
const INDOOR_LIGHT := 1.3
const DOOR_LIGHT := 2.0
## The mirrored inside, times this: a probe draws the walls by the lamps alone, without the daylight on them.
const INDOOR_MIRROR := 4.0
## The visibility layer the probes see, past the cameras' 20: the shelters' insides, their lamps and the doorway. The
## insides' own, in place of the first and none of the clouds' (VolumetricClouds.VIEW_LAYERS, which the sensors' and the
## outside views' cameras leave out): the probes do not light them.
const INDOOR_LAYER := 1 << 20
const INSIDE_LAYER := 1 << 9
## Heights (m, inferred): a hangar's ridge (base_buildings.rs builds it), the sunshade's roof, the fence.
const HANGAR_RIDGE := 13.0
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
## A parked jet's triangles near and far (at least; the importer's simplified copies): its body's, and its gear's own,
## since simplified with the body the thin struts and wheels go first.
const BODY_TRIS := [12000, 2000]
const GEAR_TRIS := [4000, 1200]
## The far copy's detail (m): it takes over where this is a pixel (130 m at 900 lines).
const FAR_DETAIL := 0.15
## What the dark canopy of a parked jet hides, left out.
const UNSEEN := ["cockpit", "seat", "seatB", "pilot", "pilotB"]
## A parked jet's paint: the picture that covers the most of the model at PAINT px, the next four at half that; the
## smaller ones as a colour per vertex.
const PAINT := 1024
const PAINT_SHARE := 0.03
const SOLID := [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]
## What a canopy's glass shows of the dark inside.
const INSIDE := Color(0.1, 0.1, 0.11)
## A parked jet: a vertex with alpha 1 takes the paint at UV, one with 0 its own colour (sRGB) and UV = (roughness,
## metallic).
const JET_SHADER := """
shader_type spatial;
render_mode cull_disabled;  // the models' skins are double-sided
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
void vertex() {
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}
void fragment() {
	vec4 t = texture(paint, UV);
	bool painted = COLOR.a > 0.5;
	ALBEDO = painted ? COLOR.rgb * t.rgb : COLOR.rgb;
	ROUGHNESS = painted ? 0.6 : UV.x;
	METALLIC = painted ? 0.0 : UV.y;
	%s
}
"""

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
## The inside's: under the roof no light of the sky, but `daylight` (linear; light_insides).
const INSIDE_SHADER := """
shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
uniform vec3 daylight = vec3(0.0);
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// An infrared camera (heat.gdshaderinc: no visible light's layer; nor a probe's, INDOOR_LAYER) has its own light.
	bool infrared = (CAMERA_VISIBLE_LAYERS & 0x140000u) == 0u;
	EMISSION = COLOR.rgb * (COLOR.a < 0.25 ? vec3(3.0) : infrared ? vec3(1.0) : daylight);
}
"""

static var _jet_meshes := {}  # kind -> its mesh, painted (_jet)
static var _jet_frames := {}  # kind -> the flying model's frame in its parked mesh's (_jet)
static var _shelter_meshes := {}  # _shelter_kind() -> [shell, inside, equipment] (_shelter)
static var _shelter_mat: ShaderMaterial
static var _inside_mat: ShaderMaterial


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
		_park.callv(tails.pop_front())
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
		if kind in HOUSED and (kind != "tower" or f.has("tag")):
			if not placed.has("buildings"):
				placed["buildings"] = [PackedStringArray(), PackedFloat64Array()]
			placed["buildings"][0].append((kind + " " + String(f.get("tag", ""))).strip_edges())
			placed["buildings"][1].append_array([f.at[0], f.at[1], h, f.heading, f.size[0], f.size[1]])
			continue
		var a := deg_to_rad(float(f.heading))
		var s: Array = f.get("size", [1.0, 1.0])
		var size := Vector3(float(s[1]), 1.0, float(s[0]))  # across, up, along the heading
		match kind:
			"shelter":
				# Built at its size in metres (_shelter), one mesh per size: the doors, lamps and markings unstretched.
				kind = _shelter_kind(s)
				size = Vector3.ONE
			"tower", "sunshade":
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
		if (kind.begins_with("shelter ") or kind in SMALL) and not _kit_ready():
			later = true
			continue
		if kind.begins_with("shelter ") and not _shelter_ready(kind):
			later = true
			continue
		if kind.begins_with("shelter ") or _is_jet(kind):
			placed[kind] = placed[kind].map(func(xf): return _on_floor(xf, kind, placed, terrain))
			if placed[kind].has(null):
				later = true
				continue
		built[kind] = true
		if kind.begins_with("shelter "):
			_shelters(root, kind, placed[kind])
			return root
		if kind == "buildings":
			_buildings(root, placed[kind], o)
			return root
		if _is_jet(kind):
			if _jet(kind) == null:
				continue
			var jets := Node3D.new()
			jets.name = kind
			root.add_child(jets)
			root.set_meta(TAILS, placed[kind].map(func(xf): return [jets, kind, xf, o, base]))
			return root
		if kind in SMALL:
			var group := Node3D.new()
			group.name = kind
			root.add_child(group)
			for xf: Transform3D in placed[kind]:
				_stand_kit(group, kind, xf, NEAR)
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
		mmi.visibility_range_end = FAR
		root.add_child(mmi)
		return root
	if not later:
		root.set_meta(DONE, true)
	return root


## Where the shelter or parked jet `kind` stands for its row's level place `xf`: a shelter leant with the ground under
## it (_on_ground), a jet on the floor of its shelter (one of `placed`), leant with it. Null while the ground loads.
static func _on_floor(xf: Transform3D, kind: String, placed: Dictionary, terrain: Node) -> Variant:
	var house := kind
	for k: String in placed:
		if k.begins_with("shelter ") and placed[k].any(func(s): return s.origin.distance_to(xf.origin) < 1.0):
			house = k
	var lw := house.split(" ")
	var size := [float(lw[1]), float(lw[2])] if lw.size() == 3 else JET_STANCE
	var on = _on_ground(xf, size, terrain)
	return on.translated_local(Vector3.UP * FLOOR_UP) if on != null and _is_jet(kind) else on


## `xf` leant with the plane of the ground under its footprint `size` [along, across] (m), at the height where
## a floor FLOOR_UP over it just covers the ground: the bases' ground is smooth, not level (up to 1 m across a
## shelter at Ramon).
## Null while the ground there is loading.
static func _on_ground(xf: Transform3D, size: Array, terrain: Node) -> Variant:
	var dz: Vector3 = xf.basis.z * size[0] / 4
	var dx: Vector3 = xf.basis.x * size[1] / 4
	var h := []
	for i in 25:
		var y = terrain.height_at(xf.origin + dz * (i / 5 - 2) + dx * (i % 5 - 2))
		if y == null:
			return null
		h.append(float(y))
	var mean := 0.0
	for i in 25:  # the plane of least squares over the 5 × 5 points
		mean += h[i] / 25
		dz.y += h[i] * (i / 5 - 2) / 50
		dx.y += h[i] * (i % 5 - 2) / 50
	var over := 0.0  # the ground's highest over that plane
	for i in 25:
		over = maxf(over, h[i] - mean - dz.y * (i / 5 - 2) - dx.y * (i % 5 - 2))
	var z := dz.normalized()
	var y := z.cross(dx).normalized()
	var at := Vector3(xf.origin.x, mean + over + FLOOR_CLEAR - FLOOR_UP, xf.origin.z)
	return Transform3D(Basis(y.cross(z), y, z), at)


## The kinds IafScenery.base_buildings makes (a tower only with its base's `tag`, else _mesh): one mesh of them all in
## the towns' material.
const HOUSED := ["building", "hangar", "tower"]
## Beyond this distance their parapets' inner faces are left out (scenery.gd parapet_m; the cockpit's at 1,440 lines).
const PARAPET_FAR := 800.0


## The base's buildings, hangars and own tower (`rows`: base_buildings' kinds and numbers) as the node "buildings":
## their mesh in the towns' material, lit per pixel (the aprons' floodlights stand by them), shown to FAR; their shadows
## from a copy with no material (scenery.gd _upload says why).
static func _buildings(root: Node3D, rows: Array, o: Vector2) -> void:
	var arrays: Array = IafScenery.base_buildings(rows[0], rows[1], o.x, o.y, Scenery.detailed())
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	)
	var damage := PackedByteArray()
	damage.resize(0x10000)  # a building's index is its place's seed, 16 bits: none is damaged
	var m := Scenery.building_material(damage)
	m.shader = Scenery.building_shader(true)
	m.set_shader_parameter("near_m", FAR)
	m.set_shader_parameter("parapet_m", PARAPET_FAR)
	m.set_shader_parameter("sheet_light", 2.5)  # sheet metal still reads as metal on its shaded side
	_buildings_mat = m
	var mi := MeshInstance3D.new()
	mi.name = "buildings"
	mi.mesh = mesh
	mi.material_override = m
	mi.visibility_range_end = FAR
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var sh := MeshInstance3D.new()
	sh.name = "shadow"
	sh.mesh = mesh
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.visibility_range_end = FAR
	mi.add_child(sh)


static var _buildings_mat: ShaderMaterial  # the nearest base's buildings' (_buildings)


## The buildings' windows lit or dark (terrain_view.gd, with the towns').
static func set_night(night: bool) -> void:
	if _buildings_mat != null:
		_buildings_mat.set_shader_parameter("night", night)


const DONE := "done"
const BUILT := "built"  # the kinds in
const INSIDES := "insides"  # the group "shelter": its shelters, [transform, length, width] each
const TAILS := "tails"  # the parked jets still to stand, one a call (_park's arguments)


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


## A parked jet at `xf` under `parent`, with its own tail number (TailNumber, docs/aircraft-models.md §1.6): the next of
## the flight's (or of the base's own list), so no two on the base and none of the flying jets show the same; kept by
## its place (`o` the world origin) when the base's furniture is built again. A node of its own, so each jet takes the
## near or the far copy by its own distance.
static func _park(parent: Node3D, kind: String, xf: Transform3D, o: Vector2, base: String) -> void:
	var model := jet_model(kind)
	var jet := MeshInstance3D.new()
	jet.mesh = _jet(kind)
	jet.transform = xf * _jet_frames[kind]
	jet.visibility_range_end = NEAR
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # in the shelters' shade
	var id := "%.0f %.0f" % [xf.origin.x + o.x, o.y - xf.origin.z]
	TailNumber.mark(jet, model, TailNumber.next(model, id, base))
	var shade := _shade_sheet(Vector2(9.0, 15.0))
	shade.transform = _jet_frames[kind].affine_inverse().translated_local(Vector3.UP * SHADE_UP)
	jet.add_child(shade)
	parent.add_child(jet)


## The shade on a shelter's floor under a jet `size` m wide and long: the lamps cast no shadows, and without it the jet
## seems to float. A sheet over the floor, not a decal: that dims only the lamps' light, not the floor's own daylight.
static func _shade_sheet(size: Vector2) -> MeshInstance3D:
	if _shade_mat == null:
		_shade_mat = StandardMaterial3D.new()
		_shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shade_mat.albedo_texture = _shade()
	var shade := MeshInstance3D.new()
	shade.name = "shade"
	shade.mesh = PlaneMesh.new()
	shade.mesh.size = size
	shade.material_override = _shade_mat
	shade.layers = NightLights.LAYER  # visible light: no infrared camera has it
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.visibility_range_end = 250.0
	return shade


## Gives each of the flying `jets` (the player's, the flight's) that stands in a shelter of the base `root` its shade on
## the floor. It fades as it reaches out of the door, where the sun gives the jet a shadow, and is gone outside.
static func shade_jets(root: Node3D, jets: Array) -> void:
	var group := root.get_node_or_null("shelter")
	if group == null:
		return
	for jet: Node3D in jets:
		var on = null  # the jet's place on the floor
		var room := 0.0  # from there to the shelter's nearer end (m)
		for s: Array in group.get_meta(INSIDES, []):
			var xf: Transform3D = group.global_transform * (s[0] as Transform3D)
			var at := xf.affine_inverse() * jet.global_position
			if absf(at.x) < s[2] / 2 and absf(at.z) < s[1] / 2 and at.y > -1.0 and at.y < s[2] * ARCH_RISE:
				var nose := xf.basis.inverse() * jet.global_basis.z
				var turn := Basis(Vector3.UP, atan2(nose.x, nose.z))
				on = xf * Transform3D(turn, Vector3(at.x, FLOOR_UP + SHADE_UP, at.z))
				room = s[1] / 2 - absf(at.z)
		var shade := jet.get_node_or_null("shade") as MeshInstance3D
		if shade != null:
			shade.visible = on != null
		if on == null:
			continue
		if shade == null:
			var box := Gltf.model_aabb(jet).size  # a parked Sufa's 9 by 15 m by its span of 10
			shade = _shade_sheet(Vector2(clampf(0.9 * box.x, 8.0, 12.5), clampf(box.z, 14.0, 19.5)))
			jet.add_child(shade)
		shade.global_transform = on
		shade.transparency = 1.0 - clampf(room / (shade.mesh.size.y / 2), 0.0, 1.0)


static var _shade_tex: GradientTexture2D
static var _shade_mat: StandardMaterial3D


static func _shade() -> Texture2D:
	if _shade_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.7))
		g.set_color(1, Color(0, 0, 0, 0))
		g.add_point(0.55, Color(0, 0, 0, 0.5))
		_shade_tex = GradientTexture2D.new()
		_shade_tex.gradient = g
		_shade_tex.fill = GradientTexture2D.FILL_RADIAL
		_shade_tex.fill_from = Vector2(0.5, 0.5)
		_shade_tex.fill_to = Vector2(1.0, 0.5)
	return _shade_tex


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
	if items.any(func(f): return f.get("kind") == "shelter" or f.get("kind") in SMALL):
		_kit_ready()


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
				var top := TOWER_TOP
				if f.has("tag"):
					top = ClassDB.class_call_static(&"IafScenery", &"tower_top", String(f.tag))
				out.append([at, top + 0.5, Color(1.0, 0.12, 0.06)])
	return out


## The shelters of one size (`key` "shelter <length> <width>") at transforms `at`: their shells and their insides as
## a MultiMesh each under the node "shelter", their equipment and two lamps each.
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
			mmi.layers = INSIDE_LAYER | INDOOR_LAYER
			mmi.material_override = _inside_material()
			group.set_meta(INSIDES, group.get_meta(INSIDES, []) + at.map(func(xf): return [xf, l, w]))
		group.add_child(mmi)
	for xf: Transform3D in at:
		for it: Array in meshes[2]:
			_stand_kit(group, it[0], xf * (it[1] as Transform3D).translated(Vector3.UP * FLOOR_UP), KIT_FAR)
	# Shadowless, so each lamp's reach stays inside the shell (none reaches the ground beside the walls).
	for xf: Transform3D in at:
		for dz in [-0.25, 0.25]:
			var lamp := OmniLight3D.new()
			lamp.layers = NightLights.LAYER | INDOOR_LAYER
			lamp.position = xf * Vector3(0, w * ARCH_RISE * 0.75, l * dz)
			lamp.omni_range = w * 0.55
			lamp.light_energy = LAMP_ENERGY
			lamp.light_color = Color(1.0, 0.95, 0.86)
			lamp.light_specular = 0.2
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = LAMP_FADE
			lamp.distance_fade_length = 20.0
			group.add_child(lamp)


## Stands the probes of the base `root` (build()) in the shelters nearest the camera, in the light of the hour: at
## each placing a probe is drawn once more, over a few frames.
static func light_insides(root: Node3D) -> void:
	var group := root.get_node_or_null("shelter")
	var cam := root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if group == null or cam == null or cam.get_world_3d().environment == null and cam.environment == null:
		return
	var env := cam.environment if cam.environment != null else cam.get_world_3d().environment
	var here: Vector3 = group.global_transform.affine_inverse() * cam.global_position
	var near: Array = group.get_meta(INSIDES, []).filter(
		func(s): return here.distance_squared_to(s[0].origin) < INDOORS_FAR * INDOORS_FAR
	)
	near.sort_custom(func(a, b): return here.distance_squared_to(a[0].origin) < here.distance_squared_to(b[0].origin))
	near = near.slice(0, INDOORS)
	var probes: Array = group.get_children().filter(func(n): return n is ReflectionProbe)
	while probes.size() < near.size():
		var p := ReflectionProbe.new()
		p.interior = true
		p.intensity = INDOOR_MIRROR
		p.blend_distance = 0.3
		p.box_projection = true
		p.cull_mask = INDOOR_LAYER
		p.layers = NightLights.LAYER  # visible light: no infrared camera has it
		p.reflection_mask = ~INSIDE_LAYER & 0xFFFFF
		p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		p.set_meta("at", Transform3D())
		p.set_meta("light", 0.0)
		var door := MeshInstance3D.new()
		door.mesh = QuadMesh.new()
		door.layers = INDOOR_LAYER
		door.material_override = StandardMaterial3D.new()
		door.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		door.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		p.add_child(door)
		group.add_child(p)
		probes.append(p)
	var c := env.ambient_light_color
	var grey := c.srgb_to_linear().get_luminance()
	c = Color(grey, grey, grey).lerp(c.srgb_to_linear(), INDOOR_WARM) * env.ambient_light_energy * INDOOR_LIGHT
	_inside_material().set_shader_parameter("daylight", Vector3(c.r, c.g, c.b))
	for p: ReflectionProbe in probes:  # the light changed by a fifth: drawn anew
		if absf(grey - p.get_meta("light")) > 0.2 * p.get_meta("light"):
			p.set_meta("at", Transform3D())
	var free := probes.filter(func(p): return not near.any(func(s): return p.get_meta("at") == s[0]))
	for s: Array in near:
		if probes.any(func(p): return p.get_meta("at") == s[0]):
			continue
		var p: ReflectionProbe = free.pop_back()
		var h: float = s[2] * ARCH_RISE
		p.set_meta("at", s[0])
		p.set_meta("light", grey)
		var door: MeshInstance3D = p.get_child(0)
		door.mesh.size = Vector2(s[2] * DOOR_W, h * 0.8)
		door.position = Vector3(0, 0, s[1] / 2 - 0.2)
		door.material_override.albedo_color = Color(c * DOOR_LIGHT, 1.0).linear_to_srgb()
		p.size = Vector3.ZERO  # a change draws the probe
		p.size = Vector3(s[2] - SHELL, h + 1.0, s[1])  # past the liner and the floor
		p.transform = s[0] * Transform3D(Basis.IDENTITY, Vector3(0, h / 2 - 0.5, 0))
	for p: ReflectionProbe in probes:
		p.visible = p not in free
		p.ambient_color = Color(c / INDOOR_MIRROR, 1.0).linear_to_srgb()  # the intensity is on both


static func _inside_material() -> ShaderMaterial:
	if _inside_mat == null:
		_inside_mat = ShaderMaterial.new()
		_inside_mat.shader = ShaderWarmup.shader(INSIDE_SHADER)
	return _inside_mat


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


## Kind → its mesh: unit shapes scaled by each row's footprint, the tower and the sunshade at size.
static func _mesh(kind: String) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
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
		_:
			return null
	return st.commit()


## A shelter of length `l` and width `w` (m) as [the shell, the inside, the equipment (_kit)]: the shell (seen from the
## air) is the earth over a buried arch, a flat headwall across the front with the door's opening, its two concrete
## leaves slid open to the sides on their rails under a track beam, a lamp over the door, and a back wall with an
## exhaust opening to one side (Ramon's and Uvda's shelters: modern-iaf/docs/base-furniture.md section 5); the inside
## (seen near) is the ribbed steel liner on its straight side walls, its hanging lamps, the floor, its markings. On a
## worker thread (_shelter_ready).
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
	var jh := _liner(ow, ai, hi, wi)  # the liner's height at the opening's sides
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
	xb.append_array([-ai, ai, ex0, ex1, px0, px1] + _liner_xs(ai))
	xb.sort()
	for k in xb.size() - 1:
		var x0: float = xb[k]
		var x1: float = xb[k + 1]
		if x1 - x0 < 0.0001:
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
			var u0 := _liner(x0, ai, hi, wi) + LAP
			var u1 := _liner(x1, ai, hi, wi) + LAP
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
	xs.append_array([-ow, ow, -ai, ai] + _liner_xs(ai))
	xs.sort()
	for k in xs.size() - 1:
		var x0: float = xs[k]
		var x1: float = xs[k + 1]
		if x1 - x0 < 0.0001:
			continue
		var door := x0 >= -ow - 0.001 and x1 <= ow + 0.001
		var y0 := oh if door else -0.3  # into the ground, which is not quite a plane
		var y1 := y0
		if door and not head:
			y0 = _liner(x0, ai, hi, wi) - LAP
			y1 = _liner(x1, ai, hi, wi) - LAP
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
	_face(ins, Vector3(0, FLOOR_UP, (zb + zw) / 2), Vector3(0, 0, (zw - zb) / 2), Vector3(ai, 0, 0), FLOOR)
	_face(ins, Vector3(0, FLOOR_UP, zf - d), Vector3(0, 0, d), Vector3(ow, 0, 0), FLOOR)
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
	var inside := ins.commit()
	return [shell, inside, _kit(ai, hi, wi, zb, zw, ow)]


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


## The liner's height at `x`: _arch between the corners the liner is drawn with (ARCH_STEPS), so a wall that ends on it
## meets it.
static func _liner(x: float, a: float, h: float, wall: float) -> float:
	var i := clampi(int(acos(clampf(x / a, -1.0, 1.0)) * ARCH_STEPS / PI), 0, ARCH_STEPS - 1)
	var x0 := a * cos(PI * i / ARCH_STEPS)
	var x1 := a * cos(PI * (i + 1) / ARCH_STEPS)
	return lerpf(_arch(x0, a, h, wall), _arch(x1, a, h, wall), clampf(inverse_lerp(x0, x1, x), 0.0, 1.0))


## The liner's corners across a shelter whose liner is `a` wide each side.
static func _liner_xs(a: float) -> Array:
	return range(ARCH_STEPS + 1).map(func(i): return a * cos(PI * i / ARCH_STEPS))


## The ground equipment by the walls (inferred, as a maintenance shelter): an extinguisher, a work bench and a tool
## cabinet on the left; a power cart, the nitrogen cart and a maintenance stand on the right; a fire hose's cabinet each
## side on the headwall. Each piece as [kind, its place in the shelter]; left out where the arch is too low, or it would
## reach the jet's wing tips.
static func _kit(ai: float, hi: float, wi: float, zb: float, zw: float, ow: float) -> Array:
	var out := []
	for sx in [-1.0, 1.0]:
		out.append(["hose_cabinet", _turned(PI, sx * minf(ow + 1.4, ai - 0.85), zw)])
	if hi < KIT_ROOM:
		return out
	var x := ai * sqrt(1.0 - pow(maxf(0.0, KIT_ROOM - wi) / (hi - wi), 2))
	# [kind, side, metres from the back, its reach from the wall and half its length along it (m), its turn]
	var items := [
		["extinguisher", -1.0, 2.5, 0.85, 0.6, 0.0],
		["bench", -1.0, 5.0, 0.8, 1.1, PI / 2],
		["tool_cabinet", -1.0, 7.5, 0.6, 0.6, PI / 2],
		["gpu", 1.0, 3.0, 1.75, 2.2, 0.0],
		["nitrogen_cart", 1.0, 7.0, 1.5, 1.7, 0.0],
		["stand", 1.0, 10.8, 1.05, 1.5, 0.0],
	]
	for it: Array in items:
		var z: float = zb + it[2]
		if x - it[3] >= KIT_CLEAR and z + it[4] <= zw - 3.0:
			out.append([it[0], _turned(it[5], it[1] * (x - it[3] / 2), z)])
	return out


static func _turned(angle: float, x: float, z: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, angle), Vector3(x, 0, z))


static var _kit_meshes := {}  # the nodes of KIT_MODEL: name -> its mesh, its material on it


## Whether the ground equipment's file is parsed; starts it on a worker thread the first time (headless: Gltf.ahead).
static func _kit_ready() -> bool:
	if not _kit_meshes.is_empty():
		return true
	Gltf.parse_file_ahead(KIT_MODEL)
	return Gltf.parsed_ahead(KIT_MODEL)


## The mesh `name` of the ground equipment's file.
static func kit_mesh(name: String) -> Mesh:
	if _kit_meshes.is_empty():
		var scene: Node3D = Gltf.instance(Gltf.model(KIT_MODEL))
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_kit_meshes[String(mi.name)] = mi.mesh
		scene.free()
	return _kit_meshes[name]


## Stands the piece `kind` under `parent` at `xf`: its near model and its far one, drawn to `far` (m).
static func _stand_kit(parent: Node3D, kind: String, xf: Transform3D, far: float) -> void:
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.name = kind + ["", "_far"][k]
		mi.mesh = kit_mesh(kind + ["", "_far"][k])
		mi.transform = xf
		mi.visibility_range_begin = [0.0, KIT_NEAR][k]
		mi.visibility_range_end = [KIT_NEAR, far][k]
		parent.add_child(mi, true)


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


## A parked jet: the flying jet's model on its gear, every surface merged into one with its paint, in the model's own
## frame (_jet_frames stands it on its wheels). Kept for the flight; null while _jet_ready() is false.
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
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], made[1])
	var m := ShaderMaterial.new()
	m.shader = ShaderWarmup.shader(JET_SHADER % ("if (painted && t.a < 0.5) { discard; }" if made[4] else ""))
	m.set_shader_parameter("paint", made[3])
	am.surface_set_material(0, m)
	_jet_frames[kind] = made[2]
	_jet_meshes[kind] = am
	return am


## The parked jets' surfaces made on worker threads (kind -> _jet_surface()'s) and their tasks (kind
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
		var task := _jet_task.bind(kind, Settings.readable(path), path.get_base_dir())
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


static func _jet_task(kind: String, file: String, dir: String) -> void:
	var r := _jet_surface(file, dir)
	_jet_lock.lock()
	_jet_made[kind] = r
	_jet_lock.unlock()


## The parked jet's [surface arrays, far copy ({FAR_DETAIL: its indices}), the frame that stands it on its wheels, nose
## along +Z, its paint, whether the paint has holes] ([] without the model), from the glTF file's own data (no scene, no
## GPU read; on a worker thread): every shown mesh but the gear-up door (as Gltf.instance), UNSEEN and the pylons
## (AircraftModel draws none on a clean jet).
static func _jet_surface(file: String, dir: String) -> Array:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	if not FileAccess.file_exists(file) or doc.append_from_file(file, state) != OK:
		return []
	var mats := state.get_materials()
	var nodes := state.get_nodes()
	var meshes := state.get_meshes()
	var parts := []  # {arr, order, v (in the model's frame), n, mat, src (its picture), leg, glass}
	var covers := {}  # a picture's index -> the square metres it paints
	var fine := {}  # the gear's pictures
	var holes := {}  # the pictures of blended materials (the F-35I's roundels)
	for i in nodes.size():
		var gn: GLTFNode = nodes[i]
		if gn.mesh < 0:
			continue
		var xf := Transform3D.IDENTITY  # its frame in the model's
		var shown := true
		var leg := ""
		var glass := false
		var k := i
		while k >= 0:
			var g: GLTFNode = nodes[k]
			var name := g.resource_name
			xf = g.xform * xf
			shown = shown and g.visible and name != "LdgDrUp" and name not in UNSEEN and not name.begins_with("Pylon")
			leg = name if name in ["LdgF", "LdgL", "LdgR"] else leg
			glass = glass or name.to_lower() == "canopy"
			k = g.parent
		if not shown:
			continue
		var gm: GLTFMesh = meshes[gn.mesh]
		var im: ImporterMesh = gm.mesh
		for s in im.get_surface_count():
			var own: Material = gm.instance_materials[s] if s < gm.instance_materials.size() else null
			var bm := (own if own != null else im.get_surface_material(s)) as BaseMaterial3D
			var arr := im.get_surface_arrays(s)
			var v: PackedVector3Array = xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order := idx if not idx.is_empty() else PackedInt32Array(range(v.size()))
			var src := _picture(state, mats.find(bm)) if arr[Mesh.ARRAY_TEX_UV] != null else -1
			var blended := bm != null and bm.transparency not in SOLID
			if src >= 0:
				var m2 := 0.0
				for j in range(0, order.size(), 3):
					var a := v[order[j]]
					m2 += (v[order[j + 1]] - a).cross(v[order[j + 2]] - a).length() / 2.0
				covers[src] = covers.get(src, 0.0) + m2
				if blended:
					holes[src] = true
				if leg != "":
					fine[src] = true
			(
				parts
				. append(
					{
						"arr": arr,
						"order": order,
						"v": v,
						"n": Transform3D(xf.basis, Vector3.ZERO) * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array),
						"mat": bm,
						"src": src,
						"leg": leg,
						"glass": glass and blended,
					}
				)
			)
	var pictures := {}  # a picture's index -> its Image
	for src in covers:
		pictures[src] = _picture_image(state, src, dir)
	var made := _paint(pictures, covers, holes, fine)
	var cells: Dictionary = made[1]
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var legs := SurfaceTool.new()
	legs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose_wheel := PackedVector3Array()
	var main_wheels := PackedVector3Array()
	for p: Dictionary in parts:
		if p.leg != "":
			(nose_wheel if p.leg == "LdgF" else main_wheels).append_array(p.v)
		_add_jet_part(legs if p.leg != "" else body, p, pictures.get(p.src), cells.get(p.src, Rect2()))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var far := PackedInt32Array()
	_add_simplified(arrays, far, body, BODY_TRIS)
	_add_simplified(arrays, far, legs, GEAR_TRIS)
	if arrays[Mesh.ARRAY_VERTEX] == null:
		return []
	return [arrays, {FAR_DETAIL: far}, _stand(nose_wheel, main_wheels), made[0], not holes.is_empty()]


## The frame that stands a model on its wheels, nose along +Z (the model's is along -Z): pitched until the nose wheel's
## lowest point is as low as the main wheels' (as AircraftModel._apply_sit), that at y 0.
static func _stand(nose: PackedVector3Array, mains: PackedVector3Array) -> Transform3D:
	if nose.is_empty() or mains.is_empty():
		return Transform3D(Basis(Vector3.UP, PI))
	var pitch := 0.0
	var low := 0.0
	for turn in 4:  # another point of the tyre is the lowest once turned
		var b := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO)
		var f := _lowest(b * nose)
		var m := _lowest(b * mains)
		low = m.y
		pitch += atan2(m.y - f.y, m.z - f.z)
	return Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, pitch), Vector3(0, -low, 0))


static func _lowest(pts: PackedVector3Array) -> Vector3:
	var at := pts[0]
	for p in pts:
		if p.y < at.y:
			at = p
	return at


## The `pictures` (index -> Image) that cover the most (`covers`, m²; the gear's, `fine`, and `holes` always) on one
## sheet, each scaled down: [the sheet's texture, a picture's index -> its place (UV)].
static func _paint(pictures: Dictionary, covers: Dictionary, holes: Dictionary, fine: Dictionary) -> Array:
	var order := covers.keys().filter(func(k): return pictures[k] != null)
	order.sort_custom(func(a, b): return covers[a] > covers[b])
	var whole: float = covers.values().reduce(func(a, b): return a + b, 0.0)
	var used := order.filter(func(k): return k not in holes and (k in fine or covers[k] > whole * PAINT_SHARE))
	used = used.slice(0, 5 - holes.size()) + order.filter(func(k): return k in holes)
	used = used.slice(0, 5)
	var half := PAINT / 2
	var size := Vector2i(PAINT + half * ceili(maxi(used.size() - 1, 0) / 2.0), PAINT)
	var sheet := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var cells := {}
	for n in used.size():
		var px := PAINT if n == 0 else half
		var at := Vector2i.ZERO if n == 0 else Vector2i(PAINT + half * ((n - 1) / 2), half * ((n - 1) % 2))
		var img: Image = pictures[used[n]].duplicate()
		while mini(img.get_width(), img.get_height()) >= 2 * px:
			img.shrink_x2()
		img.resize(px, px)
		sheet.blit_rect(img, Rect2i(0, 0, px, px), at)
		cells[used[n]] = Rect2(Vector2(at) / Vector2(size), Vector2(px, px) / Vector2(size))
	sheet.generate_mipmaps()
	return [ImageTexture.create_from_image(sheet), cells]


## Adds part `p` of a parked jet (_jet_surface) to `st`: painted from `cell` of the sheet, or, without one, in its
## picture `img`'s colour at each vertex, or its material's.
static func _add_jet_part(st: SurfaceTool, p: Dictionary, img: Image, cell: Rect2) -> void:
	var bm: BaseMaterial3D = p.mat
	var c := bm.albedo_color if bm != null else CONCRETE
	if p.glass:
		c = INSIDE.lerp(c, c.a)
	var look := Vector2(bm.roughness, bm.metallic) if bm != null else Vector2(0.9, 0.0)
	if img != null:
		look = Vector2(0.6, 0.0)  # paint, as the shader's: the material's own numbers only scale its maps
	var order: PackedInt32Array = p.order
	var v: PackedVector3Array = p.v
	var n: PackedVector3Array = p.n
	var uv: PackedVector2Array = p.arr[Mesh.ARRAY_TEX_UV] if img != null else PackedVector2Array()
	for t in range(0, order.size(), 3):
		var tile := Vector2.ZERO  # the picture repeats: the triangle's own copy of it
		if img != null:
			tile = ((uv[order[t]] + uv[order[t + 1]] + uv[order[t + 2]]) / 3.0).floor()
		for j in 3:
			var k := order[t + j]
			var at := look
			var col := Color(c, 0.0)
			if cell.has_area():
				at = cell.position + (uv[k] - tile).clamp(Vector2.ONE * 0.002, Vector2.ONE * 0.998) * cell.size
				col.a = 1.0
			elif img != null:
				col = Color(c * _texel(img, uv[k]), 0.0)
			st.set_color(col)
			st.set_uv(at)
			st.set_normal(n[k].normalized())
			st.add_vertex(v[k])


## Adds `part` to the surface `all`, as the simplified copy with `tris[0]` triangles or a little more, and to `far` the
## one with `tris[1]` (the importer's LODs).
static func _add_simplified(all: Array, far: PackedInt32Array, part: SurfaceTool, tris: Array) -> void:
	part.index()  # the LODs need an indexed mesh
	var arrays := part.commit_to_arrays()
	if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_INDEX] == null:
		return
	var lods := ImporterMesh.new()
	lods.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	lods.generate_lods(25.0, 60.0, [])
	var picked: Array[PackedInt32Array] = [arrays[Mesh.ARRAY_INDEX], arrays[Mesh.ARRAY_INDEX]]
	for k in lods.get_surface_lod_count(0):
		var fewer := lods.get_surface_lod_indices(0, k)
		for i in 2:
			if fewer.size() / 3 >= tris[i] and fewer.size() < picked[i].size():
				picked[i] = fewer
	var first: int = all[Mesh.ARRAY_VERTEX].size() if all[Mesh.ARRAY_VERTEX] != null else 0
	picked[1] = picked[1].duplicate()  # both can be one copy, a shared array
	for i in 2:
		for j in picked[i].size():
			picked[i][j] += first
	far.append_array(picked[1])
	arrays[Mesh.ARRAY_INDEX] = picked[0]
	for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		if all[a] == null:
			all[a] = arrays[a]
		else:
			all[a] += arrays[a]


## The colour of `img` at `uv` (wrapped).
static func _texel(img: Image, uv: Vector2) -> Color:
	var c := img.get_pixel(int(fposmod(uv.x, 1.0) * img.get_width()), int(fposmod(uv.y, 1.0) * img.get_height()))
	return Color(c.r, c.g, c.b)


## The index of the base colour picture of the glTF's material `i`, -1 without one.
static func _picture(state: GLTFState, i: int) -> int:
	var json_mats: Array = state.json.get("materials", [])
	var ti = (
		json_mats[i].get("pbrMetallicRoughness", {}).get("baseColorTexture", {}).get("index")
		if i >= 0 and i < json_mats.size()
		else null
	)
	var src := Gltf.texture_source(state, int(ti)) if ti != null else -1
	return src if src < state.json.get("images", []).size() else -1


## The glTF's picture `src` (read from the file in `dir`, or the .glb's buffer, as Gltf's parse reads it), or null.
static func _picture_image(state: GLTFState, src: int, dir: String) -> Image:
	var img: Image = Gltf._image(state, state.json.images[src], dir)
	if img != null:
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
	return img
