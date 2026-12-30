## Modern IAF's ejections (docs/ai.md §30), the player's and the AI jets': the canopy, the seats and the parachutes
## drawn. Who gets out, when, and every way and turn are Rust's (iaf_ai::eject: IafDamage.crew_ejects, IafEjected). An
## AI crew's is a picture only: the unit's state, the score, the records, the radio and the sensors do not see it. A
## jet destroyed in the air whose crew gets out falls on, smoking and empty.
extends Node

const DamageModel := preload("res://shared/mission/damage_model.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const Terrain := preload("res://shared/terrain/terrain.gd")
## At most this many crew members out are drawn; the oldest goes first.
const CAP := 8
## A thrown canopy is gone after this long (s; inferred), or at the ground.
const CANOPY_S := 20.0
## A landed parachute falls over in FALL_OVER_S and is gone GONE_S after the landing (s; inferred); the crew member's
## hips stand HIPS_M over the ground, then lie LYING_M over it.
const FALL_OVER_S := 3.0
const GONE_S := 30.0
const HIPS_M := 0.9
const LYING_M := 0.2
## A jet at its final state falls on at 1 g (the 1998 game's: 4 g), rolling left or right by up to 180 degrees a second.
const FALL_G := 9.806
## The seat's small parachute, drawn as the crew's at this size (57 in of 28 ft; inferred), and a closed one's width.
const DROGUE_SIZE := 0.17
const CLOSED := 0.12
## The canopies' part ids (aircraft_model.gd).
const CANOPY_IDS := [0x16, 0x17]

var host: Node3D  # terrain_view.gd
## Each jet with its crew on the way out: {ent ({}: the player's jet), node (its model), type, seat (the definition's),
## fall ({}: it flies), t0, own (an AI jet at its final state: it falls on here), smoking, canopy (when it goes, s after
## t0; -1: gone), seats: [[part, fire, side]] still aboard, was, was_t (its last attitude and when)}.
var losses: Array = []
## Each crew member out: {body (IafEjected), t0 (when it left), from (where, world), node, model, type, part, seat,
## open (under the parachute), cloth (what opens), drogue, landed (its time, -1 in the air), ground, basis}.
var crew: Array = []
## The canopies thrown off: {body, t0, from, node}.
var canopies: Array = []
## The CPU time of its frames (µs, modern-iaf/docs/ai-plan.md X5); a test resets it.
var cost_us := 0
## Draws who lives through the hit, apart from the game's own draws: the fight goes on as without it.
var rng := RandomNumberGenerator.new()
var _seen := {}
static var _no_glass: StandardMaterial3D


## `ent` is at state 3 or more: at its first time, whether its crew gets out. True while its jet stays drawn at its
## final state (falling on here).
func lost(ent: Dictionary) -> bool:
	if not _seen.has(ent.key):
		_seen[ent.key] = true
		_new_loss(ent)
	return losses.any(func(l): return is_same(l.ent, ent) and l.own)


func _new_loss(ent: Dictionary) -> void:
	var p = ent.get("pilot")
	var model = ent.get("node")
	if ent.player or p == null or model == null or not model.has_method("part_node") or model.ejected:
		return
	var luck := rng.randf()
	var w: Vector3 = host.scene_to_world(model.position)
	var ground := _ground(w)
	var own := int(ent.state) != DamageModel.HIT
	var fall = ent.get("fall")
	if own or fall == null:
		var mv: Array = host.mission_unit_motion(ent)
		fall = IafDamage.fall_start(ent.klass, w, mv[0], mv[1], ground, func(): return rng.randi() & 0x7fff)
	if own:
		fall.merge({"g": FALL_G, "s": rng.randf_range(-1.0, 1.0)}, true)  # state 3's is the runtime's: its end counts
	var l := _jet_of(ent, model, int(ent.type_code))
	var delay: float = l.delay
	var loss := {
		"fall": fall,
		"keep_heading": DamageModel.fall_keep_heading,
		"seat": l.seat,
		"seats": l.seats.size(),
		"front_delay": delay,
		"ground": ground,
		"drone": p.drone != null,
		"shot": not ent.get("killer", {}).is_empty() and not p._state.crashed and not p._state.on_ground
	}
	var times := IafDamage.crew_ejects(loss, luck)
	if times.is_empty():
		return
	if not own:
		host.mission_entity_smoke(ent, true)  # the runtime's own starts at its first check, 0.5 s later
	l.merge({"fall": fall, "own": own, "canopy": times[0]}, true)
	for s in l.seats:
		s[1] += times[1]
	losses.append(l)


## The player pulled: the crew of `model` (a jet of type `type`) gets out of the jet as it flies or falls.
func player_out(model: Node3D, type: int) -> void:
	if model == null:
		return
	var ent: Dictionary = host.runtime.player_entity()
	var l := _jet_of({}, model, type)
	l.canopy = 0.0
	var first := IafDamage.first_seat(l.seat, host.mission_unit_motion(ent)[1].length(), _frame(model).origin.y)
	if ent.get("fall") != null:
		l.fall = ent.fall
		l.t0 = ent.fall.t0
		l.canopy = host.runtime.now - l.t0
	for s in l.seats:
		s[1] += l.canopy + first
	losses.append(l)


## A new `losses` record of `model`: its crew's seats, the rear one first, each at its time after the first.
func _jet_of(ent: Dictionary, model: Node3D, type: int) -> Dictionary:
	var def: Dictionary = Settings.airframe(type)
	var delay := float(def.get("front_seat_delay", 0.0))
	var parts: Array = ["pilotB", "pilot"].filter(func(n): return model.part_node(n) != null)
	var two := parts.size() > 1
	var seats := parts.map(
		func(n): return [n, delay if two and n == "pilot" else 0.0, (1.0 if n == "pilot" else -1.0) if two else 0.0]
	)
	return {
		"ent": ent,
		"node": model,
		"type": type,
		"seat": String(def.get("seat", "")),
		"delay": delay,
		"fall": {},
		"t0": host.runtime.now,
		"own": false,
		"smoking": false,
		"canopy": -1.0,
		"seats": seats,
		"was": _frame(model).basis,
		"was_t": host.runtime.now
	}


## `model`'s place and attitude in the scene.
func _frame(model: Node3D) -> Transform3D:
	return (host.global_transform.affine_inverse() * model.global_transform).orthonormalized()


## The ground's height under world position `w`, 0 where it is not loaded (as mission_runtime.gd's fall).
func _ground(w: Vector3) -> float:
	var g = host.mission_ground(w)
	return g if g != null else 0.0


func _process(_delta: float) -> void:
	if host.frozen or (losses.is_empty() and crew.is_empty() and canopies.is_empty()):
		return
	var t0 := Time.get_ticks_usec()
	var now: float = host.runtime.now
	for l in losses.duplicate():
		_jet(l, now)
	for c in canopies.duplicate():
		var pos := _follow(c, now)
		if now - c.t0 > CANOPY_S or pos.y < _ground(host.scene_to_world(pos)):
			c.node.queue_free()
			canopies.erase(c)
	for c in crew.duplicate():
		_member(c, now)
	cost_us += Time.get_ticks_usec() - t0


## A jet's frame: its fall at its final state, its canopy and its seats leaving.
func _jet(l: Dictionary, now: float) -> void:
	var t: float = now - l.t0
	if not is_instance_valid(l.node) or (not l.ent.is_empty() and not l.own and int(l.ent.state) != DamageModel.HIT):
		losses.erase(l)  # a falling jet exploded, on the ground or at another hit
		return
	var model: Node3D = l.node
	if l.own and _fall_on(l, model, t):
		return
	if l.canopy >= 0.0 and t >= l.canopy and (now > l.was_t or not l.fall.is_empty()):  # its spin takes two frames
		_open(l, model, now)
	for s in l.seats.duplicate():
		if t >= s[1]:
			l.seats.erase(s)
			_throw_seat(l, s, now)
	if model.ejected:
		model._apply()
		for s in l.seats:
			model.part_node(s[0]).visible = true  # still aboard
	if now > l.was_t:
		l.was = _frame(model).basis
		l.was_t = now
	if l.seats.is_empty() and not l.own:
		losses.erase(l)


## The canopy of `l` goes: thrown off, or its glass broken.
func _open(l: Dictionary, model: Node3D, now: float) -> void:
	var lids: Array = model.parts.keys().filter(func(n): return model.parts[n].id in CANOPY_IDS)
	if not IafDamage.throws_canopy(l.seat):
		for n in lids:
			_break_glass(model.part_node(n))
	elif not model.canopy_gone:
		for n in lids:
			var c := _thrown(l, n, l.canopy, 2.0, now)
			# It turns about its middle, not its hinge.
			var copy: Node3D = c.node.get_child(0)
			var mid := copy.transform * Gltf.model_aabb(copy).get_center()
			copy.position -= mid
			c.from += Terrain.dir_to_world(c.body.at(0.0).basis * mid)
			_follow(c, now)
			canopies.append(c)
		model.canopy_gone = true
	model.ejected = true
	l.canopy = -1.0


## The glass of `lid` is gone, its frame stays.
func _break_glass(lid: Node3D) -> void:
	if _no_glass == null:
		_no_glass = StandardMaterial3D.new()
		_no_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_no_glass.albedo_color = Color(0, 0, 0, 0)
		_no_glass.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var meshes := lid.find_children("*", "MeshInstance3D", true, false)
	if lid is MeshInstance3D:
		meshes.append(lid)
	for mi: MeshInstance3D in meshes.filter(func(m): return m.mesh != null):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			if m != null and m.resource_name == "canopy_glass":
				mi.set_surface_override_material(k, _no_glass)


## The fall of a jet at its final state, `t` s after its loss; true when it reached the ground.
func _fall_on(l: Dictionary, model: Node3D, t: float) -> bool:
	var at: Array = IafDamage.fall_at(l.fall, t, DamageModel.fall_keep_heading)
	var a: Vector3 = at[1]
	model.position = host.world_to_scene(at[0])
	var turn := Vector3(deg_to_rad(a.x), deg_to_rad(-a.z), deg_to_rad(-a.y))
	model.basis = Basis.from_euler(turn, EULER_ORDER_YXZ).scaled(model.scale)
	if not l.smoking:  # the final status stopped the smoke
		l.smoking = true
		host.mission_entity_smoke(l.ent, true)
	var g := _ground(at[0])
	if at[0].z - g > DamageModel.FALL_IMPACT_AGL:
		return false
	losses.erase(l)
	model.position.y = g
	host.mission_entity_smoke(l.ent, false)
	host.mission_entity_impact(l.ent)
	model.visible = false
	return true


## What leaves the jet of `l` at `fire` (s after its t0): its `part`, out of the falling jet, else out of the jet as it
## flies now.
func _thrown(l: Dictionary, part: String, fire: float, side: float, now: float) -> Dictionary:
	var jet := _frame(l.node)
	var at: Vector3 = host.to_local(l.node.part_node(part).global_position)
	var place := jet.basis.inverse() * (at - jet.origin)
	var c := {"node": host._own_seat(false, part, l.node, l.type), "t0": now, "from": host.scene_to_world(at)}
	if l.fall.is_empty():
		var m := {
			"vel": Terrain.dir_to_scene(host.mission_unit_motion(host.runtime.player_entity())[1]),
			"alt": jet.origin.y,
			"was": l.was,
			"now": jet.basis,
			"dt": now - l.was_t
		}
		c.body = IafEjected.from_flight(m, place, side, l.seat)
	else:
		var keep: bool = DamageModel.fall_keep_heading
		c.t0 = l.t0 + fire
		c.body = IafEjected.from_fall(l.fall, keep, fire, place, side, l.seat)
		c.from = IafDamage.fall_at(l.fall, fire, keep)[0] + Terrain.dir_to_world(c.body.at(0.0).basis * place)
	return c


## `c` where it is at `now`; its place in the scene.
func _follow(c: Dictionary, now: float) -> Vector3:
	var way: Transform3D = c.body.at(now - c.t0)
	way.origin += host.world_to_scene(c.from)
	c.node.transform = way
	return way.origin


## Seat `s` ([part, fire, side]) of `l` leaves.
func _throw_seat(l: Dictionary, s: Array, now: float) -> void:
	var c := _thrown(l, s[0], s[1], s[2], now)
	c.merge({"model": l.node, "type": l.type, "part": s[0], "seat": l.seat, "open": false, "cloth": []})
	c.merge({"drogue": null, "landed": -1.0, "ground": 0.0, "basis": Basis.IDENTITY, "player": l.ent.is_empty()})
	crew.append(c)
	if c.player:
		host._seats_thrown.append(s[0])
	if crew.size() > CAP:
		_remove(crew[0])


func _member(c: Dictionary, now: float) -> void:
	if c.landed >= 0.0:
		var tip: float = clampf((now - c.landed) / FALL_OVER_S, 0.0, 1.0) ** 2
		c.node.basis = Basis(Vector3.RIGHT, -PI / 2.0 * tip) * c.basis
		c.node.position.y = c.ground + lerpf(HIPS_M, LYING_M, tip)
		if now - c.landed > GONE_S:
			_remove(c)
		return
	var pos := _follow(c, now)
	if not c.open and c.body.apart() and is_instance_valid(c.model):
		_part(c, now)
		_follow(c, now)
	if not c.open:
		_small_chute(c)
		return
	for m: Node3D in c.cloth:
		var wide := lerpf(CLOSED, 1.0, c.body.open())
		m.scale = Vector3(wide, 1.0, wide)
	c.ground = _ground(host.scene_to_world(pos))
	if pos.y - c.ground <= HIPS_M:
		c.landed = now
		c.basis = Basis(Vector3.UP, c.node.basis.get_euler().y)


## The crew member of `c` leaves the seat, under the opening parachute.
func _part(c: Dictionary, now: float) -> void:
	c.open = true
	c.node.queue_free()
	c.node = host._own_seat(true, c.part, c.model, c.type)
	c.cloth = _cloths(c.node)
	if c.player:
		host._parachuters.append({"node": c.node, "t0": now})
		if c.part == "pilot":
			host._chute = c.node


## The parachutes of a node of CHUTE_MODEL, with their lines.
func _cloths(node: Node3D) -> Array:
	var out := []
	for n: String in host.CANOPIES:
		out.append_array([node.find_child(n, true, false), node.find_child(n + "_lines", true, false)])
	return out


## The small parachute behind the seat of `c` (the K-36 has booms: none drawn).
func _small_chute(c: Dictionary) -> void:
	var share: float = c.body.drogue()
	if share <= 0.0 or c.seat.begins_with("k36"):
		return
	if c.drogue == null:
		c.drogue = Gltf.instance(Gltf.model(host.CHUTE_MODEL))
		c.node.add_child(c.drogue)
		for m: Node3D in c.drogue.find_children("*", "MeshInstance3D", true, false):
			m.visible = String(m.name).begins_with("c9")
		c.drogue.position = Vector3(0, 0.5, 0.4)
	var wide := DROGUE_SIZE * lerpf(CLOSED, 1.0, share)
	c.drogue.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(wide, DROGUE_SIZE, wide))


func _remove(c: Dictionary) -> void:
	crew.erase(c)
	if c.node == host._chute:
		return  # the view may follow it
	host._parachuters = host._parachuters.filter(func(pc): return pc.node != c.node)
	c.node.queue_free()
