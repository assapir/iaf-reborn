# Phases 5 and 8 (Air-to-ground; Threats and electronic warfare; modern-iaf/docs/training.md §16.12, §16.13), headless,
# for each jet (the Barak at Ramat David, the Sufa at Ramon, the Adir at Nevatim):
# - the content resolves: each lesson's briefing (its eight sections), the Lesson tab, its diagrams (each one a step
#   or a paragraph names), the calls (the check rides none); its mission compiled, naming the lesson, flying to the
#   Ovda range (`sim.range`): phase 5 with its six targets, phase 8 with the sites its `range_threats` picks;
# - each lesson loads as a lesson and its record holds the course's graded items;
# - recorded events graded: lesson 5.1 a dive pass and 5.2 a strafe pass over the range (the release, the impact):
#   `strafe_hits` at least Average, the dive's items graded rows (the airborne start trims the jet level, so the
#   dive itself is checked by training.rs the_air_to_ground_items_read_the_passes); lesson 8.3 a
#   site's part in sight for a moment, then destroyed: `sam_hits`, `inside_sam_reach`, `sam_site_destroyed` at least
#   Average; lesson 8.1 flown as briefed from 60 km out: Site 2 silent, switched on as the jet nears (range.gd), its
#   launch at the jet, then the chaff key pressed through the key table (terrain_view.gd `_command`): its
#   `countermeasure` event recorded and `countermeasure_time` at least Average;
# - the front end: lessons 5.1 and 8.1 open their briefing with every section and graded item, in both languages.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_course_range_lessons.gd --log-file <temp> [-- --jet f16i] [-- --load-only]
extends "res://tests/test_course_air_to_air.gd"

const GA := "ground_attack"
const THREATS := "threats"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-a2g-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	settings().language = "en"
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--jet") + 1] if args.has("--jet") else ""
	for unit in UNITS:
		if only != "" and unit != only:
			continue
		var course = JSON.parse_string(IafTraining.course(unit))
		for phase in [GA, THREATS]:
			var lessons: Array = course.phases.filter(func(p): return p.id == phase)[0].lessons
			check(lessons.size() == 5, "%s: phase %s's five lessons" % [unit, phase])
			for le: Dictionary in lessons:
				_ga_content(unit, le)
			for le: Dictionary in lessons:
				await _a2a_loads(unit, le)
		if not args.has("--load-only"):
			await _pass(unit, "ccip", [], ["bomb_hits", "dive_angle_error", "release_height_error"])
			await _pass(unit, "strafe", ["strafe_hits"])
			await _site(unit)
			await _countermeasure(unit)
	await _screens()
	Engine.time_scale = 1.0


func _ga_content(unit: String, le: Dictionary) -> void:
	var what := "%s %s" % [unit, le.key]
	var text := JSON.stringify(le.briefing) + JSON.stringify(le.lesson_tab)
	for s in ["mission", "target", "enemy", "our_forces", "weather_area", "execution", "coordination", "signal"]:
		check(le.briefing.get(s, []).size() > 0, "%s: the briefing's %s" % [what, s])
	check(not "{jet}" in text and not "{base}" in text, "%s: the jet's and the base's names filled in" % what)
	check(le.lesson_tab is Array and le.lesson_tab.size() > 0, "%s: the notebook's Lesson tab" % what)
	var named := []
	for p in le.briefing.execution + le.lesson_tab:
		if p.has("diagram") and not p.diagram in named:
			named.append(p.diagram)
	var diagrams: Dictionary = le.get("diagrams", {}) if le.get("diagrams") is Dictionary else {}
	# 8.1 teaches the threat display, no manoeuvre: no diagram.
	var drawn: bool = named.size() > 0 or String(le.key) == "threats.rwr"
	check(drawn and named.all(func(d): return diagrams.has(d)), "%s: its diagrams %s" % [what, named])
	var check_ride := String(le.kind) == "check"
	check(check_ride == (le.calls == null or le.calls.is_empty()), "%s: calls, none in a check ride" % what)
	var m: Dictionary = settings().load_json("res://data/missions/%s.json" % le.mission)
	check(String(m.get("lesson", "")) == String(le.key), "%s: its mission %s names the lesson" % [what, le.mission])
	check(sim_mission(String(le.mission)) >= 0, "%s: its mission compiled" % what)
	var s := settings()
	var sim: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(String(le.mission) + ".json")).get(
		"sim", {}
	)
	check(String(sim.get("range", {}).get("id", "")) == "ovda", "%s: at the Ovda range" % what)
	if String(le.key).begins_with(GA):
		check(
			m.get("targets", []).size() == (0 if String(le.key).ends_with(".strafe") else 6), "%s: its targets" % what
		)
	else:
		var sites: Array = sim.get("range", {}).get("sites", [])
		check(m.get("targets", []).is_empty(), "%s: no target of its own" % what)
		check(sim.get("range_threats") == true and sites.size() == m.range_threats.size(), "%s: its sites" % what)


## Lesson `lesson` with one pass written into the recording over the bull: the jet in the air there (a 30° dive at
## 4,700 ft above the ground for a bomb, 10° at 1,500 ft for the gun), the release (`fire`) and, a second later, its
## `impact`; then the items `ids` graded.
func _pass(unit: String, lesson: String, ids: Array, rows := []) -> void:
	var what := "%s %s pass" % [unit, lesson]
	var tv := await _start("%s_%s_%s" % [unit, GA, lesson], true)
	var addon: Node = tv.addon
	var rg: Node = addon.get_node_or_null("Range")
	check(rg != null, "%s: the range in the flight" % what)
	if rg == null:
		return
	var bull: Array = rg.spec.circle.at
	var gun := lesson == "strafe"
	var dive := 10.0 if gun else 30.0
	# High above the range's ground (400 to 800 m): the release's height is only read.
	var at := Vector3(float(bull[0]), float(bull[1]) - 3000.0, 2400.0 if gun else 3600.0)
	var v := 231.5  # 450 kt
	var vel := Vector3(0, -v * sin(deg_to_rad(dive)), -v * cos(deg_to_rad(dive)))  # north, down (the scene's frame)
	var cfg := settings()
	var flags := {
		"airborne": true,
		"engine_on": true,
		"real_data": tv.real_data,
		"f16_variant": cfg.f16_variant,
		"f15_variant": cfg.f15_variant,
		"sixdof_data": cfg.sixdof_data()
	}
	tv.rig.position = tv.world_to_scene(at)
	tv.flight.start(cfg.own_dir(), tv.player.fm_section, tv.rig.position, Vector3(-dive, 0, 0), vel, flags)
	tv.gear_down = false
	await fly(tv, 2.5)  # a recorded sample in the dive before the release
	var weapon := "20 MM" if gun else "MK-82"
	tv.blackbox_event({"event": "fire", "weapon": weapon, "n": 80 if gun else 1, "gun": gun})
	await fly(tv, 0.5)
	tv.blackbox_event({"event": "impact", "weapon": weapon, "n": 4 if gun else 1, "gun": gun})
	# Level again above the range for the scorer's read.
	at.z = 3600.0
	tv.rig.position = tv.world_to_scene(at)
	tv.flight.start(cfg.own_dir(), tv.player.fm_section, tv.rig.position, Vector3.ZERO, Vector3(0, 0, -v), flags)
	await fly(tv, 1.0)
	var d: Dictionary = addon.score()
	var graded: Dictionary = {}
	for x in d.get("graded", []):
		graded[String(x.id)] = x
	for id in ids:
		var x: Dictionary = graded.get(id, {})
		check(String(x.get("grade", "")) in GOOD, "%s: %s %s (%s)" % [what, id, x.get("grade"), x.get("flown")])
	for id in rows:
		check(graded.has(id), "%s: %s graded" % [what, id])
	addon.result = {"pass": true}  # not flown on: no sortie logged at the exit
	Engine.time_scale = 1.0


## Lesson 8.3 with a site's events written into the recording above the range: a part of it sees the jet for 2 s,
## then the player destroys it (`in_sight`, `masked`, `kill` of an `ad:` key); then the threat items graded.
func _site(unit: String) -> void:
	var what := "%s strike_sam" % unit
	var tv := await _start("%s_%s_strike_sam" % [unit, THREATS], true)
	var addon: Node = tv.addon
	var rg: Node = addon.get_node_or_null("Range")
	check(rg != null, "%s: the range in the flight" % what)
	if rg == null:
		return
	var bull: Array = rg.spec.circle.at
	var at := Vector3(float(bull[0]), float(bull[1]), 3600.0)
	var cfg := settings()
	var flags := {
		"airborne": true,
		"engine_on": true,
		"real_data": tv.real_data,
		"f16_variant": cfg.f16_variant,
		"f15_variant": cfg.f15_variant,
		"sixdof_data": cfg.sixdof_data()
	}
	tv.rig.position = tv.world_to_scene(at)
	tv.flight.start(cfg.own_dir(), tv.player.fm_section, tv.rig.position, Vector3.ZERO, Vector3(0, 0, -231.5), flags)
	tv.gear_down = false
	await fly(tv, 1.0)
	tv.blackbox_event({"event": "in_sight", "key": "ad:900"})
	await fly(tv, 2.0)
	tv.blackbox_event({"event": "masked", "key": "ad:900"})
	tv.blackbox_event({"event": "kill", "key": "ad:900"})
	await fly(tv, 1.0)
	var d: Dictionary = addon.score()
	var graded: Dictionary = {}
	for x in d.get("graded", []):
		graded[String(x.id)] = x
	for id in ["sam_hits", "inside_sam_reach", "sam_site_destroyed"]:
		var x: Dictionary = graded.get(id, {})
		check(String(x.get("grade", "")) in GOOD, "%s: %s %s (%s)" % [what, id, x.get("grade"), x.get("flown")])
	addon.result = {"pass": true}  # not flown on: no sortie logged at the exit
	Engine.time_scale = 1.0


## Lesson 8.1 flown as briefed: the jet 60 km out on the way to the bull at 3,600 m on the autopilot; Site 2 stands
## silent until the jet is within its switch-on range (range.gd `_switch_on`), then launches at the jet; the chaff key
## (command 68) pressed 1 s after the launch; the recording holds the key's `countermeasure` event and
## `countermeasure_time` is graded.
func _countermeasure(unit: String) -> void:
	var what := "%s rwr" % unit
	var tv := await _start("%s_%s_rwr" % [unit, THREATS], true)
	var addon: Node = tv.addon
	var rg: Node = addon.get_node_or_null("Range")
	check(rg != null, "%s: the range in the flight" % what)
	if rg == null:
		return
	var bull := Vector2(float(rg.spec.circle.at[0]), float(rg.spec.circle.at[1]))
	var site := Vector2(float(rg.spec.sites[0].at[0]), float(rg.spec.sites[0].at[1]))
	var dir := Vector2(0.3, -1.0).normalized()  # from the north-north-west: a 7 km slant from the site
	var start := bull - dir * 60000.0
	var cfg := settings()
	var flags := {
		"airborne": true,
		"engine_on": true,
		"real_data": tv.real_data,
		"f16_variant": cfg.f16_variant,
		"f15_variant": cfg.f15_variant,
		"sixdof_data": cfg.sixdof_data()
	}
	tv.rig.position = tv.world_to_scene(Vector3(start.x, start.y, 3600.0))
	var v := Vector3(dir.x, 0.0, -dir.y) * 231.5
	tv.flight.start(cfg.own_dir(), tv.player.fm_section, tv.rig.position, Vector3.ZERO, v, flags)
	tv.gear_down = false
	addon.result = {"pass": true}  # the airborne start has no clearances: no lesson judged live
	var beyond := bull + dir * 40000.0
	tv.flight.ap_set_route(PackedFloat64Array([bull.x, bull.y, 3600.0, 0.0, 0.0, beyond.x, beyond.y, 3600.0, 0.0, 0.0]))
	tv.flight.ap_engage(2, 0)
	var t_place: float = tv._sim_time
	while rg.placed.get("sites", []).is_empty() and tv._sim_time - t_place < 60.0:  # once its ground has loaded
		await fly(tv, 1.0)
	var sites: Array = rg.placed.get("sites", [])
	check(sites.size() == 1, "%s: Site 2 placed" % what)
	if sites.is_empty():
		return
	var phase := func(): return String(sites[0].site.state(float(tv.runtime.now)).phase)
	check(phase.call() == "silent", "%s: Site 2 silent 60 km out (%s)" % [what, phase.call()])
	var on_at := -1.0
	var t0: float = tv._sim_time
	while not tv.weapons.rwr.any_launch() and tv._sim_time - t0 < 400.0:
		await fly(tv, 1.0)
		if on_at < 0.0 and phase.call() != "silent":
			var w: Vector3 = tv.player_world()
			on_at = Vector2(w.x, w.y).distance_to(site)
	check(on_at > 20000.0 and on_at <= 37600.0, "%s: Site 2 switched on %.0f m from the jet" % [what, on_at])
	check(tv.weapons.rwr.any_launch(), "%s: Site 2 launched at the jet (%.0f s)" % [what, tv._sim_time - t0])
	await fly(tv, 1.0)
	tv._command([68, 0, 0])
	await fly(tv, 1.0)
	var rec := FileAccess.get_file_as_string(tv._log.get_path_absolute())
	check('"event":"countermeasure","input":"chaff"' in rec, "%s: the chaff key's countermeasure event recorded" % what)
	var d: Dictionary = addon.score()
	var x: Dictionary = {}
	for g in d.get("graded", []):
		if String(g.id) == "countermeasure_time":
			x = g
	check(
		String(x.get("grade", "")) in GOOD, "%s: countermeasure_time %s (%s)" % [what, x.get("grade"), x.get("flown")]
	)
	Engine.time_scale = 1.0


## Lesson 5.1's and 8.1's briefings on the lesson screen, in English and Hebrew: every section and graded item.
func _screens() -> void:
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Noa Golan"
	s.sim_jet = "f16i"
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	for lang in ["en", "he"]:
		s.language = lang
		for at in [[4, 1], [7, 1]]:
			var what := "%s phase %d lesson %d" % [lang, at[0] + 1, at[1]]
			fe.open_phase(at[0])
			await frames(2)
			var b := fe.find_child("Lesson%d" % at[1], true, false) as Button
			check(b != null, "%s: in the lesson list" % what)
			if b == null:
				continue
			b.pressed.emit()
			await frames(3)
			check(fe.page == "mission", "%s: opens its briefing" % what)
			var mission: RichTextLabel = fe.find_child("LessonMission", true, false)
			check(mission != null and mission.get_parsed_text().length() > 20, "%s: the Mission paragraph" % what)
			check(
				mission != null and not mission.get_parsed_text().begins_with("TEXT"), "%s: no placeholder text" % what
			)
			for k in ["enemy", "our_forces", "weather_area", "execution", "coordination", "signal"]:
				check(fe.find_child("Section_" + k, true, false) != null, "%s: the section %s" % [what, k])
			var graded: Control = fe.find_child("Graded", true, false)
			var rows := graded.get_children().filter(func(c): return c is HBoxContainer) if graded != null else []
			check(rows.size() == (3 if at[0] == 4 else 2), "%s: its graded items (%d)" % [what, rows.size()])
			fe.back()
			await frames(2)
	s.language = "en"
	s.pilot_name = ""
