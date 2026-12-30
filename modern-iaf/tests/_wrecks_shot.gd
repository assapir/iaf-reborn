# Dev helper (not run by tools/test.sh): pictures of the wrecks and craters (modern-iaf/docs/weapons.md §2.1), the same
# cameras on every run; WRECKS=0: without them (the targets vanish).
# PART=units: a launcher, a radar, a truck, a parked jet and a building, each whole, 40 s after a bomb and 7 min after
# it, close (_close) and from the air (_air); also a hall group, a shelter and a missile team. PART=barge: the range's
# barge hit and going down. PART=craters: a 500 lb and a 2,000 lb bomb's, a truck beside for scale.
# PART=pod: the F-15I's pod on a launcher just after the hit and minutes later, day and night. PART=cost: the time a
# wreck takes to make, and the frame's CPU and GPU ms without and with MAX_WRECKS of them in sight. ONLY=<name+...>:
# some targets. HOUR=<h>: the clock.
# LATER=<s>: how much later than the second picture the third is (400; 215: 5 min).
# MISS=<m>: how far from the middle the bomb falls (else 5 m or a direct hit, by
# target). A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 PART=units SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_wrecks_shot.gd
extends "res://../tests/godot/base.gd"

const FLY := "res://flight/fly.gd"
const AIR_DEFENCE := "res://shared/ai/air_defence.gd"

var tv: Node
var dir := ""
var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 45.0
var _jet_at := Vector3.ZERO


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.1, 60000.0)


## The free camera's picture at 1600 x 900, whatever the window's size.
func _shot(name: String) -> void:
	var vp := SubViewport.new()
	vp.world_3d = root.world_3d
	vp.size = Vector2i(1600, 900)
	vp.msaa_3d = Viewport.MSAA_4X
	var cam := Camera3D.new()
	vp.add_child(cam)
	tv.add_child(vp)
	cam.cull_mask = _cam.cull_mask
	cam.environment = _cam.environment
	cam.attributes = _cam.attributes
	cam.keep_aspect = _cam.keep_aspect
	cam.set_perspective(_fov, 0.1, 60000.0)
	cam.global_transform = _xf
	cam.current = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await frames(12)
	await _snap(vp, name)
	vp.queue_free()


func _snap(vp: Viewport, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() < 1000:
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	img.save_png(dir.path_join(name + ".png"))
	print("saved ", name)


func _ground(at: Vector3) -> float:
	var g = tv.mission_ground(at)
	return float(g) if g != null else 0.0


## The camera `back` m from the world point `at` on bearing `brg` (degrees), `up` m above the ground, `fov` degrees.
func _look(at: Vector3, brg: float, back: float, up: float, aim: float, fov: float) -> void:
	var b := deg_to_rad(brg)
	var eye := at + Vector3(sin(b), cos(b), 0) * back
	eye.z = _ground(eye) + up
	var e: Vector3 = tv.world_to_scene(eye)
	var to: Vector3 = tv.world_to_scene(Vector3(at.x, at.y, _ground(at) + aim))
	_xf = tv.global_transform * Transform3D(Basis.looking_at(to - e, Vector3.UP), e)
	_fov = fov


## The jet back at its place, level, and the ground round it loaded.
func _hold_jet() -> void:
	_put_jet()
	await frames(5)
	await ground_streamed(tv, 60000, 25)


func _put_jet() -> void:
	var sp: Vector3 = tv.world_to_scene(_jet_at)
	tv.rig.position = sp
	tv.flight.start(settings().own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.7


func _clock(h: float) -> void:
	tv.runtime.misc["0x460"] = h * 3600.0 - tv.runtime.now
	tv._tod_t = -INF


## A bomb of `kg` of explosive bursts at the world point `at` (player_weapons.gd _bomb_detonate).
func _bomb(at: Vector3, kg: float, radius := 25.0) -> void:
	var p := Vector3(at.x, at.y, _ground(at))
	var w := {"type": 4, "power": kg * 50.0, "radius": radius}
	tv.weapons._bomb_detonate({"w": w, "node": null, "sound": null, "mine": false}, p)


func _unit(id: String, n: int, at: Vector3, heading: float) -> Dictionary:
	var p := Vector3(at.x, at.y, _ground(at))
	var e: Dictionary = load("res://shared/ai/convoys.gd").vehicle(tv, id, "shot:%d" % n, -20000 - n, p, heading, 2)
	return e


func _start(mission: String) -> void:
	var s := settings()
	s.show_info = false
	s.invulnerable = true
	var id := sim_mission(mission)
	load(FLY).prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-wrecks", false).get_current_dir()
	tv.addon.result = {"pass": true}
	tv.addon.rules = {}
	tv.addon.ui.visible = false
	if OS.get_environment("WRECKS") == "0":
		tv.wrecks = null


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	await require_data()
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.clouds = "original"
	seed(7)
	if OS.get_environment("PART") == "pod":
		await _pod()
	else:
		await _start("ramon_range")
		_jet_at = tv.player_world() + Vector3(0, 27000, 0)
		_jet_at.z = _ground(_jet_at) + 2500.0
		await _hold_jet()
		await ground_streamed(tv, 60000, 20)
		if OS.has_environment("HOUR"):
			_clock(float(OS.get_environment("HOUR")))
		tv.in_cockpit = false
		_cam = tv.chase
		RenderingServer.frame_pre_draw.connect(_pre_draw)
		match OS.get_environment("PART"):
			"craters":
				await _craters()
			"cost":
				await _cost()
			"barge":
				await _barge()
			_:
				await _units()
	print("RESULT PASS")
	tv.queue_free()
	await frames(5)


func _units() -> void:
	var at := _jet_at + Vector3(0, 3000, 0)
	var ad: Node = load(AIR_DEFENCE).of(tv)
	var only := OS.get_environment("ONLY").split("+", false)
	# name: [its place from `at`, the close camera's bearing, distance, height, aim], the bomb's miss (m)
	var cases := {
		"launcher": [Vector3(0, 0, 0), 230.0, 22.0, 6.0, 2.5, 5.0],
		"radar": [Vector3(500, 0, 0), 230.0, 24.0, 6.0, 3.0, 5.0],
		"vehicle": [Vector3(700, -500, 0), 220.0, 15.0, 4.5, 1.5, 5.0],
		"jet": [Vector3(1500, 0, 0), 215.0, 22.0, 7.0, 1.5, 6.0],
		"building": [Vector3(2000, 0, 0), 215.0, 75.0, 28.0, 5.0, 0.0],
		"tank": [Vector3(2500, 0, 0), 220.0, 15.0, 4.5, 1.5, 5.0],
		"tor": [Vector3(3000, 0, 0), 220.0, 16.0, 5.0, 2.0, 5.0],
		"tel": [Vector3(3500, 0, 0), 220.0, 24.0, 6.0, 2.0, 5.0],
		"tower": [Vector3(4000, 0, 0), 230.0, 45.0, 10.0, 9.0, 5.0],
		"plant": [Vector3(4500, 0, 0), 215.0, 190.0, 80.0, 5.0, 0.0],
		"shelter": [Vector3(5000, 0, 0), 235.0, 45.0, 16.0, 3.0, 0.0],
		"hulk": [Vector3(5500, 0, 0), 215.0, 24.0, 7.0, 1.5, 6.0],
		"panel": [Vector3(6000, 0, 0), 235.0, 32.0, 9.0, 2.5, 0.0],
		"team": [Vector3(-500, 0, 0), 230.0, 5.0, 1.8, 0.4, 14.0],
	}
	var kinds := {"vehicle": "target_ural", "jet": "target_f16", "building": "target_building"}
	kinds.merge({"tank": "target_t72", "tel": "target_tel", "plant": "target_plant", "shelter": "target_shelter"})
	kinds.merge({"hulk": "target_mig29", "panel": "target_strafe"})
	var n := 0
	for name in cases:
		if not only.is_empty() and not name in only:
			continue
		n += 1
		var c: Array = cases[name]
		if OS.has_environment("MISS"):
			c[5] = float(OS.get_environment("MISS"))
		var place: Vector3 = at + c[0]
		await _hold_jet()
		_look(place, c[1], c[2], c[3], c[4], 45.0)
		await ground_streamed(tv, 60000, 20)
		var ent: Dictionary
		if kinds.has(name):
			ent = _unit(kinds[name], n, place, 30.0)
		elif name == "tor":
			ent = ad.spawn("tor", place, 160.0)[0]
		elif name == "team":
			ent = ad.spawn("igla", place, 160.0)[0]
		else:
			var parts: Array = ad.spawn("s300", place, 200.0, [], -1, name == "tower")
			ent = parts[2] if name == "launcher" else parts[1]
		await fly(tv, 6.0)
		place = ent.world
		for step in ["whole", "hit", "later"]:
			if step == "hit":
				var t0 := Time.get_ticks_usec()
				_bomb(place + Vector3(c[5], 0.3 * c[5], 0.0), 89.0)
				tv.runtime.apply_damage(ent, float(ent.strength) * 0.9, "bomb", tv.runtime.player_entity())
				print("WRECK %s state %d, the hit %.1f ms" % [name, ent.state, (Time.get_ticks_usec() - t0) / 1000.0])
				if tv.get("wrecks") != null:
					print("WRECK %s made in %.1f ms" % [name, tv.wrecks.cost_us / 1000.0])
				await fly(tv, 40.0)
			elif step == "later":
				tv.runtime.now += float(OS.get_environment("LATER")) if OS.has_environment("LATER") else 400.0
				await fly(tv, 45.0)
			await _hold_jet()
			_look(place, c[1], c[2], c[3], c[4], 45.0)
			await frames(20)
			await _shot("%s_%s_close" % [name, step])
			_look(place, c[1] - 20.0, 700.0, 420.0, 0.0, 7.0 if c[2] < 60.0 else 18.0)
			await frames(20)
			await _shot("%s_%s_air" % [name, step])


## The range's barge (its unit record's model) whole, burning 20 s after the hit, half down and all but gone.
func _barge() -> void:
	var sea: Dictionary = tv.runtime.entities.values().filter(func(e): return int(e.klass) == 15)[0]
	_jet_at = sea.world + Vector3(-2000, -3000, 2500)
	await _hold_jet()
	var ent := _unit("target_barge", 95, sea.world + Vector3(-2000, 0, 0), 300.0)
	var t := 0.0
	for step in ["whole", "20s", "60s", "90s"]:
		if step == "20s":
			tv.runtime.apply_damage(ent, float(ent.strength) * 0.9, "bomb", tv.runtime.player_entity())
		var due: float = {"whole": 0.0, "20s": 20.0, "60s": 60.0, "90s": 90.0}[step]
		await fly(tv, due - t)
		t = due
		await _hold_jet()
		_look(ent.world, 230.0, 45.0, 12.0, 3.0, 45.0)
		await ground_streamed(tv, 20000, 20)
		await _shot("barge_%s_close" % step)


func _craters() -> void:
	var at := _jet_at + Vector3(-1500, 3000, 0)
	_look(at, 200.0, 45.0, 22.0, 0.0, 45.0)
	await ground_streamed(tv, 60000, 20)
	_bomb(at, 89.0)
	_bomb(at + Vector3(400, 0, 0), 429.0)
	await fly(tv, 45.0)
	await _hold_jet()
	_unit("target_ural", 90, at + Vector3(12, 3, 0), 20.0)
	_unit("target_ural", 91, at + Vector3(416, 3, 0), 20.0)
	for c in [["crater_500lb", at], ["crater_2000lb", at + Vector3(400, 0, 0)]]:
		_look(c[1], 200.0, 30.0, 14.0, 0.0, 50.0)
		await ground_streamed(tv, 20000, 30)
		await _shot(c[0] + "_close")
		_look(c[1], 200.0, 700.0, 420.0, 0.0, 8.0)
		await frames(30)
		await _shot(c[0] + "_air")
	# A runway's: the home base's, the first of its surface found along the jet's start.
	var s: Vector3 = tv.world_to_scene(_jet_at - Vector3(0, 27000, 0))
	for r in range(0, 4000, 20):
		for a in 16:
			var q := s + Vector3(sin(a * PI / 8), 0, cos(a * PI / 8)) * r
			if (tv.terrain.surface_at(q) & tv.terrain.SURFACE_ANY_RUNWAY) != 0:
				var w: Vector3 = tv.scene_to_world(q)
				_jet_at = w + Vector3(0, -3000, 2500)
				await _hold_jet()
				_look(w, 200.0, 30.0, 14.0, 0.0, 50.0)
				await ground_streamed(tv, 60000, 30)
				_bomb(w, 429.0)
				await fly(tv, 40.0)
				_look(w, 200.0, 30.0, 14.0, 0.0, 50.0)
				await _shot("crater_runway")
				return


## The mean CPU (whole frame's process) and GPU ms of 120 frames.
func _ms() -> Vector2:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await frames(20)
	var sum := Vector2.ZERO
	for i in 120:
		await RenderingServer.frame_post_draw
		sum.x += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 / 120.0
		sum.y += RenderingServer.viewport_get_measured_render_time_gpu(rid) / 120.0
	return sum


## The frame with the wrecks drawn and stepped and without, in turn, and their step alone.
func _with_and_without(what: String) -> void:
	for turn in 2:
		for on in ["all", "wrecks", "marks", "none"]:
			tv.wrecks.set_process(on == "all")
			tv.wrecks._marks.visible = on in ["all", "marks"]
			for w in tv.wrecks.wrecks.values():
				w.node.visible = on in ["all", "wrecks"]
			print("COST %s, %s drawn: %s ms" % [what, on, await _ms()])
	tv.wrecks.set_process(true)
	tv.wrecks._marks.visible = true
	for w in tv.wrecks.wrecks.values():
		w.node.visible = true
	var us := 0
	for i in 120:
		await frames(1)
		var t := Time.get_ticks_usec()
		tv.wrecks._process(0.0)
		us += Time.get_ticks_usec() - t
	print("COST %s: a step %.3f ms, counts %s" % [what, us / 120000.0, tv.wrecks.counts()])


func _cost() -> void:
	var at := _jet_at + Vector3(0, 1500, 0)
	_look(at, 180.0, 160.0, 60.0, 0.0, 45.0)
	await ground_streamed(tv, 60000, 30)
	await fly(tv, 2.0)
	print("COST empty %s" % await _ms())
	var ids := ["target_ural", "target_t72", "target_tel", "target_f16"]
	for n in 40:
		var e := _unit(ids[n % 4], n, at + Vector3((n % 8) * 18 - 63, (n / 8) * 22 - 30, 0), 30.0 * n)
		tv.runtime.apply_damage(e, float(e.strength) * 0.9, "bomb", tv.runtime.player_entity())
		_bomb(at + Vector3((n % 8) * 18 - 55, (n / 8) * 22 - 20, 0), 89.0, 0.1)
		await frames(2)
		if n < 8:
			print("COST %s wreck %.1f ms" % [ids[n % 4], tv.wrecks.cost_us / 1000.0])
	await fly(tv, 30.0)
	await _hold_jet()
	await _with_and_without("burning")
	await _shot("cost")
	tv.runtime.now += 700.0
	await fly(tv, 25.0)
	await _hold_jet()
	await _with_and_without("burnt out")
	for n in 4:
		var e := _unit("target_building", 50 + n, at + Vector3((n % 2) * 90 - 45, (n / 2) * 90 + 60, 0), 30.0 * n)
		tv.runtime.apply_damage(e, float(e.strength) * 0.9, "bomb", tv.runtime.player_entity())
		print("COST ruin %.1f ms" % (tv.wrecks.cost_us / 1000.0))
	tv.runtime.now += 700.0
	await fly(tv, 25.0)
	await _hold_jet()
	await _with_and_without("36 and 4 ruins")
	await _shot("cost_ruins")


## As _ir_shot.gd PART=units: the F-15I's pod on an S-300 launcher 1.7 km off.
func _pod() -> void:
	var s := settings()
	s.show_info = false
	s.invulnerable = true
	s.sim_jet = "f15i"
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "Ramon", "home": "Hatzerim", "seed": 7, "start_min": 1000, "year": 2026}
	fc.merge({"start_day": 300, "start": "air"})
	check(load(FLY).prepare_free(id, fc), "start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.result = {"pass": true}
	tv.addon.rules = {}
	tv.addon.ui.visible = false
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	tv.cockpit.mpd.show(1, "TGT_IR")
	var ad: Node = load(AIR_DEFENCE).of(tv)
	for h in {"day": 12.0, "night": 22.0}:
		var at := Vector3(685500.0, 3389800.0 + (0.0 if h == "day" else 600.0), 0.0)
		_jet_at = at + Vector3(0, -1500, 0)
		_jet_at.z = _ground(at) + 800.0
		await _hold_jet()
		_clock(12.0 if h == "day" else 22.0)
		await ground_streamed(tv, 60000, 20)
		var ent: Dictionary = ad.spawn("s300", at, 200.0)[2]
		await _pod_shot(ent, "pod_%s_whole" % h)
		_bomb(ent.world + Vector3(5, 2, 0), 89.0)
		tv.runtime.apply_damage(ent, float(ent.strength) * 0.9, "bomb", tv.runtime.player_entity())
		await fly(tv, 6.0)
		await _pod_shot(ent, "pod_%s_hit" % h)
		for step in [["5min", 270.0], ["15min", 600.0]]:
			tv.runtime.now += step[1]
			await _hold_jet()
			await fly(tv, 14.0)
			await _pod_shot(ent, "pod_%s_%s" % [h, step[0]])


func _pod_shot(ent: Dictionary, name: String) -> void:
	var w = tv.weapons
	_jet_at.z = _ground(ent.world) + 800.0
	await _hold_jet()
	w._eo_start(2)
	await fly(tv, 1.0)
	w.eo.start(2, true, ent.world, w.now)
	while w.eo.zoom < 8:
		var z: float = w.eo.zoom
		w.eo.zoom_step(true)
		if w.eo.zoom == z:
			break
	await fly(tv, 0.6)
	await _snap(tv.eo_video, name)
