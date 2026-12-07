# Dev helper (not run by tools/test.sh): stills of the missiles flying both ways (docs/ai.md §27) for sharing, in
# the spirit of the night of 13–14 April 2024: Iran's Shaheds, Pavehs and Emads coming in from the east over the
# Dead Sea, Israel's batteries (Iron Dome, David's Sling, Arrow 2 and 3) launching at them, seen from a camera on the
# Judean desert's cliffs west of the sea (HERO_CAM: east, north (UTM 36N), height above the ground, heading, pitch,
# lens deg). Every setting on (the "everything" preset), no HUD; HERO_HOUR on the game's default date (_start resets
# TimeOfDay.day / utc_offset: day 79, UTC+2; 18.95: night; HERO_APRIL=1: 13 April 2024, UTC+3, night from 20.0).
# Kills in the frame save burst_<t*10>.png (4 s).
# After the spawns, a still every HERO_EVERY s for HERO_SECS s: HERO_OUT/hero_<t>.png, each with the interceptors in
# the air and in the frame printed. HERO_DRY=1 (headless is fine) prints only: the ground under the camera and, each
# second, every interceptor's bearing / elevation from the camera. A real render, one at a time:
# HERO_DRONES / HERO_PAVEHS / HERO_EMADS: how many Shahed pairs, Pavehs and Emads (6, 2, 5: A173's stills);
# HERO_MORE=1 adds four batteries.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 HERO_OUT=<dir> -- \
#     --log-file <temp> --resolution 2560x1440 --path modern-iaf -s ../modern-iaf/tests/_missiles_hero_shot.gd
extends "res://tests/_promo_movie.gd"

## Arad, the defended area's centre (the threats' aims round it; Nevatim 19 km west is inside).
const ARAD := Vector3(710700, 3460400, 0)
const AREA_R := 30000.0
## The batteries' places (inferred: a picture's staging, not the real sites).
const BATTERIES := [
	["iron_dome", Vector3(714000, 3466000, 0)],
	["arrow2", Vector3(725000, 3468500, 0)],
	["davids_sling", Vector3(724500, 3471000, 0)],
	["iron_dome", Vector3(715000, 3474000, 0)],
	["arrow3", Vector3(722500, 3468000, 0)],
]
## HERO_MORE=1: a second Arrow 2, Arrow 3 and two more Iron Domes, for a denser raid.
const MORE_BATTERIES := [
	["arrow2", Vector3(719000, 3462000, 0)],
	["arrow3", Vector3(717500, 3470500, 0)],
	["iron_dome", Vector3(721000, 3458500, 0)],
	["iron_dome", Vector3(720000, 3478000, 0)],
]

var _out := ""
var _eye := Vector3.ZERO  # the camera, world
var _cam_d: Array  # [heading, pitch, lens]
var _moving := false  # HERO_FLIGHT: the camera flies with the four-ship
## HERO_CHASE: the drone the camera follows (behind and above it, looking along its way at the batteries).
var _chased: Dictionary = {}


func run() -> void:
	await require_data()
	_fly = load("res://flight/fly.gd")
	var dry := _env("HERO_DRY", "") != ""
	if not dry and DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	_out = _env("HERO_OUT", OS.get_temp_dir())
	DirAccess.make_dir_recursive_absolute(_out)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	if _env("HERO_CLOUDS", "") != "":
		s.clouds = _env("HERO_CLOUDS", "")
	s.language = "en"
	s.invulnerable = true
	s.blackbox = false
	s.ignore_close = true
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	var c := _env("HERO_CAM", "733000,3470000,25,265,10,62").split(",")
	_cam_d = [float(c[3]), float(c[4]), float(c[5])]
	if _env("HERO_FLIGHT", "") != "":
		await _flight(Vector3(float(c[0]), float(c[1]), float(c[2])))
		return
	var id := sim_mission("ramon_range")
	check(_fly.prepare(id), "mission %d prepared" % id)
	_date()
	await _start(id)
	_no_hud = true
	# The jet 4 km up, 4 km west of the camera, flying east over it (the ground streamed round the camera,
	# the jet behind it while the stills are taken).
	var cam2 := Vector3(float(c[0]), float(c[1]), 0)
	await _in_air(4000.0, 120.0, cam2 - Vector3(4000, 0, 0), 90.0)
	tv.set_ap_switch(0, 1)
	_hour(float(_env("HERO_HOUR", "19.25")))
	await ground_streamed(tv, 30000, 10)
	_eye = Vector3(cam2.x, cam2.y, _ground(cam2) + float(c[2]))
	print("date now day %d offset %.1f, tod %.0f" % [TimeOfDay.day, TimeOfDay.utc_offset, tv.time_of_day()])
	print("camera at %s, ground %.0f m" % [_eye, _ground(cam2)])
	if dry:
		for x in range(int(cam2.x) - 6000, int(cam2.x) + 12001, 1000):
			print("ground E %d: %.0f m" % [x, _ground(Vector3(x, cam2.y, 0))])
	_cam_fn = func(): return [_locw(_eye), _locw(_eye + _dir(_cam_d[0], _cam_d[1]) * 1000.0), _cam_d[2]]
	await _engagement(dry)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	tv.queue_free()
	await frames(3)


## The batteries, HERO_EMAD_AT s later the Emads, HERO_DRONES_AT s after the batteries the drones, and a still every
## HERO_EVERY s from HERO_FROM s after the batteries to HERO_SECS.
func _engagement(dry: bool) -> void:
	_spawn()
	var t0: float = tv._sim_time
	var emad_at := float(_env("HERO_EMAD_AT", "35"))
	var drones_at := float(_env("HERO_DRONES_AT", "0"))
	var steps := [[emad_at, _emads], [drones_at, _drones]]
	steps.sort_custom(func(a, b): return a[0] < b[0])
	for st in steps:
		await fly(tv, st[0] - (tv._sim_time - t0))
		st[1].call()
	var secs := float(_env("HERO_SECS", "60"))
	var every := float(_env("HERO_EVERY", "2"))
	var next := float(_env("HERO_FROM", "8"))
	var chase := _env("HERO_CHASE", "") != ""
	var states := {}
	var burst_until := -1.0
	var fn := 0
	while tv._sim_time - t0 < secs:
		await process_frame
		fn += 1
		var now: float = tv._sim_time - t0
		if _moving:
			_eye = tv.player_world()  # the flight's camera moves with it: kills and frames from where it is
		for e in tv.runtime.entities.values():
			var k := String(e.key)
			if not (k.begins_with("drone:") or k.begins_with("ballistic:")):
				continue
			if int(e.state) >= 3 and int(states.get(k, 0)) < 3:
				var d: Vector3 = e.world - _eye
				print(
					(
						"KILL %s at %.1f s: %.0f deg, %.1f up, %.1f km"
						% [
							k,
							now,
							fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0),
							rad_to_deg(atan2(d.z, Vector2(d.x, d.y).length())),
							d.length() / 1000.0
						]
					)
				)
				var brg := fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0)
				if absf(wrapf(brg - _cam_d[0], -180.0, 180.0)) < _cam_d[2] / 2.0:
					burst_until = now + 4.0
			states[k] = int(e.state)
		if not dry and now < burst_until and fn % 3 == 0:
			await RenderingServer.frame_post_draw
			var bimg := root.get_texture().get_image()
			bimg.convert(Image.FORMAT_RGB8)
			bimg.save_png(_out.path_join("burst_%04d.png" % int(now * 10.0)))
		if chase and _chased.is_empty() and tv._sim_time - t0 >= next - 3.0:
			_chase_drone()
		if tv._sim_time - t0 >= next:
			var seen := _seen()
			print("T %.0f: %s chased %s" % [next, seen, _chased.get("state", "-")])
			print(
				(
					"  fx %s intercepts %d glow %s"
					% [
						tv.effects.gpu.missiles.counts() if tv.effects.gpu != null else {},
						int(tv.effects.get("intercepts") if tv.effects.get("intercepts") != null else -1),
						tv.get_world_3d().environment.glow_enabled
					]
				)
			)
			if dry:
				var ds := []
				for e in tv.runtime.entities.values():
					if String(e.key).begins_with("drone:"):
						var d: Vector3 = e.world - _eye
						ds.append(
							[
								snappedf(fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0), 1),
								snappedf(d.length() / 1000.0, 0.1),
								int(e.world.z - _ground(e.world)),
								int(e.state)
							]
						)
				print("  drones %s" % [ds])
			if not dry:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.save_png(_out.path_join("hero_%03d.png" % int(next)))
			next += every


## The four-ship of Adirs (ramon_four_ship, _epic_fury_showcase.gd _adirs) in echelon over the Dead Sea at `at`
## (east, north, height above the ground) flying south, the camera ship on its east side looking west past it at the
## batteries' launches and the low sun: HERO_SHIP east, forward, up of the flight's middle (m), the aim that far above
## it (m); HERO_CAM's lens.
func _flight(at: Vector3) -> void:
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	_fly.prepare(id)
	_date()
	var m: Dictionary = s.mission_files_override[0].data
	for e in m.entities.items:
		if int(e.get("0x2c6", -1)) == SUFA:
			e["0x2c6"] = ADIR
	_fly.set_jet(m)
	_fly.arm(m, s.load_json("res://data/missions/ramon_four_ship.json"))
	await _start(id)
	_no_hud = true
	var w := Vector3(at.x, at.y, 0)
	await _in_air(at.z, HOLD_SPEED, w, 180.0)
	_menu(["to:0", "formation", _env("HERO_FORMATION", "echelon_right")])
	_menu(["to:0", "formation", "m:spacing", "close_up"])
	_menu(["to:0", "formation", "m:spacing", "close_up"])
	_hour(float(_env("HERO_HOUR", "18.9")))
	var fa = tv.ai.flight_ai
	await fly(tv, 20.0)
	await _until(func() -> bool: return [2, 3, 4].all(func(i): return float(fa.state(i).slot_error) < 4.0), 60.0)
	# HERO_GATE_N: the raid starts once the flight is south of this northing (the flight's join time varies, so the
	# kills' place relative to the flight is fixed only this way).
	var gate := float(_env("HERO_GATE_N", "0"))
	if gate > 0.0:
		await _until(func() -> bool: return tv.player_world().y <= gate, 120.0)
	_eye = tv.player_world()
	print("flight at %s when the raid starts" % _eye)
	_moving = true
	var jets := _jets()
	var off := _env("HERO_SHIP", "220,40,-6,20").split(",")
	_cam_fn = func():
		var mid := Vector3.ZERO
		for e in jets:
			mid += _pos(e) / jets.size()
		var east := Vector3(1, 0, 0)
		var fwd := Vector3(0, -1, 0)
		var eye: Vector3 = mid + east * float(off[0]) + fwd * float(off[1]) + Vector3(0, 0, float(off[2]))
		return [eye, mid + Vector3(0, 0, float(off[3])), _cam_d[2]]
	await _engagement(false)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	tv.queue_free()
	await frames(3)


## HERO_APRIL=1: the sky of 13 April 2024 (its sun, moon phase and Israel's clock, UTC+3); without it the mission's
## (prepare's) day 79, UTC+2.
func _date() -> void:
	if _env("HERO_APRIL", "") == "":
		return
	TimeOfDay.year = 2024
	TimeOfDay.day = IafFreeCombat.day_of_year(2024, 4, 13)
	TimeOfDay.utc_offset = 3.0


## The batteries on the Dead Sea's western shore, defending round Arad.
func _spawn() -> void:
	var gnd := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, _ground(v))
	var areas := [[gnd.call(ARAD), AREA_R]]
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	for b in BATTERIES + (MORE_BATTERIES if _env("HERO_MORE", "") != "" else []):
		check(not ad.spawn_battery(b[0], gnd.call(b[1]), areas, 90.0).is_empty(), "%s placed" % b[0])


## Shaheds and Pavehs low over the sea round the camera, flying west to Arad and Nevatim (HERO_DRONE_E: the east of
## the first; the batteries' launches come at them).
func _drones() -> void:
	var gnd := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, _ground(v))
	var dr: Node = load("res://shared/ai/drones.gd").of(tv)
	var e0 := float(_env("HERO_DRONE_E", "729000"))
	var n := int(_env("HERO_DRONES", "6"))
	for k in n:
		var from: Vector3 = gnd.call(Vector3(e0 + 500 * (k % 6), 3464000 + 12000.0 * k / maxf(n, 1.0), 0))
		dr.spawn([from, gnd.call(ARAD + Vector3(-6000 * (k % 2), 2000 * (k % 6 - 2.5), 0))], 2, 0.0, 6.0)
	for k in int(_env("HERO_PAVEHS", "2")):
		var from: Vector3 = gnd.call(Vector3(e0 + 3000, 3467000 + 5000 * k, 0))
		dr.spawn([from, gnd.call(ARAD + Vector3(-19000, 0, 0))], 1, 0.0, -1.0, -1, "PAVEH")


## Emads arriving through the stills, aimed round Arad and Nevatim from the east.
func _emads() -> void:
	var gnd := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, _ground(v))
	var bal: Node = load("res://shared/ai/ballistic.gd").of(tv)
	var left := float(_env("HERO_EMAD_LEFT", "70"))
	for k in int(_env("HERO_EMADS", "5")):
		var aim: Vector3 = gnd.call(ARAD + Vector3(-4000 * k, 3000 * (k % 3 - 1), 0))
		var fl: float = IafBallistic.create("EMAD", aim, 85.0 + 4.0 * k).flight()
		bal.spawn("EMAD", aim, 85.0 + 4.0 * k, fl - left - 6.0 * k)


## The camera behind the live Shahed nearest the camera's heading, looking ahead along its way (HERO_CHASE: behind,
## right, up m).
func _chase_drone() -> void:
	var best := INF
	for e in tv.runtime.entities.values():
		if not String(e.key).begins_with("drone:") or int(e.state) >= 3 or e.get("node") == null:
			continue
		var d: Vector3 = e.world - _eye
		var off := absf(wrapf(rad_to_deg(atan2(d.x, d.y)) - _cam_d[0], -180.0, 180.0))
		if off < best:
			best = off
			_chased = e
	if _chased.is_empty():
		return
	var o := _env("HERO_CHASE", "30,8,6").split(",")
	var e: Dictionary = _chased
	print("chasing %s" % e.key)
	_cam_fn = func():
		var at: Vector3 = _pos(e)
		var h := deg_to_rad(float(e.heading))
		var fwd := Vector3(sin(h), cos(h), 0)
		var right := Vector3(cos(h), -sin(h), 0)
		var eye: Vector3 = at - fwd * float(o[0]) + right * float(o[1]) + Vector3(0, 0, float(o[2]))
		return [eye, at + fwd * 400.0 + Vector3(0, 0, 400.0 * tan(deg_to_rad(_cam_d[1]))), _cam_d[2]]


## The interceptors in the air: [count, in the frame, [bearing, elevation, km] of each].
func _seen() -> Array:
	var out := []
	var inside := 0
	var half_h: float = _cam_d[2] / 2.0
	var half_v := rad_to_deg(atan(tan(deg_to_rad(half_h)) * 9.0 / 16.0))
	for m in tv.weapons.missiles:
		if not m.get_meta("owner", {}).get("vertical", false) or m.get_meta("node", null) == null:
			continue
		var n: Node3D = m.get_meta("node")
		var w: Vector3 = tv.scene_to_world(tv.to_local(n.global_position))
		var d := w - _eye
		var brg := fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0)
		var el := rad_to_deg(atan2(d.z, Vector2(d.x, d.y).length()))
		if absf(wrapf(brg - _cam_d[0], -180.0, 180.0)) < half_h and absf(el - _cam_d[1]) < half_v:
			inside += 1
		out.append(
			[snappedf(brg, 1), snappedf(el, 1), snappedf(d.length() / 1000.0, 0.1), String(m.weapon.get("name", "?"))]
		)
	return [out.size(), inside, out]


## A unit vector at `heading` (deg from north) and `pitch` (deg up), world.
static func _dir(heading: float, pitch: float) -> Vector3:
	var h := deg_to_rad(heading)
	var p := deg_to_rad(pitch)
	return Vector3(sin(h) * cos(p), cos(h) * cos(p), sin(p))
