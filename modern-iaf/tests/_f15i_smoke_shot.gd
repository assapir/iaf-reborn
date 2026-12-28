# Dev helper (not run by tools/test.sh): the smoke in the F-15I's cockpit and the slipway's floodlight in a real render,
# its Scramble in the air. SHOT_OUT/<name>.png:
#   before_ / after_ smoke_<view>   the cockpit's own view (hud), from the seat (seat), at 22:00 (night)
#   after_smoke_notebook            the notebook raised and a radio line in the smoke
#   before_ / after_ flood_<view>   22:00, the slipway from the boom's place and from the side: the floodlight that lit
#                                   the skin round the opening (1.2 m, all round) and the narrow one
# Prints the smoke's GPU cost: the root view's time with and without it, turn about.
#   (run as _f15i_failures_shot.gd)
extends "res://tests/_f15i_failures_shot.gd"


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.sim_jet = "f15i"
	s.language = "en"
	s.show_info = false
	s.invulnerable = true
	s.mpd_frame = true
	await _start(600)
	await _pair("hud")
	await _cost()
	var c: Control = tv.cockpit
	var focal: float = c.focal_3d
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(83.3) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(-1.98), deg_to_rad(-4.41))
	await _pair("seat")
	c.focal_3d = focal
	tv.views.snap = null
	tv.addon.ui.visible = true
	var kb: Node = tv.addon.kneeboard
	if not kb.raised:
		kb.toggle()
	tv._on_subtitle("Kidon 1, Tower, cleared to land runway 28 left")
	tv.g_effects.smoke_shown = 1.0
	await fly(tv, 1.0)
	await save_shot(_dir.path_join("after_smoke_notebook.png"))
	tv.queue_free()
	await frames(5)
	await _start(1320)
	await _pair("night")
	await _flood()
	s.mpd_frame = false


func _pair(name: String) -> void:
	for on in [false, true]:
		tv.g_effects.smoke_shown = 1.0 if on else 0.0
		await fly(tv, 0.6)
		await save_shot(_dir.path_join("%s_smoke_%s.png" % ["after" if on else "before", name]))
	tv.g_effects.smoke_shown = 0.0


func _cost() -> void:
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := [[], []]
	for k in 40:
		var on := k % 2
		tv.g_effects.smoke_shown = float(on)
		await frames(6)
		for i in 10:
			await frames(1)
			ms[on].append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	for m: Array in ms:
		m.sort()
	var mid := func(m: Array) -> float: return m[m.size() / 2]
	var cost: float = mid.call(ms[1]) - mid.call(ms[0])
	print("SMOKE GPU ms: %.2f without, %.2f with, cost %.3f" % [mid.call(ms[0]), mid.call(ms[1]), cost])


func _flood() -> void:
	tv._command([296, 1, 0])  # the slipway door open
	await fly(tv, 2.0)
	var lights: Node3D = tv.find_child("ArDoor", true, false).get_node("Lights")
	var now: SpotLight3D = lights.find_children("*", "SpotLight3D", false, false)[0]
	var was := OmniLight3D.new()
	was.position = Vector3(0.0, 0.25, now.position.z)
	was.light_color = now.light_color
	was.light_energy = now.light_energy
	was.light_specular = 0.0
	was.omni_range = 1.2
	lights.add_child(was)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	for name in VIEWS:
		_view = VIEWS[name]
		for on in [false, true]:
			was.visible = not on
			now.visible = on
			await frames(20)
			await save_shot(_dir.path_join("%s_flood_%s.png" % ["after" if on else "before", name]))
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
