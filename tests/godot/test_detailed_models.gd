# Detailed models (Graphics → MORE → Models, docs/aircraft-models.md): with the switch off every F-16 is exactly
# the original model; on, the detailed F-16D loads (KTX2 textures, LODs, one shared parse), carries every helper of
# the original at the original's position (stations, gun, eye, engine, wingtips, height: 1 cm), every moving part
# hinged on its own surface (FlightGear's hinge lines; the offsets from the original's are printed) with an axis
# within AXIS_DEG of the original's (the stabilators' 10° anhedral is the largest), keeps
# the original's descriptor for everything the game reads, has the IAF dorsal spine of the real jet (level from the
# canopy to the fin, under the canopy's top, SPINE_*), animates (gear, closed doors, speed brakes, flaperons), and
# flies as the player's and the AI's jets.
extends "res://../tests/godot/base.gd"

const Gltf := preload("res://shared/util/gltf.gd")
const HELPER_M := 0.01
## How far a part's pivot may lie outside its own mesh bounds.
const HINGE_M := 0.05
const AXIS_DEG := 12.0
## The F-15's: FlightGear's hinges against the original's (its main gear retracts about a lateral axis; FlightGear's
## ailerons and flaps are swept with the wing's trailing edge).
const F15_AXIS_DEG := 20.0
## The MiG-29's main legs: FlightGear's slanted retraction axis against the original's lateral one.
const MIG29_GEAR_DEG := 65.0
## How far a detailed mesh may reach outside the original's bounds (the FlightGear F-16 is 0.6 m shorter, 0.2 m
## taller on its gear).
const LOOSE_M := 1.0
## The IAF dorsal spine, as on IAF F-16D 027 photographed side on (shared/extra/models/f16/SOURCES.md): at stations
## (m aft of the eye, along the jet) from behind the canopy to just ahead of the fin's leading edge, the body's top
## 0.1 m off the centre line is level within SPINE_M, SPINE_BELOW_M under the canopy's top, and 0.3 m off the centre
## line within SPINE_SIDE_M of it (a flat-topped box). FlightGear's slim US spine is 0.2 to 0.3 m below.
## How far from a store's Station helper its pylon's surface may be; TIP_M for the wingtip rails (StationA / I: the
## original has no rail there, its missiles bring their own launcher, which meets FlightGear's tip rail 0.10 m off).
const ATTACH_M := 0.05
const TIP_M := 0.12
const SPINE_STATIONS := [5.0, 6.0, 7.0, 8.0]
const SPINE_SIDE_STATIONS := [5.0, 6.0, 7.0]
const SPINE_M := 0.04
const SPINE_SIDE_M := 0.06
const SPINE_BELOW_M := [0.2, 0.32]
## A detailed store's length over its original's (± this; the laser bombs are longer) and its bounds' centre off the
## original's across the axis (m; lugs and fins are not symmetric).
const STORE_LEN := 0.03
const STORE_AXIS_M := 0.06
## Or its top within this of the original's (m; the tanks and pods hang from their top, tools/stores/build.gd `top`).
const STORE_TOP_M := 0.02

var aircraft_model: GDScript


func run() -> void:
	await require_data()
	aircraft_model = load("res://shared/aircraft/aircraft_model.gd")
	var orig_desc: Dictionary = aircraft_model.load_descriptor("f16")
	var orig_path: String = settings().assets_dir().path_join("converted/planes/f16").path_join(orig_desc.model)
	var orig_scene: Node3D = Gltf.instance(Gltf.open(orig_path))
	var orig_root := orig_scene.find_child("f16", true, false) as Node3D

	# Off (the default): the original, untouched.
	check(settings().models == "original", "Models defaults to Original")
	var off: Node3D = aircraft_model.create("f16", 100, false)
	check(
		off.find_child("LdgDrUp", true, false) == null and off.desc == orig_desc,
		"off: the original descriptor and model"
	)
	check(
		_names(off.root_frame) == _names(orig_root) and _tris(off) == _tris(orig_scene),
		"off: the original's nodes and triangles (%d)" % _tris(off)
	)
	check(Gltf.detailed("controllableplanes/f16/f16_h.gltf") == "", "off: no detailed model for the Reference viewer")
	off.free()

	# On.
	settings().models = "detailed"
	var t0 := Time.get_ticks_msec()
	var on: Node3D = aircraft_model.create("f16", 100, false)
	var first_ms := Time.get_ticks_msec() - t0
	t0 = Time.get_ticks_msec()
	var again: Node3D = aircraft_model.create("f16", 100, true)
	var second_ms := Time.get_ticks_msec() - t0
	check(on != null and on.find_child("LdgDrUp", true, false) != null, "on: the detailed model loads")
	check(second_ms < 100, "on: parsed once, later jets share it (first %d ms, second %d ms)" % [first_ms, second_ms])
	# On its wheels the jet sits nose up about the main wheels (helpers Sit1 / Sit2; the nose oleo at its static
	# compression), in the air it is level.
	var sit_deg := rad_to_deg(again._sit_angle)
	check(
		again.sit == 1.0 and on.sit == 0.0 and sit_deg > 2.0 and sit_deg < 4.0,
		"on: on its wheels the jet sits %.1f° nose up, level in the air" % sit_deg
	)
	var tris := _tris(on)
	check(tris > 30000, "on: detailed triangles %d (original %d)" % [tris, _tris(orig_scene)])
	var tex := _albedo(on)
	check(
		tex != null and tex.get_width() >= 2048 and tex.get_image().has_mipmaps(),
		"on: the 2048 px KTX2 livery with mipmaps"
	)
	var paint := _material_with(on, tex)
	check(
		(
			paint != null
			and paint.normal_enabled
			and paint.normal_texture != null
			and paint.roughness_texture != null
			and paint.metallic_texture != null
			and paint.ao_enabled
			and paint.ao_texture != null
		),
		"on: the paint is PBR (normal, roughness, metallic, occlusion maps)"
	)
	var pivot_box := _box(on.part_node("AilerL"), on.part_node("AilerL")).grow(HINGE_M)
	check(
		(
			pivot_box.size != Vector3.ZERO
			and pivot_box.has_point(Vector3.ZERO)
			and not pivot_box.has_point(Vector3(5, 0, 0))
		),
		"on: the pivot check sees the part's own mesh (a point 5 m off fails)"
	)
	var lods := 0
	for mi: MeshInstance3D in on.find_children("*", "MeshInstance3D", true, false):
		var am := mi.mesh as ArrayMesh
		if (
			am != null
			and am.get_surface_count() > 0
			and (RenderingServer.mesh_get_surface(am.get_rid(), 0).get("lods", []) as Array).size() > 0
		):
			lods += 1
	check(lods > 0, "on: meshes carry LODs (%d)" % lods)
	check(
		Gltf.detailed("controllableplanes/f16/f16_h.gltf") != "",
		"on: the Reference viewer's F-16 maps to the detailed model"
	)

	# Every helper of the original, same place; every part present.
	var fr: Node3D = on.root_frame
	var missing := []
	var far := []
	var report := []
	for n in orig_root.get_children():
		var name := String(n.name)
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null:
			missing.append(name)
			continue
		if (
			orig_desc.parts.has(name)
			or (name.ends_with("1") or name.ends_with("2")) and orig_desc.parts.has(name.left(-1))
		):
			continue  # parts and their hinge helpers: below
		var dd: float = mine.position.distance_to((n as Node3D).position)
		report.append("%s %.3f" % [name, dd])
		if dd > HELPER_M:
			far.append(name)
	print("helpers (name, offset m): ", ", ".join(report))
	check(missing.is_empty(), "on: every node of the original exists (missing %s)" % [missing])
	check(far.is_empty(), "on: helpers within %.2f m of the original's (off: %s)" % [HELPER_M, far])
	var bad := []
	report = []
	for name in orig_desc.parts:
		var p: Dictionary = orig_desc.parts[name]
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null or p.axis == null or not on.desc.parts.has(name):
			continue
		var oa := Vector3(p.axis[0], p.axis[1], p.axis[2]).normalized()
		var ma := Vector3(on.desc.parts[name].axis[0], on.desc.parts[name].axis[1], on.desc.parts[name].axis[2])
		var op := Vector3(p.pivot[0], p.pivot[1], p.pivot[2])
		var off_line := (mine.position - op) - oa * (mine.position - op).dot(oa)
		var deg := rad_to_deg(oa.angle_to(ma))
		report.append("%s %.3f m %.1f°" % [name, off_line.length(), deg])
		var box := _box(mine, mine).grow(HINGE_M)
		if deg > AXIS_DEG or box.size == Vector3.ZERO or not box.has_point(Vector3.ZERO):
			bad.append(name)
	print("hinges (name, pivot off the original's hinge line, axis angle to the original's): ", ", ".join(report))
	check(
		bad.is_empty(),
		"on: each pivot on its own part, axes within %.0f° of the original's (outside: %s)" % [AXIS_DEG, bad]
	)

	# Nothing detached: every mesh (the body and each part, rest pose) inside the original's bounds grown by
	# LOOSE_M, each part touching the body, the afterburner at the tail cone's end.
	var obox := _box(orig_root, orig_root)
	var body := _box(fr, fr, false)
	var stray := []
	for mi: MeshInstance3D in [fr] + fr.find_children("*", "MeshInstance3D", true, false):
		if (
			mi.mesh != null
			and not String(mi.name).begins_with("Afterburner_")
			and not obox.grow(LOOSE_M).encloses(_xf(mi, fr) * mi.get_aabb())
		):
			stray.append(String(mi.name))
	check(
		stray.is_empty(),
		(
			"on: every mesh inside the original's bounds + %.1f m (stray: %s; original %s, detailed body %s)"
			% [LOOSE_M, stray, obox, body]
		)
	)
	var loose := []
	for name in orig_desc.parts:
		var part := fr.get_node_or_null(NodePath(name)) as Node3D
		if part != null and part.get_child_count() + (1 if part is MeshInstance3D else 0) > 0:
			var pb := _box(part, fr)
			if pb.size != Vector3.ZERO and not pb.intersects(body.grow(0.05)):
				loose.append(name)
	check(loose.is_empty(), "on: every part touches the body (loose: %s)" % [loose])
	# The IAF dorsal spine: level, under the canopy's top, flat across.
	var eye: Vector3 = (fr.get_node("Camera") as Node3D).position
	var det_tris: PackedVector3Array = (fr as MeshInstance3D).mesh.get_faces()
	var orig_tris: PackedVector3Array = (orig_root as MeshInstance3D).mesh.get_faces()
	var canopy := fr.get_node("Canopy") as MeshInstance3D
	var canopy_tris: PackedVector3Array = _xf(canopy, fr) * canopy.mesh.get_faces()
	var apex := -INF
	for st in range(-10, 30):
		apex = maxf(apex, _top(canopy_tris, eye, 0.0, st * 0.1))
	var tops := []
	var spine := []
	var flat := true
	for st: float in SPINE_STATIONS:
		var t := _top(det_tris, eye, 0.1, st)
		tops.append(t)
		spine.append("%.1f m aft: %.3f" % [st, t])
		if st in SPINE_SIDE_STATIONS:
			flat = flat and absf(_top(det_tris, eye, 0.3, st) - t) < SPINE_SIDE_M
	var below: float = apex - tops.max()
	print("dorsal spine top, m above the eye: ", ", ".join(spine), "; the canopy's top %.3f" % apex)
	check(
		tops.max() - tops.min() < SPINE_M and below > SPINE_BELOW_M[0] and below < SPINE_BELOW_M[1] and flat,
		"on: the IAF dorsal spine runs level from the canopy to the fin, %.2f m under the canopy's top" % below
	)
	# The afterburner's ring (the engine point, its radius) lies on the body's nozzle: body vertices within 10 cm of
	# the exit plane at about that radius all round.
	var eng: Array = on.desc.engines.left
	var ep := Vector3(eng[0], eng[1], eng[2])
	var r := float(on.desc.engines.radius)
	var sectors := {}
	for si in (fr as MeshInstance3D).mesh.get_surface_count():
		for v: Vector3 in (fr as MeshInstance3D).mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
			var d := Vector2(v.x - ep.x, v.y - ep.y)
			if absf(v.z - ep.z) < 0.1 and d.length() > 0.7 * r and d.length() < 1.3 * r:
				sectors[posmod(int(round(rad_to_deg(d.angle()) / 45.0)), 8)] = true
	check(
		sectors.size() == 8,
		"on: the afterburner ring sits on the nozzle's exit (r %.2f m, %d of 8 sectors)" % [r, sectors.size()]
	)

	# What the game reads stays the original's.
	var same := true
	for k in ["stations", "gun", "end_wing", "eye", "height", "scale", "type", "root"]:
		same = same and on.desc.get(k) == orig_desc.get(k)
	check(same, "on: stations, gun, wingtips, eye, height from the original's descriptor")
	var st_ok := true
	for s in orig_desc.stations:
		var h := fr.get_node_or_null(NodePath(String(s))) as Node3D
		var v: Array = orig_desc.stations[s]
		st_ok = st_ok and h != null and h.position.distance_to(Vector3(v[0], v[1], v[2])) < HELPER_M
	check(st_ok, "on: the model's Station helpers sit on the descriptor's stations")
	# Every store station (StationA..I) has its pylon or rail: body geometry within ATTACH_M of the store's attach
	# point along an axis (above it on a pylon, beside or under it on a wingtip rail); a store on a station without
	# one would float.
	var att := []
	var floating := []
	for s in orig_desc.stations:
		if String(s).length() != "StationA".length():
			continue  # the gun and the flare dispenser
		var h := fr.get_node_or_null(NodePath(String(s))) as Node3D
		var gap := _near(det_tris, h.position) if h != null else INF
		att.append("%s %.3f (original %.3f)" % [s, gap, _near(orig_tris, h.position)])
		if gap > (TIP_M if String(s) in ["StationA", "StationI"] else ATTACH_M):
			floating.append(String(s))
	print("stations (name, gap to the body m): ", ", ".join(att))
	check(
		floating.is_empty(),
		"on: every station has its pylon or rail (within %.2f m, tips %.2f m; none: %s)" % [ATTACH_M, TIP_M, floating]
	)
	check(on.flames.size() == 1, "on: one afterburner nozzle")

	# Animation: airborne gear up (legs and open doors hidden, closed doors shown), ground start gear down.
	check(
		not on.part_node("LdgL").visible and not on.part_node("LdgDr").visible and on.part_node("LdgDrUp").visible,
		"airborne: gear and open doors hidden, closed doors shown"
	)
	check(
		again.part_node("LdgL").visible and again.part_node("LdgDr").visible and not again.part_node("LdgDrUp").visible,
		"ground: gear and open doors shown, closed doors hidden"
	)
	var sb: Node3D = on.part_node("SpdbrU")
	var b0 := sb.transform.basis
	on.update({"brakes": false}, 0.0)
	on.update({"brakes": true}, 0.0)
	on.settle()
	check(not sb.transform.basis.is_equal_approx(b0), "speed brakes open")
	var fl: Node3D = on.part_node("AilerL")
	var f0 := fl.transform.basis
	on.update({"flaps": 1.0}, 0.0)
	on.settle()
	check(not fl.transform.basis.is_equal_approx(f0), "flaperons droop")
	# Jets share the parsed meshes; what changes one jet's look replaces its own mesh (night-light points here).
	var mi_a := on.part_node("ElevaL") as MeshInstance3D
	var mi_b := again.part_node("ElevaL") as MeshInstance3D
	check(mi_a.mesh == mi_b.mesh, "two detailed jets share one mesh")
	var holder := Node3D.new()
	mi_a.owner = null
	mi_a.reparent(holder, false)
	load("res://shared/terrain/night_lights.gd").to_points(holder, StandardMaterial3D.new())
	check(
		mi_a.mesh != mi_b.mesh and mi_b.mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES,
		"changing one jet's mesh leaves the other's"
	)
	holder.free()
	on.free()
	again.free()
	orig_scene.free()

	_check_stores()
	await _check_f15(false)
	await _check_f15(true)
	_check_mig29()

	# In a mission: the player's and the AI's F-16s.
	var tv := await start_mission(231)
	await frames(5)
	check(
		tv.aircraft != null and tv.aircraft.find_child("LdgDrUp", true, false) != null,
		"mission 231: the player's F-16 is detailed"
	)
	var ai := 0
	for n in tv.find_children("f16", "Node3D", true, false):
		if n != tv.aircraft and n.find_child("LdgDrUp", true, false) != null:
			ai += 1
	check(ai > 0, "mission 231: the AI's F-16s are detailed (%d)" % ai)
	settings().models = "original"


## The detailed F-15 (docs/aircraft-models.md §6), made by setup under assets/ (skipped when setup has not made it):
## the original without it or with the switch off; on, the setup's model with every node of the original, the helpers
## at the original's, the hinges on their parts with axes near the original's, both afterburners on their nozzles,
## LODs and compressed textures, and the player's F-15 in mission 311. With `raam` the F-15I (Extras "F-15 version" on
## Ra'am, §6.7): the same checks, its model with Models on Original too.
func _check_f15(raam: bool) -> void:
	var f15 := "controllableplanes/f15/f15_h.gltf"
	var path: String = settings().assets_dir().path_join(
		settings().airframe_def("f15i").model if raam else Gltf.DETAILED["f15_h.gltf"]
	)
	var jet := "F-15I" if raam else "F-15"
	settings().f15_variant = "raam" if raam else "baz"
	settings().models = "original"
	if not FileAccess.file_exists(path):
		check(Gltf.detailed(f15) == "", "%s: not made by setup, the original" % jet)
		settings().f15_variant = "baz"
		return
	check(Gltf.detailed(f15) == (path if raam else ""), "%s, Models Original: %s" % [jet, Gltf.detailed(f15)])
	settings().models = "detailed"
	check(Gltf.detailed(f15) == path, "%s, Models Detailed: its model" % jet)
	var od: Dictionary = aircraft_model.load_descriptor("f15")
	var orig_scene: Node3D = Gltf.instance(
		Gltf.open(settings().assets_dir().path_join("converted/planes/f15").path_join(od.model))
	)
	var orig_root := orig_scene.find_child("f15", true, false) as Node3D
	var on: Node3D = aircraft_model.create("f15", 110, false)
	var down: Node3D = aircraft_model.create("f15", 110, true)
	check(on != null and on.find_child("LdgDrUp", true, false) != null, "%s on: the setup's model loads" % jet)
	var tris := _tris(on)
	check(tris > 30000 and tris < 70000, "%s on: %d triangles (original %d)" % [jet, tris, _tris(orig_scene)])
	var fr: Node3D = on.root_frame
	var missing := []
	var far := []
	var report := []
	for n in orig_root.get_children():
		var name := String(n.name)
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null:
			missing.append(name)
		elif not od.parts.has(name) and not od.parts.has(name.left(-1)):
			if mine.position.distance_to((n as Node3D).position) > HELPER_M:
				far.append(name)
	check(missing.is_empty(), "F-15 on: every node of the original (missing %s)" % [missing])
	check(far.is_empty(), "F-15 on: helpers within %.2f m of the original's (off: %s)" % [HELPER_M, far])
	var bad := []
	for name in od.parts:
		var p: Dictionary = od.parts[name]
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null or p.axis == null:
			continue
		var oa := Vector3(p.axis[0], p.axis[1], p.axis[2]).normalized()
		var ma := Vector3(on.desc.parts[name].axis[0], on.desc.parts[name].axis[1], on.desc.parts[name].axis[2])
		var deg := rad_to_deg(oa.angle_to(ma))
		report.append("%s %.1f°" % [name, deg])
		var box := _box(mine, mine).grow(HINGE_M)
		if deg > F15_AXIS_DEG or box.size == Vector3.ZERO or not box.has_point(Vector3.ZERO):
			bad.append(name)
	print("F-15 hinges (axis angle to the original's): ", ", ".join(report))
	check(bad.is_empty(), "F-15 on: pivots on their parts, axes within %.0f° (outside: %s)" % [F15_AXIS_DEG, bad])
	var body_tris: PackedVector3Array = (fr as MeshInstance3D).mesh.get_faces()
	var gaps := []
	var floating := []
	for s in ["StationB", "StationE", "StationH"]:
		var gap := _near(body_tris, (fr.get_node(s) as Node3D).position)
		gaps.append("%s %.3f" % [s, gap])
		if gap > ATTACH_M:
			floating.append(s)
	print("F-15 pylons (station, gap m): ", ", ".join(gaps))
	check(floating.is_empty(), "F-15 on: the pylons under their stations (none: %s)" % [floating])
	check(
		on.flames.size() == 2 and on.desc.engines.right != od.engines.right,
		"F-15 on: two afterburners at the detailed nozzles (%s, %s)" % [on.desc.engines.left, on.desc.engines.right]
	)
	var tex := _albedo(on)
	check(
		tex != null and tex.get_width() == 2048 and tex.get_image().is_compressed(),
		"F-15 on: the 2048 px livery compressed (%s)" % (tex.get_image().get_format() if tex != null else -1)
	)
	check(
		not on.part_node("LdgL").visible and on.part_node("LdgDrUp").visible and on.part_node("SpdbrU").visible,
		"F-15 airborne: gear hidden, doors shut, the speed brake shown shut"
	)
	check(
		down.part_node("LdgL").visible and down.part_node("LdgDr").visible and not down.part_node("LdgDrUp").visible,
		"F-15 ground: gear and open doors shown"
	)
	on.free()
	down.free()
	orig_scene.free()
	settings().jet_id = 0
	var tv := await start_mission(311)
	await frames(5)
	check(
		(
			tv.aircraft != null
			and String(tv.aircraft.name) == "f15"
			and tv.aircraft.find_child("LdgDrUp", true, false) != null
		),
		"mission 311: the player's %s is detailed" % jet
	)
	settings().jet_id = -1
	settings().f15_variant = "baz"


## The detailed MiG-29 (docs/aircraft-models.md §7): the original with the switch off; on, the FlightGear MiG-29
## 9-12 with every node of the original, the helpers at the original's, each hinge on its part with an axis near the
## original's, two afterburners on its nozzles, the gear and doors' visibility, compressed textures; the gaps
## between the wing stations and the skin are printed.
func _check_mig29() -> void:
	var mig := "groundforces/mig29/mig29_h.gltf"
	settings().models = "original"
	check(Gltf.detailed(mig) == "", "MiG-29 off: the original")
	settings().models = "detailed"
	check(Gltf.detailed(mig) == Gltf.DETAILED["mig29_h.gltf"], "MiG-29 on: %s" % Gltf.detailed(mig))
	var od: Dictionary = aircraft_model.load_descriptor("mig29")
	var orig_scene: Node3D = Gltf.instance(
		Gltf.open(settings().assets_dir().path_join("converted/planes/mig29").path_join(od.model))
	)
	var orig_root := orig_scene.find_child("mig29", true, false) as Node3D
	var on: Node3D = aircraft_model.create("mig29", 180, false)
	var down: Node3D = aircraft_model.create("mig29", 180, true)
	check(on != null and on.find_child("LdgDrUp", true, false) != null, "MiG-29 on: the detailed model loads")
	var tris := _tris(on)
	check(tris > 15000 and tris < 40000, "MiG-29 on: %d triangles (original %d)" % [tris, _tris(orig_scene)])
	var fr: Node3D = on.root_frame
	var missing := []
	var far := []
	for n in orig_root.get_children():
		var name := String(n.name)
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null:
			missing.append(name)
		elif not od.parts.has(name) and not od.parts.has(name.left(-1)):
			if mine.position.distance_to((n as Node3D).position) > HELPER_M:
				far.append(name)
	check(missing.is_empty(), "MiG-29 on: every node of the original (missing %s)" % [missing])
	check(far.is_empty(), "MiG-29 on: helpers within %.2f m of the original's (off: %s)" % [HELPER_M, far])
	var bad := []
	var report := []
	for name in od.parts:
		var p: Dictionary = od.parts[name]
		var mine := fr.get_node_or_null(NodePath(name)) as Node3D
		if mine == null or p.axis == null:
			continue
		var oa := Vector3(p.axis[0], p.axis[1], p.axis[2]).normalized()
		var ma := Vector3(on.desc.parts[name].axis[0], on.desc.parts[name].axis[1], on.desc.parts[name].axis[2])
		var deg := rad_to_deg(oa.angle_to(ma))
		report.append("%s %.1f°" % [name, deg])
		var box := _box(mine, mine).grow(HINGE_M)
		# The main legs swing forward and turn as they fold (FlightGear's slanted hinge; the original's is lateral).
		var max_deg := MIG29_GEAR_DEG if name in ["LdgL", "LdgR"] else F15_AXIS_DEG
		if deg > max_deg or box.size == Vector3.ZERO or not box.has_point(Vector3.ZERO):
			bad.append(name)
	print("MiG-29 hinges (axis angle to the original's): ", ", ".join(report))
	check(bad.is_empty(), "MiG-29 on: pivots on their parts, axes near the original's (outside: %s)" % [bad])
	var body_tris: PackedVector3Array = (fr as MeshInstance3D).mesh.get_faces()
	var gaps := []
	var floating := []
	for s in [
		"StationA", "StationB", "StationC", "StationD", "StationE", "StationF", "StationG", "StationH", "StationI"
	]:
		var gap := _near(body_tris, (fr.get_node(s) as Node3D).position)
		gaps.append("%s %.3f" % [s, gap])
		if gap > ATTACH_M:
			floating.append(s)
	print("MiG-29 stations (gap to the skin, m): ", ", ".join(gaps))
	check(floating.is_empty(), "MiG-29 on: a pylon on every station (none: %s)" % [floating])
	check(on.flames.size() == 2, "MiG-29 on: two afterburners (%s, %s)" % [on.desc.engines.left, on.desc.engines.right])
	var tex := _albedo(on)
	check(tex != null and tex.get_image().is_compressed(), "MiG-29 on: its textures compressed")
	check(
		not on.part_node("LdgL").visible and on.part_node("LdgDrUp").visible and not on.part_node("Parach").visible,
		"MiG-29 airborne: gear hidden, doors shut, no chute"
	)
	check(
		down.part_node("LdgL").visible and down.part_node("LdgDr").visible and not down.part_node("LdgDrUp").visible,
		"MiG-29 ground: gear and open doors shown"
	)
	on.free()
	down.free()
	orig_scene.free()


## The detailed stores (Gltf.STORES, docs/aircraft-models.md §5): each on its original's axis (STORE_AXIS_M) or top and
## length (STORE_LEN, the laser bombs longer: the Paveway kit on the plain bomb), with LODs and BC1 textures, the
## original drawn beyond PlayerWeapons.STORE_LOD_M; the Hawk SAM keeps the original AGM-88.
func _check_stores() -> void:
	var pw: GDScript = load("res://shared/weapons/player_weapons.gd")
	var paths: Array = (
		settings()
		. load_json(settings().assets_dir().path_join("converted/objects/objects.json"))
		. get("default6_1.bdb", {})
		. values()
	)
	paths.append_array(Gltf.STAND_INS.keys())  # the Sufa's (their own size: the length check skips them)
	check(Gltf.detailed("weapons/f16ftk/f16ftk_m.gltf").ends_with("/f16ftk.glb"), "the 370 gal tank in its old paint")
	var bad := []
	for f in Gltf.STORES:
		var path := ""
		for p in paths:
			if String(p).get_file() == f and not String(p).begins_with("groundforces/"):
				path = p
		if path == "":  # ours (the modern weapons' stores, weapons/sufa/): no original bdb model to compare with
			continue
		var orig := _store_box(pw._instance(path, false))
		var node: Node3D = pw._instance(path)
		var hd := _store_box(node)
		var lods := 0
		var compressed := true
		var far := 0
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if mi.visibility_range_begin > 0.0:
				far += 1
				continue
			lods += (RenderingServer.mesh_get_surface(mi.mesh.get_rid(), 0).get("lods", []) as Array).size()
			for si in mi.mesh.get_surface_count():
				var t := (mi.mesh.surface_get_material(si) as BaseMaterial3D).albedo_texture
				compressed = compressed and t.get_image().is_compressed()
		var len_k := hd.size.z / orig.size.z
		var axis := Vector2(hd.get_center().x - orig.get_center().x, hd.get_center().y - orig.get_center().y)
		print(
			(
				"  store %s: length x%.3f, axis off %.3f m, top %+.3f m, %d LODs"
				% [f, len_k, axis.length(), hd.end.y - orig.end.y, lods]
			)
		)
		if (
			(absf(len_k - 1.0) > STORE_LEN and not "lb" in f and not Gltf.STAND_INS.has("weapons/sufa/" + f))
			or (axis.length() > STORE_AXIS_M and absf(hd.end.y - orig.end.y) > STORE_TOP_M)
			or lods == 0
			or not compressed
			or far == 0
		):
			bad.append(f)
		node.free()
	check(
		bad.is_empty(),
		"on: detailed stores on their originals' axis and length, LODs, BC1, far original (bad: %s)" % [bad]
	)
	_check_rack(pw)
	var db: RefCounted = load("res://shared/weapons/weapon_db.gd").create(
		settings().load_json(settings().assets_dir().path_join("converted/missions/default6_1.bdb.json"))
	)
	var hawk := {}
	var harm := {}
	for w in db.weapons.values():
		if w.name == "Hawk":
			hawk = w
		elif w.name == "AGM88":
			harm = w
	check(
		not hawk.get("detailed", true) and harm.get("detailed", false), "on: the Hawk keeps the original AGM-88 model"
	)


## Four GBU-39s on a station (Gltf.RACKS): their BRU-61/A over them at its real 3.63 m, centred on the four slots, its
## bottom on the bombs' tops (within 5 cm), drawn to STORE_LOD_M only; the bombs drawn under it (within its length and
## width), one in each quarter as their slots.
func _check_rack(pw: GDScript) -> void:
	var path := "weapons/sufa/gbu39_m.gltf"
	var slots := [Vector3(-0.3, -1, -2), Vector3(-0.3, -1, 2), Vector3(0.3, -1, -2), Vector3(0.3, -1, 2)]
	var nodes := []
	for s in slots:
		var n: Node3D = pw._instance(path)
		n.position = s
		nodes.append(n)
	var rack: Node3D = pw._rack({"w": {"model_path": path}, "slots": slots, "index": 2}, nodes)
	var ok := rack != null
	if ok:
		var box: AABB = rack.transform * Gltf.model_aabb(rack)
		var top := _store_box(nodes[0]).end.y - 1.0
		print("  rack: %s, store top %.3f" % [box, top])
		ok = (
			absf(box.get_center().z) < 0.01
			and absf(box.size.z - 3.63) < 0.05
			and nodes.all(func(n): return absf(n.position.z) < 1.0 and absf(n.position.x) < 0.2)
			and signf(nodes[0].position.x) == signf(slots[0].x)
			and signf(nodes[1].position.z) == signf(slots[1].z)
			and absf(box.position.y - top) < 0.05
			and rack.get_meta("station") == 2
			and (
				(
					(rack.find_children("*", "GeometryInstance3D", true, false)[0] as GeometryInstance3D)
					. visibility_range_end
				)
				== pw.STORE_LOD_M
			)
		)
		rack.free()
	for n in nodes:
		n.free()
	check(ok, "on: four GBU-39s get their BRU-61/A rack over the slots")


## The merged bounds of a store's meshes (its `pilon` helper and far LOD left out).
func _store_box(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or String(mi.name).to_lower() == "pilon" or mi.visibility_range_begin > 0.0:
			continue
		var b := _xf(mi, n) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## The highest point of `tris` (frame of the root) straight under (x, `aft` m behind the eye), above the eye's height.
func _top(tris: PackedVector3Array, eye: Vector3, x: float, aft: float) -> float:
	var from := Vector3(x, eye.y + 10.0, eye.z + aft)
	var best := -INF
	for i in range(0, tris.size(), 3):
		var hit = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, tris[i], tris[i + 1], tris[i + 2])
		if hit != null:
			best = maxf(best, (hit as Vector3).y - eye.y)
	return best


## The distance from `p` to the nearest triangle of `tris` along the six axes (INF: none).
func _near(tris: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for dir: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		for i in range(0, tris.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(p, dir, tris[i], tris[i + 1], tris[i + 2])
			if hit != null:
				best = minf(best, p.distance_to(hit))
	return best


func _names(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if not String(c.name).begins_with("Afterburner_"):  # added by AircraftModel
			out.append(String(c.name))
	out.sort()
	return out


func _tris(n: Node) -> int:
	var t := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or String(mi.name).begins_with("Afterburner_"):
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


func _albedo(n: Node) -> Texture2D:
	var best: Texture2D = null
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if (
				m != null
				and m.albedo_texture != null
				and (best == null or m.albedo_texture.get_width() > best.get_width())
			):
				best = m.albedo_texture
	return best


## `n`'s transform relative to `frame` (outside the tree).
func _xf(n: Node3D, frame: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != frame:
		t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


## The merged bounds of the meshes of `n` in `frame` (`deep` false: only `n`'s own mesh).
func _box(n: Node3D, frame: Node3D, deep := true) -> AABB:
	var list: Array = n.find_children("*", "MeshInstance3D", true, false) if deep else []
	if n is MeshInstance3D:
		list.append(n)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in list:
		if mi.mesh == null or String(mi.name).begins_with("Afterburner_"):
			continue
		var b := _xf(mi, frame) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _material_with(n: Node, tex: Texture2D) -> BaseMaterial3D:
	for mi: MeshInstance3D in (
		n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else [])
	):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and m.albedo_texture == tex:
				return m
	return null
