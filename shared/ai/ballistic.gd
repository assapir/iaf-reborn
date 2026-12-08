## Modern IAF's ballistic missiles (docs/ai.md §27), each on its descending arc flown by the Rust body (IafBallistic,
## crates/iaf-ai/src/ballistic.rs). A dev / test hook: no mission launches one yet. Each missile is a mission entity
## ("ballistic:N", class 3) with its model and the type's radar cross-section, so Israel's batteries (air_defence.gd)
## take it as a target and the existing damage path brings it down. The flight AI does not chase it (`out`) and the
## AWACS's picture leaves it out (control 0). On the ground it explodes and is removed (no damage done there yet).
extends Node

const MissionRuntime := preload("res://shared/mission/mission_runtime.gd")
const DamageModel := preload("res://shared/mission/damage_model.gd")
const Gltf := preload("res://shared/util/gltf.gd")

## Strength: one interceptor's hit brings it down (inferred, as the drones').
const STRENGTH := 100.0
## Its half length (m) for the gun's hit test: the Emad's 15.86 m (campaign-plan.md §16.9).
const HALF_SPAN := 8.0
## Modern IAF's re-entry glow (campaign-plan.md §16.3; its brightness and tail IafBallistic.step's `glow`): the head
## HEAD_M across at least HEAD_PX pixels, the tail TAIL_W wide, both GLOW_GAIN bright at full glow (inferred: the
## footage's warheads "streaked comet-like", an orange fire seen across the country).
const HEAD_M := 30.0
const HEAD_PX := 10.0
const TAIL_W := 8.0
const GLOW_GAIN := 2.5

var host: Node  # terrain_view.gd
## Each missile: {body (IafBallistic), ent (its entity), kind}.
var bodies: Array = []
var _n := 0
## The CPU time of its frames (µs, modern-iaf/docs/ai-plan.md X5, K12); a test resets it.
var cost_us := 0
var _last := -1.0


## The ballistic missiles of the flight `h` (terrain_view.gd), made on first use.
static func of(h: Node) -> Node:
	var n: Node = h.ai.get_node_or_null("Ballistic")
	if n == null:
		n = load("res://shared/ai/ballistic.gd").new()
		n.name = "Ballistic"
		n.host = h
		h.ai.add_child(n)
	return n


## A missile of `kind` (EMAD, GHADR-1, KHEIBAR SHEKAN) landing on `aim` (world, on the ground), coming from `from_deg`
## (degrees from north), placed at the top of its arc and flown on `ahead` s before it shows; {} for an unknown type.
## `side` −1: the player's enemy.
func spawn(kind: String, aim: Vector3, from_deg := 90.0, ahead := 0.0, side := -1) -> Dictionary:
	var body = IafBallistic.create(kind, aim, from_deg)
	if body == null:
		return {}
	if side < 0:
		side = 1 if int(host.runtime.player_entity().get("side", 2)) == 2 else 2
	var d: Dictionary = body.step(ahead, host.mission_ground)
	var b := {"body": body, "kind": kind, "ent": _entity(kind, side, d, body)}
	bodies.append(b)
	return b


## A child of ai_flights.gd: it runs after every jet's step of the frame, on the runtime's clock (as drones.gd).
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
	var flying := []
	for b in bodies:
		var e: Dictionary = b.ent
		if not e.has("ballistic"):
			continue
		if int(e.state) >= 3:
			e.erase("ballistic")  # hit fatally: the runtime's destruction motion takes it
			b.body.down()
			continue
		flying.append(b)
	# Stepped and placed in Rust, each node in one transform write (as `_place`).
	var out: Array = IafBallistic.step_all(
		flying.map(func(b): return b.body),
		flying.map(func(b): return b.ent),
		dt,
		host.mission_ground,
		host.terrain.world_origin,
		host.runtime.store
	)
	for i in flying.size():
		var e: Dictionary = flying[i].ent
		if out[0][i] == "impact":
			_impact(e)
		if is_instance_valid(e.node):
			_glow(flying[i], out[1][i])


func _place(e: Dictionary, d: Dictionary) -> void:
	e.world = d.pos
	e.vel = d.vel
	var v: Vector3 = d.vel
	e.heading = rad_to_deg(atan2(v.x, v.y))
	host.mission_entity_moved(e)
	if v.length() > 1.0:
		e.node.rotation = Vector3(atan2(v.z, Vector2(v.x, v.y).length()), -deg_to_rad(float(e.heading)), 0.0)
	if d.phase == "impact":
		_impact(e)


## The head and the tail of the re-entry glow on the missile's model (its nose ahead along −Z, the tail behind along
## +Z), made on its first glow; hidden while it does not glow. Only with Detailed effects (missile_fx.gd draws them).
func _glow(b: Dictionary, g: Vector2) -> void:
	var fx = host.effects.gpu.missiles if host.effects.gpu != null and not Settings.original_art() else null
	if fx == null:
		return
	if not b.has("head"):
		if g.x <= 0.0:
			return
		b.head = fx.glow(HEAD_M, HEAD_PX)
		b.tail = fx.streak(1.0, TAIL_W)
		for n in [b.head, b.tail]:
			b.ent.node.add_child(n)
	var on := g.x > 0.0
	b.head.visible = on
	b.tail.visible = on
	if on:
		b.tail.scale = Vector3(TAIL_W, 1.0, maxf(g.y, 1.0))
		b.head.set_instance_shader_parameter("gain", GLOW_GAIN * g.x)
		b.tail.set_instance_shader_parameter("gain", GLOW_GAIN * g.x)


func _entity(kind: String, side: int, d: Dictionary, body) -> Dictionary:
	_n += 1
	var e := {"0x1e": -_n, "0x2bc": kind, "0x2e4": d.pos.x, "0x2ee": d.pos.y, "0x2f8": d.pos.z}
	e.merge({"0x2d0": side})
	var ent := MissionRuntime.entity(e, "ballistic:%d" % _n, -1, false)
	MissionRuntime._init_damage(
		ent, {"0x5aa": 3, "0x56e": STRENGTH, "0x564": 2.0 * HALF_SPAN, "0x58c": 1, "0x514": kind.to_lower()}
	)
	ent.airborne_class = true  # mission_entity_moved keeps it off the ground
	ent.field_ground = true  # its ground from the Rust height field (mission_entity_moved)
	ent.half_span = HALF_SPAN
	ent.rcs = body.rcs()  # the radars (radar.gd _feed, air_defence.gd jets)
	ent.ballistic = true
	ent.out = true  # the flight AI's bandits leave it (ai_flights.gd _bandits)
	ent.control = 0  # not in the AWACS's picture
	ent.aim = body.aim()  # Israel's batteries defend by it (air_defence.gd, docs/ai.md §27)
	var path := Gltf.unit_path(kind)
	var model = Gltf.model(path) if path != "" else null
	ent.node = Gltf.instance(model) if model != null else Node3D.new()
	host.add_child(ent.node)
	host.runtime.entities[ent.key] = ent
	_place(ent, d)
	return ent


## On the ground: the explosion there, and it leaves the world (gone for whoever still holds it).
func _impact(e: Dictionary) -> void:
	e.erase("ballistic")
	host.mission_entity_impact(e)
	e.state = DamageModel.EXPLODED
	host.runtime._set_visible(e, false)
	host.runtime.entities.erase(e.key)
	e.node.queue_free()
	e.node = null
