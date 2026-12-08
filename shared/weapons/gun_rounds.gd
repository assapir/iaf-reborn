# A fixed weapon's rounds (docs/weapons.md §3): the gun, rockets and decoys. The logic is iaf_avionics::gun
# (crates/iaf-avionics/src/gun.rs) through IafRounds; this keeps the GDScript face: the owner sets the callbacks,
# fires and updates, and reads `pool` (one record per slot, kept for the slot's life: {flying, p0, u, s, t0,
# t_end, A, cands, hit_r}). World frame X east, Y north, Z up, metres, sim seconds.
extends RefCounted

const Gltf := preload("res://shared/util/gltf.gd")

## Callbacks set by the owner: units() -> [{key, pos: Vector3 world, half_span (m, optional: Weapon data Real's hit
## test, half_span_of)}], ground(p) -> height or null,
## detonate(round, pos, hit_units: Array or null, hit_unit or {}) — null = the area query.
var units: Callable
var ground: Callable
var detonate: Callable

var pool: Array = []
## How many of the pool's rounds fly (as of the last fire / step).
var flying := 0
## The motion's _velocityJump (the decoys' launch speed over the jet's).
var velocity_jump := 1200.0
## Weapon data Real's gun: the rounds fall and slow (docs/real-weapons.md §1.4).
var real := false

var _r = ClassDB.instantiate("IafRounds")
var _by_key := {}


## The motion of a weapons.ibx section for weapon `type` (565 = the gun: its aim is never cut at the terrain); an
## empty pool. `real` = Weapon data Real: the gun's swept real hit test (docs/real-weapons.md §1.4).
func configure(m: Dictionary, type: int, real := false) -> void:
	var mm := m.duplicate()
	mm["real_hits"] = real
	self.real = real and type == 565
	_r.configure(mm, type)
	velocity_jump = _r.velocity_jump()
	pool.clear()
	_sync()


## Weapon data Real: the time a round fired at `s` m/s from height `z` takes to fly `dist` m (drag, docs/real-weapons.md
## §1.4).
static func real_time_of_flight(s: float, dist: float, z: float) -> float:
	return ClassDB.class_call_static("IafRounds", "real_time_of_flight", s, dist, z)


## The shot line (FUN_00456ff0): the nose 1° up for the player.
static func shot_dir(nose: Vector3, up: Vector3) -> Vector3:
	return ClassDB.class_call_static("IafRounds", "shot_dir", nose, up)


## The shot line `deg` above the nose (Modern IAF's jets: on their gun cross, the cockpit's [HUD] GunElevationDeg).
static func shot_dir_at(nose: Vector3, up: Vector3, deg: float) -> Vector3:
	return ClassDB.class_call_static("IafRounds", "shot_dir_at", nose, up, deg)


## The aim point A: HUD mode 4 (AG gun) leads with gravity; any other mode 2781 m down the shot line.
func aim_point(p: Vector3, vel: Vector3, d: Vector3, ag_mode: bool) -> Vector3:
	return _r.aim_point(p, vel, d, ag_mode)


## The gun's lead point on a target at `tgt` (velocity `tgt_vel`) from `own` (velocity `own_vel`), all world: drag and
## drop with Weapon data Real only, as the gun's own rounds fly.
func lead_point(own: Vector3, own_vel: Vector3, tgt: Vector3, tgt_vel: Vector3) -> Vector3:
	return _r.lead_point(own, own_vel, tgt, tgt_vel)


## The flight from `p0` at speed `s` to `a` from `t0` (the decoys: A cut at the `ground`): {p0, u, s, t0, t_end, A}.
func flight(t0: float, p0: Vector3, s: float, a: Vector3) -> Dictionary:
	return _r.flight(t0, p0, s, a, ground)


## A record's position at `now`.
func position(r: Dictionary, now: float) -> Vector3:
	return _r.position(r, now)


## The next pooled round is free (a busy one skips the shot, no ammo used).
func next_free() -> bool:
	return _r.next_free()


## One shot (FUN_00456d40 after the ammo checks): `p` jet origin, `muzzle` launch point, `vel` jet velocity, `a`
## aim point, `locked` the radar-locked unit key ("" none), `me` the shooter, `easy` Easy aiming, `only` a ground
## unit's round's only candidates (its target, docs/ai.md §14) in place of the query. Without candidates a weapon
## other than the gun flies only to the `ground` on its line to `a` (FUN_004d7690). Returns the round's pool slot,
## −1 when the pooled round is busy.
func fire(
	now: float,
	p: Vector3,
	muzzle: Vector3,
	vel: Vector3,
	a: Vector3,
	locked: String,
	me: String,
	easy: bool,
	only = null
) -> int:
	var b := _bodies()
	var shot := {
		"origin": p,
		"muzzle": muzzle,
		"velocity": vel,
		"aim": a,
		"locked": locked,
		"shooter": me,
		"easy_aiming": easy,
		"targets": PackedStringArray(only) if only != null else null,
	}
	var slot: int = _r.fire(now, shot, b[0], b[1], b[2], ground)
	_sync()
	return slot


## Advances the rounds to `now`; each detonation is handed to `detonate` before the next check sees the units.
func update(now: float) -> void:
	while flying_count() > 0:
		var b := _bodies()
		var d: Dictionary = _r.step(now, b[0], b[1], b[2], ground)
		_sync()
		if d.is_empty():
			return
		var r: Dictionary = pool[d.slot]
		match d.hit:
			"unit":
				detonate.call(r, d.pos, Array(d.candidates), _by_key.get(d.key, {}))
			"ground":
				detonate.call(r, d.pos, null, {"ground": true})
			_:
				detonate.call(r, d.pos, null, {})


func flying_count() -> int:
	return pool.filter(func(r): return r.flying).size()


## [keys, positions, half-spans] of the units now.
func _bodies() -> Array:
	var keys := PackedStringArray()
	var pos := PackedVector3Array()
	var spans := PackedFloat64Array()
	_by_key = {}
	for u in units.call() if units.is_valid() else []:
		keys.append(u.key)
		pos.append(u.pos)
		spans.append(float(u.get("half_span", 0.0)))
		_by_key[u.key] = u
	return [keys, pos, spans]


## A unit's half-span as drawn (m): half the X extent (across the wings; a model faces −Z) of its `model` at its scale
## (in World scale Original the Present scale, ×2 for most jets), kept in `ent` after the first call; 0 without a
## model. ponytail: a ground unit's width, also seen end-on; its length if strafing along it ever needs it.
static func half_span_of(ent: Dictionary, model: Node3D) -> float:
	if not ent.has("half_span") and model != null:
		ent["half_span"] = 0.5 * Gltf.model_aabb(model).size.x * model.scale.x
	return float(ent.get("half_span", 0.0))


## The pool records follow the slots in place (a landed round keeps its last flight, flying = false).
func _sync() -> void:
	var slots: Array = _r.slots()
	pool.resize(slots.size())
	flying = 0
	for i in slots.size():
		if pool[i] == null:
			pool[i] = {"flying": false}
		pool[i].flying = not slots[i].is_empty()
		flying += int(pool[i].flying)
		pool[i].merge(slots[i], true)
