## Modern IAF's moving ground vehicles (docs/ai.md §19): each convoy a column of T-72s and Ural-4320s driven by the
## Rust convoy (IafConvoy, crates/iaf-ai/src/convoy.rs) on the roads and across country; it scatters off the road when
## a blast (runtime `blast`: a bomb, a missile, a rocket or gun round, a hit) falls near it and drives on after the
## quiet. A dev / test hook: no mission places one yet. Each vehicle is a mission entity ("convoy:N", class 6, a
## vehicle) with its unit record's model, strength and size (modern-iaf/data/db/units), so the player's sensors and
## weapons and the AI jets' attack take it as any ground unit. The hull moves and pitches with the ground; the wheels
## and tracks its model has as nodes (tools/enemy_models/wheels.py) turn as far as it drove (`roll`).
extends Node

const MissionRuntime := preload("res://shared/mission/mission_runtime.gd")
const GroundRoads := preload("res://shared/terrain/ground_roads.gd")
const Gltf := preload("res://shared/util/gltf.gd")
## A vehicle record's class (modern-iaf/data-formats: "vehicle").
const VEHICLE := 6
## A track's texture repeats every so many metres (tools/enemy_models/wheels.py TRACK_REPEAT).
const TRACK_REPEAT := 0.548

var host: Node  # terrain_view.gd
## Each convoy: {convoy (IafConvoy), ents [its vehicles' entities, head first]}.
var convoys: Array = []
var _n := 0
## The CPU time of its frames (µs, modern-iaf/docs/ai-plan.md X5, K12); a test resets it.
var cost_us := 0
var _last := -1.0


## The convoys of the flight `h` (terrain_view.gd), made on first use.
static func of(h: Node) -> Node:
	var n: Node = h.ai.get_node_or_null("Convoys")
	if n == null:
		n = load("res://shared/ai/convoys.gd").new()
		n.name = "Convoys"
		n.host = h
		h.ai.add_child(n)
	return n


## A convoy of the unit records `ids` (head first: "target_t72", "target_ural") from `from` to `to` (world), its tail
## at `from`; on the roads where they serve (the road layer, when setup made it), else across country. `side` −1: the
## player's enemy. {} without a known vehicle.
func spawn(ids: Array, from: Vector3, to: Vector3, side := -1) -> Dictionary:
	GroundRoads.open()
	var c = IafConvoy.create(PackedStringArray(ids), from, to)
	if c == null:
		return {}
	var rt: Node = host.runtime
	if not rt.blast.is_connected(_blast):
		rt.blast.connect(_blast)
	if side < 0:
		side = 1 if int(rt.player_entity().get("side", 2)) == 2 else 2
	var cv := {"convoy": c, "ents": []}
	for d in c.step(rt.now, 0.0, host.mission_ground):
		cv.ents.append(_entity(d, side))
	convoys.append(cv)
	return cv


## A child of ai_flights.gd, on the runtime's clock (as drones.gd); after ai_flights.gd set the AI jets' height nodes,
## each convoy's first vehicle alive joins them (terrain.gd `extra_heights`): its ground is there far from the
## player.
func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_step(delta)
	cost_us += Time.get_ticks_usec() - t0


func _step(_delta: float) -> void:
	var now: float = host.runtime.now
	var dt := now - _last if _last >= 0.0 else 0.0
	_last = now
	if host.frozen or host.waiting_for_ground:
		return
	for cv in convoys:
		for i in cv.ents.size():
			var e: Dictionary = cv.ents[i]
			if int(e.state) >= 3 and e.has("convoy"):
				e.erase("convoy")  # hit fatally: the runtime's destruction takes it; the column goes on without it
				e.vel = Vector3.ZERO
				host.runtime.moved(e)
				cv.convoy.down(i)
		var out: Array = cv.convoy.step(now, dt, host.mission_ground)
		for i in out.size():
			_place(cv.ents[i], out[i])
		var head: Array = cv.ents.filter(func(e): return e.has("convoy"))
		if Settings.new_ai() and host.get("terrain") != null and not head.is_empty():
			host.terrain.extra_heights.append(host.world_to_scene(head[0].world))


func _place(e: Dictionary, d: Dictionary) -> void:
	if not e.has("convoy"):
		return
	e.world = d.pos
	e.vel = d.vel
	e.heading = d.heading
	host.mission_entity_moved(e)
	e.node.rotation = Vector3(deg_to_rad(d.pitch), -deg_to_rad(d.heading), 0.0)
	roll(e.wheels, d.roll)


## The wheels and tracks of the vehicle model `node`, for roll(): each {node, r (a wheel's radius, m), side (0 left,
## 1 right)}, a track with a material of its own to move its texture ({mat, side}).
static func wheels(node: Node3D) -> Array:
	var out := []
	for m: MeshInstance3D in node.find_children("wheel_*", "MeshInstance3D", true, false):
		out.append({"node": m, "r": m.get_aabb().size.y / 2.0, "side": int(String(m.name).begins_with("wheel_r"))})
	for m: MeshInstance3D in node.find_children("track_*", "MeshInstance3D", true, false):
		var mat: BaseMaterial3D = m.get_active_material(0).duplicate()
		m.set_surface_override_material(0, mat)
		out.append({"mat": mat, "side": int(String(m.name).begins_with("track_r"))})
	return out


## Turns `parts` (wheels()) to where they are after their left and right side have run `run` m.
static func roll(parts: Array, run: Vector2) -> void:
	for p in parts:
		if p.has("mat"):
			p.mat.uv1_offset.y = fposmod(run[p.side] / TRACK_REPEAT, 1.0)
		else:
			p.node.rotation.x = -fposmod(run[p.side] / p.r, TAU)


## A blast at the world point `p`: each convoy near it scatters.
func _blast(p: Vector3, _kind: String) -> void:
	for cv in convoys:
		cv.convoy.alarm(host.runtime.now, p)


func _entity(d: Dictionary, side: int) -> Dictionary:
	_n += 1
	var ent := vehicle(host, String(d.id), "convoy:%d" % _n, -_n, d.pos, d.heading, side)
	ent.convoy = true
	ent.wheels = wheels(ent.node)
	_place(ent, d)
	return ent


## A ground vehicle of the unit record `id` (modern-iaf/data/db/units) as a mission entity `key` (its id `n`, below
## the compiled ones) at `pos` (world), facing `heading` (degrees) on `side`: its model, strength and size from the
## record, so the sensors, the weapons and the scorer take it as any ground unit. Also the range's hulks (range.gd).
static func vehicle(h: Node, id: String, key: String, n: int, pos: Vector3, heading: float, side: int) -> Dictionary:
	var rec: Dictionary = Settings.load_json("res://data/db/units/%s.json" % id)
	var e := {"0x1e": n, "0x2bc": String(rec.get("label", id)), "0x2e4": pos.x, "0x2ee": pos.y}
	e.merge({"0x2f8": pos.z, "0x2d0": side, "0x302": heading})
	var ent := MissionRuntime.entity(e, key, -1, false)
	var obj := {"0x5aa": VEHICLE, "0x56e": float(rec.get("strength", 600)), "0x564": float(rec.get("radius_m", 3.5))}
	obj["0x514"] = id  # the record's id: the combat logbook's type
	obj["0x58c"] = 1
	if rec.has("hardness_m"):
		obj["hardness_m"] = float(rec.hardness_m)  # a hardened target's (target_shelter; area_damage)
	MissionRuntime._init_damage(ent, obj)
	# A record without a model stands undrawn.
	var path := String(rec.get("model", ""))
	var model = Gltf.object(path) if path != "" else null  # a jet hulk: its detailed model
	ent.node = Gltf.instance(model) if model != null else Node3D.new()
	ent.node.scale = Vector3.ONE * float(rec.get("scale", 1.0))  # the record's size
	h.add_child(ent.node)
	h.runtime.entities[ent.key] = ent
	h.mission_entity_moved(ent)
	ent.node.rotation.y = -deg_to_rad(heading)
	return ent
