# The anti-aircraft gun's and the AI jets' muzzle flash and the hits on water (modern-iaf/docs/weapons.md §2):
# - A shot of the ZSU-23-4 and of a MiG-29's gun shows a flash at the gun, which goes out when the next round is not
#   fired.
# - A hit on water throws up particles and lays foam in place of the 1998 crossed pictures; the foam goes.
# - Hatzerim, Ramat David and Tel Nof each have one control tower with its own shape.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_gunfire_water.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	var combat = tv.ai.combat
	var me: Vector3 = tv.player_world()
	var ad = load("res://shared/ai/air_defence.gd").of(tv)
	var zsu: Dictionary = ad.spawn("zsu", me + Vector3(1500, 0, 0), 270.0)[0]
	var mig: Dictionary = tv.ai.spawn("mig29a", me + Vector3(0, 4000, 1500), 0.0, [], -1, {}, 230.0)
	await frames(5)
	for e: Dictionary in [zsu, mig]:
		var u = combat.units[e.key]
		if e == zsu:
			combat.fire_at(u, tv.runtime.player_entity(), tv.runtime.now, false)
		else:
			combat._gun_round(u, tv.runtime.now)
		check(is_instance_valid(u.flash), "%s: a shot makes its flash" % e.key)
		if not is_instance_valid(u.flash):
			continue
		await frames(1)
		check(u.flash.visible, "%s: the flash shows" % e.key)
		u.gun_left = 0
		var until: float = tv.runtime.now + 0.5
		while tv.runtime.now < until:
			await process_frame
		check(not u.flash.visible or u.flash_until > tv.runtime.now, "%s: and goes out" % e.key)
	var fx = tv.effects
	check(fx.gpu != null, "Detailed effects are the sim's default")
	var before: int = fx.gpu.emitted.spray
	fx.explosion(tv.rig.position, fx.F_SPLASH | fx.F_RING, 3.0, 95.0, tv.rig.position.y)
	await frames(2)
	check(fx.gpu.emitted.spray > before, "a hit on water throws up water")
	check(fx._water.size() == 1 and fx._water[0].has("foam"), "foam lies there, no crossed pictures")
	var bases: Array = load("res://shared/terrain/airbases.gd").bases()
	for icao in ["LLHB", "LLRD", "LLEK"]:
		var b: Dictionary = bases.filter(func(x): return x.get("icao", "") == icao)[0]
		var t: Array = b.furniture.filter(func(f): return f.kind == "tower")
		check(t.size() == 1 and t[0].has("tag"), "%s has its own tower" % icao)
		var top: float = ClassDB.class_call_static(&"IafScenery", &"tower_top", String(t[0].get("tag", "")))
		var red: Array = load("res://shared/terrain/base_furniture.gd").lights(b)
		check(top > 20.0 and red.any(func(l): return is_equal_approx(l[1], top + 0.5)), "%s: its light on top" % icao)
	check(not s.original_art(), "the sim's own art")
