# The training range a mission names (`range`, modern-iaf/docs/data-formats.md §5.2; training-plan.md §1): a child of
# sim_flight.gd. Once the ground under the jet has loaded it stands the range's hulks on the ground (the bull at the
# circle's centre and the strafe row, convoys.gd `vehicle`) and, when the mission asks for its threats
# (`range_threats`), its SAM sites (air_defence.gd `spawn`). The positions are the compiled range's (sim.range: UTM
# 36N, the mission frame). The sites wait for the ground under them to load (_sites_grounded). They stand with their
# radars off and the range switches each on as the jet comes within its search reach and a half (_switch_on): the
# Tor's 10-minute duty cycle (docs/ai.md §15.1) then starts with the student's run, not with the take-off, so a pass
# flown as briefed meets the site radiating and gets a launch (training.md §16.13). A campaign day's S-300 network
# (`nets`: its search radar and post) stands with the sites and commands them all (air_defence.gd `spawn_net`).
extends Node

const AirDefence := preload("res://shared/ai/air_defence.gd")
const Convoys := preload("res://shared/ai/convoys.gd")
## The range's entity ids: below the convoys' and the sites' counters' reach.
const FIRST_ID := -10000

var host: Node  # terrain_view.gd
var spec := {}
var threats := false
## What was placed (tests): {targets [entities], sites [site records], nets [each network's parts]}; {} before.
var placed := {}
var _next_ground := 0.0
## The sites still to place, once their ground has loaded (_sites_grounded).
var _sites_due := false
## The placed sites' records still off, each waiting for the jet (_switch_on).
var _off := []


func _init(h: Node, range_spec: Dictionary, with_threats: bool) -> void:
	host = h
	spec = range_spec
	threats = with_threats
	name = "Range"


func _process(_delta: float) -> void:
	if placed.is_empty() and host.get("flight") != null and not host.waiting_for_ground and host.get("ai") != null:
		place()
	elif _sites_due and _sites_grounded():
		_place_sites()
	elif not placed.is_empty() and float(host.runtime.now) >= _next_ground:
		# ponytail: the far ground's finer heights load as the jet nears; every 5 s re-stands the few hulks on them.
		_next_ground = float(host.runtime.now) + 5.0
		for ent in placed.targets:
			var g = host.mission_ground(ent.world)
			if int(ent.state) < 3 and g != null:  # no ground loaded there: the last height stands
				ent.world.z = float(g)
				host.mission_entity_moved(ent)
	if not _off.is_empty():
		_switch_on()


## Stands the range's targets and (with `threats`) its sites; placed's record.
func place() -> Dictionary:
	placed = {"targets": [], "sites": [], "nets": []}
	var side := 1 if int(host.runtime.player_entity().get("side", 2)) == 2 else 2
	var targets: Array = spec.get("targets", [])
	for i in targets.size():
		var t: Dictionary = targets[i]
		var at := _ground(t.at)
		var key := "range:%d" % (i + 1)
		var ent: Dictionary = Convoys.vehicle(host, String(t.unit), key, FIRST_ID - i, at, float(t.heading), side)
		ent.name = String(t.name)
		ent.cid = String(t.get("cid", ""))  # a campaign day's unit: its campaign id (campaign_day.gd)
		placed.targets.append(ent)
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
			placed.sites.append(rec)
			_off.append(rec)
	# A campaign day's S-300 network (sim.range.nets): its radar and post over every site placed (air_defence.gd).
	for n in spec.get("nets", []):
		var radar := Vector3(n.radar[0], n.radar[1], 0.0)
		placed.nets.append(ad.spawn_net(radar, Vector3(n.post[0], n.post[1], 0.0), placed.sites))
	print("range %s: %d sites" % [spec.get("id", ""), placed.sites.size()])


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


## The point [x, y] on the ground (world).
func _ground(p: Array) -> Vector3:
	var g = host.mission_ground(Vector3(p[0], p[1], 0.0))
	return Vector3(p[0], p[1], float(g) if g != null else 0.0)
