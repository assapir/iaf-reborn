# The training ring (kneeboard.gd _marks, modern-iaf/docs/training.md §11) on every step of every course lesson, on
# every jet, in English and Hebrew (the user, 14 Dec 2026: "validate the trainning rings on all jets"). Per jet, in its
# 1.1: every card item a lesson of the course asks for that can be the current item (it has a `check`) has a ring: each
# of its `control` nodes is a part of the 3D cockpit, and with the head turned to it its outline is a closed shape
# inside the view; its gauge (notebook.json `gauges`) the same; its label in both languages. Then lesson 1.1's own ring
# (the F-16s' MAIN PWR under the left glove at OFF, the user: "doesn't show the nice blue ring"): in the view, its
# switch not covered by a body left shown (cockpit3d.gd body_covers, the glove as the throttle's shape keys pose it).
# Then every lesson of the course on each jet, its start-up cleared: its current item ringed (a check ride rings none).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_training_rings.gd --log-file <temp>
# IAF_SIM_JET=<f16d|f16i|f35i|f15i|f15c> runs one jet.
extends "res://tests/test_switches_click.gd"

const JETS_ALL := ["f16d", "f16i", "f35i", "f15i", "f15c"]

var jets: Array = [OS.get_environment("IAF_SIM_JET")] if OS.get_environment("IAF_SIM_JET") in JETS_ALL else JETS_ALL


func run() -> void:
	await require_data()
	var s := settings()
	s.cockpit_3d = "3d"
	s.language = "en"
	if "f15c" in jets:
		load("res://tests/_f15c_jet.gd").register(s)
	for jet in jets:
		s.set_jet(jet)
		s.pilot_body = true  # _lesson_ring's covered switch: the body switched on
		var tv: Node = await start_mission(sim_mission(jet + "_ground_cockpit"))
		await frames(30)
		var kb: Node = tv.addon.kneeboard
		kb.set_raised(false)
		await _lesson_ring(tv, kb, jet)
		await _every_step(tv, kb, jet)
		tv.views.snap = null
		tv.addon.result = {"pass": true}  # not flown here: no score at the exit
	s.pilot_body = false  # the lessons as flown
	for jet in jets:
		await _every_lesson(jet)


## Each lesson of `jet`'s course: once the tower cleared the start, its current item ringed (marks[0] round its
## controls, or its gauge's), in the 3D cockpit, through the notebook's own gates (kneeboard.gd _marks).
func _every_lesson(jet: String) -> void:
	settings().set_jet(jet)
	var course: Dictionary = JSON.parse_string(IafTraining.course(jet))
	for ph in course.phases:
		for le in ph.lessons:
			var id := str(le.get("mission", ""))
			var tv: Node = await start_mission(sim_mission(id))
			var kb: Node = tv.addon.kneeboard
			tv.addon.answers.append("ACFT_CLEAR_TO_START")
			await frames(5)
			var it: Dictionary = kb.checklist()[kb._current()] if kb._current() < kb.checklist().size() else {}
			var g: Dictionary = kb.data.get("gauges", {}).get(kb._family(), {}).get(it.get("id", ""), {})
			var want: Array = it.get("control", [])
			if tv.addon.check_ride:
				check(kb.marks.is_empty(), "%s: a check ride rings nothing" % id)
			elif want.is_empty() and g.is_empty():
				check(not it.has("check"), "%s: the item to do (%s) has a ring" % [id, it.get("id")])
			else:
				check(tv.addon.card.phase_ok(), "%s: the card's phase on at the start (%s)" % [id, it.id])
				var m: Dictionary = kb.marks[0] if not kb.marks.is_empty() else {}
				var names: Array = m.get("parts", [])
				check(
					not names.is_empty() and names.all(func(n): return n in want or n == "PCD" or not g.is_empty()),
					"%s: %s ringed (%s)" % [id, it.id, names]
				)
			tv.addon.result = {"pass": true}


## Every step any lesson of `jet`'s course asks for: its ring.
func _every_step(tv: Node, kb: Node, jet: String) -> void:
	var c3d = tv.cockpit_3d
	var asked := {}
	var course: Dictionary = JSON.parse_string(IafTraining.course(jet))
	for ph in course.phases:
		for le in ph.lessons:
			for id in kb._missions.get(str(le.get("mission", "")), {}).get("training", {}).get("checklist", []):
				asked[id] = true
	var card: Dictionary = settings().load_json(
		tv.addon.card.DIR.path_join(
			{"f35i": "f35i.json", "f15i": "f15i.json", "f15c": "f15c.json"}.get(jet, "f16.json")
		)
	)
	var rings := 0
	for sec in card.sections:
		for it in sec.items:
			if not asked.has(it.id) or not it.has("check"):
				continue  # no lesson asks for it, or it ticks as its section opens: never the current item
			var g: Dictionary = kb.data.get("gauges", {}).get(kb._family(), {}).get(it.id, {})
			var ctl: Array = it.get("control", [])
			# A key alone (an item with no part of its own in the 3D cockpit): the notebook names it.
			var ringed: bool = not ctl.is_empty() or not g.is_empty() or it.has("key")
			check(ringed, "%s %s: a ring (a control or a gauge) or its key" % [jet, it.id])
			for lang in ["en", "he"]:
				check(String(it.get(lang, "")) != "", "%s %s: its line in %s" % [jet, it.id, lang])
			for node in ctl:
				var e: Array = kb._part(c3d, String(node))
				check(not e.is_empty(), "%s %s: %s is a part of the 3D cockpit" % [jet, it.id, node])
				if e.is_empty():
					continue
				await _aim(tv, e[0])
				rings += int(_ringed(kb, [e], "%s %s %s" % [jet, it.id, node]))
			if g.has("pcd"):
				await _aim(tv, c3d._pcd[2])
				rings += int(_ringed(kb, [[c3d._pcd[2], kb._pcd_dial(c3d, g)]], "%s %s PCD" % [jet, it.id]))
			elif g.has("emd"):
				await _aim(tv, c3d._emd[0])
				var dials: Array = g.emd.map(func(xy): return [c3d._emd[0], kb._emd_ring(c3d, xy, float(g.radius))])
				rings += int(_ringed(kb, dials, "%s %s EMD" % [jet, it.id]))
			elif not g.is_empty():
				var needle: Node3D = kb._gauge(c3d, String(g.prop))
				check(needle != null, "%s %s: the gauge %s" % [jet, it.id, g.prop])
				if needle != null:
					var mi := needle as MeshInstance3D
					if mi == null:
						mi = needle.find_children("*", "MeshInstance3D", true, false).front()
					await _aim(tv, mi)
					rings += int(
						_ringed(kb, [[needle, kb._dial(c3d, needle, float(g.radius_m))]], "%s %s gauge" % [jet, it.id])
					)
	print("%s: %d rings" % [jet, rings])
	check(rings > 0, "%s: rings checked" % jet)


## True when parts `parts` (the head turned to them) are outlined in the view: closed shapes, their box on the screen.
func _ringed(kb: Node, parts: Array, what: String) -> bool:
	var m: Dictionary = kb._mark(parts, "x", kb.flight.host.cockpit_3d.camera)
	var view := Rect2(Vector2.ZERO, kb.flight.ui.size)
	var ok: bool = (
		m.rect != null
		and view.encloses(m.rect)
		and not m.polys.is_empty()
		and m.polys.all(func(p): return p.size() >= 3)
	)
	check(ok, "%s: outlined in the view (%s)" % [what, m.get("rect")])
	return ok


## Lesson 1.1's current item ringed, the head turned to it, in both languages; the body hidden while it covers it.
func _lesson_ring(tv: Node, kb: Node, jet: String) -> void:
	var c3d = tv.cockpit_3d
	var it: Dictionary = kb.checklist()[kb._current()]
	var e: Array = kb._part(c3d, String(it.control[0]))
	await _aim(tv, e[0])
	for lang in ["en", "he"]:
		settings().language = lang
		await frames(3)
		check(
			kb.marks.size() >= 1 and kb.marks[0].rect != null and String(kb.marks[0].text) == String(it[lang]),
			"%s 1.1 %s: %s ringed in the view (%s)" % [jet, lang, it.id, kb.marks]
		)
	settings().language = "en"
	check(c3d.pilot_body != null or jet in ["f15i", "f15c"], "%s: the pilot's body" % jet)
	if c3d.pilot_body == null:
		return  # the F-15I's front seat has no pilot's body: nothing covers a switch
	var p: Vector3 = e[0].global_transform * e[0].get_aabb().get_center()
	var eye: Vector3 = c3d.camera.global_position
	var hit := false  # the shown body's posed shape between the eye and the switch
	for mi: MeshInstance3D in c3d.pilot_body.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.bake_mesh_from_current_blend_shape_mix() if mi.get_blend_shape_count() > 0 else mi.mesh
		var inv := mi.global_transform.affine_inverse()
		hit = hit or not m.generate_triangle_mesh().intersect_segment(inv * eye, inv * p).is_empty()
	check(
		c3d.body_covers(p) == hit and c3d.pilot_body.visible != hit,
		"%s 1.1: the body over %s (%s) hidden" % [jet, it.id, hit]
	)
	if jet in ["f16d", "f16i"]:
		check(hit, "%s 1.1: the left glove over MAIN PWR at OFF (the case the ring was hidden behind)" % jet)
