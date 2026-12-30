# Dev helper (not run by tools/test.sh): the F-15I's canopy bow mirrors (docs/f15i.md §4.1) in a real render, on its
# Scramble air start: SHOT_OUT/<name>_<day|dusk|night>.png.
#   bow            the whole bow (_f15i_lights_shot.gd's camera), level
#   seat           the whole front from the seat, the camera of the photo "F-15e cockpit.jpg"
#   middle, left   one mirror close
#   bow_bank, middle_bank, left_bank   banked 45 degrees right
#   bow_up         the nose 15 degrees up
#   wing           the left wing seen directly (its light to compare)
#   bow_edge, bow_iran   the nose up at Israel's east edge and over Iran (the other theatre's photo)
#   ahead_bank     the view ahead in the same bank (the horizon's slope to compare)
#   jet            the picture of the jet aft that the mirrors draw from
# SHOT_WHEN=<day|dusk|night>: only that. SHOT_ONLY=<name>[,<name>…]: only those.
# BENCH=1: no pictures; the GPU ms of the glass over a plain metal's in "middle", where the mirror
# fills a quarter of the window, and of one taking of the jet's picture.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_mirrors_shot.gd
extends "res://tests/_f15i_lights_shot.gd"

const HOURS := {"day": 600, "dusk": 1010, "night": 1320}
## [head yaw, head pitch over the cockpit's look-down, view across] deg; the bank, the pitch; the place (world).
const VIEWS := {
	"bow": [0.0, 26.0, 75.0, 0.0, 0.0],
	"seat": [-1.98, -4.41, 83.3, 0.0, 0.0],
	"middle": [0.0, 28.5, 26.0, 0.0, 0.0],
	"left": [-39.0, 10.0, 30.0, 0.0, 0.0],
	"bow_bank": [0.0, 26.0, 75.0, 45.0, 0.0],
	"middle_bank": [0.0, 28.5, 26.0, 45.0, 0.0],
	"left_bank": [-39.0, 10.0, 30.0, 45.0, 0.0],
	"bow_up": [0.0, 26.0, 75.0, 0.0, 15.0],
	"ahead_bank": [0.0, 8.0, 75.0, 45.0, 0.0],
	"wing": [-125.0, 5.0, 60.0, 0.0, 0.0],
	"bow_edge": [0.0, 26.0, 75.0, 0.0, 15.0, Vector3(848000, 3520000, 6000)],
	"bow_iran": [0.0, 26.0, 75.0, 0.0, 15.0, Vector3(1800000, 3860000, 6000)],
}


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.sim_jet = "f15i"
	s.show_info = false
	s.invulnerable = true
	for when: String in HOURS:
		_when = when
		if OS.get_environment("SHOT_WHEN") in ["", when]:
			await _flight(HOURS[when])


func _flight(start_min: int) -> void:
	var s := settings()
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": start_min, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	await fly(tv, 3.0)
	c3d = tv.cockpit_3d
	c = tv.cockpit
	if OS.get_environment("BENCH") != "":
		await _bench()
		return
	var only := OS.get_environment("SHOT_ONLY").split(",", false)
	for name: String in VIEWS:
		if only.is_empty() or name in only:
			await _view(name)
	var m: Node = _mirrors()
	var jet: Image = m._view.get_texture().get_image()
	jet.convert(Image.FORMAT_RGBA8)
	jet.linear_to_srgb()
	jet.save_png(_dir.path_join("jet_%s.png" % _when))


## The view `name`, the jet held in its attitude for the picture (the flight stopped, the scene still drawn).
func _view(name: String) -> void:
	var v: Array = VIEWS[name]
	tv.views.lean_to = PHOTO_LEAN if name == "seat" else null
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[2]) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(v[0]), deg_to_rad(v[1]))
	await _hold(v[3], v[4], v[5] if v.size() > 5 else null)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [name, _when]))
	print("SHOT ", name, " ", _when)


## The jet banked and pitched (deg) on its heading, the flight model stopped in that attitude.
func _hold(bank: float, pitch: float, at = null) -> void:
	tv.fm_stopped = false
	await fly(tv, 0.2)
	tv.fm_stopped = true
	var h: float = tv.rig.basis.get_euler(EULER_ORDER_YXZ).y
	tv.rig.basis = Basis.from_euler(Vector3(deg_to_rad(pitch), h, deg_to_rad(-bank)), EULER_ORDER_YXZ)
	if at != null:
		tv.rig.position = tv.world_to_scene(at)
		await ground_streamed(tv, 20000, 30)
	_mirrors()._t = 0.0
	await frames(90)
	check(absf(tv.rig.basis.get_euler(EULER_ORDER_YXZ).x - deg_to_rad(pitch)) < 0.01, "the attitude held")


func _mirrors() -> Node:
	return c3d.get_children().filter(func(n): return n.has_method("_take_jet"))[0]


func _bench() -> void:
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(VIEWS.middle[2]) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(VIEWS.middle[0]), deg_to_rad(VIEWS.middle[1]))
	await _hold(0.0, 0.0)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var m := _mirrors()
	var mi: MeshInstance3D = m._glass
	var si := 0
	while mi.get_surface_override_material(si) != m._mat:
		si += 1
	var old := StandardMaterial3D.new()
	old.metallic = 1.0
	old.roughness = 0.1
	old.albedo_color = Color(0.5, 0.5, 0.5)
	var views := [root.get_viewport_rid(), tv.cockpit_origin.viewport.get_viewport_rid(), m._view.get_viewport_rid()]
	for r in views:
		RenderingServer.viewport_set_measure_render_time(r, true)
	# Old and new in turn, 24 frames each, the first 8 left out; the median of the pairs' differences: the laptop's
	# clocks drift more than the mirrors cost.
	var diff := []
	for k in 160:
		var ms := [0.0, 0.0]
		for new in 2:
			mi.set_surface_override_material(si, m._mat if new else old)
			for i in 24:
				m._t = 100.0
				await process_frame
				if i >= 8:
					ms[new] += RenderingServer.viewport_get_measured_render_time_gpu(views[1]) / 16.0
		diff.append(ms[1] - ms[0])
	diff.sort()
	print("BENCH glass %+.3f ms GPU (quartiles %+.3f %+.3f)" % [diff[80], diff[40], diff[120]])
	var t := []
	var cpu := 0.0
	for i in 150:
		m._t = 0.0
		await process_frame
		if i >= 30:
			t.append(RenderingServer.viewport_get_measured_render_time_gpu(views[2]))
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(views[2]) / 120.0
	t.sort()
	print("BENCH one taking of the jet's picture: %.3f ms GPU, %.3f ms CPU" % [t[60], cpu])
