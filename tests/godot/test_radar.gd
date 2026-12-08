# The player's radar (docs/radar.md) in mission 221 (F-16, alpha_1): R turns it on in LRS, an AI jet
# ahead shows at its range and bearing, a lock goes to STT (auto-range), the IR seeker follows the
# radar target (beyond R/2 only with the AI jet's afterburner; the SRM shoot cue and circle), the HUD gets the
# target box, Backspace drops the lock. Plus the pure rules: the
# detection range, the 60° cone, the Real F-16 range. The weapons run on a scripted sim time.
extends "res://../tests/godot/base.gd"


func run() -> void:
	var Radar = load("res://shared/weapons/radar.gd")
	# --- pure: range, cone ------------------------------------------------------------------------
	var r = Radar.new()
	r.setup(100)
	check(
		r.mode == r.OFF and r.modes[r.LRS].nm == 45.0 and r.modes[r.LRS].idx == 4, "F-16: off, LRS 45 NM, range 40 NM"
	)
	var tgt := {
		"key": "t", "pos": Vector3(0, 30000, 5000), "vel": Vector3(0, 200, 0), "ent": {"klass": 1, "heading": 0.0}
	}
	var far := {"key": "u", "pos": Vector3(0, 50 * 1854.0, 5000), "vel": Vector3.ZERO, "ent": {"klass": 1}}
	r.units = func(): return [tgt, far]
	r.own = func():
		return {
			"pos": Vector3(0, 0, 5000),
			"vel": Vector3(0, 200, 0),
			"fwd": Vector3(0, 1, 0),
			"up": Vector3(0, 0, 1),
			"yaw": 0.0
		}
	r.toggle_aa_ag(0.0)
	check(
		r.mode == r.LRS and r.contacts.size() == 1 and r.contacts[0].key == "t",
		"R: LRS, the unit 30 km ahead is a contact, the one at 50 NM not"
	)
	check(absf(r.contacts[0].aspect) < 0.01, "flying away: aspect 0 (tail)")
	tgt.pos = Vector3(0, 45 * 1854.0 + 500.0, 5000)
	r.step_range(2, 1.0)
	check(
		r.contacts.size() == 1 and r.contacts[0].key == "t",
		"the selected unit beyond 45 NM is kept (re-tested without the range)"
	)
	tgt.pos = Vector3(30000 * sin(deg_to_rad(65)), 30000 * cos(deg_to_rad(65)), 5000)
	r.scan(2.0)
	check(r.contacts.is_empty(), "65° off the nose: outside the 60° cone")
	check(
		absf(load("res://shared/weapons/real_weapons.gd").radar_nm(100) * 1854.0 - 80000.0) < 1.0,
		"Real F-16 (APG-68): 80 km"
	)

	# --- mission 221 ------------------------------------------------------------------------------
	var tv = await start_mission(221)
	await frames(5)
	tv.frozen = true
	tv.fm_stopped = true
	tv.rig.position.y += 3000.0
	var w = tv.weapons
	var o: Dictionary = w.own()
	var pilot = tv.ai.pilots[0]
	var ent: Dictionary = pilot.ent
	for e in tv.runtime.entities.values():
		if e != ent and not e.player:
			e.visible = false
	tv.runtime.unit_serial += 1  # units shown / hidden: the store (IafEntities) reads them again
	# 20 km ahead, 20° right of the nose, level.
	var az := deg_to_rad(20.0)
	var dir: Vector3 = (o.fwd * Vector3(1, 1, 0)).normalized().rotated(Vector3(0, 0, 1), -az)
	var tp: Vector3 = o.pos + dir * 20000.0
	ent.world = tp
	ent.alt = tp.z
	placed(ent)
	var t := 1.0
	w.update(t)
	check(w.radar.mode == 0, "the radar starts OFF")
	w.radar_event(0x2b)  # R
	check(w.radar.mode == w.radar.LRS, "R: LRS")
	var c: Array = w.radar.contacts.filter(func(x): return x.key == ent.key)
	check(c.size() == 1, "%s is a contact" % ent.name)
	if c.is_empty():
		return
	check(absf(c[0].dist - 20000.0) < 1.0, "range 20 km (%.0f m)" % c[0].dist)
	check(absf(c[0].az - az) < 0.01, "bearing 20° right (%.1f°)" % rad_to_deg(c[0].az))
	# MFD B-scope: R 40 NM = 112 px from y 115.
	w.radar_event(0x2a, ent.key)  # a click on the blip
	t += 0.05
	w.update(t)
	check(w.radar.mode == w.radar.STT and w.radar.locked().get("key", "") == ent.key, "lock: STT on %s" % ent.name)
	check(w.radar.range_index() == 3, "STT auto-range: 20 km -> 20 NM scale (index %d)" % w.radar.range_index())
	for m in tv.cockpit.mfds:
		m.page = 2  # the radar page draws STT (target carets, scale, text)
	await frames(2)
	# The IR seeker follows the radar target.
	var aim := -1
	for i in 9:
		if w.stores.type_of(i) in [570, 580]:
			aim = i
	w.stores.cur = aim
	w.select_aa()
	for i in 4:
		t += 0.05
		w.update(t)
	check(
		w.hud_mode == 1 and w.seeker.target_key == ent.key and w.seeker.slaved(),
		"the IR seeker is slaved to the radar target"
	)
	# HUD: the target box.
	var lk: Dictionary = tv.cockpit.radar.get("lock", {})
	check(lk.get("key", "") == ent.key, "the cockpit gets the lock")
	var box: Dictionary = tv.cockpit.hud.target_box(tv.cockpit.ui_scale())
	check(
		not box.is_empty() and box.p.x > tv.cockpit.hud.size.x / 2 and box.edge,
		"HUD target box held at the right edge (20° off the nose)"
	)
	check(not box.get("hostile", true), "a friendly (alpha_2): the box gets the X")
	# The IR seeker beyond R/2 (FUN_00461d10): only with the AI jet's afterburner lit (its FM stage); then 5 km ahead
	# the SRM shoot cue (FUN_00461290 → state+0x1010): the seeker's lock, rounds, inside the DLZ; the circle shrinks.
	var far_d: float = w.seeker.lock_range * 0.75
	# [distance, the AI jet's afterburner stage]; GDScript lambdas copy `t`, so a plain loop.
	var seen := []
	for step in [[far_d, 0], [far_d, 1], [5000.0, 0]]:
		pilot._state["afterburner"] = step[1]
		o = w.own()
		ent.world = o.pos + (o.fwd * Vector3(1, 1, 0)).normalized() * float(step[0])
		ent.alt = ent.world.z
		placed(ent)
		for i in 4:
			t += 0.05
			w.update(t)
		seen.append([w.seeker.lock, bool(tv.cockpit.weapons.get("shoot", false)), float(tv.cockpit.weapons.circle)])
	check(not seen[0][0], "beyond R/2 (%.0f m), no afterburner: no IR lock" % far_d)
	check(seen[1][0], "beyond R/2 with the AI jet's afterburner lit: IR lock")
	check(seen[2][0] and seen[2][1], "5 km ahead: IR lock and the SRM shoot cue")
	check(seen[2][2] < 5.0, "mode 1 circle inside the DLZ (%.2f)" % seen[2][2])
	ent.world = tp
	ent.alt = tp.z
	placed(ent)
	t += 0.05
	w.update(t)
	# The lock follows the unit every frame (FUN_0044e370: the target's live position for the HUD box, LCOS, range).
	var moved := func(d: Vector3) -> Vector3:
		ent.world += d
		ent.alt = ent.world.z
		placed(ent)
		t += 0.05
		w.update(t)
		return ent.world
	var p1: Vector3 = moved.call(Vector3(300, 0, 0))
	lk = tv.cockpit.radar.get("lock", {})
	check(
		(
			lk.get("pos", Vector3.ZERO).distance_to(p1) < 0.01
			and absf(float(lk.dist) - (p1 - w.own().pos).length()) < 0.01
		),
		"STT: the lock is at the unit's position this frame"
	)
	# Backspace: the lock drops, back to LRS.
	w.radar_event(0x31)
	t += 0.05
	w.update(t)
	check(w.radar.mode == w.radar.LRS and w.radar.locked().is_empty(), "Backspace: unlocked, LRS")
	# S+0x3a4 (FUN_00456520): without a lock in HUD mode 1 the cockpit's target flag is the seeker's target ("AUD").
	check(
		w.hud_mode == 1 and bool(tv.cockpit.weapons.get("target", null)) == (w.seeker.target_key != ""),
		"no lock, SRM: the target flag follows the seeker (%s)" % w.seeker.target_key
	)
	# TWS: the selection is the lock; between scans the blip stays, the lock (HUD box) follows the unit.
	w.radar_event(0x24)  # Q: LRS -> TWS (a scan)
	check(w.radar.mode == w.radar.TWS and w.radar.locked().get("key", "") == ent.key, "Q: TWS, %s selected" % ent.name)
	var blip: Vector3 = w.radar._find(ent.key).pos
	var p2: Vector3 = moved.call(Vector3(0, 400, 0))
	lk = tv.cockpit.radar.get("lock", {})
	check(
		(
			lk.get("pos", Vector3.ZERO).distance_to(p2) < 0.01
			and absf(float(lk.dist) - (p2 - w.own().pos).length()) < 0.01
		),
		"TWS: the lock is at the unit's position between scans"
	)
	check(w.radar._find(ent.key).pos == blip, "TWS: the contact record (MFD blip) waits for the next scan")
	w.radar_event(0x32, ent.key)  # a TWS press on the blip (FUN_004add20)
	check(
		w.radar.mode == w.radar.TWS and w.radar.locked().get("key", "") == ent.key,
		"event 0x32: selected, TWS kept (no STT)"
	)
	await frames(2)  # the radar page draws TWS (the selected contact's scale and text)
	w.radar_event(0x24)  # Q: TWS -> ACM
	w.radar_event(0x24)  # Q: ACM -> LRS
	t += 0.05
	w.update(t)
	w.radar_event(0x2c)
	check(w.radar.mode == w.radar.STBY and w.radar.contacts.is_empty(), "S: standby, no contacts")
	await frames(2)

	# --- MAP page (FUN_00535ea0 / FUN_0053b0a0) -----------------------------------------------------
	var Mfd = load("res://shared/cockpit/mfd.gd")
	var own2: Vector2 = tv.cockpit.state.world
	var q: Vector2 = Mfd.isr_px(own2)
	check(
		absf(q.x - (own2.x + 166828.0) / 1280.0) < 1e-3 and absf(q.y - (1043796.0 - own2.y) / 1280.0) < 1e-3,
		"isr.bmp: 1280 m per pixel (col %.1f row %.1f)" % [q.x, q.y]
	)
	var polys: Array = Mfd.map_picture(own2, 0.0, 10.0, Vector2(65, 109))
	var area := 0.0
	for pc in polys:
		for tri in Geometry2D.triangulate_polygon(pc.points).size() / 3:
			var ids := Geometry2D.triangulate_polygon(pc.points)
			var a2: Vector2 = pc.points[ids[3 * tri]]
			var b2: Vector2 = pc.points[ids[3 * tri + 1]]
			var c2: Vector2 = pc.points[ids[3 * tri + 2]]
			area += absf((b2 - a2).cross(c2 - a2)) / 2.0
	check(absf(area - 101.0 * 94.0) < 1.0, "MAP over the theatre: the 101×94 window is all picture (%.0f px²)" % area)
	# The UV under a window point: R NM = 94 px, heading-up.
	var uv_at := func(pcs: Array, p: Vector2) -> Vector2:
		for pc in pcs:
			if Geometry2D.is_point_in_polygon(p, pc.points):
				# Affine map: solve from the first three vertices.
				var poly_pts: PackedVector2Array = pc.points
				var poly_uvs: PackedVector2Array = pc.uvs
				var m := Transform2D(poly_pts[1] - poly_pts[0], poly_pts[2] - poly_pts[0], poly_pts[0]).affine_inverse()
				var l: Vector2 = m * p
				return poly_uvs[0] + (poly_uvs[1] - poly_uvs[0]) * l.x + (poly_uvs[2] - poly_uvs[0]) * l.y
		return Vector2(-1, -1)
	var top: Vector2 = uv_at.call(polys, Vector2(65, 15)) * Mfd.ISR_SIZE
	check(
		top.distance_to(q + Vector2(0, -94.0 * 10.0 * 1853.0 / (94.0 * 1280.0))) < 0.05,
		"heading 0: the window top is 10 NM north"
	)
	var east: Array = Mfd.map_picture(own2, PI / 2.0, 10.0, Vector2(65, 109))
	var e2: Vector2 = uv_at.call(east, Vector2(65, 62)) * Mfd.ISR_SIZE
	check(e2.distance_to(q + Vector2(47.0 * 10.0 * 1853.0 / (94.0 * 1280.0), 0)) < 0.05, "heading 090: up is east")
	var img := Image.load_from_file(settings().assets_dir().path_join("converted/cockpits/f16/isr.png"))
	var px := img.get_pixelv((q / Mfd.ISR_SIZE * Vector2(img.get_size())).floor())
	check(px.g > 0.05, "the picture under the jet is land (isr green %.2f)" % px.g)
	# The page: R → GMT (A-G), Q → MAP; a click off the contacts designates, OSB 3 toggles EXP.
	w.radar_event(0x2b)
	w.radar_event(0x2b)
	w.radar_event(0x24)
	t += 0.05
	w.update(t)
	check(w.radar.mode == w.radar.MAP, "R, R, Q: MAP")
	var m = tv.cockpit.radar_mfd()
	m._click_map(Vector2(66, 60))
	check(
		w.radar.designated and absf(Vector2(w.radar.desig.x, w.radar.desig.y).distance_to(m._map_point)) < 1.0,
		"a MAP click designates the point under it"
	)
	var exp_d: float = Vector2(w.radar.desig.x, w.radar.desig.y).distance_to(own2)
	check(absf(exp_d - 49.0 * 40.0 * 19.7128) < 60.0, "49 px above the jet at 40 NM: %.0f m" % exp_d)
	m.press(3)
	t += 0.05
	w.update(t)
	check(w.radar.exp and tv.cockpit.radar.get("exp", false), "OSB 3: EXP")
	# The TD box without a lock (FUN_0052f690 → FUN_00537330 at FUN_0044e370's ctl+0xdc = radar+0x58: the designated
	# point): drawn at the designated point, no friendly X.
	var tdb: Dictionary = tv.cockpit.hud.target_box(tv.cockpit.ui_scale())
	check(
		w.radar.locked().is_empty() and not tdb.is_empty() and tdb.hostile,
		"MAP designation: the HUD TD box (%s)" % str(tdb)
	)
	await frames(2)
	check(m._map_centre == m._map_point, "EXP centres on the designated point")
