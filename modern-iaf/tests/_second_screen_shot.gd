# Dev helper (not run by tools/test.sh): the second screen (modern-iaf/docs/cockpit.md §9) on two virtual monitors, the
# Sufa on the Ramon range and the F-35I on the Nevatim range, airborne in the cockpit view:
# - <jet>_main.png: screen 1; <jet>_mfds.png, <jet>_map.png: screen 2 in each mode; sufa_nomap_<lang>.png: the map
#   mode with no MFD on the HSD (its notice);
# - the frame time with the second screen off and on (vsync off), printed as "COST <jet> <mode> ...".
#   GODOT_WINDOW_SCREENS=2 tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_second_screen_shot.gd
extends "res://../tests/godot/base.gd"

## Frames each frame-time sample averages.
const N := 300

var dir := ""


## The mean frame time (ms, wall clock) and the GPU time of screen 1 and of screen 2 (ms) over N frames.
func _measure(tv: Node, win: Window) -> Array:
	var vps := [root.get_viewport_rid()] + ([win.get_viewport_rid()] if win != null else [])
	for v in vps:
		RenderingServer.viewport_set_measure_render_time(v, true)
	await fly(tv, 1.0)
	var gpu := [0.0, 0.0]
	var t0 := Time.get_ticks_usec()
	for i in N:
		await process_frame
		for k in vps.size():
			gpu[k] += RenderingServer.viewport_get_measured_render_time_gpu(vps[k])
	return [(Time.get_ticks_usec() - t0) / 1000.0 / N, gpu[0] / N, gpu[1] / N]


func _jet(mission: String, jet: String) -> void:
	var s := settings()
	var screen2: GDScript = load("res://flight/second_screen.gd")
	var id := sim_mission(mission)
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("modern-iaf-2nd-shot-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	var pos: Vector3 = tv.rig.position + Vector3(0, 1500, 0)
	var v := Vector3(0, 0, -200)
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3.ZERO, v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await fly(tv, 3.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var off: Array = await _measure(tv, null)
	print("COST %s off frame %.2f ms gpu1 %.2f ms" % [jet, off[0], off[1]])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(jet + "_main.png"))
	for mode in ["mfds", "map"]:
		s.second_screen = mode
		var win: Window = screen2.new(tv)
		tv.addon.add_child(win)
		var on: Array = await _measure(tv, win)
		print(
			(
				"COST %s %s frame %.2f ms (+%.2f) gpu1 %.2f ms gpu2 %.2f ms screen %d of %d %s"
				% [
					jet,
					mode,
					on[0],
					on[0] - off[0],
					on[1],
					on[2],
					win.current_screen,
					DisplayServer.get_screen_count(),
					win.size
				]
			)
		)
		await RenderingServer.frame_post_draw
		win.get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [jet, mode]))
		check(
			win.current_screen != DisplayServer.window_get_current_screen(), "%s %s: on the other monitor" % [jet, mode]
		)
		win.queue_free()
		await frames(2)
	if jet == "sufa":
		# No MFD on the HSD: the map mode's notice, in both languages.
		for m in tv.cockpit.mfds:
			m.page = 1  # mfd.gd STORES: the SMS format
		s.second_screen = "map"
		var nw: Window = screen2.new(tv)
		tv.addon.add_child(nw)
		for lang in ["en", "he"]:
			s.language = lang
			await fly(tv, 0.5)
			await RenderingServer.frame_post_draw
			nw.get_texture().get_image().save_png(dir.path_join("sufa_nomap_%s.png" % lang))
		s.language = "en"
		nw.queue_free()
	s.second_screen = "off"
	tv.queue_free()
	await frames(5)


func run() -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.get_screen_count() < 2:
		check(false, "needs a window and two monitors (GODOT_WINDOW_SCREENS=2)")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	await _jet("ramon_range", "sufa")
	await _jet("nevatim_range", "adir")
