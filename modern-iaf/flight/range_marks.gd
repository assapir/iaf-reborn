# What a weapons range has on the ground beside its targets (modern-iaf/docs/data-formats.md §5.2), a child of
# sim_flight.gd: the bombing circle's rings of white tyres on graded ground, the graded bed under each strafe panel, and
# the tractor that tows the moving target (unit record target_sled) on its cable. Only a look: nothing here can be hit
# or scored. The layout and the tow are Rust's (IafRangeMarks); this draws them.
extends Node

const Convoys := preload("res://shared/ai/convoys.gd")
const Gltf := preload("res://shared/util/gltf.gd")
## Graded ground: the desert's crust scraped to the paler soil (inferred).
const GRADED := Color(0.86, 0.77, 0.62, 0.7)
## The graded bed under a strafe panel (m): 100 ft across (AFI 13-212 volume 2, §1.7.1.2), as deep (inferred).
const BED := Vector2(30.5, 32.0)
## The tyres and the cable are drawn this near (m): beyond it a tyre is under a pixel and the graded rings show.
const TYRES_M := 6000.0
const CABLE_M := 1500.0
## The marks stand on the ground again this often (s), as it loads finer (terrain_view.gd _stand_ground_units).
const STAND_S := 5.0

var host: Node  # terrain_view.gd
var spec := {}
## The rings' tyres (MultiMeshInstance3D), null without a circle.
var tyres: MultiMeshInstance3D
## The graded ground: each {node (Decal), at (world)}.
var beds := []
## Each towed target: {ent, truck (its node), wheels (convoys.gd wheels()), cable (MeshInstance3D)}.
var tows := []
var _made := false
var _stand_next := 0.0


func _init(h: Node, range_spec: Dictionary) -> void:
	host = h
	spec = range_spec
	name = "RangeMarks"


func _process(_delta: float) -> void:
	if host.get("runtime") == null or host.waiting_for_ground:
		return
	if not _made:
		_made = true
		_make()
	var now := float(host.runtime.now)
	if now >= _stand_next:
		_stand_next = now + STAND_S
		_stand()
	# The scene's origin moves with the jet.
	if tyres != null:
		tyres.position = host.world_to_scene(_circle())
	for b in beds:
		b.node.position = host.world_to_scene(b.at)
	for t in tows:
		_tow(t, now)


func _circle() -> Vector3:
	return Vector3(spec.circle.at[0], spec.circle.at[1], 0.0)


func _make() -> void:
	if spec.get("circle") is Dictionary:
		var rings := PackedFloat64Array(spec.circle.rings_m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var node := Gltf.instance(Gltf.model(Gltf.unit_path("RANGE TYRE")))
		mm.mesh = (node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		node.free()
		tyres = MultiMeshInstance3D.new()
		tyres.multimesh = mm
		tyres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tyres.visibility_range_end = TYRES_M
		host.add_child(tyres)
		_bed(_circle(), 0.0, IafRangeMarks.circle_side(rings), IafRangeMarks.circle_ground(rings, 1024), 1024)
	var strafe: Array = spec.get("targets", []).filter(func(t): return t.unit == "target_strafe")
	if not strafe.is_empty():
		var side := BED.y + 4.0
		var ground := IafRangeMarks.bed_ground(side, BED, 256)
		for t in strafe:
			_bed(Vector3(t.at[0], t.at[1], 0.0), float(t.heading), side, ground, 256)
	var sled := int(Settings.load_json("res://data/db/units/target_sled.json").number)
	for ent in host.runtime.entities.values():
		if int(ent.get("type", -1)) == sled and ent.get("node") != null:
			var truck: Node3D = Gltf.instance(Gltf.model(Gltf.unit_path("TOW TRUCK")))
			var cable := MeshInstance3D.new()
			cable.mesh = ImmediateMesh.new()
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.12, 0.11, 0.1)
			cable.material_override = mat
			cable.visibility_range_end = CABLE_M
			host.add_child(truck)
			host.add_child(cable)
			tows.append({"ent": ent, "truck": truck, "wheels": Convoys.wheels(truck), "cable": cable})


## Graded ground `side` m across round `at` (world), turned to `heading`: `ground` its px × px image.
func _bed(at: Vector3, heading: float, side: float, ground: PackedByteArray, px: int) -> void:
	var img := Image.create_from_data(px, px, false, Image.FORMAT_LA8, ground)
	img.generate_mipmaps()
	var d := Decal.new()
	d.texture_albedo = ImageTexture.create_from_image(img)
	d.modulate = GRADED
	d.albedo_mix = GRADED.a
	d.size = Vector3(side, 80.0, side)
	d.upper_fade = 0.0
	d.lower_fade = 0.0
	d.rotation.y = -deg_to_rad(heading)
	host.add_child(d)
	beds.append({"node": d, "at": at})


func _stand() -> void:
	if tyres != null:
		var rows := IafRangeMarks.tyres(_circle(), PackedFloat64Array(spec.circle.rings_m), host.mission_ground)
		tyres.multimesh.instance_count = rows.size() / 12
		tyres.multimesh.buffer = rows
	for b in beds:
		var g = host.mission_ground(b.at)
		if g != null:
			b.at.z = float(g)


## The tractor and the cable of the towed target `t`, as far along its path as the runtime has moved it
## (mission_runtime.gd _move_on_path); they stop where they are once the target is destroyed or its path ends.
func _tow(t: Dictionary, now: float) -> void:
	var p = t.ent.get("path")
	if p != null and int(t.ent.state) < 3:
		if t.get("points_of") != p.points:
			t.points_of = p.points
			t.points = PackedVector2Array(p.points.map(func(q): return Vector2(q.x, q.y)))
		t.run = clampf((now - p.start) / p.duration, 0.0, 1.0) * float(p.length)
	elif not t.has("run"):
		t.truck.visible = false
		t.cable.visible = false
		return
	var d: Dictionary = IafRangeMarks.tow(t.points, t.run, host.mission_ground)
	t.truck.visible = true
	t.truck.position = host.world_to_scene(d.pos)
	t.truck.rotation = Vector3(deg_to_rad(d.pitch), -deg_to_rad(d.heading), 0.0)
	Convoys.roll(t.wheels, Vector2(t.run, t.run))
	if p == null or int(t.ent.state) >= 3:
		t.cable.visible = false  # let go: no target to pull
		return
	t.ent.node.rotation = Vector3(deg_to_rad(d.target_pitch), -deg_to_rad(d.target_heading), 0.0)
	t.cable.visible = true
	t.cable.position = host.world_to_scene(Vector3(d.pos.x, d.pos.y, 0.0))
	var m: ImmediateMesh = t.cable.mesh
	m.clear_surfaces()
	m.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for q in d.cable:
		m.surface_add_vertex(q)
	m.surface_end()
