# IAF_AI_CHECK=1: the AI's per-frame rules as they were in GDScript before their move to Rust (docs/ai.md §27.5), run
# beside the Rust ones on the same inputs; every difference prints "AICHECK MISMATCH <rule>: …", and the AI's end
# prints how many results each rule compared ("AICHECK <rule> <n> compared, <m> mismatches"). Not a test: the game
# loads it only with the variable set (ai_flights.gd `oracle`, aircraft_model.gd `_old`); test_ai_oracle.gd sweeps
# OldModel against IafModelPose.
#   - OldModel: aircraft_model.gd's ramps and part_pose (FUN_005a09c0), with its own state (the levers, the rotor);
#   - pick_aa: ai_flights.gd `_pick_aa` without its selection;
#   - scan: combat.gd `_scan` (FUN_004af300);
#   - threat: ai_flights.gd `_threat_of`'s nearest;
#   - ai: IafAi.foe / radar_track against IafAi.state.
extends RefCounted

const Combat := preload("res://shared/ai/combat.gd")


static func _count(rule: String, ok: bool, what := "") -> void:
	OldModel.count(rule, ok, what)


func report() -> void:
	for rule in OldModel.counts:
		print("AICHECK %s %d compared, %d mismatches" % [rule, OldModel.counts[rule][0], OldModel.counts[rule][1]])


## The old aircraft_model.gd ramps and poses.
class OldModel:
	const FLAPS_MAX := 0.29275
	const F16_FLAPS_FACTOR := 0.33
	const GEAR_MAX := 1.569
	const SPEED_BRAKE_MAX := 0.855
	const HOOK_MAX := 0.7855
	const RUDDER_MAX := 0.3926
	const ELEVATOR_MAX := 0.5236
	const AILERON_MAX := 0.7855
	const RATE_CONFIG := 0.5
	const RATE_SURFACE := 0.7
	const BAY_MAX := 1.4
	const RATE_BAY := 3.0
	const EPS := 1e-5
	const LDG_DOORS_UP := 0x94
	const AI_KEYS := [
		"stick_x", "stick_y", "rudder", "flaps", "gear_down", "brakes", "gear", "on_ground", "afterburner", "rpm", "tef"
	]

	## The rules compared (every rule's, kept here): name -> [compared, mismatches].
	static var counts := {}

	static func count(rule: String, ok: bool, what := "") -> void:
		var c: Array = counts.get_or_add(rule, [0, 0])
		c[0] += 1
		if not ok:
			c[1] += 1
			if c[1] <= 20:
				print("AICHECK MISMATCH %s: %s" % [rule, what])

	var type_code := 100
	var ramps := {
		"flaps": 0.0,
		"gear": GEAR_MAX,
		"speed_brake": 0.0,
		"hook": 0.0,
		"rudder": 0.0,
		"elevator_l": 0.0,
		"elevator_r": 0.0,
		"aileron_l": 0.0,
		"aileron_r": 0.0,
		"bay": 0.0
	}
	var _targets := {}
	var _levers := {}
	var _tef := false
	var _rotor := 0.0
	var crew_visible := true
	var ejected := false
	var canopy_gone := false
	var canopy_angle := 0.0
	var chute_angle := 0.0
	var chute_state := 0

	func _init(type: int, on_ground: bool) -> void:
		type_code = type
		ramps.gear = 0.0 if on_ground else GEAR_MAX
		ramps.flaps = FLAPS_MAX if on_ground else 0.0
		ramps.speed_brake = SPEED_BRAKE_MAX if on_ground else 0.0
		for k in ramps:
			_targets[k] = ramps[k]

	func _lever(key: String, value) -> bool:
		if not _levers.has(key):
			_levers[key] = value
			return false
		if _levers[key] == value:
			return false
		_levers[key] = value
		return true

	func update(input: Dictionary, delta: float) -> void:
		var on_ground: bool = input.get("on_ground", false)
		if _lever("flaps", float(input.get("flaps", 0.0))):
			_targets.flaps = (
				float(input.get("flaps", 0.0)) * FLAPS_MAX * (F16_FLAPS_FACTOR if type_code == 100 else 1.0)
			)
		var gear_down: bool = input.get("gear_down", _targets.gear < GEAR_MAX)
		if _lever("gear_down", gear_down):
			_targets.gear = 0.0 if gear_down else GEAR_MAX
		var brakes: bool = input.get("brakes", false)
		if input.has("speed_brake_open"):
			_targets.speed_brake = SPEED_BRAKE_MAX * clampf(float(input.speed_brake_open), 0.0, 1.0)
		elif _lever("brakes", brakes):
			_targets.speed_brake = SPEED_BRAKE_MAX if brakes else 0.0
		var hook: bool = input.get("hook", false)
		if _lever("hook", hook):
			_targets.hook = HOOK_MAX if hook else 0.0
		_targets.bay = BAY_MAX if input.get("bay_open", false) else 0.0
		var sr: float = input.get("stick_x", 0.0)
		var sp: float = input.get("stick_y", 0.0)
		_targets.rudder = (-sr * RUDDER_MAX) if on_ground else float(input.get("rudder", 0.0)) * RUDDER_MAX
		var delta_wing := type_code in [130, 190]
		if not on_ground and not delta_wing:
			_targets.aileron_l = -AILERON_MAX * sr
			_targets.aileron_r = -AILERON_MAX * sr
		var a := AILERON_MAX if delta_wing else ELEVATOR_MAX
		var f := 0.5 if type_code in [110, 190, 130] else (0.65 if type_code == 100 else 1.0)
		var m := (1.0 - f) * sr * a if type_code in [110, 100, 190, 130] else 0.0
		var l := sp * f * a - m
		var r := -sp * f * a - m
		if type_code in [120, 200]:
			l *= 0.6
			r *= 0.6
		if delta_wing:
			_targets.aileron_l = l
			_targets.aileron_r = r
		else:
			_targets.elevator_l = l
			_targets.elevator_r = r
		for k in ramps:
			var rate := (
				RATE_SURFACE if k in ["rudder", "elevator_l", "elevator_r", "aileron_l", "aileron_r"] else RATE_CONFIG
			)
			if k == "bay":
				rate = RATE_BAY
			ramps[k] = move_toward(ramps[k], _targets[k], rate * delta)
		if input.has("gear"):
			ramps.gear = float(input.gear)
		_tef = input.has("tef")
		if _tef:
			ramps.flaps = deg_to_rad(float(input.tef))
			_targets.flaps = ramps.flaps

	func settle() -> void:
		for k in ramps:
			ramps[k] = _targets[k]

	func part_pose(id: int) -> Array:
		var t := type_code
		var g: float = ramps.gear
		var gear_out := absf(g - GEAR_MAX) >= EPS
		match id:
			1:
				return [ramps.aileron_l - (ramps.flaps if t == 100 or _tef else 0.0), true]
			2:
				return [ramps.aileron_r + (ramps.flaps if t == 100 or _tef else 0.0), true]
			5, 6:
				return [ramps.rudder, true]
			7:
				return [-ramps.flaps, true]
			8:
				return [ramps.flaps, true]
			9, 10:
				var sb: float = ramps.speed_brake * (1.0 if id == 9 else -1.0)
				if t in [110, 140, 160, 190]:
					sb = -sb
				return [sb, t == 100 or absf(sb) >= EPS]
			11:
				return [-ramps.elevator_l if t == 140 else ramps.elevator_l, true]
			12:
				return [-ramps.elevator_r if t == 140 else ramps.elevator_r, true]
			13:
				return [ramps.aileron_l, true]
			14:
				return [ramps.aileron_r, true]
			15:
				if t == 180:
					return [-g, g < 0.8889 * GEAR_MAX]
				if t == 190:
					return [g, g < 0.7778 * GEAR_MAX]
				return [-g if t == 110 else g, gear_out]
			16:
				if t == 180:
					return [g, g < 0.8889 * GEAR_MAX]
				if t == 190:
					return [-g, g < 0.7778 * GEAR_MAX]
				return [g if t == 110 else -g, gear_out]
			17:
				if t == 180:
					return [minf(g, 0.87264), gear_out]
				return [g if t in [110, 130, 140, 160] else -g, gear_out]
			18:
				return [0.0, gear_out]
			LDG_DOORS_UP:
				return [0.0, not gear_out]
			19:
				return [ramps.hook, absf(ramps.hook) >= EPS]
			0x14, 0x15:
				return [0.0, crew_visible and not ejected]
			0x16, 0x17:
				if ejected:
					return [0.0, not canopy_gone]
				return [canopy_angle, crew_visible]
			0x27:
				return [chute_angle, chute_state == 2]
			0x90, 0x91, 0x92, 0x93:
				return [ramps.bay, true]
			0x1d, 0x1e, 0x1f, 0x20:
				_rotor += 10.0
				if _rotor > 360.0:
					_rotor = 0.0
				return [deg_to_rad(_rotor), t < 0]
		return [0.0, false]

	## The old _apply's poses of the parts `ids` with their `part_rules` (`rules`: name -> {sign, visible}; `names`).
	func poses(names: Array, ids: Array, rules: Dictionary) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for i in ids.size():
			var pose := part_pose(ids[i])
			var o = rules.get(names[i])
			if o is Dictionary:
				pose[0] *= float(o.get("sign", 1.0))
				if o.has("visible"):
					pose[1] = bool(o.visible)
			out.append_array([pose[0], 1.0 if pose[1] else 0.0])
		return out

	## The model `m`'s update (an AI jet's state: ai_flights.gd's old filter of its keys): its ramps against the old.
	func check_update(m, input: Dictionary, delta: float, ai: bool) -> void:
		var inp := input
		if ai:
			inp = {}
			for k in AI_KEYS:
				if input.has(k):
					inp[k] = input[k]
		update(inp, delta)
		var got: Dictionary = m.ramps
		count("model.ramps", got == ramps, "type %d %s != %s" % [type_code, got, ramps])

	## The model `m`'s poses against the old (its crew's fields as `_apply` passed them).
	func check_poses(m, got: PackedFloat64Array) -> void:
		crew_visible = m.crew_visible
		ejected = m.ejected
		canopy_gone = m.canopy_gone
		canopy_angle = m.canopy_open * m.canopy_up
		chute_angle = m._chute_angle
		chute_state = m._chute_state
		var names: Array = m.parts.keys()
		var want := poses(names, names.map(func(n): return m.parts[n].id), m.desc.get("part_rules", {}))
		count("model.poses", got == want, "type %d %s != %s" % [type_code, got, want])


## ai_flights.gd's old `_pick_aa` of jet `u` at `t` (`af` the AI) against IafAaPick's `got` [pylon, max, min, ir].
func check_pick(af, u, t: Dictionary, got: PackedFloat64Array) -> void:
	var combat = af.combat
	var o: Dictionary = combat._pose(u)
	var tgt := {"pos": af.world_of(t), "vel": combat._velocity_of(t)}
	var dist: float = o.pos.distance_to(tgt.pos)
	var best := [-1, 0.0, 0.0]
	var inside := false
	for i in mini(9, u.stations.size()):
		var st: Dictionary = u.stations[i]
		if int(st.count) <= 0 or not int(st.w.get("type", 0)) in Combat.AA_TYPES:
			continue
		var env: Array = Combat.Missile.dlz(
			af.host.weapons._motion(st.w), {"pos": o.pos, "fwd": o.fwd, "vel": o.vel}, tgt
		)
		var holds: bool = dist >= float(env[1]) and dist <= float(env[0])
		if (
			best[0] < 0
			or (holds and (not inside or env[0] < best[1]))
			or (not inside and not holds and env[0] > best[1])
		):
			best = [i, float(env[0]), float(env[1])]
			inside = holds
	var want := PackedFloat64Array([-1.0, 0.0, 0.0, 0.0])
	if best[0] >= 0:
		var ir: bool = int(u.stations[best[0]].w.get("type", 0)) in [570, 580]
		want = PackedFloat64Array([best[0], best[1], best[2], 1.0 if ir else 0.0])
	_count("pick_aa", got == want, "%s %s != %s" % [u.ent.key, got, want])


## combat.gd's old `_scan` of unit `u` against the contacts it now has.
func check_scan(combat, u) -> void:
	var rt: Node = combat.ai.runtime
	var host: Node = combat.host
	var me: Vector3 = rt._world_of(u.ent)
	var list := []
	for e in rt.entities.values():
		if (
			e == u.ent
			or int(e.state) >= 4
			or e.side == u.ent.side
			or not (e.klass in Combat.AIR or e.klass in Combat.GROUND)
		):
			continue
		if not e.player and e.node == null:
			continue
		var p: Vector3 = rt._world_of(e)
		var d := p.distance_to(me)
		var r: float = u.sensor_r
		if e.player and host.weapons != null and host.weapons.radar.mode <= 1 and d > r * 0.7:
			continue
		if not (e.player and combat._jamming() and not Settings.modern_ew()) and d > r:
			continue
		if not combat.line_of_sight(me, p):
			continue
		list.append({"ent": e, "score": 100.0 / maxf(d, 1.0)})
	list.sort_custom(func(a, b): return a.score > b.score)
	var want := list.slice(0, Combat.SLOTS_AIR if u.air else Combat.SLOTS)
	var ok: bool = want.size() == u.contacts.size()
	for i in want.size() if ok else 0:
		ok = ok and is_same(want[i].ent, u.contacts[i].ent) and want[i].score == u.contacts[i].score
	_count(
		"scan",
		ok,
		"%s %s != %s" % [u.ent.key, u.contacts.map(func(c): return c.ent.key), want.map(func(c): return c.ent.key)]
	)


## ai_flights.gd's old `_threat_of` nearest (world) of jet `ent` against IafCombat.threat's `got`.
func check_threat(af, ent: Dictionary, got: Array) -> void:
	var me: Vector3 = af.world_of(ent)
	var ir: Array = Combat.PlayerWeapons.DECOY_KINDS[Combat.Stores.FLARE]
	var best := [0, Vector3.ZERO, Vector3.ZERO]
	var d := INF
	var w = af.host.get("weapons")
	if w != null:
		for mis in w.missiles:
			if String(mis.target_key) != String(ent.key) or mis.ended:
				continue
			var p: Vector3 = mis.position(af.runtime.now)
			if p.distance_to(me) < d:
				d = p.distance_to(me)
				best = [4 if int(mis.weapon.get("type", 0)) in ir else 3, p, mis.velocity(af.runtime.now)]
	if best[0] == 0:
		for o in ent.get("locked_by", {}).values():
			if int(o.get("side", -1)) == int(ent.side) or int(o.get("state", 0)) >= 3:
				continue
			var p: Vector3 = af.world_of(o)
			if p.distance_to(me) < d:
				d = p.distance_to(me)
				best = [1 if o.get("airborne_class", false) else 2, p, Vector3.ZERO]
	_count("threat", got == best, "%s %s != %s" % [ent.key, got, best])


## IafAi's typed reads of jet `n` against its state.
func check_ai(ai, n: int) -> void:
	var st: Dictionary = ai.state(n)
	var track := int(bool(st.get("contact", false))) | (int(bool(st.get("strobe", false))) << 1)
	_count(
		"ai.state",
		ai.foe(n) == int(st.get("foe", 0)) and ai.radar_track(n) == track,
		"%d foe %d / %s, track %d / %d" % [n, ai.foe(n), st.get("foe"), ai.radar_track(n), track]
	)


## combat.gd's old `_show_stores` (written every frame) of jet `u`: its pylon models as shown now.
func check_stores(combat, u) -> void:
	if u.store_nodes.is_empty():
		return
	var cam: Camera3D = combat.get_viewport().get_camera_3d() if combat.is_inside_tree() else null
	var node = u.ent.get("node")
	var near: bool = (
		cam == null
		or (
			node is Node3D
			and is_instance_valid(node)
			and cam.global_position.distance_to(node.global_position) < Combat.PlayerWeapons.STORES_DRAW_DIST
		)
	)
	var ok := true
	for i in u.store_nodes:
		var n := int(u.stores.station(i).get("count", 0))
		for k in u.store_nodes[i].size():
			var sn = u.store_nodes[i][k]
			if is_instance_valid(sn):
				ok = ok and sn.visible == (Settings.external_stores and near and k < n)
	for b in u.pod_nodes:
		if is_instance_valid(b):
			ok = ok and b.visible == (Settings.external_stores and near)
	_count("stores", ok, String(u.ent.key))


## combat.gd's round nodes of unit `u` before this frame's placing: after a frame with none shown, every node is hidden
## (what skipping the nodes while none flies relies on).
func check_rounds(u) -> void:
	var ok := true
	for k in u.nodes.size() if not u.rounds_shown else 0:
		ok = ok and not u.nodes[k].visible
	_count("rounds", ok, String(u.ent.key))
