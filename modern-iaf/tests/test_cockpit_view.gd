# The 3D cockpit's view in every sim jet (shared/cockpit/cockpit.gd view_3d_focal, Settings.zoom_steps;
# modern-iaf/docs/cockpit.md §2). Each jet's start: the same default view, the wide one (VIEW_3D_WIDE_DEG across, zoom
# at ZOOM_MIN) with the head straight ahead, the F-16s' eye at the detailed model's pilot eye (the Barak's view as the
# Sufa's: the Mac play test's P1 of 2026-11-11). The wheel: each step up narrows the view to the narrow end and stops
# there; a step the other way within the scroll is dropped (macOS's end-of-scroll and momentum events), after a pause it
# zooms out, past the wide view to the widest (Settings.cockpit_widest_deg) and no further; the zoom keys the same; the
# trackpad's pan zooms the same way. The wheel zooms toward the pointer: the cockpit's point under it
# stays under it. The lean keys (command 204), held, ease the eye to their side, the release brings it back to the
# seat. The pilot's body: off in every jet (no model loaded, no checklist board); then, switched on
# (Settings.pilot_body), the man's or the woman's by the pilot's Gender; the gloves on the stick's and the
# throttle's grips; the throttle's shape keys move the arm only. The F-15I looking back: the head past its headrest.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_cockpit_view.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## keys.json records 126-131 as iaf-sim own compiles them: [DIK, axis, way] (Shift: modifiers 0x22).
const LEAN_RECORDS := [[0xcb, 0, -1], [0xcd, 0, 1], [0xc8, 2, -1], [0xd0, 2, 1], [0xc9, 1, 1], [0xd1, 1, -1]]
const Baz := preload("res://tests/_f15c_jet.gd")
## Each sim jet's start-up mission.
const JETS := {"f16i": 2011, "f16d": 2021, "f35i": 2031}


func run() -> void:
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	s.pilot_body = true  # the body's own checks; off again at the end (_body_off)
	var am: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var f16_eye: Vector3 = am.detailed_cockpit(load("res://shared/util/gltf.gd").DETAILED["f16_h.gltf"], true)[1]
	for jet in JETS:
		var tv := await _start(JETS[jet])
		var c: Control = tv.cockpit
		var w: float = c.get_viewport_rect().size.x
		var fov := rad_to_deg(2.0 * atan(w / 2.0 / c.focal_length()))
		check(c.three_d() and c.zoom == c.ZOOM_MIN, "%s: the 3D cockpit at the wide zoom (%.2f)" % [jet, c.zoom])
		check(absf(fov - c.VIEW_3D_WIDE_DEG) < 0.1, "%s: the wide view by default (%.1f°)" % [jet, fov])
		check(tv.views.head_angles() == Vector2.ZERO, "%s: the head straight ahead" % jet)
		if jet.begins_with("f16"):
			check(tv._own_eye.is_equal_approx(f16_eye), "%s: the eye at the F-16's pilot eye (%s)" % [jet, tv._own_eye])
			_right_glove(tv.cockpit_3d, jet)
			_left_glove(tv.cockpit_3d, jet)
			_indexers_whole(tv.cockpit_3d, jet)
		else:
			_gloves_on_grips(tv.cockpit_3d, jet)
		_legs_still(tv.cockpit_3d, jet)
		_whole(tv, jet)
		var body: Node3D = tv.cockpit_3d.pilot_body
		check(body != null and body.name == _body(jet), "%s: the man's body (%s)" % [jet, body.name if body else ""])
		await _zoom_out(tv, jet)
		await _zoom_at_pointer(tv)
		await _lean(tv, jet)
		if jet == "f16i":
			await _wheel(c)
			c.zoom = c.ZOOM_MIN  # the padlock's checks at the wide view
		for up in [20.0, -20.0]:
			await _padlock(tv, jet, up)
		await _blanking(tv, jet)
		await _woman(jet, JETS[jet])
	# The F-15s' bodies (tools/f16d/pilot.py): the gloves on the centre stick's grip and the throttles' heads, the legs
	# still with the throttles, the gloves following stick and throttles; the man's and the woman's. The Baz last: it
	# is registered for the rest of the run.
	for jet in ["f15i", "f15c"]:
		if jet == "f15c":
			Baz.register(s)
		var id := sim_mission("f15i_ground_cockpit") if jet == "f15i" else 0
		var tv := await _start(id)
		var body: Node3D = tv.cockpit_3d.pilot_body
		check(body != null and body.name == _body(jet), "%s: the man's body (%s)" % [jet, body.name if body else ""])
		_f15_body(tv, jet)
		if jet == "f15i":
			await _past_headrest(tv)
		await _woman(jet, id)
	await _body_off()


## The default, every jet: no body loaded (by the cockpit or ahead by the front end) and no checklist board.
func _body_off() -> void:
	var s := settings()
	s.pilot_body = false
	for jet: String in JETS.keys() + ["f15i", "f15c"]:
		var tv := await _start(JETS.get(jet, sim_mission("f15i_ground_cockpit") if jet == "f15i" else 0))
		var c3d = tv.cockpit_3d
		var model: String = c3d.model_for(tv.player.type)
		check(s.cockpit_pilot_body_file(model) == "", "%s: no body file to load" % jet)
		check(c3d.pilot_body == null and c3d.find_child("*_pilot*", true, false) == null, "%s: no pilot's body" % jet)
		await frames(3)
		check(c3d.find_child("Kneeboard", true, false) == null, "%s: no checklist board in the cockpit" % jet)


func _f15_body(tv: Node, jet: String) -> void:
	_gloves_on_grips(tv.cockpit_3d, jet)
	_legs_still(tv.cockpit_3d, jet)
	_whole(tv, jet)
	_off_seat(tv.cockpit_3d, jet)
	_stick_glove(tv.cockpit_3d, jet)
	_glove_follows(tv.cockpit_3d, jet)
	_stick_clears_cushion(tv.cockpit_3d, jet)
	_eject_loops_in_reach(tv.cockpit_3d, jet)
	if jet.begins_with("f15c"):
		_elbow_out(tv.cockpit_3d, jet)


## The body file's name for `jet`'s 3D cockpit (cockpit3d.gd names the body's node after it).
func _body(jet: String, woman := false) -> String:
	return ("f16" if jet.begins_with("f16") else jet) + ("_pilot_female" if woman else "_pilot")


## The body follows the active pilot's Gender on the Pilot screen (Settings.cockpit_pilot_body_file; the user,
## 2026-12-03: "It should follow the female/male in the pilot record"): a woman's voice, the woman's body, its gloves
## on the grips and its legs still with the throttle; the man's voice again after.
func _woman(jet: String, id: int) -> void:
	var s := settings()
	IafPilotLog.set_voice(s.records_db(), s.pilot(), 1)
	var tv := await _start(id)
	var body: Node3D = tv.cockpit_3d.pilot_body
	check(
		body != null and body.name == _body(jet, true), "%s: the woman's body (%s)" % [jet, body.name if body else ""]
	)
	if jet.begins_with("f15"):
		_f15_body(tv, jet + " (woman)")
	else:
		if jet.begins_with("f16"):
			_right_glove(tv.cockpit_3d, jet + " (woman)")
			_left_glove(tv.cockpit_3d, jet + " (woman)")
		else:
			_gloves_on_grips(tv.cockpit_3d, jet + " (woman)")
		_legs_still(tv.cockpit_3d, jet)
		_whole(tv, jet + " (woman)")
	IafPilotLog.set_voice(s.records_db(), s.pilot(), 0)


## The zoom out past the wide view (the user, 2026-12-03, docs/views.md §4.4): the zoom keys' steps (−) widen the view
## to Settings.cockpit_widest_deg() (100°) across the screen, each step wider, and stop there; + steps back to the
## wide view.
func _zoom_out(tv: Node, jet: String) -> void:
	var c: Control = tv.cockpit
	var w: float = c.get_viewport_rect().size.x / 2.0
	var widest: float = settings().cockpit_widest_deg()
	var last: float = c.focal_length()
	var wider := true
	for i in 10:
		tv._zoom_cockpit(-0.05)
		wider = wider and (c.focal_length() < last - 0.001 or c.zoom == c.zoom_floor())
		last = c.focal_length()
	var fov := rad_to_deg(2.0 * atan(w / last))
	check(widest > c.VIEW_3D_WIDE_DEG and wider, "%s: each zoom-out step widens the view" % jet)
	check(
		is_equal_approx(c.zoom, c.zoom_floor()) and absf(fov - widest) < 0.1,
		"%s: the zoom out stops at the widest view (%.1f°)" % [jet, fov]
	)
	for i in 4:
		tv._zoom_cockpit(0.05)
	fov = rad_to_deg(2.0 * atan(w / c.focal_length()))
	check(absf(fov - c.VIEW_3D_WIDE_DEG) < 0.1, "%s: four steps in, back at the wide view (%.1f°)" % [jet, fov])
	c.zoom = c.ZOOM_MIN
	await frames(2)


## Padlock in the 3D cockpit (docs/views.md §4.3): a point 70° left and `up`° up, 800 m out, ends on the helmet's
## cross (the camera axis; until 2026-11-19 it sat 12° above it, the camera looking VIEW_3D_LOOK_DOWN_DEG below the
## head).
func _padlock(tv: Node, jet: String, up: float) -> void:
	var c: Control = tv.cockpit
	var b: Basis = tv.views.player.global_basis.orthonormalized()
	var dir := Basis(Vector3.UP, deg_to_rad(70.0)) * Basis(Vector3.RIGHT, deg_to_rad(up)) * Vector3.FORWARD
	var t := Node3D.new()
	tv.add_child(t)
	t.global_position = tv.views.player.global_position + b * dir * 800.0
	tv.views.set_padlock(t)
	await fly(tv, 8.0)  # the head closes on it with τ ≈ 0.95 s
	var to: Vector3 = (t.global_position - tv.camera.global_position).normalized()
	var axis: Vector3 = -tv.camera.global_basis.z
	var cross: Vector3 = load("res://shared/cockpit/hud.gd").ray_normal(tv.camera, c.hud_centre_screen())
	check(c.dash(), "%s: padlocked 70° aside, %+.0f° up, the helmet display" % [jet, up])
	for v in [["line of sight", axis], ["display's centre", cross]]:
		var off := rad_to_deg(v[1].angle_to(to))
		check(off < 1.0, "%s %+.0f°: the padlocked target on the helmet's %s (%.1f° off)" % [jet, up, v[0], off])
	tv.views.set_cockpit(tv.views.COCKPIT)
	t.queue_free()


## The helmet display's cockpit blanking (cockpit3d.gd _sight_in_cockpit, docs/real-hud.md "DASH helmet"): an F-16's
## blanks looking down aside at the canopy rail and shows looking out aside; the F-35I's (no combiner glass) never
## blanks.
func _blanking(tv: Node, jet: String) -> void:
	var c: Control = tv.cockpit
	var f16 := jet.begins_with("f16")
	tv.views.snap = Vector2(-1.2, -0.5)
	await frames(10)
	check(c.dash(), "%s: looking down at the rail, the helmet's line of sight" % jet)
	check(c.helmet_blanked == f16, "%s: at the rail the helmet display %s" % [jet, "blanks" if f16 else "shows"])
	tv.views.snap = Vector2(-1.1, -0.15)
	await frames(10)
	check(c.dash() and not c.helmet_blanked, "%s: looking out aside the helmet display shows" % jet)
	tv.views.snap = null
	await frames(5)


## The AoA indexer's three lamps and the AR / NWS lamp whole from the eye (the user, 2026-11-16: "you only see half of
## chevrons": FlightGear's hoods hid them, tools/f16d/cockpit3d.py INDEXER_LIP): no opaque part of the cockpit stands
## between the eye and any point of the four faces, at rest and with the head INDEXER_LEAN aside either way. The
## widest lean that keeps them whole is printed.
const INDEXER_LEAN := 0.04
const INDEXER_LAMPS := ["aoa_slow", "aoa_on_speed", "aoa_fast", "ar_nws"]


func _indexers_whole(c3d: Node3D, jet: String) -> void:
	var lamps := []
	for key in INDEXER_LAMPS:
		var mi := c3d.find_child("lamp_%s_0" % key, true, false) as MeshInstance3D
		check(mi != null, "%s: the %s lamp in the model" % [jet, key])
		if mi != null:
			lamps.append(mi)
	var walls := []  # [mesh, its surface in mm (Godot's ray test drops mm-sized triangles: cockpit3d_controls.gd MM)]
	for mi: MeshInstance3D in c3d.find_children("*", "MeshInstance3D", true, false):
		if mi in lamps or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var faces := _opaque_faces(mi)
		if faces.is_empty():
			continue
		for i in faces.size():
			faces[i] *= 1000.0
		var tm := TriangleMesh.new()
		tm.create_from_faces(faces)
		walls.append([mi, tm])
	check(not walls.is_empty(), "%s: the cockpit's opaque surfaces to test the indexers against" % jet)
	var eye: Vector3 = c3d.camera.global_position
	var side: Vector3 = c3d.camera.global_transform.basis.x
	for d in [-INDEXER_LEAN, 0.0, INDEXER_LEAN]:
		var cut := _indexer_cut(lamps, walls, eye + side * d)
		check(cut.is_empty(), "%s: the indexer lamps whole from the eye %+.2f m aside %s" % [jet, d, cut])
	var reach := Vector2.ZERO
	for way in [-1, 1]:
		for cm in range(1, 16):
			if not _indexer_cut(lamps, walls, eye + side * way * cm * 0.01).is_empty():
				break
			reach[(way + 1) / 2] = cm
	print("%s: the indexer lamps whole with the head up to %d cm left, %d cm right" % [jet, reach.x, reach.y])


## The lamps (of `lamps`) whose face a wall cuts from `eye`: the segment to the centre and to each corner pulled 10 %
## in, ending 0.5 mm short of the face.
func _indexer_cut(lamps: Array, walls: Array, eye: Vector3) -> Array:
	var out := []
	for mi: MeshInstance3D in lamps:
		var vs := mi.mesh.get_faces()
		var mid := Vector3.ZERO
		for v in vs:
			mid += v / vs.size()
		var points := [mid]
		for v in vs:
			points.append(mid.lerp(v, 0.9))
		for p in points:
			var to: Vector3 = mi.global_transform * p
			var end := to + (eye - to).normalized() * 0.0005
			if walls.any(func(w): return _blocks(w, eye, end)):
				out.append(String(mi.name))
				break
	return out


func _blocks(w: Array, a: Vector3, b: Vector3) -> bool:
	var mi: MeshInstance3D = w[0]
	if not (mi.global_transform * mi.get_aabb()).grow(0.001).intersects_segment(a, b):
		return false
	var inv := mi.global_transform.affine_inverse()
	return not (w[1] as TriangleMesh).intersect_segment(inv * a * 1000.0, inv * b * 1000.0).is_empty()


## The triangles of `mi`'s opaque surfaces (the HUD's glass and the cut-out labels let the lamps through).
func _opaque_faces(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as BaseMaterial3D
		if m != null and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			out.append_array(v)
		else:
			for i in idx:
				out.append(v[i])
	return out


## The wheel at a point low on the left (the left console): the point under the pointer stays within 0.5 px of it over
## five steps in, the view narrowing.
func _zoom_at_pointer(tv: Node) -> void:
	var cam: Camera3D = tv.camera
	var size: Vector2 = tv.get_viewport().get_visible_rect().size
	var at := Vector2(size.x * 0.2, size.y * 0.8)
	var f0: float = tv.cockpit.focal_length()
	# A point 50 m out along the pointer: the head's turn alone (looking down, the pilot body's neck also moves the eye a
	# little forward: a cockpit point a few px off, LOOK_DOWN_LEAN).
	var p: Vector3 = cam.project_ray_origin(at) + cam.project_ray_normal(at) * 50.0
	var to_rig: Transform3D = tv.rig.global_transform.affine_inverse()
	var local := to_rig * p  # held in the jet's frame (the jet may move)
	var worst := 0.0
	for i in 5:
		var e := _wheel_event(MOUSE_BUTTON_WHEEL_UP)
		e.position = at
		await _event(e)
		await frames(1)
		worst = maxf(worst, cam.unproject_position(tv.rig.global_transform * local).distance_to(at))
	check(tv.cockpit.focal_length() > f0 * 1.2, "the wheel zooms in at the pointer")
	check(worst < 0.5, "the point under the pointer stays under it (%.1f px off)" % worst)
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.cockpit.zoom = tv.cockpit.ZOOM_MIN
	await create_timer(settings().ZOOM_SETTLE_MS / 1000.0 + 0.05).timeout
	await frames(30)


## The lean keys (held: the head eases to that side and back on the release): Shift + Left to LEAN_MIN.x, the pilot's
## body hidden; Shift let go before the arrow still brings it back; forward goes to its first stop, then on to its far
## end (the F-35I's: 2 cm for both); the eye stays LEAN_MARGIN off every surface.
func _lean(tv: Node, jet: String) -> void:
	var v = tv.views
	var c3d = tv.cockpit_3d
	var at0: Vector3 = tv.own_bc.position
	if tv._lean_keys.is_empty():  # a key table compiled before records 126-131 (iaf-sim own): them added as compiled
		for r in LEAN_RECORDS:
			tv.keys.records.append(
				{"press": [204, r[1], r[2]], "release": [204, r[1], 0], "dik": r[0], "modifiers": 0x22, "joystick": -1}
			)
		tv._lean_rec = []
	_hold(KEY_SHIFT, true, false)
	_hold(KEY_LEFT, true, true)
	tv._press([204, 0, -1])
	await create_timer(0.6).timeout
	check(is_equal_approx(v.lean.x, v.LEAN_MIN.x), "%s: Shift + Left held: the head 6 cm left (%.3f)" % [jet, v.lean.x])
	check(
		tv.own_bc.position.x > at0.x + 0.03, "%s: the cockpit moves right of the eye (%s)" % [jet, tv.own_bc.position]
	)
	check(c3d.pilot_body == null or not c3d.pilot_body.visible, "%s: the pilot's body hidden while leaning" % jet)
	# The test's cost (a lean on its way: one call a frame): printed for the record.
	var eye: Vector3 = c3d.get_parent().global_transform.affine_inverse() * c3d.camera.global_position
	c3d._clear_for = [Vector3.INF, Vector3.INF, 1.0]
	var t0 := Time.get_ticks_usec()
	c3d.lean_clear(eye, eye + Vector3(-0.1, -0.05, -0.2))
	print("%s: lean_clear %.2f ms over %d meshes" % [jet, (Time.get_ticks_usec() - t0) / 1000.0, c3d._room.size()])
	# Looking down (the pilot body's neck bend brings the eye near the panel): the lean forward still moves.
	tv.views.snap = Vector2(0.0, deg_to_rad(-55.0))
	await frames(3)
	var near_eye: Vector3 = c3d.get_parent().global_transform.affine_inverse() * c3d.camera.global_position
	check(
		c3d.lean_clear(near_eye, near_eye + Vector3(0.0, 0.0, -0.05)) > 0.0,
		"%s: looking down, a lean forward still moves" % jet
	)
	tv.views.snap = null
	tv._release_command([204, 0, 0])
	_hold(KEY_LEFT, false, true)
	_hold(KEY_SHIFT, false, false)
	await create_timer(0.6).timeout
	check(v.lean == Vector3.ZERO, "%s: the release: back at the seat's eye (%s)" % [jet, v.lean])
	check(c3d.pilot_body == null or c3d.pilot_body.visible, "%s: the pilot's body back" % jet)
	# Shift let go before the arrow: the arrow's release reads as Right's (the roll), and the head still comes back.
	_hold(KEY_SHIFT, true, false)
	_hold(KEY_RIGHT, true, true)
	tv._press([204, 0, 1])
	await create_timer(0.4).timeout
	var x2: float = v.lean.x
	_hold(KEY_SHIFT, false, false)
	await create_timer(0.6).timeout
	check(x2 > 0.05 and v.lean == Vector3.ZERO, "%s: Shift up first: back at the seat (%.3f, %s)" % [jet, x2, v.lean])
	_hold(KEY_RIGHT, false, false)
	# Forward: the first stop, then on to the far end.
	_hold(KEY_SHIFT, true, false)
	_hold(KEY_UP, true, true)
	tv._press([204, 2, -1])
	await create_timer(0.6).timeout
	var stop: float = v.lean.z
	await create_timer(1.2).timeout
	var far: float = v.lean.z
	tv._release_command([204, 2, 0])
	_hold(KEY_UP, false, true)
	_hold(KEY_SHIFT, false, false)
	var fwd: Vector2 = Vector2(-0.02, -0.02) if jet == "f35i" else v.LEAN_FORWARD
	check(v.lean_forward == fwd, "%s: the forward lean's stop and far end (%s)" % [jet, v.lean_forward])
	check(
		absf(stop - fwd.x) < 0.005 and (far < stop - 0.05 if fwd.y < fwd.x else absf(far - stop) < 0.001),
		"%s: forward to its first stop, then on (%.3f, %.3f)" % [jet, stop, far]
	)
	await create_timer(0.8).timeout
	check(v.lean == Vector3.ZERO, "%s: forward let go: back at the seat's eye (%s)" % [jet, v.lean])


## The pilot body's right glove around the stick's grip (tools/f16d/pilot.py STICK_NUDGE; the user, 2026-11-13): at
## the grip's height the glove's centre within 3 cm of the grip's (f16.glb anim000-009), seen from above.
func _right_glove(c3d: Node3D, jet: String) -> void:
	var body: MeshInstance3D = c3d._pilot
	check(body != null, "%s: the pilot's body shown" % jet)
	if body == null:
		return
	var to_model := c3d.global_transform.affine_inverse()
	var grip := _centre(c3d.find_children("anim00?", "MeshInstance3D", true, false), to_model)
	var glove := _centre([body], to_model, "pilot_glove")  # the glove alone: the sleeve and thigh lie by it
	check(
		Vector2(grip.x - glove.x, grip.z - glove.z).length() < 0.03,
		"%s: the right glove around the stick's grip (grip %s, glove %s)" % [jet, grip, glove]
	)


## The left glove on the throttle's head (tools/f16d/pilot.py NUDGE and GRIP_*; the Mac check, 2026-11-13: the fingers
## lay on the MANUAL PITCH / CHAN panel beside it), in the body's rest pose against the grip's (its shape keys off, the
## THROTTLE node unturned): the palm's centre within 3 cm of the head's top, seen from above, and no finger (the glove
## ahead of the wrist, z < −3.24) more than 2 cm inboard of the grip nor any of the glove 2.5 cm ahead of it.
func _left_glove(c3d: Node3D, jet: String) -> void:
	var body: MeshInstance3D = c3d._pilot
	var thr: MeshInstance3D = c3d.find_child("THROTTLE", true, false)
	check(body != null and thr != null, "%s: the pilot's body and the throttle shown" % jet)
	if body == null or thr == null:
		return
	var to_model := c3d.global_transform.affine_inverse()
	var rest := to_model * (thr.get_parent() as Node3D).global_transform * Transform3D(Basis(), thr.position)
	var grip := _points([thr], rest, func(_g: Vector3) -> bool: return true)
	var head := _mean(grip.filter(func(g: Vector3) -> bool: return g.y > 0.295))
	var inboard: float = grip.map(func(g: Vector3) -> float: return g.x).max()
	var front: float = grip.map(func(g: Vector3) -> float: return g.z).min()
	var glove := _points(
		[body],
		to_model * body.global_transform,
		func(g: Vector3) -> bool: return g.x < -0.28 and g.y > 0.22 and g.z < -3.2 and g.z > -3.4
	)
	var palm := _mean(glove.filter(func(g: Vector3) -> bool: return g.y > 0.3 and g.z < -3.22))
	check(
		Vector2(head.x - palm.x, head.z - palm.z).length() < 0.03,
		"%s: the left palm on the throttle's head (head %s, palm %s)" % [jet, head, palm]
	)
	var fingers := glove.filter(func(g: Vector3) -> bool: return g.z < -3.24)
	var most_in: float = fingers.map(func(g: Vector3) -> float: return g.x).max() if not fingers.is_empty() else INF
	var most_ahead: float = glove.map(func(g: Vector3) -> float: return g.z).min() if not glove.is_empty() else -INF
	check(
		most_in < inboard + 0.02 and most_ahead > front - 0.025,
		(
			"%s: the left fingers on the grip (glove to x %.3f, z %.3f; grip's inboard %.3f, front %.3f)"
			% [jet, most_in, most_ahead, inboard, front]
		)
	)


## The throttle's shape keys (throttle_*) move the left arm and glove only (tools/f16d/pilot.py: the arms' own meshes;
## the user, 2026-11-15: "moving the throttle change the left leg?"): no vertex of the legs moves, in the body's frame
## the F-16s' below the thigh's top (y 0.25), the F-35I's and the F-15I's under it (y 0.87) inboard of the left arm
## (x −0.15).
func _legs_still(c3d: Node3D, jet: String) -> void:
	var body: MeshInstance3D = c3d._pilot
	check(body != null, "%s: the pilot's body with its throttle keys" % jet)
	if body == null:
		return
	var leg := (
		(func(p: Vector3) -> bool: return p.y < 0.25)
		if jet.begins_with("f16")
		else (func(p: Vector3) -> bool: return p.x > -0.15 and p.y < 0.87)
	)
	var m: ArrayMesh = body.mesh
	var moved := 0
	var low := 0
	for s in m.get_surface_count():
		var base: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var shapes := m.surface_get_blend_shape_arrays(s)
		for k in shapes.size():
			if not m.get_blend_shape_name(k).begins_with("throttle"):
				continue
			var at: PackedVector3Array = shapes[k][Mesh.ARRAY_VERTEX]
			for i in base.size():
				var d: Vector3 = at[i] - base[i] if m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else at[i]
				if d.length() > 0.001:
					moved += 1
					low += int(leg.call(base[i]))
	check(
		moved > 1000 and low == 0,
		"%s: the throttle's keys move the arm only (%d moved, %d below it)" % [jet, moved, low]
	)


## The F-15I's right arm follows its centre stick (cockpit3d.gd _pilot_stick): the body's two stick keys each way
## each move the arm (more than 100 vertices by over 1 cm in the model's half size).
func _stick_glove(c3d: Node3D, jet: String) -> void:
	var keys: Array = c3d._pilot_stick_keys
	check(keys.size() == 2, "%s: the body's stick keys (%s)" % [jet, keys])
	var m: ArrayMesh = c3d._pilot.mesh if c3d._pilot != null else null
	if keys.size() != 2 or m == null:
		return
	for k: Array in keys:
		for key: int in [k[1], k[2]]:
			var moved := 0
			for s in m.get_surface_count():
				var base: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				var at: PackedVector3Array = m.surface_get_blend_shape_arrays(s)[key][Mesh.ARRAY_VERTEX]
				for i in base.size():
					var d: Vector3 = (
						at[i] - base[i] if m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else at[i]
					)
					moved += int(d.length() > 0.01)
			check(
				moved > 100,
				"%s: the stick key %s moves the right arm (%d vertices)" % [jet, m.get_blend_shape_name(key), moved]
			)


## The F-15s' ejection loops stand out of the seat where a click finds them: of the points of EJECT_HANDLE, a third or
## more are seen from the eye past the seat, the cushion and the walls (the pilot's body takes no clicks).
func _eject_loops_in_reach(c3d: Node3D, jet: String) -> void:
	var handle: MeshInstance3D = c3d.find_child("EJECT_HANDLE", true, false)
	check(handle != null, "%s: the ejection loops" % jet)
	if handle == null:
		return
	var inv := c3d.global_transform.affine_inverse()
	var k := 100.0 / float(c3d.meta.scale)
	var to := func(mi: MeshInstance3D) -> Transform3D:
		return Transform3D(Basis.from_scale(Vector3.ONE * k)) * inv * mi.global_transform
	var eye: Vector3 = inv * c3d.get_viewport().get_camera_3d().global_position * k
	var points: PackedVector3Array = to.call(handle) * handle.mesh.get_faces()
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	box = box.grow(10.0).expand(eye)
	var solid := PackedVector3Array()
	for mi: MeshInstance3D in c3d.find_children("*", "MeshInstance3D", true, false):
		if mi == handle or handle.is_ancestor_of(mi) or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		if c3d.pilot_body != null and (mi == c3d.pilot_body or c3d.pilot_body.is_ancestor_of(mi)):
			continue
		var xf: Transform3D = to.call(mi)
		if (xf * mi.get_aabb()).intersects(box):
			solid.append_array(xf * mi.mesh.get_faces())
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(solid)
	var seen := 0
	var of := 0
	for i in range(0, points.size(), maxi(1, points.size() / 300)):
		of += 1
		seen += 1 if mesh.intersect_segment(eye, points[i].lerp(eye, 0.005)).is_empty() else 0
	check(seen * 3 >= of, "%s: the ejection loops seen from the eye (%d of %d points)" % [jet, seen, of])


## An F-15's stick, over its whole travel, passes the seat cushion's cut-out (tools/f15i/cockpit3d.py cushion: the
## F-15I's a node of its own, the Baz's a material of the body) with 9 mm of the real jet or more: from outside each of
## the cushion's points, level toward the stick's axis, the first face of the stick met lies at least that far on the
## axis's side of the point.
func _stick_clears_cushion(c3d: Node3D, jet: String) -> void:
	var to_model := c3d.global_transform.affine_inverse()
	var points := PackedVector3Array()
	for mi: MeshInstance3D in c3d.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mi.name == "seat_cushion" or (mat != null and mat.resource_name == "seat_cushion"):
				points.append_array(to_model * mi.global_transform * mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	check(points.size() > 500, "%s: the cushion's points (%d)" % [jet, points.size()])
	var anim: Array = c3d._anims.filter(func(a: Array) -> bool: return a[0].name == "side_stick")[0]
	var stick: MeshInstance3D = anim[0]
	var baked: MeshInstance3D = stick.get_node_or_null("side_stick_baked")  # the Baz's
	var k := float(c3d.meta.scale)
	var parent: Transform3D = to_model * stick.get_parent().global_transform
	var least := INF
	var at := Vector2.ZERO
	for pose: Vector2 in [[-1, -1], [-1, 0], [-1, 1], [0, -1], [0, 1], [1, -1], [1, 0], [1, 1]].map(
		func(p: Array) -> Vector2: return Vector2(p[0], p[1])
	):
		var turn := Basis.IDENTITY  # the records, outermost first: pitch, roll
		for i in 2:
			var r: Dictionary = anim[2][i]
			turn *= Basis(c3d._v3(r.axis), deg_to_rad(float(r.factor) * pose[i]))
		var xf: Transform3D = parent * anim[1] * Transform3D(turn, Vector3.ZERO)
		var faces := xf * stick.mesh.get_faces()
		if baked != null:
			faces.append_array(xf * baked.transform * baked.mesh.get_faces())
		var solid := TriangleMesh.new()
		solid.create_from_faces(Transform3D(Basis.from_scale(Vector3.ONE * 100.0 / k)) * faces)  # cm: thin faces kept
		for p in points:
			var axis := xf.origin + xf.basis.y * ((p.y - xf.origin.y) / xf.basis.y.y)
			var out := (p - axis).normalized()
			var hit := solid.intersect_segment((p + out * 0.1 * k) * 100.0 / k, axis * 100.0 / k)
			if not hit.is_empty():
				var gap: float = (p * 100.0 / k - hit.position).dot(out)
				if gap < least:
					least = gap
					at = pose
	check(
		least >= 0.9 and least < INF, "%s: the stick clears the cushion (%.1f cm, pitch / roll %s)" % [jet, least, at]
	)


## The F-35I's gloves on its grips (tools/f16d/pilot.py reach; the user, 2026-12-03: "in the adir there is no pilot,
## why?"): seen from above, the centre of the body's vertices within 4 cm of each grip's centre (its node at rest)
## within 1.5 cm of it (3 cm in the real jet: the model is at half size about the eye).
func _gloves_on_grips(c3d: Node3D, jet: String) -> void:
	var body: MeshInstance3D = c3d._pilot
	check(body != null, "%s: the pilot's body shown" % jet)
	if body == null:
		return
	var to_model := c3d.global_transform.affine_inverse()
	for name in ["side_stick", "throttle"]:
		var box := _rest_box(c3d, name, to_model)
		# An F-15 has two throttle levers (`throttle` the right one) and one hand over both heads.
		if name == "throttle" and c3d.find_child("throttle_l", true, false) != null:
			box = box.merge(_rest_box(c3d, "throttle_l", to_model))
		var grip := box.get_center()
		if jet.begins_with("f15"):  # the grips at the top: the centre stick's, the two throttles' heads
			grip.y = box.end.y - (0.03 if name == "side_stick" else 0.015)
		var near := _points(
			[body], to_model * body.global_transform, func(g: Vector3) -> bool: return g.distance_to(grip) < 0.04
		)
		var m := _mean(near)
		check(
			near.size() > 100 and Vector2(m.x - grip.x, m.z - grip.z).length() < 0.015,
			"%s: the glove on the %s's grip (grip %s, glove %s, %d vertices)" % [jet, name, grip, m, near.size()]
		)


## The box of the part `name` at rest, in the model's frame, with its baked faces' own node (the F-15C's
## `<name>_baked`, a child at the part's origin).
func _rest_box(c3d: Node3D, name: String, to_model: Transform3D) -> AABB:
	var mi: MeshInstance3D = c3d.find_child(name, true, false)
	var rest: Transform3D = mi.transform
	for a in c3d._anims:
		if a[0] == mi:
			rest = a[1]
	var box := mi.get_aabb()
	var baked: MeshInstance3D = mi.get_node_or_null(name + "_baked")
	if baked != null:
		box = box.merge(baked.transform * baked.get_aabb())
	return (to_model * mi.get_parent().global_transform * rest) * box


## The pilot's body is whole looking back (tools/f16d/pilot.py): straight down from round the eye, forward of the seat's
## back, the cloth of the chest, the neck's cap or the back lies within 35 cm; the shoulders are not cut by the near
## plane, 5 cm of the real jet or less.
func _whole(tv: Node, jet: String) -> void:
	var c3d: Node3D = tv.cockpit_3d
	var k := float(c3d.meta.get("scale", 1.0))
	var mi: MeshInstance3D = c3d._pilot
	var to_eye := c3d.global_transform.affine_inverse() * mi.global_transform
	to_eye.origin -= c3d._v3(c3d.meta.eye)
	# In centimetres: the ray test drops faces with an area under 1e-5.
	var cm := TriangleMesh.new()
	cm.create_from_faces(to_eye.scaled(Vector3.ONE * 100.0 / k) * mi.mesh.get_faces())
	var deepest := 0.0
	for z in range(-4, 3 if jet.begins_with("f15") else 13):
		for x in range(-5, 6):
			var hit: Dictionary = cm.intersect_ray(Vector3(x + 0.13, 0.0, z + 0.07), Vector3.DOWN)
			deepest = maxf(deepest, INF if hit.is_empty() else -hit.position.y)
	check(deepest < 35.0, "%s: the neck closed and the back whole (%.0f cm down)" % [jet, deepest])
	if c3d.meta.has("scale"):
		check(
			tv.camera.near <= 0.05 * k + 1e-6,
			"%s: the near plane short of the shoulders (%.3f)" % [jet, tv.camera.near]
		)


## The F-15s' shoulders and back stand ahead of the seat's back, 5 cm behind the eye (tools/f16d/pilot.py `seated`):
## no point of the body under the headrest and between the seat's sides is further aft.
func _off_seat(c3d: Node3D, jet: String) -> void:
	var to_model: Transform3D = c3d.pilot_body.get_parent().global_transform.affine_inverse()
	var eye: Vector3 = c3d._v3(c3d.meta.eye)
	var k := float(c3d.meta.scale)
	var aft := -INF
	for mi: MeshInstance3D in c3d.pilot_body.find_children("*", "MeshInstance3D", true, false):
		for g: Vector3 in _points([mi], to_model * mi.global_transform, func(_g: Vector3) -> bool: return true):
			var p := (g - eye) / k
			if absf(p.x) < 0.2 and p.y > -0.35:
				aft = maxf(aft, p.z)
	check(aft > 0.0 and aft < 0.045, "%s: the shoulders ahead of the seat's back (%.3f m aft of the eye)" % [jet, aft])


## The Baz's left arm (what the throttle's idle key moves by over 1 cm of the real jet; the full key rolls the shoulder
## and its strap too) beside the trunk, not over the lap: all of it 10 cm or more left of the middle.
func _elbow_out(c3d: Node3D, jet: String) -> void:
	var m: ArrayMesh = c3d._pilot.mesh
	var k := float(c3d.meta.scale)
	var idle: int = c3d._pilot_keys[0]
	var inner := -INF
	for s in m.get_surface_count():
		var base: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var to: PackedVector3Array = m.surface_get_blend_shape_arrays(s)[idle][Mesh.ARRAY_VERTEX]
		for i in base.size():
			var d: Vector3 = to[i] - base[i] if m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else to[i]
			if d.length() > 0.01 * k:
				inner = maxf(inner, base[i].x / k)
	check(
		m.get_blend_shape_name(idle) == "throttle_idle" and inner > -INF and inner < -0.1,
		"%s: the left elbow out beside the trunk (%.3f m from the middle)" % [jet, inner]
	)


## An F-15's left glove goes with its levers from OFF to full (cockpit3d.gd _pilot_throttle): the vertices around the
## grips move by the shape keys as far as the right lever slides (the model's -z forward), within 2 mm; the F-15I
## woman's within 6 mm, as her hand turns at full throttle and goes 5 mm past the lever.
func _glove_follows(c3d: Node3D, jet: String) -> void:
	var body: MeshInstance3D = c3d._pilot
	var m: ArrayMesh = body.mesh
	var xf := c3d.global_transform.affine_inverse() * body.global_transform
	var grip := _rest_box(c3d, "throttle", c3d.global_transform.affine_inverse()).merge(
		_rest_box(c3d, "throttle_l", c3d.global_transform.affine_inverse())
	)
	var at := Vector3(grip.get_center().x, grip.end.y - 0.015, grip.get_center().z)
	for v: float in [-0.3, 0.0, 1.0]:  # OFF, idle, full
		c3d.switches["f15i/throttle/r"] = v
		c3d._pilot_throttle()
		var sum := 0.0
		var n := 0
		for s in m.get_surface_count():
			var base: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var shapes := m.surface_get_blend_shape_arrays(s)
			for key: int in c3d._pilot_keys:
				var to: PackedVector3Array = shapes[key][Mesh.ARRAY_VERTEX]
				var w := body.get_blend_shape_value(key)
				for i in base.size():
					if (xf * base[i]).distance_to(at) < 0.035:
						var normalized := m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
						var d: Vector3 = to[i] - base[i] if normalized else to[i]
						sum += (xf.basis * d).z * w
						n += 1
		var hand := sum / maxi(n / 2, 1)
		var lever: float = -c3d._angle(c3d.meta.animations.throttle[0])
		check(
			n > 200 and absf(hand - lever) < (0.006 if jet == "f15i (woman)" else 0.002),
			"%s: the glove with the lever at %.1f (%.4f, %.4f m)" % [jet, v, hand, lever]
		)


## The centre of `meshes`' vertices right of x 0.2, y 0.29-0.35, z -3.6 to -3.3 (the stick's grip and the hand on it);
## Vector3.INF when none is there, so the distance check fails.
func _centre(meshes: Array, to_model: Transform3D, material := "") -> Vector3:
	var all := []
	for mi: MeshInstance3D in meshes:
		all.append_array(
			_points(
				[mi],
				to_model * mi.global_transform,
				func(g: Vector3) -> bool: return g.x > 0.2 and g.y > 0.29 and g.y < 0.35 and g.z > -3.6 and g.z < -3.3,
				material
			)
		)
	return _mean(all)


## `meshes`' vertices through `xf` that pass `keep`, of the surfaces with the material `material` ("" all).
func _points(meshes: Array, xf: Transform3D, keep: Callable, material := "") -> Array:
	var out := []
	for mi: MeshInstance3D in meshes:
		for si in mi.mesh.get_surface_count():
			if material != "" and mi.mesh.surface_get_material(si).resource_name != material:
				continue
			for v: Vector3 in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				var g := xf * v
				if keep.call(g):
					out.append(g)
	return out


## The mean of `points`; Vector3.INF when there are none, so a distance check fails.
func _mean(points: Array) -> Vector3:
	var sum := Vector3()
	for p: Vector3 in points:
		sum += p
	return sum / points.size() if not points.is_empty() else Vector3.INF


## Wheel and trackpad zoom in the sim (Settings.cockpit_mouse_look: on to the narrow view).
func _wheel(c: Control) -> void:
	var s := settings()
	var w: float = c.get_viewport_rect().size.x / 2.0
	var narrow := w / tan(deg_to_rad(c.VIEW_3D_NARROW_DEG) / 2.0)
	var last: float = c.focal_length()
	var steady := true
	for i in 20:
		await _event(_wheel_event(MOUSE_BUTTON_WHEEL_UP))
		var f: float = c.focal_length()
		steady = steady and f >= last - 0.001
		last = f
	check(steady, "wheel up: every step narrows the view or holds it")
	check(c.zoom == c.zoom_limit() and absf(last - narrow) < 0.5, "wheel up: stops at the narrow view (%.0f)" % last)
	# At the clamp the wheel up still takes steps; one down right after is the scroll's tail: dropped.
	await _event(_wheel_event(MOUSE_BUTTON_WHEEL_UP))
	var z: float = c.zoom
	await _event(_wheel_event(MOUSE_BUTTON_WHEEL_DOWN))
	check(c.zoom == z, "a step back within the scroll: dropped")
	# Turned back without a pause (notches 100 ms apart): the zoom-out starts once the last step in is ZOOM_SETTLE_MS old.
	for i in 4:
		await create_timer(0.1).timeout
		await _event(_wheel_event(MOUSE_BUTTON_WHEEL_DOWN))
	check(c.zoom < z, "turned back mid-scroll, the wheel zooms out (%.2f)" % c.zoom)
	await create_timer(s.ZOOM_SETTLE_MS / 1000.0 + 0.05).timeout
	z = c.zoom
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, -1.0)
	await _event(pan)
	check(c.zoom > z, "the trackpad's pan zooms as the wheel up")
	await create_timer(s.ZOOM_SETTLE_MS / 1000.0 + 0.05).timeout
	for i in 40:
		await _event(_wheel_event(MOUSE_BUTTON_WHEEL_DOWN))
	var fov := rad_to_deg(2.0 * atan(w / c.focal_length()))
	check(
		is_equal_approx(c.zoom, c.zoom_floor()) and absf(fov - s.cockpit_widest_deg()) < 0.1,
		"wheel down: stops at the widest view (%.1f°)" % fov
	)


## Key `k` held or let go, as the keyboard does (Input's pressed state for KeyTable.held).
func _hold(k: Key, down: bool, shift: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _wheel_event(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = true
	e.position = Vector2(2, 2)
	return e


func _event(e: InputEvent) -> void:
	Input.parse_input_event(e)
	await frames(1)


## Mission `id` flown to its first frames; 0: the F-15I's ground check in the Baz (_f15c_jet.gd).
func _start(id: int) -> Node:
	var fly: GDScript = load("res://flight/fly.gd")
	if id == 0:
		var s := settings()
		var name := "f15i_ground_check"
		var m: Dictionary = s.load_json(s.converted(s.missions_folder()).path_join(name + ".json"))
		Baz.rebadge(m)
		fly.set_jet(m)
		s.arm_loadouts = {}
		s.mission_files_override = [{"name": name, "data": m}]
		s.mission_id = int(m.sim.menu_id)
		change_scene_to_file("res://shared/terrain/terrain_view.tscn")
	else:
		fly.start(id)
	await frames(2)
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	# No lesson flown here: the start-up lesson would score the flight it never saw as a fail when the scene leaves
	# (sim_flight.gd _exit_tree) and log the sortie.
	tv.addon.result = {"pass": true}
	await frames(3)
	return tv


## The F-15I looking back (f15i.json "look_back"): its headrest stands close behind the eye, so the head goes aside, to
## the side looked to, up and forward, and the near plane does not cut into the seat.
func _past_headrest(tv: Node) -> void:
	var k: float = tv.cockpit_3d.meta.scale
	var ahead: Vector3 = tv.own_bc.position
	for side in [-1.0, 1.0]:
		tv.views.snap = Vector2(side * deg_to_rad(155.0), 0.0)
		await frames(3)
		var eye: Vector3 = -(tv.own_bc.position - ahead) / (k * tv.aircraft.scale.x)  # m, at the cockpit's scale
		check(eye.is_equal_approx(Vector3(0.15 * side, 0.1, -0.1)), "f15i: looking back, past the headrest (%s)" % eye)
	tv.views.snap = null
	check(tv.camera.near <= 0.05 * k + 1e-6, "f15i: the near plane short of the headrest (%.3f)" % tv.camera.near)
	var baz: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://shared/extra/models/cockpit3d/f15c.json")
	)
	check(baz.get("look_back") == tv.cockpit_3d.meta.look_back, "f15c: the same lean (%s)" % [baz.get("look_back")])
