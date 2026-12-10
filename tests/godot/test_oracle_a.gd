# The 1998 game's damage model and mission runtime rules in Rust (IafDamage, IafMissionRules) against their old
# GDScript (oracle_a.gd OldDamage, OldRuntime) over many inputs: random blasts, hits, level changes, systems picks and
# falls with their CRT draws replayed, and the spawn, flights, entities and debrief rules on every mission of the
# list, with and without a jet picked. Every result must be equal to the last bit, with the same types.
extends "res://../tests/godot/base.gd"

const N := 3000

var o: GDScript
var dm


func run() -> void:
	await require_data()
	# (Loaded here, not preloaded: ai_oracle.gd preloads combat.gd, which needs the autoloads.)
	o = load("res://../tests/godot/oracle_a.gd")
	dm = o.OldDamage
	seed(1998)
	_damage()
	_falls()
	_missions()
	_rules()
	var counts: Dictionary = o.AiOracle.OldModel.counts
	o.report()
	for rule in counts:
		if String(rule).begins_with("dm_") or String(rule).begins_with("mr_"):
			check(
				counts[rule][0] > 0 and counts[rule][1] == 0,
				"%s: %d compared, %d differ" % [rule, counts[rule][0], counts[rule][1]]
			)
	for rule in [
		"dm_blast", "dm_hit", "dm_transition", "dm_pick", "dm_fall_start", "dm_fall_at", "mr_spawned", "mr_slots"
	]:
		check(counts.has(rule), "%s compared" % rule)


func _v(r: float) -> Vector3:
	return Vector3(randf_range(-r, r), randf_range(-r, r), randf_range(-r, r))


## A CRT-like rand() (0..32767).
func _crt() -> Callable:
	var s := [randi()]
	return func():
		s[0] = (s[0] * 214013 + 2531011) & 0xffffffff
		return (s[0] >> 16) & 0x7fff


func _flags() -> Array:
	var f := []
	for i in 25:
		f.append(randf() < 0.2 if randf() < 0.9 else int(randf() < 0.5))
	return f


func _damage() -> void:
	for i in N:
		var pos := _v(200.0)
		var point := pos + _v(randf_range(0.0, 120.0))
		var size: float = [0.0, 2.5, randf_range(0.0, 30.0)][i % 3]
		var power := randf_range(0.0, 500.0)
		var radius: float = [0.0, -1.0, 50.0, randf_range(1.0, 150.0)][i % 4]
		o.check("dm_blast", IafDamage.blast(pos, size, point, power, radius), dm.blast(pos, size, point, power, radius))
		var old := randf() if i % 5 else 0.0
		var dmg := randf_range(0.0, 200.0)
		var strength: float = [0.0, 10.0, randf_range(1.0, 400.0)][i % 3]
		var enemy := i % 2 == 0
		var level := (i % 5) - 1
		for skill in [false, true]:
			dm.no_skill_scale = skill
			o.check(
				"dm_add",
				IafDamage.add_damage(old, dmg, strength, enemy, level, skill),
				dm.add_damage(old, dmg, strength, enemy, level)
			)
			o.check(
				"dm_hit",
				IafDamage.hit(old, dmg * 0.01, strength, enemy, level, skill),
				o.OldRuntime.hit(old, dmg * 0.01, strength, enemy, level)
			)
		dm.no_skill_scale = false
		var d: float = [-0.1, 0.0, 0.25, 0.5, 0.79, 0.8, 0.99, 1.0, 1.2, randf()][i % 10]
		o.check("dm_level", IafDamage.level_for(d), dm.level_for(d))
		var state: int = [1, 3, 4][i % 3]
		var req: int = [-1, 3, 4, 5][(i / 3) % 4]
		var lv: int = [-1, 0, 1, 3, 4, 5, 6][(i / 12) % 7]
		o.check(
			"dm_transition",
			Array(IafDamage.transition(state, req, d, lv)),
			o.OldRuntime.transition(state, req, d, lv),
			[state, req, d, lv]
		)
		var klass: int = [0x1c, 3, 5, 0x12][i % 4]
		o.check(
			"dm_alive",
			IafDamage.alive_reaction(klass, d, i % 7 == 0, state),
			o.OldRuntime.alive_reaction(klass, d, i % 7 == 0, state)
		)
		var now := randf_range(0.0, 60.0)
		var t0: float = [1.0e7, now - 5.0, now - 10.0, now - 10.5, now + 1.0][i % 5]
		var k: int = i % 0x20
		var bits := [i % 2 == 0, (i / 2) % 2 == 0, (i / 4) % 2 == 0]
		o.check(
			"dm_gate",
			IafDamage.friendly_call_due(bits[0], bits[1], bits[2], k, now, t0),
			o.OldRuntime.friendly_call_due(bits[0], bits[1], bits[2], k, now, t0)
		)
		o.check("dm_voice", IafDamage.friendly_voice(bits[0], bits[1]), dm.friendly_voice(bits[0], bits[1]))
		var flags := _flags()
		var tw := [randf() < 0.5, randf() < 0.5, randf() < 0.5, randf() < 0.5]
		o.check(
			"dm_allowed",
			IafDamage.system_allowed(i % 26, flags, tw[0], tw[1], tw[2], tw[3]),
			dm.system_allowed(i % 26, flags, tw[0], tw[1], tw[2], tw[3])
		)
		var drawn := []
		var crt := _crt()
		var rec := func():
			drawn.append(crt.call())
			return drawn[-1]
		var r := IafDamage.pick_system(d, flags, tw[0], tw[1], tw[2], tw[3], rec)
		o.check("dm_pick", r, dm.pick_system(d, flags, tw[0], tw[1], tw[2], tw[3], o.replay(drawn)), [d, flags, drawn])
		o.check("dm_kind", IafDamage.mover_kind(i % 40), dm.mover_kind(i % 40))
		o.check(
			"dm_collider", IafDamage.collider(i % 40, [450, 0, -1][i % 3]), dm.collider(i % 40, [450, 0, -1][i % 3])
		)
		var obj := {}
		if i % 4:
			obj["0x56e"] = [0, 0.0, 25.0, randf_range(-5.0, 100.0)][i % 4]
		if i % 3:
			obj["0x564"] = [0.0, -2.0, randf_range(0.0, 60.0)][i % 3]
		if i % 5 == 0:
			obj["0x5aa"] = [0x12, 3.0, 0x1c][i % 3]
		o.check("dm_strength", IafDamage.strength_of(obj), dm.strength_of(obj), obj)
		o.check("dm_size", IafDamage.size_of(obj), dm.size_of(obj), obj)


func _falls() -> void:
	for i in N:
		var klass: int = [0x1c, 3, 1, 2, 5, 0xf, 7, 0x16, 0xd][i % 9]
		var pos := Vector3(randf_range(0, 9e5), randf_range(0, 9e5), [0.0, -12.0, randf_range(-20.0, 5000.0)][i % 3])
		var angles := Vector3(
			[-90.0, -85.0, -86.0, 89.9, 90.0, randf_range(-100.0, 100.0)][i % 6],
			randf_range(-180, 180),
			randf_range(0, 360)
		)
		var vel := _v(300.0)
		var ground: float = [0.0, 0.05, randf_range(0.0, 3000.0)][i % 3]
		var drawn := []
		var crt := _crt()
		var rec := func():
			drawn.append(crt.call())
			return drawn[-1]
		var m: Dictionary = IafDamage.fall_start(klass, pos, angles, vel, ground, rec)
		var old: Dictionary = dm.fall_start(klass, pos, angles, vel, ground, o.replay(drawn))
		o.check("dm_fall_start", m, old, [klass, pos, angles, vel, ground])
		for keep in [false, true]:
			dm.fall_keep_heading = keep
			for tau in [0.0, 0.5, randf_range(0.0, 3.0), float(old.T), randf_range(0.0, 60.0)]:
				o.check("dm_fall_at", IafDamage.fall_at(old, tau, keep), dm.fall_at(old, tau), [old, tau])
	dm.fall_keep_heading = false


func _missions() -> void:
	var MR: GDScript = load("res://shared/mission/mission_runtime.gd")
	var list: Dictionary = settings().load_json(
		settings().converted(settings().missions_folder().path_join("missionlist.json"))
	)
	var n := 0
	for id in list:
		var files: Array = MR.mission_files(int(id))
		if files.is_empty() or files[0].data.is_empty():
			continue
		n += 1
		var bdb: Dictionary = MR.load_bdb(files[0].data)
		o.AiOracle.OldModel.count(
			"mr_bdb_objects", o.same(IafMissionRules.bdb_objects(bdb), o.OldRuntime.bdb_objects(bdb))
		)
		var objects: Dictionary = o.OldRuntime.bdb_objects(bdb)
		o.check("mr_mission_bonus", MR.mission_bonus(int(id)), o.OldRuntime.mission_bonus(int(id)), id)
		for f in files:
			var m: Dictionary = f.data
			for picked in [false, true]:
				o.check_same("mr_spawned", IafMissionRules.spawned(m, picked), o.OldRuntime.spawned(m, picked), id)
				o.check("mr_slots", IafMissionRules.flight_slots(m, picked), o.OldRuntime.flight_slots(m, picked), id)
				for wanted in range(-1, 6):
					o.check_same(
						"mr_player_flight",
						IafMissionRules.player_flight(m, wanted, picked),
						o.OldRuntime.player_flight(m, wanted, picked),
						[id, wanted]
					)
			for e in m.get("entities", {}).get("items", []):
				if not (e is Dictionary) or not e.has("0x1e") or not e.has("0x2e4"):
					continue
				var key := "%s:%d" % [id, int(e["0x1e"])]
				var a := IafMissionRules.entity(e, key, 0, false)
				o.check_entity(a, o.OldRuntime.entity(e, key, 0, false), key)
				var b := a.duplicate()
				var obj: Dictionary = objects.get(a.type, {})
				IafMissionRules.init_damage(a, obj)
				o.OldRuntime._init_damage(b, obj)
				o.check("mr_init_damage", a, b, key)
				var s := {
					"scenery": "3_4:%d" % n, "scenery_height": randf_range(0, 60), "scenery_area": randf_range(0, 900)
				}
				var a2 := a.duplicate()
				var b2 := a.duplicate()
				IafMissionRules.scenery_target(a2, s)
				o.OldRuntime._scenery_target(b2, s)
				o.check("mr_scenery", a2, b2, key)
			# The wind (the bases turned by a west and an east wind) and World scale Real's moves, on copies.
			var w1: Dictionary = m.duplicate(true)
			var w2: Dictionary = m.duplicate(true)
			for from in [270.0, 90.0]:
				IafBases.set_wind(20.0, from, settings().airbases_file(), settings().own_dir())
				IafMissionRules.into_wind(w1)
				o.OldRuntime.into_wind(w2)
				o.check("mr_into_wind", w1, w2, id)
			IafBases.set_wind(0.0, 0.0, settings().airbases_file(), settings().own_dir())
			settings().world_scale = "real"
			if settings().sync_bases():
				IafMissionRules.move_with_bases(w1)
				o.OldRuntime.move_with_bases(w2)
				o.check("mr_move", w1, w2, id)
			settings().world_scale = "original"
			settings().sync_bases()
	check(n > 50, "%d missions swept" % n)


## The counters, the debrief's tallies and the Mission Creator's headline on made-up records.
func _rules() -> void:
	for i in N:
		var counters := {}
		for k in range(1, 1 + i % 5):
			counters[k] = randi_range(-3, 3)
		var conds := []
		for j in i % 3:
			conds.append(
				{"0x3de": [-1, 1, 2, 3, 7][randi() % 5], "0x3d4": randi_range(-1, 7), "0x3ca": randi_range(-3, 3)}
			)
		if i % 4 == 0 and not conds.is_empty():
			conds[0]["0x3de"] = float(conds[0]["0x3de"])
		o.check(
			"mr_condition", IafMissionRules.condition(counters, conds), o.OldRuntime.condition(counters, conds), conds
		)
		var c := {"0x3de": [-1, 1, 2, 9][i % 4], "0x3d4": randi_range(4, 12), "0x3ca": float(randi_range(-3, 3))}
		var c1 := counters.duplicate()
		var c2 := counters.duplicate()
		IafMissionRules.counter_action(c1, c)
		o.OldRuntime.counter_action(c2, c)
		o.check("mr_counter", c1, c2, c)
		var ents := {}
		for j in i % 6:
			ents["0:%d" % j] = {
				"state": [1, 3, 4, 5][randi() % 4],
				"side": randi_range(0, 3),
				"type_code": randi_range(0, 300),
				"klass": randi_range(0, 0x1c),
				"alive_scenario": randf() < 0.6,
				"file": randi_range(0, 2),
				"slots": [{}, {}, {"0x33e": randi_range(-1, 3)}] if randf() < 0.7 else [{}]
			}
		var p: Dictionary = {} if i % 3 == 0 else {"side": randi_range(0, 3)}
		o.check("mr_tally", IafMissionRules.tally(ents, p), o.OldRuntime.tally(ents, p))
		o.check("mr_open_debriefs", IafMissionRules.open_debriefs(ents), o.OldRuntime.open_debriefs(ents))
		var bonus := randi_range(-1001, 5001)
		o.check(
			"mr_bonus", IafMissionRules.debrief_bonus(bonus, i % 2 == 0), o.OldRuntime.debrief_bonus(bonus, i % 2 == 0)
		)
		var ibx := {}
		if i % 3:
			ibx["DEBRIEF" if i % 2 else "Debrief"] = {"draw": "D", "CONGRATULATIONS": "C", "red_team_won": "R"}
		if i % 5 == 0:
			ibx["debrief"] = {"Too_Bad": "T", "Blue_Team_Won": "B"}
		var score := [randi_range(-2, 2), randi_range(-2, 2)]
		var red := randi_range(-1, 1)
		o.check(
			"mr_mc_headline",
			IafMissionRules.mc_headline(ibx, score[0], score[1], i % 2 == 0, i % 4 < 2, red),
			o.OldRuntime.mc_headline(ibx, score, i % 2 == 0, i % 4 < 2, red),
			[ibx, score, red]
		)
