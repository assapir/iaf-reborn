# A raid on Israel flown as a mission (the prologue, The Great Drone Night: modern-iaf/docs/campaign-plan.md §13;
# docs/ai.md §28): a child of sim_flight.gd on a mission with a `raid` (its compiled sim.raid, world metres). The flow
# is Rust's (IafRaid over crates/iaf-ai/src/raid.rs): every TICK_S of the runtime's clock this node gives it the facts
# (the player's jet, #3, each threat's place or fate, the interceptors launched) and does what it answers: launches a
# salvo (drones.gd) or a ballistic missile (ballistic.gd), says a call (radio.gd), brings a threat down by the last
# layer (the existing damage path), sends the element (IafAi.awacs_free), and at the end logs the sortie with its
# debrief record (IafRaid.debrief, IafPilotLog) and ends the flight into the debrief. Once the ground is in it places
# Israel's batteries (air_defence.gd spawn_battery) and the Eitam on its station. A lost jet ends the raid with the
# flight (close). Leaving before either with the jet whole logs nothing (the campaign's rule: a quit is not flown). On
# a campaign CAP day (a CampaignDay sibling) the flow's end only keeps its record: campaign_day.gd ends the day with it.
extends Node

const AirDefence := preload("res://shared/ai/air_defence.gd")
const Ballistic := preload("res://shared/ai/ballistic.gd")
const DamageModel := preload("res://shared/mission/damage_model.gd")
const Drones := preload("res://shared/ai/drones.gd")
const Eitam := preload("res://shared/ai/eitam.gd")
## The flow's step, s of the runtime's clock (the air-defence picture is over its CPU budget: a slow step).
const TICK_S := 0.5
## On the ground below this speed the jet is stopped (kt).
const STOP_KT := 3.0

var host: Node  # terrain_view.gd
var spec := {}
var mission := ""
var plane := ""
## The flow (IafRaid), null before the ground is in.
var flow: RefCounted
## The threats by id: {id: entity}; a salvo's drone is added at its launch.
var threats := {}
## The salvos by wave (drones.gd's records), the batteries' parts by kind.
var salvos := {}
var batteries := {}
## The interceptors seen launched (instance ids).
var _launched := {}
## Every call said (template, args), for the tests.
var said: Array = []
## Where the sortie is logged (tests: a temporary database); "" the pilot's.
var db := ""
var sortie := 0
## The debrief record once the flow ended ({} before).
var result := {}
var _next := 0.0
var _placed := false


func _init(h: Node, raid_spec: Dictionary, mission_name: String, jet: String) -> void:
	host = h
	spec = raid_spec
	mission = mission_name
	plane = jet
	name = "Raid"


func _process(_delta: float) -> void:
	if host.get("flight") == null or host.waiting_for_ground or host.get("ai") == null or host.get("runtime") == null:
		return
	if not _placed:
		_placed = true
		_place()
	var now: float = host.runtime.now
	if flow != null and flow.ended() and host.get("cockpit") != null:
		host.cockpit.raid_zone = {}
	if now < _next or flow == null or flow.ended():
		return
	_next = now + TICK_S
	for a in flow.step(_facts(now)):
		_do(a)
	if host.get("cockpit") != null:
		host.cockpit.raid_zone = flow.zone()  # the moving map's ring and the DED's line (campaign-plan.md §16.7)


## The batteries, the Eitam and the flow, once.
func _place() -> void:
	var ad: Node = AirDefence.of(host)
	for b in spec.get("batteries", []):
		var at := _ground(_v(b.at))
		var areas: Array = b.areas.map(func(a): return [_ground(Vector3(a[0], a[1], 0)), float(a[2])])
		var ents: Array = ad.spawn_battery(String(b.kind), at, areas, float(b.heading))
		for e in ents:
			e.raid_system = String(b.kind)  # who brought a threat down (_by)
		batteries[String(b.kind)] = batteries.get(String(b.kind), []) + ents
	Eitam.of(host).place(_v(spec.station), _v(spec.home), host.player_world())
	var cs: String = host.radio.formation_name(host.runtime.player_entity()) + "_r"
	flow = IafRaid.create(JSON.stringify(spec), cs)
	print("raid: %d batteries, %d waves" % [spec.get("batteries", []).size(), spec.get("waves", []).size()])


func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]) if a.size() > 2 else 0.0)


## `p` on the ground where the terrain is loaded.
func _ground(p: Vector3) -> Vector3:
	var g = host.mission_ground(p)
	return Vector3(p.x, p.y, float(g)) if g != null else p


func _facts(now: float) -> Dictionary:
	var st: Dictionary = host.flight.state()
	var on_ground := bool(st.get("on_ground", true))
	var f := {
		"now": now,
		"player": host.player_world(),
		"on_ground": on_ground,
		"stopped": on_ground and float(st.get("speed_kt", 0.0)) < STOP_KT,
		"lost": host.jet_lost(),
		"interceptors": _interceptors(),
		"threats": [],
	}
	var three = _member(3)
	if three != null:
		f.element = host.ai.world_of(three)
	for w in salvos:
		var ents: Array = salvos[w].ents
		for i in ents.size():
			if ents[i] != null:
				threats[int(w) * 100 + i] = ents[i]
	for id in threats:
		var e: Dictionary = threats[id]
		if int(e.get("state", 0)) >= 3:
			var k: Dictionary = e.get("killer", {})
			if not k.is_empty():
				f.threats.append({"id": id, "by": _by(k)})
			elif e.has("raid_by"):  # brought down by the flow with no battery of its own: the allies
				f.threats.append({"id": id, "by": String(e.raid_by)})
			else:
				f.threats.append({"id": id, "gone": true})
		else:
			f.threats.append({"id": id, "pos": e.world})
	return f


## Member `n` of the player's flight when it is an AI jet still flying, else null.
func _member(n: int) -> Variant:
	for m in host.ai.flight_members():
		var e: Dictionary = m[1]
		if int(m[0]) == n and not e.get("player", false) and int(e.get("state", 0)) < 3:
			return e
	return null


## Who brought a threat down: you, the flight, a battery's kind, "" another.
func _by(k: Dictionary) -> String:
	if k.get("player", false):
		return "you"
	if host.ai.wingman(k):
		return "flight"
	return String(k.get("raid_system", ""))


## The interceptors our batteries have launched (their missiles launched straight up, combat.gd _release; an enemy
## site's too, not counted).
func _interceptors() -> int:
	var side: int = host.runtime.player_entity().get("side", 2)
	for m in host.weapons.missiles:
		var o: Dictionary = m.get_meta("owner", {}) if is_instance_valid(m) else {}
		if o.get("vertical", false) and int(o.get("side", 0)) == side:
			_launched[m.get_instance_id()] = true
	return _launched.size()


func _do(a: Dictionary) -> void:
	match String(a.do):
		"salvo":
			var w: Dictionary = spec.waves[int(a.wave)]
			var route: Array = w.route.map(func(p): return _v(p))
			salvos[int(a.wave)] = Drones.of(host).spawn(
				route, int(w.get("live", w.count)), 0.0, float(w.interval_s), -1, String(w.unit)
			)
		"ballistic":
			var w: Dictionary = spec.waves[int(a.wave)]
			var aim := _ground(_v(w.aims[int(a.i)]))
			var arc: float = IafBallistic.create(String(w.unit), aim, float(w.from_deg)).flight()
			var ahead := maxf(arc - float(w.show_s), 0.0)
			var b: Dictionary = Ballistic.of(host).spawn(String(w.unit), aim, float(w.from_deg), ahead)
			if not b.is_empty():
				threats[int(a.wave) * 100 + int(a.i)] = b.ent
		"say":
			said.append([String(a.template), Array(a.args)])
			host.radio.say(String(a.template), Array(a.args))
		"down":
			var e = threats.get(int(a.id))
			if e is Dictionary and int(e.get("state", 0)) < 3:
				e.raid_by = String(a.by)
				var src: Array = batteries.get(String(a.by), [])
				host.runtime.set_damage_level(e, DamageModel.EXPLODED, src[0] if not src.is_empty() else {}, "missile")
		"element":
			host.ai.flight_ai.awacs_free(host.runtime.now, 5, host.world_to_scene(a.at))
		"end":
			finish()


## The flow's end: its record, then the flight ends into the debrief. On a campaign CAP day the day's node resolves the
## war, logs the sortie and ends the flight.
func finish() -> void:
	close()
	if get_parent().get_node_or_null("CampaignDay") == null:
		host.mission_over(true)


## The debrief record logged with the sortie, once; before the flow's end (the jet lost: sim_flight.gd close_records)
## with the last facts, what is open resolved by numbers.
func close() -> void:
	if not result.is_empty() or flow == null:
		return
	if not flow.ended():
		flow.step(_facts(host.runtime.now))
		flow.end_now()
	var path := ""
	if host.get("_log") != null:
		host._log.flush()
		path = ProjectSettings.globalize_path(host._log.get_path_absolute())
	# The flight's jets at the end, the player's first: lost, and the height above the ground (IafRaid.debrief).
	var jets := [_jet(host.player_world(), host.jet_lost())]
	for m in host.ai.flight_members():
		var e: Dictionary = m[1]
		if not e.get("player", false):
			jets.append(_jet(host.ai.world_of(e), int(e.get("state", 0)) >= 3))
	var d = JSON.parse_string(flow.debrief(path, JSON.stringify(jets)))
	if not d is Dictionary:
		push_warning("raid: no debrief")
		result = {"error": true}
		return
	(
		d
		. merge(
			{
				"mission": mission,
				"items": [],
				"flight": path,
				"date": Time.get_datetime_string_from_system(),
				"elapsed_s": snappedf(float(host._sim_time), 0.1),
				"plane": plane,
			}
		)
	)
	result = d
	if get_parent().get_node_or_null("CampaignDay") != null:
		return  # a campaign CAP day's raid: the day's node logs the sortie
	sortie = IafPilotLog.log_sortie(
		db if db != "" else Settings.records_db(), Settings.pilot(), int(host.mission_id), JSON.stringify(d)
	)
	Settings.flown_sortie = sortie
	print("raid %s: %s, %d passed" % [mission, "PASS" if d.pass else "FAIL", int(d.passed)])


## A jet's facts for the debrief: lost, and its height above the ground (none off the loaded ground).
func _jet(w: Vector3, lost: bool) -> Dictionary:
	var g = host.mission_ground(w)
	return {"lost": lost} if g == null else {"lost": lost, "agl_m": w.z - float(g)}
