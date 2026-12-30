# Dev helper (not run by tools/test.sh): the ZSU-23-4's and an AI MiG-29's muzzle flash and the hits on water
# (modern-iaf/docs/weapons.md §2), for before / after pictures: FXS_OUT/<FXS_TAG>_<shot>.png.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 FXS=stills FXS_OUT=<dir> \
#     FXS_TAG=after -- --log-file <temp> --resolution 1600x900 --path modern-iaf --fixed-fps 30 \
#     -s ../modern-iaf/tests/_gunfire_water_shot.gd
# HOUR=h: the clock (17.2: dusk).
extends "res://tests/_weapon_fx_shot.gd"

## Off Ashdod's coast (UTM 36N, m): open sea.
const SEA := Vector3(640000, 3520000, 0)


func run() -> void:
	OS.set_environment("FXS", "none")  # _gun(true) and _missile(true) only
	await super.run()


func _gun(_sky: bool) -> void:
	if OS.has_environment("HOUR"):
		_hour(float(OS.get_environment("HOUR")))
	await _player()
	await _zsu()
	await _mig()
	await _water()


func _missile(_sky: bool) -> void:
	pass


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	_still("%s_%s" % [tag, name])


## The player's own gun, from beside the nose.
func _player() -> void:
	var f: Array = _fr()
	_cam_fn = func() -> Array: return [_me() + f[0] * 12.0 - f[1] * 8.0 + Vector3(0, 0, 1.5), _me() + f[0] * 3.0, 40.0]
	await _select_aa(func(): return tv.weapons.stores.cur == GUN_STATION)
	await frames(30)
	tv.weapons.gun_trigger()
	await frames(20)
	await _shot("player")
	tv.weapons.gun_stop()
	await frames(30)


## A ZSU-23-4 under the jet firing at it, from beside it.
func _zsu() -> void:
	var ad = load("res://shared/ai/air_defence.gd").of(tv)
	var f: Array = _fr()
	var at: Vector3 = tv.player_world() + Vector3(f[0].x, f[0].y, 0) * 2500.0
	at.z = _ground(at)
	var ents: Array = ad.spawn("zsu", at, 180.0)
	var u = tv.ai.combat.units[ents[0].key]
	for view in [["zsu", Vector3(9, -9, 2.5), 40.0], ["zsu_far", Vector3(60, -140, 25), 20.0]]:
		_cam_fn = func() -> Array: return [_pos(ents[0]) + view[1], _pos(ents[0]) + Vector3(0, 0, 2.0), view[2]]
		for i in 40:
			if i % 6 == 0:
				var me: Dictionary = tv.runtime.player_entity()
				tv.ai.combat._release(u, me, tv.runtime._world_of(me), tv.runtime.now, false)
			await process_frame
			if i == 38:
				await _shot(view[0])


## An AI MiG-29 in a gun burst, from beside its nose and from ahead.
func _mig() -> void:
	var mig := _mig_ahead(700.0, 0.0)
	await fly(tv, 0.5)
	var u = tv.ai.combat.units[mig.key]
	for view in [["mig", Vector3(16, -11, 2.0), 40.0], ["mig_ahead", Vector3(90, -25, 5), 16.0]]:
		_cam_fn = func() -> Array:
			var h := deg_to_rad(float(mig.heading))
			var fwd := Vector3(sin(h), cos(h), 0)
			var off: Vector3 = fwd * view[1].x + Vector3(cos(h), -sin(h), 0) * view[1].y + Vector3(0, 0, view[1].z)
			return [_pos(mig) + off, _pos(mig) + fwd * 3.0, view[2]]
		u.gun_left = 12
		u.gun_next = tv.runtime.now
		await frames(32)
		await _shot(view[0])
		await frames(40)


## A bomb's and a cannon round's hits on the sea, from the side and from the air, 0.6, 1.5 and 3.5 s after.
func _water() -> void:
	await _in_air(1500.0, 230.0, SEA, NORTH)
	var at := SEA
	at.z = _ground(at)
	for hit in [
		["bomb", 3.0, Vector3(-150, -60, 9), 34.0],
		["bomb_air", 3.0, Vector3(-160, -60, 170), 28.0],
		["round", 1.0, Vector3(-26, -8, 4), 30.0]
	]:
		_cam_fn = func() -> Array:
			var c: Vector3 = _locw(at)
			return [c + hit[2], c + Vector3(0, 0, 14.0 if hit[1] > 2.0 else 1.5), hit[3]]
		await frames(40)
		var p: Vector3 = tv.world_to_scene(at)
		var fx = tv.effects
		fx.explosion(p, fx.F_SPLASH | fx.F_RING, hit[1], 95.0, p.y)
		var n := 0
		for k in [18, 45, 105]:
			await frames(k - n)
			n = k
			await _shot("water_%s_%.1f" % [hit[0], k / FPS])
		print("WATER %s surface %d" % [hit[0], tv.terrain.surface_at(p)])
		await frames(120)
