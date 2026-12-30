# The daylight look (docs/rendering.md §1.11), headless: every baked contact shade fits its model; on the Sufa by day
# each part shows, at night none is left, and use() turns the jet's paint back to its own materials.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --log-file <temp> --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_real_look.gd
extends "res://../tests/godot/base.gd"

const Gltf := preload("res://shared/util/gltf.gd")

const JETS := [
	"res://shared/extra/models/f16/f16i.glb",
	"res://shared/extra/models/f16/f16d.glb",
	"res://shared/extra/planes/f35i/f35i.gltf",
	"res://../assets/converted/own/planes/f15c/f15c.glb",
	"res://../assets/converted/own/planes/f15i/f15i.glb",
]


func run() -> void:
	await require_data()
	var look: GDScript = load("res://shared/util/real_look.gd")
	var s := settings()
	check(s.real_look(), "Modern IAF has the look")
	check(not load("res://shared/settings.gd").new().real_look(), "the 1998 game has not")
	var tank: String = Gltf.detailed("weapons/f16ftk/f16ftk_m.gltf")
	check(
		tank.ends_with("/f16ftk370.glb") and FileAccess.file_exists(tank), "the 370 gal tank painted after photographs"
	)
	for path in JETS:
		var full: String = s.disk_path(path) if path.begins_with("res://../") else path
		var parsed: Array = Gltf._parse(full)
		check(parsed.size() == 2 and parsed[1].has_meta("shaded"), "%s: its baked shade fits" % path.get_file())
	s.set_jet("f16i")
	s.sim_jet = "f16i"
	var id := sim_mission("ramon_free")
	var fc := {"flight": 1, "home": "Ramon", "area": "desert", "seed": 7, "start": "air", "year": 2026}
	fc.merge({"start_day": 80, "start_min": 720})
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start set up")
	s.free_combat = fc
	var tv = await start_mission(id)
	s.mission_files_override = []
	await _at(tv, 12.0)
	var env: Environment = tv.get_world_3d().environment
	check(look.day == 1.0 and env.adjustment_enabled, "on at noon")
	var noon := env.ambient_light_color
	var shaded := 0
	for d: Array in look._dressed:
		var mi: MeshInstance3D = d[0].get_ref()
		var own := d[3] as BaseMaterial3D  # the Sufa's paint has its own wear: the shade alone
		if mi != null and (own.ao_on_uv2 if own != null else d[3].get_shader_parameter("baked_ao")):
			check(mi.mesh.surface_get_format(d[1]) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0, "%s has its shade" % mi.name)
			shaded += 1
	check(shaded > 0, "%d painted surfaces with their contact shade" % shaded)
	var paint: Array = look._dressed.filter(func(d): return d[3].get_meta("base").resource_name == "f16d_paint")
	check(not paint.is_empty() and paint.all(func(d): return d[3] is BaseMaterial3D), "the Sufa: no shared wear")
	look.use(tv, [])
	await _at(tv, 12.0)
	check(env.ambient_light_color.v > noon.v and not env.adjustment_enabled, "off: the old light")
	for d: Array in look._dressed:
		if d[0].get_ref() != null:
			check(d[0].get_ref().get_surface_override_material(d[1]) == d[2], "off: the jet's own paint")
			break
	look.use(tv, look.PARTS)
	await _at(tv, 22.0)
	check(look.day == 0.0 and not env.adjustment_enabled, "nothing left at night")
	for d: Array in look._dressed:
		check(d[0].get_ref().get_surface_override_material(d[1]) == d[2], "the jet's own paint at night")
		break
	await _at(tv, 12.0)
	var jet: Node = tv.rig
	var mine: Array = look._dressed.filter(func(d): return jet.is_ancestor_of(d[0].get_ref()))
	check(not mine.is_empty(), "the player's jet has the look")
	jet = mine[0][0].get_ref().get_parent()
	tv._burned_copy(jet, 0.5, 10.0)
	for d: Array in mine:
		check(d[0].get_ref() == null, "burnt: the look is off it")
		break
	var dark := 0
	for mi: MeshInstance3D in jet.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var m := mi.get_active_material(k) as BaseMaterial3D
			dark += int(m != null and m.vertex_color_use_as_albedo)
	check(dark > 0, "%d surfaces show the burn's dark" % dark)
	tv.queue_free()
	await frames(3)


func _at(tv: Node, hour: float) -> void:
	tv.runtime.misc["0x460"] = hour * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	await frames(10)
