# Dev helper (not run by tools/test.sh): Modern IAF's weapon effects (modern-iaf/docs/weapons.md §2) through the game's
# own paths, for before / after pictures, clips and a frame-time bench: the gun's rounds (tracers) at a MiG-29A and its
# end, a Python 5 at a second MiG (its smoke, the burst and the kill), flares from a break. The director, cameras and
# jets are _promo_movie.gd's; the MiGs are not shielded: the rounds and the missile kill them by the game's rules.
#   FXS=stills  pictures FXS_OUT/<FXS_TAG>_<shot>.png, each effect against the sky and against the ground;
#   FXS=clip    the missile kill and the gun kill for --write-movie, "SEG <name> <first> <last>" frames to cut;
#   FXS=chaff   six chaff bundles from a break, 0.3, 1, 2 and 4 s after the first, from outside and from near the first;
#   FXS=smoke   a stand-in missile's smoke from close by: beside it, along it, down it, end on, inside it, a low one
#               over the ground and a vertical launch's foot;
#   FXS=bench   a busy fight from the cockpit (flares, gunfire, missiles, kills), "BENCH" frame times in ms.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 FXS=stills FXS_OUT=<dir> \
#     FXS_TAG=after -- --log-file <temp> --resolution 1920x1080 --path modern-iaf --fixed-fps 30 \
#     -s ../modern-iaf/tests/_weapon_fx_shot.gd
# (clip: --resolution 1280x720 --write-movie <out.avi>; bench: --resolution 2560x1440 without --fixed-fps).
extends "res://tests/_promo_movie.gd"

## The MiGs' distance ahead for the gun and the missile (m), and how far below the jet.
const GUN_M := 300.0
const MISSILE_M := 1500.0
const BELOW := -15.0

var mode := ""
var tag := ""


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_fly = load("res://flight/fly.gd")
	mode = OS.get_environment("FXS")
	tag = OS.get_environment("FXS_TAG")
	_stills = OS.get_environment("FXS_OUT")
	if _stills != "":
		DirAccess.make_dir_recursive_absolute(_stills)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	s.language = "en"
	s.invulnerable = true
	s.blackbox = false
	seed(77)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	await _setup()
	match mode:
		"bench":
			await _bench()
		"chaff":
			mode = "stills"
			await _flares(true)
		"smoke":
			await _smoke()
		_:
			await _gun(true)
			await _missile(true)
			if mode == "stills":
				await _gun(false)
				await _missile(false)
				await _flares()
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)


## The Barak with two Python 5s in the air over the Beersheba plain in the morning sun, armed.
func _setup() -> void:
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	var db: String = s.records_db()
	for u in ["f16i", "f16d"]:
		var rec := ProjectSettings.globalize_path("res://data/db/units/%s.json" % u)
		var lo: String = IafBriefing.put(rec, "", 2, "python-5", true)
		lo = IafBriefing.put(rec, lo, 7, "python-5", true)
		IafPilotLog.set_loadout(db, s.pilot(), u, lo)
	_fly.prepare(id)
	var m: Dictionary = s.mission_files_override[0].data
	for e in m.entities.items:
		if int(e.get("0x2c6", -1)) == SUFA:
			e["0x2c6"] = BARAK
			break
	_fly.set_jet(m)
	_fly.arm(m, s.load_json("res://data/missions/ramon_four_ship.json"))
	for u in ["f16i", "f16d"]:
		IafPilotLog.set_loadout(db, s.pilot(), u, "")
	await _start(id)
	_hour(AIR)
	await _in_air(2500.0, 230.0, LOW_AT, NORTH)
	await fly(tv, 2.0)
	_tap(KEY_A, true)  # Shift + A, the master arm
	tv.weapons.safety_off = true
	_tap(KEY_Q)  # the radar on
	_view(false)


## The jet's heading frame [forward, right] in the cameras' frame.
func _fr() -> Array:
	return _flat(float(tv.flight.state().heading))


## Runs `each(i)` every frame until it returns true or `n` frames pass; a still named `name` at frame `at[k]` for
## each [frame, name] pair.
func _frames(n: int, each: Callable, shots := []) -> void:
	for i in n:
		_shot_t = i / FPS
		if each.call(i) == true:
			return
		for sh in shots:
			if sh[0] == i and mode == "stills":
				RenderingServer.frame_post_draw.connect(_still.bind("%s_%s" % [tag, sh[1]]), CONNECT_ONE_SHOT)
		await process_frame


## A MiG `dist` m down the gun's shot line, on the jet's heading at its speed.
func _mig_on_gun_line(dist: float) -> Dictionary:
	var o: Dictionary = tv.weapons.own()
	var at: Vector3 = o.pos + tv.weapons.shot_line(o) * dist
	var st: Dictionary = tv.flight.state()
	var h := float(st.heading)
	var fr: Array = _flat(h)
	var route := [[at.x + fr[0].x * 60000.0, at.y + fr[0].y * 60000.0, at.z, 0]]
	return tv.ai.spawn("mig29a", at, h, route, -1, {}, Vector3(st.velocity).length())


func _gone(e: Dictionary) -> bool:
	return not tv.runtime.entities.has(e.key) or int(e.get("state", 1)) >= 3


## A gun burst at a MiG GUN_M ahead until it goes down, filmed from beside the jet (`sky`: from below, the sky behind;
## else from above, the ground behind), then its end from beside the MiG; also the burst from the cockpit (sky).
func _gun(sky: bool) -> void:
	var w = tv.weapons
	await _select_aa(func(): return w.stores.cur == GUN_STATION)
	var mig := _mig_on_gun_line(GUN_M)
	var up := -12.0 if sky else 30.0
	var last := [_pos(mig)]
	var kill := [-1]
	var side := func() -> Array:
		var f: Array = _fr()
		if kill[0] < 0:
			last[0] = _pos(mig)
			var j: Vector3 = _me()
			return [j - f[0] * 25.0 - f[1] * 14.0 + Vector3(0, 0, up), j + f[0] * 200.0 + Vector3(0, 0, -4.0), 40.0]
		return [last[0] - f[1] * 120.0 + f[0] * 60.0 + Vector3(0, 0, up * 2.0), last[0], 35.0]
	_cam_fn = side
	await fly(tv, 0.5)
	var each := func(i: int):
		if i == 6:
			w.gun_trigger()
			_ev("gun")
		if kill[0] < 0 and _gone(mig):
			kill[0] = i
			_ev("kill")
			print("FXS gun kill frame %d" % i)
		if (kill[0] >= 0 and i == kill[0] + 6) or i == 6 + 75:
			w.gun_stop()
		return kill[0] >= 0 and i > kill[0] + 140
	var k := "sky" if sky else "ground"
	if mode == "clip":
		var f0 := Engine.get_process_frames()
		await _frames(260, each)
		print("SEG gun %d %d" % [f0, Engine.get_process_frames()])
	else:
		# The stills of the kill at its frame + 6, 30 and 90 (_frames' shots are fixed frames: they come from a burst
		# that kills after a known time, printed in the log).
		await _frames(
			260,
			func(i: int):
				var r = each.call(i)
				if kill[0] >= 0:
					for d in [[6, "0.2"], [30, "1.0"], [90, "3.0"]]:
						if i == kill[0] + d[0]:
							RenderingServer.frame_post_draw.connect(
								_still.bind("%s_gunkill_%s_%s" % [tag, k, d[1]]), CONNECT_ONE_SHOT
							)
				return r,
			[[14, "tracers_%s" % k]]
		)
	w.gun_stop()
	if sky and mode == "stills":
		# The burst seen from the cockpit (end on), a third MiG ahead.
		mig = _mig_on_gun_line(GUN_M)
		_cam_fn = Callable()
		_view(true)
		await fly(tv, 0.5)
		await _frames(40, func(i: int): return i == 4 and not w.gun_trigger(), [[14, "tracers_cockpit"]])
		w.gun_stop()
		_view(false)
	await fly(tv, 1.0)


## A Python 5 at a MiG MISSILE_M ahead: its launch and smoke from beside and behind the jet, then from near the MiG
## looking back down the smoke at it closing in, the burst, the kill.
func _missile(sky: bool) -> void:
	var w = tv.weapons
	var mig := _mig_ahead(MISSILE_M, BELOW)
	await _select_aa(func(): return w.stores.current_name() == "PYTH-5")
	await fly(tv, 0.5)
	w.radar.lock_key(String(mig.key))
	_tap(KEY_M, true)  # Shift + M: uncage
	await fly(tv, 0.3)
	var up := -10.0 if sky else 45.0
	var mis := [null]
	var close := [-1]
	var kill := [-1]
	var launch := [-1]
	var from := [Vector3.ZERO]
	var last := [_pos(mig)]
	var before: int = w.missiles.size()
	var cam := func() -> Array:
		var f: Array = _fr()
		if kill[0] < 0:
			last[0] = _pos(mig)
		var m = mis[0]
		var fi := roundi(_shot_t * FPS)
		if m != null and launch[0] >= 0 and close[0] < 0 and not m.ended:
			var mp: Vector3 = _locw(m.position(w.now))
			if fi >= launch[0] + 52 and fi <= launch[0] + 58:
				# Down the trail: behind the launch point, a little above it, looking along the smoke at the missile.
				var back: Vector3 = (from[0] - mp).normalized()
				return [from[0] + back * 40.0 + Vector3(0, 0, 4.0), mp, 30.0]
			if fi >= launch[0] + 70 and fi <= launch[0] + 76:
				# Abeam of the trail's middle, 500 m off, the smoke 2-2.5 s old at its near end.
				var mid: Vector3 = (from[0] + mp) * 0.5
				var side: Vector3 = (mp - from[0]).cross(Vector3(0, 0, 1)).normalized()
				return [mid + side * 500.0 + Vector3(0, 0, up), mid, 70.0]
		if close[0] < 0 or m == null:
			# Behind the jet and off its left (the rail's side), looking down the smoke toward the MiG.
			return [_me() - f[0] * 40.0 - f[1] * 30.0 + Vector3(0, 0, up), _me() + f[0] * 700.0, 45.0]
		# Ahead of the MiG and off to its side, looking back past it down the smoke.
		return [last[0] + f[0] * 120.0 - f[1] * 25.0 + Vector3(0, 0, up * 0.5), last[0] - f[0] * 200.0, 30.0]
	_cam_fn = cam
	var k := "sky" if sky else "ground"
	var each := func(i: int):
		if i == 3:
			_key(KEY_SPACE, true)
		if mis[0] == null and w.missiles.size() > before:
			mis[0] = w.missiles.back()
			_key(KEY_SPACE, false)
			_ev("launch")
			launch[0] = i
			from[0] = _locw(mis[0].position(w.now))
		var m = mis[0]
		if m != null and close[0] < 0 and not m.ended:
			var d: float = (tv.runtime._world_of(mig) - m.position(w.now)).length()
			if d < m.velocity(w.now).length() * 0.6:
				close[0] = i  # 0.6 s to go: the end-on camera
		if kill[0] < 0 and _gone(mig):
			kill[0] = i
			_ev("kill")
			print("FXS missile kill frame %d" % i)
		if mode == "stills":
			var shots := (
				[
					[launch[0] + 24, "missile_%s" % k],
					[launch[0] + 57, "missile_down_%s" % k],
					[launch[0] + 75, "missile_abeam_%s" % k]
				]
				if launch[0] >= 0
				else []
			)
			if close[0] >= 0:
				shots.append([close[0] + 12, "missile_endon_%s" % k])
			if kill[0] >= 0:
				for d in [[6, "0.2"], [30, "1.0"], [90, "3.0"]]:
					shots.append([kill[0] + d[0], "missilekill_%s_%s" % [k, d[1]]])
			for sh in shots:
				if sh[0] == i:
					RenderingServer.frame_post_draw.connect(_still.bind("%s_%s" % [tag, sh[1]]), CONNECT_ONE_SHOT)
		return (kill[0] >= 0 and i > kill[0] + 120) or (m != null and m.ended and kill[0] < 0 and i > 400)
	var s0 := Engine.get_process_frames()
	await _frames(520, each)
	_key(KEY_SPACE, false)
	if mode == "clip":
		print("SEG missile %d %d" % [s0, Engine.get_process_frames()])
	check(mis[0] != null, "the Python 5 away (%s)" % k)
	check(kill[0] >= 0, "the MiG killed by the Python 5 (%s)" % k)
	await fly(tv, 1.0)


## A hard break with six flares, from beside the jet (`sky` below it, else above it), the stills 1 and 2 s after
## the first; both looks. `chaff`: chaff bundles in their place, the later stills from near the first bundle's spot.
func _flares(chaff := false) -> void:
	var w = tv.weapons
	for sky in [true, false]:
		var k := "sky" if sky else "ground"
		var f0: Array = _fr()
		# Beside the jet, off the side it breaks away from: the flares falling back behind it in a line.
		var off: Vector3 = -f0[0] * 60.0 + f0[1] * 170.0 + Vector3(0, 0, -25.0 if sky else 90.0)
		_cam_fn = func() -> Array: return [_me() + off, _me() - f0[0] * 110.0 + Vector3(0, 0, -25.0), 55.0]
		if chaff:
			off = -f0[0] * 75.0 + f0[1] * 45.0 + Vector3(0, 0, -10.0 if sky else 22.0)
			var at := [Vector3.ZERO]
			_cam_fn = func() -> Array:
				if _shot_t < 1.05:
					at[0] = _me()
					return [_me() + off, _me() - f0[0] * 45.0, 60.0]
				return [at[0] - f0[0] * 200.0 + off, at[0] - f0[0] * 170.0, 60.0]
		tv.throttle = 1.0
		tv._throttle_event()
		var brk := func(i: int):
			tv.scripted_stick = Vector2(-0.6, 0.0) if i < 10 else Vector2(-0.1, 0.7)
			if i % 6 == 0 and i < 36:
				w.dispense(w.Stores.CHAFF if chaff else w.Stores.FLARE)
			return false
		if chaff:
			await _frames(
				130,
				brk,
				[[9, "chaff_%s_0.3" % k], [30, "chaff_%s_1.0" % k], [60, "chaff_%s_2.0" % k], [120, "chaff_%s_4.0" % k]]
			)
		else:
			await _frames(110, brk, [[30, "flares_%s_1.0" % k], [60, "flares_%s_2.0" % k]])
		await _let_go()
		await _in_air(2500.0, 230.0, Vector3.INF, NORTH)
		await fly(tv, 2.0)


## A stand-in missile's smoke (its trail's heads given as the game gives them, trails.gd), from cameras close to it.
func _smoke() -> void:
	mode = "stills"
	var fr: Array = _fr()
	var up := Vector3(0, 0, 1)
	var air: Vector3 = _me() - fr[1] * 400.0
	# name -> [the start, the direction, the views: [name, the camera, what it looks at, field of view]].
	var low: Vector3 = air + fr[0] * 1500.0
	low.z = _gnd(low) + 2.0
	var pad: Vector3 = low + fr[1] * 600.0
	pad.z = _gnd(pad) + 1.0
	var runs := [
		[
			air,
			fr[0],
			[
				# The missile 862 m on when this one is taken: from just behind it, then from ahead, back at its smoke.
				["chase", air + fr[0] * 825.0 + fr[1] * 6.0 + up * 1.5, air + fr[0] * 862.0, 60.0],
				["ahead", air + fr[0] * 960.0 + fr[1] * 9.0, air + fr[0] * 850.0, 60.0],
				["beside", air + fr[0] * 300.0 + fr[1] * 14.0, air + fr[0] * 320.0, 60.0],
				["along", air + fr[0] * 200.0 + fr[1] * 7.0 + up * 2.0, air + fr[0] * 260.0, 60.0],
				["down", air - fr[0] * 40.0 + up * 4.0, air + fr[0] * 1000.0, 30.0],
				["endon", air + fr[0] * 1500.0 + fr[1] * 60.0, air + fr[0] * 500.0, 20.0],
				["inside", air + fr[0] * 250.0 + fr[1] * 1.0, air + fr[0] * 330.0, 60.0]
			]
		],
		[
			low,
			fr[0],
			[
				["ground", low + fr[0] * 120.0 + fr[1] * 40.0 + up * 6.0, low + fr[0] * 180.0, 60.0],
				["ground_near", low + fr[0] * 150.0 + fr[1] * 10.0 + up * 3.0, low + fr[0] * 175.0, 60.0]
			]
		],
		[pad, up, [["launch", pad + fr[1] * 45.0 + up * 3.0, pad + up * 12.0, 60.0]]],
	]
	for r in runs:
		var at: Vector3 = r[0]
		var dir: Vector3 = r[1]
		var views: Array = r[2]
		var v := [views[0]]
		_cam_fn = func() -> Array: return [v[0][1], v[0][2], v[0][3]]
		var fly_it := func(i: int):
			var t := i / FPS
			if i < 75:
				tv.trails.emit("fxs_%d" % runs.find(r), _sc(at + dir * (30.0 * t + 150.0 * t * t)), tv.trails.MISSILE)
			v[0] = views[clampi((i - 66) / 4, 0, views.size() - 1)]
			return false
		var shots := []
		for k in views.size():
			shots.append([69 + 4 * k, "smoke_" + String(views[k][0])])
		await _frames(75 + 4 * views.size(), fly_it, shots)


## A busy fight from the cockpit: four MiGs ahead, a Python 5 at each of the two far ones just before, then the gun in
## bursts, flares every 2/3 s and a jet's explosion every 2 s ahead; the frame times (ms) over 15 s, median, 95th
## percentile and worst, and the GPU's.
func _bench() -> void:
	var w = tv.weapons
	var migs := []
	for d in [[900.0, -20.0], [1300.0, 30.0], [2000.0, -40.0], [2400.0, 10.0]]:
		migs.append(_mig_ahead(d[0], d[1]))
	_view(true)
	await _select_aa(func(): return w.stores.current_name() == "PYTH-5")
	await fly(tv, 1.0)
	for m in [migs[2], migs[3]]:
		w.radar.lock_key(String(m.key))
		await fly(tv, 0.3)
		_key(KEY_SPACE, true)
		await fly(tv, 0.3)
		_key(KEY_SPACE, false)
	await _select_aa(func(): return w.stores.cur == GUN_STATION)
	var times := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var t := Time.get_ticks_usec()
	for i in 15 * 60:
		if i % 40 == 0:
			w.dispense(w.Stores.FLARE)
		if i % 90 == 0:
			w.gun_trigger()
		elif i % 90 == 50:
			w.gun_stop()
		if i % 120 == 60:
			var f: Array = _fr()
			var at: Vector3 = tv.world_to_scene(tv.player_world() + Vector3(f[0].x, f[0].y, 0) * 700.0)
			tv.effects.explosion(at, 0x407a, 4.0, 95.0, at.y - 2400.0, 8.0)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - t) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		t = now
	w.gun_stop()
	times.sort()
	gpu.sort()
	var n := times.size()
	print(
		(
			"BENCH %s frames %d median %.2f ms p95 %.2f worst %.2f; gpu median %.2f p95 %.2f worst %.2f"
			% [tag, n, times[n / 2], times[n * 95 / 100], times[n - 1], gpu[n / 2], gpu[n * 95 / 100], gpu[n - 1]]
		)
	)
