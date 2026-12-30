# The F-16 cockpits' small details (modern-iaf/docs/cockpit.md §5.16), headless: the Sufa and the Barak have them, the
# 1998 game not; their parts lie on the cockpit; the glasses mirror by day only; use(false) leaves the cockpit as made.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --log-file <temp> --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_cockpit_details.gd
extends "res://../tests/godot/base.gd"

const JETS := {"f16i": ["ramon_free", "Ramon"], "f16d": ["ramat_david_free", "David"]}


func run() -> void:
	await require_data()
	var s := settings()
	check(s.cockpit_details(), "Modern IAF has the details")
	check(not load("res://shared/settings.gd").new().cockpit_details(), "the 1998 game has not")
	for jet: String in JETS:
		s.set_jet(jet)
		s.sim_jet = jet
		var id := sim_mission(JETS[jet][0])
		var fc := {"flight": 1, "home": JETS[jet][1], "area": "desert", "seed": 7, "start": "air", "year": 2026}
		fc.merge({"start_day": 80, "start_min": 720})
		check(load("res://flight/fly.gd").prepare_free(id, fc), "%s: the start set up" % jet)
		s.free_combat = fc
		var tv = await start_mission(id)
		s.mission_files_override = []
		check(not tv.flight.state().on_ground, "%s: in the air, its systems on" % jet)
		await _details(tv, jet)
		tv.queue_free()
		await frames(3)


func _details(tv: Node, jet: String) -> void:
	var c: Node = tv.cockpit_3d
	var d = c.details
	check(d != null, "%s: the details are on" % jet)
	if d == null:
		return
	var body: MeshInstance3D = c.find_child("f16_cockpit3d_body", true, false)
	var room := body.get_aabb().grow(0.02)
	var to_body := body.global_transform.affine_inverse()
	for name in ["DETAIL_marks", "DETAIL_fittings", "DETAIL_glass"]:
		var mi: MeshInstance3D = c.find_child(name, true, false)
		check(
			mi != null and room.encloses(to_body * mi.global_transform * mi.get_aabb()), "%s: %s in place" % [jet, name]
		)
	check(d._worn.size() > 20, "%s: %d materials worn" % [jet, d._worn.size()])
	check(d._worn[0].get_shader_parameter("wear").get_width() == 2048, "%s: the wear map loads" % jet)
	var fitting: MeshInstance3D = c.find_child("DETAIL_fittings", true, false)
	check(fitting.mesh.surface_get_material(0) in c._lit_mats, "%s: the fittings take the cockpit's fill" % jet)
	var glass: ShaderMaterial = d._glasses[0]
	for hour in [12.0, 22.0]:
		tv.runtime.misc["0x460"] = hour * 3600.0 - tv.runtime.now
		tv._tod_t = -INF
		tv._tod_cockpit_set = false
		await frames(10)
		var sky: Vector3 = glass.get_shader_parameter("sky")
		check(c.cockpit.night == (hour == 22.0), "%s: the cockpit's night at %d:00" % [jet, hour])
		check((sky.length() > 0.1) == (hour == 12.0), "%s: at %d:00 the glass mirrors %s" % [jet, hour, sky])
	d.use(false)
	check(not fitting.is_visible_in_tree() and d._worn[0].get_shader_parameter("worn") == 0.0, "%s: off" % jet)
	check(d._hosts.all(func(h): return h[0].next_pass == null), "%s: off: no pass left" % jet)
	var plain: Texture2D = d._seats[0][0].albedo_texture
	d.use(true)
	check(d._hosts.all(func(h): return h[0].next_pass == h[1]), "%s: on again" % jet)
	check(d._seats[0][0].albedo_texture not in [plain, null], "%s: the seat's folded sheet" % jet)
