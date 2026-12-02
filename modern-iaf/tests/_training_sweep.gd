# Sweep probe (not a test; tools/training_sweep.sh runs it, one process per jet and lesson): each course lesson in
# SWEEP_LESSONS (keys, space-separated: "pattern.overhead") flown headless in jet SWEEP_JET (f16d, f16i, f35i) from its
# mission's cold start by a scripted pilot, in SWEEP_LANG (en, he): lessons 1.1 and 1.2 by the card
# (test_course_lessons.gd _fly_lesson); the others the start-up by the card to AFTER START, the taxi call, BEFORE TAXI,
# the taxi to the holding point, and past phase 1 BEFORE TAKEOFF by the card, the line-up, the take-off and climb,
# SWEEP_SECONDS (default 1800) on the NAV autopilot along the route, then the overhead pattern on the autopilot to a
# stop on the runway (instructor.gd demo's way); then the taxi back to the parking spot and the card to its end (the
# shutdown). Then the flight is ended into the debrief.
# Prints per lesson: the live result and when; the instructor's calls said, the first not said with its tests (the
# calls come in order, so the rest wait on it), a line without Hebrew; the live grades and the recording graded as the
# pilot's (its autopilot column cleared: the samples the autopilot flies are left out live); the sortie logged, the
# debrief page in English and Hebrew and the record's lesson. SWEEP_KEEP: a folder the recordings are copied to;
# SWEEP_ROTATE: the back stick at the rotation speed (default 1, a firm pull). The radio calls the lesson's next
# instructor call waits on (`called:`, the tower's and the AWACS') are made as they come, and the chaff and flare keys
# at a missile launched at the jet (the RWR's launch flag); in lesson 8.1 the briefed defence is then flown
# (test_course_range_lessons.gd _defend) and home from there; a wingman's lesson (start.seat past 1) is started and shut
# down on its spot (test_formation_lessons.gd flies it end to end).
extends "res://tests/test_course_range_lessons.gd"

const NavTest := preload("res://tests/test_lessons_navigation.gd")
const MAX_TIME_SCALE := 4.0  # the game's highest time compression (terrain_view.gd _time_compress)
## The course's jet -> its airframe (test_mvp.gd JETS' keys).
const AIRFRAME := {"f16d": "f16", "f16i": "f16i", "f35i": "f35i"}

var _live := []  # [sim time, pass, reasons] of the live result, once
var _timeline := []  # the instructor's calls and the pilot's tower calls (">id"), each with its sim time
var _made := {}  # tower call -> the sim time it was last made (_radio)
var _tv: Node  # the flight flown now (_guard)
var _lang := "en"  # the flight's language (SWEEP_LANG)
var _calls := []  # the lesson's calls of this jet (_radio: the radio call the first unsaid one waits on)
var _launched := false  # a missile launched at the jet is on the RWR (_countermeasures)
var _key := ""  # the lesson flown now (_sweep)


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = ""  # the isolated records folder (Settings.records_dir): the front end reads the sortie from it
	var jet := OS.get_environment("SWEEP_JET")
	var secs := float(OS.get_environment("SWEEP_SECONDS")) if OS.get_environment("SWEEP_SECONDS") != "" else 1800.0
	rotate_stick = float(OS.get_environment("SWEEP_ROTATE")) if OS.get_environment("SWEEP_ROTATE") != "" else 1.0
	_lang = OS.get_environment("SWEEP_LANG") if OS.get_environment("SWEEP_LANG") != "" else "en"
	var course = JSON.parse_string(IafTraining.course(jet))
	process_frame.connect(_guard)
	for key in OS.get_environment("SWEEP_LESSONS").split(" ", false):
		var le := {}
		for p in course.phases:
			for l in p.lessons:
				if String(l.key) == key:
					le = l
		check(not le.is_empty(), "%s %s: a lesson of the course" % [jet, key])
		if not le.is_empty():
			await _sweep(jet, AIRFRAME[jet], le, secs)
	Engine.time_scale = 1.0


func _sweep(jet: String, airframe: String, le: Dictionary, secs: float) -> void:
	var key := String(le.key)
	var what := "%s %s" % [jet, key]
	_key = key
	settings().language = _lang
	_live = []
	_timeline = []
	_made = {}
	_launched = false
	_calls = (le.calls if le.get("calls") is Array else []).filter(
		func(c): return not c.has("jets") or c.jets == null or jet in c.jets
	)
	var tv: Node
	var t_start := Time.get_ticks_msec()
	if key in ["ground.cockpit", "ground.engine"]:
		await _fly_lesson(jet, key)
		tv = current_scene
		_tv = tv
		_note_live(tv)
	else:
		tv = await _start(String(le.mission), true)  # armed with the mission's loadout, as the game's Fly (fly.gd arm)
		_tv = tv
		var parking: Vector3 = tv.player_world()
		if tv.addon.instructor != null:
			tv.addon.instructor.said.connect(func(c): _timeline.append("%d %s" % [int(tv._sim_time), c]))
		await _watch(tv, 10.0, false)
		if not _live.is_empty():
			print("SWEEP-NOTE %s: a result on the ramp before anything was done: %s" % [what, _live])
		# A wingman (start.seat past 1) neither taxies nor takes off here: the probe's taxi and line-up are the lead's.
		# Its lessons are flown end to end by test_formation_lessons.gd's pilot; here the start-up and the shutdown on
		# the spot, the debrief and the record.
		var m = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % le.mission))
		var seat := int(m.start.get("seat", 1)) if m is Dictionary else 1
		var ground := key.begins_with("ground.")
		var path := []
		if seat > 1:
			_timeline.append("wingman (seat %d): the start-up and the shutdown on the spot" % seat)
			await _call(tv, "startup")
			await _card_to(tv, ["after_start"])
			await _until(tv, func(): return tv.flight.state().engine_on and tv.flight.state().avionics, 300.0)
			await _watch(tv, 20.0, false)
			await work_card(tv, what)
			await _wait_result(tv, 30.0)
		else:
			path = await _ground(tv, airframe, ground)
		if seat == 1 and not ground and tv.addon.result.is_empty() and not tv.crashed:
			await _air(tv, secs, Vector2(parking.x, parking.y))
			path = _taxi_path(airframe, "To")
		if not is_instance_valid(tv):  # the game ended the flight itself (shot down: a fail at once, §3.0)
			print("SWEEP %s: the flight ended by the game at %s; calls %s" % [what, _live, _timeline])
			print("SWEEP-VERDICT %s: the flight ended by the game (%s)" % [what, _live])
			_tv = null
			return
		if seat == 1 and tv.addon.result.is_empty() and not tv.crashed and tv.flight.state().on_ground:
			await _park(tv, path, Vector2(parking.x, parking.y), what)
	var addon: Node = tv.addon
	var ins: Node = addon.instructor
	var calls: Array = le.calls if le.get("calls") is Array else []
	var said: Array = Array(ins.done) if ins != null else []
	var unsaid := calls.map(func(c): return String(c.id)).filter(func(c): return not c in said)
	var first := ""
	for c in calls:
		if String(c.id) in unsaid and (not c.has("jets") or c.jets == null or jet in c.jets):
			first = "%s %s" % [c.id, c.get("when")]
			break
	var no_he: Array = ins.lines.filter(func(l): return String(l[1]) == "") if ins != null else []
	var graded := _graded(tv, what)
	var st: Dictionary = tv.flight.state()
	var where := (
		"crashed"
		if tv.crashed
		else ("on the ground %.0f kt" % float(st.speed_kt) if st.on_ground else "airborne %.0f ft" % float(st.alt_ft))
	)
	var t_sim: float = tv._sim_time
	_tv = null
	var sortie := await _end(tv)
	var pages := await _pages(sortie, key)
	print(
		(
			"SWEEP %s: %.0f s sim (%.0f s real), %s; live %s; calls %d/%d said, first unsaid %s, no Hebrew %d; %s; %s"
			% [
				what,
				t_sim,
				(Time.get_ticks_msec() - t_start) / 1000.0,
				where,
				_live if not _live.is_empty() else "none",
				said.size(),
				calls.size(),
				first if first != "" else "-",
				no_he.size(),
				pages,
				graded
			]
		)
	)
	print("SWEEP-CALLS %s: %s" % [what, _timeline if not _timeline.is_empty() else said])
	# The probe's own verdict (its checks above are test_mvp's, some not meant for every lesson): the content and the
	# screens; the items the recording, graded as the pilot's, rates Unsatisfactory (an exercise the probe does not fly
	# is one of them: read with the calls).
	var faults := PackedStringArray()
	if where == "crashed":
		faults.append("crashed")
	if not no_he.is_empty():
		faults.append("%d lines without Hebrew" % no_he.size())
	if "MISSING" in pages or "WRONG" in pages or "no sortie" in pages:
		faults.append(pages)
	var unsat := PackedStringArray()
	for g in graded.get_slice("; pilot ", 1).split(", "):
		var e := g.get_slice("[", g.get_slice_count("[") - 1).trim_suffix("]")
		if e.ends_with("/unsat"):
			unsat.append(e.get_slice(" ", 0))
	if not unsat.is_empty():
		faults.append("unsat " + " ".join(unsat))
	if first != "":
		faults.append("unsaid " + first)
	print("SWEEP-VERDICT %s: %s" % [what, "ok" if faults.is_empty() else "; ".join(faults)])


## Flies on `s` s of sim time (`radio`: the tower's call the moment expects made, _radio).
func _watch(tv: Node, s: float, radio := true) -> void:
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and tv._sim_time - t0 < s and not tv.crashed:
		await _tick(tv, radio)


## One frame: the live result noted, a pass's panel continued, the tower's call the moment expects made.
func _tick(tv: Node, radio := true) -> void:
	if not is_instance_valid(tv):
		await process_frame
		return
	_note_live(tv)
	await _continue_panel(tv)
	if radio:
		_radio(tv)
	_countermeasures(tv)
	await process_frame


## A missile launched at the jet (the RWR's launch flag, rising): the chaff and the flare keys pressed through the key
## table as the pilot does (lesson 8.1's `countermeasure_time`), once per launch.
func _countermeasures(tv: Node) -> void:
	var on: bool = tv.weapons.rwr.any_launch()
	if on and not _launched:
		_timeline.append("%d chaff and flare" % int(tv._sim_time))
		tv._command([68, 0, 0])
		tv._command([69, 0, 0])
	_launched = on


## Each frame, whatever the script waits on: the time compression held to the game's highest; the live result noted;
## a fail's flight held on (the flight would end into the debrief after its hold: the probe ends it itself, _end); a
## pass's panel continued.
func _guard() -> void:
	Engine.time_scale = minf(Engine.time_scale, MAX_TIME_SCALE)
	if _tv == null or not is_instance_valid(_tv) or _tv.get("addon") == null:
		return
	var r: Dictionary = _tv.addon.result
	if _live.is_empty() and not r.is_empty():
		_note_live(_tv)
		if not bool(r.get("pass", false)):
			_tv.addon.trainer.run_finish(false, INF)  # no end into the debrief after the fail's hold
	var done: Node = _tv.fe_overlay
	if done != null and done.get("page") == "accomplished":
		done.find_child("Continue", true, false).pressed.emit()


func _note_live(tv: Node) -> void:
	var r: Dictionary = tv.addon.result
	if _live.is_empty() and not r.is_empty():
		_live = [snappedf(tv._sim_time, 1.0), r.get("pass"), r.get("reasons")]


## The tower's call the radio menu marks as next (IafTraining.next_call), made as the pilot picks it; each call at most
## once in 20 s, the landing call once.
func _radio(tv: Node) -> void:
	_lesson_call(tv)
	var id := String(tv.addon.next_call())
	if id == "" or tv._sim_time - float(_made.get(id, -INF)) < 20.0 or id == "landing" and _made.has(id):
		return
	_made[id] = tv._sim_time
	_timeline.append("%d >%s" % [int(tv._sim_time), id])
	tv.addon.pick(id)


## The radio call (`called:<id>`: a tower request or an AWACS one) the first call of the lesson not yet said waits on,
## made once, as the briefing asks the pilot to.
func _lesson_call(tv: Node) -> void:
	var ins: Node = tv.addon.instructor
	if ins == null:
		return
	for c in _calls:
		if String(c.id) in ins.done:
			continue
		for w in c.get("when", []):
			var id := String(w).trim_prefix("called:")
			if id == String(w) or _made.has(id):
				continue
			if id.begins_with("awacs:"):
				_made[id] = tv._sim_time
				_timeline.append("%d >%s" % [int(tv._sim_time), id])
				tv.addon.awacs_pick(id.trim_prefix("awacs:"))
			elif id in tv.addon.calls() and id != "landing":
				_made[id] = tv._sim_time
				_timeline.append("%d >%s" % [int(tv._sim_time), id])
				tv.addon.pick(id)
		return


## A pass's panel (sim_flight.gd _accomplished) over the paused flight: Continue.
func _continue_panel(tv: Node) -> void:
	var done: Node = tv.fe_overlay
	if done != null and done.get("page") == "accomplished":
		done.find_child("Continue", true, false).pressed.emit()
		await process_frame


## The card worked by its controls (test_mvp.gd _fly_card) through the section named last in `upto`, from its current
## item.
func _card_to(tv: Node, upto: Array) -> void:
	var card = tv.addon.card
	var last := -1
	for i in card.sections.size():
		if String(card.sections[i].get("id", "")) in upto:
			last = i
	await _fly_card(tv, func(it): return int(it.section) <= last and tv.addon.result.is_empty())
	_timeline.append("%d card %s" % [int(tv._sim_time), card.current().get("id", "-")])


## Base `airframe`'s taxi path `way` ("From": the parking to the lineup; "To": the runway's exit to the parking).
func _taxi_path(airframe: String, way: String) -> Array:
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[JETS[airframe][2]]
	var path: Array = []
	for i in int(s["TaxiWayPts" + way]):
		path.append(Vector2(float(s["%sTaxiPtX%d" % [way, i]]), float(s["%sTaxiPtY%d" % [way, i]])))
	return path


## The start-up request and the auto start, the taxi request and the taxi to the holding point; past phase 1
## (`ground` false) the line-up, the take-off and the climb (test_mvp.gd takeoff's pilot). The way back to the parking
## from the holding point.
func _ground(tv: Node, airframe: String, ground: bool) -> Array:
	_timeline.append("%d >startup" % int(tv._sim_time))
	await _call(tv, "startup")
	await _card_to(tv, ["after_start"])
	await _until(tv, func(): return tv.flight.state().engine_on and tv.flight.state().avionics, 300.0)
	_note_live(tv)
	await _watch(tv, 20.0, false)  # the start-up calls after the avionics
	_timeline.append("%d >taxi" % int(tv._sim_time))
	await _call(tv, "taxi")
	await _card_to(tv, ["before_taxi"])  # the parking brake off once cleared to taxi
	var path := _taxi_path(airframe, "From")
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[JETS[airframe][2]]
	var hdg := float(s.RunwayNumber)
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)
	tv.scripted_stick = Vector2.ZERO
	await _taxi(tv, path.slice(0, -1), hdg, false)
	_note_live(tv)
	var back := path.slice(0, -1)
	back.reverse()
	if ground or not tv.addon.result.is_empty():
		await _watch(tv, 20.0)
		return back
	await _card_to(tv, ["before_takeoff"])
	_timeline.append("%d >lineup" % int(tv._sim_time))
	await _call(tv, "lineup")
	await _taxi(tv, [path[-1]], hdg)
	_timeline.append("%d >takeoff" % int(tv._sim_time))
	await _call(tv, "takeoff")
	_timeline.append("%d rotate at %.0f kt" % [int(tv._sim_time), _takeoff_technique(tv, airframe)])
	Engine.time_scale = 1.0  # the roll and the rotation in real time, as flown (×4's long steps lift off late)
	await _roll(tv, airframe, path[-1], hdg)
	_note_live(tv)
	tv.scripted_stick = null
	tv.scripted_rudder = null
	return back


## The route on the NAV autopilot for `secs` s (or to its last steerpoint), then the overhead pattern on the autopilot
## at the home base (`home`: the parking spot) to a stop on the runway; the tower's calls as the moment expects them.
func _air(tv: Node, secs: float, home: Vector2) -> void:
	Engine.time_scale = MAX_TIME_SCALE
	tv.flight.ap_set_route(tv._route_points())
	# NAV by the A key, as the pilot engages it: the HUD's sequencing then steers it to each next steerpoint.
	for k in 3:
		if tv.autopilot.mode != 2:
			tv.autopilot.key()
	var last: Vector2 = tv.route[-1].world if not tv.route.is_empty() else Vector2.INF
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and tv._sim_time - t0 < secs and not tv.crashed:
		var w: Vector3 = tv.player_world()
		# The last steerpoint selected (the HUD's sequencing) and reached: a route that ends where it began (the
		# Sufa's at Ramon) passes its last point's place on the way out too.
		var on_last: bool = tv.cockpit.current_waypoint == tv.route.size() - 1
		if on_last and Vector2(w.x, w.y).distance_to(last) < 3000.0 and tv._sim_time - t0 > 60.0:
			break
		await _tick(tv)
		if _key == "threats.rwr" and _launched and is_instance_valid(tv):
			await _defence(tv)
			break
	if not is_instance_valid(tv) or tv.crashed or tv.flight.state().on_ground:
		return
	var f = tv.flight
	# The home base's initial (the one nearest the parking spot): the autopilot flies there from the route's end.
	var i: Vector3 = f.ap_overhead_initial(Vector3(home.x, home.y, tv.player_world().z))
	if is_nan(i.x):
		print("SWEEP-NOTE no overhead initial for the landing")
		return
	f.ap_set_route(PackedFloat64Array([i.x, i.y, i.z, 0.0, 7.0]))
	f.ap_set_overhead(true)
	f.ap_engage(2, 0)
	t0 = tv._sim_time
	while is_instance_valid(tv) and tv._sim_time - t0 < 2400.0 and not tv.crashed:  # home from a range 300 km out
		var st: Dictionary = f.state()
		if st.on_ground and float(st.speed) < 2.0:
			break
		if f.ap_stage() == "none" and not st.on_ground:  # dropped on the way: on again
			_timeline.append("%d autopilot on again" % int(tv._sim_time))
			f.ap_set_route(PackedFloat64Array([i.x, i.y, i.z, 0.0, 7.0]))
			f.ap_set_overhead(true)
			f.ap_engage(2, 0)
		await _tick(tv)
	Engine.time_scale = TIME_SCALE
	if not is_instance_valid(tv):
		return
	f.ap_set_overhead(false)
	f.ap_engage(0, 0)
	await _watch(tv, 20.0)  # the calls after the landing


## Lesson 8.1's defence at the launch, as briefed (test_course_range_lessons.gd _defend: a hard turn to put the site
## at 3 or 9 o'clock, chaff each second as the missile closes, that heading held out of the site's reach); the way home
## from there (_air).
func _defence(tv: Node) -> void:
	var rg: Node = tv.addon.get_node_or_null("Range")
	if rg == null or rg.spec.sites.is_empty():
		return
	var at: Array = rg.spec.sites[0].at
	_timeline.append("%d defence" % int(tv._sim_time))
	var ok: bool = await _defend(tv, Vector2(float(at[0]), float(at[1])), _key)
	if is_instance_valid(tv):
		_timeline.append("%d out of reach %s" % [int(tv._sim_time), ok])
		Engine.time_scale = MAX_TIME_SCALE  # _defend ends at TIME_SCALE: the way home compressed again


## Taxied along `path` to the parking spot `spot`, then the card worked to its end: the shutdown (test_course_lessons.gd
## work_card).
func _park(tv: Node, path: Array, spot: Vector2, what: String) -> void:
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)
	tv.scripted_stick = Vector2.ZERO
	var w: Vector3 = tv.player_world()
	var hdg := rad_to_deg(atan2(spot.x - w.x, spot.y - w.y))
	var ok := await _taxi(tv, path + [spot], hdg, false)
	w = tv.player_world()
	_timeline.append("%d parked %s %.0f m" % [int(tv._sim_time), ok, Vector2(w.x, w.y).distance_to(spot)])
	await _watch(tv, 5.0)
	tv.scripted_stick = null
	tv.scripted_rudder = null
	if tv.addon.result.is_empty():
		await work_card(tv, what)
		await _wait_result(tv, 30.0)


## Flies on until the lesson's result comes or `s` s of sim time pass.
func _wait_result(tv: Node, s: float) -> void:
	var t0: float = tv._sim_time
	while tv.addon.result.is_empty() and tv._sim_time - t0 < s and not tv.crashed:
		await _tick(tv)
	_note_live(tv)


## The lesson's grades, "id flown/grade": live (the result's) and the recording graded as the pilot's flight (its
## autopilot column cleared); the recordings copied to SWEEP_KEEP.
func _graded(tv: Node, what: String) -> String:
	tv._log.flush()
	var rec := ProjectSettings.globalize_path(tv._log.get_path_absolute())
	var path := NavTest._pilot_flown(rec)
	var keep := OS.get_environment("SWEEP_KEEP")
	if keep != "":
		DirAccess.make_dir_recursive_absolute(keep)
		for f in [rec, path]:
			DirAccess.copy_absolute(f, keep.path_join(what.replace(" ", "_") + "-" + f.get_file()))
	var trainer: RefCounted = ClassDB.instantiate("IafTraining")
	var d = JSON.parse_string(trainer.score(path, tv.addon._readable(), settings().disk_path("res://data/airbases")))
	return "live %s; pilot %s" % [_grades(tv.addon.result), _grades(d)]


func _grades(d) -> String:
	if not d is Dictionary or d.is_empty() or d.has("error"):
		return "none %s" % (d.get("error", "") if d is Dictionary else d)
	var parts := PackedStringArray()
	for g in d.get("graded", []):
		parts.append("%s %s/%s" % [g.id, g.flown, g.grade])
	return "%s %s %s [%s]" % [d.get("grade"), d.get("pass"), d.get("reasons"), ", ".join(parts)]


## The flight ended as the player ends it (a pass's panel: Debrief), into the front end; the sortie logged (0 none).
func _end(tv: Node) -> int:
	Engine.time_scale = 1.0
	var got := [0]
	var addon: Node = tv.addon
	addon.tree_exited.connect(func(): got[0] = addon.sortie)
	var done: Node = tv.fe_overlay
	if done != null and done.get("page") == "accomplished":
		done.find_child("Debrief", true, false).pressed.emit()
	else:
		tv._end_flight(true)
	var t0 := Time.get_ticks_msec()
	while current_scene == tv or current_scene == null or current_scene.get("page") == null:
		if Time.get_ticks_msec() - t0 > 30000:
			break
		await process_frame
	await frames(3)
	return got[0]


## The sortie's debrief page in English and Hebrew and the Pilot screen's course logbook holding lesson `key`.
func _pages(sortie: int, key: String) -> String:
	var fe: Node = current_scene
	if sortie <= 0 or fe == null or not fe.has_method("open_debrief"):
		return "no sortie logged (%d)" % sortie
	var out_s := PackedStringArray(["sortie %d" % sortie])
	for lang in ["en", "he"]:
		settings().language = lang
		var ok: bool = fe.open_debrief(sortie)
		await frames(3)
		out_s.append("debrief %s %s" % [lang, "ok" if ok and fe.page == "debrief" else "MISSING (%s)" % fe.page])
		fe.show_page("pilot")
		await frames(3)
	settings().language = _lang
	var rec = JSON.parse_string(String(IafPilotLog.debrief(settings().records_db(), sortie)))
	var lesson := String(rec.get("lesson", "")) if rec is Dictionary else ""
	out_s.append("record lesson %s grade %s" % [lesson, rec.get("grade") if rec is Dictionary else "-"])
	if lesson != key:
		out_s.append("RECORD LESSON WRONG")
	return ", ".join(out_s)
