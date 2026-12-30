# The training range a mission names (`range`, modern-iaf/docs/data-formats.md §5.2; training.md §18.1): a child of
# sim_flight.gd. Once the ground under the jet has loaded it stands the range's targets on the ground (the bull at the
# circle's centre and the strafe row, convoys.gd `vehicle`) and, when the mission asks for its threats
# (`range_threats`), its SAM sites (air_defence.gd `spawn`). The positions are the compiled range's (sim.range: UTM
# 36N, the mission frame). The sites wait for the ground under them to load (_sites_grounded). They stand with their
# radars off and the range switches each on as the jet comes within its search reach and a half (_switch_on): the
# Tor's 10-minute duty cycle (docs/ai.md §15.1) then starts with the student's run, not with the take-off, so a pass
# flown as briefed meets the site radiating and gets a launch (training.md §16.13). A campaign day's S-300 network
# (`nets`: its search radar and post) stands with the sites and commands them all (air_defence.gd `spawn_net`). A
# launcher hunt's launchers (`tel`) are driven by Rust (IafTel, docs/ai.md §29): out of sight in the hide, out to the
# launch point, the set-up, the launch (the missile's boost drawn with its flame and smoke) and back. A campaign day's
# enemy patrol (`flights`: the Yak-130 pair over Tehran) is put in the air on its station as the jet nears, after the
# area's sites, and flown as an enemy pair on the area's network (ai_flights.gd `enemy_flight`, as Scramble's CAP).
extends Node

const AirDefence := preload("res://shared/ai/air_defence.gd")
const Convoys := preload("res://shared/ai/convoys.gd")
const DamageModel := preload("res://shared/mission/damage_model.gd")
const Gltf := preload("res://shared/util/gltf.gd")
## The range's entity ids: below the convoys' and the sites' counters' reach.
const FIRST_ID := -10000
## A launcher's missiles (inferred: the Emad's launcher reloads in its tunnel).
const TEL_ROUNDS := 2
## The Emad's diameter (m): its motor flame's size.
const EMAD_D := 1.25
## A patrol is put in the air when the jet comes this near its station (m; inferred: beyond its network's commit
## range, 90 km, and the patrol's fuel kept for the fight rather than spent orbiting through the jet's long transit).
const FLIGHTS_M := 200000.0

var host: Node  # terrain_view.gd
var spec := {}
var threats := false
## What was placed (tests): {targets [entities], sites [site records], nets [each network's parts], flights [each
## patrol's IafAi]}; {} before.
var placed := {}
## The sites still to place, once their ground has loaded (_sites_grounded).
var _sites_due := false
## The patrols still to put in the air, once the sites stand and the jet is near (_place_flights).
var _flights_due := false
## The placed sites' records still off, each waiting for the jet (_switch_on).
var _off := []
## The launchers' entities (each with its IafTel `tel`), and the runtime's time of their last step.
var _tels := []
var _tel_last := -1.0


func _init(h: Node, range_spec: Dictionary, with_threats: bool) -> void:
	host = h
	spec = range_spec
	threats = with_threats
	name = "Range"


func _ready() -> void:
	clear_ground(spec.get("targets", []))


func _exit_tree() -> void:
	IafScenery.set_clearings([])


## Keeps the town's buildings and trees off the ground of the campaign's own buildings (each target {unit, at,
## heading}; the record's `clear_m`), before the scenery there loads.
static func clear_ground(targets: Array) -> void:
	var rows := PackedFloat64Array()
	for t in targets:
		var size: Array = Settings.load_json("res://data/db/units/%s.json" % t.unit).get("clear_m", [])
		if not size.is_empty():
			rows.append_array([t.at[0], t.at[1], t.heading, size[0], size[1]])
	IafScenery.set_clearings(rows)


func _enter_tree() -> void:
	add_to_group("aim_points")


func _process(_delta: float) -> void:
	if placed.is_empty() and host.get("flight") != null and not host.waiting_for_ground and host.get("ai") != null:
		place()
	elif _sites_due and _sites_grounded():
		_place_sites()
	if _flights_due and not _sites_due and _flights_near():
		_place_flights()
	if not _off.is_empty():
		_switch_on()
	if not _tels.is_empty():
		_step_tels()


## Stands the range's targets and (with `threats`) its sites; placed's record.
func place() -> Dictionary:
	placed = {"targets": [], "sites": [], "nets": [], "flights": []}
	var side := 1 if int(host.runtime.player_entity().get("side", 2)) == 2 else 2
	var targets: Array = spec.get("targets", [])
	for i in targets.size():
		var t: Dictionary = targets[i]
		var at := _ground(t.at)
		var key := "range:%d" % (i + 1)
		var ent: Dictionary = Convoys.vehicle(host, String(t.unit), key, FIRST_ID - i, at, float(t.heading), side)
		ent.name = String(t.name)
		ent.cid = String(t.get("cid", ""))  # a campaign day's unit: its campaign id (campaign_day.gd)
		ent["stood_z"] = ent.world.z  # re-stood as the ground loads (terrain_view.gd _stand_ground_units)
		if t.has("tel"):
			ent.tel = IafTel.create(at, float(t.tel.out_s), TEL_ROUNDS, float(t.tel.toward))
			host.runtime._set_visible(ent, false)  # in its hide: unseen and out of reach
			ent.damageable = false
			_tels.append(ent)
		placed.targets.append(ent)
	_flights_due = not spec.get("flights", []).is_empty()
	_sites_due = threats and not spec.get("sites", []).is_empty()
	if _sites_due and _sites_grounded():
		_place_sites()
	print("range %s: %d targets" % [spec.get("id", ""), placed.targets.size()])
	return placed


## Whether the ground under every site has loaded: a site stands its parts and sights from the height it is spawned
## on, so it waits for that ground (the range lies 75 to 330 km from the home bases, beyond the first ground).
func _sites_grounded() -> bool:
	var points: Array = spec.get("sites", []).map(func(s): return s.at)
	for n in spec.get("nets", []):
		points += [n.radar, n.post]
	return points.all(func(p): return host.mission_ground(Vector3(p[0], p[1], 0.0)) != null)


func _place_sites() -> void:
	_sites_due = false
	var ad: Node = AirDefence.of(host)
	for s in spec.get("sites", []):
		var ents: Array = ad.spawn(String(s.kind), Vector3(s.at[0], s.at[1], 0.0), float(s.heading))
		if not ents.is_empty():
			var rec: Dictionary = ad.site_of(ents[0])
			rec.site.set_emcon("silent")
			rec.cid = String(s.get("cid", ""))  # a campaign day's site: its campaign id (campaign_day.gd)
			# The parts the war has destroyed stand as wrecks (sim.range.sites `lost`).
			rec.was = s.get("lost", []).map(func(i): return int(i))
			for i in rec.was:
				host.runtime.set_damage_level(ents[i], DamageModel.EXPLODED)
			placed.sites.append(rec)
			_off.append(rec)
	# A campaign day's S-300 network (sim.range.nets): its radar and post over every site placed (air_defence.gd).
	for n in spec.get("nets", []):
		var radar := Vector3(n.radar[0], n.radar[1], 0.0)
		placed.nets.append(ad.spawn_net(radar, Vector3(n.post[0], n.post[1], 0.0), placed.sites))
	print("range %s: %d sites" % [spec.get("id", ""), placed.sites.size()])


## The aim points of the sites the flight is sent against (spec.aim, campaign ids): each standing part's place, the
## track radar first (IafSite.aim_order). The player's GPS bombs and the AI's take them in turn (group "aim_points").
func aim_points() -> Array:
	var out := []
	for id in spec.get("aim", []):
		for rec in placed.get("sites", []):
			if rec.cid == String(id):
				var alive: Array = rec.ents.map(func(e): return int(e.state) < 3)
				for i in rec.site.aim_order(alive):
					out.append(rec.ents[i].world)
	return out


## Whether the jet is within FLIGHTS_M of a patrol's station.
func _flights_near() -> bool:
	var w: Vector3 = host.player_world()
	var near := func(f): return Vector2(w.x, w.y).distance_to(Vector2(f.station[0], f.station[1])) <= FLIGHTS_M
	return spec.get("flights", []).any(near)


## Puts each patrol in the air on its station and flies it as an enemy pair (ai_flights.gd `cap_pair`, as Scramble's
## CAP) on the area's first network, when it has one.
func _place_flights() -> void:
	_flights_due = false
	var net := {}
	if not placed.get("nets", []).is_empty():
		net = AirDefence.of(host).net_of(placed.nets[0][0])
	var at := func(p): return Vector3(p[0], p[1], p[2])
	for f in spec.get("flights", []):
		var pair: Array = host.ai.cap_pair(String(f.unit), f.jets.map(at), float(f.heading), at.call(f.station), net)
		if pair[1] != null:
			placed.flights.append(pair[1])
	print("range %s: %d patrols" % [spec.get("id", ""), placed.flights.size()])


## Each site still off switches its radars on once the jet is within one and a half times its search reach.
func _switch_on() -> void:
	var w: Vector3 = host.player_world()
	var now := float(host.runtime.now)
	for rec in _off.duplicate():
		var reach_m: float = 1500.0 * rec.parts.map(func(p): return float(p.get("reach_km", 0.0))).max()
		var at: Vector3 = rec.site.state(now).pos
		# A site with no search radar (reach 0) radiates at once: nothing to wait for.
		if reach_m <= 0.0 or Vector2(w.x, w.y).distance_to(Vector2(at.x, at.y)) <= reach_m:
			rec.site.set_emcon("radiate")
			_off.erase(rec)


## Each launcher one step on the runtime's clock: placed, shown or hidden, its boost drawn.
func _step_tels() -> void:
	var now := float(host.runtime.now)
	var dt := now - _tel_last if _tel_last >= 0.0 else 0.0
	_tel_last = now
	if host.frozen:
		return
	for ent in _tels:
		var alive := int(ent.state) < 3
		if not alive and not ent.has("tel_down"):
			ent.tel_down = true  # hit fatally: the runtime's destruction takes it where it stands
			ent.tel.down()
		var d: Dictionary = ent.tel.step(now, dt, host.mission_ground)
		_boost(ent, d.boost)
		if not alive:
			continue
		if bool(ent.visible) != bool(d.shown):
			host.runtime._set_visible(ent, d.shown)
			ent.damageable = d.shown
		ent.world = d.pos
		ent.vel = d.vel
		ent.heading = d.heading
		host.mission_entity_moved(ent)
		ent.node.rotation = Vector3(deg_to_rad(d.pitch), -deg_to_rad(d.heading), 0.0)
		pose_tel(ent.node, d)


## The launcher model's moving parts (tools/enemy_models/targets.py `emad_tel`, each turning on the hinge at its tail)
## at `d`'s angles (IafTel.step: erector, stand in degrees up; the missile rides on the stand while `loaded`).
static func pose_tel(node: Node3D, d: Dictionary) -> void:
	var parts := {"emad_erector": d.erector, "emad_stand": d.stand, "emad": d.stand if d.loaded else null}
	for k in parts:
		var p := node.find_child(k, true, false) as Node3D
		if p != null:
			p.visible = parts[k] != null
			if p.visible:
				p.rotation.x = deg_to_rad(parts[k])


## A launcher's missile in its boost (`b`: {pos, vel, age} or null): the Emad's model climbing, its flame and smoke
## (trails.gd MISSILE) behind it; gone after the boost.
func _boost(ent: Dictionary, b) -> void:
	var node: Node3D = ent.get("boost_node")
	if b == null:
		if node != null:
			node.queue_free()
			ent.erase("boost_node")
		return
	if node == null:
		var model = Gltf.model(Gltf.unit_path("EMAD"))
		node = Gltf.instance(model) if model != null else Node3D.new()
		host.add_child(node)
		ent.boost_node = node
	var v: Vector3 = b.vel
	node.position = host.world_to_scene(b.pos)
	if v.length() > 1.0:
		node.rotation = Vector3(atan2(v.z, Vector2(v.x, v.y).length()), -atan2(v.x, v.y), 0.0)
	if host.trails != null:
		host.trails.emit(["tel", ent.key], node.position + node.basis.z * 8.0, host.trails.MISSILE, EMAD_D)


## The point [x, y] on the ground (world).
func _ground(p: Array) -> Vector3:
	var g = host.mission_ground(Vector3(p[0], p[1], 0.0))
	return Vector3(p[0], p[1], float(g) if g != null else 0.0)
