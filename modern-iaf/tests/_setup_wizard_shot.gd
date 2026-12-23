# Real-render pictures of Modern IAF's setup wizard, every page in English and Hebrew (modern-iaf/docs/setup.md):
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=/tmp/wiz -- --log-file /tmp/wiz.log --path modern-iaf \
#     --resolution 1100x720 -s ../modern-iaf/tests/_setup_wizard_shot.gd
# Writes SHOT_DIR/<page>_<lang>.png and attributions_<lang>.png (the dialog over Welcome), install_end_<lang>.png (the
# rows scrolled to the optional steps), install_skipped_<lang>.png (a finished run with the buildings' step skipped
# for want of GDAL), install_ready_<lang>.png and install_fallback_<lang>.png (a new player's run: the ready-made
# ground downloading, and its server away, so that the ground is built here), install_no_room_<lang>.png (then no room
# for that), install_failed_<lang>.png (that step
# failed) and install_remove_<lang>.png (that step, built, unticked: Remove its data?), staged in the page alone,
# nothing written. The Install page shows the preview of the assets root (IAF_ASSETS_DIR or the repo's assets/);
# nothing runs. The Imagery page only for a ground built here (IAF_GROUND_URL=off).
extends "res://../tests/godot/base.gd"


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	DirAccess.make_dir_recursive_absolute(dir)
	change_scene_to_file("res://setup/wizard.tscn")
	await frames(5)
	var w: Control = current_scene
	for lang in ["en", "he"]:
		w.show_page(0)
		w.set_language(lang)
		for p in w.ids.size():
			w.show_page(p)
			if w.ids[p] == "install":
				var t := Time.get_ticks_msec()
				while not w.jobs.is_empty() and Time.get_ticks_msec() - t < 60000:
					await process_frame
			if w.ids[p] == "done":
				w.done_label.text = w.s("set_up")
			await frames(8)
			var path: String = dir.path_join("%s_%s.png" % [w.ids[p], lang])
			check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
			if w.ids[p] == "install":
				# The rows' end: the optional steps.
				var sc: ScrollContainer = w.rows_box.get_parent()
				sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
				await frames(8)
				path = dir.path_join("install_end_%s.png" % lang)
				check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
				sc.scroll_vertical = 0
				await _install_running(w, dir, lang)
				await _install_states(w, dir, lang)
			if w.ids[p] == "welcome":
				# The Attributions dialog over Welcome.
				w.credits_dialog.popup_centered(Vector2i(900, 560))
				await frames(8)
				path = dir.path_join("attributions_%s.png" % lang)
				check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
				w.credits_dialog.hide()
	w.set_language("en")


## A new player's run, staged on the page: the ready-made ground on its way, then the same step with its server away
## (the player's line, wizard.gd reason).
func _install_running(w: Control, dir: String, lang: String) -> void:
	var steps := []
	for st in IafSetup.sim_plan(w.SURVEY_ID):
		var name := "done"
		if st.id in ["mapi2015-fetch", "sim-textures"]:
			name = "running"
		elif st.id in ["sim-terrain", "sim-airbases", "sim-missions", "sim-scenery", "sim-terrain-iran"]:
			name = "waiting"
		var part: float = {"done": 1.0, "running": 0.35}.get(name, 0.0)
		steps.append({"id": st.id, "state": name, "fraction": part, "detail": ""})
	w.set_process(false)  # no poll: it would clear the staged total
	w.run = w.Run.RUNNING
	w.total_label.text = w.total_text({"left": -1.0, "step": 5, "of": steps.size()})
	for shot in [["install_ready", ""], ["install_fallback", "ready-made data unavailable"]]:
		steps[0].detail = shot[1]
		w._fill_rows(steps)
		w._update()
		await frames(8)
		var path := dir.path_join("%s_%s.png" % [shot[0], lang])
		check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
	# The same with too little room: the step stopped before the sheets.
	w._load_ground()
	steps[0].merge({"state": "failed", "detail": "disk full: ready-made data unavailable: free 11.9 GB more"}, true)
	for st in steps:
		if st.id in ["sim-terrain", "sim-airbases", "sim-missions", "sim-scenery"]:
			st.state = "blocked"
		elif st.id == "sim-textures":
			st.merge({"state": "done", "fraction": 1.0}, true)
	w.run = w.Run.IDLE
	w._show_sizes(steps[0].id)
	w._fill_rows(steps)
	w._update()
	await frames(8)
	var last := dir.path_join("install_no_room_%s.png" % lang)
	check(get_root().get_texture().get_image().save_png(last) == OK, "saved " + last)
	w.set_process(true)
	w._plan_rows()
	w._update()


## The game manual's two Install states (modern-iaf/docs/manuals.md §4), staged on the page: a finished run with the
## buildings' step skipped, then that step built and unticked with its remove question (its downloads its own).
## Nothing runs or is written.
func _install_states(w: Control, dir: String, lang: String) -> void:
	var id := "sim-scenery"
	var steps := []
	for st in IafSetup.sim_plan(w.SURVEY_ID):
		var skip: bool = st.id == id
		steps.append(
			{
				"id": st.id,
				"state": "skipped" if skip else "done",
				"fraction": 0.0 if skip else 1.0,
				"detail": "GDAL is needed (gdalwarp, ogr2ogr)" if skip else ""
			}
		)
	w.finished = true
	w._finished({"steps": steps})
	w._update()
	await frames(2)
	w.rows_box.get_parent().ensure_control_visible(w.rows[id].box)
	await frames(8)
	var path := dir.path_join("install_skipped_%s.png" % lang)
	check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
	# The same step failed, its download refused.
	for st in steps:
		if st.id == id:
			st.merge({"state": "failed", "detail": "a.tif: download failed (the server sent nothing)"}, true)
	w._finished({"steps": steps})
	w.rows_box.get_parent().ensure_control_visible(w.rows[id].box)
	await frames(8)
	path = dir.path_join("install_failed_%s.png" % lang)
	check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
	w.finished = false
	w.last_steps = []
	w._fill_rows(IafSetup.sim_plan(w.SURVEY_ID))
	w._note("")
	w.optional[id] = w.optional.get(id, {"download": 1.2e9, "sources": 1.9e9, "shared": false}).merged(
		{"built": true, "disk": 1.2e9, "shared": false, "sources": 1.9e9}, true
	)
	w._show_sizes(id)
	w.rows[id].include.set_pressed_no_signal(false)
	w.ask_remove(id)
	w._update()
	await frames(8)
	path = dir.path_join("install_remove_%s.png" % lang)
	check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)
	w.remove_dialog.hide()
	w.rows[id].include.set_pressed_no_signal(true)
	w._load_optional()
