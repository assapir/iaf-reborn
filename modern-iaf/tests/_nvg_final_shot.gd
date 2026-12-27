# Dev helper (not run by tools/test.sh): Hatzerim's runway 28R on final through the night-vision goggles
# (docs/rendering.md §8 "Halos"), real renders 3 nm and 1 nm out on the 3-degree path and over the threshold, the jet
# frozen in level flight. SHOT_JET f16i (the Sufa, default) or f35i (its helmet's night camera).
# SHOT_DATE=YYYY-MM-DD flies on that date (the moon: 2026-12-24 full and high at 22:00, 2026-12-09 new). SHOT_LOOKS
# "name=shader file,...": each pose drawn with each of these versions of night_vision.gdshader (a name alone: the
# game's own; "+glow" after the file: with the naked eye's night glow), so one run compares them. Saved to
# SHOT_DIR/<jet>_<SHOT_NAME>_<pose>_<look>.png.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> SHOT_NAME=new \
#     SHOT_DATE=2026-12-09 -- --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_nvg_final_shot.gd \
#     --log-file <temp> -- --hour 22
extends "res://../tests/godot/base.gd"

const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const JETS := {"f16i": "ramon_range", "f35i": "nevatim_range"}
## The threshold (data/airbases/llhb.json, UTM 36N metres, its elevation) and the runway's grid heading.
const THRESHOLD := Vector3(659120.4, 3456935.8, 219.5)
const HEADING := 284.3
## A pose: metres before the threshold; its height is the 3-degree path's, 15 m over the threshold.
const POSES := {"3nm": 5556.0, "1nm": 1852.0, "threshold": 0.0}
## Fast for a final, so the nose is low and the runway stands clear above the panel (m/s).
const SPEED := 200.0


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var jet := OS.get_environment("SHOT_JET")
	jet = jet if JETS.has(jet) else "f16i"
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	var id := sim_mission(JETS[jet])
	load("res://flight/fly.gd").prepare(id)
	var date := OS.get_environment("SHOT_DATE").split("-")
	if date.size() == 3:
		TimeOfDay.year = int(date[0])
		TimeOfDay.day = IafFreeCombat.day_of_year(TimeOfDay.year, int(date[1]), int(date[2]))
		TimeOfDay.utc_offset = IafFreeCombat.utc_offset(TimeOfDay.year, int(date[1]), int(date[2]))
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("nvg-final-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	if jet != "f35i":
		var ctl: Node = tv.cockpit_3d.clickable
		ctl.put(ctl._controls.filter(func(e): return e[0].name == "mms-switch")[0][1], 1.0)
	tv._command([302, 3, 0] if jet == "f35i" else [303, 0, 0])
	for pose in POSES:
		var out: float = POSES[pose]
		var back := Vector3(sin(deg_to_rad(HEADING)), cos(deg_to_rad(HEADING)), 0.0) * -out
		var at: Vector3 = tv.world_to_scene(THRESHOLD + back + Vector3(0.0, 0.0, 15.0 + out * tan(deg_to_rad(3.0))))
		tv.frozen = false
		tv.fm_stopped = false
		tv.rig.position = at
		var rot := Vector3(0, 0, HEADING)
		tv.flight.start(s.own_dir(), tv.player.fm_section, at, rot, Vector3(0, 0, -SPEED), airborne_flags())
		tv.gear_down = true
		tv.aircraft.canopy_open = 0.0
		await fly(tv, 0.2)
		tv.frozen = true
		tv.fm_stopped = true
		tv.rig.position = at
		await ground_streamed(tv, 30000, 20)
		await create_timer(4.0).timeout  # the lights and the auto-exposure settle
		var mat: ShaderMaterial = tv._goggles.get_child(0).material
		var own := mat.shader
		for look in OS.get_environment("SHOT_LOOKS").split(","):
			var kv := look.split("=")
			mat.shader = own
			if kv.size() == 2:
				var version := Shader.new()
				version.code = FileAccess.get_file_as_string(kv[1].trim_suffix("+glow"))
				mat.shader = version  # with its code: a material given an empty shader loses its values
			tv.get_node("WorldEnvironment").environment.glow_enabled = kv[-1].ends_with("+glow")
			await frames(10)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_png(dir.path_join("%s_%s_%s_%s.png" % [jet, OS.get_environment("SHOT_NAME"), pose, kv[0]]))
			mat.shader = own
		print("shot ", pose, " lux ", tv.scene_lux)
	tv.queue_free()
	await frames(5)
