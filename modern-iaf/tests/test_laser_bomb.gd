# The guided-bomb lesson's laser bomb as its briefing says it, on the lesson's own mission, headless: level at 3,600 m
# towards Target 3 on the autopilot, the bomb selected, I (the FLIR page), the F-16s' TGP the SOI, the cursor keys on
# the target, LASER ARM, the laser on, the release held: the bomb leaves by itself in level flight, hits, and the
# lesson's `guided_hits` counts it. North, and across south both ways, where the angle to the target wraps: the nose on
# one side of 180°, the target on the other.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_laser_bomb.gd --log-file <temp> [-- --jet f15i]
extends "res://../tests/godot/base.gd"

## Per jet its bomb. The Ra'am's lesson, where it is not compiled: its base's range, unscored.
const BOMBS := {"f16i": "GBU-12", "f16d": "GBU-12", "f15i": "GBU-28"}
## [the heading, the target's bearing, seen from outside]: the last ones 3° off the track, and from the outside view.
const RUNS := [
	[0.0, 0.0, false],
	[176.0, 176.0, false],
	[184.0, 184.0, false],
	[179.8, 180.2, false],
	[180.2, 179.8, false],
	[0.0, 3.0, false],
	[0.0, 0.0, true]
]
const RUN_IN := 14000.0
const SPEED := 222.0  # the lesson's 800 km/h

var tv: Node
var w
var c: Control


func run() -> void:
	await require_data()
	var args := OS.get_cmdline_user_args()
	var only: String = args[args.find("--jet") + 1] if args.has("--jet") else ""
	for jet: String in BOMBS:
		if only in ["", jet]:
			for r in RUNS:
				await _drop(jet, r[0], r[1], r[2])


func _drop(jet: String, heading: float, bearing: float, outside: bool) -> void:
	var what := "%s heading %.1f to %.1f%s" % [jet, heading, bearing, ", outside" if outside else ""]
	var s := settings()
	s.sim_jet = jet
	s.mpd_frame = true
	var id := sim_mission(jet + "_ground_attack_guided")
	var lesson := id >= 0 and FileAccess.file_exists(s.readable_mission(jet + "_ground_attack_guided"))
	if not lesson:
		id = sim_mission("hatzerim_range")
	if jet == "f15i":  # its lesson's bombs, also where the lesson's own file with its load is missing
		var rec := ProjectSettings.globalize_path("res://data/db/units/f15i.json")
		IafPilotLog.set_loadout(s.records_db(), s.pilot(), jet, IafBriefing.put(rec, "", 2, "gbu-28", true))
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	if jet == "f15i":
		IafPilotLog.set_loadout(s.records_db(), s.pilot(), jet, "")
	tv.addon.result = {"pass": true}  # the lesson's own checks (the start-up's clearance) are not flown here
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-laser", false).get_current_dir()
	w = tv.weapons
	c = tv.cockpit
	var name := "Target 3" if lesson else "Target 1"
	var hits: Array = tv.runtime.entities.values().filter(func(e): return String(e.get("name", "")) == name)
	check(hits.size() == 1, "%s: %s" % [what, name])
	if hits.is_empty():
		return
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
	if ground == null:
		return
	target.z = float(ground)
	_level_at(at, heading)
	tv.gear_down = false
	tv.throttle = 0.85
	w.release_pairs = false  # SGL: one bomb a press
	w.pod_power_at = w.now - 3600.0  # cooled down on the way to the range
	await fly(tv, 0.5)
	await _key(18)  # the autopilot level: the pod's 45° to each side keep the target only with the wings level
	for i in 12:
		if String(w.stores.current_name()) == BOMBS[jet]:
			break
		await _key(65)
	check(String(w.stores.current_name()) == BOMBS[jet], "%s: %s selected" % [what, w.stores.current_name()])
	await _key(41)
	check(w.eo.mode == w.EoSensor.FLIR, "%s: I: the pod's picture" % what)
	if jet != "f15i":  # the F-16s: DMS left to the TGP format on the left MFD, DMS down to make it the SOI
		for i in 4:
			if String(c.mfds[0].real.shown()) != "TGP":
				await _key(149)
		for i in 2:
			if c.soi_format() != "TGP":
				await _key(148)
	check(c.soi_format() == ("TGP"), "%s: the pod commanded (%s)" % [what, c.soi_format()])
	await _point(target)
	for i in 3:
		w.eo.zoom_step(true)
	await _point(target)
	var held: Vector2 = w.eo.angles(w.now, w._eo_base(w.own()), w._eo_from(w.own()))
	check(held.distance_to(_to(target)) < 0.02, "%s: the pod held on the target (%s, %s)" % [what, held, _to(target)])
	await _key(151)
	await _key(125)
	await _key(44)
	if outside:
		await _key(220)
		await frames(3)
		check(not tv.views.cockpit_like(), "%s: the outside view" % what)
	var n: int = w.stores.total(650, BOMBS[jet])
	var t0: float = tv._sim_time
	tv._press([64, 0, 0])
	await fly(tv, 0.5)
	if jet == "f15i" and not outside:
		var shown := str(c.hud.real_hud_prims().get("outer", []))
		check("AUTO" in shown and "TREL" in shown, "%s: held: the HUD shows AUTO and the time to release" % what)
	while w.stores.total(650, BOMBS[jet]) == n and tv._sim_time - t0 < 60.0:
		await process_frame
	tv._press([65, 0, 0])
	check(
		w.stores.total(650, BOMBS[jet]) == n - 1, "%s: the bomb leaves by itself (%.0f s)" % [what, tv._sim_time - t0]
	)
	var pitch := float(tv.flight.state().pitch)
	check(absf(pitch) < 10.0, "%s: in level flight (%.0f°)" % [what, pitch])
	if w.guided.is_empty():
		return
	var bomb = w.guided.back()
	while not bomb.ended and tv._sim_time - t0 < 120.0:
		await process_frame
	var hk: Dictionary = hits[0]
	print("PROBE burst %s aim %s target %s hulk world %s alt %s state %s dmgable %s shield %s damage %s size %s strength %s duds %d arm %s power %s radius %s now %.1f" % [bomb.last_pos, bomb.aim, target, hk.world, hk.get("alt"), hk.state, hk.damageable, hk.shield, hk.damage, hk.size, hk.strength, w.duds, bomb.get_meta("arm", {}), bomb.weapon.power, bomb.weapon.radius, w.now])
	var off: float = Vector2(bomb.last_pos.x - target.x, bomb.last_pos.y - target.y).length()
	check(off < 15.0, "%s: it hits %.0f m from the target" % [what, off])
	await fly(tv, 1.0)
	if lesson:
		var got: Array = tv.addon.score().get("graded", []).filter(func(x): return str(x.id) == "guided_hits")
		check(got.size() == 1 and str(got[0].flown).begins_with("100"), "%s: the score counts it (%s)" % [what, got])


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


## The pod's (az, el) to world point `p`, wrapped.
func _to(p: Vector3) -> Vector2:
	var o: Dictionary = w.own()
	var d: Vector3 = p - w._eo_from(o)
	var b: Vector2 = w._eo_base(o)
	return Vector2(wrapf(atan2(d.x, d.y) - b.x, -PI, PI), atan2(d.z, Vector2(d.x, d.y).length()) - b.y)


## The cursor keys (records 48 up, 49 left, 50 right, 51 down) held until the pod looks at `p`, one axis at a time.
func _point(p: Vector3) -> void:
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
		await fly(tv, 0.2)


## Key-table record `i` pressed and let go.
func _key(i: int) -> void:
	tv._press(tv.keys.records[i].press)
	await frames(2)
	tv._press(tv.keys.records[i].release)
	await frames(2)
