# The floating origin (docs/rendering.md §11, terrain_view.gd _rebase), headless, on the Sufa's weapons range: the
# jet put 300 km from the flight's start, flying.
# - The scene node is moved by −render_shift, a multiple of REBASE_M within REBASE_M of the camera on X and Z.
# - A rebase while flying: the camera's scene position goes on without a jump.
# - Precision there: moved 0.5 mm a frame, a part of the jet 1.3 m from the eye keeps its place against the camera to
#   0.5 mm, inside the F-35I's 9.6 mm screen pull (cockpit3d.gd SCREEN_PULL); without the shift a global position
#   300 km out rounds to 31 mm.
# - The HUD's projection of a world point lands on the node drawn there.
# - Hit accuracy: a gun pass brings down a drone 300 km from the start.
# - The origin follows the jet (_move_origin): 1,600 km out the jet's scene position stays near Godot's origin and it
#   moves on in even steps; a move keeps every node's global place, the jets' world places and an AI pair's station;
#   the frame's flight state is read again, and an effect laid after the move is drawn at its place.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_floating_origin.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const FAR_M := 300000.0

var tv: Node
var w


func _press(k: Key, down := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.pressed = down
	tv._unhandled_input(e)


## The jet level at world `at` on `heading` (degrees) at `speed` m/s.
func _put(at: Vector3, heading: float, speed: float) -> void:
	var h := deg_to_rad(heading)
	var sp: Vector3 = tv.world_to_scene(at)
	var v: Vector3 = w.Terrain.dir_to_scene(Vector3(sin(h), cos(h), 0)) * speed
	tv.rig.position = sp
	tv.flight.start(settings().own_dir(), tv.player.fm_section, sp, Vector3(0, 0, heading), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85


func _behind(e: Dictionary, dist: float, speed: float) -> void:
	var h := deg_to_rad(float(e.heading))
	_put(tv.runtime._world_of(e) - Vector3(sin(h), cos(h), 0) * dist, float(e.heading), speed)


func _until(f: Callable, s: float) -> bool:
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < s and not f.call():
		await fly(tv, 0.1)
	return f.call()


func _shift_ok() -> bool:
	var c: Vector3 = tv.to_local(tv.get_viewport().get_camera_3d().global_position)
	var s: Vector3 = tv.render_shift
	return (
		tv.position == -s
		and fmod(s.x, tv.REBASE_M) == 0.0
		and fmod(s.z, tv.REBASE_M) == 0.0
		and s.y == 0.0
		and maxf(absf(c.x - s.x), absf(c.z - s.z)) <= tv.REBASE_M
	)


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_range")
	check(load("res://flight/fly.gd").prepare(id), "mission %d prepared as the front end's Fly" % id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-origin", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	s.invulnerable = true
	w = tv.weapons
	check(tv.render_shift == Vector3.ZERO and tv.position == Vector3.ZERO, "at the start: no shift")
	# 300 km from the start, inside the theatre (the first way with terrain there).
	var j: Vector3 = tv.player_world()
	var far := Vector3.INF
	for d in [Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var p: Vector3 = j + d * FAR_M
		var t: Vector2 = tv.terrain.godot_to_terrain(tv.world_to_scene(p))
		var th: Array = tv.terrain._theatre
		if t.x > th[0] and t.x < th[2] and t.y > th[1] and t.y < th[3]:
			far = p
			break
	check(far != Vector3.INF, "terrain 300 km from the start")
	if far == Vector3.INF:
		return
	var g = tv.mission_ground(far)
	far.z = float(g if g != null else 0.0) + 1500.0
	var shifts := []
	tv.rebased.connect(func(d: Vector3): shifts.append(d))
	_put(far, 0.0, 200.0)
	await fly(tv, 1.0)
	check(not shifts.is_empty() and _shift_ok(), "300 km out: the scene shifted by %s (%s)" % [tv.render_shift, shifts])

	# A rebase in flight: due east at 250 m/s from 1 km short of the next cell's edge; the camera's scene position
	# moves on by its speed each frame, without a jump.
	var e0: float = tv.render_shift.x + tv.REBASE_M - 1000.0
	_put(Vector3(tv.terrain.world_origin.x + e0, far.y, far.z), 90.0, 250.0)
	await frames(2)
	shifts.clear()
	var cam: Camera3D = tv.get_viewport().get_camera_3d()
	var prev: Vector3 = tv.to_local(cam.global_position)
	var worst := 0.0
	var t0: float = tv._sim_time
	while shifts.is_empty() and tv._sim_time - t0 < 10.0:
		await process_frame
		var now: Vector3 = tv.to_local(cam.global_position)
		worst = maxf(worst, (now - prev).length())
		prev = now
	for i in 5:
		await process_frame
		var now: Vector3 = tv.to_local(cam.global_position)
		worst = maxf(worst, (now - prev).length())
		prev = now
	check(
		shifts.size() == 1 and shifts[0] == Vector3(tv.REBASE_M, 0, 0) and _shift_ok(),
		"flying east the scene shifted one cell (%s)" % [shifts]
	)
	# 250 m/s: about 4 m a frame; a jump would be the cell, 4096 m.
	check(worst < 20.0, "the camera moved on through the rebase without a jump (at most %.1f m a frame)" % worst)

	# Precision: the flight model stopped, the rig moved 0.5 mm a frame; a part of the jet 1.3 m from the eye (a 3D
	# cockpit's screen, drawn in the flight's world) keeps its place against the camera.
	tv.fm_stopped = true
	var part := Node3D.new()
	tv.rig.add_child(part)
	part.position = Vector3(0.31, -0.47, -1.13)
	var want: Vector3 = tv.camera.transform.affine_inverse() * part.position
	var err := 0.0
	var base: Vector3 = tv.rig.position
	for i in 20:
		tv.rig.position = base + Vector3(i * 0.0005, 0, i * 0.0005)
		await process_frame
		var rel: Vector3 = tv.camera.global_transform.affine_inverse() * part.global_position
		err = maxf(err, (rel - want).length())
	part.queue_free()
	check(err < 5e-4, "300 km out a part 1.3 m from the eye holds its place against it to %.3f mm" % (err * 1000.0))
	tv.fm_stopped = false

	# Hit accuracy: a drone 300 km out, a gun pass from 200 m behind it (as test_enemy_drones.gd).
	var dr: Node = load("res://shared/ai/drones.gd").of(tv)
	var at: Vector3 = tv.player_world()
	at.z -= 1000.0
	var salvo: Dictionary = dr.spawn([at, at + Vector3(0, 4000, 0)], 1, 500.0, 5.0)
	check(not salvo.is_empty(), "a drone spawned 300 km out")
	if salvo.is_empty():
		return
	check(await _until(func(): return salvo.ents.all(func(x): return x != null), 12.0), "launched")
	var drone: Dictionary = salvo.ents[0]
	_behind(drone, 300.0, 200.0)
	await fly(tv, 0.2)
	# The HUD's frame: the drone's world point projects where its node is drawn.
	var a: Vector2 = tv.camera.unproject_position(tv.world_to_global(tv.runtime._world_of(drone)))
	var b: Vector2 = tv.camera.unproject_position(drone.node.global_position)
	check(a.distance_to(b) < 1.0, "the HUD's projection lands on the drone (%.2f px off)" % a.distance_to(b))
	_press(KEY_A, true, true)
	_press(KEY_A, false, true)
	w.safety_off = true
	for attempt in 3:
		_press(KEY_TAB)
		for k in 12:
			_behind(drone, 200.0, 200.0)
			await frames(1)
			var o: Dictionary = w.own()
			_put(tv.runtime._world_of(drone) - w.shot_line(o) * 200.0, float(drone.heading), 200.0)
			await fly(tv, 0.05)
		_press(KEY_TAB, false)
		await fly(tv, 1.0)
		if int(drone.state) >= 3:
			break
	check(int(drone.state) >= 3, "300 km out a gun pass brings the drone down (state %d)" % drone.state)
	check(_shift_ok(), "the shift still follows the camera (%s)" % tv.render_shift)
	await _origin_follows()


## A node's path under the scene node, for a message.
func _path(n: Node) -> String:
	return String(tv.get_path_to(n))


## Every Node3D under the scene node (not in a viewport of its own) with its global position.
func _globals() -> Dictionary:
	var out := {}
	var stack: Array = [tv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if c is SubViewport:
				continue
			if c is Node3D and c.is_inside_tree():
				out[c] = (c as Node3D).global_position
			stack.append(c)
	return out


## The origin follows the jet (Modern IAF, terrain_view.gd _move_origin): 1,600 km from the start (Iran's distance)
## the kept positions stay near Godot's origin, so the jet moves on in even steps; a move keeps every node, the jets'
## places and the AI pair's station.
func _origin_follows() -> void:
	var moves := []
	tv.origin_moved.connect(func(d: Vector3): moves.append(d))
	var far: Vector3 = tv.player_world() + Vector3(1500000.0, 560000.0, 0.0)
	far.z = 6000.0
	_put(far, 90.0, 250.0)
	await frames(3)
	var p: Vector3 = tv.rig.position
	check(not moves.is_empty(), "1,600 km out: the origin moved (%s)" % [moves])
	check(
		maxf(absf(p.x), absf(p.z)) < tv.ORIGIN_M + tv.REBASE_M and _shift_ok(),
		"1,600 km out the jet's scene position stays near the origin (%s)" % p
	)
	check(
		tv.scene_to_world(p).distance_to(far) < 100.0,
		"its world place is the one put (%.1f m off)" % tv.scene_to_world(p).distance_to(far)
	)
	# Even steps: at 250 m/s a frame moves the jet about 2.5 m; 32-bit positions 1,600 km out would step by 0.125 m,
	# 5 % of a step. A step over the sim time it took (the rig is placed in the frame before the test resumes, so the
	# frame's own delta is the next step's); neighbouring steps (the jet speeds up slowly).
	var steps := PackedFloat64Array()
	var prev: Vector3 = tv.rig.position
	var t_prev: float = tv._sim_time
	for i in 40:
		await process_frame
		var now: Vector3 = tv.rig.position
		var dt: float = tv._sim_time - t_prev
		if moves.size() == 1 and dt > 0.0:
			steps.append((now - prev).length() / dt)
		prev = now
		t_prev = tv._sim_time
	var jump := 0.0
	for i in range(1, steps.size()):
		jump = maxf(jump, absf(steps[i] - steps[i - 1]))
	check(
		steps.size() > 10 and jump < 1.0,
		(
			"1,600 km out the jet moves on evenly (%.1f to %.1f m/s, at most %.3f m/s between frames)"
			% [Array(steps).min(), Array(steps).max(), jump]
		)
	)

	# An AI pair on station 20 km ahead (IafAi), on its CAP orbit (15 km round the station). Then a move: every node
	# keeps its global place, every jet its world place, and the pair's station its world place (the flight's kept
	# points: crates/iaf-ai tests/intercept.rs rebased_pair_intercepts_on).
	var j: Vector3 = tv.player_world()
	var station := Vector3(j.x + 20000.0, j.y, 6000.0)
	var a: Dictionary = tv.ai.spawn("mig29a", station, 180.0, [])
	var b: Dictionary = tv.ai.spawn("mig29a", station + Vector3(1500, 0, 0), 180.0, [])
	check(not a.is_empty() and not b.is_empty(), "the pair 1,600 km out")
	if a.is_empty() or b.is_empty():
		return
	var pair: RefCounted = tv.ai.enemy_flight([a, b], station)
	check(pair != null, "flown as an enemy pair")
	if pair == null:
		return
	await fly(tv, 2.0)
	var jets := [a, b]
	var world_of := func(e: Dictionary) -> Vector3: return tv.scene_to_world(e.pilot.flight.state().position)
	var before := _globals()
	var at_origin := {}
	for n in before:
		if tv.to_local(before[n]).length() < 0.01:
			at_origin[n] = true
	var w0: Array = jets.map(world_of)
	var me0: Vector3 = tv.scene_to_world(tv.flight.state().position)
	var s := Vector3(tv.ORIGIN_M, 0.0, -2.0 * tv.ORIGIN_M)
	tv._move_origin(s)
	var after := _globals()
	# A node at the scene's origin before and after stays there by design: a container (its children move) or a node
	# drawn from points its owner moves (move_origin: the trails, the puffs, the vapour ribbons).
	var worst := 0.0
	var worst_at := ""
	var kept := {}
	for n in before:
		if after.has(n) and not (at_origin.has(n) and tv.to_local(after[n]).length() < 0.01):
			kept[n] = true
			var e: float = (after[n] - before[n]).length()
			if e > worst:
				worst = e
				worst_at = _path(n)
	check(
		kept.has(tv.rig) and kept.has(a.node) and kept.size() > 100,
		"the nodes compared: %d, the jet's and the pair's among them" % kept.size()
	)
	check(worst < 0.1, "a move keeps every node's global place (worst %.3f m: %s)" % [worst, worst_at])
	check(tv.origin_move_us < 16000, "the move took %d µs" % tv.origin_move_us)
	var moved := 0.0
	for i in jets.size():
		moved = maxf(moved, world_of.call(jets[i]).distance_to(w0[i]))
	moved = maxf(moved, tv.scene_to_world(tv.flight.state().position).distance_to(me0))
	check(moved < 0.1, "a move keeps every jet's world place (worst %.3f m)" % moved)
	var fs: Dictionary = tv.flight_state()
	check(fs.position == tv.flight.state().position, "the frame's flight state is read again in the new frame")
	var st: Vector3 = pair.state(1).station
	check(
		st.distance_to(tv.world_to_scene(station)) < 1.0,
		"a move keeps the pair's station (%.1f m off)" % st.distance_to(tv.world_to_scene(station))
	)
	# What an effect lays after the move is drawn at its scene point: the effects' drawing nodes (the GPU pools, the
	# puff layers) are at the scene's origin.
	await process_frame  # the GPU pools' twins join the tree at the frame's end (gpu_fx.gd move_origin)
	var fx: Node3D = tv.effects
	var draw: Array = [fx.get("_mm_smoke"), fx.get("_mm_fire")]
	if fx.gpu != null:
		draw.append_array([fx.gpu._smoke, fx.gpu._fire, fx.gpu._sparks, fx.gpu._debris, fx.gpu._embers])
	var q: Vector3 = tv.rig.position
	var fx_off := 0.0
	for n in draw:
		if n != null:
			fx_off = maxf(fx_off, ((n as Node3D).global_transform * q - tv.to_global(q)).length())
	check(fx_off < 0.01, "an effect laid after the move is drawn at its place (%.3f m off)" % fx_off)
	await fly(tv, 5.0)
	check(pair.state(1).phase == "cap", "the pair flies on its CAP (%s)" % pair.state(1).phase)
