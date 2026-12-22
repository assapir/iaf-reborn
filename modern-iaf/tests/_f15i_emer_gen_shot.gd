# Dev helper (not run by tools/test.sh): the F-15I on its emergency generator alone (TO 1F-15E-1 p. 3-23, docs/f15i.md
# §4.2), in a real render: the Ra'am placed airborne at 10,000 ft over Hatzerim (test_failures.gd's `_air`), both main
# generators failed (the lesson's gen_both), 3 s on. Pictures (SHOT_OUT): f15i_emer_gen_panel.png, the panel from the
# F-15E photo's camera (_f15i_cockpit_shot.gd "photo"), and f15i_emer_gen_hud.png, ahead through the HUD.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_emer_gen_shot.gd
extends "res://tests/test_failures.gd"

## [name, head yaw, head pitch, view across (0 the wide view)] deg, as _f15i_cockpit_shot.gd's VIEWS.
const SHOTS := [["panel", -1.98, -4.41, 83.3], ["hud", 0.0, 0.0, 0.0]]
const PHOTO_LEAN := Vector3(-0.0125, 0.009, 0.029) * 0.5


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-emer-gen-%d" % OS.get_process_id())
	settings().show_info = false
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var tv := await _start("hatzerim_free")
	tv.addon.rules = {}
	tv.addon.ui.visible = false
	await _air(tv)
	await ground_streamed(tv, 30000, 10)
	await _fail(tv, "gen_both")
	await fly(tv, 3.0)
	print("SHOT power ", tv.flight.twin_power(), " emer_gen_only ", tv.cockpit.state.get("emer_gen_only"))
	for v in SHOTS:
		tv.views.lean_to = PHOTO_LEAN if v[0] == "panel" else null
		var cp = tv.cockpit
		cp.focal_3d = cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[3]) / 2.0) if v[3] > 0.0 else 0.0
		tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
		await fly(tv, 0.6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("f15i_emer_gen_%s.png" % v[0]))
		print("SHOT ", v[0])
