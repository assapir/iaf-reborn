# IAF_AI_CHECK=1: the 1998 game's damage model (shared/mission/damage_model.gd) and mission runtime rules
# (shared/mission/mission_runtime.gd) as they were in GDScript before their move to Rust (IafDamage, IafMissionRules),
# run beside the Rust ones on the same inputs (the CRT draws the Rust call made replayed). Each difference prints
# "AICHECK MISMATCH <rule>: …" through ai_oracle.gd's OldModel.count; the runtime's end prints the counts (`report`).
# test_oracle_a.gd sweeps them over many inputs and every mission.
extends RefCounted

const AiOracle := preload("res://../tests/godot/ai_oracle.gd")


## Counts one comparison of `rule`: `new` (Rust) against `old` (GDScript), same types and values throughout.
static func check(rule: String, new, old, what = null) -> bool:
	var ok := same(new, old)
	AiOracle.OldModel.count(rule, ok, "%s: new %s old %s" % [str(what), str(new), str(old)] if not ok else "")
	return ok


## check() for a result that hands out the caller's own records: each value (a Dictionary's, or player_flight's
## entity) is the same object as the old one's.
static func check_same(rule: String, new: Dictionary, old: Dictionary, what = null) -> bool:
	var ok := same(new, old)
	for k in new:
		if ok and (new[k] is Dictionary or new[k] is Array):
			ok = is_same(new[k], old[k])
	AiOracle.OldModel.count(rule, ok, "%s: new %s old %s" % [str(what), str(new), str(old)] if not ok else "")
	return ok


## check() for entity(): equal, and the mission record's slots and armament shared as before.
static func check_entity(new: Dictionary, old: Dictionary, what = null) -> bool:
	var ok := same(new, old)
	for k in ["armament", "slots"]:
		if ok and (old[k] is Array or old[k] is Dictionary):
			ok = is_same(new[k], old[k]) if not old[k].is_empty() else true
	AiOracle.OldModel.count("mr_entity", ok, "%s: new %s old %s" % [str(what), str(new), str(old)] if not ok else "")
	return ok


## Deep equality with the types: an int is not a float, a Dictionary's keys in the same order.
static func same(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not same(a[i], b[i]):
				return false
		return true
	if a is Dictionary:
		if a.size() != b.size() or not same(a.keys(), b.keys()):
			return false
		for k in a:
			if not same(a[k], b[k]):
				return false
		return true
	return a == b


## A rand Callable that hands out `drawn` again in order.
static func replay(drawn: Array) -> Callable:
	var i := [0]
	return func():
		i[0] += 1
		return drawn[i[0] - 1]


## Prints this file's rules' counts (theirs start with "dm_" and "mr_").
static func report() -> void:
	for rule in AiOracle.OldModel.counts:
		if String(rule).begins_with("dm_") or String(rule).begins_with("mr_"):
			var c: Array = AiOracle.OldModel.counts[rule]
			print("AICHECK %s %d compared, %d mismatches" % [rule, c[0], c[1]])


## The old damage_model.gd (its static flags passed in by the callers' copies below).
class OldDamage:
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
		if radius <= 0.0:
			return 0.0
		var d := (pos - point).abs()
		for i in 3:
			d[i] = maxf(d[i] - size, 0.0)
			if d[i] > radius:
				return 0.0
		return absf((d.x - radius) * (d.y - radius) * (d.z - radius)) * power / (radius * radius * radius)

	## The rest of FUN_004642f0: scale by the AI skill for units not on the player's side, then
	## returns [new damage fraction, destroyed]. `strength` = the target's damage object +4.
	static func add_damage(damage: float, dmg: float, strength: float, enemy_of_player: bool, ai_level: int) -> Array:
		if enemy_of_player and ai_level >= 0 and ai_level < 2 and not no_skill_scale:
			dmg *= SKILL_SCALE[ai_level]
		if strength <= dmg:
			return [1.0, true]
		if strength != 0.0:
			damage += dmg / strength
		if damage >= DESTROY_AT:
			return [1.0, true]
		return [damage, false]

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
		if target_flying:
			return "VOC_TARGET_SAY_FRIENDLY_HIT"
		return "VOC_WINGMAN_SAY_FRIENDLY_HIT" if partner_flying else "VOC_TOWER_SAY_FRIENDLY_HIT"

	## FUN_004a8da0: the level a damage fraction asks for (-1 = none, only stored).
	static func level_for(damage: float) -> int:
		if damage >= DESTROY_AT:
			return EXPLODED
		if damage >= HIT_AT:
			return HIT
		return -1

	# --- the player's systems (player controller damage, FUN_0044d590 -> FUN_0045cd80 -> FUN_0044d760) ----

	## Damage codes (FUN_0044d760): the console text (the left / right variant for twin-engine jets) and the
	## other flags a code sets. Flag n = damage page row (FUN_0052bc00, cockpit state +0x558 + 4n).
	const SYSTEMS := {
		1: {"text": "ECM damage"},
		2: {"text": "Engine cut out - restart throttle", "twin": "Left engine cut out - restart throttle", "also": [8]},
		3:
		{"text": "Engine cut out - restart throttle", "twin": "Right engine cut out - restart throttle", "also": [9]},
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
		16:
		{"text": "Engine on fire - use extinguisher", "twin": "Left engine on fire - use extinguisher", "also": [8]},
		17:
		{"text": "Engine on fire - use extinguisher", "twin": "Right engine on fire - use extinguisher", "also": [9]},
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
		if not twin and n in [9, 3, 0x17, 0x11]:
			return false
		if not player and n in [3, 2, 7, 5]:
			return false
		if n == 1 and not ecm:
			return false
		if cut_out and n == 2:
			return false
		if n == 3:
			return false
		if n != 2:
			return true
		return not (flags[9] or flags[0x17] or flags[0x11])

	## FUN_0045cd80: which system a hit that left the jet at `damage` (0 < damage < 1) breaks; 0 = none.
	## Returns [code, cut_out]. `rand` returns the CRT rand() (0..32767). Quirk kept: picking 2 or 3 sets
	## the cut-out flag before the test, and the test refuses 2 once that flag is set and 3 always, so an
	## engine cut-out never happens; the search then steps to a neighbour.
	static func pick_system(
		damage: float, flags: Array, twin: bool, player: bool, ecm: bool, cut_out: bool, rand: Callable
	) -> Array:
		if damage <= 0.0:
			return [0, cut_out]
		var n := 0
		var tries := 0
		while true:
			if tries > 9:
				break
			if tries + 1 < 9:
				if damage < 0.33:
					n = rand.call() % 6
				elif damage < 0.66:
					n = rand.call() % 9 + 5
				else:
					n = rand.call() % 12 + 13
			else:
				n = rand.call() % 24
			if n == 2 or n == 3:
				cut_out = true
			if n > 0 and n < 25 and (flags[n] or not system_allowed(n, flags, twin, player, ecm, cut_out)):
				var step := 1 if rand.call() % 2 == 1 else -1
				if n < 0x17 and n != 1 and n - 1 >= 0:
					n += step
				while (
					n > 0
					and n < 0x17
					and n != 1
					and n - 1 >= 0
					and (not system_allowed(n, flags, twin, player, ecm, cut_out) or flags[n])
				):
					n += step
			if n >= 0 and n < 25 and flags[n]:
				n = 0
			tries += 1
			if n != 0:
				break
		if n < 0 or n > 24 or not system_allowed(n, flags, twin, player, ecm, cut_out):
			n = 0
		return [n, cut_out]

	# --- the destruction motion (motion 0x14, DestructionMotion.cpp; FUN_004a8100 -> FUN_00465c19) ------

	## Mover kinds (mover +0x58, FUN_00465f83) by unit class.
	static func mover_kind(klass: int) -> int:
		if klass in [5, 6, 8, 9, 10, 11]:
			return 1  # ground vehicles, SAM, AAA, radar
		if klass in [3, 0x1c]:
			return 2  # fixed-wing aircraft (the player too)
		if klass in [1, 2]:
			return 3  # helicopters
		if klass in [0xf, 0x10]:
			return 4  # boats
		if klass >= 0x16 and klass <= 0x1a:
			return 5
		if klass == 7:
			return 6
		return 7  # buildings, trees, sensors …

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
		var kind := mover_kind(klass)
		var u := func(): return float(rand.call()) / 32767.0
		var m := {
			"kind": kind,
			"p0": pos,
			"a0": angles,
			"v0": Vector3.ZERO,
			"t": 0.0,
			"T": 0.1,
			"s": (u.call() - 0.5) * 2.0,
			"timer": false,
			"n": 0,
			"yaw_rate": 0.0
		}
		match kind:
			1, 4, 6:
				# (a, b) = (0.5, 1.0): T = a + (b - a)·U; no motion (the hop velocity is overwritten by 0).
				m.T = 0.5 + 0.5 * u.call()
			2, 3:
				var v := vel
				if kind == 3:
					v.z = clampf(v.z, -10.0, 10.0)
				m.v0 = v
				var h := pos.z + 10.0
				var over_water := ground < 0.1 and kind in [3, 4]
				if h > 0.0 or over_water:
					m.T = 1e8 if kind == 2 else (v.z + sqrt(maxf(v.z * v.z + 19.612 * h, 0.0))) / G
				if m.T <= 0.0:
					m.T = 0.1
				m.timer = true
				m.n = int(3.0 * u.call())
				m.yaw_rate = u.call() * PI
			_:
				m.v0 = vel
		if kind == 2 and angles.x > -85.0 and angles.x < 90.0:
			m.s = -1.0
		return m

	## FUN_00497b7c: position (world) and attitude (pitch, roll, heading, degrees) `tau` s into the fall;
	## the terrain clamp (z >= terrain where the terrain is above 0.1 m) is the caller's.
	static func fall_at(m: Dictionary, tau: float) -> Array:
		var az := -FIXED_WING_G if m.kind == 2 else (0.0 if m.kind == 4 else -G)
		var p: Vector3 = m.p0 + m.v0 * tau + Vector3(0, 0, 0.5 * az * tau * tau)
		var a: Vector3 = m.a0
		var s: float = m.s
		match m.kind:
			2:
				var roll := a.y + rad_to_deg(s * PI * tau)
				# The nose goes to -(90° - ε) at π/10 rad/s; a unit already beyond -85° / 90° with s > 0
				# snaps to -95°.
				var pitch := move_toward(a.x, -(90.0 - PITCH_EPS), 18.0 * tau)
				if not (a.x > -85.0 and a.x < 90.0) and s > 0.0:
					pitch = -95.0
				a = Vector3(pitch, roll, a.z if fall_keep_heading else 0.0)
			3:
				if tau < m.T:
					var th := deg_to_rad(a.x)
					var w: float = (m.n * TAU - s * th) / m.T
					a = Vector3(
						rad_to_deg(th + s * w * tau), a.y * (1.0 - tau / m.T), a.z + rad_to_deg(s * m.yaw_rate * tau)
					)
				else:
					a = Vector3(a.x, a.y, 0.0)
		return [p, a]

	## The damage object's strength (hit points, damage object +4): bdb Objects 0x56e (the type record
	## +0x28, spawner FUN_004b7ea3 @4b7ec4), or the class init's 10.0 when it is 0.
	static func strength_of(obj: Dictionary) -> float:
		var v := float(obj.get("0x56e", 0))
		return v if v != 0.0 else 10.0

	## The unit's size used by the blast formula (entity+8 -> +0x4c): half the spawn radius, which is
	## bdb Objects 0x564 (type record +0x30; FUN_004b7634), 5.0 when <= 0 (always for fire sensors,
	## class 0x12).
	static func size_of(obj: Dictionary) -> float:
		var r := float(obj.get("0x564", 0))
		if int(obj.get("0x5aa", -1)) == 0x12 or r <= 0.0:
			r = 5.0
		return 0.5 * r

	## Collision groups / masks (entity+0x18 collider, FUN_0043b1c0) by class: [group, mask]. A unit A
	## collides with B when (B.group & A.mask) != 0 and the centres are closer than B's radius
	## (FUN_0043c140). Runways and their lights (type 450) are not registered, nor trees, sensors,
	## parachutes.
	static func collider(klass: int, type_code: int) -> Array:
		if klass in [1, 2, 3, 0x1c]:
			return [2, 0x1b]
		if klass in [5, 6]:
			return [8, 0]
		if klass in [8, 9, 10, 0xb] or (klass in [0xc, 0xd] and type_code != 450):
			return [1, 0]
		if klass in [0xf, 0x10]:
			return [0x10, 0]
		if klass >= 0x16 and klass <= 0x1a:
			return [4, 0x19]
		return []


## The old mission_runtime.gd rules (Settings.jet_id >= 0 passed in as `jet_picked`).
class OldRuntime:
	static func into_wind(m: Dictionary) -> void:
		for e in m.get("entities", {}).get("items", []):
			if not (e is Dictionary) or not e.has("0x2e4"):
				continue
			var q := IafBases.lineup_into_wind(
				float(e["0x2e4"]), float(e["0x2ee"]), float(e.get("0x2f8", 0)), float(e.get("0x302", 0))
			)
			if not q.is_empty():
				e["0x2e4"] = q[0]
				e["0x2ee"] = q[1]
				e["0x302"] = q[3]

	static func move_with_bases(m: Dictionary) -> void:
		if String(m.get("frame", "")) == "real":
			return
		for e in m.get("entities", {}).get("items", []):
			if not (e is Dictionary) or (float(e.get("0x2e4", -1)) < 0 and float(e.get("0x2ee", -1)) < 0):
				continue
			var mv := Settings.base_moved(float(e["0x2e4"]), float(e["0x2ee"]))
			if mv.is_empty():
				continue
			e["0x2e4"] = mv[0]
			e["0x2ee"] = mv[1]
			e["0x2f8"] = float(e.get("0x2f8", 0)) + mv[4]
			e["0x302"] = fposmod(float(e.get("0x302", 0)) + mv[2], 360.0)
			e["base_scale"] = mv[3]
		for kind in ["paths", "formations"]:
			for p in m.get(kind, {}).get("items", []):
				for q in p.get("points", []):
					var mv := Settings.base_moved(float(q[1]), float(q[2]))
					if not mv.is_empty():
						q[1] = mv[0]
						q[2] = mv[1]
						q[3] = float(q[3]) + mv[4]

	static func bdb_objects(bdb: Dictionary) -> Dictionary:
		var out := {}
		for o in bdb.get("objects", {}).get("items", []):
			out[int(o["0x1e"])] = o
		return out

	static func spawned(mission: Dictionary, jet_picked: bool) -> Dictionary:
		var out := {}
		for e in mission.get("entities", {}).get("items", []):
			if not (e is Dictionary) or int(e.get("0x14", 0)) != 0:
				continue
			var name := String(e.get("0x2bc", "")).to_lower()
			if jet_picked and name.begins_with("player") and name.right(1).to_int() > 1:
				continue
			out[int(e.get("0x1e", -1))] = e
		return out

	static func flight_slots(mission: Dictionary, jet_picked: bool) -> Dictionary:
		var objs := spawned(mission, jet_picked)
		var formations: Array = mission.get("formations", {}).get("items", [])
		var number := func(f: Dictionary) -> int:  # FUN_005bd2b0: 1..10 kept, -1 -> 8
			var n := int(f.get("0x3f2", 0))
			return 8 if n == -1 else (n if n >= 1 and n <= 10 else 0)
		var exists := {}
		var next := 7
		var by_id := {}
		for f in formations:
			by_id[int(f.get("0x1e", -1))] = f
		for id in 50:
			var f: Dictionary = by_id.get(id, {})
			if f.get("members", []).slice(0, 2).any(func(m): return objs.has(int(m.get("0x41a", -1)))):
				var n: int = number.call(f)
				if n >= 1 and n <= 6:
					exists[n] = true
				else:
					exists[next] = true
					next += 1
		var order := range(formations.size())
		order.sort_custom(
			func(i, j):
				var bi := int(formations[i].get("0x1e", -1)) >> 4
				var bj := int(formations[j].get("0x1e", -1)) >> 4
				return bi < bj or (bi == bj and i > j)
		)
		var out := {}
		for k in range(1, 11):
			if exists.has(k):
				for i in order:
					if number.call(formations[i]) == k:
						out[int(formations[i].get("0x1e", -1))] = k
						break
		return out

	static func player_flight(mission: Dictionary, wanted: int, jet_picked: bool) -> Dictionary:
		var by_id := spawned(mission, jet_picked)
		var leader := func(f: Dictionary) -> Dictionary:
			var members: Array = f.get("members", [])
			return by_id.get(int(members[0].get("0x41a", -1)), {}) if not members.is_empty() else {}
		var formations: Array = mission.get("formations", {}).get("items", [])
		if wanted >= 1 and wanted <= 4:
			for f in formations:
				if int(f.get("0x3f2", 0)) == wanted:
					var e: Dictionary = leader.call(f)
					if not e.is_empty():
						return {"flight": wanted, "entity": e}
		for id in [1, 2, 3, 4]:
			for f in formations:
				if int(f.get("0x1e", -1)) == id:
					var e: Dictionary = leader.call(f)
					if not e.is_empty():
						return {"flight": int(f.get("0x3f2", 0)), "entity": e}
					break
		return {}

	static func entity(e: Dictionary, key: String, fi: int, is_player: bool) -> Dictionary:
		return {
			"key": key,
			"name": String(e.get("0x2bc", "")),
			"file": fi,
			"id": int(e["0x1e"]),
			"world": Vector3(float(e["0x2e4"]), float(e["0x2ee"]), float(e.get("0x2f8", 0))),
			"role": int(e.get("0x32a", 2)),
			"mission_ctl": int(e.get("0x320", 0)) & 1 == 1,
			"slots": e.get("slots", []),
			"watched": int(e.get("0xac", -1)),
			"sensor": true,
			"alive_scenario": true,
			"state": 1,
			"visible": true,
			"node": null,
			"player": is_player,
			"lists": [_list(e.get("scripts0", {})), _list(e.get("scripts1", {}))],
			"current": [-1, -1],
			"path": null,
			"type": int(e.get("0x2c6", -1)),
			"control": 3 if is_player else (2 if int(e.get("0x320", 0)) & 1 == 1 else 1),
			"side": int(e.get("0x2d0", 0)),
			"heading": float(e.get("0x302", 0)),
			"vel": Vector3.ZERO,
			"fall": null,
			"combat": true,
			"brain": _brain_of(e),
			"armament": e.get("armament"),
			# State +0x44, known to the player (entity 0x35c; the player's radar sets it too): the TSDs show the unit.
			"known": int(e.get("0x35c", 0)) != 0,
			# World scale Real: the scale its base took (move_with_bases; 1 elsewhere).
			"base_scale": float(e.get("base_scale", 1.0)),
			# The combat logbook's (_init_damage, _hit): its record's id, the keys of who hit it, the last hit's kind.
			"unit": "",
			"hit_by": {},
			"hit_kind": "",
		}

	static func _brain_of(e: Dictionary) -> int:
		return int(e.get("0x2da", -1))

	static func _init_damage(ent: Dictionary, obj: Dictionary) -> void:
		ent.klass = int(obj.get("0x5aa", -1))
		# Its record's id (bdb Objects 0x514: "mig29a", "target_t72"; a site part's name): the combat logbook's type.
		ent.unit = String(obj.get("0x514", ""))
		ent.type_code = int(obj.get("0x5b4", -1))
		ent.strength = OldDamage.strength_of(obj)
		ent.size = OldDamage.size_of(obj)
		ent.damageable = true
		# bdb Objects 0x58c: the unit gets a collider (FUN_004b8118, docs/damage.md §7).
		ent.collidable = int(obj.get("0x58c", 0)) != 0
		# Ours (the sim's units, modern-iaf/docs/data-formats.md §3): the sensor reach combat.gd sensor_nm takes first.
		if obj.has("radar_km"):
			ent.radar_km = float(obj.radar_km)
		if obj.has("hardness_m"):
			ent.hardness_m = float(obj.hardness_m)
		ent.damage = 0.0
		ent.requested = -1
		ent.killer = {}
		ent.hit_by = {}
		ent.hit_kind = ""
		ent.shield = false
		ent.smoke = false
		ent.smoke_timer = false

	static func _scenery_target(ent: Dictionary, e: Dictionary) -> void:
		var h := float(e.get("scenery_height", 0.0))
		ent.scenery = String(e.scenery)
		ent.scenery_area = float(e.get("scenery_area", 0.0))
		ent.size = maxf(ent.size, maxf(sqrt(float(e.get("scenery_area", 0.0))) / 2.0, h / 2.0))
		ent.lift = h / 2.0

	static func _list(obj: Dictionary) -> Dictionary:
		var out := {}
		for sc in obj.get("items", []):
			out[int(sc.get("raw10", -1))] = sc
		return out

	static func mission_bonus(id: int) -> int:
		var ibx := Settings.load_ibx(Settings.own_dir().path_join("resource/missions/scores.ibx"))
		for section in ibx:
			if section.to_lower() == "missbonus" and ibx[section].has(str(id)):
				return ibx[section][str(id)].to_int()
		return 0

	static func condition(counters: Dictionary, conds: Array) -> bool:
		for c in conds:
			var k := int(c.get("0x3de", -1))
			if not counters.has(k):
				continue
			var v: int = counters[k]
			var x := int(c.get("0x3ca", 0))
			var ok: bool
			match int(c.get("0x3d4", -1)):
				0:
					ok = v == x
				1:
					ok = v > x
				2:
					ok = v < x
				3:
					ok = v >= x
				4:
					ok = v <= x
				5:
					ok = v != x
				_:
					ok = false
			if not ok:
				return false
		return true

	static func counter_action(counters: Dictionary, c: Dictionary) -> void:
		var k := int(c.get("0x3de", -1))
		if not counters.has(k):
			return
		var x := int(c.get("0x3ca", 0))
		match int(c.get("0x3d4", -1)):
			6:
				counters[k] = x
			7:
				counters[k] += x
			8:
				counters[k] -= x
			9:
				counters[k] -= 1
			10:
				counters[k] += 1

	static func tally(entities: Dictionary, p: Dictionary) -> Array:
		var kills: Array = []
		var losses: Array = []
		for ent in entities.values():
			if ent.state != OldDamage.DESTROYED and ent.state != OldDamage.EXPLODED:
				continue
			var own: bool = ent.side == 1 if p.is_empty() else ent.side == p.side
			(losses if own else kills).append([ent.type_code, ent.klass])
		return [kills, losses]

	static func open_debriefs(entities: Dictionary) -> Array:
		var out := []
		for ent in entities.values():
			if (
				ent.state != OldDamage.DESTROYED
				and ent.state != OldDamage.EXPLODED
				and ent.get("alive_scenario", false)
			):
				var slot: Dictionary = ent.slots[2] if 2 < ent.slots.size() else {}
				var id := int(slot.get("0x33e", 0))
				if id > 0:
					out.append([ent.file, id])
		return out

	static func debrief_bonus(bonus: int, passed: bool) -> int:
		return bonus if passed else int(-0.5 * bonus)

	static func mc_headline(ibx: Dictionary, mc_score: Array, by_kills: bool, passed: bool, player_red: int) -> Array:
		var sec := {}
		for k in ibx:
			if String(k).to_lower() == "debrief":
				sec = ibx[k]
		var text := func(key: String, def: String) -> String:
			for k in sec:
				if String(k).to_lower() == key.to_lower():
					return String(sec[k])
			return def
		var blue_won: bool = mc_score[1] < mc_score[0] if by_kills else passed
		if by_kills and not blue_won and mc_score[0] == mc_score[1]:
			return [text.call("Draw", "Red team/Blue team draw.") + "\n\n\n\n", 0]
		var head := ""
		var result := 0
		if player_red >= 0:
			result = 1 if blue_won != (player_red == 1) else 0
			head = text.call("Congratulations", "Congratulations,") if result else text.call("Too_Bad", "Too bad,")
			head += " "
		if blue_won:
			head += text.call("blue_team_won", "blue team won.")
		else:
			head += text.call("red_team_won", "red team won.")
		return [head + "\n\n\n\n", result]

	static func friendly_call_due(
		by_player: bool, on_player: bool, same_side: bool, klass: int, now: float, t0: float
	) -> bool:
		if not by_player or on_player or not same_side:
			return false
		if not klass in OldDamage.FRIENDLY_VOICE_CLASSES:
			return false
		return not (now >= t0 and now <= t0 + OldDamage.FRIENDLY_VOICE_WINDOW)

	static func hit(old: float, dmg: float, strength: float, enemy: bool, ai_level: int) -> Array:
		var r := OldDamage.add_damage(old, dmg, strength, enemy, ai_level)
		var new: float = r[0]
		var kill: bool = r[1]
		return [new, kill, kill or not (new - old < OldDamage.MIN_STEP)]

	static func transition(state: int, requested: int, damage: float, level: int) -> Array:
		if level >= 1 and level <= 5:
			requested = level
		else:
			var l := OldDamage.level_for(damage)
			if l > 0:
				requested = l
		var store := 1 if damage >= 0.0 and damage <= 1.0 else 0
		var entered := 0
		match requested:
			OldDamage.HIT:
				if state == OldDamage.ALIVE:
					entered = OldDamage.HIT
			OldDamage.DESTROYED:
				if state == OldDamage.ALIVE or state == OldDamage.HIT:
					entered = OldDamage.DESTROYED
			OldDamage.EXPLODED:
				if state == OldDamage.ALIVE or state == OldDamage.HIT:
					entered = OldDamage.EXPLODED
		return [requested, entered if entered != 0 else state, store, entered]

	static func alive_reaction(klass: int, damage: float, smoke_timer: bool, state: int) -> Array:
		if klass != 0x1c or damage <= 0.0:
			return [false, false]
		return [
			true,
			(
				damage >= OldDamage.SMOKE_AT
				and not smoke_timer
				and state != OldDamage.EXPLODED
				and state != OldDamage.DESTROYED
			)
		]
