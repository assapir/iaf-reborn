## Modern IAF: the crews of the AI jets eject (docs/ai.md §30). Who gets out, when, and the way of each canopy, seat and
## parachute are Rust's (iaf_ai::eject, IafDamage.crew_*); the seat, the parachute and its swing are the player's
## (terrain_view.gd `_own_seat`, `chute_turn`). A picture only: the unit's state, the score, the records, the radio and
## the sensors do not see it. A jet destroyed in the air whose crew gets out falls on, smoking and empty.
extends Node

const DamageModel := preload("res://shared/mission/damage_model.gd")
## At most this many crew members out are drawn; the oldest goes first.
const CAP := 8
## A landed parachute falls over in FALL_OVER_S and is gone GONE_S after the landing (s; inferred); the crew member's
## hips stand HIPS_M over the ground, then lie LYING_M over it.
const FALL_OVER_S := 3.0
const GONE_S := 30.0
const HIPS_M := 0.9
const LYING_M := 0.2

var host: Node3D  # terrain_view.gd
## Each lost jet with its crew on the way out: {ent, node (its model), fall, t0, own (at its final state: it falls on
## here), smoking, seats: [[part, fire]] still aboard}.
var losses: Array = []
## Each crew member out: {fall, t0, fire, at (the seat's place from the jet's origin, scene axes), basis, node, model,
## type, part, open (under the parachute), landed (its time, -1 in the air), ground} and `chute_start`'s fields.
var crew: Array = []
## The CPU time of its frames (µs, modern-iaf/docs/ai-plan.md X5); a test resets it.
var cost_us := 0
## Draws who lives through the hit, apart from the game's own draws: the fight goes on as without it.
var rng := RandomNumberGenerator.new()
var _seen := {}
## IafDamage.crew_times: the pull after the loss, the first seat after the pull, a seat's rise (s).
var _times: Vector3 = IafDamage.crew_times()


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
	var parts: Array = ["pilotB", "pilot"].filter(func(n): return model.part_node(n) != null)
	var w: Vector3 = host.scene_to_world(model.position)
	var ground := _ground(w)
	var own := int(ent.state) != DamageModel.HIT
	var fall = ent.get("fall")
	if own or fall == null:
		var mv: Array = host.mission_unit_motion(ent)
		var draw := func(): return rng.randi() & 0x7fff
		fall = IafDamage.fall_start(ent.klass, w, mv[0], mv[1], ground, draw)
	var delay := float(Settings.airframe(int(ent.type_code)).get("front_seat_delay", 0.0))
	var loss := {
		"fall": fall,
		"keep_heading": DamageModel.fall_keep_heading,
		"seats": parts.size(),
		"front_delay": delay,
		"ground": ground,
		"drone": p.drone != null,
		"shot": not ent.get("killer", {}).is_empty() and not p._state.crashed and not p._state.on_ground
	}
	if not IafDamage.crew_ejects(loss, luck):
		return
	var first: float = _times.x + _times.y
	var seats := parts.map(func(n): return [n, first + (delay if n == "pilot" and parts.size() > 1 else 0.0)])
	var l := {"ent": ent, "node": model, "fall": fall, "t0": host.runtime.now, "own": own, "seats": seats}
	l.smoking = not own  # the fall of state 3 has its own smoke (mission_runtime.gd)
	losses.append(l)


## The ground's height under world position `w`, 0 where it is not loaded (as mission_runtime.gd's fall).
func _ground(w: Vector3) -> float:
	var g = host.mission_ground(w)
	return g if g != null else 0.0


func _process(_delta: float) -> void:
	if host.frozen or (losses.is_empty() and crew.is_empty()):
		return
	var t0 := Time.get_ticks_usec()
	var now: float = host.runtime.now
	for l in losses.duplicate():
		_jet(l, now)
	for c in crew.duplicate():
		_member(c, now)
	cost_us += Time.get_ticks_usec() - t0


## A lost jet's frame: its fall at its final state, its canopy on the way up, its seats leaving.
func _jet(l: Dictionary, now: float) -> void:
	var t: float = now - l.t0
	if not is_instance_valid(l.node) or (not l.own and int(l.ent.state) != DamageModel.HIT):
		losses.erase(l)  # a falling jet exploded, on the ground or at another hit
		return
	var model: Node3D = l.node
	if l.own and _fall_on(l, model, t):
		return
	if t < _times.x or (l.seats.is_empty() and model.canopy_gone):  # not yet, or all out: the empty jet only falls
		return
	var body: Basis = model.basis.orthonormalized()
	model.ejected = true
	model.canopy_gone = t > _times.x + _times.z
	if not model.canopy_gone:
		model.canopy_offset = body.inverse() * (_way(l, _times.x, t) - model.position)
	for s in l.seats.duplicate():
		if t >= s[1]:
			l.seats.erase(s)
			_throw(l, s[0], s[1], body)
	model._apply()
	for s in l.seats:
		model.part_node(s[0]).visible = true  # still aboard
	if l.seats.is_empty() and model.canopy_gone and not l.own:
		losses.erase(l)


## The fall of a jet at its final state, `t` s after its loss; true when it reached the ground.
func _fall_on(l: Dictionary, model: Node3D, t: float) -> bool:
	var at: Array = IafDamage.fall_at(l.fall, t, DamageModel.fall_keep_heading)
	var a: Vector3 = at[1]
	model.position = host.world_to_scene(at[0])
	var turn := Vector3(deg_to_rad(a.x), deg_to_rad(-a.z), deg_to_rad(-a.y))
	model.basis = Basis.from_euler(turn, EULER_ORDER_YXZ).scaled(model.scale)
	if not l.smoking:  # the final status stopped the smoke
		l.smoking = true
		host.effects.set_smoke(model, true)
	var g := _ground(at[0])
	if at[0].z - g > DamageModel.FALL_IMPACT_AGL:
		return false
	losses.erase(l)
	model.position.y = g
	host.effects.set_smoke(model, false)
	host.mission_entity_impact(l.ent)
	model.visible = false
	return true


## Where what left the jet of `l` (a loss or a crew member) at `fire` is at `t`, in the scene.
func _way(l: Dictionary, fire: float, t: float) -> Vector3:
	return host.world_to_scene(IafDamage.crew_way(l.fall, DamageModel.fall_keep_heading, fire, t))


func _throw(l: Dictionary, part: String, fire: float, body: Basis) -> void:
	var type := int(l.ent.type_code)
	var node: Node3D = host._own_seat(false, part, l.node, type)
	var at: Vector3 = host.to_local(l.node.part_node(part).global_position) - l.node.position
	var c := {"fall": l.fall, "t0": l.t0, "fire": fire, "at": at, "basis": body, "node": node, "model": l.node}
	c.merge({"type": type, "part": part, "open": false, "landed": -1.0, "ground": 0.0})
	crew.append(c)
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
	var t: float = now - c.t0
	if not c.open and t >= c.fire + _times.z and is_instance_valid(c.model):
		c.open = true
		c.node.queue_free()
		c.node = host._own_seat(true, c.part, c.model, c.type)
		c.merge(host.chute_start(now))
	var pos: Vector3 = _way(c, c.fire, t) + c.at
	if c.open:
		c.basis = host.chute_turn(c, now)
		c.ground = _ground(host.scene_to_world(pos))
		if pos.y - c.ground <= HIPS_M:
			pos.y = c.ground + HIPS_M
			c.landed = now
	c.node.position = pos
	c.node.basis = c.basis


func _remove(c: Dictionary) -> void:
	c.node.queue_free()
	crew.erase(c)
