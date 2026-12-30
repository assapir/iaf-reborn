# Real-render pictures of the Hangar (modern-iaf/docs/front-end.md §12) and two screens in its theme, and the
# turntable's frame cost:
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <log> --path modern-iaf \
#     -s ../modern-iaf/tests/_hangar_shot.gd
# Writes SHOT_DIR/build_hangar_<unit>_<lang>_<width>.png for the five jets, build_briefing_* and build_prefs_*, at
# 1920 × 1080 and 2560 × 1440 (the front end in a viewport of that size laid out on its 1080-high canvas), with the
# sample pilot log of test_front_end.gd. STILLS=1 makes the jets' still pictures instead (modern-iaf/data/hangar/, shown
# until the 3D jet is ready: front_end.gd jet_still) with stills.json: run it after a change of a jet's or a store's
# model or paint, test_hangar.gd tells when. Prints the
# turntable's measured render time ("turntable ms") with COST_JET's model on it (default f35i); COST_ONLY=1 stops after
# the first measurement (1920 × 1080).
# YAW / YAW_HE, PITCH and ZOOM set the jet's view (turntable.gd's yaw, pitch, zoom; default its start view).
extends "res://../tests/godot/base.gd"

const MAIN := "res://main.tscn"

## The turntable script, loaded once the autoloads exist (its model loader reads Settings).
var turntable: GDScript
const SIZES := [Vector2i(1920, 1080), Vector2i(2560, 1440)]


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	turntable = load("res://shared/aircraft/turntable.gd")
	if OS.get_environment("STILLS") != "":
		await _stills()
		return
	var cost_jet := OS.get_environment("COST_JET") if OS.has_environment("COST_JET") else "f35i"
	var measured := false
	s.sim_jet = "f16i"
	for sz in SIZES.slice(0, 1) if OS.get_environment("COST_ONLY") != "" else SIZES:
		var vp := SubViewport.new()
		vp.size = sz
		vp.size_2d_override = Vector2i(1920, 1080)
		vp.size_2d_override_stretch = true
		vp.oversampling_override = sz.y / 1080.0
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var fe: Control = load(MAIN).instantiate()
		vp.add_child(fe)
		await frames(5)
		for lang in ["en", "he"]:
			s.language = lang
			s.pilot_name = "נועה גולן" if lang == "he" else "Noa Golan"
			for unit in ["f16i", "f16d", "f35i", "f15i", "f15c"]:
				s.sim_jet = unit
				# Its nose toward the list, the inline start (the mock-ups').
				turntable.yaw = _yaw(lang)
				turntable._yaw_rtl = lang == "he"  # the turn given is this layout's (no reset to its start)
				turntable.pitch = (
					float(OS.get_environment("PITCH")) if OS.has_environment("PITCH") else turntable.PITCH_START
				)
				turntable.zoom = float(OS.get_environment("ZOOM")) if OS.has_environment("ZOOM") else 1.0
				fe.show_page("hangar")
				var tt: TextureRect = fe.find_child("Turntable", true, false)
				check(tt != null and not tt.failed, "%s: the model loaded" % unit)
				# A hidden app's window may report itself minimised: the pictures render the turntable anyway.
				tt.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				tt.set_process(true)
				await frames(12)
				if unit == cost_jet and lang == "en":
					measured = true
					await _cost(tt, vp, sz)  # every model parsed and drawn once by now: no first-time work in it
					if OS.get_environment("COST_ONLY") != "":
						return
				await _shot(vp, dir, "build_hangar_%s_%s_%d" % [unit, lang, sz.x])
			s.sim_jet = "f16i"
			fe.mission_i = 1
			fe.show_page("mission")
			await _shot(vp, dir, "build_briefing_%s_%d" % [lang, sz.x])
			fe.pref_group = "graphics"
			fe.show_page("prefs")
			await _shot(vp, dir, "build_prefs_%s_%d" % [lang, sz.x])
		vp.queue_free()
		await frames(2)
	check(measured, "COST_JET %s is a Hangar jet (its turntable measured)" % cost_jet)
	s.language = "en"
	s.pilot_name = ""


## The still pictures of every jet, from the screens' own turntables at STILL_K times the canvas.
const STILL_K := 1.5


func _stills() -> void:
	var s := settings()
	s.pilot_name = "Noa Golan"
	var vp := SubViewport.new()
	vp.size = Vector2i(Vector2(1920, 1080) * STILL_K)
	vp.size_2d_override = Vector2i(1920, 1080)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var fe: Control = load(MAIN).instantiate()
	vp.add_child(fe)
	await frames(5)
	var out := {}
	for j in fe.JETS:
		s.sim_jet = j.unit
		var stores: Dictionary = {}
		for view in ["", "_rtl", "_below", "_below_bare"]:
			s.language = "he" if view == "_rtl" else "en"
			turntable.yaw = NAN  # the start view
			fe.show_page("hangar")
			if view.begins_with("_below"):
				fe.section = "fly_now"  # every jet has its Scramble start
				fe.missions = fe.section_missions(fe.section)
				fe.mission_i = 0
				fe.show_page("arming")
			await frames(2)
			stores = {} if view == "_below_bare" else fe.jet_stores(j, "")
			var tt: TextureRect = fe.find_child("Jet" if view.begins_with("_below") else "Turntable", true, false)
			tt.ignore_minimised = true
			check(tt.show_jet(plane_of(j), stores), "%s%s: the model loaded" % [j.unit, view])
			await frames(12)
			var path := ProjectSettings.globalize_path("res://data/hangar/%s%s.webp" % [j.unit, view])
			check(tt.vp.get_texture().get_image().save_webp(path, true, 0.9) == OK, "saved " + path)
			if view == "_below":
				var at := {}
				var pts: Dictionary = tt.points()
				for i in pts:
					var p: Vector2 = (pts[i] - tt.size / 2.0) / tt.size.y
					at[str(i)] = [snappedf(p.x, 1e-5), snappedf(p.y, 1e-5)]
				out[j.unit] = {"made_from": made_from(turntable.files_of(plane_of(j), stores)), "points": at}
	var f := FileAccess.open("res://data/hangar/stills.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out) + "\n")
	f.close()
	s.language = "en"
	s.pilot_name = ""


## The plane folder of the Hangar's jet `j`.
static func plane_of(j: Dictionary) -> String:
	var s: Node = Engine.get_main_loop().root.get_node("Settings")
	return str(s.airframe_def(j.airframe).get("plane", IafAirframe.family(j.airframe)))


## A fingerprint of the model `files` and the pictures beside them they name: another one, the stills are old.
static func made_from(files: Array) -> String:
	var sums := []
	for file: String in files:
		sums.append(FileAccess.get_md5(file))
		if file.get_extension() == "gltf":
			for im in JSON.parse_string(FileAccess.get_file_as_string(file)).get("images", []):
				if im.has("uri"):
					sums.append(FileAccess.get_md5(file.get_base_dir().path_join(str(im.uri).uri_decode())))
	return "\n".join(sums).md5_text()


## The turntable's cost: the renderer's own CPU time for its viewport, and the GPU's from wall-clock time: 120 frames
## drawn without presenting (no vsync wait), each read back from `vp` so the GPU has finished it, three times with the
## turntable rendering and three with it stopped; the medians' difference is its cost.
func _cost(tt: TextureRect, vp: SubViewport, sz: Vector2i) -> void:
	var rid: RID = tt.vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ms := []
	for on in [true, false, true, false, true, false]:
		tt.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		await frames(10)
		var cpu := 0.0
		var t0 := Time.get_ticks_usec()
		for i in 120:
			if on:
				tt.orbit(0.5, 0.0)  # the view moving, as under a drag
			RenderingServer.force_draw(false)
			vp.get_texture().get_image()
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		ms.append([(Time.get_ticks_usec() - t0) / 120000.0, cpu / 120])
	tt.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	turntable.yaw = _yaw("en")
	tt.orbit(0.0, 0.0)
	await frames(3)
	var px: Vector2i = tt.vp.size
	var with := [ms[0][0], ms[2][0], ms[4][0]]
	var without := [ms[1][0], ms[3][0], ms[5][0]]
	with.sort()
	without.sort()
	print(
		(
			"turntable ms at %dx%d (%dx%d px): median %.2f a frame with it, %.2f without: %.2f (runs %s / %s); CPU %.2f"
			% [sz.x, sz.y, px.x, px.y, with[1], without[1], with[1] - without[1], with, without, ms[0][1]]
		)
	)


## The pictures' turn (degrees): the turntable's start, else YAW (English) and YAW_HE.
func _yaw(lang: String) -> float:
	var en := OS.get_environment("YAW")
	var he := OS.get_environment("YAW_HE")
	if lang == "en":
		return float(en) if en != "" else turntable.START
	return float(he) if he != "" else turntable.START_RTL


func _shot(vp: SubViewport, dir: String, name: String) -> void:
	await frames(10)
	var path: String = dir.path_join(name + ".png")
	check(vp.get_texture().get_image().save_png(path) == OK, "saved " + path)
