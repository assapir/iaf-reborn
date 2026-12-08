# The original damage model's rules (docs/damage.md), independent of the scene: the blast formula,
# the damage-level thresholds, the AI-skill scaling and the player's systems-damage pick. The rules are Rust's
# (IafDamage, iaf_ai::damage); these are their GDScript faces, with the tables and the Preferences switches. The state
# machine that uses them is in mission_runtime.gd (hit / destroy / explode), the effects in
# terrain_view.gd / damage_effects.gd.
extends RefCounted

## MStatus+0x10 damage fraction thresholds (FUN_004a8da0): >= 1.0 (0x6030dc) -> level 5
## (destroyed / exploded), >= 0.8 (0x63f454) -> level 3 (fatally hit, "going down").
const DESTROY_AT := 1.0
const HIT_AT := 0.8
## A hit counts only when it adds at least 0.01 (0x603108) or destroys (FUN_004a97b0).
const MIN_STEP := 0.01
## AI skill (Preferences > Gameplay, pref +0x50): damage to units not on the player's side is scaled
## by 0.8 (Rookie, 0x63900c) / 0.9 (Normal, 0x639010) / 1.0 (Expert) in FUN_004642f0.
## Original bug, still in v1.1: that makes the enemies tougher on the easier levels (docs/damage.md §4.1).
## Preferences > Physics "fix_skill_damage" turns the scaling off (ours).
const SKILL_SCALE := [0.8, 0.9, 1.0]
static var no_skill_scale := false
## Damage smoke of a hit controlled aircraft (class 0x1c, FUN_004a9c60 / FUN_004a7de0): starts at
## damage >= 0.25 (0x6030b0); after 20 s (0x8321a0) it stops unless damage >= 0.5 (0x6030b4).
const SMOKE_AT := 0.25
const SMOKE_KEEP_AT := 0.5
const SMOKE_CHECK := 20.0

## Unit status states (MStatus+0xc).
const ALIVE := 1
const HIT := 3
const DESTROYED := 4
const EXPLODED := 5


## FUN_004642f0: damage of a blast at `point` with `power` and `radius` on a target at `pos` whose
## size is `size` (0 when it has none). Per axis the distance is reduced by the size (clamped at 0);
## outside the radius on any axis there is no damage, else
## |(dx - R)(dy - R)(dz - R)| * power / R^3 (= power at the centre, falling off per axis).
static func blast(pos: Vector3, size: float, point: Vector3, power: float, radius: float) -> float:
	var r := IafDamage.blast(pos, size, point, power, radius)
	if oracle() != null:
		oracle().check("dm_blast", r, _old().blast(pos, size, point, power, radius), [pos, size, point, power, radius])
	return r


## The rest of FUN_004642f0: scale by the AI skill for units not on the player's side, then
## returns [new damage fraction, destroyed]. `strength` = the target's damage object +4.
static func add_damage(damage: float, dmg: float, strength: float, enemy_of_player: bool, ai_level: int) -> Array:
	var r := IafDamage.add_damage(damage, dmg, strength, enemy_of_player, ai_level, no_skill_scale)
	if oracle() != null:
		oracle().check("dm_add", r, _old().add_damage(damage, dmg, strength, enemy_of_player, ai_level), [damage, dmg])
	return r


## FUN_004a97b0's count (mission_runtime.gd `_hit`): [new damage, destroyed, counted]; a hit counts when it destroys or
## adds at least MIN_STEP.
static func hit(old: float, dmg: float, strength: float, enemy_of_player: bool, ai_level: int) -> Array:
	var r := IafDamage.hit(old, dmg, strength, enemy_of_player, ai_level, no_skill_scale)
	if oracle() != null:
		_old()
		oracle().check("dm_hit", r, oracle().OldRuntime.hit(old, dmg, strength, enemy_of_player, ai_level), [old, dmg])
	return r


## FUN_004a8ae0 / FUN_004a8da0's level change on a unit in `state` (not EXPLODED): [requested, new state, store the
## damage (1 when 0..1), the state entered now (HIT, DESTROYED, EXPLODED; 0 none)].
static func transition(state: int, requested: int, damage: float, level: int) -> PackedInt64Array:
	var r := IafDamage.transition(state, requested, damage, level)
	if oracle() != null:
		var old: Array = oracle().OldRuntime.transition(state, requested, damage, level)
		oracle().check("dm_transition", Array(r), old, [state, requested, damage, level])
	return r


## FUN_004a9c60 on a unit left alive: [the controller's hit reaction runs (a controlled aircraft with damage), the
## damage smoke starts (from SMOKE_AT, no check running, not destroyed)].
static func alive_reaction(klass: int, damage: float, smoke_timer: bool, state: int) -> Array:
	var r := IafDamage.alive_reaction(klass, damage, smoke_timer, state)
	if oracle() != null:
		var old: Array = oracle().OldRuntime.alive_reaction(klass, damage, smoke_timer, state)
		oracle().check("dm_alive", r, old, [klass, damage, smoke_timer, state])
	return r


## FUN_005515d0's gate: the player's hit (`by_player`) on another unit (`on_player` false) of its side
## (`same_side`), of a class in FRIENDLY_VOICE_CLASSES, outside the voice window that started at `t0`.
static func friendly_call_due(
	by_player: bool, on_player: bool, same_side: bool, klass: int, now: float, t0: float
) -> bool:
	var r := IafDamage.friendly_call_due(by_player, on_player, same_side, klass, now, t0)
	if oracle() != null:
		var old: bool = oracle().OldRuntime.friendly_call_due(by_player, on_player, same_side, klass, now, t0)
		oracle().check("dm_gate", r, old, [by_player, on_player, same_side, klass, now, t0])
	return r


## The friendly-hit voice (FUN_005515d0): the classes that answer the player's hit on its own side (aircraft 1-3
## and 0x1c, vehicles 5 / 6, SAM sites 8-10, boats 0xf / 0x10; weapons, buildings, trees, radars and the rest do
## not), and the voice window (FUN_004d4020 on DAT_0083ffb0, built by FUN_00551540: 0..10 s, not random): after
## one call, no other for 10 s.
const FRIENDLY_VOICE_CLASSES := [1, 2, 3, 5, 6, 8, 9, 10, 0xf, 0x10, 0x1c]
const FRIENDLY_VOICE_WINDOW := 10.0


## Who says it (FUN_005515d0): the hit unit while it still flies (not state 4 / 5, control mode not 0: a fatal
## hit sets 0), else the shooter's brain partner (brain +0x44) by the same test, else the tower. Sound codes
## 0x33 / 0x34 / 0x35 (SoundProp rows Friendly2 / 3 / 4).
static func friendly_voice(target_flying: bool, partner_flying: bool) -> String:
	var r := IafDamage.friendly_voice(target_flying, partner_flying)
	if oracle() != null:
		oracle().check("dm_voice", r, _old().friendly_voice(target_flying, partner_flying))
	return r


## FUN_004a8da0: the level a damage fraction asks for (-1 = none, only stored).
static func level_for(damage: float) -> int:
	var r := IafDamage.level_for(damage)
	if oracle() != null:
		oracle().check("dm_level", r, _old().level_for(damage), damage)
	return r


# --- the player's systems (player controller damage, FUN_0044d590 -> FUN_0045cd80 -> FUN_0044d760) ----

## Damage codes (FUN_0044d760): the console text (the left / right variant for twin-engine jets) and the
## other flags a code sets. Flag n = damage page row (FUN_0052bc00, cockpit state +0x558 + 4n).
const SYSTEMS := {
	1: {"text": "ECM damage"},
	2: {"text": "Engine cut out - restart throttle", "twin": "Left engine cut out - restart throttle", "also": [8]},
	3: {"text": "Engine cut out - restart throttle", "twin": "Right engine cut out - restart throttle", "also": [9]},
	4: {"text": "Flaps damage"},
	5: {"text": "Air brakes damage"},
	6: {"text": ""},
	7: {"text": "Gear damage"},
	8: {"text": "After burner damage", "twin": "Left After burner damage"},
	9: {"text": "After burner damage", "twin": "Right After burner damage"},
	10: {"text": "Fuel leak - reduce throttle"},
	11: {"text": "Instuments damage"},
	12: {"text": "Hud damage"},
	13: {"text": "Gun damage"},
	14: {"text": "RWR damage"},
	15: {"text": "Radar damage"},
	16: {"text": "Engine on fire - use extinguisher", "twin": "Left engine on fire - use extinguisher", "also": [8]},
	17: {"text": "Engine on fire - use extinguisher", "twin": "Right engine on fire - use extinguisher", "also": [9]},
	18: {"text": "Hydraulic control"},
	19: {"text": "Main generator failure", "also": [15, 14]},
	20: {"text": "Weapon systems damage"},
	21: {"text": "Total generator failure", "also": [15, 20, 14, 1, 11, 12]},
	22: {"text": "Engine permanent damage", "twin": "Left Engine permanent damage", "also": [8]},
	23: {"text": "Engine permanent damage", "twin": "Right Engine permanent damage", "also": [9]},
	24: {"text": "Total flight control"},
}


## FUN_0045cf20: may system `n` be damaged. `twin` = twin-engine jet (controller +8 -> +0x24),
## `player` = the player's own jet, `ecm` = ECM fitted (FUN_004581d0), `cut_out` = +0x70 (an engine
## cut-out was picked), `flags` = the damage flags (index 0..24).
static func system_allowed(n: int, flags: Array, twin: bool, player: bool, ecm: bool, cut_out: bool) -> bool:
	var r := IafDamage.system_allowed(n, flags, twin, player, ecm, cut_out)
	if oracle() != null:
		oracle().check("dm_allowed", r, _old().system_allowed(n, flags, twin, player, ecm, cut_out), [n, flags])
	return r


## FUN_0045cd80: which system a hit that left the jet at `damage` (0 < damage < 1) breaks; 0 = none.
## Returns [code, cut_out]. `rand` returns the CRT rand() (0..32767). Quirk kept: picking 2 or 3 sets
## the cut-out flag before the test, and the test refuses 2 once that flag is set and 3 always, so an
## engine cut-out never happens; the search then steps to a neighbour.
static func pick_system(
	damage: float, flags: Array, twin: bool, player: bool, ecm: bool, cut_out: bool, rand: Callable
) -> Array:
	if oracle() == null:
		return IafDamage.pick_system(damage, flags, twin, player, ecm, cut_out, rand)
	var drawn := []
	var rec := func():
		drawn.append(rand.call())
		return drawn[-1]
	var r := IafDamage.pick_system(damage, flags, twin, player, ecm, cut_out, rec)
	var old: Array = _old().pick_system(damage, flags, twin, player, ecm, cut_out, oracle().replay(drawn))
	oracle().check("dm_pick", r, old, [damage, flags, twin, player, ecm, cut_out, drawn])
	return r


# --- the destruction motion (motion 0x14, DestructionMotion.cpp; FUN_004a8100 -> FUN_00465c19) ------


## Mover kinds (mover +0x58, FUN_00465f83) by unit class.
static func mover_kind(klass: int) -> int:
	var r := IafDamage.mover_kind(klass)
	if oracle() != null:
		oracle().check("dm_kind", r, _old().mover_kind(klass), klass)
	return r


## Gravity of the fall: 4 g for fixed-wing aircraft (0x63d0e4), none for boats, else 1 g.
const G := 9.806
const FIXED_WING_G := 39.224
## The end check runs every 0.5 s (StopDestructionMotionEvent, 0x8320f0): at 2 m above the ground
## or less (0x602db0) the wreck is snapped to the terrain, explodes and goes to state 5.
const FALL_CHECK := 0.5
const FALL_IMPACT_AGL := 2.0
## FlightModel/pitchEpsilon (5°, 0x8320f8): a falling jet's nose goes to -(90° - ε) at 18°/s.
const PITCH_EPS := 5.0
## Original bug kept: a falling fixed-wing aircraft's heading reads 0 (north) — the heading output is
## only written on the helicopter path (docs/damage.md §3). true = keep its heading (Preferences >
## Physics "fix_fall_heading").
static var fall_keep_heading := false


## FUN_004971ae: start the fall of a unit of `klass` at `pos` (world X, Y, alt), attitude `angles`
## (pitch, roll, heading, degrees), velocity `vel` (world m/s), terrain height `ground`. Returns the
## motion; "timer" = whether the 0.5 s end check runs (fixed-wing aircraft and helicopters only:
## the others stay at state 3 where they are).
static func fall_start(
	klass: int, pos: Vector3, angles: Vector3, vel: Vector3, ground: float, rand: Callable
) -> Dictionary:
	if oracle() == null:
		return IafDamage.fall_start(klass, pos, angles, vel, ground, rand)
	var drawn := []
	var rec := func():
		drawn.append(rand.call())
		return drawn[-1]
	var r := IafDamage.fall_start(klass, pos, angles, vel, ground, rec)
	var old: Dictionary = _old().fall_start(klass, pos, angles, vel, ground, oracle().replay(drawn))
	oracle().check("dm_fall_start", r, old, [klass, pos, angles, vel, ground, drawn])
	return r


## FUN_00497b7c: position (world) and attitude (pitch, roll, heading, degrees) `tau` s into the fall;
## the terrain clamp (z >= terrain where the terrain is above 0.1 m) is the caller's.
static func fall_at(m: Dictionary, tau: float) -> Array:
	var r := IafDamage.fall_at(m, tau, fall_keep_heading)
	if oracle() != null:
		oracle().check("dm_fall_at", r, _old().fall_at(m, tau), [m, tau])
	return r


## The damage object's strength (hit points, damage object +4): bdb Objects 0x56e (the type record
## +0x28, spawner FUN_004b7ea3 @4b7ec4), or the class init's 10.0 when it is 0.
static func strength_of(obj: Dictionary) -> float:
	var r := IafDamage.strength_of(obj)
	if oracle() != null:
		oracle().check("dm_strength", r, _old().strength_of(obj), obj.get("0x56e"))
	return r


## The unit's size used by the blast formula (entity+8 -> +0x4c): half the spawn radius, which is
## bdb Objects 0x564 (type record +0x30; FUN_004b7634), 5.0 when <= 0 (always for fire sensors,
## class 0x12).
static func size_of(obj: Dictionary) -> float:
	var r := IafDamage.size_of(obj)
	if oracle() != null:
		oracle().check("dm_size", r, _old().size_of(obj), [obj.get("0x564"), obj.get("0x5aa")])
	return r


## Collision groups / masks (entity+0x18 collider, FUN_0043b1c0) by class: [group, mask]. A unit A
## collides with B when (B.group & A.mask) != 0 and the centres are closer than B's radius
## (FUN_0043c140). Runways and their lights (type 450) are not registered, nor trees, sensors,
## parachutes.
static func collider(klass: int, type_code: int) -> Array:
	var r := IafDamage.collider(klass, type_code)
	if oracle() != null:
		oracle().check("dm_collider", r, _old().collider(klass, type_code), [klass, type_code])
	return r


# --- IAF_AI_CHECK=1: the old GDScript rules beside the Rust ones -------------------------------------

static var _oracle_state := 0  # 0 not asked yet, 1 on, 2 off
static var _oracle = null


## The old rules (tests/godot/oracle_a.gd), loaded on first use; null without IAF_AI_CHECK=1.
static func oracle():
	if _oracle_state == 0:
		_oracle_state = 2
		if OS.get_environment("IAF_AI_CHECK") == "1":
			_oracle_state = 1
			_oracle = load("res://../tests/godot/oracle_a.gd")
	return _oracle


## The old damage model with this one's Preferences switches.
static func _old():
	var d = oracle().OldDamage
	d.no_skill_scale = no_skill_scale
	d.fall_keep_heading = fall_keep_heading
	return d
