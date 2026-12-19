# Dev helper (not run by tools/test.sh): the training ring of every step a course lesson asks for, on each jet (the
# checks: test_training_rings.gd), drawn as the notebook draws it, one crop per ring round it. Files
# SHOW_OUT/<jet>_<nn>_<item>.png; tools: `montage` them into one sheet.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOW_OUT=<dir> [SHOW_LANG=he] \
#     [SHOW_JETS=f35i] -- --log-file <temp> --resolution 1280x720 --path modern-iaf \
#     -s ../modern-iaf/tests/_rings_shot.gd
extends "res://tests/test_switches_click.gd"


func run() -> void:
	await require_data()
	var out := OS.get_environment("SHOW_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	var s := settings()
	s.cockpit_3d = "3d"
	s.show_info = false
	s.language = OS.get_environment("SHOW_LANG") if OS.get_environment("SHOW_LANG") != "" else "en"
	var only := OS.get_environment("SHOW_JETS").split(",", false)
	for jet in ["f16d", "f16i", "f35i", "f15i"]:
		if not only.is_empty() and not jet in only:
			continue
		var tv: Node = await start_mission(sim_mission(jet + "_ground_cockpit"))
		await frames(30)
		var kb: Node = tv.addon.kneeboard
		kb.set_raised(false)
		kb.set_process(false)  # the marks below drawn, not the current item's
		tv.radio.set_process(false)
		var c3d = tv.cockpit_3d
		c3d.body_cue = true  # the body off: every switch in the open
		var asked := {}
		var course: Dictionary = JSON.parse_string(IafTraining.course(jet))
		for ph in course.phases:
			for le in ph.lessons:
				for id in kb._missions.get(str(le.get("mission", "")), {}).get("training", {}).get("checklist", []):
					asked[id] = true
		var card: Dictionary = s.load_json(
			tv.addon.card.DIR.path_join({"f35i": "f35i.json", "f15i": "f15i.json"}.get(jet, "f16.json"))
		)
		var n := 0
		for sec in card.sections:
			for it in sec.items:
				if not asked.has(it.id) or not it.has("check"):
					continue
				var parts := []
				for node in it.get("control", []):
					var e: Array = kb._part(c3d, String(node))
					if not e.is_empty():
						parts.append(e)
				if parts.is_empty():
					continue
				await _aim(tv, parts[0][0])
				kb.marks = [kb._mark(parts, String(it[s.language]), c3d.camera)]
				kb._overlay.queue_redraw()
				await frames(3)
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				var k: float = img.get_height() / float(kb.flight.ui.size.y)
				var r: Rect2 = kb.marks[0].rect if kb.marks[0].rect != null else Rect2(kb.marks[0].at, Vector2.ONE)
				var c := Vector2i((r.get_center() * k).round())
				var half := maxi(int(img.get_height() / 6.0), int(maxf(r.size.x, r.size.y) * k * 0.7))
				var rect := Rect2i(c - Vector2i(half, half), Vector2i(half, half) * 2).intersection(
					Rect2i(Vector2i.ZERO, img.get_size())
				)
				n += 1
				img.get_region(rect).save_png(out.path_join("%s_%02d_%s.png" % [jet, n, it.id]))
		tv.addon.result = {"pass": true}
	check(true, "shots in %s" % out)
