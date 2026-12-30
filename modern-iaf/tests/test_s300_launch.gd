# The S-300's launch at long range (docs/ai.md §15.1; shared/ai/combat.gd `_release`, air_defence.gd), headless: a
# battery at Tehran's place fires at the jet 60 km and 180 km off, 7,600 m up. The missiles leave straight
# up, climb and go on toward the jet; none ends on the ground in its first half-minute, and the battery fires one
# salvo of two.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_s300_launch.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const ALT := 7600.0
const SPEED := 240.0
## The campaign's battery near Tehran, and a point on the strike's way to it (world, m).
const TEHRAN := Vector3(2160746.98, 4096439.44, 0.0)
const WEST := Vector3(1994000.0, 4028900.0, 0.0)

var tv: Node


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-s300", false).get_current_dir()
	tv.addon.result = {"pass": true}
	s.invulnerable = true
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	for km: float in [60.0, 180.0]:
		await _launch(ad, km)


func _launch(ad: Node, km: float) -> void:
	var dir := (WEST - TEHRAN).normalized()
	var at := TEHRAN + dir * km * 1000.0
	var sp: Vector3 = tv.world_to_scene(Vector3(at.x, at.y, ALT))
	tv.rig.position = sp
	var v := -dir * SPEED
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(v.x, 0, -v.y), airborne_flags()
	)
	tv.gear_down = false
	tv.throttle = 0.8
	for i in 600:
		if tv.mission_ground(TEHRAN) != null and tv.mission_ground(at) != null:
			break
		await process_frame
	var ents: Array = ad.spawn("s300", TEHRAN, 248.0)
	var site: Vector3 = tv.runtime._world_of(ents[1])
	var t0: float = tv._sim_time
	var mine := func() -> Array: return tv.weapons.missiles.filter(func(m): return m.get_meta("owner", {}) in ents)
	while tv._sim_time - t0 < 60.0 and mine.call().is_empty():
		await process_frame
	var first: Array = mine.call()
	check(not first.is_empty(), "%d km: the battery fires (%.0f s)" % [km, tv._sim_time - t0])
	if first.is_empty():
		return
	var m = first[0]
	var up: Vector3 = m.velocity(tv._sim_time)
	check(up.normalized().z > 0.95, "%d km: straight up (%s)" % [km, up])
	var seen := {}
	t0 = tv._sim_time
	while tv._sim_time - t0 < 30.0:
		await process_frame
		for x in mine.call():
			seen[x] = true
	check(seen.size() == 2, "%d km: one salvo of two (%d)" % [km, seen.size()])
	for x in seen:
		check(not x.ended, "%d km: still flying after half a minute" % km)
	if not m.ended:
		var p: Vector3 = m.position(tv._sim_time)
		var mv: Vector3 = m.velocity(tv._sim_time)
		check(
			mv.length() > 500.0 and mv.dot(dir) > 0.0,
			"%d km: at %s, %.0f m/s toward the jet" % [km, p - site, mv.length()]
		)
		check(p.z > site.z + 300.0, "%d km: in the air (%.0f m)" % [km, p.z - site.z])
	# The next range starts clear of this one's battery and missiles.
	for x in seen:
		x.guidance_off = true
	for e in ents:
		tv.runtime.apply_damage(e, 1.0e6, "bomb", tv.runtime.player_entity())
