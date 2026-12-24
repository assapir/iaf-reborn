# Phase 4's lessons (modern-iaf/docs/training.md §16.8), headless, for each jet (the Barak at Ramat David, the Sufa at
# Ramon, the Adir at Nevatim):
# - the content resolves: each lesson's briefing (its eight sections, the names filled in), the notebook's Lesson tab
#   and the instructor's calls (check ride 4 none), every test known, each `called:` a radio call or a flight command,
#   each `lead_order:` an order of the lesson's lead_plan; its mission compiled and naming the lesson;
# - each lesson loads: the lesson's rules, the player's number in the flight (start.seat) with an AI lead, the pairs
#   take-off, the lead's plan taken, the record scored with the course's graded items;
# - lesson 4.2 in the air: the AI lead's line abreast and tac turn said, recorded as lead_order events, the player's
#   `formation` events recorded, the turn swapping the sides;
# - with `-- --full`, lessons 4.1 and 4.2 flown end to end by a test pilot (IafAi.pilot: the AI #2's tree flies the
#   player's jet through its autopilot): the pairs take-off, the lead's orders and tac turns, the rejoin, home and the
#   landing, parked with the engine off; the lesson's end (flight_landed among its end tests) and its graded items
#   formation_position and rejoin_time with the values flown (`--lessons night,check`: 4.5 and check ride 4 instead,
#   the check ride's flight commands given to the wingman in the air).
# The flights' grades repeat only with a fixed frame time (`--fixed-fps 60`; else the ×4 time compression scales the
# machine's own frame time: 38 and 44 m for one F-16I 4.2 on two machines).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_formation_lessons.gd --log-file <temp> [-- --jet f16i] [-- --load-only] [-- --full]
extends "res://tests/test_mvp.gd"

const UNITS := ["f16d", "f16i", "f35i", "f15i", "f15c"]
const TESTS := [
	"start",
	"idle",
	"aligned",
	"hold_point",
	"lined_up",
	"initial",
	"over_runway",
	"downwind",
	"final_turn",
	"final",
	"touchdown_zone",
	"climb_out",
	"slowed",
	"parked",
	"engine_off",
	"power_off",
	"airborne",
	"in_slot",
	"flight_joined",
	"flight_landed"
]


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-formation-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	settings().language = "en"
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--jet") + 1] if args.has("--jet") else ""
	var sf = load("res://flight/sim_flight.gd")
	var calls: Array = sf.ITEMS.map(func(x): return x[0])
	var commands: Array = (sf.COMMANDS + sf.SHAPES + sf.SPACING).map(func(x): return x[0])
	for unit in UNITS:
		if only != "" and unit != only:
			continue
		if unit == "f15c":
			Baz.register(settings())
		var course = JSON.parse_string(IafTraining.course(unit))
		var phase: Dictionary = course.phases.filter(func(p): return p.id == "formation")[0]
		check(phase.lessons.size() == 6, "%s: six formation lessons" % unit)
		for le: Dictionary in phase.lessons:
			_content(unit, le, calls, commands)
		for le: Dictionary in phase.lessons:
			await _loads(unit, le)
		if not args.has("--load-only"):
			await _tac_turn(unit)
			if args.has("--full"):  # (the whole flights: 25 min a jet at --fixed-fps 60)
				var few := args[args.find("--lessons") + 1] if args.has("--lessons") else "wingman,tactical"
				for l in few.split(","):
					await _full_flight(unit, l)
	Engine.time_scale = 1.0


func _content(unit: String, le: Dictionary, calls: Array, commands: Array) -> void:
	var key := String(le.key)
	var what := "%s %s" % [unit, key]
	var text := JSON.stringify(le.briefing) + JSON.stringify(le.lesson_tab)
	for s in ["mission", "target", "enemy", "our_forces", "weather_area", "execution", "coordination", "signal"]:
		check(le.briefing.get(s, []).size() > 0, "%s: the briefing's %s" % [what, s])
	check(not "{jet}" in text and not "{base}" in text, "%s: the names filled in" % what)
	check(le.lesson_tab is Array and le.lesson_tab.size() > 0, "%s: the notebook's Lesson tab" % what)
	var check_ride := String(le.kind) == "check"
	check(check_ride == (le.calls == null or le.calls.is_empty()), "%s: calls, none in a check ride" % what)
	var m: Dictionary = settings().load_json("res://data/missions/%s.json" % le.mission)
	var orders: Array = m.get("lead_plan", []).map(func(p): return String(p.order))
	var tests: Array = m.get("training", {}).get("end", []).duplicate()
	for c in le.calls if le.calls is Array else []:
		tests.append_array(c.when)
	for t: String in tests:
		var arg := t.substr(t.find(":") + 1)
		match t.get_slice(":", 0):
			"called":
				var ok := arg in calls or (arg.get_slice(":", 0) in commands and arg.get_slice(":", 1).is_valid_int())
				check(ok, "%s: %s is a radio call or a flight command" % [what, t])
			"lead_order":
				check(arg in orders, "%s: %s is in the lead's plan" % [what, t])
			_:
				check(t in TESTS, "%s: %s is a test" % [what, t])
	for c in m.training.calls:
		var ok: bool = c in calls or (c.get_slice(":", 0) in commands and c.get_slice(":", 1).is_valid_int())
		check(ok, "%s: the mission's call %s" % [what, c])
	check(String(m.get("lesson", "")) == key, "%s: its mission %s names the lesson" % [what, le.mission])
	check(sim_mission(String(le.mission)) >= 0, "%s: its mission compiled" % what)


func _loads(unit: String, le: Dictionary) -> void:
	var what := "%s %s" % [unit, le.key]
	var m: Dictionary = settings().load_json("res://data/missions/%s.json" % le.mission)
	var tv := await _start(String(le.mission))
	var addon: Node = tv.addon
	check(String(addon.rules.get("kind", "")) == "lesson", "%s: loads as a lesson" % what)
	await fly(tv, 1.0)
	var fa = tv.ai.flight_ai
	check(fa != null, "%s: the flight's AI" % what)
	if fa != null:
		var seat := int(m.start.get("seat", 1))
		var me: Dictionary = fa.state(seat)
		check(
			String(me.get("role", "")) == ("lead" if seat == 1 else "wingman"), "%s: the player is #%d" % [what, seat]
		)
		if seat > 1:
			check(String(fa.state(1).get("role", "")) == "lead", "%s: an AI jet leads" % what)
		check(fa.state(int(m.start.count)).size() > 0, "%s: %d jets" % [what, m.start.count])
	var d: Dictionary = addon.score()
	check(String(d.get("lesson", "")) == String(le.key), "%s: the record's lesson (%s)" % [what, d.get("lesson")])
	# (A check ride leaves out the emergency items its emergency gave no occasion for: training.rs emergency_only.)
	var n: int = d.get("graded", []).size()
	var ok: bool = n == le.items.size() if String(le.kind) != "check" else n > 0 and n <= le.items.size()
	check(ok, "%s: the course's graded items (%d of %d)" % [what, n, le.items.size()])
	addon.result = {"pass": true}  # not flown on: no sortie logged at the exit


## Lesson 4.2 put in the air (the dev hooks: the player's jet airborne, the flight behind it): the lead's line abreast
## and its tac turn right, each said and recorded, and the player's `formation` events in the recording.
func _tac_turn(unit: String) -> void:
	var what := "%s formation.tactical in the air" % unit
	var tv := await _start("%s_formation_tactical" % unit)
	var o: Vector3 = tv.player_world()
	var pos: Vector3 = tv.world_to_scene(Vector3(o.x, o.y, o.z + 3000.0))
	tv.rig.position = pos
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(160.0, 0, 0), airborne_flags()
	)
	tv.gear_down = false
	tv.flaps = 0.0
	tv.brakes = false
	tv.throttle = 0.7
	await frames(2)
	check(tv.ai.flight_in_air(90.0), "%s: the flight in the air" % what)
	await fly(tv, 2.0)
	var fa = tv.ai.flight_ai
	check(fa.lead_order(tv.runtime.now, "line_abreast"), "%s: line abreast" % what)
	await fly(tv, 30.0)
	check(String(fa.state(2).shape) == "line_abreast", "%s: the shape" % what)
	check(fa.lead_order(tv.runtime.now, "tac_right"), "%s: tac right" % what)
	await fly(tv, 2.0)
	check(bool(fa.state(2).turning), "%s: the turn under way" % what)
	check(bool(fa.state(2).mirror), "%s: the sides swap" % what)
	var said: Array = tv.ai.flight_calls.map(func(c): return String(c.id))
	check("lead_line_abreast" in said and "lead_tac_right" in said, "%s: the lead's calls (%s)" % [what, said])
	var log := FileAccess.get_file_as_string(tv.blackbox_path)
	check(log.contains('"lead_order"') and log.contains('"tac_right"'), "%s: lead_order recorded" % what)
	check(log.contains('"formation"') and log.contains('"slot_m"'), "%s: the player's slot recorded" % what)
	tv.addon.result = {"pass": true}


## The sim's clock in the whole flights: the game's own top time compression (TerrainView._set_time_factor, ×4), each
## frame's sim time in that many flight model steps. (At ×12 by Engine.time_scale alone each flight model step was
## 0.2 s: the Adir's taxi in ran off Nevatim's pavement in a corner; with ×12 steps the autopilot's 0.1 s laws ran
## once a 0.2 s frame, and the Adir's final porpoised into the ground.)
const FULL_SCALE := 4


## Lesson `lesson` (4.1 wingman, 4.2 tactical) flown end to end with the player's jet under the test pilot: the
## lesson ends, the lead's plan all given, and the graded items flown with their values.
func _full_flight(unit: String, lesson: String) -> void:
	var name := "%s_formation_%s" % [unit, lesson]
	var m: Dictionary = settings().load_json("res://data/missions/%s.json" % name)
	var tv := await _start(name)
	tv._set_time_factor(FULL_SCALE)
	var addon: Node = tv.addon
	var fa = tv.ai.flight_ai
	var seat := int(m.start.seat)
	check(fa.pilot(seat, true), "%s: the test pilot flies #%d" % [name, seat])
	var t0: float = tv._sim_time
	var up := false
	var said: Array = []
	var landed := false
	var next := 0.0
	var result := {}
	while result.is_empty() and tv._sim_time - t0 < float(m.training.time_budget_s) + 60.0:
		# (A Pass pauses the flight under its panel; a fail leaves for the debrief: the flight scene goes.)
		var t1: float = tv._sim_time
		while is_instance_valid(addon) and addon.result.is_empty() and tv._sim_time - t1 < 1.0:
			await process_frame
		if not is_instance_valid(tv) or not is_instance_valid(addon):
			break
		result = addon.result.duplicate()
		var st: Dictionary = tv.flight.state()
		if not up and tv.player_world().z > 500.0:
			if tv.flight.switch("nws_high") >= 0:  # an F-15: the flight on UHF 2, the microphone switch aft
				tv._command([306, 1, 0])
			for c in m.training.calls:  # check ride 4's: "<command>:<addressee>"
				addon.flight_command(int(String(c).get_slice(":", 1)), String(c).get_slice(":", 0))
			up = true
		said = tv.ai.flight_facts().get("orders", [])
		landed = bool(tv.ai.flight_facts().get("landed", false))
		if tv._sim_time - t0 >= next:  # the flight's progress every 30 s (a failed run's trace)
			next += 30.0
			var me: Dictionary = fa.state(seat)
			var rpm := [float(st.get("rpm", 0.0)) * 100.0, fa.state(1).stage, said]
			var where := [name, tv._sim_time - t0, seat, me.stage, me.slot_error, st.speed] + rpm
			print("%s %4.0f s: #%d %s, slot %.0f m, %.0f m/s, %.0f %% RPM; lead %s; %s" % where)
	print("%s: %s" % [name, result.get("reasons")])
	check(up, "%s: airborne" % name)
	var plan: Array = m.lead_plan.map(func(p): return String(p.order))
	check(plan.all(func(o): return o in said), "%s: the lead's plan given (%s of %s)" % [name, said, plan])
	check(not result.is_empty(), "%s: the lesson ends" % name)
	var bad: Array = result.get("graded", []).filter(func(g): return g.get("grade") == "unsat")
	check(bool(result.get("pass", false)), "%s: a Pass (%s %s)" % [name, result.get("reasons"), bad])
	var got := {}
	for g in result.get("graded", []):
		got[String(g.id)] = g
	for id in ["formation_position", "rejoin_time"] if "rejoin" in plan else ["formation_position"]:
		var g: Dictionary = got.get(id, {})
		check(g.get("flown") != null, "%s: %s flown (%s, %s)" % [name, id, g.get("flown"), g.get("grade")])
	# (flight_landed is the lesson's end here, not a graded item: IafAi.facts gives it.)
	check(landed, "%s: flight_landed" % name)
	if result.is_empty() and is_instance_valid(addon):
		addon.result = {"pass": true}  # not ended: no sortie logged at the exit
	Engine.time_scale = 1.0
