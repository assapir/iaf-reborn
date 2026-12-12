# Real-render pictures of the ground east of the theatre on the maps (modern-iaf/docs/terrain.md §18.3): the
# briefing's map of Ramon's take-off (2012) zoomed out to the whole map and centred on Iran's west, and the F-16I's
# HSD (the right MFD, zoomed by command 207) in flight west of Lake Urmia, heading east.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- \
#     --log-file <t> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_epic_fury_maps_shot.gd
# Writes SHOT_OUT/brief_all.png, brief_iran.png, hsd_urmia.png.
extends "res://../tests/godot/base.gd"

const MISSIONS := "converted/modern-iaf/missions"
## UTM 36N (gdaltransform EPSG:4326 -> EPSG:32636).
const URMIA_WEST := Vector2(1566391, 4224810)  # 45.05° E, 37.55° N
const HAMADAN := Vector2(1923809, 3962392)  # 48.5° E, 34.8° N


func run() -> void:
	await require_data()
	var out := OS.get_environment("SHOT_OUT")
	check(out != "", "SHOT_OUT is set")
	DirAccess.make_dir_recursive_absolute(out)
	var s := settings()
	s.show_info = false
	s.language = "en"
	s.sim_jet = "f16i"
	await _briefing(s, out)
	await _hsd(s, out)


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)


func _briefing(s: Node, out: String) -> void:
	load("res://tests/test_front_end.gd").fixture(s)
	var fe: Control = load("res://main.tscn").instantiate()
	root.add_child(fe)
	await frames(5)
	fe.mission_i = 1
	fe.show_page("mission")
	await frames(12)
	var map: Control = fe.find_child("PageMap", true, false)
	map.zoom = map._zoom_min()
	map._clamp()
	await _settled(map)
	await _save(out.path_join("brief_all.png"))
	var e: Array = map.data.extent
	map.center = Vector2(HAMADAN.x - float(e[0]), float(e[3]) - HAMADAN.y)
	map.zoom = maxf(map._zoom_min(), map._zoom_min() * 6.0)
	map._clamp()
	await _settled(map)
	await _save(out.path_join("brief_iran.png"))
	fe.queue_free()
	await frames(3)


func _hsd(s: Node, out: String) -> void:
	var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join("ramon_range.json"))
	load("res://flight/fly.gd").set_jet(m)
	s.mission_files_override = [{"name": "ramon_range", "data": m}]
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	tv.addon.kneeboard.set_raised(false)
	tv.addon.result = {"pass": true}  # no scoring: the flight does not end
	var pos: Vector3 = tv.world_to_scene(Vector3(URMIA_WEST.x, URMIA_WEST.y, 6000.0))
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(220, 0, 0), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8
	await create_timer(6.0).timeout
	tv._press([207, 1, 0])
	await create_timer(1.0).timeout
	await _save(out.path_join("hsd_urmia.png"))


## Once the view's tiles are in.
func _settled(map: Control) -> void:
	for i in 600:
		await frames(1)
		if not map._view_dirty and map._want.is_empty() and map._jobs.is_empty():
			break
	await frames(3)
