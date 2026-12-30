# The AI jets' crews eject (docs/ai.md §30): a MiG-29A, a Yak-130 (two seats) and a Barak (its front seat 0.4 s after
# its rear one) shot down in the air, one destroyed at once and one falling on state 3; nobody out of a jet whose crew
# did not live through the hit, one flown into the ground, a target drone; the records as without an ejection; the
# smoke from the hit on; the parachutes land, lie and go; at most CAP crew members; no radio call of the ejection's own.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_others_eject.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const ALT := 3000.0
## The pull after the hit (iaf_ai::eject PULL_S).
const PULL_S := 1.0

var tv: Node
var _n := 0


func run() -> void:
	await require_data()
	tv = await load("res://tests/test_eject_own.gd").air_start(self, "f16d")
	var out: Node = tv.crew_out
	check(out != null, "the crews' ejections in Modern IAF")

	# One seat, destroyed at once: the jet falls on, whole and empty; state and records are the final ones.
	var mig := await _jet("mig29a")
	var calls := _said()
	_shoot(mig, 5)
	check(int(mig.state) == 5 and int(mig.control) == 0, "destroyed: its final state at once")
	check(out.losses.size() == 1 and mig.node.visible, "its crew gets out: the jet stays drawn")
	var world: Vector3 = mig.world
	await fly(tv, 0.2)
	var puffs: int = tv.effects.gpu.emitted.smoke if tv.effects.gpu != null else 0
	check(tv.effects._smokers.has(mig.node) and tv.effects._smoke_at.has(mig.node), "smoke from the hit on")
	await fly(tv, 0.3)
	if tv.effects.gpu != null:
		check(tv.effects.gpu.emitted.smoke > puffs + 10, "its trail is laid")
	var from: Vector3 = mig.node.global_transform * mig.node.burning_place()
	check(tv.to_global(tv.effects._smoke_last[mig.node]).distance_to(from) < 0.1, "up to the jet's engine")
	await fly(tv, PULL_S - 0.5 + 0.1)
	check(mig.node.canopy_gone and out.canopies.size() == 1, "the canopy leaves")
	check(mig.node.part_node("pilot").visible, "the pilot still aboard")
	await fly(tv, 0.35)
	check(out.crew.size() == 1 and not out.crew[0].open, "0.35 s later the seat (%d)" % out.crew.size())
	check(not mig.node.part_node("pilot").visible, "the pilot gone from the jet")
	await fly(tv, 4.0)
	check(out.crew[0].open, "under the parachute")
	check(out.crew[0].node.find_child("survival_kit", true, false) != null, "the player's parachute")
	check(mig.world == world, "the unit does not move with the picture")
	check(_said() == calls, "no radio call of its own")
	check(tv._parachuters.is_empty() and tv._chute == null and not tv.ejected, "the player's own ejection untouched")

	# The rear seat first, the front 0.4 s later: the Yak-130, its glass broken, and the Barak, falling on state 3.
	var yak := await _jet("yak130")
	_shoot(yak, 3)
	check(not yak.fall.has("g") and yak.fall.s == -1.0, "a falling jet's end is the runtime's own")
	check(tv.effects._smokers.has(yak.node), "smoke from its hit on")
	await fly(tv, PULL_S + 0.45)
	check(_of(yak).map(func(c): return c.part) == ["pilotB"], "the Yak-130: the rear seat first")
	check(not yak.node.canopy_gone, "its canopy's frame stays")
	await fly(tv, 0.4)
	check(_of(yak).size() == 2, "the Yak-130: two seats (%d)" % _of(yak).size())
	var barak := await _jet("f16d")
	_shoot(barak, 3)
	while _of(barak).is_empty() and is_same(tv.crew_out.losses.back().ent, barak):
		await process_frame
	check(_of(barak).map(func(c): return c.part) == ["pilotB"], "the Barak: the rear seat first")
	check(barak.node.part_node("pilot").visible, "its front pilot still aboard")
	await fly(tv, 0.45)
	check(_of(barak).size() == 2, "then the front one")
	await fly(tv, 4.0)
	for jet: Dictionary in [yak, barak]:
		var both := _of(jet)
		var apart: float = both[0].node.position.distance_to(both[1].node.position)
		check(both[0].open and both[1].open, "%s: two parachutes" % jet.unit)
		check(apart > 10.0 and apart < 160.0, "%s: %.0f m apart, seen together" % [jet.unit, apart])

	var adir := await _jet("f35i")
	_shoot(adir, 5)
	await fly(tv, PULL_S + 0.2)
	check(_of(adir).size() == 1, "the Adir: one seat")

	# Nobody gets out.
	var had: int = out.losses.size()
	var crashed := await _jet("mig29a")
	tv.runtime.set_damage_level(crashed, 5)
	check(out.losses.size() == had and not crashed.node.visible, "no weapon: nobody out, the jet gone as before")
	var drone := await _jet("mig29a")
	drone.pilot.drone = RefCounted.new()
	_shoot(drone, 5)
	check(out.losses.size() == had, "a target drone: nobody aboard")
	drone.pilot.drone = null
	var low := await _jet("mig29a", 60.0)
	_shoot(low, 5)
	check(out.losses.size() == had, "too low")
	var dead := await _jet("mig29a")
	_shoot(dead, 5, false)
	check(out.losses.size() == had and not dead.node.visible, "blown up at once: the jet gone as before")

	# The cap, then the landing.
	for k in 5:
		_shoot(await _jet("yak130"), 5)
	await fly(tv, 2.5)
	check(out.crew.size() == out.CAP, "at most %d crew members (%d)" % [out.CAP, out.crew.size()])
	Engine.time_scale = 8.0
	var t0: float = tv._sim_time
	var landed := {}
	while not out.crew.is_empty() and tv._sim_time - t0 < 900.0:
		await process_frame
		for c in out.crew:
			if c.landed >= 0.0:
				landed[c.node.get_instance_id()] = true
	Engine.time_scale = 1.0
	check(landed.size() == out.CAP, "every parachute lands (%d)" % landed.size())
	check(out.crew.is_empty() and out.losses.is_empty(), "and is gone")


## The next draw of the ejections low (`lives`: the crew lives through the hit) or high.
func _seed(lives: bool) -> void:
	var r := RandomNumberGenerator.new()
	for s in 100000:
		r.seed = s
		if (r.randf() < 0.55) if lives else (r.randf() > 0.65):
			tv.crew_out.rng.seed = s
			return


func _jet(unit: String, agl := ALT) -> Dictionary:
	_n += 1
	var at: Vector3 = tv.player_world() + Vector3(2000.0 + 300.0 * _n, 3000.0, 0.0)
	var g = tv.mission_ground(at)
	at.z = (g if g != null else 0.0) + agl
	var ent: Dictionary = tv.ai.spawn(unit, at, 0.0, [])
	check(not ent.is_empty(), "%s in the air" % unit)
	await fly(tv, 0.1)  # at its speed
	return ent


## `ent` lost to a weapon of the player's: through state 3 or straight to 5; its crew lives through the hit or not.
func _shoot(ent: Dictionary, level: int, lives := true) -> void:
	_seed(lives)
	ent.killer = tv.runtime.player_entity()
	tv.runtime.set_damage_level(ent, level, ent.killer, "missile")


func _of(ent: Dictionary) -> Array:
	return tv.crew_out.crew.filter(func(c): return is_same(c.model, ent.node))


func _said() -> int:
	return tv.ai.flight_calls.size()
