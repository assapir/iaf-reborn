## AI aircraft (docs/ai.md): every brain-controlled mission aircraft with a flight model type flies the
## original flight model (one IafFlight each, crates/iaf-flight) under its autopilot (control loops, Rust
## `autopilot.rs`), steered by its bdb brain (shared/ai/brain.gd). Drawn with shared/aircraft/aircraft_model.gd at
## the Present scale. `contacts()` lists them for radar / RWR.
extends Node

const Brain := preload("res://shared/ai/brain.gd")
const Combat := preload("res://shared/ai/combat.gd")
const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const Terrain := preload("res://shared/terrain/terrain.gd")
const MissionRuntime := preload("res://shared/mission/mission_runtime.gd")
const DamageModel := preload("res://shared/mission/damage_model.gd")
const PlayerAircraft := preload("res://shared/aircraft/player_aircraft.gd")
const FlightSounds := preload("res://shared/audio/flight_sounds.gd")
const AirDefence := preload("res://shared/ai/air_defence.gd")
const CLASS_AIRCRAFT := 0x1c
const CLASS_TRANSPORT := 3
## Ours: a fighter's gun burst in the dogfight, combat.gd ticks of 0.2 s (1 s; inferred).
const GUN_BURST := 5
## Ours: the launch call by the missile's guidance (brevity: Fox 1 semi-active radar, Fox 2 infrared, Fox 3 active
## radar; modern-iaf/docs/research/radio-terms.md), by combat.gd's weapon type.
const FOX := {570: "fox_2", 580: "fox_2", 600: "fox_3", 610: "fox_1"}
## FUN_004a9100: the FM start velocity (200, 200, 0) → 282.84 m/s along the heading.
const START_SPEED := 282.842712

var host: Node  # terrain_view.gd
var runtime: Node  # mission_runtime.gd
var _lost := {}  # the flight's numbers lost, recorded once (_step_flight_ai)
var pilots: Array = []  # Pilot
var combat: Node  # combat.gd: the armed units' weapon handlers, sensors and fire
var _brains := {}  # bdb brain id -> rules
var _actions := {}  # bdb action id -> item
var _formations: Array = []  # [{id, kind, members: [entity], targets: [entity], route: [[x, y, alt, T, action]]}]
## Modern IAF (Settings.new_ai): the player's flight under IafAi (crates/iaf-ai, modern-iaf/docs/ai-plan.md §6), its
## members [[number, entity]], and the calls its jets made so far [{from, id, t (mission s)}] (the radio says them).
var flight_ai: RefCounted
var _ai_members: Array = []
var flight_calls: Array = []
## The hostile jets fed to every IafAi as bandits (_bandits, docs/ai.md §8.11; their ids by key, from 1 and never
## reused, kept by the runtime's store: IafEntities.bandit_id); the bandits a wingman's splash was asked for
## (_splash); the player's last missile seen (an element lead's shot clears its sorted wingman, IafAi.fired).
var _splashed := {}
var _player_shot: Object = null
## The ground target the flight attacks (the radio menu's "engage my target" on a ground target, attack; an entity or a
## point, `_point`), {} none.
var attack_ent := {}
## Our wingmen's radar locks on their foe {number: target key} (_radar_lock).
var _wing_locks := {}
## Modern IAF's enemy fighter flights (enemy_flight, docs/ai.md §18): {ai (IafAi), members [[number, entity]], net (its
## ground control: an air_defence.gd network, {} none), station (world), locks {number: target key}, strike (the
## ground target of its lead's attack order, enemy_strike; {} none)}.
var enemy_flights: Array = []
## The CPU time the AI jets took (this node's _process: flight model, autopilot, AI, model and sound), µs, over
## `cost_frames` frames (modern-iaf/docs/ai-plan.md X5); a test resets both.
var cost_us := 0
var cost_frames := 0
## IAF_AI_CHECK=1 (tests): the old GDScript rules (tests/godot/ai_oracle.gd) run beside the Rust ones and every
## difference prints AICHECK MISMATCH.
var oracle = load("res://../tests/godot/ai_oracle.gd").new() if OS.get_environment("IAF_AI_CHECK") == "1" else null
## The bdb's Objects and Present rows by id (setup), for `spawn`; the jets `spawn` made so far.
var _objects := {}
var _present := {}
var _spawned := 0


class Pilot:
	var ent: Dictionary
	var flight  # IafFlight
	var node: Node3D
	var brain  # brain.gd
	var formation: Dictionary = {}
	## The one-shot report latches: the LandedReport and the AirborneReport were posted (the Rust flight's `airborne` is
	## recomputed each frame).
	var landed_reported := false
	var airborne_reported := false
	var plane := ""  # the converted plane folder (its flight model start)
	var airborne_start := true  # the jet's start was airborne (its controller's autopilot starts on, @4483d7)
	var by_ai := false  # flown by IafAi (flight_ai), not by its brain
	var drone = null  # Modern IAF: a target drone's decisions (IafTargetDrone, docs/ai.md §21), not its brain's
	var ground = null  # Modern IAF: the last ground height fed (m), held where the terrain is not loaded (_feed_ground)
	## Systems damage flags 0..24 (controller +0x3d8 + 0xc + 4n, docs/damage.md §5), the cut-out pick (+0x70)
	## and the twin-engine test (controller +8 → +0x24: the player's table PlayerAircraft.TWIN, or the aircraft
	## definition's `engines`: `_twin`).
	var systems: Array = []
	var cut_out := false
	var twin := false
	var _state := {}
	var _host

	## setMode (5c8a70, the autopilot's IafFlight.ap_set_mode_arg): the same mode and argument keep the running
	## manoeuvre; a new target or leader starts it again. `arg`: its target, leader or own unit.
	func set_mode(m: int, arg = null) -> void:
		# The unit's key: its mission file and its id in it (ids repeat across files); -2 a record without an id.
		var key := -1
		if arg is Dictionary:
			key = (int(arg.get("file", 0)) << 32) | int(arg.id) if arg.has("id") else -2
		if flight.ap_set_mode_arg(m, key) and (m == 1 or m == 3):
			_host.follow(self, arg)

	## The autopilot's mode (the last set_mode's).
	var mode: int:
		get:
			return flight.ap_mode() if flight != null else 0

	func state() -> Dictionary:
		return _state

	func route() -> Array:
		return formation.get("route", [])

	func waypoint_index() -> int:
		return flight.ap_waypoint_index()

	func set_waypoint_index(i: int) -> void:
		flight.ap_set_waypoint_index(i)

	## Condition 30: the action of the current waypoint (0 without a formation).
	func waypoint_action() -> int:
		var r := route()
		var i := waypoint_index()
		return int(r[i][4]) if i >= 0 and i < r.size() else 0

	## Condition 35 (FUN_00453540): endurance over the time to the last waypoint at 220 m/s, ×10; latched at
	## 1.0 once ≤ 1.1. UNCERTAIN: the flow is the current fuel flow.
	var _bingo := false

	func fuel_ratio() -> float:
		var r := route()
		if r.is_empty():
			return 100.0
		if _bingo:
			return 1.0
		var last: Array = r[r.size() - 1]
		var d: float = Vector3(last[0], last[1], last[2]).distance_to(_state.position_world) / 220.0
		var ff: float = flight.fuel_flow()
		var endurance: float = _state.fuel_lbs / (ff * 2.2046299) if ff > 0.0 else 1.0e9
		var ratio := endurance / d if d > 0.0 else 0.0
		if ratio <= 1.1:
			_bingo = true
		return ratio * 10.0


## Freed with the flight: a pilot holds its brain and its entity, both of which hold it back (reference counts that
## would outlive the flight, reported as leaked at exit); dropping them breaks the cycles.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if oracle != null:
			oracle.report()
		for p in pilots:
			p.brain = null
			p.ent.erase("pilot")
			p.ent = {}
		pilots.clear()


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): every AI jet's flight model and autopilot
## (the player's is the host's) and its last state's scene place, the player's flight's and the enemy flights' kept
## points.
func move_origin(s: Vector3) -> void:
	var d := Vector2(s.x, -s.z)
	for p in pilots:
		if p.flight != null:
			p.flight.rebase_origin(d)
		if p._state.has("position"):
			p._state.position -= s
	if flight_ai != null:
		flight_ai.rebase_origin(d)
	for f in enemy_flights:
		f.ai.rebase_origin(d)


func setup(h: Node, rt: Node, bdb: Dictionary, files: Array) -> void:
	host = h
	runtime = rt
	runtime.store.set_variants(Settings.f16_variant, Settings.f15_variant)  # the bandits' cross-sections (_bandits)
	for b in bdb.get("brains", {}).get("items", []):
		_brains[int(b["0x1e"])] = Brain.rules_of(b)
	for a in bdb.get("actions", {}).get("items", []):
		_actions[int(a["0x1e"])] = a
	var objects: Dictionary = MissionRuntime.bdb_objects(bdb)
	var present := {}
	for p in bdb.get("present", {}).get("items", []):
		present[int(p["0x1e"])] = p
	_objects = objects
	_present = present
	_load_formations(files)
	var planes: Dictionary = AircraftModel.index()
	var install := Settings.own_dir()
	for ent in runtime.entities.values():
		# Activation (FUN_004a9100) gives every BRAIN-controlled unit the FM mover, by control mode, not class: the
		# transports (class 3: C-130, IL-76) fly as the jets do.
		if ent.player or ent.control != 1 or not ent.klass in [CLASS_AIRCRAFT, CLASS_TRANSPORT]:
			continue
		var obj: Dictionary = objects.get(ent.type, {})
		var pr: Dictionary = present.get(int(obj.get("0x53c", -1)), {})
		var plane := _plane_of(planes, String(pr.get("0x64a", "")))
		# A Modern IAF flyable unit (an Objects row with "airframe") has no Present model of its own: it is drawn from
		# its aircraft definition, so its AI jet (a four-ship's wingman) takes the plane of its type, as the player's.
		if plane == "" and obj.has("airframe"):
			plane = PlayerAircraft.plane_for(int(ent.type_code), String(obj.airframe))
		if plane == "":
			continue
		_launch(ent, _formation_of(ent), plane, install, pr)
	if Settings.new_ai() and ClassDB.class_exists("IafAi"):
		_setup_flight_ai()
		_setup_drones()
	if not pilots.is_empty() or Settings.has_setting("ai_level"):  # a game with AI (not IAF 2026's training)
		print("AI aircraft: %d flying" % pilots.size())
	combat = Combat.new()
	add_child(combat)
	combat.setup(host, self, bdb)


## A dev / test hook (no mission places one yet; modern-iaf/docs/ai-plan.md K2): an AI jet of the bdb unit `unit`
## (its Objects id, e.g. "mig29a") at world `at`, heading `heading` (deg), flying `route` ([[x, y, z, action] world
## points]) under its autopilot, as a mission's brain-less aircraft does: its plane, flight model and model from its
## unit's record and aircraft definition, on the ground at a base when `at` is there (the start rule). `side` −1: the
## player's enemy. `arm` {pylon index (0..8): [weapon record name, count]} replaces those pylons of its record's load
## (a strike load, docs/ai.md §8.10). `speed` (m/s) its speed in the air. Its entity, {} for a unit that does not fly.
func spawn(
	unit: String, at: Vector3, heading: float, route: Array, side := -1, arm := {}, speed := START_SPEED
) -> Dictionary:
	var obj: Dictionary = {}
	for o in _objects.values():
		if String(o.get("0x514", "")) == unit:
			obj = o
	var pr: Dictionary = _present.get(int(obj.get("0x53c", -1)), {})
	var plane := _plane_of(AircraftModel.index(), String(pr.get("0x64a", "")))
	if plane == "" and obj.has("airframe"):
		plane = PlayerAircraft.plane_for(int(obj.get("0x5b4", -1)), String(obj.airframe))  # a flyable unit, as setup's
	if plane == "":
		return {}
	_spawned += 1
	if side < 0:
		side = 1 if int(runtime.player_entity().get("side", 2)) == 2 else 2
	var e := {"0x1e": -1000 - _spawned, "0x2bc": "%s %d" % [unit, _spawned], "0x2c6": int(obj["0x1e"])}
	e.merge({"0x2e4": at.x, "0x2ee": at.y, "0x2f8": at.z, "0x2d0": side, "0x302": heading})
	var ent := MissionRuntime.entity(e, "jet:%d" % _spawned, -1, false)
	ent["start_speed"] = speed
	MissionRuntime._init_damage(ent, obj)
	var pts := []
	for q in route:
		pts.append([float(q[0]), float(q[1]), float(q[2]), 0.0, int(q[3])])
	var formation := {"id": ent.id, "kind": 0, "slot": 0, "members": [ent], "targets": [], "route": pts}
	runtime.entities[ent.key] = ent
	if not _launch(ent, formation, plane, Settings.own_dir(), pr):
		runtime.entities.erase(ent.key)
		return {}
	if combat != null:
		combat.adopt(ent, _arm(ent, obj, arm))  # its stores and weapons from its record, as a mission's jet
	return ent


## The load of a spawned jet `ent` (its record `obj`) with the pylons of `arm` replaced (spawn); [] for none.
func _arm(ent: Dictionary, obj: Dictionary, arm: Dictionary) -> Array:
	if arm.is_empty():
		return []
	var load: Array = Combat.Stores.loadout(ent, obj)
	for i in arm:
		for w in combat._db.weapons.values():
			if String(w.name) == String(arm[i][0]):
				load[int(i)] = [int(w.id), int(arm[i][1])]
	return load


## Ours (a dev / test hook, docs/ai.md §18; no mission places one yet): the AI jets `ents` (from `spawn`: in the air,
## or parked at a base, `enemy_base`) fly as an enemy pair under IafAi on station at `station` (world: a CAP orbit's
## centre at its height, or where they were spawned), vectored by the network `net` (an air_defence.gd network: its
## IafGci; {} none: its own radar only), at the pilot's enemy skill (`skill` 0..2 in its place: the aggressor's High,
## aggressor.gd). The flight, null when fewer than one jet could join.
func enemy_flight(ents: Array, station: Vector3, net := {}, skill := -1) -> RefCounted:
	var ai = ClassDB.instantiate("IafAi")
	var members := []
	for k in ents.size():
		var p = ents[k].get("pilot")
		if p != null and ai.add_member(p.flight, k + 1, true):
			p.by_ai = true
			ai.set_radar(k + 1, has_radar(int(ents[k].type_code)))
			members.append([k + 1, ents[k]])
	if members.is_empty():
		return null
	ai.enemy(Settings.enemy_skill() if skill < 0 else skill, host.world_to_scene(station))
	enemy_flights.append(
		{"ai": ai, "members": members, "net": net, "station": station, "locks": {}, "strike": {}, "skill": skill}
	)
	return ai


## A pair on CAP (Scramble's, docs/ai.md §23; a campaign day's patrol, range.gd): jets of the bdb unit `unit` put in the
## air at `at` (world points) heading `heading` (deg), flown as an enemy pair on station `station` (world) with the
## network `net` ({} none). [the jets spawned, the pair's IafAi or null].
func cap_pair(unit: String, at: Array, heading: float, station: Vector3, net := {}) -> Array:
	var jets: Array = at.map(func(p): return spawn(unit, p, heading, []))
	jets = jets.filter(func(e): return not e.is_empty())
	return [jets, enemy_flight(jets, station, net) if not jets.is_empty() else null]


## Ours (a dev / test hook, docs/ai.md §26: aggressor.gd's next set-up): the enemy flight's jet `ent` (enemy_flight's)
## put in the air again at `at` (world) heading `heading` (deg) at `speed` (m/s true), engine on; its flight's IafAi
## made again round its new flight model (the same station, network, skill and `vector`). The new IafAi, null when the
## jet could not start.
func restart_in_air(ent: Dictionary, at: Vector3, heading: float, speed: float) -> RefCounted:
	var p = ent.get("pilot")
	if p == null:
		return null
	ent.world = at
	ent.heading = heading
	runtime.moved(ent)
	ent["start_speed"] = speed
	if not _start(p, Settings.own_dir(), p.plane):
		return null
	p.airborne_reported = true
	p.landed_reported = false
	for f in enemy_flights.duplicate():
		if f.members.any(func(m): return is_same(m[1], ent)):
			enemy_flights.erase(f)
			var ai = enemy_flight(f.members.map(func(m): return m[1]), f.station, f.net, int(f.get("skill", -1)))
			if ai != null and f.has("vector"):
				enemy_flights[-1].vector = f.vector
			return ai
	return null


## Ours (a dev / test hook, docs/ai.md §8.10; no mission orders one): the enemy flight `ai` (enemy_flight's) attacks the
## ground target `t` on its lead's own order: an entity (a ground unit, a parked jet), or a world point (a base's
## runway or shelters) as a Vector3. Each jet with an air-to-ground weapon flies its run in turn (its lead first),
## releases through combat.gd's AI ripple, then goes back to its station (a based pair home). False: no such flight,
## or no jet could take it.
func enemy_strike(ai, t) -> bool:
	var tt: Dictionary = _point(t) if t is Vector3 else t
	for f in enemy_flights:
		if f.ai == ai and not tt.is_empty():
			for m in f.members:
				_ground_weapon(ai, m[0], m[1])
			var ok: bool = ai.strike(
				runtime.now, host.world_to_scene(world_of(tt)), Terrain.dir_to_scene(combat._velocity_of(tt))
			)
			if ok:
				f.strike = tt
			return ok
	return false


## A ground point as a target for the attack (combat.gd's AI ripple, the jets' runs): at world `p` on the ground.
func _point(p: Vector3) -> Dictionary:
	var g = host.mission_ground(p)
	var w := Vector3(p.x, p.y, float(g) if g != null else p.z)
	return {"key": "", "world": w, "vel": Vector3.ZERO, "heading": 0.0, "state": 0, "player": false, "klass": 0}


## Ours (a dev / test hook, docs/ai.md §18.3; no mission places one): up to `count` jets of the bdb unit `unit` parked
## in the shelters of `base` (its iaf.ibx section; the sim has no enemy base yet, so any base stands in), flown as an
## enemy pair by `enemy_flight` on station at `station` (world): they scramble on the network `net`'s vector, take off,
## intercept and land there after. Their route is the Rust ground run's: the take-off point 15 km along the runway,
## the landing waypoint 15 km out on the approach (action 7), both 1,500 m up. `first`: the first shelter taken (a
## second pair in the next ones). The flight, null when none could park.
func enemy_base(
	unit: String, base: String, count: int, station: Vector3, net := {}, side := -1, first := 0
) -> RefCounted:
	var b: Dictionary = Settings.load_ibx(Settings.own_dir().path_join("iaf.ibx")).get(base, {})
	var f := func(k: String) -> float: return float(b.get(k, "0"))
	var l := Vector3(f.call("LineupLocX"), f.call("LineupLocY"), f.call("LineupLocZ"))
	var h := deg_to_rad(f.call("RunwayNumber"))
	var route := []
	for q in [[15000.0, 2], [-15000.0, 7]]:
		var p: Vector3 = l + Vector3(sin(h), cos(h), 0) * q[0] + Vector3(0, 0, 1500)
		route.append([p.x, p.y, p.z, q[1]])
	var ents := []
	for i in range(first, mini(first + count, int(f.call("HangarsNum")))):
		var at := Vector3(f.call("HangarPtX%d" % i), f.call("HangarPtY%d" % i), l.z)
		var e := spawn(unit, at, f.call("HangarPtHdg%d" % i), route, side)
		if not e.is_empty():
			ents.append(e)
	return enemy_flight(ents, station, net) if not ents.is_empty() else null


## The conformal tanks of the player's load (Settings.arm_cft) are on the jet of pilot `p` too: it flies in the flight
## the load arms (combat.gd _armed).
static func wears_cft(p: Pilot) -> bool:
	var f: Dictionary = p.formation
	return Settings.arm_cft and Settings.arm_loadouts.has(int(f.get("slot", 0))) and f.get("members", []).has(p.ent)


## An AI jet's pilot for `ent` in `formation` on `plane`: its flight model started and its model attached (`pr`: its
## Present row); false when the flight model refuses it.
func _launch(ent: Dictionary, formation: Dictionary, plane: String, install: String, pr: Dictionary) -> bool:
	var p := Pilot.new()
	p._host = self
	p.ent = ent
	p.formation = formation
	p.plane = plane
	p.systems.resize(25)
	p.systems.fill(false)
	p.twin = _twin(int(ent.type_code))
	if not _start(p, install, plane):
		return false
	_attach(p, Settings.model_scale(float(pr.get("0x65e", 10.0))), bool(p._state.on_ground_start))
	return true


## A jet with a radar: every AI jet but one whose aircraft definition's radar has no reach (the Yak-130's: docs/ai.md
## §18.1).
static func has_radar(type_code: int) -> bool:
	var r = Settings.airframe(type_code).get("radar")
	return not r is Dictionary or r.get("km") == null or float(r.km) > 0.0


## A twin-engine jet for the damage model: its aircraft definition's `engines`, else the 1998 type-code table.
static func _twin(type_code: int) -> bool:
	var n = Settings.airframe(type_code).get("engines")
	return int(n) == 2 if n != null else type_code in PlayerAircraft.TWIN


## A pilot's jet in the world: its model at the Present scale `scale` (with its engine sound), its entity's links
## and its brain; then it flies.
func _attach(p: Pilot, scale: float, on_ground: bool) -> void:
	var ent := p.ent
	# Its tail number: the next of the flight's, kept on the entity (a jet the player leaves keeps the player's).
	var model := AircraftModel.create(p.plane, ent.type_code, on_ground, int(ent.get("tail", AircraftModel.NEXT)))
	if model != null:
		ent["tail"] = model.tail
		model.scale = Vector3.ONE * scale
		host.add_child(model)
		model.show_conformal_tanks(wears_cft(p))
		# As the player's jet: the model's `height` helper (how far the wheels reach below the
		# origin) at the Present scale.
		var hp := model.find_child("height", true, false) as Node3D
		p.flight.set_gear_clearance(-hp.position.y * model.scale.y if hp != null else 0.0)
		p.flight.set_true_gear_clearance(-hp.position.y if hp != null else 0.0)
		model.add_child(FlightSounds.create_engine(host, p.flight, ent))  # docs/sound.md §3
	p.node = model
	ent.node = model
	ent["pilot"] = p
	ent["airborne_class"] = true
	ent["coll_radius"] = 0.25 * _extent_sum(model)
	ent["max_extent"] = 10.0
	var rules: Array = _brains.get(int(ent.get("brain", -1)), [])
	p.brain = Brain.new()
	p.brain.setup(self, ent, p, rules, true)
	p.brain.reset(runtime.now)
	pilots.append(p)
	_place(p)


## FUN_004a8e70(1) on the player's old jet (the FlyTSD's Fly, docs/views.md §1): brain controlled, it flies on from
## its state with the player's flight model `flight`, its systems damage and the stores it had left (`load`,
## [[weapon id, count] × 12]); `airborne_start`: its start was airborne.
func adopt(
	ent: Dictionary, flight, plane: String, scale: float, systems: Array, load: Array, airborne_start: bool
) -> void:
	var p := Pilot.new()
	p._host = self
	p.ent = ent
	p.formation = _formation_of(ent)
	p.plane = plane
	p.systems = systems
	p.twin = _twin(int(ent.type_code))
	p.flight = flight
	p.airborne_start = airborne_start
	flight.set_ai(host.enemy_of_player(ent), int(host.mission_pref("ai_level")))
	var pts := PackedFloat64Array()
	for q in p.route():
		pts.append_array(q)
	flight.ap_set_route(pts)
	p._state = flight.state()
	p._state["position_world"] = host.scene_to_world(p._state.position)
	ent.world = p._state.position_world
	ent.heading = float(p._state.heading)
	_pushed(ent, p)
	_attach(p, scale, bool(p._state.on_ground))
	combat.adopt(ent, load)


## FUN_004a8e70(3) on a jet the player takes over: it leaves the AI (pilot, brain, model, engine sound and weapon
## handler). Returns the stores it had left, [[weapon id, count] × 12].
func release(ent: Dictionary) -> Array:
	var p: Pilot = ent.pilot
	pilots.erase(p)
	var load: Array = combat.hand_over(ent)
	if p.node != null:
		p.node.queue_free()
	p.brain = null
	p.ent = {}
	ent.erase("pilot")
	ent.node = null
	host.runtime.unit_serial += 1  # its unit leaves the weapons' list (player_weapons.gd _units)
	return load


## The converted plane folder of a Present model path (…\MIG29\MIG29_H.XFR → "mig29").
static func _plane_of(planes: Dictionary, path: String) -> String:
	var file := path.get_file().get_basename().to_lower()
	for k in planes:
		if String(planes[k].get("model", "")).get_file().get_basename().to_lower() == file:
			return k
	return ""


static func _extent_sum(model: Node3D) -> float:
	if model == null:
		return 0.0
	var box := Gltf.model_aabb(model, Gltf.MESH_SPACE)
	return (box.size.x + box.size.y + box.size.z) * model.scale.x


func _load_formations(files: Array) -> void:
	if files.is_empty():
		return
	var slots := MissionRuntime.flight_slots(files[0])
	for f in files[0].get("formations", {}).get("items", []):
		var members := []
		var targets := []
		for m in f.get("members", []):
			members.append(runtime.entities.get("0:%d" % int(m.get("0x41a", -1)), {}))
			# target_key: a Mission Creator target in another file (mission_creator.rs).
			targets.append(runtime.entities.get(m.get("target_key", "0:%d" % int(m.get("0x424", -1))), {}))
		var route := []
		for q in f.get("points", []):
			route.append([float(q[1]), float(q[2]), float(q[3]), float(q[4]), int(q[5])])
		_formations.append(
			{
				"id": int(f["0x1e"]),
				"kind": int(f.get("0x3f2", 0)),
				"slot": int(slots.get(int(f["0x1e"]), 0)),
				"members": members,
				"targets": targets,
				"route": route
			}
		)


func _formation_of(ent: Dictionary) -> Dictionary:
	for f in _formations:
		for m in f.members:
			if m == ent:
				return f
	return {}


## The player's flight under IafAi: [number, entity] each (Kidon 1-1 the first), the player's jet included; empty
## without an AI member.
func flight_members() -> Array:
	return _ai_members


## A jet of the player's formation other than the player's (the combat logbook's wingmen lost).
func wingman(ent: Dictionary) -> bool:
	var me: Dictionary = runtime.player_entity()
	return ent != me and _formation_of(me).get("members", []).has(ent)


## Modern IAF: the player's formation flies under IafAi, the player its number by the formation's slot (Kidon 1-1 the
## first), its AI jets the rest; none without an AI member.
func _setup_flight_ai() -> void:
	var me: Dictionary = runtime.player_entity()
	var f := _formation_of(me)
	if f.is_empty() or host.get("flight") == null:
		return
	var ai = ClassDB.instantiate("IafAi")
	for k in f.members.size():
		var ent: Dictionary = f.members[k]
		var p = ent.get("pilot")
		if ent == me:
			ai.add_member(host.flight, k + 1, false)
		elif p != null:
			p.by_ai = true
			ai.add_member(p.flight, k + 1, true)
		else:
			continue
		_ai_members.append([k + 1, ent])
	if _ai_members.size() > 1:
		flight_ai = ai


## Modern IAF: every AI jet outside the player's flight whose brain is a target drone's (the range's, the lesson's:
## data/db/brains drone, drone_radar, drone_evade) flies under IafTargetDrone (crates/iaf-ai target.rs, docs/ai.md §21).
func _setup_drones() -> void:
	if not ClassDB.class_exists("IafTargetDrone"):
		return
	for p in pilots:
		if p.by_ai:
			continue
		var codes := PackedInt64Array()
		for r in _brains.get(int(p.ent.get("brain", -1)), []):
			for a in r.acts:
				codes.append(int(_actions.get(int(a[0]), {}).get("0xbe", -1)))
		p.drone = ClassDB.class_call_static("IafTargetDrone", "create", codes)


## A target drone's decision when due (IafTargetDrone): its scan for the best air contact (combat.gd's air mode pick,
## whose lock the target's RWR hears), then its loop: the route, or a break or a run from that contact.
func _step_drone(p: Pilot, now: float) -> void:
	if not p.drone.due(now):
		return
	if p.drone.scans():
		combat.combat(p.ent, "400", {})
	var t: Dictionary = p.brain.target
	var alive := not t.is_empty() and not int(t.state) in [4, 5]
	var r: float = world_of(t).distance_to(p._state.position_world) if alive else -1.0
	var m: int = p.drone.mode(r, randi() % 101)
	p.set_mode(m, t if alive else p.ent)


## Ours (a dev / test hook, docs/ai.md §8.9; no mission starts a flight in the air): the player's flight's AI jets put
## in the air behind the player's jet (put it in the air first), stepped back 150 m each and 150 m right or left,
## heading `heading` (deg), engines on; the flight's IafAi made again from them (they rejoin their slots). False: no
## flight.
func flight_in_air(heading: float) -> bool:
	if flight_ai == null:
		return false
	var me: Vector3 = world_of(runtime.player_entity())
	var h := deg_to_rad(heading)
	var fwd := Vector3(sin(h), cos(h), 0.0)
	var right := Vector3(cos(h), -sin(h), 0.0)
	for m in _ai_members:
		var ent: Dictionary = m[1]
		var p = ent.get("pilot")
		if ent.player or p == null:
			continue
		var n: int = m[0]
		ent.world = me - fwd * (150.0 * (n - 1)) + right * (150.0 if n % 2 == 1 else -150.0)
		ent.heading = heading
		runtime.moved(ent)
		if not _start(p, Settings.own_dir(), p.plane):
			return false
		if combat != null:
			combat.refit(ent)
		p.airborne_reported = true
		p.landed_reported = false
	_ai_members = []
	flight_ai = null
	_setup_flight_ai()
	return flight_ai != null


## Ours (Modern IAF, a dev / test hook: no mission sets it yet; modern-iaf/docs/training.md "The instructor flies"):
## the AI jet `ent` (one `spawn` made) joins the player's formation as its next number and the flight's IafAi is made
## again with it (the slots, the commands, the landing sequence). A player with no formation gets one of the two. False:
## no flight AI.
func join_flight(ent: Dictionary) -> bool:
	var me: Dictionary = runtime.player_entity()
	var p = ent.get("pilot")
	if p == null or not Settings.new_ai() or not ClassDB.class_exists("IafAi"):
		return false
	var f := _formation_of(me)
	if f.is_empty():
		f = {"id": -1, "kind": 0, "slot": 0, "members": [me], "targets": [{}], "route": []}
		_formations.append(f)
	f.members.append(ent)
	f.targets.append({})
	p.formation = f
	_ai_members = []
	flight_ai = null
	_setup_flight_ai()
	return flight_ai != null


## Ours (the dev hook's other half): the AI jet `ent` leaves the player's formation and flies on under its own
## autopilot; the flight's IafAi is made again without it (none when no AI jet is left).
func leave_flight(ent: Dictionary) -> void:
	var f := _formation_of(ent)
	var p = ent.get("pilot")
	if f.is_empty() or p == null:
		return
	var i: int = f.members.find(ent)
	f.members.remove_at(i)
	f.targets.remove_at(i)
	p.formation = {"id": ent.id, "kind": 0, "slot": 0, "members": [ent], "targets": [], "route": []}
	p.by_ai = false
	p.flight.ap_clear_orders()
	_ai_members = []
	flight_ai = null
	_setup_flight_ai()


## The tower's start-up clearance (sim_flight.gd): the flight's wingmen start their engines.
func flight_cleared_to_start() -> void:
	if flight_ai != null:
		flight_ai.start_up(runtime.now)


## Ours (Modern IAF; a lesson's `start.seat`, modern-iaf/docs/data-formats.md §5): the player flies as number `n`
## (2..4) of the flight: its jets keep their spots, their numbers follow the new order, an AI jet leads (Kidon 1-1)
## and the player flies in its slot; the flight is cleared to start (the lead's call for the flight). False: no
## flight AI, or no such number.
func player_seat(n: int) -> bool:
	var me: Dictionary = runtime.player_entity()
	var f := _formation_of(me)
	if f.is_empty() or n < 1 or n > f.members.size():
		return false
	var i: int = f.members.find(me)
	var t = f.targets[i]
	f.members.remove_at(i)
	f.targets.remove_at(i)
	f.members.insert(n - 1, me)
	f.targets.insert(n - 1, t)
	_ai_members = []
	flight_ai = null
	_setup_flight_ai()
	if flight_ai != null and n > 1:
		flight_ai.start_up(runtime.now)
	return flight_ai != null


## Ours (a lesson's `lead_plan`): the AI lead's orders by waypoint (IafAi.set_plan). False: no flight AI or an order
## unknown.
func lead_plan(plan: Array) -> bool:
	return flight_ai != null and flight_ai.set_plan(plan)


## The player's place in the formation this second, for the recording's `formation` event (training.rs
## formation_position): its slot error (m), the shape and a turn under way (a tactical turn, or the lead's route turn
## in line abreast: IafAi.state turning); {} when the player leads, the
## lead flies its landing pattern, the flight goes home (its landing sequence) or no flight AI.
func player_slot() -> Dictionary:
	if flight_ai == null or bool(flight_ai.facts().get("circuit", false)):
		return {}
	for m in _ai_members:
		if m[1] == runtime.player_entity():
			var st: Dictionary = flight_ai.state(m[0])
			# (No slot once the flight goes home: the landing sequence's trail and the jets sent home one by one.)
			if String(st.get("role", "")) != "wingman" or bool(st.get("rtb", false)) or bool(st.get("released", false)):
				return {}
			return {"slot_m": snappedf(float(st.slot_error), 0.1), "shape": st.shape, "turning": st.turning}
	return {}


## The player's flight for the instructor's calls (training.md §16.3: in_slot, flight_joined, flight_landed,
## lead_order:<order>): IafAi.facts (in_slot, joined, landed) and the AI lead's orders given (lead_order's names).
## {} without a flight AI.
func flight_facts() -> Dictionary:
	if flight_ai == null:
		return {}
	var d: Dictionary = flight_ai.facts()
	d["orders"] = flight_calls.filter(_is_lead_order).map(func(c): return String(c.id).trim_prefix("lead_"))
	return d


## An AI lead's order among the flight's calls (lead_*; a promotion's lead_change is none).
static func _is_lead_order(c: Dictionary) -> bool:
	return String(c.id).begins_with("lead_") and String(c.id) != "lead_change"


## Ours (Modern IAF; Scramble's runway start sets it, modern-iaf/flight/free_combat.gd): the player's flight takes
## off in pairs (true) or in a stream (false, the default): Kidon 1-2 lines up beside the lead, 1-4 beside 1-3, each
## rolls with its lead (docs/ai.md §8.7). False: no flight AI.
func flight_pairs(on: bool) -> bool:
	if flight_ai == null:
		return false
	flight_ai.pairs(on)
	return true


## Ours (Modern IAF, a dev hook: no mission sets it yet): the player's flight low at `agl_m` m above the terrain
## (150 to 500 ft; 0: off): its wingmen's steered legs follow the terrain and an attack's run comes in low and pops up
## (docs/ai.md §20). False: no flight AI.
func flight_low(agl_m: float) -> bool:
	if flight_ai == null:
		return false
	flight_ai.set_low(agl_m)
	return true


## The player's jet is flown by a test's pilot (IafAi.pilot).
func _piloted() -> bool:
	for m in _ai_members:
		if m[1].player:
			return bool(flight_ai.state(m[0]).get("piloted", false))
	return false


## IafAi's frame, after every jet's steps of the frame (its orders go to the next frame's ap_step): who is alive
## (the player while in the jet), the player's steerpoint (a promoted lead flies on from it), the orders, the calls.
func _step_flight_ai(now: float) -> void:
	if host.get("cockpit") != null and host.flight != null:
		if _piloted() and host.get("autopilot") != null:
			# The player's jet under a test's pilot (IafAi.pilot) flies its route as an AI lead: the steerpoint follows
			# its autopilot (the cockpit's own sequencing waits over an action-5 waypoint outside NAV).
			var i: int = host.flight.ap_waypoint_index()
			if i != host.cockpit.current_waypoint and i < host.route.size():
				host.autopilot.set_waypoint(i)
		else:
			host.flight.ap_set_waypoint_index(host.cockpit.current_waypoint)
	for m in _ai_members:
		var ent: Dictionary = m[1]
		var alive: bool = int(ent.state) < 3 and not (ent.player and host.ejected)
		flight_ai.set_alive(m[0], alive)
		# A jet of the flight lost, once in the recording (training.rs flight_landed leaves it out).
		if not alive and not _lost.has(m[0]) and host.has_method("_log_event"):
			_lost[m[0]] = true
			host._log_event(host._log_st, {"event": "flight_lost", "number": m[0]})
		var th := _threat_of(ent)
		flight_ai.set_threat(m[0], th[0], th[1], th[2])
	attack_ent = _feed_strike(flight_ai, _ai_members, attack_ent)
	var side := int(runtime.player_entity().side)
	_splash(flight_ai, _ai_members, now)
	_feed_bandits(flight_ai, side)
	# The player's shot at an aircraft: the lead's call that clears its sorted wingman.
	var w = host.get("weapons")
	var shot = w.get("last_launched") if w != null else null
	if shot != null and shot != _player_shot:
		_player_shot = shot
		var key = shot.get("target_key")  # (null: a guided weapon's object, TV missile or laser bomb, has none)
		for m in _ai_members:
			if m[1].player and key != null and runtime.store.has_bandit(key):
				flight_ai.fired(m[0])
	# Each AI jet's weapons against its foe (state "foe": the bandit's id; the last frame's decision).
	for m in _ai_members:
		if not m[1].player:
			_weapons_of(flight_ai, m[0], m[1], _foe_of(flight_ai, m[0]))
	for c in flight_ai.step(now, host.mission_ground, host.terrain.world_origin):
		_flight_say(c, now)
	# The wingmen's shots and bursts (the enemy fighters' host path, combat.gd), called "Fox" or "guns".
	for m in _ai_members:
		if m[1].player:
			continue
		var foe := _foe_of(flight_ai, m[0]) if int(m[1].state) < 3 else {}
		var said := _fire(flight_ai, m[0], m[1], foe)
		if said != "":
			_flight_say({"from": m[0], "id": said}, now)
		_release(flight_ai, m[0], m[1], attack_ent)
		_radar_lock(flight_ai, m[0], m[1], foe, _wing_locks)
	# The decoys the AI jets release (combat.gd's release path: their stores, the 4 s busy time, the decoy rule).
	for m in _ai_members:
		var d: int = flight_ai.decoy(m[0])
		if d > 0 and not m[1].player:
			combat.combat(m[1], "320" if d == 1 else "310", {})
		if not m[1].player:
			_set_jam(m[1], flight_ai.jams(m[0]))


## A call of the flight (IafAi.step's, or a wingman's launch call) said by the radio and recorded; an AI lead's order
## (its id lead_*) also in the flight's recording (training.rs rejoin_time, formation_position).
func _flight_say(c: Dictionary, now: float) -> void:
	c["t"] = now
	flight_calls.append(c)
	if _is_lead_order(c) and host.has_method("_log_event"):
		host._log_event(host._log_st, {"event": "lead_order", "order": String(c.id).trim_prefix("lead_")})
	if host.get("radio") != null:
		var ent: Dictionary = {}
		for m in _ai_members:
			if int(m[0]) == int(c.from):
				ent = m[1]
		var at: Vector3 = world_of(ent) if not ent.is_empty() else Vector3.INF
		host.radio.flight_call(int(c.from), String(c.id), float(flight_ai.state(c.from).get("fuel_kg", 0.0)), at)


## The entity jet `n` of the IafAi `ai` fights (its state "foe", a bandit's id), {} none.
func _foe_of(ai, n: int) -> Dictionary:
	if oracle != null:
		oracle.check_ai(ai, n)
	return runtime.store.bandit_ent(ai.foe(n))


## The bandit id of the jet `ent` (from 1, kept for its key: never reused).
func _bandit_id(ent: Dictionary) -> int:
	return runtime.store.bandit_id(ent)


## The hostile jets (AirDefence's jets not of `side`, alive, not out of a training fight: the entity's `out`,
## aggressor.gd) as IafAi bandits, from the runtime's store (IafEntities.bandits): [{id, pos, vel, nose (scene), jam
## (its jammer's share), rcs, bays, stores (what a radar sees of it)}].
func _bandits(side: int) -> Array:
	return runtime.store.bandits(side, _bandit_player(side), host.terrain.world_origin)


## The flight's AI `ai` takes the bandits hostile to `side` (_bandits) from the store.
func _feed_bandits(ai, side: int) -> void:
	ai.set_bandits_from(runtime.store, side, _bandit_player(side), host.terrain.world_origin)
	if oracle != null:
		oracle.check_bandits(self, side)


## What the store cannot know of the player's jet as a bandit of `side`: {pos, vel (world), rcs, bays, stores, jam}
## (air_defence.gd jets); {} when the player is of `side` or has no jet.
func _bandit_player(side: int) -> Dictionary:
	var e: Dictionary = runtime.player_entity()
	var w = host.get("weapons")
	if e.is_empty() or int(e.side) == side or w == null:
		return {}
	return {
		"pos": runtime._world_of(e),
		"vel": combat._velocity_of(e),
		"rcs": e.get("rcs", Settings.airframe(w.jet_type).get("rcs")),
		"bays": w.bay_open(),
		"stores": w.stores.external() if w.stores != null else 0,
		"jam": w.jam_share(),
	}


## The bandits shot down that a jet of the IafAi `ai` ([[number, entity]] `members`) fought: its splash (IafAi.splash:
## the jets whose weapons were on it call it), once a bandit.
func _splash(ai, members: Array, now: float) -> void:
	for m in members:
		var id: int = ai.foe(m[0])
		if id > 0 and not _splashed.has(id) and int(runtime.store.bandit_ent(id).get("state", 0)) >= 3:
			_splashed[id] = true
			ai.splash(now, id)


## Jet `n` (entity `ent`) of the IafAi `ai`: its weapons against `t` ({} none; set_weapons): the missile picked and its
## envelope (_pick_aa), armed (a missile or the gun's rounds left), its own missile flying at `t`.
func _weapons_of(ai, n: int, ent: Dictionary, t: Dictionary) -> void:
	var u = combat.units.get(ent.key)
	var env: Array = _pick_aa(u, t) if u != null and not t.is_empty() else [0.0, 0.0, false]
	# Armed: an air-to-air missile left (with a target or not: a foe taken this decision is fed next frame), or the
	# gun's rounds (the dogfight, docs/ai.md §18.2).
	var armed: bool = u != null and u.stations.size() > 9 and int(u.stations[9].count) > 0
	if u != null and not armed:
		for i in mini(9, u.stations.size()):
			if int(u.stations[i].count) > 0 and int(u.stations[i].w.get("type", 0)) in Combat.AA_TYPES:
				armed = true
	var w = host.get("weapons")
	var mine := func(mis): return not mis.ended and is_same(mis.get_meta("owner", {}), ent)
	var flying: bool = (
		w != null
		and not t.is_empty()
		and w.missiles.any(func(mis): return mine.call(mis) and mis.target_key == t.get("key"))
	)
	ai.set_weapons(n, env[0], env[1], env[2] or armed, flying)
	ai.set_ir(n, env.size() > 3 and env[3])


## Jet `n`'s shot or burst at `t` this frame (IafAi shoot / gun) through combat.gd: the missile (300), or the gun
## selected (370), a burst of GUN_BURST ticks and its launch through the fire gate (the gate's interval the missiles'
## again after it: 370 sets the gun's 5 s for good). The call it makes ("fox_1".."fox_3", "guns"), "" none.
func _fire(ai, n: int, ent: Dictionary, t: Dictionary) -> String:
	if t.is_empty():
		return ""
	if ai.shoot(n):
		var u = combat.units.get(ent.key)
		var type: int = int(u.w.get("type", 0)) if u != null and u.cur >= 0 else 0
		return FOX.get(type, "") if combat.combat(ent, "300", t) else ""
	if ai.gun(n) and not _mate_in_line(ent):
		var gu = combat.units[ent.key]
		var gi: float = gu.gate_interval
		if combat.combat(ent, "370", {}):
			gu.ripple.set_values(GUN_BURST, 10)
			var fired = combat.combat(ent, "300", t)
			gu.gate_interval = gi
			return "guns" if fired else ""
	return ""


## Another jet of `ent`'s side in the air is in its gun's line of fire (IafAi.mate_in_line).
func _mate_in_line(ent: Dictionary) -> bool:
	var at := PackedVector3Array()
	for e in runtime.entities.values():
		if is_same(e, ent) or int(e.state) >= 3 or not int(e.get("klass", 0)) in host.radio.AIRCRAFT:
			continue
		if int(e.side) == int(ent.side):
			at.append(runtime._world_of(e))
	return IafAi.mate_in_line(runtime._world_of(ent), ent.vel, at)


## Ours (Modern IAF, the radio menu's "engage my target", modern-iaf/docs/ai-plan.md F5, F15, docs/ai.md §8.11): the
## flight's jets `to` (0 the flight, 5 the element, 2..4 one wingman) engage the radar's locked aircraft (so the lead
## names a bandit for each in turn), else attack the player's ground target (attack; IafAi.pick_ground among the hostile
## ground units: the radar's lock, else the one nearest the SPI, else the SPI itself; no SPI: each "unable"). False: no
## flight AI or nobody to take it.
func engage_target(to: int) -> bool:
	var t: Dictionary = host.radio._radar_target() if host.get("radio") != null else {}
	if not t.is_empty() and int(t.get("klass", 0)) in host.radio.AIRCRAFT:
		return engage(to, t)
	if flight_ai == null or host.get("weapons") == null:
		return attack(to, {})
	# The hostile ground units alive and drawn (not aircraft).
	var units: Array = []
	var at := PackedVector3Array()
	for e in runtime.entities.values():
		var air: bool = int(e.get("klass", 0)) in host.radio.AIRCRAFT
		if e.player or int(e.state) >= 3 or air or e.get("node") == null or not host.enemy_of_player(e):
			continue
		units.append(e)
		at.append(e.world)
	var spi = host.weapons.spi()
	var i: int = flight_ai.pick_ground(
		units.find(t) if not t.is_empty() else -1, spi if spi != null else Vector3.INF, at
	)
	if i >= 0:
		return attack(to, units[i])
	return attack(to, _point(spi) if spi != null else {})


## The flight's jets `to` attack the ground target `t` (an entity or `_point`'s; {} none: each "unable"), each with an
## air-to-ground weapon in turn (IafAi.attack; docs/ai.md §8.10).
func attack(to: int, t: Dictionary) -> bool:
	if flight_ai == null:
		return false
	for m in _ai_members:
		if not m[1].player:
			_ground_weapon(flight_ai, m[0], m[1])
	var ok: bool = not t.is_empty() and int(t.state) < 3
	var at: Vector3 = host.world_to_scene(world_of(t)) if ok else Vector3.ZERO
	var vel: Vector3 = Terrain.dir_to_scene(combat._velocity_of(t)) if ok else Vector3.ZERO
	var r: int = flight_ai.attack(runtime.now, to, ok, at, vel)
	if r > 0:
		attack_ent = t
	return r >= 0


## The ground target `t` of the flight `ai` (members [[number, entity]]) this frame, and each AI jet's air-to-ground
## weapon; a target destroyed or gone from the world is {} (the jets end their attack; destroyed: IafAi.ground_hit,
## the last jet to release calls "alpha"). Returns the target kept.
func _feed_strike(ai, members: Array, t: Dictionary) -> Dictionary:
	var hit: bool = not t.is_empty() and int(t.state) >= 3
	var gone: bool = hit or (not t.is_empty() and String(t.key) != "" and not runtime.entities.has(t.key))
	if hit:
		ai.ground_hit(runtime.now)
	if gone:
		t = {}
	var at: Vector3 = host.world_to_scene(world_of(t)) if not t.is_empty() else Vector3.ZERO
	var vel: Vector3 = Terrain.dir_to_scene(combat._velocity_of(t)) if not t.is_empty() else Vector3.ZERO
	ai.set_ground_target(not t.is_empty(), at, vel)
	_feed_rings(ai)
	for m in members:
		if not m[1].player:
			_ground_weapon(ai, m[0], m[1])
	return t


## The enemy sites that can fire (IafAi.set_rings): a wingman fired at by a long-range one leaves low.
func _feed_rings(ai) -> void:
	var at := PackedVector3Array()
	var reach := PackedFloat32Array()
	for s in AirDefence.of(host).sites:
		if not s.friendly:
			at.append(host.world_to_scene(s.ents[s.track].world))
			reach.append(s.site.reach(s.ents.map(func(e): return int(e.state) < 3)))
	ai.set_rings(at, reach)


## A ground target this close to one of the aim points is on that site (the S-300's parts stand within 350 m).
const AIM_SITE_M := 1000.0


## Jet `n`'s pylons for its air-to-ground weapon (IafAi.set_ground_pylons).
func _ground_weapon(ai, n: int, ent: Dictionary) -> void:
	var u = combat.units.get(ent.key)
	var pylons := _pylons_of(u) if u != null else PackedInt64Array()
	ai.set_ground_pylons(n, pylons)
	var r: Vector3i = ai.ground_release(pylons)
	ai.set_ground_kit(n, u.stations[r.x].w.get("gps", {}) if r.x >= 0 else {})


## The pylons 0..8 of combat.gd's unit `u` as IafAi takes them: the weapon's type, 1 when GPS-guided, the stores
## left, the weapon's id, for each.
static func _pylons_of(u) -> PackedInt64Array:
	var a := PackedInt64Array()
	for i in mini(9, u.stations.size()):
		var w: Dictionary = u.stations[i].w
		a.append_array([int(w.get("type", 0)), int(w.has("gps")), int(u.stations[i].count), int(w.get("id", -1))])
	return a


## Jet `n`'s release this frame (IafAi.release) on the ground target `t`: the pylon IafAi.ground_release names selected,
## its stores in one AI ripple (combat.gd release); IafAi told (released: "release").
func _release(ai, n: int, ent: Dictionary, t: Dictionary) -> void:
	var u = combat.units.get(ent.key)
	if t.is_empty() or u == null or not ai.release(n) or combat._releasing(u):
		return
	var r: Vector3i = ai.ground_release(_pylons_of(u))
	if r.x < 0:
		return
	combat._select(u, r.x)
	u.ripple.set_values(r.y, r.z)
	# Ours: a moving target (a convoy's vehicle, convoys.gd) given as the point where it will be, by the ripple's own
	# lead (its velocity over its distance / own speed): the ripple's aim for bombs and rockets, and the same for a
	# guided bomb, which the ripple aims where the target is now.
	var aim := t
	var tv: Vector3 = combat._velocity_of(t)
	if tv.length() > 0.5:
		var o: Dictionary = combat._pose(u)
		var p: Vector3 = runtime._world_of(t)
		aim = _point(p + tv * (p.distance_to(o.pos) / maxf(o.vel.length(), 1.0)))
	# A GPS bomb on a site the flight is sent against: each to its own part (range.gd aim_points).
	u.ripple_points = []
	if u.stations[r.x].w.has("gps"):
		var range_node: Node = host.get_tree().get_first_node_in_group("aim_points")
		var points: Array = range_node.aim_points() if range_node != null else []
		var at_t: Vector3 = runtime._world_of(t)
		if points.any(func(p): return p.distance_to(at_t) < AIM_SITE_M):
			# Each jet starts where the one before it ends, so a few bombs a jet still cover the parts.
			var from: int = ClassDB.class_call_static("IafAi", "aim_start", n, r.y, points.size())
			u.ripple_points = points.slice(from) + points.slice(0, from)
	if combat.release(ent, aim):
		ai.released(n, runtime.now)


## The flight's jets `to` engage `t`, an enemy aircraft alive; else each answers "unable".
func engage(to: int, t: Dictionary) -> bool:
	if flight_ai == null:
		return false
	var ok: bool = not t.is_empty() and host.enemy_of_player(t) and int(t.get("klass", 0)) in host.radio.AIRCRAFT
	ok = ok and int(t.state) < 3
	# The bandits now: a jet locked in the frame it appeared is one too.
	_feed_bandits(flight_ai, int(runtime.player_entity().side))
	# Taken by nobody (each "unable"): a jet already engaging keeps its bandit.
	return flight_ai.engage(runtime.now, to, _bandit_id(t) if ok else 0) >= 0


## The threat jet `ent`'s RWR and MAW show IafAi: the nearest missile flying at it (3 radar, 4 infrared), else the
## nearest live hostile radar locked on it (1 from the air, 2 from the ground; combat.gd on_lock), else none; [kind,
## scene position, the missile's scene velocity (zero for a lock)]. A missile is infrared when the flares decoy it
## (player_weapons.gd DECOY_KINDS).
## The nearest: IafCombat.threat (iaf-ai combat.rs).
func _threat_of(ent: Dictionary) -> Array:
	var me := world_of(ent)
	var ir: Array = Combat.PlayerWeapons.DECOY_KINDS[Combat.Stores.FLARE]
	var mis := PackedVector3Array()
	var mis_vel := PackedVector3Array()
	var mis_ir := PackedByteArray()
	var w = host.get("weapons")
	if w != null:
		for m in w.missiles:
			if String(m.target_key) == String(ent.key) and not m.ended:
				mis.append(m.position(runtime.now))
				mis_vel.append(m.velocity(runtime.now))
				mis_ir.append(int(int(m.weapon.get("type", 0)) in ir))
	var locks := PackedVector3Array()
	var air := PackedByteArray()
	for o in ent.get("locked_by", {}).values():
		# (A friendly radar's lock, the player's included, is no threat; a dead unit never sends its unlock.)
		if int(o.get("side", -1)) != int(ent.side) and int(o.get("state", 0)) < 3:
			locks.append(world_of(o))
			air.append(int(bool(o.get("airborne_class", false))))
	var best: Array = IafCombat.threat(me, mis, mis_vel, mis_ir, locks, air)
	if oracle != null:
		oracle.check_threat(self, ent, best)
	if best[0] != 0:
		best[1] = host.world_to_scene(best[1])
		best[2] = Terrain.dir_to_scene(best[2])
	return best


## An enemy flight's frame (docs/ai.md §18), after every jet's step: its bogey (the network's vector while its radar
## and post stand, else the nearest hostile jet, which only its own radar can find), each jet's threat and weapons,
## the orders; then its shots and decoys through combat.gd, and its radar's lock on the bogey while it holds it. A
## flight with a `vector` (a Callable giving {id (the jet's key), pos, vel (world)} or {}: aggressor.gd's, the training
## fight's "fight's on") takes it with no network; a lead out of a training fight (`out`) has no bogey and no bandit.
func _step_enemy(f: Dictionary, now: float) -> void:
	var lead: Dictionary = f.members[0][1]
	var side := int(lead.side)
	var out: bool = lead.get("out", false)
	var gci := {}
	var n: Dictionary = f.net
	if not n.is_empty() and n.ents.all(func(e): return int(e.state) < 3):
		gci = n.gci.vector(now, f.station)
	elif f.get("vector") is Callable and not out:
		gci = f.vector.call()
	var t: Dictionary = runtime.entities.get(gci.get("id", ""), {})
	if not t.is_empty() and int(t.state) >= 3:
		# Shot down: the network's track coasts on a while; neither it nor the jet is a bogey.
		t = {}
		gci = {}
	_splash(f.ai, f.members, now)
	if out:
		f.ai.set_bandits([])
	else:
		_feed_bandits(f.ai, side)
	f.ai.set_gci(
		not gci.is_empty(),
		host.world_to_scene(gci.get("pos", Vector3.ZERO)),
		Terrain.dir_to_scene(gci.get("vel", Vector3.ZERO)),
		_bandit_id(t) if not t.is_empty() else 0
	)
	for m in f.members:
		var ent: Dictionary = m[1]
		f.ai.set_alive(m[0], int(ent.state) < 3)
		var th := _threat_of(ent)
		f.ai.set_threat(m[0], th[0], th[1], th[2])
		_weapons_of(f.ai, m[0], ent, _foe_of(f.ai, m[0]))
	f.strike = _feed_strike(f.ai, f.members, f.strike)
	f.ai.step(now, host.mission_ground, host.terrain.world_origin)  # (the enemy's radio calls are not heard)
	for m in f.members:
		var ent: Dictionary = m[1]
		var alive := int(ent.state) < 3
		var foe := _foe_of(f.ai, m[0])
		if alive:
			_fire(f.ai, m[0], ent, foe)
			_release(f.ai, m[0], ent, f.strike)
		var d: int = f.ai.decoy(m[0]) if alive else 0
		if d > 0:
			combat.combat(ent, "320" if d == 1 else "310", {})
		_set_jam(ent, alive and f.ai.jams(m[0]))
		_radar_lock(f.ai, m[0], ent, foe if alive else {}, f.locks)
		# Its radar's contact shared with the network (docs/ai.md §15.5): it cues the sites and the GCI.
		if alive and not n.is_empty() and not foe.is_empty() and f.ai.radar_track(m[0]) & 1:
			n.get_or_add("contacts", {})[String(foe.key)] = now
		if alive and f.ai.left(m[0]):
			_radar_lock(f.ai, m[0], ent, {}, f.locks)
			_leave_world(ent)


## Ours, Modern IAF (docs/ai.md §23): an enemy jet that flew away from the fight (IafAi.left) leaves the world: no kill,
## no wreck, gone for whoever still holds it (as drones.gd `_impact`).
func _leave_world(ent: Dictionary) -> void:
	print("%s left the fight at %s" % [ent.name, ent.world])
	_splashed[_bandit_id(ent)] = true  # nobody's splash
	ent.state = DamageModel.EXPLODED
	runtime._set_visible(ent, false)
	runtime.entities.erase(ent.key)
	release(ent)


## Jet `n`'s radar lock on `t` (combat.gd on_lock: the target's RWR) while its radar holds it (IafAi state "contact")
## or tracks its jammer's angle beyond the burn-through ("strobe": home on jam, still a track on the target's RWR;
## inferred); `locks` {number: target key} the locks held.
func _radar_lock(ai, n: int, ent: Dictionary, t: Dictionary, locks: Dictionary) -> void:
	var key: String = String(t.key) if not t.is_empty() and ai.radar_track(n) != 0 else ""
	var had: String = locks.get(n, "")
	if had != key:
		if had != "":
			combat.on_lock(ent, runtime.entities.get(had, {}), false)
		if key != "":
			combat.on_lock(ent, t, true)
		locks[n] = key


## Ours (Modern IAF, docs/ai.md §15.6): an AI jet's jammer on or off by its tree (IafAi.jams), when its definition has
## one (`jammer.burn_through`; a pod's, `jammer.pod`, while it hangs on the jet); the entity's `jam` is the share the
## radars read (air_defence.gd jets, radar.gd).
func _set_jam(ent: Dictionary, on: bool) -> void:
	var jam: Dictionary = Settings.airframe(int(ent.get("type_code", -1))).get("jammer", {})
	var works := on and Settings.modern_ew() and (not bool(jam.get("pod", false)) or _ecm_pod(ent))
	ent["jam"] = float(jam.get("burn_through", 0.0)) if works else 0.0
	if ent.get("pilot") is Pilot:
		_pushed(ent, ent.pilot)


## AI jet `ent` carries a jammer pod now (player_weapons.gd _ecm_pod's rule: a store named ECM).
func _ecm_pod(ent: Dictionary) -> bool:
	var u = combat.units.get(ent.get("key"))
	return u != null and u.stations.any(func(s): return int(s.count) > 0 and "ECM" in String(s.w.get("name", "")))


## The air-to-air missile an enemy jet `u` shoots at `t` (combat.gd's stations and DLZ): of those it has left, the one
## with the shortest reach whose envelope holds the target (the infrared one close in), else the farthest reaching;
## selected. [max, min, a missile left, it homes on infrared (the helmet sight cues it, docs/ai.md §18.2)].
## The pick: IafAaPick (iaf-ai fighter.rs pick_aa).
func _pick_aa(u, t: Dictionary) -> Array:
	var o: Dictionary = combat._pose(u)
	var counts := PackedInt32Array()
	for i in mini(9, u.stations.size()):
		counts.append(int(u.stations[i].count))
	var best: PackedFloat64Array = combat.aa_pick(u).pick(
		o.pos, o.fwd, o.vel, world_of(t), combat._velocity_of(t), counts
	)
	if oracle != null:
		oracle.check_pick(self, u, t, best)
	if best[0] < 0.0:
		return [0.0, 0.0, false]
	if int(best[0]) != u.cur and not combat._releasing(u):
		combat._select(u, int(best[0]))
	return [best[1], best[2], true, best[3] != 0.0]


## The FM start (FUN_004a9100 → FUN_005a5820): the player's rules, 282.84 m/s along the heading.
func _start(p: Pilot, install: String, plane: String) -> bool:
	var flight = ClassDB.instantiate("IafFlight")
	var w: Vector3 = p.ent.world
	var pos: Vector3 = host.world_to_scene(w)
	var h := deg_to_rad(float(p.ent.heading))
	var vel := Vector3(sin(h), 0, -cos(h)) * float(p.ent.get("start_speed", START_SPEED))
	var rule: Vector2i = flight.start_rule(install, w.x, w.y, w.z)
	var airborne: bool = flight.is_airborne_start(w.z, rule.x != 0)
	var engine_on := rule.y != 0
	var err: String = flight.start(
		install,
		plane,
		pos,
		Vector3(0.0, 0.0, float(p.ent.heading)),
		vel if airborne else Vector3.ZERO,
		{
			"airborne": airborne,
			"engine_on": engine_on,
			"real_data": host.real_data,
			"f16_variant": Settings.f16_variant,
			"f15_variant": Settings.f15_variant,
			"cft": wears_cft(p)
		}
	)
	if err != "":
		push_warning("AI %s: %s" % [p.ent.name, err])
		return false
	flight.set_ai(host.enemy_of_player(p.ent), int(host.mission_pref("ai_level")))
	if host.has_method("ai_wind"):
		host.ai_wind(flight)
	flight.ap_setup(install, host.terrain.world_origin.x, host.terrain.world_origin.y)
	if Settings.new_ai() and not airborne:
		p.ground = w.z  # parked: its spawn's height until the terrain under it is loaded
	var held := func(): return p.ground if Settings.new_ai() else null
	var check: Callable = host.terrain._oracle.ground(host, held) if host.terrain._oracle != null else Callable()
	flight.ap_set_ground_field(host.terrain.holders, check)
	if p.ground != null and Settings.new_ai():
		flight.ap_set_ground_fallback(float(p.ground))
	var pts := PackedFloat64Array()
	for q in p.route():
		pts.append_array(q)
	flight.ap_set_route(pts)
	p.flight = flight
	p.airborne_start = airborne
	p._state = flight.state()
	p._state["on_ground_start"] = not airborne
	p._state["position_world"] = w
	if not p.ent.is_empty():
		_pushed(p.ent, p)
	return true


## The jet's place, afterburner and jammer pushed into the runtime's store (IafEntities, mission_runtime.gd `moved`).
func _pushed(ent: Dictionary, p) -> void:
	runtime.moved(ent)
	runtime.store.flown(ent.key, p._state, float(ent.get("jam", 0.0)))


func _process(delta: float) -> void:
	if host.frozen or host.waiting_for_ground:
		return
	var t0 := Time.get_ticks_usec()
	_fly(delta)
	cost_us += Time.get_ticks_usec() - t0
	cost_frames += 1


func _fly(delta: float) -> void:
	var now: float = runtime.now
	var want: Array[Vector3] = []
	for p in pilots:
		var ent: Dictionary = p.ent
		if ent.control != 1 or int(ent.state) >= 3:
			continue  # fatally hit: the destruction motion drives it (mission_runtime.gd)
		var scene_pos: Vector3 = p._state.position
		if Settings.new_ai():
			want.append(scene_pos)
			_feed_ground(p, scene_pos)
		else:
			host.feed_ground(p.flight, scene_pos)
		p.flight.set_ai_damage(float(ent.damage) <= 0.1)
		if not p.by_ai:
			_feed_leader(p)  # IafAi gives its jets their leader
		_feed_target(p)
		var wp: int = p.flight.ap_waypoint_index()
		var out: Dictionary = p.flight.ap_step(now)
		if out.get("release", false):
			combat.release(ent)  # a bombing manoeuvre's release (440440)
		# WayPtSet moving on (5d7450: index ≠ brain+0x88) posts the radio's WayptReport (docs/radio.md §4).
		if p.flight.ap_waypoint_index() != wp and host.get("radio") != null:
			host.radio.waypoint_passed(ent, p.flight.ap_waypoint_index())
		# The player's steps (TerrainView: time_factor equal steps, each capped at 0.25 s): the jets keep one clock.
		for i in host.time_factor:
			p.flight.step(delta / host.time_factor)
		p._state = p.flight.state()
		# The player's jet crosses the others' wakes (iaf-flight wake.rs); the AI jets feel none.
		if Settings.new_ai() and host.get("flight") != null:
			host.flight.wake_of(int(ent.id), p.flight)
		p._state["position_world"] = host.scene_to_world(p._state.position)
		ent.world = p._state.position_world
		ent.alt = ent.world.z
		ent.heading = float(p._state.heading)
		ent.vel = Terrain.dir_to_world(p._state.velocity)
		_pushed(ent, p)
		if p._state.crashed:
			runtime.set_damage_level(ent, 5)
			continue
		if p.flight.ap_landed() and not p.landed_reported:
			p.landed_reported = true
			landed_handler(ent)
			# The recording's `landed` of a jet of the player's flight, its number (training.rs flight_landed).
			var mine := _formation_of(runtime.player_entity())
			if not mine.is_empty() and mine.members.has(ent) and host.has_method("_log_event"):
				host._log_event(host._log_st, {"event": "landed", "number": mine.members.find(ent) + 1})
			if host.get("radio") != null:
				host.radio.report_landed(ent)  # StopPlaneCL's LandedReport (5d44d0, docs/radio.md §4)
		if p.flight.ap_airborne() and not p.airborne_reported:
			p.airborne_reported = true
			if host.get("radio") != null:
				host.radio.report_airborne(ent)  # TakeoffCL's AirborneReport (5cdb5d)
		_place(p)
		if p.drone != null:
			_step_drone(p, now)
		elif not p.by_ai:
			p.brain.update(now)
	if Settings.new_ai() and host.get("terrain") != null:
		host.terrain.extra_heights = want
	# After every jet's step (the player's came first, TerrainView's frame): the tanker works its receivers as they are
	# now (shared/ai/tanker.gd) and gives the AI wingmen on it their stations, then the flight reads them all at one
	# instant.
	if host.get("tanker") != null:
		host.tanker.frame(delta)
	if flight_ai != null:
		_step_flight_ai(now)
	for f in enemy_flights:
		_step_enemy(f, now)


## Ours, Modern IAF (docs/ai.md §18.4): an AI jet's ground. Terrain heights load only where the camera wants; each
## AI jet's own come too (terrain.gd `extra_heights`), and until they are there the jet keeps the last ground it had
## (a parked one its spawn's height): with none it fell through the ground landing far from the player.
func _feed_ground(p: Pilot, scene_pos: Vector3) -> void:
	var g = host.feed_ground(p.flight, scene_pos)
	if g != null:
		p.ground = g
		if Settings.new_ai():
			p.flight.ap_set_ground_fallback(float(g))  # where the autopilot's ground is not loaded
	elif p.ground != null:
		p.flight.set_ground_height(float(p.ground))


func _place(p: Pilot) -> void:
	if p.node == null:
		return
	var st: Dictionary = p._state
	p.node.position = st.position
	p.node.basis = Basis(st.right, st.up, -st.forward).scaled(p.node.scale) if st.has("right") else p.node.basis
	p.node.update(st, get_process_delta_time(), true)  # (only its parts' keys: aircraft_model.gd update)
	# Wingtip vortices of an AI jet (FUN_004da090 runs for every drawn aircraft with EndWing helpers); Detailed effects
	# draw their own condensation instead (vapour_fx.gd).
	var detailed: bool = host != null and host.get("effects") != null and host.effects.gpu != null
	if host != null and host.get("trails") != null and not detailed and bool(st.get("vortex", false)):
		var tips: Array = p.node.wingtips()
		for i in tips.size():
			host.trails.emit([p, i], host.to_local(tips[i]), host.trails.WINGTIP)
	# Contrails (ours, Detailed effects).
	if host != null and host.get("effects") != null and host.effects.gpu != null:
		host.effects.gpu.contrail(p.node, st)


## The formation leader (route member 0, FUN_00587450) for the formation / taxi / take-off loops.
func _feed_leader(p: Pilot) -> void:
	var ref: Dictionary = p.formation.members[0] if not p.formation.is_empty() else {}
	if ref.is_empty() or ref == p.ent:
		p.flight.ap_set_leader(false, false, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
		return
	var active := not (int(ref.state) in [4, 5]) and int(ref.control) != 0
	var st: Dictionary
	if ref.player:
		st = host.flight_state()
	elif ref.has("pilot"):
		st = ref.pilot.state()
	else:
		var w: Vector3 = world_of(ref)
		st = {
			"position": host.world_to_scene(w),
			"velocity": Vector3.ZERO,
			"pitch": 0.0,
			"roll": 0.0,
			"heading": float(ref.heading)
		}
	var att := Vector3(st.pitch, st.roll, st.heading)
	p.flight.ap_set_leader(true, active, st.position, st.velocity, att)


## The combat manoeuvres' target (brain +0x70), every frame (the original's loops read the entity live).
func _feed_target(p: Pilot) -> void:
	var t: Dictionary = p.brain.target if p.brain != null else {}
	if t.is_empty() or int(t.state) >= 4:
		p.flight.ap_set_target(false, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0)
		return
	var st: Dictionary
	if t.player:
		st = host.flight_state()
	elif t.has("pilot"):
		st = t.pilot.state()
	else:
		var w: Vector3 = world_of(t)
		st = {
			"position": host.world_to_scene(w),
			"velocity": Terrain.dir_to_scene(t.vel),
			"pitch": 0.0,
			"roll": 0.0,
			"heading": float(t.heading)
		}
	p.flight.ap_set_target(true, st.position, st.velocity, st.pitch, st.roll, st.heading)


func follow(_p: Pilot, _leader) -> void:
	pass  # the leader is fed every frame (_feed_leader)


# --- brain host --------------------------------------------------------------------------------


## Ours: the radio's number of unit `ent` (sound_table.gd cast_voice): 1–4 in the player's four-ship, another
## flight's member 5 and up by its key (the same unit, the same number for the whole mission).
func member_number(ent: Dictionary) -> int:
	for m in _ai_members:
		if m[1] == ent:
			return int(m[0])
	return 5 + posmod(hash(String(ent.get("key", ""))), 1000)


## brain+0x44 (FUN_0043eef0): the wingman of my formation, else its leader unless that is me.
func partner_of(ent: Dictionary) -> Dictionary:
	var f := _formation_of(ent)
	if f.is_empty():
		return {}
	if f.members[0] == ent:
		return f.members[1] if f.members.size() > 1 else {}
	return f.members[0]


## brain+0x74: my formation slot's target (0x424).
func member_target(ent: Dictionary) -> Dictionary:
	var f := _formation_of(ent)
	for i in f.get("members", []).size():
		if f.members[i] == ent:
			return f.targets[i]
	return {}


func skill_period_factor(ent: Dictionary) -> float:
	if not host.enemy_of_player(ent):
		return 1.0
	return Brain.SKILL_PERIOD[clampi(int(host.mission_pref("ai_level")), 0, 2)]


func world_of(ent: Dictionary) -> Vector3:
	if ent.get("player", false):
		return host.player_world()
	return ent.world


func on_ground(ent: Dictionary) -> bool:
	if ent.get("player", false):
		return bool(host.flight_state().on_ground)
	var p = ent.get("pilot")
	return p != null and bool(p._state.get("on_ground", false))


func engaged(ent: Dictionary) -> bool:
	var p = ent.get("pilot")
	return p != null and p.brain.engaged


func action(id: int) -> Dictionary:
	return _actions.get(id, {})


func brain_rules(id: int) -> Array:
	return _brains.get(id, [])


## A fired rule's audio: the mission Audio record, now or after its delay (ActionTimer).
func play_audio(_ent: Dictionary, id: int, delay: float) -> void:
	if delay <= 0.0:
		runtime.play_message(id)
	else:
		get_tree().create_timer(delay).timeout.connect(func(): runtime.play_message(id))


## FUN_00440f90 (landed once): the wingman's waypoint := the route's last.
func landed_handler(ent: Dictionary) -> void:
	_wingman_to(ent, _formation_of(ent).get("route", []).size() - 1)


## FUN_004a86b0 → FUN_00440eb0 → FUN_00440ed0 (a unit with a brain at its final status): a dead leader's waypoint
## index (brain +0x88; the player's: its NAV selection, autopilot.gd set_waypoint) goes to its wingman.
func leader_died(ent: Dictionary) -> void:
	if ent.get("player", false):
		_wingman_to(ent, host.flight.ap_waypoint_index() if host.get("flight") != null else -1)
	elif ent.get("pilot") != null:
		_wingman_to(ent, ent.pilot.waypoint_index())


## FUN_00440e90 on the wingman of `ent` (getWingman FUN_005bcb90: only a formation's leader has one): its brain
## index +0x88 := i, and its controller's NAV selects waypoint i (FUN_00453450). With the player in the wingman's
## seat that is the player's NAV (inferred: the player's jet has the same brain object, S+0x2c).
func _wingman_to(ent: Dictionary, i: int) -> void:
	var f := _formation_of(ent)
	if i < 0 or f.is_empty() or f.members[0] != ent or f.members.size() < 2:
		return
	var w: Dictionary = f.members[1]
	if w.get("player", false):
		if host.get("autopilot") != null and i < host.route.size():
			host.autopilot.set_waypoint(i)
	elif w.get("pilot") != null:
		w.pilot.set_waypoint_index(i)


## Weapons, targets, radar, flares / chaff, combat on / off: the combat job (docs/ai.md §5).
## The armed units: combat.gd.
func combat_hook(ent: Dictionary, what: String, target: Dictionary) -> Variant:
	return combat.combat(ent, what, target)


## The combat conditions (docs/ai.md §13.2): combat.gd.
func combat_measure(ent: Dictionary, code: int, target: Dictionary) -> Variant:
	return combat.measure(ent, code, target)


## Trigger ops 21 / 22 (FUN_00440830 / FUN_004407e0).
func set_combat(ent: Dictionary, on: bool) -> void:
	var p = ent.get("pilot")
	if p == null:
		combat.set_combat(ent, on)
		return
	if on:
		p.brain.enable_combat(runtime.now)
	else:
		p.brain.disable_combat()


## Ours (the mission editor's "takes off" rule, docs/mission-editor.md §18.6): every jet of `ent`'s flight that waits
## on wp0's late planned time takes off now.
func take_off(ent: Dictionary) -> void:
	var f := _formation_of(ent)
	for m in f.get("members", [ent]):
		if m.get("pilot") != null:
			m.pilot.flight.ap_release_takeoff(runtime.now)


## Every AI aircraft for radar / RWR: entity, world position (X east, Y north, alt m), world velocity, side.
func contacts() -> Array:
	var out := []
	for p in pilots:
		if int(p.ent.state) < 4:
			out.append({"entity": p.ent, "position": p.ent.world, "velocity": p.ent.vel, "side": p.ent.side})
	return out


## FUN_004a9c60 → FUN_0044d590 on an AI jet's controller (entity +0x34, the same direct call as the player's): a hit
## that left it alive at 0 < damage < 1 may break a system (FUN_0045cd80; FUN_0045d020 refuses 2, 3, 5, 7 for an
## AI jet, and ECM damage 1 needs an ECM, which no AI jet carries yet). FUN_0044d760 sets the flag (and the flags
## it implies); the flight model reads them as the player's (engines, afterburner, fuel leak, hydraulics, total
## flight control: iaf_flight set_damage). The console text, lights and calls are the player's only.
func hit(ent: Dictionary) -> void:
	var p = ent.get("pilot")
	var d := float(ent.damage)
	if p == null or p.flight == null or d <= 0.0 or d >= 1.0:
		return
	var r: Array = DamageModel.pick_system(d, p.systems, p.twin, false, false, p.cut_out, _rand)
	p.cut_out = r[1]
	var n: int = r[0]
	if n == 0:
		return
	for f in DamageModel.SYSTEMS.get(n, {}).get("also", []):
		p.systems[f] = true
	p.systems[n] = true
	p.flight.set_damage(p.systems, p.twin)


## CRT rand(): 0..32767.
func _rand() -> int:
	return randi() & 0x7fff
