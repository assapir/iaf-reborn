# The gun's rounds against the Real HUD's EEGS (docs/real-hud.md "A-A gun"), on the weapons range in the Sufa and the
# Barak (base.gd sim_f16s), the jet level at 230 m/s 3,000 m up:
#   - the shot line (player_weapons.gd shot_line) through the HUD's gun cross, within 1 mr;
#   - one round fired; each time it is 300 / 600 / 900 m ahead of the jet (the stream as EEGS draws it), its place on
#     the HUD against the funnel's centre at that range (the T-symbol's "+" with a lock there): level within the
#     M61A1's 4 mr dispersion (docs/real-weapons.md §1.4), pulling about 4 g (the stick held back 0.4 for 3 s first and
#     through the shot) within 8 mr (measured 2026-12-03: 5.6 mr at 900 m; the margin covers the frame rate). Left:
#     the muzzle's place on the left wing root (0.15° at 300 m), the funnel's small-angle sums (2.5 mr at 900 m,
#     5 g) and the jet's own changes of g and speed while the round flies (the funnel reads the present state only).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_gun_aim.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## The ranges (m) the round is compared at.
const RANGES := [300.0, 600.0, 900.0]
## 1 mr in degrees.
const MR := 0.0573

var tv: Node
var w
var hud


func run() -> void:
	await require_data()
	for unit in sim_f16s():
		await _jet(unit, sim_f16s()[unit])


func _jet(unit: String, base: String) -> void:
	var s := settings()
	var id := sim_mission(base + "_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-gun", false).get_current_dir()
	tv.addon.result = {"pass": true}
	w = tv.weapons
	hud = tv.cockpit.hud
	w.master_arm = true
	w.safety_off = true
	for i in 8:
		if w.stores.cur == 9:
			break
		key(tv, KEY_BRACKETRIGHT)
		await frames(2)
	check(w.stores.cur == 9, "%s: the gun selected" % unit)
	await _case(unit, 0.0)
	await _case(unit, 0.4)
	tv.queue_free()
	await frames(5)


## The jet level 3,000 m up at 230 m/s, the stick held back `pull` (0: level); one round, followed.
func _case(unit: String, pull: float) -> void:
	var what := "level" if pull == 0.0 else "pull"
	var st0: Dictionary = tv.flight.state()
	var pos: Vector3 = st0.position
	pos.y = 3000.0
	tv.rig.position = pos
	var hdg := float(st0.heading)
	var h := deg_to_rad(hdg)
	var v: Vector3 = w.Terrain.dir_to_scene(Vector3(sin(h), cos(h), 0)) * 230.0
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.9
	await fly(tv, 1.0)
	tv.autopilot._engage(0)  # the air start's AP LVL
	if pull > 0.0:
		tv.scripted_stick = Vector2(0.0, pull)
		await fly(tv, 3.0)
	var inp := _input()
	var k: float = inp.px_per_deg
	var o: Dictionary = w.own()
	var line = hud._hud_point(o.pos + w.shot_line(o) * 2000.0, false)
	var off: float = (line - inp.gun_cross).length() / k if line != null else INF
	print("GUNAIM %s %s: the shot line %.3f deg off the gun cross" % [unit, what, off])
	if pull == 0.0:
		check(off < MR, "%s: the shot line on the gun cross (%.3f deg)" % [unit, off])
	w._gun_shot()
	var rec: Dictionary = {}
	for r in w.gun.pool:
		if r.get("flying", false):
			rec = r
	check(not rec.is_empty(), "%s %s: a round in the air" % [unit, what])
	var todo := RANGES.duplicate()
	for f in 200:
		await frames(1)
		o = w.own()
		var p: Vector3 = w.gun.position(rec, w.now)
		var r: float = (p - o.pos).length()
		if todo.is_empty() or r < todo[0]:
			continue
		todo.pop_front()
		inp = _input()
		var gc: Vector2 = inp.gun_cross
		var cross = _plus(_with_lock(inp, r), gc, k)
		var at = hud._hud_point(p, false)
		check(cross != null and at != null, "%s %s %.0f m: the funnel and the round on the HUD" % [unit, what, r])
		if cross == null or at == null:
			continue
		var miss: float = (at - cross).length() / k
		var st: Dictionary = tv.flight.state()
		print(
			(
				"GUNAIM %s %s %4.0f m: g %.2f, the round %+.2f deg over the funnel's centre (%+.2f right)"
				% [unit, what, r, float(st.g), (cross.y - at.y) / k, (at.x - cross.x) / k]
			)
		)
		check(
			miss < (4.0 if pull == 0.0 else 8.0) * MR,
			"%s %s %.0f m: the round on the funnel (%.3f deg off)" % [unit, what, r, miss]
		)
	tv.scripted_stick = null
	check(todo.is_empty(), "%s %s: the round followed to %.0f m" % [unit, what, RANGES.back()])


## This frame's Real HUD input.
func _input() -> Dictionary:
	hud._real_frame = -1
	hud.real_hud_prims()
	return hud._real_in.duplicate(true)


## The Real HUD frame from `inp` with a lock `r` m ahead.
func _with_lock(inp: Dictionary, r: float) -> Dictionary:
	inp.target = {"range_m": r, "closure": 0.0, "at": inp.gun_cross + Vector2(0, 30), "aspect": null, "ident": null}
	return hud.real_frame(hud._field(), inp)


## The T-symbol's "+" in `fr`: a horizontal and a vertical line 4 mr long crossing at their middles, off the gun cross.
func _plus(fr: Dictionary, gc: Vector2, k: float):
	var len := 4.0 * MR * k
	var hs := []
	var vs := []
	for p in fr.get("field", []):
		if p.get("k", "") != "line":
			continue
		var d: Vector2 = p.b - p.a
		if absf(d.length() - len) > 0.05 * len:
			continue
		if absf(d.y) < 1e-6:
			hs.append((p.a + p.b) / 2.0)
		elif absf(d.x) < 1e-6:
			vs.append((p.a + p.b) / 2.0)
	for a in hs:
		for b in vs:
			if a.distance_to(b) < 0.01 and a.distance_to(gc) > 0.5:
				return a
	return null
