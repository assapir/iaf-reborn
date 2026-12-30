# The wrecks and craters (modern-iaf/docs/weapons.md §2.1), headless, on the Sufa's range:
# - a truck hit but not blown up (state 3) and one blown up (5) each leave one wreck where they stood, their own model
#   hidden; no sensor's unit list shows either, and a second bomb makes no second wreck and no second kill event;
# - a parked jet, a building and a Tor leave one, the Tor's radar silent; a jet in the air leaves none;
# - a bomb leaves a crater on the ground, a rocket and a bomb on the water none;
# - the caps hold: IafWreck's wrecks, fires and marks stop at their limits;
# - a wreck cools and its fire goes out on the mission's clock.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_wrecks.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var tv: Node
var _n := 0


func _unit(id: String, at: Vector3) -> Dictionary:
	_n += 1
	var g = tv.mission_ground(at)
	var p := Vector3(at.x, at.y, float(g) if g != null else 0.0)
	return load("res://shared/ai/convoys.gd").vehicle(tv, id, "wreck:%d" % _n, -20000 - _n, p, 40.0, 2)


func _bomb(at: Vector3, kg: float, type := 4) -> void:
	var w := {"type": type, "power": kg * 50.0, "radius": 0.1}
	tv.weapons._bomb_detonate({"w": w, "node": null, "sound": null, "mine": false}, at)


## The kill events of unit `ent` in the flight's record.
func _kills(ent: Dictionary) -> int:
	var lines := FileAccess.get_file_as_string(tv.blackbox_path).split("\n")
	return Array(lines).filter(func(l): return '"kill"' in l and '"%s"' % ent.key in l).size()


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	s.invulnerable = true
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-wrecks", false).get_current_dir()
	tv.addon.result = {"pass": true}
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var rt = tv.runtime
	var me: Dictionary = rt.player_entity()
	var at: Vector3 = tv.player_world() + Vector3(400, 400, 0)
	var wrecks: Node = tv.wrecks
	check(wrecks != null and wrecks.counts() == Vector3i.ZERO, "no wreck at the start")

	# A strafe panel alone falls and marks nothing on the ground.
	var first := _unit("target_strafe", at + Vector3(0, 200, 0))
	rt.apply_damage(first, 1.0e6, "gun", me)
	check(first.has("wreck") and wrecks._marks == null, "a strafe panel shot down burns no ground")
	wrecks._remove(first.wreck)

	# Hit fatally, not blown up; then hit again.
	var hit := _unit("target_ural", at)
	var full := _unit("target_ural", at + Vector3(60, 0, 0))
	await frames(2)
	rt.apply_damage(hit, float(hit.strength) * 0.9, "bomb", me)
	check(int(hit.state) == 3 and hit.has("wreck") and not hit.node.visible, "a truck hit fatally is a wreck")
	rt._set_visible(hit, true)  # a mission's show event, a launcher out of its hide
	check(not bool(hit.visible) and not hit.node.visible, "no sensor lists it as a unit, also when it is shown again")
	rt.apply_damage(full, 1.0e6, "bomb", me)
	check(int(full.state) == 5 and full.has("wreck") and not full.node.visible, "one blown up is a wreck too")
	await frames(2)
	check(wrecks.wrecks.size() == 2 and wrecks.counts().x == 2, "two wrecks stand: %s" % wrecks.counts())
	var w: Dictionary = wrecks.wrecks[hit.wreck]
	check(w.node.position.distance_to(hit.node.position) < 0.1, "the wreck stands where the truck stood")
	var tris: int = w.node.mesh.surface_get_array_index_len(0) / 3
	check(tris > 500 and tris <= 12000, "its triangles: %d" % tris)
	var serial: int = hit.wreck
	rt.apply_damage(hit, 1.0e6, "bomb", me)
	await frames(2)
	check(int(hit.state) == 5 and hit.wreck == serial, "a second bomb makes no second wreck")
	check(wrecks.wrecks.size() == 2, "two wrecks still")
	check(_kills(hit) == 1, "one kill in the flight's record: %d" % _kills(hit))

	# A parked jet, a building, a launcher.
	var jet := _unit("target_f16", at + Vector3(120, 0, 0))
	var house := _unit("target_building", at + Vector3(300, 0, 0))
	var mig := _unit("target_mig29", at + Vector3(150, 0, 0))
	var panel := _unit("target_strafe", at + Vector3(200, 0, 0))
	for e in [jet, mig, house, panel]:
		rt.apply_damage(e, 1.0e6, "bomb", me)
		check(e.has("wreck") and wrecks.wrecks.has(e.wreck), "%s leaves a wreck" % e.name)
		var masonry: float = wrecks.wrecks[e.wreck].node.get_instance_shader_parameter("masonry")
		check((masonry > 0.5) == (e == house), "only the building becomes a ruin: %s" % e.name)
	check(wrecks.wrecks[panel.wreck].height < 3.0, "the strafe panel lies: %.1f m" % wrecks.wrecks[panel.wreck].height)
	check(wrecks.wrecks[panel.wreck].light == null, "and burns not")
	# The mission's own targets, which its file places and not convoys.gd, break by their records too.
	for unit in ["target_f16", "target_mig29", "target_sled"]:
		var own: Array = rt.entities.values().filter(func(e): return e.get("unit", "") == unit and not e.has("wreck"))
		check(not own.is_empty(), "the mission has a %s" % unit)
		rt.apply_damage(own[0], 1.0e6, "bomb", me)
		var want := "vehicle" if unit == "target_sled" else "aircraft"
		var got: String = wrecks.wrecks[own[0].wreck].kind if own[0].has("wreck") else "none"
		check(got == want, "the mission's %s: %s" % [unit, got])
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	var site: Array = ad.spawn("tor", at + Vector3(0, 600, 0), 0.0)
	rt.apply_damage(site[0], float(site[0].strength) * 0.9, "bomb", me)
	check(site[0].has("wreck") and not site[0].node.visible, "a Tor leaves a wreck")
	await fly(tv, 1.0)
	check(not bool(site[0].get("radiating", false)), "its radar is silent")
	var ours: Array = rt.entities.values().filter(func(e): return e.has("wreck"))
	check(ours.all(func(e): return int(e.state) in [5, 3] and not e.node.visible), "every wreck's unit is hidden")

	# In the air: no wreck.
	var drones: Array = tv.ai.pilots.filter(func(p): return int(p.ent.side) != int(me.side) and p.node != null)
	check(not drones.is_empty() and not wrecks.leaves(drones[0].ent), "a jet in the air leaves none")

	# Craters.
	var marks: int = wrecks.counts().z
	var g := Vector3(at.x, at.y + 200, float(tv.mission_ground(at + Vector3(0, 200, 0))))
	_bomb(g, 89.0)
	check(wrecks.counts().z == marks + 1, "a bomb leaves a crater")
	tv.weapons.rocket_effect(g + Vector3(30, 0, 0))
	check(wrecks.counts().z == marks + 1, "a rocket leaves none")
	_bomb(g + Vector3(0, 0, 400), 89.0)
	check(wrecks.counts().z == marks + 1, "a burst high in the air leaves none")

	# The fire goes out, the wreck cools.
	var fresh: float = w.node.get_instance_shader_parameter("heat")
	tv.runtime.now += 900.0
	await fly(tv, 0.5)
	var cold: float = w.node.get_instance_shader_parameter("heat")
	check(fresh > 0.95 and cold < 0.2, "hot at first (%.2f), cool after 15 min (%.2f)" % [fresh, cold])
	check(wrecks.counts().y == 0, "no fire burns on")

	# A shoulder-fired team leaves its launcher only; a unit on the water goes down.
	var team: Dictionary = ad.spawn("igla", at + Vector3(0, 700, 0), 0.0)[0]
	rt.apply_damage(team, 1.0e6, "bomb", me)
	var left: Node3D = wrecks.wrecks[team.wreck].node
	var parts := left.find_children("*", "MeshInstance3D", true, false)
	check(parts.size() == 1, "a team leaves one thing, its launcher (%d)" % parts.size())
	var barge: Dictionary = rt.entities.values().filter(func(e): return int(e.klass) == 15)[0]
	var boat := _unit("target_ural", barge.world)
	rt.apply_damage(boat, 1.0e6, "bomb", me)
	check(wrecks.wrecks[boat.wreck].water, "one hit at sea burns on the water")
	rt.now += 200.0
	await fly(tv, 0.5)
	check(not wrecks.wrecks.has(boat.wreck), "it has gone down after 200 s")

	# The caps.
	for i in 45:
		var e := _unit("target_ural", at + Vector3(-60 - 12 * (i % 9), 12 * (i / 9), 0))
		rt.apply_damage(e, 1.0e6, "bomb", me)
		if i == 9:
			check(wrecks.counts().y == 8, "ten hit: eight burn (%d)" % wrecks.counts().y)
	for i in 10:
		_bomb(g + Vector3(20 * i, 40, 0), 89.0)
	await frames(2)
	var c: Vector3i = wrecks.counts()
	check(c.x == 40 and c.y == 8 and c.z == 48, "the caps: 40 wrecks, 8 fires, 48 marks (%s)" % c)
	check(wrecks.wrecks.size() == 40 and not wrecks.wrecks.has(serial), "the oldest wreck went")
	print("a wreck made in %.1f ms" % (wrecks.cost_us / 1000.0))
