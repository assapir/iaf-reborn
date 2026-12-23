# The Ra'am's guided-bomb lessons (5.3 by day, 5.4 by night) on their own missions, headless: both bombs hit, level at
# 3,600 m. The laser bomb (GBU-28) in AUTO (the auto acquisition switch aft) on Target 3: the pod's picture and the
# cursor keys on the target, the laser on, the release held: it leaves by itself. North, across south both ways, where
# the angle to the target wraps (the nose one side of 180°, the target the other), and from the outside view. The GPS
# bomb (GBU-31) on its PRE target, released in range. A press releases one bomb. The lesson's score counts each.
# A guided bomb ending within 200 m of its aim bursts on the aim (the original's rule, guided.rs `burst_dist`): the
# laser bomb's distance checks that it got that close.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_guided.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## [the lesson, the laser run's heading, the target's bearing, seen from outside]
const RUNS := [
	["guided", 0.0, 0.0, false],
	["guided", 179.8, 180.2, false],
	["guided", 180.2, 179.8, false],
	["night", 0.0, 0.0, true],
]
const RUN_IN := 14000.0
const TARGET_TOP := 3.0  # Target 3's drawn body above its ground
const SPEED := 222.0  # the lesson's 800 km/h

var tv: Node
var w
var c: Control


func run() -> void:
	await require_data()
	for r in RUNS:
		await _lesson(r[0], r[1], r[2], r[3])


func _lesson(lesson: String, heading: float, bearing: float, outside: bool) -> void:
	var what := "%s %.1f to %.1f%s" % [lesson, heading, bearing, ", outside" if outside else ""]
	var s := settings()
	s.sim_jet = "f15i"
	s.mpd_frame = true
	var id := sim_mission("f15i_ground_attack_" + lesson)
	check(id >= 0, "%s: the lesson's mission" % what)
	if id < 0:
		return
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.result = {"pass": true}  # the lesson's own checks (the start-up's clearance) are not flown here
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-guided", false).get_current_dir()
	w = tv.weapons
	c = tv.cockpit
	await _laser(what, heading, bearing, outside)
	await _gps(what)
	await fly(tv, 1.0)
	var got: Array = tv.addon.score().get("graded", []).filter(func(x): return str(x.id) == "guided_hits")
	check(got.size() == 1 and str(got[0].flown).begins_with("100"), "%s: the score counts both (%s)" % [what, got])
	tv.queue_free()
	await frames(3)


func _laser(what: String, heading: float, bearing: float, outside: bool) -> void:
	var target: Vector3 = await _run_in(what, "Target 3", heading, bearing)
	w.pod_power_at = w.now - 3600.0  # cooled down on the way to the range
	await fly(tv, 0.5)
	await _key(18)  # the autopilot level: the pod's 45° to each side keep the target only with the wings level
	await _select("GBU-28", what)
	await _key(125)  # MASTER ARM
	await _key(226)  # the auto acquisition switch aft: CDIP -> AUTO
	check(w.ag_submode() == "CCRP", "%s: AUTO (%s)" % [what, w.ag_submode()])
	await _key(41)
	check(w.eo.mode == w.EoSensor.FLIR, "%s: I: the pod's picture" % what)
	# The cursor goes on the target's top (3 m): the pod's line to the ground under it meets the body first, and the
	# spot would lie 12 m short of the target.
	var top := target + Vector3(0.0, 0.0, TARGET_TOP)
	await _point(top)
	for i in 3:
		w.eo.zoom_step(true)
	await _point(top)
	await _key(44)
	if outside:
		await _key(220)
		await frames(3)
		check(not tv.views.cockpit_like(), "%s: the outside view" % what)
	var n: int = w.stores.total(650, "GBU-28")
	var t0: float = tv._sim_time
	tv._press([64, 0, 0])
	await fly(tv, 0.5)
	if not outside:
		check("AUTO" in str(c.hud.real_hud_prims().get("outer", [])), "%s: held: the HUD shows AUTO" % what)
	while w.stores.total(650, "GBU-28") == n and tv._sim_time - t0 < 60.0:
		await process_frame
	tv._press([65, 0, 0])
	check(w.stores.total(650, "GBU-28") == n - 1, "%s: it leaves by itself (%.0f s)" % [what, tv._sim_time - t0])
	var pitch := float(tv.flight.state().pitch)
	check(absf(pitch) < 10.0, "%s: in level flight (%.0f°)" % [what, pitch])
	if w.guided.is_empty():
		return
	var bomb = w.guided.back()
	while not bomb.ended and tv._sim_time - t0 < 120.0:
		await process_frame
	var off := Vector2(bomb.last_pos.x - target.x, bomb.last_pos.y - target.y).length()
	check(bomb.ended and off < 15.0, "%s: the GBU-28 hits, %.0f m from Target 3" % [what, off])
	if outside:
		await _key(220)


func _gps(what: String) -> void:
	await _select("GBU-31", what)
	check(not w.gps_pre_info().is_empty(), "%s: GBU-31 in PRE" % what)
	var aim: Vector3 = w.gps_aim(Vector3.ZERO)[0]
	var near: Array = tv.runtime.entities.values().filter(
		func(e):
			return (
				String(e.get("name", "")) in ["Target 1", "Target 2"]
				and Vector2(e.world.x - aim.x, e.world.y - aim.y).length() < 20.0
			)
	)
	check(near.size() == 1, "%s: its PRE target is Target 1 or 2 (%s)" % [what, aim])
	if near.is_empty():
		return
	var at: Vector3 = w.own().pos
	var bearing := rad_to_deg(atan2(aim.x - at.x, aim.y - at.y))
	var target: Vector3 = await _run_in(what, String(near[0].name), bearing, bearing)
	await _key(18)
	var t0: float = tv._sim_time
	while not w.ag.get("gps", {}).get("in_range", false) and tv._sim_time - t0 < 60.0:
		await process_frame
	var n: int = w.stores.total(650, "GBU-31")
	tv._press([64, 0, 0])
	await fly(tv, 0.5)
	tv._press([65, 0, 0])
	check(w.stores.total(650, "GBU-31") == n - 1 and not w.gps_bombs.is_empty(), "%s: the GBU-31 released" % what)
	if w.gps_bombs.is_empty():
		return
	var bomb: Dictionary = w.gps_bombs.back()
	while bomb in w.gps_bombs and tv._sim_time - t0 < 180.0:
		await process_frame
	var end: Vector3 = bomb.g.position()
	var off := Vector2(end.x - target.x, end.y - target.y).length()
	check(off < 30.0, "%s: the GBU-31 hits, %.0f m from %s" % [what, off, near[0].name])


## The jet in level flight on `heading`, RUN_IN short of the named target along `bearing`; the target on the ground.
func _run_in(what: String, unit: String, heading: float, bearing: float) -> Vector3:
	var hits: Array = tv.runtime.entities.values().filter(func(e): return String(e.get("name", "")) == unit)
	check(hits.size() == 1, "%s: %s" % [what, unit])
	var target: Vector3 = hits[0].world
	var b := deg_to_rad(bearing)
	var from := target - Vector3(sin(b), cos(b), 0.0) * RUN_IN
	var at := Vector3(from.x, from.y, 3600.0)
	_level_at(at, heading)
	for i in 60:  # until the range's ground has loaded
		if tv.mission_ground(target) != null:
			break
		await fly(tv, 0.5)
	var ground = tv.mission_ground(target)
	check(ground != null, "%s: the range's ground" % what)
	target.z = float(ground) if ground != null else 0.0
	_level_at(at, heading)
	tv.gear_down = false
	tv.throttle = 0.85
	return target


## The jet in level flight at world `at` on `heading` (degrees).
func _level_at(at: Vector3, heading: float) -> void:
	var h := deg_to_rad(heading)
	tv.rig.position = tv.world_to_scene(at)
	tv.flight.start(
		settings().own_dir(),
		tv.player.fm_section,
		tv.rig.position,
		Vector3(0, 0, heading),
		Vector3(sin(h), 0, -cos(h)) * SPEED,
		airborne_flags()
	)


func _select(store: String, what: String) -> void:
	for i in 12:
		if String(w.stores.current_name()) == store:
			break
		await _key(65)
	check(String(w.stores.current_name()) == store, "%s: %s selected (%s)" % [what, store, w.stores.current_name()])


## The pod's (az, el) to world point `p`, wrapped.
func _to(p: Vector3) -> Vector2:
	var o: Dictionary = w.own()
	var d: Vector3 = p - w._eo_from(o)
	var b: Vector2 = w._eo_base(o)
	return Vector2(wrapf(atan2(d.x, d.y) - b.x, -PI, PI), atan2(d.z, Vector2(d.x, d.y).length()) - b.y)


## The cursor keys (records 48 up, 49 left, 50 right, 51 down) held until the pod looks at `p`, one axis at a time;
## then again in slow motion: a key held stops a frame's slew past the point (up to 80 m on the ground at 10 fps, the
## pod at zoom 8 and 14 km), and the bomb goes where the pod looks at its release.
func _point(p: Vector3) -> void:
	for scale in [1.0, 0.05]:
		Engine.time_scale = scale
		await frames(2)  # the frame under way still has the old scale's step
		for axis in 2:
			var err := func() -> float:
				return _to(p)[axis] - w.eo.angles(w.now, w._eo_base(w.own()), w._eo_from(w.own()))[axis]
			var start: float = err.call()
			var i: int = [49, 50, 51, 48][axis * 2 + int(start > 0.0)]
			var t0: float = tv._sim_time
			tv._apply_held(i, tv.keys.records[i].press)
			while err.call() * start > 0.0 and tv._sim_time - t0 < 10.0:
				await process_frame
			tv._apply_held(i, tv.keys.records[i].release)
			await fly(tv, 0.2 * scale)
	Engine.time_scale = 1.0
	await fly(tv, 0.2)


## Key-table record `i` pressed and let go.
func _key(i: int) -> void:
	tv._press(tv.keys.records[i].press)
	await frames(2)
	tv._press(tv.keys.records[i].release)
	await frames(2)
