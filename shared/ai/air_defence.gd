## Modern IAF's air-defence sites (docs/ai.md §15): an S-300PMU-2 battery, a Tor-M1, a ZSU-23-4 and shoulder-fired
## teams (a Strela-2M, an Igla; §15.8), each run by the Rust site (IafSite, crates/iaf-ai/src/site.rs). A dev / test
## hook: no mission places one yet. Each part is a mission entity ("ad:N") with its model (Gltf.UNITS), and each
## firing part a combat.gd unit without a brain, so the launches go through combat.gd's release (each site's own
## missile on the physical model, IafSite.missile; the ZSU's rounds the 20 mm's record standing in) and the locks
## through its on_lock (the RWR, an AI jet's brain). Sites may join a network
## (IafNet, crates/iaf-ai/src/net.rs, docs/ai.md §15.5): its search radar cues their track radars.
## Israel's batteries (`spawn_battery`, docs/ai.md §27) are sites on the player's side: they launch straight up at the
## threats aimed into their defended areas (drones.gd, ballistic.gd), one layer leaving to the others what they already
## fly at.
extends Node

const MissionRuntime := preload("res://shared/mission/mission_runtime.gd")
const BaseFurniture := preload("res://shared/terrain/base_furniture.gd")
const Missile := preload("res://shared/weapons/missile.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const WARM := preload("res://shared/ai/warm.gdshader")

## The decision tick (s): the site tests line of sight only then (docs/ai.md §15.3).
const TICK := 0.5
## The gun's stand-in record: the existing rounds as they are (the 23 mm's record is a draft, threats.md §7).
const GUN_RECORD := "20 MM"
## Every part's strength and spawn radius (threats.md §7.3: the vehicles held at 300).
const STRENGTH := 300.0
const RADIUS := 8.0
## A shoulder-fired team's (threats.md §7.3: one 20 mm hit; a person with a launcher, inferred).
const TEAM_STRENGTH := 100.0
const TEAM_RADIUS := 1.0
## Its model's moves (tools/enemy_models/manpads.py; docs/ai.md §15.4): the launcher's rise at rest and at the most, the
## rises of the gunner's shape keys (deg), the time from a launch to the second round in the tube (s, inferred; the
## site holds the next shot at least 20 s).
const TEAM_REST := 5.0
const TEAM_RISE := 65.0
const TEAM_MID := 35.0
const TEAM_RELOAD := 15.0
## A site's missile record: a team's on the AIM-9M's record, type 620 (a heat SAM: the RWR does not hear its launch,
## rwr.rs ir_guided); a radar site's on the AIM-120's, type 630 (a radar SAM: chaff and the jammer act on it,
## docs/real-weapons.md §2.3, §2.6); its own warhead and motion, an id above every other record's.
const IR_BASE := "AIM-9M"
const IR_TYPE := 620
const SAM_BASE := "AIM-120"
const SAM_TYPE := 630
const IR_ID := 1900
## The Tor's moving parts (its model's nodes, tools/enemy_models/convert.py PARTS; docs/ai.md §15.4): the search
## radar's turn while it searches (deg/s: the model's own Scan animation, a turn in 3 s; the real rate open), the
## turret's and the tracking radar's slew onto the track (deg/s, inferred), a cell cover's opening about its x (deg:
## the model's Launch animation) over 2 s, held open this long after a launch (s: the animation's hold).
const SEARCH_TURN := 120.0
const LAY_RATE := 60.0
const COVER_OPEN := -146.1
const COVER_S := 4.0
## The search radars' antennas (the node `antenna` of our models, tools/enemy_models/radars.py; docs/ai.md §15.4): one
## turn in this many seconds while the radar radiates (the 30N6E2's, a track radar's, lays on its track at LAY_RATE).
## The 64N6E2's 12 s: its sweep (iaf_ai::net SCAN); the 96L6E's 6 s: its update in the lowest beams (inferred).
const ANTENNA_TURN := {"64N6E2 RADAR": 12.0, "96L6E RADAR": 6.0}
## The stand-ins' array faces and missile canisters.
const FACE := Color(0.2, 0.22, 0.2)
const CANISTER := Color(0.42, 0.45, 0.31)

var host: Node  # terrain_view.gd
var cb: Node  # combat.gd
## Each site: {site (IafSite), parts (its part records), ents (their entities), units (each firing part's combat.gd
## unit, null for a radar), team (a shoulder-fired team's moving parts, `_team_rig`),
## track (the part whose radar locks), locked {target key: true}, flying [[missile, target
## key]], gun {part, key, left, next, err (the laying error)}: the burst firing, cued {target key: true}: the
## network's cues (EMCON cue), next (the next tick), rig (the moving parts, `_rig`), searching (its search radar on),
## aim (the key of its first track, "" none), open_until (its cell covers open until then), friendly (one of Israel's
## batteries), range (its missile's launch envelope, Vector2 max, min m: a battery's)}.
var sites: Array = []
## Each network: {net (IafNet), gci (IafGci: its vector for the enemy fighters, ai_flights.gd enemy_flight), ents [the
## 64N6E2, the 54K6E2], sites (its members' site records), next (the next tick)}.
var nets: Array = []
var _n := 0
## The CPU time of its frames (µs, modern-iaf/docs/ai-plan.md X5, K12); a test resets it.
var cost_us := 0
## While a step runs: `jets` by side, made once and shared by its readers (none changes it).
var _jets = null
## While a step runs: the interceptors any layered battery flies at each threat (`_targets`), counted once.
var _layer_air = null
## While a step runs: the jets by side as one IafTargets each, parsed once for every battery.
var _sets = null
## The sites' ticks of a frame run on a thread and are applied at the start of the next frame's step (campaign-plan.md
## §16.6): `_due` the site records handed over and their decision time.
var _worker := IafSiteWorker.new()
var _due := []
var _due_at := 0.0


## The sites of the flight `h` (terrain_view.gd), made on first use.
static func of(h: Node) -> Node:
	var n: Node = h.ai.get_node_or_null("AirDefence")
	if n == null:
		n = load("res://shared/ai/air_defence.gd").new()
		n.name = "AirDefence"
		n.host = h
		n.cb = h.ai.combat
		h.ai.add_child(n)
	return n


## A site of `kind` (s300, tor, zsu, strela, igla) centred at `pos` (world), facing `heading` (degrees), with its
## alternate positions (world); its parts' entities, [] for an unknown kind. `side` −1: the player's enemy. `mast`:
## the S-300's track radar on its 40V6M tower (IafSite set_mast: its antenna at 25 m), drawn as the tower.
func spawn(kind: String, pos: Vector3, heading := 0.0, alternates := [], side := -1, mast := false) -> Array:
	var site = IafSite.create(kind, pos, heading, alternates)
	if site == null:
		return []
	site.set_mast(mast)
	site.set_skill(Settings.enemy_skill())  # the crew's: the pilot's pick (docs/ai.md §17)
	return _add(site, heading, _side(side), mast)


## One of Israel's batteries (arrow3, arrow2, davids_sling, iron_dome; docs/ai.md §27) centred at `pos` (world), facing
## `heading` (degrees), on the player's side, defending `areas` ([[centre (world), radius m], …]: it engages only a
## threat aimed inside one); its parts' entities, [] for an unknown kind or no area.
func spawn_battery(kind: String, pos: Vector3, areas: Array, heading := 0.0) -> Array:
	var site = IafSite.create(kind, pos, heading, [])
	if site == null or areas.is_empty():
		return []
	site.set_defended(areas)
	return _add(site, heading, int(host.runtime.player_entity().get("side", 2)), false, true)


func _add(site, heading: float, side: int, mast: bool, friendly := false) -> Array:
	var rt: Node = host.runtime
	var s := {
		"site": site,
		"parts": site.parts(),
		"ents": [],
		"units": [],
		"track": 0,
		"locked": {},
		"flying": [],
		"gun": {},
		"cued": {},
		"next": float(rt.now),
		"searching": false,
		"aim": "",
		"open_until": -INF,
		"friendly": friendly,
	}
	var at: Array = site.positions(host.mission_ground)
	var ir: Dictionary = site.missile()
	var record := _site_record(ir) if not ir.is_empty() else _record(GUN_RECORD)
	if friendly:
		s.range = ir.range
	var own := Gltf.unit_path(String(ir.get("name", "")))
	if own != "":  # the missile drawn as its own model (Gltf.UNITS)
		record.model_path = own
		record.detailed = false
	for i in s.parts.size():
		var p: Dictionary = s.parts[i]
		var tower: bool = mast and p.track and not p.search
		var look := " MAST" if tower else ""
		if p.track and ir.get("name") == "TAMIR":  # Iron Dome's own radar (Gltf.UNITS)
			look = " TAMIR"
		var ent := _part(p, at[i], heading, side, look, bool(ir.get("ir", false)))
		if ir.get("vertical", false):
			ent.vertical = true  # its launch straight up (combat.gd _release)
		s.units.append(cb.add_ground_unit(ent, record) if int(p.rounds) > 0 and not record.is_empty() else null)
		s.ents.append(ent)
	s.track = maxi(0, s.parts.map(func(p): return p.track).find(true))
	s["rig"] = _rig(s.ents)
	s["team"] = _team_rig(s.ents[0])
	sites.append(s)
	return s.ents


## An 83M6E2 network over the site records `members` (site_of): its 64N6E2 search radar at `radar_pos` and its 54K6E2
## command post at `post_pos` (world, on the ground), facing `heading`. Its two entities; while both stand, the sites
## run on its cues with their own search radars off; losing either leaves them autonomous (their own EMCON).
func spawn_net(radar_pos: Vector3, post_pos: Vector3, members: Array, heading := 0.0, side := -1) -> Array:
	var on_ground := func(v: Vector3):
		var g = host.mission_ground(v)
		return Vector3(v.x, v.y, float(g) if g != null else v.z)
	var at := [on_ground.call(radar_pos), on_ground.call(post_pos)]
	var parts: Array = IafNet.parts()
	side = _side(side)
	var ents := []
	for i in parts.size():
		ents.append(_part(parts[i], at[i], heading, side))
	var n := {"net": IafNet.create(at[0]), "gci": IafGci.create(at[0]), "ents": ents, "sites": members}
	n["next"] = float(host.runtime.now)
	nets.append(n)
	return ents


## The network whose 64N6E2 or 54K6E2 is `ent`, {} none (an enemy flight's ground control).
func net_of(ent: Dictionary) -> Dictionary:
	for n in nets:
		if n.ents.any(func(e): return is_same(e, ent)):
			return n
	return {}


## The side −1 stands for: the player's enemy.
func _side(side: int) -> int:
	if side >= 0:
		return side
	return 1 if int(host.runtime.player_entity().get("side", 2)) == 2 else 2


## Part `p` ({name, klass, type_code, reach_km}) as a mission entity ("ad:N") at `at` (world) with its model or
## stand-in shape (its name and `look`'s suffix: " MAST" for the tower).
## `team`: a shoulder-fired team (its strength and size; the gunner aims the launch at the target, combat.gd _release).
func _part(p: Dictionary, at: Vector3, heading: float, side: int, look := "", team := false) -> Dictionary:
	var rt: Node = host.runtime
	_n += 1
	var e := {"0x1e": -_n, "0x2bc": p.name, "0x2e4": at.x, "0x2ee": at.y, "0x2f8": at.z}
	e.merge({"0x2d0": side, "0x302": heading})
	var ent := MissionRuntime.entity(e, "ad:%d" % _n, -1, false)
	var obj := {
		"0x5aa": p.klass,
		"0x5b4": p.type_code,
		"0x56e": TEAM_STRENGTH if team else STRENGTH,
		"0x564": TEAM_RADIUS if team else RADIUS,
		"0x58c": 1,
		"0x514": String(p.name),  # the combat logbook's type: the part's name
	}
	if float(p.reach_km) > 0.0:
		obj.radar_km = p.reach_km  # the RWR hears the radar to its reach (player_weapons.gd _rwr_search)
	MissionRuntime._init_damage(ent, obj)
	if team:
		ent.shoulder = true
	ent.node = _shape(String(p.name) + look)
	if team:  # placed and turned by the entity, the men inside free to turn to the jet
		var men: Node3D = ent.node
		ent.node = Node3D.new()
		ent.node.add_child(men)
	var antenna: Node3D = ent.node.find_child("antenna", true, false)
	if antenna != null:
		ent["antenna"] = [antenna, TAU / float(ANTENNA_TURN[p.name]) if ANTENNA_TURN.has(p.name) else 0.0]
	host.add_child(ent.node)
	rt.entities[ent.key] = ent
	host.mission_entity_moved(ent)
	ent.node.rotation.y = -deg_to_rad(heading)
	return ent


## The site record a part of it belongs to, {} for none.
func site_of(ent: Dictionary) -> Dictionary:
	for s in sites:
		if s.ents.has(ent):
			return s
	return {}


## A site's missile record from IafSite.missile {name, generation, ir, kg, power, radius, motion}: the AIM-9M's record
## (a team's) or the AIM-120's (a radar site's), its drag, with the site's warhead, physical missile,
## seeker and own model (`_add`); made once per name.
func _site_record(ir: Dictionary) -> Dictionary:
	var have := _record(String(ir.name))
	if not have.is_empty():
		return have
	var base := _record(IR_BASE if ir.ir else SAM_BASE)
	if base.is_empty():
		return {}
	var w := base.duplicate(true)
	var m: Dictionary = cb._db.motion_for(int(base.type), int(base.generation)).duplicate()
	m.merge(ir.motion, true)
	w.motion = m
	# The base's own seeker, lock and loft figures go: the site's seeker cone is its generation's (sight.rs cone_deg).
	for k in w.keys().filter(func(k): return String(k) == "real" or String(k).begins_with("real_")):
		w.erase(k)
	w.id = IR_ID + cb._db.weapons.size()
	w.name = String(ir.name)
	w.type = IR_TYPE if ir.ir else SAM_TYPE
	w.generation = int(ir.generation)
	w.weight_lb = roundf(float(ir.kg) / 0.45359)
	w.power = float(ir.power)
	w.radius = float(ir.radius)
	cb._db.weapons[w.id] = w
	return w


func _record(name: String) -> Dictionary:
	for w in cb._db.weapons.values():
		if w.name == name:
			return w
	return {}


## A child of ai_flights.gd: it runs after every jet's step of the frame, so it reads them all at one instant (as
## `_step_flight_ai`), on the runtime's clock.
func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_jets = {}
	_sets = {}
	_step(delta)
	_jets = null
	_sets = null
	_layer_air = null
	cost_us += Time.get_ticks_usec() - t0


## The ticks still on the thread are finished when the sites leave (a scene's exit, the quit).
func _exit_tree() -> void:
	_worker.finish()
	_due = []


func _step(delta: float) -> void:
	if host.frozen or host.waiting_for_ground or host.weapons == null:
		return
	var now: float = host.runtime.now
	# The decisions of the last frame's ticks, in its order, before anything reads the sites again: the same inputs
	# give the same decisions, one frame late, however long the thread took.
	var outs: Array = _worker.finish()
	for i in mini(outs.size(), _due.size()):  # (a batch whose tick failed is dropped, IafSiteWorker)
		_apply(_due[i], outs[i], _due_at)
	_due = []
	for n in nets:
		if now >= n.next:
			n.next = now + TICK
			_net_tick(n, now)
		_turn(n.ents, delta)
	var jobs := []
	for s in sites:
		_fire_gun(s, now)
		if now >= s.next:
			s.next = now + TICK
			jobs.append(_job(s))
			_due.append(s)
		_animate(s, delta, now)
		_animate_team(s, delta, now)
		_turn(s.ents, delta, s.aim)
	if not jobs.is_empty():
		_due_at = now
		_worker.start(now, jobs, host.mission_ground)


## The network's decision: its sites' cues (their `cued`, read at their next tick). Its radar radiates while it
## stands; the post emits nothing the RWR hears.
func _net_tick(n: Dictionary, now: float) -> void:
	var up: Array = n.ents.map(func(e): return int(e.state) < 3)
	var members: Array = n.sites.map(
		func(s): return [s.site, s.ents.map(func(e): return int(e.state) < 3), _targets(s)]
	)
	# The tracks shared over the network (TC 7-100.2 §11-15): its fighters' radar contacts (ai_flights.gd, this tick
	# or the last) cue the sites; the GCI also takes the sites' own tracks.
	var fighters := PackedStringArray()
	var contacts: Dictionary = n.get("contacts", {})
	for key in contacts.keys():
		if now - float(contacts[key]) <= 2.0 * TICK:
			fighters.append(key)
		else:
			contacts.erase(key)
	var shared := fighters.duplicate()
	for s in n.sites:
		for key in s.locked.keys():
			if not shared.has(key):
				shared.append(key)
	n.net.set_shared(fighters)
	n.gci.set_shared(shared)
	var cues: Array = n.net.tick(now, up[0], up[1], members, host.mission_ground)
	n.gci.tick(now, up[0] and up[1], _jet_set(n.ents[0].side), host.mission_ground)
	for i in n.sites.size():
		n.sites[i].cued = {}
		for key in cues[i]:
			n.sites[i].cued[key] = true
	n.ents[0].radiating = up[0]
	n.ents[1].radiating = false


## One decision's inputs for the thread (IafSiteWorker.start): the site, its parts alive, its targets, and whether it is
## one of Israel's layered batteries.
func _job(s: Dictionary) -> Array:
	s.flying = s.flying.filter(func(f): return f[0] in host.weapons.missiles)
	# A part hit fatally stays at state 3 (damage.md §3): out of action, as combat.gd takes it.
	var alive: Array = s.ents.map(func(e): return int(e.state) < 3)
	return [s.site, alive, _targets(s), s.friendly]


## One decision made at `now`: the parts move, radiate and lock as the site says; its launches and bursts go out.
func _apply(s: Dictionary, out: Dictionary, now: float) -> void:
	var alive: Array = s.ents.map(func(e): return int(e.state) < 3)
	for i in s.ents.size():
		var e: Dictionary = s.ents[i]
		# The RWR's search list takes a radar only while it radiates (player_weapons.gd _rwr_search).
		e.radiating = (s.parts[i].search and out.search) or (s.parts[i].track and out.track)
		var p: Vector3 = out.parts[i]
		if e.get("vel") != Vector3.ZERO:
			e.vel = Vector3.ZERO
			host.runtime.moved(e)
		if alive[i] and Vector2(p.x, p.y).distance_to(Vector2(e.world.x, e.world.y)) > 0.01:
			e.vel = (p - e.world) / TICK
			e.world = p
			e.heading = out.heading
			host.mission_entity_moved(e)
			e.node.rotation.y = -deg_to_rad(float(out.heading))
	# Each track a lock from the track radar.
	var radar: Dictionary = s.ents[s.track]
	for key in s.locked.keys():
		if not key in out.tracks:
			_lock(s, radar, key, false)
	for key in out.tracks:
		if not s.locked.has(key):
			_lock(s, radar, key, true)
	# Its missiles in the air lose their guidance with the track radar destroyed (IafSite.guides).
	if not s.flying.is_empty() and not s.site.guides(alive):
		for f in s.flying:
			f[0].guidance_off = true
	s.searching = out.search
	s.aim = String(out.tracks[0]) if not out.tracks.is_empty() else ""
	if not s.team.is_empty():
		s.aim = String(out.get("sighted", ""))  # held by eye
	for l in out.launches:
		_launch(s, int(l[0]), String(l[1]))
	for b in out.bursts:
		s.gun = {"part": int(b[0]), "key": String(b[1]), "left": int(b[2]), "next": now, "err": b[3]}


func _lock(s: Dictionary, radar: Dictionary, key: String, on: bool) -> void:
	if on:
		s.locked[key] = true
	else:
		s.locked.erase(key)
	cb.on_lock(radar, host.runtime.entities.get(key, {}), on)


## A missile from launcher `part` at `key` through combat.gd's release; a launch it could not make (no sight from the
## launcher, the target gone) gives its round back.
func _launch(s: Dictionary, part: int, key: String) -> void:
	var rt: Node = host.runtime
	var u = s.units[part]
	var t: Dictionary = rt.entities.get(key, {})
	if u == null or t.is_empty() or int(u.ent.state) >= 3:
		s.site.refund(part, key)
		return
	# The launcher turns to the target: the release's attitude is the launcher's heading pitched at it (the part
	# angle +θ to the left of the hull).
	var d: Vector3 = rt._world_of(t) - rt._world_of(u.ent)
	if not u.ent.has("parts"):
		u.ent.parts = {}
	u.ent.parts["launcher"] = wrapf(float(u.ent.heading) - rad_to_deg(atan2(d.x, d.y)), -180.0, 180.0)
	# The site counts its own missiles in the air (IafSite), not combat.gd's one per unit.
	u.missile = null
	cb._release(u, t, rt._world_of(t), rt.now, false)
	if u.missile == null:
		s.site.refund(part, key)
	else:
		s.flying.append([u.missile, key])
		s.open_until = rt.now + COVER_S
		if not s.team.is_empty():
			s.team.shots += 1
			s.team.loaded_at = rt.now + TEAM_RELOAD


## The site's moving parts: the first part whose model has a turret (the Tor's), {part, turret, search, dish, covers,
## rest (the covers' rest bases), open (0 shut .. 1 open)}; {} for a site drawn without them.
func _rig(ents: Array) -> Dictionary:
	for i in ents.size():
		var t: Node3D = ents[i].node.find_child("turret", true, false)
		if t == null:
			continue
		var covers := ["cover_l", "cover_r"].map(func(n): return t.find_child(n, true, false))
		return {
			"part": i,
			"turret": t,
			"search": t.find_child("search_radar", true, false),
			"dish": t.find_child("tracking_radar", true, false),
			"covers": covers,
			"rest": covers.map(func(c): return c.basis),
			"open": 0.0
		}
	return {}


## The moving parts by the site's state: the search radar turns while it searches; the turret and the tracking radar
## lay on its first track (back to the rest without one); the cell covers open at a launch. A part out of action stops.
func _animate(s: Dictionary, delta: float, now: float) -> void:
	var a: Dictionary = s.rig
	if a.is_empty() or int(s.ents[a.part].state) >= 3:
		return
	var e: Dictionary = s.ents[a.part]
	if s.searching:
		a.search.rotation.y = wrapf(a.search.rotation.y - deg_to_rad(SEARCH_TURN) * delta, -PI, PI)
	var yaw := _yaw(e, s.aim)
	var elev := clampf(_elevation(e, s.aim), 0.0, deg_to_rad(80.0))
	var step := deg_to_rad(LAY_RATE) * delta
	a.turret.rotation.y = rotate_toward(a.turret.rotation.y, yaw, step)
	a.dish.rotation.x = move_toward(a.dish.rotation.x, elev, step)
	a.open = move_toward(a.open, 1.0 if now < s.open_until else 0.0, delta / 2.0)
	for i in a.covers.size():
		a.covers[i].basis = a.rest[i] * Basis(Vector3.RIGHT, deg_to_rad(COVER_OPEN) * a.open)


## A shoulder-fired team's moving parts: {men (the whole team, turned to the jet), gunner, launcher, round (the missile
## in the tube's mouth), caps (the spare tube's covers), rise (the launcher's, deg), shots (its launches), loaded_at
## (the second round in the tube)}; {} for a part drawn without them.
func _team_rig(ent: Dictionary) -> Dictionary:
	var gunner: Node3D = ent.node.find_child("gunner", true, false)
	if gunner == null:
		return {}
	var a := {"gunner": gunner, "rise": TEAM_REST, "shots": 0, "loaded_at": INF}
	a["men"] = gunner.get_parent()
	for n in [["launcher", "launcher"], ["round", "round"], ["caps", "spare_caps"]]:
		a[n[0]] = ent.node.find_child(n[1], true, false)
	var warm := ShaderMaterial.new()
	warm.shader = WARM
	for man: MeshInstance3D in [gunner, ent.node.find_child("mate", true, false)]:
		man.material_overlay = warm
	return a


## A team by the site's state: it faces its track, the gunner raising the launcher at the jet (level without one); the
## tube is empty after a launch until the second man's round is in it. A team out of action stops.
func _animate_team(s: Dictionary, delta: float, now: float) -> void:
	var a: Dictionary = s.team
	var e: Dictionary = s.ents[0]
	if a.is_empty() or int(e.state) >= 3:
		return
	var step := LAY_RATE * delta
	var rise := TEAM_REST
	if s.aim != "":
		rise = clampf(rad_to_deg(_elevation(e, s.aim)), TEAM_REST, TEAM_RISE)
	a.men.rotation.y = rotate_toward(a.men.rotation.y, _yaw(e, s.aim), deg_to_rad(step))
	a.rise = move_toward(a.rise, rise, step)
	a.launcher.rotation.x = deg_to_rad(a.rise - TEAM_REST)
	var low := clampf((a.rise - TEAM_REST) / (TEAM_MID - TEAM_REST), 0.0, 1.0)
	var high := clampf((a.rise - TEAM_MID) / (TEAM_RISE - TEAM_MID), 0.0, 1.0)
	a.gunner.set("blend_shapes/aim_35", low * (1.0 - high))
	a.gunner.set("blend_shapes/aim_65", high)
	var reloaded: bool = a.shots == 1 and now >= a.loaded_at
	a.round.visible = a.shots == 0 or reloaded
	a.caps.visible = a.shots == 0 or a.shots == 1 and not reloaded


## The radars' antennas: a search radar's turns while it radiates (the site's search, the network's radar standing);
## a track radar's lays on the site's first track `aim`, back to the nose without one; one out of action stops where
## it is.
func _turn(ents: Array, delta: float, aim := "") -> void:
	for e in ents:
		if not e.has("antenna") or int(e.state) >= 3:
			continue
		var a: Node3D = e.antenna[0]
		if float(e.antenna[1]) > 0.0:
			if e.get("radiating", false):
				a.rotation.y = wrapf(a.rotation.y - float(e.antenna[1]) * delta, -PI, PI)
		else:
			a.rotation.y = rotate_toward(a.rotation.y, _yaw(e, aim), deg_to_rad(LAY_RATE) * delta)


## The turn about up from part `e`'s nose to the jet `key` (radians, anticlockwise; 0 for none).
func _yaw(e: Dictionary, key: String) -> float:
	var t: Dictionary = host.runtime.entities.get(key, {})
	if t.is_empty():
		return 0.0
	var d: Vector3 = host.runtime._world_of(t) - host.runtime._world_of(e)
	# Clockwise of the hull's nose is a negative turn about up (Godot's y).
	return -deg_to_rad(wrapf(rad_to_deg(atan2(d.x, d.y)) - float(e.heading), -180.0, 180.0))


## The angle up from part `e` to the jet `key` (radians; 0 for none).
func _elevation(e: Dictionary, key: String) -> float:
	var t: Dictionary = host.runtime.entities.get(key, {})
	if t.is_empty():
		return 0.0
	var d: Vector3 = host.runtime._world_of(t) - host.runtime._world_of(e)
	return atan2(d.z, Vector2(d.x, d.y).length())


## The burst's rounds, one per combat.gd GUN_PERIOD, through the fire tick's aim (off by the crew's laying error) and
## release.
func _fire_gun(s: Dictionary, now: float) -> void:
	var g: Dictionary = s.gun
	var u = s.units[g.part] if not g.is_empty() else null
	while u != null and int(u.ent.state) < 3 and g.left > 0 and now >= g.next:
		g.next += cb.GUN_PERIOD
		g.left -= 1
		cb.fire_at(u, host.runtime.entities.get(g.key, {}), now, false, g.err)


## The bay doors of AI jet `e` open to the radars at `now` (IafAi.bays_open), its last bay release by combat.gd.
static func _bays(e: Dictionary, now: float) -> bool:
	return e.has("bay_release") and ClassDB.class_call_static("IafAi", "bays_open", float(e.bay_release), now)


## The jets hostile to `side`, alive: the player and the AI aircraft, each with what a radar sees of it (its own
## `rcs` (the Eitam's, the drones'), else its definition's, the bays, the external stores; its jammer's burn-through
## share while it jams, docs/ai.md §15.6; its afterburner lit, for an infrared seeker, §15.8): {id, pos, vel, nose, rcs,
## bays, stores, jam, ab, ent}.
func jets(side: int) -> Array:
	if _jets != null and _jets.has(side):
		return _jets[side]
	var rt: Node = host.runtime
	var w: Node = host.weapons
	var out := []
	for e in rt.entities.values():
		if e.side == side or int(e.state) >= 4 or not (e.player or (e.klass in cb.AIR and e.node != null)):
			continue
		var vel: Vector3 = cb._velocity_of(e)
		var u = cb.units.get(e.key)
		var stores = w.stores if e.player else (u.stores if u != null else null)
		var st: Dictionary = {}
		if e.player and host.flight != null:
			st = host.flight_state()
		elif u != null and u.pilot != null:
			st = u.pilot.state()
		(
			out
			. append(
				{
					"id": String(e.key),
					"pos": rt._world_of(e),
					"vel": vel,
					"nose": vel.normalized() if vel.length() > 1.0 else Vector3(0, 1, 0),
					"rcs": e.get("rcs", Settings.airframe(w.jet_type if e.player else int(e.type_code)).get("rcs")),
					"bays": w.bay_open() if e.player else _bays(e, rt.now),
					"stores": stores.external() if stores != null else 0,
					"jam": w.jam_share() if e.player else float(e.get("jam", 0.0)),
					"ab": int(st.get("afterburner", 0)) > 0,
					"ent": e,
				}
			)
		)
		if e.has("aim"):
			out[-1]["aim"] = e.aim  # where a threat is aimed: a battery's defended areas
	if _jets != null:
		_jets[side] = out
	return out


## The jets hostile to `side` (`jets`) as one IafTargets, parsed once a frame while a step runs.
func _jet_set(side: int) -> IafTargets:
	if _sets != null and _sets.has(side):
		return _sets[side]
	var made := IafTargets.from_jets(jets(side))
	if _sets != null:
		_sets[side] = made
	return made


## The jets hostile to the site (`jets`) as an IafTargets, each with the network's cue, the launch envelope from the
## site's first launcher and the site's missiles flying at it.
func _targets(s: Dictionary) -> IafTargets:
	var w: Node = host.weapons
	var shooters: Array = s.units.filter(func(x): return x != null)
	var u = shooters[0] if not shooters.is_empty() else null
	var from: Vector3 = host.runtime._world_of(u.ent if u != null else s.ents[0])
	var base := _jet_set(s.ents[0].side)
	# A battery leaves a threat to the interceptors any battery already flies at it (the layers, docs/ai.md §27):
	# the same count for every layered battery in the frame.
	var in_air = _layer_air if s.friendly else null
	if in_air == null:
		var flying: Array = s.flying
		if s.friendly:
			flying = []
			var live := {}
			for m in w.missiles:
				live[m] = true
			for f in sites:
				if f.friendly:
					flying.append_array(f.flying.filter(func(m): return live.has(m[0])))
		in_air = {}
		for f in flying:
			in_air[f[1]] = int(in_air.get(f[1], 0)) + 1
		if s.friendly and _jets != null:
			_layer_air = in_air
	var dlz := Vector2.ZERO
	var per := PackedVector2Array()
	if s.friendly:
		dlz = s.range
	elif u != null and u.rounds != null:
		dlz = Vector2(u.range_m, 0.0)
	elif u != null:
		# The launch envelope of each target from the first launcher (Missile.dlz).
		for t in jets(s.ents[0].side):
			var own := {"pos": from, "fwd": (t.pos - from).normalized(), "vel": Vector3.ZERO}
			var env: Array = Missile.dlz(w._motion(u.w), own, {"pos": t.pos, "vel": t.vel})
			per.append(Vector2(env[0], env[1]))
	return base.for_site(s.cued, in_air, dlz, per)


## The part's model (Gltf.UNITS, docs/ai.md §15.4), else a vehicle's stand-in shape (ours): boxes in vertex colours,
## as the bases' furniture (base_furniture.gd), the front along −Z; the array faces and dishes as tilted plates.
func _shape(part: String) -> Node3D:
	var path := Gltf.unit_path(part)
	var model = Gltf.model(path) if path != "" else null
	if model != null:
		return Gltf.instance(model)
	var olive := BaseFurniture.OLIVE
	var dark := BaseFurniture.SHADOW
	var steel := BaseFurniture.STEEL
	var boxes := []  # [centre, size, colour]
	var plates := []  # [centre, size, colour, tilt back (degrees)]
	match part:
		"96L6E RADAR", "30N6E2 RADAR", "64N6E2 RADAR", "54K6E2", "GREEN PINE RADAR", "EL/M-2084 RADAR":
			# A MAZ-7910 8×8 with its cabins, the antenna on a post (the command post: the cabins only).
			boxes = [
				[Vector3(0, 0.9, 0), Vector3(3, 1.2, 12), olive],
				[Vector3(0, 2.3, -4.8), Vector3(3, 1.6, 2.4), olive],
				[Vector3(0, 2.5, -6.02), Vector3(2.6, 0.7, 0.05), BaseFurniture.GLASS],
				[Vector3(0, 2.6, 1.5), Vector3(3, 2.2, 6), olive],
				[Vector3(0, 4.6, 2.5), Vector3(0.5, 2, 0.5), steel],
			]
			var big := not part.begins_with("30N6E2")
			if part.ends_with("RADAR"):
				plates = [[Vector3(0, 7.2, 2.5), Vector3(6, 3.5, 0.3) if big else Vector3(4.5, 4.5, 0.4), FACE, 20.0]]
			else:
				boxes.pop_back()
		"5P85TE2":
			# A KrAZ tractor and the semi-trailer, its four canisters raised upright.
			boxes = [
				[Vector3(0, 1.6, -6.5), Vector3(2.8, 2.4, 3.5), olive],
				[Vector3(0, 1.3, 1.0), Vector3(2.8, 0.6, 12), olive],
				[Vector3(0, 0.6, 1.0), Vector3(2.6, 0.6, 11), dark],
			]
			for x in [-0.65, 0.65]:
				for z in [6.0, 7.2]:
					boxes.append([Vector3(x, 6.1, z), Vector3(1.1, 9, 1.1), CANISTER])
		"9A331 TOR RADAR":
			# The tracked hull, the turret with its eight rounds between the radars (enemies.md §2.5).
			boxes = [
				[Vector3(0, 1.2, 0), Vector3(3.3, 1.4, 7.5), olive],
				[Vector3(-1.5, 0.6, 0), Vector3(0.5, 1.0, 7.3), dark],
				[Vector3(1.5, 0.6, 0), Vector3(0.5, 1.0, 7.3), dark],
				[Vector3(0, 2.6, 0.5), Vector3(2.6, 1.4, 3.2), olive],
				[Vector3(0, 3.35, 0.8), Vector3(1.6, 0.1, 1.6), steel],
				[Vector3(0, 4.0, 1.6), Vector3(0.2, 1.0, 0.2), steel],
			]
			plates = [
				[Vector3(0, 3.0, -1.25), Vector3(2.0, 1.6, 0.25), FACE, 20.0],
				[Vector3(0, 4.7, 1.6), Vector3(2.4, 0.9, 0.15), FACE, 15.0],
			]
		"ZSU-23-4":
			# The hull, the turret with four barrels and the Gun Dish behind them.
			boxes = [
				[Vector3(0, 1.0, 0), Vector3(3.1, 1.2, 6.5), olive],
				[Vector3(-1.4, 0.5, 0), Vector3(0.5, 0.9, 6.3), dark],
				[Vector3(1.4, 0.5, 0), Vector3(0.5, 0.9, 6.3), dark],
				[Vector3(0, 2.05, 0.2), Vector3(2.6, 0.9, 3.0), olive],
				[Vector3(0, 2.9, 1.5), Vector3(0.15, 0.8, 0.15), steel],
			]
			for x in [-0.35, 0.35]:
				for y in [2.2, 2.5]:
					plates.append([Vector3(x, y + 0.2, -2.6), Vector3(0.12, 0.12, 2.8), steel, 8.0])
			plates.append([Vector3(0, 3.4, 1.5), Vector3(1.4, 1.0, 0.15), FACE, 10.0])
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		BaseFurniture._box(st, b[0], b[1], b[2])
	if (part.ends_with("RADAR") and not part.begins_with("9A331")) or part == "54K6E2":
		BaseFurniture._wheels(st, 3.0, 11.0)
	var body := MeshInstance3D.new()
	body.mesh = st.commit()
	body.material_override = BaseFurniture._material()
	root.add_child(body)
	for p in plates:
		var ps := SurfaceTool.new()
		ps.begin(Mesh.PRIMITIVE_TRIANGLES)
		BaseFurniture._box(ps, Vector3.ZERO, p[1], p[2])
		var m := MeshInstance3D.new()
		m.mesh = ps.commit()
		m.material_override = body.material_override
		m.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(p[3])), p[0])
		root.add_child(m)
	return root
