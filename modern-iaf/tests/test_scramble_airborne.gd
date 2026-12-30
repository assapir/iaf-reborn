# Scramble's enemy aircraft (docs/ai.md §23), headless on the Sufa: three fights, at Low, Medium and High enemy skill,
# each on the first seed whose roll has a late MiG-29 pair. Every MiG starts in the air, high and flying, away from
# Israel's bases; the late pair is out of the world until the network's vector and starts on the enemy's side; none
# is ever on the ground or low. Then every MiG's weapons are emptied: each flies away to its own side and leaves the
# world, no kill counted, no target of the task left behind. Each start and end is printed (SCRAMBLE lines).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_scramble_airborne.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const HOMES := [["ramon_free", "Ramon"], ["nevatim_free", "Nevatim"], ["ramat_david_free", "David"]]
const JETS := ["f16i", "f35i", "f16d"]
const TIME_SCALE := 8.0

var fly_gd: GDScript
var tv: Node
var node: Node
## The MiGs met: key -> {ent, low (the least height above the sea, m), last (its last place)}.
var migs := {}
var bases := {}


func run() -> void:
	fly_gd = load("res://flight/fly.gd")
	await require_data()
	settings().invulnerable = true
	var ibx: Dictionary = fly_gd._ibx()
	for b in ["Ramon", "David", "TelNof", "Hatzerim", "Nevatim"]:
		bases[b] = fly_gd._lineup(ibx, b)
	for skill in 3:
		await _fight(skill)
	Engine.time_scale = 1.0


## The nearest base to `w`: [its name, km].
func _nearest(w: Vector3) -> Array:
	var best := ["", INF]
	for b in bases:
		var d := Vector2(w.x - bases[b].x, w.y - bases[b].y).length() / 1000.0
		if d < best[1]:
			best = [b, d]
	return best


func _say(what: String, e: Dictionary, w: Vector3) -> void:
	var n := _nearest(w)
	print(
		(
			"SCRAMBLE %s: %s at %.0f s, %.0f km from %s, %.0f m up, %.0f m/s, heading %03.0f"
			% [what, e.name, tv.runtime.now, n[1], n[0], w.z, Vector3(e.vel).length(), float(e.heading)]
		)
	)


## Every MiG of the fight as it is now: a new one's start checked, each one's least height kept.
func _watch(what: String) -> void:
	for f in tv.ai.enemy_flights:
		for m in f.members:
			var e: Dictionary = m[1]
			if e.get("pilot") == null or int(e.state) >= 3:
				continue
			var w: Vector3 = tv.ai.world_of(e)
			if not migs.has(e.key):
				migs[e.key] = {"ent": e, "low": w.z, "last": w}
				_say(what + " start", e, w)
				var st: Dictionary = e.pilot.flight.state()
				check(not st.on_ground and st.engine_on and w.z > 5000.0, "%s: %s starts in the air" % [what, e.name])
				check(float(st.speed) > 200.0, "%s: %s flying (%.0f m/s)" % [what, e.name, float(st.speed)])
			migs[e.key].low = minf(migs[e.key].low, w.z)
			migs[e.key].last = w


func _fight(skill: int) -> void:
	var s := settings()
	IafPilotLog.set_skill(s.records_db(), s.pilot(), skill)
	s.sim_jet = JETS[skill]
	check(int(s.enemy_skill()) == skill, "the enemy skill %d" % skill)
	var seed := 1
	while int(IafFreeCombat.roll(seed, skill).late_pairs) == 0:
		seed += 1
	var home: String = HOMES[skill][1]
	var id := sim_mission(HOMES[skill][0])
	var fc := {"flight": 2, "home": home, "seed": seed, "start": "air", "area": fly_gd.free_area(home, seed)}
	var what := "skill %d seed %d %s to %s" % [skill, seed, home, fc.area]
	check(fly_gd.prepare_free(id, fc), what)
	s.free_combat = fc
	var side: float = IafFreeCombat.place(fc.area).side
	migs = {}
	tv = await start_mission(id)
	s.mission_files_override = []
	node = tv.addon.get_node("FreeCombat")
	for i in 240:
		if not node.placed.is_empty():
			break
		await process_frame
	var roll: Dictionary = node.placed.setup
	print("SCRAMBLE %s: %s" % [what, roll])
	# The late pairs come within the network's first sweeps, as the flight nears the fight.
	Engine.time_scale = TIME_SCALE
	var pairs := int(roll.cap_pairs) + int(roll.late_pairs)
	check(node.placed.flights.size() == int(roll.cap_pairs), "%s: only the CAP pairs at first" % what)
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < 200.0 and node.placed.flights.size() < pairs:
		await process_frame
		_watch(what)
	check(node.placed.flights.size() == pairs, "%s: %d pairs came (%.0f s)" % [what, pairs, tv._sim_time - t0])
	t0 = tv._sim_time
	while tv._sim_time - t0 < 30.0:
		await process_frame
		_watch(what)
	check(migs.size() == 2 * pairs, "%s: %d MiGs" % [what, migs.size()])
	# The fight over: nothing left to shoot.
	for k in migs:
		var u = tv.ai.combat.units.get(k)
		if u != null:
			for st in u.stations:
				st.count = 0
	var alive: Array = migs.keys().filter(func(k): return int(migs[k].ent.state) < 3)
	t0 = tv._sim_time
	while tv._sim_time - t0 < 1500.0 and alive.any(func(k): return tv.runtime.entities.has(k)):
		await process_frame
		_watch(what)
		alive = alive.filter(func(k): return int(migs[k].ent.state) in [0, 1, 2, 5])
	for k in migs:
		var m: Dictionary = migs[k]
		var gone: bool = not tv.runtime.entities.has(k)
		_say(what + (" left" if gone else " end (state %d)" % int(m.ent.state)), m.ent, m.last)
		check(m.low > 1000.0 or not gone, "%s: %s never low (%.0f m)" % [what, m.ent.name, m.low])
		if gone:
			check(absf(wrapf(float(m.ent.heading) - side, -180.0, 180.0)) < 15.0, "%s: flies out to its side" % what)
			check(m.ent.get("pilot") == null and not tv.ai.combat.units.has(k), "%s: gone from the AI" % what)
	check(migs.keys().any(func(k): return not tv.runtime.entities.has(k)), "%s: MiGs left the fight" % what)
	Engine.time_scale = 1.0
	await fly(tv, 1.0)
