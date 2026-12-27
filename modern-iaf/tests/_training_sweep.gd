# Sweep probe (not a test; tools/training_sweep.sh runs it, one process per jet and lesson): each course lesson in
# SWEEP_LESSONS (keys, space-separated: "pattern.overhead") flown headless in jet SWEEP_JET (one of
# AIRFRAME's) from its mission's cold start by a scripted pilot, in SWEEP_LANG (en, he): lessons 1.1 and 1.2 by the card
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
# (test_course_range_lessons.gd _defend) and home from there; an engine fire and a flameout are worked by the emergency
# tab (_drive_roll, _restart, _emergency); a wingman's lesson (start.seat past 1) is started and shut
# down on its spot (test_formation_lessons.gd flies it end to end).
extends "res://tests/test_course_range_lessons.gd"

const NavTest := preload("res://tests/test_lessons_navigation.gd")
const MAX_TIME_SCALE := 4.0  # the game's highest time compression (terrain_view.gd _time_compress)
## The course's jet -> its airframe (test_mvp.gd JETS' keys).
const AIRFRAME := {"f16d": "f16", "f16i": "f16i", "f35i": "f35i", "f15i": "f15i", "f15c": "f15c"}
## The airframe's home base in the own iaf.ibx.
const SECTION := {"f16": "David", "f16i": "Ramon", "f35i": "Nevatim", "f15i": "Hatzerim", "f15c": "TelNof"}
## The lessons that grade a go-around.
const AROUND := ["pattern.touch_and_go", "pattern.check"]

var _live := []  # [sim time, pass, reasons] of the live result, once
var _timeline := []  # the instructor's calls and the pilot's tower calls (">id"), each with its sim time
var _made := {}  # tower call -> the sim time it was last made (_radio)
var _tv: Node  # the flight flown now (_guard)
var _lang := "en"  # the flight's language (SWEEP_LANG)
var _calls := []  # the lesson's calls of this jet (_radio: the radio call the first unsaid one waits on)
var _launched := false  # a missile launched at the jet is on the RWR (_countermeasures)
var _key := ""  # the lesson flown now (_sweep)
var _abort := false  # a fire on the take-off roll: the roll aborted (_drive_roll)
var _restarted := false  # and the engines started again (_restart)
var _relit := false  # the flameout worked (_emergency)
var _rwy := Vector3.ZERO  # the home runway: its lineup point and its heading
var _elev := 0.0
var _pilot := {}  # the recording's score, the autopilot's samples counted as the pilot's (_graded)
var _around := 0  # a touch-and-go lesson's passes flown: the touch-and-go, the go-around (_go_around)
var _pilot_alpha := 5.0  # the hand pilot's angle of attack, smoothed, and its throttle (_hand)
var _pilot_thr := 0.5
var _pilot_pull := 0.0  # its trim with the pitch CAS off
var _climbing := false  # _roll runs: the roll and the climb after it
var _home := false  # an emergency worked in flight: home at once, the route's rest left out (_air)


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = ""  # the isolated records folder (Settings.records_dir): the front end reads the sortie from it
	var jet := OS.get_environment("SWEEP_JET")
	var secs := float(OS.get_environment("SWEEP_SECONDS")) if OS.get_environment("SWEEP_SECONDS") != "" else 1800.0
	rotate_stick = float(OS.get_environment("SWEEP_ROTATE")) if OS.get_environment("SWEEP_ROTATE") != "" else 1.0
	_lang = OS.get_environment("SWEEP_LANG") if OS.get_environment("SWEEP_LANG") != "" else "en"
	# Looks alone, no flight figure: off, for the flights' time.
	for k in ["water", "particle_effects", "terrain_closeup", "shadows"]:
		settings().set(k, false)
	settings().scenery = "off"
	settings().ground_roads = "original"
	settings().night_lights = "original"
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
	_abort = false
	_restarted = false
	_relit = false
	_around = 0
	_home = false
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
	if where == "crashed" or where.begins_with("airborne"):
		faults.append(where)
	if _live.is_empty():
		faults.append("the lesson did not end")
	elif not _pilot.get("pass", false):
		faults.append("fails: " + " ".join(_pilot.get("reasons", ["no score"])))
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
	if _climbing and _tv.addon._failures_seen.has("gear_fault"):  # the gear stuck down: the climb held under its limit
		var st: Dictionary = _tv.flight.state()
		if not st.on_ground:
			_tv.throttle = 0.3 if float(st.cas_kt) > 235.0 else 0.74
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
				if tv.flight.switch("nws_high") >= 0:  # an F-15: UHF 1 on the Eitam (6), the microphone switch forward
					for k in [6, 13]:
						tv._command([250, k, 0])
					tv._command([306, 0, 0])
				_timeline.append("%d >%s" % [int(tv._sim_time), id])
				tv.addon.awacs_pick(id.trim_prefix("awacs:"))
			elif ":" in id:  # a flight command, "<command>:<addressee>": 40 s apart, the flight in its new shape
				if tv._sim_time - float(_made.get("flight", -INF)) >= 40.0:
					_made[id] = tv._sim_time
					_made["flight"] = tv._sim_time
					_timeline.append("%d >%s %s" % [int(tv._sim_time), id, _order(tv, id)])
			elif id in tv.addon.calls() and id != "landing":
				_made[id] = tv._sim_time
				_timeline.append("%d >%s" % [int(tv._sim_time), id])
				tv.addon.pick(id)
		return


## The flight command `id`; an F-15 gives it on UHF 2, the microphone switch aft, then forward again.
func _order(tv: Node, id: String) -> String:
	var f15: bool = tv.flight.switch("nws_high") >= 0
	if f15:
		tv._command([306, 1, 0])
	tv.addon.flight_command(int(id.get_slice(":", 1)), id.get_slice(":", 0))
	if f15:
		tv._command([306, 0, 0])
	return "heard" if id in tv.addon.called else "not heard"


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
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[SECTION[airframe]]
	var path: Array = []
	for i in int(s["TaxiWayPts" + way]):
		path.append(Vector2(float(s["%sTaxiPtX%d" % [way, i]]), float(s["%sTaxiPtY%d" % [way, i]])))
	return path


func _line_from(airframe: String, lineup: Vector2) -> void:
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[SECTION[airframe]]
	_rwy = Vector3(lineup.x, lineup.y, float(s.RunwayNumber))
	_elev = float(s.LineupLocZ)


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
	_line_from(airframe, path[-1])
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[SECTION[airframe]]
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
	if _abort and not tv.crashed:
		await _restart(tv)
		await _taxi_back(tv, path[-1], hdg)
		await _roll(tv, airframe, path[-1], hdg)
	_note_live(tv)
	tv.scripted_stick = null
	tv.scripted_rudder = null
	return back


func _roll(tv: Node, id: String, lineup: Vector2, hdg: float) -> void:
	_climbing = true
	await super(tv, id, lineup, hdg)
	_climbing = false


## The roll's steering; a fire on it aborts the take-off: the throttle to idle and the brakes until _roll's 120 s end.
func _drive_roll(tv: Node, err: float) -> void:
	super(tv, err)
	if tv.addon._fire_was and not _abort:
		_abort = true
		_timeline.append("%d abort at %.0f kt" % [int(tv._sim_time), float(tv.flight.state().speed_kt)])
	if _abort and not _restarted:
		tv.throttle = 0.0
		tv.brakes = true


## After an abort: the engines off until the fire is out, then started again where the jet stands.
func _restart(tv: Node) -> void:
	tv.addon.throttle_off()
	await _until(tv, func(): return not tv.addon._fire_was, 60.0)
	await _watch(tv, 30.0, false)  # the engines wind down
	tv._command([200, 0, 0])
	var up := await _until(tv, func(): return tv.flight.state().engine_on and tv.flight.state().avionics, 400.0)
	_timeline.append("%d engines on again %s" % [int(tv._sim_time), up])
	_restarted = true


## After the restart: a turn on the runway, back past the lineup point beside its line, and lined up on it again.
func _taxi_back(tv: Node, lineup: Vector2, hdg: float) -> void:
	var dir := Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)))
	var side := Vector2(dir.y, -dir.x) * 14.0
	var here := lineup - dir * _on_line(tv).x
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)
	await _taxi(
		tv, [here + dir * 45.0 - side, here + dir * 45.0 + side, lineup + side - dir * 5.0, lineup + dir * 30.0], hdg
	)
	_timeline.append("%d lined up again" % int(tv._sim_time))


## The gear stuck down or the flight controls on fixed gains: the jet flown by hand, slow (the emergency tab's limits:
## the autopilot's NAV flies 350 kt true at the least, and its laws know neither).
func _slow(tv: Node) -> bool:
	return ["gear_fault", "standby_gains", "cas_pitch"].any(func(f): return tv.addon._failures_seen.has(f))


## The hand pilot's stick and throttle for this frame: heading `hdg`, a vertical speed `vs` (m/s), `kt`
## calibrated, at most `bank` deg.
func _hand(tv: Node, hdg: float, vs: float, kt: float, bank := 30.0) -> void:
	var st: Dictionary = tv.flight.state()
	var dt := minf(tv.get_process_delta_time(), 0.1)
	_pilot_alpha = lerpf(_pilot_alpha, rad_to_deg(float(st.alpha)), clampf(dt / 1.5, 0.0, 1.0))
	if vs > 0.0:  # no climb the speed does not allow
		vs = minf(vs, clampf(25.0 - kt + float(st.cas_kt), 0.0, vs))
	var path := rad_to_deg(asin(clampf(vs / maxf(float(st.speed), 40.0), -0.3, 0.3)))
	var lift := (vs - float(st.vs_fpm) * 0.00508) * 0.3
	var pitch := clampf(path + _pilot_alpha * cos(deg_to_rad(float(st.roll))) + lift, -15.0, 25.0)
	if tv.addon._failures_seen.has("cas_pitch"):  # the stick alone holds the nose: the pull kept until it is there
		_pilot_pull = clampf(_pilot_pull + (pitch - float(st.pitch)) * 0.05 * dt, -0.2, 0.4)
	var roll := clampf(wrapf(hdg - float(st.heading), -180.0, 180.0) * 5.0, -bank, bank)
	tv.scripted_stick = Vector2(
		clampf((roll - float(st.roll)) * 0.03, -0.5, 0.5),
		clampf((pitch - float(st.pitch)) * 0.1 + _pilot_pull, -0.4, 0.6)
	)
	tv.scripted_rudder = 0.0
	var err := kt - float(st.cas_kt)
	tv.speed_brake_sw = 1 if err < -8.0 and tv.player_world().z - _elev > 100.0 else -1
	_pilot_thr = clampf(_pilot_thr + err * 0.004 * dt, 0.0, 0.74)
	tv.throttle = clampf(_pilot_thr + err * 0.02, 0.0, 0.74)


## Takes the jet from the autopilot (_hand flies it); _give gives it back.
func _take(tv: Node) -> void:
	tv.flight.ap_engage(0, 0)
	_pilot_thr = clampf(float(tv.throttle), 0.1, 0.74)
	_pilot_alpha = rad_to_deg(float(tv.flight.state().alpha))
	_pilot_pull = 0.0
	Engine.time_scale = 2.0


func _give(tv: Node) -> void:
	tv.scripted_stick = null
	tv.scripted_rudder = null
	Engine.time_scale = MAX_TIME_SCALE


## The jet against the home runway: metres short of the lineup, right of the centreline, above it.
func _on_line(tv: Node) -> Vector3:
	var dir := Vector2(sin(deg_to_rad(_rwy.z)), cos(deg_to_rad(_rwy.z)))
	var w: Vector3 = tv.player_world()
	var rel := Vector2(w.x, w.y) - Vector2(_rwy.x, _rwy.y)
	return Vector3(-rel.dot(dir), rel.dot(Vector2(dir.y, -dir.x)), w.z - _elev)


## The rest of the route by hand at 240 kt, then 20 km out on the runway's line at 900 m. `how` "low"
## (3.2): the route at 500 ft above the ground and 420 kt true, to its last steerpoint; "ils": to it at 300 kt.
func _route_by_hand(tv: Node, how := "") -> void:
	_take(tv)
	_timeline.append("%d by hand" % int(tv._sim_time))
	var dir := Vector2(sin(deg_to_rad(_rwy.z)), cos(deg_to_rad(_rwy.z)))
	var gate := Vector2(_rwy.x, _rwy.y) - dir * 20000.0
	var t0: float = tv._sim_time
	var done := false
	var was := INF
	var gate_in: Vector2 = Vector2.INF  # "ils" from the airfield's side: first 18 km before the first steerpoint
	if how == "ils" and tv.route.size() == 2:
		gate_in = tv.route[tv.cockpit.current_waypoint].world - dir * 18000.0
	while is_instance_valid(tv) and not tv.crashed and tv._sim_time - t0 < 2400.0:
		var w: Vector3 = tv.player_world()
		var i: int = tv.cockpit.current_waypoint
		var to: Vector2 = gate if done or tv.route.is_empty() else tv.route[i].world
		if gate_in != Vector2.INF:
			to = gate_in
			if to.distance_to(Vector2(w.x, w.y)) < 3000.0:
				gate_in = Vector2.INF
				continue
		var d := to.distance_to(Vector2(w.x, w.y))
		var h: float = _elev + 900.0 if done or tv.route.is_empty() else float(tv.route[i].alt)
		if done and d < 3000.0:
			break
		if not done and (tv.route.is_empty() or i == tv.route.size() - 1 and to != gate_in and d < 1500.0 and d > was):
			if how != "":
				_give(tv)
				return
			done = true
			continue
		was = d
		var vs := clampf((h - w.z) * 0.1, -10.0, 20.0)
		if how == "low":
			vs = _contour(tv, w)
		var hdg := rad_to_deg(atan2(to.x - w.x, to.y - w.y))
		if how == "ils" and to != gate_in:  # both steerpoints are on the final's line: flown along it
			hdg = _rwy.z - clampf(_on_line(tv).y * 0.015, -60.0, 60.0)
			vs = clampf((h - w.z) * 0.1, -20.0, 20.0)
		_hand(tv, hdg, vs, {"low": 430.0, "ils": 296.0}.get(how, 240.0), 45.0 if how == "low" else 30.0)
		await _tick(tv)


## The vertical speed along the ground 500 ft above it, planned 4.5 s ahead: the middle of the highest and the lowest
## ground of 2 s, averaged over 4 s, so that a ridge is climbed before it (checked offline against the best flyable
## path of the Baz's 3.2: 217 ft off at the worst, 180 the least possible).
func _contour(tv: Node, w: Vector3) -> float:
	var st: Dictionary = tv.flight.state()
	var v := maxf(float(st.speed), 100.0)
	var rate := 9.81 * tan(deg_to_rad(clampf(float(st.roll), -60.0, 60.0))) / v
	var g: Array[float] = []
	for k in 16:  # the ground from 3 s behind to 4.5 s ahead on the turn's arc
		var t := -3.0 + 0.5 * k
		var h := deg_to_rad(float(st.heading)) + rate * t * 0.5
		var at = tv.terrain.height_at(tv.world_to_scene(w + Vector3(sin(h), cos(h), 0.0) * v * t))
		g.append(float(at) if at != null else w.z - 152.4)
	var ref := func(i: int) -> float:  # at -3 + i / 2 s
		var sum := 0.0
		for k in range(i - 4, i + 5):
			var near := g.slice(maxi(k - 2, 0), k + 3)
			sum += (near.max() + near.min()) * 0.5
		return sum / 9.0 + 152.4
	return clampf(ref.call(9) - ref.call(7) + (ref.call(6) - w.z) * 0.5, -45.0, 45.0)


## The ILS by hand from the fix: 300 kt, the localizer, level to the 3° glide path, the gear there, the on-speed angle
## of attack, the flare and the stop. `around`: a go-around at 220 ft instead of the flare.
func _ils(tv: Node, around := false) -> void:
	_timeline.append("%d ILS by hand" % int(tv._sim_time))
	var aoa := float(settings().airframe(tv.player.type).get("course", {}).get("final_aoa_deg", 13.0))
	if _slow(tv):  # the standby gains' 12° at most
		aoa -= 1.0
	var h0 := _on_line(tv).z
	var kt := 190.0
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and not tv.crashed and tv._sim_time - t0 < 900.0:
		var st: Dictionary = tv.flight.state()
		var at := _on_line(tv)
		if st.on_ground:
			tv.throttle = 0.0
			tv.brakes = true
			tv.scripted_stick = Vector2(-float(st.roll) * 0.03, 0.0)
			var dir := Vector2(sin(deg_to_rad(_rwy.z)), cos(deg_to_rad(_rwy.z)))
			super._drive_roll(tv, _bearing_err(tv, Vector2(_rwy.x, _rwy.y) + dir * (300.0 - at.x)))
			if float(st.speed) < 2.0:
				break
			await _tick(tv)
			continue
		if around and at.z < 67.0 and at.x < 3000.0:
			await _go_around(tv)
			return
		var path := at.x * tan(deg_to_rad(3.0))
		var vs := clampf((h0 - at.z) * 0.1, -5.0, 5.0)
		var on_path := path < h0 + 60.0
		if on_path:
			vs = -float(st.speed) * sin(deg_to_rad(3.0))
			vs = clampf(vs + (path - at.z) * 0.15, minf(vs * 1.6, -8.0), 2.0)
			if not tv.gear_down:
				if float(st.speed) * 1.943844 < 299.0:
					tv._toggle_gear()
			else:
				if absf(float(st.cas_kt) - kt) < 8.0:
					kt = clampf(kt + (float(st.aoa) - aoa) * 0.4 * tv.get_process_delta_time(), 140.0, 230.0)
				if float(st.cas_kt) < 230.0 and tv.flaps == 0.0:
					tv._flaps_lever()
		var agl: float = at.z - 2.3
		var v := kt
		if not on_path or not tv.gear_down:
			v = 240.0 if _slow(tv) or _key in AROUND else 292.0 if path < h0 + 150.0 else 300.0
			if on_path and at.z < 650.0:  # the gear goes down below 300 kt true
				v = minf(v, 296.0 * float(st.cas_kt) / (float(st.speed) * 1.943844))
		if on_path and agl < 20.0:  # the flare
			vs = maxf(vs, -maxf(agl * 0.35, 1.2 if _slow(tv) else 0.8))
		_hand(tv, _rwy.z - clampf(at.y * 8.0 / maxf(float(st.speed), 50.0), -30.0, 30.0), vs, v)
		if on_path and agl < (3.0 if _slow(tv) else 6.0):
			tv.throttle = 0.0
		await _tick(tv)


## The closed pattern by hand at 1,500 ft and 240 kt: the downwind 5.5 km left of the runway, to 10 km before it.
func _closed(tv: Node) -> void:
	_take(tv)
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and not tv.crashed and _on_line(tv).x < 10000.0 and tv._sim_time - t0 < 600.0:
		var at := _on_line(tv)
		var hdg := _rwy.z + 180.0 + clampf((at.y + 5500.0) * 0.02, -90.0, 90.0)
		_hand(tv, hdg, clampf((455.0 - at.z) * 0.1, -5.0, 8.0), 240.0)
		await _tick(tv)
		await _emergency(tv)


## A go-around from the final or the runway: military power, the climb, the gear up; the autopilot flies the next one.
func _go_around(tv: Node) -> void:
	_around += 1
	_timeline.append("%d around from %.0f m" % [int(tv._sim_time), _on_line(tv).z])
	_take(tv)
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and not tv.crashed and _on_line(tv).z < 450.0 and tv._sim_time - t0 < 120.0:
		_hand(tv, _rwy.z, 6.0 if _on_line(tv).z < 60.0 else 12.0, 240.0)
		var st: Dictionary = tv.flight.state()
		if st.on_ground:  # the tail clear of the runway
			tv.scripted_stick.y = clampf((8.0 - float(st.pitch)) * 0.1, -0.4, 0.4)
		tv.brakes = false
		tv.throttle = 0.74
		if tv.gear_down and tv._sim_time - t0 > 6.0:
			tv._toggle_gear()
		await _tick(tv)
	_give(tv)


## Lesson 2.4 by hand: the climb to 15,000 ft, 40 s at the slow flight's speed, back to idle until the angle
## of attack is past 22°, the recovery, and a level turn at the corner speed past 7 g.
func _edges(tv: Node) -> void:
	var c: Dictionary = settings().airframe(tv.player.type).get("course", {})
	var hdg := float(tv.flight.state().heading)
	_take(tv)
	while not tv.crashed and tv.player_world().z < 4600.0:
		_hand(tv, hdg, 20.0, 330.0)
		tv.throttle = 0.74
		await _tick(tv)
	var h: float = maxf(tv.player_world().z, 4600.0)
	var level := func() -> float: return clampf((h - tv.player_world().z) * 0.1, -8.0, 8.0)
	var t0: float = tv._sim_time
	var slow_from := INF
	while not tv.crashed and tv._sim_time - t0 < 400.0 and tv._sim_time - slow_from < 40.0:
		_hand(tv, hdg, level.call(), float(c.slow_kt))
		if slow_from == INF and absf(float(tv.flight.state().cas_kt) - float(c.slow_kt)) < 3.0:
			slow_from = tv._sim_time
		await _tick(tv)
	_timeline.append("%d slow flight held" % int(tv._sim_time))
	t0 = tv._sim_time
	while not tv.crashed and float(tv.flight.state().aoa) < 22.5 and tv._sim_time - t0 < 60.0:
		_hand(tv, hdg, level.call(), 0.0)
		tv.throttle = 0.0
		tv.scripted_stick.y = clampf((tv._sim_time - t0) * 0.05, 0.0, 1.0)
		await _tick(tv)
	_timeline.append("%d %.0f deg of angle of attack" % [int(tv._sim_time), float(tv.flight.state().aoa)])
	t0 = tv._sim_time
	while not tv.crashed and float(tv.flight.state().cas_kt) < float(c.corner_kt) + 8.0 and tv._sim_time - t0 < 180.0:
		_hand(tv, hdg, -5.0, float(c.corner_kt) + 60.0)
		tv.throttle = 1.0
		await _tick(tv)
	t0 = tv._sim_time
	Engine.time_scale = 1.0
	while not tv.crashed and tv._sim_time - t0 < 8.0:
		var st: Dictionary = tv.flight.state()
		tv.throttle = 1.0
		tv.scripted_stick = Vector2(
			clampf((80.0 - float(st.roll)) * 0.04, -1.0, 1.0),
			clampf(0.5 + (7.1 - float(st.g)) * 0.3, 0.0, 1.0) if float(st.roll) > 60.0 else 0.0
		)
		await _tick(tv)
	_timeline.append("%d corner turn, %.0f kt" % [int(tv._sim_time), float(tv.flight.state().cas_kt)])
	_give(tv)


## A failure in flight, once each start, by the emergency tab. A fire: the autopilot off, the throttle at idle, wings
## level, until it is out. A flameout: the failed engine's throttle to OFF, then lit again.
func _emergency(tv: Node) -> void:
	if tv.flight.state().on_ground:
		return
	if tv.addon._fire_was:
		_timeline.append("%d fire: throttle idle" % int(tv._sim_time))
		tv.flight.ap_engage(0, 0)
		var t0: float = tv._sim_time
		while tv.addon._fire_was and tv._sim_time - t0 < 60.0 and not tv.crashed:
			var st: Dictionary = tv.flight.state()
			tv.throttle = 0.0
			tv.scripted_stick = Vector2(
				clampf(-float(st.roll) * 0.03, -0.5, 0.5), clampf(-float(st.pitch) * 0.1, -0.3, 0.5)
			)
			await _tick(tv)
		tv.scripted_stick = null
		_timeline.append("%d fire out %s" % [int(tv._sim_time), not tv.addon._fire_was])
		_home = _key.begins_with("pattern.")
	elif tv.addon._failures_seen.has("gen_epu") and not _made.has("emer_gen") and tv.flight.switch("nws_high") >= 0:
		_made["emer_gen"] = tv._sim_time  # an F-15: EMER GEN to MAN
		if tv.get("cockpit_3d") != null and tv.cockpit_3d.clickable != null:
			tv.cockpit_3d.clickable._system_put("emer_gen", 1.0)
			_timeline.append("%d EMER GEN to MAN" % int(tv._sim_time))
	elif tv.addon._failures_seen.has("flameout") and not _relit:
		_relit = true
		_timeline.append("%d flameout: %.0f kt" % [int(tv._sim_time), float(tv.flight.state().cas_kt)])
		var twin: bool = tv.flight.switch("nws_high") >= 0  # an F-15: the right throttle moves by itself (records 301, 299)
		if twin:
			tv._command([320, 1, -1])
			await _until(tv, func(): return float(tv.flight.state().rpm) < 0.45, 60.0)
			tv._command([320, 18, -1])
		else:
			tv.flight.ap_engage(0, 0)
			tv.addon.throttle_off()
			await frames(3)
			tv.throttle = 0.4
		var up := await _until(tv, func(): return String(tv.flight.state().get("start_phase", "")) == "running", 90.0)
		_timeline.append("%d relit %s" % [int(tv._sim_time), up])
		if up and twin:
			tv._command([320, 18, -1])
		_home = _key.begins_with("pattern.")


func _give_back(tv: Node) -> void:
	if is_instance_valid(tv):
		_give(tv)
		Engine.time_scale = TIME_SCALE


## The route's points with the times of its speeds from now on (phase 3's lessons grade the time between them; without
## one NAV flies 535 kt true).
func _timed(tv: Node, pts: PackedFloat64Array) -> PackedFloat64Array:
	if _key.begins_with("navigation."):
		var w: Vector3 = tv.player_world()
		var from := Vector2(w.x, w.y)
		var t: float = tv._sim_time
		for k in range(0, pts.size(), 5):
			var to := Vector2(pts[k], pts[k + 1])
			t += from.distance_to(to) / 216.0
			pts[k + 3] = t
			from = to
	return pts


## NAV by the A key, as the pilot engages it: the HUD's sequencing then steers it to each next steerpoint.
func _nav(tv: Node) -> void:
	for k in 3:
		if tv.autopilot.mode != 2:
			tv.autopilot.key()


## The route on the NAV autopilot for `secs` s (or to its last steerpoint), then the overhead pattern on the autopilot
## at the home base (`home`: the parking spot) to a stop on the runway; the tower's calls as the moment expects them.
func _air(tv: Node, secs: float, home: Vector2) -> void:
	Engine.time_scale = MAX_TIME_SCALE
	tv.flight.ap_set_route(_timed(tv, tv._route_points()))
	_nav(tv)
	var check_ride := _key.ends_with(".check")
	if check_ride:
		await _card_to(tv, ["after_takeoff"])
	var last: Vector2 = tv.route[-1].world if not tv.route.is_empty() else Vector2.INF
	var t0: float = tv._sim_time
	while is_instance_valid(tv) and tv._sim_time - t0 < secs and not tv.crashed:
		var w: Vector3 = tv.player_world()
		# The last steerpoint selected (the HUD's sequencing) and reached: a route that ends where it began (the
		# Sufa's at Ramon) passes its last point's place on the way out too.
		var on_last: bool = tv.cockpit.current_waypoint == tv.route.size() - 1
		var on_ils: bool = tv.cockpit.current_waypoint >= tv.route.size() - 2  # the last two on the final's line
		if on_last and Vector2(w.x, w.y).distance_to(last) < 3000.0 and tv._sim_time - t0 > 60.0:
			break
		await _tick(tv)
		await _emergency(tv)
		if _slow(tv):
			await _route_by_hand(tv)
			await _ils(tv)
			break
		if _key == "navigation.instruments" or _key == "navigation.check" and on_ils:
			if check_ride:  # on the autopilot still; the gear and the flaps on the glide path
				await _fly_card(tv, func(it): return not it.id in ["gear_down_ldg", "flaps_ldg", "gear_down", "flaps"])
			await _route_by_hand(tv, "ils")
			break
		if _key == "navigation.low_level":
			await _route_by_hand(tv, "low")
			break
		if _key == "pattern.high_aoa":
			await _edges(tv)
			_home = true
		if _home:
			break
		if tv.autopilot.mode != 2 and not tv.crashed:  # a check ride's emergency worked: the route flown on
			_nav(tv)
		if _key == "threats.rwr" and _launched and is_instance_valid(tv):
			await _defence(tv)
			break
	if is_instance_valid(tv) and _key in ["navigation.instruments", "navigation.check"] and not _slow(tv):
		_take(tv)
		await _ils(tv)
	if not is_instance_valid(tv) or tv.crashed or tv.flight.state().on_ground:
		_give_back(tv)
		return
	var f = tv.flight
	# The home base's initial (the one nearest the parking spot): the autopilot flies there from the route's end.
	var i: Vector3 = f.ap_overhead_initial(Vector3(home.x, home.y, tv.player_world().z))
	if is_nan(i.x):
		print("SWEEP-NOTE no overhead initial for the landing")
		return
	var way := PackedFloat64Array([i.x, i.y, i.z, 0.0, 7.0])
	f.ap_set_route(way)
	f.ap_set_overhead(true)
	f.ap_engage(2, 0)
	t0 = tv._sim_time
	var card_done := false
	while is_instance_valid(tv) and tv._sim_time - t0 < 2400.0 and not tv.crashed:  # home from a range 300 km out
		var st: Dictionary = f.state()
		if st.on_ground and float(st.speed) < 2.0:
			break
		await _emergency(tv)
		if _key in AROUND and st.on_ground:
			await _go_around(tv)
			await _closed(tv)
			await _ils(tv, true)
			await _closed(tv)
			await _ils(tv)
			break
		if check_ride and not card_done and tv.gear_down:
			card_done = true
			await _card_to(tv, ["before_landing"])
		if f.ap_stage() == "none" and not st.on_ground:  # dropped on the way: on again
			_timeline.append("%d autopilot on again" % int(tv._sim_time))
			f.ap_set_route(way)
			f.ap_set_overhead(true)
			f.ap_engage(2, 0)
		await _tick(tv)
	Engine.time_scale = TIME_SCALE
	if not is_instance_valid(tv):
		return
	if not tv.crashed and not f.state().on_ground:  # never let go of a flying jet
		print("SWEEP-NOTE not landed in 2400 s: %s" % f.ap_stage())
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
		await _wait_result(tv, 120.0)  # the engine's run-down to 1 % RPM takes 61 s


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
	_pilot = d if d is Dictionary else {}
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
