# The tyres stand on the drawn ground (the user, 2026-11-15: "the wheels of the plane are not strictly above ground
# but half on it"): each jet at its base (the Sufa at Ramon, the Barak at Ramat David, the F-35I at Nevatim), parked
# after the gear settles, taxiing along the base's taxi-out path, and lined up on the runway; its outside model's tyre
# bottoms (the lowest vertices of the nose wheel and of each main wheel) within TOLERANCE_M of the terrain's surface
# under each (the apron and the runway are the terrain's own mesh, painted by terrain.gdshader). The 6-DoF stands its
# gear at the model's wheels (IafFlight.set_gear_clearance) and each wheel on the ground under itself
# (set_ground_slope). The taxi is test_mvp.gd's (_start, _taxi).
# Then the take-off roll and rotation (the user, 3 Dec 2026, of a Sufa's take-off: "The plane tail hit the ground"):
# with the 6-DoF's pitch over ROTATING_DEG on its wheels, the main tyres stay on the runway and every part of the
# drawn airframe behind them stays above it (the model drawn at the 6-DoF's c.g., terrain_view.gd
# _fit_model_to_flight; the jet's sitting angle giving way, aircraft_model.gd _apply_sit).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_wheels.gd --log-file <temp>
extends "res://tests/test_mvp.gd"

## A tyre's bottom within this of the ground, m (above: floating; below: sunk). Strut sag is not drawn.
const TOLERANCE_M := 0.06
## The 6-DoF's pitch (deg) from which a rotation's wheels and tail are measured.
const ROTATING_DEG := 5.0
## The pull starts this much under test_mvp.gd's rotation speed and holds this pitch (deg), so the jet rotates
## on its wheels before the wing lifts it (the 6-DoF's tail strike: 15° on the F-16s, 21° on the F-35I).
const EARLY_KT := 25.0
const HOLD_DEG := 13.0
## A main tyre's bottom within this of the runway while rotating, m: the struts extend as the wing takes the weight.
const ROTATING_TOLERANCE_M := 0.1


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-wheels-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	for id in JETS:
		var tv := await _start(JETS[id][1] + "_takeoff")
		tv.addon.rules = {}  # unscored: no clearance needed to taxi
		tv._command([28, 6, 0])  # the chase view: the outside model drawn
		await fly(tv, 3.0)
		_check_tyres(tv, "%s parked" % JETS[id][0])
		tv._command([200, 0, 0])  # Start engine
		check(await _until(tv, func(): return tv.flight.state().engine_on, 120.0), "%s: the engine runs" % id)
		var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[JETS[id][2]]
		var path: Array = []
		for i in int(s.TaxiWayPtsFrom):
			path.append(Vector2(float(s["FromTaxiPtX%d" % i]), float(s["FromTaxiPtY%d" % i])))
		tv.brakes = false
		tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
		tv.scripted_stick = Vector2.ZERO
		# The taxi out runs on while the tyres are measured on the way (20 s of sim time in).
		var done := {}
		var go := func() -> void: done.ok = await _taxi(tv, path, float(s.RunwayNumber))
		go.call()
		await fly(tv, 20.0)
		var kt := float(tv.flight.state().get("speed_kt", 0.0))
		check(kt > 3.0, "%s: taxiing (%.0f kt)" % [id, kt])
		_check_tyres(tv, "%s taxiing" % JETS[id][0])
		while not done.has("ok"):
			await process_frame
		check(done.ok, "%s: lined up on the runway" % id)
		await fly(tv, 2.0)
		_check_tyres(tv, "%s on the runway" % JETS[id][0])
		await _rotation(tv, id, path[-1], float(s.RunwayNumber))
		Engine.time_scale = 1.0


## Full power down the runway and a full pull from EARLY_KT under the rotation speed, held to HOLD_DEG; each frame
## on the wheels from ROTATING_DEG: the main tyres on the runway and the airframe behind them above it.
func _rotation(tv: Node, id: String, lineup: Vector2, hdg: float) -> void:
	var jet: String = JETS[id][0]
	var dir := Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)))
	tv.throttle = 1.0
	tv._throttle_event()
	var t0: float = tv._sim_time
	var most := -INF  # the most pitch measured on the wheels
	var tail := INF  # the tail's least height over the runway then, m
	var tyre := 0.0  # a main tyre's largest gap then, m
	while tv._sim_time - t0 < 90.0 and not tv.crashed:
		var st: Dictionary = tv.flight.state()
		if not st.on_ground:
			break
		var w: Vector3 = tv.player_world()
		_drive_roll(tv, _bearing_err(tv, lineup + dir * ((Vector2(w.x, w.y) - lineup).dot(dir) + 300.0)))
		var pull: bool = float(st.speed_kt) > ROTATE_KT[id] - EARLY_KT and float(st.pitch) < HOLD_DEG
		tv.scripted_stick = Vector2(0, 1.0 if pull else 0.0)
		Engine.time_scale = 1.0 if float(st.speed_kt) > ROTATE_KT[id] - 20.0 else TIME_SCALE
		if float(st.pitch) >= ROTATING_DEG:
			var low := _lowest(tv)
			most = maxf(most, float(st.pitch))
			for k in ["left", "right"]:
				var g = tv.terrain.height_at(low[k])
				tyre = maxf(tyre, absf(low[k].y - float(g)) if g != null else INF)
			var g = tv.terrain.height_at(low.tail)
			tail = minf(tail, low.tail.y - float(g) if g != null else -INF)
		await process_frame
	tv.scripted_stick = null
	tv.scripted_rudder = null
	check(not tv.crashed and most >= ROTATING_DEG + 2.0, "%s: rotated on the wheels to %.1f deg" % [jet, most])
	check(tyre <= ROTATING_TOLERANCE_M, "%s rotating: the main tyres on the runway (gap up to %.3f m)" % [jet, tyre])
	check(tail > 0.0, "%s rotating to %.1f deg: the tail clear of the runway (least %.2f m)" % [jet, most, tail])


## The lowest vertex of each wheel (nose: more than 1.5 m ahead of the c.g.; mains: either side) against the
## terrain's height under it.
func _check_tyres(tv: Node, what: String) -> void:
	var low := _lowest(tv)
	low.erase("tail")
	check(low.size() == 3, "%s: the three wheels found %s" % [what, low.keys()])
	for k in low:
		var g = tv.terrain.height_at(low[k])
		var gap: float = low[k].y - float(g) if g != null else INF
		check(absf(gap) <= TOLERANCE_M, "%s: the %s tyre on the ground (%+.3f m)" % [what, k, gap])


## The drawn jet's lowest vertices (world): of the nose wheel (more than 1.5 m ahead of the c.g.), of each main wheel
## (either side), and of the airframe more than 1.2 m behind the c.g. (`tail`: behind the main gear).
func _lowest(tv: Node) -> Dictionary:
	var a: Node3D = tv.aircraft
	var fwd: Vector3 = -tv.rig.global_transform.basis.z
	var right: Vector3 = tv.rig.global_transform.basis.x
	var low := {}
	for mi in a.find_children("*", "MeshInstance3D", true, false):
		# The model's own meshes (owned by its glTF scene): not the effects added on it (the afterburner's flame).
		if not mi.is_visible_in_tree() or mi.mesh == null or mi.owner == null:
			continue
		var xf: Transform3D = mi.global_transform
		for sf in mi.mesh.get_surface_count():
			var arr = mi.mesh.surface_get_arrays(sf)
			if arr.is_empty():
				continue
			for v in arr[Mesh.ARRAY_VERTEX]:
				var w: Vector3 = xf * v
				var d: Vector3 = w - tv.rig.global_position
				var along := d.dot(fwd)
				var k := (
					"nose" if along > 1.5 else ("tail" if along < -1.2 else ("right" if d.dot(right) > 0.0 else "left"))
				)
				if not low.has(k) or w.y < low[k].y:
					low[k] = w
	return low
