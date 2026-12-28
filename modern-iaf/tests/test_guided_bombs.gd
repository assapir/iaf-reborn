# Every flyable jet's guided-bomb lessons (ground_attack.guided by day, .night) on their own missions, headless, level
# at 3,600 m: one bomb of each guided type the jet carries hits. The laser bomb as its manual says, on Target 3, the
# pod's picture and the cursor keys on the target, the laser on, the release held until it leaves: the F-16D and F-16I
# release one bomb (SGL) as in CCIP: the press when the cue, at the HUD's lower edge in level flight, is on the target;
# the F-15I in AUTO (the auto acquisition switch aft). The GPS bombs on their PRE targets, released in range. The
# lesson's score counts each. The F-15I's runs also go across south both ways, where the angle to the target wraps, and
# from the outside view.
# A guided bomb ending within 200 m of its aim bursts on the aim (the original's rule, guided.rs `burst_dist`): the
# laser bomb's distance checks that it got that close.
# The pilot acts once a frame: flown at a fixed frame time.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_guided_bombs.gd --log-file <temp> [-- --jet f16i]
extends "res://../tests/godot/base.gd"

## Per jet its laser bomb ("" none), its GPS bombs, and its runs: [the lesson, the laser run's heading, the target's
## bearing, seen from outside].
const JETS := {
	"f16i":
	{
		"laser": "GBU-12",
		"gps": ["GBU-31"],
		"runs": [["guided", 0.0, 0.0, false], ["guided", 179.8, 180.2, false], ["night", 0.0, 0.0, true]]
	},
	"f16d":
	{"laser": "GBU-12", "gps": ["GBU-31"], "runs": [["guided", 0.0, 0.0, false], ["guided", 180.2, 179.8, false]]},
	"f15i":
	{
		"laser": "GBU-28",
		"gps": ["GBU-31"],
		"runs":
		[
			["guided", 0.0, 0.0, false],
			["guided", 179.8, 180.2, false],
			["guided", 180.2, 179.8, false],
			["night", 0.0, 0.0, true]
		]
	},
	"f35i":
	{"laser": "", "gps": ["GBU-31", "GBU-39"], "runs": [["guided", 0.0, 0.0, false], ["guided", 180.2, 179.8, false]]},
	"f15c": {"laser": "", "gps": ["GBU-31"], "runs": [["guided", 0.0, 0.0, false]]},
}
const RUN_IN := 14000.0
## The F-16s' CCIP laser release: in level flight the cue sits at the HUD's lower edge, on the ground about 16 km ahead.
const CCIP_RUN_IN := 26000.0
const TARGET_MID := 1.5  # the middle of Target 3's drawn body above its ground
const SPEED := 222.0  # the lesson's 800 km/h

var tv: Node
var w
var c: Control


func run() -> void:
	await require_data()
	var args := OS.get_cmdline_user_args()
	var only: String = args[args.find("--jet") + 1] if args.has("--jet") else ""
	for jet: String in JETS:
		if only in ["", jet]:
			for r in JETS[jet].runs:
				await _lesson(jet, r[0], r[1], r[2], r[3])


func _lesson(jet: String, lesson: String, heading: float, bearing: float, outside: bool) -> void:
	var what := "%s %s %.1f to %.1f%s" % [jet, lesson, heading, bearing, ", outside" if outside else ""]
	var s := settings()
	s.sim_jet = jet
	s.mpd_frame = true
	var id := sim_mission(jet + "_ground_attack_" + lesson)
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
	# The lesson's 800 km/h, held: at a fixed throttle an F-16 on the level autopilot passes the bombs' 600 kt limit
	# within a minute.
	var hold := func() -> void: tv.throttle = clampf(0.6 + (SPEED - float(tv.flight.state().speed)) * 0.05, 0.0, 1.0)
	process_frame.connect(hold)
	var laser: String = JETS[jet].laser
	if jet == "f35i":
		await _key(54)  # the A-G master mode (elsewhere selecting the bomb enters it)
	await _key(125)  # MASTER ARM
	if laser != "":
		await _laser(what, jet, laser, heading, bearing, outside)
	for store: String in JETS[jet].gps:
		await _gps(what, store, bearing if laser == "" else NAN)
	await fly(tv, 1.0)
	var got: Array = tv.addon.score().get("graded", []).filter(func(x): return str(x.id) == "guided_hits")
	check(got.size() == 1 and str(got[0].flown).begins_with("100"), "%s: the score counts both (%s)" % [what, got])
	process_frame.disconnect(hold)
	tv.queue_free()
	await frames(3)


func _laser(what: String, jet: String, store: String, heading: float, bearing: float, outside: bool) -> void:
	var target: Vector3 = await _run_in(what, "Target 3", heading, bearing, RUN_IN if jet == "f15i" else CCIP_RUN_IN)
	w.pod_power_at = w.now - 3600.0  # cooled down on the way to the range
	await fly(tv, 0.5)
	await _key(18)  # the autopilot level: the pod's 45° to each side keep the target only with the wings level
	await _select(store, what)
	var auto := jet == "f15i"
	if auto:
		await _key(226)  # the auto acquisition switch aft: CDIP -> AUTO
	check(w.ag_submode() == ("CCRP" if auto else "CCIP"), "%s: the release mode (%s)" % [what, w.ag_submode()])
	await _key(41)
	check(w.eo.mode == w.EoSensor.FLIR, "%s: I: the pod's picture" % what)
	if not auto:  # the F-16s: DMS left to the TGP format on the left MFD, DMS down to make it the SOI
		for i in 4:
			if String(c.mfds[0].real.shown()) != "TGP":
				await _key(149)
		for i in 2:
			if c.soi_format() != "TGP":
				await _key(148)
		check(c.soi_format() == "TGP", "%s: the pod commanded (%s)" % [what, c.soi_format()])
	# The cursor goes on the middle of the body, as a player puts it: on its top edge it passes on to the ground behind.
	var mid := target + Vector3(0.0, 0.0, TARGET_MID)
	await _point(mid)
	for i in 3:
		w.eo.zoom_step(true)
	await _point(mid)
	if not auto:
		await _key(151)  # LASER ARM
	await _key(44)
	if outside:
		await _key(220)
		await frames(3)
		check(not tv.views.cockpit_like(), "%s: the outside view" % what)
	var unit := _unit("Target 3")
	var before := [unit.state, unit.damage]
	var n: int = w.stores.total(650, store)
	var t0: float = tv._sim_time
	if not auto:  # as in CCIP: the press when the cue reaches the target
		while _short(target, w.ag.target if w.ag.off else w.ag.impact) > 0.0 and tv._sim_time - t0 < 90.0:
			await process_frame
	var t1: float = tv._sim_time
	var wait := 1.0 if auto else 2.0  # the delayed CCIP's press is 20 km out, the AUTO's 14 km
	tv._press([64, 0, 0])
	await fly(tv, 0.5)
	if auto and not outside:
		check("AUTO" in str(c.hud.real_hud_prims().get("outer", [])), "%s: held: the HUD shows AUTO" % what)
	while w.stores.total(650, store) == n and tv._sim_time - t1 < 60.0 * wait:
		await process_frame
	tv._press([65, 0, 0])
	check(w.stores.total(650, store) == n - 1, "%s: it leaves by itself (%.0f s)" % [what, tv._sim_time - t1])
	var pitch := float(tv.flight.state().pitch)
	check(absf(pitch) < 10.0, "%s: in level flight (%.0f°)" % [what, pitch])
	if w.guided.is_empty():
		return
	var bomb = w.guided.back()
	while not bomb.ended and tv._sim_time - t1 < 120.0 * wait:
		await process_frame
	var off := Vector2(bomb.last_pos.x - target.x, bomb.last_pos.y - target.y).length()
	await _report(what, store, unit, before, off)
	check(bomb.ended and off < 15.0, "%s: the %s hits, %.0f m from Target 3" % [what, store, off])
	if outside:
		await _key(220)


## `run_in`: the run's bearing for a jet with no laser run to set it; NAN from where the jet is.
func _gps(what: String, store: String, run_in: float) -> void:
	await _select(store, what)
	check(not w.gps_pre_info().is_empty(), "%s: %s in PRE" % [what, store])
	var aim: Vector3 = w.gps_aim(Vector3.ZERO)[0]
	var near: Array = tv.runtime.entities.values().filter(
		func(e):
			return (
				String(e.get("name", "")).begins_with("Target ")
				and Vector2(e.world.x - aim.x, e.world.y - aim.y).length() < 20.0
			)
	)
	check(near.size() == 1, "%s: %s's PRE target is one of the lesson's (%s)" % [what, store, aim])
	if near.is_empty():
		return
	var at: Vector3 = w.own().pos
	var bearing := run_in if not is_nan(run_in) else rad_to_deg(atan2(aim.x - at.x, aim.y - at.y))
	var target: Vector3 = await _run_in(what, String(near[0].name), bearing, bearing)
	await _key(18)
	var t0: float = tv._sim_time
	while not w.ag.get("gps", {}).get("in_range", false) and tv._sim_time - t0 < 60.0:
		await process_frame
	var before := [near[0].state, near[0].damage]
	var n: int = w.stores.total(650, store)
	tv._press([64, 0, 0])
	var t1: float = tv._sim_time
	while w.stores.total(650, store) == n and tv._sim_time - t1 < 10.0:
		await fly(tv, 0.5)
	tv._press([65, 0, 0])
	check(w.stores.total(650, store) == n - 1 and not w.gps_bombs.is_empty(), "%s: the %s released" % [what, store])
	if w.gps_bombs.is_empty():
		return
	var bomb: Dictionary = w.gps_bombs.back()
	while bomb in w.gps_bombs and tv._sim_time - t0 < 180.0:
		await process_frame
	var end: Vector3 = bomb.g.position()
	var off := Vector2(end.x - target.x, end.y - target.y).length()
	await _report(what, store, near[0], before, off)
	check(off < 30.0, "%s: the %s hits, %.0f m from %s" % [what, store, off, near[0].name])


## How far (m) along the track the world point `p` still lies short of `target`.
func _short(target: Vector3, p: Vector3) -> float:
	var v: Vector3 = w.own().vel
	return Vector2(target.x - p.x, target.y - p.y).dot(Vector2(v.x, v.y).normalized())


func _unit(name: String) -> Dictionary:
	for e in tv.runtime.entities.values():
		if String(e.get("name", "")) == name:
			return e
	return {}


## One release's line: the miss, the unit's height against its ground, and whether the blast reached it (`before`: its
## [state, damage] at the release). The unit stands on its ground (the miss alone passes on a hulk left buried).
func _report(what: String, store: String, e: Dictionary, before: Array, off: float) -> void:
	await frames(3)
	var g = tv.terrain.height_at(tv.world_to_scene(e.world))
	var scored: bool = [e.state, e.damage] != before
	print(
		(
			"RELEASE %s: %s on %s, %.1f m off; unit at %.1f m, ground %s m; scored %s"
			% [what, store, e.name, off, e.alt, g, scored]
		)
	)
	check(g != null and absf(float(e.alt) - g) < 1.0, "%s: %s stands on its ground" % [what, e.name])
	check(scored, "%s: the %s scores on %s" % [what, store, e.name])


## The jet in level flight on `heading`, RUN_IN short of the named target along `bearing`; the target on the ground.
func _run_in(what: String, unit: String, heading: float, bearing: float, run := RUN_IN) -> Vector3:
	var hits: Array = tv.runtime.entities.values().filter(func(e): return String(e.get("name", "")) == unit)
	check(hits.size() == 1, "%s: %s" % [what, unit])
	var target: Vector3 = hits[0].world
	var b := deg_to_rad(bearing)
	var from := target - Vector3(sin(b), cos(b), 0.0) * run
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
	if w.release_pairs:
		w.ripple_event(-1, true)  # the SMS's OSB: SGL, one bomb a press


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
